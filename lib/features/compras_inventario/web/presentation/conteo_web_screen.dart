/// **CONTAR** (10C, p10-10): el conteo físico de una bodega. Cada artículo, talla y estado con lo que dice el
/// sistema, lo que contaste, la diferencia y por qué. Se guarda el avance y se sigue después.
///
/// Escribir y guardar el avance pide `PermisoCompany.inventarioCrear`. 🔒 Cerrar el conteo —cada diferencia queda
/// como un ajuste con su motivo— y cancelarlo piden `PermisoCompany.inventarioAjustarExistencia`. No toca Finanzas.
/// Cerrado o cancelado, ya sólo se consulta.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/conteo.dart';
import 'dialogos_de_inventario.dart';
import 'piezas_de_inventario.dart';

class ConteoWebScreen extends StatefulWidget {
  const ConteoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.conteoId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final String conteoId;
  final PermisosDeInventario permisos;

  /// Nulo: sólo se mira.
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final AbridorDeArchivo abrir;

  @override
  State<ConteoWebScreen> createState() => _ConteoState();
}

typedef _Suma = ({int contados, int total, int conDiferencia, int faltan, int sobran, int sobranMenores, int faltanMenores, int neto});

class _Escrito {
  _Escrito(RenglonDeConteo r)
    : contado = TextEditingController(text: r.contado?.toString() ?? ''),
      motivo = TextEditingController(text: r.motivo ?? '');

  final TextEditingController contado;
  final TextEditingController motivo;

  int? get cuantos => int.tryParse(contado.text.trim());

  void dispose() {
    contado.dispose();
    motivo.dispose();
  }
}

class _ConteoState extends State<ConteoWebScreen> with DeclaraSuTrabajoSinGuardar {
  DetalleDeConteo? _conteo;
  Failure? _fallo;
  bool _cargando = true;
  String? _ocupado;
  final Map<String, _Escrito> _escritos = {};
  final _sinGuardia = GuardiaDeSalida();

  @override
  GuardiaDeSalida get guardia => widget.guardia ?? _sinGuardia;

  @override
  bool get hayCambiosSinGuardar => _cambiados.isNotEmpty;

  @override
  String get queSePierde => 'lo que contaste en ${_conteo?.folio ?? 'el conteo'}';

  bool get _puedeEscribir => widget.guardia != null && widget.permisos.crear && (_conteo?.abierto ?? false);

  bool get _puedeCerrar => widget.guardia != null && widget.permisos.ajustar && (_conteo?.abierto ?? false);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final e in _escritos.values) {
      e.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leido = await widget.repositorio.conteo(widget.empresaId, widget.conteoId);

    if (!mounted) return;

    setState(() {
      _cargando = false;
      leido.when(ok: _poner, failure: (f) => _fallo = f);
    });
  }

  void _poner(DetalleDeConteo c) {
    for (final e in _escritos.values) {
      e.dispose();
    }
    _escritos
      ..clear()
      ..addAll({for (final r in c.renglones) r.id: _Escrito(r)});
    _conteo = c;
  }

  /// Lo que cambió contra lo guardado: es lo único que se manda.
  List<RenglonContado> get _cambiados {
    final c = _conteo;
    if (c == null) return const [];

    return [
      for (final r in c.renglones)
        if (_escritos[r.id] case final e?)
          if (e.cuantos != r.contado || _limpio(e.motivo.text) != r.motivo)
            (id: r.id, contado: e.cuantos, motivo: _limpio(e.motivo.text)),
    ];
  }

  static String? _limpio(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _guardar() async {
    final c = _conteo;
    if (c == null) return;

    await _hacer('guardar', () => widget.repositorio.guardarConteo(widget.empresaId, c.id, c.version, _cambiados), (hecho) {
      setState(() => _poner(hecho));
      RisegFeedback.showSuccess(context, 'Se guardó el avance.');
    });
  }

  Future<void> _cerrar() async {
    final c = _conteo;
    if (c == null) return;

    final faltaMotivo = c.renglones.where((r) {
      final e = _escritos[r.id]!;
      final d = r.diferenciaCon(e.cuantos);
      return d != null && d != 0 && _limpio(e.motivo.text) == null;
    }).firstOrNull;

    if (faltaMotivo != null) {
      RisegFeedback.showError(context, 'Escribe por qué no cuadra ${_nombre(faltaMotivo)}.');
      return;
    }

    final s = _suma(c);
    if (s.contados == 0) {
      RisegFeedback.showError(context, 'Todavía no se ha contado nada.');
      return;
    }

    final si = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('conteo-confirmar'),
        title: Text('¿Cerrar ${c.folio} y ajustar?'),
        content: Text(
          s.conDiferencia == 0
              ? 'Todo cuadra: no se ajusta nada. ${_noContados(s)}'
              : 'Se ${s.conDiferencia == 1 ? 'ajusta 1 diferencia' : 'ajustan ${s.conDiferencia} diferencias'} '
                    '(${_firmado(s.neto, c.moneda)}) en ${c.bodega}, cada una con su motivo. No toca Finanzas. '
                    '${_noContados(s)}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
          FilledButton(
            key: const Key('conteo-confirmar-si'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar y ajustar'),
          ),
        ],
      ),
    );

    if (si != true || !mounted) return;

    await _hacer('cerrar', () => widget.repositorio.cerrarConteo(widget.empresaId, c.id, c.version, _cambiados), (hecho) {
      setState(() => _poner(hecho));
      RisegFeedback.showSuccess(context, 'Se cerró ${hecho.folio}: las diferencias ya están ajustadas.');
    });
  }

  static String _noContados(_Suma s) =>
      s.contados == s.total ? '' : 'Lo que no se contó (${s.total - s.contados}) no se toca.';

  Future<void> _cancelar() async {
    final c = _conteo;
    final g = widget.guardia;
    if (c == null || g == null) return;

    final hecho = await mostrarConMotivo<DetalleDeConteo>(
      context,
      guardia: g,
      llave: 'cancelar-conteo',
      titulo: '¿Por qué se cancela ${c.folio}?',
      icono: Icons.block,
      rotulo: 'Cancelar conteo',
      queEs: 'Conteo de ${c.bodega}',
      detalle: '${c.folio} · empezó ${c.empezo}',
      boton: 'Cancelar con este motivo',
      etiquetaDelMotivo: 'Por qué se cancela',
      loQuePasa: const [
        ('No se ajusta nada', 'la existencia queda como está'),
        ('No se borra', 'queda con su motivo, quién y cuándo, y ya sólo se consulta'),
      ],
      hacer: (m) => widget.repositorio.cancelarConteo(widget.empresaId, c.id, c.version, m),
    );

    if (!mounted) return;
    if (hecho == null) return _cargar();

    setState(() => _poner(hecho));
    RisegFeedback.showSuccess(context, 'Se canceló ${hecho.folio}.');
  }

  Future<void> _hoja() async {
    final c = _conteo;
    if (c == null) return;

    await _hacer('hoja', () => widget.repositorio.bajarHojaDeConteo(widget.empresaId, c), widget.abrir);
  }

  Future<void> _hacer<T>(String que, Future<Result<T>> Function() hacer, void Function(T) alTerminar) async {
    setState(() => _ocupado = que);

    final r = await hacer();

    if (!mounted) return;

    setState(() => _ocupado = null);
    r.when(ok: alTerminar, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)));
  }

  static String _nombre(RenglonDeConteo r) =>
      '${r.articulo}${r.talla.isEmpty ? '' : ' talla ${r.talla}'}${r.usado ? ' (usado)' : ''}';

  static String _firmado(int menores, String moneda) =>
      menores > 0 ? '+${importeEnPantalla(menores, moneda)}' : importeEnPantalla(menores, moneda);

  _Suma _suma(DetalleDeConteo c) {
    var (contados, faltan, sobran, sobranMenores, faltanMenores) = (0, 0, 0, 0, 0);

    for (final r in c.renglones) {
      final d = r.diferenciaCon(_escritos[r.id]?.cuantos ?? r.contado);
      if (d == null) continue;

      contados++;
      if (d < 0) {
        faltan++;
        faltanMenores += -d * r.valorDePiezaMenores;
      } else if (d > 0) {
        sobran++;
        sobranMenores += d * r.valorDePiezaMenores;
      }
    }

    return (
      contados: contados,
      total: c.renglones.length,
      conDiferencia: faltan + sobran,
      faltan: faltan,
      sobran: sobran,
      sobranMenores: sobranMenores,
      faltanMenores: faltanMenores,
      neto: sobranMenores - faltanMenores,
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_conteo, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo leer el conteo',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final c?, _) => Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('conteo-volver'),
                    onPressed: widget.alVolver,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Artículos'),
                  ),
                ),
                _portada(c),
                if (!c.abierto) _comoQuedo(c),
                _tabla(c),
                if (c.abierto) ...[_candado(), _botones(c)],
              ],
            ),
          ),
          if (_cargando) const LinearProgressIndicator(),
        ],
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _portada(DetalleDeConteo c) {
    final s = _suma(c);
    final hora = TimeOfDay.fromDateTime(c.empezoA);
    final dia = DiaDeNegocio(c.empezoA.year, c.empezoA.month, c.empezoA.day);

    final vidrios = [
      Vidrio(
        'Contados',
        key: const Key('conteo-contados'),
        valor: '${s.contados} de ${s.total}',
        nota: s.contados == s.total
            ? 'ya está todo'
            : '${s.total - s.contados == 1 ? 'falta' : 'faltan'} ${s.total - s.contados} por contar',
        grande: true,
      ),
      Vidrio(
        'Con diferencia',
        key: const Key('conteo-con-diferencia'),
        valor: '${s.conDiferencia}',
        nota: s.conDiferencia == 0
            ? 'todo cuadra'
            : [if (s.faltan > 0) '${s.faltan} ${s.faltan == 1 ? 'falta' : 'faltan'}', if (s.sobran > 0) '${s.sobran} ${s.sobran == 1 ? 'sobra' : 'sobran'}']
                  .join(' · '),
        grande: true,
      ),
      Vidrio(
        'Valor de la diferencia',
        key: const Key('conteo-valor'),
        valor: _firmado(s.neto, c.moneda),
        nota: 'sobran ${importeEnPantalla(s.sobranMenores, c.moneda)} · faltan ${importeEnPantalla(s.faltanMenores, c.moneda)}',
        grande: true,
      ),
      switch (c.anterior) {
        final a? => Vidrio(
          'Último conteo',
          key: const Key('conteo-anterior'),
          valor: diaDeInventario(a.dia),
          nota: a.diferencias == 0
              ? '${a.folio} · todo cuadró'
              : '${a.diferencias == 1 ? '1 diferencia' : '${a.diferencias} diferencias'} de ${_firmado(a.valorMenores, c.moneda)}',
          grande: true,
        ),
        null => const Vidrio(
          'Último conteo',
          key: Key('conteo-anterior'),
          valor: 'Ninguno',
          nota: 'es el primero de esta bodega',
          grande: true,
        ),
      },
    ];

    return PortadaAzul(
      key: const Key('conteo-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RotuloClaro('Conteo · ${c.bodega} · ${c.folio}'),
                  Text('Cuenta lo que hay y se ajusta lo que no cuadra', style: AppTypography.heading1.copyWith(color: Colors.white)),
                  TextoClaro(
                    'Empezó ${c.empezo} el ${diaDeInventario(dia)} a las ${hora.hour}:${hora.minute.toString().padLeft(2, '0')}'
                    '${c.abierto ? ' · lo que se entregue mientras tanto se toma en cuenta' : ''}',
                  ),
                ],
              ),
              BotonDePortada(
                key: const Key('conteo-hoja'),
                texto: _ocupado == 'hoja' ? 'Preparando…' : 'Hoja para contar a mano',
                icono: Icons.print_outlined,
                contorno: true,
                alPulsar: _ocupado == null ? _hoja : null,
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  /// Cerrado o cancelado: quién, cuándo y por qué.
  Widget _comoQuedo(DetalleDeConteo c) {
    final colors = context.colors;
    final cerrado = c.estado == EstadoDeConteo.cerrado;

    return Container(
      key: const Key('conteo-como-quedo'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(cerrado ? Icons.task_alt : Icons.block, color: cerrado ? colors.success : colors.textMuted),
          Expanded(
            child: Text(
              cerrado
                  ? 'Lo cerró ${c.cerro ?? ''}${c.cerradoEl == null ? '' : ' el ${diaDeInventario(c.cerradoEl!)}'}: cada '
                        'diferencia quedó como un ajuste con su motivo, en el historial de cada artículo.'
                  : 'Lo canceló ${c.cancelo ?? ''}: «${c.motivoDeCancelacion ?? ''}». No se ajustó nada.',
              style: AppTypography.body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabla(DetalleDeConteo c) {
    final colors = context.colors;
    const columnas = [('Artículo', 5), ('Talla', 2), ('Dice el sistema', 2), ('Contaste', 2), ('Diferencia', 2), ('Por qué', 6)];

    Widget celda(int flex, Widget w, {bool derecha = false}) =>
        Expanded(flex: flex, child: Align(alignment: derecha ? Alignment.centerRight : Alignment.centerLeft, child: w));

    Widget titulo(String t, int flex, {bool derecha = false}) => celda(
      flex,
      Text(t.toUpperCase(), style: AppTypography.caption.copyWith(color: colors.textMuted, fontWeight: FontWeight.w700)),
      derecha: derecha,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              spacing: AppSpacing.md,
              children: [
                for (final (i, (t, f)) in columnas.indexed) titulo(t, f, derecha: i == 2 || i == 4),
              ],
            ),
          ),
          for (final r in c.renglones) _renglon(c, r, columnas),
        ],
      ),
    );
  }

  Widget _renglon(DetalleDeConteo c, RenglonDeConteo r, List<(String, int)> columnas) {
    final colors = context.colors;
    final e = _escritos[r.id]!;
    final diferencia = r.diferenciaCon(e.cuantos);
    final escribe = _puedeEscribir && _ocupado == null;

    return Container(
      key: Key('conteo-ren-${r.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Expanded(
            flex: columnas[0].$2,
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                Flexible(child: Text(r.articulo, style: AppTypography.body.copyWith(fontWeight: FontWeight.w700))),
                if (r.usado) const Etiqueta('usado', tono: TonoDeEtiqueta.gris),
              ],
            ),
          ),
          Expanded(flex: columnas[1].$2, child: Text(r.talla.isEmpty ? '—' : r.talla, style: AppTypography.body)),
          Expanded(
            flex: columnas[2].$2,
            child: Align(alignment: Alignment.centerRight, child: Text('${r.diceElSistema}', style: AppTypography.body)),
          ),
          Expanded(
            flex: columnas[3].$2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 84,
                child: escribe
                    ? TextField(
                        key: Key('conteo-ren-${r.id}-contado'),
                        controller: e.contado,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), hintText: '—'),
                      )
                    : Text(r.contado?.toString() ?? '—', textAlign: TextAlign.center, style: AppTypography.body),
              ),
            ),
          ),
          Expanded(
            flex: columnas[4].$2,
            child: Align(
              alignment: Alignment.centerRight,
              child: switch (diferencia) {
                null || 0 => Text('—', style: AppTypography.body.copyWith(color: colors.textMuted)),
                final d => Etiqueta(
                  d > 0 ? '+$d' : '−${-d}',
                  key: Key('conteo-ren-${r.id}-diferencia'),
                  tono: d > 0 ? TonoDeEtiqueta.verde : TonoDeEtiqueta.rojo,
                ),
              },
            ),
          ),
          Expanded(
            flex: columnas[5].$2,
            child: switch ((diferencia, escribe)) {
              (null || 0, _) => const SizedBox.shrink(),
              (_, true) => TextField(
                key: Key('conteo-ren-${r.id}-motivo'),
                controller: e.motivo,
                maxLength: 500,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: '¿Por qué no cuadra?',
                  counterText: '',
                ),
              ),
              _ => Text(r.motivo ?? '', style: AppTypography.body),
            },
          ),
        ],
      ),
    );
  }

  Widget _candado() {
    final colors = context.colors;

    return Container(
      key: const Key('conteo-candado'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: 0.08),
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.warning.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Icon(Icons.lock_outline, color: colors.warning),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cerrar el conteo pide el permiso «Ajustar existencias»',
                  style: AppTypography.body.copyWith(fontWeight: FontWeight.w700, color: colors.warning),
                ),
                const Text(
                  'Cada diferencia queda como un ajuste con su motivo, quién lo cerró y cuándo. No toca Finanzas. Si '
                  'falta algo por descuido de alguien, se le puede cobrar con un descuento.',
                  style: AppTypography.body,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _botones(DetalleDeConteo c) {
    final libre = _ocupado == null;

    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        if (_puedeCerrar)
          TextButton(key: const Key('conteo-cancelar'), onPressed: libre ? _cancelar : null, child: const Text('Cancelar conteo')),
        if (_puedeEscribir)
          TextButton(
            key: const Key('conteo-guardar'),
            onPressed: libre && hayCambiosSinGuardar ? _guardar : null,
            child: Text(_ocupado == 'guardar' ? 'Guardando…' : 'Guardar avance'),
          ),
        if (_puedeCerrar)
          FilledButton(
            key: const Key('conteo-cerrar'),
            onPressed: libre ? _cerrar : null,
            child: Text(_ocupado == 'cerrar' ? 'Cerrando…' : 'Cerrar conteo y ajustar'),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/ajustes.dart';
import 'piezas_de_cumple.dart';

/// **CONFIGURACIÓN › CUMPLE: FECHAS Y DOCUMENTOS** (29-dic-2026, imágenes M1 a M3 y M5).
///
/// Lo general del cliente: cuándo paga, hasta qué día le suben sus proveedores, la tolerancia
/// y los días para corregir un rechazo, con la vista previa de cómo cae el próximo mes; y qué
/// documentos pide además de los de la ley y si, cuando falta uno, Cumple recomienda no pagar.
///
/// Sólo el Administrador (`cumple.fechas.editar`) cambia; los demás ven. Las fechas se
/// guardan con «Guardar»; cada documento, al moverlo.
class AjustesCumpleScreen extends StatefulWidget {
  const AjustesCumpleScreen({
    required this.repositorio,
    required this.empresaId,
    required this.puedeCambiar,
    this.guardia,
    this.hoy,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final bool puedeCambiar;
  final GuardiaDeSalida? guardia;

  /// Para las pruebas: el día con el que se calcula la vista previa.
  final DateTime Function()? hoy;

  @override
  State<AjustesCumpleScreen> createState() => _AjustesCumpleScreenState();
}

class _AjustesCumpleScreenState extends State<AjustesCumpleScreen> with DeclaraSuTrabajoSinGuardar {
  final _sinGuardia = GuardiaDeSalida();

  /// Propio y con su llave: al mover un interruptor la página NO vuelve arriba (ronda 29-dic).
  final _desplazamiento = ScrollController();

  @override
  void dispose() {
    _desplazamiento.dispose();
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.guardia ?? _sinGuardia;

  @override
  bool get hayCambiosSinGuardar => _ajustes != null && _difiere;

  @override
  String get queSePierde => 'tus fechas de Cumple';

  AjustesDeCumple? _ajustes;
  Failure? _fallo;
  bool _cargando = true;
  bool _guardando = false;
  bool _activando = false;
  String? _errorAlGuardar;

  /// «Guardado» junto al botón hasta que se vuelva a mover algo (el aviso flotante se va solo
  /// y en la ronda del 29-dic-2026 no se vio).
  bool _recienGuardado = false;
  final Set<String> _documentosGuardando = {};

  // El formulario.
  bool _porDiaDelMes = false;
  int _diaDelMes = 15;
  int _semana = 1;
  int _diaDeLaSemana = 4;
  int? _diaLimite;
  int _tolerancia = 2;
  int _corregir = 3;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(AjustesCumpleScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _cargar();
  }

  DateTime get _hoy {
    final h = widget.hoy?.call() ?? DateTime.now();
    return DateTime.utc(h.year, h.month, h.day);
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.ajustes(widget.empresaId);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: _poner, failure: (f) => _fallo = f);
    });
  }

  void _poner(AjustesDeCumple a) {
    _ajustes = a;
    final f = a.fechas;
    final p = f.diaDePago;
    _porDiaDelMes = p?.esDelMes ?? false;
    _diaDelMes = p?.dia ?? 15;
    _semana = p?.semana ?? 1;
    _diaDeLaSemana = p?.diaDeLaSemana ?? 4;
    _diaLimite = f.diaLimite;
    _tolerancia = f.toleranciaHabiles;
    _corregir = f.diasParaCorregir;
    _puesto = _formulario;
  }

  /// Cómo quedó el formulario al cargar: contra esto se sabe si el usuario movió algo.
  FechasDelCliente? _puesto;

  DiaDePago get _diaDePago =>
      _porDiaDelMes ? DiaDePago.delMes(_diaDelMes) : DiaDePago.deLaSemana(diaDeLaSemana: _diaDeLaSemana, semana: _semana);

  FechasDelCliente get _formulario => FechasDelCliente(
    diaDePago: _diaDePago,
    diaLimite: _diaLimite,
    toleranciaHabiles: _tolerancia,
    diasParaCorregir: _corregir,
  );

  /// ¿Movió algo desde que se cargó?
  bool get _difiere {
    final f = _puesto;
    if (f == null) return false;
    return f.diaDePago != _diaDePago ||
        f.diaLimite != _diaLimite ||
        f.toleranciaHabiles != _tolerancia ||
        f.diasParaCorregir != _corregir;
  }

  /// Se puede guardar si movió algo o si nunca ha guardado (lo propuesto ya sirve).
  bool get _cambiaron => _difiere || !(_ajustes?.guardados ?? true);

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _errorAlGuardar = null;
    });
    final r = await widget.repositorio.guardarFechas(widget.empresaId, _formulario);
    if (!mounted) return;
    setState(() => _guardando = false);
    r.when(
      ok: (_) {
        setState(() => _recienGuardado = true);
        RisegFeedback.showSuccess(context, 'Guardado. Vale desde hoy y queda en el historial.');
        _cargar();
      },
      failure: (f) {
        final m = MensajesHumanos.deMutacion(f);
        setState(() => _errorAlGuardar = m);
        RisegFeedback.showError(context, m);
      },
    );
  }

  void _cambiarDocumentoEnPantalla(String codigo, {bool? activo, bool? recomiendaNoPagar}) {
    final a = _ajustes;
    if (a == null) return;
    _ajustes = AjustesDeCumple(
      guardados: a.guardados,
      fechas: a.fechas,
      catalogoPublicado: a.catalogoPublicado,
      documentos: [
        for (final d in a.documentos)
          d.codigo == codigo
              ? DocumentoQuePide(
                  codigo: d.codigo,
                  nombre: d.nombre,
                  loPideLaLey: d.loPideLaLey,
                  activo: activo ?? d.activo,
                  recomiendaNoPagar: recomiendaNoPagar ?? d.recomiendaNoPagar,
                  sePuedeApagar: d.sePuedeApagar,
                )
              : d,
      ],
    );
  }

  Future<void> _elegir(DocumentoQuePide d, {bool? activo, bool? recomiendaNoPagar}) async {
    if (_documentosGuardando.contains(d.codigo)) return;
    setState(() {
      _documentosGuardando.add(d.codigo);
      _cambiarDocumentoEnPantalla(d.codigo, activo: activo, recomiendaNoPagar: recomiendaNoPagar);
    });
    final r = await widget.repositorio.elegirDocumento(
      widget.empresaId,
      d.codigo,
      // Lo de la ley siempre va encendido; lo del cliente, con el valor que tenga el que no se movió.
      activo: d.loPideLaLey || (activo ?? d.activo),
      recomiendaNoPagar: recomiendaNoPagar ?? d.recomiendaNoPagar,
    );
    if (!mounted) return;
    setState(() {
      _documentosGuardando.remove(d.codigo);
      r.when(
        ok: (nuevo) => _cambiarDocumentoEnPantalla(
          d.codigo,
          activo: nuevo.activo,
          recomiendaNoPagar: nuevo.recomiendaNoPagar,
        ),
        failure: (_) => _cambiarDocumentoEnPantalla(d.codigo, activo: d.activo, recomiendaNoPagar: d.recomiendaNoPagar),
      );
    });
    r.when(
      ok: (_) => RisegFeedback.showSuccess(context, switch ((activo, recomiendaNoPagar)) {
        (true, _) => '${d.nombre}: desde hoy se le pide a tus proveedores.',
        (false, _) => '${d.nombre}: desde hoy ya no se pide.',
        (_, true) => '${d.nombre}: si falta, Cumple recomendará no pagar.',
        _ => '${d.nombre}: si falta, Cumple sólo avisará.',
      }),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _activarRecomendados() async {
    final a = _ajustes;
    if (a == null) return;
    final faltan = [
      for (final d in a.documentos)
        if (d.esRecomendado && !d.loPideLaLey && !d.activo) d,
    ];
    if (faltan.isEmpty) return;
    setState(() => _activando = true);
    Failure? fallo;
    for (final d in faltan) {
      final r = await widget.repositorio.elegirDocumento(
        widget.empresaId,
        d.codigo,
        activo: true,
        recomiendaNoPagar: d.recomiendaNoPagar,
      );
      r.when(ok: (_) {}, failure: (f) => fallo ??= f);
      if (fallo != null) break;
    }
    if (!mounted) return;
    setState(() => _activando = false);
    if (fallo case final f?) {
      RisegFeedback.showError(context, MensajesHumanos.deMutacion(f));
    } else {
      RisegFeedback.showSuccess(context, 'Listo: desde hoy se piden las opiniones del SAT, IMSS e INFONAVIT.');
    }
    await _cargar();
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        key: const PageStorageKey('ajustes-cumple-desplazamiento'),
        controller: _desplazamiento,
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            const FranjaDeCumple(
              titulo: 'Cuándo pagas a tus proveedores',
              detalle: 'Vale para todos tus proveedores; en la ficha de cada uno puedes poner fechas propias.',
            ),
            ..._cuerpo(),
          ],
        ),
      ),
    ),
  );

  List<Widget> _cuerpo() {
    if (_fallo case final f?) {
      return [
        RisegTarjeta(
          hijo: RisegEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'No se pudieron cargar tus fechas de Cumple',
            message: MensajesHumanos.deEmpresa(f),
            primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
          ),
        ),
      ];
    }
    final a = _ajustes;
    if (_cargando && a == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(child: CircularProgressIndicator(color: ColoresDeCumple.verde)),
        ),
      ];
    }
    if (a == null) return const [];

    return [
      if (!widget.puedeCambiar)
        const AvisoDeCumple(
          key: Key('ajustes-solo-lectura'),
          icono: Icons.lock_outline,
          texto: 'Puedes verlas, pero sólo el Administrador de tu empresa las cambia.',
        )
      else if (!a.guardados)
        const AvisoDeCumple(
          key: Key('ajustes-sin-dia-de-pago'),
          icono: Icons.event_busy_outlined,
          ambar: true,
          texto: 'Todavía no pones tu día de pago. Sin él, Cumple no sabe cuándo avisarte «no conviene pagar».',
        ),
      LayoutBuilder(
        builder: (context, c) {
          final fechas = _tarjetaDeFechas();
          final vista = _tarjetaDeVistaPrevia();
          if (c.maxWidth < 900) return Column(spacing: AppSpacing.md, children: [fechas, vista]);
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [Expanded(flex: 11, child: fechas), Expanded(flex: 10, child: vista)],
            ),
          );
        },
      ),
      _tarjetaDeDocumentos(a),
    ];
  }

  // --- Tu día de pago --------------------------------------------------------

  Widget _tarjetaDeFechas() {
    final edita = widget.puedeCambiar && !_guardando;
    return RisegTarjeta(
      key: const Key('ajustes-fechas'),
      titulo: 'Tu día de pago',
      nota: 'Con esto Cumple sabe cuándo avisarte «no conviene pagar».',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          SegmentedButton<bool>(
            key: const Key('ajustes-tipo-de-pago'),
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: ColoresDeCumple.verde,
              selectedForegroundColor: Colors.white,
              foregroundColor: ColoresDeCumple.verde,
            ),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('Un día del mes')),
              ButtonSegment(value: false, label: Text('Un día de la semana')),
            ],
            selected: {_porDiaDelMes},
            onSelectionChanged: edita ? (v) => setState(() => _porDiaDelMes = v.first) : null,
          ),
          if (_porDiaDelMes)
            RisegSelect<int>(
              key: const Key('ajustes-dia-del-mes'),
              label: '¿Qué día?',
              value: _diaDelMes,
              items: [for (var d = 1; d <= 31; d++) RisegSelectItem(value: d, label: 'Día $d')],
              helperText: _diaDelMes > 28 ? 'En los meses sin ese día, cae en el último.' : null,
              enabled: edita,
              onChanged: edita ? (v) => setState(() => _diaDelMes = v ?? _diaDelMes) : null,
            )
          else
            Row(
              spacing: AppSpacing.md,
              children: [
                Expanded(
                  child: RisegSelect<int>(
                    key: const Key('ajustes-semana'),
                    label: '¿Qué semana?',
                    value: _semana,
                    items: const [
                      RisegSelectItem(value: 1, label: 'La primera'),
                      RisegSelectItem(value: 2, label: 'La segunda'),
                      RisegSelectItem(value: 3, label: 'La tercera'),
                      RisegSelectItem(value: 4, label: 'La cuarta'),
                      RisegSelectItem(value: 5, label: 'La última'),
                    ],
                    enabled: edita,
                    onChanged: edita ? (v) => setState(() => _semana = v ?? _semana) : null,
                  ),
                ),
                Expanded(
                  child: RisegSelect<int>(
                    key: const Key('ajustes-dia-de-la-semana'),
                    label: '¿Qué día?',
                    value: _diaDeLaSemana,
                    items: [
                      for (var d = 1; d <= 7; d++)
                        RisegSelectItem(value: d, label: _mayuscula(DiaDePago.nombresDeDias[d - 1])),
                    ],
                    enabled: edita,
                    onChanged: edita ? (v) => setState(() => _diaDeLaSemana = v ?? _diaDeLaSemana) : null,
                  ),
                ),
              ],
            ),
          const Text('Fecha límite para subir documentos', style: AppTypography.heading3),
          RisegSelect<int?>(
            key: const Key('ajustes-dia-limite'),
            label: 'Día del mes siguiente hasta el que tu proveedor puede subir lo del mes',
            value: _diaLimite,
            items: [
              const RisegSelectItem<int?>(value: null, label: 'Fin de mes (sugerido)'),
              for (var d = 1; d <= 31; d++) RisegSelectItem<int?>(value: d, label: 'Día $d'),
            ],
            enabled: edita,
            onChanged: edita ? (v) => setState(() => _diaLimite = v) : null,
          ),
          Row(
            spacing: AppSpacing.md,
            children: [
              Expanded(
                child: RisegSelect<int>(
                  key: const Key('ajustes-tolerancia'),
                  label: 'Tolerancia (días hábiles)',
                  value: _tolerancia,
                  items: [for (var d = 0; d <= 15; d++) RisegSelectItem(value: d, label: '$d')],
                  enabled: edita,
                  onChanged: edita ? (v) => setState(() => _tolerancia = v ?? _tolerancia) : null,
                ),
              ),
              Expanded(
                child: RisegSelect<int>(
                  key: const Key('ajustes-corregir'),
                  label: 'Días para corregir un rechazo',
                  value: _corregir,
                  items: [for (var d = 0; d <= 15; d++) RisegSelectItem(value: d, label: '$d')],
                  enabled: edita,
                  onChanged: edita ? (v) => setState(() => _corregir = v ?? _corregir) : null,
                ),
              ),
            ],
          ),
          if (_errorAlGuardar case final e?)
            Text(
              e,
              key: const Key('ajustes-error'),
              style: AppTypography.caption.copyWith(color: const Color(0xFFB42318), fontWeight: FontWeight.w600),
            ),
          if (widget.puedeCambiar)
            Row(
              spacing: AppSpacing.md,
              children: [
                RisegButton(
                  key: const Key('ajustes-guardar'),
                  label: _guardando ? 'Guardando…' : 'Guardar',
                  loading: _guardando,
                  onPressed: _guardando || !_cambiaron ? null : _guardar,
                ),
                if (_recienGuardado && !_difiere)
                  Row(
                    key: const Key('ajustes-guardado'),
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      const Icon(Icons.check_circle, color: ColoresDeCumple.verde, size: 18),
                      Text(
                        'Guardado',
                        style: AppTypography.bodyStrong.copyWith(color: ColoresDeCumple.verde),
                      ),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );
  }

  // --- Así queda el próximo mes -------------------------------------------------

  Widget _tarjetaDeVistaPrevia() {
    final v = vistaPrevia(_formulario, _hoy);
    final antesQueLaLey = _diaLimite != null && _diaLimite! < diaDeLaLey;
    return RisegTarjeta(
      key: const Key('ajustes-vista-previa'),
      titulo: 'Así queda el próximo mes',
      nota: 'Documentos de ${mesYAnio(v.periodo)}',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          _Hito(
            color: ColoresDeCumple.verde,
            hueco: true,
            titulo: fechaLarga(v.fechaLimite),
            detalle: 'Fecha límite: tu proveedor sube lo de ${mesYAnio(v.periodo).split(' de ').first}.',
          ),
          if (v.toleranciaHasta case final t?)
            _Hito(
              color: const Color(0xFFB7791F),
              hueco: true,
              titulo: fechaLarga(t),
              detalle: 'Termina la tolerancia de $_tolerancia ${_tolerancia == 1 ? 'día hábil' : 'días hábiles'}. '
                  'Si falta algo, Cumple recomienda no pagar.',
            ),
          if (v.toleranciaHasta == null && _tolerancia > 0 && v.pago != null)
            AvisoDeCumple(
              key: const Key('ajustes-tolerancia-no-cabe'),
              icono: Icons.priority_high,
              ambar: true,
              texto: 'La tolerancia de $_tolerancia ${_tolerancia == 1 ? 'día hábil' : 'días hábiles'} no cabe entre tu '
                  'fecha límite y tu día de pago. Baja la tolerancia o mueve una de las dos fechas.',
            ),
          if (v.pago case final p?)
            _Hito(
              color: ColoresDeCumple.verde,
              hueco: false,
              titulo: fechaLarga(p),
              detalle: 'Tu día de pago: ${_diaDePago.enPalabras}.',
            ),
          AvisoDeCumple(
            key: Key(antesQueLaLey ? 'ajustes-antes-que-la-ley' : 'ajustes-nota-de-ley'),
            icono: antesQueLaLey ? Icons.priority_high : Icons.info_outline,
            ambar: antesQueLaLey,
            texto: antesQueLaLey
                ? 'Pides el día $_diaLimite, pero el IMSS y el impuesto sobre nómina vencen el $diaDeLaLey, y el ISR, '
                      'según el RFC del proveedor, entre el $diaDeLaLey y el 24. Puede que esos comprobantes todavía no '
                      'existan; en la ficha de cada proveedor Cumple te marca la fecha de cada uno.'
                : 'Si tu fecha límite es antes de lo que da la ley para algún documento (el IMSS y el impuesto sobre '
                      'nómina vencen el $diaDeLaLey; el ISR, según el RFC, entre el $diaDeLaLey y el 24), Cumple te lo '
                      'marca en la ficha del proveedor para que la ajustes.',
          ),
          Text(
            'Sin contar días festivos. Cumple te recomienda; tú decides y registras el pago. Cumple no mueve dinero.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
      ),
    );
  }

  // --- Documentos que pides ---------------------------------------------------------

  Widget _tarjetaDeDocumentos(AjustesDeCumple a) {
    final tuyos = [for (final d in a.documentos) if (!d.loPideLaLey) d];
    final deLey = [for (final d in a.documentos) if (d.loPideLaLey) d];
    final faltanRecomendados = tuyos.any((d) => d.esRecomendado && !d.activo);

    return RisegTarjeta(
      key: const Key('ajustes-documentos'),
      titulo: 'Documentos que pides',
      nota: 'Lo que pide la ley siempre se pide. Aquí decides lo demás y qué hace Cumple si falta.',
      alDerecha: widget.puedeCambiar && faltanRecomendados
          ? RisegButton(
              key: const Key('ajustes-activar-recomendados'),
              label: 'Activar los recomendados',
              variant: RisegButtonVariant.secondary,
              loading: _activando,
              onPressed: _activando ? null : _activarRecomendados,
            )
          : null,
      hijo: a.documentos.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                a.catalogoPublicado
                    ? 'No hay documentos que decidir.'
                    : 'SEVENTRA todavía no publica la lista de documentos de la ley. En cuanto la publique, aquí eliges.',
                key: const Key('ajustes-sin-catalogo'),
                style: AppTypography.body.copyWith(color: context.colors.textMuted),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _encabezado(),
                if (tuyos.isNotEmpty) ...[
                  _grupo('LOS DECIDES TÚ'),
                  for (final d in tuyos) _renglon(d),
                ],
                if (deLey.isNotEmpty) ...[
                  _grupo('LOS PIDE LA LEY · TÚ DECIDES SI RECOMIENDA NO PAGAR'),
                  for (final d in deLey) _renglon(d),
                ],
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Siempre se piden y, si faltan, Cumple recomienda no pagar: REPSE, factura del servicio, recibos de '
                  'nómina, ISR, IMSS e INFONAVIT. Cada cambio vale desde hoy y queda en el historial.',
                  style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                ),
              ],
            ),
    );
  }

  Widget _encabezado() {
    final estilo = AppTypography.caption.copyWith(
      color: context.colors.textMuted,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(flex: 5, child: Text('DOCUMENTO', style: estilo)),
          Expanded(flex: 2, child: Text('QUIÉN LO PIDE', style: estilo)),
          Expanded(flex: 2, child: Text('¿LO PIDES?', style: estilo)),
          Expanded(flex: 3, child: Text('SI FALTA, ¿RECOMIENDA NO PAGAR?', style: estilo)),
        ],
      ),
    );
  }

  Widget _grupo(String titulo) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xxs),
    child: Text(
      titulo,
      style: AppTypography.caption.copyWith(
        color: context.colors.textMuted,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    ),
  );

  Widget _renglon(DocumentoQuePide d) {
    final ocupado = _documentosGuardando.contains(d.codigo) || !widget.puedeCambiar;
    final colors = context.colors;
    return Container(
      key: Key('documento-${d.codigo}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(d.nombre, style: AppTypography.bodyStrong),
                if (d.explicacion.isNotEmpty)
                  Text(d.explicacion, style: AppTypography.caption.copyWith(color: colors.textMuted)),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                EtiquetaDeCumple(texto: d.loPideLaLey ? 'Ley' : 'Tú', azul: d.loPideLaLey),
                if (d.esRecomendado && !d.loPideLaLey) const EtiquetaDeCumple(texto: 'Recomendado', ambar: true),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: d.loPideLaLey || !d.sePuedeApagar
                ? Row(
                    children: [
                      InterruptorDeCumple(
                        key: Key('pide-${d.codigo}'),
                        valor: true,
                        fijo: true,
                        alCambiar: null,
                      ),
                      const SizedBox(width: 6),
                      Text('siempre', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    ],
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: InterruptorDeCumple(
                      key: Key('pide-${d.codigo}'),
                      valor: d.activo,
                      alCambiar: ocupado ? null : (v) => _elegir(d, activo: v),
                    ),
                  ),
          ),
          Expanded(
            flex: 3,
            child: d.activo || d.loPideLaLey
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: InterruptorDeCumple(
                      key: Key('no-pagar-${d.codigo}'),
                      valor: d.recomiendaNoPagar,
                      alCambiar: ocupado ? null : (v) => _elegir(d, recomiendaNoPagar: v),
                    ),
                  )
                : Text('—', key: Key('no-pagar-${d.codigo}'), style: AppTypography.body.copyWith(color: colors.textMuted)),
          ),
        ],
      ),
    );
  }

  static String _mayuscula(String s) => '${s[0].toUpperCase()}${s.substring(1)}';
}

/// Un punto de la línea de tiempo de la vista previa.
class _Hito extends StatelessWidget {
  const _Hito({required this.color, required this.hueco, required this.titulo, required this.detalle});

  final Color color;
  final bool hueco;
  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.sm,
    children: [
      Container(
        margin: const EdgeInsets.only(top: 3),
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: hueco ? Colors.transparent : color,
          border: Border.all(color: color, width: 3),
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(titulo, style: AppTypography.bodyStrong),
            Text(detalle, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
          ],
        ),
      ),
    ],
  );
}

/// Un aviso dentro de una tarjeta de Cumple: verde de información o ámbar de cuidado.
class AvisoDeCumple extends StatelessWidget {
  const AvisoDeCumple({required this.icono, required this.texto, this.ambar = false, this.accion, super.key});

  final IconData icono;
  final String texto;
  final bool ambar;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final fondo = ambar ? const Color(0xFFFFF7E6) : ColoresDeCumple.verdeSuave;
    final borde = ambar ? const Color(0xFFE3A008) : ColoresDeCumple.verde.withValues(alpha: 0.35);
    final tinta = ambar ? const Color(0xFF7A4B00) : ColoresDeCumple.verde;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borde, width: ambar ? 2 : 1),
      ),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(icono, color: tinta),
          Expanded(child: Text(texto, style: AppTypography.body.copyWith(color: ColoresDeCumple.tinta))),
          if (accion case final a?) a,
        ],
      ),
    );
  }
}

/// La etiqueta de «Tú», «Ley» o «Recomendado».
class EtiquetaDeCumple extends StatelessWidget {
  const EtiquetaDeCumple({required this.texto, this.azul = false, this.ambar = false, super.key});

  final String texto;
  final bool azul;
  final bool ambar;

  @override
  Widget build(BuildContext context) {
    final (fondo, tinta) = azul
        ? (const Color(0xFFE8EEF9), const Color(0xFF1D4ED8))
        : ambar
        ? (const Color(0xFFFDF0C8), const Color(0xFF7A4B00))
        : (ColoresDeCumple.verdeSuave, ColoresDeCumple.verde);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Text(texto, style: AppTypography.caption.copyWith(color: tinta, fontWeight: FontWeight.w600)),
    );
  }
}

/// El interruptor verde de Cumple. [fijo]: encendido y sin moverse (lo pide la ley).
class InterruptorDeCumple extends StatelessWidget {
  const InterruptorDeCumple({required this.valor, required this.alCambiar, this.fijo = false, super.key});

  final bool valor;
  final ValueChanged<bool>? alCambiar;
  final bool fijo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Switch(
      value: valor,
      onChanged: fijo ? null : alCambiar,
      // ⚠️ COLORES PUESTOS A MANO: sin ellos el interruptor toma el azul de Administra, y uno
      // deshabilitado encendido se ve apagado.
      activeTrackColor: ColoresDeCumple.verde,
      inactiveTrackColor: colors.borderSubtle,
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) {
        if (fijo) return ColoresDeCumple.verdeClaro.withValues(alpha: 0.55);
        if (s.contains(WidgetState.selected)) {
          return s.contains(WidgetState.disabled) ? ColoresDeCumple.verde.withValues(alpha: 0.6) : ColoresDeCumple.verde;
        }
        return colors.borderSubtle;
      }),
    );
  }
}

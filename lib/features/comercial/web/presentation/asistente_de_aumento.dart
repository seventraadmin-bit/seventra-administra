import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/shell/se_cierra_al_cambiar_la_direccion.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/leido.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../modelos/cliente.dart' show Monto;
import '../modelos/condicion_comercial.dart';
import '../modelos/precio_del_cliente.dart';
import 'caja_de_aviso.dart';
import 'captura_del_aumento.dart';

/// Abre el aumento de precios y devuelve **cuántos precios quedaron programados**, o nulo si se
/// canceló.
Future<int?> abrirAsistenteDeAumento(
  BuildContext context, {
  required CondicionesRepositorioHttp condiciones,
  required String empresaId,
  required String clienteId,
  required String nombreDelCliente,
  required GuardiaDeSalida guardia,
}) => showDialog<int>(
  context: context,
  barrierDismissible: false,
  builder: (_) => AsistenteDeAumento(
    condiciones: condiciones,
    empresaId: empresaId,
    clienteId: clienteId,
    nombreDelCliente: nombreDelCliente,
    guardia: guardia,
  ),
);

/// **El aumento de precios de un cliente, en dos pasos y una sola petición (C7-3).** Imágenes
/// y reglas aprobadas por el dueño el 15-dic-2026. Lo que se decide vive en
/// [CapturaDelAumento]; aquí sólo se pinta.
///
/// 🚫 **NADA VIENE SUGERIDO:** ni la fecha ni el porcentaje. El aumento anual es costumbre de
/// RISEG, no una regla del sistema.
class AsistenteDeAumento extends StatefulWidget {
  const AsistenteDeAumento({
    required this.condiciones,
    required this.empresaId,
    required this.clienteId,
    required this.nombreDelCliente,
    required this.guardia,
    super.key,
  });

  final CondicionesRepositorioHttp condiciones;
  final String empresaId;
  final String clienteId;
  final String nombreDelCliente;
  final GuardiaDeSalida guardia;

  @override
  State<AsistenteDeAumento> createState() => _AsistenteDeAumentoState();
}

class _AsistenteDeAumentoState extends State<AsistenteDeAumento>
    with
        DeclaraSuTrabajoSinGuardar<AsistenteDeAumento>,
        SeCierraAlCambiarLaDireccion<AsistenteDeAumento> {
  static const _pasos = ['Precios nuevos', 'Resumen'];

  final _captura = CapturaDelAumento();
  final _porcentaje = TextEditingController();

  /// Nulo es «todavía no se leen».
  Leido<PrecioDelCliente>? _leidos;

  bool _enResumen = false;
  bool _guardando = false;
  String? _rechazo;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar => _captura.hayAlgo;

  @override
  String get queSePierde => 'el aumento de precios de ${widget.nombreDelCliente}';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _porcentaje.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final resultado = await widget.condiciones.preciosDelCliente(
      empresaId: widget.empresaId,
      clienteId: widget.clienteId,
    );

    if (!mounted) return;

    setState(() {
      _leidos = leido(resultado, permiso: 'Servicios');
      _captura.lineas = _leidos!.filas;
    });
  }

  /// Vuelve a leer los precios **sin tirar lo escrito**: un rechazo suele ser que alguien los
  /// cambió mientras tanto.
  void _releer() {
    setState(() {
      _enResumen = false;
      _rechazo = null;
      _leidos = null;
    });
    _cargar();
  }

  Future<void> _cancelar() async {
    if (hayCambiosSinGuardar) {
      final salir = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Salir sin guardar?',
        message: 'Se pierden los precios que escribiste. Los de hoy no cambian.',
        confirmLabel: 'Salir sin guardar',
        cancelLabel: 'Seguir capturando',
        destructive: true,
      );

      if (salir != true || !mounted) return;
    }

    Navigator.of(context).pop();
  }

  Future<void> _guardar() async {
    final precios = _captura.aEnviar();

    setState(() {
      _guardando = true;
      _rechazo = null;
    });

    final resultado = await widget.condiciones.aumentarPrecios(
      empresaId: widget.empresaId,
      clienteId: widget.clienteId,
      desde: _captura.desde!,
      precios: precios,
    );

    if (!mounted) return;

    resultado.when(
      ok: (_) => Navigator.of(context).pop(precios.length),
      failure: (f) => setState(() {
        _guardando = false;
        _rechazo = f.message;
      }),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  static String _dinero(int menores, String moneda) =>
      Monto(moneda: moneda, menores: menores).cifra(menores);

  static String _conIva(TratamientoDeIva? iva) => switch (iva) {
    TratamientoDeIva.masIva => 'más IVA',
    TratamientoDeIva.ivaIncluido => 'con IVA incluido',
    TratamientoDeIva.noAplica => 'sin IVA',
    null => '',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ventana = MediaQuery.sizeOf(context);

    return Dialog(
      backgroundColor: colors.surfaceSunken,
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: SizedBox(
        width: math.min(ventana.width, _enResumen ? 860 : 1320),
        height: math.min(ventana.height, _enResumen ? 760 : 900),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                !_enResumen
                    ? 'Aumentar precios · ${widget.nombreDelCliente}'
                    : _rechazo == null
                    ? 'Qué va a pasar al guardar'
                    : 'No se guardó nada',
                style: AppTypography.heading2,
              ),
              const SizedBox(height: AppSpacing.sm),
              _indicador(),
              const Divider(height: AppSpacing.xl),
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey('aumento-resumen-$_enResumen'),
                  child: SizedBox(
                    width: double.infinity,
                    child: _enResumen ? _resumen() : _precios(),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _pie(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _indicador() {
    final colors = context.colors;
    final actual = _enResumen ? 1 : 0;

    return Wrap(
      spacing: AppSpacing.md,
      children: [
        for (final (i, nombre) in _pasos.indexed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                i < actual
                    ? Icons.check_circle
                    : i == actual
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
                color: i < actual
                    ? colors.success
                    : i == actual
                    ? colors.accent
                    : colors.textMuted,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                '${i + 1}. $nombre',
                style: (i == actual ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                  color: i == actual ? colors.textPrimary : colors.textMuted,
                ),
              ),
            ],
          ),
      ],
    );
  }

  // --- Paso 1 --------------------------------------------------------------

  Widget _precios() {
    final colors = context.colors;
    final leidos = _leidos;

    if (leidos == null) {
      return Text(
        'Leyendo lo que cobra este cliente…',
        style: AppTypography.body.copyWith(color: colors.textMuted),
      );
    }

    if (leidos.noSePudo case final porque?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(porque, style: AppTypography.body.copyWith(color: colors.error)),
          const SizedBox(height: AppSpacing.sm),
          RisegButton(
            label: 'Intentar de nuevo',
            variant: RisegButtonVariant.secondary,
            size: RisegButtonSize.compact,
            onPressed: _releer,
          ),
        ],
      );
    }

    if (_captura.lineas.isEmpty) {
      return const Text(
        'Este cliente no tiene ninguna línea que cobre, así que no hay precios que aumentar.',
        style: AppTypography.body,
      );
    }

    // POR SERVICIO Y EN EL ORDEN EN QUE LLEGAN, que es el del servidor: por nombre.
    final porServicio = <String, List<PrecioDelCliente>>{};
    for (final l in _captura.lineas) {
      (porServicio[l.servicioId] ??= []).add(l);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _arriba(),
        const SizedBox(height: AppSpacing.md),
        for (final lineas in porServicio.values) ...[
          _servicio(lineas),
          const SizedBox(height: AppSpacing.md),
        ],
        Text(
          'Una línea sin precio nuevo se queda igual.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }

  Widget _arriba() {
    final colors = context.colors;
    final desde = _captura.desde;
    final escrito = double.tryParse(_porcentaje.text.trim());

    return Wrap(
      spacing: AppSpacing.xl,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.start,
      children: [
        SizedBox(
          width: 290,
          child: RisegDateField(
            label: 'Los precios nuevos cobran desde',
            value: desde?.comoFechaLocal,
            helperText: desde == null
                ? 'La misma fecha para todas las líneas.'
                : 'Los de hoy cobran hasta el ${fechaDeNegocioCorta(desde.masDias(-1))}.',
            onChanged: (v) => setState(() => _captura.desde = DiaDeNegocio.deFechaLocal(v)),
            alLimpiar: () => setState(() => _captura.desde = null),
          ),
        ),
        SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: RisegTextField(
                      key: const Key('aumento-porcentaje'),
                      label: 'Porcentaje (opcional)',
                      controller: _porcentaje,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  RisegButton(
                    label: 'Aplicar a todas',
                    variant: RisegButtonVariant.secondary,
                    size: RisegButtonSize.compact,
                    onPressed: escrito == null || escrito == 0
                        ? null
                        : () => setState(() => _captura.aplicarPorcentaje(escrito)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Sólo rellena los precios; cada uno se puede cambiar. Nada viene sugerido.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Cant. · Cobra hoy · Precio nuevo · IVA · Al mes hoy · Al mes después.
  static const _anchos = [50.0, 120.0, 330.0, 100.0, 120.0, 120.0];
  static const _aLaDerecha = {1, 4, 5};
  static const _anchoMinimo = 50.0 + 120 + 330 + 100 + 120 + 120 + 6 * AppSpacing.md + 220;

  Widget _servicio(List<PrecioDelCliente> lineas) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${lineas.first.codigoDelServicio} · ${lineas.first.nombreDelServicio}',
            style: AppTypography.bodyStrong,
          ),
          const SizedBox(height: AppSpacing.sm),
          // EN UNA VENTANA ANGOSTA SE DESPLAZA DE LADO en vez de desbordarse.
          LayoutBuilder(
            builder: (context, espacio) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: math.max(espacio.maxWidth, _anchoMinimo),
                child: Column(
                  children: [
                    _fila([
                      for (final t in [
                        'Línea',
                        'Cant.',
                        'Cobra hoy',
                        'Precio nuevo',
                        'IVA',
                        'Al mes hoy',
                        'Al mes después',
                      ])
                        Text(
                          t.toUpperCase(),
                          style: AppTypography.caption.copyWith(color: colors.textMuted),
                        ),
                    ]),
                    const Divider(height: AppSpacing.sm),
                    for (final l in lineas) ...[
                      _renglon(l),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fila(List<Widget> celdas) => Row(
    children: [
      Expanded(child: celdas.first),
      for (final (i, celda) in celdas.skip(1).indexed)
        Padding(
          padding: const EdgeInsets.only(left: AppSpacing.md),
          child: SizedBox(
            width: _anchos[i],
            child: Align(
              alignment: _aLaDerecha.contains(i)
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: celda,
            ),
          ),
        ),
    ],
  );

  Widget _renglon(PrecioDelCliente l) {
    final colors = context.colors;
    final precio = (l.hoy ?? l.programado)!;
    String cuanto(int menores) => _dinero(menores, precio.moneda);

    return _fila([
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.linea, style: AppTypography.bodyStrong),
          Text(
            l.comoSeCobra,
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
      Text('${precio.cantidad}', style: AppTypography.body),
      Text(
        l.hoy == null ? 'Nada todavía' : cuanto(l.hoy!.menores),
        style: AppTypography.body,
      ),
      _precioNuevo(l),
      Text(precio.iva?.nombre ?? '', style: AppTypography.body),
      Text(cuanto(l.hoy?.alMes ?? 0), style: AppTypography.body),
      Text(cuanto(_captura.alMesDespues(l)), style: AppTypography.bodyStrong),
    ]);
  }

  Widget _precioNuevo(PrecioDelCliente l) {
    final colors = context.colors;
    final nota = AppTypography.caption.copyWith(color: colors.textMuted);

    if (l.programado case final p?) {
      return Text(
        'Ya tiene programado ${_dinero(p.menores, p.moneda)} desde el '
        '${fechaDeNegocioCorta(p.inicio)}. Para cambiarlo, corrígelo o cancélalo en su '
        'servicio.',
        style: nota,
      );
    }

    final fin = l.hoy?.fin;

    if (!l.estaActiva) {
      return Text(
        fin == null
            ? 'Está retirada: no admite precios nuevos.'
            : 'Está retirada: cobra hasta el ${fechaDeNegocioCorta(fin)}.',
        style: nota,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            SizedBox(
              width: 170,
              child: _CampoDelPrecio(
                key: ValueKey('aumento-precio-${l.lineaId}-${_captura.generacion}'),
                inicial: _captura.textos[l.lineaId] ?? '',
                alEscribir: (t) => setState(() => _captura.textos[l.lineaId] = t),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                _captura.enPorciento(l),
                style: AppTypography.caption.copyWith(
                  color: (_captura.nuevo(l) ?? 0) < l.hoy!.menores
                      ? colors.warning
                      : colors.success,
                ),
              ),
            ),
          ],
        ),
        if (_captura.terminaAntes(l))
          Text(
            'Deja de cobrar el ${fechaDeNegocioCorta(fin!)}, antes de esa fecha.',
            style: AppTypography.caption.copyWith(color: colors.warning),
          ),
      ],
    );
  }

  // --- Paso 2 --------------------------------------------------------------

  Widget _resumen() {
    final desde = fechaDeNegocioCorta(_captura.desde!);
    final cambian = _captura.cambian;
    final igual = _captura.quedanIgual;

    String nombre(PrecioDelCliente l) => '${l.nombreDelServicio} · ${l.linea}';
    String hoy(PrecioDelCliente l) => _dinero(l.hoy!.menores, l.hoy!.moneda);

    final puntos = [
      'Desde el $desde ${cambian.length == 1 ? 'cambia 1 precio' : 'cambian ${cambian.length} precios'}:',
      'Los precios de hoy siguen cobrando hasta el '
          '${fechaDeNegocioCorta(_captura.desde!.masDias(-1))}.',
      if (igual.isNotEmpty)
        '${igual.length == 1 ? 'Se queda igual' : 'Se quedan igual'}: '
            '${igual.map((l) => '${nombre(l)}, ${hoy(l)} ${_conIva(l.hoy!.iva)}').join('; ')}.',
      for (final l in _captura.programadas)
        'No se toca: ${nombre(l)}. Ya tenía programado '
            '${_dinero(l.programado!.menores, l.programado!.moneda)} desde el '
            '${fechaDeNegocioCorta(l.programado!.inicio)}.',
      for (final l in _captura.terminan)
        'Deja de cobrar antes: ${nombre(l)}, el ${fechaDeNegocioCorta(l.hoy!.fin!)}.',
      for (final l in _captura.porCerrar)
        if (l.hoy?.fin case final fin?)
          'Por cerrar, fuera de esta suma: ${nombre(l)} está retirada y cobra hasta el '
              '${fechaDeNegocioCorta(fin)}.',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_rechazo case final rechazo?) ...[
          _cajaDelRechazo(rechazo),
          const SizedBox(height: AppSpacing.md),
        ],
        for (final (i, punto) in puntos.indexed) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text('${i + 1}. $punto', style: AppTypography.body),
          ),
          if (i == 0)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.lg, bottom: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final l in cambian)
                    Text(
                      '· ${nombre(l)}: ${hoy(l)} → '
                      '${_dinero(_captura.nuevo(l)!, l.hoy!.moneda)}',
                      style: AppTypography.body,
                    ),
                ],
              ),
            ),
        ],
        for (final moneda in _captura.monedas) ...[
          _tablaDelTotal(moneda, desde),
          const SizedBox(height: AppSpacing.md),
        ],
        const CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje:
              'Los contratos no cambian: cada precio nuevo termina el mismo día en que '
              'terminaba el anterior.',
        ),
        const SizedBox(height: AppSpacing.sm),
        const Text(
          'Todo o nada: si algo falla, no se guarda nada y lo capturado sigue aquí.',
          style: AppTypography.bodyStrong,
        ),
      ],
    );
  }

  Widget _tablaDelTotal(String moneda, String desde) {
    final colors = context.colors;
    final t = _captura.totales(moneda);
    final cabeza = AppTypography.label.copyWith(color: colors.textMuted);

    Widget celda(String texto, TextStyle estilo, {bool derecha = true}) => Padding(
      padding: EdgeInsets.only(left: derecha ? AppSpacing.xxl : 0, top: 4, bottom: 4),
      child: Text(texto, style: estilo, textAlign: derecha ? TextAlign.right : TextAlign.left),
    );

    String conSigno(int menores) =>
        '${menores < 0 ? '−' : '+'} ${_dinero(menores.abs(), moneda)}';

    TableRow renglon(String rotulo, ImporteAlMes importe, {bool suma = false, bool fin = false}) {
      final estilo = fin ? AppTypography.bodyStrong : AppTypography.body;
      String cifra(int menores) => suma ? conSigno(menores) : _dinero(menores, moneda);

      return TableRow(
        children: [
          celda(rotulo, estilo, derecha: false),
          celda(cifra(importe.sinIva), estilo),
          celda(cifra(importe.conIva), estilo),
        ],
      );
    }

    return Table(
      key: Key('aumento-total-$moneda'),
      defaultColumnWidth: const IntrinsicColumnWidth(),
      children: [
        TableRow(
          children: [
            celda('ESTE CLIENTE, AL MES', cabeza, derecha: false),
            celda('SIN IVA', cabeza),
            celda('CON IVA', cabeza),
          ],
        ),
        renglon('Hoy', t.hoy),
        if (t.programado.sinIva != 0 || t.programado.conIva != 0)
          renglon('Lo que ya estaba programado', t.programado, suma: true),
        renglon('Este aumento', t.aumento, suma: true),
        renglon('Desde el $desde', t.despues, fin: true),
      ],
    );
  }

  Widget _cajaDelRechazo(String rechazo) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.errorBg,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rechazo, style: AppTypography.body),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Nada de lo que capturaste se perdió.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: AppSpacing.sm),
          RisegButton(
            label: 'Volver a leer los precios',
            variant: RisegButtonVariant.secondary,
            size: RisegButtonSize.compact,
            onPressed: _releer,
          ),
        ],
      ),
    );
  }

  // --- El pie --------------------------------------------------------------

  String get _cuenta {
    final cambian = _captura.cambian.length;
    final igual = _captura.quedanIgual.length;
    final programadas = _captura.programadas.length;

    if (cambian == 0) return 'Ningún precio cambia todavía';

    return [
      cambian == 1 ? '1 precio cambia' : '$cambian precios cambian',
      if (igual > 0) igual == 1 ? '1 se queda igual' : '$igual se quedan igual',
      if (programadas > 0)
        programadas == 1 ? '1 ya estaba programado' : '$programadas ya estaban programados',
    ].join(' · ');
  }

  Widget _pie() {
    final colors = context.colors;
    final falta = _captura.falta;
    final cuantos = _captura.cambian.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_enResumen && falta.isNotEmpty) ...[
          Text(falta.first, style: AppTypography.caption.copyWith(color: colors.warning)),
          const SizedBox(height: AppSpacing.xs),
        ],
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _enResumen || _captura.lineas.isEmpty ? '' : _cuenta,
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  RisegButton(
                    label: 'Cancelar',
                    variant: RisegButtonVariant.ghost,
                    onPressed: _guardando ? null : _cancelar,
                  ),
                  if (_enResumen) ...[
                    RisegButton(
                      label: 'Atrás',
                      variant: RisegButtonVariant.secondary,
                      onPressed: _guardando
                          ? null
                          : () => setState(() {
                              _enResumen = false;
                              _rechazo = null;
                            }),
                    ),
                    RisegButton(
                      label: cuantos == 1 ? 'Guardar el precio' : 'Guardar los $cuantos precios',
                      loading: _guardando,
                      onPressed: _guardando ? null : _guardar,
                    ),
                  ] else
                    RisegButton(
                      label: 'Siguiente: resumen',
                      onPressed: _captura.sePuedeSeguir
                          ? () => setState(() => _enResumen = true)
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CampoDelPrecio extends StatefulWidget {
  const _CampoDelPrecio({required this.inicial, required this.alEscribir, super.key});

  final String inicial;
  final ValueChanged<String> alEscribir;

  @override
  State<_CampoDelPrecio> createState() => _CampoDelPrecioState();
}

class _CampoDelPrecioState extends State<_CampoDelPrecio> {
  late final _texto = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  // SIN RÓTULO ENCIMA: ya lo dice el encabezado de la columna. El lector de pantalla sí lo
  // necesita en cada campo.
  Widget build(BuildContext context) => Semantics(
    label: 'Precio nuevo',
    child: TextField(
      controller: _texto,
      style: AppTypography.body,
      decoration: const InputDecoration(hintText: 'Se queda igual', isDense: true),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      onChanged: widget.alEscribir,
    ),
  );
}

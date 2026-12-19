/// **UN PRÉSTAMO O DESCUENTO** (Nómina 8D, p8e-3): cuánto le falta pagar, su plan pago por pago,
/// sus abonos con su ingreso y lo que le ha pasado.
///
/// Su egreso y sus ingresos **sólo se corrigen o se cancelan desde aquí**: en Finanzas salen sin
/// esos botones. Cada botón, con su permiso, y sólo mientras está activo.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/descuentos_repositorio_http.dart';
import '../modelos/descuento.dart';
import 'dialogos_de_descuento.dart';
import 'dialogos_de_nomina.dart';
import 'piezas_de_descuento.dart';
import 'piezas_de_personal.dart';

class DescuentoWebScreen extends StatefulWidget {
  const DescuentoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.descuentoId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    this.alVerExpediente,
    this.alAbrirEgreso,
    this.alAbrirIngreso,
    super.key,
  });

  final DescuentosRepositorioHttp repositorio;
  final String empresaId;
  final String descuentoId;
  final PermisosDeDescuentos permisos;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Nulo si no puede ver Personal: el nombre, sin enlace.
  final ValueChanged<String>? alVerExpediente;

  /// Nulos si no puede ver Finanzas: el folio se ve, sin enlace.
  final ValueChanged<String>? alAbrirEgreso;
  final ValueChanged<String>? alAbrirIngreso;

  @override
  State<DescuentoWebScreen> createState() => _DescuentoState();
}

class _DescuentoState extends State<DescuentoWebScreen> {
  DetalleDeDescuento? _detalle;
  List<SucesoDeDescuento>? _historial;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(DescuentoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.descuentoId != widget.descuentoId || antes.empresaId != widget.empresaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.descuentoId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.detalle(widget.empresaId, id);

    if (!mounted || id != widget.descuentoId) return;

    leido.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.id, d.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historial(widget.empresaId, id);

    if (!mounted || id != widget.descuentoId) return;

    // SIN HISTORIAL SE VE TODO LO DEMÁS: la tarjeta lo dice. Lo más reciente primero.
    final enOrden = leido.when(ok: (h) => [...h], failure: (_) => <SucesoDeDescuento>[])
      ..sort((a, b) => (b.cuando ?? DateTime(0)).compareTo(a.cuando ?? DateTime(0)));
    setState(() => _historial = enOrden);
  }

  void _poner(DetalleDeDescuento d) {
    setState(() {
      _detalle = d;
      _historial = null;
    });
    _leerHistorial(d.id);
  }

  DondeDescuento? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  /// Abre un cuadro; si quedó, se pinta como quedó. **También si se salió** se vuelve a leer:
  /// pudo rechazarse porque alguien más lo movió.
  Future<void> _acto(
    Future<DetalleDeDescuento?> Function(DondeDescuento donde, DetalleDeDescuento d) abrir,
    String exito,
  ) async {
    final donde = _donde;
    final d = _detalle;
    if (donde == null || d == null) return;

    final hecho = await abrir(donde, d);

    if (!mounted) return;
    if (hecho == null) return _cargar();

    _poner(hecho);
    RisegFeedback.showSuccess(context, exito);
  }

  void _abonar() => _acto(
    (donde, d) => mostrarAbonarDescuento(context, donde: donde, descuento: d),
    'Se registró el abono.',
  );

  void _reprogramar() => _acto(
    (donde, d) => mostrarReprogramarDescuento(context, donde: donde, descuento: d),
    'El plan quedó reprogramado.',
  );

  void _corregir() => _acto(
    (donde, d) => mostrarCorregirDescuento(context, donde: donde, descuento: d),
    'Quedó corregido.',
  );

  void _cancelar() => _acto(
    (donde, d) => mostrarCancelarDescuento(context, donde: donde, descuento: d),
    'El saldo quedó cancelado.',
  );

  void _corregirAbono(AbonoDeDescuento a) => _acto(
    (donde, d) => mostrarCorregirAbono(context, donde: donde, descuento: d, abono: a),
    'El abono quedó corregido.',
  );

  void _cancelarAbono(AbonoDeDescuento a) => _acto(
    (donde, d) => mostrarCancelarAbono(context, donde: donde, descuento: d, abono: a),
    'El abono quedó cancelado.',
  );

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_detalle, _fallo)) {
      (final d?, _) => _contenido(d),
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo abrir el descuento',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Ya no está en esta empresa.'
            : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Descuentos', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeDescuento d) {
    final tarjetas = [_plan(d), _historialDe()];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('descuento-volver'),
              onPressed: widget.alVolver,
              icon: const Icon(Icons.chevron_left, size: 18),
              label: const Text('Descuentos'),
            ),
          ),
          _portada(d),
          if (d.cancelacion case final c?)
            CajaDeAviso(
              key: const Key('descuento-cancelado'),
              mensaje: [
                'Se canceló el saldo',
                if (c.cuando case final x?) ' el ${fechaCorta(x)}',
                if (c.quien case final q?) ' · $q',
                ': ${c.motivo}',
              ].join(),
            ),
          if (d.activo && d.seFueEl != null)
            AvisoConIcono(
              key: const Key('descuento-ya-no-esta'),
              icono: Icons.person_off_outlined,
              titulo: '${d.nombre} ya no está',
              detalle:
                  'Se dio de baja el ${diaDePagoCorto(d.seFueEl!)}: ya no entra a ninguna nómina. Puedes '
                  'cobrarle con un abono o cancelar el saldo con su motivo.',
            )
          else if (d.activo && d.calendario == null)
            const CajaDeAviso(
              key: Key('descuento-sin-calendario'),
              mensaje:
                  'No tiene calendario de pago: no entra a ninguna nómina hasta que se le asigne uno en '
                  'Nómina › Cómo pagas.',
            ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 980
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.md,
                    children: tarjetas,
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.md,
                    children: [Expanded(flex: 3, child: tarjetas[0]), Expanded(flex: 2, child: tarjetas[1])],
                  ),
          ),
          if (d.abonos.isNotEmpty) _abonos(d),
          Text(
            'Un pago se cuenta como cobrado cuando se le paga esa nómina. Si se cancela el pago de la '
            'nómina, el pago del ${d.esPrestamo ? 'préstamo' : 'descuento'} vuelve a «En la nómina».',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _portada(DetalleDeDescuento d) {
    String dinero(int m) => importeEnPantalla(m, d.moneda);
    final puede = widget.guardia != null && d.activo;
    final avance = d.importeMenores <= 0 ? 0.0 : (d.cobradoMenores / d.importeMenores).clamp(0.0, 1.0);
    final enLaNomina = d.enLaNomina;
    final egreso = d.egreso;
    final abrirEgreso = widget.alAbrirEgreso;

    final entrego = Vidrio(
      'Se le entregó',
      key: const Key('descuento-se-le-entrego'),
      valor: dinero(d.importeMenores),
      nota: [
        diaDePagoCorto(d.entregado),
        if (d.esPrestamo) ...[
          if (d.cuenta?.nombre ?? egreso?.cuenta case final c?) c,
          if (egreso case final e?) e.cancelado ? '${e.folio} (cancelado)' : e.folio,
        ] else if (d.concepto case final c?)
          c,
      ].join(' · '),
      grande: true,
    );

    final vidrios = [
      switch ((egreso, abrirEgreso)) {
        (final e?, final abrir?) => InkWell(
          key: Key('descuento-egreso-${e.id}'),
          onTap: () => abrir(e.id),
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          child: entrego,
        ),
        _ => entrego,
      },
      Vidrio(
        'Cobrado',
        key: const Key('descuento-cobrado'),
        valor: dinero(d.cobradoMenores),
        nota: '${d.pagosCobrados} de ${d.pagos} ${d.pagos == 1 ? 'pago' : 'pagos'}'
            '${d.porAbonosMenores > 0 ? ' · ${dinero(d.porAbonosMenores)} en abonos' : ''}',
        grande: true,
      ),
      Vidrio(
        'En la nómina',
        key: const Key('descuento-en-la-nomina'),
        valor: dinero(d.enNominaMenores),
        nota: switch (enLaNomina) {
          PagoDelPlan(nomina: final n?, porDecidir: true) => '$n · por decidir antes de cerrarla',
          PagoDelPlan(nomina: final n?, cobraMenores: 0) => '$n · esta vez no se cobra: pasa al final',
          PagoDelPlan(nomina: final n?, :final cobraMenores, :final importeMenores) when cobraMenores < importeMenores =>
            '$n · se cobra una parte; el resto pasa al final',
          PagoDelPlan(nomina: final n?) => '$n · se cobra al pagarla',
          _ => 'Ninguna por ahora',
        },
        grande: true,
      ),
      Vidrio(
        'Termina',
        key: const Key('descuento-termina'),
        valor: switch (d.termina) {
          final t? when d.activo => diaDePagoCorto(t),
          _ => '—',
        },
        nota: d.activo ? 'si no cambia nada' : d.estado.nombre.toLowerCase(),
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('descuento-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,
                  children: [
                    RotuloClaro('${d.folio} · ${d.queEs}'),
                    Row(
                      spacing: AppSpacing.sm,
                      children: [
                        InicialesRedondas(id: d.empleadoId, nombre: d.nombre, lado: 40),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(d.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  TextoClaro(
                                    [
                                      'No. ${d.numero}',
                                      if (d.calendario case final c?) c,
                                      if (d.frecuencia case final f?) f,
                                    ].join(' · '),
                                  ),
                                  if (widget.alVerExpediente case final ver?) ...[
                                    const TextoClaro(' · '),
                                    InkWell(
                                      key: const Key('descuento-expediente'),
                                      onTap: () => ver(d.empleadoId),
                                      child: Text(
                                        'ver su expediente',
                                        style: AppTypography.body.copyWith(
                                          color: Colors.white,
                                          decoration: TextDecoration.underline,
                                          decorationColor: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PildoraClara(
                d.seFueEl != null && d.activo ? 'Ya no está' : d.estado.nombre,
                key: const Key('descuento-estado'),
                icono: d.activo ? Icons.check_circle_outline : Icons.block,
                buena: d.activo && d.seFueEl == null,
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,
                  children: [
                    const TextoClaro('Le falta pagar'),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: AppSpacing.sm,
                      children: [
                        DineroEnGrande(d.saldoMenores, moneda: d.moneda, tamano: 40),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            'de ${dinero(d.importeMenores)}',
                            style: AppTypography.heading3.copyWith(color: AppColors.sobreAzulTexto),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 430,
                      child: ClipRRect(
                        borderRadius: AppRadius.fullRadius,
                        child: LinearProgressIndicator(
                          key: const Key('descuento-avance'),
                          value: avance,
                          minHeight: 10,
                          backgroundColor: Colors.white.withValues(alpha: 0.15),
                          color: AppColors.sobreAzulVerde,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (puede)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (widget.permisos.corregir && d.pendienteMenores > 0) ...[
                      BotonDePortada(
                        key: const Key('descuento-abonar'),
                        texto: 'Abonar',
                        icono: Icons.call_received,
                        contorno: true,
                        alPulsar: _abonar,
                      ),
                      BotonDePortada(
                        key: const Key('descuento-reprogramar'),
                        texto: 'Reprogramar',
                        icono: Icons.event_outlined,
                        contorno: true,
                        alPulsar: _reprogramar,
                      ),
                    ],
                    if (widget.permisos.corregir)
                      BotonDePortada(
                        key: const Key('descuento-corregir'),
                        texto: 'Corregir',
                        icono: Icons.edit_outlined,
                        contorno: true,
                        alPulsar: _corregir,
                      ),
                    if (widget.permisos.cancelar)
                      BotonDePortada(
                        key: const Key('descuento-cancelar'),
                        texto: 'Cancelar el saldo',
                        icono: Icons.cancel_outlined,
                        contorno: true,
                        alPulsar: _cancelar,
                      ),
                  ],
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(
                    spacing: AppSpacing.sm,
                    children: [for (final v in vidrios) Expanded(child: v)],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _plan(DetalleDeDescuento d) {
    final colors = context.colors;
    final muda = AppTypography.caption.copyWith(color: colors.textMuted);

    return RisegTarjeta(
      hijo: RisegTableBase<PagoDelPlan>(
        key: const Key('descuento-plan'),
        loading: false,
        rows: d.plan,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        emptyState: const RisegEmptyState(
          icon: Icons.event_note_outlined,
          title: 'Sin pagos',
          message: 'Todavía no tiene un plan de pagos.',
        ),
        columns: [
          RisegColumn(
            label: 'PAGO',
            width: 90,
            cellBuilder: (p) => Text(switch (p.numero) {
              final n? => '$n de ${p.de}',
              null => p.origen == 'resto' ? 'Al final' : '—',
            }),
          ),
          RisegColumn(
            label: 'NÓMINA',
            cellBuilder: (p) => switch (p.nomina) {
              final n? => Text(p.enBorrador ? '$n · borrador' : n),
              null => const Text('—'),
            },
          ),
          RisegColumn(
            label: 'FECHA',
            width: 130,
            cellBuilder: (p) => switch (p.dia) {
              final f? when p.estimado => ArribaYAbajo(diaDePagoCorto(f), 'estimada'),
              final f? => Text(diaDePagoCorto(f)),
              null => const Text('—'),
            },
          ),
          RisegColumn(
            label: 'IMPORTE',
            width: 120,
            alignment: TextAlign.right,
            cellBuilder: (p) => Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  importeEnPantalla(p.importeMenores, d.moneda),
                  style: AppTypography.bodyStrong.copyWith(
                    fontFeatures: AppTypography.dataFeatures,
                    decoration: p.estado == EstadoDePagoDelPlan.cancelado ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (p.cobraMenores > 0 && p.cobraMenores < p.importeMenores)
                  Text('cobra ${importeEnPantalla(p.cobraMenores, d.moneda)}', style: muda),
              ],
            ),
          ),
          RisegColumn(
            label: 'ESTADO',
            width: 140,
            cellBuilder: (p) => EtiquetaDePago(p),
          ),
        ],
      ),
    );
  }

  Widget _historialDe() {
    final colors = context.colors;
    final historial = _historial;

    return TarjetaConIcono(
      key: const Key('descuento-historial'),
      icono: Icons.history,
      titulo: 'Historial',
      child: switch (historial) {
        null => const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Center(child: CircularProgressIndicator()),
        ),
        [] => Text(
          'Todavía no hay nada que contar.',
          style: AppTypography.body.copyWith(color: colors.textMuted),
        ),
        final h => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, e) in h.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(
                  border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.nombre, style: AppTypography.bodyStrong),
                    Text(
                      [
                        if (e.quien case final q?) q,
                        if (e.cuando case final c?) fechaYHora(c),
                        ...e.cambios,
                      ].join(' · '),
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                    if (e.motivo case final m?)
                      Text('Motivo: $m', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
          ],
        ),
      },
    );
  }

  Widget _abonos(DetalleDeDescuento d) {
    final colors = context.colors;
    final puede = widget.guardia != null && !d.cancelado;
    final abrir = widget.alAbrirIngreso;

    return TarjetaConIcono(
      key: const Key('descuento-abonos'),
      icono: Icons.call_received,
      titulo: 'Abonos fuera de nómina',
      subtitulo: 'Cada uno es un ingreso en Finanzas; se corrige o se cancela desde aquí',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, a) in d.abonos.indexed)
            Container(
              key: Key('descuento-abono-${a.id}'),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle)),
              ),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  IconoDeDinero(Icons.call_received, tono: a.cancelado ? TonoDeDinero.naranja : TonoDeDinero.azul),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${diaDePagoCorto(a.pagadoEl)} · ${a.forma.nombre}'
                          '${a.cuenta == null ? '' : ' · ${a.cuenta!.nombre}'}',
                          style: AppTypography.bodyStrong,
                        ),
                        Text(
                          [
                            if (a.notas case final n?) n,
                            if (a.registradoPor case final r?) 'registró $r',
                            if (a.cancelacion case final c?) 'cancelado: ${c.motivo}',
                          ].join(' · '),
                          style: AppTypography.caption.copyWith(color: colors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        importeEnPantalla(a.importeMenores, d.moneda),
                        style: AppTypography.bodyStrong.copyWith(
                          fontFeatures: AppTypography.dataFeatures,
                          decoration: a.cancelado ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      switch ((a.ingresoFolio, a.ingresoId, abrir)) {
                        (final f?, final id?, final ir?) => InkWell(
                          key: Key('descuento-ingreso-$id'),
                          onTap: () => ir(id),
                          child: Text(
                            f,
                            style: AppTypography.caption.copyWith(
                              color: colors.accentText,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                        (final f?, _, _) => Text(f, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                        _ => const SizedBox.shrink(),
                      },
                    ],
                  ),
                  if (puede && !a.cancelado) ...[
                    if (widget.permisos.corregir)
                      IconButton(
                        key: Key('descuento-abono-${a.id}-corregir'),
                        tooltip: 'Corregir el abono',
                        onPressed: () => _corregirAbono(a),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                      ),
                    if (widget.permisos.cancelar)
                      IconButton(
                        key: Key('descuento-abono-${a.id}-cancelar'),
                        tooltip: 'Cancelar el abono',
                        onPressed: () => _cancelarAbono(a),
                        icon: const Icon(Icons.cancel_outlined, size: 20),
                      ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

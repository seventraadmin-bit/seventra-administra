import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/complementos_de_pago.dart';
import '../modelos/documentos.dart';
import 'piezas_de_cumple.dart';

/// **COMPLEMENTOS DE PAGO (REP, 0134)**: cada factura PPD que el cliente marcó pagada, con su
/// parcialidad, lo pagado, el saldo que queda y si ya llegó su complemento.
///
/// * Del lado del proveedor ([delCliente] falso) va en el detalle del documento «Complemento de
///   pago», sólo con el mes de ese documento ([periodo]).
/// * Del lado del cliente va en la ficha del proveedor, con todos los meses y el aviso
///   «Complemento de pago pendiente» cuando falta alguno. Los importes sólo se ven si el servidor
///   los manda (`amountsVisible`, con «Ver importes y facturas»), igual que en las facturas.
///
/// Cuándo vence lo dice el servidor (día 5 del mes siguiente al pago, o el hábil que sigue): aquí
/// no se calcula ninguna fecha.
class ComplementosDePagoTarjeta extends StatefulWidget {
  const ComplementosDePagoTarjeta({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    required this.delCliente,
    this.periodo,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;

  /// Verdadero: la ve el cliente (`/suppliers/…`). Falso: el proveedor (`/clients/…`).
  final bool delCliente;

  /// Sólo este mes (`yyyy-MM`); nulo, todos.
  final String? periodo;

  @override
  State<ComplementosDePagoTarjeta> createState() => _ComplementosDePagoTarjetaState();
}

class _ComplementosDePagoTarjetaState extends State<ComplementosDePagoTarjeta> {
  ComplementosDePago? _datos;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);
    final Result<ComplementosDePago> r = widget.delCliente
        ? await widget.repositorio.complementosDelProveedor(widget.empresaId, widget.ligaId)
        : await widget.repositorio.complementosParaElCliente(widget.empresaId, widget.ligaId);
    if (!mounted) return;
    setState(() => r.when(ok: (d) => _datos = d, failure: (f) => _fallo = f));
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: RisegTarjeta(
      key: const Key('cumple-complementos-de-pago'),
      titulo: 'Complementos de pago',
      hijo: switch ((_fallo, _datos)) {
        (final Failure f, _) => RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudieron cargar los complementos de pago',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
        (_, null) => const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
        (_, final ComplementosDePago d) => _contenido(context, d),
      },
    ),
  );

  Widget _contenido(BuildContext context, ComplementosDePago d) {
    final colors = context.colors;
    final periodo = widget.periodo;
    final meses = [
      for (final m in d.meses)
        if ((periodo == null || m.periodo == periodo) && (m.facturas.isNotEmpty || m.complementos.isNotEmpty)) m,
    ];
    final avisos = [for (final a in d.avisos) if (periodo == null || a.periodo == periodo) a];
    final pendientes = widget.delCliente ? d.pendientes.where((m) => m.facturas.isNotEmpty).toList() : const <MesDelComplemento>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        if (pendientes.isNotEmpty) _AvisoPendiente(pendientes),
        Text(
          widget.delCliente
              ? 'Tu proveedor lo entrega por cada pago que marcas de una factura PPD (pago en parcialidades o diferido).'
              : 'Se pide por cada pago que tu cliente marca de una factura PPD: un complemento por cada pago.',
          style: AppTypography.body.copyWith(color: colors.textMuted),
        ),
        if (meses.isEmpty)
          Text(
            widget.delCliente
                ? 'Todavía no hay complementos de pago por entregar.'
                : 'Tu cliente todavía no marca pagos de facturas PPD en este mes.',
            key: const Key('cumple-rep-vacio'),
            style: AppTypography.body,
          ),
        for (final m in meses)
          _Mes(
            mes: m,
            importesVisibles: d.importesVisibles,
            delCliente: widget.delCliente,
            conTitulo: periodo == null,
          ),
        for (final a in avisos)
          Text(
            a.texto,
            key: Key('cumple-rep-aviso-${a.codigo}-${a.folio ?? ''}'),
            style: AppTypography.caption.copyWith(color: colors.warning, fontWeight: FontWeight.w600),
          ),
      ],
    );
  }
}

class _AvisoPendiente extends StatelessWidget {
  const _AvisoPendiente(this.meses);

  final List<MesDelComplemento> meses;

  @override
  Widget build(BuildContext context) {
    final detalle = [
      for (final m in meses)
        [
          'Del pago de ${MesDeCumple.enPalabras(m.periodo)}',
          if (m.vence case final v?) 'entrega a más tardar el ${fechaDeNegocioCorta(v)}',
        ].join(', '),
    ].join(' · ');
    return Container(
      key: const Key('cumple-rep-pendiente'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.colors.warning.withValues(alpha: 0.08),
        border: Border(left: BorderSide(color: context.colors.warning, width: 3)),
      ),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(Icons.receipt_long_outlined, color: context.colors.warning),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Complemento de pago pendiente', style: AppTypography.bodyStrong),
                Text('$detalle.', style: AppTypography.body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Mes extends StatelessWidget {
  const _Mes({required this.mes, required this.importesVisibles, required this.delCliente, required this.conTitulo});

  final MesDelComplemento mes;
  final bool importesVisibles;
  final bool delCliente;
  final bool conTitulo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tono = switch (mes.estado) {
      EstadoDelComplemento.entregado => RisegStatusTone.success,
      EstadoDelComplemento.enRevision => RisegStatusTone.info,
      EstadoDelComplemento.pendiente => RisegStatusTone.warning,
    };
    final enRevision = [for (final c in mes.complementos) if (c.porRevisar) c];

    return Container(
      key: Key('cumple-rep-mes-${mes.periodo}'),
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (conTitulo)
                Text('Pagos de ${MesDeCumple.enPalabras(mes.periodo)}', style: AppTypography.bodyStrong),
              RisegStatusBadge(label: mes.estado.nombre, tone: tono),
              if (mes.vence case final v?)
                Text(
                  'Vence el ${fechaDeNegocioCorta(v)}',
                  key: Key('cumple-rep-vence-${mes.periodo}'),
                  style: AppTypography.body.copyWith(color: colors.textMuted),
                ),
            ],
          ),
          for (final f in mes.facturas)
            _Factura(
              factura: f,
              parcialidad: mes.parcialidadDe(f),
              estado: mes.estadoDe(f),
              importesVisibles: importesVisibles,
              delCliente: delCliente,
            ),
          for (final c in enRevision)
            Text(
              'Un complemento está en revisión con SEVENTRA${c.motivo == null ? '.' : ': ${c.motivo}'}',
              key: Key('cumple-rep-revision-${c.archivoId ?? c.documentoId}'),
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
        ],
      ),
    );
  }
}

class _Factura extends StatelessWidget {
  const _Factura({
    required this.factura,
    required this.parcialidad,
    required this.estado,
    required this.importesVisibles,
    required this.delCliente,
  });

  final FacturaPagada factura;
  final int? parcialidad;
  final EstadoDeLaFactura estado;
  final bool importesVisibles;
  final bool delCliente;

  @override
  Widget build(BuildContext context) {
    final f = factura;
    final colors = context.colors;
    String dinero(int? c) => c == null ? '—' : dineroEnPantalla(c, f.moneda);
    final tono = switch (estado) {
      EstadoDeLaFactura.aceptado => RisegStatusTone.success,
      EstadoDeLaFactura.enRevision => RisegStatusTone.info,
      EstadoDeLaFactura.falta => RisegStatusTone.warning,
    };

    return Container(
      key: Key('cumple-rep-factura-${f.facturaId}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Wrap(
            spacing: AppSpacing.xl,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _dato(context, 'Factura', f.nombre),
              _dato(context, 'Parcialidad', parcialidad?.toString() ?? '—'),
              if (importesVisibles) ...[
                _dato(context, 'Pagado', dinero(f.pagadoEnElMes)),
                _dato(context, 'Saldo que queda', dinero(f.saldo)),
              ],
              RisegStatusBadge(label: estado.nombre, tone: tono),
            ],
          ),
          if (f.quedaSaldo)
            Text(
              delCliente
                  ? 'Se vuelve a pedir cuando marques el siguiente pago.'
                  : 'Se vuelve a pedir cuando tu cliente marque el siguiente pago.',
              key: Key('cumple-rep-saldo-${f.facturaId}'),
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
        ],
      ),
    );
  }

  Widget _dato(BuildContext context, String nombre, String valor) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(nombre, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
      Text(valor, style: AppTypography.bodyStrong),
    ],
  );
}


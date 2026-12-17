import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/reporte_de_cobranza.dart';
import 'piezas_de_documento.dart';
import 'reportes_web_screen.dart' show porcentajeEnPantalla;

/// La cobranza de un mes en una moneda (f7-1): cuánto había que cobrar, cuánto entró, y cuenta
/// por cuenta. **Lo de meses anteriores va en sus propios renglones**, nunca revuelto.
class CobranzaDelMesEnPantalla extends StatelessWidget {
  const CobranzaDelMesEnPantalla({
    required this.reporte,
    required this.moneda,
    required this.sinTotal,
    required this.alAbrirCuenta,
    required this.alVerLaAgenda,
    super.key,
  });

  final CobranzaDelMes reporte;
  final CobranzaPorMoneda moneda;

  /// Faltan de emitir y no se sabe por cuánto.
  final int sinTotal;

  final ValueChanged<String> alAbrirCuenta;
  final ValueChanged<DiaDeNegocio>? alVerLaAgenda;

  String get _mes => mesCompleto(reporte.mes);

  String _dinero(int menores) => importeEnPantalla(menores, moneda.moneda);

  String get _hasta => reporte.corte == DiaDeNegocio.hoy()
      ? 'Hasta hoy, ${fechaDeNegocioCorta(reporte.corte)}'
      : 'Hasta el ${fechaDeNegocioCorta(reporte.corte)}';

  /// «Falta emitir 1 documento de enero, por $27,840.00. Se suma cuando registres su emisión.»
  String? get _porEmitir {
    final (:cuantas, :menores) = moneda.porEmitir;
    if (cuantas + sinTotal == 0) return null;

    final todos = cuantas + sinTotal;
    final cuales = todos == 1
        ? 'Falta emitir 1 documento de $_mes'
        : 'Faltan $todos documentos de $_mes por emitir';
    final cuanto = switch ((cuantas, sinTotal)) {
      (_, 0) => ', por ${_dinero(menores)}.',
      (0, 1) => ', y todavía no tiene un total.',
      (0, _) => ', y todavía no tienen un total.',
      _ =>
        ', por ${_dinero(menores)} sin contar '
            '${sinTotal == 1 ? 'uno que todavía no tiene' : '$sinTotal que todavía no tienen'} '
            'un total.',
    };

    return '$cuales$cuanto ${todos == 1 ? 'Se suma' : 'Se suman'} cuando registres su emisión.';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.md,
    children: [
      RisegKpiGrid(
        children: [
          CifraDeDinero(
            'TOTAL A COBRAR',
            menores: moneda.totalMenores,
            moneda: moneda.moneda,
            nota: moneda.anteriorMenores == 0
                ? 'Todo del mes'
                : '${_dinero(moneda.cargosMenores)} del mes + '
                      '${_dinero(moneda.anteriorMenores)} de antes',
          ),
          CifraDeDinero(
            'COBRADO',
            menores: moneda.pagadoMenores,
            moneda: moneda.moneda,
            nota: _hasta,
          ),
          CifraDeDinero(
            'FALTA POR COBRAR',
            menores: moneda.faltaMenores,
            moneda: moneda.moneda,
            nota: switch (moneda.clientesQueDeben) {
              0 => 'Nadie debe',
              1 => '1 cliente',
              final n => '$n clientes',
            },
          ),
          CifraGrande(
            'COBRANZA',
            valor: porcentajeEnPantalla(moneda.porcentaje),
            nota: moneda.porcentaje == null
                ? 'No hay nada que cobrar'
                : 'Lo cobrado entre el total',
          ),
        ],
      ),
      if (_porEmitir case final t?) _aviso(context, t),
      RisegTarjeta(
        hijo: moneda.renglones.isEmpty
            ? RisegEmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'Nada que cobrar en $_mes',
                message:
                    'Aquí salen las facturas y los recibos que emitas en el mes, y lo que haya '
                    'quedado a deber de antes.',
              )
            : _tabla(context),
      ),
    ],
  );

  Widget _aviso(BuildContext context, String texto) {
    final colors = context.colors;

    return Container(
      key: const Key('reportes-por-emitir'),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.infoBg,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.info.withValues(alpha: 0.3)),
      ),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(Icons.info_outline, size: 18, color: colors.info),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.xs,
              children: [
                Text(texto, style: AppTypography.body.copyWith(color: colors.info)),
                if (alVerLaAgenda case final ver?)
                  InkWell(
                    key: const Key('reportes-ver-agenda'),
                    onTap: () => ver(reporte.mes),
                    child: Text(
                      'Ver en la Agenda',
                      style: AppTypography.bodyStrong.copyWith(color: colors.accentText),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // Cuenta por cuenta
  // =========================================================================

  Widget _tabla(BuildContext context) {
    final colors = context.colors;
    final delMes = [for (final r in moneda.renglones) if (!r.deAntes) r];
    final deAntes = [for (final r in moneda.renglones) if (r.deAntes) r];
    final titulo = AppTypography.label.copyWith(color: colors.textMuted);

    Widget encabezado(String t) => Text(t, style: titulo);

    Widget grupo(String t) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        border: Border(bottom: BorderSide(color: colors.borderSubtle)),
      ),
      child: Text(t, style: AppTypography.bodyStrong.copyWith(color: colors.textMuted)),
    );

    return LayoutBuilder(
      builder: (context, caja) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: math.max(caja.maxWidth, 1020),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _celdas(
                [
                  encabezado('CLIENTE'),
                  encabezado('DOCUMENTO'),
                  encabezado('CARGO DEL MES'),
                  encabezado('SALDO ANTERIOR'),
                  encabezado('PAGADO'),
                  encabezado('FALTA'),
                  encabezado('CÓMO VA'),
                ],
              ),
              Divider(height: 1, color: colors.borderSubtle),
              if (delMes.isNotEmpty) grupo('De $_mes'),
              for (final r in delMes) _renglon(context, r),
              if (deAntes.isNotEmpty) grupo('De meses anteriores'),
              for (final r in deAntes) _renglon(context, r),
              Divider(height: 2, thickness: 2, color: colors.borderInteractive),
              KeyedSubtree(
                key: Key('reportes-total-${moneda.moneda}'),
                child: _celdas([
                  const Text('Total', style: AppTypography.bodyStrong),
                  const SizedBox.shrink(),
                  _importe(moneda.cargosMenores, fuerte: true),
                  _importe(moneda.anteriorMenores, fuerte: true),
                  _importe(moneda.pagadoMenores, fuerte: true),
                  _importe(moneda.faltaMenores, fuerte: true),
                  const SizedBox.shrink(),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _anchos = [4, 4, 3, 3, 3, 3, 3];

  /// Las de dinero, del tercero al sexto, van a la derecha.
  Widget _celdas(List<Widget> celdas) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        for (final (i, c) in celdas.indexed)
          Expanded(
            flex: _anchos[i],
            child: Align(
              alignment: i >= 2 && i <= 5 ? Alignment.centerRight : Alignment.centerLeft,
              child: c,
            ),
          ),
      ],
    ),
  );

  Widget _importe(int menores, {bool fuerte = false}) => Text(
    _dinero(menores),
    style: (fuerte ? AppTypography.bodyStrong : AppTypography.body).copyWith(
      fontFeatures: AppTypography.dataFeatures,
    ),
  );

  Widget _renglon(BuildContext context, RenglonDelMes r) {
    final colors = context.colors;
    final yaVencio = r.vence.diasDesde(reporte.corte) < 0;

    return InkWell(
      key: Key('reportes-cuenta-${r.cuentaId}'),
      hoverColor: colors.accentSoftBg,
      onTap: () => alAbrirCuenta(r.cuentaId),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.borderSubtle)),
        ),
        child: _celdas([
          DosRenglones(
            r.cliente,
            r.servicios.length == 1 ? r.servicios.single : '${r.servicios.length} servicios',
            estilo: AppTypography.bodyStrong,
          ),
          DosRenglones(
            r.folio,
            '${yaVencio ? 'Vencía' : 'Vence'} el ${fechaDeNegocioCorta(r.vence)}',
            estilo: AppTypography.bodyStrong,
            colorDeArriba: colors.accentText,
          ),
          if (r.deAntes) const SizedBox.shrink() else _importe(r.cargoMenores),
          if (r.deAntes) _importe(r.anteriorMenores) else const SizedBox.shrink(),
          _importe(r.pagadoMenores),
          _importe(r.faltaMenores, fuerte: true),
          _comoVa(r),
        ]),
      ),
    );
  }

  Widget _comoVa(RenglonDelMes r) => switch (r.estado) {
    EstadoDeCuenta.pagada => const RisegStatusBadge(
      label: 'Pagada',
      tone: RisegStatusTone.success,
    ),
    EstadoDeCuenta.vencida => RisegStatusBadge(
      label: 'Vencida · ${r.diasDeAtraso == 1 ? '1 día' : '${r.diasDeAtraso} días'}',
      tone: RisegStatusTone.error,
    ),
    _ when r.conPagoParcial => const RisegStatusBadge(
      label: 'Pago parcial',
      tone: RisegStatusTone.warning,
    ),
    final e => RisegStatusBadge(label: e.nombre, tone: RisegStatusTone.info),
  };
}

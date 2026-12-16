import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/reporte_de_cobranza.dart';
import 'piezas_de_documento.dart';
import 'reportes_web_screen.dart' show porcentajeEnPantalla;

String _cuentas(int n) => n == 1 ? '1 cuenta' : '$n cuentas';
String _clientes(int n) => n == 1 ? '1 cliente' : '$n clientes';
String _dias(int n) => n == 1 ? '1 día' : '$n días';

/// Lo que te deben hoy en una moneda (f7-2): desde cuándo, cuándo se espera y quién.
class CarteraEnPantalla extends StatelessWidget {
  const CarteraEnPantalla(this.reporte, {required this.alVerCuentasDe, super.key});

  final CarteraDelReporte reporte;
  final ValueChanged<String> alVerCuentasDe;

  Cartera get _cartera => reporte.cartera;

  String _dinero(int menores) => importeEnPantalla(menores, _cartera.moneda);

  @override
  Widget build(BuildContext context) {
    final alCorriente = _cartera.porAntiguedad.first.$2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        RisegKpiGrid(
          children: [
            CifraDeDinero(
              'TE DEBEN',
              menores: _cartera.total.menores,
              moneda: _cartera.moneda,
              nota: _cartera.total.cuantas == 0
                  ? 'Ninguna cuenta'
                  : '${_cuentas(_cartera.total.cuantas)} de '
                        '${_clientes(reporte.clientes.length)}',
            ),
            CifraDeDinero(
              'VENCIDO',
              menores: _cartera.vencido.menores,
              moneda: _cartera.moneda,
              nota: _cartera.vencido.menores == 0
                  ? 'Nada vencido'
                  : '${porcentajeEnPantalla(reporte.porcentajeVencido)} de lo que te deben',
              alerta: true,
            ),
            CifraDeDinero(
              'AL CORRIENTE',
              menores: alCorriente.menores,
              moneda: _cartera.moneda,
              nota: _cuentas(alCorriente.cuantas),
            ),
            CifraGrande(
              'ATRASO PROMEDIO',
              valor: switch (reporte.atrasoPromedio) {
                null => '—',
                final n => _dias(n),
              },
              nota: reporte.atrasoPromedio == null ? 'Nada vencido' : 'Pesa más lo que más debe',
            ),
          ],
        ),
        if (_cartera.total.menores == 0)
          const RisegTarjeta(
            hijo: RisegEmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No te deben nada',
              message: 'Lo que se emita y no se haya pagado aparece aquí.',
            ),
          )
        else ...[
          _dosTarjetas(context),
          _quienDebe(context),
        ],
      ],
    );
  }

  Widget _dosTarjetas(BuildContext context) => LayoutBuilder(
    builder: (context, caja) {
      final desde = _desdeCuando(context);
      final cuando = _cuandoSeEspera(context);

      return caja.maxWidth < 900
          ? Column(spacing: AppSpacing.md, children: [desde, cuando])
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [Expanded(child: desde), Expanded(child: cuando)],
              ),
            );
    },
  );

  Widget _desdeCuando(BuildContext context) => RisegTarjeta(
    titulo: 'Desde cuándo te deben',
    hijo: Column(
      children: [
        for (final (i, (nombre, monto)) in _cartera.porAntiguedad.indexed)
          _tramo(
            context,
            // «31 A 60» ES LA ETIQUETA CORTA de Cuentas por cobrar; aquí cabe entera.
            i < 2 ? nombre : '$nombre días',
            monto,
            color: context.azulesEnEscala[i],
          ),
      ],
    ),
  );

  Widget _cuandoSeEspera(BuildContext context) => RisegTarjeta(
    titulo: 'Cuándo esperas cobrar',
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (nombre, t) in reporte.esperado)
          _tramo(
            context,
            nombre,
            t.monto,
            color: context.colors.accent,
            nota: switch (t.promesa) {
              null => null,
              final p => 'Promesa del ${fechaDeNegocioCorta(p)}',
            },
          ),
        if (reporte.sinFechaMenores > 0) ...[
          const SizedBox(height: AppSpacing.xs),
          CajaDeAviso(
            mensaje:
                '${_dinero(reporte.sinFechaMenores)} ya vencieron y no tienen promesa de pago. '
                'No se les inventa una fecha.',
          ),
        ],
      ],
    ),
  );

  /// El tramo, su barra —qué parte es de todo lo que te deben— y cuánto. **La cifra siempre se
  /// escribe**: la barra sólo ayuda a comparar.
  Widget _tramo(
    BuildContext context,
    String nombre,
    MontoDeCartera monto, {
    required Color color,
    String? nota,
  }) {
    final colors = context.colors;
    final parte = (monto.menores / _cartera.total.menores).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          SizedBox(width: 130, child: Text(nombre, style: AppTypography.body)),
          Expanded(
            child: Container(
              height: 16,
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: colors.neutralBg,
                borderRadius: BorderRadius.circular(4),
              ),
              child: monto.menores == 0
                  ? null
                  : FractionallySizedBox(
                      widthFactor: parte,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                        ),
                      ),
                    ),
            ),
          ),
          SizedBox(
            width: 160,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _dinero(monto.menores),
                  style: AppTypography.bodyStrong.copyWith(
                    fontFeatures: AppTypography.dataFeatures,
                  ),
                ),
                if (monto.cuantas > 0)
                  Text(
                    nota ?? _cuentas(monto.cuantas),
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quienDebe(BuildContext context) {
    final colors = context.colors;

    RisegColumn<DeudaDelCliente> derecha(
      String etiqueta,
      String Function(DeudaDelCliente) texto, {
      double ancho = 170,
      TextStyle estilo = AppTypography.body,
      Color? Function(DeudaDelCliente)? color,
    }) => RisegColumn(
      label: etiqueta,
      width: ancho,
      alignment: TextAlign.right,
      cellBuilder: (d) => Text(
        texto(d),
        textAlign: TextAlign.right,
        style: estilo.copyWith(
          color: color?.call(d),
          fontFeatures: AppTypography.dataFeatures,
        ),
      ),
    );

    return RisegTarjeta(
      titulo: '¿Quién no ha pagado?',
      hijo: RisegTableBase<DeudaDelCliente>(
        key: Key('reportes-quien-debe-${_cartera.moneda}'),
        rows: reporte.clientes,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        onRowTap: (d) => alVerCuentasDe(d.clienteId),
        columns: [
          RisegColumn(
            label: 'CLIENTE',
            cellBuilder: (d) => Text(
              d.cliente,
              style: AppTypography.bodyStrong.copyWith(color: colors.accentText),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          derecha('CUENTAS', (d) => '${d.cuantas}', ancho: 100),
          derecha(
            'VENCIDO',
            (d) => _dinero(d.vencidoMenores),
            color: (d) => d.vencidoMenores > 0 ? colors.error : null,
          ),
          derecha('TE DEBE', (d) => _dinero(d.saldoMenores), estilo: AppTypography.bodyStrong),
          RisegColumn(
            label: 'EL ATRASO MAYOR',
            width: 260,
            cellBuilder: (d) => Text(
              d.diasDeAtraso > 0
                  ? '${_dias(d.diasDeAtraso)} · ${d.folio}'
                  : 'Vence el ${fechaDeNegocioCorta(d.vence)}',
              style: AppTypography.body,
            ),
          ),
        ],
      ),
    );
  }
}

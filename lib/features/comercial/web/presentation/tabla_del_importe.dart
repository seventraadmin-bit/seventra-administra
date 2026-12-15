import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../modelos/cliente.dart';

/// **EL IMPORTE CONTRATADO, CON Y SIN IVA, AL MES Y POR DÍA** (dueño, 14-dic-2026).
///
/// Lo pidió en su ronda de C7-1: «donde dice el importe sin IVA, que ponga cuánto es con IVA
/// y cuánto sin IVA, y cuánto se está cobrando por día de servicio». Las imágenes que aprobó
/// son esta tabla en la ficha del cliente y en la del servicio:
///
/// |         | SIN IVA    | CON IVA    |
/// |---------|------------|------------|
/// | Al mes  | $15,862.07 | $18,400.00 |
/// | Por día | $528.74    | $613.33    |
///
/// 🚫 **LAS CUATRO CIFRAS LAS DA EL SERVIDOR**, y aquí no se multiplica ni se divide nada: el
/// IVA y el día entre 30 son reglas del negocio, y calcularlas en dos sitios daría dos
/// respuestas el día que una cambie.
///
/// ⚠️ **CONTRA UN SERVIDOR ANTERIOR** el importe llega sin desglose, y entonces se enseña la
/// cifra sola, como antes, en lugar de una tabla con huecos.
class TablaDelImporte extends StatelessWidget {
  const TablaDelImporte({required this.montos, super.key});

  /// Una por moneda. Hoy siempre una, en MXN.
  final List<Monto> montos;

  static const Key claveDeLaTabla = Key('importe-tabla');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cifra = AppTypography.body.copyWith(
      fontFeatures: AppTypography.dataFeatures,
      color: colors.textPrimary,
    );
    final cifraDelMes = AppTypography.bodyStrong.copyWith(
      fontFeatures: AppTypography.dataFeatures,
      color: colors.textPrimary,
    );
    final rotulo = AppTypography.caption.copyWith(color: colors.textMuted);
    final cabeza = AppTypography.label.copyWith(
      color: colors.textMuted,
      letterSpacing: 0.6,
    );

    Widget celda(String texto, TextStyle estilo, {bool izquierda = false}) =>
        Padding(
          padding: EdgeInsets.only(
            left: izquierda ? 0 : AppSpacing.md,
            top: 2,
            bottom: 2,
          ),
          child: Text(
            texto,
            style: estilo,
            textAlign: izquierda ? TextAlign.left : TextAlign.right,
          ),
        );

    return Column(
      key: claveDeLaTabla,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final m in montos)
          if (!m.tieneDesglose)
            Text(m.enPantalla, style: AppTypography.bodyStrong)
          else
            Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                TableRow(
                  children: [
                    const SizedBox.shrink(),
                    celda('SIN IVA', cabeza),
                    celda('CON IVA', cabeza),
                  ],
                ),
                TableRow(
                  children: [
                    celda('Al mes', rotulo, izquierda: true),
                    celda(m.cifra(m.menores), cifraDelMes),
                    celda(m.cifra(m.conIvaMenores!), cifraDelMes),
                  ],
                ),
                TableRow(
                  children: [
                    celda('Por día', rotulo, izquierda: true),
                    celda(m.cifra(m.diarioMenores!), cifra),
                    celda(m.cifra(m.diarioConIvaMenores!), cifra),
                  ],
                ),
              ],
            ),
      ],
    );
  }
}

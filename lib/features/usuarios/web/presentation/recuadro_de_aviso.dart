import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';

/// El recuadro de color con el que los cuadros de Usuarios dicen algo importante.
///
/// [destacado] va en negritas al principio: es la parte que se lee si sólo se lee una.
class RecuadroDeAviso extends StatelessWidget {
  const RecuadroDeAviso({
    required this.mensaje,
    this.destacado,
    this.tono = RisegStatusTone.info,
    super.key,
  });

  final String? destacado;
  final String mensaje;
  final RisegStatusTone tono;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final (color, fondo, icono) = switch (tono) {
      RisegStatusTone.warning => (
        colors.warning,
        colors.warningBg,
        Icons.warning_amber_outlined,
      ),
      RisegStatusTone.error => (colors.error, colors.errorBg, Icons.error_outline),
      _ => (colors.info, colors.infoBg, Icons.info_outline),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 18, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (destacado case final d?)
                    TextSpan(
                      text: '$d ',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  TextSpan(text: mensaje),
                ],
              ),
              style: AppTypography.caption.copyWith(color: colors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

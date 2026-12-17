import 'package:flutter/material.dart';

import '../theme_context.dart';
import '../tokens/app_color_scheme.dart';
import '../tokens/app_spacing.dart';
import '../tokens/app_typography.dart';

/// Una opción seleccionable de [RisegSelect].
class RisegSelectItem<T> {
  const RisegSelectItem({required this.value, required this.label, this.icono, this.detalle});

  final T value;
  final String label;

  /// Con [detalle], lo que ayuda a escoger: «Tiene $7,250.00». **Sólo con la lista abierta**;
  /// ya elegida se ve su nombre.
  final IconData? icono;
  final String? detalle;
}

/// Selector oficial de RISEG ONE — reemplaza cualquier necesidad futura de
/// un dropdown hand-rolled.
///
/// Compone sobre `DropdownButtonFormField<T>` para heredar automáticamente
/// el mismo `InputDecorationTheme` (bordes, color de foco, de error) que ya
/// usa `RisegTextField`, con la misma etiqueta estática arriba del campo en
/// vez del label flotante de Material — misma API reducida que
/// `RisegTextField` (label/errorText/enabled), para que ambos se sientan
/// como el mismo sistema.
class RisegSelect<T> extends StatelessWidget {
  const RisegSelect({
    required this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    this.hint,
    this.helperText,
    this.helperMaxLines = 2,
    this.errorText,
    this.enabled = true,
    super.key,
  });

  final String label;
  final List<RisegSelectItem<T>> items;
  final T? value;

  /// `null` cuando [enabled] es `false` deshabilita el control — mismo
  /// convenio que el resto del Design System (ver `RisegButton.onPressed`).
  final ValueChanged<T?>? onChanged;
  final String? hint;
  final String? helperText;

  /// Cuántas líneas puede ocupar la ayuda.
  ///
  /// ⚠️ **SIN ESTO MATERIAL LA CORTA A UNA SOLA**, y es el mismo fallo que ya se
  /// corrigió en `RisegTextField`: `helperMaxLines` vale 1 por omisión, así que una
  /// ayuda de dos frases sale como media frase con puntos suspensivos. Se descubrió
  /// en la pantalla de Puestos, donde la ayuda del tipo explica qué es operativo y
  /// qué es administrativo y se veía una línea.
  ///
  /// **2 por omisión**, igual que el campo de texto. Una ayuda más larga lo pide
  /// explícitamente, y así se ve en el diff que alguien decidió ocupar ese espacio.
  final int helperMaxLines;

  final String? errorText;
  final bool enabled;

  Widget _renglon(AppColorScheme colors, RisegSelectItem<T> item) => Row(
    spacing: AppSpacing.xs,
    children: [
      if (item.icono case final i?) Icon(i, size: 19, color: colors.textMuted),
      Expanded(child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
      if (item.detalle case final d?)
        Text(d, style: AppTypography.caption.copyWith(color: colors.textMuted)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final conDetalle = items.any((i) => i.icono != null || i.detalle != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: AppTypography.label.copyWith(color: colors.textMuted)),
        const SizedBox(height: AppSpacing.xxs),
        DropdownButtonFormField<T>(
          value: value,
          isExpanded: true,
          style: AppTypography.body.copyWith(color: colors.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            helperText: helperText,
            helperMaxLines: helperMaxLines,
            errorText: errorText,
            // MISMO CRITERIO QUE `RisegTextField`: un mensaje de error que no cabe se
            // corta a media frase, y es justo el que el usuario necesita leer entero.
            errorMaxLines: 3,
          ),
          items: [
            for (final item in items)
              DropdownMenuItem(
                value: item.value,
                child: conDetalle ? _renglon(colors, item) : Text(item.label),
              ),
          ],
          selectedItemBuilder: conDetalle
              ? (_) => [
                  for (final item in items)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                ]
              : null,
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}

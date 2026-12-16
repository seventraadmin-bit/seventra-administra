import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

/// Lo que el SAT exige de la razón social. **Nulo es que falta.**
List<(String, String?)> datosQueExigeElSat(DocumentoPorEmitir d) => [
  ('RFC', d.factura?.rfc),
  (
    'Régimen fiscal',
    switch (d.factura?.regimen) {
      final r? => '${r.codigo} · ${r.nombre}',
      null => null,
    },
  ),
  ('Código postal fiscal', d.factura?.codigoPostal),
];

/// **«Todavía no se puede registrar esta factura»** (f3-2). Verdadero si se quiere ir a
/// completarlos.
Future<bool> mostrarDatosQueFaltan(BuildContext context, DocumentoPorEmitir d) async {
  final datos = datosQueExigeElSat(d);
  final faltan = datos.where((x) => x.$2 == null).length;

  final ir = await showDialog<bool>(
    context: context,
    builder: (context) => CuadroDeDocumento(
      titulo: 'Todavía no se puede registrar esta factura',
      subtitulo: subtituloDe(d),
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          CajaDeAviso(
            mensaje:
                'A la razón social ${faltan == 1 ? 'le falta 1 dato' : 'le faltan $faltan datos'}. '
                'Sin ${faltan == 1 ? 'él' : 'ellos'} el SAT no acepta la factura, así que revisa '
                'si de verdad ya se emitió.',
          ),
          RisegTarjeta(
            titulo: d.razonSocial?.nombre ?? 'Sin razón social',
            hijo: Column(
              children: [
                for (final (i, (etiqueta, valor)) in datos.indexed) ...[
                  if (i > 0) const Divider(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(child: Text(etiqueta, style: AppTypography.body)),
                      if (valor == null)
                        const RisegStatusBadge(label: 'Falta', tone: RisegStatusTone.warning)
                      else ...[
                        Text(valor, style: AppTypography.bodyStrong),
                        const SizedBox(width: AppSpacing.xs),
                        Icon(Icons.check_circle, size: 18, color: context.colors.success),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          Text(
            'Lo que ya capturaste en este documento no se pierde.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
      ),
      botones: [
        RisegButton(
          label: 'Cerrar',
          variant: RisegButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        RisegButton(
          key: const Key('faltan-completar'),
          label: 'Completar los datos',
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );

  return ir ?? false;
}

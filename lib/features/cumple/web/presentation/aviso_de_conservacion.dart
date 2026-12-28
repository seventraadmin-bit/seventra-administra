import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../modelos/conservacion.dart';

/// **CU-13 · imagen 2 aprobada.** «Se van a borrar N documentos»: lo que ya cumplió el plazo
/// que pide la ley y se borrará en los próximos días. Antes de eso se puede descargar; después
/// queda la constancia (qué era, su huella y cuándo se borró).
///
/// No se pinta si no hay nada por borrar.
class AvisoDeConservacion extends StatelessWidget {
  const AvisoDeConservacion({required this.porBorrar, required this.delLadoDelCliente, this.alVer, super.key});

  final PorBorrarPronto porBorrar;

  /// Del lado del cliente los grupos son de sus proveedores; del lado del proveedor, de sus
  /// clientes.
  final bool delLadoDelCliente;

  /// Lleva a donde se pueden bajar los documentos.
  final VoidCallback? alVer;

  @override
  Widget build(BuildContext context) {
    final total = porBorrar.documentos;
    if (total == 0) return const SizedBox.shrink();
    const ambar = Color(0xFF8A5A12);
    final colors = context.colors;
    final dias = porBorrar.diasDeAviso;
    return Container(
      key: const Key('cumple-aviso-conservacion'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8EB),
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: const Color(0xFFE9B949), width: 2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(color: Color(0xFFFCEFD2), borderRadius: AppRadius.mdRadius),
            child: const Icon(Icons.auto_delete_outlined, color: ambar),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xxs,
              children: [
                Text(
                  total == 1 ? 'Se va a borrar 1 documento' : 'Se van a borrar $total documentos',
                  style: AppTypography.bodyStrong,
                ),
                Text(
                  'Ya cumplieron el plazo que pide la ley${dias == null ? '' : ' y se borran en los próximos $dias días'}. '
                  'Si los quieres conservar en tu empresa, descárgalos antes de esa fecha. '
                  'Después queda la constancia: qué documento era, su huella y cuándo se borró.',
                  style: AppTypography.body.copyWith(color: colors.textMuted),
                ),
                const SizedBox(height: AppSpacing.xs),
                for (final (i, g) in porBorrar.grupos.indexed)
                  Text(
                    '• ${g.nombre.isEmpty ? (delLadoDelCliente ? 'Proveedor' : 'Cliente') : g.nombre}: ${g.enPalabras}',
                    key: Key('cumple-aviso-conservacion-$i'),
                    style: AppTypography.body,
                  ),
              ],
            ),
          ),
          if (alVer case final v?)
            RisegButton(key: const Key('cumple-aviso-conservacion-ver'), label: 'Ver documentos', onPressed: v),
        ],
      ),
    );
  }
}

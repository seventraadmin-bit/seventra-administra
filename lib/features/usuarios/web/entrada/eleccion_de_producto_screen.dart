import 'package:flutter/material.dart';

import '../../../../core/branding/marca_producto.dart';
import '../../../../core/design_system/design_system_web.dart';

/// Los dos productos que se pueden elegir al entrar.
enum ProductoDeEntrada { administra, cumple }

/// ENTRADA ÚNICA (imagen 2 aprobada, 28-dic-2026) · «Hola, Laura. ¿A dónde entras?».
///
/// **SÓLO SE VE SI HAY MÁS DE UNA OPCIÓN**: la empresa que se abrió tiene Administra y
/// Cumple, y la persona acaba de entrar con su contraseña. Con un solo producto se entra
/// directo, y al recargar la página no se vuelve a preguntar: quien decide cuándo se ve
/// es el portón. Elegir varias empresas sigue siendo «Elige una empresa», antes de esto.
class EleccionDeProductoScreen extends StatelessWidget {
  const EleccionDeProductoScreen({
    required this.empresa,
    required this.alElegir,
    required this.alCerrarSesion,
    this.usuario = '',
    super.key,
  });

  final String empresa;
  final String usuario;
  final ValueChanged<ProductoDeEntrada> alElegir;
  final Future<void> Function() alCerrarSesion;

  static const _azul = Color(0xFF1F5FBF);
  static const _verde = Color(0xFF1E9E55);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final nombre = usuario.trim().split(' ').first;
    final iniciales = empresa
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    return Scaffold(
      key: const Key('eleccion_de_producto'),
      backgroundColor: const Color(0xFFF2F3F2),
      body: Column(
        children: [
          Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            color: Colors.white,
            child: Row(
              children: [
                const LogotipoProducto(ancho: 130, sobreFondoOscuro: false),
                const Spacer(),
                if (usuario.trim().isNotEmpty)
                  Text('${usuario.trim()} · ', style: AppTypography.body.copyWith(color: colors.textMuted)),
                TextButton(
                  key: const Key('eleccion_cerrar_sesion'),
                  onPressed: alCerrarSesion,
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFEDF2FA), Color(0xFFF2F3F2)],
                ),
              ),
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Card(
                      elevation: 4,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xxl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              nombre.isEmpty ? '¿A dónde entras?' : 'Hola, $nombre. ¿A dónde entras?',
                              style: AppTypography.heading2,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Tu empresa tiene Administra y Cumple. Elige con cuál empiezas.',
                              style: AppTypography.body.copyWith(color: colors.textMuted),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFE1E5EA)),
                              ),
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                alignment: WrapAlignment.spaceBetween,
                                runSpacing: AppSpacing.md,
                                spacing: AppSpacing.md,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 48,
                                        height: 48,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF7E57A1),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          iniciales,
                                          style: AppTypography.body.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.md),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            empresa,
                                            style: AppTypography.body.copyWith(fontWeight: FontWeight.w700),
                                          ),
                                          Text(
                                            'Administra y Cumple',
                                            style: AppTypography.caption.copyWith(color: colors.textMuted),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      FilledButton(
                                        key: const Key('eleccion_administra'),
                                        style: FilledButton.styleFrom(backgroundColor: _azul),
                                        onPressed: () => alElegir(ProductoDeEntrada.administra),
                                        child: const Text('Administra'),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      FilledButton(
                                        key: const Key('eleccion_cumple'),
                                        style: FilledButton.styleFrom(backgroundColor: _verde),
                                        onPressed: () => alElegir(ProductoDeEntrada.cumple),
                                        child: const Text('Cumple'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Text(
                              'Puedes cambiar después desde el menú de arriba.',
                              style: AppTypography.body.copyWith(color: colors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

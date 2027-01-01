import 'package:flutter/material.dart';

import 'package:riseg_one/core/branding/fondo_azul_seventra.dart';
import 'package:riseg_one/core/branding/marca_producto.dart';
// BARREL WEB Y NO EL COMPLETO: este panel lo reutiliza TAMBIEN el login de la
// web, y el barrel completo exporta `riseg_entity_identity`, que lee del disco
// con `dart:io` y rompe la build del navegador. Aqui solo se usan tokens
// —`AppColors`, `AppSpacing`— que el barrel web exporta igual.
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// Panel izquierdo de identidad, compartido por Login y por el
/// bootstrap del primer Maestro (Etapa 15) — la marca del **producto**
/// sobre el degradado azul institucional y un par de formas geométricas
/// muy sutiles, sin ninguna imagen generada ni fotografía. Cada pantalla
/// aporta su propio mensaje de bienvenida — el panel nunca decide *qué*
/// se está haciendo, solo *quién* es Seventra Administra.
///
/// El fondo es azul en los dos temas, así que la variante blanca del
/// logotipo se fuerza en vez de deducirse del brillo (Etapa 5B.1).
class AuthIdentityPanel extends StatelessWidget {
  const AuthIdentityPanel({
    required this.bienvenidaTitulo,
    required this.bienvenidaMensaje,
    this.azul = false,
    this.conProductos = false,
    this.pie,
    this.soloSeventra = false,
    this.cumple = false,
    super.key,
  });

  /// La invitación de un cliente de **SEVENTRA Cumple** (el proveedor crea su cuenta):
  /// fondo verde y «SEVENTRA Cumple» en vez del azul de Administra. Sólo con [azul].
  final bool cumple;

  /// ENTRADA ÚNICA (ronda del 28-dic-2026): la entrada, las páginas de cuenta y el
  /// selector sirven para Administra y para Cumple, así que el logotipo dice sólo
  /// SEVENTRA y no «SEVENTRA Administra».
  final bool soloSeventra;

  /// ENTRADA ÚNICA (28-dic-2026): las dos etiquetas de lo que se puede tener contratado,
  /// Administra (azul) y Cumple (verde), debajo del mensaje.
  final bool conProductos;

  /// El renglón de abajo. Nulo: el de siempre.
  final String? pie;

  final String bienvenidaTitulo;
  final String bienvenidaMensaje;

  /// El azul de Seventra en degradado, aprobado por el dueño el 15-dic-2026 para la
  /// entrada de la web, los correos y sus páginas. El escritorio se queda con su tinta.
  final bool azul;

  @override
  Widget build(BuildContext context) {
    if (azul) {
      return FondoAzulSeventra(
        verde: cumple,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cumple)
                const LogotipoSeventraCumple(key: Key('auth_logo'))
              else if (soloSeventra)
                const LogotipoSeventra(key: Key('auth_logo'), alto: 58, blanco: true)
              else
                const LogotipoProducto(key: Key('auth_logo'), ancho: 260, sobreFondoOscuro: true),
              const Spacer(),
              Text(
                bienvenidaTitulo,
                style: AppTypography.heading1.copyWith(color: Colors.white, fontSize: 36, height: 1.15),
              ),
              const SizedBox(height: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Text(
                  bienvenidaMensaje,
                  style: AppTypography.body.copyWith(color: Colors.white.withValues(alpha: 0.85), fontSize: 16),
                ),
              ),
              if (conProductos) ...[
                const SizedBox(height: AppSpacing.lg),
                const Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    EtiquetaDeProducto(nombre: 'Administra', verde: false),
                    EtiquetaDeProducto(nombre: 'Cumple', verde: true),
                  ],
                ),
              ],
              const Spacer(),
              Text(
                pie ?? 'Administra. Opera. Cumple.',
                style: AppTypography.caption.copyWith(color: Colors.white.withValues(alpha: 0.7)),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      // Tinta plana. El degradado azul pertenecía a la identidad anterior.
      color: AppColors.tinta,
      child: Stack(
        // Se recorta contra el panel: la palomita tiene que verse cortada
        // por el borde, como en la referencia, no invadir el formulario.
        clipBehavior: Clip.hardEdge,
        children: [
          const Positioned(bottom: -90, left: -70, child: _PalomitaDeFondo(ancho: 520)),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.max,
              children: [
                const LogotipoProducto(key: Key('auth_logo'), ancho: 260, sobreFondoOscuro: true),
                const SizedBox(height: AppSpacing.lg),
                const Spacer(),
                Text(bienvenidaTitulo, style: AppTypography.heading2.copyWith(color: Colors.white)),
                const SizedBox(height: AppSpacing.xs),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Text(bienvenidaMensaje, style: AppTypography.body.copyWith(color: Colors.white.withValues(alpha: 0.85))),
                ),
                // Margen inferior extra, solo para el bloque de
                // bienvenida — el resto del panel no cambia.
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
        ],
      ),
    );
  }

}

/// «SEVENTRA» en blanco y, debajo, «Cumple» en verde claro: el mismo del menú de Cumple.
class LogotipoSeventraCumple extends StatelessWidget {
  const LogotipoSeventraCumple({this.alto = 58, super.key});

  final double alto;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'SEVENTRA Cumple',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: LogotipoSeventra(alto: alto, blanco: true)),
        const SizedBox(height: AppSpacing.xs),
        ExcludeSemantics(
          child: Text(
            'Cumple',
            style: TextStyle(
              color: const Color(0xFFB9F2CF),
              fontSize: alto * 0.45,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ],
    ),
  );
}

/// La palomita de la marca, enorme y tenue, como textura del panel.
///
/// Reutiliza `seventra-palomita.png` —que viene en verde— y lo vuelve a
/// teñir con `BlendMode.srcIn`: ese modo conserva el canal alfa del archivo
/// y sustituye el color, así que se obtiene la silueta exacta sin necesidad
/// de un asset nuevo.
///
/// Deliberadamente **no** es verde: el verde está reservado para marca y
/// acento, y una palomita verde de 520 px competiría con el wordmark y con
/// el mensaje de bienvenida. Aquí es relieve, no protagonista.
class _PalomitaDeFondo extends StatelessWidget {
  const _PalomitaDeFondo({required this.ancho});

  final double ancho;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ColorFiltered(
        colorFilter: const ColorFilter.mode(AppColors.tintaDecorativa, BlendMode.srcIn),
        // Sólo se fija el ancho: la altura la deduce Flutter de la
        // proporción del archivo (740×752), así que no puede deformarse.
        child: Image.asset('assets/images/seventra-palomita.png', width: ancho, excludeFromSemantics: true),
      ),
    );
  }
}

/// La etiqueta de un producto sobre el azul: Administra translúcida, Cumple verde.
class EtiquetaDeProducto extends StatelessWidget {
  const EtiquetaDeProducto({required this.nombre, required this.verde, super.key});

  final String nombre;
  final bool verde;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: verde ? const Color(0xFF34C77B) : Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      nombre,
      style: AppTypography.body.copyWith(
        color: verde ? const Color(0xFF0B2E1B) : Colors.white,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

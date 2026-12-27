import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/cumple.dart';
import '../modelos/semaforo.dart';

/// **El verde de Cumple**, el mismo de las imágenes aprobadas y de la página del correo
/// (`/aceptar-proveedor`). Administra viste azul; Cumple, verde.
abstract final class ColoresDeCumple {
  static const verde = Color(0xFF1E7F45);
  static const verdeClaro = Color(0xFF2FA060);
  static const verdeSuave = Color(0x1A1E7F45);
  static const tinta = Color(0xFF0F1B2D);
}

/// **Los botones y enlaces en verde**: el sistema de diseño los pinta con el acento de
/// Administra (azul); dentro de una pantalla de Cumple el acento es el verde.
class TemaDeCumple extends StatelessWidget {
  const TemaDeCumple({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colores = context.colors.copyWith(
      accent: ColoresDeCumple.verde,
      accentHover: const Color(0xFF186A39),
      accentPressed: const Color(0xFF14592F),
      accentSoftBg: ColoresDeCumple.verdeSuave,
      focusRing: ColoresDeCumple.verdeClaro,
    );
    return Theme(
      data: tema.copyWith(
        colorScheme: tema.colorScheme.copyWith(primary: ColoresDeCumple.verde),
        // El botón principal toma su fondo del tema, no de `context.colors`.
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: (tema.elevatedButtonTheme.style ?? const ButtonStyle()).copyWith(
            backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled) ? null : ColoresDeCumple.verde,
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: ColoresDeCumple.verde)),
        // Las pestañas en píldora (Activos / Cancelados) también van en verde.
        chipTheme: tema.chipTheme.copyWith(selectedColor: ColoresDeCumple.verde, checkmarkColor: Colors.white),
        extensions: [
          for (final e in tema.extensions.values)
            if (e is! AppColorScheme) e,
          colores,
        ],
      ),
      child: child,
    );
  }
}

/// La franja de arriba de cada pantalla de Cumple: título, una línea y, a la derecha, la
/// acción principal. Verde, para que se sepa en qué producto se está.
class FranjaDeCumple extends StatelessWidget {
  const FranjaDeCumple({
    required this.titulo,
    required this.detalle,
    this.accion,
    this.antetitulo,
    this.abajo,
    super.key,
  });

  final String titulo;
  final String detalle;
  final Widget? accion;

  /// La línea chica en mayúsculas de arriba («PRÓXIMO PAGO: JUEVES 7 DE ENERO»).
  final String? antetitulo;

  /// Lo que va debajo, a todo lo ancho: las cifras del 5C.
  final Widget? abajo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: const BoxDecoration(
      borderRadius: AppRadius.lgRadius,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [ColoresDeCumple.verdeClaro, ColoresDeCumple.verde, ColoresDeCumple.tinta],
        stops: [0, 0.45, 1],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.md,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (antetitulo case final a?) ...[
                Text(
                  a.toUpperCase(),
                  style: AppTypography.caption.copyWith(
                    color: const Color(0xFFD5EEDF),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              Text(titulo, style: AppTypography.heading2.copyWith(color: Colors.white)),
              const SizedBox(height: AppSpacing.xs),
              Text(detalle, style: AppTypography.body.copyWith(color: const Color(0xFFD5EEDF))),
            ],
          ),
        ),
        if (accion case final a?) a,
      ],
        ),
        if (abajo case final w?) w,
      ],
    ),
  );
}

/// Un número grande con su nombre: «3 proveedores vigentes».
class CifraDeCumple extends StatelessWidget {
  const CifraDeCumple({
    required this.cifra,
    required this.nombre,
    required this.icono,
    this.tono = ColoresDeCumple.verde,
    this.alPulsar,
    super.key,
  });

  final String cifra;
  final String nombre;
  final IconData icono;
  final Color tono;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surface,
      borderRadius: AppRadius.lgRadius,
      child: InkWell(
        borderRadius: AppRadius.lgRadius,
        onTap: alPulsar,
        child: Container(
          width: 240,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: AppRadius.lgRadius,
            border: Border.all(color: colors.borderSubtle),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: tono.withValues(alpha: 0.12), borderRadius: AppRadius.mdRadius),
                child: Icon(icono, color: tono),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cifra, style: AppTypography.heading1.copyWith(color: colors.textPrimary)),
                    Text(nombre, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La insignia de cómo va una invitación.
RisegStatusBadge insigniaDeInvitacion(EstadoDeInvitacion e) => RisegStatusBadge(
  label: e.nombre,
  tone: switch (e) {
    EstadoDeInvitacion.porAceptar => RisegStatusTone.info,
    EstadoDeInvitacion.vencida => RisegStatusTone.warning,
    EstadoDeInvitacion.aceptada => RisegStatusTone.success,
    EstadoDeInvitacion.retirada => RisegStatusTone.neutral,
  },
);

/// **El semáforo** en una insignia: «Sí» verde, «En plazo» amarillo, «No pagar» rojo. Con
/// icono y palabra, nunca sólo el color.
class InsigniaDelSemaforo extends StatelessWidget {
  const InsigniaDelSemaforo(this.color, {this.texto, super.key});

  final ColorDelSemaforo color;

  /// Otra palabra en lugar de la de siempre («Detenido», «Pagado»).
  final String? texto;

  @override
  Widget build(BuildContext context) {
    final (fondo, tinta, icono) = switch (color) {
      ColorDelSemaforo.verde => (const Color(0xFFE3F3E8), ColoresDeCumple.verde, Icons.check),
      ColorDelSemaforo.amarillo => (const Color(0xFFFFF4D6), const Color(0xFF8A5A12), Icons.error_outline),
      ColorDelSemaforo.rojo => (const Color(0xFFFDE6E6), const Color(0xFFB42318), Icons.close),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 16, color: tinta),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texto ?? color.nombre,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(color: tinta, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// La tinta de cada color, para barras y textos.
Color tintaDelSemaforo(ColorDelSemaforo c) => switch (c) {
  ColorDelSemaforo.verde => ColoresDeCumple.verde,
  ColorDelSemaforo.amarillo => const Color(0xFFE0A91B),
  ColorDelSemaforo.rojo => const Color(0xFFB42318),
};

/// Una cifra blanca sobre la franja verde: «Listos para pagar · 3».
class CifraEnLaFranja extends StatelessWidget {
  const CifraEnLaFranja({required this.nombre, required this.cifra, super.key});

  final String nombre;
  final String cifra;

  @override
  Widget build(BuildContext context) => Container(
    width: 220,
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.10),
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(nombre, style: AppTypography.caption.copyWith(color: const Color(0xFFD5EEDF))),
        const SizedBox(height: AppSpacing.xs),
        Text(cifra, style: AppTypography.heading1.copyWith(color: Colors.white)),
      ],
    ),
  );
}

/// «jueves 7 de enero», para el día de pago.
String diaDePagoLargo(DiaDeNegocio d) =>
    '${nombreDelDiaDeLaSemana(d.comoFechaLocal.weekday).toLowerCase()} ${d.dia} de ${mesCompleto(d)}';

/// «23 dic 2026», o un guion si no hay fecha.
String diaDe(DateTime? instante) => instante == null ? '—' : fechaCorta(instante);

/// Nombre arriba y algo en gris debajo, para la primera columna de las listas.
class NombreYDetalle extends StatelessWidget {
  const NombreYDetalle(this.nombre, this.detalle, {super.key});

  final String nombre;
  final String? detalle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(nombre, style: AppTypography.bodyStrong),
      if (detalle case final d? when d.isNotEmpty)
        Text(d, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
    ],
  );
}

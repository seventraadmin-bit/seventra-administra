import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/documento_por_emitir.dart';

/// `$34,800.00`, `−$318.75` si resta, y «—» sin importe. **El peso no se nombra**; otra
/// moneda sí.
String importeEnPantalla(int? menores, [String? moneda = 'MXN']) {
  if (menores == null) return '—';

  final texto = dineroEnPantalla(menores.abs(), moneda ?? '').trim();
  final sinPesos = texto.endsWith(' MXN') ? texto.substring(0, texto.length - 4) : texto;

  return menores < 0 ? '−$sinPesos' : sinPesos;
}

/// `1/ene al 31/ene/2027`, o con los dos años si cambia.
String periodoEnPantalla(DiaDeNegocio inicio, DiaDeNegocio fin) =>
    '${inicio.anio == fin.anio ? diaYMesCortos(inicio) : fechaDeNegocioCorta(inicio)} '
    'al ${fechaDeNegocioCorta(fin)}';

String conMayuscula(String texto) =>
    texto.isEmpty ? texto : '${texto[0].toUpperCase()}${texto.substring(1)}';

/// Los días de un documento y, debajo, por qué no son los del periodo completo.
///
/// Con **un** servicio se dicen los días que de verdad se le cobran. Con varios, cada uno
/// pudo empezar en otro: se dice el periodo y que van juntos.
({String dias, String? nota}) periodoDelDocumento({
  required DiaDeNegocio inicio,
  required DiaDeNegocio fin,
  required List<ServicioDelDocumento> servicios,
  required String juntosEn,
}) {
  if (servicios.length != 1) {
    return (
      dias: periodoEnPantalla(inicio, fin),
      nota: servicios.isEmpty ? null : 'Juntos en $juntosEn',
    );
  }

  final s = servicios.single;
  final empezo = s.inicio != inicio;
  final termino = s.fin != fin;
  final dias = '${s.dias} ${s.dias == 1 ? 'día' : 'días'}';

  return (
    dias: periodoEnPantalla(s.inicio, s.fin),
    nota: switch ((empezo, termino)) {
      (false, false) => null,
      (true, false) => 'Empezó el ${diaYMesCortos(s.inicio)} · $dias',
      (false, true) => 'Terminó el ${diaYMesCortos(s.fin)} · $dias',
      (true, true) => dias,
    },
  );
}

class InsigniaDeDocumento extends StatelessWidget {
  const InsigniaDeDocumento(this.estado, {super.key});

  final EstadoDeDocumento estado;

  @override
  Widget build(BuildContext context) => RisegStatusBadge(
    label: estado.nombre,
    tone: switch (estado) {
      EstadoDeDocumento.pendiente => RisegStatusTone.warning,
      EstadoDeDocumento.enPreparacion => RisegStatusTone.info,
      EstadoDeDocumento.noRequerido || EstadoDeDocumento.cancelado => RisegStatusTone.neutral,
    },
  );
}

/// Un dato con su explicación debajo, en gris. La celda más común de la agenda.
class DosRenglones extends StatelessWidget {
  const DosRenglones(
    this.arriba,
    this.abajo, {
    this.estilo = AppTypography.body,
    this.colorDeArriba,
    this.colorDeAbajo,
    super.key,
  });

  final String arriba;
  final String? abajo;
  final TextStyle estilo;
  final Color? colorDeArriba;
  final Color? colorDeAbajo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        arriba,
        style: estilo.copyWith(color: colorDeArriba),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      if (abajo case final a?)
        Text(
          a,
          style: AppTypography.caption.copyWith(
            color: colorDeAbajo ?? context.colors.textMuted,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
    ],
  );
}

/// El marco de los cuadros de la agenda: título, cuerpo que se desplaza y pie.
class CuadroDeDocumento extends StatelessWidget {
  const CuadroDeDocumento({
    required this.titulo,
    required this.subtitulo,
    required this.cuerpo,
    required this.botones,
    this.alPie,
    this.aviso,
    this.ancho = 820,
    super.key,
  });

  final String titulo;
  final String subtitulo;
  final Widget cuerpo;
  final List<Widget> botones;

  /// A la izquierda de los botones.
  final Widget? alPie;

  /// Lo que se rechazó, en rojo y junto a los botones: es a donde se está mirando.
  final String? aviso;

  final double ancho;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ventana = MediaQuery.sizeOf(context);

    return Dialog(
      backgroundColor: colors.surfaceSunken,
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: math.min(ventana.width, ancho),
          maxHeight: math.min(ventana.height, 860),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.heading2),
              Text(
                subtitulo,
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
              const Divider(height: AppSpacing.xl),
              Flexible(
                child: SingleChildScrollView(
                  child: SizedBox(width: double.infinity, child: cuerpo),
                ),
              ),
              const Divider(height: AppSpacing.xl),
              if (aviso case final a?) ...[
                Text(
                  a,
                  key: const Key('documento-aviso'),
                  style: AppTypography.caption.copyWith(color: colors.error),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: alPie == null ? WrapAlignment.end : WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (alPie case final p?) p,
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: botones,
                    ),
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

/// Los campos en una fila del mismo ancho, o uno debajo del otro si no caben.
class EnFila extends StatelessWidget {
  const EnFila(this.hijos, {super.key});

  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, caja) => caja.maxWidth < 180.0 * hijos.length
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: hijos,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [for (final h in hijos) Expanded(child: h)],
          ),
  );
}

/// El recuadro azul suave de los cálculos y de las fechas.
class RecuadroAzul extends StatelessWidget {
  const RecuadroAzul({required this.hijo, super.key});

  final Widget hijo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Color.alphaBlend(colors.accentSoftBg.withValues(alpha: 0.5), colors.surface),
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.accent.withValues(alpha: 0.25)),
      ),
      child: hijo,
    );
  }
}

/// Pregunta antes de tirar lo capturado en un cuadro. Sin cambios, no pregunta.
Future<bool> seSaleDelCuadro(BuildContext context, {required bool hayCambios}) async {
  if (!hayCambios) return true;

  final salir = await RisegDialog.showConfirmation(
    context: context,
    title: '¿Salir sin guardar?',
    message: 'Se pierde lo que capturaste aquí.',
    confirmLabel: 'Salir sin guardar',
    cancelLabel: 'Seguir capturando',
    destructive: true,
  );

  return salir ?? false;
}

/// **Las piezas de capturar** (Personal 7A): los pasos del alta, la foto elegida, las
/// posiciones del servicio en tarjetas y el apartado que se pliega.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../modelos/captura.dart';
import 'piezas_de_personal.dart';

/// «SUS DATOS»: el rótulo que separa los grupos de campos.
class TituloDeSeccion extends StatelessWidget {
  const TituloDeSeccion(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs),
    child: Text(
      texto.toUpperCase(),
      style: AppTypography.label.copyWith(
        color: context.colors.textMuted,
        letterSpacing: 0.8,
      ),
    ),
  );
}

/// Los pasos sobre el azul: palomita verde lo hecho, en blanco el de ahora.
class PasosDeCaptura extends StatelessWidget {
  const PasosDeCaptura({required this.pasos, required this.actual, super.key});

  final List<String> pasos;

  /// Desde 1.
  final int actual;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.sm,
    children: [
      for (final (i, p) in pasos.indexed)
        Opacity(
          opacity: i + 1 <= actual ? 1 : 0.72,
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Container(
                key: Key('paso-${i + 1}${i + 1 < actual ? '-hecho' : ''}'),
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i + 1 < actual
                      ? AppColors.sobreAzulVerde
                      : i + 1 == actual
                      ? Colors.white
                      : Colors.transparent,
                  border: i + 1 > actual
                      ? Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.5)
                      : null,
                ),
                child: i + 1 < actual
                    ? const Icon(Icons.check, size: 18, color: AppColors.tinta)
                    : Text(
                        '${i + 1}',
                        style: AppTypography.bodyStrong.copyWith(
                          color: i + 1 == actual ? AppColors.tinta : Colors.white,
                        ),
                      ),
              ),
              Flexible(
                child: Text(
                  p,
                  style: (i + 1 == actual ? AppTypography.bodyStrong : AppTypography.body)
                      .copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// La foto que se acaba de elegir, o las iniciales mientras no hay.
class FotoElegida extends StatelessWidget {
  const FotoElegida({required this.bytes, required this.nombre, required this.lado, super.key});

  final Uint8List? bytes;
  final String nombre;
  final double lado;

  @override
  Widget build(BuildContext context) => switch (bytes) {
    final b? => ClipOval(
      child: Image.memory(
        b,
        width: lado,
        height: lado,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => InicialesRedondas(id: nombre, nombre: nombre, lado: lado),
      ),
    ),
    null => InicialesRedondas(id: nombre, nombre: nombre, lado: lado),
  };
}

/// El círculo punteado de «aquí va su foto».
class HuecoDeFoto extends StatelessWidget {
  const HuecoDeFoto({required this.lado, super.key});

  final double lado;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.alphaBlend(colors.accentSoftBg.withValues(alpha: 0.5), colors.surface),
        border: Border.all(color: colors.accent.withValues(alpha: 0.45), width: 2),
      ),
      child: Icon(Icons.add_a_photo_outlined, size: lado * 0.32, color: colors.accent),
    );
  }
}

/// Una posición del servicio: su nombre, cuántas hay ocupadas y su sueldo de referencia.
class TarjetaDePosicion extends StatelessWidget {
  const TarjetaDePosicion({
    required this.posicion,
    required this.puesto,
    required this.turno,
    required this.elegida,
    required this.alElegir,
    super.key,
  });

  final PosicionDelServicio posicion;

  /// Nulos sin el permiso que los nombra: queda el nombre de la línea.
  final String? puesto;
  final String? turno;

  final bool elegida;
  final VoidCallback alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final p = posicion;
    final titulo = [
      if (puesto case final x?) x,
      if (turno case final y?) y,
    ].join(' · ');

    return SizedBox(
      width: 250,
      child: Material(
        color: elegida
            ? Color.alphaBlend(colors.accentSoftBg.withValues(alpha: 0.6), colors.surface)
            : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgRadius,
          side: BorderSide(
            color: elegida ? colors.accent : colors.borderSubtle,
            width: elegida ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: alElegir,
          borderRadius: AppRadius.lgRadius,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xxs,
              children: [
                Row(
                  spacing: AppSpacing.xs,
                  children: [
                    Expanded(
                      child: Text(
                        titulo.isEmpty ? p.nombre : titulo,
                        style: AppTypography.bodyStrong,
                      ),
                    ),
                    if (p.asignados case final a?)
                      Etiqueta(
                        '$a de ${p.plazas}',
                        tono: p.llena ? TonoDeEtiqueta.ambar : TonoDeEtiqueta.verde,
                      ),
                  ],
                ),
                Text(
                  [
                    if (titulo.isNotEmpty) p.nombre,
                    p.plazas == 1 ? '1 posición' : '${p.plazas} posiciones',
                    if (p.sueldo case final s?)
                      '${importeEnPantalla(s.sueldoMenores, s.moneda)} de referencia',
                  ].join(' · '),
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Un archivo elegido que se sube al guardar.
class RenglonDeArchivoElegido extends StatelessWidget {
  const RenglonDeArchivoElegido({
    required this.nombre,
    required this.tipo,
    required this.alQuitar,
    super.key,
  });

  final String nombre;
  final String tipo;
  final VoidCallback? alQuitar;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppSpacing.sm,
    children: [
      Icon(Icons.description_outlined, size: 20, color: context.colors.textMuted),
      Expanded(child: ArribaYAbajo(nombre, tipo)),
      TextButton(onPressed: alQuitar, child: const Text('Quitar')),
    ],
  );
}

/// Lo opcional que no estorba: un renglón que se abre.
class Plegable extends StatelessWidget {
  const Plegable({
    required this.icono,
    required this.titulo,
    required this.detalle,
    required this.abierto,
    required this.alPulsar,
    required this.child,
    super.key,
  });

  final IconData icono;
  final String titulo;
  final String detalle;
  final bool abierto;
  final VoidCallback alPulsar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: alPulsar,
            borderRadius: AppRadius.mdRadius,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  Icon(icono, color: colors.accent),
                  Expanded(child: ArribaYAbajo(titulo, detalle)),
                  Text(
                    abierto ? 'Cerrar' : 'Abrir',
                    style: AppTypography.bodyStrong.copyWith(color: colors.accent),
                  ),
                  Icon(abierto ? Icons.expand_less : Icons.expand_more, color: colors.accent),
                ],
              ),
            ),
          ),
          if (abierto)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: child,
            ),
        ],
      ),
    );
  }
}

/// Un dato que se ve como campo y no se edita aquí.
class DatoFijo extends StatelessWidget {
  const DatoFijo({required this.etiqueta, required this.valor, super.key});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(labelText: etiqueta, enabled: false),
    child: Text(valor, style: AppTypography.body),
  );
}

/// «Sergio ya es el No. 49»: lo que quedó, en verde.
class AvisoVerde extends StatelessWidget {
  const AvisoVerde({required this.titulo, required this.detalle, this.alCerrar, super.key});

  final String titulo;
  final String detalle;
  final VoidCallback? alCerrar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.successBg,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.success.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Icon(Icons.check_circle_outline, color: colors.success),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong.copyWith(color: colors.success)),
                Text(detalle, style: AppTypography.body),
              ],
            ),
          ),
          if (alCerrar case final c?)
            IconButton(
              tooltip: 'Cerrar',
              onPressed: c,
              icon: const Icon(Icons.close, size: 18),
            ),
        ],
      ),
    );
  }
}

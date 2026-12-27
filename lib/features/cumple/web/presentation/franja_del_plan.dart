import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/estado_comercial.dart';

/// **CU-10 · EL AVISO DEL PLAN DE CUMPLE** (imagen 7 aprobada): arriba del Resumen de Cumple y de
/// Configuración › Empresas y plan.
///
/// - Gracia: ámbar. Se consulta y se descarga; los proveedores siguen entregando.
/// - Pausa: rojo. No se piden documentos nuevos ni se detienen pagos.
/// - Cancelado: rojo, con hasta cuándo se descarga la evidencia.
/// - Por vencer: azul suave, **sólo para el Maestro** (el portón lo dice en [esMaestro]).
///
/// Al corriente o sin cobro registrado no pinta nada.
class FranjaDelPlanDeCumple extends StatelessWidget {
  const FranjaDelPlanDeCumple({required this.estado, required this.esMaestro, super.key});

  final EstadoComercialDeCumple? estado;
  final bool esMaestro;

  static String _dia(DiaDeNegocio? d) => d == null ? '' : '${d.dia} de ${mesCompleto(d)}';

  /// Lo que se escribe, o nulo si no hay nada que avisar. Separado para probarlo sin pintar.
  static ({String titulo, String detalle, TonoDeLaFranjaDelPlan tono})? textoPara(EstadoComercialDeCumple? e, {required bool esMaestro}) {
    if (e == null) return null;
    final pagado = _dia(e.pagadoHasta);
    switch (e.estado) {
      case EstadoDelPlanDeCumple.alCorriente:
      case EstadoDelPlanDeCumple.sinCobro:
        return null;
      case EstadoDelPlanDeCumple.porVencer:
        if (!esMaestro) return null;
        return (
          // El mismo día que dirá «venció el …» en la gracia: el último pagado.
          titulo: pagado.isEmpty ? 'Tu plan de Cumple vence pronto.' : 'Tu plan de Cumple vence el $pagado.',
          detalle: 'Te enviamos por correo el importe y la referencia para pagar. Si ya pagaste, no tienes que hacer nada.',
          tono: TonoDeLaFranjaDelPlan.azul,
        );
      case EstadoDelPlanDeCumple.gracia:
        return (
          titulo: pagado.isEmpty ? 'Tu plan de Cumple venció.' : 'Tu plan de Cumple venció el $pagado.',
          detalle: '${e.graciaHasta == null ? 'Tienes unos días para pagar.' : 'Tienes hasta el ${_dia(e.graciaHasta)} para pagar.'} '
              'Mientras tanto puedes consultar y descargar, y tus proveedores siguen entregando.',
          tono: TonoDeLaFranjaDelPlan.ambar,
        );
      case EstadoDelPlanDeCumple.pausa:
        return (
          titulo: e.pausaDesde == null ? 'Cumple está en pausa.' : 'Cumple está en pausa desde el ${_dia(e.pausaDesde)}.',
          detalle: 'No se piden documentos nuevos ni se detienen pagos. Puedes descargar toda tu evidencia. '
              'En cuanto pagues, todo vuelve a funcionar.',
          tono: TonoDeLaFranjaDelPlan.rojo,
        );
      case EstadoDelPlanDeCumple.cancelado:
        return (
          titulo: 'Tu plan de Cumple se canceló.',
          detalle: e.descargaHasta == null
              ? 'Descarga tu evidencia cuanto antes. Para volver a usar Cumple, contrátalo de nuevo.'
              : 'Descarga tu evidencia antes del ${_dia(e.descargaHasta)}. Para volver a usar Cumple, contrátalo de nuevo.',
          tono: TonoDeLaFranjaDelPlan.rojo,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = textoPara(estado, esMaestro: esMaestro);
    if (t == null) return const SizedBox.shrink();
    final (fondo, borde, tinta, icono) = switch (t.tono) {
      TonoDeLaFranjaDelPlan.azul => (const Color(0xFFE6EEFB), const Color(0xFFC3D5F3), const Color(0xFF16417F), Icons.event_outlined),
      TonoDeLaFranjaDelPlan.ambar => (const Color(0xFFFFF5E0), const Color(0xFFF1D9A6), const Color(0xFF7A4D00), Icons.schedule_outlined),
      TonoDeLaFranjaDelPlan.rojo => (const Color(0xFFFDECEC), const Color(0xFFF3C2C2), const Color(0xFFB42318), Icons.pause_circle_outline),
    };
    return Container(
      key: Key('cumple-plan-franja-${estado!.estado.codigo}'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: borde),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          Icon(icono, color: tinta),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${t.titulo} ', style: AppTypography.bodyStrong.copyWith(color: tinta)),
                  TextSpan(text: t.detalle, style: AppTypography.body.copyWith(color: const Color(0xFF14213D))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum TonoDeLaFranjaDelPlan { azul, ambar, rojo }

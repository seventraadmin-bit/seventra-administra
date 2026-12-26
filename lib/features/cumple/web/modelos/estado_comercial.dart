import 'package:flutter/foundation.dart';

import '../../../../core/fechas/dia_de_negocio.dart';

/// **CU-10 · EN QUÉ VA EL PLAN DE CUMPLE DEL CLIENTE**, según el cobro por periodo. Sale de
/// `commercial` en `GET /organizations/{id}/products/cumple/plan`.
///
/// El servidor decide el estado con la fecha de México; aquí sólo se pinta (imagen 7 aprobada).
enum EstadoDelPlanDeCumple {
  alCorriente('al_corriente'),
  porVencer('por_vencer'),
  gracia('gracia'),
  pausa('pausa'),
  cancelado('cancelado'),
  sinCobro('sin_cobro');

  const EstadoDelPlanDeCumple(this.codigo);

  final String codigo;

  static EstadoDelPlanDeCumple? deCodigo(Object? codigo) {
    for (final e in values) {
      if (e.codigo == codigo) return e;
    }
    return null;
  }
}

@immutable
class EstadoComercialDeCumple {
  const EstadoComercialDeCumple({
    required this.estado,
    this.pagadoHasta,
    this.graciaHasta,
    this.pausaDesde,
    this.descargaHasta,
  });

  final EstadoDelPlanDeCumple estado;

  /// El último día pagado.
  final DiaDeNegocio? pagadoHasta;

  /// El último día de gracia: hasta ese día se puede pagar sin que Cumple se pause.
  final DiaDeNegocio? graciaHasta;

  /// El primer día de la pausa.
  final DiaDeNegocio? pausaDesde;

  /// Ya cancelado: hasta qué día se puede descargar la evidencia.
  final DiaDeNegocio? descargaHasta;

  /// El día en que vence: el siguiente al último pagado.
  DiaDeNegocio? get vence => pagadoHasta?.masDias(1);

  /// Nulo si no trae estado o trae uno desconocido: entonces no se pinta franja, porque
  /// inventar un estado sería peor que callar (el servidor sigue negando lo que toque).
  static EstadoComercialDeCumple? deJson(Object? json) {
    if (json is! Map) return null;
    final estado = EstadoDelPlanDeCumple.deCodigo(json['status']);
    if (estado == null) return null;
    DiaDeNegocio? dia(String clave) => json[clave] is String ? DiaDeNegocio.deTexto(json[clave] as String) : null;
    return EstadoComercialDeCumple(
      estado: estado,
      pagadoHasta: dia('paidThrough'),
      graciaHasta: dia('graceEndsOn'),
      pausaDesde: dia('pauseStartedOn'),
      descargaHasta: dia('downloadUntil'),
    );
  }
}

/// Los códigos con que el servidor niega algo de Cumple por el cobro o por el tope del plan.
/// Su `message` ya viene en español para la persona y se enseña tal cual.
abstract final class CodigosDelPlanDeCumple {
  static const enGracia = 'cumple_plan_en_gracia';
  static const enPausa = 'cumple_plan_en_pausa';
  static const clienteEnPausa = 'cumple_cliente_en_pausa';
  static const topeDeUsuarios = 'cumple_tope_usuarios';

  static const todos = {enGracia, enPausa, clienteEnPausa, topeDeUsuarios};
}

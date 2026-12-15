/// **QUÉ CONTRATO CUBRE CADA SERVICIO, Y CON CUÁL SE ENCIMARÍA EL NUEVO.** Sin pantalla.
///
/// El paso 2 del asistente (C7-1) dice, bajo cada servicio, **quién lo cubre hoy**, y **no
/// deja marcar** el que ya está en otro contrato cuyas fechas se enciman con las del nuevo.
///
/// ## 🚫 ESTO ES UN AVISO, NO LA GARANTÍA
///
/// La garantía es `contract_service_sin_solape` (0070), en la base. Esto existe para que
/// nadie capture tres pasos de líneas sobre un servicio que el servidor va a rechazar al
/// activar, y para decirlo **con el folio y las fechas** antes de que pase.
///
/// ## 🔑 LA MISMA FRONTERA QUE EL SERVIDOR
///
/// - **Un borrador no ocupa nada** (`app.contract_occupied_range` devuelve nulo).
/// - **Un contrato cancelado antes de empezar no ocupa nada**: su término cae antes de su
///   inicio (0071).
/// - El tramo va **del inicio al fin efectivo, los dos inclusive**; sin fin, no se acaba.
///   El fin efectivo ya trae la terminación y el último convenio: lo deriva el servidor.
/// - **Consecutivos sí se permiten**: que uno acabe el 31 y el otro empiece el 1 no se
///   encima.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/contrato.dart';

/// El tramo de días que un contrato ocupa, o nulo si no ocupa ninguno.
typedef TramoOcupado = ({DiaDeNegocio desde, DiaDeNegocio? hasta});

TramoOcupado? tramoQueOcupa(Contrato contrato) {
  if (contrato.esBorrador) return null;

  final desde = contrato.inicio;
  if (desde == null) return null;

  final hasta = contrato.finEfectivo;

  // CANCELADO ANTES DE EMPEZAR: no rigió ni un día.
  if (hasta != null && hasta.diasDesde(desde) < 0) return null;

  return (desde: desde, hasta: hasta);
}

/// ¿Se tocan dos tramos? Inclusivo en las dos puntas; un fin nulo no se acaba.
bool seEnciman(TramoOcupado a, TramoOcupado b) {
  final aAntesDeQueAcabeB = b.hasta == null || b.hasta!.diasDesde(a.desde) >= 0;
  final bAntesDeQueAcabeA = a.hasta == null || a.hasta!.diasDesde(b.desde) >= 0;

  return aAntesDeQueAcabeB && bAntesDeQueAcabeA;
}

/// Qué contratos cubren cada servicio, **ya leídos**.
class CoberturaDeServicios {
  CoberturaDeServicios(this._porServicio, {required this.completa});

  /// Nadie la ha leído todavía, o no se pudo leer.
  CoberturaDeServicios.vacia({this.completa = false}) : _porServicio = const {};

  final Map<String, List<Contrato>> _porServicio;

  /// 🚫 **Falso si algo no se pudo leer.** Entonces «no lo cubre nadie» no se puede afirmar:
  /// se dice que no se supo, y el servidor revisa al activar.
  final bool completa;

  List<Contrato> _de(String servicioId) => _porServicio[servicioId] ?? const [];

  /// El contrato que **hoy** cubre el servicio, si lo hay.
  Contrato? quienLoCubreHoy(String servicioId, DiaDeNegocio hoy) {
    final deHoy = (desde: hoy, hasta: hoy);

    for (final c in _de(servicioId)) {
      if (tramoQueOcupa(c) case final tramo? when seEnciman(tramo, deHoy)) return c;
    }

    return null;
  }

  /// El primero que lo **va a cubrir** después de hoy, si lo hay.
  Contrato? quienLoCubrira(String servicioId, DiaDeNegocio hoy) {
    Contrato? primero;
    DiaDeNegocio? cuando;

    for (final c in _de(servicioId)) {
      final tramo = tramoQueOcupa(c);
      if (tramo == null || tramo.desde.diasDesde(hoy) <= 0) continue;

      if (cuando == null || tramo.desde.diasDesde(cuando) < 0) {
        primero = c;
        cuando = tramo.desde;
      }
    }

    return primero;
  }

  /// El contrato con el que se encimaría un contrato nuevo de [inicio] a [fin], o nulo.
  ///
  /// ⚠️ **Sin inicio no hay tramo, y no se puede saber**: devuelve nulo. El asistente lo
  /// dice aparte; un borrador sin fechas tampoco ocupa nada en la base.
  Contrato? conQuienSeEncima(
    String servicioId, {
    required DiaDeNegocio? inicio,
    required DiaDeNegocio? fin,
  }) {
    if (inicio == null) return null;

    final nuevo = (desde: inicio, hasta: fin);

    // EL PRIMERO EN EL CALENDARIO, que es el que la persona tiene que mover.
    Contrato? primero;
    DiaDeNegocio? cuando;

    for (final c in _de(servicioId)) {
      final tramo = tramoQueOcupa(c);
      if (tramo == null || !seEnciman(tramo, nuevo)) continue;

      if (cuando == null || tramo.desde.diasDesde(cuando) < 0) {
        primero = c;
        cuando = tramo.desde;
      }
    }

    return primero;
  }
}

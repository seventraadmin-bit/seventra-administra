import 'package:flutter/foundation.dart';

/// **CU-7B** · el REPSE según el padrón de la Secretaría del Trabajo (0121).
///
/// `estado`: `vigente`, `por_confirmar`, `vencido`, `cancelado`, `no_encontrado` o `sin_revisar`.
/// `fuente`: `padron` (lo consultó Cumple) o `revisor` (lo revisó SEVENTRA a mano).
DateTime? _fecha(Object? v) => v is String ? DateTime.tryParse(v) : null;
DateTime? _instante(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
String? _texto(Object? v) => v is String && v.isNotEmpty ? v : null;

/// Una actividad autorizada del REPSE del proveedor.
@immutable
class ActividadDelRepse {
  const ActividadDelRepse({required this.id, required this.descripcion, this.sigueEnElPadron = true});

  factory ActividadDelRepse.deJson(Map<String, dynamic> j) => ActividadDelRepse(
    id: j['id'] is String ? j['id'] as String : '',
    descripcion: j['description'] is String ? j['description'] as String : '',
    sigueEnElPadron: j['stillListed'] != false,
  );

  final String id;
  final String descripcion;

  /// Falso: el padrón ya no la da (se guarda, nunca se borra).
  final bool sigueEnElPadron;
}

/// Un servicio que el proveedor presta y con qué actividad del REPSE.
@immutable
class ServicioConActividad {
  const ServicioConActividad({
    required this.ligaId,
    required this.cliente,
    required this.servicio,
    this.actividadId,
    this.actividad,
    this.actividadSigue = false,
    this.sugerida,
  });

  factory ServicioConActividad.deJson(Map<String, dynamic> j) => ServicioConActividad(
    ligaId: j['linkId'] is String ? j['linkId'] as String : '',
    cliente: j['clientName'] is String ? j['clientName'] as String : '',
    servicio: j['service'] is String ? j['service'] as String : '',
    actividadId: _texto(j['activityId']),
    actividad: _texto(j['activity']),
    actividadSigue: j['activityStillListed'] == true,
    sugerida: j['suggestion'] is Map<String, dynamic>
        ? ActividadDelRepse.deJson(j['suggestion'] as Map<String, dynamic>)
        : null,
  );

  final String ligaId;
  final String cliente;
  final String servicio;
  final String? actividadId;
  final String? actividad;
  final bool actividadSigue;

  /// Sólo una sugerencia de Cumple: la elige el proveedor.
  final ActividadDelRepse? sugerida;

  /// Hay que elegir: nunca la eligió, o la que eligió ya no sale en el padrón.
  bool get porElegir => actividadId == null || !actividadSigue;
}

/// «Mis clientes › Tu REPSE», del lado del proveedor (pantalla A de CU-7).
@immutable
class MiRepse {
  const MiRepse({
    required this.estado,
    this.folio,
    this.rfc,
    this.registradoEl,
    this.valeHasta,
    this.fuente,
    this.consultado,
    this.vencePronto = false,
    this.padronEncendido = false,
    this.actividades = const [],
    this.servicios = const [],
  });

  factory MiRepse.deJson(Map<String, dynamic> j) => MiRepse(
    estado: j['status'] is String ? j['status'] as String : 'sin_revisar',
    folio: _texto(j['folio']),
    rfc: _texto(j['rfc']),
    registradoEl: _fecha(j['registeredOn']),
    valeHasta: _fecha(j['validUntil']),
    fuente: _texto(j['source']),
    consultado: _instante(j['checkedAt']),
    vencePronto: j['expiresSoon'] == true,
    padronEncendido: j['padronOn'] == true,
    actividades: [
      if (j['activities'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) ActividadDelRepse.deJson(x),
    ],
    servicios: [
      if (j['services'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) ServicioConActividad.deJson(x),
    ],
  );

  final String estado;
  final String? folio;
  final String? rfc;
  final DateTime? registradoEl;
  final DateTime? valeHasta;
  final String? fuente;
  final DateTime? consultado;
  final bool vencePronto;
  final bool padronEncendido;
  final List<ActividadDelRepse> actividades;
  final List<ServicioConActividad> servicios;

  /// Las que se pueden elegir hoy.
  List<ActividadDelRepse> get vigentes => [for (final a in actividades) if (a.sigueEnElPadron) a];
}

/// El REPSE del proveedor del lado del cliente, en la ficha (pantalla B de CU-7).
@immutable
class RepseDelProveedor {
  const RepseDelProveedor({
    required this.estado,
    this.folio,
    this.valeHasta,
    this.consultado,
    this.fuente,
    this.vencePronto = false,
    this.actividad,
    this.faltaActividad = false,
  });

  factory RepseDelProveedor.deJson(Map<String, dynamic> j) => RepseDelProveedor(
    estado: j['status'] is String ? j['status'] as String : 'sin_revisar',
    folio: _texto(j['folio']),
    valeHasta: _fecha(j['validUntil']),
    consultado: _instante(j['checkedAt']),
    fuente: _texto(j['source']),
    vencePronto: j['expiresSoon'] == true,
    actividad: _texto(j['activity']),
    faltaActividad: j['activityMissing'] == true,
  );

  final String estado;
  final String? folio;
  final DateTime? valeHasta;
  final DateTime? consultado;
  final String? fuente;
  final bool vencePronto;

  /// La actividad con la que presta ESTE servicio (nunca la de otros clientes).
  final String? actividad;
  final bool faltaActividad;
}

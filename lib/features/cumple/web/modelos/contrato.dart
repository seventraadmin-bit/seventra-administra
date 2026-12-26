import 'package:flutter/foundation.dart';

/// **CU-8A** · lo que Cumple leyó del contrato firmado de un servicio (0122) y lo que el
/// proveedor confirma. Cumple no guarda el texto del contrato ni lee montos: sólo estos datos,
/// de qué hoja salieron y en qué parte de la hoja.
///
/// `estado`: `sin_contrato`, `leyendo`, `por_confirmar`, `en_revision` o `confirmado`.
DateTime? _instante(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
String? _texto(Object? v) => v is String && v.isNotEmpty ? v : null;
int? _entero(Object? v) => v is num ? v.toInt() : null;

/// Los datos que se leen del contrato, en el orden en que se enseñan.
abstract final class CampoDelContrato {
  static const clienteRfc = 'client_rfc';
  static const proveedorRfc = 'supplier_rfc';
  static const folio = 'repse_folio';
  static const trabajadores = 'approx_workers';
  static const desde = 'valid_from';
  static const hasta = 'valid_until';
  static const firmado = 'signed';
  static const objeto = 'purpose';

  /// Los que se enseñan como renglón (las firmas van aparte, con «Sí / No»).
  static const enRenglon = [clienteRfc, proveedorRfc, folio, trabajadores, desde, hasta, objeto];

  /// Si el proveedor cambia uno de éstos, SEVENTRA lo revisa (mueven el color).
  static const vanARevision = {folio, desde, hasta, trabajadores};

  static String nombre(String codigo) => switch (codigo) {
    clienteRfc => 'RFC del cliente',
    proveedorRfc => 'Tu RFC',
    folio => 'Folio REPSE en el contrato',
    trabajadores => 'Trabajadores aproximados',
    desde => 'Vale desde',
    hasta => 'Vale hasta',
    firmado => 'Firmas',
    objeto => 'Objeto del servicio',
    _ => codigo,
  };

  static bool esFecha(String codigo) => codigo == desde || codigo == hasta;
}

/// Un dato del contrato: lo que leyó Cumple, lo vigente y dónde está en la hoja.
@immutable
class DatoDelContrato {
  const DatoDelContrato({
    required this.codigo,
    this.leido,
    this.valor,
    this.hoja,
    this.caja,
    this.seguro = false,
    this.pista,
  });

  factory DatoDelContrato.deJson(Map<String, dynamic> j) => DatoDelContrato(
    codigo: j['code'] is String ? j['code'] as String : '',
    leido: _texto(j['read']),
    valor: _texto(j['value']),
    hoja: _entero(j['page']),
    caja: switch (j['box']) {
      final List l when l.length == 4 && l.every((x) => x is num) => [for (final x in l) (x as num).toDouble()],
      _ => null,
    },
    seguro: j['sure'] == true,
    pista: _texto(j['hint']),
  );

  final String codigo;

  /// Lo que leyó Cumple (fecha `yyyy-MM-dd`; firmas `true` / `false`).
  final String? leido;

  /// Lo que cuenta hoy: lo leído, o lo que corrigió el proveedor o SEVENTRA.
  final String? valor;
  final int? hoja;

  /// `[x, y, ancho, alto]` en fracciones de la hoja (0 a 1).
  final List<double>? caja;
  final bool seguro;

  /// «Tu padrón dice 48213», «Hoy tienes 11 en el servicio»…
  final String? pista;

  /// Lo que se enseña: lo vigente, o lo leído si todavía no hay nada vigente.
  String? get mostrado => valor ?? leido;
}

/// Una hoja del contrato y si hay imagen para enseñarla (un escaneo o una foto).
@immutable
class HojaDelContrato {
  const HojaDelContrato({required this.numero, required this.tieneImagen});

  factory HojaDelContrato.deJson(Map<String, dynamic> j) =>
      HojaDelContrato(numero: _entero(j['page']) ?? 1, tieneImagen: j['hasImage'] == true);

  final int numero;
  final bool tieneImagen;
}

/// Cómo se leyó el archivo.
@immutable
class LecturaDelContrato {
  const LecturaDelContrato({
    required this.lector,
    required this.resultado,
    this.hojas = 0,
    this.hojasLeidas = 0,
    this.confianza,
    this.leidoEl,
  });

  factory LecturaDelContrato.deJson(Map<String, dynamic> j) => LecturaDelContrato(
    lector: _texto(j['reader']) ?? 'escaneo',
    resultado: _texto(j['outcome']) ?? 'leido',
    hojas: _entero(j['pagesTotal']) ?? 0,
    hojasLeidas: _entero(j['pagesRead']) ?? 0,
    confianza: _entero(j['confidence']),
    leidoEl: _instante(j['readAt']),
  );

  /// `texto` (un PDF con texto) o `escaneo`.
  final String lector;

  /// `leido`, `dudoso`, `ilegible` o `error`.
  final String resultado;
  final int hojas;
  final int hojasLeidas;
  final int? confianza;
  final DateTime? leidoEl;

  bool get noSePudoLeer => resultado == 'ilegible' || resultado == 'error';
}

/// El contrato de un servicio, del lado del proveedor.
@immutable
class ContratoDelServicio {
  const ContratoDelServicio({
    required this.ligaId,
    required this.estado,
    this.cliente = '',
    this.servicio = '',
    this.lectura,
    this.hojas = const [],
    this.datos = const [],
    this.folioDelPadron,
    this.personasEnElServicio,
    this.notaDeRevision,
    this.revisionAMasTardar,
    this.confirmadoEl,
    this.confirmadoPor,
  });

  factory ContratoDelServicio.deJson(Map<String, dynamic> j) => ContratoDelServicio(
    ligaId: _texto(j['linkId']) ?? '',
    cliente: _texto(j['clientName']) ?? '',
    servicio: _texto(j['serviceName']) ?? '',
    estado: _texto(j['status']) ?? 'sin_contrato',
    lectura: j['reading'] is Map<String, dynamic>
        ? LecturaDelContrato.deJson(j['reading'] as Map<String, dynamic>)
        : null,
    hojas: [
      if (j['pages'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) HojaDelContrato.deJson(x),
    ],
    datos: [
      if (j['fields'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) DatoDelContrato.deJson(x),
    ],
    folioDelPadron: _texto(j['padronFolio']),
    personasEnElServicio: _entero(j['workersInService']),
    notaDeRevision: _texto(j['reviewNote']),
    revisionAMasTardar: _instante(j['reviewDueAt']),
    confirmadoEl: _instante(j['confirmedAt']),
    confirmadoPor: _texto(j['confirmedBy']),
  );

  final String ligaId;
  final String cliente;
  final String servicio;
  final String estado;
  final LecturaDelContrato? lectura;
  final List<HojaDelContrato> hojas;
  final List<DatoDelContrato> datos;
  final String? folioDelPadron;
  final int? personasEnElServicio;

  /// Lo que SEVENTRA pidió corregir.
  final String? notaDeRevision;
  final DateTime? revisionAMasTardar;
  final DateTime? confirmadoEl;

  /// `proveedor` o `revisor`.
  final String? confirmadoPor;

  DatoDelContrato? dato(String codigo) {
    for (final d in datos) {
      if (d.codigo == codigo) return d;
    }
    return null;
  }

  bool get porConfirmar => estado == 'por_confirmar';
  bool get tieneImagen => hojas.any((h) => h.tieneImagen);
}

/// Lo que el proveedor confirma (o corrige). Fechas `yyyy-MM-dd`.
@immutable
class ConfirmacionDelContrato {
  const ConfirmacionDelContrato({
    required this.firmado,
    this.folio,
    this.clienteRfc,
    this.proveedorRfc,
    this.trabajadores,
    this.desde,
    this.hasta,
    this.objeto,
  });

  final bool firmado;
  final String? folio;
  final String? clienteRfc;
  final String? proveedorRfc;
  final int? trabajadores;
  final String? desde;
  final String? hasta;
  final String? objeto;

  Map<String, Object?> aJson() => {
    'repseFolio': folio,
    'clientRfc': clienteRfc,
    'supplierRfc': proveedorRfc,
    'approxWorkers': trabajadores,
    'validFrom': desde,
    'validUntil': hasta,
    'signed': firmado,
    'purpose': objeto,
  };
}

/// **De la emisión en adelante** (Cobranza F3): lo que se emitió, a quién se envió, lo que se
/// debe y los archivos. Seventra **anota** la factura que ya se sacó en otro lado.
library;

import '../../../../core/fechas/dia_de_negocio.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

/// Lo que se emitió de verdad.
class EmisionDelDocumento {
  const EmisionDelDocumento({
    required this.folio,
    required this.folioFiscal,
    required this.fecha,
    required this.importeMenores,
    required this.observaciones,
  });

  static EmisionDelDocumento? deJson(Object? json) => json is Map<String, dynamic>
      ? EmisionDelDocumento(
          folio: json['folio'] as String,
          folioFiscal: json['uuid'] as String?,
          fecha: _dia(json['issuedOn']),
          importeMenores: json['amountMinor'] as int,
          observaciones: json['notes'] as String?,
        )
      : null;

  final String folio;

  /// El UUID. Nunca en un recibo.
  final String? folioFiscal;

  final DiaDeNegocio fecha;

  /// Con IVA.
  final int importeMenores;

  final String? observaciones;
}

class EnvioDelDocumento {
  const EnvioDelDocumento({
    required this.fecha,
    required this.observaciones,
    required this.correos,
  });

  static EnvioDelDocumento? deJson(Object? json) => json is Map<String, dynamic>
      ? EnvioDelDocumento(
          fecha: _dia(json['sentOn']),
          observaciones: json['notes'] as String?,
          correos: [for (final c in json['emails'] as List) c as String],
        )
      : null;

  final DiaDeNegocio fecha;
  final String? observaciones;

  /// A los que de verdad se mandó.
  final List<String> correos;
}

/// Lo que se debe por un documento emitido.
class PorCobrar {
  const PorCobrar({
    required this.id,
    required this.cancelada,
    required this.originalMenores,
    required this.saldoMenores,
    required this.moneda,
    required this.vence,
  });

  static PorCobrar? deJson(Object? json) => json is Map<String, dynamic>
      ? PorCobrar(
          id: json['id'] as String,
          cancelada: json['cancelled'] as bool,
          originalMenores: json['originalMinor'] as int,
          saldoMenores: json['balanceMinor'] as int,
          moneda: json['currency'] as String,
          vence: _dia(json['dueOn']),
        )
      : null;

  final String id;
  final bool cancelada;
  final int originalMenores;
  final int saldoMenores;
  final String moneda;
  final DiaDeNegocio vence;

  bool get tienePagos => saldoMenores != originalMenores;
}

enum ClaseDeArchivo {
  pdf('pdf', ['pdf']),
  xml('xml', ['xml']),
  soporte('soporte', ['pdf', 'jpg', 'jpeg', 'png']);

  const ClaseDeArchivo(this.codigo, this.extensiones);

  final String codigo;
  final List<String> extensiones;

  static ClaseDeArchivo deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

class ArchivoDelDocumento {
  const ArchivoDelDocumento({
    required this.id,
    required this.clase,
    required this.vigente,
    required this.nombre,
    required this.tipo,
    required this.bytes,
    required this.quien,
    required this.cuando,
  });

  factory ArchivoDelDocumento.deJson(Map<String, dynamic> json) => ArchivoDelDocumento(
    id: json['id'] as String,
    clase: ClaseDeArchivo.deCodigo(json['category'] as String),
    vigente: json['isCurrent'] as bool,
    nombre: json['fileName'] as String,
    tipo: json['contentType'] as String?,
    bytes: json['sizeBytes'] as int?,
    quien: json['linkedBy'] as String,
    cuando: DateTime.parse(json['linkedAt'] as String),
  );

  final String id;
  final ClaseDeArchivo clase;

  /// Falso si otro lo reemplazó. **Se conserva** y se puede abrir.
  final bool vigente;

  final String nombre;
  final String? tipo;
  final int? bytes;
  final String quien;
  final DateTime cuando;
}

/// Un renglón de «Qué ha pasado con este documento». **Las frases las escribe el servidor.**
class SucesoDelDocumento {
  const SucesoDelDocumento({
    required this.cuando,
    required this.quien,
    required this.titulo,
    required this.detalle,
  });

  factory SucesoDelDocumento.deJson(Map<String, dynamic> json) => SucesoDelDocumento(
    cuando: DateTime.parse(json['occurredAt'] as String),
    quien: json['by'] as String?,
    titulo: json['title'] as String,
    detalle: json['detail'] as String?,
  );

  final DateTime cuando;
  final String? quien;
  final String titulo;
  final String? detalle;
}

/// Lo que dice el XML. **Sólo propone**: se guarda lo que la persona confirma.
class FacturaLeida {
  const FacturaLeida({
    required this.folio,
    required this.folioFiscal,
    required this.fecha,
    required this.importeMenores,
    required this.avisos,
  });

  factory FacturaLeida.deJson(Map<String, dynamic> json) => FacturaLeida(
    folio: json['folio'] as String?,
    folioFiscal: json['uuid'] as String,
    fecha: _dia(json['issuedOn']),
    importeMenores: json['amountMinor'] as int,
    avisos: [for (final a in json['warnings'] as List) a as String],
  );

  /// Nulo si la factura no lo trae: el SAT no lo exige.
  final String? folio;

  final String folioFiscal;
  final DiaDeNegocio fecha;
  final int importeMenores;

  /// Lo que no coincide con el documento.
  final List<String> avisos;
}

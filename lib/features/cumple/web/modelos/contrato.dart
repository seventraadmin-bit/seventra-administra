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
    this.avisos = const [],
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
    avisos: [
      if (j['warnings'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) AvisoDelCruce.deJson(x),
    ],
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

  /// CU-8B: los cruces que no salieron bien, para que el proveedor sepa qué corregir.
  final List<AvisoDelCruce> avisos;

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

// -----------------------------------------------------------------------------
// CU-8B · los cruces del contrato, lo que ve el cliente y la lista de trabajadores
// -----------------------------------------------------------------------------

/// Un cruce del contrato que no salió bien: `contrato_otro_folio`, `contrato_otro_rfc`,
/// `contrato_sin_firmas`, `contrato_mas_personal`, `contrato_por_vencer` o `contrato_vencido`.
@immutable
class AvisoDelCruce {
  const AvisoDelCruce({required this.codigo, required this.texto});

  factory AvisoDelCruce.deJson(Map<String, dynamic> j) =>
      AvisoDelCruce(codigo: _texto(j['code']) ?? '', texto: _texto(j['text']) ?? '');

  final String codigo;
  final String texto;

  /// El vencido es el único que puede llegar a detener el pago.
  bool get esVencido => codigo == 'contrato_vencido';
}

/// Cómo salió un renglón del cruce, para pintar su chip.
enum ResultadoDelCruce {
  coincide,
  aviso,
  porVencer,
  vencido,
  tuDecides,
  sinDato;

  static ResultadoDelCruce deCodigo(Object? v) => switch (v) {
    'coincide' => coincide,
    'aviso' => aviso,
    'por_vencer' => porVencer,
    'vencido' => vencido,
    'tu_decides' => tuDecides,
    _ => sinDato,
  };
}

/// Un renglón de «El contrato» del cliente (pantalla B): qué dice, contra qué se cruzó y cómo salió.
@immutable
class RenglonDelCruce {
  const RenglonDelCruce({
    required this.codigo,
    required this.dice,
    required this.contra,
    required this.resultado,
    required this.etiqueta,
    this.pista,
  });

  factory RenglonDelCruce.deJson(Map<String, dynamic> j) {
    final resultado = ResultadoDelCruce.deCodigo(j['result']);
    return RenglonDelCruce(
      codigo: _texto(j['code']) ?? '',
      dice: _texto(j['says']) ?? '—',
      contra: _texto(j['against']) ?? '—',
      resultado: resultado,
      etiqueta: _texto(j['label']) ?? switch (resultado) {
        ResultadoDelCruce.coincide => 'Coincide',
        ResultadoDelCruce.aviso => 'Aviso',
        ResultadoDelCruce.porVencer => 'Por vencer',
        ResultadoDelCruce.vencido => 'Vencido',
        ResultadoDelCruce.tuDecides => 'Tú decides',
        ResultadoDelCruce.sinDato => 'Sin dato',
      },
      pista: _texto(j['hint']),
    );
  }

  /// `repse_folio`, `approx_workers`, `valid_until`, `purpose`, `signed` o `rfcs`.
  final String codigo;

  /// «Folio REPSE 48213», «Aproximadamente 12 trabajadores»…
  final String dice;

  /// «Padrón de la STPS, hoy 6:05», «Personal del servicio en enero: 15»…
  final String contra;
  final ResultadoDelCruce resultado;

  /// «Coincide», «25 % más», «Vence en 12 días»…
  final String etiqueta;

  /// Qué hacer: «Pide al proveedor un convenio o revisa la plantilla».
  final String? pista;
}

/// El contrato de un servicio, del lado del cliente. Nunca trae montos.
///
/// `estado`: `sin_contrato`, `por_confirmar`, `en_revision` o `confirmado`.
@immutable
class ContratoParaElCliente {
  const ContratoParaElCliente({
    required this.ligaId,
    required this.estado,
    this.leidoEl,
    this.confirmadoPor,
    this.lector,
    this.documentoId,
    this.archivoId,
    this.renglones = const [],
    this.tolerancia = 20,
    this.toleranciaEsDelCliente = false,
    this.mensaje,
  });

  factory ContratoParaElCliente.deJson(Map<String, dynamic> j) => ContratoParaElCliente(
    ligaId: _texto(j['linkId']) ?? '',
    estado: _texto(j['status']) ?? 'sin_contrato',
    leidoEl: _instante(j['readAt']),
    confirmadoPor: _texto(j['confirmedBy']),
    lector: _texto(j['reader']),
    documentoId: _texto(j['documentId']),
    archivoId: _texto(j['supplierFileId']),
    renglones: [
      if (j['rows'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) RenglonDelCruce.deJson(x),
    ],
    tolerancia: _entero(j['overStaffPct']) ?? 20,
    toleranciaEsDelCliente: j['overStaffPctIsClient'] == true,
    mensaje: _texto(j['message']),
  );

  final String ligaId;
  final String estado;
  final DateTime? leidoEl;

  /// Cómo quedó lo vigente: `escaneo` (lo leído, confirmado por el proveedor), `escrito`
  /// (el proveedor lo escribió o corrigió) o `proveedor`.
  final String? confirmadoPor;

  /// `texto` (un PDF con texto) o `escaneo`.
  final String? lector;

  /// Para «Ver el contrato»: el documento y el archivo, con la descarga de siempre.
  final String? documentoId;
  final String? archivoId;
  final List<RenglonDelCruce> renglones;

  /// La tolerancia de personal contra el contrato que cuenta hoy, en por ciento.
  final int tolerancia;

  /// Verdadero si la fijó el cliente; falso, la de SEVENTRA.
  final bool toleranciaEsDelCliente;

  /// Lo que dice el servidor mientras no hay renglones.
  final String? mensaje;

  bool get sinContrato => estado == 'sin_contrato';
  bool get porConfirmar => estado == 'por_confirmar';
  bool get sePuedeVer => documentoId != null && archivoId != null;
}

/// Una persona en la lista de trabajadores del servicio: sólo nombre y puesto (sin CURP, NSS,
/// RFC ni salario).
@immutable
class TrabajadorDeLaLista {
  const TrabajadorDeLaLista({required this.nombre, this.puesto});

  factory TrabajadorDeLaLista.deJson(Map<String, dynamic> j) =>
      TrabajadorDeLaLista(nombre: _texto(j['name']) ?? '—', puesto: _texto(j['position']));

  final String nombre;
  final String? puesto;
}

/// La lista de trabajadores de un servicio en un mes: la arma Cumple con el personal del
/// servicio y el proveedor la confirma.
///
/// `estado`: `por_confirmar`, `confirmada` o `sin_personal`.
@immutable
class ListaDeTrabajadores {
  const ListaDeTrabajadores({
    required this.periodo,
    required this.estado,
    this.confirmadaEl,
    this.trabajadores = const [],
    this.cambioDespues = false,
    int? cuantos,
  }) : cuantos = cuantos ?? trabajadores.length;

  factory ListaDeTrabajadores.deJson(Map<String, dynamic> j) => ListaDeTrabajadores(
    periodo: _texto(j['period']) ?? '',
    estado: _texto(j['status']) ?? 'por_confirmar',
    confirmadaEl: _instante(j['confirmedAt']),
    trabajadores: [
      if (j['workers'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) TrabajadorDeLaLista.deJson(x),
    ],
    cambioDespues: j['changedSinceConfirmation'] == true,
    cuantos: _entero(j['workersCount']),
  );

  /// `yyyy-MM`.
  final String periodo;
  final String estado;
  final DateTime? confirmadaEl;
  final List<TrabajadorDeLaLista> trabajadores;

  /// Del lado del proveedor: el personal cambió después de confirmar.
  final bool cambioDespues;

  /// Cuántas personas tiene la lista (`workersCount`).
  final int cuantos;

  bool get confirmada => estado == 'confirmada';
  bool get sinPersonal => estado == 'sin_personal' || (trabajadores.isEmpty && estado != 'confirmada');
}

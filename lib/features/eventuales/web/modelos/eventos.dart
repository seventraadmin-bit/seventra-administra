/// **EVENTUALES** (12A): un trabajo de una sola vez, para cualquier giro — una boda, una expo, una
/// posada, una limpieza profunda, un mantenimiento de un día —, aparte de los servicios fijos.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/modelos/finanzas.dart';

DiaDeNegocio? _dia(Object? json) => json is String ? DiaDeNegocio.deTexto(json) : null;

DateTime? _cuando(Object? json) => switch (json) {
  final String s => DateTime.tryParse(s)?.toLocal(),
  _ => null,
};

/// La hora del lugar, sin zona: «2026-12-26T17:00:00» se lee tal cual, sin moverla.
DateTime _hora(Object? json) => DateTime.parse((json as String).replaceAll('Z', ''));

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  if (json is List)
    for (final x in json)
      if (x is Map<String, dynamic>) leer(x),
];

typedef CancelacionDeEvento = ({DateTime? cuando, String? quien, String motivo});

CancelacionDeEvento? _cancelacion(Object? json) => switch (json) {
  final Map<String, dynamic> c => (
    cuando: _cuando(c['cancelledAt']),
    quien: c['cancelledBy'] as String?,
    motivo: c['reason'] as String? ?? '',
  ),
  _ => null,
};

/// Próximo, en curso y terminado salen de la fecha y la hora; cancelado, de su cancelación.
enum EstadoDeEvento {
  proximo('proximo', 'Próximo'),
  enCurso('en_curso', 'En curso'),
  terminado('terminado', 'Terminado'),
  cancelado('cancelado', 'Cancelado');

  const EstadoDeEvento(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDeEvento deCodigo(String? c) =>
      values.firstWhere((e) => e.codigo == c, orElse: () => EstadoDeEvento.proximo);
}

/// Cómo va el IVA en lo que se cobra. La tasa es la de Cobranza: 16 %.
enum TratoDeIva {
  masIva('mas_iva', 'Más IVA', 'los precios no lo traen: se suma el 16 %'),
  ivaIncluido('iva_incluido', 'IVA incluido', 'los precios ya lo traen'),
  sinIva('no_aplica', 'Sin IVA', 'no lleva IVA');

  const TratoDeIva(this.codigo, this.nombre, this.explicacion);

  final String codigo;
  final String nombre;
  final String explicacion;

  static TratoDeIva deCodigo(String? c) => values.firstWhere((e) => e.codigo == c, orElse: () => TratoDeIva.masIva);

  /// Lo que se vende sin IVA, el IVA y el total, en centavos; redondea como el servidor.
  ({int subtotal, int iva, int total}) cuenta(int suma) {
    int redondear(double x) => x.isNegative ? -(-x).round() : x.round();

    return switch (this) {
      TratoDeIva.masIva => (subtotal: suma, iva: redondear(suma * 16 / 100), total: suma + redondear(suma * 16 / 100)),
      TratoDeIva.ivaIncluido => (
        subtotal: redondear(suma * 100 / 116),
        iva: suma - redondear(suma * 100 / 116),
        total: suma,
      ),
      TratoDeIva.sinIva => (subtotal: suma, iva: 0, total: suma),
    };
  }
}

/// Quién lo pide: un cliente o alguien de fuera.
class QuienLoPide {
  const QuienLoPide({
    required this.deFuera,
    required this.clienteId,
    required this.folioDelCliente,
    required this.nombre,
    required this.contacto,
    required this.telefono,
    required this.correo,
  });

  factory QuienLoPide.deJson(Map<String, dynamic> j) => QuienLoPide(
    deFuera: j['external'] as bool? ?? false,
    clienteId: j['clientId'] as String?,
    folioDelCliente: j['clientCode'] as String?,
    nombre: j['name'] as String,
    contacto: j['contact'] as String?,
    telefono: j['phone'] as String?,
    correo: j['email'] as String?,
  );

  final bool deFuera;
  final String? clienteId;
  final String? folioDelCliente;

  /// La persona de fuera, o el cliente.
  final String nombre;

  /// Con quién se habló, si lo pide un cliente.
  final String? contacto;
  final String? telefono;
  final String? correo;
}

class ResultadoDeEvento {
  const ResultadoDeEvento({
    required this.vendidoMenores,
    required this.personalMenores,
    required this.otrosMenores,
    required this.costoMenores,
    required this.dejaMenores,
    required this.dejaPct,
  });

  factory ResultadoDeEvento.deJson(Map<String, dynamic> j) => ResultadoDeEvento(
    vendidoMenores: j['soldMinor'] as int,
    personalMenores: j['staffMinor'] as int? ?? 0,
    otrosMenores: j['otherCostsMinor'] as int? ?? 0,
    costoMenores: j['costMinor'] as int? ?? 0,
    dejaMenores: j['leftMinor'] as int,
    dejaPct: (j['leftPct'] as num?)?.toDouble() ?? 0,
  );

  /// Sin IVA.
  final int vendidoMenores;
  final int personalMenores;
  final int otrosMenores;
  final int costoMenores;
  final int dejaMenores;
  final double dejaPct;
}

class Evento {
  const Evento({
    required this.id,
    required this.version,
    required this.folio,
    required this.nombre,
    required this.estado,
    required this.quien,
    required this.inicia,
    required this.termina,
    required this.lugar,
    required this.iva,
    required this.subtotalMenores,
    required this.ivaMenores,
    required this.totalMenores,
    required this.cobradoMenores,
    required this.faltaMenores,
    required this.resultado,
    required this.llevaFactura,
    required this.conFactura,
    required this.seEspera,
    required this.cancelacion,
  });

  factory Evento.deJson(Map<String, dynamic> j) => Evento(
    id: j['id'] as String,
    version: j['version'] as int,
    folio: j['code'] as String,
    nombre: j['name'] as String,
    estado: EstadoDeEvento.deCodigo(j['state'] as String?),
    quien: QuienLoPide.deJson(j['requester'] as Map<String, dynamic>),
    inicia: _hora(j['startsAt']),
    termina: _hora(j['endsAt']),
    lugar: j['place'] as String,
    iva: TratoDeIva.deCodigo(j['taxTreatment'] as String?),
    subtotalMenores: j['subtotalMinor'] as int,
    ivaMenores: j['taxMinor'] as int,
    totalMenores: j['totalMinor'] as int,
    cobradoMenores: j['collectedMinor'] as int,
    faltaMenores: j['balanceMinor'] as int,
    resultado: ResultadoDeEvento.deJson(j['result'] as Map<String, dynamic>),
    llevaFactura: j['invoiceRequired'] as bool? ?? false,
    conFactura: j['hasInvoice'] as bool? ?? false,
    seEspera: _dia(j['expectedPaymentOn']),
    cancelacion: _cancelacion(j['cancellation']),
  );

  final String id;
  final int version;
  final String folio;
  final String nombre;
  final EstadoDeEvento estado;
  final QuienLoPide quien;

  /// La hora del lugar.
  final DateTime inicia;
  final DateTime termina;
  final String lugar;
  final TratoDeIva iva;
  final int subtotalMenores;
  final int ivaMenores;
  final int totalMenores;
  final int cobradoMenores;
  final int faltaMenores;
  final ResultadoDeEvento resultado;
  final bool llevaFactura;

  /// Tiene una factura vigente.
  final bool conFactura;
  final DiaDeNegocio? seEspera;
  final CancelacionDeEvento? cancelacion;

  bool get cancelado => cancelacion != null;
}

class TotalesDeEventos {
  const TotalesDeEventos({
    required this.cuantos,
    required this.vendidoMenores,
    required this.costoMenores,
    required this.dejaMenores,
    required this.dejaPct,
    required this.porCobrarMenores,
  });

  factory TotalesDeEventos.deJson(Map<String, dynamic> j) => TotalesDeEventos(
    cuantos: j['count'] as int,
    vendidoMenores: j['soldMinor'] as int,
    costoMenores: j['costMinor'] as int,
    dejaMenores: j['leftMinor'] as int,
    dejaPct: (j['leftPct'] as num?)?.toDouble() ?? 0,
    porCobrarMenores: j['pendingMinor'] as int,
  );

  final int cuantos;
  final int vendidoMenores;
  final int costoMenores;
  final int dejaMenores;
  final double dejaPct;
  final int porCobrarMenores;
}

class ListaDeEventos {
  const ListaDeEventos({required this.eventos, required this.totales, required this.cancelados});

  factory ListaDeEventos.deJson(Map<String, dynamic> j) => ListaDeEventos(
    eventos: _lista(j['events'], Evento.deJson),
    totales: TotalesDeEventos.deJson(j['totals'] as Map<String, dynamic>),
    cancelados: j['cancelledCount'] as int? ?? 0,
  );

  final List<Evento> eventos;

  /// De los vigentes del mes.
  final TotalesDeEventos totales;
  final int cancelados;
}

class ReceptorDeEvento {
  const ReceptorDeEvento({
    required this.razonSocialId,
    required this.nombre,
    required this.rfc,
    required this.regimen,
    required this.nombreDelRegimen,
    required this.codigoPostal,
  });

  factory ReceptorDeEvento.deJson(Map<String, dynamic> j) => ReceptorDeEvento(
    razonSocialId: j['fiscalEntityId'] as String?,
    nombre: j['legalName'] as String,
    rfc: j['taxId'] as String?,
    regimen: j['regimeCode'] as String?,
    nombreDelRegimen: j['regimeName'] as String?,
    codigoPostal: j['postalCode'] as String?,
  );

  /// Una razón social del cliente; nulo si se capturó en el evento.
  final String? razonSocialId;
  final String nombre;
  final String? rfc;
  final String? regimen;
  final String? nombreDelRegimen;
  final String? codigoPostal;
}

class PartidaDeEvento {
  const PartidaDeEvento({required this.concepto, required this.cantidad, required this.precioMenores, required this.importeMenores});

  factory PartidaDeEvento.deJson(Map<String, dynamic> j) => PartidaDeEvento(
    concepto: j['concept'] as String,
    cantidad: (j['quantity'] as num).toDouble(),
    precioMenores: j['unitPriceMinor'] as int,
    importeMenores: j['amountMinor'] as int,
  );

  final String concepto;
  final double cantidad;
  final int precioMenores;
  final int importeMenores;
}

class FacturaDeEvento {
  const FacturaDeEvento({
    required this.folio,
    required this.uuid,
    required this.dia,
    required this.quien,
    required this.cancelacion,
  });

  factory FacturaDeEvento.deJson(Map<String, dynamic> j) => FacturaDeEvento(
    folio: j['folio'] as String,
    uuid: j['uuid'] as String?,
    dia: _dia(j['issuedOn'])!,
    quien: j['registeredBy'] as String?,
    cancelacion: _cancelacion(j['cancellation']),
  );

  final String folio;
  final String? uuid;
  final DiaDeNegocio dia;
  final String? quien;
  final CancelacionDeEvento? cancelacion;

  bool get vigente => cancelacion == null;
}

class ArchivoDeEvento {
  const ArchivoDeEvento({
    required this.id,
    required this.clase,
    required this.vigente,
    required this.nombre,
    required this.tipoDeContenido,
    required this.quien,
    required this.cuando,
  });

  factory ArchivoDeEvento.deJson(Map<String, dynamic> j) => ArchivoDeEvento(
    id: j['id'] as String,
    clase: j['kind'] as String,
    vigente: j['isCurrent'] as bool? ?? false,
    nombre: j['fileName'] as String,
    tipoDeContenido: j['contentType'] as String?,
    quien: j['linkedBy'] as String? ?? '',
    cuando: _cuando(j['linkedAt']),
  );

  final String id;

  /// `pdf` o `xml`.
  final String clase;
  final bool vigente;
  final String nombre;
  final String? tipoDeContenido;
  final String quien;
  final DateTime? cuando;
}

class DetalleDeEvento {
  const DetalleDeEvento({
    required this.evento,
    required this.receptor,
    required this.direccion,
    required this.contactoEnElLugar,
    required this.telefonoDelLugar,
    required this.instrucciones,
    required this.nota,
    required this.partidas,
    required this.cobros,
    required this.devoluciones,
    required this.factura,
    required this.archivos,
    required this.quien,
    required this.alta,
  });

  factory DetalleDeEvento.deJson(Map<String, dynamic> j) => DetalleDeEvento(
    evento: Evento.deJson(j['event'] as Map<String, dynamic>),
    receptor: switch (j['receiver']) {
      final Map<String, dynamic> r => ReceptorDeEvento.deJson(r),
      _ => null,
    },
    direccion: j['address'] as String?,
    contactoEnElLugar: j['siteContact'] as String?,
    telefonoDelLugar: j['sitePhone'] as String?,
    instrucciones: j['instructions'] as String?,
    nota: j['notes'] as String?,
    partidas: _lista(j['lines'], PartidaDeEvento.deJson),
    cobros: _lista(j['payments'], Movimiento.deJson),
    devoluciones: _lista(j['refunds'], Movimiento.deJson),
    factura: switch (j['invoice']) {
      final Map<String, dynamic> f => FacturaDeEvento.deJson(f),
      _ => null,
    },
    archivos: _lista(j['files'], ArchivoDeEvento.deJson),
    quien: j['createdBy'] as String? ?? '',
    alta: _cuando(j['createdAt']),
  );

  final Evento evento;
  final ReceptorDeEvento? receptor;
  final String? direccion;
  final String? contactoEnElLugar;
  final String? telefonoDelLugar;
  final String? instrucciones;
  final String? nota;
  final List<PartidaDeEvento> partidas;

  /// También los cancelados.
  final List<Movimiento> cobros;

  /// Lo que se regresó al cancelarlo.
  final List<Movimiento> devoluciones;
  final FacturaDeEvento? factura;
  final List<ArchivoDeEvento> archivos;
  final String quien;
  final DateTime? alta;

  List<Movimiento> get cobrosVigentes => [
    for (final c in cobros)
      if (c.cancelacion == null) c,
  ];
}

class SucesoDeEvento {
  const SucesoDeEvento({required this.tipo, required this.motivo, required this.cambios, required this.quien, required this.cuando});

  factory SucesoDeEvento.deJson(Map<String, dynamic> j) => SucesoDeEvento(
    tipo: j['kind'] as String,
    motivo: j['reason'] as String?,
    cambios: [
      if (j['changes'] case final List l)
        for (final x in l)
          if (x is String) x,
    ],
    quien: j['by'] as String?,
    cuando: _cuando(j['at']),
  );

  final String tipo;
  final String? motivo;
  final List<String> cambios;
  final String? quien;
  final DateTime? cuando;

  String get titulo => switch (tipo) {
    'alta' => 'Se registró',
    'corregido' => 'Se corrigió',
    'cobro' => 'Cobro',
    'cobro_cancelado' => 'Se canceló un cobro',
    'factura' => 'Se registró la factura',
    'factura_cancelada' => 'Se canceló la factura',
    'archivo' => 'Archivo de la factura',
    'cancelado' => 'Se canceló el evento',
    _ => tipo,
  };
}

/// Lo que pasaría al cancelarlo, antes de hacerlo.
class AntesDeCancelar {
  const AntesDeCancelar({required this.sePuede, required this.porQueNo, required this.cobros, required this.cobradoMenores});

  factory AntesDeCancelar.deJson(Map<String, dynamic> j) => AntesDeCancelar(
    sePuede: j['canCancel'] as bool? ?? false,
    porQueNo: j['blocker'] as String?,
    cobros: _lista(j['payments'], Movimiento.deJson),
    cobradoMenores: j['collectedMinor'] as int? ?? 0,
  );

  final bool sePuede;
  final String? porQueNo;
  final List<Movimiento> cobros;
  final int cobradoMenores;
}

// ---------------------------------------------------------------------------
// Lo que se guarda
// ---------------------------------------------------------------------------

String _horaEnTexto(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}'
    'T${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

class PartidaPorGuardar {
  const PartidaPorGuardar({required this.concepto, required this.cantidad, required this.precioMenores});

  final String concepto;
  final double cantidad;
  final int precioMenores;

  int get importeMenores => (cantidad * precioMenores).round();

  Map<String, dynamic> get json => {'concept': concepto.trim(), 'quantity': cantidad, 'unitPriceMinor': precioMenores};
}

/// Un cobro: a qué cuenta entró, cuánto, cuándo y cómo.
class CobroPorGuardar {
  const CobroPorGuardar({required this.cuentaId, required this.importeMenores, required this.dia, required this.forma, this.nota});

  final String cuentaId;
  final int importeMenores;
  final DiaDeNegocio dia;
  final String forma;
  final String? nota;

  Map<String, dynamic> get json => {
    'accountId': cuentaId,
    'amountMinor': importeMenores,
    'occurredOn': dia.enTexto,
    'form': forma,
    if (nota?.trim().isNotEmpty ?? false) 'notes': nota!.trim(),
  };
}

class EventoPorGuardar {
  const EventoPorGuardar({
    required this.nombre,
    required this.clienteId,
    required this.quienLoPide,
    required this.telefono,
    required this.correo,
    required this.llevaFactura,
    required this.razonSocialId,
    required this.receptor,
    required this.rfc,
    required this.regimen,
    required this.codigoPostal,
    required this.inicia,
    required this.termina,
    required this.lugar,
    required this.direccion,
    required this.contactoEnElLugar,
    required this.telefonoDelLugar,
    required this.instrucciones,
    required this.iva,
    required this.partidas,
    required this.seEspera,
    required this.nota,
    this.anticipo,
  });

  final String nombre;
  final String? clienteId;

  /// La persona de fuera, o con quién se habló del cliente.
  final String? quienLoPide;
  final String? telefono;
  final String? correo;
  final bool llevaFactura;
  final String? razonSocialId;
  final String? receptor;
  final String? rfc;
  final String? regimen;
  final String? codigoPostal;
  final DateTime inicia;
  final DateTime termina;
  final String lugar;
  final String? direccion;
  final String? contactoEnElLugar;
  final String? telefonoDelLugar;
  final String? instrucciones;
  final TratoDeIva iva;
  final List<PartidaPorGuardar> partidas;
  final DiaDeNegocio? seEspera;
  final String? nota;
  final CobroPorGuardar? anticipo;

  static String? _t(String? s) => (s?.trim().isEmpty ?? true) ? null : s!.trim();

  Map<String, dynamic> get json => {
    'name': nombre.trim(),
    'clientId': clienteId,
    'requesterName': _t(quienLoPide),
    'requesterPhone': _t(telefono),
    'requesterEmail': _t(correo),
    'invoiceRequired': llevaFactura,
    if (llevaFactura) ...{
      'fiscalEntityId': razonSocialId,
      if (razonSocialId == null) ...{
        'receiverLegalName': _t(receptor),
        'receiverTaxId': _t(rfc)?.toUpperCase(),
        'receiverRegimeCode': _t(regimen),
        'receiverPostalCode': _t(codigoPostal),
      },
    },
    'startsAt': _horaEnTexto(inicia),
    'endsAt': _horaEnTexto(termina),
    'place': lugar.trim(),
    'address': _t(direccion),
    'siteContact': _t(contactoEnElLugar),
    'sitePhone': _t(telefonoDelLugar),
    'instructions': _t(instrucciones),
    'taxTreatment': iva.codigo,
    'lines': [for (final p in partidas) p.json],
    'expectedPaymentOn': seEspera?.enTexto,
    'notes': _t(nota),
    if (anticipo case final a?) 'advance': a.json,
  };
}

// ---------------------------------------------------------------------------
// Lo que se puede elegir
// ---------------------------------------------------------------------------

typedef RazonParaEvento = ({String id, String nombre, String? rfc});

class ClienteParaEvento {
  const ClienteParaEvento({required this.id, required this.folio, required this.nombre, required this.razones});

  factory ClienteParaEvento.deJson(Map<String, dynamic> j) => ClienteParaEvento(
    id: j['id'] as String,
    folio: j['code'] as String,
    nombre: j['name'] as String,
    razones: _lista(
      j['fiscalEntities'],
      (r) => (id: r['id'] as String, nombre: r['legalName'] as String, rfc: r['taxId'] as String?),
    ),
  );

  final String id;
  final String folio;
  final String nombre;
  final List<RazonParaEvento> razones;
}

typedef RegimenFiscal = ({String codigo, String nombre, bool fisica, bool moral});

class OpcionesDeEvento {
  const OpcionesDeEvento({required this.clientes, required this.cuentas, required this.regimenes});

  factory OpcionesDeEvento.deJson(Map<String, dynamic> j) => OpcionesDeEvento(
    clientes: _lista(j['clients'], ClienteParaEvento.deJson),
    cuentas: [
      for (final c in _lista(j['accounts'], CuentaFinanciera.deJson))
        if (c.activa && !c.faltaElSaldoInicial) c,
    ],
    regimenes: _lista(
      j['regimes'],
      (r) => (
        codigo: r['code'] as String,
        nombre: r['name'] as String,
        fisica: r['personaFisica'] as bool? ?? true,
        moral: r['personaMoral'] as bool? ?? true,
      ),
    ),
  );

  final List<ClienteParaEvento> clientes;

  /// Activas, en pesos y con su saldo inicial.
  final List<CuentaFinanciera> cuentas;
  final List<RegimenFiscal> regimenes;
}

/// El campo que el servidor nombra cuando rechaza el folio fiscal.
const campoDelFolioFiscal = 'uuid';

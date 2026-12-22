/// **EVENTUALES** (12A): un trabajo de una sola vez, para cualquier giro — una boda, una expo, una
/// posada, una limpieza profunda, un mantenimiento de un día —, aparte de los servicios fijos.
///
/// 12B: su personal con sus turnos, lo que se le paga y los otros costos.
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
    this.materialMenores = 0,
  });

  factory ResultadoDeEvento.deJson(Map<String, dynamic> j) => ResultadoDeEvento(
    vendidoMenores: j['soldMinor'] as int,
    personalMenores: j['staffMinor'] as int? ?? 0,
    otrosMenores: j['otherCostsMinor'] as int? ?? 0,
    costoMenores: j['costMinor'] as int? ?? 0,
    dejaMenores: j['leftMinor'] as int,
    dejaPct: (j['leftPct'] as num?)?.toDouble() ?? 0,
    materialMenores: j['materialMinor'] as int? ?? 0,
  );

  /// Sin IVA.
  final int vendidoMenores;
  final int personalMenores;
  final int otrosMenores;
  final int costoMenores;
  final int dejaMenores;
  final double dejaPct;

  /// Lo que vale el material que salió de la bodega para el evento.
  final int materialMenores;
}

/// EVENTUALES 12B — una entrega de Compras e inventario al evento: el material que salió de la bodega.
class MaterialDeEvento {
  const MaterialDeEvento({
    required this.entregaId,
    required this.folio,
    required this.dia,
    required this.bodega,
    required this.resumen,
    required this.valeMenores,
    required this.cancelada,
  });

  factory MaterialDeEvento.deJson(Map<String, dynamic> j) => MaterialDeEvento(
    entregaId: j['deliveryId'] as String,
    folio: j['code'] as String,
    dia: _dia(j['deliveredOn'])!,
    bodega: j['branchName'] as String? ?? '',
    resumen: j['summary'] as String? ?? '',
    valeMenores: j['amountMinor'] as int? ?? 0,
    cancelada: j['cancelled'] == true,
  );

  final String entregaId;
  final String folio;
  final DiaDeNegocio dia;
  final String bodega;

  /// «Gel antibacterial 5 piezas · Jerga 6 piezas».
  final String resumen;
  final int valeMenores;
  final bool cancelada;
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
    this.personal = const [],
    this.costos = const [],
    this.pagos = const [],
    this.material = const [],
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
    personal: _lista(j['staff'], PersonaDeEvento.deJson),
    costos: _lista(j['costs'], CostoDeEvento.deJson),
    pagos: _lista(j['staffAndCostPayments'], PagoDeEvento.deJson),
    material: _lista(j['materials'], MaterialDeEvento.deJson),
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

  /// Su personal con sus turnos, también a quien se quitó.
  final List<PersonaDeEvento> personal;

  /// Sus otros costos, también los cancelados.
  final List<CostoDeEvento> costos;

  /// Lo que se pagó al personal y de los costos, también lo revertido.
  final List<PagoDeEvento> pagos;

  /// El material que salió de la bodega para el evento, también lo de entregas canceladas.
  final List<MaterialDeEvento> material;

  List<PersonaDeEvento> get personalVigente => [
    for (final p in personal)
      if (p.cancelacion == null) p,
  ];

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
    'personal' => 'Se agregó al personal',
    'personal_corregido' => 'Se corrigió a una persona del personal',
    'personal_quitado' => 'Se quitó a una persona del personal',
    'turno_cancelado' => 'Se canceló un turno',
    'pago_al_personal' => 'Pago al personal',
    'pago_al_personal_revertido' => 'Se revirtió un pago al personal',
    'costo' => 'Se agregó un costo',
    'costo_corregido' => 'Se corrigió un costo',
    'costo_cancelado' => 'Se canceló un costo',
    'costo_pagado' => 'Se pagó un costo',
    'pago_de_costo_revertido' => 'Se revirtió el pago de un costo',
    _ => tipo,
  };
}

/// Lo que pasaría al cancelarlo, antes de hacerlo.
class AntesDeCancelar {
  const AntesDeCancelar({
    required this.sePuede,
    required this.porQueNo,
    required this.cobros,
    required this.cobradoMenores,
    this.turnosPorPagar = 0,
    this.personalPorPagarMenores = 0,
    this.personalPagadoMenores = 0,
    this.costosPorPagar = 0,
    this.costosPorPagarMenores = 0,
    this.costosPagadosMenores = 0,
  });

  factory AntesDeCancelar.deJson(Map<String, dynamic> j) => AntesDeCancelar(
    sePuede: j['canCancel'] as bool? ?? false,
    porQueNo: j['blocker'] as String?,
    cobros: _lista(j['payments'], Movimiento.deJson),
    cobradoMenores: j['collectedMinor'] as int? ?? 0,
    turnosPorPagar: j['unpaidShifts'] as int? ?? 0,
    personalPorPagarMenores: j['unpaidStaffMinor'] as int? ?? 0,
    personalPagadoMenores: j['paidStaffMinor'] as int? ?? 0,
    costosPorPagar: j['unpaidCosts'] as int? ?? 0,
    costosPorPagarMenores: j['unpaidCostsMinor'] as int? ?? 0,
    costosPagadosMenores: j['paidCostsMinor'] as int? ?? 0,
  );

  final bool sePuede;
  final String? porQueNo;
  final List<Movimiento> cobros;
  final int cobradoMenores;

  /// Lo que no se ha pagado se cancela con el evento; lo pagado se queda.
  final int turnosPorPagar;
  final int personalPorPagarMenores;
  final int personalPagadoMenores;
  final int costosPorPagar;
  final int costosPorPagarMenores;
  final int costosPagadosMenores;
}

// ---------------------------------------------------------------------------
// 12B · el personal, sus turnos, sus pagos y los otros costos
// ---------------------------------------------------------------------------

/// Cómo se le paga a una persona del evento.
enum ComoSeLePaga {
  aparte('aparte', 'Aparte'),
  nomina('nomina', 'Con su nómina');

  const ComoSeLePaga(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static ComoSeLePaga deCodigo(String? c) => values.firstWhere((e) => e.codigo == c, orElse: () => ComoSeLePaga.aparte);
}

/// Lo acordado: por cada turno o por cada hora.
enum BaseDePago {
  turno('turno', 'Por turno', 'por el turno'),
  hora('hora', 'Por hora', 'la hora');

  const BaseDePago(this.codigo, this.nombre, this.unidad);

  final String codigo;
  final String nombre;

  /// «$900.00 por el turno», «$100.00 la hora».
  final String unidad;

  static BaseDePago deCodigo(String? c) => values.firstWhere((e) => e.codigo == c, orElse: () => BaseDePago.turno);
}

/// Cómo va un turno o un costo.
enum EstadoDePago {
  porPagar('por_pagar', 'Por pagar'),

  /// Con su nómina: ya está en una nómina no cancelada (en borrador, cerrada o pagada).
  enNomina('en_nomina', 'En nómina'),
  pagado('pagado', 'Pagado'),
  cancelado('cancelado', 'Cancelado');

  const EstadoDePago(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDePago deCodigo(String? c) => values.firstWhere((e) => e.codigo == c, orElse: () => EstadoDePago.porPagar);
}

class TurnoDeEvento {
  const TurnoDeEvento({
    required this.id,
    required this.entra,
    required this.sale,
    required this.horas,
    required this.pagoMenores,
    required this.estado,
    required this.pagoId,
    required this.folioDelPago,
    required this.cancelacion,
    this.nominaFolio,
    this.nominaEstado,
  });

  factory TurnoDeEvento.deJson(Map<String, dynamic> j) => TurnoDeEvento(
    id: j['id'] as String,
    entra: _hora(j['startsAt']),
    sale: _hora(j['endsAt']),
    horas: (j['hours'] as num).toDouble(),
    pagoMenores: j['payMinor'] as int,
    estado: EstadoDePago.deCodigo(j['state'] as String?),
    pagoId: j['paymentId'] as String?,
    folioDelPago: j['paymentCode'] as String?,
    cancelacion: _cancelacion(j['cancellation']),
    nominaFolio: j['payrollCode'] as String?,
    nominaEstado: j['payrollStatus'] as String?,
  );

  final String id;

  /// La hora del lugar.
  final DateTime entra;
  final DateTime sale;
  final double horas;
  final int pagoMenores;
  final EstadoDePago estado;
  final String? pagoId;

  /// El egreso con que se le pagó aparte.
  final String? folioDelPago;
  final CancelacionDeEvento? cancelacion;

  /// Con su nómina: la nómina en que va («NOM-000012») y cómo está («borrador», «cerrada», «pagada»).
  final String? nominaFolio;
  final String? nominaEstado;

  bool get vigente => cancelacion == null;

  /// En una nómina cerrada o pagada: se le paga con ella y desde el evento ya no se mueve.
  bool get enNominaCerrada => nominaFolio != null && (nominaEstado == 'cerrada' || nominaEstado == 'pagada');

  /// Ya no se mueve desde el evento: se pagó aparte o está en una nómina cerrada.
  bool get fijo => pagoId != null || enNominaCerrada;
  bool get porPagar => vigente && !fijo;
}

class PersonaDeEvento {
  const PersonaDeEvento({
    required this.id,
    required this.deFuera,
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    required this.telefono,
    required this.puestoId,
    required this.puesto,
    required this.base,
    required this.tarifaMenores,
    required this.como,
    required this.nota,
    required this.turnos,
    required this.pagoMenores,
    required this.porPagarMenores,
    required this.cancelacion,
  });

  factory PersonaDeEvento.deJson(Map<String, dynamic> j) => PersonaDeEvento(
    id: j['id'] as String,
    deFuera: j['external'] as bool? ?? false,
    empleadoId: j['employeeId'] as String?,
    numero: j['employeeNumber'] as int?,
    nombre: j['name'] as String,
    telefono: j['phone'] as String?,
    puestoId: j['positionId'] as String,
    puesto: j['position'] as String,
    base: BaseDePago.deCodigo(j['payBasis'] as String?),
    tarifaMenores: j['rateMinor'] as int,
    como: ComoSeLePaga.deCodigo(j['payMode'] as String?),
    nota: j['notes'] as String?,
    turnos: _lista(j['shifts'], TurnoDeEvento.deJson),
    pagoMenores: j['payMinor'] as int? ?? 0,
    porPagarMenores: j['pendingMinor'] as int? ?? 0,
    cancelacion: _cancelacion(j['cancellation']),
  );

  final String id;
  final bool deFuera;
  final String? empleadoId;
  final int? numero;
  final String nombre;
  final String? telefono;
  final String puestoId;
  final String puesto;
  final BaseDePago base;
  final int tarifaMenores;
  final ComoSeLePaga como;
  final String? nota;

  /// También los cancelados.
  final List<TurnoDeEvento> turnos;

  /// Lo de sus turnos vigentes.
  final int pagoMenores;

  /// Lo de sus turnos vigentes que falta pagar.
  final int porPagarMenores;
  final CancelacionDeEvento? cancelacion;

  List<TurnoDeEvento> get turnosVigentes => [
    for (final t in turnos)
      if (t.vigente) t,
  ];

  /// `empleado · No. 118`, `de fuera · 81 5566 7788`.
  String get quienEs => deFuera
      ? ['de fuera', if (telefono case final t?) t].join(' · ')
      : ['empleado', if (numero case final n?) 'No. $n'].join(' · ');
}

/// Un pago del evento, al personal o de un otro costo, con su egreso.
class PagoDeEvento {
  const PagoDeEvento({
    required this.id,
    required this.clase,
    required this.personaId,
    required this.costoId,
    required this.para,
    required this.importeMenores,
    required this.egreso,
    required this.cancelacion,
  });

  factory PagoDeEvento.deJson(Map<String, dynamic> j) => PagoDeEvento(
    id: j['id'] as String,
    clase: j['kind'] as String,
    personaId: j['staffId'] as String?,
    costoId: j['costId'] as String?,
    para: j['for'] as String,
    importeMenores: j['amountMinor'] as int,
    egreso: Movimiento.deJson(j['outflow'] as Map<String, dynamic>),
    cancelacion: _cancelacion(j['cancellation']),
  );

  final String id;

  /// `personal` o `costo`.
  final String clase;
  final String? personaId;
  final String? costoId;

  /// La persona o el concepto.
  final String para;
  final int importeMenores;
  final Movimiento egreso;
  final CancelacionDeEvento? cancelacion;

  bool get vigente => cancelacion == null;
}

class CostoDeEvento {
  const CostoDeEvento({
    required this.id,
    required this.concepto,
    required this.detalle,
    required this.dia,
    required this.importeMenores,
    required this.estado,
    required this.pagoId,
    required this.pago,
    required this.cancelacion,
  });

  factory CostoDeEvento.deJson(Map<String, dynamic> j) => CostoDeEvento(
    id: j['id'] as String,
    concepto: j['concept'] as String,
    detalle: j['detail'] as String?,
    dia: _dia(j['occurredOn'])!,
    importeMenores: j['amountMinor'] as int,
    estado: EstadoDePago.deCodigo(j['state'] as String?),
    pagoId: j['paymentId'] as String?,
    pago: switch (j['payment']) {
      final Map<String, dynamic> m => Movimiento.deJson(m),
      _ => null,
    },
    cancelacion: _cancelacion(j['cancellation']),
  );

  final String id;
  final String concepto;
  final String? detalle;
  final DiaDeNegocio dia;
  final int importeMenores;
  final EstadoDePago estado;
  final String? pagoId;

  /// Su egreso vigente, si ya se pagó.
  final Movimiento? pago;
  final CancelacionDeEvento? cancelacion;

  bool get vigente => cancelacion == null;
}

/// Otro turno de un empleado cerca de este evento.
class TurnoEnOtroEvento {
  const TurnoEnOtroEvento({required this.folio, required this.nombre, required this.entra, required this.sale, required this.puesto});

  factory TurnoEnOtroEvento.deJson(Map<String, dynamic> j) => TurnoEnOtroEvento(
    folio: j['eventCode'] as String,
    nombre: j['eventName'] as String,
    entra: _hora(j['startsAt']),
    sale: _hora(j['endsAt']),
    puesto: j['position'] as String,
  );

  final String folio;
  final String nombre;
  final DateTime entra;
  final DateTime sale;
  final String puesto;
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

class TurnoPorGuardar {
  const TurnoPorGuardar({required this.entra, required this.sale, this.id});

  /// El que ya tenía, al corregir.
  final String? id;
  final DateTime entra;
  final DateTime sale;

  double get horas => sale.difference(entra).inMinutes / 60;

  Map<String, dynamic> get json => {if (id case final i?) 'id': i, 'startsAt': _horaEnTexto(entra), 'endsAt': _horaEnTexto(sale)};
}

class PersonaPorGuardar {
  const PersonaPorGuardar({
    required this.empleadoId,
    required this.nombre,
    required this.telefono,
    required this.puestoId,
    required this.base,
    required this.tarifaMenores,
    required this.como,
    required this.nota,
    required this.turnos,
  });

  /// Un empleado; nulo es alguien de fuera.
  final String? empleadoId;
  final String? nombre;
  final String? telefono;
  final String puestoId;
  final BaseDePago base;
  final int tarifaMenores;
  final ComoSeLePaga como;
  final String? nota;
  final List<TurnoPorGuardar> turnos;

  /// Lo de un turno, como lo cuenta el servidor.
  static int pagoDe(BaseDePago base, int tarifa, TurnoPorGuardar t) =>
      base == BaseDePago.turno ? tarifa : (tarifa * ((t.horas * 100).round() / 100)).round();

  static String? _t(String? s) => (s?.trim().isEmpty ?? true) ? null : s!.trim();

  Map<String, dynamic> get json => {
    'employeeId': empleadoId,
    if (empleadoId == null) ...{'externalName': _t(nombre), 'externalPhone': _t(telefono)},
    'positionId': puestoId,
    'payBasis': base.codigo,
    'rateMinor': tarifaMenores,
    'payMode': como.codigo,
    'notes': _t(nota),
    'shifts': [for (final t in turnos) t.json],
  };
}

/// De dónde sale un pago del evento: una cuenta o caja, o una tarjeta.
class PagoPorGuardar {
  const PagoPorGuardar({required this.cuentaId, required this.tarjetaId, required this.forma, required this.dia});

  final String? cuentaId;
  final String? tarjetaId;

  /// Nula con tarjeta.
  final String? forma;
  final DiaDeNegocio dia;

  Map<String, dynamic> get json => {
    if (tarjetaId case final t?) 'cardId': t else ...{'accountId': cuentaId, 'form': forma},
    'occurredOn': dia.enTexto,
  };
}

class CostoPorGuardar {
  const CostoPorGuardar({required this.concepto, required this.detalle, required this.dia, required this.importeMenores});

  final String concepto;
  final String? detalle;
  final DiaDeNegocio dia;
  final int importeMenores;

  Map<String, dynamic> get json => {
    'concept': concepto.trim(),
    'detail': (detalle?.trim().isEmpty ?? true) ? null : detalle!.trim(),
    'occurredOn': dia.enTexto,
    'amountMinor': importeMenores,
  };
}

// ---------------------------------------------------------------------------
// Lo que se puede elegir
// ---------------------------------------------------------------------------

typedef PuestoParaEvento = ({String id, String nombre, String area});

typedef EmpleadoParaEvento = ({String id, int numero, String nombre, String? puesto, String? servicio});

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
  const OpcionesDeEvento({
    required this.clientes,
    required this.cuentas,
    required this.regimenes,
    this.puestos = const [],
    this.empleados = const [],
    this.tarjetas = const [],
  });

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
    puestos: _lista(j['positions'], (p) => (id: p['id'] as String, nombre: p['name'] as String, area: p['area'] as String? ?? '')),
    empleados: _lista(
      j['employees'],
      (e) => (
        id: e['id'] as String,
        numero: e['number'] as int,
        nombre: e['name'] as String,
        puesto: e['position'] as String?,
        servicio: e['service'] as String?,
      ),
    ),
    tarjetas: _lista(j['cards'], TarjetaParaPagar.deJson),
  );

  final List<ClienteParaEvento> clientes;

  /// Activas, en pesos y con su saldo inicial.
  final List<CuentaFinanciera> cuentas;
  final List<RegimenFiscal> regimenes;

  /// Los puestos activos de Organización (12B).
  final List<PuestoParaEvento> puestos;

  /// Los que trabajan hoy en la empresa (12B).
  final List<EmpleadoParaEvento> empleados;

  /// Las tarjetas en pesos a las que se puede cargar (12B).
  final List<TarjetaParaPagar> tarjetas;
}

/// El campo que el servidor nombra cuando rechaza el folio fiscal.
const campoDelFolioFiscal = 'uuid';

/// 12C · por qué hay que atender un evento.
enum ClaseDeEventoPorAtender {
  sinPersonal('sin_personal', 'Sin personal'),
  personalPorPagar('personal_por_pagar', 'Personal por pagar'),
  faltaCobrar('falta_cobrar', 'Falta cobrar');

  const ClaseDeEventoPorAtender(this.clave, this.nombre);

  final String clave;
  final String nombre;

  static ClaseDeEventoPorAtender? deClave(Object? clave) =>
      values.where((c) => c.clave == clave).firstOrNull;
}

/// 12C · un evento que hay que atender: lo que suena en la campana.
class EventoPorAtender {
  const EventoPorAtender({
    required this.clase,
    required this.eventoId,
    required this.folio,
    required this.nombre,
    required this.inicia,
    required this.lugar,
    required this.importeMenores,
    required this.turnos,
    required this.dias,
  });

  static EventoPorAtender? deJson(Map<String, dynamic> j) => switch (ClaseDeEventoPorAtender.deClave(j['kind'])) {
    final clase? => EventoPorAtender(
      clase: clase,
      eventoId: j['eventId'] as String,
      folio: j['code'] as String,
      nombre: j['name'] as String,
      inicia: _hora(j['startsAt']),
      lugar: j['place'] as String? ?? '',
      importeMenores: j['amountMinor'] as int? ?? 0,
      turnos: j['count'] as int? ?? 0,
      dias: j['days'] as int? ?? 0,
    ),
    null => null,
  };

  final ClaseDeEventoPorAtender clase;
  final String eventoId;
  final String folio;
  final String nombre;
  final DateTime inicia;
  final String lugar;
  final int importeMenores;

  /// Los turnos por pagar aparte.
  final int turnos;

  /// Los que faltan para que empiece, o los que lleva terminado o vencido.
  final int dias;
}

class EventosPorAtender {
  const EventosPorAtender(this.renglones);

  factory EventosPorAtender.deJson(Map<String, dynamic> j) => EventosPorAtender([
    for (final x in _lista(j['rows'], (r) => r))
      if (EventoPorAtender.deJson(x) case final r?) r,
  ]);

  final List<EventoPorAtender> renglones;
}

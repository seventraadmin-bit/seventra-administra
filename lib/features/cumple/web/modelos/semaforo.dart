/// **SEVENTRA CUMPLE · 5C (0118)**: el semáforo de cada servicio, los pagos detenidos y lo
/// que el cliente marcó como pagado.
///
/// Los nombres de los campos son los del servidor (`CumpleSupplierStatusView`,
/// `CumplePaymentDay`, `CumplePaymentRow`, `CumpleClientStatusView`). El texto de cada motivo
/// ya viene escrito del servidor: la web no lo arma.
library;

import 'package:flutter/foundation.dart';

import '../../../../core/fechas/dia_de_negocio.dart';

DiaDeNegocio? _dia(Object? valor) => DiaDeNegocio.deTexto(valor is String ? valor : null);

DateTime? _instante(Object? valor) => valor is String ? DateTime.tryParse(valor) : null;

String _texto(Object? valor) => valor is String ? valor : '';

int _numero(Object? valor) => valor is int ? valor : 0;

/// Un importe del servidor (pesos con centavos, `numeric(18,2)`) en centavos, sin coma flotante
/// de por medio al guardarlo. Nulo si no vino (sin el permiso «Ver importes y facturas»).
int? _centavos(Object? valor) => valor is num ? (valor * 100).round() : null;

List<T> _lista<T>(Object? valor, T Function(Map<String, dynamic>) leer) => [
  if (valor case final List l)
    for (final x in l)
      if (x is Map<String, dynamic>) leer(x),
];

/// Verde: puedes pagar. Amarillo: todavía en plazo. Rojo: no pagar.
enum ColorDelSemaforo {
  verde('verde', 'Sí'),
  amarillo('amarillo', 'En plazo'),
  rojo('rojo', 'No pagar');

  const ColorDelSemaforo(this.clave, this.nombre);

  final String clave;

  /// Lo que dice la insignia de «¿Puedo pagar?».
  final String nombre;

  static ColorDelSemaforo deClave(String clave) =>
      values.firstWhere((c) => c.clave == clave, orElse: () => ColorDelSemaforo.amarillo);
}

/// Una causa del color, con su texto ya escrito («Pago de cuotas del IMSS de noviembre 2026:
/// falta · tiene hasta el 5/ene/2027»).
@immutable
class MotivoDelSemaforo {
  const MotivoDelSemaforo({required this.codigo, required this.color, required this.texto});

  factory MotivoDelSemaforo.deJson(Map<String, dynamic> j) => MotivoDelSemaforo(
    codigo: _texto(j['code']),
    color: ColorDelSemaforo.deClave(_texto(j['color'])),
    texto: _texto(j['text']),
  );

  final String codigo;
  final ColorDelSemaforo color;
  final String texto;
}

/// Lo que el cliente ya marcó como pagado de un día. CU-6: el día en que salió el dinero y,
/// con «Ver importes y facturas», cuánto se pagó.
@immutable
class PagoMarcado {
  const PagoMarcado({
    required this.diaDePago,
    required this.registrado,
    required this.conFaltantes,
    this.motivo,
    this.salioEl,
    this.importe,
  });

  factory PagoMarcado.deJson(Map<String, dynamic> j) => PagoMarcado(
    diaDePago: _dia(j['payDate']),
    registrado: _instante(j['registeredAt']),
    conFaltantes: j['withMissing'] == true,
    motivo: j['reason'] is String ? j['reason'] as String : null,
    salioEl: _dia(j['paidOn']),
    importe: _centavos(j['amount']),
  );

  final DiaDeNegocio? diaDePago;
  final DateTime? registrado;
  final bool conFaltantes;
  final String? motivo;

  /// El día en que salió el dinero (lo marcado antes de CU-6 no lo dice).
  final DiaDeNegocio? salioEl;

  /// En centavos.
  final int? importe;
}

/// **CU-6**: una factura del servicio con lo que ya se le pagó (`CumpleInvoiceView`).
@immutable
class FacturaDelServicio {
  const FacturaDelServicio({
    required this.id,
    required this.folioFiscal,
    required this.periodo,
    required this.moneda,
    required this.total,
    required this.pagado,
    required this.porPagar,
    required this.verificada,
    this.serie,
    this.folio,
    this.emitida,
    this.metodoDePago,
  });

  factory FacturaDelServicio.deJson(Map<String, dynamic> j) => FacturaDelServicio(
    id: _texto(j['id']),
    folioFiscal: _texto(j['uuid']),
    serie: j['series'] is String ? j['series'] as String : null,
    folio: j['folio'] is String ? j['folio'] as String : null,
    periodo: _dia(j['period']),
    emitida: _dia(j['issuedOn']),
    metodoDePago: j['paymentMethod'] is String ? j['paymentMethod'] as String : null,
    moneda: j['currency'] is String ? j['currency'] as String : 'MXN',
    total: _centavos(j['total']) ?? 0,
    pagado: _centavos(j['paid']) ?? 0,
    porPagar: _centavos(j['balance']) ?? 0,
    verificada: j['verification'] == 'verificado',
  );

  final String id;
  final String folioFiscal;
  final String? serie;
  final String? folio;
  final DiaDeNegocio? periodo;
  final DiaDeNegocio? emitida;
  final String? metodoDePago;
  final String moneda;

  /// En centavos.
  final int total;
  final int pagado;
  final int porPagar;

  /// El SAT ya la confirmó vigente; si no, sigue en revisión.
  final bool verificada;

  /// Cómo se nombra en una lista: su serie y folio, o el inicio de su folio fiscal.
  String get nombre => folio != null
      ? '${serie ?? ''}$folio'
      : folioFiscal.length >= 8
      ? folioFiscal.substring(0, 8)
      : folioFiscal;

  bool get enParcialidades => metodoDePago == 'PPD';
}

/// Un proveedor (un servicio) en el Inicio del cliente.
@immutable
class EstadoDeProveedor {
  const EstadoDeProveedor({
    required this.ligaId,
    required this.proveedor,
    required this.servicio,
    required this.color,
    required this.motivos,
    required this.documentosPedidos,
    required this.documentosListos,
    this.siguientePago,
    this.pagoDetenido,
    this.pagado,
    this.porPagar,
    this.facturasAbiertas,
  });

  factory EstadoDeProveedor.deJson(Map<String, dynamic> j) => EstadoDeProveedor(
    ligaId: _texto(j['linkId']),
    proveedor: _texto(j['supplierName']),
    servicio: _texto(j['serviceDescription']),
    color: ColorDelSemaforo.deClave(_texto(j['color'])),
    motivos: _lista(j['reasons'], MotivoDelSemaforo.deJson),
    documentosPedidos: _numero(j['docsRequired']),
    documentosListos: _numero(j['docsReady']),
    siguientePago: _dia(j['nextPayment']),
    pagoDetenido: _dia(j['heldPayDate']),
    pagado: j['paid'] is Map<String, dynamic> ? PagoMarcado.deJson(j['paid'] as Map<String, dynamic>) : null,
    porPagar: _centavos(j['balance']),
    facturasAbiertas: j['openInvoices'] is int ? j['openInvoices'] as int : null,
  );

  final String ligaId;
  final String proveedor;
  final String servicio;
  final ColorDelSemaforo color;
  final List<MotivoDelSemaforo> motivos;
  final int documentosPedidos;
  final int documentosListos;
  final DiaDeNegocio? siguientePago;
  final DiaDeNegocio? pagoDetenido;
  final PagoMarcado? pagado;

  /// CU-6: lo que se le debe de sus facturas, en centavos. Nulo sin «Ver importes y facturas».
  final int? porPagar;
  final int? facturasAbiertas;

  /// «Completo», o el primer motivo y cuántos más.
  String get quePasa => switch (motivos.length) {
    0 => 'Completo',
    1 => motivos.first.texto,
    final n => '${motivos.first.texto} · y ${n - 1} más',
  };
}

/// El Inicio del cliente: su siguiente día de pago y cada proveedor.
@immutable
class SemaforoDelCliente {
  const SemaforoDelCliente({required this.proveedores, this.siguientePago});

  factory SemaforoDelCliente.deJson(Map<String, dynamic> j) => SemaforoDelCliente(
    siguientePago: _dia(j['nextPayment']),
    proveedores: _lista(j['items'], EstadoDeProveedor.deJson),
  );

  final DiaDeNegocio? siguientePago;
  final List<EstadoDeProveedor> proveedores;

  int cuantos(ColorDelSemaforo c) => proveedores.where((p) => p.color == c).length;

  int get documentosPedidos => proveedores.fold(0, (s, p) => s + p.documentosPedidos);

  int get documentosListos => proveedores.fold(0, (s, p) => s + p.documentosListos);

  /// CU-6: si se ven los importes (con «Ver importes y facturas»).
  bool get conImportes => proveedores.any((p) => p.porPagar != null);

  /// Lo que se debe a todos, en centavos.
  int get porPagar => proveedores.fold(0, (s, p) => s + (p.porPagar ?? 0));
}

/// Pagar · esperar · no pagar, como lo dice el servidor.
enum DecisionDePago {
  pagar('pagar'),
  esperar('esperar'),
  noPagar('no_pagar');

  const DecisionDePago(this.clave);

  final String clave;

  static DecisionDePago deClave(String clave) =>
      values.firstWhere((d) => d.clave == clave, orElse: () => DecisionDePago.esperar);
}

/// Un renglón de la lista de pagos de un día.
@immutable
class RenglonDePago {
  const RenglonDePago({
    required this.ligaId,
    required this.proveedor,
    required this.servicio,
    required this.color,
    required this.decision,
    required this.motivos,
    required this.detenido,
    this.pagado,
    this.facturas,
    this.porPagar,
  });

  factory RenglonDePago.deJson(Map<String, dynamic> j) => RenglonDePago(
    ligaId: _texto(j['linkId']),
    proveedor: _texto(j['supplierName']),
    servicio: _texto(j['serviceDescription']),
    color: ColorDelSemaforo.deClave(_texto(j['color'])),
    decision: DecisionDePago.deClave(_texto(j['decision'])),
    motivos: _lista(j['reasons'], MotivoDelSemaforo.deJson),
    detenido: j['held'] == true,
    pagado: j['paid'] is Map<String, dynamic> ? PagoMarcado.deJson(j['paid'] as Map<String, dynamic>) : null,
    facturas: j['invoices'] is List ? _lista(j['invoices'], FacturaDelServicio.deJson) : null,
    porPagar: _centavos(j['balance']),
  );

  final String ligaId;
  final String proveedor;
  final String servicio;
  final ColorDelSemaforo color;
  final DecisionDePago decision;
  final List<MotivoDelSemaforo> motivos;
  final bool detenido;
  final PagoMarcado? pagado;

  /// CU-6: sus facturas abiertas (y las pagadas ese día). Nulo sin «Ver importes y facturas».
  final List<FacturaDelServicio>? facturas;

  /// Lo que se le debe, en centavos.
  final int? porPagar;

  String get documentos => motivos.isEmpty ? 'Completos' : motivos.map((m) => m.texto).join(' · ');
}

/// La lista de pagos de un día.
@immutable
class PagosDelDia {
  const PagosDelDia({required this.renglones, this.dia});

  factory PagosDelDia.deJson(Map<String, dynamic> j) =>
      PagosDelDia(dia: _dia(j['date']), renglones: _lista(j['items'], RenglonDePago.deJson));

  final DiaDeNegocio? dia;
  final List<RenglonDePago> renglones;

  int get sePuedenPagar => renglones.where((r) => r.color == ColorDelSemaforo.verde).length;

  int get detenidos => renglones.where((r) => r.detenido || r.color == ColorDelSemaforo.rojo).length;

  int get marcados => renglones.where((r) => r.pagado != null).length;

  /// CU-6: si se ven los importes (con «Ver importes y facturas»).
  bool get conImportes => renglones.any((r) => r.facturas != null);

  /// Lo que se debe a los de ese día que se pueden pagar, en centavos.
  int get porPagarLoQueSePuede => renglones
      .where((r) => r.color == ColorDelSemaforo.verde && r.pagado == null)
      .fold(0, (s, r) => s + (r.porPagar ?? 0));
}

/// Lo que respondió «Marcar pagados».
typedef MarcadoDePagos = ({int marcados, int yaEstaban});

/// Del lado del proveedor: el color con cada cliente y si le detuvieron un pago.
@immutable
class EstadoConMiCliente {
  const EstadoConMiCliente({
    required this.ligaId,
    required this.cliente,
    required this.color,
    required this.motivos,
    this.siguientePago,
    this.pagoDetenido,
    this.facturas = const [],
    this.ultimoPago,
  });

  factory EstadoConMiCliente.deJson(Map<String, dynamic> j) => EstadoConMiCliente(
    ligaId: _texto(j['linkId']),
    cliente: _texto(j['clientName']),
    color: ColorDelSemaforo.deClave(_texto(j['color'])),
    motivos: _lista(j['reasons'], MotivoDelSemaforo.deJson),
    siguientePago: _dia(j['nextPayment']),
    pagoDetenido: _dia(j['heldPayDate']),
    facturas: _lista(j['invoices'], FacturaDelServicio.deJson),
    ultimoPago: j['lastPaid'] is Map<String, dynamic> ? PagoMarcado.deJson(j['lastPaid'] as Map<String, dynamic>) : null,
  );

  final String ligaId;
  final String cliente;
  final ColorDelSemaforo color;
  final List<MotivoDelSemaforo> motivos;
  final DiaDeNegocio? siguientePago;
  final DiaDeNegocio? pagoDetenido;

  /// CU-6: sus facturas de los últimos meses, con lo que le pagaron a cada una.
  final List<FacturaDelServicio> facturas;

  /// El último pago que el cliente marcó.
  final PagoMarcado? ultimoPago;

  /// Lo que le deben de sus facturas, en centavos.
  int get porCobrar => facturas.fold(0, (s, f) => s + f.porPagar);
}

/// **CU-6B · Evidencia**: un pago que el cliente marcó (`CumpleEvidenceRow`).
@immutable
class PagoConEvidencia {
  const PagoConEvidencia({
    required this.id,
    required this.ligaId,
    required this.diaDePago,
    required this.proveedor,
    required this.servicio,
    required this.color,
    required this.conFaltantes,
    required this.marcoElPago,
    required this.facturas,
    this.rfc,
    this.salioEl,
    this.motivo,
    this.marcadoEl,
    this.importe,
  });

  factory PagoConEvidencia.deJson(Map<String, dynamic> j) => PagoConEvidencia(
    id: _texto(j['paymentId']),
    ligaId: _texto(j['linkId']),
    diaDePago: _dia(j['payDate']),
    salioEl: _dia(j['paidOn']),
    proveedor: _texto(j['supplierName']),
    rfc: j['supplierRfc'] is String ? j['supplierRfc'] as String : null,
    servicio: _texto(j['serviceDescription']),
    color: ColorDelSemaforo.deClave(_texto(j['color'])),
    conFaltantes: j['withMissing'] == true,
    motivo: j['reason'] is String ? j['reason'] as String : null,
    marcoElPago: _texto(j['registeredBy']),
    marcadoEl: _instante(j['registeredAt']),
    importe: _centavos(j['amount']),
    facturas: _numero(j['invoices']),
  );

  final String id;
  final String ligaId;
  final DiaDeNegocio? diaDePago;
  final DiaDeNegocio? salioEl;
  final String proveedor;
  final String? rfc;
  final String servicio;

  /// De qué color estaba al marcarlo (no el de hoy).
  final ColorDelSemaforo color;
  final bool conFaltantes;
  final String? motivo;
  final String marcoElPago;
  final DateTime? marcadoEl;

  /// En centavos; nulo sin «Ver importes y facturas».
  final int? importe;

  /// Cuántas facturas paga.
  final int facturas;
}

/// Los pagos marcados de un mes, del más nuevo al más viejo.
@immutable
class EvidenciaDelMes {
  const EvidenciaDelMes({required this.mes, required this.pagos});

  factory EvidenciaDelMes.deJson(Map<String, dynamic> j) =>
      EvidenciaDelMes(mes: _texto(j['period']), pagos: _lista(j['items'], PagoConEvidencia.deJson));

  /// «2026-12».
  final String mes;
  final List<PagoConEvidencia> pagos;

  bool get conImportes => pagos.any((p) => p.importe != null);

  int get pagado => pagos.fold(0, (s, p) => s + (p.importe ?? 0));

  int get conFaltantes => pagos.where((p) => p.conFaltantes).length;
}

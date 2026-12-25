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

/// Lo que el cliente ya marcó como pagado de un día.
@immutable
class PagoMarcado {
  const PagoMarcado({required this.diaDePago, required this.registrado, required this.conFaltantes, this.motivo});

  factory PagoMarcado.deJson(Map<String, dynamic> j) => PagoMarcado(
    diaDePago: _dia(j['payDate']),
    registrado: _instante(j['registeredAt']),
    conFaltantes: j['withMissing'] == true,
    motivo: j['reason'] is String ? j['reason'] as String : null,
  );

  final DiaDeNegocio? diaDePago;
  final DateTime? registrado;
  final bool conFaltantes;
  final String? motivo;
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
  );

  final String ligaId;
  final String proveedor;
  final String servicio;
  final ColorDelSemaforo color;
  final DecisionDePago decision;
  final List<MotivoDelSemaforo> motivos;
  final bool detenido;
  final PagoMarcado? pagado;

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
  });

  factory EstadoConMiCliente.deJson(Map<String, dynamic> j) => EstadoConMiCliente(
    ligaId: _texto(j['linkId']),
    cliente: _texto(j['clientName']),
    color: ColorDelSemaforo.deClave(_texto(j['color'])),
    motivos: _lista(j['reasons'], MotivoDelSemaforo.deJson),
    siguientePago: _dia(j['nextPayment']),
    pagoDetenido: _dia(j['heldPayDate']),
  );

  final String ligaId;
  final String cliente;
  final ColorDelSemaforo color;
  final List<MotivoDelSemaforo> motivos;
  final DiaDeNegocio? siguientePago;
  final DiaDeNegocio? pagoDetenido;
}

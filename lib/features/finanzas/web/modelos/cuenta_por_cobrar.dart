/// **Las cuentas por cobrar** (Cobranza F4): quién debe, cuánto y desde cuándo.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../comercial/web/modelos/cobro.dart';
import 'pago.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

/// Lo calcula el servidor contra el día del negocio.
enum EstadoDeCuenta {
  pagada('pagada', 'Pagada'),
  vencida('vencida', 'Vencida'),
  porVencer('por_vencer', 'Por vencer'),
  alCorriente('al_corriente', 'Al corriente'),
  cancelada('cancelada', 'Cancelada');

  const EstadoDeCuenta(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDeCuenta deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

/// Por qué ya no se cobra. **No tiene regreso.**
class CancelacionDeCuenta {
  const CancelacionDeCuenta({
    required this.cuando,
    required this.motivo,
    required this.vaOtraFactura,
  });

  static CancelacionDeCuenta? deJson(Object? json) => json is Map<String, dynamic>
      ? CancelacionDeCuenta(
          cuando: DateTime.parse(json['cancelledAt'] as String),
          motivo: json['reason'] as String,
          vaOtraFactura: json['invoiceAgain'] as bool,
        )
      : null;

  final DateTime cuando;
  final String motivo;

  /// La agenda vuelve a proponer sus días.
  final bool vaOtraFactura;
}

class CuentaPorCobrar {
  const CuentaPorCobrar({
    required this.id,
    required this.version,
    required this.estado,
    required this.conPagoParcial,
    required this.folio,
    required this.documentoId,
    required this.folioDelDocumento,
    required this.documento,
    required this.emitida,
    required this.clienteId,
    required this.cliente,
    required this.servicios,
    required this.inicio,
    required this.fin,
    required this.moneda,
    required this.originalMenores,
    required this.pagadoMenores,
    required this.saldoMenores,
    required this.vence,
    required this.faltan,
    required this.observaciones,
    required this.prometida,
    required this.loQueDijo,
    required this.cancelacion,
  });

  factory CuentaPorCobrar.deJson(Map<String, dynamic> json) => CuentaPorCobrar(
    id: json['id'] as String,
    version: json['version'] as int,
    estado: EstadoDeCuenta.deCodigo(json['state'] as String),
    conPagoParcial: json['partiallyPaid'] as bool,
    folio: json['folio'] as String,
    documentoId: json['documentId'] as String,
    folioDelDocumento: json['documentCode'] as String,
    documento: DocumentoDeCobro.deCodigo(json['documentType'] as String),
    emitida: _dia(json['issuedOn']),
    clienteId: json['clientId'] as String,
    cliente: json['clientName'] as String,
    servicios: [for (final s in json['services'] as List) s as String],
    inicio: _dia(json['periodStartsOn']),
    fin: _dia(json['periodEndsOn']),
    moneda: json['currency'] as String,
    originalMenores: json['originalMinor'] as int,
    pagadoMenores: json['paidMinor'] as int,
    saldoMenores: json['balanceMinor'] as int,
    vence: _dia(json['dueOn']),
    faltan: json['daysToDue'] as int?,
    observaciones: json['notes'] as String?,
    prometida: DiaDeNegocio.deTexto(json['promisedOn'] as String?),
    loQueDijo: json['promiseReason'] as String?,
    cancelacion: CancelacionDeCuenta.deJson(json['cancellation']),
  );

  final String id;

  /// Con la que se hace cada acto: si alguien más la movió, se rechaza.
  final int version;

  final EstadoDeCuenta estado;
  final bool conPagoParcial;

  /// El de la factura o del recibo.
  final String folio;

  final String documentoId;
  final String folioDelDocumento;
  final DocumentoDeCobro documento;
  final DiaDeNegocio emitida;
  final String clienteId;
  final String cliente;
  final List<String> servicios;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final String moneda;
  final int originalMenores;
  final int pagadoMenores;
  final int saldoMenores;
  final DiaDeNegocio vence;

  /// Días para que venza: cero es hoy y negativo, atrasada. **Nulo si ya no se cobra.**
  final int? faltan;

  final String? observaciones;

  /// Cuándo dijo el cliente que paga. **No mueve el vencimiento ni el atraso.**
  final DiaDeNegocio? prometida;
  final String? loQueDijo;

  final CancelacionDeCuenta? cancelacion;

  bool get seCobra => faltan != null;

  bool get cancelada => cancelacion != null;

  bool get esFactura => documento == DocumentoDeCobro.factura;

  String get nombreDelEstado => '${estado.nombre}${conPagoParcial ? ' · pago parcial' : ''}';

  String get nombresDeServicios => servicios.join(' · ');

  /// «Hace 12 días», «Vence hoy» o «Faltan 4 días». Nulo si ya no se cobra.
  String? get cuantoFalta => switch (faltan) {
    null => null,
    0 => 'Vence hoy',
    -1 => 'Hace 1 día',
    1 => 'Falta 1 día',
    final n when n < 0 => 'Hace ${-n} días',
    final n => 'Faltan $n días',
  };
}

class DetalleDeCuenta {
  const DetalleDeCuenta({
    required this.cuenta,
    required this.delCliente,
    required this.vencidasDelCliente,
    required this.pagos,
    required this.sinAplicarDelCliente,
  });

  factory DetalleDeCuenta.deJson(Map<String, dynamic> json) => DetalleDeCuenta(
    cuenta: CuentaPorCobrar.deJson(json['receivable'] as Map<String, dynamic>),
    delCliente: json['clientOpen'] as int,
    vencidasDelCliente: json['clientOverdue'] as int,
    pagos: [
      for (final p in json['payments'] as List)
        PagoDeLaCuenta.deJson(p as Map<String, dynamic>),
    ],
    sinAplicarDelCliente: [
      for (final d in json['clientUnapplied'] as List)
        DineroSinAplicar.deJson(d as Map<String, dynamic>),
    ],
  );

  final CuentaPorCobrar cuenta;

  /// Cuántas le faltan por pagar a ese cliente, contando ésta.
  final int delCliente;
  final int vencidasDelCliente;

  /// Los que la cubren hoy, el último primero.
  final List<PagoDeLaCuenta> pagos;

  /// Dinero de ese cliente, en esta moneda, que ya entró y podría cubrirla. **Se ofrece.**
  final List<DineroSinAplicar> sinAplicarDelCliente;
}

class PaginaDeCuentas {
  const PaginaDeCuentas({required this.cuentas, required this.siguiente});

  factory PaginaDeCuentas.deJson(Map<String, dynamic> json) => PaginaDeCuentas(
    cuentas: [
      for (final c in json['items'] as List) CuentaPorCobrar.deJson(c as Map<String, dynamic>),
    ],
    siguiente: json['nextCursor'] as String?,
  );

  final List<CuentaPorCobrar> cuentas;
  final String? siguiente;
}

typedef MontoDeCartera = ({int cuantas, int menores});

MontoDeCartera montoDeJson(Object? json) {
  final m = json as Map<String, dynamic>;

  return (cuantas: m['count'] as int, menores: m['amountMinor'] as int);
}

/// Lo que falta por cobrar **en una moneda**, partido por cuándo vence y por cuánto lleva
/// vencido. Dos monedas no se suman.
class Cartera {
  const Cartera({
    required this.moneda,
    required this.total,
    required this.vencido,
    required this.enSieteDias,
    required this.despues,
    required this.porAntiguedad,
  });

  factory Cartera.deJson(Map<String, dynamic> json) {
    MontoDeCartera monto(String cual) => montoDeJson(json[cual]);

    return Cartera(
      moneda: json['currency'] as String,
      total: monto('total'),
      vencido: monto('overdue'),
      enSieteDias: monto('dueSoon'),
      despues: monto('later'),
      porAntiguedad: [
        ('Al corriente', monto('current')),
        ('1 a 30 días', monto('days1To30')),
        ('31 a 60', monto('days31To60')),
        ('61 a 90', monto('days61To90')),
        ('Más de 90', monto('over90')),
      ],
    );
  }

  final String moneda;
  final MontoDeCartera total;
  final MontoDeCartera vencido;
  final MontoDeCartera enSieteDias;
  final MontoDeCartera despues;
  final List<(String, MontoDeCartera)> porAntiguedad;
}

/// Las cuatro listas. No se ven revueltas.
enum ListaDeCuentas {
  porCobrar('por_cobrar', 'Por cobrar'),
  vencidas('vencidas', 'Vencidas'),
  pagadas('pagadas', 'Pagadas'),
  canceladas('canceladas', 'Canceladas');

  const ListaDeCuentas(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

/// **Qué se está viendo.** Viaja en la dirección, como en la agenda.
class VistaDeCuentas {
  const VistaDeCuentas({this.lista = ListaDeCuentas.porCobrar, this.clienteId, this.texto});

  /// **Lo que no se entienda se ignora.**
  factory VistaDeCuentas.deDireccion(Map<String, String> p) => VistaDeCuentas(
    lista:
        ListaDeCuentas.values.where((l) => l.codigo == p['ver']).firstOrNull ??
        ListaDeCuentas.porCobrar,
    clienteId: p['cliente'],
    texto: p['buscar'],
  );

  final ListaDeCuentas lista;
  final String? clienteId;
  final String? texto;

  bool get conFiltros => clienteId != null || texto != null;

  VistaDeCuentas con({
    ListaDeCuentas? lista,
    String? Function()? clienteId,
    String? Function()? texto,
  }) => VistaDeCuentas(
    lista: lista ?? this.lista,
    clienteId: clienteId == null ? this.clienteId : clienteId(),
    texto: texto == null ? this.texto : texto(),
  );

  Map<String, String> get enDireccion => {
    'ver': lista.codigo,
    if (clienteId case final c?) 'cliente': c,
    if (texto case final t?) 'buscar': t,
  };

  @override
  bool operator ==(Object other) =>
      other is VistaDeCuentas &&
      other.lista == lista &&
      other.clienteId == clienteId &&
      other.texto == texto;

  @override
  int get hashCode => Object.hash(lista, clienteId, texto);
}

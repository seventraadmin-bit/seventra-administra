/// **Los pagos de los clientes** (Cobranza F5): qué dinero entró y qué cuentas cubrió.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../comercial/web/modelos/cobro.dart';
import 'cuenta_por_cobrar.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

enum FormaDePago {
  transferencia('transferencia', 'Transferencia'),
  efectivo('efectivo', 'Efectivo'),
  cheque('cheque', 'Cheque'),
  tarjeta('tarjeta', 'Tarjeta'),
  otro('otro', 'Otra forma');

  const FormaDePago(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static FormaDePago deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo, orElse: () => otro);
}

/// Lo calcula el servidor; sólo se guarda que se canceló.
enum EstadoDePago {
  aplicado('aplicado', 'Aplicado'),
  faltaAplicar('falta_aplicar', 'Falta aplicar'),
  cancelado('cancelado', 'Cancelado');

  const EstadoDePago(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDePago deCodigo(String codigo) => values.firstWhere((v) => v.codigo == codigo);
}

class CancelacionDePago {
  const CancelacionDePago({required this.cuando, required this.motivo});

  static CancelacionDePago? deJson(Object? json) => json is Map<String, dynamic>
      ? CancelacionDePago(
          cuando: DateTime.parse(json['cancelledAt'] as String),
          motivo: json['reason'] as String,
        )
      : null;

  final DateTime cuando;
  final String motivo;
}

/// En qué va el complemento de un pago (Cobranza F6).
class ComplementoDelPago {
  const ComplementoDelPago({required this.menores, required this.vigente});

  factory ComplementoDelPago.deJson(Map<String, dynamic> json) => ComplementoDelPago(
    menores: json['amountMinor'] as int,
    vigente: switch (json['current']) {
      final Map<String, dynamic> k => (
        id: k['id'] as String,
        nombre: k['name'] as String,
        timbrado: _dia(k['stampedOn']),
        menores: k['amountMinor'] as int,
      ),
      _ => null,
    },
  );

  /// Lo que aplica a facturas PPD. Cero es que no lleva.
  final int menores;

  /// Nulo si no lleva o si todavía falta.
  final ({String id, String nombre, DiaDeNegocio timbrado, int menores})? vigente;

  bool get falta => vigente == null && menores > 0;
}

/// **A dónde entró el dinero de un pago**: un banco de la empresa o una caja de efectivo.
class LugarDelPago {
  const LugarDelPago({
    required this.id,
    required this.etiqueta,
    required this.moneda,
    required this.esCaja,
  });

  factory LugarDelPago.banco(Map<String, dynamic> json) {
    final banco = CuentaParaCobrar.deJson(json);

    return LugarDelPago(
      id: banco.id,
      etiqueta: banco.etiqueta,
      moneda: banco.moneda,
      esCaja: false,
    );
  }

  factory LugarDelPago.caja(Map<String, dynamic> json) => LugarDelPago(
    id: json['id'] as String,
    etiqueta: json['name'] as String,
    moneda: json['currency'] as String,
    esCaja: true,
  );

  final String id;
  final String etiqueta;
  final String moneda;
  final bool esCaja;
}

class Pago {
  const Pago({
    required this.id,
    required this.version,
    required this.estado,
    required this.folio,
    required this.clienteId,
    required this.cliente,
    required this.moneda,
    required this.importeMenores,
    required this.aplicadoMenores,
    required this.sinAplicarMenores,
    required this.recibido,
    required this.forma,
    required this.entroA,
    required this.referencia,
    required this.observaciones,
    required this.folioDelIngreso,
    required this.foliosDeCuentas,
    required this.complemento,
    required this.cancelacion,
  });

  factory Pago.deJson(Map<String, dynamic> json) => Pago(
    id: json['id'] as String,
    version: json['version'] as int,
    estado: EstadoDePago.deCodigo(json['state'] as String),
    folio: json['code'] as String,
    clienteId: json['clientId'] as String,
    cliente: json['clientName'] as String,
    moneda: json['currency'] as String,
    importeMenores: json['amountMinor'] as int,
    aplicadoMenores: json['appliedMinor'] as int,
    sinAplicarMenores: json['unappliedMinor'] as int,
    recibido: _dia(json['receivedOn']),
    forma: FormaDePago.deCodigo(json['form'] as String),
    entroA: switch ((json['bankAccount'], json['cashAccount'])) {
      (final Map<String, dynamic> banco, _) => LugarDelPago.banco(banco),
      (_, final Map<String, dynamic> caja) => LugarDelPago.caja(caja),
      _ => null,
    },
    referencia: json['reference'] as String?,
    observaciones: json['notes'] as String?,
    folioDelIngreso: json['inflowCode'] as String,
    foliosDeCuentas: [for (final f in json['folios'] as List) f as String],
    complemento: ComplementoDelPago.deJson(json['complement'] as Map<String, dynamic>),
    cancelacion: CancelacionDePago.deJson(json['cancellation']),
  );

  final String id;

  /// Con la que se hace cada acto: si alguien más lo movió, se rechaza.
  final int version;

  final EstadoDePago estado;
  final String folio;
  final String clienteId;
  final String cliente;
  final String moneda;
  final int importeMenores;
  final int aplicadoMenores;

  /// Cero si se canceló: ya no hay dinero que aplicar.
  final int sinAplicarMenores;

  final DiaDeNegocio recibido;
  final FormaDePago forma;

  /// Nulo sólo en uno de antes de que fuera obligatorio.
  final LugarDelPago? entroA;

  final String? referencia;
  final String? observaciones;

  /// El del ingreso que nació con él.
  final String folioDelIngreso;

  /// Los de las cuentas que cubre hoy.
  final List<String> foliosDeCuentas;

  final ComplementoDelPago complemento;
  final CancelacionDePago? cancelacion;

  bool get cancelado => cancelacion != null;

  /// Con su complemento vigente no cambian su importe, su fecha, su forma ni su reparto.
  bool get bloqueado => complemento.vigente != null;

  DineroSinAplicar get loQueSobra => DineroSinAplicar(
    pagoId: id,
    version: version,
    folio: folio,
    recibido: recibido,
    moneda: moneda,
    menores: sinAplicarMenores,
  );
}

/// Cuánto de un pago cubre a una cuenta.
class AplicacionDePago {
  const AplicacionDePago({required this.id, required this.menores, required this.cuenta});

  factory AplicacionDePago.deJson(Map<String, dynamic> json) => AplicacionDePago(
    id: json['id'] as String,
    menores: json['amountMinor'] as int,
    cuenta: CuentaPorCobrar.deJson(json['receivable'] as Map<String, dynamic>),
  );

  final String id;
  final int menores;

  /// Como está hoy, **ya con este pago**.
  final CuentaPorCobrar cuenta;
}

class ComprobanteDePago {
  const ComprobanteDePago({
    required this.id,
    required this.vigente,
    required this.nombre,
    required this.tipo,
  });

  factory ComprobanteDePago.deJson(Map<String, dynamic> json) => ComprobanteDePago(
    id: json['id'] as String,
    vigente: json['isCurrent'] as bool,
    nombre: json['fileName'] as String,
    tipo: json['contentType'] as String?,
  );

  final String id;

  /// Falso si otro lo reemplazó. **Se conserva** y se puede abrir.
  final bool vigente;

  final String nombre;
  final String? tipo;
}

class DetalleDePago {
  const DetalleDePago({
    required this.pago,
    required this.aplicaciones,
    required this.comprobantes,
  });

  factory DetalleDePago.deJson(Map<String, dynamic> json) => DetalleDePago(
    pago: Pago.deJson(json['payment'] as Map<String, dynamic>),
    aplicaciones: [
      for (final a in json['applications'] as List)
        AplicacionDePago.deJson(a as Map<String, dynamic>),
    ],
    comprobantes: [
      for (final c in json['receipts'] as List)
        ComprobanteDePago.deJson(c as Map<String, dynamic>),
    ],
  );

  final Pago pago;
  final List<AplicacionDePago> aplicaciones;
  final List<ComprobanteDePago> comprobantes;
}

/// Un pago visto desde una de sus cuentas.
class PagoDeLaCuenta {
  const PagoDeLaCuenta({
    required this.pagoId,
    required this.folio,
    required this.recibido,
    required this.forma,
    required this.menores,
  });

  factory PagoDeLaCuenta.deJson(Map<String, dynamic> json) => PagoDeLaCuenta(
    pagoId: json['paymentId'] as String,
    folio: json['code'] as String,
    recibido: _dia(json['receivedOn']),
    forma: FormaDePago.deCodigo(json['form'] as String),
    menores: json['amountMinor'] as int,
  );

  final String pagoId;
  final String folio;
  final DiaDeNegocio recibido;
  final FormaDePago forma;
  final int menores;
}

/// Dinero de un cliente que todavía no cubre ninguna cuenta. **Se ofrece; nunca se aplica
/// solo.**
class DineroSinAplicar {
  const DineroSinAplicar({
    required this.pagoId,
    required this.version,
    required this.folio,
    required this.recibido,
    required this.moneda,
    required this.menores,
  });

  factory DineroSinAplicar.deJson(Map<String, dynamic> json) => DineroSinAplicar(
    pagoId: json['paymentId'] as String,
    version: json['version'] as int,
    folio: json['code'] as String,
    recibido: _dia(json['receivedOn']),
    moneda: json['currency'] as String,
    menores: json['unappliedMinor'] as int,
  );

  final String pagoId;
  final int version;
  final String folio;
  final DiaDeNegocio recibido;
  final String moneda;
  final int menores;
}

typedef CuentaPorPagar = ({
  CuentaPorCobrar cuenta,

  /// Dónde debía depositar, según cómo se cobra.
  String? depositaEn,
});

/// Todo lo que hace falta para registrar un pago de un cliente.
class LoQueSePuedePagar {
  const LoQueSePuedePagar({
    required this.cuentas,
    required this.sinAplicar,
    required this.bancos,
    required this.cajas,
  });

  factory LoQueSePuedePagar.deJson(Map<String, dynamic> json) => LoQueSePuedePagar(
    cuentas: [
      for (final c in json['receivables'] as List)
        (
          cuenta: CuentaPorCobrar.deJson(
            (c as Map<String, dynamic>)['receivable'] as Map<String, dynamic>,
          ),
          depositaEn: c['bankAccountId'] as String?,
        ),
    ],
    sinAplicar: [
      for (final d in json['unapplied'] as List)
        DineroSinAplicar.deJson(d as Map<String, dynamic>),
    ],
    bancos: [
      for (final b in json['bankAccounts'] as List)
        LugarDelPago.banco(b as Map<String, dynamic>),
    ],
    cajas: [
      for (final c in json['cashAccounts'] as List)
        LugarDelPago.caja(c as Map<String, dynamic>),
    ],
  );

  /// Lo que debe, lo más viejo primero.
  final List<CuentaPorPagar> cuentas;
  final List<DineroSinAplicar> sinAplicar;
  final List<LugarDelPago> bancos;
  final List<LugarDelPago> cajas;
}

/// Lo recibido **en una moneda**. Sin cancelados.
class PagosPorMoneda {
  const PagosPorMoneda({
    required this.moneda,
    required this.recibido,
    required this.aplicado,
    required this.sinAplicar,
  });

  factory PagosPorMoneda.deJson(Map<String, dynamic> json) {
    MontoDeCartera monto(String cual) {
      final m = json[cual] as Map<String, dynamic>;

      return (cuantas: m['count'] as int, menores: m['amountMinor'] as int);
    }

    return PagosPorMoneda(
      moneda: json['currency'] as String,
      recibido: monto('received'),
      aplicado: monto('applied'),
      sinAplicar: monto('unapplied'),
    );
  }

  final String moneda;
  final MontoDeCartera recibido;

  /// Cuenta las cuentas que cubrió, no los pagos.
  final MontoDeCartera aplicado;
  final MontoDeCartera sinAplicar;
}

class PaginaDePagos {
  const PaginaDePagos({required this.pagos, required this.siguiente});

  factory PaginaDePagos.deJson(Map<String, dynamic> json) => PaginaDePagos(
    pagos: [for (final p in json['items'] as List) Pago.deJson(p as Map<String, dynamic>)],
    siguiente: json['nextCursor'] as String?,
  );

  final List<Pago> pagos;
  final String? siguiente;
}

/// Las tres listas. **Los cancelados nunca salen junto a los activos.**
enum ListaDePagos {
  activos('activos', 'Activos'),
  faltaAplicar('falta_aplicar', 'Falta aplicar'),
  cancelados('cancelados', 'Cancelados');

  const ListaDePagos(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

const _todosLosMeses = 'todos';

/// El día 1 del mes que dice la dirección, o el de [hoy] si no se entiende. Nulo es «todos».
DiaDeNegocio? mesDeLaDireccion(String? texto, {required DiaDeNegocio hoy}) {
  if (texto == _todosLosMeses) return null;

  final partes = (texto ?? '').split('-');
  final anio = int.tryParse(partes.first);
  final mes = partes.length == 2 ? int.tryParse(partes[1]) : null;
  final seEntiende =
      anio != null && anio >= 2000 && anio <= 2100 && mes != null && mes >= 1 && mes <= 12;

  return seEntiende ? DiaDeNegocio(anio, mes, 1) : DiaDeNegocio(hoy.anio, hoy.mes, 1);
}

String mesEnLaDireccion(DiaDeNegocio? mes) =>
    mes == null ? _todosLosMeses : '${mes.anio}-${mes.mes.toString().padLeft(2, '0')}';

/// **Qué se está viendo.** Viaja en la dirección, como en las cuentas por cobrar.
class VistaDePagos {
  const VistaDePagos({
    required this.mes,
    this.lista = ListaDePagos.activos,
    this.clienteId,
    this.texto,
  });

  /// **Lo que no se entienda se ignora.** Sin mes en la dirección es el de hoy.
  factory VistaDePagos.deDireccion(Map<String, String> p, {required DiaDeNegocio hoy}) =>
      VistaDePagos(
        mes: mesDeLaDireccion(p['mes'], hoy: hoy),
        lista:
            ListaDePagos.values.where((l) => l.codigo == p['ver']).firstOrNull ??
            ListaDePagos.activos,
        clienteId: p['cliente'],
        texto: p['buscar'],
      );

  /// Su día 1. Nulo es «todos los meses».
  final DiaDeNegocio? mes;

  final ListaDePagos lista;
  final String? clienteId;
  final String? texto;

  VistaDePagos con({
    DiaDeNegocio? Function()? mes,
    ListaDePagos? lista,
    String? Function()? clienteId,
    String? Function()? texto,
  }) => VistaDePagos(
    mes: mes == null ? this.mes : mes(),
    lista: lista ?? this.lista,
    clienteId: clienteId == null ? this.clienteId : clienteId(),
    texto: texto == null ? this.texto : texto(),
  );

  Map<String, String> get enDireccion => {
    'ver': lista.codigo,
    'mes': mesEnLaDireccion(mes),
    if (clienteId case final c?) 'cliente': c,
    if (texto case final t?) 'buscar': t,
  };

  @override
  bool operator ==(Object other) =>
      other is VistaDePagos &&
      other.mes == mes &&
      other.lista == lista &&
      other.clienteId == clienteId &&
      other.texto == texto;

  @override
  int get hashCode => Object.hash(mes, lista, clienteId, texto);
}

/// Los datos de un pago como se capturan.
typedef DatosDePago = ({
  int importeMenores,
  DiaDeNegocio recibido,
  FormaDePago forma,

  /// Nulo sólo al corregir otra cosa de uno que nunca lo tuvo.
  LugarDelPago? entroA,
  String? referencia,
  String? observaciones,
});

/// «A-1042 y A-1055», «A-1042, A-1055 y A-1061».
String enLista(List<String> cosas) => switch (cosas) {
  [] => '',
  [final una] => una,
  [...final antes, final ultima] => '${antes.join(', ')} y $ultima',
};

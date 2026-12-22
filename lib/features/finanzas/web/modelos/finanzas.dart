/// **El dinero de la empresa** (Finanzas 1): en qué cuentas está, qué entró y qué salió.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'pago.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

DiaDeNegocio? _diaONada(Object? json) => DiaDeNegocio.deTexto(json as String?);

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  for (final x in json as List) leer(x as Map<String, dynamic>),
];

// ===========================================================================
// Las cuentas
// ===========================================================================

/// Un banco de Organización, o una caja de efectivo.
class CuentaFinanciera {
  const CuentaFinanciera({
    required this.id,
    required this.version,
    required this.esCaja,
    required this.bancoId,
    required this.nombre,
    required this.banco,
    required this.ultimosCuatro,
    required this.moneda,
    required this.activa,
    required this.empezoConMenores,
    required this.empezo,
    required this.saldoMenores,
  });

  factory CuentaFinanciera.deJson(Map<String, dynamic> json) => CuentaFinanciera(
    id: json['id'] as String?,
    version: json['version'] as int,
    esCaja: json['kind'] == 'efectivo',
    bancoId: json['bankAccountId'] as String?,
    nombre: json['name'] as String,
    banco: json['bankLabel'] as String?,
    ultimosCuatro: json['lastFour'] as String?,
    moneda: json['currency'] as String,
    activa: json['status'] == 'activa',
    empezoConMenores: json['openingMinor'] as int?,
    empezo: _diaONada(json['openingOn']),
    saldoMenores: json['balanceMinor'] as int,
  );

  /// **Nulo en un banco al que le falta su saldo inicial**: todavía no suma.
  final String? id;

  final int version;
  final bool esCaja;
  final String? bancoId;
  final String nombre;
  final String? banco;
  final String? ultimosCuatro;
  final String moneda;
  final bool activa;
  final int? empezoConMenores;
  final DiaDeNegocio? empezo;

  /// Cuánto hay hoy. Lo calcula el servidor.
  final int saldoMenores;

  bool get faltaElSaldoInicial => id == null;

  /// «BBVA · termina en 4821», o «Efectivo».
  String get detalle => esCaja ? 'Efectivo' : '$banco · termina en $ultimosCuatro';

  /// «Operaciones · BBVA».
  String get etiqueta => esCaja ? nombre : '$nombre · $banco';
}

/// Cuánto había al terminar [dia].
typedef PuntoDeSaldo = ({DiaDeNegocio dia, int menores});

class MesDeCuenta {
  const MesDeCuenta({
    required this.empezoMenores,
    required this.entroMenores,
    required this.salioMenores,
    required this.terminoMenores,
    required this.puntos,
  });

  factory MesDeCuenta.deJson(Map<String, dynamic> json) => MesDeCuenta(
    empezoMenores: json['startMinor'] as int,
    entroMenores: json['inMinor'] as int,
    salioMenores: json['outMinor'] as int,
    terminoMenores: json['endMinor'] as int,
    puntos: _lista(
      json['points'],
      (p) => (dia: _dia(p['on']), menores: p['balanceMinor'] as int),
    ),
  );

  final int empezoMenores;
  final int entroMenores;
  final int salioMenores;
  final int terminoMenores;

  /// Sólo los días en que cambió, y el primero es con cuánto empezó.
  final List<PuntoDeSaldo> puntos;
}

class CuentaConMes {
  const CuentaConMes({required this.cuenta, required this.mes});

  factory CuentaConMes.deJson(Map<String, dynamic> json) => CuentaConMes(
    cuenta: CuentaFinanciera.deJson(json['account'] as Map<String, dynamic>),
    mes: MesDeCuenta.deJson(json['month'] as Map<String, dynamic>),
  );

  final CuentaFinanciera cuenta;
  final MesDeCuenta mes;
}

/// **Cuánto dinero hay**, en una moneda. Las inactivas y las que no han empezado no suman.
class DineroDeHoy {
  const DineroDeHoy._(this.moneda, this._cuentas);

  /// Uno por moneda; el de pesos va primero y siempre está.
  static List<DineroDeHoy> de(List<CuentaConMes> todas) {
    final suman = [
      for (final c in todas)
        if (c.cuenta.activa && !c.cuenta.faltaElSaldoInicial) c,
    ];
    final otras = {for (final c in suman) c.cuenta.moneda}..remove('MXN');

    return [
      for (final m in ['MXN', ...otras.toList()..sort()])
        DineroDeHoy._(m, [
          for (final c in suman)
            if (c.cuenta.moneda == m) c,
        ]),
    ];
  }

  final String moneda;
  final List<CuentaConMes> _cuentas;

  int _suma(int Function(CuentaConMes) de) => _cuentas.fold(0, (suma, c) => suma + de(c));

  int get menores => _suma((c) => c.cuenta.saldoMenores);
  int get enCajas => _suma((c) => c.cuenta.esCaja ? c.cuenta.saldoMenores : 0);
  int get enBancos => menores - enCajas;

  /// Contra cómo empezó el mes.
  int get cambioMenores => _suma((c) => c.cuenta.saldoMenores - c.mes.empezoMenores);
}

enum OrigenDeLinea {
  pago('pago'),
  ingreso('ingreso'),
  egreso('egreso'),
  transferencia('transferencia'),

  /// El dinero de un préstamo, que entró y no es un ingreso.
  deuda('deuda');

  const OrigenDeLinea(this.codigo);

  final String codigo;
}

/// Un movimiento, visto desde una cuenta.
class LineaDeCuenta {
  const LineaDeCuenta({
    required this.origen,
    required this.origenId,
    required this.folio,
    required this.fecha,
    required this.menores,
    required this.concepto,
    required this.otraCuenta,
    required this.quedoEnMenores,
  });

  factory LineaDeCuenta.deJson(Map<String, dynamic> json) => LineaDeCuenta(
    origen: OrigenDeLinea.values.firstWhere((o) => o.codigo == json['source']),
    origenId: json['sourceId'] as String,
    folio: json['code'] as String,
    fecha: _dia(json['occurredOn']),
    menores: json['amountMinor'] as int,
    concepto: json['concept'] as String?,
    otraCuenta: json['otherAccount'] as String?,
    quedoEnMenores: json['balanceMinor'] as int?,
  );

  final OrigenDeLinea origen;

  /// El del pago, del ingreso, del egreso, de la transferencia o de la deuda.
  final String origenId;

  final String folio;
  final DiaDeNegocio fecha;

  /// **Con signo**: lo que sale es negativo.
  final int menores;

  final String? concepto;
  final String? otraCuenta;

  /// Nulo en uno cancelado: no movió nada.
  final int? quedoEnMenores;

  String get titulo => switch (origen) {
    OrigenDeLinea.transferencia => '${menores < 0 ? 'A' : 'De'} $otraCuenta',
    OrigenDeLinea.deuda => 'Dinero de $concepto',
    _ => concepto ?? folio,
  };
}

class DetalleDeCuenta {
  const DetalleDeCuenta({
    required this.cuenta,
    required this.mes,
    required this.movimientos,
    required this.cancelados,
  });

  factory DetalleDeCuenta.deJson(Map<String, dynamic> json) {
    final conMes = CuentaConMes.deJson(json['account'] as Map<String, dynamic>);

    return DetalleDeCuenta(
      cuenta: conMes.cuenta,
      mes: conMes.mes,
      movimientos: _lista(json['movements'], LineaDeCuenta.deJson),
      cancelados: _lista(json['cancelled'], LineaDeCuenta.deJson),
    );
  }

  final CuentaFinanciera cuenta;
  final MesDeCuenta mes;

  /// Lo último primero.
  final List<LineaDeCuenta> movimientos;
  final List<LineaDeCuenta> cancelados;
}

// ===========================================================================
// Transferencias
// ===========================================================================

class CuentaCorta {
  const CuentaCorta({
    required this.id,
    required this.bancoId,
    required this.nombre,
    required this.esCaja,
  });

  factory CuentaCorta.deJson(Map<String, dynamic> json) => CuentaCorta(
    id: json['id'] as String?,
    bancoId: json['bankAccountId'] as String?,
    nombre: json['name'] as String,
    esCaja: json['kind'] == 'efectivo',
  );

  /// Nulo si es un banco al que todavía no se le pone su saldo inicial.
  final String? id;
  final String? bancoId;
  final String nombre;
  final bool esCaja;
}

class Transferencia {
  const Transferencia({
    required this.id,
    required this.version,
    required this.folio,
    required this.de,
    required this.a,
    required this.moneda,
    required this.importeMenores,
    required this.fecha,
    required this.concepto,
    required this.cancelacion,
  });

  factory Transferencia.deJson(Map<String, dynamic> json) => Transferencia(
    id: json['id'] as String,
    version: json['version'] as int,
    folio: json['code'] as String,
    de: CuentaCorta.deJson(json['from'] as Map<String, dynamic>),
    a: CuentaCorta.deJson(json['to'] as Map<String, dynamic>),
    moneda: json['currency'] as String,
    importeMenores: json['amountMinor'] as int,
    fecha: _dia(json['occurredOn']),
    concepto: json['concept'] as String?,
    cancelacion: CancelacionDePago.deJson(json['cancellation']),
  );

  final String id;
  final int version;
  final String folio;
  final CuentaCorta de;
  final CuentaCorta a;
  final String moneda;
  final int importeMenores;
  final DiaDeNegocio fecha;
  final String? concepto;
  final CancelacionDePago? cancelacion;
}

typedef DatosDeTransferencia = ({int importeMenores, DiaDeNegocio fecha, String? concepto});

// ===========================================================================
// Ingresos y egresos
// ===========================================================================

/// Las dos pestañas son la misma pantalla: cambia de qué lado se mueve el dinero.
enum ClaseDeMovimiento {
  ingreso('ingreso', 'ingresos', 'inflows'),
  egreso('egreso', 'egresos', 'outflows');

  const ClaseDeMovimiento(this.nombre, this.pestana, this.enLaApi);

  /// «Registrar ingreso», «Corregir el egreso».
  final String nombre;

  /// La de su pestaña en la dirección.
  final String pestana;

  final String enLaApi;

  bool get esEgreso => this == egreso;
}

typedef NombreConId = ({String id, String nombre});

NombreConId? _referencia(Object? json) => json is Map<String, dynamic>
    ? (id: json['id'] as String, nombre: json['name'] as String)
    : null;

/// Qué le hace un egreso a una deuda (Finanzas 2).
enum PapelEnLaDeuda {
  /// Un gasto que se pagó con la tarjeta. Se corrige como cualquier egreso.
  cargo('cargo'),

  /// Intereses o una comisión que el banco cargó a la tarjeta.
  interes('interes'),

  pago('pago');

  const PapelEnLaDeuda(this.codigo);

  final String codigo;
}

/// De qué deuda es un egreso, y qué le hizo.
class DeudaDelMovimiento {
  const DeudaDelMovimiento({
    required this.id,
    required this.folio,
    required this.nombre,
    required this.esTarjeta,
    required this.ultimosCuatro,
    required this.papel,
    required this.interesesMenores,
  });

  static DeudaDelMovimiento? deJson(Map<String, dynamic> movimiento) =>
      switch (movimiento['debt']) {
        final Map<String, dynamic> d => DeudaDelMovimiento(
          id: d['id'] as String,
          folio: d['code'] as String,
          nombre: d['name'] as String,
          esTarjeta: d['kind'] == 'tarjeta',
          ultimosCuatro: d['lastFour'] as String?,
          papel: PapelEnLaDeuda.values.firstWhere((p) => p.codigo == movimiento['debtRole']),
          interesesMenores: movimiento['interestMinor'] as int? ?? 0,
        ),
        _ => null,
      };

  final String id;
  final String folio;
  final String nombre;
  final bool esTarjeta;
  final String? ultimosCuatro;
  final PapelEnLaDeuda papel;

  /// Cuánto de un pago se fue en intereses.
  final int interesesMenores;

  /// «Tarjeta •• 7734», para una columna.
  String get corta => ultimosCuatro == null ? nombre : 'Tarjeta •• $ultimosCuatro';
}

/// Una tarjeta con la que se puede pagar un egreso.
class TarjetaParaPagar {
  const TarjetaParaPagar({
    required this.id,
    required this.nombre,
    required this.ultimosCuatro,
    required this.moneda,
    required this.disponibleMenores,
    required this.desde,
  });

  factory TarjetaParaPagar.deJson(Map<String, dynamic> json) => TarjetaParaPagar(
    id: json['id'] as String,
    nombre: json['name'] as String,
    ultimosCuatro: json['lastFour'] as String?,
    moneda: json['currency'] as String,
    disponibleMenores: json['availableMinor'] as int,
    desde: _dia(json['openingOn']),
  );

  final String id;
  final String nombre;
  final String? ultimosCuatro;
  final String moneda;

  /// Crédito, **no dinero propio**.
  final int disponibleMenores;

  /// Lo de antes ya está en lo que se debía al registrarla.
  final DiaDeNegocio desde;

  String get etiqueta => ultimosCuatro == null ? nombre : '$nombre · termina en $ultimosCuatro';
}

/// Un ingreso o un egreso.
class Movimiento {
  const Movimiento({
    required this.id,
    required this.version,
    required this.folio,
    required this.pagoId,
    required this.folioDelPago,
    required this.cuenta,
    required this.moneda,
    required this.importeMenores,
    required this.fecha,
    required this.forma,
    required this.concepto,
    required this.aQuien,
    required this.categoria,
    required this.servicio,
    required this.sucursal,
    required this.area,
    required this.observaciones,
    required this.referencia,
    required this.deuda,
    required this.cancelacion,
    this.tiempoExtra,
    this.nomina,
    this.descuento,
    this.activo,
    this.compra,
    this.evento,
  });

  factory Movimiento.deJson(Map<String, dynamic> json) => Movimiento(
    id: json['id'] as String,
    version: json['version'] as int,
    folio: json['code'] as String,
    pagoId: json['paymentId'] as String?,
    folioDelPago: json['paymentCode'] as String?,
    cuenta: switch (json['account']) {
      final Map<String, dynamic> c => CuentaCorta.deJson(c),
      _ => null,
    },
    moneda: json['currency'] as String,
    importeMenores: json['amountMinor'] as int,
    fecha: _dia(json['occurredOn']),
    forma: FormaDePago.deCodigo(json['form'] as String),
    concepto: json['concept'] as String,
    aQuien: json['payee'] as String?,
    categoria: _referencia(json['category']),
    servicio: _referencia(json['service']),
    sucursal: _referencia(json['branch']),
    area: _referencia(json['area']),
    observaciones: json['notes'] as String?,
    referencia: json['reference'] as String?,
    deuda: DeudaDelMovimiento.deJson(json),
    cancelacion: CancelacionDePago.deJson(json['cancellation']),
    tiempoExtra: switch (json['overtime']) {
      {'id': final String id, 'code': final String folio} => (id: id, folio: folio),
      _ => null,
    },
    nomina: switch (json['payrollPayment']) {
      {'code': final String folio, 'payrollId': final String id, 'payrollCode': final String deLaNomina} =>
        (pago: folio, nominaId: id, nomina: deLaNomina),
      _ => null,
    },
    descuento: switch (json['employeeDeduction']) {
      {'id': final String id, 'code': final String folio} =>
        (id: id, folio: folio, prestamo: json['employeeDeduction']['kind'] == 'prestamo'),
      _ => null,
    },
    activo: switch (json['asset']) {
      {'id': final String id, 'code': final String folio, 'name': final String nombre} =>
        (id: id, folio: folio, nombre: nombre),
      _ => null,
    },
    compra: switch (json['purchase']) {
      {'id': final String id, 'code': final String folio} => (id: id, folio: folio),
      _ => null,
    },
    evento: switch (json['serviceEvent']) {
      {'id': final String id, 'code': final String folio, 'name': final String nombre} =>
        (id: id, folio: folio, nombre: nombre),
      _ => null,
    },
  );

  final String id;
  final int version;

  /// PERSONAL 7C — **el tiempo extra del que nació**: se corrige y se cancela desde él.
  final ({String id, String folio})? tiempoExtra;

  bool get deUnTiempoExtra => tiempoExtra != null;

  /// NÓMINA 8C — **el pago de nómina del que nació**: se corrige y se cancela desde la nómina.
  final ({String pago, String nominaId, String nomina})? nomina;

  bool get deUnaNomina => nomina != null;

  /// NÓMINA 8D — **el préstamo o descuento del que nació**: el egreso de un préstamo, o el
  /// ingreso de un abono. Se corrige y se cancela desde el descuento.
  final ({String id, String folio, bool prestamo})? descuento;

  bool get deUnDescuento => descuento != null;

  /// ACTIVOS 9A/9B — **el activo del que nació**: un gasto suyo, o el ingreso de su venta. Se
  /// corrige y se cancela desde el activo.
  final ({String id, String folio, String nombre})? activo;

  bool get deUnActivo => activo != null;

  /// COMPRAS 10A — **la compra de la que nació**: se corrige y se cancela desde la compra.
  final ({String id, String folio})? compra;

  bool get deUnaCompra => compra != null;

  /// EVENTUALES 12A — **el evento del que es**: un cobro, o lo que se regresó al cancelarlo. Se
  /// cancela desde el evento.
  final ({String id, String folio, String nombre})? evento;

  bool get deUnEvento => evento != null;
  final String folio;

  /// **El pago del que nació.** Con él se corrige y se cancela desde ese pago, no desde aquí.
  final String? pagoId;
  final String? folioDelPago;

  /// Nula en un pago de antes de que fuera obligatoria, y en lo cargado a una tarjeta.
  final CuentaCorta? cuenta;

  final String moneda;
  final int importeMenores;
  final DiaDeNegocio fecha;
  final FormaDePago forma;
  final String concepto;

  /// A quién se le pagó. Sólo en un egreso.
  final String? aQuien;

  final NombreConId? categoria;
  final NombreConId? servicio;
  final NombreConId? sucursal;
  final NombreConId? area;
  final String? observaciones;

  /// La del pago de una deuda.
  final String? referencia;

  /// Nula si no tiene que ver con ninguna.
  final DeudaDelMovimiento? deuda;

  final CancelacionDePago? cancelacion;

  bool get deUnPago => pagoId != null;
  bool get cancelado => cancelacion != null;

  /// **Nació en una deuda**: se corrige y se cancela desde ella. Un gasto con tarjeta, no.
  bool get deUnaDeuda => deuda != null && deuda!.papel != PapelEnLaDeuda.cargo;

  /// Lo que se le cargó a una tarjeta: todavía no sale de ninguna cuenta.
  bool get conTarjeta => deuda != null && deuda!.papel != PapelEnLaDeuda.pago;

  /// Lo de un cliente y lo de una deuda tienen la suya, sin que nadie la elija.
  String? get nombreDeCategoria => switch (deuda?.papel) {
    PapelEnLaDeuda.pago => 'Pago de deuda',
    PapelEnLaDeuda.interes => 'Intereses y comisiones',
    _ when deUnPago => 'Cobranza',
    _ when deUnaNomina => 'Nómina',
    _ when deUnDescuento && categoria == null => descuento!.prestamo ? 'Préstamo al personal' : 'Abono de personal',
    _ => categoria?.nombre ?? (deUnTiempoExtra ? 'Tiempo extra' : null),
  };
}

class DetalleDeMovimiento {
  const DetalleDeMovimiento({required this.movimiento, required this.comprobantes});

  factory DetalleDeMovimiento.deJson(Map<String, dynamic> json) => DetalleDeMovimiento(
    movimiento: Movimiento.deJson(json['movement'] as Map<String, dynamic>),
    comprobantes: _lista(json['receipts'], ComprobanteDePago.deJson),
  );

  final Movimiento movimiento;
  final List<ComprobanteDePago> comprobantes;
}

class PaginaDeMovimientos {
  const PaginaDeMovimientos({required this.movimientos, required this.siguiente});

  factory PaginaDeMovimientos.deJson(Map<String, dynamic> json) => PaginaDeMovimientos(
    movimientos: _lista(json['items'], Movimiento.deJson),
    siguiente: json['nextCursor'] as String?,
  );

  final List<Movimiento> movimientos;
  final String? siguiente;
}

/// Los datos de un ingreso o de un egreso como se capturan. Al corregir van todos.
typedef DatosDeMovimiento = ({
  /// O cuenta, o tarjeta: **nunca las dos**.
  String? cuentaId,
  String? tarjetaId,
  int importeMenores,
  DiaDeNegocio fecha,

  /// Nula con tarjeta: ya se sabe cómo se pagó.
  FormaDePago? forma,
  String concepto,
  String? aQuien,
  String? categoriaId,
  String? servicioId,
  String? sucursalId,
  String? areaId,
  String? observaciones,
});

/// Todo lo que se puede elegir al registrar un movimiento.
class OpcionesDeMovimiento {
  const OpcionesDeMovimiento({
    required this.cuentas,
    required this.tarjetas,
    required this.categorias,
    required this.servicios,
    required this.sucursales,
    required this.areas,
  });

  factory OpcionesDeMovimiento.deJson(Map<String, dynamic> respuesta) {
    final json = respuesta['options'] as Map<String, dynamic>;
    List<NombreConId> nombres(String cual) => _lista(json[cual], (x) => _referencia(x)!);

    return OpcionesDeMovimiento(
      cuentas: _lista(json['accounts'], CuentaFinanciera.deJson),
      tarjetas: _lista(json['cards'], TarjetaParaPagar.deJson),
      categorias: _lista(
        json['categories'],
        (c) => (
          id: c['id'] as String,
          nombre: c['name'] as String,
          uso: UsoDeCategoria.deCodigo(c['appliesTo'] as String),
        ),
      ),
      servicios: nombres('services'),
      sucursales: nombres('branches'),
      areas: nombres('areas'),
    );
  }

  final List<CuentaFinanciera> cuentas;

  /// Las de crédito que siguen activas.
  final List<TarjetaParaPagar> tarjetas;

  final List<({String id, String nombre, UsoDeCategoria uso})> categorias;
  final List<NombreConId> servicios;
  final List<NombreConId> sucursales;
  final List<NombreConId> areas;

  /// Las que hoy pueden mover dinero.
  List<CuentaFinanciera> get quePuedenMover => [
    for (final c in cuentas)
      if (c.activa && !c.faltaElSaldoInicial) c,
  ];

  List<NombreConId> categoriasDe(ClaseDeMovimiento clase) => [
    for (final c in categorias)
      if (c.uso.sirveEn(clase)) (id: c.id, nombre: c.nombre),
  ];
}

/// Lo que entró y lo que salió en un mes, en una moneda. Sin cancelados ni transferencias.
class DineroDelMes {
  const DineroDelMes({
    required this.moneda,
    required this.entroMenores,
    required this.deClientesMenores,
    required this.salioMenores,
    required this.conTarjetaMenores,
    required this.deDonde,
    required this.enQue,
  });

  factory DineroDelMes.deJson(Map<String, dynamic> json) {
    List<ParteDelDinero> partes(String cual) => _lista(
      json[cual],
      (p) => (nombre: p['name'] as String?, menores: p['amountMinor'] as int),
    );

    return DineroDelMes(
      moneda: json['currency'] as String,
      entroMenores: json['inflowMinor'] as int,
      deClientesMenores: json['fromClientsMinor'] as int,
      salioMenores: json['outflowMinor'] as int,
      conTarjetaMenores: json['cardMinor'] as int,
      deDonde: partes('inflows'),
      enQue: partes('outflows'),
    );
  }

  final String moneda;
  final int entroMenores;
  final int deClientesMenores;
  final int salioMenores;

  /// Además, lo cargado a tarjetas: **todavía no sale de ninguna cuenta**.
  final int conTarjetaMenores;

  final List<ParteDelDinero> deDonde;
  final List<ParteDelDinero> enQue;

  int totalDe(ClaseDeMovimiento clase) => clase.esEgreso ? salioMenores : entroMenores;
}

/// Sin nombre es lo registrado a mano, o lo que no tiene categoría.
typedef ParteDelDinero = ({String? nombre, int menores});

/// **Los cancelados nunca salen junto a los demás.**
enum ListaDeMovimientos {
  registrados('registrados', 'Registrados'),
  cancelados('cancelados', 'Cancelados');

  const ListaDeMovimientos(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

enum OrigenDeMovimiento {
  pago('pago', 'De un pago'),
  aMano('manual', 'A mano');

  const OrigenDeMovimiento(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

/// **Qué se está viendo** en Ingresos o en Egresos. Viaja en la dirección.
class VistaDeMovimientos {
  const VistaDeMovimientos({
    required this.mes,
    this.lista = ListaDeMovimientos.registrados,
    this.cuentaId,
    this.categoriaId,
    this.origen,
    this.texto,
  });

  factory VistaDeMovimientos.deDireccion(Map<String, String> p, {required DiaDeNegocio hoy}) =>
      VistaDeMovimientos(
        mes: mesDeLaDireccion(p['mes'], hoy: hoy),
        lista:
            ListaDeMovimientos.values.where((l) => l.codigo == p['ver']).firstOrNull ??
            ListaDeMovimientos.registrados,
        cuentaId: p['cuenta'],
        categoriaId: p['categoria'],
        origen: OrigenDeMovimiento.values.where((o) => o.codigo == p['origen']).firstOrNull,
        texto: p['buscar'],
      );

  /// Su día 1. Nulo es «todos los meses».
  final DiaDeNegocio? mes;

  final ListaDeMovimientos lista;
  final String? cuentaId;
  final String? categoriaId;
  final OrigenDeMovimiento? origen;
  final String? texto;

  bool get conFiltros =>
      cuentaId != null || categoriaId != null || origen != null || texto != null;

  VistaDeMovimientos con({
    DiaDeNegocio? Function()? mes,
    ListaDeMovimientos? lista,
    String? Function()? cuentaId,
    String? Function()? categoriaId,
    OrigenDeMovimiento? Function()? origen,
    String? Function()? texto,
  }) => VistaDeMovimientos(
    mes: mes == null ? this.mes : mes(),
    lista: lista ?? this.lista,
    cuentaId: cuentaId == null ? this.cuentaId : cuentaId(),
    categoriaId: categoriaId == null ? this.categoriaId : categoriaId(),
    origen: origen == null ? this.origen : origen(),
    texto: texto == null ? this.texto : texto(),
  );

  Map<String, String> get enDireccion => {
    'ver': lista.codigo,
    'mes': mesEnLaDireccion(mes),
    if (cuentaId case final c?) 'cuenta': c,
    if (categoriaId case final c?) 'categoria': c,
    if (origen case final o?) 'origen': o.codigo,
    if (texto case final t?) 'buscar': t,
  };

  @override
  bool operator ==(Object other) =>
      other is VistaDeMovimientos &&
      other.mes == mes &&
      other.lista == lista &&
      other.cuentaId == cuentaId &&
      other.categoriaId == categoriaId &&
      other.origen == origen &&
      other.texto == texto;

  @override
  int get hashCode => Object.hash(mes, lista, cuentaId, categoriaId, origen, texto);
}

// ===========================================================================
// Categorías
// ===========================================================================

enum UsoDeCategoria {
  ingreso('ingreso', 'Para ingresos'),
  egreso('egreso', 'Para egresos'),
  ambos('ambos', 'Para los dos');

  const UsoDeCategoria(this.codigo, this.nombre);

  static UsoDeCategoria deCodigo(String codigo) => values.firstWhere((v) => v.codigo == codigo);

  final String codigo;
  final String nombre;

  bool sirveEn(ClaseDeMovimiento clase) =>
      this == ambos || (this == egreso) == clase.esEgreso;
}

typedef ImporteDeCategoria = ({String moneda, int entroMenores, int salioMenores});

extension ImportesDeCategoria on List<ImporteDeCategoria> {
  /// Cuánto de [clase] en pesos.
  int enPesos(ClaseDeMovimiento clase) => where((i) => i.moneda == 'MXN').fold(
    0,
    (suma, i) => suma + (clase.esEgreso ? i.salioMenores : i.entroMenores),
  );

  /// Lo que hubo en otras monedas, que **no se suma** a los pesos.
  List<(String, int)> enOtras(ClaseDeMovimiento clase) => [
    for (final i in this)
      if (i.moneda != 'MXN')
        if (clase.esEgreso ? i.salioMenores : i.entroMenores case final m when m > 0)
          (i.moneda, m),
  ];
}

class CategoriaFinanciera {
  const CategoriaFinanciera({
    required this.id,
    required this.version,
    required this.nombre,
    required this.uso,
    required this.archivada,
    required this.importes,
  });

  factory CategoriaFinanciera.deJson(Map<String, dynamic> json) => CategoriaFinanciera(
    id: json['id'] as String,
    version: json['version'] as int,
    nombre: json['name'] as String,
    uso: UsoDeCategoria.deCodigo(json['appliesTo'] as String),
    archivada: json['archivedAt'] != null,
    importes: _lista(json['amounts'], _importe),
  );

  static ImporteDeCategoria _importe(Map<String, dynamic> i) => (
    moneda: i['currency'] as String,
    entroMenores: i['inflowMinor'] as int,
    salioMenores: i['outflowMinor'] as int,
  );

  final String id;
  final int version;
  final String nombre;
  final UsoDeCategoria uso;
  final bool archivada;

  /// Los del año que se pidió.
  final List<ImporteDeCategoria> importes;
}

class CategoriasDelAnio {
  const CategoriasDelAnio({
    required this.anio,
    required this.categorias,
    required this.cobranza,
    required this.sinCategoria,
    required this.intereses,
  });

  factory CategoriasDelAnio.deJson(Map<String, dynamic> json) => CategoriasDelAnio(
    anio: json['year'] as int,
    categorias: _lista(json['categories'], CategoriaFinanciera.deJson),
    cobranza: _lista(json['collection'], CategoriaFinanciera._importe),
    sinCategoria: _lista(json['uncategorized'], CategoriaFinanciera._importe),
    intereses: _lista(json['interest'], CategoriaFinanciera._importe),
  );

  final int anio;
  final List<CategoriaFinanciera> categorias;

  /// Lo que pagaron los clientes. No es una categoría que alguien haya creado.
  final List<ImporteDeCategoria> cobranza;

  /// Lo registrado a mano sin decir para qué.
  final List<ImporteDeCategoria> sinCategoria;

  /// Los intereses y las comisiones de las deudas. **Pagar una deuda no es un gasto**: lo que
  /// se gastó con la tarjeta ya se contó en su categoría.
  final List<ImporteDeCategoria> intereses;
}

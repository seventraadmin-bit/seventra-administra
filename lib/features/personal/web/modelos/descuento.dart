/// **PRÉSTAMOS Y DESCUENTOS AL PERSONAL** (Nómina 8D): lo que el personal le debe a la empresa
/// y cómo se le cobra, pago por pago, en cada nómina.
///
/// Un **préstamo** sacó dinero de una cuenta (es un egreso en Finanzas); un **cobro** es algo que
/// se le entregó o que se dañó: no sale dinero, sólo se cobra. Un abono fuera de nómina es un
/// ingreso.
///
/// ⚠️ **TODO EL JSON DE LAS RUTAS `/deductions` SE LEE Y SE ESCRIBE AQUÍ**, y sólo aquí. Lo que
/// la nómina manda de cada renglón (`deductions` del renglón) vive en `nomina.dart`, con el
/// renglón.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/modelos/finanzas.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

DiaDeNegocio? _diaONada(Object? json) => json is String ? DiaDeNegocio.deTexto(json) : null;

DateTime? _instante(Object? json) => json is String ? DateTime.tryParse(json)?.toLocal() : null;

String? _texto(Object? json) => json is String && json.trim().isNotEmpty ? json : null;

int _entero(Object? json) => json is num ? json.toInt() : 0;

int? _enteroONada(Object? json) => json is num ? json.toInt() : null;

Map<String, dynamic>? _mapa(Object? json) => json is Map<String, dynamic> ? json : null;

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  if (json is List)
    for (final x in json)
      if (x is Map<String, dynamic>) leer(x),
];

// ===========================================================================
// Los catálogos
// ===========================================================================

/// Préstamo de dinero (`PRE-`) o cobrar algo que se le entregó (`DES-`).
enum ClaseDeDescuento {
  prestamo('prestamo', 'Préstamo'),
  cobro('cobro', 'Cobro');

  const ClaseDeDescuento(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static ClaseDeDescuento deCodigo(Object? codigo) => codigo == prestamo.codigo ? prestamo : cobro;
}

/// Qué se le cobra, en un cobro.
enum CategoriaDeCobro {
  uniforme('uniforme', 'Uniforme'),
  herramienta('herramienta', 'Herramienta'),
  equipo('equipo', 'Equipo'),
  otro('otro', 'Otro');

  const CategoriaDeCobro(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static CategoriaDeCobro? deCodigo(Object? codigo) =>
      values.where((c) => c.codigo == codigo).firstOrNull;
}

/// 🚫 **Cada estado va en su propia pestaña**: nunca salen juntos.
enum EstadoDeDescuento {
  activo('activo', 'Activos', 'Activo'),
  liquidado('liquidado', 'Liquidados', 'Liquidado'),
  cancelado('cancelado', 'Cancelados', 'Cancelado');

  const EstadoDeDescuento(this.codigo, this.plural, this.nombre);

  final String codigo;
  final String plural;
  final String nombre;

  static EstadoDeDescuento deCodigo(Object? codigo) =>
      values.where((e) => e.codigo == codigo).firstOrNull ?? activo;
}

/// Cómo está un pago del plan.
enum EstadoDePagoDelPlan {
  porCobrar('por_cobrar', 'Por cobrar'),

  /// En una nómina que todavía no se le paga: se cobra al pagarla.
  enLaNomina('en_la_nomina', 'En la nómina'),
  cobrado('cobrado', 'Cobrado'),

  /// Una nómina cerrada no lo cobró: pasó al final del plan.
  pasoAlFinal('paso_al_final', 'Pasó al final'),
  cancelado('cancelado', 'Cancelado');

  const EstadoDePagoDelPlan(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDePagoDelPlan deCodigo(Object? codigo) =>
      values.where((e) => e.codigo == codigo).firstOrNull ?? porCobrar;
}

/// Cómo se le entrega un préstamo, o cómo pagó un abono. **`otro` sólo en un abono.**
enum FormaDeDescuento {
  transferencia('transferencia', 'Transferencia'),
  efectivo('efectivo', 'Efectivo'),
  cheque('cheque', 'Cheque'),
  otro('otro', 'Otro');

  const FormaDeDescuento(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static FormaDeDescuento? deCodigo(Object? codigo) =>
      values.where((f) => f.codigo == codigo).firstOrNull;

  /// Las de entregar un préstamo.
  static const alEntregar = [transferencia, efectivo, cheque];

  /// Las de un abono, en el orden de la imagen aprobada.
  static const alAbonar = [efectivo, transferencia, cheque, otro];
}

/// Qué hacer, al dar de baja, con lo que debe (p8e-7).
enum DecisionEnLaBaja {
  cobrarTodo('cobrar_todo'),
  cobrarParte('cobrar_parte'),
  perdonar('perdonar');

  const DecisionEnLaBaja(this.codigo);

  final String codigo;
}

/// «Préstamo», o «Herramienta» en un cobro.
String queEsElDescuento(ClaseDeDescuento clase, CategoriaDeCobro? categoria) =>
    clase == ClaseDeDescuento.prestamo ? 'Préstamo' : (categoria?.nombre ?? 'Cobro');

// ===========================================================================
// La lista
// ===========================================================================

/// La siguiente nómina que le cobra: la que ya lo tiene, o su siguiente estimada.
class ProximoCobro {
  const ProximoCobro({required this.importeMenores, this.dia, this.nomina, this.estadoDeLaNomina});

  factory ProximoCobro.deJson(Map<String, dynamic> j) => ProximoCobro(
    importeMenores: _entero(j['amountMinor']),
    dia: _diaONada(j['on']),
    nomina: _texto(j['payrollCode']),
    estadoDeLaNomina: _texto(j['payrollStatus']),
  );

  final int importeMenores;
  final DiaDeNegocio? dia;
  final String? nomina;
  final String? estadoDeLaNomina;
}

/// Un descuento en la lista (p8e-1).
class DescuentoDeLaLista {
  const DescuentoDeLaLista({
    required this.id,
    required this.folio,
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    required this.clase,
    required this.categoria,
    required this.concepto,
    required this.entregado,
    required this.importeMenores,
    required this.cobradoMenores,
    required this.saldoMenores,
    required this.pagosCobrados,
    required this.pagos,
    required this.proximo,
    required this.estado,
    required this.seFueEl,
    required this.moneda,
  });

  factory DescuentoDeLaLista.deJson(Map<String, dynamic> j) => DescuentoDeLaLista(
    id: j['id'] as String,
    folio: (j['code'] ?? '') as String,
    empleadoId: (j['employeeId'] ?? '') as String,
    numero: _entero(j['employeeNumber']),
    nombre: (j['fullName'] ?? '') as String,
    clase: ClaseDeDescuento.deCodigo(j['kind']),
    categoria: CategoriaDeCobro.deCodigo(j['category']),
    concepto: _texto(j['concept']),
    entregado: _dia(j['deliveredOn']),
    importeMenores: _entero(j['amountMinor']),
    cobradoMenores: _entero(j['collectedMinor']),
    saldoMenores: _entero(j['balanceMinor']),
    pagosCobrados: _entero(j['paidCount']),
    pagos: _entero(j['count']),
    proximo: switch (_mapa(j['next'])) {
      final p? => ProximoCobro.deJson(p),
      null => null,
    },
    estado: EstadoDeDescuento.deCodigo(j['status']),
    seFueEl: _diaONada(j['employeeLeftOn']),
    moneda: (j['currency'] ?? 'MXN') as String,
  );

  final String id;

  /// `PRE-000004` o `DES-000008`.
  final String folio;
  final String empleadoId;
  final int numero;
  final String nombre;
  final ClaseDeDescuento clase;
  final CategoriaDeCobro? categoria;

  /// Para qué el préstamo, o qué se le cobra.
  final String? concepto;
  final DiaDeNegocio entregado;
  final int importeMenores;

  /// Lo cobrado en nóminas pagadas más lo abonado.
  final int cobradoMenores;
  final int saldoMenores;
  final int pagosCobrados;
  final int pagos;
  final ProximoCobro? proximo;
  final EstadoDeDescuento estado;

  /// Si ya no está: el día de su baja.
  final DiaDeNegocio? seFueEl;
  final String moneda;

  bool get yaNoEsta => seFueEl != null && estado == EstadoDeDescuento.activo;

  String get queEs => queEsElDescuento(clase, categoria);
}

/// Lo de arriba de la lista: lo que el personal te debe. **Cuenta sólo los activos.**
class ResumenDeDescuentos {
  const ResumenDeDescuentos({
    required this.moneda,
    required this.porCobrarMenores,
    required this.descuentos,
    required this.personas,
    required this.prestamosMenores,
    required this.prestamos,
    required this.proximaNominaMenores,
    required this.proximaNomina,
    required this.proximoDiaDePago,
    required this.deQuienYaNoEstaMenores,
    required this.personasQueYaNoEstan,
    required this.activos,
    required this.liquidados,
    required this.cancelados,
  });

  factory ResumenDeDescuentos.deJson(Map<String, dynamic> j) => ResumenDeDescuentos(
    moneda: (j['currency'] ?? 'MXN') as String,
    porCobrarMenores: _entero(j['balanceMinor']),
    descuentos: _entero(j['count']),
    personas: _entero(j['people']),
    prestamosMenores: _entero(j['loansMinor']),
    prestamos: _entero(j['loans']),
    proximaNominaMenores: _entero(j['nextPayrollMinor']),
    proximaNomina: _texto(j['nextPayrollCode']),
    proximoDiaDePago: _diaONada(j['nextPayDate']),
    deQuienYaNoEstaMenores: _entero(j['leftMinor']),
    personasQueYaNoEstan: _entero(j['leftPeople']),
    activos: _entero(j['active']),
    liquidados: _entero(j['settled']),
    cancelados: _entero(j['cancelled']),
  );

  final String moneda;
  final int porCobrarMenores;
  final int descuentos;
  final int personas;
  final int prestamosMenores;
  final int prestamos;
  final int proximaNominaMenores;
  final String? proximaNomina;
  final DiaDeNegocio? proximoDiaDePago;
  final int deQuienYaNoEstaMenores;
  final int personasQueYaNoEstan;
  final int activos;
  final int liquidados;
  final int cancelados;

  int cuantos(EstadoDeDescuento e) => switch (e) {
    EstadoDeDescuento.activo => activos,
    EstadoDeDescuento.liquidado => liquidados,
    EstadoDeDescuento.cancelado => cancelados,
  };
}

class ListaDeDescuentos {
  const ListaDeDescuentos({required this.resumen, required this.filas, required this.deQuienYaNoEsta});

  factory ListaDeDescuentos.deJson(Map<String, dynamic> j) => ListaDeDescuentos(
    resumen: ResumenDeDescuentos.deJson(_mapa(j['summary']) ?? const {}),
    filas: _lista(j['items'], DescuentoDeLaLista.deJson),
    deQuienYaNoEsta: _lista(j['left'], DescuentoDeLaLista.deJson),
  );

  final ResumenDeDescuentos resumen;
  final List<DescuentoDeLaLista> filas;

  /// Los activos de quien ya se dio de baja: un aviso por cada uno.
  final List<DescuentoDeLaLista> deQuienYaNoEsta;
}

// ===========================================================================
// El detalle
// ===========================================================================

/// Un pago del plan.
class PagoDelPlan {
  const PagoDelPlan({
    required this.id,
    required this.numero,
    required this.de,
    required this.importeMenores,
    required this.estado,
    required this.dia,
    required this.estimado,
    required this.nominaId,
    required this.nomina,
    required this.estadoDeLaNomina,
    required this.cobraMenores,
    required this.porDecidir,
    required this.origen,
    required this.motivoDeCancelacion,
  });

  factory PagoDelPlan.deJson(Map<String, dynamic> j) => PagoDelPlan(
    id: (j['id'] ?? '') as String,
    numero: _enteroONada(j['number']),
    de: _entero(j['of']),
    importeMenores: _entero(j['amountMinor']),
    estado: EstadoDePagoDelPlan.deCodigo(j['status']),
    dia: _diaONada(j['on']),
    estimado: j['estimated'] == true,
    nominaId: _texto(j['payrollId']),
    nomina: _texto(j['payrollCode']),
    estadoDeLaNomina: _texto(j['payrollStatus']),
    cobraMenores: _entero(j['chargedMinor']),
    porDecidir: j['toDecide'] == true,
    origen: (j['origin'] ?? 'plan') as String,
    motivoDeCancelacion: _texto(j['cancelReason']),
  );

  final String id;

  /// Nulo si pasó al final o se canceló.
  final int? numero;
  final int de;
  final int importeMenores;
  final EstadoDePagoDelPlan estado;

  /// El día de pago de su nómina, o el estimado según su calendario de hoy.
  final DiaDeNegocio? dia;
  final bool estimado;
  final String? nominaId;
  final String? nomina;
  final String? estadoDeLaNomina;

  /// Lo que cobra su nómina: menos que el pago si no alcanzó.
  final int cobraMenores;

  /// En una nómina en borrador no le alcanza y falta decidir.
  final bool porDecidir;

  /// `plan`, `resto` (lo que una nómina no cobró) o `ajuste`.
  final String origen;
  final String? motivoDeCancelacion;

  bool get enBorrador => estadoDeLaNomina == 'borrador';

  /// Todavía se puede mover: por cobrar, o en una nómina en borrador.
  bool get pendiente =>
      estado == EstadoDePagoDelPlan.porCobrar || (estado == EstadoDePagoDelPlan.enLaNomina && enBorrador);
}

/// La cuenta de un préstamo o de un abono.
class CuentaDelDescuento {
  const CuentaDelDescuento({required this.id, required this.nombre});

  factory CuentaDelDescuento.deJson(Map<String, dynamic> j) =>
      CuentaDelDescuento(id: _texto(j['id']), nombre: (j['name'] ?? '') as String);

  final String? id;
  final String nombre;
}

/// Quién canceló, cuándo y por qué.
typedef CancelacionDeDescuento = ({DateTime? cuando, String? quien, String motivo});

CancelacionDeDescuento? _cancelacion(Object? json) => switch (_mapa(json)) {
  final c? => (
    cuando: _instante(c['at']),
    quien: _texto(c['by']),
    motivo: (c['reason'] ?? '') as String,
  ),
  null => null,
};

/// Un abono fuera de nómina: su dinero es un ingreso en Finanzas.
class AbonoDeDescuento {
  const AbonoDeDescuento({
    required this.id,
    required this.importeMenores,
    required this.pagadoEl,
    required this.forma,
    required this.cuenta,
    required this.ingresoId,
    required this.ingresoFolio,
    required this.notas,
    required this.registrado,
    required this.registradoPor,
    required this.cancelacion,
  });

  factory AbonoDeDescuento.deJson(Map<String, dynamic> j) => AbonoDeDescuento(
    id: (j['id'] ?? '') as String,
    importeMenores: _entero(j['amountMinor']),
    pagadoEl: _dia(j['paidOn']),
    forma: FormaDeDescuento.deCodigo(j['form']) ?? FormaDeDescuento.otro,
    cuenta: switch (_mapa(j['account'])) {
      final c? => CuentaDelDescuento.deJson(c),
      null => null,
    },
    ingresoId: _texto(j['inflowId']),
    ingresoFolio: _texto(j['inflowCode']),
    notas: _texto(j['notes']),
    registrado: _instante(j['createdAt']),
    registradoPor: _texto(j['createdBy']),
    cancelacion: _cancelacion(j['cancellation']),
  );

  final String id;
  final int importeMenores;
  final DiaDeNegocio pagadoEl;
  final FormaDeDescuento forma;
  final CuentaDelDescuento? cuenta;
  final String? ingresoId;
  final String? ingresoFolio;
  final String? notas;
  final DateTime? registrado;
  final String? registradoPor;
  final CancelacionDeDescuento? cancelacion;

  bool get cancelado => cancelacion != null;
}

/// El egreso de un préstamo.
typedef EgresoDelPrestamo = ({String id, String folio, String? cuenta, bool cancelado});

/// Un préstamo o un descuento completo (p8e-3).
class DetalleDeDescuento {
  const DetalleDeDescuento({
    required this.id,
    required this.folio,
    required this.version,
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    required this.clase,
    required this.categoria,
    required this.concepto,
    required this.importeMenores,
    required this.moneda,
    required this.entregado,
    required this.empiezaEn,
    required this.forma,
    required this.cuenta,
    required this.egreso,
    required this.estado,
    required this.cobradoMenores,
    required this.porNominaMenores,
    required this.porAbonosMenores,
    required this.saldoMenores,
    required this.enNominaMenores,
    required this.comprometidoMenores,
    required this.pagosCobrados,
    required this.pagos,
    required this.termina,
    required this.calendario,
    required this.frecuencia,
    required this.seFueEl,
    required this.plan,
    required this.abonos,
    required this.registrado,
    required this.registradoPor,
    required this.cancelacion,
    required this.pendienteMenores,
  });

  factory DetalleDeDescuento.deJson(Map<String, dynamic> j) {
    final importe = _entero(j['amountMinor']);
    final porNomina = _entero(j['paidByPayrollMinor']);
    final porAbonos = _entero(j['paidByPaymentsMinor']);
    final comprometido = _entero(j['committedMinor']);

    return DetalleDeDescuento(
      id: j['id'] as String,
      folio: (j['code'] ?? '') as String,
      version: _entero(j['version']),
      empleadoId: (j['employeeId'] ?? '') as String,
      numero: _entero(j['employeeNumber']),
      nombre: (j['fullName'] ?? '') as String,
      clase: ClaseDeDescuento.deCodigo(j['kind']),
      categoria: CategoriaDeCobro.deCodigo(j['category']),
      concepto: _texto(j['concept']),
      importeMenores: importe,
      moneda: (j['currency'] ?? 'MXN') as String,
      entregado: _dia(j['deliveredOn']),
      empiezaEn: _diaONada(j['startsOn']),
      forma: FormaDeDescuento.deCodigo(j['form']),
      cuenta: switch (_mapa(j['account'])) {
        final c? => CuentaDelDescuento.deJson(c),
        null => null,
      },
      egreso: switch (_mapa(j['outflow'])) {
        final e? => (
          id: (e['id'] ?? '') as String,
          folio: (e['code'] ?? '') as String,
          cuenta: _texto(e['accountName']),
          cancelado: e['cancelled'] == true,
        ),
        null => null,
      },
      estado: EstadoDeDescuento.deCodigo(j['status']),
      cobradoMenores: _entero(j['collectedMinor']),
      porNominaMenores: porNomina,
      porAbonosMenores: porAbonos,
      saldoMenores: _entero(j['balanceMinor']),
      enNominaMenores: _entero(j['inPayrollMinor']),
      comprometidoMenores: comprometido,
      pagosCobrados: _entero(j['paidCount']),
      pagos: _entero(j['count']),
      termina: _diaONada(j['endsOn']),
      calendario: _texto(j['calendarName']),
      frecuencia: _texto(j['calendarFrequency']),
      seFueEl: _diaONada(j['employeeLeftOn']),
      plan: _lista(j['plan'], PagoDelPlan.deJson),
      abonos: _lista(j['payments'], AbonoDeDescuento.deJson),
      registrado: _instante(j['createdAt']),
      registradoPor: _texto(j['createdBy']),
      cancelacion: _cancelacion(j['cancellation']),
      // EL SERVIDOR LO CALCULA; si no viniera, la misma cuenta que él.
      pendienteMenores:
          _enteroONada(j['pendingMinor']) ?? (importe - porAbonos - porNomina - comprometido).clamp(0, importe),
    );
  }

  final String id;
  final String folio;

  /// La que se leyó: va en cada acto, también en los de sus abonos.
  final int version;
  final String empleadoId;
  final int numero;
  final String nombre;
  final ClaseDeDescuento clase;
  final CategoriaDeCobro? categoria;
  final String? concepto;
  final int importeMenores;
  final String moneda;
  final DiaDeNegocio entregado;
  final DiaDeNegocio? empiezaEn;

  /// Sólo en un préstamo.
  final FormaDeDescuento? forma;
  final CuentaDelDescuento? cuenta;
  final EgresoDelPrestamo? egreso;
  final EstadoDeDescuento estado;
  final int cobradoMenores;
  final int porNominaMenores;
  final int porAbonosMenores;
  final int saldoMenores;

  /// Lo que ya está en nóminas que todavía no se le pagan.
  final int enNominaMenores;

  /// De eso, lo que está en nóminas cerradas: ya no se mueve.
  final int comprometidoMenores;
  final int pagosCobrados;
  final int pagos;

  /// Cuándo termina si no cambia nada.
  final DiaDeNegocio? termina;

  /// Su calendario de pago hoy; nulo si no tiene: no entra a ninguna nómina.
  final String? calendario;
  final String? frecuencia;
  final DiaDeNegocio? seFueEl;
  final List<PagoDelPlan> plan;
  final List<AbonoDeDescuento> abonos;
  final DateTime? registrado;
  final String? registradoPor;
  final CancelacionDeDescuento? cancelacion;

  /// Lo que todavía se puede mover: abonar, reprogramar o perdonar.
  final int pendienteMenores;

  bool get activo => estado == EstadoDeDescuento.activo;
  bool get cancelado => estado == EstadoDeDescuento.cancelado;
  bool get esPrestamo => clase == ClaseDeDescuento.prestamo;

  String get queEs => queEsElDescuento(clase, categoria);

  /// «Carlos Fernando», para decirlo corto.
  String get corto => nombre.split(' ').take(2).join(' ');

  /// Los pagos que todavía se pueden mover.
  List<PagoDelPlan> get pendientes => [for (final p in plan) if (p.pendiente) p];

  /// El pago que ya está en una nómina, si hay.
  PagoDelPlan? get enLaNomina => plan.where((p) => p.estado == EstadoDePagoDelPlan.enLaNomina).firstOrNull;
}

/// Un paso en la vida de un descuento: lo guardado y lo que pasó en sus nóminas.
class SucesoDeDescuento {
  const SucesoDeDescuento({
    required this.tipo,
    required this.cuando,
    required this.quien,
    required this.motivo,
    required this.cambios,
  });

  factory SucesoDeDescuento.deJson(Map<String, dynamic> j) => SucesoDeDescuento(
    tipo: (j['kind'] ?? '') as String,
    cuando: _instante(j['at']),
    quien: _texto(j['by']),
    motivo: _texto(j['reason']),
    cambios: [
      if (j['changes'] is List)
        for (final c in j['changes'] as List)
          if (c is String && c.trim().isNotEmpty) c,
    ],
  );

  final String tipo;
  final DateTime? cuando;
  final String? quien;
  final String? motivo;
  final List<String> cambios;

  String get nombre => switch (tipo) {
    'registrado' => 'Se registró',
    'corregido' => 'Se corrigió',
    'reprogramado' => 'Se reprogramó',
    'abono' => 'Abonó fuera de nómina',
    'abono_corregido' => 'Se corrigió un abono',
    'abono_cancelado' => 'Se canceló un abono',
    'cancelado' => 'Se canceló el saldo',
    'resto' => 'Pasó al final de su plan',
    'resto_cancelado' => 'Se quitó lo que había pasado al final',
    'en_la_baja' => 'Se decidió al darlo de baja',
    'en_nomina' => 'Entró en una nómina',
    'cobrado' => 'Se cobró con su nómina',
    final otro => otro.isEmpty ? 'Cambio' : '${otro[0].toUpperCase()}${otro.substring(1).replaceAll('_', ' ')}',
  };
}

// ===========================================================================
// El plan que se propone
// ===========================================================================

/// Un día de pago en que puede empezar a cobrarse.
class InicioPosible {
  const InicioPosible({required this.dia, this.nomina, this.estadoDeLaNomina});

  factory InicioPosible.deJson(Map<String, dynamic> j) => InicioPosible(
    dia: _dia(j['payDate']),
    nomina: _texto(j['payrollCode']),
    estadoDeLaNomina: _texto(j['payrollStatus']),
  );

  final DiaDeNegocio dia;
  final String? nomina;
  final String? estadoDeLaNomina;
}

/// Cómo quedaría un plan, sin guardar nada (p8e-2 y p8e-5).
class PlanPropuesto {
  const PlanPropuesto({
    required this.importeMenores,
    required this.plan,
    required this.inicios,
    required this.calendario,
    required this.frecuencia,
    required this.ultimaNominaMenores,
    required this.moneda,
  });

  factory PlanPropuesto.deJson(Map<String, dynamic> j) => PlanPropuesto(
    importeMenores: _entero(j['amountMinor']),
    plan: _lista(j['plan'], PagoDelPlan.deJson),
    inicios: _lista(j['starts'], InicioPosible.deJson),
    calendario: _texto(j['calendarName']),
    frecuencia: _texto(j['calendarFrequency']),
    ultimaNominaMenores: _enteroONada(j['periodPayMinor']),
    moneda: (j['currency'] ?? 'MXN') as String,
  );

  final int importeMenores;
  final List<PagoDelPlan> plan;
  final List<InicioPosible> inicios;
  final String? calendario;
  final String? frecuencia;

  /// Lo que le tocó en su última nómina antes de descuentos: para darse una idea.
  final int? ultimaNominaMenores;
  final String moneda;
}

// ===========================================================================
// La baja
// ===========================================================================

/// p8e-7 · lo que debe quien se va a dar de baja, y su nómina en borrador.
class SaldosParaLaBaja {
  const SaldosParaLaBaja({
    required this.descuentos,
    required this.decidibles,
    required this.nomina,
    required this.estadoDeLaNomina,
    required this.totalMenores,
    required this.totalAntesDeDescuentosMenores,
  });

  factory SaldosParaLaBaja.deJson(Map<String, dynamic> j) => SaldosParaLaBaja(
    descuentos: _lista(j['items'], DescuentoDeLaLista.deJson),
    decidibles: [
      if (j['decidableMinor'] is List)
        for (final x in j['decidableMinor'] as List) _entero(x),
    ],
    nomina: _texto(j['draftPayrollCode']),
    estadoDeLaNomina: _texto(j['draftPayrollStatus']),
    totalMenores: _enteroONada(j['draftTotalMinor']),
    totalAntesDeDescuentosMenores: _enteroONada(j['draftTotalBeforeDeductionsMinor']),
  );

  final List<DescuentoDeLaLista> descuentos;

  /// De cada descuento, en el mismo orden: lo que se puede decidir en la baja.
  final List<int> decidibles;

  /// Su nómina en borrador, si tiene.
  final String? nomina;
  final String? estadoDeLaNomina;
  final int? totalMenores;
  final int? totalAntesDeDescuentosMenores;

  int decidible(int i) => i < decidibles.length ? decidibles[i] : descuentos[i].saldoMenores;
}

/// Lo que se decidió de un descuento al dar de baja.
typedef SaldoEnLaBaja = ({String descuentoId, DecisionEnLaBaja decision, int? importeMenores, String? motivo});

Map<String, Object?> saldoEnLaBajaEnJson(SaldoEnLaBaja s) => {
  'deductionId': s.descuentoId,
  'action': s.decision.codigo,
  if (s.decision == DecisionEnLaBaja.cobrarParte)
    if (s.importeMenores case final i?) 'amountMinor': i,
  if (s.decision == DecisionEnLaBaja.perdonar)
    if (s.motivo case final m?) 'reason': m.trim(),
};

// ===========================================================================
// Lo que se elige
// ===========================================================================

/// Una persona activa a quien registrarle.
class PersonaParaDescuento {
  const PersonaParaDescuento({required this.id, required this.numero, required this.nombre});

  factory PersonaParaDescuento.deJson(Map<String, dynamic> j) => PersonaParaDescuento(
    id: (j['id'] ?? j['employeeId']) as String,
    numero: _entero(j['number'] ?? j['employeeNumber']),
    nombre: (j['fullName'] ?? j['name'] ?? '') as String,
  );

  final String id;
  final int numero;
  final String nombre;

  /// «Carlos Fernando Ríos Lugo · No. 17».
  String get enPantalla => '$nombre · No. $numero';

  String get corto => nombre.split(' ').take(2).join(' ');
}

/// Las personas y las cuentas de Finanzas, con su saldo.
class ParaElegirDescuento {
  const ParaElegirDescuento({required this.personas, required this.cuentas});

  final List<PersonaParaDescuento> personas;
  final List<CuentaFinanciera> cuentas;

  static List<PersonaParaDescuento> personasDeJson(Map<String, dynamic> respuesta) {
    final j = _mapa(respuesta['options']) ?? respuesta;

    return _lista(j['employees'], PersonaParaDescuento.deJson);
  }

  /// Las vigentes: activas y con su saldo inicial.
  static List<CuentaFinanciera> cuentasDeJson(Map<String, dynamic> respuesta) {
    final j = _mapa(respuesta['options']) ?? respuesta;

    return [
      for (final c in _lista(j['accounts'], CuentaFinanciera.deJson))
        if (c.activa && !c.faltaElSaldoInicial) c,
    ];
  }
}

// ===========================================================================
// Lo que se manda
// ===========================================================================

String? _limpio(String? t) => t == null || t.trim().isEmpty ? null : t.trim();

/// Registrar: un préstamo lleva cuenta y forma; un cobro, su categoría y qué se le cobra.
class DescuentoPorGuardar {
  const DescuentoPorGuardar({
    required this.empleadoId,
    required this.clase,
    required this.importeMenores,
    required this.entregado,
    required this.pagos,
    this.categoria,
    this.concepto,
    this.cuentaId,
    this.forma,
    this.empiezaEn,
  });

  final String empleadoId;
  final ClaseDeDescuento clase;
  final CategoriaDeCobro? categoria;
  final String? concepto;
  final int importeMenores;
  final DiaDeNegocio entregado;
  final String? cuentaId;
  final FormaDeDescuento? forma;
  final int pagos;

  /// Nulo: su siguiente nómina.
  final DiaDeNegocio? empiezaEn;

  bool get _prestamo => clase == ClaseDeDescuento.prestamo;

  /// **Lo que no aplica a su clase no se manda**, aunque se hubiera elegido antes.
  Map<String, Object?> get enJson => {
    'employeeId': empleadoId,
    'kind': clase.codigo,
    if (!_prestamo)
      if (categoria case final c?) 'category': c.codigo,
    if (_limpio(concepto) case final c?) 'concept': c,
    'amountMinor': importeMenores,
    'deliveredOn': entregado.enTexto,
    if (_prestamo) ...{
      if (cuentaId case final c?) 'accountId': c,
      if (forma case final f?) 'form': f.codigo,
    },
    'installments': pagos,
    if (empiezaEn case final e?) 'startsOn': e.enTexto,
  };
}

/// Corregir: todo como debe quedar, menos la persona, la clase y el plan.
class CorreccionDeDescuento {
  const CorreccionDeDescuento({
    required this.clase,
    required this.importeMenores,
    required this.entregado,
    this.categoria,
    this.concepto,
    this.cuentaId,
    this.forma,
  });

  final ClaseDeDescuento clase;
  final CategoriaDeCobro? categoria;
  final String? concepto;
  final int importeMenores;
  final DiaDeNegocio entregado;
  final String? cuentaId;
  final FormaDeDescuento? forma;

  bool get _prestamo => clase == ClaseDeDescuento.prestamo;

  Map<String, Object?> get enJson => {
    if (!_prestamo)
      if (categoria case final c?) 'category': c.codigo,
    if (_limpio(concepto) case final c?) 'concept': c,
    'amountMinor': importeMenores,
    'deliveredOn': entregado.enTexto,
    if (_prestamo) ...{
      if (cuentaId case final c?) 'accountId': c,
      if (forma case final f?) 'form': f.codigo,
    },
  };
}

/// Un abono fuera de nómina. Al corregirlo, el importe no se manda: no cambia.
class AbonoPorGuardar {
  const AbonoPorGuardar({
    required this.pagadoEl,
    required this.forma,
    required this.cuentaId,
    this.importeMenores,
    this.notas,
  });

  final int? importeMenores;
  final DiaDeNegocio pagadoEl;
  final FormaDeDescuento forma;
  final String cuentaId;
  final String? notas;

  Map<String, Object?> get enJson => {
    if (importeMenores case final i?) 'amountMinor': i,
    'paidOn': pagadoEl.enTexto,
    'form': forma.codigo,
    'accountId': cuentaId,
    if (_limpio(notas) case final n?) 'notes': n,
  };
}

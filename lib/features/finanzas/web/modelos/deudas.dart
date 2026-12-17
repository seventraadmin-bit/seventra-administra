/// **Deudas y crédito** (Finanzas 2): cuánto se debe, a quién y cuándo toca pagar.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'finanzas.dart';
import 'pago.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

DiaDeNegocio? _diaONada(Object? json) => DiaDeNegocio.deTexto(json as String?);

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  for (final x in json as List) leer(x as Map<String, dynamic>),
];

T? _siViene<T>(Object? json, T Function(Map<String, dynamic>) leer) =>
    json is Map<String, dynamic> ? leer(json) : null;

// ===========================================================================
// Las listas cerradas
// ===========================================================================

enum TipoDeDeuda {
  tarjeta('tarjeta', 'Tarjeta', 'Tarjeta de crédito', 'la tarjeta'),
  prestamo('prestamo', 'Préstamo', 'Préstamo', 'el préstamo'),
  financiamiento('financiamiento', 'Financiamiento', 'Financiamiento', 'el financiamiento'),
  otro('otro', 'Otro adeudo', 'Otro adeudo', 'el adeudo');

  const TipoDeDeuda(this.codigo, this.nombre, this.completo, this.conArticulo);

  static TipoDeDeuda deCodigo(String codigo) =>
      values.firstWhere((t) => t.codigo == codigo, orElse: () => otro);

  final String codigo;
  final String nombre;

  /// Al elegir cuál se va a registrar.
  final String completo;

  final String conArticulo;

  bool get esTarjeta => this == tarjeta;
}

/// Lo calcula el servidor. **Una tarjeta nunca se liquida**: en cero sigue activa.
enum EstadoDeDeuda {
  activa('activa', 'Activas'),
  liquidada('liquidada', 'Liquidadas'),
  cancelada('cancelada', 'Canceladas');

  const EstadoDeDeuda(this.codigo, this.pestana);

  static EstadoDeDeuda deCodigo(String codigo) => values.firstWhere((e) => e.codigo == codigo);

  final String codigo;
  final String pestana;
}

enum FrecuenciaDePago {
  semanal('semanal', 'Cada semana'),
  quincenal('quincenal', 'Cada quincena'),
  mensual('mensual', 'Cada mes'),
  anual('anual', 'Cada año');

  const FrecuenciaDePago(this.codigo, this.nombre);

  static FrecuenciaDePago? deCodigo(String? codigo) =>
      values.where((f) => f.codigo == codigo).firstOrNull;

  final String codigo;
  final String nombre;
}

/// Hasta cuándo se paga una tarjeta.
enum ReglaDeLimite {
  diaFijo('dia_fijo', 'Un día fijo del mes'),
  diasDespues('dias_despues', 'Unos días después del corte');

  const ReglaDeLimite(this.codigo, this.nombre);

  static ReglaDeLimite deCodigo(String codigo) => values.firstWhere((r) => r.codigo == codigo);

  final String codigo;
  final String nombre;
}

enum ClaseDeTasa {
  fija('fija', 'Fija'),
  variable('variable', 'Variable');

  const ClaseDeTasa(this.codigo, this.nombre);

  static ClaseDeTasa deCodigo(String codigo) => values.firstWhere((t) => t.codigo == codigo);

  final String codigo;
  final String nombre;
}

enum PorQueSeCancela {
  perdonada(
    'perdonada',
    'Ya no se va a pagar',
    'Lo que falta se da por perdonado. No sale dinero y su historia se queda.',
  ),
  error(
    'error',
    'Se registró por error',
    'Nunca existió. Si su dinero había entrado a una cuenta, deja de contar.',
  );

  const PorQueSeCancela(this.codigo, this.nombre, this.explicacion);

  final String codigo;
  final String nombre;
  final String explicacion;
}

// ===========================================================================
// La deuda
// ===========================================================================

class DatosDeTarjeta {
  const DatosDeTarjeta({
    required this.ultimosCuatro,
    required this.limiteMenores,
    required this.diaDeCorte,
    required this.regla,
    required this.dias,
    required this.pagoDelMesHecho,
  });

  factory DatosDeTarjeta.deJson(Map<String, dynamic> json) => DatosDeTarjeta(
    ultimosCuatro: json['lastFour'] as String?,
    limiteMenores: json['creditLimitMinor'] as int,
    diaDeCorte: json['cutDay'] as int,
    regla: ReglaDeLimite.deCodigo(json['dueRule'] as String),
    dias: json['dueDays'] as int,
    pagoDelMesHecho: json['firstPaid'] as bool,
  );

  final String? ultimosCuatro;
  final int limiteMenores;
  final int diaDeCorte;
  final ReglaDeLimite regla;

  /// El día del mes, o cuántos días después del corte.
  final int dias;

  /// Al registrarla, el pago de ese mes ya estaba hecho.
  final bool pagoDelMesHecho;
}

/// Sin [frecuencia] es un solo pago, en [ultimo].
typedef PlanDePagos = ({
  FrecuenciaDePago? frecuencia,
  int? cadaUnoMenores,
  DiaDeNegocio? primero,
  DiaDeNegocio? ultimo,
});

/// [porciento] es la tasa anual si es fija; los puntos sobre [referencia] si es variable.
typedef TasaDeDeuda = ({ClaseDeTasa clase, num porciento, String? referencia, bool masIva});

typedef CatDeDeuda = ({num porciento, bool conIva});

/// `45`, `78.4`: sin ceros de más.
String numeroEnTexto(num n) =>
    n == n.truncate() ? n.truncate().toString() : n.toString();

class Deuda {
  const Deuda({
    required this.id,
    required this.version,
    required this.folio,
    required this.tipo,
    required this.nombre,
    required this.aQuien,
    required this.moneda,
    required this.debiaMenores,
    required this.desde,
    required this.originalMenores,
    required this.empezo,
    required this.entroA,
    required this.tarjeta,
    required this.plan,
    required this.tasa,
    required this.cat,
    required this.referencia,
    required this.observaciones,
    required this.saldoMenores,
    required this.canceladaPorError,
    required this.cancelacion,
    required this.estado,
    required this.disponibleMenores,
  });

  factory Deuda.deJson(Map<String, dynamic> json) => Deuda(
    id: json['id'] as String,
    version: json['version'] as int,
    folio: json['code'] as String,
    tipo: TipoDeDeuda.deCodigo(json['kind'] as String),
    nombre: json['name'] as String,
    aQuien: json['creditor'] as String?,
    moneda: json['currency'] as String,
    debiaMenores: json['openingMinor'] as int,
    desde: _dia(json['openingOn']),
    originalMenores: json['originalMinor'] as int?,
    empezo: _diaONada(json['originatedOn']),
    entroA: _siViene(json['receivedAccount'], CuentaCorta.deJson),
    tarjeta: _siViene(json['card'], DatosDeTarjeta.deJson),
    plan: _siViene(
      json['plan'],
      (p) => (
        frecuencia: FrecuenciaDePago.deCodigo(p['frequency'] as String?),
        cadaUnoMenores: p['installmentMinor'] as int?,
        primero: _diaONada(p['firstDueOn']),
        ultimo: _diaONada(p['lastDueOn']),
      ),
    ),
    tasa: _siViene(
      json['rate'],
      (t) => (
        clase: ClaseDeTasa.deCodigo(t['kind'] as String),
        porciento: t['percent'] as num,
        referencia: t['reference'] as String?,
        masIva: t['plusVat'] as bool,
      ),
    ),
    cat: _siViene(
      json['cat'],
      (c) => (porciento: c['percent'] as num, conIva: c['withVat'] as bool),
    ),
    referencia: json['reference'] as String?,
    observaciones: json['notes'] as String?,
    saldoMenores: json['balanceMinor'] as int,
    canceladaPorError: json['cancelKind'] == 'error',
    cancelacion: CancelacionDePago.deJson(json['cancellation']),
    estado: EstadoDeDeuda.deCodigo(json['status'] as String),
    disponibleMenores: json['availableMinor'] as int?,
  );

  final String id;
  final int version;
  final String folio;
  final TipoDeDeuda tipo;
  final String nombre;

  /// En una tarjeta, su banco.
  final String? aQuien;

  final String moneda;

  /// Cuánto se debía al registrarla, en [desde].
  final int debiaMenores;
  final DiaDeNegocio desde;

  /// Por cuánto fue. Nulo en una tarjeta.
  final int? originalMenores;
  final DiaDeNegocio? empezo;

  /// A qué cuenta entró su dinero. Nula si no pasó por ninguna.
  final CuentaCorta? entroA;

  /// Nula si no es una tarjeta.
  final DatosDeTarjeta? tarjeta;

  final PlanDePagos? plan;
  final TasaDeDeuda? tasa;
  final CatDeDeuda? cat;
  final String? referencia;
  final String? observaciones;

  /// **Lo que se debe hoy.** Lo calcula el servidor.
  final int saldoMenores;

  final bool canceladaPorError;
  final CancelacionDePago? cancelacion;
  final EstadoDeDeuda estado;

  /// Cuánto se le puede cargar a una tarjeta. **No es dinero propio.**
  final int? disponibleMenores;

  bool get esTarjeta => tarjeta != null;
  bool get activa => estado == EstadoDeDeuda.activa;

  int get pagadoMenores => (originalMenores ?? 0) - saldoMenores;

  /// De 0 a 1: cuánto se usa del límite, o cuánto se lleva pagado.
  double get avance {
    final (parte, todo) = switch (tarjeta) {
      final t? => (saldoMenores, t.limiteMenores),
      null => (pagadoMenores, originalMenores ?? 0),
    };

    return todo <= 0 ? 0 : (parte / todo).clamp(0, 1).toDouble();
  }

  /// «16 %». **Nunca dice 100 si todavía falta, ni 0 si ya hay algo.**
  String get avanceEnTexto {
    final exacto = avance * 100;
    final redondo = exacto.round();

    return '${exacto > 0 && redondo == 0
        ? 1
        : exacto < 100 && redondo == 100
        ? 99
        : redondo} %';
  }

  /// «Tarjeta · BBVA · termina en 7734».
  String get detalle => [
    tipo.nombre,
    aQuien,
    if (tarjeta?.ultimosCuatro case final u?) 'termina en $u',
  ].nonNulls.join(' · ');

  /// «36 % anual», o «TIIE 28 días + 45 puntos + IVA».
  String? get tasaEnTexto => switch (tasa) {
    null => null,
    final t =>
      (t.clase == ClaseDeTasa.fija
              ? '${numeroEnTexto(t.porciento)} % anual'
              : '${t.referencia} + ${numeroEnTexto(t.porciento)} puntos') +
          (t.masIva ? ' + IVA' : ''),
  };

  String? get catEnTexto => switch (cat) {
    null => null,
    final c => '${numeroEnTexto(c.porciento)} % ${c.conIva ? 'con' : 'sin'} IVA',
  };
}

/// Cuándo toca pagar. Lo calcula el servidor de los pagos vigentes.
class CalendarioDeDeuda {
  const CalendarioDeDeuda({
    required this.corte,
    required this.limite,
    required this.sigueMenores,
    required this.atrasada,
    required this.ultimoPagado,
  });

  factory CalendarioDeDeuda.deJson(Map<String, dynamic> json) => CalendarioDeDeuda(
    corte: _diaONada(json['nextCutOn']),
    limite: _diaONada(json['nextDueOn']),
    sigueMenores: (json['next'] as Map<String, dynamic>?)?['amountMinor'] as int?,
    atrasada: json['overdue'] as bool,
    ultimoPagado: _siViene(
      json['lastPaid'],
      (p) => (vencia: _dia(p['dueOn']), pagado: _dia(p['paidOn'])),
    ),
  );

  /// El próximo corte. Sólo en una tarjeta.
  final DiaDeNegocio? corte;

  /// Hasta cuándo se paga, aunque hoy no se deba nada. Nulo si no hay fecha.
  final DiaDeNegocio? limite;

  /// Lo que sigue por pagar. Nulo si no se debe o si no hay fecha.
  final int? sigueMenores;

  /// Ya se pasó su fecha.
  final bool atrasada;

  final ({DiaDeNegocio vencia, DiaDeNegocio pagado})? ultimoPagado;
}

typedef DeudaConCalendario = ({Deuda deuda, CalendarioDeDeuda calendario});

typedef PorPagar = ({
  String deudaId,
  String nombre,
  TipoDeDeuda tipo,
  DiaDeNegocio dia,
  int menores,
  bool atrasado,
});

/// Lo que se debe en una moneda. Las monedas no se suman entre sí.
class TotalDeDeudas {
  const TotalDeDeudas({
    required this.moneda,
    required this.activas,
    required this.debeMenores,
    required this.tarjetas,
    required this.disponibleMenores,
    required this.porPagarMenores,
    required this.porPagar,
  });

  factory TotalDeDeudas.deJson(Map<String, dynamic> json) => TotalDeDeudas(
    moneda: json['currency'] as String,
    activas: json['activeCount'] as int,
    debeMenores: json['owedMinor'] as int,
    tarjetas: json['cardCount'] as int,
    disponibleMenores: json['availableCreditMinor'] as int,
    porPagarMenores: json['upcomingMinor'] as int,
    porPagar: _lista(
      json['upcoming'],
      (p) => (
        deudaId: p['debtId'] as String,
        nombre: p['name'] as String,
        tipo: TipoDeDeuda.deCodigo(p['kind'] as String),
        dia: _dia(p['dueOn']),
        menores: p['amountMinor'] as int,
        atrasado: p['overdue'] as bool,
      ),
    ),
  );

  final String moneda;
  final int activas;
  final int debeMenores;
  final int tarjetas;
  final int disponibleMenores;

  /// Lo atrasado y lo de los próximos 30 días.
  final int porPagarMenores;
  final List<PorPagar> porPagar;
}

class DeudasDeLaEmpresa {
  const DeudasDeLaEmpresa({required this.totales, required this.deudas});

  factory DeudasDeLaEmpresa.deJson(Map<String, dynamic> json) => DeudasDeLaEmpresa(
    totales: _lista(json['totals'], TotalDeDeudas.deJson),
    deudas: _lista(json['debts'], _conCalendario),
  );

  static DeudaConCalendario _conCalendario(Map<String, dynamic> json) => (
    deuda: Deuda.deJson(json['debt'] as Map<String, dynamic>),
    calendario: CalendarioDeDeuda.deJson(json['calendar'] as Map<String, dynamic>),
  );

  final List<TotalDeDeudas> totales;

  /// Todas, también las liquidadas y las canceladas.
  final List<DeudaConCalendario> deudas;

  /// Los pesos, que siempre se dicen aunque no se deba nada.
  TotalDeDeudas get enPesos =>
      totales.where((t) => t.moneda == 'MXN').firstOrNull ??
      const TotalDeDeudas(
        moneda: 'MXN',
        activas: 0,
        debeMenores: 0,
        tarjetas: 0,
        disponibleMenores: 0,
        porPagarMenores: 0,
        porPagar: [],
      );

  Iterable<TotalDeDeudas> get enOtras => totales.where((t) => t.moneda != 'MXN');
}

/// Lo que le pasó a una deuda: un gasto con la tarjeta, unos intereses o un pago.
class LineaDeDeuda {
  const LineaDeDeuda({
    required this.movimiento,
    required this.cambioMenores,
    required this.quedoMenores,
  });

  factory LineaDeDeuda.deJson(Map<String, dynamic> json) => LineaDeDeuda(
    movimiento: Movimiento.deJson(json['movement'] as Map<String, dynamic>),
    cambioMenores: json['changeMinor'] as int,
    quedoMenores: json['balanceMinor'] as int?,
  );

  final Movimiento movimiento;

  /// **Con signo**: un pago baja lo que se debe, sin contar sus intereses.
  final int cambioMenores;

  /// Nulo en uno cancelado: no cambió nada.
  final int? quedoMenores;
}

class DetalleDeDeuda {
  const DetalleDeDeuda({
    required this.deuda,
    required this.calendario,
    required this.interesesDelAnioMenores,
    required this.movimientos,
    required this.cancelados,
  });

  factory DetalleDeDeuda.deJson(Map<String, dynamic> json) => DetalleDeDeuda(
    deuda: Deuda.deJson(json['debt'] as Map<String, dynamic>),
    calendario: CalendarioDeDeuda.deJson(json['calendar'] as Map<String, dynamic>),
    interesesDelAnioMenores: json['interestThisYearMinor'] as int,
    movimientos: _lista(json['movements'], LineaDeDeuda.deJson),
    cancelados: _lista(json['cancelled'], LineaDeDeuda.deJson),
  );

  final Deuda deuda;
  final CalendarioDeDeuda calendario;
  final int interesesDelAnioMenores;

  /// Lo último primero.
  final List<LineaDeDeuda> movimientos;
  final List<LineaDeDeuda> cancelados;
}

// ===========================================================================
// Como se captura
// ===========================================================================

/// Lo que se puede corregir después. **Viaja completo**, como debe quedar.
class DatosDeDeuda {
  const DatosDeDeuda({
    required this.nombre,
    this.aQuien,
    this.empezo,
    this.tarjeta,
    this.plan,
    this.tasa,
    this.cat,
    this.referencia,
    this.observaciones,
  });

  final String nombre;
  final String? aQuien;
  final DiaDeNegocio? empezo;
  final DatosDeTarjeta? tarjeta;
  final PlanDePagos? plan;
  final TasaDeDeuda? tasa;
  final CatDeDeuda? cat;
  final String? referencia;
  final String? observaciones;

  Map<String, Object?> get enJson => {
    'name': nombre,
    'creditor': aQuien,
    if (tarjeta case final t?) ...{
      'lastFour': t.ultimosCuatro,
      'creditLimitMinor': t.limiteMenores,
      'cutDay': t.diaDeCorte,
      'dueRule': t.regla.codigo,
      'dueDays': t.dias,
      'firstPaid': t.pagoDelMesHecho,
    } else ...{
      'originatedOn': empezo?.enTexto,
      'frequency': plan?.frecuencia?.codigo,
      'installmentMinor': plan?.cadaUnoMenores,
      'firstDueOn': plan?.primero?.enTexto,
      'lastDueOn': plan?.ultimo?.enTexto,
    },
    'rateKind': tasa?.clase.codigo,
    'ratePercent': tasa?.porciento,
    'rateReference': tasa?.referencia,
    'ratePlusVat': tasa?.masIva,
    'catPercent': cat?.porciento,
    'catWithVat': cat?.conIva,
    'reference': referencia,
    'notes': observaciones,
  };
}

/// Una deuda por registrar. Con qué empieza **no se cambia después**.
class NuevaDeuda {
  const NuevaDeuda({
    required this.tipo,
    required this.desde,
    required this.datos,
    this.moneda,
    this.esNueva,
    this.originalMenores,
    this.debeMenores,
    this.entroA,
  });

  final TipoDeDeuda tipo;
  final DiaDeNegocio desde;
  final DatosDeDeuda datos;

  /// Nula cuando la dice la cuenta a la que entró el dinero.
  final String? moneda;

  /// Se acaba de pedir, o ya se venía pagando. Nulo en una tarjeta.
  final bool? esNueva;

  final int? originalMenores;

  /// Cuánto se debe en [desde]. Nulo en una nueva: es su importe.
  final int? debeMenores;

  /// La cuenta que recibió el dinero de una nueva. Nula si no entró a ninguna.
  final String? entroA;

  Map<String, Object?> get enJson => {
    'kind': tipo.codigo,
    'currency': moneda,
    'isNew': esNueva,
    'originalMinor': originalMenores,
    'openingMinor': debeMenores,
    'openingOn': desde.enTexto,
    'receivedAccountId': entroA,
    'moneyNotReceived': esNueva == true && entroA == null,
    ...datos.enJson,
  };
}

/// Un pago, como se captura.
typedef DatosDePagoDeDeuda = ({
  String cuentaId,
  int importeMenores,

  /// Cuánto de ese importe se fue en intereses. Cero si no se sabe o si es una tarjeta.
  int interesesMenores,
  DiaDeNegocio fecha,
  FormaDePago forma,
  String? referencia,
  String? observaciones,
});

/// Lo que el banco le cargó a una tarjeta.
typedef DatosDeIntereses = ({
  String concepto,
  int importeMenores,
  DiaDeNegocio fecha,
  String? observaciones,
});

// ===========================================================================
// Las fechas de una tarjeta, antes de guardarla
// ===========================================================================

/// El día de ese mes, o el último si ese mes no lo tiene.
DiaDeNegocio _elDia(int anio, int mes, int dia) {
  final primero = DiaDeNegocio.deFechaLocal(DateTime(anio, mes));
  final ultimo = DiaDeNegocio.deFechaLocal(DateTime(anio, mes + 1)).masDias(-1).dia;

  return DiaDeNegocio(primero.anio, primero.mes, dia > ultimo ? ultimo : dia);
}

/// **El próximo corte y hasta cuándo se paga**, para enseñarlos mientras se captura. Con la
/// tarjeta guardada los dice el servidor, que sí sabe qué ya se pagó.
({DiaDeNegocio corte, DiaDeNegocio limite}) proximasFechasDeTarjeta({
  required int diaDeCorte,
  required ReglaDeLimite regla,
  required int dias,
  required DiaDeNegocio hoy,
}) {
  final deEsteMes = _elDia(hoy.anio, hoy.mes, diaDeCorte);
  final corte = deEsteMes.diasDesde(hoy) >= 0
      ? deEsteMes
      : _elDia(hoy.anio, hoy.mes + 1, diaDeCorte);

  return (corte: corte, limite: _limiteDePago(corte, regla, dias));
}

/// **El pago del corte anterior** al día en que se empieza a llevar la tarjeta, si todavía no
/// vencía ese día: es el que «Ya hice el pago…» pregunta. Nulo si ya había vencido, y entonces no
/// se pregunta. La misma regla que el servidor.
DiaDeNegocio? pagoDelCorteDeAntes({
  required int diaDeCorte,
  required ReglaDeLimite regla,
  required int dias,
  required DiaDeNegocio desde,
}) {
  final primero = proximasFechasDeTarjeta(diaDeCorte: diaDeCorte, regla: regla, dias: dias, hoy: desde);
  final limite = _limiteDePago(_elDia(primero.corte.anio, primero.corte.mes - 1, diaDeCorte), regla, dias);

  return limite.diasDesde(desde) >= 0 ? limite : null;
}

DiaDeNegocio _limiteDePago(DiaDeNegocio corte, ReglaDeLimite regla, int dias) {
  if (regla == ReglaDeLimite.diasDespues) return corte.masDias(dias);

  final elMismoMes = _elDia(corte.anio, corte.mes, dias);

  return elMismoMes.diasDesde(corte) > 0 ? elMismoMes : _elDia(corte.anio, corte.mes + 1, dias);
}

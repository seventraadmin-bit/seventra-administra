/// **NÓMINA 8A**: cómo paga cada empresa (sus calendarios), quién va en cada uno, la lista de
/// nóminas y generar una. Lo que contesta el motor en `/payroll`.
///
/// Ninguna regla viene fija: cada empresa elige cada cuánto paga, el corte, el día de pago,
/// cómo se reparte el sueldo y qué bonos da (dueño, 18-dic-2026).
library;

import '../../../../core/fechas/dia_de_negocio.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

DiaDeNegocio? _diaONada(Object? json) => json is String ? DiaDeNegocio.deTexto(json) : null;

int _entero(Object? json) => (json as num?)?.toInt() ?? 0;

int? _enteroONada(Object? json) => (json as num?)?.toInt();

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  if (json is List)
    for (final x in json)
      if (x is Map<String, dynamic>) leer(x),
];

/// Un código del motor que la web no conoce cae en el primero, que es el de siempre.
T _deCodigo<T extends Enum>(List<T> valores, String Function(T) codigo, Object? json) =>
    valores.firstWhere((v) => codigo(v) == json, orElse: () => valores.first);

// ===========================================================================
// Las reglas, con sus palabras
// ===========================================================================

enum FrecuenciaDeNomina {
  semanal('semanal', 'Semanal'),
  catorcenal('catorcenal', 'Catorcenal'),
  quincenal('quincenal', 'Quincenal'),
  mensual('mensual', 'Mensual');

  const FrecuenciaDeNomina(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static FrecuenciaDeNomina de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

enum ReglaDePago {
  diaDeLaSemana('dia_semana'),
  diasDespues('dias_despues'),
  diaDelMes('dia_del_mes');

  const ReglaDePago(this.codigo);

  final String codigo;

  static ReglaDePago de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

enum SiCaeEnFestivo {
  adelanta('adelanta', 'Se adelanta', 'al día hábil anterior'),
  recorre('recorre', 'Se recorre', 'al día hábil siguiente'),
  igual('igual', 'Se paga igual', 'ese mismo día');

  const SiCaeEnFestivo(this.codigo, this.titulo, this.detalle);

  final String codigo;
  final String titulo;
  final String detalle;

  static SiCaeEnFestivo de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

enum DiaDeSueldo {
  treinta('treinta', 'Mensual ÷ 30', 'El más usado'),
  treintaPuntoCuatro('treinta_punto_cuatro', 'Mensual ÷ 30.4', 'Promedio del año'),
  diasDelMes('dias_del_mes', 'Mensual ÷ días del mes', '28 a 31');

  const DiaDeSueldo(this.codigo, this.titulo, this.detalle);

  final String codigo;
  final String titulo;
  final String detalle;

  static DiaDeSueldo de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

enum PeriodoCompleto {
  diasDelPeriodo('dias_del_periodo', 'Los días del periodo', 'Semana: 7 días · catorcena: 14'),
  parteFija('parte_fija', 'Una parte fija del mes', 'Semana: el mes ÷ 4.33 · quincena: la mitad');

  const PeriodoCompleto(this.codigo, this.titulo, this.detalle);

  final String codigo;
  final String titulo;
  final String detalle;

  static PeriodoCompleto de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

enum DescuentoPorFalta {
  dia('dia', 'Se descuenta su día', '1 falta = 1 día de sueldo'),
  diaYSeptimo('dia_y_septimo', 'Su día y la parte del descanso', '1 falta = 1 día + 1/6 del séptimo día');

  const DescuentoPorFalta(this.codigo, this.titulo, this.detalle);

  final String codigo;
  final String titulo;
  final String detalle;

  static DescuentoPorFalta de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

enum CuandoSePagaElBono {
  cadaPago('cada_pago', 'En cada pago'),
  cadaPagoProporcional('cada_pago_proporcional', 'En cada pago, la parte que toca'),
  ultimoPagoDelMes('ultimo_pago_mes', 'En el último pago del mes'),
  primerPagoDelMes('primer_pago_mes', 'En el primer pago del mes'),
  soloAMano('manual', 'Sólo a mano');

  const CuandoSePagaElBono(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static CuandoSePagaElBono de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

enum BonoConFaltas {
  noSePierde('no_se_pierde', 'No se pierde'),
  conUna('pierde_1', 'Se pierde con 1 falta'),
  conDos('pierde_2', 'Se pierde con 2 o más'),
  descuentaDias('descuenta_dias', 'Se descuenta la parte de cada día');

  const BonoConFaltas(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static BonoConFaltas de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

/// A quién se le pone el calendario solo al darlo de alta.
enum CalendarioPorDefecto {
  ninguno(null, 'A nadie', 'se asigna a mano'),
  servicio('servicio', 'A quien entra a un servicio', 'el personal de campo'),
  sucursal('sucursal', 'A quien entra a una sucursal', 'la oficina');

  const CalendarioPorDefecto(this.codigo, this.titulo, this.detalle);

  final String? codigo;
  final String titulo;
  final String detalle;

  static CalendarioPorDefecto de(Object? json) => _deCodigo(values, (v) => v.codigo ?? '', json ?? '');
}

enum EstadoDeNomina {
  borrador('borrador', 'Borrador'),
  cerrada('cerrada', 'Cerrada'),
  pagada('pagada', 'Pagada'),
  cancelada('cancelada', 'Cancelada');

  const EstadoDeNomina(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDeNomina de(Object? json) => _deCodigo(values, (v) => v.codigo, json);
}

const _diasDeLaSemana = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// `lunes` es el 1 y `domingo` el 7, como en el motor.
String diaDeLaSemana(int iso) => _diasDeLaSemana[(iso - 1) % 7];

// ===========================================================================
// Un calendario
// ===========================================================================

class BonoDeCalendario {
  const BonoDeCalendario({
    required this.acordado,
    required this.nombre,
    required this.montoMenores,
    required this.cuando,
    required this.conFaltas,
  });

  factory BonoDeCalendario.deJson(Map<String, dynamic> j) => BonoDeCalendario(
    acordado: j['kind'] == 'acordado',
    nombre: j['name'] as String? ?? '',
    montoMenores: _enteroONada(j['amountMinor']),
    cuando: CuandoSePagaElBono.de(j['when']),
    conFaltas: BonoConFaltas.de(j['absences']),
  );

  /// El acordado toma el monto del expediente de cada persona; los demás, [montoMenores].
  final bool acordado;
  final String nombre;
  final int? montoMenores;
  final CuandoSePagaElBono cuando;
  final BonoConFaltas conFaltas;

  Map<String, Object?> get enJson => {
    'kind': acordado ? 'acordado' : 'fijo',
    'name': nombre.trim(),
    if (!acordado) 'amountMinor': montoMenores,
    'when': cuando.codigo,
    'absences': conFaltas.codigo,
  };
}

/// Un periodo y su día de pago. [aviso] dice por qué se movió: «el viernes 25 es festivo».
class PeriodoDeNomina {
  const PeriodoDeNomina({
    required this.inicio,
    required this.fin,
    required this.pago,
    this.aviso,
    this.folio,
    this.estado,
  });

  factory PeriodoDeNomina.deJson(Map<String, dynamic> j) => PeriodoDeNomina(
    inicio: _dia(j['start']),
    fin: _dia(j['end']),
    pago: _dia(j['payDate']),
    aviso: j['notice'] as String?,
    folio: j['payrollCode'] as String?,
    estado: j['payrollStatus'] == null ? null : EstadoDeNomina.de(j['payrollStatus']),
  );

  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final DiaDeNegocio pago;
  final String? aviso;

  /// Sólo en los periodos para generar: la nómina que ya tiene, si tiene.
  final String? folio;
  final EstadoDeNomina? estado;

  int get dias => fin.diasDesde(inicio) + 1;

  /// Si su nómina ya existe (y no está cancelada).
  bool get yaTieneNomina => folio != null && estado != EstadoDeNomina.cancelada;
}

class CalendarioDeNomina {
  const CalendarioDeNomina({
    required this.id,
    required this.version,
    required this.reglas,
    required this.personas,
    required this.proximos,
    required this.cancelado,
    this.motivoDeCancelacion,
  });

  factory CalendarioDeNomina.deJson(Map<String, dynamic> j) => CalendarioDeNomina(
    id: j['id'] as String,
    version: _entero(j['version']),
    reglas: ReglasDeCalendario.deJson(j),
    personas: _entero(j['people']),
    proximos: _lista(j['nextPeriods'], PeriodoDeNomina.deJson),
    cancelado: j['cancellation'] != null,
    motivoDeCancelacion: (j['cancellation'] as Map<String, dynamic>?)?['reason'] as String?,
  );

  final String id;
  final int version;
  final ReglasDeCalendario reglas;
  final int personas;
  final List<PeriodoDeNomina> proximos;
  final bool cancelado;
  final String? motivoDeCancelacion;

  String get nombre => reglas.nombre;
  FrecuenciaDeNomina get frecuencia => reglas.frecuencia;
}

/// Todo lo que se captura de un calendario: lo que se manda al crearlo o corregirlo.
class ReglasDeCalendario {
  const ReglasDeCalendario({
    required this.nombre,
    required this.frecuencia,
    required this.primerPeriodo,
    required this.reglaDePago,
    required this.siCaeEnFestivo,
    this.inicioDeSemana,
    this.diaDePago,
    this.semanaDePago,
    this.diasDespues,
    this.diaDelMes,
    this.mesDePago,
    this.segundoDiaDelMes,
    this.segundoMesDePago,
    this.diaDeSueldo = DiaDeSueldo.treinta,
    this.periodoCompleto = PeriodoCompleto.diasDelPeriodo,
    this.descuentoPorFalta = DescuentoPorFalta.dia,
    this.porDefecto = CalendarioPorDefecto.ninguno,
    this.bonos = const [],
  });

  factory ReglasDeCalendario.deJson(Map<String, dynamic> j) => ReglasDeCalendario(
    nombre: j['name'] as String? ?? '',
    frecuencia: FrecuenciaDeNomina.de(j['frequency']),
    primerPeriodo: _dia(j['firstPeriodStart']),
    reglaDePago: ReglaDePago.de(j['payRule']),
    siCaeEnFestivo: SiCaeEnFestivo.de(j['holidayRule']),
    inicioDeSemana: _enteroONada(j['weekStart']),
    diaDePago: _enteroONada(j['payWeekday']),
    semanaDePago: _enteroONada(j['payWeekOffset']),
    diasDespues: _enteroONada(j['payDaysAfter']),
    diaDelMes: _enteroONada(j['payDay']),
    mesDePago: _enteroONada(j['payMonthOffset']),
    segundoDiaDelMes: _enteroONada(j['secondPayDay']),
    segundoMesDePago: _enteroONada(j['secondPayMonthOffset']),
    diaDeSueldo: DiaDeSueldo.de(j['dayDivisor']),
    periodoCompleto: PeriodoCompleto.de(j['fullPeriod']),
    descuentoPorFalta: DescuentoPorFalta.de(j['absenceRule']),
    porDefecto: CalendarioPorDefecto.de(j['defaultFor']),
    bonos: _lista(j['bonuses'], BonoDeCalendario.deJson),
  );

  final String nombre;
  final FrecuenciaDeNomina frecuencia;
  final DiaDeNegocio primerPeriodo;
  final ReglaDePago reglaDePago;
  final SiCaeEnFestivo siCaeEnFestivo;

  /// Semanal: el día que empieza la semana (1 lunes … 7 domingo).
  final int? inicioDeSemana;

  /// Semanal con día de la semana: qué día se paga, y de qué semana (0 la misma, 1 la siguiente).
  final int? diaDePago;
  final int? semanaDePago;

  /// Con «días después del corte».
  final int? diasDespues;

  /// Quincenal y mensual con día del mes (31 es el último), y si es del mes siguiente (1).
  final int? diaDelMes;
  final int? mesDePago;
  final int? segundoDiaDelMes;
  final int? segundoMesDePago;

  final DiaDeSueldo diaDeSueldo;
  final PeriodoCompleto periodoCompleto;
  final DescuentoPorFalta descuentoPorFalta;
  final CalendarioPorDefecto porDefecto;
  final List<BonoDeCalendario> bonos;

  BonoDeCalendario? get bonoAcordado => bonos.where((b) => b.acordado).firstOrNull;

  Iterable<BonoDeCalendario> get otrosBonos => bonos.where((b) => !b.acordado);

  Map<String, Object?> get enJson => {
    'name': nombre.trim(),
    'frequency': frecuencia.codigo,
    'firstPeriodStart': primerPeriodo.enTexto,
    'payRule': reglaDePago.codigo,
    'holidayRule': siCaeEnFestivo.codigo,
    'weekStart': inicioDeSemana,
    'payWeekday': diaDePago,
    'payWeekOffset': semanaDePago,
    'payDaysAfter': diasDespues,
    'payDay': diaDelMes,
    'payMonthOffset': mesDePago,
    'secondPayDay': segundoDiaDelMes,
    'secondPayMonthOffset': segundoMesDePago,
    'dayDivisor': diaDeSueldo.codigo,
    'fullPeriod': periodoCompleto.codigo,
    'absenceRule': descuentoPorFalta.codigo,
    'defaultFor': porDefecto.codigo,
    'bonuses': [for (final b in bonos) b.enJson],
  };

  // --- En palabras, para la tarjeta del calendario -------------------------

  /// «De lunes a domingo», «Del 1 al 15 y del 16 al fin de mes».
  String get corteEnPalabras => switch (frecuencia) {
    FrecuenciaDeNomina.semanal =>
      'De ${diaDeLaSemana(inicioDeSemana ?? 1)} a ${diaDeLaSemana((inicioDeSemana ?? 1) + 6)}',
    FrecuenciaDeNomina.catorcenal => 'Cada 14 días desde el ${diaYMes(primerPeriodo)}',
    FrecuenciaDeNomina.quincenal => 'Del 1 al 15 y del 16 al fin de mes',
    FrecuenciaDeNomina.mensual => 'Del 1 al último día del mes',
  };

  /// «El viernes siguiente», «El 20 y el 5 del mes siguiente», «3 días después del corte».
  String get pagoEnPalabras => switch (reglaDePago) {
    ReglaDePago.diaDeLaSemana => switch (semanaDePago ?? 1) {
      0 => 'El ${diaDeLaSemana(diaDePago ?? 5)} de esa semana',
      1 => 'El ${diaDeLaSemana(diaDePago ?? 5)} siguiente',
      _ => 'El ${diaDeLaSemana(diaDePago ?? 5)} de la semana de después',
    },
    ReglaDePago.diasDespues => switch (diasDespues ?? 0) {
      0 => 'El mismo día del corte',
      1 => '1 día después del corte',
      final n => '$n días después del corte',
    },
    ReglaDePago.diaDelMes => frecuencia == FrecuenciaDeNomina.quincenal
        ? 'El ${_diaDelMes(diaDelMes, mesDePago)} y el ${_diaDelMes(segundoDiaDelMes, segundoMesDePago)}'
        : 'El ${_diaDelMes(diaDelMes, mesDePago)}',
  };

  static String _diaDelMes(int? dia, int? mes) {
    final cual = (dia ?? 31) >= 31 ? 'último día' : '${dia ?? 1}';
    return switch ((cual, mes ?? 0)) {
      (_, 1) => '$cual del mes siguiente',
      ('último día', _) => 'último día del mes',
      _ => cual,
    };
  }

  /// «Mensual ÷ 30 · la quincena completa vale 15 días».
  String get sueldoEnPalabras {
    final completo = switch ((periodoCompleto, frecuencia)) {
      (PeriodoCompleto.parteFija, FrecuenciaDeNomina.quincenal) => ' · la quincena completa es la mitad del mes',
      (PeriodoCompleto.parteFija, FrecuenciaDeNomina.semanal) => ' · la semana completa es el mes ÷ 4.33',
      (PeriodoCompleto.parteFija, FrecuenciaDeNomina.catorcenal) => ' · la catorcena completa es el mes ÷ 2.17',
      (PeriodoCompleto.parteFija, FrecuenciaDeNomina.mensual) => ' · el mes completo es el sueldo',
      _ => '',
    };
    return '${diaDeSueldo.titulo}$completo';
  }
}

String diaYMes(DiaDeNegocio d) =>
    '${d.dia}/${const ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'][d.mes - 1]}';

/// «Cómo pagas»: los calendarios y cuántas personas activas no van en ninguno.
class ComoPagas {
  const ComoPagas({required this.calendarios, required this.sinCalendario});

  factory ComoPagas.deJson(Map<String, dynamic> j) => ComoPagas(
    calendarios: _lista(j['calendars'], CalendarioDeNomina.deJson),
    sinCalendario: _entero(j['withoutCalendar']),
  );

  final List<CalendarioDeNomina> calendarios;
  final int sinCalendario;
}

// ===========================================================================
// Quién va en cada calendario
// ===========================================================================

class PersonaEnCalendario {
  const PersonaEnCalendario({
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    this.destino,
    this.cliente,
    this.tipoDeDestino,
    this.calendarioId,
    this.calendario,
    this.frecuencia,
    this.desde,
  });

  factory PersonaEnCalendario.deJson(Map<String, dynamic> j) => PersonaEnCalendario(
    empleadoId: j['employeeId'] as String,
    numero: _entero(j['number']),
    nombre: j['fullName'] as String? ?? '',
    destino: j['destination'] as String?,
    cliente: j['clientName'] as String?,
    tipoDeDestino: j['destinationKind'] as String?,
    calendarioId: j['calendarId'] as String?,
    calendario: j['calendarName'] as String?,
    frecuencia: j['calendarFrequency'] == null ? null : FrecuenciaDeNomina.de(j['calendarFrequency']),
    desde: _diaONada(j['since']),
  );

  final String empleadoId;
  final int numero;
  final String nombre;
  final String? destino;
  final String? cliente;

  /// `servicio` o `sucursal`; nulo si hoy no tiene asignación.
  final String? tipoDeDestino;
  final String? calendarioId;
  final String? calendario;
  final FrecuenciaDeNomina? frecuencia;
  final DiaDeNegocio? desde;
}

class CambioDeCalendario {
  const CambioDeCalendario({required this.empleadoId, required this.nombre, required this.desde});

  factory CambioDeCalendario.deJson(Map<String, dynamic> j) => CambioDeCalendario(
    empleadoId: j['employeeId'] as String,
    nombre: j['fullName'] as String? ?? '',
    desde: _dia(j['startsOn']),
  );

  final String empleadoId;
  final String nombre;

  /// Desde cuándo va en el nuevo: el día después de lo que ya se le generó.
  final DiaDeNegocio desde;

  static List<CambioDeCalendario> listaDeJson(Map<String, dynamic> j) =>
      _lista(j['changes'], CambioDeCalendario.deJson);
}

// ===========================================================================
// Las nóminas
// ===========================================================================

class BonoDelRenglon {
  const BonoDelRenglon({required this.nombre, required this.montoMenores, required this.acordado});

  factory BonoDelRenglon.deJson(Map<String, dynamic> j) => BonoDelRenglon(
    nombre: j['name'] as String? ?? '',
    montoMenores: _entero(j['amountMinor']),
    acordado: j['kind'] == 'acordado',
  );

  final String nombre;
  final int montoMenores;
  final bool acordado;
}

class FaltaCubierta {
  const FaltaCubierta({required this.folio, required this.dia, required this.decision});

  factory FaltaCubierta.deJson(Map<String, dynamic> j) => FaltaCubierta(
    folio: j['overtimeCode'] as String? ?? '',
    dia: _dia(j['occurredOn']),
    decision: j['decision'] as String? ?? 'pendiente',
  );

  final String folio;
  final DiaDeNegocio dia;

  /// `pendiente`, `descontar` o `no_descontar`. Nunca se descuenta sola.
  final String decision;
}

class RenglonDeNomina {
  const RenglonDeNomina({
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    required this.porDia,
    required this.diasPagables,
    required this.sueldoMenores,
    required this.tarifaDiariaMenores,
    required this.bonosMenores,
    required this.descuentoPorFaltasMenores,
    required this.otrosDescuentosMenores,
    required this.totalMenores,
    required this.moneda,
    required this.bonos,
    required this.faltasCubiertas,
  });

  factory RenglonDeNomina.deJson(Map<String, dynamic> j) => RenglonDeNomina(
    empleadoId: j['employeeId'] as String,
    numero: _entero(j['number']),
    nombre: j['fullName'] as String? ?? '',
    porDia: j['salaryBasis'] == 'diario',
    diasPagables: _entero(j['payableDays']),
    sueldoMenores: _entero(j['baseMinor']),
    tarifaDiariaMenores: _enteroONada(j['dailyRateMinor']),
    bonosMenores: _entero(j['bonusMinor']),
    descuentoPorFaltasMenores: _entero(j['absenceDeductionMinor']),
    otrosDescuentosMenores: _entero(j['otherDeductionsMinor']),
    totalMenores: _entero(j['totalMinor']),
    moneda: j['currency'] as String? ?? 'MXN',
    bonos: _lista(j['bonuses'], BonoDelRenglon.deJson),
    faltasCubiertas: _lista(j['coveredAbsences'], FaltaCubierta.deJson),
  );

  final String empleadoId;
  final int numero;
  final String nombre;

  /// Quien cobra por día: su sueldo es días trabajados × tarifa, y los días se capturan (8B).
  final bool porDia;
  final int diasPagables;
  final int sueldoMenores;
  final int? tarifaDiariaMenores;
  final int bonosMenores;
  final int descuentoPorFaltasMenores;
  final int otrosDescuentosMenores;
  final int totalMenores;
  final String moneda;
  final List<BonoDelRenglon> bonos;
  final List<FaltaCubierta> faltasCubiertas;
}

class FueraDeLaNomina {
  const FueraDeLaNomina({
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    required this.motivo,
  });

  factory FueraDeLaNomina.deJson(Map<String, dynamic> j) => FueraDeLaNomina(
    empleadoId: j['employeeId'] as String,
    numero: _entero(j['number']),
    nombre: j['fullName'] as String? ?? '',
    motivo: j['reason'] as String? ?? '',
  );

  final String empleadoId;
  final int numero;
  final String nombre;
  final String motivo;
}

/// Lo que saldría al generar (o lo que salió): quién entra, con cuánto, y quién queda fuera.
class ArmadoDeNomina {
  const ArmadoDeNomina({
    required this.calendarioId,
    required this.calendario,
    required this.frecuencia,
    required this.periodo,
    required this.primerPagoDelMes,
    required this.ultimoPagoDelMes,
    required this.renglones,
    required this.fuera,
    required this.totalMenores,
    required this.moneda,
  });

  factory ArmadoDeNomina.deJson(Map<String, dynamic> j) => ArmadoDeNomina(
    calendarioId: j['calendarId'] as String,
    calendario: j['calendarName'] as String? ?? '',
    frecuencia: FrecuenciaDeNomina.de(j['frequency']),
    periodo: PeriodoDeNomina.deJson(j['period'] as Map<String, dynamic>),
    primerPagoDelMes: j['firstPaymentOfMonth'] == true,
    ultimoPagoDelMes: j['lastPaymentOfMonth'] == true,
    renglones: _lista(j['lines'], RenglonDeNomina.deJson),
    fuera: _lista(j['excluded'], FueraDeLaNomina.deJson),
    totalMenores: _entero(j['totalMinor']),
    moneda: j['currency'] as String? ?? 'MXN',
  );

  final String calendarioId;
  final String calendario;
  final FrecuenciaDeNomina frecuencia;
  final PeriodoDeNomina periodo;
  final bool primerPagoDelMes;
  final bool ultimoPagoDelMes;
  final List<RenglonDeNomina> renglones;
  final List<FueraDeLaNomina> fuera;
  final int totalMenores;
  final String moneda;

  Iterable<(RenglonDeNomina, FaltaCubierta)> get faltasCubiertas => [
    for (final r in renglones)
      for (final f in r.faltasCubiertas) (r, f),
  ];
}

class NominaDeLaLista {
  const NominaDeLaLista({
    required this.id,
    required this.folio,
    required this.calendarioId,
    required this.calendario,
    required this.frecuencia,
    required this.inicio,
    required this.fin,
    required this.pago,
    required this.personas,
    required this.totalMenores,
    required this.moneda,
    required this.estado,
  });

  factory NominaDeLaLista.deJson(Map<String, dynamic> j) => NominaDeLaLista(
    id: j['id'] as String,
    folio: j['code'] as String? ?? '',
    calendarioId: j['calendarId'] as String,
    calendario: j['calendarName'] as String? ?? '',
    frecuencia: FrecuenciaDeNomina.de(j['frequency']),
    inicio: _dia(j['periodStart']),
    fin: _dia(j['periodEnd']),
    pago: _dia(j['payDate']),
    personas: _entero(j['people']),
    totalMenores: _entero(j['totalMinor']),
    moneda: j['currency'] as String? ?? 'MXN',
    estado: EstadoDeNomina.de(j['status']),
  );

  final String id;
  final String folio;
  final String calendarioId;
  final String calendario;
  final FrecuenciaDeNomina frecuencia;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final DiaDeNegocio pago;
  final int personas;
  final int totalMenores;
  final String moneda;
  final EstadoDeNomina estado;
}

class DetalleDeNomina {
  const DetalleDeNomina({
    required this.id,
    required this.folio,
    required this.calendario,
    required this.frecuencia,
    required this.inicio,
    required this.fin,
    required this.pago,
    required this.estado,
    required this.renglones,
    required this.fuera,
    required this.totalMenores,
    required this.moneda,
  });

  factory DetalleDeNomina.deJson(Map<String, dynamic> j) => DetalleDeNomina(
    id: j['id'] as String,
    folio: j['code'] as String? ?? '',
    calendario: j['calendarName'] as String? ?? '',
    frecuencia: FrecuenciaDeNomina.de(j['frequency']),
    inicio: _dia(j['periodStart']),
    fin: _dia(j['periodEnd']),
    pago: _dia(j['payDate']),
    estado: EstadoDeNomina.de(j['status']),
    renglones: _lista(j['lines'], RenglonDeNomina.deJson),
    fuera: _lista(j['excluded'], FueraDeLaNomina.deJson),
    totalMenores: _entero(j['totalMinor']),
    moneda: j['currency'] as String? ?? 'MXN',
  );

  final String id;
  final String folio;
  final String calendario;
  final FrecuenciaDeNomina frecuencia;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final DiaDeNegocio pago;
  final EstadoDeNomina estado;
  final List<RenglonDeNomina> renglones;
  final List<FueraDeLaNomina> fuera;
  final int totalMenores;
  final String moneda;
}

class ProximaDeUnCalendario {
  const ProximaDeUnCalendario({
    required this.calendarioId,
    required this.calendario,
    required this.inicio,
    required this.fin,
    required this.pago,
    this.folio,
    this.totalMenores,
  });

  factory ProximaDeUnCalendario.deJson(Map<String, dynamic> j) => ProximaDeUnCalendario(
    calendarioId: j['calendarId'] as String,
    calendario: j['calendarName'] as String? ?? '',
    inicio: _dia(j['periodStart']),
    fin: _dia(j['periodEnd']),
    pago: _dia(j['payDate']),
    folio: j['payrollCode'] as String?,
    totalMenores: _enteroONada(j['totalMinor']),
  );

  final String calendarioId;
  final String calendario;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final DiaDeNegocio pago;

  /// Nulo si ese periodo todavía no tiene nómina.
  final String? folio;
  final int? totalMenores;
}

class ResumenDeNomina {
  const ResumenDeNomina({
    required this.anio,
    required this.pagadoMenores,
    required this.moneda,
    required this.proximas,
    required this.sinCalendario,
  });

  factory ResumenDeNomina.deJson(Map<String, dynamic> j) => ResumenDeNomina(
    anio: _entero(j['year']),
    pagadoMenores: _entero(j['paidMinor']),
    moneda: j['currency'] as String? ?? 'MXN',
    proximas: _lista(j['next'], ProximaDeUnCalendario.deJson),
    sinCalendario: _entero(j['withoutCalendar']),
  );

  final int anio;
  final int pagadoMenores;
  final String moneda;
  final List<ProximaDeUnCalendario> proximas;
  final int sinCalendario;
}

/// «Semana del 14 al 20 de dic», «Del 1 al 15 de dic», «Semana del 28 de dic al 3 de ene».
String periodoDeNominaEnPalabras(FrecuenciaDeNomina f, DiaDeNegocio inicio, DiaDeNegocio fin) {
  const meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  final mismoMes = inicio.mes == fin.mes && inicio.anio == fin.anio;
  final rango = mismoMes
      ? 'del ${inicio.dia} al ${fin.dia} de ${meses[fin.mes - 1]}'
      : 'del ${inicio.dia} de ${meses[inicio.mes - 1]} al ${fin.dia} de ${meses[fin.mes - 1]}';
  return switch (f) {
    FrecuenciaDeNomina.semanal => 'Semana $rango',
    FrecuenciaDeNomina.catorcenal => 'Catorcena $rango',
    _ => 'D${rango.substring(1)}',
  };
}

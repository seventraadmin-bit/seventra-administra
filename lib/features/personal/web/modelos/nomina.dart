/// **NÓMINA 8A**: cómo paga cada empresa (sus calendarios), quién va en cada uno, la lista de
/// nóminas y generar una. Lo que contesta el motor en `/payroll`.
///
/// Ninguna regla viene fija: cada empresa elige cada cuánto paga, el corte, el día de pago,
/// cómo se reparte el sueldo y qué bonos da (dueño, 18-dic-2026).
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'descuento.dart';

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

/// Un bono de un renglón, con su regla y lo que valía antes de faltas.
class BonoDelRenglon {
  const BonoDelRenglon({
    required this.nombre,
    required this.montoMenores,
    required this.acordado,
    this.nominalMenores = 0,
    this.cuando = '',
    this.conFaltas = '',
    this.aMano,
    this.motivoAMano,
  });

  factory BonoDelRenglon.deJson(Map<String, dynamic> j) => BonoDelRenglon(
    nombre: j['name'] as String? ?? '',
    montoMenores: _entero(j['amountMinor']),
    acordado: j['kind'] == 'acordado',
    nominalMenores: _entero(j['nominalMinor']),
    cuando: j['when'] as String? ?? '',
    conFaltas: j['absences'] as String? ?? '',
    aMano: j['override'] as String?,
    motivoAMano: j['overrideReason'] as String?,
  );

  final String nombre;

  /// Lo que toca, ya con faltas y lo hecho a mano.
  final int montoMenores;
  final bool acordado;

  /// Lo que valía antes de faltas: lo que se devuelve a mano.
  final int nominalMenores;

  /// `cada_pago`, `cada_pago_proporcional`, `ultimo_pago_mes` o `primer_pago_mes`.
  final String cuando;

  /// `no_se_pierde`, `pierde_1`, `pierde_2` o `descuenta_dias`.
  final String conFaltas;

  /// `devuelto` o `quitado` a mano, con [motivoAMano]; nulo si sigue su regla.
  final String? aMano;
  final String? motivoAMano;

  bool get devuelto => aMano == 'devuelto';
  bool get quitado => aMano == 'quitado';
  bool get mensual => cuando == 'ultimo_pago_mes' || cuando == 'primer_pago_mes';

  /// Lo perdió por sus faltas (no a mano).
  bool get loPerdio => aMano == null && nominalMenores > 0 && montoMenores < nominalMenores;

  /// «Se pierde con 1 falta», «Descuenta los días que faltó».
  String get reglaEnPalabras => switch (conFaltas) {
    'pierde_1' => 'Se pierde con 1 falta',
    'pierde_2' => 'Se pierde con 2 faltas',
    'descuenta_dias' => 'Descuenta los días que faltó',
    _ => 'No se pierde con faltas',
  };
}

/// Una falta cubierta con tiempo extra: alguien decide si se descuenta. Nunca sola.
class FaltaCubierta {
  const FaltaCubierta({
    required this.folio,
    required this.dia,
    required this.decision,
    this.tiempoExtraId = '',
    this.otroMenores,
    this.motivo,
    this.descuentoMenores = 0,
    this.cubrio,
  });

  factory FaltaCubierta.deJson(Map<String, dynamic> j) => FaltaCubierta(
    folio: j['overtimeCode'] as String? ?? '',
    dia: _dia(j['occurredOn']),
    decision: j['decision'] as String? ?? 'pendiente',
    tiempoExtraId: j['overtimeId'] as String? ?? '',
    otroMenores: _enteroONada(j['amountMinor']),
    motivo: j['reason'] as String?,
    descuentoMenores: _entero(j['deductionMinor']),
    cubrio: j['coveredBy'] as String?,
  );

  final String folio;
  final DiaDeNegocio dia;

  /// `pendiente`, `descontar` o `no_descontar`. Nunca se descuenta sola.
  final String decision;
  final String tiempoExtraId;

  /// «Otro»: lo que se descuenta en vez de un día de sueldo, con su [motivo].
  final int? otroMenores;
  final String? motivo;

  /// Lo que se descuenta por ella: cero mientras no se decida descontarla.
  final int descuentoMenores;

  /// Quién la cubrió: una persona de la empresa o alguien de fuera.
  final String? cubrio;

  bool get pendiente => decision == 'pendiente';
  bool get seDescuenta => decision == 'descontar';
}

/// Un pago o un descuento que no es sueldo ni bono.
class AjusteDelRenglon {
  const AjusteDelRenglon({
    required this.esPago,
    required this.concepto,
    required this.montoMenores,
    this.agregadoPor,
    this.agregadoEl,
  });

  factory AjusteDelRenglon.deJson(Map<String, dynamic> j) => AjusteDelRenglon(
    esPago: j['kind'] == 'pago',
    concepto: j['concept'] as String? ?? '',
    montoMenores: _entero(j['amountMinor']),
    agregadoPor: j['addedBy'] as String?,
    agregadoEl: DateTime.tryParse(j['addedAt'] as String? ?? '')?.toLocal(),
  );

  final bool esPago;
  final String concepto;
  final int montoMenores;
  final String? agregadoPor;
  final DateTime? agregadoEl;

  Map<String, dynamic> get enJson => {
    'kind': esPago ? 'pago' : 'descuento',
    'concept': concepto,
    'amountMinor': montoMenores,
  };
}

/// NÓMINA 8D — un pago de un préstamo o descuento que entra en el renglón (p8e-4).
/// EVENTUALES 12B — un turno de un evento que entra a la nómina de la persona.
class TurnoDelRenglon {
  const TurnoDelRenglon({
    required this.turnoId,
    required this.eventoCodigo,
    required this.eventoNombre,
    required this.puesto,
    required this.inicia,
    required this.termina,
    required this.horas,
    required this.pagoMenores,
  });

  factory TurnoDelRenglon.deJson(Map<String, dynamic> j) => TurnoDelRenglon(
    turnoId: j['shiftId'] as String,
    eventoCodigo: j['eventCode'] as String? ?? '',
    eventoNombre: j['eventName'] as String? ?? '',
    puesto: j['position'] as String? ?? '',
    inicia: DateTime.parse(j['startsAt'] as String),
    termina: DateTime.parse(j['endsAt'] as String),
    horas: (j['hours'] as num?)?.toDouble() ?? 0,
    pagoMenores: _entero(j['payMinor']),
  );

  final String turnoId;
  final String eventoCodigo;
  final String eventoNombre;
  final String puesto;
  final DateTime inicia;
  final DateTime termina;
  final double horas;
  final int pagoMenores;
}

class CobroDelRenglon {
  const CobroDelRenglon({
    required this.pagoId,
    required this.descuentoId,
    required this.folio,
    required this.queEs,
    required this.concepto,
    required this.numero,
    required this.de,
    required this.pagoMenores,
    required this.saldoMenores,
    required this.decision,
    required this.parteMenores,
    required this.motivo,
    required this.cobraMenores,
    required this.pasaAlFinalMenores,
    required this.porDecidir,
  });

  factory CobroDelRenglon.deJson(Map<String, dynamic> j) => CobroDelRenglon(
    pagoId: j['installmentId'] as String,
    descuentoId: j['deductionId'] as String? ?? '',
    folio: j['deductionCode'] as String? ?? '',
    queEs: queEsElDescuento(ClaseDeDescuento.deCodigo(j['kind']), CategoriaDeCobro.deCodigo(j['category'])),
    concepto: j['concept'] as String?,
    numero: _enteroONada(j['number']),
    de: _entero(j['of']),
    pagoMenores: _entero(j['installmentMinor']),
    saldoMenores: _entero(j['balanceMinor']),
    decision: DecisionDeCobro.deCodigo(j['decision']),
    parteMenores: _enteroONada(j['partMinor']),
    motivo: j['reason'] as String?,
    cobraMenores: _entero(j['chargedMinor']),
    pasaAlFinalMenores: _entero(j['deferredMinor']),
    porDecidir: j['toDecide'] == true,
  );

  /// El pago del plan: es lo que se manda al decidir.
  final String pagoId;
  final String descuentoId;

  /// `DES-000008`.
  final String folio;

  /// «Préstamo» o «Herramienta».
  final String queEs;
  final String? concepto;

  /// Nulo si es lo que una nómina no cobró y pasó al final.
  final int? numero;
  final int de;

  /// El pago completo.
  final int pagoMenores;
  final int saldoMenores;

  /// Nula si alcanzó o todavía no se decide.
  final DecisionDeCobro? decision;
  final int? parteMenores;
  final String? motivo;

  /// Lo que se cobra en este renglón.
  final int cobraMenores;

  /// Lo que pasa al final de su plan al cerrar la nómina.
  final int pasaAlFinalMenores;

  /// No le alcanza y falta decidir: la nómina no se cierra.
  final bool porDecidir;

  /// «pago 1 de 4».
  String get cualPago => numero == null ? 'lo que pasó al final' : 'pago $numero de $de';
}

/// Qué se cobra de un pago que no alcanza.
enum DecisionDeCobro {
  alcance('alcance'),
  parte('parte'),
  no('no');

  const DecisionDeCobro(this.codigo);

  final String codigo;

  static DecisionDeCobro? deCodigo(Object? codigo) =>
      values.where((d) => d.codigo == codigo).firstOrNull;
}

/// Cómo está el renglón: lo que dice su pastilla en la lista (p8c-1).
enum EstadoDelRenglon {
  lista('Lista'),
  porDecidir('Por decidir'),
  porRevisar('Por revisar');

  const EstadoDelRenglon(this.nombre);

  final String nombre;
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
    this.diaDeSueldoMenores = 0,
    this.otrosPagosMenores = 0,
    this.faltas = 0,
    this.faltasOtroMenores,
    this.faltasMotivo,
    this.diasTrabajados,
    this.diasAMano = false,
    this.porRevisar,
    this.notas,
    this.ajustes = const [],
    this.unaFaltaMenores = 0,
    this.pagadoMenores = 0,
    this.cuentaEnPantalla,
    this.descuentosProgramadosMenores = 0,
    this.cobros = const [],
    this.turnosDeEventos = const [],
    this.eventosMenores = 0,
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
    diaDeSueldoMenores: _entero(j['dayRateMinor']),
    otrosPagosMenores: _entero(j['otherPaymentsMinor']),
    faltas: _entero(j['absences']),
    faltasOtroMenores: _enteroONada(j['absencesAmountMinor']),
    faltasMotivo: j['absencesReason'] as String?,
    diasTrabajados: _enteroONada(j['workedDays']),
    diasAMano: j['workedDaysManual'] == true,
    porRevisar: j['needsReview'] as String?,
    notas: j['notes'] as String?,
    ajustes: _lista(j['adjustments'], AjusteDelRenglon.deJson),
    unaFaltaMenores: _entero(j['oneAbsenceMinor']),
    pagadoMenores: _entero(j['paidMinor']),
    cuentaEnPantalla: j['bankLabel'] as String?,
    descuentosProgramadosMenores: _entero(j['scheduledDeductionsMinor']),
    cobros: _lista(j['deductions'], CobroDelRenglon.deJson),
    turnosDeEventos: _lista(j['eventShifts'], TurnoDelRenglon.deJson),
    eventosMenores: _entero(j['eventPayMinor']),
  );

  final String empleadoId;
  final int numero;
  final String nombre;

  /// Quien cobra por día: su sueldo es días trabajados × tarifa, y los días se corrigen al revisar.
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

  /// Su día de sueldo, para descontar faltas.
  final int diaDeSueldoMenores;
  final int otrosPagosMenores;

  /// Las faltas sin cubrir. Con «Otro», [faltasOtroMenores] y su [faltasMotivo].
  final int faltas;
  final int? faltasOtroMenores;
  final String? faltasMotivo;

  /// Sólo de quien cobra por día.
  final int? diasTrabajados;
  final bool diasAMano;

  /// Por qué está por revisar: ya no tiene días en Personal y algo se le capturó a mano.
  final String? porRevisar;
  final String? notas;
  final List<AjusteDelRenglon> ajustes;

  /// La sugerencia del día: lo que se descuenta por una falta con la regla de la nómina.
  final int unaFaltaMenores;

  /// NÓMINA 8C — lo que ya se le pagó, en pagos no cancelados.
  final int pagadoMenores;

  /// Su cuenta en Personal, como se ve: «BBVA •••• 3307». Nula sin datos bancarios.
  final String? cuentaEnPantalla;

  /// NÓMINA 8D — lo que se le cobra de sus préstamos y descuentos, y cada pago.
  final int descuentosProgramadosMenores;
  final List<CobroDelRenglon> cobros;

  /// EVENTUALES 12B — los turnos de eventos que se le pagan con su nómina, y lo que suman.
  final List<TurnoDelRenglon> turnosDeEventos;
  final int eventosMenores;

  /// Sus turnos de eventos por evento, en el orden en que llegaron: «EVT-000001» → sus turnos.
  Map<String, List<TurnoDelRenglon>> get turnosPorEvento {
    final porEvento = <String, List<TurnoDelRenglon>>{};
    for (final t in turnosDeEventos) {
      (porEvento[t.eventoCodigo] ??= []).add(t);
    }
    return porEvento;
  }

  /// Los pagos de descuentos a los que no les alcanza y falta decidir.
  int get descuentosPorDecidir => cobros.where((c) => c.porDecidir).length;

  /// Lo que le toca antes de cobrarle sus préstamos y descuentos.
  int get antesDeDescuentosMenores => totalMenores + descuentosProgramadosMenores;

  int get porPagarMenores => totalMenores - pagadoMenores;
  bool get pagado => pagadoMenores >= totalMenores;

  int get pendientes => faltasCubiertas.where((f) => f.pendiente).length;

  /// Las faltas que cuentan: las sin cubrir y las cubiertas que se descuentan.
  int get faltasQueCuentan => faltas + faltasCubiertas.where((f) => f.seDescuenta).length;

  int get bonosYPagosMenores => bonosMenores + otrosPagosMenores + eventosMenores;
  int get descuentosMenores =>
      descuentoPorFaltasMenores + otrosDescuentosMenores + descuentosProgramadosMenores;

  EstadoDelRenglon get estado => porRevisar != null
      ? EstadoDelRenglon.porRevisar
      : pendientes > 0 || descuentosPorDecidir > 0
      ? EstadoDelRenglon.porDecidir
      : EstadoDelRenglon.lista;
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

class CancelacionDeNomina {
  const CancelacionDeNomina({required this.cuando, required this.quien, required this.motivo});

  factory CancelacionDeNomina.deJson(Map<String, dynamic> j) => CancelacionDeNomina(
    cuando: DateTime.tryParse(j['at'] as String? ?? '')?.toLocal(),
    quien: j['by'] as String?,
    motivo: j['reason'] as String? ?? '',
  );

  final DateTime? cuando;
  final String? quien;
  final String motivo;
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
    this.version = 1,
    this.calendarioId = '',
    this.creadaEl,
    this.creadaPor,
    this.cerradaEl,
    this.cerradaPor,
    this.correcciones = 0,
    this.cancelacion,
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
    version: _entero(j['version']),
    calendarioId: j['calendarId'] as String? ?? '',
    creadaEl: DateTime.tryParse(j['createdAt'] as String? ?? '')?.toLocal(),
    creadaPor: j['createdBy'] as String?,
    cerradaEl: DateTime.tryParse(j['closedAt'] as String? ?? '')?.toLocal(),
    cerradaPor: j['closedBy'] as String?,
    correcciones: _entero(j['corrections']),
    cancelacion: switch (j['cancellation']) {
      final Map<String, dynamic> c => CancelacionDeNomina.deJson(c),
      _ => null,
    },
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

  /// La que se leyó: va en cada cambio, y si alguien más la cambió el motor dice 409.
  final int version;
  final String calendarioId;
  final DateTime? creadaEl;
  final String? creadaPor;
  final DateTime? cerradaEl;
  final String? cerradaPor;
  final int correcciones;
  final CancelacionDeNomina? cancelacion;

  int get sueldosMenores => renglones.fold(0, (s, r) => s + r.sueldoMenores);
  int get bonosYPagosMenores => renglones.fold(0, (s, r) => s + r.bonosYPagosMenores);
  int get descuentosMenores => renglones.fold(0, (s, r) => s + r.descuentosMenores);
  int get pendientes => renglones.fold(0, (s, r) => s + r.pendientes);

  /// NÓMINA 8D — los pagos de descuentos a los que no les alcanza: no deja cerrar.
  int get descuentosPorDecidir => renglones.fold(0, (s, r) => s + r.descuentosPorDecidir);
  int get porRevisar => renglones.where((r) => r.porRevisar != null).length;
  bool get enBorrador => estado == EstadoDeNomina.borrador;
  bool get cerrada => estado == EstadoDeNomina.cerrada;

  /// NÓMINA 8C — lo pagado y lo que falta, en pagos no cancelados.
  int get pagadoMenores => renglones.fold(0, (s, r) => s + r.pagadoMenores);
  int get porPagarMenores => totalMenores - pagadoMenores;
  int get personasPagadas => renglones.where((r) => r.pagado).length;

  /// Desde que se cierra se paga, y una pagada se sigue consultando.
  bool get sePaga => estado == EstadoDeNomina.cerrada || estado == EstadoDeNomina.pagada;
}

/// Un paso en la vida de una nómina (p8c-8).
class SucesoDeNomina {
  const SucesoDeNomina({
    required this.tipo,
    required this.cuando,
    required this.quien,
    required this.motivo,
    required this.cambios,
    required this.totalMenores,
  });

  factory SucesoDeNomina.deJson(Map<String, dynamic> j) => SucesoDeNomina(
    tipo: j['kind'] as String? ?? '',
    cuando: DateTime.tryParse(j['at'] as String? ?? '')?.toLocal(),
    quien: j['by'] as String?,
    motivo: j['reason'] as String?,
    cambios: [for (final c in (j['changes'] as List? ?? const [])) if (c is String) c],
    totalMenores: _enteroONada(j['totalMinor']),
  );

  /// `generada`, `actualizada`, `modificada`, `quitada`, `cerrada`, `corregida` o `cancelada`.
  final String tipo;
  final DateTime? cuando;
  final String? quien;
  final String? motivo;
  final List<String> cambios;
  final int? totalMenores;

  String get titulo => switch (tipo) {
    'generada' => 'Generada',
    'actualizada' => 'Actualizada desde Personal',
    'modificada' => 'Modificada',
    'quitada' => 'Se quitó a alguien',
    'cerrada' => 'Cerrada',
    'corregida' => 'Corregida',
    'cancelada' => 'Cancelada',
    _ => tipo,
  };
}

/// Qué cambiaría al actualizar desde Personal (p8c-5).
class CambioDesdePersonal {
  const CambioDesdePersonal({
    required this.tipo,
    required this.numero,
    required this.nombre,
    required this.antesMenores,
    required this.despuesMenores,
    required this.detalle,
  });

  factory CambioDesdePersonal.deJson(Map<String, dynamic> j) => CambioDesdePersonal(
    tipo: j['kind'] as String? ?? '',
    numero: _entero(j['number']),
    nombre: j['fullName'] as String? ?? '',
    antesMenores: _enteroONada(j['beforeMinor']),
    despuesMenores: _enteroONada(j['afterMinor']),
    detalle: j['detail'] as String? ?? '',
  );

  /// `entra`, `cambia`, `sale` o `por_revisar`.
  final String tipo;
  final int numero;
  final String nombre;
  final int? antesMenores;
  final int? despuesMenores;
  final String detalle;
}

class CambiosDesdePersonal {
  const CambiosDesdePersonal({
    required this.cambios,
    required this.personasAntes,
    required this.personasDespues,
    required this.totalAntesMenores,
    required this.totalDespuesMenores,
  });

  factory CambiosDesdePersonal.deJson(Map<String, dynamic> j) => CambiosDesdePersonal(
    cambios: _lista(j['changes'], CambioDesdePersonal.deJson),
    personasAntes: _entero(j['peopleBefore']),
    personasDespues: _entero(j['peopleAfter']),
    totalAntesMenores: _entero(j['totalBeforeMinor']),
    totalDespuesMenores: _entero(j['totalAfterMinor']),
  );

  final List<CambioDesdePersonal> cambios;
  final int personasAntes;
  final int personasDespues;
  final int totalAntesMenores;
  final int totalDespuesMenores;
}

/// Lo capturado en un renglón, como lo pide el motor. Lo que va nulo no cambia.
class CapturaDelRenglon {
  const CapturaDelRenglon({
    required this.version,
    this.decisiones,
    this.faltas,
    this.faltasOtroMenores,
    this.faltasMotivo,
    this.diasTrabajados,
    this.bonos,
    this.ajustes,
    this.notas,
    this.motivo,
    this.cobros,
  });

  final int version;

  /// Por falta cubierta: (id del tiempo extra, decisión, «Otro» y su motivo).
  final List<({String tiempoExtraId, String decision, int? otroMenores, String? motivo})>? decisiones;
  final int? faltas;
  final int? faltasOtroMenores;
  final String? faltasMotivo;
  final int? diasTrabajados;

  /// Por bono: (posición, `devuelto`/`quitado` o nulo, motivo).
  final List<({int posicion, String? aMano, String? motivo})>? bonos;
  final List<AjusteDelRenglon>? ajustes;

  /// Vacío quita las notas.
  final String? notas;

  /// Sólo al corregir una cerrada.
  final String? motivo;

  /// NÓMINA 8D — qué se cobra de cada pago de un descuento que no alcanza. Sólo en borrador.
  final List<({String pagoId, DecisionDeCobro decision, int? parteMenores, String? motivo})>? cobros;

  Map<String, dynamic> get enJson => {
    'version': version,
    if (decisiones case final ds?)
      'coveredAbsences': [
        for (final d in ds)
          {
            'overtimeId': d.tiempoExtraId,
            'decision': d.decision,
            if (d.otroMenores case final o?) 'amountMinor': o,
            if (d.motivo case final m?) 'reason': m,
          },
      ],
    if (faltas case final f?) 'absences': f,
    if (faltasOtroMenores case final o?) 'absencesAmountMinor': o,
    if (faltasMotivo case final m?) 'absencesReason': m,
    if (diasTrabajados case final d?) 'workedDays': d,
    if (bonos case final bs?)
      'bonuses': [
        for (final b in bs) {'position': b.posicion, 'override': b.aMano, 'reason': b.motivo},
      ],
    if (ajustes case final aj?) 'adjustments': [for (final a in aj) a.enJson],
    if (notas case final n?) 'notes': n,
    if (motivo case final m?) 'reason': m,
    if (cobros case final cs? when cs.isNotEmpty)
      'deductions': [
        for (final c in cs)
          {
            'installmentId': c.pagoId,
            'decision': c.decision.codigo,
            if (c.decision == DecisionDeCobro.parte)
              if (c.parteMenores case final p?) 'amountMinor': p,
            if (c.motivo case final m? when m.trim().isNotEmpty) 'reason': m.trim(),
          },
      ],
  };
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
    this.estado,
  });

  factory ProximaDeUnCalendario.deJson(Map<String, dynamic> j) => ProximaDeUnCalendario(
    calendarioId: j['calendarId'] as String,
    calendario: j['calendarName'] as String? ?? '',
    inicio: _dia(j['periodStart']),
    fin: _dia(j['periodEnd']),
    pago: _dia(j['payDate']),
    folio: j['payrollCode'] as String?,
    totalMenores: _enteroONada(j['totalMinor']),
    estado: j['payrollStatus'] as String?,
  );

  /// `borrador`, `cerrada`, `pagada`… o nulo si todavía no se genera.
  final String? estado;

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

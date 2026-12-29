/// **LOS AJUSTES DE CUMPLE DEL CLIENTE** (CU-2 en el servidor; pantallas del 29-dic-2026):
/// cuándo paga, hasta cuándo le suben sus proveedores, la tolerancia, qué documentos pide y
/// las fechas propias de cada proveedor. Todo sale de `/companies/{id}/cumple/settings`,
/// `/rule-choices/{code}`, `/suppliers/{id}/dates` y `/suppliers/{id}/calendar`.
library;

/// El día de pago: «el día 15 de cada mes» o «el primer jueves».
class DiaDePago {
  const DiaDePago.delMes(int this.dia) : regla = diaDelMes, diaDeLaSemana = null, semana = null;

  const DiaDePago.deLaSemana({required int this.diaDeLaSemana, required int this.semana})
    : regla = diaDeLaSemanaRegla,
      dia = null;

  static const diaDelMes = 'dia_del_mes';
  static const diaDeLaSemanaRegla = 'dia_de_la_semana';

  final String regla;

  /// 1–31, con [diaDelMes].
  final int? dia;

  /// 1 lunes … 7 domingo.
  final int? diaDeLaSemana;

  /// 1–4; 5 es «la última».
  final int? semana;

  bool get esDelMes => regla == diaDelMes;

  static DiaDePago? deJson(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    if (j['rule'] == diaDelMes && j['day'] is int) return DiaDePago.delMes(j['day'] as int);
    if (j['rule'] == diaDeLaSemanaRegla && j['weekday'] is int && j['week'] is int) {
      return DiaDePago.deLaSemana(diaDeLaSemana: j['weekday'] as int, semana: j['week'] as int);
    }
    return null;
  }

  Map<String, Object?> get json => esDelMes
      ? {'rule': diaDelMes, 'day': dia}
      : {'rule': diaDeLaSemanaRegla, 'weekday': diaDeLaSemana, 'week': semana};

  static const nombresDeDias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
  static const nombresDeSemanas = ['primer', 'segundo', 'tercer', 'cuarto', 'último'];

  /// «el día 15 de cada mes» · «el primer jueves de cada mes».
  String get enPalabras => esDelMes
      ? 'el día $dia de cada mes'
      : 'el ${nombresDeSemanas[semana! - 1]} ${nombresDeDias[diaDeLaSemana! - 1]} de cada mes';

  @override
  bool operator ==(Object other) =>
      other is DiaDePago &&
      other.regla == regla &&
      other.dia == dia &&
      other.diaDeLaSemana == diaDeLaSemana &&
      other.semana == semana;

  @override
  int get hashCode => Object.hash(regla, dia, diaDeLaSemana, semana);
}

/// Lo general del cliente, para todos sus proveedores.
class FechasDelCliente {
  const FechasDelCliente({
    required this.diaDePago,
    required this.diaLimite,
    required this.toleranciaHabiles,
    required this.diasParaCorregir,
  });

  final DiaDePago? diaDePago;

  /// Nulo: hasta el fin del mes (la sugerida).
  final int? diaLimite;
  final int toleranciaHabiles;
  final int diasParaCorregir;

  factory FechasDelCliente.deJson(Map<String, dynamic> j) => FechasDelCliente(
    diaDePago: DiaDePago.deJson(j['payDay']),
    diaLimite: j['uploadDay'] is int ? j['uploadDay'] as int : null,
    toleranciaHabiles: j['toleranceBusinessDays'] is int ? j['toleranceBusinessDays'] as int : 2,
    diasParaCorregir: j['correctionBusinessDays'] is int ? j['correctionBusinessDays'] as int : 3,
  );

  Map<String, Object?> get json => {
    'payDay': diaDePago?.json,
    'uploadDay': diaLimite,
    'toleranceBusinessDays': toleranciaHabiles,
    'correctionBusinessDays': diasParaCorregir,
  };
}

/// Un documento que el cliente decide: si lo pide, o si recomienda no pagar cuando falta.
class DocumentoQuePide {
  const DocumentoQuePide({
    required this.codigo,
    required this.nombre,
    required this.loPideLaLey,
    required this.activo,
    required this.recomiendaNoPagar,
    required this.sePuedeApagar,
  });

  final String codigo;
  final String nombre;
  final bool loPideLaLey;
  final bool activo;
  final bool recomiendaNoPagar;
  final bool sePuedeApagar;

  /// Los que Cumple recomienda pedir, y que «Activar los recomendados» enciende.
  static const recomendados = {'opinion_sat', 'opinion_imss', 'opinion_infonavit'};

  bool get esRecomendado => recomendados.contains(codigo);

  /// Una línea que explica qué es, para la tabla. Vacía si el código no se conoce.
  String get explicacion => switch (codigo) {
    'opinion_sat' => 'Positiva y de hace 30 días o menos. Cumple la verifica con su QR.',
    'opinion_imss' => 'En sentido positivo.',
    'opinion_infonavit' => '«Sin adeudo», de hace 30 días o menos.',
    'comprobante_pago_nomina' => 'El SPEI o la dispersión del banco del mes.',
    'isn_cdmx' => 'Sólo a quien da el servicio en la CDMX (se elige en la ficha del proveedor).',
    'isn_edomex' => 'Igual, para el Estado de México.',
    'pago_iva' => 'Del mes en que le pagaste.',
    'contrato_servicio' => 'Una vez, y cuando cambie.',
    'lista_trabajadores_servicio' => 'La arma Cumple con el personal del mes.',
    'icsoe' => 'Cada cuatro meses.',
    'sisub' => 'Cada cuatro meses.',
    _ => '',
  };

  factory DocumentoQuePide.deJson(Map<String, dynamic> j) => DocumentoQuePide(
    codigo: j['code'] as String? ?? '',
    nombre: j['name'] as String? ?? '',
    loPideLaLey: j['requestedBy'] == 'ley',
    activo: j['active'] == true,
    recomiendaNoPagar: j['blocksPayment'] == true,
    sePuedeApagar: j['canDeactivate'] != false,
  );
}

class AjustesDeCumple {
  const AjustesDeCumple({
    required this.guardados,
    required this.fechas,
    required this.catalogoPublicado,
    required this.documentos,
  });

  /// Falso: el cliente todavía no pone su día de pago; [fechas] trae lo sugerido.
  final bool guardados;
  final FechasDelCliente fechas;
  final bool catalogoPublicado;
  final List<DocumentoQuePide> documentos;

  factory AjustesDeCumple.deJson(Map<String, dynamic> j) => AjustesDeCumple(
    guardados: j['configured'] == true,
    fechas: FechasDelCliente.deJson(j['dates'] is Map<String, dynamic> ? j['dates'] as Map<String, dynamic> : const {}),
    catalogoPublicado: j['catalogPublished'] != false,
    documentos: [
      if (j['options'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) DocumentoQuePide.deJson(x),
    ],
  );
}

/// Las fechas propias de un proveedor. Cada nulo cae en lo general del cliente.
class FechasDelProveedor {
  const FechasDelProveedor({
    this.diaDePago,
    this.diaLimite,
    this.toleranciaHabiles,
    this.estados = const [],
    this.loRetieneElCliente = const [],
  });

  final DiaDePago? diaDePago;
  final int? diaLimite;
  final int? toleranciaHabiles;

  /// Claves de estado (CMX, MEX): deciden qué impuesto sobre nómina le toca.
  final List<String> estados;

  /// Documentos que pide el cliente y que él mismo retiene y paga: no se le piden.
  final List<String> loRetieneElCliente;

  bool get tieneFechasPropias => diaDePago != null || diaLimite != null || toleranciaHabiles != null;

  factory FechasDelProveedor.deJson(Map<String, dynamic> j) => FechasDelProveedor(
    diaDePago: DiaDePago.deJson(j['payDay']),
    diaLimite: j['uploadDay'] is int ? j['uploadDay'] as int : null,
    toleranciaHabiles: j['toleranceBusinessDays'] is int ? j['toleranceBusinessDays'] as int : null,
    estados: [
      if (j['states'] case final List l)
        for (final x in l)
          if (x is String) x,
    ],
    loRetieneElCliente: [
      if (j['clientWithholds'] case final List l)
        for (final x in l)
          if (x is String) x,
    ],
  );

  Map<String, Object?> get json => {
    'payDay': diaDePago?.json,
    'uploadDay': diaLimite,
    'toleranceBusinessDays': toleranciaHabiles,
    'states': estados,
    'clientWithholds': loRetieneElCliente,
  };
}

/// Un documento con sus fechas para un periodo, como lo ve el cliente.
class RenglonDelCalendario {
  const RenglonDelCalendario({
    required this.codigo,
    required this.nombre,
    required this.recomiendaNoPagar,
    required this.loPideLaLey,
    required this.fechaDeLey,
    required this.fechaLimite,
    required this.deDonde,
    required this.antesQueLaLey,
  });

  final String codigo;
  final String nombre;
  final bool recomiendaNoPagar;
  final bool loPideLaLey;
  final DateTime? fechaDeLey;
  final DateTime? fechaLimite;

  /// proveedor, cliente o sugerida.
  final String deDonde;
  final bool antesQueLaLey;

  factory RenglonDelCalendario.deJson(Map<String, dynamic> j) => RenglonDelCalendario(
    codigo: j['code'] as String? ?? '',
    nombre: j['name'] as String? ?? '',
    recomiendaNoPagar: j['blocksPayment'] == true,
    loPideLaLey: j['requestedBy'] != 'cliente',
    fechaDeLey: _dia(j['lawDate']),
    fechaLimite: _dia(j['uploadDeadline']),
    deDonde: j['deadlineSource'] as String? ?? 'sugerida',
    antesQueLaLey: j['earlierThanLaw'] == true,
  );
}

class CalendarioDelProveedor {
  const CalendarioDelProveedor({required this.periodo, required this.catalogoPublicado, required this.renglones});

  final DateTime? periodo;
  final bool catalogoPublicado;
  final List<RenglonDelCalendario> renglones;

  /// Los documentos que se piden antes de lo que da la ley.
  List<RenglonDelCalendario> get antesQueLaLey => [for (final r in renglones) if (r.antesQueLaLey) r];

  /// El día al que conviene mover la fecha límite para no pedir antes que la ley: el más
  /// tardío de las fechas de ley que quedan después. Nulo si no hay ninguno.
  int? get diaSugerido {
    final dias = [for (final r in antesQueLaLey) if (r.fechaDeLey case final f?) f.day];
    if (dias.isEmpty) return null;
    return dias.reduce((a, b) => a > b ? a : b);
  }

  factory CalendarioDelProveedor.deJson(Map<String, dynamic> j) => CalendarioDelProveedor(
    periodo: _periodo(j['period']),
    catalogoPublicado: j['catalogPublished'] != false,
    renglones: [
      if (j['items'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) RenglonDelCalendario.deJson(x),
    ],
  );
}

/// «2026-12» o «2026-12-01»: el primer día del mes.
DateTime? _periodo(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})').firstMatch(v);
  return m == null ? null : DateTime.utc(int.parse(m[1]!), int.parse(m[2]!));
}

DateTime? _dia(Object? v) {
  if (v is! String || v.length < 10) return null;
  final d = DateTime.tryParse(v.substring(0, 10));
  return d == null ? null : DateTime.utc(d.year, d.month, d.day);
}

// ---------------------------------------------------------------------------
// LA VISTA PREVIA: el mismo cálculo del servidor (`CalendarioDeCumple`), sin días festivos.
// ---------------------------------------------------------------------------

/// Lo que se ve en «Así queda el próximo mes».
class VistaPrevia {
  const VistaPrevia({required this.periodo, required this.fechaLimite, required this.pago, required this.toleranciaHasta});

  /// El mes de los documentos (mes vencido).
  final DateTime periodo;
  final DateTime fechaLimite;
  final DateTime? pago;
  final DateTime? toleranciaHasta;
}

/// El día en que vencen el ISR, el IMSS y el impuesto sobre nómina: el 17 del mes siguiente.
const diaDeLaLey = 17;

bool _inhabil(DateTime d) => d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;

DateTime _alHabil(DateTime d) {
  var x = d;
  while (_inhabil(x)) {
    x = x.add(const Duration(days: 1));
  }
  return x;
}

DateTime _restarHabiles(DateTime d, int n) {
  var x = d;
  var faltan = n;
  while (faltan > 0) {
    x = x.subtract(const Duration(days: 1));
    if (!_inhabil(x)) faltan--;
  }
  return x;
}

int _diasDelMes(int anio, int mes) => DateTime.utc(anio, mes + 1, 0).day;

/// El día de pago de un mes (un «día 31» en febrero cae al último).
DateTime pagoDelMes(DiaDePago pago, int anio, int mes) {
  final dias = _diasDelMes(anio, mes);
  if (pago.esDelMes) return DateTime.utc(anio, mes, pago.dia!.clamp(1, dias));

  final objetivo = pago.diaDeLaSemana!;
  if (pago.semana == 5) {
    var ultimo = DateTime.utc(anio, mes, dias);
    while (ultimo.weekday != objetivo) {
      ultimo = ultimo.subtract(const Duration(days: 1));
    }
    return ultimo;
  }
  var primero = DateTime.utc(anio, mes);
  while (primero.weekday != objetivo) {
    primero = primero.add(const Duration(days: 1));
  }
  return primero.add(Duration(days: 7 * (pago.semana! - 1)));
}

/// El primer día de pago estrictamente después de [despues].
DateTime siguientePago(DiaDePago pago, DateTime despues) {
  for (var i = 0; i < 3; i++) {
    final mes = DateTime.utc(despues.year, despues.month + i);
    final dia = pagoDelMes(pago, mes.year, mes.month);
    if (dia.isAfter(despues)) return dia;
  }
  throw StateError('No se encontró el siguiente día de pago.');
}

/// Las fechas de los documentos del mes anterior a [hoy] con estas fechas generales.
VistaPrevia vistaPrevia(FechasDelCliente f, DateTime hoy) {
  final periodo = DateTime.utc(hoy.year, hoy.month - 1);
  final mes = DateTime.utc(periodo.year, periodo.month + 1);
  final dias = _diasDelMes(mes.year, mes.month);
  final dia = (f.diaLimite ?? dias).clamp(1, dias);
  final limite = _alHabil(DateTime.utc(mes.year, mes.month, dia));

  DateTime? pago;
  DateTime? tolerancia;
  if (f.diaDePago case final p?) {
    pago = siguientePago(p, limite);
    final hasta = _restarHabiles(pago, f.toleranciaHabiles);
    if (hasta.isAfter(limite)) tolerancia = hasta;
  }
  return VistaPrevia(periodo: periodo, fechaLimite: limite, pago: pago, toleranciaHasta: tolerancia);
}

const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// «Jueves 7 de enero».
String fechaLarga(DateTime d) {
  final dia = DiaDePago.nombresDeDias[d.weekday - 1];
  return '${dia[0].toUpperCase()}${dia.substring(1)} ${d.day} de ${_meses[d.month - 1]}';
}

/// «7 de enero».
String fechaCorta(DateTime d) => '${d.day} de ${_meses[d.month - 1]}';

/// «diciembre de 2026».
String mesYAnio(DateTime d) => '${_meses[d.month - 1]} de ${d.year}';

/// El periodo como lo pide el servidor: «2026-12».
String periodoDe(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// Las claves de estado (ISO 3166-2:MX) y su nombre.
const estadosDeMexico = <String, String>{
  'AGU': 'Aguascalientes', 'BCN': 'Baja California', 'BCS': 'Baja California Sur', 'CAM': 'Campeche',
  'CHP': 'Chiapas', 'CHH': 'Chihuahua', 'CMX': 'Ciudad de México', 'COA': 'Coahuila', 'COL': 'Colima',
  'DUR': 'Durango', 'GUA': 'Guanajuato', 'GRO': 'Guerrero', 'HID': 'Hidalgo', 'JAL': 'Jalisco',
  'MEX': 'Estado de México', 'MIC': 'Michoacán', 'MOR': 'Morelos', 'NAY': 'Nayarit', 'NLE': 'Nuevo León',
  'OAX': 'Oaxaca', 'PUE': 'Puebla', 'QUE': 'Querétaro', 'ROO': 'Quintana Roo', 'SLP': 'San Luis Potosí',
  'SIN': 'Sinaloa', 'SON': 'Sonora', 'TAB': 'Tabasco', 'TAM': 'Tamaulipas', 'TLA': 'Tlaxcala',
  'VER': 'Veracruz', 'YUC': 'Yucatán', 'ZAC': 'Zacatecas',
};

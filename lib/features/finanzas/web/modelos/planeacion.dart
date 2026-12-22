/// **Resumen y Planeación** (Finanzas 3): cómo estás hoy y si te va a alcanzar. Sólo lo que ya
/// existe en SEVENTRA: lo calcula el servidor y aquí sólo se lee.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'deudas.dart';
import 'finanzas.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  for (final x in json as List) leer(x as Map<String, dynamic>),
];

/// Lo que se puede ver en la Planeación.
enum PlazoDePlaneacion {
  treinta(30),
  sesenta(60),
  noventa(90);

  const PlazoDePlaneacion(this.dias);

  final int dias;

  String get nombre => '$dias días';
}

/// De dónde sale un renglón: lo que entra (un cobro o un evento) o lo que sale (una deuda o una nómina).
enum OrigenEnPlaneacion {
  cobro('cobro'),
  evento('evento'),
  deuda('deuda'),
  nomina('nomina');

  const OrigenEnPlaneacion(this.codigo);

  final String codigo;

  static OrigenEnPlaneacion deCodigo(Object? codigo) =>
      values.firstWhere((o) => o.codigo == codigo, orElse: () => OrigenEnPlaneacion.deuda);

  /// Lo que entra.
  bool get entra => this == cobro || this == evento;
}

/// Lo que entra de una cuenta por cobrar o de un evento, o lo que sale para una deuda o una nómina.
class RenglonDePlaneacion {
  const RenglonDePlaneacion({
    required this.origen,
    required this.id,
    required this.folio,
    required this.nombre,
    required this.dia,
    required this.menores,
    required this.porPromesa,
    required this.tipoDeDeuda,
  });

  factory RenglonDePlaneacion.deJson(Map<String, dynamic> json) => RenglonDePlaneacion(
    origen: OrigenEnPlaneacion.deCodigo(json['source']),
    id: json['sourceId'] as String,
    folio: json['code'] as String,
    nombre: json['name'] as String,
    dia: _dia(json['on']),
    menores: json['amountMinor'] as int,
    porPromesa: json['dateReason'] == 'promesa',
    tipoDeDeuda: switch (json['kind']) {
      final String k => TipoDeDeuda.deCodigo(k),
      _ => null,
    },
  );

  final OrigenEnPlaneacion origen;

  /// Lo que entra: un cobro o un evento.
  bool get esCobro => origen.entra;

  /// La cuenta por cobrar, el evento, la deuda o la nómina.
  final String id;

  final String folio;

  /// El cliente, o el nombre de la deuda.
  final String nombre;

  final DiaDeNegocio dia;

  /// **Con signo**: lo que sale es negativo.
  final int menores;

  /// Cae ese día por su promesa de pago, no por su vencimiento.
  final bool porPromesa;

  final TipoDeDeuda? tipoDeDeuda;

  /// «Cobro · A-127 · promesa de pago», «Cobro del evento · EVT-000001», «Pago de deuda · DEU-000002».
  String get detalle => switch (origen) {
    OrigenEnPlaneacion.cobro => 'Cobro · $folio · ${porPromesa ? 'promesa de pago' : 'vence'}',
    OrigenEnPlaneacion.evento => 'Cobro del evento · $folio',
    OrigenEnPlaneacion.nomina => 'Pago de nómina · $folio',
    OrigenEnPlaneacion.deuda => '${tipoDeDeuda == TipoDeDeuda.tarjeta ? 'Pago de tarjeta' : 'Pago de deuda'} · $folio',
  };
}

/// Cuánto hay al terminar un día.
typedef DiaDePlaneacion = ({DiaDeNegocio dia, int entraMenores, int saleMenores, int quedaMenores});

DiaDePlaneacion _diaDeJson(Map<String, dynamic> json) => (
  dia: _dia(json['on']),
  entraMenores: json['inMinor'] as int,
  saleMenores: json['outMinor'] as int,
  quedaMenores: json['balanceMinor'] as int,
);

/// De lunes a domingo, recortada a lo que se ve.
typedef SemanaDePlaneacion = ({
  DiaDeNegocio desde,
  DiaDeNegocio hasta,
  int entraMenores,
  int saleMenores,
  int terminaMenores,
});

/// Un cobro o un pago de deuda que ya se pasó de su fecha: no entra en la línea.
class Atrasado {
  const Atrasado({
    required this.origen,
    required this.id,
    required this.folio,
    required this.nombre,
    required this.vencio,
    required this.menores,
    required this.diasDeAtraso,
    required this.prometido,
  });

  factory Atrasado.deJson(Map<String, dynamic> json) => Atrasado(
    origen: OrigenEnPlaneacion.deCodigo(json['source']),
    id: json['sourceId'] as String,
    folio: json['code'] as String,
    nombre: json['name'] as String,
    vencio: _dia(json['dueOn']),
    menores: json['amountMinor'] as int,
    diasDeAtraso: json['daysLate'] as int,
    prometido: DiaDeNegocio.deTexto(json['promisedOn'] as String?),
  );

  final OrigenEnPlaneacion origen;

  /// Lo que entra: un cobro o un evento.
  bool get esCobro => origen.entra;

  final String id;
  final String folio;
  final String nombre;
  final DiaDeNegocio vencio;
  final int menores;
  final int diasDeAtraso;

  /// Una promesa que no se cumplió. Nula si nunca tuvo.
  final DiaDeNegocio? prometido;
}

/// **Día por día, cuánto vas a tener**, en una moneda.
class Planeacion {
  const Planeacion({
    required this.moneda,
    required this.hoy,
    required this.hasta,
    required this.dias,
    required this.empiezaMenores,
    required this.cuentas,
    required this.entraMenores,
    required this.cobros,
    required this.saleMenores,
    required this.pagos,
    required this.terminaMenores,
    required this.masBajo,
    required this.primerNegativo,
    required this.serie,
    required this.semanas,
    required this.renglones,
    required this.teDebenAtrasado,
    required this.debesAtrasado,
  });

  factory Planeacion.deJson(Map<String, dynamic> json) => Planeacion(
    moneda: json['currency'] as String,
    hoy: _dia(json['today']),
    hasta: _dia(json['to']),
    dias: json['days'] as int,
    empiezaMenores: json['startMinor'] as int,
    cuentas: json['accountCount'] as int,
    entraMenores: json['inMinor'] as int,
    cobros: json['inCount'] as int,
    saleMenores: json['outMinor'] as int,
    pagos: json['outCount'] as int,
    terminaMenores: json['endMinor'] as int,
    masBajo: _diaDeJson(json['lowest'] as Map<String, dynamic>),
    primerNegativo: switch (json['firstNegative']) {
      final Map<String, dynamic> d => _diaDeJson(d),
      _ => null,
    },
    serie: _lista(json['series'], _diaDeJson),
    semanas: _lista(
      json['weeks'],
      (s) => (
        desde: _dia(s['from']),
        hasta: _dia(s['to']),
        entraMenores: s['inMinor'] as int,
        saleMenores: s['outMinor'] as int,
        terminaMenores: s['endMinor'] as int,
      ),
    ),
    renglones: _lista(json['entries'], RenglonDePlaneacion.deJson),
    teDebenAtrasado: _lista(json['owedToYouLate'], Atrasado.deJson),
    debesAtrasado: _lista(json['youOweLate'], Atrasado.deJson),
  );

  final String moneda;
  final DiaDeNegocio hoy;

  /// El último día que se ve: «en 30 días» es el mismo día del mes que sigue.
  final DiaDeNegocio hasta;

  final int dias;

  /// Lo que hay hoy en las cuentas activas.
  final int empiezaMenores;
  final int cuentas;

  final int entraMenores;
  final int cobros;
  final int saleMenores;
  final int pagos;
  final int terminaMenores;

  /// El día que menos hay; el primero si hay varios.
  final DiaDePlaneacion masBajo;

  /// El primer día que te quedarías en negativo. Nulo si nunca.
  final DiaDePlaneacion? primerNegativo;

  final List<DiaDePlaneacion> serie;
  final List<SemanaDePlaneacion> semanas;
  final List<RenglonDePlaneacion> renglones;
  final List<Atrasado> teDebenAtrasado;
  final List<Atrasado> debesAtrasado;

  int get teDebenAtrasadoMenores => teDebenAtrasado.fold(0, (s, a) => s + a.menores);

  int get debesAtrasadoMenores => debesAtrasado.fold(0, (s, a) => s + a.menores);

  /// Nunca baja de lo que hay hoy.
  bool get nuncaBaja => masBajo.quedaMenores >= empiezaMenores;

  List<RenglonDePlaneacion> delDia(DiaDeNegocio dia) => [
    for (final r in renglones)
      if (r.dia == dia) r,
  ];

  /// Lo que había al empezar ese día.
  int empiezaElDia(DiaDeNegocio dia) {
    final i = serie.indexWhere((d) => d.dia == dia);

    return i <= 0 ? empiezaMenores : serie[i - 1].quedaMenores;
  }
}

/// La Planeación y las monedas que se pueden elegir.
typedef PlaneacionConMonedas = ({List<String> monedas, Planeacion planeacion});

/// En qué se fue el dinero del mes. **Sin nombre** es lo que no tiene categoría.
typedef GastoDelMes = ({String? nombre, bool intereses, int menores});

/// INICIO 13A — un día del mes: lo que entró y lo gastado ese día. La suma de los días es el mes.
typedef DiaDelMes = ({DiaDeNegocio dia, int entraMenores, int gastaMenores});

/// Cómo te fue en un mes, con la regla de Categorías: un préstamo no es ingreso, y pagar una
/// deuda no es gasto, sólo sus intereses. Lo gastado con tarjeta cuenta el día que se cargó.
class ElMes {
  const ElMes({
    required this.mes,
    required this.entroMenores,
    required this.cobranzaMenores,
    required this.otrosMenores,
    required this.gastasteMenores,
    required this.tequedoMenores,
    required this.deCuentasMenores,
    required this.conTarjetaMenores,
    required this.bajasteMenores,
    required this.enQueSeFue,
    this.dias = const [],
  });

  factory ElMes.deJson(Map<String, dynamic> json) => ElMes(
    mes: _dia(json['month']),
    entroMenores: json['inMinor'] as int,
    cobranzaMenores: json['collectedMinor'] as int,
    otrosMenores: json['otherInMinor'] as int,
    gastasteMenores: json['spentMinor'] as int,
    tequedoMenores: json['keptMinor'] as int,
    deCuentasMenores: json['fromAccountsMinor'] as int,
    conTarjetaMenores: json['withCardMinor'] as int,
    bajasteMenores: json['paidDownMinor'] as int,
    enQueSeFue: _lista(
      json['spending'],
      (g) => (
        nombre: g['name'] as String?,
        intereses: g['interest'] as bool,
        menores: g['amountMinor'] as int,
      ),
    ),
    // SIN `days` (un servidor anterior a 13A) es un mes sin días, no un resumen que no se lee.
    dias: _lista(
      json['days'] ?? const [],
      (d) => (
        dia: _dia(d['date']),
        entraMenores: d['inMinor'] as int,
        gastaMenores: d['spentMinor'] as int,
      ),
    ),
  );

  /// El primer día del mes.
  final DiaDeNegocio mes;

  final int entroMenores;
  final int cobranzaMenores;
  final int otrosMenores;
  final int gastasteMenores;
  final int tequedoMenores;
  final int deCuentasMenores;
  final int conTarjetaMenores;
  final int bajasteMenores;
  final List<GastoDelMes> enQueSeFue;

  /// Los días con algo, del primero al último. Vacío si el servidor no los mandó.
  final List<DiaDelMes> dias;

  /// «70 % de lo que entró». Nulo sin ingresos: un porcentaje de nada no dice nada.
  int? get porcentajeQueQuedo =>
      entroMenores <= 0 ? null : (tequedoMenores * 100 / entroMenores).round();
}

/// Cómo estás hoy en una moneda.
class ResumenDeMoneda {
  const ResumenDeMoneda({
    required this.moneda,
    required this.teDebenMenores,
    required this.cuentasPorCobrar,
    required this.debesMenores,
    required this.deudas,
    required this.proximos30,
    required this.mes,
    required this.cuentas,
  });

  factory ResumenDeMoneda.deJson(Map<String, dynamic> json) => ResumenDeMoneda(
    moneda: json['currency'] as String,
    teDebenMenores: json['owedToYouMinor'] as int,
    cuentasPorCobrar: json['owedToYouCount'] as int,
    debesMenores: json['youOweMinor'] as int,
    deudas: json['debtCount'] as int,
    proximos30: Planeacion.deJson(json['next30'] as Map<String, dynamic>),
    mes: ElMes.deJson(json['month'] as Map<String, dynamic>),
    cuentas: _lista(json['accounts'], CuentaFinanciera.deJson),
  );

  final String moneda;
  final int teDebenMenores;
  final int cuentasPorCobrar;
  final int debesMenores;
  final int deudas;
  final Planeacion proximos30;
  final ElMes mes;
  final List<CuentaFinanciera> cuentas;

  /// Lo que tienes hoy en tus cuentas activas.
  int get tienesMenores => proximos30.empiezaMenores;
}

/// El Resumen: pesos va primero y siempre está.
class ResumenDeFinanzas {
  const ResumenDeFinanzas({required this.hoy, required this.mes, required this.monedas});

  factory ResumenDeFinanzas.deJson(Map<String, dynamic> json) => ResumenDeFinanzas(
    hoy: _dia(json['today']),
    mes: _dia(json['month']),
    monedas: _lista(json['currencies'], ResumenDeMoneda.deJson),
  );

  final DiaDeNegocio hoy;
  final DiaDeNegocio mes;
  final List<ResumenDeMoneda> monedas;

  ResumenDeMoneda get enPesos => monedas.first;

  /// Las demás, sólo si tienen algo: una moneda sin nada no se enseña.
  List<ResumenDeMoneda> get enOtras => [
    for (final m in monedas.skip(1))
      if (m.tienesMenores != 0 || m.teDebenMenores != 0 || m.debesMenores != 0) m,
  ];
}

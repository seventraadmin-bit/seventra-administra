/// **SEVENTRA CUMPLE · 5B (0117)**: el personal del servicio y su cruce del mes.
///
/// Los nombres de los campos son los del servidor (`CumpleWorkerRow`, `CumpleStaffMember`,
/// `CumpleWorkerDetail`, `CumpleImportResult`, `CumpleClientMonth`). La CURP y el seguro social
/// completos sólo llegan al abrir «Editar»; la lista trae los últimos dígitos.
library;

import 'package:flutter/foundation.dart';

DateTime? _dia(Object? valor) => valor is String ? DateTime.tryParse(valor) : null;

String _texto(Object? valor) => valor is String ? valor : '';

bool _si(Object? valor) => valor == true;

/// Cómo se le paga: la clave del servidor y lo que se lee.
const List<(String, String)> nominasDeCumple = [
  ('semanal', 'Semanal'),
  ('catorcenal', 'Catorcenal'),
  ('quincenal', 'Quincenal'),
  ('mensual', 'Mensual'),
];

const List<(String, String)> contratosDeCumple = [
  ('indeterminado', 'Tiempo indeterminado'),
  ('determinado', 'Tiempo determinado'),
  ('obra', 'Obra determinada'),
];

String nombreDe(List<(String, String)> lista, String clave) =>
    lista.firstWhere((e) => e.$1 == clave, orElse: () => (clave, clave)).$2;

/// Cómo se ve el resultado del mes en una sola etiqueta (imagen de «Personal»).
enum VeredictoDelMes { cuadra, noCuadra, esperando }

/// El cruce de una persona en un mes: cuatro revisiones y su resultado.
@immutable
class CruceDelMes {
  const CruceDelMes({
    required this.periodo,
    required this.recibo,
    required this.imss,
    required this.banco,
    required this.salario,
    required this.resultado,
  });

  factory CruceDelMes.deJson(Map<String, dynamic> j) => CruceDelMes(
    periodo: _texto(j['period']),
    recibo: _texto(j['payrollReceipt']),
    imss: _texto(j['imssPayment']),
    banco: _texto(j['bankPayment']),
    salario: _texto(j['imssSalary']),
    resultado: _texto(j['result']),
  );

  final String periodo;

  /// si · falta · esperando
  final String recibo;

  /// si · no_aparece · esperando
  final String imss;

  /// si · falta · esperando · no_aplica
  final String banco;

  /// si · menor · esperando · no_aplica
  final String salario;

  /// cuadra · no_cuadra · esperando
  final String resultado;

  VeredictoDelMes get veredicto => switch (resultado) {
    'cuadra' => VeredictoDelMes.cuadra,
    'no_cuadra' => VeredictoDelMes.noCuadra,
    _ => VeredictoDelMes.esperando,
  };

  /// La razón principal, en palabras: lo primero que no cuadra.
  String get enPalabras => switch (this) {
    _ when resultado == 'cuadra' => 'Cuadra',
    _ when recibo == 'falta' => 'Falta recibo',
    _ when imss == 'no_aparece' => 'No aparece en el IMSS',
    _ when banco == 'falta' => 'Falta en el banco',
    _ when salario == 'menor' => 'Salario menor en el IMSS',
    _ when recibo == 'esperando' => 'Esperando recibos',
    _ when imss == 'esperando' => 'Esperando la cédula del IMSS',
    _ => 'Esperando el banco',
  };
}

/// Una persona en un servicio, como la ve el proveedor.
@immutable
class PersonaDelServicio {
  const PersonaDelServicio({
    required this.asignacionId,
    required this.personaId,
    required this.nombres,
    required this.apellidos,
    required this.puesto,
    required this.nomina,
    required this.contrato,
    required this.rfcFinal,
    required this.nssFinal,
    required this.desde,
    required this.hasta,
    required this.tieneAlta,
    required this.mes,
  });

  factory PersonaDelServicio.deJson(Map<String, dynamic> j) => PersonaDelServicio(
    asignacionId: _texto(j['assignmentId']),
    personaId: _texto(j['workerId']),
    nombres: _texto(j['givenNames']),
    apellidos: _texto(j['lastNames']),
    puesto: _texto(j['position']),
    nomina: _texto(j['payFrequency']),
    contrato: _texto(j['contractType']),
    rfcFinal: _texto(j['rfcTail']),
    nssFinal: _texto(j['nssTail']),
    desde: _dia(j['startsOn']),
    hasta: _dia(j['endsOn']),
    tieneAlta: _si(j['hasImssRegistration']),
    mes: switch (j['month']) {
      final Map<String, dynamic> m => CruceDelMes.deJson(m),
      _ => null,
    },
  );

  final String asignacionId;
  final String personaId;
  final String nombres;
  final String apellidos;
  final String puesto;
  final String nomina;
  final String contrato;
  final String rfcFinal;
  final String nssFinal;
  final DateTime? desde;
  final DateTime? hasta;
  final bool tieneAlta;
  final CruceDelMes? mes;

  String get nombre => '$nombres $apellidos'.trim();

  /// «RFC ••• AB1 · NSS •••• 6610»: nunca el dato completo en la lista.
  String get identificacion => 'RFC •••$rfcFinal · NSS ••••$nssFinal';
}

/// Una persona del personal del proveedor, para «Traer de mi personal».
@immutable
class PersonaDelPersonal {
  const PersonaDelPersonal({
    required this.personaId,
    required this.nombre,
    required this.puesto,
    required this.identificacion,
    required this.servicios,
    required this.enEsteServicio,
    required this.tieneAlta,
  });

  factory PersonaDelPersonal.deJson(Map<String, dynamic> j) => PersonaDelPersonal(
    personaId: _texto(j['workerId']),
    nombre: '${_texto(j['givenNames'])} ${_texto(j['lastNames'])}'.trim(),
    puesto: _texto(j['position']),
    identificacion: 'RFC •••${_texto(j['rfcTail'])} · NSS ••••${_texto(j['nssTail'])}',
    servicios: (j['services'] as num?)?.toInt() ?? 0,
    enEsteServicio: _si(j['inThisService']),
    tieneAlta: _si(j['hasImssRegistration']),
  );

  final String personaId;
  final String nombre;
  final String puesto;
  final String identificacion;
  final int servicios;
  final bool enEsteServicio;
  final bool tieneAlta;
}

/// Lo que se escribe al agregar o editar a una persona; también lo que se abre en «Editar».
@immutable
class DatosDePersona {
  const DatosDePersona({
    this.nombres = '',
    this.apellidos = '',
    this.rfc = '',
    this.curp = '',
    this.nss = '',
    this.puesto = '',
    this.nomina = 'quincenal',
    this.contrato = 'indeterminado',
    this.salarioDiario,
    this.desde,
  });

  factory DatosDePersona.deJson(Map<String, dynamic> j) => DatosDePersona(
    nombres: _texto(j['givenNames']),
    apellidos: _texto(j['lastNames']),
    rfc: _texto(j['rfc']),
    curp: _texto(j['curp']),
    nss: _texto(j['nss']),
    puesto: _texto(j['position']),
    nomina: _texto(j['payFrequency']),
    contrato: _texto(j['contractType']),
    salarioDiario: (j['dailySalary'] as num?)?.toDouble(),
  );

  final String nombres;
  final String apellidos;
  final String rfc;
  final String curp;
  final String nss;
  final String puesto;
  final String nomina;
  final String contrato;
  final double? salarioDiario;
  final DateTime? desde;

  Map<String, dynamic> get json => {
    'givenNames': nombres.trim(),
    'lastNames': apellidos.trim(),
    'rfc': rfc.trim(),
    'curp': curp.trim(),
    'nss': nss.trim(),
    'position': puesto.trim(),
    'payFrequency': nomina,
    'contractType': contrato,
    if (salarioDiario case final s?) 'dailySalary': s,
    if (desde case final d?) 'startsOn': claveDeDia(d),
  };
}

String claveDeDia(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Un renglón del Excel y qué pasa con él.
@immutable
class RenglonDeCarga {
  const RenglonDeCarga({required this.fila, required this.nombre, required this.resultado, required this.razon});

  factory RenglonDeCarga.deJson(Map<String, dynamic> j) => RenglonDeCarga(
    fila: (j['row'] as num?)?.toInt() ?? 0,
    nombre: _texto(j['name']),
    resultado: _texto(j['result']),
    razon: _texto(j['reason']),
  );

  final int fila;
  final String nombre;

  /// bien · error · ya_estaba
  final String resultado;
  final String razon;
}

/// Lo que dice la carga con Excel antes (o después) de guardar.
@immutable
class ResultadoDeCarga {
  const ResultadoDeCarga({
    required this.listas,
    required this.conError,
    required this.yaEstaban,
    required this.guardada,
    required this.renglones,
  });

  factory ResultadoDeCarga.deJson(Map<String, dynamic> j) => ResultadoDeCarga(
    listas: (j['ready'] as num?)?.toInt() ?? 0,
    conError: (j['errors'] as num?)?.toInt() ?? 0,
    yaEstaban: (j['already'] as num?)?.toInt() ?? 0,
    guardada: _si(j['saved']),
    renglones: [
      if (j['rows'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) RenglonDeCarga.deJson(x),
    ],
  );

  final int listas;
  final int conError;
  final int yaEstaban;
  final bool guardada;
  final List<RenglonDeCarga> renglones;
}

/// Una persona del servicio como la ve el cliente: sin CURP ni seguro social completos.
@immutable
class PersonaParaElCliente {
  const PersonaParaElCliente({
    required this.nombre,
    required this.puesto,
    required this.desde,
    required this.hasta,
    required this.tieneAlta,
    required this.mes,
  });

  factory PersonaParaElCliente.deJson(Map<String, dynamic> j) => PersonaParaElCliente(
    nombre: '${_texto(j['givenNames'])} ${_texto(j['lastNames'])}'.trim(),
    puesto: _texto(j['position']),
    desde: _dia(j['startsOn']),
    hasta: _dia(j['endsOn']),
    tieneAlta: _si(j['hasImssRegistration']),
    mes: switch (j['month']) {
      final Map<String, dynamic> m => CruceDelMes.deJson(m),
      _ => null,
    },
  );

  final String nombre;
  final String puesto;
  final DateTime? desde;
  final DateTime? hasta;
  final bool tieneAlta;
  final CruceDelMes? mes;
}

/// El cruce del mes de un servicio, para el cliente (imagen 11).
@immutable
class CruceDelServicio {
  const CruceDelServicio({required this.personas, required this.fueraDeLaLista});

  factory CruceDelServicio.deJson(Map<String, dynamic> j) => CruceDelServicio(
    personas: [
      if (j['items'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) PersonaParaElCliente.deJson(x),
    ],
    fueraDeLaLista: (j['outsideList'] as num?)?.toInt() ?? 0,
  );

  final List<PersonaParaElCliente> personas;
  final int fueraDeLaLista;

  int get noCuadran => personas.where((p) => p.mes?.veredicto == VeredictoDelMes.noCuadra).length;
}

/// Personal · etapa 6 (consultar): lo que el servidor contesta de la plantilla, del
/// expediente y de las bajas. Sólo lectura.
///
/// Los nombres de los campos JSON son los del contrato (`docs/contrato-web/empleados.json`
/// y las rutas `/personnel/*`); aquí se leen y no se recalculan.
library;

import '../../../../core/fechas/dia_de_negocio.dart';

DiaDeNegocio _dia(Object? texto) => DiaDeNegocio.deTexto(texto as String?)!;
DiaDeNegocio? _diaONulo(Object? texto) => DiaDeNegocio.deTexto(texto as String?);

/// A qué plantilla pertenece alguien: la regla única del servidor.
enum Plantilla {
  operativa('operativa', 'Operativa'),
  administrativa('administrativa', 'Administrativa'),
  desconocida('desconocida', 'Sin plantilla');

  const Plantilla(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static Plantilla? deCodigo(String? codigo) =>
      Plantilla.values.where((p) => p.codigo == codigo).firstOrNull;
}

/// Un renglón de la lista de empleados (y la cabecera del expediente).
class EmpleadoDeLaLista {
  const EmpleadoDeLaLista({
    required this.id,
    required this.numero,
    required this.personaId,
    required this.nombreCompleto,
    required this.estaActivo,
    this.ingreso,
    this.ultimaBaja,
    this.puestoId,
    this.puesto,
    this.tipoDePuesto,
    this.sucursalId,
    this.sucursal,
    this.servicioId,
    this.servicio,
    this.municipio,
    this.estado,
    this.turnoId,
    this.turno,
    this.plantilla,
    this.estaAsignado = false,
    this.fotoId,
  });

  factory EmpleadoDeLaLista.deJson(Map<String, dynamic> j) => EmpleadoDeLaLista(
    id: j['id'] as String,
    numero: j['employeeNumber'] as int,
    personaId: j['personId'] as String,
    nombreCompleto: j['fullName'] as String,
    estaActivo: j['isActive'] as bool,
    ingreso: _diaONulo(j['currentPeriodStartedOn']),
    ultimaBaja: _diaONulo(j['lastPeriodEndedOn']),
    puestoId: j['positionId'] as String?,
    puesto: j['positionName'] as String?,
    tipoDePuesto: j['positionKind'] as String?,
    sucursalId: j['branchId'] as String?,
    sucursal: j['branchName'] as String?,
    servicioId: j['serviceId'] as String?,
    servicio: j['serviceName'] as String?,
    municipio: j['serviceMunicipality'] as String?,
    estado: j['serviceState'] as String?,
    turnoId: j['shiftModalityId'] as String?,
    turno: j['shiftModalityName'] as String?,
    plantilla: Plantilla.deCodigo(j['staffing'] as String?),
    estaAsignado: j['isAssigned'] as bool? ?? false,
    fotoId: j['photoFileId'] as String?,
  );

  final String id;
  final int numero;
  final String personaId;
  final String nombreCompleto;
  final bool estaActivo;

  /// El inicio del periodo abierto. Nulo si ya no trabaja aquí.
  final DiaDeNegocio? ingreso;
  final DiaDeNegocio? ultimaBaja;

  final String? puestoId;
  final String? puesto;
  final String? tipoDePuesto;
  final String? sucursalId;
  final String? sucursal;
  final String? servicioId;
  final String? servicio;
  final String? municipio;
  final String? estado;
  final String? turnoId;
  final String? turno;
  final Plantilla? plantilla;
  final bool estaAsignado;

  /// La foto vigente. Nula: se ven sus iniciales.
  final String? fotoId;

  /// «Plaza Norte», «Matriz» o nulo si no tiene destino.
  String? get dondeTrabaja => servicio ?? sucursal;

  /// «Monterrey, N.L.» bajo el servicio; «Administrativo» bajo una sucursal.
  String? get dondeQueda => switch ((servicio, sucursal)) {
    (final String _, _) => [municipio, estado].whereType<String>().join(', '),
    (null, final String _) => 'Sucursal',
    _ => null,
  };
}

class PaginaDeEmpleados {
  const PaginaDeEmpleados(this.empleados, this.siguiente);

  factory PaginaDeEmpleados.deJson(Map<String, dynamic> j) => PaginaDeEmpleados(
    [for (final e in j['items'] as List) EmpleadoDeLaLista.deJson(e as Map<String, dynamic>)],
    j['nextCursor'] as String?,
  );

  final List<EmpleadoDeLaLista> empleados;

  /// Nulo: no hay más.
  final String? siguiente;
}

/// Los filtros de la lista. Todos viajan al servidor: la lista pagina, y filtrar una página
/// no es filtrar la plantilla.
class FiltrosDeEmpleados {
  const FiltrosDeEmpleados({
    this.texto,
    this.asignacion,
    this.plantilla,
    this.servicioId,
    this.turnoId,
    this.puestoId,
  });

  final String? texto;
  final String? puestoId;

  /// `assigned` o `unassigned`.
  final String? asignacion;
  final Plantilla? plantilla;
  final String? servicioId;
  final String? turnoId;

  bool get hayAlguno =>
      (texto?.trim().isNotEmpty ?? false) ||
      asignacion != null ||
      plantilla != null ||
      servicioId != null ||
      turnoId != null ||
      puestoId != null;

  FiltrosDeEmpleados con({
    String? Function()? texto,
    String? Function()? asignacion,
    Plantilla? Function()? plantilla,
    String? Function()? servicioId,
    String? Function()? turnoId,
    String? Function()? puestoId,
  }) => FiltrosDeEmpleados(
    texto: texto == null ? this.texto : texto(),
    asignacion: asignacion == null ? this.asignacion : asignacion(),
    plantilla: plantilla == null ? this.plantilla : plantilla(),
    servicioId: servicioId == null ? this.servicioId : servicioId(),
    turnoId: turnoId == null ? this.turnoId : turnoId(),
    puestoId: puestoId == null ? this.puestoId : puestoId(),
  );

  Map<String, String> get enConsulta => {
    'status': 'active',
    if (texto?.trim() case final t? when t.isNotEmpty) 'query': t,
    if (asignacion case final a?) 'assignment': a,
    if (plantilla case final p?) 'staffing': p.codigo,
    if (servicioId case final s?) 'serviceId': s,
    if (turnoId case final t?) 'shiftModalityId': t,
    if (puestoId case final p?) 'positionId': p,
  };
}

class ConteoDePlantilla {
  const ConteoDePlantilla(this.activos, this.asignados, this.lugares);

  factory ConteoDePlantilla.deJson(Map<String, dynamic> j) =>
      ConteoDePlantilla(j['active'] as int, j['assigned'] as int, j['places'] as int);

  final int activos;
  final int asignados;

  /// Servicios en la operativa; sucursales en la administrativa.
  final int lugares;
}

class EntradaReciente {
  const EntradaReciente(this.empleadoId, this.numero, this.nombre, this.dia);

  factory EntradaReciente.deJson(Map<String, dynamic> j) => EntradaReciente(
    j['employeeId'] as String,
    j['employeeNumber'] as int,
    j['fullName'] as String,
    _dia(j['on']),
  );

  final String empleadoId;
  final int numero;
  final String nombre;
  final DiaDeNegocio dia;
}

/// El encabezado de «Empleados».
class ResumenDePlantilla {
  const ResumenDePlantilla({
    required this.hoy,
    required this.activos,
    required this.asignados,
    required this.sinAsignar,
    required this.operativa,
    required this.administrativa,
    required this.sinPlantilla,
    required this.entraronEsteMes,
    required this.entradas,
    required this.bajasEsteMes,
  });

  factory ResumenDePlantilla.deJson(Map<String, dynamic> j) => ResumenDePlantilla(
    hoy: _dia(j['today']),
    activos: j['active'] as int,
    asignados: j['assigned'] as int,
    sinAsignar: j['unassigned'] as int,
    operativa: ConteoDePlantilla.deJson(j['operational'] as Map<String, dynamic>),
    administrativa: ConteoDePlantilla.deJson(j['administrative'] as Map<String, dynamic>),
    sinPlantilla: j['unknownStaffing'] as int,
    entraronEsteMes: j['hiresThisMonth'] as int,
    entradas: [
      for (final e in j['recentHires'] as List) EntradaReciente.deJson(e as Map<String, dynamic>),
    ],
    bajasEsteMes: j['terminationsThisMonth'] as int,
  );

  final DiaDeNegocio hoy;
  final int activos;
  final int asignados;
  final int sinAsignar;
  final ConteoDePlantilla operativa;
  final ConteoDePlantilla administrativa;
  final int sinPlantilla;
  final int entraronEsteMes;
  final List<EntradaReciente> entradas;
  final int bajasEsteMes;

  /// Redondeado. Sin activos no hay porcentaje que decir.
  int? get porcentajeAsignado => activos == 0 ? null : (asignados * 100 / activos).round();
}

// ===========================================================================
// Bajas
// ===========================================================================

/// Una baja: un periodo cerrado, con lo que hacía AL SALIR.
class Baja {
  const Baja({
    required this.periodoId,
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    required this.ingreso,
    required this.salida,
    required this.dias,
    required this.motivo,
    required this.avisaAlRecontratar,
    required this.esTemprana,
    this.codigoDeMotivo,
    this.observaciones,
    this.puesto,
    this.servicioId,
    this.servicio,
    this.sucursal,
    this.turno,
    this.fotoId,
  });

  factory Baja.deJson(Map<String, dynamic> j) => Baja(
    fotoId: j['photoFileId'] as String?,
    periodoId: j['periodId'] as String,
    empleadoId: j['employeeId'] as String,
    numero: j['employeeNumber'] as int,
    nombre: j['fullName'] as String,
    ingreso: _dia(j['startedOn']),
    salida: _dia(j['endedOn']),
    dias: j['daysWorked'] as int,
    codigoDeMotivo: j['reasonCode'] as String?,
    motivo: j['reasonName'] as String? ?? 'Sin motivo',
    avisaAlRecontratar: j['generatesRehireWarning'] as bool,
    esTemprana: j['isEarly'] as bool,
    observaciones: j['notes'] as String?,
    puesto: j['positionName'] as String?,
    servicioId: j['serviceId'] as String?,
    servicio: j['serviceName'] as String?,
    sucursal: j['branchName'] as String?,
    turno: j['shiftModalityName'] as String?,
  );

  final String periodoId;
  final String empleadoId;
  final int numero;
  final String nombre;
  final DiaDeNegocio ingreso;
  final DiaDeNegocio salida;
  final int dias;
  final String? codigoDeMotivo;
  final String motivo;
  final bool avisaAlRecontratar;
  final bool esTemprana;
  final String? observaciones;
  final String? puesto;
  final String? servicioId;
  final String? servicio;
  final String? sucursal;
  final String? turno;
  final String? fotoId;

  /// «Guardia · Plaza Norte», como estaba al salir.
  String get hacia => [puesto, servicio ?? sucursal].whereType<String>().join(' · ');
}

class BajasPorMes {
  const BajasPorMes(this.anio, this.mes, this.cuantas);
  final int anio;
  final int mes;
  final int cuantas;
}

class BajasPorMotivo {
  const BajasPorMotivo(this.codigo, this.nombre, this.cuantas);
  final String? codigo;
  final String nombre;
  final int cuantas;
}

class TramoDePermanencia {
  const TramoDePermanencia(this.codigo, this.cuantas);
  final String codigo;
  final int cuantas;

  String get nombre => switch (codigo) {
    'menos_de_30_dias' => 'Menos de 30 días',
    '1_a_3_meses' => '1 a 3 meses',
    '3_a_6_meses' => '3 a 6 meses',
    '6_a_12_meses' => '6 a 12 meses',
    'mas_de_1_ano' => 'Más de 1 año',
    _ => codigo,
  };

  bool get esTemprano => codigo == 'menos_de_30_dias';
}

class BajasDeUnServicio {
  const BajasDeUnServicio(this.servicioId, this.nombre, this.cuantas, this.diasPromedio, this.motivo);
  final String servicioId;
  final String nombre;
  final int cuantas;
  final double diasPromedio;
  final String? motivo;
}

class InformeDeBajas {
  const InformeDeBajas({
    required this.desde,
    required this.hasta,
    required this.cuantas,
    required this.activosAlInicio,
    required this.activosAlCierre,
    required this.rotacion,
    required this.diasPromedio,
    required this.tempranas,
    required this.porMes,
    required this.porMotivo,
    required this.porPermanencia,
    required this.servicios,
    required this.bajas,
    required this.cortada,
  });

  factory InformeDeBajas.deJson(Map<String, dynamic> j) => InformeDeBajas(
    desde: _dia(j['from']),
    hasta: _dia(j['to']),
    cuantas: j['count'] as int,
    activosAlInicio: j['headcountAtStart'] as int,
    activosAlCierre: j['headcountAtEnd'] as int,
    rotacion: (j['rotationPercent'] as num?)?.toDouble(),
    diasPromedio: (j['averageStayDays'] as num?)?.toDouble(),
    tempranas: j['earlyCount'] as int,
    porMes: [
      for (final m in (j['byMonth'] as List).cast<Map<String, dynamic>>())
        BajasPorMes(m['year'] as int, m['month'] as int, m['count'] as int),
    ],
    porMotivo: [
      for (final m in (j['byReason'] as List).cast<Map<String, dynamic>>())
        BajasPorMotivo(m['code'] as String?, m['name'] as String, m['count'] as int),
    ],
    porPermanencia: [
      for (final t in (j['byStay'] as List).cast<Map<String, dynamic>>())
        TramoDePermanencia(t['code'] as String, t['count'] as int),
    ],
    servicios: [
      for (final s in (j['topServices'] as List).cast<Map<String, dynamic>>())
        BajasDeUnServicio(
          s['serviceId'] as String,
          s['serviceName'] as String,
          s['count'] as int,
          (s['averageStayDays'] as num).toDouble(),
          s['topReasonName'] as String?,
        ),
    ],
    bajas: [for (final b in j['items'] as List) Baja.deJson(b as Map<String, dynamic>)],
    cortada: j['itemsTruncated'] as bool,
  );

  final DiaDeNegocio desde;
  final DiaDeNegocio hasta;
  final int cuantas;
  final int activosAlInicio;
  final int activosAlCierre;

  /// Nula: sin plantilla promedio no hay rotación que decir.
  final double? rotacion;
  final double? diasPromedio;
  final int tempranas;
  final List<BajasPorMes> porMes;
  final List<BajasPorMotivo> porMotivo;
  final List<TramoDePermanencia> porPermanencia;
  final List<BajasDeUnServicio> servicios;
  final List<Baja> bajas;
  final bool cortada;

  /// En meses, con la regla de RISEG One: días ÷ 30.44.
  double? get mesesPromedio => diasPromedio == null ? null : diasPromedio! / 30.44;

  double get plantillaPromedio => (activosAlInicio + activosAlCierre) / 2;
}

// ===========================================================================
// Expediente
// ===========================================================================

class Domicilio {
  const Domicilio({
    required this.calle,
    required this.exterior,
    required this.colonia,
    required this.municipio,
    required this.estado,
    required this.codigoPostal,
    this.interior,
    this.ciudad,
    this.referencias,
  });

  factory Domicilio.deJson(Map<String, dynamic> j) => Domicilio(
    calle: j['street'] as String,
    exterior: j['exteriorNumber'] as String,
    interior: j['interiorNumber'] as String?,
    colonia: j['neighborhood'] as String,
    municipio: j['municipality'] as String,
    ciudad: j['city'] as String?,
    estado: j['state'] as String,
    codigoPostal: j['postalCode'] as String,
    referencias: j['landmarks'] as String?,
  );

  final String calle;
  final String exterior;
  final String? interior;
  final String colonia;
  final String municipio;
  final String? ciudad;
  final String estado;
  final String codigoPostal;
  final String? referencias;

  List<String> get renglones => [
    '$calle $exterior${interior == null ? '' : ', int. $interior'}',
    // «Col.» sólo si no lo escribieron ya (ronda del 17-dic-2026: salía «Col. Col. Centro»).
    if (RegExp(r'^\s*col(\.|onia)?\s', caseSensitive: false).hasMatch(colonia)) colonia else 'Col. $colonia',
    '$municipio, $estado $codigoPostal',
  ];
}

/// La persona: identidad y contacto, como los da `GET /people/{id}` con `personal.read`.
class DatosDeLaPersona {
  const DatosDeLaPersona({
    required this.nombreCompleto,
    required this.sexo,
    required this.nacimiento,
    required this.estadoCivil,
    required this.nacionalidad,
    this.curp,
    this.rfc,
    this.nss,
    this.telefono,
    this.correo,
    this.domicilio,
    this.asignacionDesde,
    this.emergenciaNombre,
    this.emergenciaTelefono,
    this.emergenciaParentesco,
    this.nombres,
    this.apellidoPaterno,
    this.apellidoMaterno,
    this.notas,
  });

  factory DatosDeLaPersona.deJson(Map<String, dynamic> j) {
    final p = j['person'] as Map<String, dynamic>;
    final asignacion = j['currentAssignment'] as Map<String, dynamic>?;

    return DatosDeLaPersona(
      nombreCompleto: p['fullName'] as String,
      sexo: p['sex'] as String,
      nacimiento: _dia(p['birthDate']),
      estadoCivil: p['maritalStatus'] as String,
      nacionalidad: p['nationality'] as String,
      curp: p['curp'] as String?,
      rfc: p['rfc'] as String?,
      nss: p['nss'] as String?,
      telefono: p['phone'] as String?,
      correo: p['email'] as String?,
      domicilio: switch (j['address']) {
        final Map<String, dynamic> d => Domicilio.deJson(d),
        _ => null,
      },
      asignacionDesde: _diaONulo(asignacion?['startedOn']),
      // TOLERANTE: un motor anterior a la etapa 6 no los manda.
      emergenciaNombre: p['emergencyContactName'] as String?,
      emergenciaTelefono: p['emergencyContactPhone'] as String?,
      emergenciaParentesco: p['emergencyContactRelation'] as String?,
      // PERSONAL 7A — para corregir. TOLERANTE: un motor anterior no los manda, y sin ellos
      // el botón Corregir no aparece.
      nombres: p['firstNames'] as String?,
      apellidoPaterno: p['lastNamePaternal'] as String?,
      apellidoMaterno: p['lastNameMaternal'] as String?,
      notas: p['notes'] as String?,
    );
  }

  final String nombreCompleto;
  final String sexo;
  final DiaDeNegocio nacimiento;
  final String estadoCivil;
  final String nacionalidad;
  final String? curp;
  final String? rfc;
  final String? nss;
  final String? telefono;
  final String? correo;
  final Domicilio? domicilio;

  /// Desde cuándo está en su destino de hoy.
  final DiaDeNegocio? asignacionDesde;

  final String? emergenciaNombre;
  final String? emergenciaTelefono;
  final String? emergenciaParentesco;

  /// Cada parte del nombre y las notas, tal como están: corregir manda la persona entera.
  final String? nombres;
  final String? apellidoPaterno;
  final String? apellidoMaterno;
  final String? notas;

  /// Sin las partes del nombre no se puede corregir sin inventarlas.
  bool get sePuedeCorregir => nombres != null && apellidoPaterno != null;

  /// «Martha Lugo (madre) · 8198765432»; nulo si no se capturó.
  String? get enCasoDeEmergencia {
    final nombre = switch ((emergenciaNombre, emergenciaParentesco)) {
      (final n?, final p?) when p.isNotEmpty => '$n ($p)',
      (final n?, _) => n,
      _ => null,
    };
    final partes = [
      if (nombre case final n? when n.isNotEmpty) n,
      if (emergenciaTelefono case final t? when t.isNotEmpty) t,
    ];

    return partes.isEmpty ? null : partes.join(' · ');
  }

  String get sexoEnPantalla => switch (sexo) {
    'masculino' => 'Masculino',
    'femenino' => 'Femenino',
    _ => sexo,
  };

  String get estadoCivilEnPantalla => switch (estadoCivil) {
    'soltero' => 'Soltero',
    'casado' => 'Casado',
    'divorciado' => 'Divorciado',
    'viudo' => 'Viudo',
    'union_libre' => 'Unión libre',
    _ => estadoCivil,
  };
}

/// Un periodo laboral con lo último que hizo en él.
class PeriodoLaboral {
  const PeriodoLaboral({
    required this.id,
    required this.ingreso,
    required this.dias,
    required this.avisaAlRecontratar,
    this.salida,
    this.motivo,
    this.observaciones,
    this.puesto,
    this.servicio,
    this.sucursal,
    this.turno,
  });

  factory PeriodoLaboral.deJson(Map<String, dynamic> j) => PeriodoLaboral(
    id: j['periodId'] as String,
    ingreso: _dia(j['startedOn']),
    salida: _diaONulo(j['endedOn']),
    dias: j['daysWorked'] as int,
    motivo: j['reasonName'] as String?,
    avisaAlRecontratar: j['generatesRehireWarning'] as bool,
    observaciones: j['notes'] as String?,
    puesto: j['positionName'] as String?,
    servicio: j['serviceName'] as String?,
    sucursal: j['branchName'] as String?,
    turno: j['shiftModalityName'] as String?,
  );

  final String id;
  final DiaDeNegocio ingreso;
  final DiaDeNegocio? salida;
  final int dias;
  final String? motivo;
  final bool avisaAlRecontratar;
  final String? observaciones;
  final String? puesto;
  final String? servicio;
  final String? sucursal;
  final String? turno;

  bool get estaAbierto => salida == null;

  String get hacia => [puesto, servicio ?? sucursal, turno].whereType<String>().join(' · ');
}

class Antecedente {
  const Antecedente(this.motivo, this.dia, this.observaciones);

  factory Antecedente.deJson(Map<String, dynamic> j) =>
      Antecedente(j['reasonName'] as String, _dia(j['endedOn']), j['notes'] as String?);

  final String motivo;
  final DiaDeNegocio dia;
  final String? observaciones;
}

class DocumentoDelEmpleado {
  const DocumentoDelEmpleado({
    required this.id,
    required this.tipo,
    required this.vigente,
    this.numero,
    this.vence,
    this.tipoDeArchivo,
  });

  factory DocumentoDelEmpleado.deJson(Map<String, dynamic> j) => DocumentoDelEmpleado(
    id: j['id'] as String,
    tipo: j['documentType'] as String,
    vigente: j['isCurrent'] as bool,
    numero: j['documentNumber'] as String?,
    vence: _diaONulo(j['expiresOn']),
    tipoDeArchivo: j['contentType'] as String?,
  );

  final String id;

  /// El código; el nombre sale del catálogo.
  final String tipo;
  final bool vigente;
  final String? numero;
  final DiaDeNegocio? vence;
  final String? tipoDeArchivo;
}

class FichaEmitida {
  const FichaEmitida(this.id, this.folio, this.emitida);

  factory FichaEmitida.deJson(Map<String, dynamic> j) =>
      FichaEmitida(j['id'] as String, j['folio'] as String, DateTime.parse(j['issuedAt'] as String));

  final String id;
  final String folio;
  final DateTime emitida;
}

class Evaluacion {
  const Evaluacion({
    required this.tipo,
    required this.dia,
    required this.activa,
    required this.sustancias,
    this.resumen,
  });

  factory Evaluacion.deJson(Map<String, dynamic> j) => Evaluacion(
    tipo: j['evaluationType'] as String,
    dia: _dia(j['evaluatedOn']),
    activa: j['isActive'] as bool,
    resumen: j['summary'] as String?,
    sustancias: [
      for (final s in (j['substances'] as List).cast<Map<String, dynamic>>())
        (sustancia: s['substance'] as String, resultado: s['result'] as String),
    ],
  );

  final String tipo;
  final DiaDeNegocio dia;
  final bool activa;
  final String? resumen;
  final List<({String sustancia, String resultado})> sustancias;

  String get nombre => switch (tipo) {
    'psychological' => 'Perfil psicológico',
    'socioeconomic' => 'Estudio socioeconómico',
    'drug_test' => 'Antidoping',
    _ => tipo,
  };
}

class DatosBancarios {
  const DatosBancarios({required this.banco, this.cuenta, this.clabe});

  factory DatosBancarios.deJson(Map<String, dynamic> j) => DatosBancarios(
    banco: j['bankOtherName'] as String? ?? j['bankName'] as String,
    cuenta: j['accountNumberMasked'] as String?,
    clabe: j['clabeMasked'] as String?,
  );

  final String banco;
  final String? cuenta;
  final String? clabe;

  String get enPantalla => [
    banco,
    if (clabe case final c?) 'CLABE $c' else if (cuenta case final c?) 'Cuenta $c',
  ].join(' · ');
}

/// Un tramo de sueldo. Se piden todos y la pantalla toma el que aplica hoy.
class TramoDeSueldo {
  const TramoDeSueldo({
    required this.mensualMenores,
    required this.bonoMenores,
    required this.moneda,
    required this.desde,
    required this.valido,
    this.hasta,
    this.id,
    this.notas,
    this.porQueSeAnulo,
    this.diarioMenores,
  });

  factory TramoDeSueldo.deJson(Map<String, dynamic> j) => TramoDeSueldo(
    mensualMenores: (j['monthlySalaryMinor'] as num).toInt(),
    diarioMenores: j['salaryBasis'] == 'diario' ? (j['dailySalaryMinor'] as num?)?.toInt() : null,
    bonoMenores: (j['monthlyBonusMinor'] as num).toInt(),
    moneda: j['currency'] as String,
    desde: _dia(j['startsOn']),
    hasta: _diaONulo(j['endsOn']),
    valido: j['isValid'] as bool,
    id: j['id'] as String?,
    notas: j['notes'] as String?,
    porQueSeAnulo: j['invalidationReason'] as String?,
  );

  final int mensualMenores;
  final int bonoMenores;
  final String moneda;
  final DiaDeNegocio desde;
  final DiaDeNegocio? hasta;
  final bool valido;

  /// PERSONAL 7B — para anular un tramo mal capturado.
  final String? id;
  final String? notas;
  final String? porQueSeAnulo;

  /// Con valor, se le paga **por día** (y el del mes viene en cero).
  final int? diarioMenores;
  bool get porDia => diarioMenores != null;


  int get totalMenores => mensualMenores + bonoMenores;

  bool aplicaEl(DiaDeNegocio dia) =>
      valido && dia.diasDesde(desde) >= 0 && (hasta == null || hasta!.diasDesde(dia) >= 0);

  /// El que aplica [hoy]; si ninguno, nulo. Si aplican varios (el de antes llega sin fecha de
  /// fin), manda el que empezó después: el motor los da así, pero no depende de ese orden.
  static TramoDeSueldo? vigente(List<TramoDeSueldo> tramos, DiaDeNegocio hoy) {
    TramoDeSueldo? elegido;
    for (final t in tramos) {
      if (t.aplicaEl(hoy) && (elegido == null || t.desde.diasDesde(elegido.desde) > 0)) {
        elegido = t;
      }
    }
    return elegido;
  }
}

/// Una opción de un filtro: un puesto, una modalidad de turno.
typedef OpcionDeFiltro = ({String id, String nombre});

/// El catálogo de tipos de documento: «ine» → «INE».
class TipoDeDocumento {
  const TipoDeDocumento(this.codigo, this.nombre, this.orden, {this.variasCopias = false});

  factory TipoDeDocumento.deJson(Map<String, dynamic> j) => TipoDeDocumento(
    j['code'] as String,
    j['name'] as String,
    j['sortOrder'] as int,
    variasCopias: j['allowsMultiple'] as bool? ?? false,
  );

  final String codigo;
  final String nombre;
  final int orden;

  /// PERSONAL 7A — una INE sólo hay una vigente: subir otra la **reemplaza**. De un
  /// certificado o una constancia puede haber varias.
  final bool variasCopias;
}

/// INICIO 13A — las plazas de un servicio activo: cuántas personas piden sus líneas vigentes y cuántas
/// trabajan hoy en ellas. La misma X y la misma Y de las vacantes, sumadas por servicio.
class PlazasDeUnServicio {
  const PlazasDeUnServicio({
    required this.servicioId,
    required this.servicio,
    required this.cliente,
    required this.pide,
    required this.tiene,
  });

  factory PlazasDeUnServicio.deJson(Map<String, dynamic> j) => PlazasDeUnServicio(
    servicioId: j['serviceId'] as String,
    servicio: j['serviceName'] as String,
    cliente: j['clientName'] as String?,
    pide: j['headcount'] as int,
    tiene: j['assigned'] as int,
  );

  final String servicioId;
  final String servicio;
  final String? cliente;
  final int pide;
  final int tiene;

  int get faltan => pide > tiene ? pide - tiene : 0;
}

/// INICIO 13A — los servicios activos, cuántos terminan este mes y sus plazas, lo que más falta primero.
class PlazasDeLaEmpresa {
  const PlazasDeLaEmpresa({
    required this.serviciosActivos,
    required this.terminanEsteMes,
    required this.pide,
    required this.tiene,
    required this.servicios,
  });

  factory PlazasDeLaEmpresa.deJson(Map<String, dynamic> j) => PlazasDeLaEmpresa(
    serviciosActivos: j['activeServices'] as int,
    terminanEsteMes: j['endingThisMonth'] as int,
    pide: j['headcount'] as int,
    tiene: j['assigned'] as int,
    servicios: [
      for (final s in (j['services'] as List? ?? const [])) PlazasDeUnServicio.deJson(s as Map<String, dynamic>),
    ],
  );

  final int serviciosActivos;
  final int terminanEsteMes;
  final int pide;
  final int tiene;
  final List<PlazasDeUnServicio> servicios;

  int get faltan => servicios.fold(0, (s, x) => s + x.faltan);
}

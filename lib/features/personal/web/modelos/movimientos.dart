/// **PERSONAL · mover** (etapa 7B): cambiar de servicio, retirar del servicio, cambiar el
/// sueldo, dar de baja, reingresar, la ficha técnica y las posiciones sin cubrir.
///
/// Las reglas que el servidor no exige y la pantalla sí viven aquí, para probarlas solas:
/// un cambio de servicio **no puede ser futuro** (RISEG One) y empieza **después** del día
/// en que empezó el destino que tiene.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import 'captura.dart';
import 'descuento.dart';

DiaDeNegocio _dia(Object? texto) => DiaDeNegocio.deTexto(texto as String?)!;
DiaDeNegocio? _diaONulo(Object? texto) => DiaDeNegocio.deTexto(texto as String?);
String? _texto(String t) => t.trim().isEmpty ? null : t.trim();

// ===========================================================================
// Historial de destinos
// ===========================================================================

/// Un destino que tuvo o que tiene: dónde, desde cuándo, hasta cuándo y por qué salió.
class DestinoDelHistorial {
  const DestinoDelHistorial({
    required this.id,
    required this.desde,
    this.hasta,
    this.motivo,
    this.observaciones,
    this.puesto,
    this.servicio,
    this.sucursal,
    this.turno,
  });

  factory DestinoDelHistorial.deJson(Map<String, dynamic> j) => DestinoDelHistorial(
    id: j['id'] as String,
    desde: _dia(j['startedOn']),
    hasta: _diaONulo(j['endedOn']),
    motivo: j['endReason'] as String?,
    observaciones: j['endNotes'] as String?,
    puesto: j['positionName'] as String?,
    servicio: j['serviceName'] as String?,
    sucursal: j['branchName'] as String?,
    turno: j['shiftModalityName'] as String?,
  );

  final String id;
  final DiaDeNegocio desde;
  final DiaDeNegocio? hasta;

  /// El código con que se cerró: `cambio_asignacion`, `baja_empleado` o uno del retiro.
  final String? motivo;
  final String? observaciones;
  final String? puesto;
  final String? servicio;
  final String? sucursal;
  final String? turno;

  bool get estaAbierto => hasta == null;

  String get donde => servicio ?? sucursal ?? 'Sin destino';

  /// Cómo se dice por qué salió de ahí.
  String? get porQueSalio => switch (motivo) {
    null => null,
    'cambio_asignacion' => 'Cambió de servicio',
    'baja_empleado' => 'Se dio de baja',
    final m => motivosDeRetiro[m] ?? m,
  };
}

// ===========================================================================
// Retirar del servicio
// ===========================================================================

/// Los cuatro de RISEG One. «Otro» pide escribir por qué.
const motivosDeRetiro = {
  'solicitud_cliente': 'Lo pidió el cliente',
  'reestructuracion_operativa': 'Reestructuración operativa',
  'bajo_desempeno': 'Bajo desempeño',
  'otro': 'Otro',
};

const retiroOtro = 'otro';

/// Lo que caben las observaciones del retiro y de la baja.
const observacionesMaximas = 500;

class RetiroPorGuardar {
  const RetiroPorGuardar({required this.ultimoDia, required this.motivo, required this.notas});

  final DiaDeNegocio ultimoDia;
  final String motivo;
  final String notas;

  Map<String, Object?> get enJson => {
    'endedOn': ultimoDia.enTexto,
    'reasonCode': motivo,
    'notes': _texto(notas),
  };
}

// ===========================================================================
// Cambiar de servicio
// ===========================================================================

/// El cambio **no puede ser futuro** y empieza **después** del inicio del destino que tiene:
/// el servidor cierra el anterior el día antes, y un destino de cero días no existe.
String? faltaEnElCambio(DiaDeNegocio cambio, {required DiaDeNegocio hoy, DiaDeNegocio? desdeActual}) {
  if (cambio.diasDesde(hoy) > 0) return 'El cambio no puede ser en el futuro.';

  if (desdeActual case final d? when cambio.diasDesde(d) <= 0) {
    return 'Tiene que ser después del ${fechaDeNegocioCorta(d)}, cuando empezó donde está.';
  }

  return null;
}

// ===========================================================================
// Sueldo y bono
// ===========================================================================

class SueldoPorGuardar {
  const SueldoPorGuardar({
    required this.desde,
    required this.sueldoMenores,
    required this.bonoMenores,
    required this.notas,
    this.moneda = 'MXN',
    this.porDia = false,
  });

  final DiaDeNegocio desde;

  /// Por día, lo de un día.
  final int sueldoMenores;
  final bool porDia;
  final int bonoMenores;
  final String notas;
  final String moneda;

  Map<String, Object?> get enJson => {
    'startsOn': desde.enTexto,
    ...sueldoEnJson(porDia: porDia, menores: sueldoMenores, bonoMenores: bonoMenores, moneda: moneda),
    'notes': _texto(notas),
  };
}

/// El sueldo de un día: el del mes entre 30.
int sueldoDelDia(int mensualMenores) => mensualMenores ~/ 30;

// ===========================================================================
// Dar de baja
// ===========================================================================

/// Un motivo del catálogo del servidor.
class MotivoDeBaja {
  const MotivoDeBaja({
    required this.codigo,
    required this.nombre,
    required this.avisaAlRecontratar,
    required this.pideObservaciones,
  });

  factory MotivoDeBaja.deJson(Map<String, dynamic> j) => MotivoDeBaja(
    codigo: j['code'] as String,
    nombre: j['name'] as String,
    avisaAlRecontratar: j['generatesRehireWarning'] as bool? ?? false,
    pideObservaciones: j['requiresNotes'] as bool? ?? false,
  );

  final String codigo;
  final String nombre;

  /// Si quien lo recontrate va a ver un aviso.
  final bool avisaAlRecontratar;
  final bool pideObservaciones;
}

class BajaPorGuardar {
  const BajaPorGuardar({
    required this.ultimoDia,
    required this.motivo,
    required this.notas,
    this.saldos = const [],
    this.bienes,
    this.uniforme,
  });

  final DiaDeNegocio ultimoDia;
  final String motivo;
  final String notas;

  /// NÓMINA 8D — qué pasa con lo que debe: uno por cada descuento con saldo. Vacío si no debe
  /// nada, o si quien da de baja no puede ver los descuentos (el motor lo dice).
  final List<SaldoEnLaBaja> saldos;

  /// ACTIVOS 9C — qué pasa con cada bien que tiene a cargo, ya en JSON. Nulo si quien da de baja
  /// no puede moverlos: lo suyo queda «Sin devolver» en Activos.
  final List<Map<String, Object?>>? bienes;

  /// COMPRAS E INVENTARIO 10B — lo que regresa de su uniforme y si se cobra lo demás, ya en
  /// JSON. Nulo si no tiene nada o quien da de baja no puede recibirlo.
  final Map<String, Object?>? uniforme;

  Map<String, Object?> get enJson => {
    'endedOn': ultimoDia.enTexto,
    'reasonCode': motivo,
    'notes': _texto(notas),
    if (saldos.isNotEmpty) 'deductions': [for (final s in saldos) saldoEnLaBajaEnJson(s)],
    if (bienes != null) 'assets': bienes,
    if (uniforme != null) 'uniform': uniforme,
  };
}

// ===========================================================================
// Reingresar
// ===========================================================================

/// Igual que el alta: con destino o «Todavía no sé». [revisoAntecedentes] es la casilla
/// «Lo revisé y aun así lo quiero recontratar».
class ReingresoPorGuardar {
  const ReingresoPorGuardar({
    required this.ingreso,
    required this.revisoAntecedentes,
    this.puestoId,
    this.servicioId,
    this.lineaId,
    this.modalidadId,
    this.turno,
    this.sucursalId,
    this.sueldoMenores,
    this.bonoMenores,
    this.moneda = 'MXN',
    this.porDia = false,
  });

  final DiaDeNegocio ingreso;
  final bool revisoAntecedentes;
  final bool porDia;
  final String? puestoId;
  final String? servicioId;
  final String? lineaId;
  final String? modalidadId;
  final String? turno;
  final String? sucursalId;
  final int? sueldoMenores;
  final int? bonoMenores;
  final String moneda;

  bool get conDestino => servicioId != null || sucursalId != null;

  Map<String, Object?> get enJson => {
    'startedOn': ingreso.enTexto,
    'acknowledgedWarnings': revisoAntecedentes,
    if (conDestino) ...{
      'positionId': puestoId,
      'serviceId': servicioId,
      'commercialLineId': lineaId,
      'shiftModalityId': modalidadId,
      'shiftNotes': turno,
      'branchId': sucursalId,
      ...sueldoEnJson(porDia: porDia, menores: sueldoMenores, bonoMenores: bonoMenores, moneda: moneda),
    },
  };
}

// ===========================================================================
// Ficha técnica
// ===========================================================================

/// Las secciones de la ficha, en el orden en que salen. Las tres primeras van siempre.
const seccionesDeFicha = {
  'full_name': 'Nombre',
  'age': 'Edad',
  'experience': 'Experiencia',
  'position': 'Puesto',
  'photo': 'Foto',
  'residence_zone': 'Zona donde vive',
  'contact': 'Teléfono y correo',
  'education_level': 'Escolaridad',
  'psychological_summary': 'Perfil psicológico',
  'socioeconomic_summary': 'Estudio socioeconómico',
  'drug_test': 'Antidoping',
};

/// La sección y la evaluación que pide para salir.
const evaluacionDeLaSeccion = {
  'psychological_summary': 'psychological',
  'socioeconomic_summary': 'socioeconomic',
  'drug_test': 'drug_test',
};

class SeccionDisponible {
  const SeccionDisponible({
    required this.codigo,
    required this.disponible,
    required this.sensible,
    required this.fija,
  });

  factory SeccionDisponible.deJson(Map<String, dynamic> j) => SeccionDisponible(
    codigo: j['field'] as String,
    disponible: j['available'] as bool,
    sensible: j['sensitive'] as bool? ?? false,
    fija: j['core'] as bool? ?? false,
  );

  final String codigo;

  /// Si hay de dónde sacarla: sin foto no hay sección de foto.
  final bool disponible;
  final bool sensible;

  /// Nombre, edad y experiencia: van siempre.
  final bool fija;

  String get nombre => seccionesDeFicha[codigo] ?? codigo;
}

class EvaluacionParaFicha {
  const EvaluacionParaFicha({
    required this.id,
    required this.tipo,
    required this.dia,
    required this.esLaUltima,
  });

  factory EvaluacionParaFicha.deJson(Map<String, dynamic> j) => EvaluacionParaFicha(
    id: j['evaluationId'] as String,
    tipo: j['evaluationType'] as String,
    dia: _dia(j['evaluatedOn']),
    esLaUltima: j['isLatest'] as bool? ?? false,
  );

  final String id;
  final String tipo;
  final DiaDeNegocio dia;
  final bool esLaUltima;
}

class OpcionesDeFicha {
  const OpcionesDeFicha({required this.secciones, required this.evaluaciones});

  factory OpcionesDeFicha.deJson(Map<String, dynamic> j) => OpcionesDeFicha(
    secciones: [
      for (final s in j['fields'] as List) SeccionDisponible.deJson(s as Map<String, dynamic>),
    ],
    evaluaciones: [
      for (final e in j['evaluations'] as List)
        EvaluacionParaFicha.deJson(e as Map<String, dynamic>),
    ],
  );

  final List<SeccionDisponible> secciones;
  final List<EvaluacionParaFicha> evaluaciones;

  /// Las de un tipo, la más nueva primero.
  List<EvaluacionParaFicha> de(String tipo) =>
      [for (final e in evaluaciones) if (e.tipo == tipo) e]
        ..sort((a, b) => b.dia.diasDesde(a.dia));
}

/// Lo que se pide para ver o generar la ficha. **Nunca lleva CURP, RFC ni NSS**: el
/// servidor no los tiene en su lista.
class FichaPorPedir {
  const FichaPorPedir({required this.secciones, this.evaluaciones = const {}});

  final List<String> secciones;

  /// Tipo de evaluación → la elegida.
  final Map<String, String> evaluaciones;

  Map<String, Object?> get enJson => {
    'fields': secciones,
    'psychologicalEvaluationId': secciones.contains('psychological_summary')
        ? evaluaciones['psychological']
        : null,
    'socioeconomicEvaluationId': secciones.contains('socioeconomic_summary')
        ? evaluaciones['socioeconomic']
        : null,
    'drugTestEvaluationId': secciones.contains('drug_test') ? evaluaciones['drug_test'] : null,
  };
}

typedef FichaGenerada = ({String id, String folio});

// ===========================================================================
// Posiciones sin cubrir
// ===========================================================================

class Vacante {
  const Vacante({
    required this.servicioId,
    required this.servicio,
    required this.lineaId,
    required this.linea,
    required this.plazas,
    required this.asignados,
    required this.desde,
    this.cliente,
    this.puestoId,
    this.puesto,
    this.modalidadId,
    this.turno,
  });

  factory Vacante.deJson(Map<String, dynamic> j) => Vacante(
    servicioId: j['serviceId'] as String,
    servicio: j['serviceName'] as String,
    cliente: j['clientName'] as String?,
    lineaId: j['commercialLineId'] as String,
    linea: j['lineName'] as String,
    puestoId: j['positionId'] as String?,
    puesto: j['positionName'] as String?,
    modalidadId: j['shiftModalityId'] as String?,
    turno: j['shiftModalityName'] as String?,
    plazas: (j['headcount'] as num).toInt(),
    asignados: (j['assigned'] as num).toInt(),
    desde: _dia(j['since']),
  );

  final String servicioId;
  final String servicio;
  final String? cliente;
  final String lineaId;
  final String linea;
  final String? puestoId;
  final String? puesto;
  final String? modalidadId;
  final String? turno;
  final int plazas;
  final int asignados;

  /// Desde cuándo le falta gente.
  final DiaDeNegocio desde;

  int get faltan => plazas - asignados;
}

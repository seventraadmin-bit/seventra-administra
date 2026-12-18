/// **PERSONAL · capturar** (etapa 7A): lo que se manda al dar de alta, corregir, capturar el
/// domicilio, las evaluaciones y el banco, y lo que el servidor contesta.
///
/// Las reglas de formato viven aquí y no en la pantalla, para probarlas solas. Son las del
/// servidor más una de RISEG One que el servidor no exige: **edad mínima de 15 años**.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../comercial/web/modelos/condicion_comercial.dart';

/// Lo que quien captura puede hacer, **cada cosa aparte**: dar de alta no da para ver
/// sueldos, y ver datos protegidos no da para capturarlos.
typedef PermisosDeCaptura = ({
  /// `personal.manage`: dar de alta, corregir, domicilio, foto, documentos y experiencia.
  bool administra,

  /// `personal.sensitive.read`: CURP, RFC, NSS, teléfono, correo, banco y evaluaciones.
  bool protegidos,

  /// `personal.sensitive.manage`: capturar evaluaciones y banco.
  bool administraProtegidos,

  /// `personal.sueldo.ver`: el sueldo de referencia de cada posición.
  bool sueldo,
});

// ===========================================================================
// Catálogos fijos
// ===========================================================================

/// Código del servidor → cómo se dice.
const sexos = {'masculino': 'Hombre', 'femenino': 'Mujer'};

const estadosCiviles = {
  'soltero': 'Soltero(a)',
  'casado': 'Casado(a)',
  'union_libre': 'Unión libre',
  'divorciado': 'Divorciado(a)',
  'viudo': 'Viudo(a)',
};

const nivelesDeEstudio = {
  'sin_estudios': 'Sin estudios',
  'primaria': 'Primaria',
  'secundaria': 'Secundaria',
  'bachillerato': 'Bachillerato',
  'tecnico': 'Técnico',
  'licenciatura': 'Licenciatura',
  'posgrado': 'Posgrado',
};

/// Las cinco del antidoping, en el orden en que se capturan.
const sustancias = {
  'AMP': 'Anfetaminas',
  'BZD': 'Benzodiacepinas',
  'COC': 'Cocaína',
  'MET': 'Metanfetaminas',
  'OPI': 'Opiáceos',
};

const resultadosDeSustancia = {
  'negative': 'Negativo',
  'positive': 'Positivo',
  'not_applicable': 'No aplica',
};

/// Las tres evaluaciones, con su nombre en pantalla.
enum TipoDeEvaluacion {
  antidoping('drug_test', 'Antidoping'),
  psicologico('psychological', 'Perfil psicológico'),
  socioeconomico('socioeconomic', 'Estudio socioeconómico');

  const TipoDeEvaluacion(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

// ===========================================================================
// Reglas de formato
// ===========================================================================

/// Mayúsculas y sin espacios, que es como lo guarda el servidor.
String identificador(String texto) => texto.replaceAll(RegExp(r'\s'), '').toUpperCase();

/// Sólo los dígitos: el NSS y la CLABE se escriben con espacios para leerlos.
String soloDigitos(String texto) => texto.replaceAll(RegExp(r'\D'), '');

bool curpValida(String texto) => RegExp(r'^[A-Z0-9]{18}$').hasMatch(identificador(texto));

bool rfcValido(String texto) => RegExp(r'^[A-Z0-9]{12,13}$').hasMatch(identificador(texto));

bool nssValido(String texto) => RegExp(r'^\d{11}$').hasMatch(soloDigitos(texto));

bool clabeValida(String texto) => RegExp(r'^\d{18}$').hasMatch(soloDigitos(texto));

bool codigoPostalValido(String texto) => RegExp(r'^\d{5}$').hasMatch(texto.trim());

/// Años cumplidos en [hoy].
int edadEn(DiaDeNegocio nacimiento, DiaDeNegocio hoy) {
  final cumplio =
      hoy.mes > nacimiento.mes || (hoy.mes == nacimiento.mes && hoy.dia >= nacimiento.dia);

  return hoy.anio - nacimiento.anio - (cumplio ? 0 : 1);
}

/// La regla de RISEG One: nadie entra a trabajar con menos de 15 años.
const edadMinima = 15;

// ===========================================================================
// Persona
// ===========================================================================

/// Lo que se manda al dar de alta y al corregir. **Corregir reemplaza a la persona entera**,
/// así que se manda todo, también lo que no cambió.
class PersonaPorGuardar {
  const PersonaPorGuardar({
    required this.nombres,
    required this.apellidoPaterno,
    required this.apellidoMaterno,
    required this.sexo,
    required this.nacimiento,
    required this.estadoCivil,
    required this.nacionalidad,
    required this.curp,
    required this.rfc,
    required this.nss,
    required this.telefono,
    required this.correo,
    required this.emergenciaNombre,
    required this.emergenciaTelefono,
    required this.emergenciaParentesco,
    required this.notas,
  });

  final String nombres;
  final String apellidoPaterno;
  final String apellidoMaterno;
  final String sexo;
  final DiaDeNegocio nacimiento;
  final String estadoCivil;
  final String nacionalidad;

  /// Vacíos al corregir sin el permiso de datos protegidos: **el servidor deja lo que había**.
  final String curp;
  final String rfc;
  final String nss;
  final String telefono;
  final String correo;

  final String emergenciaNombre;
  final String emergenciaTelefono;
  final String emergenciaParentesco;
  final String? notas;

  Map<String, Object?> get enJson {
    String? o(String t) => t.trim().isEmpty ? null : t.trim();

    return {
      'firstNames': nombres.trim(),
      'lastNamePaternal': apellidoPaterno.trim(),
      'lastNameMaternal': o(apellidoMaterno),
      'sex': sexo,
      'birthDate': nacimiento.enTexto,
      'maritalStatus': estadoCivil,
      'nationality': o(nacionalidad),
      'curp': o(identificador(curp)),
      'rfc': o(identificador(rfc)),
      'nss': o(soloDigitos(nss)),
      'phone': o(telefono),
      'email': o(correo),
      'emergencyContactName': o(emergenciaNombre),
      'emergencyContactPhone': o(emergenciaTelefono),
      'emergencyContactRelation': o(emergenciaParentesco),
      'notes': notas == null ? null : o(notas!),
    };
  }
}

/// Alguien con el mismo nombre y fecha de nacimiento. **Sólo avisa**: dos personas pueden
/// llamarse igual y haber nacido el mismo día.
typedef Parecido = ({String personaId, String nombre, DiaDeNegocio nacimiento});

class PersonaCreada {
  const PersonaCreada({required this.id, required this.parecidos});

  factory PersonaCreada.deJson(Map<String, dynamic> j) => PersonaCreada(
    id: j['id'] as String,
    parecidos: [
      for (final p in (j['possibleDuplicates'] as List? ?? const []))
        (
          personaId: (p as Map<String, dynamic>)['personId'] as String,
          nombre: p['fullName'] as String,
          nacimiento: DiaDeNegocio.deTexto(p['birthDate'] as String)!,
        ),
    ],
  );

  final String id;
  final List<Parecido> parecidos;
}

// ===========================================================================
// Contratar
// ===========================================================================

/// **Al mes o por día** (dueño, 18-dic-2026): el sueldo casi siempre se acuerda al mes, pero a
/// quien trabaja fines de semana se le puede pagar por día. Por día, [menores] es lo de un día y
/// el del mes va en cero; el bono sigue siendo al mes.
Map<String, Object?> sueldoEnJson({
  required bool porDia,
  required int? menores,
  required int? bonoMenores,
  required String moneda,
}) => {
  'salaryBasis': porDia ? 'diario' : 'mensual',
  'monthlySalaryMinor': porDia ? 0 : menores,
  if (porDia) 'dailySalaryMinor': menores,
  // EL SERVIDOR NO SUPONE CERO: sin bono se manda cero, explícito.
  'monthlyBonusMinor': bonoMenores ?? 0,
  'currency': moneda,
};

/// Dónde va a trabajar. «Todavía no sé» se manda sin destino.
enum DondeTrabaja { servicio, sucursal, todaviaNo }

class ContratacionPorGuardar {
  const ContratacionPorGuardar({
    required this.ingreso,
    this.puestoId,
    this.servicioId,
    this.lineaId,
    this.modalidadId,
    this.turno,
    this.sucursalId,
    this.sueldoMenores,
    this.bonoMenores,
    this.moneda = 'MXN',
    this.conservaSueldo = false,
    this.porDia = false,
  });

  final DiaDeNegocio ingreso;
  final String? puestoId;
  final String? servicioId;
  final String? lineaId;
  final String? modalidadId;

  /// Diurno o nocturno, cuando la modalidad lo pide.
  final String? turno;
  final String? sucursalId;
  final int? sueldoMenores;
  final int? bonoMenores;
  final String moneda;

  /// **Mover sin tocar el sueldo** (dueño, 17-dic-2026): quien no tiene el permiso de
  /// sueldos no manda sueldo ni bono, y el servidor le deja el que ya tenía.
  final bool conservaSueldo;

  /// [sueldoMenores] es lo de un día.
  final bool porDia;

  bool get conDestino => servicioId != null || sucursalId != null;

  Map<String, Object?> get enJson => {
    'startedOn': ingreso.enTexto,
    if (conDestino) ...{
      'positionId': puestoId,
      'serviceId': servicioId,
      'commercialLineId': lineaId,
      'shiftModalityId': modalidadId,
      'shiftNotes': turno,
      'branchId': sucursalId,
      if (!conservaSueldo)
        ...sueldoEnJson(porDia: porDia, menores: sueldoMenores, bonoMenores: bonoMenores, moneda: moneda),
    },
  };
}

class Contratado {
  const Contratado({required this.empleadoId, required this.numero});

  factory Contratado.deJson(Map<String, dynamic> j) =>
      Contratado(empleadoId: j['employeeId'] as String, numero: j['employeeNumber'] as int);

  final String empleadoId;
  final int numero;
}

/// Un servicio activo, para elegir dónde va a trabajar.
typedef ServicioParaElegir = ({String id, String nombre, String? cliente});

/// Una sucursal o un puesto, para elegir.
typedef OpcionParaElegir = ({String id, String nombre});

/// Una posición contratada del servicio: una línea de personal con su condición vigente.
///
/// El servidor **no** saca de la línea el puesto, el turno ni el sueldo al contratar: la
/// pantalla los toma de aquí y los manda.
class PosicionDelServicio {
  const PosicionDelServicio({
    required this.lineaId,
    required this.nombre,
    required this.puestoId,
    required this.modalidadId,
    required this.turno,
    required this.plazas,
    required this.asignados,
    this.sueldo,
  });

  /// Nula si la línea no es de personal o no tiene condición vigente: no se puede elegir.
  static PosicionDelServicio? de(LineaComercial l) {
    final c = l.vigente;

    if (!l.estaActiva || l.tipo != TipoDeLinea.personal || c == null) return null;

    return PosicionDelServicio(
      lineaId: l.id,
      nombre: l.nombre,
      puestoId: c.puestoId,
      modalidadId: c.modalidadId,
      turno: c.periodo,
      plazas: c.plazas,
      asignados: l.personalAsignado,
    );
  }

  final String lineaId;
  final String nombre;
  final String? puestoId;
  final String? modalidadId;
  final String? turno;
  final int plazas;

  /// Nulo si esta sesión no puede contarlos.
  final int? asignados;

  /// La referencia vigente; nula sin el permiso de sueldos o si no se ha capturado.
  final SueldoDeReferencia? sueldo;

  PosicionDelServicio conSueldo(SueldoDeReferencia? s) => PosicionDelServicio(
    lineaId: lineaId,
    nombre: nombre,
    puestoId: puestoId,
    modalidadId: modalidadId,
    turno: turno,
    plazas: plazas,
    asignados: asignados,
    sueldo: s,
  );

  /// **Sólo avisa**: puede ser una cobertura o una suplencia.
  bool get llena => asignados != null && asignados! >= plazas;
}

// ===========================================================================
// Expediente
// ===========================================================================

class DomicilioPorGuardar {
  const DomicilioPorGuardar({
    required this.calle,
    required this.exterior,
    required this.interior,
    required this.colonia,
    required this.municipio,
    required this.ciudad,
    required this.estado,
    required this.codigoPostal,
    required this.referencias,
  });

  final String calle;
  final String exterior;
  final String interior;
  final String colonia;
  final String municipio;
  final String ciudad;
  final String estado;
  final String codigoPostal;
  final String referencias;

  Map<String, Object?> get enJson {
    String? o(String t) => t.trim().isEmpty ? null : t.trim();

    return {
      'street': calle.trim(),
      'exteriorNumber': exterior.trim(),
      'interiorNumber': o(interior),
      'neighborhood': colonia.trim(),
      'municipality': municipio.trim(),
      'city': o(ciudad),
      'state': estado.trim(),
      'postalCode': codigoPostal.trim(),
      'country': 'México',
      'landmarks': o(referencias),
    };
  }
}

class EvaluacionPorGuardar {
  const EvaluacionPorGuardar({
    required this.tipo,
    required this.dia,
    required this.resumen,
    required this.notas,
    this.resultados = const {},
  });

  final TipoDeEvaluacion tipo;
  final DiaDeNegocio dia;
  final String resumen;
  final String notas;

  /// Sólo el antidoping: las cinco, cada una con su resultado.
  final Map<String, String> resultados;

  /// Si alguna salió positiva.
  bool get algunaPositiva => resultados.values.contains('positive');

  Map<String, Object?> get enJson {
    String? o(String t) => t.trim().isEmpty ? null : t.trim();
    final antidoping = tipo == TipoDeEvaluacion.antidoping;

    return {
      'evaluationType': tipo.codigo,
      'evaluatedOn': dia.enTexto,
      // EL ANTIDOPING NO LLEVA RESUMEN, y las otras dos no llevan sustancias: el servidor
      // rechaza la mezcla.
      'summary': antidoping ? null : o(resumen),
      'notes': o(notas),
      'substances': antidoping ? resultados : null,
    };
  }
}

/// Su id, para colgarle el PDF del laboratorio.
typedef EvaluacionCreada = ({String id});

typedef BancoParaElegir = ({String codigo, String nombre});

/// El código del banco que pide escribir su nombre.
const bancoOtro = 'OTRO';

class BancoPorGuardar {
  const BancoPorGuardar({
    required this.banco,
    required this.otroNombre,
    required this.cuenta,
    required this.clabe,
  });

  final String banco;
  final String otroNombre;
  final String cuenta;
  final String clabe;

  Map<String, Object?> get enJson {
    String? o(String t) => t.trim().isEmpty ? null : t.trim();

    return {
      'bankCode': banco,
      'bankOtherName': banco == bancoOtro ? o(otroNombre) : null,
      'accountNumber': o(cuenta.replaceAll(' ', '')),
      'clabe': o(soloDigitos(clabe)),
    };
  }
}

class PerfilPorGuardar {
  const PerfilPorGuardar({
    required this.anios,
    required this.meses,
    required this.ultimoPuesto,
    required this.resumen,
    required this.nivel,
    required this.notasDeEstudios,
  });

  final int anios;
  final int? meses;
  final String ultimoPuesto;
  final String resumen;
  final String? nivel;
  final String notasDeEstudios;

  Map<String, Object?> get enJson {
    String? o(String t) => t.trim().isEmpty ? null : t.trim();

    return {
      'securityExperienceYears': anios,
      'extraExperienceMonths': meses,
      'lastPositionHeld': o(ultimoPuesto),
      'experienceSummary': o(resumen),
      'educationLevel': nivel,
      'educationNotes': o(notasDeEstudios),
    };
  }
}

/// Un documento elegido en el alta, que se sube al terminar.
typedef DocumentoPorSubir = ({String tipo, String nombre, List<int> bytes});

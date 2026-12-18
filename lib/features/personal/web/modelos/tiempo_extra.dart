/// **TIEMPOS EXTRA** (Personal 7C): quién cubrió un turno, por qué, con qué turno, y el dinero
/// que salió por eso (el pago y cada costo adicional, cada uno con su egreso en Finanzas).
///
/// ⚠️ **TODO EL JSON DE LAS RUTAS `/overtime` SE LEE Y SE ESCRIBE AQUÍ**, y sólo aquí: el motor
/// se construyó al mismo tiempo que esta pantalla, así que si un nombre cambia, se cambia en
/// este archivo y en ningún otro.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/modelos/finanzas.dart';
import '../../../finanzas/web/modelos/pago.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

DiaDeNegocio? _diaONada(Object? json) => json is String ? DiaDeNegocio.deTexto(json) : null;

DateTime? _instante(Object? json) => json is String ? DateTime.tryParse(json) : null;

String? _texto(Object? json) => json is String && json.trim().isNotEmpty ? json : null;

int _entero(Object? json) => json is num ? json.toInt() : 0;

Map<String, dynamic>? _mapa(Object? json) => json is Map<String, dynamic> ? json : null;

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  if (json is List)
    for (final x in json)
      if (x is Map<String, dynamic>) leer(x),
];

/// Una lista que puede venir sola o dentro de `items`.
List<T> _listaOItems<T>(Object? json, T Function(Map<String, dynamic>) leer) => switch (json) {
  final Map<String, dynamic> m => _lista(m['items'], leer),
  _ => _lista(json, leer),
};

// ===========================================================================
// Los catálogos
// ===========================================================================

/// Por qué hizo falta cubrir el turno. **Siempre explícito**: cada uno pide sus datos.
enum OrigenDeTiempoExtra {
  ausencia('ausencia', 'Ausencia', 'Faltó alguien'),
  vacante('vacante', 'Vacante', 'Hay una vacante'),
  otro('otro', 'Otro', 'Otro motivo');

  const OrigenDeTiempoExtra(this.codigo, this.nombre, this.pregunta);

  final String codigo;

  /// En la lista: «Ausencia».
  final String nombre;

  /// En el formulario y en el detalle: «Faltó alguien».
  final String pregunta;

  static OrigenDeTiempoExtra deCodigo(Object? codigo) =>
      values.firstWhere((o) => o.codigo == codigo, orElse: () => otro);
}

/// Por qué faltó. Lo usará la nómina (etapa 8).
enum MotivoDeFalta {
  problemasMedicos('problemas_medicos', 'Problemas médicos'),
  faltaInjustificada('falta_injustificada', 'Falta injustificada'),
  faltaJustificada('falta_justificada', 'Falta justificada'),
  permisoOtorgado('permiso_otorgado', 'Permiso otorgado');

  const MotivoDeFalta(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static MotivoDeFalta? deCodigo(Object? codigo) =>
      values.where((m) => m.codigo == codigo).firstOrNull;
}

enum EstadoDeTiempoExtra {
  registrado('registrado', 'Registrados'),
  cancelado('cancelado', 'Cancelados');

  const EstadoDeTiempoExtra(this.codigo, this.plural);

  final String codigo;
  final String plural;

  static EstadoDeTiempoExtra deCodigo(Object? codigo) =>
      codigo == cancelado.codigo ? cancelado : registrado;
}

// ===========================================================================
// Una fila
// ===========================================================================

/// El servicio cubierto: «Plaza Norte», y debajo dónde queda o de qué cliente es.
class ServicioCubierto {
  const ServicioCubierto({
    required this.id,
    required this.nombre,
    this.cliente,
    this.municipio,
    this.estado,
  });

  factory ServicioCubierto.deJson(Map<String, dynamic> j) => ServicioCubierto(
    id: (j['id'] ?? j['serviceId']) as String,
    nombre: (j['name'] ?? j['serviceName']) as String,
    cliente: _texto(j['clientName']),
    municipio: _texto(j['municipality']),
    estado: _texto(j['state']),
  );

  final String id;
  final String nombre;
  final String? cliente;
  final String? municipio;
  final String? estado;

  /// «Monterrey, N.L.»; sin municipio, el cliente.
  String? get dondeQueda => switch ((municipio, estado)) {
    (final m?, final e?) => '$m, $e',
    (final m?, null) => m,
    _ => cliente,
  };

  /// «Plaza Norte · Monterrey, N.L.».
  String get completo => [nombre, if (dondeQueda case final d?) d].join(' · ');
}

/// Quien faltó o quien cubrió. De fuera no tiene id ni número.
class PersonaDelTurno {
  const PersonaDelTurno({required this.nombre, this.empleadoId, this.numero});

  factory PersonaDelTurno.deJson(Map<String, dynamic> j) => PersonaDelTurno(
    empleadoId: _texto(j['employeeId'] ?? j['id']),
    numero: switch (j['number'] ?? j['employeeNumber']) {
      final num n => n.toInt(),
      _ => null,
    },
    nombre: (j['fullName'] ?? j['name'] ?? '') as String,
  );

  final String? empleadoId;
  final int? numero;
  final String nombre;

  /// «Carlos Fernando», para decirlo corto.
  String get corto => nombre.split(' ').take(2).join(' ');
}

/// La vacante que se cubrió: una línea de personal del servicio con posiciones sin cubrir.
class VacanteCubierta {
  const VacanteCubierta({required this.lineaId, required this.puesto, this.turno});

  factory VacanteCubierta.deJson(Map<String, dynamic> j) => VacanteCubierta(
    lineaId: (j['lineId'] ?? j['commercialLineId']) as String,
    puesto: (j['positionName'] ?? '') as String,
    turno: _texto(j['shiftName'] ?? j['shiftModalityName']),
  );

  final String lineaId;
  final String puesto;
  final String? turno;

  /// «Guardia — 12 × 12 nocturno».
  String get enPantalla => [puesto, if (turno case final t?) t].join(' — ');
}

typedef TurnoCorto = ({String id, String nombre});

TurnoCorto _turno(Map<String, dynamic> j) =>
    (id: (j['id'] ?? '') as String, nombre: (j['name'] ?? '') as String);

/// Una fila de la lista: lo que se ve sin abrirlo.
class TiempoExtraDeLaLista {
  const TiempoExtraDeLaLista({
    required this.id,
    required this.folio,
    required this.fecha,
    required this.servicio,
    required this.origen,
    required this.ausente,
    required this.motivoDeFalta,
    required this.vacante,
    required this.notaDelOrigen,
    required this.cubre,
    required this.cubreEsExterno,
    required this.turno,
    required this.totalMenores,
    required this.moneda,
    required this.estado,
  });

  factory TiempoExtraDeLaLista.deJson(Map<String, dynamic> j) => TiempoExtraDeLaLista(
    id: j['id'] as String,
    folio: j['code'] as String,
    fecha: _dia(j['occurredOn']),
    servicio: ServicioCubierto.deJson(j['service'] as Map<String, dynamic>),
    origen: OrigenDeTiempoExtra.deCodigo(j['origin']),
    ausente: switch (_mapa(j['absent'])) {
      final a? => PersonaDelTurno.deJson(a),
      null => null,
    },
    motivoDeFalta: MotivoDeFalta.deCodigo(j['absenceReason']),
    vacante: switch (_mapa(j['vacancy'])) {
      final v? => VacanteCubierta.deJson(v),
      null => null,
    },
    notaDelOrigen: _texto(j['originNote']),
    cubre: PersonaDelTurno.deJson(_mapa(j['covering']) ?? const {}),
    cubreEsExterno: j['coveringIsExternal'] == true,
    turno: _turno(_mapa(j['shift']) ?? const {}),
    totalMenores: _entero(j['totalMinor']),
    moneda: (j['currency'] ?? 'MXN') as String,
    estado: EstadoDeTiempoExtra.deCodigo(j['status']),
  );

  final String id;

  /// `TEX-000016`.
  final String folio;
  final DiaDeNegocio fecha;
  final ServicioCubierto servicio;
  final OrigenDeTiempoExtra origen;

  /// Sólo con [OrigenDeTiempoExtra.ausencia].
  final PersonaDelTurno? ausente;
  final MotivoDeFalta? motivoDeFalta;

  /// Sólo con [OrigenDeTiempoExtra.vacante].
  final VacanteCubierta? vacante;

  /// Sólo con [OrigenDeTiempoExtra.otro].
  final String? notaDelOrigen;

  final PersonaDelTurno cubre;
  final bool cubreEsExterno;
  final TurnoCorto turno;

  /// El pago más sus costos adicionales.
  final int totalMenores;
  final String moneda;
  final EstadoDeTiempoExtra estado;

  bool get cancelado => estado == EstadoDeTiempoExtra.cancelado;

  /// «Empleado · No. 31» o «Externo».
  String get quienCubrioDebajo => cubreEsExterno
      ? 'Externo'
      : ['Empleado', if (cubre.numero case final n?) 'No. $n'].join(' · ');
}

class PaginaDeTiemposExtra {
  const PaginaDeTiemposExtra({required this.filas, required this.siguiente});

  factory PaginaDeTiemposExtra.deJson(Map<String, dynamic> j) => PaginaDeTiemposExtra(
    filas: _lista(j['items'], TiempoExtraDeLaLista.deJson),
    siguiente: _texto(j['nextCursor']),
  );

  final List<TiempoExtraDeLaLista> filas;
  final String? siguiente;
}

// ===========================================================================
// El resumen
// ===========================================================================

class ResumenDeTiemposExtra {
  const ResumenDeTiemposExtra({
    required this.coberturas,
    required this.totalMenores,
    required this.moneda,
    required this.serviciosCubiertos,
    required this.faltasCubiertas,
    required this.porFaltas,
    required this.porVacantes,
    required this.porOtroMotivo,
    required this.servicioQueMasPidio,
  });

  factory ResumenDeTiemposExtra.deJson(Map<String, dynamic> j) {
    final porOrigen = _mapa(j['byOrigin']) ?? const {};
    final top = _mapa(j['topService']);

    return ResumenDeTiemposExtra(
      coberturas: _entero(j['count']),
      totalMenores: _entero(j['totalMinor']),
      moneda: (j['currency'] ?? 'MXN') as String,
      serviciosCubiertos: _entero(j['servicesCovered']),
      faltasCubiertas: _entero(j['absencesCovered']),
      porFaltas: _entero(porOrigen['ausencia']),
      porVacantes: _entero(porOrigen['vacante']),
      porOtroMotivo: _entero(porOrigen['otro']),
      servicioQueMasPidio: top == null
          ? null
          : (nombre: (top['name'] ?? '') as String, cuantas: _entero(top['count'])),
    );
  }

  final int coberturas;
  final int totalMenores;
  final String moneda;
  final int serviciosCubiertos;
  final int faltasCubiertas;
  final int porFaltas;
  final int porVacantes;
  final int porOtroMotivo;
  final ({String nombre, int cuantas})? servicioQueMasPidio;
}

// ===========================================================================
// El detalle
// ===========================================================================

/// La cuenta o la tarjeta de una pieza de dinero.
typedef DeDonde = ({String id, String nombre});

DeDonde? _deDonde(Object? json) => switch (_mapa(json)) {
  final m? => (id: (m['id'] ?? '') as String, nombre: (m['name'] ?? '') as String),
  null => null,
};

/// Una pieza de dinero: el pago del turno o un costo adicional. **Cada una es un egreso para
/// siempre**: al corregir se corrige ese mismo egreso.
class PiezaDeDinero {
  const PiezaDeDinero({
    required this.id,
    required this.concepto,
    required this.importeMenores,
    required this.forma,
    required this.cuenta,
    required this.tarjeta,
    required this.egresoId,
    required this.egresoFolio,
  });

  factory PiezaDeDinero.delPago(Map<String, dynamic> j) => PiezaDeDinero(
    id: null,
    concepto: 'Pago del turno',
    importeMenores: _entero(j['amountMinor']),
    forma: FormaDePago.deCodigo((j['form'] ?? 'otro') as String),
    cuenta: _deDonde(j['account']),
    tarjeta: _deDonde(j['card']),
    egresoId: _texto(j['outflowId']),
    egresoFolio: _texto(j['code'] ?? j['outflowCode']),
  );

  factory PiezaDeDinero.deCosto(Map<String, dynamic> j) => PiezaDeDinero(
    id: _texto(j['id']),
    concepto: (j['concept'] ?? '') as String,
    importeMenores: _entero(j['amountMinor']),
    forma: FormaDePago.deCodigo((j['form'] ?? 'otro') as String),
    cuenta: _deDonde(j['account']),
    tarjeta: _deDonde(j['card']),
    egresoId: _texto(j['outflowId']),
    egresoFolio: _texto(j['outflowCode'] ?? j['code']),
  );

  /// El del costo, para corregirlo. Nulo en el pago.
  final String? id;
  final String concepto;
  final int importeMenores;
  final FormaDePago forma;
  final DeDonde? cuenta;
  final DeDonde? tarjeta;
  final String? egresoId;
  final String? egresoFolio;

  bool get conTarjeta => forma == FormaDePago.tarjeta || tarjeta != null;

  /// «Caja chica Matriz» o «BBVA Oro Empresarial».
  String get deDonde => (tarjeta ?? cuenta)?.nombre ?? '—';
}

typedef CancelacionDeTiempoExtra = ({DateTime? cuando, String? quien, String motivo});

/// Todo de un tiempo extra.
class DetalleDeTiempoExtra {
  const DetalleDeTiempoExtra({
    required this.fila,
    required this.version,
    required this.notas,
    required this.cancelacion,
    required this.pago,
    required this.costos,
    required this.registradoPor,
    required this.registrado,
  });

  factory DetalleDeTiempoExtra.deJson(Map<String, dynamic> j) {
    final cancelacion = _mapa(j['cancellation']);

    return DetalleDeTiempoExtra(
      fila: TiempoExtraDeLaLista.deJson(j),
      version: _entero(j['version']),
      notas: _texto(j['notes']),
      cancelacion: cancelacion == null
          ? null
          : (
              cuando: _instante(cancelacion['at']),
              quien: _texto(cancelacion['byName'] ?? cancelacion['by']),
              motivo: (cancelacion['reason'] ?? '') as String,
            ),
      pago: PiezaDeDinero.delPago(_mapa(j['pay']) ?? const {}),
      costos: _lista(j['costs'], PiezaDeDinero.deCosto),
      registradoPor: _texto(j['createdByName'] ?? j['createdBy']),
      registrado: _instante(j['createdAt']),
    );
  }

  final TiempoExtraDeLaLista fila;
  final int version;
  final String? notas;
  final CancelacionDeTiempoExtra? cancelacion;
  final PiezaDeDinero pago;

  /// Sólo los que siguen: los quitados no vienen.
  final List<PiezaDeDinero> costos;

  /// El nombre de quien lo registró, si el servidor lo manda.
  final String? registradoPor;
  final DateTime? registrado;

  bool get cancelado => cancelacion != null || fila.cancelado;

  List<PiezaDeDinero> get piezas => [pago, ...costos];
}

/// Un renglón de lo que cambió: «Pago del turno: $900.00 → $1,000.00».
typedef CambioDelTiempoExtra = ({String que, String? antes, String? despues});

List<CambioDelTiempoExtra> _cambios(Object? json) {
  String? valor(Object? v) => switch (v) {
    null => null,
    final String s => s,
    final Object o => '$o',
  };

  return switch (json) {
    final List<Object?> l => [
      for (final x in l)
        if (x is Map<String, dynamic>)
          (
            que: (x['field'] ?? x['name'] ?? x['label'] ?? '') as String,
            antes: valor(x['before'] ?? x['from']),
            despues: valor(x['after'] ?? x['to']),
          ),
    ],
    final Map<String, dynamic> m => [
      for (final MapEntry(:key, :value) in m.entries)
        switch (value) {
          final Map<String, dynamic> v => (
            que: key,
            antes: valor(v['before'] ?? v['from']),
            despues: valor(v['after'] ?? v['to']),
          ),
          _ => (que: key, antes: null, despues: valor(value)),
        },
    ],
    _ => const [],
  };
}

/// Lo que le ha pasado: registrado, corregido o cancelado.
class EventoDeTiempoExtra {
  const EventoDeTiempoExtra({
    required this.tipo,
    required this.cuando,
    required this.quien,
    required this.motivo,
    required this.cambios,
  });

  factory EventoDeTiempoExtra.deJson(Map<String, dynamic> j) => EventoDeTiempoExtra(
    tipo: (j['kind'] ?? '') as String,
    cuando: _instante(j['occurredAt']),
    quien: _texto(j['identityName'] ?? j['byName'] ?? j['by']),
    motivo: _texto(j['reason']),
    cambios: _cambios(j['changes']),
  );

  /// `registrado`, `corregido` o `cancelado`.
  final String tipo;
  final DateTime? cuando;
  final String? quien;
  final String? motivo;
  final List<CambioDelTiempoExtra> cambios;

  String get nombre => switch (tipo) {
    'registrado' => 'Registrado',
    'corregido' => 'Corregido',
    'cancelado' => 'Cancelado',
    final otro => otro.isEmpty ? 'Cambio' : '${otro[0].toUpperCase()}${otro.substring(1)}',
  };

  static List<EventoDeTiempoExtra> listaDeJson(Object? json) =>
      _listaOItems(json, EventoDeTiempoExtra.deJson);
}

// ===========================================================================
// Lo que se elige
// ===========================================================================

/// Un empleado activo que puede cubrir (o que faltó), con dónde trabaja hoy.
class EmpleadoParaElegir {
  const EmpleadoParaElegir({required this.id, required this.numero, required this.nombre, this.servicio});

  factory EmpleadoParaElegir.deJson(Map<String, dynamic> j) => EmpleadoParaElegir(
    id: (j['id'] ?? j['employeeId']) as String,
    numero: _entero(j['number'] ?? j['employeeNumber']),
    nombre: (j['fullName'] ?? j['name'] ?? '') as String,
    servicio: _texto(j['serviceName'] ?? j['currentServiceName']),
  );

  final String id;
  final int numero;
  final String nombre;

  /// Nulo: hoy sin asignar.
  final String? servicio;

  /// «Carlos Fernando Ríos Lugo · No. 17».
  String get enPantalla => '$nombre · No. $numero';

  String get corto => nombre.split(' ').take(2).join(' ');
}

/// Una vacante abierta del servicio elegido.
class VacanteParaElegir {
  const VacanteParaElegir({
    required this.lineaId,
    required this.puesto,
    this.turnoId,
    this.turno,
    this.desde,
    this.faltan,
  });

  factory VacanteParaElegir.deJson(Map<String, dynamic> j) => VacanteParaElegir(
    lineaId: (j['lineId'] ?? j['commercialLineId']) as String,
    puesto: (j['positionName'] ?? '') as String,
    turnoId: _texto(j['shiftModalityId'] ?? j['shiftId']),
    turno: _texto(j['shiftName'] ?? j['shiftModalityName']),
    desde: _diaONada(j['since']),
    faltan: switch (j['missing']) {
      final num n => n.toInt(),
      _ => null,
    },
  );

  final String lineaId;
  final String puesto;
  final String? turnoId;
  final String? turno;
  final DiaDeNegocio? desde;
  final int? faltan;
}

/// Todo lo que el formulario necesita elegir.
class OpcionesDeTiempoExtra {
  const OpcionesDeTiempoExtra({
    required this.servicios,
    required this.turnos,
    required this.empleados,
    required this.vacantes,
    required this.cuentas,
    required this.tarjetas,
  });

  factory OpcionesDeTiempoExtra.deJson(Map<String, dynamic> respuesta) {
    // Igual que en Finanzas, puede venir dentro de `options`.
    final j = _mapa(respuesta['options']) ?? respuesta;

    return OpcionesDeTiempoExtra(
      servicios: _lista(j['services'], ServicioCubierto.deJson),
      turnos: _lista(j['shifts'], _turno),
      empleados: _lista(j['employees'], EmpleadoParaElegir.deJson),
      vacantes: _lista(j['vacancies'], VacanteParaElegir.deJson),
      cuentas: [
        for (final c in _lista(j['accounts'], CuentaFinanciera.deJson))
          if (c.activa && !c.faltaElSaldoInicial) c,
      ],
      tarjetas: _lista(j['cards'], TarjetaParaPagar.deJson),
    );
  }

  /// **Todos**, también los terminados: el servicio siempre lo elige quien registra.
  final List<ServicioCubierto> servicios;
  final List<TurnoCorto> turnos;

  /// Los activos, de cualquier servicio.
  final List<EmpleadoParaElegir> empleados;

  /// Las abiertas del servicio pedido.
  final List<VacanteParaElegir> vacantes;
  final List<CuentaFinanciera> cuentas;
  final List<TarjetaParaPagar> tarjetas;
}

// ===========================================================================
// Lo que se manda
// ===========================================================================

/// Una pieza de dinero como se captura: con tarjeta va `cardId`; con otra forma, `accountId`.
class PiezaPorGuardar {
  const PiezaPorGuardar({
    required this.importeMenores,
    required this.forma,
    required this.deDondeId,
    this.id,
    this.concepto,
  });

  /// El del costo al corregirlo. Sin él, es un costo nuevo.
  final String? id;

  /// Sólo en un costo.
  final String? concepto;
  final int importeMenores;
  final FormaDePago forma;

  /// La cuenta, o la tarjeta si [forma] es tarjeta.
  final String deDondeId;

  Map<String, Object?> get enJson => {
    if (id case final i?) 'id': i,
    if (concepto case final c?) 'concept': c.trim(),
    'amountMinor': importeMenores,
    'form': forma.codigo,
    if (forma == FormaDePago.tarjeta) 'cardId': deDondeId else 'accountId': deDondeId,
  };
}

class TiempoExtraPorGuardar {
  const TiempoExtraPorGuardar({
    required this.fecha,
    required this.servicioId,
    required this.origen,
    required this.turnoId,
    required this.pago,
    required this.costos,
    this.ausenteId,
    this.motivoDeFalta,
    this.vacanteId,
    this.notaDelOrigen,
    this.cubreId,
    this.nombreDeFuera,
    this.notas,
  });

  final DiaDeNegocio fecha;
  final String servicioId;
  final OrigenDeTiempoExtra origen;
  final String? ausenteId;
  final MotivoDeFalta? motivoDeFalta;
  final String? vacanteId;
  final String? notaDelOrigen;

  /// O uno, o el otro.
  final String? cubreId;
  final String? nombreDeFuera;
  final String turnoId;
  final String? notas;
  final PiezaPorGuardar pago;
  final List<PiezaPorGuardar> costos;

  /// **Lo que no aplica a su origen no se manda**, aunque se hubiera escrito antes.
  Map<String, Object?> get enJson {
    String? limpio(String? t) => t == null || t.trim().isEmpty ? null : t.trim();

    return {
      'occurredOn': fecha.enTexto,
      'serviceId': servicioId,
      'origin': origen.codigo,
      if (origen == OrigenDeTiempoExtra.ausencia) ...{
        if (ausenteId case final a?) 'absentEmployeeId': a,
        if (motivoDeFalta case final m?) 'absenceReason': m.codigo,
      },
      if (origen == OrigenDeTiempoExtra.vacante)
        if (vacanteId case final v?) 'vacancyLineId': v,
      if (origen == OrigenDeTiempoExtra.otro)
        if (limpio(notaDelOrigen) case final n?) 'originNote': n,
      if (cubreId case final c?) 'coveringEmployeeId': c,
      if (cubreId == null)
        if (limpio(nombreDeFuera) case final n?) 'externalName': n,
      'shiftModalityId': turnoId,
      if (limpio(notas) case final n?) 'notes': n,
      'pay': pago.enJson,
      'costs': [for (final c in costos) c.enJson],
    };
  }
}

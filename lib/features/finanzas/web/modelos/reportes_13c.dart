/// **REPORTES 13C** — Personal y nómina (g13-7), Operación (g13-8) y Patrimonio y bajas (g13-9).
/// Los calcula el servidor; aquí sólo se leen.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'reportes_del_periodo.dart';

int _int(Map<String, dynamic> json, String cual) => (json[cual] as num?)?.toInt() ?? 0;

double? _decimal(Object? json) => (json as num?)?.toDouble();

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  for (final fila in (json as List?) ?? const []) leer(fila as Map<String, dynamic>),
];

T? _seccion<T>(Object? json, T Function(Map<String, dynamic>) leer) =>
    json == null ? null : leer(json as Map<String, dynamic>);

/// Un renglón del filtro: un área o un servicio.
class OpcionDeFiltro {
  const OpcionDeFiltro(this.id, this.nombre);

  factory OpcionDeFiltro.deJson(Map<String, dynamic> json) =>
      OpcionDeFiltro(json['id'] as String, json['name'] as String);

  final String id;
  final String nombre;
}

/// «Renuncia · 2 personas».
class ConteoConNombre {
  const ConteoConNombre(this.nombre, this.cuantos);

  factory ConteoConNombre.deJson(Map<String, dynamic> json, String campo) =>
      ConteoConNombre(json['name'] as String, _int(json, campo));

  final String nombre;
  final int cuantos;
}

// --- PERSONAL Y NÓMINA ------------------------------------------------------

class NominaDelPeriodo {
  const NominaDelPeriodo({
    required this.id,
    required this.folio,
    required this.etiqueta,
    required this.personas,
    required this.totalMenores,
    required this.pagadoMenores,
    required this.estado,
  });

  factory NominaDelPeriodo.deJson(Map<String, dynamic> json) => NominaDelPeriodo(
    id: json['id'] as String,
    folio: json['code'] as String,
    etiqueta: json['label'] as String? ?? '',
    personas: _int(json, 'people'),
    totalMenores: _int(json, 'totalMinor'),
    pagadoMenores: _int(json, 'paidMinor'),
    estado: json['status'] as String,
  );

  final String id;
  final String folio;
  final String etiqueta;
  final int personas;
  final int totalMenores;
  final int pagadoMenores;

  /// `borrador`, `cerrada` o `pagada`.
  final String estado;
}

class NominasDelPeriodo {
  const NominasDelPeriodo({required this.pagadoMenores, required this.pendienteMenores, required this.nominas});

  factory NominasDelPeriodo.deJson(Map<String, dynamic> json) => NominasDelPeriodo(
    pagadoMenores: _int(json, 'paidMinor'),
    pendienteMenores: _int(json, 'pendingMinor'),
    nominas: _lista(json['items'], NominaDelPeriodo.deJson),
  );

  final int pagadoMenores;
  final int pendienteMenores;
  final List<NominaDelPeriodo> nominas;
}

/// Un alta, un reingreso, una baja o un cambio de servicio.
class MovimientoDePersonal {
  const MovimientoDePersonal({
    required this.dia,
    required this.empleadoId,
    required this.nombre,
    required this.tipo,
    required this.detalle,
    required this.donde,
  });

  factory MovimientoDePersonal.deJson(Map<String, dynamic> json) => MovimientoDePersonal(
    dia: DiaDeNegocio.deTexto(json['on'] as String)!,
    empleadoId: json['employeeId'] as String,
    nombre: json['name'] as String,
    tipo: json['kind'] as String,
    detalle: json['detail'] as String? ?? '',
    donde: json['where'] as String? ?? '',
  );

  final DiaDeNegocio dia;
  final String empleadoId;
  final String nombre;

  /// `alta`, `reingreso`, `baja` o `cambio`.
  final String tipo;

  /// El motivo de una baja.
  final String detalle;
  final String donde;
}

class ReporteDePersonal {
  const ReporteDePersonal({
    required this.periodo,
    required this.areaId,
    required this.area,
    required this.areas,
    required this.activos,
    required this.enServicios,
    required this.enOficina,
    required this.altas,
    required this.reingresos,
    required this.bajas,
    required this.rotacion,
    required this.diasPromedio,
    required this.recontratables,
    required this.porMotivo,
    required this.nominas,
    required this.movimientos,
    required this.movimientosRecortados,
  });

  factory ReporteDePersonal.deJson(Map<String, dynamic> json) => ReporteDePersonal(
    periodo: PeriodoDelReporte.deJson(json['period'] as Map<String, dynamic>),
    areaId: json['areaId'] as String?,
    area: json['areaName'] as String?,
    areas: _lista(json['areas'], OpcionDeFiltro.deJson),
    activos: _int(json, 'active'),
    enServicios: _int(json, 'inServices'),
    enOficina: _int(json, 'inOffice'),
    altas: _int(json, 'hires'),
    reingresos: _int(json, 'rehires'),
    bajas: _int(json, 'terminations'),
    rotacion: _decimal(json['rotationPercent']),
    diasPromedio: _decimal(json['averageStayDays']),
    recontratables: _int(json, 'rehireable'),
    porMotivo: _lista(json['byReason'], (j) => ConteoConNombre.deJson(j, 'count')),
    nominas: _seccion(json['payrolls'], NominasDelPeriodo.deJson),
    movimientos: _lista(json['movements'], MovimientoDePersonal.deJson),
    movimientosRecortados: json['movementsTruncated'] == true,
  );

  final PeriodoDelReporte periodo;
  final String? areaId;
  final String? area;
  final List<OpcionDeFiltro> areas;
  final int activos;
  final int enServicios;
  final int enOficina;
  final int altas;
  final int reingresos;
  final int bajas;
  final double? rotacion;
  final double? diasPromedio;
  final int recontratables;
  final List<ConteoConNombre> porMotivo;

  /// Nulo si quien lo pide no ve la nómina.
  final NominasDelPeriodo? nominas;
  final List<MovimientoDePersonal> movimientos;
  final bool movimientosRecortados;
}

// --- OPERACIÓN --------------------------------------------------------------

class ComprasDelPeriodo {
  const ComprasDelPeriodo({
    required this.totalMenores,
    required this.cuantas,
    required this.aLaBodegaMenores,
    required this.porProveedor,
  });

  factory ComprasDelPeriodo.deJson(Map<String, dynamic> json) => ComprasDelPeriodo(
    totalMenores: _int(json, 'totalMinor'),
    cuantas: _int(json, 'count'),
    aLaBodegaMenores: _int(json, 'inventoryMinor'),
    porProveedor: _lista(json['bySupplier'], MontoConParte.deJson),
  );

  final int totalMenores;
  final int cuantas;
  final int aLaBodegaMenores;
  final List<MontoConParte> porProveedor;
}

class BodegaDelPeriodo {
  const BodegaDelPeriodo({
    required this.valorMenores,
    required this.piezas,
    required this.bajoElMinimo,
    required this.salio,
  });

  factory BodegaDelPeriodo.deJson(Map<String, dynamic> json) => BodegaDelPeriodo(
    valorMenores: _int(json, 'valueMinor'),
    piezas: _int(json, 'pieces'),
    bajoElMinimo: _int(json, 'itemsBelowMinimum'),
    salio: _lista(json['out'], MontoConParte.deJson),
  );

  /// Lo que hay hoy.
  final int valorMenores;
  final int piezas;
  final int bajoElMinimo;

  /// «A personas», «A servicios», «A eventos» y «Bajas y daños».
  final List<MontoConParte> salio;
}

class ActivosDelPeriodo {
  const ActivosDelPeriodo({required this.gastadoMenores, required this.porVencer, required this.porTipo});

  factory ActivosDelPeriodo.deJson(Map<String, dynamic> json) => ActivosDelPeriodo(
    gastadoMenores: _int(json, 'spentMinor'),
    porVencer: _int(json, 'dueSoon'),
    porTipo: _lista(json['byKind'], MontoConParte.deJson),
  );

  final int gastadoMenores;
  final int porVencer;
  final List<MontoConParte> porTipo;
}

class EventoDelPeriodo {
  const EventoDelPeriodo({
    required this.id,
    required this.folio,
    required this.nombre,
    required this.vendidoMenores,
    required this.costoMenores,
    required this.dejoMenores,
    required this.porCobrarMenores,
  });

  factory EventoDelPeriodo.deJson(Map<String, dynamic> json) => EventoDelPeriodo(
    id: json['id'] as String,
    folio: json['code'] as String,
    nombre: json['name'] as String,
    vendidoMenores: _int(json, 'soldMinor'),
    costoMenores: _int(json, 'costMinor'),
    dejoMenores: _int(json, 'leftMinor'),
    porCobrarMenores: _int(json, 'pendingMinor'),
  );

  final String id;
  final String folio;
  final String nombre;
  final int vendidoMenores;
  final int costoMenores;
  final int dejoMenores;
  final int porCobrarMenores;
}

class EventosDelPeriodo {
  const EventosDelPeriodo({
    required this.vendidoMenores,
    required this.costoMenores,
    required this.dejoMenores,
    required this.dejoParte,
    required this.porCobrarMenores,
    required this.eventos,
  });

  factory EventosDelPeriodo.deJson(Map<String, dynamic> json) => EventosDelPeriodo(
    vendidoMenores: _int(json, 'soldMinor'),
    costoMenores: _int(json, 'costMinor'),
    dejoMenores: _int(json, 'leftMinor'),
    dejoParte: _decimal(json['leftPercent']),
    porCobrarMenores: _int(json, 'pendingMinor'),
    eventos: _lista(json['items'], EventoDelPeriodo.deJson),
  );

  final int vendidoMenores;
  final int costoMenores;
  final int dejoMenores;
  final double? dejoParte;
  final int porCobrarMenores;
  final List<EventoDelPeriodo> eventos;
}

/// Cada parte es nula si quien lo pide no tiene el permiso de ese módulo.
class ReporteDeOperacion {
  const ReporteDeOperacion({
    required this.periodo,
    required this.compras,
    required this.bodega,
    required this.activos,
    required this.eventos,
  });

  factory ReporteDeOperacion.deJson(Map<String, dynamic> json) => ReporteDeOperacion(
    periodo: PeriodoDelReporte.deJson(json['period'] as Map<String, dynamic>),
    compras: _seccion(json['purchases'], ComprasDelPeriodo.deJson),
    bodega: _seccion(json['warehouse'], BodegaDelPeriodo.deJson),
    activos: _seccion(json['assets'], ActivosDelPeriodo.deJson),
    eventos: _seccion(json['events'], EventosDelPeriodo.deJson),
  );

  final PeriodoDelReporte periodo;
  final ComprasDelPeriodo? compras;
  final BodegaDelPeriodo? bodega;
  final ActivosDelPeriodo? activos;
  final EventosDelPeriodo? eventos;
}

// --- PATRIMONIO Y BAJAS -----------------------------------------------------

class BajaConBienes {
  const BajaConBienes({
    required this.empleadoId,
    required this.nombre,
    required this.seFue,
    required this.servicio,
    required this.piezas,
    required this.activos,
    required this.nombresDeActivos,
    required this.regresaron,
    required this.regresaronBienes,
    required this.descontadoMenores,
    required this.estado,
    required this.falta,
  });

  factory BajaConBienes.deJson(Map<String, dynamic> json) => BajaConBienes(
    empleadoId: json['employeeId'] as String,
    nombre: json['name'] as String,
    seFue: DiaDeNegocio.deTexto(json['endedOn'] as String)!,
    servicio: json['serviceName'] as String?,
    piezas: _int(json, 'heldPieces'),
    activos: _int(json, 'assets'),
    nombresDeActivos: json['assetNames'] as String? ?? '',
    regresaron: _int(json, 'returnedPieces'),
    regresaronBienes: _int(json, 'returnedAssets'),
    descontadoMenores: _int(json, 'deductedMinor'),
    estado: json['status'] as String,
    falta: json['pending'] as String? ?? '',
  );

  final String empleadoId;
  final String nombre;
  final DiaDeNegocio seFue;
  final String? servicio;
  final int piezas;
  final int activos;

  /// «1 radio».
  final String nombresDeActivos;
  final int regresaron;

  /// Los activos que devolvió o pasaron a alguien más al darla de baja.
  final int regresaronBienes;
  final int descontadoMenores;

  /// `resuelta`, `resuelta_descuento` o `pendiente`.
  final String estado;

  /// «Falta resolver 2», «Falta el celular».
  final String falta;
}

class ReporteDePatrimonio {
  const ReporteDePatrimonio({
    required this.periodo,
    required this.servicioId,
    required this.servicio,
    required this.servicios,
    required this.bajas,
    required this.conBienes,
    required this.piezas,
    required this.regresaron,
    required this.recuperado,
    required this.recuperadoMenores,
    required this.pendientes,
    required this.pendienteMenores,
    required this.descontadoMenores,
    required this.personas,
    required this.comoRegreso,
    required this.porServicio,
  });

  factory ReporteDePatrimonio.deJson(Map<String, dynamic> json) => ReporteDePatrimonio(
    periodo: PeriodoDelReporte.deJson(json['period'] as Map<String, dynamic>),
    servicioId: json['serviceId'] as String?,
    servicio: json['serviceName'] as String?,
    servicios: _lista(json['services'], OpcionDeFiltro.deJson),
    bajas: _int(json, 'terminations'),
    conBienes: _int(json, 'withItems'),
    piezas: _int(json, 'heldPieces'),
    regresaron: _int(json, 'returnedPieces'),
    recuperado: _decimal(json['recoveredPercent']),
    recuperadoMenores: _int(json, 'recoveredMinor'),
    pendientes: _int(json, 'pendingPeople'),
    pendienteMenores: _int(json, 'pendingMinor'),
    descontadoMenores: _int(json, 'deductedMinor'),
    personas: _lista(json['items'], BajaConBienes.deJson),
    comoRegreso: _lista(json['byCondition'], (j) => ConteoConNombre.deJson(j, 'pieces')),
    porServicio: _lista(json['byService'], MontoConParte.deJson),
  );

  final PeriodoDelReporte periodo;
  final String? servicioId;
  final String? servicio;
  final List<OpcionDeFiltro> servicios;
  final int bajas;
  final int conBienes;
  final int piezas;
  final int regresaron;
  final double? recuperado;
  final int recuperadoMenores;
  final int pendientes;
  final int pendienteMenores;
  final int descontadoMenores;
  final List<BajaConBienes> personas;
  final List<ConteoConNombre> comoRegreso;
  final List<MontoConParte> porServicio;
}

/// Lo que se pide: el periodo y, según el reporte, el área o el servicio. Viaja en la dirección.
class PedidoDeReporte {
  const PedidoDeReporte({this.periodo = const PeriodoPedido(), this.filtro});

  factory PedidoDeReporte.deDireccion(Map<String, String> p, String campo) =>
      PedidoDeReporte(periodo: PeriodoPedido.deDireccion(p), filtro: p[campo]);

  final PeriodoPedido periodo;

  /// El área (Personal) o el servicio (Patrimonio).
  final String? filtro;

  PedidoDeReporte con({PeriodoPedido? periodo, String? Function()? filtro}) =>
      PedidoDeReporte(periodo: periodo ?? this.periodo, filtro: filtro == null ? this.filtro : filtro());

  Map<String, String> enDireccion(String campo) => {
    ...periodo.enDireccion,
    if (filtro case final f?) campo: f,
  };

  @override
  bool operator ==(Object other) => other is PedidoDeReporte && other.periodo == periodo && other.filtro == filtro;

  @override
  int get hashCode => Object.hash(periodo, filtro);
}

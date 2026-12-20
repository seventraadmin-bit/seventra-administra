/// **ACTIVOS** (etapa 9A): lo que tiene la empresa, pieza por pieza — vehículos, maquinaria,
/// herramientas, cómputo, celulares, mobiliario, equipo de protección… Cada empresa decide sus
/// tipos y lo que pide cada uno.
///
/// Un activo **siempre está en algún lado**: con una persona, en un servicio, en una sucursal o
/// fuera (un taller). Entregarlo a una persona saca un **resguardo** que se imprime, se firma y
/// se sube. 🚫 Nada se borra: se da de baja con motivo, y si fue un error se reactiva.
///
/// ⚠️ **TODO EL JSON DE LAS RUTAS `/assets` Y `/asset-receipts` SE LEE Y SE ESCRIBE AQUÍ**, y
/// sólo aquí.
library;

import '../../../../core/fechas/dia_de_negocio.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

DiaDeNegocio? _diaONada(Object? json) => json is String ? DiaDeNegocio.deTexto(json) : null;

DateTime? _instante(Object? json) => json is String ? DateTime.tryParse(json)?.toLocal() : null;

String? _texto(Object? json) => json is String && json.trim().isNotEmpty ? json : null;

int _entero(Object? json) => json is num ? json.toInt() : 0;

int? _enteroONada(Object? json) => json is num ? json.toInt() : null;

bool _si(Object? json) => json == true;

Map<String, dynamic>? _mapa(Object? json) => json is Map<String, dynamic> ? json : null;

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  if (json is List)
    for (final x in json)
      if (x is Map<String, dynamic>) leer(x),
];

String? _limpio(String? t) => t == null || t.trim().isEmpty ? null : t.trim();

List<String> _textos(Object? json) => [
  if (json is List)
    for (final x in json)
      if (x is String && x.trim().isNotEmpty) x,
];

/// «48,210»: los miles con coma, como en México.
String numeroConComas(int n) {
  final s = n.abs().toString();
  final partes = <String>[];
  for (var i = s.length; i > 0; i -= 3) {
    partes.insert(0, s.substring(i - 3 < 0 ? 0 : i - 3, i));
  }

  return '${n < 0 ? '-' : ''}${partes.join(',')}';
}

// ===========================================================================
// Los catálogos
// ===========================================================================

/// El dibujo de un tipo. **Lo que pide lo deciden sus banderas**, no la familia.
enum FamiliaDeActivo {
  vehiculo('vehiculo', 'Vehículo'),
  maquinaria('maquinaria', 'Maquinaria'),
  herramienta('herramienta', 'Herramienta'),
  computo('computo', 'Cómputo'),
  celular('celular', 'Celular'),
  linea('linea', 'Línea'),
  mobiliario('mobiliario', 'Mobiliario'),
  proteccion('proteccion', 'Equipo de protección'),
  radio('radio', 'Radio'),
  arma('arma', 'Arma'),
  uniforme('uniforme', 'Uniforme'),
  medico('medico', 'Equipo médico'),
  camara('camara', 'Cámara'),
  otro('otro', 'Otro');

  const FamiliaDeActivo(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static FamiliaDeActivo deCodigo(Object? codigo) =>
      values.where((f) => f.codigo == codigo).firstOrNull ?? otro;
}

/// Dónde está.
enum DondeEsta {
  persona('persona', 'Una persona'),
  servicio('servicio', 'Un servicio'),
  sucursal('sucursal', 'Bodega o sucursal'),
  fuera('fuera', 'Fuera (taller…)');

  const DondeEsta(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static DondeEsta deCodigo(Object? codigo) =>
      values.where((d) => d.codigo == codigo).firstOrNull ?? fuera;
}

enum CondicionDeActivo {
  buena('buena', 'Buena'),
  regular('regular', 'Regular'),
  mala('mala', 'Mala');

  const CondicionDeActivo(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static CondicionDeActivo? deCodigo(Object? codigo) =>
      values.where((c) => c.codigo == codigo).firstOrNull;
}

enum MotivoDeBaja {
  vendido('vendido', 'Se vendió'),
  noSirve('no_sirve', 'Ya no sirve'),
  danado('danado', 'Se dañó'),
  robado('robado', 'Robo o extravío'),
  donado('donado', 'Se donó'),
  otro('otro', 'Otro');

  const MotivoDeBaja(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static MotivoDeBaja deCodigo(Object? codigo) =>
      values.where((m) => m.codigo == codigo).firstOrNull ?? otro;
}

/// 🚫 **Cada estado va en su propia pestaña**: nunca salen juntos.
enum EstadoDeActivo {
  activos('activos', 'Activos'),
  baja('baja', 'Dados de baja');

  const EstadoDeActivo(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

/// Cómo entró el dinero de una venta.
enum FormaDeCobro {
  efectivo('efectivo', 'Efectivo'),
  transferencia('transferencia', 'Transferencia'),
  cheque('cheque', 'Cheque'),
  otro('otro', 'Otro');

  const FormaDeCobro(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

/// Qué se le captura a un campo propio.
enum ClaseDeCampo {
  texto('texto', 'Texto'),
  numero('numero', 'Número'),
  fecha('fecha', 'Fecha');

  const ClaseDeCampo(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static ClaseDeCampo deCodigo(Object? codigo) =>
      values.where((c) => c.codigo == codigo).firstOrNull ?? texto;
}

// ===========================================================================
// Los tipos
// ===========================================================================

class CampoPropio {
  const CampoPropio({required this.id, required this.etiqueta, required this.clase});

  factory CampoPropio.deJson(Map<String, dynamic> j) => CampoPropio(
    id: j['id'] as String?,
    etiqueta: (j['label'] ?? '') as String,
    clase: ClaseDeCampo.deCodigo(j['kind']),
  );

  /// Nulo: es nuevo.
  final String? id;
  final String etiqueta;
  final ClaseDeCampo clase;

  Map<String, Object?> get enJson => {
    if (id case final i?) 'id': i,
    'label': etiqueta.trim(),
    'kind': clase.codigo,
  };
}

class TipoDeActivo {
  const TipoDeActivo({
    required this.id,
    required this.version,
    required this.nombre,
    required this.familia,
    required this.llevaKm,
    required this.llevaHoras,
    required this.llevaPlacas,
    required this.llevaTalla,
    required this.campos,
    required this.pideResguardo,
    required this.pideCondicion,
    required this.diasDeAviso,
    required this.archivado,
    required this.cuantos,
    this.plan = PlanDeServicio.ninguno,
    this.sugeridos = const [],
  });

  factory TipoDeActivo.deJson(Map<String, dynamic> j) => TipoDeActivo(
    id: j['id'] as String,
    version: _entero(j['version']),
    nombre: (j['name'] ?? '') as String,
    familia: FamiliaDeActivo.deCodigo(j['family']),
    llevaKm: _si(j['tracksKm']),
    llevaHoras: _si(j['tracksHours']),
    llevaPlacas: _si(j['hasPlates']),
    llevaTalla: _si(j['hasSize']),
    campos: _lista(j['customFields'], CampoPropio.deJson),
    pideResguardo: _si(j['requiresReceipt']),
    pideCondicion: _si(j['requiresCondition']),
    diasDeAviso: _entero(j['noticeDays']),
    archivado: _si(j['archived']),
    cuantos: _entero(j['assetCount']),
    plan: PlanDeServicio.deJson(_mapa(j['service'])),
    sugeridos: _textos(j['suggestedDeadlines']),
  );

  final String id;
  final int version;
  final String nombre;
  final FamiliaDeActivo familia;
  final bool llevaKm;
  final bool llevaHoras;
  final bool llevaPlacas;
  final bool llevaTalla;
  final List<CampoPropio> campos;
  final bool pideResguardo;
  final bool pideCondicion;
  final int diasDeAviso;
  final bool archivado;

  /// Los vigentes de este tipo.
  final int cuantos;

  /// Cada cuánto le toca servicio a los nuevos de este tipo (9B).
  final PlanDeServicio plan;

  /// Lo que suele vencerle: se ofrece al agregar un vencimiento (9B).
  final List<String> sugeridos;

  /// «Kilometraje · Placas · Resguardo»: lo que pide, en corto.
  List<String> get loQuePide => [
    if (llevaKm) 'Kilometraje',
    if (llevaHoras) 'Horas de uso',
    if (llevaPlacas) 'Placas',
    if (llevaTalla) 'Talla',
    for (final c in campos) c.etiqueta,
    if (pideResguardo) 'Resguardo firmado',
    if (pideCondicion) 'Condición al entregar',
  ];
}

class TipoPorGuardar {
  const TipoPorGuardar({
    required this.nombre,
    required this.familia,
    required this.llevaKm,
    required this.llevaHoras,
    required this.llevaPlacas,
    required this.llevaTalla,
    required this.campos,
    required this.pideResguardo,
    required this.pideCondicion,
    required this.diasDeAviso,
    this.plan = PlanDeServicio.ninguno,
    this.sugeridos = const [],
  });

  final String nombre;
  final FamiliaDeActivo familia;
  final bool llevaKm;
  final bool llevaHoras;
  final bool llevaPlacas;
  final bool llevaTalla;
  final List<CampoPropio> campos;
  final bool pideResguardo;
  final bool pideCondicion;
  final int diasDeAviso;
  final PlanDeServicio plan;
  final List<String> sugeridos;

  Map<String, Object?> get enJson => {
    'name': nombre.trim(),
    'family': familia.codigo,
    'tracksKm': llevaKm,
    'tracksHours': llevaHoras,
    'hasPlates': llevaPlacas,
    'hasSize': llevaTalla,
    'customFields': [for (final c in campos) c.enJson],
    'requiresReceipt': pideResguardo,
    'requiresCondition': pideCondicion,
    'noticeDays': diasDeAviso,
    'serviceEveryKm': llevaKm ? plan.cadaKm : null,
    'serviceEveryHours': llevaHoras ? plan.cadaHoras : null,
    'serviceEveryMonths': plan.cadaMeses,
    'suggestedDeadlines': [
      for (final s in sugeridos)
        if (_limpio(s) case final x?) x,
    ],
  };
}

/// Cuántos se agregaron de los sugeridos, y cómo quedaron los tipos.
typedef TiposAgregados = ({int agregados, List<TipoDeActivo> tipos});

TiposAgregados tiposAgregadosDeJson(Map<String, dynamic> j) =>
    (agregados: _entero(j['added']), tipos: _lista(j['types'], TipoDeActivo.deJson));

/// El texto que lleva el resguardo. Versión 0: el de siempre, que nadie ha cambiado.
class AjustesDeActivos {
  const AjustesDeActivos({required this.version, required this.textoDelResguardo, required this.esElDeSiempre});

  factory AjustesDeActivos.deJson(Map<String, dynamic> j) => AjustesDeActivos(
    version: _entero(j['version']),
    textoDelResguardo: (j['receiptBody'] ?? '') as String,
    esElDeSiempre: _si(j['isDefault']),
  );

  final int version;
  final String textoDelResguardo;
  final bool esElDeSiempre;
}

// ===========================================================================
// Dónde está
// ===========================================================================

class ResguardoCorto {
  const ResguardoCorto({required this.id, required this.folio, required this.firmado});

  factory ResguardoCorto.deJson(Map<String, dynamic> j) =>
      ResguardoCorto(id: j['id'] as String, folio: (j['code'] ?? '') as String, firmado: _si(j['signed']));

  final String id;
  final String folio;
  final bool firmado;
}

/// Con quién o dónde está (o estuvo).
class Tenencia {
  const Tenencia({
    required this.id,
    required this.donde,
    required this.empleadoId,
    required this.servicioId,
    required this.sucursalId,
    required this.nombre,
    required this.detalle,
    required this.desde,
    required this.condicion,
    required this.notaDeCondicion,
    required this.loQueVa,
    required this.resguardo,
    required this.entrego,
    required this.cuando,
    required this.hasta,
  });

  factory Tenencia.deJson(Map<String, dynamic> j) => Tenencia(
    id: j['id'] as String,
    donde: DondeEsta.deCodigo(j['kind']),
    empleadoId: j['employeeId'] as String?,
    servicioId: j['serviceId'] as String?,
    sucursalId: j['branchId'] as String?,
    nombre: (j['name'] ?? '') as String,
    detalle: _texto(j['detail']),
    desde: _dia(j['since']),
    condicion: CondicionDeActivo.deCodigo(j['condition']),
    notaDeCondicion: _texto(j['conditionNote']),
    loQueVa: _texto(j['accessories']),
    resguardo: switch (_mapa(j['receipt'])) {
      final r? => ResguardoCorto.deJson(r),
      null => null,
    },
    entrego: _texto(j['deliveredBy']),
    cuando: _instante(j['createdAt']),
    hasta: _instante(j['endedAt']),
  );

  final String id;
  final DondeEsta donde;
  final String? empleadoId;
  final String? servicioId;
  final String? sucursalId;
  final String nombre;
  final String? detalle;
  final DiaDeNegocio desde;
  final CondicionDeActivo? condicion;
  final String? notaDeCondicion;
  final String? loQueVa;
  final ResguardoCorto? resguardo;
  final String? entrego;
  final DateTime? cuando;

  /// Nula en la de ahora.
  final DateTime? hasta;

  bool get esPersona => donde == DondeEsta.persona;

  /// Lo que va abajo del nombre: «No. 17», el cliente, la clave…
  String get abajo => [
    if (detalle case final d?) d,
    if (donde == DondeEsta.servicio) 'Servicio',
    if (donde == DondeEsta.sucursal) 'Sucursal',
    if (donde == DondeEsta.fuera) 'Fuera de la empresa',
  ].join(' · ');
}

// ===========================================================================
// La lista
// ===========================================================================

class VentaDeActivo {
  const VentaDeActivo({
    required this.ingresoId,
    required this.folio,
    required this.importeMenores,
    required this.cuenta,
    required this.cancelada,
  });

  factory VentaDeActivo.deJson(Map<String, dynamic> j) => VentaDeActivo(
    ingresoId: j['inflowId'] as String,
    folio: (j['code'] ?? '') as String,
    importeMenores: _entero(j['amountMinor']),
    cuenta: _texto(j['accountName']),
    cancelada: _si(j['cancelled']),
  );

  final String ingresoId;
  final String folio;
  final int importeMenores;
  final String? cuenta;
  final bool cancelada;
}

class BajaDeActivo {
  const BajaDeActivo({
    required this.dia,
    required this.motivo,
    required this.nota,
    required this.comprador,
    required this.quien,
    required this.cuando,
    required this.venta,
  });

  factory BajaDeActivo.deJson(Map<String, dynamic> j) => BajaDeActivo(
    dia: _dia(j['on']),
    motivo: MotivoDeBaja.deCodigo(j['reason']),
    nota: _texto(j['note']),
    comprador: _texto(j['buyer']),
    quien: (j['by'] ?? '') as String,
    cuando: _instante(j['at']),
    venta: switch (_mapa(j['sale'])) {
      final v? => VentaDeActivo.deJson(v),
      null => null,
    },
  );

  final DiaDeNegocio dia;
  final MotivoDeBaja motivo;
  final String? nota;
  final String? comprador;
  final String quien;
  final DateTime? cuando;
  final VentaDeActivo? venta;
}

BajaDeActivo? _baja(Object? json) => switch (_mapa(json)) {
  final b? => BajaDeActivo.deJson(b),
  null => null,
};

Tenencia? _tenencia(Object? json) => switch (_mapa(json)) {
  final t? => Tenencia.deJson(t),
  null => null,
};

class ActivoEnLista {
  const ActivoEnLista({
    required this.id,
    required this.folio,
    required this.nombre,
    required this.tipoId,
    required this.tipo,
    required this.familia,
    required this.marca,
    required this.modelo,
    required this.serie,
    required this.placas,
    required this.talla,
    required this.costoMenores,
    required this.donde,
    required this.baja,
  });

  factory ActivoEnLista.deJson(Map<String, dynamic> j) => ActivoEnLista(
    id: j['id'] as String,
    folio: (j['code'] ?? '') as String,
    nombre: (j['name'] ?? '') as String,
    tipoId: j['typeId'] as String,
    tipo: (j['typeName'] ?? '') as String,
    familia: FamiliaDeActivo.deCodigo(j['family']),
    marca: _texto(j['brand']),
    modelo: _texto(j['model']),
    serie: _texto(j['serialNumber']),
    placas: _texto(j['plates']),
    talla: _texto(j['size']),
    costoMenores: _enteroONada(j['costMinor']),
    donde: _tenencia(j['holder']),
    baja: _baja(j['disposal']),
  );

  final String id;
  final String folio;
  final String nombre;
  final String tipoId;
  final String tipo;
  final FamiliaDeActivo familia;
  final String? marca;
  final String? modelo;
  final String? serie;
  final String? placas;
  final String? talla;
  final int? costoMenores;
  final Tenencia? donde;
  final BajaDeActivo? baja;

  /// «Nissan NP300 · Serie 3N6…» o «Placas UPK-48-21».
  String get abajo => [
    if ([marca, modelo].nonNulls.join(' ') case final m when m.isNotEmpty) m,
    if (placas case final p?) 'Placas $p' else if (serie case final s?) 'Serie $s',
    if (talla case final t?) 'Talla $t',
  ].join(' · ');
}

class ResumenDeActivos {
  const ResumenDeActivos({
    required this.total,
    required this.costoMenores,
    required this.conAlguien,
    required this.personas,
    required this.servicios,
    required this.enBodega,
    required this.fuera,
    required this.resguardosSinFirmar,
  });

  factory ResumenDeActivos.deJson(Map<String, dynamic> j) => ResumenDeActivos(
    total: _entero(j['total']),
    costoMenores: _entero(j['costMinor']),
    conAlguien: _entero(j['withSomeone']),
    personas: _entero(j['people']),
    servicios: _entero(j['services']),
    enBodega: _entero(j['inStorage']),
    fuera: _entero(j['outside']),
    resguardosSinFirmar: _entero(j['unsignedReceipts']),
  );

  static const vacio = ResumenDeActivos(
    total: 0,
    costoMenores: 0,
    conAlguien: 0,
    personas: 0,
    servicios: 0,
    enBodega: 0,
    fuera: 0,
    resguardosSinFirmar: 0,
  );

  final int total;
  final int costoMenores;
  final int conAlguien;
  final int personas;
  final int servicios;
  final int enBodega;
  final int fuera;
  final int resguardosSinFirmar;
}

typedef ConteoPorTipo = ({String tipoId, String nombre, FamiliaDeActivo familia, int cuantos});

class ListaDeActivos {
  const ListaDeActivos({
    required this.resumen,
    required this.porTipo,
    required this.activos,
    required this.vigentes,
    required this.deBaja,
  });

  factory ListaDeActivos.deJson(Map<String, dynamic> j) => ListaDeActivos(
    resumen: switch (_mapa(j['summary'])) {
      final r? => ResumenDeActivos.deJson(r),
      null => ResumenDeActivos.vacio,
    },
    porTipo: _lista(
      j['byType'],
      (t) => (
        tipoId: t['typeId'] as String,
        nombre: (t['name'] ?? '') as String,
        familia: FamiliaDeActivo.deCodigo(t['family']),
        cuantos: _entero(t['count']),
      ),
    ),
    activos: _lista(j['assets'], ActivoEnLista.deJson),
    vigentes: _entero(j['activeCount']),
    deBaja: _entero(j['disposedCount']),
  );

  final ResumenDeActivos resumen;
  final List<ConteoPorTipo> porTipo;
  final List<ActivoEnLista> activos;
  final int vigentes;
  final int deBaja;
}

// ===========================================================================
// El expediente
// ===========================================================================

class ArchivoDeActivo {
  const ArchivoDeActivo({
    required this.id,
    required this.clase,
    required this.vigente,
    required this.archivoId,
    required this.nombre,
    required this.tipoDeContenido,
    required this.bytes,
    required this.quien,
    required this.cuando,
  });

  factory ArchivoDeActivo.deJson(Map<String, dynamic> j) => ArchivoDeActivo(
    id: j['id'] as String,
    clase: (j['kind'] ?? '') as String,
    vigente: _si(j['isCurrent']),
    archivoId: j['fileId'] as String,
    nombre: (j['fileName'] ?? 'archivo') as String,
    tipoDeContenido: _texto(j['contentType']),
    bytes: _enteroONada(j['sizeBytes']),
    quien: (j['linkedBy'] ?? '') as String,
    cuando: _instante(j['linkedAt']),
  );

  final String id;

  /// `factura`, `foto` o `firmado`.
  final String clase;
  final bool vigente;
  final String archivoId;
  final String nombre;
  final String? tipoDeContenido;
  final int? bytes;
  final String quien;
  final DateTime? cuando;

  String get queEs => switch (clase) {
    'factura' => 'Factura',
    'foto' => 'Foto',
    'firmado' => 'Resguardo firmado',
    _ => 'Archivo',
  };
}

class DetalleDeActivo {
  const DetalleDeActivo({
    required this.id,
    required this.version,
    required this.folio,
    required this.nombre,
    required this.tipo,
    required this.marca,
    required this.modelo,
    required this.serie,
    required this.placas,
    required this.talla,
    required this.costoMenores,
    required this.compra,
    required this.proveedor,
    required this.valoresPropios,
    required this.notas,
    required this.alta,
    required this.quienLoDioDeAlta,
    required this.donde,
    required this.tenencias,
    required this.archivos,
    required this.baja,
    this.servicio = ServicioDeActivo.vacio,
    this.gastos = const [],
    this.lecturas = const [],
    this.vencimientos = const [],
    this.linea,
    this.lineas = const [],
  });

  factory DetalleDeActivo.deJson(Map<String, dynamic> j) => DetalleDeActivo(
    id: j['id'] as String,
    version: _entero(j['version']),
    folio: (j['code'] ?? '') as String,
    nombre: (j['name'] ?? '') as String,
    tipo: TipoDeActivo.deJson(j['type'] as Map<String, dynamic>),
    marca: _texto(j['brand']),
    modelo: _texto(j['model']),
    serie: _texto(j['serialNumber']),
    placas: _texto(j['plates']),
    talla: _texto(j['size']),
    costoMenores: _enteroONada(j['costMinor']),
    compra: _diaONada(j['purchasedOn']),
    proveedor: _texto(j['supplier']),
    valoresPropios: {
      if (_mapa(j['customValues']) case final m?)
        for (final e in m.entries)
          if (e.value is String) e.key: e.value as String,
    },
    notas: _texto(j['notes']),
    alta: _instante(j['createdAt']),
    quienLoDioDeAlta: (j['createdBy'] ?? '') as String,
    donde: _tenencia(j['holder']),
    tenencias: _lista(j['custodies'], Tenencia.deJson),
    archivos: _lista(j['files'], ArchivoDeActivo.deJson),
    baja: _baja(j['disposal']),
    servicio: switch (_mapa(j['service'])) {
      final m? => ServicioDeActivo.deJson(m),
      null => ServicioDeActivo.vacio,
    },
    gastos: _lista(j['expenses'], GastoDeActivo.deJson),
    lecturas: _lista(j['readings'], Lectura.deJson),
    vencimientos: _lista(j['deadlines'], VencimientoDeActivo.deJson),
    linea: switch (_mapa(j['line'])) {
      final m? => LineaDeActivo.deJson(m),
      null => null,
    },
    lineas: _lista(j['lines'], LineaEnCelular.deJson),
  );

  final String id;
  final int version;
  final String folio;
  final String nombre;
  final TipoDeActivo tipo;
  final String? marca;
  final String? modelo;
  final String? serie;
  final String? placas;
  final String? talla;
  final int? costoMenores;
  final DiaDeNegocio? compra;
  final String? proveedor;

  /// Por el id del campo propio.
  final Map<String, String> valoresPropios;
  final String? notas;
  final DateTime? alta;
  final String quienLoDioDeAlta;
  final Tenencia? donde;

  /// Todas, la de ahora primero.
  final List<Tenencia> tenencias;
  final List<ArchivoDeActivo> archivos;
  final BajaDeActivo? baja;

  /// 9B: el plan, el próximo servicio, el último kilometraje y lo gastado en el año.
  final ServicioDeActivo servicio;

  /// Todos, también los cancelados; el más reciente primero.
  final List<GastoDeActivo> gastos;

  /// Todas, también las canceladas; la más reciente primero.
  final List<Lectura> lecturas;

  /// Todos: vigentes, renovados y cancelados.
  final List<VencimientoDeActivo> vencimientos;

  /// 9C: si es una línea, su número, su plan y el celular en que va.
  final LineaDeActivo? linea;

  /// 9C: si es un celular, las líneas que lleva.
  final List<LineaEnCelular> lineas;

  bool get estaDeBaja => baja != null;

  /// Lo que se le puede registrar como gasto: a una línea, su recarga o su renta; a lo demás, lo de siempre.
  List<ClaseDeGasto> get clasesDeGasto => switch (linea) {
    final l? => [l.plan.gasto, ClaseDeGasto.otro],
    null => [for (final c in ClaseDeGasto.values) if (!c.esDeLinea) c],
  };

  List<VencimientoDeActivo> get vencimientosVigentes =>
      [for (final v in vencimientos) if (v.vigente) v]..sort((a, b) => a.vence.diasDesde(b.vence));

  /// Si su tipo lleva kilómetros u horas: la clase de lectura que se le captura.
  ClaseDeLectura? get claseDeLectura => tipo.llevaKm
      ? ClaseDeLectura.km
      : tipo.llevaHoras
      ? ClaseDeLectura.horas
      : null;

  ArchivoDeActivo? vigenteDe(String clase) =>
      archivos.where((a) => a.clase == clase && a.vigente).firstOrNull;
}

class SucesoDeActivo {
  const SucesoDeActivo({
    required this.clase,
    required this.motivo,
    required this.cambios,
    required this.quien,
    required this.cuando,
  });

  factory SucesoDeActivo.deJson(Map<String, dynamic> j) => SucesoDeActivo(
    clase: (j['kind'] ?? '') as String,
    motivo: _texto(j['reason']),
    cambios: [
      if (j['changes'] case final List<dynamic> l)
        for (final c in l)
          if (c is String) c,
    ],
    quien: _texto(j['by']),
    cuando: _instante(j['at']),
  );

  final String clase;
  final String? motivo;
  final List<String> cambios;
  final String? quien;
  final DateTime? cuando;

  String get queFue => switch (clase) {
    'alta' => 'Se dio de alta',
    'corregido' => 'Se corrigió',
    'entregado' => 'Se entregó',
    'baja' => 'Se dio de baja',
    'reactivado' => 'Se reactivó',
    'archivo' => 'Se subió un archivo',
    'resguardo_firmado' => 'Se subió el resguardo firmado',
    'gasto' => 'Se registró un gasto',
    'gasto_corregido' => 'Se corrigió un gasto',
    'gasto_cancelado' => 'Se canceló un gasto',
    'lectura' => 'Se capturó el kilometraje',
    'lectura_cancelada' => 'Se canceló una lectura',
    'vencimiento' => 'Se agregó un vencimiento',
    'vencimiento_renovado' => 'Se renovó un vencimiento',
    'vencimiento_cancelado' => 'Se canceló un vencimiento',
    'documento' => 'Se subió un documento',
    'servicio' => 'Se cambió cada cuánto le toca servicio',
    'celular' => 'Se cambió de celular',
    _ => clase,
  };

  /// Lo que acompaña al suceso: en una baja, una corrección o una cancelación es el **motivo**;
  /// en lo demás (un gasto, una lectura, un vencimiento…) es sólo una **nota**.
  String get rotuloDelMotivo => switch (clase) {
    'baja' || 'reactivado' || 'corregido' || 'gasto_corregido' => 'Motivo',
    _ when clase.endsWith('_cancelado') || clase.endsWith('_cancelada') => 'Motivo',
    _ => 'Nota',
  };
}

// ===========================================================================
// El resguardo
// ===========================================================================

class RenglonDeResguardo {
  const RenglonDeResguardo({
    required this.activoId,
    required this.folio,
    required this.nombre,
    required this.serie,
    required this.condicion,
    required this.loQueVa,
    required this.costoMenores,
  });

  factory RenglonDeResguardo.deJson(Map<String, dynamic> j) => RenglonDeResguardo(
    activoId: j['assetId'] as String,
    folio: (j['code'] ?? '') as String,
    nombre: (j['name'] ?? '') as String,
    serie: _texto(j['serialNumber']),
    condicion: CondicionDeActivo.deCodigo(j['condition']),
    loQueVa: _texto(j['accessories']),
    costoMenores: _enteroONada(j['costMinor']),
  );

  final String activoId;
  final String folio;
  final String nombre;
  final String? serie;
  final CondicionDeActivo? condicion;
  final String? loQueVa;
  final int? costoMenores;
}

class Resguardo {
  const Resguardo({
    required this.id,
    required this.folio,
    required this.empleadoId,
    required this.numero,
    required this.persona,
    required this.puesto,
    required this.dia,
    required this.entrego,
    required this.texto,
    required this.bienes,
    required this.firmado,
  });

  factory Resguardo.deJson(Map<String, dynamic> j) => Resguardo(
    id: j['id'] as String,
    folio: (j['code'] ?? '') as String,
    empleadoId: j['employeeId'] as String,
    numero: _entero(j['employeeNumber']),
    persona: (j['employeeName'] ?? '') as String,
    puesto: _texto(j['position']),
    dia: _dia(j['deliveredOn']),
    entrego: (j['deliveredBy'] ?? '') as String,
    texto: (j['body'] ?? '') as String,
    bienes: _lista(j['items'], RenglonDeResguardo.deJson),
    firmado: switch (_mapa(j['signed'])) {
      final f? => ArchivoDeActivo.deJson(f),
      null => null,
    },
  );

  final String id;
  final String folio;
  final String empleadoId;
  final int numero;
  final String persona;
  final String? puesto;
  final DiaDeNegocio dia;
  final String entrego;
  final String texto;
  final List<RenglonDeResguardo> bienes;
  final ArchivoDeActivo? firmado;
}

// ===========================================================================
// A quién entregar
// ===========================================================================

class PersonaParaEntregar {
  const PersonaParaEntregar({
    required this.id,
    required this.numero,
    required this.nombre,
    required this.puesto,
    required this.cuantos,
  });

  factory PersonaParaEntregar.deJson(Map<String, dynamic> j) => PersonaParaEntregar(
    id: j['id'] as String,
    numero: _entero(j['number']),
    nombre: (j['fullName'] ?? '') as String,
    puesto: _texto(j['position']),
    cuantos: _entero(j['assetCount']),
  );

  final String id;
  final int numero;
  final String nombre;
  final String? puesto;

  /// Cuántos activos tiene a cargo hoy.
  final int cuantos;

  String get enPantalla => '$nombre · No. $numero';
}

class LugarParaEntregar {
  const LugarParaEntregar({required this.id, required this.clave, required this.nombre, required this.detalle});

  factory LugarParaEntregar.deJson(Map<String, dynamic> j) => LugarParaEntregar(
    id: j['id'] as String,
    clave: (j['code'] ?? '') as String,
    nombre: (j['name'] ?? '') as String,
    detalle: _texto(j['detail']),
  );

  final String id;
  final String clave;
  final String nombre;
  final String? detalle;

  String get enPantalla => detalle == null ? nombre : '$nombre · $detalle';
}

class OpcionesDeEntrega {
  const OpcionesDeEntrega({required this.personas, required this.servicios, required this.sucursales});

  factory OpcionesDeEntrega.deJson(Map<String, dynamic> j) => OpcionesDeEntrega(
    personas: _lista(j['people'], PersonaParaEntregar.deJson),
    servicios: _lista(j['services'], LugarParaEntregar.deJson),
    sucursales: _lista(j['branches'], LugarParaEntregar.deJson),
  );

  static const vacias = OpcionesDeEntrega(personas: [], servicios: [], sucursales: []);

  final List<PersonaParaEntregar> personas;
  final List<LugarParaEntregar> servicios;
  final List<LugarParaEntregar> sucursales;
}

// ===========================================================================
// Lo que se manda
// ===========================================================================

/// La ficha de un activo: al darlo de alta y al corregirlo.
class FichaDeActivo {
  const FichaDeActivo({
    required this.tipoId,
    required this.nombre,
    this.marca,
    this.modelo,
    this.serie,
    this.placas,
    this.talla,
    this.costoMenores,
    this.compra,
    this.proveedor,
    this.valoresPropios = const {},
    this.notas,
    this.linea,
  });

  final String tipoId;
  final String nombre;
  final String? marca;
  final String? modelo;
  final String? serie;
  final String? placas;
  final String? talla;
  final int? costoMenores;
  final DiaDeNegocio? compra;
  final String? proveedor;
  final Map<String, String> valoresPropios;
  final String? notas;

  /// 9C: si el tipo es de línea.
  final LineaPorGuardar? linea;

  Map<String, Object?> get enJson => {
    'typeId': tipoId,
    'name': nombre.trim(),
    'brand': _limpio(marca),
    'model': _limpio(modelo),
    'serialNumber': _limpio(serie),
    'plates': _limpio(placas),
    'size': _limpio(talla),
    'costMinor': costoMenores,
    'purchasedOn': compra?.enTexto,
    'supplier': _limpio(proveedor),
    'customValues': {for (final e in valoresPropios.entries) e.key: _limpio(e.value)},
    'notes': _limpio(notas),
    if (linea != null) 'line': linea!.enJson,
  };
}

/// Otro bien que va en la misma entrega, en el mismo resguardo.
typedef OtroBien = ({String activoId, CondicionDeActivo? condicion, String? loQueVa});

/// A quién o a dónde se entrega.
class Entrega {
  const Entrega({
    required this.donde,
    this.empleadoId,
    this.servicioId,
    this.sucursalId,
    this.lugar,
    this.dia,
    this.condicion,
    this.notaDeCondicion,
    this.loQueVa,
    this.conResguardo,
    this.otros = const [],
  });

  final DondeEsta donde;
  final String? empleadoId;
  final String? servicioId;
  final String? sucursalId;
  final String? lugar;
  final DiaDeNegocio? dia;
  final CondicionDeActivo? condicion;
  final String? notaDeCondicion;
  final String? loQueVa;

  /// Nulo: lo que diga el tipo.
  final bool? conResguardo;
  final List<OtroBien> otros;

  Map<String, Object?> get enJson => {
    'kind': donde.codigo,
    'employeeId': donde == DondeEsta.persona ? empleadoId : null,
    'serviceId': donde == DondeEsta.servicio ? servicioId : null,
    'branchId': donde == DondeEsta.sucursal ? sucursalId : null,
    'place': donde == DondeEsta.fuera ? _limpio(lugar) : null,
    'on': dia?.enTexto,
    'condition': condicion?.codigo,
    'conditionNote': _limpio(notaDeCondicion),
    'accessories': _limpio(loQueVa),
    'receipt': conResguardo,
    if (otros.isNotEmpty && donde == DondeEsta.persona)
      'also': [
        for (final o in otros)
          {'assetId': o.activoId, 'condition': o.condicion?.codigo, 'accessories': _limpio(o.loQueVa)},
      ],
  };
}

class BajaPorGuardar {
  const BajaPorGuardar({
    required this.motivo,
    required this.dia,
    this.nota,
    this.comprador,
    this.importeMenores,
    this.cuentaId,
    this.forma,
  });

  final MotivoDeBaja motivo;
  final DiaDeNegocio dia;
  final String? nota;
  final String? comprador;
  final int? importeMenores;
  final String? cuentaId;
  final FormaDeCobro? forma;

  Map<String, Object?> get enJson {
    final vendido = motivo == MotivoDeBaja.vendido;
    final conDinero = vendido && (importeMenores ?? 0) > 0;

    return {
      'reason': motivo.codigo,
      'on': dia.enTexto,
      'note': _limpio(nota),
      'buyer': vendido ? _limpio(comprador) : null,
      'saleAmountMinor': conDinero ? importeMenores : null,
      'accountId': conDinero ? cuentaId : null,
      'form': conDinero ? forma?.codigo : null,
    };
  }
}

// ===========================================================================
// 9B · Gastos, kilometraje, vencimientos y servicio
// ===========================================================================

/// Qué fue un gasto. Cada uno es un egreso en Finanzas.
enum ClaseDeGasto {
  gasolina('gasolina', 'Gasolina'),
  servicio('servicio', 'Servicio'),
  reparacion('reparacion', 'Reparación'),
  llantas('llantas', 'Llantas'),
  tramite('tramite', 'Trámite o documento'),
  otro('otro', 'Otro'),

  /// 9C: de una línea de prepago.
  recarga('recarga', 'Recarga'),

  /// 9C: de una línea de plan.
  renta('renta', 'Renta');

  const ClaseDeGasto(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  bool get esDeLinea => this == recarga || this == renta;

  static ClaseDeGasto deCodigo(Object? c) => values.firstWhere((v) => v.codigo == c, orElse: () => otro);
}

enum ClaseDeLectura {
  km('km', 'Kilometraje', 'km'),
  horas('horas', 'Horas de uso', 'h');

  const ClaseDeLectura(this.codigo, this.nombre, this.unidad);

  final String codigo;
  final String nombre;
  final String unidad;

  static ClaseDeLectura deCodigo(Object? c) => c == 'horas' ? horas : km;
}

/// Cada cuánto le toca servicio: lo que llegue primero.
class PlanDeServicio {
  const PlanDeServicio({this.cadaKm, this.cadaHoras, this.cadaMeses});

  factory PlanDeServicio.deJson(Map<String, dynamic>? j) => j == null
      ? ninguno
      : PlanDeServicio(
          cadaKm: _enteroONada(j['everyKm']),
          cadaHoras: _enteroONada(j['everyHours']),
          cadaMeses: _enteroONada(j['everyMonths']),
        );

  static const ninguno = PlanDeServicio();

  final int? cadaKm;
  final int? cadaHoras;
  final int? cadaMeses;

  bool get lleva => cadaKm != null || cadaHoras != null || cadaMeses != null;

  /// «cada 5,000 km o 6 meses».
  String get enTexto => lleva
      ? 'cada ${[
          if (cadaKm case final k?) '${numeroConComas(k)} km',
          if (cadaHoras case final h?) '${numeroConComas(h)} h',
          if (cadaMeses case final m?) m == 1 ? '1 mes' : '$m meses',
        ].join(' o ')}'
      : 'sin servicio';

  Map<String, Object?> get enJson => {'everyKm': cadaKm, 'everyHours': cadaHoras, 'everyMonths': cadaMeses};
}

/// Quién canceló (o renovó), cuándo y por qué.
class CierreDeActivo {
  const CierreDeActivo({required this.quien, required this.cuando, required this.motivo});

  factory CierreDeActivo.deJson(Map<String, dynamic> j) =>
      CierreDeActivo(quien: (j['by'] ?? '') as String, cuando: _instante(j['at']), motivo: (j['reason'] ?? '') as String);

  final String quien;
  final DateTime? cuando;
  final String motivo;
}

CierreDeActivo? _cierre(Object? json) => switch (_mapa(json)) {
  final m? => CierreDeActivo.deJson(m),
  null => null,
};

/// Kilómetros u horas de uso en un día. **Sólo se agregan**: si se capturó mal, se cancela.
class Lectura {
  const Lectura({
    required this.id,
    required this.clase,
    required this.valor,
    required this.dia,
    required this.nota,
    required this.quien,
    required this.cuando,
    required this.cancelada,
    required this.gastoId,
  });

  factory Lectura.deJson(Map<String, dynamic> j) => Lectura(
    id: j['id'] as String,
    clase: ClaseDeLectura.deCodigo(j['kind']),
    valor: _entero(j['value']),
    dia: _dia(j['on']),
    nota: _texto(j['note']),
    quien: (j['by'] ?? '') as String,
    cuando: _instante(j['at']),
    cancelada: _cierre(j['cancellation']),
    gastoId: _texto(j['expenseId']),
  );

  final String id;
  final ClaseDeLectura clase;
  final int valor;
  final DiaDeNegocio dia;
  final String? nota;
  final String quien;
  final DateTime? cuando;
  final CierreDeActivo? cancelada;

  /// Si se capturó con un gasto.
  final String? gastoId;

  bool get vigente => cancelada == null;

  /// «48,210 km».
  String get enTexto => '${numeroConComas(valor)} ${clase.unidad}';
}

/// Un gasto del activo: un egreso en Finanzas (EGR-…).
class GastoDeActivo {
  const GastoDeActivo({
    required this.id,
    required this.clase,
    required this.egresoId,
    required this.folio,
    required this.importeMenores,
    required this.moneda,
    required this.dia,
    required this.forma,
    required this.cuentaId,
    required this.tarjetaId,
    required this.cuenta,
    required this.proveedor,
    required this.nota,
    required this.lectura,
    required this.factura,
    required this.cancelado,
    required this.quien,
    required this.cuando,
  });

  factory GastoDeActivo.deJson(Map<String, dynamic> j) => GastoDeActivo(
    id: j['id'] as String,
    clase: ClaseDeGasto.deCodigo(j['kind']),
    egresoId: (j['outflowId'] ?? '') as String,
    folio: (j['code'] ?? '') as String,
    importeMenores: _entero(j['amountMinor']),
    moneda: (j['currency'] ?? 'MXN') as String,
    dia: _dia(j['on']),
    forma: (j['form'] ?? '') as String,
    cuentaId: _texto(j['accountId']),
    tarjetaId: _texto(j['cardId']),
    cuenta: _texto(j['accountName']),
    proveedor: _texto(j['supplier']),
    nota: _texto(j['note']),
    lectura: switch (_mapa(j['reading'])) {
      final m? => Lectura.deJson(m),
      null => null,
    },
    factura: switch (_mapa(j['receipt'])) {
      final m? => ArchivoDeActivo.deJson(m),
      null => null,
    },
    cancelado: _cierre(j['cancellation']),
    quien: (j['by'] ?? '') as String,
    cuando: _instante(j['at']),
  );

  final String id;
  final ClaseDeGasto clase;
  final String egresoId;

  /// EGR-000231.
  final String folio;
  final int importeMenores;
  final String moneda;
  final DiaDeNegocio dia;

  /// `transferencia`, `efectivo`, `tarjeta`…
  final String forma;
  final String? cuentaId;
  final String? tarjetaId;

  /// La cuenta o la tarjeta de la que salió.
  final String? cuenta;

  /// El taller o proveedor.
  final String? proveedor;

  /// Qué se le hizo.
  final String? nota;
  final Lectura? lectura;
  final ArchivoDeActivo? factura;
  final CierreDeActivo? cancelado;
  final String quien;
  final DateTime? cuando;

  bool get vigente => cancelado == null;
  bool get conTarjeta => tarjetaId != null;
}

/// Algo que vence por fecha: seguro, verificación, garantía, licencia…
class VencimientoDeActivo {
  const VencimientoDeActivo({
    required this.id,
    required this.nombre,
    required this.nota,
    required this.vence,
    required this.estado,
    required this.renuevaId,
    required this.documento,
    required this.documentos,
    required this.quien,
    required this.cuando,
    required this.cerrado,
  });

  factory VencimientoDeActivo.deJson(Map<String, dynamic> j) => VencimientoDeActivo(
    id: j['id'] as String,
    nombre: (j['name'] ?? '') as String,
    nota: _texto(j['note']),
    vence: _dia(j['dueOn']),
    estado: (j['status'] ?? 'vigente') as String,
    renuevaId: _texto(j['replacesId']),
    documento: switch (_mapa(j['document'])) {
      final m? => ArchivoDeActivo.deJson(m),
      null => null,
    },
    documentos: _lista(j['documents'], ArchivoDeActivo.deJson),
    quien: (j['by'] ?? '') as String,
    cuando: _instante(j['at']),
    cerrado: _cierre(j['closed']),
  );

  final String id;
  final String nombre;
  final String? nota;
  final DiaDeNegocio vence;

  /// `vigente`, `renovado` o `cancelado`.
  final String estado;
  final String? renuevaId;

  /// El vigente (la póliza, la verificación…).
  final ArchivoDeActivo? documento;

  /// Todos, también los sustituidos.
  final List<ArchivoDeActivo> documentos;
  final String quien;
  final DateTime? cuando;
  final CierreDeActivo? cerrado;

  bool get vigente => estado == 'vigente';
  bool get cancelado => estado == 'cancelado';

  int diasQueFaltan(DiaDeNegocio hoy) => vence.diasDesde(hoy);
}

/// Cuándo le toca el siguiente servicio: lo que llegue primero.
class ProximoServicio {
  const ProximoServicio({
    required this.enKm,
    required this.enHoras,
    required this.dia,
    required this.kmQueFaltan,
    required this.horasQueFaltan,
    required this.diasQueFaltan,
    required this.toca,
    required this.vencido,
    required this.ultimoDia,
    required this.ultimoKm,
    required this.ultimasHoras,
  });

  factory ProximoServicio.deJson(Map<String, dynamic> j) => ProximoServicio(
    enKm: _enteroONada(j['atKm']),
    enHoras: _enteroONada(j['atHours']),
    dia: _diaONada(j['on']),
    kmQueFaltan: _enteroONada(j['kmLeft']),
    horasQueFaltan: _enteroONada(j['hoursLeft']),
    diasQueFaltan: _enteroONada(j['daysLeft']),
    toca: _si(j['due']),
    vencido: _si(j['overdue']),
    ultimoDia: _diaONada(j['lastOn']),
    ultimoKm: _enteroONada(j['lastKm']),
    ultimasHoras: _enteroONada(j['lastHours']),
  );

  final int? enKm;
  final int? enHoras;
  final DiaDeNegocio? dia;
  final int? kmQueFaltan;
  final int? horasQueFaltan;
  final int? diasQueFaltan;

  /// Ya está dentro del aviso.
  final bool toca;

  /// Ya se pasó.
  final bool vencido;

  /// El último servicio; nulo si nunca se ha registrado uno.
  final DiaDeNegocio? ultimoDia;
  final int? ultimoKm;
  final int? ultimasHoras;

  /// «a los 50,000 km o el 3 jun 2027».
  String enTexto(String Function(DiaDeNegocio) fecha) => [
    if (enKm case final k?) 'a los ${numeroConComas(k)} km',
    if (enHoras case final h?) 'a las ${numeroConComas(h)} h',
    if (dia case final d?) 'el ${fecha(d)}',
  ].join(' o ');

  /// Lo primero que llegaría: «53,210 km», «1,200 h» o la fecha.
  String corto(String Function(DiaDeNegocio) fecha) => switch ((enKm, enHoras, dia)) {
    (final k?, _, _) => '${numeroConComas(k)} km',
    (_, final h?, _) => '${numeroConComas(h)} h',
    (_, _, final d?) => fecha(d),
    _ => '—',
  };

  /// «faltan 1,790 km», «se pasó por 200 km», «faltan 12 días».
  String get loQueFalta {
    String de(int n, String unidad) =>
        n < 0 ? 'se pasó por ${numeroConComas(-n)} $unidad' : 'faltan ${numeroConComas(n)} $unidad';

    return [
      if (kmQueFaltan case final k?) de(k, 'km'),
      if (horasQueFaltan case final h?) de(h, 'h'),
      if (diasQueFaltan case final d?) de(d, d.abs() == 1 ? 'día' : 'días'),
    ].join(' · ');
  }
}

class ServicioDeActivo {
  const ServicioDeActivo({
    required this.plan,
    required this.proximo,
    required this.ultimoKm,
    required this.ultimasHoras,
    required this.anio,
    required this.gastadoMenores,
    required this.gasolinaMenores,
    required this.cuantosGastos,
  });

  factory ServicioDeActivo.deJson(Map<String, dynamic> j) => ServicioDeActivo(
    plan: PlanDeServicio.deJson(_mapa(j['plan'])),
    proximo: switch (_mapa(j['next'])) {
      final m? => ProximoServicio.deJson(m),
      null => null,
    },
    ultimoKm: switch (_mapa(j['lastKm'])) {
      final m? => Lectura.deJson(m),
      null => null,
    },
    ultimasHoras: switch (_mapa(j['lastHours'])) {
      final m? => Lectura.deJson(m),
      null => null,
    },
    anio: _entero(j['year']),
    gastadoMenores: _entero(j['spentMinor']),
    gasolinaMenores: _entero(j['fuelMinor']),
    cuantosGastos: _entero(j['expenseCount']),
  );

  static const vacio = ServicioDeActivo(
    plan: PlanDeServicio.ninguno,
    proximo: null,
    ultimoKm: null,
    ultimasHoras: null,
    anio: 0,
    gastadoMenores: 0,
    gasolinaMenores: 0,
    cuantosGastos: 0,
  );

  final PlanDeServicio plan;
  final ProximoServicio? proximo;
  final Lectura? ultimoKm;
  final Lectura? ultimasHoras;
  final int anio;

  /// Lo gastado este año, sin cancelados.
  final int gastadoMenores;

  /// De eso, en gasolina.
  final int gasolinaMenores;
  final int cuantosGastos;

  Lectura? ultimaDe(ClaseDeLectura c) => c == ClaseDeLectura.km ? ultimoKm : ultimasHoras;
}

class GastoPorGuardar {
  const GastoPorGuardar({
    required this.clase,
    required this.importeMenores,
    required this.dia,
    required this.forma,
    this.cuentaId,
    this.tarjetaId,
    this.proveedor,
    this.nota,
    this.lectura,
  });

  final ClaseDeGasto clase;
  final int importeMenores;
  final DiaDeNegocio dia;

  /// `transferencia`, `efectivo` o `tarjeta`.
  final String forma;
  final String? cuentaId;
  final String? tarjetaId;
  final String? proveedor;
  final String? nota;

  /// Los km (o las horas) al momento.
  final int? lectura;

  Map<String, Object?> get enJson => {
    'kind': clase.codigo,
    'amountMinor': importeMenores,
    'occurredOn': dia.enTexto,
    'accountId': tarjetaId == null ? cuentaId : null,
    'cardId': tarjetaId,
    'form': forma,
    'supplier': _limpio(proveedor),
    'note': _limpio(nota),
    'reading': lectura,
  };
}

/// `vencimiento`, `servicio`, `resguardo` o `sin_devolver`.
enum ClaseDePendiente {
  vencimiento('vencimiento', 'Vencimientos'),
  servicio('servicio', 'Servicio'),
  resguardo('resguardo', 'Resguardos'),
  sinDevolver('sin_devolver', 'Sin devolver'),

  /// 9C: la recarga o la renta de una línea.
  recarga('recarga', 'Recargas');

  const ClaseDePendiente(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static ClaseDePendiente deCodigo(Object? c) => values.firstWhere((v) => v.codigo == c, orElse: () => vencimiento);
}

/// Un renglón de «Por atender».
class PendienteDeActivo {
  const PendienteDeActivo({
    required this.clase,
    required this.titulo,
    required this.detalle,
    required this.activoId,
    required this.activoVersion,
    required this.folio,
    required this.nombre,
    required this.familia,
    required this.quienLoTiene,
    required this.dia,
    required this.falta,
    required this.unidad,
    required this.vencido,
    required this.vencimientoId,
    required this.resguardoId,
    required this.empleadoId,
    required this.extra,
  });

  factory PendienteDeActivo.deJson(Map<String, dynamic> j) => PendienteDeActivo(
    clase: ClaseDePendiente.deCodigo(j['kind']),
    titulo: (j['title'] ?? '') as String,
    detalle: _texto(j['detail']),
    activoId: j['assetId'] as String,
    activoVersion: _entero(j['assetVersion']),
    folio: (j['assetCode'] ?? '') as String,
    nombre: (j['assetName'] ?? '') as String,
    familia: FamiliaDeActivo.deCodigo(j['family']),
    quienLoTiene: _texto(j['holderName']),
    dia: _diaONada(j['dueOn']),
    falta: _enteroONada(j['left']),
    unidad: _texto(j['leftUnit']),
    vencido: _si(j['overdue']),
    vencimientoId: _texto(j['deadlineId']),
    resguardoId: _texto(j['receiptId']),
    empleadoId: _texto(j['employeeId']),
    extra: _texto(j['extra']),
  );

  final ClaseDePendiente clase;
  final String titulo;
  final String? detalle;
  final String activoId;
  final int activoVersion;
  final String folio;
  final String nombre;
  final FamiliaDeActivo familia;
  final String? quienLoTiene;
  final DiaDeNegocio? dia;

  /// Cuánto falta (negativo: ya se pasó), en [unidad]: `km`, `h` o `dias`.
  final int? falta;
  final String? unidad;
  final bool vencido;
  final String? vencimientoId;
  final String? resguardoId;
  final String? empleadoId;
  final String? extra;

  /// «Vencido hace 3 días», «En 22 días», «Faltan 300 km».
  String get cuanto {
    final n = falta;
    if (n == null) return vencido ? 'Vencido' : '';
    final u = switch (unidad) {
      'dias' => n.abs() == 1 ? 'día' : 'días',
      final x? => x,
      null => '',
    };

    if (unidad == 'dias') {
      return switch (n) {
        < 0 => 'Vencido hace ${-n} $u',
        0 => 'Vence hoy',
        _ => 'En $n $u',
      };
    }

    return n <= 0 ? 'Se pasó por ${numeroConComas(-n)} $u' : 'Faltan ${numeroConComas(n)} $u';
  }
}

class PorAtender {
  const PorAtender({
    required this.vencidos,
    required this.pronto,
    required this.prontoVencimientos,
    required this.prontoServicios,
    required this.resguardosSinFirmar,
    required this.sinDevolver,
    required this.renglones,
    this.prontoRecargas = 0,
  });

  factory PorAtender.deJson(Map<String, dynamic> j) => PorAtender(
    vencidos: _entero(j['overdue']),
    pronto: _entero(j['soon']),
    prontoVencimientos: _entero(j['soonDeadlines']),
    prontoServicios: _entero(j['soonServices']),
    resguardosSinFirmar: _entero(j['unsignedReceipts']),
    sinDevolver: _entero(j['notReturned']),
    renglones: _lista(j['items'], PendienteDeActivo.deJson),
    prontoRecargas: _entero(j['soonRecharges']),
  );

  final int vencidos;

  /// Todavía no vence, pero ya está dentro del aviso de su tipo.
  final int pronto;
  final int prontoVencimientos;
  final int prontoServicios;

  /// 9C: recargas y rentas de líneas que ya tocan.
  final int prontoRecargas;
  final int resguardosSinFirmar;
  final int sinDevolver;

  /// Lo vencido primero, luego lo próximo por fecha, los resguardos y lo que no se ha devuelto.
  final List<PendienteDeActivo> renglones;

  bool get nadaPendiente => renglones.isEmpty;
}

// ===========================================================================
// 9C · Las líneas y lo que tiene a cargo quien se da de baja
// ===========================================================================

/// Prepago (paquete cada tantos días) o de plan (renta y día de corte).
enum PlanDeLinea {
  prepago('prepago', 'prepago', ClaseDeGasto.recarga),
  plan('plan', 'de plan', ClaseDeGasto.renta);

  const PlanDeLinea(this.codigo, this.nombre, this.gasto);

  final String codigo;
  final String nombre;

  /// Lo que se le registra: recarga o renta.
  final ClaseDeGasto gasto;

  static PlanDeLinea deCodigo(Object? c) => c == 'plan' ? plan : prepago;
}

/// La siguiente recarga o renta.
class ProximoPagoDeLinea {
  const ProximoPagoDeLinea({
    required this.clase,
    required this.dia,
    required this.faltan,
    required this.importeMenores,
    required this.toca,
    required this.vencido,
  });

  factory ProximoPagoDeLinea.deJson(Map<String, dynamic> j) => ProximoPagoDeLinea(
    clase: ClaseDeGasto.deCodigo(j['kind']),
    dia: _dia(j['on']),
    faltan: _entero(j['daysLeft']),
    importeMenores: _enteroONada(j['amountMinor']),
    toca: _si(j['due']),
    vencido: _si(j['overdue']),
  );

  final ClaseDeGasto clase;
  final DiaDeNegocio dia;
  final int faltan;
  final int? importeMenores;

  /// Ya está dentro del aviso de su tipo.
  final bool toca;
  final bool vencido;

  /// «en 4 días», «hoy», «se pasó por 2 días».
  String get cuanto => switch (faltan) {
    < 0 => 'se pasó por ${-faltan} ${-faltan == 1 ? 'día' : 'días'}',
    0 => 'hoy',
    1 => 'mañana',
    _ => 'en $faltan días',
  };
}

/// El celular en el que va una línea.
typedef CelularDeLinea = ({String id, String folio, String nombre});

class LineaDeActivo {
  const LineaDeActivo({
    required this.numero,
    required this.compania,
    required this.plan,
    required this.chip,
    required this.paqueteMenores,
    required this.cadaDias,
    required this.rentaMenores,
    required this.diaDeCorte,
    required this.celular,
    required this.proximo,
  });

  factory LineaDeActivo.deJson(Map<String, dynamic> j) => LineaDeActivo(
    numero: (j['number'] ?? '') as String,
    compania: _texto(j['carrier']),
    plan: PlanDeLinea.deCodigo(j['plan']),
    chip: _texto(j['iccid']),
    paqueteMenores: _enteroONada(j['packageMinor']),
    cadaDias: _enteroONada(j['packageEveryDays']),
    rentaMenores: _enteroONada(j['rentMinor']),
    diaDeCorte: _enteroONada(j['cutDay']),
    celular: switch (_mapa(j['phone'])) {
      final m? => (id: m['id'] as String, folio: (m['code'] ?? '') as String, nombre: (m['name'] ?? '') as String),
      null => null,
    },
    proximo: switch (_mapa(j['next'])) {
      final m? => ProximoPagoDeLinea.deJson(m),
      null => null,
    },
  );

  final String numero;
  final String? compania;
  final PlanDeLinea plan;
  final String? chip;
  final int? paqueteMenores;
  final int? cadaDias;
  final int? rentaMenores;
  final int? diaDeCorte;

  /// Nulo: va sola.
  final CelularDeLinea? celular;

  /// Nulo si no se sabe: de prepago sin ninguna recarga, o sin cada cuántos días ni día de corte.
  final ProximoPagoDeLinea? proximo;

  bool get esPrepago => plan == PlanDeLinea.prepago;

  /// «Telcel · prepago · chip ICCID 8952…».
  String get debajo => [
    if (compania case final c?) c,
    plan.nombre,
    if (chip case final x?) 'chip ICCID $x',
  ].join(' · ');
}

class LineaEnCelular {
  const LineaEnCelular({required this.id, required this.folio, required this.numero, required this.compania, required this.plan});

  factory LineaEnCelular.deJson(Map<String, dynamic> j) => LineaEnCelular(
    id: j['id'] as String,
    folio: (j['code'] ?? '') as String,
    numero: (j['number'] ?? '') as String,
    compania: _texto(j['carrier']),
    plan: PlanDeLinea.deCodigo(j['plan']),
  );

  final String id;
  final String folio;
  final String numero;
  final String? compania;
  final PlanDeLinea plan;
}

class LineaPorGuardar {
  const LineaPorGuardar({
    required this.numero,
    required this.plan,
    this.compania,
    this.chip,
    this.paqueteMenores,
    this.cadaDias,
    this.rentaMenores,
    this.diaDeCorte,
    this.celularId,
  });

  final String numero;
  final PlanDeLinea plan;
  final String? compania;
  final String? chip;
  final int? paqueteMenores;
  final int? cadaDias;
  final int? rentaMenores;
  final int? diaDeCorte;

  /// Sólo al darla de alta: el celular en que va.
  final String? celularId;

  Map<String, Object?> get enJson {
    final prepago = plan == PlanDeLinea.prepago;

    return {
      'number': numero.trim(),
      'carrier': _limpio(compania),
      'plan': plan.codigo,
      'iccid': _limpio(chip),
      'packageMinor': prepago ? paqueteMenores : null,
      'packageEveryDays': prepago ? cadaDias : null,
      'rentMinor': prepago ? null : rentaMenores,
      'cutDay': prepago ? null : diaDeCorte,
      'phoneId': celularId,
    };
  }
}

/// Un bien que tiene a cargo quien se va a dar de baja.
class BienACargo {
  const BienACargo({
    required this.id,
    required this.version,
    required this.folio,
    required this.nombre,
    required this.tipo,
    required this.familia,
    required this.desde,
    required this.condicion,
    required this.costoMenores,
    required this.resguardo,
    required this.pideCondicion,
    required this.lineas,
  });

  factory BienACargo.deJson(Map<String, dynamic> j) => BienACargo(
    id: j['assetId'] as String,
    version: _entero(j['version']),
    folio: (j['code'] ?? '') as String,
    nombre: (j['name'] ?? '') as String,
    tipo: (j['typeName'] ?? '') as String,
    familia: FamiliaDeActivo.deCodigo(j['family']),
    desde: _dia(j['since']),
    condicion: CondicionDeActivo.deCodigo(j['condition']),
    costoMenores: _enteroONada(j['costMinor']),
    resguardo: _texto(j['receiptCode']),
    pideCondicion: _si(j['requiresCondition']),
    lineas: _lista(j['lines'], LineaEnCelular.deJson),
  );

  final String id;
  final int version;
  final String folio;
  final String nombre;
  final String tipo;
  final FamiliaDeActivo familia;
  final DiaDeNegocio desde;
  final CondicionDeActivo? condicion;
  final int? costoMenores;
  final String? resguardo;
  final bool pideCondicion;

  /// Si es un celular: las líneas que lleva. Siguen su suerte.
  final List<LineaEnCelular> lineas;
}

class BienesACargo {
  const BienesACargo({
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    required this.bienes,
    required this.costoMenores,
    required this.resguardos,
  });

  factory BienesACargo.deJson(Map<String, dynamic> j) => BienesACargo(
    empleadoId: j['employeeId'] as String,
    numero: _entero(j['number']),
    nombre: (j['fullName'] ?? '') as String,
    bienes: _lista(j['items'], BienACargo.deJson),
    costoMenores: _entero(j['costMinor']),
    resguardos: _textos(j['receipts']),
  );

  final String empleadoId;
  final int numero;
  final String nombre;
  final List<BienACargo> bienes;
  final int costoMenores;
  final List<String> resguardos;

  bool get nada => bienes.isEmpty;
}

/// Qué pasa con un bien al dar de baja a quien lo tiene.
enum QuePasaConElBien {
  devolvio('devolvio', 'Lo devolvió'),
  pasa('pasa', 'Pasa a alguien más'),
  perdido('perdido', 'Se perdió o dañó');

  const QuePasaConElBien(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

/// Lo decidido para un bien.
class BienEnLaBaja {
  const BienEnLaBaja({
    required this.activoId,
    required this.quePasa,
    this.donde,
    this.sucursalId,
    this.servicioId,
    this.lugar,
    this.condicion,
    this.empleadoId,
    this.quePaso,
    this.motivo,
    this.cobroMenores,
  });

  final String activoId;
  final QuePasaConElBien quePasa;

  /// Si lo devolvió: sucursal, servicio o fuera.
  final DondeEsta? donde;
  final String? sucursalId;
  final String? servicioId;
  final String? lugar;
  final CondicionDeActivo? condicion;

  /// Si pasa a alguien más.
  final String? empleadoId;

  /// Si se perdió o dañó.
  final String? quePaso;

  /// `robado` o `danado`.
  final MotivoDeBaja? motivo;

  /// Si se le cobra.
  final int? cobroMenores;

  Map<String, Object?> get enJson => switch (quePasa) {
    QuePasaConElBien.devolvio => {
      'assetId': activoId,
      'action': quePasa.codigo,
      'kind': donde?.codigo,
      'branchId': donde == DondeEsta.sucursal ? sucursalId : null,
      'serviceId': donde == DondeEsta.servicio ? servicioId : null,
      'place': donde == DondeEsta.fuera ? _limpio(lugar) : null,
      'condition': condicion?.codigo,
    },
    QuePasaConElBien.pasa => {
      'assetId': activoId,
      'action': quePasa.codigo,
      'employeeId': empleadoId,
      'condition': condicion?.codigo,
    },
    QuePasaConElBien.perdido => {
      'assetId': activoId,
      'action': quePasa.codigo,
      'reason': _limpio(quePaso),
      'disposalReason': motivo?.codigo,
      'chargeMinor': cobroMenores,
    },
  };
}

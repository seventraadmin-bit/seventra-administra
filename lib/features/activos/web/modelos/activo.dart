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

  bool get estaDeBaja => baja != null;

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
    _ => clase,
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

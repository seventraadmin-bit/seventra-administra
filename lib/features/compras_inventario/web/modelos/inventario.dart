/// **COMPRAS E INVENTARIO** (10A): lo que se cuenta por cantidad, nuevo y usado, por talla y
/// bodega; y las compras, que son un egreso de Finanzas y meten lo comprado a su bodega.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/modelos/finanzas.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

DateTime? _cuando(Object? json) => switch (json) {
  final String s => DateTime.tryParse(s)?.toLocal(),
  _ => null,
};

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  if (json is List)
    for (final x in json)
      if (x is Map<String, dynamic>) leer(x),
];

List<String> _textos(Object? json) => [
  if (json is List)
    for (final x in json)
      if (x is String) x,
];

// ===========================================================================
// Lo de siempre
// ===========================================================================

/// Nuevo o usado. **Lo usado nunca vuelve a contar como nuevo.**
enum EstadoDePieza {
  nuevo('nuevo', 'Nuevo', 'nuevas'),
  usado('usado', 'Usado', 'usadas');

  const EstadoDePieza(this.codigo, this.nombre, this.plural);

  final String codigo;
  final String nombre;

  /// «52 nuevas».
  final String plural;

  static EstadoDePieza deCodigo(String? c) => c == 'usado' ? usado : nuevo;
}

/// Activos o archivados: 🚫 nunca juntos.
enum EstadoDeLista {
  vigentes('vigentes'),
  archivados('archivados');

  const EstadoDeLista(this.codigo);

  final String codigo;
}

/// Cómo está un artículo contra su mínimo.
enum EstadoDeArticulo {
  bien('bien'),
  bajoElMinimo('bajo_minimo'),
  tallaBajoElMinimo('talla_bajo_minimo'),
  sinMinimo('sin_minimo');

  const EstadoDeArticulo(this.codigo);

  final String codigo;

  static EstadoDeArticulo deCodigo(String? c) =>
      values.where((e) => e.codigo == c).firstOrNull ?? EstadoDeArticulo.sinMinimo;
}

/// Una bodega: es una sucursal de Organización.
class Bodega {
  const Bodega({required this.id, required this.codigo, required this.nombre});

  factory Bodega.deJson(Map<String, dynamic> j) =>
      Bodega(id: j['id'] as String, codigo: j['code'] as String? ?? '', nombre: j['name'] as String);

  final String id;
  final String codigo;
  final String nombre;
}

class CategoriaDeInventario {
  const CategoriaDeInventario({
    required this.id,
    required this.version,
    required this.nombre,
    required this.archivada,
    required this.articulos,
  });

  factory CategoriaDeInventario.deJson(Map<String, dynamic> j) => CategoriaDeInventario(
    id: j['id'] as String,
    version: j['version'] as int,
    nombre: j['name'] as String,
    archivada: j['archived'] as bool? ?? false,
    articulos: j['itemCount'] as int? ?? 0,
  );

  final String id;
  final int version;
  final String nombre;
  final bool archivada;

  /// Cuántos artículos vigentes tiene.
  final int articulos;
}

/// Cuánto vale lo usado, en % del costo promedio. Sin guardar nunca: 50 %.
class AjustesDeInventario {
  const AjustesDeInventario({required this.version, required this.usadoPct, required this.deSiempre});

  factory AjustesDeInventario.deJson(Map<String, dynamic> j) => AjustesDeInventario(
    version: j['version'] as int,
    usadoPct: j['usedValuePct'] as int,
    deSiempre: j['isDefault'] as bool? ?? false,
  );

  final int version;
  final int usadoPct;
  final bool deSiempre;
}

/// «27 piezas», «1 par»: la unidad tal como la escribió la empresa.
///
/// **LA MISMA REGLA QUE EL SERVIDOR** (`RevisionDeInventario.Cantidad`, etapa 15): el
/// resguardo en PDF y la pantalla tienen que decir lo mismo. El plural sencillo del
/// español —«pieza» → «piezas», «par» → «pares», «luz» → «luces»— y **nada más**: no
/// se toca lo que ya viene en plural o abreviado («pzas», «PZAS», «kg», «lt», «pza.»),
/// ni lo que trae varias palabras («rollo de 50 m»). Antes «2 pzas» salía «2 pzases».
String cantidadCon(int n, String unidad) {
  final texto = numeroConComas(n);

  if (n == 1 || !_llevaPlural(unidad)) return '$texto $unidad'.trim();

  final ultima = unidad[unidad.length - 1].toLowerCase();
  final plural = 'aeiouáéó'.contains(ultima)
      ? '${unidad}s'
      : ultima == 'z'
      ? '${unidad.substring(0, unidad.length - 1)}ces'
      : '${unidad}es';

  return '$texto $plural';
}

/// ¿Se le pone plural? Sólo a una palabra de **más de dos letras**, **con alguna vocal**
/// y que **no termine en s, S ni punto**: lo demás es una abreviatura o ya está en plural.
bool _llevaPlural(String unidad) =>
    unidad.length > 2 &&
    !unidad.contains(' ') &&
    !unidad.endsWith('s') &&
    !unidad.endsWith('S') &&
    !unidad.endsWith('.') &&
    unidad.split('').any('aeiouáéíóúAEIOUÁÉÍÓÚ'.contains);

/// `1,234`.
String numeroConComas(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');

  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }

  return b.toString();
}

// ===========================================================================
// La lista de artículos (p10-1)
// ===========================================================================

typedef HayEnBodega = ({String bodegaId, String nombre, int cantidad});

class ArticuloEnLista {
  const ArticuloEnLista({
    required this.id,
    required this.version,
    required this.nombre,
    required this.categoriaId,
    required this.categoria,
    required this.unidad,
    required this.tallas,
    required this.nuevas,
    required this.usadas,
    required this.porBodega,
    required this.minimo,
    required this.minimoPorTalla,
    required this.costoPromedioMenores,
    required this.valorMenores,
    required this.moneda,
    required this.estado,
    required this.tallasBajo,
    required this.archivado,
  });

  factory ArticuloEnLista.deJson(Map<String, dynamic> j) => ArticuloEnLista(
    id: j['id'] as String,
    version: j['version'] as int,
    nombre: j['name'] as String,
    categoriaId: j['categoryId'] as String,
    categoria: j['categoryName'] as String,
    unidad: j['unit'] as String,
    tallas: _textos(j['sizes']),
    nuevas: j['new'] as int,
    usadas: j['used'] as int,
    porBodega: _lista(
      j['byBranch'],
      (b) => (bodegaId: b['branchId'] as String, nombre: b['name'] as String, cantidad: b['quantity'] as int),
    ),
    minimo: j['minimum'] as int?,
    minimoPorTalla: j['minimumBySize'] as bool? ?? false,
    costoPromedioMenores: j['averageCostMinor'] as int?,
    valorMenores: j['valueMinor'] as int,
    moneda: j['currency'] as String? ?? 'MXN',
    estado: EstadoDeArticulo.deCodigo(j['status'] as String?),
    tallasBajo: _textos(j['sizesBelow']),
    archivado: j['archived'] as bool? ?? false,
  );

  final String id;
  final int version;
  final String nombre;
  final String categoriaId;
  final String categoria;
  final String unidad;

  /// Vacía: no se maneja por talla.
  final List<String> tallas;
  final int nuevas;
  final int usadas;
  final List<HayEnBodega> porBodega;

  /// El mínimo total si es uno solo; nulo si va por talla o no tiene.
  final int? minimo;
  final bool minimoPorTalla;
  final int? costoPromedioMenores;
  final int valorMenores;
  final String moneda;
  final EstadoDeArticulo estado;

  /// «27 · Bodega Matriz».
  final List<String> tallasBajo;
  final bool archivado;

  int get hay => nuevas + usadas;

  /// «Uniformes · par · tallas 25 a 29».
  String get debajo => [
    categoria,
    unidad,
    switch (tallas) {
      [] => null,
      [final una] => 'talla $una',
      final t => 'tallas ${t.first} a ${t.last}',
    },
  ].nonNulls.join(' · ');
}

typedef ConteoPorCategoria = ({String id, String nombre, int cuantos});

/// Una talla de un artículo en una bodega, bajo su mínimo.
class AvisoDeMinimo {
  const AvisoDeMinimo({
    required this.articuloId,
    required this.articulo,
    required this.unidad,
    required this.bodegaId,
    required this.bodega,
    required this.talla,
    required this.hay,
    required this.minimo,
    required this.ultimoCostoMenores,
    required this.ultimoProveedor,
  });

  factory AvisoDeMinimo.deJson(Map<String, dynamic> j) => AvisoDeMinimo(
    articuloId: j['itemId'] as String,
    articulo: j['itemName'] as String,
    unidad: j['unit'] as String,
    bodegaId: j['branchId'] as String,
    bodega: j['branchName'] as String,
    talla: j['size'] as String? ?? '',
    hay: j['quantity'] as int,
    minimo: j['minimum'] as int,
    ultimoCostoMenores: j['lastCostMinor'] as int?,
    ultimoProveedor: j['lastSupplier'] as String?,
  );

  final String articuloId;
  final String articulo;
  final String unidad;
  final String bodegaId;
  final String bodega;
  final String talla;
  final int hay;
  final int minimo;
  final int? ultimoCostoMenores;
  final String? ultimoProveedor;
}

class ResumenDeInventario {
  const ResumenDeInventario({
    required this.articulos,
    required this.categorias,
    required this.bodegas,
    required this.valorMenores,
    required this.moneda,
    required this.usadoPct,
    required this.bajoElMinimo,
    required this.articulosBajo,
    required this.tallasBajo,
  });

  factory ResumenDeInventario.deJson(Map<String, dynamic> j) => ResumenDeInventario(
    articulos: j['items'] as int,
    categorias: j['categories'] as int,
    bodegas: j['branches'] as int,
    valorMenores: j['valueMinor'] as int,
    moneda: j['currency'] as String? ?? 'MXN',
    usadoPct: j['usedValuePct'] as int,
    bajoElMinimo: j['belowMinimum'] as int,
    articulosBajo: j['itemsBelow'] as int,
    tallasBajo: j['sizesBelow'] as int,
  );

  final int articulos;
  final int categorias;
  final int bodegas;
  final int valorMenores;
  final String moneda;
  final int usadoPct;

  /// Cuántos avisos: cada talla de cada bodega cuenta.
  final int bajoElMinimo;
  final int articulosBajo;
  final int tallasBajo;
}

class ListaDeArticulos {
  const ListaDeArticulos({
    required this.resumen,
    required this.porCategoria,
    required this.articulos,
    required this.vigentes,
    required this.archivados,
    required this.bodegas,
    required this.avisos,
  });

  factory ListaDeArticulos.deJson(Map<String, dynamic> j) => ListaDeArticulos(
    resumen: ResumenDeInventario.deJson(j['summary'] as Map<String, dynamic>),
    porCategoria: _lista(
      j['byCategory'],
      (c) => (id: c['id'] as String, nombre: c['name'] as String, cuantos: c['count'] as int),
    ),
    articulos: _lista(j['items'], ArticuloEnLista.deJson),
    vigentes: j['activeCount'] as int,
    archivados: j['archivedCount'] as int,
    bodegas: _lista(j['branches'], Bodega.deJson),
    avisos: _lista(j['alerts'], AvisoDeMinimo.deJson),
  );

  final ResumenDeInventario resumen;
  final List<ConteoPorCategoria> porCategoria;
  final List<ArticuloEnLista> articulos;
  final int vigentes;
  final int archivados;
  final List<Bodega> bodegas;
  final List<AvisoDeMinimo> avisos;
}

// ===========================================================================
// Un artículo (p10-3)
// ===========================================================================

/// Cuánto hay en una bodega de una talla, nuevo y usado, contra su mínimo.
class Existencia {
  const Existencia({
    required this.bodegaId,
    required this.bodega,
    required this.talla,
    required this.nuevas,
    required this.usadas,
    required this.minimo,
    required this.bajoElMinimo,
  });

  factory Existencia.deJson(Map<String, dynamic> j) => Existencia(
    bodegaId: j['branchId'] as String,
    bodega: j['branchName'] as String,
    talla: j['size'] as String? ?? '',
    nuevas: j['new'] as int,
    usadas: j['used'] as int,
    minimo: j['minimum'] as int,
    bajoElMinimo: j['belowMinimum'] as bool? ?? false,
  );

  final String bodegaId;
  final String bodega;
  final String talla;
  final int nuevas;
  final int usadas;

  /// Cero: sin mínimo.
  final int minimo;
  final bool bajoElMinimo;

  int get total => nuevas + usadas;

  int de(EstadoDePieza e) => e == EstadoDePieza.nuevo ? nuevas : usadas;
}

class MinimoDeArticulo {
  const MinimoDeArticulo({required this.bodegaId, required this.bodega, required this.talla, required this.minimo});

  factory MinimoDeArticulo.deJson(Map<String, dynamic> j) => MinimoDeArticulo(
    bodegaId: j['branchId'] as String,
    bodega: j['branchName'] as String,
    talla: j['size'] as String? ?? '',
    minimo: j['minQty'] as int,
  );

  final String bodegaId;
  final String bodega;

  /// Vacía: todas las tallas juntas en esa bodega.
  final String talla;
  final int minimo;
}

/// Cómo entró o salió existencia.
enum ClaseDeMovimientoDeInventario {
  compra('compra', 'Compra'),
  entrada('entrada', 'Entrada'),
  ajuste('ajuste', 'Ajuste'),
  traspaso('traspaso', 'Traspaso'),
  entrega('entrega', 'Entrega'),
  regreso('regreso', 'Regreso'),
  cancelacion('cancelacion', 'Cancelación');

  const ClaseDeMovimientoDeInventario(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static ClaseDeMovimientoDeInventario deCodigo(String? c) =>
      values.where((e) => e.codigo == c).firstOrNull ?? ClaseDeMovimientoDeInventario.entrada;
}

class MovimientoDeInventario {
  const MovimientoDeInventario({
    required this.id,
    required this.clase,
    required this.bodegaId,
    required this.bodega,
    required this.talla,
    required this.estado,
    required this.cantidad,
    required this.costoMenores,
    required this.motivo,
    required this.dia,
    required this.traspasoId,
    required this.otraBodega,
    required this.compra,
    required this.proveedor,
    required this.cancelaA,
    required this.cancelado,
    required this.quien,
    required this.cuando,
    this.conteo,
  });

  factory MovimientoDeInventario.deJson(Map<String, dynamic> j) => MovimientoDeInventario(
    id: j['id'] as String,
    clase: ClaseDeMovimientoDeInventario.deCodigo(j['kind'] as String?),
    bodegaId: j['branchId'] as String,
    bodega: j['branchName'] as String,
    talla: j['size'] as String? ?? '',
    estado: EstadoDePieza.deCodigo(j['condition'] as String?),
    cantidad: j['quantity'] as int,
    costoMenores: j['unitCostMinor'] as int?,
    motivo: j['reason'] as String?,
    dia: _dia(j['occurredOn']),
    traspasoId: j['transferId'] as String?,
    otraBodega: switch (j['otherBranch']) {
      final Map<String, dynamic> b => Bodega.deJson(b),
      _ => null,
    },
    compra: switch (j['purchase']) {
      {'id': final String id, 'code': final String folio} => (id: id, folio: folio),
      _ => null,
    },
    proveedor: j['supplier'] as String?,
    cancelaA: j['cancelsId'] as String?,
    cancelado: j['cancelled'] as bool? ?? false,
    quien: j['createdBy'] as String? ?? '',
    cuando: _cuando(j['createdAt']),
    conteo: j['countCode'] as String?,
  );

  final String id;
  final ClaseDeMovimientoDeInventario clase;
  final String bodegaId;
  final String bodega;
  final String talla;
  final EstadoDePieza estado;

  /// Con signo: menos es lo que salió.
  final int cantidad;
  final int? costoMenores;
  final String? motivo;
  final DiaDeNegocio dia;
  final String? traspasoId;
  final Bodega? otraBodega;
  final ({String id, String folio})? compra;
  final String? proveedor;

  /// El folio del conteo del que salió el ajuste: ése no se cancela suelto, se cuenta otra vez.
  final String? conteo;

  /// Si éste deshace a otro.
  final String? cancelaA;

  /// Si otro lo deshizo.
  final bool cancelado;
  final String quien;
  final DateTime? cuando;

  /// Lo que se puede cancelar a mano: una entrada, un ajuste o un traspaso vigente. Lo de una
  /// compra, desde la compra.
  bool get seCancelaAqui =>
      !cancelado &&
      cancelaA == null &&
      conteo == null &&
      (clase == ClaseDeMovimientoDeInventario.entrada ||
          clase == ClaseDeMovimientoDeInventario.ajuste ||
          clase == ClaseDeMovimientoDeInventario.traspaso);
}

/// Una partida de una compra de este artículo.
class CompraDeArticulo {
  const CompraDeArticulo({
    required this.compraId,
    required this.folio,
    required this.dia,
    required this.proveedor,
    required this.bodega,
    required this.talla,
    required this.cantidad,
    required this.precioMenores,
    required this.cancelada,
  });

  factory CompraDeArticulo.deJson(Map<String, dynamic> j) => CompraDeArticulo(
    compraId: j['purchaseId'] as String,
    folio: j['code'] as String,
    dia: _dia(j['occurredOn']),
    proveedor: j['supplier'] as String,
    bodega: j['branchName'] as String,
    talla: j['size'] as String? ?? '',
    cantidad: j['quantity'] as int,
    precioMenores: j['unitPriceMinor'] as int,
    cancelada: j['cancelled'] as bool? ?? false,
  );

  final String compraId;
  final String folio;
  final DiaDeNegocio dia;
  final String proveedor;
  final String bodega;
  final String talla;
  final int cantidad;
  final int precioMenores;
  final bool cancelada;
}

class DetalleDeArticulo {
  const DetalleDeArticulo({
    required this.id,
    required this.version,
    required this.nombre,
    required this.categoria,
    required this.unidad,
    required this.tallas,
    required this.costoDeReferenciaMenores,
    required this.moneda,
    required this.regresa,
    required this.seReusa,
    required this.vaEnResguardo,
    required this.descuentos,
    required this.notas,
    required this.archivado,
    required this.estado,
    required this.nuevas,
    required this.usadas,
    required this.costoPromedioMenores,
    required this.usadaValeMenores,
    required this.usadoPct,
    required this.valorMenores,
    required this.existencias,
    required this.minimos,
    required this.movimientos,
    required this.compras,
    required this.bodegas,
    required this.quien,
    required this.alta,
  });

  factory DetalleDeArticulo.deJson(Map<String, dynamic> j) => DetalleDeArticulo(
    id: j['id'] as String,
    version: j['version'] as int,
    nombre: j['name'] as String,
    categoria: CategoriaDeInventario.deJson(j['category'] as Map<String, dynamic>),
    unidad: j['unit'] as String,
    tallas: _textos(j['sizes']),
    costoDeReferenciaMenores: j['referenceCostMinor'] as int?,
    moneda: j['currency'] as String? ?? 'MXN',
    regresa: j['returnable'] as bool? ?? false,
    seReusa: j['reusable'] as bool? ?? false,
    vaEnResguardo: j['onReceipt'] as bool? ?? true,
    descuentos: j['chargeInstallments'] as int?,
    notas: j['notes'] as String?,
    archivado: j['archived'] as bool? ?? false,
    estado: EstadoDeArticulo.deCodigo(j['status'] as String?),
    nuevas: j['new'] as int,
    usadas: j['used'] as int,
    costoPromedioMenores: j['averageCostMinor'] as int?,
    usadaValeMenores: j['usedValueMinor'] as int?,
    usadoPct: j['usedValuePct'] as int,
    valorMenores: j['valueMinor'] as int,
    existencias: _lista(j['stock'], Existencia.deJson),
    minimos: _lista(j['minimums'], MinimoDeArticulo.deJson),
    movimientos: _lista(j['movements'], MovimientoDeInventario.deJson),
    compras: _lista(j['purchases'], CompraDeArticulo.deJson),
    bodegas: _lista(j['branches'], Bodega.deJson),
    quien: j['createdBy'] as String? ?? '',
    alta: _cuando(j['createdAt']),
  );

  final String id;
  final int version;
  final String nombre;
  final CategoriaDeInventario categoria;
  final String unidad;
  final List<String> tallas;
  final int? costoDeReferenciaMenores;
  final String moneda;
  final bool regresa;
  final bool seReusa;
  final bool vaEnResguardo;

  /// Si se le cobra a la persona, en cuántos descuentos. Nulo: no se cobra.
  final int? descuentos;
  final String? notas;
  final bool archivado;
  final EstadoDeArticulo estado;
  final int nuevas;
  final int usadas;
  final int? costoPromedioMenores;
  final int? usadaValeMenores;
  final int usadoPct;
  final int valorMenores;
  final List<Existencia> existencias;
  final List<MinimoDeArticulo> minimos;
  final List<MovimientoDeInventario> movimientos;
  final List<CompraDeArticulo> compras;
  final List<Bodega> bodegas;
  final String quien;
  final DateTime? alta;

  int get hay => nuevas + usadas;

  bool get porTalla => tallas.isNotEmpty;

  /// Las tallas como se ven: con la vacía, «—».
  List<String> get tallasOUna => porTalla ? tallas : const [''];

  Existencia? en(String bodegaId, String talla) =>
      existencias.where((e) => e.bodegaId == bodegaId && e.talla == talla).firstOrNull;

  /// Cuánto hay de un estado en una bodega y talla.
  int hayDe(String bodegaId, String talla, EstadoDePieza estado) => en(bodegaId, talla)?.de(estado) ?? 0;
}

/// Un renglón del historial.
class SucesoDeInventario {
  const SucesoDeInventario({
    required this.clase,
    required this.motivo,
    required this.cambios,
    required this.quien,
    required this.cuando,
  });

  factory SucesoDeInventario.deJson(Map<String, dynamic> j) => SucesoDeInventario(
    clase: j['kind'] as String,
    motivo: j['reason'] as String?,
    cambios: _textos(j['changes']),
    quien: j['by'] as String?,
    cuando: _cuando(j['at']),
  );

  final String clase;
  final String? motivo;
  final List<String> cambios;
  final String? quien;
  final DateTime? cuando;

  String get queFue => switch (clase) {
    'alta' => 'Se dio de alta',
    'corregido' => 'Se corrigió',
    'corregida' => 'Se corrigió',
    'archivado' => 'Se archivó',
    'reactivado' => 'Se reactivó',
    'minimo' => 'Cambió el mínimo',
    'entrada' => 'Entrada',
    'ajuste' => 'Ajuste',
    'traspaso' => 'Traspaso',
    'movimiento_cancelado' => 'Se canceló un movimiento',
    'archivo' => 'Se subió la factura',
    'cancelada' => 'Se canceló',
    'entregado' => 'Se entregó',
    'regreso' => 'Regresó de lavandería o reparación',
    'recibido' => 'Se recibió lo que regresó',
    'baja' => 'Se recibió al darlo de baja',
    'entrega_cancelada' => 'Se canceló una entrega',
    final otro => otro,
  };
}

// ===========================================================================
// Lo que se captura
// ===========================================================================

/// La ficha de un artículo, como se manda.
class ArticuloPorGuardar {
  const ArticuloPorGuardar({
    required this.nombre,
    required this.categoriaId,
    required this.unidad,
    required this.tallas,
    required this.costoDeReferenciaMenores,
    required this.regresa,
    required this.seReusa,
    required this.vaEnResguardo,
    required this.descuentos,
    required this.notas,
  });

  final String nombre;
  final String categoriaId;
  final String unidad;
  final List<String> tallas;
  final int? costoDeReferenciaMenores;
  final bool regresa;
  final bool seReusa;
  final bool vaEnResguardo;
  final int? descuentos;
  final String notas;

  Map<String, Object?> get enJson => {
    'name': nombre.trim(),
    'categoryId': categoriaId,
    'unit': unidad.trim(),
    'sizes': tallas,
    'referenceCostMinor': costoDeReferenciaMenores,
    'returnable': regresa,
    'reusable': regresa && seReusa,
    'onReceipt': vaEnResguardo,
    'chargeInstallments': descuentos,
    'notes': notas.trim().isEmpty ? null : notas.trim(),
  };
}

/// Un mínimo de una bodega: sin talla, todas juntas. Cero quita el aviso.
typedef MinimoPorGuardar = ({String bodegaId, String talla, int minimo});

Map<String, Object?> minimoEnJson(MinimoPorGuardar m) => {
  'branchId': m.bodegaId,
  'size': m.talla.isEmpty ? null : m.talla,
  'minQty': m.minimo,
};

/// Una cantidad por talla. En un ajuste, con signo.
typedef CantidadPorTalla = ({String talla, int cantidad});

List<Map<String, Object?>> cantidadesEnJson(List<CantidadPorTalla> c) => [
  for (final x in c)
    if (x.cantidad != 0) {'size': x.talla.isEmpty ? null : x.talla, 'quantity': x.cantidad},
];

// ===========================================================================
// Las compras (p10-4 y p10-5)
// ===========================================================================

/// A dónde va una partida.
enum DestinoDePartida {
  inventario('inventario', 'Inventario'),
  activo('activo', 'Activo'),
  gasto('gasto', 'Gasto directo');

  const DestinoDePartida(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static DestinoDePartida deCodigo(String? c) =>
      values.where((e) => e.codigo == c).firstOrNull ?? DestinoDePartida.gasto;
}

class PartidaDeCompra {
  const PartidaDeCompra({
    required this.id,
    required this.numero,
    required this.destino,
    required this.articuloId,
    required this.articulo,
    required this.unidad,
    required this.bodegaId,
    required this.bodega,
    required this.talla,
    required this.tipoId,
    required this.tipo,
    required this.concepto,
    required this.categoriaId,
    required this.categoria,
    required this.cantidad,
    required this.precioMenores,
    required this.activos,
  });

  factory PartidaDeCompra.deJson(Map<String, dynamic> j) => PartidaDeCompra(
    id: j['id'] as String,
    numero: j['lineNo'] as int,
    destino: DestinoDePartida.deCodigo(j['destination'] as String?),
    articuloId: j['itemId'] as String?,
    articulo: j['itemName'] as String?,
    unidad: j['unit'] as String?,
    bodegaId: j['branchId'] as String?,
    bodega: j['branchName'] as String?,
    talla: j['size'] as String? ?? '',
    tipoId: j['assetTypeId'] as String?,
    tipo: j['assetTypeName'] as String?,
    concepto: j['concept'] as String?,
    categoriaId: j['categoryId'] as String?,
    categoria: j['categoryName'] as String?,
    cantidad: j['quantity'] as int,
    precioMenores: j['unitPriceMinor'] as int,
    activos: _lista(
      j['assets'],
      (a) => (id: a['id'] as String, folio: a['code'] as String, nombre: a['name'] as String),
    ),
  );

  final String id;
  final int numero;
  final DestinoDePartida destino;
  final String? articuloId;
  final String? articulo;
  final String? unidad;
  final String? bodegaId;
  final String? bodega;
  final String talla;
  final String? tipoId;
  final String? tipo;
  final String? concepto;
  final String? categoriaId;
  final String? categoria;
  final int cantidad;
  final int precioMenores;

  /// Los ACT-… que se dieron de alta con esta partida.
  final List<({String id, String folio, String nombre})> activos;

  int get importeMenores => cantidad * precioMenores;

  /// «Papel higiénico jumbo», «Escalera de aluminio», «Flete».
  String get que => articulo ?? concepto ?? '—';

  /// «Bodega Matriz · talla 27», «categoría Fletes y envíos».
  String get donde => switch (destino) {
    DestinoDePartida.inventario => [bodega ?? '', if (talla.isNotEmpty) 'talla $talla'].join(' · '),
    DestinoDePartida.activo => [tipo ?? '', if (bodega case final b?) b].join(' · '),
    DestinoDePartida.gasto => categoria == null ? 'sin categoría' : 'categoría $categoria',
  };
}

class ArchivoDeCompra {
  const ArchivoDeCompra({
    required this.id,
    required this.clase,
    required this.vigente,
    required this.nombre,
    required this.tipoDeContenido,
    required this.quien,
    required this.cuando,
  });

  factory ArchivoDeCompra.deJson(Map<String, dynamic> j) => ArchivoDeCompra(
    id: j['id'] as String,
    clase: j['kind'] as String,
    vigente: j['isCurrent'] as bool? ?? false,
    nombre: j['fileName'] as String,
    tipoDeContenido: j['contentType'] as String?,
    quien: j['linkedBy'] as String? ?? '',
    cuando: _cuando(j['linkedAt']),
  );

  final String id;

  /// `pdf` o `xml`.
  final String clase;
  final bool vigente;
  final String nombre;
  final String? tipoDeContenido;
  final String quien;
  final DateTime? cuando;
}

typedef CancelacionDeCompra = ({DateTime? cuando, String? quien, String motivo});

class DetalleDeCompra {
  const DetalleDeCompra({
    required this.id,
    required this.version,
    required this.folio,
    required this.proveedor,
    required this.folioDeFactura,
    required this.dia,
    required this.moneda,
    required this.notas,
    required this.partidas,
    required this.totalMenores,
    required this.egreso,
    required this.pagadoCon,
    required this.archivos,
    required this.cancelacion,
    required this.quien,
    required this.alta,
  });

  factory DetalleDeCompra.deJson(Map<String, dynamic> j) => DetalleDeCompra(
    id: j['id'] as String,
    version: j['version'] as int,
    folio: j['code'] as String,
    proveedor: j['supplier'] as String,
    folioDeFactura: j['invoiceFolio'] as String?,
    dia: _dia(j['occurredOn']),
    moneda: j['currency'] as String? ?? 'MXN',
    notas: j['notes'] as String?,
    partidas: _lista(j['lines'], PartidaDeCompra.deJson),
    totalMenores: j['totalMinor'] as int,
    egreso: switch (j['outflow']) {
      final Map<String, dynamic> m => Movimiento.deJson(m),
      _ => null,
    },
    pagadoCon: j['paidWith'] as String?,
    archivos: _lista(j['files'], ArchivoDeCompra.deJson),
    cancelacion: switch (j['cancellation']) {
      final Map<String, dynamic> c => (
        cuando: _cuando(c['cancelledAt']),
        quien: c['cancelledBy'] as String?,
        motivo: c['reason'] as String? ?? '',
      ),
      _ => null,
    },
    quien: j['createdBy'] as String? ?? '',
    alta: _cuando(j['createdAt']),
  );

  final String id;
  final int version;
  final String folio;
  final String proveedor;
  final String? folioDeFactura;
  final DiaDeNegocio dia;
  final String moneda;
  final String? notas;
  final List<PartidaDeCompra> partidas;
  final int totalMenores;

  /// El EGR-… de Finanzas. Nulo sólo si no se pudo leer.
  final Movimiento? egreso;

  /// «Operaciones · BBVA» o «Santander •••• 1180».
  final String? pagadoCon;
  final List<ArchivoDeCompra> archivos;
  final CancelacionDeCompra? cancelacion;
  final String quien;
  final DateTime? alta;

  bool get cancelada => cancelacion != null;

  bool get conTarjeta => egreso?.conTarjeta ?? false;

  ArchivoDeCompra? vigenteDe(String clase) => archivos.where((a) => a.clase == clase && a.vigente).firstOrNull;

  int totalDe(DestinoDePartida d) =>
      partidas.where((p) => p.destino == d).fold(0, (s, p) => s + p.importeMenores);

  /// Las partidas que ya dieron de alta un activo: al corregir, no se tocan.
  bool get tieneActivos => partidas.any((p) => p.destino == DestinoDePartida.activo);
}

class CompraEnLista {
  const CompraEnLista({
    required this.id,
    required this.folio,
    required this.dia,
    required this.proveedor,
    required this.folioDeFactura,
    required this.resumen,
    required this.activos,
    required this.pagadoCon,
    required this.conTarjeta,
    required this.egreso,
    required this.totalMenores,
    required this.moneda,
    required this.conPdf,
    required this.conXml,
    required this.cancelada,
  });

  factory CompraEnLista.deJson(Map<String, dynamic> j) => CompraEnLista(
    id: j['id'] as String,
    folio: j['code'] as String,
    dia: _dia(j['occurredOn']),
    proveedor: j['supplier'] as String,
    folioDeFactura: j['invoiceFolio'] as String?,
    resumen: j['summary'] as String? ?? '',
    activos: _textos(j['assetCodes']),
    pagadoCon: j['paidWith'] as String?,
    conTarjeta: j['paidWithCard'] as bool? ?? false,
    egreso: j['outflowCode'] as String?,
    totalMenores: j['totalMinor'] as int,
    moneda: j['currency'] as String? ?? 'MXN',
    conPdf: j['hasPdf'] as bool? ?? false,
    conXml: j['hasXml'] as bool? ?? false,
    cancelada: j['cancelled'] as bool? ?? false,
  );

  final String id;
  final String folio;
  final DiaDeNegocio dia;
  final String proveedor;
  final String? folioDeFactura;

  /// Lo que se compró, en una línea.
  final String resumen;
  final List<String> activos;
  final String? pagadoCon;
  final bool conTarjeta;
  final String? egreso;
  final int totalMenores;
  final String moneda;
  final bool conPdf;
  final bool conXml;
  final bool cancelada;

  /// «PDF y XML», «PDF», «XML» o nulo si falta.
  String? get factura => switch ((conPdf, conXml)) {
    (true, true) => 'PDF y XML',
    (true, false) => 'PDF',
    (false, true) => 'XML',
    _ => null,
  };
}

class ResumenDeCompras {
  const ResumenDeCompras({
    required this.mes,
    required this.totalMenores,
    required this.cuantas,
    required this.proveedores,
    required this.inventarioMenores,
    required this.otroMenores,
    required this.activos,
    required this.gastos,
    required this.sinFactura,
  });

  factory ResumenDeCompras.deJson(Map<String, dynamic> j) => ResumenDeCompras(
    mes: _dia(j['month']),
    totalMenores: j['totalMinor'] as int,
    cuantas: j['count'] as int,
    proveedores: j['suppliers'] as int,
    inventarioMenores: j['inventoryMinor'] as int,
    otroMenores: j['otherMinor'] as int,
    activos: j['assets'] as int,
    gastos: j['expenses'] as int,
    sinFactura: j['withoutInvoice'] as int,
  );

  final DiaDeNegocio mes;
  final int totalMenores;
  final int cuantas;
  final int proveedores;
  final int inventarioMenores;
  final int otroMenores;
  final int activos;
  final int gastos;
  final int sinFactura;
}

class ListaDeCompras {
  const ListaDeCompras({required this.resumen, required this.compras, required this.vigentes, required this.canceladas});

  factory ListaDeCompras.deJson(Map<String, dynamic> j) => ListaDeCompras(
    resumen: ResumenDeCompras.deJson(j['summary'] as Map<String, dynamic>),
    compras: _lista(j['items'], CompraEnLista.deJson),
    vigentes: j['activeCount'] as int,
    canceladas: j['cancelledCount'] as int,
  );

  final ResumenDeCompras resumen;
  final List<CompraEnLista> compras;
  final int vigentes;
  final int canceladas;
}

class ArticuloParaComprar {
  const ArticuloParaComprar({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.unidad,
    required this.tallas,
    required this.costoDeReferenciaMenores,
    required this.costoPromedioMenores,
  });

  factory ArticuloParaComprar.deJson(Map<String, dynamic> j) => ArticuloParaComprar(
    id: j['id'] as String,
    nombre: j['name'] as String,
    categoria: j['categoryName'] as String,
    unidad: j['unit'] as String,
    tallas: _textos(j['sizes']),
    costoDeReferenciaMenores: j['referenceCostMinor'] as int?,
    costoPromedioMenores: j['averageCostMinor'] as int?,
  );

  final String id;
  final String nombre;
  final String categoria;
  final String unidad;
  final List<String> tallas;
  final int? costoDeReferenciaMenores;
  final int? costoPromedioMenores;

  /// El precio que se sugiere: el de referencia o, si no hay, el promedio.
  int? get precioSugerido => costoDeReferenciaMenores ?? costoPromedioMenores;
}

typedef TipoParaComprar = ({String id, String nombre, String familia});
typedef CategoriaDeGasto = ({String id, String nombre, String uso});

/// Todo lo que hace falta para registrar una compra.
class OpcionesDeCompra {
  const OpcionesDeCompra({
    required this.articulos,
    required this.bodegas,
    required this.tipos,
    required this.categorias,
    required this.cuentas,
    required this.tarjetas,
    required this.proveedores,
  });

  factory OpcionesDeCompra.deJson(Map<String, dynamic> j) => OpcionesDeCompra(
    articulos: _lista(j['items'], ArticuloParaComprar.deJson),
    bodegas: _lista(j['branches'], Bodega.deJson),
    tipos: _lista(
      j['assetTypes'],
      (t) => (id: t['id'] as String, nombre: t['name'] as String, familia: t['family'] as String? ?? ''),
    ),
    categorias: _lista(
      j['categories'],
      (c) => (id: c['id'] as String, nombre: c['name'] as String, uso: c['appliesTo'] as String? ?? ''),
    ),
    cuentas: [
      for (final c in _lista(j['accounts'], CuentaFinanciera.deJson))
        if (c.activa && !c.faltaElSaldoInicial) c,
    ],
    tarjetas: _lista(j['cards'], TarjetaParaPagar.deJson),
    proveedores: _textos(j['suppliers']),
  );

  final List<ArticuloParaComprar> articulos;
  final List<Bodega> bodegas;
  final List<TipoParaComprar> tipos;

  /// Las de Finanzas que sirven para un egreso.
  final List<CategoriaDeGasto> categorias;
  final List<CuentaFinanciera> cuentas;
  final List<TarjetaParaPagar> tarjetas;

  /// Los que ya se han usado, para sugerir.
  final List<String> proveedores;

  List<CategoriaDeGasto> get deEgreso => [
    for (final c in categorias)
      if (c.uso != 'ingreso') c,
  ];
}

/// Una partida como se manda. Al corregir, la que ya estaba va con su id.
class PartidaPorGuardar {
  const PartidaPorGuardar({
    required this.destino,
    required this.cantidad,
    required this.precioMenores,
    this.id,
    this.articuloId,
    this.bodegaId,
    this.talla = '',
    this.tipoId,
    this.concepto,
    this.categoriaId,
  });

  final String? id;
  final DestinoDePartida destino;
  final String? articuloId;
  final String? bodegaId;
  final String talla;
  final String? tipoId;
  final String? concepto;
  final String? categoriaId;
  final int cantidad;
  final int precioMenores;

  Map<String, Object?> get enJson => {
    'id': id,
    'destination': destino.codigo,
    'itemId': destino == DestinoDePartida.inventario ? articuloId : null,
    'branchId': destino == DestinoDePartida.gasto ? null : bodegaId,
    'size': destino == DestinoDePartida.inventario && talla.isNotEmpty ? talla : null,
    'assetTypeId': destino == DestinoDePartida.activo ? tipoId : null,
    'concept': destino == DestinoDePartida.inventario ? null : concepto?.trim(),
    'categoryId': destino == DestinoDePartida.gasto ? categoriaId : null,
    'quantity': cantidad,
    'unitPriceMinor': precioMenores,
  };
}

class CompraPorGuardar {
  const CompraPorGuardar({
    required this.proveedor,
    required this.folioDeFactura,
    required this.dia,
    required this.cuentaId,
    required this.tarjetaId,
    required this.forma,
    required this.notas,
    required this.partidas,
  });

  final String proveedor;
  final String folioDeFactura;
  final DiaDeNegocio dia;

  /// O cuenta, o tarjeta: **nunca las dos**.
  final String? cuentaId;
  final String? tarjetaId;

  /// Con cuenta: transferencia, efectivo… Con tarjeta va sola.
  final String? forma;
  final String notas;
  final List<PartidaPorGuardar> partidas;

  Map<String, Object?> get enJson => {
    'supplier': proveedor.trim(),
    'invoiceFolio': folioDeFactura.trim().isEmpty ? null : folioDeFactura.trim(),
    'occurredOn': dia.enTexto,
    'accountId': tarjetaId == null ? cuentaId : null,
    'cardId': tarjetaId,
    'form': tarjetaId == null ? forma : null,
    'notes': notas.trim().isEmpty ? null : notas.trim(),
    'lines': [for (final p in partidas) p.enJson],
  };
}

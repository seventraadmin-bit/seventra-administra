/// **ENTREGAS** (10B): lo que se entrega a una persona (con su resguardo y su cobro) o a un
/// servicio, lo que regresa como usado, a lavandería, a reparación o al desecho, y los paquetes.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'inventario.dart';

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

typedef Folio = ({String id, String folio});

Folio? _folio(Object? json) => switch (json) {
  {'id': final String id, 'code': final String folio} => (id: id, folio: folio),
  _ => null,
};

typedef Resguardo = ({String id, String folio, bool firmado});

Resguardo? _resguardo(Object? json) => switch (json) {
  {'id': final String id, 'code': final String folio} => (
    id: id,
    folio: folio,
    firmado: (json as Map)['signed'] as bool? ?? false,
  ),
  _ => null,
};

typedef CancelacionDeEntrega = ({DateTime? cuando, String? quien, String motivo});

CancelacionDeEntrega? _cancelacion(Object? json) => switch (json) {
  final Map<String, dynamic> c => (
    cuando: _cuando(c['cancelledAt']),
    quien: c['cancelledBy'] as String?,
    motivo: c['reason'] as String? ?? '',
  ),
  _ => null,
};

/// A quién: una persona, un servicio o un evento (EVENTUALES 12B: su costo aparece en el evento).
enum AQuien {
  persona('persona', 'Una persona'),
  servicio('servicio', 'Un servicio'),
  evento('evento', 'Un evento');

  const AQuien(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static AQuien deCodigo(String? c) => values.firstWhere((q) => q.codigo == c, orElse: () => persona);
}

/// Cómo regresa una parte.
enum ComoRegresa {
  usado('usado', 'Sirve: queda como usado'),
  lavanderia('lavanderia', 'A lavandería'),
  reparacion('reparacion', 'A reparación'),
  desecho('desecho', 'Se desecha'),
  noRegreso('no_regreso', 'No regresó');

  const ComoRegresa(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static ComoRegresa deCodigo(String? c) => values.where((e) => e.codigo == c).firstOrNull ?? ComoRegresa.usado;

  /// Las que se eligen al recibir.
  static const alRecibir = [usado, lavanderia, reparacion, desecho];

  /// Las que se eligen al darlo de baja.
  static const alDarDeBaja = [usado, lavanderia, desecho];

  bool get saleFuera => this == lavanderia || this == reparacion;
}

// ===========================================================================
// Paquetes
// ===========================================================================

typedef RenglonDePaquete = ({String articuloId, String articulo, String unidad, int cantidad, bool archivado});

class Paquete {
  const Paquete({
    required this.id,
    required this.version,
    required this.nombre,
    required this.renglones,
    required this.resumen,
    required this.archivado,
  });

  factory Paquete.deJson(Map<String, dynamic> j) => Paquete(
    id: j['id'] as String,
    version: j['version'] as int,
    nombre: j['name'] as String,
    renglones: _lista(
      j['lines'],
      (l) => (
        articuloId: l['itemId'] as String,
        articulo: l['itemName'] as String,
        unidad: l['unit'] as String? ?? '',
        cantidad: l['quantity'] as int,
        archivado: l['itemArchived'] as bool? ?? false,
      ),
    ),
    resumen: j['summary'] as String? ?? '',
    archivado: j['archived'] as bool? ?? false,
  );

  final String id;
  final int version;
  final String nombre;
  final List<RenglonDePaquete> renglones;
  final String resumen;
  final bool archivado;
}

// ===========================================================================
// Una entrega
// ===========================================================================

typedef RegresoDeFuera = ({DiaDeNegocio dia, ComoRegresa como, String? bodega, String? motivo, String quien});

class ParteDeRegreso {
  const ParteDeRegreso({
    required this.id,
    required this.dia,
    required this.enLaBaja,
    required this.cantidad,
    required this.como,
    required this.bodega,
    required this.lugar,
    required this.motivo,
    required this.cobroMenores,
    required this.descuento,
    required this.regreso,
  });

  factory ParteDeRegreso.deJson(Map<String, dynamic> j) => ParteDeRegreso(
    id: j['id'] as String,
    dia: _dia(j['receivedOn']),
    enLaBaja: j['kind'] == 'baja',
    cantidad: j['quantity'] as int,
    como: ComoRegresa.deCodigo(j['outcome'] as String?),
    bodega: j['branchName'] as String?,
    lugar: j['place'] as String?,
    motivo: j['reason'] as String?,
    cobroMenores: j['chargeMinor'] as int?,
    descuento: _folio(j['deduction']),
    regreso: switch (j['back']) {
      final Map<String, dynamic> b => (
        dia: _dia(b['on']),
        como: ComoRegresa.deCodigo(b['outcome'] as String?),
        bodega: b['branchName'] as String?,
        motivo: b['reason'] as String?,
        quien: b['by'] as String? ?? '',
      ),
      _ => null,
    },
  );

  final String id;
  final DiaDeNegocio dia;
  final bool enLaBaja;
  final int cantidad;
  final ComoRegresa como;
  final String? bodega;
  final String? lugar;
  final String? motivo;
  final int? cobroMenores;
  final Folio? descuento;
  final RegresoDeFuera? regreso;

  /// «Sirve: queda como usado en Bodega Matriz», «A lavandería (Lavandería Express)»…
  String get enPalabras => switch (como) {
    ComoRegresa.usado => 'Quedó como usado${bodega == null ? '' : ' en $bodega'}',
    ComoRegresa.lavanderia => 'A lavandería${lugar == null ? '' : ' ($lugar)'}',
    ComoRegresa.reparacion => 'A reparación${lugar == null ? '' : ' ($lugar)'}',
    ComoRegresa.desecho => 'Se desechó${motivo == null ? '' : ': $motivo'}',
    ComoRegresa.noRegreso => 'No regresó${descuento == null ? '' : ' · se cobra con ${descuento!.folio}'}',
  };
}

class RenglonDeEntrega {
  const RenglonDeEntrega({
    required this.id,
    required this.articuloId,
    required this.articulo,
    required this.unidad,
    required this.talla,
    required this.estado,
    required this.cantidad,
    required this.costoMenores,
    required this.seRegresa,
    required this.seVuelveAEntregar,
    required this.cobroMenores,
    required this.plazos,
    required this.descuento,
    required this.tiene,
    required this.regresos,
  });

  factory RenglonDeEntrega.deJson(Map<String, dynamic> j) => RenglonDeEntrega(
    id: j['id'] as String,
    articuloId: j['itemId'] as String,
    articulo: j['itemName'] as String,
    unidad: j['unit'] as String? ?? '',
    talla: j['size'] as String? ?? '',
    estado: EstadoDePieza.deCodigo(j['condition'] as String?),
    cantidad: j['quantity'] as int,
    costoMenores: j['unitCostMinor'] as int,
    seRegresa: j['returnable'] as bool? ?? false,
    seVuelveAEntregar: j['reusable'] as bool? ?? false,
    cobroMenores: j['chargeMinor'] as int?,
    plazos: j['chargeInstallments'] as int?,
    descuento: _folio(j['deduction']),
    tiene: j['open'] as int? ?? 0,
    regresos: _lista(j['returns'], ParteDeRegreso.deJson),
  );

  final String id;
  final String articuloId;
  final String articulo;
  final String unidad;
  final String talla;
  final EstadoDePieza estado;
  final int cantidad;
  final int costoMenores;
  final bool seRegresa;
  final bool seVuelveAEntregar;
  final int? cobroMenores;
  final int? plazos;
  final Folio? descuento;

  /// Lo que todavía tiene de este renglón.
  final int tiene;
  final List<ParteDeRegreso> regresos;
}

class DetalleDeEntrega {
  const DetalleDeEntrega({
    required this.id,
    required this.version,
    required this.folio,
    required this.aQuien,
    required this.personaId,
    required this.numero,
    required this.servicioId,
    required this.quien,
    required this.detalleDeQuien,
    required this.bodegaId,
    required this.bodega,
    required this.dia,
    required this.resguardo,
    required this.paquete,
    required this.notas,
    required this.renglones,
    required this.activos,
    required this.valorMenores,
    required this.cobroMenores,
    required this.piezas,
    required this.tienePiezas,
    required this.moneda,
    required this.cancelacion,
    required this.entrego,
    required this.alta,
  });

  factory DetalleDeEntrega.deJson(Map<String, dynamic> j) => DetalleDeEntrega(
    id: j['id'] as String,
    version: j['version'] as int,
    folio: j['code'] as String,
    aQuien: AQuien.deCodigo(j['holderKind'] as String?),
    personaId: j['employeeId'] as String?,
    numero: j['employeeNumber'] as int?,
    servicioId: j['serviceId'] as String?,
    quien: j['holder'] as String,
    detalleDeQuien: j['holderDetail'] as String?,
    bodegaId: j['branchId'] as String,
    bodega: j['branchName'] as String,
    dia: _dia(j['deliveredOn']),
    resguardo: _resguardo(j['receipt']),
    paquete: j['packageName'] as String?,
    notas: j['notes'] as String?,
    renglones: _lista(j['lines'], RenglonDeEntrega.deJson),
    activos: _lista(j['assets'], (a) => (id: a['id'] as String, folio: a['code'] as String, nombre: a['name'] as String)),
    valorMenores: j['valueMinor'] as int,
    cobroMenores: j['chargeMinor'] as int,
    piezas: j['pieces'] as int,
    tienePiezas: j['openPieces'] as int,
    moneda: j['currency'] as String? ?? 'MXN',
    cancelacion: _cancelacion(j['cancellation']),
    entrego: j['createdBy'] as String? ?? '',
    alta: _cuando(j['createdAt']),
  );

  final String id;
  final int version;
  final String folio;
  final AQuien aQuien;
  final String? personaId;
  final int? numero;
  final String? servicioId;
  final String quien;
  final String? detalleDeQuien;
  final String bodegaId;
  final String bodega;
  final DiaDeNegocio dia;
  final Resguardo? resguardo;
  final String? paquete;
  final String? notas;
  final List<RenglonDeEntrega> renglones;
  final List<({String id, String folio, String nombre})> activos;
  final int valorMenores;
  final int cobroMenores;
  final int piezas;
  final int tienePiezas;
  final String moneda;
  final CancelacionDeEntrega? cancelacion;
  final String entrego;
  final DateTime? alta;

  bool get cancelada => cancelacion != null;

  /// Se cancela si nada ha regresado.
  bool get seCancela => !cancelada && renglones.every((r) => r.regresos.isEmpty);
}

// ===========================================================================
// La lista
// ===========================================================================

class EntregaEnLista {
  const EntregaEnLista({
    required this.id,
    required this.folio,
    required this.dia,
    required this.aQuien,
    required this.quien,
    required this.detalleDeQuien,
    required this.bodega,
    required this.resumen,
    required this.piezas,
    required this.tienePiezas,
    required this.valorMenores,
    required this.cobroMenores,
    required this.resguardo,
    required this.firmado,
    required this.activos,
    required this.moneda,
    required this.cancelada,
  });

  factory EntregaEnLista.deJson(Map<String, dynamic> j) => EntregaEnLista(
    id: j['id'] as String,
    folio: j['code'] as String,
    dia: _dia(j['deliveredOn']),
    aQuien: AQuien.deCodigo(j['holderKind'] as String?),
    quien: j['holder'] as String,
    detalleDeQuien: j['holderDetail'] as String?,
    bodega: j['branchName'] as String,
    resumen: j['summary'] as String? ?? '',
    piezas: j['pieces'] as int,
    tienePiezas: j['openPieces'] as int,
    valorMenores: j['valueMinor'] as int,
    cobroMenores: j['chargeMinor'] as int,
    resguardo: j['receiptCode'] as String?,
    firmado: j['receiptSigned'] as bool? ?? false,
    activos: j['assetCount'] as int? ?? 0,
    moneda: j['currency'] as String? ?? 'MXN',
    cancelada: j['cancelled'] as bool? ?? false,
  );

  final String id;
  final String folio;
  final DiaDeNegocio dia;
  final AQuien aQuien;
  final String quien;
  final String? detalleDeQuien;
  final String bodega;
  final String resumen;
  final int piezas;
  final int tienePiezas;
  final int valorMenores;
  final int cobroMenores;
  final String? resguardo;
  final bool firmado;
  final int activos;
  final String moneda;
  final bool cancelada;
}

/// Lo que salió a lavar o a reparar y no ha regresado.
class Fuera {
  const Fuera({
    required this.parteId,
    required this.como,
    required this.articulo,
    required this.unidad,
    required this.talla,
    required this.cantidad,
    required this.lugar,
    required this.desde,
    required this.entregaId,
    required this.entrega,
    required this.persona,
    required this.bodegaId,
  });

  factory Fuera.deJson(Map<String, dynamic> j) => Fuera(
    parteId: j['partId'] as String,
    como: ComoRegresa.deCodigo(j['outcome'] as String?),
    articulo: j['itemName'] as String,
    unidad: j['unit'] as String? ?? '',
    talla: j['size'] as String? ?? '',
    cantidad: j['quantity'] as int,
    lugar: j['place'] as String?,
    desde: _dia(j['since']),
    entregaId: j['deliveryId'] as String,
    entrega: j['deliveryCode'] as String,
    persona: j['employeeName'] as String,
    bodegaId: j['branchId'] as String?,
  );

  final String parteId;
  final ComoRegresa como;
  final String articulo;
  final String unidad;
  final String talla;
  final int cantidad;
  final String? lugar;
  final DiaDeNegocio desde;
  final String entregaId;
  final String entrega;
  final String persona;

  /// La bodega de donde salió la entrega: la sugerida para que regrese.
  final String? bodegaId;

  String get que => '${cantidadCon(cantidad, unidad)} de $articulo${talla.isEmpty ? '' : ' · talla $talla'}';
}

class ResumenDeEntregas {
  const ResumenDeEntregas({
    required this.cuantas,
    required this.piezas,
    required this.valorMenores,
    required this.cobroMenores,
    required this.personas,
    required this.servicios,
    required this.sinFirmar,
    required this.fuera,
  });

  factory ResumenDeEntregas.deJson(Map<String, dynamic> j) => ResumenDeEntregas(
    cuantas: j['count'] as int,
    piezas: j['pieces'] as int,
    valorMenores: j['valueMinor'] as int,
    cobroMenores: j['chargeMinor'] as int,
    personas: j['people'] as int,
    servicios: j['services'] as int,
    sinFirmar: j['unsigned'] as int,
    fuera: j['outCount'] as int,
  );

  final int cuantas;
  final int piezas;
  final int valorMenores;
  final int cobroMenores;
  final int personas;
  final int servicios;
  final int sinFirmar;
  final int fuera;
}

class ListaDeEntregas {
  const ListaDeEntregas({
    required this.resumen,
    required this.entregas,
    required this.vigentes,
    required this.canceladas,
    required this.fuera,
  });

  factory ListaDeEntregas.deJson(Map<String, dynamic> j) => ListaDeEntregas(
    resumen: ResumenDeEntregas.deJson(j['summary'] as Map<String, dynamic>),
    entregas: _lista(j['items'], EntregaEnLista.deJson),
    vigentes: j['activeCount'] as int,
    canceladas: j['cancelledCount'] as int,
    fuera: _lista(j['out'], Fuera.deJson),
  );

  final ResumenDeEntregas resumen;
  final List<EntregaEnLista> entregas;
  final int vigentes;
  final int canceladas;
  final List<Fuera> fuera;
}

// ===========================================================================
// Lo que hace falta para entregar
// ===========================================================================

typedef HayParaEntregar = ({String bodegaId, String talla, int nuevas, int usadas});
typedef MinimoParaEntregar = ({String bodegaId, String talla, int minimo});

class ArticuloParaEntregar {
  const ArticuloParaEntregar({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.unidad,
    required this.tallas,
    required this.seRegresa,
    required this.seVuelveAEntregar,
    required this.vaEnElResguardo,
    required this.plazos,
    required this.costoMenores,
    required this.usadoMenores,
    required this.hay,
    required this.minimos,
  });

  factory ArticuloParaEntregar.deJson(Map<String, dynamic> j) => ArticuloParaEntregar(
    id: j['id'] as String,
    nombre: j['name'] as String,
    categoria: j['categoryName'] as String? ?? '',
    unidad: j['unit'] as String? ?? '',
    tallas: _textos(j['sizes']),
    seRegresa: j['returnable'] as bool? ?? false,
    seVuelveAEntregar: j['reusable'] as bool? ?? false,
    vaEnElResguardo: j['onReceipt'] as bool? ?? false,
    plazos: j['chargeInstallments'] as int?,
    costoMenores: j['averageCostMinor'] as int?,
    usadoMenores: j['usedValueMinor'] as int? ?? 0,
    hay: _lista(
      j['stock'],
      (h) => (bodegaId: h['branchId'] as String, talla: h['size'] as String? ?? '', nuevas: h['new'] as int, usadas: h['used'] as int),
    ),
    minimos: _lista(
      j['minimums'],
      (m) => (bodegaId: m['branchId'] as String, talla: m['size'] as String? ?? '', minimo: m['minQty'] as int),
    ),
  );

  final String id;
  final String nombre;
  final String categoria;
  final String unidad;
  final List<String> tallas;
  final bool seRegresa;
  final bool seVuelveAEntregar;
  final bool vaEnElResguardo;
  final int? plazos;
  final int? costoMenores;
  final int usadoMenores;
  final List<HayParaEntregar> hay;
  final List<MinimoParaEntregar> minimos;

  int cuantasHay(String bodegaId, String talla, EstadoDePieza estado) {
    final h = hay.where((x) => x.bodegaId == bodegaId && x.talla == talla).firstOrNull;
    if (h == null) return 0;

    return estado == EstadoDePieza.usado ? h.usadas : h.nuevas;
  }

  int valorDe(EstadoDePieza estado) => estado == EstadoDePieza.usado ? usadoMenores : (costoMenores ?? 0);

  /// El mínimo de esa talla, o el de todas las tallas juntas.
  ({int minimo, bool deLaTalla})? minimoEn(String bodegaId, String talla) {
    final deLaTalla = minimos.where((m) => m.bodegaId == bodegaId && m.talla == talla && talla.isNotEmpty).firstOrNull;
    if (deLaTalla != null) return (minimo: deLaTalla.minimo, deLaTalla: true);

    final general = minimos.where((m) => m.bodegaId == bodegaId && m.talla.isEmpty).firstOrNull;

    return general == null ? null : (minimo: general.minimo, deLaTalla: false);
  }

  int totalEn(String bodegaId) => hay.where((h) => h.bodegaId == bodegaId).fold(0, (s, h) => s + h.nuevas + h.usadas);
}

typedef PersonaParaEntregar = ({String id, int numero, String nombre, String? puesto});
typedef ServicioParaEntregar = ({String id, String codigo, String nombre, String? cliente});
typedef ActivoParaEntregar = ({String id, String folio, String nombre, String tipo, bool pideCondicion, String? donde});

class OpcionesDeEntrega {
  const OpcionesDeEntrega({
    required this.articulos,
    required this.bodegas,
    required this.paquetes,
    required this.personas,
    required this.servicios,
    required this.activos,
    required this.usadoPct,
    this.eventos = const [],
  });

  factory OpcionesDeEntrega.deJson(Map<String, dynamic> j) => OpcionesDeEntrega(
    articulos: _lista(j['items'], ArticuloParaEntregar.deJson),
    bodegas: _lista(j['branches'], Bodega.deJson),
    paquetes: _lista(j['packages'], Paquete.deJson),
    personas: _lista(
      j['people'],
      (p) => (id: p['id'] as String, numero: p['number'] as int, nombre: p['fullName'] as String, puesto: p['position'] as String?),
    ),
    servicios: _lista(
      j['services'],
      (s) => (id: s['id'] as String, codigo: s['code'] as String, nombre: s['name'] as String, cliente: s['detail'] as String?),
    ),
    activos: _lista(
      j['assets'],
      (a) => (
        id: a['id'] as String,
        folio: a['code'] as String,
        nombre: a['name'] as String,
        tipo: a['typeName'] as String? ?? '',
        pideCondicion: a['requiresCondition'] as bool? ?? false,
        donde: a['where'] as String?,
      ),
    ),
    usadoPct: j['usedValuePct'] as int? ?? 50,
    eventos: _lista(
      j['events'],
      (s) => (id: s['id'] as String, codigo: s['code'] as String, nombre: s['name'] as String, cliente: s['detail'] as String?),
    ),
  );

  final List<ArticuloParaEntregar> articulos;
  final List<Bodega> bodegas;
  final List<Paquete> paquetes;
  final List<PersonaParaEntregar> personas;
  final List<ServicioParaEntregar> servicios;
  final List<ActivoParaEntregar> activos;
  final int usadoPct;

  /// Los eventos vigentes: «EVT-000003 · Boda Garza Treviño», con su lugar y su día.
  final List<ServicioParaEntregar> eventos;
}

// ===========================================================================
// Lo que tiene una persona
// ===========================================================================

class LoQueTieneDeUnArticulo {
  const LoQueTieneDeUnArticulo({
    required this.renglonId,
    required this.entregaId,
    required this.entrega,
    required this.dia,
    required this.resguardo,
    required this.articuloId,
    required this.articulo,
    required this.unidad,
    required this.talla,
    required this.estado,
    required this.cantidad,
    required this.tiene,
    required this.costoMenores,
    required this.seVuelveAEntregar,
  });

  factory LoQueTieneDeUnArticulo.deJson(Map<String, dynamic> j) => LoQueTieneDeUnArticulo(
    renglonId: j['deliveryLineId'] as String,
    entregaId: j['deliveryId'] as String,
    entrega: j['deliveryCode'] as String,
    dia: _dia(j['deliveredOn']),
    resguardo: j['receiptCode'] as String?,
    articuloId: j['itemId'] as String,
    articulo: j['itemName'] as String,
    unidad: j['unit'] as String? ?? '',
    talla: j['size'] as String? ?? '',
    estado: EstadoDePieza.deCodigo(j['condition'] as String?),
    cantidad: j['quantity'] as int,
    tiene: j['open'] as int,
    costoMenores: j['unitCostMinor'] as int,
    seVuelveAEntregar: j['reusable'] as bool? ?? false,
  );

  final String renglonId;
  final String entregaId;
  final String entrega;
  final DiaDeNegocio dia;
  final String? resguardo;
  final String articuloId;
  final String articulo;
  final String unidad;
  final String talla;
  final EstadoDePieza estado;
  final int cantidad;
  final int tiene;
  final int costoMenores;
  final bool seVuelveAEntregar;

  String get nombre => '$articulo${talla.isEmpty ? '' : ' · $talla'}';
}

class LoQueTiene {
  const LoQueTiene({
    required this.personaId,
    required this.numero,
    required this.nombre,
    required this.puesto,
    required this.activa,
    required this.articulos,
    required this.piezas,
    required this.valorMenores,
    required this.resguardos,
    required this.bodegas,
  });

  factory LoQueTiene.deJson(Map<String, dynamic> j) => LoQueTiene(
    personaId: j['employeeId'] as String,
    numero: j['number'] as int,
    nombre: j['fullName'] as String,
    puesto: j['position'] as String?,
    activa: j['active'] as bool? ?? true,
    articulos: _lista(j['items'], LoQueTieneDeUnArticulo.deJson),
    piezas: j['pieces'] as int,
    valorMenores: j['valueMinor'] as int,
    resguardos: _textos(j['receipts']),
    bodegas: _lista(j['branches'], Bodega.deJson),
  );

  final String personaId;
  final int numero;
  final String nombre;
  final String? puesto;
  final bool activa;
  final List<LoQueTieneDeUnArticulo> articulos;
  final int piezas;
  final int valorMenores;
  final List<String> resguardos;
  final List<Bodega> bodegas;
}

// ===========================================================================
// Lo que se manda
// ===========================================================================

typedef RenglonPorEntregar = ({String articuloId, String talla, EstadoDePieza estado, int cantidad});
typedef ActivoPorEntregar = ({String activoId, String? condicion});

class EntregaPorGuardar {
  const EntregaPorGuardar({
    required this.aQuien,
    required this.personaId,
    required this.servicioId,
    required this.bodegaId,
    required this.dia,
    required this.paqueteId,
    required this.resguardo,
    required this.notas,
    required this.renglones,
    required this.activos,
    this.eventoId,
  });

  final AQuien aQuien;

  /// Con [AQuien.evento]: a cuál.
  final String? eventoId;
  final String? personaId;
  final String? servicioId;
  final String? bodegaId;
  final DiaDeNegocio dia;
  final String? paqueteId;
  final bool? resguardo;
  final String notas;
  final List<RenglonPorEntregar> renglones;
  final List<ActivoPorEntregar> activos;

  Map<String, dynamic> get json => {
    'holderKind': aQuien.codigo,
    if (aQuien == AQuien.persona) 'employeeId': personaId,
    if (aQuien == AQuien.servicio) 'serviceId': servicioId,
    if (aQuien == AQuien.evento) 'serviceEventId': eventoId,
    'branchId': bodegaId,
    'on': dia.enTexto,
    if (paqueteId != null) 'packageId': paqueteId,
    if (aQuien == AQuien.persona && resguardo != null) 'receipt': resguardo,
    if (notas.trim().isNotEmpty) 'notes': notas.trim(),
    'lines': [
      for (final r in renglones) {'itemId': r.articuloId, 'size': r.talla, 'condition': r.estado.codigo, 'quantity': r.cantidad},
    ],
    if (aQuien == AQuien.persona && activos.isNotEmpty)
      'assets': [
        for (final a in activos) {'assetId': a.activoId, if (a.condicion != null) 'condition': a.condicion},
      ],
  };
}

typedef PartePorRecibir = ({String renglonId, int cantidad, ComoRegresa como, String? bodegaId, String? lugar, String? motivo});

/// Lo que se decide de cada cosa al darlo de baja.
typedef ArticuloEnLaBaja = ({String renglonId, int regreso, ComoRegresa como});

class UniformeEnLaBaja {
  const UniformeEnLaBaja({required this.bodegaId, required this.cobrar, required this.articulos});

  final String? bodegaId;
  final bool cobrar;
  final List<ArticuloEnLaBaja> articulos;

  Map<String, dynamic> get json => {
    if (bodegaId != null) 'branchId': bodegaId,
    'charge': cobrar,
    'items': [
      for (final a in articulos)
        {'deliveryLineId': a.renglonId, 'returned': a.regreso, if (a.regreso > 0) 'outcome': a.como.codigo},
    ],
  };
}

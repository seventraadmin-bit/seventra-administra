/// **POR ATENDER** de inventario (10C, p10-9): lo que falta comprar, lo que se puede traer de
/// otra bodega, lo que está en lavandería o reparación, los resguardos sin firmar y lo que no ha
/// regresado alguien que ya se fue. Se deriva al leer, como la campana: no hay leído ni no leído.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'entregas.dart';

enum ClaseDePendienteDeInventario {
  minimo('minimo', 'Bajo el mínimo', 'Comprar'),
  traer('traer', 'Se puede traer de otra bodega', 'Comprar'),
  lavanderia('lavanderia', 'En lavandería', 'Lavandería y reparación'),
  reparacion('reparacion', 'En reparación', 'Lavandería y reparación'),
  resguardo('resguardo', 'Resguardo sin firmar', 'Resguardos'),
  sinRegresar('sin_regresar', 'Sin regresar', 'Sin regresar');

  const ClaseDePendienteDeInventario(this.codigo, this.nombre, this.grupo);

  final String codigo;

  /// Lo que se lee en el renglón.
  final String nombre;

  /// La pastilla donde cae: «traer» va con «comprar», y lavandería con reparación.
  final String grupo;

  static ClaseDePendienteDeInventario deCodigo(String? c) =>
      values.firstWhere((x) => x.codigo == c, orElse: () => minimo);
}

class PendienteDeInventario {
  const PendienteDeInventario({
    required this.clase,
    required this.articuloId,
    required this.articulo,
    required this.unidad,
    required this.talla,
    required this.bodegaId,
    required this.bodega,
    required this.cantidad,
    required this.minimo,
    required this.falta,
    required this.deBodegaId,
    required this.deBodega,
    required this.enLaOtra,
    required this.ultimoCostoMenores,
    required this.ultimoProveedor,
    required this.desde,
    required this.dias,
    required this.parteId,
    required this.lugar,
    required this.motivo,
    required this.entregaId,
    required this.entrega,
    required this.resguardo,
    required this.paquete,
    required this.personaId,
    required this.persona,
    required this.resumen,
    this.categoria,
  });

  factory PendienteDeInventario.deJson(Map<String, dynamic> j) => PendienteDeInventario(
    clase: ClaseDePendienteDeInventario.deCodigo(j['kind'] as String?),
    articuloId: j['itemId'] as String?,
    articulo: j['itemName'] as String?,
    unidad: j['unit'] as String? ?? '',
    talla: j['size'] as String? ?? '',
    bodegaId: j['branchId'] as String?,
    bodega: j['branchName'] as String?,
    cantidad: j['quantity'] as int? ?? 0,
    minimo: j['minimum'] as int?,
    falta: j['missing'] as int?,
    deBodegaId: j['fromBranchId'] as String?,
    deBodega: j['fromBranchName'] as String?,
    enLaOtra: j['fromQuantity'] as int?,
    ultimoCostoMenores: j['lastCostMinor'] as int?,
    ultimoProveedor: j['lastSupplier'] as String?,
    desde: switch (j['since']) {
      final String s => DiaDeNegocio.deTexto(s),
      _ => null,
    },
    dias: j['days'] as int?,
    parteId: j['partId'] as String?,
    lugar: j['place'] as String?,
    motivo: j['reason'] as String?,
    entregaId: j['deliveryId'] as String?,
    entrega: j['deliveryCode'] as String?,
    resguardo: j['receiptCode'] as String?,
    paquete: j['packageName'] as String?,
    personaId: j['employeeId'] as String?,
    persona: j['employeeName'] as String?,
    resumen: j['summary'] as String?,
    categoria: j['category'] as String?,
  );

  final ClaseDePendienteDeInventario clase;
  final String? articuloId;
  final String? articulo;
  final String unidad;
  final String talla;
  final String? bodegaId;
  final String? bodega;

  /// Lo que hay (mínimo y traer), las piezas fuera o sin regresar, o lo que se llevó (resguardo).
  final int cantidad;
  final int? minimo;
  final int? falta;
  final String? deBodegaId;
  final String? deBodega;
  final int? enLaOtra;
  final int? ultimoCostoMenores;
  final String? ultimoProveedor;
  final DiaDeNegocio? desde;
  final int? dias;
  final String? parteId;
  final String? lugar;
  final String? motivo;
  final String? entregaId;
  final String? entrega;
  final String? resguardo;
  final String? paquete;
  final String? personaId;
  final String? persona;
  final String? resumen;

  /// Para el icono; nula cuando son varias cosas.
  final String? categoria;

  /// «Botas dieléctricas talla 27».
  String get articuloConTalla => '${articulo ?? ''}${talla.isEmpty ? '' : ' talla $talla'}';

  /// Lo de lavandería o reparación, como lo pide el cuadro de «Regresó».
  Fuera? get comoFuera => switch ((parteId, entregaId, entrega, desde)) {
    (final p?, final e?, final folio?, final d?) => Fuera(
      parteId: p,
      como: clase == ClaseDePendienteDeInventario.reparacion ? ComoRegresa.reparacion : ComoRegresa.lavanderia,
      articulo: articulo ?? '',
      unidad: unidad,
      talla: talla,
      cantidad: cantidad,
      lugar: lugar,
      desde: d,
      entregaId: e,
      entrega: folio,
      persona: persona ?? '',
      bodegaId: bodegaId,
    ),
    _ => null,
  };
}

class PorAtenderInventario {
  const PorAtenderInventario({
    required this.bajoElMinimo,
    required this.articulosBajo,
    required this.tallasBajo,
    required this.seTraen,
    required this.piezasFuera,
    required this.diasDeLaMasVieja,
    required this.resguardosSinFirmar,
    required this.resguardosDeHoy,
    required this.piezasSinRegresar,
    required this.personasSinRegresar,
    required this.renglones,
    required this.moneda,
  });

  factory PorAtenderInventario.deJson(Map<String, dynamic> j) => PorAtenderInventario(
    bajoElMinimo: j['belowMinimum'] as int? ?? 0,
    articulosBajo: j['itemsBelow'] as int? ?? 0,
    tallasBajo: j['sizesBelow'] as int? ?? 0,
    seTraen: j['canBring'] as int? ?? 0,
    piezasFuera: j['outPieces'] as int? ?? 0,
    diasDeLaMasVieja: j['oldestOutDays'] as int?,
    resguardosSinFirmar: j['unsignedReceipts'] as int? ?? 0,
    resguardosDeHoy: j['unsignedToday'] as int? ?? 0,
    piezasSinRegresar: j['notReturnedPieces'] as int? ?? 0,
    personasSinRegresar: j['notReturnedPeople'] as int? ?? 0,
    renglones: [
      if (j['items'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) PendienteDeInventario.deJson(x),
    ],
    moneda: j['currency'] as String? ?? 'MXN',
  );

  /// Lo que hay que comprar: sin lo que se puede traer.
  final int bajoElMinimo;
  final int articulosBajo;
  final int tallasBajo;
  final int seTraen;
  final int piezasFuera;
  final int? diasDeLaMasVieja;
  final int resguardosSinFirmar;
  final int resguardosDeHoy;
  final int piezasSinRegresar;
  final int personasSinRegresar;
  final List<PendienteDeInventario> renglones;
  final String moneda;

  bool get nadaPendiente => renglones.isEmpty;
}

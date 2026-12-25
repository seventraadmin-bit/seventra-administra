import 'package:flutter/foundation.dart';

/// **CU-7A** · lo que dice una lista del SAT de un proveedor, del lado del cliente
/// (`CumpleOfficialListView`): la 69-B, la 69-B Bis o las del artículo 69.
@immutable
class ListaDelSat {
  const ListaDelSat({
    required this.tipo,
    required this.nombre,
    required this.aparece,
    this.situacion,
    this.efecto,
    this.actualizadaAl,
    this.revisada,
  });

  factory ListaDelSat.deJson(Map<String, dynamic> j) => ListaDelSat(
    tipo: j['kind'] is String ? j['kind'] as String : '',
    nombre: j['name'] is String ? j['name'] as String : '',
    aparece: j['appears'] == true,
    situacion: j['situation'] is String ? j['situation'] as String : null,
    efecto: j['effect'] is String ? j['effect'] as String : null,
    actualizadaAl: j['asOf'] is String ? DateTime.tryParse(j['asOf'] as String) : null,
    revisada: j['checkedAt'] is String ? DateTime.tryParse(j['checkedAt'] as String)?.toLocal() : null,
  );

  /// `lista_69b`, `lista_69b_bis` o `lista_69`.
  final String tipo;
  final String nombre;
  final bool aparece;

  /// «Presunto», «Definitivo», «No localizado · Crédito firme»…
  final String? situacion;

  /// `rojo` (definitivo en la 69-B, detiene el pago), `amarillo` (presunto) o `aviso`.
  final String? efecto;

  /// La fecha que trae la lista («actualizada al»); las del artículo 69 no la traen.
  final DateTime? actualizadaAl;

  /// Cuándo la revisó Cumple por última vez. Nula: todavía no se ha bajado.
  final DateTime? revisada;

  bool get sinRevisar => revisada == null;

  /// Qué es la lista, en palabras.
  String get queEs => switch (tipo) {
    'lista_69b' => 'Facturas de operaciones simuladas',
    'lista_69b_bis' => 'Pérdidas fiscales transmitidas',
    _ => 'No localizados, créditos fiscales y sellos sin efecto',
  };
}

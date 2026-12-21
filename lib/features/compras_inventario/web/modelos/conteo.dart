/// **CONTEO** físico de una bodega (10C, p10-10): lo que dice el sistema, lo que se contó, la diferencia y por qué.
/// Al cerrarlo, cada diferencia queda como un ajuste con su motivo. No toca Finanzas.
library;

import '../../../../core/fechas/dia_de_negocio.dart';

enum EstadoDeConteo {
  abierto('abierto'),
  cerrado('cerrado'),
  cancelado('cancelado');

  const EstadoDeConteo(this.codigo);

  final String codigo;

  static EstadoDeConteo deCodigo(String? c) => values.firstWhere((x) => x.codigo == c, orElse: () => abierto);
}

DiaDeNegocio? _dia(Object? s) => s is String ? DiaDeNegocio.deTexto(s) : null;

DateTime? _momento(Object? s) => s is String ? DateTime.tryParse(s)?.toLocal() : null;

class RenglonDeConteo {
  const RenglonDeConteo({
    required this.id,
    required this.articuloId,
    required this.articulo,
    required this.unidad,
    required this.categoria,
    required this.talla,
    required this.usado,
    required this.diceElSistema,
    required this.contado,
    required this.motivo,
    required this.quienConto,
    required this.valorDePiezaMenores,
  });

  factory RenglonDeConteo.deJson(Map<String, dynamic> j) => RenglonDeConteo(
    id: j['id'] as String,
    articuloId: j['itemId'] as String,
    articulo: j['itemName'] as String? ?? '',
    unidad: j['unit'] as String? ?? '',
    categoria: j['category'] as String? ?? '',
    talla: j['size'] as String? ?? '',
    usado: j['condition'] == 'usado',
    diceElSistema: j['expected'] as int? ?? 0,
    contado: j['counted'] as int?,
    motivo: j['reason'] as String?,
    quienConto: j['countedBy'] as String?,
    valorDePiezaMenores: j['unitValueMinor'] as int? ?? 0,
  );

  final String id;
  final String articuloId;
  final String articulo;
  final String unidad;
  final String categoria;
  final String talla;
  final bool usado;

  /// Ahora mismo si no se ha contado; si ya, en el momento en que se contó.
  final int diceElSistema;
  final int? contado;
  final String? motivo;
  final String? quienConto;
  final int valorDePiezaMenores;

  /// Contado menos lo que decía el sistema, con lo que se está escribiendo.
  int? diferenciaCon(int? contado) => contado == null ? null : contado - diceElSistema;
}

class ConteoAnterior {
  const ConteoAnterior({required this.folio, required this.dia, required this.diferencias, required this.valorMenores});

  factory ConteoAnterior.deJson(Map<String, dynamic> j) => ConteoAnterior(
    folio: j['code'] as String? ?? '',
    dia: _dia(j['on']) ?? DiaDeNegocio.hoy(),
    diferencias: j['differences'] as int? ?? 0,
    valorMenores: j['valueMinor'] as int? ?? 0,
  );

  final String folio;
  final DiaDeNegocio dia;
  final int diferencias;
  final int valorMenores;
}

class DetalleDeConteo {
  const DetalleDeConteo({
    required this.id,
    required this.version,
    required this.folio,
    required this.bodegaId,
    required this.bodega,
    required this.estado,
    required this.empezo,
    required this.empezoA,
    required this.cerro,
    required this.cerradoEl,
    required this.cancelo,
    required this.motivoDeCancelacion,
    required this.anterior,
    required this.renglones,
    required this.moneda,
  });

  factory DetalleDeConteo.deJson(Map<String, dynamic> j) => DetalleDeConteo(
    id: j['id'] as String,
    version: j['version'] as int? ?? 1,
    folio: j['code'] as String? ?? '',
    bodegaId: j['branchId'] as String? ?? '',
    bodega: j['branchName'] as String? ?? '',
    estado: EstadoDeConteo.deCodigo(j['status'] as String?),
    empezo: j['startedBy'] as String? ?? '',
    empezoA: _momento(j['startedAt']) ?? DateTime.now(),
    cerro: j['closedBy'] as String?,
    cerradoEl: _dia(j['closedOn']),
    cancelo: j['cancelledBy'] as String?,
    motivoDeCancelacion: j['cancelReason'] as String?,
    anterior: switch (j['previous']) {
      final Map<String, dynamic> m => ConteoAnterior.deJson(m),
      _ => null,
    },
    renglones: [
      if (j['items'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) RenglonDeConteo.deJson(x),
    ],
    moneda: j['currency'] as String? ?? 'MXN',
  );

  final String id;
  final int version;
  final String folio;
  final String bodegaId;
  final String bodega;
  final EstadoDeConteo estado;
  final String empezo;
  final DateTime empezoA;
  final String? cerro;
  final DiaDeNegocio? cerradoEl;
  final String? cancelo;
  final String? motivoDeCancelacion;
  final ConteoAnterior? anterior;
  final List<RenglonDeConteo> renglones;
  final String moneda;

  bool get abierto => estado == EstadoDeConteo.abierto;
}

/// Una bodega que se puede contar, con su conteo abierto si hay.
class BodegaParaContar {
  const BodegaParaContar({required this.id, required this.nombre, required this.conteoAbiertoId, required this.ultimoCerrado});

  factory BodegaParaContar.deJson(Map<String, dynamic> j) => BodegaParaContar(
    id: j['id'] as String,
    nombre: j['name'] as String? ?? '',
    conteoAbiertoId: j['openCountId'] as String?,
    ultimoCerrado: _dia(j['lastClosedOn']),
  );

  final String id;
  final String nombre;
  final String? conteoAbiertoId;
  final DiaDeNegocio? ultimoCerrado;
}

/// Lo que se manda al guardar o cerrar: sólo los renglones que cambiaron.
typedef RenglonContado = ({String id, int? contado, String? motivo});

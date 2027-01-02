/// **COMPLEMENTO DE PAGO (REP)** · lo que la web lee de `…/payment-receipts` (0134), del lado del
/// proveedor (`/clients/{linkId}`) y del cliente (`/suppliers/{linkId}`).
///
/// Sólo se lee: cuándo vence (día 5 del mes siguiente al pago, o el hábil que sigue), qué falta y el
/// saldo los decide el servidor. La web nunca calcula fechas legales.
library;

import 'package:flutter/foundation.dart';

import '../../../../core/fechas/dia_de_negocio.dart';

String? _texto(Object? v) => v is String && v.isNotEmpty ? v : null;

/// Un importe del servidor (pesos con centavos) en centavos, sin coma flotante en la pantalla.
int? _centavos(Object? v) => v is num ? (v * 100).round() : null;

int? _entero(Object? v) => v is num ? v.toInt() : null;

List<T> _lista<T>(Object? v, T Function(Map<String, dynamic>) leer) => [
  if (v case final List l)
    for (final x in l)
      if (x is Map<String, dynamic>) leer(x),
];

/// Cómo va el complemento de un mes.
enum EstadoDelComplemento {
  entregado('Entregado'),
  enRevision('En revisión'),
  pendiente('Pendiente');

  const EstadoDelComplemento(this.nombre);

  final String nombre;

  static EstadoDelComplemento deCodigo(Object? c) => switch (c) {
    'entregado' => entregado,
    'en_revision' => enRevision,
    _ => pendiente,
  };
}

/// Cómo va una factura PPD pagada en el mes.
enum EstadoDeLaFactura {
  aceptado('Recibido'),
  enRevision('En revisión'),
  falta('Falta');

  const EstadoDeLaFactura(this.nombre);

  final String nombre;
}

/// Todos los complementos de una liga, mes por mes.
@immutable
class ComplementosDePago {
  const ComplementosDePago({
    required this.ligaId,
    required this.importesVisibles,
    required this.meses,
    required this.avisos,
    this.clienteNombre,
    this.proveedorNombre,
  });

  factory ComplementosDePago.deJson(Map<String, dynamic> j) => ComplementosDePago(
    ligaId: _texto(j['linkId']) ?? '',
    clienteNombre: _texto(j['clientName']),
    proveedorNombre: _texto(j['supplierName']),
    importesVisibles: j['amountsVisible'] == true,
    meses: _lista(j['months'], MesDelComplemento.deJson),
    avisos: _lista(j['warnings'], AvisoDelComplemento.deJson),
  );

  final String ligaId;
  final String? clienteNombre;
  final String? proveedorNombre;

  /// Falso: el cliente no tiene «Ver importes y facturas»; todos los importes vienen nulos.
  final bool importesVisibles;

  /// Del más nuevo al más viejo.
  final List<MesDelComplemento> meses;
  final List<AvisoDelComplemento> avisos;

  List<MesDelComplemento> get pendientes => meses.where((m) => m.estado == EstadoDelComplemento.pendiente).toList();

  MesDelComplemento? mes(String periodo) => meses.where((m) => m.periodo == periodo).firstOrNull;
}

@immutable
class MesDelComplemento {
  const MesDelComplemento({
    required this.periodo,
    required this.estado,
    required this.facturas,
    required this.complementos,
    this.vence,
  });

  factory MesDelComplemento.deJson(Map<String, dynamic> j) => MesDelComplemento(
    periodo: _texto(j['period']) ?? '',
    vence: DiaDeNegocio.deTexto(_texto(j['dueDate'])),
    estado: EstadoDelComplemento.deCodigo(j['status']),
    facturas: _lista(j['invoices'], FacturaPagada.deJson),
    complementos: _lista(j['receipts'], ComplementoRecibido.deJson),
  );

  /// `yyyy-MM`: el mes en que pagó el cliente.
  final String periodo;

  /// La que manda el servidor; nula si no la trae.
  final DiaDeNegocio? vence;
  final EstadoDelComplemento estado;
  final List<FacturaPagada> facturas;
  final List<ComplementoRecibido> complementos;

  /// Los renglones de los complementos que pagan [f] (por su id o por su folio fiscal).
  List<(ComplementoRecibido, LineaDelComplemento)> lineasDe(FacturaPagada f) => [
    for (final c in complementos)
      for (final l in c.lineas)
        if ((l.facturaId != null && l.facturaId == f.facturaId) ||
            (f.uuid != null && l.uuidRelacionado?.toUpperCase() == f.uuid!.toUpperCase()))
          (c, l),
  ];

  /// La parcialidad más reciente que ya trae un complemento, o nula.
  int? parcialidadDe(FacturaPagada f) {
    int? mayor;
    for (final (_, l) in lineasDe(f)) {
      if (l.parcialidad case final p? when mayor == null || p > mayor) mayor = p;
    }
    return mayor;
  }

  EstadoDeLaFactura estadoDe(FacturaPagada f) {
    final lineas = lineasDe(f);
    if (lineas.any((x) => x.$1.aceptado)) return EstadoDeLaFactura.aceptado;
    if (lineas.any((x) => x.$1.porRevisar)) return EstadoDeLaFactura.enRevision;
    return f.cubierta ? EstadoDeLaFactura.aceptado : EstadoDeLaFactura.falta;
  }
}

/// Una factura PPD que el cliente marcó pagada en el mes.
@immutable
class FacturaPagada {
  const FacturaPagada({
    required this.facturaId,
    required this.moneda,
    required this.cubierta,
    this.uuid,
    this.serie,
    this.folio,
    this.total,
    this.pagadoEnElMes,
    this.saldo,
  });

  factory FacturaPagada.deJson(Map<String, dynamic> j) => FacturaPagada(
    facturaId: _texto(j['invoiceId']) ?? '',
    uuid: _texto(j['uuid']),
    serie: _texto(j['series']),
    folio: _texto(j['folio']),
    moneda: _texto(j['currency']) ?? 'MXN',
    total: _centavos(j['total']),
    pagadoEnElMes: _centavos(j['paidInMonth']),
    saldo: _centavos(j['balance']),
    cubierta: j['covered'] == true,
  );

  final String facturaId;
  final String? uuid;
  final String? serie;
  final String? folio;
  final String moneda;

  /// En centavos; nulos sin «Ver importes y facturas».
  final int? total;
  final int? pagadoEnElMes;

  /// Lo que queda según el último complemento aceptado; nulo si todavía no hay.
  final int? saldo;
  final bool cubierta;

  /// «A-123», o el principio del folio fiscal si no trae folio.
  String get nombre => switch ((serie, folio)) {
    (final s?, final f?) => '$s-$f',
    (null, final f?) => f,
    _ => uuid == null ? 'Sin folio' : uuid!.split('-').first,
  };

  bool get quedaSaldo => (saldo ?? 0) > 0;
}

/// Un complemento de pago (XML tipo P) colocado en el mes.
@immutable
class ComplementoRecibido {
  const ComplementoRecibido({
    required this.documentoId,
    required this.veredicto,
    required this.lineas,
    this.archivoId,
    this.uuid,
    this.motivoCodigo,
    this.motivo,
    this.totalPagado,
  });

  factory ComplementoRecibido.deJson(Map<String, dynamic> j) => ComplementoRecibido(
    documentoId: _texto(j['documentId']) ?? '',
    archivoId: _texto(j['supplierFileId']),
    uuid: _texto(j['uuid']),
    veredicto: _texto(j['verdict']) ?? '',
    motivoCodigo: _texto(j['reasonCode']),
    motivo: _texto(j['reason']),
    totalPagado: _centavos(j['totalPaid']),
    lineas: _lista(j['lines'], LineaDelComplemento.deJson),
  );

  final String documentoId;
  final String? archivoId;
  final String? uuid;

  /// `aceptado` o `por_revisar`.
  final String veredicto;
  final String? motivoCodigo;
  final String? motivo;
  final int? totalPagado;
  final List<LineaDelComplemento> lineas;

  bool get aceptado => veredicto == 'aceptado';
  bool get porRevisar => veredicto == 'por_revisar';
}

/// Un DoctoRelacionado del complemento: qué factura paga y cuánto.
@immutable
class LineaDelComplemento {
  const LineaDelComplemento({
    this.uuidRelacionado,
    this.facturaId,
    this.parcialidad,
    this.saldoAnterior,
    this.pagado,
    this.saldoQueQueda,
    this.pagadoEl,
  });

  factory LineaDelComplemento.deJson(Map<String, dynamic> j) => LineaDelComplemento(
    uuidRelacionado: _texto(j['relatedUuid']),
    facturaId: _texto(j['invoiceId']),
    parcialidad: _entero(j['installment']),
    saldoAnterior: _centavos(j['previousBalance']),
    pagado: _centavos(j['amountPaid']),
    saldoQueQueda: _centavos(j['remainingBalance']),
    pagadoEl: DiaDeNegocio.deTexto(_texto(j['paidOn'])),
  );

  final String? uuidRelacionado;
  final String? facturaId;
  final int? parcialidad;
  final int? saldoAnterior;
  final int? pagado;
  final int? saldoQueQueda;
  final DiaDeNegocio? pagadoEl;
}

/// Un aviso que no detiene nada: «factura PUE pagada después de su mes».
@immutable
class AvisoDelComplemento {
  const AvisoDelComplemento({required this.codigo, required this.texto, this.folio, this.periodo});

  factory AvisoDelComplemento.deJson(Map<String, dynamic> j) => AvisoDelComplemento(
    codigo: _texto(j['code']) ?? '',
    texto: _texto(j['text']) ?? '',
    folio: _texto(j['folio']),
    periodo: _texto(j['period']),
  );

  final String codigo;
  final String texto;
  final String? folio;
  final String? periodo;
}

// Los pagos de ejemplo, con la forma exacta de `billing/payments`.
import 'package:http/http.dart' as http;

import '../../comercial/web/cobro_de_prueba.dart';
import 'cuentas_de_prueba.dart';

const bbva = {
  'id': 'b1',
  'alias': 'Principal',
  'bank': 'BBVA',
  'lastFour': '4821',
  'currency': 'MXN',
  'status': 'activa',
};

const banorte = {
  'id': 'b2',
  'alias': 'Nómina',
  'bank': 'Banorte',
  'lastFour': '7730',
  'currency': 'MXN',
  'status': 'activa',
};

const cajaChica = {'id': 'f2', 'name': 'Caja chica', 'currency': 'MXN', 'status': 'activa'};

Map<String, dynamic> pagoEnJson({
  String id = 'p1',
  String folio = 'PAG-000012',
  int importe = 5000000,
  int aplicado = 5000000,
  String? referencia = '884512',
  Map<String, dynamic>? cancelacion,
  Map<String, dynamic> complemento = sinComplemento,
}) => {
  'id': id,
  'version': 4,
  'state': cancelacion != null
      ? 'cancelado'
      : aplicado < importe
      ? 'falta_aplicar'
      : 'aplicado',
  'code': folio,
  'clientId': 'c1',
  'clientName': 'Residencial Los Encinos',
  'currency': 'MXN',
  'amountMinor': importe,
  'appliedMinor': aplicado,
  'unappliedMinor': cancelacion == null ? importe - aplicado : 0,
  'receivedOn': '2026-12-10',
  'form': 'transferencia',
  'bankAccount': bbva,
  'cashAccount': null,
  'reference': referencia,
  'notes': null,
  'inflowCode': 'ING-000012',
  'folios': cancelacion == null && aplicado > 0 ? ['A-1042', 'A-1055'] : <String>[],
  'complement': complemento,
  'cancellation': cancelacion,
};

const sinComplemento = {'state': 'no_aplica', 'amountMinor': 0, 'current': null};

const faltaElComplemento = {'state': 'pendiente', 'amountMinor': 5000000, 'current': null};

const conComplemento = {
  'state': 'registrado',
  'amountMinor': 5000000,
  'current': {
    'id': 'k1',
    'name': 'CP-231',
    'stampedOn': '2026-12-11',
    'amountMinor': 5000000,
  },
};

const pagoCancelado = {
  'cancelledAt': '2026-12-14T18:00:00Z',
  'cancelledBy': 'Lucía Ramos',
  'reason': 'El banco lo regresó',
};

Map<String, dynamic> dineroEnJson({int menores = 500000}) => {
  'paymentId': 'p9',
  'version': 2,
  'code': 'PAG-000009',
  'receivedOn': '2026-12-01',
  'currency': 'MXN',
  'unappliedMinor': menores,
};

/// A-1042 debe $33,930.00 y venció primero; A-1055 debe $20,000.00.
Map<String, dynamic> cuentaVieja({int pagado = 0}) =>
    cuentaPorCobrarEnJson(pagado: pagado, estado: pagado == 3393000 ? 'pagada' : 'vencida');

Map<String, dynamic> cuentaNueva({int pagado = 0, String id = 'x5', String folio = 'A-1055'}) =>
    cuentaPorCobrarEnJson(
      id: id,
      folio: folio,
      estado: 'al_corriente',
      original: 2000000,
      pagado: pagado,
      vence: '2027-02-15',
      faltan: 19,
    );

Map<String, dynamic> loQueDebeEnJson({
  List<Map<String, dynamic>>? cuentas,
  List<Map<String, dynamic>> sinAplicar = const [],
}) => {
  'today': '2027-01-27',
  'receivables': [
    for (final c in cuentas ?? [cuentaVieja(), cuentaNueva()])
      {'receivable': c, 'bankAccountId': 'b1'},
  ],
  'unapplied': sinAplicar,
  'bankAccounts': [bbva, banorte],
  'cashAccounts': [cajaChica],
};

Map<String, dynamic> comprobanteEnJson({String id = 'k1', bool vigente = true}) => {
  'id': id,
  'isCurrent': vigente,
  'fileName': '$id.pdf',
  'contentType': 'application/pdf',
  'sizeBytes': 4,
  'linkedBy': 'Lucía Ramos',
  'linkedAt': '2026-12-10T18:00:00Z',
};

/// El pago de $50,000.00: paga A-1042 y le abona $16,070.00 a A-1055.
Map<String, dynamic> detalleEnJson({
  Map<String, dynamic>? pago,
  List<Map<String, dynamic>> comprobantes = const [],
}) {
  final p = pago ?? pagoEnJson();

  return {
    'payment': p,
    'applications': [
      if ((p['folios'] as List).isNotEmpty) ...[
        {'id': 'a1', 'amountMinor': 3393000, 'receivable': cuentaVieja(pagado: 3393000)},
        {'id': 'a2', 'amountMinor': 1607000, 'receivable': cuentaNueva(pagado: 1607000)},
      ],
    ],
    'receipts': comprobantes,
  };
}

Map<String, dynamic> _monto(int cuantos, int menores) => {
  'count': cuantos,
  'amountMinor': menores,
};

/// Contesta los pagos. Cada prueba cambia sólo lo suyo antes de caer aquí.
http.Response respuestaDePagos(
  http.Request p, {
  Map<String, dynamic>? detalle,
  Map<String, dynamic>? loQueDebe,
}) {
  final ruta = p.url.path;

  if (ruta.endsWith('/clients') || ruta.contains('/receivables')) return respuestaDeCuentas(p);
  if (ruta.endsWith('/payable')) return enJson(loQueDebe ?? loQueDebeEnJson());
  if (ruta.endsWith('/content')) {
    return http.Response.bytes([1, 2, 3, 4], 200, headers: {'content-type': 'application/pdf'});
  }
  if (ruta.endsWith('/history')) {
    return enJson([
      {
        'occurredAt': '2026-12-10T17:15:00Z',
        'by': 'Lucía Ramos',
        'title': 'Se registró el pago',
        'detail': r'$50,000.00',
      },
    ]);
  }
  if (ruta.endsWith('/summary')) {
    return enJson({
      'currencies': [
        {
          'currency': 'MXN',
          'received': _monto(2, 6500000),
          'applied': _monto(3, 6000000),
          'unapplied': _monto(1, 500000),
        },
      ],
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/payments')) {
    return enJson({
      'items': p.url.queryParameters['state'] == 'cancelados'
          ? [pagoEnJson(id: 'p3', folio: 'PAG-000007', cancelacion: pagoCancelado)]
          : [
              pagoEnJson(),
              pagoEnJson(
                id: 'p2',
                folio: 'PAG-000011',
                importe: 1500000,
                aplicado: 1000000,
                referencia: null,
              ),
            ],
      'nextCursor': null,
    });
  }

  // Uno, y lo que contesta cada acto: el pago completo.
  return enJson(detalle ?? detalleEnJson());
}

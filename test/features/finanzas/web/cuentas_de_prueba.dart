// Las cuentas por cobrar de ejemplo, con la forma exacta de `billing/receivables`.
import 'package:http/http.dart' as http;

import '../../comercial/web/cobro_de_prueba.dart';
import 'documentos_de_prueba.dart';

Map<String, dynamic> cuentaPorCobrarEnJson({
  String id = 'x2',
  String estado = 'vencida',
  bool parcial = false,
  String folio = 'A-1042',
  String documento = 'cfdi',
  String cliente = 'Residencial Los Encinos',
  List<String> servicios = const ['Acceso principal'],
  int original = 3393000,
  int pagado = 0,
  String vence = '2027-01-15',
  int? faltan = -12,
  String? prometida,
  Map<String, dynamic>? cancelacion,
}) => {
  'id': id,
  'version': 3,
  'state': estado,
  'partiallyPaid': parcial,
  'folio': folio,
  'documentId': 'd1',
  'documentCode': 'DOC-000015',
  'documentType': documento,
  'issuedOn': '2027-01-06',
  'clientId': 'c1',
  'clientName': cliente,
  'services': servicios,
  'periodStartsOn': '2026-12-21',
  'periodEndsOn': '2027-01-20',
  'currency': 'MXN',
  'originalMinor': original,
  'paidMinor': pagado,
  'balanceMinor': original - pagado,
  'dueOn': vence,
  'daysToDue': faltan,
  'notes': 'Preguntar por la contadora',
  'promisedOn': prometida,
  'promiseReason': prometida == null ? null : 'Su banco les bloqueó la transferencia',
  'cancellation': cancelacion,
};

const canceladaParaOtra = {
  'cancelledAt': '2027-01-27T18:00:00Z',
  'cancelledBy': 'Lucía Ramos',
  'reason': 'Se facturó a la razón social equivocada',
  'invoiceAgain': true,
};

Map<String, dynamic> _monto(int cuantas, int menores) => {
  'count': cuantas,
  'amountMinor': menores,
};

Map<String, dynamic> carteraEnJson({String moneda = 'MXN'}) => {
  'currency': moneda,
  'total': _monto(4, 15892050),
  'overdue': _monto(2, 5613000),
  'dueSoon': _monto(1, 1405050),
  'later': _monto(1, 8874000),
  'current': _monto(2, 10279050),
  'days1To30': _monto(1, 3393000),
  'days31To60': _monto(1, 2220000),
  'days61To90': _monto(0, 0),
  'over90': _monto(0, 0),
};

/// Contesta las cuentas. Cada prueba cambia sólo lo suyo antes de caer aquí.
http.Response respuestaDeCuentas(
  http.Request p, {
  Map<String, dynamic>? cuenta,
  List<String> monedas = const ['MXN'],
  List<Map<String, dynamic>> pagos = const [],
  List<Map<String, dynamic>> sinAplicar = const [],
}) {
  final ruta = p.url.path;
  final c = cuenta ?? cuentaPorCobrarEnJson();

  if (ruta.endsWith('/clients')) {
    return enJson({
      'items': [clienteEnJson('c1', 'Plaza Ejemplo')],
      'nextCursor': null,
    });
  }
  if (ruta.endsWith('/history')) {
    return enJson([
      {
        'occurredAt': '2027-01-20T17:15:00Z',
        'by': 'Lucía Ramos',
        'title': 'Se anotó una promesa de pago',
        'detail': '30/ene/2027 · «Su banco les bloqueó la transferencia»',
      },
      {
        'occurredAt': '2027-01-06T16:42:00Z',
        'by': 'Lucía Ramos',
        'title': 'Se creó',
        'detail': r'al registrar la emisión de A-1042 por $33,930.00',
      },
    ]);
  }
  if (ruta.endsWith('/summary')) {
    return enJson({
      'today': '2027-01-27',
      'currencies': [for (final m in monedas) carteraEnJson(moneda: m)],
    });
  }
  if (ruta.endsWith('/receivables')) {
    return enJson({
      'items': [
        cuentaPorCobrarEnJson(
          id: 'x1',
          parcial: true,
          folio: 'A-1031',
          cliente: 'Plaza del Lago',
          servicios: ['Estacionamiento'],
          original: 5220000,
          pagado: 3000000,
          vence: '2026-12-18',
          faltan: -40,
        ),
        cuentaPorCobrarEnJson(prometida: '2027-01-30'),
        cuentaPorCobrarEnJson(
          id: 'x3',
          estado: 'por_vencer',
          folio: 'R-0087',
          documento: 'recibo_de_pago',
          cliente: 'Bodega del Valle',
          servicios: ['Caseta'],
          original: 1405050,
          vence: '2027-01-31',
          faltan: 4,
        ),
        cuentaPorCobrarEnJson(
          id: 'x4',
          estado: 'al_corriente',
          folio: 'A-1050',
          cliente: 'Parque Industrial Norte',
          servicios: ['Norte', 'Sur', 'Patio'],
          original: 8874000,
          vence: '2027-02-15',
          faltan: 19,
        ),
      ],
      'nextCursor': 'mas',
    });
  }

  if (p.method == 'GET') {
    return enJson({
      'receivable': c,
      'clientOpen': 1,
      'clientOverdue': 1,
      'payments': pagos,
      'clientUnapplied': sinAplicar,
    });
  }

  // Un acto contesta cómo quedó.
  return enJson(c);
}

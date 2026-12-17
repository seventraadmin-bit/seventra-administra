// Las deudas de ejemplo, con la forma exacta de `finance/debts…` (Finanzas 2).
import 'package:http/http.dart' as http;

import '../../comercial/web/cobro_de_prueba.dart';
import 'finanzas_de_prueba.dart';

/// La tarjeta: debe $12,456.00 de un límite de $80,000.00.
Map<String, dynamic> tarjetaEnJson({
  String id = 'd1',
  int debe = 1245600,
  Object? cancelacion,
  String? porQue,
}) => {
  'id': id,
  'version': 4,
  'code': 'DEU-000001',
  'kind': 'tarjeta',
  'name': 'Tarjeta de la empresa',
  'creditor': 'BBVA',
  'currency': 'MXN',
  'openingMinor': 1840000,
  'openingOn': '2026-12-01',
  'originalMinor': null,
  'originatedOn': null,
  'receivedAccount': null,
  'card': {
    'lastFour': '7734',
    'creditLimitMinor': 8000000,
    'cutDay': 20,
    'dueRule': 'dias_despues',
    'dueDays': 20,
    'firstPaid': false,
  },
  'plan': null,
  'rate': {'kind': 'variable', 'percent': 45, 'reference': 'TIIE 28 días', 'plusVat': true},
  'cat': {'percent': 78.4, 'withVat': false},
  'reference': 'Contrato 00451',
  'notes': null,
  'balanceMinor': debe,
  'cancelKind': porQue,
  'cancellation': cancelacion,
  'status': cancelacion == null ? 'activa' : 'cancelada',
  'availableMinor': 8000000 - debe,
};

/// El préstamo: fue de $180,000.00 y faltan $127,350.00.
Map<String, dynamic> prestamoEnJson({String id = 'd2', int debe = 12735000}) => {
  'id': id,
  'version': 2,
  'code': 'DEU-000002',
  'kind': 'prestamo',
  'name': 'Préstamo para equipo',
  'creditor': 'Banorte',
  'currency': 'MXN',
  'openingMinor': 14250000,
  'openingOn': '2026-12-01',
  'originalMinor': 18000000,
  'originatedOn': '2026-06-05',
  'receivedAccount': null,
  'card': null,
  'plan': {
    'frequency': 'mensual',
    'installmentMinor': 930000,
    'firstDueOn': '2027-01-05',
    'lastDueOn': null,
  },
  'rate': null,
  'cat': null,
  'reference': null,
  'notes': null,
  'balanceMinor': debe,
  'cancelKind': null,
  'cancellation': null,
  'status': 'activa',
  'availableMinor': null,
};

Map<String, dynamic> calendarioEnJson({bool tarjeta = false}) => {
  'nextCutOn': tarjeta ? '2027-01-20' : null,
  'nextDueOn': tarjeta ? '2027-02-09' : '2027-01-05',
  'next': {'dueOn': tarjeta ? '2027-02-09' : '2027-01-05', 'amountMinor': tarjeta ? 1245600 : 930000},
  'overdue': false,
  'lastPaid': null,
};

/// Lo de una deuda: un pago desde Operaciones de $9,300.00 con $1,650.00 de intereses.
Map<String, dynamic> pagoDeDeudaEnJson({
  String id = 'e7',
  String deudaId = 'd2',
  String papel = 'pago',
  int importe = 930000,
  int intereses = 165000,
  Object? cancelacion,
}) => {
  ...movimientoEnJson(id: id, folio: 'EGR-000010', concepto: 'Pago de Préstamo para equipo', importe: importe, cancelacion: cancelacion),
  'category': null,
  'reference': null,
  'debt': {
    'id': deudaId,
    'code': deudaId == 'd1' ? 'DEU-000001' : 'DEU-000002',
    'name': deudaId == 'd1' ? 'Tarjeta de la empresa' : 'Préstamo para equipo',
    'kind': deudaId == 'd1' ? 'tarjeta' : 'prestamo',
    'lastFour': deudaId == 'd1' ? '7734' : null,
  },
  'debtRole': papel,
  'interestMinor': intereses,
};

Map<String, dynamic> lasDeudasEnJson({bool conCancelada = false}) => {
  'today': '2026-12-16',
  'totals': [
    {
      'currency': 'MXN',
      'activeCount': 2,
      'owedMinor': 1245600 + 12735000,
      'cardCount': 1,
      'availableCreditMinor': 8000000 - 1245600,
      'upcomingMinor': 930000,
      'upcoming': [
        {
          'debtId': 'd2',
          'name': 'Préstamo para equipo',
          'kind': 'prestamo',
          'dueOn': '2027-01-05',
          'amountMinor': 930000,
          'overdue': false,
        },
      ],
    },
  ],
  'debts': [
    {'debt': tarjetaEnJson(), 'calendar': calendarioEnJson(tarjeta: true)},
    {'debt': prestamoEnJson(), 'calendar': calendarioEnJson()},
    if (conCancelada)
      {
        'debt': {
          ...prestamoEnJson(id: 'd3'),
          'code': 'DEU-000003',
          'name': 'Lo de don Ramón',
          'status': 'cancelada',
          'cancelKind': 'perdonada',
          'cancellation': cancelacionDePrueba,
        },
        'calendar': calendarioEnJson(),
      },
  ],
};

Map<String, dynamic> detalleDePrestamoEnJson() => {
  'today': '2026-12-16',
  'debt': prestamoEnJson(),
  'calendar': calendarioEnJson(),
  'interestThisYearMinor': 345000,
  'movements': [
    {'movement': pagoDeDeudaEnJson(), 'changeMinor': -765000, 'balanceMinor': 12735000},
  ],
  'cancelled': <Object>[],
};

/// Contesta las deudas; lo demás, como siempre.
http.Response respuestaDeDeudas(http.Request p) {
  final ruta = p.url.path.split('/finance').last;
  final lee = p.method == 'GET';

  if (!ruta.startsWith('/debts')) return respuestaDeFinanzas(p);
  if (ruta.endsWith('/history')) return respuestaDeFinanzas(p);

  final partes = ruta.split('/');

  return switch (partes) {
    [_, 'debts'] when lee => enJson(lasDeudasEnJson()),
    [_, 'debts'] => enJson(prestamoEnJson(id: 'd9')),
    [_, 'debts', _] when lee => enJson(detalleDePrestamoEnJson()),
    [_, 'debts', final id, 'correct' || 'cancel'] => enJson(
      id == 'd1' ? tarjetaEnJson() : prestamoEnJson(),
    ),
    _ => enJson(detalleDeMovimientoEnJson(movimiento: pagoDeDeudaEnJson())),
  };
}

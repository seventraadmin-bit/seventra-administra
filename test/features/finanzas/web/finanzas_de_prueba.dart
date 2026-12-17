// El dinero de ejemplo, con la forma exacta de `finance/…`.
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';

import '../../comercial/web/cobro_de_prueba.dart';

DiaDeNegocio get _empiezaElMes {
  final hoy = DiaDeNegocio.hoy();
  return DiaDeNegocio(hoy.anio, hoy.mes, 1);
}

Map<String, dynamic> bancoEnJson({
  String? id = 'f1',
  String bancoId = 'b1',
  String nombre = 'Operaciones',
  int saldo = 17979000,
  String moneda = 'MXN',
}) => {
  'id': id,
  'version': 1,
  'kind': 'banco',
  'bankAccountId': bancoId,
  'name': nombre,
  'bankLabel': 'BBVA',
  'lastFour': '4821',
  'currency': moneda,
  'status': 'activa',
  'openingMinor': id == null ? null : 12000000,
  'openingOn': id == null ? null : '2026-12-01',
  'balanceMinor': saldo,
};

Map<String, dynamic> cajaEnJson({
  String id = 'f2',
  String nombre = 'Caja chica',
  int saldo = 725000,
  bool activa = true,
}) => {
  'id': id,
  'version': 3,
  'kind': 'efectivo',
  'bankAccountId': null,
  'name': nombre,
  'bankLabel': null,
  'lastFour': null,
  'currency': 'MXN',
  'status': activa ? 'activa' : 'inactiva',
  'openingMinor': 200000,
  'openingOn': '2026-12-01',
  'balanceMinor': saldo,
};

Map<String, dynamic> conSuMes(Map<String, dynamic> cuenta) {
  final empezo = (cuenta['openingMinor'] as int?) ?? 0;
  final hay = cuenta['balanceMinor'] as int;

  return {
    'account': cuenta,
    'month': {
      'startMinor': empezo,
      'inMinor': hay > empezo ? hay - empezo : 0,
      'outMinor': hay < empezo ? empezo - hay : 0,
      'endMinor': hay,
      'points': [
        {'on': _empiezaElMes.enTexto, 'balanceMinor': hay},
      ],
    },
  };
}

/// Operaciones con $179,790.00, Caja chica con $7,250.00, un banco por empezar y una caja
/// inactiva con $900.00 que no suma.
List<Map<String, dynamic>> lasCuentas() => [
  conSuMes(bancoEnJson()),
  conSuMes(cajaEnJson()),
  conSuMes(bancoEnJson(id: null, bancoId: 'b3', nombre: 'Reserva', saldo: 0)),
  conSuMes(cajaEnJson(id: 'f4', nombre: 'Caja vieja', saldo: 90000, activa: false)),
];

Map<String, dynamic> lineaEnJson(
  String origen,
  String folio, {
  required int importe,
  String? concepto,
  String? otra,
  int? quedo,
}) => {
  'source': origen,
  'sourceId': 'o-$folio',
  'code': folio,
  'occurredOn': '2026-12-10',
  'amountMinor': importe,
  'concept': concepto,
  'otherAccount': otra,
  'balanceMinor': quedo,
};

Map<String, dynamic> detalleDeCuentaEnJson() => {
  'account': {
    'account': bancoEnJson(),
    'month': {
      'startMinor': 12000000,
      'inMinor': 6799000,
      'outMinor': 820000,
      'endMinor': 17979000,
      'points': [
        {'on': '2026-12-01', 'balanceMinor': 12000000},
        {'on': '2026-12-10', 'balanceMinor': 17979000},
      ],
    },
  },
  'movements': [
    lineaEnJson('pago', 'PAG-000014', importe: 6799000, concepto: 'Los Encinos', quedo: 17979000),
    lineaEnJson('transferencia', 'TRF-000001', importe: -500000, otra: 'Caja chica', quedo: 11180000),
    lineaEnJson('egreso', 'EGR-000004', importe: -320000, concepto: 'Gasolina', quedo: 11680000),
  ],
  'cancelled': [
    lineaEnJson('egreso', 'EGR-000002', importe: -99000, concepto: 'Cargo repetido'),
  ],
};

Map<String, dynamic> _corta(String id, String nombre, {String? banco}) => {
  'id': id,
  'bankAccountId': banco,
  'name': nombre,
  'kind': banco == null ? 'efectivo' : 'banco',
};

const cancelacionDePrueba = {
  'cancelledAt': '2026-12-14T18:00:00Z',
  'cancelledBy': 'Lucía Ramos',
  'reason': 'Se capturó dos veces',
};

Map<String, dynamic> transferenciaEnJson({Object? cancelacion}) => {
  'id': 't1',
  'version': 2,
  'code': 'TRF-000001',
  'from': _corta('f1', 'Operaciones', banco: 'b1'),
  'to': _corta('f2', 'Caja chica'),
  'currency': 'MXN',
  'amountMinor': 500000,
  'occurredOn': '2026-12-10',
  'concept': 'Para gastos',
  'cancellation': cancelacion,
};

Map<String, dynamic> movimientoEnJson({
  String id = 'e1',
  String folio = 'EGR-000004',
  String concepto = 'Gasolina',
  int importe = 320000,
  String? pagoId,
  Object? cancelacion,
  Map<String, dynamic>? cuenta,
}) => {
  'id': id,
  'version': 5,
  'code': folio,
  'paymentId': pagoId,
  'paymentCode': pagoId == null ? null : 'PAG-000014',
  'account': cuenta ?? _corta('f1', 'Operaciones', banco: 'b1'),
  'currency': 'MXN',
  'amountMinor': importe,
  'occurredOn': '2026-12-10',
  'form': 'transferencia',
  'concept': concepto,
  'payee': null,
  'category': pagoId == null ? {'id': 'g1', 'name': 'Vehículos', 'archived': false} : null,
  'service': null,
  'branch': null,
  'area': null,
  'notes': null,
  'cancellation': cancelacion,
};

Map<String, dynamic> detalleDeMovimientoEnJson({
  Map<String, dynamic>? movimiento,
  List<Map<String, dynamic>> comprobantes = const [],
}) => {'movement': movimiento ?? movimientoEnJson(), 'receipts': comprobantes};

Map<String, dynamic> categoriaEnJson(
  String id,
  String nombre,
  String uso, {
  int entro = 0,
  int salio = 0,
  bool archivada = false,
}) => {
  'id': id,
  'version': 2,
  'name': nombre,
  'appliesTo': uso,
  'archivedAt': archivada ? '2026-12-14T18:00:00Z' : null,
  'amounts': [importeEnJson(entro: entro, salio: salio)],
};

Map<String, dynamic> importeEnJson({int entro = 0, int salio = 0}) => {
  'currency': 'MXN',
  'inflowMinor': entro,
  'outflowMinor': salio,
};

Map<String, dynamic> _nombre(String id, String nombre) => {
  'id': id,
  'name': nombre,
  'archived': false,
};

/// Contesta todo el dinero. Cada prueba cambia sólo lo suyo antes de caer aquí.
http.Response respuestaDeFinanzas(http.Request p) {
  final ruta = p.url.path.split('/finance').last;
  final lee = p.method == 'GET';
  final partes = ruta.split('/');

  if (ruta.endsWith('/history')) {
    return enJson([
      {
        'occurredAt': '2026-12-10T17:15:00Z',
        'by': 'Lucía Ramos',
        'title': 'Se registró',
        'detail': null,
      },
    ]);
  }
  if (ruta.endsWith('/content')) {
    return http.Response.bytes([1, 2, 3, 4], 200, headers: {'content-type': 'application/pdf'});
  }

  switch (partes[1]) {
    case 'accounts' when lee && partes.length == 2:
      return enJson({'accounts': lasCuentas()});
    case 'accounts' when lee:
      return enJson(detalleDeCuentaEnJson());
    case 'accounts':
      return enJson(ruta == '/accounts/bank' ? bancoEnJson() : cajaEnJson());
    case 'transfers':
      return enJson(
        transferenciaEnJson(cancelacion: ruta.endsWith('/cancel') ? cancelacionDePrueba : null),
      );
    case 'summary':
      return enJson({
        'currencies': [
          {
            'currency': 'MXN',
            'inflowMinor': 8399000,
            'fromClientsMinor': 8249000,
            'outflowMinor': 1895000,
            // FINANZAS 2 — lo cargado a una tarjeta, aparte.
            'cardMinor': 0,
            'inflows': [
              {'name': 'Residencial Los Encinos', 'amountMinor': 8249000},
              {'name': null, 'amountMinor': 150000},
            ],
            'outflows': [
              {'name': 'Renta', 'amountMinor': 1450000},
              {'name': null, 'amountMinor': 445000},
            ],
          },
        ],
      });
    case 'options':
      return enJson({
        'options': {
          'accounts': [
            for (final c in lasCuentas())
              if ((c['account'] as Map)['status'] == 'activa') c['account'],
          ],
          'categories': [
            {'id': 'g1', 'name': 'Vehículos', 'appliesTo': 'egreso'},
            {'id': 'g2', 'name': 'Otros ingresos', 'appliesTo': 'ingreso'},
            {'id': 'g3', 'name': 'Devoluciones', 'appliesTo': 'ambos'},
          ],
          'services': [_nombre('s1', 'Vigilancia 24h')],
          'branches': [_nombre('m1', 'Matriz')],
          'areas': [_nombre('a1', 'Operación')],
          // FINANZAS 2 — con qué tarjetas se puede pagar un egreso.
          'cards': [],
        },
      });
    case 'categories' when lee:
      return enJson({
        'year': int.parse(p.url.queryParameters['year']!),
        'categories': p.url.queryParameters['state'] == 'archivadas'
            ? [categoriaEnJson('g9', 'Uniformes', 'egreso', archivada: true)]
            : [
                categoriaEnJson('g1', 'Vehículos', 'egreso', salio: 320000),
                categoriaEnJson('g4', 'Renta', 'egreso', salio: 1450000),
                categoriaEnJson('g3', 'Devoluciones', 'ambos'),
              ],
        'collection': [importeEnJson(entro: 8249000)],
        'uncategorized': [importeEnJson(salio: 125000)],
        'interest': [],
      });
    case 'categories' when ruta.endsWith('/recommended'):
      return enJson({'added': 8});
    case 'categories':
      return enJson(categoriaEnJson('g1', 'Gasolina', 'egreso'));
  }

  final ingresos = partes[1] == 'inflows';

  if (lee && partes.length == 2) {
    return enJson({
      'items': p.url.queryParameters['state'] == 'cancelados'
          ? [
              movimientoEnJson(
                id: 'e9',
                folio: ingresos ? 'ING-000002' : 'EGR-000002',
                concepto: 'Cargo repetido',
                cancelacion: cancelacionDePrueba,
              ),
            ]
          : ingresos
          ? [
              movimientoEnJson(
                id: 'i1',
                folio: 'ING-000012',
                concepto: 'Residencial Los Encinos',
                pagoId: 'p1',
              ),
              movimientoEnJson(id: 'i2', folio: 'ING-000013', concepto: 'Venta de radios'),
            ]
          : [movimientoEnJson()],
      'nextCursor': null,
    });
  }

  return enJson(
    detalleDeMovimientoEnJson(
      movimiento: movimientoEnJson(
        folio: ingresos ? 'ING-000013' : 'EGR-000004',
        cancelacion: ruta.endsWith('/cancel') ? cancelacionDePrueba : null,
      ),
    ),
  );
}

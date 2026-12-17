// El Resumen y la Planeación de ejemplo, con la forma exacta de `finance/overview` y
// `finance/projection` (Finanzas 3).
//
// Hoy es el 17/dic/2026 y hay $30,000.00 en dos cuentas. El 20/dic vence un pago del
// préstamo de $50,000.00 que deja la cuenta en −$20,000.00, y el 22/dic entra un cobro de
// $60,000.00. Una cuenta por cobrar ya venció (Torre Sur) y la tarjeta ya se debía pagar.
import 'package:http/http.dart' as http;

import '../../comercial/web/cobro_de_prueba.dart';
import 'cuentas_de_prueba.dart';
import 'deudas_de_prueba.dart';
import 'finanzas_de_prueba.dart';

const _hoy = (2026, 12, 17);

DateTime get _dia0 => DateTime.utc(_hoy.$1, _hoy.$2, _hoy.$3);

String _texto(DateTime d) =>
    '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// Lo que entra (+) o sale (−) cada día, contado desde hoy.
Map<int, int> _movimientos({required bool conBache, bool cobra = true}) => {
  if (conBache) 3: -5000000 else 3: -500000,
  if (cobra) 5: 6000000,
};

Map<String, dynamic> planeacionEnJson({
  int dias = 30,
  String moneda = 'MXN',
  bool conBache = true,
  bool cobra = true,
  bool conAtrasados = true,
}) {
  const empieza = 3000000;
  final mov = _movimientos(conBache: conBache, cobra: cobra);

  var saldo = empieza;
  final serie = <Map<String, dynamic>>[];
  for (var i = 0; i <= dias; i++) {
    final m = mov[i] ?? 0;
    saldo += m;
    serie.add({
      'on': _texto(_dia0.add(Duration(days: i))),
      'inMinor': m > 0 ? m : 0,
      'outMinor': m < 0 ? -m : 0,
      'balanceMinor': saldo,
    });
  }

  final masBajo = serie.reduce(
    (a, b) => (b['balanceMinor'] as int) < (a['balanceMinor'] as int) ? b : a,
  );
  final negativo = serie.where((d) => (d['balanceMinor'] as int) < 0).firstOrNull;

  final semanas = <Map<String, dynamic>>[];
  for (final d in serie) {
    final dia = DateTime.parse(d['on'] as String);
    final lunes = dia.subtract(Duration(days: dia.weekday - 1));
    if (semanas.isEmpty || semanas.last['lunes'] != lunes) {
      semanas.add({'lunes': lunes, 'from': d['on'], 'inMinor': 0, 'outMinor': 0});
    }
    final s = semanas.last;
    s['to'] = d['on'];
    s['inMinor'] = (s['inMinor'] as int) + (d['inMinor'] as int);
    s['outMinor'] = (s['outMinor'] as int) + (d['outMinor'] as int);
    s['endMinor'] = d['balanceMinor'];
  }

  return {
    'currency': moneda,
    'today': _texto(_dia0),
    'to': _texto(_dia0.add(Duration(days: dias))),
    'days': dias,
    'startMinor': empieza,
    'accountCount': 2,
    'inMinor': cobra ? 6000000 : 0,
    'inCount': cobra ? 1 : 0,
    'outMinor': -mov[3]!,
    'outCount': 1,
    'endMinor': saldo,
    'lowest': masBajo,
    'firstNegative': negativo,
    'series': serie,
    'weeks': [for (final s in semanas) {...s}..remove('lunes')],
    'entries': [
      {
        'source': 'deuda',
        'sourceId': 'd2',
        'code': 'DEU-000002',
        'name': 'Préstamo para equipo',
        'on': _texto(_dia0.add(const Duration(days: 3))),
        'amountMinor': mov[3],
        'dateReason': 'vence',
        'kind': 'prestamo',
      },
      if (cobra) {
        'source': 'cobro',
        'sourceId': 'c1',
        'code': 'A-1042',
        'name': 'Plaza Norte',
        'on': _texto(_dia0.add(const Duration(days: 5))),
        'amountMinor': 6000000,
        'dateReason': 'promesa',
        'kind': null,
      },
    ],
    'owedToYouLate': [
      if (conAtrasados)
        {
          'source': 'cobro',
          'sourceId': 'c3',
          'code': 'A-1031',
          'name': 'Torre Sur',
          'dueOn': '2026-12-10',
          'amountMinor': 1200000,
          'daysLate': 7,
          'promisedOn': null,
          'kind': null,
        },
    ],
    'youOweLate': [
      if (conAtrasados)
        {
          'source': 'deuda',
          'sourceId': 'd1',
          'code': 'DEU-000001',
          'name': 'Tarjeta de la empresa',
          'dueOn': '2026-12-15',
          'amountMinor': 450000,
          'daysLate': 2,
          'promisedOn': null,
          'kind': 'tarjeta',
        },
    ],
  };
}

Map<String, dynamic> elMesEnJson({String mes = '2026-12-01', int entro = 9000000}) => {
  'currency': 'MXN',
  'month': mes,
  'inMinor': entro,
  'collectedMinor': entro - 1000000,
  'otherInMinor': 1000000,
  'spentMinor': 3950000,
  'keptMinor': entro - 3950000,
  'fromAccountsMinor': 1600000,
  'withCardMinor': 2350000,
  'paidDownMinor': 5000000,
  'spending': [
    {'name': 'Renta', 'interest': false, 'amountMinor': 2000000},
    {'name': 'Papelería', 'interest': false, 'amountMinor': 1000000},
    {'name': null, 'interest': true, 'amountMinor': 950000},
  ],
};

Map<String, dynamic> resumenEnJson({
  String? mes,
  bool conBache = true,
  bool conAtrasados = true,
  bool cobra = true,
}) => {
  'today': _texto(_dia0),
  'month': mes ?? '2026-12-01',
  'currencies': [
    {
      'currency': 'MXN',
      'owedToYouMinor': 7200000,
      'owedToYouCount': 2,
      'youOweMinor': 13185000,
      'debtCount': 2,
      'next30': planeacionEnJson(conBache: conBache, conAtrasados: conAtrasados, cobra: cobra),
      'month': mes == null ? elMesEnJson() : elMesEnJson(mes: mes, entro: 1234500),
      'accounts': [bancoEnJson(saldo: 2000000), cajaEnJson(saldo: 1000000)],
    },
  ],
};

/// Contesta el Resumen y la Planeación; lo demás, como las deudas y las cuentas por cobrar.
http.Response respuestaDePlaneacion(
  http.Request p, {
  bool conBache = true,
  bool conAtrasados = true,
  bool cobra = true,
}) {
  final ruta = p.url.path;
  final q = p.url.queryParameters;

  if (ruta.endsWith('/finance/overview')) {
    return enJson(
      resumenEnJson(
        mes: q['month'],
        conBache: conBache,
        conAtrasados: conAtrasados,
        cobra: cobra,
      ),
    );
  }
  if (ruta.endsWith('/finance/projection')) {
    return enJson({
      'currencies': ['MXN', 'USD'],
      'projection': planeacionEnJson(
        dias: int.parse(q['days'] ?? '30'),
        moneda: q['currency'] ?? 'MXN',
        conBache: conBache,
        conAtrasados: conAtrasados,
      ),
    });
  }
  if (ruta.contains('/billing/receivables')) {
    return respuestaDeCuentas(p, cuenta: cuentaPorCobrarEnJson(id: 'c3'));
  }
  return respuestaDeDeudas(p);
}

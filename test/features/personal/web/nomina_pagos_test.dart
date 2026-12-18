// NÓMINA 8C — pagar una nómina cerrada.
//
// Lo que defienden (decisión del dueño, 18-dic-2026): que al pagar uno por uno se vea la cuenta
// COMPLETA para copiarla; que «Ya le pagué» registre ese pago al momento, con todo lo que le
// falta, y la persona baje a «Pagado» con «Deshacer»; que a quien no tiene datos bancarios no se
// le pueda pagar por transferencia; que a quien ya no está se le pida confirmar; que un pago se
// cancele con motivo y quede en su propia pestaña; y que sin permiso de pagar no se ofrezca.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/presentation/nomina_detalle_web.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const _todo = (
  modificar: true,
  cerrar: true,
  corregir: true,
  cancelar: true,
  registrarPago: true,
  corregirPago: true,
  cancelarPago: true,
);
const _soloVer = (
  modificar: false,
  cerrar: false,
  corregir: false,
  cancelar: false,
  registrarPago: false,
  corregirPago: false,
  cancelarPago: false,
);

const _personas = [
  (id: 'emp-11', numero: 11, nombre: 'Ana Rosa Castillo', total: 279000, banco: 'BBVA •••• 0932'),
  (id: 'emp-26', numero: 26, nombre: 'Raúl Sánchez', total: 327000, banco: null),
  (id: 'emp-31', numero: 31, nombre: 'Eduardo Morales', total: 175000, banco: 'Banorte •••• 7718'),
];

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];
  final copiado = <String>[];
  late Map<String, int> pagado;
  late List<Map<String, dynamic>> pagos;
  late int version;
  String? sinBancoSeFue;

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    copiado.clear();
    pagado = {};
    pagos = [];
    version = 6;
    sinBancoSeFue = null;
  });

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Map<String, dynamic> detalle() {
    final todos = _personas.every((x) => (pagado[x.id] ?? 0) >= x.total);

    return {
      'id': 'nom-1',
      'code': 'NOM-000061',
      'version': version,
      'calendarId': 'cal-c',
      'calendarName': 'Campo',
      'frequency': 'semanal',
      'periodStart': '2026-12-07',
      'periodEnd': '2026-12-13',
      'payDate': '2026-12-18',
      'status': todos ? 'pagada' : 'cerrada',
      'closedAt': '2026-12-17T15:00:00Z',
      'closedBy': 'Laura Gómez',
      'lines': [
        for (final x in _personas)
          {
            'employeeId': x.id,
            'number': x.numero,
            'fullName': x.nombre,
            'salaryBasis': 'mensual',
            'payableDays': 7,
            'baseMinor': x.total,
            'dayRateMinor': 0,
            'absences': 0,
            'absenceDeductionMinor': 0,
            'bonusMinor': 0,
            'otherDeductionsMinor': 0,
            'totalMinor': x.total,
            'currency': 'MXN',
            'bonuses': <Object>[],
            'coveredAbsences': <Object>[],
            'paidMinor': pagado[x.id] ?? 0,
            'bankLabel': x.banco,
          },
      ],
      'excluded': <Object>[],
      'totalMinor': _personas.fold(0, (s, x) => s + x.total),
      'currency': 'MXN',
    };
  }

  Map<String, dynamic> pago(String folio, String id, int importe, {String? motivo}) {
    final x = _personas.firstWhere((p) => p.id == id);

    return {
      'id': 'pag-$folio',
      'code': 'PAGN-00000$folio',
      'version': 1,
      'payrollId': 'nom-1',
      'payrollCode': 'NOM-000061',
      'paidOn': '2026-12-18',
      'form': 'transferencia',
      'account': {'id': 'cta-1', 'bankAccountId': 'ban-1', 'name': 'Nómina', 'kind': 'banco'},
      'currency': 'MXN',
      'amountMinor': importe,
      'outflowId': 'egr-$folio',
      'outflowCode': 'EGR-00021$folio',
      'hasReceipt': false,
      'people': [
        {'employeeId': id, 'number': x.numero, 'fullName': x.nombre, 'amountMinor': importe, 'paidTo': x.banco},
      ],
      'createdAt': '2026-12-18T15:41:00Z',
      'createdBy': 'Laura Gómez',
      'cancellation': motivo == null ? null : {'at': '2026-12-18T16:00:00Z', 'by': 'Laura Gómez', 'reason': motivo},
    };
  }

  http.Response responder(http.Request p) {
    final ruta = p.url.path;

    if (p.method == 'GET' && ruta.endsWith('/payroll/payrolls/nom-1')) return enJson(detalle());
    if (p.method == 'GET' && ruta.endsWith('/nom-1/history')) return enJson(<Object>[]);
    if (p.method == 'GET' && ruta.endsWith('/nom-1/payments')) {
      return enJson({
        'payments': [for (final x in pagos) if (x['cancellation'] == null) x],
        'cancelled': [for (final x in pagos) if (x['cancellation'] != null) x],
      });
    }
    if (p.method == 'GET' && ruta.endsWith('/nom-1/accounts-to-pay')) {
      return enJson({
        'today': '2026-12-18',
        'people': [
          {
            'employeeId': 'emp-11',
            'bank': 'BBVA',
            'accountNumber': '1520930932',
            'clabe': '012580015209309321',
            'bankChangedAt': '2025-01-10T15:00:00Z',
            'leftOn': null,
          },
          {
            'employeeId': 'emp-26',
            'bank': null,
            'accountNumber': null,
            'clabe': null,
            'bankChangedAt': null,
            'leftOn': sinBancoSeFue,
          },
          {
            'employeeId': 'emp-31',
            'bank': 'Banorte',
            'accountNumber': '4915663310287718',
            'clabe': null,
            'bankChangedAt': '2025-01-10T15:00:00Z',
            'leftOn': '2026-12-12',
          },
        ],
        'accounts': [
          {
            'id': 'cta-1',
            'version': 3,
            'kind': 'banco',
            'bankAccountId': 'ban-1',
            'name': 'Nómina',
            'bankLabel': 'Santander',
            'lastFour': '0937',
            'currency': 'MXN',
            'status': 'activa',
            'openingMinor': 0,
            'openingOn': '2026-01-01',
            'balanceMinor': 1150000,
          },
        ],
      });
    }
    if (p.method == 'POST' && ruta.endsWith('/nom-1/payments')) {
      final quien = (cuerpo(p)['people'] as List).single as Map<String, dynamic>;
      final id = quien['employeeId'] as String;
      final x = _personas.firstWhere((y) => y.id == id);
      final importe = (quien['amountMinor'] as int?) ?? x.total - (pagado[id] ?? 0);

      pagado[id] = (pagado[id] ?? 0) + importe;
      version++;
      pagos.add(pago('${pagos.length + 1}', id, importe));

      return enJson(pagos.last, 201);
    }
    if (p.method == 'POST' && ruta.endsWith('/cancel') && ruta.contains('/payments/')) {
      final id = ruta.split('/payments/')[1].split('/').first;
      final i = pagos.indexWhere((x) => x['id'] == id);
      final viejo = pagos[i];
      final quien = (viejo['people'] as List).single as Map<String, dynamic>;

      pagado[quien['employeeId'] as String] = 0;
      version++;
      pagos[i] = {
        ...viejo,
        'cancellation': {'at': '2026-12-18T16:00:00Z', 'by': 'Laura Gómez', 'reason': cuerpo(p)['reason']},
      };

      return enJson(pagos[i]);
    }
    if (p.method == 'GET' && ruta.contains('/payments/') && ruta.endsWith('/receipts')) return enJson(<Object>[]);
    if (p.method == 'GET' && ruta.endsWith('/dispersion.pdf')) {
      return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
    }

    return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
  }

  Future<void> montar(WidgetTester tester, {PermisosDeRevision permisos = _todo}) async {
    tester.view.physicalSize = const Size(1600, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (llamada) async {
      if (llamada.method == 'Clipboard.setData') {
        copiado.add((llamada.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final repositorio = PersonalRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return responder(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: NominaDetalleWeb(
              repositorio: repositorio.nomina,
              empresaId: empresaDePrueba,
              nominaId: 'nom-1',
              permisos: permisos,
              guardia: GuardiaDeSalida(),
              alVolver: () {},
              abrir: (ArchivoParaAbrir a) => abiertos.add(a.nombre),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Finder dentro(String llave, Finder que) =>
      find.descendant(of: find.byKey(Key(llave)), matching: que, matchRoot: true);

  testWidgets('cerrada: lo pagado, a quién le falta, la cuenta de cada quien y el PDF', (tester) async {
    await montar(tester);

    expect(dentro('nomina-vidrio-falta', find.text('\$7,810.00')), findsOneWidget);
    expect(dentro('nomina-personas-pagadas', find.text('0 de 3 personas pagadas')), findsOneWidget);
    expect(dentro('nomina-cuenta-26', find.text('Sin datos bancarios')), findsOneWidget);
    expect(dentro('nomina-cuenta-11', find.text('BBVA •••• 0932')), findsOneWidget);
    expect(find.byKey(const Key('nomina-aviso-sin-banco')), findsOneWidget);
    expect(find.byKey(const Key('nomina-cancelar')), findsOneWidget, reason: 'Sin pagos todavía se puede cancelar.');

    await tocar(tester, 'nomina-dispersion');
    expect(abiertos, ['dispersion-NOM-000061.pdf']);
  });

  testWidgets('uno por uno: cuenta completa para copiar, «Ya le pagué» y baja a pagado', (tester) async {
    await montar(tester);
    await tocar(tester, 'nomina-pagar');

    expect(con('GET', '/accounts-to-pay'), hasLength(1));
    expect(dentro('uno-por-uno-11-cuenta', find.text('1520930932')), findsOneWidget);
    expect(dentro('uno-por-uno-31-cuenta', find.text('4915 6633 1028 7718')), findsOneWidget);

    await tocar(tester, 'uno-por-uno-11-clabe-copiar');
    await tocar(tester, 'uno-por-uno-11-copiar-importe');
    expect(copiado, ['012580015209309321', '2790.00']);

    await tocar(tester, 'uno-por-uno-11-pagado');

    final mandado = cuerpo(con('POST', '/nom-1/payments').single);
    expect(mandado['version'], 6);
    expect(mandado['form'], 'transferencia');
    expect(mandado['accountId'], 'cta-1');
    expect(mandado['paidOn'], '2026-12-18');
    expect(mandado['people'], [
      {'employeeId': 'emp-11'},
    ], reason: 'Sin importe: todo lo que le falta, y nunca más.');

    expect(find.byKey(const Key('uno-por-uno-11-listo')), findsOneWidget);
    expect(find.textContaining('PAGN-000001'), findsOneWidget);
    expect(find.byKey(const Key('uno-por-uno-11-deshacer')), findsOneWidget);
    expect(dentro('uno-por-uno-avance', find.text('1 de 3')), findsOneWidget);
    expect(dentro('uno-por-uno-le-queda', find.text('\$8,710.00')), findsOneWidget);

    await tocar(tester, 'uno-por-uno-terminar');
    expect(dentro('nomina-personas-pagadas', find.text('1 de 3 personas pagadas')), findsOneWidget);
    expect(find.byKey(const Key('nomina-cancelar')), findsNothing, reason: 'Con un pago ya no se cancela la nómina.');
  });

  testWidgets('sin datos bancarios no hay transferencia; en efectivo sí', (tester) async {
    await montar(tester);
    await tocar(tester, 'nomina-pagar');

    expect(find.byKey(const Key('uno-por-uno-26-pagado')), findsNothing);
    expect(find.textContaining('por transferencia no se puede'), findsOneWidget);

    await tocar(tester, 'uno-por-uno-forma-efectivo');
    expect(find.byKey(const Key('uno-por-uno-26-pagado')), findsOneWidget);
  });

  testWidgets('sin datos bancarios y ya no está: también avisa, y en efectivo se le puede pagar una parte', (tester) async {
    sinBancoSeFue = '2026-12-15';
    await montar(tester);
    await tocar(tester, 'nomina-pagar');

    expect(find.byKey(const Key('uno-por-uno-26-baja')), findsOneWidget);
    expect(find.byKey(const Key('uno-por-uno-26-parte')), findsNothing);

    await tocar(tester, 'uno-por-uno-forma-efectivo');
    expect(find.byKey(const Key('uno-por-uno-26-parte')), findsOneWidget);
    expect(find.byKey(const Key('uno-por-uno-26-baja')), findsOneWidget);
  });

  testWidgets('a quien ya no está se le pide confirmar antes de registrarlo', (tester) async {
    await montar(tester);
    await tocar(tester, 'nomina-pagar');

    expect(find.byKey(const Key('uno-por-uno-31-baja')), findsOneWidget);

    await tocar(tester, 'uno-por-uno-31-pagado');
    expect(find.text('Eduardo Morales ya no está'), findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(con('POST', '/nom-1/payments'), isEmpty);

    await tocar(tester, 'uno-por-uno-31-pagado');
    await tester.tap(find.text('Sí, ya le pagué'));
    await tester.pumpAndSettle();
    expect(con('POST', '/nom-1/payments'), hasLength(1));
    expect(find.byKey(const Key('uno-por-uno-31-listo')), findsOneWidget);
  });

  testWidgets('«Deshacer» cancela ese pago y la persona vuelve a lo que falta', (tester) async {
    await montar(tester);
    await tocar(tester, 'nomina-pagar');
    await tocar(tester, 'uno-por-uno-11-pagado');
    await tocar(tester, 'uno-por-uno-11-deshacer');
    await tester.tap(find.text('Deshacer el pago'));
    await tester.pumpAndSettle();

    final cancelado = cuerpo(con('POST', '/payments/pag-1/cancel').single);
    expect(cancelado['version'], 1);
    expect(cancelado['reason'], isNotEmpty);
    expect(find.byKey(const Key('uno-por-uno-11-pagado')), findsOneWidget);
  });

  testWidgets('un pago se ve en su pestaña y se cancela con motivo, sin borrarse', (tester) async {
    pagado['emp-11'] = 279000;
    pagos.add(pago('1', 'emp-11', 279000));
    await montar(tester);

    await tocar(tester, 'nomina-pestana-pagos');
    await tocar(tester, 'nomina-pago-folio-PAGN-000001');
    expect(find.text('Lo que cubre'), findsOneWidget);

    await tocar(tester, 'pago-cancelar');
    await tocar(tester, 'cancelar-pago-guardar');
    expect(find.text('Escribe por qué.'), findsOneWidget);
    expect(con('POST', '/cancel'), isEmpty);

    await escribirEnClave(tester, const Key('cancelar-pago-motivo'), 'Se pagó a la cuenta equivocada');
    await tester.pumpAndSettle();
    await tocar(tester, 'cancelar-pago-guardar');
    expect(cuerpo(con('POST', '/payments/pag-1/cancel').single)['reason'], 'Se pagó a la cuenta equivocada');

    await tocar(tester, 'pago-cerrar');
    await tocar(tester, 'nomina-pestana-canceladas');
    expect(find.text('Se pagó a la cuenta equivocada'), findsOneWidget);
  });

  testWidgets('sin permiso de pagar no se ofrece pagar ni la dispersión', (tester) async {
    await montar(tester, permisos: _soloVer);

    expect(find.byKey(const Key('nomina-pagar')), findsNothing);
    expect(find.byKey(const Key('nomina-dispersion')), findsNothing);
    expect(find.byKey(const Key('nomina-recibos')), findsOneWidget, reason: 'Los recibos son de ver.');
    expect(con('GET', '/accounts-to-pay'), isEmpty, reason: 'Las cuentas completas ni se piden.');
  });
}

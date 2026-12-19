// NÓMINA 8D — préstamos y descuentos al personal: la lista, registrar con su vista previa, el
// detalle y, en la nómina, lo que se decide cuando a un pago no le alcanza.
//
// Lo que defienden: que lo cancelado vaya en su propia pestaña, que quien ya no está tenga su
// aviso, que cada botón aparezca sólo con su permiso, que el plan lo calcule el motor (la vista
// previa) con lo que se capturó, que registrar mande sólo lo de su clase, y que en el renglón de
// la nómina lo decidido se mande como `deductions`.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/modelos/descuento.dart';
import 'package:riseg_one/features/personal/web/presentation/descuento_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/descuentos_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/nomina_detalle_web.dart';
import 'package:riseg_one/features/personal/web/presentation/piezas_de_descuento.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'personal_de_prueba.dart';

const PermisosDeDescuentos _todo = (registrar: true, corregir: true, cancelar: true);

Map<String, dynamic> _enLista({
  String id = 'des-4',
  String folio = 'PRE-000004',
  String clase = 'prestamo',
  String? categoria,
  String? concepto,
  String estado = 'activo',
  String? seFue,
  int importe = 200000,
  int cobrado = 100000,
  int saldo = 100000,
}) => {
  'id': id,
  'code': folio,
  'employeeId': carlosId,
  'employeeNumber': 8,
  'fullName': 'José Luis Martínez Pérez',
  'kind': clase,
  'category': categoria,
  'concept': concepto,
  'deliveredOn': '2026-12-10',
  'amountMinor': importe,
  'collectedMinor': cobrado,
  'balanceMinor': saldo,
  'paidCount': 2,
  'count': 4,
  'next': {'amountMinor': 50000, 'on': '2026-12-31', 'payrollCode': 'NOM-000062', 'payrollStatus': 'borrador'},
  'status': estado,
  'employeeLeftOn': seFue,
  'currency': 'MXN',
};

Map<String, dynamic> _listaEnJson(String estado) => {
  'summary': {
    'currency': 'MXN',
    'balanceMinor': 795000,
    'count': 5,
    'people': 5,
    'loansMinor': 400000,
    'loans': 2,
    'nextPayrollMinor': 200000,
    'nextPayrollCode': 'NOM-000062',
    'nextPayDate': '2026-12-31',
    'leftMinor': 120000,
    'leftPeople': 1,
    'active': 5,
    'settled': 6,
    'cancelled': 1,
  },
  'items': [
    if (estado == 'cancelado')
      _enLista(id: 'des-9', folio: 'PRE-000009', estado: 'cancelado', saldo: 0)
    else ...[
      _enLista(),
      _enLista(
        id: 'des-6',
        folio: 'DES-000006',
        clase: 'cobro',
        categoria: 'equipo',
        concepto: 'Radio extraviado',
        seFue: '2026-12-19',
        importe: 180000,
        cobrado: 60000,
        saldo: 120000,
      ),
    ],
  ],
  'left': [
    _enLista(
      id: 'des-6',
      folio: 'DES-000006',
      clase: 'cobro',
      categoria: 'equipo',
      concepto: 'Radio extraviado',
      seFue: '2026-12-19',
      importe: 180000,
      cobrado: 60000,
      saldo: 120000,
    ),
  ],
};

Map<String, dynamic> _pago(int n, String estado, {String? nomina, String? estadoNomina, required String dia}) => {
  'id': 'pp-$n',
  'number': n,
  'of': 4,
  'amountMinor': 50000,
  'status': estado,
  'on': dia,
  'estimated': nomina == null,
  'payrollId': nomina == null ? null : 'nom-$n',
  'payrollCode': nomina,
  'payrollStatus': estadoNomina,
  'chargedMinor': estado == 'por_cobrar' ? 0 : 50000,
  'toDecide': false,
  'origin': 'plan',
  'cancelReason': null,
};

Map<String, dynamic> _detalleEnJson({String id = 'des-4', String estado = 'activo'}) => {
  'id': id,
  'code': 'PRE-000004',
  'version': 3,
  'employeeId': carlosId,
  'employeeNumber': 8,
  'fullName': 'José Luis Martínez Pérez',
  'kind': 'prestamo',
  'category': null,
  'concept': null,
  'amountMinor': 200000,
  'currency': 'MXN',
  'deliveredOn': '2026-12-10',
  'startsOn': '2026-12-17',
  'form': 'transferencia',
  'account': {'id': 'ban-1', 'name': 'Operaciones'},
  'outflow': {'id': 'egr-209', 'code': 'EGR-000209', 'accountName': 'Operaciones', 'cancelled': false},
  'status': estado,
  'collectedMinor': 100000,
  'paidByPayrollMinor': 100000,
  'paidByPaymentsMinor': 0,
  'balanceMinor': estado == 'cancelado' ? 0 : 100000,
  'inPayrollMinor': 50000,
  'committedMinor': 0,
  'pendingMinor': estado == 'cancelado' ? 0 : 100000,
  'paidCount': 2,
  'count': 4,
  'endsOn': '2027-01-07',
  'calendarName': 'Semanal de campo',
  'calendarFrequency': 'semanal',
  'employeeLeftOn': null,
  'plan': [
    _pago(1, 'cobrado', nomina: 'NOM-000060', estadoNomina: 'pagada', dia: '2026-12-17'),
    _pago(2, 'cobrado', nomina: 'NOM-000061', estadoNomina: 'pagada', dia: '2026-12-24'),
    _pago(3, 'en_la_nomina', nomina: 'NOM-000062', estadoNomina: 'borrador', dia: '2026-12-31'),
    _pago(4, 'por_cobrar', dia: '2027-01-07'),
  ],
  'payments': <Object>[],
  'createdAt': '2026-12-10T15:12:00Z',
  'createdBy': 'Laura Gómez',
  'cancellation': estado == 'cancelado'
      ? {'at': '2026-12-20T10:00:00Z', 'by': 'Laura Gómez', 'reason': 'Se registró dos veces'}
      : null,
};

Map<String, dynamic> _opciones() => {
  'employees': [
    {'id': carlosId, 'number': 17, 'fullName': 'Carlos Fernando Ríos Lugo'},
  ],
  'accounts': [
    {
      'id': 'ban-1',
      'version': 1,
      'kind': 'banco',
      'name': 'Operaciones',
      'currency': 'MXN',
      'status': 'activa',
      'balanceMinor': 1820000,
    },
  ],
};

Map<String, dynamic> _planPropuesto(int pagos, int importe) => {
  'amountMinor': importe,
  'plan': [
    for (var i = 1; i <= pagos; i++)
      {
        'id': '',
        'number': i,
        'of': pagos,
        'amountMinor': importe ~/ pagos,
        'status': 'por_cobrar',
        'on': const DiaDeNegocio(2026, 12, 31).masDias(7 * (i - 1)).enTexto,
        'estimated': i > 1,
        'payrollCode': i == 1 ? 'NOM-000062' : null,
        'payrollStatus': i == 1 ? 'borrador' : null,
        'chargedMinor': 0,
        'toDecide': false,
        'origin': 'plan',
      },
  ],
  'starts': [
    {'payDate': '2026-12-31', 'payrollCode': 'NOM-000062', 'payrollStatus': 'borrador'},
    {'payDate': '2027-01-07'},
  ],
  'calendarName': 'Semanal de campo',
  'calendarFrequency': 'semanal',
  'periodPayMinor': 295000,
  'currency': 'MXN',
};

http.Response? _respuestaDe8D(http.Request p) {
  final ruta = p.url.path;
  final q = p.url.queryParameters;

  // Las personas, de las opciones de tiempos extra; las cuentas, de la ruta propia de descuentos.
  if (p.method == 'GET' && ruta.endsWith('/overtime/options')) {
    return enJson({'employees': _opciones()['employees'], 'accounts': <Object>[]});
  }
  if (p.method == 'GET' && ruta.endsWith('/deductions/accounts')) return enJson(_opciones()['accounts']);
  if (!ruta.contains('/deductions')) return null;

  if (p.method == 'GET' && ruta.endsWith('/deductions/preview')) {
    return enJson(_planPropuesto(int.parse(q['installments']!), int.parse(q['amountMinor']!)));
  }
  if (p.method == 'GET' && ruta.endsWith('/deductions')) return enJson(_listaEnJson(q['status'] ?? 'activo'));
  if (p.method == 'GET' && ruta.endsWith('/deductions/des-4')) return enJson(_detalleEnJson());
  if (p.method == 'GET' && ruta.endsWith('/deductions/des-9')) {
    return enJson(_detalleEnJson(id: 'des-9', estado: 'cancelado'));
  }
  if (p.method == 'GET' && ruta.endsWith('/history')) {
    return enJson([
      {'kind': 'registrado', 'at': '2026-12-10T15:12:00Z', 'by': 'Laura Gómez', 'reason': null, 'changes': <String>[]},
    ]);
  }
  if (p.method == 'POST' && ruta.endsWith('/deductions')) return enJson({..._detalleEnJson(), 'id': 'des-new'}, 201);

  return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
}

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];

  setUp(() {
    pedidos.clear();
    abiertos.clear();
  });

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Future<void> montar(
    WidgetTester tester,
    Widget Function(PersonalRepositorioHttp r) pantalla, {
    http.Response? Function(http.Request p)? responde,
  }) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = PersonalRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return responde?.call(p) ?? _respuestaDe8D(p) ?? respuestaDePersonal(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: pantalla(repositorio),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget lista(PersonalRepositorioHttp r, {PermisosDeDescuentos permisos = _todo}) => DescuentosWebScreen(
    repositorio: r.descuentos,
    empresaId: empresaDePrueba,
    permisos: permisos,
    guardia: GuardiaDeSalida(),
    alAbrir: (id) => abiertos.add('abrir $id'),
  );

  Widget detalle(PersonalRepositorioHttp r, {String id = 'des-4', PermisosDeDescuentos permisos = _todo}) =>
      DescuentoWebScreen(
        repositorio: r.descuentos,
        empresaId: empresaDePrueba,
        descuentoId: id,
        permisos: permisos,
        guardia: GuardiaDeSalida(),
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        alVerExpediente: (id) => abiertos.add('expediente $id'),
        alAbrirEgreso: (id) => abiertos.add('egreso $id'),
      );

  Future<void> elegir<T>(WidgetTester tester, String llave, T valor) async {
    tester.widget<RisegSelect<T>>(find.byKey(Key(llave))).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await escribirEnClave(tester, Key(llave), texto);
    // La vista previa espera un momento después de la última tecla.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  Finder dentroDe(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  // =========================================================================
  group('la lista', () {
    testWidgets('lo que te deben, el aviso de quien ya no está y los cancelados aparte', (tester) async {
      await montar(tester, (r) => lista(r));

      expect(dentroDe('descuentos-por-cobrar', '\$7,950.00'), findsOneWidget);
      expect(dentroDe('descuentos-por-cobrar', '5 descuentos · 5 personas'), findsOneWidget);
      expect(dentroDe('descuentos-prestamos', '\$4,000.00'), findsOneWidget);
      expect(dentroDe('descuentos-proxima', '\$2,000.00'), findsOneWidget);
      expect(dentroDe('descuentos-ya-no-esta', '\$1,200.00'), findsOneWidget);

      expect(find.text('Activos (5)'), findsOneWidget);
      expect(find.text('Liquidados (6)'), findsOneWidget);
      expect(find.text('Cancelados (1)'), findsOneWidget);

      expect(find.byKey(const Key('descuentos-ya-no-esta-des-6')), findsOneWidget);
      expect(find.textContaining('ya no está y debe \$1,200.00'), findsOneWidget);
      // Ronda 8D: lo que todavía se le cobra en su última nómina se dice, y no queda «—» en la lista.
      expect(find.textContaining('\$500.00 se le cobran en su última nómina, NOM-000062.'), findsOneWidget);
      expect(dentroDe('descuentos-estado-DES-000006', 'Ya no está'), findsOneWidget);
      expect(dentroDe('descuentos-estado-PRE-000004', 'Activo'), findsOneWidget);
      expect(find.byKey(const Key('descuentos-registrar')), findsOneWidget);

      await tester.tap(find.text('Ver DES-000006'));
      await tester.pumpAndSettle();
      expect(abiertos, ['abrir des-6']);

      // LO CANCELADO VA EN SU PROPIA PESTAÑA.
      await tocar(tester, 'descuentos-cancelado');
      expect(con('GET', '/deductions').last.url.queryParameters['status'], 'cancelado');
      expect(find.text('PRE-000009'), findsOneWidget);
      expect(find.text('PRE-000004'), findsNothing);
    });

    testWidgets('sin el permiso de registrar no hay botón', (tester) async {
      await montar(tester, (r) => lista(r, permisos: sinPermisosDeDescuentos));

      expect(find.byKey(const Key('descuentos-portada')), findsOneWidget);
      expect(find.byKey(const Key('descuentos-registrar')), findsNothing);
    });
  });

  // =========================================================================
  group('registrar', () {
    testWidgets('un préstamo: la vista previa la calcula el motor y se manda sólo lo suyo', (tester) async {
      await montar(tester, (r) => lista(r));
      await tocar(tester, 'descuentos-registrar');

      expect(find.text('¿Qué le registras?'), findsOneWidget);

      await elegir(tester, 'descuento-persona', carlosId);
      await escribir(tester, 'descuento-importe', '3000');
      await escribir(tester, 'descuento-pagos', '4');

      final previa = con('GET', '/deductions/preview').last.url.queryParameters;
      expect(previa['employeeId'], carlosId);
      expect(previa['amountMinor'], '300000');
      expect(previa['installments'], '4');
      expect(previa.containsKey('startsOn'), isFalse, reason: 'Sin elegir, desde su siguiente nómina.');
      expect(dentroDe('descuento-se-le-cobra', '4 pagos de \$750.00'), findsOneWidget);
      expect(find.textContaining('NOM-000062'), findsWidgets);

      // SIN CUENTA NO SE REGISTRA.
      await tocar(tester, 'descuento-guardar');
      expect(con('POST', '/deductions'), isEmpty);
      expect(find.text('Elige de qué cuenta sale.'), findsOneWidget);

      await elegir(tester, 'descuento-cuenta', 'ban-1');
      await tocar(tester, 'descuento-guardar');

      final mandado = cuerpo(con('POST', '/deductions').single);
      expect(mandado['employeeId'], carlosId);
      expect(mandado['kind'], 'prestamo');
      expect(mandado['amountMinor'], 300000);
      expect(mandado['accountId'], 'ban-1');
      expect(mandado['form'], 'transferencia');
      expect(mandado['installments'], 4);
      expect(mandado['deliveredOn'], DiaDeNegocio.hoy().enTexto);
      expect(mandado.containsKey('category'), isFalse);
      expect(mandado.containsKey('startsOn'), isFalse);
      expect(abiertos, ['abrir des-new']);
    });

    testWidgets('un cobro pide qué se le cobra y no manda cuenta', (tester) async {
      await montar(tester, (r) => lista(r));
      await tocar(tester, 'descuentos-registrar');

      await tocar(tester, 'descuento-clase-cobro');
      expect(find.byKey(const Key('descuento-cuenta')), findsNothing);

      await elegir(tester, 'descuento-persona', carlosId);
      await escribir(tester, 'descuento-importe', '1050');
      await tocar(tester, 'descuento-de-una-vez');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      await tocar(tester, 'descuento-guardar');
      expect(find.text('Elige qué se le cobra.'), findsOneWidget);
      expect(find.text('Escribe qué se le entregó o qué se dañó.'), findsOneWidget);

      await tocar(tester, 'descuento-categoria-uniforme');
      await escribirEnClave(tester, const Key('descuento-concepto'), '2 camisas y un pantalón');
      await tocar(tester, 'descuento-guardar');

      final mandado = cuerpo(con('POST', '/deductions').single);
      expect(mandado['kind'], 'cobro');
      expect(mandado['category'], 'uniforme');
      expect(mandado['concept'], '2 camisas y un pantalón');
      expect(mandado['installments'], 1);
      expect(mandado.containsKey('accountId'), isFalse);
      expect(mandado.containsKey('form'), isFalse);
    });
  });

  // =========================================================================
  group('el detalle', () {
    testWidgets('con todos los permisos: sus cuatro botones, sus vidrios y su plan', (tester) async {
      await montar(tester, (r) => detalle(r));

      for (final llave in ['descuento-abonar', 'descuento-reprogramar', 'descuento-corregir', 'descuento-cancelar']) {
        expect(find.byKey(Key(llave)), findsOneWidget, reason: llave);
      }
      expect(find.textContaining('\$1,000.00'), findsWidgets);
      expect(find.byKey(const Key('descuento-se-le-entrego')), findsOneWidget);
      expect(find.byKey(const Key('descuento-en-la-nomina')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('descuento-plan')), matching: find.textContaining('NOM-000062')), findsWidgets);
      expect(find.descendant(of: find.byKey(const Key('descuento-plan')), matching: find.text('Por cobrar')), findsOneWidget);

      await tocar(tester, 'descuento-egreso-egr-209');
      expect(abiertos, ['egreso egr-209']);
    });

    testWidgets('sin permisos no hay botones, y un cancelado ya sólo se consulta', (tester) async {
      await montar(tester, (r) => detalle(r, permisos: sinPermisosDeDescuentos));

      for (final llave in ['descuento-abonar', 'descuento-reprogramar', 'descuento-corregir', 'descuento-cancelar']) {
        expect(find.byKey(Key(llave)), findsNothing, reason: llave);
      }
    });

    testWidgets('un cancelado no tiene botones aunque se tengan los permisos', (tester) async {
      await montar(tester, (r) => detalle(r, id: 'des-9'));

      expect(find.byKey(const Key('descuento-cancelado')), findsOneWidget);
      for (final llave in ['descuento-abonar', 'descuento-reprogramar', 'descuento-corregir', 'descuento-cancelar']) {
        expect(find.byKey(Key(llave)), findsNothing, reason: llave);
      }
    });

    testWidgets('reprogramar pide el motivo y manda los pagos', (tester) async {
      await montar(tester, (r) => detalle(r));
      await tocar(tester, 'descuento-reprogramar');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('¿Cómo se le cobra lo que falta?'), findsOneWidget);
      final previa = con('GET', '/deductions/preview').last.url.queryParameters;
      expect(previa['amountMinor'], '100000', reason: 'Lo que falta se reparte de nuevo.');
      expect(previa['installments'], '2', reason: 'Empieza con los pagos que le quedan.');

      await escribir(tester, 'reprogramar-pagos', '8');
      await tocar(tester, 'reprogramar-guardar');
      expect(con('POST', '/reschedule'), isEmpty, reason: 'Sin motivo no se reprograma.');
    });
  });

  // =========================================================================
  group('en la nómina', () {
    Map<String, dynamic> renglon({bool porDecidir = true, String? decision, int? parte}) => {
      'employeeId': 'emp-26',
      'number': 26,
      'fullName': 'Raúl Sánchez Ortiz',
      'salaryBasis': 'mensual',
      'payableDays': 7,
      'workedDays': 7,
      'baseMinor': 327000,
      'dayRateMinor': 46714,
      'oneAbsenceMinor': 46714,
      'dailyRateMinor': null,
      'absences': 6,
      'absenceDeductionMinor': 280286,
      'bonusMinor': 0,
      'otherPaymentsMinor': 0,
      'otherDeductionsMinor': 0,
      'totalMinor': porDecidir ? 46714 : 26714,
      'scheduledDeductionsMinor': porDecidir ? 0 : 20000,
      'currency': 'MXN',
      'bonuses': <Object>[],
      'coveredAbsences': <Object>[],
      'adjustments': <Object>[],
      'deductions': [
        {
          'installmentId': 'pp-81',
          'deductionId': 'des-8',
          'deductionCode': 'DES-000008',
          'kind': 'cobro',
          'category': 'herramienta',
          'concept': 'Desbrozadora dañada',
          'number': 1,
          'of': 4,
          'installmentMinor': 60000,
          'balanceMinor': 240000,
          'decision': decision,
          'partMinor': parte,
          'reason': null,
          'chargedMinor': porDecidir ? 0 : 20000,
          'deferredMinor': porDecidir ? 0 : 40000,
          'toDecide': porDecidir,
        },
      ],
    };

    Map<String, dynamic> nomina({bool porDecidir = true}) => {
      'id': 'nom-62',
      'code': 'NOM-000062',
      'version': 4,
      'calendarId': 'cal-s',
      'calendarName': 'Semanal de campo',
      'frequency': 'semanal',
      'periodStart': '2026-12-21',
      'periodEnd': '2026-12-27',
      'payDate': '2026-12-31',
      'status': 'borrador',
      'lines': [renglon(porDecidir: porDecidir)],
      'excluded': <Object>[],
      'totalMinor': 46714,
      'currency': 'MXN',
      'createdAt': '2026-12-21T15:00:00Z',
      'createdBy': 'Laura Gómez',
    };

    http.Response? responde(http.Request p) {
      final ruta = p.url.path;

      if (p.method == 'GET' && ruta.endsWith('/payroll/payrolls/nom-62')) return enJson(nomina());
      if (p.method == 'GET' && ruta.endsWith('/nom-62/history')) return enJson(<Object>[]);
      if (p.method == 'POST' && ruta.endsWith('/lines/emp-26/preview')) {
        final decidido = (jsonDecode(p.body) as Map<String, dynamic>)['deductions'] as List?;
        return enJson(
          decidido == null || decidido.isEmpty
              ? renglon()
              : renglon(porDecidir: false, decision: 'parte', parte: 20000),
        );
      }
      if (p.method == 'POST' && ruta.endsWith('/lines/emp-26')) return enJson(nomina(porDecidir: false));

      return null;
    }

    Widget pantalla(PersonalRepositorioHttp r) => Scaffold(
      body: SingleChildScrollView(
        child: NominaDetalleWeb(
          repositorio: r.nomina,
          empresaId: empresaDePrueba,
          nominaId: 'nom-62',
          permisos: const (
            modificar: true,
            cerrar: true,
            corregir: true,
            cancelar: true,
            registrarPago: true,
            corregirPago: true,
            cancelarPago: true,
          ),
          guardia: GuardiaDeSalida(),
          alVolver: () {},
          alConocerElNombre: (_, _) {},
        ),
      ),
    );

    testWidgets('si no le alcanza, se dice en la lista y se decide en su renglón', (tester) async {
      await montar(tester, pantalla, responde: responde);

      expect(find.byKey(const Key('nomina-aviso-descuentos')), findsOneWidget);
      expect(dentroDe('nomina-descuentos-26', 'por decidir'), findsOneWidget);
      expect(dentroDe('nomina-estado-26', 'Por decidir'), findsOneWidget);

      await tocar(tester, 'nomina-renglon-26');
      expect(find.byKey(const Key('renglon-descuentos')), findsOneWidget);
      expect(find.byKey(const Key('renglon-cobro-0-aviso')), findsOneWidget);
      expect(find.text('Cobrar lo que alcance: \$467.14'), findsOneWidget);
      expect(dentroDe('renglon-le-toca', 'por decidir'), findsOneWidget);

      await tocar(tester, 'renglon-cobro-0-parte');
      await escribir(tester, 'renglon-cobro-0-cuanto', '200');
      await escribirEnClave(tester, const Key('renglon-cobro-0-porque'), 'Estuvo incapacitado');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tocar(tester, 'renglon-guardar');

      final mandado = cuerpo(con('POST', '/lines/emp-26').single);
      expect(mandado['deductions'], [
        {'installmentId': 'pp-81', 'decision': 'parte', 'amountMinor': 20000, 'reason': 'Estuvo incapacitado'},
      ]);
    });

    testWidgets('cerrar no se activa si a un pago no le alcanza', (tester) async {
      await montar(tester, pantalla, responde: responde);

      await tocar(tester, 'nomina-cerrar');
      expect(find.byKey(const Key('cerrar-descuentos')), findsOneWidget);
      expect(find.textContaining('Decide qué se cobra en su renglón: Raúl Sánchez Ortiz'), findsOneWidget);
      final boton = tester.widget<RisegButton>(find.byKey(const Key('cerrar-guardar')));
      expect(boton.onPressed, isNull);
    });
  });

  // =========================================================================
  group('lo que se manda', () {
    test('al dar de baja, cada decisión con lo suyo', () {
      expect(
        saldoEnLaBajaEnJson((
          descuentoId: 'des-6',
          decision: DecisionEnLaBaja.cobrarParte,
          importeMenores: 50000,
          motivo: 'no va',
        )),
        {'deductionId': 'des-6', 'action': 'cobrar_parte', 'amountMinor': 50000},
      );
      expect(
        saldoEnLaBajaEnJson((
          descuentoId: 'des-6',
          decision: DecisionEnLaBaja.perdonar,
          importeMenores: 50000,
          motivo: ' Falleció su papá ',
        )),
        {'deductionId': 'des-6', 'action': 'perdonar', 'reason': 'Falleció su papá'},
      );
    });
  });
}

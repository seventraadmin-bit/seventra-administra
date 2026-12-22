// FINANZAS 3 — RESUMEN Y PLANEACIÓN: «¿cómo estoy hoy?» y «¿me va a alcanzar?».
//
// Lo que defienden: que los avisos salgan de los números y nada más (negativo, deudas y cobros
// atrasados), que el mes se pueda cambiar, que la planeación diga cuándo te quedarías en
// negativo y por qué, que cambiar el plazo vuelva a preguntar, que lo atrasado lleve a su acto
// sólo con el permiso, y que la nómina diga honestamente por qué todavía no aparece.
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/finanzas/web/datos/cuentas_por_cobrar_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/finanzas_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/planeacion.dart';
import 'package:riseg_one/features/finanzas/web/presentation/planeacion_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/resumen_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'planeacion_de_prueba.dart';

void main() {
  final pedidos = <http.Request>[];
  final idos = <String>[];

  setUp(() {
    pedidos.clear();
    idos.clear();
  });

  Future<void> montar(
    WidgetTester tester,
    Widget Function(ApiClientAutenticado api) pantalla, {
    bool conBache = true,
    bool conAtrasados = true,
    bool cobra = true,
  }) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return respuestaDePlaneacion(
        p,
        conBache: conBache,
        conAtrasados: conAtrasados,
        cobra: cobra,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: pantalla(api),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    await tester.ensureVisible(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
  }

  Finder dentro(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.textContaining(texto));

  Iterable<http.Request> pedidosA(String fin) =>
      pedidos.where((p) => p.method == 'GET' && p.url.path.endsWith(fin));

  Future<void> elResumen(
    WidgetTester tester, {
    bool conBache = true,
    bool conAtrasados = true,
    bool cobra = true,
  }) =>
      montar(
        tester,
        (api) => ResumenWebScreen(
          repositorio: FinanzasRepositorioHttp(api),
          empresaId: empresaDePrueba,
          alVerPlaneacion: () => idos.add('planeacion'),
          alVerCuentas: () => idos.add('cuentas'),
          alAbrirCuenta: (id) => idos.add('cuenta/$id'),
          alVerCategorias: () => idos.add('categorias'),
          alVerDeudas: () => idos.add('deudas'),
          alAbrirDeuda: (id) => idos.add('deuda/$id'),
          alAbrirCobro: (id) => idos.add('cobro/$id'),
        ),
        conBache: conBache,
        conAtrasados: conAtrasados,
        cobra: cobra,
      );

  Future<void> laPlaneacion(
    WidgetTester tester, {
    bool puedePrometer = true,
    bool puedePagar = true,
    bool conBache = true,
  }) => montar(
    tester,
    (api) => PlaneacionWebScreen(
      repositorio: FinanzasRepositorioHttp(api),
      cuentasPorCobrar: CuentasPorCobrarRepositorioHttp(api),
      empresaId: empresaDePrueba,
      puedePrometer: puedePrometer,
      puedePagarDeudas: puedePagar,
      guardia: GuardiaDeSalida(),
      alAbrirCobro: (id) => idos.add('cobro/$id'),
      alAbrirDeuda: (id) => idos.add('deuda/$id'),
    ),
    conBache: conBache,
  );

  // =========================================================================
  group('el resumen', () {
    testWidgets('dice cuánto tienes, te deben y debes, y con cuánto quedarías', (tester) async {
      await elResumen(tester);

      expect(dentro('resumen-portada', r'$30,000.00'), findsWidgets);
      expect(dentro('resumen-te-deben', r'$72,000.00'), findsOneWidget);
      expect(dentro('resumen-debes', r'$131,850.00'), findsOneWidget);
      expect(dentro('resumen-quedarias', r'$40,000.00'), findsOneWidget);
      expect(pedidosA('/finance/overview'), hasLength(1));
      // Pasa por −$20,000.00 y termina en $40,000.00: el punto bajo se dice.
      expect(dentro('resumen-quedarias', 'antes pasas por −\$20,000.00'), findsOneWidget);
    });

    // RONDA 17-DIC: si lo más bajo es con lo que terminas, no se repite el número.
    testWidgets('si terminas en lo más bajo, dice desde cuándo', (tester) async {
      await elResumen(tester, cobra: false);

      expect(dentro('resumen-quedarias', '−\$20,000.00'), findsOneWidget);
      expect(dentro('resumen-quedarias', 'en negativo desde el 20 de diciembre'), findsOneWidget);
      expect(dentro('resumen-quedarias', 'antes pasas por'), findsNothing);
    });

    testWidgets('avisa del negativo, de la deuda y del cobro atrasados', (tester) async {
      await elResumen(tester);

      expect(dentro('resumen-aviso-negativo', 'negativo el'), findsOneWidget);
      expect(dentro('resumen-aviso-negativo', '−\$20,000.00'), findsWidgets);
      expect(dentro('resumen-aviso-deudas', '1 pago atrasado'), findsOneWidget);
      expect(
        dentro('resumen-aviso-cobros', '1 cobro atrasado sin promesa de pago'),
        findsOneWidget,
      );

      await tester.tap(dentro('resumen-aviso-deudas', 'Registrar pago'));
      await tester.pumpAndSettle();
      await tester.tap(dentro('resumen-aviso-cobros', 'Poner promesa'));
      await tester.pumpAndSettle();

      expect(idos, ['deuda/d1', 'planeacion']);
    });

    testWidgets('sin problemas no inventa avisos', (tester) async {
      await elResumen(tester, conBache: false, conAtrasados: false);

      expect(find.byKey(const Key('resumen-aviso-negativo')), findsNothing);
      expect(find.byKey(const Key('resumen-aviso-deudas')), findsNothing);
      expect(find.byKey(const Key('resumen-aviso-cobros')), findsNothing);
    });

    testWidgets('el mes cuenta lo que entró, en qué se fue y cómo se pagó', (tester) async {
      await elResumen(tester);

      expect(dentro('resumen-entro', r'$90,000.00'), findsOneWidget);
      expect(dentro('resumen-gastaste', r'$39,500.00'), findsOneWidget);
      expect(dentro('resumen-te-quedo', r'$50,500.00'), findsOneWidget);
      expect(dentro('resumen-de-cuentas', r'$16,000.00'), findsOneWidget);
      expect(dentro('resumen-con-tarjeta', r'$23,500.00'), findsOneWidget);
      expect(dentro('resumen-bajaste', r'$50,000.00'), findsWidgets);
      expect(dentro('resumen-el-mes', 'Renta'), findsWidgets);
      expect(dentro('resumen-el-mes', 'Intereses'), findsWidgets);
    });

    testWidgets('el mes anterior vuelve a preguntar con su mes', (tester) async {
      await elResumen(tester);

      await tocar(tester, 'resumen-mes-anterior');

      expect(pedidosA('/finance/overview').last.url.queryParameters['month'], '2026-11-01');
      expect(dentro('resumen-entro', r'$12,345.00'), findsOneWidget);
    });

    testWidgets('las cuentas se abren desde el resumen', (tester) async {
      await elResumen(tester);

      await tocar(tester, 'resumen-cuenta-f1');

      expect(idos, ['cuenta/f1']);
    });
  });

  // =========================================================================
  group('la planeación', () {
    testWidgets('dice cuándo te quedarías en negativo y con cuánto terminas', (tester) async {
      await laPlaneacion(tester);

      expect(dentro('planeacion-tendrias', r'$40,000.00'), findsOneWidget);
      expect(dentro('planeacion-mas-bajo', '−\$20,000.00'), findsOneWidget);
      expect(find.byKey(const Key('planeacion-grafica')), findsOneWidget);
      expect(dentro('planeacion-todo', 'Préstamo para equipo'), findsOneWidget);
      expect(dentro('planeacion-todo', 'Plaza Norte'), findsOneWidget);
      expect(pedidosA('/finance/projection').single.url.queryParameters, {
        'days': '30',
        'currency': 'MXN',
      });
    });

    testWidgets('el día elegido es el primero en que pasa algo', (tester) async {
      await laPlaneacion(tester);

      expect(dentro('planeacion-el-dia', '20'), findsWidgets);
      expect(dentro('planeacion-el-dia', 'Préstamo para equipo'), findsOneWidget);
    });

    testWidgets('cambiar el plazo vuelve a preguntar', (tester) async {
      await laPlaneacion(tester);

      await tocar(tester, 'planeacion-60');

      expect(pedidosA('/finance/projection').last.url.queryParameters['days'], '60');
      expect(dentro('planeacion-semanas', 'feb'), findsWidgets);
    });

    testWidgets('lo atrasado lleva a su acto con permiso', (tester) async {
      await laPlaneacion(tester);

      expect(find.byKey(const Key('planeacion-atrasado-c3')), findsOneWidget);
      expect(find.byKey(const Key('planeacion-atrasado-d1')), findsOneWidget);

      await tocar(tester, 'planeacion-prometer-c3');

      expect(pedidosA('/billing/receivables/c3'), hasLength(1));
      expect(find.byKey(const Key('cuenta-guardar')), findsOneWidget);
    });

    testWidgets('pagar una deuda atrasada abre el pago', (tester) async {
      await laPlaneacion(tester);

      await tocar(tester, 'planeacion-pagar-d1');

      expect(pedidosA('/finance/debts/d1'), hasLength(1));
      expect(find.byKey(const Key('pago-de-deuda-importe')), findsOneWidget);
    });

    testWidgets('sin permiso, lo atrasado se ve pero no se actúa', (tester) async {
      await laPlaneacion(tester, puedePrometer: false, puedePagar: false);

      expect(find.byKey(const Key('planeacion-atrasado-c3')), findsOneWidget);
      expect(find.byKey(const Key('planeacion-prometer-c3')), findsNothing);
      expect(find.byKey(const Key('planeacion-pagar-d1')), findsNothing);
    });

    testWidgets('la nómina dice por qué todavía no aparece', (tester) async {
      await laPlaneacion(tester);

      expect(dentro('planeacion-nomina', 'nómina'), findsWidgets);
    });
  });

  // EVENTUALES 12C (D-85) — lo que debe un evento entra como cobro, y una nómina sale.
  test('un renglón de un evento entra, y uno de nómina sale', () {
    Map<String, dynamic> de(String origen, int menores) => {
      'source': origen, 'sourceId': 'x', 'code': 'EVT-000001', 'name': 'Expo', 'on': '2026-12-26',
      'amountMinor': menores, 'dateReason': 'vence', 'kind': null,
    };

    final evento = RenglonDePlaneacion.deJson(de('evento', 100));
    expect((evento.origen, evento.esCobro, evento.detalle), (OrigenEnPlaneacion.evento, true, 'Cobro del evento · EVT-000001'));

    final nomina = RenglonDePlaneacion.deJson(de('nomina', -100));
    expect((nomina.esCobro, nomina.detalle), (false, 'Pago de nómina · EVT-000001'));

    final atrasado = Atrasado.deJson({
      'source': 'evento', 'sourceId': 'e1', 'code': 'EVT-000002', 'name': 'Boda', 'dueOn': '2026-12-19',
      'amountMinor': 500, 'daysLate': 3, 'promisedOn': null, 'kind': null,
    });
    expect((atrasado.origen, atrasado.esCobro), (OrigenEnPlaneacion.evento, true));
  });
}

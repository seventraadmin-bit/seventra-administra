// FINANZAS 2 — DEUDAS Y CRÉDITO: tarjetas, préstamos y lo que se les paga.
//
// Lo que defienden: que lo cancelado vaya en su pestaña, que un préstamo nuevo diga a qué cuenta
// entró el dinero, que un pago no pase de lo que se debe ni sus intereses de lo pagado, que una
// tarjeta no pregunte intereses al pagarla, que un gasto con tarjeta no toque las cuentas y que
// cada acto pida su permiso.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/finanzas/web/datos/finanzas_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/deudas.dart';
import 'package:riseg_one/features/finanzas/web/modelos/finanzas.dart';
import 'package:riseg_one/features/finanzas/web/modelos/pago.dart';
import 'package:riseg_one/features/finanzas/web/presentation/deuda_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/deudas_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/movimientos_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'deudas_de_prueba.dart';
import 'finanzas_de_prueba.dart';

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];
  late GuardiaDeSalida guardia;

  const todos = (
    registrar: true,
    corregir: true,
    cancelar: true,
    pagar: true,
    corregirPago: true,
    cancelarPago: true,
  );

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    guardia = GuardiaDeSalida();
  });

  Map<String, dynamic> cuerpo(String fin) =>
      jsonDecode(
            pedidos.lastWhere((p) => p.method == 'POST' && p.url.path.endsWith(fin)).body,
          )
          as Map<String, dynamic>;

  bool seMando(String fin) => pedidos.any((p) => p.method == 'POST' && p.url.path.endsWith(fin));

  Future<void> montar(
    WidgetTester tester,
    Widget Function(FinanzasRepositorioHttp repositorio) pantalla, {
    http.Response? Function(http.Request p)? responde,
  }) async {
    tester.view.physicalSize = const Size(1440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = FinanzasRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return responde?.call(p) ?? respuestaDeDeudas(p);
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

  Future<void> tocar(WidgetTester tester, String llave) async {
    await tester.ensureVisible(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await tester.enterText(
      find.descendant(of: find.byKey(Key(llave)), matching: find.byType(EditableText)),
      texto,
    );
    await tester.pumpAndSettle();
  }

  Future<void> elegir<T>(WidgetTester tester, String llave, T valor) async {
    tester.widget<RisegSelect<T>>(find.byKey(Key(llave))).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  Future<void> elegirDia(WidgetTester tester, String llave, DateTime dia) async {
    tester
        .widget<RisegDateField>(
          find.descendant(of: find.byKey(Key(llave)), matching: find.byType(RisegDateField)),
        )
        .onChanged(dia);
    await tester.pumpAndSettle();
  }

  Future<void> laLista(
    WidgetTester tester, {
    PermisosDeDeudas permisos = todos,
    http.Response? Function(http.Request p)? responde,
  }) => montar(
    tester,
    (repositorio) => DeudasWebScreen(
      repositorio: repositorio,
      empresaId: empresaDePrueba,
      permisos: permisos,
      guardia: guardia,
      alAbrir: abiertos.add,
    ),
    responde: responde,
  );

  // =========================================================================
  group('la lista', () {
    testWidgets('dice cuánto se debe, y lo cancelado va en su pestaña', (tester) async {
      await laLista(
        tester,
        responde: (p) => p.method == 'GET' && p.url.path.endsWith('/debts')
            ? enJson(lasDeudasEnJson(conCancelada: true))
            : null,
      );

      expect(find.text(r'$139,806.00'), findsOneWidget);
      expect(find.byKey(const Key('deuda-d1')), findsOneWidget);
      expect(find.byKey(const Key('deuda-d2')), findsOneWidget);
      expect(find.byKey(const Key('deuda-d3')), findsNothing);

      await tocar(tester, 'deudas-cancelada');

      expect(find.byKey(const Key('deuda-d3')), findsOneWidget);
      expect(find.byKey(const Key('deuda-d1')), findsNothing);
    });

    testWidgets('sin permisos sólo se consulta', (tester) async {
      await laLista(
        tester,
        permisos: (
          registrar: false,
          corregir: false,
          cancelar: false,
          pagar: false,
          corregirPago: false,
          cancelarPago: false,
        ),
      );

      expect(find.byKey(const Key('deudas-registrar')), findsNothing);
      expect(find.byKey(const Key('deuda-pagar-d2')), findsNothing);
    });
  });

  // =========================================================================
  group('registrar', () {
    testWidgets('un préstamo nuevo pide a qué cuenta entró, y la cuenta sube', (tester) async {
      await laLista(tester);
      await tocar(tester, 'deudas-registrar');
      await tocar(tester, 'deudas-registrar-prestamo');

      await tocar(tester, 'deuda-guardar');
      expect(find.text('Elige a qué cuenta entró el dinero.'), findsOneWidget);
      expect(seMando('/debts'), isFalse);

      await escribir(tester, 'deuda-nombre', 'Préstamo para equipo');
      await escribir(tester, 'deuda-a-quien', 'Banorte');
      await escribir(tester, 'deuda-original', '180000');
      await elegirDia(tester, 'deuda-desde', DateTime(2026, 12, 5));
      await elegir<String>(tester, 'deuda-cuenta', 'f1');

      // EL DINERO ENTRA A LA CUENTA, y no es un ingreso.
      expect(find.text('Operaciones queda en'), findsOneWidget);
      expect(find.text(r'$359,790.00'), findsOneWidget);

      await tocar(tester, 'deuda-guardar');

      final mandado = cuerpo('/debts');
      expect(mandado['kind'], 'prestamo');
      expect(mandado['isNew'], isTrue);
      expect(mandado['originalMinor'], 18000000);
      expect(mandado['receivedAccountId'], 'f1');
      expect(mandado['moneyNotReceived'], isFalse);
      expect(abiertos, ['d9']);
    });

    testWidgets('una tarjeta pide cuatro números y su límite', (tester) async {
      await laLista(tester);
      await tocar(tester, 'deudas-registrar');
      await tocar(tester, 'deudas-registrar-tarjeta');

      await escribir(tester, 'deuda-ultimos', '773');
      expect(find.text('Son cuatro números.'), findsOneWidget);

      await escribir(tester, 'deuda-nombre', 'Tarjeta de la empresa');
      await escribir(tester, 'deuda-a-quien', 'BBVA');
      await escribir(tester, 'deuda-ultimos', '7734');
      await escribir(tester, 'deuda-limite', '80000');
      await escribir(tester, 'deuda-debe', '18400');
      await elegirDia(tester, 'deuda-desde', DateTime(2026, 12, 1));
      await escribir(tester, 'deuda-corte', '20');
      await elegir<ReglaDeLimite>(tester, 'deuda-regla', ReglaDeLimite.diasDespues);
      await escribir(tester, 'deuda-dias', '20');

      expect(find.text('VAS A TENER DISPONIBLE'), findsOneWidget);
      expect(find.text(r'$61,600.00'), findsOneWidget);

      await tocar(tester, 'deuda-guardar');

      final mandado = cuerpo('/debts');
      expect(mandado['kind'], 'tarjeta');
      expect(mandado['lastFour'], '7734');
      expect(mandado['creditLimitMinor'], 8000000);
      expect(mandado['openingMinor'], 1840000);
      expect(mandado['dueRule'], 'dias_despues');
    });
  });

  // =========================================================================
  group('pagar', () {
    testWidgets('los intereses no pasan de lo pagado, ni el pago de lo que se debe', (
      tester,
    ) async {
      await laLista(tester);
      await tocar(tester, 'deuda-pagar-d2');

      await escribir(tester, 'pago-de-deuda-importe', '1000');
      await escribir(tester, 'pago-de-deuda-intereses', '2000');
      expect(find.text('No pueden ser más de lo que pagaste.'), findsOneWidget);

      await escribir(tester, 'pago-de-deuda-intereses', '0');
      await escribir(tester, 'pago-de-deuda-importe', '130000');
      expect(find.textContaining('Sobran'), findsOneWidget);

      await escribir(tester, 'pago-de-deuda-importe', '9300');
      await escribir(tester, 'pago-de-deuda-intereses', '1650');
      expect(find.text(r'$7,650.00'), findsOneWidget);

      await elegir<String>(tester, 'pago-de-deuda-cuenta', 'f1');
      await elegir<FormaDePago>(tester, 'pago-de-deuda-forma', FormaDePago.transferencia);
      await elegirDia(tester, 'pago-de-deuda-fecha', DateTime(2026, 12, 10));
      await tocar(tester, 'pago-de-deuda-guardar');

      final mandado = cuerpo('/debts/d2/payments');
      expect(mandado['amountMinor'], 930000);
      expect(mandado['interestMinor'], 165000);
      expect(mandado['accountId'], 'f1');
    });

    testWidgets('una tarjeta no pregunta intereses', (tester) async {
      await laLista(tester);
      await tocar(tester, 'deuda-pagar-d1');

      expect(find.byKey(const Key('pago-de-deuda-importe')), findsOneWidget);
      expect(find.byKey(const Key('pago-de-deuda-intereses')), findsNothing);
    });
  });

  // =========================================================================
  group('una deuda', () {
    Future<void> abrirla(WidgetTester tester, {PermisosDeDeudas permisos = todos}) => montar(
      tester,
      (repositorio) => DeudaWebScreen(
        repositorio: repositorio,
        empresaId: empresaDePrueba,
        deudaId: 'd2',
        permisos: permisos,
        guardia: guardia,
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        alAbrirMovimiento: abiertos.add,
      ),
    );

    testWidgets('dice cuánto bajó cada pago y cuánto falta', (tester) async {
      await abrirla(tester);

      expect(find.text('TE FALTA PAGAR'), findsOneWidget);
      expect(find.text('−\$7,650.00'), findsOneWidget);
      expect(find.textContaining('Lo que ya debías'), findsOneWidget);
      expect(find.textContaining('Llevas pagados'), findsOneWidget);
    });

    testWidgets('un pago se cancela aquí, con su permiso', (tester) async {
      await abrirla(tester);
      await tocar(tester, 'deuda-movimiento-mas-e7');
      await tocar(tester, 'deuda-cancelar-movimiento-e7');

      await escribir(tester, 'cancelar-en-la-deuda-motivo', 'Se registró dos veces');
      await tocar(tester, 'cancelar-en-la-deuda-guardar');

      expect(cuerpo('/debts/d2/movements/e7/cancel'), {
        'expectedVersion': 5,
        'reason': 'Se registró dos veces',
      });
    });

    testWidgets('sin permiso no se ofrece corregir ni cancelar un pago', (tester) async {
      await abrirla(
        tester,
        permisos: (
          registrar: false,
          corregir: false,
          cancelar: false,
          pagar: false,
          corregirPago: false,
          cancelarPago: false,
        ),
      );
      await tocar(tester, 'deuda-movimiento-mas-e7');

      expect(find.byKey(const Key('deuda-abrir-e7')), findsOneWidget);
      expect(find.byKey(const Key('deuda-cancelar-movimiento-e7')), findsNothing);
      expect(find.byKey(const Key('deuda-pagar')), findsNothing);
    });
  });

  // =========================================================================
  group('un egreso con tarjeta', () {
    testWidgets('no toca las cuentas, no pide la forma y no pasa del disponible', (tester) async {
      await montar(
        tester,
        (repositorio) => MovimientosWebScreen(
          repositorio: repositorio,
          empresaId: empresaDePrueba,
          clase: ClaseDeMovimiento.egreso,
          vista: const VistaDeMovimientos(mes: DiaDeNegocio(2026, 12, 1)),
          puedeRegistrar: true,
          guardia: guardia,
          alCambiarVista: (_) {},
          alAbrir: abiertos.add,
          alAbrirPago: (_) {},
        ),
        responde: (p) => p.url.path.endsWith('/options')
            ? enJson({
                'options': {
                  'accounts': [bancoEnJson()],
                  'categories': <Object>[],
                  'services': <Object>[],
                  'branches': <Object>[],
                  'areas': <Object>[],
                  'cards': [
                    {
                      'id': 'd1',
                      'name': 'Tarjeta de la empresa',
                      'creditor': 'BBVA',
                      'lastFour': '7734',
                      'currency': 'MXN',
                      'availableMinor': 6754400,
                      'openingOn': '2026-12-01',
                    },
                  ],
                },
              })
            : null,
      );
      await tocar(tester, 'egresos-registrar');

      await elegir<String>(tester, 'movimiento-cuenta', 'tarjeta:d1');
      expect(find.byKey(const Key('movimiento-forma')), findsNothing);
      expect(find.text('SE CARGA A TU TARJETA'), findsOneWidget);

      await escribir(tester, 'movimiento-importe', '70000');
      expect(find.textContaining('sólo te quedan disponibles'), findsOneWidget);

      await escribir(tester, 'movimiento-concepto', 'Llantas de la patrulla');
      await escribir(tester, 'movimiento-importe', '4800');
      await elegirDia(tester, 'movimiento-fecha', DateTime(2026, 12, 9));
      await tocar(tester, 'movimiento-guardar');

      final mandado = cuerpo('/outflows');
      expect(mandado['cardId'], 'd1');
      expect(mandado.containsKey('accountId'), isFalse);
      expect(mandado.containsKey('form'), isFalse);
    });
  });

  // Ronda en copia, 17-dic-2026: registrada el 1 de diciembre, corte el 5 y pago el 25, decía que
  // se tenía que pagar el 25 de noviembre. Ese pago ya había vencido: no se pregunta por él.
  test('«Ya hice el pago…» sólo pregunta por un pago que todavía no vencía', () {
    DiaDeNegocio? deAntes(DiaDeNegocio desde) =>
        pagoDelCorteDeAntes(diaDeCorte: 5, regla: ReglaDeLimite.diaFijo, dias: 25, desde: desde);

    expect(deAntes(const DiaDeNegocio(2026, 12, 1)), isNull);
    expect(deAntes(const DiaDeNegocio(2026, 12, 10)), const DiaDeNegocio(2026, 12, 25));
    expect(deAntes(const DiaDeNegocio(2027, 1, 3)), isNull);
    expect(
      pagoDelCorteDeAntes(
        diaDeCorte: 20,
        regla: ReglaDeLimite.diasDespues,
        dias: 20,
        desde: const DiaDeNegocio(2027, 1, 5),
      ),
      const DiaDeNegocio(2027, 1, 9),
    );
  });
}

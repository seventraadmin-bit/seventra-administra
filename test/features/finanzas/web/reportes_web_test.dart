// COBRANZA F7 — la cobranza del mes y la cartera a hoy.
//
// Lo que defienden: que el saldo anterior vaya en su propio renglón, que lo que falta de emitir
// se diga y no se sume, que no se invente una fecha de cobro, y que el Excel baje lo mismo que se
// está viendo.
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/cuentas_por_cobrar_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/reportes_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/reporte_de_cobranza.dart';
import 'package:riseg_one/features/finanzas/web/presentation/reportes_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'documentos_de_prueba.dart';
import 'reportes_de_prueba.dart';

void main() {
  const enero = DiaDeNegocio(2027, 1, 1);

  final pedidos = <http.Request>[];
  final abiertos = <String>[];
  final bajados = <ArchivoParaAbrir>[];

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    bajados.clear();
  });

  Uri ultimo(String fin) => pedidos.lastWhere((p) => p.url.path.endsWith(fin)).url;

  Future<void> abrir(
    WidgetTester tester, {
    VistaDeReporte vista = const VistaDeReporte(mes: enero),
    Map<String, dynamic>? delMes,
    Map<String, dynamic>? cartera,
    bool veLaAgenda = true,
    http.Response? Function(http.Request p)? responde,
  }) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = await apiDePrueba((p) {
      pedidos.add(p);
      final ruta = p.url.path;

      return responde?.call(p) ??
          switch (ruta) {
            _ when ruta.endsWith('/workbook') => http.Response.bytes([80, 75], 200),
            _ when ruta.endsWith('/month') => enJson(delMes ?? delMesEnJson()),
            _ when ruta.endsWith('/portfolio') => enJson(cartera ?? carteraAHoyEnJson()),
            _ => enJson({
              'items': [clienteEnJson('c1', 'Residencial Los Encinos')],
              'nextCursor': null,
            }),
          };
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: StatefulBuilder(
          builder: (context, cambiar) => ReportesWebScreen(
            repositorio: ReportesRepositorioHttp(api),
            cuentas: CuentasPorCobrarRepositorioHttp(api),
            clientes: ClientesRepositorioHttp(api),
            empresaId: empresaDePrueba,
            vista: vista,
            alCambiarVista: (v) => cambiar(() => vista = v),
            alAbrirCuenta: abiertos.add,
            alVerCuentasDe: abiertos.add,
            alVerLaAgenda: veLaAgenda ? (mes) => abiertos.add(mes.enTexto) : null,
            abrir: (a) async => bajados.add(a),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    await tester.tap(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
  }

  Finder enElRenglon(String cuenta, String texto) => find.descendant(
    of: find.byKey(Key('reportes-cuenta-$cuenta')),
    matching: find.text(texto),
  );

  group('la cobranza del mes', () {
    testWidgets('el saldo anterior va en su propio renglón, aparte del mes', (tester) async {
      await abrir(tester);

      expect(find.text(r'$144,730.00 del mes + $34,800.00 de antes'), findsOneWidget);
      expect(find.text('62.4 %'), findsOneWidget);
      expect(find.text('2 clientes'), findsOneWidget);

      // EL MISMO CLIENTE, DOS RENGLONES: lo de enero arriba y lo de antes abajo.
      final deEnero = tester.getTopLeft(find.byKey(const Key('reportes-cuenta-x1'))).dy;
      final rotulo = tester.getTopLeft(find.text('De meses anteriores')).dy;
      final deAntes = tester.getTopLeft(find.byKey(const Key('reportes-cuenta-x4'))).dy;

      expect(tester.getTopLeft(find.text('De enero')).dy, lessThan(deEnero));
      expect(deEnero, lessThan(rotulo));
      expect(rotulo, lessThan(deAntes));

      // Cada uno llena sólo su columna: el otro importe no se pinta, ni como cero.
      expect(enElRenglon('x4', r'$34,800.00'), findsOneWidget);
      expect(enElRenglon('x4', r'$0.00'), findsNothing);
      expect(enElRenglon('x4', 'Vencida · 39 días'), findsOneWidget);
      expect(enElRenglon('x2', 'Pago parcial'), findsOneWidget);
      expect(enElRenglon('x3', 'Pagada'), findsOneWidget);
      expect(enElRenglon('x3', r'$0.00'), findsOneWidget);

      final total = find.byKey(const Key('reportes-total-MXN'));
      for (final t in [r'$144,730.00', r'$34,800.00', r'$111,960.00', r'$67,570.00']) {
        expect(find.descendant(of: total, matching: find.text(t)), findsOneWidget);
      }

      await tocar(tester, 'reportes-cuenta-x4');
      expect(abiertos, ['x4']);
    });

    testWidgets('lo que falta de emitir se dice, y lleva a la agenda de ese mes', (
      tester,
    ) async {
      await abrir(tester);

      expect(
        find.text(
          r'Falta emitir 1 documento de enero, por $27,840.00. Se suma cuando registres su '
          'emisión.',
        ),
        findsOneWidget,
      );

      await tocar(tester, 'reportes-ver-agenda');
      expect(abiertos, ['2027-01-01']);
    });

    testWidgets('sin permiso de la agenda no se ofrece, y sin total no se inventa', (
      tester,
    ) async {
      await abrir(tester, veLaAgenda: false, delMes: delMesEnJson(sinTotal: 2));

      expect(find.byKey(const Key('reportes-ver-agenda')), findsNothing);
      expect(
        find.text(
          r'Faltan 3 documentos de enero por emitir, por $27,840.00 sin contar 2 que todavía no '
          'tienen un total. Se suman cuando registres su emisión.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('un mes que ya pasó dice hasta qué día se contó', (tester) async {
      await abrir(tester, delMes: delMesEnJson(corte: '2027-01-31'));

      expect(find.text('Hasta el 31/ene/2027'), findsOneWidget);
    });

    testWidgets('dos monedas no se suman: cada una con lo suyo', (tester) async {
      await abrir(
        tester,
        delMes: delMesEnJson(
          monedas: [
            cobranzaEnJson(),
            cobranzaEnJson(moneda: 'USD', porEmitir: 0, renglones: const []),
          ],
        ),
      );

      expect(find.text('En pesos'), findsOneWidget);
      expect(find.text('En USD'), findsOneWidget);
      expect(find.text('Nada que cobrar en enero'), findsOneWidget);
    });

    testWidgets('el Excel baja lo que se está viendo', (tester) async {
      await abrir(tester, vista: const VistaDeReporte(mes: enero, clienteId: 'c1'));
      await tocar(tester, 'reportes-excel');

      expect(ultimo('/month/workbook').queryParameters, {
        'month': '2027-01-01',
        'clientId': 'c1',
      });
      expect(bajados.single.nombre, 'Cobranza 2027-01.xlsx');
    });

    testWidgets('si no se puede leer se dice, y se puede intentar otra vez', (tester) async {
      var falla = true;
      await abrir(
        tester,
        responde: (p) => falla && p.url.path.endsWith('/month')
            ? enJson({'code': 'x', 'message': 'No'}, 500)
            : null,
      );

      expect(find.text('No se pudo cargar el reporte'), findsOneWidget);

      falla = false;
      await tester.tap(find.text('Intentar de nuevo'));
      await tester.pumpAndSettle();

      expect(find.text('62.4 %'), findsOneWidget);
    });
  });

  group('la cartera a hoy', () {
    testWidgets('dice desde cuándo, cuándo se espera y quién', (tester) async {
      await abrir(tester);
      await tocar(tester, 'reportes-cartera');

      // LA CARTERA ES DE HOY: no hay mes que elegir.
      expect(find.byKey(const Key('reportes-filtro-mes')), findsNothing);
      expect(ultimo('/portfolio').queryParameters, isEmpty);

      expect(find.text('3 cuentas de 2 clientes'), findsOneWidget);
      expect(find.text('57.1 % de lo que te deben'), findsOneWidget);
      expect(find.text('11 días'), findsOneWidget);
      expect(find.text('31 a 60 días'), findsOneWidget);
      expect(find.text('Más de 90 días'), findsOneWidget);
      expect(find.text('Promesa del 4/feb/2027'), findsOneWidget);
      expect(
        find.text(
          r'$4,640.00 ya vencieron y no tienen promesa de pago. No se les inventa una fecha.',
        ),
        findsOneWidget,
      );
      expect(find.text('39 días · A-1019'), findsOneWidget);
      expect(find.text('Vence el 5/feb/2027'), findsOneWidget);

      await tester.tap(find.text('Residencial Los Encinos'));
      await tester.pumpAndSettle();
      expect(abiertos, ['c1']);
    });

    testWidgets('sin deudas no hay barras que repartir', (tester) async {
      await abrir(
        tester,
        vista: const VistaDeReporte(mes: enero, reporte: ReporteDeCobranza.cartera),
        cartera: carteraAHoyEnJson(vacia: true),
      );

      expect(find.text('No te deben nada'), findsOneWidget);
      expect(find.text('Desde cuándo te deben'), findsNothing);
    });
  });

  group('lo que se ve viaja en la dirección', () {
    const hoy = DiaDeNegocio(2027, 1, 28);

    test('va y vuelve igual', () {
      const vista = VistaDeReporte(
        mes: DiaDeNegocio(2026, 11, 1),
        reporte: ReporteDeCobranza.cartera,
        clienteId: 'c1',
      );

      expect(VistaDeReporte.deDireccion(vista.enDireccion, hoy: hoy), vista);
    });

    test('lo que no se entiende, o un mes que no ha empezado, es el de hoy', () {
      for (final p in [
        <String, String>{},
        {'mes': 'ayer', 'ver': 'otra'},
        {'mes': '2027-02'},
      ]) {
        expect(
          VistaDeReporte.deDireccion(p, hoy: hoy),
          const VistaDeReporte(mes: enero),
          reason: '$p',
        );
      }
    });
  });

  test('el porcentaje lleva un decimal sólo si hace falta', () {
    expect(porcentajeEnPantalla(62.4), '62.4 %');
    expect(porcentajeEnPantalla(100), '100 %');
    expect(porcentajeEnPantalla(null), '—');
  });
}

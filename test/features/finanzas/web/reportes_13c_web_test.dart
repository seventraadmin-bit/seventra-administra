// REPORTES 13C — Personal y nómina, Operación, y Patrimonio y bajas.
//
// Lo que defienden: que se vean los números del servidor, que lo que no se puede ver no se
// pinte (la nómina sin su permiso, cada parte de Operación sin el suyo), que el periodo y el
// filtro viajen al servidor y a los archivos, y que cada renglón lleve a donde debe.
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/features/finanzas/web/datos/reportes_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/reportes_13c.dart';
import 'package:riseg_one/features/finanzas/web/modelos/reportes_del_periodo.dart';
import 'package:riseg_one/features/finanzas/web/presentation/reportes_13c_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'reporte_general_web_test.dart' show periodoEnJson;

Map<String, dynamic> personalEnJson({bool conNomina = true}) => {
  'period': periodoEnJson(),
  'areaId': null,
  'areaName': null,
  'areas': [
    {'id': 'a1', 'name': 'Operaciones'},
    {'id': 'a2', 'name': 'Administración'},
  ],
  'active': 128,
  'inServices': 112,
  'inOffice': 16,
  'hires': 6,
  'rehires': 1,
  'terminations': 4,
  'rotationPercent': 3.1,
  'averageStayDays': 213,
  'rehireable': 3,
  'byReason': [
    {'name': 'Renuncia', 'count': 2},
    {'name': 'Abandono', 'count': 1},
    {'name': 'Fin de contrato', 'count': 1},
  ],
  'payrolls': conNomina
      ? {
          'paidMinor': 16840000,
          'pendingMinor': 9648000,
          'items': [
            {'id': 'n1', 'code': 'NOM-000022', 'label': 'Quincenal · 1 al 15 dic', 'people': 118, 'totalMinor': 9430000, 'paidMinor': 9430000, 'status': 'pagada'},
            {'id': 'n2', 'code': 'NOM-000024', 'label': 'Quincenal · 16 al 31 dic', 'people': 121, 'totalMinor': 9648000, 'paidMinor': 0, 'status': 'cerrada'},
            {'id': 'n3', 'code': 'NOM-000025', 'label': 'Semanal · 21 al 27 dic', 'people': 14, 'totalMinor': 1910000, 'paidMinor': 0, 'status': 'borrador'},
          ],
        }
      : null,
  'movements': [
    {'on': '2026-12-21', 'employeeId': 'e1', 'name': 'Mario Treviño Cano', 'kind': 'alta', 'detail': '', 'where': 'Plaza Valle Oriente'},
    {'on': '2026-12-18', 'employeeId': 'e2', 'name': 'Sofía Lara Pineda', 'kind': 'baja', 'detail': 'Renuncia', 'where': 'Hospital San José'},
    {'on': '2026-12-11', 'employeeId': 'e3', 'name': 'Diana Ríos Mena', 'kind': 'cambio', 'detail': '', 'where': 'de Colegio Alpes a Plaza Valle Oriente'},
  ],
  'movementsTruncated': false,
};

Map<String, dynamic> operacionEnJson({bool conCompras = true, bool conEventos = true}) => {
  'period': periodoEnJson(),
  'purchases': conCompras
      ? {
          'totalMinor': 4130000,
          'count': 9,
          'inventoryMinor': 2890000,
          'bySupplier': [
            {'name': 'Uniformes Garza', 'amountMinor': 1460000, 'percent': 35.4},
            {'name': 'Otros 3', 'amountMinor': 450000, 'percent': 10.9},
          ],
        }
      : null,
  'warehouse': {
    'valueMinor': 6375000,
    'pieces': 312,
    'itemsBelowMinimum': 2,
    'out': [
      {'name': 'A personas', 'amountMinor': 1840000, 'percent': 61.5},
      {'name': 'Bajas y daños', 'amountMinor': 135000, 'percent': 4.5},
    ],
  },
  'assets': null,
  'events': conEventos
      ? {
          'soldMinor': 4150000,
          'costMinor': 2287000,
          'leftMinor': 1863000,
          'leftPercent': 44.9,
          'pendingMinor': 3480000,
          'items': [
            {'id': 'v1', 'code': 'EVT-000013', 'name': 'Expo Hogar y Diseño', 'soldMinor': 2400000, 'costMinor': 1317000, 'leftMinor': 1083000, 'pendingMinor': 2784000},
            {'id': 'v2', 'code': 'EVT-000012', 'name': 'Posada Constructora Alfa', 'soldMinor': 800000, 'costMinor': 520000, 'leftMinor': 280000, 'pendingMinor': 0},
          ],
        }
      : null,
};

Map<String, dynamic> patrimonioEnJson() => {
  'period': periodoEnJson(),
  'serviceId': null,
  'serviceName': null,
  'services': [
    {'id': 's1', 'name': 'Plaza Valle Oriente'},
  ],
  'terminations': 4,
  'withItems': 4,
  'heldPieces': 29,
  'returnedPieces': 25,
  'recoveredPercent': 86.2,
  'recoveredMinor': 794000,
  'pendingPeople': 2,
  'pendingMinor': 215000,
  'deductedMinor': 130000,
  'items': [
    {'employeeId': 'e2', 'name': 'Sofía Lara Pineda', 'endedOn': '2026-12-18', 'serviceName': 'Hospital San José', 'heldPieces': 8, 'assets': 0, 'assetNames': '', 'returnedPieces': 8, 'deductedMinor': 0, 'status': 'resuelta', 'pending': ''},
    {'employeeId': 'e4', 'name': 'Pedro Cano Ruiz', 'endedOn': '2026-12-14', 'serviceName': 'Plaza Valle Oriente', 'heldPieces': 9, 'assets': 1, 'assetNames': '1 radio', 'returnedPieces': 7, 'returnedAssets': 1, 'deductedMinor': 130000, 'status': 'resuelta_descuento', 'pending': ''},
    {'employeeId': 'e5', 'name': 'Luz Ortega Gil', 'endedOn': '2026-12-03', 'serviceName': 'Torre Cumbres', 'heldPieces': 5, 'assets': 1, 'assetNames': '1 celular', 'returnedPieces': 5, 'deductedMinor': 0, 'status': 'pendiente', 'pending': 'Falta el celular'},
  ],
  'byCondition': [
    {'name': 'Bueno, para entregar', 'pieces': 17},
    {'name': 'Usado, a lavandería', 'pieces': 0},
    {'name': 'Dañado', 'pieces': 3},
  ],
  'byService': [
    {'name': 'Plaza Valle Oriente', 'amountMinor': 145000, 'percent': 67.4},
  ],
};

void main() {
  final pedidos = <http.Request>[];
  final bajados = <ArchivoParaAbrir>[];
  final abiertos = <String>[];

  setUp(() {
    pedidos.clear();
    bajados.clear();
    abiertos.clear();
  });

  Uri ultimo(String fin) => pedidos.lastWhere((p) => p.url.path.endsWith(fin)).url;

  Finder en(String llave, String texto) => find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  Future<void> montar(
    WidgetTester tester,
    Widget Function(ReportesRepositorioHttp repo, void Function(VoidCallback) cambiar) pantalla, {
    Map<String, dynamic>? personal,
    Map<String, dynamic>? operacion,
  }) async {
    tester.view.physicalSize = const Size(1440, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = await apiDePrueba((p) {
      pedidos.add(p);
      final ruta = p.url.path;

      return switch (ruta) {
        _ when ruta.endsWith('/pdf') || ruta.endsWith('/workbook') => http.Response.bytes([37, 80], 200),
        _ when ruta.endsWith('/staff') => enJson(personal ?? personalEnJson()),
        _ when ruta.endsWith('/operations') => enJson(operacion ?? operacionEnJson()),
        _ => enJson(patrimonioEnJson()),
      };
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: StatefulBuilder(builder: (context, cambiar) => pantalla(ReportesRepositorioHttp(api), cambiar)),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('personal y nómina', () {
    Future<void> abrir(WidgetTester tester, {bool conNomina = true}) {
      var pedido = const PedidoDeReporte();

      return montar(
        tester,
        personal: personalEnJson(conNomina: conNomina),
        (repo, cambiar) => ReportePersonalWebScreen(
          repositorio: repo,
          empresaId: empresaDePrueba,
          pedido: pedido,
          alCambiar: (p) => cambiar(() => pedido = p),
          alAbrirPersona: abiertos.add,
          alAbrirNomina: abiertos.add,
          abrir: (a) async => bajados.add(a),
        ),
      );
    }

    testWidgets('las cifras, por qué se fueron, las nóminas y los movimientos', (tester) async {
      await abrir(tester);

      expect(ultimo('/reports/staff').queryParameters, {'period': 'este_mes'});
      expect(en('personal-activos', '128'), findsOneWidget);
      expect(en('personal-activos', '112 en servicios · 16 en la oficina'), findsOneWidget);
      expect(en('personal-altas', 'y 1 reingreso'), findsOneWidget);
      expect(en('personal-bajas', 'rotación 3.1 %'), findsOneWidget);
      expect(en('personal-nomina', r'$168,400.00'), findsOneWidget);
      expect(en('personal-nomina', r'falta pagar $96,480.00'), findsOneWidget);

      expect(en('personal-por-que', '2 personas'), findsOneWidget);
      expect(en('personal-por-que', '7 meses'), findsOneWidget);
      expect(en('personal-por-que', '3 de 4'), findsOneWidget);

      expect(en('personal-nomina-NOM-000022', 'Pagada'), findsOneWidget);
      expect(en('personal-nomina-NOM-000024', 'Cerrada · por pagar'), findsOneWidget);
      expect(en('personal-nomina-NOM-000025', '—'), findsOneWidget);

      expect(en('personal-movimiento-1', 'Baja · renuncia'), findsOneWidget);
      expect(en('personal-movimiento-2', 'de Colegio Alpes a Plaza Valle Oriente'), findsOneWidget);

      await tester.tap(find.text('Sofía Lara Pineda'));
      await tester.tap(find.text('NOM-000024 · Quincenal · 16 al 31 dic'));
      expect(abiertos, ['e2', 'n2']);
    });

    testWidgets('sin permiso de nómina no se pinta la nómina', (tester) async {
      await abrir(tester, conNomina: false);

      expect(find.byKey(const Key('personal-nomina')), findsNothing);
      expect(find.byKey(const Key('personal-nominas')), findsNothing);
      expect(find.byKey(const Key('personal-por-que')), findsOneWidget);
    });

    testWidgets('el área viaja al servidor y al PDF', (tester) async {
      await abrir(tester);

      await tester.tap(find.byKey(const Key('personal-filtro-area')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Operaciones').last);
      await tester.pumpAndSettle();
      expect(ultimo('/reports/staff').queryParameters, {'period': 'este_mes', 'areaId': 'a1'});

      await tester.tap(find.byKey(const Key('personal-pdf')));
      await tester.pumpAndSettle();
      expect(ultimo('/reports/staff/pdf').queryParameters, {'period': 'este_mes', 'areaId': 'a1'});
      expect(bajados.single.nombre, 'Personal y nómina 2026-12-01 a 2026-12-22.pdf');
    });
  });

  group('operación', () {
    Future<void> abrir(WidgetTester tester, {Map<String, dynamic>? operacion}) {
      var periodo = const PeriodoPedido();

      return montar(
        tester,
        operacion: operacion,
        (repo, cambiar) => ReporteOperacionWebScreen(
          repositorio: repo,
          empresaId: empresaDePrueba,
          periodo: periodo,
          alCambiarPeriodo: (p) => cambiar(() => periodo = p),
          alAbrirEvento: abiertos.add,
          abrir: (a) async => bajados.add(a),
        ),
      );
    }

    testWidgets('compras, bodega y eventos; activos no, porque no vino', (tester) async {
      await abrir(tester);

      expect(en('operacion-compras', r'$41,300.00'), findsOneWidget);
      expect(en('operacion-compras', r'9 compras · $28,900.00 a la bodega'), findsOneWidget);
      expect(en('operacion-bodega', '312 piezas · 2 artículos bajo el mínimo'), findsOneWidget);
      expect(find.byKey(const Key('operacion-activos')), findsNothing);
      expect(en('operacion-eventos', r'dejaron $18,630.00 · 44.9 %'), findsOneWidget);

      expect(en('operacion-por-proveedor', 'Uniformes Garza'), findsOneWidget);
      expect(en('operacion-salio', 'Bajas y daños'), findsOneWidget);
      expect(en('operacion-evento-EVT-000013', r'$10,830.00'), findsOneWidget);
      expect(en('operacion-evento-EVT-000012', '—'), findsOneWidget);

      await tester.tap(find.text('EVT-000013 · Expo Hogar y Diseño'));
      expect(abiertos, ['v1']);
    });

    testWidgets('sin compras ni eventos sólo queda la bodega', (tester) async {
      await abrir(tester, operacion: operacionEnJson(conCompras: false, conEventos: false));

      expect(find.byKey(const Key('operacion-compras')), findsNothing);
      expect(find.byKey(const Key('operacion-eventos-tabla')), findsNothing);
      expect(find.byKey(const Key('operacion-salio')), findsOneWidget);
    });

    testWidgets('el periodo viaja al servidor y al Excel', (tester) async {
      await abrir(tester);

      await tester.tap(find.byKey(const Key('reporte-periodo-este_anio')));
      await tester.pumpAndSettle();
      expect(ultimo('/reports/operations').queryParameters, {'period': 'este_anio'});

      await tester.tap(find.byKey(const Key('operacion-excel')));
      await tester.pumpAndSettle();
      expect(ultimo('/reports/operations/workbook').queryParameters, {'period': 'este_anio'});
      expect(bajados.single.nombre, endsWith('.xlsx'));
    });
  });

  group('patrimonio y bajas', () {
    Future<void> abrir(WidgetTester tester) {
      var pedido = const PedidoDeReporte();

      return montar(
        tester,
        (repo, cambiar) => ReportePatrimonioWebScreen(
          repositorio: repo,
          empresaId: empresaDePrueba,
          pedido: pedido,
          alCambiar: (p) => cambiar(() => pedido = p),
          alAbrirPersona: abiertos.add,
          abrir: (a) async => bajados.add(a),
        ),
      );
    }

    testWidgets('qué pasó con lo de cada baja', (tester) async {
      await abrir(tester);

      expect(en('patrimonio-con-bienes', 'de las 4 bajas del periodo'), findsOneWidget);
      expect(en('patrimonio-recuperado', '86.2 %'), findsOneWidget);
      expect(en('patrimonio-recuperado', r'25 de 29 piezas · $7,940.00'), findsOneWidget);
      expect(en('patrimonio-falta', '2 bajas'), findsOneWidget);
      expect(en('patrimonio-descontado', r'$1,300.00'), findsOneWidget);

      expect(en('patrimonio-persona-e4', '9 piezas · 1 radio'), findsOneWidget);
      expect(en('patrimonio-persona-e4', 'Resuelta con descuento'), findsOneWidget);
      expect(en('patrimonio-persona-e4', '7 · 1 bien'), findsOneWidget);
      expect(find.text('Usado, a lavandería'), findsNothing);
      expect(en('patrimonio-persona-e5', 'Falta el celular'), findsOneWidget);
      expect(en('patrimonio-persona-e5', '—'), findsOneWidget);
      expect(en('patrimonio-como-regreso', '17 piezas'), findsOneWidget);
      expect(en('patrimonio-por-servicio', r'$1,450.00'), findsOneWidget);

      await tester.tap(find.text('Luz Ortega Gil'));
      expect(abiertos, ['e5']);
    });

    testWidgets('el servicio viaja al servidor y al PDF', (tester) async {
      await abrir(tester);

      await tester.tap(find.byKey(const Key('patrimonio-filtro-servicio')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plaza Valle Oriente').last);
      await tester.pumpAndSettle();
      expect(ultimo('/reports/separations').queryParameters, {'period': 'este_mes', 'serviceId': 's1'});

      await tester.tap(find.byKey(const Key('patrimonio-pdf')));
      await tester.pumpAndSettle();
      expect(ultimo('/reports/separations/pdf').queryParameters, {'period': 'este_mes', 'serviceId': 's1'});
    });
  });

  test('el filtro viaja en la dirección', () {
    const pedido = PedidoDeReporte(periodo: PeriodoPedido(PeriodoElegible.esteAnio), filtro: 'a1');

    expect(pedido.enDireccion('area'), {'periodo': 'este_anio', 'area': 'a1'});
    expect(PedidoDeReporte.deDireccion(pedido.enDireccion('area'), 'area'), pedido);
    expect(const PedidoDeReporte().enDireccion('area'), isEmpty);
  });
}

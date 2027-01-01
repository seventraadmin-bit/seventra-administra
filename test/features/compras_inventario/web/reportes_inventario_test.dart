import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/compras_inventario/web/datos/compras_inventario_repositorio_http.dart';
import 'package:riseg_one/features/compras_inventario/web/modelos/reportes_de_inventario.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/reportes_inventario_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

Map<String, dynamic> _reportesEnJson({bool vacio = false}) => {
  'month': '2026-12-01',
  'asOf': '2026-12-21',
  'currency': 'MXN',
  'branches': [
    {'id': 'suc-1', 'name': 'Bodega Matriz'},
    {'id': 'suc-2', 'name': 'Bodega Apodaca'},
  ],
  'categories': [
    {'id': 'cat-1', 'name': 'Uniformes'},
  ],
  'stockByBranch': vacio
      ? <Object>[]
      : [
          {'id': 'suc-1', 'name': 'Bodega Matriz', 'valueMinor': 6055500},
          {'id': 'suc-2', 'name': 'Bodega Apodaca', 'valueMinor': 2265500},
        ],
  'stockByCategory': vacio
      ? <Object>[]
      : [
          {'id': 'cat-1', 'name': 'Uniformes', 'valueMinor': 8321000},
        ],
  'byService': vacio
      ? <Object>[]
      : [
          {'id': 'srv-1', 'name': 'Hospital San Rafael', 'valueMinor': 642000},
        ],
  'purchaseCount': vacio ? 0 : 14,
  'bySupplier': vacio
      ? <Object>[]
      : [
          {'id': null, 'name': 'Uniformes Regios', 'valueMinor': 1805000, 'purchases': 3},
        ],
  'people': vacio
      ? <Object>[]
      : [
          {
            'employeeId': 'emp-1',
            'name': 'Héctor Ibarra Campos',
            'detail': 'Plaza Norte',
            'items': 'Uniforme completo',
            'valueMinor': 197000,
            'chargeMinor': 68000,
          },
          {
            'employeeId': 'emp-2',
            'name': 'Mario González Reyes',
            'detail': 'No. 12',
            'items': '3 playeras · 1 chamarra',
            'valueMinor': 100500,
            'chargeMinor': 0,
          },
        ],
  'morePeople': vacio ? 0 : 28,
  'morePeopleValueMinor': vacio ? 0 : 792500,
};

void main() {
  late List<http.Request> pedidos;
  late List<String> abiertos;
  late List<VistaDeReporteDeInventario> vistas;
  late bool vacio;

  setUp(() {
    pedidos = [];
    abiertos = [];
    vistas = [];
    vacio = false;
  });

  Future<void> montar(WidgetTester tester, {VistaDeReporteDeInventario? vista}) async {
    tester.view.physicalSize = const Size(1600, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = ComprasInventarioRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        final ruta = p.url.path;
        if (ruta.endsWith('/inventory/reports')) return enJson(_reportesEnJson(vacio: vacio));
        if (ruta.contains('/inventory/reports/')) {
          return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
        }

        return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: ReportesInventarioWebScreen(
          repositorio: repositorio,
          empresaId: empresaDePrueba,
          vista: vista ?? const VistaDeReporteDeInventario(mes: DiaDeNegocio(2026, 12, 1)),
          alCambiarVista: vistas.add,
          abrir: (a) async => abiertos.add(a.nombre),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder dentroDe(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  testWidgets('las cuatro tarjetas con sus montos, y las personas que no caben van juntas', (tester) async {
    await montar(tester, vista: const VistaDeReporteDeInventario(mes: DiaDeNegocio(2026, 12, 1), bodegaId: 'suc-1'));

    final pedido = pedidos.single;
    expect(pedido.url.queryParameters, {'month': '2026-12-01', 'branchId': 'suc-1'});

    // Desde 2027 la fecha de 2026 lleva su año: la prueba no depende del año en curso.
    expect(
      find.descendant(
        of: find.byKey(const Key('inv-reportes-hay')),
        matching: find.textContaining(RegExp(r'^al lun 21/dic.* · lo nuevo a costo promedio, lo usado a lo que vale usado$')),
      ),
      findsOneWidget,
    );
    expect(dentroDe('inv-reportes-hay', r'$60,555.00'), findsOneWidget);
    expect(dentroDe('inv-reportes-hay', r'$83,210.00'), findsOneWidget);
    expect(dentroDe('inv-reportes-servicios', 'Hospital San Rafael'), findsOneWidget);
    expect(dentroDe('inv-reportes-proveedores', 'diciembre · 14 compras'), findsOneWidget);
    expect(dentroDe('inv-reportes-proveedores', '3 compras'), findsOneWidget);
    expect(dentroDe('inv-reportes-personas', r'$680.00'), findsOneWidget);
    expect(dentroDe('inv-reportes-personas', 'No'), findsOneWidget);
    expect(dentroDe('inv-reportes-personas', '28 personas más'), findsOneWidget);
    expect(dentroDe('inv-reportes-personas', r'$7,925.00'), findsOneWidget);
  });

  testWidgets('cada reporte se baja en PDF o en Excel con los mismos filtros', (tester) async {
    await montar(tester, vista: const VistaDeReporteDeInventario(mes: DiaDeNegocio(2026, 12, 1), categoriaId: 'cat-1'));

    await pulsarClave(tester, const Key('inv-reportes-pdf'));
    await pulsarClave(tester, const Key('inv-reportes-compras-excel'));

    final bajados = pedidos.where((p) => p.url.path.contains('/inventory/reports/')).toList();
    expect(bajados.map((p) => p.url.path.split('/inventory/reports/').last), ['resumen/pdf', 'compras/workbook']);
    expect(bajados.every((p) => p.url.queryParameters['categoryId'] == 'cat-1'), isTrue);
    expect(abiertos, ['Este resumen 2026-12.pdf', 'Compras 2026-12.xlsx']);
  });

  testWidgets('sin nada en el mes, cada tarjeta lo dice', (tester) async {
    vacio = true;
    await montar(tester);

    expect(dentroDe('inv-reportes-hay', 'No hay nada en existencia.'), findsOneWidget);
    expect(dentroDe('inv-reportes-proveedores', 'En diciembre no se registró ninguna compra.'), findsOneWidget);
    expect(dentroDe('inv-reportes-personas', 'En diciembre no se le entregó nada a nadie.'), findsOneWidget);
  });

  test('la vista se lee de la dirección, y un mes que no ha empezado se vuelve el de hoy', () {
    final hoy = const DiaDeNegocio(2026, 12, 21);
    final v = VistaDeReporteDeInventario.deDireccion({'mes': '2026-11', 'bodega': 'suc-1'}, hoy: hoy);

    expect((v.mes, v.bodegaId, v.categoriaId), (const DiaDeNegocio(2026, 11, 1), 'suc-1', null));
    expect(VistaDeReporteDeInventario.deDireccion({'mes': '2027-03'}, hoy: hoy).mes, const DiaDeNegocio(2026, 12, 1));
    expect(v.enDireccion, {'mes': '2026-11', 'bodega': 'suc-1'});
  });
}

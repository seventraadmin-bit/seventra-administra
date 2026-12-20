// COMPRAS E INVENTARIO 10A — la lista de artículos, dar uno de alta, su expediente con el ajuste
// contra lo contado, la lista de compras por mes y registrar una compra.
//
// Lo que defienden: que lo archivado y lo cancelado vayan en su propia pestaña, que cada botón
// aparezca sólo con su permiso, que el ajuste mande la DIFERENCIA contra lo que hay (no lo
// contado) y que una compra mande sólo lo que aplica a cada destino.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/compras_inventario/web/datos/compras_inventario_repositorio_http.dart';
import 'package:riseg_one/features/compras_inventario/web/modelos/inventario.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/articulo_web_screen.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/articulos_web_screen.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/compras_web_screen.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/piezas_de_inventario.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const PermisosDeInventario _todo = (crear: true, corregir: true, archivar: true, ajustar: true);
const PermisosDeInventario _nada = (crear: false, corregir: false, archivar: false, ajustar: false);
const PermisosDeCompras _comprasTodo = (registrar: true, corregir: true, cancelar: true);
const PermisosDeCompras _comprasNada = (registrar: false, corregir: false, cancelar: false);

const _matriz = {'id': 'suc-1', 'code': 'MTZ', 'name': 'Matriz'};
const _norte = {'id': 'suc-2', 'code': 'NTE', 'name': 'Norte'};

Map<String, dynamic> _enLista({
  String id = 'art-1',
  String nombre = 'Botas dieléctricas',
  bool archivado = false,
}) => {
  'id': id,
  'version': 1,
  'name': nombre,
  'categoryId': 'cat-1',
  'categoryName': 'Uniformes',
  'unit': 'par',
  'sizes': ['27', '28'],
  'new': 8,
  'used': 2,
  'byBranch': [
    {'branchId': 'suc-1', 'name': 'Matriz', 'quantity': 10},
  ],
  'minimum': null,
  'minimumBySize': true,
  'averageCostMinor': 85000,
  'valueMinor': 782000,
  'currency': 'MXN',
  'status': archivado ? 'sin_minimo' : 'talla_bajo_minimo',
  'sizesBelow': archivado ? <String>[] : ['27'],
  'archived': archivado,
};

Map<String, dynamic> _listaEnJson(String estado) => {
  'summary': {
    'items': 2,
    'categories': 2,
    'branches': 2,
    'valueMinor': 1234500,
    'currency': 'MXN',
    'usedValuePct': 50,
    'belowMinimum': 1,
    'itemsBelow': 1,
    'sizesBelow': 1,
  },
  'byCategory': [
    {'id': 'cat-1', 'name': 'Uniformes', 'count': 1},
    {'id': 'cat-2', 'name': 'Limpieza', 'count': 1},
  ],
  'items': [
    if (estado == 'archivados')
      _enLista(id: 'art-9', nombre: 'Gorra vieja', archivado: true)
    else
      _enLista(),
  ],
  'activeCount': 2,
  'archivedCount': 1,
  'branches': [_matriz, _norte],
  'alerts': [
    {
      'itemId': 'art-1',
      'itemName': 'Botas dieléctricas',
      'unit': 'par',
      'branchId': 'suc-1',
      'branchName': 'Matriz',
      'size': '27',
      'quantity': 2,
      'minimum': 3,
      'lastCostMinor': 85000,
      'lastSupplier': 'Calzado Industrial',
    },
  ],
};

Map<String, dynamic> _detalleEnJson() => {
  'id': 'art-1',
  'version': 3,
  'name': 'Botas dieléctricas',
  'category': {'id': 'cat-1', 'version': 1, 'name': 'Uniformes', 'archived': false, 'itemCount': 1},
  'unit': 'par',
  'sizes': ['27', '28'],
  'referenceCostMinor': 80000,
  'currency': 'MXN',
  'returnable': true,
  'reusable': true,
  'onReceipt': true,
  'chargeInstallments': null,
  'notes': null,
  'archived': false,
  'status': 'talla_bajo_minimo',
  'new': 8,
  'used': 0,
  'averageCostMinor': 85000,
  'usedValueMinor': 42500,
  'usedValuePct': 50,
  'valueMinor': 680000,
  'stock': [
    {'branchId': 'suc-1', 'branchName': 'Matriz', 'size': '27', 'new': 5, 'used': 0, 'minimum': 3, 'belowMinimum': false},
    {'branchId': 'suc-1', 'branchName': 'Matriz', 'size': '28', 'new': 3, 'used': 0, 'minimum': 0, 'belowMinimum': false},
  ],
  'minimums': [
    {'branchId': 'suc-1', 'branchName': 'Matriz', 'size': '27', 'minQty': 3},
  ],
  'movements': [
    {
      'id': 'mov-1',
      'kind': 'entrada',
      'branchId': 'suc-1',
      'branchName': 'Matriz',
      'size': '27',
      'condition': 'nuevo',
      'quantity': 5,
      'unitCostMinor': 85000,
      'reason': null,
      'occurredOn': '2026-12-15',
      'cancelled': false,
      'createdBy': 'Ronda Claude',
      'createdAt': '2026-12-15T16:00:00Z',
    },
  ],
  'purchases': <Object>[],
  'branches': [_matriz],
  'createdBy': 'Ronda Claude',
  'createdAt': '2026-12-10T16:00:00Z',
};

Map<String, dynamic> _comprasEnJson(String estado) => {
  'summary': {
    'month': '2026-12-01',
    'totalMinor': 1500000,
    'count': 2,
    'suppliers': 2,
    'inventoryMinor': 1000000,
    'otherMinor': 500000,
    'assets': 1,
    'expenses': 1,
    'withoutInvoice': 1,
  },
  'items': [
    {
      'id': estado == 'canceladas' ? 'com-9' : 'com-1',
      'code': estado == 'canceladas' ? 'COM-000009' : 'COM-000001',
      'occurredOn': '2026-12-12',
      'supplier': 'Calzado Industrial',
      'invoiceFolio': 'A-18832',
      'summary': '10 pares de Botas dieléctricas',
      'assetCodes': <String>[],
      'paidWith': 'Caja',
      'paidWithCard': false,
      'outflowCode': 'EGR-000004',
      'totalMinor': 850000,
      'currency': 'MXN',
      'hasPdf': true,
      'hasXml': false,
      'cancelled': estado == 'canceladas',
    },
  ],
  'activeCount': 2,
  'cancelledCount': 1,
};

Map<String, dynamic> _opcionesEnJson() => {
  'items': [
    {
      'id': 'art-1',
      'name': 'Botas dieléctricas',
      'categoryName': 'Uniformes',
      'unit': 'par',
      'sizes': ['27', '28'],
      'referenceCostMinor': 80000,
      'averageCostMinor': 85000,
    },
  ],
  'branches': [_matriz],
  'assetTypes': [
    {'id': 'tip-her', 'name': 'Herramienta', 'family': 'herramienta'},
  ],
  'categories': [
    {'id': 'gcat-1', 'name': 'Fletes', 'appliesTo': 'egreso'},
  ],
  'accounts': [
    {
      'id': 'caja-1',
      'version': 1,
      'kind': 'efectivo',
      'bankAccountId': null,
      'name': 'Caja',
      'bankLabel': null,
      'lastFour': null,
      'currency': 'MXN',
      'status': 'activa',
      'openingMinor': 0,
      'openingOn': '2026-01-01',
      'balanceMinor': 5000000,
    },
  ],
  'cards': <Object>[],
  'suppliers': ['Calzado Industrial'],
};

Map<String, dynamic> _compraEnJson() => {
  'id': 'com-new',
  'version': 1,
  'code': 'COM-000002',
  'supplier': 'Calzado Industrial',
  'invoiceFolio': null,
  'occurredOn': DiaDeNegocio.hoy().enTexto,
  'currency': 'MXN',
  'notes': null,
  'lines': <Object>[],
  'totalMinor': 870000,
  'outflow': null,
  'paidWith': 'Caja',
  'files': <Object>[],
  'cancellation': null,
  'createdBy': 'Ronda Claude',
  'createdAt': '2026-12-20T16:00:00Z',
};

http.Response _respuesta(http.Request p) {
  final ruta = p.url.path;
  final q = p.url.queryParameters;

  if (p.method == 'GET' && ruta.endsWith('/inventory/categories')) {
    return enJson([
      {'id': 'cat-1', 'version': 1, 'name': 'Uniformes', 'archived': false, 'itemCount': 1},
    ]);
  }
  if (p.method == 'GET' && ruta.endsWith('/inventory/items')) return enJson(_listaEnJson(q['status'] ?? 'vigentes'));
  if (p.method == 'GET' && ruta.endsWith('/inventory/items/art-1')) return enJson(_detalleEnJson());
  if (p.method == 'GET' && ruta.endsWith('/history')) return enJson(<Object>[]);
  if (p.method == 'POST' && ruta.endsWith('/inventory/items')) return enJson({..._detalleEnJson(), 'id': 'art-new'}, 201);
  if (p.method == 'POST' && ruta.contains('/inventory/items/art-1/')) return enJson(_detalleEnJson());
  if (p.method == 'GET' && ruta.endsWith('/purchases/options')) return enJson(_opcionesEnJson());
  if (p.method == 'GET' && ruta.endsWith('/purchases')) return enJson(_comprasEnJson(q['status'] ?? 'vigentes'));
  if (p.method == 'POST' && ruta.endsWith('/purchases')) return enJson(_compraEnJson(), 201);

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

  Future<void> montar(WidgetTester tester, Widget Function(ComprasInventarioRepositorioHttp r) pantalla) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = ComprasInventarioRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return _respuesta(p);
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

  Widget articulos(
    ComprasInventarioRepositorioHttp r, {
    PermisosDeInventario permisos = _todo,
    PermisosDeCompras compras = _comprasTodo,
  }) => ArticulosWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    permisos: permisos,
    permisosDeCompras: compras,
    guardia: GuardiaDeSalida(),
    alAbrir: (id) => abiertos.add('articulo $id'),
    alAbrirCompra: (id) => abiertos.add('compra $id'),
  );

  Widget articulo(ComprasInventarioRepositorioHttp r, {PermisosDeInventario permisos = _todo}) => ArticuloWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    articuloId: 'art-1',
    permisos: permisos,
    permisosDeCompras: _comprasTodo,
    guardia: GuardiaDeSalida(),
    alVolver: () {},
    alConocerElNombre: (_, _) {},
    alAbrirCompra: (id) => abiertos.add('compra $id'),
  );

  Widget compras(ComprasInventarioRepositorioHttp r, {PermisosDeCompras permisos = _comprasTodo}) => ComprasWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    permisos: permisos,
    guardia: GuardiaDeSalida(),
    alAbrir: (id) => abiertos.add('compra $id'),
  );

  Future<void> elegir<T>(WidgetTester tester, String llave, T valor) async {
    tester.widget<RisegSelect<T>>(find.byKey(Key(llave))).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await escribirEnClave(tester, Key(llave), texto);
    await tester.pumpAndSettle();
  }

  Finder dentroDe(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  // =========================================================================
  group('los artículos', () {
    testWidgets('cuánto hay y vale, el aviso de lo que se acaba, y lo archivado aparte', (tester) async {
      await montar(tester, (r) => articulos(r));

      expect(dentroDe('articulos-total', '2'), findsOneWidget);
      expect(dentroDe('articulos-total', '2 categorías · 2 bodegas'), findsOneWidget);
      expect(dentroDe('articulos-valen', r'$12,345.00'), findsOneWidget);
      expect(dentroDe('articulos-usado', '50 %'), findsOneWidget);

      // EL AVISO DICE QUÉ, CUÁNTO, DÓNDE Y LO QUE COSTÓ LA ÚLTIMA VEZ.
      expect(dentroDe('articulos-aviso', 'Quedan 2 pares de Botas dieléctricas talla 27 en Matriz'), findsOneWidget);
      expect(
        dentroDe('articulos-aviso', r'El mínimo de esa talla es 3. La última vez costó $850.00 con Calzado Industrial.'),
        findsOneWidget,
      );

      expect(find.text('Todos 2'), findsOneWidget);
      expect(find.text('Artículos (2)'), findsOneWidget);
      expect(find.text('Archivados (1)'), findsOneWidget);
      expect(find.text('8 nuevas · 2 usadas'), findsOneWidget);

      // LA CATEGORÍA Y LA BODEGA FILTRAN EN EL SERVIDOR.
      await tocar(tester, 'articulos-categoria-cat-2');
      expect(con('GET', '/inventory/items').last.url.queryParameters['categoryId'], 'cat-2');
      await tocar(tester, 'articulos-bodega-suc-2');
      expect(con('GET', '/inventory/items').last.url.queryParameters['branchId'], 'suc-2');

      // LO ARCHIVADO VA EN SU PROPIA PESTAÑA, Y AHÍ NO SALE EL AVISO.
      await tocar(tester, 'articulos-archivados');
      expect(con('GET', '/inventory/items').last.url.queryParameters['status'], 'archivados');
      expect(find.text('Gorra vieja'), findsOneWidget);
      expect(find.text('Botas dieléctricas'), findsNothing);
      expect(find.byKey(const Key('articulos-aviso')), findsNothing);

      await tester.tap(find.text('Gorra vieja'));
      await tester.pumpAndSettle();
      expect(abiertos, ['articulo art-9']);
    });

    testWidgets('sin permisos no hay botones, y el aviso no ofrece comprar', (tester) async {
      await montar(tester, (r) => articulos(r, permisos: _nada, compras: _comprasNada));

      expect(find.byKey(const Key('articulos-portada')), findsOneWidget);
      expect(find.byKey(const Key('articulos-nuevo')), findsNothing);
      expect(find.byKey(const Key('articulos-registrar-compra')), findsNothing);
      expect(find.byKey(const Key('articulos-aviso-ver')), findsOneWidget);
      expect(find.byKey(const Key('articulos-aviso-comprar')), findsNothing);
    });
  });

  // =========================================================================
  group('dar de alta un artículo', () {
    testWidgets('pide nombre y tallas; manda sus tallas y sólo los mínimos escritos', (tester) async {
      await montar(tester, (r) => articulos(r));
      await tocar(tester, 'articulos-nuevo');

      await tocar(tester, 'articulo-guardar');
      expect(con('POST', '/inventory/items'), isEmpty);
      expect(find.text('Escribe el nombre del artículo.'), findsOneWidget);
      expect(find.text('Elige la categoría.'), findsOneWidget);

      await escribir(tester, 'articulo-nombre', 'Botas dieléctricas');
      await elegir(tester, 'articulo-categoria', 'cat-1');
      await escribir(tester, 'articulo-unidad', 'par');

      // POR TALLA, SIN TALLAS: NO SE PUEDE.
      await tocar(tester, 'articulo-por-talla-si');
      await tocar(tester, 'articulo-guardar');
      expect(con('POST', '/inventory/items'), isEmpty);
      expect(find.text('Agrega las tallas, o di que no se maneja por talla.'), findsOneWidget);

      await escribir(tester, 'articulo-talla-nueva', '27, 28');
      await tocar(tester, 'articulo-agregar-talla');
      expect(find.byKey(const Key('articulo-talla-27')), findsOneWidget);
      expect(find.byKey(const Key('articulo-talla-28')), findsOneWidget);

      // UN MÍNIMO DE UNA TALLA EN UNA BODEGA; LA OTRA BODEGA SE QUEDA SIN.
      await escribir(tester, 'minimo-suc-1-27', '3');

      await tocar(tester, 'articulo-regresa-si');
      await tocar(tester, 'articulo-se-reusa-si');
      await tocar(tester, 'articulo-guardar');

      final mandado = cuerpo(con('POST', '/inventory/items').single);
      expect(mandado['name'], 'Botas dieléctricas');
      expect(mandado['categoryId'], 'cat-1');
      expect(mandado['unit'], 'par');
      expect(mandado['sizes'], ['27', '28']);
      expect(mandado['returnable'], isTrue);
      expect(mandado['reusable'], isTrue);
      expect(mandado['chargeInstallments'], isNull);
      expect(mandado['minimums'], [
        {'branchId': 'suc-1', 'size': '27', 'minQty': 3},
      ]);
      expect(abiertos, ['articulo art-new']);
    });

    testWidgets('si no se regresa, tampoco se reusa', (tester) async {
      await montar(tester, (r) => articulos(r));
      await tocar(tester, 'articulos-nuevo');

      await escribir(tester, 'articulo-nombre', 'Jabón líquido');
      await elegir(tester, 'articulo-categoria', 'cat-1');
      await escribir(tester, 'articulo-unidad', 'litro');
      await tocar(tester, 'articulo-regresa-si');
      await tocar(tester, 'articulo-se-reusa-si');
      await tocar(tester, 'articulo-regresa-no');
      expect(find.byKey(const Key('articulo-se-reusa-si')), findsNothing);
      await tocar(tester, 'articulo-guardar');

      final mandado = cuerpo(con('POST', '/inventory/items').single);
      expect(mandado['sizes'], isEmpty);
      expect(mandado['returnable'], isFalse);
      expect(mandado['reusable'], isFalse);
      expect(mandado['minimums'], isEmpty);
    });
  });

  // =========================================================================
  group('el expediente de un artículo', () {
    testWidgets('con todos los permisos: sus botones y lo que hay', (tester) async {
      await montar(tester, (r) => articulo(r));

      expect(find.byKey(const Key('articulo-portada')), findsOneWidget);
      expect(find.byKey(const Key('articulo-registrar-compra')), findsOneWidget);
      expect(find.byKey(const Key('articulo-entrada')), findsOneWidget);
      expect(find.byKey(const Key('articulo-ajustar')), findsOneWidget);
      expect(find.byKey(const Key('articulo-existencias')), findsOneWidget);
    });

    testWidgets('sin permisos sólo se consulta', (tester) async {
      await montar(tester, (r) => articulo(r, permisos: _nada));

      expect(find.byKey(const Key('articulo-portada')), findsOneWidget);
      expect(find.byKey(const Key('articulo-entrada')), findsNothing);
      expect(find.byKey(const Key('articulo-ajustar')), findsNothing);
      expect(find.byKey(const Key('articulo-traspaso')), findsNothing);
    });

    testWidgets('ajustar contra lo contado manda la diferencia, con su motivo', (tester) async {
      await montar(tester, (r) => articulo(r));
      await tocar(tester, 'articulo-ajustar');

      expect(find.text('¿Cuánto contaste?'), findsOneWidget);

      // LO CONTADO IGUAL A LO QUE HAY: NO HAY QUÉ AJUSTAR.
      await escribir(tester, 'ajuste-cantidad-27', '5');
      await escribir(tester, 'ajuste-nota', 'Conteo de fin de mes');
      await tocar(tester, 'ajuste-guardar');
      expect(con('POST', '/adjustments'), isEmpty);
      expect(find.text('Lo contado es igual a lo que hay: no hay qué ajustar.'), findsOneWidget);

      // HAY 5 DE LA 27 Y SE CONTARON 4: SE MANDA -1. LA 28 NO SE TOCÓ.
      await escribir(tester, 'ajuste-cantidad-27', '4');
      expect(find.text('faltan 1'), findsOneWidget);
      await tocar(tester, 'ajuste-guardar');

      final mandado = cuerpo(con('POST', '/inventory/items/art-1/adjustments').single);
      expect(mandado['version'], 3);
      expect(mandado['branchId'], 'suc-1');
      expect(mandado['condition'], 'nuevo');
      expect(mandado['reason'], 'Conteo de fin de mes');
      expect(mandado['on'], DiaDeNegocio.hoy().enTexto);
      expect(mandado['quantities'], [
        {'size': '27', 'quantity': -1},
      ]);
    });

    testWidgets('una entrada pide el costo de cada uno', (tester) async {
      await montar(tester, (r) => articulo(r));
      await tocar(tester, 'articulo-entrada');

      await tester.enterText(find.descendant(of: find.byKey(const Key('entrada-costo')), matching: find.byType(TextField)), '');
      await tester.pumpAndSettle();
      await escribir(tester, 'entrada-cantidad-28', '6');
      await tocar(tester, 'entrada-guardar');
      expect(con('POST', '/entries'), isEmpty);
      expect(find.text('Escribe cuánto costó cada uno.'), findsOneWidget);

      await tester.enterText(find.descendant(of: find.byKey(const Key('entrada-costo')), matching: find.byType(TextField)), '900');
      await tester.pumpAndSettle();
      await tocar(tester, 'entrada-guardar');

      final mandado = cuerpo(con('POST', '/inventory/items/art-1/entries').single);
      expect(mandado['unitCostMinor'], 90000);
      expect(mandado['quantities'], [
        {'size': '28', 'quantity': 6},
      ]);
    });
  });

  group('la entrada de usadas', () {
    testWidgets('no pide costo: entra con lo que vale lo usado', (tester) async {
      await montar(tester, (r) => articulo(r));
      await tocar(tester, 'articulo-entrada');

      await tocar(tester, 'entrada-estado-usado');
      expect(find.byKey(const Key('entrada-costo')), findsNothing);
      await escribir(tester, 'entrada-cantidad-28', '4');
      await tocar(tester, 'entrada-guardar');

      final mandado = cuerpo(con('POST', '/inventory/items/art-1/entries').single);
      expect(mandado['condition'], 'usado');
      // EL 50 % DEL COSTO PROMEDIO: LO USADO NO MUEVE EL PROMEDIO DE LO NUEVO.
      expect(mandado['unitCostMinor'], 42500);
      expect(mandado['quantities'], [
        {'size': '28', 'quantity': 4},
      ]);
    });
  });

  // =========================================================================
  group('las compras', () {
    testWidgets('el mes, lo que se compró y lo cancelado aparte', (tester) async {
      await montar(tester, (r) => compras(r));

      expect(dentroDe('compras-total', r'$15,000.00'), findsOneWidget);
      expect(dentroDe('compras-total', '2 compras · 2 proveedores'), findsOneWidget);
      expect(dentroDe('compras-sin-factura', '1'), findsOneWidget);
      expect(find.text('Compras (2)'), findsOneWidget);
      expect(find.text('Canceladas (1)'), findsOneWidget);
      expect(find.text('COM-000001'), findsOneWidget);

      // EL MES VA AL SERVIDOR; EL DE HOY NO DEJA AVANZAR.
      final hoy = DiaDeNegocio.hoy().enTexto.substring(0, 7);
      expect(con('GET', '/purchases').last.url.queryParameters['month'], hoy);
      expect(tester.widget<IconButton>(find.byKey(const Key('compras-mes-siguiente'))).onPressed, isNull);
      await tocar(tester, 'compras-mes-anterior');
      expect(con('GET', '/purchases').last.url.queryParameters['month'], isNot(hoy));

      // LO CANCELADO VA EN SU PROPIA PESTAÑA.
      await tocar(tester, 'compras-canceladas');
      expect(con('GET', '/purchases').last.url.queryParameters['status'], 'canceladas');
      expect(find.text('COM-000009'), findsOneWidget);
      expect(find.text('COM-000001'), findsNothing);

      await tester.tap(find.text('COM-000009'));
      await tester.pumpAndSettle();
      expect(abiertos, ['compra com-9']);
    });

    testWidgets('sin permiso de registrar no hay botón', (tester) async {
      await montar(tester, (r) => compras(r, permisos: _comprasNada));

      expect(find.byKey(const Key('compras-portada')), findsOneWidget);
      expect(find.byKey(const Key('compras-registrar')), findsNothing);
    });

    testWidgets('registrar: lo que falta, y cada partida manda sólo lo de su destino', (tester) async {
      await montar(tester, (r) => compras(r));
      await tocar(tester, 'compras-registrar');

      await tocar(tester, 'compra-guardar');
      expect(con('POST', '/purchases'), isEmpty);
      expect(find.text('Escribe el proveedor.'), findsOneWidget);

      await escribir(tester, 'compra-proveedor', 'Calzado Industrial');

      // PARTIDA 1, A INVENTARIO: LA BODEGA YA ESTÁ (HAY UNA SOLA) Y FALTA LA TALLA.
      await elegir(tester, 'compra-partida-0-articulo', 'art-1');
      await escribir(tester, 'compra-partida-0-cantidad', '10');
      await tocar(tester, 'compra-guardar');
      expect(con('POST', '/purchases'), isEmpty);
      expect(find.text('Partida 1: elige la talla.'), findsOneWidget);
      await elegir(tester, 'compra-partida-0-talla', '27');

      // PARTIDA 2, GASTO DIRECTO: SIN BODEGA NI ARTÍCULO.
      await tocar(tester, 'compra-agregar');
      await tocar(tester, 'compra-partida-1-gasto');
      await escribir(tester, 'compra-partida-1-concepto', 'Flete');
      await escribir(tester, 'compra-partida-1-precio', '200');
      await elegir(tester, 'compra-partida-1-categoria', 'gcat-1');

      expect(tester.widget<Text>(find.byKey(const Key('compra-total'))).data, r'Total $8,200.00');
      await tocar(tester, 'compra-guardar');

      final mandado = cuerpo(con('POST', '/purchases').single);
      expect(mandado['supplier'], 'Calzado Industrial');
      expect(mandado['occurredOn'], DiaDeNegocio.hoy().enTexto);
      // UNA SOLA CUENTA: YA ESTÁ ELEGIDA. CON CUENTA, SIN TARJETA.
      expect(mandado['accountId'], 'caja-1');
      expect(mandado['cardId'], isNull);
      expect(mandado['form'], 'transferencia');

      final lineas = (mandado['lines'] as List).cast<Map<String, dynamic>>();
      expect(lineas, hasLength(2));
      expect(lineas[0]['destination'], 'inventario');
      expect(lineas[0]['itemId'], 'art-1');
      expect(lineas[0]['branchId'], 'suc-1');
      expect(lineas[0]['size'], '27');
      expect(lineas[0]['quantity'], 10);
      // EL PRECIO SUGERIDO ES EL COSTO DE REFERENCIA (SIN ÉL, EL PROMEDIO).
      expect(lineas[0]['unitPriceMinor'], 80000);
      expect(lineas[0]['concept'], isNull);
      expect(lineas[1]['destination'], 'gasto');
      expect(lineas[1]['itemId'], isNull);
      expect(lineas[1]['branchId'], isNull);
      expect(lineas[1]['concept'], 'Flete');
      expect(lineas[1]['categoryId'], 'gcat-1');
      expect(lineas[1]['unitPriceMinor'], 20000);
      expect(abiertos, ['compra com-new']);
    });
  });
}

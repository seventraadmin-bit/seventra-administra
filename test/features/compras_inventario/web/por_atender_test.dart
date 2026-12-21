import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/elegir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/compras_inventario/web/datos/compras_inventario_repositorio_http.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/piezas_de_inventario.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/por_atender_inventario_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const PermisosDeInventario _todo = (crear: true, corregir: true, archivar: true, ajustar: true);
const PermisosDeInventario _nada = (crear: false, corregir: false, archivar: false, ajustar: false);
const PermisosDeCompras _compra = (registrar: true, corregir: true, cancelar: true);
const PermisosDeCompras _sinCompra = (registrar: false, corregir: false, cancelar: false);

const _matriz = {'id': 'suc-1', 'code': 'MTZ', 'name': 'Bodega Matriz'};

Map<String, dynamic> _renglon(String clase, Map<String, Object?> datos) => {
  'kind': clase,
  'itemId': null,
  'itemName': null,
  'unit': 'pieza',
  'size': '',
  'branchId': null,
  'branchName': null,
  'quantity': 0,
  'minimum': null,
  'missing': null,
  'fromBranchId': null,
  'fromBranchName': null,
  'fromQuantity': null,
  'lastCostMinor': null,
  'lastSupplier': null,
  'since': null,
  'days': null,
  'partId': null,
  'place': null,
  'reason': null,
  'deliveryId': null,
  'deliveryCode': null,
  'receiptCode': null,
  'packageName': null,
  'employeeId': null,
  'employeeName': null,
  'summary': null,
  'category': 'Uniformes',
  ...datos,
};

Map<String, dynamic> _pendienteEnJson({bool vacio = false}) => {
  'belowMinimum': vacio ? 0 : 1,
  'itemsBelow': vacio ? 0 : 1,
  'sizesBelow': vacio ? 0 : 1,
  'canBring': vacio ? 0 : 1,
  'outPieces': vacio ? 0 : 2,
  'oldestOutDays': vacio ? null : 12,
  'unsignedReceipts': vacio ? 0 : 1,
  'unsignedToday': vacio ? 0 : 1,
  'notReturnedPieces': vacio ? 0 : 6,
  'notReturnedPeople': vacio ? 0 : 1,
  'currency': 'MXN',
  'items': vacio
      ? <Object>[]
      : [
          _renglon('minimo', {
            'itemId': 'art-1',
            'itemName': 'Botas dieléctricas',
            'unit': 'par',
            'size': '27',
            'branchId': 'suc-1',
            'branchName': 'Bodega Matriz',
            'quantity': 3,
            'minimum': 5,
            'missing': 2,
            'lastCostMinor': 69500,
          }),
          _renglon('traer', {
            'itemId': 'art-2',
            'itemName': 'Playera polo bordada',
            'size': 'M',
            'branchId': 'suc-2',
            'branchName': 'Apodaca',
            'quantity': 2,
            'minimum': 5,
            'missing': 3,
            'fromBranchId': 'suc-1',
            'fromBranchName': 'Bodega Matriz',
            'fromQuantity': 14,
          }),
          _renglon('reparacion', {
            'itemId': 'art-3',
            'itemName': 'Chamarra de invierno',
            'size': 'G',
            'branchId': 'suc-1',
            'quantity': 2,
            'since': '2026-12-09',
            'days': 12,
            'partId': 'par-7',
            'place': 'Costuras Lupita',
            'reason': 'cierre roto',
            'deliveryId': 'ent-1',
            'deliveryCode': 'ENT-000001',
            'employeeName': 'Mario González',
          }),
          _renglon('resguardo', {
            'quantity': 6,
            'since': '2026-12-21',
            'days': 0,
            'deliveryId': 'ent-15',
            'deliveryCode': 'ENT-000015',
            'receiptCode': 'RES-000015',
            'packageName': 'Uniforme de guardia completo',
            'employeeId': 'emp-41',
            'employeeName': 'Héctor Ibarra Campos',
            'summary': 'Uniforme de guardia completo',
            'category': null,
          }),
          _renglon('sin_regresar', {
            'quantity': 6,
            'since': '2026-12-16',
            'days': 5,
            'deliveryId': 'ent-9',
            'employeeId': 'emp-7',
            'employeeName': 'Eduardo Morales Treviño',
            'summary': '3 playeras · 2 pantalones · 1 chamarra',
            'category': null,
          }),
        ],
};

Map<String, dynamic> _opcionesDeCompraEnJson() => {
  'items': [
    {
      'id': 'art-1',
      'name': 'Botas dieléctricas',
      'categoryName': 'Uniformes',
      'unit': 'par',
      'sizes': ['27', '28'],
      'referenceCostMinor': 69500,
      'averageCostMinor': 69500,
    },
  ],
  'branches': [_matriz],
  'assetTypes': <Object>[],
  'categories': <Object>[],
  'accounts': <Object>[],
  'cards': <Object>[],
  'suppliers': <Object>[],
};

Map<String, dynamic> _opcionesDeEntregaEnJson() => {
  'items': <Object>[],
  'branches': [_matriz],
  'packages': <Object>[],
  'people': [
    {'id': 'emp-7', 'number': 7, 'fullName': 'Eduardo Morales Treviño', 'position': 'Guardia'},
  ],
  'services': <Object>[],
  'assets': <Object>[],
  'usedValuePct': 50,
};

void main() {
  late List<http.Request> pedidos;
  late List<String> abiertos;
  late bool vacio;
  late Map<String, dynamic> cambios;

  setUp(() {
    pedidos = [];
    abiertos = [];
    vacio = false;
    cambios = {};
  });

  http.Response respuesta(http.Request p) {
    final ruta = p.url.path;

    if (p.method == 'GET' && ruta.endsWith('/inventory/pending')) return enJson({..._pendienteEnJson(vacio: vacio), ...cambios});
    if (p.method == 'GET' && ruta.endsWith('/purchases/options')) return enJson(_opcionesDeCompraEnJson());
    if (p.method == 'GET' && ruta.endsWith('/inventory/delivery-options')) return enJson(_opcionesDeEntregaEnJson());
    if (p.method == 'POST' && ruta.endsWith('/inventory/returns/parts/par-7/back')) return enJson(<Object>[]);

    return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
  }

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Future<void> montar(
    WidgetTester tester, {
    PermisosDeInventario inventario = _todo,
    PermisosDeCompras compras = _compra,
    SelectorDeArchivo? elegir,
  }) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = ComprasInventarioRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return respuesta(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: PorAtenderInventarioWebScreen(
          repositorio: repositorio,
          empresaId: empresaDePrueba,
          inventario: inventario,
          compras: compras,
          guardia: GuardiaDeSalida(),
          alAbrirArticulo: (id) => abiertos.add('artículo $id'),
          alAbrirEntrega: (id) => abiertos.add('entrega $id'),
          elegir: elegir ?? (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Finder dentroDe(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  testWidgets('la portada, las pastillas y cada renglón con su acción', (tester) async {
    await montar(tester);

    expect(dentroDe('inv-atender-minimo', '1'), findsOneWidget);
    expect(dentroDe('inv-atender-minimo', '1 artículo · 1 talla · 1 se puede traer'), findsOneWidget);
    expect(dentroDe('inv-atender-fuera', '2 piezas'), findsOneWidget);
    expect(dentroDe('inv-atender-fuera', 'la más vieja, hace 12 días'), findsOneWidget);
    expect(dentroDe('inv-atender-resguardos', '1 de hoy'), findsOneWidget);
    expect(dentroDe('inv-atender-sin-regresar', '6 piezas'), findsOneWidget);
    expect(dentroDe('inv-atender-sin-regresar', 'de alguien que ya se fue'), findsOneWidget);

    // «TRAER» VA CON «COMPRAR»; LAVANDERÍA Y REPARACIÓN, JUNTAS.
    expect(find.text('Todo (5)'), findsOneWidget);
    expect(find.text('Comprar (2)'), findsOneWidget);
    expect(find.text('Lavandería y reparación (1)'), findsOneWidget);

    expect(find.text('quedan 3 · mínimo 5'), findsOneWidget);
    expect(find.text('Bodega Matriz · última compra \$695.00'), findsOneWidget);
    expect(find.text('Faltan 2'), findsOneWidget);
    expect(find.text('Apodaca tiene 2 · mínimo 5'), findsOneWidget);
    expect(find.text('en Bodega Matriz hay 14'), findsOneWidget);
    expect(find.text('Sin comprar'), findsOneWidget);
    expect(find.text('cierre roto'), findsOneWidget);
    expect(find.text('Hace 12 días'), findsOneWidget);
    expect(find.text('RES-000015'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('3 playeras · 2 pantalones · 1 chamarra'), findsOneWidget);
    expect(find.text('Hace 5 días'), findsOneWidget);

    expect(find.text('Registrar compra'), findsOneWidget);
    expect(find.text('Pasar de bodega'), findsOneWidget);
    expect(find.text('Regresó'), findsOneWidget);
    expect(find.text('Subir firmado'), findsOneWidget);
    expect(find.text('Resolver'), findsOneWidget);

    // UNA PASTILLA DEJA SÓLO LO SUYO.
    await tocar(tester, 'inv-atender-grupo-Sin regresar');
    expect(find.text('Faltan 2'), findsNothing);
    expect(find.text('Resolver'), findsOneWidget);
  });

  testWidgets('«Registrar compra» abre la compra con el artículo, la bodega, la talla y lo que falta', (tester) async {
    await montar(tester);
    await tocar(tester, 'inv-atender-accion-0');

    expect(con('GET', '/purchases/options'), hasLength(1));
    final cantidad = tester.widget<RisegTextField>(find.byKey(const Key('compra-partida-0-cantidad')));
    expect(cantidad.controller!.text, '2');
  });

  testWidgets('«Regresó» devuelve la pieza a su bodega como usada', (tester) async {
    await montar(tester);
    await tocar(tester, 'inv-atender-accion-2');
    await tocar(tester, 'regreso-guardar');

    final mandado = jsonDecode(con('POST', '/inventory/returns/parts/par-7/back').single.body) as Map<String, dynamic>;
    expect(mandado['outcome'], 'usado');
    expect(mandado['branchId'], 'suc-1');
    // Quedó: se vuelve a leer lo pendiente.
    expect(con('GET', '/inventory/pending'), hasLength(2));
  });

  testWidgets('sin permisos cada renglón sólo abre su artículo o su entrega', (tester) async {
    await montar(tester, inventario: _nada, compras: _sinCompra);

    expect(find.text('Registrar compra'), findsNothing);
    expect(find.text('Regresó'), findsNothing);
    expect(find.text('Resolver'), findsNothing);
    expect(find.text('Ver'), findsNWidgets(5));

    await tocar(tester, 'inv-atender-accion-0');
    await tocar(tester, 'inv-atender-accion-3');
    expect(abiertos, ['artículo art-1', 'entrega ent-15']);
  });

  testWidgets('sin nada pendiente lo dice, sin pastillas', (tester) async {
    vacio = true;
    await montar(tester);

    expect(find.textContaining('Todo al día'), findsOneWidget);
    expect(find.byKey(const Key('inv-atender-todo')), findsNothing);
    expect(dentroDe('inv-atender-fuera', 'nada está fuera'), findsOneWidget);
  });

  testWidgets('sin tallas no dice «0 tallas», y un resguardo viejo no dice «0 de hoy»', (tester) async {
    cambios = {'sizesBelow': 0, 'canBring': 0, 'unsignedToday': 0};
    await montar(tester);

    expect(dentroDe('inv-atender-minimo', '1 artículo'), findsOneWidget);
    expect(dentroDe('inv-atender-resguardos', 'ninguno es de hoy'), findsOneWidget);
  });
}

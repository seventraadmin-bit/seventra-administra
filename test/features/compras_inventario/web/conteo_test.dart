import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/compras_inventario/web/datos/compras_inventario_repositorio_http.dart';
import 'package:riseg_one/features/compras_inventario/web/modelos/inventario.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/conteo_web_screen.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/piezas_de_inventario.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const PermisosDeInventario _todo = (crear: true, corregir: true, archivar: true, ajustar: true);
const PermisosDeInventario _sinAjustar = (crear: true, corregir: false, archivar: false, ajustar: false);
const PermisosDeInventario _nada = (crear: false, corregir: false, archivar: false, ajustar: false);

Map<String, dynamic> _renglon(String id, String articulo, String talla, int sistema, {int? contado, String? motivo, bool usado = false, int pieza = 18000}) => {
  'id': id,
  'itemId': 'art-$id',
  'itemName': articulo,
  'unit': 'pieza',
  'category': 'Uniformes',
  'size': talla,
  'condition': usado ? 'usado' : 'nuevo',
  'expected': sistema,
  'counted': contado,
  'difference': contado == null ? null : contado - sistema,
  'valueMinor': null,
  'reason': motivo,
  'countedBy': contado == null ? null : 'Laura Gómez',
  'countedAt': null,
  'unitValueMinor': pieza,
};

Map<String, dynamic> _conteoEnJson({String estado = 'abierto', int version = 1, bool contado = false}) => {
  'id': 'cnt-1',
  'version': version,
  'code': 'CNT-000003',
  'branchId': 'suc-1',
  'branchName': 'Bodega Matriz',
  'status': estado,
  'startedBy': 'Laura Gómez',
  'startedAt': '2026-12-21T15:00:00Z',
  'closedBy': estado == 'cerrado' ? 'Laura Gómez' : null,
  'closedOn': estado == 'cerrado' ? '2026-12-21' : null,
  'cancelledBy': null,
  'cancelReason': null,
  'previous': {'id': 'cnt-0', 'code': 'CNT-000001', 'on': '2026-12-11', 'differences': 1, 'valueMinor': -68000},
  'items': [
    _renglon('r1', 'Playera polo bordada', 'M', 14),
    _renglon('r2', 'Playera polo bordada', 'G', 22, contado: contado ? 21 : null, motivo: contado ? 'Se entregó y no se registró' : null),
    _renglon('r3', 'Playera polo bordada', 'G', 3, usado: true, pieza: 9000),
    _renglon('r4', 'Papel higiénico jumbo', '', 16, pieza: 41000),
  ],
  'currency': 'MXN',
};

void main() {
  late List<http.Request> pedidos;

  setUp(() => pedidos = []);

  http.Response respuesta(http.Request p) {
    final ruta = p.url.path;

    if (p.method == 'GET' && ruta.endsWith('/inventory/counts/cnt-1')) return enJson(_conteoEnJson());
    if (p.method == 'PUT' && ruta.endsWith('/inventory/counts/cnt-1')) return enJson(_conteoEnJson(version: 2, contado: true));
    if (p.method == 'POST' && ruta.endsWith('/inventory/counts/cnt-1/close')) {
      return enJson(_conteoEnJson(estado: 'cerrado', version: 2, contado: true));
    }
    if (p.method == 'GET' && ruta.endsWith('/sheet')) {
      return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
    }

    return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
  }

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  final abiertos = <String>[];

  Future<void> montar(WidgetTester tester, {PermisosDeInventario permisos = _todo}) async {
    tester.view.physicalSize = const Size(1600, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    abiertos.clear();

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
        home: ConteoWebScreen(
          repositorio: repositorio,
          empresaId: empresaDePrueba,
          conteoId: 'cnt-1',
          permisos: permisos,
          guardia: GuardiaDeSalida(),
          alVolver: () {},
          abrir: (a) async => abiertos.add(a.nombre),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await tester.enterText(find.byKey(Key(llave)), texto);
    await tester.pumpAndSettle();
  }

  Finder dentroDe(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  testWidgets('lo contado da la diferencia, su valor y pide el porqué; se guarda sólo lo que cambió', (tester) async {
    await montar(tester);

    expect(dentroDe('conteo-contados', '0 de 4'), findsOneWidget);
    // Desde 2027 la fecha de 2026 lleva su año: la prueba no depende del año en curso.
    expect(
      find.descendant(of: find.byKey(const Key('conteo-anterior')), matching: find.textContaining(RegExp(r'^vie 11/dic'))),
      findsOneWidget,
    );
    expect(dentroDe('conteo-anterior', '1 diferencia de −\$680.00'), findsOneWidget);
    expect(find.byKey(const Key('conteo-candado')), findsOneWidget);

    await escribir(tester, 'conteo-ren-r1-contado', '14');
    await escribir(tester, 'conteo-ren-r2-contado', '21');
    await escribir(tester, 'conteo-ren-r4-contado', '18');

    expect(dentroDe('conteo-contados', '3 de 4'), findsOneWidget);
    expect(dentroDe('conteo-con-diferencia', '1 falta · 1 sobra'), findsOneWidget);
    expect(dentroDe('conteo-valor', '+\$640.00'), findsOneWidget);
    expect(dentroDe('conteo-ren-r2-diferencia', '−1'), findsOneWidget);
    expect(dentroDe('conteo-ren-r4-diferencia', '+2'), findsOneWidget);
    // Lo que cuadra no pide motivo.
    expect(find.byKey(const Key('conteo-ren-r1-motivo')), findsNothing);

    await escribir(tester, 'conteo-ren-r2-motivo', 'Se entregó y no se registró');
    await tocar(tester, 'conteo-guardar');

    final mandado = jsonDecode(con('PUT', '/inventory/counts/cnt-1').single.body) as Map<String, dynamic>;
    expect(mandado['version'], 1);
    expect(mandado['lines'], [
      {'lineId': 'r1', 'counted': 14, 'reason': null},
      {'lineId': 'r2', 'counted': 21, 'reason': 'Se entregó y no se registró'},
      {'lineId': 'r4', 'counted': 18, 'reason': null},
    ]);
  });

  testWidgets('cerrar pide el porqué de cada diferencia y confirma', (tester) async {
    await montar(tester);

    await escribir(tester, 'conteo-ren-r4-contado', '18');
    await tocar(tester, 'conteo-cerrar');
    expect(find.textContaining('Escribe por qué no cuadra Papel higiénico jumbo'), findsOneWidget);
    expect(con('POST', '/close'), isEmpty);

    await escribir(tester, 'conteo-ren-r4-motivo', 'Llegaron de más en COM-000034');
    await tocar(tester, 'conteo-cerrar');
    expect(find.textContaining('Se ajusta 1 diferencia'), findsOneWidget);
    await tocar(tester, 'conteo-confirmar-si');

    final mandado = jsonDecode(con('POST', '/inventory/counts/cnt-1/close').single.body) as Map<String, dynamic>;
    expect(mandado['lines'], [
      {'lineId': 'r4', 'counted': 18, 'reason': 'Llegaron de más en COM-000034'},
    ]);
    // Cerrado, ya sólo se consulta.
    expect(find.byKey(const Key('conteo-como-quedo')), findsOneWidget);
    expect(find.byKey(const Key('conteo-cerrar')), findsNothing);
    expect(find.byKey(const Key('conteo-ren-r2-contado')), findsNothing);
  });

  testWidgets('sin «Ajustar existencias» se cuenta y se guarda, pero no se cierra', (tester) async {
    await montar(tester, permisos: _sinAjustar);

    expect(find.byKey(const Key('conteo-ren-r1-contado')), findsOneWidget);
    expect(find.byKey(const Key('conteo-guardar')), findsOneWidget);
    expect(find.byKey(const Key('conteo-cerrar')), findsNothing);
    expect(find.byKey(const Key('conteo-cancelar')), findsNothing);
  });

  testWidgets('sin permisos sólo se mira, y la hoja se baja', (tester) async {
    await montar(tester, permisos: _nada);

    expect(find.byKey(const Key('conteo-ren-r1-contado')), findsNothing);
    expect(find.byKey(const Key('conteo-guardar')), findsNothing);

    await tocar(tester, 'conteo-hoja');
    expect(abiertos, ['Conteo_CNT-000003.pdf']);
  });

  test('el ajuste de un conteo no se cancela suelto: dice su folio y no ofrece cancelarse', () {
    Map<String, dynamic> ajuste({String? conteo}) => {
      'id': 'mov-1', 'kind': 'ajuste', 'branchId': 'b-1', 'branchName': 'OFICINAS', 'size': '27', 'condition': 'nuevo',
      'quantity': -1, 'unitCostMinor': 80000, 'reason': 'Se rompió', 'occurredOn': '2026-12-21', 'cancelled': false,
      'createdBy': 'Ronda', 'createdAt': '2026-12-21T17:00:00Z', if (conteo != null) 'countCode': conteo,
    };

    final delConteo = MovimientoDeInventario.deJson(ajuste(conteo: 'CNT-000001'));
    expect(delConteo.conteo, 'CNT-000001');
    expect(delConteo.seCancelaAqui, isFalse);
    expect(MovimientoDeInventario.deJson(ajuste()).seCancelaAqui, isTrue);
  });
}

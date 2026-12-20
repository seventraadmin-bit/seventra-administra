// ACTIVOS 9A — la lista, dar de alta ya entregado, el expediente con sus botones, entregar con
// otros bienes en el mismo resguardo, dar de baja con venta y los tipos.
//
// Lo que defienden: que lo dado de baja vaya en su propia pestaña, que cada botón aparezca sólo
// con su permiso, que se mande sólo lo que aplica (placas sólo si el tipo las pide, el dinero de
// la venta sólo si se vendió con importe) y que nada se borre.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/activos/web/datos/activos_repositorio_http.dart';
import 'package:riseg_one/features/activos/web/modelos/activo.dart';
import 'package:riseg_one/features/activos/web/presentation/activo_web_screen.dart';
import 'package:riseg_one/features/activos/web/presentation/activos_web_screen.dart';
import 'package:riseg_one/features/activos/web/presentation/piezas_de_activo.dart';
import 'package:riseg_one/features/activos/web/presentation/tipos_de_activo_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const PermisosDeActivos _todo = (crear: true, modificar: true, operar: true, archivar: true);

const _anaId = '0193f0a0-0000-7000-8000-00000000a201';

Map<String, dynamic> _tipo({
  String id = 'tip-veh',
  String nombre = 'Vehículo',
  String familia = 'vehiculo',
  bool placas = true,
  bool resguardo = true,
  bool condicion = true,
  bool archivado = false,
  int cuantos = 2,
}) => {
  'id': id,
  'version': 1,
  'name': nombre,
  'family': familia,
  'tracksKm': familia == 'vehiculo',
  'tracksHours': false,
  'hasPlates': placas,
  'hasSize': false,
  'customFields': [
    if (familia == 'vehiculo') {'id': 'cp-color', 'label': 'Color', 'kind': 'texto'},
  ],
  'requiresReceipt': resguardo,
  'requiresCondition': condicion,
  'noticeDays': 30,
  'archived': archivado,
  'assetCount': cuantos,
};

Map<String, dynamic> _conAna({bool firmado = false}) => {
  'id': 'cus-1',
  'kind': 'persona',
  'employeeId': _anaId,
  'serviceId': null,
  'branchId': null,
  'name': 'Ana Ruiz',
  'detail': 'No. 201',
  'since': '2026-12-15',
  'condition': 'buena',
  'conditionNote': null,
  'accessories': 'Gato y llanta de refacción',
  'receipt': {'id': 'res-1', 'code': 'RES-000001', 'signed': firmado},
  'deliveredBy': 'Ronda Claude',
  'createdAt': '2026-12-15T16:00:00Z',
  'endedAt': null,
};

Map<String, dynamic> _enBodega() => {
  'id': 'cus-2',
  'kind': 'sucursal',
  'employeeId': null,
  'serviceId': null,
  'branchId': 'suc-1',
  'name': 'Bodega Matriz',
  'detail': 'BOD',
  'since': '2026-12-10',
  'condition': null,
  'conditionNote': null,
  'accessories': null,
  'receipt': null,
  'deliveredBy': 'Ronda Claude',
  'createdAt': '2026-12-10T16:00:00Z',
  'endedAt': null,
};

Map<String, dynamic> _enLista({
  String id = 'act-1',
  String folio = 'ACT-000001',
  String nombre = 'Nissan NP300 2022',
  Map<String, dynamic>? donde,
  Map<String, dynamic>? baja,
}) => {
  'id': id,
  'code': folio,
  'name': nombre,
  'typeId': 'tip-veh',
  'typeName': 'Vehículo',
  'family': 'vehiculo',
  'brand': 'Nissan',
  'model': 'NP300',
  'serialNumber': '3N6AD33A',
  'plates': 'SRK-482-B',
  'size': null,
  'costMinor': 38900000,
  'currency': 'MXN',
  'holder': baja == null ? (donde ?? _conAna()) : null,
  'disposal': baja,
};

Map<String, dynamic> _baja() => {
  'on': '2026-12-18',
  'reason': 'vendido',
  'note': null,
  'buyer': 'Juan Pérez',
  'by': 'Ronda Claude',
  'at': '2026-12-18T18:00:00Z',
  'sale': {'inflowId': 'ing-1', 'code': 'ING-000004', 'amountMinor': 1500000, 'accountName': 'Caja', 'cancelled': false},
};

Map<String, dynamic> _listaEnJson(String estado) => {
  'summary': {
    'total': 2,
    'costMinor': 39800000,
    'currency': 'MXN',
    'withSomeone': 1,
    'people': 1,
    'services': 0,
    'inStorage': 1,
    'outside': 0,
    'unsignedReceipts': 1,
  },
  'byType': [
    {'typeId': 'tip-veh', 'name': 'Vehículo', 'family': 'vehiculo', 'count': 1},
    {'typeId': 'tip-com', 'name': 'Cómputo', 'family': 'computo', 'count': 1},
  ],
  'assets': [
    if (estado == 'baja')
      _enLista(id: 'act-9', folio: 'ACT-000009', nombre: 'Tsuru 2010', baja: _baja())
    else ...[
      _enLista(),
      _enLista(id: 'act-2', folio: 'ACT-000002', nombre: 'Laptop Lenovo E14', donde: _enBodega()),
    ],
  ],
  'activeCount': 2,
  'disposedCount': 1,
};

Map<String, dynamic> _detalleEnJson({String id = 'act-1', bool deBaja = false, bool firmado = false}) => {
  'id': id,
  'version': 4,
  'code': deBaja ? 'ACT-000009' : 'ACT-000001',
  'name': deBaja ? 'Tsuru 2010' : 'Nissan NP300 2022',
  'type': _tipo(),
  'brand': 'Nissan',
  'model': 'NP300',
  'serialNumber': '3N6AD33A',
  'plates': 'SRK-482-B',
  'size': null,
  'costMinor': 38900000,
  'currency': 'MXN',
  'purchasedOn': '2022-03-15',
  'supplier': 'Nissan Valle',
  'customValues': {'cp-color': 'Blanca'},
  'notes': null,
  'createdAt': '2026-12-10T16:00:00Z',
  'createdBy': 'Ronda Claude',
  'holder': deBaja ? null : _conAna(firmado: firmado),
  'custodies': [
    if (!deBaja) _conAna(firmado: firmado),
    {..._enBodega(), 'endedAt': '2026-12-15T16:00:00Z'},
  ],
  'files': <Object>[],
  'disposal': deBaja ? _baja() : null,
};

Map<String, dynamic> _opciones() => {
  'people': [
    {'id': _anaId, 'number': 201, 'fullName': 'Ana Ruiz', 'position': 'Guardia', 'assetCount': 1},
    {'id': 'emp-beto', 'number': 202, 'fullName': 'Beto Lara', 'position': null, 'assetCount': 0},
  ],
  'services': [
    {'id': 'ser-1', 'code': 'SER-1', 'name': 'Plaza Norte', 'detail': 'Grupo Norte'},
  ],
  'branches': [
    {'id': 'suc-1', 'code': 'BOD', 'name': 'Bodega Matriz', 'detail': 'BOD'},
  ],
};

http.Response _respuesta(http.Request p) {
  final ruta = p.url.path;
  final q = p.url.queryParameters;

  if (p.method == 'GET' && ruta.endsWith('/assets/types')) {
    return enJson(q['status'] == 'archivados'
        ? [_tipo(id: 'tip-rad', nombre: 'Radio', familia: 'radio', archivado: true, cuantos: 0)]
        : [_tipo(), _tipo(id: 'tip-com', nombre: 'Cómputo', familia: 'computo', placas: false, cuantos: 1)]);
  }
  if (p.method == 'GET' && ruta.endsWith('/assets/settings')) {
    return enJson({'version': 0, 'receiptBody': 'Recibo en buen estado los bienes…', 'isDefault': true});
  }
  if (p.method == 'GET' && ruta.endsWith('/assets/holders')) return enJson(_opciones());
  if (p.method == 'GET' && ruta.endsWith('/assets/accounts')) {
    return enJson([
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
        'balanceMinor': 500000,
      },
    ]);
  }
  if (p.method == 'GET' && ruta.endsWith('/assets')) return enJson(_listaEnJson(q['status'] ?? 'activos'));
  if (p.method == 'GET' && ruta.endsWith('/assets/act-1')) return enJson(_detalleEnJson());
  if (p.method == 'GET' && ruta.endsWith('/assets/act-9')) return enJson(_detalleEnJson(id: 'act-9', deBaja: true));
  if (p.method == 'GET' && ruta.endsWith('/history')) {
    return enJson([
      {'kind': 'alta', 'reason': null, 'changes': <String>[], 'by': 'Ronda Claude', 'at': '2026-12-10T16:00:00Z'},
    ]);
  }
  if (p.method == 'GET' && ruta.endsWith('/asset-receipts/res-1/pdf')) {
    return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
  }
  if (p.method == 'POST' && ruta.endsWith('/assets')) return enJson({..._detalleEnJson(), 'id': 'act-new'}, 201);
  if (p.method == 'POST' && ruta.contains('/assets/act-')) return enJson(_detalleEnJson());
  if (p.method == 'POST' && ruta.endsWith('/assets/types')) {
    return enJson(_tipo(id: 'tip-new', nombre: 'Herramienta', familia: 'herramienta', placas: false, cuantos: 0), 201);
  }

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

  Future<void> montar(WidgetTester tester, Widget Function(ActivosRepositorioHttp r) pantalla) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = ActivosRepositorioHttp(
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

  Widget lista(ActivosRepositorioHttp r, {PermisosDeActivos permisos = _todo}) => ActivosWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    permisos: permisos,
    guardia: GuardiaDeSalida(),
    alAbrir: (id) => abiertos.add('abrir $id'),
  );

  Widget detalle(ActivosRepositorioHttp r, {String id = 'act-1', PermisosDeActivos permisos = _todo}) =>
      ActivoWebScreen(
        repositorio: r,
        empresaId: empresaDePrueba,
        activoId: id,
        permisos: permisos,
        guardia: GuardiaDeSalida(),
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        abrir: (ArchivoParaAbrir a) => abiertos.add('archivo ${a.nombre}'),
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
  group('la lista', () {
    testWidgets('cuántos hay y dónde, los tipos, y lo dado de baja aparte', (tester) async {
      await montar(tester, (r) => lista(r));

      expect(dentroDe('activos-total', '2'), findsOneWidget);
      expect(dentroDe('activos-total', 'valen \$398,000.00 de compra'), findsOneWidget);
      expect(dentroDe('activos-con-alguien', '1 persona · 0 servicios'), findsOneWidget);
      expect(dentroDe('activos-sin-firmar', '1'), findsOneWidget);
      expect(find.byKey(const Key('activos-aviso-resguardos')), findsOneWidget);

      expect(find.text('Todos 2'), findsOneWidget);
      expect(find.text('Vehículo 1'), findsOneWidget);
      expect(find.text('Activos (2)'), findsOneWidget);
      expect(find.text('Dados de baja (1)'), findsOneWidget);

      expect(dentroDe('activos-estado-ACT-000001', 'Resguardo sin firmar'), findsOneWidget);
      expect(dentroDe('activos-estado-ACT-000002', 'En bodega'), findsOneWidget);

      // EL TIPO FILTRA EN EL SERVIDOR.
      await tester.tap(find.text('Cómputo 1'));
      await tester.pumpAndSettle();
      expect(con('GET', '/assets').last.url.queryParameters['typeId'], 'tip-com');

      // LO DADO DE BAJA VA EN SU PROPIA PESTAÑA.
      await tocar(tester, 'activos-baja');
      expect(con('GET', '/assets').last.url.queryParameters['status'], 'baja');
      expect(find.text('ACT-000009'), findsOneWidget);
      expect(find.text('ACT-000001'), findsNothing);
      expect(dentroDe('activos-estado-ACT-000009', 'Se vendió'), findsOneWidget);

      await tester.tap(find.text('ACT-000009'));
      await tester.pumpAndSettle();
      expect(abiertos, ['abrir act-9']);
    });

    testWidgets('sin el permiso de crear no hay botón', (tester) async {
      await montar(tester, (r) => lista(r, permisos: sinPermisosDeActivos));

      expect(find.byKey(const Key('activos-portada')), findsOneWidget);
      expect(find.byKey(const Key('activos-nuevo')), findsNothing);
    });
  });

  // =========================================================================
  group('dar de alta', () {
    testWidgets('pide el tipo, qué es y dónde queda; manda placas y sus datos propios', (tester) async {
      await montar(tester, (r) => lista(r));
      await tocar(tester, 'activos-nuevo');

      expect(find.text('¿Qué das de alta?'), findsOneWidget);

      await tocar(tester, 'activo-guardar');
      expect(con('POST', '/assets'), isEmpty);
      expect(find.text('Elige el tipo.'), findsOneWidget);
      expect(find.text('Elige a la persona.'), findsOneWidget);

      await elegir(tester, 'activo-tipo', 'tip-veh');
      expect(find.byKey(const Key('activo-placas')), findsOneWidget);
      expect(find.byKey(const Key('activo-propio-cp-color')), findsOneWidget);

      await escribir(tester, 'activo-nombre', 'Nissan NP300 2022');
      await escribir(tester, 'activo-placas', 'SRK-482-B');
      await escribir(tester, 'activo-propio-cp-color', 'Blanca');
      await escribir(tester, 'activo-costo', '389000');
      await elegir(tester, 'activo-persona', _anaId);

      // EL TIPO PIDE LA CONDICIÓN.
      await tocar(tester, 'activo-guardar');
      expect(con('POST', '/assets'), isEmpty);
      expect(find.text('Este tipo pide la condición al entregarlo.'), findsOneWidget);

      await tocar(tester, 'activo-condicion-buena');
      await tocar(tester, 'activo-guardar');

      final mandado = cuerpo(con('POST', '/assets').single);
      expect(mandado['typeId'], 'tip-veh');
      expect(mandado['name'], 'Nissan NP300 2022');
      expect(mandado['plates'], 'SRK-482-B');
      expect(mandado['costMinor'], 38900000);
      expect(mandado['customValues'], {'cp-color': 'Blanca'});
      final holder = mandado['holder'] as Map<String, dynamic>;
      expect(holder['kind'], 'persona');
      expect(holder['employeeId'], _anaId);
      expect(holder['condition'], 'buena');
      expect(holder['receipt'], isTrue);
      expect(holder['on'], DiaDeNegocio.hoy().enTexto);
      expect(holder.containsKey('also'), isFalse);
      expect(abiertos, ['abrir act-new']);
    });

    testWidgets('a una bodega: no manda persona ni resguardo', (tester) async {
      await montar(tester, (r) => lista(r));
      await tocar(tester, 'activos-nuevo');

      await elegir(tester, 'activo-tipo', 'tip-com');
      expect(find.byKey(const Key('activo-placas')), findsNothing);
      await escribir(tester, 'activo-nombre', 'Laptop Lenovo E14');
      await tocar(tester, 'activo-donde-sucursal');
      await elegir(tester, 'activo-sucursal', 'suc-1');
      expect(find.byKey(const Key('activo-resguardo-si')), findsNothing);
      await tocar(tester, 'activo-guardar');

      final mandado = cuerpo(con('POST', '/assets').single);
      final holder = mandado['holder'] as Map<String, dynamic>;
      expect(mandado['plates'], isNull);
      expect(holder['kind'], 'sucursal');
      expect(holder['branchId'], 'suc-1');
      expect(holder['employeeId'], isNull);
      expect(holder['receipt'], isNull);
    });
  });

  // =========================================================================
  group('el expediente', () {
    testWidgets('con todos los permisos: sus botones, dónde está y quién lo ha tenido', (tester) async {
      await montar(tester, (r) => detalle(r));

      expect(dentroDe('activo-donde', 'Ana Ruiz'), findsOneWidget);
      expect(dentroDe('activo-resguardo', 'RES-000001'), findsOneWidget);
      expect(dentroDe('activo-resguardo', 'sin firmar'), findsOneWidget);
      expect(find.byKey(const Key('activo-sin-firmar')), findsOneWidget);
      expect(dentroDe('activo-ficha', 'Blanca'), findsOneWidget);
      expect(dentroDe('activo-quien', 'Bodega Matriz'), findsOneWidget);
      expect(dentroDe('activo-historial', 'Se dio de alta'), findsOneWidget);

      for (final b in ['activo-entregar', 'activo-corregir', 'activo-dar-de-baja', 'activo-subir-firmado']) {
        expect(find.byKey(Key(b)), findsOneWidget, reason: b);
      }
      expect(find.byKey(const Key('activo-reactivar')), findsNothing);

      // EL RESGUARDO EN PDF, CON SU FOLIO.
      await tocar(tester, 'activo-resguardo-pdf');
      expect(abiertos, ['archivo Resguardo_RES-000001.pdf']);
    });

    testWidgets('sin permisos sólo se consulta', (tester) async {
      await montar(tester, (r) => detalle(r, permisos: sinPermisosDeActivos));

      for (final b in ['activo-entregar', 'activo-corregir', 'activo-dar-de-baja', 'activo-subir-firmado']) {
        expect(find.byKey(Key(b)), findsNothing, reason: b);
      }
      expect(find.byKey(const Key('activo-resguardo-pdf')), findsOneWidget);
    });

    testWidgets('uno dado de baja: su venta, y sólo «Reactivar»', (tester) async {
      await montar(tester, (r) => detalle(r, id: 'act-9'));

      expect(find.byKey(const Key('activo-de-baja')), findsOneWidget);
      expect(find.textContaining('ING-000004'), findsOneWidget);
      expect(find.byKey(const Key('activo-reactivar')), findsOneWidget);
      expect(find.byKey(const Key('activo-entregar')), findsNothing);
      expect(find.byKey(const Key('activo-dar-de-baja')), findsNothing);
    });

    testWidgets('entregar a otra persona con otro bien en el mismo resguardo', (tester) async {
      await montar(tester, (r) => detalle(r));
      await tocar(tester, 'activo-entregar');

      expect(find.text('¿A quién se le entrega?'), findsOneWidget);
      await elegir(tester, 'entregar-persona', 'emp-beto');
      await tocar(tester, 'entregar-condicion-regular');
      await elegir(tester, 'entregar-agregar-otro', 'act-2');
      await tocar(tester, 'entregar-otro-ACT-000002-condicion-buena');
      await tocar(tester, 'entregar-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-1/deliver').single);
      expect(mandado['version'], 4);
      expect(mandado['kind'], 'persona');
      expect(mandado['employeeId'], 'emp-beto');
      expect(mandado['condition'], 'regular');
      expect(mandado['receipt'], isTrue);
      expect(mandado['also'], [
        {'assetId': 'act-2', 'condition': 'buena', 'accessories': null},
      ]);
    });

    testWidgets('dar de baja vendido con importe: la cuenta y cómo pagó', (tester) async {
      await montar(tester, (r) => detalle(r));
      await tocar(tester, 'activo-dar-de-baja');

      await tocar(tester, 'baja-motivo-vendido');
      await escribir(tester, 'baja-comprador', 'Juan Pérez');
      await escribir(tester, 'baja-importe', '15000');

      // CON DINERO, LA CUENTA ES OBLIGATORIA.
      await tocar(tester, 'baja-guardar');
      expect(con('POST', '/dispose'), isEmpty);
      expect(find.text('Elige a qué cuenta entra el dinero.'), findsOneWidget);

      await elegir(tester, 'baja-cuenta', 'caja-1');
      await tocar(tester, 'baja-forma-efectivo');
      await tocar(tester, 'baja-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-1/dispose').single);
      expect(mandado['reason'], 'vendido');
      expect(mandado['buyer'], 'Juan Pérez');
      expect(mandado['saleAmountMinor'], 1500000);
      expect(mandado['accountId'], 'caja-1');
      expect(mandado['form'], 'efectivo');
      expect(mandado['version'], 4);
    });

    testWidgets('vendido: la cuenta sale antes de escribir el importe', (tester) async {
      // En el navegador, lo que aparece mientras se escribe le quita el cursor al campo: se
      // escribía 250000 y quedaba 2. Por eso nada aparece al teclear el importe.
      await montar(tester, (r) => detalle(r));
      await tocar(tester, 'activo-dar-de-baja');
      await tocar(tester, 'baja-motivo-vendido');

      expect(find.byKey(const Key('baja-cuenta')), findsOneWidget);
      expect(find.byKey(const Key('baja-forma-efectivo')), findsOneWidget);

      // Sin importe no se piden: se da de baja sin dinero.
      await tocar(tester, 'baja-guardar');
      final mandado = cuerpo(con('POST', '/assets/act-1/dispose').single);
      expect(mandado['accountId'], isNull);
      expect(mandado['saleAmountMinor'], isNull);
    });

    testWidgets('dar de baja porque ya no sirve no manda dinero', (tester) async {
      await montar(tester, (r) => detalle(r));
      await tocar(tester, 'activo-dar-de-baja');

      await tocar(tester, 'baja-motivo-no_sirve');
      expect(find.byKey(const Key('baja-importe')), findsNothing);
      await tocar(tester, 'baja-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-1/dispose').single);
      expect(mandado['reason'], 'no_sirve');
      expect(mandado['saleAmountMinor'], isNull);
      expect(mandado['accountId'], isNull);
      expect(mandado['buyer'], isNull);
    });
  });

  // =========================================================================
  group('los tipos', () {
    Widget tipos(ActivosRepositorioHttp r, {bool puede = true}) => TiposDeActivoWebScreen(
      repositorio: r,
      empresaId: empresaDePrueba,
      puedeModificar: puede,
      guardia: GuardiaDeSalida(),
    );

    testWidgets('la lista, el elegido, el texto del resguardo y los archivados aparte', (tester) async {
      await montar(tester, (r) => tipos(r));

      expect(find.byKey(const Key('tipos-tip-veh')), findsOneWidget);
      expect(find.byKey(const Key('tipos-tip-com')), findsOneWidget);
      expect(find.byKey(const Key('tipo-nombre')), findsOneWidget);
      expect(find.text('Recibo en buen estado los bienes…'), findsOneWidget);

      await tocar(tester, 'tipos-archivados');
      expect(con('GET', '/assets/types').last.url.queryParameters['status'], 'archivados');
      expect(find.byKey(const Key('tipos-tip-rad')), findsOneWidget);
      expect(find.byKey(const Key('tipos-tip-veh')), findsNothing);
      expect(find.text('Reactivar tipo'), findsOneWidget);
    });

    testWidgets('crear uno manda lo que pide', (tester) async {
      await montar(tester, (r) => tipos(r));
      await tocar(tester, 'tipos-nuevo');

      await escribir(tester, 'tipo-nombre', 'Herramienta');
      await elegir(tester, 'tipo-familia', 'herramienta');
      await tocar(tester, 'tipo-agregar-campo');
      await escribirEnClave(tester, const Key('tipo-campo-0'), 'Voltaje');
      await tester.pumpAndSettle();
      await tocar(tester, 'tipo-resguardo-no');
      await tocar(tester, 'tipo-guardar');

      final mandado = cuerpo(con('POST', '/assets/types').single);
      expect(mandado['name'], 'Herramienta');
      expect(mandado['family'], 'herramienta');
      expect(mandado['requiresReceipt'], isFalse);
      expect(mandado['noticeDays'], 30);
      expect(mandado['customFields'], [
        {'label': 'Voltaje', 'kind': 'texto'},
      ]);
    });

    testWidgets('sin permiso no se cambia nada', (tester) async {
      await montar(tester, (r) => tipos(r, puede: false));

      expect(find.byKey(const Key('tipos-nuevo')), findsNothing);
      expect(find.byKey(const Key('tipo-guardar')), findsNothing);
      expect(find.byKey(const Key('tipo-archivar')), findsNothing);
    });
  });

  // =========================================================================
  group('lo que se lee', () {
    test('un activo con baja y venta', () {
      final d = DetalleDeActivo.deJson(_detalleEnJson(id: 'act-9', deBaja: true));

      expect(d.estaDeBaja, isTrue);
      expect(d.donde, isNull);
      expect(d.baja!.motivo, MotivoDeBaja.vendido);
      expect(d.baja!.venta!.importeMenores, 1500000);
      expect(d.tipo.loQuePide, contains('Placas'));
      expect(d.valoresPropios['cp-color'], 'Blanca');
    });
  });
}

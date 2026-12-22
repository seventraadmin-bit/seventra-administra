import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/compras_inventario/web/datos/compras_inventario_repositorio_http.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/entrega_web_screen.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/entregas_web_screen.dart';
import 'package:riseg_one/features/compras_inventario/web/presentation/piezas_de_inventario.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const PermisosDeInventario _todo = (crear: true, corregir: true, archivar: true, ajustar: true);
const PermisosDeInventario _nada = (crear: false, corregir: false, archivar: false, ajustar: false);

const _matriz = {'id': 'suc-1', 'code': 'MTZ', 'name': 'Matriz'};

Map<String, dynamic> _listaEnJson(String estado) => {
  'summary': {
    'count': 3,
    'pieces': 12,
    'valueMinor': 456000,
    'chargeMinor': 68000,
    'people': 2,
    'services': 1,
    'unsigned': 1,
    'outCount': 1,
  },
  'items': [
    {
      'id': estado == 'canceladas' ? 'ent-9' : 'ent-1',
      'code': estado == 'canceladas' ? 'ENT-000009' : 'ENT-000001',
      'deliveredOn': '2026-12-18',
      'holderKind': 'persona',
      'holder': 'Héctor Ibarra Campos',
      'holderDetail': 'No. 41 · Guardia',
      'branchName': 'Matriz',
      'summary': '3 playeras · 1 par de botas',
      'pieces': 4,
      'openPieces': 4,
      'valueMinor': 228000,
      'chargeMinor': 68000,
      'receiptCode': 'RES-000015',
      'receiptSigned': false,
      'assetCount': 0,
      'currency': 'MXN',
      'cancelled': estado == 'canceladas',
    },
  ],
  'activeCount': 2,
  'cancelledCount': 1,
  'out': [
    {
      'partId': 'par-7',
      'outcome': 'lavanderia',
      'itemName': 'Playera polo bordada',
      'unit': 'pieza',
      'size': 'G',
      'quantity': 2,
      'place': 'Lavandería La Burbuja',
      'since': '2026-12-19',
      'deliveryId': 'ent-1',
      'deliveryCode': 'ENT-000001',
      'employeeName': 'Héctor Ibarra Campos',
      'branchId': 'suc-1',
    },
  ],
};

Map<String, dynamic> _opcionesEnJson() => {
  'items': [
    {
      'id': 'art-1',
      'name': 'Playera polo bordada',
      'categoryName': 'Uniformes',
      'unit': 'pieza',
      'sizes': ['M', 'G'],
      'returnable': true,
      'reusable': true,
      'onReceipt': true,
      'chargeInstallments': null,
      'averageCostMinor': 25000,
      'usedValueMinor': 12500,
      'stock': [
        {'branchId': 'suc-1', 'size': 'G', 'new': 5, 'used': 3},
      ],
      'minimums': [
        {'branchId': 'suc-1', 'size': 'G', 'minQty': 4},
      ],
    },
    {
      'id': 'art-2',
      'name': 'Botas dieléctricas',
      'categoryName': 'Uniformes',
      'unit': 'par',
      'sizes': ['27'],
      'returnable': false,
      'reusable': false,
      'onReceipt': true,
      'chargeInstallments': 2,
      'averageCostMinor': 68000,
      'usedValueMinor': 34000,
      'stock': [
        {'branchId': 'suc-1', 'size': '27', 'new': 4, 'used': 0},
      ],
      'minimums': <Object>[],
    },
  ],
  'branches': [_matriz],
  'packages': <Object>[],
  'people': [
    {'id': 'emp-41', 'number': 41, 'fullName': 'Héctor Ibarra Campos', 'position': 'Guardia'},
  ],
  'services': [
    {'id': 'srv-1', 'code': 'SRV-1', 'name': 'Plaza Norte', 'detail': 'Inmobiliaria Norte'},
  ],
  'assets': <Object>[],
  'usedValuePct': 50,
  'events': [
    {'id': 'evt-3', 'code': 'EVT-000003', 'name': 'Boda Garza Treviño', 'detail': 'Hacienda Los Encinos · 09/ene/2027 17:00'},
  ],
};

Map<String, dynamic> _detalleEnJson({bool cancelada = false, bool conRegreso = false, bool conBaja = false}) => {
  'id': 'ent-1',
  'version': 2,
  'code': 'ENT-000001',
  'holderKind': 'persona',
  'employeeId': 'emp-41',
  'employeeNumber': 41,
  'serviceId': null,
  'holder': 'Héctor Ibarra Campos',
  'holderDetail': 'Guardia',
  'branchId': 'suc-1',
  'branchName': 'Matriz',
  'deliveredOn': '2026-12-18',
  'receipt': {'id': 'res-15', 'code': 'RES-000015', 'signed': false},
  'packageName': null,
  'notes': null,
  'lines': [
    {
      'id': 'ren-1',
      'itemId': 'art-1',
      'itemName': 'Playera polo bordada',
      'unit': 'pieza',
      'size': 'G',
      'condition': 'nuevo',
      'quantity': 3,
      'unitCostMinor': 25000,
      'returnable': true,
      'reusable': true,
      'chargeMinor': null,
      'chargeInstallments': null,
      'deduction': null,
      'open': conBaja ? 0 : (conRegreso ? 1 : 3),
      'returns': [
        if (conRegreso || conBaja)
          {
            'id': 'par-7',
            'receivedOn': '2026-12-19',
            'kind': 'regreso',
            'quantity': 2,
            'outcome': 'lavanderia',
            'branchName': null,
            'place': 'Lavandería La Burbuja',
            'reason': null,
            'chargeMinor': null,
            'deduction': null,
            'back': null,
          },
        if (conBaja)
          {
            'id': 'par-8',
            'receivedOn': '2026-12-20',
            'kind': 'baja',
            'quantity': 1,
            'outcome': 'no_regreso',
            'branchName': null,
            'place': null,
            'reason': null,
            'chargeMinor': 25000,
            'deduction': {'id': 'des-4', 'code': 'DES-000004'},
            'back': null,
          },
      ],
    },
    {
      'id': 'ren-2',
      'itemId': 'art-2',
      'itemName': 'Botas dieléctricas',
      'unit': 'par',
      'size': '27',
      'condition': 'nuevo',
      'quantity': 1,
      'unitCostMinor': 68000,
      'returnable': false,
      'reusable': false,
      'chargeMinor': 68000,
      'chargeInstallments': 2,
      'deduction': {'id': 'des-3', 'code': 'DES-000003'},
      'open': 0,
      'returns': <Object>[],
    },
  ],
  'assets': <Object>[],
  'valueMinor': 143000,
  'chargeMinor': 68000,
  'pieces': 4,
  'openPieces': conBaja ? 0 : (conRegreso ? 1 : 3),
  'currency': 'MXN',
  'cancellation':
      cancelada
          ? {'cancelledAt': '2026-12-19T10:00:00Z', 'cancelledBy': 'Ronda Claude', 'reason': 'Talla equivocada'}
          : null,
  'createdBy': 'Laura Gómez',
  'createdAt': '2026-12-18T16:00:00Z',
};

Map<String, dynamic> _loQueTieneEnJson() => {
  'employeeId': 'emp-41',
  'number': 41,
  'fullName': 'Héctor Ibarra Campos',
  'position': 'Guardia',
  'active': true,
  'items': [
    {
      'deliveryLineId': 'ren-1',
      'deliveryId': 'ent-1',
      'deliveryCode': 'ENT-000001',
      'deliveredOn': '2026-12-18',
      'receiptCode': 'RES-000015',
      'itemId': 'art-1',
      'itemName': 'Playera polo bordada',
      'unit': 'pieza',
      'size': 'G',
      'condition': 'nuevo',
      'quantity': 3,
      'open': 3,
      'unitCostMinor': 25000,
      'reusable': true,
    },
  ],
  'pieces': 3,
  'valueMinor': 75000,
  'receipts': ['RES-000015'],
  'branches': [_matriz],
};

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];
  var cancelada = false;
  var conBaja = false;

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    cancelada = false;
    conBaja = false;
  });

  http.Response respuesta(http.Request p) {
    final ruta = p.url.path;
    final q = p.url.queryParameters;

    if (p.method == 'GET' && ruta.endsWith('/inventory/deliveries')) {

      return enJson(_listaEnJson(q['status'] ?? 'vigentes'));

    }
    if (p.method == 'GET' && ruta.endsWith('/inventory/packages')) return enJson(<Object>[]);
    if (p.method == 'GET' && ruta.endsWith('/inventory/delivery-options')) return enJson(_opcionesEnJson());
    if (p.method == 'GET' && ruta.endsWith('/inventory/deliveries/ent-1')) {
      return enJson(_detalleEnJson(cancelada: cancelada, conBaja: conBaja));
    }
    if (p.method == 'GET' && ruta.endsWith('/history')) return enJson(<Object>[]);
    if (p.method == 'GET' && ruta.endsWith('/receipt')) {
      return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
    }
    if (p.method == 'GET' && ruta.endsWith('/inventory/holdings/emp-41')) return enJson(_loQueTieneEnJson());
    if (p.method == 'POST' && ruta.endsWith('/inventory/deliveries')) {
      return enJson({..._detalleEnJson(), 'id': 'ent-new', 'code': 'ENT-000002'}, 201);
    }
    if (p.method == 'POST' && ruta.endsWith('/inventory/deliveries/ent-1/cancel')) {
      cancelada = true;
      return enJson(_detalleEnJson(cancelada: true));
    }
    if (p.method == 'POST' && ruta.endsWith('/inventory/returns')) {
      return enJson({..._loQueTieneEnJson(), 'items': <Object>[], 'pieces': 0});
    }
    if (p.method == 'POST' && ruta.endsWith('/inventory/returns/parts/par-7/back')) return enJson(<Object>[]);

    return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
  }

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Future<void> montar(WidgetTester tester, Widget Function(ComprasInventarioRepositorioHttp r) pantalla) async {
    tester.view.physicalSize = const Size(1600, 2800);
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
        home: pantalla(repositorio),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget entregas(ComprasInventarioRepositorioHttp r, {PermisosDeInventario permisos = _todo}) => EntregasWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    permisos: permisos,
    guardia: GuardiaDeSalida(),
    alAbrir: (id) => abiertos.add('entrega $id'),
  );

  Widget entrega(ComprasInventarioRepositorioHttp r, {PermisosDeInventario permisos = _todo}) => EntregaWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    entregaId: 'ent-1',
    permisos: permisos,
    guardia: GuardiaDeSalida(),
    alVolver: () {},
    alConocerElNombre: (_, _) {},
    alAbrirOtra: (id) => abiertos.add('entrega $id'),
    abrir: (a) async => abiertos.add('archivo ${a.nombre}'),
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
  group('la lista de entregas', () {
    testWidgets('el resumen, las tres pestañas y el «Regresó» de lavandería', (tester) async {
      await montar(tester, (r) => entregas(r));

      expect(dentroDe('entregas-del-mes', '3'), findsOneWidget);
      expect(dentroDe('entregas-cobro', r'$680.00'), findsOneWidget);
      expect(dentroDe('entregas-sin-firmar', '1'), findsOneWidget);
      expect(find.text('Entregas (2)'), findsOneWidget);
      expect(find.text('Canceladas (1)'), findsOneWidget);
      expect(find.text('En lavandería o reparación (1)'), findsOneWidget);
      expect(find.text('RES-000015 · sin firmar'), findsOneWidget);

      // LO CANCELADO VA APARTE.
      await tocar(tester, 'entregas-canceladas');
      expect(con('GET', '/inventory/deliveries').last.url.queryParameters['status'], 'canceladas');
      expect(find.text('ENT-000009'), findsOneWidget);
      expect(find.text('ENT-000001'), findsNothing);

      // LO QUE ESTÁ FUERA ESPERA SU «REGRESÓ», QUE ENTRA COMO USADO.
      await tocar(tester, 'entregas-fuera');
      expect(find.text('2 piezas de Playera polo bordada · talla G'), findsOneWidget);
      await tocar(tester, 'entregas-regreso-par-7');
      await tocar(tester, 'regreso-guardar');
      final mandado = cuerpo(con('POST', '/inventory/returns/parts/par-7/back').single);
      expect(mandado['outcome'], 'usado');
      expect(mandado['branchId'], 'suc-1');
    });

    testWidgets('sin permisos no hay botones', (tester) async {
      await montar(tester, (r) => entregas(r, permisos: _nada));

      expect(find.byKey(const Key('entregas-portada')), findsOneWidget);
      expect(find.byKey(const Key('entregas-entregar')), findsNothing);
      expect(find.byKey(const Key('entregas-recibir')), findsNothing);
      expect(find.byKey(const Key('entregas-nuevo-paquete')), findsNothing);
      await tocar(tester, 'entregas-fuera');
      expect(find.byKey(const Key('entregas-regreso-par-7')), findsNothing);
    });
  });

  // =========================================================================
  group('entregar', () {
    testWidgets('a una persona: lo usado aparte, cuánto hay, el aviso del mínimo y su resguardo', (tester) async {
      await montar(tester, (r) => entregas(r));
      await tocar(tester, 'entregas-entregar');

      // SIN NADA ELEGIDO, NO SE MANDA.
      await tocar(tester, 'entregar-guardar');
      expect(con('POST', '/inventory/deliveries'), isEmpty);
      expect(find.text('Elige a quién se le entrega.'), findsOneWidget);

      await elegir(tester, 'entregar-persona', 'emp-41');
      await elegir(tester, 'entregar-renglon-0-articulo', 'art-1');
      await elegir(tester, 'entregar-renglon-0-talla', 'G');
      expect(dentroDe('entregar-renglon-0', 'Hay 5 nuevas'), findsOneWidget);
      expect(dentroDe('entregar-renglon-0', '3 usadas en esta bodega'), findsOneWidget);

      // HAY USADAS: SE SUGIERE DARLAS, PERO SE ELIGE EN CADA ARTÍCULO.
      expect(find.byKey(const Key('entregar-hay-usadas-art-1-G')), findsOneWidget);

      // PIDE MÁS DE LO QUE HAY: NO.
      await escribir(tester, 'entregar-renglon-0-cantidad', '6');
      await tocar(tester, 'entregar-guardar');
      expect(con('POST', '/inventory/deliveries'), isEmpty);
      expect(find.text('Renglón 1: de Playera polo bordada talla G nuevas hay 5.'), findsOneWidget);

      await tocar(tester, 'entregar-renglon-0-usado');
      await escribir(tester, 'entregar-renglon-0-cantidad', '3');
      expect(find.byKey(const Key('entregar-hay-usadas-art-1-G')), findsNothing);
      // 5 NUEVAS + 3 USADAS − 3 = 5 → SOBRE EL MÍNIMO DE 4. CON 5, 3 → BAJO.
      expect(find.byKey(const Key('entregar-minimo-art-1-G')), findsNothing);

      // OTRO RENGLÓN: LAS BOTAS SE COBRAN EN 2.
      await tocar(tester, 'entregar-agregar');
      await elegir(tester, 'entregar-renglon-1-articulo', 'art-2');
      await elegir(tester, 'entregar-renglon-1-talla', '27');
      expect(dentroDe('entregar-renglon-1', r'Se cobra $680.00'), findsOneWidget);
      expect(dentroDe('entregar-renglon-1', 'en 2 descuentos'), findsOneWidget);

      await tocar(tester, 'entregar-guardar');
      final mandado = cuerpo(con('POST', '/inventory/deliveries').single);
      expect(mandado['holderKind'], 'persona');
      expect(mandado['employeeId'], 'emp-41');
      expect(mandado['branchId'], 'suc-1');
      expect(mandado['receipt'], isTrue);
      expect(mandado['lines'], [
        {'itemId': 'art-1', 'size': 'G', 'condition': 'usado', 'quantity': 3},
        {'itemId': 'art-2', 'size': '27', 'condition': 'nuevo', 'quantity': 1},
      ]);
      expect(abiertos, ['entrega ent-new']);
    });

    testWidgets('a un servicio es consumo: sin resguardo ni cobro', (tester) async {
      await montar(tester, (r) => entregas(r));
      await tocar(tester, 'entregas-entregar');

      await tocar(tester, 'entregar-a-servicio');
      expect(find.byKey(const Key('entregar-resguardo')), findsNothing);
      await elegir(tester, 'entregar-servicio', 'srv-1');
      await elegir(tester, 'entregar-renglon-0-articulo', 'art-2');
      await elegir(tester, 'entregar-renglon-0-talla', '27');
      expect(dentroDe('entregar-renglon-0', 'No se cobra'), findsOneWidget);

      await tocar(tester, 'entregar-guardar');
      final mandado = cuerpo(con('POST', '/inventory/deliveries').single);
      expect(mandado['holderKind'], 'servicio');
      expect(mandado['serviceId'], 'srv-1');
      expect(mandado.containsKey('employeeId'), isFalse);
      expect(mandado.containsKey('receipt'), isFalse);
    });

    testWidgets('a un evento: su costo aparece en el evento, sin resguardo ni cobro', (tester) async {
      await montar(tester, (r) => entregas(r));
      await tocar(tester, 'entregas-entregar');

      await tocar(tester, 'entregar-a-evento');
      expect(find.byKey(const Key('entregar-resguardo')), findsNothing);
      expect(find.byKey(const Key('entregar-servicio')), findsNothing);
      await elegir(tester, 'entregar-evento', 'evt-3');
      expect(find.text('EVT-000003 · Boda Garza Treviño'), findsWidgets);
      await elegir(tester, 'entregar-renglon-0-articulo', 'art-2');
      await elegir(tester, 'entregar-renglon-0-talla', '27');

      await tocar(tester, 'entregar-guardar');
      final mandado = cuerpo(con('POST', '/inventory/deliveries').single);
      expect(mandado['holderKind'], 'evento');
      expect(mandado['serviceEventId'], 'evt-3');
      expect(mandado.containsKey('serviceId'), isFalse);
      expect(mandado.containsKey('receipt'), isFalse);
    });
  });

  // =========================================================================
  group('una entrega', () {
    testWidgets('lo que se llevó, su cobro, su resguardo, y se cancela con su motivo', (tester) async {
      await montar(tester, (r) => entrega(r));

      expect(find.text('Héctor Ibarra Campos'), findsOneWidget);
      expect(find.text(r'$680.00 · en 2 descuentos · DES-000003'), findsOneWidget);
      expect(find.text('Resguardo RES-000015'), findsOneWidget);
      expect(find.text('Falta el firmado'), findsOneWidget);

      await tocar(tester, 'entrega-bajar-resguardo');
      expect(abiertos, ['archivo Resguardo_RES-000015.pdf']);

      await tocar(tester, 'entrega-cancelar');
      await escribir(tester, 'cancelar-entrega-motivo', 'Talla equivocada');
      await tocar(tester, 'cancelar-entrega-guardar');
      final mandado = cuerpo(con('POST', '/inventory/deliveries/ent-1/cancel').single);
      expect(mandado['reason'], 'Talla equivocada');
      expect(mandado['version'], 2);
      expect(find.byKey(const Key('entrega-cancelada')), findsOneWidget);
      expect(find.byKey(const Key('entrega-cancelar')), findsNothing);
    });

    testWidgets('lo que no regresó al darlo de baja no cuenta como regresado', (tester) async {
      conBaja = true;
      await montar(tester, (r) => entrega(r));

      final regresado = find.byKey(const Key('entrega-regresado'));
      expect(find.descendant(of: regresado, matching: find.text('2 piezas')), findsOneWidget);
      expect(find.descendant(of: regresado, matching: find.text('no le queda nada por regresar')), findsOneWidget);
      expect(find.textContaining('No regresó · se cobra con DES-000004'), findsOneWidget);
    });

    testWidgets('recibir: lo que regresa bien entra como usado, a su bodega', (tester) async {
      await montar(tester, (r) => entrega(r));
      await tocar(tester, 'entrega-recibir');

      expect(find.text('tiene 3 · regresa 0'), findsOneWidget);
      await escribir(tester, 'recibir-ren-1-0-cantidad', '2');
      await tocar(tester, 'recibir-ren-1-0-usado');
      await tocar(tester, 'recibir-guardar');

      final mandado = cuerpo(con('POST', '/inventory/returns').single);
      expect(mandado['employeeId'], 'emp-41');
      expect(mandado['on'], DiaDeNegocio.hoy().enTexto);
      expect(mandado['parts'], [
        {'deliveryLineId': 'ren-1', 'quantity': 2, 'outcome': 'usado', 'branchId': 'suc-1'},
      ]);
    });

    testWidgets('sin permisos sólo se mira', (tester) async {
      await montar(tester, (r) => entrega(r, permisos: _nada));

      expect(find.byKey(const Key('entrega-portada')), findsOneWidget);
      expect(find.byKey(const Key('entrega-recibir')), findsNothing);
      expect(find.byKey(const Key('entrega-cancelar')), findsNothing);
      expect(find.byKey(const Key('entrega-subir-firmado')), findsNothing);
    });
  });
}

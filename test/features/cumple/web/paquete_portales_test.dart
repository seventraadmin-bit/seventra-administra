import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/paquete.dart';
import 'package:riseg_one/features/cumple/web/presentation/paquete_portales_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-12 · PAQUETE PARA OTROS PORTALES · la web. Empresas, RFC y personas inventados.
class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async => guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

const _empresa = '0193f0a0-0000-7000-8000-000000000001';
const _liga = '0193f0a0-0000-7000-8000-0000000000aa';
const _forma = '0193f0a0-0000-7000-8000-0000000000f1';

http.Response _json(Object? cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, Object?> _cliente() => {
  'id': _liga,
  'clientCompanyName': 'Grupo Industrial Demo',
  'supplierName': 'Limpieza Demo Horizonte',
  'supplierRfc': 'LDH190312AB4',
  'serviceDescription': 'Limpieza de planta',
  'status': 'active',
  'since': '2026-10-01T00:00:00Z',
};

Map<String, Object?> _guardada({String? archivada}) => {
  'id': _forma,
  'name': 'Portal de Grupo Industrial',
  'linkId': _liga,
  'clientName': 'Grupo Industrial Demo',
  'filePattern': ['rfc', 'documento', 'periodo'],
  'separator': '_',
  'periodFormat': 'yyyy-MM',
  'folderMode': 'por_tipo',
  'asciiOnly': true,
  'includeIndex': true,
  'includeStaffExcel': true,
  'includeSalary': false,
  'archivedAt': archivada,
};

Map<String, Object?> _archivo(String ruta, int bytes) => {'supplierFileId': 'f', 'originalName': 'x.pdf', 'zipPath': ruta, 'bytes': bytes};

Map<String, Object?> _vista() => {
  'period': '2026-11',
  'linkId': _liga,
  'destination': 'Grupo Industrial Demo',
  'complete': false,
  'items': [
    {
      'ruleCode': 'opiniones',
      'ruleName': 'Opiniones del SAT, IMSS e Infonavit',
      'folder': '01-Empresa',
      'period': '2026-11',
      'status': 'aceptado',
      'included': true,
      'files': [
        _archivo('01-Empresa/LDH190312AB4_Opinion-SAT_2026-11.pdf', 1048576),
        _archivo('01-Empresa/LDH190312AB4_Opinion-IMSS_2026-11.pdf', 1048576),
        _archivo('01-Empresa/LDH190312AB4_Opinion-Infonavit_2026-11.pdf', 1048576),
      ],
    },
    {'ruleCode': 'recibos_nomina', 'ruleName': 'Recibos de nómina', 'folder': '03-Nomina', 'status': 'en_revision', 'included': true, 'files': []},
    {'ruleCode': 'alta_imss', 'ruleName': 'Altas del IMSS del personal', 'folder': '04-Personal', 'status': 'incompleto', 'included': true, 'files': []},
  ],
  'missing': ['Recibos de nómina: en revisión', 'Altas del IMSS del personal: incompleto'],
  'warnings': ['2 personas sin alta del IMSS subida.'],
  'staff': {'included': true, 'people': 3, 'withSalary': false, 'fileName': 'LDH190312AB4_Personal_2026-11.xlsx', 'imssRegistrations': 1},
  'indexName': 'LDH190312AB4_Indice_2026-11.pdf',
  'zipName': 'Paquete Grupo Industrial Demo 2026-11.zip',
  'bytes': 3145728,
  'tooLarge': false,
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2026, 12, 27, 12);

  Future<CumpleRepositorioHttp> repo(http.Response Function(http.Request p) responder) async {
    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        if (p.url.path.endsWith('/auth/login')) {
          return _json({
            'accessToken': 'at_1',
            'accessExpiresAt': t0.add(const Duration(minutes: 30)).toIso8601String(),
            'refreshToken': 'rt_1',
            'refreshExpiresAt': t0.add(const Duration(days: 14)).toIso8601String(),
            'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
            'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
            'displayName': 'Jorge Demo',
            'email': 'jorge@limpiezademo.mx',
          });
        }
        return responder(p);
      }),
      logger: AppLogger.console(),
    );
    final gestor = GestorDeSesion(api: AuthApi(desnudo), almacen: _Almacen(), logger: AppLogger.console(), ahora: () => t0);
    addTearDown(gestor.dispose);
    await gestor.iniciarSesion(email: 'jorge@limpiezademo.mx', password: 'x');
    return CumpleRepositorioHttp(ApiClientAutenticado(cliente: desnudo, gestor: gestor));
  }

  Future<void> espera(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  Future<void> pintar(WidgetTester tester, Widget hijo) async {
    tester.view.physicalSize = const Size(1500, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: MarcaSeventra.tema(), home: hijo));
    await espera(tester);
  }

  /// Un servidor de mentiras que anota lo que le piden.
  http.Response Function(http.Request) servidor(List<http.Request> pedidos, {List<Map<String, Object?>>? formas, bool sinClientes = false}) => (p) {
    pedidos.add(p);
    final ruta = p.url.path;
    if (ruta.endsWith('/cumple/clients')) return _json({'items': sinClientes ? <Object?>[] : [_cliente()]});
    if (ruta.endsWith('/portal-profiles') && p.method == 'GET') {
      final todas = formas ?? [_guardada()];
      final archivadas = p.url.queryParameters['tab'] == 'archivadas';
      return _json({'items': [for (final f in todas) if ((f['archivedAt'] != null) == archivadas) f]});
    }
    if (ruta.endsWith('/portal-profiles') && p.method == 'POST') return _json({..._guardada(), 'id': 'nueva'}, 201);
    if (ruta.endsWith('/archive')) return http.Response('', 204);
    if (ruta.endsWith('/restore')) return _json({..._guardada(), 'archivedAt': null});
    if (ruta.endsWith('/portal-package/preview')) return _json(_vista());
    if (ruta.endsWith('/portal-package')) {
      return http.Response.bytes(Uint8List.fromList([80, 75, 3, 4]), 200, headers: {'content-type': 'application/zip'});
    }
    if (ruta.endsWith('/cumple/workers')) {
      return _json({
        'items': [
          {'workerId': 'w1', 'givenNames': 'Lucía', 'lastNames': 'Ramírez Soto', 'position': 'Auxiliar', 'rfcTail': '1A2', 'nssTail': '1234'},
          {'workerId': 'w2', 'givenNames': 'Pedro', 'lastNames': 'Herrera Díaz', 'position': 'Supervisor', 'rfcTail': '3B4', 'nssTail': '9876'},
        ],
      });
    }
    return _json({'title': 'no esperado'}, 404);
  };

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  group('lo que se lee y se manda', () {
    test('el nombre de ejemplo sigue las piezas, el separador, el periodo y los acentos', () {
      const f = FormaDelPaquete();
      expect(f.ejemplo(rfc: 'LDH190312AB4', periodo: '2026-12'), 'LDH190312AB4_Opinion-IMSS_2026-12.pdf');
      expect(
        f.copiar(separador: SeparadorDelNombre.guion, periodo: FormatoDelPeriodo.abreviado).ejemplo(rfc: 'X', periodo: '2026-12'),
        'X-Opinion_IMSS-DIC2026.pdf',
      );
      expect(
        f.copiar(piezas: [PiezaDelNombre.cliente, PiezaDelNombre.periodo], periodo: FormatoDelPeriodo.mesAnio, sinAcentos: false)
            .ejemplo(rfc: 'X', periodo: '2026-03'),
        'Grupo Industrial Demo_03-2026.pdf',
      );
      expect(f.copiar(sinAcentos: false).ejemplo(rfc: 'X', periodo: '2026-12'), 'X_Opinión IMSS_2026-12.pdf');
    });

    test('el salario va apagado salvo que venga prendido, y sin Excel nunca va', () {
      expect(FormaDelPaquete.deJson({}).conSalario, isFalse);
      expect(FormaDelPaquete.deJson({'includeSalary': true}).conSalario, isTrue);
      expect(const FormaDelPaquete(conExcel: false, conSalario: true).json['includeSalary'], isFalse);
      expect(const FormaDelPaquete().json, containsPair('folderMode', 'por_tipo'));
    });

    test('lo que no se reconoce cuenta como faltante: nunca verde por omisión', () {
      final v = VistaDelPaquete.deJson({
        'items': [
          {'ruleCode': 'a', 'ruleName': 'A', 'status': 'aceptado', 'files': [_archivo('x.pdf', 10)]},
          {'ruleCode': 'b', 'ruleName': 'B', 'status': 'quién sabe'},
          {'ruleCode': 'c', 'ruleName': 'C', 'status': 'incompleto', 'included': false},
        ],
      });
      expect(v.faltantes.map((d) => d.clave), ['b', 'c']);
      expect(v.faltantes.first.estado, EstadoEnElPaquete.falta);
      expect(v.faltantes.last.porQueNoVa, 'Le falta una parte');
      expect(v.faltantes.last.elegido, isFalse);
      expect((v.archivosQueEntran, v.completo), (1, false));
      expect(v.reglas, ['a', 'b', 'c']);
    });

    test('el Excel y el índice los arma Cumple y no son reglas', () {
      final v = VistaDelPaquete.deJson(_vista());
      expect(v.documentos.where((d) => d.armadoPorCumple).map((d) => d.nombre), [
        'Excel del personal (3 personas)',
        'Índice del paquete (PDF con tu logo)',
      ]);
      expect(v.reglas, ['opiniones', 'recibos_nomina', 'alta_imss']);
      expect((v.archivosQueEntran, v.avisos.single, v.nombreDelZip), (5, '2 personas sin alta del IMSS subida.', 'Paquete Grupo Industrial Demo 2026-11.zip'));
    });

    test('para otro portal se manda sin cliente y con el personal elegido', () {
      const p = PedidoDelPaquete(periodo: '2026-11', personas: ['w2'], reglas: ['a']);
      expect(p.json, {
        'linkId': null,
        'period': '2026-11',
        'form': {...const FormaDelPaquete().json, 'includeRules': ['a']},
        'workerIds': ['w2'],
      });
      const g = PedidoDelPaquete(periodo: '2026-11', ligaId: _liga, formaId: _forma);
      expect(g.json, {'linkId': _liga, 'period': '2026-11', 'profileId': _forma});
    });
  });

  group('la pantalla', () {
    testWidgets('arma el paquete del cliente con su forma y dice qué falta', (tester) async {
      final pedidos = <http.Request>[];
      final r = await tester.runAsync(() => repo(servidor(pedidos)));
      await pintar(tester, PaquetePortalesScreen(repositorio: r!, empresaId: _empresa, hoy: DateTime(2026, 12, 27)));

      final vista = pedidos.lastWhere((p) => p.url.path.endsWith('/preview'));
      expect(cuerpo(vista), {'linkId': _liga, 'period': '2026-11', 'profileId': _forma});
      expect(find.text('Opiniones del SAT, IMSS e Infonavit'), findsOneWidget);
      expect(find.text('En revisión'), findsOneWidget);
      expect(find.text('Cumple todavía no lo acepta'), findsOneWidget);
      expect(find.text('Le falta una parte'), findsOneWidget);
      expect(find.text('Se arma solo'), findsNWidgets(2));
      expect(find.text('2 personas sin alta del IMSS subida.'), findsOneWidget);
      expect(find.textContaining('LDH190312AB4_Opiniones-del-SAT-IMSS-e-Infonavit_2026-11.pdf'), findsOneWidget);
      // 3 opiniones + el Excel + el índice; 2 cosas faltan.
      expect(find.descendant(of: find.byKey(const Key('paquete-cifra-entran')), matching: find.text('5')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('paquete-cifra-faltan')), matching: find.text('2')), findsOneWidget);
    });

    testWidgets('antes de descargar avisa lo que falta, y «de todos modos» baja el ZIP', (tester) async {
      final pedidos = <http.Request>[];
      ArchivoParaAbrir? abierto;
      final r = await tester.runAsync(() => repo(servidor(pedidos)));
      await pintar(
        tester,
        PaquetePortalesScreen(repositorio: r!, empresaId: _empresa, hoy: DateTime(2026, 12, 27), abrir: (a) => abierto = a),
      );

      await tester.tap(find.byKey(const Key('paquete-descargar')));
      await espera(tester);
      expect(find.text('Al paquete le faltan 2 cosas'), findsOneWidget);
      expect(pedidos.where((p) => p.url.path.endsWith('/portal-package')), isEmpty);

      await tester.tap(find.byKey(const Key('paquete-descargar-de-todos-modos')));
      await espera(tester);
      final zip = pedidos.lastWhere((p) => p.url.path.endsWith('/portal-package'));
      expect(cuerpo(zip)['profileId'], _forma);
      expect(abierto?.tipo, 'application/zip');
      expect(abierto?.nombre, 'Paquete Grupo Industrial Demo 2026-11.zip');
    });

    testWidgets('lo que se desmarca no se manda ni cuenta como faltante', (tester) async {
      final pedidos = <http.Request>[];
      final r = await tester.runAsync(() => repo(servidor(pedidos)));
      await pintar(tester, PaquetePortalesScreen(repositorio: r!, empresaId: _empresa, hoy: DateTime(2026, 12, 27), abrir: (_) {}));

      await tester.tap(find.byKey(const Key('paquete-incluir-recibos_nomina')));
      await tester.tap(find.byKey(const Key('paquete-incluir-alta_imss')));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('paquete-cifra-faltan')), matching: find.text('Nada')), findsOneWidget);

      await tester.tap(find.byKey(const Key('paquete-descargar')));
      await espera(tester);
      expect(find.byKey(const Key('paquete-lo-que-falta')), findsNothing);
      // Con documentos desmarcados se manda la forma con los que sí van.
      final zip = cuerpo(pedidos.lastWhere((p) => p.url.path.endsWith('/portal-package')));
      expect(zip.containsKey('profileId'), isFalse);
      expect(zip['linkId'], _liga);
      expect((zip['form'] as Map)['includeRules'], ['opiniones']);
    });

    testWidgets('para otro portal trae el personal y manda a quien se elige', (tester) async {
      final pedidos = <http.Request>[];
      final r = await tester.runAsync(() => repo(servidor(pedidos)));
      await pintar(tester, PaquetePortalesScreen(repositorio: r!, empresaId: _empresa, hoy: DateTime(2026, 12, 27)));

      await tester.tap(find.byKey(const Key('paquete-destino')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otro portal (sin Cumple)').last);
      await espera(tester);
      expect(find.textContaining('No lleva facturas ni importes'), findsOneWidget);
      expect(find.text('Pedro Herrera Díaz · Supervisor'), findsOneWidget);

      await tester.tap(find.byKey(const Key('paquete-persona-w2')));
      await espera(tester);
      final vista = cuerpo(pedidos.lastWhere((p) => p.url.path.endsWith('/preview')));
      expect(vista['linkId'], isNull);
      expect(vista['workerIds'], ['w2']);
      // La forma del cliente no se usa para otro portal.
      expect(vista.containsKey('profileId'), isFalse);
    });

    testWidgets('«Nombres y carpetas» enseña el nombre y guarda la forma sin salario', (tester) async {
      final pedidos = <http.Request>[];
      final r = await tester.runAsync(() => repo(servidor(pedidos, formas: const [])));
      await pintar(tester, PaquetePortalesScreen(repositorio: r!, empresaId: _empresa, hoy: DateTime(2026, 12, 27)));

      await tester.tap(find.byKey(const Key('paquete-nombres')));
      await tester.pumpAndSettle();
      // El ejemplo usa un documento que sí está en el mes, no uno fijo.
      expect(find.text('Así se verá: LDH190312AB4_Opiniones-del-SAT-IMSS-e-Infonavit_2026-11.pdf'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paquete-agregar-cliente')));
      await tester.pumpAndSettle();
      expect(find.text('Así se verá: LDH190312AB4_Opiniones-del-SAT-IMSS-e-Infonavit_2026-11_Grupo-Industrial-Demo.pdf'), findsOneWidget);
      expect(find.text('Usar sólo esta vez'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('paquete-forma-nombre')), 'Portal de Grupo Industrial');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('paquete-forma-aceptar')));
      await espera(tester);
      final guardar = pedidos.lastWhere((p) => p.url.path.endsWith('/portal-profiles') && p.method == 'POST');
      final j = cuerpo(guardar);
      expect(j['name'], 'Portal de Grupo Industrial');
      expect(j['linkId'], _liga);
      expect(j['filePattern'], ['rfc', 'documento', 'periodo', 'cliente']);
      expect(j['includeSalary'], isFalse);
    });

    testWidgets('una forma archivada pasa a su propia pestaña', (tester) async {
      final pedidos = <http.Request>[];
      final r = await tester.runAsync(() => repo(servidor(pedidos)));
      await pintar(tester, PaquetePortalesScreen(repositorio: r!, empresaId: _empresa, hoy: DateTime(2026, 12, 27)));

      await tester.tap(find.byKey(const Key('paquete-formas')));
      await tester.pumpAndSettle();
      expect(find.text('Activas (1)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paquete-archivar-$_forma')));
      await tester.pumpAndSettle();
      // Primero pregunta; «Cancelar» no archiva.
      expect(find.byKey(const Key('paquete-archivar-confirmar')), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(pedidos.any((p) => p.url.path.endsWith('/archive')), isFalse);
      await tester.tap(find.byKey(const Key('paquete-archivar-$_forma')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('paquete-archivar-si')));
      await espera(tester);
      expect(pedidos.any((p) => p.url.path.endsWith('/portal-profiles/$_forma/archive')), isTrue);
      expect(find.text('Archivadas (1)'), findsOneWidget);
      expect(find.byKey(const Key('paquete-forma-$_forma')), findsNothing);
      await tester.tap(find.text('Archivadas (1)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paquete-forma-$_forma')), findsOneWidget);

      // Y se puede regresar a «Activas».
      await tester.tap(find.byKey(const Key('paquete-regresar-$_forma')));
      await espera(tester);
      expect(pedidos.any((p) => p.url.path.endsWith('/portal-profiles/$_forma/restore')), isTrue);
      expect(find.text('Activas (1)'), findsOneWidget);
      expect(find.text('Archivadas (0)'), findsOneWidget);
    });

    testWidgets('sin clientes en Cumple explica que el apartado es para proveedores', (tester) async {
      final pedidos = <http.Request>[];
      final r = await tester.runAsync(() => repo(servidor(pedidos, sinClientes: true)));
      await pintar(tester, PaquetePortalesScreen(repositorio: r!, empresaId: _empresa, hoy: DateTime(2026, 12, 27)));

      expect(find.byKey(const Key('paquete-para-proveedores')), findsOneWidget);
      expect(find.text('Este apartado es para proveedores'), findsOneWidget);
      expect(find.textContaining('Le falta'), findsNothing);
      expect(pedidos.any((p) => p.url.path.endsWith('/preview')), isFalse);
    });
  });
}

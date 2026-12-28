import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/conservacion.dart';
import 'package:riseg_one/features/cumple/web/presentation/documentos_del_proveedor.dart';
import 'package:riseg_one/features/cumple/web/presentation/lo_que_guardamos.dart';
import 'package:riseg_one/features/cumple/web/presentation/inicio_cumple_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-13 · guardar 5 años: «Se guarda hasta…» en los documentos y el aviso de lo que se
/// borrará pronto. Datos inventados.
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
const _liga = '0193f0a0-0000-7000-8000-0000000000c1';

Map<String, dynamic> _renglon(String id, String docs, String status, {String basis = 'periodo', String? hasta, String? desde, String? borrado, String? liga, String? proveedor, String? cliente, String? periodo}) => {
  'fileId': id,
  'documents': docs,
  'basisKind': basis,
  'keepUntil': hasta,
  'deletesFrom': desde,
  'noticeSent': desde != null,
  'status': status,
  'purgedAt': borrado,
  'linkId': liga,
  'supplierName': proveedor,
  'clientName': cliente,
  'period': periodo,
};

final _delProveedor = {
  'items': [
    _renglon('f1', 'imss_pago', 'guardado', hasta: '2032-04-30'),
    _renglon('f2', 'acta_constitutiva', 'vigente', basis: 'empresa'),
    _renglon('f3', 'factura_servicio', 'por_borrar', hasta: '2026-04-30', desde: '2027-02-25'),
    _renglon('f4', 'firma: Contrato 2020', 'conservar', basis: 'empresa'),
    _renglon('f5', 'sat_opinion', 'borrado', hasta: '2025-04-30', borrado: '2025-07-01T08:00:00Z'),
  ],
};

final _porBorrar = {
  'noticeDays': 60,
  'items': [
    for (var i = 0; i < 3; i++)
      _renglon('a$i', 'factura_servicio', 'por_borrar', hasta: '2026-04-30', desde: '2027-02-25', liga: _liga, proveedor: 'Limpieza Demo Horizonte'),
    _renglon('b1', 'imss_pago', 'por_borrar', hasta: '2026-04-30', desde: '2027-03-01', liga: 'otra', proveedor: 'Mantenimiento Demo Sur'),
  ],
};

http.Response _json(Object cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2027, 1, 14, 12);

  Future<ApiClientAutenticado> api(http.Response Function(http.Request p) responder) async {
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
            'displayName': 'Ana Demo',
            'email': 'ana@demo.mx',
          });
        }
        return responder(p);
      }),
      logger: AppLogger.console(),
    );
    final gestor = GestorDeSesion(api: AuthApi(desnudo), almacen: _Almacen(), logger: AppLogger.console(), ahora: () => t0);
    addTearDown(gestor.dispose);
    await gestor.iniciarSesion(email: 'ana@demo.mx', password: 'x');
    return ApiClientAutenticado(cliente: desnudo, gestor: gestor);
  }

  void pantallaGrande(WidgetTester tester) {
    tester.view.physicalSize = const Size(1800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('los datos', () {
    test('la fecha se lee como día, sin hora ni zona', () {
      expect(diaDeConservacion('2032-04-30')?.enTexto, '2032-04-30');
      expect(diaDeConservacion('2025-07-01T08:00:00Z')?.enTexto, '2025-07-01');
      expect(diaDeConservacion(null), isNull);
    });

    test('cada estado dice lo que pide el contrato', () {
      final l = ListaDeGuardado.deJson(_delProveedor);
      expect([for (final a in l.archivos) a.enPalabras], [
        'Se guarda hasta el 30/abr/2032',
        'Se guarda mientras siga vigente',
        'Se borra desde el 25/feb/2027',
        'SEVENTRA lo conserva',
        'Se borró el 1/jul/2025',
      ]);
      expect(l.vivos, hasLength(4));
      expect(l.borrados.single.sePuedeBajar, isFalse);
    });

    test('los códigos se traducen con el catálogo y, si no, se leen', () {
      expect(nombreDeDocumentos('imss_pago, sat_opinion', {'imss_pago': 'Pago del IMSS'}), 'Pago del IMSS, Sat opinion');
      expect(nombreDeDocumentos('firma: Contrato 2020'), 'Firma: Contrato 2020');
      expect(nombreDeDocumentos('cumple.entrega'), 'Archivo sin colocar en un documento');
    });

    test('si el servidor manda documentNames, se usan tal cual; si no, el código legible', () {
      final l = ListaDeGuardado.deJson({
        'items': [
          {..._renglon('n1', 'imss_pago, sat_opinion', 'guardado'), 'documentNames': ['Pago del IMSS', 'Opinión del SAT']},
          {..._renglon('n2', 'imss_pago', 'guardado'), 'documentNames': 'Pago del IMSS'},
          {..._renglon('n3', 'factura_servicio', 'guardado'), 'documentNames': []},
          _renglon('n4', 'factura_servicio', 'guardado'),
        ],
      });
      expect([for (final a in l.archivos) a.nombre({'factura_servicio': 'Factura del servicio'})], [
        'Pago del IMSS, Opinión del SAT',
        'Pago del IMSS',
        'Factura del servicio',
        'Factura del servicio',
      ]);
      expect(l.archivos.last.nombre(), 'Factura servicio');
    });

    test('con supplierFileId se une con la tabla de documentos y manda lo que se borra antes', () {
      final l = ListaDeGuardado.deJson({
        'items': [
          {..._renglon('x1', 'imss_pago', 'guardado', hasta: '2032-04-30'), 'supplierFileId': 's1'},
          {..._renglon('x2', 'imss_pago', 'por_borrar', hasta: '2026-04-30', desde: '2027-02-25'), 'supplierFileId': 's2'},
          _renglon('x3', 'imss_pago', 'guardado', hasta: '2031-04-30'),
        ],
      });
      expect(l.porArchivoDelProveedor.keys, ['s1', 's2']);
      expect(elQueManda(l.porArchivoDelProveedor.values)?.archivoId, 'x2');
      expect(elQueManda([l.archivos[0], l.archivos[2]])?.archivoId, 'x3');
      expect(elQueManda(const []), isNull);
    });

    test('lo que se borra pronto se junta por proveedor', () {
      final g = ListaDeGuardado.deJson(_porBorrar).gruposPorBorrar;
      expect(g, hasLength(2));
      expect(g.first.enPalabras, '3 archivos · se borran desde el 25/feb/2027');
    });

    test('la nota usa el plazo y el fundamento del servidor', () {
      final l = ListaDeGuardado.deJson({'years': 7, 'legalBasis': 'CFF art. 30', 'items': []});
      expect(l.nota, contains('7 años'));
      expect(l.nota, contains('(CFF art. 30)'));
      expect(ListaDeGuardado.deJson({'items': []}).nota, contains('el plazo que pide la ley'));
    });
  });

  testWidgets('la ficha dice hasta cuándo se guarda cada archivo y deja bajarlo', (tester) async {
    pantallaGrande(tester);
    final pedidos = <String>[];
    final cliente = await api((p) {
      pedidos.add(p.url.path);
      if (p.url.path.endsWith('/suppliers/$_liga/retention')) return _json(_delProveedor);
      if (p.url.path.endsWith('/retention/f3/content')) {
        return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf', 'content-disposition': 'attachment; filename="factura.pdf"'});
      }
      return http.Response('{}', 404);
    });
    final abiertos = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TarjetaDeGuardado(
              repositorio: CumpleRepositorioHttp(cliente),
              empresaId: _empresa,
              ligaId: _liga,
              abrir: (a) => abiertos.add(a.nombre),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Se guarda hasta el 30/abr/2032'), findsOneWidget);
    expect(find.text('Se borra desde el 25/feb/2027'), findsOneWidget);
    expect(find.text('SEVENTRA lo conserva'), findsOneWidget);
    expect(find.text('Se borró el 1/jul/2025'), findsNothing);
    expect(find.byKey(const Key('cumple-guardado-nota')), findsOneWidget);

    await tester.tap(find.byKey(const Key('cumple-guardado-bajar-f3')));
    await tester.pumpAndSettle();
    expect(pedidos.last, endsWith('/suppliers/$_liga/retention/f3/content'));
    expect(abiertos, ['factura.pdf']);

    await tester.tap(find.text('Borrados (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Se borró el 1/jul/2025'), findsOneWidget);
    expect(find.byKey(const Key('cumple-guardado-bajar-f5')), findsNothing);
  });

  testWidgets('la tabla de documentos de la ficha lleva «SE GUARDA HASTA» sólo si viene supplierFileId', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) {
      if (p.url.path.endsWith('/suppliers/$_liga/documents')) {
        return _json([
          {
            'id': 'd1', 'ruleCode': 'imss_pago', 'ruleName': 'Pago del IMSS', 'period': '2026-11', 'scope': 'empresa', 'status': 'listo',
            'files': [{'supplierFileId': 's1', 'fileName': 'sua.pdf', 'pieceName': 'SUA', 'acceptedAt': '2026-12-10T10:00:00Z'}],
          },
          {
            'id': 'd2', 'ruleCode': 'factura_servicio', 'ruleName': 'Factura del servicio', 'period': '2026-11', 'scope': 'empresa', 'status': 'listo',
            'files': [{'supplierFileId': 's9', 'fileName': 'factura.pdf', 'pieceName': 'Factura', 'acceptedAt': '2026-12-10T10:00:00Z'}],
          },
        ]);
      }
      return http.Response('{}', 404);
    });
    final repo = CumpleRepositorioHttp(cliente);
    Widget tabla(Map<String, ArchivoGuardado> g) => MaterialApp(
      theme: MarcaSeventra.tema(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: DocumentosDelProveedor(repositorio: repo, empresaId: _empresa, ligaId: _liga, guardado: g, hoy: DateTime(2026, 12, 20)),
        ),
      ),
    );

    await tester.pumpWidget(tabla(const {}));
    await tester.pumpAndSettle();
    expect(find.text('Pago del IMSS'), findsOneWidget);
    expect(find.text('SE GUARDA HASTA'), findsNothing);

    final g = ListaDeGuardado.deJson({
      'items': [{..._renglon('x1', 'imss_pago', 'guardado', hasta: '2032-04-30'), 'supplierFileId': 's1'}],
    }).porArchivoDelProveedor;
    await tester.pumpWidget(tabla(g));
    await tester.pumpAndSettle();
    expect(find.text('SE GUARDA HASTA'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('documentos-guarda-d1'))).data, 'Se guarda hasta el 30/abr/2032');
    expect(tester.widget<Text>(find.byKey(const Key('documentos-guarda-d2'))).data, '—');
  });

  testWidgets('el proveedor ve su plazo y fundamento en la nota', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/retention')) {
        return _json({
          'noticeDays': 60,
          'years': 5,
          'legalBasis': 'CFF art. 30',
          'items': [
            _renglon('f1', 'imss_pago', 'guardado', hasta: '2032-04-30', cliente: 'Corporativo Demo Norte', periodo: '2026-12-01'),
            _renglon('f6', 'imss_pago', 'guardado', hasta: '2032-04-30', cliente: 'Corporativo Demo Norte', periodo: '2026-11-01'),
            _renglon('f2', 'acta_constitutiva', 'vigente', basis: 'empresa'),
          ],
        });
      }
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TarjetaDeGuardado(repositorio: CumpleRepositorioHttp(cliente), empresaId: _empresa, nombres: const {'imss_pago': 'Pago del IMSS'}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lo que guardamos'), findsOneWidget);
    expect(find.text('Pago del IMSS'), findsNWidgets(2));
    expect(find.textContaining('5 años desde que vence la declaración anual'), findsOneWidget);
    // Dos pagos iguales se distinguen por el cliente y el mes.
    expect(find.text('Corporativo Demo Norte · De diciembre 2026'), findsOneWidget);
    expect(find.text('Corporativo Demo Norte · De noviembre 2026'), findsOneWidget);
    expect(find.text('De la empresa'), findsWidgets);
  });

  testWidgets('el Inicio avisa lo que se va a borrar y lleva a los documentos', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) {
      final ruta = p.url.path;
      if (ruta.endsWith('/cumple/retention/expiring')) return _json(_porBorrar);
      if (ruta.endsWith('/cumple/suppliers') || ruta.endsWith('/cumple/supplier-invitations')) return _json({'items': []});
      return http.Response('{}', 404);
    });
    var abiertos = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: InicioCumpleScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          empresaNombre: 'Grupo Industrial Demo',
          veProveedores: true,
          veClientes: false,
          alAbrirVigentes: () => abiertos++,
          alAbrirInvitaciones: () {},
          alAbrirClientes: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Se van a borrar 4 archivos'), findsOneWidget);
    expect(find.text('• Limpieza Demo Horizonte: 3 archivos · se borran desde el 25/feb/2027'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cumple-aviso-conservacion-ver')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cumple-por-borrar-dialogo')), findsOneWidget);
    expect(find.byKey(const Key('cumple-guardado-bajar-b1')), findsOneWidget);
    expect(abiertos, 0);
  });

  testWidgets('sin nada por borrar, o si la consulta falla, no hay aviso', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) => http.Response('{}', 500));

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: InicioCumpleScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          empresaNombre: 'Grupo Industrial Demo',
          veProveedores: false,
          veClientes: true,
          alAbrirVigentes: () {},
          alAbrirInvitaciones: () {},
          alAbrirClientes: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cumple-aviso-conservacion')), findsNothing);
  });
}

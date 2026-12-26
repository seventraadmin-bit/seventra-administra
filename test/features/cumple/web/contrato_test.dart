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
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/contrato.dart';
import 'package:riseg_one/features/cumple/web/presentation/contrato_del_proveedor.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-8A · «Revisa lo que leímos de tu contrato» del proveedor. Datos inventados.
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

/// Un PNG de 1×1, para que la hoja tenga bytes.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

http.Response _json(Object cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, Object?> contrato({
  String status = 'por_confirmar',
  bool imagen = true,
  String outcome = 'dudoso',
  String? nota,
}) => {
  'linkId': _liga,
  'clientName': 'Corporativo Ejemplo',
  'serviceName': 'Limpieza de oficinas',
  'status': status,
  'reading': {
    'reader': imagen ? 'escaneo' : 'texto',
    'pagesTotal': 4,
    'pagesRead': 4,
    'confidence': 78,
    'outcome': outcome,
    'readAt': '2027-01-04T09:00:00-06:00',
  },
  'pages': [
    {'page': 1, 'hasImage': imagen},
    {'page': 4, 'hasImage': imagen},
  ],
  'fields': [
    {'code': 'client_rfc', 'read': 'CEJ180214KL3', 'value': 'CEJ180214KL3', 'page': 1, 'box': [0.1, 0.1, 0.3, 0.03], 'sure': true},
    {'code': 'supplier_rfc', 'read': 'LHO190312AB1', 'value': 'LHO190312AB1', 'page': 1, 'box': [0.5, 0.15, 0.3, 0.03], 'sure': true},
    {
      'code': 'repse_folio',
      'read': '48218',
      'value': '48218',
      'page': 1,
      'box': [0.4, 0.3, 0.2, 0.03],
      'sure': false,
      'hint': 'Tu padrón dice 48213',
    },
    {'code': 'approx_workers', 'read': '12', 'value': '12', 'page': 1, 'box': [0.3, 0.4, 0.3, 0.03], 'sure': true, 'hint': 'Hoy tienes 11 en el servicio'},
    {'code': 'valid_from', 'read': '2027-01-01', 'value': '2027-01-01', 'page': 1, 'box': [0.2, 0.5, 0.2, 0.03], 'sure': true},
    {'code': 'valid_until', 'read': '2027-12-31', 'value': '2027-12-31', 'page': 1, 'box': [0.5, 0.5, 0.2, 0.03], 'sure': true},
    {'code': 'signed', 'read': null, 'value': null, 'page': null, 'box': null, 'sure': false, 'hint': '¿Está firmado por las dos partes?'},
    {'code': 'purpose', 'read': 'Limpieza de oficinas y áreas comunes', 'value': 'Limpieza de oficinas y áreas comunes', 'page': 1, 'box': null, 'sure': true},
  ],
  'padronFolio': '48213',
  'workersInService': 11,
  'reviewNote': nota,
  'reviewDueAt': status == 'en_revision' ? '2027-01-05T18:00:00-06:00' : null,
  'confirmedAt': null,
  'confirmedBy': null,
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2027, 1, 4, 12);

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

  Future<void> pintar(
    WidgetTester tester,
    http.Response Function(http.Request p) responder, {
    Size tamano = const Size(1600, 1400),
    Widget Function(CumpleRepositorioHttp r)? cuerpo,
    VoidCallback? alVer,
    GuardiaDeSalida? guardia,
  }) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cliente = await api(responder);
    final repo = CumpleRepositorioHttp(cliente);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: cuerpo?.call(repo) ??
              RevisaTuContrato(
                repositorio: repo,
                empresaId: _empresa,
                ligaId: _liga,
                alVerElContrato: alVer,
                guardia: guardia,
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  http.Response hoja(http.Request p) =>
      http.Response.bytes(_png, 200, headers: {'content-type': 'image/jpeg'});

  test('lee el contrato: datos, cajas, hojas y lo que se manda', () {
    final c = ContratoDelServicio.deJson(contrato());
    expect((c.estado, c.porConfirmar, c.tieneImagen, c.folioDelPadron, c.personasEnElServicio), ('por_confirmar', true, true, '48213', 11));
    expect(c.dato(CampoDelContrato.folio)?.caja, [0.4, 0.3, 0.2, 0.03]);
    expect(c.dato(CampoDelContrato.folio)?.seguro, isFalse);
    expect(c.dato(CampoDelContrato.objeto)?.caja, isNull);
    expect(c.lectura?.noSePudoLeer, isFalse);
    expect(ContratoDelServicio.deJson(contrato(outcome: 'ilegible')).lectura?.noSePudoLeer, isTrue);
    expect(
      const ConfirmacionDelContrato(firmado: true, folio: '48213', trabajadores: 12, desde: '2027-01-01').aJson(),
      containsPair('signed', true),
    );
    expect(CampoDelContrato.vanARevision, contains(CampoDelContrato.folio));
  });

  testWidgets('enseña la hoja con sus marcas y cada dato con su aviso', (tester) async {
    final pedidas = <String>[];
    await pintar(tester, (p) {
      pedidas.add(p.url.path);
      if (p.url.path.endsWith('/contract')) return _json(contrato());
      if (p.url.path.contains('/contract/pages/')) return hoja(p);
      return _json({}, 404);
    });

    expect(find.text('Revisa lo que leímos de tu contrato'), findsOneWidget);
    expect(find.textContaining('Corporativo Ejemplo › Limpieza de oficinas'), findsOneWidget);
    expect(find.byKey(const Key('cumple-contrato-hoja')), findsOneWidget);
    expect(find.byKey(const Key('cumple-contrato-cajas')), findsOneWidget);
    expect(pedidas.where((x) => x.endsWith('/contract/pages/1')), hasLength(1));
    // Seguro → «Leído»; dudoso → «No estoy seguro», con lo que dice el padrón.
    final folio = find.byKey(const Key('cumple-contrato-dato-repse_folio'));
    expect(find.descendant(of: folio, matching: find.text('No estoy seguro')), findsOneWidget);
    expect(find.descendant(of: folio, matching: find.text('Tu padrón dice 48213')), findsOneWidget);
    final hasta = find.byKey(const Key('cumple-contrato-dato-valid_until'));
    expect(find.descendant(of: hasta, matching: find.text('Leído')), findsOneWidget);
    expect(find.descendant(of: hasta, matching: find.text('31/dic/2027')), findsOneWidget);
    expect(find.text('Hoja 1 de 4'), findsOneWidget);

    // A la última hoja.
    await tester.tap(find.byKey(const Key('cumple-contrato-hoja-siguiente')));
    await tester.pumpAndSettle();
    expect(find.text('Hoja 4 de 4'), findsOneWidget);
    expect(pedidas.where((x) => x.endsWith('/contract/pages/4')), hasLength(1));
  });

  testWidgets('corrige el folio, dice que está firmado y lo manda a revisar', (tester) async {
    Map<String, dynamic>? mandado;
    final guardia = GuardiaDeSalida();
    await pintar(guardia: guardia, tester, (p) {
      if (p.url.path.endsWith('/contract') && p.method == 'PUT') {
        mandado = jsonDecode(p.body) as Map<String, dynamic>;
        return _json(contrato(status: 'en_revision'));
      }
      if (p.url.path.endsWith('/contract')) return _json(contrato());
      if (p.url.path.contains('/contract/pages/')) return hoja(p);
      return _json({}, 404);
    });

    // Sin decir si está firmado, «Confirmar los datos» no se puede pulsar.
    final boton = tester.widget<RisegButton>(find.byKey(const Key('cumple-contrato-confirmar')));
    expect(boton.onPressed, isNull);
    expect(find.text('Contesta esto para poder confirmar.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cumple-contrato-corregir-repse_folio')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cumple-contrato-campo')).last, '48213');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final folio = find.byKey(const Key('cumple-contrato-dato-repse_folio'));
    expect(find.descendant(of: folio, matching: find.text('Corregido')), findsOneWidget);
    // D-56: lo corregido y sin confirmar no se pierde sin preguntar.
    expect(guardia.hayCambiosSinGuardar, isTrue);
    expect(guardia.queSePierde, contains('contrato'));

    await tester.tap(find.byKey(const Key('cumple-contrato-firmado-si')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cumple-contrato-confirmar')));
    await tester.pumpAndSettle();

    expect(mandado, isNotNull);
    expect(mandado!['repseFolio'], '48213');
    expect(mandado!['signed'], true);
    expect(mandado!['approxWorkers'], 12);
    expect(mandado!['validUntil'], '2027-12-31');
    expect(mandado!['clientRfc'], 'CEJ180214KL3');
    expect(guardia.hayCambiosSinGuardar, isFalse);
    expect(find.textContaining('SEVENTRA lo revisará en un día hábil'), findsOneWidget);
    expect(mandado, isNotNull);
    expect(find.textContaining('SEVENTRA está revisando los datos que corregiste'), findsOneWidget);
  });

  testWidgets('un PDF con texto no pide hojas y ofrece «Ver el contrato»', (tester) async {
    final pedidas = <String>[];
    var visto = false;
    await pintar(
      tester,
      (p) {
        pedidas.add(p.url.path);
        if (p.url.path.endsWith('/contract')) return _json(contrato(imagen: false, outcome: 'leido'));
        return _json({}, 404);
      },
      alVer: () => visto = true,
    );
    expect(find.byKey(const Key('cumple-contrato-sin-imagen')), findsOneWidget);
    expect(pedidas.any((x) => x.contains('/pages/')), isFalse);
    expect(find.textContaining('Leímos tu contrato (4 hojas)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cumple-contrato-ver')));
    expect(visto, isTrue);
  });

  testWidgets('lo que no se pudo leer y lo que SEVENTRA pide corregir se dicen claro', (tester) async {
    await pintar(tester, (p) {
      if (p.url.path.endsWith('/contract')) {
        return _json(contrato(outcome: 'ilegible', nota: 'La vigencia dice 2026, no 2027.'));
      }
      if (p.url.path.contains('/contract/pages/')) return hoja(p);
      return _json({}, 404);
    });
    expect(find.text('SEVENTRA te pide corregir: La vigencia dice 2026, no 2027.'), findsOneWidget);
    expect(find.textContaining('No pudimos leer tu contrato (4 hojas)'), findsOneWidget);
  });

  testWidgets('en pantalla angosta la hoja va arriba y los datos abajo', (tester) async {
    await pintar(
      tester,
      (p) {
        if (p.url.path.endsWith('/contract')) return _json(contrato());
        if (p.url.path.contains('/contract/pages/')) return hoja(p);
        return _json({}, 404);
      },
      tamano: const Size(700, 2400),
    );
    final hojaArriba = tester.getTopLeft(find.byKey(const Key('cumple-contrato-hoja'))).dy;
    final datoAbajo = tester.getTopLeft(find.byKey(const Key('cumple-contrato-dato-client_rfc'))).dy;
    expect(hojaArriba, lessThan(datoAbajo));
  });

  testWidgets('el aviso sólo sale cuando hay algo que revisar y abre la pantalla', (tester) async {
    var estado = 'por_confirmar';
    await pintar(
      tester,
      (p) {
        if (p.url.path.endsWith('/contract')) return _json(contrato(status: estado));
        if (p.url.path.contains('/contract/pages/')) return hoja(p);
        return _json({}, 404);
      },
      cuerpo: (r) => Column(
        children: [AvisoDelContrato(repositorio: r, empresaId: _empresa, ligaId: _liga)],
      ),
    );
    expect(find.text('Revisa lo que leímos de tu contrato y confírmalo.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cumple-contrato-abrir')));
    await tester.pumpAndSettle();
    expect(find.text('Revisa lo que leímos de tu contrato'), findsOneWidget);
    expect(find.text('Contrato firmado'), findsOneWidget);

    estado = 'sin_contrato';
    await pintar(
      tester,
      (p) => p.url.path.endsWith('/contract') ? _json(contrato(status: estado)) : _json({}, 404),
      cuerpo: (r) => Column(children: [AvisoDelContrato(repositorio: r, empresaId: _empresa, ligaId: _liga)]),
    );
    expect(find.byKey(const Key('cumple-contrato-aviso')), findsNothing);

    // Si el servidor no lo sabe todavía (404), no se pinta nada.
    await pintar(
      tester,
      (p) => _json({'title': 'No existe'}, 404),
      cuerpo: (r) => Column(children: [AvisoDelContrato(repositorio: r, empresaId: _empresa, ligaId: _liga)]),
    );
    expect(find.byKey(const Key('cumple-contrato-aviso')), findsNothing);
  });
}

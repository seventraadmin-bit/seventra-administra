import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/archivos/elegir_archivo.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/datos/firma_publica_repositorio.dart';
import 'package:riseg_one/features/cumple/web/modelos/cumple.dart';
import 'package:riseg_one/features/cumple/web/modelos/firma.dart';
import 'package:riseg_one/features/cumple/web/presentation/contratos_firmados.dart';
import 'package:riseg_one/features/cumple/web/presentation/firma_de_contratos.dart';
import 'package:riseg_one/features/cumple/web/presentation/firmar_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/lienzo_de_firma.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// FIRMA DE CONTRATOS · la web: la tarjeta del cliente, el formulario, el detalle, el lado del
/// proveedor y la página pública de quien firma. Nombres y correos inventados.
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
const _envio = '0193f0a0-0000-7000-8000-0000000000e1';

http.Response _json(Object? cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, Object?> _firmante(int orden, String nombre, String correo, String parte, String estado, {String? firmo}) => {
  'order': orden,
  'name': nombre,
  'email': correo,
  'party': parte,
  'status': estado,
  'notifiedAt': '2026-12-27T16:00:00Z',
  'signedAt': firmo,
};

Map<String, Object?> _detalle({String estado = 'enviado', bool gestiona = true}) => {
  'id': _envio,
  'linkId': _liga,
  'title': 'Contrato limpieza 2027',
  'status': estado,
  'mode': 'secuencial',
  'pages': 14,
  'originalSha256': '3f9a00112233445566778899aabbccddeeff00112233445566778899aabc21e',
  'createdAt': '2026-12-27T15:50:00Z',
  'sentAt': '2026-12-27T16:00:00Z',
  'expiresAt': '2027-01-11T16:00:00Z',
  'completedAt': estado == 'firmado' ? '2026-12-27T19:40:00Z' : null,
  'cancelReason': estado == 'cancelado' ? 'Cambió el precio' : null,
  'canManage': gestiona,
  'signers': [
    _firmante(1, 'Ana Torres', 'ana.torres@demo.mx', 'cliente', 'firmado', firmo: '2026-12-27T16:14:00Z'),
    _firmante(2, 'Jorge Salinas', 'jorge@limpiezademo.mx', 'proveedor', 'firmado', firmo: '2026-12-27T18:02:00Z'),
    _firmante(3, 'Laura Gómez', 'laura.gomez@demo.mx', 'testigo', estado == 'firmado' ? 'firmado' : 'notificado',
        firmo: estado == 'firmado' ? '2026-12-27T19:40:00Z' : null),
  ],
};

Map<String, Object?> _renglon(String id, String titulo, String estado, {int firmaron = 2, int firmantes = 3}) => {
  'id': id,
  'title': titulo,
  'status': estado,
  'createdAt': '2026-12-27T15:50:00Z',
  'sentAt': '2026-12-27T16:00:00Z',
  'expiresAt': '2027-01-11T16:00:00Z',
  'signersSigned': firmaron,
  'signersTotal': firmantes,
};

Map<String, Object?> _consulta({
  String estado = 'notificado',
  String envio = 'enviado',
  bool puede = true,
  String modo = 'secuencial',
}) => {
  'companyName': 'Grupo Industrial Demo',
  'hasLogo': false,
  'title': 'Contrato limpieza 2027',
  'pages': 14,
  'step': 2,
  'totalSteps': 3,
  'signerName': 'Jorge Salinas',
  'emailMasked': 'jo***@limpiezademo.mx',
  'party': 'proveedor',
  'status': estado,
  'requestStatus': envio,
  'canSign': puede,
  'mode': modo,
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
    return CumpleRepositorioHttp(ApiClientAutenticado(cliente: desnudo, gestor: gestor));
  }

  FirmaPublicaRepositorio publico(http.Response Function(http.Request p) responder, {String enlace = 'enlace-demo'}) =>
      FirmaPublicaRepositorio(
        ApiClient(config: config, cliente: MockClient((p) async => responder(p)), logger: AppLogger.console()),
        enlace,
      );

  Future<void> espera(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  Future<void> pintar(WidgetTester tester, Widget hijo) async {
    tester.view.physicalSize = const Size(1500, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: MarcaSeventra.tema(), home: Scaffold(body: SingleChildScrollView(child: hijo))));
    await espera(tester);
  }

  group('lo que se lee', () {
    test('el renglón dice cuántas firmas faltan, y cuenta solo si no viene el total', () {
      final e = EnvioAFirmar.deJson(_renglon('a', 'Contrato', 'enviado', firmaron: 1, firmantes: 3));
      expect(e.enQueVa, 'Faltan 2 firmas');
      expect(EnvioAFirmar.deJson(_renglon('b', 'X', 'enviado', firmaron: 2, firmantes: 3)).enQueVa, 'Falta 1 firma');
      expect(EnvioAFirmar.deJson(_renglon('c', 'X', 'firmado')).enQueVa, 'Contrato firmado');
      final contado = EnvioAFirmar.deJson({
        'id': 'd',
        'status': 'enviado',
        'signers': [
          {'status': 'firmado'},
          {'status': 'notificado'},
        ],
      });
      expect((contado.firmaron, contado.firmantes, contado.titulo), (1, 2, 'Contrato'));
      expect(EstadoDelEnvio.deCodigo('cancelado').esCancelado, isTrue);
    });

    test('el detalle ordena a los firmantes y sabe qué se puede hacer', () {
      final d = DetalleDelEnvio.deJson({
        ..._detalle(),
        'signers': (_detalle()['signers']! as List).reversed.toList(),
      });
      expect(d.firmantes.map((f) => f.orden), [1, 2, 3]);
      expect((d.firmaron, d.enQueVa, d.enCurso, d.sePuedeCancelar, d.puedeGestionar), (2, 'Falta 1 firma', true, true, true));
      expect(DetalleDelEnvio.deJson(_detalle(estado: 'firmado')).sePuedeCancelar, isFalse);
      expect(d.firmantes.last.estado, EstadoDelFirmante.notificado);
      expect(EstadoDelFirmante.deCodigo('no_firma'), EstadoDelFirmante.noFirma);
    });

    test('lo que se manda lleva orden, firmantes y si se envía', () {
      const e = EnvioPorMandar(
        titulo: '  Contrato 2027 ',
        orden: OrdenDeFirma.paralelo,
        enviar: true,
        firmantes: [FirmantePorMandar(nombre: ' Ana ', correo: 'ana@demo.mx ', parte: ParteQueFirma.cliente)],
      );
      expect(e.json, {
        'title': 'Contrato 2027',
        'mode': 'paralelo',
        'signers': [
          {'name': 'Ana', 'email': 'ana@demo.mx', 'party': 'cliente'},
        ],
        'send': true,
      });
      expect(const EnvioPorMandar(orden: OrdenDeFirma.secuencial, firmantes: [], enviar: false).json.containsKey('title'), isFalse);
    });

    test('lo que ve quien firma: lo del envío manda sobre lo del firmante', () {
      QueVeElFirmante ve(Map<String, Object?> j) => ConsultaDeFirma.deJson(j).queVe;
      expect(ve(_consulta()), QueVeElFirmante.firmar);
      expect(ve(_consulta(puede: false)), QueVeElFirmante.noEsTuTurno);
      expect(ve(_consulta(estado: 'firmado')), QueVeElFirmante.yaFirmaste);
      expect(ve(_consulta(estado: 'no_firma', envio: 'detenido')), QueVeElFirmante.noFirmaste);
      expect(ve(_consulta(envio: 'detenido')), QueVeElFirmante.detenido);
      expect(ve(_consulta(envio: 'cancelado')), QueVeElFirmante.cancelado);
      expect(ve(_consulta(envio: 'vencido')), QueVeElFirmante.vencido);
      expect(ve(_consulta(estado: 'firmado', envio: 'firmado')), QueVeElFirmante.contratoFirmado);
    });

    test('el enlace sale de la dirección #/firmar?t=…, y nada más', () {
      expect(enlaceDeFirma('/firmar?t=abc123'), 'abc123');
      expect(enlaceDeFirma('firmar?t=abc123'), 'abc123');
      expect(enlaceDeFirma('/firmar'), '');
      expect(enlaceDeFirma('/firmar?t=%20'), '');
      expect(enlaceDeFirma('/'), isNull);
      expect(enlaceDeFirma(''), isNull);
      expect(enlaceDeFirma('/firmarx?t=1'), isNull);
      expect(enlaceDeFirma('/cumple/proveedores'), isNull);
    });
  });

  group('la imagen de la firma', () {
    testWidgets('dibujada, escrita o subida, sale un PNG de 600 × 200 o menos', (tester) async {
      final control = ControlDeLienzo();
      expect(control.vacio, isTrue);
      control.dibujarDePrueba();
      expect(control.vacio, isFalse);
      final png = await tester.runAsync(control.aPng);
      expect(png!.sublist(0, 4), [137, 80, 78, 71]);
      final escrita = await tester.runAsync(() => firmaEscritaPng('Jorge Salinas'));
      expect(escrita!.sublist(0, 4), [137, 80, 78, 71]);
      final reducida = await tester.runAsync(() => imagenDeFirmaAPng(png));
      expect(reducida!.sublist(0, 4), [137, 80, 78, 71]);
      expect(await tester.runAsync(() => imagenDeFirmaAPng(Uint8List.fromList([1, 2, 3]))), isNull);
      control.limpiar();
      expect(control.vacio, isTrue);
    });
  });

  group('las rutas', () {
    test('mandar a firmar sube el PDF con los firmantes, y el resto va a sus rutas', () async {
      final pedidas = <String>[];
      String? cuerpo;
      final r = await repo((p) {
        pedidas.add('${p.method} ${p.url.path}');
        if (p.method == 'POST' && p.url.path.endsWith('/suppliers/$_liga/signatures')) {
          cuerpo = utf8.decode(p.bodyBytes, allowMalformed: true);
          return _json({'id': _envio}, 201);
        }
        if (p.url.path.endsWith('/signatures/$_envio')) return _json(_detalle());
        if (p.url.path.endsWith('/signatures')) return _json({'items': [_renglon(_envio, 'Contrato', 'enviado')]});
        if (p.url.path.endsWith('/original') || p.url.path.endsWith('/signed')) {
          return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
        }
        return _json(true);
      });

      final id = await r.mandarAFirmar(
        _empresa,
        _liga,
        nombre: 'contrato.pdf',
        bytes: Uint8List.fromList([37, 80, 68, 70]),
        envio: const EnvioPorMandar(
          orden: OrdenDeFirma.secuencial,
          enviar: true,
          firmantes: [FirmantePorMandar(nombre: 'Ana Torres', correo: 'ana.torres@demo.mx', parte: ParteQueFirma.cliente)],
        ),
      );
      expect(id.when(ok: (v) => v, failure: (f) => f.message), _envio);
      expect(cuerpo, contains('name="payload"'));
      expect(cuerpo, contains('"send":true'));
      expect(cuerpo, contains('name="file"'));

      expect((await r.enviosAFirmar(_empresa, _liga)).when(ok: (l) => l.length, failure: (_) => -1), 1);
      expect((await r.envioAFirmar(_empresa, _envio)).when(ok: (d) => d.firmantes.length, failure: (_) => -1), 3);
      await r.reenviarAFirmante(_empresa, _envio, 3);
      await r.cancelarEnvio(_empresa, _envio, 'Cambió el precio');
      await r.enviarBorrador(_empresa, _envio);
      final firmado = await r.contratoFirmado(_empresa, _envio, 'Contrato');
      expect(firmado.when(ok: (a) => (a.tipo, a.nombre), failure: (f) => (f.message, '')), ('application/pdf', 'Contrato (firmado).pdf'));
      await r.contratosDelCliente(_empresa, _liga);
      await r.entregarComoMiContrato(_empresa, _liga, _envio);

      const base = '/api/v1/companies/$_empresa/cumple';
      expect(pedidas, containsAll([
        'POST $base/suppliers/$_liga/signatures',
        'GET $base/suppliers/$_liga/signatures',
        'GET $base/signatures/$_envio',
        'POST $base/signatures/$_envio/signers/3/resend',
        'POST $base/signatures/$_envio/cancel',
        'POST $base/signatures/$_envio/send',
        'GET $base/signatures/$_envio/signed',
        'GET $base/clients/$_liga/signatures',
        'POST $base/clients/$_liga/signatures/$_envio/deliver-as-contract',
      ]));
    });

    test('la página pública manda el enlace en el cuerpo, nunca en la dirección', () async {
      final pedidas = <http.Request>[];
      final r = publico((p) {
        pedidas.add(p);
        return p.url.path.endsWith('/lookup') ? _json(_consulta()) : _json(null, 204);
      }, enlace: 'secreto-1');
      await r.consultar();
      await r.pedirCodigo();
      await r.firmar(codigo: ' 481276 ', metodo: MetodoDeFirma.escrita, png: Uint8List.fromList([1, 2, 3]));
      await r.noFirmar(codigo: '481276', motivo: ' No estoy de acuerdo ');

      expect(pedidas.map((p) => '${p.method} ${p.url.path}'), [
        'POST /api/v1/signing/lookup',
        'POST /api/v1/signing/code',
        'POST /api/v1/signing/sign',
        'POST /api/v1/signing/decline',
      ]);
      for (final p in pedidas) {
        expect(p.url.toString(), isNot(contains('secreto-1')));
        expect(p.headers['authorization'], isNull);
        expect((jsonDecode(p.body) as Map)['token'], 'secreto-1');
      }
      final firma = jsonDecode(pedidas[2].body) as Map;
      expect((firma['code'], firma['method'], firma['image'], firma['accepted']), ('481276', 'escrita', base64Encode([1, 2, 3]), true));
      expect((jsonDecode(pedidas[3].body) as Map)['reason'], 'No estoy de acuerdo');
    });
  });

  group('la tarjeta del cliente', () {
    testWidgets('separa activos y cancelados; sin el permiso no se manda nada', (tester) async {
      final r = await tester.runAsync(
        () => repo(
          (p) => _json([
            _renglon('1', 'Contrato limpieza 2027', 'enviado'),
            _renglon('2', 'Anexo de precios', 'firmado', firmaron: 3),
            _renglon('3', 'Contrato viejo', 'cancelado'),
          ]),
        ),
      );
      await pintar(tester, FirmaDeContratos(repositorio: r!, empresaId: _empresa, ligaId: _liga, proveedorNombre: 'Limpieza Demo Horizonte'));

      expect(find.text('Activos (2)'), findsOneWidget);
      expect(find.text('Cancelados (1)'), findsOneWidget);
      expect(find.text('Contrato limpieza 2027'), findsOneWidget);
      expect(find.text('Falta 1 firma'), findsOneWidget);
      expect(find.text('Contrato viejo'), findsNothing);
      expect(find.byKey(const Key('firma-enviar-a-firmar')), findsNothing);

      await tester.tap(find.byKey(const Key('firma-tab-cancelados')));
      await tester.pumpAndSettle();
      expect(find.text('Contrato viejo'), findsOneWidget);
      expect(find.text('Contrato limpieza 2027'), findsNothing);
    });

    testWidgets('el formulario revisa lo que falta y manda el PDF con los firmantes en orden', (tester) async {
      String? cuerpo;
      var lecturas = 0;
      final r = await tester.runAsync(
        () => repo((p) {
          if (p.method == 'POST') {
            cuerpo = utf8.decode(p.bodyBytes, allowMalformed: true);
            return _json({'id': _envio}, 201);
          }
          lecturas++;
          return _json(lecturas == 1 ? <Object>[] : [_renglon(_envio, 'Contrato limpieza 2027', 'enviado', firmaron: 0)]);
        }),
      );
      await pintar(
        tester,
        FirmaDeContratos(
          repositorio: r!,
          empresaId: _empresa,
          ligaId: _liga,
          proveedorNombre: 'Limpieza Demo Horizonte',
          puedeMandar: true,
          elegirUno: (_) async => ArchivoElegido(nombre: 'Contrato limpieza 2027.pdf', bytes: Uint8List.fromList([37, 80, 68, 70])),
        ),
      );
      expect(find.text('Todavía no mandas contratos a firmar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('firma-enviar-a-firmar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('firma-formulario')), findsOneWidget);

      await tester.tap(find.byKey(const Key('firma-mandar')));
      await tester.pumpAndSettle();
      expect(find.text('Sube el contrato en PDF.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('firma-subir-pdf')));
      await tester.pumpAndSettle();
      expect(find.text('Contrato limpieza 2027.pdf'), findsOneWidget);

      await tester.tap(find.byKey(const Key('firma-mandar')));
      await tester.pumpAndSettle();
      expect(find.text('Escribe el nombre del firmante 1.'), findsOneWidget);

      await tester.enterText(find.descendant(of: find.byKey(const Key('firma-nombre-0')), matching: find.byType(TextField)), 'Ana Torres');
      await tester.enterText(find.descendant(of: find.byKey(const Key('firma-correo-0')), matching: find.byType(TextField)), 'ana.torres@demo.mx');
      await tester.enterText(find.descendant(of: find.byKey(const Key('firma-nombre-1')), matching: find.byType(TextField)), 'Jorge Salinas');
      await tester.enterText(find.descendant(of: find.byKey(const Key('firma-correo-1')), matching: find.byType(TextField)), 'ana.torres@demo.mx');
      await tester.tap(find.byKey(const Key('firma-mandar')));
      await tester.pumpAndSettle();
      expect(find.textContaining('correo repetido'), findsOneWidget);

      await tester.enterText(find.descendant(of: find.byKey(const Key('firma-correo-1')), matching: find.byType(TextField)), 'jorge@limpiezademo.mx');
      await tester.tap(find.byKey(const Key('firma-agregar-firmante')));
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: find.byKey(const Key('firma-nombre-2')), matching: find.byType(TextField)), 'Laura Gómez');
      await tester.enterText(find.descendant(of: find.byKey(const Key('firma-correo-2')), matching: find.byType(TextField)), 'laura.gomez@demo.mx');

      await tester.tap(find.byKey(const Key('firma-mandar')));
      await espera(tester);

      expect(cuerpo, contains('"mode":"secuencial"'));
      expect(cuerpo, contains('"send":true'));
      expect(cuerpo, contains('"title":"Contrato limpieza 2027"'));
      final orden = ['Ana Torres', 'Jorge Salinas', 'Laura Gómez'].map((n) => cuerpo!.indexOf(n)).toList();
      expect(orden, orderedEquals([...orden]..sort()));
      expect(cuerpo, contains('"party":"proveedor"'));
      expect(cuerpo, contains('"party":"testigo"'));
      expect(find.byKey(const Key('firma-formulario')), findsNothing);
      expect(find.textContaining('Le llegó el enlace a Ana Torres'), findsOneWidget);
      expect(find.text('Contrato limpieza 2027'), findsOneWidget);
    });

    testWidgets('el detalle enseña en qué va cada quien, reenvía y cancela con motivo', (tester) async {
      final pedidas = <String>[];
      String? motivo;
      final r = await tester.runAsync(
        () => repo((p) {
          pedidas.add('${p.method} ${p.url.path}');
          if (p.url.path.endsWith('/cancel')) motivo = (jsonDecode(p.body) as Map)['reason'] as String?;
          if (p.method == 'POST') return _json(true);
          if (p.url.path.endsWith('/signatures/$_envio')) return _json(_detalle());
          return _json([_renglon(_envio, 'Contrato limpieza 2027', 'enviado')]);
        }),
      );
      await pintar(
        tester,
        FirmaDeContratos(repositorio: r!, empresaId: _empresa, ligaId: _liga, proveedorNombre: 'Limpieza Demo Horizonte', puedeMandar: true),
      );

      await tester.tap(find.text('Contrato limpieza 2027'));
      await espera(tester);
      expect(find.byKey(const Key('firma-detalle')), findsOneWidget);
      expect(find.text('Ana Torres · Mi empresa'), findsOneWidget);
      expect(find.text('Jorge Salinas · Limpieza Demo Horizonte'), findsOneWidget);
      expect(find.text('Laura Gómez · Testigo'), findsOneWidget);
      expect(find.text('Firmó'), findsNWidgets(2));
      expect(find.text('Le llegó el enlace'), findsOneWidget);
      expect(find.byKey(const Key('firma-descargar-firmado')), findsNothing);

      await tester.tap(find.byKey(const Key('firma-reenviar-3')));
      await espera(tester);
      expect(pedidas, contains('POST /api/v1/companies/$_empresa/cumple/signatures/$_envio/signers/3/resend'));
      expect(find.textContaining('Le mandamos un enlace nuevo a Laura Gómez'), findsOneWidget);

      await tester.tap(find.byKey(const Key('firma-cancelar')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Cambió el precio');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Cancelar el envío').last);
      await espera(tester);
      expect(motivo, 'Cambió el precio');
    });

    testWidgets('firmado: se descarga; sin poder gestionar, no hay reenviar ni cancelar', (tester) async {
      final abiertos = <ArchivoParaAbrir>[];
      final r = await tester.runAsync(
        () => repo((p) {
          if (p.url.path.endsWith('/signed')) return http.Response.bytes([37, 80, 68, 70], 200);
          return _json(_detalle(estado: 'firmado', gestiona: false));
        }),
      );
      await pintar(
        tester,
        Builder(
          builder: (context) => DetalleDelEnvioAFirmar(
            repositorio: r!,
            empresaId: _empresa,
            envioId: _envio,
            proveedorNombre: 'Limpieza Demo Horizonte',
            puedeMandar: true,
            abrir: abiertos.add,
          ),
        ),
      );
      expect(find.text('Contrato firmado'), findsOneWidget);
      expect(find.byKey(const Key('firma-cancelar')), findsNothing);
      expect(find.byKey(const Key('firma-reenviar-3')), findsNothing);
      expect(find.textContaining('Huella del contrato original: 3f9a00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('firma-descargar-firmado')));
      await espera(tester);
      expect(abiertos.single.nombre, 'Contrato limpieza 2027 (firmado).pdf');
    });

    testWidgets('cancelado: quien no firmó sale «Ya no firma», no «Le llegó el enlace»', (tester) async {
      final r = await tester.runAsync(() => repo((p) => _json(_detalle(estado: 'cancelado'))));
      await pintar(
        tester,
        DetalleDelEnvioAFirmar(
          repositorio: r!,
          empresaId: _empresa,
          envioId: _envio,
          proveedorNombre: 'Limpieza Demo Horizonte',
          puedeMandar: true,
          abrir: (_) {},
        ),
      );
      expect(find.text('Ya no firma'), findsOneWidget);
      expect(find.text('Le llegó el enlace'), findsNothing);
      expect(find.text('Firmó'), findsNWidgets(2));
      expect(find.byKey(const Key('firma-reenviar-3')), findsNothing);
    });
  });

  group('el lado del proveedor', () {
    testWidgets('ve lo de sus clientes, descarga el firmado y lo entrega como su contrato', (tester) async {
      final pedidas = <String>[];
      final r = await tester.runAsync(
        () => repo((p) {
          pedidas.add('${p.method} ${p.url.path}');
          if (p.method == 'POST') return _json(true);
          return _json([
            {..._renglon(_envio, 'Contrato limpieza 2027', 'firmado', firmaron: 3), 'completedAt': '2026-12-27T19:40:00Z'},
            _renglon('e2', 'Anexo de horarios', 'enviado', firmaron: 1),
            _renglon('e3', 'Borrador que no ve', 'borrador'),
            _renglon('e4', 'Cancelado que no ve', 'cancelado'),
          ]);
        }),
      );
      final cliente = LigaDeCumple.deJson({
        'id': _liga,
        'clientCompanyName': 'Grupo Industrial Demo',
        'supplierName': 'Limpieza Demo Horizonte',
        'serviceDescription': 'Limpieza de oficinas',
        'status': 'active',
      });
      await pintar(tester, ContratosFirmados(repositorio: r!, empresaId: _empresa, clientes: [cliente]));

      expect(find.text('Contrato limpieza 2027'), findsOneWidget);
      expect(find.text('Anexo de horarios'), findsOneWidget);
      expect(find.text('Borrador que no ve'), findsNothing);
      expect(find.text('Cancelado que no ve'), findsNothing);
      expect(find.byKey(const Key('firma-entregar-e2')), findsNothing);

      await tester.tap(find.byKey(const Key('firma-entregar-$_envio')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entregar'));
      await espera(tester);
      expect(pedidas, contains('POST /api/v1/companies/$_empresa/cumple/clients/$_liga/signatures/$_envio/deliver-as-contract'));
      expect(find.text('Entregado'), findsOneWidget);
    });
  });

  group('la página de quien firma', () {
    Future<void> pintarPagina(WidgetTester tester, FirmaPublicaRepositorio r, {List<ArchivoParaAbrir>? abiertos}) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        FirmaPublicaApp(
          tema: MarcaSeventra.tema(),
          pantalla: FirmarScreen(
            repositorio: r,
            abrir: abiertos?.add ?? (_) {},
            aPng: (_) async => Uint8List.fromList([137, 80, 78, 71]),
          ),
        ),
      );
      await espera(tester);
    }

    testWidgets('pide el código, firma dibujando y queda en «Ya firmaste»', (tester) async {
      var firmado = false;
      Map<dynamic, dynamic>? firma;
      final abiertos = <ArchivoParaAbrir>[];
      final r = publico((p) {
        final ruta = p.url.path;
        if (ruta.endsWith('/lookup')) return _json(_consulta(estado: firmado ? 'firmado' : 'notificado'));
        if (ruta.endsWith('/document')) return http.Response.bytes([37, 80, 68, 70], 200);
        if (ruta.endsWith('/sign')) {
          firma = jsonDecode(p.body) as Map;
          firmado = true;
          return _json({'status': 'firmado'});
        }
        return http.Response('', 204);
      });
      await pintarPagina(tester, r, abiertos: abiertos);

      expect(find.text('Grupo Industrial Demo'), findsOneWidget);
      expect(find.text('Paso 2 de 3'), findsOneWidget);
      expect(find.text('14 páginas'), findsOneWidget);
      expect(find.text('Firmas como Jorge Salinas'), findsOneWidget);
      expect(find.text('GI'), findsOneWidget);
      expect(find.textContaining('SEVENTRA Cumple'), findsOneWidget);

      await tester.tap(find.byKey(const Key('firmar-leer')));
      await espera(tester);
      expect(abiertos.single.tipo, 'application/pdf');

      final boton = find.byKey(const Key('firmar-firmar'));
      ElevatedButton botonDeFirmar() => tester.widget<ElevatedButton>(find.descendant(of: boton, matching: find.byType(ElevatedButton)));
      expect(botonDeFirmar().onPressed, isNull);

      await tester.tap(find.byKey(const Key('firmar-pedir-codigo')));
      await espera(tester);
      expect(find.textContaining('jo***@limpiezademo.mx. Vale 10 minutos'), findsOneWidget);

      await tester.enterText(find.descendant(of: find.byKey(const Key('firmar-codigo')), matching: find.byType(TextField)), '48a1276');
      await tester.drag(find.byKey(const Key('firma-lienzo')), const Offset(200, 30));
      await tester.pumpAndSettle();
      expect(botonDeFirmar().onPressed, isNull, reason: 'falta aceptar');

      await tester.tap(find.byKey(const Key('firmar-acepto')));
      await tester.pumpAndSettle();
      expect(botonDeFirmar().onPressed, isNotNull);

      await tester.tap(boton);
      await espera(tester);
      expect((firma!['code'], firma!['method'], firma!['accepted'], firma!['token']), ('481276', 'dibujada', true, 'enlace-demo'));
      expect(find.byKey(const Key('firmar-ya-firmaste')), findsOneWidget);
      expect(find.byKey(const Key('firmar-firmar')), findsNothing);
    });

    testWidgets('«No voy a firmar» pide el código y el motivo', (tester) async {
      Map<dynamic, dynamic>? rechazo;
      final r = publico((p) {
        if (p.url.path.endsWith('/lookup')) {
          return _json(_consulta(estado: rechazo == null ? 'notificado' : 'no_firma', envio: rechazo == null ? 'enviado' : 'detenido'));
        }
        if (p.url.path.endsWith('/decline')) rechazo = jsonDecode(p.body) as Map;
        return http.Response('', 204);
      });
      await pintarPagina(tester, r);

      await tester.tap(find.byKey(const Key('firmar-no-firmo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('firmar-error')), findsOneWidget);

      await tester.enterText(find.descendant(of: find.byKey(const Key('firmar-codigo')), matching: find.byType(TextField)), '481276');
      await tester.tap(find.byKey(const Key('firmar-no-firmo')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'El precio no es el acordado');
      await tester.tap(find.widgetWithText(ElevatedButton, 'No firmo'));
      await espera(tester);
      expect((rechazo!['code'], rechazo!['reason']), ('481276', 'El precio no es el acordado'));
      expect(find.byKey(const Key('firmar-no-firmaste')), findsOneWidget);
    });

    testWidgets('escribir el nombre también es firma', (tester) async {
      Map<dynamic, dynamic>? firma;
      final r = publico((p) {
        if (p.url.path.endsWith('/lookup')) return _json(_consulta(estado: firma == null ? 'notificado' : 'firmado'));
        if (p.url.path.endsWith('/sign')) firma = jsonDecode(p.body) as Map;
        return http.Response('', 204);
      });
      await pintarPagina(tester, r);
      await tester.tap(find.byKey(const Key('firmar-metodo-escrita')));
      await tester.pumpAndSettle();
      expect(find.text('Jorge Salinas'), findsWidgets);
      await tester.enterText(find.descendant(of: find.byKey(const Key('firmar-codigo')), matching: find.byType(TextField)), '481276');
      await tester.tap(find.byKey(const Key('firmar-acepto')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('firmar-firmar')));
      await espera(tester);
      expect(firma!['method'], 'escrita');
    });

    testWidgets('todos a la vez: dice cuántos firman, no «Paso X de Y»', (tester) async {
      await pintarPagina(tester, publico((p) => p.url.path.endsWith('/lookup') ? _json(_consulta(modo: 'paralelo')) : http.Response('', 204)));
      expect(find.text('Firman 3 personas'), findsOneWidget);
      expect(find.textContaining('Paso '), findsNothing);
    });

    for (final (nombre, consulta, clave) in [
      ('no es su turno', _consulta(puede: false), 'firmar-no-es-tu-turno'),
      ('venció', _consulta(envio: 'vencido'), 'firmar-vencido'),
      ('se canceló', _consulta(envio: 'cancelado'), 'firmar-cancelado'),
      ('se detuvo', _consulta(envio: 'detenido'), 'firmar-detenido'),
      ('ya está firmado por todos', _consulta(estado: 'firmado', envio: 'firmado'), 'firmar-contrato-firmado'),
    ]) {
      testWidgets('cuando $nombre, lo dice y no deja firmar', (tester) async {
        await pintarPagina(tester, publico((p) => _json(consulta)));
        expect(find.byKey(Key(clave)), findsOneWidget);
        expect(find.byKey(const Key('firmar-firmar')), findsNothing);
      });
    }

    testWidgets('un enlace que ya no sirve lo dice en llano', (tester) async {
      await pintarPagina(tester, publico((p) => _json({'code': 'cumple_firma_enlace', 'message': 'no'}, 404)));
      expect(find.text('Este enlace ya no sirve'), findsOneWidget);
    });

    testWidgets('sin enlace en la dirección, explica de dónde se abre', (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        FirmaPublicaApp(
          tema: MarcaSeventra.tema(),
          pantalla: FirmarScreen(repositorio: publico((p) => _json(null)), hayEnlace: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Falta el enlace'), findsOneWidget);
    });
  });
}

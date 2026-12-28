// ENTRADA Y SEGURIDAD (28-dic-2026) · la entrada de la web con el código del correo,
// el bloqueo con su hora y el 429 humano. Imágenes m1, m3 y m4.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/design_system/components/riseg_button.dart';
import 'package:riseg_one/core/error/failure.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/usuarios/web/entrada/eleccion_de_producto_screen.dart';
import 'package:riseg_one/features/usuarios/web/entrada/textos_de_entrada.dart';
import 'package:riseg_one/features/usuarios/web/login_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

class _Almacen implements AlmacenSesionRemota {
  @override
  Future<CredencialRemota?> leer() async => null;

  @override
  Future<void> escribir(CredencialRemota credencial) async {}

  @override
  Future<void> borrar() async {}
}

http.Response _json(Object cuerpo, [int estatus = 200]) =>
    http.Response(jsonEncode(cuerpo), estatus, headers: {'content-type': 'application/json; charset=utf-8'});

final _sesion = {
  'status': 'ok',
  'accessToken': 'acceso',
  'accessExpiresAt': '2026-12-28T20:00:00Z',
  'refreshToken': 'refresco',
  'refreshExpiresAt': '2027-01-11T20:00:00Z',
  'identityId': 'id-1',
  'sessionId': 's-1',
  'displayName': 'Laura Méndez',
  'email': 'laura@ejemplo.mx',
};

const _reto = {
  'status': 'codigo_requerido',
  'challengeId': 'reto-1',
  'emailHint': 'l•••@ejemplo.mx',
  'expiresAt': '2026-12-28T18:10:00Z',
  'resendAfterSeconds': 60,
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  late List<http.Request> vistas;
  late int entradas;

  Future<GestorDeSesion> montar(
    WidgetTester tester,
    http.Response Function(http.Request) responder,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    vistas = [];
    entradas = 0;

    final gestor = GestorDeSesion(
      api: AuthApi(
        ApiClient(
          config: config,
          cliente: MockClient((p) async {
            vistas.add(p);
            return responder(p);
          }),
          logger: AppLogger.console(),
        ),
        cliente: 'web',
        etiquetaDeEquipo: 'Chrome en Windows',
      ),
      almacen: _Almacen(),
      logger: AppLogger.console(),
    );
    addTearDown(gestor.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: LoginWebScreen(gestor: gestor, alEntrar: () => entradas++),
      ),
    );
    await tester.pumpAndSettle();
    return gestor;
  }

  Future<void> entrar(WidgetTester tester) async {
    final campos = find.byType(EditableText);
    await tester.enterText(campos.at(0), 'laura@ejemplo.mx');
    await tester.enterText(campos.at(1), 'una-clave-larga');
    await tester.tap(find.widgetWithText(RisegButton, 'Iniciar sesión'));
    await tester.pump();
    await tester.pump();
  }

  Future<void> teclearCodigo(WidgetTester tester, String codigo) async {
    await tester.enterText(find.byKey(const Key('codigo_campo')), codigo);
    await tester.pump();
  }

  testWidgets('la entrada lleva la marca y manda client y deviceLabel', (tester) async {
    await montar(tester, (_) => _json(_sesion));
    expect(find.text('Entra a tu cuenta'), findsOneWidget);

    await entrar(tester);
    final cuerpo = jsonDecode(vistas.single.body) as Map;
    expect(cuerpo['client'], 'web');
    expect(cuerpo['deviceLabel'], 'Chrome en Windows');
    expect(entradas, 1);
  });

  testWidgets('con código: pide las 6 cifras, recuerda el equipo y entra', (tester) async {
    final gestor = await montar(tester, (p) => p.url.path.endsWith('/auth/login') ? _json(_reto) : _json(_sesion));
    await entrar(tester);
    await tester.pump();

    expect(find.byKey(const Key('codigo_pantalla')), findsOneWidget);
    expect(find.textContaining('l•••@ejemplo.mx'), findsWidgets);
    expect(find.byKey(const Key('codigo_reenviar_espera')), findsOneWidget);
    expect(entradas, 0, reason: 'sin el código no hay sesión');

    await teclearCodigo(tester, '48a29x13');
    await tester.pump();
    await tester.pump();

    final peticion = vistas.last;
    expect(peticion.url.path, endsWith('/auth/login/code'));
    expect(jsonDecode(peticion.body), {'challengeId': 'reto-1', 'code': '482913', 'rememberDevice': true});
    expect(gestor.estado, isA<Autenticado>());
    expect(entradas, 1);
  });

  testWidgets('código equivocado: dice cuántos intentos quedan y no recuerda si se desmarca', (tester) async {
    await montar(tester, (p) {
      if (p.url.path.endsWith('/auth/login')) return _json(_reto);
      return _json({'code': 'codigo_incorrecto', 'message': 'No', 'attemptsLeft': 2}, 400);
    });
    await entrar(tester);
    await tester.pump();

    await tester.tap(find.byKey(const Key('codigo_recordar')));
    await tester.pump();
    await teclearCodigo(tester, '111111');
    await tester.pump();
    await tester.pump();

    expect(jsonDecode(vistas.last.body)['rememberDevice'], false);
    expect(find.text('El código no coincide. Te quedan 2 intentos.'), findsOneWidget);
    expect(find.byKey(const Key('codigo_pantalla')), findsOneWidget);
  });

  testWidgets('demasiados intentos: vuelve a la entrada y dice por qué', (tester) async {
    await montar(tester, (p) {
      if (p.url.path.endsWith('/auth/login')) return _json(_reto);
      return _json({'code': 'codigo_demasiados_intentos', 'message': 'No'}, 429);
    });
    await entrar(tester);
    await tester.pump();
    await teclearCodigo(tester, '111111');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('codigo_pantalla')), findsNothing);
    expect(find.textContaining('Hubo demasiados intentos con ese código'), findsOneWidget);
  });

  testWidgets('«Entrar con otra cuenta» regresa al formulario', (tester) async {
    await montar(tester, (_) => _json(_reto));
    await entrar(tester);
    await tester.pump();

    await tester.tap(find.byKey(const Key('codigo_volver')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RisegButton, 'Iniciar sesión'), findsOneWidget);
  });

  testWidgets('el reenvío espera su cuenta regresiva y luego pide otro', (tester) async {
    await montar(tester, (p) {
      if (p.url.path.endsWith('/resend')) return _json({'expiresAt': '2026-12-28T18:20:00Z', 'resendAfterSeconds': 60});
      return _json(_reto);
    });
    await entrar(tester);
    await tester.pump();

    expect(find.text('Reenviar en 1:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 61));
    expect(find.byKey(const Key('codigo_reenviar')), findsOneWidget);

    await tester.tap(find.byKey(const Key('codigo_reenviar')));
    await tester.pump();
    await tester.pump();
    expect(vistas.last.url.path, endsWith('/auth/login/code/resend'));
    expect(find.byKey(const Key('codigo_reenviar_espera')), findsOneWidget);

    // Sale de la pantalla para que el reloj no quede vivo.
    await tester.tap(find.byKey(const Key('codigo_volver')));
    await tester.pumpAndSettle();
  });

  testWidgets('bloqueo: dice hasta qué hora y ofrece restablecer', (tester) async {
    final hasta = DateTime.utc(2026, 12, 28, 17, 57);
    await montar(
      tester,
      (_) => _json({'code': 'cuenta_bloqueada', 'message': 'Bloqueada', 'lockedUntil': hasta.toIso8601String()}, 423),
    );
    await entrar(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('bloqueo_aviso')), findsOneWidget);
    expect(find.textContaining('hasta las ${horaLocal(hasta)}', findRichText: true), findsOneWidget);

    await tester.tap(find.byKey(const Key('bloqueo_restablecer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recuperar_enviar')), findsOneWidget);
  });

  testWidgets('bloqueo: «Volver a intentar después» regresa al formulario', (tester) async {
    await montar(
      tester,
      (_) => _json({'code': 'cuenta_bloqueada', 'message': 'B', 'lockedUntil': '2026-12-28T17:57:00Z'}, 423),
    );
    await entrar(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bloqueo_despues')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RisegButton, 'Iniciar sesión'), findsOneWidget);
  });

  testWidgets('429 por la red: dice cuánto esperar, sin jerga', (tester) async {
    await montar(
      tester,
      (_) => _json({'code': 'demasiados_intentos', 'message': 'Too many', 'retryAfterSeconds': 90}, 429),
    );
    await entrar(tester);
    await tester.pumpAndSettle();
    expect(
      find.text('Hubo muchos intentos seguidos desde esta conexión. Vuelve a intentarlo en 2 minutos.'),
      findsOneWidget,
    );
    expect(find.textContaining('429'), findsNothing);
  });

  testWidgets('«¿A dónde entras?» elige el producto o cierra la sesión', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final elegidos = <ProductoDeEntrada>[];
    var cerro = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EleccionDeProductoScreen(
          empresa: 'Servicios Demo',
          usuario: 'Laura Méndez',
          alElegir: elegidos.add,
          alCerrarSesion: () async => cerro = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Laura'), findsWidgets);

    await tester.tap(find.byKey(const Key('eleccion_administra')));
    await tester.tap(find.byKey(const Key('eleccion_cumple')));
    await tester.tap(find.byKey(const Key('eleccion_cerrar_sesion')));
    await tester.pumpAndSettle();
    expect(elegidos, [ProductoDeEntrada.administra, ProductoDeEntrada.cumple]);
    expect(cerro, isTrue);
  });

  group('textos de la entrada', () {
    ApiHttpFailure f(int s, String c, [Map<String, Object?> extra = const {}]) =>
        ApiHttpFailure(statusCode: s, codigo: c, message: 'x', extra: extra);

    test('esperaLegible', () {
      expect(esperaLegible(1), '1 segundo');
      expect(esperaLegible(45), '45 segundos');
      expect(esperaLegible(60), '1 minuto');
      expect(esperaLegible(61), '2 minutos');
    });

    test('fallaDelCodigo', () {
      expect(fallaDelCodigo(f(400, 'codigo_incorrecto', {'attemptsLeft': 1})).mensaje, contains('Te queda 1 intento'));
      expect(fallaDelCodigo(f(410, 'codigo_vencido')).salida, SalidaDelCodigo.quedarse);
      expect(fallaDelCodigo(f(429, 'codigo_tope_hora')).salida, SalidaDelCodigo.quedarse);
      expect(fallaDelCodigo(f(429, 'codigo_reenvio_espera', {'retryAfterSeconds': 30})).mensaje, contains('30 segundos'));
      expect(fallaDelCodigo(f(404, 'no_existe')).salida, SalidaDelCodigo.volverAEntrar);
    });

    test('mensajeDeEntrada: el tope de códigos y el correo que no salió no culpan a la conexión', () {
      expect(mensajeDeEntrada(f(429, 'codigo_tope_hora')), contains('varios códigos'));
      expect(mensajeDeEntrada(f(503, 'correo_no_enviado')), contains('No pudimos mandarte el código'));
      expect(mensajeDeEntrada(f(429, 'demasiados_intentos')), contains('desde esta conexión'));
    });

    test('bloqueoDeCuenta: lo que manda es la hora', () {
      expect(bloqueoDeCuenta(f(423, 'cuenta_bloqueada', {'lockedUntil': '2026-12-28T17:57:00Z'})), isNotNull);
      expect(bloqueoDeCuenta(f(423, 'cuenta_bloqueada')), isNull);
      expect(bloqueoDeCuenta(f(401, 'credenciales_invalidas')), isNull);
      expect(bloqueoDeCuenta(f(429, 'cuenta_bloqueada_temporal', {'lockedUntil': '2026-12-28T17:57:00Z'})), isNotNull);
    });
  });
}

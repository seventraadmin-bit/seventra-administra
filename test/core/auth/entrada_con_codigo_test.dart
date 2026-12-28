// ENTRADA Y SEGURIDAD (28-dic-2026) · el login que puede pedir el código del correo.
//
// Contra el contrato `seguridad-contrato.md` §1: `POST /auth/login` contesta la sesión o
// `{status: codigo_requerido, challengeId, emailHint, expiresAt, resendAfterSeconds}` sin
// tokens; `POST /auth/login/code` entrega la sesión; `/resend` da otro.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/etiqueta_de_equipo.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/error/failure.dart';
import 'package:riseg_one/core/error/result.dart';
import 'package:riseg_one/core/logging/app_logger.dart';

class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async => guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

Map<String, Object?> sesion() => {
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

const reto = {
  'status': 'codigo_requerido',
  'challengeId': 'reto-1',
  'emailHint': 'l•••@ejemplo.mx',
  'expiresAt': '2026-12-28T18:10:00Z',
  'resendAfterSeconds': 60,
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  late List<http.Request> vistas;

  AuthApi api(Future<http.Response> Function(http.Request) responder, {String? cliente, String? equipo}) {
    vistas = [];
    return AuthApi(
      ApiClient(
        config: config,
        cliente: MockClient((p) async {
          vistas.add(p);
          return responder(p);
        }),
        logger: AppLogger.console(),
      ),
      cliente: cliente,
      etiquetaDeEquipo: equipo,
    );
  }

  http.Response json(Object cuerpo, [int estatus = 200]) =>
      http.Response(jsonEncode(cuerpo), estatus, headers: {'content-type': 'application/json'});

  group('AuthApi.entrar', () {
    test('manda client y deviceLabel, y lee la sesión', () async {
      final a = api((_) async => json(sesion()), cliente: 'web', equipo: 'Chrome en Windows');
      final r = await a.entrar(email: 'laura@ejemplo.mx', password: 'una-clave-larga');

      expect(r, isA<Ok<RespuestaDeEntrada>>());
      expect((r as Ok<RespuestaDeEntrada>).value, isA<EntradaConSesion>());
      expect(vistas.single.url.path, endsWith('/auth/login'));
      expect(jsonDecode(vistas.single.body), {
        'email': 'laura@ejemplo.mx',
        'password': 'una-clave-larga',
        'client': 'web',
        'deviceLabel': 'Chrome en Windows',
      });
    });

    test('sin cliente ni equipo (escritorio) no los manda', () async {
      final a = api((_) async => json(sesion()));
      await a.entrar(email: 'a@b.mx', password: 'x');
      expect((jsonDecode(vistas.single.body) as Map).keys, ['email', 'password']);
    });

    test('codigo_requerido devuelve el reto, sin tokens', () async {
      final a = api((_) async => json(reto));
      final r = await a.entrar(email: 'a@b.mx', password: 'x');

      final paso = (r as Ok<RespuestaDeEntrada>).value as EntradaConCodigo;
      expect(paso.reto.challengeId, 'reto-1');
      expect(paso.reto.correoOculto, 'l•••@ejemplo.mx');
      expect(paso.reto.reenviarTrasSegundos, 60);
      expect(paso.reto.expiraEn, DateTime.utc(2026, 12, 28, 18, 10));
    });

    test('un reto sin challengeId es un desacuerdo de contrato, no una sesión', () async {
      final a = api((_) async => json({'status': 'codigo_requerido'}));
      final r = await a.entrar(email: 'a@b.mx', password: 'x');
      expect((r as Err).failure, isA<ApiRespuestaInesperadaFailure>());
    });

    test('el bloqueo conserva lockedUntil para decir la hora', () async {
      final a = api(
        (_) async => json({'code': 'cuenta_bloqueada', 'message': 'Bloqueada', 'lockedUntil': '2026-12-28T17:57:00Z'}, 423),
      );
      final r = await a.entrar(email: 'a@b.mx', password: 'x');
      final f = (r as Err).failure as ApiHttpFailure;
      expect(f.codigo, 'cuenta_bloqueada');
      expect(f.extra['lockedUntil'], '2026-12-28T17:57:00Z');
    });

    test('iniciarSesion (escritorio) ante un reto dice que se entre por la web', () async {
      final a = api((_) async => json(reto));
      final r = await a.iniciarSesion(email: 'a@b.mx', password: 'x');
      expect(((r as Err).failure as ApiHttpFailure).codigo, 'codigo_requerido');
    });
  });

  group('código', () {
    test('confirmarCodigo manda el reto, el código y si recordar el equipo', () async {
      final a = api((_) async => json(sesion()));
      final r = await a.confirmarCodigo(challengeId: 'reto-1', codigo: '482913', recordarEquipo: true);

      expect(r, isA<Ok<TokensDeSesion>>());
      expect(vistas.single.url.path, endsWith('/auth/login/code'));
      expect(jsonDecode(vistas.single.body), {'challengeId': 'reto-1', 'code': '482913', 'rememberDevice': true});
    });

    test('codigo_incorrecto conserva attemptsLeft', () async {
      final a = api((_) async => json({'code': 'codigo_incorrecto', 'message': 'No', 'attemptsLeft': 3}, 400));
      final r = await a.confirmarCodigo(challengeId: 'r', codigo: '000000', recordarEquipo: false);
      expect(((r as Err).failure as ApiHttpFailure).extra['attemptsLeft'], 3);
    });

    test('reenviarCodigo lee la espera nueva', () async {
      final a = api((_) async => json({'expiresAt': '2026-12-28T18:20:00Z', 'resendAfterSeconds': 60}));
      final r = await a.reenviarCodigo(challengeId: 'reto-1');
      expect(vistas.single.url.path, endsWith('/auth/login/code/resend'));
      expect(jsonDecode(vistas.single.body), {'challengeId': 'reto-1'});
      expect((r as Ok<ReenvioDeCodigo>).value.reenviarTrasSegundos, 60);
    });
  });

  group('GestorDeSesion', () {
    test('con reto NO hay sesión; al confirmar el código, sí', () async {
      var paso = 0;
      final almacen = _Almacen();
      final gestor = GestorDeSesion(
        api: api((_) async => paso++ == 0 ? json(reto) : json(sesion())),
        almacen: almacen,
        logger: AppLogger.console(),
      );
      addTearDown(gestor.dispose);

      final r = await gestor.entrar(email: 'laura@ejemplo.mx', password: 'x');
      expect((r as Ok<PasoDeEntrada>).value, isA<PasoCodigoRequerido>());
      expect(gestor.estado, isNot(isA<Autenticado>()));
      expect(almacen.guardada, isNull);

      final c = await gestor.confirmarCodigo(challengeId: 'reto-1', codigo: '482913', recordarEquipo: true);
      expect(c, isA<Ok<SesionRemota>>());
      expect(gestor.estado, isA<Autenticado>());
      expect(almacen.guardada?.sessionId, 's-1');
    });

    test('sin reto entra directo', () async {
      final gestor = GestorDeSesion(
        api: api((_) async => json(sesion())),
        almacen: _Almacen(),
        logger: AppLogger.console(),
      );
      addTearDown(gestor.dispose);

      final r = await gestor.entrar(email: 'laura@ejemplo.mx', password: 'x');
      expect((r as Ok<PasoDeEntrada>).value, isA<PasoSesionIniciada>());
      expect(gestor.estado, isA<Autenticado>());
    });
  });

  group('etiquetaDeEquipo', () {
    test('navegador y sistema, en dos palabras', () {
      const chromeWin =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';
      const safariIphone =
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/604.1';
      const chromeAndroid =
          'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36';
      const edge =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36 Edg/131.0';
      const firefoxMac = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 14.2; rv:133.0) Gecko/20100101 Firefox/133.0';

      expect(etiquetaDeEquipo(chromeWin), 'Chrome en Windows');
      expect(etiquetaDeEquipo(safariIphone), 'Safari en iPhone');
      expect(etiquetaDeEquipo(chromeAndroid), 'Chrome en Android');
      expect(etiquetaDeEquipo(edge), 'Edge en Windows');
      expect(etiquetaDeEquipo(firefoxMac), 'Firefox en Mac');
      expect(etiquetaDeEquipo(''), 'Navegador');
    });
  });
}

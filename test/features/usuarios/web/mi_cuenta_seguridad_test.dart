// ENTRADA Y SEGURIDAD (28-dic-2026) · «Mi cuenta › Seguridad» (imagen m5).
//
// Contra `seguridad-contrato.md` §2: `/me/security`, `/me/sessions`, `/me/devices`,
// `/me/password`.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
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
import 'package:riseg_one/core/error/failure.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';
import 'package:riseg_one/features/usuarios/web/mi_cuenta/mi_cuenta_repositorio_http.dart';
import 'package:riseg_one/features/usuarios/web/mi_cuenta/mi_cuenta_web_screen.dart';

class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async => guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

http.Response _json(Object cuerpo, [int estatus = 200]) =>
    http.Response(jsonEncode(cuerpo), estatus, headers: {'content-type': 'application/json; charset=utf-8'});

final _ahora = DateTime.utc(2026, 12, 28, 18);

Map<String, Object?> _seguridad({bool obligatorio = false, String mode = 'auto', String? motivo}) => {
  'loginCode': {'mode': mode, 'required': obligatorio, 'requiredReason': motivo},
  'passwordChangedAt': '2026-11-02T16:00:00Z',
};

final _sesiones = {
  'items': [
    {
      'id': 's-1',
      'deviceLabel': 'Chrome en Windows',
      'client': 'web',
      'createdAt': '2026-12-28T15:42:00Z',
      'lastSeenAt': '2026-12-28T17:59:00Z',
      'current': true,
    },
    {
      'id': 's-2',
      'deviceLabel': 'Safari en iPhone',
      'client': 'web',
      'createdAt': '2026-12-26T14:05:00Z',
      'lastSeenAt': '2026-12-28T16:00:00Z',
      'current': false,
    },
  ],
};

final _equipos = {
  'items': [
    {
      'id': 'd-1',
      'deviceLabel': 'Chrome en Windows',
      'lastUsedAt': '2026-12-28T15:42:00Z',
      'expiresAt': '2027-01-27T15:42:00Z',
      'current': true,
    },
  ],
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  late List<http.Request> vistas;

  /// Las peticiones de `/me`, sin las de la sesión.
  List<http.Request> deLaCuenta() => vistas.where((p) => p.url.path.contains('/me/')).toList();

  Future<MiCuentaRepositorioHttp> repositorio(http.Response Function(http.Request) responder) async {
    vistas = [];
    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        vistas.add(p);
        if (p.url.path.endsWith('/auth/login')) {
          return _json({
            'status': 'ok',
            'accessToken': 'acceso',
            'accessExpiresAt': '2099-01-01T00:00:00Z',
            'refreshToken': 'refresco',
            'refreshExpiresAt': '2099-01-01T00:00:00Z',
            'identityId': 'id-1',
            'sessionId': 's-1',
            'displayName': 'Laura Méndez',
            'email': 'laura@ejemplo.mx',
          });
        }
        return responder(p);
      }),
      logger: AppLogger.console(),
    );
    final gestor = GestorDeSesion(api: AuthApi(desnudo), almacen: _Almacen(), logger: AppLogger.console());
    addTearDown(gestor.dispose);
    await gestor.iniciarSesion(email: 'laura@ejemplo.mx', password: 'x');
    return MiCuentaRepositorioHttp(ApiClientAutenticado(cliente: desnudo, gestor: gestor));
  }

  http.Response Function(http.Request) servidor({
    Map<String, Object?>? seguridad,
    http.Response Function(http.Request)? ademas,
  }) => (p) {
    final ruta = p.url.path;
    if (ademas != null && p.method != 'GET') return ademas(p);
    if (ruta.endsWith('/me/security')) return _json(seguridad ?? _seguridad());
    if (ruta.endsWith('/me/sessions')) return _json(_sesiones);
    if (ruta.endsWith('/me/devices')) return _json(_equipos);
    return _json({'code': 'no_esperado', 'message': ruta}, 404);
  };

  Future<void> montar(WidgetTester tester, MiCuentaRepositorioHttp repo) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MiCuentaWebScreen(
          repositorio: repo,
          nombre: 'Laura Méndez',
          correo: 'laura@ejemplo.mx',
          ahora: () => _ahora,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('MiCuentaRepositorioHttp', () {
    test('lee la seguridad, las sesiones y los equipos', () async {
      final repo = await repositorio(servidor(seguridad: _seguridad(obligatorio: true, motivo: 'maestro')));

      final s = (await repo.seguridad()).when(ok: (v) => v, failure: (f) => throw f);
      expect(s.obligatorio, isTrue);
      expect(s.motivo, 'maestro');
      expect(s.pideCodigo, isTrue);

      final sesiones = (await repo.sesiones()).when(ok: (v) => v, failure: (f) => throw f);
      expect(sesiones.map((e) => e.id), ['s-1', 's-2']);
      expect(sesiones.first.esEsta, isTrue);

      final equipos = (await repo.equipos()).when(ok: (v) => v, failure: (f) => throw f);
      expect(equipos.single.vence, DateTime.utc(2027, 1, 27, 15, 42));
    });

    test('las acciones van a sus rutas con sus cuerpos', () async {
      final repo = await repositorio((p) {
        if (p.url.path.endsWith('/login-code')) return _json(_seguridad(mode: 'siempre'));
        if (p.url.path.endsWith('/close-others')) return _json({'closed': 2});
        if (p.url.path.endsWith('/forget-all')) return _json({'forgotten': 1});
        if (p.url.path.endsWith('/me/password')) return _json({'closedSessions': 3});
        return http.Response('', 204);
      });

      expect((await repo.cambiarCodigo(siempre: true)).when(ok: (v) => v.siempre, failure: (_) => false), isTrue);
      expect((await repo.cerrarLasDemas()).when(ok: (v) => v, failure: (_) => -1), 2);
      expect((await repo.olvidarTodos()).when(ok: (v) => v, failure: (_) => -1), 1);
      await repo.cerrarSesion('s-2');
      await repo.olvidarEquipo('d-1');
      expect((await repo.cambiarContrasena(actual: 'a', nueva: 'b')).when(ok: (v) => v, failure: (_) => -1), 3);

      final cuenta = deLaCuenta();
      expect(cuenta.map((p) => '${p.method} ${p.url.path.split('/api/v1').last}'), [
        'PUT /me/security/login-code',
        'POST /me/sessions/close-others',
        'POST /me/devices/forget-all',
        'DELETE /me/sessions/s-2',
        'DELETE /me/devices/d-1',
        'POST /me/password',
      ]);
      expect(jsonDecode(cuenta.first.body), {'mode': 'siempre'});
      expect(jsonDecode(cuenta.last.body), {'currentPassword': 'a', 'newPassword': 'b'});
    });
  });

  testWidgets('muestra las sesiones, «Este equipo» y cuándo se vio la otra', (tester) async {
    await montar(tester, await repositorio(servidor()));

    expect(find.byKey(const Key('seguridad_sesiones')), findsOneWidget);
    expect(find.text('Safari en iPhone'), findsOneWidget);
    expect(find.text('Este equipo'), findsWidgets);
    expect(find.text('Hace 2 horas'), findsOneWidget);
    // La sesión de este equipo no se cierra desde aquí.
    expect(find.byKey(const Key('cerrar-s-1')), findsNothing);
    expect(find.byKey(const Key('cerrar-s-2')), findsOneWidget);
  });

  testWidgets('cerrar una sesión y cerrar las demás', (tester) async {
    final repo = await repositorio(
      servidor(ademas: (p) => p.url.path.endsWith('/close-others') ? _json({'closed': 1}) : http.Response('', 204)),
    );
    await montar(tester, repo);

    await tester.tap(find.byKey(const Key('cerrar-s-2')));
    await tester.pumpAndSettle();
    expect(deLaCuenta().where((p) => p.method == 'DELETE').single.url.path, endsWith('/me/sessions/s-2'));
    expect(find.text('Cerramos la sesión en Safari en iPhone.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('seguridad_cerrar_otras')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmar_si')));
    await tester.pumpAndSettle();
    expect(deLaCuenta().any((p) => p.url.path.endsWith('/close-others')), isTrue);
    expect(find.text('Listo: cerramos tu sesión en los demás equipos.'), findsOneWidget);
  });

  testWidgets('el código obligatorio no se puede apagar y dice por qué', (tester) async {
    await montar(tester, await repositorio(servidor(seguridad: _seguridad(obligatorio: true, motivo: 'maestro'))));

    final interruptor = tester.widget<Switch>(find.byKey(const Key('seguridad_codigo_interruptor')));
    expect(interruptor.value, isTrue);
    expect(interruptor.onChanged, isNull);
    // RONDA DEL 28-dic-2026: encendido y quieto, CON COLOR aunque esté deshabilitado.
    const deshabilitado = {WidgetState.disabled, WidgetState.selected};
    expect(interruptor.trackColor?.resolve(deshabilitado), const Color(0xFF1E7F45));
    expect(interruptor.thumbColor?.resolve(deshabilitado), Colors.white);
    expect(find.textContaining('Siempre activo porque tu cuenta es de Maestro.'), findsOneWidget);
  });

  testWidgets('si no es obligatorio, el interruptor lo cambia', (tester) async {
    final repo = await repositorio(servidor(ademas: (_) => _json(_seguridad(mode: 'siempre'))));
    await montar(tester, repo);

    await tester.tap(find.byKey(const Key('seguridad_codigo_interruptor')));
    await tester.pumpAndSettle();
    final put = deLaCuenta().singleWhere((p) => p.method == 'PUT');
    expect(jsonDecode(put.body), {'mode': 'siempre'});
  });

  testWidgets('olvidar un equipo y olvidarlos todos', (tester) async {
    final repo = await repositorio(
      servidor(ademas: (p) => p.url.path.endsWith('/forget-all') ? _json({'forgotten': 1}) : http.Response('', 204)),
    );
    await montar(tester, repo);

    await tester.ensureVisible(find.byKey(const Key('olvidar-d-1')));
    await tester.tap(find.byKey(const Key('olvidar-d-1')));
    await tester.pumpAndSettle();
    expect(deLaCuenta().any((p) => p.method == 'DELETE' && p.url.path.endsWith('/me/devices/d-1')), isTrue);

    await tester.ensureVisible(find.byKey(const Key('seguridad_olvidar_todos')));
    await tester.tap(find.byKey(const Key('seguridad_olvidar_todos')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmar_si')));
    await tester.pumpAndSettle();
    expect(find.text('Listo: ya no recordamos ningún equipo.'), findsOneWidget);
  });

  testWidgets('cambiar la contraseña: valida, muestra el error del servidor y avisa al terminar', (tester) async {
    var intento = 0;
    final repo = await repositorio(
      servidor(
        ademas: (_) => intento++ == 0
            ? _json({'code': 'contrasena_actual_incorrecta', 'message': 'x'}, 400)
            : _json({'closedSessions': 1}),
      ),
    );
    await montar(tester, repo);

    await tester.ensureVisible(find.byKey(const Key('seguridad_cambiar_contrasena')));
    await tester.tap(find.byKey(const Key('seguridad_cambiar_contrasena')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('contrasena_actual')), 'vieja-clave-1');
    await tester.enterText(find.byKey(const Key('contrasena_nueva')), 'nueva-clave-larga');
    await tester.enterText(find.byKey(const Key('contrasena_otra')), 'otra-distinta');
    await tester.tap(find.byKey(const Key('contrasena_guardar')));
    await tester.pumpAndSettle();
    expect(find.text('Las dos contraseñas nuevas no son iguales.'), findsOneWidget);
    expect(deLaCuenta().where((p) => p.url.path.endsWith('/me/password')), isEmpty);

    await tester.enterText(find.byKey(const Key('contrasena_otra')), 'nueva-clave-larga');
    await tester.tap(find.byKey(const Key('contrasena_guardar')));
    await tester.pumpAndSettle();
    expect(find.text('Tu contraseña actual no es correcta.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('contrasena_guardar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contrasena_guardar')), findsNothing);
    expect(find.text('Tu contraseña quedó cambiada. Cerramos tu sesión en los demás equipos.'), findsOneWidget);
  });

  test('mensajeDeContrasena enseña las reglas del servidor', () {
    expect(
      mensajeDeContrasena(const ApiHttpFailure(statusCode: 400, codigo: 'contrasena_debil', message: 'Usa al menos 12 caracteres.')),
      'Usa al menos 12 caracteres.',
    );
  });

  test('haceCuanto', () {
    expect(haceCuanto(_ahora.subtract(const Duration(seconds: 30)), _ahora), 'Hace un momento');
    expect(haceCuanto(_ahora.subtract(const Duration(minutes: 5)), _ahora), 'Hace 5 minutos');
    expect(haceCuanto(_ahora.subtract(const Duration(hours: 1)), _ahora), 'Hace 1 hora');
    expect(haceCuanto(_ahora.subtract(const Duration(days: 3)), _ahora), 'Hace 3 días');
  });
}

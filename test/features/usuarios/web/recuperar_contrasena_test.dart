// E5 · «¿OLVIDASTE TU CONTRASEÑA?» EN LA ENTRADA DE LA WEB.
//
// Dos cosas que vigilar: que la pantalla **nunca diga** si el correo tiene cuenta, y que
// **no diga que mandó** un correo que el servidor rechazó mandar.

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
import 'package:riseg_one/core/logging/app_logger.dart';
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

void main() {
  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  Future<List<http.Request>> montar(
    WidgetTester tester, {
    int estatus = 202,
    Size tamano = const Size(1400, 900),
  }) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final vistas = <http.Request>[];

    final gestor = GestorDeSesion(
      api: AuthApi(
        ApiClient(
          config: config,
          cliente: MockClient((p) async {
            vistas.add(p);
            return http.Response('', estatus);
          }),
          logger: AppLogger.console(),
        ),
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
        home: LoginWebScreen(gestor: gestor),
      ),
    );
    await tester.pumpAndSettle();

    return vistas;
  }

  Future<void> pedir(WidgetTester tester, String correo) async {
    await tester.tap(find.byKey(const Key('login_olvide')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), correo);
    await tester.tap(find.byKey(const Key('recuperar_enviar')));
    await tester.pumpAndSettle();
  }

  testWidgets('pide el enlace como Administra y no afirma que haya cuenta', (
    tester,
  ) async {
    final vistas = await montar(tester);
    await pedir(tester, ' laura@ejemplo.mx ');

    expect(vistas.single.url.path, endsWith('/auth/forgot-password'));
    expect(jsonDecode(vistas.single.body), {
      'email': 'laura@ejemplo.mx',
      'product': 'administra',
    });
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(
      find.text(
        'Si laura@ejemplo.mx tiene cuenta, recibirás un mensaje con instrucciones.',
        findRichText: true,
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('recuperar_volver')));
    await tester.pumpAndSettle();

    expect(find.text('Con el correo y la contraseña de tu cuenta.'), findsOneWidget);
  });

  for (final estatus in [429, 500]) {
    testWidgets('con un $estatus NO dice que lo mandó', (tester) async {
      await montar(tester, estatus: estatus);
      await pedir(tester, 'laura@ejemplo.mx');

      expect(find.text('Revisa tu correo'), findsNothing);
      expect(find.byKey(const Key('recuperar_enviar')), findsOneWidget);
    });
  }

  testWidgets('sin correo no se gasta la petición', (tester) async {
    final vistas = await montar(tester);
    await pedir(tester, '   ');

    expect(vistas, isEmpty);
    expect(find.text('Ingresa tu correo electrónico.'), findsOneWidget);
  });

  testWidgets('en un teléfono no se desborda, y el título va una sola vez', (
    tester,
  ) async {
    await montar(tester, tamano: const Size(390, 780));
    expect(find.text('Entra a tu cuenta'), findsOneWidget);

    await pedir(tester, 'laura@ejemplo.mx');
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

// ENTRADA Y SEGURIDAD (28-dic-2026, D-19) · las páginas de cuenta de los correos, ahora
// dentro de la web (`seguridad-contrato.md` §3). Sin sesión y con el cliente desnudo.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/usuarios/presentation/auth/widgets/auth_identity_panel.dart';
import 'package:riseg_one/features/usuarios/web/cuenta_publica/cuenta_publica_repositorio.dart';
import 'package:riseg_one/features/usuarios/web/cuenta_publica/cuenta_publica_screen.dart';
import 'package:riseg_one/features/usuarios/web/cuenta_publica/enlace_de_cuenta.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

http.Response _json(Object cuerpo, [int estatus = 200]) =>
    http.Response(jsonEncode(cuerpo), estatus, headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  group('enlaceDeCuenta', () {
    test('lee el camino de los correos nuevos', () {
      final e = enlaceDeCuenta(Uri.parse('https://app.seventra.mx/verificar-correo?token=abc'))!;
      expect(e.pagina, PaginaDeCuenta.verificarCorreo);
      expect(e.token, 'abc');
    });

    test('lee el fragmento de la estrategia de almohadilla', () {
      final e = enlaceDeCuenta(Uri.parse('https://app.seventra.mx/#/aceptar-proveedor?token=xyz'))!;
      expect(e.pagina, PaginaDeCuenta.aceptarProveedor);
      expect(e.token, 'xyz');
    });

    test('el nombre viejo del restablecimiento y el parámetro t valen igual', () {
      final e = enlaceDeCuenta(Uri.parse('https://app.seventra.mx/restablecer-contrasena/?t=q1'))!;
      expect(e.pagina, PaginaDeCuenta.restablecer);
      expect(e.token, 'q1');
    });

    test('sin token la página existe pero sin enlace; otra dirección no es una página', () {
      expect(enlaceDeCuenta(Uri.parse('https://app.seventra.mx/aceptar-acceso'))!.token, '');
      expect(enlaceDeCuenta(Uri.parse('https://app.seventra.mx/')), isNull);
      expect(enlaceDeCuenta(Uri.parse('https://app.seventra.mx/#/finanzas')), isNull);
    });

    test('cada invitación consulta su propia ruta', () {
      expect(PaginaDeCuenta.aceptarInvitacion.rutaDeInvitacion, '/invitations');
      expect(PaginaDeCuenta.aceptarAcceso.rutaDeInvitacion, '/company-invitations');
      expect(PaginaDeCuenta.aceptarProveedor.rutaDeInvitacion, '/cumple-invitations');
      expect(PaginaDeCuenta.restablecer.esInvitacion, isFalse);
    });
  });

  late List<http.Request> vistas;
  late int entradas;

  Future<void> montar(
    WidgetTester tester,
    PaginaDeCuenta pagina,
    http.Response Function(http.Request) responder, {
    String token = 'tok-1',
  }) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    vistas = [];
    entradas = 0;
    final api = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        vistas.add(p);
        return responder(p);
      }),
      logger: AppLogger.console(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CuentaPublicaScreen(
          repositorio: CuentaPublicaRepositorio(api, EnlaceDeCuenta(pagina, token)),
          hayEnlace: token.isNotEmpty,
          alIniciarSesion: () => entradas++,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> enviar(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('cuenta_enviar')));
    await tester.tap(find.byKey(const Key('cuenta_enviar')));
    await tester.pumpAndSettle();
  }

  testWidgets('verificar el correo manda el token en el cuerpo y lleva a entrar', (tester) async {
    await montar(tester, PaginaDeCuenta.verificarCorreo, (_) => http.Response('', 204));
    await enviar(tester);

    expect(vistas.single.url.path, endsWith('/auth/verify-email'));
    expect(vistas.single.url.query, isEmpty, reason: 'el enlace nunca va en la URL');
    expect(jsonDecode(vistas.single.body), {'token': 'tok-1'});
    expect(find.byKey(const Key('cuenta_final_listo')), findsOneWidget);

    await tester.tap(find.byKey(const Key('cuenta_iniciar_sesion')));
    expect(entradas, 1);
  });

  testWidgets('restablecer: valida largo y que coincidan antes de gastar la petición', (tester) async {
    await montar(tester, PaginaDeCuenta.restablecer, (_) => http.Response('', 204));

    await tester.enterText(find.byKey(const Key('cuenta_clave')), 'corta');
    await enviar(tester);
    expect(find.text('Necesita 12 caracteres y llevas 5.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cuenta_clave')), 'una-clave-bien-larga');
    await tester.enterText(find.byKey(const Key('cuenta_otra')), 'otra-clave-bien-larga');
    await enviar(tester);
    expect(find.text('Las dos no son iguales. Revísalas.'), findsOneWidget);
    expect(vistas, isEmpty);

    await tester.enterText(find.byKey(const Key('cuenta_otra')), 'una-clave-bien-larga');
    await enviar(tester);
    expect(jsonDecode(vistas.single.body), {'token': 'tok-1', 'newPassword': 'una-clave-bien-larga'});
    expect(find.byKey(const Key('cuenta_final_listo')), findsOneWidget);
  });

  testWidgets('restablecer con enlace vencido: pide otro sin decir si hay cuenta', (tester) async {
    await montar(tester, PaginaDeCuenta.restablecer, (p) {
      if (p.url.path.endsWith('/forgot-password')) return http.Response('', 202);
      return _json({'code': 'token_invalido', 'message': 'Inválido'}, 400);
    });
    await tester.enterText(find.byKey(const Key('cuenta_clave')), 'una-clave-bien-larga');
    await tester.enterText(find.byKey(const Key('cuenta_otra')), 'una-clave-bien-larga');
    await enviar(tester);
    expect(find.byKey(const Key('cuenta_caduco')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cuenta_correo')), 'laura@ejemplo.mx');
    await tester.tap(find.byKey(const Key('cuenta_pedir_otro')));
    await tester.pumpAndSettle();
    expect(vistas.last.url.path, endsWith('/auth/forgot-password'));
    expect(jsonDecode(vistas.last.body), {'email': 'laura@ejemplo.mx'});
    expect(find.text('Revisa tu correo'), findsOneWidget);
  });

  testWidgets('una regla de contraseña del servidor se dice en el formulario', (tester) async {
    await montar(
      tester,
      PaginaDeCuenta.restablecer,
      (_) => _json({'code': 'contrasena_debil', 'message': 'Es demasiado común.'}, 400),
    );
    await tester.enterText(find.byKey(const Key('cuenta_clave')), 'una-clave-bien-larga');
    await tester.enterText(find.byKey(const Key('cuenta_otra')), 'una-clave-bien-larga');
    await enviar(tester);
    expect(find.text('Es demasiado común.'), findsOneWidget);
    expect(find.byKey(const Key('cuenta_formulario')), findsOneWidget);
  });

  testWidgets('sin enlace: lo dice y ofrece uno nuevo', (tester) async {
    await montar(tester, PaginaDeCuenta.verificarCorreo, (_) => http.Response('', 204), token: '');
    expect(find.text('Falta el enlace'), findsOneWidget);
    expect(vistas, isEmpty);
  });

  testWidgets('aceptar-acceso: consulta y crea la cuenta con nombre y contraseña', (tester) async {
    await montar(tester, PaginaDeCuenta.aceptarAcceso, (p) {
      if (p.url.path.endsWith('/lookup')) {
        return _json({
          'requiresPassword': true,
          'invitedByName': 'Ana Ruiz',
          'companyName': 'Servicios Demo',
          'displayName': '',
        });
      }
      return http.Response('', 204);
    });

    expect(vistas.first.url.path, endsWith('/company-invitations/lookup'));
    expect(jsonDecode(vistas.first.body), {'token': 'tok-1'});
    expect(find.text('Crea tu cuenta'), findsOneWidget);

    await enviar(tester);
    expect(find.text('Escribe tu nombre.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cuenta_nombre')), 'Laura Méndez');
    await tester.enterText(find.byKey(const Key('cuenta_clave')), 'una-clave-bien-larga');
    await tester.enterText(find.byKey(const Key('cuenta_otra')), 'una-clave-bien-larga');
    await enviar(tester);

    expect(vistas.last.url.path, endsWith('/company-invitations/accept'));
    expect(jsonDecode(vistas.last.body), {
      'token': 'tok-1',
      'displayName': 'Laura Méndez',
      'password': 'una-clave-bien-larga',
    });
    expect(find.byKey(const Key('cuenta_final_listo')), findsOneWidget);
  });

  testWidgets('con cuenta ya creada sólo confirma, sin nombre ni contraseña', (tester) async {
    await montar(tester, PaginaDeCuenta.aceptarAcceso, (p) {
      if (p.url.path.endsWith('/lookup')) return _json({'requiresPassword': false, 'invitedByName': 'Ana Ruiz'});
      return http.Response('', 204);
    });
    expect(find.byKey(const Key('cuenta_ya_tiene')), findsOneWidget);
    expect(find.byKey(const Key('cuenta_clave')), findsNothing);

    await enviar(tester);
    expect(jsonDecode(vistas.last.body), {'token': 'tok-1'});
  });

  testWidgets('aceptar-proveedor manda rfcExtraDaysExcluded', (tester) async {
    await montar(tester, PaginaDeCuenta.aceptarProveedor, (p) {
      if (p.url.path.endsWith('/lookup')) {
        return _json({
          'requiresPassword': false,
          'clientCompanyName': 'Cliente Demo',
          'rfc': 'XAXX010101000',
          'serviceDescription': 'Limpieza',
        });
      }
      return http.Response('', 204);
    });
    expect(vistas.first.url.path, endsWith('/cumple-invitations/lookup'));

    await tester.ensureVisible(find.byKey(const Key('cuenta_rfc_extra')));
    await tester.tap(find.byKey(const Key('cuenta_rfc_extra')));
    await tester.pumpAndSettle();
    await enviar(tester);

    expect(vistas.last.url.path, endsWith('/cumple-invitations/accept'));
    expect(jsonDecode(vistas.last.body), {'token': 'tok-1', 'rfcExtraDaysExcluded': true});
  });

  testWidgets('invitación con 404 en la consulta: el enlace ya no sirve', (tester) async {
    await montar(tester, PaginaDeCuenta.aceptarInvitacion, (_) => _json({'code': 'no_encontrada', 'message': 'x'}, 404));
    expect(vistas.single.url.path, endsWith('/invitations/lookup'));
    expect(find.text('Este enlace ya no sirve'), findsOneWidget);
    expect(find.byKey(const Key('cuenta_correo')), findsNothing);
  });

  testWidgets('sin red: lo dice y deja reintentar', (tester) async {
    await montar(tester, PaginaDeCuenta.verificarCorreo, (_) => throw http.ClientException('sin red'));
    await enviar(tester);
    expect(find.text('No pudimos conectar'), findsOneWidget);
    expect(find.byKey(const Key('cuenta_reintentar')), findsOneWidget);
  });

  // Arreglo de la corrida (1-ene-2027), W7: la invitación del proveedor es de SEVENTRA Cumple.
  testWidgets('W7: «Crea tu cuenta» del proveedor va en verde con «SEVENTRA Cumple» y explica la casilla',
      (tester) async {
    await montar(tester, PaginaDeCuenta.aceptarProveedor, (p) {
      if (p.url.path.endsWith('/lookup')) {
        return _json({
          'requiresPassword': true,
          'clientCompanyName': 'Cliente Demo',
          'legalName': 'Proveedor Demo',
          'rfc': 'XAXX010101000',
          'serviceDescription': 'Limpieza',
          'email': 'proveedor@demo.mx',
        });
      }
      return http.Response('', 204);
    });

    expect(find.byType(LogotipoSeventraCumple), findsOneWidget);
    expect(find.text('Cumple'), findsOneWidget);
    expect(find.text('Tus documentos, una sola vez'), findsOneWidget);
    expect(
      find.text('Sólo márcala si un contador registrado dictamina tus estados financieros o el SAT te tiene '
          'como gran contribuyente. Si no sabes, déjala sin marcar.'),
      findsOneWidget,
    );
    // El botón toma el verde de Cumple.
    final boton = tester.element(find.byKey(const Key('cuenta_enviar')));
    expect(Theme.of(boton).colorScheme.primary, const Color(0xFF1E7F45));

    await tester.enterText(find.byKey(const Key('cuenta_nombre')), 'Ana Demo');
    await tester.enterText(find.byKey(const Key('cuenta_clave')), 'una-clave-larga-1');
    await tester.enterText(find.byKey(const Key('cuenta_otra')), 'una-clave-larga-1');
    await enviar(tester);
    expect(find.text('Tu empresa quedó ligada'), findsOneWidget);
    expect(find.textContaining('Ya puedes entrar a SEVENTRA Cumple'), findsOneWidget);
    expect(find.byType(LogotipoSeventraCumple), findsOneWidget);
  });

  testWidgets('W7: en pantalla angosta la marca de Cumple va arriba; las demás invitaciones siguen en azul',
      (tester) async {
    await montar(tester, PaginaDeCuenta.aceptarProveedor, (p) => _json({'requiresPassword': false}));
    tester.view.physicalSize = const Size(600, 1400);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cuenta_marca_cumple')), findsOneWidget);

    await montar(tester, PaginaDeCuenta.aceptarAcceso, (p) => _json({'requiresPassword': true}));
    expect(find.byType(LogotipoSeventraCumple), findsNothing);
  });
}

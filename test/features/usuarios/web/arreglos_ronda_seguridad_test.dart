// ENTRADA Y SEGURIDAD · los arreglos de la ronda del 28-dic-2026, uno por prueba:
//  1. el campo del código lo encuentra el lector de pantalla, con su nombre;
//  2. el interruptor obligatorio se ve encendido, con color, aunque no se pueda mover;
//  3. «Vence en…» cuenta hacia atrás y dice cuándo venció;
//  4. el avatar se llama «Mi cuenta», y quien no tiene accesos también llega a Mi cuenta;
//  5. la entrada y el código dicen sólo SEVENTRA;
//  6. «Usar otra cuenta», como Console;
//  7. el bloqueo dice «Te mandamos un correo».

import 'dart:convert';
import 'dart:ui' show SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/app/shell/shell_destinations.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/company/logotipos_de_empresa.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/design_system/components/riseg_button.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/usuarios/web/entrada/codigo_de_entrada_screen.dart';
import 'package:riseg_one/features/usuarios/web/login_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';
import 'package:riseg_one/features/usuarios/web/marco_administra.dart';
import 'package:riseg_one/features/usuarios/web/presentation/sin_accesos_web_screen.dart';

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

final _config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));

GestorDeSesion _gestor(http.Response Function(http.Request) responder) => GestorDeSesion(
  api: AuthApi(
    ApiClient(config: _config, cliente: MockClient((p) async => responder(p)), logger: AppLogger.console()),
    cliente: 'web',
    etiquetaDeEquipo: 'Chrome en Windows',
  ),
  almacen: _Almacen(),
  logger: AppLogger.console(),
);

Future<void> _montar(WidgetTester tester, Widget pantalla) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: MarcaSeventra.tema(),
      locale: const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: pantalla,
    ),
  );
  await tester.pump();
}

Set<String> _assets(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .map((i) => i.image)
    .whereType<AssetImage>()
    .map((a) => a.assetName)
    .toSet();

Widget _codigo(GestorDeSesion gestor, {DateTime? expira, void Function([String?])? alVolver}) => CodigoDeEntradaScreen(
  gestor: gestor,
  reto: RetoDeCodigo(challengeId: 'reto-1', correoOculto: 'l•••@ejemplo.mx', expiraEn: expira),
  alVolver: alVolver ?? ([_]) {},
);

void main() {
  testWidgets('1 · el lector de pantalla encuentra el campo del código con su nombre', (tester) async {
    final semantica = tester.ensureSemantics();
    final gestor = _gestor((_) => _json({}));
    addTearDown(gestor.dispose);
    await _montar(tester, _codigo(gestor, expira: DateTime.now().add(const Duration(minutes: 10))));

    final campo = find.bySemanticsLabel(RegExp('Código de 6 números'));
    expect(campo, findsOneWidget);
    expect(tester.getSemantics(campo).hasFlag(SemanticsFlag.isTextField), isTrue);
    semantica.dispose();
  });

  testWidgets('3 · «Vence en…» cuenta hacia atrás y avisa cuando venció', (tester) async {
    final gestor = _gestor((_) => _json({}));
    addTearDown(gestor.dispose);
    await _montar(tester, _codigo(gestor, expira: DateTime.now().add(const Duration(seconds: 150))));

    String vigencia() => tester.widget<Text>(find.byKey(const Key('codigo_vigencia'))).data!;
    expect(vigencia(), 'Vence en 3 minutos.');

    await tester.pump(const Duration(seconds: 40));
    expect(vigencia(), 'Vence en 2 minutos.');

    await tester.pump(const Duration(seconds: 60));
    expect(vigencia(), 'Vence en menos de un minuto.');

    await tester.pump(const Duration(seconds: 60));
    expect(vigencia(), 'El código venció. Pide uno nuevo.');
  });

  test('3 · la vigencia no pasa de 10 minutos ni baja de cero, y sin fecha son 10', () {
    final ahora = DateTime.utc(2026, 12, 28, 18);
    expect(CodigoDeEntradaScreen.segundosDeVigencia(null, ahora), 600);
    expect(CodigoDeEntradaScreen.segundosDeVigencia(ahora.add(const Duration(hours: 2)), ahora), 600);
    expect(CodigoDeEntradaScreen.segundosDeVigencia(ahora.subtract(const Duration(minutes: 1)), ahora), 0);
    expect(CodigoDeEntradaScreen.textoDeVigencia(600), 'Vence en 10 minutos.');
    expect(CodigoDeEntradaScreen.textoDeVigencia(61), 'Vence en 2 minutos.');
    expect(CodigoDeEntradaScreen.textoDeVigencia(60), 'Vence en menos de un minuto.');
    expect(CodigoDeEntradaScreen.textoDeVigencia(0), 'El código venció. Pide uno nuevo.');
  });

  testWidgets('5 y 6 · la pantalla del código dice SEVENTRA y «Usar otra cuenta»', (tester) async {
    final gestor = _gestor((_) => _json({}));
    addTearDown(gestor.dispose);
    var volvio = false;
    await _montar(tester, _codigo(gestor, alVolver: ([_]) => volvio = true));

    expect(_assets(tester), contains(LogotipoSeventra.ruta));
    expect(_assets(tester).where((a) => a.contains('administra')), isEmpty);
    await tester.tap(find.widgetWithText(TextButton, 'Usar otra cuenta'));
    expect(volvio, isTrue);
    expect(find.text('Entrar con otra cuenta'), findsNothing);
  });

  testWidgets('5 · la entrada dice sólo SEVENTRA, ancha y angosta', (tester) async {
    final gestor = _gestor((_) => _json({}));
    addTearDown(gestor.dispose);
    await _montar(tester, LoginWebScreen(gestor: gestor));
    await tester.pumpAndSettle();
    expect(_assets(tester), contains(LogotipoSeventra.rutaBlanca));
    expect(_assets(tester).where((a) => a.contains('administra')), isEmpty);

    tester.view.physicalSize = const Size(700, 900);
    await tester.pumpAndSettle();
    expect(_assets(tester), contains(LogotipoSeventra.rutaBlanca));
    expect(_assets(tester).where((a) => a.contains('administra')), isEmpty);
  });

  testWidgets('7 · el bloqueo dice «Te mandamos un correo»', (tester) async {
    final gestor = _gestor(
      (_) => _json({'code': 'cuenta_bloqueada', 'message': 'B', 'lockedUntil': '2026-12-28T17:57:00Z'}, 423),
    );
    addTearDown(gestor.dispose);
    await _montar(tester, LoginWebScreen(gestor: gestor));
    await tester.pumpAndSettle();

    final campos = find.byType(EditableText);
    await tester.enterText(campos.at(0), 'laura@ejemplo.mx');
    await tester.enterText(campos.at(1), 'una-clave-larga');
    await tester.tap(find.widgetWithText(RisegButton, 'Iniciar sesión'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Te mandamos un correo', findRichText: true), findsOneWidget);
    expect(find.textContaining('al dueño de la cuenta', findRichText: true), findsNothing);
  });

  testWidgets('4 · el avatar se llama «Mi cuenta» para el lector de pantalla', (tester) async {
    final semantica = tester.ensureSemantics();
    var abrio = 0;
    await _montar(
      tester,
      MarcoAdministra(
        destinos: const [ShellDestination(path: '/organizacion', label: 'Organización', icon: Icons.apartment_outlined)],
        indiceActivo: 0,
        alElegirDestino: (_) {},
        empresa: 'Limpiezas del Valle',
        usuario: 'Laura Méndez',
        correo: 'laura@ejemplo.mx',
        alCerrarSesion: () async {},
        cuerpo: const SizedBox.shrink(),
        logotipos: LogotiposDeEmpresa((_) async => null),
        alAbrirMiCuenta: () => abrio++,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('marco_mi_cuenta')), findsOneWidget);
    final avatar = find.bySemanticsLabel('Mi cuenta');
    expect(avatar, findsOneWidget);
    expect(tester.getSemantics(avatar).hasFlag(SemanticsFlag.isButton), isTrue);
    await tester.tap(find.byKey(const Key('marco_mi_cuenta')));
    expect(abrio, 1);
    semantica.dispose();
  });

  testWidgets('4 · quien no tiene accesos también llega a «Mi cuenta»', (tester) async {
    var abrio = 0;
    await _montar(
      tester,
      SinAccesosWebScreen(nombre: 'Laura', empresa: 'Limpiezas del Valle', alCerrarSesion: () {}, alAbrirMiCuenta: () => abrio++),
    );
    await tester.tap(find.byKey(const Key('sin_accesos_mi_cuenta')));
    expect(abrio, 1);
  });

  testWidgets('4 · sin repositorio de Mi cuenta, el botón no aparece', (tester) async {
    await _montar(tester, SinAccesosWebScreen(nombre: 'Laura', empresa: 'Limpiezas del Valle', alCerrarSesion: () {}));
    expect(find.byKey(const Key('sin_accesos_mi_cuenta')), findsNothing);
  });
}

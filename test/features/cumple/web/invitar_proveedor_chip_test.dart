import 'dart:async';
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
import 'package:riseg_one/features/cumple/web/presentation/invitar_proveedor_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/piezas_de_cumple.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// Arreglo de la corrida (1-ene-2027), W6: el estado elegido en «Invitar proveedor» se lee
/// (letra blanca sobre verde), no blanco sobre verde pálido.
class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async => guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2026, 12, 14, 12);

  Future<ApiClientAutenticado> api(FutureOr<http.Response> Function(http.Request p) responder) async {
    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        if (p.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'accessToken': 'at_1',
              'accessExpiresAt': t0.add(const Duration(minutes: 30)).toIso8601String(),
              'refreshToken': 'rt_1',
              'refreshExpiresAt': t0.add(const Duration(days: 14)).toIso8601String(),
              'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Demo',
              'email': 'ana@demo.mx',
            }),
            200,
          );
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
  testWidgets('W6: el chip del estado elegido lleva letra blanca sobre verde', (tester) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cliente = await api((_) => http.Response('{}', 404));

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: TemaDeCumple(
          child: InvitarProveedorScreen(
            repositorio: CumpleRepositorioHttp(cliente),
            empresaId: '0193f0a0-0000-7000-8000-000000000001',
            alTerminar: (_, {required correoSalio}) {},
            alCancelar: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chip = find.byWidgetPredicate((w) => w is FilterChip && w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('cumple-estado-')).first;
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    final elegido = tester.widget<FilterChip>(chip);
    expect(elegido.selected, isTrue);
    expect(elegido.selectedColor, ColoresDeCumple.verde);
    expect(elegido.checkmarkColor, Colors.white);
    final letra = tester.widget<Text>(find.descendant(of: chip, matching: find.byType(Text)).first);
    expect(letra.style?.color, Colors.white);
  });
}

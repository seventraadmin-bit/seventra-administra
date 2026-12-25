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
import 'package:riseg_one/features/cumple/web/modelos/listas_del_sat.dart';
import 'package:riseg_one/features/cumple/web/presentation/listas_del_sat_del_proveedor.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-7A · la tarjeta «Revisado en las listas del SAT» de la ficha del proveedor. Datos inventados.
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

http.Response _json(Object cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, dynamic> _lista(String kind, String name,
        {bool appears = false, String? situation, String? effect, String? asOf, String? checkedAt}) =>
    {
      'kind': kind,
      'name': name,
      'appears': appears,
      'situation': situation,
      'effect': effect,
      'asOf': asOf,
      'checkedAt': checkedAt,
    };

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2026, 12, 14, 12);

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

  Future<void> pintar(WidgetTester tester, http.Response Function(http.Request p) responder) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cliente = await api(responder);
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListasDelSatDelProveedor(
              repositorio: CumpleRepositorioHttp(cliente),
              empresaId: _empresa,
              ligaId: _liga,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('lee la lista con su fecha y sin revisar si nunca se bajó', () {
    final l = ListaDelSat.deJson(_lista('lista_69b', 'Lista 69-B del SAT',
        appears: true, situation: 'Presunto', effect: 'amarillo', asOf: '2026-11-30', checkedAt: '2026-12-14T08:00:00Z'));
    expect((l.aparece, l.efecto, l.actualizadaAl?.day, l.sinRevisar), (true, 'amarillo', 30, false));
    expect(ListaDelSat.deJson(_lista('lista_69', 'Artículo 69')).sinRevisar, isTrue);
    expect(ListaDelSat.deJson(_lista('lista_69b_bis', 'Bis')).queEs, 'Pérdidas fiscales transmitidas');
  });

  testWidgets('pinta cada lista: presunto amarillo, aviso, no aparece y sin revisar', (tester) async {
    String? pedida;
    await pintar(tester, (p) {
      pedida = p.url.path;
      return _json([
        _lista('lista_69b', 'Lista 69-B del SAT',
            appears: true, situation: 'Presunto', effect: 'amarillo', asOf: '2026-11-30', checkedAt: '2026-12-14T08:00:00Z'),
        _lista('lista_69b_bis', 'Lista 69-B Bis del SAT', asOf: '2026-10-09', checkedAt: '2026-12-14T08:00:00Z'),
        _lista('lista_69', 'Listas del artículo 69 del SAT',
            appears: true, situation: 'Crédito firme · No localizado', effect: 'aviso', checkedAt: '2026-12-14T08:00:00Z'),
      ]);
    });

    expect(pedida, endsWith('/cumple/suppliers/$_liga/sat-lists'));
    expect(find.text('Revisado en las listas del SAT'), findsOneWidget);
    final b69 = find.byKey(const Key('cumple-lista-lista_69b'));
    expect(find.descendant(of: b69, matching: find.text('Presunto')), findsOneWidget);
    expect(find.descendant(of: b69, matching: find.textContaining('No detiene el pago')), findsOneWidget);
    expect(find.descendant(of: b69, matching: find.textContaining('Lista al')), findsOneWidget);
    final bis = find.byKey(const Key('cumple-lista-lista_69b_bis'));
    expect(find.descendant(of: bis, matching: find.text('No aparece')), findsOneWidget);
    final a69 = find.byKey(const Key('cumple-lista-lista_69'));
    expect(find.descendant(of: a69, matching: find.text('Crédito firme · No localizado')), findsOneWidget);
    expect(find.descendant(of: a69, matching: find.text('Aviso: no detiene el pago.')), findsOneWidget);
  });

  testWidgets('definitivo es rojo y lo nunca bajado dice «Sin revisar», nunca «No aparece»', (tester) async {
    await pintar(tester, (p) => _json([
      _lista('lista_69b', 'Lista 69-B del SAT',
          appears: true, situation: 'Definitivo', effect: 'rojo', asOf: '2026-11-30', checkedAt: '2026-12-14T08:00:00Z'),
      _lista('lista_69', 'Listas del artículo 69 del SAT'),
    ]));
    expect(find.text('Definitivo'), findsOneWidget);
    expect(find.textContaining('Detiene el pago'), findsOneWidget);
    expect(find.text('Sin revisar'), findsOneWidget);
    expect(find.text('No aparece'), findsNothing);
  });

  testWidgets('si falla, lo dice y deja intentar de nuevo', (tester) async {
    await pintar(tester, (p) => http.Response('{}', 500));
    expect(find.text('No se pudieron cargar las listas del SAT'), findsOneWidget);
    expect(find.text('Intentar de nuevo'), findsOneWidget);
  });
}

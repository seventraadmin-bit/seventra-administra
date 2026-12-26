import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/app/shell/apartados_web.dart' as apartados;
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/campana.dart';
import 'package:riseg_one/features/cumple/web/presentation/mis_correos_cumple_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/piezas_de_cumple.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-9B · «Mis correos de Cumple», en Configuración. Datos inventados.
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

http.Response _json(Object? cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, Object?> _grupo(String code, String audience, String name, {String delivery = 'diario', bool enabled = true, bool locked = false}) => {
  'code': code,
  'audience': audience,
  'name': name,
  'description': 'Descripción de $name.',
  'delivery': delivery,
  'enabled': enabled,
  'locked': locked,
};

Map<String, Object?> _misCorreos({bool maestro = true, bool proveedor = true}) => {
  'sendHour': '07:00',
  'isMaestro': maestro,
  'groups': [
    _grupo('cli_pagos', 'cliente', 'Se detuvo o se liberó un pago', delivery: 'al_momento', locked: maestro),
    _grupo('cli_vencidos', 'cliente', 'Documentos vencidos de tus proveedores'),
    _grupo('cli_resumen', 'cliente', 'Resumen de los lunes', enabled: false),
    if (proveedor) _grupo('prov_fechas', 'proveedor', 'Fechas de tus documentos y la lista del mes'),
  ],
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2027, 1, 4, 12);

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

  Future<void> pintar(WidgetTester tester, http.Response Function(http.Request p) responder) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = await tester.runAsync(() => repo(responder));
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: MisCorreosCumpleScreen(repositorio: r!, empresaId: _empresa),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  Switch interruptor(WidgetTester tester, String codigo) => tester.widget<Switch>(find.byKey(Key('interruptor-$codigo')));

  test('lee los correos y tolera lo que falte', () {
    final m = MisCorreosDeCumple.deJson(_misCorreos());
    expect((m.hora, m.esMaestro, m.grupos.length), ('07:00', true, 4));
    expect((m.grupos.first.alMomento, m.grupos.first.fijo), (true, true));
    expect(m.grupos[2].prendido, isFalse);
    final vacio = MisCorreosDeCumple.deJson(const {});
    expect((vacio.hora, vacio.esMaestro, vacio.grupos.length), ('07:00', false, 0));
    expect(CorreoDeCumple.deJson(const {}).prendido, isTrue);
  });

  testWidgets('separa como cliente y como proveedor, y el Maestro no puede apagar el pago detenido', (tester) async {
    await pintar(tester, (p) => _json(_misCorreos()));

    expect(find.byKey(const Key('correos-cliente')), findsOneWidget);
    expect(find.byKey(const Key('correos-proveedor')), findsOneWidget);
    expect(find.textContaining('a las 07:00'), findsOneWidget);
    expect(find.text('Como Maestro, éste siempre te llega.'), findsOneWidget);
    expect(find.text('Al momento'), findsOneWidget);

    final fijo = interruptor(tester, 'cli_pagos');
    expect(fijo.value, isTrue);
    expect(fijo.onChanged, isNull);
    expect(interruptor(tester, 'cli_resumen').value, isFalse);
  });

  testWidgets('sin el lado de proveedor no sale su bloque; sin Maestro el pago se puede apagar', (tester) async {
    await pintar(tester, (p) => _json(_misCorreos(maestro: false, proveedor: false)));
    expect(find.byKey(const Key('correos-proveedor')), findsNothing);
    expect(find.text('Como Maestro, éste siempre te llega.'), findsNothing);
    expect(interruptor(tester, 'cli_pagos').onChanged, isNotNull);
  });

  testWidgets('al cambiar se guarda en el momento', (tester) async {
    final cambios = <(String, Object?)>[];
    await pintar(tester, (p) {
      if (p.method == 'PUT') {
        cambios.add((p.url.path.split('/').last, jsonDecode(p.body)['enabled']));
        return http.Response('', 204);
      }
      return _json(_misCorreos());
    });

    await tester.tap(find.byKey(const Key('interruptor-cli_vencidos')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(cambios, [('cli_vencidos', false)]);
    expect(interruptor(tester, 'cli_vencidos').value, isFalse);
    expect(find.text('Guardar'), findsNothing);
  });

  testWidgets('si falla, vuelve a como estaba', (tester) async {
    await pintar(tester, (p) => p.method == 'PUT' ? _json({'title': 'No'}, 409) : _json(_misCorreos()));

    await tester.tap(find.byKey(const Key('interruptor-cli_resumen')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(interruptor(tester, 'cli_resumen').value, isFalse);
  });

  testWidgets('los interruptores son verdes de Cumple, no azules', (tester) async {
    await pintar(tester, (p) => _json(_misCorreos(maestro: false)));
    final s = interruptor(tester, 'cli_vencidos');
    expect(s.trackColor!.resolve({WidgetState.selected}), ColoresDeCumple.verde);
    expect(s.activeTrackColor, ColoresDeCumple.verde);
    expect(s.thumbColor!.resolve({WidgetState.selected}), Colors.white);
  });

  testWidgets('si no se pueden leer, lo dice y deja intentar de nuevo', (tester) async {
    await pintar(tester, (p) => _json({'title': 'falló'}, 500));
    expect(find.text('No se pudieron cargar tus correos'), findsOneWidget);
    expect(find.text('Intentar de nuevo'), findsOneWidget);
  });

  test('la pestaña sólo se ofrece con un permiso de Cumple', () {
    final configuracion = apartados.apartados.firstWhere((a) => a.ruta == '/configuracion');
    final p = configuracion.pestanas.firstWhere((x) => x.id == 'correos-cumple');
    expect(p.nombre, 'Mis correos de Cumple');
    expect(p.permiso, isNull);
    expect(p.algunoDe, unorderedEquals(['cumple.proveedores.ver', 'cumple.clientes.ver']));
  });
}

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
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/avisos/web/presentation/campana_de_avisos.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/campana.dart';
import 'package:riseg_one/features/cumple/web/presentation/avisos_de_cumple.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-9A · los grupos de Cumple en la campana. Datos inventados.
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

http.Response _json(Object? cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, Object?> _aviso(String titulo, String detalle, String tono, [Map<String, Object?>? destino]) => {
  'title': titulo,
  'detail': detalle,
  'tone': tono,
  if (destino != null) 'target': destino,
};

final _campana = {
  'groups': [
    {
      'code': 'cli_pagos_detenidos',
      'audience': 'cliente',
      'name': 'Pagos detenidos',
      'count': 1,
      'items': [
        _aviso('Limpieza Horizonte · Limpieza de oficinas', 'Pago del 30/dic/2026 detenido: falta la opinión del IMSS', 'rojo', {
          'screen': 'ficha_proveedor',
          'linkId': _liga,
        }),
      ],
    },
    {
      'code': 'cli_proveedores',
      'audience': 'cliente',
      'name': 'Proveedores',
      'count': 7,
      'items': [
        for (var i = 1; i <= 5; i++) _aviso('Proveedor Demo $i', 'Le falta un documento', 'ambar', {'screen': 'proveedores'}),
      ],
    },
    {'code': 'cli_contrato', 'audience': 'cliente', 'name': 'Contrato', 'count': 0, 'items': <Object>[]},
    {
      'code': 'cli_pagos_manana',
      'audience': 'cliente',
      'name': 'Pagos de mañana',
      'count': 1,
      'items': [_aviso('Mañana puedes pagar a 3 de 4', 'Uno sigue en rojo', 'verde')],
    },
    {
      'code': 'prov_por_subir',
      'audience': 'proveedor',
      'name': 'Por subir',
      'count': 1,
      'items': [_aviso('Corporativo Ejemplo · Opinión del SAT', 'Vence el 3/ene/2027', 'info', {'screen': 'este_mes', 'linkId': _liga})],
    },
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

  test('lee la campana y tolera lo que falte', () {
    final c = CampanaDeCumple.deJson(_campana);
    expect(c.grupos.length, 5);
    expect(c.grupo('cli_proveedores')!.cuantos, 7);
    expect(c.grupo('cli_pagos_detenidos')!.avisos.single.destino!.ligaId, _liga);
    expect(c.grupo('nada'), isNull);
    final vacio = CampanaDeCumple.deJson(const {'groups': 'x'});
    expect(vacio.grupos, isEmpty);
    final a = AvisoDeCumple.deJson(const {'tone': 'raro'});
    expect((a.titulo, a.tono, a.destino), ('', TonoDeAviso.info, null));
  });

  group('los grupos según lo que ve la sesión', () {
    Future<List<GrupoDeAvisos>> grupos({required bool cliente, required bool manana, required bool proveedor}) async {
      final r = await repo((p) => _json(_campana));
      return AvisosDeCumple(r).grupos(
        empresaId: _empresa,
        comoCliente: cliente,
        pagosDeManana: manana,
        comoProveedor: proveedor,
        abrir: (_, _) {},
        reintentar: () {},
      );
    }

    test('sólo cliente, sin pagos de mañana', () async {
      final g = await grupos(cliente: true, manana: false, proveedor: false);
      expect(g.map((x) => x.nombre), [
        'Cumple · Pagos detenidos',
        'Cumple · Proveedores por atender',
        'Cumple · El contrato no cuadra',
        'Cumple · Listas del SAT',
        'Cumple · Documentos que se borran pronto',
      ]);
    });

    test('cliente con pagos de mañana, y proveedor', () async {
      final g = await grupos(cliente: true, manana: true, proveedor: true);
      expect(g.length, 12);
      expect(g[4].nombre, 'Cumple · Documentos que se borran pronto');
      expect(g[5].nombre, 'Cumple · Pagos de mañana');
      expect(g[6].nombre, 'Cumple · Te detuvieron un pago');
      expect(g.last.nombre, 'Cumple · Documentos que se borran pronto');
      expect(GruposDeLaCampana.cliente.map((x) => x.$1), contains('cli_conservacion'));
      expect(GruposDeLaCampana.proveedor.map((x) => x.$1), contains('prov_conservacion'));
    });

    test('sin ninguno de los dos lados no hay grupos de Cumple', () async {
      expect(await grupos(cliente: false, manana: true, proveedor: false), isEmpty);
    });
  });

  test('una sola petición para todos los grupos, el tono se traduce y el toque lleva su destino', () async {
    var peticiones = 0;
    final r = await repo((p) {
      expect(p.url.path, endsWith('/companies/$_empresa/cumple/bell'));
      peticiones++;
      return _json(_campana);
    });
    final abiertos = <(String?, String?, String)>[];
    final g = AvisosDeCumple(r).grupos(
      empresaId: _empresa,
      comoCliente: true,
      pagosDeManana: true,
      comoProveedor: true,
      abrir: (d, grupo) => abiertos.add((d?.pantalla, d?.ligaId, grupo)),
      reintentar: () {},
    );

    final leidos = await Future.wait(g.map((x) => x.leer()));
    expect(peticiones, 1);

    expect(leidos[0].single.urgencia, RisegStatusTone.error);
    // 7 en total: se pintan 5 y la sexta dice que hay más.
    expect(leidos[1].length, maximoPorGrupo + 1);
    expect(leidos[1].first.urgencia, RisegStatusTone.warning);
    expect(leidos[2], isEmpty);
    // El 4 es «Documentos que se borran pronto» (CU-13), vacío aquí.
    expect(leidos[4], isEmpty);
    expect(leidos[5].single.urgencia, RisegStatusTone.success);
    expect(leidos[7].single.urgencia, RisegStatusTone.neutral);

    leidos[0].single.alAbrir();
    leidos[7].single.alAbrir();
    g[1].verTodos();
    expect(abiertos, [
      ('ficha_proveedor', _liga, 'cli_pagos_detenidos'),
      ('este_mes', _liga, 'prov_por_subir'),
      (null, null, 'cli_proveedores'),
    ]);

    // La siguiente vuelta vuelve a preguntar: no hay caché.
    await Future.wait(g.map((x) => x.leer()));
    expect(peticiones, 2);
  });

  test('con error no es un cero: el primer grupo lo dice una vez y se puede reintentar', () async {
    final r = await repo((p) => _json({'title': 'falló'}, 500));
    var reintentos = 0;
    final g = AvisosDeCumple(r).grupos(
      empresaId: _empresa,
      comoCliente: true,
      pagosDeManana: false,
      comoProveedor: true,
      abrir: (_, _) {},
      reintentar: () => reintentos++,
    );
    final leidos = await Future.wait(g.map((x) => x.leer()));
    expect(leidos.first.single.titulo, 'No se pudieron revisar los avisos de Cumple');
    expect(leidos.first.single.urgencia, RisegStatusTone.error);
    expect(leidos.skip(1).every((l) => l.isEmpty), isTrue);
    leidos.first.single.alAbrir();
    expect(reintentos, 1);
  });

  testWidgets('la campana pinta los avisos de Cumple sin montos', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = await tester.runAsync(() => repo((p) => _json(_campana)));
    final g = AvisosDeCumple(r!).grupos(
      empresaId: _empresa,
      comoCliente: true,
      pagosDeManana: true,
      comoProveedor: false,
      abrir: (_, _) {},
      reintentar: () {},
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          appBar: AppBar(actions: [CampanaDeAvisos(grupos: g)]),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('campana_de_avisos')));
    await tester.pumpAndSettle();

    expect(find.text('CUMPLE · PAGOS DETENIDOS'), findsOneWidget);
    expect(find.text('Limpieza Horizonte · Limpieza de oficinas'), findsOneWidget);
    expect(find.text('Mañana puedes pagar a 3 de 4'), findsOneWidget);
    final textos = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText() ?? '');
    expect(textos.where((t) => t.contains(r'$')), isEmpty);
  });
}

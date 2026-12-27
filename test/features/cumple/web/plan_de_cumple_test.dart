import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/api/api_error_parser.dart';
import 'package:riseg_one/core/api/api_respuesta.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/error/failure.dart';
import 'package:riseg_one/core/error/mensajes_humanos.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/campana.dart';
import 'package:riseg_one/features/cumple/web/modelos/cumple.dart';
import 'package:riseg_one/features/cumple/web/modelos/estado_comercial.dart';
import 'package:riseg_one/features/cumple/web/presentation/avisos_de_cumple.dart';
import 'package:riseg_one/features/cumple/web/presentation/franja_del_plan.dart';
import 'package:riseg_one/features/cumple/web/presentation/inicio_cumple_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/mis_clientes_screen.dart';
import 'package:riseg_one/features/organizacion/web/modelos/plan_de_producto.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-10 · el aviso del plan de Cumple (imagen 7), el proveedor de un cliente en pausa, el grupo
/// del plan en la campana y los mensajes del servidor. Datos inventados.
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
const _organizacion = '0193f0a0-0000-7000-8000-0000000000aa';

http.Response _json(Object? cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, Object?> _plan(Map<String, Object?>? comercial) => {
  'productCode': 'cumple',
  'productName': 'Seventra Cumple',
  'planCode': 'cumple_esencial',
  'planName': 'Cumple Esencial',
  'status': 'active',
  'billingPeriod': 'monthly',
  'capacities': <Object>[],
  if (comercial != null) 'commercial': comercial,
};

EstadoComercialDeCumple _estado(String codigo) => EstadoComercialDeCumple.deJson({
  'status': codigo,
  'paidThrough': '2027-01-22',
  'graceEndsOn': '2027-01-29',
  'pauseStartedOn': '2027-01-30',
  'downloadUntil': '2027-04-22',
})!;

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2027, 1, 24, 12);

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

  group('el estado del plan', () {
    test('lee las fechas y el vencimiento es el día siguiente al último pagado', () {
      final e = _estado('gracia');
      expect(e.estado, EstadoDelPlanDeCumple.gracia);
      expect(e.pagadoHasta!.enTexto, '2027-01-22');
      expect(e.vence!.enTexto, '2027-01-23');
      expect(e.graciaHasta!.enTexto, '2027-01-29');
      expect(e.pausaDesde!.enTexto, '2027-01-30');
      expect(e.descargaHasta!.enTexto, '2027-04-22');
    });

    test('un estado desconocido o ausente no inventa nada', () {
      expect(EstadoComercialDeCumple.deJson({'status': 'raro'}), isNull);
      expect(EstadoComercialDeCumple.deJson(null), isNull);
      expect(EstadoComercialDeCumple.deJson('x'), isNull);
      final sinFechas = EstadoComercialDeCumple.deJson({'status': 'pausa'})!;
      expect((sinFechas.pagadoHasta, sinFechas.vence), (null, null));
    });

    test('el plan del producto trae su estado comercial; Administra no', () {
      final conCobro = PlanDeProducto.desdeJson(_plan({'status': 'por_vencer', 'paidThrough': '2027-01-22'}));
      expect(conCobro.when(ok: (p) => p.comercial?.estado, failure: (_) => null), EstadoDelPlanDeCumple.porVencer);
      final sin = PlanDeProducto.desdeJson(_plan(null));
      expect(sin.when(ok: (p) => p.comercial, failure: (_) => 'falló'), isNull);
    });
  });

  group('lo que dice el aviso', () {
    String? texto(String codigo, {bool maestro = false}) {
      final t = FranjaDelPlanDeCumple.textoPara(_estado(codigo), esMaestro: maestro);
      return t == null ? null : '${t.titulo} ${t.detalle}';
    }

    test('al corriente y sin cobro registrado no avisan', () {
      expect(texto('al_corriente', maestro: true), isNull);
      expect(texto('sin_cobro', maestro: true), isNull);
      expect(FranjaDelPlanDeCumple.textoPara(null, esMaestro: true), isNull);
    });

    test('por vencer sólo lo ve el Maestro, con el mismo día que dirá la gracia', () {
      expect(texto('por_vencer'), isNull);
      expect(texto('por_vencer', maestro: true), contains('vence el 22 de enero'));
      expect(texto('gracia'), contains('venció el 22 de enero'));
    });

    test('gracia: hasta cuándo pagar y que los proveedores siguen entregando', () {
      final t = texto('gracia')!;
      expect(t, contains('venció el 22 de enero'));
      expect(t, contains('hasta el 29 de enero'));
      expect(t, contains('tus proveedores siguen entregando'));
    });

    test('pausa: desde cuándo, y que no se detienen pagos', () {
      final t = texto('pausa')!;
      expect(t, contains('en pausa desde el 30 de enero'));
      expect(t, contains('ni se detienen pagos'));
    });

    test('cancelado: hasta cuándo descargar', () {
      expect(texto('cancelado'), contains('antes del 22 de abril'));
    });

    testWidgets('se pinta con la llave de su estado', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: Scaffold(
            body: Column(
              children: [
                FranjaDelPlanDeCumple(estado: _estado('pausa'), esMaestro: false),
                FranjaDelPlanDeCumple(estado: _estado('al_corriente'), esMaestro: true),
              ],
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('cumple-plan-franja-pausa')), findsOneWidget);
      expect(find.byKey(const Key('cumple-plan-franja-al_corriente')), findsNothing);
    });
  });

  test('el repositorio lee el estado del plan de la organización', () async {
    final r = await repo((p) {
      expect(p.url.path, endsWith('/organizations/$_organizacion/products/cumple/plan'));
      return _json(_plan({'status': 'gracia', 'paidThrough': '2027-01-22', 'graceEndsOn': '2027-01-29'}));
    });
    final e = await r.estadoDelPlan(_organizacion);
    expect(e.when(ok: (x) => x?.estado, failure: (_) => null), EstadoDelPlanDeCumple.gracia);

    final sinCobro = await (await repo((p) => _json(_plan(null)))).estadoDelPlan(_organizacion);
    expect(sinCobro.when(ok: (x) => x, failure: (_) => 'falló'), isNull);
  });

  group('el Resumen de Cumple', () {
    Future<void> pintar(WidgetTester tester, {required bool maestro, required Map<String, Object?> comercial}) async {
      tester.view.physicalSize = const Size(1400, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final r = await tester.runAsync(
        () => repo((p) {
          final ruta = p.url.path;
          if (ruta.endsWith('/products/cumple/plan')) return _json(_plan(comercial));
          if (ruta.endsWith('/status')) return _json({'items': <Object>[]});
          return _json({'items': <Object>[]});
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: InicioCumpleScreen(
            repositorio: r!,
            empresaId: _empresa,
            empresaNombre: 'Grupo Industrial Demo',
            veProveedores: true,
            veClientes: false,
            alAbrirVigentes: () {},
            alAbrirInvitaciones: () {},
            alAbrirClientes: () {},
            organizationId: _organizacion,
            esMaestro: maestro,
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pumpAndSettle();
    }

    testWidgets('en gracia, el aviso ámbar arriba', (tester) async {
      await pintar(tester, maestro: false, comercial: {'status': 'gracia', 'paidThrough': '2027-01-22', 'graceEndsOn': '2027-01-29'});
      expect(find.byKey(const Key('cumple-plan-franja-gracia')), findsOneWidget);
      expect(find.textContaining('Tienes hasta el 29 de enero para pagar.'), findsOneWidget);
    });

    testWidgets('por vencer: el Maestro lo ve y otro usuario no', (tester) async {
      await pintar(tester, maestro: false, comercial: {'status': 'por_vencer', 'paidThrough': '2027-01-22'});
      expect(find.byKey(const Key('cumple-plan-franja-por_vencer')), findsNothing);
      await pintar(tester, maestro: true, comercial: {'status': 'por_vencer', 'paidThrough': '2027-01-22'});
      expect(find.byKey(const Key('cumple-plan-franja-por_vencer')), findsOneWidget);
    });
  });

  group('el proveedor de un cliente en pausa', () {
    test('la liga trae la pausa, y sin el campo no está en pausa', () {
      expect(LigaDeCumple.deJson(const {'id': 'a', 'status': 'active', 'paused': true}).pausado, isTrue);
      expect(LigaDeCumple.deJson(const {'id': 'a', 'status': 'active'}).pausado, isFalse);
    });

    testWidgets('Mis clientes dice que pausó, sin motivo ni nada del cobro', (tester) async {
      tester.view.physicalSize = const Size(1600, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final r = await tester.runAsync(
        () => repo((p) {
          if (p.url.path.endsWith('/cumple/clients')) {
            return _json({
              'items': [
                {'id': 'l1', 'clientCompanyName': 'Grupo Industrial Demo', 'serviceDescription': 'Limpieza', 'status': 'active', 'paused': true},
                {'id': 'l2', 'clientCompanyName': 'Comercial del Norte Demo', 'serviceDescription': 'Limpieza', 'status': 'active'},
              ],
            });
          }
          return _json({'items': <Object>[]});
        }),
      );
      await tester.pumpWidget(
        MaterialApp(theme: MarcaSeventra.tema(), home: MisClientesScreen(repositorio: r!, empresaId: _empresa)),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cumple-cliente-en-pausa-l1')), findsOneWidget);
      expect(find.byKey(const Key('cumple-cliente-en-pausa-l2')), findsNothing);
      expect(find.textContaining('Grupo Industrial Demo pausó sus solicitudes en Cumple.'), findsOneWidget);
      expect(find.text('Pausó sus solicitudes en Cumple'), findsOneWidget);
      expect(find.textContaining('cobro'), findsNothing);
      expect(find.textContaining('pagó'), findsNothing);
    });
  });

  group('el grupo del plan en la campana', () {
    Future<List<String>> nombres({required bool maestro}) async {
      final r = await repo((p) => _json({'groups': <Object>[]}));
      return AvisosDeCumple(r)
          .grupos(
            empresaId: _empresa,
            comoCliente: true,
            pagosDeManana: true,
            comoProveedor: false,
            abrir: (_, _) {},
            reintentar: () {},
            planDelMaestro: maestro,
          )
          .map((g) => g.nombre)
          .toList();
    }

    test('sólo el Maestro lo tiene, al final de los del cliente', () async {
      expect(await nombres(maestro: false), isNot(contains('Cumple · Tu plan de Cumple')));
      final delMaestro = await nombres(maestro: true);
      expect(delMaestro.last, 'Cumple · Tu plan de Cumple');
      expect(GruposDeLaCampana.planDelCliente, 'cli_plan');
    });

    test('su aviso lleva al plan', () async {
      final r = await repo(
        (p) => _json({
          'groups': [
            {
              'code': 'cli_plan',
              'audience': 'cliente',
              'name': 'Tu plan de Cumple',
              'count': 1,
              'items': [
                {'title': 'Tu plan de Cumple venció', 'detail': 'Tienes hasta el 29 de enero', 'tone': 'ambar', 'target': {'screen': 'plan-cumple'}},
              ],
            },
          ],
        }),
      );
      final abiertos = <(String?, String)>[];
      final g = AvisosDeCumple(r).grupos(
        empresaId: _empresa,
        comoCliente: true,
        pagosDeManana: false,
        comoProveedor: false,
        abrir: (d, grupo) => abiertos.add((d?.pantalla, grupo)),
        reintentar: () {},
        planDelMaestro: true,
      );
      final filas = await g.last.leer();
      filas.single.alAbrir();
      expect(abiertos, [('plan-cumple', 'cli_plan')]);
    });
  });

  test('los 409 del plan conservan el mensaje del servidor para enseñarlo tal cual', () {
    for (final codigo in CodigosDelPlanDeCumple.todos) {
      final f = ApiErrorParser.interpretar(
        ApiRespuesta(
          statusCode: 409,
          cuerpo: jsonEncode({'code': codigo, 'message': 'Tu plan de Cumple permite 3 usuarios. Pide uno adicional o cambia de plan.'}),
          headers: const {},
        ),
      );
      expect((f.statusCode, f.codigo, f.message), (409, codigo, 'Tu plan de Cumple permite 3 usuarios. Pide uno adicional o cambia de plan.'));
    }
  });

  test('la pantalla enseña el texto del plan, no «no se pudo abrir la empresa»', () {
    // Pagos, Este mes, Personal y las demás pantallas de Cumple traducen sus fallos con
    // deEmpresa: ahí es donde el rechazo del plan tiene que llegar intacto.
    const texto = 'Tu plan de Cumple venció. Mientras pagas sólo puedes consultar y descargar.';
    for (final codigo in CodigosDelPlanDeCumple.todos) {
      final f = ApiHttpFailure(statusCode: 409, codigo: codigo, message: texto);
      expect(MensajesHumanos.deEmpresa(f), texto);
      expect(MensajesHumanos.deMutacion(f), texto);
    }
    // Un 409 cualquiera sigue con el texto de siempre, y uno del plan sin texto también.
    expect(MensajesHumanos.deEmpresa(const ApiHttpFailure(statusCode: 409, codigo: 'otro', message: 'x')), 'No se pudo abrir la empresa.');
    expect(MensajesHumanos.deEmpresa(const ApiHttpFailure(statusCode: 409, codigo: 'cumple_plan_en_pausa', message: ' ')), 'No se pudo abrir la empresa.');
  });

  test('las fechas del aviso son días de México, sin hora', () {
    expect(DiaDeNegocio.deTexto('2027-01-22')!.masDias(1).enTexto, '2027-01-23');
  });
}

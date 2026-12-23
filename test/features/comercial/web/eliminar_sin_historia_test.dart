// D-112 · BORRAR LO QUE NO TIENE HISTORIA: un cliente, un servicio o una línea comercial.
//
// ## Lo que se fija aquí
//
//  1. **«Eliminar» sólo lo ve el Maestro.** A cualquier otro el servidor le contesta 403,
//     y un botón que siempre falla no se enseña;
//  2. **el motivo es obligatorio**: sin él no viaja nada;
//  3. **con historia se explica**: la frase del servidor, lo que lo detiene, y la salida
//     correcta —terminarlo o dar de baja la línea— en lugar de borrar;
//  4. **sin historia se borra y se regresa**: el cliente a la lista, el servicio a donde se
//     vino, la línea se queda y la sección se vuelve a leer;
//  5. **a 1440 y a 420 de ancho nada se desborda.**
//
// Se montan las pantallas de verdad —el expediente del cliente, el del servicio y la sección
// de líneas— contra un servidor falso que contesta por ruta.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/app/shell/apartados_web.dart' show CapacidadesDeModulo;
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart' show RisegButton;
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/cobro_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/condiciones_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/servicios_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/presentation/expediente_cliente_web_screen.dart';
import 'package:riseg_one/features/comercial/web/presentation/expediente_servicio_web_screen.dart';
import 'package:riseg_one/features/comercial/web/presentation/seccion_comercial.dart';
import 'package:riseg_one/features/organizacion/web/datos/areas_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/puestos_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/sucursales_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/datos/empleados_repositorio_http.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import 'cobro_de_prueba.dart';

class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async =>
      guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

class _Pedida {
  _Pedida(this.metodo, this.url, this.cuerpo);

  final String metodo;
  final Uri url;
  final String cuerpo;
}

/// La lista que se abre al volver. **Cuenta cuántas veces se montó**: montarse es leer la
/// lista otra vez, que es lo que se quiere comprobar.
class _ListaFalsa extends StatefulWidget {
  const _ListaFalsa(this.titulo, this.alMontarse);

  final String titulo;
  final VoidCallback alMontarse;

  @override
  State<_ListaFalsa> createState() => _ListaFalsaState();
}

class _ListaFalsaState extends State<_ListaFalsa> {
  @override
  void initState() {
    super.initState();
    widget.alMontarse();
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text(widget.titulo)));
}

void main() {
  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  final t0 = DateTime.utc(2026, 12, 22, 12);

  const empresa = '0193f0a0-0000-7000-8000-000000000001';
  const clienteId = '0193f0a0-0000-7000-8000-0000000000c1';
  const servicioId = '0193f0a0-0000-7000-8000-0000000000a1';
  const lineaId = '0193f0a0-0000-7000-8000-0000000000f1';
  const hoy = DiaDeNegocio(2026, 12, 22);

  const todo = CapacidadesDeModulo(
    puedeVer: true,
    puedeCrear: true,
    puedeModificar: true,
    puedeArchivar: true,
  );

  final elCliente = {
    'id': clienteId,
    'code': 'CLI-000001',
    'commercialName': 'ACME',
    'status': 'active',
    'startedOn': '2025-03-01',
    'notes': null,
    'createdAt': '2026-09-15T10:00:00Z',
    'updatedAt': '2026-10-20T18:00:00Z',
  };

  final elServicio = {
    'id': servicioId,
    'clientId': clienteId,
    'code': 'SRV-000002',
    'name': 'Torre Norte',
    'serviceTypeId': '0193f0a0-0000-7000-8000-0000000000b1',
    'status': 'active',
    'temporalCondition': 'inforce',
    'startedOn': '2026-01-01',
    'endedOn': null,
    'notes': null,
    'supervisorEmployeeId': null,
    'administrativeBranchId': null,
    'responsibleContactId': null,
    'createdAt': '2026-10-20T18:00:00Z',
    'updatedAt': '2026-11-01T18:00:00Z',
  };

  final laLinea = {
    'id': lineaId,
    'serviceId': servicioId,
    'name': 'Guardia diurno',
    'kind': 'personal',
    'status': 'active',
    'updatedAt': '2026-11-01T18:00:00Z',
  };

  /// Lo que contesta `…/deletion-check`.
  Map<String, Object?> verificacion({
    required bool sePuede,
    String codigo = 'CLI-000001',
    String nombre = 'ACME',
    String mensaje = 'El cliente «ACME» no tiene historia: se puede eliminar.',
    List<String> razones = const [],
  }) => {
    'id': 'x',
    'code': codigo,
    'name': nombre,
    'canDelete': sePuede,
    'reasons': razones,
    'message': mensaje,
  };

  /// El servidor falso. **Contesta por ruta**; [responder] gana si devuelve algo.
  Future<(ApiClientAutenticado, List<_Pedida>)> servidor({
    http.Response? Function(_Pedida pedida)? responder,
    List<Map<String, Object?>>? lineas,
  }) async {
    final pedidas = <_Pedida>[];
    final lasLineas = lineas ?? [laLinea];

    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        if (p.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'accessToken': 'at_1',
              'accessExpiresAt': t0
                  .add(const Duration(minutes: 30))
                  .toIso8601String(),
              'refreshToken': 'rt_1',
              'refreshExpiresAt': t0
                  .add(const Duration(days: 14))
                  .toIso8601String(),
              'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Torres',
              'email': 'ana@seventra.mx',
            }),
            200,
          );
        }

        final pedida = _Pedida(p.method, p.url, p.body);
        pedidas.add(pedida);

        if (responder?.call(pedida) case final propia?) return propia;

        final ruta = p.url.path;

        if (ruta.endsWith('/indicators')) {
          return http.Response(
            jsonEncode({
              'activeServices': 0,
              'suspendedServices': 0,
              'monthlyAmount': const [],
              'closingAmount': const [],
              'seniorityMonths': 3,
            }),
            200,
          );
        }

        if (ruta.endsWith('/logo/content')) return http.Response('', 404);

        if (ruta.endsWith('/address')) {
          return http.Response(
            jsonEncode({'code': 'not_found', 'message': 'Sin domicilio.'}),
            404,
          );
        }

        if (ruta.endsWith('/billing-configuration')) {
          return respuestaDeCobro(p.url)!;
        }

        if (ruta.endsWith('/supervisor')) {
          return http.Response(
            jsonEncode({'code': 'not_found', 'message': 'Sin supervisor.'}),
            404,
          );
        }

        for (final lista in [
          '/fiscal-entities',
          '/contacts',
          '/contracts',
          '/branches',
          '/service-types',
          '/terms',
          '/shift-modalities',
          '/positions',
          '/salary-references',
        ]) {
          if (ruta.endsWith(lista)) return http.Response(jsonEncode(const []), 200);
        }

        if (ruta.endsWith('/commercial-lines')) {
          return http.Response(jsonEncode(lasLineas), 200);
        }

        if (ruta.endsWith('/services')) {
          return http.Response(
            jsonEncode({'items': const [], 'nextCursor': null}),
            200,
          );
        }

        if (ruta.contains('/services/')) {
          return http.Response(jsonEncode(elServicio), 200);
        }

        return http.Response(jsonEncode(elCliente), 200);
      }),
      logger: AppLogger.console(),
    );

    final gestor = GestorDeSesion(
      api: AuthApi(desnudo),
      almacen: _Almacen(),
      logger: AppLogger.console(),
      ahora: () => t0,
    );

    addTearDown(gestor.dispose);
    await gestor.iniciarSesion(email: 'ana@seventra.mx', password: 'x');

    return (ApiClientAutenticado(cliente: desnudo, gestor: gestor), pedidas);
  }

  void ventana(WidgetTester tester, {double ancho = 1600, double alto = 2600}) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1;

    addTearDown(tester.view.reset);
  }

  List<_Pedida> borrados(List<_Pedida> pedidas) =>
      pedidas.where((p) => p.metodo == 'DELETE').toList();

  List<_Pedida> preguntas(List<_Pedida> pedidas) => pedidas
      .where((p) => p.url.path.endsWith('/deletion-check'))
      .toList();

  /// El «Eliminar» del diálogo, que es el último en el árbol: el de la cabecera también
  /// dice «Eliminar».
  Finder confirmarEliminar() => find.text('Eliminar').last;

  // ===========================================================================
  // El cliente
  // ===========================================================================

  /// Monta el expediente del cliente dentro de un router con la lista detrás.
  Future<({List<_Pedida> pedidas, GoRouter router, List<int> listas})>
  montarCliente(
    WidgetTester tester, {
    bool esMaestro = true,
    http.Response? Function(_Pedida pedida)? responder,
    double ancho = 1600,
  }) async {
    ventana(tester, ancho: ancho);

    final (api, pedidas) = await servidor(responder: responder);
    final listas = <int>[0];

    final router = GoRouter(
      initialLocation: '/comercial/clientes/$clienteId',
      routes: [
        GoRoute(
          path: '/comercial/clientes',
          builder: (_, _) =>
              _ListaFalsa('Lista de clientes', () => listas[0]++),
        ),
        GoRoute(
          path: '/comercial/clientes/:id',
          builder: (contexto, estado) => ExpedienteClienteWebScreen(
            repositorio: ClientesRepositorioHttp(api),
            contratos: ContratosRepositorioHttp(api),
            empresaId: empresa,
            clienteId: estado.pathParameters['id']!,
            capacidades: todo,
            guardia: GuardiaDeSalida(),
            editando: false,
            alIrADentro: (_) {},
            alVolver: () => contexto.go('/comercial/clientes'),
            alConocerElNombre: (_, _) {},
            hoy: () => hoy,
            esMaestro: esMaestro,
          ),
        ),
      ],
    );

    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(theme: MarcaSeventra.tema(), routerConfig: router),
    );
    await tester.pumpAndSettle();

    return (pedidas: pedidas, router: router, listas: listas);
  }

  group('el cliente', () {
    testWidgets('«Eliminar» sale para el Maestro', (tester) async {
      await montarCliente(tester);

      expect(find.widgetWithText(RisegButton, 'Eliminar'), findsOneWidget);
    });

    testWidgets('quien no es Maestro NO ve «Eliminar»', (tester) async {
      await montarCliente(tester, esMaestro: false);

      expect(find.text('Eliminar'), findsNothing);
      // Y el resto de la cabecera sigue ahí: no es que no se pintara nada.
      expect(find.text('Cambiar estatus'), findsOneWidget);
    });

    testWidgets('sin historia pide el motivo, que es OBLIGATORIO', (tester) async {
      final m = await montarCliente(
        tester,
        responder: (p) => p.url.path.endsWith('/deletion-check')
            ? http.Response(jsonEncode(verificacion(sePuede: true)), 200)
            : null,
      );

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(preguntas(m.pedidas), hasLength(1));
      expect(find.text('Eliminar el cliente'), findsOneWidget);
      expect(find.textContaining('CLI-000001 · ACME'), findsOneWidget);
      expect(find.textContaining('No se puede deshacer'), findsOneWidget);

      // SIN MOTIVO NO VIAJA NADA.
      await tester.tap(confirmarEliminar());
      await tester.pumpAndSettle();

      expect(find.textContaining('Falta el motivo'), findsOneWidget);
      // «DEL CLIENTE», no «de el cliente» (ronda de D-112, 22-dic-2026).
      expect(find.textContaining('lo único que quedará del cliente.'), findsOneWidget);
      expect(find.textContaining('de el '), findsNothing);
      expect(borrados(m.pedidas), isEmpty);
    });

    testWidgets('sin historia borra con el motivo, regresa a la lista y la lista se recarga', (
      tester,
    ) async {
      final m = await montarCliente(
        tester,
        responder: (p) {
          if (p.url.path.endsWith('/deletion-check')) {
            return http.Response(jsonEncode(verificacion(sePuede: true)), 200);
          }

          if (p.metodo == 'DELETE') {
            return http.Response(
              jsonEncode({'id': clienteId, 'code': 'CLI-000001', 'name': 'ACME'}),
              200,
            );
          }

          return null;
        },
      );

      expect(m.listas.single, 0);

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Se capturó dos veces');
      await tester.pumpAndSettle();
      await tester.tap(confirmarEliminar());
      await tester.pumpAndSettle();

      final borrado = borrados(m.pedidas).single;
      expect(borrado.url.path, endsWith('/clients/$clienteId'));
      expect(jsonDecode(borrado.cuerpo), {'reason': 'Se capturó dos veces'});

      expect(m.router.state.uri.path, '/comercial/clientes');
      expect(find.text('Lista de clientes'), findsOneWidget);
      expect(m.listas.single, 1);
      expect(find.text('Se eliminó el cliente ACME.'), findsOneWidget);
    });

    testWidgets('con historia lo EXPLICA y ofrece terminarlo, sin borrar nada', (
      tester,
    ) async {
      final m = await montarCliente(
        tester,
        responder: (p) => p.url.path.endsWith('/deletion-check')
            ? http.Response(
                jsonEncode(
                  verificacion(
                    sePuede: false,
                    razones: ['2 contratos', '1 cobro'],
                    mensaje:
                        'No se puede eliminar el cliente «ACME»: tiene 2 contratos y 1 '
                        'cobro. Termínalo en lugar de eliminarlo.',
                  ),
                ),
                200,
              )
            : null,
      );

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('No se puede eliminar el cliente'), findsOneWidget);
      expect(find.textContaining('tiene 2 contratos y 1 cobro'), findsOneWidget);
      expect(find.textContaining('· 2 contratos'), findsOneWidget);
      expect(find.textContaining('· 1 cobro'), findsOneWidget);
      // NO SE PIDE MOTIVO PARA ALGO QUE NO SE PUEDE.
      expect(find.text('Eliminar el cliente'), findsNothing);

      // LA SALIDA: terminarlo, con su propio diálogo y su motivo.
      await tester.tap(find.text('Terminar el cliente'));
      await tester.pumpAndSettle();

      expect(find.text('Cambiar el estatus a Terminado'), findsOneWidget);
      expect(borrados(m.pedidas), isEmpty);
    });

    testWidgets('si le colgaron historia entre la pregunta y el borrado, el 409 se explica', (
      tester,
    ) async {
      final m = await montarCliente(
        tester,
        responder: (p) {
          if (p.url.path.endsWith('/deletion-check')) {
            return http.Response(jsonEncode(verificacion(sePuede: true)), 200);
          }

          if (p.metodo == 'DELETE') {
            return http.Response(
              jsonEncode({
                'code': 'tiene_historia',
                'message':
                    'No se puede eliminar el cliente «ACME»: tiene 1 contrato. '
                    'Termínalo en lugar de eliminarlo.',
                'reasons': ['1 contrato'],
              }),
              409,
            );
          }

          return null;
        },
      );

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Duplicado');
      await tester.pumpAndSettle();
      await tester.tap(confirmarEliminar());
      await tester.pumpAndSettle();

      expect(borrados(m.pedidas), hasLength(1));
      expect(find.text('No se puede eliminar el cliente'), findsOneWidget);
      expect(find.textContaining('tiene 1 contrato'), findsOneWidget);
      expect(find.textContaining('· 1 contrato'), findsOneWidget);
      // SE QUEDA EN EL EXPEDIENTE: no se borró nada.
      expect(m.router.state.uri.path, '/comercial/clientes/$clienteId');
    });

    for (final ancho in [1440.0, 420.0]) {
      testWidgets('a ${ancho.toInt()} de ancho no se desborda, ni con el diálogo abierto', (
        tester,
      ) async {
        await montarCliente(
          tester,
          ancho: ancho,
          responder: (p) => p.url.path.endsWith('/deletion-check')
              ? http.Response(jsonEncode(verificacion(sePuede: true)), 200)
              : null,
        );

        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Eliminar'));
        await tester.tap(find.text('Eliminar'));
        await tester.pumpAndSettle();

        expect(find.text('Eliminar el cliente'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ===========================================================================
  // El servicio
  // ===========================================================================

  /// Monta el expediente del servicio con la lista de servicios y la ficha del cliente
  /// detrás, para ver a cuál de las dos se vuelve.
  Future<
    ({List<_Pedida> pedidas, GoRouter router, List<int> servicios, List<int> fichas})
  >
  montarServicio(
    WidgetTester tester, {
    bool esMaestro = true,
    bool desdeElCliente = false,
    http.Response? Function(_Pedida pedida)? responder,
    double ancho = 1600,
    bool puedeTocarPrecios = true,
  }) async {
    ventana(tester, ancho: ancho, alto: 3200);

    final (api, pedidas) = await servidor(responder: responder);
    final servicios = <int>[0];
    final fichas = <int>[0];

    final router = GoRouter(
      initialLocation:
          '/comercial/servicios/$servicioId${desdeElCliente ? '?desde=cliente' : ''}',
      routes: [
        GoRoute(
          path: '/comercial/servicios',
          builder: (_, _) =>
              _ListaFalsa('Lista de servicios', () => servicios[0]++),
        ),
        GoRoute(
          path: '/comercial/clientes/:id',
          builder: (_, _) => _ListaFalsa('Ficha del cliente', () => fichas[0]++),
        ),
        GoRoute(
          path: '/comercial/servicios/:id',
          builder: (contexto, estado) => ExpedienteServicioWebScreen(
            repositorio: ServiciosRepositorioHttp(api),
            clientes: ClientesRepositorioHttp(api),
            sucursales: SucursalesRepositorioHttp(api),
            empleados: EmpleadosRepositorioHttp(api),
            contratos: ContratosRepositorioHttp(api),
            cobro: CobroRepositorioHttp(api),
            puedeCapturarCobro: false,
            puedeCorregirCobro: false,
            empresaId: empresa,
            servicioId: estado.pathParameters['id']!,
            capacidades: todo,
            puedeElegirSupervisor: false,
            condiciones: CondicionesRepositorioHttp(api),
            puestos: PuestosRepositorioHttp(api),
            areas: AreasRepositorioHttp(api),
            puedeTocarPrecios: puedeTocarPrecios,
            puedeVerSueldos: false,
            guardia: GuardiaDeSalida(),
            editando: false,
            alIrADentro: (_) {},
            alVolver: () => contexto.go('/comercial/servicios'),
            alConocerElNombre: (_, _) {},
            alMoverElTermino: () {},
            hoy: () => hoy,
            esMaestro: esMaestro,
            // LA MISMA REGLA QUE EL PORTÓN: `?desde=cliente` vuelve a la ficha del cliente.
            alEliminarse: (cliente) => contexto.go(
              estado.uri.queryParameters['desde'] == 'cliente'
                  ? '/comercial/clientes/$cliente'
                  : '/comercial/servicios',
            ),
          ),
        ),
      ],
    );

    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(theme: MarcaSeventra.tema(), routerConfig: router),
    );
    await tester.pumpAndSettle();

    return (pedidas: pedidas, router: router, servicios: servicios, fichas: fichas);
  }

  http.Response? servicioSinHistoria(_Pedida p) {
    if (p.url.path.endsWith('/deletion-check')) {
      return http.Response(
        jsonEncode(
          verificacion(
            sePuede: true,
            codigo: 'SRV-000002',
            nombre: 'Torre Norte',
            mensaje: 'El servicio «Torre Norte» no tiene historia: se puede eliminar.',
          ),
        ),
        200,
      );
    }

    if (p.metodo == 'DELETE') {
      return http.Response(
        jsonEncode({'id': servicioId, 'code': 'SRV-000002', 'name': 'Torre Norte'}),
        200,
      );
    }

    return null;
  }

  Future<void> borrarElServicio(WidgetTester tester) async {
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Era de prueba');
    await tester.pumpAndSettle();
    await tester.tap(confirmarEliminar());
    await tester.pumpAndSettle();
  }

  group('el servicio', () {
    testWidgets('«Eliminar» sale sólo para el Maestro', (tester) async {
      await montarServicio(tester);
      expect(find.text('Eliminar'), findsOneWidget);
    });

    testWidgets('quien no es Maestro NO lo ve', (tester) async {
      await montarServicio(tester, esMaestro: false);

      expect(find.text('Eliminar'), findsNothing);
      expect(find.text('Cambiar estatus'), findsOneWidget);
    });

    testWidgets('un Maestro sin el permiso de precios NO lo ve: el DELETE lo pide', (
      tester,
    ) async {
      await montarServicio(tester, puedeTocarPrecios: false);

      expect(find.text('Eliminar'), findsNothing);
    });

    testWidgets('el motivo es obligatorio', (tester) async {
      final m = await montarServicio(tester, responder: servicioSinHistoria);

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Eliminar el servicio'), findsOneWidget);
      expect(find.textContaining('SRV-000002 · Torre Norte'), findsWidgets);

      await tester.tap(confirmarEliminar());
      await tester.pumpAndSettle();

      expect(find.textContaining('Falta el motivo'), findsOneWidget);
      expect(borrados(m.pedidas), isEmpty);
    });

    testWidgets('sin historia borra y vuelve a la LISTA de servicios, que se recarga', (
      tester,
    ) async {
      final m = await montarServicio(tester, responder: servicioSinHistoria);

      await borrarElServicio(tester);

      final borrado = borrados(m.pedidas).single;
      expect(borrado.url.path, endsWith('/services/$servicioId'));
      expect(jsonDecode(borrado.cuerpo), {'reason': 'Era de prueba'});

      expect(m.router.state.uri.path, '/comercial/servicios');
      expect(m.servicios.single, 1);
      expect(m.fichas.single, 0);
    });

    testWidgets('si se vino de la ficha del cliente, vuelve a ESA ficha', (tester) async {
      final m = await montarServicio(
        tester,
        desdeElCliente: true,
        responder: servicioSinHistoria,
      );

      await borrarElServicio(tester);

      expect(m.router.state.uri.path, '/comercial/clientes/$clienteId');
      expect(m.fichas.single, 1);
      expect(m.servicios.single, 0);
    });

    testWidgets('con historia lo explica y ofrece terminarlo', (tester) async {
      final m = await montarServicio(
        tester,
        responder: (p) => p.url.path.endsWith('/deletion-check')
            ? http.Response(
                jsonEncode(
                  verificacion(
                    sePuede: false,
                    codigo: 'SRV-000002',
                    nombre: 'Torre Norte',
                    razones: ['1 contrato', '3 personas asignadas'],
                    mensaje:
                        'No se puede eliminar el servicio «Torre Norte»: tiene 1 contrato '
                        'y 3 personas asignadas. Termínalo en lugar de eliminarlo.',
                  ),
                ),
                200,
              )
            : null,
      );

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('No se puede eliminar el servicio'), findsOneWidget);
      expect(find.textContaining('Termínalo en lugar de eliminarlo'), findsOneWidget);
      expect(find.textContaining('· 3 personas asignadas'), findsOneWidget);

      await tester.tap(find.text('Terminar el servicio'));
      await tester.pumpAndSettle();

      // EL MISMO CUADRO DE «Terminar o programar su término».
      expect(find.text('Ya terminó'), findsOneWidget);
      expect(borrados(m.pedidas), isEmpty);
    });

    for (final ancho in [1440.0, 420.0]) {
      testWidgets('a ${ancho.toInt()} de ancho no se desborda, ni con el diálogo abierto', (
        tester,
      ) async {
        await montarServicio(tester, ancho: ancho, responder: servicioSinHistoria);

        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Eliminar'));
        await tester.tap(find.text('Eliminar'));
        await tester.pumpAndSettle();

        expect(find.text('Eliminar el servicio'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('la pestaña de líneas del expediente también ofrece «Eliminar» al Maestro', (
      tester,
    ) async {
      await montarServicio(tester);

      await tester.tap(find.text('Contrato y precios'));
      await tester.pumpAndSettle();

      expect(find.text('Guardia diurno'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.more_vert).last);
      await tester.pumpAndSettle();

      // EL DE LA CABECERA Y EL DEL MENÚ DE LA LÍNEA.
      expect(find.text('Eliminar'), findsNWidgets(2));
    });
  });

  // ===========================================================================
  // La línea comercial
  // ===========================================================================

  Future<({List<_Pedida> pedidas, List<int> cobros})> montarLinea(
    WidgetTester tester, {
    bool esMaestro = true,
    http.Response? Function(_Pedida pedida)? responder,
    List<Map<String, Object?>>? lineas,
  }) async {
    ventana(tester);

    final (api, pedidas) = await servidor(responder: responder, lineas: lineas);
    final cobros = <int>[0];

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SeccionComercial(
            repositorio: CondicionesRepositorioHttp(api),
            empresaId: empresa,
            servicioId: servicioId,
            puestos: PuestosRepositorioHttp(api),
            areas: AreasRepositorioHttp(api),
            puedeAdministrar: true,
            puedeTocarPrecios: true,
            puedeVerSueldos: false,
            hoy: () => hoy,
            guardia: GuardiaDeSalida(),
            esMaestro: esMaestro,
            alCambiarLoQueCobra: () => cobros[0]++,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    return (pedidas: pedidas, cobros: cobros);
  }

  Future<void> abrirMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
  }

  group('la línea comercial', () {
    testWidgets('«Eliminar» sale en el menú del Maestro, al final', (tester) async {
      await montarLinea(tester);
      await abrirMenu(tester);

      expect(find.text('Eliminar'), findsOneWidget);
      expect(find.text('Dar de baja'), findsOneWidget);
    });

    testWidgets('quien no es Maestro NO lo ve', (tester) async {
      await montarLinea(tester, esMaestro: false);
      await abrirMenu(tester);

      expect(find.text('Eliminar'), findsNothing);
      expect(find.text('Dar de baja'), findsOneWidget);
    });

    testWidgets('el motivo es obligatorio', (tester) async {
      final m = await montarLinea(
        tester,
        responder: (p) => p.url.path.endsWith('/deletion-check')
            ? http.Response(
                jsonEncode(
                  verificacion(
                    sePuede: true,
                    codigo: 'SRV-000002',
                    nombre: 'Guardia diurno',
                  ),
                ),
                200,
              )
            : null,
      );

      await abrirMenu(tester);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Eliminar la línea'), findsOneWidget);
      expect(find.textContaining('No se puede deshacer'), findsOneWidget);
      expect(find.textContaining('dala de baja en lugar de eliminarla'), findsOneWidget);

      await tester.tap(confirmarEliminar());
      await tester.pumpAndSettle();

      expect(find.textContaining('Falta el motivo'), findsOneWidget);
      // «de la línea» se queda como está: sólo «el» se contrae.
      expect(find.textContaining('lo único que quedará de la '), findsOneWidget);
      expect(borrados(m.pedidas), isEmpty);
    });

    testWidgets('sin historia la borra, se queda y la sección se vuelve a leer', (
      tester,
    ) async {
      var borrada = false;

      final m = await montarLinea(
        tester,
        responder: (p) {
          if (p.url.path.endsWith('/deletion-check')) {
            return http.Response(
              jsonEncode(
                verificacion(sePuede: true, codigo: 'SRV-000002', nombre: 'Guardia diurno'),
              ),
              200,
            );
          }

          if (p.metodo == 'DELETE') {
            borrada = true;

            return http.Response(
              jsonEncode({'id': lineaId, 'code': 'SRV-000002', 'name': 'Guardia diurno'}),
              200,
            );
          }

          // DESPUÉS DE BORRARLA, EL SERVIDOR YA NO LA DEVUELVE.
          if (borrada && p.url.path.endsWith('/commercial-lines')) {
            return http.Response(jsonEncode(const []), 200);
          }

          return null;
        },
      );

      final lecturasAntes = m.pedidas
          .where((p) => p.metodo == 'GET' && p.url.path.endsWith('/commercial-lines'))
          .length;

      await abrirMenu(tester);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Se capturó mal');
      await tester.pumpAndSettle();
      await tester.tap(confirmarEliminar());
      await tester.pumpAndSettle();

      final borrado = borrados(m.pedidas).single;
      expect(
        borrado.url.path,
        endsWith('/services/$servicioId/commercial-lines/$lineaId'),
      );
      expect(jsonDecode(borrado.cuerpo), {'reason': 'Se capturó mal'});

      final lecturasDespues = m.pedidas
          .where((p) => p.metodo == 'GET' && p.url.path.endsWith('/commercial-lines'))
          .length;
      expect(lecturasDespues, lecturasAntes + 1);
      expect(m.cobros.single, 1);
      expect(find.text('Guardia diurno'), findsNothing);
      expect(find.text('Se eliminó la línea «Guardia diurno».'), findsOneWidget);
    });

    testWidgets('con historia lo explica y ofrece darla de baja', (tester) async {
      final m = await montarLinea(
        tester,
        responder: (p) => p.url.path.endsWith('/deletion-check')
            ? http.Response(
                jsonEncode(
                  verificacion(
                    sePuede: false,
                    codigo: 'SRV-000002',
                    nombre: 'Guardia diurno',
                    razones: ['1 condición que ya cobró'],
                    mensaje:
                        'No se puede eliminar la línea «Guardia diurno»: tiene 1 condición '
                        'que ya cobró. Retírala en lugar de eliminarla.',
                  ),
                ),
                200,
              )
            : null,
      );

      await abrirMenu(tester);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('No se puede eliminar la línea'), findsOneWidget);
      expect(find.textContaining('Retírala en lugar de eliminarla'), findsOneWidget);
      expect(find.textContaining('· 1 condición que ya cobró'), findsOneWidget);

      await tester.tap(find.text('Dar de baja la línea'));
      await tester.pumpAndSettle();

      expect(find.text('Dar de baja «Guardia diurno»'), findsOneWidget);
      expect(borrados(m.pedidas), isEmpty);
    });

    testWidgets('una línea ya retirada con historia sólo se explica', (tester) async {
      await montarLinea(
        tester,
        lineas: [
          {...laLinea, 'status': 'retired'},
        ],
        responder: (p) => p.url.path.endsWith('/deletion-check')
            ? http.Response(
                jsonEncode(
                  verificacion(
                    sePuede: false,
                    codigo: 'SRV-000002',
                    nombre: 'Guardia diurno',
                    razones: ['1 contrato'],
                    mensaje:
                        'No se puede eliminar la línea «Guardia diurno»: tiene 1 contrato. '
                        'Retírala en lugar de eliminarla.',
                  ),
                ),
                200,
              )
            : null,
      );

      // LAS RETIRADAS VIVEN PLEGADAS: hay que abrirlas.
      await tester.tap(find.textContaining('Retiradas'));
      await tester.pumpAndSettle();

      await abrirMenu(tester);
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('No se puede eliminar la línea'), findsOneWidget);
      expect(find.text('Dar de baja la línea'), findsNothing);
      expect(find.text('Entendido'), findsOneWidget);
    });
  });
}

// EL ASISTENTE DEL CONTRATO NUEVO, DE PUNTA A PUNTA — C7-1
//
// Las reglas —qué falta, qué plaza, qué viaja— las prueba `captura_del_contrato_test` sin
// pintar nada. Aquí se mide **la costura**, que es lo que aquélla no puede ver:
//
//  1. que los cuatro pasos acaban en **una sola petición** con lo capturado dentro;
//  2. que un paso incompleto **no deja pasar** y dice qué falta;
//  3. que un rechazo **no cierra nada, dice el paso y lleva a él** con lo escrito intacto;
//  4. que un turno día por día **abre su horario solo**, sin buscar «Más…».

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
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/cobro_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/condiciones_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/servicios_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/modelos/condicion_comercial.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/renglones_de_renovacion.dart';
import 'package:riseg_one/features/comercial/web/presentation/asistente_de_contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/dialogo_de_servicio_nuevo.dart';
import 'package:riseg_one/features/comercial/web/presentation/lineas_del_asistente.dart';
import 'package:riseg_one/features/comercial/web/presentation/panel_de_contrato.dart';
import 'package:riseg_one/features/organizacion/web/datos/areas_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/puestos_repositorio_http.dart';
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

void main() {
  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  final t0 = DateTime.utc(2026, 12, 14, 12);

  const empresa = '0193f0a0-0000-7000-8000-000000000001';
  const cliente = '0193f0a0-0000-7000-8000-0000000000c1';
  const servicioUno = '0193f0aa-0000-7000-8000-000000000001';
  const servicioDos = '0193f0aa-0000-7000-8000-000000000002';
  const puestoGuardia = '0193f0ab-0000-7000-8000-000000000001';
  const turnoDoce = '0193f0ac-0000-7000-8000-000000000001';
  const turnoLibre = '0193f0ac-0000-7000-8000-000000000002';

  const linea = ClavesDeLinea(0, 0);

  late List<Map<String, dynamic>> enviadas;
  ContratoGuardado? devuelto;

  Map<String, dynamic> unContrato() => {
    'id': '0193f0a0-0000-7000-8000-0000000000f1',
    'clientId': cliente,
    'code': 'CTR-000015',
    'title': 'Vigilancia 2027',
    'status': 'active',
    'temporalCondition': 'in_force',
    'updatedAt': '2026-12-14T18:00:00Z',
  };

  http.Response aceptado() => http.Response(
    jsonEncode({'contract': unContrato(), 'services': const []}),
    201,
  );

  Map<String, dynamic> unPuesto(String id, String nombre, String tipo, String estado) => {
    'id': id,
    'areaId': '0193f0ad-0000-7000-8000-000000000001',
    'code': 'P-$nombre',
    'name': nombre,
    'kind': tipo,
    'status': estado,
  };

  Map<String, dynamic> unTurno(
    String id,
    String nombre, {
    required String captura,
    int? minutos,
    bool dosPlazas = false,
  }) => {
    'id': id,
    'code': nombre,
    'name': nombre,
    'requiresPeriod': dosPlazas,
    'scheduleStyle': captura,
    'shiftMinutes': minutos,
    'status': 'activa',
  };

  /// Monta el asistente por su puerta de verdad y lo abre.
  Future<void> abrir(
    WidgetTester tester, {
    http.Response Function()? alGuardar,
    List<String> lineasDelServicio = const [],
    List<Map<String, dynamic>> contratosDelCliente = const [],
    Map<String, List<String>> serviciosPorContrato = const {},
    Map<String, dynamic>? renuevaA,
    Set<String> cubriaElAnterior = const {},
    Map<String, List<Map<String, dynamic>>> condicionesPorLinea = const {},
    List<Map<String, dynamic>> cobroQueYaTiene = const [],
    bool puedeCapturarCobro = true,
  }) async {
    enviadas = [];
    devuelto = null;

    tester.view.physicalSize = const Size(1500, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        final ruta = p.url.path;

        if (ruta.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'accessToken': 'at_1',
              'accessExpiresAt': t0.add(const Duration(minutes: 30)).toIso8601String(),
              'refreshToken': 'rt_1',
              'refreshExpiresAt': t0.add(const Duration(days: 7)).toIso8601String(),
              'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Torres',
              'email': 'ana@seventra.mx',
            }),
            200,
          );
        }

        // F1 · CÓMO SE COBRA: lo que lee el cuadro, y lo del servicio del que se copia.
        if (ruta.endsWith('/billing-configuration')) {
          return enJson(configuracionEnJson(cobroQueYaTiene));
        }
        if (respuestaDeCobro(p.url) case final cobro?) return cobro;

        if (ruta.endsWith('/shift-modalities')) {
          return http.Response(
            jsonEncode([
              unTurno(
                turnoDoce,
                '12x12',
                captura: 'hora_de_cambio',
                minutos: 720,
                dosPlazas: true,
              ),
              unTurno(turnoLibre, 'Personalizado', captura: 'semanal_vacia'),
            ]),
            200,
          );
        }

        if (ruta.endsWith('/positions')) {
          return http.Response(
            jsonEncode([
              unPuesto(puestoGuardia, 'Guardia', 'operativo', 'activa'),
              unPuesto('p2', 'Contador', 'administrativo', 'activa'),
              unPuesto('p3', 'Velador', 'operativo', 'inactiva'),
            ]),
            200,
          );
        }

        if (ruta.endsWith('/contracts/with-services')) {
          enviadas.add(jsonDecode(p.body) as Map<String, dynamic>);

          return (alGuardar ?? aceptado)();
        }

        // C7-2 · LA RENOVACIÓN COMPLETA: se guarda la ruta para ver a quién renueva.
        if (ruta.endsWith('/renewal-with-services')) {
          enviadas.add({...jsonDecode(p.body) as Map<String, dynamic>, '_ruta': ruta});

          return (alGuardar ?? aceptado)();
        }

        // EL HISTORIAL DE CONDICIONES DE UNA LÍNEA: lo que cobraba, para renovar.
        if (RegExp(r'/commercial-lines/([^/]+)/terms$').firstMatch(ruta) case final m?) {
          return http.Response(
            jsonEncode(condicionesPorLinea[Uri.decodeComponent(m.group(1)!)] ?? const []),
            200,
          );
        }

        // QUIÉN CUBRE CADA SERVICIO: los contratos del cliente y lo que cubre cada uno.
        if (ruta.endsWith('/contracts')) {
          expect(p.url.queryParameters['clientId'], cliente);

          return http.Response(jsonEncode(contratosDelCliente), 200);
        }

        if (RegExp(r'/contracts/([^/]+)/services$').firstMatch(ruta) case final m?) {
          final contrato = m.group(1)!;

          return http.Response(
            jsonEncode([
              for (final s in serviciosPorContrato[contrato] ?? const <String>[])
                {
                  'id': 'v-$contrato-$s',
                  'contractId': contrato,
                  'serviceId': s,
                  'status': 'vigente',
                  'isCurrent': true,
                  'linkedAt': '2026-01-01T00:00:00Z',
                },
            ]),
            200,
          );
        }

        if (ruta.endsWith('/service-types')) {
          return http.Response(
            jsonEncode([
              {'id': 'tipo-1', 'code': 'VF', 'name': 'Vigilancia fija', 'status': 'activa'},
            ]),
            200,
          );
        }

        // LO QUE QUEDA SON LAS LÍNEAS QUE EL SERVICIO YA TIENE.
        return http.Response(
          jsonEncode([
            for (final nombre in lineasDelServicio)
              {
                'id': 'l-$nombre',
                'serviceId': servicioUno,
                'name': nombre,
                'kind': 'concepto',
                'status': 'active',
                'updatedAt': '2026-12-01T00:00:00Z',
              },
          ]),
          200,
        );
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

    final api = ApiClientAutenticado(cliente: desnudo, gestor: gestor);

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => devuelto = await abrirAsistenteDeContrato(
                context,
                repositorio: ContratosRepositorioHttp(api),
                condiciones: CondicionesRepositorioHttp(api),
                puestos: PuestosRepositorioHttp(api),
                areas: AreasRepositorioHttp(api),
                servicios: ServiciosRepositorioHttp(api),
                clientes: ClientesRepositorioHttp(api),
                cobro: CobroRepositorioHttp(api),
                puedeCapturarCobro: puedeCapturarCobro,
                empresaId: empresa,
                clienteId: cliente,
                guardia: GuardiaDeSalida(),
                hoy: DiaDeNegocio.de(t0),
                serviciosDelCliente: const [
                  (id: servicioUno, codigo: 'SRV-000014', nombre: 'Deportivo'),
                  (id: servicioDos, codigo: 'SRV-000021', nombre: 'Alberca'),
                ],
                renuevaA: renuevaA == null ? null : Contrato.deJson(renuevaA),
                cubriaElAnterior: cubriaElAnterior,
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> pulsar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto));
    await tester.tap(find.text(texto));
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, Key campo, String texto) async {
    await tester.enterText(
      find.descendant(of: find.byKey(campo), matching: find.byType(TextField)),
      texto,
    );
    await tester.pumpAndSettle();
  }

  // LOS SELECTORES DE FECHA, HORA Y LISTA se contestan por su retorno: el calendario y el
  // reloj son de Flutter, y lo que aquí se mide es qué hace el asistente con la respuesta.
  Future<void> poner(
    WidgetTester tester,
    void Function(WidgetTester tester) respuesta,
  ) async {
    respuesta(tester);
    await tester.pumpAndSettle();
  }

  Future<void> fecha(WidgetTester tester, String etiqueta, DateTime valor) => poner(
    tester,
    (t) => t
        .widgetList<RisegDateField>(find.byType(RisegDateField))
        .firstWhere((c) => c.label == etiqueta)
        .onChanged(valor),
  );

  Future<void> elegir<T>(WidgetTester tester, Key campo, T valor) =>
      poner(tester, (t) => t.widget<RisegSelect<T>>(find.byKey(campo)).onChanged!(valor));

  bool encendido(WidgetTester tester, String etiqueta) =>
      tester
          .widgetList<RisegButton>(find.byType(RisegButton))
          .firstWhere((b) => b.label == etiqueta)
          .onPressed !=
      null;

  /// Pasos 1 y 2, con sus fechas y el primer servicio.
  Future<void> hastaElPaso3(WidgetTester tester, {bool conFechas = true}) async {
    await tester.enterText(find.byType(TextField).first, 'Vigilancia 2027');
    await tester.pumpAndSettle();

    if (conFechas) {
      await fecha(tester, 'Fecha de firma', DateTime(2026, 12, 15));
      await fecha(tester, 'Primer día de vigencia', DateTime(2027, 1, 1));
    }

    await pulsar(tester, 'Siguiente: sus servicios');
    await pulsar(tester, 'SRV-000014 · Deportivo');
    await pulsar(tester, 'Siguiente: líneas, precio y cobro');
  }

  /// Una línea de personal completa, entrando a las 21:00.
  Future<void> unaLinea(WidgetTester tester, {String cantidad = '4'}) async {
    await pulsar(tester, 'Añadir una línea a este servicio');
    await escribir(tester, linea.nombre, 'Guardia de acceso');
    await elegir<String>(tester, linea.puesto, puestoGuardia);
    await elegir<String>(tester, linea.turno, turnoDoce);
    await poner(
      tester,
      (t) => t
          .widget<RisegTimeField>(find.byKey(linea.entrada))
          .onChanged(const TimeOfDay(hour: 21, minute: 0)),
    );
    await escribir(tester, linea.cantidad, cantidad);
    await escribir(tester, linea.precio, '15000');
  }

  testWidgets('🔑 los cuatro pasos acaban en UNA petición con todo dentro', (tester) async {
    await abrir(tester);
    await hastaElPaso3(tester);
    await unaLinea(tester);

    // LA PLAZA SE LEE MIENTRAS SE CAPTURA: 21:00 en un 12 × 12 es la de noche.
    expect(find.textContaining('Es la plaza de noche'), findsOneWidget);
    expect(find.textContaining('60,000.00'), findsOneWidget);

    await pulsar(tester, 'Siguiente: resumen');

    expect(find.textContaining('SRV-000014 · Deportivo'), findsOneWidget);
    expect(find.textContaining('60,000.00'), findsOneWidget);

    await pulsar(tester, 'Guardar y activar');

    expect(enviadas, hasLength(1));
    expect(enviadas.single['activate'], isTrue);
    expect((enviadas.single['contract'] as Map)['startsOn'], '2027-01-01');

    final servicio = (enviadas.single['services'] as List).single as Map;
    expect(servicio['serviceId'], servicioUno);

    final term = ((servicio['lines'] as List).single as Map)['firstTerm'] as Map;
    expect(term['positionId'], puestoGuardia);
    expect(term['shiftModalityId'], turnoDoce);
    expect(term['shiftPeriod'], 'nocturno');
    expect(term['shiftChangeMinute'], 9 * 60);
    expect(term['headcount'], 4);
    expect(term['unitPriceMinor'], 1500000);

    // SE CERRÓ DEVOLVIENDO EL CONTRATO, y nada quedó sin cubrir.
    expect(find.byType(AsistenteDeContrato), findsNothing);
    expect(devuelto?.contrato.codigo, 'CTR-000015');
    expect(devuelto?.sinCubrir, isEmpty);
  });

  testWidgets('⚠️ «Guardar como borrador» no activa, y dice que no rige ni cobra', (
    tester,
  ) async {
    await abrir(tester);
    await hastaElPaso3(tester);
    await unaLinea(tester);
    await pulsar(tester, 'Siguiente: resumen');

    // Decisión del dueño del 14-dic-2026: las líneas de un borrador esperan a que se active.
    expect(
      find.textContaining('no rige ni cobra hasta que alguien lo active'),
      findsOneWidget,
    );

    await pulsar(tester, 'Guardar como borrador');

    expect(enviadas.single['activate'], isFalse);
  });

  testWidgets('🚫 un rechazo no cierra nada y lleva al paso, con lo escrito intacto', (
    tester,
  ) async {
    await abrir(
      tester,
      alGuardar: () => http.Response(
        jsonEncode({
          'code': 'precio_invalido',
          'message': 'Esa línea se cobra con un total mensual.',
          'step': 'linea',
          'piece': 'Guardia de acceso',
        }),
        422,
      ),
    );
    await hastaElPaso3(tester);
    await unaLinea(tester);
    await pulsar(tester, 'Siguiente: resumen');
    await pulsar(tester, 'Guardar y activar');

    expect(find.text('No se guardó nada'), findsOneWidget);
    expect(find.textContaining('paso 3 · «Líneas, precio y cobro»'), findsOneWidget);
    expect(find.textContaining('en «Guardia de acceso»'), findsOneWidget);
    expect(find.text('Esa línea se cobra con un total mensual.'), findsOneWidget);
    expect(find.textContaining('servidor'), findsNothing);

    await pulsar(tester, 'Ir al paso 3 y corregirlo');

    expect(find.text('Guardia de acceso'), findsOneWidget);
    expect(find.textContaining('Paso 3 de 4'), findsOneWidget);
  });

  testWidgets('⚠️ un rechazo SIN paso se dice a secas, sin inventar a cuál volver', (
    tester,
  ) async {
    await abrir(
      tester,
      alGuardar: () => http.Response(
        jsonEncode({'code': 'subscription_restricted', 'message': 'Sólo lectura.'}),
        402,
      ),
    );
    await hastaElPaso3(tester);
    await pulsar(tester, 'Siguiente: resumen');
    await pulsar(tester, 'Guardar como borrador');

    expect(find.text('Sólo lectura.'), findsOneWidget);
    expect(find.textContaining('Hay que corregir'), findsNothing);
    expect(find.textContaining('y corregirlo'), findsNothing);
  });

  testWidgets('🔑 un turno día por día abre su horario SOLO y sin él no se avanza', (
    tester,
  ) async {
    await abrir(tester);
    await hastaElPaso3(tester);
    await unaLinea(tester);

    expect(find.textContaining('El horario de'), findsNothing);
    expect(encendido(tester, 'Siguiente: resumen'), isTrue);

    await elegir<String>(tester, linea.turno, turnoLibre);

    // SIN TOCAR «MÁS…», que sigue cerrado.
    expect(find.text('El horario de «Guardia de acceso»'), findsOneWidget);
    expect(find.text('Descripción (opcional)'), findsNothing);
    expect(find.textContaining('marca al menos un día'), findsOneWidget);
    expect(encendido(tester, 'Siguiente: resumen'), isFalse);

    // UN DÍA MARCADO Y EN BLANCO TAMPOCO BASTA.
    await tester.tap(find.text('Lunes'));
    await tester.pumpAndSettle();
    expect(encendido(tester, 'Siguiente: resumen'), isFalse);

    for (final (etiqueta, hora) in [('De', 8), ('A', 0)]) {
      await poner(
        tester,
        (t) => t
            .widgetList<RisegTimeField>(find.byType(RisegTimeField))
            .firstWhere((c) => c.label == etiqueta)
            .onChanged(TimeOfDay(hour: hora, minute: 0)),
      );
    }

    expect(encendido(tester, 'Siguiente: resumen'), isTrue);

    await pulsar(tester, 'Siguiente: resumen');
    await pulsar(tester, 'Guardar como borrador');

    // 00:00 COMO SALIDA ES LA MEDIANOCHE DEL FINAL DEL DÍA.
    final cuerpo = jsonEncode(enviadas.single);
    expect(cuerpo, contains('480'));
    expect(cuerpo, contains('1440'));
  });

  testWidgets('🚫 con una línea y sin primer día, el paso 3 no deja pasar y lo dice', (
    tester,
  ) async {
    await abrir(tester);
    await hastaElPaso3(tester, conFechas: false);
    await unaLinea(tester);

    expect(find.textContaining('Falta el primer día de vigencia'), findsOneWidget);
    expect(encendido(tester, 'Siguiente: resumen'), isFalse);
  });

  testWidgets('sólo se ofrecen puestos operativos y activos', (tester) async {
    await abrir(tester);
    await hastaElPaso3(tester);
    await pulsar(tester, 'Añadir una línea a este servicio');

    final puesto = tester.widget<RisegSelect<String>>(find.byKey(linea.puesto));
    expect(puesto.items.map((i) => i.label), ['Guardia']);
  });

  testWidgets('un concepto no pide ni puesto ni turno', (tester) async {
    await abrir(tester);
    await hastaElPaso3(tester);
    await pulsar(tester, 'Añadir una línea a este servicio');

    await elegir<TipoDeLinea>(tester, linea.tipo, TipoDeLinea.concepto);

    expect(find.byKey(linea.puesto), findsNothing);
    expect(find.byKey(linea.turno), findsNothing);
    expect(find.text('No aplica'), findsNWidgets(2));
  });

  testWidgets('⚠️ avisa qué líneas ya tiene el servicio, porque lo nuevo se suma', (
    tester,
  ) async {
    await abrir(tester, lineasDelServicio: ['Rondín']);
    await hastaElPaso3(tester);

    expect(find.textContaining('Ya tiene: Rondín'), findsOneWidget);
  });

  testWidgets('50 o más en una línea se pregunta antes de seguir', (tester) async {
    await abrir(tester);
    await hastaElPaso3(tester);
    await unaLinea(tester, cantidad: '50');
    await pulsar(tester, 'Siguiente: resumen');

    expect(find.text('¿50 en una sola línea?'), findsOneWidget);

    await pulsar(tester, 'Volver a revisar');
    expect(find.textContaining('Paso 3 de 4'), findsOneWidget);

    await pulsar(tester, 'Siguiente: resumen');
    await pulsar(tester, 'Sí, es correcto');
    expect(find.textContaining('Paso 4 de 4'), findsOneWidget);
  });

  testWidgets('desmarcar un servicio y volver a marcarlo conserva sus líneas', (
    tester,
  ) async {
    await abrir(tester);
    await hastaElPaso3(tester);
    await unaLinea(tester);

    await pulsar(tester, 'Atrás');
    await pulsar(tester, 'SRV-000014 · Deportivo');
    expect(find.textContaining('ningún servicio elegido'), findsOneWidget);

    await pulsar(tester, 'SRV-000014 · Deportivo');
    await pulsar(tester, 'Siguiente: líneas, precio y cobro');

    expect(find.text('Guardia de acceso'), findsOneWidget);
    expect(encendido(tester, 'Siguiente: resumen'), isTrue);
  });

  testWidgets('quitar la primera línea deja los textos de la segunda en su sitio', (
    tester,
  ) async {
    await abrir(tester);
    await hastaElPaso3(tester);
    await unaLinea(tester);
    await pulsar(tester, 'Añadir una línea a este servicio');
    await escribir(tester, const ClavesDeLinea(0, 1).nombre, 'Rondín');

    await tester.tap(find.byKey(linea.quitar));
    await tester.pumpAndSettle();

    expect(find.text('Guardia de acceso'), findsNothing);
    expect(find.text('Rondín'), findsOneWidget);
  });

  testWidgets('sin servicios se puede guardar, y el resumen lo avisa', (tester) async {
    await abrir(tester);
    await tester.enterText(find.byType(TextField).first, 'Papel sin cobertura');
    await tester.pumpAndSettle();
    await pulsar(tester, 'Siguiente: sus servicios');
    await pulsar(tester, 'Siguiente: líneas, precio y cobro');
    await pulsar(tester, 'Siguiente: resumen');

    expect(find.textContaining('no cubre ningún servicio'), findsOneWidget);

    // SIN FIRMA NI INICIO, ACTIVAR ESTÁ APAGADO Y SE DICE POR QUÉ.
    expect(encendido(tester, 'Guardar y activar'), isFalse);
    expect(find.textContaining('hace falta la fecha de firma'), findsOneWidget);

    await pulsar(tester, 'Guardar como borrador');
    expect(enviadas.single['services'], isEmpty);
  });

  testWidgets('«Cancelar» pregunta sólo si hay algo que perder', (tester) async {
    await abrir(tester);
    await pulsar(tester, 'Cancelar');
    expect(find.byType(AsistenteDeContrato), findsNothing);

    await pulsar(tester, 'abrir');
    await tester.enterText(find.byType(TextField).first, 'Algo');
    await tester.pumpAndSettle();
    await pulsar(tester, 'Cancelar');
    expect(find.text('¿Salir sin guardar?'), findsOneWidget);

    await pulsar(tester, 'Seguir capturando');
    expect(find.text('Algo'), findsOneWidget);
  });

  // ===========================================================================
  // PASO 2 · quién cubre cada servicio, los que se enciman y el servicio nuevo
  // ===========================================================================

  const otroContrato = '0193f0a0-0000-7000-8000-0000000000f3';

  Map<String, dynamic> contratoQueCubre({String? fin}) => {
    'id': otroContrato,
    'clientId': cliente,
    'code': 'CTR-000003',
    'title': 'Vigilancia 2026',
    'status': 'active',
    'temporalCondition': 'in_force',
    'signedOn': '2025-12-15',
    'startsOn': '2026-01-01',
    'endsOn': fin,
    'effectiveEndDate': fin,
    'updatedAt': '2026-01-01T00:00:00Z',
  };

  /// El paso 1 con título y fechas, y entra al 2.
  Future<void> hastaElPaso2(WidgetTester tester, {DateTime? inicio}) async {
    await tester.enterText(find.byType(TextField).first, 'Vigilancia 2027');
    await tester.pumpAndSettle();
    await fecha(tester, 'Fecha de firma', DateTime(2026, 12, 15));
    await fecha(tester, 'Primer día de vigencia', inicio ?? DateTime(2027, 1, 1));
    await pulsar(tester, 'Siguiente: sus servicios');
  }

  testWidgets('🔑 cada servicio dice quién lo cubre hoy, y el consecutivo se puede marcar', (
    tester,
  ) async {
    await abrir(
      tester,
      contratosDelCliente: [contratoQueCubre(fin: '2026-12-31')],
      serviciosPorContrato: {otroContrato: [servicioUno]},
    );
    await hastaElPaso2(tester);

    expect(find.text('Hoy lo cubre CTR-000003, hasta el 31/dic/2026.'), findsOneWidget);
    expect(find.text('Hoy no lo cubre ningún contrato.'), findsOneWidget);

    // EMPIEZA AL DÍA SIGUIENTE: consecutivos sí.
    await pulsar(tester, 'SRV-000014 · Deportivo');
    expect(find.textContaining('1 servicio elegido'), findsOneWidget);
    expect(encendido(tester, 'Siguiente: líneas, precio y cobro'), isTrue);
  });

  testWidgets('🚫 el servicio que ya está en un contrato que se encima NO se ofrece', (
    tester,
  ) async {
    await abrir(
      tester,
      contratosDelCliente: [contratoQueCubre()],
      serviciosPorContrato: {otroContrato: [servicioUno]},
    );
    await hastaElPaso2(tester);

    expect(
      find.text(
        'No se puede con estas fechas: CTR-000003 lo cubre desde el 1/ene/2026, sin '
        'término, y se encimarían.',
      ),
      findsOneWidget,
    );

    await pulsar(tester, 'SRV-000014 · Deportivo');
    expect(find.textContaining('ningún servicio elegido'), findsOneWidget);

    // EL OTRO SÍ.
    await pulsar(tester, 'SRV-000021 · Alberca');
    expect(find.textContaining('1 servicio elegido'), findsOneWidget);
  });

  testWidgets('🚫 si se vuelve y se mueven las fechas encima, el paso 2 no deja seguir', (
    tester,
  ) async {
    await abrir(
      tester,
      contratosDelCliente: [contratoQueCubre(fin: '2026-12-31')],
      serviciosPorContrato: {otroContrato: [servicioUno]},
    );
    await hastaElPaso2(tester);
    await pulsar(tester, 'SRV-000014 · Deportivo');

    await pulsar(tester, 'Atrás');
    await fecha(tester, 'Primer día de vigencia', DateTime(2026, 12, 1));
    await pulsar(tester, 'Siguiente: sus servicios');

    expect(encendido(tester, 'Siguiente: líneas, precio y cobro'), isFalse);
    expect(
      find.textContaining(
        '«SRV-000014 · Deportivo» ya está en CTR-000003 del 1/ene/2026 al 31/dic/2026',
      ),
      findsOneWidget,
    );

    // MARCADO SÍ SE PUEDE QUITAR, y entonces se sigue.
    await pulsar(tester, 'SRV-000014 · Deportivo');
    expect(encendido(tester, 'Siguiente: líneas, precio y cobro'), isTrue);
  });

  /// Agrega «Alberca techada» desde el paso 2, con su domicilio.
  Future<void> agregarLaAlberca(WidgetTester tester) async {
    await pulsar(tester, 'Agregar un servicio nuevo');
    await escribir(tester, clavesDeServicioNuevo.nombre, 'Alberca techada');

    for (final (etiqueta, valor) in [
      ('Calle', 'Av. de los Deportes'),
      ('Número exterior', '418'),
      ('Colonia', 'Ciudad Satélite'),
      ('Municipio', 'Naucalpan'),
      ('Ciudad', 'Naucalpan'),
      ('Estado', 'Estado de México'),
      ('Código postal', '53100'),
    ]) {
      await tester.enterText(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is RisegTextField && w.label == etiqueta),
          matching: find.byType(TextField),
        ),
        valor,
      );
    }
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(clavesDeServicioNuevo.agregar));
    await tester.pumpAndSettle();
  }

  testWidgets('sin nombre ni domicilio el servicio nuevo no se agrega, y lo dice', (
    tester,
  ) async {
    await abrir(tester);
    await hastaElPaso2(tester);
    await pulsar(tester, 'Agregar un servicio nuevo');

    await tester.tap(find.byKey(clavesDeServicioNuevo.agregar));
    await tester.pumpAndSettle();
    expect(find.text('Falta el nombre del servicio.'), findsOneWidget);
  });

  testWidgets('🔑 un servicio nuevo se captura aquí y viaja en la misma petición', (
    tester,
  ) async {
    await abrir(tester);
    await hastaElPaso2(tester);
    await agregarLaAlberca(tester);

    expect(
      find.text('Alberca techada · se da de alta junto con el contrato'),
      findsOneWidget,
    );
    expect(find.textContaining('1 servicio elegido'), findsOneWidget);

    await pulsar(tester, 'Siguiente: líneas, precio y cobro');

    // 🚫 F1 · SIN DECIR CÓMO SE COBRA NO SE SALE DE AQUÍ.
    expect(encendido(tester, 'Siguiente: resumen'), isFalse);
    expect(find.textContaining('Falta el cobro de 1 servicio'), findsOneWidget);

    await pulsar(tester, 'Configurar');
    await capturarElCobro(tester);

    await pulsar(tester, 'Siguiente: resumen');
    expect(find.textContaining('«Alberca techada» se cobra así:'), findsOneWidget);

    expect(
      find.textContaining('Da de alta un servicio nuevo, con su domicilio: Alberca techada.'),
      findsOneWidget,
    );

    await pulsar(tester, 'Guardar como borrador');

    final servicio = (enviadas.single['services'] as List).single as Map;
    expect(servicio.containsKey('serviceId'), isFalse);

    final nuevo = servicio['new'] as Map;
    expect(nuevo['name'], 'Alberca techada');
    // UN SOLO TIPO ACTIVO: queda elegido sin preguntar.
    expect(nuevo['serviceTypeId'], 'tipo-1');
    // NACE EL PRIMER DÍA DEL CONTRATO.
    expect(nuevo['startedOn'], '2027-01-01');
    expect((nuevo['address'] as Map)['postalCode'], '53100');
    // Y SE COBRA DESDE ESE MISMO DÍA.
    final cobro = nuevo['billing'] as Map;
    expect(cobro['documentType'], 'recibo_de_pago');
    expect(cobro['startsOn'], '2027-01-01');
  });

  testWidgets('🔑 «Igual que…» copia el cobro del otro servicio, desde su propio inicio', (
    tester,
  ) async {
    await abrir(tester, cobroQueYaTiene: [vigenciaEnJson()]);
    await hastaElPaso2(tester);
    await pulsar(tester, 'SRV-000014 · Deportivo');
    await agregarLaAlberca(tester);
    await pulsar(tester, 'Siguiente: líneas, precio y cobro');

    await pulsar(tester, 'Igual que SRV-000014 · Deportivo');
    expect(find.textContaining('Cómo se cobra: '), findsOneWidget);

    await pulsar(tester, 'Siguiente: resumen');
    await pulsar(tester, 'Guardar como borrador');

    final nuevo = [
      for (final s in (enviadas.single['services'] as List).cast<Map<String, dynamic>>())
        if (s['new'] case final Map<String, dynamic> n) n,
    ].single;
    final cobro = nuevo['billing'] as Map;

    // LO SUYO EMPIEZA CON ÉL y no el 1/ene/2026 del que se copió.
    expect(cobro['startsOn'], '2027-01-01');
    expect(cobro['periodStartDay'], 1);
    expect(cobro['stages'] as List, hasLength(2));
  });

  testWidgets('sin permiso para el cobro no se ofrece agregar un servicio nuevo', (
    tester,
  ) async {
    await abrir(tester, puedeCapturarCobro: false);
    await hastaElPaso2(tester);

    expect(encendido(tester, 'Agregar un servicio nuevo'), isFalse);
  });

  testWidgets('cancelar el servicio nuevo con algo escrito pregunta, y no agrega nada', (
    tester,
  ) async {
    await abrir(tester);
    await hastaElPaso2(tester);
    await pulsar(tester, 'Agregar un servicio nuevo');
    await escribir(tester, clavesDeServicioNuevo.nombre, 'Caseta');
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('Cancelar')),
    );
    await tester.pumpAndSettle();

    // LO ESCRITO SE PREGUNTA ANTES DE TIRARLO.
    expect(find.text('¿Descartar el servicio nuevo?'), findsOneWidget);
    await pulsar(tester, 'Descartar');

    expect(find.textContaining('se da de alta junto con el contrato'), findsNothing);
    expect(find.textContaining('ningún servicio elegido'), findsOneWidget);
  });

  testWidgets('en una ventana angosta el paso 3 no se desborda', (tester) async {
    await abrir(tester);
    tester.view.physicalSize = const Size(700, 900);
    await tester.pumpAndSettle();
    await hastaElPaso3(tester);
    await unaLinea(tester);

    expect(tester.takeException(), isNull);
    expect(encendido(tester, 'Siguiente: resumen'), isTrue);
  });

  // ===========================================================================
  // C7-2 · RENOVAR CON EL MISMO ASISTENTE (pantallas aprobadas el 14-dic-2026)
  // ===========================================================================

  const anterior = '0193f0a0-0000-7000-8000-0000000000f6';

  Map<String, dynamic> elAnterior() => {
    'id': anterior,
    'clientId': cliente,
    'code': 'CTR-000006',
    'title': 'Vigilancia 2026',
    'status': 'active',
    'temporalCondition': 'in_force',
    'signedOn': '2025-12-15',
    'startsOn': '2026-01-01',
    'endsOn': '2026-12-31',
    'effectiveEndDate': '2026-12-31',
    'noticeDays': 30,
    'updatedAt': '2026-01-01T00:00:00Z',
  };

  /// Lo que cobraba una línea: por persona, × 3, más IVA.
  Map<String, dynamic> cobraba(String lineaId, {int unitario = 1500000, String? fin}) => {
    'id': 'c-$lineaId',
    'commercialLineId': lineaId,
    'temporality': 'current',
    'startsOn': '2026-01-01',
    'endsOn': fin,
    'kind': 'concepto',
    'headcount': 3,
    'pricingMode': 'por_persona',
    'unitPriceMinor': unitario,
    'monthlyTotalMinor': null,
    'monthlyAmountMinor': unitario * 3,
    'currency': 'MXN',
    'taxTreatment': 'mas_iva',
    'version': 4,
    'schedules': const [],
    'updatedAt': '2026-01-10T18:00:00Z',
  };

  const deDia = 'l-Guardia de día';
  const rondin = 'l-Rondín';

  Future<void> abrirLaRenovacion(
    WidgetTester tester, {
    Map<String, List<Map<String, dynamic>>>? condiciones,
  }) => abrir(
    tester,
    renuevaA: elAnterior(),
    cubriaElAnterior: {servicioUno},
    lineasDelServicio: const ['Guardia de día', 'Rondín'],
    contratosDelCliente: [elAnterior()],
    serviciosPorContrato: {anterior: [servicioUno]},
    condicionesPorLinea:
        condiciones ??
        {
          deDia: [cobraba(deDia)],
          rondin: [cobraba(rondin, unitario: 1400000)],
        },
  );

  testWidgets('🔑 renovar abre lleno: copia el anterior, propone el día siguiente y lo dice', (
    tester,
  ) async {
    await abrirLaRenovacion(tester);

    expect(find.text('Renovar CTR-000006'), findsOneWidget);
    expect(find.textContaining('Renueva a CTR-000006 · Vigilancia 2026'), findsOneWidget);
    expect(find.text('Vigilancia 2026'), findsOneWidget);

    // EL PRIMER DÍA, EL SIGUIENTE AL ÚLTIMO; EL ÚLTIMO, IGUAL DE LARGO QUE EL ANTERIOR.
    final fechas = {
      for (final c in tester.widgetList<RisegDateField>(find.byType(RisegDateField)))
        c.label: c.value,
    };
    expect(fechas['Primer día de vigencia'], DateTime(2027, 1, 1));
    expect(fechas['Último día de vigencia'], DateTime(2027, 12, 31));
    // 🚫 LA FIRMA NO SE INVENTA.
    expect(fechas['Fecha de firma'], isNull);

    expect(find.byKey(const Key('asistente-van-seguidos')), findsOneWidget);
    expect(find.textContaining('El anterior no cambia.'), findsOneWidget);

    // SI EMPIEZA ANTES, SE DICE CON LA FECHA EXACTA EN QUE SE ACORTA EL ANTERIOR (H2).
    await fecha(tester, 'Primer día de vigencia', DateTime(2026, 12, 1));
    expect(
      find.textContaining('CTR-000006 pasa a terminar el 30/nov/2026 en lugar del 31/dic/2026'),
      findsOneWidget,
    );

    // 🚫 Y NO PUEDE EMPEZAR EL MISMO DÍA O ANTES QUE EL ANTERIOR (ronda, 15-dic-2026): lo
    // dejaría terminando antes de empezar. Se dice el primero posible y no deja avanzar.
    await fecha(tester, 'Primer día de vigencia', DateTime(2026, 1, 1));
    expect(find.byKey(const Key('asistente-se-acorta')), findsNothing);
    await pulsar(tester, 'Siguiente: sus servicios');
    expect(find.text('Los que cubría CTR-000006'), findsNothing);
    expect(find.textContaining('el primero posible es el '), findsOneWidget);
    expect(find.textContaining('/ene/2026.'), findsOneWidget);
  });

  testWidgets('🔑 lo que cubría viene marcado, y quitarlo dice cuándo deja de cobrar', (
    tester,
  ) async {
    await abrirLaRenovacion(tester);
    await pulsar(tester, 'Siguiente: sus servicios');

    expect(find.text('Los que cubría CTR-000006'), findsOneWidget);
    expect(
      tester
          .widgetList<RisegCheckbox>(find.byType(RisegCheckbox))
          .firstWhere((c) => c.label == 'SRV-000014 · Deportivo')
          .value,
      isTrue,
    );
    expect(find.text('Venía en CTR-000006 · 2 líneas con precio.'), findsOneWidget);

    await pulsar(tester, 'SRV-000014 · Deportivo');

    expect(
      find.textContaining('si no se renueva, sus precios dejan de cobrar el 31/dic/2026'),
      findsOneWidget,
    );
    expect(find.textContaining('1 que venía no se renueva'), findsOneWidget);
  });

  testWidgets('🔑 «Guardar y activar» manda en UNA petición cada línea: nueva, igual o fuera', (
    tester,
  ) async {
    await abrirLaRenovacion(tester);
    await fecha(tester, 'Fecha de firma', DateTime(2026, 12, 15));
    await pulsar(tester, 'Siguiente: sus servicios');
    await pulsar(tester, 'Siguiente: líneas, precio y cobro');

    expect(find.text('¿Hubo ajuste de precio?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('asistente-ajuste-si')));
    await tester.pumpAndSettle();

    await elegir<DecisionDeRenovacion>(
      tester,
      const Key('asistente-salida-$deDia'),
      DecisionDeRenovacion.precioNuevo,
    );
    await escribir(tester, const Key('asistente-precio-$deDia-0'), '15750');
    await elegir<DecisionDeRenovacion>(
      tester,
      const Key('asistente-salida-$rondin'),
      DecisionDeRenovacion.darDeBaja,
    );

    await pulsar(tester, 'Siguiente: resumen');

    expect(find.textContaining('CTR-000006 no cambia'), findsOneWidget);
    expect(
      find.textContaining(r'Guardia de día: $15,000.00 MXN → $15,750.00 MXN'),
      findsOneWidget,
    );
    expect(find.textContaining('Rondín: ya no se cobra'), findsOneWidget);

    await pulsar(tester, 'Guardar y activar');

    expect(enviadas, hasLength(1));
    final cuerpo = enviadas.single;
    expect(cuerpo['_ruta'], endsWith('/contracts/$anterior/renewal-with-services'));
    expect(cuerpo['activate'], isTrue);
    expect(cuerpo['contract']['startsOn'], '2027-01-01');
    expect(cuerpo['prices'], [
      {
        'serviceId': servicioUno,
        'prices': [
          {'lineId': deDia, 'unitPriceMinor': 1575000, 'expectedVersion': 4},
          {'lineId': rondin, 'expectedVersion': 4, 'terminate': true},
        ],
      },
    ]);
    expect(devuelto, isNotNull);
  });

  testWidgets('⚠️ sin contestar el ajuste no se activa; como borrador no viaja ningún precio', (
    tester,
  ) async {
    await abrirLaRenovacion(tester);
    await fecha(tester, 'Fecha de firma', DateTime(2026, 12, 15));
    await pulsar(tester, 'Siguiente: sus servicios');
    await pulsar(tester, 'Siguiente: líneas, precio y cobro');
    await pulsar(tester, 'Siguiente: resumen');

    expect(encendido(tester, 'Guardar y activar'), isFalse);
    expect(
      find.text('Falta contestar en el paso 3 si hubo ajuste de precio.'),
      findsOneWidget,
    );

    await pulsar(tester, 'Guardar como borrador');

    expect(enviadas.single['activate'], isFalse);
    expect(enviadas.single.containsKey('prices'), isFalse);
  });

  testWidgets('🚫 la línea que ya no cobraba al empezar obliga a elegir qué pasa con ella', (
    tester,
  ) async {
    await abrirLaRenovacion(
      tester,
      condiciones: {
        deDia: [cobraba(deDia)],
        rondin: [cobraba(rondin, fin: '2026-11-30')],
      },
    );
    await fecha(tester, 'Fecha de firma', DateTime(2026, 12, 15));
    await pulsar(tester, 'Siguiente: sus servicios');
    await pulsar(tester, 'Siguiente: líneas, precio y cobro');
    await tester.tap(find.byKey(const Key('asistente-ajuste-no')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<RisegSelect<DecisionDeRenovacion>>(
            find.byKey(const Key('asistente-salida-$rondin')),
          )
          .value,
      isNull,
    );

    await pulsar(tester, 'Siguiente: resumen');
    expect(encendido(tester, 'Guardar y activar'), isFalse);
    expect(find.textContaining('Falta decir qué pasa con'), findsOneWidget);
  });

  testWidgets('abrir una renovación y cerrarla sin tocar nada no pregunta', (tester) async {
    await abrirLaRenovacion(tester);
    await pulsar(tester, 'Cancelar');

    expect(find.byType(AsistenteDeContrato), findsNothing);
  });
}

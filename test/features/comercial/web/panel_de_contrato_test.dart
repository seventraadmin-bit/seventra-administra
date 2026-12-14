// EL PANEL DEL CONTRATO USA EL ALTA SUELTA — C7-1
//
// El contrato nuevo de quien puede tocar precios lo captura el asistente, que guarda todo o
// nada: `asistente_de_contrato_test`. Por el panel quedan dos altas, y **las dos serían
// rechazadas por aquella ruta**:
//
//  · la de quien **no tiene el permiso de precios**, que la ruta exige;
//  · la **renovación**, porque la ruta no acepta `renewsContractId`.
//
// Así que aquí la cobertura se vincula aparte, y lo que se vigila es que un vínculo que no se
// pudo **se devuelva nombrado** y no se calle.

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
import 'package:riseg_one/core/design_system/components/riseg_checkbox.dart';
import 'package:riseg_one/core/design_system/components/riseg_text_field.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/panel_de_contrato.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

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

  final t0 = DateTime.utc(2026, 12, 11, 12);
  final hoy = DiaDeNegocio.de(t0);

  const empresa = '0193f0a0-0000-7000-8000-000000000001';
  const cliente = '0193f0a0-0000-7000-8000-0000000000c1';
  const servicioUno = '0193f0aa-0000-7000-8000-000000000001';
  const servicioDos = '0193f0aa-0000-7000-8000-000000000002';

  /// Cada petición que salió: método y ruta, para poder afirmar **cuántas** y **a dónde**.
  late List<({String metodo, String ruta, String cuerpo})> pedidas;

  Future<ApiClientAutenticado> apiQueResponde(
    http.Response Function(http.Request p) responder,
  ) async {
    pedidas = [];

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
                  .add(const Duration(days: 7))
                  .toIso8601String(),
              'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Torres',
              'email': 'ana@seventra.mx',
            }),
            200,
          );
        }

        pedidas.add((metodo: p.method, ruta: p.url.path, cuerpo: p.body));

        return responder(p);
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

    return ApiClientAutenticado(cliente: desnudo, gestor: gestor);
  }

  Map<String, dynamic> unContrato() => {
    'id': '0193f0a0-0000-7000-8000-0000000000f1',
    'clientId': cliente,
    'code': 'CTR-000015',
    'title': 'Vigilancia intramuros 2027',
    'status': 'draft',
    'temporalCondition': 'draft',
    'updatedAt': '2026-12-11T18:00:00Z',
  };

  Future<void> montar(
    WidgetTester tester,
    ApiClientAutenticado api, {
    Contrato? renuevaA,
  }) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: PanelDeContrato(
            repositorio: ContratosRepositorioHttp(api),
            empresaId: empresa,
            clienteId: cliente,
            guardia: GuardiaDeSalida(),
            hoy: hoy,
            renuevaA: renuevaA,
            serviciosDelCliente: const [
              (id: servicioUno, codigo: 'SRV-000014', nombre: 'Deportivo Las Lomas'),
              (id: servicioDos, codigo: 'SRV-000021', nombre: 'Alberca y vestidores'),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
  }

  /// Escribe el título y marca el primer servicio: la captura mínima de un alta.
  ///
  /// ⚠️ **El texto entra por el `TextField` y no por `RisegTextField`**: `enterText` necesita
  /// el editable de verdad, y el componente es su envoltorio.
  Future<void> capturar(WidgetTester tester) async {
    await tester.enterText(
      find.byType(TextField).first,
      'Vigilancia intramuros 2027',
    );
    await tester.pumpAndSettle();

    // 🚫 **POR SU ETIQUETA Y NO POR `.first`:** la primera casilla del panel es
    // «Renovación automática», no un servicio. Con `.first` esta prueba marcaba la
    // renovación automática, mandaba `services: []` y afirmaba sobre una lista vacía — y lo
    // decía como si la ruta estuviera mal.
    await tester.tap(
      find.widgetWithText(RisegCheckbox, 'SRV-000014 · Deportivo Las Lomas'),
    );
    await tester.pumpAndSettle();
  }

  Future<void> guardar(WidgetTester tester) async {
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
  }

  // =========================================================================
  // 1 · El alta suelta, con la casilla y la cobertura
  // =========================================================================

  testWidgets('🔑 sin permiso de precios, el alta es la suelta y lleva la renovación '
      'automática', (tester) async {
    final api = await apiQueResponde(
      (p) => p.url.path.endsWith('/services')
          ? http.Response(
              jsonEncode({
                'code': 'servicio_solapa_con_otro_contrato',
                'message': 'Ese servicio ya está en el contrato CTR-000013.',
              }),
              409,
            )
          : http.Response(jsonEncode(unContrato()), 201),
    );

    await montar(tester, api);
    await capturar(tester);
    await tester.tap(find.widgetWithText(RisegCheckbox, 'Se renueva automáticamente'));
    await tester.pumpAndSettle();
    await guardar(tester);

    // 🚫 NUNCA LA RUTA DEL ASISTENTE: exige un permiso que esta persona no tiene.
    expect(pedidas.where((p) => p.ruta.contains('with-services')), isEmpty);

    expect(pedidas, hasLength(2));
    expect(pedidas.first.ruta, endsWith('/contracts'));
    expect((jsonDecode(pedidas.first.cuerpo) as Map)['autoRenew'], isTrue);

    expect(pedidas.last.ruta, endsWith('/services'));
    expect((jsonDecode(pedidas.last.cuerpo) as Map)['serviceId'], servicioUno);
  });

  testWidgets('un rechazo no cierra el panel y enseña su motivo', (tester) async {
    final api = await apiQueResponde(
      (_) => http.Response(
        jsonEncode({
          'code': 'subscription_restricted',
          'message': 'La suscripción está restringida: sólo lectura.',
        }),
        402,
      ),
    );

    await montar(tester, api);
    await capturar(tester);
    await guardar(tester);

    expect(find.textContaining('sólo lectura'), findsOneWidget);
    expect(find.byType(PanelDeContrato), findsOneWidget);
    expect(
      find.widgetWithText(RisegTextField, 'Vigilancia intramuros 2027'),
      findsOneWidget,
    );
  });

  // =========================================================================
  // 3 · El botón obedece a la regla, no al revés
  // =========================================================================

  testWidgets('🔑 «Guardar» está APAGADO mientras la captura no está lista, y no pide nada', (
    tester,
  ) async {
    // =====================================================================
    // LO QUE EL DUEÑO PIDIÓ EL 11-dic-2026
    // =====================================================================
    //
    // «Confirma que con líneas con precio y sin fecha de inicio el botón de guardar queda
    // apagado con su frase; **que nunca llegue a la persona el error interno de
    // `aServicios()`**.»
    //
    // 🔑 **ESTA PRUEBA MIDE LA COSTURA, que es la mitad que una prueba del modelo no puede
    // ver:** que el botón lea `CapturaDelContrato.puedeGuardar` y no una comprobación
    // propia. El caso de las líneas con precio lo prueba el modelo
    // —`captura_del_contrato_test`, «sin fecha y con líneas, no se manda»— y, desde la
    // pantalla, `asistente_de_contrato_test`: este panel no captura líneas.
    final api = await apiQueResponde(
      (_) => http.Response(jsonEncode(unContrato()), 201),
    );

    await montar(tester, api);

    // SIN TÍTULO: la captura no está lista.
    await tester.tap(
      find.widgetWithText(RisegCheckbox, 'SRV-000014 · Deportivo Las Lomas'),
    );
    await tester.pumpAndSettle();

    // ✅ LA FRASE, antes de pulsar: con el botón apagado, nadie puede provocarla apretando.
    expect(find.text('Falta el título del contrato.'), findsOneWidget);

    // ✅ Y EL BOTÓN APAGADO DE VERDAD, no sólo pintado: pulsarlo no manda nada.
    await guardar(tester);
    expect(pedidas, isEmpty);

    // ✅ CON EL TÍTULO, se enciende y manda.
    await tester.enterText(find.byType(TextField).first, 'Vigilancia intramuros 2027');
    await tester.pumpAndSettle();

    expect(find.text('Falta el título del contrato.'), findsNothing);

    await guardar(tester);
    expect(pedidas.first.ruta, endsWith('/contracts'));
  });

  testWidgets('⚠️ y un panel recién abierto NO regaña: la frase sale al capturar algo', (
    tester,
  ) async {
    // 🚫 **La otra mitad, y hace falta:** un panel que nace diciendo «Falta el título»
    // regaña antes de que nadie haya hecho nada, y a un aviso que sale siempre se deja de
    // mirar. Sin esta prueba, «enséñalo siempre» pasaría por mejora.
    final api = await apiQueResponde(
      (_) => http.Response(jsonEncode(unContrato()), 201),
    );

    await montar(tester, api);

    expect(find.text('Falta el título del contrato.'), findsNothing);
  });

  // =========================================================================
  // 4 · La renovación no pasa por ahí
  // =========================================================================

  testWidgets('⚠️ una RENOVACIÓN sigue por el alta suelta, porque la atómica la rechaza', (
    tester,
  ) async {
    final anterior = Contrato.deJson({
      'id': '0193f0a0-0000-7000-8000-0000000000f0',
      'clientId': cliente,
      'code': 'CTR-000013',
      'title': 'Vigilancia 2026',
      'status': 'active',
      'temporalCondition': 'in_force',
      'updatedAt': '2026-12-01T00:00:00Z',
    });

    final api = await apiQueResponde((p) {
      if (p.url.path.endsWith('/services')) {
        return http.Response(
          jsonEncode({
            'id': '0193f0a0-0000-7000-8000-0000000000e1',
            'companyId': empresa,
            'contractId': '0193f0a0-0000-7000-8000-0000000000f1',
            'clientId': cliente,
            'serviceId': servicioUno,
            'status': 'vigente',
            'linkedAt': '2026-12-11T18:00:00Z',
          }),
          201,
        );
      }

      return http.Response(jsonEncode(unContrato()), 201);
    });

    await montar(tester, api, renuevaA: anterior);
    await capturar(tester);
    await guardar(tester);

    // ✅ EL ALTA SUELTA, con el enlace dentro…
    expect(pedidas.first.ruta, endsWith('/contracts'));
    expect(
      (jsonDecode(pedidas.first.cuerpo) as Map)['renewsContractId'],
      anterior.id,
    );

    // …y el vínculo aparte, que es lo que C7-2 va a juntar.
    expect(pedidas.last.ruta, contains('/services'));

    // 🚫 Y NUNCA LA RUTA ATÓMICA: mandarle `renewsContractId` sería un 400 sin explicación
    // útil para quien captura.
    expect(pedidas.where((p) => p.ruta.contains('with-services')), isEmpty);
  });
}

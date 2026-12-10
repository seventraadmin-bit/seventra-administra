// W1 · LA SECCIÓN DE CONTRATOS DEL EXPEDIENTE DEL CLIENTE.
//
// Lo que se fija aquí, y es lo que una prueba de modelo no puede ver:
//
//  1. **la lista se pinta con la insignia que toca**, que es lo único que dice si hay algo
//     que hacer con ese papel;
//  2. 🚫 **un contrato ya renovado NO dice «Vence en N días»** —eso mandaría a alguien a
//     renovar algo que ya está renovado—, sino con qué contrato sigue;
//  3. **un cliente sin contratos no es un error**: cliente y servicio pueden existir sin
//     papel, y entonces no se avisa nada;
//  4. **un fallo acaba en el estado de error con su botón**, nunca en carga infinita
//     (D-74).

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
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/presentation/seccion_de_contratos.dart';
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

  final t0 = DateTime.utc(2026, 12, 9, 12);

  const empresa = '0193f0a0-0000-7000-8000-000000000001';
  const cliente = '0193f0a0-0000-7000-8000-0000000000c1';

  /// El día contra el que se miden las insignias. **Se pasa y no se lee del reloj**: con el
  /// reloj de verdad, «Vence en 20 días» cambiaría de texto cada día que pase.
  final hoy = DiaDeNegocio.de(t0);

  /// Un contrato de la respuesta, con todo lo que la ficha publica.
  ///
  /// Los valores por omisión describen el caso normal —activo y vigente— y cada prueba
  /// cambia **sólo lo que mide**.
  Map<String, dynamic> unContrato({
    required String id,
    required String folio,
    String estatus = 'active',
    String condicion = 'in_force',
    String? fin = '2026-12-29',
    String? finEfectivo = '2026-12-29',
    String? folioDelSucesor,
    String? idDelSucesor,
    String? fechaDeAviso = '2026-11-29',
  }) => {
    'id': id,
    'clientId': cliente,
    'code': folio,
    'title': 'Vigilancia intramuros',
    'status': estatus,
    'signedOn': '2025-12-15',
    'startsOn': '2026-01-01',
    'endsOn': fin,
    'effectiveEndDate': finEfectivo,
    'noticeDate': fechaDeAviso,
    'temporalCondition': condicion,
    'noticeDays': 30,
    'autoRenew': false,
    'terminatedOn': null,
    'terminationReason': null,
    'renewsContractId': null,
    'renewedByContractId': idDelSucesor,
    'renewedByContractCode': folioDelSucesor,
    'notes': null,
    'updatedAt': '2026-12-01T18:00:00Z',
  };

  Future<ApiClientAutenticado> apiQueResponde(
    http.Response Function(http.BaseRequest p) responder,
  ) async {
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

  Future<void> montar(
    WidgetTester tester,
    ApiClientAutenticado api, {
    bool puedeAdministrar = false,
  }) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        // EL TEMA DE VERDAD, y no es decorativo: los componentes leen los colores de la
        // extensión del tema, así que sin él revientan con un «null check on a null value»
        // que no dice nada de la causa.
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SeccionDeContratos(
              repositorio: ContratosRepositorioHttp(api),
              empresaId: empresa,
              clienteId: cliente,
              hoy: hoy,
              guardia: GuardiaDeSalida(),
              puedeAdministrar: puedeAdministrar,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
  }

  group('la sección de contratos del cliente', () {
    testWidgets('pinta el folio, la vigencia y la cuenta atrás', (tester) async {
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(id: 'c1', folio: 'CTR-000001'),
          ]),
          200,
        ),
      );

      await montar(tester, api);

      expect(find.text('CTR-000001'), findsOneWidget);
      expect(find.text('Del 1/ene/2026 al 29/dic/2026.'), findsOneWidget);

      // VEINTE DÍAS: dentro del primer escalón de aviso, así que la insignia cuenta.
      expect(find.text('Vence en 20 días'), findsOneWidget);

      // Y LA FECHA LÍMITE PARA AVISAR, que es la cláusula del papel.
      expect(
        find.text('Hay que avisar antes del 29/nov/2026.'),
        findsOneWidget,
      );
    });

    testWidgets('un contrato YA RENOVADO no cuenta los días: dice con qué sigue', (
      tester,
    ) async {
      // 🔑 ES LA REGLA QUE MÁS IMPORTA DE ESTA PANTALLA: el mismo contrato de arriba, a
      // veinte días de vencer, pero con sucesor. No hay nada que hacer con él.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(
              id: 'c1',
              folio: 'CTR-000001',
              idDelSucesor: 'c2',
              folioDelSucesor: 'CTR-000002',
            ),
          ]),
          200,
        ),
      );

      await montar(tester, api);

      expect(find.text('Vence en 20 días'), findsNothing);
      expect(
        find.text('Renovado por CTR-000002 · vigente hasta el 29/dic/2026'),
        findsOneWidget,
      );
    });

    testWidgets('un contrato vencido sin renovar sí tiene algo que hacer', (
      tester,
    ) async {
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(
              id: 'c1',
              folio: 'CTR-000001',
              condicion: 'expired',
              fin: '2026-11-30',
              finEfectivo: '2026-11-30',
            ),
          ]),
          200,
        ),
      );

      await montar(tester, api);

      expect(find.text('Vencido'), findsOneWidget);
    });

    testWidgets('un BORRADOR enseña su estatus y ninguna insignia temporal', (
      tester,
    ) async {
      // UN BORRADOR NO TIENE VIGENCIA QUE LEER, y su estatus ya lo dice al lado.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(
              id: 'c1',
              folio: 'CTR-000003',
              estatus: 'draft',
              condicion: 'draft',
            ),
          ]),
          200,
        ),
      );

      await montar(tester, api);

      expect(find.text('Borrador'), findsOneWidget);
      expect(find.text('Vigente'), findsNothing);
      expect(find.textContaining('Vence'), findsNothing);
    });

    testWidgets('sin contratos lo dice, y dice que se puede operar sin papel', (
      tester,
    ) async {
      final api = await apiQueResponde(
        (p) => http.Response(jsonEncode(const []), 200),
      );

      await montar(tester, api);

      expect(
        find.textContaining('no tiene contratos capturados'),
        findsOneWidget,
      );
      expect(find.textContaining('puede operar sin contrato'), findsOneWidget);
    });

    testWidgets('sin permiso de administrar no se ofrece ninguna acción', (
      tester,
    ) async {
      // 🚫 LO QUE EL SERVIDOR VA A RECHAZAR NO SE OFRECE: un botón que contesta 403
      // enseña a probar botones. La línea base es alguien que sólo consulta.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([unContrato(id: 'c1', folio: 'CTR-000001')]),
          200,
        ),
      );

      await montar(tester, api);

      expect(find.text('Añadir contrato'), findsNothing);
      expect(find.byType(RisegActionsMenu), findsNothing);
    });

    testWidgets('las acciones salen del ESTADO: activar sólo en un borrador', (
      tester,
    ) async {
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(
              id: 'c1',
              folio: 'CTR-000003',
              estatus: 'draft',
              condicion: 'draft',
            ),
            unContrato(id: 'c2', folio: 'CTR-000001'),
          ]),
          200,
        ),
      );

      await montar(tester, api, puedeAdministrar: true);

      expect(find.text('Añadir contrato'), findsOneWidget);

      // EL BORRADOR: Activar y Corregir, y NADA de terminar —no está vigente—.
      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();

      expect(find.text('Activar'), findsOneWidget);
      expect(find.text('Corregir'), findsOneWidget);
      expect(find.text('Terminar'), findsNothing);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // EL ACTIVO: Terminar y Corregir, y NADA de activar —ya lo está—.
      await tester.tap(find.byType(RisegActionsMenu).last);
      await tester.pumpAndSettle();

      expect(find.text('Terminar'), findsOneWidget);
      expect(find.text('Activar'), findsNothing);
    });

    testWidgets('terminar pide el motivo y avisa de que no es la forma de renovar', (
      tester,
    ) async {
      // 🔑 ES LA CONFUSIÓN QUE HAY QUE EVITAR: terminar es definitivo, y quien quiere
      // seguir con otro contrato tiene que capturar la renovación, que ACORTA éste.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([unContrato(id: 'c1', folio: 'CTR-000001')]),
          200,
        ),
      );

      await montar(tester, api, puedeAdministrar: true);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();

      expect(find.textContaining('no se puede deshacer'), findsOneWidget);
      expect(find.textContaining('captura la renovación'), findsOneWidget);
    });

    testWidgets('un fallo acaba en el estado de error, no en carga infinita', (
      tester,
    ) async {
      // 🚫 D-74: UNA RESPUESTA QUE NO CUADRA CON EL MODELO no puede dejar el indicador de
      // carga encendido para siempre. Aquí falta `code`, que el modelo exige.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            {'id': 'c1', 'clientId': cliente},
          ]),
          200,
        ),
      );

      await montar(tester, api);

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.textContaining('No se pudieron cargar los contratos'),
        findsOneWidget,
      );
      expect(find.text('Intentar de nuevo'), findsOneWidget);
    });
  });
}

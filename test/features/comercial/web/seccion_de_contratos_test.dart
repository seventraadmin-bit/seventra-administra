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
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/cobro_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/condiciones_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/servicios_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/presentation/asistente_de_contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/panel_de_contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/seccion_de_contratos.dart';
import 'package:riseg_one/features/organizacion/web/datos/areas_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/puestos_repositorio_http.dart';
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
    String? renuevaA,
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
    'renewsContractId': renuevaA,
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
    bool puedeTocarPrecios = false,
    bool conCondiciones = false,
    bool conAsistente = false,
    Future<void> Function()? alCambiar,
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
              puedeTocarPrecios: puedeTocarPrecios,
              // ⚠️ **NULO ES «NO HAY DE DÓNDE LEER LOS PRECIOS»**, y entonces «Renovar» no
              // se ofrece: la línea base de estas pruebas no mide la renovación.
              condiciones: conCondiciones
                  ? CondicionesRepositorioHttp(api)
                  : null,
              servicios: conAsistente ? ServiciosRepositorioHttp(api) : null,
              puestos: conAsistente ? PuestosRepositorioHttp(api) : null,
              areas: conAsistente ? AreasRepositorioHttp(api) : null,
              clientes: conAsistente ? ClientesRepositorioHttp(api) : null,
              cobro: conAsistente ? CobroRepositorioHttp(api) : null,
              puedeCapturarCobro: conAsistente,
              alCambiar: alCambiar,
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
      //
      // ⚠️ **ESTA ASERCIÓN CAMBIÓ CON LA DECISIÓN (d), y el cambio es la mejora:** la fecha
      // de este contrato era el 29-nov y hoy es el 9-dic, así que **ya pasó** — y hasta
      // ahora la fila decía «Hay que avisar antes del 29/nov/2026.» en gris, o sea que
      // enseñaba un plazo vencido como si quedara tiempo.
      expect(
        find.text('Se pasó la fecha para avisar: era el 29/nov/2026.'),
        findsOneWidget,
      );
    });

    // =======================================================================
    // 2.11 · LA FECHA LÍMITE AVISA, cableado
    // =======================================================================
    //
    // ⚠️ **PRUEBAS DE CABLEADO:** los cuatro tramos y sus tonos los fija
    // `aviso_de_la_fecha_limite_test.dart`. Aquí se mide que **la fila lo llame** y que
    // los dos extremos se distingan en pantalla.

    testWidgets('dentro del escalón corto la fila dice cuántos días quedan', (
      tester,
    ) async {
      // Hoy es el 9-dic y la fecha es el 19: diez días, dentro de los quince del escalón
      // más corto.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(id: 'c1', folio: 'CTR-000001', fechaDeAviso: '2026-12-19'),
          ]),
          200,
        ),
      );

      await montar(tester, api);

      expect(
        find.text('Quedan 10 días para avisar, hasta el 19/dic/2026.'),
        findsOneWidget,
      );
    });

    testWidgets('un contrato YA RENOVADO no manda avisar de nada', (tester) async {
      // 🔑 LA MISMA REGLA QUE APAGA LA CUENTA ATRÁS: con sucesor no hay nada que decidir,
      // así que mandar a avisar mandaría a decidir algo ya decidido.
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

      expect(find.textContaining('para avisar'), findsNothing);
      expect(find.textContaining('Se pasó la fecha'), findsNothing);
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

    // =======================================================================
    // C7-1 · QUIÉN CAPTURA CON EL ASISTENTE Y QUIÉN CON EL PANEL
    // =======================================================================

    for (final conPrecios in [true, false]) {
      testWidgets(
        conPrecios
            ? '🔑 con permiso de precios, «Añadir contrato» abre el asistente'
            : '🚫 sin permiso de precios abre el panel, que no toca lo que se cobra',
        (tester) async {
          final api = await apiQueResponde(
            (p) => http.Response(
              p.url.path.endsWith('/services') ? '{"items":[]}' : '[]',
              200,
            ),
          );

          await montar(
            tester,
            api,
            puedeAdministrar: true,
            puedeTocarPrecios: conPrecios,
            conCondiciones: true,
            conAsistente: true,
          );

          await tester.tap(find.text('Añadir contrato'));
          await tester.pumpAndSettle();

          expect(
            find.byType(AsistenteDeContrato),
            conPrecios ? findsOneWidget : findsNothing,
          );
          expect(
            find.byType(PanelDeContrato),
            conPrecios ? findsNothing : findsOneWidget,
          );
        },
      );
    }

    // =======================================================================
    // H14 · LA CABECERA DEL CLIENTE SE ENTERA
    // =======================================================================

    testWidgets('🔑 H14 · una mutación AVISA a la cabecera; abrir la pestaña NO', (
      tester,
    ) async {
      // =====================================================================
      // EL HALLAZGO DEL DUEÑO — 11-dic-2026
      // =====================================================================
      //
      // Tras renovar, el «Importe mensual contratado» del cliente seguía enseñando el de
      // antes **hasta que alguien recargaba con F5**. La cifra del servidor era correcta: la
      // pantalla no la volvía a pedir. Medido: la sección de razones sociales ya tenía este
      // aviso y ésta no.
      //
      // 🚫 **Y LA SEGUNDA MITAD ES LA QUE EVITA EL REMEDIO PEOR:** abrir la pestaña **no**
      // avisa. Si el aviso viviera dentro de `_cargar`, cada vez que alguien mirara la lista
      // se pedirían otra vez los indicadores que la cabecera **ya cargó**.
      var avisos = 0;

      final api = await apiQueResponde((p) {
        if (p.method == 'POST' && p.url.path.endsWith('/activate')) {
          return http.Response(jsonEncode(unContrato(id: 'c1', folio: 'CTR-000001')), 200);
        }

        return http.Response(
          jsonEncode([unContrato(id: 'c1', folio: 'CTR-000001', estatus: 'draft')]),
          200,
        );
      });

      await montar(
        tester,
        api,
        puedeAdministrar: true,
        alCambiar: () async => avisos++,
      );

      // ✅ CARGAR LA LISTA NO ES UNA MUTACIÓN.
      expect(avisos, 0);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activar'));
      await tester.pumpAndSettle();

      // ✅ Y LA MUTACIÓN SÍ AVISA, una vez.
      expect(avisos, 1);
    });

    // =======================================================================
    // H11 · TERMINAR PIDE LA FECHA, con hoy puesto y editable
    // =======================================================================
    //
    // 🚫 **Decisión del dueño del 10-dic-2026, de su ronda:** terminar mandaba **sólo el
    // motivo**, así que el servidor ponía **hoy** — y un contrato que terminó la semana
    // pasada quedaba registrado con la fecha de la captura.

    /// Abre el menú de la primera fila y pulsa «Terminar».
    Future<void> abrirTerminar(WidgetTester tester) async {
      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();
    }

    testWidgets('terminar pide LA FECHA con hoy puesto, y el motivo', (tester) async {
      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/contracts')) {
          return http.Response(
            jsonEncode([unContrato(id: 'c1', folio: 'CTR-000001')]),
            200,
          );
        }

        // La cobertura, para poder decir qué les pasa a sus servicios.
        return http.Response(
          jsonEncode([
            {
              'id': 'v1',
              'contractId': 'c1',
              'serviceId': '0193f0aa-0000-7000-8000-000000000001',
              'status': 'vigente',
              'isCurrent': true,
              'linkedAt': '2026-01-01T06:00:00Z',
              'unlinkedAt': null,
            },
          ]),
          200,
        );
      });

      await montar(tester, api, puedeAdministrar: true);
      await abrirTerminar(tester);

      // ✅ EL CAMPO EXISTE Y VIENE CON HOY, que es el 9-dic-2026 de estas pruebas.
      //
      // ⚠️ **El campo del sistema de diseño pinta con `DateFormat.yMMMd`**, que no es el
      // formato corto de la casa: por eso se busca el AÑO dentro del campo y la fecha en
      // formato de la casa se comprueba en la frase derivada de abajo.
      expect(find.byKey(const Key('terminar-contrato-fecha')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('terminar-contrato-fecha')),
          matching: find.textContaining('2026'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Viene con hoy puesto'), findsOneWidget);

      // Y LO QUE VA A QUEDAR ESCRITO: el periodo que rigió, contado con esa fecha.
      expect(
        find.textContaining('del 1/ene/2026 al 9/dic/2026'),
        findsOneWidget,
      );

      // 🔑 **QUÉ LES PASA A SUS SERVICIOS, que es lo que nadie espera:** dejan de cobrar ese
      // día y siguen operando (dueño, 14-dic-2026).
      expect(
        find.textContaining(
          'Su servicio deja de cobrar: el último día que se cobra es el 9/dic/2026',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Desde el 10/dic/2026 el servicio avisará que no tiene contrato vigente',
        ),
        findsOneWidget,
      );

      // Y LO PACTADO NO CAMBIA (H12).
      expect(find.textContaining('Lo pactado no cambia'), findsOneWidget);
    });

    testWidgets('🚫 sin motivo no se termina, y no viaja nada', (tester) async {
      var termina = 0;

      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/terminate')) {
          termina++;

          return http.Response(jsonEncode(unContrato(id: 'c1', folio: 'CTR-000001')), 200);
        }

        if (p.url.path.endsWith('/contracts')) {
          return http.Response(
            jsonEncode([unContrato(id: 'c1', folio: 'CTR-000001')]),
            200,
          );
        }

        return http.Response(jsonEncode(const []), 200);
      });

      await montar(tester, api, puedeAdministrar: true);
      await abrirTerminar(tester);

      await tester.tap(find.byKey(const Key('terminar-contrato-confirmar')));
      await tester.pumpAndSettle();

      expect(find.text('Di por qué se termina.'), findsOneWidget);
      expect(termina, 0);
    });

    // =======================================================================
    // H11 · UN CONTRATO QUE NO HA EMPEZADO NO SE TERMINA: SE CANCELA
    // =======================================================================
    //
    // 🚫 **El dueño lo cazó leyendo mi diálogo, el 10-dic-2026:** con un contrato Próximo, el
    // primer día que el selector admitía —su inicio— quedaba **después** del último, y el
    // valor inicial era anterior al primero. **El selector de fechas lo rechaza.** Su
    // decisión: a un contrato que no ha empezado **no se le ofrece Terminar**.

    /// El contrato que empieza el 31-dic-2026, con hoy en el 9-dic.
    Map<String, dynamic> elProximo() => {
      ...unContrato(id: 'c1', folio: 'CTR-000001', condicion: 'upcoming',
          fin: '2027-12-31', finEfectivo: '2027-12-31'),
      'startsOn': '2026-12-31',
    };

    testWidgets('🚫 el que NO HA EMPEZADO ofrece CANCELAR y no Terminar', (tester) async {
      final api = await apiQueResponde(
        (p) => http.Response(jsonEncode([elProximo()]), 200),
      );

      await montar(tester, api, puedeAdministrar: true);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();

      expect(find.text('Cancelar antes de que empiece'), findsOneWidget);
      expect(find.text('Terminar'), findsNothing);
    });

    testWidgets('y el que YA EMPEZÓ ofrece Terminar y no cancelar', (tester) async {
      // LA OTRA MITAD: sin ella, un reparto invertido pasaría la prueba de arriba.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([unContrato(id: 'c1', folio: 'CTR-000001')]),
          200,
        ),
      );

      await montar(tester, api, puedeAdministrar: true);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();

      expect(find.text('Terminar'), findsOneWidget);
      expect(find.text('Cancelar antes de que empiece'), findsNothing);
    });

    testWidgets('H11 · terminado con fecha FUTURA: «Termina el …», sin plazo y sin renovar', (
      tester,
    ) async {
      // =====================================================================
      // LA PANTALLA DEL CASO QUE EL DUEÑO CORRIGIÓ — 10-dic-2026
      // =====================================================================
      //
      // 🚫 **«La insignia no puede decir «Vence» en un contrato terminado cuya fecha aún no
      // llega, porque «vence» se lee como «hay que renovar o avisar».»** Aquí se miden las
      // tres mitades juntas, que es como él las pidió: la insignia, el plazo y el menú.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            {
              ...unContrato(
                id: 'c1',
                folio: 'CTR-000001',
                // ⚠️ **LO QUE MANDA EL SERVIDOR ES `in_force`**, y es correcto: hasta el
                // 31-dic el contrato cubre. Si esta prueba pusiera `terminated`, no mediría
                // nada — el caso difícil es justo éste.
                estatus: 'terminated',
                condicion: 'in_force',
                fin: '2027-12-31',
                finEfectivo: '2026-12-31',
                // El plazo de aviso ya pasó, que es el estado más urgente que el aviso
                // tiene: así se mide que de verdad calla.
                fechaDeAviso: '2026-11-29',
              ),
              'terminatedOn': '2026-12-31',
            },
          ]),
          200,
        ),
      );

      await montar(tester, api, puedeAdministrar: true, puedeTocarPrecios: true);

      // ✅ LA INSIGNIA DICE QUÉ VA A PASAR, no que haya que renovar.
      expect(find.text('Termina el 31/dic/2026'), findsOneWidget);
      expect(find.textContaining('Vence'), findsNothing);

      // 🔑 **H16 (dueño, 11-dic-2026): EL ESTATUS DICE «Activo», NO «Terminado».** Hasta
      // ese día la fila enseñaba «Terminado» **en rojo** junto a «Termina el 31/dic/2026»,
      // sobre un contrato que **todavía cubría veinte días**. Las dos cosas a la vez eran
      // una contradicción, y el rojo es el tono de una decisión con consecuencias.
      expect(find.text('Activo'), findsOneWidget);
      expect(find.text('Terminado'), findsNothing);

      // ✅ Y EL PLAZO DE AVISO CALLA, aunque su fecha ya pasó.
      expect(find.textContaining('para avisar'), findsNothing);
      expect(find.textContaining('Se pasó la fecha'), findsNothing);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();

      // 🔑 **Y EL MENÚ NO OFRECE RENOVAR NI CAPTURAR RENOVACIÓN.** ⚠️ Esto ya era cierto
      // antes del cambio —las dos acciones miran el **estatus**, no la condición temporal—,
      // y la prueba está para que siga siéndolo: con la condición `in_force` llegando del
      // servidor, cualquiera de las dos podría colarse al tocar esa lista.
      expect(find.text('Renovar'), findsNothing);
      expect(find.text('Capturar renovación'), findsNothing);

      // Y tampoco terminar otra vez ni cancelar: ya está terminado.
      expect(find.text('Terminar'), findsNothing);
      expect(find.text('Cancelar antes de que empiece'), findsNothing);
    });

    testWidgets('🚫 YA CANCELADO: el estatus dice «Cancelado», y el menú no ofrece nada', (
      tester,
    ) async {
      // =====================================================================
      // EL CASO QUE EL DUEÑO CAZÓ LEYENDO LA REGLA — 10-dic-2026
      // =====================================================================
      //
      // CTR-000001 empieza el **31-dic** y al cancelarlo queda con `terminated_on = 30-dic`,
      // que **es futuro**. Con la regla a dos condiciones, la fila decía «**Termina el
      // 30/dic/2026**» — como si fuera a cubrir hasta entonces—. **Un contrato cancelado
      // nunca rige.**
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            {
              ...unContrato(
                id: 'c1',
                folio: 'CTR-000001',
                estatus: 'terminated',
                // Lo que manda el servidor, con sus tres condiciones: `terminated`.
                condicion: 'terminated',
                fin: '2027-12-31',
                finEfectivo: '2026-12-30',
                fechaDeAviso: '2026-11-29',
              ),
              'startsOn': '2026-12-31',
              'terminatedOn': '2026-12-30',
            },
          ]),
          200,
        ),
      );

      await montar(tester, api, puedeAdministrar: true, puedeTocarPrecios: true);

      // ✅ LO QUE DICE LA FILA, desde H16 y H17 (dueño, 11-dic-2026): el **estatus** lo
      // dice, y el renglón de vigencia dice que no hubo días. Antes el estatus decía
      // «Terminado» en rojo y la vigencia «Del 31/dic/2026 al 30/dic/2026», un periodo que
      // acaba antes de empezar.
      expect(find.text('Cancelado'), findsOneWidget);
      expect(find.text('Cancelado: no rigió ningún día.'), findsOneWidget);

      // 🚫 Y «Terminado» YA NO SALE: es el mismo contrato, y decir las dos cosas a la vez
      // fue el defecto.
      expect(find.text('Terminado'), findsNothing);

      // 🚫 NI NINGUNA DE LAS TRES FORMAS DE MENTIR SOBRE SU CALENDARIO.
      expect(find.textContaining('Termina el'), findsNothing);
      expect(find.textContaining('Terminó el'), findsNothing);
      expect(find.textContaining('Vence'), findsNothing);
      expect(find.textContaining('al 30/dic/2026'), findsNothing);

      // ✅ SIN PLAZO DE AVISO, aunque su fecha ya pasó.
      expect(find.textContaining('para avisar'), findsNothing);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();

      // ✅ EL MENÚ NO OFRECE NADA QUE HACER CON ÉL.
      expect(find.text('Renovar'), findsNothing);
      expect(find.text('Capturar renovación'), findsNothing);
      expect(find.text('Cancelar antes de que empiece'), findsNothing);
      expect(find.text('Terminar'), findsNothing);
    });

    testWidgets('cancelar pide el motivo y manda a /cancel SIN fecha', (tester) async {
      final cuerpos = <String>[];
      final rutas = <String>[];

      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/cancel')) {
          rutas.add(p.url.path);
          cuerpos.add((p as http.Request).body);

          return http.Response(jsonEncode(elProximo()), 200);
        }

        if (p.url.path.endsWith('/contracts')) {
          return http.Response(jsonEncode([elProximo()]), 200);
        }

        // La cobertura: un servicio, para que el diálogo diga qué pasa con sus precios.
        return http.Response(
          jsonEncode([
            {
              'id': 'v1',
              'contractId': 'c1',
              'serviceId': '0193f0aa-0000-7000-8000-000000000001',
              'status': 'vigente',
              'isCurrent': true,
              'linkedAt': '2026-12-01T06:00:00Z',
              'unlinkedAt': null,
            },
          ]),
          200,
        );
      });

      await montar(tester, api, puedeAdministrar: true);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar antes de que empiece'));
      await tester.pumpAndSettle();

      // QUÉ PASA CON EL DINERO (dueño, 14-dic-2026).
      expect(
        find.textContaining('se quitan y no llegan a cobrar'),
        findsOneWidget,
      );

      // 🚫 **NO HAY CAMPO DE FECHA**, y se dice por qué: no ha regido ningún día.
      expect(find.byKey(const Key('terminar-contrato-fecha')), findsNothing);
      expect(
        find.textContaining('Empieza el 31/dic/2026, así que todavía no ha regido'),
        findsOneWidget,
      );
      expect(find.textContaining('se cancela, no se termina'), findsOneWidget);

      // SIN MOTIVO NO VIAJA NADA.
      await tester.tap(find.byKey(const Key('cancelar-contrato-confirmar')));
      await tester.pumpAndSettle();

      expect(find.text('Di por qué se cancela.'), findsOneWidget);
      expect(rutas, isEmpty);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('cancelar-contrato-motivo')),
          matching: find.byType(TextFormField),
        ),
        'El cliente no firmó',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('cancelar-contrato-confirmar')));
      await tester.pumpAndSettle();

      expect(rutas, hasLength(1));
      expect(cuerpos.single, contains('El cliente no firmó'));

      // 🔑 **Y NINGUNA FECHA EN EL CUERPO**: la pone el servidor, que es lo que hace que
      // signifique «el día antes de empezar» y no una fecha que alguien eligió.
      expect(cuerpos.single, isNot(contains('terminatedOn')));
    });

    testWidgets('la fecha elegida VIAJA en la petición', (tester) async {
      // 🔑 **LA PRUEBA DE QUE EL ARREGLO SIRVE DE ALGO:** antes el cuerpo iba sin fecha y
      // el servidor ponía hoy. Si esto dejara de mandarla, el defecto volvería entero.
      final cuerpos = <String>[];

      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/terminate')) {
          cuerpos.add((p as http.Request).body);

          return http.Response(jsonEncode(unContrato(id: 'c1', folio: 'CTR-000001')), 200);
        }

        if (p.url.path.endsWith('/contracts')) {
          return http.Response(
            jsonEncode([unContrato(id: 'c1', folio: 'CTR-000001')]),
            200,
          );
        }

        return http.Response(jsonEncode(const []), 200);
      });

      await montar(tester, api, puedeAdministrar: true);
      await abrirTerminar(tester);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('terminar-contrato-motivo')),
          matching: find.byType(TextFormField),
        ),
        'El cliente cerró la sucursal',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('terminar-contrato-confirmar')));
      await tester.pumpAndSettle();

      expect(cuerpos, hasLength(1));
      expect(cuerpos.single, contains('"terminatedOn":"2026-12-09"'));
      expect(cuerpos.single, contains('El cliente cerró la sucursal'));
    });

    testWidgets('«Ver» no pide permiso de escribir, y abre el papel entero', (
      tester,
    ) async {
      // 🔑 QUIEN SÓLO CONSULTA TIENE QUE PODER ABRIR EL CONTRATO: su cobertura y sus
      // convenios son lo que contesta «¿qué respalda este servicio?», y eso es lectura.
      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/contracts')) {
          return http.Response(
            jsonEncode([unContrato(id: 'c1', folio: 'CTR-000001')]),
            200,
          );
        }

        // Las tres listas del detalle: cobertura, convenios y renovaciones.
        return http.Response(jsonEncode(const []), 200);
      });

      await montar(tester, api);

      await tester.tap(find.byKey(const Key('contrato-ver-c1')));
      await tester.pumpAndSettle();

      expect(find.text('El papel'), findsOneWidget);
      expect(find.text('Qué servicios cubre'), findsOneWidget);
      expect(find.text('Convenios modificatorios'), findsOneWidget);

      // 🚫 Y NINGUNA ACCIÓN DE ESCRITURA: sin permiso no hay vincular, ni convenio, ni
      // eliminar.
      expect(find.text('Cubrir otro servicio'), findsNothing);
      expect(find.text('Registrar convenio'), findsNothing);
      expect(find.text('Eliminar borrador'), findsNothing);
    });

    testWidgets('🚫 SIN EL PERMISO DE PRECIOS no hay «Renovar»: hay «Activar»', (
      tester,
    ) async {
      // 🔑 CORRECCIÓN DEL DUEÑO DEL 8-dic-2026: «no hubo ajuste» también escribe una
      // condición nueva, así que no hay renovación sin el permiso de precios. Lo que queda
      // es activar, y la etiqueta dice que eso NO renueva lo que se cobra.
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(
              id: 'c2',
              folio: 'CTR-000002',
              estatus: 'draft',
              condicion: 'draft',
              renuevaA: 'c1',
            ),
          ]),
          200,
        ),
      );

      await montar(tester, api, puedeAdministrar: true, conCondiciones: true);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();

      expect(find.text('Renovar'), findsNothing);
      expect(find.text('Activar sin renovar precios'), findsOneWidget);
    });

    testWidgets('con los dos permisos, un borrador que renueva ofrece «Renovar»', (
      tester,
    ) async {
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(
              id: 'c2',
              folio: 'CTR-000002',
              estatus: 'draft',
              condicion: 'draft',
              renuevaA: 'c1',
            ),
            // Y UN BORRADOR QUE NO RENUEVA A NADIE: ése no se renueva, se activa.
            unContrato(
              id: 'c3',
              folio: 'CTR-000003',
              estatus: 'draft',
              condicion: 'draft',
            ),
          ]),
          200,
        ),
      );

      await montar(
        tester,
        api,
        puedeAdministrar: true,
        puedeTocarPrecios: true,
        conCondiciones: true,
      );

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();

      expect(find.text('Renovar'), findsOneWidget);
      expect(find.text('Activar'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 🚫 EL QUE NO CITA A NINGUNO NO OFRECE RENOVAR: no habría a quién acortar ni de qué
      // periodo partir los precios.
      await tester.tap(find.byType(RisegActionsMenu).last);
      await tester.pumpAndSettle();

      expect(find.text('Renovar'), findsNothing);
      expect(find.text('Activar'), findsOneWidget);
    });

    testWidgets('H10 · la renovación FIRMADA TARDE ofrece la línea del periodo viejo', (
      tester,
    ) async {
      // =====================================================================
      // H10 · EL CASO QUE EL DUEÑO MIDIÓ EN PANTALLA el 10-dic-2026
      // =====================================================================
      //
      // CTR-000006 terminó el **30-nov**, su renovación arranca el **1-dic**, y la captura
      // es el **10-dic**. GUARDIAS cobró hasta el 30-nov, así que **ninguna condición está
      // vigente hoy** y el diálogo decía «0 servicios cubiertos cobran, con 0 líneas»: la
      // línea no aparecía ni para ponerle precio ni para darla de baja.
      //
      // 🔑 **ES LA PRUEBA DE CABLEADO, no de la regla:** lo que mide es que el día del
      // cierre —el anterior al inicio del contrato nuevo— **llega** desde esta sección hasta
      // los renglones. La regla tiene las suyas en `renovacion_de_contrato_test.dart`.
      const servicio = '0193f0aa-0000-7000-8000-000000000001';
      const linea = '0193f0aa-0000-7000-8000-00000000000d';

      final api = await apiQueResponde((p) {
        final ruta = p.url.path;

        if (ruta.endsWith('/commercial-lines/$linea/terms')) {
          return http.Response(
            jsonEncode([
              {
                'id': 'la-que-cobraba-hasta-el-30-nov',
                'commercialLineId': linea,
                // ⚠️ `past`: el 10-dic esta condición ya es historia.
                'temporality': 'past',
                'startsOn': '2026-01-01',
                'endsOn': '2026-11-30',
                'kind': 'personal',
                'positionId': '0193f0aa-0000-7000-8000-00000000aaaa',
                'shiftModalityId': '0193f0aa-0000-7000-8000-00000000bbbb',
                'shiftPeriod': null,
                'shiftChangeMinute': null,
                'headcount': 3,
                'pricingMode': 'por_persona',
                'unitPriceMinor': 1500000,
                'monthlyTotalMinor': null,
                'monthlyAmountMinor': 4500000,
                'currency': 'MXN',
                'taxTreatment': 'mas_iva',
                'description': null,
                'observations': null,
                'version': 0,
                'schedules': const [],
                'updatedAt': '2026-01-10T18:00:00Z',
              },
            ]),
            200,
          );
        }

        if (ruta.endsWith('/services/$servicio/commercial-lines')) {
          return http.Response(
            jsonEncode([
              {
                'id': linea,
                'serviceId': servicio,
                'name': 'Guardias intramuros',
                'kind': 'personal',
                'status': 'active',
                'updatedAt': '2026-01-10T18:00:00Z',
              },
            ]),
            200,
          );
        }

        if (ruta.endsWith('/contracts/c7/services')) {
          return http.Response(
            jsonEncode([
              {
                'id': 'v1',
                'contractId': 'c7',
                'serviceId': servicio,
                'status': 'vigente',
                'isCurrent': true,
                'linkedAt': '2026-12-01T06:00:00Z',
                'unlinkedAt': null,
              },
            ]),
            200,
          );
        }

        if (ruta.endsWith('/contracts')) {
          return http.Response(
            jsonEncode([
              unContrato(
                id: 'c6',
                folio: 'CTR-000006',
                condicion: 'expired',
                fin: '2026-11-30',
                finEfectivo: '2026-11-30',
                idDelSucesor: 'c7',
                folioDelSucesor: 'CTR-000007',
              ),
              // EL BORRADOR QUE RENUEVA, y arranca el día siguiente al fin del anterior.
              {
                ...unContrato(
                  id: 'c7',
                  folio: 'CTR-000007',
                  estatus: 'draft',
                  condicion: 'draft',
                  fin: '2027-11-30',
                  finEfectivo: '2027-11-30',
                  renuevaA: 'c6',
                ),
                'startsOn': '2026-12-01',
              },
            ]),
            200,
          );
        }

        return http.Response('{}', 404);
      });

      await montar(
        tester,
        api,
        puedeAdministrar: true,
        puedeTocarPrecios: true,
        conCondiciones: true,
      );

      await tester.tap(find.byType(RisegActionsMenu).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Renovar'));
      await tester.pumpAndSettle();

      // 🚫 **LO QUE DECÍA ANTES**, y era todo lo que decía.
      expect(find.textContaining('0 servicios cubiertos cobran'), findsNothing);

      // ✅ LA LÍNEA APARECE, y con la pregunta de [D-109]: su condición terminó antes del
      // periodo nuevo, así que hay que decir si entra.
      expect(find.byKey(const Key('renovacion-contrato-entra-$linea')), findsOneWidget);
      expect(find.textContaining('Cobra hasta el 30/nov/2026'), findsOneWidget);
    });

    testWidgets('capturar la renovación sólo si no hay sucesor ya capturado', (
      tester,
    ) async {
      final api = await apiQueResponde(
        (p) => http.Response(
          jsonEncode([
            unContrato(id: 'c1', folio: 'CTR-000001'),
            unContrato(
              id: 'c9',
              folio: 'CTR-000009',
              idDelSucesor: 'c10',
              folioDelSucesor: 'CTR-000010',
            ),
          ]),
          200,
        ),
      );

      await montar(tester, api, puedeAdministrar: true);

      await tester.tap(find.byType(RisegActionsMenu).first);
      await tester.pumpAndSettle();

      expect(find.text('Capturar renovación'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 🚫 EL QUE YA TIENE SUCESOR NO LO OFRECE: capturar una segunda renovación del mismo
      // papel haría dos cadenas donde hay una.
      await tester.tap(find.byType(RisegActionsMenu).last);
      await tester.pumpAndSettle();

      expect(find.text('Capturar renovación'), findsNothing);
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

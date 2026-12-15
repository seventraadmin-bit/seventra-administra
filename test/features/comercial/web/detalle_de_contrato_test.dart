// W1-C · EL EXPEDIENTE DEL CONTRATO: el papel, su cadena, su cobertura y sus convenios.
//
// Lo que se fija aquí, y no se puede ver en un modelo:
//
//  1. 🔑 **las DOS fechas de fin, y separadas**: la pactada es el dato del papel y la
//     efectiva es la que rige. Un convenio mueve la segunda y **no sobrescribe** la primera,
//     así que enseñar sólo una perdería el hecho de que hubo convenio;
//  2. **la cadena dice que un sucesor en BORRADOR no rige**: mientras no se active, nadie
//     firmó nada, y este contrato sigue venciendo;
//  3. 🚫 **un vínculo nunca enseña un identificador**: con el servicio fuera de la lista se
//     dice que es uno de este cliente, que es menos que la verdad y no es falso;
//  4. **desvincular CIERRA la fila, no la borra**, y el aviso lo dice antes de confirmar;
//  5. **un convenio hace releer el contrato**, porque mueve su fin efectivo — recomponerlo
//     en la pantalla sería una segunda fórmula;
//  6. **eliminar sólo alcanza a un borrador**, que es lo único que nunca estuvo vigente.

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
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/detalle_de_contrato.dart';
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
  final hoy = DiaDeNegocio.de(t0);

  const empresa = '0193f0a0-0000-7000-8000-000000000001';
  const cliente = '0193f0a0-0000-7000-8000-0000000000c1';

  const esteContrato = '0193f0a0-0000-7000-8000-0000000000f2';
  const elAnterior = '0193f0a0-0000-7000-8000-0000000000f1';

  const servicioCubierto = '0193f0aa-0000-7000-8000-000000000001';
  const servicioLibre = '0193f0aa-0000-7000-8000-000000000002';
  const servicioTerminado = '0193f0aa-0000-7000-8000-000000000003';

  Map<String, dynamic> unContrato({
    String id = esteContrato,
    String folio = 'CTR-000002',
    String estatus = 'active',
    String condicion = 'in_force',
    String? fin = '2027-12-31',
    String? finEfectivo = '2027-12-31',
    String? renuevaA,
    String? idDelSucesor,
    String? folioDelSucesor,
  }) => {
    'id': id,
    'clientId': cliente,
    'code': folio,
    'title': 'Vigilancia intramuros 2027',
    'status': estatus,
    'temporalCondition': condicion,
    'signedOn': '2026-12-01',
    'startsOn': '2027-01-01',
    'endsOn': fin,
    'effectiveEndDate': finEfectivo,
    'noticeDate': '2027-12-01',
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

  Map<String, dynamic> unVinculo({
    required String servicioId,
    bool vigente = true,
    String vinculadoEn = '2027-01-01T06:00:00Z',
  }) => {
    'id': 'v-$servicioId',
    'contractId': esteContrato,
    'serviceId': servicioId,
    'status': vigente ? 'vigente' : 'desvinculado',
    'isCurrent': vigente,
    'linkedAt': vinculadoEn,
    'unlinkedAt': vigente ? null : '2027-06-30T06:00:00Z',
  };

  Map<String, dynamic> unConvenio({
    int secuencia = 1,
    String tipo = 'prorroga',
    String? nuevoFin = '2028-06-30',
  }) => {
    'id': '0193f0a0-0000-7000-8000-00000000a001',
    'contractId': esteContrato,
    'sequence': secuencia,
    'kind': tipo,
    'title': 'Prórroga de seis meses',
    'signedOn': '2027-11-15',
    'effectiveOn': '2028-01-01',
    'summary': 'Se extiende la vigencia por seis meses más.',
    'newEndsOn': nuevoFin,
    'createdAt': '2027-11-15T18:00:00Z',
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

  /// Los servicios del cliente **con su estatus**: para nombrar los vínculos y para ofrecer
  /// qué cubrir, que son dos preguntas distintas.
  List<ServicioDelCliente> losServicios() => [
    (
      id: servicioCubierto,
      codigo: 'SRV-000001',
      nombre: 'Sportium Satélite',
      activo: true,
      inicio: const DiaDeNegocio(2019, 3, 1),
      termino: null,
    ),
    (
      id: servicioLibre,
      codigo: 'SRV-000002',
      nombre: 'Sportium Coapa',
      activo: true,
      // EMPEZÓ DESPUÉS QUE EL CONTRATO, que es el 1 de enero.
      inicio: const DiaDeNegocio(2027, 3, 15),
      termino: null,
    ),
    (
      id: servicioTerminado,
      codigo: 'SRV-000003',
      nombre: 'Sportium Interlomas',
      activo: false,
      inicio: null,
      termino: const DiaDeNegocio(2026, 6, 30),
    ),
  ];

  /// Abre la hoja y devuelve **una función que lee si algo cambió**.
  Future<bool Function()> abrir(
    WidgetTester tester, {
    required ApiClientAutenticado api,
    required Contrato contrato,
    bool puedeAdministrar = true,
    List<ServicioDelCliente>? servicios,
  }) async {
    tester.view.physicalSize = const Size(1600, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var cambio = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: Builder(
            builder: (contexto) => TextButton(
              onPressed: () async {
                cambio = await abrirDetalleDeContrato(
                  contexto,
                  repositorio: ContratosRepositorioHttp(api),
                  empresaId: empresa,
                  contrato: contrato,
                  hoy: hoy,
                  guardia: GuardiaDeSalida(),
                  puedeAdministrar: puedeAdministrar,
                  serviciosDelCliente: servicios,
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    return () => cambio;
  }

  /// Elige un día en el campo de esa llave, **por el selector real**: los campos de fecha
  /// nacen vacíos a propósito, así que toda captura pasa por aquí.
  Future<void> elegirDia(WidgetTester tester, Key llave, String dia) async {
    await tester.tap(
      find
          .descendant(of: find.byKey(llave), matching: find.byType(TextField))
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(dia).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  /// El responder normal: cobertura, convenios y renovaciones de este contrato.
  http.Response Function(http.BaseRequest) responderCon({
    List<Map<String, dynamic>> vinculos = const [],
    List<Map<String, dynamic>> convenios = const [],
    List<Map<String, dynamic>> renovaciones = const [],
    Map<String, dynamic>? elContrato,
    Map<String, dynamic>? elPredecesor,
  }) => (p) {
    final ruta = p.url.path;

    if (ruta.endsWith('/services')) {
      return http.Response(jsonEncode(vinculos), 200);
    }

    if (ruta.endsWith('/amendments')) {
      return http.Response(jsonEncode(convenios), 200);
    }

    if (ruta.endsWith('/renewals')) {
      return http.Response(jsonEncode(renovaciones), 200);
    }

    if (ruta.endsWith('/contracts/$elAnterior')) {
      return http.Response(
        jsonEncode(elPredecesor ?? unContrato(id: elAnterior, folio: 'CTR-000001')),
        200,
      );
    }

    if (ruta.endsWith('/contracts/$esteContrato')) {
      return http.Response(jsonEncode(elContrato ?? unContrato()), 200);
    }

    return http.Response('{}', 404);
  };

  group('el papel, con sus dos fechas de fin', () {
    testWidgets('con un convenio se enseñan la pactada Y la efectiva', (
      tester,
    ) async {
      final api = await apiQueResponde(
        responderCon(convenios: [unConvenio()]),
      );

      await abrir(
        tester,
        api: api,
        // EL FIN EFECTIVO LO MOVIÓ UN CONVENIO: el pactado sigue diciendo lo que dice el
        // papel original.
        contrato: Contrato.deJson(unContrato(finEfectivo: '2028-06-30')),
      );

      expect(find.text('Último día pactado'), findsOneWidget);
      expect(find.text('31/dic/2027'), findsOneWidget);
      expect(find.text('Último día efectivo'), findsOneWidget);
      expect(find.text('30/jun/2028'), findsOneWidget);

      // Y EL CONVENIO, con su secuencia y sus dos fechas.
      expect(find.textContaining('1. Prórroga de seis meses'), findsOneWidget);
      expect(find.textContaining('firmado el 15/nov/2027'), findsOneWidget);
      expect(find.textContaining('efecto desde el 1/ene/2028'), findsOneWidget);
    });

    testWidgets('sin convenio NO se enseña dos veces la misma fecha', (
      tester,
    ) async {
      final api = await apiQueResponde(responderCon());

      await abrir(tester, api: api, contrato: Contrato.deJson(unContrato()));

      expect(find.text('Último día pactado'), findsOneWidget);
      // 🚫 DOS FILAS CON EL MISMO DATO se leen como dos datos distintos.
      expect(find.text('Último día efectivo'), findsNothing);
      expect(find.text('No tiene convenios.'), findsOneWidget);
    });

    // =====================================================================
    // 2.11 · LA FECHA LÍMITE PARA AVISAR, cableada en la cabecera
    // =====================================================================
    //
    // ⚠️ **CABLEADO:** los tramos y sus tonos los fija
    // `aviso_de_la_fecha_limite_test.dart`. Aquí se mide que el expediente lo llame — y que
    // el **dato** de «El papel» siga estando, porque son dos cosas: uno es el campo que se
    // consulta y el otro es en qué estado está hoy este contrato.

    testWidgets('el dato del plazo y el AVISO con su urgencia son dos cosas', (
      tester,
    ) async {
      final api = await apiQueResponde(responderCon());

      await abrir(
        tester,
        api: api,
        // Hoy es el 9-dic-2026 y la fecha de aviso, el 19: diez días, dentro del escalón
        // más corto.
        contrato: Contrato.deJson({
          ...unContrato(),
          'noticeDate': '2026-12-19',
        }),
      );

      // EL CAMPO, con su plazo y su fecha derivada.
      expect(find.text('Plazo de aviso pactado'), findsOneWidget);
      expect(find.text('30 días, hasta el 19/dic/2026'), findsOneWidget);

      // Y EL AVISO, arriba y con urgencia.
      expect(
        find.text('Quedan 10 días para avisar, hasta el 19/dic/2026.'),
        findsOneWidget,
      );
    });

    testWidgets('con la fecha PASADA el expediente lo dice en el estado más urgente', (
      tester,
    ) async {
      final api = await apiQueResponde(responderCon());

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson({
          ...unContrato(),
          'noticeDate': '2026-11-01',
        }),
      );

      expect(
        find.text('Se pasó la fecha para avisar: era el 1/nov/2026.'),
        findsOneWidget,
      );
    });
  });

  group('la cadena del papel', () {
    testWidgets('dice a quién renueva, con el folio del anterior', (
      tester,
    ) async {
      final api = await apiQueResponde(responderCon());

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(unContrato(renuevaA: elAnterior)),
      );

      expect(find.text('Renueva a'), findsOneWidget);
      expect(find.text('CTR-000001'), findsOneWidget);
    });

    testWidgets('un sucesor en BORRADOR se dice que está sin activar', (
      tester,
    ) async {
      // 🔑 MIENTRAS LA RENOVACIÓN NO SE ACTIVE, nadie firmó nada que rija: decir «Renovado
      // por CTR-…» prometería que algo está resuelto cuando sólo está escrito.
      final api = await apiQueResponde(
        responderCon(
          renovaciones: [
            unContrato(
              id: '0193f0a0-0000-7000-8000-0000000000f3',
              folio: 'CTR-000003',
              estatus: 'draft',
              condicion: 'draft',
            ),
          ],
        ),
      );

      await abrir(tester, api: api, contrato: Contrato.deJson(unContrato()));

      expect(
        find.textContaining('CTR-000003 · Borrador —capturado, sin activar—'),
        findsOneWidget,
      );
    });

    testWidgets('en uno vigente sin renovación dice que todavía no hay', (
      tester,
    ) async {
      final api = await apiQueResponde(responderCon());

      await abrir(tester, api: api, contrato: Contrato.deJson(unContrato()));

      expect(find.text('Todavía no hay renovación capturada.'), findsOneWidget);
    });

    testWidgets('🚫 en un TERMINADO no dice que falte una renovación', (
      tester,
    ) async {
      // 🚫 UN TERMINADO NO ESPERA RENOVACIÓN: «todavía no hay» mandaría a buscar una que
      // nadie va a capturar.
      final api = await apiQueResponde(responderCon());

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(
          unContrato(estatus: 'terminated', condicion: 'terminated'),
        ),
      );

      expect(find.text('No lo renueva ningún contrato.'), findsOneWidget);
      expect(find.text('Todavía no hay renovación capturada.'), findsNothing);
    });
  });

  group('qué servicios cubre', () {
    testWidgets('los nombra, y los desvinculados dicen hasta cuándo', (
      tester,
    ) async {
      final api = await apiQueResponde(
        responderCon(
          vinculos: [
            // SE CAPTURÓ EN JUNIO un contrato que empezó en enero: dice enero.
            unVinculo(
              servicioId: servicioCubierto,
              vinculadoEn: '2027-06-15T18:00:00Z',
            ),
            unVinculo(servicioId: servicioLibre),
            unVinculo(servicioId: servicioTerminado, vigente: false),
          ],
        ),
      );

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(unContrato()),
        servicios: losServicios(),
      );

      expect(find.text('SRV-000001 · Sportium Satélite'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'^Cubr(e|irá) desde el 1/ene/2027$')),
        findsOneWidget,
      );
      // Y el servicio que empezó después que el contrato, desde su propio inicio.
      expect(
        find.textContaining(RegExp(r'^Cubr(e|irá) desde el 15/mar/2027$')),
        findsOneWidget,
      );

      // LA HISTORIA SE CONSERVA: saber qué cubrió un contrato y hasta cuándo es justo lo que
      // se le pregunta después.
      expect(find.text('SRV-000003 · Sportium Interlomas'), findsOneWidget);
      expect(find.text('Desvinculado el 30/jun/2027'), findsOneWidget);
    });

    testWidgets('🚫 un servicio fuera de la lista NO enseña su identificador', (
      tester,
    ) async {
      final api = await apiQueResponde(
        responderCon(vinculos: [unVinculo(servicioId: servicioCubierto)]),
      );

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(unContrato()),
        // Nulo: no hay de dónde listarlos.
        servicios: null,
      );

      expect(find.text('Un servicio de este cliente'), findsOneWidget);
      expect(find.textContaining(servicioCubierto), findsNothing);
    });

    testWidgets('sólo se ofrece cubrir los ACTIVOS que no están ya cubiertos', (
      tester,
    ) async {
      final api = await apiQueResponde(
        responderCon(vinculos: [unVinculo(servicioId: servicioCubierto)]),
      );

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(unContrato()),
        servicios: losServicios(),
      );

      await tester.tap(find.byKey(const Key('contrato-vincular-servicio')));
      await tester.pumpAndSettle();

      // EL LIBRE SÍ: está activo y no lo cubre este contrato.
      expect(
        find.byKey(const Key('contrato-elegir-servicio-$servicioLibre')),
        findsOneWidget,
      );

      // 🚫 EL YA CUBIERTO NO, y 🚫 EL TERMINADO TAMPOCO: cubrir con un papel nuevo un
      // servicio terminado no es un caso del negocio.
      expect(
        find.byKey(const Key('contrato-elegir-servicio-$servicioCubierto')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('contrato-elegir-servicio-$servicioTerminado')),
        findsNothing,
      );
    });

    // =======================================================================
    // Q2 (H6) · CUBRIR CON UN PAPEL QUE YA NO ESTÁ VIGENTE PIDE CONFIRMACIÓN
    // =======================================================================
    //
    // 🔑 **La confirmación la añadió el dueño el 2-dic-2026** sobre una propuesta que lo
    // permitía a secas, y **faltaba**: la encontró él en pantalla el 10-dic (H6). Hace falta
    // para capturar un contrato que ya pasó —Sportium—, pero nunca se quiere por descuido.

    /// Elige un servicio en el diálogo de «Cubrir otro servicio».
    Future<void> cubrir(WidgetTester tester, String servicioId) async {
      await tester.tap(find.byKey(const Key('contrato-vincular-servicio')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('contrato-elegir-servicio-$servicioId')));
      await tester.pumpAndSettle();
    }

    testWidgets('con el contrato VENCIDO se confirma, y se dice el aviso ámbar', (
      tester,
    ) async {
      var sePidioVincular = false;

      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/services') && p.method == 'POST') {
          sePidioVincular = true;

          return http.Response('{}', 204);
        }

        return responderCon()(p);
      });

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(
          unContrato(condicion: 'expired', finEfectivo: '2026-11-30'),
        ),
        servicios: losServicios(),
      );

      await cubrir(tester, servicioLibre);

      // 🚫 **NO SE MANDÓ NADA TODAVÍA**: la confirmación va ANTES de la petición, no como
      // un aviso después de hecho.
      expect(sePidioVincular, isFalse);

      // ⚠️ **SE DICE LA CONSECUENCIA, que es lo que nadie espera**: el servicio empieza a
      // avisar que opera sin contrato vigente. Una pregunta «¿seguro?» no informa de nada.
      expect(find.textContaining('ya venció el 30/nov/2026'), findsOneWidget);
      expect(
        find.textContaining('avisar que opera sin contrato vigente'),
        findsOneWidget,
      );
      expect(find.textContaining('«Sportium Coapa»'), findsOneWidget);

      await tester.tap(find.text('Cubrirlo igual'));
      await tester.pumpAndSettle();

      expect(sePidioVincular, isTrue);
    });

    testWidgets('al cancelar la confirmación NO se cubre nada', (tester) async {
      var sePidioVincular = false;

      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/services') && p.method == 'POST') {
          sePidioVincular = true;

          return http.Response('{}', 204);
        }

        return responderCon()(p);
      });

      // ⚠️ **VENCIDO Y NO TERMINADO, Y ESO ESTÁ MEDIDO**: con el contrato terminado la
      // sección de cobertura **no enseña «Cubrir otro servicio»** —ya no se le cuelga nada—,
      // así que la rama `terminada` de la confirmación no se alcanza desde esta pantalla. Se
      // queda escrita por si ese botón se abre algún día, pero lo que se prueba es el camino
      // que existe.
      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(unContrato(condicion: 'expired')),
        servicios: losServicios(),
      );

      await cubrir(tester, servicioLibre);

      expect(find.textContaining('ya venció'), findsOneWidget);

      await tester.tap(find.text('Cancelar').last);
      await tester.pumpAndSettle();

      expect(sePidioVincular, isFalse);
    });

    testWidgets('con el contrato VIGENTE no se pregunta nada', (tester) async {
      // 🚫 **EL CASO NORMAL NO PIDE PERMISO**: una confirmación en el camino de todos los
      // días es una que nadie lee, y ésta tiene que significar algo.
      var sePidioVincular = false;

      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/services') && p.method == 'POST') {
          sePidioVincular = true;

          return http.Response('{}', 204);
        }

        return responderCon()(p);
      });

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(unContrato()),
        servicios: losServicios(),
      );

      await cubrir(tester, servicioLibre);

      expect(find.textContaining('avisar que opera sin contrato'), findsNothing);
      expect(sePidioVincular, isTrue);
    });

    testWidgets('desvincular avisa de que la fila SE CIERRA y no se borra', (
      tester,
    ) async {
      final api = await apiQueResponde(
        responderCon(vinculos: [unVinculo(servicioId: servicioCubierto)]),
      );

      await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(unContrato()),
        servicios: losServicios(),
      );

      await tester.tap(
        find.byKey(const Key('contrato-desvincular-$servicioCubierto')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('no se borra'), findsOneWidget);
      expect(find.textContaining('«Sportium Satélite»'), findsOneWidget);
    });
  });

  group('los convenios y el borrado', () {
    testWidgets('registrar un convenio hace RELEER el contrato', (tester) async {
      // 🔑 UN CONVENIO MUEVE EL FIN EFECTIVO, así que la hoja vuelve a pedir el contrato en
      // lugar de parchearlo: recomponerlo aquí sería una segunda fórmula de la vigencia.
      var yaSeCreo = false;

      final api = await apiQueResponde((p) {
        final ruta = p.url.path;

        if (ruta.endsWith('/amendments') && p.method == 'POST') {
          yaSeCreo = true;

          return http.Response(jsonEncode(unConvenio()), 201);
        }

        if (ruta.endsWith('/amendments')) {
          return http.Response(
            jsonEncode(yaSeCreo ? [unConvenio()] : const []),
            200,
          );
        }

        if (ruta.endsWith('/services') || ruta.endsWith('/renewals')) {
          return http.Response(jsonEncode(const []), 200);
        }

        if (ruta.endsWith('/contracts/$esteContrato')) {
          return http.Response(
            jsonEncode(
              unContrato(finEfectivo: yaSeCreo ? '2028-06-30' : '2027-12-31'),
            ),
            200,
          );
        }

        return http.Response('{}', 404);
      });

      final leer = await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(unContrato()),
      );

      expect(find.text('Último día efectivo'), findsNothing);

      await tester.tap(find.byKey(const Key('contrato-registrar-convenio')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('convenio-tipo')), 'prorroga');
      await tester.enterText(
        find.byKey(const Key('convenio-titulo')),
        'Prórroga de seis meses',
      );

      // LAS DOS FECHAS SON OBLIGATORIAS, y se dicen antes de mandar nada: un convenio sin
      // firma no es un convenio, es una intención.
      await tester.tap(find.byKey(const Key('convenio-guardar')));
      await tester.pumpAndSettle();

      expect(find.text('Falta la fecha de firma.'), findsOneWidget);
      expect(find.text('Falta desde cuándo surte efecto.'), findsOneWidget);
      expect(yaSeCreo, isFalse);

      await elegirDia(tester, const Key('convenio-firma'), '15');
      await elegirDia(tester, const Key('convenio-efecto'), '20');

      await tester.tap(find.byKey(const Key('convenio-guardar')));
      await tester.pumpAndSettle();

      expect(yaSeCreo, isTrue);

      // EL CONTRATO SE RELEYÓ, y con él su fin EFECTIVO nuevo.
      expect(find.text('Último día efectivo'), findsOneWidget);
      expect(find.text('30/jun/2028'), findsOneWidget);
      expect(find.textContaining('1. Prórroga de seis meses'), findsOneWidget);

      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();

      // Y LA SECCIÓN SE ENTERA: algo cambió, así que su lista se recarga.
      expect(leer(), isTrue);
    });

    testWidgets('el tipo del convenio se rechaza si no tiene el formato', (
      tester,
    ) async {
      final api = await apiQueResponde(responderCon());

      await abrir(tester, api: api, contrato: Contrato.deJson(unContrato()));

      await tester.tap(find.byKey(const Key('contrato-registrar-convenio')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('convenio-tipo')),
        'Prórroga del contrato',
      );
      await tester.tap(find.byKey(const Key('convenio-guardar')));
      await tester.pumpAndSettle();

      // ⚠️ ESPEJO DE LA REGLA DEL MOTOR, para poder señalar el campo en vez de recibir un
      // rechazo sin cursor.
      expect(
        find.textContaining('Sólo minúsculas, dígitos y guion bajo'),
        findsOneWidget,
      );
    });

    testWidgets('eliminar sólo alcanza a un BORRADOR, y cierra la hoja', (
      tester,
    ) async {
      final api = await apiQueResponde((p) {
        if (p.method == 'DELETE') return http.Response('', 204);

        return responderCon()(p);
      });

      // EN UN ACTIVO NO EXISTE: de activo no se vuelve a borrador.
      await abrir(tester, api: api, contrato: Contrato.deJson(unContrato()));

      expect(find.byKey(const Key('contrato-eliminar-borrador')), findsNothing);
      expect(find.byKey(const Key('contrato-registrar-convenio')), findsOneWidget);

      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();

      final leer = await abrir(
        tester,
        api: api,
        contrato: Contrato.deJson(
          unContrato(estatus: 'draft', condicion: 'draft'),
        ),
      );

      // Y EN UN BORRADOR NO HAY CONVENIO: un borrador se corrige.
      expect(find.byKey(const Key('contrato-registrar-convenio')), findsNothing);

      await tester.tap(find.byKey(const Key('contrato-eliminar-borrador')));
      await tester.pumpAndSettle();

      expect(find.textContaining('no se puede deshacer'), findsOneWidget);

      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();

      // LA HOJA SE CIERRA: el contrato que enseñaba ya no existe, y quedarse abierta dejaría
      // botones que operan sobre una fila borrada.
      expect(find.text('El papel'), findsNothing);
      expect(leer(), isTrue);
    });
  });
}

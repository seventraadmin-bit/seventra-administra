// W1-C · RENOVAR EL CONTRATO: «¿hubo ajuste?» y una sola petición.
//
// Lo que se fija aquí, y es lo que ni el modelo ni el repositorio pueden ver:
//
//  1. **la pregunta de verdad decide el camino**: con «no hubo ajuste» el paso de los
//     precios **se salta**, y con «sí» se captura línea por línea;
//  2. 🚫 **el porcentaje es una calculadora, no una propuesta**: nace vacío, y al aplicarlo
//     deja cada línea editable;
//  3. 🚫 **una línea con condición programada bloquea la renovación ENTERA**, no la de su
//     servicio: la petición vuelve a poner el precio de todas las que cobran;
//  4. **la petición lleva TODAS las líneas de TODOS los servicios cubiertos**, cada una con
//     su candado de versión y en la forma en que se cotizó (0066);
//  5. **un rechazo se lee DENTRO y no cuesta la captura**, que es la razón de que el diálogo
//     mande la petición él mismo;
//  6. **la regla de qué condición se renueva** —la vigente, o la última si el término ya
//     pasó— vive en un solo sitio y se prueba sin red.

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
import 'package:riseg_one/features/comercial/web/modelos/condicion_comercial.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/dialogo_de_renovacion_de_contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/renglones_de_renovacion.dart';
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

  const servicioUno = '0193f0aa-0000-7000-8000-000000000001';
  const servicioDos = '0193f0aa-0000-7000-8000-000000000002';

  const lineaGuardias = '0193f0aa-0000-7000-8000-00000000000d';
  const lineaSupervisor = '0193f0aa-0000-7000-8000-00000000000e';
  const lineaRonda = '0193f0aa-0000-7000-8000-00000000000f';

  // =========================================================================
  // Las piezas
  // =========================================================================

  Map<String, dynamic> unaLinea({
    required String id,
    required String nombre,
  }) => {
    'id': id,
    'serviceId': servicioUno,
    'name': nombre,
    'kind': 'personal',
    'status': 'active',
    'updatedAt': '2026-01-10T18:00:00Z',
  };

  /// Una condición. **Por persona** por omisión —15 000.00 × 3— y con [total] se cotiza con
  /// un total mensual, que es la otra forma (0066).
  Map<String, dynamic> unaCondicion({
    required String id,
    required String lineaId,
    String temporalidad = 'current',
    int? unitario = 1500000,
    int? total,
    int version = 0,
    String? inicio = '2026-01-01',
    String? fin,
  }) => {
    'id': id,
    'commercialLineId': lineaId,
    'temporality': temporalidad,
    'startsOn': inicio,
    // ⚠️ **NULO POR OMISIÓN, O SEA «COBRA SIN FECHA DE FIN»**, que es el caso en que la
    // línea sigue cobrando en el periodo nuevo. [D-109] es el contrario, y lo pide.
    'endsOn': fin,
    'kind': 'personal',
    'positionId': '0193f0aa-0000-7000-8000-00000000aaaa',
    'shiftModalityId': '0193f0aa-0000-7000-8000-00000000bbbb',
    'shiftPeriod': null,
    'shiftChangeMinute': null,
    'headcount': 3,
    'pricingMode': total == null ? 'por_persona' : 'total_mensual',
    'unitPriceMinor': total == null ? unitario : null,
    'monthlyTotalMinor': total,
    'monthlyAmountMinor': total ?? (unitario ?? 0) * 3,
    'currency': 'MXN',
    'taxTreatment': 'mas_iva',
    'description': null,
    'observations': null,
    'version': version,
    'schedules': const [],
    'updatedAt': '2026-01-10T18:00:00Z',
  };

  RenglonDeRenovacion unRenglon({
    required String lineaId,
    required String nombre,
    int? unitario = 1500000,
    int? total,
    int version = 0,
    bool conProgramada = false,
    bool sinCondicion = false,
    String? cobraHasta,
  }) => RenglonDeRenovacion(
    linea: LineaComercial.deJson(unaLinea(id: lineaId, nombre: nombre)),
    vigente: sinCondicion
        ? null
        : CondicionComercial.deJson(
            unaCondicion(
              id: 'c-$lineaId',
              lineaId: lineaId,
              unitario: unitario,
              total: total,
              version: version,
              fin: cobraHasta,
            ),
          ),
    tieneProgramada: conProgramada,
  );

  /// El contrato sucesor: **un borrador que cita al anterior**, que es lo único que se puede
  /// renovar.
  Contrato elSucesor() => Contrato.deJson({
    'id': '0193f0a0-0000-7000-8000-0000000000f2',
    'clientId': cliente,
    'code': 'CTR-000002',
    'title': 'Vigilancia intramuros 2027',
    'status': 'draft',
    'temporalCondition': 'draft',
    'signedOn': '2026-12-01',
    'startsOn': '2027-01-01',
    'endsOn': '2027-12-31',
    'effectiveEndDate': '2027-12-31',
    'noticeDate': null,
    'noticeDays': 30,
    'autoRenew': false,
    'terminatedOn': null,
    'terminationReason': null,
    'renewsContractId': '0193f0a0-0000-7000-8000-0000000000f1',
    'renewedByContractId': null,
    'renewedByContractCode': null,
    'notes': null,
    'updatedAt': '2026-12-01T18:00:00Z',
  });

  /// La respuesta de `POST …/renew`, con el contrato ya activo.
  Map<String, dynamic> laRenovacion() => {
    'contract': {
      'id': '0193f0a0-0000-7000-8000-0000000000f2',
      'clientId': cliente,
      'code': 'CTR-000002',
      'title': 'Vigilancia intramuros 2027',
      'status': 'active',
      'temporalCondition': 'upcoming',
      'signedOn': '2026-12-01',
      'startsOn': '2027-01-01',
      'endsOn': '2027-12-31',
      'effectiveEndDate': '2027-12-31',
      'noticeDate': '2027-12-01',
      'noticeDays': 30,
      'autoRenew': false,
      'terminatedOn': null,
      'terminationReason': null,
      'renewsContractId': '0193f0a0-0000-7000-8000-0000000000f1',
      'renewedByContractId': null,
      'renewedByContractCode': null,
      'notes': null,
      'updatedAt': '2026-12-09T18:00:00Z',
    },
    'services': const [],
    'notices': const [],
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

  /// Abre el diálogo y devuelve **una función que lee lo que entregó**.
  ///
  /// ⚠️ **Una función y no el valor**: cuando `abrir` vuelve, el diálogo está **abierto** y
  /// todavía no entregó nada. Devolver el valor devolvería el nulo de ese instante, y la
  /// prueba creería que la renovación nunca se guardó.
  Future<RenovacionDeContrato? Function()> abrir(
    WidgetTester tester, {
    required ApiClientAutenticado api,
    required List<ServicioParaRenovar> servicios,
  }) async {
    // ⚠️ UNA VENTANA ALTA, por lo mismo que en la renovación de un servicio: el menú de un
    // desplegable se dibuja SOBRE su botón, y en una ventana corta el del último renglón cae
    // fuera y el toque **no llega y no se queja**.
    tester.view.physicalSize = const Size(1600, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    RenovacionDeContrato? entregada;

    await tester.pumpWidget(
      MaterialApp(
        // EL TEMA DE VERDAD: los componentes leen los colores de la extensión del tema, y sin
        // él revientan con un «null check on a null value» que no dice nada de la causa.
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: Builder(
            builder: (contexto) => TextButton(
              onPressed: () async {
                entregada = await mostrarRenovacionDeContrato(
                  contexto,
                  repositorio: ContratosRepositorioHttp(api),
                  empresaId: empresa,
                  contrato: elSucesor(),
                  servicios: servicios,
                  guardia: GuardiaDeSalida(),
                  hoy: hoy,
                  folioDelPredecesor: 'CTR-000001',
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

    return () => entregada;
  }

  /// Dos servicios cubiertos: uno con dos líneas por persona y otro con un total mensual.
  List<ServicioParaRenovar> dosServicios({
    bool conProgramada = false,
    bool elSegundoSinLineas = false,
  }) => [
    (
      id: servicioUno,
      codigo: 'SRV-000001',
      nombre: 'Sportium Satélite',
      termino: const DiaDeNegocio(2026, 12, 31),
      renglones: [
        unRenglon(lineaId: lineaGuardias, nombre: 'Guardias intramuros'),
        unRenglon(
          lineaId: lineaSupervisor,
          nombre: 'Supervisor',
          unitario: 2000000,
          version: 2,
          conProgramada: conProgramada,
        ),
      ],
    ),
    (
      id: servicioDos,
      codigo: 'SRV-000002',
      nombre: 'Sportium Coapa',
      termino: const DiaDeNegocio(2026, 12, 31),
      renglones: [
        if (elSegundoSinLineas)
          unRenglon(lineaId: lineaRonda, nombre: 'Rondín', sinCondicion: true)
        else
          unRenglon(
            lineaId: lineaRonda,
            nombre: 'Rondín',
            total: 800000,
            version: 1,
          ),
      ],
    ),
  ];

  Future<void> contestar(WidgetTester tester, {required bool huboAjuste}) async {
    await tester.tap(
      find.byKey(
        Key(
          huboAjuste
              ? 'renovacion-contrato-con-ajuste'
              : 'renovacion-contrato-sin-ajuste',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('renovacion-contrato-siguiente')));
    await tester.pumpAndSettle();
  }

  /// ⚠️ **Se toca el `DropdownButtonFormField` y no el contenedor**, y antes se asegura que
  /// esté a la vista: `RisegSelect` envuelve el campo con su etiqueta encima, así que tocar
  /// el centro del conjunto cae en la etiqueta y no abre nada — sin fallar.
  Future<void> decidir(
    WidgetTester tester,
    String lineaId,
    DecisionDeRenovacion cual,
  ) async {
    final desplegable = find.descendant(
      of: find.byKey(Key('renovacion-contrato-decision-$lineaId')),
      matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField),
    );

    await tester.ensureVisible(desplegable);
    await tester.pumpAndSettle();
    await tester.tap(desplegable);
    await tester.pumpAndSettle();

    await tester.tap(find.text(cual.enPantalla).last);
    await tester.pumpAndSettle();
  }

  String precioEnPantalla(WidgetTester tester, String lineaId) => tester
      .widget<TextFormField>(
        find.descendant(
          of: find.byKey(Key('renovacion-contrato-precio-$lineaId')),
          matching: find.byType(TextFormField),
        ),
      )
      .controller!
      .text;

  // =========================================================================
  // La regla pura: de qué condición parte cada línea
  // =========================================================================

  group('de qué condición parte cada línea', () {
    test('la vigente manda, y una futura marca que estorba', () {
      final renglon = renglonDeRenovacionDeUnHistorial(
        LineaComercial.deJson(unaLinea(id: lineaGuardias, nombre: 'Guardias')),
        [
          CondicionComercial.deJson(
            unaCondicion(
              id: 'vieja',
              lineaId: lineaGuardias,
              temporalidad: 'past',
              inicio: '2025-01-01',
            ),
          ),
          CondicionComercial.deJson(
            unaCondicion(id: 'hoy', lineaId: lineaGuardias),
          ),
          CondicionComercial.deJson(
            unaCondicion(
              id: 'futura',
              lineaId: lineaGuardias,
              temporalidad: 'future',
              inicio: '2027-06-01',
            ),
          ),
        ],
        ultimaComoReferencia: false,
      );

      expect(renglon.vigente!.id, 'hoy');
      expect(renglon.tieneProgramada, isTrue);

      // 🚫 CON UNA PROGRAMADA NO SE PUEDE RENOVAR: una línea no puede tener dos precios
      // futuros a la vez.
      expect(renglon.sePuedeRenovar, isFalse);
    });

    test('con el término pasado se parte de LA MÁS RECIENTE, no de la primera', () {
      // ⚠️ EL ORDEN DE LA LISTA NO DECIDE: la ruta promete un orden, pero depender de él
      // haría que un cambio eligiera la condición equivocada sin que nada fallara.
      final renglon = renglonDeRenovacionDeUnHistorial(
        LineaComercial.deJson(unaLinea(id: lineaGuardias, nombre: 'Guardias')),
        [
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-de-2024',
              lineaId: lineaGuardias,
              temporalidad: 'past',
              inicio: '2024-01-01',
            ),
          ),
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-ultima',
              lineaId: lineaGuardias,
              temporalidad: 'past',
              inicio: '2026-06-01',
            ),
          ),
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-de-2025',
              lineaId: lineaGuardias,
              temporalidad: 'past',
              inicio: '2025-01-01',
            ),
          ),
        ],
        ultimaComoReferencia: true,
      );

      expect(renglon.vigente!.id, 'la-ultima');
    });

    test('sin ninguna condición no hay precio que renovar', () {
      final renglon = renglonDeRenovacionDeUnHistorial(
        LineaComercial.deJson(unaLinea(id: lineaGuardias, nombre: 'Guardias')),
        const [],
        ultimaComoReferencia: false,
      );

      expect(renglon.vigente, isNull);
      expect(renglon.sePuedeRenovar, isFalse);
    });

    // =======================================================================
    // H10 · LA REFERENCIA ES EL ÚLTIMO DÍA DEL PERIODO QUE SE CIERRA
    // =======================================================================
    //
    // 🚫 **EL CASO QUE EL DUEÑO MIDIÓ EN PANTALLA el 10-dic-2026**: CTR-000006 terminó el
    // **30-nov**, CTR-000007 arranca el **1-dic**, y la renovación se captura el **10-dic**.
    // GUARDIAS cobró hasta el 30-nov, así que **ninguna condición estaba vigente hoy** y el
    // diálogo decía «0 servicios cubiertos cobran, con 0 líneas»: ni precio ni baja. Es el
    // caso normal de una renovación **firmada tarde**.

    test('la condición del ÚLTIMO DÍA del periodo viejo es la referencia (H10)', () {
      final renglon = renglonDeRenovacionDeUnHistorial(
        LineaComercial.deJson(unaLinea(id: lineaGuardias, nombre: 'Guardias')),
        [
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-que-cobraba-hasta-el-30-nov',
              lineaId: lineaGuardias,
              // ⚠️ `past` Y NO `current`: el 10-dic esta condición ya es historia, que es
              // exactamente por lo que la pantalla no la encontraba.
              temporalidad: 'past',
              inicio: '2026-01-01',
              fin: '2026-11-30',
            ),
          ),
        ],
        ultimaComoReferencia: false,
        diaDelCierre: const DiaDeNegocio(2026, 11, 30),
      );

      expect(renglon.vigente!.id, 'la-que-cobraba-hasta-el-30-nov');
      expect(renglon.sePuedeRenovar, isTrue);
    });

    test('sin el día del cierre, la misma línea NO tiene referencia', () {
      // 🔑 **LA FALSIFICACIÓN DEL ARREGLO**: con la pregunta vieja —sólo «la que cobra
      // hoy»— esta línea no aparece. Si esto dejara de ser cierto, la prueba de arriba
      // pasaría por otra razón.
      final renglon = renglonDeRenovacionDeUnHistorial(
        LineaComercial.deJson(unaLinea(id: lineaGuardias, nombre: 'Guardias')),
        [
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-que-cobraba-hasta-el-30-nov',
              lineaId: lineaGuardias,
              temporalidad: 'past',
              inicio: '2026-01-01',
              fin: '2026-11-30',
            ),
          ),
        ],
        ultimaComoReferencia: false,
      );

      expect(renglon.vigente, isNull);
      expect(renglon.sePuedeRenovar, isFalse);
    });

    test('el día del cierre MANDA sobre hoy cuando las dos contestan', () {
      // Lo que se renueva es el periodo que se cierra, no el día en que alguien abrió la
      // pantalla. Con una condición abierta las dos preguntas dan la misma, así que para
      // medir el orden hacen falta dos condiciones distintas.
      final renglon = renglonDeRenovacionDeUnHistorial(
        LineaComercial.deJson(unaLinea(id: lineaGuardias, nombre: 'Guardias')),
        [
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-de-hoy',
              lineaId: lineaGuardias,
              inicio: '2026-12-01',
            ),
          ),
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-del-cierre',
              lineaId: lineaGuardias,
              temporalidad: 'past',
              inicio: '2026-01-01',
              fin: '2026-11-30',
            ),
          ),
        ],
        ultimaComoReferencia: false,
        diaDelCierre: const DiaDeNegocio(2026, 11, 30),
      );

      expect(renglon.vigente!.id, 'la-del-cierre');
    });

    test('si NADIE cobraba ese día, se cae a la que cobra hoy', () {
      // ⚠️ **LA SEGUNDA PREGUNTA, y no sobra:** una línea que cobra hoy y **termina antes**
      // del periodo nuevo sigue teniendo que decidirse ([D-109]). Sin esta mitad
      // desaparecería de la pantalla y el servidor la pediría nombrándola.
      final renglon = renglonDeRenovacionDeUnHistorial(
        LineaComercial.deJson(unaLinea(id: lineaSupervisor, nombre: 'Supervisor')),
        [
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-de-hoy',
              lineaId: lineaSupervisor,
              inicio: '2026-01-01',
              fin: '2026-12-15',
            ),
          ),
        ],
        ultimaComoReferencia: false,
        diaDelCierre: const DiaDeNegocio(2026, 12, 31),
      );

      expect(renglon.vigente!.id, 'la-de-hoy');
    });

    test('🚫 NO se cae a «la última» cuando el servicio sigue vivo', () {
      // 🚫 **LA TERCERA PREGUNTA NO SE ENSANCHA.** Una condición que murió en junio es un
      // **404 del servidor** —«no tiene ninguna condición de la que partir»—, así que
      // ofrecerla sería prometer lo que la petición va a rechazar.
      final renglon = renglonDeRenovacionDeUnHistorial(
        LineaComercial.deJson(unaLinea(id: lineaRonda, nombre: 'Rondines')),
        [
          CondicionComercial.deJson(
            unaCondicion(
              id: 'la-de-junio',
              lineaId: lineaRonda,
              temporalidad: 'past',
              inicio: '2026-01-01',
              fin: '2026-06-30',
            ),
          ),
        ],
        ultimaComoReferencia: false,
        diaDelCierre: const DiaDeNegocio(2026, 12, 31),
      );

      expect(renglon.vigente, isNull);
    });

    test('cobrabaEl es el intervalo cerrado, con sus dos bordes', () {
      // LA MISMA PREGUNTA QUE `LineasQueCobranAsync` EN EL MOTOR, con los dos días que más
      // se equivocan: el primero y el último cuentan.
      final cerrada = CondicionComercial.deJson(
        unaCondicion(
          id: 'c',
          lineaId: lineaGuardias,
          inicio: '2026-11-01',
          fin: '2026-11-30',
        ),
      );

      expect(cobrabaEl(cerrada, const DiaDeNegocio(2026, 11, 1)), isTrue);
      expect(cobrabaEl(cerrada, const DiaDeNegocio(2026, 11, 30)), isTrue);
      expect(cobrabaEl(cerrada, const DiaDeNegocio(2026, 10, 31)), isFalse);
      expect(cobrabaEl(cerrada, const DiaDeNegocio(2026, 12, 1)), isFalse);

      // UNA ABIERTA NO TIENE BORDE DERECHO: cobra ese día y todos los siguientes.
      final abierta = CondicionComercial.deJson(
        unaCondicion(id: 'a', lineaId: lineaGuardias, inicio: '2026-11-01'),
      );

      expect(cobrabaEl(abierta, const DiaDeNegocio(2030, 1, 1)), isTrue);

      // ⚠️ SIN INICIO NO SE PUEDE SITUAR, así que no cobraba: dar por bueno que sí elegiría
      // una referencia inventada.
      final sinInicio = CondicionComercial.deJson(
        unaCondicion(id: 's', lineaId: lineaGuardias, inicio: null),
      );

      expect(cobrabaEl(sinInicio, const DiaDeNegocio(2026, 11, 30)), isFalse);
    });

    test('«el término ya pasó» es ayer, no hoy', () {
      // 🔑 EL DÍA DEL TÉRMINO EL SERVICIO SÍ OPERA, así que ese día todavía cobra: adelantar
      // la frontera un día tomaría la última condición cuando aún hay una vigente.
      expect(elTerminoYaPaso(null, hoy), isFalse);
      expect(elTerminoYaPaso(hoy, hoy), isFalse);
      expect(elTerminoYaPaso(const DiaDeNegocio(2026, 12, 10), hoy), isFalse);
      expect(elTerminoYaPaso(const DiaDeNegocio(2026, 12, 8), hoy), isTrue);
    });
  });

  // =========================================================================
  // La pregunta
  // =========================================================================

  group('«¿hubo ajuste?»', () {
    testWidgets('nace sin contestar, y sin contestarla no se puede avanzar', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: dosServicios());

      expect(find.text('No hubo ajuste'), findsOneWidget);
      expect(find.text('Sí, hubo ajuste'), findsOneWidget);

      // 🚫 LA PREGUNTA ES EL ACTO: dar por contestada una de las dos se la saltaría.
      final siguiente = tester.widget<FilledButton>(
        find.byKey(const Key('renovacion-contrato-siguiente')),
      );

      expect(siguiente.onPressed, isNull);
    });

    testWidgets('dice qué contrato se activa y a cuál acorta', (tester) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: dosServicios());

      // 🚫 LO QUE LE PASA AL ANTERIOR SE DICE: se acorta con un convenio, no se termina.
      expect(
        find.textContaining('CTR-000002 entra en vigor'),
        findsOneWidget,
      );
      expect(find.textContaining('acorta CTR-000001'), findsOneWidget);
    });

    testWidgets('con «no hubo ajuste» el paso de los precios SE SALTA', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: dosServicios());
      await contestar(tester, huboAjuste: false);

      // DEL PRIMER PASO AL RESUMEN: la mayoría de las renovaciones no cambian una cifra, y
      // hacer pasar por tres campos prellenados es el camino más corto a que nadie los lea.
      expect(find.textContaining('qué va a pasar'), findsOneWidget);
      expect(
        find.byKey(const Key('renovacion-contrato-porcentaje')),
        findsNothing,
      );
      expect(
        find.textContaining('con el mismo precio que tienen hoy'),
        findsOneWidget,
      );
    });

    testWidgets('el porcentaje nace VACÍO y al aplicarlo rellena todas las líneas', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: dosServicios());
      await contestar(tester, huboAjuste: true);

      // 🚫 NINGÚN AUMENTO PRECARGADO: que RISEG suba las tarifas en enero es una costumbre
      // de RISEG, no una regla del producto.
      final campo = tester.widget<TextFormField>(
        find.descendant(
          of: find.byKey(const Key('renovacion-contrato-porcentaje')),
          matching: find.byType(TextFormField),
        ),
      );

      expect(campo.controller!.text, isEmpty);

      // Y POR OMISIÓN NINGUNA LÍNEA PIDE PRECIO: la salida de por omisión es «mismo precio».
      expect(
        find.byKey(const Key('renovacion-contrato-precio-$lineaGuardias')),
        findsNothing,
      );

      await tester.enterText(
        find.byKey(const Key('renovacion-contrato-porcentaje')),
        '10',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('renovacion-contrato-aplicar-porcentaje')),
      );
      await tester.pumpAndSettle();

      // LAS TRES LÍNEAS DE LOS DOS SERVICIOS: 15 000 → 16 500, 20 000 → 22 000, y el total
      // mensual de 8 000 → 8 800.
      expect(precioEnPantalla(tester, lineaGuardias), '16500');
      expect(precioEnPantalla(tester, lineaSupervisor), '22000');
      expect(precioEnPantalla(tester, lineaRonda), '8800');
    });
  });

  // =========================================================================
  // Lo que se manda
  // =========================================================================

  group('la petición', () {
    testWidgets('lleva TODAS las líneas de TODOS los servicios, con su versión', (
      tester,
    ) async {
      Map<String, dynamic>? cuerpo;

      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/renew')) {
          cuerpo = jsonDecode((p as http.Request).body) as Map<String, dynamic>;

          return http.Response(jsonEncode(laRenovacion()), 200);
        }

        return http.Response('{}', 404);
      });

      final leer = await abrir(tester, api: api, servicios: dosServicios());

      await contestar(tester, huboAjuste: false);
      await tester.tap(find.byKey(const Key('renovacion-contrato-confirmar')));
      await tester.pumpAndSettle();

      // ENTREGÓ LA RENOVACIÓN, que es lo que la sección necesita para recargar y para decir
      // qué pasó.
      expect(leer()!.contrato.codigo, 'CTR-000002');
      expect(leer()!.contrato.estatus, EstatusDeContrato.activo);

      final servicios = cuerpo!['services'] as List;
      expect(servicios, hasLength(2));

      final precios =
          (servicios.first as Map<String, dynamic>)['prices'] as List;

      // 🚫 «SIN CAMBIO» NO ES «NO LA TOQUES»: las dos líneas viajan, con el importe que ya
      // tenían, porque el periodo nuevo no hereda nada.
      expect(precios, hasLength(2));
      expect(
        (precios.first as Map<String, dynamic>)['unitPriceMinor'],
        1500000,
      );

      // EL CANDADO DE VERSIÓN ES POR LÍNEA, no uno global.
      expect((precios.last as Map<String, dynamic>)['expectedVersion'], 2);

      // ⚠️ EL PRECIO VIAJA EN LA FORMA EN QUE SE COTIZÓ (0066): el tercero es un total
      // mensual, así que va como total y NO como unitario.
      final tercero =
          ((servicios.last as Map<String, dynamic>)['prices'] as List).first
              as Map<String, dynamic>;

      expect(tercero['monthlyTotalMinor'], 800000);
      expect(tercero.containsKey('unitPriceMinor'), isFalse);
    });

    testWidgets('una baja viaja SIN precio y con su bandera', (tester) async {
      Map<String, dynamic>? cuerpo;

      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/renew')) {
          cuerpo = jsonDecode((p as http.Request).body) as Map<String, dynamic>;

          return http.Response(jsonEncode(laRenovacion()), 200);
        }

        return http.Response('{}', 404);
      });

      await abrir(tester, api: api, servicios: dosServicios());
      await contestar(tester, huboAjuste: true);
      await decidir(tester, lineaSupervisor, DecisionDeRenovacion.darDeBaja);

      await tester.tap(find.byKey(const Key('renovacion-contrato-siguiente')));
      await tester.pumpAndSettle();

      // EL RESUMEN LA NOMBRA CON SU SERVICIO: sin él, dos líneas con el mismo nombre en dos
      // servicios serían la misma frase.
      expect(
        find.textContaining('Sportium Satélite · Supervisor: se da de baja'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('renovacion-contrato-confirmar')));
      await tester.pumpAndSettle();

      final precios =
          ((cuerpo!['services'] as List).first as Map<String, dynamic>)['prices']
              as List;
      final baja = precios.last as Map<String, dynamic>;

      expect(baja['terminate'], isTrue);

      // 🚫 SIN PRECIO: no hay condición nueva, y un cero se leería como «gratis».
      expect(baja.containsKey('unitPriceMinor'), isFalse);
      expect(baja.containsKey('monthlyTotalMinor'), isFalse);
    });

    testWidgets('un rechazo se lee DENTRO y no cuesta la captura', (
      tester,
    ) async {
      // 🔑 ES LA RAZÓN DE QUE EL DIÁLOGO MANDE LA PETICIÓN ÉL MISMO: son N servicios con sus
      // líneas decididas, y cerrar para enseñar el aviso tiraría todo el trabajo.
      final api = await apiQueResponde((p) {
        if (p.url.path.endsWith('/renew')) {
          return http.Response(
            jsonEncode({
              'code': 'termino_posterior_al_contrato',
              'message':
                  'El servicio «Sportium Coapa» esta renovado hasta el 30/jun/2028, '
                  'despues del fin del contrato CTR-000002.',
            }),
            409,
          );
        }

        return http.Response('{}', 404);
      });

      final leer = await abrir(tester, api: api, servicios: dosServicios());

      await contestar(tester, huboAjuste: true);

      await tester.enterText(
        find.byKey(const Key('renovacion-contrato-porcentaje')),
        '7',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('renovacion-contrato-aplicar-porcentaje')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('renovacion-contrato-siguiente')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('renovacion-contrato-confirmar')));
      await tester.pumpAndSettle();

      // EL DIÁLOGO SIGUE ABIERTO, con el mensaje del rechazo dentro.
      expect(
        find.textContaining('despues del fin del contrato'),
        findsOneWidget,
      );
      expect(leer(), isNull);

      // Y LA CAPTURA SIGUE PUESTA: se vuelve atrás y el precio tecleado está ahí.
      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();

      expect(precioEnPantalla(tester, lineaGuardias), '16050');
    });
  });

  // =========================================================================
  // Lo que bloquea
  // =========================================================================

  group('lo que impide renovar se dice antes de guardar', () {
    testWidgets('una condición programada bloquea la renovación ENTERA', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(
        tester,
        api: api,
        servicios: dosServicios(conProgramada: true),
      );

      // 🚫 NO ES SÓLO LA DE SU SERVICIO: la petición vuelve a poner el precio de todas las
      // líneas que cobran, de todos los servicios que cubre.
      expect(
        find.textContaining('no puede tener dos precios futuros'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sportium Satélite · Supervisor'),
        findsOneWidget,
      );
    });

    testWidgets('sin ninguna línea que cobre manda a «Activar»', (tester) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(
        tester,
        api: api,
        servicios: [
          (
            id: servicioDos,
            codigo: 'SRV-000002',
            nombre: 'Sportium Coapa',
            termino: null,
            renglones: [
              unRenglon(
                lineaId: lineaRonda,
                nombre: 'Rondín',
                sinCondicion: true,
              ),
            ],
          ),
        ],
      );

      // 🚫 SE DICE ANTES DE MANDARLO: una renovación sin un solo precio no renueva nada, y
      // el camino bueno es activarlo, que es otra acción con su propio botón.
      expect(find.textContaining('Actívalo desde «Activar»'), findsOneWidget);

      await tester.tap(find.byKey(const Key('renovacion-contrato-sin-ajuste')));
      await tester.pumpAndSettle();

      // 🚫 **Y «SIGUIENTE» SE APAGA CON ÉL** (H10, ronda del dueño del 10-dic-2026): antes
      // el texto rojo decía «actívalo desde Activar» **y el botón se habilitaba igual**, así
      // que el camino seguía abierto dos pantallas más hasta un «Renovar» apagado. Esto se
      // arregla **fuera** del diálogo, así que avanzar no puede hacer nada por ello.
      final siguiente = tester.widget<FilledButton>(
        find.byKey(const Key('renovacion-contrato-siguiente')),
      );

      expect(siguiente.onPressed, isNull);

      // DESHABILITADO Y NO ESCONDIDO: el botón sigue a la vista, con su razón al lado.
      expect(find.text('Siguiente'), findsOneWidget);
    });

    testWidgets('un servicio cubierto que no cobra nada se NOMBRA en el resumen', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(
        tester,
        api: api,
        servicios: dosServicios(elSegundoSinLineas: true),
      );

      await contestar(tester, huboAjuste: false);

      // 🚫 UNA AUSENCIA QUE NO SE EXPLICA es la que acaba en una llamada preguntando por qué
      // no se cobró.
      expect(
        find.textContaining(
          'SRV-000002 · Sportium Coapa: no tiene ninguna línea que cobre',
        ),
        findsOneWidget,
      );
    });
  });

  // =========================================================================
  // [D-109] · LAS LÍNEAS QUE NO SIGUEN COBRANDO
  // =========================================================================
  //
  // El contrato sucesor arranca el **1-ene-2027**, así que una condición que cobra hasta el
  // **31-dic-2026** NO sigue cobrando en el periodo nuevo. Antes de esto no se enseñaba en
  // ninguna parte: el contrato nuevo arrancaba sin ella **sin que nadie lo decidiera**.
  //
  // 🔑 **Y el caso del dueño es el que lo vuelve obligatorio**: sus aumentos entran en
  // enero, así que si las condiciones de un contrato terminan el 31-dic, al renovar
  // **todas** caen en «no siguen».
  group('[D-109] las líneas que no siguen cobrando', () {
    /// Un servicio cuyas DOS líneas dejan de cobrar el 31-dic-2026, el día antes de que
    /// arranque el contrato nuevo.
    List<ServicioParaRenovar> queNoSiguen() => [
      (
        id: servicioUno,
        codigo: 'SRV-000001',
        nombre: 'Sportium Satélite',
        termino: const DiaDeNegocio(2026, 12, 31),
        renglones: [
          unRenglon(
            lineaId: lineaGuardias,
            nombre: 'Guardias intramuros',
            cobraHasta: '2026-12-31',
          ),
          unRenglon(
            lineaId: lineaSupervisor,
            nombre: 'Supervisor',
            unitario: 2000000,
            version: 2,
            cobraHasta: '2026-12-31',
          ),
        ],
      ),
    ];

    Key laPregunta(String lineaId) => Key('renovacion-contrato-entra-$lineaId');

    /// Contesta si una línea **entra o no** en la renovación.
    ///
    /// ⚠️ **Se toca el `DropdownButtonFormField`**, por lo mismo que en [decidir]: tocar el
    /// conjunto cae en la etiqueta de arriba y no abre nada, sin fallar.
    Future<void> contestarSiEntra(
      WidgetTester tester,
      String lineaId, {
      required bool entra,
    }) async {
      final desplegable = find.descendant(
        of: find.byKey(laPregunta(lineaId)),
        matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField),
      );

      await tester.ensureVisible(desplegable);
      await tester.pumpAndSettle();
      await tester.tap(desplegable);
      await tester.pumpAndSettle();

      await tester
          .tap(
            find
                .text(
                  entra ? 'Sí entra en la renovación' : 'No entra: baja al término',
                )
                .last,
          )
          .then((_) => tester.pumpAndSettle());
    }

    testWidgets('se enseñan ABAJO DE LA PREGUNTA, con su fecha y SIN contestar', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: queNoSiguen());

      // 🔑 **ABAJO DE LA PREGUNTA Y NO EN EL PASO DE LOS PRECIOS**, que es la mitad que
      // importa: con «no hubo ajuste» ese paso se salta, así que puestas allí no se verían
      // nunca y el defecto seguiría igual con otra forma.
      expect(find.byKey(laPregunta(lineaGuardias)), findsOneWidget);
      expect(find.byKey(laPregunta(lineaSupervisor)), findsOneWidget);

      expect(
        find.textContaining('2 líneas dejan de cobrar antes de que empiece'),
        findsOneWidget,
      );

      // 🚫 **NINGUNA NACE CONTESTADA** —decisión del dueño del 10-dic-2026—: el hueco dice
      // que falta, en vez de traer «no entra» de fábrica.
      expect(find.text('Falta contestar'), findsNWidgets(2));

      // CADA UNA DICE HASTA CUÁNDO COBRA Y CUÁNTO: sin eso, contestar sería firmar a ciegas.
      expect(
        find.textContaining('Cobra hasta el 31/dic/2026'),
        findsNWidgets(2),
      );
    });

    testWidgets('mientras falte una respuesta, «Renovar» NO se puede pulsar y las nombra', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: queNoSiguen());

      // Se contesta UNA de las dos: la otra sigue faltando.
      await contestarSiEntra(tester, lineaGuardias, entra: false);

      await contestar(tester, huboAjuste: false);

      final confirmar = tester.widget<FilledButton>(
        find.byKey(const Key('renovacion-contrato-confirmar')),
      );

      // DESHABILITADO Y NO ESCONDIDO: quien llegó hasta aquí tiene que ver el botón y leer
      // por qué no puede pulsarlo.
      expect(confirmar.onPressed, isNull);

      // 🔑 **Y DICE CUÁLES FALTAN, con su servicio y su línea**: «falta algo» sin nombrarlo
      // obliga a recorrer la pantalla buscando el hueco.
      expect(
        find.textContaining('Falta decir si estas líneas entran en la renovación'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sportium Satélite · Supervisor'),
        findsOneWidget,
      );
    });

    testWidgets('🚫 una respuesta que falta NO apaga «Siguiente»', (tester) async {
      // 🔑 **LA DISTINCIÓN ENTRE LOS DOS IMPEDIMENTOS, y la pidió H10 sin nombrarla:** lo
      // que **no se arregla desde aquí** cierra la puerta en el primer paso —«actívalo desde
      // Activar»—, y lo que **sí se contesta aquí** bloquea **«Renovar»**, que es lo que el
      // dueño decidió el 10-dic-2026. Apagar «Siguiente» por una respuesta que falta habría
      // sido arreglar un defecto rompiendo una decisión.
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: queNoSiguen());

      await tester.tap(find.byKey(const Key('renovacion-contrato-sin-ajuste')));
      await tester.pumpAndSettle();

      final siguiente = tester.widget<FilledButton>(
        find.byKey(const Key('renovacion-contrato-siguiente')),
      );

      expect(siguiente.onPressed, isNotNull);
    });

    testWidgets('con «No entra» en las dos, la petición las manda DE BAJA y no las omite', (
      tester,
    ) async {
      final cuerpos = <String>[];

      final api = await apiQueResponde((p) {
        if (p.method == 'POST' && p.url.path.endsWith('/renew')) {
          cuerpos.add((p as http.Request).body);
          return http.Response(jsonEncode(laRenovacion()), 200);
        }

        return http.Response('{}', 404);
      });

      await abrir(tester, api: api, servicios: queNoSiguen());

      await contestarSiEntra(tester, lineaGuardias, entra: false);
      await contestarSiEntra(tester, lineaSupervisor, entra: false);

      await contestar(tester, huboAjuste: false);

      await tester.tap(find.byKey(const Key('renovacion-contrato-confirmar')));
      await tester.pumpAndSettle();

      final enviado = jsonDecode(cuerpos.single) as Map<String, dynamic>;
      final servicios = enviado['services'] as List<dynamic>;
      final precios =
          (servicios.single as Map<String, dynamic>)['prices'] as List<dynamic>;

      // 🚫 **LAS DOS VIAJAN**, y ésa es la mitad que el motor exige: una línea que cobra hoy
      // y no viene en la petición responde 400 nombrándola.
      expect(precios, hasLength(2));

      for (final p in precios.cast<Map<String, dynamic>>()) {
        // Y VIAJAN COMO BAJA AL TÉRMINO, que es una DECISIÓN y no una omisión: el motor
        // retira la línea y **no alarga** su condición, porque ya terminaba antes.
        expect(p['terminate'], isTrue);

        // ⚠️ **EL PRECIO NO VIAJA CON LA BAJA**, y la clave no está puesta en nulo: no
        // está. Un cero o un nulo se leerían como «gratis» en vez de «no hay condición».
        expect(p.containsKey('unitPriceMinor'), isFalse);
        expect(p.containsKey('monthlyTotalMinor'), isFalse);
      }
    });

    testWidgets('marcada, PIDE SU PRECIO como las demás y lo manda', (
      tester,
    ) async {
      final cuerpos = <String>[];

      final api = await apiQueResponde((p) {
        if (p.method == 'POST' && p.url.path.endsWith('/renew')) {
          cuerpos.add((p as http.Request).body);
          return http.Response(jsonEncode(laRenovacion()), 200);
        }

        return http.Response('{}', 404);
      });

      await abrir(tester, api: api, servicios: queNoSiguen());

      await contestarSiEntra(tester, lineaGuardias, entra: true);
      await contestarSiEntra(tester, lineaSupervisor, entra: false);

      await contestar(tester, huboAjuste: true);

      // ENTRA EN LA CAPTURA, y dice por qué está ahí si su condición ya había terminado.
      expect(
        find.textContaining('Entra en la renovación: cobraba hasta el 31/dic/2026.'),
        findsOneWidget,
      );

      await decidir(tester, lineaGuardias, DecisionDeRenovacion.precioNuevo);
      await tester.enterText(
        find.byKey(const Key('renovacion-contrato-precio-$lineaGuardias')),
        '1800.00',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('renovacion-contrato-siguiente')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('renovacion-contrato-confirmar')));
      await tester.pumpAndSettle();

      final enviado = jsonDecode(cuerpos.single) as Map<String, dynamic>;
      final precios =
          ((enviado['services'] as List<dynamic>).single
                  as Map<String, dynamic>)['prices']
              as List<dynamic>;

      final marcada = precios.cast<Map<String, dynamic>>().firstWhere(
        (p) => p['lineId'] == lineaGuardias,
      );

      // `terminate` SÓLO VIAJA CUANDO ES BAJA, así que aquí **no está**.
      expect(marcada.containsKey('terminate'), isFalse);
      expect(marcada['unitPriceMinor'], 180000);

      // Y LA QUE SE CONTESTÓ «NO ENTRA» SIGUE YÉNDOSE DE BAJA: una respuesta no arrastra a
      // la otra línea.
      final laOtra = precios.cast<Map<String, dynamic>>().firstWhere(
        (p) => p['lineId'] == lineaSupervisor,
      );

      expect(laOtra['terminate'], isTrue);
    });

    testWidgets('a una que entró NO se le ofrece «dar de baja» en el desplegable', (
      tester,
    ) async {
      // 🚫 **Contestar «No entra» ES darla de baja**, y dos controles para la misma decisión
      // son dos sitios donde puede quedar dicha al revés.
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: queNoSiguen());

      await contestarSiEntra(tester, lineaGuardias, entra: true);
      await contestarSiEntra(tester, lineaSupervisor, entra: false);

      await contestar(tester, huboAjuste: true);

      final desplegable = find.descendant(
        of: find.byKey(
          const Key('renovacion-contrato-decision-$lineaGuardias'),
        ),
        matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField),
      );

      await tester.ensureVisible(desplegable);
      await tester.pumpAndSettle();
      await tester.tap(desplegable);
      await tester.pumpAndSettle();

      expect(
        find.text(DecisionDeRenovacion.darDeBaja.enPantalla),
        findsNothing,
      );

      // Y LAS DOS QUE SÍ: mismo precio y precio nuevo.
      expect(find.text(DecisionDeRenovacion.mismoPrecio.enPantalla), findsWidgets);
      expect(find.text(DecisionDeRenovacion.precioNuevo.enPantalla), findsWidgets);
    });

    testWidgets('con TODAS en «No entra» lo dice: no pone ningún precio', (
      tester,
    ) async {
      // ⚠️ **ES EL CASO QUE EL DUEÑO NOMBRÓ:** la pantalla funcionaría y no haría nada. No
      // se bloquea —retirar las líneas y acortar el anterior es legítimo—, pero no puede
      // ser invisible.
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: queNoSiguen());

      // 🔑 **CON RESPUESTAS A MEDIAS ESTE AVISO CALLA**, y lo que se dice es que falta
      // contestar: con las dos cosas a la vez, la pantalla pediría dos cosas distintas.
      expect(
        find.textContaining('esta renovación no pone ningún precio nuevo'),
        findsNothing,
      );

      await contestarSiEntra(tester, lineaGuardias, entra: false);
      await contestarSiEntra(tester, lineaSupervisor, entra: false);

      expect(
        find.textContaining('esta renovación no pone ningún precio nuevo'),
        findsOneWidget,
      );

      // Y AL CONTESTAR «SÍ ENTRA» EN UNA, EL AVISO SE VA: ya hay un precio que poner.
      await contestarSiEntra(tester, lineaGuardias, entra: true);

      expect(
        find.textContaining('esta renovación no pone ningún precio nuevo'),
        findsNothing,
      );
    });

    testWidgets('el resumen distingue las DOS bajas, porque no son lo mismo', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      // Un servicio con una línea que sigue cobrando y otra que no.
      await abrir(
        tester,
        api: api,
        servicios: [
          (
            id: servicioUno,
            codigo: 'SRV-000001',
            nombre: 'Sportium Satélite',
            termino: const DiaDeNegocio(2026, 12, 31),
            renglones: [
              unRenglon(lineaId: lineaGuardias, nombre: 'Guardias intramuros'),
              unRenglon(
                lineaId: lineaSupervisor,
                nombre: 'Supervisor',
                unitario: 2000000,
                version: 2,
                cobraHasta: '2026-12-31',
              ),
            ],
          ),
        ],
      );

      // LA QUE NO SIGUE, contestada «No entra».
      await contestarSiEntra(tester, lineaSupervisor, entra: false);

      await contestar(tester, huboAjuste: true);

      // LA QUE SIGUE, dada de baja a mano.
      await decidir(tester, lineaGuardias, DecisionDeRenovacion.darDeBaja);

      await tester.tap(find.byKey(const Key('renovacion-contrato-siguiente')));
      await tester.pumpAndSettle();

      // 🚫 **DOS FRASES, PORQUE NO LE PASA LO MISMO A LA CONDICIÓN:** la elegida se cierra
      // el día anterior al periodo nuevo; la que no entró se queda con su propio término.
      expect(
        find.textContaining(
          'Guardias intramuros: se da de baja con el periodo nuevo',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Supervisor: no entra en la renovación. Cobra hasta el 31/dic/2026',
        ),
        findsOneWidget,
      );
    });

    testWidgets('contestar «No entra» OLVIDA el precio que se le había puesto', (
      tester,
    ) async {
      final api = await apiQueResponde((p) => http.Response('{}', 500));

      await abrir(tester, api: api, servicios: queNoSiguen());

      await contestarSiEntra(tester, lineaGuardias, entra: true);
      await contestarSiEntra(tester, lineaSupervisor, entra: false);

      await contestar(tester, huboAjuste: true);

      await decidir(tester, lineaGuardias, DecisionDeRenovacion.precioNuevo);
      await tester.enterText(
        find.byKey(const Key('renovacion-contrato-precio-$lineaGuardias')),
        '9999.00',
      );
      await tester.pumpAndSettle();

      // Atrás, contestar «No entra» y volver a «Sí entra»: lo decidido sobre ella se
      // olvida, porque la decisión que vale es la última que se tomó viéndola.
      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();

      await contestarSiEntra(tester, lineaGuardias, entra: false);
      await contestarSiEntra(tester, lineaGuardias, entra: true);

      await tester.tap(find.byKey(const Key('renovacion-contrato-siguiente')));
      await tester.pumpAndSettle();

      // SE OLVIDA LA DECISIÓN Y EL PRECIO: vuelve a «Mismo precio», así que el campo ni
      // aparece. Dejar el 9 999 escrito lo reviviría si alguien volviera a decir «sí» sin
      // mirar.
      expect(
        find.byKey(const Key('renovacion-contrato-precio-$lineaGuardias')),
        findsNothing,
      );

      // Y AL PEDIR PRECIO OTRA VEZ, NACE CON EL DE HOY y no con el que se tecleó antes.
      await decidir(tester, lineaGuardias, DecisionDeRenovacion.precioNuevo);

      // SIN CENTAVOS, igual que al abrir: `textoDeMenores` no escribe «.00».
      expect(precioEnPantalla(tester, lineaGuardias), '15000');
    });

    group('la regla, sin pantalla', () {
      final arranque = DiaDeNegocio.deTexto('2027-01-01')!;

      CondicionComercial condicionQueTerminaEl(String? fin) =>
          CondicionComercial.deJson(
            unaCondicion(id: 'c1', lineaId: lineaGuardias, fin: fin),
          );

      test('sin término SIGUE cobrando', () {
        expect(
          sigueCobrandoEnElPeriodoNuevo(condicionQueTerminaEl(null), arranque),
          isTrue,
        );
      });

      test('terminando EL DÍA ANTES del arranque, NO sigue', () {
        expect(
          sigueCobrandoEnElPeriodoNuevo(
            condicionQueTerminaEl('2026-12-31'),
            arranque,
          ),
          isFalse,
        );
      });

      test('terminando EL MISMO DÍA del arranque, SÍ sigue', () {
        // 🔑 **LA FRONTERA ES LA DEL MOTOR, no una parecida:** `CerrarSiHaceFalta` cierra la
        // condición vigente sólo si su término cae en el periodo nuevo o después, así que
        // una que termina ese mismo día **alcanza** el periodo y se cierra el día anterior.
        expect(
          sigueCobrandoEnElPeriodoNuevo(
            condicionQueTerminaEl('2027-01-01'),
            arranque,
          ),
          isTrue,
        );
      });

      test('SIN FECHA DE ARRANQUE no hay pregunta que hacer: sigue', () {
        // ⚠️ Un borrador puede no tener inicio. Darla por «no sigue» sin saber la fecha la
        // retiraría sin que nadie lo decidiera, que es el defecto de [D-109].
        expect(
          sigueCobrandoEnElPeriodoNuevo(condicionQueTerminaEl('2026-12-31'), null),
          isTrue,
        );
      });
    });
  });
}

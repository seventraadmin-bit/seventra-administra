// C1 · EL EXPEDIENTE DE UN CLIENTE: la ficha, los indicadores, los datos generales y el
// domicilio de referencia.
//
// ## Lo que se fija aquí, y por qué
//
// Cuatro cosas que, si se rompen, no fallan:
//
//  1. **la razón social sólo con UNA entidad fiscal activa.** Con 0 o 2+ sería ambiguo,
//     y enseñar «la primera» sería inventar con qué razón social se factura;
//  2. **sólo viaja lo que cambió**, porque el servidor rechaza un `PATCH` que no cambia
//     nada: mandar el cuerpo completo haría que pulsar «Guardar» sin tocar nada
//     respondiera un 400;
//  3. **el motivo se pide ANTES de mandar nada**, y cancelarlo no guarda ni pierde;
//  4. **si el cliente se guarda y el domicilio falla, se dice qué quedó guardado.** Son
//     dos rutas del servidor y no hay una que escriba las dos en una transacción, así
//     que callarlo dejaría a alguien reescribiendo el nombre que ya se guardó.
//
// Y una que es del contrato: **el domicilio no se puede quitar desde aquí**. El servidor
// no tiene `DELETE` y su `PUT` exige los seis obligatorios.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/app/shell/apartados_web.dart' show CapacidadesDeModulo;
import 'package:riseg_one/app/shell/router_web.dart' show seguroDeSalir;
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/archivos/elegir_logotipo.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/condiciones_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/servicios_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/modelos/cliente.dart';
import 'package:riseg_one/features/comercial/web/presentation/cifra_de_documentos.dart';
import 'package:riseg_one/features/comercial/web/presentation/expediente_cliente_web_screen.dart';
import 'package:riseg_one/features/comercial/web/presentation/tabla_del_importe.dart';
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

class _Pedida {
  _Pedida(this.metodo, this.url, this.cuerpo);

  final String metodo;
  final Uri url;
  final String cuerpo;

  Map<String, Object?> get json =>
      jsonDecode(cuerpo) as Map<String, Object?>;
}

void main() {
  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  final t0 = DateTime.utc(2026, 10, 26, 12);

  const empresa = '0193f0a0-0000-7000-8000-000000000001';
  const clienteId = '0193f0a0-0000-7000-8000-0000000000c1';

  /// Otro cliente, **para poder salir de verdad de la ficha** en la prueba de guardar: sin
  /// una segunda dirección que exista en este router, «irse» no se puede medir.
  const otroCliente = '0193f0a0-0000-7000-8000-0000000000c9';

  /// El día que estas pruebas creen que es hoy, **fijo**: la insignia «Termina el…» de los
  /// servicios del cliente depende de cuántos días faltan.
  const hoy = DiaDeNegocio(2026, 11, 12);

  /// Una fila del listado de servicios, como la manda el servidor.
  Map<String, Object?> unServicio({
    required String codigo,
    required String nombre,
    String id = '0193f0a0-0000-7000-8000-0000000000a1',
    String estatus = 'active',
    String? termino,
    /// C5 · cuánta gente trabaja hoy en él. **Nulo no manda el campo**, igual que el
    /// indicador del cliente.
    int? personal,
  }) => {
    'id': id,
    'clientId': clienteId,
    'code': codigo,
    'name': nombre,
    'serviceTypeId': '0193f0a0-0000-7000-8000-0000000000b1',
    'status': estatus,
    'temporalCondition': 'inforce',
    'startedOn': '2024-03-01',
    'endedOn': termino,
    'clientCommercialName': 'Sportium',
    'clientHasLogo': false,
    'clientLogoFileId': null,
    'location': 'Naucalpan, Estado de México',
    if (personal != null) 'assignedStaff': personal,
  };

  /// Un cuerpo de error **con la forma que el servidor manda de verdad**.
  ///
  /// ⚠️ **ES PLANA Y NO `{"error": {...}}`**: el servidor serializa
  /// `ErrorResponse(code, message)` al nivel superior, y `ApiErrorParser` los lee de ahí.
  /// Con el sobre `error` el parser no los encuentra y compone un mensaje de diagnóstico,
  /// así que **una prueba de un camino de error probaría menos de lo que dice sin fallar**.
  String elError(String codigo, String mensaje) =>
      jsonEncode({'code': codigo, 'message': mensaje});

  Map<String, Object?> elCliente({
    String nombre = 'Sportium',
    String estatus = 'active',
    String? observaciones = 'Cliente desde 2025.',
  }) => {
    'id': clienteId,
    'code': 'CLI-000004',
    'commercialName': nombre,
    'status': estatus,
    'startedOn': '2025-03-01',
    'notes': observaciones,
    // ⚠️ **D-58 · `createdAt` ES DISTINTO DE `startedOn` A PROPÓSITO**, y por eso el año
    // no coincide: uno dice cuándo empezó el negocio y el otro cuándo se capturó la
    // fila. Si alguien «simplificara» poniéndolos iguales, la prueba que mide la
    // diferencia dejaría de medir nada.
    'createdAt': '2026-09-15T10:00:00Z',
    'updatedAt': '2026-10-20T18:00:00Z',
  };

  Map<String, Object?> elDomicilio({String colonia = 'Juárez'}) => {
    'id': '0193f0a0-0000-7000-8000-0000000000d1',
    'street': 'Av. Reforma',
    'exteriorNumber': '222',
    'interiorNumber': null,
    'neighborhood': colonia,
    'municipality': 'Cuauhtémoc',
    'city': null,
    'state': 'Ciudad de México',
    'postalCode': '06600',
    'country': 'México',
    'landmarks': null,
    'updatedAt': '2026-10-20T18:00:00Z',
  };

  Map<String, Object?> laEntidad({
    required String id,
    required String razon,
    String? rfc = 'SPO210101AAA',
    String estatus = 'active',
  }) => {
    'id': id,
    'clientId': clienteId,
    'legalName': razon,
    'taxId': rfc,
    'fiscalRegimeCode': '601',
    'status': estatus,
    'notes': null,
    'updatedAt': '2026-10-20T18:00:00Z',
  };

  const todo = CapacidadesDeModulo(
    puedeVer: true,
    puedeCrear: true,
    puedeModificar: true,
    puedeArchivar: true,
  );

  const soloLeer = CapacidadesDeModulo(
    puedeVer: true,
    puedeCrear: false,
    puedeModificar: false,
    puedeArchivar: false,
  );

  /// El cliente HTTP con la bitácora. **Responde por RUTA**, que es lo que hace legible
  /// una pantalla que pide **seis** cosas a la vez.
  Future<(ApiClientAutenticado, List<_Pedida>)> cliente({
    Map<String, Object?>? datos,
    Map<String, Object?>? domicilio,
    List<Map<String, Object?>> entidades = const [],
    List<Map<String, Object?>> servicios = const [],
    List<Map<String, Object?>> contactos = const [],
    List<Monto> importes = const [],
    /// Cuánta gente trabaja hoy en sus servicios. **`null` NO MANDA EL CAMPO**, que es
    /// cómo llega sin el permiso de Personal — y también de un servidor más viejo.
    int? personalAsignado,
    /// Lo que va en `closingAmount`. **`null` NO MANDA EL CAMPO**, que es cómo se prueba
    /// un servidor más viejo que esta build de la web.
    List<Map<String, Object?>>? porCerrar = const [],
    http.Response? Function(_Pedida pedida)? responder,
  }) async {
    final pedidas = <_Pedida>[];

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
              'activeServices': 3,
              'suspendedServices': 1,
              if (personalAsignado != null) 'assignedStaff': personalAsignado,
              'monthlyAmount': [
                for (final m in importes)
                  {
                    'currency': m.moneda,
                    'totalMinor': m.menores,
                    if (m.conIvaMenores case final v?) 'withVatMinor': v,
                    if (m.diarioMenores case final v?) 'dailyMinor': v,
                    if (m.diarioConIvaMenores case final v?)
                      'dailyWithVatMinor': v,
                  },
              ],
              if (porCerrar != null) 'closingAmount': porCerrar,
            }),
            200,
          );
        }

        if (ruta.endsWith('/fiscal-entities')) {
          return http.Response(jsonEncode(entidades), 200);
        }

        // C5 · LOS CONTACTOS, para la lista de correos de cobranza. Vacía por omisión, que
        // es el caso de las pruebas que miden otra cosa: la tarjeta dice entonces que
        // ninguno tiene correo, que es verdad y no estorba.
        if (ruta.endsWith('/contacts')) {
          return http.Response(jsonEncode(contactos), 200);
        }

        // LOS SERVICIOS DE ESTE CLIENTE, para la tarjeta de su expediente.
        if (ruta.endsWith('/services')) {
          return http.Response(
            jsonEncode({'items': servicios, 'nextCursor': null}),
            200,
          );
        }

        if (ruta.endsWith('/address')) {
          return domicilio == null
              ? http.Response(
                  elError(
                    'not_found',
                    'Ese cliente no tiene domicilio de referencia.',
                  ),
                  404,
                )
              : http.Response(jsonEncode(domicilio), 200);
        }

        if (ruta.endsWith('/logo/content')) {
          return http.Response(elError('logo_missing', 'Sin logotipo.'), 404);
        }

        // W1 · LOS CONTRATOS DEL CLIENTE, vacíos por omisión. Hace falta la rama aunque
        // ninguna de estas pruebas abra esa pestaña: sin ella, la petición caería en el
        // `return` de abajo y la sección recibiría **un cliente** donde espera una lista,
        // lo que se leería como un contrato roto en vez de como una preparación que falta.
        if (ruta.endsWith('/contracts')) {
          return http.Response(jsonEncode(const []), 200);
        }

        return http.Response(jsonEncode(datos ?? elCliente()), 200);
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

  void ventanaAlta(WidgetTester tester) {
    tester.view.physicalSize = const Size(1600, 2600);
    tester.view.devicePixelRatio = 1;

    addTearDown(tester.view.reset);
  }

  /// Monta el expediente **dentro de un router de verdad**, con las dos direcciones que
  /// la pantalla usa: la consulta y la edición.
  Future<
    ({
      List<_Pedida> pedidas,
      GoRouter router,
      List<String> nombres,
      List<String> abiertos,
    })
  >
  montar(
    WidgetTester tester, {
    /// Si se le da el repositorio de Servicios, la ficha enseña **los servicios del
    /// cliente**. Nulo en casi todas las pruebas: lo que miden es otra cosa, y una
    /// tarjeta que no puede cargar nada **no se pinta** —si se pintara, su indicador no
    /// se apagaría nunca y `pumpAndSettle` no volvería—.
    bool conSusServicios = false,
    List<Map<String, Object?>> servicios = const [],
    GuardiaDeSalida? guardia,
    CapacidadesDeModulo capacidades = todo,
    Map<String, Object?>? datos,
    Map<String, Object?>? domicilio,
    List<Map<String, Object?>> entidades = const [],
    List<Monto> importes = const [],
    List<Map<String, Object?>>? porCerrar = const [],
    http.Response? Function(_Pedida pedida)? responder,
    SelectorDeLogotipo? selector,
    bool editando = false,
    /// C4 · si esta persona puede ver los portales. **Por omisión no**, que es la línea
    /// base: los tres códigos son protegidos y el Maestro no los hereda.
    bool puedeVerPortales = false,
    /// C5 · los contactos, de donde sale la lista de correos de cobranza ([D-91]).
    List<Map<String, Object?>> contactos = const [],
    /// C5 · cuánta gente trabaja hoy en sus servicios ([D-92]). **Nulo no manda el
    /// campo**, que es cómo llega sin el permiso de Personal.
    int? personalAsignado,
    /// C7-3 · si esta persona puede poner precios.
    bool puedeTocarPrecios = false,
    /// D-95 · nulo no consulta Finanzas.
    CuentasDeUnCliente? susCuentas,
  }) async {
    ventanaAlta(tester);

    final (api, pedidas) = await cliente(
      datos: datos,
      domicilio: domicilio,
      entidades: entidades,
      servicios: servicios,
      contactos: contactos,
      importes: importes,
      personalAsignado: personalAsignado,
      porCerrar: porCerrar,
      responder: responder,
    );

    final nombres = <String>[];

    /// Lo que se abrió desde la tarjeta de servicios: un id, o `'todos'`.
    final abiertos = <String>[];

    // ⚠️ **EL GUARDIA ES UNO SOLO PARA LAS DOS RUTAS**, como en el producto: la pantalla
    // se registra en él y el `onExit` de la ruta le pregunta. Antes se creaba uno nuevo
    // por `builder` cuando el llamador no pasaba ninguno, así que las dos pantallas
    // hablaban con guardias distintos y nada podía fallar.
    final elGuardia = guardia ?? GuardiaDeSalida();

    final router = GoRouter(
      initialLocation: editando
          ? '/comercial/clientes/$clienteId/editar'
          : '/comercial/clientes/$clienteId',
      routes: [
        GoRoute(
          path: '/comercial/clientes/:id',
          // 🚫 **CON `onExit`, COMO EL ROUTER DE VERDAD**, y ésta es la mitad que
          // faltaba: sin él, esta prueba montaba un router que **no pregunta nunca**, así
          // que «guardar y volver» nunca se medía contra la guardia. El dueño lo encontró
          // en pantalla el 12 de noviembre de 2026: guardaba, se quedaba en `/editar` y
          // al salir le preguntaba si quería tirar lo que ya estaba guardado.
          onExit: (contexto, _) => seguroDeSalir(contexto, elGuardia),
          // LAS DOS DIRECCIONES, con la misma pantalla y `editando` distinto: es la
          // forma exacta que usa el portón, y montar sólo una mediría la mitad.
          builder: (contexto, estado) => ExpedienteClienteWebScreen(
            repositorio: ClientesRepositorioHttp(api),
            contratos: ContratosRepositorioHttp(api),
            empresaId: empresa,
            clienteId: estado.pathParameters['id']!,
            capacidades: capacidades,
            guardia: elGuardia,
            editando: false,
            alIrADentro: (aDonde) => contexto.go(
              '/comercial/clientes/${estado.pathParameters['id']}'
              '${aDonde == null ? '' : '/$aDonde'}',
            ),
            alVolver: () {},
            alConocerElNombre: (_, nombre) => nombres.add(nombre),
            elegirUnLogotipo: selector ?? elegirLogotipo,
            repositorioDeServicios: conSusServicios
                ? ServiciosRepositorioHttp(api)
                : null,
            alAbrirServicio: abiertos.add,
            alVerSusServicios: () => abiertos.add('todos'),
            susCuentas: susCuentas,
            hoy: () => hoy,
            // C4 · LAS TRES BANDERAS DE PORTALES, aparte de `capacidades` porque son
            // códigos protegidos e independientes del `manage` general. Se pasan las tres
            // juntas: lo que esta prueba mide es el CABLEADO —que la sección aparezca— y
            // las asimetrías entre los tres las mide `portales_test.dart`.
            repositorioDeCondiciones: CondicionesRepositorioHttp(api),
            puedeTocarPrecios: puedeTocarPrecios,
            puedeVerPortales: puedeVerPortales,
            puedeAdministrarPortales: puedeVerPortales,
            puedeRevelarContrasenas: puedeVerPortales,
          ),
          routes: [
            GoRoute(
              path: 'editar',
              // ⚠️ **TAMBIÉN AQUÍ, y es lo que hace fiel a esta prueba:** en el router de
              // verdad las rutas son **planas** —`/` y el comodín—, así que pasar de
              // `…/editar` a `…/<id>` es **salir de una ruta** y dispara su `onExit`. Con
              // el `onExit` sólo en la ruta padre, esa salida no pasaba por nadie y la
              // prueba no podía ver lo que el dueño vio.
              onExit: (contexto, _) => seguroDeSalir(contexto, elGuardia),
              builder: (contexto, estado) => ExpedienteClienteWebScreen(
                repositorio: ClientesRepositorioHttp(api),
                contratos: ContratosRepositorioHttp(api),
                empresaId: empresa,
                clienteId: estado.pathParameters['id']!,
                capacidades: capacidades,
                guardia: elGuardia,
                editando: true,
                alIrADentro: (aDonde) => contexto.go(
                  '/comercial/clientes/${estado.pathParameters['id']}'
                  '${aDonde == null ? '' : '/$aDonde'}',
                ),
                alVolver: () {},
                alConocerElNombre: (_, nombre) => nombres.add(nombre),
                elegirUnLogotipo: selector ?? elegirLogotipo,
              ),
            ),
          ],
        ),
      ],
    );

    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(theme: MarcaSeventra.tema(), routerConfig: router),
    );
    await tester.pumpAndSettle();

    return (
      pedidas: pedidas,
      router: router,
      nombres: nombres,
      abiertos: abiertos,
    );
  }

  Finder campoDe(String etiqueta) => find
      .descendant(
        of: find
            .ancestor(of: find.text(etiqueta), matching: find.byType(Column))
            .first,
        matching: find.byType(TextField),
      )
      .first;

  /// Un texto **dentro de la ficha**, no en toda la pantalla.
  ///
  /// La razón social sale dos veces desde que la sección de entidades fiscales vive en
  /// esta pantalla: en la ficha —sólo con **una** activa, que es la regla— y en la lista
  /// —siempre—. Sin acotar, las dos pruebas de la regla medirían la lista.
  Finder enLaFicha(String texto) => find.descendant(
    of: find.byKey(claveDeLaEntidadDeLaFicha),
    matching: find.text(texto),
  );

  /// Abre una pestaña del expediente: **General · Domicilio · Contactos · Razones
  /// sociales**.
  ///
  /// ⚠️ **ES NUEVO CON EL ESTILO B, elegido por el dueño el 11 de noviembre de 2026**, y
  /// cambia cómo se escribe una prueba de esta pantalla: antes las ocho secciones estaban
  /// apiladas, así que cualquier `find` las encontraba. Ahora **lo que no está en la
  /// pestaña abierta no está en el árbol**, que es lo que el estilo compra —un asunto a la
  /// vez— y lo que obliga a decir aquí a cuál se va.
  Future<void> abrirPestana(WidgetTester tester, String cual) async {
    await tester.tap(find.text(cual));
    await tester.pumpAndSettle();
  }

  /// Escribe el motivo del diálogo y confirma.
  Future<void> darElMotivo(WidgetTester tester, String motivo) async {
    await tester.enterText(find.byType(TextField).last, motivo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar').last);
    await tester.pumpAndSettle();
  }

  List<_Pedida> delCliente(List<_Pedida> pedidas, String metodo) => pedidas
      .where(
        (p) =>
            p.metodo == metodo &&
            p.url.path.endsWith('/clients/$clienteId'),
      )
      .toList();

  // =========================================================================
  group('la ficha', () {
    testWidgets('D-95 · dice cuánto debe y lleva a sus cuentas y a sus pagos', (tester) async {
      final abierto = <String>[];

      await montar(
        tester,
        susCuentas: (
          cuantoDebe: () async => r'$33,930.00',
          alVerCuentas: () => abierto.add('cuentas'),
          alVerPagos: () => abierto.add('pagos'),
        ),
      );

      expect(find.text(r'$33,930.00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('cliente-ver-cuentas')));
      await tester.tap(find.byKey(const Key('cliente-ver-pagos')));
      expect(abierto, ['cuentas', 'pagos']);
    });

    testWidgets('D-95 · sin permiso de Finanzas no se menciona lo que debe', (tester) async {
      await montar(tester);

      expect(find.text('Por cobrar'), findsNothing);
      expect(find.byKey(const Key('cliente-ver-cuentas')), findsNothing);
    });

    testWidgets('dice el nombre, el folio y el estatus', (tester) async {
      await montar(tester);

      // `findsWidgets` Y NO `findsOneWidget`: el nombre sale **dos veces** y es lo
      // correcto —en la cabecera, grande, y dentro del campo «Nombre comercial»—. Fijar
      // uno obligaría a esconder el dato en un sitio para que la prueba pasara.
      expect(find.text('Sportium'), findsWidgets);
      expect(find.text('CLI-000004'), findsWidgets);
      expect(find.text('Activo'), findsOneWidget);
    });

    testWidgets('D-58 · enseña el ALTA y el INICIO, y NO son la misma fecha', (
      tester,
    ) async {
      // ✅ **D-58 PARTE 1, en la pantalla.** `createdAt` llegó al contrato en el bloque 3
      // de C2 y las dos fichas lo publican. Lo que esta prueba fija es que la pantalla
      // enseñe **las dos** y que no se confundan: el cliente empezó el 1 de marzo de
      // 2025 y se capturó el 15 de septiembre de 2026.
      //
      // ⚠️ **Se afirma la DIFERENCIA y no sólo la presencia.** La única manera de que
      // nadie vuelva a usar un campo por el otro es medir que son distintos: con las dos
      // fechas iguales, esta prueba pasaría sin comprobar nada.
      await montar(tester);

      expect(find.text('Alta en el sistema'), findsOneWidget);
      expect(find.text('Inicio de la relación'), findsOneWidget);

      // ⚠️ **SE LEEN COMO TEXTO Y YA NO COMO CAMPOS**, y es el estilo B: en consulta no
      // hay un solo cuadro. La propiedad que se mide es la misma —son dos fechas
      // distintas y no se confunden—, y ahora se mide donde la persona la lee.
      expect(find.textContaining('15/sep/2026'), findsOneWidget);
      expect(find.text('1/mar/2025'), findsOneWidget);
    });

    testWidgets('🚫 enseña SUS SERVICIOS, con acceso a cada uno', (
      tester,
    ) async {
      // 🚫 **AQUÍ HABÍA UN HUECO CON JERGA Y SIN NÚMERO**: «verlos aquí dentro llega con
      // la cobertura del módulo». El dueño lo marcó el 12 de noviembre de 2026 y pidió
      // elegir entre la lista o un botón; es **la lista**, porque la pregunta que trae a
      // alguien a esta pantalla es «¿qué le estamos prestando a este cliente?» y un botón
      // la contesta mandándote a otro sitio.
      final r = await montar(
        tester,
        conSusServicios: true,
        servicios: [
          unServicio(codigo: 'SRV-000001', nombre: 'Sportium Satélite'),
          unServicio(
            codigo: 'SRV-000002',
            nombre: 'Sportium Interlomas',
            id: '0193f0a0-0000-7000-8000-0000000000a2',
            // DENTRO DE LOS TREINTA DÍAS desde el 12 de noviembre.
            termino: '2026-11-30',
          ),
        ],
      );

      expect(find.text('SRV-000001'), findsOneWidget);
      expect(find.text('Sportium Satélite'), findsOneWidget);

      // Y LA MISMA INSIGNIA QUE EN EL LISTADO Y EL EXPEDIENTE, del mismo sitio.
      expect(find.text('Termina el 30/nov/2026'), findsOneWidget);

      // SE PIDE UNO MÁS DE LOS QUE SE ENSEÑAN, que es cómo se sabe si hay más sin
      // contar: el listado pagina por cursor y no devuelve totales.
      final pedido = r.pedidas.singleWhere(
        (p) => p.url.path.endsWith('/services'),
      );

      expect(pedido.url.queryParameters['clientId'], clienteId);
      expect(pedido.url.queryParameters['limit'], '6');

      // Y CADA UNO SE ABRE desde aquí.
      await tester.tap(find.text('Abrir').first);
      await tester.pumpAndSettle();

      expect(r.abiertos, ['0193f0a0-0000-7000-8000-0000000000a1']);
    });

    /// **CADA FILA DICE CUÁNTA GENTE TIENE** ([D-92], la segunda mitad de la deuda).
    ///
    /// Es el «N personas» de la fila del escritorio, con **la misma redacción** que el
    /// listado de clientes y el de servicios: sale del modelo, no de cada pantalla.
    testWidgets('C5 · cada fila de servicio dice cuánta gente tiene', (
      tester,
    ) async {
      await montar(
        tester,
        conSusServicios: true,
        servicios: [
          unServicio(
            codigo: 'SRV-000001',
            nombre: 'Sportium Satélite',
            personal: 3,
          ),
          unServicio(
            codigo: 'SRV-000002',
            nombre: 'Sportium Interlomas',
            id: '0193f0a0-0000-7000-8000-0000000000a2',
            personal: 1,
          ),
          unServicio(
            codigo: 'SRV-000003',
            nombre: 'Sportium Coapa',
            id: '0193f0a0-0000-7000-8000-0000000000a3',
            personal: 0,
          ),
        ],
      );

      expect(find.text('3 personas'), findsOneWidget);

      // EL SINGULAR, que es el borde que se le nota a cualquiera.
      expect(find.text('1 persona'), findsOneWidget);

      // Y EL CERO SE DICE CON PALABRAS: «0 personas» se lee como un dato dudoso.
      expect(find.text('Sin personal asignado'), findsOneWidget);
    });

    /// 🚫 **EN LA FILA, NULO NO PINTA NADA — y es deliberado.**
    ///
    /// Lo explica el indicador de la cabecera, **una vez**. Repetir «no se puede mostrar»
    /// en cada renglón llenaría la tarjeta de una frase que no es del servicio.
    testWidgets('C5 · sin poder contarla, la fila no inventa un cero', (
      tester,
    ) async {
      await montar(
        tester,
        conSusServicios: true,
        servicios: [
          unServicio(codigo: 'SRV-000001', nombre: 'Sportium Satélite'),
        ],
      );

      expect(find.text('SRV-000001'), findsOneWidget);
      expect(find.text('Sin personal asignado'), findsNothing);
      expect(find.textContaining('personas'), findsNothing);
    });

    testWidgets('sin servicios lo DICE, no deja el hueco', (tester) async {
      final r = await montar(tester, conSusServicios: true);

      expect(
        find.text('Este cliente todavía no tiene servicios'),
        findsOneWidget,
      );

      // Y EL BOTÓN SIGUE ESTANDO: desde ahí se le da de alta uno.
      await tester.tap(find.text('Ver en Servicios'));
      await tester.pumpAndSettle();

      expect(r.abiertos, ['todos']);
    });

    testWidgets('publica el nombre para el rastro, con su folio', (
      tester,
    ) async {
      final r = await montar(tester);

      // SALE DE LA FILA CARGADA Y NUNCA DE LA URL: en la URL quedaría viejo en cuanto
      // alguien renombrara al cliente.
      expect(r.nombres, ['CLI-000004 Sportium']);
    });

    testWidgets('con UNA entidad fiscal activa dice su razón social y su RFC', (
      tester,
    ) async {
      await montar(
        tester,
        entidades: [
          laEntidad(id: 'e1', razon: 'Sportium Club SA de CV'),
          // UNA ARCHIVADA NO CUENTA: no se borra —con ella se emitieron facturas— y
          // tampoco es con la que se factura hoy.
          laEntidad(id: 'e2', razon: 'Vieja SA', estatus: 'archived'),
        ],
      );

      // SE ACOTA A LA FICHA, y hace falta: la seccion de entidades fiscales pinta la
      // misma razon social mas abajo, asi que buscar el texto a secas no distinguiria
      // «la ficha la muestra» —que es la regla— de «la lista la lista», que es siempre.
      expect(enLaFicha('Sportium Club SA de CV'), findsOneWidget);
      expect(enLaFicha('SPO210101AAA'), findsOneWidget);
    });

    testWidgets('con DOS activas no dice ninguna, porque sería ambiguo', (
      tester,
    ) async {
      // ⚠️ ES LA REGLA DEL ESCRITORIO Y ES CORRECTA: la ficha no elige una, y enseñar
      // «la primera» sería inventar con qué razón social se factura.
      await montar(
        tester,
        entidades: [
          laEntidad(id: 'e1', razon: 'Sportium Club SA de CV'),
          laEntidad(id: 'e2', razon: 'Sportium Norte SA de CV'),
        ],
      );

      // LA CABECERA NO DICE NINGUNA —no elige— y la LISTA dice las dos, que es lo
      // correcto: lo ambiguo es facturar, no existir.
      expect(find.byKey(claveDeLaEntidadDeLaFicha), findsNothing);

      await abrirPestana(tester, 'Razones sociales');

      expect(find.text('Sportium Club SA de CV'), findsOneWidget);
      expect(find.text('Sportium Norte SA de CV'), findsOneWidget);
    });

    testWidgets('sin ninguna entidad fiscal tampoco', (tester) async {
      await montar(tester);

      expect(find.byKey(claveDeLaEntidadDeLaFicha), findsNothing);
      expect(find.text('SPO210101AAA'), findsNothing);
    });

    testWidgets('una entidad activa SIN RFC lo dice, no lo deja en blanco', (
      tester,
    ) async {
      // El RFC es opcional al dar de alta la entidad —la constancia llega después— y
      // **obligatorio para facturar**. Un hueco en blanco no avisaría de nada.
      await montar(
        tester,
        entidades: [laEntidad(id: 'e1', razon: 'Sportium SA', rfc: null)],
      );

      expect(enLaFicha('Sin RFC registrado'), findsOneWidget);
    });

    testWidgets('sin permiso de administrar no hay botones de escritura', (
      tester,
    ) async {
      await montar(tester, capacidades: soloLeer);

      expect(find.text('Editar'), findsNothing);
      expect(find.text('Cambiar estatus'), findsNothing);
      expect(find.text('Editar logotipo'), findsNothing);
    });
  });

  // =========================================================================
  group('los indicadores', () {
    testWidgets('dicen los servicios activos', (tester) async {
      await montar(tester);

      // ⚠️ **AHORA SON CIFRAS DE LA CABECERA**, y sus etiquetas van en versalita: el
      // estilo B las sube junto al nombre —que es donde se mira primero— en vez de
      // dejar dos tarjetas grandes empujando el resto de la pantalla hacia abajo.
      expect(find.text('SERVICIOS ACTIVOS'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('sin condiciones vigentes NO dice cero pesos', (tester) async {
      // ⚠️ **VACÍA NO ES CERO.** Un `$0.00` diría que se contrató algo por cero pesos,
      // que es una respuesta creíble y falsa.
      await montar(tester);

      expect(find.text('Sin condiciones vigentes'), findsOneWidget);
      expect(find.textContaining(r'$0.00'), findsNothing);
    });

    testWidgets('el importe sale con separadores y su moneda', (tester) async {
      await montar(
        tester,
        importes: const [Monto(moneda: 'MXN', menores: 123456789)],
      );

      expect(find.text(r'$1,234,567.89 MXN'), findsOneWidget);
    });

    testWidgets('C7-3 · «Aumentar precios» sale con permiso y con algo que cobrar', (
      tester,
    ) async {
      const importes = [Monto(moneda: 'MXN', menores: 100000)];

      await montar(tester, importes: importes);
      expect(find.text('Aumentar precios'), findsNothing);

      await montar(tester, puedeTocarPrecios: true);
      expect(find.text('Aumentar precios'), findsNothing);

      await montar(
        tester,
        importes: importes,
        puedeTocarPrecios: true,
        responder: (p) => p.url.path.endsWith('/prices')
            ? http.Response(jsonEncode(const []), 200)
            : null,
      );
      await tester.tap(find.text('Aumentar precios'));
      await tester.pumpAndSettle();

      expect(find.textContaining('no hay precios que aumentar'), findsOneWidget);
    });

    testWidgets('dos monedas NO se suman', (tester) async {
      // Es la decisión del servidor y la pantalla la respeta: el día que un cliente
      // tenga condiciones en dos monedas, sumar pesos con dólares daría un número que
      // no significa nada.
      await montar(
        tester,
        importes: const [
          Monto(moneda: 'MXN', menores: 100000),
          Monto(moneda: 'USD', menores: 50000),
        ],
      );

      expect(find.textContaining(r'$1,000.00 MXN'), findsOneWidget);
      expect(find.textContaining(r'$500.00 USD'), findsOneWidget);
    });

    testWidgets('«Por cerrar» dice el importe Y hasta cuándo se cobra', (
      tester,
    ) async {
      // 🚫 **ES LA DECISIÓN DEL DUEÑO DEL 24-nov-2026**, y es dinero: «Importe mensual»
      // cuenta sólo líneas activas, así que lo que una línea dada de baja todavía cobra
      // tiene que decirlo esta segunda cifra. El encabezado del servicio ya la tenía;
      // sin ella aquí, **la misma pregunta tenía dos respuestas según la pantalla**.
      await montar(
        tester,
        importes: const [Monto(moneda: 'MXN', menores: 100000)],
        porCerrar: const [
          {'currency': 'MXN', 'totalMinor': 900000, 'hasta': '2026-12-14'},
        ],
      );

      // LA ETIQUETA SE PINTA EN MAYÚSCULAS: `RisegDatoApilado` lo hace, y una prueba que
      // buscara «Por cerrar» tal cual no encontraría nada.
      expect(find.text('POR CERRAR'), findsOneWidget);
      expect(
        find.text(r'$9,000.00 MXN (hasta el 14/dic/2026)'),
        findsOneWidget,
      );
      expect(
        find.text('Líneas dadas de baja que todavía cobran hasta esa fecha.'),
        findsOneWidget,
      );

      // Y EL IMPORTE SIGUE SIENDO EL SUYO: las dos cifras no se mezclan.
      expect(find.text(r'$1,000.00 MXN'), findsOneWidget);
    });

    testWidgets('sin nada por cerrar la segunda cifra NO aparece', (
      tester,
    ) async {
      // Un «Por cerrar: $0.00» permanente diría que siempre se está dando algo de baja.
      await montar(tester);

      expect(find.text('POR CERRAR'), findsNothing);
    });

    testWidgets('un servidor que no manda closingAmount no rompe la ficha', (
      tester,
    ) async {
      // ⚠️ **EL CAMPO ES ADITIVO EN LAS DOS DIRECCIONES**, y este es el lado que se
      // olvida: una build de la web más nueva que el servidor. Lo que revienta al leer
      // deja la pantalla **cargando para siempre y sin error**, que fue el modo de fallo
      // del 11-nov.
      await montar(
        tester,
        importes: const [Monto(moneda: 'MXN', menores: 100000)],
        porCerrar: null,
      );

      expect(find.text(r'$1,000.00 MXN'), findsOneWidget);
      expect(find.text('POR CERRAR'), findsNothing);
    });

    testWidgets('la letra chica dice QUÉ cuenta el importe', (tester) async {
      await montar(tester);

      // LA LETRA CHICA ES LA NOTA DE LA CIFRA, debajo del importe: con el estilo B el
      // indicador y lo que explica viven juntos.
      expect(
        find.text('Sin IVA, de los servicios no terminados.'),
        findsOneWidget,
      );
    });

    /// 🔑 **LA TABLA QUE APROBÓ EL DUEÑO EL 14-dic-2026**, con su ejemplo: $15,000 más IVA
    /// y $1,000 con IVA incluido. Las cuatro cifras vienen del servidor; aquí sólo se
    /// comprueba que cada una cae en su celda.
    testWidgets('con desglose, el importe es la tabla con y sin IVA, al mes y por día', (
      tester,
    ) async {
      await montar(
        tester,
        importes: const [
          Monto(
            moneda: 'MXN',
            menores: 1586207,
            conIvaMenores: 1840000,
            diarioMenores: 52874,
            diarioConIvaMenores: 61333,
          ),
        ],
      );

      expect(find.text('IMPORTE CONTRATADO'), findsOneWidget);
      expect(find.byKey(TablaDelImporte.claveDeLaTabla), findsOneWidget);
      for (final t in [
        'SIN IVA',
        'CON IVA',
        'Al mes',
        'Por día',
        r'$15,862.07',
        r'$18,400.00',
        r'$528.74',
        r'$613.33',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(
        find.text(
          'De los servicios no terminados, con los precios vigentes hoy. '
          'El día es el mes entre 30.',
        ),
        findsOneWidget,
      );
      // LA CIFRA SUELTA DE ANTES YA NO SALE: la tabla la sustituye, no la acompaña.
      expect(find.text(r'$15,862.07 MXN'), findsNothing);
    });

    testWidgets('si no se pudieron leer, se dice en vez de poner ceros', (
      tester,
    ) async {
      await montar(
        tester,
        responder: (p) => p.url.path.endsWith('/indicators')
            ? http.Response('{}', 500)
            : null,
      );

      // SE DICE EN LA CIFRA, en su sitio: un «0 servicios» inventado sería un dato falso
      // con la forma de un dato.
      expect(find.text('INDICADORES'), findsOneWidget);
      expect(find.text('No se pudieron leer'), findsOneWidget);
      // Y LA FICHA SIGUE SIENDO ÚTIL: un cliente que no se puede consultar porque un
      // indicador no bajó sería una pantalla inútil por un adorno.
      expect(find.text('Sportium'), findsWidgets);
    });

    // =======================================================================
    // C5 · EL TERCER INDICADOR — cuánta gente trabaja hoy ([D-92])
    // =======================================================================
    //
    // El expediente de RISEG tiene **tres** —servicios activos · personal asignado ·
    // importe mensual— y la nube tenía dos.

    testWidgets('el personal asignado sale con su número', (tester) async {
      await montar(tester, personalAsignado: 12);

      expect(find.text('PERSONAL ASIGNADO'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(claveDelPersonalDelCliente),
          matching: find.text('12'),
        ),
        findsOneWidget,
      );
    });

    /// 🚫 **SIN EL PERMISO DE PERSONAL SALE VACÍO, NUNCA EN CERO.**
    ///
    /// Decisión del dueño del 29-nov-2026: «no tiene a nadie» y «no te lo puedo decir»
    /// son **dos afirmaciones distintas**, y un cero ahí sería la falsa.
    testWidgets('sin poder contarla lo DICE, y no pinta un cero', (
      tester,
    ) async {
      // ⚠️ **EL CAMPO LLEGA AUSENTE, no en cero**: así es como el motor contesta cuando no
      // se puede contar, porque el conteo vive en una rama que no se evalúa.
      await montar(tester, personalAsignado: null);

      expect(
        find.descendant(
          of: find.byKey(claveDelPersonalDelCliente),
          matching: find.text('No se puede mostrar'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('Hace falta el permiso de Personal para contarla.'),
        findsOneWidget,
      );

      // 🚫 Y NINGÚN CERO EN ESA CIFRA, que es la forma exacta de romper esto sin que
      // nada falle.
      expect(
        find.descendant(
          of: find.byKey(claveDelPersonalDelCliente),
          matching: find.text('0'),
        ),
        findsNothing,
      );
    });

    testWidgets('cero personas SÍ se dice: ahí el cero es un dato', (
      tester,
    ) async {
      // LA OTRA MITAD DE LA REGLA, y sin ella «vacío» y «cero» se confundirían en la
      // dirección contraria: con el permiso puesto, un cliente sin nadie asignado tiene
      // **cero**, y eso es una afirmación verdadera que hay que poder hacer.
      await montar(tester, personalAsignado: 0);

      expect(
        find.descendant(
          of: find.byKey(claveDelPersonalDelCliente),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(find.text('No se puede mostrar'), findsNothing);
    });
  });

  // =========================================================================
  // C5 · LOS CORREOS DE COBRANZA ([D-91])
  // =========================================================================
  //
  // Una lista **de sólo lectura** de los contactos que tienen correo, junto a los
  // portales: es la misma pregunta —«con qué se le cobra a este cliente»— y es como están
  // agrupados en RISEG. Se dan de alta y se corrigen en Contactos, para no administrar la
  // misma lista en dos sitios.
  group('C5 · los correos de contacto', () {
    Map<String, Object?> contacto({
      required String id,
      required String nombre,
      String? puesto,
      String? correo,
    }) => {
      'id': id,
      'name': nombre,
      'kind': 'cobranza',
      'role': puesto,
      'phone': null,
      'email': correo,
      'isPrimary': false,
      'notes': null,
    };

    testWidgets('se listan con «Nombre (Puesto) — correo»', (tester) async {
      await montar(
        tester,
        contactos: [
          contacto(
            id: '0193f0a0-0000-7000-8000-00000000e001',
            nombre: 'Ana López',
            puesto: 'Gerente de compras',
            correo: 'ana@sportium.mx',
          ),
        ],
      );

      expect(find.text('Correos de contacto'), findsOneWidget);
      expect(
        find.text('Ana López (Gerente de compras) — ana@sportium.mx'),
        findsOneWidget,
      );
    });

    testWidgets('sin puesto, SIN paréntesis vacío', (tester) async {
      // «Ana () — ana@…» se lee como un dato a medio capturar, y es la misma redacción
      // que RISEG: el paréntesis sólo aparece cuando hay algo dentro.
      await montar(
        tester,
        contactos: [
          contacto(
            id: '0193f0a0-0000-7000-8000-00000000e002',
            nombre: 'Luis Ramos',
            correo: 'luis@sportium.mx',
          ),
        ],
      );

      expect(find.text('Luis Ramos — luis@sportium.mx'), findsOneWidget);
      expect(find.textContaining('()'), findsNothing);
    });

    testWidgets('un contacto SIN correo no entra en la lista', (tester) async {
      // No es una dirección a la que mandar nada, así que enseñarlo sólo haría dudar de
      // por qué está ahí.
      await montar(
        tester,
        contactos: [
          contacto(
            id: '0193f0a0-0000-7000-8000-00000000e003',
            nombre: 'Sin correo',
            puesto: 'Vigilante',
          ),
        ],
      );

      expect(find.textContaining('Sin correo'), findsNothing);
      expect(
        find.text('Ningún contacto de este cliente tiene correo'),
        findsOneWidget,
      );
    });

    /// 🚫 **«NO SE PUDIERON LEER» Y «NO TIENE NINGUNO» SIGNIFICAN LO CONTRARIO.**
    ///
    /// Con «no tiene ninguno» alguien captura un correo; si en realidad no se pudieron
    /// leer, puede estar capturando uno repetido. Por eso la lista **no cae a vacía**.
    testWidgets('si no se pudieron leer, NO dice que no tiene ninguno', (
      tester,
    ) async {
      await montar(
        tester,
        responder: (p) => p.url.path.endsWith('/contacts')
            ? http.Response('{}', 500)
            : null,
      );

      expect(find.text('No se pudieron leer'), findsOneWidget);
      expect(
        find.text('Ningún contacto de este cliente tiene correo'),
        findsNothing,
      );
    });
  });

  // =========================================================================
  group('consultar no es editar', () {
    testWidgets('🚫 en consulta NO HAY UN SOLO CAMPO: se lee como texto', (
      tester,
    ) async {
      // 🚫 **ERA EL CUARTO PROBLEMA QUE EL DUEÑO VIO EN PANTALLA** —«la vista se ve casi
      // igual que la edición»—, y lo que lo producía era medir esto al revés: antes la
      // prueba exigía que los campos estuvieran **apagados**, así que la pantalla
      // correcta era la que los tenía.
      //
      // Un cuadro gris con el dato dentro parece un campo que no te dejan tocar, no un
      // dato: la gente intenta escribir en él antes de entender que está consultando.
      await montar(tester);

      expect(find.byType(TextField), findsNothing);

      // Y EL DATO SE LEE IGUAL, que es lo que no se puede perder al quitar los cuadros.
      expect(find.text('Sportium'), findsWidgets);
      expect(find.text('CLI-000004'), findsWidgets);
    });

    testWidgets('el folio no se edita NUNCA, ni en edición', (tester) async {
      await montar(tester, editando: true);

      // NI SIQUIERA APAGADO: lo asigna el servidor y no viaja en ningún cuerpo, así que
      // en los dos modos es un dato. Un cuadro deshabilitado sólo invitaba a intentarlo.
      expect(find.text('Folio'), findsOneWidget);
      expect(find.text('CLI-000004'), findsWidgets);

      final campos = tester
          .widgetList<TextField>(find.byType(TextField))
          .where((c) => (c.controller?.text ?? '') == 'CLI-000004');

      expect(campos, isEmpty);
    });

    testWidgets('en edición el nombre sí', (tester) async {
      await montar(tester, editando: true);

      final nombre = tester.widget<TextField>(campoDe('Nombre comercial'));

      expect(nombre.enabled, isTrue);
    });
  });

  // =========================================================================
  group('guardar', () {
    testWidgets('sólo viaja lo que cambió, y con el motivo', (tester) async {
      final r = await montar(tester, editando: true);

      await tester.enterText(campoDe('Nombre comercial'), 'Sportium Norte');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();

      await darElMotivo(tester, 'Cambió de razón comercial');

      final patch = delCliente(r.pedidas, 'PATCH').single;

      expect(patch.json['commercialName'], 'Sportium Norte');
      expect(patch.json['reason'], 'Cambió de razón comercial');

      // ⚠️ LAS OBSERVACIONES NO VIAJAN porque no se tocaron. El servidor compara contra
      // la fila, y mandar un campo que no cambió es pedir permiso para algo que no se
      // está haciendo.
      expect(patch.json.containsKey('notes'), isFalse);
      expect(patch.json.containsKey('startedOn'), isFalse);
    });

    testWidgets('🚫 guardar VUELVE A LA FICHA y deja la guardia limpia', (
      tester,
    ) async {
      // 🚫 **LA FALLA QUE EL DUEÑO VIO EN PANTALLA EL 12 DE NOVIEMBRE DE 2026.** Guardaba,
      // leía «Se guardó el expediente del cliente», **la pantalla se quedaba en
      // `/editar`** y al salir le preguntaban si quería tirar lo que acababa de guardar.
      //
      // ⚠️ **Y NINGUNA PRUEBA PODÍA VERLO**, porque el router de este archivo **no tenía
      // `onExit`**: montaba dos rutas que no preguntan nunca. Guardar navegaba y nadie
      // consultaba a la guardia. Es el mismo tipo de hueco que D-56: dos piezas correctas
      // por separado y nadie midiendo el cruce.
      final r = await montar(tester, editando: true);

      await tester.enterText(campoDe('Nombre comercial'), 'Sportium Norte');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();
      await darElMotivo(tester, 'Cambió de razón comercial');

      // NI UN DIÁLOGO: lo que se guardó no es trabajo sin guardar.
      expect(find.text('¿Salir sin guardar?'), findsNothing);

      // Y SE VUELVE AL MODO VISTA, que es lo que la persona quería al pulsar Guardar.
      expect(r.router.state.uri.path, '/comercial/clientes/$clienteId');
      expect(find.byType(TextField), findsNothing);

      // Y AL SALIR DE VERDAD TAMPOCO PREGUNTA: es la mitad que el dueño vio rota.
      r.router.go('/comercial/clientes/$otroCliente');
      await tester.pumpAndSettle();

      expect(find.text('¿Salir sin guardar?'), findsNothing);
      expect(
        r.router.state.uri.path,
        '/comercial/clientes/$otroCliente',
      );
    });

    testWidgets('D-58 · el inicio de la relación YA SE EDITA y viaja solo', (
      tester,
    ) async {
      // ✅ **D-58 PARTE 2.** El servidor aceptaba `startedOn` en el `PATCH` desde
      // siempre; lo que faltaba era el selector, y mientras tanto el campo decía el dato
      // sin dejar corregirlo. Ahora se corrige, y **viaja solo**: cambiar la fecha no
      // arrastra el nombre ni las observaciones.
      final r = await montar(tester, editando: true);

      // ⚠️ **SE TOCA EL CAMPO, NO LA ETIQUETA.** `RisegDateField` pinta el `Text` de la
      // etiqueta y debajo el campo, **hermanos** dentro de una `Column`: tocar la
      // etiqueta no abre nada, y el fallo se lee como «no encuentro el día 15», que no
      // se parece en nada a su causa. Es la misma trampa que ya costó una tarde con
      // `RisegTextField`.
      await tester.tap(campoDe('Inicio de la relación'));
      await tester.pumpAndSettle();

      // El selector de Material abre en el mes de la fecha cargada —marzo de 2025—, así
      // que el día 15 está a la vista sin navegar.
      await tester.tap(find.text('15'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();

      await darElMotivo(tester, 'La relación empezó antes de lo capturado');

      final patch = delCliente(r.pedidas, 'PATCH').single;

      expect(patch.json['startedOn'], '2025-03-15');
      expect(patch.json['reason'], 'La relación empezó antes de lo capturado');

      // Y NADA MÁS: el nombre y las observaciones no se tocaron.
      expect(patch.json.containsKey('commercialName'), isFalse);
      expect(patch.json.containsKey('notes'), isFalse);
    });

    testWidgets('vaciar las observaciones SÍ viaja, como nulo', (tester) async {
      // ⚠️ VACIARLAS Y NO TOCARLAS SE ESCRIBEN IGUAL EN JSON —`notes` ausente o nulo—
      // así que hace falta decir cuál es. Sin distinguirlo, no habría forma de borrar
      // unas observaciones.
      final r = await montar(tester, editando: true);

      await tester.enterText(campoDe('Observaciones'), '');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();
      await darElMotivo(tester, 'Ya no aplican');

      final patch = delCliente(r.pedidas, 'PATCH').single;

      expect(patch.json.containsKey('notes'), isTrue);
      expect(patch.json['notes'], isNull);
    });

    testWidgets('cancelar el motivo no manda nada y no pierde lo escrito', (
      tester,
    ) async {
      final r = await montar(tester, editando: true);

      await tester.enterText(campoDe('Nombre comercial'), 'Sportium Norte');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();

      expect(delCliente(r.pedidas, 'PATCH'), isEmpty);
      expect(find.text('Sportium Norte'), findsOneWidget);
    });

    testWidgets('sin cambios no manda nada ni pide motivo', (tester) async {
      // El servidor contestaría «No hay nada que modificar», que es un error por algo
      // que no es un error: se vuelve a la consulta, que es lo que esa persona quería.
      final r = await montar(tester, editando: true);

      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();

      expect(delCliente(r.pedidas, 'PATCH'), isEmpty);
      expect(find.text('Motivo de la corrección'), findsNothing);
    });

    testWidgets('el nombre vacío se para aquí', (tester) async {
      final r = await montar(tester, editando: true);

      await tester.enterText(campoDe('Nombre comercial'), '   ');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();

      expect(find.text('Falta el nombre comercial.'), findsOneWidget);
      expect(delCliente(r.pedidas, 'PATCH'), isEmpty);
    });
  });

  // =========================================================================
  group('el domicilio de referencia', () {
    testWidgets('sin domicilio, la letra chica dice que es opcional', (
      tester,
    ) async {
      // ⚠️ **EN EDICIÓN, Y ES LO CORRECTO:** la regla de qué hace falta escribir sólo
      // importa cuando se está escribiendo. En consulta la nota dice lo que un domicilio
      // de referencia ES —y no dónde se presta un servicio—, que es lo que ahí hace
      // falta saber.
      await montar(tester, editando: true);
      await abrirPestana(tester, 'Domicilio');

      expect(
        find.textContaining('si lo dejas todo vacío, no se guarda domicilio'),
        findsOneWidget,
      );
    });

    testWidgets('con domicilio, dice que NO se puede quitar desde aquí', (
      tester,
    ) async {
      // ⚠️ ES DEL CONTRATO: el servidor no tiene `DELETE` de domicilio y su `PUT` exige
      // los seis obligatorios. En el escritorio vaciarlo lo archivaba. Decirlo evita
      // que se descubra con un «Falta la calle.».
      await montar(tester, editando: true, domicilio: elDomicilio());
      await abrirPestana(tester, 'Domicilio');

      expect(
        find.textContaining('no se puede quitar desde aquí'),
        findsOneWidget,
      );
    });

    testWidgets('en CONSULTA el domicilio se lee como texto, no en cuadros', (
      tester,
    ) async {
      // 🚫 **ERA EL CUARTO PROBLEMA DEL DUEÑO**: «la vista se ve casi igual que la
      // edición». Diez `RisegTextField` apagados con el domicilio dentro parecen campos
      // que no te dejan tocar, no un domicilio.
      await montar(tester, domicilio: elDomicilio());
      await abrirPestana(tester, 'Domicilio');

      // NI UN SOLO CAMPO, y la calle con su número en una línea: nadie lee un domicilio
      // campo por campo.
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Av. Reforma 222'), findsOneWidget);
      expect(find.text('Juárez'), findsOneWidget);
    });

    testWidgets('escribir un domicilio nuevo va por PUT a su ruta', (
      tester,
    ) async {
      final r = await montar(tester, editando: true);
      await abrirPestana(tester, 'Domicilio');

      for (final (etiqueta, valor) in const [
        ('Calle', 'Av. Reforma'),
        ('Número exterior', '222'),
        ('Colonia', 'Juárez'),
        ('Municipio', 'Cuauhtémoc'),
        ('Estado', 'Ciudad de México'),
        ('Código postal', '06600'),
      ]) {
        await tester.enterText(campoDe(etiqueta), valor);
      }
      await tester.pumpAndSettle();

      // «GUARDAR» ESTÁ EN LA CABECERA, así que se pulsa desde cualquier pestaña.
      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();
      await darElMotivo(tester, 'Llegó su domicilio');

      final put = r.pedidas.firstWhere((p) => p.metodo == 'PUT');

      expect(put.url.path, endsWith('/clients/$clienteId/address'));
      expect(put.json['street'], 'Av. Reforma');
      expect(put.json['postalCode'], '06600');

      // Y NO SE MANDÓ EL `PATCH`: el cliente no cambió, sólo su domicilio.
      expect(delCliente(r.pedidas, 'PATCH'), isEmpty);
    });

    testWidgets('vaciar un domicilio existente NO se manda, y se explica', (
      tester,
    ) async {
      final r = await montar(
        tester,
        editando: true,
        domicilio: elDomicilio(),
      );
      await abrirPestana(tester, 'Domicilio');

      for (final etiqueta in const [
        'Calle',
        'Número exterior',
        'Colonia',
        'Municipio',
        'Estado',
        'Código postal',
        'País',
      ]) {
        await tester.enterText(campoDe(etiqueta), '');
      }
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();
      await darElMotivo(tester, 'Ya no aplica');

      expect(r.pedidas.where((p) => p.metodo == 'PUT'), isEmpty);
      expect(
        find.textContaining('no se puede quitar desde aquí'),
        findsWidgets,
      );
    });

    testWidgets(
      'si el cliente se guarda y el domicilio falla, se dice qué quedó',
      (tester) async {
        // ⚠️ SON DOS RUTAS Y NO HAY UNA QUE ESCRIBA LAS DOS COSAS EN UNA TRANSACCIÓN.
        // Callarlo dejaría a alguien reescribiendo el nombre que ya se guardó.
        //
        // ⚠️ **EL RECHAZO ES UNA REGLA QUE LA PANTALLA NO COMPRUEBA**, y eso es a
        // propósito desde el 11 de noviembre de 2026: lo que falta por capturar ya se
        // señala en su campo **sin ir al servidor**, así que vaciar la colonia ya no
        // produce ningún `PUT` y esta prueba mediría otra cosa. El tope de caracteres sí
        // lo impone sólo el servidor —la pantalla no duplica sus longitudes— y por eso
        // sirve para medir lo que esto mide: qué se dice cuando la segunda ruta falla.
        final r = await montar(
          tester,
          editando: true,
          domicilio: elDomicilio(),
          responder: (p) => p.metodo == 'PUT'
              ? http.Response(
                  elError(
                    'validation_error',
                    'La colonia admite hasta 120 caracteres.',
                  ),
                  400,
                )
              : null,
        );

        await tester.enterText(campoDe('Nombre comercial'), 'Sportium Norte');
        await abrirPestana(tester, 'Domicilio');
        await tester.enterText(campoDe('Colonia'), 'Juárez Centro');
        await tester.pumpAndSettle();

        await tester.tap(find.text('Guardar').first);
        await tester.pumpAndSettle();
        await darElMotivo(tester, 'Corrección');

        expect(delCliente(r.pedidas, 'PATCH'), hasLength(1));
        expect(
          find.textContaining('Se guardaron los datos del cliente, pero el '
              'domicilio no'),
          findsOneWidget,
        );
      },
    );

    testWidgets('🚫 lo que falta del domicilio se señala TODO, de un golpe', (
      tester,
    ) async {
      // 🚫 **LA FALLA DEL 11 DE NOVIEMBRE DE 2026 EN ESTA PANTALLA.** El domicilio iba
      // con `erroresPorCampo: const {}` y lo que faltaba se descubría **de uno en uno**
      // en el aviso del servidor, que contesta el primero que falta y para.
      final r = await montar(
        tester,
        editando: true,
        domicilio: elDomicilio(),
      );

      await abrirPestana(tester, 'Domicilio');
      await tester.enterText(campoDe('Estado'), '');
      await tester.enterText(campoDe('Código postal'), '');
      await tester.pumpAndSettle();

      // SE VUELVE A «GENERAL» A PROPÓSITO, para medir la pieza que el estilo B obligó a
      // añadir: guardar desde otra pestaña tiene que **abrir la del error**, o el aviso
      // se pintaría donde nadie está mirando.
      await abrirPestana(tester, 'General');
      await tester.tap(find.text('Guardar').first);
      await tester.pumpAndSettle();

      expect(find.text('Falta el estado.'), findsOneWidget);
      expect(find.text('Falta el código postal.'), findsOneWidget);

      // NI MOTIVO NI PETICIONES: preguntar el motivo de una corrección que no se va a
      // poder guardar es hacer escribir para nada.
      expect(find.text('Motivo de la corrección'), findsNothing);
      expect(r.pedidas.where((p) => p.metodo == 'PUT'), isEmpty);
      expect(delCliente(r.pedidas, 'PATCH'), isEmpty);
    });

  });

  // =========================================================================
  group('el estatus', () {
    testWidgets('el actual no se puede elegir', (tester) async {
      // Cambiarlo a sí mismo escribiría un evento en la bitácora que no cambió nada.
      await montar(tester);

      await tester.tap(find.text('Cambiar estatus'));
      await tester.pumpAndSettle();

      final activo = tester.widget<ListTile>(
        find.widgetWithText(ListTile, 'Activo'),
      );

      expect(activo.enabled, isFalse);
    });

    testWidgets('cambiarlo manda el estatus y el motivo, y avisa', (
      tester,
    ) async {
      final r = await montar(tester);

      await tester.tap(find.text('Cambiar estatus'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Suspendido'));
      await tester.pumpAndSettle();

      // LA ADVERTENCIA SALE ANTES DE CONFIRMAR, no después: un cliente que no está
      // activo no admite servicios nuevos.
      expect(
        find.textContaining('no se le pueden crear servicios nuevos'),
        findsOneWidget,
      );

      // Y NO PROMETE MÁS DE LO QUE PASA. El texto decía «ni editar los que tiene», que
      // contradice la decisión del dueño —se bloquea crear, no editar— y describía una
      // restricción que el servidor no aplica. Las dos mitades se afirman juntas: que
      // avise de lo que sí ocurre, y que no avise de lo que no.
      expect(find.textContaining('ni editar los que tiene'), findsNothing);
      expect(
        find.textContaining('se siguen pudiendo editar'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField).last, 'Dejó de pagar');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambiar el estatus'));
      await tester.pumpAndSettle();

      final patch = delCliente(r.pedidas, 'PATCH').single;

      expect(patch.json['status'], 'suspended');
      expect(patch.json['reason'], 'Dejó de pagar');
      expect(patch.json.containsKey('commercialName'), isFalse);

      // 🚫 **Y LA CONFIRMACIÓN NO LLEVA «EN»:** decía «quedó en suspendido», que es la
      // plantilla asomando —el estatus es un adjetivo del cliente, no un sitio donde se
      // queda—. Lo corrigió el dueño el 26-nov-2026, leyéndolo en pantalla.
      expect(find.text('El cliente quedó suspendido.'), findsOneWidget);
    });

    // =======================================================================
    // D-88 · EL CABLEADO DEL AVISO DE TERMINAR
    // =======================================================================
    //
    // ⚠️ ESTO ES LA MITAD QUE `aviso_de_terminar_cliente_test.dart` NO PUEDE MEDIR: allí se
    // afirma QUÉ DICE el aviso, y aquí que la pantalla LO PIDE Y LO ENSEÑA. Un aviso
    // perfecto que nadie llama pasa las dos suites en verde y no sale nunca — es la misma
    // forma de fallo que «dos suites verdes no prueban que el contrato cuadre».

    testWidgets('TERMINAR avisa de los servicios que siguen cobrando', (
      tester,
    ) async {
      // El caso del dueño, 26-nov-2026: terminó un cliente con un servicio Vigente de
      // $54,000 y la pantalla no dijo nada.
      ventanaAlta(tester);

      await montar(
        tester,
        // CON EL REPOSITORIO DE SERVICIOS, porque el aviso lo necesita: sin él la pantalla
        // dice «no se pudo comprobar», que es correcto y no es lo que esto mide.
        conSusServicios: true,
        importes: const [Monto(moneda: 'MXN', menores: 5400000)],
        servicios: [
          unServicio(
            codigo: 'SRV-000003',
            nombre: 'Vigilancia nocturna',
            estatus: 'active',
          ),
        ],
        // EL INDICADOR DEL SERVICIO se responde aparte del del cliente: comparten el final
        // de la ruta —los dos acaban en `/indicators`— y sin distinguirlos el del servicio
        // recibiría la forma del cliente.
        responder: (p) => p.url.path.contains('/services/')
            ? http.Response(
                jsonEncode({
                  'monthlyAmount': [
                    {'currency': 'MXN', 'totalMinor': 5400000},
                  ],
                  'seniorityMonths': 12,
                  'closingAmount': const [],
                }),
                200,
              )
            : null,
      );

      await tester.tap(find.text('Cambiar estatus'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Terminado'));
      await tester.pumpAndSettle();

      // ⚠️ SE AFIRMA SOBRE EL TEXTO DEL AVISO, no sobre la pantalla: el importe y el folio
      // SALEN TAMBIÉN en el encabezado y en la tarjeta de servicios que quedan detrás del
      // diálogo, así que un `findsOneWidget` sobre ellos mediría el fondo. Se busca por la
      // frase que sólo el aviso tiene y se lee lo que dice.
      final aviso = tester
          .widget<Text>(find.textContaining('no los termina'))
          .data!;

      expect(aviso, contains('3 servicios activos'));
      expect(aviso, contains('1 suspendido'));
      expect(aviso, contains(r'$54,000.00 MXN'));
      expect(aviso, contains('SRV-000003'));
      expect(aviso, contains('Vigilancia nocturna'));

      // ⚠️ **Y EL AVISO DE SIEMPRE SALE DETRÁS, EN EL MISMO TEXTO.** Lo había escrito al
      // revés —el de D-88 reemplazaba al genérico «porque dicen lo mismo»— y NO dicen lo
      // mismo: uno dice qué le **sigue** cobrando y el otro qué **ya no se podrá** hacer.
      // Taparlo perdía la única consecuencia que el estatus sí tiene. Dueño, 26-nov-2026.
      expect(aviso, contains('no se le pueden crear servicios nuevos'));

      // Y EN ESE ORDEN: primero el dinero vivo, después la consecuencia.
      expect(
        aviso.indexOf('no los termina'),
        lessThan(aviso.indexOf('no se le pueden crear servicios nuevos')),
        reason: 'el aviso de D-88 va PRIMERO',
      );
    });

    testWidgets('TERMINAR sin servicios deja SÓLO el aviso de siempre', (
      tester,
    ) async {
      // La otra mitad del punto 1: sin nada que cobrar no hay aviso de D-88, y el
      // genérico **no puede desaparecer con él**. Es el camino que se rompería si el
      // `switch` volviera a tratar los dos avisos como alternativas.
      ventanaAlta(tester);

      await montar(
        tester,
        conSusServicios: true,
        servicios: const [],
        // ⚠️ CERO Y CERO **EN LOS INDICADORES**, que es con lo que se decide el aviso: el
        // falso de siempre contesta 3 y 1, así que sin esto la lista vacía mediría otra
        // cosa —y de paso diría que el aviso sale de la lista, que no es verdad—.
        responder: (p) => p.url.path.endsWith('/indicators')
            ? http.Response(
                jsonEncode({
                  'activeServices': 0,
                  'suspendedServices': 0,
                  'monthlyAmount': const [],
                  'closingAmount': const [],
                }),
                200,
              )
            : null,
      );

      await tester.tap(find.text('Cambiar estatus'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Terminado'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('no se le pueden crear servicios nuevos'),
        findsOneWidget,
      );

      // Y NO SE INVENTA UN AVISO VACÍO: sin servicios no hay nada que enumerar, y un
      // fallo tampoco —los indicadores llegaron, y dijeron cero—.
      expect(find.textContaining('no los termina'), findsNothing);
      expect(find.textContaining('No se pudo comprobar'), findsNothing);
    });

    testWidgets('un servicio TERMINADO no sale en el aviso ni cuenta', (
      tester,
    ) async {
      // 🚫 LO QUE SE MIDE ES EL CÓDIGO, NO EL FALSO, y eso decide cómo está escrita: el
      // falso **honra el filtro de estatus igual que el servidor**, y a una petición SIN
      // filtro le contesta incluyendo un terminado. Así, el día que la pantalla deje de
      // filtrar, el terminado aparece en el aviso y esto falla. Un falso que devolviera
      // siempre lo mismo habría medido al falso.
      //
      // Y el conteo tampoco lo cuenta: la consulta del servidor es
      // `count(*) FILTER (WHERE status = 'active')` y `'suspended'`, así que un terminado
      // no entra en N — por eso los indicadores de abajo dicen 1 y 1, no 1 y 2.
      ventanaAlta(tester);

      http.Response listado(List<Map<String, Object?>> items) =>
          http.Response(jsonEncode({'items': items, 'nextCursor': null}), 200);

      final elTerminado = unServicio(
        codigo: 'SRV-000009',
        nombre: 'Servicio que ya acabó',
        id: '0193f0a0-0000-7000-8000-0000000000a9',
        estatus: 'terminated',
      );

      final r = await montar(
        tester,
        conSusServicios: true,
        importes: const [Monto(moneda: 'MXN', menores: 100000)],
        responder: (p) {
          final ruta = p.url.path;
          final estatus = p.url.queryParameters['status'];

          // El indicador del CLIENTE: 1 activo y 1 suspendido. El terminado no cuenta.
          if (ruta.contains('/clients/') && ruta.endsWith('/indicators')) {
            return http.Response(
              jsonEncode({
                'activeServices': 1,
                'suspendedServices': 1,
                'monthlyAmount': [
                  {'currency': 'MXN', 'totalMinor': 100000},
                ],
                'closingAmount': const [],
              }),
              200,
            );
          }

          // El indicador de un SERVICIO.
          if (ruta.contains('/services/') && ruta.endsWith('/indicators')) {
            return http.Response(
              jsonEncode({
                'monthlyAmount': [
                  {'currency': 'MXN', 'totalMinor': 50000},
                ],
                'seniorityMonths': 3,
                'closingAmount': const [],
              }),
              200,
            );
          }

          if (!ruta.endsWith('/services')) return null;

          return switch (estatus) {
            'active' => listado([
              unServicio(codigo: 'SRV-000003', nombre: 'Vigilancia'),
            ]),
            'suspended' => listado([
              unServicio(
                codigo: 'SRV-000004',
                nombre: 'Rondines',
                id: '0193f0a0-0000-7000-8000-0000000000a4',
                estatus: 'suspended',
              ),
            ]),
            // SIN FILTRO SE CONTESTA CON EL TERMINADO DENTRO, como el servidor: es la
            // trampa que esta prueba tiende.
            _ => listado([
              unServicio(codigo: 'SRV-000003', nombre: 'Vigilancia'),
              elTerminado,
            ]),
          };
        },
      );

      await tester.tap(find.text('Cambiar estatus'));
      await tester.pumpAndSettle();

      // ⚠️ SE PULSA EL `ListTile`, no el texto: «Terminado» sale TAMBIÉN como insignia del
      // servicio terminado en la tarjeta de servicios, así que `find.text` encuentra dos y
      // `tap` no sabe cuál. Lo destapó esta misma prueba al traer un terminado.
      await tester.tap(find.widgetWithText(ListTile, 'Terminado'));
      await tester.pumpAndSettle();

      final aviso = tester
          .widget<Text>(find.textContaining('no los termina'))
          .data!;

      expect(aviso, contains('SRV-000003'));
      expect(aviso, contains('SRV-000004'));

      // EL TERMINADO NO SALE...
      expect(aviso, isNot(contains('SRV-000009')));

      // ...Y NO CUENTA PARA «Y N MÁS»: con 1 + 1 contados y 2 enseñados, no falta ninguno.
      expect(aviso, isNot(contains('más')));

      // Y LA PRUEBA MIRA ADEMÁS LO QUE SE PIDIÓ, que es la propiedad de verdad: el aviso
      // pide los dos estatus POR SEPARADO y nunca el listado completo. Sin esto, un
      // cambio que pidiera todos y filtrara en la pantalla pasaría — y filtrar en la
      // pantalla una página paginada esconde filas sin decirlo (D-67).
      final pedidosDelAviso = r.pedidas
          .where((p) => p.url.path.endsWith('/services'))
          .map((p) => p.url.queryParameters['status'])
          .toList();

      expect(pedidosDelAviso, containsAll(<String?>['active', 'suspended']));
    });

    testWidgets('y SUSPENDER sigue con su aviso de siempre, sin pedir nada', (
      tester,
    ) async {
      // 🚫 EL AVISO DE D-88 ES SÓLO DE TERMINAR, y no por ahorrar: suspender es reversible
      // por diseño —«pausada… vuelve»— y su consecuencia ya está dicha. Lo que se afirma
      // aquí es que elegir Suspendido NO va a pedir indicadores ni listados.
      final r = await montar(tester);

      await tester.tap(find.text('Cambiar estatus'));
      await tester.pumpAndSettle();

      final antes = r.pedidas.length;

      await tester.tap(find.text('Suspendido'));
      await tester.pumpAndSettle();

      expect(r.pedidas.length, antes);
      expect(
        find.textContaining('no se le pueden crear servicios nuevos'),
        findsOneWidget,
      );
    });
  });

  // =========================================================================
  group('D-56 · el expediente declara lo que se perdería', () {
    testWidgets('en CONSULTA no hay nada que perder', (tester) async {
      // Los campos no se pueden tocar, así que una diferencia sólo podría venir de un
      // volcado a medias — y preguntar por eso sería preguntar por nada.
      final guardia = GuardiaDeSalida();

      await montar(tester, guardia: guardia, domicilio: elDomicilio());

      expect(guardia.hayCambiosSinGuardar, isFalse);
    });

    testWidgets('recién abierta la edición tampoco, con todo cargado', (
      tester,
    ) async {
      final guardia = GuardiaDeSalida();

      await montar(
        tester,
        guardia: guardia,
        editando: true,
        domicilio: elDomicilio(),
      );

      expect(
        guardia.hayCambiosSinGuardar,
        isFalse,
        reason: 'lo volcado es lo cargado: nadie ha escrito nada',
      );
    });

    testWidgets('escribir el nombre sí, y la pregunta nombra al cliente', (
      tester,
    ) async {
      final guardia = GuardiaDeSalida();

      await montar(tester, guardia: guardia, editando: true);

      await tester.enterText(campoDe('Nombre comercial'), 'Sportium Norte');
      await tester.pumpAndSettle();

      expect(guardia.hayCambiosSinGuardar, isTrue);

      // **EL NOMBRE GUARDADO Y NO EL DEL CAMPO**: a quien está renombrando, la pregunta
      // le hablaría de algo que todavía no existe con ese nombre.
      //
      // Y NOMBRA LO QUE SE DESCARTA, no «el expediente»: los contactos y las razones
      // sociales ya están escritos, cada uno por su ruta, y la frase lo dice para que la
      // pregunta no insinúe un deshacer que no existe.
      expect(
        guardia.queSePierde,
        'los datos del cliente Sportium: sus contactos y razones sociales ya están '
        'guardados',
      );
    });

    testWidgets('las secciones que se guardan solas lo DICEN, y «Guardar» dice su alcance', (
      tester,
    ) async {
      // LO QUE ESTO PROTEGE, y lo cazaron las pruebas en pantalla de C1: agregar un
      // contacto y pulsar «Cancelar» deja el contacto puesto. Es lo correcto —cada acto
      // tiene su ruta y no hay transacción que abarque la pantalla— y era justo lo que la
      // pantalla no decía.
      await montar(tester, editando: true);

      // ⚠️ **UNA POR PESTAÑA, y es el estilo B**: con los contactos y las razones
      // sociales en pestañas distintas, cada aviso vive donde está su sección. Antes
      // estaban las dos apiladas en la misma página.
      await abrirPestana(tester, 'Contactos');
      expect(find.textContaining('Se guarda al momento'), findsOneWidget);

      await abrirPestana(tester, 'Razones sociales');
      expect(find.textContaining('Se guarda al momento'), findsOneWidget);

      // Y EL ALCANCE DE «GUARDAR» SE LEE EN LAS CUATRO: vive bajo las pestañas, porque
      // el botón está en la cabecera y no al pie de una sola.
      //
      // ⚠️ **EN UNA LÍNEA, y nombrando lo que SÍ abarca** (12-nov-2026): la frase
      // enumeraba lo que no —«los contactos y las razones sociales ya están
      // guardados»— y era larga; nombrar las dos pestañas que espera dice lo mismo y se
      // lee de un vistazo.
      expect(
        find.text('«Guardar» aplica a General y Domicilio.'),
        findsOneWidget,
      );
    });

    testWidgets('en consulta las secciones avisan igual, porque se comportan igual', (
      tester,
    ) async {
      // LA OTRA MITAD DE LA DECISIÓN: no se esconden ni cambian en consulta. Si sólo
      // avisaran en edición, el aviso parecería una propiedad del modo y no de la
      // sección.
      await montar(tester, editando: false);

      await abrirPestana(tester, 'Contactos');
      expect(find.textContaining('Se guarda al momento'), findsOneWidget);

      await abrirPestana(tester, 'Razones sociales');
      expect(find.textContaining('Se guarda al momento'), findsOneWidget);

      // Y el alcance de «Guardar» NO sale, porque en consulta no hay botones que acotar.
      expect(find.textContaining('«Guardar» aplica'), findsNothing);
    });

    testWidgets('tocar el domicilio también cuenta', (tester) async {
      final guardia = GuardiaDeSalida();

      await montar(
        tester,
        guardia: guardia,
        editando: true,
        domicilio: elDomicilio(),
      );

      await abrirPestana(tester, 'Domicilio');
      await tester.enterText(campoDe('Colonia'), 'Roma Norte');
      await tester.pumpAndSettle();

      // ⚠️ **Y SIGUE CONTANDO AL CAMBIAR DE PESTAÑA**, que es lo que de verdad protege:
      // los controladores viven en el `State` de la pantalla, no en la pestaña, así que
      // lo escrito en Domicilio no se pierde ni deja de contar por irse a General.
      await abrirPestana(tester, 'General');

      expect(guardia.hayCambiosSinGuardar, isTrue);
    });

    testWidgets('escribir y deshacer NO es un cambio', (tester) async {
      // La trampa de D-56: una pregunta que sale por nada enseña a contestar el diálogo
      // sin leerlo.
      final guardia = GuardiaDeSalida();

      await montar(tester, guardia: guardia, editando: true);

      await tester.enterText(campoDe('Nombre comercial'), 'Sportiumm');
      await tester.pumpAndSettle();
      expect(guardia.hayCambiosSinGuardar, isTrue);

      await tester.enterText(campoDe('Nombre comercial'), 'Sportium');
      await tester.pumpAndSettle();
      expect(guardia.hayCambiosSinGuardar, isFalse);
    });
  });

  // =========================================================================
  group('el logotipo', () {
    testWidgets('elegirlo lo sube por PUT a la ruta del logotipo', (
      tester,
    ) async {
      final r = await montar(
        tester,
        selector: (_, {required donde, queReemplaza}) async =>
            LogotipoElegido(nombre: 'logo.png', bytes: Uint8List(8)),
        responder: (p) => p.metodo == 'PUT'
            ? http.Response(jsonEncode({'fileId': 'x'}), 200)
            : null,
      );

      await tester.tap(find.text('Editar logotipo'));
      await tester.pumpAndSettle();

      final put = r.pedidas.firstWhere((p) => p.metodo == 'PUT');

      expect(put.url.path, endsWith('/clients/$clienteId/logo'));
    });
  });

  // =========================================================================
  group('C4 · la sección de portales', () {
    testWidgets('SIN el permiso no hay tarjeta, ni apagada ni con un aviso', (
      tester,
    ) async {
      // 🔑 **NO HAY TARJETA, y es deliberado.** Quien no puede ver portales no tiene por
      // qué saber que este cliente tiene —ni cuántos—: una tarjeta apagada diría «aquí hay
      // algo que no te dejan ver», que es información sobre la credencial de otro.
      //
      // Es distinto de los botones DENTRO de la sección, que sí salen apagados con su
      // porqué: ahí la persona ya puede ver los portales, y lo que se le explica es por
      // qué no puede hacer una cosa concreta.
      final r = await montar(tester);

      expect(find.text('Portales'), findsNothing);

      // Y NO SE PIDIERON: sin permiso, la pantalla ni pregunta. Pedirlos para después no
      // pintarlos gastaría un 403 por cada cliente que alguien abra.
      expect(r.pedidas.where((p) => p.url.path.endsWith('/portals')), isEmpty);
    });

    testWidgets('con el permiso la tarjeta existe y pide los portales', (
      tester,
    ) async {
      final r = await montar(tester, puedeVerPortales: true);

      expect(find.text('Portales'), findsOneWidget);

      expect(
        r.pedidas.where((p) => p.url.path.endsWith('/portals')),
        isNotEmpty,
      );
    });

    testWidgets('y ya NO dice «Próximamente»', (tester) async {
      // La tarjeta de espera existió hasta C4, y esta prueba es la que impide que vuelva:
      // un `_LlegaDespues` reintroducido por copiar otra pantalla pasaría desapercibido.
      final r = await montar(tester, puedeVerPortales: true);

      expect(find.text('Próximamente.'), findsNothing);
      expect(r.pedidas, isNotEmpty);
    });
  });

  // =========================================================================
  group('el importe, en pantalla', () {
    test('los centavos van con dos dígitos siempre', () {
      expect(const Monto(moneda: 'MXN', menores: 5).enPantalla, r'$0.05 MXN');
      expect(const Monto(moneda: 'MXN', menores: 50).enPantalla, r'$0.50 MXN');
      expect(const Monto(moneda: 'MXN', menores: 100).enPantalla, r'$1.00 MXN');
    });

    test('los miles van con coma, y no sobra ninguna', () {
      expect(
        const Monto(moneda: 'MXN', menores: 100000).enPantalla,
        r'$1,000.00 MXN',
      );
      expect(
        const Monto(moneda: 'MXN', menores: 99999).enPantalla,
        r'$999.99 MXN',
      );
      expect(
        const Monto(moneda: 'MXN', menores: 123456789).enPantalla,
        r'$1,234,567.89 MXN',
      );
    });

    test('un negativo lleva el signo delante y no parte los centavos', () {
      // Dart define el resto de un negativo de una forma que no es la que se espera al
      // partir pesos y centavos por separado, así que el signo se saca antes.
      expect(
        const Monto(moneda: 'MXN', menores: -12350).enPantalla,
        r'-$123.50 MXN',
      );
    });

    test('cero es cero, y eso lo decide quien lo pinta', () {
      // El modelo sabe escribir un cero; **la pantalla decide no pintarlo** cuando la
      // lista viene vacía, porque vacía no es cero.
      expect(const Monto(moneda: 'MXN', menores: 0).enPantalla, r'$0.00 MXN');
    });
  });
}

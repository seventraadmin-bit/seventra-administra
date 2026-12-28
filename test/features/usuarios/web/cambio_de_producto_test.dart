// CU-3 · CAMBIAR ENTRE ADMINISTRA Y CUMPLE DESDE CONFIGURACIÓN, que es de los dos.
//
// El dueño lo vio el 23-dic-2026: estando en Configuración, tocar «Administra» no hacía
// nada —el menú se quedaba en Cumple—, porque la última dirección de Administra también
// era Configuración y esa dirección no dice de qué producto es. El arnés es el mismo de
// campana_navega_test: el portón de verdad dentro del router de verdad.
// LA CAMPANA, DENTRO DEL ROUTER DE VERDAD Y DEL PORTÓN DE VERDAD.
//
// ===========================================================================
// 🚫 POR QUÉ EXISTE: LA SUITE ESTABA VERDE Y EN PANTALLA NO PASABA NADA
// ===========================================================================
//
// El dueño probando el 13 de noviembre de 2026 abrió la campana, pulsó la fila de un
// servicio por terminar y **no pasó nada**. Pulsó «Ver en su listado» y tampoco. Y
// `campana_de_avisos_test.dart` estaba verde con ocho pruebas, una de ellas titulada
// «una fila ABRE SU DESTINO».
//
// **Lo que aquella prueba medía era que se LLAMA a `alAbrir`**, con un contador por
// destino. Eso es la mitad: lo que la campana hace de verdad es `context.go(...)` a una
// dirección **que el portón compone**, y la dirección estaba mal — `comercial/servicios`
// en vez de `/comercial/servicios`, sin la barra inicial—. Una dirección relativa no casa
// con ninguna ruta, así que go_router no movía nada.
//
// ⚠️ **UN CONTADOR NO ES UN DESTINO.** Mientras la prueba inventara el `alAbrir`, el
// `alAbrir` de verdad podía decir cualquier cosa. Por eso aquí no se inventa nada: se
// monta **el portón** —que es quien compone las direcciones— dentro **del router**, se
// pulsa la fila como la pulsa una persona, y se mira **dónde acabó la dirección**.
//
// Es el mismo cruce que ya costó la falla del 11 de noviembre en el alta de servicios:
// dos suites verdes a los dos lados de la pieza que fallaba.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/app/shell/router_web.dart';
import 'package:riseg_one/app/shell/widgets/app_sidebar.dart';
import 'package:riseg_one/app/theme/modo_de_tema_web.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/company/almacen_company_recordada.dart';
import 'package:riseg_one/core/company/company_api.dart';
import 'package:riseg_one/core/company/company_remota.dart';
import 'package:riseg_one/core/company/gestor_de_company.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/design_system/components/riseg_button.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/cobro_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/cuentas_por_cobrar_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/complementos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/pagos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/documentos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/festivos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/finanzas_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/reportes_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/condiciones_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/servicios_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/areas_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/cuentas_bancarias_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/empresas_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/expedientes_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/logotipo_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/puestos_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/sucursales_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/datos/empleados_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/usuarios/web/datos/usuarios_repositorio_http.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';
import 'package:riseg_one/features/usuarios/web/porton_web.dart';

import '../../finanzas/web/complementos_de_prueba.dart';
import '../../finanzas/web/cuentas_de_prueba.dart';
import '../../finanzas/web/documentos_de_prueba.dart';

const _empresa = '0193f0a0-0000-7000-8000-0000000000e1';
const _organizacion = '0193f0a0-0000-7000-8000-0000000000aa';
const _cliente = '0193f0a0-0000-7000-8000-0000000000c1';
const _servicio = '0193f0a0-0000-7000-8000-0000000000a1';

class _SinSesion implements AlmacenSesionRemota {
  CredencialRemota? _guardada;

  @override
  Future<CredencialRemota?> leer() async => _guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async =>
      _guardada = credencial;

  @override
  Future<void> borrar() async => _guardada = null;
}

class _SinPreferencia implements AlmacenCompanyRecordada {
  const _SinPreferencia();

  @override
  Future<String?> leer() async => null;

  @override
  Future<void> escribir(String companyId) async {}

  @override
  Future<void> borrar() async {}
}

void main() {
  /// Las direcciones que el servidor de mentira recibió, **en orden**: con ellas se
  /// comprueba que «Ver todos» no sólo cambia la dirección, sino que la pantalla a la que
  /// lleva pide **lo mismo que la campana contó**.
  late List<Uri> pedidas;

  /// Si el servidor de mentira tiene un contrato por atender.
  late bool conContrato;

  /// Si hay documentos, cuentas y complementos que avisar. Con qué permisos se entra.
  late bool conCobranza;
  late List<String> permisos;

  MockClient elServidor() => MockClient((peticion) async {
    pedidas.add(peticion.url);

    final ruta = peticion.url.path;

    http.Response json(String cuerpo, [int estado = 200]) => http.Response(
      cuerpo,
      estado,
      headers: const {'content-type': 'application/json'},
    );

    if (ruta.endsWith('/auth/login')) {
      return json('''
        {
          "accessToken": "token-de-prueba",
          "refreshToken": "refresco-de-prueba",
          "identityId": "0193f0a0-0000-7000-8000-000000000001",
          "sessionId": "0193f0a0-0000-7000-8000-000000000002",
          "accessExpiresAt": "2099-01-01T00:00:00Z",
          "refreshExpiresAt": "2099-01-01T00:00:00Z",
          "displayName": "Usuario de prueba",
          "email": "prueba@ejemplo.mx"
        }
      ''');
    }

    if (ruta.endsWith('/companies')) {
      return json('''
        [{
          "companyId": "$_empresa",
          "organizationId": "$_organizacion",
          "companyName": "RISEG Servicios",
          "organizationName": "Grupo RISEG",
          "role": "maestro",
          "status": "activa"
        }]
      ''');
    }

    if (ruta.endsWith('/context')) {
      return json('''
        {
          "companyId": "$_empresa",
          "organizationId": "$_organizacion",
          "companyName": "RISEG Servicios",
          "companyStatus": "active",
          "organizationName": "Grupo RISEG",
          "role": "maestro",
          "isMaestro": true,
          "restricted": false,
          "enabledModules": ["clients_services", "cumple_contratante"],
          "effectivePermissions": ${jsonEncode(permisos)}
        }
      ''');
    }

    if (conCobranza && ruta.endsWith('/billing/documents')) {
      return json(
        jsonEncode({
          'items': [
            // EL DE MAÑANA NO SE AVISA: todavía no toca.
            for (final (id, faltan) in [('d1', -3), ('d2', 0), ('d3', 1)])
              renglonEnJson(id: id, cliente: 'Cliente $id', faltan: faltan),
          ],
          'nextCursor': null,
        }),
      );
    }

    if (conCobranza && ruta.endsWith('/billing/receivables')) {
      return json(
        jsonEncode({
          'items': [
            cuentaPorCobrarEnJson(id: 'x1', cliente: 'Torre Norte', faltan: -39),
            cuentaPorCobrarEnJson(id: 'x2', cliente: 'Plaza Sur', estado: 'por_vencer', faltan: 7),
            cuentaPorCobrarEnJson(id: 'x3', cliente: 'Lejana', estado: 'por_vencer', faltan: 8),
          ],
          'nextCursor': null,
        }),
      );
    }

    if (conCobranza && ruta.endsWith('/complements/pending')) {
      return json(
        jsonEncode({
          'items': [pendienteEnJson()],
          'nextCursor': null,
        }),
      );
    }

    if (conContrato && ruta.endsWith('/contracts/attention')) {
      return json('''
        [{
          "contract": {
            "id": "0193f0a0-0000-7000-8000-0000000000d1",
            "clientId": "$_cliente",
            "code": "CTR-000006",
            "title": "Vigilancia",
            "status": "active",
            "temporalCondition": "expired",
            "signedOn": "2025-12-15",
            "startsOn": "2026-01-01",
            "endsOn": "2026-11-30",
            "effectiveEndDate": "2026-11-30",
            "noticeDate": "2026-12-21",
            "noticeDays": 30,
            "updatedAt": "2026-01-01T12:00:00Z"
          },
          "clientName": "Sportium",
          "serviceCount": 3,
          "uncoveredServiceCount": 3,
          "reason": "without_contract",
          "reasonDate": "2026-11-30"
        }]
      ''');
    }

    // LA FICHA DEL SERVICIO, que es a donde tiene que llevar la fila.
    if (ruta.endsWith('/services/$_servicio')) {
      return json('''
        {
          "id": "$_servicio",
          "clientId": "$_cliente",
          "code": "SRV-000001",
          "name": "PRUEBA AAAA",
          "serviceTypeId": "0193f0a0-0000-7000-8000-0000000000b1",
          "status": "active",
          "temporalCondition": "ending",
          "startedOn": "2024-03-01",
          "endedOn": "2026-11-18",
          "notes": null,
          "supervisorEmployeeId": null,
          "administrativeBranchId": null,
          "responsibleContactId": null,
          "fiscalEntityId": null,
          "createdAt": "2024-03-01T12:00:00Z",
          "updatedAt": "2026-11-01T12:00:00Z"
        }
      ''');
    }

    // EL LISTADO: una fila, la misma que avisa.
    if (ruta.endsWith('/services')) {
      return json('''
        {
          "items": [{
            "id": "$_servicio",
            "clientId": "$_cliente",
            "code": "SRV-000001",
            "name": "PRUEBA AAAA",
            "serviceTypeId": "0193f0a0-0000-7000-8000-0000000000b1",
            "status": "active",
            "temporalCondition": "ending",
            "startedOn": "2024-03-01",
            "endedOn": "2026-11-18",
            "clientCommercialName": "Sportium",
            "clientHasLogo": false,
            "clientLogoFileId": null,
            "location": "Naucalpan, Estado de México"
          }],
          "nextCursor": null
        }
      ''');
    }

    if (ruta.endsWith('/clients/$_cliente')) {
      return json('''
        {
          "id": "$_cliente",
          "code": "CLI-000001",
          "commercialName": "Sportium",
          "status": "active",
          "relationshipStartedOn": "2024-01-01",
          "notes": null,
          "createdAt": "2024-01-01T12:00:00Z",
          "updatedAt": "2024-01-01T12:00:00Z"
        }
      ''');
    }

    // LO QUE NO SE NOMBRA RESPONDE VACÍO EN VEZ DE 404: lo que esta prueba mide es a
    // dónde lleva la campana, no cómo se queja una tarjeta sin datos.
    if (ruta.endsWith('/logo')) return http.Response('', 404);
    if (ruta.endsWith('/membership')) return http.Response('', 404);
    if (ruta.endsWith('/indicators') || ruta.endsWith('/address')) {
      return http.Response('', 404);
    }

    return json('{"items": [], "nextCursor": null}');
  });

  /// Monta **el portón de verdad dentro del router de verdad**, con sesión y empresa
  /// resueltas, y devuelve el router para poder mirar la dirección.
  Future<GoRouter> montar(WidgetTester tester, {bool porLaEntrada = false}) async {
    tester.view.physicalSize = const Size(1600, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final desnudo = ApiClient(
      config: ApiConfig.resolve(raw: 'http://localhost:5199').when(
        ok: (c) => c,
        failure: (f) => throw StateError(f.message),
      ),
      cliente: elServidor(),
      logger: AppLogger.console(),
    );

    final sesion = GestorDeSesion(
      api: AuthApi(desnudo),
      almacen: _SinSesion(),
      logger: AppLogger.console(),
    );
    addTearDown(sesion.dispose);

    final autenticado = ApiClientAutenticado(cliente: desnudo, gestor: sesion);

    final company = GestorDeCompany(
      api: CompanyApi(autenticado),
      almacen: const _SinPreferencia(),
      logger: AppLogger.console(),
    );
    addTearDown(company.dispose);

    final guardia = GuardiaDeSalida();

    final router = construirRouterWeb(
      guardia: guardia,
      porton: PortonWeb(
        guardia: guardia,
        modoDeTema: ModoDeTemaWeb(),
        gestorDeSesion: sesion,
        gestorDeCompany: company,
        repositorioDeLogotipos: LogotipoRepositorioHttp(autenticado),
        repositorioDeAreas: AreasRepositorioHttp(autenticado),
        repositorioDeClientes: ClientesRepositorioHttp(autenticado),
        repositorioDeContratos: ContratosRepositorioHttp(autenticado),
        repositorioDeCobro: CobroRepositorioHttp(autenticado),
        repositorioDeDocumentos: DocumentosRepositorioHttp(autenticado),
        repositorioDeCuentasPorCobrar: CuentasPorCobrarRepositorioHttp(autenticado),
        repositorioDePagos: PagosRepositorioHttp(autenticado),
        repositorioDeComplementos: ComplementosRepositorioHttp(autenticado),
        repositorioDeFinanzas: FinanzasRepositorioHttp(autenticado),
        repositorioDeReportes: ReportesRepositorioHttp(autenticado),
        repositorioDeFestivos: FestivosRepositorioHttp(autenticado),
        repositorioDeCuentas: CuentasBancariasRepositorioHttp(autenticado),
        repositorioDeCondiciones: CondicionesRepositorioHttp(autenticado),
        repositorioDeEmpresas: EmpresasRepositorioHttp(autenticado),
        repositorioDeExpedientes: ExpedientesRepositorioHttp(autenticado),
        repositorioDePuestos: PuestosRepositorioHttp(autenticado),
        repositorioDeServicios: ServiciosRepositorioHttp(autenticado),
        repositorioDeSucursales: SucursalesRepositorioHttp(autenticado),
        repositorioDeUsuarios: UsuariosRepositorioHttp(autenticado),
        repositorioDeEmpleados: EmpleadosRepositorioHttp(autenticado),
        repositorioDePersonal: PersonalRepositorioHttp(autenticado),
      ),
      gestores: losDosGestores(
        sesion.estadoObservable,
        company.estadoObservable,
      ),
      autoridad: () {
        final estado = company.estado;

        return estado is CompanyActiva
            ? (
                esMaestro: estado.contexto.isMaestro,
                permisos: estado.contexto.effectivePermissions,
              )
            : null;
      },
    );

    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        theme: MarcaSeventra.tema(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );

    await tester.pump();

    // ENTRADA Y SEGURIDAD · por la pantalla de entrada, como entra una persona: así el
    // portón sabe que acaba de entrar y pregunta «¿A dónde entras?».
    if (porLaEntrada) {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      final campos = find.byType(EditableText);
      await tester.enterText(campos.at(0), 'prueba@ejemplo.mx');
      await tester.enterText(campos.at(1), 'Contrasena-de-prueba-1');
      await tester.tap(find.widgetWithText(RisegButton, 'Iniciar sesión'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      return router;
    }

    final entrada = await sesion.iniciarSesion(
      email: 'prueba@ejemplo.mx',
      password: 'Contrasena-de-prueba-1',
    );

    entrada.when(
      ok: (_) {},
      failure: (f) => throw StateError('el login de prueba falló: ${f.message}'),
    );

    // SIN `pumpAndSettle`: mientras se resuelve la empresa el portón enseña una rueda, que
    // es una animación infinita. Se avanza cuadro a cuadro.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    return router;
  }

  setUp(() {
    pedidas = [];
    conContrato = false;
    conCobranza = false;
    permisos = ['clients_services.read', 'cumple.proveedores.ver'];
  });

  Future<void> esperar(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Finder enElMenu(String nombre) =>
      find.descendant(of: find.byType(AppSidebar), matching: find.text(nombre));

  Future<void> cambiarA(WidgetTester tester, String producto) async {
    await tester.tap(find.descendant(of: find.byKey(const Key('cambio_de_producto')), matching: find.text(producto)));
    await esperar(tester);
  }

  testWidgets('desde Configuración se va y se vuelve entre los dos productos', (tester) async {
    final router = await montar(tester);

    router.go('/configuracion');
    await esperar(tester);
    expect(enElMenu('Comercial'), findsOneWidget, reason: 'empieza en Administra');

    await cambiarA(tester, 'Cumple');
    expect(enElMenu('Proveedores'), findsOneWidget);
    expect(enElMenu('Comercial'), findsNothing);

    router.go('/configuracion');
    await esperar(tester);
    expect(enElMenu('Proveedores'), findsOneWidget, reason: 'Configuración no cambia de producto');

    // EL CASO DEL DUEÑO: las dos últimas direcciones son Configuración.
    await cambiarA(tester, 'Administra');
    expect(enElMenu('Comercial'), findsOneWidget);
    expect(enElMenu('Proveedores'), findsNothing);

    await cambiarA(tester, 'Cumple');
    expect(enElMenu('Proveedores'), findsOneWidget);
    expect(enElMenu('Comercial'), findsNothing);
  });

  // ENTRADA Y SEGURIDAD (imagen m2) · con los dos productos, al entrar se pregunta una
  // vez a dónde; al recargar (sesión ya abierta) no.
  testWidgets('al entrar con los dos productos pregunta «¿A dónde entras?» y lleva a Cumple', (tester) async {
    await montar(tester, porLaEntrada: true);

    expect(find.byKey(const Key('eleccion_de_producto')), findsOneWidget);
    expect(find.byKey(const Key('eleccion_administra')), findsOneWidget);

    await tester.tap(find.byKey(const Key('eleccion_cumple')));
    await esperar(tester);

    expect(find.byKey(const Key('eleccion_de_producto')), findsNothing);
    expect(enElMenu('Proveedores'), findsOneWidget);
    expect(enElMenu('Comercial'), findsNothing);
  });

  testWidgets('con la sesión ya abierta no se pregunta', (tester) async {
    await montar(tester);
    await esperar(tester);
    expect(find.byKey(const Key('eleccion_de_producto')), findsNothing);
  });
}

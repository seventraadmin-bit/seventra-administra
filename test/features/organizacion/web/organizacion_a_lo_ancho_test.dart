// ORGANIZACIÓN A LO ANCHO — Etapa 15 (el rediseño de la sección)
//
// LO QUE ESTE ARCHIVO FIJA:
//
//  1. las cinco pantallas —la ficha de la empresa, sucursales, puestos, áreas y
//     cuentas— se arman a 1440 de ancho y a 420 (un teléfono) SIN UNA EXCEPCIÓN. Un
//     desbordamiento de Flutter es una excepción, así que esto también vigila que nada
//     se salga de su caja cuando la pantalla se angosta;
//  2. el selector de color de «Tus documentos»: enseña el que está guardado, al elegir
//     otro manda `documentColor` al servidor, al volver a abrir se lee el guardado, y
//     sin permiso de editar no cambia nada;
//  3. cada sucursal de la lista enseña el domicilio y el horario que manda el servidor.
//
// Las pruebas de lo que cada pantalla HACE —alta, edición, choques, permisos— siguen en
// sus archivos de siempre; aquí sólo se mira que el aspecto nuevo no rompa al armarse.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/app/shell/apartados_web.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/company/almacen_company_recordada.dart';
import 'package:riseg_one/core/company/company_api.dart';
import 'package:riseg_one/core/company/gestor_de_company.dart';
import 'package:riseg_one/core/company/logotipos_de_empresa.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/organizacion/web/datos/areas_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/cuentas_bancarias_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/empresas_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/expedientes_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/logotipo_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/puestos_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/datos/sucursales_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/modelos/color_de_documentos.dart';
import 'package:riseg_one/features/organizacion/web/modelos/expediente.dart';
import 'package:riseg_one/features/organizacion/web/modelos/sucursal.dart';
import 'package:riseg_one/features/organizacion/web/presentation/areas_web_screen.dart';
import 'package:riseg_one/features/organizacion/web/presentation/cuentas_bancarias_web_screen.dart';
import 'package:riseg_one/features/organizacion/web/presentation/empresa_ficha.dart';
import 'package:riseg_one/features/organizacion/web/presentation/empresas_web_screen.dart';
import 'package:riseg_one/features/organizacion/web/presentation/puestos_web_screen.dart';
import 'package:riseg_one/features/organizacion/web/presentation/sucursales_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

/// La preferencia de empresa, **sin tocar las de verdad del navegador**.
class _AlmacenCompanyEnMemoria implements AlmacenCompanyRecordada {
  const _AlmacenCompanyEnMemoria();

  @override
  Future<String?> leer() async => null;

  @override
  Future<void> escribir(String companyId) async {}

  @override
  Future<void> borrar() async {}
}

/// Los dos anchos que importan: el escritorio de siempre y un teléfono.
const anchosDeOrganizacion = [1440.0, 420.0];

/// Todo permitido: así aparecen TODOS los botones, que son los que más estorban al
/// angostarse la pantalla.
const _todo = CapacidadesDeModulo(
  puedeVer: true,
  puedeCrear: true,
  puedeModificar: true,
  puedeArchivar: true,
);

const _areas = [
  {'id': 'a1', 'code': 'OPE', 'name': 'Operaciones', 'status': 'activa'},
  {'id': 'a2', 'code': 'ADM', 'name': 'Administración', 'status': 'activa'},
  {'id': 'a3', 'code': 'COM', 'name': 'Comercial', 'status': 'activa'},
  {'id': 'a4', 'code': 'LOG', 'name': 'Logística', 'status': 'inactiva'},
];

Map<String, Object?> _puesto(
  String id,
  String area,
  String nombre, {
  String tipo = 'operativo',
  int? nivel = 3,
  String? descripcion,
  String estado = 'activa',
}) => {
  'id': id,
  'areaId': area,
  'code': 'PUE-$id',
  'name': nombre,
  'kind': tipo,
  'hierarchyLevel': nivel,
  'description': descripcion,
  'status': estado,
};

final _puestos = [
  _puesto('0001', 'a1', 'Guardia de seguridad', descripcion: 'Vigilancia en sitio del cliente'),
  _puesto('0002', 'a1', 'Supervisor de zona', nivel: 2),
  _puesto('0003', 'a1', 'Jefe de turno con un nombre bastante largo para el teléfono'),
  _puesto('0004', 'a2', 'Contador', tipo: 'administrativo', nivel: null),
  _puesto('0005', 'a2', 'Auxiliar de nómina', tipo: 'administrativo'),
  _puesto('0006', 'a3', 'Ejecutivo de cuenta', tipo: 'administrativo', nivel: 4),
  _puesto('0007', 'a1', 'Escolta', estado: 'inactiva'),
];

const _tipos = [
  {'id': 't1', 'code': 'MAT', 'name': 'Matriz', 'status': 'activa'},
  {'id': 't2', 'code': 'BOD', 'name': 'Bodega', 'status': 'activa'},
  {'id': 't3', 'code': 'OFI', 'name': 'Oficina', 'status': 'activa'},
];

Map<String, Object?> _sucursal(
  String id,
  String nombre, {
  String? tipo = 't3',
  String estado = 'activa',
  String operativo = 'operando',
  String? domicilio,
  String? horario,
}) => {
  'id': id,
  'code': 'SUC-$id',
  'name': nombre,
  'branchTypeId': tipo,
  'status': estado,
  'operationalStatus': operativo,
  'addressLine': domicilio,
  'scheduleSummary': horario,
};

final _sucursales = [
  _sucursal(
    '0001',
    'Matriz Toluca',
    tipo: 't1',
    domicilio: 'Av. Hidalgo 210, Toluca, Estado de México',
    horario: 'Lun a vie 9:00–18:00 · Sáb 9:00–14:00',
  ),
  _sucursal('0002', 'Bodega Lerma', tipo: 't2'),
  _sucursal('0003', 'Oficina Metepec'),
  _sucursal('0004', 'Oficina Querétaro con nombre largo', operativo: 'cerrada_temporalmente'),
  _sucursal('0005', 'Sin tipo todavía', tipo: null),
  _sucursal('0006', 'Oficina vieja', estado: 'inactiva'),
];

Map<String, Object?> _cuenta(
  String id,
  String alias,
  String banco,
  String ultimos, {
  String moneda = 'MXN',
  int servicios = 0,
  String estado = 'activa',
}) => {
  'id': id,
  'alias': alias,
  'bank': banco,
  'lastFour': ultimos,
  'currency': moneda,
  'status': estado,
  'services': servicios,
};

final _cuentas = [
  _cuenta('b1', 'Cobros BBVA', 'BBVA', '7897', servicios: 3),
  _cuenta('b2', 'Nómina Banorte', 'Banorte', '1204', servicios: 1),
  _cuenta('b3', 'Dólares', 'Santander', '5530', moneda: 'USD'),
  _cuenta('b4', 'Cuenta vieja', 'HSBC', '0091', estado: 'inactiva'),
];

/// El expediente de la empresa como lo manda el servidor.
Map<String, Object?> expedienteEnJson({String? color, int version = 1}) => {
  'companyId': empresaDePrueba,
  'name': 'RISEG Seguridad Privada',
  'legalName': 'Seguridad Privada RISEG S.A. de C.V.',
  'taxId': 'SPR950101AB1',
  'legalRep': 'Juan Pérez Gómez',
  'slogan': 'Tu tranquilidad, nuestro compromiso',
  'fiscalRegimeCode': '601',
  'address': {
    'street': 'Av. Hidalgo',
    'exteriorNumber': '10',
    'interiorNumber': null,
    'neighborhood': 'Centro',
    'municipality': 'Toluca',
    'state': 'Estado de México',
    'postalCode': '50000',
    'country': 'México',
  },
  'contact': {
    'phone': '7221234567',
    'email': 'contacto@riseg.mx',
    'website': 'riseg.mx',
  },
  'profileVersion': version,
  'fiscalCardReady': true,
  'documentColor': color,
};

/// Un servidor de mentira que contesta TODO lo de Organización.
///
/// Las escrituras se apuntan en [escritas] y el PUT del expediente devuelve lo que se
/// le mandó, como el de verdad: así la pantalla ve el color que se guardó. **Y LO
/// RECUERDA**: el siguiente GET del expediente trae el color guardado, como el servidor
/// de la etapa 15.
Future<ApiClientAutenticado> servidorDeOrganizacion({
  List<http.Request>? escritas,
  String? colorGuardado,
}) {
  var color = colorGuardado;
  var version = 1;

  return apiDePrueba((p) {
    final ruta = p.url.path;

    if (p.method != 'GET') {
      escritas?.add(p);

      if (ruta.endsWith('/profile')) {
        final cuerpo = jsonDecode(p.body) as Map<String, dynamic>;
        // NULO ES «NO LO TOQUES», como en el servidor.
        color = cuerpo['documentColor'] as String? ?? color;
        version = (cuerpo['profileVersion'] as int) + 1;
        return enJson(expedienteEnJson(color: color, version: version));
      }

      return enJson(const {'code': 'no_deberia_pedirse'}, 404);
    }

    if (ruta.endsWith('/logo')) {
      return enJson(const {'code': 'logo_missing', 'message': 'Sin logotipo.'}, 404);
    }
    if (ruta.endsWith('/fiscal-regimes')) {
      return enJson(const [
        {
          'code': '601',
          'name': 'General de Ley Personas Morales',
          'personaFisica': false,
          'personaMoral': true,
          'selectable': true,
        },
      ]);
    }
    if (ruta.endsWith('/profile')) {
      return enJson(expedienteEnJson(color: color, version: version));
    }
    if (ruta.endsWith('/areas')) return enJson(_areas);
    if (ruta.endsWith('/positions')) return enJson(_puestos);
    if (ruta.endsWith('/branch-types')) return enJson(_tipos);
    if (ruta.endsWith('/branches')) return enJson(_sucursales);
    if (ruta.endsWith('/bank-accounts')) return enJson(_cuentas);
    if (ruta.endsWith('/banks')) {
      return enJson(const [
        {'code': '012', 'name': 'BBVA'},
      ]);
    }

    return enJson(const <Object>[]);
  });
}

/// Pone la ventana de [ancho] y la deja como estaba al terminar.
///
/// El alto es GENEROSO a propósito: las listas van en un `SingleChildScrollView`, así
/// que se arman enteras aunque no quepan, y lo que se vigila es lo ancho.
void ventanaDe(WidgetTester tester, double ancho, {double alto = 2400}) {
  tester.view.physicalSize = Size(ancho, alto);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _montar(
  WidgetTester tester,
  Widget pantalla,
  Widget Function(Widget) envolver,
) async {
  await tester.pumpWidget(
    envolver(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MarcaSeventra.tema(),
        // DENTRO DE UN `Scaffold`, como en la aplicación: el marco lo pone.
        home: Scaffold(body: pantalla),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _tal(Widget w) => w;

/// La pestaña Empresa entera, con sus cuatro cuadros de cifras.
Future<void> montarEmpresa(
  WidgetTester tester,
  ApiClientAutenticado api, {
  bool puedeEditar = true,
  Widget Function(Widget) envolver = _tal,
}) async {
  final gestorDeCompany = GestorDeCompany(
    api: CompanyApi(api),
    almacen: const _AlmacenCompanyEnMemoria(),
    logger: AppLogger.console(),
  );
  addTearDown(gestorDeCompany.dispose);

  await _montar(
    tester,
    EmpresasWebScreen(
      repositorio: ExpedientesRepositorioHttp(api),
      logotipos: LogotipoRepositorioHttp(api),
      gestorDeCompany: gestorDeCompany,
      empresaActivaId: empresaDePrueba,
      puedeEditar: puedeEditar,
      guardia: GuardiaDeSalida(),
      organizationId: '0193f0a0-0000-7000-8000-0000000000aa',
      repositorioDeEmpresas: EmpresasRepositorioHttp(api),
      cacheDeLogotipos: LogotiposDeEmpresa((_) async => null),
      editando: false,
      administrando: false,
      alIrADentro: (_) {},
      repositorioDeSucursales: SucursalesRepositorioHttp(api),
      repositorioDePuestos: PuestosRepositorioHttp(api),
      repositorioDeAreas: AreasRepositorioHttp(api),
      repositorioDeCuentas: CuentasBancariasRepositorioHttp(api),
    ),
    envolver,
  );
}

Future<void> montarSucursales(
  WidgetTester tester,
  ApiClientAutenticado api, {
  Widget Function(Widget) envolver = _tal,
}) => _montar(
  tester,
  SucursalesWebScreen(
    repositorio: SucursalesRepositorioHttp(api),
    repositorioDeExpedientes: ExpedientesRepositorioHttp(api),
    empresaId: empresaDePrueba,
    esMaestro: true,
    capacidades: _todo,
    puedeEditarExpedientes: true,
    viendoTipos: false,
    expedienteDe: null,
    alVerTipos: (_) {},
    alVerExpediente: (_) {},
    guardia: GuardiaDeSalida(),
  ),
  envolver,
);

Future<void> montarPuestos(
  WidgetTester tester,
  ApiClientAutenticado api, {
  Widget Function(Widget) envolver = _tal,
}) => _montar(
  tester,
  PuestosWebScreen(
    repositorio: PuestosRepositorioHttp(api),
    repositorioDeAreas: AreasRepositorioHttp(api),
    empresaId: empresaDePrueba,
    esMaestro: true,
    capacidades: _todo,
    guardia: GuardiaDeSalida(),
  ),
  envolver,
);

Future<void> montarAreas(
  WidgetTester tester,
  ApiClientAutenticado api, {
  Widget Function(Widget) envolver = _tal,
}) => _montar(
  tester,
  AreasWebScreen(
    repositorio: AreasRepositorioHttp(api),
    empresaId: empresaDePrueba,
    esMaestro: true,
    capacidades: _todo,
    guardia: GuardiaDeSalida(),
  ),
  envolver,
);

Future<void> montarCuentas(
  WidgetTester tester,
  ApiClientAutenticado api, {
  Widget Function(Widget) envolver = _tal,
}) => _montar(
  tester,
  CuentasBancariasWebScreen(
    repositorio: CuentasBancariasRepositorioHttp(api),
    empresaId: empresaDePrueba,
    puedeEditar: true,
    guardia: GuardiaDeSalida(),
  ),
  envolver,
);

/// Cambia a la pestaña de lo inactivo, que en todas las listas es el segundo segmento.
Future<void> verInactivas(WidgetTester tester) async {
  await tester.tap(find.textContaining(RegExp('^Inactiv')).first);
  await tester.pumpAndSettle();
}

void main() {
  group('La sucursal de la lista', () {
    Map<String, dynamic> enJsonCon(Object? domicilio, Object? horario, {bool con = true}) => {
      'id': 's1',
      'code': 'SUC-0001',
      'name': 'Matriz',
      'status': 'activa',
      'branchTypeId': null,
      'operationalStatus': 'operando',
      if (con) 'addressLine': domicilio,
      if (con) 'scheduleSummary': horario,
    };

    test('lee el domicilio y el horario que manda el servidor', () {
      final s = Sucursal.deJson(
        enJsonCon('Av. Hidalgo 210, Toluca, Estado de México', 'Lun a vie 9:00–18:00'),
      );

      expect(s.domicilio, 'Av. Hidalgo 210, Toluca, Estado de México');
      expect(s.horario, 'Lun a vie 9:00–18:00');
    });

    test('nulo, en blanco o ausente es «no hay»', () {
      expect(Sucursal.deJson(enJsonCon(null, null)).domicilio, isNull);
      expect(Sucursal.deJson(enJsonCon('  ', '')).horario, isNull);
      expect(Sucursal.deJson(enJsonCon(null, null, con: false)).domicilio, isNull);
    });

    test('copiaCon conserva el resumen', () {
      final s = Sucursal.deJson(enJsonCon('Calle 1, Toluca', 'Lun 9:00–14:00'));
      final renombrada = s.copiaCon(nombre: 'Otra');

      expect(renombrada.domicilio, 'Calle 1, Toluca');
      expect(renombrada.horario, 'Lun 9:00–14:00');
    });
  });

  for (final ancho in anchosDeOrganizacion) {
    final a = ancho.toInt();

    group('a $a de ancho', () {
      testWidgets('la ficha de la empresa se arma con sus cifras', (tester) async {
        ventanaDe(tester, ancho);
        await montarEmpresa(tester, await servidorDeOrganizacion());

        expect(tester.takeException(), isNull);
        expect(find.text('RISEG Seguridad Privada'), findsWidgets);
        expect(find.text('Copiar datos fiscales'), findsOneWidget);
        // LAS CIFRAS SALEN DE LAS LISTAS: 5 sucursales activas, 6 puestos activos,
        // 3 áreas activas, 3 cuentas activas.
        expect(find.text('Sucursales'), findsOneWidget);
        expect(find.text('Cuentas bancarias'), findsOneWidget);
        expect(find.byKey(const Key('empresa_tus_documentos')), findsOneWidget);

        // EL NOMBRE NO SE PARTE A MEDIA PALABRA (ronda de la etapa 15, «SEGURID / AD»):
        // en el teléfono va debajo del logo y más chico; a lo ancho, al lado.
        final nombre = tester.getRect(find.text('RISEG Seguridad Privada').first);
        final logo = tester.getRect(
          find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Logotipo'),
        );
        if (ancho < 600) {
          expect(nombre.top, greaterThanOrEqualTo(logo.bottom));
        } else {
          expect(nombre.left, greaterThanOrEqualTo(logo.right));
        }
      });

      testWidgets('sucursales: tarjetas, y sus inactivas aparte', (tester) async {
        ventanaDe(tester, ancho);
        await montarSucursales(tester, await servidorDeOrganizacion());

        expect(tester.takeException(), isNull);
        expect(find.text('Matriz Toluca'), findsOneWidget);
        expect(find.text('Oficina vieja'), findsNothing);
        expect(find.text('Cerrada'), findsOneWidget);
        // EL DOMICILIO Y EL HORARIO QUE MANDA LA LISTA, en la tarjeta que los tiene; las
        // demás no dicen nada.
        expect(find.text('Av. Hidalgo 210, Toluca, Estado de México'), findsOneWidget);
        expect(find.text('Lun a vie 9:00–18:00 · Sáb 9:00–14:00'), findsOneWidget);
        expect(find.byIcon(Icons.place_outlined), findsOneWidget);
        expect(find.byIcon(Icons.schedule_outlined), findsOneWidget);

        await verInactivas(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Oficina vieja'), findsOneWidget);
        expect(find.text('Matriz Toluca'), findsNothing);
      });

      testWidgets('puestos: agrupados por área', (tester) async {
        ventanaDe(tester, ancho);
        await montarPuestos(tester, await servidorDeOrganizacion());

        expect(tester.takeException(), isNull);
        expect(find.text('Operaciones'), findsOneWidget);
        expect(find.text('Guardia de seguridad'), findsOneWidget);
        expect(find.text('Escolta'), findsNothing);
        // UN «PUESTO EN ESTA ÁREA» POR CADA ÁREA ACTIVA QUE TIENE PUESTOS.
        expect(find.text('Puesto en esta área'), findsNWidgets(3));

        await verInactivas(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Escolta'), findsOneWidget);
      });

      testWidgets('áreas: tarjetas, y las inactivas aparte', (tester) async {
        ventanaDe(tester, ancho);
        await montarAreas(tester, await servidorDeOrganizacion());

        expect(tester.takeException(), isNull);
        expect(find.text('Comercial'), findsOneWidget);
        expect(find.text('Logística'), findsNothing);

        await verInactivas(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Logística'), findsOneWidget);
      });

      testWidgets('cuentas bancarias: plásticos y «Agregar otra cuenta»', (tester) async {
        ventanaDe(tester, ancho);
        await montarCuentas(tester, await servidorDeOrganizacion());

        expect(tester.takeException(), isNull);
        expect(find.text('3 cuentas activas'), findsOneWidget);
        expect(find.text('7897'), findsOneWidget);
        expect(find.text('0091'), findsNothing);
        expect(find.byKey(const Key('cuentas-agregar-otra')), findsOneWidget);

        await verInactivas(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('0091'), findsOneWidget);
        // AGREGAR NO SE OFRECE ENTRE LAS INACTIVAS: ahí nadie va a dar de alta.
        expect(find.byKey(const Key('cuentas-agregar-otra')), findsNothing);
      });
    });
  }

  group('El color de «Tus documentos»', () {
    /// ¿Está marcada como elegida la muestra de [color]? Lo dice su `Semantics`, que
    /// es lo mismo que oye un lector de pantalla.
    bool elegido(WidgetTester tester, ColorDeDocumentos color) {
      final muestra = find.byKey(Key('documentos_color_${color.codigo}'));
      final semantica = tester.widgetList<Semantics>(
        find.ancestor(of: muestra, matching: find.byType(Semantics)),
      );

      return semantica.any((s) => s.properties.selected ?? false);
    }

    Future<void> tocarColor(WidgetTester tester, ColorDeDocumentos color) async {
      final muestra = find.byKey(Key('documentos_color_${color.codigo}'));
      await tester.ensureVisible(muestra);
      await tester.tap(muestra);
      await tester.pumpAndSettle();
    }

    testWidgets('enseña el guardado y, al elegir otro, manda `documentColor`', (
      tester,
    ) async {
      ventanaDe(tester, 1440);
      final escritas = <http.Request>[];
      await montarEmpresa(
        tester,
        await servidorDeOrganizacion(escritas: escritas, colorGuardado: 'verde'),
      );

      expect(elegido(tester, ColorDeDocumentos.verde), isTrue);
      expect(elegido(tester, ColorDeDocumentos.marino), isFalse);

      await tocarColor(tester, ColorDeDocumentos.vino);

      final put = escritas.single;
      expect(put.method, 'PUT');
      expect(put.url.path, endsWith('/profile'));
      final cuerpo = jsonDecode(put.body) as Map<String, dynamic>;
      expect(cuerpo['documentColor'], 'vino');
      // EL RESTO DEL EXPEDIENTE VIAJA COMO ESTABA: cambiar el color no borra nada.
      expect(cuerpo['taxId'], 'SPR950101AB1');
      expect(cuerpo['profileVersion'], 1);

      expect(elegido(tester, ColorDeDocumentos.vino), isTrue);
      expect(find.text('Tus documentos saldrán en Vino.'), findsOneWidget);
    });

    testWidgets('lo guardado se lee al volver a abrir, y ya no dice «Todavía no…»', (
      tester,
    ) async {
      ventanaDe(tester, 1440);
      final api = await servidorDeOrganizacion();
      await montarEmpresa(tester, api);

      expect(elegido(tester, ColorDeDocumentos.marino), isTrue);

      await tocarColor(tester, ColorDeDocumentos.ambar);

      expect(find.text('Tus documentos saldrán en Ámbar.'), findsOneWidget);
      expect(find.textContaining('Todavía no se puede guardar'), findsNothing);

      // SE CIERRA Y SE VUELVE A ABRIR: el color viene del servidor, no de la memoria
      // de la pantalla.
      await tester.pumpWidget(const SizedBox());
      await montarEmpresa(tester, api);

      expect(elegido(tester, ColorDeDocumentos.ambar), isTrue);
      expect(elegido(tester, ColorDeDocumentos.marino), isFalse);
    });

    testWidgets('sin color guardado, el elegido es Marino', (tester) async {
      ventanaDe(tester, 1440);
      await montarEmpresa(tester, await servidorDeOrganizacion());

      expect(elegido(tester, ColorDeDocumentos.marino), isTrue);
    });

    testWidgets('🚫 sin permiso de editar se ve, pero no cambia', (tester) async {
      ventanaDe(tester, 1440);
      final escritas = <http.Request>[];
      await montarEmpresa(
        tester,
        await servidorDeOrganizacion(escritas: escritas, colorGuardado: 'grafito'),
        puedeEditar: false,
      );

      expect(elegido(tester, ColorDeDocumentos.grafito), isTrue);

      await tocarColor(tester, ColorDeDocumentos.ambar);

      expect(escritas, isEmpty);
      expect(elegido(tester, ColorDeDocumentos.grafito), isTrue);
      expect(elegido(tester, ColorDeDocumentos.ambar), isFalse);
    });

    testWidgets('la ficha sola, sin quien guarde, tampoco avisa a nadie', (tester) async {
      ventanaDe(tester, 1440);
      var avisos = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: EmpresaFicha(
            expediente: const ExpedienteDeEmpresa(
              empresaId: empresaDePrueba,
              nombre: 'RISEG',
              version: 1,
              tarjetaFiscalLista: false,
            ),
            regimenes: const [],
            logotipo: null,
            logotipoFallo: false,
            puedeEditar: false,
            onEditar: () => avisos++,
            onReintentarLogotipo: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tocarColor(tester, ColorDeDocumentos.verde);

      expect(avisos, 0);
      expect(elegido(tester, ColorDeDocumentos.marino), isTrue);
    });
  });
}

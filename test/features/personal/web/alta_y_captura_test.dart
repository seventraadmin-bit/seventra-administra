// PERSONAL 7A — dar de alta y capturar el expediente.
//
// Lo que defienden: que el alta no mande nada hasta el final y lo mande en orden (persona,
// contratación, archivos), que una CURP repetida regrese al paso 1 sin contratar a nadie,
// que la posición traiga su sueldo de referencia y avise si está llena, que sin el permiso
// de datos protegidos «Corregir» los deje vacíos y no los borre, y que el antidoping mande
// el resultado de cada sustancia.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/elegir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/finanzas/web/presentation/piezas_de_finanzas.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/modelos/captura.dart';
import 'package:riseg_one/features/personal/web/presentation/alta_de_empleado.dart';
import 'package:riseg_one/features/personal/web/presentation/empleados_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/expediente_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'personal_de_prueba.dart';

const _todo = (administra: true, protegidos: true, administraProtegidos: true, sueldo: true);

const _servicio = 'srv-encinos';
const _linea = 'lin-intramuros';
const _nuevaPersona = 'per-sergio';
const _nuevoEmpleado = 'emp-sergio';

Map<String, dynamic> _lineaEnJson({int asignados = 6, int plazas = 6}) => {
  'id': _linea,
  'serviceId': _servicio,
  'name': 'Guardias intramuros',
  'kind': 'personal',
  'status': 'active',
  'updatedAt': '2026-01-10T18:00:00Z',
  'assignedStaff': asignados,
  'currentTerm': {
    'id': 'cond-1',
    'commercialLineId': _linea,
    'temporality': 'current',
    'startsOn': '2025-06-01',
    'endsOn': null,
    'kind': 'personal',
    'positionId': 'pos-guardia',
    'shiftModalityId': 'turno-12',
    'shiftPeriod': 'nocturno',
    'shiftChangeMinute': null,
    'headcount': plazas,
    'pricingMode': 'por_persona',
    'unitPriceMinor': 1500000,
    'monthlyTotalMinor': null,
    'monthlyAmountMinor': 1500000 * plazas,
    'currency': 'MXN',
    'taxTreatment': 'mas_iva',
    'description': null,
    'observations': null,
    'version': 0,
    'schedules': const <Object>[],
    'updatedAt': '2026-01-10T18:00:00Z',
  },
};

/// Lo que el alta lee y escribe; lo demás, lo de Personal 6.
http.Response? _respuestaDeAlta(http.Request p, {bool repetida = false}) {
  final ruta = p.url.path;

  if (p.method == 'POST' && ruta.endsWith('/people')) {
    return repetida
        ? enJson({'code': 'identificador_duplicado', 'message': 'Ya existe.'}, 409)
        : enJson({'id': _nuevaPersona, 'possibleDuplicates': const <Object>[]}, 201);
  }
  if (p.method == 'POST' && ruta.endsWith('/people/$_nuevaPersona/hire')) {
    return enJson({'employeeId': _nuevoEmpleado, 'employeeNumber': 49}, 201);
  }
  if (p.method == 'PUT' && ruta.endsWith('/employees/$_nuevoEmpleado/photo')) {
    return http.Response('', 204);
  }
  if (ruta.endsWith('/services')) {
    return enJson({
      'items': [
        {'id': _servicio, 'name': 'Residencial Los Encinos', 'clientCommercialName': 'Encinos AC'},
      ],
      'nextCursor': null,
    });
  }
  if (ruta.endsWith('/services/$_servicio/commercial-lines')) return enJson([_lineaEnJson()]);
  if (ruta.endsWith('/salary-references')) {
    return enJson([
      {
        'id': 'ref-1',
        'commercialLineId': _linea,
        'temporality': 'current',
        'startsOn': '2025-06-01',
        'endsOn': null,
        'salaryMinor': 1140000,
        'bonusMinor': 60000,
        'currency': 'MXN',
        'updatedAt': '2026-01-10T18:00:00Z',
      },
    ]);
  }
  if (ruta.endsWith('/positions')) {
    return enJson([
      {'id': 'pos-guardia', 'name': 'Guardia', 'status': 'activa'},
    ]);
  }
  if (ruta.endsWith('/branches')) {
    return enJson([
      {'id': 'suc-1', 'name': 'Matriz', 'status': 'activa'},
    ]);
  }

  return null;
}

void main() {
  final pedidos = <http.Request>[];

  setUp(pedidos.clear);

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Future<void> montar(
    WidgetTester tester,
    Widget Function(PersonalRepositorioHttp repositorio) pantalla, {
    http.Response? Function(http.Request p)? responde,
  }) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = PersonalRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return responde?.call(p) ?? respuestaDePersonal(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: pantalla(repositorio),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await tester.ensureVisible(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
    await escribirEnClave(tester, Key(llave), texto);
  }

  // =========================================================================
  group('lo que se manda', () {
    test('las reglas de formato', () {
      expect(curpValida('mags 950312 hnlrrr04'), isTrue);
      expect(curpValida('MAGS950312HNL'), isFalse);
      expect(rfcValido('MAGS950312AB1'), isTrue);
      expect(rfcValido('MAG950312AB'), isFalse);
      expect(nssValido('1234 5678 901'), isTrue);
      expect(nssValido('123456789'), isFalse);
      expect(clabeValida('012 180 00123456789 0'), isTrue);
      expect(codigoPostalValido('6432'), isFalse);
      expect(
        edadEn(const DiaDeNegocio(2011, 12, 18), const DiaDeNegocio(2026, 12, 17)),
        lessThan(edadMinima),
      );
    });

    test('sin destino no se manda ni puesto ni sueldo; el bono va en cero', () {
      final sinLugar = const ContratacionPorGuardar(ingreso: DiaDeNegocio(2026, 12, 20)).enJson;

      expect(sinLugar['startedOn'], '2026-12-20');
      expect(sinLugar.containsKey('positionId'), isFalse);
      expect(sinLugar.containsKey('monthlySalaryMinor'), isFalse);

      final enSucursal = const ContratacionPorGuardar(
        ingreso: DiaDeNegocio(2026, 12, 20),
        puestoId: 'pos-super',
        sucursalId: 'suc-1',
        sueldoMenores: 1800000,
      ).enJson;

      expect(enSucursal['branchId'], 'suc-1');
      expect(enSucursal['monthlySalaryMinor'], 1800000);
      expect(enSucursal['monthlyBonusMinor'], 0);
    });
  });

  // =========================================================================
  group('Empleados', () {
    Widget empleados(PersonalRepositorioHttp r, {PermisosDeCaptura? captura, ValueChanged<AltaHecha>? alta}) =>
        EmpleadosWebScreen(
          repositorio: r,
          empresaId: empresaDePrueba,
          alAbrir: (_) {},
          alVerBajas: () {},
          captura: captura,
          guardia: GuardiaDeSalida(),
          alDarDeAlta: alta,
          elegir: _fotoDePrueba,
        );

    testWidgets('sin permiso de administrar Personal no aparece «Dar de alta»', (tester) async {
      await montar(
        tester,
        (r) => empleados(
          r,
          captura: (administra: false, protegidos: true, administraProtegidos: true, sueldo: true),
        ),
      );

      expect(find.byKey(const Key('empleados-dar-de-alta')), findsNothing);
    });

    testWidgets('el alta completa: persona, contratación y foto, en ese orden', (tester) async {
      AltaHecha? hecha;

      await montar(
        tester,
        (r) => empleados(r, captura: _todo, alta: (a) => hecha = a),
        responde: _respuestaDeAlta,
      );

      await pulsarClave(tester, const Key('empleados-dar-de-alta'));
      expect(find.byKey(const Key('alta')), findsOneWidget);

      // PASO 1 · «Siguiente» sin nada dice qué falta y no avanza.
      await pulsarClave(tester, const Key('alta-siguiente'));
      expect(find.text('Escribe su CURP.'), findsOneWidget);
      expect(find.text('Dar de alta a un empleado'), findsOneWidget);

      await escribir(tester, 'alta-nombres', 'Sergio');
      await escribir(tester, 'alta-paterno', 'Martínez');
      await escribir(tester, 'alta-materno', 'Garza');
      await escribir(tester, 'alta-curp', 'mags950312hnlrrr04');
      await escribir(tester, 'alta-rfc', 'MAGS950312AB1');
      await escribir(tester, 'alta-nss', '12345678901');
      tester.widget<RisegDateField>(find.byKey(const Key('alta-nacimiento'))).onChanged(
        DateTime(1995, 3, 12),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sergio Martínez Garza'), findsOneWidget);
      // LA CURP SE ESCRIBE EN MAYÚSCULAS aunque la tecleen en minúsculas.
      expect(find.text('MAGS950312HNLRRR04'), findsOneWidget);

      await pulsarClave(tester, const Key('alta-siguiente'));
      expect(find.text('¿Dónde va a trabajar?'), findsWidgets);

      // PASO 2 · el servicio y su posición, que trae su sueldo de referencia.
      tester.widget<RisegSearchSelect<String>>(find.byKey(const Key('alta-servicio'))).onChanged(
        _servicio,
      );
      await tester.pumpAndSettle();
      await pulsarClave(tester, const Key('alta-posicion-$_linea'));

      // 6 de 6: avisa, pero deja seguir (puede ser una cobertura).
      expect(find.byKey(const Key('alta-llena')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('alta-llena')), matching: find.textContaining('6 de 6')),
        findsOneWidget,
      );
      expect(find.text('\$380.00'), findsOneWidget, reason: 'su día: 11,400 entre 30');

      await pulsarClave(tester, const Key('alta-siguiente'));
      expect(find.text('Foto y papeles'), findsWidgets);

      // PASO 3 · la foto; lo demás es opcional.
      expect(pedidos.where((p) => p.method != 'GET' && !p.url.path.endsWith('/auth/login')), isEmpty,
          reason: 'nada se manda antes de «Dar de alta»');

      await pulsarClave(tester, const Key('alta-foto'));
      await pulsarClave(tester, const Key('alta-guardar'));

      final persona = con('POST', '/people').single;
      expect(cuerpo(persona)['curp'], 'MAGS950312HNLRRR04');
      expect(cuerpo(persona)['firstNames'], 'Sergio');
      expect(cuerpo(persona)['birthDate'], '1995-03-12');

      final contrato = cuerpo(con('POST', '/people/$_nuevaPersona/hire').single);
      expect(contrato['serviceId'], _servicio);
      expect(contrato['commercialLineId'], _linea);
      expect(contrato['positionId'], 'pos-guardia');
      expect(contrato['shiftModalityId'], 'turno-12');
      expect(contrato['monthlySalaryMinor'], 1140000);
      expect(contrato['monthlyBonusMinor'], 60000);

      expect(con('PUT', '/employees/$_nuevoEmpleado/photo'), hasLength(1));
      expect(pedidos.indexOf(persona), lessThan(pedidos.indexOf(con('PUT', '/photo').single)));

      expect(hecha?.numero, 49);
      expect(hecha?.empleadoId, _nuevoEmpleado);
      expect(hecha?.nombre, 'Sergio Martínez Garza');
      expect(hecha?.sinGuardar, isEmpty);
      expect(find.byKey(const Key('alta')), findsNothing);
    });

    testWidgets('una CURP repetida regresa al paso 1 y no contrata a nadie', (tester) async {
      await montar(
        tester,
        (r) => mostrarAlTocar(r),
        responde: (p) => _respuestaDeAlta(p, repetida: true),
      );

      await pulsarClave(tester, const Key('abrir'));
      await escribir(tester, 'alta-nombres', 'Sergio');
      await escribir(tester, 'alta-paterno', 'Martínez');
      await escribir(tester, 'alta-curp', 'MAGS950312HNLRRR04');
      await escribir(tester, 'alta-rfc', 'MAGS950312AB1');
      await escribir(tester, 'alta-nss', '12345678901');
      tester.widget<RisegDateField>(find.byKey(const Key('alta-nacimiento'))).onChanged(
        DateTime(1995, 3, 12),
      );
      await tester.pumpAndSettle();
      await pulsarClave(tester, const Key('alta-siguiente'));
      await pulsarClave(tester, const Key('alta-donde-todaviaNo'));
      await pulsarClave(tester, const Key('alta-siguiente'));
      await pulsarClave(tester, const Key('alta-guardar'));

      expect(con('POST', '/people'), hasLength(1));
      expect(pedidos.where((p) => p.url.path.endsWith('/hire')), isEmpty);
      expect(find.text('Dar de alta a un empleado'), findsOneWidget);
      expect(find.textContaining('Ya hay alguien registrado con esta CURP'), findsOneWidget);

      // Corregirla quita el aviso.
      await escribir(tester, 'alta-curp', 'MAGS950312HNLRRR05');
      expect(find.textContaining('Ya hay alguien registrado con esta CURP'), findsNothing);
    });
  });

  // =========================================================================
  group('el expediente', () {
    Map<String, dynamic> conSusNombres() {
      final j = personaEnJson();

      return {
        ...j,
        'person': {
          ...j['person'] as Map<String, dynamic>,
          'firstNames': 'Carlos Fernando',
          'lastNamePaternal': 'Ríos',
          'lastNameMaternal': 'Lugo',
          'notes': 'Llegó recomendado.',
        },
      };
    }

    http.Response? responde(http.Request p) {
      final ruta = p.url.path;

      if (p.method == 'GET' && ruta.endsWith('/people/$carlosPersona')) {
        return enJson(conSusNombres());
      }
      if (p.method == 'PATCH' && ruta.endsWith('/people/$carlosPersona')) {
        return enJson(conSusNombres()['person']);
      }
      if (p.method == 'POST' && ruta.endsWith('/employees/$carlosId/evaluations')) {
        return enJson({'id': 'ev2'}, 201);
      }

      return null;
    }

    Widget expediente(
      PersonalRepositorioHttp r, {
      required PermisosDeCaptura captura,
      AltaHecha? alta,
    }) => ExpedienteWebScreen(
      repositorio: r,
      empresaId: empresaDePrueba,
      empleadoId: carlosId,
      permisos: (protegidos: captura.protegidos, sueldo: captura.sueldo),
      volverA: 'Empleados',
      alVolver: () {},
      alConocerElNombre: (_, _) {},
      captura: captura,
      guardia: GuardiaDeSalida(),
      recienDadoDeAlta: alta,
    );

    testWidgets('recién dado de alta: el aviso verde dice su número', (tester) async {
      await montar(
        tester,
        (r) => expediente(
          r,
          captura: _todo,
          alta: (
            empleadoId: carlosId,
            numero: 17,
            nombre: 'Carlos Fernando Ríos Lugo',
            sinGuardar: const ['ine.pdf'],
            parecidos: const [],
          ),
        ),
        responde: responde,
      );

      expect(find.text('Carlos ya es el No. 17'), findsOneWidget);
      expect(find.byKey(const Key('expediente-alta-sin-guardar')), findsOneWidget);
      expect(find.textContaining('ine.pdf'), findsOneWidget);
    });

    testWidgets('sin ver los datos protegidos, «Corregir» los deja vacíos y no los borra', (
      tester,
    ) async {
      const sinProtegidos = (
        administra: true,
        protegidos: false,
        administraProtegidos: false,
        sueldo: false,
      );

      await montar(tester, (r) => expediente(r, captura: sinProtegidos), responde: responde);

      await pulsarClave(tester, const Key('expediente-corregir'));

      TextField campo(String llave) => tester.widget<TextField>(
        find.descendant(of: find.byKey(Key(llave)), matching: find.byType(TextField)),
      );

      expect(campo('corregir-nombres').controller!.text, 'Carlos Fernando');
      expect(campo('corregir-curp').controller!.text, isEmpty);
      expect(campo('corregir-curp').decoration!.hintText, 'Escribe sólo si lo quieres cambiar');

      await escribir(tester, 'corregir-paterno', 'Ríos');
      await escribir(tester, 'corregir-materno', 'Luna');
      await escribir(tester, 'corregir-motivo', 'Su apellido venía mal en la INE.');
      await pulsarClave(tester, const Key('corregir-guardar'));

      final mandado = cuerpo(con('PATCH', '/people/$carlosPersona').single);
      expect(mandado['lastNameMaternal'], 'Luna');
      // VACÍOS VIAJAN COMO NULOS, y el servidor los deja como estaban.
      expect(mandado['curp'], isNull);
      expect(mandado['nss'], isNull);
      // Corregir reemplaza a la persona entera: las notas de antes no se pierden.
      expect(mandado['notes'], startsWith('Llegó recomendado.\n'));
      expect(mandado['notes'], endsWith('Su apellido venía mal en la INE.'));
    });

    testWidgets('el antidoping manda el resultado de cada sustancia', (tester) async {
      await montar(tester, (r) => expediente(r, captura: _todo), responde: responde);

      await pulsarClave(tester, const Key('evaluacion-capturar-drug_test'));

      // «Guardar» sin fecha no manda nada.
      await pulsarClave(tester, const Key('evaluacion-guardar'));
      expect(find.text('Elige la fecha del estudio.'), findsOneWidget);
      expect(con('POST', '/evaluations'), isEmpty);

      tester.widget<CampoDeFecha>(find.byKey(const Key('evaluacion-fecha'))).alElegir(
        const DiaDeNegocio(2026, 12, 15),
      );
      await pulsarClave(tester, const Key('sustancia-COC-positive'));
      expect(find.text('Positivo en 1'), findsOneWidget);

      await pulsarClave(tester, const Key('evaluacion-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/evaluations').single);
      expect(mandado['evaluationType'], 'drug_test');
      expect(mandado['evaluatedOn'], '2026-12-15');
      expect(mandado['summary'], isNull);
      expect(mandado['substances'], {
        'AMP': 'negative',
        'BZD': 'negative',
        'COC': 'positive',
        'MET': 'negative',
        'OPI': 'negative',
      });
    });

    testWidgets('sin administrar datos protegidos no se capturan evaluaciones', (tester) async {
      await montar(
        tester,
        (r) => expediente(
          r,
          captura: (administra: true, protegidos: true, administraProtegidos: false, sueldo: true),
        ),
        responde: responde,
      );

      expect(find.byKey(const Key('expediente-evaluaciones')), findsOneWidget);
      expect(find.byKey(const Key('evaluacion-capturar-drug_test')), findsNothing);
    });
  });
}

/// Un botón que abre el alta, para probarla sin la portada de Empleados.
Widget mostrarAlTocar(PersonalRepositorioHttp r) => Scaffold(
  body: Builder(
    builder: (context) => TextButton(
      key: const Key('abrir'),
      onPressed: () => mostrarAltaDeEmpleado(
        context,
        repositorio: r,
        empresaId: empresaDePrueba,
        guardia: GuardiaDeSalida(),
        permisos: _todo,
      ),
      child: const Text('Abrir'),
    ),
  ),
);

/// La foto «elegida»: la prueba no puede abrir el diálogo del sistema.
Future<ArchivoElegido?> _fotoDePrueba(List<String> extensiones) async =>
    ArchivoElegido(nombre: 'sergio.png', bytes: Uint8List.fromList([1, 2, 3]));

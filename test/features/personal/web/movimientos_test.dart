// PERSONAL 7B — mover: cambiar de servicio, retirar, sueldo, baja, reingreso, ficha técnica y
// posiciones sin cubrir.
//
// Lo que defienden: que cada botón aparezca sólo con su permiso, que retirar exija el motivo y
// que «Otro» pida escribir por qué, que la baja mande su motivo y avise de los que dejan
// antecedente, que reingresar a alguien con antecedentes pida marcar que se revisaron, que el
// sueldo con fecha futura quede programado, que la vista previa de la ficha se pida por POST
// sin CURP, RFC ni NSS, y que Empleados diga cuántas vacantes hay.
// ACTIVOS 9C — al dar de baja, lo que tiene a cargo se resuelve bien por bien antes de mandarla.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart' show RisegSelect;
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/finanzas/web/presentation/piezas_de_finanzas.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/modelos/captura.dart';
import 'package:riseg_one/features/personal/web/modelos/movimientos.dart';
import 'package:riseg_one/features/personal/web/presentation/empleados_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/expediente_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'personal_de_prueba.dart';

const _todo = (administra: true, protegidos: true, administraProtegidos: true, sueldo: true);

/// Si una prueba quiere otros tramos de sueldo que el de Personal 6.
List<Map<String, Object?>>? _sueldos;

/// Nómina 8D: lo que debe al darlo de baja; sin nada, no debe nada.
Map<String, Object?>? _loQueDebe;

/// Activos 9C: lo que tiene a cargo al darlo de baja; nulo, nada. Apagado: el servidor dice 403.
Map<String, Object?>? _aCargo;
var _activosApagado = false;

/// Compras e inventario 10B: su uniforme al darlo de baja; nulo, nada.
Map<String, Object?>? _ropa;

/// Lo que 7B lee y escribe; lo demás, lo de Personal 6.
http.Response? _respuestaDe7B(http.Request p) {
  final ruta = p.url.path;

  if (p.method == 'GET' && ruta.endsWith('/salary-terms')) {
    if (_sueldos case final s?) return enJson(s);
  }

  if (p.method == 'GET' && ruta.endsWith('/assets/at-termination')) {
    if (_activosApagado) return enJson({'code': 'permission_missing', 'message': 'Sin permiso.'}, 403);
    return enJson(_aCargo ?? {
      'employeeId': carlosId,
      'number': 17,
      'fullName': 'Carlos Fernando Ríos Lugo',
      'items': <Object>[],
      'costMinor': 0,
      'receipts': <String>[],
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/inventory/holdings/$carlosId')) {
    return enJson(_ropa ?? {
      'employeeId': carlosId,
      'number': 17,
      'fullName': 'Carlos Fernando Ríos Lugo',
      'position': 'Guardia',
      'active': true,
      'items': <Object>[],
      'pieces': 0,
      'valueMinor': 0,
      'receipts': <String>[],
      'branches': <Object>[],
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/assets/holders')) {
    return enJson({
      'people': [
        {'id': carlosId, 'number': 17, 'fullName': 'Carlos Fernando Ríos Lugo', 'position': 'Guardia', 'assetCount': 3},
        {'id': 'emp-beto', 'number': 202, 'fullName': 'Beto Lara', 'position': null, 'assetCount': 0},
      ],
      'services': [
        {'id': 'ser-1', 'code': 'SER-1', 'name': 'Plaza Norte', 'detail': 'Grupo Norte'},
      ],
      'branches': [
        {'id': 'suc-1', 'code': 'BOD', 'name': 'Bodega Matriz', 'detail': 'BOD'},
      ],
    });
  }

  if (ruta.endsWith('/assignment-history')) {
    return enJson([
      {
        'id': 'asg-1',
        'employmentPeriodId': 'per-1',
        'startedOn': '2024-05-02',
        'endedOn': null,
        'endReason': null,
        'endNotes': null,
        'notes': null,
        'positionName': 'Guardia',
        'serviceName': 'Plaza Norte',
        'branchName': null,
        'shiftModalityName': '12 × 12 nocturno',
        'isOpen': true,
      },
      {
        'id': 'asg-0',
        'employmentPeriodId': 'per-1',
        'startedOn': '2024-02-01',
        'endedOn': '2024-05-01',
        'endReason': 'solicitud_cliente',
        'endNotes': 'El cliente pidió rotar al personal.',
        'notes': null,
        'positionName': 'Guardia',
        'serviceName': 'Hospital San Rafael',
        'branchName': null,
        'shiftModalityName': null,
        'isOpen': false,
      },
    ]);
  }
  if (p.method == 'POST' && ruta.endsWith('/assignments/current/end')) {
    return enJson({'id': 'asg-1'});
  }
  if (p.method == 'GET' && ruta.endsWith('/deductions/at-termination')) {
    return enJson(_loQueDebe ?? {'items': <Object>[], 'decidableMinor': <Object>[]});
  }
  if (p.method == 'POST' && ruta.endsWith('/terminate')) return enJson({'id': 'per-1'});
  if (p.method == 'POST' && ruta.endsWith('/rehire')) return enJson({'id': 'per-2'}, 201);
  if (p.method == 'POST' && ruta.endsWith('/salary-terms')) return enJson({'id': 's2'}, 201);
  if (p.method == 'POST' && ruta.endsWith('/invalidate')) return enJson({'id': 's3'}, 201);
  if (ruta.endsWith('/termination-reasons')) {
    return enJson([
      {'code': 'renuncia', 'name': 'Renuncia', 'generatesRehireWarning': false, 'requiresNotes': false},
      {
        'code': 'abandono_servicio',
        'name': 'Abandono de servicio',
        'generatesRehireWarning': true,
        'requiresNotes': false,
      },
      {'code': 'otro', 'name': 'Otro', 'generatesRehireWarning': false, 'requiresNotes': true},
    ]);
  }
  if (ruta.endsWith('/technical-sheet/available-fields')) {
    Map<String, Object> campo(String f, {bool hay = true, bool sensible = false, bool fijo = false}) =>
        {'field': f, 'available': hay, 'sensitive': sensible, 'core': fijo};

    return enJson({
      'employeeId': carlosId,
      'hasOpenEmploymentPeriod': true,
      'templateVersion': 1,
      'fields': [
        campo('full_name', fijo: true),
        campo('age', fijo: true),
        campo('experience', fijo: true),
        campo('position'),
        campo('photo', hay: false),
        campo('contact', sensible: true),
        campo('drug_test', sensible: true),
      ],
      'evaluations': [
        {'evaluationId': 'ev1', 'evaluationType': 'drug_test', 'evaluatedOn': '2026-11-02', 'isLatest': true},
      ],
    });
  }
  if (p.method == 'POST' && ruta.endsWith('/technical-sheet/preview')) {
    return http.Response.bytes(
      utf8.encode('%PDF-1.7'),
      200,
      headers: {'content-type': 'application/pdf'},
    );
  }
  if (ruta.endsWith('/personnel/vacancies')) {
    return enJson([
      {
        'serviceId': 'srv-1',
        'serviceName': 'Hospital San Rafael',
        'clientName': 'Grupo San Rafael',
        'commercialLineId': 'lin-1',
        'lineName': 'Guardias de acceso',
        'positionId': 'pos-guardia',
        'positionName': 'Guardia',
        'shiftModalityId': null,
        'shiftModalityName': '24 × 24',
        'headcount': 4,
        'assigned': 1,
        'since': '2026-12-01',
        'missing': 3,
      },
    ]);
  }

  return null;
}

void main() {
  final pedidos = <http.Request>[];
  final archivos = <ArchivoParaAbrir>[];

  setUp(() {
    pedidos.clear();
    archivos.clear();
    _sueldos = null;
    _loQueDebe = null;
    _aCargo = null;
    _activosApagado = false;
    _ropa = null;
  });

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Future<void> montar(WidgetTester tester, Widget Function(PersonalRepositorioHttp r) pantalla) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = PersonalRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return _respuestaDe7B(p) ?? respuestaDePersonal(p);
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

  Widget expediente(
    PersonalRepositorioHttp r, {
    String id = carlosId,
    PermisosDeCaptura captura = _todo,
    bool cambiaSueldo = false,
    bool veDescuentos = false,
    ({bool darDeBaja, bool cobrar})? bienes,
    ({bool cobrar})? uniforme,
  }) => ExpedienteWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    empleadoId: id,
    permisos: (protegidos: captura.protegidos, sueldo: captura.sueldo),
    volverA: 'Empleados',
    alVolver: () {},
    alConocerElNombre: (_, _) {},
    captura: captura,
    guardia: GuardiaDeSalida(),
    cambiaSueldo: cambiaSueldo,
    veDescuentos: veDescuentos,
    bienesEnLaBaja: bienes,
    uniformeEnLaBaja: uniforme,
    abrir: archivos.add,
  );

  // =========================================================================
  group('lo que se manda', () {
    test('un cambio de servicio no es futuro y empieza después del destino que tiene', () {
      const hoy = DiaDeNegocio(2026, 12, 17);
      const desde = DiaDeNegocio(2026, 3, 1);

      expect(faltaEnElCambio(hoy, hoy: hoy, desdeActual: desde), isNull);
      expect(faltaEnElCambio(hoy.masDias(1), hoy: hoy, desdeActual: desde), contains('futuro'));
      expect(faltaEnElCambio(desde, hoy: hoy, desdeActual: desde), contains('después del 1/mar/2026'));
      expect(faltaEnElCambio(desde, hoy: hoy), isNull);
    });

    test('el retiro y la baja mandan su motivo; sin notas, nulas', () {
      const dia = DiaDeNegocio(2026, 12, 17);

      expect(const RetiroPorGuardar(ultimoDia: dia, motivo: 'otro', notas: '  Lo pidió.  ').enJson, {
        'endedOn': '2026-12-17',
        'reasonCode': 'otro',
        'notes': 'Lo pidió.',
      });
      expect(
        const BajaPorGuardar(ultimoDia: dia, motivo: 'renuncia', notas: ' ').enJson['notes'],
        isNull,
      );
    });

    test('reingresar sin destino no manda destino, y sí que se revisaron los antecedentes', () {
      final j = const ReingresoPorGuardar(
        ingreso: DiaDeNegocio(2027, 1, 4),
        revisoAntecedentes: true,
      ).enJson;

      expect(j, {'startedOn': '2027-01-04', 'acknowledgedWarnings': true});
    });

    test('mover conservando el sueldo no manda sueldo, bono ni moneda', () {
      const dia = DiaDeNegocio(2026, 12, 17);
      final conserva = const ContratacionPorGuardar(
        ingreso: dia,
        puestoId: 'pue-1',
        sucursalId: 'suc-1',
        conservaSueldo: true,
      ).enJson;

      expect(conserva['branchId'], 'suc-1');
      for (final k in ['monthlySalaryMinor', 'monthlyBonusMinor', 'currency']) {
        expect(conserva.containsKey(k), isFalse, reason: k);
      }

      // Con el permiso, sí: el bono va en cero explícito.
      final pone = const ContratacionPorGuardar(
        ingreso: dia,
        puestoId: 'pue-1',
        sucursalId: 'suc-1',
        sueldoMenores: 1140000,
      ).enJson;
      expect(pone['monthlySalaryMinor'], 1140000);
      expect(pone['monthlyBonusMinor'], 0);
    });

    test('la ficha sólo manda la evaluación de una sección elegida', () {
      const f = FichaPorPedir(
        secciones: ['full_name', 'age', 'experience', 'drug_test'],
        evaluaciones: {'drug_test': 'ev1', 'psychological': 'ev7'},
      );

      expect(f.enJson['drugTestEvaluationId'], 'ev1');
      expect(f.enJson['psychologicalEvaluationId'], isNull);
      expect(seccionesDeFicha.keys, isNot(contains('curp')));
    });

    test('cómo se dice por qué salió de un destino', () {
      DestinoDelHistorial con(String? m) =>
          DestinoDelHistorial(id: 'x', desde: const DiaDeNegocio(2026, 1, 1), motivo: m);

      expect(con('cambio_asignacion').porQueSalio, 'Cambió de servicio');
      expect(con('solicitud_cliente').porQueSalio, 'Lo pidió el cliente');
      expect(con(null).porQueSalio, isNull);
      expect(sueldoDelDia(1240000), 41333);
    });
  });

  // =========================================================================
  group('el expediente', () {
    testWidgets('con administrar Personal: sus botones y dónde estuvo antes', (tester) async {
      await montar(tester, (r) => expediente(r));

      for (final llave in [
        'expediente-generar-ficha',
        'expediente-dar-de-baja',
        'expediente-cambiar-servicio',
        'expediente-retirar',
      ]) {
        expect(find.byKey(Key(llave)), findsOneWidget, reason: llave);
      }

      expect(find.text('Dónde estuvo antes'), findsOneWidget);
      expect(find.text('Hospital San Rafael · Guardia'), findsOneWidget);
      expect(find.text('Lo pidió el cliente'), findsOneWidget);

      // SIN personal.sueldo.cambiar no se cambia el sueldo, aunque se vea.
      expect(find.byKey(const Key('expediente-cambiar-sueldo')), findsNothing);

      // Y MOVERLO NO PIDE SUELDO: conserva el que tiene (dueño, 17-dic-2026).
      await pulsarClave(tester, const Key('expediente-cambiar-servicio'));
      expect(find.byKey(const Key('cambiar-conserva-sueldo')), findsOneWidget);
      expect(find.byKey(const Key('cambiar-sueldo')), findsNothing);
    });

    testWidgets('con permiso de cambiar sueldos, mover sí pide el sueldo', (tester) async {
      await montar(tester, (r) => expediente(r, cambiaSueldo: true));

      await pulsarClave(tester, const Key('expediente-cambiar-servicio'));
      expect(find.byKey(const Key('cambiar-sueldo')), findsOneWidget);
      expect(find.byKey(const Key('cambiar-conserva-sueldo')), findsNothing);
    });

    testWidgets('sólo consultando: ningún botón de mover', (tester) async {
      await montar(
        tester,
        (r) => expediente(
          r,
          captura: (administra: false, protegidos: false, administraProtegidos: false, sueldo: false),
        ),
      );

      expect(find.byKey(const Key('expediente-dar-de-baja')), findsNothing);
      expect(find.byKey(const Key('expediente-cambiar-servicio')), findsNothing);
      expect(find.byKey(const Key('expediente-retirar')), findsNothing);
    });

    testWidgets('retirar pide el motivo, y con «Otro» que se escriba por qué', (tester) async {
      await montar(tester, (r) => expediente(r));

      await pulsarClave(tester, const Key('expediente-retirar'));
      expect(find.text('Plaza Norte'), findsWidgets);

      await pulsarClave(tester, const Key('retirar-guardar'));
      expect(find.text('Elige por qué sale del servicio.'), findsOneWidget);

      await pulsarClave(tester, const Key('retirar-motivo-otro'));
      await pulsarClave(tester, const Key('retirar-guardar'));
      expect(find.textContaining('Con «Otro» escribe por qué sale'), findsOneWidget);
      expect(con('POST', '/assignments/current/end'), isEmpty);

      await escribirEnClave(tester, const Key('retirar-notas'), 'Lo movemos a capacitación.');
      await pulsarClave(tester, const Key('retirar-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/assignments/current/end').single);
      expect(mandado['reasonCode'], 'otro');
      expect(mandado['notes'], 'Lo movemos a capacitación.');
      expect(mandado['endedOn'], DiaDeNegocio.hoy().enTexto);
    });

    testWidgets('la baja manda su motivo y avisa de los que dejan antecedente', (tester) async {
      await montar(tester, (r) => expediente(r));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      expect(find.byKey(const Key('baja-permanencia')), findsOneWidget);

      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      expect(find.byKey(const Key('baja-avisa')), findsOneWidget);

      await pulsarClave(tester, const Key('baja-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/terminate').single);
      expect(mandado['reasonCode'], 'abandono_servicio');
      expect(mandado['notes'], isNull);
    });

    testWidgets('si debe algo, la baja pide decidir qué se le cobra y lo manda', (tester) async {
      Map<String, Object?> debe(String id, String folio, String clase, int saldo) => {
        'id': id,
        'code': folio,
        'employeeId': carlosId,
        'employeeNumber': 17,
        'fullName': 'Carlos Fernando Ríos Lugo',
        'kind': clase,
        'category': clase == 'cobro' ? 'equipo' : null,
        'concept': clase == 'cobro' ? 'Radio extraviado' : null,
        'deliveredOn': '2026-12-01',
        'amountMinor': saldo * 2,
        'collectedMinor': saldo,
        'balanceMinor': saldo,
        'paidCount': 1,
        'count': 2,
        'status': 'activo',
        'currency': 'MXN',
      };
      _loQueDebe = {
        'items': [debe('des-4', 'PRE-000004', 'prestamo', 100000), debe('des-6', 'DES-000006', 'cobro', 120000)],
        'decidableMinor': [100000, 120000],
        'draftPayrollCode': 'NOM-000062',
        'draftPayrollStatus': 'borrador',
        'draftTotalMinor': 295000,
        'draftTotalBeforeDeductionsMinor': 295000,
      };
      await montar(tester, (r) => expediente(r, veDescuentos: true));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      // NO SE DA DE BAJA HASTA DECIDIR.
      expect(con('POST', '/terminate'), isEmpty);
      expect(find.text('Tiene saldo por cobrar'), findsOneWidget);
      expect(find.byKey(const Key('baja-saldo-PRE-000004')), findsOneWidget);
      expect(find.byKey(const Key('baja-saldo-DES-000006')), findsOneWidget);
      expect(find.byKey(const Key('baja-le-tocan')), findsOneWidget);

      await pulsarClave(tester, const Key('baja-guardar'));
      expect(con('POST', '/terminate'), isEmpty, reason: 'Ninguna opción viene elegida.');

      await pulsarClave(tester, const Key('baja-saldo-PRE-000004-cobrar_parte'));
      await escribirEnClave(tester, const Key('baja-saldo-PRE-000004-cuanto'), '500');
      await pulsarClave(tester, const Key('baja-saldo-DES-000006-perdonar'));
      await escribirEnClave(tester, const Key('baja-saldo-DES-000006-motivo'), 'El radio apareció');
      await pulsarClave(tester, const Key('baja-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/terminate').single);
      expect(mandado['reasonCode'], 'abandono_servicio');
      expect(mandado['deductions'], [
        {'deductionId': 'des-4', 'action': 'cobrar_parte', 'amountMinor': 50000},
        {'deductionId': 'des-6', 'action': 'perdonar', 'reason': 'El radio apareció'},
      ]);
      expect(con('GET', '/deductions/at-termination'), hasLength(1));
    });

    testWidgets('si no debe nada, la baja no pide nada más', (tester) async {
      await montar(tester, (r) => expediente(r, veDescuentos: true));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      expect(cuerpo(con('POST', '/terminate').single).containsKey('deductions'), isFalse);
    });

    testWidgets('9C: con bienes a cargo, la baja pide resolver cada uno y lo manda', (tester) async {
      Map<String, Object?> bien(String id, String folio, String nombre, String familia, int? costo, {bool condicion = false, List<Object> lineas = const []}) => {
        'assetId': id,
        'version': 3,
        'code': folio,
        'name': nombre,
        'typeName': familia == 'celular' ? 'Celular' : familia == 'radio' ? 'Radio' : 'Herramienta',
        'family': familia,
        'since': '2026-12-01',
        'condition': 'buena',
        'costMinor': costo,
        'receiptCode': 'RES-000012',
        'requiresCondition': condicion,
        'lines': lineas,
      };
      _aCargo = {
        'employeeId': carlosId,
        'number': 17,
        'fullName': 'Carlos Fernando Ríos Lugo',
        'items': [
          bien('act-41', 'ACT-000041', 'Samsung A15', 'celular', 350000, lineas: [
            {'id': 'act-42', 'code': 'ACT-000042', 'number': '81 2345 6789', 'carrier': 'Telcel', 'plan': 'prepago'},
          ]),
          bien('act-50', 'ACT-000050', 'Radio Kenwood', 'radio', 180000, condicion: true),
          bien('act-60', 'ACT-000060', 'Taladro', 'herramienta', null),
        ],
        'costMinor': 530000,
        'receipts': ['RES-000012'],
      };
      await montar(tester, (r) => expediente(r, bienes: (darDeBaja: true, cobrar: true)));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      // NO SE DA DE BAJA HASTA RESOLVER CADA BIEN.
      expect(con('POST', '/terminate'), isEmpty);
      expect(find.text('Lo que tiene a cargo'), findsOneWidget);
      expect(find.byKey(const Key('baja-bienes-resuelve')), findsOneWidget);
      expect(find.textContaining('81 2345 6789'), findsWidgets);

      await pulsarClave(tester, const Key('baja-guardar'));
      expect(con('POST', '/terminate'), isEmpty, reason: 'Nada viene elegido.');
      expect(find.text('Elige qué pasa con ACT-000041.'), findsOneWidget);

      Future<void> elegir(String llave, String valor) async {
        tester.widget<RisegSelect<String>>(find.byKey(Key(llave))).onChanged!(valor);
        await tester.pumpAndSettle();
      }

      // LO DEVOLVIÓ: A LA BODEGA.
      await pulsarClave(tester, const Key('baja-bien-ACT-000041-devolvio'));
      await elegir('baja-bien-ACT-000041-sucursal', 'suc-1');
      await pulsarClave(tester, const Key('baja-bien-ACT-000041-condicion-buena'));

      // PASA A OTRA PERSONA: SU TIPO PIDE LA CONDICIÓN.
      await pulsarClave(tester, const Key('baja-bien-ACT-000050-pasa'));
      await elegir('baja-bien-ACT-000050-persona', 'emp-beto');
      await pulsarClave(tester, const Key('baja-guardar'));
      expect(con('POST', '/terminate'), isEmpty);
      expect(find.text('Elige en qué condición pasa.'), findsOneWidget);
      await pulsarClave(tester, const Key('baja-bien-ACT-000050-condicion-regular'));

      // SE PERDIÓ: SE LE COBRA.
      await pulsarClave(tester, const Key('baja-bien-ACT-000060-perdido'));
      await escribirEnClave(tester, const Key('baja-bien-ACT-000060-que-paso'), 'Lo dejó en el servicio y no apareció');
      await pulsarClave(tester, const Key('baja-bien-ACT-000060-cobrar-si'));
      await escribirEnClave(tester, const Key('baja-bien-ACT-000060-cuanto'), '800');
      await pulsarClave(tester, const Key('baja-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/terminate').single);
      expect(mandado['reasonCode'], 'abandono_servicio');
      expect(mandado['assets'], [
        {
          'assetId': 'act-41',
          'action': 'devolvio',
          'kind': 'sucursal',
          'branchId': 'suc-1',
          'serviceId': null,
          'place': null,
          'condition': 'buena',
        },
        {'assetId': 'act-50', 'action': 'pasa', 'employeeId': 'emp-beto', 'condition': 'regular'},
        {
          'assetId': 'act-60',
          'action': 'perdido',
          'reason': 'Lo dejó en el servicio y no apareció',
          'disposalReason': 'robado',
          'chargeMinor': 80000,
        },
      ]);
    });

    testWidgets('9C: sin dar de baja activos no se ofrece «se perdió»; sin cobrar, no se cobra', (tester) async {
      _aCargo = {
        'employeeId': carlosId,
        'number': 17,
        'fullName': 'Carlos Fernando Ríos Lugo',
        'items': [
          {
            'assetId': 'act-60',
            'version': 3,
            'code': 'ACT-000060',
            'name': 'Taladro',
            'typeName': 'Herramienta',
            'family': 'herramienta',
            'since': '2026-12-01',
            'condition': null,
            'costMinor': null,
            'receiptCode': null,
            'requiresCondition': false,
            'lines': <Object>[],
          },
        ],
        'costMinor': 0,
        'receipts': <String>[],
      };
      await montar(tester, (r) => expediente(r, bienes: (darDeBaja: false, cobrar: false)));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      expect(find.byKey(const Key('baja-bien-ACT-000060-devolvio')), findsOneWidget);
      expect(find.byKey(const Key('baja-bien-ACT-000060-pasa')), findsOneWidget);
      expect(find.byKey(const Key('baja-bien-ACT-000060-perdido')), findsNothing);
    });

    testWidgets('9C: sin nada a cargo, o con Activos apagado, la baja sigue como antes', (tester) async {
      await montar(tester, (r) => expediente(r, bienes: (darDeBaja: true, cobrar: true)));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      expect(con('GET', '/assets/at-termination'), hasLength(1));
      expect(cuerpo(con('POST', '/terminate').single)['assets'], isEmpty);

      pedidos.clear();
      _activosApagado = true;
      await montar(tester, (r) => expediente(r, bienes: (darDeBaja: true, cobrar: true)));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      expect(cuerpo(con('POST', '/terminate').single).containsKey('assets'), isFalse);
    });

    testWidgets('10B: su uniforme se recibe al darlo de baja y lo que no regresó se cobra', (tester) async {
      Map<String, Object?> ropa(String id, String nombre, String talla, int tiene, int costo, {bool reusa = true}) => {
        'deliveryLineId': id,
        'deliveryId': 'ent-1',
        'deliveryCode': 'ENT-000001',
        'deliveredOn': '2026-12-01',
        'receiptCode': 'RES-000011',
        'itemId': 'art-$id',
        'itemName': nombre,
        'unit': 'pieza',
        'size': talla,
        'condition': 'nuevo',
        'quantity': tiene,
        'open': tiene,
        'unitCostMinor': costo,
        'reusable': reusa,
      };
      _ropa = {
        'employeeId': carlosId,
        'number': 17,
        'fullName': 'Carlos Fernando Ríos Lugo',
        'position': 'Guardia',
        'active': true,
        'items': [
          ropa('ren-1', 'Playera polo bordada', 'G', 3, 25000),
          ropa('ren-2', 'Pantalón de trabajo', '32', 2, 32000),
          ropa('ren-3', 'Chamarra de invierno', 'G', 1, 45000),
        ],
        'pieces': 6,
        'valueMinor': 184000,
        'receipts': ['RES-000011'],
        'branches': [
          {'id': 'suc-1', 'code': 'BOD', 'name': 'Bodega Matriz'},
        ],
      };
      await montar(tester, (r) => expediente(r, uniforme: (cobrar: true)));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      // SE DECIDE EN EL MISMO PASO QUE LOS ACTIVOS; POR OMISIÓN, REGRESÓ TODO.
      expect(con('POST', '/terminate'), isEmpty);
      expect(find.byKey(const Key('baja-uniforme')), findsOneWidget);
      expect(find.byKey(const Key('baja-uniforme-cobro')), findsNothing);

      await escribirEnClave(tester, const Key('baja-uniforme-ren-2-regreso'), '1');
      await escribirEnClave(tester, const Key('baja-uniforme-ren-3-regreso'), '0');
      await pulsarClave(tester, const Key('baja-uniforme-ren-1-lavanderia'));
      expect(find.text(r'1 · se cobra $320.00'), findsOneWidget);
      expect(find.text(r'1 · se cobra $450.00'), findsOneWidget);

      // FALTA DECIR SI SE COBRA.
      await pulsarClave(tester, const Key('baja-guardar'));
      expect(con('POST', '/terminate'), isEmpty);
      expect(find.text('Elige si se le cobra lo que no regresó.'), findsOneWidget);

      await pulsarClave(tester, const Key('baja-uniforme-cobrar'));
      expect(find.text(r'Se le cobra $770.00 en su última nómina'), findsOneWidget);
      await pulsarClave(tester, const Key('baja-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/terminate').single);
      expect(mandado['uniform'], {
        'branchId': 'suc-1',
        'charge': true,
        'items': [
          {'deliveryLineId': 'ren-1', 'returned': 3, 'outcome': 'lavanderia'},
          {'deliveryLineId': 'ren-2', 'returned': 1, 'outcome': 'usado'},
          {'deliveryLineId': 'ren-3', 'returned': 0},
        ],
      });
    });

    testWidgets('10B: sin cobrar descuentos, lo que no regresó no se cobra; sin permiso, ni se pregunta', (tester) async {
      _ropa = {
        'employeeId': carlosId,
        'number': 17,
        'fullName': 'Carlos Fernando Ríos Lugo',
        'position': 'Guardia',
        'active': true,
        'items': [
          {
            'deliveryLineId': 'ren-3',
            'deliveryId': 'ent-1',
            'deliveryCode': 'ENT-000001',
            'deliveredOn': '2026-12-01',
            'receiptCode': null,
            'itemId': 'art-3',
            'itemName': 'Chamarra de invierno',
            'unit': 'pieza',
            'size': 'G',
            'condition': 'usado',
            'quantity': 1,
            'open': 1,
            'unitCostMinor': 22500,
            'reusable': true,
          },
        ],
        'pieces': 1,
        'valueMinor': 22500,
        'receipts': <String>[],
        'branches': <Object>[],
      };
      await montar(tester, (r) => expediente(r, uniforme: (cobrar: false)));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));
      await escribirEnClave(tester, const Key('baja-uniforme-ren-3-regreso'), '0');
      expect(find.byKey(const Key('baja-uniforme-cobrar')), findsNothing);
      expect(find.text('No se le cobra lo que no regresó'), findsOneWidget);
      await pulsarClave(tester, const Key('baja-guardar'));

      expect(cuerpo(con('POST', '/terminate').single)['uniform'], {
        'charge': false,
        'items': [
          {'deliveryLineId': 'ren-3', 'returned': 0},
        ],
      });

      pedidos.clear();
      await montar(tester, (r) => expediente(r));
      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      expect(con('GET', '/inventory/holdings/$carlosId'), isEmpty);
      expect(cuerpo(con('POST', '/terminate').single).containsKey('uniform'), isFalse);
    });

    testWidgets('9C: sin permiso de Activos ni se pregunta', (tester) async {
      await montar(tester, (r) => expediente(r));

      await pulsarClave(tester, const Key('expediente-dar-de-baja'));
      await pulsarClave(tester, const Key('baja-motivo-abandono_servicio'));
      await pulsarClave(tester, const Key('baja-guardar'));

      expect(con('GET', '/assets/at-termination'), isEmpty);
      expect(cuerpo(con('POST', '/terminate').single).containsKey('assets'), isFalse);
    });

    testWidgets('reingresar con antecedentes pide marcar que se revisaron', (tester) async {
      await montar(tester, (r) => expediente(r, id: jorgeId));

      await pulsarClave(tester, const Key('expediente-reingresar'));
      expect(find.byKey(const Key('reingreso-antecedentes')), findsOneWidget);
      expect(find.text('No. 29'), findsOneWidget);

      await pulsarClave(tester, const Key('reingreso-donde-todaviaNo'));
      await pulsarClave(tester, const Key('reingreso-guardar'));
      expect(find.textContaining('Marca que revisaste'), findsOneWidget);
      expect(con('POST', '/rehire'), isEmpty);

      await pulsarClave(tester, const Key('reingreso-reviso'));
      await pulsarClave(tester, const Key('reingreso-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$jorgeId/rehire').single);
      expect(mandado['acknowledgedWarnings'], isTrue);
      expect(mandado.containsKey('positionId'), isFalse);
    });

    testWidgets('el sueldo con fecha futura queda programado', (tester) async {
      await montar(tester, (r) => expediente(r, cambiaSueldo: true));

      await pulsarClave(tester, const Key('expediente-cambiar-sueldo'));
      expect(find.byKey(const Key('sueldo-hoy')), findsOneWidget);

      final enero = DiaDeNegocio.hoy().masDias(15);
      tester.widget<CampoDeFecha>(find.byKey(const Key('sueldo-fecha'))).alElegir(enero);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sueldo-programado')), findsOneWidget);

      await escribirEnClave(tester, const Key('sueldo-sueldo'), '12400');
      await escribirEnClave(tester, const Key('sueldo-bono'), '600');

      // EL DÍA ES DEL SUELDO, SIN EL BONO: 11,400 / 30 y 12,400 / 30.
      final dia = tester.widget<Vidrio>(find.byKey(const Key('sueldo-dia'))).valor;
      expect(dia, contains('380.00'));
      expect(dia, contains('413.33'));
      await pulsarClave(tester, const Key('sueldo-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/salary-terms').single);
      expect(mandado['startsOn'], enero.enTexto);
      expect(mandado['monthlySalaryMinor'], 1240000);
      expect(mandado['monthlyBonusMinor'], 60000);
    });

    testWidgets('al que trabaja fines de semana se le puede pagar por día', (tester) async {
      await montar(tester, (r) => expediente(r, cambiaSueldo: true));

      await pulsarClave(tester, const Key('expediente-cambiar-sueldo'));
      await pulsarClave(tester, const Key('sueldo-sueldo-por-dia'));
      expect(find.text('Pago por día'), findsWidgets);
      // POR DÍA NO HAY «DÍA DE SUELDO»: el día es lo que se le paga.
      expect(find.byKey(const Key('sueldo-dia')), findsNothing);

      await escribirEnClave(tester, const Key('sueldo-sueldo'), '');
      await pulsarClave(tester, const Key('sueldo-guardar'));
      expect(find.text('Escribe cuánto gana por día.'), findsOneWidget);

      await escribirEnClave(tester, const Key('sueldo-sueldo'), '550');
      await pulsarClave(tester, const Key('sueldo-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/salary-terms').single);
      expect(mandado['salaryBasis'], 'diario');
      expect(mandado['dailySalaryMinor'], 55000);
      expect(mandado['monthlySalaryMinor'], 0);
      expect(mandado['monthlyBonusMinor'], 80000);
    });

    testWidgets('el expediente dice cuánto gana por día y así se corrige', (tester) async {
      _sueldos = [
        {
          'id': 's1',
          'assignmentId': 'asg-1',
          'monthlySalaryMinor': 0,
          'monthlyBonusMinor': 0,
          'salaryBasis': 'diario',
          'dailySalaryMinor': 50000,
          'currency': 'MXN',
          'startsOn': '2025-03-01',
          'endsOn': null,
          'notes': null,
          'isValid': true,
          'invalidatedAt': null,
          'invalidationReason': null,
        },
      ];

      await montar(tester, (r) => expediente(r, cambiaSueldo: true));

      expect(find.text('Pago por día'), findsOneWidget);
      expect(find.text('\$500.00'), findsOneWidget);

      await pulsarClave(tester, const Key('expediente-corregir-sueldo'));
      expect(find.text('El pago bueno por día'), findsOneWidget);

      await escribirEnClave(tester, const Key('anular-sueldo'), '450');
      await escribirEnClave(tester, const Key('anular-motivo'), 'Era 450 el día.');
      await pulsarClave(tester, const Key('anular-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/salary-terms/s1/invalidate').single);
      expect(mandado['salaryBasis'], 'diario');
      expect(mandado['dailySalaryMinor'], 45000);
      expect(mandado['monthlySalaryMinor'], 0);
    });

    testWidgets('un sueldo de antes dice hasta cuándo duró: el día antes del siguiente', (
      tester,
    ) async {
      Map<String, Object?> tramo(String id, int sueldo, String desde) => {
        'id': id,
        'assignmentId': 'asg-1',
        'monthlySalaryMinor': sueldo,
        'monthlyBonusMinor': 80000,
        'currency': 'MXN',
        'startsOn': desde,
        'endsOn': null,
        'notes': null,
        'isValid': true,
        'invalidatedAt': null,
        'invalidationReason': null,
      };
      _sueldos = [tramo('s0', 1000000, '2024-05-02'), tramo('s1', 1140000, '2025-03-01')];

      await montar(tester, (r) => expediente(r));

      expect(find.textContaining('del 2/may/2024 al 28/feb/2025'), findsOneWidget);
    });

    testWidgets('un sueldo mal capturado se anula con motivo, no se edita', (tester) async {
      await montar(tester, (r) => expediente(r, cambiaSueldo: true));

      await pulsarClave(tester, const Key('expediente-corregir-sueldo'));
      expect(find.byKey(const Key('anular-el-malo')), findsOneWidget);

      // SIN MOTIVO NO SE ANULA.
      await pulsarClave(tester, const Key('anular-guardar'));
      expect(con('POST', '/invalidate'), isEmpty);

      await escribirEnClave(tester, const Key('anular-sueldo'), '11000');
      await escribirEnClave(tester, const Key('anular-motivo'), 'Se capturó con el de otro.');
      await pulsarClave(tester, const Key('anular-guardar'));

      final mandado = cuerpo(con('POST', '/employees/$carlosId/salary-terms/s1/invalidate').single);
      expect(mandado['monthlySalaryMinor'], 1100000);
      expect(mandado['monthlyBonusMinor'], 80000);
      expect(mandado['reason'], 'Se capturó con el de otro.');
    });

    testWidgets('la vista previa de la ficha se pide por POST, sin datos protegidos', (
      tester,
    ) async {
      await montar(tester, (r) => expediente(r));

      await pulsarClave(tester, const Key('expediente-generar-ficha'));
      expect(find.text('Va siempre'), findsNWidgets(3));
      expect(find.text('No lo tiene capturado'), findsOneWidget);

      await pulsarClave(tester, const Key('ficha-ver'));

      final pedido = cuerpo(con('POST', '/technical-sheet/preview').single);
      expect(pedido['fields'], ['full_name', 'age', 'experience', 'position', 'contact', 'drug_test']);
      expect(pedido['drugTestEvaluationId'], 'ev1');
      expect(archivos.single.tipo, 'application/pdf');
      // VER NO GUARDA: no se emitió ninguna.
      expect(con('POST', '/technical-sheets'), isEmpty);
    });

    testWidgets('sin ver datos protegidos, la ficha no ofrece lo sensible', (tester) async {
      await montar(
        tester,
        (r) => expediente(
          r,
          captura: (administra: true, protegidos: false, administraProtegidos: false, sueldo: false),
        ),
      );

      await pulsarClave(tester, const Key('expediente-generar-ficha'));
      expect(find.text('Con permiso de datos protegidos'), findsNWidgets(2));

      await pulsarClave(tester, const Key('ficha-ver'));
      expect(
        cuerpo(con('POST', '/technical-sheet/preview').single)['fields'],
        ['full_name', 'age', 'experience', 'position'],
      );
    });
  });

  // =========================================================================
  testWidgets('Empleados dice cuántas vacantes hay y dónde', (tester) async {
    await montar(
      tester,
      (r) => EmpleadosWebScreen(
        repositorio: r,
        empresaId: empresaDePrueba,
        alAbrir: (_) {},
        alVerBajas: () {},
      ),
    );

    expect(find.byKey(const Key('empleados-sin-cubrir')), findsOneWidget);
    expect(find.text('3 vacantes'), findsOneWidget);
    expect(find.text('Faltan 3 de 4'), findsOneWidget);
    expect(find.text('Hospital San Rafael · Grupo San Rafael'), findsOneWidget);
  });
}

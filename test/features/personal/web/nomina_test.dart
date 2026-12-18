// NÓMINA 8A — Personal › Nómina: la lista con su portada, generar, «Cómo pagas» con sus
// calendarios y quién va en cada uno, y el asistente del calendario.
//
// Lo que defienden: que lo cancelado vaya en su propia pestaña, que generar tome el primer
// periodo sin nómina y avise de las faltas cubiertas y de quien queda fuera, que el asistente
// no avance sin nombre y mande las reglas que se eligieron, que cambiar a varias personas
// mande a todas, que cancelar pida el motivo, y que cada botón aparezca sólo con su permiso.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/presentation/nomina_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const _todo = (
  configurar: true,
  generar: true,
  modificar: true,
  cerrar: true,
  corregir: true,
  cancelar: true,
  registrarPago: true,
  corregirPago: true,
  cancelarPago: true,
);
const _soloVer = (
  configurar: false,
  generar: false,
  modificar: false,
  cerrar: false,
  corregir: false,
  cancelar: false,
  registrarPago: false,
  corregirPago: false,
  cancelarPago: false,
);

Map<String, dynamic> _calendarioEnJson({
  String id = 'cal-q',
  String nombre = 'Quincena de campo',
  String frecuencia = 'quincenal',
  int personas = 12,
  Map<String, dynamic>? cancelacion,
}) => {
  'id': id,
  'version': 3,
  'name': nombre,
  'frequency': frecuencia,
  'firstPeriodStart': '2026-01-01',
  'payRule': frecuencia == 'semanal' ? 'dia_semana' : 'dia_del_mes',
  'holidayRule': 'adelanta',
  'weekStart': frecuencia == 'semanal' ? 1 : null,
  'payWeekday': frecuencia == 'semanal' ? 5 : null,
  'payWeekOffset': frecuencia == 'semanal' ? 1 : null,
  'payDaysAfter': null,
  'payDay': frecuencia == 'semanal' ? null : 20,
  'payMonthOffset': frecuencia == 'semanal' ? null : 0,
  'secondPayDay': frecuencia == 'quincenal' ? 5 : null,
  'secondPayMonthOffset': frecuencia == 'quincenal' ? 1 : null,
  'dayDivisor': 'treinta',
  'fullPeriod': 'dias_del_periodo',
  'absenceRule': 'dia',
  'defaultFor': frecuencia == 'quincenal' ? 'servicio' : null,
  'bonuses': [
    {'id': 'b-1', 'kind': 'acordado', 'name': 'Bono acordado', 'amountMinor': null, 'when': 'ultimo_pago_mes', 'absences': 'pierde_1'},
  ],
  'people': personas,
  'nextPeriods': [
    {'start': '2026-12-16', 'end': '2026-12-31', 'scheduledPayDate': '2027-01-05', 'payDate': '2027-01-05', 'notice': null, 'days': 16},
  ],
  'cancellation': cancelacion,
  'status': cancelacion == null ? 'activo' : 'cancelado',
};

final _quincena = _calendarioEnJson();
final _semana = _calendarioEnJson(id: 'cal-s', nombre: 'Semana de oficina', frecuencia: 'semanal', personas: 3);
final _viejo = _calendarioEnJson(
  id: 'cal-x',
  nombre: 'Catorcena vieja',
  frecuencia: 'catorcenal',
  personas: 0,
  cancelacion: {'at': '2026-11-02T18:00:00Z', 'by': 'Ana Torres', 'reason': 'Ya nadie cobra así'},
);

Map<String, dynamic> _personaEnJson(String id, int numero, String nombre, {Map<String, dynamic>? calendario}) => {
  'employeeId': id,
  'number': numero,
  'fullName': nombre,
  'destination': 'Plaza Norte',
  'clientName': 'Inmobiliaria Sur',
  'destinationKind': 'servicio',
  'calendarId': calendario?['id'],
  'calendarName': calendario?['name'],
  'calendarFrequency': calendario?['frequency'],
  'since': calendario == null ? null : '2026-01-01',
};

Map<String, dynamic> _renglonEnJson({
  String id = 'emp-17',
  int numero = 17,
  String nombre = 'Carlos Ruiz',
  List<Map<String, dynamic>> faltas = const [],
}) => {
  'employeeId': id,
  'number': numero,
  'fullName': nombre,
  'salaryBasis': 'mensual',
  'payableDays': 16,
  'workedDays': 16,
  'baseMinor': 640000,
  'dayRateMinor': 40000,
  'dailyRateMinor': null,
  'absences': 0,
  'absenceDeductionMinor': 0,
  'bonusMinor': 100000,
  'otherDeductionsMinor': 0,
  'totalMinor': 740000,
  'currency': 'MXN',
  'bonuses': [
    {'kind': 'acordado', 'name': 'Bono acordado', 'when': 'ultimo_pago_mes', 'absences': 'pierde_1', 'amountMinor': 100000},
  ],
  'coveredAbsences': faltas,
};

Map<String, dynamic> _detalleEnJson({String id = 'nom-1', String folio = 'NOM-000001', String estado = 'borrador'}) => {
  'id': id,
  'code': folio,
  'calendarId': 'cal-q',
  'calendarName': 'Quincena de campo',
  'frequency': 'quincenal',
  'periodStart': '2026-12-01',
  'periodEnd': '2026-12-15',
  'payDate': '2026-12-18',
  'status': estado,
  'lines': [_renglonEnJson()],
  'excluded': [],
  'totalMinor': 740000,
  'currency': 'MXN',
};

Map<String, dynamic> _enLaListaEnJson({String id = 'nom-1', String folio = 'NOM-000001', String estado = 'borrador'}) => {
  'id': id,
  'code': folio,
  'calendarId': 'cal-q',
  'calendarName': 'Quincena de campo',
  'frequency': 'quincenal',
  'periodStart': '2026-12-01',
  'periodEnd': '2026-12-15',
  'payDate': '2026-12-18',
  'people': 12,
  'totalMinor': 8880000,
  'currency': 'MXN',
  'status': estado,
};

/// Lo que responde el motor al guardar un calendario; nulo: lo guarda.
http.Response? _alGuardar;

http.Response _respuestaDeNomina(http.Request p) {
  final ruta = p.url.path;
  final q = p.url.queryParameters;

  if (p.method == 'GET' && ruta.endsWith('/payroll/calendars')) {
    return enJson(
      q['status'] == 'cancelado'
          ? {'calendars': [_viejo], 'withoutCalendar': 0}
          : {'calendars': [_quincena, _semana], 'withoutCalendar': 1},
    );
  }
  if (p.method == 'POST' && ruta.endsWith('/payroll/calendars/preview')) {
    return enJson({
      'periods': [
        {'start': '2026-12-16', 'end': '2026-12-31', 'payDate': '2027-01-05', 'notice': null},
        {'start': '2027-01-01', 'end': '2027-01-15', 'payDate': '2027-01-20', 'notice': null},
      ],
    });
  }
  if (p.method == 'POST' && ruta.endsWith('/payroll/calendars')) {
    final cuerpo = jsonDecode(p.body) as Map<String, dynamic>;
    return _alGuardar ?? enJson({..._quincena, 'id': 'cal-n', 'name': cuerpo['name']}, 201);
  }
  if (p.method == 'POST' && ruta.endsWith('/payroll/calendars/cal-s/cancel')) {
    return enJson(_calendarioEnJson(
      id: 'cal-s',
      nombre: 'Semana de oficina',
      frecuencia: 'semanal',
      personas: 0,
      cancelacion: {'at': '2026-12-18T10:00:00Z', 'by': 'Ana Torres', 'reason': 'x'},
    ));
  }
  if (p.method == 'GET' && ruta.endsWith('/payroll/calendars/cal-q/periods')) {
    return enJson({
      'periods': [
        {'start': '2026-12-01', 'end': '2026-12-15', 'payDate': '2026-12-18', 'notice': null, 'payrollCode': 'NOM-000001', 'payrollStatus': 'borrador'},
        {'start': '2026-12-16', 'end': '2026-12-31', 'payDate': '2027-01-05', 'notice': 'Se adelanta por día festivo', 'payrollCode': null, 'payrollStatus': null},
        {'start': '2027-01-01', 'end': '2027-01-15', 'payDate': '2027-01-20', 'notice': null, 'payrollCode': null, 'payrollStatus': null},
      ],
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/payroll/people')) {
    return enJson([
      _personaEnJson('emp-17', 17, 'Carlos Ruiz', calendario: _quincena),
      _personaEnJson('emp-29', 29, 'Jorge Lara'),
      _personaEnJson('emp-31', 31, 'Eduardo Pinto', calendario: _semana),
    ]);
  }
  if (p.method == 'POST' && ruta.endsWith('/payroll/people/assign')) {
    final cuerpo = jsonDecode(p.body) as Map<String, dynamic>;
    return enJson({
      'changes': [
        for (final id in cuerpo['employeeIds'] as List) {'employeeId': id, 'fullName': id, 'startsOn': '2027-01-01'},
      ],
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/payroll/summary')) {
    return enJson({
      'year': 2026,
      'paidMinor': 152340000,
      'currency': 'MXN',
      'next': [
        {
          'calendarId': 'cal-q',
          'calendarName': 'Quincena de campo',
          'frequency': 'quincenal',
          'periodStart': '2026-12-16',
          'periodEnd': '2026-12-31',
          'payDate': '2027-01-05',
          'payrollCode': null,
          'payrollStatus': null,
          'totalMinor': null,
        },
      ],
      'withoutCalendar': 1,
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/payroll/payrolls/preview')) {
    return enJson({
      'calendarId': 'cal-q',
      'calendarName': 'Quincena de campo',
      'frequency': 'quincenal',
      'period': {'start': q['periodStart'], 'end': '2026-12-31', 'payDate': '2027-01-05', 'notice': null},
      'firstPaymentOfMonth': false,
      'lastPaymentOfMonth': true,
      'lines': [
        _renglonEnJson(
          faltas: [
            {'overtimeId': 'tex-16', 'overtimeCode': 'TEX-000016', 'occurredOn': '2026-12-20', 'decision': 'pendiente'},
          ],
        ),
      ],
      'excluded': [
        {'employeeId': 'emp-29', 'number': 29, 'fullName': 'Jorge Lara', 'reason': 'No tiene sueldo acordado.'},
      ],
      'totalMinor': 740000,
      'currency': 'MXN',
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/payroll/payrolls')) {
    return enJson([
      if (q['status'] == 'cancelada')
        _enLaListaEnJson(id: 'nom-0', folio: 'NOM-000000', estado: 'cancelada')
      else
        _enLaListaEnJson(),
    ]);
  }
  if (p.method == 'GET' && ruta.endsWith('/payroll/payrolls/nom-1')) return enJson(_detalleEnJson());
  if (p.method == 'GET' && ruta.endsWith('/payroll/payrolls/nom-2')) {
    return enJson(_detalleEnJson(id: 'nom-2', folio: 'NOM-000002'));
  }
  if (p.method == 'POST' && ruta.endsWith('/payroll/payrolls')) {
    return enJson(_detalleEnJson(id: 'nom-2', folio: 'NOM-000002'), 201);
  }

  return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
}

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    _alGuardar = null;
  });

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Future<void> montar(WidgetTester tester, {PermisosDeNomina permisos = _todo}) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = PersonalRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return _respuestaDeNomina(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: NominaWebScreen(
          repositorio: repositorio.nomina,
          empresaId: empresaDePrueba,
          permisos: permisos,
          guardia: GuardiaDeSalida(),
          alVerExpediente: (id) => abiertos.add('expediente $id'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  /// El asistente espera un momento antes de pedir las fechas.
  Future<void> esperarLasFechas(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  Future<void> irAComoPagas(WidgetTester tester) => tocar(tester, 'nomina-parte-1');

  // =========================================================================
  group('las nóminas', () {
    testWidgets('la portada, la lista y las canceladas en su pestaña', (tester) async {
      await montar(tester);

      expect(find.byKey(const Key('nomina-portada')), findsOneWidget);
      expect(find.textContaining(RegExp('nómina · ', caseSensitive: false)), findsOneWidget);
      expect(find.byKey(const Key('nomina-proxima-cal-q')), findsOneWidget);
      expect(find.text('Sin generar'), findsOneWidget);
      expect(find.byKey(const Key('nomina-sin-calendario')), findsOneWidget);
      expect(find.textContaining('en tus 2 calendarios'), findsOneWidget);

      expect(find.text('NOM-000001'), findsOneWidget);
      expect(find.text('NOM-000000'), findsNothing);
      expect(con('GET', '/payroll/payrolls').last.url.queryParameters['status'], isNull);

      await tocar(tester, 'nomina-canceladas');

      expect(con('GET', '/payroll/payrolls').last.url.queryParameters['status'], 'cancelada');
      expect(find.text('NOM-000000'), findsOneWidget);
      expect(find.text('NOM-000001'), findsNothing);
    });

    testWidgets('al tocar una abre su página con cada persona, y se vuelve a la lista', (tester) async {
      await montar(tester);

      await tester.tap(find.text('NOM-000001'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('nomina-detalle')), findsOneWidget);
      expect(find.byKey(const Key('nomina-tabla')), findsNothing);
      expect(find.byKey(const Key('nomina-renglon-17')), findsOneWidget);
      expect(find.text('Carlos Ruiz'), findsOneWidget);
      expect(find.text('No. 17'), findsOneWidget);

      await tocar(tester, 'nomina-parte-0');

      expect(find.byKey(const Key('nomina-detalle')), findsNothing);
      expect(find.byKey(const Key('nomina-tabla')), findsOneWidget);
    });

    testWidgets('generar toma el primer periodo sin nómina, avisa y la manda', (tester) async {
      await montar(tester);

      await tocar(tester, 'nomina-generar');

      expect(con('GET', '/payroll/calendars/cal-q/periods'), hasLength(1));
      final armado = con('GET', '/payroll/payrolls/preview').single.url.queryParameters;
      expect(armado['calendarId'], 'cal-q');
      expect(armado['periodStart'], '2026-12-16', reason: 'El 1–15 ya tiene nómina: no sale.');

      expect(find.byKey(const Key('generar-entran')), findsOneWidget);
      expect(find.text('1 persona'), findsWidgets);
      expect(find.text('1 falta cubierta con tiempo extra'), findsOneWidget);
      expect(find.textContaining('Carlos Ruiz faltó el'), findsOneWidget);
      expect(find.byKey(const Key('generar-fuera-29')), findsOneWidget);
      expect(find.text('No tiene sueldo acordado.'), findsOneWidget);
      expect(find.textContaining('Se adelanta por día festivo'), findsOneWidget);

      await tocar(tester, 'generar-guardar');

      final mandado = cuerpo(con('POST', '/payroll/payrolls').single);
      expect(mandado, {'calendarId': 'cal-q', 'periodStart': '2026-12-16'});
      expect(find.text('Se generó la nómina NOM-000002, en borrador.'), findsOneWidget);
      expect(find.byKey(const Key('nomina-detalle')), findsOneWidget, reason: 'Se abre para revisarla.');
    });

    testWidgets('desde quien queda fuera se abre su expediente', (tester) async {
      await montar(tester);
      await tocar(tester, 'nomina-generar');

      await tocar(tester, 'generar-fuera-29-accion');

      expect(abiertos, ['expediente emp-29']);
      expect(find.byKey(const Key('generar-guardar')), findsNothing);
    });

    testWidgets('sin permiso de generar no sale el botón', (tester) async {
      await montar(tester, permisos: _soloVer);

      expect(find.byKey(const Key('nomina-generar')), findsNothing);
      expect(find.text('NOM-000001'), findsOneWidget);
    });
  });

  // =========================================================================
  group('cómo pagas', () {
    testWidgets('los calendarios, el aviso de quien no tiene y los cancelados aparte', (tester) async {
      await montar(tester);
      await irAComoPagas(tester);

      expect(find.byKey(const Key('como-pagas-portada')), findsOneWidget);
      expect(find.byKey(const Key('como-pagas-calendario-Quincena de campo')), findsOneWidget);
      expect(find.byKey(const Key('como-pagas-calendario-Semana de oficina')), findsOneWidget);
      expect(find.byKey(const Key('como-pagas-calendario-Catorcena vieja')), findsNothing);
      expect(find.byKey(const Key('como-pagas-aviso')), findsOneWidget);
      expect(find.text('Jorge Lara'), findsOneWidget);

      await tocar(tester, 'como-pagas-cancelados');

      expect(find.byKey(const Key('como-pagas-calendario-Catorcena vieja')), findsOneWidget);
      expect(find.byKey(const Key('como-pagas-calendario-Quincena de campo')), findsNothing);
      expect(find.textContaining('Ya nadie cobra así'), findsOneWidget);
    });

    testWidgets('cambiar a varias personas de calendario las manda a todas', (tester) async {
      await montar(tester);
      await irAComoPagas(tester);

      await tocar(tester, 'como-pagas-elegir-29');
      await tocar(tester, 'como-pagas-elegir-31');
      expect(find.textContaining('Cambiar a 2'), findsOneWidget);

      await tocar(tester, 'como-pagas-cambiar');
      await tocar(tester, 'cambiar-calendario-guardar');
      expect(con('POST', '/people/assign'), isEmpty, reason: 'Sin calendario elegido no se manda.');
      expect(find.text('Elige el calendario.'), findsOneWidget);

      await tocar(tester, 'cambiar-calendario-cal-q');
      await tocar(tester, 'cambiar-calendario-guardar');

      final mandado = cuerpo(con('POST', '/people/assign').single);
      expect(mandado['calendarId'], 'cal-q');
      expect(mandado['employeeIds'], ['emp-29', 'emp-31']);
      expect(find.textContaining('Quedaron 2 personas en su nuevo calendario'), findsOneWidget);
    });

    testWidgets('cancelar un calendario pide el motivo y manda su versión', (tester) async {
      await montar(tester);
      await irAComoPagas(tester);

      await tocar(tester, 'como-pagas-cancelar-Semana de oficina');
      await tocar(tester, 'cancelar-calendario-guardar');
      expect(con('POST', '/cancel'), isEmpty);

      await escribirEnClave(tester, const Key('cancelar-calendario-motivo'), 'Ya pasaron todos a quincena');
      await tocar(tester, 'cancelar-calendario-guardar');

      final mandado = cuerpo(con('POST', '/payroll/calendars/cal-s/cancel').single);
      expect(mandado, {'version': 3, 'reason': 'Ya pasaron todos a quincena'});
      expect(find.textContaining('Se canceló el calendario'), findsOneWidget);
    });

    testWidgets('sin permiso de configurar sólo se ve', (tester) async {
      await montar(tester, permisos: _soloVer);
      await irAComoPagas(tester);

      expect(find.byKey(const Key('como-pagas-calendario-Quincena de campo')), findsOneWidget);
      expect(find.byKey(const Key('como-pagas-nuevo')), findsNothing);
      expect(find.byKey(const Key('como-pagas-cambiar-Quincena de campo')), findsNothing);
      expect(find.byKey(const Key('como-pagas-cancelar-Quincena de campo')), findsNothing);
      expect(find.byKey(const Key('como-pagas-elegir-29')), findsNothing);
    });
  });

  // =========================================================================
  group('el asistente del calendario', () {
    testWidgets('no avanza sin nombre y manda las reglas que se eligieron', (tester) async {
      await montar(tester);
      await irAComoPagas(tester);

      await tocar(tester, 'como-pagas-nuevo');
      await esperarLasFechas(tester);
      expect(con('POST', '/calendars/preview'), isNotEmpty, reason: 'Las fechas se ven desde el principio.');

      await tocar(tester, 'calendario-siguiente');
      expect(find.textContaining(RegExp('paso 1 de 3', caseSensitive: false)), findsOneWidget);

      await escribirEnClave(tester, const Key('calendario-nombre'), 'Quincena de limpieza');
      await tocar(tester, 'calendario-frecuencia-2');
      await esperarLasFechas(tester);
      expect(cuerpo(con('POST', '/calendars/preview').last)['frequency'], 'quincenal');

      await tocar(tester, 'calendario-siguiente');
      expect(find.textContaining(RegExp('paso 2 de 3', caseSensitive: false)), findsOneWidget);
      await tocar(tester, 'calendario-divisor-treinta_punto_cuatro');
      await tocar(tester, 'calendario-siguiente');
      expect(find.textContaining(RegExp('paso 3 de 3', caseSensitive: false)), findsOneWidget);

      await tocar(tester, 'calendario-otro-bono');
      await tocar(tester, 'calendario-guardar');
      expect(con('POST', '/payroll/calendars'), isEmpty, reason: 'El bono nuevo no tiene nombre ni monto.');

      await escribirEnClave(tester, const Key('calendario-bono-0-nombre'), 'Puntualidad');
      await escribirEnClave(tester, const Key('calendario-bono-0-monto'), '500');
      await tocar(tester, 'calendario-guardar');

      final mandado = cuerpo(con('POST', '/payroll/calendars').single);
      expect(mandado['name'], 'Quincena de limpieza');
      expect(mandado['frequency'], 'quincenal');
      expect(mandado['payRule'], 'dia_del_mes');
      expect(mandado['payDay'], 20);
      expect(mandado['secondPayDay'], 5);
      expect(mandado['weekStart'], isNull);
      expect(mandado['dayDivisor'], 'treinta_punto_cuatro');
      expect(mandado['bonuses'], [
        {'kind': 'acordado', 'name': 'Bono acordado', 'when': 'ultimo_pago_mes', 'absences': 'pierde_1'},
        {'kind': 'fijo', 'name': 'Puntualidad', 'amountMinor': 50000, 'when': 'cada_pago', 'absences': 'pierde_1'},
      ]);
      expect(find.text('Se guardó el calendario «Quincena de limpieza».'), findsOneWidget);
    });

    testWidgets('cambiar un calendario pide el motivo y manda la versión leída', (tester) async {
      await montar(tester);
      await irAComoPagas(tester);

      await tocar(tester, 'como-pagas-cambiar-Semana de oficina');
      await esperarLasFechas(tester);
      await tocar(tester, 'calendario-siguiente');
      await tocar(tester, 'calendario-siguiente');
      await tocar(tester, 'calendario-guardar');
      expect(con('POST', '/correct'), isEmpty, reason: 'Falta el motivo.');

      await escribirEnClave(tester, const Key('calendario-motivo'), 'Ahora se paga el jueves');
      await tocar(tester, 'calendario-guardar');

      expect(con('POST', '/payroll/calendars/cal-s/correct'), hasLength(1));
      final mandado = cuerpo(con('POST', '/payroll/calendars/cal-s/correct').single);
      expect(mandado['version'], 3);
      expect(mandado['reason'], 'Ahora se paga el jueves');
      expect(mandado['frequency'], 'semanal');
      expect(mandado['payWeekday'], 5);
    });
  });
}

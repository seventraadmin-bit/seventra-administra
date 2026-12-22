// NÓMINA 8B — una nómina abierta: su portada, sus personas, el renglón de cada una, actualizar
// desde Personal, cerrar, corregir y cancelar.
//
// Lo que defienden: que una falta cubierta nunca se descuente sola y que «Otro» pida importe y
// motivo; que devolver o quitar un bono pida motivo; que los otros pagos y descuentos lleguen
// al motor; que cerrar no se active con decisiones pendientes; que una cerrada se corrija con
// motivo por su propia ruta; que cancelar pida el motivo; y que sin permisos todo sea de ver.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/modelos/nomina.dart' show RenglonDeNomina;
import 'package:riseg_one/features/personal/web/presentation/nomina_detalle_web.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const _todo = (
  modificar: true,
  cerrar: true,
  corregir: true,
  cancelar: true,
  registrarPago: true,
  corregirPago: true,
  cancelarPago: true,
);
const _soloVer = (
  modificar: false,
  cerrar: false,
  corregir: false,
  cancelar: false,
  registrarPago: false,
  corregirPago: false,
  cancelarPago: false,
);

Map<String, dynamic> _renglon({
  String decision = 'pendiente',
  int total = 740000,
  List<Map<String, dynamic>> ajustes = const [],
  bool conEventos = false,
}) => {
  'employeeId': 'emp-17',
  'number': 17,
  'fullName': 'Carlos Ruiz',
  'salaryBasis': 'mensual',
  'payableDays': 15,
  'workedDays': 15,
  'baseMinor': 600000,
  'dayRateMinor': 40000,
  'oneAbsenceMinor': 40000,
  'dailyRateMinor': null,
  'absences': 0,
  'absenceDeductionMinor': decision == 'descontar' ? 40000 : 0,
  'bonusMinor': 0,
  'otherPaymentsMinor': 0,
  'otherDeductionsMinor': 0,
  'totalMinor': total,
  'currency': 'MXN',
  'bonuses': [
    {
      'kind': 'otro',
      'name': 'Puntualidad',
      'when': 'cada_pago',
      'absences': 'pierde_1',
      'nominalMinor': 15000,
      'amountMinor': decision == 'descontar' ? 0 : 15000,
    },
  ],
  'coveredAbsences': [
    {
      'overtimeId': 'tex-16',
      'overtimeCode': 'TEX-000016',
      'occurredOn': '2026-12-09',
      'decision': decision,
      'deductionMinor': decision == 'descontar' ? 40000 : 0,
      'coveredBy': 'Ana Rosa Castillo',
    },
  ],
  'adjustments': ajustes,
  if (conEventos) ...{
    'eventPayMinor': 180000,
    'eventShifts': [
      for (final (id, dia) in [('t-1', '09'), ('t-2', '10')])
        {
          'shiftId': id,
          'eventId': 'evt-3',
          'eventCode': 'EVT-000003',
          'eventName': 'Boda Garza Treviño',
          'position': 'Guardia',
          'startsAt': '2026-12-${dia}T17:00:00',
          'endsAt': '2026-12-${dia}T23:00:00',
          'hours': 6,
          'payMinor': 90000,
        },
    ],
  },
};

Map<String, dynamic> _detalle({
  String estado = 'borrador',
  String decision = 'pendiente',
  int version = 4,
  bool conEventos = false,
}) => {
  'id': 'nom-1',
  'code': 'NOM-000001',
  'version': version,
  'calendarId': 'cal-q',
  'calendarName': 'Quincena de campo',
  'frequency': 'quincenal',
  'periodStart': '2026-12-01',
  'periodEnd': '2026-12-15',
  'payDate': '2026-12-18',
  'status': estado,
  'lines': [_renglon(decision: decision, conEventos: conEventos)],
  'excluded': [
    {'employeeId': 'emp-29', 'number': 29, 'fullName': 'Jorge Lara', 'reason': 'No tiene sueldo acordado.'},
  ],
  'totalMinor': 740000,
  'currency': 'MXN',
  'createdAt': '2026-12-16T15:00:00Z',
  'createdBy': 'Ana Torres',
};

void main() {
  final pedidos = <http.Request>[];
  final avisos = <String>[];
  late Map<String, dynamic> nomina;

  setUp(() {
    pedidos.clear();
    avisos.clear();
    nomina = _detalle();
  });

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  http.Response responder(http.Request p) {
    final ruta = p.url.path;

    if (p.method == 'GET' && ruta.endsWith('/payroll/payrolls/nom-1')) return enJson(nomina);
    if (p.method == 'GET' && ruta.endsWith('/nom-1/history')) {
      return enJson([
        {'kind': 'generada', 'at': '2026-12-16T15:00:00Z', 'by': 'Ana Torres', 'reason': null, 'changes': ['1 persona'], 'totalMinor': 740000},
      ]);
    }
    if (p.method == 'POST' && ruta.endsWith('/lines/emp-17/preview')) {
      return enJson(_renglon(decision: 'descontar', total: 700000));
    }
    if (p.method == 'POST' && (ruta.endsWith('/lines/emp-17') || ruta.endsWith('/lines/emp-17/correct'))) {
      return enJson(_detalle(estado: nomina['status'] as String, decision: 'descontar', version: 5));
    }
    if (p.method == 'GET' && ruta.endsWith('/nom-1/refresh-preview')) {
      return enJson({
        'changes': [
          {'kind': 'entra', 'number': 31, 'fullName': 'Eduardo Morales', 'beforeMinor': null, 'afterMinor': 175000, 'detail': 'Va en «Quincena de campo»'},
        ],
        'peopleBefore': 1,
        'peopleAfter': 2,
        'totalBeforeMinor': 740000,
        'totalAfterMinor': 915000,
      });
    }
    if (p.method == 'POST' && ruta.endsWith('/nom-1/refresh')) return enJson(_detalle(version: 5));
    if (p.method == 'POST' && ruta.endsWith('/nom-1/close')) {
      return enJson(_detalle(estado: 'cerrada', decision: 'descontar', version: 5));
    }
    if (p.method == 'POST' && ruta.endsWith('/nom-1/cancel')) return enJson(_detalle(estado: 'cancelada', version: 5));

    return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
  }

  Future<void> montar(WidgetTester tester, {PermisosDeRevision permisos = _todo}) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = PersonalRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return responder(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: NominaDetalleWeb(
              repositorio: repositorio.nomina,
              empresaId: empresaDePrueba,
              nominaId: 'nom-1',
              permisos: permisos,
              guardia: GuardiaDeSalida(),
              alVolver: () => avisos.add('volver'),
              alConocerElNombre: (id, nombre) => avisos.add('nombre $nombre'),
              alVerExpediente: (id) => avisos.add('expediente $id'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await escribirEnClave(tester, Key(llave), texto);
    // El renglón espera un momento antes de pedir cómo queda.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  testWidgets('abre con su portada, sus personas y lo que falta decidir', (tester) async {
    await montar(tester);

    expect(avisos, ['nombre NOM-000001']);
    expect(find.byKey(const Key('nomina-detalle-portada')), findsOneWidget);
    expect(find.byKey(const Key('nomina-renglon-17')), findsOneWidget);
    expect(find.byKey(const Key('nomina-aviso-pendientes')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('nomina-estado-17')), matching: find.text('Por decidir')), findsOneWidget);

    await tocar(tester, 'nomina-pestana-fuera');
    expect(find.byKey(const Key('nomina-fuera-29')), findsOneWidget);

    await tocar(tester, 'nomina-pestana-historial');
    expect(find.byKey(const Key('nomina-suceso-0')), findsOneWidget);
  });

  testWidgets('los turnos de eventos con su nómina se ven en su renglón, uno por evento', (tester) async {
    nomina = _detalle(conEventos: true);
    await montar(tester);
    await tocar(tester, 'nomina-renglon-17');

    expect(find.text('Evento EVT-000003 · 2 turnos'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('renglon-eventos')), matching: find.text('EVT-000003 · Boda Garza Treviño')), findsNWidgets(2));
    expect(find.textContaining('se corrigen en el evento'), findsOneWidget);
    expect(find.text('\$1,800.00'), findsWidgets);
  });

  test('el renglón suma sus turnos de eventos a bonos y pagos', () {
    final r = RenglonDeNomina.deJson(_renglon(conEventos: true));
    expect(r.eventosMenores, 180000);
    expect(r.bonosYPagosMenores, 180000, reason: 'Sin bonos ni otros pagos, son sólo sus turnos.');
    expect(r.turnosPorEvento.keys, ['EVT-000003']);
    expect(r.turnosPorEvento['EVT-000003']!.map((t) => t.turnoId), ['t-1', 't-2']);
    expect(r.turnosDeEventos.first.inicia, DateTime(2026, 12, 9, 17));
  });

  testWidgets('una falta cubierta con «Otro» pide importe y motivo, y se manda con lo demás', (tester) async {
    await montar(tester);
    await tocar(tester, 'nomina-renglon-17');

    expect(find.text('Su renglón'), findsOneWidget);
    expect(find.text('Nunca se descuentan solas'), findsOneWidget);

    expect(find.byKey(const Key('renglon-bono-0-quitar')), findsOneWidget, reason: 'Sin descontar, la tiene.');

    await tocar(tester, 'renglon-falta-0-0');
    expect(find.textContaining('Un día de sueldo · \$400.00'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('renglon-bono-0-devolver')),
      findsOneWidget,
      reason: 'Al descontar la falta la pierde: se ofrece devolverla, como queda y no como se abrió.',
    );
    expect(con('POST', '/lines/emp-17/preview'), isNotEmpty, reason: 'El lado azul lo calcula el motor.');
    expect(find.descendant(of: find.byKey(const Key('renglon-le-toca')), matching: find.text('\$7,000.00')), findsOneWidget);

    await tocar(tester, 'renglon-falta-0-cuanto-1');
    await tocar(tester, 'renglon-guardar');
    expect(con('POST', '/lines/emp-17'), isEmpty, reason: 'Sin importe ni motivo no se guarda.');
    expect(find.text('Escribe el importe.'), findsOneWidget);

    await escribir(tester, 'renglon-falta-0-otro-monto', '250');
    await escribir(tester, 'renglon-falta-0-otro-motivo', 'Avisó con tiempo');

    // Un bono que perdió por la falta: se devuelve con motivo.
    await tocar(tester, 'renglon-bono-0-devolver');
    await tocar(tester, 'renglon-guardar');
    expect(con('POST', '/lines/emp-17'), isEmpty, reason: 'Devolver un bono pide motivo.');
    await escribir(tester, 'renglon-bono-0-motivo', 'Llegó tarde por la lluvia');

    // Un pago más.
    await tocar(tester, 'renglon-agregar');
    await escribir(tester, 'renglon-ajuste-concepto', 'Apoyo de transporte');
    await escribir(tester, 'renglon-ajuste-monto', '120.50');
    await tocar(tester, 'renglon-ajuste-anadir');
    expect(find.byKey(const Key('renglon-ajuste-0')), findsOneWidget);

    await tocar(tester, 'renglon-guardar');

    final mandado = cuerpo(con('POST', '/lines/emp-17').single);
    expect(mandado['version'], 4);
    expect(mandado['coveredAbsences'], [
      {'overtimeId': 'tex-16', 'decision': 'descontar', 'amountMinor': 25000, 'reason': 'Avisó con tiempo'},
    ]);
    expect(mandado['absences'], 0);
    expect(mandado['bonuses'], [
      {'position': 0, 'override': 'devuelto', 'reason': 'Llegó tarde por la lluvia'},
    ]);
    expect(mandado['adjustments'], [
      {'kind': 'pago', 'concept': 'Apoyo de transporte', 'amountMinor': 12050},
    ]);
    expect(mandado.containsKey('reason'), isFalse, reason: 'En borrador no es corrección.');
    expect(find.text('Se guardó el renglón de Carlos Ruiz.'), findsOneWidget);
  });

  testWidgets('cerrar no se activa con una falta sin decidir, y dice cuál', (tester) async {
    await montar(tester);
    await tocar(tester, 'nomina-cerrar');

    expect(find.byKey(const Key('cerrar-faltas-falta')), findsOneWidget);
    expect(find.textContaining('Decide en su renglón: Carlos Ruiz'), findsOneWidget);
    expect(tester.widget<RisegButton>(find.byKey(const Key('cerrar-guardar'))).onPressed, isNull);
  });

  testWidgets('con todo decidido se cierra con su versión', (tester) async {
    nomina = _detalle(decision: 'descontar');
    await montar(tester);
    await tocar(tester, 'nomina-cerrar');

    expect(find.byKey(const Key('cerrar-faltas-bien')), findsOneWidget);
    expect(find.byKey(const Key('cerrar-por-revisar-bien')), findsOneWidget);
    await tocar(tester, 'cerrar-guardar');

    expect(cuerpo(con('POST', '/nom-1/close').single), {'version': 4});
    expect(find.text('La nómina quedó cerrada: sus importes ya están fijos.'), findsOneWidget);
  });

  testWidgets('una cerrada se corrige con motivo, por su propia ruta', (tester) async {
    nomina = _detalle(estado: 'cerrada', decision: 'descontar');
    await montar(tester);

    expect(find.byKey(const Key('nomina-cerrar')), findsNothing);
    expect(find.byKey(const Key('nomina-actualizar')), findsNothing);

    await tocar(tester, 'nomina-renglon-17');
    expect(find.byKey(const Key('renglon-cerrada')), findsOneWidget);
    expect(find.text('Corregir su renglón'), findsOneWidget);

    await tocar(tester, 'renglon-guardar');
    expect(con('POST', '/correct'), isEmpty, reason: 'Corregir pide motivo.');

    await escribir(tester, 'renglon-motivo', 'Se capturó mal la falta');
    await tocar(tester, 'renglon-guardar');

    expect(cuerpo(con('POST', '/lines/emp-17/correct').single)['reason'], 'Se capturó mal la falta');
    expect(find.text('Se corrigió el renglón de Carlos Ruiz.'), findsOneWidget);
  });

  testWidgets('actualizar desde Personal enseña qué cambia y lo manda', (tester) async {
    await montar(tester);
    await tocar(tester, 'nomina-actualizar');

    expect(find.text('Esto cambió en Personal'), findsOneWidget);
    expect(find.byKey(const Key('actualizar-cambio-0')), findsOneWidget);
    expect(find.textContaining('Entra Eduardo Morales · No. 31'), findsOneWidget);
    expect(find.textContaining('\$7,400.00 → \$9,150.00'), findsOneWidget);

    await tocar(tester, 'actualizar-guardar');

    expect(cuerpo(con('POST', '/nom-1/refresh').single), {'version': 4});
    expect(find.text('La nómina quedó al día con Personal.'), findsOneWidget);
  });

  testWidgets('cancelar pide el motivo', (tester) async {
    await montar(tester);
    await tocar(tester, 'nomina-mas');
    await tocar(tester, 'nomina-cancelar');

    await tocar(tester, 'cancelar-nomina-guardar');
    expect(con('POST', '/nom-1/cancel'), isEmpty);
    expect(find.text('Escribe por qué.'), findsOneWidget);

    await escribir(tester, 'cancelar-nomina-motivo', 'Se generó con el calendario equivocado');
    await tocar(tester, 'cancelar-nomina-guardar');

    expect(cuerpo(con('POST', '/nom-1/cancel').single), {
      'version': 4,
      'reason': 'Se generó con el calendario equivocado',
    });
  });

  testWidgets('sin permisos todo es de ver', (tester) async {
    await montar(tester, permisos: _soloVer);

    expect(find.byKey(const Key('nomina-actualizar')), findsNothing);
    expect(find.byKey(const Key('nomina-cerrar')), findsNothing);
    expect(find.byKey(const Key('nomina-mas')), findsNothing);

    await tocar(tester, 'nomina-renglon-17');
    expect(find.byKey(const Key('renglon-guardar')), findsNothing);
    expect(find.text('Sin decidir'), findsOneWidget);

    await tocar(tester, 'renglon-cerrar');
    expect(pedidos.where((p) => p.method == 'POST'), isEmpty);
  });
}

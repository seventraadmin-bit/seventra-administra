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
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/ajustes.dart';
import 'package:riseg_one/features/cumple/web/presentation/ajustes_cumple_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/fechas_del_proveedor.dart';
import 'package:riseg_one/features/cumple/web/presentation/piezas_de_cumple.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// AJUSTES DE CUMPLE (29-dic-2026): fechas de pago, documentos que se piden y fechas de cada
/// proveedor. Datos inventados.
class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async => guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

const _empresa = '0193f0a0-0000-7000-8000-000000000001';
const _liga = '0193f0a0-0000-7000-8000-0000000000aa';

http.Response _json(Object? cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, Object?> _opcion(
  String code,
  String name, {
  String requestedBy = 'cliente',
  bool active = false,
  bool blocksPayment = false,
  bool canDeactivate = true,
}) => {
  'code': code,
  'name': name,
  'requestedBy': requestedBy,
  'active': active,
  'blocksPayment': blocksPayment,
  'canDeactivate': canDeactivate,
};

Map<String, Object?> _ajustes({bool configured = true, int? uploadDay = 4, bool satActivo = false}) => {
  'configured': configured,
  'dates': {
    'payDay': configured ? {'rule': 'dia_de_la_semana', 'day': null, 'weekday': 4, 'week': 1} : null,
    'uploadDay': configured ? uploadDay : null,
    'toleranceBusinessDays': 2,
    'correctionBusinessDays': 3,
    'updatedAt': null,
  },
  'catalogPublished': true,
  'options': [
    _opcion('opinion_sat', 'Opinión del SAT', active: satActivo),
    _opcion('opinion_imss', 'Opinión del IMSS'),
    _opcion('opinion_infonavit', 'Opinión del INFONAVIT'),
    _opcion('isn_edomex', 'Impuesto sobre nómina (Estado de México)', active: true, blocksPayment: true),
    _opcion('pago_iva', 'Pago del IVA', requestedBy: 'ley', active: true, blocksPayment: false, canDeactivate: false),
  ],
  'overStaffPct': 10,
  'overStaffPctIsClient': false,
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2027, 1, 4, 12);
  DateTime hoy() => DateTime.utc(2027, 1, 4);

  Future<CumpleRepositorioHttp> repo(http.Response Function(http.Request p) responder) async {
    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        if (p.url.path.endsWith('/auth/login')) {
          return _json({
            'accessToken': 'at_1',
            'accessExpiresAt': t0.add(const Duration(minutes: 30)).toIso8601String(),
            'refreshToken': 'rt_1',
            'refreshExpiresAt': t0.add(const Duration(days: 14)).toIso8601String(),
            'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
            'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
            'displayName': 'Ana Demo',
            'email': 'ana@demo.mx',
          });
        }
        return responder(p);
      }),
      logger: AppLogger.console(),
    );
    final gestor = GestorDeSesion(api: AuthApi(desnudo), almacen: _Almacen(), logger: AppLogger.console(), ahora: () => t0);
    addTearDown(gestor.dispose);
    await gestor.iniciarSesion(email: 'ana@demo.mx', password: 'x');
    return CumpleRepositorioHttp(ApiClientAutenticado(cliente: desnudo, gestor: gestor));
  }

  Future<void> esperar(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pumpAndSettle();
  }

  Future<void> pintar(
    WidgetTester tester,
    Widget Function(CumpleRepositorioHttp r) pantalla,
    http.Response Function(http.Request p) responder,
  ) async {
    tester.view.physicalSize = const Size(1500, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = await tester.runAsync(() => repo(responder));
    await tester.pumpWidget(
      MaterialApp(theme: MarcaSeventra.tema(), home: Scaffold(body: pantalla(r!))),
    );
    await esperar(tester);
  }

  Future<void> pintarAjustes(
    WidgetTester tester,
    http.Response Function(http.Request p) responder, {
    bool puedeCambiar = true,
    GuardiaDeSalida? guardia,
  }) => pintar(
    tester,
    (r) => AjustesCumpleScreen(
      repositorio: r,
      empresaId: _empresa,
      puedeCambiar: puedeCambiar,
      guardia: guardia,
      hoy: hoy,
    ),
    responder,
  );

  Switch interruptor(WidgetTester tester, String key) =>
      tester.widget<Switch>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(Switch)));

  // ---------------------------------------------------------------------------
  group('el modelo', () {
    test('lee los ajustes y tolera lo que falte', () {
      final a = AjustesDeCumple.deJson(_ajustes());
      expect(a.guardados, isTrue);
      expect(a.fechas.diaDePago, const DiaDePago.deLaSemana(diaDeLaSemana: 4, semana: 1));
      expect(a.fechas.diaDePago!.enPalabras, 'el primer jueves de cada mes');
      expect((a.fechas.diaLimite, a.fechas.toleranciaHabiles, a.fechas.diasParaCorregir), (4, 2, 3));
      expect(a.documentos.length, 5);
      expect(a.documentos.first.esRecomendado, isTrue);
      expect(a.documentos.last.loPideLaLey, isTrue);

      final vacio = AjustesDeCumple.deJson(const {});
      expect(vacio.guardados, isFalse);
      expect(vacio.fechas.diaDePago, isNull);
      expect((vacio.fechas.toleranciaHabiles, vacio.fechas.diasParaCorregir), (2, 3));
    });

    test('el día de pago va y viene igual que en el servidor', () {
      expect(const DiaDePago.delMes(15).json, {'rule': 'dia_del_mes', 'day': 15});
      expect(DiaDePago.deJson({'rule': 'dia_del_mes', 'day': 15}), const DiaDePago.delMes(15));
      expect(DiaDePago.deJson({'rule': 'otra'}), isNull);
      expect(const DiaDePago.deLaSemana(diaDeLaSemana: 5, semana: 5).enPalabras, 'el último viernes de cada mes');
    });

    test('la vista previa calcula como el servidor (sin festivos)', () {
      const f = FechasDelCliente(
        diaDePago: DiaDePago.deLaSemana(diaDeLaSemana: 4, semana: 1),
        diaLimite: 4,
        toleranciaHabiles: 2,
        diasParaCorregir: 3,
      );
      final v = vistaPrevia(f, DateTime.utc(2027, 1, 4));
      expect(v.periodo, DateTime.utc(2026, 12));
      expect(v.fechaLimite, DateTime.utc(2027, 1, 4));
      expect(v.pago, DateTime.utc(2027, 1, 7));
      expect(v.toleranciaHasta, DateTime.utc(2027, 1, 5));
      expect(fechaLarga(v.pago!), 'Jueves 7 de enero');
      expect(mesYAnio(v.periodo), 'diciembre de 2026');
      expect(periodoDe(v.periodo), '2026-12');
    });

    test('la fecha límite en fin de semana se corre al lunes; sin día de pago no hay pago', () {
      const f = FechasDelCliente(diaDePago: null, diaLimite: 2, toleranciaHabiles: 2, diasParaCorregir: 3);
      final v = vistaPrevia(f, DateTime.utc(2027, 1, 20));
      expect(v.fechaLimite, DateTime.utc(2027, 1, 4)); // sábado 2 → lunes 4
      expect(v.pago, isNull);
      expect(v.toleranciaHasta, isNull);
    });

    test('el último viernes y el día 31 en febrero', () {
      expect(pagoDelMes(const DiaDePago.deLaSemana(diaDeLaSemana: 5, semana: 5), 2027, 2), DateTime.utc(2027, 2, 26));
      expect(pagoDelMes(const DiaDePago.delMes(31), 2027, 2), DateTime.utc(2027, 2, 28));
      expect(siguientePago(const DiaDePago.delMes(15), DateTime.utc(2027, 1, 15)), DateTime.utc(2027, 2, 15));
    });

    test('las fechas del proveedor: nulas son las generales', () {
      final f = FechasDelProveedor.deJson({'payDay': null, 'states': ['MEX'], 'clientWithholds': ['isn_edomex']});
      expect(f.tieneFechasPropias, isFalse);
      expect(f.json, {
        'payDay': null,
        'uploadDay': null,
        'toleranceBusinessDays': null,
        'states': ['MEX'],
        'clientWithholds': ['isn_edomex'],
      });
      expect(FechasDelProveedor.deJson({'uploadDay': 10}).tieneFechasPropias, isTrue);
    });

    test('el calendario sugiere el día de la ley más tardío', () {
      final c = CalendarioDelProveedor.deJson({
        'period': '2026-12',
        'catalogPublished': true,
        'items': [
          {'code': 'isr', 'name': 'ISR', 'requestedBy': 'ley', 'lawDate': '2027-01-17', 'uploadDeadline': '2027-01-11', 'earlierThanLaw': true},
          {'code': 'imss', 'name': 'IMSS', 'requestedBy': 'ley', 'lawDate': '2027-01-15', 'uploadDeadline': '2027-01-11', 'earlierThanLaw': true},
          {'code': 'factura', 'name': 'Factura', 'requestedBy': 'ley', 'lawDate': null, 'uploadDeadline': '2027-01-11'},
        ],
      });
      expect(c.periodo, DateTime.utc(2026, 12));
      expect(c.antesQueLaLey.length, 2);
      expect(c.diaSugerido, 17);
      expect(estadosDeMexico.length, 32);
    });
  });

  // ---------------------------------------------------------------------------
  group('Cumple: fechas y documentos', () {
    testWidgets('sin día de pago avisa, y «Guardar» manda lo propuesto', (tester) async {
      final puestos = <Map<String, dynamic>>[];
      var guardado = false;
      await pintarAjustes(tester, (p) {
        if (p.method == 'PUT') {
          puestos.add(jsonDecode(p.body) as Map<String, dynamic>);
          guardado = true;
          return http.Response('', 204);
        }
        return _json(_ajustes(configured: guardado));
      });

      expect(find.byKey(const Key('ajustes-sin-dia-de-pago')), findsOneWidget);
      expect(find.textContaining('Todavía no pones tu día de pago'), findsOneWidget);

      await tester.tap(find.byKey(const Key('ajustes-guardar')));
      await esperar(tester);

      expect(puestos, [
        {
          'payDay': {'rule': 'dia_de_la_semana', 'weekday': 4, 'week': 1},
          'uploadDay': null,
          'toleranceBusinessDays': 2,
          'correctionBusinessDays': 3,
        },
      ]);
      expect(find.text('Guardado. Vale desde hoy y queda en el historial.'), findsOneWidget);
      expect(find.byKey(const Key('ajustes-sin-dia-de-pago')), findsNothing);
    });

    testWidgets('ya guardado, «Guardar» espera a que se mueva algo y manda el día del mes', (tester) async {
      final puestos = <Map<String, dynamic>>[];
      await pintarAjustes(tester, (p) {
        if (p.method == 'PUT') {
          puestos.add(jsonDecode(p.body) as Map<String, dynamic>);
          return http.Response('', 204);
        }
        return _json(_ajustes());
      });

      final guardar = find.descendant(of: find.byKey(const Key('ajustes-guardar')), matching: find.byType(ElevatedButton));
      expect(tester.widget<ElevatedButton>(guardar).onPressed, isNull);

      await tester.tap(find.text('Un día del mes'));
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(guardar).onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('ajustes-guardar')));
      await esperar(tester);
      expect(puestos.single['payDay'], {'rule': 'dia_del_mes', 'day': 15});
      expect(puestos.single['uploadDay'], 4);
    });

    testWidgets('la vista previa enseña las fechas reales y avisa si es antes que la ley', (tester) async {
      await pintarAjustes(tester, (p) => _json(_ajustes()));

      expect(find.text('Documentos de diciembre de 2026'), findsOneWidget);
      expect(find.text('Lunes 4 de enero'), findsOneWidget);
      expect(find.text('Martes 5 de enero'), findsOneWidget);
      expect(find.text('Jueves 7 de enero'), findsOneWidget);
      expect(find.byKey(const Key('ajustes-antes-que-la-ley')), findsOneWidget);
    });

    testWidgets('con fecha límite después del 17 no avisa: sólo explica', (tester) async {
      await pintarAjustes(tester, (p) => _json(_ajustes(uploadDay: 20)));
      expect(find.byKey(const Key('ajustes-antes-que-la-ley')), findsNothing);
      expect(find.byKey(const Key('ajustes-nota-de-ley')), findsOneWidget);
    });

    testWidgets('si el servidor rechaza, lo dice junto al botón', (tester) async {
      await pintarAjustes(tester, (p) {
        if (p.method == 'PUT') {
          return _json({'title': 'La tolerancia va de 0 a 15 días hábiles.', 'status': 400}, 400);
        }
        return _json(_ajustes(configured: false));
      });

      await tester.tap(find.byKey(const Key('ajustes-guardar')));
      await esperar(tester);
      expect(find.byKey(const Key('ajustes-error')), findsOneWidget);
    });

    testWidgets('salir con cambios sin guardar lo sabe la guardia', (tester) async {
      final guardia = GuardiaDeSalida();
      await pintarAjustes(tester, (p) => _json(_ajustes()), guardia: guardia);
      expect(guardia.hayCambiosSinGuardar, isFalse);
      await tester.tap(find.text('Un día del mes'));
      await tester.pumpAndSettle();
      expect(guardia.hayCambiosSinGuardar, isTrue);
    });

    testWidgets('los documentos van en dos grupos; los de la ley se piden siempre', (tester) async {
      await pintarAjustes(tester, (p) => _json(_ajustes()));

      expect(find.text('LOS DECIDES TÚ'), findsOneWidget);
      expect(find.text('LOS PIDE LA LEY · TÚ DECIDES SI RECOMIENDA NO PAGAR'), findsOneWidget);
      expect(find.text('SI FALTA, ¿RECOMIENDA NO PAGAR?'), findsOneWidget);
      expect(find.text('Recomendado'), findsNWidgets(3));
      expect(find.text('siempre'), findsOneWidget);

      final ley = interruptor(tester, 'pide-pago_iva');
      expect((ley.value, ley.onChanged), (true, null));
      expect(interruptor(tester, 'no-pagar-pago_iva').onChanged, isNotNull);
      // Apagado: no hay «si falta», hay una raya.
      expect(find.descendant(of: find.byKey(const Key('documento-opinion_sat')), matching: find.text('—')), findsOneWidget);
    });

    testWidgets('al mover un documento se guarda en el momento', (tester) async {
      final cambios = <(String, Map<String, dynamic>)>[];
      await pintarAjustes(tester, (p) {
        if (p.method == 'PUT') {
          final cuerpo = jsonDecode(p.body) as Map<String, dynamic>;
          final codigo = p.url.path.split('/').last;
          cambios.add((codigo, cuerpo));
          return _json(_opcion(codigo, 'Opinión del SAT', active: true));
        }
        return _json(_ajustes());
      });

      await tester.tap(find.byKey(const Key('pide-opinion_sat')));
      await esperar(tester);

      expect(cambios.single.$1, 'opinion_sat');
      expect(cambios.single.$2, {'active': true, 'blocksPayment': false});
      expect(interruptor(tester, 'pide-opinion_sat').value, isTrue);
      expect(find.text('Opinión del SAT: desde hoy se le pide a tus proveedores.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('no-pagar-isn_edomex')));
      await esperar(tester);
      expect(cambios.last.$1, 'isn_edomex');
      expect(cambios.last.$2, {'active': true, 'blocksPayment': false});
    });

    testWidgets('si falla, el documento vuelve a como estaba', (tester) async {
      await pintarAjustes(tester, (p) => p.method == 'PUT' ? _json({'title': 'No'}, 409) : _json(_ajustes()));

      await tester.tap(find.byKey(const Key('pide-opinion_sat')));
      await esperar(tester);
      expect(interruptor(tester, 'pide-opinion_sat').value, isFalse);
    });

    testWidgets('«Activar los recomendados» enciende las tres opiniones', (tester) async {
      final encendidos = <String>[];
      await pintarAjustes(tester, (p) {
        if (p.method == 'PUT') {
          final codigo = p.url.path.split('/').last;
          expect(jsonDecode(p.body), {'active': true, 'blocksPayment': false});
          encendidos.add(codigo);
          return _json(_opcion(codigo, codigo, active: true));
        }
        return _json(_ajustes());
      });

      await tester.tap(find.byKey(const Key('ajustes-activar-recomendados')));
      await esperar(tester);
      expect(encendidos, ['opinion_sat', 'opinion_imss', 'opinion_infonavit']);
    });

    testWidgets('con los recomendados ya activos no se ofrece el botón', (tester) async {
      await pintarAjustes(tester, (p) {
        final a = _ajustes();
        for (final o in a['options']! as List) {
          (o as Map)['active'] = true;
        }
        return _json(a);
      });
      expect(find.byKey(const Key('ajustes-activar-recomendados')), findsNothing);
    });

    testWidgets('quien no es Administrador sólo ve', (tester) async {
      await pintarAjustes(tester, (p) => _json(_ajustes()), puedeCambiar: false);

      expect(find.byKey(const Key('ajustes-solo-lectura')), findsOneWidget);
      expect(find.byKey(const Key('ajustes-guardar')), findsNothing);
      expect(find.byKey(const Key('ajustes-activar-recomendados')), findsNothing);
      for (final s in tester.widgetList<Switch>(find.byType(Switch))) {
        expect(s.onChanged, isNull);
      }
      final seg = tester.widget<SegmentedButton<bool>>(find.byKey(const Key('ajustes-tipo-de-pago')));
      expect(seg.onSelectionChanged, isNull);
    });

    testWidgets('los interruptores son verdes de Cumple', (tester) async {
      await pintarAjustes(tester, (p) => _json(_ajustes()));
      final s = interruptor(tester, 'pide-opinion_sat');
      expect(s.activeTrackColor, ColoresDeCumple.verde);
      expect(s.trackColor!.resolve({WidgetState.selected}), ColoresDeCumple.verde);
      expect(s.thumbColor!.resolve({WidgetState.selected}), Colors.white);
    });

    testWidgets('si no se pueden leer, lo dice y deja intentar de nuevo', (tester) async {
      await pintarAjustes(tester, (p) => _json({'title': 'falló'}, 500));
      expect(find.text('No se pudieron cargar tus fechas de Cumple'), findsOneWidget);
      expect(find.text('Intentar de nuevo'), findsOneWidget);
    });

    testWidgets('sin la lista de la ley publicada lo explica', (tester) async {
      await pintarAjustes(tester, (p) => _json({..._ajustes(), 'catalogPublished': false, 'options': <Object>[]}));
      expect(find.byKey(const Key('ajustes-sin-catalogo')), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------
  group('Fechas de este proveedor', () {
    Map<String, Object?> calendario({bool antes = true}) => {
      'linkId': _liga,
      'period': '2026-12',
      'catalogPublished': true,
      'items': [
        {
          'code': 'isr',
          'name': 'el ISR',
          'requestedBy': 'ley',
          'blocksPayment': true,
          'lawDate': '2027-01-17',
          'uploadDeadline': '2027-01-11',
          'deadlineSource': 'proveedor',
          'earlierThanLaw': antes,
        },
        {
          'code': 'factura',
          'name': 'Factura del servicio',
          'requestedBy': 'ley',
          'blocksPayment': true,
          'lawDate': null,
          'uploadDeadline': '2027-01-11',
          'deadlineSource': 'proveedor',
          'earlierThanLaw': false,
        },
      ],
      'byEvent': <Object>[],
    };

    Future<void> pintarFechas(
      WidgetTester tester,
      http.Response Function(http.Request p) responder, {
      bool puedeCambiar = true,
    }) => pintar(
      tester,
      (r) => SingleChildScrollView(
        child: FechasDelProveedorTarjeta(
          repositorio: r,
          empresaId: _empresa,
          ligaId: _liga,
          puedeCambiar: puedeCambiar,
          hoy: hoy,
        ),
      ),
      responder,
    );

    http.Response Function(http.Request) servidor(
      Map<String, Object?> fechas,
      List<Map<String, dynamic>> puestos, {
      bool antes = true,
    }) => (p) {
      final ruta = p.url.path;
      if (ruta.endsWith('/dates')) {
        if (p.method == 'PUT') {
          final cuerpo = jsonDecode(p.body) as Map<String, dynamic>;
          puestos.add(cuerpo);
          return _json(cuerpo);
        }
        return _json(fechas);
      }
      if (ruta.endsWith('/calendar')) {
        expect(p.url.queryParameters['period'], '2026-12');
        return _json(calendario(antes: antes));
      }
      return _json(_ajustes());
    };

    testWidgets('con las de todos enseña las generales; «Fechas propias» las manda', (tester) async {
      final puestos = <Map<String, dynamic>>[];
      await pintarFechas(tester, servidor({'payDay': null, 'states': <String>[], 'clientWithholds': <String>[]}, puestos));

      expect(find.byKey(const Key('fechas-proveedor-generales')), findsOneWidget);
      expect(find.textContaining('el primer jueves de cada mes'), findsOneWidget);

      await tester.tap(find.text('Fechas propias'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fechas-proveedor-guardar')));
      await esperar(tester);

      expect(puestos.single, {
        'payDay': {'rule': 'dia_de_la_semana', 'weekday': 4, 'week': 1},
        'uploadDay': 4,
        'toleranceBusinessDays': null,
        'states': <String>[],
        'clientWithholds': <String>[],
      });
    });

    testWidgets('volver a las de todos manda nulos y conserva estados y lo que retiene', (tester) async {
      final puestos = <Map<String, dynamic>>[];
      await pintarFechas(
        tester,
        servidor({
          'payDay': {'rule': 'dia_del_mes', 'day': 10},
          'uploadDay': 10,
          'toleranceBusinessDays': 1,
          'states': ['CMX', 'MEX'],
          'clientWithholds': ['isn_edomex'],
        }, puestos),
      );

      expect(find.text('Ciudad de México (CMX)'), findsOneWidget);
      expect(find.text('Estado de México (MEX)'), findsOneWidget);
      expect(interruptor(tester, 'retengo-isn_edomex').value, isTrue);
      expect(interruptor(tester, 'retengo-isn_cdmx').value, isFalse);

      await tester.tap(find.text('Las de todos mis proveedores'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fechas-proveedor-guardar')));
      await esperar(tester);

      expect(puestos.single, {
        'payDay': null,
        'uploadDay': null,
        'toleranceBusinessDays': null,
        'states': ['CMX', 'MEX'],
        'clientWithholds': ['isn_edomex'],
      });
    });

    testWidgets('quitar un estado quita también lo que retenía de él', (tester) async {
      final puestos = <Map<String, dynamic>>[];
      await pintarFechas(
        tester,
        servidor({'states': ['MEX'], 'clientWithholds': ['isn_edomex']}, puestos),
      );

      await tester.tap(find.descendant(of: find.byKey(const Key('estado-MEX')), matching: find.byTooltip('Quitar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('retengo-isn_edomex')), findsNothing);
      await tester.tap(find.byKey(const Key('fechas-proveedor-guardar')));
      await esperar(tester);
      expect(puestos.single['states'], isEmpty);
      expect(puestos.single['clientWithholds'], isEmpty);
    });

    testWidgets('si pide antes que la ley, avisa y «Cambiar al 17» lo arregla', (tester) async {
      final puestos = <Map<String, dynamic>>[];
      await pintarFechas(
        tester,
        servidor({'payDay': {'rule': 'dia_del_mes', 'day': 20}, 'uploadDay': 11, 'states': ['MEX']}, puestos),
      );

      expect(find.byKey(const Key('fechas-proveedor-antes-que-la-ley')), findsOneWidget);
      expect(find.textContaining('la ley da hasta el 17'), findsOneWidget);
      expect(find.byKey(const Key('fechas-proveedor-tabla')), findsOneWidget);
      expect(find.text('11 de enero (propia)'), findsNWidgets(2));

      await tester.tap(find.byKey(const Key('fechas-proveedor-cambiar')));
      await esperar(tester);
      expect(puestos.single['uploadDay'], 17);
      expect(puestos.single['payDay'], {'rule': 'dia_del_mes', 'day': 20});
      expect(find.text('Guardado. Vale desde hoy y queda en el historial.'), findsOneWidget);
    });

    testWidgets('sin fechas antes que la ley no hay aviso', (tester) async {
      await pintarFechas(tester, servidor({'states': <String>[]}, [], antes: false));
      expect(find.byKey(const Key('fechas-proveedor-antes-que-la-ley')), findsNothing);
    });

    testWidgets('quien no es Administrador sólo ve', (tester) async {
      await pintarFechas(tester, servidor({'states': ['MEX']}, []), puedeCambiar: false);
      expect(find.byKey(const Key('fechas-proveedor-guardar')), findsNothing);
      expect(find.byKey(const Key('fechas-proveedor-cambiar')), findsNothing);
      expect(find.byKey(const Key('fechas-proveedor-otro-estado')), findsNothing);
      expect(interruptor(tester, 'retengo-isn_edomex').onChanged, isNull);
      final seg = tester.widget<SegmentedButton<bool>>(find.byKey(const Key('fechas-proveedor-tipo')));
      expect(seg.onSelectionChanged, isNull);
    });

    testWidgets('si no se pueden leer, lo dice', (tester) async {
      await pintarFechas(tester, (p) => _json({'title': 'falló'}, 500));
      expect(find.byKey(const Key('fechas-proveedor-fallo')), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------
  group('arreglos de la ronda del 29-dic', () {
    testWidgets('«¿recomienda no pagar?» de un documento del cliente NO lo apaga: manda los dos campos', (tester) async {
      final cambios = <(String, Map<String, dynamic>)>[];
      await pintarAjustes(tester, (p) {
        if (p.method == 'PUT') {
          final codigo = p.url.path.split('/').last;
          final cuerpo = jsonDecode(p.body) as Map<String, dynamic>;
          cambios.add((codigo, cuerpo));
          return _json(_opcion(codigo, codigo, active: cuerpo['active'] as bool, blocksPayment: cuerpo['blocksPayment'] as bool));
        }
        return _json(_ajustes(satActivo: true));
      });

      await tester.tap(find.byKey(const Key('no-pagar-opinion_sat')));
      await esperar(tester);
      expect(cambios.single.$1, 'opinion_sat');
      expect(cambios.single.$2, {'active': true, 'blocksPayment': true});
      expect(interruptor(tester, 'pide-opinion_sat').value, isTrue);
      expect(interruptor(tester, 'no-pagar-opinion_sat').value, isTrue);

      // Y lo de la ley va siempre encendido.
      await tester.tap(find.byKey(const Key('no-pagar-pago_iva')));
      await esperar(tester);
      expect(cambios.last.$1, 'pago_iva');
      expect(cambios.last.$2, {'active': true, 'blocksPayment': true});
    });

    testWidgets('el aviso general no dice que el ISR vence el 17 para todos', (tester) async {
      await pintarAjustes(tester, (p) => _json(_ajustes()));
      final aviso = tester.widget<AvisoDeCumple>(find.byKey(const Key('ajustes-antes-que-la-ley')));
      expect(aviso.texto, contains('el IMSS y el impuesto sobre nómina vencen el 17'));
      expect(aviso.texto, contains('entre el 17 y el 24'));
      expect(aviso.texto, isNot(contains('el ISR, el IMSS')));
    });

    testWidgets('si la tolerancia no cabe antes del pago, lo avisa', (tester) async {
      final a = _ajustes();
      (a['dates']! as Map<String, Object?>)
        ..['payDay'] = {'rule': 'dia_del_mes', 'day': 15}
        ..['uploadDay'] = 10
        ..['toleranceBusinessDays'] = 5;
      await pintarAjustes(tester, (p) => _json(a));
      expect(find.byKey(const Key('ajustes-tolerancia-no-cabe')), findsOneWidget);
      expect(find.textContaining('no cabe entre tu fecha límite y tu día de pago'), findsOneWidget);
    });

    testWidgets('con la tolerancia que sí cabe no hay aviso', (tester) async {
      await pintarAjustes(tester, (p) => _json(_ajustes()));
      expect(find.byKey(const Key('ajustes-tolerancia-no-cabe')), findsNothing);
    });

    testWidgets('al guardar queda «Guardado» junto al botón hasta que se mueve algo', (tester) async {
      await pintarAjustes(tester, (p) => p.method == 'PUT' ? http.Response('', 204) : _json(_ajustes()));
      expect(find.byKey(const Key('ajustes-guardado')), findsNothing);

      await tester.tap(find.text('Un día del mes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ajustes-guardar')));
      await esperar(tester);
      // El servidor devuelve lo de antes (simulado): lo que se ve es el renglón de «Guardado».
      expect(find.byKey(const Key('ajustes-guardado')), findsOneWidget);
    });

    testWidgets('mover un interruptor de Documentos no regresa la página arriba', (tester) async {
      await pintarAjustes(tester, (p) {
        if (p.method == 'PUT') {
          final codigo = p.url.path.split('/').last;
          return _json(_opcion(codigo, codigo, active: true));
        }
        return _json(_ajustes());
      });
      tester.view.physicalSize = const Size(1500, 900);
      await tester.pumpAndSettle();

      final desplazable = find.byKey(const PageStorageKey('ajustes-cumple-desplazamiento'));
      await tester.drag(desplazable, const Offset(0, -500));
      await tester.pumpAndSettle();
      final posicion = tester.state<ScrollableState>(
        find.descendant(of: desplazable, matching: find.byType(Scrollable)).first,
      ).position;
      final antes = posicion.pixels;
      expect(antes, greaterThan(0));

      await tester.tap(find.byKey(const Key('pide-opinion_imss')));
      await esperar(tester);
      expect(posicion.pixels, antes);
    });
  });

  group('arreglos de la ronda del 29-dic · ficha del proveedor', () {
    Map<String, Object?> calendarioDoble() => {
      'linkId': _liga,
      'period': '2026-12',
      'catalogPublished': true,
      'items': [
        {
          'code': 'pago_imss',
          'name': 'el pago del IMSS',
          'requestedBy': 'ley',
          'lawDate': '2027-01-17',
          'uploadDeadline': '2027-01-10',
          'earlierThanLaw': true,
        },
        {
          'code': 'isr',
          'name': 'el ISR retenido',
          'requestedBy': 'ley',
          'lawDate': '2027-01-24',
          'uploadDeadline': '2027-01-10',
          'earlierThanLaw': true,
        },
      ],
    };

    test('el aviso da la fecha de ley de cada documento', () {
      final c = CalendarioDelProveedor.deJson(calendarioDoble());
      final texto = avisoAntesQueLaLey(c.antesQueLaLey);
      expect(texto, contains('el pago del IMSS el 10 de enero (la ley da hasta el 17 de enero)'));
      expect(texto, contains('el ISR retenido el 10 de enero (la ley da hasta el 24 de enero)'));
    });

    Future<void> pintarFicha(WidgetTester tester, Map<String, Object?> fechas) => pintar(
      tester,
      (r) => SingleChildScrollView(
        child: FechasDelProveedorTarjeta(
          repositorio: r,
          empresaId: _empresa,
          ligaId: _liga,
          puedeCambiar: true,
          hoy: hoy,
        ),
      ),
      (p) {
        if (p.url.path.endsWith('/dates')) return _json(fechas);
        if (p.url.path.endsWith('/calendar')) return _json(calendarioDoble());
        return _json(_ajustes());
      },
    );

    testWidgets('dice «del Estado de México» y tocar el texto cambia el interruptor', (tester) async {
      await pintarFicha(tester, {'states': ['MEX', 'CMX'], 'clientWithholds': <String>[]});
      expect(find.textContaining('nómina del Estado de México'), findsOneWidget);
      expect(find.textContaining('nómina de la Ciudad de México'), findsOneWidget);
      expect(find.textContaining('de el Estado'), findsNothing);

      expect(interruptor(tester, 'retengo-isn_edomex').value, isFalse);
      await tester.tap(find.textContaining('nómina del Estado de México'));
      await tester.pumpAndSettle();
      expect(interruptor(tester, 'retengo-isn_edomex').value, isTrue);
    });

    testWidgets('el aviso ámbar de la ficha enseña las dos fechas de ley', (tester) async {
      await pintarFicha(tester, {'uploadDay': 10, 'states': <String>[]});
      final aviso = tester.widget<AvisoDeCumple>(find.byKey(const Key('fechas-proveedor-antes-que-la-ley')));
      expect(aviso.texto, contains('hasta el 17 de enero'));
      expect(aviso.texto, contains('hasta el 24 de enero'));
    });
  });
}

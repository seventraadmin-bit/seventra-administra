// EVENTUALES 12A — la lista del mes, registrar un evento en dos pasos, la ficha, cobrar y cancelar.
//
// Lo que defienden: que lo cancelado vaya en su propia pestaña, que cada botón aparezca sólo con su permiso, que el
// evento mande la hora del lugar sin zona, sus partidas y su anticipo, y que al cancelarlo se pueda decidir si lo
// cobrado se regresa o se queda.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/eventuales/web/datos/eventuales_repositorio_http.dart';
import 'package:riseg_one/features/eventuales/web/modelos/eventos.dart';
import 'package:riseg_one/features/eventuales/web/presentation/evento_web_screen.dart';
import 'package:riseg_one/features/eventuales/web/presentation/eventos_web_screen.dart';
import 'package:riseg_one/features/eventuales/web/presentation/piezas_de_eventos.dart';
import 'package:riseg_one/features/finanzas/web/modelos/finanzas.dart';
import 'package:riseg_one/features/finanzas/web/presentation/piezas_de_finanzas.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import '../../finanzas/web/finanzas_de_prueba.dart';

const PermisosDeEventos _todo = (registrar: true, corregir: true, cancelar: true, cobrar: true, facturar: true);

Map<String, dynamic> _eventoEnJson({
  String id = 'evt-1',
  String folio = 'EVT-000014',
  String nombre = 'Boda Garza Treviño',
  String estado = 'proximo',
  int cobrado = 707600,
  Object? cancelacion,
}) => {
  'id': id,
  'version': 3,
  'code': folio,
  'name': nombre,
  'state': estado,
  'requester': {
    'external': true,
    'clientId': null,
    'clientCode': null,
    'name': 'Familia Garza Treviño',
    'contact': null,
    'phone': '81 1234 5678',
    'email': null,
  },
  'startsAt': '2027-01-09T17:00:00',
  'endsAt': '2027-01-10T07:00:00',
  'place': 'Hacienda Los Encinos',
  'taxTreatment': 'mas_iva',
  'subtotalMinor': 1220000,
  'taxMinor': 195200,
  'totalMinor': 1415200,
  'collectedMinor': cobrado,
  'balanceMinor': 1415200 - cobrado,
  'result': {
    'soldMinor': 1220000,
    'staffMinor': 0,
    'otherCostsMinor': 0,
    'costMinor': 0,
    'leftMinor': 1220000,
    'leftPct': 100,
  },
  'invoiceRequired': true,
  'hasInvoice': false,
  'expectedPaymentOn': '2027-01-11',
  'cancellation': cancelacion,
};

Map<String, dynamic> _listaEnJson(String estado) => {
  'month': '2027-01-01',
  'status': estado,
  'events': [
    if (estado == 'cancelados')
      _eventoEnJson(id: 'evt-9', folio: 'EVT-000009', nombre: 'Posada cancelada', estado: 'cancelado', cancelacion: cancelacionDePrueba)
    else
      _eventoEnJson(),
  ],
  'totals': {
    'count': 1,
    'soldMinor': 1220000,
    'costMinor': 0,
    'leftMinor': 1220000,
    'leftPct': 100,
    'pendingMinor': 707600,
  },
  'cancelledCount': 1,
};

Map<String, dynamic> _detalleEnJson({Map<String, dynamic>? evento}) => {
  'event': evento ?? _eventoEnJson(),
  'receiver': {
    'fiscalEntityId': null,
    'legalName': 'Ana Lucía Garza Treviño',
    'taxId': 'GATA850312QX1',
    'regimeCode': '612',
    'regimeName': 'Personas Físicas con Actividades Empresariales',
    'postalCode': '66220',
  },
  'address': 'Carretera Nacional km 255',
  'siteContact': 'Héctor Ruiz',
  'sitePhone': '81 2233 4455',
  'instructions': 'Llegar 30 min antes.',
  'notes': null,
  'lines': [
    {'lineNo': 1, 'concept': 'Guardias · 10 h', 'quantity': 4, 'unitPriceMinor': 120000, 'amountMinor': 480000},
    {'lineNo': 2, 'concept': 'Valet parking', 'quantity': 3, 'unitPriceMinor': 110000, 'amountMinor': 330000},
  ],
  'payments': [
    movimientoEnJson(id: 'ing-1', folio: 'ING-000031', concepto: 'Cobro del evento EVT-000014', importe: 707600),
  ],
  'refunds': <Object>[],
  'invoice': null,
  'files': <Object>[],
  'createdBy': 'Ronda Claude',
  'createdAt': '2026-12-21T16:42:00Z',
};

const _opcionesEnJson = {
  'clients': [
    {
      'id': 'cli-1',
      'code': 'CLI-000003',
      'name': 'Grupo Expositor del Norte',
      'fiscalEntities': [
        {'id': 'fe-1', 'legalName': 'Grupo Expositor del Norte SA de CV', 'taxId': 'GEN010101AB1'},
      ],
    },
  ],
  'accounts': [
    {
      'id': 'banco-1',
      'version': 1,
      'kind': 'banco',
      'bankAccountId': 'b1',
      'name': 'Banorte',
      'bankLabel': 'Banorte',
      'lastFour': '1234',
      'currency': 'MXN',
      'status': 'activa',
      'openingMinor': 0,
      'openingOn': '2026-01-01',
      'balanceMinor': 5000000,
    },
  ],
  'regimes': [
    {'code': '601', 'name': 'General de Ley Personas Morales', 'personaFisica': false, 'personaMoral': true},
    {'code': '612', 'name': 'Personas Físicas con Actividades Empresariales', 'personaFisica': true, 'personaMoral': false},
  ],
};

http.Response _respuesta(http.Request p) {
  final ruta = p.url.path;

  return switch ((p.method, ruta)) {
    ('GET', _) when ruta.endsWith('/service-events') => enJson(_listaEnJson(p.url.queryParameters['status'] ?? 'vigentes')),
    ('GET', _) when ruta.endsWith('/service-events/options') => enJson(_opcionesEnJson),
    ('GET', _) when ruta.endsWith('/history') => enJson([
      {'kind': 'alta', 'reason': null, 'changes': <String>[], 'by': 'Ronda Claude', 'at': '2026-12-21T16:42:00Z'},
    ]),
    ('GET', _) when ruta.endsWith('/cancellation') => enJson({
      'canCancel': true,
      'blocker': null,
      'payments': [movimientoEnJson(id: 'ing-1', folio: 'ING-000031', importe: 707600)],
      'collectedMinor': 707600,
      'totalMinor': 1415200,
    }),
    ('GET', _) when ruta.endsWith('/service-events/evt-1') => enJson(_detalleEnJson()),
    ('POST', _) when ruta.endsWith('/service-events') => enJson(_detalleEnJson(evento: _eventoEnJson(id: 'evt-new')), 201),
    ('POST', _) when ruta.endsWith('/payments') => enJson(_detalleEnJson(evento: _eventoEnJson(cobrado: 1415200)), 201),
    ('POST', _) when ruta.endsWith('/cancel') => enJson(
      _detalleEnJson(evento: _eventoEnJson(estado: 'cancelado', cancelacion: cancelacionDePrueba)),
    ),
    _ => enJson({'code': 'no_existe'}, 404),
  };
}

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];

  setUp(() {
    pedidos.clear();
    abiertos.clear();
  });

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Future<void> montar(WidgetTester tester, Widget Function(EventualesRepositorioHttp r) pantalla) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = EventualesRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return _respuesta(p);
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

  Widget lista(EventualesRepositorioHttp r, {PermisosDeEventos permisos = _todo}) => EventosWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    permisos: permisos,
    guardia: GuardiaDeSalida(),
    alAbrir: (id) => abiertos.add('evento $id'),
  );

  Widget ficha(EventualesRepositorioHttp r, {PermisosDeEventos permisos = _todo}) => EventoWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    eventoId: 'evt-1',
    permisos: permisos,
    guardia: GuardiaDeSalida(),
    alVolver: () {},
    alConocerElNombre: (_, _) {},
  );

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await escribirEnClave(tester, Key(llave), texto);
    await tester.pumpAndSettle();
  }

  Future<void> elegir<T>(WidgetTester tester, String llave, T valor) async {
    tester.widget<RisegSelect<T>>(find.byKey(Key(llave))).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  Future<void> dia(WidgetTester tester, String llave, String texto) async {
    tester.widget<CampoDeFecha>(find.byKey(Key(llave))).alElegir(DiaDeNegocio.deTexto(texto)!);
    await tester.pumpAndSettle();
  }

  Future<void> hora(WidgetTester tester, String llave, int h) async {
    tester.widget<RisegTimeField>(find.byKey(Key(llave))).onChanged(TimeOfDay(hour: h, minute: 0));
    await tester.pumpAndSettle();
  }

  Finder dentroDe(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.textContaining(texto));

  test('el IVA se cuenta como en el servidor', () {
    expect(TratoDeIva.masIva.cuenta(1220000), (subtotal: 1220000, iva: 195200, total: 1415200));
    expect(TratoDeIva.ivaIncluido.cuenta(1160000), (subtotal: 1000000, iva: 160000, total: 1160000));
    expect(TratoDeIva.sinIva.cuenta(500000), (subtotal: 500000, iva: 0, total: 500000));
  });

  test('en efectivo la caja va primero, el banco dice «se depositó» y sin caja se avisa', () {
    // LO ENCONTRÓ LA RONDA DEL 21-DIC-2026: el cobro en efectivo ofrecía sólo bancos, sin decir
    // a qué caja entró. Es lo mismo que al registrar un pago de cliente en Finanzas.
    final banco = CuentaFinanciera.deJson(Map<String, dynamic>.from((_opcionesEnJson['accounts']! as List).single as Map));
    final caja = CuentaFinanciera.deJson({...(_opcionesEnJson['accounts']! as List).single as Map<String, dynamic>, 'id': 'caja-1', 'kind': 'efectivo', 'name': 'Caja de la oficina'});

    final enEfectivo = cuentasPorElegir([banco, caja], enEfectivo: true);
    expect(enEfectivo.map((i) => i.value), ['caja-1', 'banco-1']);
    expect(enEfectivo.last.label, endsWith('· se depositó'));
    expect(cuentasPorElegir([banco, caja]).map((i) => i.value), ['banco-1', 'caja-1']);

    expect(siNoHayCaja([banco], enEfectivo: true), contains('Bancos y efectivo'));
    expect(siNoHayCaja([banco, caja], enEfectivo: true), isNull);
    expect(siNoHayCaja([banco], enEfectivo: false), isNull);
  });

  test('la duración y el cuándo se dicen en palabras', () {
    expect(duracionDeEvento(DateTime(2027, 1, 9, 17), DateTime(2027, 1, 10, 7)), '14 horas');
    expect(duracionDeEvento(DateTime(2027, 1, 9, 8), DateTime(2027, 1, 10, 10, 30)), '1 día, 2 horas y 30 min');
    expect(cuandoDeEvento(DateTime(2027, 1, 9, 17), DateTime(2027, 1, 9, 23)), endsWith('17:00 a 23:00'));
  });

  group('la lista', () {
    testWidgets('el mes, lo que deja y lo cancelado aparte', (tester) async {
      await montar(tester, (r) => lista(r));

      expect(dentroDe('eventos-vendido', r'$12,200.00'), findsOneWidget);
      expect(dentroDe('eventos-por-cobrar', r'$7,076.00'), findsOneWidget);
      expect(find.text('Vigentes (1)'), findsOneWidget);
      expect(find.text('Cancelados (1)'), findsOneWidget);
      expect(find.text('Boda Garza Treviño'), findsOneWidget);

      // EL MES VA AL SERVIDOR, Y SE PUEDE IR A UNO QUE VIENE: LOS EVENTOS SE APARTAN ANTES.
      final mes = con('GET', '/service-events').last.url.queryParameters['month']!;
      await tocar(tester, 'eventos-mes-siguiente');
      expect(con('GET', '/service-events').last.url.queryParameters['month'], isNot(mes));

      await tocar(tester, 'eventos-cancelados');
      expect(con('GET', '/service-events').last.url.queryParameters['status'], 'cancelados');
      expect(find.text('Posada cancelada'), findsOneWidget);
      expect(find.text('Boda Garza Treviño'), findsNothing);

      await tester.tap(find.text('Posada cancelada'));
      await tester.pumpAndSettle();
      expect(abiertos, ['evento evt-9']);
    });

    testWidgets('sin permiso de registrar no hay botón', (tester) async {
      await montar(
        tester,
        (r) => lista(r, permisos: (registrar: false, corregir: false, cancelar: false, cobrar: false, facturar: false)),
      );

      expect(find.byKey(const Key('eventos-portada')), findsOneWidget);
      expect(find.byKey(const Key('eventos-registrar')), findsNothing);
    });

    testWidgets('registrar: dos pasos, la hora del lugar, las partidas y el anticipo', (tester) async {
      await montar(tester, (r) => lista(r));
      await tocar(tester, 'eventos-registrar');

      // PASO 1: LO QUE FALTA.
      await tocar(tester, 'evento-guardar');
      expect(find.text('Escribe el nombre del evento.'), findsOneWidget);
      expect(find.text('Elige al cliente.'), findsOneWidget);

      await escribir(tester, 'evento-nombre', 'Boda Garza Treviño');
      await tocar(tester, 'evento-de-fuera');
      await escribir(tester, 'evento-quien', 'Familia Garza Treviño');
      await dia(tester, 'evento-dia-inicia', '2027-01-09');
      await hora(tester, 'evento-hora-inicia', 17);
      await dia(tester, 'evento-dia-termina', '2027-01-10');
      await hora(tester, 'evento-hora-termina', 7);
      await escribir(tester, 'evento-lugar', 'Hacienda Los Encinos');
      expect(find.textContaining('14 horas'), findsOneWidget);

      // CON FACTURA, EL RECEPTOR SE CAPTURA AQUÍ; EL RFC SE REVISA.
      await tocar(tester, 'evento-factura-si');
      await escribir(tester, 'evento-receptor', 'Ana Lucía Garza Treviño');
      await escribir(tester, 'evento-rfc', 'gata85');
      await tocar(tester, 'evento-guardar');
      expect(find.text('El RFC lleva 12 o 13 letras y números.'), findsOneWidget);
      await escribir(tester, 'evento-rfc', 'gata850312qx1');
      await elegir(tester, 'evento-regimen', '612');
      await escribir(tester, 'evento-cp', '66220');
      await tocar(tester, 'evento-guardar');

      // PASO 2: LO QUE SE COBRA.
      expect(find.text('Lo que se cobra'), findsWidgets);
      expect(con('POST', '/service-events'), isEmpty);
      await escribir(tester, 'evento-partida-0-concepto', 'Guardias · 10 h');
      await escribir(tester, 'evento-partida-0-cantidad', '4');
      await escribir(tester, 'evento-partida-0-precio', '1200');
      await tocar(tester, 'evento-agregar-partida');
      await escribir(tester, 'evento-partida-1-concepto', 'Valet parking');
      await escribir(tester, 'evento-partida-1-cantidad', '3');
      await escribir(tester, 'evento-partida-1-precio', '1100');
      expect(tester.widget<Text>(find.byKey(const Key('evento-totales'))).data, endsWith(r'Total $9,396.00'));

      await tocar(tester, 'evento-anticipo-si');
      await escribir(tester, 'evento-anticipo-cuanto', '20000');
      await tocar(tester, 'evento-guardar');
      expect(con('POST', '/service-events'), isEmpty);
      expect(find.textContaining('Es más que el total'), findsOneWidget);
      await escribir(tester, 'evento-anticipo-cuanto', '4698');
      await tocar(tester, 'evento-guardar');

      final mandado = cuerpo(con('POST', '/service-events').single);
      expect(mandado['name'], 'Boda Garza Treviño');
      expect(mandado['clientId'], isNull);
      expect(mandado['requesterName'], 'Familia Garza Treviño');
      expect(mandado['startsAt'], '2027-01-09T17:00:00');
      expect(mandado['endsAt'], '2027-01-10T07:00:00');
      expect(mandado['invoiceRequired'], isTrue);
      expect(mandado['receiverTaxId'], 'GATA850312QX1');
      expect(mandado['receiverRegimeCode'], '612');
      expect(mandado['taxTreatment'], 'mas_iva');
      expect(mandado['lines'], [
        {'concept': 'Guardias · 10 h', 'quantity': 4.0, 'unitPriceMinor': 120000},
        {'concept': 'Valet parking', 'quantity': 3.0, 'unitPriceMinor': 110000},
      ]);
      // UNA SOLA CUENTA EN PESOS: YA ESTÁ ELEGIDA.
      expect(mandado['advance'], {
        'accountId': 'banco-1',
        'amountMinor': 469800,
        'occurredOn': DiaDeNegocio.hoy().enTexto,
        'form': 'transferencia',
      });
      expect(abiertos, ['evento evt-new']);
    });
  });

  group('la ficha', () {
    testWidgets('lo que se vende, lo cobrado, y cobrar lo que falta', (tester) async {
      await montar(tester, (r) => ficha(r));

      expect(dentroDe('evento-se-vende', r'$12,200.00'), findsOneWidget);
      expect(dentroDe('evento-cobrado', r'faltan $7,076.00'), findsOneWidget);
      expect(dentroDe('evento-el-evento', 'Hacienda Los Encinos · Carretera Nacional km 255'), findsOneWidget);
      expect(dentroDe('evento-el-evento', 'GATA850312QX1'), findsOneWidget);

      await tocar(tester, 'evento-cobro-y-factura');
      expect(find.text('ING-000031'), findsOneWidget);

      await tocar(tester, 'evento-cobrar');
      await tocar(tester, 'cobro-guardar');

      final mandado = cuerpo(con('POST', '/payments').single);
      expect(mandado['version'], 3);
      expect(mandado['accountId'], 'banco-1');
      expect(mandado['amountMinor'], 707600);
    });

    testWidgets('sin permisos sólo se consulta', (tester) async {
      await montar(
        tester,
        (r) => ficha(r, permisos: (registrar: false, corregir: false, cancelar: false, cobrar: false, facturar: false)),
      );

      expect(find.byKey(const Key('evento-portada')), findsOneWidget);
      expect(find.byKey(const Key('evento-corregir')), findsNothing);
      expect(find.byKey(const Key('evento-cobrar')), findsNothing);
    });

    testWidgets('cancelar enseña lo cobrado y deja decidir si se queda', (tester) async {
      await montar(tester, (r) => ficha(r));

      await tocar(tester, 'evento-mas');
      await tester.tap(find.byKey(const Key('evento-cancelar')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Cobro ING-000031'), findsOneWidget);
      await tocar(tester, 'cancelar-evento-guardar');
      expect(con('POST', '/cancel'), isEmpty);

      await tocar(tester, 'cancelar-evento-se-queda');
      expect(find.textContaining('se queda en Operaciones'), findsOneWidget);
      await escribir(tester, 'cancelar-evento-motivo', 'La familia cambió la fecha');
      await tocar(tester, 'cancelar-evento-guardar');

      final mandado = cuerpo(con('POST', '/cancel').single);
      expect(mandado, {'version': 3, 'reason': 'La familia cambió la fecha', 'refundPayments': false});
    });
  });
}

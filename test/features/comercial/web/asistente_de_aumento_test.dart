// EL AUMENTO DE PRECIOS DE UN CLIENTE — C7-3
//
// El ejemplo es el de las imágenes aprobadas por el dueño el 15-dic-2026, con sus mismas
// cifras: si la pantalla deja de dar esos totales, dejó de ser la que aprobó.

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
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/condiciones_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/modelos/condicion_comercial.dart';
import 'package:riseg_one/features/comercial/web/modelos/precio_del_cliente.dart';
import 'package:riseg_one/features/comercial/web/presentation/asistente_de_aumento.dart';
import 'package:riseg_one/features/comercial/web/presentation/captura_del_aumento.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async => guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

Map<String, dynamic> _precio(
  int menores, {
  int cantidad = 1,
  String desde = '2026-01-01',
  String? hasta,
  String iva = 'mas_iva',
  bool total = false,
  int version = 3,
}) => {
  'startsOn': desde,
  'endsOn': hasta,
  'headcount': cantidad,
  'pricingMode': total ? 'total_mensual' : 'por_persona',
  'unitPriceMinor': total ? null : menores,
  'monthlyTotalMinor': total ? menores : null,
  'monthlyAmountMinor': total ? menores : menores * cantidad,
  'currency': 'MXN',
  'taxTreatment': iva,
  'version': version,
};

Map<String, dynamic> _linea(
  String id,
  String servicio,
  String nombre, {
  Map<String, dynamic>? hoy,
  Map<String, dynamic>? programado,
  bool concepto = false,
  String estatus = 'active',
}) => {
  'serviceId': 's-$servicio',
  'serviceCode': 'SRV-$servicio',
  'serviceName': servicio,
  'lineId': id,
  'lineName': nombre,
  'kind': concepto ? 'concepto' : 'personal',
  'status': estatus,
  'positionName': concepto ? null : 'Guardia',
  'shiftModalityName': concepto ? null : '12×12',
  'current': hoy,
  'scheduled': programado,
};

/// Las cinco líneas de las imágenes.
List<Map<String, dynamic>> _delEjemplo() => [
  _linea('dia', 'Acceso', 'Guardia de día', hoy: _precio(1500000, cantidad: 2)),
  _linea('noche', 'Acceso', 'Guardia de noche', hoy: _precio(1650000, cantidad: 2)),
  _linea('rondin', 'Estacionamiento', 'Rondín', hoy: _precio(1400000)),
  _linea(
    'camara',
    'Estacionamiento',
    'Renta de cámara',
    hoy: _precio(116000, iva: 'iva_incluido'),
    concepto: true,
  ),
  _linea(
    'bodega',
    'Bodega',
    'Guardia de día',
    hoy: _precio(1300000, hasta: '2026-12-31'),
    programado: _precio(1365000, desde: '2027-01-01'),
  ),
];

void main() {
  group('La captura, sin pintar nada', () {
    CapturaDelAumento de(List<Map<String, dynamic>> lineas) =>
        CapturaDelAumento()..lineas = [for (final l in lineas) PrecioDelCliente.deJson(l)];

    test('los totales son los de la imagen aprobada, y siempre cuadran', () {
      final c = de(_delEjemplo())
        ..desde = const DiaDeNegocio(2027, 2, 1)
        ..textos.addAll({'dia': '15750', 'noche': '17325', 'rondin': '14500'});

      final t = c.totales('MXN');

      expect(t.hoy, (sinIva: 9100000, conIva: 10556000));
      expect(t.programado, (sinIva: 65000, conIva: 75400));
      expect(t.aumento, (sinIva: 365000, conIva: 423400));
      expect(t.despues, (sinIva: 9530000, conIva: 11054800));
      expect(c.enPorciento(c.lineas[0]), '+5 %');
      expect(c.enPorciento(c.lineas[2]), '+3.57 %');
      expect(c.sePuedeSeguir, isTrue);
    });

    test('el IVA se quita y se suma como en el servidor, al centavo', () {
      // $1,000 con IVA incluido son $862.07 sin él: el ejemplo del dueño del 14-dic-2026.
      expect(importeConIva(100000, TratamientoDeIva.ivaIncluido), (sinIva: 86207, conIva: 100000));
      expect(importeConIva(100000, TratamientoDeIva.masIva), (sinIva: 100000, conIva: 116000));
      expect(importeConIva(100000, TratamientoDeIva.noAplica), (sinIva: 100000, conIva: 100000));
    });

    test('el mismo precio de hoy es dejarla igual, y el porcentaje no toca la programada', () {
      final c = de(_delEjemplo())..textos['dia'] = '15000';

      expect(c.cambian, isEmpty);

      c.aplicarPorcentaje(5);

      expect(c.cambian.map((l) => l.lineaId), ['dia', 'noche', 'rondin', 'camara']);
      expect(c.textos['dia'], '15750');
      expect(c.textos['bodega'], isNull);

      // SIN FECHA NO SE PUEDE SEGUIR, y se dice.
      expect(c.sePuedeSeguir, isFalse);
      expect(c.falta.single, contains('Falta desde qué día'));
    });

    test('la que termina antes no se puede aumentar y la retirada va aparte', () {
      final c = de([
        _linea('corta', 'Acceso', 'Corta', hoy: _precio(100000, hasta: '2027-01-15')),
        _linea(
          'retirada',
          'Acceso',
          'Retirada',
          hoy: _precio(200000, hasta: '2027-03-31', total: true),
          estatus: 'retired',
        ),
      ])
        ..desde = const DiaDeNegocio(2027, 2, 1)
        ..textos['corta'] = '1100';

      expect(c.falta.single, contains('deja de cobrar el 15/ene/2027'));
      expect(c.sePuedeSeguir, isFalse);
      expect(c.seEdita(c.lineas[1]), isFalse);

      // LO QUE SE VA SOLO ESTÁ EN «YA ESTABA PROGRAMADO», no en el aumento.
      c.textos.clear();
      final t = c.totales('MXN');
      expect(t.hoy.sinIva, 100000);
      expect(t.programado.sinIva, -100000);
      expect(t.aumento.sinIva, 0);
      expect(t.despues.sinIva, 0);

      // LA RETIRADA VA APARTE, como «Por cerrar» en la ficha: si sumara, «Hoy» no sería el
      // «Importe contratado» que se ve debajo del diálogo.
      expect(c.porCerrar.single.lineaId, 'retirada');
      expect(c.quedanIgual, isEmpty);
    });

    test('lo que no se entiende no se ignora', () {
      final c = de(_delEjemplo())
        ..desde = const DiaDeNegocio(2027, 2, 1)
        ..textos.addAll({'dia': '15750.123', 'noche': '17325'});

      expect(c.falta.single, contains('no se entiende'));
      expect(c.sePuedeSeguir, isFalse);
    });
  });

  group('La pantalla', () {
    const empresa = '0193f0a0-0000-7000-8000-000000000001';
    const cliente = '0193f0a0-0000-7000-8000-0000000000c1';
    final t0 = DateTime.utc(2026, 12, 15, 18);

    late List<Map<String, dynamic>> enviadas;
    late int lecturas;
    int? devuelto;

    Future<void> abrir(WidgetTester tester, {http.Response Function()? alGuardar}) async {
      enviadas = [];
      lecturas = 0;
      devuelto = null;

      tester.view.physicalSize = const Size(1500, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final desnudo = ApiClient(
        config: ApiConfig.resolve(
          raw: 'http://localhost:5199',
        ).when(ok: (c) => c, failure: (f) => throw StateError(f.message)),
        cliente: MockClient((p) async {
          if (p.url.path.endsWith('/auth/login')) {
            return http.Response(
              jsonEncode({
                'accessToken': 'at_1',
                'accessExpiresAt': t0.add(const Duration(minutes: 30)).toIso8601String(),
                'refreshToken': 'rt_1',
                'refreshExpiresAt': t0.add(const Duration(days: 7)).toIso8601String(),
                'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
                'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
                'displayName': 'Ana Torres',
                'email': 'ana@seventra.mx',
              }),
              200,
            );
          }

          if (p.url.path.endsWith('/clients/$cliente/prices')) {
            lecturas++;

            return http.Response(jsonEncode(_delEjemplo()), 200);
          }

          expect(p.url.path, endsWith('/companies/$empresa/clients/$cliente/price-increase'));
          enviadas.add(jsonDecode(p.body) as Map<String, dynamic>);

          return alGuardar?.call() ?? http.Response(jsonEncode({'terms': const []}), 200);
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

      final api = ApiClientAutenticado(cliente: desnudo, gestor: gestor);

      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => devuelto = await abrirAsistenteDeAumento(
                  context,
                  condiciones: CondicionesRepositorioHttp(api),
                  empresaId: empresa,
                  clienteId: cliente,
                  nombreDelCliente: 'Residencial Los Encinos',
                  guardia: GuardiaDeSalida(),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    Future<void> escribir(WidgetTester tester, String linea, String texto) async {
      final campo = find.descendant(
        of: find.byWidgetPredicate(
          (w) => w.key.toString().contains('aumento-precio-$linea-'),
        ),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(campo);
      await tester.enterText(campo, texto);
      await tester.pumpAndSettle();
    }

    Future<void> llenar(WidgetTester tester) async {
      tester
          .widget<RisegDateField>(find.byType(RisegDateField))
          .onChanged(DateTime(2027, 2));
      await tester.pumpAndSettle();
      await escribir(tester, 'dia', '15750');
      await escribir(tester, 'noche', '17325');
      await escribir(tester, 'rondin', '14500');
    }

    Future<void> pulsar(WidgetTester tester, String texto) async {
      await tester.ensureVisible(find.text(texto));
      await tester.tap(find.text(texto));
      await tester.pumpAndSettle();
    }

    testWidgets('nace sin sugerir nada y no deja seguir', (tester) async {
      await abrir(tester);

      expect(find.text('Aumentar precios · Residencial Los Encinos'), findsOneWidget);
      expect(find.text('La misma fecha para todas las líneas.'), findsOneWidget);
      expect(find.text('Ningún precio cambia todavía'), findsOneWidget);
      expect(find.textContaining('Ya tiene programado \$13,650.00'), findsOneWidget);
      expect(
        tester
            .widget<RisegButton>(find.widgetWithText(RisegButton, 'Siguiente: resumen'))
            .onPressed,
        isNull,
      );
    });

    testWidgets('el resumen dice lo aprobado y viajan sólo los que cambian', (tester) async {
      await abrir(tester);
      await llenar(tester);

      expect(find.text('Los de hoy cobran hasta el 31/ene/2027.'), findsOneWidget);
      expect(
        find.text('3 precios cambian · 1 se queda igual · 1 ya estaba programado'),
        findsOneWidget,
      );

      await pulsar(tester, 'Siguiente: resumen');

      expect(find.text('1. Desde el 1/feb/2027 cambian 3 precios:'), findsOneWidget);
      expect(
        find.text('· Acceso · Guardia de día: \$15,000.00 → \$15,750.00'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Se queda igual: Estacionamiento · Renta de cámara, \$1,160.00'),
        findsOneWidget,
      );
      expect(find.textContaining('No se toca: Bodega · Guardia de día.'), findsOneWidget);
      expect(find.text('\$95,300.00'), findsOneWidget);
      expect(find.text('\$110,548.00'), findsOneWidget);

      await pulsar(tester, 'Guardar los 3 precios');

      expect(devuelto, 3);
      expect(enviadas.single['startsOn'], '2027-02-01');
      expect(enviadas.single['prices'], [
        for (final (id, servicio, precio) in [
          ('dia', 's-Acceso', 1575000),
          ('noche', 's-Acceso', 1732500),
          ('rondin', 's-Estacionamiento', 1450000),
        ])
          {
            'serviceId': servicio,
            'lineId': id,
            'unitPriceMinor': precio,
            'expectedVersion': 3,
          },
      ]);
    });

    testWidgets('un rechazo no cierra, se dice, y releer conserva lo escrito', (tester) async {
      await abrir(
        tester,
        alGuardar: () => http.Response(
          jsonEncode({
            'code': 'condicion_desactualizada',
            'message': 'El precio de «Rondín» cambió mientras preparabas el aumento.',
          }),
          409,
        ),
      );
      await llenar(tester);
      await pulsar(tester, 'Siguiente: resumen');
      await pulsar(tester, 'Guardar los 3 precios');

      expect(devuelto, isNull);
      expect(find.text('No se guardó nada'), findsOneWidget);
      expect(find.textContaining('El precio de «Rondín» cambió'), findsOneWidget);

      await pulsar(tester, 'Volver a leer los precios');

      expect(lecturas, 2);
      expect(find.text('15750'), findsOneWidget);
      expect(find.textContaining('3 precios cambian'), findsOneWidget);
    });

    testWidgets('salir con algo escrito pregunta antes', (tester) async {
      await abrir(tester);
      await escribir(tester, 'dia', '15750');
      await pulsar(tester, 'Cancelar');

      expect(find.text('¿Salir sin guardar?'), findsOneWidget);

      await pulsar(tester, 'Seguir capturando');

      expect(find.text('15750'), findsOneWidget);
    });
  });
}

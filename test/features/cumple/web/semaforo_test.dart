import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/semaforo.dart';
import 'package:riseg_one/features/cumple/web/presentation/inicio_cumple_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/mis_clientes_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/pagos_cumple_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// 5C · el semáforo (Inicio del cliente), la lista de pagos del día con «Marcar pagados» y el
/// color con cada cliente del lado del proveedor. Datos inventados.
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
const _verde = '0193f0a0-0000-7000-8000-0000000000c1';
const _amarillo = '0193f0a0-0000-7000-8000-0000000000c2';
const _rojo = '0193f0a0-0000-7000-8000-0000000000c3';

Map<String, dynamic> _motivo(String code, String color, String text) => {
  'code': code,
  'name': code,
  'period': '2026-11-01',
  'what': 'falta',
  'color': color,
  'deadline': null,
  'until': null,
  'payment': null,
  'count': null,
  'text': text,
};

Map<String, dynamic> _proveedor(String id, String nombre, String color, List<Map<String, dynamic>> motivos,
    {int pedidos = 4, int listos = 4, String? detenido}) => {
  'linkId': id,
  'supplierName': nombre,
  'serviceDescription': 'Servicio de $nombre',
  'color': color,
  'nextPayment': '2027-01-07',
  'reasons': motivos,
  'docsRequired': pedidos,
  'docsReady': listos,
  'heldPayDate': detenido,
  'paid': null,
  'computedAt': '2026-12-25T10:00:00Z',
};

final _semaforo = {
  'nextPayment': '2027-01-07',
  'items': [
    _proveedor(_verde, 'Jardines Demo', 'verde', []),
    _proveedor(_amarillo, 'Mantenimiento Demo', 'amarillo',
        [_motivo('isr', 'amarillo', 'ISR de noviembre 2026: falta · tiene hasta el 17/dic/2026')], listos: 3),
    _proveedor(_rojo, 'Limpieza Demo', 'rojo',
        [_motivo('registro_repse', 'rojo', 'REPSE no vigente en el padrón de la Secretaría del Trabajo')], listos: 2,
        detenido: '2027-01-07'),
  ],
};

http.Response _json(Object cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2026, 12, 14, 12);

  Future<ApiClientAutenticado> api(http.Response Function(http.Request p) responder) async {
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
    return ApiClientAutenticado(cliente: desnudo, gestor: gestor);
  }

  void pantallaGrande(WidgetTester tester) {
    tester.view.physicalSize = const Size(1800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('los datos', () {
    test('el semáforo cuenta cada color y los documentos', () {
      final s = SemaforoDelCliente.deJson(_semaforo);
      expect(s.cuantos(ColorDelSemaforo.verde), 1);
      expect(s.cuantos(ColorDelSemaforo.amarillo), 1);
      expect(s.cuantos(ColorDelSemaforo.rojo), 1);
      expect((s.documentosListos, s.documentosPedidos), (9, 12));
      expect(s.siguientePago?.enTexto, '2027-01-07');
      expect(s.proveedores.first.quePasa, 'Completo');
      expect(s.proveedores.last.pagoDetenido?.enTexto, '2027-01-07');
    });

    test('un color desconocido se lee como amarillo, nunca como verde', () {
      expect(ColorDelSemaforo.deClave('otro'), ColorDelSemaforo.amarillo);
      expect(DecisionDePago.deClave('no_pagar'), DecisionDePago.noPagar);
    });
  });

  testWidgets('el Inicio del cliente dice a cuántos puede pagar, avisa del rojo y enseña las barras', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) {
      final ruta = p.url.path;
      if (ruta.endsWith('/cumple/status')) return _json(_semaforo);
      if (ruta.endsWith('/cumple/suppliers') || ruta.endsWith('/cumple/supplier-invitations')) return _json({'items': []});
      return http.Response('{}', 404);
    });
    var pagos = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: InicioCumpleScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          empresaNombre: 'Corporativo Demo',
          veProveedores: true,
          veClientes: false,
          alAbrirVigentes: () {},
          alAbrirInvitaciones: () {},
          alAbrirClientes: () {},
          alAbrirPagos: () => pagos++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Puedes pagar a 1 de tus 3 proveedores'), findsOneWidget);
    expect(find.text('1 sigue en plazo y a 1 no le pagues.'), findsOneWidget);
    expect(find.text('PRÓXIMO PAGO: JUEVES 7 DE ENERO'), findsOneWidget);
    expect(find.text('9 de 12'), findsOneWidget);
    // Ronda 29-dic: la cifra cuenta sólo los que detienen el pago, y ahora lo dice.
    expect(find.text('Listos de los que detienen el pago'), findsOneWidget);
    expect(find.text('Documentos listos'), findsNothing);
    expect(find.text('No liberes el pago a Limpieza Demo'), findsOneWidget);
    expect(find.text('Detenido'), findsOneWidget);
    expect(find.text('En plazo'), findsOneWidget);
    expect(find.text('Sí'), findsOneWidget);
    expect(find.byKey(const Key('cumple-semaforo-documentos')), findsOneWidget);
    expect(find.text('2 de 4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cumple-semaforo-ver-pagos')));
    expect(pagos, 1);
  });

  group('Pagos del día', () {
    Map<String, dynamic> renglon(String id, String nombre, String color, String decision, {bool detenido = false}) => {
      'linkId': id,
      'supplierName': nombre,
      'serviceDescription': 'Servicio de $nombre',
      'color': color,
      'decision': decision,
      'reasons': color == 'verde' ? <Object>[] : [_motivo('imss_cuotas', color, 'IMSS de noviembre 2026: falta')],
      'held': detenido,
      'paid': null,
    };

    final dia = {
      'date': '2026-12-03',
      'items': [
        renglon(_verde, 'Jardines Demo', 'verde', 'pagar'),
        renglon(_rojo, 'Limpieza Demo', 'rojo', 'no_pagar', detenido: true),
      ],
    };

    Future<(ApiClientAutenticado, List<http.Request>)> servidor() async {
      final marcados = <http.Request>[];
      final c = await api((p) {
        final ruta = p.url.path;
        if (ruta.endsWith('/cumple/payments/excel')) {
          return http.Response.bytes([1, 2, 3], 200,
              headers: {'content-type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'});
        }
        if (ruta.endsWith('/cumple/payments') && p.method == 'GET') return _json(dia);
        if (ruta.endsWith('/cumple/payments') && p.method == 'POST') {
          marcados.add(p);
          return _json({'marked': 1, 'already': 0});
        }
        return http.Response('{}', 404);
      });
      return (c, marcados);
    }

    testWidgets('lista el día, baja el Excel y marca lo verde sin pedir motivo', (tester) async {
      pantallaGrande(tester);
      final (cliente, marcados) = await servidor();
      final abiertos = <ArchivoParaAbrir>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: PagosCumpleScreen(
            repositorio: CumpleRepositorioHttp(cliente),
            empresaId: _empresa,
            puedeMarcar: true,
            puedeConFaltantes: false,
            abrir: abiertos.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Puedes pagar 1 de 2'), findsOneWidget);
      expect(find.text('LISTA DE PAGOS DEL JUEVES 3 DE DICIEMBRE'), findsOneWidget);
      expect(find.text('Detenido'), findsOneWidget);
      expect(find.text('Completos'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pagos-excel')));
      await tester.pumpAndSettle();
      expect(abiertos.single.nombre, 'pagos-cumple.xlsx');

      await tester.tap(find.byKey(const Key('pagos-elegir-$_verde')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pagos-marcar')));
      await tester.pumpAndSettle();

      // CU-6: la ventana pregunta qué día salió el dinero (por omisión, el día de pago); sin el
      // permiso de importes no pide pesos ni motivo.
      expect(find.text('¿Qué día salió el dinero?'), findsOneWidget);
      expect(find.text('Total que pagaste'), findsNothing);
      expect(find.byKey(const Key('pagos-motivo')), findsNothing);
      await tester.tap(find.text('Marcar pagados').last);
      await tester.pumpAndSettle();

      final cuerpo = jsonDecode(marcados.single.body) as Map<String, dynamic>;
      expect(cuerpo['linkIds'], [_verde]);
      expect(cuerpo['payDate'], '2026-12-03');
      expect(cuerpo['paidOn'], '2026-12-03');
      expect(cuerpo.containsKey('reason'), isFalse);
      expect(cuerpo.containsKey('amounts'), isFalse);
      expect(find.text('Listo: quedó marcado 1 pago.'), findsOneWidget);
    });

    testWidgets('CU-6: con importes, enseña la factura y lo que se debe y manda lo pagado si fue parcial', (tester) async {
      pantallaGrande(tester);
      final marcados = <http.Request>[];
      final conFactura = {
        'date': '2026-12-03',
        'items': [
          {
            ...renglon(_verde, 'Jardines Demo', 'verde', 'pagar'),
            'invoices': [
              {
                'id': 'f1',
                'linkId': _verde,
                'uuid': 'ABCDEF12-0000-4000-8000-000000000001',
                'series': 'A',
                'folio': '123',
                'period': '2026-11-01',
                'issuedOn': '2026-11-30',
                'paymentMethod': 'PUE',
                'currency': 'MXN',
                'total': 1160.0,
                'paid': 0,
                'balance': 1160.0,
                'verification': 'verificado',
              },
            ],
            'balance': 1160.0,
          },
        ],
      };
      final cliente = await api((p) {
        if (p.url.path.endsWith('/cumple/payments') && p.method == 'GET') return _json(conFactura);
        if (p.url.path.endsWith('/cumple/payments') && p.method == 'POST') {
          marcados.add(p);
          return _json({'marked': 1, 'already': 0});
        }
        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: PagosCumpleScreen(
            repositorio: CumpleRepositorioHttp(cliente),
            empresaId: _empresa,
            puedeMarcar: true,
            puedeConFaltantes: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('A123'), findsOneWidget);
      expect(find.text('Vigente en el SAT'), findsOneWidget);
      expect(find.byKey(const Key('pagos-importe-de-$_verde')), findsOneWidget);
      expect(find.byKey(const Key('pagos-por-pagar')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pagos-elegir-$_verde')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pagos-marcar')));
      await tester.pumpAndSettle();

      expect(find.text('Total que pagaste'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('pagos-importe-$_verde')), '1000.50');
      await tester.tap(find.text('Marcar pagados').last);
      await tester.pumpAndSettle();

      final cuerpo = jsonDecode(marcados.single.body) as Map<String, dynamic>;
      expect(cuerpo['amounts'], [
        {'linkId': _verde, 'amount': 1000.5},
      ]);
    });

    testWidgets('lo rojo no se marca sin el permiso protegido', (tester) async {
      pantallaGrande(tester);
      final (cliente, marcados) = await servidor();

      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: PagosCumpleScreen(
            repositorio: CumpleRepositorioHttp(cliente),
            empresaId: _empresa,
            puedeMarcar: true,
            puedeConFaltantes: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('pagos-elegir-$_rojo')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pagos-marcar')));
      await tester.pumpAndSettle();

      expect(marcados, isEmpty);
      expect(find.textContaining('pagar aunque falten documentos'), findsOneWidget);
    });

    testWidgets('con el permiso, lo rojo pide el motivo y lo manda', (tester) async {
      pantallaGrande(tester);
      final (cliente, marcados) = await servidor();

      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: PagosCumpleScreen(
            repositorio: CumpleRepositorioHttp(cliente),
            empresaId: _empresa,
            puedeMarcar: true,
            puedeConFaltantes: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('pagos-elegir-$_rojo')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pagos-marcar')));
      await tester.pumpAndSettle();
      expect(find.text('Pagar aunque falten documentos'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('pagos-motivo')), 'Acuerdo con dirección');
      await tester.tap(find.text('Marcar pagados').last);
      await tester.pumpAndSettle();

      final cuerpo = jsonDecode(marcados.single.body) as Map<String, dynamic>;
      expect(cuerpo['reason'], 'Acuerdo con dirección');
    });

    testWidgets('sin el permiso de registrar no hay casillas ni botón', (tester) async {
      pantallaGrande(tester);
      final (cliente, _) = await servidor();

      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: PagosCumpleScreen(
            repositorio: CumpleRepositorioHttp(cliente),
            empresaId: _empresa,
            puedeMarcar: false,
            puedeConFaltantes: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Checkbox), findsNothing);
      expect(find.byKey(const Key('pagos-marcar')), findsNothing);
      expect(find.textContaining('el permiso para marcar pagos'), findsOneWidget);
    });
  });

  testWidgets('el proveedor ve en «Mis clientes» si le detuvieron un pago y por qué', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) {
      final ruta = p.url.path;
      if (ruta.endsWith('/cumple/clients')) {
        return _json({
          'items': [
            {
              'id': _rojo,
              'clientCompanyName': 'Corporativo Demo',
              'supplierName': 'Limpieza Demo',
              'serviceDescription': 'Limpieza de oficinas',
              'status': 'active',
              'supplierCanAct': true,
            },
          ],
        });
      }
      if (ruta.endsWith('/cumple/clients/status')) {
        return _json({
          'items': [
            {
              'linkId': _rojo,
              'clientName': 'Corporativo Demo',
              'serviceDescription': 'Limpieza de oficinas',
              'color': 'rojo',
              'nextPayment': '2027-01-07',
              'reasons': [_motivo('imss_cuotas', 'rojo', 'IMSS de noviembre 2026: falta · el plazo terminó el 5/ene/2027')],
              'heldPayDate': '2027-01-07',
              'invoices': [
                {
                  'id': 'f1',
                  'linkId': _rojo,
                  'uuid': 'ABCDEF12-0000-4000-8000-000000000001',
                  'series': 'A',
                  'folio': '123',
                  'period': '2026-11-01',
                  'paymentMethod': 'PPD',
                  'currency': 'MXN',
                  'total': 1160.0,
                  'paid': 1000.0,
                  'balance': 160.0,
                  'verification': 'pendiente',
                },
              ],
              'lastPaid': {
                'payDate': '2026-12-03',
                'registeredAt': '2026-12-03T18:00:00Z',
                'color': 'verde',
                'withMissing': false,
                'paidOn': '2026-12-02',
                'amount': 1000.0,
              },
            },
          ],
        });
      }
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: MisClientesScreen(repositorio: CumpleRepositorioHttp(cliente), empresaId: _empresa),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pago detenido · jueves 7 de enero'), findsOneWidget);
    expect(find.text('IMSS de noviembre 2026: falta · el plazo terminó el 5/ene/2027'), findsOneWidget);

    // CU-6: su factura con lo que le deben, su último pago y el recordatorio del complemento (PPD).
    expect(find.text('A123 · \$1,160.00 MXN · te deben \$160.00 MXN'), findsOneWidget);
    expect(find.textContaining('Último pago: \$1,000.00 MXN'), findsOneWidget);
    expect(find.text('Emite el complemento de pago de tus facturas PPD.'), findsOneWidget);
  });
}

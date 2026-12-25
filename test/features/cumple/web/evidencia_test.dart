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
import 'package:riseg_one/features/cumple/web/presentation/evidencia_cumple_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-6B · Evidencia: los pagos marcados del mes y el expediente de cada uno. Datos inventados.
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
const _pagoVerde = '0193f0a0-0000-7000-8000-0000000000d1';
const _pagoRojo = '0193f0a0-0000-7000-8000-0000000000d2';

Map<String, dynamic> _pago(String id, String proveedor, String color,
    {bool faltantes = false, String? motivo, double? importe}) => {
  'paymentId': id,
  'linkId': '0193f0a0-0000-7000-8000-0000000000e1',
  'payDate': '2026-12-03',
  'paidOn': '2026-12-04',
  'supplierName': proveedor,
  'supplierRfc': 'XAXX010101000',
  'serviceDescription': 'Servicio de $proveedor',
  'color': color,
  'withMissing': faltantes,
  'reason': motivo,
  'registeredBy': 'Ana Demo',
  'registeredAt': '2026-12-04T17:00:00Z',
  'amount': importe,
  'invoices': 1,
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

  test('los datos: el color es el de ese día y los importes se suman', () {
    final e = EvidenciaDelMes.deJson({
      'period': '2026-12',
      'items': [
        _pago(_pagoVerde, 'Jardines Demo', 'verde', importe: 1160),
        _pago(_pagoRojo, 'Limpieza Demo', 'rojo', faltantes: true, motivo: 'Urgente', importe: 500.5),
      ],
    });
    expect(e.pagos.first.color, ColorDelSemaforo.verde);
    expect(e.pagos.first.salioEl?.enTexto, '2026-12-04');
    expect(e.conImportes, isTrue);
    expect(e.pagado, 166050);
    expect(e.conFaltantes, 1);
    final sin = EvidenciaDelMes.deJson({'period': '2026-12', 'items': [_pago(_pagoVerde, 'Jardines Demo', 'verde')]});
    expect(sin.conImportes, isFalse);
  });

  testWidgets('lista el mes, baja un expediente y todo el mes, y cambia de mes', (tester) async {
    pantallaGrande(tester);
    final pedidos = <Uri>[];
    final cliente = await api((p) {
      pedidos.add(p.url);
      final ruta = p.url.path;
      if (ruta.endsWith('/zip')) {
        return http.Response.bytes([80, 75, 3, 4], 200, headers: {'content-type': 'application/zip'});
      }
      if (ruta.endsWith('/cumple/evidence')) {
        final mes = p.url.queryParameters['period'];
        return _json({
          'period': mes,
          'items': mes == '2026-12'
              ? [
                  _pago(_pagoVerde, 'Jardines Demo', 'verde', importe: 1160),
                  _pago(_pagoRojo, 'Limpieza Demo', 'rojo', faltantes: true, motivo: 'Servicio urgente', importe: 500),
                ]
              : <Object>[],
        });
      }
      return http.Response('{}', 404);
    });
    final abiertos = <ArchivoParaAbrir>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EvidenciaCumpleScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          abrir: abiertos.add,
          hoy: DateTime(2026, 12, 25),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('EVIDENCIA › DICIEMBRE DE 2026'), findsOneWidget);
    expect(find.text('Jardines Demo'), findsOneWidget);
    expect(find.text('Por Ana Demo: «Servicio urgente»'), findsOneWidget);
    expect(find.text('Marcó: Ana Demo'), findsOneWidget);
    expect(find.text('\$1,660.00 MXN'), findsOneWidget);
    // Este mes es el último: no hay «Mes siguiente».
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('evidencia-mes-siguiente'))).onPressed, isNull);

    await tester.tap(find.byKey(const Key('evidencia-expediente-$_pagoRojo')));
    await tester.pumpAndSettle();
    expect(abiertos.last.nombre, 'Expediente-2026-12-03.zip');
    expect(pedidos.last.path, endsWith('/cumple/evidence/$_pagoRojo/zip'));

    await tester.tap(find.byKey(const Key('evidencia-mes-zip')));
    await tester.pumpAndSettle();
    expect(abiertos.last.nombre, 'Evidencia-Cumple-2026-12.zip');
    expect(pedidos.last.queryParameters['period'], '2026-12');

    await tester.tap(find.byKey(const Key('evidencia-mes-anterior')));
    await tester.pumpAndSettle();
    expect(find.text('En noviembre de 2026 no hay pagos marcados'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('evidencia-mes-zip'))).onPressed, isNull);
  });

  testWidgets('sin el permiso de importes no hay pesos', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) => p.url.path.endsWith('/cumple/evidence')
        ? _json({'period': '2026-12', 'items': [_pago(_pagoVerde, 'Jardines Demo', 'verde')]})
        : http.Response('{}', 404));

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EvidenciaCumpleScreen(repositorio: CumpleRepositorioHttp(cliente), empresaId: _empresa, hoy: DateTime(2026, 12, 25)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('IMPORTE'), findsNothing);
    expect(find.byKey(const Key('evidencia-pagado')), findsNothing);
    expect(find.byKey(const Key('evidencia-expediente-$_pagoVerde')), findsOneWidget);
  });
}

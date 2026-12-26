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
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/repse.dart';
import 'package:riseg_one/features/cumple/web/presentation/repse_del_proveedor.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-7B · «Tu REPSE» del proveedor: su registro según el padrón y la actividad de cada servicio. Datos inventados.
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
const _liga = '0193f0a0-0000-7000-8000-0000000000c1';
const _liga2 = '0193f0a0-0000-7000-8000-0000000000c2';
const _limpieza = '0b8a3c1e-1111-4a2b-9c3d-000000000001';
const _jardines = '0b8a3c1e-1111-4a2b-9c3d-000000000002';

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

  Future<void> pintar(WidgetTester tester, http.Response Function(http.Request p) responder) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cliente = await api(responder);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TuRepse(repositorio: CumpleRepositorioHttp(cliente), empresaId: _empresa),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Map<String, Object?> repse({String status = 'vigente', bool elegida = false, bool vence = false}) => {
    'status': status,
    'folio': '2334',
    'rfc': 'PVE210101AB1',
    'registeredOn': '2024-06-12',
    'validUntil': vence ? '2027-01-10' : '2027-06-12',
    'source': 'padron',
    'checkedAt': '2026-12-14T12:05:00Z',
    'expiresSoon': vence,
    'padronOn': true,
    'activities': [
      {'id': _limpieza, 'description': 'Servicios especializados de limpieza de inmuebles', 'stillListed': true},
      {'id': _jardines, 'description': 'Mantenimiento de áreas verdes', 'stillListed': true},
    ],
    'services': [
      {
        'linkId': _liga,
        'clientName': 'Corporativo Ejemplo',
        'service': 'Limpieza de oficinas',
        'activityId': _limpieza,
        'activity': 'Servicios especializados de limpieza de inmuebles',
        'activityStillListed': true,
        'chosenAt': '2026-12-10T10:00:00Z',
      },
      {
        'linkId': _liga2,
        'clientName': 'Plaza Demo',
        'service': 'Jardinería',
        'activityId': elegida ? _jardines : null,
        'activity': elegida ? 'Mantenimiento de áreas verdes' : null,
        'activityStillListed': elegida,
        'suggestion': elegida ? null : {'id': _jardines, 'description': 'Mantenimiento de áreas verdes', 'stillListed': true},
      },
    ],
  };

  test('lee el REPSE: la sugerencia nunca es lo elegido y lo que ya no sale se vuelve a elegir', () {
    final r = MiRepse.deJson(repse());
    expect((r.estado, r.folio, r.valeHasta?.month, r.vigentes.length), ('vigente', '2334', 6, 2));
    expect(r.servicios[0].porElegir, isFalse);
    expect((r.servicios[1].porElegir, r.servicios[1].actividadId, r.servicios[1].sugerida?.id), (true, null, _jardines));
    final yaNo = ServicioConActividad.deJson({'linkId': _liga, 'activityId': _limpieza, 'activityStillListed': false});
    expect(yaNo.porElegir, isTrue);
    expect(RepseDelProveedor.deJson({'status': 'por_confirmar', 'activityMissing': true}).faltaActividad, isTrue);
  });

  testWidgets('pinta Tu REPSE con cada servicio y elige la actividad sugerida', (tester) async {
    Map<String, dynamic>? mandado;
    String? ruta;
    var elegida = false;
    await pintar(tester, (p) {
      if (p.method == 'PUT') {
        ruta = p.url.path;
        mandado = jsonDecode(p.body) as Map<String, dynamic>;
        elegida = true;
        return _json(true);
      }
      return _json(repse(elegida: elegida));
    });

    expect(find.descendant(of: find.byKey(const Key('cumple-tu-repse-estado')), matching: find.text('Vigente')),
        findsOneWidget);
    expect(find.textContaining('Folio 2334'), findsOneWidget);
    expect(find.text('Servicios especializados de limpieza de inmuebles'), findsOneWidget);
    expect(find.text('Cumple sugiere: «Mantenimiento de áreas verdes»'), findsOneWidget);
    expect(find.byKey(const Key('cumple-tu-repse-cambiar-$_liga')), findsOneWidget);

    await tester.tap(find.byKey(const Key('cumple-tu-repse-elegir-$_liga2')));
    await tester.pumpAndSettle();
    expect(find.text('Sugerida'), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(ruta, endsWith('/cumple/clients/$_liga2/repse-activity'));
    expect(mandado, {'activityId': _jardines});
    expect(find.byKey(const Key('cumple-tu-repse-elegir-$_liga2')), findsNothing);
    expect(find.text('Mantenimiento de áreas verdes'), findsOneWidget);
  });

  testWidgets('avisa que vence pronto y por confirmar no se ve como vencido', (tester) async {
    await pintar(tester, (p) => _json(repse(vence: true)));
    expect(find.byKey(const Key('cumple-tu-repse-vence')), findsOneWidget);

    await pintar(tester, (p) => _json(repse(status: 'por_confirmar')));
    expect(find.text('Por confirmar'), findsOneWidget);
    expect(find.textContaining('No detiene el pago'), findsOneWidget);
  });

  testWidgets('sin actividades en el padrón no pide elegir nada', (tester) async {
    await pintar(tester, (p) => _json({
      'status': 'sin_revisar', 'padronOn': false, 'activities': <Object>[],
      'services': [{'linkId': _liga, 'clientName': 'Corporativo Ejemplo', 'service': 'Limpieza de oficinas'}],
    }));
    expect(find.text('Sin revisar'), findsOneWidget);
    expect(find.byKey(const Key('cumple-tu-repse-servicios')), findsNothing);
    expect(find.textContaining('Lo revisa SEVENTRA'), findsOneWidget);
  });

  testWidgets('si falla, lo dice y deja intentar de nuevo', (tester) async {
    await pintar(tester, (p) => http.Response('{}', 500));
    expect(find.text('No se pudo cargar tu REPSE'), findsOneWidget);
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/archivos/elegir_archivo.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/personal.dart';
import 'package:riseg_one/features/cumple/web/presentation/cruce_del_proveedor.dart';
import 'package:riseg_one/features/cumple/web/presentation/personal_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// 5B · el personal del servicio (proveedor) y el cruce del mes (cliente). Datos inventados.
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

Map<String, dynamic> _persona(String id, String nombre, String apellidos, {bool alta = true, Map<String, dynamic>? mes}) => {
  'assignmentId': 'a-$id',
  'workerId': 'w-$id',
  'givenNames': nombre,
  'lastNames': apellidos,
  'position': 'Auxiliar de limpieza',
  'payFrequency': 'semanal',
  'contractType': 'indeterminado',
  'rfcTail': 'AB1',
  'nssTail': '6610',
  'startsOn': '2026-11-03',
  'endsOn': null,
  'hasImssRegistration': alta,
  'month': mes,
};

Map<String, dynamic> _mes(String recibo, String imss, String banco, String salario, String resultado) => {
  'period': '2026-11',
  'payrollReceipt': recibo,
  'imssPayment': imss,
  'bankPayment': banco,
  'imssSalary': salario,
  'result': resultado,
};

http.Response _json(Object cuerpo) => http.Response(jsonEncode(cuerpo), 200, headers: {'content-type': 'application/json'});

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2026, 12, 14, 12);

  Future<ApiClientAutenticado> api(FutureOr<http.Response> Function(http.Request p) responder) async {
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

  group('los datos', () {
    test('el cruce dice en palabras lo primero que no cuadra', () {
      expect(CruceDelMes.deJson(_mes('si', 'si', 'si', 'si', 'cuadra')).enPalabras, 'Cuadra');
      expect(CruceDelMes.deJson(_mes('falta', 'no_aparece', 'no_aplica', 'no_aplica', 'no_cuadra')).enPalabras, 'Falta recibo');
      expect(CruceDelMes.deJson(_mes('si', 'no_aparece', 'si', 'si', 'no_cuadra')).enPalabras, 'No aparece en el IMSS');
      expect(CruceDelMes.deJson(_mes('si', 'si', 'si', 'menor', 'no_cuadra')).enPalabras, 'Salario menor en el IMSS');
      expect(CruceDelMes.deJson(_mes('esperando', 'esperando', 'esperando', 'esperando', 'esperando')).veredicto,
          VeredictoDelMes.esperando);
    });

    test('la persona nunca enseña su RFC ni su seguro social completos', () {
      final p = PersonaDelServicio.deJson(_persona('1', 'Pedro', 'Lima Ortiz'));
      expect(p.identificacion, 'RFC •••AB1 · NSS ••••6610');
      expect(p.nombre, 'Pedro Lima Ortiz');
    });

    test('lo que se manda al agregar lleva el salario y la fecha', () {
      final d = DatosDePersona(
        nombres: ' Pedro ',
        apellidos: 'Lima Ortiz',
        rfc: 'LIOP970822AB1',
        curp: 'LIOP970822HMCMRD09',
        nss: '12345678901',
        puesto: 'Auxiliar',
        salarioDiario: 330.57,
        desde: DateTime(2026, 11, 3),
      );
      expect(d.json['givenNames'], 'Pedro');
      expect(d.json['dailySalary'], 330.57);
      expect(d.json['startsOn'], '2026-11-03');
    });
  });

  testWidgets('el proveedor ve a su gente con «Editar · Eliminar», el aviso del alta y quitar pide la fecha',
      (tester) async {
    tester.view.physicalSize = const Size(1800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    http.Request? quitada;
    final cliente = await api((p) {
      final ruta = p.url.path;
      if (ruta.endsWith('/cumple/clients')) {
        return _json({
          'items': [
            {
              'id': _liga,
              'clientCompanyName': 'Corporativo Demo',
              'supplierName': 'Limpieza Demo',
              'serviceDescription': 'Limpieza de oficinas',
              'status': 'active',
              'supplierCanAct': true,
            },
          ],
        });
      }
      if (ruta.endsWith('/clients/$_liga/workers') && p.method == 'GET') {
        final yaNoEstan = p.url.queryParameters['tab'] == 'ya_no_estan';
        return _json({
          'items': yaNoEstan
              ? <Object>[]
              : [
                  _persona('1', 'Ana', 'Ruiz Campos', mes: _mes('si', 'si', 'si', 'si', 'cuadra')),
                  _persona('2', 'Pedro', 'Lima Ortiz', alta: false, mes: _mes('falta', 'no_aparece', 'no_aplica', 'no_aplica', 'no_cuadra')),
                ],
        });
      }
      if (ruta.endsWith('/workers/a-1/remove')) {
        quitada = p;
        return _json({'deleted': false});
      }
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: PersonalScreen(repositorio: CumpleRepositorioHttp(cliente), empresaId: _empresa, guardia: GuardiaDeSalida()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Personal de «Limpieza de oficinas»'), findsOneWidget);
    expect(find.text('En el servicio (2)'), findsOneWidget);
    expect(find.text('Ya no están (0)'), findsOneWidget);
    expect(find.text('Cuadra'), findsOneWidget);
    expect(find.text('Falta recibo'), findsOneWidget);
    expect(find.text('Editar'), findsNWidgets(2));
    expect(find.text('Eliminar'), findsNWidgets(2));
    expect(find.text('Baja'), findsNothing);
    expect(find.byKey(const Key('personal-sin-alta')), findsOneWidget);
    expect(find.textContaining('Pedro Lima Ortiz no tiene su alta del IMSS'), findsOneWidget);
    expect(find.textContaining('LIOP'), findsNothing);

    await tester.tap(find.byKey(const Key('personal-eliminar-a-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No dice si dejó la empresa'), findsOneWidget);
    await tester.tap(find.text('Eliminar del servicio'));
    await tester.pumpAndSettle();

    expect(quitada, isNotNull);
    expect((jsonDecode(quitada!.body) as Map)['endsOn'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(find.textContaining('pasó a «Ya no están»'), findsOneWidget);
  });

  testWidgets('el cliente ve el cruce del mes con sus avisos y sin datos delicados', (tester) async {
    tester.view.physicalSize = const Size(1800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cliente = await api((p) {
      if (p.url.path.endsWith('/suppliers/$_liga/workers')) {
        return _json({
          'items': [
            _persona('1', 'Ana', 'Ruiz Campos', mes: _mes('si', 'si', 'si', 'si', 'cuadra')),
            _persona('2', 'Jorge', 'Salas Ibarra', mes: _mes('falta', 'si', 'no_aplica', 'no_aplica', 'no_cuadra')),
            _persona('3', 'Pedro', 'Lima Ortiz', mes: _mes('falta', 'no_aparece', 'no_aplica', 'no_aplica', 'no_cuadra')),
          ],
          'outsideList': 3,
        });
      }
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: CruceDelProveedor(
              repositorio: CumpleRepositorioHttp(cliente),
              empresaId: _empresa,
              ligaId: _liga,
              servicio: 'Toluca',
              hoy: DateTime(2026, 12, 14),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cruce de noviembre de 2026 · Toluca'), findsOneWidget);
    expect(find.text('2 no cuadran'), findsOneWidget);
    expect(find.text('2 personas de la lista no tienen recibo de nómina de noviembre de 2026'), findsOneWidget);
    expect(find.textContaining('Y una de ellas tampoco aparece en el pago del IMSS'), findsOneWidget);
    expect(find.text('3 recibos de personas que no están asignadas a este servicio'), findsOneWidget);
    expect(find.text('No aparece'), findsOneWidget);
    expect(find.text('Cuadra'), findsOneWidget);
    expect(find.textContaining('6610'), findsNothing);
  });

  // Arreglo de la corrida (1-ene-2027), W3 y W5: el alta dice «Subiendo alta…» mientras sube y,
  // si no entra, dice por qué y lo deja escrito en el renglón.
  testWidgets('W3 y W5: «Subiendo alta…» y, si el PDF no es un alta, dice por qué', (tester) async {
    tester.view.physicalSize = const Size(1800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final respuesta = Completer<http.Response>();
    final cliente = await api((p) {
      final ruta = p.url.path;
      if (ruta.endsWith('/cumple/clients')) {
        return _json({
          'items': [
            {
              'id': _liga,
              'clientCompanyName': 'Corporativo Demo',
              'supplierName': 'Limpieza Demo',
              'serviceDescription': 'Limpieza de oficinas',
              'status': 'active',
              'supplierCanAct': true,
            },
          ],
        });
      }
      if (ruta.endsWith('/clients/$_liga/workers') && p.method == 'GET') {
        final yaNoEstan = p.url.queryParameters['tab'] == 'ya_no_estan';
        return _json({'items': yaNoEstan ? <Object>[] : [_persona('2', 'Pedro', 'Lima Ortiz', alta: false)]});
      }
      if (ruta.endsWith('/workers/w-2/imss')) return respuesta.future;
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: PersonalScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          guardia: GuardiaDeSalida(),
          elegirUno: (_) async => ArchivoElegido(nombre: 'otro.pdf', bytes: Uint8List.fromList([1, 2])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Subir'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('personal-subiendo-alta-w-2')), findsOneWidget);
    expect(find.text('Subiendo alta…'), findsOneWidget);

    respuesta.complete(
      http.Response(
        jsonEncode({'code': 'entrada_invalida', 'message': 'Ese PDF no es un alta del IMSS.'}),
        400,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No se subió el alta de Pedro Lima Ortiz'), findsOneWidget);
    expect(find.textContaining('Ese PDF no es un alta del IMSS.'), findsWidgets);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();

    // Se queda escrito en su renglón, con «Subir otro PDF».
    expect(find.byKey(const Key('personal-alta-rechazada-w-2')), findsOneWidget);
    expect(find.text('Subir otro PDF'), findsOneWidget);
    expect(find.text('Subiendo alta…'), findsNothing);
  });
}

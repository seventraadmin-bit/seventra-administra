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
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/documentos.dart';
import 'package:riseg_one/features/cumple/web/presentation/este_mes_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-4 · «Este mes» del proveedor: lo que la web lee del servidor y lo que pinta.
/// Datos inventados: ninguna empresa real.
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
const _documento = '0193f0a0-0000-7000-8000-0000000000d1';
const _archivo = '0193f0a0-0000-7000-8000-0000000000f1';

/// Noviembre de 2026: un cliente, el pago del IMSS rechazado y la opinión del SAT por subir.
Map<String, dynamic> _mes() => {
  'period': '2026-11',
  'clients': [
    {
      'linkId': _liga,
      'clientName': 'Comercial Demo',
      'supplierCanAct': true,
      'ready': 0,
      'total': 2,
      'items': [
        {
          'code': 'imss_pago',
          'name': 'Pago del IMSS',
          'level': 'empresa',
          'stateCode': null,
          'requestedBy': 'ley',
          'blocksPayment': true,
          'uploadDeadline': '2026-12-17',
          'documentId': _documento,
          'status': 'rechazado',
          'missingPieces': <String>[],
          'whatToUpload': 'El pago del IMSS del mes, en tres archivos.',
          'whereToGet': 'Del SUA y del SIPARE.',
          'pieces': [
            {
              'code': 'cedula_sua',
              'name': 'Cédula del SUA',
              'required': true,
              'fileKinds': ['pdf'],
              'originalPdfOnly': true,
              'accepted': false,
              'files': [
                {'supplierFileId': _archivo, 'fileName': 'pago imss.pdf', 'verdict': 'rechazado', 'reason': 'Es de octubre y aquí va noviembre.'},
              ],
            },
          ],
        },
        {
          'code': 'sat_opinion',
          'name': 'Opinión del SAT',
          'level': 'empresa',
          'requestedBy': 'cliente',
          'blocksPayment': false,
          'uploadDeadline': '2026-12-22',
          'documentId': null,
          'status': 'falta',
          'missingPieces': ['opinion'],
          'whatToUpload': 'La opinión de cumplimiento del mes.',
          'whereToGet': 'Del portal del SAT.',
          'pieces': [
            {
              'code': 'opinion',
              'name': 'Opinión de cumplimiento',
              'required': true,
              'fileKinds': ['pdf'],
              'originalPdfOnly': true,
              'accepted': false,
              'files': <Object>[],
            },
          ],
        },
      ],
    },
  ],
  'unplaced': <Object>[],
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2026, 12, 14, 12);

  Future<ApiClientAutenticado> api(http.Response Function(http.Request p) responder) async {
    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        if (p.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'accessToken': 'at_1',
              'accessExpiresAt': t0.add(const Duration(minutes: 30)).toIso8601String(),
              'refreshToken': 'rt_1',
              'refreshExpiresAt': t0.add(const Duration(days: 14)).toIso8601String(),
              'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Demo',
              'email': 'ana@demo.mx',
            }),
            200,
          );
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
    test('el mes se lee con sus clientes, documentos, partes y archivos', () {
      final m = MesDelProveedor.deJson(_mes());
      expect(m.clientes.single.nombre, 'Comercial Demo');
      final imss = m.clientes.single.documentos.first;
      expect(imss.estado, EstadoDeDocumento.rechazado);
      expect(imss.detienePago, isTrue);
      expect(imss.pideLaLey, isTrue);
      expect(imss.partes.single.archivos.single.aceptado, isFalse);
      expect(m.clientes.single.documentos.last.pideLaLey, isFalse);
    });

    test('el formato se dice con todas sus letras', () {
      expect(formatosEnPalabras(['pdf'], soloPdfOriginal: true), contains('no foto ni escaneo'));
      expect(formatosEnPalabras(['pdf', 'image'], soloPdfOriginal: false), 'PDF o foto (JPG o PNG)');
      expect(extensionesDe(['xml_nomina']), containsAll(['xml', 'zip']));
    });

    test('el historial usa las llaves del servidor', () {
      final p = PasoDelDocumento.deJson({
        'event': 'movido_a',
        'actorKind': 'proveedor',
        'details': {'mes': '2026-10'},
        'occurredAt': '2026-12-14T10:00:00Z',
      });
      expect(p.enPalabras, 'Se movió a octubre de 2026');
      expect(MesDeCumple.anterior(DateTime(2026, 1, 5)), DateTime(2025, 12));
    });
  });

  test('quitar sale bien aunque el servidor conteste sólo «true»', () async {
    String? cuerpo;
    final repo = CumpleRepositorioHttp(await api((p) {
      cuerpo = p.body;
      return http.Response('true', 200, headers: {'content-type': 'application/json'});
    }));
    final r = await repo.quitar(_empresa, _documento, _archivo, '  me equivoqué  ');
    expect(r.when(ok: (_) => true, failure: (_) => false), isTrue);
    expect(jsonDecode(cuerpo!), {'reason': 'me equivoqué'});
  });

  testWidgets('pinta lo que falta, cada parte con su formato, y «Subir aquí» manda la parte exacta', (tester) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    http.Request? subida;
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        expect(p.url.queryParameters['period'], '2026-11');
        return http.Response(jsonEncode(_mes()), 200, headers: {'content-type': 'application/json'});
      }
      if (p.url.path.endsWith('/cumple/deliveries') && p.method == 'POST') {
        subida = p;
        return http.Response(
          jsonEncode({
            'items': [
              {
                'name': 'opinion.pdf',
                'result': 'guardado',
                'kind': 'pdf',
                'id': '0193f0a0-0000-7000-8000-0000000000f2',
                'review': {
                  'outcome': 'colocado',
                  'hint': null,
                  'placements': [
                    {
                      'documentId': '0193f0a0-0000-7000-8000-0000000000d2',
                      'ruleCode': 'sat_opinion',
                      'ruleName': 'Opinión del SAT',
                      'pieceCode': 'opinion',
                      'pieceName': 'Opinión de cumplimiento',
                      'period': '2026-11',
                      'scope': 'empresa',
                      'clientName': 'Comercial Demo',
                      'verdict': 'aceptado',
                      'warnings': <String>[],
                      'documentStatus': 'listo',
                    },
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EsteMesScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          hoy: DateTime(2026, 12, 14),
          elegirUno: (ext) async {
            expect(ext, ['pdf']);
            return ArchivoElegido(nombre: 'opinion.pdf', bytes: Uint8List.fromList([1, 2, 3]));
          },
          elegirVarios: (_) async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Te faltan 2 documentos'), findsOneWidget);
    expect(find.textContaining('Comercial Demo no podrá liberar el pago'), findsOneWidget);

    // El rechazado viene abierto: dice el motivo y el formato.
    expect(find.text('Es de octubre y aquí va noviembre.'), findsOneWidget);
    expect(find.textContaining('no foto ni escaneo'), findsWidgets);
    expect(find.text('Quitar'), findsOneWidget);

    // La opinión del SAT se abre y se sube en su parte.
    await tester.tap(find.text('Opinión del SAT'));
    await tester.pumpAndSettle();
    expect(find.text('Opinión de cumplimiento'), findsOneWidget);
    await tester.tap(find.text('Subir aquí').last);
    await tester.pumpAndSettle();

    final cuerpo = utf8.decode(subida!.bodyBytes, allowMalformed: true);
    expect(cuerpo, contains('sat_opinion'));
    expect(cuerpo, contains('name="pieceCode"'));
    expect(cuerpo, contains(_liga));
    expect(cuerpo, contains('2026-11'));

    expect(find.text('Revisamos tus archivos: 1 listo'), findsOneWidget);
    expect(find.text('Listo'), findsOneWidget);
  });

  testWidgets('CU-8A: el contrato firmado avisa «Revisa lo que leímos de tu contrato»', (tester) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final mes = {
      'period': '2026-11',
      'clients': [
        {
          'linkId': _liga,
          'clientName': 'Corporativo Ejemplo',
          'supplierCanAct': true,
          'ready': 1,
          'total': 1,
          'items': [
            {
              'code': 'contrato_servicio',
              'name': 'Contrato firmado',
              'level': 'servicio',
              'stateCode': null,
              'requestedBy': 'ley',
              'blocksPayment': true,
              'uploadDeadline': null,
              'documentId': _documento,
              'status': 'listo',
              'missingPieces': <String>[],
              'whatToUpload': 'PDF del contrato firmado por ambas partes.',
              'whereToGet': 'Es el contrato que firmaste con tu cliente.',
              'pieces': <Object>[],
            },
          ],
        },
      ],
      'unplaced': <Object>[],
    };
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        return http.Response(jsonEncode(mes), 200, headers: {'content-type': 'application/json'});
      }
      if (p.url.path.endsWith('/clients/$_liga/contract')) {
        return http.Response(
          jsonEncode({'linkId': _liga, 'status': 'por_confirmar', 'pages': <Object>[], 'fields': <Object>[]}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EsteMesScreen(repositorio: CumpleRepositorioHttp(cliente), empresaId: _empresa, hoy: DateTime(2026, 12, 14)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contrato firmado'));
    await tester.pumpAndSettle();
    expect(find.text('Revisa lo que leímos de tu contrato y confírmalo.'), findsOneWidget);
    expect(find.byKey(const Key('cumple-contrato-abrir')), findsOneWidget);
  });
}

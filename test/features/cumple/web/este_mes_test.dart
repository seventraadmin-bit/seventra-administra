import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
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

  Future<ApiClientAutenticado> api(FutureOr<http.Response> Function(http.Request p) responder) async {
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
          // W2: «Subir aquí» deja elegir varios.
          elegirVarios: (ext) async {
            expect(ext, ['pdf']);
            return [ArchivoElegido(nombre: 'opinion.pdf', bytes: Uint8List.fromList([1, 2, 3]))];
          },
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

    // W1: recibido no es verificado; nunca «Listo» por omisión.
    expect(find.text('Revisamos tus archivos: 1 recibido'), findsOneWidget);
    expect(find.text('Recibido · falta verificar'), findsOneWidget);
    expect(find.text('Listo'), findsNothing);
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

  // ---------------------------------------------------------------------------
  // Arreglo de la corrida (1-ene-2027): W1, W2, W3 y W4.
  // ---------------------------------------------------------------------------

  Map<String, dynamic> colocacion(String regla, String nombre, String veredicto, {String? motivo, bool noLaPide = false, List<String> avisos = const []}) => {
    'documentId': '0193f0a0-0000-7000-8000-0000000000d9',
    'ruleCode': regla,
    'ruleName': nombre,
    'pieceCode': 'archivo',
    'pieceName': 'Archivo',
    'period': '2026-11',
    'scope': 'empresa',
    'clientName': 'Comercial Demo',
    'verdict': veredicto,
    'reason': motivo,
    'reasonCode': motivo == null ? null : 'choca_con_aceptado',
    'warnings': avisos,
    'warningCodes': [for (final _ in avisos) 'opinion_para_pagar'],
    'notRequested': noLaPide,
    'documentStatus': veredicto == 'aceptado' ? 'listo' : 'en_revision',
  };

  Map<String, dynamic> subido(String nombre, List<Map<String, dynamic>> colocaciones) => {
    'name': nombre,
    'result': 'guardado',
    'kind': 'pdf',
    'id': '0193f0a0-0000-7000-8000-0000000000f${nombre.length}',
    'review': {'outcome': 'colocado', 'hint': null, 'placements': colocaciones},
  };

  /// El mes con la parte de recibos de nómina: 1 de 4, un archivo «para revisión» y otro
  /// aceptado que falta verificar.
  Map<String, dynamic> mesConRecibos() => {
    'period': '2026-11',
    'clients': [
      {
        'linkId': _liga,
        'clientName': 'Comercial Demo',
        'supplierCanAct': true,
        'ready': 0,
        'total': 1,
        'items': [
          {
            'code': 'cfdi_nomina',
            'name': 'Recibos de nómina',
            'level': 'servicio',
            'requestedBy': 'ley',
            'blocksPayment': true,
            'uploadDeadline': '2026-12-17',
            'documentId': _documento,
            'status': 'incompleto',
            'missingPieces': <String>[],
            'whatToUpload': 'Los recibos timbrados del mes.',
            'whereToGet': 'De tu sistema de nómina.',
            'pieces': [
              {
                'code': 'recibos',
                'name': 'Recibos de nómina',
                'required': true,
                'fileKinds': ['xml_nomina'],
                'originalPdfOnly': false,
                'accepted': true,
                'expected': 4,
                'received': 1,
                'files': [
                  {
                    'supplierFileId': _archivo,
                    'fileName': 'recibo-1.xml',
                    'verdict': 'aceptado',
                    'verification': {'status': 'pendiente', 'method': 'sat_cfdi'},
                  },
                  {
                    'supplierFileId': '0193f0a0-0000-7000-8000-0000000000f7',
                    'fileName': 'recibo-2.xml',
                    'verdict': 'por_revisar',
                    'reasonCode': 'choca_con_aceptado',
                    'reason': 'Ya había un archivo aceptado aquí (recibo-1.xml). No lo reemplazamos: SEVENTRA revisa cuál va.',
                    'warnings': ['Para pagar hoy conviene una opinión reciente: ésta es del 2 de octubre de 2026.'],
                    'warningCodes': ['opinion_para_pagar'],
                  },
                ],
              },
            ],
          },
        ],
      },
    ],
    'unplaced': <Object>[],
  };

  test('W4: los modelos leen esperados, recibidos, «por revisar», avisos y «no la pide»', () {
    final m = MesDelProveedor.deJson(mesConRecibos());
    final parte = m.clientes.single.documentos.single.partes.single;
    expect(parte.cuenta, '1 de 4');
    expect(parte.archivos.last.porRevisar, isTrue);
    expect(parte.archivos.last.aceptado, isFalse);
    expect(parte.archivos.last.codigosDeAviso, ['opinion_para_pagar']);
    final c = Colocacion.deJson(colocacion('csf_sat', 'Constancia de situación fiscal (SAT)', 'aceptado', noLaPide: true));
    expect(c.noLaPide, isTrue);
    // Sin personal (0 esperados) no se dice nada.
    final sinGente = ParteDeDocumento.deJson({'code': 'recibos', 'expected': 0, 'received': 0});
    expect(sinGente.cuenta, isNull);
  });

  Future<void> montar(WidgetTester tester, ApiClientAutenticado cliente, {
    SelectorDeVariosArchivos? varios,
    SelectorDeArchivo? uno,
  }) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EsteMesScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          hoy: DateTime(2026, 12, 14),
          elegirVarios: varios ?? (_) async => const [],
          elegirUno: uno ?? (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('W1 y W4: un solo chip por archivo, «1 de 4» y «Para revisión» sin decir rechazado', (tester) async {
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        return http.Response(jsonEncode(mesConRecibos()), 200, headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 404);
    });
    await montar(tester, cliente);

    await tester.tap(find.text('Recibos de nómina').first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cumple-cuenta-recibos')), findsOneWidget);
    expect(find.text('1 de 4'), findsOneWidget);
    // El aceptado sin verificar: un solo chip, no «Aceptado» + «Pendiente de revisión».
    expect(find.text('Recibido · falta verificar'), findsOneWidget);
    expect(find.text('Aceptado'), findsNothing);
    expect(find.text('Pendiente de revisión'), findsNothing);
    // El que choca: «Para revisión», con su porqué y el aviso de la opinión. Nunca «Rechazado».
    expect(find.text('Para revisión'), findsOneWidget);
    expect(find.text('Rechazado'), findsNothing);
    expect(find.textContaining('No lo reemplazamos'), findsOneWidget);
    expect(find.textContaining('Para pagar hoy conviene una opinión reciente'), findsOneWidget);
  });

  testWidgets('W2 y W3: «Subir aquí» deja elegir varios y la barra dice «1 de 2»', (tester) async {
    final subidas = <http.Request>[];
    final respuestas = <Completer<http.Response>>[];
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        return http.Response(jsonEncode(_mes()), 200, headers: {'content-type': 'application/json'});
      }
      if (p.url.path.endsWith('/cumple/deliveries') && p.method == 'POST') {
        subidas.add(p);
        final c = Completer<http.Response>();
        respuestas.add(c);
        return c.future;
      }
      return http.Response('{}', 404);
    });
    var pidioUno = false;
    await montar(
      tester,
      cliente,
      varios: (ext) async {
        expect(ext, ['pdf']);
        return [
          ArchivoElegido(nombre: 'opinion-a.pdf', bytes: Uint8List.fromList([1])),
          ArchivoElegido(nombre: 'opinion-b.pdf', bytes: Uint8List.fromList([2])),
        ];
      },
      uno: (_) async {
        pidioUno = true;
        return null;
      },
    );

    await tester.tap(find.text('Opinión del SAT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Subir aquí').last);
    await tester.pump();
    await tester.pump();

    expect(pidioUno, isFalse, reason: 'toda parte admite varios archivos');
    expect(find.byKey(const Key('cumple-subiendo')), findsOneWidget);
    expect(find.text('Subiendo y revisando 1 de 2…'), findsOneWidget);

    http.Response ok(String nombre) => http.Response(
      jsonEncode({
        'items': [subido(nombre, [colocacion('sat_opinion', 'Opinión del SAT', 'aceptado')])],
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
    respuestas.first.complete(ok('opinion-a.pdf'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Subiendo y revisando 2 de 2…'), findsOneWidget);
    expect(find.text('Ya va 1 revisado.'), findsOneWidget);

    respuestas.last.complete(ok('opinion-b.pdf'));
    await tester.pumpAndSettle();
    expect(subidas, hasLength(2));
    expect(find.byKey(const Key('cumple-subiendo')), findsNothing);
    expect(find.text('Revisamos tus archivos: 2 recibidos'), findsOneWidget);
  });

  testWidgets('W1: el mismo archivo en dos documentos va en UN renglón; «no la pide» no es rechazo', (tester) async {
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        return http.Response(jsonEncode(_mes()), 200, headers: {'content-type': 'application/json'});
      }
      if (p.url.path.endsWith('/cumple/deliveries') && p.method == 'POST') {
        final esContrato = utf8.decode(p.bodyBytes, allowMalformed: true).contains('Contrato.pdf');
        return http.Response(
          jsonEncode({
            'items': [
              if (esContrato)
                subido('Contrato.pdf', [
                  colocacion('contrato_servicio', 'Contrato del servicio firmado', 'aceptado'),
                  colocacion('repse_aviso', 'Aviso del REPSE', 'por_revisar', motivo: 'Ya había un archivo aceptado aquí (repse.pdf).'),
                ])
              else
                subido('csf.pdf', [colocacion('csf_sat', 'Constancia de situación fiscal (SAT)', 'aceptado', noLaPide: true)]),
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });
    await montar(
      tester,
      cliente,
      varios: (_) async => [
        ArchivoElegido(nombre: 'Contrato.pdf', bytes: Uint8List.fromList([1])),
        ArchivoElegido(nombre: 'csf.pdf', bytes: Uint8List.fromList([2])),
      ],
    );

    await tester.tap(find.byKey(const Key('este-mes-subir')));
    await tester.pumpAndSettle();

    expect(find.text('Contrato.pdf'), findsOneWidget, reason: 'un renglón por archivo');
    expect(find.textContaining('Contrato del servicio firmado', findRichText: true), findsOneWidget);
    expect(find.textContaining('Aviso del REPSE · Ya había', findRichText: true), findsOneWidget);
    expect(find.text('Para revisión'), findsOneWidget);
    expect(find.text('Rechazado'), findsNothing);
    expect(find.text('Recibido · no la piden'), findsOneWidget);
    expect(find.text('La reconocimos, pero este cliente no la pide.'), findsOneWidget);
    expect(find.text('Listo'), findsNothing);
    expect(find.text('Revisamos tus archivos: 1 recibido y 1 para revisión'), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // Segunda tanda (W8, API S8): ver y quitar lo subido.
  // ---------------------------------------------------------------------------

  const sinColocarId = '0193f0a0-0000-7000-8000-0000000000e1';

  http.Response pdf() => http.Response.bytes(
    [37, 80, 68, 70],
    200,
    headers: {'content-type': 'application/pdf', 'content-disposition': 'attachment; filename="raro.pdf"'},
  );

  testWidgets('W8: «Archivos sin acomodar» tiene «Ver» (abre el PDF) y «Quitar» (pide motivo)', (tester) async {
    final mes = _mes()
      ..['unplaced'] = [
        {'supplierFileId': sinColocarId, 'fileName': 'raro.pdf', 'kind': 'pdf', 'uploadedAt': '2026-12-14T10:00:00Z'},
      ];
    http.Request? quitado;
    String? pedido;
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        return http.Response(jsonEncode(mes), 200, headers: {'content-type': 'application/json'});
      }
      if (p.url.path.endsWith('/cumple/deliveries/$sinColocarId/content')) {
        pedido = p.url.path;
        return pdf();
      }
      if (p.url.path.endsWith('/cumple/deliveries/$sinColocarId/remove')) {
        quitado = p;
        return http.Response('', 204);
      }
      return http.Response('{}', 404);
    });
    final abiertos = <ArchivoParaAbrir>[];
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EsteMesScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          hoy: DateTime(2026, 12, 14),
          abrir: abiertos.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Archivos sin acomodar'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('sin-colocar-ver-$sinColocarId')));
    await tester.tap(find.byKey(const Key('sin-colocar-ver-$sinColocarId')));
    await tester.pumpAndSettle();
    expect(pedido, isNotNull);
    expect(abiertos.single.nombre, 'raro.pdf');
    expect(abiertos.single.bytes, [37, 80, 68, 70]);

    await tester.tap(find.byKey(const Key('sin-colocar-quitar-$sinColocarId')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Lo subí por error');
    await tester.tap(find.text('Quitar').last);
    await tester.pumpAndSettle();
    expect(jsonDecode(quitado!.body), {'reason': 'Lo subí por error'});
    expect(find.textContaining('quitaste «raro.pdf»'), findsOneWidget);
  });

  testWidgets('W8: en el detalle del documento, el nombre y «Ver» abren el archivo subido', (tester) async {
    const docId = '0193f0a0-0000-7000-8000-0000000000d2';
    const archivoId = '0193f0a0-0000-7000-8000-0000000000f2';
    var abiertoPor = 0;
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        return http.Response(jsonEncode(_mes()), 200, headers: {'content-type': 'application/json'});
      }
      if (p.url.path.endsWith('/cumple/documents/$docId')) {
        return http.Response(
          jsonEncode({
            'id': docId,
            'ruleCode': 'sat_opinion',
            'ruleName': 'Opinión del SAT',
            'period': '2026-11',
            'scope': 'empresa',
            'linkId': _liga,
            'clientName': 'Comercial Demo',
            'status': 'listo',
            'whatToUpload': 'La opinión del mes.',
            'whereToGet': 'Del portal del SAT.',
            'frequency': 'mensual',
            'pieces': [
              {
                'code': 'opinion',
                'name': 'Opinión de cumplimiento',
                'required': true,
                'fileKinds': ['pdf'],
                'originalPdfOnly': true,
                'accepted': true,
                'files': [
                  {
                    'supplierFileId': archivoId,
                    'fileName': 'opinion.pdf',
                    'kind': 'pdf',
                    'pieceCode': 'opinion',
                    'verdict': 'aceptado',
                    'warnings': <String>[],
                    'decidedBy': 'cumple',
                    'createdAt': '2026-12-14T10:00:00Z',
                  },
                ],
              },
            ],
            'history': <Object>[],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (p.url.path.endsWith('/cumple/deliveries/$archivoId/content')) return pdf();
      if (p.url.path.endsWith('/cumple/deliveries') && p.method == 'POST') {
        return http.Response(
          jsonEncode({
            'items': [
              {
                'name': 'opinion.pdf',
                'result': 'guardado',
                'kind': 'pdf',
                'id': archivoId,
                'review': {
                  'outcome': 'colocado',
                  'placements': [
                    {
                      'documentId': docId,
                      'ruleCode': 'sat_opinion',
                      'ruleName': 'Opinión del SAT',
                      'pieceCode': 'opinion',
                      'pieceName': 'Opinión de cumplimiento',
                      'period': '2026-11',
                      'scope': 'empresa',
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
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EsteMesScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          hoy: DateTime(2026, 12, 14),
          elegirVarios: (_) async => [ArchivoElegido(nombre: 'opinion.pdf', bytes: Uint8List.fromList([1]))],
          abrir: (_) => abiertoPor++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('este-mes-subir')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('detalle-ver-$archivoId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detalle-nombre-$archivoId')));
    await tester.pumpAndSettle();
    expect(abiertoPor, 2);
  });
}

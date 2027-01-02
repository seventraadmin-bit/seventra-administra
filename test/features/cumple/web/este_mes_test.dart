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
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/cumple/web/datos/cumple_repositorio_http.dart';
import 'package:riseg_one/features/cumple/web/modelos/documentos.dart';
import 'package:riseg_one/features/cumple/web/presentation/este_mes_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/meses_de_cumple.dart';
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
    final periodos = <String?>[];
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        periodos.add(p.url.queryParameters['period']);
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

    // Primero el mes que se entrega (noviembre); luego, en paralelo, los de la tira que ya abrieron.
    // Diciembre todavía no abre: no se pide.
    expect(periodos.first, '2026-11');
    expect(periodos.toSet(), {'2026-07', '2026-08', '2026-09', '2026-10', '2026-11'});
    expect(find.text('Noviembre 2026: vas empezando'), findsOneWidget);
    expect(find.textContaining('Te falta 1 documento que detiene el pago', findRichText: true), findsOneWidget);
    expect(find.textContaining('Comercial Demo no puede liberar tu pago'), findsOneWidget);

    // Rediseño: el motivo del rechazo se ve en el renglón, sin abrirlo.
    expect(find.textContaining('Motivo: Es de octubre y aquí va noviembre.', findRichText: true), findsOneWidget);
    expect(find.text('Subir otra'), findsOneWidget);
    // Al abrirlo: el motivo del archivo, el formato y «Quitar».
    await tester.tap(find.text('Pago del IMSS'));
    await tester.pumpAndSettle();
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
    expect(find.descendant(of: find.byKey(const Key('cumple-cuenta-recibos')), matching: find.text('1 de 4')), findsOneWidget);
    // Rediseño: el «1 de 4 recibidos» también va grande a la izquierda del renglón.
    expect(find.descendant(of: find.byKey(const Key('cumple-cuenta-grande-recibos')), matching: find.text('1 de 4')), findsOneWidget);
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

  // ---------------------------------------------------------------------------
  // Rediseño aprobado (enero de 2027): tira de meses, círculo, tres secciones,
  // «Todos los meses» y la vista de teléfono. Datos inventados.
  // ---------------------------------------------------------------------------

  group('rediseño de «Este mes»', () {
    String id(int n) => '0193f0a0-0000-7000-8000-${n.toRadixString(16).padLeft(12, '0')}';

    Map<String, dynamic> documento(
      int n,
      String codigo,
      String nombre,
      String estado, {
      bool detiene = true,
      String? fecha = '2026-12-17',
      List<Map<String, dynamic>>? partes,
    }) => {
      'code': codigo,
      'name': nombre,
      'level': 'empresa',
      'requestedBy': 'ley',
      'blocksPayment': detiene,
      'uploadDeadline': fecha,
      'documentId': estado == 'falta' ? null : id(0xd00 + n),
      'status': estado,
      'missingPieces': <String>[],
      'whatToUpload': 'Lo del mes.',
      'whereToGet': 'Del portal.',
      'pieces': partes ??
          [
            {
              'code': 'archivo',
              'name': 'Archivo',
              'required': true,
              'fileKinds': ['pdf'],
              'originalPdfOnly': true,
              'accepted': estado == 'listo' || estado == 'en_revision',
              'files': [
                if (estado == 'listo' || estado == 'en_revision')
                  {
                    'supplierFileId': id(0xf00 + n),
                    'fileName': '$codigo.pdf',
                    'verdict': 'aceptado',
                    'verification': {'status': estado == 'listo' ? 'verificado' : 'pendiente', 'method': 'qr'},
                  },
              ],
            },
          ],
    };

    const listosDeSiempre = [
      ('sat_opinion', 'Opinión de cumplimiento del SAT'),
      ('infonavit_opinion', 'Opinión de cumplimiento del Infonavit'),
      ('isr_retenido', 'Declaración de ISR retenido'),
      ('cfdi_servicio', 'Factura (CFDI) del servicio'),
      ('csf_sat', 'Constancia de situación fiscal'),
      ('infonavit_pago', 'Pago de aportaciones Infonavit'),
      ('imss_alta', 'Alta del personal ante el IMSS'),
    ];

    /// Noviembre: 2 detienen el pago, 2 en revisión y 7 listos (64 %). Octubre: falta 1 que no
    /// detiene (91 %). Los demás meses: todo listo.
    Map<String, dynamic> mesDe(String periodo) {
      final items = <Map<String, dynamic>>[
        for (final (i, (c, n)) in listosDeSiempre.indexed) documento(i, c, n, 'listo'),
      ];
      if (periodo == '2026-11') {
        items.addAll([
          documento(20, 'cfdi_nomina', 'Recibos de nómina (CFDI) del personal', 'incompleto', partes: [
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
                {'supplierFileId': id(0xf20), 'fileName': 'recibo-1.xml', 'verdict': 'aceptado'},
              ],
            },
          ]),
          documento(21, 'imss_opinion', 'Opinión de cumplimiento del IMSS', 'rechazado', partes: [
            {
              'code': 'opinion',
              'name': 'Opinión',
              'required': true,
              'fileKinds': ['pdf'],
              'originalPdfOnly': true,
              'accepted': false,
              'files': [
                {
                  'supplierFileId': id(0xf21),
                  'fileName': 'opinion-imss.pdf',
                  'verdict': 'rechazado',
                  'reason': 'Es de septiembre. Sube la que emitiste en noviembre (o una más reciente).',
                },
              ],
            },
          ]),
          documento(22, 'iva_mensual', 'Declaración mensual de IVA', 'en_revision'),
          documento(23, 'imss_pago', 'Pago de cuotas IMSS (SIPARE) y comprobante del banco', 'en_revision'),
        ]);
      } else if (periodo == '2026-10') {
        items.addAll([
          for (var i = 0; i < 3; i++) documento(30 + i, 'extra_$i', 'Documento extra $i', 'listo'),
          documento(33, 'repse_aviso', 'Aviso del REPSE', 'falta', detiene: false, fecha: '2026-11-17'),
        ]);
      } else {
        items.addAll([for (var i = 0; i < 4; i++) documento(30 + i, 'extra_$i', 'Documento extra $i', 'listo')]);
      }
      return {
        'period': periodo,
        'clients': [
          {
            'linkId': _liga,
            'clientName': 'Aceros Demo',
            'supplierCanAct': true,
            'ready': items.where((d) => d['status'] == 'listo').length,
            'total': items.length,
            'items': items,
          },
        ],
        'unplaced': <Object>[],
      };
    }

    Future<List<String?>> pintar(
      WidgetTester tester, {
      Size tamano = const Size(1600, 2600),
      SelectorDeVariosArchivos? varios,
      List<http.Request>? subidas,
    }) async {
      final periodos = <String?>[];
      final cliente = await api((p) {
        if (p.url.path.endsWith('/cumple/month')) {
          final periodo = p.url.queryParameters['period'];
          periodos.add(periodo);
          return http.Response(jsonEncode(mesDe(periodo!)), 200, headers: {'content-type': 'application/json'});
        }
        if (p.url.path.endsWith('/cumple/deliveries') && p.method == 'POST') {
          subidas?.add(p);
          return http.Response(jsonEncode({'items': <Object>[]}), 200, headers: {'content-type': 'application/json'});
        }
        return http.Response('{}', 404);
      });
      tester.view.physicalSize = tamano;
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
          ),
        ),
      );
      await tester.pumpAndSettle();
      return periodos;
    }

    Finder enLaTarjeta(String clave, String texto) =>
        find.descendant(of: find.byKey(Key('este-mes-tira-$clave')), matching: find.text(texto));

    testWidgets('la tira: seis meses con su porcentaje y su color; un clic cambia de mes', (tester) async {
      final periodos = await pintar(tester);

      // Sólo se piden los meses de la tira que ya abrieron, y una vez cada uno.
      expect(periodos.toSet(), {'2026-07', '2026-08', '2026-09', '2026-10', '2026-11'});
      expect(periodos, hasLength(5));

      expect(enLaTarjeta('2026-07', '100 %'), findsOneWidget);
      expect(enLaTarjeta('2026-07', 'Completo'), findsOneWidget);
      expect(enLaTarjeta('2026-10', '91 %'), findsOneWidget);
      expect(enLaTarjeta('2026-10', 'Falta 1'), findsOneWidget);
      expect(enLaTarjeta('2026-11', '64 %'), findsOneWidget);
      expect(enLaTarjeta('2026-11', 'En curso · 2 detienen el pago'), findsOneWidget);
      expect(enLaTarjeta('2026-12', 'Abre el 1 de ene.'), findsOneWidget);
      expect(find.byKey(const Key('este-mes-ver-todos')), findsOneWidget);
      expect(find.byTooltip('Mes anterior'), findsOneWidget);

      await tester.tap(find.byKey(const Key('este-mes-tira-2026-10')));
      await tester.pumpAndSettle();
      expect(periodos.last, '2026-10');
      expect(find.text('Octubre 2026: ya casi'), findsOneWidget);
      expect(find.text('Falta, pero no detiene el pago'), findsOneWidget);

      // «Mes anterior» sigue funcionando y la tira se recorre para enseñarlo.
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(const Key('este-mes-anterior')));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const Key('este-mes-tira-2026-06')), findsOneWidget);
      expect(find.text('Junio 2026: todo listo'), findsOneWidget);
    });

    testWidgets('el círculo: «64 % · 7 de 11 listos», cuántos faltan, en revisión y listos', (tester) async {
      await pintar(tester);

      expect(find.byKey(const Key('este-mes-anillo')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('este-mes-porciento'))).data, '64 %');
      expect(find.text('7 de 11 listos'), findsOneWidget);
      expect(find.text('Noviembre 2026: vas a la mitad'), findsOneWidget);
      expect(
        find.textContaining('Te faltan 2 documentos que detienen el pago. La primera fecha límite es el 17 de diciembre.',
            findRichText: true),
        findsOneWidget,
      );
      String cuenta(String llave) =>
          tester.widget<Text>(find.descendant(of: find.byKey(Key(llave)), matching: find.byType(Text))).textSpan!.toPlainText();
      expect(cuenta('este-mes-cuenta-faltan'), '2  faltan');
      expect(cuenta('este-mes-cuenta-revision'), '2  en revisión');
      expect(cuenta('este-mes-cuenta-listos'), '7  listos');
      expect(find.byKey(const Key('este-mes-subir')), findsOneWidget);
      expect(find.text('Subir documentos'), findsOneWidget);
    });

    testWidgets('tres secciones en orden; «1 de 4 recibidos», «Subir los 3» y el motivo del rechazo', (tester) async {
      final subidas = <http.Request>[];
      List<String>? extensiones;
      await pintar(
        tester,
        subidas: subidas,
        varios: (ext) async {
          extensiones = ext;
          return [
            for (var i = 2; i <= 4; i++) ArchivoElegido(nombre: 'recibo-$i.xml', bytes: Uint8List.fromList([i])),
          ];
        },
      );

      final detienen = find.byKey(const Key('este-mes-seccion-detienen'));
      final revision = find.byKey(const Key('este-mes-seccion-revision'));
      final listo = find.byKey(const Key('este-mes-seccion-listo'));
      expect(tester.getTopLeft(detienen).dy, lessThan(tester.getTopLeft(revision).dy));
      expect(tester.getTopLeft(revision).dy, lessThan(tester.getTopLeft(listo).dy));
      expect(find.text('Falta y detiene el pago'), findsOneWidget);
      expect(find.text('Sin esto, Aceros Demo no puede liberar tu pago'), findsOneWidget);
      expect(find.text('En revisión'), findsOneWidget);
      expect(find.text('Listo'), findsOneWidget);

      // Lo que detiene el pago.
      expect(find.byKey(const Key('cumple-cuenta-grande-recibos')), findsOneWidget);
      expect(find.descendant(of: detienen, matching: find.text('Subir los 3')), findsOneWidget);
      expect(find.descendant(of: detienen, matching: find.text('Subir otra')), findsOneWidget);
      expect(
        find.descendant(
          of: detienen,
          matching: find.textContaining('Motivo: Es de septiembre. Sube la que emitiste en noviembre', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(find.descendant(of: detienen, matching: find.text('17 dic.')), findsNWidgets(2));

      // En revisión: «Recibido · falta verificar» y «Ver»; listos: «Verificado».
      expect(find.descendant(of: revision, matching: find.text('Recibido · falta verificar')), findsNWidgets(2));
      expect(find.descendant(of: revision, matching: find.text('Ver')), findsNWidgets(2));
      expect(find.descendant(of: listo, matching: find.text('Verificado')), findsNWidgets(7));

      // «Subir los 3» sube a la parte exacta de los recibos, varios a la vez.
      await tester.tap(find.text('Subir los 3'));
      await tester.pumpAndSettle();
      expect(extensiones, ['xml', 'zip']);
      expect(subidas, hasLength(3));
      final cuerpo = utf8.decode(subidas.first.bodyBytes, allowMalformed: true);
      expect(cuerpo, contains('cfdi_nomina'));
      expect(cuerpo, contains('recibos'));
      expect(cuerpo, contains('2026-11'));
    });

    testWidgets('«Todos los meses»: el año con cuatro datos y el círculo de cada mes', (tester) async {
      final periodos = await pintar(tester);
      await tester.tap(find.byKey(const Key('este-mes-ver-todos')));
      await tester.pumpAndSettle();

      expect(find.text('Todos los meses'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
      // Se piden sólo los meses que faltaban, y los que no abren no.
      expect(periodos.toSet(), {for (var m = 1; m <= 11; m++) '2026-${m.toString().padLeft(2, '0')}'});
      expect(periodos, hasLength(11));

      expect(find.text('9 de 11'), findsOneWidget);
      expect(find.text('96 %'), findsOneWidget);
      expect(find.text('116 de 121 documentos listos'), findsOneWidget);
      expect(find.text('los dos en noviembre'), findsOneWidget);
      expect(find.text('17 dic.'), findsOneWidget);
      expect(find.text('faltan 3 días'), findsOneWidget);

      Finder enElMes(String clave, String texto) =>
          find.descendant(of: find.byKey(Key('todos-mes-$clave')), matching: find.text(texto));
      expect(enElMes('2026-01', '100%'), findsOneWidget);
      expect(enElMes('2026-10', 'Falta 1 · no detiene'), findsOneWidget);
      expect(enElMes('2026-11', '2 detienen el pago'), findsOneWidget);
      expect(enElMes('2026-11', 'Abrir ›'), findsOneWidget);
      expect(enElMes('2026-12', 'Abre el 1 de enero'), findsOneWidget);

      // Un clic en un mes lleva directo a él.
      await tester.tap(find.byKey(const Key('todos-mes-2026-03')));
      await tester.pumpAndSettle();
      expect(find.text('Todos los meses'), findsNothing);
      expect(find.text('Marzo 2026: todo listo'), findsOneWidget);
      expect(find.byKey(const Key('este-mes-tira-2026-03')), findsOneWidget);
    });

    testWidgets('teléfono: los meses como pastillas y las mismas secciones', (tester) async {
      await pintar(tester, tamano: const Size(390, 3200));

      expect(find.byKey(const Key('este-mes-pastillas')), findsOneWidget);
      expect(find.byType(TiraDeMeses), findsNothing);
      expect(find.descendant(of: find.byKey(const Key('este-mes-tira-2026-11')), matching: find.text('Nov 64 %')),
          findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('este-mes-tira-2026-10')), matching: find.text('Oct 91 %')),
          findsOneWidget);
      expect(find.text('Vas a la mitad'), findsOneWidget);
      expect(find.text('Falta y detiene el pago'), findsOneWidget);
      expect(find.text('En revisión'), findsOneWidget);
      expect(find.text('Subir los 3'), findsOneWidget);

      // «Listo» enseña tres y «y 4 más · Ver todos».
      expect(find.text('Verificado'), findsNWidgets(3));
      await tester.ensureVisible(find.text('y 4 más · Ver todos'));
      await tester.tap(find.text('y 4 más · Ver todos'));
      await tester.pumpAndSettle();
      expect(find.text('Verificado'), findsNWidgets(7));

      // «Todos» abre el resumen del año, también en el teléfono.
      await tester.dragUntilVisible(
        find.byKey(const Key('este-mes-ver-todos')),
        find.byKey(const Key('este-mes-pastillas')),
        const Offset(-200, 0),
      );
      await tester.tap(find.byKey(const Key('este-mes-ver-todos')));
      await tester.pumpAndSettle();
      expect(find.text('Todos los meses'), findsOneWidget);
    });

    testWidgets('el conteo es de cualquier parte: el comprobante del banco dice «1 de 4» y lo completo «4 de 4»',
        (tester) async {
      Map<String, dynamic> parte(String codigo, String nombre, int esperados, int recibidos) => {
        'code': codigo,
        'name': nombre,
        'required': true,
        'fileKinds': ['pdf'],
        'originalPdfOnly': false,
        'accepted': recibidos > 0,
        'expected': esperados,
        'received': recibidos,
        'files': [
          for (var i = 1; i <= recibidos; i++)
            {'supplierFileId': id(0xa00 + esperados * 10 + i), 'fileName': '$codigo-$i.pdf', 'verdict': 'aceptado'},
        ],
      };
      final mes = {
        'period': '2026-11',
        'clients': [
          {
            'linkId': _liga,
            'clientName': 'Aceros Demo',
            'supplierCanAct': true,
            'ready': 1,
            'total': 2,
            'items': [
              documento(40, 'imss_pago', 'Pago de cuotas IMSS y comprobante del banco', 'incompleto', partes: [
                parte('sipare', 'Línea de captura SIPARE', 0, 1),
                parte('comprobante_banco', 'Comprobante del banco', 4, 1),
              ]),
              documento(41, 'cfdi_nomina', 'Recibos de nómina', 'listo', partes: [parte('recibos', 'Recibos', 4, 4)]),
            ],
          },
        ],
        'unplaced': <Object>[],
      };
      var varios = 0;
      var uno = 0;
      final cliente = await api((p) => p.url.path.endsWith('/cumple/month')
          ? http.Response(jsonEncode(mes), 200, headers: {'content-type': 'application/json'})
          : http.Response('{}', 404));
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
            elegirVarios: (_) async {
              varios++;
              return const [];
            },
            elegirUno: (_) async {
              uno++;
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.descendant(of: find.byKey(const Key('cumple-cuenta-grande-comprobante_banco')), matching: find.text('1 de 4')),
          findsOneWidget);
      expect(find.text('Subir los 3'), findsOneWidget);
      expect(find.textContaining('Recibos: 4 de 4'), findsOneWidget, reason: 'lo completo no dice sólo «Listo»');

      await tester.tap(find.text('Pago de cuotas IMSS y comprobante del banco'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('cumple-cuenta-comprobante_banco')), matching: find.text('1 de 4')),
          findsOneWidget);
      // La línea de captura no lleva cuenta (0 esperados): no se dice nada.
      expect(find.byKey(const Key('cumple-cuenta-sipare')), findsNothing);

      // «Subir otro» dentro de la tarjeta abierta (parte «Comprobante del banco»): deja elegir VARIOS.
      expect(find.textContaining('Puedes elegir varios archivos a la vez.'), findsWidgets);
      final subirOtro = find.widgetWithText(RisegButton, 'Subir otro');
      expect(subirOtro, findsNWidgets(2));
      await tester.tap(subirOtro.last);
      await tester.pumpAndSettle();
      expect(varios, 1);
      expect(uno, 0, reason: 'sólo la lista que arma Cumple se sube de uno en uno');
    });
  });

  // ---------------------------------------------------------------------------
  // Corrida 3: los meses fuera del servicio y «Volver a intentar»
  // ---------------------------------------------------------------------------
  group('corrida 3', () {
    Map<String, dynamic> fuera(String periodo, {String servicio = 'antes_del_inicio', bool porConfirmar = false}) => {
      'period': periodo,
      'clients': [
        {
          'linkId': _liga,
          'clientName': 'Comercial Demo',
          'supplierCanAct': true,
          'ready': 0,
          'total': 0,
          'items': <Object>[],
          'service': servicio,
          'serviceStart': '2026-12-01',
          'serviceEnd': servicio == 'terminado' ? '2026-08-20' : null,
          'serviceDatesPending': porConfirmar,
        },
      ],
      'unplaced': <Object>[],
    };

    test('el mes trae el servicio y el resumen no cuenta faltantes ni porcentaje', () {
      final mes = MesDelProveedor.deJson(fuera('2026-11', porConfirmar: true));
      final c = mes.clientes.single;
      expect(c.sinServicio, isTrue);
      expect(c.servicio, ClienteDelMes.antesDelInicio);
      expect(c.inicioDelServicio, DateTime(2026, 12));
      expect(c.fechasPorConfirmar, isTrue);

      final r = ResumenDelMes.de(mes);
      expect(r.conServicio, isFalse);
      expect(r.enPalabras, 'Sin servicio');
      expect(r.faltan, 0);
      expect(r.color, TonosDeCumple.gris);
      expect(r.fechasPorConfirmar, isTrue);
      expect(ResumenDelMes.de(MesDelProveedor.deJson(fuera('2026-09', servicio: 'terminado'))).enPalabras, 'Terminó');

      // Con servicio, como siempre.
      expect(ResumenDelMes.de(MesDelProveedor.deJson(_mes())).conServicio, isTrue);
    });

    Future<List<http.Request>> pintar(WidgetTester tester, Map<String, dynamic> Function(String periodo) mesDe) async {
      final pedidos = <http.Request>[];
      final cliente = await api((p) {
        pedidos.add(p);
        if (p.url.path.endsWith('/cumple/month')) {
          return http.Response(jsonEncode(mesDe(p.url.queryParameters['period']!)), 200,
              headers: {'content-type': 'application/json'});
        }
        if (p.url.path.endsWith('/cumple/deliveries/unplaced/retry')) {
          return http.Response(jsonEncode({'tried': 2, 'placed': 1, 'stillUnplaced': 1}), 200,
              headers: {'content-type': 'application/json'});
        }
        return http.Response('{}', 404);
      });
      tester.view.physicalSize = const Size(1600, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: EsteMesScreen(
            repositorio: CumpleRepositorioHttp(cliente),
            empresaId: _empresa,
            hoy: DateTime(2026, 12, 14),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return pedidos;
    }

    testWidgets('antes del inicio el mes va en gris: «Sin servicio», sin porcentaje y sin «Subir»', (tester) async {
      await pintar(tester, (periodo) => periodo == '2026-11' ? fuera(periodo, porConfirmar: true) : fuera(periodo));

      expect(find.byKey(const Key('este-mes-sin-servicio')), findsOneWidget);
      expect(find.textContaining('el servicio empieza el 1 de diciembre de 2026'), findsOneWidget);
      expect(find.byKey(const Key('este-mes-subir')), findsNothing);
      expect(find.byKey(const Key('este-mes-porciento')), findsNothing);
      expect(find.textContaining('no te piden documentos'), findsNothing);
      expect(find.byKey(const Key('este-mes-fechas-por-confirmar-$_liga')), findsOneWidget);
      expect(find.textContaining('echas del contrato por confirmar'), findsOneWidget);

      final tarjeta = find.byKey(const Key('este-mes-tira-2026-11'));
      expect(find.descendant(of: tarjeta, matching: find.text('Sin servicio')), findsOneWidget);
      expect(find.descendant(of: tarjeta, matching: find.text('—')), findsOneWidget);
      expect(find.descendant(of: tarjeta, matching: find.text('0 %')), findsNothing);

      // «Todos los meses»: no cuenta como faltante.
      await tester.tap(find.byKey(const Key('este-mes-ver-todos')));
      await tester.pumpAndSettle();
      expect(find.text('Sin servicio'), findsWidgets);
      expect(find.textContaining('Falta '), findsNothing);
    });

    testWidgets('después del fin dice «Terminó» con la fecha', (tester) async {
      await pintar(tester, (periodo) => fuera(periodo, servicio: 'terminado'));
      expect(find.byKey(const Key('este-mes-sin-servicio')), findsOneWidget);
      expect(find.textContaining('el servicio terminó el 20 de agosto de 2026'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('este-mes-tira-2026-11')), matching: find.text('Terminó')),
          findsOneWidget);
      expect(find.byKey(const Key('este-mes-subir')), findsNothing);
    });

    testWidgets('«Volver a intentar» pide al servidor que reconozca otra vez lo sin acomodar', (tester) async {
      final mes = _mes()
        ..['unplaced'] = [
          {'supplierFileId': _archivo, 'fileName': 'raro.pdf', 'kind': 'pdf', 'uploadedAt': '2026-12-14T10:00:00Z'},
        ];
      final pedidos = await pintar(tester, (periodo) => periodo == '2026-11' ? mes : _mes());

      final boton = find.byKey(const Key('sin-colocar-reintentar'));
      expect(boton, findsOneWidget);
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();

      final reintento = pedidos.where((p) => p.url.path.endsWith('/cumple/deliveries/unplaced/retry')).toList();
      expect(reintento, hasLength(1));
      expect(reintento.single.method, 'POST');
      expect(reintento.single.url.path, contains(_empresa));
      expect(find.textContaining('Acomodamos 1 de 2'), findsOneWidget);
    });
  });
}

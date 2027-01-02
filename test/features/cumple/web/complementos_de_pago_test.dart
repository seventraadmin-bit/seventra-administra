import 'dart:async';
import 'dart:convert';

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
import 'package:riseg_one/features/cumple/web/modelos/complementos_de_pago.dart';
import 'package:riseg_one/features/cumple/web/modelos/documentos.dart';
import 'package:riseg_one/features/cumple/web/presentation/complementos_de_pago.dart';
import 'package:riseg_one/features/cumple/web/presentation/este_mes_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// Complemento de pago (REP, 0134) y el «1 de 4» del comprobante del banco (S9).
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
const _docRep = '0193f0a0-0000-7000-8000-0000000000d7';
const _docBanco = '0193f0a0-0000-7000-8000-0000000000d8';
const _facturaA = '0193f0a0-0000-7000-8000-0000000000a1';
const _facturaB = '0193f0a0-0000-7000-8000-0000000000a2';

http.Response _json(Object cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

/// Diciembre de 2026: la A-123 pagada en su 2ª parcialidad (queda saldo) y la B-9 sin complemento.
Map<String, dynamic> _complementos({bool importes = true, bool conMeses = true}) {
  num? d(num v) => importes ? v : null;
  return {
    'linkId': _liga,
    'clientName': 'Comercial Demo',
    'supplierName': 'Limpieza Demo',
    'amountsVisible': importes,
    'months': [
      if (conMeses)
        {
          'period': '2026-12',
          'dueDate': '2027-01-05',
          'status': 'pendiente',
          'invoices': [
            {
              'invoiceId': _facturaA,
              'uuid': 'AAAAAAAA-1111-4111-8111-111111111111',
              'series': 'A',
              'folio': '123',
              'currency': 'MXN',
              'total': d(2000),
              'paidInMonth': d(700),
              'balance': d(800),
              'covered': true,
            },
            {
              'invoiceId': _facturaB,
              'uuid': 'BBBBBBBB-2222-4222-8222-222222222222',
              'series': 'B',
              'folio': '9',
              'currency': 'MXN',
              'total': d(1160),
              'paidInMonth': d(1160),
              'balance': null,
              'covered': false,
            },
          ],
          'receipts': [
            {
              'documentId': _docRep,
              'supplierFileId': '0193f0a0-0000-7000-8000-0000000000f7',
              'uuid': 'EEEEEEEE-3333-4333-8333-333333333333',
              'verdict': 'aceptado',
              'reasonCode': null,
              'reason': null,
              'totalPaid': d(700),
              'lines': [
                {
                  'relatedUuid': 'aaaaaaaa-1111-4111-8111-111111111111',
                  'invoiceId': _facturaA,
                  'installment': 2,
                  'previousBalance': d(1500),
                  'amountPaid': d(700),
                  'remainingBalance': d(800),
                  'paidOn': '2026-12-20',
                },
              ],
            },
          ],
        },
    ],
    'warnings': [
      if (conMeses)
        {
          'code': 'factura_pue_pagada_tarde',
          'invoiceId': '0193f0a0-0000-7000-8000-0000000000a3',
          'folio': 'C-5',
          'period': '2026-12',
          'text': 'La factura C-5 es PUE y se pagó después de su mes.',
        },
    ],
  };
}

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2027, 1, 2, 12);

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

  void pantallaGrande(WidgetTester tester) {
    tester.view.physicalSize = const Size(1600, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('los datos', () {
    test('se leen los meses, la parcialidad, el saldo y el estado de cada factura', () {
      final c = ComplementosDePago.deJson(_complementos());
      expect(c.importesVisibles, isTrue);
      final m = c.meses.single;
      expect((m.periodo, m.estado, m.vence?.dia, m.vence?.mes), ('2026-12', EstadoDelComplemento.pendiente, 5, 1));
      final a = m.facturas.first;
      final b = m.facturas.last;
      expect((a.nombre, a.pagadoEnElMes, a.saldo, a.quedaSaldo), ('A-123', 70000, 80000, true));
      // El folio fiscal se cruza sin importar mayúsculas.
      expect(m.parcialidadDe(a), 2);
      expect(m.estadoDe(a), EstadoDeLaFactura.aceptado);
      expect((m.parcialidadDe(b), m.estadoDe(b), b.quedaSaldo), (null, EstadoDeLaFactura.falta, false));
      expect(c.pendientes, hasLength(1));
      expect(c.avisos.single.codigo, 'factura_pue_pagada_tarde');
    });

    test('sin «Ver importes» los importes quedan nulos', () {
      final f = ComplementosDePago.deJson(_complementos(importes: false)).meses.single.facturas.first;
      expect((f.total, f.pagadoEnElMes, f.saldo), (null, null, null));
    });

    test('el XML del complemento se sube como XML o ZIP y se dice con sus letras', () {
      expect(extensionesDe(['xml_pago']), containsAll(['xml', 'zip']));
      expect(formatosEnPalabras(['xml_pago'], soloPdfOriginal: false), contains('complemento de pago'));
    });
  });

  // ---------------------------------------------------------------------------
  // Proveedor: «Este mes» y el detalle del documento
  // ---------------------------------------------------------------------------

  Map<String, dynamic> mesConComplemento(String periodo) => {
    'period': periodo,
    'clients': [
      {
        'linkId': _liga,
        'clientName': 'Comercial Demo',
        'supplierCanAct': true,
        'ready': 0,
        'total': 1,
        'items': [
          if (periodo == '2026-12')
            {
              'code': 'complemento_pago',
              'name': 'Complemento de pago (REP)',
              'level': 'empresa',
              'requestedBy': 'ley',
              'blocksPayment': false,
              'uploadDeadline': '2027-01-05',
              'documentId': _docRep,
              'status': 'incompleto',
              'missingPieces': ['xml'],
              'whatToUpload': 'El XML del complemento de cada pago.',
              'whereToGet': 'De tu sistema de facturación.',
              'pieces': [
                {
                  'code': 'xml',
                  'name': 'XML del complemento',
                  'required': true,
                  'fileKinds': ['xml_pago'],
                  'originalPdfOnly': false,
                  'accepted': false,
                  'files': [
                    {'supplierFileId': '0193f0a0-0000-7000-8000-0000000000f7', 'fileName': 'rep-a123.xml', 'verdict': 'aceptado'},
                  ],
                },
              ],
            },
        ],
      },
    ],
    'unplaced': <Object>[],
  };

  Map<String, dynamic> detalleDelComplemento() => {
    'id': _docRep,
    'ruleCode': 'complemento_pago',
    'ruleName': 'Complemento de pago (REP)',
    'period': '2026-12',
    'scope': 'empresa',
    'linkId': _liga,
    'clientName': 'Comercial Demo',
    'status': 'incompleto',
    'whatToUpload': 'El XML del complemento de cada pago.',
    'whereToGet': 'De tu sistema de facturación.',
    'frequency': 'mensual',
    'pieces': [
      {
        'code': 'xml',
        'name': 'XML del complemento',
        'required': true,
        'fileKinds': ['xml_pago'],
        'originalPdfOnly': false,
        'accepted': false,
        'files': [
          {
            'supplierFileId': '0193f0a0-0000-7000-8000-0000000000f7',
            'fileName': 'rep-a123.xml',
            'kind': 'xml_pago',
            'pieceCode': 'xml',
            'verdict': 'aceptado',
            'warnings': <String>[],
            'decidedBy': 'cumple',
            'createdAt': '2026-12-21T10:00:00Z',
          },
        ],
      },
    ],
    'history': <Object>[],
  };

  testWidgets('proveedor: el complemento sale en «Este mes» con la fecha del servidor y su detalle lista cada factura',
      (tester) async {
    pantallaGrande(tester);
    final pedidas = <String>[];
    final cliente = await api((p) {
      pedidas.add(p.url.path);
      if (p.url.path.endsWith('/cumple/month')) return _json(mesConComplemento(p.url.queryParameters['period'] ?? ''));
      if (p.url.path.endsWith('/cumple/documents/$_docRep')) return _json(detalleDelComplemento());
      if (p.url.path.endsWith('/cumple/clients/$_liga/payment-receipts')) return _json(_complementos());
      return _json({}, 404);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EsteMesScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          hoy: DateTime(2027, 1, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // En «Este mes», como los demás: con la fecha que manda el servidor (día 5 del mes siguiente).
    expect(find.text('Complemento de pago (REP)'), findsOneWidget);
    expect(find.text('5 ene.'), findsOneWidget);

    await tester.tap(find.text('Complemento de pago (REP)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('XML del complemento de pago'), findsWidgets);
    await tester.tap(find.text('Ver el documento'));
    await tester.pumpAndSettle();

    expect(pedidas.where((x) => x.endsWith('/cumple/clients/$_liga/payment-receipts')), hasLength(1));
    final tarjeta = find.byKey(const Key('cumple-complementos-de-pago'));
    expect(tarjeta, findsOneWidget);
    expect(find.descendant(of: tarjeta, matching: find.text('Vence el 5/ene/2027')), findsOneWidget);

    final a = find.byKey(const Key('cumple-rep-factura-$_facturaA'));
    expect(find.descendant(of: a, matching: find.text('A-123')), findsOneWidget);
    expect(find.descendant(of: a, matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: a, matching: find.text(r'$700.00 MXN')), findsOneWidget);
    expect(find.descendant(of: a, matching: find.text(r'$800.00 MXN')), findsOneWidget);
    expect(find.descendant(of: a, matching: find.text('Recibido')), findsOneWidget);
    expect(find.descendant(of: a, matching: find.text('Se vuelve a pedir cuando tu cliente marque el siguiente pago.')),
        findsOneWidget);

    final b = find.byKey(const Key('cumple-rep-factura-$_facturaB'));
    expect(find.descendant(of: b, matching: find.text('B-9')), findsOneWidget);
    expect(find.descendant(of: b, matching: find.text('Falta')), findsOneWidget);
    expect(find.descendant(of: b, matching: find.textContaining('Se vuelve a pedir')), findsNothing);

    expect(find.text('La factura C-5 es PUE y se pagó después de su mes.'), findsOneWidget);
    // El proveedor no ve el aviso del cliente.
    expect(find.byKey(const Key('cumple-rep-pendiente')), findsNothing);
  });

  // ---------------------------------------------------------------------------
  // Cliente: la sección en la vista de su proveedor
  // ---------------------------------------------------------------------------

  Future<List<String>> pintarTarjeta(WidgetTester tester, Map<String, dynamic> respuesta) async {
    pantallaGrande(tester);
    final pedidas = <String>[];
    final cliente = await api((p) {
      pedidas.add(p.url.path);
      return p.url.path.endsWith('/payment-receipts') ? _json(respuesta) : _json({}, 404);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ComplementosDePagoTarjeta(
              repositorio: CumpleRepositorioHttp(cliente),
              empresaId: _empresa,
              ligaId: _liga,
              delCliente: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return pedidas;
  }

  testWidgets('cliente: «Complemento de pago pendiente» y los importes con permiso', (tester) async {
    final pedidas = await pintarTarjeta(tester, _complementos());

    expect(pedidas.where((x) => x.endsWith('/cumple/suppliers/$_liga/payment-receipts')), hasLength(1));
    expect(find.text('Complementos de pago'), findsOneWidget);
    final aviso = find.byKey(const Key('cumple-rep-pendiente'));
    expect(find.descendant(of: aviso, matching: find.text('Complemento de pago pendiente')), findsOneWidget);
    expect(find.descendant(of: aviso, matching: find.textContaining('entrega a más tardar el 5/ene/2027')), findsOneWidget);
    expect(find.text('Pagos de diciembre de 2026'), findsOneWidget);
    expect(find.text(r'$700.00 MXN'), findsOneWidget);
    expect(find.text('Se vuelve a pedir cuando marques el siguiente pago.'), findsOneWidget);
  });

  testWidgets('cliente sin «Ver importes»: ni pagado ni saldo, pero sí el aviso', (tester) async {
    await pintarTarjeta(tester, _complementos(importes: false));

    expect(find.byKey(const Key('cumple-rep-pendiente')), findsOneWidget);
    expect(find.text('A-123'), findsOneWidget);
    expect(find.text('Pagado'), findsNothing);
    expect(find.text('Saldo que queda'), findsNothing);
    expect(find.textContaining(r'$'), findsNothing);
  });

  testWidgets('cliente sin pagos PPD marcados: sin aviso y lo dice', (tester) async {
    await pintarTarjeta(tester, _complementos(conMeses: false));

    expect(find.byKey(const Key('cumple-rep-pendiente')), findsNothing);
    expect(find.text('Todavía no hay complementos de pago por entregar.'), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // S9: el comprobante bancario del pago de la nómina dice «1 de 4» y deja subir varios
  // ---------------------------------------------------------------------------

  testWidgets('S9: en el detalle, «Comprobante del banco · 1 de 4» y «Subir» deja elegir varios', (tester) async {
    pantallaGrande(tester);
    final mes = {
      'period': '2026-12',
      'clients': [
        {
          'linkId': _liga,
          'clientName': 'Comercial Demo',
          'supplierCanAct': true,
          'ready': 0,
          'total': 1,
          'items': [
            {
              'code': 'comprobante_pago_nomina',
              'name': 'Comprobante bancario del pago de la nómina',
              'level': 'empresa',
              'requestedBy': 'cliente',
              'blocksPayment': true,
              'uploadDeadline': '2027-01-17',
              'documentId': _docBanco,
              'status': 'incompleto',
              'missingPieces': ['comprobante'],
              'whatToUpload': 'El comprobante del banco de cada pago.',
              'whereToGet': 'De tu banca en línea.',
              'pieces': [
                {
                  'code': 'comprobante',
                  'name': 'Comprobante del banco',
                  'required': true,
                  'fileKinds': ['pdf'],
                  'originalPdfOnly': false,
                  'accepted': false,
                  'expected': 4,
                  'received': 1,
                  'files': [
                    {'supplierFileId': '0193f0a0-0000-7000-8000-0000000000f8', 'fileName': 'banco-1.pdf', 'verdict': 'aceptado'},
                  ],
                },
              ],
            },
          ],
        },
      ],
      'unplaced': <Object>[],
    };
    final detalle = {
      'id': _docBanco,
      'ruleCode': 'comprobante_pago_nomina',
      'ruleName': 'Comprobante bancario del pago de la nómina',
      'period': '2026-12',
      'scope': 'empresa',
      'linkId': _liga,
      'clientName': 'Comercial Demo',
      'status': 'incompleto',
      'whatToUpload': 'El comprobante del banco de cada pago.',
      'whereToGet': 'De tu banca en línea.',
      'frequency': 'mensual',
      'pieces': [
        {
          'code': 'comprobante',
          'name': 'Comprobante del banco',
          'required': true,
          'fileKinds': ['pdf'],
          'originalPdfOnly': false,
          'accepted': false,
          'expected': 4,
          'received': 1,
          'files': [
            {
              'supplierFileId': '0193f0a0-0000-7000-8000-0000000000f8',
              'fileName': 'banco-1.pdf',
              'kind': 'pdf',
              'pieceCode': 'comprobante',
              'verdict': 'aceptado',
              'verification': {'status': 'pendiente', 'method': 'cep', 'result': 'Cubre 1 de 4 recibos esperados'},
              'warnings': <String>[],
              'decidedBy': 'cumple',
              'createdAt': '2026-12-21T10:00:00Z',
            },
          ],
        },
      ],
      'history': <Object>[],
    };
    var varios = 0;
    var uno = 0;
    final cliente = await api((p) {
      if (p.url.path.endsWith('/cumple/month')) {
        return _json(p.url.queryParameters['period'] == '2026-12' ? mes : {'period': p.url.queryParameters['period'], 'clients': <Object>[], 'unplaced': <Object>[]});
      }
      if (p.url.path.endsWith('/cumple/documents/$_docBanco')) return _json(detalle);
      return _json({}, 404);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: EsteMesScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          hoy: DateTime(2027, 1, 2),
          elegirVarios: (_) async {
            varios++;
            return const <ArchivoElegido>[];
          },
          elegirUno: (_) async {
            uno++;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // En «Este mes»: «1 de 4», no «Listo».
    expect(
      find.descendant(of: find.byKey(const Key('cumple-cuenta-grande-comprobante')), matching: find.text('1 de 4')),
      findsOneWidget,
    );

    await tester.tap(find.text('Comprobante bancario del pago de la nómina'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver el documento'));
    await tester.pumpAndSettle();

    expect(find.text('Comprobante del banco · 1 de 4'), findsOneWidget);
    await tester.tap(find.byKey(const Key('detalle-subir')));
    await tester.pumpAndSettle();
    expect((varios, uno), (1, 0), reason: 'el comprobante del banco acepta varios archivos');
  });
}

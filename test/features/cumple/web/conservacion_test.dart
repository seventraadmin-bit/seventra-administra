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
import 'package:riseg_one/features/cumple/web/modelos/conservacion.dart';
import 'package:riseg_one/features/cumple/web/modelos/documentos.dart';
import 'package:riseg_one/features/cumple/web/presentation/documentos_del_proveedor.dart';
import 'package:riseg_one/features/cumple/web/presentation/inicio_cumple_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-13 · guardar 5 años: «Se guarda hasta…» en los documentos y el aviso de lo que se
/// borrará pronto. Datos inventados.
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

Map<String, dynamic> _archivo(String id, String nombre, {String? hasta}) => {
  'supplierFileId': id,
  'fileName': nombre,
  'pieceName': 'Archivo',
  'acceptedAt': '2027-01-10T16:00:00Z',
  'keepUntil': hasta,
};

Map<String, dynamic> _documento(String id, String nombre, {String? periodo, List<Map<String, dynamic>> archivos = const [], String status = 'listo'}) => {
  'id': id,
  'ruleCode': id,
  'ruleName': nombre,
  'period': periodo,
  'scope': 'empresa',
  'status': status,
  'files': archivos,
};

final _documentos = [
    _documento('imss', 'Pago de cuotas del IMSS', periodo: '2026-12-01', archivos: [_archivo('f1', 'sua.pdf', hasta: '2032-04-30')]),
    _documento('repse', 'Registro REPSE', archivos: [_archivo('f2', 'repse.pdf')]),
    _documento('isr', 'ISR retenido', periodo: '2026-12-01', status: 'falta'),
];

final _porBorrar = {
  'noticeDays': 60,
  'items': [
    {'linkId': _liga, 'counterpartName': 'Limpieza Demo Horizonte', 'year': 2026, 'documents': 36, 'purgeOn': '2032-04-30'},
  ],
};

http.Response _json(Object cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2027, 1, 14, 12);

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
    test('la fecha se lee como día, sin hora ni zona', () {
      expect(diaDeConservacion('2032-04-30')?.enTexto, '2032-04-30');
      expect(diaDeConservacion(null), isNull);
      expect(diaDeConservacion(''), isNull);
    });

    test('un documento de un mes enseña su fecha; uno de la empresa vigente, «Mientras esté vigente»', () {
      final docs = [for (final j in _documentos) DocumentoParaElCliente.deJson(j)];
      expect(docs[0].seGuardaHasta.texto, '30/abr/2032');
      expect(docs[1].seGuardaHasta.texto, 'Mientras esté vigente');
      expect(docs[2].seGuardaHasta.texto, '—');
    });

    test('si un archivo sirve a varios meses, gana la fecha mayor', () {
      final d = DocumentoParaElCliente.deJson(_documento('x', 'Contrato', periodo: '2026-12-01', archivos: [
        _archivo('a', 'a.pdf', hasta: '2032-04-30'),
        _archivo('b', 'b.pdf', hasta: '2033-04-30'),
      ]));
      expect(d.seGuardaHasta.dia?.enTexto, '2033-04-30');
    });

    test('en «Este mes» sólo cuenta lo aceptado', () {
      final d = DocumentoDelMes.deJson({
        'code': 'imss',
        'name': 'Pago de cuotas del IMSS',
        'uploadDeadline': '2027-01-17T06:00:00Z',
        'status': 'rechazado',
        'pieces': [
          {
            'code': 'sua',
            'name': 'Cédula',
            'files': [
              {'supplierFileId': 'r', 'fileName': 'r.pdf', 'verdict': 'rechazado', 'keepUntil': '2032-04-30'},
            ],
          },
        ],
      });
      expect(d.seGuardaHasta.texto, '—');
    });

    test('lo que se borrará pronto suma los documentos de todos', () {
      final p = PorBorrarPronto.deJson(_porBorrar);
      expect(p.documentos, 36);
      expect(p.diasDeAviso, 60);
      expect(p.grupos.single.enPalabras, '36 documentos de 2026 · se borran el 30/abr/2032');
    });
  });

  testWidgets('la ficha del proveedor dice hasta cuándo se guarda cada documento', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) {
      if (p.url.path.endsWith('/suppliers/$_liga/documents')) return _json(_documentos);
      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DocumentosDelProveedor(
              repositorio: CumpleRepositorioHttp(cliente),
              empresaId: _empresa,
              ligaId: _liga,
              hoy: DateTime(2027, 1, 14),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SE GUARDA HASTA'), findsOneWidget);
    expect(find.text('30/abr/2032'), findsOneWidget);
    expect(find.text('Mientras esté vigente'), findsOneWidget);
    expect(find.byKey(const Key('documentos-nota-conservacion')), findsOneWidget);
  });

  testWidgets('el Inicio avisa lo que se va a borrar y lleva a los documentos', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) {
      final ruta = p.url.path;
      if (ruta.endsWith('/cumple/retention/expiring')) return _json(_porBorrar);
      if (ruta.endsWith('/cumple/suppliers') || ruta.endsWith('/cumple/supplier-invitations')) return _json({'items': []});
      return http.Response('{}', 404);
    });
    var abiertos = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: InicioCumpleScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          empresaNombre: 'Grupo Industrial Demo',
          veProveedores: true,
          veClientes: false,
          alAbrirVigentes: () => abiertos++,
          alAbrirInvitaciones: () {},
          alAbrirClientes: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Se van a borrar 36 documentos'), findsOneWidget);
    expect(find.textContaining('Limpieza Demo Horizonte: 36 documentos de 2026'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cumple-aviso-conservacion-ver')));
    expect(abiertos, 1);
  });

  testWidgets('sin nada por borrar, o si la consulta falla, no hay aviso', (tester) async {
    pantallaGrande(tester);
    final cliente = await api((p) => http.Response('{}', 500));

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: InicioCumpleScreen(
          repositorio: CumpleRepositorioHttp(cliente),
          empresaId: _empresa,
          empresaNombre: 'Grupo Industrial Demo',
          veProveedores: false,
          veClientes: true,
          alAbrirVigentes: () {},
          alAbrirInvitaciones: () {},
          alAbrirClientes: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cumple-aviso-conservacion')), findsNothing);
  });
}

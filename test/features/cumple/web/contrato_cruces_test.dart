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
import 'package:riseg_one/features/cumple/web/modelos/contrato.dart';
import 'package:riseg_one/features/cumple/web/modelos/documentos.dart';
import 'package:riseg_one/features/cumple/web/presentation/contrato_del_proveedor.dart';
import 'package:riseg_one/features/cumple/web/presentation/contrato_para_el_cliente.dart';
import 'package:riseg_one/features/cumple/web/presentation/este_mes_screen.dart';
import 'package:riseg_one/features/cumple/web/presentation/piezas_de_cumple.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// CU-8B · los cruces del contrato: lo que ve el cliente (pantalla B), la tolerancia de
/// personal, la lista de trabajadores que arma Cumple y los avisos del proveedor. Datos inventados.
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

http.Response _json(Object? cuerpo, [int estado = 200]) =>
    http.Response(jsonEncode(cuerpo), estado, headers: {'content-type': 'application/json'});

Map<String, Object?> _contratoDelCliente({String status = 'confirmado', int pct = 20, bool delCliente = false}) => {
  'linkId': _liga,
  'status': status,
  'readAt': '2027-01-04T09:00:00-06:00',
  'confirmedBy': 'proveedor',
  'reader': 'escaneo',
  'documentId': _documento,
  'supplierFileId': _archivo,
  'rows': status == 'por_confirmar'
      ? <Object>[]
      : [
          {
            'code': 'repse_folio',
            'says': 'Folio REPSE 48213',
            'against': 'Padrón de la STPS, hoy 6:05 · actividad: limpieza de inmuebles',
            'result': 'coincide',
            'label': 'Coincide',
            'hint': null,
          },
          {
            'code': 'approx_workers',
            'says': 'Aproximadamente 12 trabajadores',
            'against': 'Personal del servicio en enero: 15',
            'result': 'aviso',
            'label': '25 % más',
            'hint': 'Pide al proveedor un convenio o revisa la plantilla.',
          },
          {
            'code': 'valid_until',
            'says': 'Vale hasta 31 dic 2026',
            'against': 'Mes que se paga: enero 2027',
            'result': 'vencido',
            'label': 'Vencido',
            'hint': null,
          },
          {
            'code': 'purpose',
            'says': 'Objeto: limpieza de oficinas y áreas comunes',
            'against': 'Actividad del REPSE: servicios especializados de limpieza de inmuebles',
            'result': 'tu_decides',
            'label': 'Tú decides',
          },
        ],
  'overStaffPct': pct,
  'overStaffPctIsClient': delCliente,
};

Map<String, Object?> _lista({String status = 'por_confirmar', bool cambio = false, bool gente = true}) => {
  'period': '2026-12',
  'status': status,
  'confirmedAt': status == 'confirmada' ? '2027-01-03T10:00:00-06:00' : null,
  'workers': gente
      ? [
          {'name': 'Rosa Demo Uno', 'position': 'Limpieza'},
          {'name': 'Juan Demo Dos', 'position': 'Supervisor'},
        ]
      : <Object>[],
  'changedSinceConfirmation': cambio,
  'workersCount': gente ? 2 : 0,
};

void main() {
  final config = ApiConfig.resolve(raw: 'http://localhost:5199').when(ok: (c) => c, failure: (f) => throw StateError(f.message));
  final t0 = DateTime.utc(2027, 1, 4, 12);

  Future<CumpleRepositorioHttp> repo(http.Response Function(http.Request p) responder) async {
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
    return CumpleRepositorioHttp(ApiClientAutenticado(cliente: desnudo, gestor: gestor));
  }

  Future<void> pintar(WidgetTester tester, Widget Function(CumpleRepositorioHttp r) cuerpo, http.Response Function(http.Request p) responder) async {
    tester.view.physicalSize = const Size(1600, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = await repo(responder);
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(body: SingleChildScrollView(child: cuerpo(r))),
      ),
    );
    await tester.pumpAndSettle();
  }

  Color tintaDelChip(WidgetTester tester, Finder renglon) {
    final chip = find.descendant(of: renglon, matching: find.byType(ChipDelCruce));
    final icono = tester.widget<Icon>(find.descendant(of: chip, matching: find.byType(Icon)));
    return icono.color!;
  }

  test('lee los modelos nuevos y tolera lo que falte', () {
    final c = ContratoParaElCliente.deJson(_contratoDelCliente());
    expect((c.estado, c.renglones.length, c.tolerancia, c.toleranciaEsDelCliente, c.sePuedeVer), ('confirmado', 4, 20, false, true));
    expect(c.renglones[1].resultado, ResultadoDelCruce.aviso);
    expect(c.renglones[3].resultado, ResultadoDelCruce.tuDecides);
    final vacio = ContratoParaElCliente.deJson(const {});
    expect((vacio.estado, vacio.renglones.length, vacio.tolerancia, vacio.sePuedeVer), ('sin_contrato', 0, 20, false));
    expect(RenglonDelCruce.deJson(const {'result': 'por_vencer'}).etiqueta, 'Por vencer');

    final l = ListaDeTrabajadores.deJson(_lista(cambio: true));
    expect((l.estado, l.trabajadores.length, l.cuantos, l.cambioDespues, l.confirmada), ('por_confirmar', 2, 2, true, false));
    expect(ListaDeTrabajadores.deJson(_lista(status: 'sin_personal', gente: false)).sinPersonal, isTrue);

    final p = ParteDeDocumento.deJson(const {'code': 'lista', 'fromStaff': true, 'staffListStatus': 'confirmada'});
    expect((p.deLaPlantilla, p.estadoDeLaLista), (true, 'confirmada'));
    expect(ParteDeDocumento.deJson(const {'code': 'x'}).deLaPlantilla, isFalse);

    final avisos = ContratoDelServicio.deJson(const {
      'warnings': [
        {'code': 'contrato_vencido', 'text': 'Tu contrato venció el 31 dic 2026.'},
        'basura',
      ],
    }).avisos;
    expect((avisos.length, avisos.single.esVencido), (1, true));
  });

  testWidgets('el cliente ve el contrato cruzado con sus chips en verde, ámbar, rojo y gris', (tester) async {
    ArchivoParaAbrir? abierto;
    final pedidas = <String>[];
    await pintar(
      tester,
      (r) => ElContratoDelProveedor(repositorio: r, empresaId: _empresa, ligaId: _liga, abrir: (a) => abierto = a),
      (p) {
        pedidas.add(p.url.path);
        if (p.url.path.endsWith('/suppliers/$_liga/contract')) return _json(_contratoDelCliente());
        if (p.url.path.endsWith('/documents/$_documento/files/$_archivo/content')) {
          return http.Response.bytes(utf8.encode('%PDF-1.4'), 200, headers: {'content-type': 'application/pdf'});
        }
        return _json({}, 404);
      },
    );

    expect(find.text('El contrato'), findsOneWidget);
    expect(find.text('QUÉ DICE EL CONTRATO'), findsOneWidget);
    expect(find.text('Folio REPSE 48213'), findsOneWidget);
    expect(find.text('Personal del servicio en enero: 15'), findsOneWidget);
    expect(find.text('25 % más'), findsOneWidget);
    expect(find.text('Pide al proveedor un convenio o revisa la plantilla.'), findsOneWidget);

    Finder renglon(String c) => find.byKey(Key('cumple-el-contrato-$c'));
    expect(tintaDelChip(tester, renglon('repse_folio')), ColoresDeCumple.verde);
    expect(tintaDelChip(tester, renglon('approx_workers')), const Color(0xFF8A6100));
    expect(tintaDelChip(tester, renglon('valid_until')), const Color(0xFFB42318));
    expect(tintaDelChip(tester, renglon('purpose')), const Color(0xFF4B5563));

    expect(find.textContaining('Leído de un escaneo el 4/ene/2027 · confirmado por el proveedor'), findsOneWidget);
    expect(find.byKey(const Key('cumple-tolerancia-cambiar')), findsNothing, reason: 'sin permiso no se cambia');
    expect(find.textContaining('20 % (la de SEVENTRA)'), findsOneWidget);
    // Nunca montos.
    expect(find.textContaining(r'$'), findsNothing);

    await tester.tap(find.byKey(const Key('cumple-el-contrato-ver')));
    await tester.pumpAndSettle();
    expect(abierto, isNotNull);
    expect(pedidas.where((x) => x.endsWith('/files/$_archivo/content')), hasLength(1));
  });

  testWidgets('mientras el proveedor confirma no se enseña ningún cruce', (tester) async {
    await pintar(
      tester,
      (r) => ElContratoDelProveedor(repositorio: r, empresaId: _empresa, ligaId: _liga),
      (p) => p.url.path.endsWith('/contract') ? _json(_contratoDelCliente(status: 'por_confirmar')) : _json({}, 404),
    );
    expect(find.text('El proveedor está confirmando lo que leímos.'), findsOneWidget);
    expect(find.byType(ChipDelCruce), findsNothing);
    expect(find.byKey(const Key('cumple-el-contrato-pie')), findsNothing);
  });

  testWidgets('la tolerancia se cambia y se vuelve a la de SEVENTRA, en verde', (tester) async {
    final puestos = <Object?>[];
    var pct = 20;
    var delCliente = false;
    await pintar(
      tester,
      (r) => ElContratoDelProveedor(repositorio: r, empresaId: _empresa, ligaId: _liga, puedeCambiarTolerancia: true),
      (p) {
        if (p.url.path.endsWith('/settings/contract-tolerance') && p.method == 'PUT') {
          final v = (jsonDecode(p.body) as Map)['overStaffPct'];
          puestos.add(v);
          pct = v is int ? v : 20;
          delCliente = v != null;
          return http.Response('', 204);
        }
        if (p.url.path.endsWith('/contract')) return _json(_contratoDelCliente(pct: pct, delCliente: delCliente));
        return _json({}, 404);
      },
    );

    expect(find.byKey(const Key('cumple-tolerancia-seventra')), findsNothing);
    await tester.tap(find.byKey(const Key('cumple-tolerancia-cambiar')));
    await tester.pumpAndSettle();
    final guardar = find.byKey(const Key('cumple-tolerancia-guardar'));
    expect(Theme.of(tester.element(guardar)).colorScheme.primary, ColoresDeCumple.verde, reason: 'el diálogo es verde');

    await tester.enterText(find.descendant(of: find.byKey(const Key('cumple-tolerancia-campo')), matching: find.byType(EditableText)), '600');
    await tester.tap(guardar);
    await tester.pumpAndSettle();
    expect(find.text('Escribe un número, del cero al quinientos.'), findsOneWidget);
    expect(puestos, isEmpty);

    await tester.enterText(find.descendant(of: find.byKey(const Key('cumple-tolerancia-campo')), matching: find.byType(EditableText)), '30');
    await tester.tap(guardar);
    await tester.pumpAndSettle();
    expect(puestos, [30]);
    expect(find.textContaining('30 % (la tuya, para todos tus proveedores)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cumple-tolerancia-seventra')));
    await tester.pumpAndSettle();
    expect(puestos, [30, null]);
    expect(find.textContaining('20 % (la de SEVENTRA)'), findsOneWidget);
  });

  testWidgets('el cliente ve la lista de trabajadores: nombres y puestos, y si está confirmada', (tester) async {
    final periodos = <String?>[];
    await pintar(
      tester,
      (r) => ListaDeTrabajadoresDelProveedor(repositorio: r, empresaId: _empresa, ligaId: _liga, hoy: DateTime(2027, 1, 10)),
      (p) {
        if (p.url.path.endsWith('/suppliers/$_liga/staff-list')) {
          periodos.add(p.url.queryParameters['period']);
          return _json(p.url.queryParameters['period'] == '2026-12' ? _lista(status: 'confirmada') : _lista());
        }
        return _json({}, 404);
      },
    );
    expect(periodos, ['2026-12']);
    expect(find.text('Lista de trabajadores de diciembre de 2026'), findsOneWidget);
    expect(find.text('Rosa Demo Uno'), findsOneWidget);
    expect(find.text('Supervisor'), findsOneWidget);
    expect(find.text('Confirmada por el proveedor el 3/ene/2027'), findsOneWidget);
    expect(find.text('2 personas'), findsOneWidget);

    await tester.tap(find.byTooltip('Mes anterior'));
    await tester.pumpAndSettle();
    expect(periodos.last, '2026-11');
    expect(find.text('El proveedor no la ha confirmado'), findsOneWidget);
  });

  group('«Este mes» del proveedor', () {
    Map<String, Object?> mes({String? estadoDeLaLista}) => {
      'period': '2026-12',
      'clients': [
        {
          'linkId': _liga,
          'clientName': 'Corporativo Ejemplo',
          'supplierCanAct': true,
          'ready': 0,
          'total': 1,
          'items': [
            {
              'code': 'lista_trabajadores_servicio',
              'name': 'Lista de trabajadores del servicio',
              'level': 'servicio',
              'requestedBy': 'ley',
              'blocksPayment': false,
              'status': 'falta',
              'missingPieces': ['lista'],
              'whatToUpload': 'La lista del personal que prestó el servicio.',
              'whereToGet': '',
              'pieces': [
                {
                  'code': 'lista',
                  'name': 'Lista de trabajadores',
                  'required': true,
                  'fileKinds': ['pdf', 'xlsx'],
                  'accepted': false,
                  'files': <Object>[],
                  'fromStaff': true,
                  'staffListStatus': estadoDeLaLista ?? 'por_confirmar',
                },
              ],
            },
          ],
        },
      ],
      'unplaced': <Object>[],
    };

    Future<void> pintarMes(WidgetTester tester, http.Response Function(http.Request p) responder) async {
      tester.view.physicalSize = const Size(1600, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final r = await repo(responder);
      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: EsteMesScreen(repositorio: r, empresaId: _empresa, hoy: DateTime(2027, 1, 10)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lista de trabajadores del servicio'));
      await tester.pumpAndSettle();
    }

    testWidgets('ya no pide subir: enseña la lista y la confirma', (tester) async {
      final confirmados = <Object?>[];
      var meses = 0;
      var confirmada = false;
      await pintarMes(tester, (p) {
        if (p.url.path.endsWith('/cumple/month')) {
          // Sólo el mes elegido; la tira también lee los meses de antes.
          if (p.url.queryParameters['period'] == '2026-12') meses++;
          return _json(mes(estadoDeLaLista: confirmada ? 'confirmada' : null));
        }
        if (p.url.path.endsWith('/clients/$_liga/staff-list/confirm') && p.method == 'POST') {
          confirmados.add(jsonDecode(p.body));
          confirmada = true;
          return _json(_lista(status: 'confirmada'));
        }
        if (p.url.path.endsWith('/clients/$_liga/staff-list')) {
          expect(p.url.queryParameters['period'], '2026-12');
          return _json(confirmada ? _lista(status: 'confirmada') : _lista());
        }
        return _json({}, 404);
      });

      expect(find.textContaining('Ya no hace falta subirla'), findsOneWidget);
      expect(find.text('Rosa Demo Uno'), findsOneWidget);
      expect(find.text('Subir aquí'), findsNothing);
      expect(find.byKey(const Key('cumple-subir-lista-lista')), findsOneWidget, reason: 'subir sigue permitido');

      final boton = find.byKey(const Key('cumple-lista-confirmar'));
      expect(find.descendant(of: boton, matching: find.text('Confirmar la lista de diciembre de 2026')), findsOneWidget);
      expect(Theme.of(tester.element(boton)).colorScheme.primary, ColoresDeCumple.verde);
      await tester.tap(boton);
      await tester.pumpAndSettle();
      expect(confirmados, [
        {'period': '2026-12'},
      ]);
      expect(meses, 2, reason: 'el mes se vuelve a leer');
      expect(find.byKey(const Key('cumple-lista-confirmar')), findsNothing);
      expect(find.textContaining('Confirmaste la lista de diciembre de 2026 el 3/ene/2027'), findsOneWidget);
    });

    testWidgets('si el personal cambió, pide confirmarla de nuevo', (tester) async {
      final respuesta = _lista(status: 'confirmada', cambio: true);
      await pintarMes(tester, (p) {
        if (p.url.path.endsWith('/cumple/month')) return _json(mes(estadoDeLaLista: 'por_confirmar'));
        if (p.url.path.endsWith('/staff-list')) return _json(respuesta);
        return _json({}, 404);
      });
      expect(find.text('Tu personal cambió: confírmala de nuevo.'), findsOneWidget);
      expect(find.byKey(const Key('cumple-lista-confirmar')), findsOneWidget);
    });

    testWidgets('sin personal: «Agrega a tu personal» y no hay nada que confirmar', (tester) async {
      await pintarMes(tester, (p) {
        if (p.url.path.endsWith('/cumple/month')) return _json(mes());
        if (p.url.path.endsWith('/staff-list')) return _json(_lista(status: 'sin_personal', gente: false));
        return _json({}, 404);
      });
      expect(find.textContaining('Agrega a tu personal en «Personal del servicio»'), findsOneWidget);
      expect(find.byKey(const Key('cumple-lista-confirmar')), findsNothing);
    });
  });

  testWidgets('el proveedor ve arriba los avisos de los cruces de su contrato', (tester) async {
    await pintar(
      tester,
      (r) => SizedBox(height: 1800, child: RevisaTuContrato(repositorio: r, empresaId: _empresa, ligaId: _liga)),
      (p) {
        if (p.url.path.endsWith('/clients/$_liga/contract')) {
          return _json({
            'linkId': _liga,
            'clientName': 'Corporativo Ejemplo',
            'serviceName': 'Limpieza de oficinas',
            'status': 'confirmado',
            'pages': <Object>[],
            'fields': <Object>[],
            'warnings': [
              {'code': 'contrato_mas_personal', 'text': 'Tienes 15 personas y el contrato dice 12: sube un convenio.'},
              {'code': 'contrato_sin_firmas', 'text': 'Dijiste que no está firmado: sube el contrato con las firmas.'},
            ],
          });
        }
        return _json({}, 404);
      },
    );
    expect(find.byKey(const Key('cumple-contrato-avisos')), findsOneWidget);
    expect(find.byKey(const Key('cumple-contrato-aviso-contrato_mas_personal')), findsOneWidget);
    expect(find.text('Dijiste que no está firmado: sube el contrato con las firmas.'), findsOneWidget);
    expect(find.textContaining('No detienen el pago'), findsOneWidget);
  });
}

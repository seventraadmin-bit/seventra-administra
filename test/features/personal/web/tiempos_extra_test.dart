// PERSONAL 7C — tiempos extra: la lista, registrar en dos pasos, el detalle, corregir, cancelar
// y las faltas cubiertas en el expediente.
//
// Lo que defienden: que el servicio NUNCA venga elegido, que cambiar el origen limpie lo que
// ya no aplica, que alguien de fuera mande sólo su nombre, que el paso 2 sume el total y diga
// qué movimientos se van a crear, que un rechazo del motor se pinte en su campo, que corregir
// y cancelar pidan el motivo, y que cada botón aparezca sólo con su permiso.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/finanzas/web/modelos/pago.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/presentation/expediente_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/piezas_de_tiempo_extra.dart';
import 'package:riseg_one/features/personal/web/presentation/tiempo_extra_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/tiempos_extra_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'personal_de_prueba.dart';

const _todo = (registrar: true, corregir: true, cancelar: true);

const _eduardoId = 'emp-31';

Map<String, dynamic> _plazaNorte() => {
  'id': 'srv-plaza',
  'name': 'Plaza Norte',
  'clientName': 'Grupo Norte',
  'municipality': 'Monterrey',
  'state': 'N.L.',
};

Map<String, dynamic> _tiempoExtraEnJson({
  String id = 'tex-16',
  String folio = 'TEX-000016',
  String estado = 'registrado',
  Map<String, dynamic>? cancelacion,
}) => {
  'id': id,
  'code': folio,
  'occurredOn': '2026-12-17',
  'service': _plazaNorte(),
  'origin': 'ausencia',
  'absent': {'employeeId': carlosId, 'number': 17, 'fullName': 'Carlos Fernando Ríos Lugo'},
  'absenceReason': 'problemas_medicos',
  'vacancy': null,
  'originNote': null,
  'covering': {'employeeId': _eduardoId, 'number': 31, 'fullName': 'Eduardo Morales Paz'},
  'coveringIsExternal': false,
  'shift': {'id': 'turno-12', 'name': '12 × 12 nocturno'},
  'totalMinor': 115000,
  'currency': 'MXN',
  'status': estado,
  'version': 3,
  'notes': null,
  'cancellation': cancelacion,
  'pay': {
    'outflowId': 'egr-231',
    'code': 'EGR-000231',
    'form': 'efectivo',
    'account': {'id': 'caja-1', 'name': 'Caja chica Matriz'},
    'card': null,
    'amountMinor': 90000,
  },
  'costs': [
    {
      'id': 'c1',
      'concept': 'Traslado',
      'amountMinor': 15000,
      'form': 'efectivo',
      'account': {'id': 'caja-1', 'name': 'Caja chica Matriz'},
      'card': null,
      'outflowId': 'egr-232',
      'outflowCode': 'EGR-000232',
    },
    {
      'id': 'c2',
      'concept': 'Recarga telefónica',
      'amountMinor': 10000,
      'form': 'tarjeta',
      'account': null,
      'card': {'id': 'tar-1', 'name': 'BBVA Oro Empresarial'},
      'outflowId': null,
      'outflowCode': null,
    },
  ],
  'createdByName': 'Laura Gómez',
  'createdAt': '2026-12-17T20:15:00Z',
};

Map<String, dynamic> _opcionesEnJson({required bool conVacantes}) => {
  'services': [
    _plazaNorte(),
    {'id': 'srv-hosp', 'name': 'Hospital San Rafael', 'clientName': 'Grupo San Rafael'},
  ],
  'shifts': [
    {'id': 'turno-12', 'name': '12 × 12 nocturno'},
    {'id': 'turno-24', 'name': '24 × 24'},
  ],
  'employees': [
    {'id': carlosId, 'number': 17, 'fullName': 'Carlos Fernando Ríos Lugo', 'serviceName': 'Plaza Norte'},
    {'id': _eduardoId, 'number': 31, 'fullName': 'Eduardo Morales Paz', 'serviceName': 'Torre Ámbar'},
  ],
  'vacancies': [
    if (conVacantes)
      {
        'lineId': 'lin-1',
        'positionName': 'Guardia',
        'shiftModalityId': 'turno-24',
        'shiftName': '24 × 24',
        'since': '2026-12-01',
        'missing': 1,
      },
  ],
  'accounts': [
    {
      'id': 'caja-1',
      'version': 1,
      'kind': 'efectivo',
      'name': 'Caja chica Matriz',
      'currency': 'MXN',
      'status': 'activa',
      'balanceMinor': 250000,
    },
    {
      'id': 'ban-1',
      'version': 1,
      'kind': 'banco',
      'name': 'Banorte Operaciones',
      'currency': 'MXN',
      'status': 'activa',
      'balanceMinor': 5000000,
    },
  ],
  'cards': [
    {
      'id': 'tar-1',
      'name': 'BBVA Oro Empresarial',
      'lastFour': '4821',
      'currency': 'MXN',
      'availableMinor': 2000000,
      'openingOn': '2026-01-01',
    },
  ],
};

/// Lo que responde el motor al registrar; nulo: lo registra.
http.Response? _alRegistrar;

http.Response? _respuestaDe7C(http.Request p) {
  final ruta = p.url.path;
  final q = p.url.queryParameters;

  if (!ruta.contains('/overtime')) return null;

  if (p.method == 'GET' && ruta.endsWith('/overtime/options')) {
    return enJson(_opcionesEnJson(conVacantes: q['serviceId'] != null));
  }
  if (p.method == 'GET' && ruta.endsWith('/overtime/summary')) {
    return enJson({
      'count': 6,
      'totalMinor': 640000,
      'currency': 'MXN',
      'servicesCovered': 4,
      'absencesCovered': 3,
      'byOrigin': {'ausencia': 3, 'vacante': 2, 'otro': 1},
      'topService': {'name': 'Plaza Norte', 'count': 2},
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/overtime')) {
    final cancelados = q['status'] == 'cancelado';

    return enJson({
      'items': [
        if (cancelados)
          _tiempoExtraEnJson(
            id: 'tex-12',
            folio: 'TEX-000012',
            estado: 'cancelado',
            cancelacion: {'at': '2026-12-12T18:00:00Z', 'reason': 'Se capturó dos veces'},
          )
        else
          _tiempoExtraEnJson(),
      ],
      'nextCursor': null,
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/overtime/tex-16/history')) {
    return enJson([
      {
        'kind': 'registrado',
        'occurredAt': '2026-12-17T20:15:00Z',
        'identityName': 'Laura Gómez',
        'reason': null,
        'changes': null,
      },
      {
        'kind': 'corregido',
        'occurredAt': '2026-12-17T21:40:00Z',
        'identityName': 'Laura Gómez',
        'reason': 'Llegó antes',
        'changes': [
          {'field': 'Pago', 'before': '\$800.00', 'after': '\$850.00'},
        ],
      },
    ]);
  }
  if (p.method == 'GET' && ruta.endsWith('/overtime/tex-16')) return enJson(_tiempoExtraEnJson());
  if (p.method == 'POST' && ruta.endsWith('/overtime')) {
    return _alRegistrar ?? enJson(_tiempoExtraEnJson(), 201);
  }
  if (p.method == 'POST' && ruta.endsWith('/overtime/tex-16/correct')) {
    return enJson(_tiempoExtraEnJson());
  }
  if (p.method == 'POST' && ruta.endsWith('/overtime/tex-16/cancel')) {
    return enJson(
      _tiempoExtraEnJson(
        estado: 'cancelado',
        cancelacion: {'at': '2026-12-18T10:00:00Z', 'reason': 'No se cubrió'},
      ),
    );
  }

  return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
}

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    _alRegistrar = null;
  });

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Future<void> montar(WidgetTester tester, Widget Function(PersonalRepositorioHttp r) pantalla) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = PersonalRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return _respuestaDe7C(p) ?? respuestaDePersonal(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: pantalla(repositorio),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget lista(PersonalRepositorioHttp r, {PermisosDeTiempoExtra permisos = _todo}) =>
      TiemposExtraWebScreen(
        repositorio: r.tiemposExtra,
        empresaId: empresaDePrueba,
        permisos: permisos,
        guardia: GuardiaDeSalida(),
        alAbrir: (id) => abiertos.add('abrir $id'),
      );

  Widget detalle(PersonalRepositorioHttp r, {PermisosDeTiempoExtra permisos = _todo}) =>
      TiempoExtraWebScreen(
        repositorio: r.tiemposExtra,
        empresaId: empresaDePrueba,
        tiempoExtraId: 'tex-16',
        permisos: permisos,
        guardia: GuardiaDeSalida(),
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        alAbrirEgreso: (id) => abiertos.add('egreso $id'),
      );

  Future<void> elegir<T>(WidgetTester tester, String llave, T valor) async {
    tester.widget<RisegSelect<T>>(find.byKey(Key(llave))).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Future<void> llenarLaCobertura(WidgetTester tester) async {
    await elegir(tester, 'tiempo-extra-servicio', 'srv-plaza');
    await tocar(tester, 'tiempo-extra-origen-ausencia');
    await elegir(tester, 'tiempo-extra-ausente', carlosId);
    await tocar(tester, 'tiempo-extra-motivo-problemas_medicos');
    await elegir(tester, 'tiempo-extra-turno', 'turno-12');
    await elegir(tester, 'tiempo-extra-cubre', _eduardoId);
  }

  Future<void> llenarElPago(WidgetTester tester, {String importe = '900'}) async {
    await escribirEnClave(tester, const Key('tiempo-extra-pago'), importe);
    await elegir(tester, 'tiempo-extra-forma', FormaDePago.efectivo);
    await elegir(tester, 'tiempo-extra-de-donde', 'caja-1');
  }

  Future<void> agregarCosto(
    WidgetTester tester,
    String sugerencia,
    String importe,
    FormaDePago forma,
    String deDonde,
  ) async {
    await tocar(tester, 'tiempo-extra-sugerencia-$sugerencia');
    await escribirEnClave(tester, const Key('costo-importe'), importe);
    await elegir(tester, 'costo-forma', forma);
    await elegir(tester, 'costo-de-donde', deDonde);
    await tocar(tester, 'costo-guardar');
  }

  // =========================================================================
  group('la lista', () {
    testWidgets('el resumen, la tabla y los cancelados en su pestaña', (tester) async {
      await montar(tester, lista);

      expect(find.text('Coberturas'), findsOneWidget);
      expect(find.text('3 por faltas, 2 por vacantes y 1 por otro motivo'), findsOneWidget);
      expect(find.text('Plaza Norte es el que más pidió: 2'), findsOneWidget);
      expect(find.text('TEX-000016'), findsOneWidget);
      expect(find.text(r'$1,150.00'), findsOneWidget);
      expect(find.text('Empleado · No. 31'), findsOneWidget);
      expect(find.text('Cancelados · 1'), findsOneWidget);
      expect(find.byKey(const Key('tiempos-extra-registrar')), findsOneWidget);

      await tocar(tester, 'tiempos-extra-cancelado');
      expect(find.text('TEX-000012'), findsOneWidget);
      expect(find.text('TEX-000016'), findsNothing);

      await tester.tap(find.text('TEX-000012'));
      await tester.pumpAndSettle();
      expect(abiertos, ['abrir tex-12']);
    });

    testWidgets('sin permiso de registrar no hay botón', (tester) async {
      await montar(tester, (r) => lista(r, permisos: sinPermisosDeTiempoExtra));

      expect(find.text('TEX-000016'), findsOneWidget);
      expect(find.byKey(const Key('tiempos-extra-registrar')), findsNothing);
    });
  });

  // =========================================================================
  group('registrar', () {
    testWidgets('el servicio nunca viene elegido y sin él no se avanza', (tester) async {
      await montar(tester, lista);
      await tocar(tester, 'tiempos-extra-registrar');

      expect(tester.widget<RisegSelect<String>>(find.byKey(const Key('tiempo-extra-servicio'))).value, isNull);
      expect(find.text('Siempre lo eliges tú, aunque la persona tenga un solo servicio.'), findsOneWidget);

      await tocar(tester, 'tiempo-extra-siguiente');
      expect(find.text('Elige el servicio que se cubrió.'), findsOneWidget);
      expect(find.text('Elige por qué hizo falta.'), findsOneWidget);
      expect(find.text('¿Qué turno se cubrió?'), findsOneWidget);
      expect(con('POST', '/overtime'), isEmpty);
    });

    testWidgets('cambiar el origen limpia lo que ya no aplica', (tester) async {
      await montar(tester, lista);
      await tocar(tester, 'tiempos-extra-registrar');

      await elegir(tester, 'tiempo-extra-servicio', 'srv-plaza');
      await tocar(tester, 'tiempo-extra-origen-ausencia');
      await elegir(tester, 'tiempo-extra-ausente', carlosId);
      expect(find.textContaining('La falta queda anotada en el expediente de Carlos Fernando'), findsOneWidget);

      await tocar(tester, 'tiempo-extra-origen-vacante');
      expect(find.byKey(const Key('tiempo-extra-ausente')), findsNothing);
      expect(find.text('La vacante sigue abierta'), findsOneWidget);

      // AL ELEGIR LA VACANTE SE LLENA EL TURNO.
      await elegir(tester, 'tiempo-extra-vacante', 'lin-1');
      expect(tester.widget<RisegSelect<String>>(find.byKey(const Key('tiempo-extra-turno'))).value, 'turno-24');

      await tocar(tester, 'tiempo-extra-origen-ausencia');
      expect(tester.widget<RisegSelect<String>>(find.byKey(const Key('tiempo-extra-ausente'))).value, isNull);
      expect(find.textContaining('La falta queda anotada'), findsNothing);
    });

    testWidgets('quien faltó no puede cubrir', (tester) async {
      await montar(tester, lista);
      await tocar(tester, 'tiempos-extra-registrar');
      await llenarLaCobertura(tester);
      await elegir(tester, 'tiempo-extra-cubre', carlosId);

      expect(find.text('Quien faltó no puede ser quien cubre.'), findsOneWidget);
      await tocar(tester, 'tiempo-extra-siguiente');
      expect(find.text('¿Qué turno se cubrió?'), findsOneWidget);
    });

    testWidgets('el paso 2 suma el total, dice qué movimientos se crean y lo manda', (tester) async {
      await montar(tester, lista);
      await tocar(tester, 'tiempos-extra-registrar');
      await llenarLaCobertura(tester);
      await tocar(tester, 'tiempo-extra-siguiente');

      expect(find.text('¿Cuánto y cómo se pagó?'), findsOneWidget);
      expect(find.text('Eduardo Morales cubrió a Carlos Fernando en Plaza Norte'), findsOneWidget);

      await llenarElPago(tester);
      await agregarCosto(tester, 'Traslado', '150', FormaDePago.efectivo, 'caja-1');
      await agregarCosto(tester, 'Recarga telefónica', '100', FormaDePago.tarjeta, 'tar-1');

      expect(find.text(r'$900.00 del turno + $250.00 de costos'), findsOneWidget);
      expect(find.text('SE CREAN 3 MOVIMIENTOS, CADA UNO POR SU LADO'), findsOneWidget);
      expect(find.text('Egreso · el pago'), findsOneWidget);
      expect(find.text('Egreso · costo: Traslado'), findsOneWidget);
      expect(find.text('Cargo a tarjeta · costo: Recarga telefónica'), findsOneWidget);

      await tocar(tester, 'tiempo-extra-guardar');

      final mandado = cuerpo(con('POST', '/overtime').single);
      expect(mandado['serviceId'], 'srv-plaza');
      expect(mandado['origin'], 'ausencia');
      expect(mandado['absentEmployeeId'], carlosId);
      expect(mandado['absenceReason'], 'problemas_medicos');
      expect(mandado['coveringEmployeeId'], _eduardoId);
      expect(mandado.containsKey('externalName'), isFalse);
      expect(mandado.containsKey('vacancyLineId'), isFalse);
      expect(mandado['shiftModalityId'], 'turno-12');
      expect(mandado['pay'], {'amountMinor': 90000, 'form': 'efectivo', 'accountId': 'caja-1'});
      expect(mandado['costs'], [
        {'concept': 'Traslado', 'amountMinor': 15000, 'form': 'efectivo', 'accountId': 'caja-1'},
        {'concept': 'Recarga telefónica', 'amountMinor': 10000, 'form': 'tarjeta', 'cardId': 'tar-1'},
      ]);
      expect(abiertos, ['abrir tex-16']);
    });

    testWidgets('alguien de fuera manda sólo su nombre', (tester) async {
      await montar(tester, lista);
      await tocar(tester, 'tiempos-extra-registrar');
      await llenarLaCobertura(tester);
      await tocar(tester, 'tiempo-extra-de-fuera');

      expect(find.byKey(const Key('tiempo-extra-cubre')), findsNothing);
      await tocar(tester, 'tiempo-extra-siguiente');
      expect(find.text('Escribe el nombre de quien cubrió.'), findsOneWidget);

      await escribirEnClave(tester, const Key('tiempo-extra-externo'), 'Ramiro Salinas');
      await tocar(tester, 'tiempo-extra-siguiente');
      await llenarElPago(tester);
      await tocar(tester, 'tiempo-extra-guardar');

      final mandado = cuerpo(con('POST', '/overtime').single);
      expect(mandado['externalName'], 'Ramiro Salinas');
      expect(mandado.containsKey('coveringEmployeeId'), isFalse);
      expect(mandado['costs'], isEmpty);
    });

    testWidgets('si la caja no alcanza dice cuánto falta y no se manda', (tester) async {
      await montar(tester, lista);
      await tocar(tester, 'tiempos-extra-registrar');
      await llenarLaCobertura(tester);
      await tocar(tester, 'tiempo-extra-siguiente');
      await llenarElPago(tester, importe: '3000');

      expect(find.text(r'Caja chica Matriz tiene $2,500.00: faltan $500.00.'), findsOneWidget);
      await tocar(tester, 'tiempo-extra-guardar');
      expect(con('POST', '/overtime'), isEmpty);
    });

    testWidgets('el rechazo del motor se pinta en su campo y no cierra', (tester) async {
      _alRegistrar = enJson({
        'code': 'saldo_insuficiente',
        'message': r'Caja chica Matriz ya no alcanza: faltan $120.00.',
        'field': 'pay.amountMinor',
      }, 422);

      await montar(tester, lista);
      await tocar(tester, 'tiempos-extra-registrar');
      await llenarLaCobertura(tester);
      await tocar(tester, 'tiempo-extra-siguiente');
      await llenarElPago(tester);
      await tocar(tester, 'tiempo-extra-guardar');

      expect(con('POST', '/overtime'), hasLength(1));
      expect(find.text(r'Caja chica Matriz ya no alcanza: faltan $120.00.'), findsOneWidget);
      expect(find.text('¿Cuánto y cómo se pagó?'), findsOneWidget);
      expect(abiertos, isEmpty);
    });

    testWidgets('si el motor rechaza un campo de la cobertura, vuelve al paso 1', (tester) async {
      _alRegistrar = enJson({
        'code': 'misma_persona',
        'message': 'Esa persona tiene otro tiempo extra ese día.',
        'field': 'coveringEmployeeId',
      }, 422);

      await montar(tester, lista);
      await tocar(tester, 'tiempos-extra-registrar');
      await llenarLaCobertura(tester);
      await tocar(tester, 'tiempo-extra-siguiente');
      await llenarElPago(tester);
      await tocar(tester, 'tiempo-extra-guardar');

      expect(find.text('¿Qué turno se cubrió?'), findsOneWidget);
      expect(find.text('Esa persona tiene otro tiempo extra ese día.'), findsOneWidget);
    });
  });

  // =========================================================================
  group('el detalle', () {
    testWidgets('la cobertura, el dinero con sus egresos y el historial', (tester) async {
      await montar(tester, detalle);

      expect(find.text('TEX-000016'), findsOneWidget);
      expect(find.text('Plaza Norte · 12 × 12 nocturno · registrado por Laura Gómez'), findsOneWidget);
      expect(find.text('La cobertura'), findsOneWidget);
      expect(find.text('Faltó · problemas médicos'), findsOneWidget);
      expect(find.text('Eduardo Morales Paz'), findsOneWidget);
      expect(find.text('Pago del turno'), findsOneWidget);
      expect(find.text('Costo: Traslado'), findsOneWidget);
      expect(find.text('Tarjeta · BBVA Oro Empresarial'), findsOneWidget);
      expect(find.text('Cargo en tarjeta'), findsOneWidget);
      expect(find.text('Estos movimientos sólo se corrigen o cancelan desde aquí.'), findsOneWidget);
      expect(find.text('Registrado por Laura Gómez'), findsOneWidget);
      // Del más reciente al primero, aunque el motor los dé en el orden en que pasaron.
      expect(
        tester.getTopLeft(find.text('Corregido por Laura Gómez')).dy,
        lessThan(tester.getTopLeft(find.text('Registrado por Laura Gómez')).dy),
      );

      await tocar(tester, 'tiempo-extra-egreso-egr-231');
      expect(abiertos, ['egreso egr-231']);
    });

    testWidgets('sin permisos no se corrige ni se cancela', (tester) async {
      await montar(tester, (r) => detalle(r, permisos: sinPermisosDeTiempoExtra));

      expect(find.byKey(const Key('tiempo-extra-corregir')), findsNothing);
      expect(find.byKey(const Key('tiempo-extra-cancelar')), findsNothing);
    });

    testWidgets('corregir pide el motivo y manda la versión', (tester) async {
      await montar(tester, detalle);
      await tocar(tester, 'tiempo-extra-corregir');

      expect(find.text('Corregir el tiempo extra'), findsOneWidget);
      // NADA VIENE VACÍO: el servicio es el que tenía.
      expect(tester.widget<RisegSelect<String>>(find.byKey(const Key('tiempo-extra-servicio'))).value, 'srv-plaza');

      await escribirEnClave(tester, const Key('tiempo-extra-pago'), '1000');
      expect(find.textContaining(r'$900.00 → $1,000.00'), findsOneWidget);
      expect(find.text('Se corrige el mismo egreso EGR-000231. No se duplica.'), findsOneWidget);

      await tocar(tester, 'tiempo-extra-guardar');
      expect(
        find.text('Escribe por qué lo corriges. Queda en el historial con lo de antes y lo de después.'),
        findsOneWidget,
      );
      expect(con('POST', '/correct'), isEmpty);

      await escribirEnClave(tester, const Key('tiempo-extra-motivo'), 'Se pagó de más');
      await tocar(tester, 'tiempo-extra-guardar');

      final mandado = cuerpo(con('POST', '/overtime/tex-16/correct').single);
      expect(mandado['version'], 3);
      expect(mandado['reason'], 'Se pagó de más');
      expect((mandado['pay'] as Map)['amountMinor'], 100000);
      expect((mandado['costs'] as List).map((c) => (c as Map)['id']), ['c1', 'c2']);
    });

    testWidgets('cancelar pide el motivo y dice qué se deshace', (tester) async {
      await montar(tester, detalle);
      await tocar(tester, 'tiempo-extra-cancelar');

      expect(find.text('Cancela la cobertura y todo su dinero'), findsOneWidget);
      expect(find.text('La falta de Carlos Fernando se quita'), findsOneWidget);
      expect(find.text('Se revierte'), findsOneWidget);
      expect(find.text('Se cancela'), findsNWidgets(2));

      await tocar(tester, 'cancelar-tiempo-extra-guardar');
      expect(find.text('El motivo es obligatorio para cancelar.'), findsOneWidget);
      expect(con('POST', '/cancel'), isEmpty);

      await escribirEnClave(tester, const Key('cancelar-tiempo-extra-motivo'), 'No se cubrió');
      await tocar(tester, 'cancelar-tiempo-extra-guardar');

      expect(cuerpo(con('POST', '/overtime/tex-16/cancel').single), {
        'version': 3,
        'reason': 'No se cubrió',
      });
      expect(find.byKey(const Key('tiempo-extra-cancelado')), findsOneWidget);
      expect(find.byKey(const Key('tiempo-extra-corregir')), findsNothing);
    });
  });

  // =========================================================================
  group('el expediente', () {
    testWidgets('las faltas cubiertas, en su tarjeta y en el historial', (tester) async {
      await montar(
        tester,
        (r) => ExpedienteWebScreen(
          repositorio: r,
          empresaId: empresaDePrueba,
          empleadoId: carlosId,
          permisos: (protegidos: false, sueldo: false),
          volverA: 'Empleados',
          alVolver: () {},
          alConocerElNombre: (_, _) {},
          alAbrirTiempoExtra: (id) => abiertos.add('tiempo extra $id'),
        ),
      );

      final pedido = con('GET', '/overtime').single;
      expect(pedido.url.queryParameters['absentEmployeeId'], carlosId);
      expect(pedido.url.queryParameters['status'], 'registrado');

      expect(find.text('Faltas cubiertas'), findsOneWidget);
      expect(find.text('Lo cubrió Eduardo Morales Paz en Plaza Norte'), findsOneWidget);
      expect(find.byKey(const Key('falta-tex-16')), findsOneWidget);
      expect(find.text('Problemas médicos · cubierto con TEX-000016'), findsOneWidget);

      await tocar(tester, 'expediente-falta-tex-16');
      expect(abiertos, ['tiempo extra tex-16']);
    });
  });
}

// LO QUE COMPARTEN LAS PRUEBAS DE «CÓMO SE COBRA» (Cobranza F1): un servidor de mentira, una
// forma de cobro completa y cómo llenar el cuadro. No es una prueba.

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
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/comercial/web/modelos/cobro.dart';
import 'package:riseg_one/features/comercial/web/presentation/captura_del_cobro.dart';
import 'package:riseg_one/features/comercial/web/presentation/dialogo_de_cobro.dart';
import 'package:riseg_one/features/comercial/web/presentation/paso_de_cobro_en_frase.dart';

class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async => guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

const empresaDePrueba = '0193f0a0-0000-7000-8000-0000000000e1';

/// Un cliente con sesión abierta cuyas peticiones contesta [responder].
Future<ApiClientAutenticado> apiDePrueba(
  http.Response Function(http.Request p) responder,
) async {
  final ahora = DateTime.utc(2026, 12, 15, 18);
  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  final desnudo = ApiClient(
    config: config,
    cliente: MockClient(
      (p) async => p.url.path.endsWith('/auth/login')
          ? enJson({
              'accessToken': 'at_1',
              'accessExpiresAt': ahora.add(const Duration(minutes: 30)).toIso8601String(),
              'refreshToken': 'rt_1',
              'refreshExpiresAt': ahora.add(const Duration(days: 7)).toIso8601String(),
              'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Torres',
              'email': 'ana@seventra.mx',
            })
          : responder(p),
    ),
    logger: AppLogger.console(),
  );

  final gestor = GestorDeSesion(
    api: AuthApi(desnudo),
    almacen: _Almacen(),
    logger: AppLogger.console(),
    ahora: () => ahora,
  );

  addTearDown(gestor.dispose);
  await gestor.iniciarSesion(email: 'ana@seventra.mx', password: 'x');

  return ApiClientAutenticado(cliente: desnudo, gestor: gestor);
}

http.Response enJson(Object? cuerpo, [int estado = 200]) => http.Response(
  jsonEncode(cuerpo),
  estado,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> etapaEnJson(
  String sistema, {
  int dia = 1,
  String mes = 'mes_siguiente',
}) => {
  'systemKind': sistema,
  'name': null,
  'ruleKind': 'dia_fijo_del_mes',
  'monthRelative': mes,
  'dayOfMonth': dia,
  'weekOrdinal': null,
  'weekday': null,
  'offsetDays': null,
  'reference': null,
  'referencesPeriodClose': false,
  'label': sistema == pasoDeEmision ? 'Se emite' : 'Se espera el pago',
  'headline': 'El día $dia',
  'detail': 'Del mes siguiente',
};

/// Una forma de cobro guardada: recibo, mes completo, se emite el 1 y se paga el 10.
Map<String, dynamic> vigenciaEnJson({
  String id = 'v1',
  String estado = 'vigente',
  String desde = '2026-01-01',
  String? hasta,
  Map<String, Object?> cambios = const {},
}) => {
  'id': id,
  'state': estado,
  'startsOn': desde,
  'endsOn': hasta,
  'endedByNext': false,
  'documentType': 'recibo_de_pago',
  'periodStartDay': 1,
  'periodLabel': 'Mes completo',
  'summary': 'Recibo, mes completo',
  'grouping': 'por_servicio',
  'paymentMethod': 'no_aplica',
  'requiresComplement': false,
  'fiscalEntity': null,
  'invoice': null,
  'clientPortal': null,
  'bankAccount': null,
  'notes': null,
  'cancelledReason': null,
  'version': 3,
  'stages': [etapaEnJson(pasoDeEmision), etapaEnJson(pasoDePago, dia: 10)],
  'emails': const <String>[],
  'discounts': const <Object>[],
  ...cambios,
};

/// La misma, con factura PPD a una razón social con todo lo que pide el portal.
Map<String, dynamic> facturaEnJson({String? codigoPostal = '50000'}) => vigenciaEnJson(
  cambios: {
    'documentType': DocumentoDeCobro.factura.codigo,
    'paymentMethod': MetodoDePago.ppd.codigo,
    'requiresComplement': true,
    'fiscalEntity': {'id': 'r1', 'name': 'Empresa de ejemplo', 'archived': false},
    'invoice': {
      'cfdiUse': {'code': 'G03', 'name': 'Gastos en general'},
      'taxId': 'EEJ010101AB1',
      'fiscalRegime': {'code': '601', 'name': 'General de Ley Personas Morales'},
      'postalCode': codigoPostal,
    },
  },
);

Map<String, dynamic> configuracionEnJson([List<Map<String, dynamic>> vigencias = const []]) => {
  'serviceStartedOn': '2026-01-01',
  'currentTermId': vigencias.isEmpty ? null : vigencias.first['id'],
  'nextPayment': vigencias.isEmpty
      ? null
      : {'date': '2027-01-10', 'notice': 'Domingo'},
  'terms': vigencias,
};

Map<String, dynamic> periodosEnJson() => {
  'stages': [etapaEnJson(pasoDeEmision), etapaEnJson(pasoDePago, dia: 10)],
  'periods': [
    {
      'startsOn': '2026-12-01',
      'endsOn': '2026-12-31',
      'stages': [
        {'date': '2027-01-01', 'notice': 'Festivo · Año Nuevo'},
        {'date': '2027-01-10', 'notice': 'Domingo'},
      ],
    },
  ],
};

/// Lo que el cuadro lee y la vista previa, o nulo si la petición es de otra cosa.
http.Response? respuestaDeCobro(Uri url) {
  final ruta = url.path;

  if (ruta.endsWith('/billing/preview')) return enJson(periodosEnJson());
  if (ruta.endsWith('/billing/cfdi-uses')) {
    return enJson(const [
      {'code': 'G03', 'name': 'Gastos en general'},
      {'code': 'S01', 'name': 'Sin efectos fiscales'},
    ]);
  }
  if (ruta.endsWith('/fiscal-entities')) {
    return enJson(const [
      {
        'id': 'r1',
        'legalName': 'Empresa de ejemplo',
        'taxId': 'EEJ010101AB1',
        'fiscalRegimeCode': '601',
        'notes': null,
        'status': 'active',
      },
    ]);
  }
  // LA RAZÓN SOCIAL DE PRUEBA NO TIENE DOMICILIO: le falta el código postal.
  if (ruta.contains('/fiscal-entities/')) {
    return enJson(const {'code': 'no_encontrado'}, 404);
  }
  if (ruta.endsWith('/billing/bank-accounts') ||
      ruta.endsWith('/fiscal-regimes') ||
      ruta.endsWith('/contacts') ||
      ruta.endsWith('/portals')) {
    return enJson(const <Object>[]);
  }
  if (ruta.endsWith('/billing-configuration')) return enJson(configuracionEnJson());

  return null;
}

/// La misma forma de cobro, capturada y lista para mandarse.
CapturaDeCobro capturaCompleta({DiaDeNegocio? desde}) => CapturaDeCobro.deVigencia(
  VigenciaDeCobro.deJson(vigenciaEnJson()),
  desde: desde ?? DiaDeNegocio.deTexto('2026-01-01'),
);

Future<void> pulsarClave(WidgetTester tester, Key clave) async {
  await tester.ensureVisible(find.byKey(clave));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(clave));
  await tester.pumpAndSettle();
}

Future<void> elegirEnFrase<T extends Object>(
  WidgetTester tester,
  String clave,
  T valor,
) async {
  tester.widget<SelectorEnFrase<T>>(find.byKey(Key(clave))).alElegir(valor);
  await tester.pumpAndSettle();
}

Future<void> escribirEnClave(WidgetTester tester, Key clave, String texto) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(clave),
      matching: find.byType(TextField),
      matchRoot: true,
    ),
    texto,
  );
  await tester.pumpAndSettle();
}

/// Llena el paso 1 con un recibo de mes completo: se emite el 1 y se paga el 10.
Future<void> llenarElCobro(WidgetTester tester) async {
  await pulsarClave(tester, clavesDeCobro.recibo);
  tester
      .widget<RisegSelect<AgrupacionDeCobro>>(find.byKey(clavesDeCobro.agrupacion))
      .onChanged!(AgrupacionDeCobro.porServicio);
  await tester.pumpAndSettle();
  await escribirEnClave(tester, clavesDeCobro.diaDeInicio, '1');

  for (final (lugar, dia) in [(0, '1'), (1, '10')]) {
    await elegirEnFrase(tester, 'cobro-paso-$lugar-forma', FormaDeFecha.diaFijo);
    await escribirEnClave(tester, Key('cobro-paso-$lugar-dia'), dia);
    await elegirEnFrase(tester, 'cobro-paso-$lugar-mes', MesDeLaRegla.siguiente);
  }

  await pulsarClave(tester, clavesDeCobro.nada);
}

/// Llena el cuadro y lo acepta, de principio a fin.
Future<void> capturarElCobro(WidgetTester tester) async {
  await llenarElCobro(tester);
  await pulsarClave(tester, clavesDeCobro.siguiente);
  await pulsarClave(tester, clavesDeCobro.guardar);
}

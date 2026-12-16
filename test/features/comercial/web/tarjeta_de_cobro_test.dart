// «CÓMO SE COBRA», EN LA FICHA DEL SERVICIO — Cobranza F1
//
// La tarjeta, el cuadro de dos pasos y el historial, montados juntos contra un servidor de
// mentira. Las reglas de la captura las prueba `captura_del_cobro_test` sin pintar.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/cobro_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/presentation/dialogo_de_cobro.dart';
import 'package:riseg_one/features/comercial/web/presentation/tarjeta_de_cobro.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import 'cobro_de_prueba.dart';

const _rechazo = {
  'code': 'configuracion_cobro_etapa_invalida',
  'message': 'El pago no puede ser antes de emitir.',
  'stage': 1,
};

void main() {
  late List<http.Request> escritas;
  late GuardiaDeSalida guardia;

  Future<void> montar(
    WidgetTester tester, {
    List<Map<String, dynamic>> vigencias = const [],
    List<Map<String, dynamic>>? despues,
    bool puedeCapturar = true,
    bool puedeCorregir = true,
    http.Response Function()? alLeer,
    http.Response Function()? vistaPrevia,
    http.Response Function()? alEscribir,
  }) async {
    tester.view.physicalSize = const Size(1400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    escritas = [];
    guardia = GuardiaDeSalida();

    final api = await apiDePrueba((p) {
      if (p.url.path.endsWith('/billing/preview') && vistaPrevia != null) {
        return vistaPrevia();
      }
      if (!p.url.path.contains('/billing-configuration')) return respuestaDeCobro(p.url)!;

      if (p.method != 'GET') {
        escritas.add(p);

        return alEscribir?.call() ?? enJson(configuracionEnJson(despues ?? vigencias));
      }

      return alLeer?.call() ??
          enJson(
            configuracionEnJson(escritas.isEmpty ? vigencias : despues ?? vigencias),
          );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TarjetaDeCobro(
              repositorio: CobroRepositorioHttp(api),
              clientes: ClientesRepositorioHttp(api),
              empresaId: empresaDePrueba,
              clienteId: 'c1',
              servicioId: 's1',
              subtitulo: 'SRV-000014 · Acceso principal',
              guardia: guardia,
              hoy: DiaDeNegocio.deTexto('2026-12-15')!,
              puedeCapturar: puedeCapturar,
              puedeCorregir: puedeCorregir,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pulsar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto));
    await tester.tap(find.text(texto));
    await tester.pumpAndSettle();
  }

  Future<void> ponerDesde(WidgetTester tester, DateTime dia) async {
    tester.widget<RisegDateField>(find.byKey(clavesDeCobro.desde)).onChanged(dia);
    await tester.pumpAndSettle();
  }

  group('la tarjeta', () {
    testWidgets('sin cobro lo dice y ofrece configurarlo', (tester) async {
      await montar(tester);

      expect(find.textContaining('Falta decir cómo se cobra'), findsOneWidget);
      expect(find.text('Configurar'), findsOneWidget);
    });

    testWidgets('sin permiso no ofrece nada, y dice quién puede', (tester) async {
      await montar(tester, puedeCapturar: false);

      expect(find.text('Configurar'), findsNothing);
      expect(find.textContaining('quien tenga permiso'), findsOneWidget);
    });

    testWidgets('con cobro enseña los pasos y el próximo pago, con su aviso', (
      tester,
    ) async {
      await montar(tester, vigencias: [vigenciaEnJson()]);

      expect(find.text('SE EMITE'), findsOneWidget);
      expect(find.text('El día 10'), findsOneWidget);
      expect(find.text('Recibo de pago'), findsOneWidget);
      expect(find.text('No se descuenta'), findsOneWidget);
      expect(find.textContaining('10/ene/2027', findRichText: true), findsOneWidget);
      // CAE EN DOMINGO: se avisa y no se mueve.
      expect(find.text('Domingo'), findsOneWidget);
    });

    testWidgets('🔑 una factura junta lo que pide el portal, y se copia de una vez', (
      tester,
    ) async {
      String? copiado;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (llamada) async {
          if (llamada.method == 'Clipboard.setData') {
            copiado = (llamada.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await montar(tester, vigencias: [facturaEnJson(codigoPostal: null)]);

      for (final dato in ['Empresa de ejemplo', 'EEJ010101AB1', '601', 'G03', 'PPD', '99']) {
        expect(find.text(dato), findsOneWidget, reason: dato);
      }
      // LO QUE FALTA SE DICE, y no se copia.
      expect(find.text('Falta'), findsOneWidget);

      await tester.tap(find.byKey(const Key('copiar-todo')));
      await tester.pumpAndSettle();
      expect(copiado, contains('Uso de CFDI: G03 · Gastos en general'));
      expect(copiado, contains('Forma de pago: 99 · Por definir'));
      expect(copiado, isNot(contains('Código postal')));
    });

    testWidgets('un recibo no enseña datos para facturar', (tester) async {
      await montar(tester, vigencias: [vigenciaEnJson()]);

      expect(find.text('Datos para facturar'), findsNothing);
    });

    testWidgets('poner el primero y moverlo son permisos distintos', (tester) async {
      await montar(tester, vigencias: [vigenciaEnJson()], puedeCorregir: false);

      expect(find.text('Historial'), findsOneWidget);
      expect(find.text('Corregir'), findsNothing);
      expect(find.text('Cambiar desde una fecha'), findsNothing);
    });

    testWidgets('si no se puede leer, lo dice y deja reintentar', (tester) async {
      var falla = true;
      await montar(
        tester,
        alLeer: () => falla
            ? enJson({'code': 'error_interno'}, 500)
            : enJson(configuracionEnJson([vigenciaEnJson()])),
      );

      falla = false;
      await pulsar(tester, 'Intentar de nuevo');
      expect(find.text('Vigente'), findsOneWidget);
    });
  });

  group('el cuadro', () {
    testWidgets('🔑 en blanco no avanza y lo señala; completo guarda lo capturado', (
      tester,
    ) async {
      await montar(tester, despues: [vigenciaEnJson()]);
      await pulsar(tester, 'Configurar');

      // NACE SIN ROJO, y al intentar dice cada cosa que falta.
      expect(find.text('Elige si se emite factura o recibo.'), findsNothing);
      await pulsarClave(tester, clavesDeCobro.siguiente);
      expect(find.text('Elige si se emite factura o recibo.'), findsOneWidget);
      expect(find.text('Falta la fecha desde la que se cobra así.'), findsOneWidget);
      expect(find.byKey(clavesDeCobro.guardar), findsNothing);

      await llenarElCobro(tester);
      await ponerDesde(tester, DateTime(2027));
      await pulsarClave(tester, clavesDeCobro.siguiente);

      // EL PASO 2 ENSEÑA FECHAS DE VERDAD, con su aviso, antes de guardar.
      expect(find.textContaining('Año Nuevo'), findsWidgets);
      expect(escritas, isEmpty);
      await pulsarClave(tester, clavesDeCobro.guardar);

      final cuerpo = jsonDecode(escritas.single.body) as Map<String, dynamic>;
      expect(escritas.single.method, 'POST');
      expect(cuerpo['startsOn'], '2027-01-01');
      expect(cuerpo['periodStartDay'], 1);
      expect(cuerpo['discounts'], isEmpty);
      expect((cuerpo['stages'] as List).last, containsPair('dayOfMonth', 10));

      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Vigente'), findsOneWidget);
      expect(guardia.hayCambiosSinGuardar, isFalse);
    });

    testWidgets('🔑 cada renglón enseña su fecha, con el primer mes que se cobra', (
      tester,
    ) async {
      await montar(tester);
      await pulsar(tester, 'Configurar');
      expect(find.textContaining('Completa este renglón'), findsNWidgets(3));

      await llenarElCobro(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('EN DICIEMBRE SERÍA'), findsNWidgets(3));
      expect(find.text('Del 1 al 31/dic/2026'), findsOneWidget);
      expect(find.text('Viernes 1/ene/2027'), findsOneWidget);
      // FESTIVO O DOMINGO, se avisa y se dice que no se mueve.
      expect(
        find.text('Es festivo (Año Nuevo): te avisamos, no se mueve'),
        findsOneWidget,
      );
      expect(find.text('Cae en domingo: te avisamos, no se mueve'), findsOneWidget);
      expect(find.byKey(const Key('cobro-linea-del-mes')), findsOneWidget);
    });

    testWidgets('una factura avisa lo que le falta a la razón social, sin impedir', (
      tester,
    ) async {
      await montar(tester, vigencias: [facturaEnJson()]);
      await pulsar(tester, 'Corregir');

      expect(find.text('G03 · Gastos en general'), findsWidgets);
      expect(
        find.textContaining('Falta el código postal de esta razón social.'),
        findsOneWidget,
      );
      await escribirEnClave(tester, clavesDeCobro.motivo, 'El uso estaba mal');
      await pulsarClave(tester, clavesDeCobro.siguiente);
      await pulsarClave(tester, clavesDeCobro.guardar);

      final cuerpo = jsonDecode(escritas.single.body) as Map<String, dynamic>;
      expect(cuerpo['billing'], containsPair('cfdiUse', 'G03'));
    });

    testWidgets('🔑 un rechazo no cierra nada y se pinta en su paso', (tester) async {
      await montar(tester, vistaPrevia: () => enJson(_rechazo, 422));
      await pulsar(tester, 'Configurar');
      await llenarElCobro(tester);
      await ponerDesde(tester, DateTime(2027));
      await pulsarClave(tester, clavesDeCobro.siguiente);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('El pago no puede ser antes de emitir.'), findsWidgets);
      expect(find.byKey(clavesDeCobro.guardar), findsNothing);
    });

    testWidgets('corregir trae lo de antes y pide el porqué', (tester) async {
      await montar(tester, vigencias: [vigenciaEnJson()]);
      await pulsar(tester, 'Corregir');

      await pulsarClave(tester, clavesDeCobro.siguiente);
      expect(find.text('Escribe por qué se corrige.'), findsWidgets);
      expect(find.byKey(clavesDeCobro.guardar), findsNothing);

      await escribirEnClave(tester, clavesDeCobro.motivo, 'El día estaba mal');
      await pulsarClave(tester, clavesDeCobro.siguiente);
      await pulsarClave(tester, clavesDeCobro.guardar);

      final cuerpo = jsonDecode(escritas.single.body) as Map<String, dynamic>;
      expect(escritas.single.method, 'PUT');
      expect(escritas.single.url.path, endsWith('/terms/v1'));
      expect(cuerpo['reason'], 'El día estaba mal');
      expect(cuerpo['expectedVersion'], 3);
      expect(cuerpo['billing'], containsPair('startsOn', '2026-01-01'));
    });

    testWidgets('cambiar desde una fecha trae todo MENOS la fecha', (tester) async {
      await montar(tester, vigencias: [vigenciaEnJson()]);
      await pulsar(tester, 'Cambiar desde una fecha');

      expect(
        tester.widget<RisegDateField>(find.byKey(clavesDeCobro.desde)).value,
        isNull,
      );

      // UNA FECHA QUE YA PASÓ SE PREGUNTA, y decir que no deja todo como estaba.
      await ponerDesde(tester, DateTime(2026, 12));
      await pulsarClave(tester, clavesDeCobro.siguiente);
      await pulsarClave(tester, clavesDeCobro.guardar);
      expect(find.text('¿Empieza en una fecha que ya pasó?'), findsOneWidget);
      await pulsar(tester, 'Volver a revisar');
      expect(escritas, isEmpty);

      await pulsarClave(tester, clavesDeCobro.guardar);
      await pulsar(tester, 'Sí, desde ese día');
      expect(escritas.single.url.path, endsWith('/schedule'));
    });

    testWidgets('cancelar con algo capturado pregunta antes de tirarlo', (tester) async {
      await montar(tester);
      await pulsar(tester, 'Configurar');
      await pulsarClave(tester, clavesDeCobro.recibo);
      expect(guardia.hayCambiosSinGuardar, isTrue);

      await pulsar(tester, 'Cancelar');
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      await pulsar(tester, 'Salir sin guardar');

      expect(find.byType(Dialog), findsNothing);
      expect(guardia.hayCambiosSinGuardar, isFalse);
    });
  });

  group('el historial', () {
    final programada = vigenciaEnJson(id: 'v2', estado: 'programada', desde: '2027-03-01');

    testWidgets('un cambio programado se cancela diciendo por qué', (tester) async {
      await montar(
        tester,
        vigencias: [vigenciaEnJson(), programada],
        despues: [vigenciaEnJson()],
      );
      await pulsar(tester, 'Historial');

      // CON UN CAMBIO PROGRAMADO no se deja de cobrar: se explica.
      await pulsarClave(tester, const Key('cobro-dejar-de-cobrar'));
      expect(find.textContaining('Cancélalo primero'), findsOneWidget);

      await pulsarClave(tester, const Key('cobro-cancelar-v2'));
      await tester.enterText(find.byType(TextField).last, 'El cliente no aceptó');
      await tester.pumpAndSettle();
      await pulsar(tester, 'Cancelar el cambio');

      expect(escritas.single.url.path, endsWith('/terms/v2/cancel'));
      expect(escritas.single.body, contains('El cliente no aceptó'));
      expect(find.byKey(const Key('cobro-historial-v2')), findsNothing);
    });

    testWidgets('dejar de cobrar pide el último día y el motivo', (tester) async {
      await montar(
        tester,
        vigencias: [vigenciaEnJson()],
        despues: [vigenciaEnJson(hasta: '2026-12-31')],
      );
      await pulsar(tester, 'Historial');
      await pulsarClave(tester, const Key('cobro-dejar-de-cobrar'));

      await pulsarClave(tester, const Key('cobro-confirmar-cierre'));
      expect(find.text('Falta el último día en que se cobra.'), findsOneWidget);
      expect(escritas, isEmpty);

      tester
          .widget<RisegDateField>(find.byKey(const Key('cobro-ultimo-dia')))
          .onChanged(DateTime(2026, 12, 31));
      await escribirEnClave(tester, const Key('cobro-motivo-de-cierre'), 'Cerró la obra');
      await pulsarClave(tester, const Key('cobro-confirmar-cierre'));

      expect(escritas.single.url.path, endsWith('/close'));
      expect(escritas.single.body, contains('2026-12-31'));
      expect(find.text('Del 1/ene/2026 al 31/dic/2026'), findsWidgets);
    });

    testWidgets('sin permiso se lee y no se toca', (tester) async {
      await montar(
        tester,
        vigencias: [vigenciaEnJson(), programada],
        puedeCorregir: false,
      );
      await pulsar(tester, 'Historial');

      expect(find.byKey(const Key('cobro-historial-v2')), findsOneWidget);
      expect(find.text('Cancelar este cambio'), findsNothing);
      expect(find.byKey(const Key('cobro-dejar-de-cobrar')), findsNothing);
    });
  });
}

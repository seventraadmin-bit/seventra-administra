// COBRANZA F2 — la agenda y el documento, en pantalla.
//
// Lo que defienden: que nada se crea sin verlo antes, que cada acto manda la versión que se
// vio, que las cuentas son las del servidor y que sin permiso no se ofrece nada.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/presentation/cifra_de_documentos.dart';
import 'package:riseg_one/features/finanzas/web/datos/documentos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/documento_por_emitir.dart';
import 'package:riseg_one/features/finanzas/web/presentation/agenda_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/cuenta_de_la_falta.dart';
import 'package:riseg_one/features/finanzas/web/presentation/documento_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'documentos_de_prueba.dart';

void main() {
  const enero = DiaDeNegocio(2027, 1, 1);
  final pedidos = <http.Request>[];

  setUp(pedidos.clear);

  Map<String, dynamic> cuerpo(String fin) =>
      jsonDecode(pedidos.lastWhere((p) => p.url.path.endsWith(fin)).body)
          as Map<String, dynamic>;

  bool sePidio(String fin) => pedidos.any((p) => p.url.path.endsWith(fin));

  Future<void> montar(WidgetTester tester, Widget pantalla) async {
    tester.view.physicalSize = const Size(1440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: pantalla,
      ),
    );
    await tester.pumpAndSettle();
  }

  final vistas = <VistaDeAgenda>[];

  Future<void> abrirAgenda(
    WidgetTester tester, {
    VistaDeAgenda vista = const VistaDeAgenda(mes: enero),
    bool puedeCrear = true,
    int porCrear = 0,
    ValueChanged<String>? alAbrirServicio,
  }) async {
    vistas.clear();
    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return respuestaDeAgenda(p, porCrear: porCrear);
    });

    await montar(
      tester,
      AgendaWebScreen(
        repositorio: DocumentosRepositorioHttp(api),
        clientes: ClientesRepositorioHttp(api),
        empresaId: empresaDePrueba,
        vista: vista,
        puedeCrear: puedeCrear,
        guardia: GuardiaDeSalida(),
        alCambiarVista: vistas.add,
        alAbrirDocumento: (_) {},
        alAbrirServicio: alAbrirServicio ?? (_) {},
        hoy: () => const DiaDeNegocio(2027, 1, 12),
      ),
    );
  }

  Future<void> abrirDocumento(
    WidgetTester tester, {
    bool puedeCorregir = true,
    Map<String, Object?> cambios = const {},
  }) async {
    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return respuestaDeAgenda(p, documento: documentoEnJson(cambios: cambios));
    });

    await montar(
      tester,
      DocumentoWebScreen(
        repositorio: DocumentosRepositorioHttp(api),
        empresaId: empresaDePrueba,
        documentoId: 'd1',
        puedeCorregir: puedeCorregir,
        esAdministrador: false,
        alAbrirCliente: (_) {},
        alVerCuenta: null,
        guardia: GuardiaDeSalida(),
        alVolver: () {},
        alConocerElNombre: (_, _) {},
      ),
    );
  }

  group('la agenda', () {
    testWidgets('enseña lo del mes, lo atrasado y quién empezó después', (tester) async {
      await abrirAgenda(tester);

      expect(find.text('Enero 2027'), findsOneWidget);
      expect(find.text('Atrasado 2 días'), findsOneWidget);
      expect(find.text('Hoy'), findsOneWidget);
      expect(find.textContaining('Empezó el 17/ene'), findsOneWidget);
      expect(find.text(r'$92,800.00'), findsOneWidget);
      expect(find.byKey(const Key('agenda-franja')), findsNothing);
    });

    testWidgets('los cancelados van en su pestaña, y no como un estado más', (tester) async {
      await abrirAgenda(tester);

      expect(
        tester
            .widget<RisegSelect<EstadoDeDocumento?>>(
              find.byKey(const Key('agenda-filtro-estado')),
            )
            .items
            .map((i) => i.value),
        isNot(contains(EstadoDeDocumento.cancelado)),
      );

      await tester.tap(find.byKey(const Key('agenda-cancelados')));
      expect(
        vistas.single,
        const VistaDeAgenda(mes: enero, estado: EstadoDeDocumento.cancelado),
      );

      await abrirAgenda(tester, vista: vistas.single);
      expect(find.byKey(const Key('agenda-filtro-estado')), findsNothing);

      await tester.tap(find.byKey(const Key('agenda-este-mes')));
      expect(vistas.single, const VistaDeAgenda(mes: enero));
    });

    testWidgets('lo del mes se enseña antes de crearse', (tester) async {
      await abrirAgenda(tester, porCrear: 2);
      await tester.tap(find.byKey(const Key('agenda-crear-los-del-mes')));
      await tester.pumpAndSettle();

      expect(find.text('Se van a crear 2'), findsOneWidget);
      expect(find.text('Todavía no dice cómo se cobra.'), findsOneWidget);
      expect(sePidio('/prepare'), isFalse);

      await tester.tap(find.byKey(const Key('crear-el-mes')));
      await tester.pumpAndSettle();

      expect(cuerpo('/prepare'), {'month': '2027-01-01'});
      expect(find.text('Se crearon 2 documentos.'), findsOneWidget);
    });

    testWidgets('el que quedó fuera lleva a decir cómo se cobra', (tester) async {
      String? servicio;
      await abrirAgenda(tester, porCrear: 2, alAbrirServicio: (id) => servicio = id);
      await tester.tap(find.byKey(const Key('agenda-crear-los-del-mes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fuera-s9')));
      await tester.pumpAndSettle();

      expect(servicio, 's9');
      expect(sePidio('/prepare'), isFalse);
    });

    testWidgets('sin permiso se mira y no se crea', (tester) async {
      await abrirAgenda(tester, porCrear: 2, puedeCrear: false);

      expect(find.text('DOC-000001'), findsOneWidget);
      expect(find.byKey(const Key('agenda-franja')), findsNothing);
      expect(find.byKey(const Key('agenda-a-mano')), findsNothing);
    });

    testWidgets('los de cualquier mes no mandan mes', (tester) async {
      await abrirAgenda(
        tester,
        vista: const VistaDeAgenda(mes: enero, deCualquierMes: true, servicioId: 's1'),
      );

      final lista = pedidos.firstWhere((p) => p.url.path.endsWith('/billing/documents'));
      expect(lista.url.queryParameters, {'serviceId': 's1'});
      expect(find.text('Sólo Acceso principal'), findsOneWidget);
    });

    testWidgets('a mano: dos servicios obligan a decir cómo salen', (tester) async {
      await abrirAgenda(tester, vista: const VistaDeAgenda(mes: enero, clienteId: 'c1'));
      await tester.tap(find.byKey(const Key('agenda-a-mano')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Ya tiene un documento en esos días'), findsOneWidget);

      for (final id in ['s1', 's2', 's3']) {
        await tester.tap(find.byKey(Key('a-mano-servicio-$id')));
        await tester.pumpAndSettle();
      }

      // EL BLOQUEADO NO ENTRA, y el total lo contesta el servidor.
      expect(cuerpo('/manual/preview')['serviceIds'], ['s1', 's2']);
      expect(cuerpo('/manual/preview')['together'], isNull);

      await tester.tap(find.byKey(const Key('a-mano-crear')));
      await tester.pumpAndSettle();

      expect(find.text('Elige si salen juntos o uno por servicio.'), findsOneWidget);
      expect(find.text('Falta la fecha en que se emite.'), findsOneWidget);
      expect(sePidio('/manual'), isFalse);
    });
  });

  group('el documento', () {
    testWidgets('dice qué se cobra y la razón social una sola vez', (tester) async {
      await abrirDocumento(tester);

      expect(find.textContaining('Empresa de ejemplo'), findsOneWidget);
      expect(find.text('Antes: 31/ene/2027 · cambiada a mano'), findsOneWidget);
      expect(find.text('Cae en: Festivo · Constitución'), findsOneWidget);
      expect(find.text(r'−$57.29'), findsNWidgets(2));
      expect(find.textContaining(r'$15,000.00 ÷ 720 horas × 2.75'), findsOneWidget);
      expect(find.textContaining('50000'), findsOneWidget);
      expect(find.text('Avisó por teléfono'), findsOneWidget);
    });

    testWidgets('empezar manda la versión que se vio', (tester) async {
      await abrirDocumento(tester);
      await tester.tap(find.byKey(const Key('documento-mas')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar en preparación'));
      await tester.pumpAndSettle();

      expect(cuerpo('/start'), {'expectedVersion': 4});
    });

    testWidgets('la falta enseña su cuenta antes de guardarse', (tester) async {
      await abrirDocumento(tester);
      await tester.tap(find.byKey(const Key('documento-capturar-falta')));
      await tester.pumpAndSettle();

      expect(find.text('Aquí verás cuánto se descuenta.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('falta-guardar')));
      await tester.pumpAndSettle();
      expect(find.text('Falta el día.'), findsOneWidget);
      expect(sePidio('/absences'), isFalse);

      await tester.tap(find.byKey(const Key('falta-dia')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12'));
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('falta-horas')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('falta-Cuántas personas faltaron')),
          matching: find.byType(EditableText),
        ),
        '1',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('falta-Horas')),
          matching: find.byType(EditableText),
        ),
        '3',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('falta-observacion')),
          matching: find.byType(EditableText),
        ),
        'Turno de 24 horas ',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text(r'Se descuentan $57.29'), findsOneWidget);

      await tester.tap(find.byKey(const Key('falta-guardar')));
      await tester.pumpAndSettle();

      expect(cuerpo('/absences'), {
        'expectedVersion': 4,
        'lineId': 'l1',
        'absentOn': '2027-01-12',
        'people': 1,
        'hours': 3,
        'minutes': 0,
        'notes': 'Turno de 24 horas',
      });
    });

    testWidgets('un día sin cubrir no pregunta cuántas personas: descuenta el día', (tester) async {
      await abrirDocumento(tester);
      await tester.tap(find.byKey(const Key('documento-capturar-falta')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('falta-dia')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12'));
      await tester.tap(find.text('ACEPTAR'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('falta-completo')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('falta-Cuántas personas faltaron')), findsNothing);

      await tester.tap(find.byKey(const Key('falta-guardar')));
      await tester.pumpAndSettle();

      expect(cuerpo('/absences'), {
        'expectedVersion': 4,
        'lineId': 'l1',
        'absentOn': '2027-01-12',
        'people': 2,
        'hours': null,
        'minutes': null,
        'notes': null,
      });
    });

    testWidgets('volver a calcular enseña el antes y el después', (tester) async {
      await abrirDocumento(tester, cambios: {'outdated': true});

      expect(find.textContaining('cambiaron después de crear'), findsOneWidget);

      await tester.tap(find.byKey(const Key('documento-recalcular')));
      await tester.pumpAndSettle();

      expect(find.text('Esto es lo que cambia'), findsOneWidget);
      expect(sePidio('/recalculate'), isFalse);

      await tester.tap(find.byKey(const Key('recalcular')));
      await tester.pumpAndSettle();

      expect(cuerpo('/recalculate'), {'expectedVersion': 4});
    });

    for (final (porque, corregir, cambios) in [
      ('sin permiso', false, const <String, Object?>{}),
      (
        'cancelado',
        true,
        const {'status': 'cancelado', 'statusReason': 'Se preparó mal'},
      ),
    ]) {
      testWidgets('$porque no se ofrece mover nada', (tester) async {
        await abrirDocumento(tester, puedeCorregir: corregir, cambios: cambios);

        expect(find.text('Qué se cobra'), findsOneWidget);
        for (final llave in [
          'documento-recalcular',
          'documento-mas',
          'documento-cambiar-fecha',
          'documento-capturar-falta',
          'documento-ajuste',
          'quitar-falta-f1',
        ]) {
          expect(find.byKey(Key(llave)), findsNothing, reason: llave);
        }
      });
    }
  });

  group('lo que se calcula sin pantalla', () {
    test('la vista va y vuelve por la dirección', () {
      const vista = VistaDeAgenda(
        mes: DiaDeNegocio(2026, 12, 1),
        deCualquierMes: true,
        clienteId: 'c1',
        servicioId: 's1',
      );

      expect(VistaDeAgenda.deDireccion(vista.enDireccion, hoy: enero), vista);
      expect(
        VistaDeAgenda.deDireccion(
          const {'mes': 'x', 'estado': 'y'},
          hoy: const DiaDeNegocio(2027, 1, 12),
        ),
        const VistaDeAgenda(mes: enero),
      );
      expect(vista.enOtroMes(1).mes, enero);
    });

    test('una falta dentro de la tolerancia no inventa una división', () {
      final falta = FaltaDelDocumento.deJson({
        ...faltaEnJson(),
        'missedMinutes': 10,
        'chargedMinutes': 0,
        'discountMinor': 0,
      });

      expect(cuentaDeLaFalta(falta), ['10 min: entra en los 15 min de tolerancia']);
    });

    test('un día sin cubrir se cuenta por día, y una parte por persona', () {
      FaltaDelDocumento deDia(int personas, {int elementos = 2, String modo = 'por_persona'}) =>
          FaltaDelDocumento.deJson({
            ...faltaEnJson(),
            'missedMinutes': null,
            'toleranceMinutes': null,
            'chargedMinutes': null,
            'ruleKind': 'proporcional_por_dia',
            'pricingMode': modo,
            'people': personas,
            'headcount': elementos,
          });

      expect(queFalto(deDia(2)), 'No se cubrió el día');
      expect(cuentaDeLaFalta(deDia(2)), [r'$30,000.00 del mes ÷ 30 días']);
      expect(cuentaDeLaFalta(deDia(1, elementos: 1)), [r'$15,000.00 del mes ÷ 30 días']);
      expect(cuentaDeLaFalta(deDia(2, modo: 'total_mensual')), [r'$15,000.00 del mes ÷ 30 días']);
      expect(queFalto(deDia(1)), '1 de 2 personas, el día completo');
      expect(cuentaDeLaFalta(deDia(1)), [r'$15,000.00 ÷ 30']);
    });

    test('en las fichas sólo sale si falta alguno', () {
      expect(cifraDeDocumentos(null, () {}), isEmpty);
      expect(cifraDeDocumentos(0, () {}), isEmpty);
      expect(cifraDeDocumentos(1, () {}).single.valor, '1 pendiente');
      expect(cifraDeDocumentos(2, null).single.accion, isNull);
    });
  });
}

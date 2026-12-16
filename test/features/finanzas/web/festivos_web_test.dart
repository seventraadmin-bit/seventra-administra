// COBRANZA F7 — los días festivos, en Configuración.
//
// Lo que defienden: que los quitados nunca salgan junto a los vigentes, que no se proponga nada al
// agregar, que se vean los días que siguen antes de guardar, y que corregir y quitar pidan su
// motivo y la versión que se vio.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/finanzas/web/datos/festivos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/presentation/festivos_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

Map<String, dynamic> _festivo({
  String id = 'h1',
  String nombre = 'Navidad',
  String cuando = '25 de diciembre',
  bool oficial = true,
  Map<String, dynamic>? quitado,
}) => {
  'id': id,
  'version': 4,
  'name': nombre,
  'when': cuando,
  'date': '2027-12-25',
  'kind': 'dia_fijo',
  'year': null,
  'month': 12,
  'day': 25,
  'weekOrdinal': null,
  'weekday': null,
  'official': oficial,
  'addedBy': oficial ? null : 'Lucía Ramos',
  'correctedBy': null,
  'removal': quitado,
};

void main() {
  final pedidos = <http.Request>[];

  setUp(pedidos.clear);

  Iterable<http.Request> mandados(String fin) =>
      pedidos.where((p) => p.method == 'POST' && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(String fin) =>
      jsonDecode(mandados(fin).last.body) as Map<String, dynamic>;

  Future<void> abrir(
    WidgetTester tester, {
    bool puedeCorregir = true,
    http.Response? Function(http.Request p)? responde,
  }) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = await apiDePrueba((p) {
      pedidos.add(p);

      final propia = responde?.call(p);
      if (propia != null) return propia;

      if (p.url.path.endsWith('/preview')) {
        return enJson({
          'when': '12 de marzo',
          'next': ['2027-03-12', '2028-03-12', '2029-03-12'],
        });
      }
      if (p.method == 'GET') {
        return enJson({
          'year': 2027,
          'items': p.url.queryParameters['state'] == 'quitados'
              ? [
                  _festivo(
                    id: 'h9',
                    nombre: 'Día del guardia',
                    oficial: false,
                    quitado: {
                      'removedAt': '2026-12-14T18:00:00Z',
                      'removedBy': 'Lucía Ramos',
                      'reason': 'Ya no se celebra',
                    },
                  ),
                ]
              : [
                  _festivo(),
                  _festivo(id: 'h2', nombre: 'Aniversario', oficial: false),
                ],
        });
      }

      return enJson(_festivo());
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: FestivosWebScreen(
          repositorio: FestivosRepositorioHttp(api),
          empresaId: empresaDePrueba,
          puedeCorregir: puedeCorregir,
          guardia: GuardiaDeSalida(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    await tester.tap(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await tester.enterText(
      find.descendant(of: find.byKey(Key(llave)), matching: find.byType(TextFormField)),
      texto,
    );
    await tester.pumpAndSettle();
  }

  Future<void> elegir(WidgetTester tester, String llave, String opcion) async {
    await tocar(tester, llave);
    await tester.tap(find.text(opcion).last);
    await tester.pumpAndSettle();
  }

  testWidgets('cada quien dice de dónde salió, y los quitados van en su pestaña', (
    tester,
  ) async {
    await abrir(tester);

    expect(find.text('Sábado 25/dic/2027'), findsNWidgets(2));
    expect(find.text('Oficial'), findsOneWidget);
    expect(find.text('Lo agregó Lucía Ramos'), findsOneWidget);
    expect(find.text('Día del guardia'), findsNothing);

    await tocar(tester, 'festivos-quitados');

    expect(find.text('Día del guardia'), findsOneWidget);
    expect(find.text('Ya no se celebra'), findsOneWidget);
    expect(find.text('Lo quitó Lucía Ramos'), findsOneWidget);
    expect(find.text('Navidad'), findsNothing);
    expect(find.byKey(const Key('festivos-anio')), findsNothing);

    await tocar(tester, 'festivos-volver-h9');
    expect(cuerpo('/h9/restore'), {'expectedVersion': 4});
  });

  testWidgets('quien sólo consulta no tiene con qué moverlos', (tester) async {
    await abrir(tester, puedeCorregir: false);

    expect(find.text('Navidad'), findsOneWidget);
    expect(find.byKey(const Key('festivos-agregar')), findsNothing);
    expect(find.byType(RisegActionsMenu), findsNothing);
  });

  testWidgets('al agregar no se propone nada, y se ven los que siguen antes de guardar', (
    tester,
  ) async {
    await abrir(tester);
    await tocar(tester, 'festivos-agregar');

    expect(find.byKey(const Key('festivo-dia')), findsNothing);

    await tocar(tester, 'festivo-guardar');
    expect(find.text('Escribe cómo se llama.'), findsOneWidget);
    expect(find.text('Elige cuándo es.'), findsOneWidget);

    await escribir(tester, 'festivo-nombre', 'Aniversario de la empresa');
    await tocar(tester, 'festivo-dia_fijo');
    await escribir(tester, 'festivo-dia', '12');
    expect(mandados('/preview'), isEmpty, reason: 'todavía le falta el mes');

    await elegir(tester, 'festivo-mes', 'Marzo');

    expect(
      find.text('Viernes 12/mar/2027 · Domingo 12/mar/2028 · Lunes 12/mar/2029'),
      findsOneWidget,
    );
    expect(mandados('/holidays'), isEmpty);

    await tocar(tester, 'festivo-guardar');

    expect(cuerpo('/holidays'), {
      'name': 'Aniversario de la empresa',
      'kind': 'dia_fijo',
      'year': null,
      'month': 3,
      'day': 12,
      'weekOrdinal': null,
      'weekday': null,
    });
    expect(find.text('Agregar un día festivo'), findsNothing);
  });

  testWidgets('cierto día de la semana manda sólo lo suyo', (tester) async {
    await abrir(tester);
    await tocar(tester, 'festivos-agregar');
    await escribir(tester, 'festivo-nombre', 'Natalicio');

    // SE ARREPIENTE: lo escrito para la otra manera no se manda.
    await tocar(tester, 'festivo-dia_fijo');
    await escribir(tester, 'festivo-dia', '12');
    await tocar(tester, 'festivo-n_esimo_dia_semana');
    await elegir(tester, 'festivo-cual', 'Tercer');
    await elegir(tester, 'festivo-semana', 'Lunes');
    await elegir(tester, 'festivo-mes', 'Marzo');
    await tocar(tester, 'festivo-guardar');

    expect(cuerpo('/holidays'), {
      'name': 'Natalicio',
      'kind': 'n_esimo_dia_semana',
      'year': null,
      'month': 3,
      'day': null,
      'weekOrdinal': 3,
      'weekday': 1,
    });
  });

  testWidgets('un día que no existe se dice antes de guardar', (tester) async {
    await abrir(
      tester,
      responde: (p) => p.url.path.endsWith('/preview')
          ? enJson({'code': 'dato_invalido', 'message': 'Ese mes no tiene 31 días.'}, 422)
          : null,
    );
    await tocar(tester, 'festivos-agregar');
    await tocar(tester, 'festivo-dia_fijo');
    await escribir(tester, 'festivo-dia', '31');
    await elegir(tester, 'festivo-mes', 'Febrero');

    expect(find.byKey(const Key('festivo-previo-fallo')), findsOneWidget);
    expect(find.byKey(const Key('festivo-siguientes')), findsNothing);
  });

  testWidgets('corregir abre lleno y pide el motivo', (tester) async {
    await abrir(tester);
    await tocar(tester, 'festivos-mas-h1');
    await tocar(tester, 'festivos-corregir');

    expect(find.text('Navidad · 25 de diciembre'), findsOneWidget);
    expect(find.byKey(const Key('festivo-siguientes')), findsOneWidget);

    await escribir(tester, 'festivo-dia', '24');
    await tocar(tester, 'festivo-guardar');
    expect(find.text('Escribe por qué.'), findsOneWidget);
    expect(mandados('/correct'), isEmpty);

    await escribir(tester, 'festivo-motivo', 'Se cierra la víspera');
    await tocar(tester, 'festivo-guardar');

    final mandado = cuerpo('/h1/correct');
    expect(mandado['expectedVersion'], 4);
    expect(mandado['reason'], 'Se cierra la víspera');
    expect((mandado['holiday'] as Map)['day'], 24);
  });

  testWidgets('quitar pide el motivo, y si se rechaza el cuadro se queda', (tester) async {
    await abrir(
      tester,
      responde: (p) => p.url.path.endsWith('/remove')
          ? enJson({'code': 'festivo_desactualizado', 'message': 'Alguien más lo cambió.'}, 409)
          : null,
    );
    await tocar(tester, 'festivos-mas-h1');
    await tocar(tester, 'festivos-quitar');

    await tocar(tester, 'festivo-guardar');
    expect(mandados('/remove'), isEmpty);

    await escribir(tester, 'festivo-motivo', 'Ya no se descansa');
    await tocar(tester, 'festivo-guardar');

    expect(cuerpo('/h1/remove'), {'expectedVersion': 4, 'reason': 'Ya no se descansa'});
    expect(find.text('Quitar el día festivo'), findsOneWidget);
    expect(find.byKey(const Key('documento-aviso')), findsOneWidget);
  });
}

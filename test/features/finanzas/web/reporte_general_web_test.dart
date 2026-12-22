// REPORTES 13B · GENERAL (g13-4).
//
// Lo que defienden: que las cifras sean las del servidor, que subir lo que sale no se pinte como
// algo bueno, que lo de personal no salga a quien no lo ve, que «Ver» lleve sólo a donde se puede
// ir, que el periodo viaje al servidor y que el PDF y el Excel bajen ese mismo periodo.
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/finanzas/web/datos/reportes_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/reportes_del_periodo.dart';
import 'package:riseg_one/features/finanzas/web/presentation/reporte_general_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

Map<String, dynamic> periodoEnJson() => {
  'key': 'este_mes',
  'from': '2026-12-01',
  'to': '2026-12-22',
  'previousFrom': '2026-11-01',
  'previousTo': '2026-11-22',
  'label': '1 al 22 de diciembre de 2026',
  'previousName': 'noviembre',
};

Map<String, dynamic> generalEnJson({bool conPersonal = true, List<Map<String, dynamic>>? avisos}) => {
  'period': periodoEnJson(),
  'inMinor': 27200000,
  'outMinor': 18240000,
  'keptMinor': 8960000,
  'margin': 32.9,
  'previousInMinor': 24180000,
  'previousOutMinor': 16900000,
  'previousMargin': 30.1,
  'inChange': 12.5,
  'outChange': 7.9,
  'events': 3,
  'months': [
    for (final (i, m) in ['2026-07-01', '2026-08-01', '2026-09-01', '2026-10-01', '2026-11-01', '2026-12-01'].indexed)
      {'month': m, 'inMinor': 20000000 + i * 1000000, 'outMinor': 15000000 + i * 500000},
  ],
  'spending': [
    {'name': 'Nómina', 'amountMinor': 11290000, 'percent': 61.9},
    {'name': 'Compras', 'amountMinor': 6950000, 'percent': 38.1},
  ],
  'today': {
    'haveMinor': 41000000,
    'owedToYouMinor': 9000000,
    'youOweMinor': 3000000,
    'activeStaff': conPersonal ? 48 : null,
    'activeServices': conPersonal ? 12 : null,
    'headcount': conPersonal ? 50 : null,
    'covered': conPersonal ? 47 : null,
  },
  'notes':
      avisos ??
      [
        {
          'kind': 'bien',
          'title': 'Entró 12.5 % más que en noviembre',
          'detail': 'Sobre todo por Residencial Los Encinos.',
          'link': null,
        },
        {
          'kind': 'atencion',
          'title': r'$46,400.00 de cobranza atrasada',
          'detail': 'La mayor parte es de Plaza Norte.',
          'link': 'cartera',
        },
        {'kind': 'atencion', 'title': '3 plazas sin cubrir', 'detail': 'En 2 servicios.', 'link': 'plazas'},
      ],
  'otherCurrencies': <String>[],
};

void main() {
  final pedidos = <http.Request>[];
  final bajados = <ArchivoParaAbrir>[];
  final vistos = <String>[];

  setUp(() {
    pedidos.clear();
    bajados.clear();
    vistos.clear();
  });

  Uri ultimo(String fin) => pedidos.lastWhere((p) => p.url.path.endsWith(fin)).url;

  Future<void> abrir(
    WidgetTester tester, {
    PeriodoPedido periodo = const PeriodoPedido(),
    Map<String, dynamic>? general,
    bool puedeVerPlazas = true,
  }) async {
    tester.view.physicalSize = const Size(1440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = await apiDePrueba((p) {
      pedidos.add(p);
      final ruta = p.url.path;

      return switch (ruta) {
        _ when ruta.endsWith('/pdf') || ruta.endsWith('/workbook') => http.Response.bytes([37, 80], 200),
        _ => enJson(general ?? generalEnJson()),
      };
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: StatefulBuilder(
          builder: (context, cambiar) => ReporteGeneralWebScreen(
            repositorio: ReportesRepositorioHttp(api),
            empresaId: empresaDePrueba,
            periodo: periodo,
            alCambiarPeriodo: (p) => cambiar(() => periodo = p),
            alVerCartera: () => vistos.add('cartera'),
            alVerPlazas: puedeVerPlazas ? () => vistos.add('plazas') : null,
            abrir: (a) async => bajados.add(a),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder en(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  testWidgets('las cifras son las del servidor, contra el periodo anterior', (tester) async {
    await abrir(tester);

    expect(ultimo('/reports/general').queryParameters, {'period': 'este_mes'});
    expect(find.byKey(const Key('reporte-periodo-etiqueta')), findsOneWidget);
    expect(find.text('1 al 22 de diciembre de 2026'), findsOneWidget);

    expect(en('general-entro', r'$272,000.00'), findsOneWidget);
    expect(en('general-entro', '↑ 12.5 % contra noviembre'), findsOneWidget);
    expect(en('general-salio', r'$182,400.00'), findsOneWidget);
    expect(en('general-salio', '↑ 7.9 % contra noviembre'), findsOneWidget);
    expect(en('general-te-quedo', r'$89,600.00'), findsOneWidget);
    expect(en('general-te-quedo', 'margen 32.9 % · noviembre 30.1 %'), findsOneWidget);
    expect(en('general-personal', '48'), findsOneWidget);
    expect(find.byKey(const Key('general-eventos')), findsNothing);

    expect(en('general-en-que-se-fue', 'Nómina'), findsOneWidget);
    expect(find.byKey(const Key('reporte-seis-meses')), findsOneWidget);
  });

  testWidgets('subir lo que sale se pinta como algo malo, y subir lo que entra como bueno', (tester) async {
    await abrir(tester);

    final entro = tester.widget<Text>(en('general-entro', '↑ 12.5 % contra noviembre'));
    final salio = tester.widget<Text>(en('general-salio', '↑ 7.9 % contra noviembre'));

    expect(entro.style?.color, isNotNull);
    expect(entro.style?.color, isNot(salio.style?.color));
  });

  testWidgets('sin permiso de Personal no se ve el personal: se ven los eventos', (tester) async {
    await abrir(tester, general: generalEnJson(conPersonal: false));

    expect(find.byKey(const Key('general-personal')), findsNothing);
    expect(en('general-eventos', '3'), findsOneWidget);
  });

  testWidgets('«Ver» lleva a la cartera o a las plazas, y sólo si se puede ir', (tester) async {
    await abrir(tester, puedeVerPlazas: false);

    expect(find.text('Entró 12.5 % más que en noviembre'), findsOneWidget);
    expect(find.text('3 plazas sin cubrir'), findsOneWidget);

    // Sólo la cobranza atrasada ofrece «Ver»: lo bueno no lleva a nada y a plazas no se puede ir.
    expect(find.text('Ver'), findsOneWidget);
    await tester.tap(find.text('Ver'));
    await tester.pumpAndSettle();
    expect(vistos, ['cartera']);
  });

  testWidgets('sin nada que avisar se dice', (tester) async {
    await abrir(tester, general: generalEnJson(avisos: const []));

    expect(find.text('Nada fuera de lo normal en este periodo.'), findsOneWidget);
  });

  testWidgets('el periodo elegido viaja al servidor', (tester) async {
    await abrir(tester);

    await tester.tap(find.byKey(const Key('reporte-periodo-este_anio')));
    await tester.pumpAndSettle();

    expect(ultimo('/reports/general').queryParameters, {'period': 'este_anio'});
  });

  testWidgets('el PDF y el Excel bajan el mismo periodo', (tester) async {
    await abrir(
      tester,
      periodo: const PeriodoPedido(PeriodoElegible.elegir, DiaDeNegocio(2026, 10, 1), DiaDeNegocio(2026, 11, 30)),
    );

    await tester.tap(find.byKey(const Key('general-pdf')));
    await tester.pumpAndSettle();
    expect(ultimo('/reports/general/pdf').queryParameters, {
      'period': 'elegir',
      'from': '2026-10-01',
      'to': '2026-11-30',
    });
    expect(bajados.last.nombre, 'Reporte general 2026-12-01 a 2026-12-22.pdf');

    await tester.tap(find.byKey(const Key('general-excel')));
    await tester.pumpAndSettle();
    expect(ultimo('/reports/general/workbook').queryParameters['period'], 'elegir');
    expect(bajados.last.nombre, endsWith('.xlsx'));
  });

  group('el periodo viaja en la dirección', () {
    test('va y vuelve igual', () {
      const elegido = PeriodoPedido(PeriodoElegible.elegir, DiaDeNegocio(2026, 10, 1), DiaDeNegocio(2026, 11, 30));

      expect(PeriodoPedido.deDireccion(elegido.enDireccion), elegido);
      expect(PeriodoPedido.deDireccion(const PeriodoPedido(PeriodoElegible.esteAnio).enDireccion),
          const PeriodoPedido(PeriodoElegible.esteAnio));
      expect(const PeriodoPedido().enDireccion, isEmpty);
    });

    test('«Elegir» sin sus dos días, o lo que no se entiende, es este mes', () {
      for (final p in [
        {'periodo': 'elegir', 'desde': '2026-10-01'},
        {'periodo': 'otro'},
        <String, String>{},
      ]) {
        expect(PeriodoPedido.deDireccion(p), const PeriodoPedido(), reason: '$p');
      }
    });
  });
}

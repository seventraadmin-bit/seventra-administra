// INICIO 13A — la primera pantalla: lo que se ve con cada permiso, el periodo, lo que pide
// atención, las plazas y los atajos. Y el buscador de la barra.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/error/failure.dart';
import 'package:riseg_one/core/error/result.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/avisos/web/presentation/campana_de_avisos.dart';
import 'package:riseg_one/features/finanzas/web/modelos/deudas.dart';
import 'package:riseg_one/features/finanzas/web/modelos/planeacion.dart';
import 'package:riseg_one/features/inicio/web/presentation/buscador_global.dart';
import 'package:riseg_one/features/inicio/web/presentation/inicio_web_screen.dart';
import 'package:riseg_one/features/personal/web/modelos/nomina.dart';
import 'package:riseg_one/features/personal/web/modelos/plantilla.dart';
import 'package:riseg_one/features/personal/web/modelos/tiempo_extra.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../finanzas/web/planeacion_de_prueba.dart';

const _hoy = DiaDeNegocio(2026, 12, 17);

/// El resumen de prueba de Finanzas, con tres días de movimiento en el mes.
ResumenDeFinanzas _dinero({String? mes}) {
  final json = resumenEnJson(mes: mes);
  final pesos = (json['currencies'] as List).first as Map<String, dynamic>;
  (pesos['month'] as Map<String, dynamic>)['days'] = [
    {'date': '2026-12-03', 'inMinor': 0, 'spentMinor': 300000},
    {'date': '2026-12-15', 'inMinor': 1000000, 'spentMinor': 0},
    {'date': '2026-12-17', 'inMinor': 500000, 'spentMinor': 200000},
  ];
  return ResumenDeFinanzas.deJson(json);
}

const _plazas = PlazasDeLaEmpresa(
  serviciosActivos: 7,
  terminanEsteMes: 2,
  pide: 40,
  tiene: 37,
  servicios: [
    PlazasDeUnServicio(servicioId: 's1', servicio: 'Plaza Valle Oriente', cliente: 'Grupo Valle', pide: 18, tiene: 16),
    PlazasDeUnServicio(servicioId: 's2', servicio: 'Hospital San José', cliente: null, pide: 12, tiene: 11),
    PlazasDeUnServicio(servicioId: 's3', servicio: 'Torre Cumbres', cliente: null, pide: 3, tiene: 3),
    PlazasDeUnServicio(servicioId: 's4', servicio: 'Colegio Alpes', cliente: null, pide: 2, tiene: 2),
    PlazasDeUnServicio(servicioId: 's5', servicio: 'Planta Norte', cliente: null, pide: 3, tiene: 3),
    PlazasDeUnServicio(servicioId: 's6', servicio: 'Bodega Sur', cliente: null, pide: 2, tiene: 2),
  ],
);

const _plantilla = ResumenDePlantilla(
  hoy: _hoy,
  activos: 45,
  asignados: 37,
  sinAsignar: 8,
  operativa: ConteoDePlantilla(37, 37, 40),
  administrativa: ConteoDePlantilla(8, 0, 0),
  sinPlantilla: 0,
  entraronEsteMes: 6,
  entradas: [],
  bajasEsteMes: 4,
);

final _nomina = ResumenDeNomina(
  anio: 2026,
  pagadoMenores: 0,
  moneda: 'MXN',
  proximas: [
    ProximaDeUnCalendario(
      calendarioId: 'c1',
      calendario: 'Quincenal',
      inicio: const DiaDeNegocio(2026, 12, 16),
      fin: const DiaDeNegocio(2026, 12, 31),
      pago: const DiaDeNegocio(2026, 12, 31),
      folio: 'NOM-000024',
      totalMenores: 9648000,
      estado: 'cerrada',
    ),
  ],
  sinCalendario: 0,
);

const _credito = TotalDeDeudas(
  moneda: 'MXN',
  activas: 3,
  debeMenores: 0,
  tarjetas: 2,
  disponibleMenores: 8500000,
  porPagarMenores: 0,
  porPagar: [],
);

const _tiemposExtra = ResumenDeTiemposExtra(
  coberturas: 22,
  totalMenores: 1430000,
  moneda: 'MXN',
  serviciosCubiertos: 4,
  faltasCubiertas: 10,
  porFaltas: 10,
  porVacantes: 12,
  porOtroMotivo: 0,
  servicioQueMasPidio: null,
);

void main() {
  late List<String> abiertos;
  late List<DiaDeNegocio?> mesesPedidos;

  setUp(() {
    abiertos = [];
    mesesPedidos = [];
  });

  GrupoDeAvisos grupo(String nombre, List<(String, RisegStatusTone)> filas) => GrupoDeAvisos(
    nombre: nombre,
    leer: () async => [
      for (final (t, u) in filas)
        FilaDeAviso(titulo: t, detalle: 'detalle de $t', urgencia: u, alAbrir: () => abiertos.add(t)),
    ],
    verTodos: () => abiertos.add('todos $nombre'),
  );

  FuentesDelInicio todas({bool falloLaNomina = false, List<GrupoDeAvisos>? avisos}) => FuentesDelInicio(
    dinero: (mes) async {
      mesesPedidos.add(mes);
      return Result.ok(_dinero(mes: mes?.enTexto));
    },
    credito: () async => const Result.ok(_credito),
    nomina: () async => falloLaNomina
        ? const Result.failure(UnknownFailure('sin red'))
        : Result.ok(_nomina),
    plantilla: () async => const Result.ok(_plantilla),
    plazas: () async => const Result.ok(_plazas),
    tiemposExtra: () async => const Result.ok(_tiemposExtra),
    eventos: () async => const Result.ok([]),
    ultimos: () async => Result.ok([
      (titulo: 'Registró el cobro PAG-000031', quien: 'Ana Ruiz', cuando: DateTime(2026, 12, 17, 9, 40), tipo: 'payment'),
      (titulo: 'Dio de alta a Mario Treviño', quien: 'Jorge Salas', cuando: DateTime(2026, 12, 16, 18), tipo: 'employee'),
    ]),
    avisos: avisos ?? const [],
  );

  Future<void> montar(
    WidgetTester tester, {
    FuentesDelInicio? fuentes,
    List<AtajoDelInicio> atajos = const [],
    AccionesDelInicio acciones = const AccionesDelInicio(),
  }) async {
    tester.view.physicalSize = const Size(1600, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: InicioWebScreen(
            fuentes: fuentes ?? todas(),
            empresa: 'Servicios del Valle',
            usuario: 'Laura Méndez',
            hoy: _hoy,
            ahora: () => DateTime(2026, 12, 17, 10),
            atajos: atajos,
            acciones: acciones,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('La portada', () {
    testWidgets('saluda por el nombre y dice cómo está la empresa', (tester) async {
      await montar(tester);

      expect(find.text('Buenos días, Laura'), findsOneWidget);
      expect(find.text('Así está Servicios del Valle hoy. Cada número te lleva a su pantalla.'), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('inicio-tienes')), matching: find.text(r'$30,000.00')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(const Key('inicio-te-deben')), matching: find.textContaining(r'$12,000.00 ya atrasado')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(const Key('inicio-nomina')), matching: find.text(r'$96,480.00')),
        findsOneWidget,
      );
      expect(find.text('Quincenal · se paga el jue 31 dic'), findsOneWidget);
    });

    testWidgets('el periodo cambia el cuarto número: mes, hoy y semana', (tester) async {
      await montar(tester);

      Finder quedo(String texto) =>
          find.descendant(of: find.byKey(const Key('inicio-te-quedo')), matching: find.text(texto));

      expect(quedo('Este mes te quedó'), findsOneWidget);
      expect(quedo(r'$50,500.00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('inicio-periodo-hoy')));
      await tester.pumpAndSettle();
      expect(quedo('Hoy te quedó'), findsOneWidget);
      expect(quedo(r'$3,000.00'), findsOneWidget);

      // DEL LUNES 14 A HOY: entró $15,000 y salió $2,000. El día 3 no cuenta.
      await tester.tap(find.byKey(const Key('inicio-periodo-semana')));
      await tester.pumpAndSettle();
      expect(quedo('Esta semana te quedó'), findsOneWidget);
      expect(quedo(r'$13,000.00'), findsOneWidget);
    });

    testWidgets('«Elegir» pide otro mes y lo vuelve a leer', (tester) async {
      await montar(tester);

      await tester.tap(find.byKey(const Key('inicio-periodo-otro')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inicio-mes-2026-10-01')));
      await tester.pumpAndSettle();

      expect(mesesPedidos.last, const DiaDeNegocio(2026, 10, 1));
      expect(find.text('En octubre te quedó'), findsOneWidget);

      // VOLVER A «MES» ES VOLVER A ESTE.
      await tester.tap(find.byKey(const Key('inicio-periodo-mes')));
      await tester.pumpAndSettle();
      expect(mesesPedidos.last, isNull);
      expect(find.text('Este mes te quedó'), findsOneWidget);
    });

    testWidgets('sin Finanzas no hay dinero: ni portada de dinero, ni gráfica, ni selector', (tester) async {
      await montar(
        tester,
        fuentes: FuentesDelInicio(
          plazas: () async => const Result.ok(_plazas),
          plantilla: () async => const Result.ok(_plantilla),
        ),
      );

      expect(find.text('Buenos días, Laura'), findsOneWidget);
      expect(find.byKey(const Key('inicio-tienes')), findsNothing);
      expect(find.byKey(const Key('inicio-te-quedo')), findsNothing);
      expect(find.byKey(const Key('inicio-grafica')), findsNothing);
      expect(find.byKey(const Key('inicio-cobranza')), findsNothing);
      expect(find.byKey(const Key('inicio-credito')), findsNothing);
      expect(find.byKey(const Key('inicio-periodo-mes')), findsNothing);
      expect(find.byKey(const Key('inicio-lo-ultimo')), findsNothing);
      // Y LO SUYO SÍ.
      expect(find.byKey(const Key('inicio-plazas-por-servicio')), findsOneWidget);
    });

    testWidgets('una parte que no se lee no tumba a las demás', (tester) async {
      await montar(tester, fuentes: todas(falloLaNomina: true));

      expect(
        find.descendant(of: find.byKey(const Key('inicio-tienes')), matching: find.text(r'$30,000.00')),
        findsOneWidget,
      );
      expect(find.text('No se pudo leer'), findsOneWidget);
    });
  });

  group('Las tarjetas y las plazas', () {
    testWidgets('servicios, plazas, eventos y crédito dicen sus números', (tester) async {
      await montar(tester);

      expect(find.descendant(of: find.byKey(const Key('inicio-servicios')), matching: find.text('7')), findsOneWidget);
      expect(find.text('2 terminan este mes'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('inicio-plazas')), matching: find.text('37 de 40')), findsOneWidget);
      expect(find.text('3 vacías'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('inicio-eventos')), matching: find.text('0')), findsOneWidget);
      expect(find.text(r'$85,000.00'), findsOneWidget);
      expect(find.text('en 2 tarjetas'), findsOneWidget);
    });

    testWidgets('las plazas por servicio dicen cómo va cada uno, y se ven todas al pedirlo', (tester) async {
      var abierto = '';
      await montar(tester, acciones: AccionesDelInicio(alAbrirServicio: (s) => abierto = s));

      expect(find.text('faltan 2'), findsOneWidget);
      expect(find.text('falta 1'), findsOneWidget);
      expect(find.text('completo'), findsNWidgets(3));
      expect(find.text('Bodega Sur'), findsNothing);

      await tester.tap(find.byKey(const Key('inicio-plazas-todas')));
      await tester.pumpAndSettle();
      expect(find.text('Bodega Sur'), findsOneWidget);

      await tester.tap(find.text('Plaza Valle Oriente · Grupo Valle'));
      expect(abierto, 's1');

      expect(find.text('45 · 37 en servicios'), findsOneWidget);
      expect(find.text('+6 · −4 este mes'), findsOneWidget);
      expect(find.text(r'$14,300.00 · 22 turnos'), findsOneWidget);
    });

    testWidgets('la cobranza separa lo atrasado, lo de esta semana y lo de después', (tester) async {
      await montar(tester);

      final cobranza = find.byKey(const Key('inicio-cobranza'));
      expect(find.descendant(of: cobranza, matching: find.text(r'$12,000.00')), findsOneWidget);
      expect(find.descendant(of: cobranza, matching: find.text(r'$0.00')), findsOneWidget);
      expect(find.descendant(of: cobranza, matching: find.text(r'$60,000.00')), findsNWidgets(2));
      expect(find.descendant(of: cobranza, matching: find.text('1 cobro, el 22')), findsOneWidget);
    });
  });

  group('Lo que pide atención', () {
    testWidgets('junta los grupos de la campana, lo urgente primero, y cada fila abre lo suyo', (tester) async {
      await montar(
        tester,
        fuentes: todas(
          avisos: [
            grupo('Activos por atender', [('Verificación de la Hilux', RisegStatusTone.warning)]),
            grupo('Cuentas por cobrar', [('3 cobros atrasados', RisegStatusTone.error)]),
          ],
        ),
      );

      final primero = tester.getTopLeft(find.text('3 cobros atrasados'));
      final segundo = tester.getTopLeft(find.text('Verificación de la Hilux'));
      expect(primero.dy, lessThan(segundo.dy));
      expect(find.text('Cuentas por cobrar'), findsOneWidget);

      await tester.tap(find.text('Verificación de la Hilux'));
      expect(abiertos, ['Verificación de la Hilux']);
    });

    testWidgets('sin nada pendiente lo dice', (tester) async {
      await montar(tester, fuentes: todas(avisos: [grupo('Cuentas por cobrar', [])]));

      expect(find.text('Nada pendiente. Todo está al día.'), findsOneWidget);
    });

    testWidgets('más de siete se ven todas al pedirlo', (tester) async {
      await montar(
        tester,
        fuentes: todas(
          avisos: [
            grupo('Uno', [for (var i = 1; i <= 5; i++) ('Aviso A$i', RisegStatusTone.info)]),
            grupo('Dos', [for (var i = 1; i <= 4; i++) ('Aviso B$i', RisegStatusTone.info)]),
          ],
        ),
      );

      expect(find.text('Aviso B3'), findsNothing);
      await tester.tap(find.text('Ver los 9'));
      await tester.pumpAndSettle();
      expect(find.text('Aviso B4'), findsOneWidget);
    });
  });

  group('Los atajos y lo último', () {
    testWidgets('cada atajo hace lo suyo, y sin atajos no hay tarjeta', (tester) async {
      var pulsado = '';
      await montar(
        tester,
        atajos: [
          (icono: Icons.event_outlined, texto: 'Nuevo evento', alPulsar: () => pulsado = 'evento'),
        ],
      );

      await tester.tap(find.text('Nuevo evento'));
      expect(pulsado, 'evento');

      await montar(tester);
      expect(find.byKey(const Key('inicio-atajos')), findsNothing);
    });

    testWidgets('lo último que pasó dice quién y hace cuánto', (tester) async {
      await montar(tester);

      expect(find.text('Registró el cobro PAG-000031'), findsOneWidget);
      expect(find.text('Ana Ruiz · hace 20 min'), findsOneWidget);
      expect(find.text('Jorge Salas · ayer'), findsOneWidget);
    });
  });

  group('hace cuánto', () {
    final ahora = DateTime(2026, 12, 17, 10);

    test('minutos, horas, ayer y días de la semana', () {
      expect(haceCuanto(DateTime(2026, 12, 17, 9, 59, 30), ahora), 'ahora');
      expect(haceCuanto(DateTime(2026, 12, 17, 9, 15), ahora), 'hace 45 min');
      expect(haceCuanto(DateTime(2026, 12, 17, 7), ahora), 'hace 3 h');
      expect(haceCuanto(DateTime(2026, 12, 16, 23), ahora), 'ayer');
      expect(haceCuanto(DateTime(2026, 12, 14, 12), ahora), 'lun 14');
      expect(haceCuanto(DateTime(2026, 12, 1, 12), ahora), '1 dic');
    });
  });

  group('El buscador', () {
    Future<void> montarBuscador(WidgetTester tester, List<FuenteDeBusqueda> fuentes) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: MarcaSeventra.tema(),
          home: Scaffold(body: Center(child: CajaDeBusqueda(fuentes: fuentes))),
        ),
      );
    }

    testWidgets('busca en todas las fuentes, agrupa, y abrir lleva a su lugar', (tester) async {
      final buscados = <String>[];
      await montarBuscador(tester, [
        (
          nombre: 'Personal',
          icono: Icons.badge_outlined,
          buscar: (t) async {
            buscados.add(t);
            return [(titulo: 'Mario Treviño Cano', detalle: 'Guardia · Plaza Valle', alAbrir: () => abiertos.add('mario'))];
          },
        ),
        (nombre: 'Clientes', icono: Icons.storefront_outlined, buscar: (t) async => <ResultadoDeBusqueda>[]),
        (nombre: 'Activos', icono: Icons.inventory_2_outlined, buscar: (t) async => throw Exception('no')),
      ]);

      await tester.tap(find.byKey(const Key('buscador-abrir')));
      await tester.pumpAndSettle();
      expect(find.text('Busca en personal, clientes y activos.'), findsOneWidget);

      // UNA LETRA NO BUSCA.
      await tester.enterText(find.byKey(const Key('buscador-texto')), 'm');
      await tester.pump(const Duration(milliseconds: 400));
      expect(buscados, isEmpty);

      await tester.enterText(find.byKey(const Key('buscador-texto')), 'mar');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(buscados, ['mar']);
      expect(find.text('PERSONAL'), findsOneWidget);
      expect(find.text('CLIENTES'), findsNothing);
      expect(find.text('No se pudo buscar en activos.'), findsOneWidget);

      await tester.tap(find.text('Mario Treviño Cano'));
      await tester.pumpAndSettle();
      expect(abiertos, ['mario']);
      expect(find.byKey(const Key('buscador-texto')), findsNothing);
    });

    testWidgets('sin resultados lo dice con lo que se buscó', (tester) async {
      await montarBuscador(tester, [
        (nombre: 'Clientes', icono: Icons.storefront_outlined, buscar: (t) async => <ResultadoDeBusqueda>[]),
      ]);

      await tester.tap(find.byKey(const Key('buscador-abrir')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('buscador-texto')), 'zzz');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('No se encontró nada con «zzz».'), findsOneWidget);
    });
  });
}

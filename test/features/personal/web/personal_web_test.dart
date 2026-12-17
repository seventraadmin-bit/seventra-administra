// PERSONAL 6 — consultar: Empleados, el expediente y Bajas.
//
// Lo que defienden: que los filtros viajen al servidor (la lista pagina), que cada bloque del
// expediente pida su permiso y no se pida lo que no toca, que quien se fue se vea en gris con
// sus antecedentes, y que las bajas digan su periodo, sus cifras y la rotación temprana.
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/personal/web/datos/personal_repositorio_http.dart';
import 'package:riseg_one/features/personal/web/modelos/plantilla.dart';
import 'package:riseg_one/features/personal/web/presentation/bajas_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/empleados_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/expediente_web_screen.dart';
import 'package:riseg_one/features/personal/web/presentation/piezas_de_personal.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'personal_de_prueba.dart';

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];
  final archivos = <ArchivoParaAbrir>[];
  var vioBajas = 0;

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    archivos.clear();
    vioBajas = 0;
  });

  Iterable<http.Request> gets(String fin) =>
      pedidos.where((p) => p.method == 'GET' && p.url.path.endsWith(fin));

  Future<void> montar(
    WidgetTester tester,
    Widget Function(PersonalRepositorioHttp repositorio) pantalla, {
    http.Response? Function(http.Request p)? responde,
  }) async {
    tester.view.physicalSize = const Size(1440, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = PersonalRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return responde?.call(p) ?? respuestaDePersonal(p);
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

  Future<void> elegir<T>(WidgetTester tester, String llave, T valor) async {
    tester.widget<RisegSelect<T>>(find.byKey(Key(llave))).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  // =========================================================================
  test('el domicilio no repite «Col.» si ya lo escribieron', () {
    Domicilio en(String colonia) => Domicilio(
      calle: 'Calle 5 de Mayo',
      exterior: '214',
      colonia: colonia,
      municipio: 'Puebla',
      estado: 'Puebla',
      codigoPostal: '72000',
    );

    expect(en('Centro').renglones[1], 'Col. Centro');
    expect(en('Col. Centro').renglones[1], 'Col. Centro');
    expect(en('colonia Centro').renglones[1], 'colonia Centro');
    expect(en('Colinas del Sur').renglones[1], 'Col. Colinas del Sur');
  });

  // =========================================================================
  group('el tiempo', () {
    test('antigüedad y duración cuentan el primer y el último día', () {
      expect(antiguedad(const DiaDeNegocio(2026, 12, 2), const DiaDeNegocio(2026, 12, 17)), '16 días');
      expect(
        antiguedad(const DiaDeNegocio(2026, 10, 28), const DiaDeNegocio(2026, 12, 17)),
        '1 mes 20 días',
      );
      expect(
        antiguedad(const DiaDeNegocio(2024, 5, 2), const DiaDeNegocio(2026, 12, 17)),
        '2 años 7 meses',
      );
      expect(duracion(const DiaDeNegocio(2025, 1, 1), const DiaDeNegocio(2025, 12, 31)), '1 año');
      expect(duracion(const DiaDeNegocio(2026, 12, 1), const DiaDeNegocio(2026, 12, 1)), '1 día');
    });

    test('el próximo aniversario y la edad', () {
      expect(
        proximoAniversario(const DiaDeNegocio(2024, 5, 2), const DiaDeNegocio(2026, 12, 17)),
        const DiaDeNegocio(2027, 5, 2),
      );
      expect(
        proximoAniversario(const DiaDeNegocio(2020, 2, 29), const DiaDeNegocio(2026, 1, 10)),
        const DiaDeNegocio(2026, 2, 28),
      );
      expect(edad(const DiaDeNegocio(1994, 9, 14), const DiaDeNegocio(2026, 9, 13)), 31);
      expect(edad(const DiaDeNegocio(1994, 9, 14), const DiaDeNegocio(2026, 9, 14)), 32);
    });

    test('el sueldo vigente es el válido que aplica hoy', () {
      TramoDeSueldo tramo(DiaDeNegocio desde, DiaDeNegocio? hasta, {bool valido = true}) =>
          TramoDeSueldo(
            mensualMenores: 1,
            bonoMenores: 0,
            moneda: 'MXN',
            desde: desde,
            hasta: hasta,
            valido: valido,
          );

      final hoy = const DiaDeNegocio(2026, 12, 17);
      final viejo = tramo(const DiaDeNegocio(2025, 1, 1), const DiaDeNegocio(2026, 6, 30));
      final anulado = tramo(const DiaDeNegocio(2026, 7, 1), null, valido: false);
      final vigente = tramo(const DiaDeNegocio(2026, 7, 1), null);

      expect(TramoDeSueldo.vigente([viejo, anulado, vigente], hoy), same(vigente));
      expect(TramoDeSueldo.vigente([viejo, anulado], hoy), isNull);
    });
  });

  // =========================================================================
  group('Empleados', () {
    Future<void> laLista(WidgetTester tester, {http.Response? Function(http.Request)? responde}) =>
        montar(
          tester,
          (r) => EmpleadosWebScreen(
            repositorio: r,
            empresaId: empresaDePrueba,
            alAbrir: abiertos.add,
            alVerBajas: () => vioBajas++,
          ),
          responde: responde,
        );

    testWidgets('dice cuántos trabajan hoy, dónde y quién falta de asignar', (tester) async {
      await laLista(tester);

      expect(find.text('48 personas'), findsOneWidget);
      expect(find.text('45 asignadas · 94 %'), findsOneWidget);
      expect(find.text('3 sin asignar'), findsOneWidget);
      expect(find.text('en 9 servicios · 38 asignadas'), findsOneWidget);
      expect(find.text('en 2 sucursales · todas asignadas'), findsOneWidget);
      expect(find.text('Héctor Navarro y Sofía Benítez'), findsOneWidget);

      expect(find.text('Carlos Fernando Ríos Lugo'), findsOneWidget);
      expect(find.text('Monterrey, N.L.'), findsOneWidget);
      expect(find.text('Sin asignar'), findsOneWidget);
      expect(find.text('Matriz'), findsOneWidget);
      expect(find.text('Administrativo'), findsOneWidget);
      expect(find.text('2/may/2024'), findsOneWidget);

      // SÓLO LOS ACTIVOS: los que se fueron están en Bajas.
      expect(gets('/employees').single.url.queryParameters['status'], 'active');
    });

    testWidgets('los filtros viajan al servidor, no filtran la página', (tester) async {
      await laLista(tester);

      await elegir<Plantilla?>(tester, 'empleados-filtro-plantilla', Plantilla.administrativa);
      await elegir<String?>(tester, 'empleados-filtro-asignacion', 'unassigned');
      await elegir<String?>(tester, 'empleados-filtro-puesto', 'pos-guardia');
      await elegir<String?>(tester, 'empleados-filtro-turno', 'turno-12');

      final q = gets('/employees').last.url.queryParameters;
      expect(q['staffing'], 'administrativa');
      expect(q['assignment'], 'unassigned');
      expect(q['positionId'], 'pos-guardia');
      expect(q['shiftModalityId'], 'turno-12');
    });

    testWidgets('sin permiso de Organización ni de Comercial no ofrece esos filtros', (tester) async {
      await laLista(
        tester,
        responde: (p) =>
            p.url.path.endsWith('/positions') || p.url.path.endsWith('/shift-modalities')
            ? enJson(const {'code': 'forbidden'}, 403)
            : null,
      );

      expect(find.byKey(const Key('empleados-filtro-puesto')), findsNothing);
      expect(find.byKey(const Key('empleados-filtro-turno')), findsNothing);
      expect(find.byKey(const Key('empleados-filtro-plantilla')), findsOneWidget);
    });

    testWidgets('abre un expediente y lleva a Bajas', (tester) async {
      await laLista(tester);

      await tester.tap(find.text('Carlos Fernando Ríos Lugo'));
      await tester.pumpAndSettle();
      expect(abiertos, [carlosId]);

      await tester.tap(find.byKey(const Key('empleados-ver-bajas')));
      await tester.pumpAndSettle();
      expect(vioBajas, 1);
    });
  });

  // =========================================================================
  group('el expediente', () {
    Future<void> elExpediente(
      WidgetTester tester, {
      String id = carlosId,
      PermisosDelExpediente permisos = (protegidos: false, sueldo: false),
    }) => montar(
      tester,
      (r) => ExpedienteWebScreen(
        repositorio: r,
        empresaId: empresaDePrueba,
        empleadoId: id,
        permisos: permisos,
        volverA: 'Empleados',
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        abrir: archivos.add,
      ),
    );

    testWidgets('con personal.read: sus datos, su historial, sus documentos y fichas', (
      tester,
    ) async {
      await elExpediente(tester);

      expect(find.byKey(const Key('expediente-portada')), findsOneWidget);
      expect(find.text('Carlos Fernando Ríos Lugo'), findsOneWidget);
      expect(find.text('Masculino · Casado'), findsOneWidget);
      expect(find.text('Martha Lugo (madre) · 8198765432'), findsOneWidget);
      expect(find.text('Col. Mitras Norte'), findsOneWidget);
      expect(find.text('2/may/2024 — hoy'), findsOneWidget);
      expect(find.text('Renuncia'), findsOneWidget);
      expect(find.text('FICHA-000012'), findsOneWidget);

      // CURP, RFC, NSS, TELÉFONO, CORREO Y BANCO NO SE PINTAN, aunque llegaran (decisión
      // del dueño, 17-dic-2026): una sola nota con candado en su lugar.
      expect(find.text('RILC940914HNLSGR08'), findsNothing);
      expect(find.text('CURP'), findsNothing);
      expect(find.text('Teléfono'), findsNothing);
      expect(find.byKey(const Key('expediente-datos-protegidos')), findsOneWidget);

      // LO PROTEGIDO Y EL SUELDO NI SE PIDEN.
      expect(find.byKey(const Key('expediente-evaluaciones')), findsNothing);
      expect(find.text('Sueldo mensual'), findsNothing);
      expect(gets('/banking'), isEmpty);
      expect(gets('/evaluations'), isEmpty);
      expect(gets('/salary-terms'), isEmpty);
    });

    testWidgets('con los permisos aparte: el sueldo, el banco enmascarado y el antidoping', (
      tester,
    ) async {
      await elExpediente(tester, permisos: (protegidos: true, sueldo: true));

      expect(find.text('RILC940914HNLSGR08'), findsOneWidget);
      expect(find.byKey(const Key('expediente-datos-protegidos')), findsNothing);
      expect(find.text(r'$11,400.00'), findsOneWidget);
      expect(find.text(r'$800.00'), findsOneWidget);
      expect(find.text('BBVA · CLABE •••• 4471'), findsOneWidget);
      expect(find.text('AMP −'), findsOneWidget);
      expect(find.text('OPI no aplica'), findsOneWidget);
      expect(find.text('Pendiente'), findsNWidgets(2));
    });

    testWidgets('abre un documento', (tester) async {
      await elExpediente(tester);

      await tester.ensureVisible(find.byKey(const Key('documento-abrir-doc-1')));
      await tester.tap(find.byKey(const Key('documento-abrir-doc-1')));
      await tester.pumpAndSettle();

      expect(archivos.single.nombre, 'INE');
      expect(archivos.single.tipo, 'application/pdf');
    });

    testWidgets('quien se fue: en gris, con su baja y sus antecedentes', (tester) async {
      await elExpediente(tester, id: jorgeId);

      expect(find.byKey(const Key('expediente-portada-baja')), findsOneWidget);
      expect(find.text('Ya no trabaja aquí desde el 9 de diciembre de 2026'), findsOneWidget);
      expect(find.byKey(const Key('expediente-antecedentes')), findsOneWidget);
      expect(find.byKey(const Key('expediente-la-baja')), findsOneWidget);
      expect(find.text('Dejó de presentarse desde el 6 de diciembre.'), findsOneWidget);
      expect(find.text('Residencial Los Encinos'), findsOneWidget);
      // NO SE ENSEÑA DÓNDE TRABAJA: ya no trabaja.
      expect(find.byKey(const Key('expediente-donde')), findsNothing);
    });

    testWidgets('un empleado que no es de esta empresa', (tester) async {
      await montar(
        tester,
        (r) => ExpedienteWebScreen(
          repositorio: r,
          empresaId: empresaDePrueba,
          empleadoId: 'otro',
          permisos: (protegidos: false, sueldo: false),
          volverA: 'Bajas',
          alVolver: () {},
          alConocerElNombre: (_, _) {},
        ),
      );

      expect(find.text('Esa persona no está en esta empresa.'), findsOneWidget);
      expect(find.text('Volver a Bajas'), findsOneWidget);
    });
  });

  // =========================================================================
  group('Bajas', () {
    Future<void> lasBajas(WidgetTester tester) => montar(
      tester,
      (r) => BajasWebScreen(repositorio: r, empresaId: empresaDePrueba, alAbrir: abiertos.add),
    );

    testWidgets('los últimos 3 meses: cifras, rotación temprana y por qué se fueron', (
      tester,
    ) async {
      await lasBajas(tester);

      final hoy = DiaDeNegocio.hoy();
      final q = gets('/personnel/terminations').single.url.queryParameters;
      final inicio = hoy.mes > 2
          ? DiaDeNegocio(hoy.anio, hoy.mes - 2, 1)
          : DiaDeNegocio(hoy.anio - 1, hoy.mes + 10, 1);
      expect(q['from'], inicio.enTexto);

      expect(find.text('del 1 de octubre al 17 de diciembre de 2026'), findsOneWidget);
      expect(find.text('6.4 %'), findsOneWidget);
      expect(find.text('8.3 meses'), findsOneWidget);
      expect(find.text('de una plantilla de 48'), findsOneWidget);
      expect(find.byKey(const Key('bajas-tempranas')), findsOneWidget);
      expect(find.text('1 persona se fue antes de cumplir 30 días'), findsOneWidget);
      expect(find.text('2 · 67 %'), findsOneWidget);
      expect(find.text('Jorge Alberto Fuentes Garza'), findsOneWidget);
    });

    testWidgets('el mes en curso no manda fechas', (tester) async {
      await lasBajas(tester);

      await tester.tap(find.byKey(const Key('bajas-periodo-esteMes')));
      await tester.pumpAndSettle();

      expect(gets('/personnel/terminations').last.url.queryParameters, isEmpty);
    });

    testWidgets('filtra por motivo y abre el expediente', (tester) async {
      await lasBajas(tester);

      await elegir<String?>(tester, 'bajas-filtro-motivo', 'Renuncia');
      expect(find.text('Patricia Garza Rendón'), findsOneWidget);
      expect(find.text('Iván Torres Medina'), findsNothing);

      await tester.tap(find.text('Patricia Garza Rendón'));
      await tester.pumpAndSettle();
      expect(abiertos, ['e12']);
    });
  });
}

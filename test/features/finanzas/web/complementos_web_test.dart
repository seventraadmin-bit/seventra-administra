// COBRANZA F6 — qué pagos faltan de complementar y cuáles ya están.
//
// Lo que defienden: que los cancelados nunca salgan junto a los registrados, que el XML llene y
// no decida, que se avise antes de bloquear un pago con dinero sin aplicar, y que cada acto pida
// su permiso, su motivo y la versión que se vio.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/archivos/elegir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/complementos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/cuentas_por_cobrar_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/complemento.dart';
import 'package:riseg_one/features/finanzas/web/presentation/complemento_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/complementos_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'complementos_de_prueba.dart';

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];
  final bajados = <ArchivoParaAbrir>[];
  const diciembre = DiaDeNegocio(2026, 12, 1);

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    bajados.clear();
  });

  Iterable<http.Request> mandados(String fin) =>
      pedidos.where((p) => p.method == 'POST' && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(String fin) =>
      jsonDecode(mandados(fin).last.body) as Map<String, dynamic>;

  Future<ArchivoElegido?> unArchivo(List<String> extensiones) async => ArchivoElegido(
    nombre: 'complemento.${extensiones.first}',
    bytes: Uint8List.fromList([1, 2, 3]),
  );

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

  Future<void> abrirLista(
    WidgetTester tester, {
    VistaDeComplementos vista = const VistaDeComplementos(mes: diciembre),
    bool puedeRegistrar = true,
    http.Response? Function(http.Request p)? responde,
  }) async {
    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return responde?.call(p) ?? respuestaDeComplementos(p);
    });
    final guardia = GuardiaDeSalida();

    await montar(
      tester,
      StatefulBuilder(
        builder: (context, cambiar) => ComplementosWebScreen(
          repositorio: ComplementosRepositorioHttp(api),
          cuentas: CuentasPorCobrarRepositorioHttp(api),
          clientes: ClientesRepositorioHttp(api),
          empresaId: empresaDePrueba,
          vista: vista,
          puedeRegistrar: puedeRegistrar,
          guardia: guardia,
          alCambiarVista: (v) => cambiar(() => vista = v),
          alAbrirComplemento: (id) {
            // Lo mismo que en los pagos: el cuadro todavía se está cerrando.
            expect(guardia.hayCambiosSinGuardar, isFalse);
            abiertos.add(id);
          },
          alAbrirPago: abiertos.add,
          elegir: unArchivo,
        ),
      ),
    );
  }

  Future<void> abrirUno(
    WidgetTester tester, {
    Map<String, dynamic>? detalle,
    bool puedeRegistrar = true,
    bool puedeCorregir = true,
    bool puedeCancelar = true,
  }) async {
    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return respuestaDeComplementos(p, detalle: detalle);
    });

    await montar(
      tester,
      ComplementoWebScreen(
        repositorio: ComplementosRepositorioHttp(api),
        empresaId: empresaDePrueba,
        complementoId: 'k1',
        puedeRegistrar: puedeRegistrar,
        puedeCorregir: puedeCorregir,
        puedeCancelar: puedeCancelar,
        guardia: GuardiaDeSalida(),
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        alAbrirPago: abiertos.add,
        alAbrirCuenta: abiertos.add,
        alAbrirComplemento: abiertos.add,
        elegir: unArchivo,
        abrir: (a) async => bajados.add(a),
      ),
    );
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    final boton = find.byKey(Key(llave));
    await tester.ensureVisible(boton);
    await tester.tap(boton);
    await tester.pumpAndSettle();
  }

  Finder campo(String llave) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.byType(EditableText));

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await tester.enterText(campo(llave), texto);
    await tester.pumpAndSettle();
  }

  String escrito(WidgetTester tester, String llave) =>
      tester.widget<EditableText>(campo(llave)).controller.text;

  group('las listas', () {
    testWidgets('los pendientes dicen qué falta y abren su pago', (tester) async {
      await abrirLista(tester);

      expect(find.text('Pendientes · 3'), findsOneWidget);
      expect(find.text('A-1042, A-1055 y A-1061'), findsOneWidget);
      expect(find.text(r'$60,000.00'), findsOneWidget);
      // Lo de meses pasados es lo que se olvida: aquí no se filtra por mes.
      expect(find.byKey(const Key('complementos-filtro-mes')), findsNothing);

      await tester.tap(find.text('PAG-000014'));
      expect(abiertos, ['p14']);
    });

    testWidgets('sin permiso no se ofrece registrar', (tester) async {
      await abrirLista(tester, puedeRegistrar: false);

      expect(find.byKey(const Key('complementos-registrar-p14')), findsNothing);
    });

    testWidgets('los cancelados van aparte, y dicen qué les sigue', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'complementos-registrados');

      expect(find.text('CP-231'), findsOneWidget);
      expect(find.text('CP-226'), findsNothing);
      expect(pedidos.last.url.queryParameters['month'], '2026-12-01');

      await tocar(tester, 'complementos-cancelados');

      expect(find.text('CP-231'), findsNothing);
      expect(find.text('Forma de pago equivocada'), findsNWidgets(2));
      expect(find.text('Lo sustituye CP-231'), findsOneWidget);
      expect(find.text('Falta registrar el nuevo'), findsOneWidget);
    });

    testWidgets('si no falta ninguno lo dice, sin contador', (tester) async {
      await abrirLista(
        tester,
        responde: (p) => p.url.path.endsWith('/summary')
            ? enJson({'pending': 0})
            : p.url.path.endsWith('/pending')
            ? enJson({'items': <Object>[], 'nextCursor': null})
            : null,
      );

      expect(find.text('Pendientes'), findsOneWidget);
      expect(find.text('No falta ningún complemento'), findsOneWidget);
    });

    testWidgets('la siguiente página se agrega a la primera', (tester) async {
      await abrirLista(
        tester,
        responde: (p) => !p.url.path.endsWith('/pending')
            ? null
            : p.url.queryParameters['cursor'] == null
            ? enJson({
                'items': [pendienteEnJson()],
                'nextCursor': 'mas',
              })
            : enJson({
                'items': [
                  {...pendienteEnJson(), 'paymentId': 'p10', 'code': 'PAG-000010'},
                ],
                'nextCursor': null,
              }),
      );
      await tocar(tester, 'complementos-cargar-mas');

      expect(find.text('PAG-000014'), findsOneWidget);
      expect(find.text('PAG-000010'), findsOneWidget);
      expect(find.byKey(const Key('complementos-cargar-mas')), findsNothing);
    });

    test('la dirección recuerda qué se veía', () {
      const vista = VistaDeComplementos(
        mes: null,
        lista: ListaDeComplementos.cancelados,
        clienteId: 'c1',
        texto: 'CP',
      );

      expect(VistaDeComplementos.deDireccion(vista.enDireccion, hoy: diciembre), vista);
      expect(
        VistaDeComplementos.deDireccion(const {'mes': 'xx'}, hoy: const DiaDeNegocio(2026, 12, 16)),
        const VistaDeComplementos(mes: diciembre),
      );
    });
  });

  group('registrar', () {
    testWidgets('el XML llena todo, dice que corresponde y sube con su PDF', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'complementos-registrar-p14');
      await tocar(tester, 'complemento-subir-xml');

      expect(mandados('/read-xml').single.body, contains('p14'));
      expect(find.textContaining('Corresponde a este pago'), findsOneWidget);
      expect(escrito(tester, 'complemento-fiscal'), uuidDePrueba);
      expect(escrito(tester, 'complemento-serie'), 'CP');

      await tocar(tester, 'complemento-pdf');
      await tocar(tester, 'complemento-guardar');

      expect(cuerpo('/complements'), {
        'paymentId': 'p14',
        'expectedVersion': 3,
        'uuid': uuidDePrueba,
        'series': 'CP',
        'folio': '231',
        'stampedOn': '2026-12-11',
        'amountMinor': 6000000,
        'notes': null,
      });
      expect(mandados('/complements/k1/files'), hasLength(2));
      expect(abiertos, ['k1']);
    });

    testWidgets('lo que no coincide se avisa y no impide', (tester) async {
      await abrirLista(
        tester,
        responde: (p) => p.url.path.endsWith('/read-xml')
            ? enJson(xmlEnJson(importe: 5500000, avisos: ['Es por menos de lo que se aplicó.']))
            : null,
      );
      await tocar(tester, 'complementos-registrar-p14');
      await tocar(tester, 'complemento-subir-xml');

      expect(find.text('Es por menos de lo que se aplicó.'), findsOneWidget);
      expect(find.textContaining('Corresponde a este pago'), findsNothing);

      await tocar(tester, 'complemento-guardar');
      expect(cuerpo('/complements')['amountMinor'], 5500000);
    });

    testWidgets('a mano pide lo que falta y no manda nada', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'complementos-registrar-p14');
      await escribir(tester, 'complemento-importe', '50000');

      expect(find.byKey(const Key('complemento-diferencia')), findsOneWidget);

      await escribir(tester, 'complemento-fiscal', '7C1D');
      await tocar(tester, 'complemento-guardar');

      expect(find.textContaining('No está completo'), findsOneWidget);
      expect(find.text('Falta la fecha en que se timbró.'), findsOneWidget);
      expect(mandados('/complements'), isEmpty);
    });

    testWidgets('si sobra dinero sin aplicar, lo avisa antes', (tester) async {
      await abrirLista(
        tester,
        responde: (p) => p.url.path.endsWith('/pending')
            ? enJson({
                'items': [pendienteEnJson(sobra: 500000)],
                'nextCursor': null,
              })
            : null,
      );
      await tocar(tester, 'complementos-registrar-p14');

      expect(find.textContaining(r'le sobran $5,000.00 sin aplicar'), findsOneWidget);
    });

    testWidgets('si un archivo no sube, el complemento no se pierde y se dice', (tester) async {
      await abrirLista(
        tester,
        responde: (p) => p.url.path.endsWith('/files')
            ? enJson({'code': 'x', 'status': 415, 'detail': 'No es un XML.'}, 415)
            : null,
      );
      await tocar(tester, 'complementos-registrar-p14');
      await tocar(tester, 'complemento-subir-xml');
      await tocar(tester, 'complemento-guardar');

      expect(find.textContaining('CP-231 quedó registrado, pero su XML'), findsOneWidget);
      expect(abiertos, ['k1']);
    });

    testWidgets('si el servidor lo rechaza, el cuadro sigue abierto con lo escrito', (
      tester,
    ) async {
      await abrirLista(
        tester,
        responde: (p) => p.method == 'POST' && p.url.path.endsWith('/complements')
            ? enJson({
                'code': 'folio_fiscal_repetido',
                'status': 409,
                'detail': 'Ese folio fiscal ya está en la factura A-1042.',
              }, 409)
            : null,
      );
      await tocar(tester, 'complementos-registrar-p14');
      await tocar(tester, 'complemento-subir-xml');
      await tocar(tester, 'complemento-guardar');

      expect(find.byKey(const Key('documento-aviso')), findsOneWidget);
      expect(escrito(tester, 'complemento-fiscal'), uuidDePrueba);
      expect(abiertos, isEmpty);
    });
  });

  group('uno', () {
    testWidgets('dice qué facturas cubre y abre su pago', (tester) async {
      await abrirUno(tester);

      expect(find.text(r'Complemento CP-231 · $60,000.00'), findsOneWidget);
      expect(find.text('A-1042'), findsOneWidget);
      expect(find.text('Estacionamiento'), findsOneWidget);

      await tocar(tester, 'complemento-abrir-pago');
      await tocar(tester, 'complemento-factura-x5');
      expect(abiertos, ['p14', 'x5']);
    });

    testWidgets('corregir manda su versión y su motivo, sin tocar folio fiscal ni importe', (
      tester,
    ) async {
      await abrirUno(tester);
      await tocar(tester, 'complemento-mas');
      await tocar(tester, 'complemento-corregir');
      await escribir(tester, 'complemento-serie', '');
      await tocar(tester, 'complemento-guardar');

      expect(find.text('Escribe por qué.'), findsOneWidget);
      expect(mandados('/correct'), isEmpty);

      await escribir(tester, 'complemento-motivo', 'No lleva serie');
      await tocar(tester, 'complemento-guardar');

      expect(cuerpo('/correct'), {
        'expectedVersion': 2,
        'reason': 'No lleva serie',
        'series': null,
        'folio': '231',
        'stampedOn': '2026-12-11',
        'notes': null,
      });
    });

    testWidgets('cancelar dice qué pasa después y pide el motivo', (tester) async {
      await abrirUno(tester);
      await tocar(tester, 'complemento-mas');
      await tocar(tester, 'complemento-cancelar');

      expect(
        find.textContaining('El pago PAG-000014 se desbloquea y vuelve a Pendientes.'),
        findsOneWidget,
      );

      await escribir(tester, 'complemento-motivo', 'Forma equivocada');
      await tocar(tester, 'complemento-guardar');

      expect(cuerpo('/cancel'), {'expectedVersion': 2, 'reason': 'Forma equivocada'});
    });

    testWidgets('cada acto se ofrece sólo con su permiso', (tester) async {
      await abrirUno(
        tester,
        detalle: detalleDeComplementoEnJson(archivos: [archivoEnJson(id: 'a1')]),
        puedeCorregir: false,
        puedeCancelar: false,
      );

      expect(find.byKey(const Key('complemento-mas')), findsNothing);
      // Reemplazar es corregir; agregar el que falta es registrar.
      expect(find.byKey(const Key('archivo-subir-a1')), findsNothing);
      expect(find.byKey(const Key('archivo-subir-pdf')), findsOneWidget);
    });

    testWidgets('reemplazar un archivo pide por qué, y el anterior se conserva', (tester) async {
      await abrirUno(
        tester,
        detalle: detalleDeComplementoEnJson(
          archivos: [archivoEnJson(id: 'a1'), archivoEnJson(id: 'a0', vigente: false)],
        ),
      );
      await tocar(tester, 'archivo-subir-a1');
      await tester.enterText(find.byType(EditableText).last, 'Era otro');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RisegButton, 'Reemplazar'));
      await tester.pumpAndSettle();

      expect(mandados('/files/a1/replace').single.body, contains('Era otro'));

      await tocar(tester, 'complemento-reemplazados');
      await tocar(tester, 'archivo-abrir-a0');
      expect(bajados.single.nombre, 'a0.xml');
    });

    testWidgets('cancelado sólo se consulta y lleva al que lo sustituye', (tester) async {
      await abrirUno(
        tester,
        detalle: detalleDeComplementoEnJson(
          complemento: complementoEnJson(
            cancelacion: complementoCancelado,
            loSustituye: {'id': 'k9', 'name': 'CP-234'},
          ),
        ),
      );

      expect(find.text('Forma de pago equivocada · Lo sustituye CP-234'), findsOneWidget);
      expect(find.byKey(const Key('complemento-mas')), findsNothing);
      expect(find.byKey(const Key('archivo-subir-xml')), findsNothing);

      await tocar(tester, 'complemento-ver-el-nuevo');
      expect(abiertos, ['k9']);
    });
  });
}

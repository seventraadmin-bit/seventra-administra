// COBRANZA F5 — qué dinero entró y qué cuentas cubrió.
//
// Lo que defienden: que los cancelados nunca salgan junto a los activos, que lo que sobra se
// ofrezca y nunca se aplique solo, que lo escrito a mano no se mueva y que cada acto pida su
// permiso y mande la versión que se vio.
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
import 'package:riseg_one/features/finanzas/web/datos/pagos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/pago.dart';
import 'package:riseg_one/features/finanzas/web/presentation/pago_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/pagos_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'cuentas_de_prueba.dart';
import 'pagos_de_prueba.dart';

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

  Map<String, dynamic> cuerpo(String fin) =>
      jsonDecode(
            pedidos
                .lastWhere((p) => p.method == 'POST' && p.url.path.endsWith(fin))
                .body,
          )
          as Map<String, dynamic>;

  bool seMando(String fin) =>
      pedidos.any((p) => p.method == 'POST' && p.url.path.endsWith(fin));

  Future<ArchivoElegido?> unArchivo(List<String> _) async =>
      ArchivoElegido(nombre: 'spei.pdf', bytes: Uint8List.fromList([1, 2, 3]));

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
    VistaDePagos vista = const VistaDePagos(mes: diciembre),
    bool conClientes = true,
    bool puedeRegistrar = true,
    Map<String, dynamic>? loQueDebe,
    http.Response? Function(http.Request p)? responde,
  }) async {
    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return responde?.call(p) ?? respuestaDePagos(p, loQueDebe: loQueDebe);
    });

    final guardia = GuardiaDeSalida();

    await montar(
      tester,
      StatefulBuilder(
        builder: (context, cambiar) => PagosWebScreen(
          repositorio: PagosRepositorioHttp(api),
          cuentas: CuentasPorCobrarRepositorioHttp(api),
          clientes: conClientes ? ClientesRepositorioHttp(api) : null,
          empresaId: empresaDePrueba,
          vista: vista,
          puedeRegistrar: puedeRegistrar,
          guardia: guardia,
          alCambiarVista: (v) => cambiar(() => vista = v),
          alAbrirPago: (id) {
            // El cuadro todavía se está cerrando: si aún declarara trabajo, el router
            // preguntaría «¿Salir sin guardar?» por un pago que ya quedó.
            expect(guardia.hayCambiosSinGuardar, isFalse);
            abiertos.add(id);
          },
          elegir: unArchivo,
        ),
      ),
    );
  }

  Future<void> abrirPago(
    WidgetTester tester, {
    Map<String, dynamic>? detalle,
    Map<String, dynamic>? loQueDebe,
    bool puedeRegistrar = true,
    bool puedeCorregir = true,
    bool puedeQuitar = true,
    bool puedeCancelar = true,
    http.Response? Function(http.Request p)? responde,
  }) async {
    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return responde?.call(p) ??
          respuestaDePagos(p, detalle: detalle, loQueDebe: loQueDebe);
    });

    await montar(
      tester,
      PagoWebScreen(
        repositorio: PagosRepositorioHttp(api),
        complementos: ComplementosRepositorioHttp(api),
        alAbrirComplemento: abiertos.add,
        empresaId: empresaDePrueba,
        pagoId: 'p1',
        puedeRegistrar: puedeRegistrar,
        puedeCorregir: puedeCorregir,
        puedeQuitar: puedeQuitar,
        puedeCancelar: puedeCancelar,
        guardia: GuardiaDeSalida(),
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        alAbrirCuenta: abiertos.add,
        elegir: unArchivo,
        abrir: (a) async => bajados.add(a),
      ),
    );
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    await tester.tap(find.byKey(Key(llave)));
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

  Future<void> llenar(WidgetTester tester, {String importe = '50000'}) async {
    tester.widget<RisegSelect<String>>(find.byKey(const Key('pago-cliente'))).onChanged!('c1');
    await tester.pumpAndSettle();
    await escribir(tester, 'pago-importe', importe);
    tester
        .widget<RisegDateField>(find.byKey(const Key('pago-recibido')))
        .onChanged(DateTime(2026, 12, 10));
    tester
        .widget<RisegSelect<FormaDePago>>(find.byKey(const Key('pago-forma')))
        .onChanged!(FormaDePago.transferencia);
    await tester.pumpAndSettle();
  }

  group('la lista', () {
    testWidgets('dice cuánto entró, qué cubrió y qué falta aplicar', (tester) async {
      await abrirLista(tester);

      expect(find.text('RECIBIDO EN DICIEMBRE'), findsOneWidget);
      expect(find.text(r'$65,000.00'), findsOneWidget);
      expect(find.text('Ref. 884512'), findsOneWidget);
      expect(find.text('Sin referencia'), findsOneWidget);
      expect(find.text('A-1042 y A-1055'), findsNWidgets(2));
      expect(find.text('Aplicado'), findsOneWidget);

      await tester.tap(find.text('PAG-000012'));
      expect(abiertos, ['p1']);
    });

    testWidgets('los cancelados van en su pestaña, y nunca con los activos', (tester) async {
      await abrirLista(tester);

      expect(find.text('Cancelado'), findsNothing);
      expect(find.text('Todos'), findsNothing);
      expect(pedidos.lastWhere((p) => p.url.path.endsWith('/payments')).url.queryParameters, {
        'state': 'activos',
        'month': '2026-12-01',
      });

      await tocar(tester, 'pagos-cancelados');

      expect(find.text('Cancelado'), findsOneWidget);
      expect(find.text('PAG-000012'), findsNothing);
    });

    testWidgets('lo que falta aplicar se busca en todos los meses', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'pagos-falta_aplicar');

      expect(
        pedidos.lastWhere((p) => p.url.path.endsWith('/payments')).url.queryParameters,
        {'state': 'falta_aplicar'},
      );
      expect(find.text('RECIBIDO'), findsOneWidget);
    });

    testWidgets('sin permiso no se ofrece registrar', (tester) async {
      await abrirLista(tester, puedeRegistrar: false);

      expect(find.byKey(const Key('pagos-registrar')), findsNothing);
    });

    test('lo que se ve viaja en la dirección, y lo que no se entiende se ignora', () {
      const hoy = DiaDeNegocio(2026, 12, 16);
      const todos = VistaDePagos(mes: null, lista: ListaDePagos.cancelados, clienteId: 'c1');
      const uno = VistaDePagos(mes: DiaDeNegocio(2026, 3, 1), texto: '8845');

      for (final v in [todos, uno]) {
        expect(VistaDePagos.deDireccion(v.enDireccion, hoy: hoy), v);
      }
      for (final mes in ['2026-13', 'marzo', '2026', '']) {
        expect(
          VistaDePagos.deDireccion({'mes': mes, 'ver': 'otra'}, hoy: hoy),
          const VistaDePagos(mes: diciembre),
        );
      }
    });
  });

  group('registrar', () {
    testWidgets('no se guarda sin lo que hace falta', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'pagos-registrar');
      await tocar(tester, 'pago-guardar');

      for (final falta in [
        'Elige de quién es el pago.',
        'Escribe cuánto recibiste.',
        'Falta la fecha en que se recibió.',
        'Elige cómo pagó.',
        'Elige a qué cuenta entró.',
      ]) {
        expect(find.text(falta), findsOneWidget);
      }
      expect(seMando('/payments'), isFalse);
    });

    testWidgets('reparte desde la más antigua y dice cómo queda', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'pagos-registrar');
      await llenar(tester);
      await tocar(tester, 'pago-repartir');

      expect(escrito(tester, 'reparto-importe-x2'), '33930');
      expect(escrito(tester, 'reparto-importe-x5'), '16070');
      expect(
        find.text(r'A-1042 queda pagada. A A-1055 todavía le faltan $3,930.00.'),
        findsOneWidget,
      );

      await escribir(tester, 'pago-referencia', '884512');
      await tocar(tester, 'pago-guardar');

      expect(cuerpo('/payments'), {
        'clientId': 'c1',
        'currency': 'MXN',
        'amountMinor': 5000000,
        'receivedOn': '2026-12-10',
        'form': 'transferencia',
        // PROPUESTA: donde ese cliente debía depositar.
        'bankAccountId': 'b1',
        'reference': '884512',
        'notes': null,
        'applications': [
          {'receivableId': 'x2', 'amountMinor': 3393000},
          {'receivableId': 'x5', 'amountMinor': 1607000},
        ],
      });
      expect(abiertos, ['p1']);
    });

    testWidgets('lo escrito a mano se respeta, y lo demás se acomoda', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'pagos-registrar');
      await llenar(tester);
      await tocar(tester, 'reparto-x2');
      await tocar(tester, 'reparto-x5');
      await escribir(tester, 'reparto-importe-x2', '40000');
      await tocar(tester, 'pago-guardar');

      expect(find.text(r'Sólo debe $33,930.00.'), findsOneWidget);
      expect(seMando('/payments'), isFalse);

      await escribir(tester, 'reparto-importe-x2', '10000');
      expect(escrito(tester, 'reparto-importe-x5'), '20000');

      await escribir(tester, 'pago-importe', '25000');
      expect(escrito(tester, 'reparto-importe-x2'), '10000');
      expect(escrito(tester, 'reparto-importe-x5'), '15000');
    });

    testWidgets('no deja repartir más de lo que entró', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'pagos-registrar');
      await llenar(tester, importe: '1000');
      await tocar(tester, 'reparto-x2');
      await escribir(tester, 'reparto-importe-x2', '1500');

      expect(find.textContaining('Te pasas por', findRichText: true), findsOneWidget);

      await tocar(tester, 'pago-guardar');

      expect(find.textContaining(r'Repartiste $1,500.00 y recibiste $1,000.00'), findsOneWidget);
      expect(seMando('/payments'), isFalse);
    });

    testWidgets('lo que sobra se queda sin aplicar, y se dice', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'pagos-registrar');
      await llenar(tester, importe: '60000');
      await tocar(tester, 'pago-repartir');

      expect(
        find.textContaining(r'$6,070.00 quedan sin aplicar: después los puedes usar'),
        findsOneWidget,
      );
    });

    testWidgets('a quien no debe nada también se le registra', (tester) async {
      await abrirLista(tester, loQueDebe: loQueDebeEnJson(cuentas: []));
      await tocar(tester, 'pagos-registrar');
      await llenar(tester);

      expect(find.textContaining('Este cliente no debe nada.'), findsOneWidget);

      // SIN UNA CUENTA QUE LO PROPONGA, se elige dónde entró.
      await tocar(tester, 'pago-guardar');
      expect(seMando('/payments'), isFalse);

      tester.widget<RisegSelect<String>>(find.byKey(const Key('pago-entro-a'))).onChanged!('b2');
      await tester.pumpAndSettle();
      await tocar(tester, 'pago-guardar');
      expect(cuerpo('/payments')['bankAccountId'], 'b2');
      expect(cuerpo('/payments')['applications'], isEmpty);
    });

    testWidgets('con efectivo hay que decir a qué caja entró', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'pagos-registrar');
      await llenar(tester);
      tester
          .widget<RisegSelect<FormaDePago>>(find.byKey(const Key('pago-forma')))
          .onChanged!(FormaDePago.efectivo);
      await tester.pumpAndSettle();
      await tocar(tester, 'pago-guardar');

      expect(find.text('Elige a qué caja entró.'), findsOneWidget);
      expect(seMando('/payments'), isFalse);

      final entroA = tester.widget<RisegSelect<String>>(find.byKey(const Key('pago-entro-a')));
      expect(entroA.items.first.label, 'Caja chica');
      // TAMBIÉN PUDO DEPOSITARLO en el banco.
      expect(entroA.items.last.label, contains('se depositó'));
      entroA.onChanged!('f2');
      await tester.pumpAndSettle();
      await tocar(tester, 'pago-guardar');

      expect(cuerpo('/payments')['cashAccountId'], 'f2');
      expect(cuerpo('/payments').containsKey('bankAccountId'), isFalse);
    });

    testWidgets('si el comprobante no sube, el pago no se pierde y se dice', (tester) async {
      await abrirLista(
        tester,
        responde: (p) => p.url.path.endsWith('/receipt')
            ? enJson({'code': 'x', 'status': 415, 'detail': 'No es un PDF.'}, 415)
            : null,
      );
      await tocar(tester, 'pagos-registrar');
      await llenar(tester);
      await tocar(tester, 'pago-comprobante');
      expect(find.text('spei.pdf'), findsOneWidget);

      await tocar(tester, 'pago-guardar');

      expect(find.textContaining('PAG-000012 quedó registrado, pero'), findsOneWidget);
      expect(abiertos, ['p1']);
    });

    testWidgets('sin permiso de clientes salen los que deben algo', (tester) async {
      // Una página: la de ejemplo siempre dice que hay más.
      await abrirLista(
        tester,
        conClientes: false,
        responde: (p) => p.url.path.endsWith('/receivables')
            ? enJson({
                'items': [cuentaPorCobrarEnJson()],
                'nextCursor': null,
              })
            : null,
      );
      await tocar(tester, 'pagos-registrar');

      expect(pedidos.any((p) => p.url.path.endsWith('/clients')), isFalse);
      expect(
        tester
            .widget<RisegSelect<String>>(find.byKey(const Key('pago-cliente')))
            .items
            .map((i) => i.label),
        ['Residencial Los Encinos'],
      );
    });
  });

  group('un pago', () {
    testWidgets('dice qué cuentas pagó y cómo quedaron', (tester) async {
      await abrirPago(tester);

      expect(find.text(r'Recibiste $50,000.00 · 10/dic/2026'), findsOneWidget);
      expect(find.text('Residencial Los Encinos · repartido en 2 cuentas'), findsOneWidget);
      expect(find.text('Transferencia · ref. 884512'), findsOneWidget);
      expect(find.text(r'Faltan $3,930.00'), findsOneWidget);
      expect(find.byKey(const Key('pago-aplicar')), findsNothing);

      await tester.tap(find.text('A-1055'));
      expect(abiertos, ['x5']);
    });

    testWidgets('cada acto se ofrece sólo con su permiso', (tester) async {
      await abrirPago(
        tester,
        detalle: detalleEnJson(pago: pagoEnJson(importe: 6000000)),
        puedeRegistrar: false,
        puedeQuitar: false,
        puedeCancelar: false,
      );

      expect(find.byKey(const Key('pago-aplicar')), findsNothing);
      expect(find.byKey(const Key('pago-subir-comprobante')), findsNothing);
      expect(find.byKey(const Key('pago-quitar-a1')), findsNothing);

      await tocar(tester, 'pago-mas');
      expect(find.byKey(const Key('pago-corregir')), findsOneWidget);
      expect(find.byKey(const Key('pago-cancelar')), findsNothing);
    });

    testWidgets('cancelado sólo se consulta, con su motivo y su comprobante', (tester) async {
      await abrirPago(
        tester,
        detalle: detalleEnJson(
          pago: pagoEnJson(cancelacion: pagoCancelado),
          comprobantes: [comprobanteEnJson()],
        ),
      );

      expect(find.text('El banco lo regresó'), findsOneWidget);
      for (final llave in ['pago-mas', 'pago-aplicar', 'pago-cuentas', 'pago-subir-comprobante']) {
        expect(find.byKey(Key(llave)), findsNothing);
      }

      await tocar(tester, 'pago-comprobante-k1');
      expect(bajados.single.nombre, 'k1.pdf');
    });

    testWidgets('con su complemento queda bloqueado, y lo dice', (tester) async {
      await abrirPago(
        tester,
        detalle: detalleEnJson(
          pago: pagoEnJson(importe: 6000000, complemento: conComplemento),
        ),
      );

      expect(find.textContaining('Este pago está bloqueado'), findsOneWidget);
      for (final llave in ['pago-aplicar', 'pago-quitar-a1', 'pago-registrar-complemento']) {
        expect(find.byKey(Key(llave)), findsNothing);
      }

      await tocar(tester, 'pago-abrir-complemento');
      expect(abiertos, ['k1']);

      await tocar(tester, 'pago-mas');
      expect(find.byKey(const Key('pago-cancelar')), findsNothing);

      // LO QUE NO SALE EN EL COMPLEMENTO sí se corrige.
      await tocar(tester, 'pago-corregir');
      expect(find.byKey(const Key('pago-bloqueado')), findsOneWidget);
      expect(
        tester.widget<RisegTextField>(find.byKey(const Key('pago-importe'))).enabled,
        isFalse,
      );

      await escribir(tester, 'pago-referencia', '990011');
      await escribir(tester, 'pago-motivo', 'Referencia equivocada');
      await tocar(tester, 'pago-guardar');

      final mandado = cuerpo('/correct');
      expect(mandado['reference'], '990011');
      expect(mandado['amountMinor'], 6000000);
      expect(mandado['applications'], [
        {'receivableId': 'x2', 'amountMinor': 3393000},
        {'receivableId': 'x5', 'amountMinor': 1607000},
      ]);
    });

    testWidgets('si le falta su complemento, se registra desde aquí', (tester) async {
      await abrirPago(
        tester,
        detalle: detalleEnJson(pago: pagoEnJson(complemento: faltaElComplemento)),
      );

      await tocar(tester, 'pago-registrar-complemento');
      expect(find.text('Registrar el complemento'), findsNWidgets(2));
    });

    testWidgets('sin permiso de registrar sólo dice que falta', (tester) async {
      await abrirPago(
        tester,
        detalle: detalleEnJson(pago: pagoEnJson(complemento: faltaElComplemento)),
        puedeRegistrar: false,
      );

      expect(find.byKey(const Key('pago-complemento')), findsOneWidget);
      expect(find.byKey(const Key('pago-registrar-complemento')), findsNothing);
    });

    testWidgets('el comprobante reemplazado se conserva y se abre', (tester) async {
      await abrirPago(
        tester,
        detalle: detalleEnJson(
          comprobantes: [comprobanteEnJson(), comprobanteEnJson(id: 'k0', vigente: false)],
        ),
      );
      await tocar(tester, 'pago-comprobante-k0');
      expect(bajados.single.nombre, 'k0.pdf');

      await tocar(tester, 'pago-subir-comprobante');
      expect(seMando('/receipt/k1/replace'), isTrue);
    });

    testWidgets('aplicar lo que sobró manda sólo lo que se suma', (tester) async {
      await abrirPago(
        tester,
        detalle: detalleEnJson(pago: pagoEnJson(importe: 5500000)),
        loQueDebe: loQueDebeEnJson(cuentas: [cuentaNueva(pagado: 1607000)]),
      );
      await tocar(tester, 'pago-aplicar');
      await tocar(tester, 'pago-guardar');
      expect(find.text('Marca a qué cuenta se aplica.'), findsOneWidget);

      await tocar(tester, 'reparto-x5');
      await tocar(tester, 'pago-guardar');

      expect(cuerpo('/apply'), {
        'expectedVersion': 4,
        'applications': [
          {'receivableId': 'x5', 'amountMinor': 393000},
        ],
      });
      expect(find.text('El dinero quedó aplicado.'), findsOneWidget);
    });

    testWidgets('quitarlo de una cuenta dice cuánto vuelve a deber', (tester) async {
      await abrirPago(tester);
      await tocar(tester, 'pago-quitar-a2');

      expect(find.textContaining(r'A-1055 vuelve a deber $20,000.00'), findsOneWidget);

      await tester.enterText(find.byType(EditableText).last, 'Era de otra');
      await tester.tap(find.text('Quitar').last);
      await tester.pumpAndSettle();

      expect(cuerpo('/applications/a2/remove'), {
        'expectedVersion': 4,
        'reason': 'Era de otra',
      });
    });

    testWidgets('corregir enseña lo que cambia y pide el motivo', (tester) async {
      await abrirPago(
        tester,
        // LO QUE AÚN DEBE también viene en la lista del cliente: no sale dos veces.
        loQueDebe: loQueDebeEnJson(cuentas: [cuentaNueva(pagado: 1607000)]),
      );
      await tocar(tester, 'pago-mas');
      await tocar(tester, 'pago-corregir');

      expect(find.byKey(const Key('reparto-x5')), findsOneWidget);
      expect(find.byKey(const Key('pago-lo-que-cambia')), findsNothing);
      expect(escrito(tester, 'pago-importe'), '50000');

      await escribir(tester, 'pago-importe', '45000');
      await escribir(tester, 'reparto-importe-x5', '11070');

      expect(
        find.descendant(
          of: find.byKey(const Key('pago-lo-que-cambia')),
          matching: find.textContaining('A A-1055 le falta:', findRichText: true),
        ),
        findsOneWidget,
      );

      await tocar(tester, 'pago-guardar');
      expect(find.text('Escribe por qué.'), findsOneWidget);
      expect(seMando('/correct'), isFalse);

      await escribir(tester, 'pago-motivo', 'Se capturó mal');
      await tocar(tester, 'pago-guardar');

      final mandado = cuerpo('/correct');
      expect(mandado['expectedVersion'], 4);
      expect(mandado['amountMinor'], 4500000);
      expect(mandado['bankAccountId'], 'b1');
      expect(mandado['applications'], [
        {'receivableId': 'x2', 'amountMinor': 3393000},
        {'receivableId': 'x5', 'amountMinor': 1107000},
      ]);
    });

    testWidgets('en una ventana baja, el motivo que falta se trae a la vista', (tester) async {
      await abrirPago(tester);
      tester.view.physicalSize = Size(1280 * tester.view.devicePixelRatio, 560 * tester.view.devicePixelRatio);
      await tester.pumpAndSettle();
      await tocar(tester, 'pago-mas');
      await tocar(tester, 'pago-corregir');

      expect(find.byKey(const Key('pago-motivo')).hitTestable(), findsNothing);

      await tocar(tester, 'pago-guardar');

      expect(find.byKey(const Key('pago-motivo')).hitTestable(), findsOneWidget);
      expect(find.text('Escribe por qué.').hitTestable(), findsOneWidget);
    });

    testWidgets('cancelar dice qué cuentas vuelven a deber y pide por qué', (tester) async {
      await abrirPago(tester);
      await tocar(tester, 'pago-mas');
      await tocar(tester, 'pago-cancelar');

      expect(find.textContaining('2 cuentas vuelven a deber'), findsOneWidget);

      await tocar(tester, 'pago-guardar');
      expect(seMando('/cancel'), isFalse);

      await escribir(tester, 'pago-motivo', 'El banco lo regresó');
      await tocar(tester, 'pago-guardar');

      expect(cuerpo('/cancel'), {'expectedVersion': 4, 'reason': 'El banco lo regresó'});
    });

    testWidgets('si alguien más lo movió se dice, y al salir se vuelve a leer', (tester) async {
      await abrirPago(
        tester,
        responde: (p) => p.url.path.endsWith('/cancel')
            ? enJson({
                'code': 'version_conflict',
                'status': 409,
                'detail': 'Alguien más lo cambió.',
              }, 409)
            : null,
      );
      await tocar(tester, 'pago-mas');
      await tocar(tester, 'pago-cancelar');
      await escribir(tester, 'pago-motivo', 'x');
      await tocar(tester, 'pago-guardar');

      expect(find.byKey(const Key('documento-aviso')), findsOneWidget);

      pedidos.clear();
      await escribir(tester, 'pago-motivo', '');
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();

      expect(pedidos.any((p) => p.url.path.endsWith('/payments/p1')), isTrue);
    });
  });
}

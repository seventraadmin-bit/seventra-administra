// COBRANZA F4 — quién debe, cuánto y desde cuándo.
//
// Lo que defienden: que una promesa no se confunda con el vencimiento, que cancelar siempre
// pregunte si va a salir otra factura, que cada acto mande la versión que se vio y que cada uno
// se ofrezca sólo con su permiso.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/comercial/web/datos/clientes_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/cuentas_por_cobrar_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/datos/pagos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/cuenta_por_cobrar.dart';
import 'package:riseg_one/features/finanzas/web/presentation/cuenta_por_cobrar_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/cuentas_por_cobrar_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'cuentas_de_prueba.dart';
import 'pagos_de_prueba.dart';

void main() {
  final pedidos = <http.Request>[];
  final abiertas = <String>[];

  setUp(() {
    pedidos.clear();
    abiertas.clear();
  });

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

  Future<void> abrirLista(
    WidgetTester tester, {
    VistaDeCuentas vista = const VistaDeCuentas(),
    bool conClientes = true,
    http.Response? Function(http.Request p)? responde,
  }) async {
    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return responde?.call(p) ?? respuestaDeCuentas(p);
    });

    await montar(
      tester,
      StatefulBuilder(
        builder: (context, cambiar) => CuentasPorCobrarWebScreen(
          repositorio: CuentasPorCobrarRepositorioHttp(api),
          clientes: conClientes ? ClientesRepositorioHttp(api) : null,
          empresaId: empresaDePrueba,
          vista: vista,
          alCambiarVista: (v) => cambiar(() => vista = v),
          alAbrirCuenta: abiertas.add,
        ),
      ),
    );
  }

  Future<void> abrirCuenta(
    WidgetTester tester, {
    Map<String, dynamic>? cuenta,
    List<Map<String, dynamic>> pagos = const [],
    List<Map<String, dynamic>> sinAplicar = const [],
    bool puedeRegistrarPagos = true,
    bool puedePrometer = true,
    bool puedeCorregir = true,
    bool puedeCancelar = true,
    bool veComercial = true,
    http.Response? Function(http.Request p)? responde,
  }) async {
    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return responde?.call(p) ??
          (p.url.path.contains('/payments')
              ? respuestaDePagos(p)
              : respuestaDeCuentas(p, cuenta: cuenta, pagos: pagos, sinAplicar: sinAplicar));
    });

    await montar(
      tester,
      CuentaPorCobrarWebScreen(
        repositorio: CuentasPorCobrarRepositorioHttp(api),
        pagos: PagosRepositorioHttp(api),
        puedeRegistrarPagos: puedeRegistrarPagos,
        alAbrirPago: abiertas.add,
        empresaId: empresaDePrueba,
        cuentaId: 'x2',
        puedePrometer: puedePrometer,
        puedeCorregir: puedeCorregir,
        puedeCancelar: puedeCancelar,
        guardia: GuardiaDeSalida(),
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        alAbrirDocumento: veComercial ? abiertas.add : null,
        alAbrirCliente: veComercial ? abiertas.add : null,
      ),
    );
  }

  Future<void> tocar(WidgetTester tester, String llave) async {
    await tester.tap(find.byKey(Key(llave)));
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await tester.enterText(
      find.descendant(of: find.byKey(Key(llave)), matching: find.byType(EditableText)),
      texto,
    );
    await tester.pumpAndSettle();
  }

  Future<void> ponerFecha(WidgetTester tester, String llave, DateTime fecha) async {
    tester.widget<RisegDateField>(find.byKey(Key(llave))).onChanged(fecha);
    await tester.pumpAndSettle();
  }

  group('la lista', () {
    testWidgets('dice cuánto falta, desde cuándo y qué prometieron', (tester) async {
      await abrirLista(tester);

      expect(find.text(r'$158,920.50'), findsOneWidget);
      expect(find.text('61 a 90: nada'), findsOneWidget);
      expect(find.text('Hace 12 días · prometió el 30/ene/2027'), findsOneWidget);
      expect(find.text('Vencida · pago parcial'), findsOneWidget);
      expect(find.text('3 servicios'), findsOneWidget);

      await tester.tap(find.text('A-1042'));
      expect(abiertas, ['x2']);
    });

    testWidgets('dos monedas no se suman: cada una con lo suyo', (tester) async {
      await abrirLista(tester, responde: (p) => respuestaDeCuentas(p, monedas: ['MXN', 'USD']));

      expect(find.text('En pesos'), findsOneWidget);
      expect(find.text('En USD'), findsOneWidget);
      expect(find.byKey(const Key('cuentas-antiguedad-USD')), findsOneWidget);
    });

    testWidgets('cambiar de lista conserva lo que se busca', (tester) async {
      await abrirLista(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('cuentas-buscar')),
          matching: find.byType(EditableText),
        ),
        ' A-10 ',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tocar(tester, 'cuentas-vencidas');

      expect(
        pedidos.lastWhere((p) => p.url.path.endsWith('/receivables')).url.queryParameters,
        {'state': 'vencidas', 'q': 'A-10'},
      );
    });

    testWidgets('quitar los filtros también vacía el buscador', (tester) async {
      await abrirLista(
        tester,
        vista: const VistaDeCuentas(texto: 'nadie'),
        responde: (p) => p.url.queryParameters['q'] == 'nadie'
            ? enJson({'items': <Object>[], 'nextCursor': null})
            : null,
      );

      expect(find.text('Nada con esos filtros'), findsOneWidget);

      await tocar(tester, 'cuentas-quitar-filtros');

      expect(find.text('nadie'), findsNothing);
      expect(find.text('A-1042'), findsOneWidget);
    });

    testWidgets('a una cancelada ya no le falta nada por pagar', (tester) async {
      await abrirLista(
        tester,
        vista: const VistaDeCuentas(lista: ListaDeCuentas.canceladas),
        responde: (p) => p.url.path.endsWith('/receivables')
            ? enJson({
                'items': [
                  cuentaPorCobrarEnJson(
                    estado: 'cancelada',
                    faltan: null,
                    cancelacion: canceladaParaOtra,
                  ),
                ],
                'nextCursor': null,
              })
            : null,
      );

      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('sin permiso de clientes no se piden ni se ofrece el filtro', (tester) async {
      await abrirLista(tester, conClientes: false);

      expect(sePidio('/clients'), isFalse);
      expect(find.byKey(const Key('cuentas-filtro-cliente')), findsNothing);
      expect(find.text('A-1042'), findsOneWidget);
    });

    testWidgets('«Cargar más» sigue donde iba', (tester) async {
      await abrirLista(tester);
      await tocar(tester, 'cuentas-cargar-mas');

      expect(pedidos.last.url.queryParameters['cursor'], 'mas');
      expect(find.text('A-1042'), findsNWidgets(2));
    });

    test('lo que se ve viaja en la dirección, y lo que no se entiende se ignora', () {
      const vista = VistaDeCuentas(
        lista: ListaDeCuentas.canceladas,
        clienteId: 'c1',
        texto: 'A-10',
      );

      expect(VistaDeCuentas.deDireccion(vista.enDireccion), vista);
      expect(VistaDeCuentas.deDireccion({'ver': 'otra'}), const VistaDeCuentas());
    });
  });

  group('una cuenta', () {
    testWidgets('dice cuánto deben, desde cuándo y qué ha pasado', (tester) async {
      await abrirCuenta(tester, cuenta: cuentaPorCobrarEnJson(prometida: '2027-01-30'));

      expect(find.text(r'Te deben $33,930.00 · venció hace 12 días'), findsOneWidget);
      expect(
        find.text('Residencial Los Encinos prometió pagar el 30/ene/2027'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cuenta-pagos')), findsNothing);
      expect(find.text('1 cuenta por cobrar, vencida'), findsOneWidget);
      expect(find.text('Se anotó una promesa de pago'), findsOneWidget);

      await tocar(tester, 'cuenta-documento');
      await tocar(tester, 'cuenta-cliente');
      expect(abiertas, ['d1', 'c1']);
    });

    testWidgets('una promesa que ya pasó se dice', (tester) async {
      await abrirCuenta(tester, cuenta: cuentaPorCobrarEnJson(prometida: '2027-01-26'));

      expect(find.textContaining('y esa fecha ya pasó'), findsOneWidget);
    });

    testWidgets('cada acto se ofrece sólo con su permiso', (tester) async {
      await abrirCuenta(
        tester,
        sinAplicar: [dineroEnJson()],
        puedeRegistrarPagos: false,
        puedePrometer: false,
        puedeCancelar: false,
        veComercial: false,
      );

      expect(find.byKey(const Key('cuenta-registrar-pago')), findsNothing);
      expect(find.byKey(const Key('cuenta-usar-p9')), findsNothing);
      expect(find.byKey(const Key('cuenta-documento')), findsNothing);
      expect(find.byKey(const Key('cuenta-cliente')), findsNothing);

      await tocar(tester, 'cuenta-mas');
      expect(find.byKey(const Key('cuenta-promesa')), findsNothing);
      expect(find.byKey(const Key('cuenta-corregir')), findsOneWidget);
      expect(find.byKey(const Key('cuenta-cancelar')), findsNothing);
    });

    testWidgets('cancelada sólo se consulta', (tester) async {
      await abrirCuenta(
        tester,
        cuenta: cuentaPorCobrarEnJson(
          estado: 'cancelada',
          faltan: null,
          cancelacion: canceladaParaOtra,
        ),
      );

      expect(find.textContaining('Se va a sacar otra factura'), findsOneWidget);
      expect(find.byKey(const Key('cuenta-registrar-pago')), findsNothing);
      expect(find.byKey(const Key('cuenta-mas')), findsNothing);
    });
  });

  group('sus pagos', () {
    testWidgets('salen con lo que le aplicó cada uno, y se abren', (tester) async {
      await abrirCuenta(
        tester,
        cuenta: cuentaPorCobrarEnJson(parcial: true, pagado: 1000000),
        pagos: [
          {
            'applicationId': 'a7',
            'paymentId': 'p7',
            'code': 'PAG-000007',
            'receivedOn': '2026-12-10',
            'form': 'cheque',
            'amountMinor': 1000000,
          },
        ],
      );

      expect(find.text('10/dic/2026 · Cheque'), findsOneWidget);

      await tester.tap(find.text('PAG-000007'));
      expect(abiertas, ['p7']);
    });

    testWidgets('registrar uno desde aquí ya trae su cliente y su cuenta marcada', (
      tester,
    ) async {
      await abrirCuenta(tester);
      await tocar(tester, 'cuenta-registrar-pago');

      expect(find.byKey(const Key('reparto-importe-x2')), findsOneWidget);
      expect(find.byKey(const Key('reparto-importe-x5')), findsNothing);

      // SIN TOCAR NADA no hay qué perder: se sale sin preguntar.
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pago-guardar')), findsNothing);
    });

    testWidgets('lo que sobró de otro pago se ofrece, y nunca se aplica solo', (tester) async {
      await abrirCuenta(tester, sinAplicar: [dineroEnJson()]);

      expect(
        find.textContaining(r'tiene $5,000.00 sin aplicar de PAG-000009'),
        findsOneWidget,
      );
      expect(pedidos.any((p) => p.method == 'POST'), isFalse);

      await tocar(tester, 'cuenta-usar-p9');
      await tocar(tester, 'pago-guardar');

      expect(pedidos.lastWhere((p) => p.method == 'POST').url.path, endsWith('/p9/apply'));
      expect(cuerpo('/apply'), {
        'expectedVersion': 2,
        'applications': [
          {'receivableId': 'x2', 'amountMinor': 500000},
        ],
      });
    });
  });

  group('la promesa de pago', () {
    Future<void> abrirPromesa(WidgetTester tester) async {
      await tocar(tester, 'cuenta-mas');
      await tocar(tester, 'cuenta-promesa');
    }

    testWidgets('no se guarda sin fecha ni sin lo que dijo', (tester) async {
      final manana = DateTime.now().add(const Duration(days: 2));

      await abrirCuenta(tester);
      await abrirPromesa(tester);

      expect(find.textContaining('sigue vencida desde el 15/ene/2027'), findsOneWidget);
      expect(find.byKey(const Key('cuenta-quitar-promesa')), findsNothing);

      await tocar(tester, 'cuenta-guardar');

      expect(find.text('Falta la fecha en que va a pagar.'), findsOneWidget);
      expect(find.text('Escribe qué te dijo.'), findsOneWidget);
      expect(sePidio('/promise'), isFalse);

      await ponerFecha(tester, 'cuenta-prometida', manana);
      await escribir(tester, 'cuenta-motivo', 'Paga el viernes');
      await tocar(tester, 'cuenta-guardar');

      expect(cuerpo('/promise'), {
        'expectedVersion': 3,
        'reason': 'Paga el viernes',
        'promisedOn': manana.toIso8601String().split('T').first,
      });
      expect(find.text('La promesa quedó anotada.'), findsOneWidget);
    });

    testWidgets('quitarla pide por qué', (tester) async {
      await abrirCuenta(tester, cuenta: cuentaPorCobrarEnJson(prometida: '2027-01-30'));
      await abrirPromesa(tester);
      await tocar(tester, 'cuenta-quitar-promesa');
      await tester.enterText(find.byType(EditableText).last, 'Se anotó en otra');
      await tester.tap(find.text('Quitar la promesa').last);
      await tester.pumpAndSettle();

      expect(cuerpo('/promise/remove'), {
        'expectedVersion': 3,
        'reason': 'Se anotó en otra',
      });
      expect(find.text('La promesa se quitó.'), findsOneWidget);
    });

    testWidgets('si alguien más la movió se dice, y al salir se vuelve a leer', (tester) async {
      await abrirCuenta(
        tester,
        cuenta: cuentaPorCobrarEnJson(prometida: '2027-01-30'),
        responde: (p) => p.method == 'POST'
            ? enJson({
                'code': 'version_conflict',
                'status': 409,
                'detail': 'Alguien más la cambió.',
              }, 409)
            : null,
      );
      await abrirPromesa(tester);
      await tocar(tester, 'cuenta-guardar');

      expect(find.byKey(const Key('documento-aviso')), findsOneWidget);

      pedidos.clear();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(sePidio('/receivables/x2'), isTrue);
    });
  });

  group('corregir', () {
    Future<void> corregir(WidgetTester tester, {int? faltan = -12}) async {
      await abrirCuenta(
        tester,
        cuenta: cuentaPorCobrarEnJson(
          estado: (faltan ?? 0) < 0 ? 'vencida' : 'al_corriente',
          faltan: faltan,
        ),
      );
      await tocar(tester, 'cuenta-mas');
      await tocar(tester, 'cuenta-corregir');
    }

    testWidgets('enseña cuánto atraso queda, y manda las observaciones', (tester) async {
      await corregir(tester);

      expect(find.byKey(const Key('cuenta-lo-que-cambia')), findsNothing);

      await ponerFecha(tester, 'cuenta-vence', DateTime(2027, 1, 20));
      expect(
        find.textContaining('pasa de 12 a 7 días de atraso', findRichText: true),
        findsOneWidget,
      );

      await ponerFecha(tester, 'cuenta-vence', DateTime(2027, 1, 27));
      expect(
        find.textContaining('deja de estar vencida', findRichText: true),
        findsOneWidget,
      );

      await escribir(tester, 'cuenta-notas', '');
      await escribir(tester, 'cuenta-motivo', 'El contrato dice otra cosa');
      await tocar(tester, 'cuenta-guardar');

      expect(cuerpo('/correct'), {
        'expectedVersion': 3,
        'reason': 'El contrato dice otra cosa',
        'dueOn': '2027-01-27',
        'notes': null,
      });
    });

    testWidgets('una que iba a tiempo puede quedar vencida', (tester) async {
      await corregir(tester, faltan: 3);
      await ponerFecha(tester, 'cuenta-vence', DateTime(2027, 1, 11));

      expect(
        find.textContaining('queda vencida, con 1 día de atraso', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group('cancelar', () {
    testWidgets('siempre pregunta si va a salir otra factura', (tester) async {
      await abrirCuenta(tester);
      await tocar(tester, 'cuenta-mas');
      await tocar(tester, 'cuenta-cancelar');

      expect(find.textContaining(r'Dejas de cobrar $33,930.00'), findsOneWidget);

      await escribir(tester, 'cuenta-motivo', 'Razón social equivocada');
      await tocar(tester, 'cuenta-guardar');

      expect(find.textContaining('Elige si vas a sacar otra factura'), findsOneWidget);
      expect(sePidio('/cancel'), isFalse);

      await tocar(tester, 'cuenta-va-otra');
      await tocar(tester, 'cuenta-guardar');

      expect(cuerpo('/cancel'), {
        'expectedVersion': 3,
        'reason': 'Razón social equivocada',
        'invoiceAgain': true,
      });
    });

    testWidgets('con un pago aplicado se dice, sin abrir nada', (tester) async {
      await abrirCuenta(tester, cuenta: cuentaPorCobrarEnJson(parcial: true, pagado: 100000));
      await tocar(tester, 'cuenta-mas');
      await tocar(tester, 'cuenta-cancelar');

      expect(find.text('Ya tiene un pago aplicado. Quítalo primero.'), findsOneWidget);
      expect(find.byKey(const Key('cuenta-motivo')), findsNothing);
    });

    testWidgets('un recibo no habla del SAT', (tester) async {
      await abrirCuenta(tester, cuenta: cuentaPorCobrarEnJson(documento: 'recibo_de_pago'));
      await tocar(tester, 'cuenta-mas');
      await tocar(tester, 'cuenta-cancelar');

      expect(find.textContaining('SAT'), findsNothing);
      expect(find.text('El recibo se canceló y voy a sacar otro'), findsOneWidget);
    });
  });
}

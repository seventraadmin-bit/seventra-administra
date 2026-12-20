// FINANZAS 1 — cuánto dinero hay y dónde, lo que entra, lo que sale y en qué se va.
//
// Lo que defienden: que sólo sume lo que debe sumar, que ninguna cuenta quede en negativo, que lo
// cancelado nunca salga junto a lo vigente, que lo nacido de un pago se mueva desde su pago y que
// cada acto pida su permiso y mande la versión que se vio.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/elegir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/finanzas/web/datos/finanzas_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/finanzas.dart';
import 'package:riseg_one/features/finanzas/web/modelos/pago.dart';
import 'package:riseg_one/features/finanzas/web/presentation/bancos_y_efectivo_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/categorias_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/cuenta_financiera_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/movimiento_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/movimientos_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'finanzas_de_prueba.dart';
import 'pagos_de_prueba.dart' show comprobanteEnJson;

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];
  const diciembre = DiaDeNegocio(2026, 12, 1);
  late GuardiaDeSalida guardia;

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    guardia = GuardiaDeSalida();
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

  Map<String, String> loPedido(String fin) =>
      pedidos.lastWhere((p) => p.url.path.endsWith(fin)).url.queryParameters;

  Future<ArchivoElegido?> unArchivo(List<String> _) async =>
      ArchivoElegido(nombre: 'ticket.pdf', bytes: Uint8List.fromList([1, 2, 3]));

  Future<void> montar(
    WidgetTester tester,
    Widget Function(FinanzasRepositorioHttp repositorio, StateSetter cambiar) pantalla, {
    http.Response? Function(http.Request p)? responde,
  }) async {
    tester.view.physicalSize = const Size(1440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = FinanzasRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return responde?.call(p) ?? respuestaDeFinanzas(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: StatefulBuilder(builder: (_, cambiar) => pantalla(repositorio, cambiar)),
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
      find.descendant(of: find.byKey(Key(llave)), matching: find.byType(EditableText)),
      texto,
    );
    await tester.pumpAndSettle();
  }

  Future<void> elegir<T>(WidgetTester tester, String llave, T valor) async {
    tester.widget<RisegSelect<T>>(find.byKey(Key(llave))).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  Future<void> elegirDia(WidgetTester tester, String llave, DateTime dia) async {
    tester
        .widget<RisegDateField>(
          find.descendant(of: find.byKey(Key(llave)), matching: find.byType(RisegDateField)),
        )
        .onChanged(dia);
    await tester.pumpAndSettle();
  }

  Finder en(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  // =========================================================================
  group('Bancos y efectivo', () {
    Future<void> abrir(
      WidgetTester tester, {
      PermisosDeCuentas permisos = const (
        agregar: true,
        corregir: true,
        cambiarEstatus: true,
        transferir: true,
      ),
      bool veOrganizacion = true,
      http.Response? Function(http.Request p)? responde,
    }) => montar(
      tester,
      (repositorio, _) => BancosYEfectivoWebScreen(
        repositorio: repositorio,
        empresaId: empresaDePrueba,
        permisos: permisos,
        guardia: guardia,
        alAbrirCuenta: abiertos.add,
        alVerCuentasBancarias: veOrganizacion ? () => abiertos.add('bancos') : null,
      ),
      responde: responde,
    );

    testWidgets('suma lo activo que ya empezó, y separa banco de efectivo', (tester) async {
      await abrir(tester);

      expect(en('dinero-portada', r'$187,040.00'), findsOneWidget);
      expect(en('dinero-portada', r'$179,790.00'), findsOneWidget);
      expect(en('dinero-portada', r'$7,250.00'), findsOneWidget);
      expect(find.text('Dinos con cuánto empieza y la sumamos.'), findsOneWidget);
      expect(find.text('Caja vieja'), findsNothing);

      await tocar(tester, 'dinero-inactivas');
      expect(find.text('Caja vieja'), findsOneWidget);
      expect(find.text('Caja chica'), findsNothing);

      await tocar(tester, 'cuenta-f4');
      expect(abiertos, ['f4']);
    });

    testWidgets('otra moneda se dice aparte y nunca se suma a los pesos', (tester) async {
      await abrir(
        tester,
        responde: (p) => p.url.path.endsWith('/accounts')
            ? enJson({
                'accounts': [
                  conSuMes(cajaEnJson()),
                  conSuMes(bancoEnJson(nombre: 'Dólares', saldo: 100000, moneda: 'USD')),
                ],
              })
            : null,
      );

      expect(en('dinero-portada', 'En USD'), findsOneWidget);
      expect(en('dinero-portada', r'$7,250.00'), findsNWidgets(2));
    });

    testWidgets('un banco empieza con su saldo, y cero también vale', (tester) async {
      await abrir(tester);
      await tocar(tester, 'banco-saldo-b3');
      await tocar(tester, 'saldo-inicial-guardar');

      expect(find.text('Escribe cuánto había. Puede ser cero.'), findsOneWidget);
      expect(find.text('Elige la fecha.'), findsOneWidget);
      expect(seMando('/accounts/bank'), isFalse);

      await escribir(tester, 'saldo-inicial-cuanto', '0');
      await elegirDia(tester, 'saldo-inicial-desde', DateTime(2026, 12, 1));
      await tocar(tester, 'saldo-inicial-guardar');

      expect(cuerpo('/accounts/bank'), {
        'bankAccountId': 'b3',
        'openingMinor': 0,
        'openingOn': '2026-12-01',
      });
    });

    testWidgets('agregar una caja pide cómo se llama', (tester) async {
      await abrir(tester);
      await tocar(tester, 'dinero-agregar-caja');
      await escribir(tester, 'saldo-inicial-cuanto', '2000');
      await elegirDia(tester, 'saldo-inicial-desde', DateTime(2026, 12, 1));
      await tocar(tester, 'saldo-inicial-guardar');
      expect(seMando('/accounts/cash'), isFalse);

      await escribir(tester, 'saldo-inicial-nombre', 'Caja de obra');
      await tocar(tester, 'saldo-inicial-guardar');

      expect(cuerpo('/accounts/cash'), {
        'name': 'Caja de obra',
        'currency': 'MXN',
        'openingMinor': 200000,
        'openingOn': '2026-12-01',
      });
    });

    testWidgets('transferir no deja una cuenta en negativo ni antes de empezar', (tester) async {
      await abrir(tester);
      await tocar(tester, 'dinero-transferir');
      await elegir<String>(tester, 'transferir-de', 'f2');
      await elegir<String>(tester, 'transferir-a', 'f1');
      await escribir(tester, 'transferir-importe', '8000');
      await elegirDia(tester, 'transferir-fecha', DateTime(2026, 11, 30));

      expect(
        find.text(r'Caja chica tiene $7,250.00: faltan $750.00.'),
        findsOneWidget,
      );
      expect(find.text('Caja chica empezó el 1/dic/2026.'), findsOneWidget);

      await tocar(tester, 'transferir-guardar');
      expect(seMando('/transfers'), isFalse);

      await escribir(tester, 'transferir-importe', '1000');
      await elegirDia(tester, 'transferir-fecha', DateTime(2026, 12, 10));
      expect(find.text(r'$6,250.00'), findsOneWidget);
      expect(find.text(r'$180,790.00'), findsOneWidget);

      await tocar(tester, 'transferir-guardar');
      expect(cuerpo('/transfers'), {
        'fromAccountId': 'f2',
        'toAccountId': 'f1',
        'amountMinor': 100000,
        'occurredOn': '2026-12-10',
        'concept': null,
      });
    });

    testWidgets('desactivar una caja avisa y manda la versión que se vio', (tester) async {
      await abrir(tester);
      await tocar(tester, 'cuenta-mas-f2');
      await tocar(tester, 'cuenta-estatus-f2');
      expect(find.text('¿Desactivar Caja chica?'), findsOneWidget);

      await tester.tap(find.text('Desactivar').last);
      await tester.pumpAndSettle();

      expect(cuerpo('/accounts/f2/status'), {'expectedVersion': 3, 'status': 'inactiva'});
    });

    testWidgets('a un banco no se le cambia el nombre ni el estado desde aquí', (tester) async {
      await abrir(tester);
      await tocar(tester, 'cuenta-mas-f1');

      expect(find.byKey(const Key('cuenta-transferir-f1')), findsOneWidget);
      expect(find.byKey(const Key('cuenta-renombrar-f1')), findsNothing);
      expect(find.byKey(const Key('cuenta-estatus-f1')), findsNothing);
    });

    testWidgets('sin permisos sólo se consulta', (tester) async {
      await abrir(
        tester,
        permisos: (agregar: false, corregir: false, cambiarEstatus: false, transferir: false),
        veOrganizacion: false,
      );

      for (final llave in [
        'dinero-agregar-caja',
        'dinero-transferir',
        'banco-saldo-b3',
        'dinero-ver-bancos',
      ]) {
        expect(find.byKey(Key(llave)), findsNothing);
      }
      expect(find.text('Falta su saldo inicial: todavía no suma.'), findsOneWidget);
    });
  });

  // =========================================================================
  group('una cuenta', () {
    var mes = diciembre;

    Future<void> abrir(WidgetTester tester, {bool puedeTransferir = true}) {
      mes = diciembre;

      return montar(
        tester,
        (repositorio, cambiar) => CuentaFinancieraWebScreen(
          repositorio: repositorio,
          empresaId: empresaDePrueba,
          cuentaId: 'f1',
          mes: mes,
          puedeTransferir: puedeTransferir,
          guardia: guardia,
          alCambiarMes: (m) => cambiar(() => mes = m),
          alVolver: () {},
          alConocerElNombre: (_, nombre) => abiertos.add(nombre),
          alAbrirMovimiento: (l) => abiertos.add(l.folio),
        ),
      );
    }

    testWidgets('dice con cuánto empezó, qué pasó y en cuánto quedó', (tester) async {
      await abrir(tester);

      expect(loPedido('/accounts/f1'), {'month': '2026-12-01'});
      expect(en('cuenta-portada', r'$179,790.00'), findsOneWidget);
      expect(en('cuenta-portada', r'+$67,990.00'), findsOneWidget);
      expect(find.text('A Caja chica'), findsOneWidget);
      expect(find.text('Saldo inicial · 1/dic/2026'), findsOneWidget);
      // LO CANCELADO, en su pestaña.
      expect(find.text('Cargo repetido'), findsNothing);

      await tester.tap(find.text('Gasolina'));
      await tester.pumpAndSettle();
      expect(abiertos, ['Operaciones', 'EGR-000004']);

      await tocar(tester, 'cuenta-cancelados');
      expect(find.text('Cargo repetido'), findsOneWidget);
      expect(find.text('Gasolina'), findsNothing);
    });

    testWidgets('una transferencia se abre aquí, y cancelarla pide por qué', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('A Caja chica'));
      await tester.pumpAndSettle();

      expect(find.text('Para gastos'), findsOneWidget);

      await tocar(tester, 'transferencia-cancelar');
      await tester.enterText(find.byType(EditableText).last, 'Fue por error');
      await tester.tap(find.text('Cancelar la transferencia').last);
      await tester.pumpAndSettle();

      expect(cuerpo('/cancel'), {'expectedVersion': 2, 'reason': 'Fue por error'});
      expect(find.textContaining('Se capturó dos veces'), findsOneWidget);
      expect(find.byKey(const Key('transferencia-corregir')), findsNothing);

      pedidos.clear();
      await tocar(tester, 'transferencia-cerrar');
      expect(loPedido('/accounts/f1'), {'month': '2026-12-01'});
    });

    testWidgets('corregir una transferencia no deja cambiar sus cuentas', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('A Caja chica'));
      await tester.pumpAndSettle();
      await tocar(tester, 'transferencia-corregir');

      for (final lado in ['de', 'a']) {
        expect(
          tester.widget<RisegSelect<String>>(find.byKey(Key('transferir-$lado'))).enabled,
          isFalse,
        );
      }

      await escribir(tester, 'transferir-importe', '4500');
      await tocar(tester, 'transferir-guardar');
      expect(find.text('Escribe por qué.'), findsOneWidget);

      await escribir(tester, 'transferir-motivo', 'Eran menos');
      await tocar(tester, 'transferir-guardar');

      expect(cuerpo('/correct'), {
        'expectedVersion': 2,
        'reason': 'Eran menos',
        'amountMinor': 450000,
        'occurredOn': '2026-12-10',
        'concept': 'Para gastos',
      });
    });

    testWidgets('un mes de antes de que empezara no inventa un cero', (tester) async {
      await abrir(tester);
      tester
          .widget<CuentaFinancieraWebScreen>(find.byType(CuentaFinancieraWebScreen))
          .alCambiarMes(const DiaDeNegocio(2026, 11, 1));
      await tester.pumpAndSettle();

      expect(loPedido('/accounts/f1'), {'month': '2026-11-01'});
      expect(find.text('Esta cuenta empezó el 1/dic/2026.'), findsOneWidget);
    });
  });

  // =========================================================================
  group('Ingresos y Egresos', () {
    Future<void> abrir(
      WidgetTester tester,
      ClaseDeMovimiento clase, {
      VistaDeMovimientos vista = const VistaDeMovimientos(mes: diciembre),
      bool puedeRegistrar = true,
      http.Response? Function(http.Request p)? responde,
    }) => montar(
      tester,
      (repositorio, cambiar) => MovimientosWebScreen(
        repositorio: repositorio,
        empresaId: empresaDePrueba,
        clase: clase,
        vista: vista,
        puedeRegistrar: puedeRegistrar,
        guardia: guardia,
        alCambiarVista: (v) => cambiar(() => vista = v),
        alAbrir: (id) {
          expect(guardia.hayCambiosSinGuardar, isFalse);
          abiertos.add(id);
        },
        alAbrirPago: (id) => abiertos.add('pago $id'),
        elegir: unArchivo,
      ),
      responde: responde,
    );

    Future<void> llenar(WidgetTester tester, {String importe = '1500'}) async {
      await escribir(tester, 'movimiento-concepto', 'Gasolina');
      await escribir(tester, 'movimiento-importe', importe);
      await elegir<String>(tester, 'movimiento-cuenta', 'f2');
      await elegir<FormaDePago>(tester, 'movimiento-forma', FormaDePago.efectivo);
      await elegirDia(tester, 'movimiento-fecha', DateTime(2026, 12, 10));
    }

    testWidgets('lo de un cliente enlaza a su pago, y lo demás es a mano', (tester) async {
      await abrir(tester, ClaseDeMovimiento.ingreso);

      expect(en('ingresos-portada', r'$83,990.00'), findsOneWidget);
      expect(find.text(r'$82,490.00 de clientes y $1,500.00 a mano'), findsOneWidget);
      expect(find.text('Cobranza'), findsOneWidget);
      expect(find.text('A mano'), findsOneWidget);

      await tocar(tester, 'ingreso-pago-i1');
      await tester.tap(find.text('Venta de radios'));
      expect(abiertos, ['pago p1', 'i2']);
    });

    testWidgets('los cancelados van en su pestaña, y nunca con los demás', (tester) async {
      await abrir(tester, ClaseDeMovimiento.egreso);

      expect(loPedido('/outflows'), {'state': 'registrados', 'month': '2026-12-01'});
      expect(find.text('Cargo repetido'), findsNothing);
      expect(find.text(r'Entró $65,040.00 más de lo que salió'), findsOneWidget);

      await tocar(tester, 'egresos-cancelados');

      expect(loPedido('/outflows')['state'], 'cancelados');
      expect(find.text('Cargo repetido'), findsOneWidget);
      expect(find.text('Gasolina'), findsNothing);
    });

    testWidgets('no se guarda sin lo que hace falta', (tester) async {
      await abrir(tester, ClaseDeMovimiento.egreso);
      await tocar(tester, 'egresos-registrar');
      await tocar(tester, 'movimiento-guardar');

      for (final falta in [
        'Escribe en qué se gastó.',
        'Escribe el importe.',
        'Elige de qué cuenta salió.',
        'Elige cómo se pagó.',
        'Elige la fecha.',
      ]) {
        expect(find.text(falta), findsOneWidget);
      }
      expect(seMando('/outflows'), isFalse);
    });

    testWidgets('un egreso dice cómo queda la cuenta y no la deja en negativo', (tester) async {
      await abrir(tester, ClaseDeMovimiento.egreso);
      await tocar(tester, 'egresos-registrar');
      await llenar(tester, importe: '9000');

      expect(
        find.text(r'Caja chica tiene $7,250.00: faltan $1,750.00.'),
        findsOneWidget,
      );
      await tocar(tester, 'movimiento-guardar');
      expect(seMando('/outflows'), isFalse);

      await escribir(tester, 'movimiento-importe', '1500');
      expect(find.text(r'$5,750.00'), findsOneWidget);

      await escribir(tester, 'movimiento-a-quien', 'Gasolinera Sur');
      await elegir<String?>(tester, 'movimiento-categoria', 'g1');
      await tocar(tester, 'movimiento-comprobante');
      expect(find.text('ticket.pdf'), findsOneWidget);
      await tocar(tester, 'movimiento-guardar');

      expect(cuerpo('/outflows'), {
        'accountId': 'f2',
        'amountMinor': 150000,
        'occurredOn': '2026-12-10',
        'form': 'efectivo',
        'concept': 'Gasolina',
        'payee': 'Gasolinera Sur',
        'categoryId': 'g1',
        'serviceId': null,
        'branchId': null,
        'areaId': null,
        'notes': null,
      });
      expect(seMando('/outflows/e1/receipt'), isTrue);
      expect(abiertos, ['e1']);
    });

    testWidgets('un ingreso no pregunta a quién se le pagó ni ofrece categorías de egreso', (
      tester,
    ) async {
      await abrir(tester, ClaseDeMovimiento.ingreso);
      await tocar(tester, 'ingresos-registrar');

      expect(find.byKey(const Key('movimiento-a-quien')), findsNothing);
      expect(
        tester
            .widget<RisegSelect<String?>>(find.byKey(const Key('movimiento-categoria')))
            .items
            .map((i) => i.label),
        ['Sin categoría', 'Otros ingresos', 'Devoluciones'],
      );

      await llenar(tester, importe: '9000');
      await tocar(tester, 'movimiento-guardar');
      expect(cuerpo('/inflows').containsKey('payee'), isFalse);
    });

    testWidgets('si el comprobante no sube, lo registrado no se pierde y se dice', (
      tester,
    ) async {
      await abrir(
        tester,
        ClaseDeMovimiento.egreso,
        responde: (p) => p.url.path.endsWith('/receipt')
            ? enJson({'code': 'x', 'status': 415, 'detail': 'No es un PDF.'}, 415)
            : null,
      );
      await tocar(tester, 'egresos-registrar');
      await llenar(tester);
      await tocar(tester, 'movimiento-comprobante');
      await tocar(tester, 'movimiento-guardar');

      expect(find.textContaining('EGR-000004 quedó registrado, pero'), findsOneWidget);
      expect(abiertos, ['e1']);
    });

    testWidgets('sin ninguna cuenta se dice qué falta primero', (tester) async {
      await abrir(
        tester,
        ClaseDeMovimiento.egreso,
        responde: (p) => p.url.path.endsWith('/options')
            ? enJson({
                'options': {
                  'accounts': [bancoEnJson(id: null, saldo: 0)],
                  'categories': <Object>[],
                  'services': <Object>[],
                  'branches': <Object>[],
                  'areas': <Object>[],
                  'cards': <Object>[],
                },
              })
            : null,
      );
      await tocar(tester, 'egresos-registrar');

      expect(find.byKey(const Key('movimiento-sin-cuentas')), findsOneWidget);
      expect(
        tester.widget<RisegButton>(find.byKey(const Key('movimiento-guardar'))).onPressed,
        isNull,
      );
    });

    testWidgets('sin permiso no se ofrece registrar', (tester) async {
      await abrir(tester, ClaseDeMovimiento.egreso, puedeRegistrar: false);
      expect(find.byKey(const Key('egresos-registrar')), findsNothing);
    });

    test('lo que se ve viaja en la dirección, y lo que no se entiende se ignora', () {
      const hoy = DiaDeNegocio(2026, 12, 16);
      const todos = VistaDeMovimientos(
        mes: null,
        lista: ListaDeMovimientos.cancelados,
        cuentaId: 'f1',
        categoriaId: 'g1',
      );
      const uno = VistaDeMovimientos(
        mes: DiaDeNegocio(2026, 3, 1),
        origen: OrigenDeMovimiento.aMano,
        texto: 'radios',
      );

      for (final v in [todos, uno]) {
        expect(VistaDeMovimientos.deDireccion(v.enDireccion, hoy: hoy), v);
      }
      expect(
        VistaDeMovimientos.deDireccion({'mes': 'marzo', 'ver': 'otra', 'origen': 'x'}, hoy: hoy),
        const VistaDeMovimientos(mes: diciembre),
      );
    });
  });

  // =========================================================================
  group('un ingreso o un egreso', () {
    Future<void> abrir(
      WidgetTester tester, {
      ClaseDeMovimiento clase = ClaseDeMovimiento.egreso,
      Map<String, dynamic>? detalle,
      PermisosDeMovimiento permisos = const (registrar: true, corregir: true, cancelar: true),
      bool conDescuentos = true,
      bool conActivos = true,
    }) => montar(
      tester,
      (repositorio, _) => MovimientoWebScreen(
        repositorio: repositorio,
        empresaId: empresaDePrueba,
        clase: clase,
        movimientoId: 'e1',
        permisos: permisos,
        guardia: guardia,
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        alAbrirPago: (id) => abiertos.add('pago $id'),
        alAbrirCuenta: (id) => abiertos.add('cuenta $id'),
        alAbrirTiempoExtra: (id) => abiertos.add('tiempo extra $id'),
        alAbrirNomina: (id) => abiertos.add('nómina $id'),
        alAbrirDescuento: conDescuentos ? (id) => abiertos.add('descuento $id') : null,
        alAbrirActivo: conActivos ? (id) => abiertos.add('activo $id') : null,
        elegir: unArchivo,
        abrir: (a) async => abiertos.add(a.nombre),
      ),
      responde: (p) => p.method == 'GET' && p.url.path.endsWith('/e1') && detalle != null
          ? enJson(detalle)
          : null,
    );

    // PERSONAL 7C — el egreso de un tiempo extra se corrige o se cancela desde él.
    testWidgets('el egreso de un tiempo extra no se corrige ni se cancela aquí', (tester) async {
      await abrir(
        tester,
        detalle: detalleDeMovimientoEnJson(
          movimiento: {
            ...movimientoEnJson(folio: 'EGR-000231', concepto: 'Tiempo extra TEX-000016'),
            'category': null,
            'overtime': {'id': 'tex-16', 'code': 'TEX-000016'},
          },
        ),
      );

      expect(find.byKey(const Key('movimiento-de-un-tiempo-extra')), findsOneWidget);
      expect(find.textContaining('Viene del tiempo extra'), findsOneWidget);
      expect(find.byKey(const Key('movimiento-corregir')), findsNothing);
      expect(find.byKey(const Key('movimiento-cancelar')), findsNothing);

      await tocar(tester, 'movimiento-enlace-tiempo-extra');
      await tocar(tester, 'movimiento-ver-tiempo-extra');
      expect(abiertos, ['tiempo extra tex-16', 'tiempo extra tex-16']);
    });

    // NÓMINA 8C — el egreso de un pago de nómina se corrige o se cancela desde la nómina.
    testWidgets('el egreso de un pago de nómina no se corrige ni se cancela aquí', (tester) async {
      await abrir(
        tester,
        detalle: detalleDeMovimientoEnJson(
          movimiento: {
            ...movimientoEnJson(folio: 'EGR-000214', concepto: 'Nómina NOM-000061'),
            'category': null,
            'payrollPayment': {'id': 'pag-1', 'code': 'PAGN-000001', 'payrollId': 'nom-61', 'payrollCode': 'NOM-000061'},
          },
        ),
      );

      expect(find.byKey(const Key('movimiento-de-una-nomina')), findsOneWidget);
      expect(find.textContaining('Es el pago PAGN-000001 de la nómina NOM-000061'), findsOneWidget);
      expect(find.text('Nómina'), findsWidgets, reason: 'Su categoría es la nómina, sin que nadie la elija.');
      expect(find.byKey(const Key('movimiento-corregir')), findsNothing);
      expect(find.byKey(const Key('movimiento-cancelar')), findsNothing);

      await tocar(tester, 'movimiento-ver-nomina');
      expect(abiertos, ['nómina nom-61']);
    });

    // NÓMINA 8D — el egreso de un préstamo y el ingreso de un abono se corrigen desde el descuento.
    testWidgets('el egreso de un préstamo dice de dónde viene y no se corrige aquí', (tester) async {
      await abrir(
        tester,
        detalle: detalleDeMovimientoEnJson(
          movimiento: {
            ...movimientoEnJson(folio: 'EGR-000209', concepto: 'Préstamo PRE-000001'),
            'category': null,
            'employeeDeduction': {'id': 'des-1', 'code': 'PRE-000001', 'kind': 'prestamo'},
          },
        ),
      );

      expect(find.byKey(const Key('movimiento-de-un-descuento')), findsOneWidget);
      expect(find.textContaining('Es el préstamo'), findsOneWidget);
      expect(find.byKey(const Key('movimiento-corregir')), findsNothing);
      expect(find.byKey(const Key('movimiento-cancelar')), findsNothing);

      await tocar(tester, 'movimiento-enlace-descuento');
      await tocar(tester, 'movimiento-ver-descuento');
      expect(abiertos, ['descuento des-1', 'descuento des-1']);
    });

    testWidgets('el ingreso de un abono, sin poder ver descuentos: sin enlace y sin corregir', (tester) async {
      await abrir(
        tester,
        clase: ClaseDeMovimiento.ingreso,
        conDescuentos: false,
        detalle: detalleDeMovimientoEnJson(
          movimiento: {
            ...movimientoEnJson(folio: 'ING-000120', concepto: 'Abono a DES-000003'),
            'category': null,
            'employeeDeduction': {'id': 'des-3', 'code': 'DES-000003', 'kind': 'cobro'},
          },
        ),
      );

      expect(find.textContaining('Es un abono a'), findsOneWidget);
      expect(find.text('DES-000003'), findsWidgets);
      expect(find.byKey(const Key('movimiento-enlace-descuento')), findsNothing);
      expect(find.byKey(const Key('movimiento-ver-descuento')), findsNothing);
      expect(find.byKey(const Key('movimiento-corregir')), findsNothing);
      expect(find.byKey(const Key('movimiento-cancelar')), findsNothing);
    });

    // ACTIVOS 9B — el gasto de un activo y su venta se corrigen o se cancelan desde el activo.
    testWidgets('el gasto de un activo dice de dónde viene y no se corrige aquí', (tester) async {
      await abrir(
        tester,
        detalle: detalleDeMovimientoEnJson(
          movimiento: {
            ...movimientoEnJson(folio: 'EGR-000007', concepto: 'Gasolina · ACT-000003 Toyota Hilux 2021'),
            'category': null,
            'asset': {'id': 'act-3', 'code': 'ACT-000003', 'name': 'Toyota Hilux 2021'},
          },
        ),
      );

      expect(find.byKey(const Key('movimiento-de-un-activo')), findsOneWidget);
      expect(find.textContaining('Viene del activo ACT-000003 Toyota Hilux 2021'), findsOneWidget);
      expect(find.byKey(const Key('movimiento-corregir')), findsNothing);
      expect(find.byKey(const Key('movimiento-cancelar')), findsNothing);

      await tocar(tester, 'movimiento-ver-activo');
      expect(abiertos, ['activo act-3']);
    });

    testWidgets('la venta de un activo, sin poder ver Activos: sin enlace y sin corregir', (tester) async {
      await abrir(
        tester,
        clase: ClaseDeMovimiento.ingreso,
        conActivos: false,
        detalle: detalleDeMovimientoEnJson(
          movimiento: {
            ...movimientoEnJson(folio: 'ING-000130', concepto: 'Venta de ACT-000001'),
            'category': null,
            'asset': {'id': 'act-1', 'code': 'ACT-000001', 'name': 'Nissan NP300'},
          },
        ),
      );

      expect(find.textContaining('Viene del activo ACT-000001'), findsOneWidget);
      expect(find.byKey(const Key('movimiento-ver-activo')), findsNothing);
      expect(find.byKey(const Key('movimiento-corregir')), findsNothing);
      expect(find.byKey(const Key('movimiento-cancelar')), findsNothing);
    });

    testWidgets('corregir pide el motivo y no cuenta dos veces lo que ya salió', (tester) async {
      await abrir(tester);
      await tocar(tester, 'movimiento-corregir');

      // YA HABÍAN SALIDO $3,200.00: alcanza hasta $182,990.00.
      await escribir(tester, 'movimiento-importe', '182990');
      expect(find.textContaining('faltan'), findsNothing);
      await escribir(tester, 'movimiento-importe', '182991');
      expect(find.textContaining(r'faltan $1.00'), findsOneWidget);

      await escribir(tester, 'movimiento-importe', '3500');
      await tocar(tester, 'movimiento-guardar');
      expect(find.text('Escribe por qué.'), findsOneWidget);
      expect(seMando('/correct'), isFalse);

      await escribir(tester, 'movimiento-motivo', 'Ticket completo');
      await tocar(tester, 'movimiento-guardar');

      final mandado = cuerpo('/outflows/e1/correct');
      expect(mandado['expectedVersion'], 5);
      expect(mandado['reason'], 'Ticket completo');
      expect(mandado['amountMinor'], 350000);
      expect(mandado['accountId'], 'f1');
      expect(mandado['categoryId'], 'g1');
    });

    testWidgets('cancelar dice a dónde regresa el dinero y pide por qué', (tester) async {
      await abrir(tester);
      await tocar(tester, 'movimiento-cancelar');
      expect(find.textContaining(r'Los $3,200.00 regresan a Operaciones'), findsOneWidget);

      await tester.enterText(find.byType(EditableText).last, 'Se capturó dos veces');
      await tester.tap(find.text('Cancelar el egreso').last);
      await tester.pumpAndSettle();

      expect(cuerpo('/outflows/e1/cancel'), {
        'expectedVersion': 5,
        'reason': 'Se capturó dos veces',
      });
      expect(find.byKey(const Key('movimiento-corregir')), findsNothing);
      expect(find.byKey(const Key('movimiento-subir-comprobante')), findsNothing);
    });

    testWidgets('el que nació de un pago sólo se mueve desde su pago', (tester) async {
      await abrir(
        tester,
        clase: ClaseDeMovimiento.ingreso,
        detalle: detalleDeMovimientoEnJson(
          movimiento: movimientoEnJson(folio: 'ING-000012', pagoId: 'p1'),
        ),
      );

      expect(find.textContaining('Nació solo con el pago PAG-000014'), findsOneWidget);
      for (final llave in [
        'movimiento-corregir',
        'movimiento-cancelar',
        'movimiento-subir-comprobante',
      ]) {
        expect(find.byKey(Key(llave)), findsNothing);
      }

      await tocar(tester, 'movimiento-ver-pago');
      await tocar(tester, 'movimiento-ver-cuenta');
      expect(abiertos, ['pago p1', 'cuenta f1']);
    });

    testWidgets('el comprobante reemplazado se conserva y se abre', (tester) async {
      await abrir(
        tester,
        detalle: detalleDeMovimientoEnJson(
          comprobantes: [comprobanteEnJson(), comprobanteEnJson(id: 'k0', vigente: false)],
        ),
      );
      await tocar(tester, 'movimiento-comprobante-k0');
      expect(abiertos, ['k0.pdf']);

      await tocar(tester, 'movimiento-subir-comprobante');
      expect(seMando('/receipt/k1/replace'), isTrue);
    });

    testWidgets('cada acto se ofrece sólo con su permiso', (tester) async {
      await abrir(tester, permisos: (registrar: false, corregir: true, cancelar: false));

      expect(find.byKey(const Key('movimiento-corregir')), findsOneWidget);
      expect(find.byKey(const Key('movimiento-cancelar')), findsNothing);
      expect(find.byKey(const Key('movimiento-subir-comprobante')), findsNothing);
    });
  });

  // =========================================================================
  group('Categorías', () {
    Future<void> abrir(
      WidgetTester tester, {
      PermisosDeCategorias permisos = const (crear: true, corregir: true, archivar: true),
    }) => montar(
      tester,
      (repositorio, _) => CategoriasWebScreen(
        repositorio: repositorio,
        empresaId: empresaDePrueba,
        permisos: permisos,
        guardia: guardia,
      ),
    );

    testWidgets('dice cuánto se fue en cada una, y lo que quedó sin decir', (tester) async {
      await abrir(tester);

      // LA QUE SIRVE PARA LOS DOS sale de los dos lados.
      expect(find.text('Devoluciones'), findsNWidgets(2));
      expect(en('categorias-de-egresos', r'$14,500.00'), findsOneWidget);
      expect(en('categorias-de-egresos', 'Sin categoría'), findsOneWidget);
      expect(en('categorias-de-ingresos', 'Cobranza'), findsOneWidget);
      expect(en('categorias-de-ingresos', 'Sin categoría'), findsNothing);
      expect(find.text('Uniformes'), findsNothing);

      await tocar(tester, 'categorias-archivadas');
      expect(find.text('Uniformes'), findsOneWidget);
      expect(find.text('Renta'), findsNothing);
      expect(find.text('Cobranza'), findsNothing);
    });

    testWidgets('una nueva pide para qué sirve', (tester) async {
      await abrir(tester);
      await tocar(tester, 'categorias-nueva');
      await escribir(tester, 'categoria-nombre', 'Gasolina');
      await tocar(tester, 'categoria-guardar');
      expect(find.text('Elige para qué sirve.'), findsOneWidget);

      await elegir<UsoDeCategoria>(tester, 'categoria-uso', UsoDeCategoria.egreso);
      await tocar(tester, 'categoria-guardar');

      expect(cuerpo('/categories'), {'name': 'Gasolina', 'appliesTo': 'egreso'});
    });

    testWidgets('archivar avisa, y las recomendadas dicen cuántas fueron', (tester) async {
      await abrir(tester);
      await tocar(tester, 'categorias-recomendadas');
      expect(find.text('Se agregaron 8 categorías.'), findsOneWidget);

      await tocar(tester, 'categoria-mas-egreso-g4');
      await tocar(tester, 'categoria-archivar-g4');
      await tester.tap(find.text('Archivar').last);
      await tester.pumpAndSettle();

      expect(cuerpo('/categories/g4/archive'), {'expectedVersion': 2});
    });

    testWidgets('sin permisos sólo se consulta', (tester) async {
      await abrir(tester, permisos: (crear: false, corregir: false, archivar: false));

      for (final llave in [
        'categorias-nueva',
        'categorias-recomendadas',
        'categoria-mas-egreso-g4',
      ]) {
        expect(find.byKey(Key(llave)), findsNothing);
      }
    });
  });
}

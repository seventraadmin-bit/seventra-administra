// ORGANIZACIÓN › CUENTAS BANCARIAS — Cobranza F1
//
//  1. la lista enseña los últimos cuatro y nunca el número completo;
//  2. lo que falta se dice en su campo, antes de mandar nada;
//  3. 🚫 una cuenta en uso no ofrece desactivarla: dice por qué;
//  4. «Copiar CLABE» la pide al servidor y la copia sin enseñarla; sin permiso o
//     enmascarada no copia nada y lo dice (etapa 15).

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/organizacion/web/datos/cuentas_bancarias_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/presentation/cuentas_bancarias_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const _clabe = '012180001234567897';

void main() {
  late List<http.Request> escritas;
  late List<http.Request> vistasDeUna;
  late GuardiaDeSalida guardia;

  Map<String, dynamic> enLaLista({int servicios = 0, String estatus = 'activa'}) => {
    'id': 'b1',
    'alias': 'Cobros BBVA',
    'bank': 'BBVA',
    'lastFour': '7897',
    'currency': 'MXN',
    'status': estatus,
    'services': servicios,
  };

  const completa = {
    'id': 'b1',
    'alias': 'Cobros BBVA',
    'bankCode': '012',
    'bankOtherName': null,
    'clabe': _clabe,
    'accountNumber': null,
    'currency': 'MXN',
    'status': 'activa',
  };

  Future<void> montar(
    WidgetTester tester, {
    List<Map<String, dynamic>> cuentas = const [],
    bool puedeEditar = true,
    http.Response Function()? alEscribir,
    http.Response Function()? alVerUna,
  }) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    escritas = [];
    vistasDeUna = [];
    guardia = GuardiaDeSalida();

    final api = await apiDePrueba((p) {
      if (p.method != 'GET') {
        escritas.add(p);

        return alEscribir?.call() ?? enJson(completa);
      }
      if (p.url.path.endsWith('/banks')) {
        return enJson([
          {'code': '012', 'name': 'BBVA'},
          {'code': 'OTRO', 'name': 'Otro'},
        ]);
      }

      if (p.url.path.endsWith('/bank-accounts')) return enJson(cuentas);

      vistasDeUna.add(p);
      return alVerUna?.call() ?? enJson(completa);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: CuentasBancariasWebScreen(
          repositorio: CuentasBancariasRepositorioHttp(api),
          empresaId: empresaDePrueba,
          puedeEditar: puedeEditar,
          guardia: guardia,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> elegir(WidgetTester tester, Key clave, String valor) async {
    tester.widget<RisegSelect<String>>(find.byKey(clave)).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  testWidgets('sin cuentas lo dice; con una, enseña sólo los últimos cuatro', (
    tester,
  ) async {
    await montar(tester);
    expect(find.text('Todavía no hay cuentas'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await montar(tester, cuentas: [enLaLista(servicios: 2)]);

    expect(find.text('7897'), findsOneWidget);
    expect(find.textContaining(_clabe), findsNothing);
  });

  testWidgets('🔑 el alta señala lo que falta y manda lo capturado', (tester) async {
    await montar(tester);
    await pulsarClave(tester, const Key('cuentas-nueva'));
    await pulsarClave(tester, clavesDeCuenta.guardar);

    expect(find.text('Ponle un nombre a la cuenta.'), findsOneWidget);
    expect(find.text('Elige el banco.'), findsOneWidget);
    expect(find.text('Elige la moneda de la cuenta.'), findsOneWidget);
    expect(find.textContaining('hace falta al menos uno'), findsOneWidget);
    expect(escritas, isEmpty);

    expect(guardia.hayCambiosSinGuardar, isFalse);
    await escribirEnClave(tester, clavesDeCuenta.alias, 'Cobros del Bajío');
    expect(guardia.hayCambiosSinGuardar, isTrue);
    await elegir(tester, clavesDeCuenta.banco, 'OTRO');
    await elegir(tester, clavesDeCuenta.moneda, 'MXN');
    await escribirEnClave(tester, clavesDeCuenta.clabe, '0121');
    await pulsarClave(tester, clavesDeCuenta.guardar);

    // «OTRO» PIDE CUÁL, y la CLABE corta dice cuántos dígitos lleva.
    expect(find.text('Escribe el nombre del banco.'), findsOneWidget);
    expect(find.text('La CLABE lleva 18 dígitos y escribiste 4.'), findsOneWidget);

    await escribirEnClave(tester, clavesDeCuenta.otroBanco, 'Caja Popular');
    // CON ESPACIOS, como viene en el papel del banco.
    await escribirEnClave(tester, clavesDeCuenta.clabe, '012 180 00123456789 7');
    await pulsarClave(tester, clavesDeCuenta.guardar);

    final cuerpo = jsonDecode(escritas.single.body) as Map<String, dynamic>;
    expect(cuerpo['bankOtherName'], 'Caja Popular');
    expect(cuerpo['clabe'], _clabe);
    expect(cuerpo['accountNumber'], isNull);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('un rechazo del servidor se pinta en su campo y no cierra', (tester) async {
    await montar(
      tester,
      cuentas: [enLaLista()],
      alEscribir: () => enJson({
        'code': 'cuenta_bancaria_clabe_invalida',
        'message': 'Esa CLABE no existe: revisa sus dígitos.',
        'field': 'clabe',
      }, 422),
    );
    await pulsarClave(tester, const Key('cuenta-abrir-b1'));
    await pulsarClave(tester, clavesDeCuenta.guardar);

    expect(escritas.single.method, 'PUT');
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      tester.widget<RisegTextField>(find.byKey(clavesDeCuenta.clabe)).errorText,
      isNotNull,
    );
  });

  testWidgets('🚫 en uso no ofrece desactivarla y dice por qué; libre, sí', (
    tester,
  ) async {
    await montar(tester, cuentas: [enLaLista(servicios: 2)]);
    await pulsarClave(tester, const Key('cuenta-abrir-b1'));

    expect(find.byKey(clavesDeCuenta.estatus), findsNothing);
    expect(find.textContaining('La usan 2 servicios'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await montar(tester, cuentas: [enLaLista()]);
    await pulsarClave(tester, const Key('cuenta-abrir-b1'));
    await pulsarClave(tester, clavesDeCuenta.estatus);

    expect(escritas.single.url.path, endsWith('/b1/status'));
    expect(jsonDecode(escritas.single.body), {'status': 'inactiva'});
  });

  testWidgets('sin permiso se consulta y no se cambia', (tester) async {
    await montar(tester, cuentas: [enLaLista()], puedeEditar: false);
    expect(find.byKey(const Key('cuentas-nueva')), findsNothing);

    await pulsarClave(tester, const Key('cuenta-abrir-b1'));
    expect(find.byKey(clavesDeCuenta.guardar), findsNothing);
    expect(find.byKey(clavesDeCuenta.estatus), findsNothing);
  });

  group('Copiar CLABE', () {
    late List<String> copiado;

    /// El portapapeles se intercepta por su canal: en una prueba no hay uno de verdad.
    void interceptarPortapapeles(WidgetTester tester) {
      copiado = [];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (llamada) async {
          if (llamada.method == 'Clipboard.setData') {
            copiado.add((llamada.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
    }

    Future<void> copiar(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('cuenta-copiar-clabe-b1')));
      await tester.pumpAndSettle();
    }

    testWidgets('pide la cuenta, copia la CLABE completa y avisa «CLABE copiada»', (
      tester,
    ) async {
      interceptarPortapapeles(tester);
      await montar(tester, cuentas: [enLaLista()]);

      // LA LISTA NO LA ENSEÑA: sigue sin verse en pantalla, antes y después.
      expect(find.textContaining(_clabe), findsNothing);

      await copiar(tester);

      expect(vistasDeUna.single.url.path, endsWith('/bank-accounts/b1'));
      expect(copiado, [_clabe]);
      expect(find.text('CLABE copiada'), findsOneWidget);
      expect(find.textContaining(_clabe), findsNothing);
      // EL BOTÓN NO ABRE LA CUENTA: su toque es suyo.
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('🚫 con 403 no copia nada y dice que falta el permiso', (tester) async {
      interceptarPortapapeles(tester);
      await montar(
        tester,
        cuentas: [enLaLista()],
        alVerUna: () => enJson({
          'code': 'permission_missing',
          'message': 'Te falta un permiso.',
        }, 403),
      );

      await copiar(tester);

      expect(copiado, isEmpty);
      expect(find.textContaining('No tienes permiso para ver la CLABE completa'), findsOneWidget);
      expect(find.text('CLABE copiada'), findsNothing);
    });

    testWidgets('🚫 una CLABE enmascarada tampoco se copia', (tester) async {
      interceptarPortapapeles(tester);
      await montar(
        tester,
        cuentas: [enLaLista()],
        alVerUna: () => enJson({...completa, 'clabe': '**************7897'}),
      );

      await copiar(tester);

      expect(copiado, isEmpty);
      expect(find.textContaining('No tienes permiso para ver la CLABE completa'), findsOneWidget);
    });

    testWidgets('una cuenta sin CLABE lo dice', (tester) async {
      interceptarPortapapeles(tester);
      await montar(
        tester,
        cuentas: [enLaLista()],
        alVerUna: () => enJson({...completa, 'clabe': null, 'accountNumber': '0123456789'}),
      );

      await copiar(tester);

      expect(copiado, isEmpty);
      expect(find.text('Esta cuenta no tiene CLABE capturada.'), findsOneWidget);
    });
  });
}

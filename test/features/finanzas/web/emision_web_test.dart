// COBRANZA F3 — registrar lo emitido, enviarlo, corregirlo y guardar sus archivos.
//
// Lo que defienden: que el XML llena y no guarda nada por su cuenta, que una emisión ya
// registrada no se pierde porque falle un archivo, que cada acto manda la versión que se vio y
// que el ajuste de lo ya emitido sólo lo ofrece el administrador.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/archivos/elegir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/finanzas/web/datos/documentos_repositorio_http.dart';
import 'package:riseg_one/features/finanzas/web/modelos/documento_por_emitir.dart';
import 'package:riseg_one/features/finanzas/web/presentation/dialogo_de_ajuste_emitido.dart';
import 'package:riseg_one/features/finanzas/web/presentation/documento_web_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';
import 'documentos_de_prueba.dart';

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <ArchivoParaAbrir>[];
  final clientes = <String>[];
  final cuentas = <String>[];

  setUp(() {
    cuentas.clear();
    pedidos.clear();
    abiertos.clear();
    clientes.clear();
  });

  http.Request ultimo(String fin) => pedidos.lastWhere((p) => p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(String fin) =>
      jsonDecode(ultimo(fin).body) as Map<String, dynamic>;

  bool sePidio(String fin) => pedidos.any((p) => p.url.path.endsWith(fin));

  Future<void> abrir(
    WidgetTester tester, {
    bool puedeCorregir = true,
    bool esAdministrador = false,
    Map<String, Object?> cambios = const {},
    http.Response? Function(http.Request p)? responde,
  }) async {
    tester.view.physicalSize = const Size(1440, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = await apiDePrueba((p) {
      pedidos.add(p);
      return responde?.call(p) ??
          respuestaDeAgenda(p, documento: documentoEnJson(cambios: cambios));
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: DocumentoWebScreen(
          repositorio: DocumentosRepositorioHttp(api),
          empresaId: empresaDePrueba,
          documentoId: 'd1',
          puedeCorregir: puedeCorregir,
          esAdministrador: esAdministrador,
          alAbrirCliente: clientes.add,
          alVerCuenta: cuentas.add,
          guardia: GuardiaDeSalida(),
          alVolver: () {},
          alConocerElNombre: (_, _) {},
          elegir: (_) async =>
              ArchivoElegido(nombre: 'A-1042.xml', bytes: Uint8List.fromList([60, 63])),
          abrir: abiertos.add,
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
      find.descendant(of: find.byKey(Key(llave)), matching: find.byType(EditableText)),
      texto,
    );
    await tester.pumpAndSettle();
  }

  Future<void> ponerFecha(WidgetTester tester, String llave, DateTime fecha) async {
    tester.widget<RisegDateField>(find.byKey(Key(llave))).onChanged(fecha);
    await tester.pumpAndSettle();
  }

  group('registrar la emisión', () {
    testWidgets('el XML llena los datos, y se guarda hasta registrar', (tester) async {
      await abrir(tester);
      await tocar(tester, 'documento-emitir');
      await tocar(tester, 'emision-subir-xml');

      expect(find.text('A-1042'), findsOneWidget);
      expect(find.text(folioFiscalDePrueba), findsOneWidget);
      expect(find.textContaining('Coincide con lo esperado'), findsOneWidget);
      expect(sePidio('/issue'), isFalse);
      expect(pedidos.where((p) => p.method == 'POST' && p.url.path.endsWith('/files')), isEmpty);

      await tocar(tester, 'emision-guardar');

      expect(cuerpo('/issue'), {
        'expectedVersion': 4,
        'folio': 'A-1042',
        'uuid': folioFiscalDePrueba,
        'issuedOn': '2026-12-10',
        'amountMinor': 3473354,
        'notes': null,
        'paymentOn': '2027-03-01',
      });
      expect(
        pedidos.where((p) => p.method == 'POST' && p.url.path.endsWith('/files')),
        hasLength(1),
      );
      expect(find.text('La factura quedó registrada.'), findsOneWidget);
    });

    testWidgets('si el XML no se guarda se avisa, y lo registrado queda', (tester) async {
      await abrir(
        tester,
        responde: (p) => p.method == 'POST' && p.url.path.endsWith('/files')
            ? enJson({'code': 'content_type_rejected', 'status': 415, 'title': 'x'}, 415)
            : null,
      );
      await tocar(tester, 'documento-emitir');
      await tocar(tester, 'emision-subir-xml');
      await tocar(tester, 'emision-guardar');

      expect(find.textContaining('quedó registrada, pero su XML no se guardó'), findsOneWidget);
      expect(find.byKey(const Key('emision-guardar')), findsNothing);
    });

    testWidgets('a mano: sin folio ni fecha no se manda, y otro total avisa', (tester) async {
      await abrir(tester);
      await tocar(tester, 'documento-emitir');
      await tocar(tester, 'emision-guardar');

      expect(find.text('Escribe el folio.'), findsOneWidget);
      expect(find.text('Falta la fecha en que se emitió.'), findsOneWidget);
      expect(sePidio('/issue'), isFalse);

      await escribir(tester, 'emision-folio', 'A-7');
      await ponerFecha(tester, 'emision-fecha', DateTime(2026, 12, 10));
      await escribir(tester, 'emision-importe', '34733.00');

      expect(find.byKey(const Key('emision-diferencia')), findsOneWidget);

      await tocar(tester, 'emision-guardar');

      expect(cuerpo('/issue')['amountMinor'], 3473300);
      expect(cuerpo('/issue')['uuid'], isNull);
    });

    testWidgets('si faltan datos del SAT se dice antes de capturar', (tester) async {
      await abrir(
        tester,
        cambios: {
          'invoice': {
            'cfdiUse': {'code': 'G03', 'name': 'Gastos en general'},
            'taxId': 'EEJ010101AB1',
            'fiscalRegime': {'code': '601', 'name': 'General de Ley Personas Morales'},
            'postalCode': null,
          },
        },
      );
      await tocar(tester, 'documento-emitir');

      expect(find.textContaining('le falta 1 dato'), findsOneWidget);
      expect(find.byKey(const Key('emision-folio')), findsNothing);

      await tocar(tester, 'faltan-completar');

      expect(clientes, ['c1']);
    });

    testWidgets('el recibo no pide XML ni folio fiscal, y se puede ver antes', (tester) async {
      await abrir(
        tester,
        cambios: {
          'documentType': 'recibo_de_pago',
          'paymentMethod': 'no_aplica',
          'totals': {...cuentaEnJson(faltas: 5729), 'taxMinor': 0},
        },
      );
      await tocar(tester, 'documento-recibo');

      expect(abiertos.single.tipo, 'application/pdf');

      await tocar(tester, 'documento-emitir');

      expect(find.byKey(const Key('emision-folio')), findsOneWidget);
      expect(find.byKey(const Key('emision-subir-xml')), findsNothing);
      expect(find.byKey(const Key('emision-fiscal')), findsNothing);
      // SIN IVA no se dice «con IVA».
      expect(find.text('Total del recibo'), findsOneWidget);
    });
  });

  group('ya emitido', () {
    testWidgets('dice qué sigue, qué se debe y qué ha pasado', (tester) async {
      await abrir(tester, cambios: yaEmitido(importe: 3473300));

      expect(find.textContaining('Falta enviarla al cliente'), findsOneWidget);
      expect(find.textContaining(r'$0.54 menos que lo esperado'), findsOneWidget);
      expect(find.textContaining('Vence el 15/ene/2027'), findsOneWidget);
      expect(find.text('Se registró la emisión'), findsOneWidget);
      for (final llave in [
        'documento-emitir',
        'documento-recalcular',
        'documento-cambiar-fecha',
        'documento-ajuste',
      ]) {
        expect(find.byKey(Key(llave)), findsNothing, reason: llave);
      }
    });

    testWidgets('el envío manda los correos que de verdad se usaron', (tester) async {
      await abrir(tester, cambios: yaEmitido());
      await tocar(tester, 'documento-lo-que-sigue');
      await tocar(tester, 'envio-guardar');

      expect(find.text('Falta la fecha en que se envió.'), findsOneWidget);

      await ponerFecha(tester, 'envio-fecha', DateTime(2026, 12, 11));
      await escribir(tester, 'envio-otro', 'conta@');
      await tocar(tester, 'envio-guardar');

      expect(find.text('Ese correo no está completo.'), findsOneWidget);
      expect(sePidio('/send'), isFalse);

      // Sin pulsar «Agregar»: lo escrito cuenta.
      await escribir(tester, 'envio-otro', 'conta@ejemplo.mx');
      await tocar(tester, 'envio-guardar');

      expect(cuerpo('/send'), {
        'expectedVersion': 4,
        'sentOn': '2026-12-11',
        'notes': null,
        'emails': ['pagos@ejemplo.mx', 'conta@ejemplo.mx'],
      });
    });

    testWidgets('corregir pide motivo y avisa que cambia lo que se debe', (tester) async {
      await abrir(tester, cambios: yaEmitido());
      await tocar(tester, 'documento-mas');
      await tocar(tester, 'documento-corregir-emision');

      expect(find.byKey(const Key('emision-lo-que-se-debe')), findsNothing);

      await escribir(tester, 'emision-importe', '34733.00');

      expect(find.byKey(const Key('emision-lo-que-se-debe')), findsOneWidget);

      await tocar(tester, 'emision-guardar');

      expect(find.text('Escribe por qué se corrige.'), findsOneWidget);

      await tocar(tester, 'emision-quitar-fiscal');
      await escribir(tester, 'emision-motivo', 'Se capturó mal');
      await tocar(tester, 'emision-guardar');

      expect(cuerpo('/issue/correct'), {
        'expectedVersion': 4,
        'reason': 'Se capturó mal',
        'folio': 'A-1042',
        'uuid': null,
        'issuedOn': '2026-12-10',
        'amountMinor': 3473300,
        'notes': null,
      });
    });

    testWidgets('enviado: se acepta después de confirmarlo', (tester) async {
      await abrir(tester, cambios: yaEmitido(estado: 'enviado'));

      expect(find.textContaining('a pagos@ejemplo.mx'), findsOneWidget);

      await tocar(tester, 'documento-lo-que-sigue');
      expect(sePidio('/accept'), isFalse);

      await tester.tap(find.text('Sí, ya la aceptó'));
      await tester.pumpAndSettle();

      expect(cuerpo('/accept'), {'expectedVersion': 4});
    });

    testWidgets('con la cuenta cancelada se dice, y ya no se ofrece enviarla', (tester) async {
      await abrir(
        tester,
        cambios: {...yaEmitido(cancelada: true), 'daysReleased': true},
      );

      expect(
        find.textContaining('Su cuenta por cobrar se canceló para sacar otra'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('documento-lo-que-sigue')), findsNothing);
      expect(find.textContaining('Esta cuenta se canceló'), findsOneWidget);

      await tocar(tester, 'documento-mas');
      expect(find.byKey(const Key('documento-aceptar')), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tocar(tester, 'documento-ver-cuenta');
      expect(cuentas, ['x1']);
    });

    testWidgets('el ajuste de lo emitido sólo lo ofrece el administrador', (tester) async {
      await abrir(tester, cambios: yaEmitido());
      await tocar(tester, 'documento-mas');
      expect(find.byKey(const Key('documento-corregir-ajuste')), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await abrir(tester, esAdministrador: true, cambios: yaEmitido());
      await tocar(tester, 'documento-mas');
      await tocar(tester, 'documento-corregir-ajuste');
      await escribir(tester, 'ajuste-correcto', '-100');
      await escribir(tester, 'ajuste-del-ajuste', 'Descuento acordado');

      // (29,942.71 − 100) × 1.16
      expect(
        find.descendant(
          of: find.byKey(const Key('ajuste-comparacion')),
          matching: find.textContaining(r'$34,617.54'),
        ),
        findsOneWidget,
      );

      await escribir(tester, 'ajuste-por-que', 'Faltó anotarlo');
      await tocar(tester, 'ajuste-corregir');

      expect(cuerpo('/adjustment/correct'), {
        'expectedVersion': 4,
        'amountMinor': -10000,
        'adjustmentReason': 'Descuento acordado',
        'reason': 'Faltó anotarlo',
      });
    });

    testWidgets('los archivos se abren, se reemplazan y conservan el anterior', (tester) async {
      await abrir(tester, cambios: yaEmitido());
      await tocar(tester, 'archivo-abrir-a1');

      expect(abiertos.single.nombre, 'A-1042.pdf');
      expect(find.textContaining('mal.pdf'), findsNothing);

      await tocar(tester, 'archivos-reemplazados');
      expect(find.textContaining('mal.pdf'), findsOneWidget);

      await tocar(tester, 'archivo-subir-a1');

      final subida = pedidos.lastWhere(
        (p) => p.method == 'POST' && p.url.path.endsWith('/files'),
      );
      expect(subida.body, allOf(contains('name="replaces"'), contains('name="category"')));
    });

    testWidgets('sin permiso se mira y se abre, pero nada se mueve', (tester) async {
      await abrir(tester, puedeCorregir: false, cambios: yaEmitido());

      expect(find.byKey(const Key('documento-franja')), findsOneWidget);
      expect(find.byKey(const Key('archivo-abrir-a1')), findsOneWidget);
      for (final llave in [
        'documento-lo-que-sigue',
        'documento-mas',
        'archivo-subir-a1',
        'archivo-subir-soporte',
      ]) {
        expect(find.byKey(Key(llave)), findsNothing, reason: llave);
      }
    });
  });

  group('lo que se calcula sin pantalla', () {
    test('el ajuste se escribe con signo', () {
      expect(ajusteDeTexto('-341.25'), -34125);
      expect(ajusteDeTexto('−341.25'), -34125);
      expect(ajusteDeTexto('0'), 0);
      expect(ajusteDeTexto(''), isNull);
    });

    test('el total con otro ajuste lleva su IVA', () {
      final d = DocumentoPorEmitir.deJson(documentoEnJson());

      expect(d.totalConAjuste(0), d.cuenta.totalMenores);
      expect(d.totalConAjuste(-10000), 3461754);
    });

    test('un XML nunca se abre en una pestaña', () {
      ArchivoParaAbrir de(String tipo) =>
          ArchivoParaAbrir(nombre: 'x', tipo: tipo, bytes: Uint8List(0));

      expect(de('application/xml').seVeEnPestana, isFalse);
      expect(de('text/html').seVeEnPestana, isFalse);
      expect(de('application/pdf').seVeEnPestana, isTrue);
    });
  });
}

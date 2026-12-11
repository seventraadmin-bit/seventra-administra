// 2.11 · LA FECHA LÍMITE PARA AVISAR, Y CUÁNDO AVISA DE VERDAD.
//
// ## Qué se fija aquí
//
//  1. **los cuatro tramos**: lejos en gris, dentro del escalón corto en ámbar, hoy en ámbar
//     y **pasada en rojo**, que es «el estado más urgente» de la decisión (d);
//  2. **el umbral SE LEE de los escalones del aviso**, no está escrito aquí ni allá: la
//     frontera se comprueba contra `escalonMasCortoDeAvisoEnDias` y un día más, así que
//     mover los escalones mueve esta prueba con ellos en vez de romperla;
//  3. **un sucesor lo CALLA**, igual que apaga la cuenta atrás de la insignia: avisar sirve
//     para decidir, y un contrato ya renovado está decidido;
//  4. **un terminado y un borrador callan**: no hay nada que avisar de un papel que acabó ni
//     de uno que nadie firmó;
//  5. **el día no se lee del reloj**, y lo comprueba la última prueba leyendo el fuente.
//
// ## Lo que NO está aquí
//
// Que las pantallas lo ENSEÑEN. Eso se mide en `seccion_de_contratos_test.dart` y en
// `detalle_de_contrato_test.dart`, que es la lección de D-88: una regla impecable a la que
// nadie llama deja las dos suites en verde y no sale nunca.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/avisos/escalones_de_aviso.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/aviso_de_la_fecha_limite.dart';

void main() {
  final hoy = DiaDeNegocio.deTexto('2026-12-10')!;

  /// La fecha de aviso a **N días de hoy**. Negativo = ya pasó.
  DiaDeNegocio enDias(int n) =>
      DiaDeNegocio.deFechaLocal(hoy.comoFechaLocal.add(Duration(days: n)));

  AvisoDeLaFechaLimite? aviso({
    int? faltan,
    CondicionTemporalDeContrato? condicion = CondicionTemporalDeContrato.vigente,
    String? folioDelSucesor,
    DiaDeNegocio? terminacionPendiente,
  }) => avisoDeLaFechaLimite(
    fechaDeAviso: faltan == null ? null : enDias(faltan),
    condicion: condicion,
    folioDelSucesor: folioDelSucesor,
    hoy: hoy,
    terminacionPendiente: terminacionPendiente,
  );

  group('la fecha límite para avisar', () {
    test('sin plazo pactado no se dice nada', () {
      // `notice_days` es opcional: la mayoría de los contratos no lo traen, y una frase
      // genérica sobre un plazo que nadie pactó sería ruido en todas las filas.
      expect(aviso(faltan: null), isNull);
    });

    test('lejos todavía, se ve en gris y sin urgencia', () {
      final a = aviso(faltan: primerEscalonDeAvisoEnDias)!;

      expect(a.tono, RisegStatusTone.neutral);
      expect(a.texto, contains('Hay que avisar antes del'));
    });

    test('DENTRO del escalón más corto pasa a ámbar, y dice cuántos faltan', () {
      final a = aviso(faltan: escalonMasCortoDeAvisoEnDias)!;

      expect(a.tono, RisegStatusTone.warning);
      expect(a.texto, contains('Quedan $escalonMasCortoDeAvisoEnDias días para avisar'));
    });

    test('UN DÍA ANTES del escalón corto todavía está en gris', () {
      // 🔑 LA FRONTERA SE COMPRUEBA CONTRA LOS ESCALONES Y NO CONTRA UN 15 ESCRITO AQUÍ:
      // así, el día que el dueño mueva los escalones, esta prueba se mueve con ellos.
      expect(
        aviso(faltan: escalonMasCortoDeAvisoEnDias + 1)!.tono,
        RisegStatusTone.neutral,
      );
    });

    test('con un día por delante concuerda en singular', () {
      // El mismo borde que ya costó una ronda con «1 meses».
      expect(aviso(faltan: 1)!.texto, contains('Queda 1 día para avisar'));
    });

    test('el día mismo lo dice como lo que es: el último', () {
      final a = aviso(faltan: 0)!;

      expect(a.tono, RisegStatusTone.warning);
      expect(a.texto, 'Hoy es el último día para avisar.');
    });

    test('PASADA es el estado más urgente, y dice cuándo era', () {
      final a = aviso(faltan: -1)!;

      expect(a.tono, RisegStatusTone.error);
      expect(a.texto, contains('Se pasó la fecha para avisar: era el'));
    });

    test('y pasada SIGUE VISIBLE, que es la mitad que el dueño subrayó', () {
      // «Y después de pasar sigue ahí». Un aviso que desapareciera al vencerse dejaría de
      // pedir la decisión justo cuando es urgente.
      expect(aviso(faltan: -90), isNotNull);
    });

    test('RENOVADO calla: avisar sirve para decidir, y ya se decidió', () {
      expect(aviso(faltan: -1, folioDelSucesor: 'CTR-000123'), isNull);
      expect(aviso(faltan: 3, folioDelSucesor: 'CTR-000123'), isNull);
    });

    test('un TERMINADO y un BORRADOR callan', () {
      expect(
        aviso(faltan: -1, condicion: CondicionTemporalDeContrato.terminada),
        isNull,
      );
      expect(
        aviso(faltan: 3, condicion: CondicionTemporalDeContrato.borrador),
        isNull,
      );
    });

    test('un VENCIDO sin renovar sí avisa, y en rojo', () {
      // Es el estado donde más falta hace: el papel se acabó y nadie lo ha decidido.
      final a = aviso(faltan: -5, condicion: CondicionTemporalDeContrato.vencida)!;

      expect(a.tono, RisegStatusTone.error);
    });

    test('una condición que esta build no conozca NO apaga el aviso', () {
      // 🚫 Nulo llega cuando el servidor manda un código que esta versión no traduce, y
      // entonces lo honesto es seguir diciendo lo del plazo: callarlo esconderia un
      // vencimiento por no reconocer una palabra.
      expect(aviso(faltan: -1, condicion: null), isNotNull);
    });
  });

  group('la regla del reloj y del umbral', () {
    test('el archivo no lee la hora del navegador ni escribe el umbral', () {
      final archivo = File(
        'lib/features/comercial/web/presentation/aviso_de_la_fecha_limite.dart',
      );

      expect(archivo.existsSync(), isTrue);

      // SIN LOS COMENTARIOS: el archivo EXPLICA por qué no se escribe un 15 ni se lee el
      // reloj, y nombrarlo para prohibirlo no puede hacer fallar a quien lo prohíbe.
      final codigo = archivo
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .where((l) => !l.trimLeft().startsWith('///'))
          .join('\n');

      for (final prohibido in const ['DateTime.now()', 'DiaDeNegocio.hoy', '15']) {
        expect(
          codigo,
          isNot(contains(prohibido)),
          reason:
              'El umbral se LEE de los escalones del aviso y el día entra por parámetro. '
              'Un 15 escrito aquí sería la segunda definición de un número que ya tiene '
              'dueño, y con el reloj del navegador el aviso adelantaría un día de las '
              '18:00 a las 23:59 de la Ciudad de México.',
        );
      }
    });
  });

  // =========================================================================
  // CON LA TERMINACIÓN YA DECIDIDA, EL PLAZO CALLA — dueño, 10-dic-2026
  // =========================================================================
  //
  // 🚫 **Las dos frases del plazo piden avisar de una renovación**, y con la terminación
  // decidida ya se sabe que no va a haber ninguna. El contrato sigue **vigente** hasta esa
  // fecha, así que sin esta mitad el aviso seguiría saliendo.
  group('un contrato terminado cuya fecha todavía no llega', () {
    test('no dice «quedan N días para avisar»', () {
      // Dentro del escalón más corto, que es cuando el aviso SÍ saldría.
      final dentro = escalonMasCortoDeAvisoEnDias - 1;

      // Sin terminación pendiente, sale: es la falsificación en la misma prueba.
      expect(aviso(faltan: dentro), isNotNull);

      expect(
        aviso(faltan: dentro, terminacionPendiente: enDias(30)),
        isNull,
      );
    });

    test('ni «se pasó la fecha para avisar»', () {
      // El estado más urgente, que es el que más llamaría la atención sin razón.
      expect(aviso(faltan: -3), isNotNull);

      expect(aviso(faltan: -3, terminacionPendiente: enDias(30)), isNull);
    });

    test('y calla también el día mismo en que termina', () {
      expect(aviso(faltan: -3, terminacionPendiente: hoy), isNull);
    });
  });
}

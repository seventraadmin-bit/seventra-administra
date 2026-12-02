// [D-104] · EL MOSAICO «PERSONAL ASIGNADO» DE LA FICHA, Y EL DE LA TARJETA DE LA LÍNEA.
//
// ## Por qué existe este archivo, y es parte del hallazgo
//
// 🚫 **La regla del encabezado NO TENÍA NINGUNA PRUEBA.** `coberturaEnPantalla` decide
// entre varios casos desde C5 y lo único que lo tocaba era el contrato con el servidor
// —que afirma que el par «se arma», no QUÉ dice—. Por eso «**2 de 0**» llegó a la ronda
// en pantalla: no había dónde romperse.
//
// ## Lo que se fija
//
// **El par «X de Y» sólo se arma con plazas contratadas** —decisión del dueño del
// 2-dic-2026 sobre su propia captura—. Sin Y no hay nada que comparar, así que se dice
// cuánta gente hay; con nadie, «Sin personal asignado», **la misma frase que la lista de
// servicios**. Y el recuadro **no desaparece nunca**: el encabezado es igual en todos los
// servicios.
//
// ⚠️ **La misma frontera, dos veces:** la cuenta del SERVICIO —`coberturaEnPantalla`— y
// la de la LÍNEA —`coberturaDeLaLinea`— son dos números distintos que pueden no coincidir
// y los dos tienen razón. Pero la regla de cuándo hay par es **una**, y aquí se afirma en
// las dos para que no se separen.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/features/comercial/web/modelos/condicion_comercial.dart';
import 'package:riseg_one/features/comercial/web/modelos/servicio.dart';

void main() {
  IndicadoresDeServicio conCifras({int? personal, int? plazas}) =>
      IndicadoresDeServicio(
        importeMensual: const [],
        porCerrar: const [],
        antiguedadEnMeses: 12,
        personalAsignado: personal,
        plazasContratadas: plazas,
        turnos: null,
        ivaMixto: null,
        condicionesProgramadas: null,
        proximaProgramada: null,
      );

  group('[D-104] el encabezado del servicio', () {
    test('con plazas contratadas se arma el par, y la nota es NEUTRA', () {
      final c = conCifras(personal: 3, plazas: 3).coberturaEnPantalla!;

      expect(c.etiqueta, 'Personal asignado');
      expect(c.valor, '3 de 3');
      expect(c.nota, 'De las plazas contratadas hoy.');
    });

    // 🚫 **LA NOTA YA NO ACUSA**: ese mensaje se mudó a la caja ámbar. Si volviera aquí,
    // volvería a pasar desapercibido, que es lo que el dueño midió en pantalla.
    test('rebasado: la cifra lo enseña y la nota sigue neutra', () {
      final c = conCifras(personal: 4, plazas: 3).coberturaEnPantalla!;

      expect(c.valor, '4 de 3');
      expect(c.nota, 'De las plazas contratadas hoy.');
      expect(c.nota, isNot(contains('más gente')));
    });

    // 🚫 **EL CASO DE LA CAPTURA**: vencido con gente y sin plazas.
    test('con CERO plazas no hay par: «2 personas»', () {
      final c = conCifras(personal: 2, plazas: 0).coberturaEnPantalla!;

      expect(c.etiqueta, 'Personal asignado');
      expect(c.valor, '2 personas');
      expect(c.valor, isNot(contains('de 0')));
      expect(c.nota, 'Personas con asignación vigente hoy.');
    });

    test('con cero y cero: «Sin personal asignado», y el recuadro SIGUE SALIENDO', () {
      final c = conCifras(personal: 0, plazas: 0).coberturaEnPantalla;

      expect(c, isNotNull, reason: 'el encabezado es igual en todos los servicios');
      expect(c!.valor, 'Sin personal asignado');
    });

    test('con una sola persona, el singular', () {
      expect(conCifras(personal: 1, plazas: 0).coberturaEnPantalla!.valor, '1 persona');
    });

    test('sin plazas en la respuesta tampoco hay par', () {
      expect(conCifras(personal: 2).coberturaEnPantalla!.valor, '2 personas');
    });

    // ⚠️ **SIN EL PERMISO DE PERSONAL manda la falta de permiso, no las plazas**: la cifra
    // comercial se enseña sola y con su nombre completo, que sí dice qué es.
    test('sin permiso de Personal: «Plazas contratadas», con su explicación', () {
      final c = conCifras(plazas: 3).coberturaEnPantalla!;

      expect(c.etiqueta, 'Plazas contratadas');
      expect(c.valor, '3');
      expect(c.nota, 'Hace falta el permiso de Personal para ver a la gente.');
    });

    test('sin ninguna de las dos no hay nada que decir', () {
      expect(conCifras().coberturaEnPantalla, isNull);
    });
  });

  group('[D-104] las banderas que alimentan los avisos', () {
    test('con cero plazas NO hay cupo rebasado ni plazas que falten', () {
      final i = conCifras(personal: 2, plazas: 0);

      expect(i.cupoRebasado, isFalse);
      expect(i.faltanPlazas, isFalse);
    });

    test('4 de 3 rebasa; 2 de 3 falta; 3 de 3 ninguna', () {
      expect(conCifras(personal: 4, plazas: 3).cupoRebasado, isTrue);
      expect(conCifras(personal: 2, plazas: 3).faltanPlazas, isTrue);
      expect(conCifras(personal: 3, plazas: 3).cupoRebasado, isFalse);
      expect(conCifras(personal: 3, plazas: 3).faltanPlazas, isFalse);
    });

    test('nulo no se marca: no se compara lo que no se pudo leer', () {
      expect(conCifras(plazas: 3).cupoRebasado, isFalse);
      expect(conCifras(plazas: 3).faltanPlazas, isFalse);
      expect(conCifras(personal: 3).cupoRebasado, isFalse);
      expect(conCifras(personal: 3).faltanPlazas, isFalse);
    });
  });

  group('[D-104] la misma frontera en la tarjeta de la línea', () {
    test('con cero plazas no hay par ni cupo rebasado', () {
      final c = coberturaDeLaLinea(asignadas: 2, plazas: 0, esDePersonal: true)!;

      expect(c.texto, '2 personas');
      expect(c.texto, isNot(contains('de 0')));
      expect(c.cupoRebasado, isFalse);
    });

    test('con plazas, el par y la bandera', () {
      final c = coberturaDeLaLinea(asignadas: 4, plazas: 3, esDePersonal: true)!;

      expect(c.texto, '4 de 3');
      expect(c.cupoRebasado, isTrue);
    });

    test('sin permiso de Personal, nada', () {
      expect(
        coberturaDeLaLinea(asignadas: null, plazas: 3, esDePersonal: true),
        isNull,
      );
    });
  });
}

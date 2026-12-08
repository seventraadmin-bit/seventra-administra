// LOS ESCALONES DEL AVISO, VIGILADOS EN LA WEB.
//
// La definición normativa está en el backend —`AvisoDeVencimiento.cs`— y lo que mantiene
// iguales las dos copias es una prueba ENTRE REPOSITORIOS que vive allá. Estas dos son de
// FORMA: cazan que alguien toque esta lista de aquí sin mirar la otra.
//
// 🚫 LA LISTA EXACTA SE AFIRMA A PROPÓSITO, y es la excepción escrita de la casa: una
// prueba no se fija a una lista exacta SALVO en una enumeración cerrada, donde romperse al
// añadir ES la función. Un cuarto escalón no es una ampliación inofensiva: es otro aviso
// más en la campana, y pasa por el dueño.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/avisos/escalones_de_aviso.dart';

void main() {
  group('los escalones del aviso de vencimiento', () {
    test('son 60, 30 y 15, de mayor a menor, y el día que vence NO es uno', () {
      expect(escalonesDeAvisoEnDias, [60, 30, 15]);

      for (var i = 1; i < escalonesDeAvisoEnDias.length; i++) {
        expect(
          escalonesDeAvisoEnDias[i],
          lessThan(escalonesDeAvisoEnDias[i - 1]),
          reason:
              'El orden es parte del dato: la campana agrupa por el escalón que acaba '
              'de cruzarse, y leerla al revés cambiaría qué aviso sale primero.',
        );
      }

      expect(
        escalonesDeAvisoEnDias,
        isNot(contains(0)),
        reason:
            'El día que vence no es un umbral: es que no faltan días. Con el 0 dentro, '
            'el escalón más corto valdría 0 y la fecha límite de aviso saldría el mismo '
            'día del límite en vez de quince días antes.',
      );
    });

    test('los dos extremos SE LEEN de la lista y no se escriben aparte', () {
      // CONTRA EL MÁXIMO Y EL MÍNIMO, no contra 60 y 15: así esto caza el único modo en
      // que un acceso por posición puede quedarse viejo.
      expect(
        primerEscalonDeAvisoEnDias,
        escalonesDeAvisoEnDias.reduce((a, b) => a > b ? a : b),
      );

      expect(
        escalonMasCortoDeAvisoEnDias,
        escalonesDeAvisoEnDias.reduce((a, b) => a < b ? a : b),
      );
    });
  });
}

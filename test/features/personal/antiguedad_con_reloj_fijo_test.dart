// [D-106] · LA ANTIGÜEDAD SEMBRADA POR UNA PRUEBA, CON EL RELOJ FIJO.
//
// ## Por qué existe, y es una instrucción del dueño del 1-dic-2026
//
// `personal_bajas_responsive_widget_test.dart` afirma que la columna «Antigüedad» dice
// algo que contiene la palabra **«días»**, y sembraba la fecha de ingreso **fija** en
// `DateTime(2026, 1, 1)`. El **1-dic-2026** esa prueba se puso **roja en sus cinco
// tamaños**: eran once meses EXACTOS, el residuo de días era cero y la columna decía
// «11 meses». El **2-dic** volvió a verde sola.
//
// 🚫 **UNA PRUEBA QUE SE CURA SOLA AL DÍA SIGUIENTE ES PEOR QUE UNA ROJA**, porque la
// corrida siguiente la tapa: el 1-dic la suite web enseñó **seis** fallos y el 2-dic
// **uno**, con el mismo código. Por eso el dueño pidió un candado que no dependa del día
// en que se corre, y aquí el reloj **se fija**.
//
// ## Lo que se mide, que es la REGLA y no la pantalla
//
// `antiguedadTexto` elige la frase por los componentes del ciclo —años, meses, residuo de
// días— y escribe «días» **sólo por debajo del mes**. Así que lo que hay que poder
// afirmar es que **la fecha que la prueba siembra cae siempre por debajo del mes**, corra
// el día que corra. Eso se comprueba sobre `calcularCicloLaboralDesdeFechas`, que es puro
// y **acepta `hoy`** — sin montar ninguna pantalla y sin tocar producción.
//
// ⚠️ **Y la falsificación va con su fecha real:** la última prueba reproduce el defecto
// con la fecha fija que había, en los dos días que lo disparan.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/features/personal/domain/usecases/calcular_ciclo_laboral_empleado.dart';

void main() {
  /// Los días que rompen un cálculo de meses: el **primero** de un mes, el **último** de
  /// uno de 31, de uno de 30, el 28 de febrero y un **29 de febrero** bisiesto.
  const relojes = <(String, int, int, int)>[
    ('día 1 de mes', 2027, 1, 1),
    ('día 1, con el mes anterior de 30', 2027, 5, 1),
    ('último día de un mes de 31', 2026, 12, 31),
    ('último día de un mes de 30', 2027, 4, 30),
    ('último día de febrero', 2027, 2, 28),
    ('29 de febrero bisiesto', 2028, 2, 29),
  ];

  group('[D-106] la antigüedad que siembra la prueba responsive', () {
    for (final (nombre, anio, mes, dia) in relojes) {
      test('$nombre: cinco días de ingreso siguen siendo DÍAS', () {
        final hoy = DateTime(anio, mes, dia);
        final ingreso = hoy.subtract(const Duration(days: 5));

        final ciclo = calcularCicloLaboralDesdeFechas(
          fechaIngreso: ingreso,
          estatus: 'activo',
          hoy: hoy,
        );

        // LOS TRES COMPONENTES QUE DECIDEN LA FRASE. Con años y meses en cero,
        // `antiguedadTexto` cae en `antiguedadCompactaDias` —«{dias} días»— y la columna
        // dice días **cualquier día del año**.
        expect(ciclo.antiguedadAnios, 0, reason: 'con años > 0 el texto diría «N años» y perdería «días»');
        expect(ciclo.antiguedadMeses, 0, reason: 'con meses > 0 el texto diría «N meses …»');
        expect(ciclo.diasLaborados, 5);
      });
    }
  });

  // =========================================================================
  // LA FALSIFICACIÓN: el defecto de verdad, con su fecha de verdad
  // =========================================================================

  group('[D-106] la fecha FIJA que había, y por qué se quitó', () {
    test('el 1-dic-2026 el residuo de días era CERO, y el texto perdía la palabra', () {
      final ciclo = calcularCicloLaboralDesdeFechas(
        fechaIngreso: DateTime(2026, 1, 1),
        estatus: 'activo',
        hoy: DateTime(2026, 12, 1),
      );

      expect(ciclo.antiguedadAnios, 0);
      expect(ciclo.antiguedadMeses, 11);

      // 🚫 ÉSTE ES EL DEFECTO, EN UN NÚMERO: sin residuo, `antiguedadTexto` usa
      // `antiguedadCompactaMeses` —«11 meses»— y la afirmación de la prueba responsive,
      // que busca «días», no encontraba nada.
      expect(ciclo.antiguedadDiasResiduales, 0);
    });

    test('el 2-dic-2026 volvía a verde sola, que es lo que la hacía invisible', () {
      final ciclo = calcularCicloLaboralDesdeFechas(
        fechaIngreso: DateTime(2026, 1, 1),
        estatus: 'activo',
        hoy: DateTime(2026, 12, 2),
      );

      expect(ciclo.antiguedadMeses, 11);
      expect(ciclo.antiguedadDiasResiduales, 1);
    });

    test('y desde el 1-ene-2027 habría fallado TODOS los días, al cruzar el año', () {
      // ⚠️ Esto es lo que el dueño no podía ver el 1-dic: la prueba no era frágil «un día
      // al mes». Con la antigüedad por encima del año el texto pasa a «N años …» y **ya
      // no contiene «días» ningún día**. Sólo pasaba por estar todavía por debajo.
      for (final hoy in [DateTime(2027, 1, 1), DateTime(2027, 3, 15), DateTime(2028, 7, 9)]) {
        final ciclo = calcularCicloLaboralDesdeFechas(
          fechaIngreso: DateTime(2026, 1, 1),
          estatus: 'activo',
          hoy: hoy,
        );

        expect(
          ciclo.antiguedadAnios,
          greaterThan(0),
          reason: 'el $hoy la antigüedad ya es de años, y el texto deja de decir días',
        );
      }
    });
  });
}

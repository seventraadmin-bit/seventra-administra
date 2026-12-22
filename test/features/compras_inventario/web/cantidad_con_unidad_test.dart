// LA CANTIDAD CON SU UNIDAD — etapa 15
//
// Los MISMOS casos que `CantidadConUnidadTests` del servidor: la pantalla y el resguardo en
// PDF tienen que decir lo mismo. El plural sencillo, sin estropear lo que la empresa ya
// escribió en plural o abreviado («2 pzas», no «2 pzases»).

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/features/compras_inventario/web/modelos/inventario.dart';

void main() {
  const casos = <(int, String, String)>[
    (1, 'par', '1 par'),
    (10, 'par', '10 pares'),
    (3, 'pieza', '3 piezas'),
    (2, 'pza', '2 pzas'),
    (4, 'luz', '4 luces'),
    (1500, 'caja', '1,500 cajas'),
    (2, 'pzas', '2 pzas'),
    (5, 'kg', '5 kg'),
    (3, 'lt', '3 lt'),
    (2, 'pza.', '2 pza.'),
    (6, 'PZAS', '6 PZAS'),
    (2, 'rollo de 50 m', '2 rollo de 50 m'),
    (7, '', '7'),
  ];

  group('cantidadCon pone el plural sólo cuando hace falta', () {
    for (final (cantidad, unidad, esperado) in casos) {
      test('$cantidad «$unidad» → «$esperado»', () {
        expect(cantidadCon(cantidad, unidad), esperado);
      });
    }
  });

  test('una unidad sin vocal no se pluraliza', () {
    // «pqt» y «cjt» son abreviaturas: sin vocal no hay palabra que poner en plural.
    expect(cantidadCon(3, 'pqt'), '3 pqt');
    expect(cantidadCon(5, 'cjt'), '5 cjt');
    // Y CON VOCAL Y MÁS DE DOS LETRAS, SÍ: «rollo» → «rollos».
    expect(cantidadCon(2, 'rollo'), '2 rollos');
  });
}

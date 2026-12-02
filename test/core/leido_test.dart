// [D-103] · «NO SE PUDO LEER» NO ES «NO HAY NINGUNO».
//
// ## El defecto, tal como lo vio el dueño
//
// 🚫 **Ronda en pantalla de C5, 1-dic-2026.** Con un usuario que sólo tiene
// `clients_services.read`, la pestaña Comercial decía «**Puesto no encontrado · 24 × 24**»
// y los Vínculos «**La empresa todavía no tiene sucursales.**». Las dos frases eran
// falsas: el puesto existe y la empresa sí tiene sucursales. Lo que pasa es que
// `/positions` y `/branches` exigen **`organizacion.ver`** y contestan **403** — mientras
// que `/shift-modalities` exige `clients_services.read`, que ella sí tiene, y por eso la
// modalidad salía bien. **Esa asimetría es la que delató el defecto.**
//
// La causa era una línea repetida por media web: `failure: (_) => const []`.
//
// ## Lo que se fija aquí
//
// El **tipo** que hace imposible confundirlos. Las pantallas se prueban cada una en su
// archivo; esto es la regla que todas comparten, y **el idioma**: «No se puede mostrar»,
// el mismo de la columna Personal de los dos listados, con el permiso nombrado **sólo
// cuando el servidor dijo 403**.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/error/failure.dart';
import 'package:riseg_one/core/error/leido.dart';
import 'package:riseg_one/core/error/result.dart';

void main() {
  group('[D-103] los tres estados', () {
    test('con datos: se pudo, hay de dónde, y están', () {
      const l = Leido.datos(['OPS', 'GUARDIA']);

      expect(l.sePudo, isTrue);
      expect(l.hayDeDonde, isTrue);
      expect(l.filas, ['OPS', 'GUARDIA']);
      expect(l.noSePudo, isNull);
    });

    test('vacío: SE PUDO leer, y no hay ninguno', () {
      const l = Leido<String>.datos([]);

      expect(l.sePudo, isTrue, reason: 'vacío es una respuesta, no un fallo');
      expect(l.hayDeDonde, isFalse);
      expect(l.noSePudo, isNull);
    });

    test('no se pudo: ni se pudo ni hay de dónde, y DICE por qué', () {
      const l = Leido<String>.noSePudo('No se puede mostrar: la lectura falló.');

      expect(l.sePudo, isFalse);
      expect(l.hayDeDonde, isFalse);
      expect(l.noSePudo, 'No se puede mostrar: la lectura falló.');
    });

    // 🚫 **LA TRAMPA QUE ESTO CIERRA:** quien sólo recorre las filas no tiene que decidir
    // nada —van vacías—, pero quien AFIRMA algo sobre la ausencia tiene que preguntar por
    // `sePudo`, que es el que no se puede ignorar sin que se note.
    test('sin poder leer, las filas van vacías: recorrerlas no inventa nada', () {
      const l = Leido<String>.noSePudo('No se puede mostrar: la lectura falló.');

      expect(l.filas, isEmpty);
    });
  });

  group('[D-103] el motivo, y cuándo se nombra el permiso', () {
    test('un 403 con permiso nombrado lo dice', () {
      final texto = porQueNoSePudo(
        const ApiHttpFailure(statusCode: 403, message: 'x', codigo: 'permission_missing'),
        permiso: 'Organización',
      );

      expect(texto, 'No se puede mostrar: hace falta permiso de lectura en Organización.');
    });

    // ⚠️ **UNA CAÍDA DE RED NO ES UNA FALTA DE PERMISO**, y decirlo mandaría a alguien a
    // pedir un permiso que ya tiene.
    test('un fallo que NO es 403 no acusa a ningún permiso', () {
      final texto = porQueNoSePudo(
        const ApiTimeoutFailure('se acabó el tiempo'),
        permiso: 'Organización',
      );

      expect(texto, 'No se puede mostrar: la lectura falló.');
      expect(texto, isNot(contains('permiso')));
    });

    test('un 500 tampoco', () {
      final texto = porQueNoSePudo(
        const ApiHttpFailure(statusCode: 500, message: 'x'),
        permiso: 'Organización',
      );

      expect(texto, isNot(contains('permiso')));
    });

    test('sin permiso que nombrar, la frase corta', () {
      final texto = porQueNoSePudo(
        const ApiHttpFailure(statusCode: 403, message: 'x'),
      );

      expect(texto, 'No se puede mostrar: la lectura falló.');
    });

    test('y donde va el dato se escribe corto, igual que en los listados', () {
      expect(noSePuedeMostrar, 'No se puede mostrar');
    });
  });

  group('[D-103] leído desde un Result', () {
    test('ok trae las filas', () {
      final l = leido(const Result.ok(['a', 'b']));

      expect(l.sePudo, isTrue);
      expect(l.filas, ['a', 'b']);
    });

    // 🚫 **LA FALSIFICACIÓN DE LA LÍNEA QUE HABÍA**: `failure: (_) => const []` daba
    // exactamente esto — `sePudo` en **verdadero** y cero filas, o sea «no hay ninguno».
    test('un fallo NO se convierte en una lista vacía', () {
      final l = leido<String>(
        const Result.failure(ApiHttpFailure(statusCode: 403, message: 'x')),
        permiso: 'Organización',
      );

      expect(l.sePudo, isFalse);
      expect(l.filas, isEmpty);
      expect(l.noSePudo, contains('Organización'));
    });
  });
}

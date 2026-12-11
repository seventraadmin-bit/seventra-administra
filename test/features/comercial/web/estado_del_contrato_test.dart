// LAS DOS REGLAS DERIVADAS DE UN CONTRATO, probadas sin pantalla.
//
// 🚫 **DE DÓNDE SALEN, Y LA SEGUNDA NACIÓ DE UN DEFECTO MÍO.** Terminar admite una fecha
// futura (dueño, 10-dic-2026), así que un contrato **terminado** puede seguir cubriendo: de
// ahí `terminacionPendiente`. Y cancelar antes de empezar deja `terminated_on` **antes** del
// inicio —la 0071—, que **también** es una fecha futura cuando el contrato empezaba más
// adelante: con dos condiciones en vez de tres, la insignia de un contrato cancelado decía
// «**Termina el 30/dic/2026**», como si fuera a cubrir hasta entonces. **Lo cazó el dueño
// leyendo la regla, no la pantalla.**
//
// 🔑 **Y EL SERVIDOR YA TENÍA LAS TRES CONDICIONES.** Estas pruebas existen para que las dos
// mitades digan lo mismo: si una se mueve sin la otra, la pantalla contradice a la condición
// temporal que recibe.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';

void main() {
  const hoy = DiaDeNegocio(2026, 12, 10);

  /// Un contrato, con lo mínimo que estas dos reglas miran.
  Contrato contrato({
    required String estatus,
    String? inicio,
    String? terminadoEn,
    String condicion = 'in_force',
  }) => Contrato.deJson({
    'id': '0193f0a0-0000-7000-8000-0000000000f1',
    'clientId': '0193f0a0-0000-7000-8000-00000000c001',
    'code': 'CTR-000001',
    'title': 'Vigilancia nocturna',
    'status': estatus,
    'temporalCondition': condicion,
    if (inicio != null) 'startsOn': inicio,
    if (terminadoEn != null) 'terminatedOn': terminadoEn,
    'updatedAt': '2026-12-01T00:00:00Z',
  });

  group('la terminación que todavía no llega', () {
    test('una fecha futura DENTRO de la vida del contrato es pendiente', () {
      final c = contrato(
        estatus: 'terminated',
        inicio: '2026-01-01',
        terminadoEn: '2026-12-31',
      );

      expect(c.terminacionPendiente(hoy), const DiaDeNegocio(2026, 12, 31));
      expect(c.canceladoAntesDeEmpezar, isFalse);
    });

    test('el día mismo todavía cuenta, y el siguiente ya no', () {
      expect(
        contrato(estatus: 'terminated', inicio: '2026-01-01', terminadoEn: '2026-12-10')
            .terminacionPendiente(hoy),
        hoy,
      );

      expect(
        contrato(estatus: 'terminated', inicio: '2026-01-01', terminadoEn: '2026-12-09')
            .terminacionPendiente(hoy),
        isNull,
      );
    });

    test('un contrato ACTIVO no tiene terminación pendiente', () {
      expect(
        contrato(estatus: 'active', inicio: '2026-01-01').terminacionPendiente(hoy),
        isNull,
      );
    });
  });

  group('🚫 un contrato CANCELADO antes de empezar nunca rige', () {
    /// **EL CASO EXACTO DEL DUEÑO:** CTR-000001 empieza el 31-dic y se cancela hoy, así que
    /// su terminación queda en el **30-dic**, que es **futuro**.
    Contrato elCancelado() => contrato(
      estatus: 'terminated',
      // ⚠️ **El servidor manda `terminated`**, no `upcoming`: su regla tiene las tres
      // condiciones. Esta prueba usa lo que de verdad llega.
      condicion: 'terminated',
      inicio: '2026-12-31',
      terminadoEn: '2026-12-30',
    );

    test('lo dice, aunque su fecha de terminación sea futura', () {
      expect(elCancelado().canceladoAntesDeEmpezar, isTrue);
    });

    test('🔑 y NO tiene terminación pendiente, que era el defecto', () {
      // La falsificación del arreglo: la fecha **es** futura —faltan veinte días—, así que
      // con dos condiciones esto devolvía el 30-dic y la insignia decía «Termina el …».
      expect(elCancelado().terminadoEn!.diasDesde(hoy), 20);
      expect(elCancelado().terminacionPendiente(hoy), isNull);
    });

    test('y un contrato que SÍ rigió y luego terminó no es una cancelación', () {
      // La otra mitad: sin ella, cualquier terminado leería «Cancelado antes de empezar».
      final termino = contrato(
        estatus: 'terminated',
        condicion: 'terminated',
        inicio: '2026-01-01',
        terminadoEn: '2026-06-30',
      );

      expect(termino.canceladoAntesDeEmpezar, isFalse);
      expect(termino.terminacionPendiente(hoy), isNull);
    });

    test('sin una de las dos fechas no se afirma nada', () {
      // ⚠️ No se puede saber que nunca rigió sin las dos, y **ausencia no es cero**.
      expect(
        contrato(estatus: 'terminated', terminadoEn: '2026-12-30').canceladoAntesDeEmpezar,
        isFalse,
      );
      expect(
        contrato(estatus: 'terminated', inicio: '2026-12-31').canceladoAntesDeEmpezar,
        isFalse,
      );
    });
  });
}

// EL ESTATUS DE UN CONTRATO TAL COMO SE VE, probado sin pantalla.
//
// 🚫 **DE DÓNDE SALE: DOS HALLAZGOS DEL DUEÑO EN LA RONDA DEL 11-dic-2026.** **H16**, un
// contrato terminado con fecha futura enseñaba «Terminado» en rojo mientras todavía cubría;
// **H17**, el cancelado antes de empezar enseñaba «Terminado» y un periodo que acababa antes
// de empezar. Los dos se ven en la misma columna, y los dos salen de leer la columna CRUDA
// en lugar de derivarla.
//
// 🔑 **LO QUE ESTAS PRUEBAS VIGILAN Y UNA DE PANTALLA NO:** que la regla sea **la misma tres
// veces** —la fila, el expediente y, en C7-4, la ficha del servicio—. Una prueba de pantalla
// mide un sitio; esto mide la pieza que los tres comparten.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/design_system/components/riseg_status_badge.dart';
import 'package:riseg_one/core/estatus/tono_de_estatus.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/estatus_de_contrato_en_pantalla.dart';

void main() {
  const hoy = DiaDeNegocio(2026, 12, 11);

  Contrato contrato({
    required String estatus,
    String? inicio,
    String? terminadoEn,
  }) => Contrato.deJson({
    'id': '0193f0a0-0000-7000-8000-0000000000f1',
    'clientId': '0193f0a0-0000-7000-8000-00000000c001',
    'code': 'CTR-000001',
    'title': 'Vigilancia nocturna',
    'status': estatus,
    'temporalCondition': 'terminated',
    if (inicio != null) 'startsOn': inicio,
    if (terminadoEn != null) 'terminatedOn': terminadoEn,
    'updatedAt': '2026-12-01T00:00:00Z',
  });

  group('H16 · una terminación que todavía no llega sigue siendo «Activo»', () {
    test('la etiqueta y el tono son los de un activo, no los de un terminado', () {
      final visto = estatusDeContratoEnPantalla(
        contrato(
          estatus: 'terminated',
          inicio: '2026-01-01',
          terminadoEn: '2026-12-31',
        ),
        hoy,
      );

      expect(visto?.etiqueta, 'Activo');

      // 🔑 **EL TONO SALE DE `tonoDelEstatus`, Y ASÍ SE AFIRMA.** Escribir
      // `RisegStatusTone.success` aquí congelaría una decisión que vive en otro archivo —el
      // que existe porque hubo seis `switch` discrepando—; comparando contra la fuente, el
      // día que la casa cambie el tono de «Activo» esta prueba lo sigue.
      expect(visto?.tono, tonoDelEstatus('active').tono);
      expect(visto?.tono, isNot(tonoDelEstatus('terminated').tono));
    });

    test('⚠️ y el día que la fecha pasa, vuelve a decir «Terminado»', () {
      // La falsificación del arreglo: con la fecha ya pasada no hay terminación pendiente,
      // así que esto tiene que volver a lo de siempre. Sin esta mitad, un contrato terminado
      // hace un año diría «Activo» para siempre.
      final visto = estatusDeContratoEnPantalla(
        contrato(
          estatus: 'terminated',
          inicio: '2026-01-01',
          terminadoEn: '2026-12-10',
        ),
        hoy,
      );

      expect(visto?.etiqueta, 'Terminado');
      expect(visto?.tono, tonoDelEstatus('terminated').tono);
    });
  });

  group('H17 · el cancelado antes de empezar dice «Cancelado»', () {
    /// **EL CASO EXACTO DEL DUEÑO:** CTR-000001 empieza el 31-dic y se cancela hoy, así que
    /// su terminación queda en el **30-dic** — futuro, y **anterior a su inicio**.
    Contrato elCancelado() => contrato(
      estatus: 'terminated',
      inicio: '2026-12-31',
      terminadoEn: '2026-12-30',
    );

    test('con su propia etiqueta, y NEUTRO en vez del rojo de terminar', () {
      final visto = estatusDeContratoEnPantalla(elCancelado(), hoy);

      expect(visto?.etiqueta, 'Cancelado');
      expect(visto?.tono, tonoDelEstatus(codigoDeContratoCancelado).tono);

      // 🔑 **Y NO ES ROJO A PROPÓSITO:** terminar deja servicios cobrando —eso es D-88— y
      // cancelar algo que no empezó **no deja nada detrás**.
      expect(visto?.tono, RisegStatusTone.neutral);
      expect(visto?.tono, isNot(tonoDelEstatus('terminated').tono));
    });

    test('🔑 y gana al «Activo» de H16, que también sería cierto', () {
      // ⚠️ **EL ORDEN ES LA MITAD DE LA REGLA.** Un cancelado tiene fecha de término
      // **futura**, así que preguntar primero por la terminación pendiente lo haría pasar
      // por «Activo» — un contrato que nunca rigió, enseñado como vigente.
      expect(elCancelado().terminadoEn!.diasDesde(hoy), 19);
      expect(estatusDeContratoEnPantalla(elCancelado(), hoy)?.etiqueta, 'Cancelado');
    });
  });

  group('lo de siempre no se toca', () {
    test('un borrador, un activo y un terminado dicen su estatus', () {
      expect(
        estatusDeContratoEnPantalla(contrato(estatus: 'draft'), hoy)?.etiqueta,
        'Borrador',
      );

      expect(
        estatusDeContratoEnPantalla(
          contrato(estatus: 'active', inicio: '2026-01-01'),
          hoy,
        )?.etiqueta,
        'Activo',
      );

      expect(
        estatusDeContratoEnPantalla(
          contrato(estatus: 'terminated', inicio: '2026-01-01', terminadoEn: '2026-06-30'),
          hoy,
        )?.etiqueta,
        'Terminado',
      );
    });

    test('🚫 y un estatus que esta versión no conoce NO se pinta: devuelve nulo', () {
      // ⚠️ Es lo que hacía la fila antes —`if (contrato.estatus case final e?)`— y se
      // conserva: una insignia inventada diría algo que no se sabe, y el resto de la fila
      // sigue siendo cierto.
      expect(estatusDeContratoEnPantalla(contrato(estatus: 'lo_que_sea'), hoy), isNull);
    });
  });
}

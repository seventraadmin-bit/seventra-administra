// LA REGLA DE LA INSIGNIA DE UN CONTRATO, PROBADA SIN PANTALLA.
//
// Es una función pura: recibe la condición temporal, el fin efectivo, el folio del sucesor
// y el día de negocio, y devuelve qué se enseña. Probarla aquí —y no a través del
// expediente— es lo que permite cubrir los siete casos sin levantar siete pantallas.
//
// ⚠️ EL UMBRAL NO SE ESCRIBE EN ESTE ARCHIVO. Las fechas se construyen DESDE
// `primerEscalonDeAvisoEnDias`, así que el día que ese número cambie estas pruebas siguen
// probando la regla en vez de romperse por el borde.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/avisos/escalones_de_aviso.dart';
import 'package:riseg_one/core/fechas/fecha_en_pantalla.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/presentation/insignia_de_contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/insignia_temporal.dart';

void main() {
  const hoy = DiaDeNegocio(2026, 12, 8);

  /// Aritmética en UTC a propósito: sin horario de verano, sumar días no puede mover el
  /// día. Es la misma cuenta que hace `diasDesde`.
  DiaDeNegocio enDias(int dias) {
    final fecha = DateTime.utc(
      hoy.anio,
      hoy.mes,
      hoy.dia,
    ).add(Duration(days: dias));

    return DiaDeNegocio(fecha.year, fecha.month, fecha.day);
  }

  InsigniaTemporal? insignia({
    required CondicionTemporalDeContrato condicion,
    DiaDeNegocio? finEfectivo,
    String? folioDelSucesor,
    DiaDeNegocio? terminacionPendiente,
    bool canceladoAntesDeEmpezar = false,
  }) => insigniaDeContrato(
    condicion: condicion,
    finEfectivo: finEfectivo,
    folioDelSucesor: folioDelSucesor,
    hoy: hoy,
    terminacionPendiente: terminacionPendiente,
    canceladoAntesDeEmpezar: canceladoAntesDeEmpezar,
  );

  group('un contrato que todavía no rige', () {
    test('un BORRADOR no enseña insignia temporal', () {
      // Su estatus ya dice «Borrador»; la vigencia de un borrador no existe.
      expect(
        insignia(
          condicion: CondicionTemporalDeContrato.borrador,
          finEfectivo: enDias(30),
        ),
        isNull,
      );
    });

    test('uno que no ha empezado dice Próximo', () {
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.proxima,
        finEfectivo: enDias(400),
      );

      expect(temporal?.etiqueta, 'Próximo');
      expect(temporal?.tono, RisegStatusTone.info);
    });
  });

  group('un contrato vigente SIN sucesor', () {
    test('dentro del primer escalón dice cuántos días faltan', () {
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: enDias(primerEscalonDeAvisoEnDias),
      );

      expect(temporal?.etiqueta, 'Vence en $primerEscalonDeAvisoEnDias días');
      expect(temporal?.tono, RisegStatusTone.warning);
    });

    test('UN DÍA ANTES del primer escalón todavía no avisa', () {
      // EL BORDE, en las dos direcciones: el escalón entra y el día siguiente no. Sin
      // esta pareja, un `<` por un `<=` pasaría limpio.
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: enDias(primerEscalonDeAvisoEnDias + 1),
      );

      expect(temporal?.etiqueta, 'Vigente');
      expect(temporal?.tono, RisegStatusTone.success);
    });

    test('a un día lo dice en SINGULAR', () {
      expect(
        insignia(
          condicion: CondicionTemporalDeContrato.vigente,
          finEfectivo: enDias(1),
        )?.etiqueta,
        'Vence en 1 día',
      );
    });

    test('el día que vence dice «Vence hoy» y no «en 0 días»', () {
      // El 0 no es un escalón —no está en la lista— pero el día que vence sí se dice, y
      // «Vence en 0 días» no es español.
      expect(
        insignia(
          condicion: CondicionTemporalDeContrato.vigente,
          finEfectivo: enDias(0),
        )?.etiqueta,
        'Vence hoy',
      );
    });

    test('sin fecha de fin dice Vigente, sin cuenta atrás que inventar', () {
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: null,
      );

      expect(temporal?.etiqueta, 'Vigente');
      expect(temporal?.tono, RisegStatusTone.success);
    });
  });

  group('un contrato YA RENOVADO', () {
    test('vigente, dice con qué sigue y hasta cuándo rige', () {
      final temporal = insigniaDeContrato(
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: const DiaDeNegocio(2026, 10, 31),
        folioDelSucesor: 'CTR-000123',
        hoy: const DiaDeNegocio(2026, 10, 1),
        terminacionPendiente: null,
        canceladoAntesDeEmpezar: false,
      );

      expect(
        temporal?.etiqueta,
        'Renovado por CTR-000123 · vigente hasta el 31/oct/2026',
      );
      expect(temporal?.tono, RisegStatusTone.info);
    });

    test('🔑 EL SUCESOR APAGA LA CUENTA ATRÁS aunque venza dentro del escalón', () {
      // La regla que importa: un contrato renovado que vence en doce días NO TIENE NADA
      // QUE HACER. Decirle «Vence en 12 días» mandaría a alguien a renovar lo ya renovado.
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: enDias(12),
        folioDelSucesor: 'CTR-000123',
      );

      expect(temporal?.etiqueta, isNot(contains('Vence')));
      expect(temporal?.etiqueta, contains('Renovado por CTR-000123'));
    });

    test('vencido, es historia: lo dice en tono neutro', () {
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.vencida,
        finEfectivo: enDias(-5),
        folioDelSucesor: 'CTR-000123',
      );

      expect(temporal?.etiqueta, 'Vencido · Renovado por CTR-000123');
      expect(temporal?.tono, RisegStatusTone.neutral);
    });
  });

  group('un contrato vencido SIN sucesor', () {
    test('es trabajo pendiente, y por eso NO va en neutro', () {
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.vencida,
        finEfectivo: enDias(-5),
      );

      expect(temporal?.etiqueta, 'Vencido');
      expect(
        temporal?.tono,
        RisegStatusTone.warning,
        reason:
            'Un contrato vencido y sin renovar es algo que hacer. En tono neutro se lee '
            'como historia y nadie vuelve a él.',
      );
    });
  });

  group('un contrato terminado', () {
    test('dice cuándo terminó, y no si vencía o no', () {
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.terminada,
        finEfectivo: const DiaDeNegocio(2026, 9, 30),
      );

      expect(temporal?.etiqueta, 'Terminó el 30/sep/2026');
      expect(temporal?.tono, RisegStatusTone.neutral);
    });

    test('sin fecha se CALLA, en vez de inventar un texto genérico', () {
      // No puede existir —terminar exige la fecha—, así que un nulo aquí sería una
      // contradicción entre dos datos de la misma respuesta.
      expect(
        insignia(
          condicion: CondicionTemporalDeContrato.terminada,
          finEfectivo: null,
        ),
        isNull,
      );
    });
  });

  // =========================================================================
  // LA TERMINACIÓN YA DECIDIDA Y TODAVÍA SIN LLEGAR — dueño, 10-dic-2026
  // =========================================================================
  //
  // 🚫 **ÉL PARÓ LO QUE YO HABÍA DEJADO.** Terminar admite una fecha futura, y hasta ella el
  // contrato sigue **vigente** para la cobertura, así que la insignia decía «**Vence en 16
  // días**». Su corrección: «**la insignia no puede decir «Vence» en un contrato terminado
  // cuya fecha aún no llega, porque «vence» se lee como «hay que renovar o avisar»**».
  group('un contrato terminado cuya fecha todavía no llega', () {
    test('con fecha FUTURA dice «Termina el …», y en neutral', () {
      final temporal = insignia(
        // Lo que llega del servidor es VIGENTE, que es lo correcto para la cobertura: por eso
        // sin la fecha de terminación esta insignia no podría distinguir el caso.
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: const DiaDeNegocio(2026, 12, 31),
        terminacionPendiente: const DiaDeNegocio(2026, 12, 31),
      );

      expect(temporal?.etiqueta, 'Termina el 31/dic/2026');

      // 🔑 **NEUTRAL Y NO ÁMBAR:** ámbar pide una decisión, y aquí ya se tomó.
      expect(temporal?.tono, RisegStatusTone.neutral);
    });

    test('el día mismo dice «Termina hoy», porque ese día todavía rige', () {
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: hoy,
        terminacionPendiente: hoy,
      );

      expect(temporal?.etiqueta, 'Termina hoy');
      expect(temporal?.tono, RisegStatusTone.neutral);
    });

    test('🚫 y NUNCA dice «Vence», que es lo que el dueño paró', () {
      // La falsificación del arreglo: con la fecha dentro del primer escalón del aviso, la
      // insignia vieja habría dicho «Vence en N días» — y eso invita a renovar algo que ya
      // está decidido que se acaba.
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: enDias(5),
        terminacionPendiente: enDias(5),
      );

      expect(temporal?.etiqueta, isNot(contains('Vence')));
      expect(temporal?.etiqueta, 'Termina el ${fechaDeNegocioCorta(enDias(5))}');
    });

    test('🚫 un contrato CANCELADO antes de empezar NO LLEVA INSIGNIA', () {
      // **EL CASO DEL DUEÑO, 10-dic-2026.** CTR-000001 empieza el 31-dic y al cancelarlo
      // queda con terminación el **30-dic**, que es **futuro**: sin esta rama la insignia
      // decía «Termina el 30/dic/2026» —como si fuera a cubrir hasta entonces— o «Terminó
      // el 30/dic/2026», que suena a que operó. **Nunca operó.**
      //
      // 🔑 **Y DESDE EL 11-dic DEVUELVE NULO, no un texto.** Al verlo en pantalla, el dueño
      // decidió (H16 y H17) que lo dijeran **el estatus** —«Cancelado»— y **el renglón de
      // vigencia** —«no rigió ningún día»—. Con la insignia puesta eran **tres copias del
      // mismo hecho**, que es el defecto que él mismo señaló en H15 en otro sitio.
      //
      // ⚠️ **Lo que esta prueba vigila es que siga CALLANDO**, no que no haga nada: sin la
      // rama, un cancelado cae en el `switch` con condición `terminada` y diría «Terminó el
      // 30/dic/2026» **al lado de un estatus que dice «Cancelado»**.
      expect(
        insignia(
          condicion: CondicionTemporalDeContrato.terminada,
          finEfectivo: const DiaDeNegocio(2026, 12, 30),
          canceladoAntesDeEmpezar: true,
        ),
        isNull,
      );
    });

    test('y manda sobre la terminación pendiente, no al revés', () {
      // 🔑 **EL ORDEN IMPORTA**: las dos condiciones pueden ser ciertas a la vez si alguien
      // pasara las dos, y la cancelación es la que describe el contrato — así que el nulo
      // de la cancelación tiene que ganarle al «Termina el …» de la terminación.
      expect(
        insignia(
          condicion: CondicionTemporalDeContrato.terminada,
          finEfectivo: const DiaDeNegocio(2026, 12, 30),
          terminacionPendiente: const DiaDeNegocio(2026, 12, 30),
          canceladoAntesDeEmpezar: true,
        ),
        isNull,
      );
    });

    test('una vez pasada, vuelve a ser la de siempre', () {
      // ⚠️ **Ya no hay terminación PENDIENTE**: el modelo devuelve nulo en cuanto la fecha
      // pasa, y entonces el servidor manda la condición `terminada`.
      final temporal = insignia(
        condicion: CondicionTemporalDeContrato.terminada,
        finEfectivo: enDias(-1),
      );

      expect(temporal?.etiqueta, 'Terminó el ${fechaDeNegocioCorta(enDias(-1))}');
      expect(temporal?.tono, RisegStatusTone.neutral);
    });
  });
}

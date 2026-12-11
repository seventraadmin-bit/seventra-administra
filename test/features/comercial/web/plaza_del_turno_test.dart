// H4 · LA PLAZA SE DERIVA DE LA HORA DE ENTRADA, y aquí está la regla pura.
//
// 🚫 **DE DÓNDE SALE.** El 10-dic-2026, en su ronda del ensayo, el dueño capturó un 12 × 12
// **nocturno** y la pantalla le pidió «Hora de entrada del turno de DÍA» y **rechazó las
// 21:00**. Su decisión: «**que escriba el horario y calcule el resto**». Así que ahora se
// escribe la hora de **esta** plaza y de ahí salen las dos cosas que se guardan: el periodo y
// la entrada del turno de día.
//
// 🔑 **LO QUE ESTAS PRUEBAS VIGILAN Y NINGUNA DE PANTALLA PUEDE:** que la derivación y su
// inversa **cierren el círculo** —escribir 21:00, guardar, volver a abrir y volver a leer
// 21:00— y que lo guardado siga cayendo dentro de la ventana que el `CHECK` de la 0067 exige,
// que es lo que hace que esto **no necesite migración**.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/features/comercial/web/modelos/condicion_comercial.dart';

void main() {
  /// Una modalidad del catálogo. Por omisión **12 × 12**: dos plazas y turnos de 12 h.
  ModalidadDeTurno modalidad({
    bool pidePeriodo = true,
    int? minutos = 720,
    String captura = 'hora_de_cambio',
  }) => ModalidadDeTurno.deJson({
    'id': '0193f0aa-0000-7000-8000-00000000bbbb',
    'code': 'doce_por_doce',
    'name': '12 × 12',
    'description': null,
    'requiresPeriod': pidePeriodo,
    'scheduleStyle': captura,
    'shiftMinutes': minutos,
    'status': 'activa',
  });

  group('la plaza se deriva de la hora que se escribe', () {
    test('una hora de la ventana de día es la plaza de DÍA, y se guarda igual', () {
      final plaza = modalidad().plazaDeLaEntrada(8 * 60)!;

      expect(plaza.periodo, PeriodoDeTurno.diurno);
      expect(plaza.horaDeCambio, 8 * 60);
    });

    test('🔑 las 21:00 son la plaza de NOCHE, y lo guardado son las 09:00', () {
      // **EL CASO DEL DUEÑO, EXACTO.** 21:00 + 12 h = 09:00, que es la entrada del turno de
      // día y **cae dentro de la ventana**: por eso el `CHECK` de la 0067 sigue valiendo y
      // no hay nada que migrar.
      final plaza = modalidad().plazaDeLaEntrada(21 * 60)!;

      expect(plaza.periodo, PeriodoDeTurno.nocturno);
      expect(plaza.horaDeCambio, 9 * 60);
      expect(
        plaza.horaDeCambio,
        inInclusiveRange(
          ModalidadDeTurno.entradaDiurnaMinima,
          ModalidadDeTurno.entradaDiurnaMaxima,
        ),
      );
    });

    test('las 20:00, que el dueño capturó en noviembre, ya son la de NOCHE', () {
      // ⚠️ **Y ESTO ES LO QUE CAMBIA DE LA REGLA DEL 19-nov:** entonces 20:00 se rechazaba
      // porque la pantalla pedía la hora del turno de DÍA y había que marcar el periodo a
      // mano —y él marcó «Diurno»—. Ahora 20:00 **significa** la plaza de noche, y no hay
      // nada que marcar con lo que contradecirse.
      final plaza = modalidad().plazaDeLaEntrada(20 * 60)!;

      expect(plaza.periodo, PeriodoDeTurno.nocturno);
      expect(plaza.horaDeCambio, 8 * 60);
    });

    test('los cuatro bordes de las dos ventanas entran', () {
      // 🔑 **INCLUSIVAS LAS DOS**, que es donde una comparación mal puesta se nota.
      final m = modalidad();

      expect(m.plazaDeLaEntrada(5 * 60)!.periodo, PeriodoDeTurno.diurno);
      expect(m.plazaDeLaEntrada(11 * 60)!.periodo, PeriodoDeTurno.diurno);
      expect(m.plazaDeLaEntrada(17 * 60)!.periodo, PeriodoDeTurno.nocturno);
      expect(m.plazaDeLaEntrada(23 * 60)!.periodo, PeriodoDeTurno.nocturno);
    });

    test('🚫 una hora que no es de NINGUNA de las dos se rechaza', () {
      // Con 14:00, la plaza de día entraría a las 02:00 —fuera de la ventana— y las 14:00
      // tampoco están dentro: no hay plaza que lo explique. **Sigue rechazándose**, que es
      // la mitad que este arreglo NO podía perder.
      final m = modalidad();

      expect(m.plazaDeLaEntrada(14 * 60), isNull);
      expect(m.plazaDeLaEntrada(4 * 60 + 59), isNull);
      expect(m.plazaDeLaEntrada(11 * 60 + 1), isNull);
      expect(m.plazaDeLaEntrada(16 * 60 + 59), isNull);
      expect(m.plazaDeLaEntrada(23 * 60 + 1), isNull);
    });

    test('la medianoche de un turno de noche cruza el día y sigue valiendo', () {
      // 23:00 + 12 h sale al día siguiente, así que la resta tiene que dar 11:00 y no un
      // número negativo. Es el borde que una resta sin módulo rompe.
      final plaza = modalidad().plazaDeLaEntrada(23 * 60)!;

      expect(plaza.periodo, PeriodoDeTurno.nocturno);
      expect(plaza.horaDeCambio, 11 * 60);
    });

    test('sin periodo la hora se guarda tal cual, y a cualquier hora', () {
      // ⚠️ **UN 24 × 24 NO TIENE DOS PLAZAS**, así que su turno puede entrar a las 20:00 si
      // así opera: la ventana es de las plazas que se llaman de día.
      final m = modalidad(pidePeriodo: false, minutos: 1440);

      expect(m.plazaDeLaEntrada(20 * 60)!.horaDeCambio, 20 * 60);
      expect(m.plazaDeLaEntrada(2 * 60)!.horaDeCambio, 2 * 60);
    });

    test('una modalidad que no se captura por hora no deriva nada', () {
      expect(
        modalidad(captura: 'semanal_vacia').plazaDeLaEntrada(8 * 60),
        isNull,
      );
    });
  });

  group('la ida y la vuelta cierran el círculo', () {
    test('escribir, guardar y volver a abrir devuelve LA MISMA hora', () {
      // 🚫 **ES LA PRUEBA QUE IMPIDE EL DEFECTO SIGUIENTE:** si la vuelta no fuera exacta,
      // abrir una condición nocturna enseñaría una hora que nadie escribió —la del turno de
      // día— y corregir el precio movería el horario sin que nadie lo pidiera.
      final m = modalidad();

      for (final escrita in [5 * 60, 8 * 60, 11 * 60, 17 * 60, 21 * 60, 23 * 60]) {
        final plaza = m.plazaDeLaEntrada(escrita)!;

        expect(
          m.entradaDeLaPlaza(
            plaza.horaDeCambio,
            nocturno: plaza.periodo == PeriodoDeTurno.nocturno,
          ),
          escrita,
          reason: 'la vuelta de ${escrita ~/ 60}:00 no dio la misma hora',
        );
      }
    });

    test('la ventana nocturna se DERIVA de la duración, no se escribe', () {
      // En un 12 × 12 son las 17:00 a 23:00. 🚫 Con otra duración, ese literal sería falso:
      // de ahí que la frase de la pantalla salga de aquí.
      expect(modalidad().ventanaNocturna, (desde: 17 * 60, hasta: 23 * 60));

      // Un turno de 8 h correría la ventana cuatro horas.
      expect(
        modalidad(minutos: 480).ventanaNocturna,
        (desde: 13 * 60, hasta: 19 * 60),
      );

      // Sin dos plazas no hay ventana nocturna que decir.
      expect(modalidad(pidePeriodo: false).ventanaNocturna, isNull);
    });
  });
}

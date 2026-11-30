// C5 · LOS AVISOS DE LA FICHA DE UN SERVICIO, afirmados SIN montar nada.
//
// ## Qué se fija aquí, y por qué cada cosa
//
//  1. **el aviso de «no cobra nada» mira LAS DOS cifras de dinero.** Una línea retirada
//     que todavía cobra NO es «no cobra»: su importe vive en lo que está por cerrar, así
//     que mirar sólo el mensual pondría el aviso en un servicio que SÍ factura este mes.
//     Es la regla que el dueño pidió el 29-nov-2026, con ese caso exacto;
//  2. **ese aviso NO sale en un servicio vencido**, aunque allí tampoco cobre nada: en un
//     vencido *es imposible* que haya una condición vigente, así que el aviso saldría en
//     TODOS y señalaría la consecuencia en lugar de la causa — que ya la dice el otro;
//  3. **el aviso del vencido tiene tres casos y el cero CALLA.** Con nadie asignado no hay
//     ninguna decisión que pedir, y la etiqueta «Vencido» ya lo dice;
//  4. **sin poder contar a la gente el aviso SIGUE SALIENDO, sin número**: «este servicio
//     está vencido» es información comercial, y lo que depende del permiso de Personal es
//     el número, no el hecho;
//  5. **ningún aviso mira el reloj del navegador.** La última prueba del archivo lo
//     comprueba leyendo el código fuente, y falla si alguien escribe `DateTime.now()`.
//
// ## Lo que NO está aquí
//
// Que la ficha los ENSEÑE. Un aviso impecable al que nadie llama deja las dos suites en
// verde y no sale nunca en pantalla, que es la lección de D-88: el cableado se comprueba en
// `servicios_expediente_test.dart`.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/modelos/cliente.dart';
import 'package:riseg_one/features/comercial/web/modelos/servicio.dart';
import 'package:riseg_one/features/comercial/web/presentation/avisos_de_la_ficha_del_servicio.dart';

void main() {
  /// Unos indicadores a medida. **Por omisión no cobra nada y no se sabe de su gente**,
  /// que es el caso más estrecho: cada prueba enciende sólo lo que necesita.
  IndicadoresDeServicio indicadores({
    List<Monto> mensual = const [],
    List<MontoPorCerrar> porCerrar = const [],
    int? personal,
    int? plazas,
    List<String>? turnos,
    bool? ivaMixto,
    int? programadas,
    DiaDeNegocio? proxima,
  }) => IndicadoresDeServicio(
    importeMensual: mensual,
    porCerrar: porCerrar,
    antiguedadEnMeses: 12,
    personalAsignado: personal,
    plazasContratadas: plazas,
    turnos: turnos,
    ivaMixto: ivaMixto,
    condicionesProgramadas: programadas,
    proximaProgramada: proxima,
  );

  /// Los avisos de un servicio **activo y vigente**, que es el caso de partida.
  List<AvisoDeLaFicha> deUnServicio({
    EstatusDeServicio? estatus = EstatusDeServicio.activo,
    CondicionTemporal? temporal = CondicionTemporal.vigente,
    IndicadoresDeServicio? i,
  }) => avisosDeLaFichaDelServicio(
    estatus: estatus,
    condicionTemporal: temporal,
    indicadores: i,
  );

  List<String> clavesDe(List<AvisoDeLaFicha> avisos) => [
    for (final a in avisos) a.clave,
  ];

  group('un servicio activo que no cobra nada', () {
    test('se señala, y la frase dice qué hacer', () {
      final avisos = deUnServicio(i: indicadores());

      expect(clavesDe(avisos), [claveSinCondicionQueCobre]);
      expect(
        avisos.single.mensaje,
        'Este servicio está activo y no tiene ninguna condición que cobre. '
        'Ponle una condición a alguna línea, o déjalo así a propósito.',
      );
    });

    test('con importe mensual NO se señala', () {
      final avisos = deUnServicio(
        i: indicadores(mensual: const [Monto(moneda: 'MXN', menores: 4500000)]),
      );

      expect(avisos, isEmpty);
    });

    // 🚫 **LA PRUEBA QUE EL DUEÑO PIDIÓ CON ESE CASO EXACTO**, y es la que falsifica la
    // forma fácil de escribir esto. Una línea RETIRADA cuya condición sigue abierta hasta
    // fin de mes tiene el importe mensual **vacío** y lo suyo en «por cerrar»: mirar sólo
    // el mensual diría «no cobra nada» de un servicio que factura este mes.
    test(
      'una línea RETIRADA que todavía cobra NO es «no cobra», y no se señala',
      () {
        final avisos = deUnServicio(
          i: indicadores(
            porCerrar: [
              MontoPorCerrar(
                monto: const Monto(moneda: 'MXN', menores: 900000),
                hasta: DiaDeNegocio.deTexto('2026-12-31'),
              ),
            ],
          ),
        );

        expect(
          avisos,
          isEmpty,
          reason:
              'Con lo que está por cerrar el servicio SÍ cobra este mes, así que '
              'el aviso de «no cobra nada» sería falso.',
        );
      },
    );

    test('sin indicadores NO se afirma nada sobre el dinero', () {
      // ⚠️ AUSENCIA NUNCA ES CERO: con los indicadores caídos, «no cobra nada» sería un
      // invento con la forma de un dato.
      expect(deUnServicio(i: null), isEmpty);
    });

    test('suspendido NO se señala: lo que dice la deuda es «activo»', () {
      expect(
        deUnServicio(
          estatus: EstatusDeServicio.suspendido,
          i: indicadores(),
        ),
        isEmpty,
      );
    });

    // 🔑 LA TRAMPA DE LA PAREJA, y sin esta prueba nadie la vería: el motor no admite una
    // condición que termine después de su servicio, así que un servicio VENCIDO no puede
    // tener ninguna condición vigente **nunca**. Sin el filtro, este aviso saldría en
    // todos los vencidos.
    test('vencido NO lleva el aviso de «no cobra nada», sólo el suyo', () {
      final avisos = deUnServicio(
        temporal: CondicionTemporal.vencida,
        i: indicadores(personal: 3),
      );

      expect(clavesDe(avisos), [claveVencidoConPersonal]);
    });

    test('próximo tampoco: todavía no ha empezado a cobrar', () {
      expect(
        deUnServicio(temporal: CondicionTemporal.proxima, i: indicadores()),
        isEmpty,
      );
    });
  });

  group('un servicio vencido con gente asignada', () {
    List<AvisoDeLaFicha> vencido({int? personal, bool conIndicadores = true}) =>
        deUnServicio(
          temporal: CondicionTemporal.vencida,
          i: conIndicadores ? indicadores(personal: personal) : null,
        );

    test('con tres personas lo dice con el número', () {
      expect(
        vencido(personal: 3).single.mensaje,
        'Servicio vencido con 3 personas asignadas: renuévalo o termínalo.',
      );
    });

    // EL BORDE DEL SINGULAR, que es el que se le nota a cualquiera: «1 persona asignadas»
    // es el mismo defecto que «1 meses» en la antigüedad.
    test('con una persona concuerda en singular, en las DOS palabras', () {
      expect(
        vencido(personal: 1).single.mensaje,
        'Servicio vencido con 1 persona asignada: renuévalo o termínalo.',
      );
    });

    test('con cero NO avisa: la etiqueta «Vencido» ya lo dice', () {
      expect(
        vencido(personal: 0),
        isEmpty,
        reason:
            'Sin nadie a quien mover, el aviso no pide ninguna decisión y sólo '
            'enseña a ignorar los avisos.',
      );
    });

    // 🔑 EL TERCER CASO, Y NO ES UN DETALLE: el aviso sigue saliendo, sin número.
    test('sin poder contar a la gente avisa igual, SIN número', () {
      final avisos = vencido(personal: null);

      expect(
        avisos.single.mensaje,
        'Servicio vencido: renuévalo o termínalo.',
      );

      // Y NO SE COLÓ UN CERO NI UN GUION en la frase, que es la forma en que esto se
      // rompería sin que nadie lo notara.
      expect(avisos.single.mensaje, isNot(contains('0')));
      expect(avisos.single.mensaje, isNot(contains('—')));
    });

    test('con los indicadores caídos avisa igual, SIN número', () {
      expect(
        vencido(conIndicadores: false).single.mensaje,
        'Servicio vencido: renuévalo o termínalo.',
      );
    });

    // EL ESTATUS NO MANDA AQUÍ: vencer es una lectura del calendario, y un servicio puede
    // estar activo y vencido a la vez — es justo el caso que esta deuda describe.
    test('vencido y activo es el caso de libro, y avisa', () {
      expect(
        clavesDe(vencido(personal: 2)),
        contains(claveVencidoConPersonal),
      );
    });

    test('terminado y vencido también avisa: su gente sigue en los papeles', () {
      expect(
        deUnServicio(
          estatus: EstatusDeServicio.terminado,
          temporal: CondicionTemporal.vencida,
          i: indicadores(personal: 2),
        ).single.mensaje,
        'Servicio vencido con 2 personas asignadas: renuévalo o termínalo.',
      );
    });
  });

  // =========================================================================
  // LO QUE ESTÁ PROGRAMADO ([D-82], tercer tercio)
  // =========================================================================
  //
  // 🚫 **EL NÚMERO Y LA FECHA LOS MANDA EL SERVIDOR.** Aquí no se cuenta nada ni se compara
  // ninguna fecha con hoy: eso costaba **una petición por línea** al abrir la ficha, y la
  // comparación habría salido del reloj del navegador. Decisión del dueño, 30-nov-2026.
  group('las condiciones programadas', () {
    test('dos programadas lo dicen con el número y la fecha de la próxima', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 1770000)],
          programadas: 2,
          proxima: const DiaDeNegocio(2027, 1, 5),
        ),
      );

      expect(clavesDe(avisos), [claveCondicionesProgramadas]);
      expect(
        avisos.single.mensaje,
        'Hay 2 condiciones programadas en este servicio; la próxima entra el '
        '5/ene/2027.',
      );
    });

    test('una concuerda en singular, en las DOS palabras', () {
      // EL MISMO BORDE QUE «1 persona asignadas» y que «1 meses»: se le nota a cualquiera
      // que lea la pantalla, y ya costó una ronda.
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 1770000)],
          programadas: 1,
          proxima: const DiaDeNegocio(2027, 3, 1),
        ),
      );

      expect(
        avisos.single.mensaje,
        'Hay 1 condición programada en este servicio; la próxima entra el '
        '1/mar/2027.',
      );
    });

    test('cero NO avisa: no hay nada que decir', () {
      expect(
        clavesDe(
          deUnServicio(
            i: indicadores(
              mensual: const [Monto(moneda: 'MXN', menores: 1770000)],
              programadas: 0,
            ),
          ),
        ),
        isEmpty,
      );
    });

    test('sin el dato tampoco avisa, en vez de decir que no hay ninguna', () {
      // 🚫 **AUSENCIA NUNCA ES CERO.** Un servidor que no mande el conteo no está diciendo
      // «no hay programadas»: no está diciendo nada, y callar es la única respuesta honesta.
      expect(
        clavesDe(
          deUnServicio(
            i: indicadores(
              mensual: const [Monto(moneda: 'MXN', menores: 1770000)],
            ),
          ),
        ),
        isEmpty,
      );
    });

    test('con el conteo y SIN fecha la frase queda a medias y sigue siendo cierta', () {
      // Son DOS campos y no uno, así que se admite que falte el segundo: «hay dos
      // programadas» sin la fecha dice menos, pero no dice nada falso.
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 1770000)],
          programadas: 2,
        ),
      );

      expect(
        avisos.single.mensaje,
        'Hay 2 condiciones programadas en este servicio.',
      );
    });

    test('un servicio VENCIDO con programadas dice las DOS cosas', () {
      // 🔑 **Y ES EL CASO QUE MÁS IMPORTA:** antes de decidir si se renueva o se termina,
      // que haya un cambio de precio ya programado es justo lo que hay que saber. Por eso
      // este aviso no depende del estado del servicio.
      final avisos = deUnServicio(
        temporal: CondicionTemporal.vencida,
        i: indicadores(
          personal: 3,
          programadas: 1,
          proxima: const DiaDeNegocio(2027, 1, 5),
        ),
      );

      expect(clavesDe(avisos), [
        claveVencidoConPersonal,
        claveCondicionesProgramadas,
      ]);
    });

    test('sin indicadores no avisa de nada', () {
      expect(clavesDe(deUnServicio()), isEmpty);
    });
  });

  group('un estatus o una temporalidad que esta versión no conoce', () {
    // SI EL MOTOR MANDA UN CÓDIGO NUEVO, los dos llegan NULOS. Y entonces no se avisa de
    // nada, que es lo correcto: inventar un aviso sobre un estado que no se entiende es
    // peor que callar.
    test('no avisa de nada, en vez de adivinar', () {
      expect(
        avisosDeLaFichaDelServicio(
          estatus: null,
          condicionTemporal: null,
          indicadores: indicadores(personal: 3),
        ),
        isEmpty,
      );
    });
  });

  // =========================================================================
  // 🚫 NINGÚN AVISO DERIVADO MIRA EL RELOJ DEL NAVEGADOR
  // =========================================================================
  //
  // Regla del dueño del 29-nov-2026, y pidió **una prueba que falle si se compara contra
  // `DateTime.now()`**, no sólo que el aviso salga.
  //
  // ⚠️ **SE COMPRUEBA LEYENDO EL CÓDIGO, y es el único modo que de verdad lo vigila:** la
  // función **no recibe ninguna fecha**, así que hoy no podría mirar el reloj ni queriendo.
  // Lo que puede pasar mañana es que alguien le añada un parámetro de fecha y derive la
  // temporalidad aquí — y eso **ninguna prueba de comportamiento lo vería**, porque con el
  // reloj de la máquina de pruebas los dos caminos dan el mismo resultado la mayor parte
  // del día. El mismo guardia que `textos_sin_jerga_interna_test.dart`, y por lo mismo.
  group('la regla del reloj', () {
    test('el archivo de los avisos no menciona la hora del navegador', () {
      final archivo = File(
        'lib/features/comercial/web/presentation/'
        'avisos_de_la_ficha_del_servicio.dart',
      );

      expect(
        archivo.existsSync(),
        isTrue,
        reason:
            'Si el archivo se movió, esta prueba hay que moverla con él: un '
            'guardia que no encuentra lo que vigila y contesta «verde» enseña a '
            'confiar en una comprobación que no ocurrió.',
      );

      // SIN LOS COMENTARIOS: el archivo EXPLICA por qué no se usa el reloj, y nombrarlo
      // para prohibirlo no puede hacer fallar la prueba que lo prohíbe.
      final codigo = archivo
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .where((l) => !l.trimLeft().startsWith('///'))
          .join('\n');

      for (final prohibido in const [
        'DateTime.now()',
        'DiaDeNegocio.hoy',
        'clock.now',
      ]) {
        expect(
          codigo,
          isNot(contains(prohibido)),
          reason:
              'Los avisos salen de la temporalidad que ya llega calculada con el '
              'día del negocio. Con el reloj del navegador, de las 18:00 a las '
              '23:59 un servicio que vence mañana se daría por vencido.',
        );
      }
    });
  });
}

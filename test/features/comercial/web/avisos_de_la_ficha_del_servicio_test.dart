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
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/modelos/servicio.dart';
import 'package:riseg_one/features/comercial/web/presentation/avisos_de_la_ficha_del_servicio.dart';
import 'package:riseg_one/features/comercial/web/presentation/caja_de_aviso.dart'
    show TonoDeAviso;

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
  ///
  /// ⚠️ **[contratos] NULO por omisión, que es «no se pudieron leer»**: así ninguna de las
  /// pruebas que miden otra cosa arrastra el aviso del papel.
  List<AvisoDeLaFicha> deUnServicio({
    EstatusDeServicio? estatus = EstatusDeServicio.activo,
    CondicionTemporal? temporal = CondicionTemporal.vigente,
    IndicadoresDeServicio? i,
    ContratosDelServicio? contratos,
  }) => avisosDeLaFichaDelServicio(
    estatus: estatus,
    condicionTemporal: temporal,
    indicadores: i,
    contratos: contratos,
  );

  /// Un contrato a medida, para destilar la lista como lo hace la pantalla.
  Contrato contrato({
    required CondicionTemporalDeContrato condicion,
    DiaDeNegocio? finEfectivo,
    DiaDeNegocio? inicio,
  }) => Contrato.deJson({
    'id': '0193f0a0-0000-7000-8000-0000000000${condicion.index}0',
    'clientId': '0193f0a0-0000-7000-8000-00000000c001',
    'code': 'CTR-00000${condicion.index}',
    'title': 'Contrato ${condicion.nombre}',
    'status': 'active',
    'temporalCondition': condicion.codigo,
    // ⚠️ **EL INICIO HACE FALTA PARA DISTINGUIR UNA CANCELACIÓN**: un contrato cancelado
    // antes de empezar tiene su fin en el día ANTERIOR a su inicio, y sin las dos fechas no
    // se puede saber que nunca rigió.
    if (inicio != null) 'startsOn': inicio.enTexto,
    if (finEfectivo != null) 'effectiveEndDate': finEfectivo.enTexto,
    'updatedAt': '2026-12-01T00:00:00Z',
  });

  List<String> clavesDe(List<AvisoDeLaFicha> avisos) => [
    for (final a in avisos) a.clave,
  ];

  // =========================================================================
  // 2.5 y (b) · OPERAR SIN CONTRATO VIGENTE
  // =========================================================================
  //
  // Las tres mitades de la decisión (b) del dueño del 2-dic-2026, cada una con su prueba de
  // que **sin ella el aviso mentiría**: hubo contrato · venció o se terminó · el servicio
  // sigue activo.
  group('operar sin contrato vigente', () {
    final primeroDeDiciembre = DiaDeNegocio.deTexto('2026-12-01')!;

    test('un contrato VENCIDO y el servicio activo: lo dice, y con la fecha', () {
      final avisos = deUnServicio(
        i: indicadores(mensual: const [Monto(moneda: 'MXN', menores: 1000)]),
        contratos: contratosDelServicio([
          contrato(
            condicion: CondicionTemporalDeContrato.vencida,
            finEfectivo: primeroDeDiciembre,
          ),
        ]),
      );

      expect(clavesDe(avisos), contains(claveSinContratoVigente));

      // LA FECHA ES PARTE DEL AVISO: «opera sin contrato» sin decir desde cuándo no deja
      // hacer nada con el dato.
      //
      // 🚫 **Y ES EL DÍA SIGUIENTE AL ÚLTIMO CUBIERTO** (H7, ronda del dueño del
      // 10-dic-2026): cubierto hasta el 1-dic, el hueco empieza el **2-dic**. Esta prueba
      // decía `1/dic/2026` y **afirmaba el defecto**: el 1 de diciembre sí había contrato.
      expect(
        avisos.firstWhere((a) => a.clave == claveSinContratoVigente).mensaje,
        allOf(contains('sin contrato vigente desde el'), contains('2/dic/2026')),
      );
    });

    test('🚫 un contrato CANCELADO antes de empezar NO cuenta como «hubo contrato»', () {
      // 🔑 **LA 0071 PODÍA ESTRENAR UN DEFECTO AQUÍ, y esta prueba es lo que lo impide.** Un
      // contrato cancelado queda en estado **terminado** con su fin en el día ANTERIOR a su
      // inicio, así que sin esta mitad el servicio habría empezado a decir «opera sin
      // contrato vigente desde el 31/dic/2026» —la fecha de arranque de un contrato que
      // **nunca rigió**, y encima en el futuro—.
      final avisos = deUnServicio(
        contratos: contratosDelServicio([
          contrato(
            condicion: CondicionTemporalDeContrato.terminada,
            inicio: DiaDeNegocio.deTexto('2026-12-31'),
            finEfectivo: DiaDeNegocio.deTexto('2026-12-30'),
          ),
        ]),
      );

      expect(clavesDe(avisos), isNot(contains(claveSinContratoVigente)));
    });

    test('el hueco empieza AL DÍA SIGUIENTE, y cruza el mes (H7)', () {
      // 🔑 **EL CASO QUE EL DUEÑO MIDIÓ EN PANTALLA**, con el borde que más se equivoca a
      // mano: Sportium, cubierto hasta el **30-nov**, tiene que decir **1/dic** — ni 30/nov,
      // que es un día con papel, ni 31/nov, que no existe.
      final avisos = deUnServicio(
        contratos: contratosDelServicio([
          contrato(
            condicion: CondicionTemporalDeContrato.vencida,
            finEfectivo: DiaDeNegocio.deTexto('2026-11-30'),
          ),
        ]),
      );

      expect(
        avisos.firstWhere((a) => a.clave == claveSinContratoVigente).mensaje,
        allOf(contains('1/dic/2026'), isNot(contains('30/nov'))),
      );
    });

    test('un contrato TERMINADO avisa igual que uno vencido', () {
      // 🔑 **ES LA MITAD QUE EL DUEÑO AÑADIÓ:** terminar el papel no para el servicio, así
      // que operar sin él es el mismo hueco, llegue por vencimiento o por decisión.
      expect(
        clavesDe(
          deUnServicio(
            contratos: contratosDelServicio([
              contrato(
                condicion: CondicionTemporalDeContrato.terminada,
                finEfectivo: primeroDeDiciembre,
              ),
            ]),
          ),
        ),
        contains(claveSinContratoVigente),
      );
    });

    test('con uno VIGENTE no se dice nada, aunque otro haya vencido', () {
      // LA CADENA NORMAL: el viejo venció y el nuevo corre. No hay hueco ninguno.
      expect(
        clavesDe(
          deUnServicio(
            contratos: contratosDelServicio([
              contrato(
                condicion: CondicionTemporalDeContrato.vencida,
                finEfectivo: primeroDeDiciembre,
              ),
              contrato(condicion: CondicionTemporalDeContrato.vigente),
            ]),
          ),
        ),
        isNot(contains(claveSinContratoVigente)),
      );
    });

    test('SIN NINGÚN CONTRATO calla: la decisión 2.3 dice que eso es legítimo', () {
      // 🚫 Sin esta mitad **todo servicio sin papel avisaría**, y el dueño decidió lo
      // contrario: cliente y servicio pueden existir sin contrato, y entonces silencio.
      expect(
        clavesDe(deUnServicio(contratos: contratosDelServicio(const []))),
        isNot(contains(claveSinContratoVigente)),
      );
    });

    test('un BORRADOR no es «hubo contrato», y un PRÓXIMO no apaga el aviso', () {
      // Un borrador no estuvo nunca en vigor: no hay hueco que señalar.
      expect(
        clavesDe(
          deUnServicio(
            contratos: contratosDelServicio([
              contrato(condicion: CondicionTemporalDeContrato.borrador),
            ]),
          ),
        ),
        isNot(contains(claveSinContratoVigente)),
      );

      // Y uno que empieza el mes que viene NO cubre hoy: el servicio está operando sin
      // papel ahora, que es justo lo que el aviso dice.
      expect(
        clavesDe(
          deUnServicio(
            contratos: contratosDelServicio([
              contrato(
                condicion: CondicionTemporalDeContrato.vencida,
                finEfectivo: primeroDeDiciembre,
              ),
              contrato(condicion: CondicionTemporalDeContrato.proxima),
            ]),
          ),
        ),
        contains(claveSinContratoVigente),
      );
    });

    test('en un servicio TERMINADO no se dice: no hay nada que renovar', () {
      expect(
        clavesDe(
          deUnServicio(
            estatus: EstatusDeServicio.terminado,
            temporal: CondicionTemporal.vencida,
            contratos: contratosDelServicio([
              contrato(
                condicion: CondicionTemporalDeContrato.vencida,
                finEfectivo: primeroDeDiciembre,
              ),
            ]),
          ),
        ),
        isNot(contains(claveSinContratoVigente)),
      );
    });

    test('sin poder LEER los contratos no se afirma nada', () {
      // ⚠️ Nulo es «no se pudieron leer». Decir «opera sin contrato» porque una lectura
      // cayó sería inventar, igual que con los indicadores.
      expect(
        clavesDe(deUnServicio(contratos: null)),
        isNot(contains(claveSinContratoVigente)),
      );
    });

    test('sin fecha en ninguno, la frase sale SIN fecha y no se inventa una', () {
      final avisos = deUnServicio(
        contratos: contratosDelServicio([
          contrato(condicion: CondicionTemporalDeContrato.vencida),
        ]),
      );

      // SE NIEGA «vigente desde» Y NO «desde» a secas: la frase dice «desde el cliente»
      // para decir dónde se captura la renovación, y eso tiene que seguir ahí.
      expect(
        avisos.firstWhere((a) => a.clave == claveSinContratoVigente).mensaje,
        allOf(
          contains('opera sin contrato vigente.'),
          isNot(contains('vigente desde')),
        ),
      );
    });

    test('«desde cuándo» es el fin del ÚLTIMO que lo cubrió, no el primero', () {
      // Un servicio puede estar cubierto por varios consecutivos, y el orden de la lista
      // no se promete: se compara por fecha.
      final avisos = deUnServicio(
        contratos: contratosDelServicio([
          contrato(
            condicion: CondicionTemporalDeContrato.vencida,
            finEfectivo: primeroDeDiciembre,
          ),
          contrato(
            condicion: CondicionTemporalDeContrato.terminada,
            finEfectivo: DiaDeNegocio.deTexto('2025-01-31'),
          ),
        ]),
      );

      expect(
        avisos.firstWhere((a) => a.clave == claveSinContratoVigente).mensaje,
        allOf(contains('2/dic/2026'), isNot(contains('2025'))),
      );
    });

    test('puede salir JUNTO al aviso del vencido, y son dos cosas distintas', () {
      // Una habla de la vigencia del SERVICIO y la otra de su PAPEL, y las dos son ciertas
      // a la vez: lo que no puede es que una tape a la otra.
      final claves = clavesDe(
        deUnServicio(
          temporal: CondicionTemporal.vencida,
          i: indicadores(personal: 4),
          contratos: contratosDelServicio([
            contrato(
              condicion: CondicionTemporalDeContrato.vencida,
              finEfectivo: primeroDeDiciembre,
            ),
          ]),
        ),
      );

      expect(claves, containsAll([claveVencidoConPersonal, claveSinContratoVigente]));
    });
  });

  // =========================================================================
  // [D-104] · LO QUE SIGNIFICA DINERO O RIESGO VA EN LA CAJA, NO EN LETRA GRIS
  // =========================================================================
  //
  // 🚫 **Decisión del dueño del 1 y el 2-dic-2026, medida por él en la ronda.** La ficha
  // de «Vencido con gente» decía «**2 de 0 · Hay más gente asignada que plazas
  // contratadas**»: en un servicio vencido **el problema es que venció**, no que sobre
  // gente, y con los avisos nuevos habrían salido **dos cajas ámbar, una de ellas falsa**.
  //
  // 🔑 **La puerta de los tres es una sola: activo, vigente y las dos cifras conocidas**
  // —más plazas > 0, que es la misma regla del par «X de Y»—. Estas pruebas la ejercen por
  // sus dos lados: los casos que SÍ avisan y, sobre todo, **los que tienen que callar**.

  group('[D-104] más gente que plazas', () {
    test('mientras cobra, avisa con las dos cifras y sin acusar a nadie', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          personal: 4,
          plazas: 3,
        ),
      );

      expect(clavesDe(avisos), [claveMasGenteQuePlazas]);
      expect(avisos.single.mensaje, 'Hay 4 personas asignadas y 3 plazas contratadas.');

      // 🚫 **LA FRASE DEL GUARDADO NO SE CUELA AQUÍ** (decisión del dueño del
      // 2-dic-2026). «No se movió a nadie» contesta «¿qué le acaba de pasar a mi gente?»,
      // que es la pregunta de quien **acaba de escribir** una condición —y por eso sigue
      // viva en `AvisoDeCupo.enPantalla`, con su propia prueba—. Esta caja es una lectura
      // del estado de hoy, donde nadie preguntó nada.
      //
      // ⚠️ Se afirma **aparte** de la igualdad de arriba a propósito: la igualdad ya
      // bastaría para atraparlo, pero el día que el texto se afine, quien lo cambie verá
      // en esta línea **por qué** esa frase no puede volver.
      expect(avisos.single.mensaje, isNot(contains('No se movió a nadie')));
    });

    test('el singular concuerda en las dos palabras', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          personal: 2,
          plazas: 1,
        ),
      );

      expect(avisos.single.mensaje, 'Hay 2 personas asignadas y 1 plaza contratada.');
    });

    // 🚫 **EL CASO EXACTO DE LA CAPTURA DEL DUEÑO**: vencido, 2 personas, 0 plazas.
    test('VENCIDO con 2 personas y 0 plazas: sólo el aviso del vencido', () {
      final avisos = deUnServicio(
        temporal: CondicionTemporal.vencida,
        i: indicadores(personal: 2, plazas: 0),
      );

      expect(clavesDe(avisos), [claveVencidoConPersonal]);
      expect(
        avisos.single.mensaje,
        'Servicio vencido con 2 personas asignadas: renuévalo o termínalo.',
      );
    });

    // ⚠️ **Y CON CIFRAS QUE NO CUADRAN, para que la prueba mida la PUERTA y no el empate.**
    // Con «2 y 2» pasaría por casualidad, y seguiría verde el día que alguien quitara la
    // condición de «vigente».
    test('VENCIDO con 4 y 3 tampoco avisa del cupo: lo calla el estado', () {
      final avisos = deUnServicio(
        temporal: CondicionTemporal.vencida,
        i: indicadores(personal: 4, plazas: 3),
      );

      expect(clavesDe(avisos), [claveVencidoConPersonal]);
      expect(clavesDe(avisos), isNot(contains(claveMasGenteQuePlazas)));
    });

    test('«No cobra» CON gente: el aviso de que no cobra, y ninguno de cupo', () {
      final avisos = deUnServicio(i: indicadores(personal: 2, plazas: 0));

      expect(clavesDe(avisos), [claveSinCondicionQueCobre]);
      expect(clavesDe(avisos), isNot(contains(claveMasGenteQuePlazas)));
      expect(clavesDe(avisos), isNot(contains(claveFaltanPlazas)));
    });

    test('«No cobra» SIN gente: igual, y sin inventar un cupo de cero', () {
      final avisos = deUnServicio(i: indicadores(personal: 0, plazas: 0));

      expect(clavesDe(avisos), [claveSinCondicionQueCobre]);
    });

    test('sin el permiso de Personal CALLA: nulo no es un número que comparar', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          plazas: 3,
        ),
      );

      expect(avisos, isEmpty);
    });
  });

  group('[D-104] faltan plazas por cubrir', () {
    test('mientras cobra, dice cuántas faltan', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          personal: 0,
          plazas: 3,
        ),
      );

      expect(clavesDe(avisos), [claveFaltanPlazas]);
      expect(
        avisos.single.mensaje,
        'Hay 3 plazas contratadas y 0 personas asignadas: faltan 3 por cubrir.',
      );
    });

    test('con una sola, el verbo y el número concuerdan', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          personal: 2,
          plazas: 3,
        ),
      );

      expect(
        avisos.single.mensaje,
        'Hay 3 plazas contratadas y 2 personas asignadas: falta 1 por cubrir.',
      );
    });

    test('cubierto exacto no dice nada: 3 de 3 es el caso normal', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          personal: 3,
          plazas: 3,
        ),
      );

      expect(avisos, isEmpty);
    });

    test('VENCIDO con plazas sin cubrir tampoco avisa', () {
      final avisos = deUnServicio(
        temporal: CondicionTemporal.vencida,
        i: indicadores(personal: 1, plazas: 3),
      );

      expect(clavesDe(avisos), [claveVencidoConPersonal]);
    });
  });

  group('[D-104] gente sin turno registrado', () {
    test('con gente asignada y la lista VACÍA, avisa', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          personal: 3,
          plazas: 3,
          turnos: const [],
        ),
      );

      expect(clavesDe(avisos), [claveSinTurnoConGente]);
      expect(
        avisos.single.mensaje,
        'Hay gente asignada y ninguna tiene turno registrado: no se sabe quién '
        'cubre cada horario.',
      );
    });

    test('con turnos puestos no dice nada', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          personal: 3,
          plazas: 3,
          turnos: const ['24 × 24'],
        ),
      );

      expect(avisos, isEmpty);
    });

    // 🚫 **SIN NADIE ASIGNADO NO HAY RIESGO QUE CONTAR**: «nadie tiene turno» con cero
    // personas es cierto y no pide ninguna decisión.
    test('sin gente, la lista vacía no avisa', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          personal: 0,
          plazas: 0,
          turnos: const [],
        ),
      );

      expect(avisos, isEmpty);
    });

    test('sin el permiso de Personal —turnos nulos— calla', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 4500000)],
          plazas: 3,
        ),
      );

      expect(avisos, isEmpty);
    });
  });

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

    test('C7-4 · el contrato que enseña la ficha: vigente, si no próximo, si no el último', () {
      final vencido = contrato(
        condicion: CondicionTemporalDeContrato.vencida,
        finEfectivo: const DiaDeNegocio(2026, 11, 30),
      );
      final terminado = contrato(
        condicion: CondicionTemporalDeContrato.terminada,
        finEfectivo: const DiaDeNegocio(2025, 6, 30),
      );
      final proximo = contrato(
        condicion: CondicionTemporalDeContrato.proxima,
        inicio: const DiaDeNegocio(2027, 1, 1),
      );
      final vigente = contrato(
        condicion: CondicionTemporalDeContrato.vigente,
        finEfectivo: const DiaDeNegocio(2027, 12, 31),
      );
      final borrador = contrato(condicion: CondicionTemporalDeContrato.borrador);

      expect(contratoDeLaFicha([vencido, proximo, vigente]), same(vigente));
      expect(contratoDeLaFicha([vencido, proximo]), same(proximo));
      expect(contratoDeLaFicha([terminado, vencido]), same(vencido));
      // Un borrador no cubre nada: se calla.
      expect(contratoDeLaFicha([borrador]), isNull);

      expect(comoVaElContrato(vigente), 'vigente hasta el 31/dic/2027');
      expect(comoVaElContrato(proximo), 'empieza el 1/ene/2027');
      expect(comoVaElContrato(vencido), 'venció el 30/nov/2026');
    });

    test('C7-4 · el orden es por consecuencia, y lo programado sólo informa', () {
      final avisos = deUnServicio(
        i: indicadores(
          mensual: const [Monto(moneda: 'MXN', menores: 1770000)],
          personal: 4,
          plazas: 3,
          turnos: const [],
          programadas: 1,
          proxima: const DiaDeNegocio(2027, 1, 1),
        ),
        contratos: (
          algunoVigente: false,
          huboAlgunoEnVigor: true,
          sinContratoDesde: const DiaDeNegocio(2026, 12, 1),
        ),
      );

      // Con sólo dos a la vista, el orden decide qué se lee: primero dinero, luego papel.
      expect(clavesDe(avisos), [
        claveMasGenteQuePlazas,
        claveSinContratoVigente,
        claveSinTurnoConGente,
        claveCondicionesProgramadas,
      ]);
      expect([for (final a in avisos) a.tono], [
        TonoDeAviso.cuidado,
        TonoDeAviso.cuidado,
        TonoDeAviso.cuidado,
        TonoDeAviso.info,
      ]);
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
          contratos: null,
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

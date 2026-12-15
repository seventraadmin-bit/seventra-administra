/// **LOS AVISOS DE LA FICHA DE UN SERVICIO**: lo que la pantalla tiene que decir y que
/// hasta ahora no decía.
///
/// Tres avisos, cada uno con su deuda detrás, y los tres nacen de lo mismo: **un estado
/// legítimo que no se distingue en la pantalla de otro completamente distinto.**
///
///  · **Un servicio activo que no cobra nada.** Es legítimo —dar de baja todas sus líneas al
///    renovar, cerrar su condición una por una, o un servicio al que nunca se le puso
///    precio— y hasta ahora **se veía igual** que uno que factura todos los meses.
///  · **Un servicio vencido que todavía tiene gente.** Vencer es **una lectura del
///    calendario**, no un acto: no cierra ninguna asignación y no esconde a nadie del
///    conteo. Esas personas **siguen yendo a trabajar**, y lo que el sistema no sabe es cuál
///    de las dos cosas quiere quien manda: renovarlo o terminarlo.
///  · **Un servicio con condiciones PROGRAMADAS** ([D-82], tercer tercio). Hasta ahora eso
///    sólo se veía **línea por línea**, abriendo cada tarjeta: el encabezado decía un
///    importe sin decir que en once días va a ser otro.
///
/// ## Por qué una función pura y no un trozo de pantalla
///
/// Por lo mismo que el aviso de terminar un cliente: **lo único que hay que poder afirmar es
/// qué se dice y qué NO se dice**, y aquí se afirma sin montar un widget ni pedir nada. Quien
/// pide los datos es la pantalla; qué frase sale con cada combinación se decide aquí.
///
/// ⚠️ **Y UN AVISO PERFECTO QUE NADIE LLAMA PASA LAS DOS SUITES EN VERDE Y NO SALE NUNCA**,
/// que es la lección de [D-88]. Así que esta función tiene pruebas **de función** —las
/// combinaciones— y la pantalla donde vive tiene al menos una **de cableado**: que la ficha
/// de verdad las enseñe.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/contrato.dart';
import '../modelos/servicio.dart';
import 'caja_de_aviso.dart' show TonoDeAviso;

/// Un aviso de la ficha: **qué se dice, y con qué llave se encuentra**.
///
/// La llave existe para que una prueba pueda afirmar **cuál** de los avisos salió sin
/// depender de su redacción, y para que el día que un texto se afine la prueba siga
/// midiendo lo mismo.
class AvisoDeLaFicha {
  const AvisoDeLaFicha({
    required this.clave,
    required this.mensaje,
    this.tono = TonoDeAviso.cuidado,
  });

  /// `sin_condicion_que_cobre`, `vencido_con_personal` o `condiciones_programadas`.
  final String clave;

  final String mensaje;

  /// Ámbar si pide una decisión; azul si sólo informa.
  final TonoDeAviso tono;
}

/// Cuántos avisos se ven de entrada; el resto queda detrás de «Ver todo» (C7-4, pantallas
/// aprobadas el 15-dic-2026).
const avisosALaVista = 2;

/// **El orden de los avisos es fijo y va por consecuencia** (C7-4): primero lo que impide
/// operar bien, luego lo que cuesta dinero, luego el papel y al final lo interno. Con sólo
/// dos a la vista, el orden decide qué se lee.
const _ordenPorConsecuencia = [
  // Impide operar.
  claveVencidoConPersonal,
  // Cuesta dinero.
  claveSinCondicionQueCobre,
  claveMasGenteQuePlazas,
  claveFaltanPlazas,
  // Falta el papel.
  claveSinContratoVigente,
  // Interno.
  claveSinTurnoConGente,
  claveCondicionesProgramadas,
];

/// La llave del aviso de un servicio activo que **no cobra nada**.
const claveSinCondicionQueCobre = 'sin_condicion_que_cobre';

/// La llave del aviso de un servicio **vencido**.
const claveVencidoConPersonal = 'vencido_con_personal';

/// La llave del aviso de las **condiciones programadas** ([D-82], tercer tercio).
const claveCondicionesProgramadas = 'condiciones_programadas';

/// La llave del aviso de **más gente que plazas** ([D-104]).
const claveMasGenteQuePlazas = 'mas_gente_que_plazas';

/// La llave del aviso de **plazas sin cubrir** ([D-104]).
const claveFaltanPlazas = 'faltan_plazas';

/// La llave del aviso de **gente trabajando sin turno registrado** ([D-104]).
const claveSinTurnoConGente = 'sin_turno_con_gente';

/// La llave del aviso de **operar sin contrato vigente** (decisiones **2.5** y **(b)** del
/// dueño, 2-dic-2026).
const claveSinContratoVigente = 'sin_contrato_vigente';

/// **Lo que la ficha sabe de los CONTRATOS de este servicio**, ya destilado.
///
/// 🔑 **Se destila fuera de la función de avisos a propósito:** la lista de contratos es una
/// lectura más —`GET /contracts?serviceId=…`— y la pregunta «¿opera sin papel?» tiene que
/// poder probarse sin montar contratos de mentira. Lo calcula [contratosDelServicio].
typedef ContratosDelServicio = ({
  /// ¿Hay **uno vigente hoy**? Entonces no hay nada que decir.
  bool algunoVigente,

  /// ¿Hubo **alguno en vigor** alguna vez —vencido o terminado—? Es la mitad **«hubo
  /// contrato»** de la decisión (b): sin ella, **todo servicio sin papel avisaría**, y el
  /// dueño decidió lo contrario en 2.3 —cliente y servicio pueden existir sin contrato, y
  /// entonces **silencio**—.
  bool huboAlgunoEnVigor,

  /// **Desde cuándo opera sin papel**: el **día siguiente** al último día que cubrió el
  /// último contrato.
  ///
  /// 🚫 **NO ES EL ÚLTIMO DÍA CUBIERTO, y la diferencia la midió el dueño en pantalla** —H7
  /// de la ronda del 10-dic-2026—: Sportium, cubierto hasta el 30-nov, decía «opera sin
  /// contrato vigente desde el 30/nov», y **el 30 de noviembre sí tenía contrato**. El hueco
  /// empieza el 1-dic. Un día de diferencia que invita a buscar el papel en el mes
  /// equivocado.
  ///
  /// ⚠️ Nulo si ninguno tenía fecha, y entonces la frase sale **sin fecha** en vez de
  /// inventar una.
  DiaDeNegocio? sinContratoDesde,
});

/// **Destila los contratos de un servicio** en lo que la ficha necesita.
///
/// 🚫 **UN BORRADOR NO ES UN CONTRATO, y uno PRÓXIMO tampoco apaga el aviso.** Un borrador no
/// estuvo nunca en vigor —así que no cuenta como «hubo contrato»— y uno que empieza el mes que
/// viene **no cubre hoy**: el servicio **está operando** sin papel ahora, que es justo lo que
/// el aviso dice. Apagarlo por una captura futura escondería el hueco que el dueño quiere ver.
ContratosDelServicio contratosDelServicio(List<Contrato> contratos) {
  var algunoVigente = false;
  var huboAlgunoEnVigor = false;
  DiaDeNegocio? desde;

  for (final c in contratos) {
    // 🚫 **NO SE MIRAN DOS EJES.** `condicionTemporal` ya trae `terminated` como un valor
    // suyo, así que aquí no hace falta cruzarla con el estatus — que es la trampa que la
    // insignia de un servicio tuvo que resolver.
    switch (c.condicionTemporal) {
      case CondicionTemporalDeContrato.vigente:
        algunoVigente = true;
      case CondicionTemporalDeContrato.vencida:
      case CondicionTemporalDeContrato.terminada:
        // 🚫 **UN CONTRATO CANCELADO ANTES DE EMPEZAR NO ES «HUBO CONTRATO»**, y sin esto la
        // cancelación de la 0071 habría estrenado un defecto: su fin efectivo es el día
        // ANTERIOR a su inicio, así que el servicio habría empezado a decir «opera sin
        // contrato vigente desde el …» **con la fecha de arranque de un contrato que nunca
        // rigió** — y en el futuro, además.
        //
        // ⚠️ **Se mide con sus dos fechas y no con el estatus**: «cancelado» no es un estado
        // propio —el contrato queda `terminado`—, y la única señal de que no rigió ni un día
        // es que su fin caiga antes de su inicio.
        if (c.finEfectivo case final fin? when c.inicio != null) {
          if (fin.diasDesde(c.inicio!) < 0) break;
        }

        huboAlgunoEnVigor = true;

        // EL MÁS RECIENTE MANDA: un servicio pudo estar cubierto por varios consecutivos, y
        // el hueco empieza al día siguiente del final del último que lo cubrió.
        if (c.finEfectivo case final fin?) {
          final hueco = fin.masDias(1);

          if (desde == null || hueco.diasDesde(desde) > 0) desde = hueco;
        }
      case CondicionTemporalDeContrato.borrador:
      case CondicionTemporalDeContrato.proxima:
      // 🚫 SIN COMODÍN: un miembro nuevo de la enumeración tiene que romper aquí, no caer
      // en una rama que lo ignore en silencio.
      case null:
        break;
    }
  }

  return (
    algunoVigente: algunoVigente,
    huboAlgunoEnVigor: huboAlgunoEnVigor,
    sinContratoDesde: desde,
  );
}

/// **Los avisos de esta ficha, en el orden en que se leen.** Vacía si no hay nada que decir.
///
/// ## 🚫 NINGUNA DE LAS DOS DECISIONES MIRA EL RELOJ DEL NAVEGADOR
///
/// Las dos salen de [condicionTemporal], que la calcula el motor con **el día del negocio**.
/// Derivarlas aquí comparando fechas contra la hora del navegador haría que de las 18:00 a
/// las 23:59 de la Ciudad de México un servicio que vence mañana ya se diera por vencido —y
/// el aviso invitaría a renovar algo que todavía corre—.
///
/// ## El aviso de que no cobra nada: **las DOS cifras de dinero**
///
/// Sale sólo si el importe mensual **y** lo que está por cerrar están los **dos** vacíos.
/// ⚠️ **Una línea retirada que todavía cobra NO es «no cobra»**: su importe vive en lo que
/// está por cerrar y no en el mensual, así que mirar sólo el primero pondría el aviso en un
/// servicio que **sí factura este mes** — y un aviso que sale cuando no toca enseña a
/// ignorarlos todos.
///
/// 🔑 **Y SÓLO EN UN SERVICIO VIGENTE, que es la trampa de esta pareja.** Un servicio
/// **vencido** no tiene ninguna condición vigente **por fuerza** —el motor no admite una
/// condición que termine después de su servicio—, así que sin esta condición el aviso saldría
/// en **todos** los vencidos, repitiendo con otras palabras lo que el otro aviso ya dice, y
/// señalando como problema la consecuencia en lugar de la causa. Lo mismo en uno que no ha
/// empezado.
///
/// ## El aviso del vencido: **tres casos, y el tercero no es un detalle**
///
/// | Lo que llega | Qué se dice |
/// |---|---|
/// | **cero personas** | **nada**: la etiqueta «Vencido» ya lo dice, y un aviso sin nadie a quien mover no pide ninguna decisión |
/// | **N personas** | «Servicio vencido con N personas asignadas: renuévalo o termínalo» |
/// | **no se puede decir cuánta gente** | «Servicio vencido: renuévalo o termínalo», **sin número** |
///
/// 🔑 **El tercero sigue saliendo sin el permiso de Personal**, porque «este servicio está
/// vencido» es información **comercial**; lo que desaparece es **el número**, que es de
/// Personal. Esconder el aviso entero ataría una decisión comercial a un permiso que no es
/// suyo.
///
/// [indicadores] **nulo** significa que no se pudieron leer, y entonces **no se afirma nada
/// sobre el dinero**: decir «no cobra nada» con los indicadores caídos sería inventar.
///
/// ## El aviso de operar **sin contrato vigente** (decisiones 2.5 y (b))
///
/// 🔑 **Un contrato vencido sin renovar NO detiene el servicio** —decisión del dueño del
/// 2-dic-2026—, y ahí está el problema que este aviso resuelve: el servicio sigue operando,
/// sigue cobrando y sigue teniendo gente, y **nada en la pantalla decía que el papel se
/// acabó**. Es el caso **Sportium**: venció el 1-dic-2026 y nadie sabe qué pasa en enero.
///
/// Las tres mitades de la decisión **(b)**, y ninguna sobra:
///
/// | | Por qué |
/// |---|---|
/// | **hubo contrato** | sin ella, un servicio que nunca tuvo papel avisaría — y 2.3 dice que eso es legítimo y va en **silencio** |
/// | **venció o se terminó** | un contrato **terminado** avisa igual que uno vencido: en los dos casos se opera sin papel |
/// | **el servicio sigue activo** | en uno terminado no hay nada que renovar, y el aviso mandaría a decidir sobre algo que paró |
///
/// ⚠️ **[contratos] nulo = no se pudieron leer**, y entonces **no se afirma nada**: decir
/// «opera sin contrato» porque una lectura falló sería inventar, igual que con los
/// indicadores.
List<AvisoDeLaFicha> avisosDeLaFichaDelServicio({
  required EstatusDeServicio? estatus,
  required CondicionTemporal? condicionTemporal,
  required IndicadoresDeServicio? indicadores,
  required ContratosDelServicio? contratos,
}) {
  final avisos = <AvisoDeLaFicha>[];

  final vigente = condicionTemporal == CondicionTemporal.vigente;
  final vencido = condicionTemporal == CondicionTemporal.vencida;

  // ⚠️ **SÓLO CON LOS INDICADORES EN LA MANO.** Sin ellos no se sabe si cobra, y el
  // silencio es la única respuesta honesta.
  if (estatus == EstatusDeServicio.activo &&
      vigente &&
      indicadores != null &&
      indicadores.importeMensual.isEmpty &&
      indicadores.porCerrar.isEmpty) {
    avisos.add(
      const AvisoDeLaFicha(
        clave: claveSinCondicionQueCobre,
        // QUÉ PASA Y QUÉ HACER, en ese orden. Y **no es un error**: es un estado que
        // alguien eligió, así que la frase no regaña, informa.
        mensaje:
            'Este servicio está activo y no tiene ninguna condición que cobre. '
            'Ponle una condición a alguna línea, o déjalo así a propósito.',
      ),
    );
  }

  if (vencido) {
    // EL CONTEO MANDA SOBRE LA FRASE, y el cero calla. Nulo no es cero: nulo habla sin
    // número.
    final personas = indicadores?.personalAsignado;

    if (personas == null) {
      avisos.add(
        const AvisoDeLaFicha(
          clave: claveVencidoConPersonal,
          mensaje: 'Servicio vencido: renuévalo o termínalo.',
        ),
      );
    } else if (personas > 0) {
      avisos.add(
        AvisoDeLaFicha(
          clave: claveVencidoConPersonal,
          // ⚠️ **EL SINGULAR CONCUERDA EN LAS DOS PALABRAS.** «1 persona asignadas» se le
          // nota a cualquiera que lea la pantalla, y es el mismo borde que ya costó una
          // ronda en la antigüedad del servicio: «1 meses».
          mensaje: personas == 1
              ? 'Servicio vencido con 1 persona asignada: renuévalo o termínalo.'
              : 'Servicio vencido con $personas personas asignadas: '
                    'renuévalo o termínalo.',
        ),
      );
    }
  }

  // ===================================================================
  // OPERAR SIN CONTRATO VIGENTE (decisiones 2.5 y (b), 2-dic-2026)
  // ===================================================================
  //
  // ⚠️ **PUEDE SALIR JUNTO AL AVISO DEL VENCIDO, y las dos frases son ciertas y distintas:**
  // una habla de **la vigencia del servicio** y la otra de **su papel**, y un servicio puede
  // tener la suya corriendo con el contrato caído. Lo que no puede es que una tape a la otra.
  if (estatus == EstatusDeServicio.activo &&
      contratos != null &&
      contratos.huboAlgunoEnVigor &&
      !contratos.algunoVigente) {
    final desde = contratos.sinContratoDesde;

    avisos.add(
      AvisoDeLaFicha(
        clave: claveSinContratoVigente,
        // QUÉ PASA, DESDE CUÁNDO Y QUÉ HACER. Y **no regaña**: operar sin contrato firmado
        // es una situación real de esta casa, no un error de captura.
        mensaje: desde == null
            ? 'Este servicio opera sin contrato vigente. Captura su renovación desde el '
                  'cliente, o déjalo así a propósito.'
            : 'Este servicio opera sin contrato vigente desde el '
                  '${fechaDeNegocioCorta(desde)}. Captura su renovación desde el cliente, '
                  'o déjalo así a propósito.',
      ),
    );
  }

  // ===================================================================
  // LO QUE ESTÁ PROGRAMADO ([D-82], tercer tercio)
  // ===================================================================
  //
  // 🚫 **EL NÚMERO Y LA FECHA LOS MANDA EL SERVIDOR, Y AQUÍ NO SE DERIVA NADA.** Las
  // condiciones de una línea se leen por **una ruta por línea**, así que contarlas aquí
  // costaba una petición por línea al abrir la ficha — y la frontera «empieza después de
  // hoy» habría que compararla contra el reloj del navegador, que de las 18:00 a las 23:59
  // de la Ciudad de México ya está en el día siguiente. Decisión del dueño, 30-nov-2026.
  //
  // ⚠️ **Y SALE EN CUALQUIER ESTADO DEL SERVICIO, a propósito:** que haya un cambio de
  // precio programado es un hecho del calendario, y en un servicio **vencido** es
  // justamente lo que hay que saber antes de decidir si se renueva.
  final programadas = indicadores?.condicionesProgramadas;

  if (programadas != null && programadas > 0) {
    // EL SINGULAR CONCUERDA EN LAS DOS PALABRAS, igual que en el aviso del vencido.
    final cuantas = programadas == 1
        ? 'Hay 1 condición programada'
        : 'Hay $programadas condiciones programadas';

    // LA FECHA ES PARTE DEL AVISO CUANDO LA HAY: «hay dos programadas» sin decir cuándo
    // entra la primera no deja hacer nada con el dato.
    //
    // ⚠️ Y se admite que falte, porque son dos campos y no uno: un servidor que mandara el
    // conteo sin la fecha dejaría esta frase a medias, y a medias sigue siendo cierta.
    final cuando = indicadores?.proximaProgramada;

    avisos.add(
      AvisoDeLaFicha(
        clave: claveCondicionesProgramadas,
        tono: TonoDeAviso.info,
        mensaje: cuando == null
            ? '$cuantas en este servicio.'
            : '$cuantas en este servicio; la próxima entra el '
                  '${fechaDeNegocioCorta(cuando)}.',
      ),
    );
  }

  // ===================================================================
  // LO QUE SIGNIFICA DINERO O RIESGO VA EN LA CAJA, NO EN LETRA GRIS ([D-104])
  // ===================================================================
  //
  // 🚫 **DECISIÓN DEL DUEÑO DEL 1-dic-2026, y la midió él en pantalla:** «4 de 3 · Hay
  // más gente asignada que plazas contratadas» **pasaba desapercibido**. La misma ficha
  // ya tenía los dos canales —la caja ámbar con borde e ícono, y la nota gris bajo la
  // cifra— y el mensaje que significa dinero estaba en el callado.
  //
  // 🔑 **LOS TRES COMPARTEN UNA SOLA PUERTA: activo, vigente y las dos cifras conocidas.**
  //
  //  · **activo y vigente**, o sea **mientras cobra**. En un servicio vencido el problema
  //    es que venció —lo dice su aviso—, y añadir que sobra o falta gente pondría **dos
  //    cajas ámbar, una de ellas falsa**;
  //  · **las dos cifras**, porque sin el permiso de Personal la X llega **nula** y nulo no
  //    es cero: no se marca lo que no se pudo comparar;
  //  · **y plazas > 0**, que es la misma regla del par «X de Y» del encabezado. Sin plazas
  //    contratadas no hay nada que sobre ni que falte.
  final mientrasCobra = estatus == EstatusDeServicio.activo && vigente;

  if (mientrasCobra && indicadores != null) {
    if (indicadores.cupoRebasado) {
      final gente = indicadores.personalAsignado!;
      final plazas = indicadores.plazasContratadas!;

      avisos.add(
        AvisoDeLaFicha(
          clave: claveMasGenteQuePlazas,
          // LA MISMA REDACCIÓN QUE LA CAJA DE LA TARJETA DE LA LÍNEA, y el singular
          // concuerda en las dos palabras, igual que en el aviso del vencido.
          //
          // 🚫 **AQUÍ NO VA «No se movió a nadie», decisión del dueño del 2-dic-2026.**
          // Esa frase es la del **guardado** —`AvisoDeCupo.enPantalla`, la respuesta a
          // escribir una condición— y ahí sí dice algo: contesta la pregunta «¿qué le
          // acaba de pasar a mi gente?». Esta caja no es la respuesta a un acto: es **una
          // lectura del estado de hoy**, y en una lectura nadie acaba de mover nada, así
          // que la frase niega algo que nadie estaba suponiendo. Un aviso que contesta una
          // pregunta que no se hizo gasta la atención que el aviso necesita.
          mensaje:
              'Hay $gente ${gente == 1 ? 'persona asignada' : 'personas asignadas'} y '
              '$plazas ${plazas == 1 ? 'plaza contratada' : 'plazas contratadas'}.',
        ),
      );
    }

    if (indicadores.faltanPlazas) {
      final gente = indicadores.personalAsignado!;
      final plazas = indicadores.plazasContratadas!;
      final faltan = plazas - gente;

      avisos.add(
        AvisoDeLaFicha(
          clave: claveFaltanPlazas,
          mensaje:
              'Hay $plazas ${plazas == 1 ? 'plaza contratada' : 'plazas contratadas'} y '
              '$gente ${gente == 1 ? 'persona asignada' : 'personas asignadas'}: '
              'falta${faltan == 1 ? '' : 'n'} $faltan por cubrir.',
        ),
      );
    }

    // ⚠️ **GENTE TRABAJANDO SIN TURNO REGISTRADO.** La lista de turnos **vacía** con
    // gente asignada significa que nadie tiene turno puesto —el turno de una asignación
    // es opcional—, y eso es riesgo operativo: no se sabe quién cubre qué.
    //
    // 🚫 **Y SIN EL PERMISO DE PERSONAL CALLA**, como todo lo demás de esta puerta: la
    // lista llega **nula** y nulo no es vacía.
    if ((indicadores.personalAsignado ?? 0) > 0 && indicadores.turnos?.isEmpty == true) {
      avisos.add(
        const AvisoDeLaFicha(
          clave: claveSinTurnoConGente,
          mensaje:
              'Hay gente asignada y ninguna tiene turno registrado: no se sabe quién '
              'cubre cada horario.',
        ),
      );
    }
  }

  return avisos..sort(
    (a, b) => _ordenPorConsecuencia
        .indexOf(a.clave)
        .compareTo(_ordenPorConsecuencia.indexOf(b.clave)),
  );
}

/// **El contrato que la ficha enseña**: el vigente; si no hay, el que viene; si tampoco, el
/// último que hubo. Nulo si este servicio nunca tuvo uno (un borrador todavía no cuenta).
Contrato? contratoDeLaFicha(List<Contrato> contratos) {
  Contrato? mejor(
    Set<CondicionTemporalDeContrato> cuales,
    DiaDeNegocio? Function(Contrato) fecha, {
    required bool laMasLejana,
  }) {
    Contrato? elegido;

    for (final c in contratos) {
      if (!cuales.contains(c.condicionTemporal)) continue;

      final suya = fecha(c);
      final ganadora = elegido == null ? null : fecha(elegido);

      if (elegido == null ||
          (suya != null &&
              (ganadora == null ||
                  (laMasLejana
                      ? suya.diasDesde(ganadora) > 0
                      : suya.diasDesde(ganadora) < 0)))) {
        elegido = c;
      }
    }

    return elegido;
  }

  return mejor(
        {CondicionTemporalDeContrato.vigente},
        (c) => c.inicio,
        laMasLejana: true,
      ) ??
      mejor(
        {CondicionTemporalDeContrato.proxima},
        (c) => c.inicio,
        laMasLejana: false,
      ) ??
      mejor(
        {CondicionTemporalDeContrato.vencida, CondicionTemporalDeContrato.terminada},
        (c) => c.finEfectivo,
        laMasLejana: true,
      );
}

/// Cómo va ese contrato: «vigente hasta el 31/dic/2027», «venció el 30/nov/2026»…
String comoVaElContrato(Contrato c) {
  final fin = c.finEfectivo == null ? null : fechaDeNegocioCorta(c.finEfectivo!);
  final inicio = c.inicio == null ? null : fechaDeNegocioCorta(c.inicio!);

  return switch (c.condicionTemporal) {
    CondicionTemporalDeContrato.vigente =>
      fin == null ? 'vigente, sin fecha de término' : 'vigente hasta el $fin',
    CondicionTemporalDeContrato.proxima =>
      inicio == null ? 'todavía no empieza' : 'empieza el $inicio',
    CondicionTemporalDeContrato.vencida => fin == null ? 'vencido' : 'venció el $fin',
    CondicionTemporalDeContrato.terminada =>
      fin == null ? 'terminado' : 'terminó el $fin',
    CondicionTemporalDeContrato.borrador => 'en borrador',
    null => 'sin vigencia conocida',
  };
}

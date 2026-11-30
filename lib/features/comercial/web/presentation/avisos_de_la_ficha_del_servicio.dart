/// **LOS AVISOS DE LA FICHA DE UN SERVICIO**: lo que la pantalla tiene que decir y que
/// hasta ahora no decía.
///
/// Dos avisos, cada uno con su deuda detrás, y los dos nacen de lo mismo: **un estado
/// legítimo que no se distingue en la pantalla de otro completamente distinto.**
///
///  · **Un servicio activo que no cobra nada.** Es legítimo —dar de baja todas sus líneas al
///    renovar, cerrar su condición una por una, o un servicio al que nunca se le puso
///    precio— y hasta ahora **se veía igual** que uno que factura todos los meses.
///  · **Un servicio vencido que todavía tiene gente.** Vencer es **una lectura del
///    calendario**, no un acto: no cierra ninguna asignación y no esconde a nadie del
///    conteo. Esas personas **siguen yendo a trabajar**, y lo que el sistema no sabe es cuál
///    de las dos cosas quiere quien manda: renovarlo o terminarlo.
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

import '../modelos/servicio.dart';

/// Un aviso de la ficha: **qué se dice, y con qué llave se encuentra**.
///
/// La llave existe para que una prueba pueda afirmar **cuál** de los avisos salió sin
/// depender de su redacción, y para que el día que un texto se afine la prueba siga
/// midiendo lo mismo.
class AvisoDeLaFicha {
  const AvisoDeLaFicha({required this.clave, required this.mensaje});

  /// `sin_condicion_que_cobre` o `vencido_con_personal`.
  final String clave;

  final String mensaje;
}

/// La llave del aviso de un servicio activo que **no cobra nada**.
const claveSinCondicionQueCobre = 'sin_condicion_que_cobre';

/// La llave del aviso de un servicio **vencido**.
const claveVencidoConPersonal = 'vencido_con_personal';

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
List<AvisoDeLaFicha> avisosDeLaFichaDelServicio({
  required EstatusDeServicio? estatus,
  required CondicionTemporal? condicionTemporal,
  required IndicadoresDeServicio? indicadores,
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

  return avisos;
}

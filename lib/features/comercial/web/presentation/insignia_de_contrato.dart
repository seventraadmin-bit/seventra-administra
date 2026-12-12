/// Cómo se dice **el eje temporal de un CONTRATO** en una insignia.
///
/// ## POR QUÉ ES OTRO ARCHIVO Y NO UNA RAMA DE `insignia_temporal.dart`
///
/// Porque la regla de un **servicio** mira su término y un umbral de 30 días, y la de un
/// **contrato** mira su fin **efectivo**, **tres** escalones de aviso y **con qué contrato
/// sigue**. Mezclarlas en una función daría un cuerpo con dos juegos de condiciones donde
/// un cambio de la primera se filtra a la segunda. Lo que sí se comparte —y por eso se
/// importa— es [InsigniaTemporal]: una insignia pintada de dos formas distintas serían dos
/// insignias.
///
/// ## LA REGLA
///
/// | Condición temporal | ¿tiene sucesor? | Qué dice |
/// |---|---|---|
/// | borrador | — | **nada**: su estatus ya dice «Borrador», y un borrador no tiene vigencia que leer |
/// | próxima | — | «**Próximo**» |
/// | vigente | no, y vence dentro del primer escalón | «**Vence en 12 días**» · «Vence en 1 día» · «**Vence hoy**» |
/// | vigente | no, y falta más o no tiene fin | «**Vigente**» |
/// | vigente | **sí** | «**Renovado por CTR-000123 · vigente hasta el 31/oct/2026**» |
/// | vencida | no | «**Vencido**» |
/// | vencida | **sí** | «**Vencido · Renovado por CTR-000123**» |
/// | terminada | — | «**Terminó el 30/sep/2026**» |
///
/// 🔑 **EL SUCESOR APAGA LA CUENTA ATRÁS, y es la mitad que importa:** un contrato ya
/// renovado que vence en doce días **no tiene nada que hacer**, así que decirle «Vence en
/// 12 días» mandaría a alguien a renovar algo que ya está renovado. Es la regla que el
/// dueño pidió desde el principio —*deja de decirlo cuando el contrato se renueva o se
/// termina*— y aquí es una sola condición, no un filtro aparte.
///
/// ⚠️ **Y UN SUCESOR EN BORRADOR NO ES UN SUCESOR.** Esa decisión no vive aquí: el folio
/// **no viaja** mientras la renovación está capturada y sin activar, así que este archivo
/// recibe un nulo y dice «Vence en N días», que es lo correcto —nadie firmó nada todavía—.
///
/// 🚫 **NO SE «ARREGLA» EL DATO.** La condición temporal llega tal cual y sigue siendo
/// cierta; lo que cambia es **qué se enseña**. Normalizarla en el modelo mezclaría los dos
/// ejes, y entonces el día que haga falta saber si un renovado había vencido o no, ya no
/// se podría. Es la misma decisión del 11 de noviembre de 2026 que gobierna la insignia de
/// un servicio.
///
/// ## El umbral NO se escribe aquí
///
/// Son los **60 días del primer escalón de la campana**, leídos de
/// [primerEscalonDeAvisoEnDias]. Escribir un 60 en este archivo lo convertiría en la
/// segunda definición de un número que ya tiene dueño, y la insignia acabaría contando
/// distinto que la campana.
library;

import '../../../../core/avisos/escalones_de_aviso.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/contrato.dart' show CondicionTemporalDeContrato;
import 'insignia_temporal.dart';

// EL `enum` VIVE EN EL MODELO Y SE IMPORTA: su código viaja en la respuesta, así que su
// único sitio es donde se lee esa respuesta. Una pantalla no define el vocabulario del
// servidor.
export '../modelos/contrato.dart' show CondicionTemporalDeContrato;

/// Qué insignia temporal le toca a un contrato, o **nulo si no hay nada que decir**.
///
/// [finEfectivo] es el fin **efectivo** y no el pactado: ya lleva dentro los convenios y
/// la terminación, y desde la migración que lo movió a la base **no se puede recalcular
/// aquí**. En un contrato terminado, ese fin **es** el día en que terminó.
///
/// [folioDelSucesor] es el folio del contrato que renueva a éste, o nulo.
///
/// [hoy] se recibe y **no se lee del reloj**: con el día de negocio tomado aquí dentro,
/// una prueba de pantalla diría cosas distintas según el día en que se corra.
/// ⚠️ **[terminacionPendiente] es la fecha en que un contrato YA TERMINADO va a dejar de
/// regir, cuando todavía no ha llegado** —`Contrato.terminacionPendiente(hoy)`—, y **manda
/// sobre todo lo demás**.
///
/// 🚫 **Decisión del dueño del 10-dic-2026, y paró lo que yo había dejado:** con una
/// terminación futura el contrato sigue **vigente** para la cobertura, así que esto decía
/// «**Vence en 16 días**» — y «**vence» se lee como «hay que renovar o avisar**», cuando la
/// decisión ya está tomada y nadie va a renovar nada. Ahora dice «**Termina el …**».
/// ⚠️ **[canceladoAntesDeEmpezar] manda sobre todo lo demás**, y es
/// `Contrato.canceladoAntesDeEmpezar`: un contrato cancelado **nunca rigió**, así que no
/// «terminó» ni «vence» ni «termina» — y decir «Terminó el 30/dic/2026» sonaría a que operó.
///
/// 🔑 **Y DESDE C7-1 ESE CASO NO DEVUELVE INSIGNIA: devuelve NULO.** El 10-dic esto decía
/// «Cancelado antes de empezar», y al verlo en pantalla el dueño decidió (**11-dic-2026**,
/// H16 y H17) que **el estatus de al lado dijera «Cancelado»** y que el renglón de vigencia
/// dijera «no rigió ningún día». Con las tres cosas puestas, la insignia era **la tercera
/// copia del mismo hecho** — justo el defecto que él señaló en H15, en otro sitio. Así que
/// la frase se fue al estatus, que es donde un estatus se lee, y aquí sólo queda **callar**.
///
/// 🚫 **Y SEGUIR CALLANDO ES LA FUNCIÓN DEL PARÁMETRO**, no un resto: sin él, un cancelado
/// caería en el `switch` con condición `terminated` y la insignia diría «**Terminó el
/// 30/dic/2026**» al lado de un estatus que dice «Cancelado». Los dos parámetros son
/// **obligatorios** para que una pantalla nueva que los olvide **no compile**.
InsigniaTemporal? insigniaDeContrato({
  required CondicionTemporalDeContrato condicion,
  required DiaDeNegocio? finEfectivo,
  required String? folioDelSucesor,
  required DiaDeNegocio hoy,
  required DiaDeNegocio? terminacionPendiente,
  required bool canceladoAntesDeEmpezar,
}) => canceladoAntesDeEmpezar
    ? null
    : terminacionPendiente != null
    ? _terminacionDeclarada(terminacionPendiente, hoy)
    : switch (condicion) {
  // UN BORRADOR NO TIENE VIGENCIA QUE LEER, y su estatus ya se enseña al lado. Inventar
  // un texto genérico aquí no añadiría nada —es la misma decisión que un servicio
  // terminado sin fecha—.
  CondicionTemporalDeContrato.borrador => null,

  CondicionTemporalDeContrato.proxima => const InsigniaTemporal(
    etiqueta: 'Próximo',
    tono: RisegStatusTone.info,
  ),

  CondicionTemporalDeContrato.vigente => _vigente(
    finEfectivo: finEfectivo,
    folioDelSucesor: folioDelSucesor,
    hoy: hoy,
  ),

  CondicionTemporalDeContrato.vencida => _vencida(folioDelSucesor),

  // EL FIN EFECTIVO DE UN TERMINADO ES EL DÍA EN QUE TERMINÓ. Un terminado sin ese día no
  // puede existir —terminar lo exige—, así que aquí un nulo sería una contradicción entre
  // dos datos de la misma respuesta: se calla, no se inventa.
  CondicionTemporalDeContrato.terminada => finEfectivo == null
      ? null
      : InsigniaTemporal(
          etiqueta: 'Terminó el ${fechaDeNegocioCorta(finEfectivo)}',
          tono: RisegStatusTone.neutral,
        ),
};

/// **UN CONTRATO QUE YA TIENE SU TERMINACIÓN DECIDIDA Y TODAVÍA NO LLEGA.**
///
/// 🔑 **«Termina» y no «Vence», y es toda la diferencia:** vencer es que se acabe el plazo
/// —toca renovar o avisar—; terminar es que alguien ya lo decidió. Y el tono es **neutral**,
/// no ámbar: no hay nada que decidir.
///
/// ⚠️ **El día mismo dice «Termina hoy»**, porque ese día todavía rige; «Terminado» llega al
/// día siguiente, y entonces esta función ya no se llama.
InsigniaTemporal _terminacionDeclarada(DiaDeNegocio cuando, DiaDeNegocio hoy) =>
    InsigniaTemporal(
      etiqueta: cuando.diasDesde(hoy) == 0
          ? 'Termina hoy'
          : 'Termina el ${fechaDeNegocioCorta(cuando)}',
      tono: RisegStatusTone.neutral,
    );

InsigniaTemporal _vigente({
  required DiaDeNegocio? finEfectivo,
  required String? folioDelSucesor,
  required DiaDeNegocio hoy,
}) {
  // YA RENOVADO: con qué sigue desplaza cuánto le falta. Ver la cabecera.
  if (folioDelSucesor != null) {
    return InsigniaTemporal(
      etiqueta: finEfectivo == null
          ? 'Renovado por $folioDelSucesor'
          : 'Renovado por $folioDelSucesor · vigente hasta el '
                '${fechaDeNegocioCorta(finEfectivo)}',
      tono: RisegStatusTone.info,
    );
  }

  if (finEfectivo != null) {
    final faltan = finEfectivo.diasDesde(hoy);

    // ⚠️ `faltan` NEGATIVO NO SE CUENTA AQUÍ. Que esté vigente y su fin haya pasado es una
    // contradicción de la respuesta, no un caso: la condición temporal manda y se dice
    // «Vigente». Normalizarla sería arreglarle el dato al servidor.
    if (faltan >= 0 && faltan <= primerEscalonDeAvisoEnDias) {
      return InsigniaTemporal(
        etiqueta: switch (faltan) {
          0 => 'Vence hoy',
          1 => 'Vence en 1 día',
          _ => 'Vence en $faltan días',
        },
        tono: RisegStatusTone.warning,
      );
    }
  }

  return const InsigniaTemporal(
    etiqueta: 'Vigente',
    tono: RisegStatusTone.success,
  );
}

InsigniaTemporal _vencida(String? folioDelSucesor) => folioDelSucesor == null
    // SIN SUCESOR HAY ALGO QUE HACER, y por eso es `warning` y no neutro: un contrato
    // vencido y sin renovar es trabajo pendiente.
    ? const InsigniaTemporal(
        etiqueta: 'Vencido',
        tono: RisegStatusTone.warning,
      )
    // CON SUCESOR NO HAY NADA QUE HACER: es historia, y la historia va en tono neutro.
    : InsigniaTemporal(
        etiqueta: 'Vencido · Renovado por $folioDelSucesor',
        tono: RisegStatusTone.neutral,
      );

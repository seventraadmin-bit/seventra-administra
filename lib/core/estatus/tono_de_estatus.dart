/// **EL ÚNICO SITIO DONDE UN ESTATUS DECIDE DE QUÉ COLOR SE PINTA.**
///
/// ## Qué problema resuelve
///
/// El dueño lo encontró en pantalla el **26-nov-2026**: «Terminado» salía **rojo en la
/// Auditoría y gris en la insignia de la ficha del cliente». Al medirlo no eran dos sitios,
/// eran **seis** —la Auditoría, la insignia de la ficha, las dos insignias de servicio y las
/// franjas de los dos listados—, cada uno con su `switch`. Seis copias de una decisión no se
/// mantienen iguales: se descubren distintas cuando alguien las ve juntas.
///
/// 🔑 **Y GANÓ EL ROJO, por decisión del dueño del 26-nov-2026**, aunque el rojo estaba en
/// uno de los seis sitios y el gris en cinco. La razón es que **el gris ya significa otras
/// dos cosas**: es el tono de *archivado / retirado / desvinculado* —mantenimiento, el
/// registro sale de circulación— y es el de **un estatus que esta versión no conoce**. Con
/// «Terminado» en gris, terminar una relación comercial se veía igual que «no sé qué es
/// esto», y la insignia existe justamente para que quien no distinga verde de gris siga
/// viendo la diferencia.
///
/// ## Por qué recibe el CÓDIGO y no una enumeración
///
/// ⚠️ **Porque la Auditoría no tiene la enumeración.** Lee el `status` del JSON de un
/// registro guardado —`'terminated'`, `'archived'`— y ésa es la mitad que se quedaba fuera
/// de cualquier unificación hecha sobre `EstatusDeCliente` o `EstatusDeServicio`. Las
/// pantallas tipadas llaman con `e.codigo`, que es el mismo código que viaja.
///
/// Y por eso **el `_` del final no es un comodín sobre una enumeración cerrada** —que no se
/// pondría— sino el caso honesto de un código que esta versión no conoce: sale neutro con
/// una interrogación, porque inventarle un color diría algo que no se sabe.
library;

import 'package:flutter/material.dart';

import '../design_system/components/riseg_status_badge.dart';
import '../design_system/tokens/app_color_scheme.dart';

/// El tono y el ícono de un estatus, **por su código del servidor**.
///
/// Acepta nulo para no obligar a cada llamador a repetir el caso: un estatus que no se pudo
/// interpretar y uno que no existe se pintan igual, y se pintan como lo que son.
({RisegStatusTone tono, IconData icono}) tonoDelEstatus(String? codigo) =>
    switch (codigo) {
      // VIVO Y COBRANDO. `activa` es el femenino de las licencias y los accesos; `vigente`
      // es la condición comercial. Los tres dicen lo mismo en pantalla.
      'active' || 'activa' || 'vigente' => (
        tono: RisegStatusTone.success,
        icono: Icons.check_circle_outline,
      ),

      // EN PAUSA, Y LA PAUSA SE DESHACE. Ámbar y no rojo a propósito: un suspendido
      // **puede volver a cobrar**, que es justo por lo que el aviso de D-88 lo cuenta.
      'suspended' => (
        tono: RisegStatusTone.warning,
        icono: Icons.pause_circle_outline,
      ),

      // 🔑 **TERMINADO ES ROJO EN TODA LA APLICACIÓN.** No es decoración: terminar una
      // relación comercial es una decisión con consecuencias —deja servicios cobrando, y
      // eso es D-88—.
      'terminated' => (
        tono: RisegStatusTone.error,
        icono: Icons.cancel_outlined,
      ),

      // UN ACCESO REVOCADO ES LA MISMA IDEA —alguien lo quitó— con SU PROPIO ÍCONO: el
      // tono es lo que se unificó, y un candado dice mejor «revocada» que una cruz.
      'revocada' => (tono: RisegStatusTone.error, icono: Icons.block_outlined),

      // GRIS ES MANTENIMIENTO: el registro sale de circulación y no se perdió nada.
      // Archivar un portal o retirar una razón social no es terminar una relación.
      'archived' || 'retired' || 'sustituido' || 'desvinculado' => (
        tono: RisegStatusTone.neutral,
        icono: Icons.inventory_2_outlined,
      ),

      // Una licencia inactiva no está archivada: no se usa, y puede volver.
      'inactiva' => (
        tono: RisegStatusTone.neutral,
        icono: Icons.remove_circle_outline,
      ),

      // 🔑 **CANCELADO: NUNCA RIGIÓ NI UN DÍA**, y por eso NO es rojo. Terminar es una
      // decisión con consecuencias —deja servicios cobrando—; cancelar un contrato que aún
      // no empezaba **no deja nada detrás**, así que pintarlo del rojo de terminar le daría
      // un peso que no tiene. Neutro, con un calendario tachado: no hubo días.
      //
      // ⚠️ **Y ESTE CÓDIGO NO LO MANDA EL SERVIDOR.** Es el único de esta tabla que no
      // viaja: la base deja el contrato en `terminated` y la señal de que nunca rigió es que
      // su fin caiga **antes** de su inicio, así que lo deriva la pantalla. Vive aquí porque
      // la regla de esta casa es que **el tono de todo lo que se enseña como estatus se
      // decide en un solo sitio**, y un `switch` en la fila fue exactamente el defecto que
      // este archivo vino a borrar. Lo deriva `estatusDeContratoEnPantalla` (H17).
      'cancelado' => (
        tono: RisegStatusTone.neutral,
        icono: Icons.event_busy_outlined,
      ),

      // Un borrador no está mal, está a medias.
      'draft' => (tono: RisegStatusTone.warning, icono: Icons.edit_outlined),

      // 🚫 UN ESTADO DESCONOCIDO NO SE PINTA DE VERDE, y tampoco se esconde.
      _ => (tono: RisegStatusTone.neutral, icono: Icons.help_outline),
    };

/// El color de la **franja de la fila** de un listado, por el mismo código.
///
/// La franja no sustituye a la insignia —un estado dicho sólo con color no lo dice para
/// quien no distingue esos colores—: la acompaña, y por eso sale del **mismo** tono. Sin
/// esto, los dos listados volverían a tener su propio `switch` sobre el estatus.
Color colorDeLaFranjaDelEstatus(String? codigo, AppColorScheme colors) =>
    switch (tonoDelEstatus(codigo).tono) {
      RisegStatusTone.success => colors.success,
      RisegStatusTone.warning => colors.warning,
      RisegStatusTone.error => colors.error,
      RisegStatusTone.info => colors.info,
      // ⚠️ `borderSubtle` Y NO `neutralText`: la franja es un trazo de un píxel al borde de
      // la fila, no un texto, y el gris de leer dejaría el listado rayado.
      RisegStatusTone.neutral => colors.borderSubtle,
    };

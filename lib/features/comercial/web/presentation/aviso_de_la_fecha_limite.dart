/// **LA FECHA LÍMITE PARA AVISAR DE UN CONTRATO**: qué se dice y con qué urgencia.
///
/// ## LA DECISIÓN, (d) del dueño del 2 de diciembre de 2026
///
/// `notice_days` es **la cláusula del papel** —«hay que avisar con 30 días de antelación»— y
/// de ella el servidor deriva **el día en que toca avisar**. Lo que el dueño decidió es
/// **cuándo esa fecha avisa**: desde **quince días antes**, **el día mismo**, y **sigue
/// visible hasta renovar o terminar** — y 🔑 **después de pasar sigue ahí, porque es el
/// estado más urgente**: un plazo de aviso que se venció ya no se puede cumplir, y lo único
/// que queda es decidir el contrato.
///
/// ## 🚫 LOS QUINCE NO SE ESCRIBEN AQUÍ
///
/// Son [escalonMasCortoDeAvisoEnDias], el último escalón de la campana. La decisión (d) dice
/// que **se reutiliza** «así que no se estrena vocabulario», y un 15 escrito en este archivo
/// sería la segunda definición de un número que ya tiene dueño —y las dos divergirían el día
/// que el dueño mueva los escalones—.
///
/// ## POR QUÉ ES UN ARCHIVO Y NO DOS BLOQUES IGUALES
///
/// Porque **la fila del listado y el expediente** enseñan esto, igual que la insignia
/// temporal, y antes de hoy los dos pintaban la misma frase **en gris y sin urgencia
/// ninguna**: la fecha se veía siempre y no avisaba nunca. Dos copias de una regla de tono
/// divergen en la tercera pantalla sin que nada falle.
///
/// ⚠️ **Y los días se cuentan contra el día de negocio**, que llega de fuera: con el reloj del
/// navegador leído aquí dentro, de las 18:00 a las 23:59 de la Ciudad de México el aviso
/// adelantaría un día — y una prueba de pantalla diría cosas distintas según cuándo se corra.
library;

import 'package:flutter/material.dart';

import '../../../../core/avisos/escalones_de_aviso.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/contrato.dart' show CondicionTemporalDeContrato;

/// Lo que se dice de la fecha límite, con su tono.
@immutable
class AvisoDeLaFechaLimite {
  const AvisoDeLaFechaLimite({required this.texto, required this.tono});

  final String texto;
  final RisegStatusTone tono;

  /// La frase, ya pintada. **El tono se traduce a color aquí y en ningún otro sitio**, para
  /// que las dos pantallas no puedan pintar la misma urgencia de dos colores.
  Widget enPantalla(BuildContext context) {
    final colors = context.colors;

    return Text(
      texto,
      style: AppTypography.caption.copyWith(
        color: switch (tono) {
          RisegStatusTone.error => colors.error,
          RisegStatusTone.warning => colors.warning,
          // 🚫 **NINGÚN COMODÍN:** un tono nuevo tiene que romper la compilación aquí, no
          // caer en gris y perder su urgencia en silencio.
          RisegStatusTone.neutral => colors.textMuted,
          RisegStatusTone.success => colors.success,
          RisegStatusTone.info => colors.info,
        },
        // LA URGENCIA NO VA SÓLO EN EL COLOR, que es la regla de la casa para las insignias:
        // quien no distingue el ámbar del gris tiene que poder leer que algo cambió.
        fontWeight: tono == RisegStatusTone.neutral
            ? null
            : AppTypography.bodyStrong.fontWeight,
      ),
    );
  }
}

/// **Qué se dice de la fecha límite para avisar**, o **nulo si no hay nada que decir**.
///
/// | Lo que llega | Qué sale |
/// |---|---|
/// | sin fecha de aviso | **nada**: no se pactó ningún plazo |
/// | **ya renovado** —hay sucesor— | **nada**: avisar es para decidir, y ya se decidió |
/// | **terminado** o **borrador** | **nada**: no hay nada que avisar de un papel que acabó ni de uno que no empezó |
/// | falta **más** que el escalón corto | «Hay que avisar antes del 1/nov/2026.», en gris |
/// | faltan **N días**, N ≤ 15 | «Quedan 12 días para avisar, hasta el 1/nov/2026.», en **ámbar** |
/// | es **hoy** | «Hoy es el último día para avisar.», en **ámbar** |
/// | **ya pasó** | «Se pasó la fecha para avisar: era el 1/nov/2026.», en **rojo** |
///
/// 🔑 **Que un sucesor lo calle es la misma regla que apaga la cuenta atrás de la insignia**:
/// un contrato ya renovado no tiene nada que hacer, y mandar a avisar sobre él mandaría a
/// alguien a decidir algo que ya está decidido. ⚠️ **Y un sucesor en BORRADOR no es un
/// sucesor:** su folio no viaja hasta que se activa, así que aquí llega nulo y el aviso sigue
/// saliendo — nadie firmó nada todavía.
AvisoDeLaFechaLimite? avisoDeLaFechaLimite({
  required DiaDeNegocio? fechaDeAviso,
  required CondicionTemporalDeContrato? condicion,
  required String? folioDelSucesor,
  required DiaDeNegocio hoy,
  DiaDeNegocio? terminacionPendiente,
}) {
  if (fechaDeAviso == null) return null;
  if (folioDelSucesor != null) return null;

  // 🚫 **CON LA TERMINACIÓN YA DECIDIDA, EL PLAZO DE AVISO NO DICE NADA** —decisión del dueño
  // del 10-dic-2026—. El contrato sigue **vigente** hasta esa fecha, así que sin esta mitad
  // seguiría diciendo «quedan N días para avisar» o «se pasó la fecha para avisar»: dos frases
  // que piden avisar de una renovación **que ya se decidió que no va a haber**.
  if (terminacionPendiente != null) return null;

  if (condicion == CondicionTemporalDeContrato.terminada ||
      condicion == CondicionTemporalDeContrato.borrador) {
    return null;
  }

  final faltan = fechaDeAviso.diasDesde(hoy);

  if (faltan < 0) {
    return AvisoDeLaFechaLimite(
      // QUÉ PASÓ Y CUÁNDO ERA. 🚫 No dice qué hacer con el plazo porque ya no se puede
      // hacer nada con él: lo que queda es renovar o terminar, y eso lo ofrecen las
      // acciones de la fila.
      texto: 'Se pasó la fecha para avisar: era el '
          '${fechaDeNegocioCorta(fechaDeAviso)}.',
      tono: RisegStatusTone.error,
    );
  }

  if (faltan == 0) {
    return const AvisoDeLaFechaLimite(
      texto: 'Hoy es el último día para avisar.',
      tono: RisegStatusTone.warning,
    );
  }

  if (faltan <= escalonMasCortoDeAvisoEnDias) {
    return AvisoDeLaFechaLimite(
      // EL SINGULAR CONCUERDA EN LAS DOS PALABRAS, que es el borde que ya costó una ronda
      // con «1 meses» en la antigüedad de un servicio.
      texto: faltan == 1
          ? 'Queda 1 día para avisar, hasta el ${fechaDeNegocioCorta(fechaDeAviso)}.'
          : 'Quedan $faltan días para avisar, hasta el '
                '${fechaDeNegocioCorta(fechaDeAviso)}.',
      tono: RisegStatusTone.warning,
    );
  }

  return AvisoDeLaFechaLimite(
    texto: 'Hay que avisar antes del ${fechaDeNegocioCorta(fechaDeAviso)}.',
    tono: RisegStatusTone.neutral,
  );
}

/// **EL ESTATUS DE UN CONTRATO TAL COMO SE VE, que no siempre es el de la columna.**
///
/// ## De dónde sale
///
/// De dos hallazgos de la ronda del **11 de diciembre de 2026**, y los dos los encontró el
/// dueño en pantalla:
///
/// - **H16** — un contrato terminado con fecha **futura** enseñaba «**Terminado**» en rojo
///   *mientras todavía cubría*. Su decisión: «**debe seguir "Activo" + "Termina el …" hasta
///   pasar la fecha**».
/// - **H17** — el contrato **cancelado antes de empezar** enseñaba «Terminado», y su renglón
///   de vigencia decía «**Del 31/dic/2026 al 30/dic/2026**», un periodo que acaba antes de
///   empezar. Su decisión: «**la etiqueta debería ser "Cancelado"**».
///
/// ## La regla, y es la MISMA del servidor
///
/// 🔑 **No se inventa nada: son las tres condiciones que `TemporalCondition` ya aplica** en
/// el backend —hay fecha de término · no ha pasado · **es posterior al inicio**—, y aquí
/// llegan por `Contrato.terminacionPendiente(hoy)` y `Contrato.canceladoAntesDeEmpezar`. La
/// tercera es la que separa **terminar** de **cancelar**, y sin ella las dos cosas se
/// confunden: en los dos casos la fecha de término es futura.
///
/// | Lo que hay en la fila | Lo que se ve |
/// |---|---|
/// | terminado, y el fin cae **antes** del inicio | «**Cancelado**», neutro — nunca rigió |
/// | terminado, con fecha **que aún no llega** | «**Activo**», porque todavía cubre |
/// | cualquier otro caso | su estatus, tal cual |
///
/// ## Por qué una pieza y no dos `if` en cada pantalla
///
/// 🚫 Porque son **tres sitios** —la fila del listado, el expediente del contrato y, en
/// C7-4, la línea «Contrato: CTR-…» de la ficha del servicio— y una regla repetida tres
/// veces se descubre distinta cuando alguien las ve juntas. Es la misma lección de
/// [tonoDelEstatus], que nació de encontrar **seis** `switch` sobre el mismo estatus.
///
/// ⚠️ **Y EL TONO SIGUE SALIENDO DE `tonoDelEstatus`**, nunca de aquí: esta función decide
/// **qué estatus se enseña**, y ese archivo decide **de qué color**. Mezclarlo habría
/// estrenado el séptimo `switch`.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/components/riseg_status_badge.dart';
import '../../../../core/estatus/tono_de_estatus.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/contrato.dart';

/// El código con el que se pide el tono de un contrato **cancelado**.
///
/// 🚫 **No viaja en ninguna respuesta** —la base deja el contrato en `terminated`— y por eso
/// se nombra aquí una sola vez, en lugar de escribir la cadena en cada llamada.
const String codigoDeContratoCancelado = 'cancelado';

/// Qué estatus se enseña de [contrato], o **nulo** si su código no se pudo interpretar.
///
/// El nulo se conserva a propósito: una versión que no conozca un estatus **no pinta una
/// insignia inventada**, y el resto de la fila sigue diciendo la verdad.
({String etiqueta, RisegStatusTone tono, IconData icono})? estatusDeContratoEnPantalla(
  Contrato contrato,
  DiaDeNegocio hoy,
) {
  // 1 · NUNCA RIGIÓ. Va primero porque también tiene fecha de término futura, así que
  // preguntar por la terminación pendiente antes lo haría pasar por «Activo».
  if (contrato.canceladoAntesDeEmpezar) {
    final tono = tonoDelEstatus(codigoDeContratoCancelado);

    return (etiqueta: 'Cancelado', tono: tono.tono, icono: tono.icono);
  }

  // 2 · TODAVÍA CUBRE, aunque alguien ya decidió que se acaba. La insignia de al lado dice
  // hasta cuándo: «Termina el 31/dic/2026».
  if (contrato.terminacionPendiente(hoy) != null) {
    final tono = tonoDelEstatus(EstatusDeContrato.activo.codigo);

    return (
      etiqueta: EstatusDeContrato.activo.nombre,
      tono: tono.tono,
      icono: tono.icono,
    );
  }

  // 3 · LO DE SIEMPRE.
  if (contrato.estatus case final estatus?) {
    final tono = tonoDelEstatus(contrato.estatusCrudo);

    return (etiqueta: estatus.nombre, tono: tono.tono, icono: tono.icono);
  }

  return null;
}

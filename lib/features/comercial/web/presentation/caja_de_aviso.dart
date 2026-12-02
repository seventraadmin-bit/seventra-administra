import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';

/// **LA CAJA ÁMBAR: lo que significa dinero o riesgo operativo no va en letra gris.**
///
/// ## Por qué existe como componente, y no como dos trozos de pantalla
///
/// 🚫 **Decisión del dueño del 1-dic-2026, medida por él en pantalla.** La ficha de un
/// servicio ya tenía **dos canales** para decir cosas: esta caja —fondo, borde e ícono—
/// y la **nota gris** bajo una cifra del encabezado. Y el mensaje que más significaba
/// —«**4 de 3 · Hay más gente asignada que plazas contratadas**»— vivía en el callado,
/// así que **pasaba desapercibido**.
///
/// ⚠️ **Y la misma frase salía en DOS sitios con DOS formas**: en el encabezado del
/// servicio como nota gris, y en la tarjeta de la línea como `caption` **de color ámbar**
/// —texto chico coloreado, que es otra manera de no verse—. Dos formas de decir lo mismo
/// se leen como dos cosas distintas, y la que se ve menos enseña a ignorar la otra.
///
/// 🔑 **Por eso es un componente y no una copia:** el día que el tono o el ícono cambien,
/// cambian en los dos sitios. Es la misma razón por la que la redacción de «3 personas»
/// vive en una sola función.
///
/// ## Ámbar y no rojo, que es una decisión y no un gusto
///
/// Lo que dicen estos avisos **no es un error**: un servicio activo sin precio es un
/// estado que alguien eligió, uno vencido con gente es la realidad de la calle, y rebasar
/// las plazas es legítimo —una suplencia, un relevo—. **En rojo pedirían arreglar algo
/// roto; en ámbar piden una decisión**, que es lo que de verdad hace falta.
///
/// Es el mismo cuadro que el aviso de RFC repetido, con el mismo tono y el mismo ícono:
/// dos avisos del mismo peso dibujados distinto se leerían como dos niveles de alarma.
class CajaDeAviso extends StatelessWidget {
  const CajaDeAviso({required this.mensaje, super.key});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.warningBg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: colors.warning),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_outlined, size: 18, color: colors.warning),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(mensaje, style: AppTypography.caption)),
        ],
      ),
    );
  }
}

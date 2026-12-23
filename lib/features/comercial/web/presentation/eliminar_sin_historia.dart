import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/rechazo_del_servidor.dart';
import '../../../../core/error/result.dart';
import '../datos/eliminacion_sin_historia_http.dart' show codigoTieneHistoria;
import '../modelos/eliminacion_sin_historia.dart';

/// D-112 · **Eliminar un cliente, un servicio o una línea, sólo si no tiene historia.**
///
/// Es el mismo camino para los tres, y por eso vive aquí y no copiado en tres pantallas:
///
///  1. **se pregunta al servidor si se puede** (`…/deletion-check`). La pantalla no lo
///     adivina: sólo él sabe si hay un contrato, un cobro o una persona asignada;
///  2. **si tiene historia, se explica** con su frase y lo que lo detiene, y se ofrece la
///     salida correcta —terminarlo, o retirar la línea— si la pantalla la tiene;
///  3. **si no tiene historia, se pide el motivo** con el mismo diálogo que eliminar una
///     sucursal, nombrando qué se borra y avisando que no se puede deshacer;
///  4. **se borra**. Si entretanto alguien le colgó historia, el servidor contesta 409
///     `tiene_historia` y se explica igual que en el paso 2.
///
/// Devuelve lo que se borró, o `null` si no se borró nada (se canceló, no se podía o
/// falló). Quien llama decide adónde volver.
///
/// 🚫 **NO SE IMPORTA DE ORGANIZACIÓN** el `pedirMotivoDeEliminacion` de la sucursal: su
/// aviso dice «desactívalo en vez de eliminarlo», y aquí la salida es terminarlo. Se usa
/// el mismo diálogo del sistema de diseño —`mostrarDialogoMotivo`—, que es lo que de
/// verdad se comparte.
Future<EliminadoSinHistoria?> eliminarSiNoTieneHistoria(
  BuildContext context, {
  required String queEs,
  required String comoSeLlama,
  required String queSePierde,
  required Future<Result<VerificacionDeEliminacion>> Function() verificar,
  required Future<Result<EliminadoSinHistoria>> Function(String motivo) eliminar,
  String? enSuLugarDice,
  Future<void> Function()? enSuLugar,
  String siSoloQuieresDejarDeUsarlo =
      'Si sólo quieres dejar de usarlo, termínalo en lugar de eliminarlo.',
}) async {
  final verificacion = await verificar();
  if (!context.mounted) return null;

  final respuesta = verificacion.when<VerificacionDeEliminacion?>(
    ok: (v) => v,
    failure: (f) {
      mostrarRechazoDelServidor(context, f);

      return null;
    },
  );

  if (respuesta == null) return null;

  if (!respuesta.sePuede) {
    await _explicarPorQueNo(
      context,
      queEs: queEs,
      mensaje: respuesta.mensaje,
      razones: respuesta.razones,
      enSuLugarDice: enSuLugarDice,
      enSuLugar: enSuLugar,
    );

    return null;
  }

  final motivo = await mostrarDialogoMotivo(
    context,
    titulo: 'Eliminar $queEs',
    etiquetaMotivo: 'Motivo',
    confirmarLabel: 'Eliminar',
    cancelarLabel: 'Cancelar',
    errorMotivoRequerido:
        'Falta el motivo. Eliminar es definitivo y el motivo es lo único que '
        'quedará ${queEs.startsWith('el ') ? 'del ${queEs.substring(3)}' : 'de $queEs'}.',  // «del cliente», no «de el cliente»
    // NOMBRA LO QUE SE BORRA Y LO QUE SE VA CON ÉL: sin el nombre, la persona tiene que
    // confiar en que pulsó el correcto.
    advertencia:
        '$comoSeLlama\n\n'
        '$queSePierde No se puede deshacer. $siSoloQuieresDejarDeUsarlo',
    destructivo: true,
  );

  if (motivo == null || !context.mounted) return null;

  if (motivo.length > motivoMaximo) {
    RisegFeedback.showError(
      context,
      'El motivo admite hasta $motivoMaximo caracteres; escribiste ${motivo.length}.',
    );

    return null;
  }

  final borrado = await eliminar(motivo);
  if (!context.mounted) return null;

  return borrado.when<Future<EliminadoSinHistoria?>>(
    ok: (e) async => e,
    failure: (f) async {
      // ALGUIEN LE COLGÓ HISTORIA ENTRE LA PREGUNTA Y EL BORRADO: se explica igual que si
      // la pregunta hubiera dicho que no, con la frase del servidor.
      if (f is ApiHttpFailure && f.codigo == codigoTieneHistoria) {
        await _explicarPorQueNo(
          context,
          queEs: queEs,
          mensaje: f.message,
          razones: [
            for (final r in (f.extra['reasons'] as List?) ?? const [])
              if (r is String) r,
          ],
          enSuLugarDice: enSuLugarDice,
          enSuLugar: enSuLugar,
        );
      } else {
        mostrarRechazoDelServidor(context, f);
      }

      return null;
    },
  );
}

/// El aviso de «no se puede»: la frase del servidor, lo que lo detiene en renglones, y la
/// salida si la hay.
Future<void> _explicarPorQueNo(
  BuildContext context, {
  required String queEs,
  required String mensaje,
  required List<String> razones,
  String? enSuLugarDice,
  Future<void> Function()? enSuLugar,
}) async {
  final texto = [
    mensaje,
    if (razones.isNotEmpty) 'Lo que tiene:\n${razones.map((r) => '· $r').join('\n')}',
  ].join('\n\n');

  final titulo = 'No se puede eliminar $queEs';

  if (enSuLugar == null || enSuLugarDice == null) {
    await RisegDialog.showInformational(
      context: context,
      title: titulo,
      message: texto,
      dismissLabel: 'Entendido',
    );

    return;
  }

  final quiere = await RisegDialog.showConfirmation(
    context: context,
    title: titulo,
    message: texto,
    confirmLabel: enSuLugarDice,
    cancelLabel: 'Ahora no',
  );

  if (quiere == true && context.mounted) await enSuLugar();
}

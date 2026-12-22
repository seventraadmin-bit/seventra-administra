import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/api/lectura_del_contrato.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../modelos/eliminacion_sin_historia.dart';

/// D-112 · **Las dos peticiones de «borrar lo que no tiene historia»**, escritas una sola
/// vez.
///
/// Las usan tres repositorios —clientes, servicios y condiciones— con tres rutas
/// distintas y la misma forma. Copiar la lectura en los tres sería tres sitios donde uno
/// puede dejar de traducir el fallo.
///
/// Devuelven `Result` y nunca lanzan. El 409 `tiene_historia` del `DELETE` llega como
/// fallo con su `codigo` y su `message` intactos: es la pantalla la que lo explica.
const String codigoTieneHistoria = 'tiene_historia';

/// `GET <ruta>/deletion-check`.
Future<Result<VerificacionDeEliminacion>> verificarEliminacion(
  ApiClientAutenticado api,
  String ruta,
) async => _leer(
  await api.get('$ruta/deletion-check'),
  'si se puede eliminar',
  VerificacionDeEliminacion.deJson,
);

/// `DELETE <ruta>` con el motivo en el cuerpo, igual que el de una sucursal.
Future<Result<EliminadoSinHistoria>> eliminarSinHistoria(
  ApiClientAutenticado api,
  String ruta, {
  required String motivo,
}) async => _leer(
  await api.delete(ruta, json: {'reason': motivo}),
  'lo que se eliminó',
  EliminadoSinHistoria.deJson,
);

Result<T> _leer<T>(
  Result<ApiRespuesta> respuesta,
  String queSeEsperaba,
  T Function(Map<String, dynamic>) leer,
) => respuesta.when(
  failure: Result.failure,
  ok: (r) {
    if (!r.esExitosa) return Result.failure(ApiErrorParser.interpretar(r));

    return r.decodificar().when(
      failure: Result.failure,
      ok: (json) => json is Map<String, dynamic>
          ? leyendo(queSeEsperaba, () => leer(json))
          : Result.failure(
              ApiJsonInvalidoFailure('El servidor no devolvió $queSeEsperaba.'),
            ),
    );
  },
);

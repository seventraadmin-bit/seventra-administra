/// Leer lo que contestan las rutas de Cobranza. **Devuelven `Result`, nunca lanzan.**
library;

import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/api/lectura_del_contrato.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';

/// [que] es para el aviso: «El servidor no devolvió los documentos.»
Result<T> leerUno<T>(
  Result<ApiRespuesta> respuesta,
  String que,
  T Function(Map<String, dynamic>) leer,
) => _leer(
  respuesta,
  que,
  (json) => json is Map<String, dynamic> ? () => leer(json) : null,
);

Result<List<T>> leerLista<T>(
  Result<ApiRespuesta> respuesta,
  String que,
  T Function(Map<String, dynamic>) leer,
) => _leer(
  respuesta,
  que,
  (json) => json is List
      ? () => [for (final fila in json) leer(fila as Map<String, dynamic>)]
      : null,
);

/// [comoLeerlo] devuelve nulo si el cuerpo no tiene la forma esperada.
Result<T> _leer<T>(
  Result<ApiRespuesta> respuesta,
  String que,
  T Function()? Function(Object? json) comoLeerlo,
) => respuesta.when(
  failure: Result.failure,
  ok: (r) {
    if (!r.esExitosa) return Result.failure(ApiErrorParser.interpretar(r));

    return r.decodificar().when(
      failure: Result.failure,
      ok: (json) => switch (comoLeerlo(json)) {
        final leer? => leyendo(que, leer),
        null => Result.failure(ApiJsonInvalidoFailure('El servidor no devolvió $que.')),
      },
    );
  },
);

/// Los bytes de un archivo, listos para abrirse.
Result<ArchivoParaAbrir> leerArchivo(
  Result<ApiRespuesta> respuesta, {
  required String nombre,
  required String? tipo,
}) => respuesta.when(
  failure: Result.failure,
  ok: (r) => switch (r.bytes) {
    _ when !r.esExitosa => Result.failure(ApiErrorParser.interpretar(r)),
    final bytes? => Result.ok(
      ArchivoParaAbrir(
        nombre: nombre,
        tipo: tipo ?? 'application/octet-stream',
        bytes: bytes,
      ),
    ),
    null => const Result.failure(
      ApiJsonInvalidoFailure('El servidor devolvió el archivo sin contenido.'),
    ),
  },
);

/// Los parámetros de una consulta, sin los nulos.
Map<String, String> sinNulos(Map<String, String?> parametros) => {
  for (final MapEntry(:key, :value) in parametros.entries)
    if (value != null) key: value,
};

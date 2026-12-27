import 'dart:convert';
import 'dart:typed_data';

import '../../../../core/api/api_client.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/error/result.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/firma.dart';

/// **LA PÁGINA DE QUIEN FIRMA**, contra la API y **sin sesión**. Devuelve `Result`, nunca lanza.
///
/// 🚫 **EL ENLACE VA EN EL CUERPO, NUNCA EN LA URL DE LA API**: una URL se queda en los
/// registros de cualquier proxy, y el enlace es lo único que identifica a quien firma. Por eso
/// todas las rutas son `POST`, aun las que sólo leen.
///
/// Usa el cliente DESNUDO —el de antes de la sesión—: quien firma no tiene cuenta.
class FirmaPublicaRepositorio {
  const FirmaPublicaRepositorio(this._api, this._enlace);

  final ApiClient _api;
  final String _enlace;

  Map<String, Object?> get _conEnlace => {'token': _enlace};

  static Result<void> _sinCuerpo(Result<ApiRespuesta> respuesta) => respuesta.when(
    failure: Result.failure,
    ok: (r) => r.esExitosa ? const Result.ok(null) : Result.failure(ApiErrorParser.interpretar(r)),
  );

  Future<Result<ConsultaDeFirma>> consultar() async =>
      leerUno(await _api.post('/signing/lookup', json: _conEnlace), 'el contrato', ConsultaDeFirma.deJson);

  /// El logo de la empresa que pide; nulo si no tiene.
  Future<Uint8List?> logo() async => (await _api.postBytes('/signing/logo', json: _conEnlace)).when(
    ok: (r) => r.esExitosa && (r.bytes?.isNotEmpty ?? false) ? r.bytes : null,
    failure: (_) => null,
  );

  /// El PDF para leer: el original, o el firmado si ya terminó.
  Future<Result<ArchivoParaAbrir>> documento(String titulo) async => leerArchivo(
    await _api.postBytes('/signing/document', json: _conEnlace, timeout: const Duration(minutes: 2)),
    nombre: '$titulo.pdf',
    tipo: 'application/pdf',
  );

  /// Manda el código de 6 dígitos al correo de quien firma.
  Future<Result<void>> pedirCodigo() async => _sinCuerpo(await _api.post('/signing/code', json: _conEnlace));

  Future<Result<void>> firmar({required String codigo, required MetodoDeFirma metodo, required Uint8List png}) async =>
      _sinCuerpo(
        await _api.post(
          '/signing/sign',
          json: {
            ..._conEnlace,
            'code': codigo.trim(),
            'method': metodo.codigo,
            'image': base64Encode(png),
            'accepted': true,
          },
        ),
      );

  Future<Result<void>> noFirmar({required String codigo, required String motivo}) async => _sinCuerpo(
    await _api.post('/signing/decline', json: {..._conEnlace, 'code': codigo.trim(), 'reason': motivo.trim()}),
  );
}

/// El enlace de `#/firmar?t=…`, o nulo si la dirección no es la de firmar.
///
/// Con la estrategia de dirección por almohadilla (la de esta web), todo lo que va después
/// de `#` llega en [fragmento]: `/firmar?t=abc`.
String? enlaceDeFirma(String fragmento) {
  final f = fragmento.startsWith('/') ? fragmento : '/$fragmento';
  if (!f.startsWith('/firmar')) return null;
  final uri = Uri.tryParse(f);
  if (uri == null || uri.path != '/firmar') return null;
  final t = uri.queryParameters['t']?.trim();
  return t == null || t.isEmpty ? '' : t;
}

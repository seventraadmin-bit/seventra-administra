import '../../../../core/api/api_client.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/error/result.dart';
import 'enlace_de_cuenta.dart';

/// Las páginas de cuenta contra la API, **sin sesión** y con el cliente desnudo.
///
/// 🚫 **EL ENLACE VA EN EL CUERPO, NUNCA EN LA URL DE LA API**: una URL se queda en los
/// registros de cualquier proxy. Son las mismas rutas que llamaba la página del servidor.
class CuentaPublicaRepositorio {
  const CuentaPublicaRepositorio(this._api, this._enlace);

  final ApiClient _api;
  final EnlaceDeCuenta _enlace;

  PaginaDeCuenta get pagina => _enlace.pagina;

  /// Lee la invitación sin gastarla. 404: el enlace ya no sirve.
  Future<Result<Map<String, Object?>>> consultarInvitacion() async {
    final r = await _api.post('${_enlace.pagina.rutaDeInvitacion}/lookup', json: {'token': _enlace.token});
    return r.when(
      failure: Result.failure,
      ok: (v) => v.esExitosa
          ? v.comoObjeto().when(ok: Result.ok, failure: Result.failure)
          : Result.failure(ApiErrorParser.interpretar(v)),
    );
  }

  Future<Result<void>> verificarCorreo() async =>
      _sinCuerpo(await _api.post('/auth/verify-email', json: {'token': _enlace.token}));

  Future<Result<void>> restablecer(String contrasena) async => _sinCuerpo(
    await _api.post('/auth/reset-password', json: {'token': _enlace.token, 'newPassword': contrasena}),
  );

  /// Acepta la invitación. Con cuenta ya creada no se manda ni nombre ni contraseña.
  Future<Result<void>> aceptar({String? nombre, String? contrasena, bool? rfcExtraDaysExcluded}) async =>
      _sinCuerpo(
        await _api.post(
          '${_enlace.pagina.rutaDeInvitacion}/accept',
          json: {
            'token': _enlace.token,
            if (nombre != null) 'displayName': nombre,
            if (contrasena != null) 'password': contrasena,
            if (rfcExtraDaysExcluded != null) 'rfcExtraDaysExcluded': rfcExtraDaysExcluded,
          },
        ),
      );

  /// Pide un enlace nuevo (verificar o restablecer). El servidor contesta 202 exista o no
  /// la cuenta, y la página no lo distingue.
  Future<Result<void>> pedirOtro(String correo) async => _sinCuerpo(
    await _api.post(
      _enlace.pagina == PaginaDeCuenta.verificarCorreo ? '/auth/resend-verification' : '/auth/forgot-password',
      json: {'email': correo},
    ),
  );

  static Result<void> _sinCuerpo(Result<ApiRespuesta> r) => r.when(
    failure: Result.failure,
    ok: (v) => v.esExitosa ? const Result.ok(null) : Result.failure(ApiErrorParser.interpretar(v)),
  );
}

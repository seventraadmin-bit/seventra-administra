import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/error/result.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';

/// ENTRADA Y SEGURIDAD (28-dic-2026) · «Mi cuenta › Seguridad» contra la API.
///
/// Son rutas de la PERSONA, no de una empresa: `/me/...`. Devuelven `Result`, nunca
/// lanzan. Las formas salen de `seguridad-contrato.md` §2.
class MiCuentaRepositorioHttp {
  const MiCuentaRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  Future<Result<SeguridadDeLaCuenta>> seguridad() async =>
      leerUno(await _api.get('/me/security'), 'la seguridad de tu cuenta', SeguridadDeLaCuenta.deJson);

  Future<Result<SeguridadDeLaCuenta>> cambiarCodigo({required bool siempre}) async => leerUno(
    await _api.put('/me/security/login-code', json: {'mode': siempre ? 'siempre' : 'auto'}),
    'la seguridad de tu cuenta',
    SeguridadDeLaCuenta.deJson,
  );

  Future<Result<List<SesionAbierta>>> sesiones() async =>
      _items(await _api.get('/me/sessions'), 'tus sesiones', SesionAbierta.deJson);

  Future<Result<void>> cerrarSesion(String id) async => _sinCuerpo(await _api.delete('/me/sessions/$id'));

  /// Cuántas cerró.
  Future<Result<int>> cerrarLasDemas() async =>
      leerUno(await _api.post('/me/sessions/close-others'), 'el resultado', (j) => (j['closed'] as num?)?.toInt() ?? 0);

  Future<Result<List<EquipoRecordado>>> equipos() async =>
      _items(await _api.get('/me/devices'), 'tus equipos recordados', EquipoRecordado.deJson);

  Future<Result<void>> olvidarEquipo(String id) async => _sinCuerpo(await _api.delete('/me/devices/$id'));

  Future<Result<int>> olvidarTodos() async => leerUno(
    await _api.post('/me/devices/forget-all'),
    'el resultado',
    (j) => (j['forgotten'] as num?)?.toInt() ?? 0,
  );

  /// Cambia la contraseña; el servidor cierra las demás sesiones y olvida los equipos.
  Future<Result<int>> cambiarContrasena({required String actual, required String nueva}) async => leerUno(
    await _api.post('/me/password', json: {'currentPassword': actual, 'newPassword': nueva}),
    'el resultado',
    (j) => (j['closedSessions'] as num?)?.toInt() ?? 0,
  );

  static Result<List<T>> _items<T>(
    Result<ApiRespuesta> r,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) => leerUno(r, que, (j) => [
    for (final fila in (j['items'] as List? ?? const [])) leer(fila as Map<String, dynamic>),
  ]);

  static Result<void> _sinCuerpo(Result<ApiRespuesta> r) => r.when(
    failure: Result.failure,
    ok: (v) => v.esExitosa ? const Result.ok(null) : Result.failure(ApiErrorParser.interpretar(v)),
  );
}

/// `GET /me/security`.
final class SeguridadDeLaCuenta {
  const SeguridadDeLaCuenta({
    required this.siempre,
    required this.obligatorio,
    this.motivo,
    this.contrasenaCambiadaEl,
  });

  /// La persona pidió el código siempre (`mode: siempre`).
  final bool siempre;

  /// El rol lo exige (Maestro o equipo de Console): el interruptor no se puede apagar.
  final bool obligatorio;

  /// `maestro` o `console`.
  final String? motivo;
  final DateTime? contrasenaCambiadaEl;

  /// Si al entrar desde un equipo nuevo se pide el código.
  bool get pideCodigo => obligatorio || siempre;

  static SeguridadDeLaCuenta deJson(Map<String, dynamic> j) {
    final codigo = (j['loginCode'] as Map?)?.cast<String, dynamic>() ?? const {};
    final cambio = j['passwordChangedAt'];
    return SeguridadDeLaCuenta(
      siempre: codigo['mode'] == 'siempre',
      obligatorio: codigo['required'] == true,
      motivo: codigo['requiredReason'] as String?,
      contrasenaCambiadaEl: cambio is String ? DateTime.tryParse(cambio) : null,
    );
  }
}

/// Una fila de `GET /me/sessions`.
final class SesionAbierta {
  const SesionAbierta({
    required this.id,
    required this.equipo,
    required this.desde,
    required this.ultimaVez,
    required this.esEsta,
    this.cliente,
  });

  final String id;
  final String equipo;
  final DateTime? desde;
  final DateTime? ultimaVez;
  final bool esEsta;

  /// `web` o `console`.
  final String? cliente;

  static SesionAbierta deJson(Map<String, dynamic> j) => SesionAbierta(
    id: j['id'] as String,
    equipo: (j['deviceLabel'] as String?)?.trim().isNotEmpty == true
        ? (j['deviceLabel'] as String).trim()
        : 'Equipo sin nombre',
    desde: DateTime.tryParse(j['createdAt'] as String? ?? ''),
    ultimaVez: DateTime.tryParse(j['lastSeenAt'] as String? ?? ''),
    esEsta: j['current'] == true,
    cliente: j['client'] as String?,
  );
}

/// Una fila de `GET /me/devices`.
final class EquipoRecordado {
  const EquipoRecordado({
    required this.id,
    required this.equipo,
    required this.ultimaVez,
    required this.vence,
    required this.esEste,
  });

  final String id;
  final String equipo;
  final DateTime? ultimaVez;
  final DateTime? vence;
  final bool esEste;

  static EquipoRecordado deJson(Map<String, dynamic> j) => EquipoRecordado(
    id: j['id'] as String,
    equipo: (j['deviceLabel'] as String?)?.trim().isNotEmpty == true
        ? (j['deviceLabel'] as String).trim()
        : 'Equipo sin nombre',
    ultimaVez: DateTime.tryParse(j['lastUsedAt'] as String? ?? ''),
    vence: DateTime.tryParse(j['expiresAt'] as String? ?? ''),
    esEste: j['current'] == true,
  );
}

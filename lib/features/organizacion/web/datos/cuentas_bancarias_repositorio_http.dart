import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/api/lectura_del_contrato.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../modelos/cuenta_bancaria.dart';

/// Las cuentas donde le depositan a la empresa, contra la API.
///
/// **No hay borrado:** una cuenta se desactiva, y una en uso ni eso.
class CuentasBancariasRepositorioHttp {
  const CuentasBancariasRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, [String resto = '']) =>
      CompanyRuta.de(empresaId, '/bank-accounts$resto');

  Future<Result<List<CuentaBancaria>>> listar(String empresaId) async =>
      _lista(await _api.get(_ruta(empresaId)), 'las cuentas', CuentaBancaria.deJson);

  Future<Result<List<Banco>>> bancos(String empresaId) async =>
      _lista(await _api.get(_ruta(empresaId, '/banks')), 'los bancos', Banco.deJson);

  /// La única lectura que trae el número completo.
  Future<Result<CuentaBancariaCompleta>> ver({
    required String empresaId,
    required String cuentaId,
  }) async => _una(await _api.get(_ruta(empresaId, '/$cuentaId')));

  /// Da de alta o corrige, según venga [cuentaId]: el cuerpo es el mismo y va completo.
  Future<Result<CuentaBancariaCompleta>> guardar({
    required String empresaId,
    required String? cuentaId,
    required String alias,
    required String bancoCodigo,
    required String? otroBanco,
    required String? clabe,
    required String? numero,
    required String moneda,
  }) async {
    final cuerpo = {
      'alias': alias,
      'bankCode': bancoCodigo,
      'bankOtherName': otroBanco,
      'clabe': clabe,
      'accountNumber': numero,
      'currency': moneda,
    };

    return _una(
      cuentaId == null
          ? await _api.post(_ruta(empresaId), json: cuerpo)
          : await _api.put(_ruta(empresaId, '/$cuentaId'), json: cuerpo),
    );
  }

  Future<Result<CuentaBancariaCompleta>> cambiarEstatus({
    required String empresaId,
    required String cuentaId,
    required bool activa,
  }) async => _una(
    await _api.post(
      _ruta(empresaId, '/$cuentaId/status'),
      json: {'status': activa ? 'activa' : 'inactiva'},
    ),
  );

  Result<CuentaBancariaCompleta> _una(Result<ApiRespuesta> respuesta) => _leer(
    respuesta,
    'la cuenta',
    (json) => CuentaBancariaCompleta.deJson(json! as Map<String, dynamic>),
  );

  Result<List<T>> _lista<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) => _leer(
    respuesta,
    que,
    (json) => [for (final fila in json! as List) leer(fila as Map<String, dynamic>)],
  );

  /// `leyendo` atrapa también una forma inesperada, así que los `as` de arriba no revientan
  /// la pantalla: dicen que el servidor contestó otra cosa.
  Result<T> _leer<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function(Object? json) leer,
  ) => respuesta.when(
    failure: Result.failure,
    ok: (r) => r.esExitosa
        ? r.decodificar().when(
            failure: Result.failure,
            ok: (json) => leyendo(que, () => leer(json)),
          )
        : Result<T>.failure(ApiErrorParser.interpretar(r)),
  );
}

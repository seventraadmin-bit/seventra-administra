import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/api/lectura_del_contrato.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/cobro.dart';

/// Lo que se manda al crear, programar o corregir cómo se cobra un servicio.
///
/// Los pasos van ya en JSON porque su referencia es **la posición** de otro paso, y eso
/// sólo lo sabe quien tiene la lista entera (`CapturaDeCobro`).
class CobroEnviado {
  const CobroEnviado({
    required this.desde,
    required this.documento,
    required this.diaDeInicio,
    required this.agrupacion,
    required this.metodo,
    required this.etapas,
    required this.correos,
    required this.descuentos,
    this.razonSocialId,
    this.usoDeCfdi,
    this.portalId,
    this.cuentaId,
    this.observaciones,
  });

  final DiaDeNegocio desde;
  final DocumentoDeCobro documento;
  final int diaDeInicio;
  final AgrupacionDeCobro agrupacion;
  final MetodoDePago metodo;
  final List<Map<String, Object?>> etapas;
  final List<String> correos;
  final List<DescuentoDeCobro> descuentos;
  final String? razonSocialId;
  final String? usoDeCfdi;
  final String? portalId;
  final String? cuentaId;
  final String? observaciones;

  Map<String, Object?> aJson() => {
    'startsOn': desde.enTexto,
    'documentType': documento.codigo,
    'periodStartDay': diaDeInicio,
    'grouping': agrupacion.codigo,
    'paymentMethod': metodo.codigo,
    // EL COMPLEMENTO NO SE PREGUNTA: existe con PPD y sólo con PPD.
    'requiresComplement': metodo == MetodoDePago.ppd,
    'fiscalEntityId': razonSocialId,
    'cfdiUse': usoDeCfdi,
    'clientPortalId': portalId,
    'bankAccountId': cuentaId,
    'notes': observaciones,
    'stages': etapas,
    'emails': correos,
    'discounts': [for (final d in descuentos) d.aJson()],
  };
}

/// Cómo se cobra un servicio, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Crear, programar, corregir, cancelar y dejar de cobrar son **actos distintos con reglas
/// distintas**: no hay un `guardar` que decida solo cuál usar.
class CobroRepositorioHttp {
  const CobroRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String servicioId, [String resto = '']) =>
      CompanyRuta.de(empresaId, '/services/$servicioId/billing-configuration$resto');

  Future<Result<ConfiguracionDeCobro>> ver({
    required String empresaId,
    required String servicioId,
  }) async => _configuracion(await _api.get(_ruta(empresaId, servicioId)));

  Future<Result<ConfiguracionDeCobro>> crear({
    required String empresaId,
    required String servicioId,
    required CobroEnviado cobro,
  }) async => _configuracion(
    await _api.post(_ruta(empresaId, servicioId), json: cobro.aJson()),
  );

  /// Cambia cómo se cobra **desde una fecha**: la que cubría ese día termina el anterior.
  Future<Result<ConfiguracionDeCobro>> programar({
    required String empresaId,
    required String servicioId,
    required CobroEnviado cobro,
  }) async => _configuracion(
    await _api.post(_ruta(empresaId, servicioId, '/schedule'), json: cobro.aJson()),
  );

  Future<Result<ConfiguracionDeCobro>> corregir({
    required String empresaId,
    required String servicioId,
    required VigenciaDeCobro vigencia,
    required CobroEnviado cobro,
    required String motivo,
  }) async => _configuracion(
    await _api.put(
      _ruta(empresaId, servicioId, '/terms/${vigencia.id}'),
      json: {
        'expectedVersion': vigencia.version,
        'reason': motivo,
        'billing': cobro.aJson(),
      },
    ),
  );

  /// Cancela un cambio que todavía no empieza y deja todo como estaba.
  Future<Result<ConfiguracionDeCobro>> cancelar({
    required String empresaId,
    required String servicioId,
    required VigenciaDeCobro vigencia,
    required String motivo,
  }) async => _configuracion(
    await _api.post(
      _ruta(empresaId, servicioId, '/terms/${vigencia.id}/cancel'),
      json: {'expectedVersion': vigencia.version, 'reason': motivo},
    ),
  );

  /// Deja de cobrar el servicio. [ultimoDia] **todavía se cobra**.
  Future<Result<ConfiguracionDeCobro>> dejarDeCobrar({
    required String empresaId,
    required String servicioId,
    required VigenciaDeCobro vigencia,
    required DiaDeNegocio ultimoDia,
    required String motivo,
  }) async => _configuracion(
    await _api.post(
      _ruta(empresaId, servicioId, '/close'),
      json: {
        'expectedVersion': vigencia.version,
        'endsOn': ultimoDia.enTexto,
        'reason': motivo,
      },
    ),
  );

  Future<Result<ConfiguracionDeCobro>> cambiarObservaciones({
    required String empresaId,
    required String servicioId,
    required VigenciaDeCobro vigencia,
    required String? observaciones,
  }) async => _configuracion(
    await _api.put(
      _ruta(empresaId, servicioId, '/terms/${vigencia.id}/notes'),
      json: {'expectedVersion': vigencia.version, 'notes': observaciones},
    ),
  );

  Future<Result<PeriodosDeCobro>> periodos({
    required String empresaId,
    required String servicioId,
    required String vigenciaId,
  }) async => _uno(
    await _api.get(_ruta(empresaId, servicioId, '/terms/$vigenciaId/periods')),
    'los próximos periodos',
    PeriodosDeCobro.deJson,
  );

  /// Los doce periodos que producen unas reglas. **No guarda nada** y no necesita que el
  /// servicio exista: por eso sirve también en el contrato nuevo.
  ///
  /// Sólo necesita las fechas: el ejemplo del formulario se calcula aunque todavía falte
  /// elegir la cuenta o el descuento.
  Future<Result<PeriodosDeCobro>> vistaPrevia({
    required String empresaId,
    required DiaDeNegocio desde,
    required int diaDeInicio,
    required List<Map<String, Object?>> etapas,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/billing/preview'),
      json: {
        'startsOn': desde.enTexto,
        'periodStartDay': diaDeInicio,
        'stages': etapas,
      },
    ),
    'los doce periodos',
    PeriodosDeCobro.deJson,
  );

  /// Las cuentas **activas** de la empresa, con sus últimos cuatro.
  Future<Result<List<CuentaParaCobrar>>> cuentas(String empresaId) async => _lista(
    await _api.get(CompanyRuta.de(empresaId, '/billing/bank-accounts')),
    'las cuentas bancarias',
    CuentaParaCobrar.deJson,
  );

  /// Los usos de CFDI del SAT que se pueden elegir hoy.
  Future<Result<List<ClaveDelSat>>> usosDeCfdi(String empresaId) async => _lista(
    await _api.get(CompanyRuta.de(empresaId, '/billing/cfdi-uses')),
    'los usos de CFDI',
    ClaveDelSat.deJson,
  );

  Result<List<T>> _lista<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) => respuesta.when(
    failure: Result.failure,
    ok: (r) {
      if (!r.esExitosa) return Result.failure(ApiErrorParser.interpretar(r));

      return r.decodificar().when(
        failure: Result.failure,
        ok: (json) => json is List
            ? leyendo(que, () => [
                for (final fila in json) leer(fila as Map<String, dynamic>),
              ])
            : Result.failure(ApiJsonInvalidoFailure('El servidor no devolvió $que.')),
      );
    },
  );

  Result<ConfiguracionDeCobro> _configuracion(Result<ApiRespuesta> respuesta) =>
      _uno(respuesta, 'cómo se cobra el servicio', ConfiguracionDeCobro.deJson);

  Result<T> _uno<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) => respuesta.when(
    failure: Result.failure,
    ok: (r) {
      if (!r.esExitosa) return Result.failure(ApiErrorParser.interpretar(r));

      return r.decodificar().when(
        failure: Result.failure,
        ok: (json) => json is Map<String, dynamic>
            ? leyendo(que, () => leer(json))
            : Result.failure(ApiJsonInvalidoFailure('El servidor no devolvió $que.')),
      );
    },
  );
}

import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/tiempo_extra.dart';

/// **TIEMPOS EXTRA** (Personal 7C), contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Ver la lista, el detalle y las faltas de un empleado pide `personal.read`; registrar,
/// corregir y cancelar, cada uno su permiso (`tiempo_extra.crear`, `.corregir`, `.cancelar`).
class TiemposExtraRepositorioHttp {
  const TiemposExtraRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String resto) => CompanyRuta.de(empresaId, resto);

  /// La más reciente primero. Las fechas son inclusivas.
  Future<Result<PaginaDeTiemposExtra>> lista(
    String empresaId, {
    DiaDeNegocio? desde,
    DiaDeNegocio? hasta,
    String? servicioId,
    OrigenDeTiempoExtra? origen,
    EstadoDeTiempoExtra? estado,
    String? ausenteId,
    String? cursor,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/overtime'),
      query: sinNulos({
        'from': desde?.enTexto,
        'to': hasta?.enTexto,
        'serviceId': servicioId,
        'origin': origen?.codigo,
        'status': estado?.codigo,
        'absentEmployeeId': ausenteId,
        'cursor': cursor,
      }),
    ),
    'los tiempos extra',
    PaginaDeTiemposExtra.deJson,
  );

  /// Sólo cuenta los registrados.
  Future<Result<ResumenDeTiemposExtra>> resumen(
    String empresaId, {
    DiaDeNegocio? desde,
    DiaDeNegocio? hasta,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/overtime/summary'),
      query: sinNulos({'from': desde?.enTexto, 'to': hasta?.enTexto}),
    ),
    'el resumen de tiempos extra',
    ResumenDeTiemposExtra.deJson,
  );

  /// Con [servicioId], también sus vacantes abiertas el día [dia].
  Future<Result<OpcionesDeTiempoExtra>> opciones(
    String empresaId, {
    String? servicioId,
    DiaDeNegocio? dia,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/overtime/options'),
      query: sinNulos({'serviceId': servicioId, 'on': dia?.enTexto}),
    ),
    'lo que se puede elegir',
    OpcionesDeTiempoExtra.deJson,
  );

  Future<Result<DetalleDeTiempoExtra>> detalle(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/overtime/$id')),
    'el tiempo extra',
    DetalleDeTiempoExtra.deJson,
  );

  Future<Result<List<EventoDeTiempoExtra>>> historial(String empresaId, String id) async {
    final respuesta = await _api.get(_ruta(empresaId, '/overtime/$id/history'));
    final enItems = leerUno(respuesta, 'el historial', EventoDeTiempoExtra.listaDeJson);

    // PUEDE VENIR COMO LISTA SUELTA o dentro de `items`.
    return enItems is Ok
        ? enItems
        : leerLista(respuesta, 'el historial', EventoDeTiempoExtra.deJson);
  }

  /// Pide `tiempo_extra.crear`. Contesta el detalle.
  Future<Result<DetalleDeTiempoExtra>> registrar(
    String empresaId,
    TiempoExtraPorGuardar datos,
  ) async => leerUno(
    await _api.post(_ruta(empresaId, '/overtime'), json: datos.enJson),
    'el tiempo extra',
    DetalleDeTiempoExtra.deJson,
  );

  /// Pide `tiempo_extra.corregir`. Con la versión que se leyó: si alguien más lo movió, 409.
  Future<Result<DetalleDeTiempoExtra>> corregir(
    String empresaId,
    String id,
    TiempoExtraPorGuardar datos, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/overtime/$id/correct'),
      json: {...datos.enJson, 'version': version, 'reason': motivo.trim()},
    ),
    'el tiempo extra',
    DetalleDeTiempoExtra.deJson,
  );

  /// Pide `tiempo_extra.cancelar`. Cancela también todos sus egresos.
  Future<Result<DetalleDeTiempoExtra>> cancelar(
    String empresaId,
    String id, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/overtime/$id/cancel'),
      json: {'version': version, 'reason': motivo.trim()},
    ),
    'el tiempo extra',
    DetalleDeTiempoExtra.deJson,
  );
}

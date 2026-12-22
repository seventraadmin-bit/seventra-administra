import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/eventos.dart';

/// **EVENTUALES** (12A), contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Ver pide `PermisoCompany.eventualesVer`; registrar, `eventualesCrear`; corregir, `eventualesCorregir`; cancelar,
/// `eventualesCancelar`; los cobros, `eventualesCobrar`; la factura y sus archivos, `eventualesFacturar`.
/// 🚫 No hay borrar: se cancela con motivo.
class EventualesRepositorioHttp {
  const EventualesRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String resto) => CompanyRuta.de(empresaId, resto);

  static String _mes(DateTime mes) => '${mes.year.toString().padLeft(4, '0')}-${mes.month.toString().padLeft(2, '0')}';

  Future<Result<ListaDeEventos>> eventos(
    String empresaId, {
    required DateTime mes,
    bool cancelados = false,
    String? buscar,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/service-events'),
      query: {
        'month': _mes(mes),
        'status': cancelados ? 'cancelados' : 'vigentes',
        if (buscar?.trim().isNotEmpty ?? false) 'q': buscar!.trim(),
      },
    ),
    'los eventos',
    ListaDeEventos.deJson,
  );

  Future<Result<DetalleDeEvento>> evento(String empresaId, String id) async =>
      leerUno(await _api.get(_ruta(empresaId, '/service-events/$id')), 'el evento', DetalleDeEvento.deJson);

  Future<Result<List<SucesoDeEvento>>> historial(String empresaId, String id) async => leerLista(
    await _api.get(_ruta(empresaId, '/service-events/$id/history')),
    'el historial',
    SucesoDeEvento.deJson,
  );

  Future<Result<OpcionesDeEvento>> opciones(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/service-events/options')),
    'lo que se puede elegir',
    OpcionesDeEvento.deJson,
  );

  Future<Result<AntesDeCancelar>> antesDeCancelar(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/service-events/$id/cancellation')),
    'lo que pasaría al cancelarlo',
    AntesDeCancelar.deJson,
  );

  /// Con anticipo, entra a su cuenta como ingreso ING-….
  Future<Result<DetalleDeEvento>> registrar(String empresaId, EventoPorGuardar e) async => leerUno(
    await _api.post(_ruta(empresaId, '/service-events'), json: e.json),
    'el evento',
    DetalleDeEvento.deJson,
  );

  Future<Result<DetalleDeEvento>> corregir(
    String empresaId,
    String id,
    EventoPorGuardar e, {
    required int version,
    String? motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/service-events/$id/correct'),
      json: {
        ...e.json..remove('advance'),
        'version': version,
        if (motivo?.trim().isNotEmpty ?? false) 'reason': motivo!.trim(),
      },
    ),
    'el evento',
    DetalleDeEvento.deJson,
  );

  Future<Result<DetalleDeEvento>> cobrar(String empresaId, String id, CobroPorGuardar c, {required int version}) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/service-events/$id/payments'), json: {...c.json, 'version': version}),
        'el evento',
        DetalleDeEvento.deJson,
      );

  Future<Result<DetalleDeEvento>> cancelarCobro(
    String empresaId,
    String id,
    String cobroId, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/service-events/$id/payments/$cobroId/cancel'),
      json: {'version': version, 'reason': motivo.trim()},
    ),
    'el evento',
    DetalleDeEvento.deJson,
  );

  Future<Result<DetalleDeEvento>> facturar(
    String empresaId,
    String id, {
    required int version,
    required String folio,
    String? uuid,
    required String dia,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/service-events/$id/invoice'),
      json: {
        'version': version,
        'folio': folio.trim(),
        if (uuid?.trim().isNotEmpty ?? false) 'uuid': uuid!.trim(),
        'issuedOn': dia,
      },
    ),
    'el evento',
    DetalleDeEvento.deJson,
  );

  Future<Result<DetalleDeEvento>> cancelarFactura(String empresaId, String id, {required int version, required String motivo}) async =>
      leerUno(
        await _api.post(
          _ruta(empresaId, '/service-events/$id/invoice/cancel'),
          json: {'version': version, 'reason': motivo.trim()},
        ),
        'el evento',
        DetalleDeEvento.deJson,
      );

  /// [regresar]: cada cobro vigente regresa con un egreso de su misma cuenta; si no, lo cobrado se queda.
  Future<Result<DetalleDeEvento>> cancelar(
    String empresaId,
    String id, {
    required int version,
    required String motivo,
    required bool regresar,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/service-events/$id/cancel'),
      json: {'version': version, 'reason': motivo.trim(), 'refundPayments': regresar},
    ),
    'el evento',
    DetalleDeEvento.deJson,
  );

  /// Un .xml es el XML; si no, el PDF (o su foto). El nuevo sustituye al de su clase.
  Future<Result<DetalleDeEvento>> subirFactura(String empresaId, String id, ArchivoElegido archivo) async => leerUno(
    await _api.postMultipart(
      _ruta(empresaId, '/service-events/$id/files'),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
    ),
    'el evento',
    DetalleDeEvento.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarArchivo(String empresaId, String id, ArchivoDeEvento a) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/service-events/$id/files/${a.id}/content')),
    nombre: a.nombre,
    tipo: a.tipoDeContenido,
  );
}

import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/complemento.dart';
import '../modelos/emision.dart';
import 'leer_respuesta.dart';

/// Los complementos de pago, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// No hay borrado: se cancela y se conserva. Cada acto contesta **el complemento completo como
/// quedó**.
class ComplementosRepositorioHttp {
  const ComplementosRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, [String resto = '']) =>
      CompanyRuta.de(empresaId, '/billing/complements$resto');

  Future<Result<PaginaDe<PagoPorComplementar>>> pendientes({
    required String empresaId,
    required VistaDeComplementos vista,
    String? cursor,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/pending'),
      query: sinNulos({'clientId': vista.clienteId, 'q': vista.texto, 'cursor': cursor}),
    ),
    'los pagos por complementar',
    (json) => PaginaDe.deJson(json, PagoPorComplementar.deJson),
  );

  /// Los registrados o los cancelados, según [vista].
  Future<Result<PaginaDe<Complemento>>> listar({
    required String empresaId,
    required VistaDeComplementos vista,
    String? cursor,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId),
      query: sinNulos({
        'state': vista.lista.codigo,
        'clientId': vista.clienteId,
        'month': vista.mes?.enTexto,
        'q': vista.texto,
        'cursor': cursor,
      }),
    ),
    'los complementos',
    (json) => PaginaDe.deJson(json, Complemento.deJson),
  );

  Future<Result<int>> cuantosFaltan({required String empresaId, String? clienteId}) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/summary'), query: sinNulos({'clientId': clienteId})),
        'cuántos faltan',
        (json) => json['pending'] as int,
      );

  Future<Result<DetalleDeComplemento>> ver({
    required String empresaId,
    required String complementoId,
  }) async => leerUno(
    await _api.get(_ruta(empresaId, '/$complementoId')),
    'el complemento',
    DetalleDeComplemento.deJson,
  );

  Future<Result<List<SucesoDelDocumento>>> historial({
    required String empresaId,
    required String complementoId,
  }) async => leerLista(
    await _api.get(_ruta(empresaId, '/$complementoId/history')),
    'lo que ha pasado con el complemento',
    SucesoDelDocumento.deJson,
  );

  /// No guarda nada: ni el archivo.
  Future<Result<ComplementoLeido>> leerXml({
    required String empresaId,
    required String pagoId,
    required ArchivoElegido archivo,
  }) async => leerUno(
    await _api.postMultipart(
      _ruta(empresaId, '/read-xml'),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
      otrosCampos: {'paymentId': pagoId},
    ),
    'lo que dice el complemento',
    ComplementoLeido.deJson,
  );

  // =========================================================================
  // Los actos
  // =========================================================================

  Future<Result<DetalleDeComplemento>> _mandar(
    String empresaId,
    String resto,
    Map<String, Object?> cuerpo,
  ) async => leerUno(
    await _api.post(_ruta(empresaId, resto), json: cuerpo),
    'el complemento',
    DetalleDeComplemento.deJson,
  );

  /// El pago queda bloqueado.
  Future<Result<DetalleDeComplemento>> registrar({
    required String empresaId,
    required PagoPorComplementar pago,
    required String folioFiscal,
    required String? serie,
    required String? folio,
    required DiaDeNegocio timbrado,
    required int importeMenores,
    required String? observaciones,
  }) => _mandar(empresaId, '', {
    'paymentId': pago.pagoId,
    'expectedVersion': pago.version,
    'uuid': folioFiscal,
    'series': serie,
    'folio': folio,
    'stampedOn': timbrado.enTexto,
    'amountMinor': importeMenores,
    'notes': observaciones,
  });

  Future<Result<DetalleDeComplemento>> corregir({
    required String empresaId,
    required Complemento complemento,
    required DatosCorregibles datos,
    required String motivo,
  }) => _mandar(empresaId, '/${complemento.id}/correct', {
    'expectedVersion': complemento.version,
    'reason': motivo,
    'series': datos.serie,
    'folio': datos.folio,
    'stampedOn': datos.timbrado.enTexto,
    'notes': datos.observaciones,
  });

  /// El pago se desbloquea y vuelve a quedar pendiente.
  Future<Result<DetalleDeComplemento>> cancelar({
    required String empresaId,
    required Complemento complemento,
    required String motivo,
  }) => _mandar(empresaId, '/${complemento.id}/cancel', {
    'expectedVersion': complemento.version,
    'reason': motivo,
  });

  // =========================================================================
  // Sus archivos
  // =========================================================================

  /// Con [reemplaza] el anterior se conserva, y lleva [motivo].
  Future<Result<DetalleDeComplemento>> subirArchivo({
    required String empresaId,
    required String complementoId,
    required ClaseDeArchivo clase,
    required ArchivoElegido archivo,
    String? reemplaza,
    String? motivo,
  }) async => leerUno(
    await _api.postMultipart(
      _ruta(
        empresaId,
        reemplaza == null
            ? '/$complementoId/files'
            : '/$complementoId/files/$reemplaza/replace',
      ),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
      otrosCampos: {
        'category': clase.codigo,
        if (motivo != null) 'reason': motivo,
      },
    ),
    'el complemento',
    DetalleDeComplemento.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarArchivo({
    required String empresaId,
    required String complementoId,
    required ArchivoDelDocumento archivo,
  }) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/$complementoId/files/${archivo.id}/content')),
    nombre: archivo.nombre,
    tipo: archivo.tipo,
  );
}

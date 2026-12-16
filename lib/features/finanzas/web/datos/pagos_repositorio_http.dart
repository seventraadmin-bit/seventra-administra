import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../modelos/emision.dart';
import '../modelos/pago.dart';
import 'leer_respuesta.dart';

/// Los pagos de los clientes, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// No hay borrado: un pago se cancela y se conserva. Cada acto manda su versión y contesta **el
/// pago completo como quedó**.
class PagosRepositorioHttp {
  const PagosRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, [String resto = '']) =>
      CompanyRuta.de(empresaId, '/billing/payments$resto');

  Future<Result<PaginaDePagos>> listar({
    required String empresaId,
    required VistaDePagos vista,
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
    'los pagos',
    PaginaDePagos.deJson,
  );

  /// Uno por moneda; el de pesos va primero y siempre está.
  Future<Result<List<PagosPorMoneda>>> totales({
    required String empresaId,
    required VistaDePagos vista,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/summary'),
      query: sinNulos({'clientId': vista.clienteId, 'month': vista.mes?.enTexto}),
    ),
    'los totales',
    (json) => [
      for (final c in json['currencies'] as List)
        PagosPorMoneda.deJson(c as Map<String, dynamic>),
    ],
  );

  Future<Result<LoQueSePuedePagar>> loQueSePuedePagar({
    required String empresaId,
    required String clienteId,
  }) async => leerUno(
    await _api.get(_ruta(empresaId, '/payable'), query: {'clientId': clienteId}),
    'lo que debe el cliente',
    LoQueSePuedePagar.deJson,
  );

  Future<Result<DetalleDePago>> ver({
    required String empresaId,
    required String pagoId,
  }) async =>
      leerUno(await _api.get(_ruta(empresaId, '/$pagoId')), 'el pago', DetalleDePago.deJson);

  Future<Result<List<SucesoDelDocumento>>> historial({
    required String empresaId,
    required String pagoId,
  }) async => leerLista(
    await _api.get(_ruta(empresaId, '/$pagoId/history')),
    'lo que ha pasado con el pago',
    SucesoDelDocumento.deJson,
  );

  // =========================================================================
  // Los actos
  // =========================================================================

  Future<Result<DetalleDePago>> _mandar(
    String empresaId,
    String resto,
    Map<String, Object?> cuerpo,
  ) async =>
      leerUno(await _api.post(_ruta(empresaId, resto), json: cuerpo), 'el pago', DetalleDePago.deJson);

  static Map<String, Object?> _datos(DatosDePago d) => {
    'amountMinor': d.importeMenores,
    'receivedOn': d.recibido.enTexto,
    'form': d.forma.codigo,
    'bankAccountId': d.entroA,
    'reference': d.referencia,
    'notes': d.observaciones,
  };

  static List<Map<String, Object>> _reparto(Map<String, int> reparto) => [
    for (final MapEntry(:key, :value) in reparto.entries)
      {'receivableId': key, 'amountMinor': value},
  ];

  /// [reparto] es cuánto va a cada cuenta; puede sumar menos de lo recibido.
  Future<Result<DetalleDePago>> registrar({
    required String empresaId,
    required String clienteId,
    required String moneda,
    required DatosDePago datos,
    required Map<String, int> reparto,
  }) => _mandar(empresaId, '', {
    'clientId': clienteId,
    'currency': moneda,
    ..._datos(datos),
    'applications': _reparto(reparto),
  });

  /// [reparto] es lo que **se suma** a cada cuenta.
  Future<Result<DetalleDePago>> aplicar({
    required String empresaId,
    required DineroSinAplicar dinero,
    required Map<String, int> reparto,
  }) => _mandar(empresaId, '/${dinero.pagoId}/apply', {
    'expectedVersion': dinero.version,
    'applications': _reparto(reparto),
  });

  /// [reparto] es **el reparto completo** como debe quedar.
  Future<Result<DetalleDePago>> corregir({
    required String empresaId,
    required Pago pago,
    required DatosDePago datos,
    required Map<String, int> reparto,
    required String motivo,
  }) => _mandar(empresaId, '/${pago.id}/correct', {
    'expectedVersion': pago.version,
    'reason': motivo,
    ..._datos(datos),
    'applications': _reparto(reparto),
  });

  /// La cuenta vuelve a deber y el dinero queda sin aplicar.
  Future<Result<DetalleDePago>> quitar({
    required String empresaId,
    required Pago pago,
    required AplicacionDePago aplicacion,
    required String motivo,
  }) => _mandar(empresaId, '/${pago.id}/applications/${aplicacion.id}/remove', {
    'expectedVersion': pago.version,
    'reason': motivo,
  });

  Future<Result<DetalleDePago>> cancelar({
    required String empresaId,
    required Pago pago,
    required String motivo,
  }) => _mandar(empresaId, '/${pago.id}/cancel', {
    'expectedVersion': pago.version,
    'reason': motivo,
  });

  // =========================================================================
  // El comprobante
  // =========================================================================

  /// Con [reemplaza], el anterior se conserva.
  Future<Result<DetalleDePago>> subirComprobante({
    required String empresaId,
    required String pagoId,
    required ArchivoElegido archivo,
    String? reemplaza,
  }) async => leerUno(
    await _api.postMultipart(
      _ruta(
        empresaId,
        reemplaza == null ? '/$pagoId/receipt' : '/$pagoId/receipt/$reemplaza/replace',
      ),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
    ),
    'el pago',
    DetalleDePago.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarComprobante({
    required String empresaId,
    required String pagoId,
    required ComprobanteDePago comprobante,
  }) async {
    final respuesta = await _api.getBytes(
      _ruta(empresaId, '/$pagoId/receipt/${comprobante.id}/content'),
    );

    return respuesta.when(
      failure: Result.failure,
      ok: (r) => switch (r.bytes) {
        _ when !r.esExitosa => Result.failure(ApiErrorParser.interpretar(r)),
        final bytes? => Result.ok(
          ArchivoParaAbrir(
            nombre: comprobante.nombre,
            tipo: comprobante.tipo ?? 'application/octet-stream',
            bytes: bytes,
          ),
        ),
        null => const Result.failure(
          ApiJsonInvalidoFailure('El servidor devolvió el archivo sin contenido.'),
        ),
      },
    );
  }
}

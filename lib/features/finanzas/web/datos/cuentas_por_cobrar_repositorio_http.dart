import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/emision.dart';
import 'leer_respuesta.dart';

/// Las cuentas por cobrar, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// No hay cómo crear una: nacen al registrar la emisión de un documento. Cada acto manda su
/// versión y contesta **la cuenta como quedó**.
class CuentasPorCobrarRepositorioHttp {
  const CuentasPorCobrarRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, [String resto = '']) =>
      CompanyRuta.de(empresaId, '/billing/receivables$resto');

  Future<Result<PaginaDeCuentas>> listar({
    required String empresaId,
    required VistaDeCuentas vista,
    String? cursor,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId),
      query: sinNulos({
        'state': vista.lista.codigo,
        'clientId': vista.clienteId,
        'q': vista.texto,
        'cursor': cursor,
      }),
    ),
    'las cuentas por cobrar',
    PaginaDeCuentas.deJson,
  );

  /// Una por moneda; la de pesos va primero y siempre está.
  Future<Result<List<Cartera>>> cartera({
    required String empresaId,
    String? clienteId,
  }) async => leerUno(
    await _api.get(_ruta(empresaId, '/summary'), query: sinNulos({'clientId': clienteId})),
    'los totales',
    (json) => [
      for (final c in json['currencies'] as List) Cartera.deJson(c as Map<String, dynamic>),
    ],
  );

  Future<Result<DetalleDeCuenta>> ver({
    required String empresaId,
    required String cuentaId,
  }) async => leerUno(
    await _api.get(_ruta(empresaId, '/$cuentaId')),
    'la cuenta',
    DetalleDeCuenta.deJson,
  );

  Future<Result<List<SucesoDelDocumento>>> historial({
    required String empresaId,
    required String cuentaId,
  }) async => leerLista(
    await _api.get(_ruta(empresaId, '/$cuentaId/history')),
    'lo que ha pasado con la cuenta',
    SucesoDelDocumento.deJson,
  );

  // =========================================================================
  // Los actos
  // =========================================================================

  Future<Result<CuentaPorCobrar>> _acto(
    String empresaId,
    CuentaPorCobrar c,
    String acto,
    String motivo, [
    Map<String, Object?> cuerpo = const {},
  ]) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/${c.id}/$acto'),
      json: {'expectedVersion': c.version, 'reason': motivo, ...cuerpo},
    ),
    'la cuenta',
    CuentaPorCobrar.deJson,
  );

  Future<Result<CuentaPorCobrar>> prometer(
    String empresaId,
    CuentaPorCobrar c, {
    required DiaDeNegocio fecha,
    required String loQueDijo,
  }) => _acto(empresaId, c, 'promise', loQueDijo, {'promisedOn': fecha.enTexto});

  Future<Result<CuentaPorCobrar>> quitarPromesa(
    String empresaId,
    CuentaPorCobrar c, {
    required String motivo,
  }) => _acto(empresaId, c, 'promise/remove', motivo);

  /// Sin [observaciones], **se borran**.
  Future<Result<CuentaPorCobrar>> corregir(
    String empresaId,
    CuentaPorCobrar c, {
    required DiaDeNegocio vence,
    required String? observaciones,
    required String motivo,
  }) => _acto(empresaId, c, 'correct', motivo, {
    'dueOn': vence.enTexto,
    'notes': observaciones,
  });

  /// Con [vaOtraFactura], la agenda vuelve a proponer sus días.
  Future<Result<CuentaPorCobrar>> cancelar(
    String empresaId,
    CuentaPorCobrar c, {
    required bool vaOtraFactura,
    required String motivo,
  }) => _acto(empresaId, c, 'cancel', motivo, {'invoiceAgain': vaOtraFactura});
}

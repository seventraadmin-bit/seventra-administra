import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../../../finanzas/web/modelos/finanzas.dart';
import '../modelos/descuento.dart';

/// **PRÉSTAMOS Y DESCUENTOS AL PERSONAL** (Nómina 8D), contra la API. **Devuelve `Result`, nunca
/// lanza.**
///
/// Ver la lista, el detalle, la vista previa del plan y lo que debe quien se da de baja pide
/// `descuentos.ver`; registrar, `descuentos.crear`; corregir, reprogramar y abonar,
/// `descuentos.corregir`; cancelar el saldo o un abono, `descuentos.cancelar`. 🚫 No hay
/// borrar: se cancela con motivo.
class DescuentosRepositorioHttp {
  const DescuentosRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String resto) => CompanyRuta.de(empresaId, resto);

  /// Los de un estado, el más reciente primero, con el resumen de la pestaña.
  Future<Result<ListaDeDescuentos>> lista(
    String empresaId, {
    EstadoDeDescuento estado = EstadoDeDescuento.activo,
    String? empleadoId,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/deductions'),
      query: sinNulos({'status': estado.codigo, 'employeeId': empleadoId}),
    ),
    'los préstamos y descuentos',
    ListaDeDescuentos.deJson,
  );

  /// Cómo quedaría el plan, sin guardar nada. Sin [empiezaEn], desde su siguiente nómina.
  Future<Result<PlanPropuesto>> vistaPrevia(
    String empresaId, {
    required String empleadoId,
    required int importeMenores,
    required int pagos,
    DiaDeNegocio? empiezaEn,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/deductions/preview'),
      query: sinNulos({
        'employeeId': empleadoId,
        'amountMinor': '$importeMenores',
        'installments': '$pagos',
        'startsOn': empiezaEn?.enTexto,
      }),
    ),
    'cómo quedaría el plan',
    PlanPropuesto.deJson,
  );

  /// Lo que debe quien se va a dar de baja.
  Future<Result<SaldosParaLaBaja>> paraLaBaja(String empresaId, String empleadoId) async => leerUno(
    await _api.get(_ruta(empresaId, '/employees/$empleadoId/deductions/at-termination')),
    'lo que debe',
    SaldosParaLaBaja.deJson,
  );

  Future<Result<DetalleDeDescuento>> detalle(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/deductions/$id')),
    'el descuento',
    DetalleDeDescuento.deJson,
  );

  /// Lo más reciente primero.
  Future<Result<List<SucesoDeDescuento>>> historial(String empresaId, String id) async => leerLista(
    await _api.get(_ruta(empresaId, '/deductions/$id/history')),
    'el historial',
    SucesoDeDescuento.deJson,
  );

  /// Las personas activas y las cuentas de Finanzas con su saldo.
  ///
  /// Las personas salen de las opciones de tiempos extra, que piden ver Personal. **Las cuentas
  /// salen de `/deductions/accounts`**, que pide registrar o corregir descuentos: así no hace
  /// falta ningún permiso de Finanzas ni de tiempos extra. Si no llegan, la lista queda vacía y el
  /// cuadro lo dice.
  Future<Result<ParaElegirDescuento>> paraElegir(String empresaId) async {
    final (deOpciones, deCuentas) = await (
      _api.get(_ruta(empresaId, '/overtime/options')),
      _api.get(_ruta(empresaId, '/deductions/accounts')),
    ).wait;

    final personas = leerUno(deOpciones, 'lo que se puede elegir', ParaElegirDescuento.personasDeJson);
    final cuentas = leerLista(deCuentas, 'las cuentas', CuentaFinanciera.deJson).when(
      ok: (c) => [for (final x in c) if (x.activa && !x.faltaElSaldoInicial) x],
      failure: (_) => const <CuentaFinanciera>[],
    );

    return personas.when(
      ok: (p) => Result.ok(ParaElegirDescuento(personas: p, cuentas: cuentas)),
      failure: Result.failure,
    );
  }

  /// Pide `descuentos.crear`. Contesta el detalle.
  Future<Result<DetalleDeDescuento>> registrar(String empresaId, DescuentoPorGuardar datos) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/deductions'), json: datos.enJson),
        'el descuento',
        DetalleDeDescuento.deJson,
      );

  /// Pide `descuentos.corregir`. Con la versión que se leyó: si alguien más lo movió, 409.
  Future<Result<DetalleDeDescuento>> corregir(
    String empresaId,
    String id,
    CorreccionDeDescuento datos, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/deductions/$id/correct', {
    ...datos.enJson,
    'version': version,
    'reason': motivo.trim(),
  });

  /// Pide `descuentos.corregir`. Reparte de nuevo lo que falta.
  Future<Result<DetalleDeDescuento>> reprogramar(
    String empresaId,
    String id, {
    required int version,
    required String motivo,
    required int pagos,
    DiaDeNegocio? empiezaEn,
  }) => _acto(empresaId, '/deductions/$id/reschedule', {
    'version': version,
    'reason': motivo.trim(),
    'installments': pagos,
    if (empiezaEn case final e?) 'startsOn': e.enTexto,
  });

  /// Pide `descuentos.corregir`. Es un ingreso en Finanzas.
  Future<Result<DetalleDeDescuento>> abonar(
    String empresaId,
    String id,
    AbonoPorGuardar abono, {
    required int version,
  }) => _acto(empresaId, '/deductions/$id/payments', {'version': version, ...abono.enJson});

  /// Pide `descuentos.corregir`. La fecha, cómo, la cuenta o la nota; nunca el importe.
  Future<Result<DetalleDeDescuento>> corregirAbono(
    String empresaId,
    String id,
    String abonoId,
    AbonoPorGuardar abono, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/deductions/$id/payments/$abonoId/correct', {
    'version': version,
    'reason': motivo.trim(),
    ...abono.enJson,
  });

  /// Pide `descuentos.cancelar`. Cancela también su ingreso: lo que pagaba vuelve a deberse.
  Future<Result<DetalleDeDescuento>> cancelarAbono(
    String empresaId,
    String id,
    String abonoId, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/deductions/$id/payments/$abonoId/cancel', {
    'version': version,
    'reason': motivo.trim(),
  });

  /// Pide `descuentos.cancelar`. Deja de cobrar lo que falta; no tiene regreso.
  Future<Result<DetalleDeDescuento>> cancelar(
    String empresaId,
    String id, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/deductions/$id/cancel', {'version': version, 'reason': motivo.trim()});

  Future<Result<DetalleDeDescuento>> _acto(
    String empresaId,
    String resto,
    Map<String, Object?> cuerpo,
  ) async => leerUno(
    await _api.post(_ruta(empresaId, resto), json: cuerpo),
    'el descuento',
    DetalleDeDescuento.deJson,
  );
}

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

  // -------------------------------------------------------------------------
  // 12B · el personal, sus turnos, sus pagos y los otros costos
  // -------------------------------------------------------------------------

  Future<Result<DetalleDeEvento>> _acto(String empresaId, String id, String resto, Map<String, dynamic> json) async =>
      leerUno(await _api.post(_ruta(empresaId, '/service-events/$id$resto'), json: json), 'el evento', DetalleDeEvento.deJson);

  /// Los turnos de un empleado en otros eventos, del día antes al día después de éste.
  Future<Result<List<TurnoEnOtroEvento>>> agendaDelEmpleado(String empresaId, String id, String empleadoId) async => leerLista(
    await _api.get(_ruta(empresaId, '/service-events/$id/employee-schedule'), query: {'employeeId': empleadoId}),
    'sus otros turnos',
    TurnoEnOtroEvento.deJson,
  );

  Future<Result<DetalleDeEvento>> agregarPersona(String empresaId, String id, PersonaPorGuardar p, {required int version}) =>
      _acto(empresaId, id, '/staff', {...p.json, 'version': version});

  /// Un turno pagado no cambia; los turnos por pagar que ya no vienen se cancelan.
  Future<Result<DetalleDeEvento>> corregirPersona(
    String empresaId,
    String id,
    String personaId,
    PersonaPorGuardar p, {
    required int version,
    String? motivo,
  }) => _acto(empresaId, id, '/staff/$personaId/correct', {
    ...p.json,
    'version': version,
    if (motivo?.trim().isNotEmpty ?? false) 'reason': motivo!.trim(),
  });

  Future<Result<DetalleDeEvento>> quitarPersona(
    String empresaId,
    String id,
    String personaId, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, id, '/staff/$personaId/cancel', {'version': version, 'reason': motivo.trim()});

  Future<Result<DetalleDeEvento>> cancelarTurno(
    String empresaId,
    String id,
    String personaId,
    String turnoId, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, id, '/staff/$personaId/shifts/$turnoId/cancel', {'version': version, 'reason': motivo.trim()});

  /// A cada persona, todos sus turnos por pagar, con un egreso suyo.
  Future<Result<DetalleDeEvento>> pagarAlPersonal(
    String empresaId,
    String id,
    List<String> personas,
    PagoPorGuardar pago, {
    required int version,
  }) => _acto(empresaId, id, '/staff-payments', {...pago.json, 'staffIds': personas, 'version': version});

  /// Un pago al personal o de un costo: su egreso se cancela y vuelve a «Por pagar».
  Future<Result<DetalleDeEvento>> revertirPago(
    String empresaId,
    String id,
    String pagoId, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, id, '/staff-payments/$pagoId/revert', {'version': version, 'reason': motivo.trim()});

  Future<Result<DetalleDeEvento>> agregarCosto(String empresaId, String id, CostoPorGuardar c, {required int version}) =>
      _acto(empresaId, id, '/costs', {...c.json, 'version': version});

  Future<Result<DetalleDeEvento>> corregirCosto(
    String empresaId,
    String id,
    String costoId,
    CostoPorGuardar c, {
    required int version,
    String? motivo,
  }) => _acto(empresaId, id, '/costs/$costoId/correct', {
    ...c.json,
    'version': version,
    if (motivo?.trim().isNotEmpty ?? false) 'reason': motivo!.trim(),
  });

  Future<Result<DetalleDeEvento>> cancelarCosto(
    String empresaId,
    String id,
    String costoId, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, id, '/costs/$costoId/cancel', {'version': version, 'reason': motivo.trim()});

  Future<Result<DetalleDeEvento>> pagarCosto(
    String empresaId,
    String id,
    String costoId,
    PagoPorGuardar pago, {
    required int version,
  }) => _acto(empresaId, id, '/costs/$costoId/pay', {...pago.json, 'version': version});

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

  /// El recibo en PDF de un pago al personal, para que lo firme quien lo recibió.
  Future<Result<ArchivoParaAbrir>> bajarRecibo(String empresaId, String id, PagoDeEvento pago) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/service-events/$id/staff-payments/${pago.id}/receipt.pdf')),
    nombre: 'recibo-${pago.egreso.folio}.pdf',
    tipo: 'application/pdf',
  );

  /// 12C · la hoja del evento, sin dinero.
  Future<Result<ArchivoParaAbrir>> bajarHoja(String empresaId, Evento e) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/service-events/${e.id}/sheet.pdf')),
    nombre: 'hoja-${e.folio}.pdf',
    tipo: 'application/pdf',
  );

  /// 12C · lo que suena en la campana.
  Future<Result<EventosPorAtender>> porAtender(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/service-events/pending')),
    'los eventos por atender',
    EventosPorAtender.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarArchivo(String empresaId, String id, ArchivoDeEvento a) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/service-events/$id/files/${a.id}/content')),
    nombre: a.nombre,
    tipo: a.tipoDeContenido,
  );
}

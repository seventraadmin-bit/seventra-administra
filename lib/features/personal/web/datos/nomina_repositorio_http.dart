import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/nomina.dart';

/// **NÓMINA 8A y 8B**, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Ver pide `payroll.read`; cambiar cómo se paga y quién va en cada calendario,
/// `nomina.configurar`; generar una nómina, `nomina.crear`; revisarla y actualizarla desde
/// Personal, `nomina.modificar`; cerrarla, `payroll.close`; corregir una cerrada,
/// `nomina.corregir`; cancelarla, `nomina.cancelar`.
class NominaRepositorioHttp {
  const NominaRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String resto) =>
      CompanyRuta.de(empresaId, '/payroll$resto');

  // --- Cómo pagas ----------------------------------------------------------

  /// Los activos; con [cancelados], sólo los cancelados.
  Future<Result<ComoPagas>> comoPagas(String empresaId, {bool cancelados = false}) async =>
      leerUno(
        await _api.get(
          _ruta(empresaId, '/calendars'),
          query: sinNulos({'status': cancelados ? 'cancelado' : null}),
        ),
        'los calendarios de pago',
        ComoPagas.deJson,
      );

  /// Los próximos cuatro pagos con esas reglas, sin guardar nada.
  Future<Result<List<PeriodoDeNomina>>> probarFechas(
    String empresaId,
    ReglasDeCalendario reglas,
  ) async => leerUno(
    await _api.post(_ruta(empresaId, '/calendars/preview'), json: reglas.enJson),
    'las fechas de pago',
    (j) => [
      for (final p in (j['periods'] as List? ?? const []))
        if (p is Map<String, dynamic>) PeriodoDeNomina.deJson(p),
    ],
  );

  Future<Result<CalendarioDeNomina>> crear(String empresaId, ReglasDeCalendario reglas) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/calendars'), json: reglas.enJson),
        'el calendario',
        CalendarioDeNomina.deJson,
      );

  /// Con la versión que se leyó: si alguien más lo cambió, 409.
  Future<Result<CalendarioDeNomina>> corregir(
    String empresaId,
    String id,
    ReglasDeCalendario reglas, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/calendars/$id/correct'),
      json: {...reglas.enJson, 'version': version, 'reason': motivo.trim()},
    ),
    'el calendario',
    CalendarioDeNomina.deJson,
  );

  Future<Result<CalendarioDeNomina>> cancelar(
    String empresaId,
    String id, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/calendars/$id/cancel'),
      json: {'version': version, 'reason': motivo.trim()},
    ),
    'el calendario',
    CalendarioDeNomina.deJson,
  );

  // --- Quién va en cada calendario -----------------------------------------

  Future<Result<List<PersonaEnCalendario>>> personas(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/people')),
    'las personas',
    PersonaEnCalendario.deJson,
  );

  /// Cada una empieza en el nuevo el día después de lo que ya se le generó.
  Future<Result<List<CambioDeCalendario>>> asignar(
    String empresaId, {
    required String calendarioId,
    required List<String> empleados,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/people/assign'),
      json: {'calendarId': calendarioId, 'employeeIds': empleados},
    ),
    'el cambio de calendario',
    CambioDeCalendario.listaDeJson,
  );

  // --- Las nóminas ---------------------------------------------------------

  Future<Result<ResumenDeNomina>> resumen(String empresaId, {int? anio}) async => leerUno(
    await _api.get(_ruta(empresaId, '/summary'), query: sinNulos({'year': anio?.toString()})),
    'el resumen de la nómina',
    ResumenDeNomina.deJson,
  );

  /// Sin [estado], todas menos las canceladas.
  Future<Result<List<NominaDeLaLista>>> lista(
    String empresaId, {
    EstadoDeNomina? estado,
    String? calendarioId,
    int? anio,
  }) async => leerLista(
    await _api.get(
      _ruta(empresaId, '/payrolls'),
      query: sinNulos({
        'status': estado?.codigo,
        'calendarId': calendarioId,
        'year': anio?.toString(),
      }),
    ),
    'las nóminas',
    NominaDeLaLista.deJson,
  );

  Future<Result<DetalleDeNomina>> detalle(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/payrolls/$id')),
    'la nómina',
    DetalleDeNomina.deJson,
  );

  /// Los periodos de un calendario y si ya tienen nómina.
  Future<Result<List<PeriodoDeNomina>>> periodos(String empresaId, String calendarioId) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/calendars/$calendarioId/periods')),
        'los periodos',
        (j) => [
          for (final p in (j['periods'] as List? ?? const []))
            if (p is Map<String, dynamic>) PeriodoDeNomina.deJson(p),
        ],
      );

  /// Lo que saldría al generar, sin guardar nada.
  Future<Result<ArmadoDeNomina>> armar(
    String empresaId, {
    required String calendarioId,
    required DiaDeNegocio inicio,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/payrolls/preview'),
      query: {'calendarId': calendarioId, 'periodStart': inicio.enTexto},
    ),
    'la nómina',
    ArmadoDeNomina.deJson,
  );

  Future<Result<DetalleDeNomina>> generar(
    String empresaId, {
    required String calendarioId,
    required DiaDeNegocio inicio,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/payrolls'),
      json: {'calendarId': calendarioId, 'periodStart': inicio.enTexto},
    ),
    'la nómina',
    DetalleDeNomina.deJson,
  );

  // --- Revisar, cerrar, corregir y cancelar (8B) ---------------------------

  /// Cómo quedaría el renglón con lo capturado, sin guardar nada. Los importes los calcula el motor.
  Future<Result<RenglonDeNomina>> probarRenglon(
    String empresaId,
    String nominaId,
    String empleadoId,
    CapturaDelRenglon captura,
  ) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/payrolls/$nominaId/lines/$empleadoId/preview'),
      json: captura.enJson,
    ),
    'el renglón',
    RenglonDeNomina.deJson,
  );

  /// En borrador guarda; en una cerrada ([CapturaDelRenglon.motivo] lleno) corrige.
  Future<Result<DetalleDeNomina>> guardarRenglon(
    String empresaId,
    String nominaId,
    String empleadoId,
    CapturaDelRenglon captura,
  ) async => leerUno(
    await _api.post(
      _ruta(
        empresaId,
        '/payrolls/$nominaId/lines/$empleadoId${captura.motivo == null ? '' : '/correct'}',
      ),
      json: captura.enJson,
    ),
    'el renglón',
    DetalleDeNomina.deJson,
  );

  /// Sólo a quien quedó por revisar.
  Future<Result<DetalleDeNomina>> quitarRenglon(
    String empresaId,
    String nominaId,
    String empleadoId, {
    required int version,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/payrolls/$nominaId/lines/$empleadoId/remove'),
      json: {'version': version},
    ),
    'la nómina',
    DetalleDeNomina.deJson,
  );

  Future<Result<CambiosDesdePersonal>> verQueCambiaDesdePersonal(String empresaId, String nominaId) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/payrolls/$nominaId/refresh-preview')),
        'los cambios de Personal',
        CambiosDesdePersonal.deJson,
      );

  Future<Result<DetalleDeNomina>> actualizarDesdePersonal(
    String empresaId,
    String nominaId, {
    required int version,
  }) async => leerUno(
    await _api.post(_ruta(empresaId, '/payrolls/$nominaId/refresh'), json: {'version': version}),
    'la nómina',
    DetalleDeNomina.deJson,
  );

  Future<Result<DetalleDeNomina>> cerrar(String empresaId, String nominaId, {required int version}) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/payrolls/$nominaId/close'), json: {'version': version}),
        'la nómina',
        DetalleDeNomina.deJson,
      );

  Future<Result<DetalleDeNomina>> cancelarNomina(
    String empresaId,
    String nominaId, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/payrolls/$nominaId/cancel'),
      json: {'version': version, 'reason': motivo.trim()},
    ),
    'la nómina',
    DetalleDeNomina.deJson,
  );

  /// Del primer paso al último.
  Future<Result<List<SucesoDeNomina>>> historial(String empresaId, String nominaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/payrolls/$nominaId/history')),
    'el historial',
    SucesoDeNomina.deJson,
  );
}

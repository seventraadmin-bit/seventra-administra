import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../../../finanzas/web/modelos/pago.dart';
import '../modelos/nomina.dart';
import '../modelos/pagos_de_nomina.dart';

/// **NÓMINA 8A, 8B y 8C**, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Ver pide `payroll.read`; cambiar cómo se paga y quién va en cada calendario,
/// `nomina.configurar`; generar una nómina, `nomina.crear`; revisarla y actualizarla desde
/// Personal, `nomina.modificar`; cerrarla, `payroll.close`; corregir una cerrada,
/// `nomina.corregir`; cancelarla, `nomina.cancelar`. Pagarla, `nomina.registrar_pago`; corregir
/// un pago, `nomina.corregir_pago`; cancelarlo, `nomina.cancelar_pago`.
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

  // --- Pagar (8C) ------------------------------------------------------------

  /// Los vigentes y, aparte, los cancelados. Pide `payroll.read`.
  Future<Result<PagosDeNomina>> pagos(String empresaId, String nominaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/payrolls/$nominaId/payments')),
    'los pagos',
    PagosDeNomina.deJson,
  );

  /// Las cuentas COMPLETAS de cada persona y de dónde sale el dinero. Pide
  /// `nomina.registrar_pago`, y la consulta queda en la auditoría.
  Future<Result<ParaPagar>> paraPagar(String empresaId, String nominaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/payrolls/$nominaId/accounts-to-pay')),
    'las cuentas para pagar',
    ParaPagar.deJson,
  );

  /// A una persona («Ya le pagué») o a varias: [personas] va de cada una a cuánto se le paga, y
  /// nulo es todo lo que le falta.
  Future<Result<PagoDeNomina>> pagar(
    String empresaId,
    String nominaId, {
    required int version,
    required DiaDeNegocio pagadoEl,
    required FormaDePagoDeNomina forma,
    required String cuentaId,
    required Map<String, int?> personas,
    String? referencia,
    String? notas,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/payrolls/$nominaId/payments'),
      json: {
        'version': version,
        'paidOn': pagadoEl.enTexto,
        'form': forma.codigo,
        'accountId': cuentaId,
        'reference': _oNada(referencia),
        'notes': _oNada(notas),
        'people': [
          for (final MapEntry(key: id, value: importe) in personas.entries)
            {'employeeId': id, if (importe != null) 'amountMinor': importe},
        ],
      },
    ),
    'el pago',
    PagoDeNomina.deJson,
  );

  /// El importe y las personas no cambian: para eso se cancela y se registra otro.
  Future<Result<PagoDeNomina>> corregirPago(
    String empresaId,
    String nominaId,
    PagoDeNomina pago, {
    required DiaDeNegocio pagadoEl,
    required FormaDePagoDeNomina forma,
    required String cuentaId,
    required String motivo,
    String? referencia,
    String? notas,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/payrolls/$nominaId/payments/${pago.id}/correct'),
      json: {
        'version': pago.version,
        'paidOn': pagadoEl.enTexto,
        'form': forma.codigo,
        'accountId': cuentaId,
        'reference': _oNada(referencia),
        'notes': _oNada(notas),
        'reason': motivo.trim(),
      },
    ),
    'el pago',
    PagoDeNomina.deJson,
  );

  /// El dinero vuelve a su cuenta y su egreso queda cancelado.
  Future<Result<PagoDeNomina>> cancelarPago(
    String empresaId,
    String nominaId,
    PagoDeNomina pago, {
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/payrolls/$nominaId/payments/${pago.id}/cancel'),
      json: {'version': pago.version, 'reason': motivo.trim()},
    ),
    'el pago',
    PagoDeNomina.deJson,
  );

  /// El vigente y los reemplazados.
  Future<Result<List<ComprobanteDePago>>> comprobantes(
    String empresaId,
    String nominaId,
    String pagoId,
  ) async => leerLista(
    await _api.get(_ruta(empresaId, '/payrolls/$nominaId/payments/$pagoId/receipts')),
    'los comprobantes',
    ComprobanteDePago.deJson,
  );

  /// Con [reemplaza], el anterior se conserva. Devuelve los comprobantes como quedaron.
  Future<Result<List<ComprobanteDePago>>> subirComprobante(
    String empresaId,
    String nominaId,
    String pagoId,
    ArchivoElegido archivo, {
    String? reemplaza,
  }) async {
    final base = '/payrolls/$nominaId/payments/$pagoId/receipt';

    return leerLista(
      await _api.postMultipart(
        _ruta(empresaId, reemplaza == null ? base : '$base/$reemplaza/replace'),
        campo: 'file',
        nombreDeArchivo: archivo.nombre,
        bytes: archivo.bytes,
      ),
      'los comprobantes',
      ComprobanteDePago.deJson,
    );
  }

  Future<Result<ArchivoParaAbrir>> bajarComprobante(
    String empresaId,
    String nominaId,
    String pagoId,
    ComprobanteDePago comprobante,
  ) async => leerArchivo(
    await _api.getBytes(
      _ruta(empresaId, '/payrolls/$nominaId/payments/$pagoId/receipt/${comprobante.id}/content'),
    ),
    nombre: comprobante.nombre,
    tipo: comprobante.tipo,
  );

  /// Pide `nomina.registrar_pago`: lleva las cuentas completas.
  Future<Result<ArchivoParaAbrir>> bajarDispersion(String empresaId, DetalleDeNomina n) async =>
      leerArchivo(
        await _api.getBytes(_ruta(empresaId, '/payrolls/${n.id}/dispersion.pdf')),
        nombre: 'dispersion-${n.folio}.pdf',
        tipo: 'application/pdf',
      );

  /// De todos; con [empleadoId], sólo el suyo; con [pagoId], los de ese pago.
  Future<Result<ArchivoParaAbrir>> bajarRecibos(
    String empresaId,
    DetalleDeNomina n, {
    String? empleadoId,
    String? pagoId,
  }) async => leerArchivo(
    await _api.getBytes(
      _ruta(empresaId, '/payrolls/${n.id}/receipts.pdf'),
      query: sinNulos({'employeeId': empleadoId, 'paymentId': pagoId}),
    ),
    nombre: 'recibos-${n.folio}.pdf',
    tipo: 'application/pdf',
  );
}

String? _oNada(String? texto) => switch (texto?.trim()) {
  final t? when t.isNotEmpty => t,
  _ => null,
};

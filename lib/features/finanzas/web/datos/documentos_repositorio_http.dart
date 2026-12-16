import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/api/lectura_del_contrato.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/documento_por_emitir.dart';
import '../modelos/emision.dart';

/// Una falta como se manda. Sin [horas] ni [minutos] es el día completo.
class FaltaEnviada {
  const FaltaEnviada({
    required this.lineaId,
    required this.dia,
    required this.personas,
    this.horas,
    this.minutos,
    this.observacion,
  });

  final String lineaId;
  final DiaDeNegocio dia;
  final int personas;
  final int? horas;
  final int? minutos;

  /// No mueve la cuenta.
  final String? observacion;

  Map<String, Object?> aJson() => {
    'lineId': lineaId,
    'absentOn': dia.enTexto,
    'people': personas,
    'hours': horas,
    'minutes': minutos,
    'notes': observacion,
  };
}

/// Un documento hecho a mano.
class DocumentoAMano {
  const DocumentoAMano({
    required this.clienteId,
    required this.inicio,
    required this.fin,
    required this.servicios,
    required this.juntos,
    required this.seEmite,
    required this.sePaga,
  });

  final String clienteId;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final List<String> servicios;

  /// Nulo con un solo servicio: no hay nada que elegir.
  final bool? juntos;

  final DiaDeNegocio seEmite;
  final DiaDeNegocio sePaga;

  Map<String, Object?> aJson() => {
    'clientId': clienteId,
    'periodStartsOn': inicio.enTexto,
    'periodEndsOn': fin.enTexto,
    'serviceIds': servicios,
    'together': juntos,
    'issueOn': seEmite.enTexto,
    'paymentOn': sePaga.enTexto,
  };
}

/// La agenda de documentos, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Cada acto sobre un documento manda su versión y contesta **el documento como quedó**.
class DocumentosRepositorioHttp {
  const DocumentosRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, [String resto = '']) =>
      CompanyRuta.de(empresaId, '/billing/documents$resto');

  /// Los [filtros] nulos no se mandan.
  Future<Result<ApiRespuesta>> _get(
    String empresaId,
    String resto,
    Map<String, String?> filtros,
  ) => _api.get(
    _ruta(empresaId, resto),
    query: {
      for (final MapEntry(:key, :value) in filtros.entries)
        if (value != null) key: value,
    },
  );

  // =========================================================================
  // Consultar
  // =========================================================================

  Future<Result<PaginaDeDocumentos>> listar({
    required String empresaId,
    required VistaDeAgenda vista,
    String? cursor,
  }) async => _uno(
    await _get(empresaId, '', {
      'month': vista.deCualquierMes ? null : vista.mes.enTexto,
      'clientId': vista.clienteId,
      'serviceId': vista.servicioId,
      'documentType': vista.documento?.codigo,
      'status': vista.estado?.codigo,
      'cursor': cursor,
    }),
    'los documentos',
    PaginaDeDocumentos.deJson,
  );

  Future<Result<ResumenDeLaAgenda>> resumen({
    required String empresaId,
    required DiaDeNegocio mes,
  }) async => _uno(
    await _get(empresaId, '/summary', {'month': mes.enTexto}),
    'los totales del mes',
    ResumenDeLaAgenda.deJson,
  );

  /// Cuántos le faltan por sacar a un cliente o a un servicio.
  Future<Result<int>> pendientes({
    required String empresaId,
    String? clienteId,
    String? servicioId,
  }) async => _uno(
    await _get(empresaId, '/pending', {
      'clientId': clienteId,
      'serviceId': servicioId,
    }),
    'los documentos pendientes',
    (json) => json['pending'] as int,
  );

  Future<Result<DocumentoPorEmitir>> ver({
    required String empresaId,
    required String documentoId,
  }) async => _documento(await _api.get(_ruta(empresaId, '/$documentoId')));

  // =========================================================================
  // Crear
  // =========================================================================

  /// Qué se crearía en [mes] y qué queda fuera. **No guarda nada.**
  Future<Result<PreparacionDelMes>> queSeVaACrear({
    required String empresaId,
    required DiaDeNegocio mes,
  }) async => _uno(
    await _api.post(_ruta(empresaId, '/preview'), json: {'month': mes.enTexto}),
    'lo que se va a crear',
    PreparacionDelMes.deJson,
  );

  Future<Result<PreparacionDelMes>> crearLosDelMes({
    required String empresaId,
    required DiaDeNegocio mes,
  }) async => _uno(
    await _api.post(_ruta(empresaId, '/prepare'), json: {'month': mes.enTexto}),
    'lo que se creó',
    PreparacionDelMes.deJson,
  );

  Future<Result<List<ServicioParaElegir>>> serviciosParaElegir({
    required String empresaId,
    required String clienteId,
    required DiaDeNegocio inicio,
    required DiaDeNegocio fin,
  }) async => _lista(
    await _get(empresaId, '/manual/services', {
      'clientId': clienteId,
      'periodStartsOn': inicio.enTexto,
      'periodEndsOn': fin.enTexto,
    }),
    'los servicios del cliente',
    ServicioParaElegir.deJson,
  );

  /// Lo que saldría con esos servicios, **con el redondeo del documento que se crearía**.
  Future<Result<List<DocumentoPorCrear>>> cuantoSaldria({
    required String empresaId,
    required String clienteId,
    required DiaDeNegocio inicio,
    required DiaDeNegocio fin,
    required List<String> servicios,
    required bool? juntos,
  }) async => _lista(
    await _api.post(
      _ruta(empresaId, '/manual/preview'),
      json: {
        'clientId': clienteId,
        'periodStartsOn': inicio.enTexto,
        'periodEndsOn': fin.enTexto,
        'serviceIds': servicios,
        'together': juntos,
      },
    ),
    'cuánto saldría',
    DocumentoPorCrear.deJson,
  );

  Future<Result<List<DocumentoEnLista>>> crearAMano({
    required String empresaId,
    required DocumentoAMano documento,
  }) async => _lista(
    await _api.post(_ruta(empresaId, '/manual'), json: documento.aJson()),
    'el documento creado',
    DocumentoEnLista.deJson,
  );

  // =========================================================================
  // Los actos
  // =========================================================================

  Future<Result<DocumentoPorEmitir>> _acto(
    String empresaId,
    DocumentoPorEmitir d,
    String acto, [
    Map<String, Object?> cuerpo = const {},
  ]) async => _documento(
    await _api.post(
      _ruta(empresaId, '/${d.id}/$acto'),
      json: {'expectedVersion': d.version, ...cuerpo},
    ),
  );

  Future<Result<DocumentoPorEmitir>> empezar(String empresaId, DocumentoPorEmitir d) =>
      _acto(empresaId, d, 'start');

  Future<Result<DocumentoPorEmitir>> regresar(String empresaId, DocumentoPorEmitir d) =>
      _acto(empresaId, d, 'back');

  Future<Result<DocumentoPorEmitir>> noSeRequiere(
    String empresaId,
    DocumentoPorEmitir d, {
    required String motivo,
  }) => _acto(empresaId, d, 'not-required', {'reason': motivo});

  Future<Result<DocumentoPorEmitir>> cancelar(
    String empresaId,
    DocumentoPorEmitir d, {
    required String motivo,
  }) => _acto(empresaId, d, 'cancel', {'reason': motivo});

  /// Las que dependen de la que se quiere cambiar, con la fecha que les tocaría.
  Future<Result<List<FechaQueDepende>>> fechasQueDependen({
    required String empresaId,
    required String documentoId,
    required int lugar,
    required DiaDeNegocio fecha,
  }) async => _lista(
    await _api.post(
      _ruta(empresaId, '/$documentoId/dates/preview'),
      json: {'position': lugar, 'date': fecha.enTexto},
    ),
    'las fechas que dependen',
    FechaQueDepende.deJson,
  );

  Future<Result<DocumentoPorEmitir>> cambiarFecha(
    String empresaId,
    DocumentoPorEmitir d, {
    required int lugar,
    required DiaDeNegocio fecha,
    required List<FechaQueDepende> conEllas,
    required String motivo,
  }) => _acto(empresaId, d, 'dates', {
    'position': lugar,
    'date': fecha.enTexto,
    'along': [
      for (final f in conEllas) {'position': f.lugar, 'date': f.nueva!.enTexto},
    ],
    'reason': motivo,
  });

  /// Cuánto descontaría una falta. **No guarda nada.**
  Future<Result<FaltaDelDocumento>> cuantoDescuenta({
    required String empresaId,
    required String documentoId,
    required FaltaEnviada falta,
  }) async => _uno(
    await _api.post(
      _ruta(empresaId, '/$documentoId/absences/preview'),
      json: falta.aJson(),
    ),
    'la cuenta de la falta',
    FaltaDelDocumento.deJson,
  );

  Future<Result<DocumentoPorEmitir>> capturarFalta(
    String empresaId,
    DocumentoPorEmitir d,
    FaltaEnviada falta,
  ) => _acto(empresaId, d, 'absences', falta.aJson());

  Future<Result<DocumentoPorEmitir>> quitarFalta(
    String empresaId,
    DocumentoPorEmitir d, {
    required String faltaId,
    required String motivo,
  }) => _acto(empresaId, d, 'absences/$faltaId/remove', {'reason': motivo});

  /// Con signo. **Cero quita el ajuste.**
  Future<Result<DocumentoPorEmitir>> ajustar(
    String empresaId,
    DocumentoPorEmitir d, {
    required int importeMenores,
    required String motivo,
  }) => _acto(empresaId, d, 'adjustment', {
    'amountMinor': importeMenores,
    'reason': motivo,
  });

  /// El documento como está y como quedaría. **No guarda nada.**
  Future<Result<({DocumentoPorEmitir antes, DocumentoPorEmitir despues})>>
  comoQuedariaAlRecalcular({
    required String empresaId,
    required String documentoId,
  }) async => _uno(
    await _api.post(
      _ruta(empresaId, '/$documentoId/recalculate/preview'),
      json: const <String, Object?>{},
    ),
    'el documento recalculado',
    (json) => (
      antes: DocumentoPorEmitir.deJson(json['before'] as Map<String, dynamic>),
      despues: DocumentoPorEmitir.deJson(json['after'] as Map<String, dynamic>),
    ),
  );

  Future<Result<DocumentoPorEmitir>> recalcular(String empresaId, DocumentoPorEmitir d) =>
      _acto(empresaId, d, 'recalculate');

  // =========================================================================
  // De la emisión en adelante (F3)
  // =========================================================================

  Future<Result<DocumentoPorEmitir>> emitir(
    String empresaId,
    DocumentoPorEmitir d, {
    required String folio,
    required String? folioFiscal,
    required DiaDeNegocio fecha,
    required int importeMenores,
    required String? observaciones,
    required DiaDeNegocio sePaga,
  }) => _acto(empresaId, d, 'issue', {
    'folio': folio,
    'uuid': folioFiscal,
    'issuedOn': fecha.enTexto,
    'amountMinor': importeMenores,
    'notes': observaciones,
    'paymentOn': sePaga.enTexto,
  });

  /// Los nulos de [folioFiscal] y [observaciones] **los borran**: aquí siempre se manda todo.
  Future<Result<DocumentoPorEmitir>> corregirEmision(
    String empresaId,
    DocumentoPorEmitir d, {
    required String folio,
    required String? folioFiscal,
    required DiaDeNegocio fecha,
    required int importeMenores,
    required String? observaciones,
    required String motivo,
  }) => _acto(empresaId, d, 'issue/correct', {
    'reason': motivo,
    'folio': folio,
    if (d.esFactura) 'uuid': folioFiscal,
    'issuedOn': fecha.enTexto,
    'amountMinor': importeMenores,
    'notes': observaciones,
  });

  Future<Result<DocumentoPorEmitir>> enviar(
    String empresaId,
    DocumentoPorEmitir d, {
    required DiaDeNegocio fecha,
    required String? observaciones,
    required List<String> correos,
  }) => _acto(empresaId, d, 'send', {
    'sentOn': fecha.enTexto,
    'notes': observaciones,
    'emails': correos,
  });

  Future<Result<DocumentoPorEmitir>> regresarAEmitido(
    String empresaId,
    DocumentoPorEmitir d, {
    required String motivo,
  }) => _acto(empresaId, d, 'back-to-issued', {'reason': motivo});

  Future<Result<DocumentoPorEmitir>> aceptar(String empresaId, DocumentoPorEmitir d) =>
      _acto(empresaId, d, 'accept');

  /// Sólo el administrador. Mueve lo esperado; **ni lo emitido ni lo que se debe**.
  Future<Result<DocumentoPorEmitir>> corregirAjuste(
    String empresaId,
    DocumentoPorEmitir d, {
    required int importeMenores,
    required String? motivoDelAjuste,
    required String motivo,
  }) => _acto(empresaId, d, 'adjustment/correct', {
    'amountMinor': importeMenores,
    'adjustmentReason': motivoDelAjuste,
    'reason': motivo,
  });

  Future<Result<List<SucesoDelDocumento>>> historial({
    required String empresaId,
    required String documentoId,
  }) async => _lista(
    await _api.get(_ruta(empresaId, '/$documentoId/history')),
    'lo que ha pasado con el documento',
    SucesoDelDocumento.deJson,
  );

  /// Lee el XML para llenar la emisión. **No guarda nada**, ni el archivo.
  Future<Result<FacturaLeida>> leerXml({
    required String empresaId,
    required String documentoId,
    required ArchivoElegido archivo,
  }) async => _uno(
    await _api.postMultipart(
      _ruta(empresaId, '/$documentoId/issue/read-xml'),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
    ),
    'lo que dice la factura',
    FacturaLeida.deJson,
  );

  /// También los reemplazados.
  Future<Result<List<ArchivoDelDocumento>>> archivos({
    required String empresaId,
    required String documentoId,
  }) async => _lista(
    await _api.get(_ruta(empresaId, '/$documentoId/files')),
    'los archivos',
    ArchivoDelDocumento.deJson,
  );

  /// Contesta la lista como quedó. [reemplaza] es el que se sustituye.
  Future<Result<List<ArchivoDelDocumento>>> subirArchivo({
    required String empresaId,
    required String documentoId,
    required ClaseDeArchivo clase,
    required ArchivoElegido archivo,
    String? reemplaza,
  }) async => _lista(
    await _api.postMultipart(
      _ruta(empresaId, '/$documentoId/files'),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
      otrosCampos: {
        'category': clase.codigo,
        if (reemplaza != null) 'replaces': reemplaza,
      },
    ),
    'los archivos',
    ArchivoDelDocumento.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarArchivo({
    required String empresaId,
    required String documentoId,
    required ArchivoDelDocumento archivo,
  }) async => _bajado(
    await _api.getBytes(_ruta(empresaId, '/$documentoId/files/${archivo.id}/content')),
    nombre: archivo.nombre,
    tipo: archivo.tipo ?? 'application/octet-stream',
  );

  /// El recibo en PDF. Sin emitir sale como «Previo».
  Future<Result<ArchivoParaAbrir>> bajarRecibo(String empresaId, DocumentoPorEmitir d) async =>
      _bajado(
        await _api.getBytes(_ruta(empresaId, '/${d.id}/receipt')),
        nombre: 'Recibo ${d.emision?.folio ?? d.folio}.pdf',
        tipo: 'application/pdf',
      );

  static Result<ArchivoParaAbrir> _bajado(
    Result<ApiRespuesta> respuesta, {
    required String nombre,
    required String tipo,
  }) => respuesta.when(
    failure: Result.failure,
    ok: (r) => switch (r.bytes) {
      _ when !r.esExitosa => Result.failure(ApiErrorParser.interpretar(r)),
      final bytes? => Result.ok(ArchivoParaAbrir(nombre: nombre, tipo: tipo, bytes: bytes)),
      null => const Result.failure(
        ApiJsonInvalidoFailure('El servidor devolvió el archivo sin contenido.'),
      ),
    },
  );

  // =========================================================================
  // Leer la respuesta
  // =========================================================================

  Result<DocumentoPorEmitir> _documento(Result<ApiRespuesta> respuesta) =>
      _uno(respuesta, 'el documento', DocumentoPorEmitir.deJson);

  Result<T> _uno<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) => _leer(
    respuesta,
    que,
    (json) => json is Map<String, dynamic> ? () => leer(json) : null,
  );

  Result<List<T>> _lista<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) => _leer(
    respuesta,
    que,
    (json) => json is List
        ? () => [for (final fila in json) leer(fila as Map<String, dynamic>)]
        : null,
  );

  /// [comoLeerlo] devuelve nulo si el cuerpo no tiene la forma esperada.
  Result<T> _leer<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function()? Function(Object? json) comoLeerlo,
  ) => respuesta.when(
    failure: Result.failure,
    ok: (r) {
      if (!r.esExitosa) return Result.failure(ApiErrorParser.interpretar(r));

      return r.decodificar().when(
        failure: Result.failure,
        ok: (json) => switch (comoLeerlo(json)) {
          final leer? => leyendo(que, leer),
          null => Result.failure(ApiJsonInvalidoFailure('El servidor no devolvió $que.')),
        },
      );
    },
  );
}

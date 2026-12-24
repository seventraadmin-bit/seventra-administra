import 'dart:typed_data';

import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/cumple.dart';
import '../modelos/documentos.dart';

/// **SEVENTRA CUMPLE · CU-3**, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Del lado del cliente: ver pide `PermisoCompany.cumpleProveedoresVer`; invitar, reenviar,
/// retirar, terminar y pedir el cambio de correo, `cumpleProveedoresGestionar`. Del lado del
/// proveedor: `cumpleClientesVer`. Lo de otra empresa responde «no existe».
class CumpleRepositorioHttp {
  const CumpleRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String resto) => CompanyRuta.de(empresaId, '/cumple$resto');

  /// Para las rutas que contestan sólo `true`: basta con que salga bien.
  static Result<void> _sinCuerpo(Result<ApiRespuesta> respuesta) => respuesta.when(
    failure: Result.failure,
    ok: (r) => r.esExitosa ? const Result.ok(null) : Result.failure(ApiErrorParser.interpretar(r)),
  );

  static List<T> _items<T>(Map<String, dynamic> j, T Function(Map<String, dynamic>) leer) => [
    if (j['items'] case final List l)
      for (final x in l)
        if (x is Map<String, dynamic>) leer(x),
  ];

  /// [historial] falso: por aceptar y vencidas. Verdadero: aceptadas y retiradas.
  Future<Result<List<InvitacionDeProveedor>>> invitaciones(String empresaId, {bool historial = false}) async =>
      leerUno(
        await _api.get(
          _ruta(empresaId, '/supplier-invitations'),
          query: {'tab': historial ? 'historial' : 'vigentes'},
        ),
        'las invitaciones',
        (j) => _items(j, InvitacionDeProveedor.deJson),
      );

  Future<Result<InvitacionEnviada>> invitar(String empresaId, InvitacionPorMandar i) async => leerUno(
    await _api.post(_ruta(empresaId, '/supplier-invitations'), json: i.json),
    'la invitación',
    InvitacionEnviada.deJson,
  );

  /// Enlace nuevo y 7 días más; el anterior deja de servir.
  Future<Result<InvitacionEnviada>> reenviar(String empresaId, String invitacionId) async => leerUno(
    await _api.post(_ruta(empresaId, '/supplier-invitations/$invitacionId/resend')),
    'la invitación',
    InvitacionEnviada.deJson,
  );

  Future<Result<InvitacionDeProveedor>> retirar(String empresaId, String invitacionId) async => leerUno(
    await _api.post(_ruta(empresaId, '/supplier-invitations/$invitacionId/revoke')),
    'la invitación',
    InvitacionDeProveedor.deJson,
  );

  /// [terminadas] falso: los vigentes. Verdadero: los terminados, con su motivo.
  Future<Result<List<LigaDeCumple>>> proveedores(String empresaId, {bool terminadas = false}) async => leerUno(
    await _api.get(_ruta(empresaId, '/suppliers'), query: {'tab': terminadas ? 'terminadas' : 'vigentes'}),
    'los proveedores',
    (j) => _items(j, LigaDeCumple.deJson),
  );

  Future<Result<LigaDeCumple>> terminar(String empresaId, String ligaId, {required String motivo}) async => leerUno(
    await _api.post(_ruta(empresaId, '/suppliers/$ligaId/end'), json: {'reason': motivo.trim()}),
    'la liga',
    LigaDeCumple.deJson,
  );

  /// «El correo ya no sirve»: lo revisa SEVENTRA y lo cambia desde Console.
  Future<Result<void>> pedirCambioDeCorreo(
    String empresaId,
    String ligaId, {
    required String correoNuevo,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/suppliers/$ligaId/email-change'),
      json: {'newEmail': correoNuevo.trim(), 'reason': motivo.trim()},
    ),
    'la solicitud',
    (_) {},
  );

  // ---------------------------------------------------------------------------
  // CU-4 · los documentos del proveedor (cumple.entregas.capturar)
  // ---------------------------------------------------------------------------

  /// «Este mes»: lo que pide cada cliente, documento por documento, con sus partes.
  Future<Result<MesDelProveedor>> mes(String empresaId, String periodo) async => leerUno(
    await _api.get(_ruta(empresaId, '/month'), query: {'period': periodo}),
    'los documentos del mes',
    MesDelProveedor.deJson,
  );

  /// Sube UN archivo. Sin [regla], Cumple reconoce qué es; con [regla] y [parte], es
  /// «Subir aquí». Responde lo que dijo la revisión de cada archivo (un ZIP trae varios).
  Future<Result<List<ArchivoSubido>>> subir(
    String empresaId, {
    required String nombre,
    required Uint8List bytes,
    required String periodo,
    String? ligaId,
    String? regla,
    String? parte,
  }) async => leerUno(
    await _api.postMultipart(
      _ruta(empresaId, '/deliveries'),
      campo: 'files',
      nombreDeArchivo: nombre,
      bytes: bytes,
      otrosCampos: {
        'period': periodo,
        if (ligaId != null) 'linkId': ligaId,
        if (regla != null) 'ruleCode': regla,
        if (parte != null) 'pieceCode': parte,
      },
      // 30 MB de una vez: con calma.
      timeout: const Duration(minutes: 3),
    ),
    'lo que subiste',
    (j) => _items(j, ArchivoSubido.deJson),
  );

  /// «¿Qué documento es?»: el proveedor dice dónde va un archivo y Cumple lo revisa.
  Future<Result<Revision>> asignar(
    String empresaId,
    String archivoId, {
    required String regla,
    required String parte,
    required String periodo,
    String? ligaId,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/deliveries/$archivoId/assign'),
      json: {'ruleCode': regla, 'pieceCode': parte, 'period': periodo, if (ligaId != null) 'linkId': ligaId},
    ),
    'la revisión',
    Revision.deJson,
  );

  Future<Result<DetalleDeDocumento>> documento(String empresaId, String documentoId) async => leerUno(
    await _api.get(_ruta(empresaId, '/documents/$documentoId')),
    'el documento',
    DetalleDeDocumento.deJson,
  );

  /// Al mismo documento de otro mes, y se vuelve a revisar.
  Future<Result<Revision>> mover(String empresaId, String documentoId, String archivoId, String periodo) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/documents/$documentoId/files/$archivoId/move'), json: {'period': periodo}),
        'la revisión',
        Revision.deJson,
      );

  /// Lo quita del documento, con motivo. El archivo sigue entre lo recibido.
  Future<Result<void>> quitar(String empresaId, String documentoId, String archivoId, String motivo) async =>
      _sinCuerpo(
        await _api.post(
          _ruta(empresaId, '/documents/$documentoId/files/$archivoId/remove'),
          json: {'reason': motivo.trim()},
        ),
      );

  /// «Creo que está bien»: lo revisa SEVENTRA. Una vez por archivo.
  Future<Result<void>> pedirRevision(String empresaId, String documentoId, String archivoId, String? comentario) async =>
      _sinCuerpo(
        await _api.post(
          _ruta(empresaId, '/documents/$documentoId/files/$archivoId/review'),
          json: {if (comentario != null && comentario.trim().isNotEmpty) 'comment': comentario.trim()},
        ),
      );

  // ---------------------------------------------------------------------------
  // CU-4 · del lado del cliente (cumple.proveedores.ver)
  // ---------------------------------------------------------------------------

  Future<Result<List<DocumentoParaElCliente>>> documentosDelProveedor(
    String empresaId,
    String ligaId,
    String periodo,
  ) async => leerLista(
    await _api.get(_ruta(empresaId, '/suppliers/$ligaId/documents'), query: {'period': periodo}),
    'los documentos del proveedor',
    DocumentoParaElCliente.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarDelProveedor(
    String empresaId,
    String ligaId,
    String documentoId,
    ArchivoParaElCliente a,
  ) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/suppliers/$ligaId/documents/$documentoId/files/${a.id}/content')),
    nombre: a.nombre,
    tipo: null,
  );

  /// Del lado del proveedor: quién lo invitó.
  Future<Result<List<LigaDeCumple>>> clientes(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/clients')),
    'tus clientes',
    (j) => _items(j, LigaDeCumple.deJson),
  );
}

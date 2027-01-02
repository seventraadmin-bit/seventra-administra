import 'dart:convert';
import 'dart:typed_data';

import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/ajustes.dart';
import '../modelos/campana.dart';
import '../modelos/complementos_de_pago.dart';
import '../modelos/conservacion.dart';
import '../modelos/contrato.dart';
import '../modelos/cumple.dart';
import '../modelos/documentos.dart';
import '../modelos/estado_comercial.dart';
import '../modelos/firma.dart';
import '../modelos/paquete.dart';
import '../modelos/listas_del_sat.dart';
import '../modelos/personal.dart';
import '../modelos/repse.dart';
import '../modelos/semaforo.dart';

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

  /// S8: el proveedor abre un archivo suyo (de un documento o sin acomodar).
  Future<Result<ArchivoParaAbrir>> abrirEntrega(String empresaId, String archivoId, {String nombre = 'documento'}) async {
    final r = await _api.getBytes(_ruta(empresaId, '/deliveries/$archivoId/content'));
    final cabeceras = r.when(ok: (x) => x.headers, failure: (_) => const <String, String>{});
    return leerArchivo(r, nombre: nombreDeDescarga(cabeceras) ?? nombre, tipo: cabeceras['content-type']);
  }

  /// S8: quita un archivo que no quedó en ningún documento, con motivo. No se borra: pasa a
  /// «quitados» con su historial.
  Future<Result<void>> quitarEntrega(String empresaId, String archivoId, String motivo) async => _sinCuerpo(
    await _api.post(_ruta(empresaId, '/deliveries/$archivoId/remove'), json: {'reason': motivo.trim()}),
  );

  /// «Volver a intentar» (corrida 3): Cumple reconoce otra vez lo que no acomodó, con el catálogo vigente.
  Future<Result<ReintentoSinColocar>> reintentarSinColocar(String empresaId) async => leerUno(
    await _api.post(_ruta(empresaId, '/deliveries/unplaced/retry')),
    'lo que no se acomodó',
    ReintentoSinColocar.deJson,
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

  /// CU-13, cliente: lo de sus proveedores que se borra pronto porque ya cumplió el plazo.
  Future<Result<ListaDeGuardado>> porBorrarPronto(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/retention/expiring')),
    'lo que se va a borrar',
    ListaDeGuardado.deJson,
  );

  /// CU-13, cliente: todo lo que SEVENTRA guarda de un proveedor suyo.
  Future<Result<ListaDeGuardado>> guardadoDelProveedor(String empresaId, String ligaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/suppliers/$ligaId/retention')),
    'lo que se guarda del proveedor',
    ListaDeGuardado.deJson,
  );

  /// CU-13, proveedor: todos sus archivos de Cumple, con el plazo y su fundamento.
  Future<Result<ListaDeGuardado>> loQueGuardamos(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/retention')),
    'lo que guardamos',
    ListaDeGuardado.deJson,
  );

  /// Baja un archivo guardado: del proveedor [ligaId] (lado cliente) o propio (sin liga).
  Future<Result<ArchivoParaAbrir>> bajarGuardado(String empresaId, ArchivoGuardado a, {String? ligaId, String nombre = 'documento'}) async {
    final ruta = ligaId == null
        ? _ruta(empresaId, '/retention/${a.archivoId}/content')
        : _ruta(empresaId, '/suppliers/$ligaId/retention/${a.archivoId}/content');
    final r = await _api.getBytes(ruta);
    final cabeceras = r.when(ok: (x) => x.headers, failure: (_) => const <String, String>{});
    return leerArchivo(r, nombre: nombreDeDescarga(cabeceras) ?? nombre, tipo: cabeceras['content-type']);
  }

  /// CU-7A: lo que dicen del proveedor la 69-B, la 69-B Bis y las del artículo 69 del SAT.
  Future<Result<List<ListaDelSat>>> listasDelSat(String empresaId, String ligaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/suppliers/$ligaId/sat-lists')),
    'las listas del SAT',
    ListaDelSat.deJson,
  );

  /// CU-7B, del lado del cliente: el REPSE de su proveedor y la actividad de su servicio.
  Future<Result<RepseDelProveedor>> repseDelProveedor(String empresaId, String ligaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/suppliers/$ligaId/repse')),
    'el REPSE del proveedor',
    RepseDelProveedor.deJson,
  );

  /// CU-7B, del lado del proveedor: su REPSE según el padrón y la actividad de cada servicio.
  Future<Result<MiRepse>> miRepse(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/repse')),
    'tu REPSE',
    MiRepse.deJson,
  );

  /// CU-7B: con qué actividad del REPSE presta el servicio a ese cliente.
  Future<Result<void>> elegirActividad(String empresaId, String ligaId, String actividadId) async => _sinCuerpo(
    await _api.put(_ruta(empresaId, '/clients/$ligaId/repse-activity'), json: {'activityId': actividadId}),
  );

  /// CU-8A, del lado del proveedor: lo que Cumple leyó del contrato del servicio.
  Future<Result<ContratoDelServicio>> contrato(String empresaId, String ligaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/clients/$ligaId/contract')),
    'el contrato',
    ContratoDelServicio.deJson,
  );

  /// CU-8A: la imagen de una hoja del contrato (un escaneo o una foto).
  Future<Result<ArchivoParaAbrir>> hojaDelContrato(String empresaId, String ligaId, int hoja) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/clients/$ligaId/contract/pages/$hoja')),
    nombre: 'hoja-$hoja.jpg',
    tipo: 'image/jpeg',
  );

  /// CU-8A: el proveedor confirma (o corrige) lo leído. Devuelve cómo quedó.
  Future<Result<ContratoDelServicio>> confirmarContrato(
    String empresaId,
    String ligaId,
    ConfirmacionDelContrato c,
  ) async => leerUno(
    await _api.put(_ruta(empresaId, '/clients/$ligaId/contract'), json: c.aJson()),
    'el contrato',
    ContratoDelServicio.deJson,
  );

  // ---------------------------------------------------------------------------
  // CU-8B · los cruces del contrato y la lista de trabajadores
  // ---------------------------------------------------------------------------

  /// Del lado del cliente (pantalla B): lo que dice el contrato, contra qué se cruzó y cómo
  /// salió. Sin montos.
  Future<Result<ContratoParaElCliente>> contratoDelProveedor(String empresaId, String ligaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/suppliers/$ligaId/contract')),
    'el contrato del proveedor',
    ContratoParaElCliente.deJson,
  );

  /// «Ver el contrato», del lado del cliente: la descarga de siempre de un documento.
  Future<Result<ArchivoParaAbrir>> archivoDelContrato(String empresaId, String ligaId, ContratoParaElCliente c) async =>
      leerArchivo(
        await _api.getBytes(
          _ruta(empresaId, '/suppliers/$ligaId/documents/${c.documentoId}/files/${c.archivoId}/content'),
        ),
        nombre: 'contrato.pdf',
        tipo: null,
      );

  /// La tolerancia de personal contra el contrato, para todos los proveedores del cliente.
  /// [porciento] nulo: la de SEVENTRA.
  Future<Result<void>> cambiarTolerancia(String empresaId, int? porciento) async => _sinCuerpo(
    await _api.put(_ruta(empresaId, '/settings/contract-tolerance'), json: {'overStaffPct': porciento}),
  );

  // --- Ajustes del cliente (CU-2 en el servidor; pantallas del 29-dic-2026) --------------

  /// El día de pago, la fecha límite, la tolerancia y los documentos que decide el cliente.
  Future<Result<AjustesDeCumple>> ajustes(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/settings')),
    'tus fechas de Cumple',
    AjustesDeCumple.deJson,
  );

  /// Guarda lo general. Sólo el Administrador (`cumple.fechas.editar`).
  Future<Result<void>> guardarFechas(String empresaId, FechasDelCliente f) async =>
      _sinCuerpo(await _api.put(_ruta(empresaId, '/settings'), json: f.json));

  /// Pide o deja de pedir un documento, o decide si recomienda no pagar cuando falta.
  ///
  /// ⚠️ **SIEMPRE LOS DOS CAMPOS JUNTOS** (ronda del 29-dic-2026): el servidor toma el
  /// `active` que no llega como «apagado», así que mover sólo «¿recomienda no pagar?» de un
  /// documento del cliente lo apagaba. Quien llama pasa el valor actual del que no cambia.
  Future<Result<DocumentoQuePide>> elegirDocumento(
    String empresaId,
    String codigo, {
    required bool activo,
    required bool recomiendaNoPagar,
  }) async => leerUno(
    await _api.put(
      _ruta(empresaId, '/rule-choices/$codigo'),
      json: {'active': activo, 'blocksPayment': recomiendaNoPagar},
    ),
    'el documento',
    DocumentoQuePide.deJson,
  );

  Future<Result<FechasDelProveedor>> fechasDelProveedor(String empresaId, String ligaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/suppliers/$ligaId/dates')),
    'las fechas del proveedor',
    FechasDelProveedor.deJson,
  );

  /// Los nulos de [f] vuelven a lo general del cliente.
  Future<Result<FechasDelProveedor>> guardarFechasDelProveedor(
    String empresaId,
    String ligaId,
    FechasDelProveedor f,
  ) async => leerUno(
    await _api.put(_ruta(empresaId, '/suppliers/$ligaId/dates'), json: f.json),
    'las fechas del proveedor',
    FechasDelProveedor.deJson,
  );

  /// Qué se le pide al proveedor en [periodo] («2026-12») y cuándo vence cada cosa.
  Future<Result<CalendarioDelProveedor>> calendarioDelProveedor(String empresaId, String ligaId, String periodo) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/suppliers/$ligaId/calendar'), query: {'period': periodo}),
        'el calendario del proveedor',
        CalendarioDelProveedor.deJson,
      );

  /// Del lado del cliente: la lista de trabajadores del servicio en [periodo] («2027-01»).
  Future<Result<ListaDeTrabajadores>> listaDelProveedor(String empresaId, String ligaId, String periodo) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/suppliers/$ligaId/staff-list'), query: {'period': periodo}),
        'la lista de trabajadores',
        ListaDeTrabajadores.deJson,
      );

  /// Del lado del proveedor: la lista que armó Cumple con su personal del servicio.
  Future<Result<ListaDeTrabajadores>> listaDelServicio(String empresaId, String ligaId, String periodo) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/clients/$ligaId/staff-list'), query: {'period': periodo}),
        'la lista de trabajadores',
        ListaDeTrabajadores.deJson,
      );

  /// «Confirmar la lista de enero». Devuelve cómo quedó.
  Future<Result<ListaDeTrabajadores>> confirmarLista(String empresaId, String ligaId, String periodo) async => leerUno(
    await _api.post(_ruta(empresaId, '/clients/$ligaId/staff-list/confirm'), json: {'period': periodo}),
    'la lista de trabajadores',
    ListaDeTrabajadores.deJson,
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

  // ---------------------------------------------------------------------------
  // 5B · el personal del servicio (cumple.entregas.capturar; el cliente, cumple.proveedores.ver)
  // ---------------------------------------------------------------------------

  /// La gente de un servicio: [yaNoEstan] falso, la que está; verdadero, la que se quitó.
  Future<Result<List<PersonaDelServicio>>> personal(
    String empresaId,
    String ligaId, {
    required String periodo,
    bool yaNoEstan = false,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/clients/$ligaId/workers'),
      query: {'tab': yaNoEstan ? 'ya_no_estan' : 'en_el_servicio', 'period': periodo},
    ),
    'el personal',
    (j) => _items(j, PersonaDelServicio.deJson),
  );

  Future<Result<PersonaDelServicio>> agregarPersona(String empresaId, String ligaId, DatosDePersona d) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/clients/$ligaId/workers'), json: d.json),
        'la persona',
        PersonaDelServicio.deJson,
      );

  /// «Traer de mi personal». Responde cuántas se trajeron.
  Future<Result<int>> traerPersonal(String empresaId, String ligaId, List<String> personas, DateTime desde) async =>
      leerUno(
        await _api.post(
          _ruta(empresaId, '/clients/$ligaId/workers/bring'),
          json: {'workerIds': personas, 'startsOn': claveDeDia(desde)},
        ),
        'la gente que trajiste',
        (j) => (j['brought'] as num?)?.toInt() ?? 0,
      );

  /// «Eliminar»: desde [desde] ya no está. Responde si se borró del todo (nunca contó en un mes).
  Future<Result<bool>> quitarDelServicio(String empresaId, String ligaId, String asignacionId, DateTime desde) async =>
      leerUno(
        await _api.post(
          _ruta(empresaId, '/clients/$ligaId/workers/$asignacionId/remove'),
          json: {'endsOn': claveDeDia(desde)},
        ),
        'el cambio',
        (j) => j['deleted'] == true,
      );

  Future<Result<List<PersonaDelPersonal>>> todoMiPersonal(String empresaId, String ligaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/workers'), query: {'linkId': ligaId}),
    'tu personal',
    (j) => _items(j, PersonaDelPersonal.deJson),
  );

  /// Los datos completos, sólo para «Editar».
  Future<Result<DatosDePersona>> datosDePersona(String empresaId, String personaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/workers/$personaId')),
    'los datos de la persona',
    DatosDePersona.deJson,
  );

  Future<Result<void>> editarPersona(String empresaId, String personaId, DatosDePersona d) async =>
      _sinCuerpo(await _api.put(_ruta(empresaId, '/workers/$personaId'), json: d.json));

  /// El alta del IMSS de una persona, en PDF.
  Future<Result<void>> subirAlta(String empresaId, String personaId, String nombre, Uint8List bytes) async =>
      _sinCuerpo(
        await _api.postMultipart(
          _ruta(empresaId, '/workers/$personaId/imss'),
          campo: 'file',
          nombreDeArchivo: nombre,
          bytes: bytes,
          timeout: const Duration(minutes: 2),
        ),
      );

  Future<Result<ArchivoParaAbrir>> formatoDePersonal(String empresaId) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/workers/template')),
    nombre: 'formato-personal-cumple.xlsx',
    tipo: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );

  /// Sin [guardar], sólo dice qué entra y qué no; con [guardar], guarda las buenas.
  Future<Result<ResultadoDeCarga>> cargarExcel(
    String empresaId,
    String ligaId,
    String nombre,
    Uint8List bytes, {
    required bool guardar,
  }) async => leerUno(
    await _api.postMultipart(
      _ruta(empresaId, '/clients/$ligaId/workers/import${guardar ? '?save=true' : ''}'),
      campo: 'file',
      nombreDeArchivo: nombre,
      bytes: bytes,
      timeout: const Duration(minutes: 2),
    ),
    'lo que dice el Excel',
    ResultadoDeCarga.deJson,
  );

  /// Del lado del cliente: la gente del servicio en un mes, con su cruce (imagen 11).
  Future<Result<CruceDelServicio>> cruceDelProveedor(String empresaId, String ligaId, String periodo) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/suppliers/$ligaId/workers'), query: {'period': periodo}),
        'el cruce del mes',
        CruceDelServicio.deJson,
      );

  // ---------------------------------------------------------------------------
  // Complemento de pago (REP, 0134)
  // ---------------------------------------------------------------------------

  /// Del lado del proveedor: los complementos que le ha entregado a ese cliente, mes por mes.
  Future<Result<ComplementosDePago>> complementosParaElCliente(String empresaId, String ligaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/clients/$ligaId/payment-receipts')),
    'los complementos de pago',
    ComplementosDePago.deJson,
  );

  /// Del lado del cliente: los complementos de su proveedor. Los importes vienen nulos sin
  /// «Ver importes y facturas» (`amountsVisible`).
  Future<Result<ComplementosDePago>> complementosDelProveedor(String empresaId, String ligaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/suppliers/$ligaId/payment-receipts')),
    'los complementos de pago',
    ComplementosDePago.deJson,
  );

  /// Del lado del proveedor: quién lo invitó.
  Future<Result<List<LigaDeCumple>>> clientes(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/clients')),
    'tus clientes',
    (j) => _items(j, LigaDeCumple.deJson),
  );

  // ---------------------------------------------------------------------------
  // 5C · el semáforo y los pagos (0118)
  // ---------------------------------------------------------------------------

  /// El Inicio del cliente: cada proveedor con su color (cumple.proveedores.ver).
  Future<Result<SemaforoDelCliente>> semaforo(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/status')),
    'el semáforo',
    SemaforoDelCliente.deJson,
  );

  /// La lista de pagos de [dia]; sin día, el siguiente día de pago.
  Future<Result<PagosDelDia>> pagosDelDia(String empresaId, {DiaDeNegocio? dia}) async => leerUno(
    await _api.get(_ruta(empresaId, '/payments'), query: {if (dia != null) 'date': dia.enTexto}),
    'la lista de pagos',
    PagosDelDia.deJson,
  );

  Future<Result<ArchivoParaAbrir>> excelDePagos(String empresaId, {DiaDeNegocio? dia}) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/payments/excel'), query: {if (dia != null) 'date': dia.enTexto}),
    nombre: 'pagos-cumple.xlsx',
    tipo: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );

  // ---------------------------------------------------------------------------
  // CU-6B · la evidencia de cada pago
  // ---------------------------------------------------------------------------

  /// Los pagos marcados del [mes] («2026-12»); sin mes, el de hoy.
  Future<Result<EvidenciaDelMes>> evidencia(String empresaId, {String? mes}) async => leerUno(
    await _api.get(_ruta(empresaId, '/evidence'), query: {if (mes != null) 'period': mes}),
    'la evidencia del mes',
    EvidenciaDelMes.deJson,
  );

  /// El expediente de un pago: el PDF con el logo de la empresa y los archivos originales, en un ZIP.
  Future<Result<ArchivoParaAbrir>> expediente(String empresaId, PagoConEvidencia pago) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/evidence/${pago.id}/zip')),
    nombre: 'Expediente-${pago.diaDePago?.enTexto ?? 'pago'}.zip',
    tipo: 'application/zip',
  );

  /// «Descargar todo el mes»: los expedientes del [mes] en un ZIP.
  Future<Result<ArchivoParaAbrir>> evidenciaDelMes(String empresaId, String mes) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/evidence/zip'), query: {'period': mes}),
    nombre: 'Evidencia-Cumple-$mes.zip',
    tipo: 'application/zip',
  );

  /// «Marcar pagados». En rojo pide `cumple.pagos.con_faltantes` y el [motivo].
  Future<Result<MarcadoDePagos>> marcarPagados(
    String empresaId, {
    required List<String> ligas,
    required DiaDeNegocio dia,
    String? motivo,
    DiaDeNegocio? salioEl,
    Map<String, int> importes = const {},
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/payments'),
      json: {
        'linkIds': ligas,
        'payDate': dia.enTexto,
        if (motivo != null && motivo.trim().isNotEmpty) 'reason': motivo.trim(),
        // CU-6: el día en que salió el dinero y lo que se pagó a cada uno (en pesos con centavos).
        if (salioEl != null) 'paidOn': salioEl.enTexto,
        if (importes.isNotEmpty)
          'amounts': [
            for (final e in importes.entries) {'linkId': e.key, 'amount': e.value / 100},
          ],
      },
    ),
    'lo marcado',
    (j) => (marcados: j['marked'] is int ? j['marked'] as int : 0, yaEstaban: j['already'] is int ? j['already'] as int : 0),
  );

  /// Del lado del proveedor: su color con cada cliente (cumple.clientes.ver).
  Future<Result<List<EstadoConMiCliente>>> estadoConMisClientes(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/clients/status')),
    'el semáforo con tus clientes',
    (j) => _items(j, EstadoConMiCliente.deJson),
  );

  // ---------------------------------------------------------------------------
  // CU-9 · la campana y los correos
  // ---------------------------------------------------------------------------

  /// Los avisos de Cumple para la campana, en una sola lectura. Sin montos.
  Future<Result<CampanaDeCumple>> campana(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/bell')),
    'los avisos de Cumple',
    CampanaDeCumple.deJson,
  );

  /// Los correos de Cumple de quien tiene la sesión, y si cada uno está prendido.
  Future<Result<MisCorreosDeCumple>> misCorreos(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/my-emails')),
    'tus correos de Cumple',
    MisCorreosDeCumple.deJson,
  );

  /// Prende o apaga un grupo de correos para quien tiene la sesión.
  Future<Result<void>> cambiarCorreo(String empresaId, String grupo, {required bool prendido}) async => _sinCuerpo(
    await _api.put(_ruta(empresaId, '/my-emails/$grupo'), json: {'enabled': prendido}),
  );

  /// CU-10 · en qué va el plan de Cumple de la organización (al corriente, por vencer, gracia,
  /// pausa…). Sale de `commercial` del plan del producto; nulo si el servidor no lo manda.
  Future<Result<EstadoComercialDeCumple?>> estadoDelPlan(String organizationId) async => leerUno(
    await _api.get('/organizations/$organizationId/products/cumple/plan'),
    'tu plan de Cumple',
    (j) => EstadoComercialDeCumple.deJson(j['commercial']),
  );
  // ---------------------------------------------------------------------------
  // FIRMA DE CONTRATOS (0127) · del lado del cliente (cumple.contratos.firmar para mandar)
  // ---------------------------------------------------------------------------

  static List<T> _itemsOLista<T>(Object? j, T Function(Map<String, dynamic>) leer) {
    final filas = j is Map<String, dynamic> ? j['items'] : j;
    return [
      if (filas is List)
        for (final x in filas)
          if (x is Map<String, dynamic>) leer(x),
    ];
  }

  Result<List<T>> _lista<T>(Result<ApiRespuesta> respuesta, String que, T Function(Map<String, dynamic>) leer) =>
      respuesta.when(
        failure: Result.failure,
        ok: (r) => r.esExitosa
            ? r.decodificar().when(failure: Result.failure, ok: (j) => Result.ok(_itemsOLista(j, leer)))
            : Result.failure(ApiErrorParser.interpretar(r)),
      );

  /// Los envíos a firmar de un servicio, cancelados incluidos (la web los separa).
  Future<Result<List<EnvioAFirmar>>> enviosAFirmar(String empresaId, String ligaId) async => _lista(
    await _api.get(_ruta(empresaId, '/suppliers/$ligaId/signatures')),
    'los contratos a firmar',
    EnvioAFirmar.deJson,
  );

  /// «Enviar a firmar» o «Guardar borrador»: el PDF y los firmantes. Responde el id.
  Future<Result<String>> mandarAFirmar(
    String empresaId,
    String ligaId, {
    required String nombre,
    required Uint8List bytes,
    required EnvioPorMandar envio,
  }) async => leerUno(
    await _api.postMultipart(
      _ruta(empresaId, '/suppliers/$ligaId/signatures'),
      campo: 'file',
      nombreDeArchivo: nombre,
      bytes: bytes,
      otrosCampos: {'payload': jsonEncode(envio.json)},
      timeout: const Duration(minutes: 2),
    ),
    'el envío',
    (j) => j['id'] as String? ?? '',
  );

  Future<Result<DetalleDelEnvio>> envioAFirmar(String empresaId, String envioId) async => leerUno(
    await _api.get(_ruta(empresaId, '/signatures/$envioId')),
    'el contrato a firmar',
    DetalleDelEnvio.deJson,
  );

  /// Sólo en borrador: título, orden y firmantes.
  Future<Result<void>> cambiarBorrador(String empresaId, String envioId, EnvioPorMandar envio) async =>
      _sinCuerpo(await _api.put(_ruta(empresaId, '/signatures/$envioId'), json: envio.json));

  Future<Result<void>> enviarBorrador(String empresaId, String envioId) async =>
      _sinCuerpo(await _api.post(_ruta(empresaId, '/signatures/$envioId/send')));

  Future<Result<void>> cancelarEnvio(String empresaId, String envioId, String motivo) async => _sinCuerpo(
    await _api.post(_ruta(empresaId, '/signatures/$envioId/cancel'), json: {'reason': motivo.trim()}),
  );

  /// Enlace nuevo para ese firmante; el anterior deja de servir.
  Future<Result<void>> reenviarAFirmante(String empresaId, String envioId, int orden) async =>
      _sinCuerpo(await _api.post(_ruta(empresaId, '/signatures/$envioId/signers/$orden/resend')));

  Future<Result<ArchivoParaAbrir>> contratoOriginal(String empresaId, String envioId, String titulo) async =>
      leerArchivo(
        await _api.getBytes(_ruta(empresaId, '/signatures/$envioId/original')),
        nombre: '$titulo.pdf',
        tipo: 'application/pdf',
      );

  Future<Result<ArchivoParaAbrir>> contratoFirmado(String empresaId, String envioId, String titulo) async =>
      leerArchivo(
        await _api.getBytes(_ruta(empresaId, '/signatures/$envioId/signed')),
        nombre: '$titulo (firmado).pdf',
        tipo: 'application/pdf',
      );

  // ---------------------------------------------------------------------------
  // FIRMA DE CONTRATOS · del lado del proveedor (sólo los envíos de SUS servicios)
  // ---------------------------------------------------------------------------

  Future<Result<List<EnvioAFirmar>>> contratosDelCliente(String empresaId, String ligaId) async => _lista(
    await _api.get(_ruta(empresaId, '/clients/$ligaId/signatures')),
    'los contratos firmados',
    EnvioAFirmar.deJson,
  );

  Future<Result<ArchivoParaAbrir>> contratoFirmadoDelCliente(
    String empresaId,
    String ligaId,
    String envioId,
    String titulo,
  ) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/clients/$ligaId/signatures/$envioId/signed')),
    nombre: '$titulo (firmado).pdf',
    tipo: 'application/pdf',
  );

  /// «Entregar como mi contrato»: el PDF firmado pasa a ser la entrega «contrato» del proveedor.
  Future<Result<void>> entregarComoMiContrato(String empresaId, String ligaId, String envioId) async =>
      _sinCuerpo(await _api.post(_ruta(empresaId, '/clients/$ligaId/signatures/$envioId/deliver-as-contract')));

  // ---------------------------------------------------------------------------
  // CU-12 · el paquete para otros portales (lado del proveedor, cumple.entregas.capturar)
  // ---------------------------------------------------------------------------

  /// Las formas guardadas: las activas y las archivadas (la web las separa en su pestaña).
  Future<Result<List<FormaGuardada>>> formasDelPaquete(String empresaId) async {
    final activas = _lista(
      await _api.get(_ruta(empresaId, '/portal-profiles'), query: {'tab': 'activas'}),
      'las formas guardadas',
      FormaGuardada.deJson,
    );
    final archivadas = _lista(
      await _api.get(_ruta(empresaId, '/portal-profiles'), query: {'tab': 'archivadas'}),
      'las formas archivadas',
      FormaGuardada.deJson,
    );
    return activas.when(
      failure: Result.failure,
      ok: (a) => archivadas.when(failure: Result.failure, ok: (x) => Result.ok([...a, ...x])),
    );
  }

  /// Guarda una forma nueva. Responde su id (el servidor regresa la forma completa).
  Future<Result<String>> guardarForma(String empresaId, FormaPorGuardar forma) async => leerUno(
    await _api.post(_ruta(empresaId, '/portal-profiles'), json: forma.json),
    'la forma',
    (j) => j['id'] as String? ?? '',
  );

  Future<Result<void>> cambiarForma(String empresaId, String formaId, FormaPorGuardar forma) async =>
      _sinCuerpo(await _api.put(_ruta(empresaId, '/portal-profiles/$formaId'), json: forma.json));

  /// Se archiva, no se borra: pasa a «Archivadas».
  Future<Result<void>> archivarForma(String empresaId, String formaId) async =>
      _sinCuerpo(await _api.post(_ruta(empresaId, '/portal-profiles/$formaId/archive')));

  /// Regresa una forma archivada a «Activas» (409 si ya hay otra activa con su nombre).
  Future<Result<void>> regresarForma(String empresaId, String formaId) async =>
      _sinCuerpo(await _api.post(_ruta(empresaId, '/portal-profiles/$formaId/restore')));

  /// Qué entra, qué no y por qué, con el nombre final de cada archivo.
  Future<Result<VistaDelPaquete>> vistaDelPaquete(String empresaId, PedidoDelPaquete pedido) async => leerUno(
    await _api.post(_ruta(empresaId, '/portal-package/preview'), json: pedido.json),
    'el paquete',
    VistaDelPaquete.deJson,
  );

  /// El ZIP: documentos aceptados, índice en PDF y Excel del personal.
  Future<Result<ArchivoParaAbrir>> descargarPaquete(String empresaId, PedidoDelPaquete pedido, String nombre) async =>
      leerArchivo(
        await _api.postBytes(
          _ruta(empresaId, '/portal-package'),
          json: pedido.json,
          timeout: const Duration(minutes: 5),
        ),
        nombre: nombre,
        tipo: 'application/zip',
      );

  /// Todo el personal del proveedor, para elegir a quién lleva el paquete de otro portal.
  Future<Result<List<PersonaDelPersonal>>> todoElPersonal(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/workers')),
    'tu personal',
    (j) => _items(j, PersonaDelPersonal.deJson),
  );
}

/// El nombre original que manda el servidor en `Content-Disposition`, si viene.
String? nombreDeDescarga(Map<String, String> cabeceras) {
  final d = cabeceras['content-disposition'] ?? cabeceras['Content-Disposition'];
  if (d == null) return null;
  final utf = RegExp(r"filename\*=UTF-8''([^;]+)", caseSensitive: false).firstMatch(d);
  if (utf != null) return Uri.decodeComponent(utf[1]!.trim());
  final simple = RegExp(r'filename="?([^";]+)"?', caseSensitive: false).firstMatch(d);
  return simple?[1]?.trim();
}

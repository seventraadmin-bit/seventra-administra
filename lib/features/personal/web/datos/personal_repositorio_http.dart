import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/plantilla.dart';

/// **PERSONAL · consultar** (etapa 6), contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Sólo lee. Las altas, las bajas, las asignaciones y la ficha técnica nueva llegan en la
/// etapa 7 con sus propios permisos.
///
/// Cada bloque del expediente es una lectura aparte, y no por gusto: cada uno pide su
/// permiso (`personal.read`, `personal.sensitive.read`, `personal.sueldo.ver`), así que
/// a quien le falta uno se le cierra ese bloque y no el expediente entero.
class PersonalRepositorioHttp {
  const PersonalRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  /// Una página no se pide de más: con 50 se ve la pantalla llena y «Cargar más» trae el resto.
  static const tamanoDePagina = 50;

  static String _ruta(String empresaId, String resto) => CompanyRuta.de(empresaId, resto);

  // =========================================================================
  // Empleados
  // =========================================================================

  Future<Result<ResumenDePlantilla>> resumen(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/personnel/overview')),
    'la plantilla',
    ResumenDePlantilla.deJson,
  );

  /// Los activos, filtrados **en el servidor**: la lista pagina.
  Future<Result<PaginaDeEmpleados>> empleados(
    String empresaId, {
    FiltrosDeEmpleados filtros = const FiltrosDeEmpleados(),
    String? cursor,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/employees'),
      query: {
        ...filtros.enConsulta,
        if (cursor case final c?) 'cursor': c,
        'limit': '$tamanoDePagina',
      },
    ),
    'los empleados',
    PaginaDeEmpleados.deJson,
  );

  Future<Result<EmpleadoDeLaLista>> empleado(String empresaId, String empleadoId) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/employees/$empleadoId')),
        'el empleado',
        EmpleadoDeLaLista.deJson,
      );

  /// Los puestos de la empresa, para el filtro. Pide el permiso de Organización: sin él,
  /// el filtro no aparece.
  Future<Result<List<OpcionDeFiltro>>> puestos(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/positions')),
    'los puestos',
    (j) => (id: j['id'] as String, nombre: j['name'] as String),
  );

  /// Las modalidades de turno, para el filtro. Pide el permiso de Comercial: sin él, el
  /// filtro no aparece.
  Future<Result<List<OpcionDeFiltro>>> turnos(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/shift-modalities')),
    'las modalidades de turno',
    (j) => (id: j['id'] as String, nombre: j['name'] as String),
  );

  /// La foto vigente. Sin foto el servidor contesta 404 y se ven las iniciales.
  Future<Result<ArchivoParaAbrir>> foto(String empresaId, String empleadoId) async =>
      leerArchivo(
        await _api.getBytes(_ruta(empresaId, '/employees/$empleadoId/photo/content')),
        nombre: 'foto',
        tipo: 'image/jpeg',
      );

  // =========================================================================
  // Expediente
  // =========================================================================

  Future<Result<DatosDeLaPersona>> persona(String empresaId, String personaId) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/people/$personaId')),
        'los datos de la persona',
        DatosDeLaPersona.deJson,
      );

  Future<Result<List<PeriodoLaboral>>> trayectoria(String empresaId, String empleadoId) async =>
      leerLista(
        await _api.get(_ruta(empresaId, '/employees/$empleadoId/career')),
        'el historial laboral',
        PeriodoLaboral.deJson,
      );

  /// Los antecedentes que conviene revisar antes de recontratar. Sólo avisan.
  Future<Result<List<Antecedente>>> antecedentes(String empresaId, String empleadoId) async =>
      leerUno(
        await _api.get(_ruta(empresaId, '/employees/$empleadoId/rehire-warning')),
        'los antecedentes',
        (j) => [
          for (final a in j['items'] as List) Antecedente.deJson(a as Map<String, dynamic>),
        ],
      );

  /// Los vigentes.
  Future<Result<List<DocumentoDelEmpleado>>> documentos(
    String empresaId,
    String empleadoId,
  ) async => leerLista(
    await _api.get(_ruta(empresaId, '/employees/$empleadoId/documents')),
    'los documentos',
    DocumentoDelEmpleado.deJson,
  );

  Future<Result<List<TipoDeDocumento>>> tiposDeDocumento(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/employee-document-types')),
    'los tipos de documento',
    TipoDeDocumento.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarDocumento(
    String empresaId,
    String empleadoId,
    DocumentoDelEmpleado d, {
    required String nombre,
  }) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/employees/$empleadoId/documents/${d.id}/content')),
    nombre: nombre,
    tipo: d.tipoDeArchivo,
  );

  Future<Result<List<FichaEmitida>>> fichas(String empresaId, String empleadoId) async =>
      leerLista(
        await _api.get(_ruta(empresaId, '/employees/$empleadoId/technical-sheets')),
        'las fichas técnicas',
        FichaEmitida.deJson,
      );

  Future<Result<ArchivoParaAbrir>> bajarFicha(
    String empresaId,
    String empleadoId,
    FichaEmitida f,
  ) async => leerArchivo(
    await _api.getBytes(
      _ruta(empresaId, '/employees/$empleadoId/technical-sheets/${f.id}/content'),
    ),
    nombre: '${f.folio}.pdf',
    tipo: 'application/pdf',
  );

  /// Pide `personal.sueldo.ver`.
  Future<Result<List<TramoDeSueldo>>> sueldos(String empresaId, String empleadoId) async =>
      leerLista(
        await _api.get(_ruta(empresaId, '/employees/$empleadoId/salary-terms')),
        'el sueldo',
        TramoDeSueldo.deJson,
      );

  /// Pide `personal.sensitive.read`.
  Future<Result<List<Evaluacion>>> evaluaciones(String empresaId, String empleadoId) async =>
      leerLista(
        await _api.get(_ruta(empresaId, '/employees/$empleadoId/evaluations')),
        'las evaluaciones',
        Evaluacion.deJson,
      );

  /// Pide `personal.sensitive.read`. Sin capturar, el servidor contesta 404.
  Future<Result<DatosBancarios>> banco(String empresaId, String empleadoId) async => leerUno(
    await _api.get(_ruta(empresaId, '/employees/$empleadoId/banking')),
    'los datos bancarios',
    DatosBancarios.deJson,
  );

  // =========================================================================
  // Bajas
  // =========================================================================

  /// Las fechas son inclusivas; sin ellas, el mes en curso.
  Future<Result<InformeDeBajas>> bajas(
    String empresaId, {
    DiaDeNegocio? desde,
    DiaDeNegocio? hasta,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/personnel/terminations'),
      query: sinNulos({'from': desde?.enTexto, 'to': hasta?.enTexto}),
    ),
    'las bajas',
    InformeDeBajas.deJson,
  );
}

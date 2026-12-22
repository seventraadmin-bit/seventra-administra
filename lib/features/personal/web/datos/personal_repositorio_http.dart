import 'dart:typed_data';

import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../comercial/web/modelos/condicion_comercial.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/captura.dart';
import '../modelos/movimientos.dart';
import '../modelos/plantilla.dart';
import '../../../activos/web/datos/activos_repositorio_http.dart';
import '../../../compras_inventario/web/datos/compras_inventario_repositorio_http.dart';
import 'descuentos_repositorio_http.dart';
import 'nomina_repositorio_http.dart';
import 'tiempos_extra_repositorio_http.dart';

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

  /// PERSONAL 7C — los tiempos extra, con la misma conexión.
  TiemposExtraRepositorioHttp get tiemposExtra => TiemposExtraRepositorioHttp(_api);

  NominaRepositorioHttp get nomina => NominaRepositorioHttp(_api);

  /// NÓMINA 8D — los préstamos y descuentos al personal, con la misma conexión.
  DescuentosRepositorioHttp get descuentos => DescuentosRepositorioHttp(_api);

  /// ACTIVOS 9C — lo que tiene a cargo quien se da de baja, con la misma conexión.
  ActivosRepositorioHttp get activos => ActivosRepositorioHttp(_api);

  /// COMPRAS E INVENTARIO 10B — el uniforme y equipo de quien se da de baja.
  ComprasInventarioRepositorioHttp get inventario => ComprasInventarioRepositorioHttp(_api);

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
  // Capturar (Personal 7A)
  // =========================================================================

  /// Pide `personal.manage`. CURP o NSS repetidos: 409 `identificador_duplicado`.
  Future<Result<PersonaCreada>> crearPersona(String empresaId, PersonaPorGuardar p) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/people'), json: p.enJson),
        'la persona',
        PersonaCreada.deJson,
      );

  /// **Reemplaza a la persona entera.** Sin el permiso de datos protegidos, CURP, RFC, NSS,
  /// teléfono y correo vacíos se quedan como estaban.
  Future<Result<void>> corregirPersona(
    String empresaId,
    String personaId,
    PersonaPorGuardar p,
  ) async => _sinCuerpo(await _api.patch(_ruta(empresaId, '/people/$personaId'), json: p.enJson));

  Future<Result<void>> guardarDomicilio(
    String empresaId,
    String personaId,
    DomicilioPorGuardar d,
  ) async => _sinCuerpo(
    await _api.put(_ruta(empresaId, '/people/$personaId/address'), json: d.enJson),
  );

  /// La persona ya existe: esto la vuelve empleado, con su número y su destino.
  Future<Result<Contratado>> contratar(
    String empresaId,
    String personaId,
    ContratacionPorGuardar c,
  ) async => leerUno(
    await _api.post(_ruta(empresaId, '/people/$personaId/hire'), json: c.enJson),
    'la contratación',
    Contratado.deJson,
  );

  /// Los servicios activos. Pide el permiso de Comercial: sin él no se elige servicio.
  Future<Result<List<ServicioParaElegir>>> serviciosActivos(String empresaId) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/services'),
      query: {'status': 'active', 'limit': '200'},
    ),
    'los servicios',
    (j) => [
      for (final s in j['items'] as List)
        (
          id: (s as Map<String, dynamic>)['id'] as String,
          nombre: s['name'] as String,
          cliente: s['clientCommercialName'] as String?,
        ),
    ],
  );

  /// Las posiciones contratadas del servicio, cada una con su sueldo de referencia si esta
  /// sesión puede verlo.
  Future<Result<List<PosicionDelServicio>>> posiciones(
    String empresaId,
    String servicioId, {
    required bool conSueldo,
  }) async {
    final lineas = leerLista(
      await _api.get(_ruta(empresaId, '/services/$servicioId/commercial-lines')),
      'las posiciones del servicio',
      LineaComercial.deJson,
    );

    switch (lineas) {
      case Err(:final failure):
        return Result.failure(failure);
      case Ok(:final value):
        final posiciones = [
          for (final l in value)
            if (PosicionDelServicio.de(l) case final p?) p,
        ];

        if (!conSueldo) return Result.ok(posiciones);

        // UNA POR POSICIÓN, juntas: un servicio tiene pocas. Sin referencia, el sueldo se
        // escribe a mano; no es un error.
        final sueldos = await Future.wait([
          for (final p in posiciones)
            _api.get(
              _ruta(empresaId, '/services/$servicioId/commercial-lines/${p.lineaId}/salary-references'),
            ),
        ]);

        return Result.ok([
          for (final (i, p) in posiciones.indexed)
            p.conSueldo(
              leerLista(sueldos[i], 'el sueldo', SueldoDeReferencia.deJson).when(
                ok: (s) => s.where((x) => x.temporalidad == 'current').firstOrNull,
                failure: (_) => null,
              ),
            ),
        ]);
    }
  }

  /// Las sucursales activas. Pide el permiso de Organización.
  Future<Result<List<OpcionParaElegir>>> sucursales(String empresaId) async =>
      _activas(await _api.get(_ruta(empresaId, '/branches')), 'las sucursales');

  /// Los puestos activos, con su id para nombrar el de cada posición.
  Future<Result<List<OpcionParaElegir>>> puestosActivos(String empresaId) async =>
      _activas(await _api.get(_ruta(empresaId, '/positions')), 'los puestos');

  /// Organización dice «activa» a sus sucursales y a sus puestos.
  static Result<List<OpcionParaElegir>> _activas(Result<ApiRespuesta> r, String que) =>
      leerLista(
        r,
        que,
        (j) => (id: j['id'] as String, nombre: j['name'] as String, activa: j['status'] == 'activa'),
      ).when(
        ok: (t) => Result.ok([for (final x in t) if (x.activa) (id: x.id, nombre: x.nombre)]),
        failure: Result.failure,
      );

  Future<Result<List<BancoParaElegir>>> bancos(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/banks')),
    'los bancos',
    (j) => (codigo: j['code'] as String, nombre: j['name'] as String),
  );

  /// PNG o JPEG, hasta 5 MB. Sólo con el empleado ya creado.
  Future<Result<void>> subirFoto(
    String empresaId,
    String empleadoId, {
    required String nombre,
    required List<int> bytes,
  }) async => _sinCuerpo(
    await _api.putMultipart(
      _ruta(empresaId, '/employees/$empleadoId/photo'),
      campo: 'file',
      nombreDeArchivo: nombre,
      bytes: Uint8List.fromList(bytes),
    ),
  );

  /// PDF, JPEG o PNG, hasta 15 MB. Con [reemplaza], el vigente de ese tipo se cambia por éste.
  Future<Result<void>> subirDocumento(
    String empresaId,
    String empleadoId, {
    required String tipo,
    required String nombre,
    required List<int> bytes,
    String? reemplaza,
  }) async => _sinCuerpo(
    await _api.postMultipart(
      _ruta(
        empresaId,
        reemplaza == null
            ? '/employees/$empleadoId/documents'
            : '/employees/$empleadoId/documents/$reemplaza/replace',
      ),
      campo: 'file',
      nombreDeArchivo: nombre,
      bytes: Uint8List.fromList(bytes),
      otrosCampos: reemplaza == null ? {'documentType': tipo} : const {},
    ),
  );

  /// Pide `personal.sensitive.manage`.
  Future<Result<EvaluacionCreada>> registrarEvaluacion(
    String empresaId,
    String empleadoId,
    EvaluacionPorGuardar e,
  ) async => leerUno(
    await _api.post(_ruta(empresaId, '/employees/$empleadoId/evaluations'), json: e.enJson),
    'la evaluación',
    (j) => (id: j['id'] as String),
  );

  /// El PDF del laboratorio o del estudio. Sólo PDF.
  Future<Result<void>> subirInforme(
    String empresaId,
    String empleadoId,
    String evaluacionId, {
    required String nombre,
    required List<int> bytes,
  }) async => _sinCuerpo(
    await _api.putMultipart(
      _ruta(empresaId, '/employees/$empleadoId/evaluations/$evaluacionId/report'),
      campo: 'file',
      nombreDeArchivo: nombre,
      bytes: Uint8List.fromList(bytes),
    ),
  );

  /// Pide `personal.sensitive.manage`.
  Future<Result<void>> guardarBanco(String empresaId, String empleadoId, BancoPorGuardar b) async =>
      _sinCuerpo(
        await _api.put(_ruta(empresaId, '/employees/$empleadoId/banking'), json: b.enJson),
      );

  Future<Result<void>> guardarPerfil(
    String empresaId,
    String empleadoId,
    PerfilPorGuardar p,
  ) async => _sinCuerpo(
    await _api.put(
      _ruta(empresaId, '/employees/$empleadoId/professional-profile'),
      json: p.enJson,
    ),
  );

  /// Lo que importa de una escritura es si quedó; lo que contesta se vuelve a leer.
  static Result<void> _sinCuerpo(Result<ApiRespuesta> respuesta) => respuesta.when(
    failure: Result.failure,
    ok: (r) => r.esExitosa ? const Result.ok(null) : Result.failure(ApiErrorParser.interpretar(r)),
  );

  // =========================================================================
  // Mover (Personal 7B)
  // =========================================================================

  /// Dónde ha estado, el más nuevo primero. Pide `personal.read`.
  Future<Result<List<DestinoDelHistorial>>> destinos(String empresaId, String empleadoId) async =>
      leerLista(
        await _api.get(_ruta(empresaId, '/employees/$empleadoId/assignment-history')),
        'sus destinos',
        DestinoDelHistorial.deJson,
      );

  /// Las posiciones contratadas que hoy tienen menos gente de la que pide el cliente.
  /// INICIO 13A — las plazas de cada servicio activo.
  Future<Result<PlazasDeLaEmpresa>> plazas(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/personnel/coverage')),
    'las plazas',
    PlazasDeLaEmpresa.deJson,
  );

  Future<Result<List<Vacante>>> vacantes(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/personnel/vacancies')),
    'las posiciones sin cubrir',
    Vacante.deJson,
  );

  /// Abre su destino nuevo; el servidor cierra el anterior **el día antes**. Sin destino
  /// abierto, sólo lo asigna. Pide `personal.manage`.
  Future<Result<void>> cambiarDeServicio(
    String empresaId,
    String empleadoId,
    ContratacionPorGuardar destino,
  ) async => _sinCuerpo(
    await _api.post(
      _ruta(empresaId, '/employees/$empleadoId/assignments'),
      json: destino.enJson,
    ),
  );

  /// Lo saca del servicio **sin darlo de baja**: queda «Sin asignar». Pide `personal.manage`.
  Future<Result<void>> retirar(String empresaId, String empleadoId, RetiroPorGuardar r) async =>
      _sinCuerpo(
        await _api.post(
          _ruta(empresaId, '/employees/$empleadoId/assignments/current/end'),
          json: r.enJson,
        ),
      );

  /// Un tramo nuevo de sueldo y bono. Con fecha futura queda **programado**. Pide
  /// `personal.sueldo.cambiar`.
  Future<Result<void>> cambiarSueldo(
    String empresaId,
    String empleadoId,
    SueldoPorGuardar s,
  ) async => _sinCuerpo(
    await _api.post(_ruta(empresaId, '/employees/$empleadoId/salary-terms'), json: s.enJson),
  );

  /// Corrige un tramo mal capturado: queda anulado, con su motivo, y en su lugar el bueno
  /// con las mismas fechas. Pide `personal.sueldo.cambiar`.
  Future<Result<void>> anularSueldo(
    String empresaId,
    String empleadoId,
    String tramoId, {
    required int sueldoMenores,
    required int bonoMenores,
    required String motivo,
    String moneda = 'MXN',
    bool porDia = false,
  }) async => _sinCuerpo(
    await _api.post(
      _ruta(empresaId, '/employees/$empleadoId/salary-terms/$tramoId/invalidate'),
      json: {
        ...sueldoEnJson(porDia: porDia, menores: sueldoMenores, bonoMenores: bonoMenores, moneda: moneda),
        'reason': motivo.trim(),
      },
    ),
  );

  Future<Result<List<MotivoDeBaja>>> motivosDeBaja(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/termination-reasons')),
    'los motivos de baja',
    MotivoDeBaja.deJson,
  );

  /// Cierra su periodo y su destino. Pide `personal.manage`.
  Future<Result<void>> darDeBaja(String empresaId, String empleadoId, BajaPorGuardar b) async =>
      _sinCuerpo(
        await _api.post(_ruta(empresaId, '/employees/$empleadoId/terminate'), json: b.enJson),
      );

  /// Le abre un periodo nuevo con el **mismo número**. Pide `personal.manage`.
  Future<Result<void>> reingresar(
    String empresaId,
    String empleadoId,
    ReingresoPorGuardar r,
  ) async => _sinCuerpo(
    await _api.post(_ruta(empresaId, '/employees/$empleadoId/rehire'), json: r.enJson),
  );

  /// Qué secciones puede llevar su ficha y con qué evaluaciones.
  Future<Result<OpcionesDeFicha>> opcionesDeFicha(String empresaId, String empleadoId) async =>
      leerUno(
        await _api.get(
          _ruta(empresaId, '/employees/$empleadoId/technical-sheet/available-fields'),
        ),
        'las secciones de la ficha',
        OpcionesDeFicha.deJson,
      );

  /// El PDF como quedaría, **sin folio y sin guardarlo**.
  Future<Result<ArchivoParaAbrir>> vistaPreviaDeFicha(
    String empresaId,
    String empleadoId,
    FichaPorPedir f,
  ) async => leerArchivo(
    await _api.postBytes(
      _ruta(empresaId, '/employees/$empleadoId/technical-sheet/preview'),
      json: f.enJson,
    ),
    nombre: 'vista-previa-ficha.pdf',
    tipo: 'application/pdf',
  );

  /// La genera con su folio y queda en «Fichas técnicas». Pide `personal.manage`.
  Future<Result<FichaGenerada>> generarFicha(
    String empresaId,
    String empleadoId,
    FichaPorPedir f,
  ) async => leerUno(
    await _api.post(_ruta(empresaId, '/employees/$empleadoId/technical-sheets'), json: f.enJson),
    'la ficha técnica',
    (j) => (id: j['id'] as String, folio: j['folio'] as String),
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

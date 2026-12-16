// W1 · CONTRATOS EN LA WEB. Lo trajo el bloque de la instantánea de contratos: los modelos
// y este repositorio nacen leyendo respuestas de verdad —las seis instantáneas que captura
// `ContratoConLaWebTests` en el otro repositorio—, no de memoria.

import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/api/api_error_parser.dart';
import '../../../../core/api/api_respuesta.dart';
import '../../../../core/api/lectura_del_contrato.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/contrato.dart';
import '../modelos/contrato_por_atender.dart';
// 🔑 LA CONDICIÓN QUE SE MANDA ES LA MISMA, y por eso se importa en vez de copiarse: el alta
// completa de un contrato escribe las mismas condiciones que el alta suelta de una línea.
import 'cobro_repositorio_http.dart' show CobroEnviado;
import 'condiciones_repositorio_http.dart' show CondicionEnviada;
import 'servicios_repositorio_http.dart' show PrecioRenovado;

/// Lo que se decide para **un servicio** dentro de la renovación de un contrato.
///
/// 🔑 **Los precios son [PrecioRenovado], el MISMO tipo que renovar un servicio por su
/// cuenta**: las tres salidas por línea —mismo precio, precio nuevo o darla de baja— son las
/// mismas, y un segundo tipo con los mismos campos acabaría admitiendo lo que el otro
/// rechaza.
class ServicioRenovadoEnviado {
  const ServicioRenovadoEnviado({required this.servicioId, required this.precios});

  final String servicioId;

  /// **Todas las líneas que cobran** de ese servicio. Si falta alguna, el servidor responde
  /// 400 y la nombra: una línea que se quede fuera arrancaría el periodo nuevo sin precio.
  final List<PrecioRenovado> precios;
}

/// Los contratos de una empresa contra la API.
///
/// **Devuelve `Result`, nunca lanza**, y la traducción de un fallo HTTP la hace
/// [ApiErrorParser].
///
/// ## 🚫 RENOVAR UN CONTRATO ES UNA SOLA PETICIÓN, y por eso no hay `activar` aquí todavía
///
/// `POST /contracts/{id}/renew` **activa la renovación y renueva los precios de todos los
/// servicios que cubre, en una transacción**. Era lo que antes se hacía en N llamadas —activar
/// y luego renovar cada servicio—, y si la tercera fallaba quedaba medio contrato con precios
/// nuevos: eso **factura mal**.
///
/// ⚠️ **El cuerpo NO lleva ninguna fecha.** El término de cada servicio y el primer día de
/// los precios **se derivan del contrato nuevo**; mandarlas permitiría renovar los precios con
/// un periodo que no es el del contrato que se activa.
///
/// ## Los códigos que esta pantalla tiene que distinguir
///
/// Un 409 de esta ruta puede ser cuatro cosas distintas con cuatro salidas distintas, y por
/// eso se exponen como constantes en vez de compararse contra el 409 pelado.
class ContratosRepositorioHttp {
  const ContratosRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  /// El contrato **no renueva a ninguno**, así que no hay nada que renovar: lo que procede es
  /// **activarlo**.
  static const String codigoNoEsRenovacion = 'no_es_renovacion';

  /// Un servicio cubierto **vive más allá del fin del contrato nuevo**. La renovación alarga
  /// y nunca acorta, así que la salida es **acortarlo primero** desde «Programar término».
  static const String codigoTerminoPosterior = 'termino_posterior_al_contrato';

  /// La renovación dejaría **días sin condición vigente**. La salida es prorrogar al mismo
  /// precio desde el día siguiente al término anterior.
  static const String codigoHuecoSinCobrar = 'hueco_sin_cobrar';

  /// Un servicio cubierto está **terminado**: reactivarlo es un cambio de estatus y se pide
  /// en la ficha del servicio, no aquí.
  static const String codigoServicioTerminado = 'servicio_terminado';

  // =========================================================================
  // Lectura
  // =========================================================================

  /// Los contratos de la empresa, con sus tres derivaciones ya resueltas.
  ///
  /// ⚠️ **No pagina**, y es el servidor quien lo decide así: una empresa tiene decenas de
  /// contratos, no miles.
  ///
  /// [servicioId] trae **los contratos que cubren UN servicio**, que es una lista y no un
  /// campo: un servicio puede estar cubierto por varios a lo largo del tiempo.
  Future<Result<List<Contrato>>> contratos({
    required String empresaId,
    String? clienteId,
    EstatusDeContrato? estatus,
    String? servicioId,
    String? texto,
  }) async => _lista(
    await _api.get(
      CompanyRuta.de(empresaId, '/contracts'),
      query: {
        if (clienteId != null) 'clientId': clienteId,
        if (estatus != null) 'status': estatus.codigo,
        if (servicioId != null) 'serviceId': servicioId,
        // SE RECORTA Y SE OMITE SI QUEDA VACÍO, igual que en los otros listados: mandar
        // `query=` haría buscar la cadena vacía, que casa con todo.
        if (texto != null && texto.trim().isNotEmpty) 'query': texto.trim(),
      },
    ),
    'los contratos',
    Contrato.deJson,
  );

  /// Los contratos **que piden algo hoy**, de todos los clientes y lo más urgente primero.
  /// Cuáles son y por qué lo decide el servidor, con su día de negocio.
  Future<Result<List<ContratoPorAtender>>> porAtender({
    required String empresaId,
  }) async => _lista(
    await _api.get(CompanyRuta.de(empresaId, '/contracts/attention')),
    'los contratos por atender',
    ContratoPorAtender.deJson,
  );

  Future<Result<Contrato>> contrato({
    required String empresaId,
    required String contratoId,
  }) async => _uno(
    await _api.get(CompanyRuta.de(empresaId, '/contracts/$contratoId')),
    'el contrato',
    Contrato.deJson,
  );

  /// Los contratos que **renuevan a éste**. Cero o uno.
  Future<Result<List<Contrato>>> renovaciones({
    required String empresaId,
    required String contratoId,
  }) async => _lista(
    await _api.get(CompanyRuta.de(empresaId, '/contracts/$contratoId/renewals')),
    'las renovaciones del contrato',
    Contrato.deJson,
  );

  /// Los servicios que cubre el contrato.
  ///
  /// Con [todos] también vienen los **desvinculados**, que es historia contractual: saber qué
  /// cubrió un contrato y hasta cuándo es justo lo que se le pregunta después.
  Future<Result<List<VinculoDeServicio>>> servicios({
    required String empresaId,
    required String contratoId,
    bool todos = false,
  }) async => _lista(
    await _api.get(
      CompanyRuta.de(empresaId, '/contracts/$contratoId/services'),
      query: {if (todos) 'all': 'true'},
    ),
    'los servicios del contrato',
    VinculoDeServicio.deJson,
  );

  /// Los convenios del contrato, **del último al primero**.
  Future<Result<List<ConvenioModificatorio>>> convenios({
    required String empresaId,
    required String contratoId,
  }) async => _lista(
    await _api.get(CompanyRuta.de(empresaId, '/contracts/$contratoId/amendments')),
    'los convenios del contrato',
    ConvenioModificatorio.deJson,
  );

  // =========================================================================
  // Alta y correcciones
  // =========================================================================

  /// Da de alta un contrato. **Nace SIEMPRE en borrador**, así que no hay campo de estado.
  ///
  /// 🔑 **[renuevaAlContratoId] va aquí y no en una ruta aparte:** la renovación **es** una
  /// creación enlazada. Lo que hay que poder exhibir son **los dos papeles**, no uno
  /// transformado.
  ///
  /// El folio `CTR` **no se manda**: lo asigna el contador de la empresa.
  Future<Result<Contrato>> crear({
    required String empresaId,
    required String clienteId,
    required String titulo,
    DiaDeNegocio? firma,
    DiaDeNegocio? inicio,
    DiaDeNegocio? fin,
    int? diasDeAviso,
    bool? renovacionAutomatica,
    String? renuevaAlContratoId,
    String? observaciones,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/clients/$clienteId/contracts'),
      json: {
        'title': titulo,
        'signedOn': firma?.enTexto,
        'startsOn': inicio?.enTexto,
        'endsOn': fin?.enTexto,
        'noticeDays': diasDeAviso,
        'autoRenew': renovacionAutomatica,
        'renewsContractId': renuevaAlContratoId,
        'notes': observaciones,
      },
    ),
    'el contrato',
    Contrato.deJson,
  );

  /// Corrige los metadatos que el estado permite.
  ///
  /// ⚠️ **La matriz de editabilidad es del servidor**, y la pantalla la respeta en vez de
  /// repetirla: el título y las observaciones en los tres estados, las fechas de firma e
  /// inicio **sólo en borrador**, y estando activo **la fecha de término sólo cambia por
  /// convenio**. Mandar algo que el estado no admite responde 409.
  ///
  /// 🚫 **Lo que no se manda no se toca**, así que para vaciar un texto va la cadena vacía
  /// y no un nulo.
  Future<Result<Contrato>> modificar({
    required String empresaId,
    required String contratoId,
    String? titulo,
    DiaDeNegocio? firma,
    DiaDeNegocio? inicio,
    DiaDeNegocio? fin,
    int? diasDeAviso,
    bool? renovacionAutomatica,
    String? observaciones,
  }) async => _uno(
    await _api.patch(
      CompanyRuta.de(empresaId, '/contracts/$contratoId'),
      json: {
        if (titulo != null) 'title': titulo,
        if (firma != null) 'signedOn': firma.enTexto,
        if (inicio != null) 'startsOn': inicio.enTexto,
        if (fin != null) 'endsOn': fin.enTexto,
        if (diasDeAviso != null) 'noticeDays': diasDeAviso,
        if (renovacionAutomatica != null) 'autoRenew': renovacionAutomatica,
        if (observaciones != null) 'notes': observaciones,
      },
    ),
    'el contrato',
    Contrato.deJson,
  );

  /// **C7-1 · EL ALTA COMPLETA: el contrato, sus servicios y sus líneas en UNA petición.**
  ///
  /// 🔑 **De dónde sale (dueño, 10-dic-2026, cambio «b» de C7):** «todo o nada al guardar,
  /// pero sin perder lo capturado». Con [crear] + [vincular] + `crearLinea` serían cuatro
  /// peticiones, y un fallo en la tercera deja **medio contrato** escrito — que en pantalla
  /// no se distingue de uno entero.
  ///
  /// 🚫 **SIN `renewsContractId`, y no es un olvido:** un contrato nuevo **no renueva a
  /// ninguno**. Para renovar está [renovar], que entra por «Renovar» en la fila del que se
  /// acaba. El servidor **rechaza** ese campo aquí en lugar de ignorarlo.
  ///
  /// ⚠️ **[activar] por omisión es `false`** (cambio «c»): el paso 4 tiene dos botones y
  /// **nada marcado de antemano**.
  ///
  /// 🔑 **Y LA CONDICIÓN DE CADA LÍNEA VIAJA COMO `CondicionEnviada`, la misma que usa
  /// `crearLinea`.** No hay una segunda forma del cable: el día que una condición estrene un
  /// campo, las dos rutas lo mandan sin que nadie se acuerde de esta.
  Future<Result<AltaCompletaEscrita>> altaCompleta({
    required String empresaId,
    required String clienteId,
    required String titulo,
    required List<ServicioDelAlta> servicios,
    DiaDeNegocio? firma,
    DiaDeNegocio? inicio,
    DiaDeNegocio? fin,
    int? diasDeAviso,
    String? observaciones,
    bool renovacionAutomatica = false,
    bool activar = false,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/clients/$clienteId/contracts/with-services'),
      json: {
        'contract': {
          'title': titulo,
          'signedOn': firma?.enTexto,
          'startsOn': inicio?.enTexto,
          'endsOn': fin?.enTexto,
          'noticeDays': diasDeAviso,
          // 🚫 FALTABA, y la casilla se perdía en silencio (encontrado el 14-dic-2026): el
          // alta suelta sí la mandaba, y al pasar a esta ruta se quedó en la pantalla.
          'autoRenew': renovacionAutomatica,
          'notes': observaciones,
        },
        'services': [for (final s in servicios) s.aJson()],
        'activate': activar,
      },
    ),
    'el alta del contrato',
    AltaCompletaEscrita.deJson,
  );

  /// Activa el borrador. **Exige fecha de firma y de inicio.**
  ///
  /// ⚠️ **No exige ningún servicio vinculado**: un contrato puede estar firmado y vigente
  /// antes de que su cobertura se capture.
  ///
  /// 🚫 **Si el contrato RENUEVA a otro, activarlo ACORTA el anterior** por convenio —no lo
  /// termina—. Para renovar los precios en el mismo acto está [renovar].
  Future<Result<Contrato>> activar({
    required String empresaId,
    required String contratoId,
  }) async => _uno(
    await _api.post(CompanyRuta.de(empresaId, '/contracts/$contratoId/activate')),
    'el contrato',
    Contrato.deJson,
  );

  /// Termina el contrato activo. **Estado final e irreversible.**
  ///
  /// 🚫 **Terminar NO es renovar.** Terminar es cancelación y es definitiva; para dar paso a
  /// otro contrato se crea la renovación y se activa, que **acorta** éste.
  ///
  /// Sin [fecha] el servidor usa la de hoy. El motivo es texto libre.
  Future<Result<Contrato>> terminar({
    required String empresaId,
    required String contratoId,
    DiaDeNegocio? fecha,
    String? motivo,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/contracts/$contratoId/terminate'),
      json: {'terminatedOn': fecha?.enTexto, 'reason': motivo},
    ),
    'el contrato',
    Contrato.deJson,
  );

  /// **Cancela un contrato que TODAVÍA NO EMPIEZA.** No rige ni un día.
  ///
  /// 🚫 **NO LLEVA FECHA, y es la diferencia con [terminar]:** la pone el servidor en el día
  /// anterior al inicio, y desde la 0071 eso significa que el contrato **no ocupa ningún
  /// día** — así que otro puede empezar justo ahí. Decisión del dueño del 10-dic-2026:
  /// terminar y cancelar son **dos actos**.
  Future<Result<Contrato>> cancelar({
    required String empresaId,
    required String contratoId,
    String? motivo,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/contracts/$contratoId/cancel'),
      json: {'reason': motivo},
    ),
    'el contrato',
    Contrato.deJson,
  );

  /// Elimina un contrato **EN BORRADOR**.
  ///
  /// Es el único borrado físico del dominio, y sólo alcanza a algo que **nunca estuvo
  /// vigente**: de activo no se vuelve a borrador. Responde 409 si está activo o terminado,
  /// si otro lo renueva, o si tiene convenios.
  Future<Result<void>> eliminarBorrador({
    required String empresaId,
    required String contratoId,
  }) async => _nada(
    await _api.delete(CompanyRuta.de(empresaId, '/contracts/$contratoId')),
  );

  // =========================================================================
  // Cobertura y convenios
  // =========================================================================

  /// Vincula un servicio **del mismo cliente** al contrato.
  ///
  /// ⚠️ **Un servicio puede estar cubierto por varios contratos** —consecutivos—, así que
  /// lo que se rechaza no es «ya tiene contrato» sino **el mismo vínculo vivo dos veces**, y
  /// que dos contratos cuyas vigencias **se encimen** cubran el mismo servicio: eso responde
  /// 409 `servicio_solapa_con_otro_contrato` **nombrando el otro contrato**.
  Future<Result<VinculoDeServicio>> vincularServicio({
    required String empresaId,
    required String contratoId,
    required String servicioId,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/contracts/$contratoId/services'),
      json: {'serviceId': servicioId},
    ),
    'el vínculo con el servicio',
    VinculoDeServicio.deJson,
  );

  /// Desvincula un servicio. **La fila se cierra, no se borra.**
  Future<Result<void>> desvincularServicio({
    required String empresaId,
    required String contratoId,
    required String servicioId,
  }) async => _nada(
    await _api.delete(
      CompanyRuta.de(empresaId, '/contracts/$contratoId/services/$servicioId'),
    ),
  );

  /// Registra un convenio sobre un contrato **activo**. La secuencia la asigna el servidor.
  ///
  /// 🔑 **Con [nuevoFin] cambia la fecha de término EFECTIVA sin sobrescribir la pactada**:
  /// quedan los dos hechos legibles por separado.
  ///
  /// 🚫 **Un convenio no se modifica ni se borra:** se corrige registrando **otro
  /// posterior** cuya fecha efectiva lo desplace.
  Future<Result<ConvenioModificatorio>> crearConvenio({
    required String empresaId,
    required String contratoId,
    required String tipo,
    required String titulo,
    required DiaDeNegocio firma,
    required DiaDeNegocio efectoDesde,
    String? resumen,
    DiaDeNegocio? nuevoFin,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/contracts/$contratoId/amendments'),
      json: {
        'kind': tipo,
        'title': titulo,
        'signedOn': firma.enTexto,
        'effectiveOn': efectoDesde.enTexto,
        'summary': resumen,
        'newEndsOn': nuevoFin?.enTexto,
      },
    ),
    'el convenio',
    ConvenioModificatorio.deJson,
  );

  // =========================================================================
  // Renovar
  // =========================================================================

  /// **Renueva el contrato: lo activa y renueva los precios de los servicios que cubre.**
  ///
  /// El contrato tiene que ser un **borrador que cite a su predecesor**; si no, el servidor
  /// responde 409 [codigoNoEsRenovacion] y lo que procede es activarlo.
  ///
  /// ⚠️ **[servicios] lleva todos los servicios cubiertos que sigan cobrando.** Los que no
  /// tienen ninguna línea que cobre **no van**, y vuelven nombrados en
  /// [RenovacionDeContrato.avisos].
  ///
  /// 🚫 **Exige `clients_services.manage` Y `clients_services.pricing.manage`**: escribe
  /// condiciones comerciales, y un permiso no se ensancha.
  Future<Result<RenovacionDeContrato>> renovar({
    required String empresaId,
    required String contratoId,
    required List<ServicioRenovadoEnviado> servicios,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/contracts/$contratoId/renew'),
      json: {'services': _preciosAJson(servicios)},
    ),
    'la renovación del contrato',
    RenovacionDeContrato.deJson,
  );

  /// **C7-2 · Renovar con el mismo asistente: el sucesor de [contratoId], sus servicios y
  /// líneas nuevas y, si se activa, los precios de lo que ya cobraba, todo en una petición.**
  ///
  /// El cuerpo es el del [altaCompleta] más `prices`, que es **exactamente** el `services` de
  /// [renovar]. Todo o nada: si algo falla no queda ni el contrato.
  ///
  /// ⚠️ **Como borrador ([activar] falso) los [precios] no se aplican**: el motor guarda el
  /// papel, su cobertura y las líneas nuevas, y los precios se deciden al activarlo con
  /// «Renovar». Por eso aquí sólo viajan cuando se activa.
  ///
  /// 🚫 **Exige `clients_services.manage` Y `clients_services.pricing.manage`**, como
  /// [renovar].
  Future<Result<AltaCompletaEscrita>> renovacionCompleta({
    required String empresaId,
    required String contratoId,
    required String titulo,
    required List<ServicioDelAlta> servicios,
    required List<ServicioRenovadoEnviado> precios,
    DiaDeNegocio? firma,
    DiaDeNegocio? inicio,
    DiaDeNegocio? fin,
    int? diasDeAviso,
    String? observaciones,
    bool renovacionAutomatica = false,
    bool activar = false,
  }) async => _uno(
    await _api.post(
      CompanyRuta.de(empresaId, '/contracts/$contratoId/renewal-with-services'),
      json: {
        'contract': {
          'title': titulo,
          'signedOn': firma?.enTexto,
          'startsOn': inicio?.enTexto,
          'endsOn': fin?.enTexto,
          'noticeDays': diasDeAviso,
          'autoRenew': renovacionAutomatica,
          'notes': observaciones,
        },
        'services': [for (final s in servicios) s.aJson()],
        'activate': activar,
        if (activar) 'prices': _preciosAJson(precios),
      },
    ),
    'la renovación del contrato',
    AltaCompletaEscrita.deJson,
  );

  /// Los precios de una renovación, **en un solo sitio** para [renovar] y
  /// [renovacionCompleta]: con dos copias, una acabaría mandando otra forma.
  static List<Map<String, dynamic>> _preciosAJson(
    List<ServicioRenovadoEnviado> servicios,
  ) => [
    for (final s in servicios)
      {
        'serviceId': s.servicioId,
        'prices': [
          for (final p in s.precios)
            {
              'lineId': p.lineaId,
              // EL PRECIO NO VIAJA CON LA BAJA, y viaja en la forma en que esa línea se
              // cotizó: el unitario o el total, nunca los dos.
              if (!p.darDeBaja && p.totalMensualMenores == null)
                'unitPriceMinor': p.precioUnitarioMenores,
              if (!p.darDeBaja && p.totalMensualMenores != null)
                'monthlyTotalMinor': p.totalMensualMenores,
              'expectedVersion': p.version,
              if (p.darDeBaja) 'terminate': true,
            },
        ],
      },
  ];

  // =========================================================================
  // Lectura de la respuesta
  // =========================================================================

  Result<List<T>> _lista<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) => respuesta.when(
    failure: Result.failure,
    ok: (r) {
      if (!r.esExitosa) return Result.failure(ApiErrorParser.interpretar(r));

      return r.decodificar().when(
        failure: Result.failure,
        ok: (json) {
          if (json is! List) {
            return Result.failure(
              ApiJsonInvalidoFailure('El servidor no devolvió $que.'),
            );
          }

          // SE CONSTRUYE DENTRO DE `leyendo`: un desacuerdo de contrato tiene que salir como
          // fallo y no como una excepción que rompa la cadena del `await` y deje la pantalla
          // cargando para siempre.
          return leyendo(que, () => [
            for (final fila in json) leer(fila as Map<String, dynamic>),
          ]);
        },
      );
    },
  );

  /// Una respuesta **sin cuerpo que leer**: lo que importa es que el servidor la aceptara.
  Result<void> _nada(Result<ApiRespuesta> respuesta) => respuesta.when(
    failure: Result.failure,
    ok: (r) => r.esExitosa
        ? const Result.ok(null)
        : Result.failure(ApiErrorParser.interpretar(r)),
  );

  Result<T> _uno<T>(
    Result<ApiRespuesta> respuesta,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) => respuesta.when(
    failure: Result.failure,
    ok: (r) {
      if (!r.esExitosa) return Result.failure(ApiErrorParser.interpretar(r));

      return r.decodificar().when(
        failure: Result.failure,
        ok: (json) {
          if (json is! Map<String, dynamic>) {
            return Result.failure(
              ApiJsonInvalidoFailure('El servidor no devolvió $que.'),
            );
          }

          return leyendo(que, () => leer(json));
        },
      );
    },
  );
}

// ===========================================================================
// C7-1 · El alta completa: lo que se manda y lo que vuelve
// ===========================================================================

/// Un servicio dentro del alta completa: **o uno que ya existe, o uno que nace ahí**.
///
/// 🚫 **Los dos constructores son nombrados a propósito** —[ServicioDelAlta.existente] y
/// [ServicioDelAlta.nuevo]—, así que «ninguno de los dos» y «los dos a la vez» **no se
/// pueden construir**. El servidor también los rechaza, y con sus mensajes; esto evita
/// llegar hasta allá para enterarse.
class ServicioDelAlta {
  /// Uno que ya existe, por su id.
  const ServicioDelAlta.existente(String this.servicioId, {required this.lineas})
    : nuevo = null;

  /// Uno que nace con el contrato.
  const ServicioDelAlta.nuevo(NuevoServicioDelAlta this.nuevo, {required this.lineas})
    : servicioId = null;

  final String? servicioId;
  final NuevoServicioDelAlta? nuevo;
  final List<LineaDelAlta> lineas;

  Map<String, Object?> aJson() => {
    if (servicioId != null) 'serviceId': servicioId,
    if (nuevo != null) 'new': nuevo!.aJson(),
    'lines': [for (final l in lineas) l.aJson()],
  };
}

/// El alta de un servicio **nuevo** dentro del contrato, con su domicilio operativo.
///
/// ⚠️ **El domicilio es obligatorio desde la 0059** y lo exige un disparador diferido: sin
/// él el servidor contesta qué campo falta, no un fallo de integridad.
class NuevoServicioDelAlta {
  const NuevoServicioDelAlta({
    required this.nombre,
    required this.tipoDeServicioId,
    required this.inicio,
    required this.domicilio,
    this.sucursalId,
    this.contactoId,
    this.entidadFiscalId,
    this.observaciones,
    this.cobro,
  });

  /// El mismo servicio, ya con cómo se cobra: se dice un paso después de agregarlo.
  NuevoServicioDelAlta conCobro(CobroEnviado? cobro) => NuevoServicioDelAlta(
    nombre: nombre,
    tipoDeServicioId: tipoDeServicioId,
    inicio: inicio,
    domicilio: domicilio,
    sucursalId: sucursalId,
    contactoId: contactoId,
    entidadFiscalId: entidadFiscalId,
    observaciones: observaciones,
    cobro: cobro,
  );

  final CobroEnviado? cobro;

  final String nombre;
  final String tipoDeServicioId;
  final DiaDeNegocio inicio;

  /// El domicilio tal como lo manda el alta suelta de un servicio, **sin copiar su forma**:
  /// quien construye esto usa el mismo objeto que esa pantalla.
  final Map<String, Object?> domicilio;

  final String? sucursalId;
  final String? contactoId;
  final String? entidadFiscalId;
  final String? observaciones;

  Map<String, Object?> aJson() => {
    'name': nombre,
    'serviceTypeId': tipoDeServicioId,
    'startedOn': inicio.enTexto,
    'administrativeBranchId': sucursalId,
    'responsibleContactId': contactoId,
    'fiscalEntityId': entidadFiscalId,
    'notes': observaciones,
    'address': domicilio,
    if (cobro case final c?) 'billing': c.aJson(),
  };
}

/// Una línea del alta completa, con su primera condición o sin ninguna.
class LineaDelAlta {
  const LineaDelAlta({
    required this.nombre,
    required this.tipo,
    this.condicion,
    this.sueldoDeReferenciaMenores,
    this.bonoDeReferenciaMenores,
  });

  final String nombre;

  /// El código del tipo de línea —`personal` o `concepto`—, el mismo que manda `crearLinea`.
  final String tipo;

  /// 🔑 **`CondicionEnviada`, la MISMA del alta suelta de una línea.** Nula deja la línea
  /// sin condición, que es un estado legítimo.
  final CondicionEnviada? condicion;

  final int? sueldoDeReferenciaMenores;
  final int? bonoDeReferenciaMenores;

  Map<String, Object?> aJson() => {
    'name': nombre,
    'kind': tipo,
    if (condicion case final c?)
      'firstTerm': {
        ...c.aJson(),
        if (sueldoDeReferenciaMenores != null)
          'salaryReferenceMinor': sueldoDeReferenciaMenores,
        if (bonoDeReferenciaMenores != null)
          'salaryBonusMinor': bonoDeReferenciaMenores,
      },
  };
}

/// Lo que el alta completa dejó escrito: el contrato y, por servicio, qué pasó con él.
class AltaCompletaEscrita {
  const AltaCompletaEscrita({
    required this.contrato,
    required this.servicios,
    this.avisos = const [],
  });

  factory AltaCompletaEscrita.deJson(Map<String, dynamic> json) => AltaCompletaEscrita(
    contrato: Contrato.deJson(json['contract'] as Map<String, dynamic>),
    servicios: [
      for (final s in (json['services'] as List? ?? const []))
        ServicioEscrito.deJson(s as Map<String, dynamic>),
    ],
    avisos: [
      for (final a in (json['notices'] as List? ?? const []))
        AvisoDeRenovacion.deJson(a as Map<String, dynamic>),
    ],
  );

  final Contrato contrato;
  final List<ServicioEscrito> servicios;

  /// **Sólo en la renovación completa (C7-2):** los servicios que cubre y que no llevaron
  /// precios, con su motivo —los mismos avisos que `/renew`—. El alta no los trae.
  final List<AvisoDeRenovacion> avisos;

  /// Cuántos servicios **nacieron** con el contrato, para poder decirlo sin volver a
  /// preguntar: «se dieron de alta 2 y se vincularon 3».
  int get cuantosCreados => servicios.where((s) => s.creado).length;

  int get cuantasLineas =>
      servicios.fold(0, (total, s) => total + s.cuantasLineas);
}

/// Un servicio del alta ya escrito.
class ServicioEscrito {
  const ServicioEscrito({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.creado,
    required this.cuantasLineas,
  });

  factory ServicioEscrito.deJson(Map<String, dynamic> json) {
    final servicio = json['service'] as Map<String, dynamic>;

    return ServicioEscrito(
      id: servicio['id'] as String,
      codigo: servicio['code'] as String,
      nombre: servicio['name'] as String,
      // ⚠️ **`created` dice si NACIÓ aquí o sólo se vinculó**, y la pantalla lo necesita
      // para contarlo bien. Ausente se lee como «no nació»: inventar un `true` diría que se
      // creó algo que ya existía.
      creado: json['created'] as bool? ?? false,
      cuantasLineas: (json['lines'] as List? ?? const []).length,
    );
  }

  final String id;
  final String codigo;
  final String nombre;
  final bool creado;
  final int cuantasLineas;
}

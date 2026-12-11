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
      json: {
        'services': [
          for (final s in servicios)
            {
              'serviceId': s.servicioId,
              'prices': [
                for (final p in s.precios)
                  {
                    'lineId': p.lineaId,
                    // EL PRECIO NO VIAJA CON LA BAJA, y viaja en la forma en que esa línea
                    // se cotizó: el unitario o el total, nunca los dos.
                    if (!p.darDeBaja && p.totalMensualMenores == null)
                      'unitPriceMinor': p.precioUnitarioMenores,
                    if (!p.darDeBaja && p.totalMensualMenores != null)
                      'monthlyTotalMinor': p.totalMensualMenores,
                    'expectedVersion': p.version,
                    if (p.darDeBaja) 'terminate': true,
                  },
              ],
            },
        ],
      },
    ),
    'la renovación del contrato',
    RenovacionDeContrato.deJson,
  );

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

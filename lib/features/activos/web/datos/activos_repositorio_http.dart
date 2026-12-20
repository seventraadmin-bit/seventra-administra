import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../../../finanzas/web/modelos/finanzas.dart';
import '../modelos/activo.dart';

/// De qué cuentas (con su saldo) y tarjetas (con lo disponible) se puede pagar un gasto.
typedef DeDondeSePaga = ({List<CuentaFinanciera> cuentas, List<TarjetaParaPagar> tarjetas});

/// **ACTIVOS** (etapas 9A y 9B), contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Ver pide `PermisoCompany.vehiculosVer`; dar de alta, `PermisoCompany.vehiculosCrear`; corregir la ficha y los tipos,
/// `PermisoCompany.vehiculosModificar`; entregar y subir archivos, `PermisoCompany.vehiculosOperar`; dar de baja y
/// reactivar, `PermisoCompany.vehiculosArchivar`. 🚫 No hay borrar.
class ActivosRepositorioHttp {
  const ActivosRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String resto) => CompanyRuta.de(empresaId, resto);

  // ---------------------------------------------------------------------------
  // La lista y el expediente
  // ---------------------------------------------------------------------------

  Future<Result<ListaDeActivos>> lista(
    String empresaId, {
    EstadoDeActivo estado = EstadoDeActivo.activos,
    String? tipoId,
    String? empleadoId,
    String? buscar,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/assets'),
      query: sinNulos({
        'status': estado.codigo,
        'typeId': tipoId,
        'employeeId': empleadoId,
        'q': (buscar?.trim().isEmpty ?? true) ? null : buscar!.trim(),
      }),
    ),
    'los activos',
    ListaDeActivos.deJson,
  );

  Future<Result<DetalleDeActivo>> detalle(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/assets/$id')),
    'el activo',
    DetalleDeActivo.deJson,
  );

  /// Lo más reciente primero.
  Future<Result<List<SucesoDeActivo>>> historial(String empresaId, String id) async => leerLista(
    await _api.get(_ruta(empresaId, '/assets/$id/history')),
    'el historial',
    SucesoDeActivo.deJson,
  );

  /// Las personas activas, los servicios vigentes y las sucursales activas.
  Future<Result<OpcionesDeEntrega>> aQuien(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/assets/holders')),
    'a quién se puede entregar',
    OpcionesDeEntrega.deJson,
  );

  /// Las cuentas activas con su saldo inicial, para el dinero de una venta. Si no llegan, vacía.
  Future<List<CuentaFinanciera>> cuentas(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/assets/accounts')),
    'las cuentas',
    CuentaFinanciera.deJson,
  ).when(
    ok: (c) => [for (final x in c) if (x.activa && !x.faltaElSaldoInicial) x],
    failure: (_) => const <CuentaFinanciera>[],
  );

  // ---------------------------------------------------------------------------
  // Los actos
  // ---------------------------------------------------------------------------

  /// Pide `PermisoCompany.vehiculosCrear`. Se da de alta ya entregado a alguien o en algún lado. Una línea que va en
  /// un celular no dice dónde: queda donde él.
  Future<Result<DetalleDeActivo>> registrar(String empresaId, FichaDeActivo ficha, Entrega? donde) =>
      _acto(empresaId, '/assets', {...ficha.enJson, if (donde != null) 'holder': donde.enJson});

  /// 9C · pide `PermisoCompany.vehiculosOperar`. Pone la línea en otro celular, o la deja sola (nulo).
  Future<Result<DetalleDeActivo>> cambiarDeCelular(String empresaId, String id, String? celularId, {required int version}) =>
      _acto(empresaId, '/assets/$id/phone', {'version': version, 'phoneId': celularId});

  /// 9C · pide `PermisoCompany.vehiculosVer`. Lo que tiene a cargo quien se va a dar de baja.
  Future<Result<BienesACargo>> bienesEnLaBaja(String empresaId, String empleadoId) async => leerUno(
    await _api.get(_ruta(empresaId, '/employees/$empleadoId/assets/at-termination')),
    'lo que tiene a cargo',
    BienesACargo.deJson,
  );

  /// Pide `PermisoCompany.vehiculosModificar`. Con la versión que se leyó: si alguien más lo movió, 409.
  Future<Result<DetalleDeActivo>> corregir(
    String empresaId,
    String id,
    FichaDeActivo ficha, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/assets/$id/correct', {
    ...ficha.enJson,
    'version': version,
    'reason': motivo.trim(),
  });

  /// Pide `PermisoCompany.vehiculosOperar`.
  Future<Result<DetalleDeActivo>> entregar(String empresaId, String id, Entrega donde, {required int version}) =>
      _acto(empresaId, '/assets/$id/deliver', {...donde.enJson, 'version': version});

  /// Pide `PermisoCompany.vehiculosArchivar`. Si se vendió con importe, entra un ingreso en Finanzas.
  Future<Result<DetalleDeActivo>> darDeBaja(
    String empresaId,
    String id,
    BajaPorGuardar baja, {
    required int version,
  }) => _acto(empresaId, '/assets/$id/dispose', {...baja.enJson, 'version': version});

  /// Pide `PermisoCompany.vehiculosArchivar`. Si hubo ingreso de la venta, se cancela.
  Future<Result<DetalleDeActivo>> reactivar(
    String empresaId,
    String id,
    Entrega donde, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/assets/$id/reactivate', {
    'version': version,
    'reason': motivo.trim(),
    'holder': donde.enJson,
  });

  Future<Result<DetalleDeActivo>> _acto(String empresaId, String resto, Map<String, Object?> cuerpo) async =>
      leerUno(await _api.post(_ruta(empresaId, resto), json: cuerpo), 'el activo', DetalleDeActivo.deJson);

  // ---------------------------------------------------------------------------
  // 9B · Gastos, kilometraje, vencimientos, plan de servicio y «Por atender»
  // ---------------------------------------------------------------------------

  /// Lo vencido o por vencer, el servicio que ya toca, resguardos sin firmar y lo que no se ha devuelto.
  Future<Result<PorAtender>> porAtender(String empresaId) async =>
      leerUno(await _api.get(_ruta(empresaId, '/assets/pending')), 'lo que hay por atender', PorAtender.deJson);

  /// Pide `PermisoCompany.vehiculosOperar`: los saldos son de Finanzas.
  Future<Result<DeDondeSePaga>> deDondeSePaga(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/assets/payment-sources')),
    'las cuentas',
    (j) => (
      cuentas: [
        for (final c in [
          if (j['accounts'] case final List<dynamic> l)
            for (final x in l)
              if (x is Map<String, dynamic>) CuentaFinanciera.deJson(x),
        ])
          if (c.activa && !c.faltaElSaldoInicial) c,
      ],
      tarjetas: [
        if (j['cards'] case final List<dynamic> l)
          for (final x in l)
            if (x is Map<String, dynamic>) TarjetaParaPagar.deJson(x),
      ],
    ),
  );

  /// Pide `PermisoCompany.vehiculosOperar`. Es un egreso en Finanzas ligado al activo.
  Future<Result<DetalleDeActivo>> registrarGasto(String empresaId, String id, GastoPorGuardar g, {required int version}) =>
      _acto(empresaId, '/assets/$id/expenses', {...g.enJson, 'version': version});

  /// Corrige el mismo egreso. La lectura no se corrige aquí.
  Future<Result<DetalleDeActivo>> corregirGasto(
    String empresaId,
    String id,
    String gastoId,
    GastoPorGuardar g, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/assets/$id/expenses/$gastoId/correct', {
    ...g.enJson,
    'reading': null,
    'version': version,
    'reason': motivo.trim(),
  });

  /// Pide `PermisoCompany.vehiculosCancelar`. El dinero vuelve a la cuenta o a la tarjeta.
  Future<Result<DetalleDeActivo>> cancelarGasto(String empresaId, String id, String gastoId, {required int version, required String motivo}) =>
      _acto(empresaId, '/assets/$id/expenses/$gastoId/cancel', {'version': version, 'reason': motivo.trim()});

  /// La factura de un gasto: es el comprobante de su egreso, también se ve en Finanzas.
  Future<Result<DetalleDeActivo>> subirFactura(String empresaId, String id, String gastoId, ArchivoElegido archivo) async =>
      leerUno(
        await _api.postMultipart(
          _ruta(empresaId, '/assets/$id/expenses/$gastoId/receipt'),
          campo: 'file',
          nombreDeArchivo: archivo.nombre,
          bytes: archivo.bytes,
        ),
        'el activo',
        DetalleDeActivo.deJson,
      );

  Future<Result<ArchivoParaAbrir>> bajarFactura(String empresaId, String id, GastoDeActivo g, ArchivoDeActivo a) async =>
      leerArchivo(
        await _api.getBytes(_ruta(empresaId, '/assets/$id/expenses/${g.id}/receipts/${a.id}/content')),
        nombre: a.nombre,
        tipo: a.tipoDeContenido,
      );

  /// Sólo se agregan: nunca bajan.
  Future<Result<DetalleDeActivo>> capturarLectura(
    String empresaId,
    String id, {
    required ClaseDeLectura clase,
    required int valor,
    required DiaDeNegocio dia,
    String? nota,
    required int version,
  }) => _acto(empresaId, '/assets/$id/readings', {
    'version': version,
    'kind': clase.codigo,
    'value': valor,
    'on': dia.enTexto,
    'note': (nota?.trim().isEmpty ?? true) ? null : nota!.trim(),
  });

  Future<Result<DetalleDeActivo>> cancelarLectura(String empresaId, String id, String lecturaId, {required int version, required String motivo}) =>
      _acto(empresaId, '/assets/$id/readings/$lecturaId/cancel', {'version': version, 'reason': motivo.trim()});

  Future<Result<DetalleDeActivo>> agregarVencimiento(
    String empresaId,
    String id, {
    required String nombre,
    required DiaDeNegocio vence,
    String? nota,
    required int version,
  }) => _acto(empresaId, '/assets/$id/deadlines', {
    'version': version,
    'name': nombre.trim(),
    'dueOn': vence.enTexto,
    'note': (nota?.trim().isEmpty ?? true) ? null : nota!.trim(),
  });

  /// El nuevo queda vigente; el anterior, en el historial.
  Future<Result<DetalleDeActivo>> renovarVencimiento(
    String empresaId,
    String id,
    String vencimientoId, {
    required DiaDeNegocio vence,
    String? nota,
    required int version,
  }) => _acto(empresaId, '/assets/$id/deadlines/$vencimientoId/renew', {
    'version': version,
    'dueOn': vence.enTexto,
    'note': (nota?.trim().isEmpty ?? true) ? null : nota!.trim(),
  });

  Future<Result<DetalleDeActivo>> cancelarVencimiento(String empresaId, String id, String vencimientoId, {required int version, required String motivo}) =>
      _acto(empresaId, '/assets/$id/deadlines/$vencimientoId/cancel', {'version': version, 'reason': motivo.trim()});

  /// La póliza, la verificación… El nuevo sustituye al anterior, que se conserva.
  Future<Result<DetalleDeActivo>> subirDocumento(String empresaId, String id, String vencimientoId, ArchivoElegido archivo) async =>
      leerUno(
        await _api.postMultipart(
          _ruta(empresaId, '/assets/$id/deadlines/$vencimientoId/document'),
          campo: 'file',
          nombreDeArchivo: archivo.nombre,
          bytes: archivo.bytes,
        ),
        'el activo',
        DetalleDeActivo.deJson,
      );

  /// Pide `PermisoCompany.vehiculosModificar`. Todo vacío: no lleva servicio.
  Future<Result<DetalleDeActivo>> guardarPlan(String empresaId, String id, PlanDeServicio plan, {required int version}) =>
      _acto(empresaId, '/assets/$id/service-plan', {...plan.enJson, 'version': version});

  // ---------------------------------------------------------------------------
  // Los archivos y los resguardos
  // ---------------------------------------------------------------------------

  /// La factura (`factura`) o la foto (`foto`). La nueva sustituye a la anterior, que se conserva.
  Future<Result<DetalleDeActivo>> subir(
    String empresaId,
    String id, {
    required String clase,
    required ArchivoElegido archivo,
  }) async => leerUno(
    await _api.postMultipart(
      _ruta(empresaId, '/assets/$id/files'),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
      otrosCampos: {'kind': clase},
    ),
    'el activo',
    DetalleDeActivo.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarArchivo(String empresaId, String id, ArchivoDeActivo archivo) async =>
      leerArchivo(
        await _api.getBytes(_ruta(empresaId, '/assets/$id/files/${archivo.id}/content')),
        nombre: archivo.nombre,
        tipo: archivo.tipoDeContenido,
      );

  Future<Result<Resguardo>> resguardo(String empresaId, String resguardoId) async => leerUno(
    await _api.get(_ruta(empresaId, '/asset-receipts/$resguardoId')),
    'el resguardo',
    Resguardo.deJson,
  );

  /// Para imprimir y firmar, con el logotipo de la empresa.
  Future<Result<ArchivoParaAbrir>> resguardoEnPdf(String empresaId, ResguardoCorto r) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/asset-receipts/${r.id}/pdf')),
    nombre: 'Resguardo_${r.folio}.pdf',
    tipo: 'application/pdf',
  );

  /// Pide `PermisoCompany.vehiculosOperar`. Uno nuevo sustituye al anterior sin borrarlo.
  Future<Result<Resguardo>> subirFirmado(String empresaId, String resguardoId, ArchivoElegido archivo) async =>
      leerUno(
        await _api.postMultipart(
          _ruta(empresaId, '/asset-receipts/$resguardoId/signed'),
          campo: 'file',
          nombreDeArchivo: archivo.nombre,
          bytes: archivo.bytes,
        ),
        'el resguardo',
        Resguardo.deJson,
      );

  Future<Result<ArchivoParaAbrir>> bajarFirmado(String empresaId, String resguardoId, ArchivoDeActivo a) async =>
      leerArchivo(
        await _api.getBytes(_ruta(empresaId, '/asset-receipts/$resguardoId/files/${a.id}/content')),
        nombre: a.nombre,
        tipo: a.tipoDeContenido,
      );

  /// Todo lo que tiene a cargo una persona hoy, en una hoja.
  Future<Result<ArchivoParaAbrir>> bienesACargo(String empresaId, String empleadoId, int numero) async =>
      leerArchivo(
        await _api.getBytes(_ruta(empresaId, '/employees/$empleadoId/assets.pdf')),
        nombre: 'Bienes_a_cargo_$numero.pdf',
        tipo: 'application/pdf',
      );

  // ---------------------------------------------------------------------------
  // Los tipos y el texto del resguardo
  // ---------------------------------------------------------------------------

  Future<Result<List<TipoDeActivo>>> tipos(String empresaId, {bool archivados = false}) async => leerLista(
    await _api.get(
      _ruta(empresaId, '/assets/types'),
      query: {'status': archivados ? 'archivados' : 'vigentes'},
    ),
    'los tipos',
    TipoDeActivo.deJson,
  );

  /// Pide `PermisoCompany.vehiculosModificar`.
  Future<Result<TipoDeActivo>> crearTipo(String empresaId, TipoPorGuardar t) async => leerUno(
    await _api.post(_ruta(empresaId, '/assets/types'), json: t.enJson),
    'el tipo',
    TipoDeActivo.deJson,
  );

  /// Los que faltan de los sugeridos. Los que ya tiene no se repiten.
  Future<Result<TiposAgregados>> agregarSugeridos(String empresaId) async => leerUno(
    await _api.post(_ruta(empresaId, '/assets/types/suggested'), json: const <String, Object?>{}),
    'los tipos',
    tiposAgregadosDeJson,
  );

  Future<Result<TipoDeActivo>> corregirTipo(String empresaId, String id, TipoPorGuardar t, {required int version}) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/assets/types/$id/correct'), json: {...t.enJson, 'version': version}),
        'el tipo',
        TipoDeActivo.deJson,
      );

  /// Archivar no toca los activos que ya tiene: sólo deja de ofrecerse para nuevos.
  Future<Result<TipoDeActivo>> archivarTipo(String empresaId, String id, {required int version, bool archivar = true}) async =>
      leerUno(
        await _api.post(
          _ruta(empresaId, '/assets/types/$id/${archivar ? 'archive' : 'reactivate'}'),
          json: {'version': version},
        ),
        'el tipo',
        TipoDeActivo.deJson,
      );

  Future<Result<AjustesDeActivos>> ajustes(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/assets/settings')),
    'el texto del resguardo',
    AjustesDeActivos.deJson,
  );

  Future<Result<AjustesDeActivos>> guardarAjustes(String empresaId, String texto, {required int version}) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/assets/settings'), json: {'version': version, 'receiptBody': texto.trim()}),
        'el texto del resguardo',
        AjustesDeActivos.deJson,
      );
}

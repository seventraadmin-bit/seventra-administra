import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/conteo.dart';
import '../modelos/entregas.dart';
import '../modelos/inventario.dart';
import '../modelos/por_atender.dart';
import '../modelos/reportes_de_inventario.dart';

/// **COMPRAS E INVENTARIO** (10A), contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Ver artículos pide `PermisoCompany.inventarioVer`; darlos de alta, entradas y traspasos, `inventarioCrear`;
/// corregir la ficha, las categorías, los mínimos y lo que vale lo usado, `inventarioCorregir`; archivar,
/// `inventarioArchivar`; ajustar y cancelar movimientos, `inventarioAjustarExistencia`. Las compras: ver,
/// registrar, corregir y cancelar, cada una con el suyo. 🚫 No hay borrar.
class ComprasInventarioRepositorioHttp {
  const ComprasInventarioRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String resto) => CompanyRuta.de(empresaId, resto);

  static String? _texto(String? s) => (s?.trim().isEmpty ?? true) ? null : s!.trim();

  // ---------------------------------------------------------------------------
  // Las categorías y lo que vale lo usado
  // ---------------------------------------------------------------------------

  Future<Result<List<CategoriaDeInventario>>> categorias(String empresaId, {bool archivadas = false}) async =>
      leerLista(
        await _api.get(
          _ruta(empresaId, '/inventory/categories'),
          query: {'status': archivadas ? 'archivadas' : 'vigentes'},
        ),
        'las categorías',
        CategoriaDeInventario.deJson,
      );

  Future<Result<CategoriaDeInventario>> crearCategoria(String empresaId, String nombre) async => leerUno(
    await _api.post(_ruta(empresaId, '/inventory/categories'), json: {'name': nombre.trim()}),
    'la categoría',
    CategoriaDeInventario.deJson,
  );

  Future<Result<CategoriaDeInventario>> renombrarCategoria(
    String empresaId,
    String id,
    String nombre, {
    required int version,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/inventory/categories/$id/rename'),
      json: {'version': version, 'name': nombre.trim()},
    ),
    'la categoría',
    CategoriaDeInventario.deJson,
  );

  Future<Result<CategoriaDeInventario>> archivarCategoria(
    String empresaId,
    String id, {
    required int version,
    bool archivar = true,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/inventory/categories/$id/${archivar ? 'archive' : 'reactivate'}'),
      json: {'version': version},
    ),
    'la categoría',
    CategoriaDeInventario.deJson,
  );

  Future<Result<AjustesDeInventario>> ajustes(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/inventory/settings')),
    'cuánto vale lo usado',
    AjustesDeInventario.deJson,
  );

  Future<Result<AjustesDeInventario>> guardarAjustes(String empresaId, int usadoPct, {required int version}) async =>
      leerUno(
        await _api.post(
          _ruta(empresaId, '/inventory/settings'),
          json: {'version': version, 'usedValuePct': usadoPct},
        ),
        'cuánto vale lo usado',
        AjustesDeInventario.deJson,
      );

  // ---------------------------------------------------------------------------
  // Los artículos
  // ---------------------------------------------------------------------------

  Future<Result<ListaDeArticulos>> articulos(
    String empresaId, {
    EstadoDeLista estado = EstadoDeLista.vigentes,
    String? categoriaId,
    String? bodegaId,
    String? buscar,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/inventory/items'),
      query: sinNulos({
        'status': estado.codigo,
        'categoryId': categoriaId,
        'branchId': bodegaId,
        'q': _texto(buscar),
      }),
    ),
    'los artículos',
    ListaDeArticulos.deJson,
  );

  Future<Result<DetalleDeArticulo>> articulo(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/inventory/items/$id')),
    'el artículo',
    DetalleDeArticulo.deJson,
  );

  Future<Result<List<SucesoDeInventario>>> historialDeArticulo(String empresaId, String id) async => leerLista(
    await _api.get(_ruta(empresaId, '/inventory/items/$id/history')),
    'el historial',
    SucesoDeInventario.deJson,
  );

  /// Pide `PermisoCompany.inventarioCrear`. Empieza en cero.
  Future<Result<DetalleDeArticulo>> crearArticulo(
    String empresaId,
    ArticuloPorGuardar a, {
    List<MinimoPorGuardar> minimos = const [],
  }) => _acto(empresaId, '/inventory/items', {
    ...a.enJson,
    'minimums': [for (final m in minimos) minimoEnJson(m)],
  });

  Future<Result<DetalleDeArticulo>> corregirArticulo(
    String empresaId,
    String id,
    ArticuloPorGuardar a, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/inventory/items/$id/correct', {...a.enJson, 'version': version, 'reason': motivo.trim()});

  /// Guarda los que se mandan; los demás se quedan. Cero quita el aviso.
  Future<Result<DetalleDeArticulo>> guardarMinimos(
    String empresaId,
    String id,
    List<MinimoPorGuardar> minimos, {
    required int version,
  }) => _acto(empresaId, '/inventory/items/$id/minimums', {
    'version': version,
    'minimums': [for (final m in minimos) minimoEnJson(m)],
  });

  /// Sólo sin existencia.
  Future<Result<DetalleDeArticulo>> archivarArticulo(
    String empresaId,
    String id, {
    required int version,
    required String motivo,
    bool archivar = true,
  }) => _acto(empresaId, '/inventory/items/$id/${archivar ? 'archive' : 'reactivate'}', {
    'version': version,
    'reason': motivo.trim(),
  });

  /// Lo que ya había al empezar, o lo que llegó sin compra.
  Future<Result<DetalleDeArticulo>> entrada(
    String empresaId,
    String id, {
    required int version,
    required String bodegaId,
    required DiaDeNegocio dia,
    required EstadoDePieza estado,
    required int? costoMenores,
    required String nota,
    required List<CantidadPorTalla> cantidades,
  }) => _acto(empresaId, '/inventory/items/$id/entries', {
    'version': version,
    'branchId': bodegaId,
    'on': dia.enTexto,
    'condition': estado.codigo,
    'unitCostMinor': costoMenores,
    'note': _texto(nota),
    'quantities': cantidadesEnJson(cantidades),
  });

  /// Nuevo sigue nuevo y usado sigue usado.
  Future<Result<DetalleDeArticulo>> traspaso(
    String empresaId,
    String id, {
    required int version,
    required String deBodegaId,
    required String aBodegaId,
    required DiaDeNegocio dia,
    required EstadoDePieza estado,
    required String nota,
    required List<CantidadPorTalla> cantidades,
  }) => _acto(empresaId, '/inventory/items/$id/transfers', {
    'version': version,
    'fromBranchId': deBodegaId,
    'toBranchId': aBodegaId,
    'on': dia.enTexto,
    'condition': estado.codigo,
    'note': _texto(nota),
    'quantities': cantidadesEnJson(cantidades),
  });

  /// Pide `PermisoCompany.inventarioAjustarExistencia`. Cantidades con signo.
  Future<Result<DetalleDeArticulo>> ajuste(
    String empresaId,
    String id, {
    required int version,
    required String bodegaId,
    required DiaDeNegocio dia,
    required EstadoDePieza estado,
    required String motivo,
    required List<CantidadPorTalla> cantidades,
  }) => _acto(empresaId, '/inventory/items/$id/adjustments', {
    'version': version,
    'branchId': bodegaId,
    'on': dia.enTexto,
    'condition': estado.codigo,
    'reason': motivo.trim(),
    'quantities': cantidadesEnJson(cantidades),
  });

  /// Una entrada, un ajuste o un traspaso (los dos lados).
  Future<Result<DetalleDeArticulo>> cancelarMovimiento(
    String empresaId,
    String id,
    String movimientoId, {
    required int version,
    required String motivo,
  }) => _acto(empresaId, '/inventory/items/$id/movements/$movimientoId/cancel', {
    'version': version,
    'reason': motivo.trim(),
  });

  Future<Result<DetalleDeArticulo>> _acto(String empresaId, String resto, Map<String, Object?> cuerpo) async =>
      leerUno(await _api.post(_ruta(empresaId, resto), json: cuerpo), 'el artículo', DetalleDeArticulo.deJson);

  // ---------------------------------------------------------------------------
  // Las compras
  // ---------------------------------------------------------------------------

  /// [mes]: el día 1 del mes. Sin él, el de hoy.
  Future<Result<ListaDeCompras>> compras(
    String empresaId, {
    bool canceladas = false,
    DiaDeNegocio? mes,
    String? proveedor,
    String? pagadoCon,
    String? bodegaId,
    String? buscar,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/purchases'),
      query: sinNulos({
        'status': canceladas ? 'canceladas' : 'vigentes',
        'month': mes?.enTexto.substring(0, 7),
        'supplier': _texto(proveedor),
        'paidWith': pagadoCon,
        'branchId': bodegaId,
        'q': _texto(buscar),
      }),
    ),
    'las compras',
    ListaDeCompras.deJson,
  );

  Future<Result<DetalleDeCompra>> compra(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/purchases/$id')),
    'la compra',
    DetalleDeCompra.deJson,
  );

  Future<Result<List<SucesoDeInventario>>> historialDeCompra(String empresaId, String id) async => leerLista(
    await _api.get(_ruta(empresaId, '/purchases/$id/history')),
    'el historial',
    SucesoDeInventario.deJson,
  );

  /// Pide `PermisoCompany.comprasCrear` o `comprasCorregir`: los saldos son de Finanzas.
  Future<Result<OpcionesDeCompra>> opcionesDeCompra(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/purchases/options')),
    'lo que se puede elegir',
    OpcionesDeCompra.deJson,
  );

  /// Un egreso EGR-… en Finanzas; lo de inventario entra a su bodega como nuevo.
  Future<Result<DetalleDeCompra>> registrarCompra(String empresaId, CompraPorGuardar c) async => leerUno(
    await _api.post(_ruta(empresaId, '/purchases'), json: c.enJson),
    'la compra',
    DetalleDeCompra.deJson,
  );

  Future<Result<DetalleDeCompra>> corregirCompra(
    String empresaId,
    String id,
    CompraPorGuardar c, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/purchases/$id/correct'),
      json: {...c.enJson, 'version': version, 'reason': motivo.trim()},
    ),
    'la compra',
    DetalleDeCompra.deJson,
  );

  /// El dinero regresa y sale del inventario lo que entró.
  Future<Result<DetalleDeCompra>> cancelarCompra(
    String empresaId,
    String id, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(_ruta(empresaId, '/purchases/$id/cancel'), json: {'version': version, 'reason': motivo.trim()}),
    'la compra',
    DetalleDeCompra.deJson,
  );

  /// Un .xml es el XML; si no, el PDF (o su foto). El nuevo sustituye al de su clase.
  Future<Result<DetalleDeCompra>> subirFactura(String empresaId, String id, ArchivoElegido archivo) async => leerUno(
    await _api.postMultipart(
      _ruta(empresaId, '/purchases/$id/files'),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
    ),
    'la compra',
    DetalleDeCompra.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarFactura(String empresaId, String id, ArchivoDeCompra a) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/purchases/$id/files/${a.id}/content')),
    nombre: a.nombre,
    tipo: a.tipoDeContenido,
  );

  // ---------------------------------------------------------------------------
  // 10B · Paquetes
  // ---------------------------------------------------------------------------

  Future<Result<List<Paquete>>> paquetes(String empresaId, {bool archivados = false}) async => leerLista(
    await _api.get(_ruta(empresaId, '/inventory/packages'), query: {'status': archivados ? 'archivados' : 'vigentes'}),
    'los paquetes',
    Paquete.deJson,
  );

  /// Pide `PermisoCompany.inventarioCorregir`. Sin [id]: uno nuevo.
  Future<Result<Paquete>> guardarPaquete(
    String empresaId,
    String nombre,
    List<({String articuloId, int cantidad})> renglones, {
    String? id,
    int? version,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, id == null ? '/inventory/packages' : '/inventory/packages/$id/correct'),
      json: {
        if (version != null) 'version': version,
        'name': nombre.trim(),
        'lines': [
          for (final r in renglones) {'itemId': r.articuloId, 'quantity': r.cantidad},
        ],
      },
    ),
    'el paquete',
    Paquete.deJson,
  );

  Future<Result<Paquete>> archivarPaquete(String empresaId, String id, {required int version, bool archivar = true}) async =>
      leerUno(
        await _api.post(
          _ruta(empresaId, '/inventory/packages/$id/${archivar ? 'archive' : 'reactivate'}'),
          json: {'version': version},
        ),
        'el paquete',
        Paquete.deJson,
      );

  // ---------------------------------------------------------------------------
  // 10B · Entregas
  // ---------------------------------------------------------------------------

  Future<Result<ListaDeEntregas>> entregas(String empresaId, {bool canceladas = false, String? buscar}) async => leerUno(
    await _api.get(
      _ruta(empresaId, '/inventory/deliveries'),
      query: sinNulos({'status': canceladas ? 'canceladas' : 'vigentes', 'q': _texto(buscar)}),
    ),
    'las entregas',
    ListaDeEntregas.deJson,
  );

  Future<Result<DetalleDeEntrega>> entrega(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/inventory/deliveries/$id')),
    'la entrega',
    DetalleDeEntrega.deJson,
  );

  Future<Result<List<SucesoDeInventario>>> historialDeEntrega(String empresaId, String id) async => leerLista(
    await _api.get(_ruta(empresaId, '/inventory/deliveries/$id/history')),
    'lo que le ha pasado',
    SucesoDeInventario.deJson,
  );

  Future<Result<OpcionesDeEntrega>> opcionesDeEntrega(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/inventory/delivery-options')),
    'lo que se puede entregar',
    OpcionesDeEntrega.deJson,
  );

  /// Pide `PermisoCompany.inventarioCrear`. A una persona sale su resguardo y, si se cobra, su descuento.
  Future<Result<DetalleDeEntrega>> entregar(String empresaId, EntregaPorGuardar e) async => leerUno(
    await _api.post(_ruta(empresaId, '/inventory/deliveries'), json: e.json),
    'la entrega',
    DetalleDeEntrega.deJson,
  );

  /// Pide `PermisoCompany.inventarioAjustarExistencia`.
  Future<Result<DetalleDeEntrega>> cancelarEntrega(
    String empresaId,
    String id, {
    required int version,
    required String motivo,
  }) async => leerUno(
    await _api.post(_ruta(empresaId, '/inventory/deliveries/$id/cancel'), json: {'version': version, 'reason': motivo.trim()}),
    'la entrega',
    DetalleDeEntrega.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarResguardoDeEntrega(String empresaId, DetalleDeEntrega e) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/inventory/deliveries/${e.id}/receipt')),
    nombre: 'Resguardo_${e.resguardo?.folio ?? e.folio}.pdf',
    tipo: 'application/pdf',
  );

  Future<Result<DetalleDeEntrega>> subirResguardoFirmado(String empresaId, String id, ArchivoElegido archivo) async =>
      leerUno(
        await _api.postMultipart(
          _ruta(empresaId, '/inventory/deliveries/$id/signed'),
          campo: 'file',
          nombreDeArchivo: archivo.nombre,
          bytes: archivo.bytes,
        ),
        'la entrega',
        DetalleDeEntrega.deJson,
      );

  // ---------------------------------------------------------------------------
  // 10B · Lo que tiene cada persona y lo que regresa
  // ---------------------------------------------------------------------------

  /// **Por atender** (10C): lo que falta comprar o traer, lo que está fuera, los resguardos sin firmar y lo que
  /// no ha regresado alguien que ya se fue. Pide `PermisoCompany.inventarioVer`.
  Future<Result<PorAtenderInventario>> porAtender(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/inventory/pending')),
    'lo que hay por atender',
    PorAtenderInventario.deJson,
  );

  // ---------------------------------------------------------------------------
  // 10C · El conteo físico
  // ---------------------------------------------------------------------------

  Future<Result<List<BodegaParaContar>>> bodegasParaContar(String empresaId) async => leerLista(
    await _api.get(_ruta(empresaId, '/inventory/counts/branches')),
    'las bodegas',
    BodegaParaContar.deJson,
  );

  Future<Result<DetalleDeConteo>> conteo(String empresaId, String id) async => leerUno(
    await _api.get(_ruta(empresaId, '/inventory/counts/$id')),
    'el conteo',
    DetalleDeConteo.deJson,
  );

  /// Pide `PermisoCompany.inventarioCrear`. Si ya hay uno abierto en esa bodega, devuelve ése.
  Future<Result<DetalleDeConteo>> empezarConteo(String empresaId, String bodegaId) async => leerUno(
    await _api.post(_ruta(empresaId, '/inventory/counts'), json: {'branchId': bodegaId}),
    'el conteo',
    DetalleDeConteo.deJson,
  );

  static List<Map<String, Object?>> _renglones(List<RenglonContado> r) => [
    for (final x in r) {'lineId': x.id, 'counted': x.contado, 'reason': _texto(x.motivo)},
  ];

  /// Pide `PermisoCompany.inventarioCrear`.
  Future<Result<DetalleDeConteo>> guardarConteo(String empresaId, String id, int version, List<RenglonContado> r) async =>
      leerUno(
        await _api.put(_ruta(empresaId, '/inventory/counts/$id'), json: {'version': version, 'lines': _renglones(r)}),
        'el conteo',
        DetalleDeConteo.deJson,
      );

  /// 🔒 Pide `PermisoCompany.inventarioAjustarExistencia`: cada diferencia queda como un ajuste.
  Future<Result<DetalleDeConteo>> cerrarConteo(String empresaId, String id, int version, List<RenglonContado> r) async =>
      leerUno(
        await _api.post(_ruta(empresaId, '/inventory/counts/$id/close'), json: {'version': version, 'lines': _renglones(r)}),
        'el conteo',
        DetalleDeConteo.deJson,
      );

  Future<Result<DetalleDeConteo>> cancelarConteo(String empresaId, String id, int version, String motivo) async => leerUno(
    await _api.post(_ruta(empresaId, '/inventory/counts/$id/cancel'), json: {'version': version, 'reason': motivo.trim()}),
    'el conteo',
    DetalleDeConteo.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarHojaDeConteo(String empresaId, DetalleDeConteo c) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/inventory/counts/${c.id}/sheet')),
    nombre: 'Conteo_${c.folio}.pdf',
    tipo: 'application/pdf',
  );

  Future<Result<LoQueTiene>> loQueTiene(String empresaId, String personaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/inventory/holdings/$personaId')),
    'lo que tiene',
    LoQueTiene.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarTodoLoQueTiene(String empresaId, LoQueTiene t) async => leerArchivo(
    await _api.getBytes(_ruta(empresaId, '/inventory/holdings/${t.personaId}/pdf')),
    nombre: 'Bienes_a_cargo_${t.numero}.pdf',
    tipo: 'application/pdf',
  );

  /// Pide `PermisoCompany.inventarioCrear`. Lo usado nunca vuelve a contar como nuevo.
  Future<Result<LoQueTiene>> recibir(
    String empresaId,
    String personaId,
    List<PartePorRecibir> partes, {
    required DiaDeNegocio dia,
    String? notas,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/inventory/returns'),
      json: {
        'employeeId': personaId,
        'on': dia.enTexto,
        if (_texto(notas) != null) 'notes': _texto(notas),
        'parts': [
          for (final p in partes)
            {
              'deliveryLineId': p.renglonId,
              'quantity': p.cantidad,
              'outcome': p.como.codigo,
              if (p.bodegaId != null) 'branchId': p.bodegaId,
              if (_texto(p.lugar) != null) 'place': _texto(p.lugar),
              if (_texto(p.motivo) != null) 'reason': _texto(p.motivo),
            },
        ],
      },
    ),
    'lo que regresa',
    LoQueTiene.deJson,
  );

  /// «Regresó» de lavandería o reparación: sirve (entra como usado) o se desecha.
  Future<Result<List<Fuera>>> regreso(
    String empresaId,
    String parteId, {
    required DiaDeNegocio dia,
    required ComoRegresa como,
    String? bodegaId,
    String? motivo,
  }) async => leerLista(
    await _api.post(
      _ruta(empresaId, '/inventory/returns/parts/$parteId/back'),
      json: {'on': dia.enTexto, 'outcome': como.codigo, if (bodegaId != null) 'branchId': bodegaId, if (_texto(motivo) != null) 'reason': _texto(motivo)},
    ),
    'lo que regresó',
    Fuera.deJson,
  );

  // ---------------------------------------------------------------------------
  // Los reportes (10C)
  // ---------------------------------------------------------------------------

  /// Pide `PermisoCompany.inventarioVer`. Lo que hay es a hoy; lo demás, del mes.
  Future<Result<ReportesDeInventario>> reportes(String empresaId, VistaDeReporteDeInventario v) async => leerUno(
    await _api.get(_ruta(empresaId, '/inventory/reports'), query: sinNulos(v.consulta)),
    'los reportes',
    ReportesDeInventario.deJson,
  );

  /// El PDF lleva el logotipo de la empresa.
  Future<Result<ArchivoParaAbrir>> bajarReporte(
    String empresaId,
    VistaDeReporteDeInventario v,
    ReporteDeInventario r, {
    required bool excel,
  }) async => leerArchivo(
    await _api.getBytes(
      _ruta(empresaId, '/inventory/reports/${r.codigo}/${excel ? 'workbook' : 'pdf'}'),
      query: sinNulos(v.consulta),
    ),
    nombre: '${r.nombre} ${v.mes.enTexto.substring(0, 7)}.${excel ? 'xlsx' : 'pdf'}',
    tipo: excel ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' : 'application/pdf',
  );
}

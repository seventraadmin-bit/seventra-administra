import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/inventario.dart';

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
}

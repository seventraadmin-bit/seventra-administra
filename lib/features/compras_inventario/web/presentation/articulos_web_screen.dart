/// **ARTÍCULOS** (10A, p10-1): lo que se compra y se entrega por cantidad, cuánto hay en cada
/// bodega, nuevo y usado, y cuánto vale.
///
/// Arriba, cuánto hay y cuánto vale; el primer aviso de lo que se acaba; las categorías, las
/// bodegas, las pestañas «Artículos» y «Archivados» (🚫 nunca juntos) y la tabla.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../activos/web/presentation/piezas_de_activo.dart' show Pastilla;
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/conteo.dart';
import '../modelos/inventario.dart';
import 'dialogo_de_compra.dart';
import 'dialogos_de_inventario.dart';
import 'piezas_de_inventario.dart';

class ArticulosWebScreen extends StatefulWidget {
  const ArticulosWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.permisosDeCompras,
    required this.guardia,
    required this.alAbrir,
    required this.alAbrirCompra,
    this.alAbrirConteo,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeInventario permisos;
  final PermisosDeCompras permisosDeCompras;
  final GuardiaDeSalida? guardia;
  final ValueChanged<String> alAbrir;

  /// Nulo si no puede ver compras: al registrar una, se queda aquí.
  final ValueChanged<String>? alAbrirCompra;

  /// 10C · Abre un conteo. Nulo: no hay botón «Contar».
  final ValueChanged<String>? alAbrirConteo;

  @override
  State<ArticulosWebScreen> createState() => _ArticulosState();
}

class _ArticulosState extends State<ArticulosWebScreen> {
  EstadoDeLista _estado = EstadoDeLista.vigentes;
  String? _categoriaId;
  String? _bodegaId;
  final _buscar = TextEditingController();
  Timer? _espera;

  ListaDeArticulos? _lista;
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ArticulosWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _lista = null;
      _categoriaId = null;
      _bodegaId = null;
      _cargar();
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leida = await widget.repositorio.articulos(
      widget.empresaId,
      estado: _estado,
      categoriaId: _categoriaId,
      bodegaId: _bodegaId,
      buscar: _buscar.text,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      leida.when(ok: (l) => _lista = l, failure: (f) => _fallo = f);
    });
  }

  void _elegir(VoidCallback cambio) {
    setState(cambio);
    _cargar();
  }

  void _alBuscar(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), _cargar);
  }

  DondeInventario? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  Future<void> _nuevo() async {
    final donde = _donde;
    if (donde == null) return;

    final hecho = await mostrarNuevoArticulo(context, donde: donde, bodegas: _lista?.bodegas ?? const []);

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Quedó ${hecho.nombre}. Entra con una compra o con una entrada.');
    widget.alAbrir(hecho.id);
  }

  /// 10C · Elige la bodega (si hay más de una) y empieza su conteo, o sigue el que está abierto.
  Future<void> _contar() async {
    final abrir = widget.alAbrirConteo;
    if (abrir == null) return;

    final leidas = await widget.repositorio.bodegasParaContar(widget.empresaId);
    if (!mounted) return;

    final bodegas = leidas.when(
      ok: (b) => b,
      failure: (f) {
        RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f));
        return null;
      },
    );
    if (bodegas == null) return;
    if (bodegas.isEmpty) {
      RisegFeedback.showError(context, 'No hay bodegas activas que contar.');
      return;
    }

    final b = bodegas.length == 1
        ? bodegas.single
        : await showDialog<BodegaParaContar>(
            context: context,
            builder: (context) => SimpleDialog(
              key: const Key('contar-bodegas'),
              title: const Text('¿Qué bodega vas a contar?'),
              children: [
                for (final x in bodegas)
                  SimpleDialogOption(
                    key: Key('contar-bodega-${x.id}'),
                    onPressed: () => Navigator.pop(context, x),
                    child: ArribaYAbajo(
                      x.nombre,
                      x.conteoAbiertoId != null
                          ? 'tiene un conteo abierto: sigue donde se quedó'
                          : x.ultimoCerrado == null
                          ? 'nunca se ha contado'
                          : 'último conteo: ${diaDeInventario(x.ultimoCerrado!)}',
                    ),
                  ),
              ],
            ),
          );
    if (b == null || !mounted) return;

    if (b.conteoAbiertoId case final id?) return abrir(id);

    final r = await widget.repositorio.empezarConteo(widget.empresaId, b.id);
    if (!mounted) return;

    r.when(ok: (c) => abrir(c.id), failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)));
  }

  Future<void> _registrarCompra() async {
    final donde = _donde;
    if (donde == null) return;

    final hecha = await mostrarRegistrarCompra(context, donde: donde);

    if (hecha == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Quedó la compra ${hecha.folio}: lo de inventario ya entró a su bodega.');
    _cargar();
  }

  Future<void> _categorias() async {
    final donde = _donde;
    if (donde == null) return;

    await mostrarCategorias(context, donde: donde, puede: widget.permisos);
    if (mounted) _cargar();
  }

  Future<void> _valorDeLoUsado() async {
    final donde = _donde;
    if (donde == null) return;

    final hecho = await mostrarValorDeLoUsado(context, donde: donde);

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Lo usado vale ahora el ${hecho.usadoPct} % del costo promedio.');
    _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_lista, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer los artículos',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final l?, _) => Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                _portada(l),
                if (l.avisos.isNotEmpty && _estado == EstadoDeLista.vigentes) _aviso(l.avisos),
                _filtros(l),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        Pastilla(
                          key: const Key('articulos-vigentes'),
                          texto: 'Artículos (${l.vigentes})',
                          elegida: _estado == EstadoDeLista.vigentes,
                          alPulsar: () => _elegir(() => _estado = EstadoDeLista.vigentes),
                        ),
                        Pastilla(
                          key: const Key('articulos-archivados'),
                          texto: 'Archivados (${l.archivados})',
                          elegida: _estado == EstadoDeLista.archivados,
                          alPulsar: () => _elegir(() => _estado = EstadoDeLista.archivados),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 320,
                      child: RisegTextField(
                        key: const Key('articulos-buscar'),
                        label: 'Buscar',
                        hint: 'Nombre o categoría',
                        controller: _buscar,
                        prefixIcon: Icons.search,
                        onChanged: _alBuscar,
                      ),
                    ),
                  ],
                ),
                _tabla(l),
                Text(
                  'Aquí va lo que se cuenta por cantidad. Lo que tiene número de serie y se sigue pieza por pieza '
                  '(vehículos, radios, celulares, herramienta) está en Activos. Lo que regresa en buen estado se '
                  'cuenta aparte, como usado. Cada empresa crea sus categorías y unidades; las bodegas son las '
                  'sucursales de Organización. Nada se borra: lo que ya no se usa se archiva.',
                  style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                ),
              ],
            ),
          ),
          if (_cargando) const LinearProgressIndicator(),
        ],
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _portada(ListaDeArticulos l) {
    final r = l.resumen;
    final puede = widget.guardia != null;
    final p = widget.permisos;

    final vidrios = [
      Vidrio(
        'Artículos',
        key: const Key('articulos-total'),
        valor: numeroConComas(r.articulos),
        nota: '${_cuantos(r.categorias, 'categoría', 'categorías')} · ${_cuantos(r.bodegas, 'bodega', 'bodegas')}',
        grande: true,
      ),
      Vidrio(
        'Valen hoy',
        key: const Key('articulos-valen'),
        valor: importeEnPantalla(r.valorMenores, r.moneda),
        nota: 'a costo promedio · lo usado al ${r.usadoPct} %',
        grande: true,
      ),
      Vidrio(
        'Bajo el mínimo',
        key: const Key('articulos-bajo'),
        valor: '${r.bajoElMinimo}',
        nota: r.bajoElMinimo == 0
            ? 'nada por comprar'
            : [
                _cuantos(r.articulosBajo, 'artículo', 'artículos'),
                if (r.tallasBajo > 0) _cuantos(r.tallasBajo, 'talla', 'tallas'),
              ].join(' · '),
        grande: true,
      ),
      Vidrio(
        'Lo usado vale',
        key: const Key('articulos-usado'),
        valor: '${r.usadoPct} %',
        nota: 'del costo promedio',
        grande: true,
      ),
    ];

    final mas = <OpcionDeMas>[
      (llave: 'articulos-categorias', texto: 'Categorías', icono: Icons.category_outlined, alPulsar: _categorias),
      if (p.corregir)
        (llave: 'articulos-valor-usado', texto: 'Cuánto vale lo usado', icono: Icons.percent, alPulsar: _valorDeLoUsado),
    ];

    return PortadaAzul(
      key: const Key('articulos-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const RotuloClaro('Inventario'),
                  Text('Lo que compras y entregas por cantidad', style: AppTypography.heading1.copyWith(color: Colors.white)),
                  const TextoClaro(
                    'Uniformes, limpieza, equipo de protección, papelería, refacciones… cuánto hay en cada bodega y '
                    'cuánto vale',
                  ),
                ],
              ),
              if (puede)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (widget.permisosDeCompras.registrar)
                      BotonDePortada(
                        key: const Key('articulos-registrar-compra'),
                        texto: 'Registrar compra',
                        icono: Icons.shopping_cart_outlined,
                        contorno: true,
                        alPulsar: _registrarCompra,
                      ),
                    if (p.crear && widget.alAbrirConteo != null)
                      BotonDePortada(
                        key: const Key('articulos-contar'),
                        texto: 'Contar',
                        icono: Icons.fact_check_outlined,
                        contorno: true,
                        alPulsar: _contar,
                      ),
                    if (p.crear)
                      BotonDePortada(
                        key: const Key('articulos-nuevo'),
                        texto: 'Nuevo artículo',
                        icono: Icons.add,
                        alPulsar: _nuevo,
                      ),
                    MasDePortada(key: const Key('articulos-mas'), opciones: mas),
                  ],
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  static String _cuantos(int n, String uno, String varios) => n == 1 ? '1 $uno' : '${numeroConComas(n)} $varios';

  /// El primero de lo que se acaba, con lo que costó la última vez.
  Widget _aviso(List<AvisoDeMinimo> avisos) {
    final a = avisos.first;
    final colors = context.colors;
    final talla = a.talla.isEmpty ? '' : ' talla ${a.talla}';
    final queda = switch (a.hay) {
      0 => 'Ya no hay',
      1 => 'Queda 1 ${a.unidad} de',
      _ => 'Quedan ${cantidadCon(a.hay, a.unidad)} de',
    };
    final puedeComprar = widget.permisosDeCompras.registrar && widget.guardia != null;

    return Container(
      key: const Key('articulos-aviso'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.warningBg,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(Icons.warning_amber_rounded, color: colors.warning),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$queda ${a.articulo}$talla en ${a.bodega}',
                  style: AppTypography.bodyStrong.copyWith(color: colors.warning),
                ),
                Text(
                  [
                    'El mínimo${a.talla.isEmpty ? '' : ' de esa talla'} es ${a.minimo}.',
                    if (a.ultimoCostoMenores case final c?)
                      'La última vez costó ${importeEnPantalla(c)}${a.ultimoProveedor == null ? '' : ' con ${a.ultimoProveedor}'}.',
                    if (avisos.length > 1) 'Hay ${avisos.length - 1} aviso${avisos.length == 2 ? '' : 's'} más.',
                  ].join(' '),
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
          TextButton(
            key: const Key('articulos-aviso-ver'),
            onPressed: () => widget.alAbrir(a.articuloId),
            child: const Text('Ver artículo'),
          ),
          if (puedeComprar)
            RisegButton(
              key: const Key('articulos-aviso-comprar'),
              label: 'Registrar compra',
              variant: RisegButtonVariant.secondary,
              onPressed: _registrarCompra,
            ),
        ],
      ),
    );
  }

  Widget _filtros(ListaDeArticulos l) {
    final todos = l.porCategoria.fold<int>(0, (s, c) => s + c.cuantos);

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            Pastilla(
              key: const Key('articulos-categoria-todas'),
              texto: 'Todos $todos',
              elegida: _categoriaId == null,
              azul: true,
              alPulsar: () => _elegir(() => _categoriaId = null),
            ),
            for (final c in l.porCategoria)
              Pastilla(
                key: Key('articulos-categoria-${c.id}'),
                texto: '${c.nombre} ${c.cuantos}',
                elegida: _categoriaId == c.id,
                azul: true,
                alPulsar: () => _elegir(() => _categoriaId = c.id),
              ),
          ],
        ),
        if (l.bodegas.length > 1)
          Segmentos(
            children: [
              Segmento(
                key: const Key('articulos-bodega-todas'),
                texto: 'Todas las bodegas',
                marcado: _bodegaId == null,
                alPulsar: () => _elegir(() => _bodegaId = null),
              ),
              for (final b in l.bodegas)
                Segmento(
                  key: Key('articulos-bodega-${b.id}'),
                  texto: b.nombre,
                  marcado: _bodegaId == b.id,
                  alPulsar: () => _elegir(() => _bodegaId = b.id),
                ),
            ],
          ),
      ],
    );
  }

  Widget _tabla(ListaDeArticulos l) {
    final colors = context.colors;
    final archivados = _estado == EstadoDeLista.archivados;
    final buscando = _buscar.text.trim().isNotEmpty || _categoriaId != null || _bodegaId != null;
    final variasBodegas = l.bodegas.length > 1;

    return RisegTarjeta(
      hijo: RisegTableBase<ArticuloEnLista>(
        key: const Key('articulos-tabla'),
        loading: false,
        rows: l.articulos,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: (a) => widget.alAbrir(a.id),
        emptyState: switch ((archivados, buscando)) {
          (_, true) => const RisegEmptyState(
            icon: Icons.search_off,
            title: 'Nada con eso',
            message: 'Prueba con otra palabra, otra categoría o «Todas las bodegas».',
          ),
          (false, _) => const RisegEmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'Todavía no hay artículos',
            message: 'Da de alta lo que compras y entregas por cantidad: uniformes, limpieza, papelería…',
          ),
          (true, _) => const RisegEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Ninguno archivado',
            message: 'Lo que ya no se compra se archiva cuando no queda nada; aquí se conserva.',
          ),
        },
        columns: [
          RisegColumn(
            label: 'ARTÍCULO',
            cellBuilder: (a) => Row(
              spacing: AppSpacing.sm,
              children: [
                IconoDeCategoria(a.categoria),
                Expanded(child: ArribaYAbajo(a.nombre, a.debajo)),
              ],
            ),
          ),
          RisegColumn(
            label: 'HAY',
            width: 190,
            cellBuilder: (a) => ArribaYAbajo(
              cantidadCon(a.hay, a.unidad),
              switch (a) {
                _ when a.hay == 0 => 'no hay',
                _ when a.usadas > 0 => '${numeroConComas(a.nuevas)} nuevas · ${numeroConComas(a.usadas)} usadas',
                _ when variasBodegas && _bodegaId == null => switch (a.porBodega) {
                  [final una] => 'todo en ${una.nombre}',
                  final varias => [for (final b in varias) '${b.nombre} ${numeroConComas(b.cantidad)}'].join(' · '),
                },
                _ => 'todo nuevo',
              },
            ),
          ),
          RisegColumn(
            label: 'MÍNIMO',
            width: 100,
            cellBuilder: (a) => Text(switch (a) {
              _ when a.minimoPorTalla => 'por talla',
              ArticuloEnLista(minimo: final m?) => numeroConComas(m),
              _ => '—',
            }),
          ),
          RisegColumn(
            label: 'COSTO PROMEDIO',
            width: 140,
            alignment: TextAlign.right,
            cellBuilder: (a) => Text(
              a.costoPromedioMenores == null ? '—' : importeEnPantalla(a.costoPromedioMenores, a.moneda),
              style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
            ),
          ),
          RisegColumn(
            label: 'VALOR',
            width: 140,
            alignment: TextAlign.right,
            cellBuilder: (a) => Text(
              importeEnPantalla(a.valorMenores, a.moneda),
              style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
            ),
          ),
          RisegColumn(
            label: 'ESTADO',
            width: 200,
            cellBuilder: (a) => EtiquetaDeArticulo(
              key: Key('articulos-estado-${a.id}'),
              estado: a.estado,
              tallasBajo: a.tallasBajo,
              archivado: a.archivado,
            ),
          ),
        ],
      ),
    );
  }
}

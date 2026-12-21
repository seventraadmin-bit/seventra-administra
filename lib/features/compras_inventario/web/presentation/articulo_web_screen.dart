/// **UN ARTÍCULO** (10A, p10-3): cuánto hay por talla y bodega, nuevo y usado; sus movimientos,
/// sus compras y lo que le ha pasado.
///
/// Cada botón, con su permiso: entrada y traspaso piden `PermisoCompany.inventarioCrear`; el ajuste
/// y cancelar un movimiento, `inventarioAjustarExistencia`; corregir y los mínimos,
/// `inventarioCorregir`; archivar y reactivar, `inventarioArchivar`; registrar compra, `comprasCrear`.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../activos/web/presentation/piezas_de_activo.dart' show Pastilla;
import '../../../activos/web/presentation/tablas_de_servicio.dart' show AccionDeRenglon, MenuDeRenglon, TablaSencilla;
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/inventario.dart';
import 'dialogo_de_compra.dart';
import 'dialogos_de_inventario.dart';
import 'piezas_de_inventario.dart';

class ArticuloWebScreen extends StatefulWidget {
  const ArticuloWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.articuloId,
    required this.permisos,
    required this.permisosDeCompras,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    this.alAbrirCompra,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final String articuloId;
  final PermisosDeInventario permisos;
  final PermisosDeCompras permisosDeCompras;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Nulo si no puede ver compras: el folio, sin enlace.
  final ValueChanged<String>? alAbrirCompra;

  @override
  State<ArticuloWebScreen> createState() => _ArticuloState();
}

enum _Pestana { existencias, movimientos, compras, historial }

class _ArticuloState extends State<ArticuloWebScreen> {
  _Pestana _pestana = _Pestana.existencias;

  /// En «Movimientos» y «Compras»: lo cancelado va en su propia pestaña.
  bool _cancelados = false;
  DetalleDeArticulo? _detalle;
  List<SucesoDeInventario>? _historial;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ArticuloWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.articuloId != widget.articuloId || antes.empresaId != widget.empresaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.articuloId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.articulo(widget.empresaId, id);

    if (!mounted || id != widget.articuloId) return;

    leido.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.id, d.nombre);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historialDeArticulo(widget.empresaId, id);

    if (!mounted || id != widget.articuloId) return;

    final enOrden = leido.when(ok: (h) => [...h], failure: (_) => <SucesoDeInventario>[])
      ..sort((a, b) => (b.cuando ?? DateTime(0)).compareTo(a.cuando ?? DateTime(0)));
    setState(() => _historial = enOrden);
  }

  void _poner(DetalleDeArticulo d) {
    setState(() {
      _detalle = d;
      _historial = null;
    });
    _leerHistorial(d.id);
  }

  DondeInventario? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  /// Abre un cuadro; si quedó, se pinta como quedó. **También si se salió** se vuelve a leer.
  Future<void> _acto(
    Future<DetalleDeArticulo?> Function(DondeInventario donde, DetalleDeArticulo d) abrir,
    String exito,
  ) async {
    final donde = _donde;
    final d = _detalle;
    if (donde == null || d == null) return;

    final hecho = await abrir(donde, d);

    if (!mounted) return;
    if (hecho == null) return _cargar();

    _poner(hecho);
    RisegFeedback.showSuccess(context, exito);
  }

  void _entrada() => _acto((donde, d) => mostrarEntrada(context, donde: donde, articulo: d), 'Quedó la entrada.');

  void _traspaso() => _acto((donde, d) => mostrarTraspaso(context, donde: donde, articulo: d), 'Quedó el traspaso.');

  void _ajuste() => _acto((donde, d) => mostrarAjuste(context, donde: donde, articulo: d), 'Quedó el ajuste.');

  void _minimos() => _acto((donde, d) => mostrarMinimos(context, donde: donde, articulo: d), 'Quedaron los mínimos.');

  void _corregir() =>
      _acto((donde, d) => mostrarCorregirArticulo(context, donde: donde, articulo: d), 'Quedó corregido.');

  void _archivar() => _acto(
    (donde, d) => mostrarConMotivo(
      context,
      guardia: donde.guardia,
      llave: d.archivado ? 'reactivar' : 'archivar',
      titulo: d.archivado ? '¿Por qué se reactiva?' : '¿Por qué se archiva?',
      icono: d.archivado ? Icons.unarchive_outlined : Icons.archive_outlined,
      rotulo: d.archivado ? 'Reactivar' : 'Archivar',
      queEs: d.nombre,
      detalle: '${d.categoria.nombre} · ${d.unidad}',
      boton: d.archivado ? 'Reactivar' : 'Archivar',
      etiquetaDelMotivo: d.archivado ? 'Por qué se reactiva' : 'Por qué se archiva',
      destruye: !d.archivado,
      loQuePasa: d.archivado
          ? const [('Vuelve a la lista', 'y se puede comprar y entregar otra vez')]
          : const [
              ('Deja de ofrecerse', 'para comprar y para entregar'),
              ('Sólo sin existencia', 'si todavía hay, primero se ajusta o se entrega'),
              ('No se borra', 'queda en «Archivados» con su historial'),
            ],
      hacer: (m) => widget.repositorio.archivarArticulo(
        widget.empresaId,
        d.id,
        version: d.version,
        motivo: m,
        archivar: !d.archivado,
      ),
    ),
    _detalle?.archivado ?? false ? 'Se reactivó.' : 'Se archivó.',
  );

  void _cancelarMovimiento(MovimientoDeInventario m) => _acto(
    (donde, d) => mostrarConMotivo(
      context,
      guardia: donde.guardia,
      llave: 'cancelar-movimiento',
      titulo: '¿Por qué se cancela este movimiento?',
      icono: Icons.block,
      rotulo: 'Cancelar ${m.clase.nombre.toLowerCase()}',
      queEs: _queFue(m, d),
      detalle: '${m.bodega} · ${diaDeInventario(m.dia)}',
      boton: 'Cancelar con este motivo',
      etiquetaDelMotivo: 'Por qué se cancela',
      loQuePasa: [
        if (m.clase == ClaseDeMovimientoDeInventario.traspaso)
          ('Se deshacen los dos lados', 'regresa a ${m.cantidad < 0 ? m.bodega : m.otraBodega?.nombre ?? 'su bodega'}')
        else
          ('La existencia vuelve a como estaba', m.cantidad > 0 ? 'sale lo que había entrado' : 'regresa lo que había salido'),
        ('Nunca queda en negativo', 'si ya salió, no alcanza: primero se resuelve eso'),
        ('No se borra', 'queda en «Cancelados» con su motivo'),
      ],
      hacer: (motivo) =>
          widget.repositorio.cancelarMovimiento(widget.empresaId, d.id, m.id, version: d.version, motivo: motivo),
    ),
    'Se canceló el movimiento.',
  );

  Future<void> _registrarCompra() async {
    final donde = _donde;
    final d = _detalle;
    if (donde == null || d == null) return;

    final hecha = await mostrarRegistrarCompra(context, donde: donde, articuloId: d.id);

    if (!mounted) return;
    if (hecha != null) RisegFeedback.showSuccess(context, 'Quedó la compra ${hecha.folio}.');
    _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_detalle, _fallo)) {
      (final d?, _) => _contenido(d),
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo abrir el artículo',
        message: f is ApiHttpFailure && f.statusCode == 404 ? 'Ya no está en esta empresa.' : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Artículos', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeArticulo d) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('articulo-volver'),
            onPressed: widget.alVolver,
            icon: const Icon(Icons.chevron_left, size: 18),
            label: const Text('Artículos'),
          ),
        ),
        _portada(d),
        if (d.archivado)
          const CajaDeAviso(
            key: Key('articulo-archivado'),
            mensaje: 'Está archivado: no se ofrece para comprar ni para entregar. Se reactiva desde «Más».',
          ),
        _pastillas(d),
        switch (_pestana) {
          _Pestana.existencias => _existenciasYUltimos(d),
          _Pestana.movimientos => _movimientos(d),
          _Pestana.compras => _compras(d),
          _Pestana.historial => _historialDe(),
        },
        Text(
          'Lo que regresa en buen estado nunca vuelve a contar como nuevo: queda como usado, por talla y por '
          'bodega. Cada empresa dice cuánto vale lo usado (aquí el ${d.usadoPct} % del costo promedio). El mínimo '
          'cuenta nuevas y usadas juntas. Nada se borra: lo que se capturó mal se cancela con su motivo.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    ),
  );

  Widget _portada(DetalleDeArticulo d) {
    final p = widget.permisos;
    final puede = widget.guardia != null;
    final vivo = puede && !d.archivado;
    final costo = d.costoPromedioMenores;
    final bajo = [for (final e in d.existencias) if (e.bajoElMinimo) e];

    final debajo = [
      switch (d.tallas) {
        [] => null,
        [final una] => 'talla $una',
        final t => 'tallas ${t.first} a ${t.last}',
      },
      d.regresa ? 'se regresa' : 'se queda con la persona',
      if (d.regresa && d.seReusa) 'lo que regresa bien se vuelve a entregar como usado',
      if (d.descuentos case final n?) 'se cobra en ${n == 1 ? '1 descuento' : '$n descuentos'}',
    ].nonNulls.join(' · ');

    final vidrios = [
      Vidrio(
        'Hay',
        key: const Key('articulo-hay'),
        valor: cantidadCon(d.hay, d.unidad),
        nota: '${numeroConComas(d.nuevas)} nuevas · ${numeroConComas(d.usadas)} usadas',
        grande: true,
      ),
      Vidrio(
        'Costo promedio',
        key: const Key('articulo-costo'),
        valor: costo == null ? '—' : importeEnPantalla(costo, d.moneda),
        nota: switch (d.usadaValeMenores) {
          final u? => 'una usada vale ${importeEnPantalla(u, d.moneda)} · el ${d.usadoPct} %',
          null => 'todavía no entra nada con costo',
        },
        grande: true,
      ),
      Vidrio(
        'Valen hoy',
        key: const Key('articulo-valen'),
        valor: importeEnPantalla(d.valorMenores, d.moneda),
        nota: costo == null
            ? 'a costo promedio'
            : [
                '${numeroConComas(d.nuevas)} × ${importeEnPantalla(costo, d.moneda)}',
                if (d.usadas > 0) '${numeroConComas(d.usadas)} × ${importeEnPantalla(d.usadaValeMenores, d.moneda)}',
              ].join(' + '),
        grande: true,
      ),
      Vidrio(
        'Mínimo',
        key: const Key('articulo-minimo'),
        valor: switch (d.estado) {
          EstadoDeArticulo.sinMinimo => 'Sin mínimo',
          EstadoDeArticulo.bien => 'Todo bien',
          _ => bajo.length == 1 ? '1 bajo el mínimo' : '${bajo.length} bajo el mínimo',
        },
        nota: switch (bajo) {
          [] when d.estado == EstadoDeArticulo.sinMinimo => 'no avisa cuando se acaba',
          [] => 'ninguna talla bajo el mínimo',
          [final e] => '${e.talla.isEmpty ? '' : 'talla ${e.talla} · '}${e.bodega}: hay ${e.total}, mínimo ${e.minimo}',
          final varios => varios.take(3).map((e) => e.talla.isEmpty ? e.bodega : '${e.talla} · ${e.bodega}').join(', '),
        },
        grande: true,
      ),
    ];

    final mas = <OpcionDeMas>[
      if (!d.archivado && p.corregir) ...[
        (llave: 'articulo-minimos', texto: 'Mínimos', icono: Icons.notifications_active_outlined, alPulsar: _minimos),
        (llave: 'articulo-corregir', texto: 'Corregir la ficha', icono: Icons.edit_outlined, alPulsar: _corregir),
      ],
      if (p.archivar)
        (
          llave: d.archivado ? 'articulo-reactivar' : 'articulo-archivar',
          texto: d.archivado ? 'Reactivar' : 'Archivar',
          icono: d.archivado ? Icons.unarchive_outlined : Icons.archive_outlined,
          alPulsar: _archivar,
        ),
    ];

    return PortadaAzul(
      key: const Key('articulo-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,
                  children: [
                    RotuloClaro('${d.categoria.nombre} · se cuenta por ${d.unidad}'),
                    Row(
                      spacing: AppSpacing.sm,
                      children: [
                        IconoDeCategoria(d.categoria.nombre, lado: 44, sobreAzul: true),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(d.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
                              if (debajo.isNotEmpty) TextoClaro(debajo),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PildoraClara(
                switch (d.estado) {
                  _ when d.archivado => 'Archivado',
                  EstadoDeArticulo.bien => 'Bien',
                  EstadoDeArticulo.sinMinimo => 'Sin mínimo',
                  EstadoDeArticulo.bajoElMinimo => 'Bajo el mínimo',
                  EstadoDeArticulo.tallaBajoElMinimo => switch (bajo) {
                    [final e] => 'Talla ${e.talla} bajo el mínimo en ${e.bodega}',
                    _ => 'Tallas bajo el mínimo',
                  },
                },
                key: const Key('articulo-estado'),
                icono: switch (d.estado) {
                  _ when d.archivado => Icons.archive_outlined,
                  EstadoDeArticulo.bien || EstadoDeArticulo.sinMinimo => Icons.check_circle_outline,
                  _ => Icons.warning_amber_rounded,
                },
                buena: !d.archivado && (d.estado == EstadoDeArticulo.bien || d.estado == EstadoDeArticulo.sinMinimo),
              ),
            ],
          ),
          if (puede)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (vivo && widget.permisosDeCompras.registrar)
                    BotonDePortada(
                      key: const Key('articulo-registrar-compra'),
                      texto: 'Registrar compra',
                      icono: Icons.shopping_cart_outlined,
                      alPulsar: _registrarCompra,
                    ),
                  if (vivo && p.crear)
                    BotonDePortada(
                      key: const Key('articulo-entrada'),
                      texto: 'Entrada',
                      icono: Icons.move_to_inbox_outlined,
                      contorno: true,
                      alPulsar: _entrada,
                    ),
                  if (vivo && p.crear && d.bodegas.length > 1)
                    BotonDePortada(
                      key: const Key('articulo-traspaso'),
                      texto: 'Pasar a otra bodega',
                      icono: Icons.sync_alt,
                      contorno: true,
                      alPulsar: _traspaso,
                    ),
                  if (vivo && p.ajustar)
                    BotonDePortada(
                      key: const Key('articulo-ajustar'),
                      texto: 'Ajustar contra lo contado',
                      icono: Icons.fact_check_outlined,
                      contorno: true,
                      alPulsar: _ajuste,
                    ),
                  MasDePortada(key: const Key('articulo-mas'), opciones: mas),
                ],
              ),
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

  List<MovimientoDeInventario> _deUnLado(DetalleDeArticulo d, {required bool cancelados}) => [
    for (final m in d.movimientos)
      if ((m.cancelado || m.cancelaA != null) == cancelados) m,
  ];

  Widget _pastillas(DetalleDeArticulo d) {
    Widget pastilla(_Pestana p, String texto) => Pastilla(
      key: Key('articulo-pestana-${p.name}'),
      texto: texto,
      elegida: _pestana == p,
      alPulsar: () => setState(() {
        _pestana = p;
        _cancelados = false;
      }),
    );

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        pastilla(_Pestana.existencias, 'Existencias'),
        pastilla(_Pestana.movimientos, 'Movimientos (${_deUnLado(d, cancelados: false).length})'),
        pastilla(_Pestana.compras, 'Compras (${d.compras.where((c) => !c.cancelada).length})'),
        pastilla(_Pestana.historial, 'Historial'),
      ],
    );
  }

  /// Vigentes y cancelados, cada uno en su pestaña.
  Widget _vigentesYCancelados(int vigentes, int cancelados, {String femenino = ''}) => Wrap(
    spacing: AppSpacing.sm,
    children: [
      Segmentos(
        children: [
          Segmento(
            key: const Key('articulo-vigentes'),
            texto: 'Vigente$femenino${vigentes == 1 ? '' : 's'} ($vigentes)',
            marcado: !_cancelados,
            alPulsar: () => setState(() => _cancelados = false),
          ),
          Segmento(
            key: const Key('articulo-cancelados'),
            texto: 'Cancelad${femenino.isEmpty ? 'o' : 'a'}s ($cancelados)',
            marcado: _cancelados,
            alPulsar: () => setState(() => _cancelados = true),
          ),
        ],
      ),
    ],
  );

  Widget _dosColumnas(List<Widget> izquierda, List<Widget> derecha) => LayoutBuilder(
    builder: (context, caja) {
      Widget columna(List<Widget> hijos) =>
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: hijos);

      return caja.maxWidth < 980
          ? columna([...izquierda, ...derecha])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [Expanded(flex: 3, child: columna(izquierda)), Expanded(flex: 2, child: columna(derecha))],
            );
    },
  );

  Widget _existenciasYUltimos(DetalleDeArticulo d) => _dosColumnas(
    [_existencias(d), if (d.minimos.isNotEmpty || widget.permisos.corregir) _losMinimos(d)],
    [_ultimos(d)],
  );

  /// Tallas por renglón; por cada bodega, nuevas y usadas (en ámbar); y el total.
  Widget _existencias(DetalleDeArticulo d) {
    final colors = context.colors;
    final bodegas = d.bodegas;
    final tallas = d.tallasOUna;
    final usado = colors.warning;

    Widget numero(int n, {Color? color, bool fuerte = false, bool bajo = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: bajo ? BoxDecoration(color: colors.errorBg, borderRadius: AppRadius.smRadius) : null,
      child: Text(
        numeroConComas(n),
        textAlign: TextAlign.right,
        style: (fuerte ? AppTypography.bodyStrong : AppTypography.body).copyWith(
          color: bajo ? colors.error : color,
          fontFeatures: AppTypography.dataFeatures,
        ),
      ),
    );

    final columnas = [
      ('Talla', 2),
      for (final b in bodegas) ...[('Nuevas · ${b.nombre}', 3), ('Usadas · ${b.nombre}', 3)],
      ('Total', 2),
    ];

    int deTalla(String t, EstadoDePieza e, [String? bodega]) => d.existencias
        .where((x) => x.talla == t && (bodega == null || x.bodegaId == bodega))
        .fold(0, (s, x) => s + x.de(e));

    return TarjetaConIcono(
      key: const Key('articulo-existencias'),
      icono: Icons.grid_view_outlined,
      titulo: 'Existencias',
      subtitulo: 'Por talla y bodega · lo usado en ámbar · en rojo, bajo el mínimo',
      child: bodegas.isEmpty
          ? Text(
              'No hay bodegas: las bodegas son las sucursales activas de Organización.',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: 220.0 + bodegas.length * 220),
                child: SizedBox(
                  width: 220.0 + bodegas.length * 220,
                  child: TablaSencilla(
                    columnas: columnas,
                    filas: [
                      for (final t in tallas)
                        [
                          Text(t.isEmpty ? '—' : t, style: AppTypography.bodyStrong),
                          for (final b in bodegas) ...[
                            Align(
                              alignment: Alignment.centerRight,
                              child: numero(d.hayDe(b.id, t, EstadoDePieza.nuevo), bajo: d.en(b.id, t)?.bajoElMinimo ?? false),
                            ),
                            Align(alignment: Alignment.centerRight, child: numero(d.hayDe(b.id, t, EstadoDePieza.usado), color: usado)),
                          ],
                          Align(
                            alignment: Alignment.centerRight,
                            child: numero(deTalla(t, EstadoDePieza.nuevo) + deTalla(t, EstadoDePieza.usado), fuerte: true),
                          ),
                          const SizedBox(width: 40),
                        ],
                      if (tallas.length > 1)
                        [
                          const Text('Total', style: AppTypography.bodyStrong),
                          for (final b in bodegas) ...[
                            Align(
                              alignment: Alignment.centerRight,
                              child: numero(tallas.fold(0, (s, t) => s + deTalla(t, EstadoDePieza.nuevo, b.id)), fuerte: true),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: numero(
                                tallas.fold(0, (s, t) => s + deTalla(t, EstadoDePieza.usado, b.id)),
                                color: usado,
                                fuerte: true,
                              ),
                            ),
                          ],
                          Align(alignment: Alignment.centerRight, child: numero(d.hay, fuerte: true)),
                          const SizedBox(width: 40),
                        ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _losMinimos(DetalleDeArticulo d) {
    final colors = context.colors;
    final puede = widget.permisos.corregir && widget.guardia != null && !d.archivado;

    return TarjetaConIcono(
      key: const Key('articulo-tarjeta-minimos'),
      icono: Icons.notifications_active_outlined,
      titulo: 'Mínimos',
      subtitulo: 'Si baja de ahí, avisa',
      derecha: puede
          ? TextButton(key: const Key('articulo-cambiar-minimos'), onPressed: _minimos, child: const Text('Cambiar'))
          : null,
      child: d.minimos.isEmpty
          ? Text('Sin mínimo: no avisa cuando se acaba.', style: AppTypography.body.copyWith(color: colors.textMuted))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final b in d.bodegas)
                  if (d.minimos.where((m) => m.bodegaId == b.id).toList() case final suyos when suyos.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      child: ArribaYAbajo(
                        b.nombre,
                        [
                          for (final m in suyos)
                            m.talla.isEmpty
                                ? (d.porTalla ? '${m.minimo} todas juntas' : cantidadCon(m.minimo, d.unidad))
                                : 'talla ${m.talla}: ${m.minimo}',
                        ].join(' · '),
                      ),
                    ),
              ],
            ),
    );
  }

  static String _cuadra(int n) => switch (n) {
    1 => 'sobra',
    -1 => 'falta',
    _ when n > 0 => 'sobran',
    _ => 'faltan',
  };

  String _queFue(MovimientoDeInventario m, DetalleDeArticulo d) {
    final cuantas = cantidadCon(m.cantidad.abs(), d.unidad);
    final talla = m.talla.isEmpty ? '' : ' · talla ${m.talla}';
    final como = m.estado == EstadoDePieza.nuevo ? ' · nuevo' : ' · usado';

    return switch (m.clase) {
      ClaseDeMovimientoDeInventario.compra => 'Compra · $cuantas$como$talla',
      ClaseDeMovimientoDeInventario.entrada => 'Entrada · $cuantas$como$talla',
      ClaseDeMovimientoDeInventario.ajuste => 'Ajuste · ${_cuadra(m.cantidad)} $cuantas$como$talla',
      ClaseDeMovimientoDeInventario.traspaso => m.cantidad < 0
          ? 'Traspaso · salen $cuantas$como$talla'
          : 'Traspaso · entran $cuantas$como$talla',
      ClaseDeMovimientoDeInventario.entrega => 'Entrega · salen $cuantas$como$talla',
      ClaseDeMovimientoDeInventario.regreso => 'Regreso · entran $cuantas$como$talla',
      ClaseDeMovimientoDeInventario.cancelacion => 'Cancelación · ${m.cantidad > 0 ? '+' : '−'}$cuantas$como$talla',
    };
  }

  String _detalleDe(MovimientoDeInventario m, DetalleDeArticulo d) => [
    if (m.clase == ClaseDeMovimientoDeInventario.traspaso && m.otraBodega != null)
      m.cantidad < 0 ? '${m.bodega} → ${m.otraBodega!.nombre}' : '${m.otraBodega!.nombre} → ${m.bodega}'
    else
      m.bodega,
    if (m.compra case final c?) c.folio,
    if (m.conteo case final c?) c,
    if (m.proveedor case final p?) p,
    diaDeInventario(m.dia),
    if (m.costoMenores case final c? when m.cantidad > 0 && m.clase != ClaseDeMovimientoDeInventario.traspaso && m.clase != ClaseDeMovimientoDeInventario.regreso)
      '${importeEnPantalla(c, d.moneda)} cada uno',
    if (m.quien.isNotEmpty) m.quien,
  ].join(' · ');

  Widget _ultimos(DetalleDeArticulo d) {
    final colors = context.colors;
    final ultimos = _deUnLado(d, cancelados: false).take(5).toList();

    return TarjetaConIcono(
      key: const Key('articulo-ultimos'),
      icono: Icons.swap_vert,
      titulo: 'Últimos movimientos',
      derecha: d.movimientos.length > ultimos.length
          ? TextButton(
              onPressed: () => setState(() => _pestana = _Pestana.movimientos),
              child: const Text('Ver todos'),
            )
          : null,
      child: ultimos.isEmpty
          ? Text(
              'Todavía no entra nada. Entra con una compra, o con una entrada de lo que ya tienes.',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, m) in ultimos.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle))),
                    child: ArribaYAbajo(_queFue(m, d), _detalleDe(m, d)),
                  ),
              ],
            ),
    );
  }

  Widget _movimientos(DetalleDeArticulo d) {
    final colors = context.colors;
    final vigentes = _deUnLado(d, cancelados: false);
    final cancelados = _deUnLado(d, cancelados: true);
    final filas = _cancelados ? cancelados : vigentes;
    final puedeCancelar = widget.permisos.ajustar && widget.guardia != null && !d.archivado;

    List<AccionDeRenglon> acciones(MovimientoDeInventario m) => [
      if (m.compra case final c? when widget.alAbrirCompra != null)
        (texto: 'Abrir ${c.folio}', icono: Icons.shopping_cart_outlined, alPulsar: () => widget.alAbrirCompra!(c.id), destruye: false),
      if (puedeCancelar && m.seCancelaAqui)
        (texto: 'Cancelar', icono: Icons.block, alPulsar: () => _cancelarMovimiento(m), destruye: true),
    ];

    return TarjetaConIcono(
      key: const Key('articulo-movimientos'),
      icono: Icons.swap_vert,
      titulo: 'Movimientos',
      subtitulo: 'Lo de una compra se corrige o cancela desde la compra',
      derecha: _vigentesYCancelados(vigentes.length, cancelados.length),
      child: TablaSencilla(
        columnas: const [('Qué', 5), ('Dónde y cuándo', 6), ('Cantidad', 2)],
        vacia: _cancelados ? 'Ninguno cancelado.' : 'Todavía no hay movimientos.',
        filas: [
          for (final m in filas)
            [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_queFue(m, d), style: AppTypography.bodyStrong),
                  if (m.motivo case final x?) Text(x, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                ],
              ),
              Text(_detalleDe(m, d), style: AppTypography.body.copyWith(color: colors.textMuted)),
              Text(
                '${m.cantidad > 0 ? '+' : '−'}${numeroConComas(m.cantidad.abs())}',
                textAlign: TextAlign.right,
                style: AppTypography.bodyStrong.copyWith(
                  color: m.cantidad > 0 ? colors.success : colors.error,
                  fontFeatures: AppTypography.dataFeatures,
                ),
              ),
              MenuDeRenglon(acciones(m)),
            ],
        ],
      ),
    );
  }

  Widget _compras(DetalleDeArticulo d) {
    final colors = context.colors;
    final vigentes = [for (final c in d.compras) if (!c.cancelada) c];
    final canceladas = [for (final c in d.compras) if (c.cancelada) c];
    final filas = _cancelados ? canceladas : vigentes;

    return TarjetaConIcono(
      key: const Key('articulo-compras'),
      icono: Icons.shopping_cart_outlined,
      titulo: 'Compras',
      subtitulo: 'Cada una es un egreso en Finanzas',
      derecha: _vigentesYCancelados(vigentes.length, canceladas.length, femenino: 'a'),
      child: TablaSencilla(
        columnas: const [('Compra', 3), ('Proveedor', 4), ('Dónde', 4), ('Cantidad', 2), ('Precio', 2)],
        vacia: _cancelados ? 'Ninguna cancelada.' : 'Todavía no se ha comprado.',
        filas: [
          for (final c in filas)
            [
              switch (widget.alAbrirCompra) {
                final abrir? => InkWell(
                  key: Key('articulo-compra-${c.folio}'),
                  onTap: () => abrir(c.compraId),
                  child: ArribaYAbajo(c.folio, diaDeInventario(c.dia)),
                ),
                null => ArribaYAbajo(c.folio, diaDeInventario(c.dia)),
              },
              Text(c.proveedor),
              Text([c.bodega, if (c.talla.isNotEmpty) 'talla ${c.talla}'].join(' · '), style: TextStyle(color: colors.textMuted)),
              Text(numeroConComas(c.cantidad), textAlign: TextAlign.right),
              Text(importeEnPantalla(c.precioMenores, d.moneda), textAlign: TextAlign.right),
              const SizedBox(width: 40),
            ],
        ],
      ),
    );
  }

  Widget _historialDe() {
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('articulo-historial'),
      icono: Icons.history,
      titulo: 'Historial',
      child: switch (_historial) {
        null => const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Center(child: CircularProgressIndicator()),
        ),
        [] => Text('Todavía no hay nada que contar.', style: AppTypography.body.copyWith(color: colors.textMuted)),
        final h => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, e) in h.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.queFue, style: AppTypography.bodyStrong),
                    Text(
                      [if (e.quien case final q?) q, if (e.cuando case final c?) fechaYHora(c), ...e.cambios].join(' · '),
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                    if (e.motivo case final m?) Text('Motivo: $m', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
          ],
        ),
      },
    );
  }
}

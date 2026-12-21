/// **POR ATENDER** de inventario (10C, p10-9): lo que falta comprar, lo que se puede traer de otra
/// bodega, lo que está en lavandería o reparación, los resguardos sin firmar y lo que no ha regresado
/// alguien que ya se fue. Lo mismo avisa la campana.
///
/// Verlo pide `PermisoCompany.inventarioVer`, el de la pestaña. «Registrar compra» pide registrar
/// compras; «Pasar de bodega», «Regresó», «Subir firmado» y «Resolver» piden
/// `PermisoCompany.inventarioCrear`. Sin el permiso, el renglón sólo abre su artículo o su entrega.
library;

import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../activos/web/presentation/piezas_de_activo.dart' show Pastilla, cuantosDe;
import '../../../activos/web/presentation/tablas_de_servicio.dart' show TablaSencilla;
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/entregas.dart';
import '../modelos/inventario.dart';
import '../modelos/por_atender.dart';
import 'dialogo_de_compra.dart';
import 'dialogos_de_entrega.dart';
import 'dialogos_de_inventario.dart';
import 'piezas_de_inventario.dart';

typedef _Clase = ClaseDePendienteDeInventario;

class PorAtenderInventarioWebScreen extends StatefulWidget {
  const PorAtenderInventarioWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.inventario,
    required this.compras,
    required this.guardia,
    required this.alAbrirArticulo,
    required this.alAbrirEntrega,
    this.elegir = elegirArchivo,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeInventario inventario;
  final PermisosDeCompras compras;
  final GuardiaDeSalida? guardia;
  final ValueChanged<String> alAbrirArticulo;
  final ValueChanged<String> alAbrirEntrega;
  final SelectorDeArchivo elegir;

  @override
  State<PorAtenderInventarioWebScreen> createState() => _PorAtenderState();
}

class _PorAtenderState extends State<PorAtenderInventarioWebScreen> {
  PorAtenderInventario? _datos;
  Failure? _fallo;
  bool _cargando = true;

  /// Nulo: todo. Si no, el grupo de la pastilla.
  String? _grupo;

  /// El renglón que se está atendiendo.
  int? _ocupado;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(PorAtenderInventarioWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _datos = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leido = await widget.repositorio.porAtender(widget.empresaId);

    if (!mounted) return;

    setState(() {
      _cargando = false;
      leido.when(ok: (d) => _datos = d, failure: (f) => _fallo = f);
    });
  }

  DondeInventario? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  /// Abre un cuadro; si quedó, vuelve a leer lo pendiente.
  Future<void> _atender<T>(int i, Future<T?> Function(DondeInventario donde) abrir, String exito) async {
    final donde = _donde;
    if (donde == null) return;

    final hecho = await abrir(donde);
    if (!mounted || hecho == null) return;

    RisegFeedback.showSuccess(context, exito);
    _cargar();
  }

  /// El renglón gira mientras se lee lo que el cuadro necesita; el cuadro ya no.
  Future<R> _leyendo<R>(int i, Future<R> leer) async {
    setState(() => _ocupado = i);
    try {
      return await leer;
    } finally {
      if (mounted) setState(() => _ocupado = null);
    }
  }

  void _comprar(int i, PendienteDeInventario p) => _atender(
    i,
    (donde) => mostrarRegistrarCompra(
      context,
      donde: donde,
      lleva: (articuloId: p.articuloId!, bodegaId: p.bodegaId, talla: p.talla, cantidad: p.falta ?? 1),
      elegir: widget.elegir,
    ),
    'Quedó la compra: ya está en la bodega y en Finanzas.',
  );

  void _traer(int i, PendienteDeInventario p) => _atender(i, (donde) async {
    final leido = await _leyendo(i, widget.repositorio.articulo(widget.empresaId, p.articuloId!));
    if (!mounted) return null;

    final articulo = leido.when(ok: (a) => a, failure: (f) {
      RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f));
      return null;
    });
    if (articulo == null) return null;

    return mostrarTraspaso(
      context,
      donde: donde,
      articulo: articulo,
      lleva: (desde: p.deBodegaId!, hacia: p.bodegaId!, talla: p.talla, cantidad: p.falta ?? 1),
    );
  }, 'Quedó el paso de bodega.');

  void _regreso(int i, PendienteDeInventario p) => _atender(i, (donde) async {
    final fuera = p.comoFuera;
    if (fuera == null) return null;

    final opciones = await _leyendo(i, widget.repositorio.opcionesDeEntrega(widget.empresaId));
    if (!mounted) return null;

    return mostrarRegreso(
      context,
      donde: donde,
      fuera: fuera,
      bodegas: opciones.when(ok: (o) => o.bodegas, failure: (_) => const []),
    );
  }, 'Quedó lo que regresó.');

  void _resolver(int i, PendienteDeInventario p) => _atender(i, (donde) async {
    final opciones = await _leyendo(i, widget.repositorio.opcionesDeEntrega(widget.empresaId));
    if (!mounted) return null;

    return mostrarRecibir(
      context,
      donde: donde,
      personaId: p.personaId,
      personas: opciones.when(ok: (o) => o.personas, failure: (_) => const <PersonaParaEntregar>[]),
    );
  }, 'Quedó lo que regresó.');

  Future<void> _subirFirmado(int i, PendienteDeInventario p) async {
    final id = p.entregaId;
    final archivo = await widget.elegir(const ['pdf', 'png', 'jpg', 'jpeg']);
    if (id == null || archivo == null || !mounted) return;

    setState(() => _ocupado = i);
    final r = await widget.repositorio.subirResguardoFirmado(widget.empresaId, id, archivo);
    if (!mounted) return;
    setState(() => _ocupado = null);

    r.when(
      ok: (_) {
        RisegFeedback.showSuccess(context, 'Se subió el resguardo firmado.');
        _cargar();
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_datos, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo leer lo que hay por atender',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final d?, _) => Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                _portada(d),
                if (!d.nadaPendiente) _pastillas(d),
                _tabla(d),
                Text(
                  'El mínimo lo pone cada empresa en cada bodega, y por talla si quiere. Al tocar «Registrar '
                  'compra» se abre la compra con el artículo y lo que falta ya puesto. «Regresó» devuelve la '
                  'pieza a la bodega como usada, o la manda a desechar.',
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

  Widget _portada(PorAtenderInventario d) {
    final vidrios = [
      Vidrio(
        'Bajo el mínimo',
        key: const Key('inv-atender-minimo'),
        valor: '${d.bajoElMinimo}',
        nota: d.bajoElMinimo == 0 && d.seTraen == 0
            ? 'nada falta comprar'
            : [
                if (d.bajoElMinimo > 0) ...[
                  cuantosDe(d.articulosBajo, 'artículo', 'artículos'),
                  if (d.tallasBajo > 0) cuantosDe(d.tallasBajo, 'talla', 'tallas'),
                ],
                if (d.seTraen > 0) '${d.seTraen} se ${d.seTraen == 1 ? 'puede' : 'pueden'} traer',
              ].join(' · '),
        grande: true,
      ),
      Vidrio(
        'En lavandería o reparación',
        key: const Key('inv-atender-fuera'),
        valor: cuantosDe(d.piezasFuera, 'pieza', 'piezas'),
        nota: switch (d.diasDeLaMasVieja) {
          null => 'nada está fuera',
          0 => 'todo salió hoy',
          final n => 'la más vieja, hace ${_dias(n)}',
        },
        grande: true,
      ),
      Vidrio(
        'Resguardos sin firmar',
        key: const Key('inv-atender-resguardos'),
        valor: '${d.resguardosSinFirmar}',
        nota: switch ((d.resguardosSinFirmar, d.resguardosDeHoy)) {
          (0, _) => 'todos firmados',
          (_, 0) => 'ninguno es de hoy',
          (_, final hoy) => '$hoy de hoy',
        },
        grande: true,
      ),
      Vidrio(
        'Sin regresar',
        key: const Key('inv-atender-sin-regresar'),
        valor: cuantosDe(d.piezasSinRegresar, 'pieza', 'piezas'),
        nota: d.piezasSinRegresar == 0
            ? 'nadie se fue con algo'
            : 'de ${d.personasSinRegresar == 1 ? 'alguien que ya se fue' : '${d.personasSinRegresar} que ya se fueron'}',
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('inv-atender-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          const RotuloClaro('Por atender'),
          Text('Lo que falta comprar, lo que no ha regresado', style: AppTypography.heading2.copyWith(color: Colors.white)),
          const TextoClaro('Lo mismo te avisa la campana'),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  Widget _pastillas(PorAtenderInventario d) {
    final grupos = <String>{
      for (final c in _Clase.values)
        if (d.renglones.any((r) => r.clase.grupo == c.grupo)) c.grupo,
    };

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        Pastilla(
          key: const Key('inv-atender-todo'),
          texto: 'Todo (${d.renglones.length})',
          elegida: _grupo == null,
          alPulsar: () => setState(() => _grupo = null),
        ),
        for (final g in grupos)
          Pastilla(
            key: Key('inv-atender-grupo-$g'),
            texto: '$g (${d.renglones.where((r) => r.clase.grupo == g).length})',
            elegida: _grupo == g,
            alPulsar: () => setState(() => _grupo = g),
          ),
      ],
    );
  }

  static String _dias(int n) => n == 1 ? '1 día' : '$n días';

  Widget _tabla(PorAtenderInventario d) {
    final colors = context.colors;
    final puede = widget.guardia != null;
    final renglones = [
      for (final (i, r) in d.renglones.indexed)
        if (_grupo == null || r.clase.grupo == _grupo) (i, r),
    ];

    (String, VoidCallback)? accion(int i, PendienteDeInventario r) => switch (r.clase) {
      _Clase.minimo when puede && widget.compras.registrar && r.articuloId != null => (
        'Registrar compra',
        () => _comprar(i, r),
      ),
      _Clase.traer when puede && widget.inventario.crear && r.articuloId != null && r.deBodegaId != null && r.bodegaId != null =>
        ('Pasar de bodega', () => _traer(i, r)),
      _Clase.lavanderia || _Clase.reparacion when puede && widget.inventario.crear && r.comoFuera != null => (
        'Regresó',
        () => _regreso(i, r),
      ),
      _Clase.resguardo when puede && widget.inventario.crear && r.entregaId != null => (
        'Subir firmado',
        () => _subirFirmado(i, r),
      ),
      _Clase.sinRegresar when puede && widget.inventario.crear && r.personaId != null => ('Resolver', () => _resolver(i, r)),
      _ => null,
    };

    // El primero que se puede atender va resaltado, como en la imagen aprobada.
    final primero = renglones.where((x) => accion(x.$1, x.$2) != null).firstOrNull?.$1;

    Widget boton(int i, PendienteDeInventario r) {
      if (_ocupado == i) {
        return const SizedBox(
          width: 170,
          child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))),
        );
      }

      final a = accion(i, r) ?? ('Ver', () => _abrir(r));
      final alPulsar = _ocupado == null ? a.$2 : null;

      return SizedBox(
        width: 170,
        child: Align(
          alignment: Alignment.centerRight,
          child: i == primero
              ? FilledButton(key: Key('inv-atender-accion-$i'), onPressed: alPulsar, child: Text(a.$1))
              : TextButton(key: Key('inv-atender-accion-$i'), onPressed: alPulsar, child: Text(a.$1)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: d.nadaPendiente
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  Icon(Icons.check_circle_outline, color: colors.success),
                  const Expanded(
                    child: Text(
                      'Todo al día: nada está bajo el mínimo, nada está fuera, los resguardos están firmados y '
                      'nadie se fue con algo.',
                      style: AppTypography.body,
                    ),
                  ),
                ],
              ),
            )
          : TablaSencilla(
              columnas: const [('Qué', 5), ('Artículo', 6), ('Cuándo', 3)],
              vacia: 'Nada de esto por ahora.',
              filas: [
                for (final (i, r) in renglones)
                  [
                    Row(
                      spacing: AppSpacing.sm,
                      children: [
                        Icon(_icono(r.clase), color: _colorDeIcono(r.clase, colors), size: 22),
                        Expanded(child: ArribaYAbajo(r.clase.nombre, _detalle(r, d.moneda))),
                      ],
                    ),
                    InkWell(
                      key: Key('inv-atender-articulo-$i'),
                      onTap: () => _abrir(r),
                      child: Row(
                        spacing: AppSpacing.sm,
                        children: [
                          IconoDeCategoria(r.categoria ?? '', lado: 34),
                          Expanded(child: ArribaYAbajo(_queEs(r), _dondeEsta(r, d.moneda))),
                        ],
                      ),
                    ),
                    Align(alignment: Alignment.centerLeft, child: _cuando(r)),
                    boton(i, r),
                  ],
              ],
            ),
    );
  }

  void _abrir(PendienteDeInventario r) => switch (r) {
    PendienteDeInventario(clase: _Clase.minimo || _Clase.traer, articuloId: final a?) => widget.alAbrirArticulo(a),
    PendienteDeInventario(entregaId: final e?) => widget.alAbrirEntrega(e),
    PendienteDeInventario(articuloId: final a?) => widget.alAbrirArticulo(a),
    _ => null,
  };

  static IconData _icono(_Clase c) => switch (c) {
    _Clase.minimo => Icons.trending_down,
    _Clase.traer => Icons.swap_horiz,
    _Clase.lavanderia => Icons.local_laundry_service_outlined,
    _Clase.reparacion => Icons.build_outlined,
    _Clase.resguardo => Icons.description_outlined,
    _Clase.sinRegresar => Icons.person_off_outlined,
  };

  static Color _colorDeIcono(_Clase c, AppColorScheme colors) => switch (c) {
    _Clase.minimo || _Clase.sinRegresar => colors.error,
    _Clase.traer => colors.accentText,
    _Clase.lavanderia || _Clase.reparacion => colors.warning,
    _Clase.resguardo => colors.textMuted,
  };

  /// Lo de abajo en la columna «Qué».
  static String _detalle(PendienteDeInventario r, String moneda) => switch (r.clase) {
    _Clase.minimo => 'quedan ${r.cantidad} · mínimo ${r.minimo ?? 0}',
    _Clase.traer => '${r.bodega ?? ''} tiene ${r.cantidad} · mínimo ${r.minimo ?? 0}',
    _Clase.lavanderia => cantidadCon(r.cantidad, r.unidad),
    _Clase.reparacion => r.motivo ?? cantidadCon(r.cantidad, r.unidad),
    _Clase.resguardo => r.resguardo ?? r.entrega ?? '',
    _Clase.sinRegresar => switch (r.desde) {
      final d? => 'se fue el ${diaDeInventario(d)}',
      null => 'ya se fue',
    },
  };

  static String _queEs(PendienteDeInventario r) => switch (r.clase) {
    _Clase.resguardo || _Clase.sinRegresar => r.resumen ?? r.paquete ?? r.articuloConTalla,
    _ => r.articuloConTalla,
  };

  static String? _dondeEsta(PendienteDeInventario r, String moneda) => switch (r.clase) {
    _Clase.minimo => [
      if (r.bodega case final b?) b,
      if (r.ultimoCostoMenores case final c?) 'última compra ${importeEnPantalla(c, moneda)}',
    ].join(' · '),
    _Clase.traer => 'en ${r.deBodega ?? 'otra bodega'} hay ${r.enLaOtra ?? 0}',
    _Clase.lavanderia => [if (r.lugar case final l?) l, if (r.persona case final p?) 'de $p'].join(' · '),
    _Clase.reparacion => [if (r.lugar case final l?) l, if (r.desde case final d?) 'desde ${diaDeInventario(d)}'].join(' · '),
    _Clase.resguardo || _Clase.sinRegresar => r.persona,
  };

  Widget _cuando(PendienteDeInventario r) => switch (r.clase) {
    _Clase.minimo => Etiqueta('Faltan ${r.falta ?? 0}', tono: TonoDeEtiqueta.rojo),
    _Clase.traer => const Etiqueta('Sin comprar', tono: TonoDeEtiqueta.gris),
    _Clase.lavanderia || _Clase.reparacion => switch (r.dias ?? 0) {
      0 => const Etiqueta('Desde hoy', tono: TonoDeEtiqueta.gris),
      final n => Etiqueta('Hace ${_dias(n)}', tono: TonoDeEtiqueta.ambar),
    },
    _Clase.resguardo => switch (r.dias ?? 0) {
      0 => const Etiqueta('Hoy', tono: TonoDeEtiqueta.gris),
      final n => Etiqueta('Hace ${_dias(n)}', tono: TonoDeEtiqueta.ambar),
    },
    _Clase.sinRegresar => switch (r.dias ?? 0) {
      0 => const Etiqueta('Hoy', tono: TonoDeEtiqueta.rojo),
      final n => Etiqueta('Hace ${_dias(n)}', tono: TonoDeEtiqueta.rojo),
    },
  };
}

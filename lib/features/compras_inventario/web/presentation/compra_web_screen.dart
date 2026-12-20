/// **UNA COMPRA** (10A): sus partidas, su egreso en Finanzas, su factura y lo que le ha pasado.
///
/// Subir la factura pide `PermisoCompany.comprasCrear` o `comprasCorregir`; corregir,
/// `comprasCorregir`; cancelar, `comprasCancelar`.
library;

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../activos/web/presentation/tablas_de_servicio.dart' show TablaSencilla;
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/inventario.dart';
import 'dialogo_de_compra.dart';
import 'dialogos_de_inventario.dart';
import 'piezas_de_inventario.dart';

class CompraWebScreen extends StatefulWidget {
  const CompraWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.compraId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    this.alAbrirArticulo,
    this.alAbrirActivo,
    this.alAbrirEgreso,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final String compraId;
  final PermisosDeCompras permisos;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Nulos si no puede ver eso: el nombre, sin enlace.
  final ValueChanged<String>? alAbrirArticulo;
  final ValueChanged<String>? alAbrirActivo;
  final ValueChanged<String>? alAbrirEgreso;
  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<CompraWebScreen> createState() => _CompraState();
}

class _CompraState extends State<CompraWebScreen> {
  DetalleDeCompra? _detalle;
  List<SucesoDeInventario>? _historial;
  Failure? _fallo;

  /// Lo que se está subiendo o bajando: `pdf` o `xml`.
  String? _ocupado;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(CompraWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.compraId != widget.compraId || antes.empresaId != widget.empresaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.compraId;

    setState(() => _fallo = null);

    final leida = await widget.repositorio.compra(widget.empresaId, id);

    if (!mounted || id != widget.compraId) return;

    leida.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.id, d.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historialDeCompra(widget.empresaId, id);

    if (!mounted || id != widget.compraId) return;

    final enOrden = leido.when(ok: (h) => [...h], failure: (_) => <SucesoDeInventario>[])
      ..sort((a, b) => (b.cuando ?? DateTime(0)).compareTo(a.cuando ?? DateTime(0)));
    setState(() => _historial = enOrden);
  }

  void _poner(DetalleDeCompra d) {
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

  Future<void> _corregir() async {
    final donde = _donde;
    final d = _detalle;
    if (donde == null || d == null) return;

    final hecha = await mostrarCorregirCompra(context, donde: donde, compra: d);

    if (!mounted) return;
    if (hecha == null) return _cargar();

    _poner(hecha);
    RisegFeedback.showSuccess(context, 'Quedó corregida: el egreso también.');
  }

  Future<void> _cancelar() async {
    final donde = _donde;
    final d = _detalle;
    if (donde == null || d == null) return;

    final activos = [for (final p in d.partidas) ...p.activos];
    final hecha = await mostrarConMotivo<DetalleDeCompra>(
      context,
      guardia: donde.guardia,
      llave: 'cancelar-compra',
      titulo: '¿Por qué se cancela ${d.folio}?',
      icono: Icons.block,
      rotulo: 'Cancelar compra',
      queEs: '${d.proveedor} · ${importeEnPantalla(d.totalMenores, d.moneda)}',
      detalle: '${d.folio} · ${diaDeInventario(d.dia)}',
      boton: 'Cancelar con este motivo',
      etiquetaDelMotivo: 'Por qué se cancela',
      loQuePasa: [
        (
          'Se cancela su egreso ${d.egreso?.folio ?? ''}'.trim(),
          d.conTarjeta ? 'el cargo sale de la tarjeta' : 'el dinero regresa a ${d.pagadoCon ?? 'la cuenta'}',
        ),
        if (d.totalDe(DestinoDePartida.inventario) > 0)
          ('Sale del inventario lo que entró', 'si ya se entregó o se movió, no alcanza: primero se resuelve eso'),
        if (activos.isNotEmpty)
          ('Antes, sus activos se dan de baja', '${activos.map((a) => a.folio).join(' · ')} · si siguen vigentes, no se puede cancelar'),
        ('No se borra', 'queda en «Canceladas» con su motivo, quién y cuándo'),
      ],
      hacer: (m) => widget.repositorio.cancelarCompra(widget.empresaId, d.id, version: d.version, motivo: m),
    );

    if (!mounted) return;
    if (hecha == null) return _cargar();

    _poner(hecha);
    RisegFeedback.showSuccess(context, 'Se canceló ${hecha.folio}.');
  }

  Future<void> _ocupadoEn<T>(String que, Future<Result<T>> Function() hacer, void Function(T) alTerminar) async {
    setState(() => _ocupado = que);

    final r = await hacer();

    if (!mounted) return;

    setState(() => _ocupado = null);
    r.when(ok: alTerminar, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)));
  }

  Future<void> _subir(String clase) async {
    final d = _detalle;
    final archivo = await widget.elegir(clase == 'xml' ? const ['xml'] : const ['pdf', 'png', 'jpg', 'jpeg']);
    if (archivo == null || d == null || !mounted) return;

    await _ocupadoEn(clase, () => widget.repositorio.subirFactura(widget.empresaId, d.id, archivo), (hecha) {
      _poner(hecha);
      RisegFeedback.showSuccess(context, clase == 'xml' ? 'Se subió el XML.' : 'Se subió la factura.');
    });
  }

  Future<void> _ver(ArchivoDeCompra a) async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn(a.clase, () => widget.repositorio.bajarFactura(widget.empresaId, d.id, a), widget.abrir);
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
        title: 'No se pudo abrir la compra',
        message: f is ApiHttpFailure && f.statusCode == 404 ? 'Ya no está en esta empresa.' : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Compras', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeCompra d) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('compra-volver'),
            onPressed: widget.alVolver,
            icon: const Icon(Icons.chevron_left, size: 18),
            label: const Text('Compras'),
          ),
        ),
        _portada(d),
        if (d.cancelacion case final c?)
          CajaDeAviso(
            key: const Key('compra-cancelada'),
            mensaje: [
              'Se canceló',
              if (c.cuando case final x?) 'el ${fechaCorta(x)}',
              if (c.quien case final q?) 'por $q',
              ': ${c.motivo}',
            ].join(' ').replaceAll(' :', ':'),
          ),
        _partidas(d),
        LayoutBuilder(
          builder: (context, caja) {
            final izquierda = _factura(d);
            final derecha = _historialDe();

            return caja.maxWidth < 980
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: [izquierda, derecha])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.md,
                    children: [Expanded(child: izquierda), Expanded(child: derecha)],
                  );
          },
        ),
        Text(
          'El egreso de Finanzas se corrige y se cancela desde aquí, junto con lo que entró al inventario. Una partida que '
          'ya es un activo no se cambia: si hace falta, se da de baja el activo y se cancela la compra.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    ),
  );

  Widget _portada(DetalleDeCompra d) {
    final p = widget.permisos;
    final vivo = widget.guardia != null && !d.cancelada;
    final egreso = d.egreso;
    final activos = [for (final x in d.partidas) ...x.activos];

    final vidrios = [
      Vidrio(
        'A inventario',
        key: const Key('compra-a-inventario'),
        valor: importeEnPantalla(d.totalDe(DestinoDePartida.inventario), d.moneda),
        nota: switch (d.partidas.where((x) => x.destino == DestinoDePartida.inventario).length) {
          0 => 'nada para la bodega',
          1 => '1 partida · entró a su bodega',
          final n => '$n partidas · entraron a su bodega',
        },
        grande: true,
      ),
      Vidrio(
        'Activos',
        key: const Key('compra-activos'),
        valor: importeEnPantalla(d.totalDe(DestinoDePartida.activo), d.moneda),
        nota: activos.isEmpty ? 'ninguno' : activos.map((a) => a.folio).join(' · '),
        grande: true,
      ),
      Vidrio(
        'Gasto directo',
        key: const Key('compra-gasto'),
        valor: importeEnPantalla(d.totalDe(DestinoDePartida.gasto), d.moneda),
        nota: switch (d.partidas.where((x) => x.destino == DestinoDePartida.gasto).length) {
          0 => 'ninguno',
          1 => '1 partida',
          final n => '$n partidas',
        },
        grande: true,
      ),
      Vidrio(
        d.conTarjeta ? 'Se cargó a' : 'Salió de',
        key: const Key('compra-pagado-con'),
        valor: d.pagadoCon ?? '—',
        nota: [if (egreso != null) egreso.folio, if (egreso?.cancelado ?? false) 'cancelado'].join(' · '),
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('compra-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RotuloClaro([d.folio, diaDeInventario(d.dia), if (d.cancelada) 'cancelada'].join(' · ')),
                  DineroEnGrande(d.totalMenores, moneda: d.moneda),
                  TextoClaro([d.proveedor, if (d.folioDeFactura case final f?) 'factura $f'].join(' · ')),
                ],
              ),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (egreso != null && widget.alAbrirEgreso != null)
                    BotonDePortada(
                      key: const Key('compra-ver-egreso'),
                      texto: 'Abrir el egreso',
                      icono: Icons.account_balance_outlined,
                      contorno: true,
                      alPulsar: () => widget.alAbrirEgreso!(egreso.id),
                    ),
                  if (vivo && p.corregir)
                    BotonDePortada(
                      key: const Key('compra-corregir'),
                      texto: 'Corregir',
                      icono: Icons.edit_outlined,
                      contorno: true,
                      alPulsar: _corregir,
                    ),
                  if (vivo && p.cancelar)
                    BotonDePortada(
                      key: const Key('compra-cancelar'),
                      texto: 'Cancelar la compra',
                      icono: Icons.block,
                      contorno: true,
                      alPulsar: _cancelar,
                    ),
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

  Widget _partidas(DetalleDeCompra d) {
    final colors = context.colors;

    Widget enlace(String texto, VoidCallback? alPulsar, {Key? key}) => alPulsar == null
        ? Text(texto, style: AppTypography.bodyStrong)
        : InkWell(
            key: key,
            onTap: alPulsar,
            child: Text(
              texto,
              style: AppTypography.bodyStrong.copyWith(color: colors.accentText, decoration: TextDecoration.underline),
            ),
          );

    return TarjetaConIcono(
      key: const Key('compra-lo-que-se-compro'),
      icono: Icons.list_alt,
      titulo: 'Lo que se compró',
      subtitulo: 'Total ${importeEnPantalla(d.totalMenores, d.moneda)}',
      child: TablaSencilla(
        columnas: const [('Va a', 3), ('Qué', 6), ('Dónde', 5), ('Cantidad', 2), ('Precio', 3), ('Importe', 3)],
        filas: [
          for (final x in d.partidas)
            [
              Etiqueta(
                x.destino.nombre,
                tono: switch (x.destino) {
                  DestinoDePartida.inventario => TonoDeEtiqueta.azul,
                  DestinoDePartida.activo => TonoDeEtiqueta.verde,
                  DestinoDePartida.gasto => TonoDeEtiqueta.gris,
                },
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (x.destino == DestinoDePartida.inventario && x.articuloId != null)
                    enlace(
                      x.que,
                      widget.alAbrirArticulo == null ? null : () => widget.alAbrirArticulo!(x.articuloId!),
                      key: Key('compra-articulo-${x.numero}'),
                    )
                  else
                    Text(x.que, style: AppTypography.bodyStrong),
                  if (x.activos.isNotEmpty)
                    Wrap(
                      spacing: AppSpacing.xs,
                      children: [
                        for (final a in x.activos)
                          enlace(
                            a.folio,
                            widget.alAbrirActivo == null ? null : () => widget.alAbrirActivo!(a.id),
                            key: Key('compra-activo-${a.folio}'),
                          ),
                      ],
                    ),
                ],
              ),
              Text(x.donde, style: AppTypography.body.copyWith(color: colors.textMuted)),
              Text(
                x.unidad == null ? numeroConComas(x.cantidad) : cantidadCon(x.cantidad, x.unidad!),
                textAlign: TextAlign.right,
              ),
              Text(importeEnPantalla(x.precioMenores, d.moneda), textAlign: TextAlign.right),
              Text(
                importeEnPantalla(x.importeMenores, d.moneda),
                textAlign: TextAlign.right,
                style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
              ),
              const SizedBox(width: 40),
            ],
        ],
      ),
    );
  }

  Widget _factura(DetalleDeCompra d) {
    final p = widget.permisos;
    final puedeSubir = (p.registrar || p.corregir) && widget.guardia != null && !d.cancelada;

    Widget boton(String texto, String que, VoidCallback alPulsar, {Key? key}) => TextButton(
      key: key,
      onPressed: _ocupado == null ? alPulsar : null,
      child: _ocupado == que
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(texto),
    );

    Widget renglon(String clase, String nombre) {
      final a = d.vigenteDe(clase);

      return Padding(
        key: Key('compra-archivo-$clase'),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            Icon(clase == 'xml' ? Icons.code : Icons.picture_as_pdf_outlined, color: context.colors.textMuted),
            Expanded(
              child: ArribaYAbajo(
                nombre,
                switch (a) {
                  null => 'Todavía no se sube',
                  final x => [x.nombre, x.quien, if (x.cuando case final c?) fechaCorta(c)].join(' · '),
                },
              ),
            ),
            if (a != null) boton('Ver', clase, () => _ver(a), key: Key('compra-ver-$clase')),
            if (puedeSubir) boton(a == null ? 'Subir' : 'Sustituir', clase, () => _subir(clase), key: Key('compra-subir-$clase')),
          ],
        ),
      );
    }

    return TarjetaConIcono(
      key: const Key('compra-factura'),
      icono: Icons.receipt_long_outlined,
      titulo: 'Factura',
      subtitulo: 'Una nueva sustituye a la anterior, que se conserva',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [renglon('pdf', 'PDF (o su foto)'), renglon('xml', 'XML')],
      ),
    );
  }

  Widget _historialDe() {
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('compra-historial'),
      icono: Icons.history,
      titulo: 'Historial',
      child: switch (_historial) {
        null => const Padding(padding: EdgeInsets.all(AppSpacing.md), child: Center(child: CircularProgressIndicator())),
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
                    Text(e.clase == 'alta' ? 'Se registró' : e.queFue, style: AppTypography.bodyStrong),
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

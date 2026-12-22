/// **UNA ENTREGA** (10B): lo que se llevó, lo que ha regresado y cómo, su resguardo y su historial.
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
import '../modelos/entregas.dart';
import '../modelos/inventario.dart';
import 'dialogos_de_entrega.dart';
import 'dialogos_de_inventario.dart';
import 'piezas_de_inventario.dart';

class EntregaWebScreen extends StatefulWidget {
  const EntregaWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.entregaId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirOtra,
    this.alAbrirArticulo,
    this.alAbrirActivo,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final String entregaId;
  final PermisosDeInventario permisos;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// El reemplazo de lo que regresó es otra entrega.
  final ValueChanged<String> alAbrirOtra;
  final ValueChanged<String>? alAbrirArticulo;
  final ValueChanged<String>? alAbrirActivo;
  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<EntregaWebScreen> createState() => _EntregaState();
}

class _EntregaState extends State<EntregaWebScreen> {
  DetalleDeEntrega? _detalle;
  List<SucesoDeInventario>? _historial;
  Failure? _fallo;

  /// Lo que se está subiendo o bajando: `pdf`, `firmado` o `todo`.
  String? _ocupado;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(EntregaWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.entregaId != widget.entregaId || antes.empresaId != widget.empresaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.entregaId;

    setState(() => _fallo = null);

    final leida = await widget.repositorio.entrega(widget.empresaId, id);

    if (!mounted || id != widget.entregaId) return;

    leida.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.id, d.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historialDeEntrega(widget.empresaId, id);

    if (!mounted || id != widget.entregaId) return;

    final enOrden = leido.when(ok: (h) => [...h], failure: (_) => <SucesoDeInventario>[])
      ..sort((a, b) => (b.cuando ?? DateTime(0)).compareTo(a.cuando ?? DateTime(0)));
    setState(() => _historial = enOrden);
  }

  void _poner(DetalleDeEntrega d) {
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

  Future<void> _recibir() async {
    final donde = _donde;
    final d = _detalle;
    if (donde == null || d == null || d.personaId == null) return;

    final hecho = await mostrarRecibir(context, donde: donde, personaId: d.personaId);

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Quedó lo que regresó.');
    await _cargar();

    if (hecho.reemplazo.isEmpty || !mounted) return;

    final otra = await mostrarEntregar(context, donde: donde, personaId: d.personaId, llevar: hecho.reemplazo);
    if (otra == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Quedó el reemplazo ${otra.folio}.');
    widget.alAbrirOtra(otra.id);
  }

  Future<void> _cancelar() async {
    final donde = _donde;
    final d = _detalle;
    if (donde == null || d == null) return;

    final descuentos = [
      for (final r in d.renglones)
        if (r.descuento case final x?) x.folio,
    ];
    final hecha = await mostrarConMotivo<DetalleDeEntrega>(
      context,
      guardia: donde.guardia,
      llave: 'cancelar-entrega',
      titulo: '¿Por qué se cancela ${d.folio}?',
      icono: Icons.block,
      rotulo: 'Cancelar entrega',
      queEs: '${d.quien} · ${d.piezas == 1 ? '1 pieza' : '${d.piezas} piezas'}',
      detalle: '${d.folio} · ${diaDeInventario(d.dia)}',
      boton: 'Cancelar con este motivo',
      etiquetaDelMotivo: 'Por qué se cancela',
      loQuePasa: [
        ('Todo regresa a ${d.bodega}', 'como estaba: lo nuevo como nuevo y lo usado como usado'),
        if (d.resguardo case final r?) ('Su resguardo ${r.folio} se cancela', 'queda en el expediente, marcado'),
        if (descuentos.isNotEmpty)
          ('Se cancela su cobro', '${descuentos.join(' · ')} · lo ya descontado no se devuelve solo'),
        if (d.activos.isNotEmpty) ('Los activos regresan a la bodega', d.activos.map((a) => a.folio).join(' · ')),
        ('No se borra', 'queda en «Canceladas» con su motivo, quién y cuándo'),
      ],
      hacer: (m) => widget.repositorio.cancelarEntrega(widget.empresaId, d.id, version: d.version, motivo: m),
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

  Future<void> _bajarResguardo() async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn('pdf', () => widget.repositorio.bajarResguardoDeEntrega(widget.empresaId, d), widget.abrir);
  }

  Future<void> _subirFirmado() async {
    final d = _detalle;
    final archivo = await widget.elegir(const ['pdf', 'png', 'jpg', 'jpeg']);
    if (archivo == null || d == null || !mounted) return;

    await _ocupadoEn('firmado', () => widget.repositorio.subirResguardoFirmado(widget.empresaId, d.id, archivo), (
      hecha,
    ) {
      _poner(hecha);
      RisegFeedback.showSuccess(context, 'Se subió el resguardo firmado.');
    });
  }

  Future<void> _bajarTodo() async {
    final d = _detalle;
    if (d?.personaId == null) return;

    await _ocupadoEn<ArchivoParaAbrir>('todo', () async {
      final tiene = await widget.repositorio.loQueTiene(widget.empresaId, d!.personaId!);
      return switch (tiene) {
        Ok(:final value) => widget.repositorio.bajarTodoLoQueTiene(widget.empresaId, value),
        Err(:final failure) => Err(failure),
      };
    }, widget.abrir);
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
        title: 'No se pudo abrir la entrega',
        message:
            f is ApiHttpFailure && f.statusCode == 404 ? 'Ya no está en esta empresa.' : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Entregas', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeEntrega d) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('entrega-volver'),
            onPressed: widget.alVolver,
            icon: const Icon(Icons.chevron_left, size: 18),
            label: const Text('Entregas'),
          ),
        ),
        _portada(d),
        if (d.cancelacion case final c?)
          CajaDeAviso(
            key: const Key('entrega-cancelada'),
            mensaje: [
              'Se canceló',
              if (c.cuando case final x?) 'el ${fechaCorta(x)}',
              if (c.quien case final q?) 'por $q',
              ': ${c.motivo}',
            ].join(' ').replaceAll(' :', ':'),
          ),
        _renglones(d),
        LayoutBuilder(
          builder: (context, caja) {
            final izquierda = d.aQuien == AQuien.persona ? _resguardo(d) : _consumo(d);
            final derecha = _historialDe();

            return caja.maxWidth < 980
                ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.md,
                  children: [izquierda, derecha],
                )
                : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.md,
                  children: [Expanded(child: izquierda), Expanded(child: derecha)],
                );
          },
        ),
        if (d.notas case final n? when n.trim().isNotEmpty)
          Text('Notas: $n', style: AppTypography.body.copyWith(color: context.colors.textMuted)),
      ],
    ),
  );

  Widget _portada(DetalleDeEntrega d) {
    final p = widget.permisos;
    final vivo = widget.guardia != null && !d.cancelada;
    // LO QUE SE QUEDA CON ÉL NO «REGRESA»: SE CUENTAN SÓLO LAS PARTES QUE VOLVIERON.
    // Y LO QUE NO REGRESÓ —lo que se le cobra al darlo de baja— tampoco.
    final regresaron = d.renglones.fold(
      0,
      (s, r) => s + r.regresos.where((x) => x.como != ComoRegresa.noRegreso).fold(0, (t, x) => t + x.cantidad),
    );

    final vidrios = [
      Vidrio(
        'Se llevó',
        key: const Key('entrega-piezas'),
        valor: d.piezas == 1 ? '1 pieza' : '${d.piezas} piezas',
        nota: 'de ${d.bodega}${d.paquete == null ? '' : ' · ${d.paquete}'}',
        grande: true,
      ),
      Vidrio(
        'Valor',
        key: const Key('entrega-valor'),
        valor: importeEnPantalla(d.valorMenores, d.moneda),
        nota: 'lo usado, a su valor de usado',
        grande: true,
      ),
      if (d.aQuien == AQuien.persona) ...[
        Vidrio(
          'Se le cobra',
          key: const Key('entrega-cobro'),
          valor: d.cobroMenores == 0 ? 'nada' : importeEnPantalla(d.cobroMenores, d.moneda),
          nota: d.cobroMenores == 0 ? 'todo es para su trabajo' : 'en descuentos de nómina',
          grande: true,
        ),
        Vidrio(
          'Ha regresado',
          key: const Key('entrega-regresado'),
          valor: regresaron == 1 ? '1 pieza' : '$regresaron piezas',
          nota: d.tienePiezas == 0 ? 'no le queda nada por regresar' : (d.tienePiezas == 1 ? 'le queda 1 por regresar' : 'le quedan ${d.tienePiezas} por regresar'),
          grande: true,
        ),
      ],
    ];

    return PortadaAzul(
      key: const Key('entrega-portada'),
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
                  Text(d.quien, style: AppTypography.heading1.copyWith(color: Colors.white)),
                  TextoClaro(
                    [
                      d.aQuien.nombre,
                      if (d.numero case final n?) 'No. $n',
                      if (d.detalleDeQuien case final x?) x,
                      'entregó ${d.entrego}',
                    ].join(' · '),
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (vivo && p.crear && d.aQuien == AQuien.persona && d.tienePiezas > 0)
                    BotonDePortada(
                      key: const Key('entrega-recibir'),
                      texto: 'Recibir lo que regresa',
                      icono: Icons.assignment_return_outlined,
                      alPulsar: _recibir,
                    ),
                  if (vivo && p.ajustar && d.seCancela)
                    BotonDePortada(
                      key: const Key('entrega-cancelar'),
                      texto: 'Cancelar la entrega',
                      icono: Icons.block,
                      contorno: true,
                      alPulsar: _cancelar,
                    ),
                ],
              ),
            ],
          ),
          LayoutBuilder(
            builder:
                (context, caja) =>
                    caja.maxWidth < 760
                        ? Column(spacing: AppSpacing.sm, children: vidrios)
                        : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  Widget _renglones(DetalleDeEntrega d) {
    final colors = context.colors;
    final aPersona = d.aQuien == AQuien.persona;

    Widget nombre(RenglonDeEntrega r) {
      final texto = '${r.articulo}${r.talla.isEmpty ? '' : ' · talla ${r.talla}'}';
      final abrir = widget.alAbrirArticulo;

      return abrir == null
          ? Text(texto, style: AppTypography.bodyStrong)
          : InkWell(
            key: Key('entrega-articulo-${r.id}'),
            onTap: () => abrir(r.articuloId),
            child: Text(
              texto,
              style: AppTypography.bodyStrong.copyWith(color: colors.accentText, decoration: TextDecoration.underline),
            ),
          );
    }

    return TarjetaConIcono(
      key: const Key('entrega-lo-que-se-llevo'),
      icono: Icons.checkroom_outlined,
      titulo: 'Lo que se llevó',
      subtitulo:
          'Valor ${importeEnPantalla(d.valorMenores, d.moneda)}${d.cobroMenores == 0 ? '' : ' · se cobra ${importeEnPantalla(d.cobroMenores, d.moneda)}'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          TablaSencilla(
            columnas: [
              ('Artículo', 6),
              ('Estado', 2),
              ('Cantidad', 2),
              ('Valor', 3),
              if (aPersona) ...[('Al terminar', 3), ('Se cobra', 4), ('Tiene', 2)],
            ],
            filas: [
              for (final r in d.renglones)
                [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      nombre(r),
                      for (final x in r.regresos)
                        Row(
                          key: Key('entrega-regreso-${x.id}'),
                          spacing: AppSpacing.xs,
                          children: [
                            Icon(Icons.subdirectory_arrow_right, size: 14, color: colors.textMuted),
                            Flexible(
                              child: Text(
                                '${diaDeInventario(x.dia)} · ${x.enPalabras}',
                                style: AppTypography.caption.copyWith(color: colors.textMuted),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  Etiqueta(
                    r.estado == EstadoDePieza.usado ? 'Usado' : 'Nuevo',
                    tono: r.estado == EstadoDePieza.usado ? TonoDeEtiqueta.gris : TonoDeEtiqueta.azul,
                  ),
                  Text(cantidadCon(r.cantidad, r.unidad), textAlign: TextAlign.right),
                  Text(importeEnPantalla(r.costoMenores * r.cantidad, d.moneda), textAlign: TextAlign.right),
                  if (aPersona) ...[
                    Text(r.seRegresa ? 'lo regresa' : 'se queda con él'),
                    Text(switch (r.cobroMenores) {
                      null || 0 => '—',
                      final c => [
                        importeEnPantalla(c, d.moneda),
                        if ((r.plazos ?? 1) > 1) 'en ${r.plazos} descuentos',
                        if (r.descuento case final x?) x.folio,
                      ].join(' · '),
                    }),
                    Text('${r.tiene}', textAlign: TextAlign.right, style: AppTypography.bodyStrong),
                  ],
                ],
            ],
          ),
          if (d.activos.isNotEmpty)
            Wrap(
              key: const Key('entrega-activos'),
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Activos en la misma entrega:', style: AppTypography.body.copyWith(color: colors.textMuted)),
                for (final a in d.activos)
                  widget.alAbrirActivo == null
                      ? Text('${a.folio} · ${a.nombre}', style: AppTypography.bodyStrong)
                      : InkWell(
                        key: Key('entrega-activo-${a.folio}'),
                        onTap: () => widget.alAbrirActivo!(a.id),
                        child: Text(
                          '${a.folio} · ${a.nombre}',
                          style: AppTypography.bodyStrong.copyWith(
                            color: colors.accentText,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _resguardo(DetalleDeEntrega d) {
    final r = d.resguardo;
    final puedeSubir = widget.permisos.crear && widget.guardia != null && !d.cancelada;

    Widget boton(String texto, String que, VoidCallback alPulsar, {Key? key}) => TextButton(
      key: key,
      onPressed: _ocupado == null ? alPulsar : null,
      child:
          _ocupado == que
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(texto),
    );

    Widget renglon(IconData icono, String arriba, String abajo, List<Widget> botones, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(icono, color: context.colors.textMuted),
          Expanded(child: ArribaYAbajo(arriba, abajo)),
          ...botones,
        ],
      ),
    );

    return TarjetaConIcono(
      key: const Key('entrega-resguardo'),
      icono: Icons.description_outlined,
      titulo: r == null ? 'Sin resguardo' : 'Resguardo ${r.folio}',
      subtitulo: 'El mismo resguardo de Activos, con el logotipo de tu empresa',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (r != null) ...[
            renglon(
              Icons.picture_as_pdf_outlined,
              'Para imprimir y firmar',
              'Sin precios: el precio aparece sólo si se cobra',
              [boton('Bajar', 'pdf', _bajarResguardo, key: const Key('entrega-bajar-resguardo'))],
              key: const Key('entrega-resguardo-pdf'),
            ),
            renglon(
              r.firmado ? Icons.verified_outlined : Icons.draw_outlined,
              r.firmado ? 'Firmado' : 'Falta el firmado',
              r.firmado ? 'queda en el expediente de la persona' : 'sube la foto o el escaneo',
              [
                if (puedeSubir)
                  boton(
                    r.firmado ? 'Sustituir' : 'Subir',
                    'firmado',
                    _subirFirmado,
                    key: const Key('entrega-subir-firmado'),
                  ),
              ],
              key: const Key('entrega-resguardo-firmado'),
            ),
          ] else
            Text(
              'Esta entrega salió sin resguardo.',
              style: AppTypography.body.copyWith(color: context.colors.textMuted),
            ),
          renglon(
            Icons.inventory_2_outlined,
            'Todo lo que tiene',
            'un resguardo con sus activos y sus artículos juntos',
            [boton('Bajar', 'todo', _bajarTodo, key: const Key('entrega-bajar-todo'))],
            key: const Key('entrega-todo-lo-que-tiene'),
          ),
        ],
      ),
    );
  }

  Widget _consumo(DetalleDeEntrega d) => TarjetaConIcono(
    key: const Key('entrega-consumo'),
    icono: d.aQuien == AQuien.evento ? Icons.celebration_outlined : Icons.apartment_outlined,
    titulo: d.aQuien == AQuien.evento ? 'Material del evento' : 'Consumo del servicio',
    child: Text(
      d.aQuien == AQuien.evento
          ? 'Lo que se entrega a un evento no regresa, no se cobra y no lleva resguardo: lo que vale aparece solo en los '
                'costos del evento. Si se cancela la entrega, ya no cuesta.'
          : 'Lo que se entrega a un servicio no regresa, no se cobra y no lleva resguardo: es parte de lo que cuesta atenderlo.',
      style: AppTypography.body.copyWith(color: context.colors.textMuted),
    ),
  );

  Widget _historialDe() {
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('entrega-historial'),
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
                      [
                        if (e.quien case final q?) q,
                        if (e.cuando case final c?) fechaYHora(c),
                        ...e.cambios,
                      ].join(' · '),
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                    if (e.motivo case final m?)
                      Text('Motivo: $m', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
          ],
        ),
      },
    );
  }
}

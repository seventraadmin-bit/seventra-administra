/// **UN ACTIVO** (9A, p9a-3): su ficha, dónde está, quién lo ha tenido, sus archivos y lo que le
/// ha pasado.
///
/// Cada botón, con su permiso: entregar y subir archivos piden `PermisoCompany.vehiculosOperar`; corregir,
/// `PermisoCompany.vehiculosModificar`; dar de baja y reactivar, `PermisoCompany.vehiculosArchivar`. Lo de vencimientos,
/// kilometraje y gastos llega en 9B.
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
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/dialogos_de_nomina.dart' show diaDePagoCorto;
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/activos_repositorio_http.dart';
import '../modelos/activo.dart';
import 'dialogos_de_activo.dart';
import 'piezas_de_activo.dart';

/// Lo que se puede subir: PDF o imagen.
const _extensiones = ['pdf', 'png', 'jpg', 'jpeg'];

class ActivoWebScreen extends StatefulWidget {
  const ActivoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.activoId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    this.alVerExpediente,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ActivosRepositorioHttp repositorio;
  final String empresaId;
  final String activoId;
  final PermisosDeActivos permisos;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Nulo si no puede ver Personal: el nombre, sin enlace.
  final ValueChanged<String>? alVerExpediente;
  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<ActivoWebScreen> createState() => _ActivoState();
}

class _ActivoState extends State<ActivoWebScreen> {
  DetalleDeActivo? _detalle;
  List<SucesoDeActivo>? _historial;
  Failure? _fallo;

  /// Lo que se está subiendo o bajando: `factura`, `foto`, `firmado`, `pdf`.
  String? _ocupado;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ActivoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.activoId != widget.activoId || antes.empresaId != widget.empresaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.activoId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.detalle(widget.empresaId, id);

    if (!mounted || id != widget.activoId) return;

    leido.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.id, d.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historial(widget.empresaId, id);

    if (!mounted || id != widget.activoId) return;

    final enOrden = leido.when(ok: (h) => [...h], failure: (_) => <SucesoDeActivo>[])
      ..sort((a, b) => (b.cuando ?? DateTime(0)).compareTo(a.cuando ?? DateTime(0)));
    setState(() => _historial = enOrden);
  }

  void _poner(DetalleDeActivo d) {
    setState(() {
      _detalle = d;
      _historial = null;
    });
    _leerHistorial(d.id);
  }

  DondeActivo? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  /// Abre un cuadro; si quedó, se pinta como quedó. **También si se salió** se vuelve a leer.
  Future<void> _acto(
    Future<DetalleDeActivo?> Function(DondeActivo donde, DetalleDeActivo d) abrir,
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

  void _entregar() => _acto((donde, d) => mostrarEntregarActivo(context, donde: donde, activo: d), 'Quedó entregado.');

  void _corregir() => _acto((donde, d) => mostrarCorregirActivo(context, donde: donde, activo: d), 'Quedó corregido.');

  void _darDeBaja() => _acto((donde, d) => mostrarBajaDeActivo(context, donde: donde, activo: d), 'Se dio de baja.');

  void _reactivar() => _acto((donde, d) => mostrarReactivarActivo(context, donde: donde, activo: d), 'Se reactivó.');

  // ---------------------------------------------------------------- archivos

  Future<void> _ocupadoEn<T>(String que, Future<Result<T>> Function() hacer, void Function(T) alTerminar) async {
    setState(() => _ocupado = que);

    final r = await hacer();

    if (!mounted) return;

    setState(() => _ocupado = null);
    r.when(ok: alTerminar, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)));
  }

  Future<void> _subir(String clase) async {
    final d = _detalle;
    final archivo = await widget.elegir(_extensiones);
    if (archivo == null || d == null || !mounted) return;

    await _ocupadoEn(
      clase,
      () => widget.repositorio.subir(widget.empresaId, d.id, clase: clase, archivo: archivo),
      (hecho) {
        _poner(hecho);
        RisegFeedback.showSuccess(context, clase == 'factura' ? 'Se subió la factura.' : 'Se subió la foto.');
      },
    );
  }

  Future<void> _ver(ArchivoDeActivo a) async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn(a.clase, () => widget.repositorio.bajarArchivo(widget.empresaId, d.id, a), widget.abrir);
  }

  Future<void> _resguardoEnPdf(ResguardoCorto r) =>
      _ocupadoEn('pdf', () => widget.repositorio.resguardoEnPdf(widget.empresaId, r), widget.abrir);

  Future<void> _subirFirmado(ResguardoCorto r) async {
    final archivo = await widget.elegir(_extensiones);
    if (archivo == null || !mounted) return;

    await _ocupadoEn('firmado', () => widget.repositorio.subirFirmado(widget.empresaId, r.id, archivo), (_) {
      RisegFeedback.showSuccess(context, 'Se subió el resguardo firmado.');
      _cargar();
    });
  }

  Future<void> _verFirmado(ResguardoCorto r) async {
    setState(() => _ocupado = 'firmado');

    final leido = await widget.repositorio.resguardo(widget.empresaId, r.id);

    if (!mounted) return;

    final firmado = leido.when(ok: (x) => x.firmado, failure: (_) => null);
    if (firmado == null) {
      setState(() => _ocupado = null);
      return RisegFeedback.showError(context, 'No se pudo leer el resguardo firmado.');
    }

    await _ocupadoEn('firmado', () => widget.repositorio.bajarFirmado(widget.empresaId, r.id, firmado), widget.abrir);
  }

  Future<void> _bienesACargo(Tenencia t) => _ocupadoEn(
    'pdf',
    () => widget.repositorio.bienesACargo(widget.empresaId, t.empleadoId!, int.tryParse(t.detalle?.replaceAll(RegExp(r'\D'), '') ?? '') ?? 0),
    widget.abrir,
  );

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
        title: 'No se pudo abrir el activo',
        message: f is ApiHttpFailure && f.statusCode == 404 ? 'Ya no está en esta empresa.' : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Activos', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeActivo d) {
    final izquierda = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [_ficha(d), _archivos(d)],
    );
    final derecha = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [_quienLoHaTenido(d), _historialDe()],
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('activo-volver'),
              onPressed: widget.alVolver,
              icon: const Icon(Icons.chevron_left, size: 18),
              label: const Text('Activos'),
            ),
          ),
          _portada(d),
          if (d.baja case final b?)
            CajaDeAviso(
              key: const Key('activo-de-baja'),
              mensaje: [
                'Se dio de baja el ${diaDePagoCorto(b.dia)} · ${b.motivo.nombre}',
                if (b.comprador case final c?) ' · a $c',
                if (b.venta case final v?)
                  ' · ${importeEnPantalla(v.importeMenores)} entraron como ${v.folio}${v.cancelada ? ' (cancelado)' : ''}'
                      '${v.cuenta == null ? '' : ' a ${v.cuenta}'}',
                if (b.nota case final n?) ' · $n',
                ' · ${b.quien}',
              ].join(),
            ),
          if (d.donde?.resguardo case final r? when !r.firmado)
            CajaDeAviso(
              key: const Key('activo-sin-firmar'),
              mensaje: 'El resguardo ${r.folio} está sin firmar. Imprímelo, que lo firme y sube la hoja firmada.',
            ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 980
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: [izquierda, derecha])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.md,
                    children: [Expanded(flex: 3, child: izquierda), Expanded(flex: 2, child: derecha)],
                  ),
          ),
          Text(
            'Quién lo ha tenido nunca se borra. Cada archivo nuevo sustituye al anterior, que se conserva. '
            'Si se da de baja por error, se reactiva con su motivo.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _portada(DetalleDeActivo d) {
    final p = widget.permisos;
    final puede = widget.guardia != null;
    final donde = d.donde;
    final debajo = [
      if ([d.marca, d.modelo].nonNulls.join(' ') case final m when m.isNotEmpty) m,
      if (d.placas case final x?) 'placas $x',
      if (d.serie case final x?) 'serie $x',
      if (d.talla case final x?) 'talla $x',
      if (d.compra case final c?) 'comprado el ${diaDePagoCorto(c)}',
    ].join(' · ');

    final vidrios = [
      Vidrio(
        'Dónde está',
        key: const Key('activo-donde'),
        valor: donde?.nombre ?? '—',
        nota: donde == null ? 'dado de baja' : '${donde.abajo} · desde ${diaDePagoCorto(donde.desde)}',
        grande: true,
      ),
      Vidrio(
        'Condición',
        key: const Key('activo-condicion'),
        valor: donde?.condicion?.nombre ?? '—',
        nota: donde?.loQueVa ?? 'sin nada más',
        grande: true,
      ),
      Vidrio(
        'Resguardo',
        key: const Key('activo-resguardo'),
        valor: donde?.resguardo?.folio ?? '—',
        nota: switch (donde?.resguardo) {
          null => donde?.esPersona ?? false ? 'se entregó sin resguardo' : 'sólo a una persona',
          final r => r.firmado ? 'firmado' : 'sin firmar',
        },
        grande: true,
      ),
      Vidrio(
        'Costo',
        key: const Key('activo-costo'),
        valor: d.costoMenores == null ? '—' : importeEnPantalla(d.costoMenores),
        nota: d.proveedor == null ? 'sin proveedor' : 'de ${d.proveedor}',
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('activo-portada'),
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
                    RotuloClaro('${d.folio} · ${d.tipo.nombre}'),
                    Row(
                      spacing: AppSpacing.sm,
                      children: [
                        IconoClaro(iconoDeFamilia(d.tipo.familia)),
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
                switch ((donde, d.baja)) {
                  (_, final b?) => b.motivo.nombre,
                  (Tenencia(donde: DondeEsta.persona || DondeEsta.servicio), _) => 'Con alguien',
                  (Tenencia(donde: DondeEsta.sucursal), _) => 'En bodega',
                  _ => 'Fuera',
                },
                key: const Key('activo-estado'),
                icono: d.estaDeBaja ? Icons.archive_outlined : Icons.check_circle_outline,
                buena: !d.estaDeBaja,
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              if (donde case final t?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.sm,
                  children: [
                    if (t.empleadoId case final id?) InicialesRedondas(id: id, nombre: t.nombre, lado: 36),
                    Text.rich(
                      TextSpan(
                        style: AppTypography.body.copyWith(color: AppColors.sobreAzulTexto),
                        children: [
                          TextSpan(text: t.esPersona ? 'Lo trae ' : 'Está en '),
                          TextSpan(
                            text: t.nombre,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: ' · desde ${diaDePagoCorto(t.desde)}'),
                        ],
                      ),
                    ),
                    if ((t.empleadoId, widget.alVerExpediente) case (final id?, final ver?))
                      InkWell(
                        key: const Key('activo-expediente'),
                        onTap: () => ver(id),
                        child: Text(
                          'ver su expediente',
                          style: AppTypography.body.copyWith(
                            color: Colors.white,
                            decoration: TextDecoration.underline,
                            decorationColor: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              if (puede)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (!d.estaDeBaja && p.operar)
                      BotonDePortada(
                        key: const Key('activo-entregar'),
                        texto: 'Cambiar quién lo tiene',
                        icono: Icons.swap_horiz,
                        contorno: true,
                        alPulsar: _entregar,
                      ),
                    if (!d.estaDeBaja && p.modificar)
                      BotonDePortada(
                        key: const Key('activo-corregir'),
                        texto: 'Corregir',
                        icono: Icons.edit_outlined,
                        contorno: true,
                        alPulsar: _corregir,
                      ),
                    if (!d.estaDeBaja && p.archivar)
                      BotonDePortada(
                        key: const Key('activo-dar-de-baja'),
                        texto: 'Dar de baja',
                        icono: Icons.archive_outlined,
                        contorno: true,
                        alPulsar: _darDeBaja,
                      ),
                    if (d.estaDeBaja && p.archivar)
                      BotonDePortada(
                        key: const Key('activo-reactivar'),
                        texto: 'Reactivar',
                        icono: Icons.unarchive_outlined,
                        contorno: true,
                        alPulsar: _reactivar,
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

  Widget _renglon(String titulo, String valor) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 170,
          child: Text(titulo, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
        ),
        Expanded(child: Text(valor, style: AppTypography.body)),
      ],
    ),
  );

  Widget _ficha(DetalleDeActivo d) => TarjetaConIcono(
    key: const Key('activo-ficha'),
    icono: Icons.badge_outlined,
    titulo: 'Ficha',
    subtitulo: 'Dado de alta por ${d.quienLoDioDeAlta}${d.alta == null ? '' : ' el ${fechaCorta(d.alta!)}'}',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _renglon('Tipo', d.tipo.nombre),
        if (d.marca case final x?) _renglon('Marca', x),
        if (d.modelo case final x?) _renglon('Modelo', x),
        if (d.serie case final x?) _renglon('Serie', x),
        if (d.placas case final x?) _renglon('Placas', x),
        if (d.talla case final x?) _renglon('Talla', x),
        for (final c in d.tipo.campos)
          if (d.valoresPropios[c.id] case final v?) _renglon(c.etiqueta, v),
        if (d.costoMenores case final c?) _renglon('Costo', importeEnPantalla(c)),
        if (d.compra case final c?) _renglon('Se compró el', diaDePagoCorto(c)),
        if (d.proveedor case final x?) _renglon('Proveedor', x),
        if (d.notas case final x?) _renglon('Notas', x),
      ],
    ),
  );

  Widget _archivos(DetalleDeActivo d) {
    final puedeSubir = widget.permisos.operar && widget.guardia != null && !d.estaDeBaja;
    final resguardo = d.donde?.resguardo;

    Widget renglon({
      required Key key,
      required IconData icono,
      required String titulo,
      required String detalle,
      required List<Widget> acciones,
    }) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(icono, color: context.colors.textMuted),
          Expanded(child: ArribaYAbajo(titulo, detalle)),
          ...acciones,
        ],
      ),
    );

    Widget boton(String texto, String que, VoidCallback alPulsar, {Key? key}) => TextButton(
      key: key,
      onPressed: _ocupado == null ? alPulsar : null,
      child: _ocupado == que
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(texto),
    );

    List<Widget> deUnArchivo(String clase, String nombre) {
      final a = d.vigenteDe(clase);

      return [
        renglon(
          key: Key('activo-archivo-$clase'),
          icono: clase == 'foto' ? Icons.photo_outlined : Icons.receipt_long_outlined,
          titulo: nombre,
          detalle: switch (a) {
            null => 'Todavía no se sube',
            final x => [x.nombre, x.quien, if (x.cuando case final c?) fechaCorta(c)].join(' · '),
          },
          acciones: [
            if (a != null) boton('Ver', clase, () => _ver(a), key: Key('activo-ver-$clase')),
            if (puedeSubir)
              boton(a == null ? 'Subir' : 'Sustituir', clase, () => _subir(clase), key: Key('activo-subir-$clase')),
          ],
        ),
      ];
    }

    return TarjetaConIcono(
      key: const Key('activo-archivos'),
      icono: Icons.folder_outlined,
      titulo: 'Archivos',
      subtitulo: 'PDF o imagen. Uno nuevo sustituye al anterior, que se conserva',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (resguardo case final r?)
            renglon(
              key: const Key('activo-archivo-resguardo'),
              icono: r.firmado ? Icons.verified_outlined : Icons.draw_outlined,
              titulo: 'Resguardo ${r.folio}',
              detalle: r.firmado ? 'Firmado' : 'Sin firmar: imprímelo y sube la hoja firmada',
              acciones: [
                boton('PDF', 'pdf', () => _resguardoEnPdf(r), key: const Key('activo-resguardo-pdf')),
                if (r.firmado) boton('Ver firmado', 'firmado', () => _verFirmado(r), key: const Key('activo-ver-firmado')),
                if (puedeSubir)
                  boton(
                    r.firmado ? 'Sustituir firmado' : 'Subir firmado',
                    'firmado',
                    () => _subirFirmado(r),
                    key: const Key('activo-subir-firmado'),
                  ),
              ],
            ),
          ...deUnArchivo('factura', 'Factura'),
          ...deUnArchivo('foto', 'Foto'),
          if (d.donde case final t? when t.esPersona && t.empleadoId != null)
            renglon(
              key: const Key('activo-bienes-a-cargo'),
              icono: Icons.inventory_outlined,
              titulo: 'Todo lo que tiene a cargo ${t.nombre.split(' ').first}',
              detalle: 'Una hoja con todos sus bienes, para revisarla y firmarla',
              acciones: [boton('PDF', 'pdf', () => _bienesACargo(t))],
            ),
        ],
      ),
    );
  }

  Widget _quienLoHaTenido(DetalleDeActivo d) {
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('activo-quien'),
      icono: Icons.people_outline,
      titulo: 'Quién lo ha tenido',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in d.tenencias.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: AppSpacing.xs,
                    children: [
                      Icon(iconoDeDonde(t.donde), size: 16, color: colors.textMuted),
                      Expanded(child: Text(t.nombre, style: AppTypography.bodyStrong)),
                      if (t.hasta == null && !d.estaDeBaja) const Etiqueta('Hoy'),
                    ],
                  ),
                  Text(
                    [
                      if (t.detalle case final x?) x,
                      t.hasta == null ? 'desde ${diaDePagoCorto(t.desde)}' : '${diaDePagoCorto(t.desde)} a ${fechaCorta(t.hasta!)}',
                      if (t.condicion case final c?) 'condición ${c.nombre.toLowerCase()}',
                      if (t.loQueVa case final x?) 'con $x',
                      if (t.resguardo case final r?) 'resguardo ${r.folio} ${r.firmado ? 'firmado' : 'sin firmar'}',
                      if (t.entrego case final x?) 'entregó $x',
                    ].join(' · '),
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _historialDe() {
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('activo-historial'),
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

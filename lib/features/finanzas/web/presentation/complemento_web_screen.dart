import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/complementos_repositorio_http.dart';
import '../modelos/complemento.dart';
import '../modelos/emision.dart';
import 'archivos_e_historial.dart';
import 'complementos_web_screen.dart';
import 'dialogos_de_complemento.dart';
import 'piezas_de_documento.dart';

/// **UN COMPLEMENTO DE PAGO** (f6-3): qué facturas cubre, sus archivos y qué le ha pasado.
class ComplementoWebScreen extends StatefulWidget {
  const ComplementoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.complementoId,
    required this.puedeRegistrar,
    required this.puedeCorregir,
    required this.puedeCancelar,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirPago,
    required this.alAbrirCuenta,
    required this.alAbrirComplemento,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ComplementosRepositorioHttp repositorio;
  final String empresaId;
  final String complementoId;

  /// Los de Pagos: ninguno trae a otro.
  final bool puedeRegistrar;
  final bool puedeCorregir;
  final bool puedeCancelar;

  final GuardiaDeSalida guardia;
  final VoidCallback alVolver;

  /// «CP-231», para el rastro.
  final void Function(String id, String nombre) alConocerElNombre;

  final ValueChanged<String> alAbrirPago;
  final ValueChanged<String> alAbrirCuenta;

  /// El que lo sustituye.
  final ValueChanged<String> alAbrirComplemento;

  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<ComplementoWebScreen> createState() => _ComplementoWebScreenState();
}

class _ComplementoWebScreenState extends State<ComplementoWebScreen> {
  DetalleDeComplemento? _detalle;
  Failure? _fallo;
  bool _trabajando = false;
  bool _conReemplazados = false;

  /// Subir un archivo no cambia la versión, y sí el historial.
  int _vuelta = 0;

  DondeSeComplementa get _donde => (
    repositorio: widget.repositorio,
    empresaId: widget.empresaId,
    guardia: widget.guardia,
  );

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ComplementoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.complementoId != widget.complementoId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.complementoId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.ver(
      empresaId: widget.empresaId,
      complementoId: id,
    );

    if (!mounted || id != widget.complementoId) return;

    leido.when(ok: _poner, failure: (f) => setState(() => _fallo = f));
  }

  void _poner(DetalleDeComplemento d) {
    setState(() {
      _detalle = d;
      _vuelta++;
    });
    // TAMBIÉN TRAS CORREGIRLO: la serie y el folio son su nombre.
    widget.alConocerElNombre(d.complemento.id, d.complemento.nombre);
  }

  /// Nulo es que se salió sin guardar. **También entonces se vuelve a leer**: pudo rechazarse
  /// porque alguien más lo movió.
  Future<void> _trasElCuadro(DetalleDeComplemento? como, String hecho) async {
    if (!mounted) return;
    if (como == null) return _cargar();

    _poner(como);
    RisegFeedback.showSuccess(context, hecho);
  }

  Future<void> _corregir() async => _trasElCuadro(
    await mostrarCorregirComplemento(
      context,
      donde: _donde,
      complemento: _detalle!.complemento,
    ),
    'El complemento quedó corregido.',
  );

  Future<void> _cancelar() async {
    final k = _detalle!.complemento;

    await _trasElCuadro(
      await mostrarCancelarComplemento(context, donde: _donde, complemento: k),
      '${k.nombre} se canceló. ${k.folioDelPago} volvió a Pendientes.',
    );
  }

  Future<void> _subir(ClaseDeArchivo clase, ArchivoDelDocumento? reemplaza) async {
    final archivo = await widget.elegir(clase.extensiones);

    if (archivo == null || !mounted) return;

    String? motivo;

    if (reemplaza != null) {
      motivo = await mostrarDialogoMotivo(
        context,
        titulo: '¿Reemplazar el ${clase.codigo.toUpperCase()}?',
        advertencia: 'Entra ${archivo.nombre}. El anterior se conserva y se puede abrir.',
        etiquetaMotivo: '¿Por qué?',
        confirmarLabel: 'Reemplazar',
        cancelarLabel: 'Volver',
        errorMotivoRequerido: 'Escribe por qué.',
      );

      if (motivo == null || !mounted) return;
    }

    setState(() => _trabajando = true);

    final subido = await widget.repositorio.subirArchivo(
      empresaId: widget.empresaId,
      complementoId: widget.complementoId,
      clase: clase,
      archivo: archivo,
      reemplaza: reemplaza?.id,
      motivo: motivo,
    );

    if (!mounted) return;

    setState(() => _trabajando = false);
    subido.when(
      ok: (d) {
        _poner(d);
        RisegFeedback.showSuccess(context, 'Se guardó ${archivo.nombre}.');
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _abrir(ArchivoDelDocumento archivo) async {
    setState(() => _trabajando = true);

    final bajado = await widget.repositorio.bajarArchivo(
      empresaId: widget.empresaId,
      complementoId: widget.complementoId,
      archivo: archivo,
    );

    if (!mounted) return;

    setState(() => _trabajando = false);
    bajado.when(
      ok: widget.abrir,
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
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
        title: 'No se pudo abrir el complemento',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Ya no está en esta empresa.'
            : MensajesHumanos.deMutacion(f),
        primaryAction: RisegButton(
          label: 'Volver a Complementos',
          onPressed: widget.alVolver,
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeComplemento d) {
    final k = d.complemento;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.alVolver,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Complementos'),
            ),
          ),
          _franja(k),
          EnDosColumnas(
            principal: [
              _datos(k),
              _archivos(d),
              HistorialDeLoQuePaso(
                key: const Key('complemento-historial'),
                titulo: 'Qué ha pasado con este complemento',
                leer: () => widget.repositorio.historial(
                  empresaId: widget.empresaId,
                  complementoId: k.id,
                ),
                vuelta: (k.id, k.version, _vuelta),
              ),
            ],
            resumen: [_facturas(d)],
          ),
        ],
      ),
    );
  }

  Widget _franja(Complemento k) {
    final (titulo, detalle) = switch (k.cancelacion) {
      final x? => (
        'Este complemento se canceló el ${fechaCorta(x.cuando)}',
        [x.motivo, loQueLeSigue(k)].nonNulls.join(' · '),
      ),
      null => (
        'Complemento ${k.nombre} · ${importeEnPantalla(k.importeMenores, k.moneda)}',
        '${k.cliente} · timbrado el ${fechaDeNegocioCorta(k.timbrado)}',
      ),
    };

    return FranjaAzul(
      key: const Key('complemento-franja'),
      titulo: titulo,
      detalle: detalle,
      llaveDelBoton: const Key('complemento-ver-el-nuevo'),
      boton: switch (k.loSustituye) {
        final s? => 'Ver ${s.nombre}',
        null => null,
      },
      alPulsar: switch (k.loSustituye) {
        final s? => () => widget.alAbrirComplemento(s.id),
        null => null,
      },
    );
  }

  Widget _datos(Complemento k) => TarjetaDeDatos(
    titulo: k.cliente,
    insignia: InsigniaDeComplemento(k),
    llaveDelMenu: const Key('complemento-mas'),
    acciones: [
      if (widget.puedeCorregir && !k.cancelado)
        RisegMenuAction(
          key: const Key('complemento-corregir'),
          label: 'Corregir el complemento',
          icon: Icons.edit_outlined,
          onTap: _corregir,
        ),
      if (widget.puedeCancelar && !k.cancelado)
        RisegMenuAction(
          key: const Key('complemento-cancelar'),
          label: 'Cancelar el complemento',
          icon: Icons.cancel_outlined,
          destructive: true,
          onTap: _cancelar,
        ),
    ],
    renglones: [
      if (k.cancelado)
        (
          'Complemento',
          TarjetaDeDatos.fuerte(
            '${k.nombre} · ${importeEnPantalla(k.importeMenores, k.moneda)} · '
            '${fechaDeNegocioCorta(k.timbrado)}',
          ),
        ),
      (
        'Folio fiscal',
        SelectableText(
          k.folioFiscal,
          textAlign: TextAlign.right,
          style: AppTypography.bodyStrong,
        ),
      ),
      (
        'Pago',
        TextButton(
          key: const Key('complemento-abrir-pago'),
          onPressed: () => widget.alAbrirPago(k.pagoId),
          child: Text(k.folioDelPago),
        ),
      ),
      (
        'Se recibió',
        TarjetaDeDatos.fuerte('${fechaDeNegocioCorta(k.recibido)} · ${k.forma.nombre}'),
      ),
      if (k.observaciones case final o?)
        ('Observaciones', Text(o, textAlign: TextAlign.right, style: AppTypography.body)),
    ],
  );

  Widget _archivos(DetalleDeComplemento d) {
    final reemplazados = [for (final a in d.archivos) if (!a.vigente) a];

    RenglonDeArchivo hueco(ClaseDeArchivo clase) {
      final suyo = d.archivos.where((a) => a.vigente && a.clase == clase).firstOrNull;
      final puede =
          !d.complemento.cancelado &&
          (suyo == null ? widget.puedeRegistrar : widget.puedeCorregir);

      return RenglonDeArchivo(
        clase: clase,
        titulo: 'Complemento en ${clase.codigo.toUpperCase()}',
        archivo: suyo,
        trabajando: _trabajando,
        alAbrir: _abrir,
        alSubir: puede ? () => _subir(clase, suyo) : null,
      );
    }

    return RisegTarjeta(
      key: const Key('complemento-archivos'),
      titulo: 'Archivos',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          hueco(ClaseDeArchivo.xml),
          const Divider(height: AppSpacing.lg),
          hueco(ClaseDeArchivo.pdf),
          if (reemplazados.isNotEmpty) ...[
            const Divider(height: AppSpacing.lg),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('complemento-reemplazados'),
                onPressed: () => setState(() => _conReemplazados = !_conReemplazados),
                child: Text(
                  _conReemplazados
                      ? 'Ocultar los reemplazados'
                      : 'Ver los reemplazados (${reemplazados.length})',
                ),
              ),
            ),
            if (_conReemplazados)
              for (final a in reemplazados)
                RenglonDeArchivo(
                  clase: a.clase,
                  titulo: 'Reemplazado · lo subió ${a.quien}',
                  archivo: a,
                  trabajando: _trabajando,
                  alAbrir: _abrir,
                  alSubir: null,
                ),
          ],
        ],
      ),
    );
  }

  Widget _facturas(DetalleDeComplemento d) {
    final colors = context.colors;
    final moneda = d.complemento.moneda;

    return RisegTarjeta(
      key: const Key('complemento-facturas'),
      titulo: d.complemento.cancelado ? 'Facturas que cubría' : 'Facturas que cubre',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final f in d.facturas) ...[
            InkWell(
              key: Key('complemento-factura-${f.cuentaId}'),
              onTap: () => widget.alAbrirCuenta(f.cuentaId),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  spacing: AppSpacing.sm,
                  children: [
                    Expanded(
                      child: DosRenglones(
                        f.folio,
                        f.servicios,
                        estilo: AppTypography.bodyStrong,
                        colorDeArriba: colors.accentText,
                      ),
                    ),
                    Text(
                      importeEnPantalla(f.menores, moneda),
                      style: AppTypography.bodyStrong.copyWith(
                        fontFeatures: AppTypography.dataFeatures,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
          ],
          const SizedBox(height: AppSpacing.xs),
          RenglonDeCuenta(
            'Total',
            importeEnPantalla(d.facturas.fold<int>(0, (suma, f) => suma + f.menores), moneda),
            total: true,
          ),
        ],
      ),
    );
  }
}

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
import '../datos/complementos_repositorio_http.dart';
import '../datos/pagos_repositorio_http.dart';
import '../modelos/complemento.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/pago.dart';
import 'archivos_e_historial.dart';
import 'cuenta_por_cobrar_web_screen.dart';
import 'dialogos_de_complemento.dart';
import 'dialogos_de_pago.dart';
import 'pagos_web_screen.dart';
import 'piezas_de_documento.dart';

/// **UN PAGO** (f5-3): cuánto entró, qué cuentas cubrió y qué le ha pasado.
class PagoWebScreen extends StatefulWidget {
  const PagoWebScreen({
    required this.repositorio,
    required this.complementos,
    required this.empresaId,
    required this.pagoId,
    required this.puedeRegistrar,
    required this.puedeCorregir,
    required this.puedeQuitar,
    required this.puedeCancelar,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirCuenta,
    required this.alAbrirComplemento,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final PagosRepositorioHttp repositorio;
  final ComplementosRepositorioHttp complementos;
  final String empresaId;
  final String pagoId;

  /// Cuatro permisos distintos: ninguno trae a otro.
  final bool puedeRegistrar;
  final bool puedeCorregir;
  final bool puedeQuitar;
  final bool puedeCancelar;

  final GuardiaDeSalida guardia;
  final VoidCallback alVolver;

  /// Su folio, para el rastro.
  final void Function(String id, String nombre) alConocerElNombre;

  final ValueChanged<String> alAbrirCuenta;
  final ValueChanged<String> alAbrirComplemento;
  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<PagoWebScreen> createState() => _PagoWebScreenState();
}

class _PagoWebScreenState extends State<PagoWebScreen> {
  DetalleDePago? _detalle;
  Failure? _fallo;
  bool _trabajando = false;

  /// Subir un comprobante no cambia la versión, y sí el historial.
  int _vuelta = 0;

  DondeSePaga get _donde => (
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
  void didUpdateWidget(PagoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.pagoId != widget.pagoId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.pagoId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.ver(empresaId: widget.empresaId, pagoId: id);

    if (!mounted || id != widget.pagoId) return;

    leido.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.pago.id, d.pago.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  void _poner(DetalleDePago d) => setState(() {
    _detalle = d;
    _vuelta++;
  });

  /// Nulo es que se salió sin guardar. **También entonces se vuelve a leer**: pudo rechazarse
  /// porque alguien más lo movió.
  Future<void> _trasElCuadro(DetalleDePago? como, String hecho) async {
    if (!mounted) return;
    if (como == null) return _cargar();

    _poner(como);
    RisegFeedback.showSuccess(context, hecho);
  }

  Future<void> _aplicar() async {
    final p = _detalle!.pago;

    await _trasElCuadro(
      await mostrarAplicarLoQueSobra(
        context,
        donde: _donde,
        dinero: p.loQueSobra,
        cliente: (id: p.clienteId, nombre: p.cliente),
      ),
      'El dinero quedó aplicado.',
    );
  }

  Future<void> _corregir() async {
    final guardado = await mostrarCorregirPago(context, donde: _donde, detalle: _detalle!);

    await _trasElCuadro(guardado?.detalle, 'El pago quedó corregido.');
  }

  Future<void> _cancelar() async => _trasElCuadro(
    await mostrarCancelarPago(context, donde: _donde, detalle: _detalle!),
    'El pago se canceló. Quedó en la pestaña Cancelados.',
  );

  Future<void> _registrarComplemento() async {
    final guardado = await mostrarRegistrarComplemento(
      context,
      donde: (
        repositorio: widget.complementos,
        empresaId: widget.empresaId,
        guardia: widget.guardia,
      ),
      pago: PagoPorComplementar.dePago(_detalle!.pago),
      elegir: widget.elegir,
    );

    if (!mounted) return;

    if (guardado?.aviso case final a?) {
      RisegFeedback.showError(context, a);
    } else if (guardado != null) {
      RisegFeedback.showSuccess(
        context,
        '${guardado.detalle.complemento.nombre} quedó registrado. Este pago ya está bloqueado.',
      );
    }
    await _cargar();
  }

  Future<void> _quitar(AplicacionDePago a) async {
    final p = _detalle!.pago;
    final importe = importeEnPantalla(a.menores, p.moneda);
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: '¿Quitar este pago de ${a.cuenta.folio}?',
      advertencia:
          '${a.cuenta.folio} vuelve a deber '
          '${importeEnPantalla(a.cuenta.saldoMenores + a.menores, p.moneda)}. Los $importe '
          'quedan sin aplicar en el pago.',
      etiquetaMotivo: '¿Por qué?',
      confirmarLabel: 'Quitar',
      cancelarLabel: 'Volver',
      errorMotivoRequerido: 'Escribe por qué.',
    );

    if (motivo == null || !mounted) return;

    await _mandar(
      () => widget.repositorio.quitar(
        empresaId: widget.empresaId,
        pago: p,
        aplicacion: a,
        motivo: motivo,
      ),
      '$importe quedaron sin aplicar.',
    );
  }

  Future<void> _subirComprobante(String? reemplaza) async {
    final archivo = await widget.elegir(extensionesDelComprobante);

    if (archivo == null || !mounted) return;

    await _mandar(
      () => widget.repositorio.subirComprobante(
        empresaId: widget.empresaId,
        pagoId: widget.pagoId,
        archivo: archivo,
        reemplaza: reemplaza,
      ),
      'Se guardó ${archivo.nombre}.',
    );
  }

  Future<void> _mandar(Future<Result<DetalleDePago>> Function() acto, String hecho) async {
    setState(() => _trabajando = true);

    final resultado = await acto();

    if (!mounted) return;

    setState(() => _trabajando = false);
    resultado.when(
      ok: (d) {
        _poner(d);
        RisegFeedback.showSuccess(context, hecho);
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _abrirComprobante(ComprobanteDePago c) async {
    setState(() => _trabajando = true);

    final bajado = await widget.repositorio.bajarComprobante(
      empresaId: widget.empresaId,
      pagoId: widget.pagoId,
      comprobante: c,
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
        title: 'No se pudo abrir el pago',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Ya no está en esta empresa.'
            : MensajesHumanos.deMutacion(f),
        primaryAction: RisegButton(label: 'Volver a Pagos', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDePago d) {
    final p = d.pago;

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
              label: const Text('Pagos'),
            ),
          ),
          _franja(d),
          EnDosColumnas(
            principal: [
              if (p.bloqueado || p.complemento.falta) _complemento(p),
              _datos(d),
              if (!p.cancelado) _cuentas(d),
              HistorialDeLoQuePaso(
                key: const Key('pago-historial'),
                titulo: 'Qué ha pasado con este pago',
                leer: () => widget.repositorio.historial(
                  empresaId: widget.empresaId,
                  pagoId: p.id,
                ),
                vuelta: (p.id, p.version, _vuelta),
              ),
            ],
            resumen: [
              RecuadroDeCuentas(
                key: const Key('pago-el-dinero'),
                titulo: 'El dinero',
                renglones: [
                  (
                    p.cancelado ? 'Se había recibido' : 'Recibido',
                    importeEnPantalla(p.importeMenores, p.moneda),
                  ),
                  ('Aplicado', importeEnPantalla(p.aplicadoMenores, p.moneda)),
                ],
                total: (
                  'Falta aplicar',
                  p.cancelado ? '—' : importeEnPantalla(p.sinAplicarMenores, p.moneda),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _franja(DetalleDePago d) {
    final p = d.pago;
    final cuantas = switch (d.aplicaciones.length) {
      0 => 'todavía no cubre ninguna cuenta',
      1 => 'cubre 1 cuenta',
      final n => 'repartido en $n cuentas',
    };
    final (titulo, detalle) = switch (p.cancelacion) {
      final x? => ('Este pago se canceló el ${fechaCorta(x.cuando)}', x.motivo),
      null => (
        'Recibiste ${importeEnPantalla(p.importeMenores, p.moneda)} · '
            '${fechaDeNegocioCorta(p.recibido)}',
        [
          p.cliente,
          cuantas,
          if (p.sinAplicarMenores > 0)
            'faltan ${importeEnPantalla(p.sinAplicarMenores, p.moneda)} por aplicar',
        ].join(' · '),
      ),
    };

    return FranjaAzul(
      key: const Key('pago-franja'),
      titulo: titulo,
      detalle: detalle,
      llaveDelBoton: const Key('pago-aplicar'),
      boton: 'Aplicar lo que falta',
      alPulsar: p.sinAplicarMenores > 0 && widget.puedeRegistrar && !p.bloqueado
          ? _aplicar
          : null,
    );
  }

  /// Su complemento (f6-4), o que todavía le falta.
  Widget _complemento(Pago p) {
    final vigente = p.complemento.vigente;

    return RisegTarjeta(
      key: const Key('pago-complemento'),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Complemento de pago', style: AppTypography.heading3),
              vigente == null
                  ? const RisegStatusBadge(label: 'Pendiente', tone: RisegStatusTone.warning)
                  : const RisegStatusBadge(label: 'Registrado', tone: RisegStatusTone.success),
            ],
          ),
          Row(
            spacing: AppSpacing.xs,
            children: [
              if (vigente != null)
                TextButton(
                  key: const Key('pago-abrir-complemento'),
                  onPressed: () => widget.alAbrirComplemento(vigente.id),
                  child: Text(vigente.nombre),
                ),
              Expanded(
                child: Text(
                  vigente == null
                      ? 'Paga facturas en parcialidades o diferidas (PPD): necesita su complemento.'
                      : 'timbrado el ${fechaDeNegocioCorta(vigente.timbrado)}',
                  style: AppTypography.body,
                ),
              ),
              Text(
                importeEnPantalla(vigente?.menores ?? p.complemento.menores, p.moneda),
                style: AppTypography.bodyStrong.copyWith(
                  fontFeatures: AppTypography.dataFeatures,
                ),
              ),
            ],
          ),
          if (vigente != null)
            const CajaDeAviso(
              tono: TonoDeAviso.info,
              mensaje:
                  'Este pago está bloqueado: no cambia su importe, fecha, forma ni reparto, y no '
                  'se puede cancelar. Si hay un error, primero cancela el complemento.',
            )
          else if (widget.puedeRegistrar)
            Align(
              alignment: Alignment.centerRight,
              child: RisegButton(
                key: const Key('pago-registrar-complemento'),
                label: 'Registrar complemento',
                variant: RisegButtonVariant.secondary,
                onPressed: _registrarComplemento,
              ),
            ),
        ],
      ),
    );
  }

  Widget _datos(DetalleDePago d) {
    final p = d.pago;
    final vigente = d.comprobantes.where((c) => c.vigente).firstOrNull;
    final puedeSubir =
        !p.cancelado && (vigente == null ? widget.puedeRegistrar : widget.puedeCorregir);

    return TarjetaDeDatos(
      titulo: p.cliente,
      insignia: InsigniaDePago(p.estado),
      llaveDelMenu: const Key('pago-mas'),
      acciones: [
        if (widget.puedeCorregir && !p.cancelado)
          RisegMenuAction(
            key: const Key('pago-corregir'),
            label: 'Corregir el pago',
            icon: Icons.edit_outlined,
            onTap: _corregir,
          ),
        if (widget.puedeCancelar && !p.cancelado && !p.bloqueado)
          RisegMenuAction(
            key: const Key('pago-cancelar'),
            label: 'Cancelar el pago',
            icon: Icons.cancel_outlined,
            destructive: true,
            onTap: _cancelar,
          ),
      ],
      renglones: [
        if (p.cancelado)
          (
            'Se había recibido',
            TarjetaDeDatos.fuerte(
              '${importeEnPantalla(p.importeMenores, p.moneda)} · '
              '${fechaDeNegocioCorta(p.recibido)}',
            ),
          ),
        (
          'Cómo pagó',
          TarjetaDeDatos.fuerte(
            [p.forma.nombre, if (p.referencia case final r?) 'ref. $r'].join(' · '),
          ),
        ),
        ('Entró a', TarjetaDeDatos.fuerte(p.entroA?.etiqueta ?? 'Ninguna cuenta bancaria')),
        (
          'Ingreso',
          TarjetaDeDatos.fuerte(
            '${p.folioDelIngreso} · ${p.cancelado ? 'se canceló con el pago' : 'se creó solo'}',
          ),
        ),
        (
          'Comprobante',
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (vigente == null)
                Text(
                  'Sin comprobante',
                  style: AppTypography.body.copyWith(color: context.colors.textMuted),
                )
              else
                _abrir(vigente, 'Abrir'),
              if (puedeSubir)
                TextButton(
                  key: const Key('pago-subir-comprobante'),
                  onPressed: _trabajando ? null : () => _subirComprobante(vigente?.id),
                  child: Text(vigente == null ? 'Agregar' : 'Reemplazar'),
                ),
            ],
          ),
        ),
        for (final c in d.comprobantes.where((c) => !c.vigente))
          ('Comprobante reemplazado', _abrir(c, c.nombre)),
        if (p.observaciones case final o?)
          ('Observaciones', Text(o, textAlign: TextAlign.right, style: AppTypography.body)),
      ],
    );
  }

  Widget _abrir(ComprobanteDePago c, String texto) => Tooltip(
    message: c.nombre,
    child: TextButton(
      key: Key('pago-comprobante-${c.id}'),
      onPressed: _trabajando ? null : () => _abrirComprobante(c),
      child: Text(texto),
    ),
  );

  Widget _cuentas(DetalleDePago d) {
    final colors = context.colors;
    final moneda = d.pago.moneda;

    return RisegTarjeta(
      key: const Key('pago-cuentas'),
      titulo: 'Qué cuentas pagó',
      hijo: d.aplicaciones.isEmpty
          ? Text(
              'Ninguna todavía. El dinero se queda aquí hasta que lo apliques a una factura o un '
              'recibo de ${d.pago.cliente}.',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            )
          : RisegTableBase<AplicacionDePago>(
              rows: d.aplicaciones,
              hoverColor: colors.accentSoftBg,
              onRowTap: (a) => widget.alAbrirCuenta(a.cuenta.id),
              actionsWidth: 100,
              rowActionsBuilder: widget.puedeQuitar && !d.pago.bloqueado
                  ? (a) => TextButton(
                      key: Key('pago-quitar-${a.id}'),
                      onPressed: _trabajando ? null : () => _quitar(a),
                      child: const Text('Quitar'),
                    )
                  : null,
              columns: [
                RisegColumn(
                  label: 'CUENTA',
                  cellBuilder: (a) => DosRenglones(
                    a.cuenta.folio,
                    a.cuenta.nombresDeServicios,
                    estilo: AppTypography.bodyStrong,
                    colorDeArriba: colors.accentText,
                  ),
                ),
                RisegColumn(
                  label: 'SE LE APLICÓ',
                  width: 140,
                  alignment: TextAlign.right,
                  cellBuilder: (a) => Text(
                    importeEnPantalla(a.menores, moneda),
                    textAlign: TextAlign.right,
                    style: AppTypography.bodyStrong.copyWith(
                      fontFeatures: AppTypography.dataFeatures,
                    ),
                  ),
                ),
                RisegColumn(
                  label: 'CÓMO QUEDÓ',
                  width: 190,
                  cellBuilder: (a) => a.cuenta.estado == EstadoDeCuenta.pagada
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: InsigniaDeCuenta(a.cuenta),
                        )
                      : Text(
                          'Faltan ${importeEnPantalla(a.cuenta.saldoMenores, moneda)}',
                          style: AppTypography.body,
                        ),
                ),
              ],
            ),
    );
  }
}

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
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/finanzas.dart';
import '../modelos/pago.dart';
import 'archivos_e_historial.dart';
import 'deudas_web_screen.dart' show PermisosDeDeudas;
import 'dialogos_de_movimiento.dart';
import 'dialogos_de_pago.dart' show extensionesDelComprobante;
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// Los tres actos de un ingreso o de un egreso, **cada uno con su permiso**.
typedef PermisosDeMovimiento = ({bool registrar, bool corregir, bool cancelar});

/// **UN INGRESO o UN EGRESO** (Finanzas 1): sus datos, su comprobante y qué le ha pasado.
///
/// El que nació de un pago sólo se consulta: se corrige y se cancela desde ese pago.
class MovimientoWebScreen extends StatefulWidget {
  const MovimientoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.clase,
    required this.movimientoId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirPago,
    required this.alAbrirCuenta,
    this.alAbrirDeuda,
    this.permisosDeDeudas,
    this.alAbrirTiempoExtra,
    this.alAbrirNomina,
    this.alAbrirDescuento,
    this.alAbrirActivo,
    this.alAbrirCompra,
    this.alAbrirEvento,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final String empresaId;
  final ClaseDeMovimiento clase;
  final String movimientoId;
  final PermisosDeMovimiento permisos;
  final GuardiaDeSalida guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;
  final ValueChanged<String> alAbrirPago;
  final ValueChanged<String> alAbrirCuenta;

  /// Nulo si no puede ver Deudas y crédito: la tarjeta o la deuda se nombran sin enlace.
  final ValueChanged<String>? alAbrirDeuda;

  /// **El comprobante de un pago de deuda** se sube con los permisos de deudas.
  final PermisosDeDeudas? permisosDeDeudas;

  /// PERSONAL 7C — nulo si no puede ver Personal: el tiempo extra se nombra sin enlace.
  final ValueChanged<String>? alAbrirTiempoExtra;

  /// NÓMINA 8C — abrir la nómina de la que es un pago. Nulo si no puede ver la nómina.
  final ValueChanged<String>? alAbrirNomina;

  /// NÓMINA 8D — abrir el préstamo o descuento del que nació. Nulo si no puede verlos: se
  /// nombra sin enlace.
  final ValueChanged<String>? alAbrirDescuento;

  /// ACTIVOS 9B — abrir el activo del que nació. Nulo si no puede ver Activos: se nombra sin
  /// enlace.
  final ValueChanged<String>? alAbrirActivo;

  /// COMPRAS 10A — abrir la compra de la que nació. Nulo si no puede ver Compras.
  final ValueChanged<String>? alAbrirCompra;

  /// EVENTUALES 12A — abrir el evento del que es. Nulo si no puede ver Eventuales.
  final ValueChanged<String>? alAbrirEvento;

  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<MovimientoWebScreen> createState() => _MovimientoWebScreenState();
}

class _MovimientoWebScreenState extends State<MovimientoWebScreen> {
  DetalleDeMovimiento? _detalle;
  Failure? _fallo;
  bool _trabajando = false;

  /// Subir un comprobante no cambia la versión, y sí el historial.
  int _vuelta = 0;

  ClaseDeMovimiento get _clase => widget.clase;

  DondeFinanzas get _donde => (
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
  void didUpdateWidget(MovimientoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.movimientoId != widget.movimientoId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.movimientoId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.movimiento(
      empresaId: widget.empresaId,
      clase: _clase,
      movimientoId: id,
    );

    if (!mounted || id != widget.movimientoId) return;

    leido.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.movimiento.id, d.movimiento.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  void _poner(DetalleDeMovimiento d) => setState(() {
    _detalle = d;
    _vuelta++;
  });

  Future<void> _corregir() async {
    final guardado = await mostrarCorregirMovimiento(
      context,
      donde: _donde,
      clase: _clase,
      movimiento: _detalle!.movimiento,
    );

    if (!mounted) return;
    // TAMBIÉN SI SE SALIÓ: pudo rechazarse porque alguien más lo movió.
    if (guardado == null) return _cargar();

    _poner(guardado.detalle);
    RisegFeedback.showSuccess(context, 'El ${_clase.nombre} quedó corregido.');
  }

  Future<void> _cancelar() async {
    final m = _detalle!.movimiento;
    final importe = importeEnPantalla(m.importeMenores, m.moneda);
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: '¿Cancelar este ${_clase.nombre}?',
      advertencia: m.conTarjeta
          ? 'Los $importe se quitan de lo que debes en ${m.deuda!.corta}. Queda en la '
                'pestaña Cancelados.'
          : _clase.esEgreso
          ? 'Los $importe regresan a ${m.cuenta?.nombre}. Queda en la pestaña Cancelados.'
          : 'Los $importe salen de ${m.cuenta?.nombre}. Queda en la pestaña Cancelados.',
      etiquetaMotivo: '¿Por qué?',
      confirmarLabel: 'Cancelar el ${_clase.nombre}',
      cancelarLabel: 'Volver',
      errorMotivoRequerido: 'Escribe por qué.',
      destructivo: true,
    );

    if (motivo == null || !mounted) return;

    await _mandar(
      () => widget.repositorio.cancelar(
        empresaId: widget.empresaId,
        clase: _clase,
        movimiento: m,
        motivo: motivo,
      ),
      'El ${_clase.nombre} se canceló. Quedó en la pestaña Cancelados.',
    );
  }

  Future<void> _subirComprobante(String? reemplaza) async {
    final archivo = await widget.elegir(extensionesDelComprobante);

    if (archivo == null || !mounted) return;

    final deuda = _detalle!.movimiento.deUnaDeuda ? _detalle!.movimiento.deuda : null;

    await _mandar(
      () => deuda == null
          ? widget.repositorio.subirComprobante(
              empresaId: widget.empresaId,
              clase: _clase,
              movimientoId: widget.movimientoId,
              archivo: archivo,
              reemplaza: reemplaza,
            )
          : widget.repositorio.subirComprobanteDeDeuda(
              empresaId: widget.empresaId,
              deudaId: deuda.id,
              movimientoId: widget.movimientoId,
              archivo: archivo,
              reemplaza: reemplaza,
            ),
      'Se guardó ${archivo.nombre}.',
    );
  }

  Future<void> _mandar(
    Future<Result<DetalleDeMovimiento>> Function() acto,
    String hecho,
  ) async {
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
      clase: _clase,
      movimientoId: widget.movimientoId,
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

  String get _pestana => conMayuscula(_clase.pestana);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_detalle, _fallo)) {
      (final d?, _) => _contenido(d),
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo abrir el ${_clase.nombre}',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Ya no está en esta empresa.'
            : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a $_pestana', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeMovimiento d) {
    final m = d.movimiento;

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
              label: Text(_pestana),
            ),
          ),
          _portada(m),
          if (m.cancelacion case final x?)
            CajaDeAviso(mensaje: 'Se canceló el ${fechaCorta(x.cuando)}: ${x.motivo}'),
          if (m.deUnPago)
            CajaDeAviso(
              tono: TonoDeAviso.info,
              mensaje:
                  'Nació solo con el pago ${m.folioDelPago}: se corrige y se cancela desde ese '
                  'pago.',
            ),
          if (m.tiempoExtra case final t?)
            _delTiempoExtra(t),
          if (m.descuento case final x?)
            _delDescuento(x),
          if (m.nomina case final n?)
            CajaDeAviso(
              key: const Key('movimiento-de-una-nomina'),
              tono: TonoDeAviso.info,
              mensaje: 'Es el pago ${n.pago} de la nómina ${n.nomina}: se corrige y se cancela desde la nómina.',
            ),
          if (m.compra case final c?)
            CajaDeAviso(
              key: const Key('movimiento-de-una-compra'),
              tono: TonoDeAviso.info,
              mensaje: 'Viene de la compra ${c.folio}: se corrige y se cancela desde esa compra.',
            ),
          if (m.evento case final e?)
            CajaDeAviso(
              key: const Key('movimiento-de-un-evento'),
              tono: TonoDeAviso.info,
              mensaje: m.folio.startsWith('EGR')
                  ? 'Es lo que se regresó al cancelar el evento ${e.folio} ${e.nombre}: se consulta desde ese evento.'
                  : 'Es un cobro del evento ${e.folio} ${e.nombre}: se cancela desde ese evento.',
            ),
          if (m.activo case final a?)
            CajaDeAviso(
              key: const Key('movimiento-de-un-activo'),
              tono: TonoDeAviso.info,
              mensaje: 'Viene del activo ${a.folio} ${a.nombre}: se corrige y se cancela desde ese activo.',
            ),
          if (m.deUnaDeuda)
            CajaDeAviso(
              key: const Key('movimiento-de-una-deuda'),
              tono: TonoDeAviso.info,
              mensaje: m.deuda!.papel == PapelEnLaDeuda.pago
                  ? 'Es un pago de ${m.deuda!.nombre}: se corrige o se cancela desde esa deuda.'
                  : 'Es un cargo de ${m.deuda!.nombre}: se corrige o se cancela desde esa '
                        'tarjeta.',
            ),
          _datos(d),
          HistorialDeLoQuePaso(
            key: const Key('movimiento-historial'),
            titulo: 'Qué ha pasado con este ${_clase.nombre}',
            leer: () => widget.repositorio.historialDeMovimiento(
              empresaId: widget.empresaId,
              clase: _clase,
              movimientoId: m.id,
            ),
            vuelta: (m.id, m.version, _vuelta),
          ),
        ],
      ),
    );
  }

  Widget _portada(Movimiento m) => PortadaAzul(
    key: const Key('movimiento-portada'),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.lg,
      runSpacing: AppSpacing.md,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RotuloClaro(switch ((m.cancelado, _clase.esEgreso)) {
              (true, _) => 'Cancelado',
              _ when m.conTarjeta => 'Se cargó a la tarjeta',
              (_, true) => 'Salió',
              (_, false) => 'Entró',
            }),
            DineroEnGrande(m.importeMenores, moneda: m.moneda),
            TextoClaro(
              [m.concepto, if (m.aQuien case final a?) a, fechaDeNegocioCorta(m.fecha)]
                  .join(' · '),
            ),
          ],
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            if (m.pagoId case final pago?)
              BotonDePortada(
                key: const Key('movimiento-ver-pago'),
                texto: 'Abrir el pago',
                icono: Icons.payments_outlined,
                alPulsar: () => widget.alAbrirPago(pago),
              )
            // PERSONAL 7C — LO DE UN TIEMPO EXTRA se corrige o se cancela desde él.
            else if (m.tiempoExtra case final t?) ...[
              if (widget.alAbrirTiempoExtra case final abrir?)
                BotonDePortada(
                  key: const Key('movimiento-ver-tiempo-extra'),
                  texto: 'Abrir el tiempo extra',
                  icono: Icons.more_time,
                  alPulsar: () => abrir(t.id),
                ),
            ] else if (m.nomina case final n?) ...[
              // NÓMINA 8C — LO DE UN PAGO DE NÓMINA se corrige o se cancela desde la nómina.
              if (widget.alAbrirNomina case final abrir?)
                BotonDePortada(
                  key: const Key('movimiento-ver-nomina'),
                  texto: 'Abrir la nómina',
                  icono: Icons.groups_outlined,
                  alPulsar: () => abrir(n.nominaId),
                ),
            ] else if (m.descuento case final x?) ...[
              // NÓMINA 8D — LO DE UN PRÉSTAMO O UN ABONO se corrige o se cancela desde el
              // descuento.
              if (widget.alAbrirDescuento case final abrir?)
                BotonDePortada(
                  key: const Key('movimiento-ver-descuento'),
                  texto: x.prestamo ? 'Abrir el préstamo' : 'Abrir el descuento',
                  icono: Icons.savings_outlined,
                  alPulsar: () => abrir(x.id),
                ),
            ] else if (m.compra case final c?) ...[
              // COMPRAS 10A — EL EGRESO DE UNA COMPRA se corrige o se cancela desde la compra.
              if (widget.alAbrirCompra case final abrir?)
                BotonDePortada(
                  key: const Key('movimiento-ver-compra'),
                  texto: 'Abrir la compra',
                  icono: Icons.shopping_cart_outlined,
                  alPulsar: () => abrir(c.id),
                ),
            ] else if (m.evento case final e?) ...[
              // EVENTUALES 12A — UN COBRO DEL EVENTO, o lo que se regresó, se cambia desde el evento.
              if (widget.alAbrirEvento case final abrir?)
                BotonDePortada(
                  key: const Key('movimiento-ver-evento'),
                  texto: 'Abrir el evento',
                  icono: Icons.event_available_outlined,
                  alPulsar: () => abrir(e.id),
                ),
            ] else if (m.activo case final a?) ...[
              // ACTIVOS 9B — UN GASTO DEL ACTIVO, O SU VENTA, se corrige o se cancela desde él.
              if (widget.alAbrirActivo case final abrir?)
                BotonDePortada(
                  key: const Key('movimiento-ver-activo'),
                  texto: 'Abrir el activo',
                  icono: Icons.directions_car_outlined,
                  alPulsar: () => abrir(a.id),
                ),
            ] else if (m.deUnaDeuda) ...[
              if (widget.alAbrirDeuda case final abrir?)
                BotonDePortada(
                  key: const Key('movimiento-ver-deuda'),
                  texto: 'Abrir la deuda',
                  icono: Icons.credit_card,
                  alPulsar: () => abrir(m.deuda!.id),
                ),
            ] else if (!m.cancelado) ...[
              if (widget.permisos.cancelar)
                BotonDePortada(
                  key: const Key('movimiento-cancelar'),
                  texto: 'Cancelar el ${_clase.nombre}',
                  contorno: true,
                  alPulsar: _trabajando ? null : _cancelar,
                ),
              if (widget.permisos.corregir)
                BotonDePortada(
                  key: const Key('movimiento-corregir'),
                  texto: 'Corregir',
                  icono: Icons.edit_outlined,
                  alPulsar: _trabajando ? null : _corregir,
                ),
            ],
          ],
        ),
      ],
    ),
  );

  /// «Viene del tiempo extra TEX-000016»: con enlace si puede ver Personal.
  Widget _delTiempoExtra(({String id, String folio}) t) {
    final colors = context.colors;
    final abrir = widget.alAbrirTiempoExtra;

    return RecuadroAzul(
      key: const Key('movimiento-de-un-tiempo-extra'),
      hijo: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(Icons.more_time, color: colors.accentText),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Viene del tiempo extra '),
                if (abrir != null)
                  TextButton(
                    key: const Key('movimiento-enlace-tiempo-extra'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      minimumSize: Size.zero,
                    ),
                    onPressed: () => abrir(t.id),
                    child: Text(t.folio),
                  )
                else
                  Text(t.folio, style: AppTypography.bodyStrong),
                const Text(': se corrige o se cancela desde ahí.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// «Préstamo PRE-000001» en su egreso, «Abono a DES-000003» en su ingreso: con enlace si
  /// puede ver los descuentos.
  Widget _delDescuento(({String id, String folio, bool prestamo}) x) {
    final colors = context.colors;
    final abrir = widget.alAbrirDescuento;

    return RecuadroAzul(
      key: const Key('movimiento-de-un-descuento'),
      hijo: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(Icons.savings_outlined, color: colors.accentText),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(_clase.esEgreso ? 'Es el préstamo ' : 'Es un abono a '),
                if (abrir != null)
                  TextButton(
                    key: const Key('movimiento-enlace-descuento'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      minimumSize: Size.zero,
                    ),
                    onPressed: () => abrir(x.id),
                    child: Text(x.folio),
                  )
                else
                  Text(x.folio, style: AppTypography.bodyStrong),
                const Text(': se corrige o se cancela desde ahí, no desde Finanzas.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _datos(DetalleDeMovimiento d) {
    final m = d.movimiento;

    return RisegTarjeta(
      hijo: Column(
        children: [
          for (final (i, (que, valor)) in [
            ('Folio', TarjetaDeDatos.fuerte(m.folio)),
            if (m.conTarjeta)
              ('Se pagó con', _deuda(m.deuda!, m.deuda!.corta))
            else ...[
              (_clase.esEgreso ? 'Salió de' : 'Entró a', _cuenta(m)),
              (
                _clase.esEgreso ? 'Forma de pago' : 'Cómo entró',
                TarjetaDeDatos.fuerte(m.forma.nombre),
              ),
            ],
            if (m.deUnaDeuda) ...[
              ('Deuda', _deuda(m.deuda!, '${m.deuda!.nombre} · ${m.deuda!.folio}')),
              if ((m.deuda?.interesesMenores ?? 0) > 0)
                (
                  'De eso, intereses',
                  TarjetaDeDatos.fuerte(importeEnPantalla(m.deuda!.interesesMenores, m.moneda)),
                ),
            ],
            if (m.referencia case final r?) ('Referencia', TarjetaDeDatos.fuerte(r)),
            if (m.aQuien case final a?) ('Se le pagó a', TarjetaDeDatos.fuerte(a)),
            ('Categoría', TarjetaDeDatos.fuerte(m.nombreDeCategoria ?? 'Sin categoría')),
            if (m.servicio case final s?) ('Servicio', TarjetaDeDatos.fuerte(s.nombre)),
            if (m.sucursal case final s?) ('Sucursal', TarjetaDeDatos.fuerte(s.nombre)),
            if (m.area case final a?) ('Área', TarjetaDeDatos.fuerte(a.nombre)),
            if (m.observaciones case final o?) ('Observaciones', TarjetaDeDatos.fuerte(o)),
            // EL DE UN PAGO está en el pago.
            if (!m.deUnPago) ('Comprobante', _comprobante(d)),
            for (final c in d.comprobantes.where((c) => !c.vigente))
              ('Comprobante reemplazado', _abrir(c, c.nombre)),
          ].indexed) ...[
            if (i > 0) const Divider(height: 1),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                spacing: AppSpacing.md,
                children: [
                  Text(que, style: AppTypography.body),
                  Expanded(child: Align(alignment: Alignment.centerRight, child: valor)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cuenta(Movimiento m) => switch (m.cuenta) {
    null => Text(
      'Sin cuenta',
      style: AppTypography.body.copyWith(color: context.colors.textMuted),
    ),
    CuentaCorta(id: final id?, :final nombre) => TextButton(
      key: const Key('movimiento-ver-cuenta'),
      onPressed: () => widget.alAbrirCuenta(id),
      child: Text(nombre),
    ),
    final c => TarjetaDeDatos.fuerte(c.nombre),
  };

  Widget _deuda(DeudaDelMovimiento deuda, String texto) => switch (widget.alAbrirDeuda) {
    final abrir? => TextButton(
      key: const Key('movimiento-ver-tarjeta'),
      onPressed: () => abrir(deuda.id),
      child: Text(texto),
    ),
    null => TarjetaDeDatos.fuerte(texto),
  };

  Widget _comprobante(DetalleDeMovimiento d) {
    final vigente = d.comprobantes.where((c) => c.vigente).firstOrNull;
    final deDeudas = widget.permisosDeDeudas;
    final (registrar, corregir) = d.movimiento.deUnaDeuda
        ? (deDeudas?.pagar ?? false, deDeudas?.corregirPago ?? false)
        : (widget.permisos.registrar, widget.permisos.corregir);
    final puedeSubir = !d.movimiento.cancelado && (vigente == null ? registrar : corregir);

    return Wrap(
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
            key: const Key('movimiento-subir-comprobante'),
            onPressed: _trabajando ? null : () => _subirComprobante(vigente?.id),
            child: Text(vigente == null ? 'Agregar' : 'Reemplazar'),
          ),
      ],
    );
  }

  Widget _abrir(ComprobanteDePago c, String texto) => Tooltip(
    message: c.nombre,
    child: TextButton(
      key: Key('movimiento-comprobante-${c.id}'),
      onPressed: _trabajando ? null : () => _abrirComprobante(c),
      child: Text(texto),
    ),
  );
}

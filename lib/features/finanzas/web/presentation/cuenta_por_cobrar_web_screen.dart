import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../modelos/cuenta_por_cobrar.dart';
import 'archivos_e_historial.dart';
import 'dialogos_de_cuenta.dart';
import 'piezas_de_documento.dart';

class InsigniaDeCuenta extends StatelessWidget {
  const InsigniaDeCuenta(this.cuenta, {super.key});

  final CuentaPorCobrar cuenta;

  @override
  Widget build(BuildContext context) => RisegStatusBadge(
    label: cuenta.nombreDelEstado,
    tone: switch (cuenta.estado) {
      EstadoDeCuenta.vencida => RisegStatusTone.error,
      EstadoDeCuenta.porVencer => RisegStatusTone.warning,
      EstadoDeCuenta.alCorriente => RisegStatusTone.info,
      EstadoDeCuenta.pagada => RisegStatusTone.success,
      EstadoDeCuenta.cancelada => RisegStatusTone.neutral,
    },
  );
}

/// **UNA CUENTA POR COBRAR** (f4-2): cuánto te deben, desde cuándo y qué te prometieron.
class CuentaPorCobrarWebScreen extends StatefulWidget {
  const CuentaPorCobrarWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.cuentaId,
    required this.puedePrometer,
    required this.puedeCorregir,
    required this.puedeCancelar,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirDocumento,
    required this.alAbrirCliente,
    super.key,
  });

  final CuentasPorCobrarRepositorioHttp repositorio;
  final String empresaId;
  final String cuentaId;

  /// Tres permisos distintos: ninguno trae a otro.
  final bool puedePrometer;
  final bool puedeCorregir;
  final bool puedeCancelar;

  final GuardiaDeSalida guardia;
  final VoidCallback alVolver;

  /// Su folio, para el rastro.
  final void Function(String id, String nombre) alConocerElNombre;

  /// Nulos si no puede consultar Comercial.
  final ValueChanged<String>? alAbrirDocumento;
  final ValueChanged<String>? alAbrirCliente;

  @override
  State<CuentaPorCobrarWebScreen> createState() => _CuentaPorCobrarWebScreenState();
}

class _CuentaPorCobrarWebScreenState extends State<CuentaPorCobrarWebScreen> {
  DetalleDeCuenta? _detalle;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(CuentaPorCobrarWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.cuentaId != widget.cuentaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.cuentaId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.ver(empresaId: widget.empresaId, cuentaId: id);

    if (!mounted || id != widget.cuentaId) return;

    leido.when(
      ok: (d) {
        setState(() => _detalle = d);
        widget.alConocerElNombre(d.cuenta.id, d.cuenta.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _hacer(ActoDeCuenta acto) async {
    final cuenta = _detalle!.cuenta;

    if (acto == ActoDeCuenta.cancelar && cuenta.pagadoMenores != 0) {
      RisegFeedback.showError(context, 'Ya tiene un pago aplicado. Quítalo primero.');
      return;
    }

    final hecho = await mostrarActoDeCuenta(
      context,
      acto,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      cuenta: cuenta,
      guardia: widget.guardia,
    );

    if (!mounted) return;
    if (hecho != null) RisegFeedback.showSuccess(context, hecho);

    // TAMBIÉN AL SALIR SIN GUARDAR: pudo rechazarse porque alguien más la movió.
    await _cargar();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_detalle, _fallo)) {
      (final d?, _) => _contenido(d),
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo abrir la cuenta',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Ya no está en esta empresa.'
            : MensajesHumanos.deMutacion(f),
        primaryAction: RisegButton(
          label: 'Volver a Cuentas por cobrar',
          onPressed: widget.alVolver,
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeCuenta d) {
    final c = d.cuenta;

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
              label: const Text('Cuentas por cobrar'),
            ),
          ),
          _franja(c),
          LayoutBuilder(
            builder: (context, caja) {
              final izquierda = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [
                  _datos(c),
                  HistorialDeLoQuePaso(
                    key: const Key('cuenta-historial'),
                    titulo: 'Qué ha pasado con esta cuenta',
                    leer: () => widget.repositorio.historial(
                      empresaId: widget.empresaId,
                      cuentaId: c.id,
                    ),
                    vuelta: (c.id, c.version),
                  ),
                ],
              );
              final derecha = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [_loQueFalta(c), _esteCliente(d)],
              );

              return caja.maxWidth < 980
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.md,
                      children: [derecha, izquierda],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.md,
                      children: [
                        Expanded(flex: 7, child: izquierda),
                        Expanded(flex: 3, child: derecha),
                      ],
                    );
            },
          ),
        ],
      ),
    );
  }

  Widget _franja(CuentaPorCobrar c) {
    final otra = c.esFactura ? 'otra factura' : 'otro recibo';
    final (titulo, detalle) = switch ((c.cancelacion, c.faltan)) {
      (final x?, _) => (
        'Esta cuenta se canceló el ${fechaCorta(x.cuando)}',
        '${x.motivo} · ${x.vaOtraFactura ? 'Se va a sacar $otra' : 'Ya no se va a cobrar'}',
      ),
      (_, final int faltan) => (
        'Te deben ${importeEnPantalla(c.saldoMenores, c.moneda)} · ${_cuando(faltan)}',
        _promesa(c, faltan),
      ),
      _ when c.originalMenores == 0 => (
        'No hay nada que cobrar',
        'Se emitió en cero.',
      ),
      _ => (
        'Ya te pagaron ${importeEnPantalla(c.originalMenores, c.moneda)}',
        'No falta nada por cobrar.',
      ),
    };

    return FranjaAzul(
      key: const Key('cuenta-franja'),
      titulo: titulo,
      detalle: detalle,
      llaveDelBoton: const Key('cuenta-promesa'),
      boton: c.prometida == null ? 'Anotar una promesa' : 'Cambiar la promesa',
      alPulsar: c.seCobra && widget.puedePrometer ? () => _hacer(ActoDeCuenta.promesa) : null,
    );
  }

  static String _cuando(int faltan) => switch (faltan) {
    0 => 'vence hoy',
    -1 => 'venció hace 1 día',
    1 => 'vence en 1 día',
    final n when n < 0 => 'venció hace ${-n} días',
    final n => 'vence en $n días',
  };

  static String _promesa(CuentaPorCobrar c, int faltan) {
    final prometida = c.prometida;

    if (prometida == null) return 'Sin promesa de pago';

    final yaPaso = prometida.diasDesde(c.vence) + faltan < 0;

    return '${c.cliente} prometió pagar el ${fechaDeNegocioCorta(prometida)}'
        '${yaPaso ? ', y esa fecha ya pasó' : ''}';
  }

  Widget _datos(CuentaPorCobrar c) {
    final acciones = [
      if (widget.puedeCorregir && !c.cancelada)
        RisegMenuAction(
          key: const Key('cuenta-corregir'),
          label: 'Corregir la cuenta',
          icon: Icons.edit_outlined,
          onTap: () => _hacer(ActoDeCuenta.corregir),
        ),
      if (widget.puedeCancelar && !c.cancelada)
        RisegMenuAction(
          key: const Key('cuenta-cancelar'),
          label: 'Cancelar la cuenta',
          icon: Icons.cancel_outlined,
          destructive: true,
          onTap: () => _hacer(ActoDeCuenta.cancelar),
        ),
    ];
    final alDocumento = widget.alAbrirDocumento;
    final genero = c.esFactura ? 'a' : 'o';

    final renglones = <(String, Widget)>[
      (
        c.documento.corto,
        _fuerte('${c.folio} · emitid$genero el ${fechaDeNegocioCorta(c.emitida)}'),
      ),
      (
        'Documento de la agenda',
        alDocumento == null
            ? _fuerte(c.folioDelDocumento)
            : TextButton(
                key: const Key('cuenta-documento'),
                onPressed: () => alDocumento(c.documentoId),
                child: Text(c.folioDelDocumento),
              ),
      ),
      ('Periodo', _fuerte(periodoEnPantalla(c.inicio, c.fin))),
      (
        c.estado == EstadoDeCuenta.vencida ? 'Venció' : 'Vence',
        _fuerte(fechaDeNegocioCorta(c.vence)),
      ),
      if (c.prometida case final p?) ('Prometió pagar', _fuerte(fechaDeNegocioCorta(p))),
      if (c.observaciones case final o?)
        ('Observaciones', Text(o, textAlign: TextAlign.right, style: AppTypography.body)),
    ];

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${c.cliente} · ${c.nombresDeServicios}',
                      style: AppTypography.heading2,
                    ),
                    InsigniaDeCuenta(c),
                  ],
                ),
              ),
              if (acciones.isNotEmpty)
                RisegActionsMenu(
                  menuKey: const Key('cuenta-mas'),
                  tooltip: 'Más',
                  actions: acciones,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final (i, (que, valor)) in renglones.indexed) ...[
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

  static Widget _fuerte(String texto) =>
      Text(texto, textAlign: TextAlign.right, style: AppTypography.bodyStrong);

  Widget _loQueFalta(CuentaPorCobrar c) => Container(
    key: const Key('cuenta-lo-que-falta'),
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: context.colors.accent.withValues(alpha: 0.45)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Lo que falta', style: AppTypography.heading3),
        const SizedBox(height: AppSpacing.xs),
        RenglonDeCuenta('Importe emitido', importeEnPantalla(c.originalMenores, c.moneda)),
        RenglonDeCuenta('Pagado', importeEnPantalla(c.pagadoMenores, c.moneda)),
        const Divider(),
        // CANCELADA, YA NO FALTA NADA: su saldo se conserva, y no se le está cobrando a nadie.
        RenglonDeCuenta(
          c.cancelada ? 'Ya no se cobra' : 'Falta',
          importeEnPantalla(c.saldoMenores, c.moneda),
          total: true,
        ),
      ],
    ),
  );

  Widget _esteCliente(DetalleDeCuenta d) => RisegTarjeta(
    titulo: 'Este cliente',
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          switch ((d.delCliente, d.vencidasDelCliente)) {
            (0, _) => 'No tiene cuentas por cobrar',
            (1, 1) => '1 cuenta por cobrar, vencida',
            (1, _) => '1 cuenta por cobrar, sin vencer',
            (final n, 0) => '$n cuentas por cobrar, ninguna vencida',
            (final n, 1) => '$n cuentas por cobrar, 1 vencida',
            (final n, final v) => '$n cuentas por cobrar, $v vencidas',
          },
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
        if (widget.alAbrirCliente case final abrir?)
          TextButton(
            key: const Key('cuenta-cliente'),
            onPressed: () => abrir(d.cuenta.clienteId),
            child: const Text('Ver al cliente'),
          ),
      ],
    ),
  );
}

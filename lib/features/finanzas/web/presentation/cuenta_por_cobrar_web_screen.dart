import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../datos/pagos_repositorio_http.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/pago.dart';
import 'archivos_e_historial.dart';
import 'dialogos_de_cuenta.dart';
import 'dialogos_de_pago.dart';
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

/// **UNA CUENTA POR COBRAR** (f4-2, f5-6): cuánto te deben, desde cuándo, qué te prometieron y
/// qué te han pagado.
class CuentaPorCobrarWebScreen extends StatefulWidget {
  const CuentaPorCobrarWebScreen({
    required this.repositorio,
    required this.pagos,
    required this.empresaId,
    required this.cuentaId,
    required this.puedeRegistrarPagos,
    required this.puedePrometer,
    required this.puedeCorregir,
    required this.puedeCancelar,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirDocumento,
    required this.alAbrirCliente,
    required this.alAbrirPago,
    this.elegir = elegirArchivo,
    super.key,
  });

  final CuentasPorCobrarRepositorioHttp repositorio;
  final PagosRepositorioHttp pagos;
  final String empresaId;
  final String cuentaId;

  /// Cuatro permisos distintos: ninguno trae a otro.
  final bool puedeRegistrarPagos;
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

  final ValueChanged<String> alAbrirPago;
  final SelectorDeArchivo elegir;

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

  DondeSePaga get _dondeSePaga => (
    repositorio: widget.pagos,
    empresaId: widget.empresaId,
    guardia: widget.guardia,
  );

  Future<void> _registrarPago() async {
    final c = _detalle!.cuenta;
    final guardado = await mostrarRegistrarPago(
      context,
      donde: _dondeSePaga,
      elegir: widget.elegir,
      cliente: (id: c.clienteId, nombre: c.cliente),
      cuentaId: c.id,
    );

    if (!mounted) return;

    if (guardado?.aviso case final a?) {
      RisegFeedback.showError(context, a);
    } else if (guardado != null) {
      RisegFeedback.showSuccess(context, '${guardado.detalle.pago.folio} quedó registrado.');
    }
    await _cargar();
  }

  Future<void> _usarLoQueSobro(DineroSinAplicar dinero) async {
    final c = _detalle!.cuenta;
    final hecho = await mostrarAplicarLoQueSobra(
      context,
      donde: _dondeSePaga,
      dinero: dinero,
      cliente: (id: c.clienteId, nombre: c.cliente),
      cuentaId: c.id,
    );

    if (!mounted) return;
    if (hecho != null) RisegFeedback.showSuccess(context, 'El dinero quedó aplicado.');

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
          if (c.seCobra && widget.puedeRegistrarPagos)
            for (final dinero in d.sinAplicarDelCliente) _yaTieneDinero(c, dinero),
          EnDosColumnas(
            principal: [
              _datos(c),
              if (d.pagos.isNotEmpty) _susPagos(d),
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
            resumen: [
              RecuadroDeCuentas(
                key: const Key('cuenta-lo-que-falta'),
                titulo: 'Lo que falta',
                renglones: [
                  ('Importe emitido', importeEnPantalla(c.originalMenores, c.moneda)),
                  ('Pagado', importeEnPantalla(c.pagadoMenores, c.moneda)),
                ],
                // CANCELADA, YA NO FALTA NADA: su saldo se conserva, y no se le está cobrando a
                // nadie.
                total: (
                  c.cancelada ? 'Ya no se cobra' : 'Falta',
                  importeEnPantalla(c.saldoMenores, c.moneda),
                ),
              ),
              _esteCliente(d),
            ],
          ),
        ],
      ),
    );
  }

  /// Lo que sobró de otro pago. **Se ofrece, y lo decide la persona.**
  Widget _yaTieneDinero(CuentaPorCobrar c, DineroSinAplicar dinero) => Row(
    key: Key('cuenta-ya-tiene-${dinero.pagoId}'),
    spacing: AppSpacing.md,
    children: [
      Expanded(
        child: CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje:
              '${c.cliente} tiene ${importeEnPantalla(dinero.menores, dinero.moneda)} sin aplicar '
              'de ${dinero.folio}, recibido el ${fechaDeNegocioCorta(dinero.recibido)}.',
        ),
      ),
      RisegButton(
        key: Key('cuenta-usar-${dinero.pagoId}'),
        label: 'Usarlos aquí',
        variant: RisegButtonVariant.secondary,
        onPressed: () => _usarLoQueSobro(dinero),
      ),
    ],
  );

  Widget _susPagos(DetalleDeCuenta d) {
    final colors = context.colors;

    return RisegTarjeta(
      key: const Key('cuenta-pagos'),
      titulo: 'Pagos de esta cuenta',
      hijo: RisegTableBase<PagoDeLaCuenta>(
        rows: d.pagos,
        hoverColor: colors.accentSoftBg,
        onRowTap: (p) => widget.alAbrirPago(p.pagoId),
        columns: [
          RisegColumn(
            label: 'PAGO',
            width: 160,
            cellBuilder: (p) => Text(
              p.folio,
              style: AppTypography.bodyStrong.copyWith(color: colors.accentText),
            ),
          ),
          RisegColumn(
            label: 'SE RECIBIÓ',
            cellBuilder: (p) => Text(
              '${fechaDeNegocioCorta(p.recibido)} · ${p.forma.nombre}',
              style: AppTypography.body,
            ),
          ),
          RisegColumn(
            label: 'SE LE APLICÓ',
            width: 150,
            alignment: TextAlign.right,
            cellBuilder: (p) => Text(
              importeEnPantalla(p.menores, d.cuenta.moneda),
              textAlign: TextAlign.right,
              style: AppTypography.bodyStrong.copyWith(
                fontFeatures: AppTypography.dataFeatures,
              ),
            ),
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
      llaveDelBoton: const Key('cuenta-registrar-pago'),
      boton: 'Registrar un pago',
      alPulsar: c.seCobra && widget.puedeRegistrarPagos ? _registrarPago : null,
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
      if (widget.puedePrometer && c.seCobra)
        RisegMenuAction(
          key: const Key('cuenta-promesa'),
          label: c.prometida == null
              ? 'Anotar una promesa de pago'
              : 'Cambiar la promesa de pago',
          icon: Icons.event_outlined,
          onTap: () => _hacer(ActoDeCuenta.promesa),
        ),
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

    return TarjetaDeDatos(
      titulo: '${c.cliente} · ${c.nombresDeServicios}',
      insignia: InsigniaDeCuenta(c),
      acciones: acciones,
      llaveDelMenu: const Key('cuenta-mas'),
      renglones: renglones,
    );
  }

  static Widget _fuerte(String texto) => TarjetaDeDatos.fuerte(texto);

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

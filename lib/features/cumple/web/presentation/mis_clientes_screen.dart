import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/estatus/tono_de_estatus.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart';
import '../modelos/semaforo.dart';
import 'contratos_firmados.dart';
import 'piezas_de_cumple.dart';
import 'repse_del_proveedor.dart';

/// **MIS CLIENTES** (CU-3), del lado del proveedor: quién lo invitó, qué servicio le presta y
/// desde cuándo. Un cliente que dejó de pagar Cumple se ve, pero no se le entrega nada.
///
/// 5C: con cada cliente, su color — si te puede pagar o no y por qué — y si te detuvo un pago.
///
/// CU-6 (imagen D aprobada): tus facturas de los últimos meses con lo que te han pagado, y tu
/// último pago. Si una factura es PPD, el recordatorio de emitir su complemento de pago.
///
/// CU-7B (imagen A aprobada): «Tu REPSE», según el padrón, y con qué actividad prestas cada servicio.
class MisClientesScreen extends StatefulWidget {
  const MisClientesScreen({required this.repositorio, required this.empresaId, this.puedeEntregar = true, super.key});

  final CumpleRepositorioHttp repositorio;
  final String empresaId;

  /// «Entregar como mi contrato» (cumple.entregas.capturar).
  final bool puedeEntregar;

  @override
  State<MisClientesScreen> createState() => _MisClientesScreenState();
}

class _MisClientesScreenState extends State<MisClientesScreen> {
  List<LigaDeCumple> _clientes = const [];
  Map<String, EstadoConMiCliente> _semaforo = const {};
  Failure? _fallo;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(MisClientesScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.clientes(widget.empresaId);
    final s = await widget.repositorio.estadoConMisClientes(widget.empresaId);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: (l) => _clientes = l, failure: (f) => _fallo = f);
      // Sin semáforo la lista se ve igual; sólo faltan sus columnas.
      s.when(ok: (l) => _semaforo = {for (final e in l) e.ligaId: e}, failure: (_) {});
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          const FranjaDeCumple(
            titulo: 'Mis clientes',
            detalle: 'Las empresas que te invitaron a entregarles tus documentos aquí. '
                'Lo de tu empresa vale para todas; cada una ve sólo lo suyo.',
          ),
          for (final c in _clientes.where((c) => c.pausado && c.vigente)) AvisoDeClienteEnPausa(cliente: c),
          RisegTarjeta(hijo: _lista()),
          // FIRMA DE CONTRATOS · lo que tus clientes te mandaron a firmar.
          if (!_cargando && _fallo == null)
            ContratosFirmados(
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              clientes: [for (final c in _clientes) if (c.vigente) c],
              puedeEntregar: widget.puedeEntregar,
            ),
          TuRepse(repositorio: widget.repositorio, empresaId: widget.empresaId, alCambiar: _cargar),
        ],
      ),
    ),
  );

  Widget _lista() {
    if (_fallo case final f?) {
      return RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron cargar tus clientes',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      );
    }

    return RisegTableBase<LigaDeCumple>(
      key: const Key('cumple-mis-clientes'),
      loading: _cargando,
      rows: _clientes,
      emptyState: const RisegEmptyState(
        icon: Icons.handshake_outlined,
        title: 'Ningún cliente todavía',
        message: 'Cuando una empresa te invite y aceptes, aparece aquí.',
      ),
      columns: [
        RisegColumn(
          label: 'CLIENTE',
          cellBuilder: (l) => NombreYDetalle(l.clienteNombre, l.pausado && l.vigente ? 'Pausó sus solicitudes en Cumple' : null),
        ),
        RisegColumn(label: 'SERVICIO QUE LE PRESTAS', cellBuilder: (l) => Text(l.servicio, style: AppTypography.body)),
        RisegColumn(label: 'DESDE', width: 140, cellBuilder: (l) => Text(diaDe(l.desde), style: AppTypography.body)),
        RisegColumn(
          label: 'TUS FACTURAS',
          width: 260,
          cellBuilder: (l) => switch (_semaforo[l.id]) {
            null => const Text('—'),
            final e when e.facturas.isEmpty => Text(
              'Todavía no subes la factura del mes',
              style: AppTypography.body.copyWith(color: context.colors.textMuted),
            ),
            final e => Column(
              key: Key('cumple-mis-facturas-${l.id}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                for (final f in e.facturas.reversed.take(3))
                  Text(
                    '${f.nombre} · ${dineroEnPantalla(f.total, f.moneda)} · '
                    '${f.porPagar == 0 ? 'pagada' : f.pagado == 0 ? 'por pagar' : 'te deben ${dineroEnPantalla(f.porPagar, f.moneda)}'}',
                    style: AppTypography.body,
                  ),
                if (e.ultimoPago case final p? when p.importe != null)
                  Text(
                    'Último pago: ${dineroEnPantalla(p.importe!, 'MXN')}'
                    '${p.salioEl != null ? ' el ${diaDePagoLargo(p.salioEl!)}' : ''}',
                    style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                  ),
                if (e.facturas.any((f) => f.enParcialidades && f.pagado > 0))
                  Text(
                    'Emite el complemento de pago de tus facturas PPD.',
                    style: AppTypography.caption.copyWith(color: const Color(0xFF8A6100)),
                  ),
              ],
            ),
          },
        ),
        RisegColumn(
          label: '¿TE PUEDE PAGAR?',
          cellBuilder: (l) => switch (_semaforo[l.id]) {
            null => const Text('—'),
            final e => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                InsigniaDelSemaforo(
                  e.color,
                  texto: e.pagoDetenido != null
                      ? 'Pago detenido · ${diaDePagoLargo(e.pagoDetenido!)}'
                      : e.color == ColorDelSemaforo.verde
                      ? 'Sí'
                      : null,
                ),
                for (final m in e.motivos.take(2))
                  Text(m.texto, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
              ],
            ),
          },
        ),
        RisegColumn(
          label: 'ESTADO',
          width: 170,
          cellBuilder: (l) => Align(
            alignment: Alignment.centerLeft,
            child: switch ((l.vigente, l.proveedorPuedeActuar)) {
              (true, _) when l.pausado => const RisegStatusBadge(label: 'En pausa', tone: RisegStatusTone.warning),
              (true, false) => const RisegStatusBadge(label: 'En pausa', tone: RisegStatusTone.warning),
              (true, _) => const RisegStatusBadge(label: 'Vigente', tone: RisegStatusTone.success),
              // El tono de un terminado se decide en un solo sitio: rojo.
              (false, _) => RisegStatusBadge(label: 'Terminado', tone: tonoDelEstatus('terminated').tono),
            },
          ),
        ),
      ],
    );
  }
}

/// CU-10 · **EL CLIENTE PAUSÓ SUS SOLICITUDES** (imagen 7 aprobada, abajo): se dice que pausó y
/// nada más. El motivo es su cobro con SEVENTRA, y eso no es asunto del proveedor.
class AvisoDeClienteEnPausa extends StatelessWidget {
  const AvisoDeClienteEnPausa({required this.cliente, super.key});

  final LigaDeCumple cliente;

  @override
  Widget build(BuildContext context) => Container(
    key: Key('cumple-cliente-en-pausa-${cliente.id}'),
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF5E0),
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: const Color(0xFFF1D9A6)),
    ),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        const Icon(Icons.pause_circle_outline, color: Color(0xFF7A4D00)),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${cliente.clienteNombre} pausó sus solicitudes en Cumple. ',
                  style: AppTypography.bodyStrong.copyWith(color: const Color(0xFF7A4D00)),
                ),
                const TextSpan(
                  text: 'Por ahora no te pide documentos nuevos. Lo que ya entregaste sigue guardado.',
                  style: AppTypography.body,
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

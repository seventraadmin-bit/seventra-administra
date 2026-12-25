import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/estatus/tono_de_estatus.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart';
import '../modelos/semaforo.dart';
import 'piezas_de_cumple.dart';

/// **MIS CLIENTES** (CU-3), del lado del proveedor: quién lo invitó, qué servicio le presta y
/// desde cuándo. Un cliente que dejó de pagar Cumple se ve, pero no se le entrega nada.
///
/// 5C: con cada cliente, su color — si te puede pagar o no y por qué — y si te detuvo un pago.
class MisClientesScreen extends StatefulWidget {
  const MisClientesScreen({required this.repositorio, required this.empresaId, super.key});

  final CumpleRepositorioHttp repositorio;
  final String empresaId;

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
          RisegTarjeta(hijo: _lista()),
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
        RisegColumn(label: 'CLIENTE', cellBuilder: (l) => Text(l.clienteNombre, style: AppTypography.bodyStrong)),
        RisegColumn(label: 'SERVICIO QUE LE PRESTAS', cellBuilder: (l) => Text(l.servicio, style: AppTypography.body)),
        RisegColumn(label: 'DESDE', width: 140, cellBuilder: (l) => Text(diaDe(l.desde), style: AppTypography.body)),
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

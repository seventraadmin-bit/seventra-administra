import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart';
import 'piezas_de_cumple.dart';

/// **EL INICIO DE CUMPLE** (CU-3): por ahora, cuántos proveedores hay ligados, cuántas
/// invitaciones esperan y cuántas vencieron; y, del lado del proveedor, cuántos clientes.
/// Cada cifra abre su lista.
class InicioCumpleScreen extends StatefulWidget {
  const InicioCumpleScreen({
    required this.repositorio,
    required this.empresaId,
    required this.empresaNombre,
    required this.veProveedores,
    required this.veClientes,
    required this.alAbrirVigentes,
    required this.alAbrirInvitaciones,
    required this.alAbrirClientes,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String empresaNombre;

  /// Lado del cliente (`cumple.proveedores.ver`).
  final bool veProveedores;

  /// Lado del proveedor (`cumple.clientes.ver`).
  final bool veClientes;

  final VoidCallback alAbrirVigentes;
  final VoidCallback alAbrirInvitaciones;
  final VoidCallback alAbrirClientes;

  @override
  State<InicioCumpleScreen> createState() => _InicioCumpleScreenState();
}

class _InicioCumpleScreenState extends State<InicioCumpleScreen> {
  int? _vigentes;
  int? _porAceptar;
  int? _vencidas;
  int? _clientes;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(InicioCumpleScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    final repo = widget.repositorio;
    final id = widget.empresaId;

    if (widget.veProveedores) {
      final ligas = await repo.proveedores(id);
      final invitaciones = await repo.invitaciones(id);
      if (!mounted) return;
      setState(() {
        ligas.when(ok: (l) => _vigentes = l.length, failure: (_) {});
        invitaciones.when(
          ok: (l) {
            _porAceptar = l.where((i) => i.estado == EstadoDeInvitacion.porAceptar).length;
            _vencidas = l.where((i) => i.estado == EstadoDeInvitacion.vencida).length;
          },
          failure: (_) {},
        );
      });
    }

    if (widget.veClientes) {
      final clientes = await repo.clientes(id);
      if (!mounted) return;
      setState(() => clientes.when(ok: (l) => _clientes = l.length, failure: (_) {}));
    }
  }

  String _n(int? n) => n?.toString() ?? '…';

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          FranjaDeCumple(
            titulo: 'Hola, ${widget.empresaNombre}',
            detalle: 'Hoy es ${fechaCorta(DateTime.now())}. Esto es lo que tienes en Cumple.',
          ),
          if (widget.veProveedores)
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                CifraDeCumple(
                  key: const Key('cumple-cifra-vigentes'),
                  cifra: _n(_vigentes),
                  nombre: _vigentes == 1 ? 'proveedor ligado' : 'proveedores ligados',
                  icono: Icons.groups_outlined,
                  alPulsar: widget.alAbrirVigentes,
                ),
                CifraDeCumple(
                  key: const Key('cumple-cifra-por-aceptar'),
                  cifra: _n(_porAceptar),
                  nombre: _porAceptar == 1 ? 'invitación por aceptar' : 'invitaciones por aceptar',
                  icono: Icons.mark_email_unread_outlined,
                  tono: const Color(0xFF2459A0),
                  alPulsar: widget.alAbrirInvitaciones,
                ),
                CifraDeCumple(
                  key: const Key('cumple-cifra-vencidas'),
                  cifra: _n(_vencidas),
                  nombre: _vencidas == 1 ? 'invitación vencida' : 'invitaciones vencidas',
                  icono: Icons.schedule_outlined,
                  tono: const Color(0xFF8A5A12),
                  alPulsar: widget.alAbrirInvitaciones,
                ),
              ],
            ),
          if (widget.veClientes)
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                CifraDeCumple(
                  key: const Key('cumple-cifra-clientes'),
                  cifra: _n(_clientes),
                  nombre: _clientes == 1 ? 'cliente te invitó' : 'clientes te invitaron',
                  icono: Icons.handshake_outlined,
                  alPulsar: widget.alAbrirClientes,
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

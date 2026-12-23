import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart';
import 'piezas_de_cumple.dart';

/// Las tres pestañas de **Proveedores** (CU-3): cuál se está viendo.
enum VistaDeProveedores { vigentes, invitaciones, terminados }

/// **PROVEEDORES** del lado del cliente: los vigentes, las invitaciones y los terminados, cada
/// uno en su pestaña. Lo terminado y lo retirado van aparte, como en toda lista.
class ProveedoresCumpleScreen extends StatefulWidget {
  const ProveedoresCumpleScreen({
    required this.repositorio,
    required this.empresaId,
    required this.vista,
    required this.puedeGestionar,
    required this.alInvitar,
    required this.alAbrir,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final VistaDeProveedores vista;

  /// Invitar, reenviar y retirar. Sin él, la lista se ve y nada más.
  final bool puedeGestionar;

  final VoidCallback alInvitar;

  /// Abre la ficha de un proveedor vigente.
  final ValueChanged<String> alAbrir;

  @override
  State<ProveedoresCumpleScreen> createState() => _ProveedoresCumpleScreenState();
}

class _ProveedoresCumpleScreenState extends State<ProveedoresCumpleScreen> {
  List<LigaDeCumple> _ligas = const [];
  List<InvitacionDeProveedor> _invitaciones = const [];
  Failure? _fallo;
  bool _cargando = true;

  /// En Invitaciones: falso, las por aceptar y vencidas; verdadero, las ya resueltas.
  bool _resueltas = false;

  /// La invitación que se está reenviando o retirando.
  String? _ocupada;

  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ProveedoresCumpleScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId || antes.vista != widget.vista) _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final repo = widget.repositorio;
    final id = widget.empresaId;

    switch (widget.vista) {
      case VistaDeProveedores.invitaciones:
        final r = await repo.invitaciones(id, historial: _resueltas);
        if (!mounted || lectura != _lectura) return;
        setState(() {
          _cargando = false;
          r.when(ok: (l) => _invitaciones = l, failure: (f) => _fallo = f);
        });
      case VistaDeProveedores.vigentes || VistaDeProveedores.terminados:
        final r = await repo.proveedores(id, terminadas: widget.vista == VistaDeProveedores.terminados);
        if (!mounted || lectura != _lectura) return;
        setState(() {
          _cargando = false;
          r.when(ok: (l) => _ligas = l, failure: (f) => _fallo = f);
        });
    }
  }

  Future<void> _reenviar(InvitacionDeProveedor i) async {
    setState(() => _ocupada = i.id);
    final r = await widget.repositorio.reenviar(widget.empresaId, i.id);
    if (!mounted) return;
    setState(() => _ocupada = null);

    r.when(
      ok: (e) => e.correoSalio
          ? RisegFeedback.showSuccess(context, 'Le mandamos otra vez la invitación a ${i.correo}. El enlace anterior ya no sirve.')
          : RisegFeedback.showError(context, 'La invitación se renovó, pero el correo no salió. Intenta reenviarla en unos minutos.'),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
    _cargar();
  }

  Future<void> _retirar(InvitacionDeProveedor i) async {
    final si = await RisegDialog.showConfirmation(
      context: context,
      title: 'Retirar la invitación',
      message: 'El enlace que le llegó a ${i.correo} deja de servir. Si después quieres invitar a '
          '${i.razonSocial}, mandas una nueva.',
      confirmLabel: 'Retirar',
      cancelLabel: 'No retirar',
      destructive: true,
    );
    if (si != true || !mounted) return;

    setState(() => _ocupada = i.id);
    final r = await widget.repositorio.retirar(widget.empresaId, i.id);
    if (!mounted) return;
    setState(() => _ocupada = null);

    r.when(
      ok: (_) => RisegFeedback.showSuccess(context, 'La invitación a ${i.razonSocial} quedó retirada.'),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
    _cargar();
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
          FranjaDeCumple(
            titulo: switch (widget.vista) {
              VistaDeProveedores.vigentes => 'Tus proveedores',
              VistaDeProveedores.invitaciones => 'Invitaciones',
              VistaDeProveedores.terminados => 'Proveedores terminados',
            },
            detalle: switch (widget.vista) {
              VistaDeProveedores.vigentes =>
                'Los que aceptaron tu invitación. Abre uno para ver sus datos o terminar la liga.',
              VistaDeProveedores.invitaciones =>
                'Las que mandaste y todavía no aceptan. Vencen a los 7 días; puedes reenviarlas.',
              VistaDeProveedores.terminados =>
                'Con los que terminaste. Su historia se queda, pero ya no les pides nada.',
            },
            accion: widget.puedeGestionar && widget.vista != VistaDeProveedores.terminados
                ? RisegButton(
                    key: const Key('cumple-invitar'),
                    label: 'Invitar proveedor',
                    icon: Icons.mail_outline,
                    onPressed: widget.alInvitar,
                  )
                : null,
          ),
          if (widget.vista == VistaDeProveedores.invitaciones)
            Align(
              alignment: Alignment.centerLeft,
              child: Segmentos(
                children: [
                  for (final (codigo, nombre, resueltas) in const [
                    ('abiertas', 'Por aceptar y vencidas', false),
                    ('resueltas', 'Aceptadas y retiradas', true),
                  ])
                    Segmento(
                      key: Key('cumple-invitaciones-$codigo'),
                      texto: nombre,
                      marcado: resueltas == _resueltas,
                      alPulsar: () {
                        _resueltas = resueltas;
                        _cargar();
                      },
                    ),
                ],
              ),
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
        title: 'No se pudo cargar la lista',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      );
    }

    return switch (widget.vista) {
      VistaDeProveedores.invitaciones => _tablaDeInvitaciones(),
      VistaDeProveedores.vigentes => _tablaDeLigas(terminadas: false),
      VistaDeProveedores.terminados => _tablaDeLigas(terminadas: true),
    };
  }

  Widget _tablaDeLigas({required bool terminadas}) => RisegTableBase<LigaDeCumple>(
    key: Key(terminadas ? 'cumple-terminados' : 'cumple-vigentes'),
    loading: _cargando,
    rows: _ligas,
    onRowTap: terminadas ? null : (l) => widget.alAbrir(l.id),
    emptyState: RisegEmptyState(
      icon: terminadas ? Icons.history_outlined : Icons.groups_outlined,
      title: terminadas ? 'No has terminado con ningún proveedor' : 'Todavía no tienes proveedores',
      message: terminadas
          ? 'Cuando termines una liga, aquí queda con su motivo.'
          : 'Invita al primero: le llega un correo, crea su cuenta y queda ligado a tu empresa.',
      primaryAction: !terminadas && widget.puedeGestionar
          ? RisegButton(label: 'Invitar proveedor', onPressed: widget.alInvitar)
          : null,
    ),
    columns: [
      RisegColumn(
        label: 'PROVEEDOR',
        cellBuilder: (l) => NombreYDetalle(l.proveedorNombre, l.proveedorRfc == null ? null : 'RFC ${l.proveedorRfc}'),
      ),
      RisegColumn(label: 'SERVICIO', cellBuilder: (l) => Text(l.servicio, style: AppTypography.body)),
      RisegColumn(label: 'DESDE', width: 140, cellBuilder: (l) => Text(diaDe(l.desde), style: AppTypography.body)),
      if (terminadas) ...[
        RisegColumn(label: 'TERMINÓ', width: 140, cellBuilder: (l) => Text(diaDe(l.terminada), style: AppTypography.body)),
        RisegColumn(label: 'POR QUÉ', cellBuilder: (l) => Text(l.motivoDeTermino ?? '', style: AppTypography.body)),
      ],
    ],
  );

  Widget _tablaDeInvitaciones() => RisegTableBase<InvitacionDeProveedor>(
    key: const Key('cumple-invitaciones'),
    loading: _cargando,
    rows: _invitaciones,
    actionsWidth: 120,
    rowActionsBuilder: widget.puedeGestionar && !_resueltas ? _menu : null,
    emptyState: RisegEmptyState(
      icon: Icons.mark_email_unread_outlined,
      title: _resueltas ? 'Nada todavía' : 'No hay invitaciones esperando',
      message: _resueltas
          ? 'Aquí quedan las que se aceptaron y las que retiraste.'
          : 'Las que mandes salen aquí hasta que el proveedor las acepte.',
    ),
    columns: [
      RisegColumn(label: 'PROVEEDOR', cellBuilder: (i) => NombreYDetalle(i.razonSocial, 'RFC ${i.rfc} · ${i.servicio}')),
      RisegColumn(label: 'CORREO', cellBuilder: (i) => Text(i.correo, style: AppTypography.body)),
      RisegColumn(label: 'ESTADOS', cellBuilder: (i) => Text(nombresDeEstados(i.estados), style: AppTypography.body)),
      RisegColumn(label: 'ESTADO', width: 130, cellBuilder: (i) => Align(alignment: Alignment.centerLeft, child: insigniaDeInvitacion(i.estado))),
      RisegColumn(
        label: _resueltas ? 'SE RESOLVIÓ' : 'VENCE',
        width: 130,
        cellBuilder: (i) => Text(diaDe(_resueltas ? i.resuelta : i.vence), style: AppTypography.body),
      ),
    ],
  );

  Widget _menu(InvitacionDeProveedor i) => RisegActionsMenu(
    menuKey: Key('cumple-invitacion-mas-${i.id}'),
    tooltip: 'Reenviar o retirar',
    texto: _ocupada == i.id ? '…' : 'Más',
    actions: [
      RisegMenuAction(
        key: const Key('cumple-reenviar'),
        label: 'Reenviar',
        icon: Icons.forward_to_inbox_outlined,
        onTap: () => _reenviar(i),
      ),
      RisegMenuAction(
        key: const Key('cumple-retirar'),
        label: 'Retirar',
        icon: Icons.cancel_schedule_send_outlined,
        destructive: true,
        onTap: () => _retirar(i),
      ),
    ],
  );
}

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart';
import '../modelos/firma.dart';
import 'firma_de_contratos.dart';
import 'piezas_de_cumple.dart';

/// Un contrato de un cliente, con el cliente al lado.
typedef ContratoDeUnCliente = ({LigaDeCumple cliente, EnvioAFirmar envio});

/// **CONTRATOS FIRMADOS** (firma de contratos, lado del proveedor), en Mis clientes: lo que tus
/// clientes te mandaron a firmar, en qué va, «Descargar» el firmado y «Entregar como mi
/// contrato», que lo vuelve tu entrega «contrato» del servicio y Cumple lo lee como cualquier otro.
class ContratosFirmados extends StatefulWidget {
  const ContratosFirmados({
    required this.repositorio,
    required this.empresaId,
    required this.clientes,
    this.puedeEntregar = true,
    this.abrir = abrirArchivo,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;

  /// Los vigentes; de un terminado ya no se le entrega nada.
  final List<LigaDeCumple> clientes;

  /// `cumple.entregas.capturar`.
  final bool puedeEntregar;

  /// Sólo para las pruebas.
  final void Function(ArchivoParaAbrir) abrir;

  @override
  State<ContratosFirmados> createState() => _ContratosFirmadosState();
}

class _ContratosFirmadosState extends State<ContratosFirmados> {
  List<ContratoDeUnCliente> _contratos = const [];
  bool _cargando = true;
  String? _aviso;
  final Set<String> _entregados = {};
  bool _ocupada = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ContratosFirmados antes) {
    super.didUpdateWidget(antes);
    final a = antes.clientes.map((c) => c.id).join(',');
    final b = widget.clientes.map((c) => c.id).join(',');
    if (a != b) _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _aviso = null;
    });
    final todos = <ContratoDeUnCliente>[];
    String? aviso;
    for (final c in widget.clientes) {
      final r = await widget.repositorio.contratosDelCliente(widget.empresaId, c.id);
      r.when(
        ok: (l) => todos.addAll([
          for (final e in l)
            if (!e.estado.esCancelado && e.estado != EstadoDelEnvio.borrador) (cliente: c, envio: e),
        ]),
        failure: (f) => aviso ??= MensajesHumanos.deEmpresa(f),
      );
    }
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _contratos = todos;
      _aviso = aviso;
    });
  }

  Future<void> _descargar(ContratoDeUnCliente c) async {
    setState(() => _ocupada = true);
    final r = await widget.repositorio.contratoFirmadoDelCliente(widget.empresaId, c.cliente.id, c.envio.id, c.envio.titulo);
    if (!mounted) return;
    setState(() => _ocupada = false);
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  Future<void> _entregar(ContratoDeUnCliente c) async {
    final si = await RisegDialog.showConfirmation(
      context: context,
      title: 'Entregar como mi contrato',
      message: 'El contrato firmado queda como tu contrato del servicio con ${c.cliente.clienteNombre}. '
          'Cumple lo lee como cualquier contrato que subes y ${c.cliente.clienteNombre} ve el resultado.',
      confirmLabel: 'Entregar',
      cancelLabel: 'Todavía no',
    );
    if (si != true || !mounted) return;
    setState(() => _ocupada = true);
    final r = await widget.repositorio.entregarComoMiContrato(widget.empresaId, c.cliente.id, c.envio.id);
    if (!mounted) return;
    setState(() => _ocupada = false);
    r.when(
      ok: (_) {
        setState(() => _entregados.add(c.envio.id));
        RisegFeedback.showSuccess(context, 'Listo. Ya es tu contrato del servicio; Cumple lo está leyendo.');
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mudo = AppTypography.caption.copyWith(color: context.colors.textMuted);
    return TemaDeCumple(
      child: RisegTarjeta(
        key: const Key('cumple-contratos-firmados'),
        titulo: 'Contratos firmados',
        nota: 'Los contratos que tus clientes te mandaron a firmar. Te llega un correo con el enlace para firmar cada uno.',
        hijo: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            if (_aviso case final a?) Text(a, style: mudo),
            RisegTableBase<ContratoDeUnCliente>(
              key: const Key('firma-contratos-del-proveedor'),
              loading: _cargando,
              rows: _contratos,
              emptyState: const RisegEmptyState(
                icon: Icons.draw_outlined,
                title: 'Ningún contrato por ahora',
                message: 'Cuando un cliente te mande un contrato a firmar, aparece aquí.',
              ),
              columns: [
                RisegColumn(label: 'CLIENTE', cellBuilder: (c) => NombreYDetalle(c.cliente.clienteNombre, c.cliente.servicio)),
                RisegColumn(
                  label: 'CONTRATO',
                  cellBuilder: (c) => NombreYDetalle(
                    c.envio.titulo,
                    c.envio.terminado != null ? 'Firmado el ${fechaCorta(c.envio.terminado!)}' : null,
                  ),
                ),
                RisegColumn(
                  label: 'EN QUÉ VA',
                  width: 190,
                  cellBuilder: (c) => Align(
                    alignment: Alignment.centerLeft,
                    child: RisegStatusBadge(label: c.envio.enQueVa, tone: tonoDelEnvio(c.envio.estado)),
                  ),
                ),
                RisegColumn(
                  label: '',
                  width: 360,
                  cellBuilder: (c) => c.envio.estado != EstadoDelEnvio.firmado
                      ? Text(
                          c.envio.estado == EstadoDelEnvio.enviado ? 'Firma con el enlace que te llegó por correo.' : '',
                          style: mudo,
                        )
                      : Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            RisegButton(
                              key: Key('firma-descargar-${c.envio.id}'),
                              label: 'Descargar',
                              icon: Icons.download_outlined,
                              size: RisegButtonSize.compact,
                              variant: RisegButtonVariant.secondary,
                              onPressed: _ocupada ? null : () => _descargar(c),
                            ),
                            if (widget.puedeEntregar)
                              _entregados.contains(c.envio.id)
                                  ? const RisegStatusBadge(label: 'Entregado', tone: RisegStatusTone.success)
                                  : RisegButton(
                                      key: Key('firma-entregar-${c.envio.id}'),
                                      label: 'Entregar como mi contrato',
                                      icon: Icons.assignment_turned_in_outlined,
                                      size: RisegButtonSize.compact,
                                      onPressed: _ocupada ? null : () => _entregar(c),
                                    ),
                          ],
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/conservacion.dart';
import '../modelos/cumple.dart';
import 'complementos_de_pago.dart';
import 'contrato_para_el_cliente.dart';
import 'cruce_del_proveedor.dart';
import 'documentos_del_proveedor.dart';
import 'fechas_del_proveedor.dart';
import 'lo_que_guardamos.dart';
import 'firma_de_contratos.dart';
import 'listas_del_sat_del_proveedor.dart';
import 'piezas_de_cumple.dart';

/// **LA FICHA DE UN PROVEEDOR** (CU-3): sus datos, desde cuándo está ligado, «Terminar»
/// con motivo y «El correo ya no sirve», que pide a SEVENTRA cambiarlo.
class FichaDeProveedorScreen extends StatefulWidget {
  const FichaDeProveedorScreen({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    required this.puedeGestionar,
    required this.alVolver,
    this.puedeMandarAFirmar = false,
    this.puedeEditarFechas = false,
    this.guardia,
    this.alConocerElNombre,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;
  final bool puedeGestionar;
  final VoidCallback alVolver;

  /// «Mandar contratos a firmar» (cumple.contratos.firmar).
  final bool puedeMandarAFirmar;

  /// Cambiar las fechas de este proveedor (cumple.fechas.editar, el Administrador).
  final bool puedeEditarFechas;

  /// El de la sesión, para el formulario de «Enviar a firmar».
  final GuardiaDeSalida? guardia;

  /// Para el rastro: «Proveedores › Vigentes › Vigilancia del Valle».
  final ValueChanged<String>? alConocerElNombre;

  @override
  State<FichaDeProveedorScreen> createState() => _FichaDeProveedorScreenState();
}

class _FichaDeProveedorScreenState extends State<FichaDeProveedorScreen> {
  /// CU-13: lo que guarda SEVENTRA, por `supplierFileId` (vacío si el servidor no lo manda).
  Map<String, ArchivoGuardado> _guardado = const {};
  LigaDeCumple? _liga;
  Failure? _fallo;
  bool _cargando = true;
  bool _ocupada = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final r = await widget.repositorio.proveedores(widget.empresaId);
    if (!mounted) return;

    setState(() {
      _cargando = false;
      r.when(
        ok: (l) => _liga = l.where((x) => x.id == widget.ligaId).firstOrNull,
        failure: (f) => _fallo = f,
      );
    });

    if (_liga case final l?) widget.alConocerElNombre?.call(l.proveedorNombre);
  }

  Future<void> _terminar(LigaDeCumple l) async {
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'Terminar con ${l.proveedorNombre}',
      etiquetaMotivo: '¿Por qué termina?',
      confirmarLabel: 'Terminar',
      cancelarLabel: 'No terminar',
      errorMotivoRequerido: 'Escribe por qué termina la liga.',
      advertencia: 'Su historia se queda, pero ya no le pides nada ni ves lo que suba después.',
      destructivo: true,
    );
    if (motivo == null || !mounted) return;

    setState(() => _ocupada = true);
    final r = await widget.repositorio.terminar(widget.empresaId, l.id, motivo: motivo);
    if (!mounted) return;
    setState(() => _ocupada = false);

    r.when(
      ok: (_) {
        RisegFeedback.showSuccess(context, 'Terminaste con ${l.proveedorNombre}. Lo ves en Terminados.');
        widget.alVolver();
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _correoNoSirve(LigaDeCumple l) async {
    var correo = '';
    var motivo = '';

    final pedido = await RisegDialog.showForm<bool>(
      context: context,
      title: 'El correo ya no sirve',
      confirmLabel: 'Pedir el cambio',
      cancelLabel: 'Cancelar',
      contentBuilder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          const Text(
            'SEVENTRA lo verifica con el proveedor y lo cambia. Mientras, sigue entrando con el de ahora.',
            style: AppTypography.body,
          ),
          RisegTextField(
            key: const Key('cumple-correo-nuevo'),
            label: 'Correo nuevo de la empresa',
            keyboardType: TextInputType.emailAddress,
            onChanged: (v) => correo = v,
          ),
          RisegTextField(
            key: const Key('cumple-correo-motivo'),
            label: '¿Por qué ya no sirve el de ahora?',
            onChanged: (v) => motivo = v,
          ),
        ],
      ),
      onConfirm: () async {
        if (!correo.contains('@') || motivo.trim().isEmpty) return null;
        return true;
      },
    );
    if (pedido != true || !mounted) return;

    final r = await widget.repositorio.pedirCambioDeCorreo(
      widget.empresaId,
      l.id,
      correoNuevo: correo,
      motivo: motivo,
    );
    if (!mounted) return;

    r.when(
      ok: (_) => RisegFeedback.showSuccess(context, 'Listo. SEVENTRA revisa el cambio y te avisa.'),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    if (_fallo case final f?) {
      return RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo cargar el proveedor',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      );
    }

    final l = _liga;
    if (l == null) {
      return RisegEmptyState(
        icon: Icons.search_off_outlined,
        title: 'Ese proveedor ya no está entre los vigentes',
        message: 'Puede que alguien haya terminado la liga. Búscalo en Terminados.',
        primaryAction: RisegButton(label: 'Volver a la lista', onPressed: widget.alVolver),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            FranjaDeCumple(
              titulo: l.proveedorNombre,
              detalle: [if (l.proveedorRfc case final r?) 'RFC $r', l.servicio].join(' · '),
              // BLANCO SOBRE LA FRANJA: el botón secundario es de tinta y ahí no se leía.
              accion: OutlinedButton.icon(
                onPressed: widget.alVolver,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Volver'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
              ),
            ),
            RisegTarjeta(
              titulo: 'La liga',
              hijo: Wrap(
                spacing: AppSpacing.xl,
                runSpacing: AppSpacing.md,
                children: [
                  _dato('Ligado desde', diaDe(l.desde)),
                  _dato('Servicio', l.servicio),
                  _dato('Estado', 'Vigente'),
                ],
              ),
            ),
            // AJUSTES DE CUMPLE (29-dic, imagen M4) · sus fechas, sus estados y lo que retiene el cliente.
            FechasDelProveedorTarjeta(
              key: ValueKey('fechas-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
              puedeCambiar: widget.puedeEditarFechas,
              guardia: widget.guardia,
            ),
            // 5B · la gente del servicio y su cruce del mes (imagen 11).
            CruceDelProveedor(
              key: ValueKey('cruce-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
              servicio: l.servicio,
            ),
            // CU-7A · lo que dicen del proveedor las listas del SAT (pantalla B).
            ListasDelSatDelProveedor(
              key: ValueKey('listas-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
            ),
            // CU-8B · el contrato cruzado (pantalla B) y la lista de trabajadores del mes.
            ElContratoDelProveedor(
              key: ValueKey('contrato-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
              puedeCambiarTolerancia: widget.puedeGestionar,
            ),
            // FIRMA DE CONTRATOS · mandar el contrato a firmar y ver en qué va (imágenes 1 y 3).
            FirmaDeContratos(
              key: ValueKey('firma-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
              proveedorNombre: l.proveedorNombre,
              puedeMandar: widget.puedeMandarAFirmar,
              guardia: widget.guardia,
            ),
            ListaDeTrabajadoresDelProveedor(
              key: ValueKey('lista-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
            ),
            // CU-4 · lo que entregó, mes por mes, y bajarlo.
            DocumentosDelProveedor(
              key: ValueKey('documentos-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
              guardado: _guardado,
            ),
            // REP (0134) · los complementos de pago de sus facturas PPD y el aviso si falta alguno.
            ComplementosDePagoTarjeta(
              key: ValueKey('rep-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
              delCliente: true,
            ),
            // CU-13 · hasta cuándo guarda SEVENTRA cada archivo, y bajarlo antes de que se borre.
            TarjetaDeGuardado(
              key: ValueKey('guardado-${l.id}'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: l.id,
              alCargar: (g) {
                final m = g.porArchivoDelProveedor;
                if (m.isNotEmpty) setState(() => _guardado = m);
              },
            ),
            if (widget.puedeGestionar)
              RisegTarjeta(
                titulo: 'Acciones',
                hijo: Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: [
                    RisegButton(
                      key: const Key('cumple-correo-no-sirve'),
                      label: 'El correo ya no sirve',
                      icon: Icons.mark_email_unread_outlined,
                      variant: RisegButtonVariant.secondary,
                      onPressed: _ocupada ? null : () => _correoNoSirve(l),
                    ),
                    RisegButton(
                      key: const Key('cumple-terminar'),
                      label: 'Terminar',
                      icon: Icons.link_off,
                      variant: RisegButtonVariant.danger,
                      loading: _ocupada,
                      onPressed: _ocupada ? null : () => _terminar(l),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dato(String nombre, String valor) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(nombre, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
      Text(valor, style: AppTypography.bodyStrong),
    ],
  );
}

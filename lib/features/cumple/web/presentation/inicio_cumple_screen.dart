import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/conservacion.dart';
import '../modelos/cumple.dart';
import '../modelos/estado_comercial.dart';
import '../modelos/semaforo.dart';
import 'aviso_de_conservacion.dart';
import 'lo_que_guardamos.dart';
import 'franja_del_plan.dart';
import 'piezas_de_cumple.dart';

/// **EL INICIO DE CUMPLE.** CU-3: cuántos proveedores hay ligados, cuántas invitaciones esperan
/// y cuántas vencieron; y, del lado del proveedor, cuántos clientes.
///
/// 5C (imagen 6 aprobada): del lado del cliente, arriba el semáforo — a cuántos puede pagar en
/// su siguiente día de pago, cuántos siguen en plazo y a cuántos no pagarles —, el aviso rojo
/// de quien no debe recibir su pago, la lista «¿Puedo pagar?» y los documentos de cada
/// proveedor.
///
/// CU-6 (imagen B aprobada): con «Ver importes y facturas», también los pesos — cuánto se debe
/// de las facturas, en total y de cada proveedor. Sin ese permiso se cuentan proveedores.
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
    this.alAbrirPagos,
    this.organizationId,
    this.esMaestro = false,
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

  /// 5C · la lista de pagos del día.
  final VoidCallback? alAbrirPagos;

  /// CU-10 · de quién es el plan de Cumple, para el aviso del cobro (imagen 7). Sin él no
  /// se pregunta.
  final String? organizationId;

  /// CU-10 · el aviso de «por vencer» sólo lo ve el Maestro; lo decide el portón.
  final bool esMaestro;

  @override
  State<InicioCumpleScreen> createState() => _InicioCumpleScreenState();
}

class _InicioCumpleScreenState extends State<InicioCumpleScreen> {
  int? _vigentes;
  int? _porAceptar;
  int? _vencidas;
  int? _clientes;
  SemaforoDelCliente? _semaforo;
  EstadoComercialDeCumple? _plan;
  ListaDeGuardado? _porBorrar;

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

    // CU-10 · el aviso del plan es del lado del cliente: el proveedor usa su plan sin costo.
    if (widget.veProveedores && widget.organizationId != null) {
      repo.estadoDelPlan(widget.organizationId!).then((r) {
        if (!mounted) return;
        r.when(ok: (e) => setState(() => _plan = e), failure: (_) {});
      });
    }

    // CU-13 · lo que se borrará pronto. Si falla, no se enseña nada: es un aviso, no un bloqueo.
    // Cliente: lo de sus proveedores (`/retention/expiring`). Proveedor: lo suyo (`/retention`).
    if (widget.veProveedores || widget.veClientes) {
      (widget.veProveedores ? repo.porBorrarPronto(id) : repo.loQueGuardamos(id)).then((r) {
        if (!mounted) return;
        r.when(ok: (p) => setState(() => _porBorrar = p), failure: (_) {});
      });
    }

    if (widget.veProveedores) {
      final ligas = await repo.proveedores(id);
      final invitaciones = await repo.invitaciones(id);
      final semaforo = await repo.semaforo(id);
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
        semaforo.when(ok: (s) => _semaforo = s, failure: (_) {});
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
  Widget build(BuildContext context) {
    final semaforo = _semaforo;
    final conSemaforo = widget.veProveedores && semaforo != null && semaforo.proveedores.isNotEmpty;

    return TemaDeCumple(
      child: Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            if (FranjaDelPlanDeCumple.textoPara(_plan, esMaestro: widget.esMaestro) != null)
              FranjaDelPlanDeCumple(estado: _plan, esMaestro: widget.esMaestro),
            if (conSemaforo)
              ..._delSemaforo(semaforo)
            else
              FranjaDeCumple(
                titulo: 'Hola, ${widget.empresaNombre}',
                detalle: 'Hoy es ${fechaCorta(DateTime.now())}. Esto es lo que tienes en Cumple.',
              ),
            if (_porBorrar case final p? when p.porBorrar.isNotEmpty)
              AvisoDeConservacion(
                porBorrar: p,
                delLadoDelCliente: widget.veProveedores,
                alVer: () => mostrarLoQueSeBorra(
                  context,
                  repositorio: widget.repositorio,
                  empresaId: widget.empresaId,
                  lista: p,
                  delLadoDelCliente: widget.veProveedores,
                ),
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
      ),
    );
  }

  List<Widget> _delSemaforo(SemaforoDelCliente s) {
    final total = s.proveedores.length;
    final verdes = s.cuantos(ColorDelSemaforo.verde);
    final amarillos = s.cuantos(ColorDelSemaforo.amarillo);
    final rojos = s.cuantos(ColorDelSemaforo.rojo);
    final enRojo = s.proveedores.where((p) => p.color == ColorDelSemaforo.rojo).toList();

    final partes = [
      if (amarillos > 0) amarillos == 1 ? '1 sigue en plazo' : '$amarillos siguen en plazo',
      if (rojos > 0) rojos == 1 ? 'a 1 no le pagues' : 'a $rojos no les pagues',
    ];

    return [
      FranjaDeCumple(
        key: const Key('cumple-semaforo-franja'),
        antetitulo: s.siguientePago == null ? 'Tus proveedores hoy' : 'Próximo pago: ${diaDePagoLargo(s.siguientePago!)}',
        titulo: verdes == total
            ? (total == 1 ? 'Puedes pagar a tu proveedor' : 'Puedes pagar a tus $total proveedores')
            : 'Puedes pagar a $verdes de tus $total proveedores',
        detalle: partes.isEmpty ? 'Todos tienen lo que detiene el pago al corriente.' : '${partes.join(' y ')}.',
        accion: widget.alAbrirPagos == null
            ? null
            : FilledButton.icon(
                key: const Key('cumple-semaforo-ver-pagos'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: ColoresDeCumple.verde,
                  iconColor: ColoresDeCumple.verde,
                ),
                onPressed: widget.alAbrirPagos,
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Ver pagos'),
              ),
        abajo: Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            CifraEnLaFranja(nombre: 'Listos para pagar', cifra: '$verdes'),
            CifraEnLaFranja(nombre: 'Todavía en plazo', cifra: '$amarillos'),
            CifraEnLaFranja(nombre: 'No pagar', cifra: '$rojos'),
            // El servidor cuenta sólo los que detienen el pago (`docsRequired`): el proveedor ve
            // todos los que se le piden, y sin decirlo las dos cifras no cuadraban (ronda 29-dic).
            CifraEnLaFranja(
              key: const Key('cumple-inicio-documentos-listos'),
              nombre: 'Listos de los que detienen el pago',
              cifra: '${s.documentosListos} de ${s.documentosPedidos}',
            ),
            if (s.conImportes)
              CifraEnLaFranja(
                key: const Key('cumple-inicio-por-pagar'),
                nombre: 'Por pagar de sus facturas',
                cifra: dineroEnPantalla(s.porPagar, 'MXN'),
              ),
          ],
        ),
      ),
      if (enRojo.isNotEmpty) _AvisoRojo(enRojo: enRojo, alVer: widget.alAbrirPagos),
      LayoutBuilder(
        builder: (context, c) {
          final lista = RisegTarjeta(hijo: _ListaDelSemaforo(s.proveedores));
          final barras = _DocumentosDeCadaProveedor(s.proveedores);
          if (c.maxWidth < 1000) return Column(spacing: AppSpacing.lg, children: [lista, barras]);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.lg,
            children: [Expanded(flex: 3, child: lista), Expanded(flex: 2, child: barras)],
          );
        },
      ),
    ];
  }
}

/// «No liberes el pago a …»: el primero en rojo, con su causa.
class _AvisoRojo extends StatelessWidget {
  const _AvisoRojo({required this.enRojo, this.alVer});

  final List<EstadoDeProveedor> enRojo;
  final VoidCallback? alVer;

  @override
  Widget build(BuildContext context) {
    final p = enRojo.first;
    final otros = enRojo.length - 1;
    const rojo = Color(0xFFB42318);
    return Container(
      key: const Key('cumple-semaforo-aviso-rojo'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: rojo, width: 2),
      ),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(color: Color(0xFFFDE6E6), borderRadius: AppRadius.mdRadius),
            child: const Icon(Icons.block, color: rojo),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  otros == 0 ? 'No liberes el pago a ${p.proveedor}' : 'No liberes el pago a ${p.proveedor} ni a $otros más',
                  style: AppTypography.bodyStrong,
                ),
                Text(
                  p.motivos.isEmpty ? 'Le falta lo que detiene el pago.' : p.motivos.first.texto,
                  style: AppTypography.body.copyWith(color: context.colors.textMuted),
                ),
              ],
            ),
          ),
          if (alVer case final v?) RisegButton(label: 'Ver detalle', onPressed: v),
        ],
      ),
    );
  }
}

/// PROVEEDOR · QUÉ PASA · ¿PUEDO PAGAR?
class _ListaDelSemaforo extends StatelessWidget {
  const _ListaDelSemaforo(this.proveedores);

  final List<EstadoDeProveedor> proveedores;

  @override
  Widget build(BuildContext context) {
    // Primero lo que no se paga, luego lo que espera, al final lo completo.
    final orden = [...proveedores]..sort((a, b) => b.color.index.compareTo(a.color.index));
    return RisegTableBase<EstadoDeProveedor>(
      key: const Key('cumple-semaforo-lista'),
      loading: false,
      rows: orden,
      emptyState: const RisegEmptyState(icon: Icons.groups_outlined, title: 'Sin proveedores', message: ''),
      columns: [
        RisegColumn(label: 'PROVEEDOR', cellBuilder: (p) => NombreYDetalle(p.proveedor, p.servicio)),
        RisegColumn(label: 'QUÉ PASA', cellBuilder: (p) => Text(p.quePasa, style: AppTypography.body)),
        if (proveedores.any((p) => p.porPagar != null))
          RisegColumn(
            label: 'POR PAGAR',
            width: 170,
            cellBuilder: (p) => switch (p.porPagar) {
              null => const Text('—'),
              final c => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(dineroEnPantalla(c, 'MXN'), style: AppTypography.bodyStrong),
                  Text(
                    switch (p.facturasAbiertas ?? 0) {
                      0 => 'Sin facturas por pagar',
                      1 => '1 factura',
                      final n => '$n facturas',
                    },
                    style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                  ),
                ],
              ),
            },
          ),
        RisegColumn(
          label: '¿PUEDO PAGAR?',
          width: 170,
          cellBuilder: (p) => Align(
            alignment: Alignment.centerLeft,
            child: InsigniaDelSemaforo(p.color, texto: p.pagoDetenido != null ? 'Detenido' : null),
          ),
        ),
      ],
    );
  }
}

/// Las barras de «Documentos de cada proveedor»: verde lo listo, amarillo lo que falta en
/// plazo, rojo lo que ya no.
class _DocumentosDeCadaProveedor extends StatelessWidget {
  const _DocumentosDeCadaProveedor(this.proveedores);

  final List<EstadoDeProveedor> proveedores;

  @override
  Widget build(BuildContext context) => RisegTarjeta(
    key: const Key('cumple-semaforo-documentos'),
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        const Text('Documentos de cada proveedor', style: AppTypography.heading3),
        for (final p in proveedores) _barra(context, p),
        const Divider(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Icon(Icons.info_outline, color: context.colors.textMuted),
            Expanded(
              child: Text(
                'Cumple te recomienda; tú decides y registras el pago. Cumple no mueve dinero.',
                style: AppTypography.caption.copyWith(color: context.colors.textMuted),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _barra(BuildContext context, EstadoDeProveedor p) {
    final total = p.documentosPedidos;
    final listos = p.documentosListos;
    final rojos = p.motivos.where((m) => m.color == ColorDelSemaforo.rojo && m.codigo != 'registro_repse' && m.codigo != 'lista_69b' && m.codigo != 'cruce_del_personal').length;
    final faltan = (total - listos).clamp(0, total);
    final enRojo = rojos.clamp(0, faltan);
    final enAmarillo = faltan - enRojo;
    return Row(
      spacing: AppSpacing.md,
      children: [
        Expanded(flex: 3, child: Text(p.proveedor, style: AppTypography.bodyStrong, overflow: TextOverflow.ellipsis)),
        Expanded(
          flex: 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 14,
              child: total == 0
                  ? SizedBox.expand(child: ColoredBox(color: context.colors.borderSubtle))
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (listos > 0) Expanded(flex: listos, child: ColoredBox(color: tintaDelSemaforo(ColorDelSemaforo.verde))),
                        if (enAmarillo > 0)
                          Expanded(flex: enAmarillo, child: ColoredBox(color: tintaDelSemaforo(ColorDelSemaforo.amarillo))),
                        if (enRojo > 0) Expanded(flex: enRojo, child: ColoredBox(color: tintaDelSemaforo(ColorDelSemaforo.rojo))),
                      ],
                    ),
            ),
          ),
        ),
        SizedBox(
          width: 64,
          child: Text(
            '$listos de $total',
            textAlign: TextAlign.right,
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ),
      ],
    );
  }
}

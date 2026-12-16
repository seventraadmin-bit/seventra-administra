import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/rechazo_del_servidor.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cobro_repositorio_http.dart';
import '../modelos/cobro.dart';

RisegStatusTone tonoDelCobro(EstadoDelCobro estado) => switch (estado) {
  EstadoDelCobro.vigente => RisegStatusTone.success,
  EstadoDelCobro.programada => RisegStatusTone.info,
  EstadoDelCobro.historica || EstadoDelCobro.cancelada => RisegStatusTone.neutral,
};

/// «Desde el 21/dic/2026» o «Del 1/jul/2026 al 20/dic/2026».
String fechasDelCobro(VigenciaDeCobro v) => v.fin == null
    ? 'Desde el ${fechaDeNegocioCorta(v.inicio)}'
    : 'Del ${fechaDeNegocioCorta(v.inicio)} al ${fechaDeNegocioCorta(v.fin!)}';

/// Abre el historial (Cobranza F1, imagen 6) y devuelve **cómo quedó todo si algo cambió**,
/// o nulo si sólo se miró.
Future<ConfiguracionDeCobro?> mostrarHistorialDeCobro(
  BuildContext context, {
  required CobroRepositorioHttp repositorio,
  required String empresaId,
  required String servicioId,
  required String subtitulo,
  required ConfiguracionDeCobro configuracion,
  required bool puedeCorregir,
  required GuardiaDeSalida guardia,
}) async {
  ConfiguracionDeCobro? ultima;

  await showDialog<void>(
    context: context,
    builder: (_) => _Historial(
      repositorio: repositorio,
      empresaId: empresaId,
      servicioId: servicioId,
      subtitulo: subtitulo,
      configuracion: configuracion,
      puedeCorregir: puedeCorregir,
      guardia: guardia,
      // SE AVISA EN CADA CAMBIO Y NO AL CERRAR: el cuadro también se cierra con Escape.
      alCambiar: (c) => ultima = c,
    ),
  );

  return ultima;
}

class _Historial extends StatefulWidget {
  const _Historial({
    required this.repositorio,
    required this.empresaId,
    required this.servicioId,
    required this.subtitulo,
    required this.configuracion,
    required this.puedeCorregir,
    required this.guardia,
    required this.alCambiar,
  });

  final CobroRepositorioHttp repositorio;
  final String empresaId;
  final String servicioId;
  final String subtitulo;
  final ConfiguracionDeCobro configuracion;
  final bool puedeCorregir;
  final GuardiaDeSalida guardia;
  final ValueChanged<ConfiguracionDeCobro> alCambiar;

  @override
  State<_Historial> createState() => _HistorialState();
}

class _HistorialState extends State<_Historial> {
  late ConfiguracionDeCobro _todo = widget.configuracion;
  bool _trabajando = false;

  VigenciaDeCobro? get _vigente =>
      _todo.vigencias.where((v) => v.estado == EstadoDelCobro.vigente).firstOrNull;

  bool get _hayProgramada =>
      _todo.vigencias.any((v) => v.estado == EstadoDelCobro.programada);

  Future<void> _hacer(
    Future<Result<ConfiguracionDeCobro>> Function() acto,
    String listo,
  ) async {
    setState(() => _trabajando = true);

    final resultado = await acto();

    if (!mounted) return;

    setState(() => _trabajando = false);

    resultado.when(
      ok: (todo) {
        setState(() => _todo = todo);
        widget.alCambiar(todo);
        RisegFeedback.showSuccess(context, listo);
      },
      failure: (f) => mostrarRechazoDelServidor(context, f),
    );
  }

  Future<void> _cancelar(VigenciaDeCobro v) async {
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: '¿Cancelar el cambio del ${fechaDeNegocioCorta(v.inicio)}?',
      etiquetaMotivo: 'Por qué se cancela',
      confirmarLabel: 'Cancelar el cambio',
      cancelarLabel: 'Dejarlo',
      errorMotivoRequerido: 'Escribe el motivo.',
      advertencia: 'Se sigue cobrando como hasta ahora. El cambio queda en el historial.',
    );

    if (motivo == null || !mounted) return;

    await _hacer(
      () => widget.repositorio.cancelar(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
        vigencia: v,
        motivo: motivo,
      ),
      'El cambio quedó cancelado.',
    );
  }

  Future<void> _observaciones(VigenciaDeCobro v) async {
    final texto = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Observaciones(vigencia: v, guardia: widget.guardia),
    );

    if (texto == null || !mounted) return;

    await _hacer(
      () => widget.repositorio.cambiarObservaciones(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
        vigencia: v,
        observaciones: texto.isEmpty ? null : texto,
      ),
      'Observaciones guardadas.',
    );
  }

  Future<void> _dejarDeCobrar(VigenciaDeCobro v) async {
    final dicho = await showDialog<({DiaDeNegocio dia, String motivo})>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DejarDeCobrar(vigencia: v, guardia: widget.guardia),
    );

    if (dicho == null || !mounted) return;

    await _hacer(
      () => widget.repositorio.dejarDeCobrar(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
        vigencia: v,
        ultimoDia: dicho.dia,
        motivo: dicho.motivo,
      ),
      'Se cobra hasta el ${fechaDeNegocioCorta(dicho.dia)}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final vigente = _vigente;

    return AlertDialog(
      backgroundColor: colors.surfaceSunken,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Historial de cómo se cobra'),
          Text(
            widget.subtitulo,
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
      content: SizedBox(
        width: 780,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final v in _todo.vigencias) ...[
                _tarjeta(v),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        if (widget.puedeCorregir && vigente != null)
          TextButton(
            key: const Key('cobro-dejar-de-cobrar'),
            style: TextButton.styleFrom(foregroundColor: colors.warning),
            // CON UN CAMBIO PROGRAMADO NO SE PUEDE, y se dice en vez de apagar el botón sin
            // explicación.
            onPressed: _trabajando
                ? null
                : _hayProgramada
                ? () => RisegFeedback.showError(
                    context,
                    'Hay un cambio programado. Cancélalo primero y después deja de cobrar.',
                  )
                : () => _dejarDeCobrar(vigente),
            child: const Text('Dejar de cobrar este servicio'),
          )
        else
          const SizedBox.shrink(),
        RisegButton(label: 'Cerrar', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }

  Widget _tarjeta(VigenciaDeCobro v) {
    final colors = context.colors;
    final gris = AppTypography.caption.copyWith(color: colors.textMuted);
    final seToca =
        widget.puedeCorregir &&
        (v.estado == EstadoDelCobro.vigente || v.estado == EstadoDelCobro.programada);

    return Opacity(
      opacity: v.viva ? 1 : 0.75,
      child: Container(
        key: Key('cobro-historial-${v.id}'),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: AppRadius.lgRadius,
          border: Border.all(
            color: v.estado == EstadoDelCobro.vigente
                ? colors.accent.withValues(alpha: 0.45)
                : colors.borderSubtle,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(fechasDelCobro(v), style: AppTypography.bodyStrong),
                      RisegStatusBadge(
                        label: v.estado.nombre,
                        tone: tonoDelCobro(v.estado),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(v.resumen, style: AppTypography.body),
                  if (v.laTerminaLaSiguiente && v.estado == EstadoDelCobro.vigente)
                    Text(
                      'Termina sola el día antes del cambio. Si lo cancelas, vuelve a quedar '
                      'sin fecha de fin.',
                      style: gris,
                    ),
                  if (v.motivoDeCancelacion case final m?) Text('Motivo: $m', style: gris),
                  if (v.observaciones case final o?) Text('Observaciones: $o', style: gris),
                  if (seToca)
                    TextButton(
                      key: Key('cobro-observaciones-${v.id}'),
                      onPressed: _trabajando ? null : () => _observaciones(v),
                      child: Text(
                        v.observaciones == null
                            ? 'Escribir observaciones'
                            : 'Cambiar las observaciones',
                      ),
                    ),
                ],
              ),
            ),
            if (seToca && v.estado == EstadoDelCobro.programada)
              RisegButton(
                key: Key('cobro-cancelar-${v.id}'),
                label: 'Cancelar este cambio',
                variant: RisegButtonVariant.secondary,
                onPressed: _trabajando ? null : () => _cancelar(v),
              ),
          ],
        ),
      ),
    );
  }
}

class _Observaciones extends StatefulWidget {
  const _Observaciones({required this.vigencia, required this.guardia});

  final VigenciaDeCobro vigencia;
  final GuardiaDeSalida guardia;

  @override
  State<_Observaciones> createState() => _ObservacionesState();
}

class _ObservacionesState extends State<_Observaciones>
    with DeclaraSuTrabajoSinGuardar<_Observaciones> {
  late final _texto = TextEditingController(text: widget.vigencia.observaciones);

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar =>
      _texto.text.trim() != (widget.vigencia.observaciones ?? '');

  @override
  String get queSePierde => 'las observaciones de cómo se cobra';

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Observaciones de cómo se cobra'),
    content: SizedBox(
      width: 480,
      child: RisegTextField(
        label: 'Observaciones',
        controller: _texto,
        autofocus: true,
        maxLines: 4,
        inputFormatters: [LengthLimitingTextInputFormatter(2000)],
        onChanged: (_) => setState(() {}),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: hayCambiosSinGuardar
            ? () => Navigator.of(context).pop(_texto.text.trim())
            : null,
        child: const Text('Guardar'),
      ),
    ],
  );
}

class _DejarDeCobrar extends StatefulWidget {
  const _DejarDeCobrar({required this.vigencia, required this.guardia});

  final VigenciaDeCobro vigencia;
  final GuardiaDeSalida guardia;

  @override
  State<_DejarDeCobrar> createState() => _DejarDeCobrarState();
}

class _DejarDeCobrarState extends State<_DejarDeCobrar>
    with DeclaraSuTrabajoSinGuardar<_DejarDeCobrar> {
  final _motivo = TextEditingController();
  DiaDeNegocio? _dia;
  bool _mostrarFaltas = false;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar => _dia != null || _motivo.text.trim().isNotEmpty;

  @override
  String get queSePierde => 'el último día en que se cobra el servicio';

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  String? get _errorDelDia {
    final dia = _dia;
    final inicio = widget.vigencia.inicio;

    if (dia == null) return 'Falta el último día en que se cobra.';

    return dia.diasDesde(inicio) < 0
        ? 'Se cobra así desde el ${fechaDeNegocioCorta(inicio)}: no puede terminar antes.'
        : null;
  }

  void _confirmar() {
    if (_errorDelDia != null || _motivo.text.trim().isEmpty) {
      setState(() => _mostrarFaltas = true);
      return;
    }

    Navigator.of(context).pop((dia: _dia!, motivo: _motivo.text.trim()));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('¿Dejar de cobrar este servicio?'),
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'No termina el servicio ni cambia sus precios: sólo dice hasta cuándo se cobra '
            'así. Después se puede volver a cobrar con «Cambiar desde una fecha».',
            style: AppTypography.body,
          ),
          const SizedBox(height: AppSpacing.md),
          RisegDateField(
            key: const Key('cobro-ultimo-dia'),
            label: 'Último día en que se cobra',
            value: _dia?.comoFechaLocal,
            errorText: _mostrarFaltas ? _errorDelDia : null,
            helperText: 'Ese día todavía se cobra.',
            onChanged: (v) => setState(() => _dia = DiaDeNegocio.deFechaLocal(v)),
          ),
          const SizedBox(height: AppSpacing.md),
          RisegTextField(
            key: const Key('cobro-motivo-de-cierre'),
            label: 'Motivo',
            controller: _motivo,
            errorText: _mostrarFaltas && _motivo.text.trim().isEmpty
                ? 'Escribe el motivo.'
                : null,
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Seguir cobrando'),
      ),
      FilledButton(
        key: const Key('cobro-confirmar-cierre'),
        onPressed: _confirmar,
        child: const Text('Dejar de cobrar'),
      ),
    ],
  );
}

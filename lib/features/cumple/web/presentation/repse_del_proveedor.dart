import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/repse.dart';
import 'piezas_de_cumple.dart';

/// El amarillo de los avisos de Cumple (el mismo de «Mis clientes»).
const _ambar = Color(0xFF8A6100);

/// Cómo se dice cada estado del REPSE, para el cliente y para el proveedor.
({String etiqueta, RisegStatusTone tono, String detalle}) estadoDelRepse(
  String estado, {
  String? folio,
  DateTime? valeHasta,
}) {
  final hasta = valeHasta == null ? '' : ', vale hasta el ${fechaCorta(valeHasta)}';
  return switch (estado) {
    'vigente' => (
      etiqueta: 'Vigente',
      tono: RisegStatusTone.success,
      detalle: folio == null ? 'Vigente$hasta.' : 'Folio $folio$hasta.',
    ),
    'por_confirmar' => (
      etiqueta: 'Por confirmar',
      tono: RisegStatusTone.warning,
      detalle: 'El padrón no lo muestra vigente; SEVENTRA lo está confirmando. No detiene el pago.',
    ),
    'vencido' => (
      etiqueta: 'Vencido',
      tono: RisegStatusTone.error,
      detalle: valeHasta == null
          ? 'Venció según el padrón. Detiene el pago hasta que el padrón muestre la renovación.'
          : 'Venció el ${fechaCorta(valeHasta)}. Detiene el pago hasta que el padrón muestre la renovación.',
    ),
    'cancelado' => (
      etiqueta: 'Cancelado',
      tono: RisegStatusTone.error,
      detalle: 'La Secretaría del Trabajo lo canceló. Detiene el pago.',
    ),
    'no_encontrado' => (
      etiqueta: 'No aparece',
      tono: RisegStatusTone.error,
      detalle: 'SEVENTRA confirmó que no aparece en el padrón. Detiene el pago.',
    ),
    _ => (
      etiqueta: 'Sin revisar',
      tono: RisegStatusTone.neutral,
      detalle: 'Todavía no se revisa su constancia del REPSE.',
    ),
  };
}

/// «consultado en el padrón el …» o «revisado por SEVENTRA el …».
String? cuandoSeRevisoElRepse(String? fuente, DateTime? cuando) {
  if (cuando == null) return null;
  return fuente == 'revisor'
      ? 'Revisado por SEVENTRA el ${fechaCorta(cuando)}'
      : 'Consultado en el padrón el ${fechaCorta(cuando)}';
}

/// **TU REPSE** (CU-7B, pantalla A), del lado del proveedor, en «Mis clientes»: su registro
/// según el padrón de la Secretaría del Trabajo y con qué actividad presta cada servicio.
/// Cumple sugiere una actividad, pero la elige el proveedor.
class TuRepse extends StatefulWidget {
  const TuRepse({required this.repositorio, required this.empresaId, this.alCambiar, super.key});

  final CumpleRepositorioHttp repositorio;
  final String empresaId;

  /// Al elegir una actividad: el color con el cliente puede cambiar.
  final VoidCallback? alCambiar;

  @override
  State<TuRepse> createState() => _TuRepseState();
}

class _TuRepseState extends State<TuRepse> {
  MiRepse? _repse;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(TuRepse antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);
    final r = await widget.repositorio.miRepse(widget.empresaId);
    if (!mounted) return;
    setState(() => r.when(ok: (x) => _repse = x, failure: (f) => _fallo = f));
  }

  Future<void> _elegir(ServicioConActividad s, MiRepse repse) async {
    final opciones = repse.vigentes;
    var elegida = s.actividadSigue ? s.actividadId : s.sugerida?.id;

    final id = await RisegDialog.showForm<String>(
      context: context,
      title: 'Actividad de «${s.servicio}»',
      confirmLabel: 'Guardar',
      cancelLabel: 'Cancelar',
      contentBuilder: (_) => StatefulBuilder(
        builder: (context, cambiar) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Text(
              '${s.cliente} te pide decir con qué actividad de tu REPSE prestas este servicio. '
              'Si ninguna lo cubre, tu registro no ampara ese servicio: amplíalo en el portal del REPSE.',
              style: AppTypography.body,
            ),
            for (final a in opciones)
              InkWell(
                key: Key('cumple-repse-opcion-${a.id}'),
                onTap: () => cambiar(() => elegida = a.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    spacing: AppSpacing.sm,
                    children: [
                      Icon(
                        elegida == a.id ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: elegida == a.id ? Theme.of(context).colorScheme.primary : context.colors.textMuted,
                      ),
                      Expanded(child: Text(a.descripcion, style: AppTypography.body)),
                      if (s.sugerida?.id == a.id)
                        const RisegStatusBadge(label: 'Sugerida', tone: RisegStatusTone.info),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      onConfirm: () async => elegida,
    );
    if (id == null || !mounted) return;

    final r = await widget.repositorio.elegirActividad(widget.empresaId, s.ligaId, id);
    if (!mounted) return;
    r.when(
      ok: (_) {
        RisegFeedback.showSuccess(context, 'Listo. Tu cliente ya ve la actividad de este servicio.');
        _cargar();
        widget.alCambiar?.call();
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(child: _tarjeta());

  Widget _tarjeta() => RisegTarjeta(
    key: const Key('cumple-tu-repse'),
    titulo: 'Tu REPSE',
    hijo: switch ((_fallo, _repse)) {
      (final Failure f, _) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo cargar tu REPSE',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (_, null) => const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: Center(child: CircularProgressIndicator()),
      ),
      (_, final MiRepse r) => _contenido(r),
    },
  );

  Widget _contenido(MiRepse r) {
    final e = estadoDelRepse(r.estado, folio: r.folio, valeHasta: r.valeHasta);
    final cuando = cuandoSeRevisoElRepse(r.fuente, r.consultado);
    final conActividades = r.vigentes.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(
          r.padronEncendido
              ? 'Según el padrón de la Secretaría del Trabajo. Cumple lo consulta cada semana y antes de cada pago.'
              : 'Lo revisa SEVENTRA con el padrón de la Secretaría del Trabajo cuando subes tu constancia.',
          style: AppTypography.body.copyWith(color: context.colors.textMuted),
        ),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RisegStatusBadge(key: const Key('cumple-tu-repse-estado'), label: e.etiqueta, tone: e.tono),
            Text(e.detalle, style: AppTypography.body),
            if (cuando != null)
              Text(cuando, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
          ],
        ),
        if (r.vencePronto && r.valeHasta != null)
          Text(
            'Tu registro vence el ${fechaCorta(r.valeHasta!)}. Renuévalo en el portal del REPSE; '
            'cuando el padrón lo muestre renovado, Cumple lo toma solo.',
            key: const Key('cumple-tu-repse-vence'),
            style: AppTypography.body.copyWith(color: _ambar),
          ),
        if (conActividades && r.servicios.isNotEmpty)
          RisegTableBase<ServicioConActividad>(
            key: const Key('cumple-tu-repse-servicios'),
            loading: false,
            rows: r.servicios,
            emptyState: const SizedBox.shrink(),
            columns: [
              RisegColumn(
                label: 'SERVICIO',
                cellBuilder: (s) => NombreYDetalle(s.servicio, s.cliente),
              ),
              RisegColumn(
                label: 'ACTIVIDAD DEL REPSE CON QUE LO PRESTAS',
                cellBuilder: (s) => Column(
                  key: Key('cumple-tu-repse-${s.ligaId}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    if (!s.porElegir)
                      Text(s.actividad ?? '', style: AppTypography.body)
                    else ...[
                      Text(
                        s.actividadId == null
                            ? '${s.cliente} te pide decir con qué actividad lo prestas.'
                            : 'La actividad que elegiste ya no sale en el padrón: elige otra.',
                        style: AppTypography.body.copyWith(color: _ambar),
                      ),
                      if (s.sugerida case final a?)
                        Text(
                          'Cumple sugiere: «${a.descripcion}»',
                          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                        ),
                    ],
                  ],
                ),
              ),
              RisegColumn(
                label: '',
                width: 190,
                cellBuilder: (s) => Align(
                  alignment: Alignment.centerLeft,
                  child: s.porElegir
                      ? RisegButton(
                          key: Key('cumple-tu-repse-elegir-${s.ligaId}'),
                          label: 'Elegir actividad',
                          onPressed: () => _elegir(s, r),
                        )
                      : TextButton(
                          key: Key('cumple-tu-repse-cambiar-${s.ligaId}'),
                          onPressed: () => _elegir(s, r),
                          child: const Text('Cambiar'),
                        ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// El renglón del REPSE en «Revisado en las fuentes oficiales» (pantalla B), del lado del cliente.
class RenglonDelRepse extends StatelessWidget {
  const RenglonDelRepse({required this.repse, super.key});

  /// Nulo: no se pudo consultar (la tarjeta sigue con las listas del SAT).
  final RepseDelProveedor? repse;

  @override
  Widget build(BuildContext context) {
    final r = repse;
    final e = r == null
        ? (etiqueta: 'No se pudo cargar', tono: RisegStatusTone.neutral, detalle: 'Intenta de nuevo en un momento.')
        : estadoDelRepse(r.estado, folio: r.folio, valeHasta: r.valeHasta);
    final muted = AppTypography.caption.copyWith(color: context.colors.textMuted);

    return Container(
      key: const Key('cumple-lista-repse'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: context.colors.borderSubtle))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          const Expanded(flex: 3, child: NombreYDetalle('REPSE', 'Secretaría del Trabajo')),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                RisegStatusBadge(label: e.etiqueta, tone: e.tono),
                Text(e.detalle, style: muted),
                if (r != null && r.vencePronto && r.valeHasta != null)
                  Text('Vence el ${fechaCorta(r.valeHasta!)}: ya se le avisó.', style: muted.copyWith(color: _ambar)),
                if (r?.actividad case final a?)
                  Text('Actividad para este servicio: $a', style: AppTypography.caption),
                if (r != null && r.faltaActividad)
                  Text(
                    'Todavía no dice con qué actividad de su REPSE presta este servicio.',
                    style: muted.copyWith(color: _ambar),
                  ),
              ],
            ),
          ),
          SizedBox(width: 190, child: Text(cuandoSeRevisoElRepse(r?.fuente, r?.consultado) ?? '', style: muted)),
        ],
      ),
    );
  }
}

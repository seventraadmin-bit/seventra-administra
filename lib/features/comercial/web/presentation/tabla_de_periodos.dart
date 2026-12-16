import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cobro_repositorio_http.dart';
import '../modelos/cobro.dart';
import 'caja_de_aviso.dart';

/// **Los doce periodos con sus fechas** (Cobranza F1, imagen 3). El aviso va debajo de la
/// fecha que lo lleva, y la fecha no se mueve.
class TablaDePeriodos extends StatelessWidget {
  const TablaDePeriodos({required this.vista, super.key});

  final PeriodosDeCobro vista;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final encabezado = AppTypography.label.copyWith(color: colors.textMuted);

    Widget celda(Widget hijo, {double ancho = 150}) => SizedBox(
      width: ancho,
      child: Padding(padding: const EdgeInsets.all(AppSpacing.xs), child: hijo),
    );

    return LayoutBuilder(
      builder: (context, caja) {
        // CON MUCHOS PASOS NO SE APRIETAN: la tabla se desplaza de lado.
        final columnas = vista.etapas.length;
        final disponible = math.max(0.0, caja.maxWidth - 2 - AppSpacing.sm * 2);
        final ancho = math.max(130.0, (disponible - 240) / math.max(1, columnas));

        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: AppRadius.lgRadius,
            border: Border.all(color: colors.borderSubtle),
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    celda(Text('PERIODO', style: encabezado), ancho: 240),
                    for (final e in vista.etapas)
                      celda(Text(e.etiqueta.toUpperCase(), style: encabezado), ancho: ancho),
                  ],
                ),
                for (final p in vista.periodos)
                  Container(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: colors.borderSubtle)),
                    ),
                    child: Row(
                      children: [
                        celda(
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: fechaDeNegocioCorta(p.inicio),
                                  style: AppTypography.bodyStrong,
                                ),
                                TextSpan(text: ' al ${fechaDeNegocioCorta(p.fin)}'),
                              ],
                            ),
                            style: AppTypography.body,
                          ),
                          ancho: 240,
                        ),
                        for (final f in p.fechas)
                          celda(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.fecha == null ? '—' : fechaDeNegocioCorta(f.fecha!),
                                  style: AppTypography.body,
                                ),
                                if (f.aviso case final aviso?)
                                  Text(
                                    aviso,
                                    style: AppTypography.caption.copyWith(
                                      color: colors.warning,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                            ancho: ancho,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Lo que se dice debajo de la tabla, siempre igual.
class NotaDeQueNoSeMueven extends StatelessWidget {
  const NotaDeQueNoSeMueven({super.key});

  @override
  Widget build(BuildContext context) => const CajaDeAviso(
    tono: TonoDeAviso.info,
    mensaje:
        'Las fechas en festivo o fin de semana no se mueven: son recordatorios. Si un mes '
        'cambia, se ajusta ese documento y no la regla.',
  );
}

/// «Ver los próximos 12 periodos», desde la ficha. Sólo se lee.
Future<void> mostrarPeriodosDeCobro(
  BuildContext context, {
  required CobroRepositorioHttp repositorio,
  required String empresaId,
  required String servicioId,
  required String vigenciaId,
  required String subtitulo,
}) => showDialog<void>(
  context: context,
  builder: (_) => _Periodos(
    repositorio: repositorio,
    empresaId: empresaId,
    servicioId: servicioId,
    vigenciaId: vigenciaId,
    subtitulo: subtitulo,
  ),
);

class _Periodos extends StatefulWidget {
  const _Periodos({
    required this.repositorio,
    required this.empresaId,
    required this.servicioId,
    required this.vigenciaId,
    required this.subtitulo,
  });

  final CobroRepositorioHttp repositorio;
  final String empresaId;
  final String servicioId;
  final String vigenciaId;
  final String subtitulo;

  @override
  State<_Periodos> createState() => _PeriodosState();
}

class _PeriodosState extends State<_Periodos> {
  PeriodosDeCobro? _vista;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);

    final leidos = await widget.repositorio.periodos(
      empresaId: widget.empresaId,
      servicioId: widget.servicioId,
      vigenciaId: widget.vigenciaId,
    );

    if (!mounted) return;

    leidos.when(
      ok: (v) => setState(() => _vista = v),
      failure: (f) => setState(() => _fallo = f),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Los próximos 12 periodos'),
        Text(
          widget.subtitulo,
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    ),
    content: SizedBox(
      width: 860,
      child: SingleChildScrollView(
        child: switch ((_vista, _fallo)) {
          (final vista?, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TablaDePeriodos(vista: vista),
              const SizedBox(height: AppSpacing.md),
              const NotaDeQueNoSeMueven(),
            ],
          ),
          (_, final fallo?) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(MensajesHumanos.deMutacion(fallo), style: AppTypography.body),
              const SizedBox(height: AppSpacing.sm),
              RisegButton(
                label: 'Intentar de nuevo',
                variant: RisegButtonVariant.secondary,
                onPressed: _cargar,
              ),
            ],
          ),
          _ => const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
      ),
    ),
    actions: [
      RisegButton(label: 'Cerrar', onPressed: () => Navigator.of(context).pop()),
    ],
  );
}

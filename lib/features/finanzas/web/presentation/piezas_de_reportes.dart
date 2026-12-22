/// **REPORTES 13B** — las piezas que comparten el General y las vistas de Finanzas: el periodo,
/// los botones de PDF y Excel, las cifras, la gráfica de seis meses, «En qué se fue» y los
/// avisos de «Para que lo veas».
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/reportes_del_periodo.dart';
import 'piezas_de_documento.dart';

/// Verde lo que entra, naranja lo que sale: los mismos de la gráfica del Inicio.
const colorDeLoQueEntra = Color(0xFF1E7F45);
const colorDeLoQueSale = Color(0xFFC8643B);

/// «23.6 %», «−4.0 %». Nulo es «—».
String parteEnPantalla(double? p, {bool conSigno = false}) {
  if (p == null) return '—';

  final texto = p.abs().toStringAsFixed(1);
  final signo = p < 0 ? '−' : (conSigno && p > 0 ? '+' : '');

  return '$signo$texto %';
}

/// «Este mes · Mes anterior · Últimos 30 días · Este año · Elegir», y a la derecha lo que abarca.
class BarraDePeriodo extends StatelessWidget {
  const BarraDePeriodo({
    required this.pedido,
    required this.etiqueta,
    required this.alElegir,
    this.hoy,
    super.key,
  });

  final PeriodoPedido pedido;

  /// «1 al 22 de diciembre de 2026», cuando el servidor ya contestó.
  final String? etiqueta;

  final ValueChanged<PeriodoPedido> alElegir;

  /// Para las pruebas.
  final DiaDeNegocio? hoy;

  Future<void> _elegirFechas(BuildContext context) async {
    final hoy = this.hoy ?? DiaDeNegocio.hoy();
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime(hoy.anio - 5),
      lastDate: hoy.comoFechaLocal,
      initialDateRange: switch ((pedido.desde, pedido.hasta)) {
        (final d?, final h?) => DateTimeRange(start: d.comoFechaLocal, end: h.comoFechaLocal),
        _ => DateTimeRange(start: DateTime(hoy.anio, hoy.mes), end: hoy.comoFechaLocal),
      },
      helpText: 'Elige del día al día',
      saveText: 'Ver',
      cancelText: 'Cancelar',
    );

    if (rango == null) return;

    alElegir(
      PeriodoPedido(
        PeriodoElegible.elegir,
        DiaDeNegocio.deFechaLocal(rango.start),
        DiaDeNegocio.deFechaLocal(rango.end),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Segmentos(
          children: [
            for (final p in PeriodoElegible.values)
              Segmento(
                key: Key('reporte-periodo-${p.codigo}'),
                texto: p.nombre,
                marcado: p == pedido.clave && p != PeriodoElegible.elegir,
                alPulsar: p == PeriodoElegible.elegir
                    ? () => _elegirFechas(context)
                    : () => alElegir(PeriodoPedido(p)),
              ),
          ],
        ),
        Container(
          key: const Key('reporte-periodo-etiqueta'),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          decoration: BoxDecoration(
            color: pedido.clave == PeriodoElegible.elegir ? colors.accent.withValues(alpha: 0.08) : colors.surface,
            borderRadius: AppRadius.mdRadius,
            border: Border.all(
              color: pedido.clave == PeriodoElegible.elegir ? colors.accent : colors.borderSubtle,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.xs,
            children: [
              Icon(Icons.calendar_today_outlined, size: 16, color: colors.textMuted),
              Text(etiqueta ?? '…', style: AppTypography.body),
            ],
          ),
        ),
      ],
    );
  }
}

/// «Excel» y «Descargar PDF», a la derecha de los filtros.
class BotonesDeDescarga extends StatelessWidget {
  const BotonesDeDescarga({
    required this.alBajar,
    required this.bajando,
    this.prefijo = 'reportes',
    super.key,
  });

  /// Nulo mientras no hay nada que bajar. `true` es el PDF.
  final void Function(bool pdf)? alBajar;

  /// Cuál se está bajando: `true` el PDF, `false` el Excel.
  final bool? bajando;

  final String prefijo;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: AppSpacing.sm,
    children: [
      RisegButton(
        key: Key('$prefijo-excel'),
        label: 'Excel',
        icon: Icons.grid_on_outlined,
        variant: RisegButtonVariant.ghost,
        loading: bajando == false,
        onPressed: alBajar == null || bajando != null ? null : () => alBajar!(false),
      ),
      RisegButton(
        key: Key('$prefijo-pdf'),
        label: 'Descargar PDF',
        icon: Icons.picture_as_pdf_outlined,
        loading: bajando == true,
        onPressed: alBajar == null || bajando != null ? null : () => alBajar!(true),
      ),
    ],
  );
}

/// Una tarjeta blanca de cifra: ícono en su cuadro, título, número grande y una nota.
class CifraDeReporte extends StatelessWidget {
  const CifraDeReporte({
    required this.icono,
    required this.tono,
    required this.titulo,
    required this.valor,
    required this.nota,
    this.tonoDeLaNota,
    super.key,
  });

  final IconData icono;
  final Color tono;
  final String titulo;
  final String valor;
  final String nota;

  /// La nota en verde o en rojo: «↑ 6.6 % contra noviembre».
  final Color? tonoDeLaNota;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tono.withValues(alpha: 0.12),
                  borderRadius: const BorderRadius.all(Radius.circular(12)),
                ),
                child: Icon(icono, color: tono, size: 20),
              ),
              Expanded(child: Text(titulo, style: AppTypography.body.copyWith(color: colors.textMuted))),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: AppTypography.heading1.copyWith(fontSize: 28, fontFeatures: AppTypography.dataFeatures),
            ),
          ),
          Text(
            nota,
            style: AppTypography.caption.copyWith(
              color: tonoDeLaNota ?? colors.textMuted,
              fontWeight: tonoDeLaNota == null ? null : FontWeight.w600,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Tantas columnas como quepan, de al menos [minimo] de ancho.
Widget enColumnas(List<Widget> hijos, {double minimo = 230, double separacion = AppSpacing.md}) =>
    LayoutBuilder(
      builder: (context, caja) {
        final cuantas = math.max(1, math.min(hijos.length, (caja.maxWidth + separacion) ~/ (minimo + separacion)));
        final filas = <Widget>[];

        for (var i = 0; i < hijos.length; i += cuantas) {
          final suyos = hijos.sublist(i, math.min(i + cuantas, hijos.length));
          filas.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: separacion,
                children: [
                  for (final h in suyos) Expanded(child: h),
                  for (var j = suyos.length; j < cuantas; j++) const Expanded(child: SizedBox.shrink()),
                ],
              ),
            ),
          );
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: separacion, children: filas);
      },
    );

/// «Los últimos seis meses»: verde lo que entró, naranja lo que salió. Al pasar encima, el mes.
class BarrasDeMeses extends StatelessWidget {
  const BarrasDeMeses({required this.meses, super.key});

  final List<MesDeLaGrafica> meses;

  static const _alto = 220.0;
  static const _corto = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mayor = math.max(1, meses.fold(0, (m, x) => math.max(m, math.max(x.entroMenores, x.salioMenores))));

    Widget barra(int menores, Color color) => Expanded(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FractionallySizedBox(
          widthFactor: 0.78,
          child: Container(
            height: menores <= 0 ? 0 : math.max(3, _alto * menores / mayor),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            ),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Container(
          key: const Key('reporte-seis-meses'),
          height: _alto,
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final m in meses)
                Expanded(
                  child: Tooltip(
                    message:
                        '${_corto[m.mes.mes - 1]} ${m.mes.anio}\n'
                        'Entró ${importeEnPantalla(m.entroMenores)}\n'
                        'Salió ${importeEnPantalla(m.salioMenores)}',
                    child: Container(
                      color: Colors.transparent,
                      height: _alto,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: 6,
                        children: [barra(m.entroMenores, colorDeLoQueEntra), barra(m.salioMenores, colorDeLoQueSale)],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Row(
          children: [
            for (final m in meses)
              Expanded(
                child: Text(
                  _corto[m.mes.mes - 1],
                  textAlign: TextAlign.center,
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// La leyenda «■ Entró ■ Salió», para el título de la gráfica.
class LeyendaEntraSale extends StatelessWidget {
  const LeyendaEntraSale({super.key});

  @override
  Widget build(BuildContext context) {
    Widget una(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        Text(t),
      ],
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.md,
      children: [una(colorDeLoQueEntra, 'Entró'), una(colorDeLoQueSale, 'Salió')],
    );
  }
}

/// «En qué se fue»: cada parte con su barra y su importe.
class BarrasDeParte extends StatelessWidget {
  const BarrasDeParte({
    required this.partes,
    required this.vacio,
    this.color = colorDeLoQueSale,
    this.enTexto = importeEnPantalla,
    this.colorDe,
    super.key,
  });

  final List<MontoConParte> partes;
  final String vacio;
  final Color color;

  /// Cómo se escribe cada valor: un importe, o «2 personas» cuando se cuentan cosas.
  final String Function(int) enTexto;

  /// Un color propio para alguna barra («Dañado» en rojo); nulo usa [color].
  final Color? Function(MontoConParte)? colorDe;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (partes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Text(vacio, style: AppTypography.body.copyWith(color: colors.textMuted)),
      );
    }

    final mayor = math.max(1, partes.fold(0, (m, p) => math.max(m, p.menores)));

    return Column(
      children: [
        for (final p in partes)
          Tooltip(
            message: parteEnPantalla(p.parte),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Row(
                spacing: AppSpacing.md,
                children: [
                  Expanded(flex: 5, child: Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Expanded(
                    flex: 4,
                    child: ClipRRect(
                      borderRadius: AppRadius.fullRadius,
                      child: Stack(
                        children: [
                          Container(height: 10, color: colors.surfaceSunken),
                          FractionallySizedBox(
                            widthFactor: math.max(p.menores / mayor, 0.04),
                            child: Container(height: 10, color: colorDe?.call(p) ?? color),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 130,
                    child: Text(
                      enTexto(p.menores),
                      textAlign: TextAlign.right,
                      style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Una tabla de «Categoría · Monto · Parte», como en g13-6.
class TablaDeParte extends StatelessWidget {
  const TablaDeParte({required this.titulo, required this.partes, required this.vacio, super.key});

  final String titulo;
  final List<MontoConParte> partes;
  final String vacio;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cabeza = AppTypography.caption.copyWith(
      color: colors.textMuted,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
    );

    if (partes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Text(vacio, style: AppTypography.body.copyWith(color: colors.textMuted)),
      );
    }

    Widget fila(List<Widget> celdas, {bool linea = true}) => Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        border: linea ? Border(bottom: BorderSide(color: colors.borderSubtle)) : null,
      ),
      child: Row(children: celdas),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        fila([
          Expanded(child: Text(titulo.toUpperCase(), style: cabeza)),
          SizedBox(width: 150, child: Text('MONTO', textAlign: TextAlign.right, style: cabeza)),
          SizedBox(width: 80, child: Text('PARTE', textAlign: TextAlign.right, style: cabeza)),
        ]),
        for (final (i, p) in partes.indexed)
          fila(linea: i < partes.length - 1, [
            Expanded(child: Text(p.nombre)),
            SizedBox(
              width: 150,
              child: Text(
                importeEnPantalla(p.menores),
                textAlign: TextAlign.right,
                style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
              ),
            ),
            SizedBox(width: 80, child: Text(parteEnPantalla(p.parte), textAlign: TextAlign.right)),
          ]),
      ],
    );
  }
}

/// Un aviso de «Para que lo veas»: verde lo bueno, ámbar lo que conviene revisar.
class AvisoEnReporte extends StatelessWidget {
  const AvisoEnReporte({required this.aviso, this.alVer, super.key});

  final AvisoDelReporte aviso;
  final VoidCallback? alVer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (fondo, borde, tinta, icono) = aviso.bien
        ? (colors.successBg, colors.success.withValues(alpha: 0.35), colors.success, Icons.trending_up)
        : (
            colors.warningBg,
            colors.warning.withValues(alpha: 0.35),
            colors.warning,
            aviso.lleva == 'plazas' ? Icons.groups_outlined : Icons.warning_amber_rounded,
          );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        border: Border.all(color: borde),
      ),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Icon(icono, color: tinta),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(aviso.titulo, style: AppTypography.bodyStrong.copyWith(color: tinta)),
                Text(aviso.detalle, style: AppTypography.body),
              ],
            ),
          ),
          if (alVer case final ver?)
            TextButton.icon(
              onPressed: ver,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: const Text('Ver'),
            ),
        ],
      ),
    );
  }
}

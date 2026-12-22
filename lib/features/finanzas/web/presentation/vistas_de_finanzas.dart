/// **REPORTES 13B · FINANZAS** (g13-6): el Resumen, los Pagos y las Deudas de un periodo, en
/// pantalla. La cobranza del mes y la cartera a hoy siguen siendo las de F7.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/reportes_del_periodo.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_planeacion.dart';
import 'piezas_de_reportes.dart';

String _forma(String? forma) => switch (forma) {
  'transferencia' => 'Transferencia',
  'efectivo' => 'Efectivo',
  'cheque' => 'Cheque',
  'tarjeta' => 'Tarjeta',
  null => '—',
  _ => 'Otro',
};

String _deQue(String deQue) => switch (deQue) {
  'cobranza' => 'Cobranza',
  'evento' => 'Evento',
  _ => 'Otro ingreso',
};

/// «Ingresos · Egresos · Con tarjeta · Te deben contra debes», y las dos tablas.
class ResumenDeFinanzasEnPantalla extends StatelessWidget {
  const ResumenDeFinanzasEnPantalla(this.r, {super.key});

  final ReporteDeFinanzas r;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final veces = r.debesMenores == 0 ? null : r.teDebenMenores / r.debesMenores;

    final tablas = [
      TarjetaConTitulo(
        key: const Key('finanzas-ingresos'),
        titulo: 'Ingresos por categoría',
        subtitulo: r.cliente == null ? 'Lo cobrado, por tipo de servicio' : 'Lo que entró de ${r.cliente}',
        child: TablaDeParte(titulo: 'Categoría', partes: r.ingresos, vacio: 'No entró nada en este periodo.'),
      ),
      TarjetaConTitulo(
        key: const Key('finanzas-egresos'),
        titulo: 'Egresos por de dónde vienen',
        subtitulo: 'Nómina, compras y eventos llegan solos; los manuales, por categoría',
        child: TablaDeParte(titulo: 'Origen', partes: r.egresos, vacio: 'No salió nada de tus cuentas en este periodo.'),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        enColumnas([
          CifraDeReporte(
            key: const Key('finanzas-cifra-ingresos'),
            icono: Icons.trending_up,
            tono: colorDeLoQueEntra,
            titulo: 'Ingresos',
            valor: importeEnPantalla(r.entroMenores),
            nota: [
              'cobranza ${importeEnPantalla(r.cobranzaMenores)}',
              if (r.eventosMenores > 0) 'eventos ${importeEnPantalla(r.eventosMenores)}',
              if (r.otrosMenores > 0) 'otros ${importeEnPantalla(r.otrosMenores)}',
            ].join(' · '),
          ),
          CifraDeReporte(
            key: const Key('finanzas-cifra-egresos'),
            icono: Icons.trending_down,
            tono: colorDeLoQueSale,
            titulo: 'Egresos',
            valor: importeEnPantalla(r.salioMenores),
            nota: '${importeEnPantalla(r.pagosDeDeudasMenores)} fueron pagos de deudas',
          ),
          CifraDeReporte(
            key: const Key('finanzas-cifra-tarjeta'),
            icono: Icons.credit_card,
            tono: colors.accent,
            titulo: 'Con tarjeta',
            valor: importeEnPantalla(r.conTarjetaMenores),
            nota: 'sale de tus cuentas al pagarla',
          ),
          CifraDeReporte(
            key: const Key('finanzas-cifra-deben'),
            icono: Icons.account_balance_wallet_outlined,
            tono: colors.info,
            titulo: r.cliente == null ? 'Te deben contra debes' : 'Te debe contra debes',
            valor: '${importeEnPantalla(r.teDebenMenores)} · ${importeEnPantalla(r.debesMenores)}',
            nota: switch (veces) {
              null => 'no debes nada',
              final v when v >= 1 => 'te deben ${v.toStringAsFixed(1)} veces lo que debes',
              _ => 'debes más de lo que te deben',
            },
          ),
        ]),
        LayoutBuilder(
          builder: (context, caja) => caja.maxWidth < 1100
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.lg, children: tablas)
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.lg,
                    children: [for (final t in tablas) Expanded(child: t)],
                  ),
                ),
        ),
        Text(
          [
            'Ingresos y egresos son lo que entró y salió de tus cuentas. Lo cargado a una tarjeta sale de tus cuentas '
                'cuando la pagas, como un pago de deuda.',
            if (r.cliente case final c?) 'Los ingresos son sólo de $c; los egresos son de toda la empresa.',
            if (r.otrasMonedas.isNotEmpty) 'También hubo movimientos en ${r.otrasMonedas.join(', ')}: aquí sólo se suman pesos.',
          ].join(' '),
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }
}

/// Una tabla sencilla de renglones, con los importes a la derecha.
class _Tabla extends StatelessWidget {
  const _Tabla({required this.columnas, required this.filas, this.total});

  /// El nombre y cuánto pesa; las que llevan importe van a la derecha.
  final List<(String, int, bool)> columnas;
  final List<(Key, List<String>)> filas;
  final List<String>? total;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cabeza = AppTypography.caption.copyWith(color: colors.textMuted, fontWeight: FontWeight.w700, letterSpacing: 0.6);

    Widget fila(List<String> celdas, {TextStyle? estilo, Key? key, bool arriba = false}) => Container(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        border: arriba
            ? Border(top: BorderSide(color: colors.textPrimary, width: 1.2))
            : Border(bottom: BorderSide(color: colors.borderSubtle)),
      ),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          for (final (i, (_, peso, derecha)) in columnas.indexed)
            Expanded(
              flex: peso,
              child: Text(
                i < celdas.length ? celdas[i] : '',
                textAlign: derecha ? TextAlign.right : TextAlign.left,
                style: (estilo ?? AppTypography.body).copyWith(
                  fontFeatures: derecha ? AppTypography.dataFeatures : null,
                ),
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        fila([for (final c in columnas) c.$1.toUpperCase()], estilo: cabeza),
        for (final (key, celdas) in filas) fila(celdas, key: key),
        if (total case final t?) fila(t, estilo: AppTypography.bodyStrong, arriba: true),
      ],
    );
  }
}

/// «Pagos»: todo lo que entró en el periodo, de quién y cómo.
class PagosDelPeriodoEnPantalla extends StatelessWidget {
  const PagosDelPeriodoEnPantalla(this.r, {super.key});

  final ReporteDeFinanzas r;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.lg,
    children: [
      enColumnas([
        CifraDeReporte(
          icono: Icons.trending_up,
          tono: colorDeLoQueEntra,
          titulo: 'Entró',
          valor: importeEnPantalla(r.entroMenores),
          nota: cuantos(r.pagos.length, 'pago', 'pagos'),
        ),
        CifraDeReporte(
          icono: Icons.receipt_long_outlined,
          tono: context.colors.accent,
          titulo: 'Cobranza',
          valor: importeEnPantalla(r.cobranzaMenores),
          nota: 'de tus clientes',
        ),
        CifraDeReporte(
          icono: Icons.celebration_outlined,
          tono: context.colors.info,
          titulo: 'Eventos',
          valor: importeEnPantalla(r.eventosMenores),
          nota: 'cobrado de eventos',
        ),
        CifraDeReporte(
          icono: Icons.add_card_outlined,
          tono: context.colors.textMuted,
          titulo: 'Otros ingresos',
          valor: importeEnPantalla(r.otrosMenores),
          nota: 'lo que no es de un cliente',
        ),
      ]),
      TarjetaConTitulo(
        key: const Key('finanzas-pagos'),
        titulo: 'Cada pago',
        subtitulo: r.cliente == null ? r.periodo.etiqueta : '${r.periodo.etiqueta} · ${r.cliente}',
        child: r.pagos.isEmpty
            ? Text('No entró nada en este periodo.', style: AppTypography.body.copyWith(color: context.colors.textMuted))
            : _Tabla(
                columnas: const [
                  ('Fecha', 2, false),
                  ('Folio', 2, false),
                  ('De qué', 2, false),
                  ('Cliente o concepto', 5, false),
                  ('Forma', 2, false),
                  ('Importe', 2, true),
                ],
                filas: [
                  for (final p in r.pagos)
                    (
                      Key('finanzas-pago-${p.folio}'),
                      [
                        fechaDeNegocioCorta(p.dia),
                        p.folio,
                        _deQue(p.deQue),
                        p.cliente ?? p.concepto,
                        _forma(p.forma),
                        importeEnPantalla(p.menores),
                      ],
                    ),
                ],
                total: ['Total', '', '', '', '', importeEnPantalla(r.entroMenores)],
              ),
      ),
    ],
  );
}

/// «Deudas»: lo que se pagó a cada una en el periodo y lo que se debe hoy.
class DeudasDelPeriodoEnPantalla extends StatelessWidget {
  const DeudasDelPeriodoEnPantalla(this.r, {super.key});

  final ReporteDeFinanzas r;

  @override
  Widget build(BuildContext context) {
    int suma(int Function(DeudaDelPeriodo) de) => r.deudas.fold(0, (s, d) => s + de(d));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        enColumnas([
          CifraDeReporte(
            icono: Icons.account_balance_outlined,
            tono: colorDeLoQueSale,
            titulo: 'Debes hoy',
            valor: importeEnPantalla(r.debesMenores),
            nota: cuantos(r.deudas.length, 'deuda', 'deudas'),
          ),
          CifraDeReporte(
            icono: Icons.payments_outlined,
            tono: context.colors.accent,
            titulo: 'Pagado en el periodo',
            valor: importeEnPantalla(suma((d) => d.pagadoMenores)),
            nota: 'de eso, ${importeEnPantalla(suma((d) => d.interesesMenores))} en intereses',
          ),
          CifraDeReporte(
            icono: Icons.credit_card,
            tono: context.colors.info,
            titulo: 'Cargado a tarjetas',
            valor: importeEnPantalla(r.conTarjetaMenores),
            nota: 'sale de tus cuentas al pagarlas',
          ),
        ], minimo: 260),
        TarjetaConTitulo(
          key: const Key('finanzas-deudas'),
          titulo: 'Cada deuda',
          subtitulo: r.periodo.etiqueta,
          child: r.deudas.isEmpty
              ? Text('No tienes deudas.', style: AppTypography.body.copyWith(color: context.colors.textMuted))
              : _Tabla(
                  columnas: const [
                    ('Deuda', 4, false),
                    ('A quién', 3, false),
                    ('Pagado', 2, true),
                    ('Intereses', 2, true),
                    ('Cargado', 2, true),
                    ('Debes hoy', 2, true),
                  ],
                  filas: [
                    for (final d in r.deudas)
                      (
                        Key('finanzas-deuda-${d.folio}'),
                        [
                          '${d.nombre} · ${d.folio}',
                          d.aQuien ?? '—',
                          importeEnPantalla(d.pagadoMenores),
                          importeEnPantalla(d.interesesMenores),
                          importeEnPantalla(d.cargadoMenores),
                          importeEnPantalla(d.debesMenores),
                        ],
                      ),
                  ],
                  total: [
                    'Total',
                    '',
                    importeEnPantalla(suma((d) => d.pagadoMenores)),
                    importeEnPantalla(suma((d) => d.interesesMenores)),
                    importeEnPantalla(suma((d) => d.cargadoMenores)),
                    importeEnPantalla(suma((d) => d.debesMenores)),
                  ],
                ),
        ),
      ],
    );
  }
}

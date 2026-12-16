import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../modelos/cobro.dart';

/// El recuadro azul de los datos fiscales, en la ficha y en el cuadro de captura.
class RecuadroFiscal extends StatelessWidget {
  const RecuadroFiscal({required this.hijo, super.key});

  final Widget hijo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.accentSoftBg,
            Color.alphaBlend(colors.accentSoftBg.withValues(alpha: 0.5), colors.surface),
          ],
        ),
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.accent.withValues(alpha: 0.25)),
      ),
      child: hijo,
    );
  }
}

/// Un dato fiscal. **Sin [valor] dice «Falta»**, que es distinto de no haberlo podido leer:
/// eso lo dice [enVezDelValor].
class DatoFiscal extends StatelessWidget {
  const DatoFiscal(
    this.etiqueta,
    this.valor, {
    this.nota,
    this.enVezDelValor,
    this.seCopia = false,
    super.key,
  });

  final String etiqueta;
  final String? valor;
  final String? nota;
  final String? enVezDelValor;
  final bool seCopia;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final escrito = valor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          etiqueta.toUpperCase(),
          style: AppTypography.label.copyWith(color: colors.textMuted),
        ),
        Wrap(
          spacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              escrito ?? enVezDelValor ?? 'Falta',
              style: AppTypography.bodyStrong.copyWith(
                color: escrito != null
                    ? colors.textPrimary
                    : enVezDelValor != null
                    ? colors.textMuted
                    : colors.warning,
              ),
            ),
            if (seCopia && escrito != null)
              TextButton(
                key: Key('copiar-$etiqueta'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  backgroundColor: colors.surface,
                  side: BorderSide(color: colors.accent.withValues(alpha: 0.25)),
                  shape: const RoundedRectangleBorder(borderRadius: AppRadius.smRadius),
                  textStyle: AppTypography.caption,
                ),
                onPressed: () => _copiar(context, escrito, 'Copiado: $escrito'),
                child: Text('Copiar', semanticsLabel: 'Copiar $etiqueta'),
              ),
          ],
        ),
        if (nota case final n?)
          Text(n, style: AppTypography.caption.copyWith(color: colors.textMuted)),
      ],
    );
  }
}

Future<void> _copiar(BuildContext context, String texto, String aviso) async {
  await Clipboard.setData(ClipboardData(text: texto));

  if (context.mounted) RisegFeedback.showSuccess(context, aviso);
}

/// **«Datos para facturar»**: lo que pide el portal de factura, junto y listo para copiar
/// (decisión del dueño, 15-dic-2026). La razón social se dice aquí y en ningún otro lugar.
class DatosParaFacturar extends StatelessWidget {
  const DatosParaFacturar({
    required this.razonSocial,
    required this.factura,
    required this.metodo,
    super.key,
  });

  final ReferenciaConNombre? razonSocial;
  final DatosDeFactura? factura;
  final MetodoDePago metodo;

  /// Etiqueta, valor y su nombre. **Nulo es que falta.**
  List<(String, String?, String?)> get _datos {
    final f = factura;

    return [
      ('Razón social', razonSocial?.nombre, _archivada),
      ('RFC', f?.rfc, null),
      ('Código postal', f?.codigoPostal, null),
      ('Régimen fiscal', f?.regimen?.codigo, f?.regimen?.nombre),
      ('Uso de CFDI', f?.uso?.codigo, f?.uso?.nombre),
      (
        'Método de pago',
        metodo.codigo.toUpperCase(),
        metodo == MetodoDePago.ppd
            ? 'Pago en parcialidades o diferido'
            : 'Pago en una sola exhibición',
      ),
      // CON PPD LA FORMA DE PAGO NO SE ELIGE: el SAT sólo admite la 99.
      if (metodo == MetodoDePago.ppd) ('Forma de pago', '99', 'Por definir'),
    ];
  }

  String? get _archivada =>
      (razonSocial?.archivada ?? false) ? 'Está archivada en el cliente' : null;

  String get _todo => [
    for (final (etiqueta, valor, nombre) in _datos)
      if (valor != null)
        '$etiqueta: $valor'
            '${nombre == null || nombre == _archivada ? '' : ' · $nombre'}',
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return RecuadroFiscal(
      key: const Key('datos-para-facturar'),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Datos para facturar', style: AppTypography.heading3),
                    Text(
                      'Lo que te pide el portal de factura, en un solo lugar.',
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
                RisegButton(
                  key: const Key('copiar-todo'),
                  label: 'Copiar todo',
                  variant: RisegButtonVariant.secondary,
                  size: RisegButtonSize.compact,
                  onPressed: () =>
                      _copiar(context, _todo, 'Se copiaron los datos para facturar.'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          RisegFieldGrid(
            children: [
              for (final (etiqueta, valor, nombre) in _datos)
                DatoFiscal(etiqueta, valor, nota: nombre, seCopia: true),
            ],
          ),
        ],
      ),
    );
  }
}

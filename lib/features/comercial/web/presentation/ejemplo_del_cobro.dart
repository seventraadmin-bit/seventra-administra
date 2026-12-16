import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/cobro.dart';
import 'captura_del_cobro.dart';

/// **«En enero sería…»**: la fecha de verdad que sale de cada renglón, con el primer periodo
/// que se va a cobrar (ajuste de la ronda de F1, imágenes aprobadas el 15-dic-2026).
///
/// Las fechas **las calcula el servidor**: aquí sólo se escriben.
class EjemploDelCobro {
  const EjemploDelCobro({
    required this.periodo,
    required this.etapas,
    required this.documento,
  });

  final PeriodoDeCobro periodo;

  /// Las mismas que se capturan, en el orden de [PeriodoDeCobro.fechas].
  final List<EtapaEnCaptura> etapas;

  final DocumentoDeCobro? documento;

  bool get _mesCompleto => periodo.inicio.dia == 1;

  /// «En enero», o «En el primer periodo» cuando no es un mes completo.
  String get cuando =>
      _mesCompleto ? 'En ${mesCompleto(periodo.inicio)}' : 'En el primer periodo';

  /// Nula mientras ese paso no esté completo.
  FechaDeCobro? de(EtapaEnCaptura paso) {
    final lugar = etapas.indexOf(paso);

    return lugar < 0 || lugar >= periodo.fechas.length || !paso.tieneFecha()
        ? null
        : periodo.fechas[lugar];
  }

  /// El día desde el que cuenta [paso]: el último que se cobra, o el de otro paso.
  DiaDeNegocio? desdeCuando(EtapaEnCaptura paso) => paso.desdeElCierre
      ? periodo.fin
      : switch (paso.desde) {
          final otro? => de(otro)?.fecha,
          null => null,
        };

  /// Por qué sale ese día, cuando se cuenta desde otro.
  String? explicacion(EtapaEnCaptura paso) {
    final desde = desdeCuando(paso);

    if (desde == null || paso.forma != FormaDeFecha.diasDespues) return null;

    final dias = paso.dias!;
    final cuantos = paso.habiles!
        ? (dias == 1 ? '1 día hábil' : '$dias días hábiles')
        : (dias == 1 ? '1 día natural' : '$dias días naturales');

    return dias == 0
        ? 'El mismo día.'
        : '$cuantos desde el ${diaYMesCortos(desde)}.'
              '${paso.habiles! ? ' No cuentan sábados, domingos ni festivos.' : ''}';
  }
}

/// «Se emite» con cada documento se dice con su palabra. Sin elegirlo todavía, «factura».
String loQueSeEmite(DocumentoDeCobro? documento) =>
    documento == DocumentoDeCobro.recibo ? 'el recibo' : 'la factura';

/// Cómo se dice el aviso de una fecha. **Avisa y no mueve**, y eso también se lee aquí.
String avisoDeLaFecha(String aviso) => switch (aviso) {
  'Sábado' || 'Domingo' => 'Cae en ${enMinuscula(aviso)}: te avisamos, no se mueve',
  _ => 'Es festivo (${aviso.replaceFirst('Festivo · ', '')}): te avisamos, no se mueve',
};

/// El recuadro azul a la derecha de un renglón.
class RecuadroDeEjemplo extends StatelessWidget {
  const RecuadroDeEjemplo({
    required this.cuando,
    required this.fecha,
    this.nota,
    this.aviso,
    super.key,
  });

  /// De un paso de [ejemplo].
  factory RecuadroDeEjemplo.delPaso(EjemploDelCobro? ejemplo, EtapaEnCaptura paso) {
    final fecha = ejemplo?.de(paso);

    return RecuadroDeEjemplo(
      cuando: ejemplo?.cuando,
      fecha: switch (fecha?.fecha) {
        final f? => fechaConDiaDeLaSemana(f),
        null => null,
      },
      nota: fecha == null ? null : ejemplo!.explicacion(paso),
      aviso: fecha?.aviso,
    );
  }

  final String? cuando;

  /// Nula mientras falte algo del renglón: entonces se dice qué va a salir ahí.
  final String? fecha;
  final String? nota;
  final String? aviso;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final escrita = fecha;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: escrita == null ? colors.surfaceSunken : colors.accentSoftBg,
        borderRadius: AppRadius.mdRadius,
      ),
      child: escrita == null
          ? Text(
              'Completa este renglón y aquí verás la fecha.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (cuando case final c?)
                  Text(
                    '$c sería'.toUpperCase(),
                    style: AppTypography.label.copyWith(color: colors.textMuted),
                  ),
                Text(
                  escrita,
                  style: AppTypography.bodyStrong.copyWith(color: colors.accentText),
                ),
                if (nota case final n?)
                  Text(n, style: AppTypography.caption.copyWith(color: colors.accentText)),
                if (aviso case final a?)
                  Text(
                    avisoDeLaFecha(a),
                    style: AppTypography.caption.copyWith(color: colors.warning),
                  ),
              ],
            ),
    );
  }
}

/// **El mes en una línea**: das el servicio, sacas la factura, te pagan.
class LineaDelCobro extends StatelessWidget {
  const LineaDelCobro({required this.ejemplo, super.key});

  final EjemploDelCobro ejemplo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final periodo = ejemplo.periodo;
    final mismoMes = periodo.inicio.mes == periodo.fin.mes;

    final tramos = [
      (
        colors.accent,
        5,
        '${mismoMes ? periodo.inicio.dia : diaYMesCortos(periodo.inicio)} al '
            '${diaYMesCortos(periodo.fin)}',
        'Das el servicio',
      ),
      for (final paso in ejemplo.etapas)
        if (ejemplo.de(paso)?.fecha case final fecha?)
          switch (paso.sistema) {
            pasoDeEmision => (
              colors.warning,
              2,
              diaYMesCortos(fecha),
              ejemplo.documento == DocumentoDeCobro.recibo ? 'Recibo' : 'Factura',
            ),
            pasoDePago => (colors.success, 2, diaYMesCortos(fecha), 'Te pagan'),
            _ => (colors.neutralText, 2, diaYMesCortos(fecha), paso.etiqueta),
          },
    ];

    return Padding(
      key: const Key('cobro-linea-del-mes'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (color, peso, fecha, que)) in tramos.indexed) ...[
            if (i > 0) const SizedBox(width: AppSpacing.xxs),
            Expanded(
              flex: peso,
              child: Column(
                children: [
                  Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: AppRadius.fullRadius,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(fecha, style: AppTypography.bodyStrong, textAlign: TextAlign.center),
                  Text(
                    que,
                    textAlign: TextAlign.center,
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

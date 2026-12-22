/// **Las piezas del Resumen y la Planeación** (Finanzas 3): los avisos, lo que viene con su día
/// en un recuadro, las barras de «En qué se fue» y la gráfica de cuánto vas a tener.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/planeacion.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// «16 de enero».
String diaEnPalabras(DiaDeNegocio dia) => '${dia.dia} de ${mesCompleto(dia)}';

/// «sábado 16 de enero».
String diaConSemana(DiaDeNegocio dia) =>
    '${nombreDelDiaDeLaSemana(dia.comoFechaLocal.weekday).toLowerCase()} ${diaEnPalabras(dia)}';

/// «17 – 20 dic», o «28 dic – 3 ene» si cambia de mes.
String rangoCorto(DiaDeNegocio desde, DiaDeNegocio hasta) {
  String mes(DiaDeNegocio d) => diaYMesCortos(d).split('/').last;

  if (desde == hasta) return '${desde.dia} ${mes(desde)}';

  return desde.mes == hasta.mes
      ? '${desde.dia} – ${hasta.dia} ${mes(hasta)}'
      : '${desde.dia} ${mes(desde)} – ${hasta.dia} ${mes(hasta)}';
}

/// «1 cobro», «4 cobros».
String cuantos(int n, String uno, String varios) => '$n ${n == 1 ? uno : varios}';

/// «$600 mil», para las marcas de la gráfica.
String importeCorto(int menores, String moneda) {
  final pesos = menores / 100;
  final signo = pesos < 0 ? '−' : '';
  final valor = pesos.abs();
  final simbolo = moneda == 'MXN' ? r'$' : '$moneda ';

  if (valor >= 1000000) {
    return '$signo$simbolo${(valor / 1000000).toStringAsFixed(valor % 1000000 == 0 ? 0 : 1)} M';
  }
  if (valor >= 1000) return '$signo$simbolo${(valor / 1000).round()} mil';

  return '$signo$simbolo${valor.round()}';
}

// ===========================================================================
// Los avisos
// ===========================================================================

enum TonoDelAviso { rojo, ambar }

/// «Te quedarías en negativo el 2 de enero» con su explicación y a dónde ir.
class AvisoDeDinero extends StatelessWidget {
  const AvisoDeDinero({
    required this.titulo,
    required this.detalle,
    required this.tono,
    this.accion,
    this.alPulsar,
    super.key,
  });

  final String titulo;
  final String detalle;
  final TonoDelAviso tono;
  final String? accion;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (tinta, fondo, icono) = switch (tono) {
      TonoDelAviso.rojo => (colors.error, colors.errorBg, Icons.error_outline),
      TonoDelAviso.ambar => (colors.warning, colors.warningBg, Icons.warning_amber_outlined),
    };

    final enlace = switch ((accion, alPulsar)) {
      (final String a, final VoidCallback _) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.xxs,
        children: [
          Text(a, style: AppTypography.bodyStrong.copyWith(color: colors.accentText)),
          Icon(Icons.arrow_forward, size: 18, color: colors.accentText),
        ],
      ),
      _ => null,
    };

    return Material(
      color: fondo,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        side: BorderSide(color: tinta.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alPulsar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          child: Row(
            spacing: AppSpacing.md,
            children: [
              Icon(icono, color: tinta, size: 26),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: AppTypography.bodyStrong.copyWith(color: tinta)),
                    Text(detalle, style: AppTypography.body),
                  ],
                ),
              ),
              if (enlace != null) enlace,
            ],
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Lo que viene
// ===========================================================================

/// El día en un recuadro: «20 / dic».
class DiaEnRecuadro extends StatelessWidget {
  const DiaEnRecuadro(this.dia, {super.key});

  final DiaDeNegocio dia;

  @override
  Widget build(BuildContext context) => Semantics(
    label: fechaDeNegocioCorta(dia),
    excludeSemantics: true,
    child: Container(
      width: 50,
      height: 50,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.colors.surfaceSunken,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${dia.dia}', style: AppTypography.heading3.copyWith(height: 1.1)),
          Text(
            diaYMesCortos(dia).split('/').last,
            style: AppTypography.caption.copyWith(color: context.colors.textMuted, height: 1.1),
          ),
        ],
      ),
    ),
  );
}

/// Un cobro que entra o un pago que sale, con su día.
class RenglonQueViene extends StatelessWidget {
  const RenglonQueViene(this.renglon, {required this.moneda, this.alPulsar, super.key});

  final RenglonDePlaneacion renglon;
  final String moneda;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) => InkWell(
    key: Key('viene-${renglon.id}-${renglon.dia.enTexto}'),
    onTap: alPulsar,
    borderRadius: AppRadius.mdRadius,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          DiaEnRecuadro(renglon.dia),
          Expanded(
            child: DosRenglones(
              renglon.nombre,
              renglon.detalle,
              estilo: AppTypography.bodyStrong,
            ),
          ),
          ImporteConSigno(renglon.menores, moneda),
        ],
      ),
    ),
  );
}

/// Una tarjeta blanca con título, enlace a la derecha y lo demás abajo.
class TarjetaConTitulo extends StatelessWidget {
  const TarjetaConTitulo({
    required this.titulo,
    required this.child,
    this.subtitulo,
    this.enlace,
    this.alPulsarEnlace,
    this.derecha,
    this.borde,
    super.key,
  });

  final String titulo;
  final String? subtitulo;
  final String? enlace;
  final VoidCallback? alPulsarEnlace;

  /// En lugar del enlace: un importe, unos botones.
  final Widget? derecha;

  /// Un borde de color: lo que pide atención.
  final Color? borde;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        border: Border.all(color: borde ?? colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: AppTypography.heading3),
                    if (subtitulo case final s?)
                      Text(s, style: AppTypography.body.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
              if (derecha case final d?)
                d
              else if (enlace case final e?)
                TextButton(onPressed: alPulsarEnlace, child: Text(e)),
            ],
          ),
          Divider(height: AppSpacing.xl, color: colors.borderSubtle),
          child,
        ],
      ),
    );
  }
}

/// «En qué se fue», sobre blanco: una barra por parte, todas desde el mismo lugar.
class BarrasDelMes extends StatelessWidget {
  const BarrasDelMes({required this.partes, required this.moneda, super.key});

  final List<({String nombre, int menores})> partes;
  final String moneda;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mayor = partes.fold(0, (m, p) => math.max(m, p.menores));

    return Table(
      columnWidths: const {
        0: FlexColumnWidth(5),
        1: FlexColumnWidth(3),
        2: IntrinsicColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        for (final p in partes)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Stack(
                  children: [
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: colors.surfaceSunken,
                        borderRadius: AppRadius.fullRadius,
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: mayor == 0 ? 0 : math.max(p.menores / mayor, 0.03),
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: colors.accent,
                          borderRadius: AppRadius.fullRadius,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                importeEnPantalla(p.menores, moneda),
                textAlign: TextAlign.right,
                style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
              ),
            ],
          ),
      ],
    );
  }
}

/// Qué cuenta la cifra: ya entran la nómina y los cobros de eventos.
class AvisoDeLaNomina extends StatelessWidget {
  const AvisoDeLaNomina(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) =>
      PildoraClara(texto, icono: Icons.check_circle_outline, buena: true);
}

// ===========================================================================
// La gráfica
// ===========================================================================

/// **Cuánto vas a tener, día por día**: sube o baja en escalón el día que entra o sale algo.
/// Se toca un día para ver qué pasa en él.
class GraficaDePlaneacion extends StatelessWidget {
  const GraficaDePlaneacion({
    required this.planeacion,
    required this.elegido,
    required this.alElegir,
    this.alto = 300,
    super.key,
  });

  final Planeacion planeacion;
  final DiaDeNegocio? elegido;
  final ValueChanged<DiaDeNegocio> alElegir;
  final double alto;

  static const _izquierda = 76.0;
  static const _abajo = 30.0;

  @override
  Widget build(BuildContext context) {
    final p = planeacion;
    final colors = context.colors;
    final saldos = [p.empiezaMenores, for (final d in p.serie) d.quedaMenores];
    final (menor, mayor) = (math.min(0, saldos.reduce(math.min)), saldos.reduce(math.max));
    final marcas = _marcas(menor, mayor);

    return Semantics(
      label:
          'Hoy tienes ${importeEnPantalla(p.empiezaMenores, p.moneda)} y el '
          '${diaEnPalabras(p.hasta)} tendrías ${importeEnPantalla(p.terminaMenores, p.moneda)}. '
          'Lo más bajo: ${importeEnPantalla(p.masBajo.quedaMenores, p.moneda)}, el '
          '${diaEnPalabras(p.masBajo.dia)}.',
      child: LayoutBuilder(
        builder: (context, caja) {
          final ancho = caja.maxWidth - _izquierda - AppSpacing.sm;

          DiaDeNegocio diaEn(double x) {
            final i = ((x - _izquierda) / ancho * p.dias).round().clamp(0, p.serie.length - 1);

            return p.serie[i].dia;
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => alElegir(diaEn(d.localPosition.dx)),
            onHorizontalDragUpdate: (d) => alElegir(diaEn(d.localPosition.dx)),
            child: SizedBox(
              height: alto,
              width: double.infinity,
              child: CustomPaint(
                painter: _Linea(
                  planeacion: p,
                  elegido: elegido,
                  menor: marcas.first,
                  mayor: marcas.last,
                  marcas: marcas,
                  izquierda: _izquierda,
                  abajo: _abajo,
                  linea: colors.accent,
                  rojo: colors.error,
                  rejilla: colors.borderSubtle,
                  texto: AppTypography.caption.copyWith(color: colors.textMuted),
                  superficie: colors.surface,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Unas cuatro marcas redondas, de cero o de lo más bajo hasta arriba de lo más alto.
  static List<int> _marcas(int menor, int mayor) {
    final rango = math.max(mayor - menor, 100);
    final crudo = rango / 3;
    final potencia = math.pow(10, (math.log(crudo) / math.ln10).floor()).toDouble();
    final paso = [1, 2, 2.5, 5, 10].map((f) => f * potencia).firstWhere((s) => s >= crudo);
    final desde = (menor / paso).floor() * paso;

    return [
      for (var v = desde; v < mayor + paso; v += paso) v.round(),
    ];
  }
}

class _Linea extends CustomPainter {
  _Linea({
    required this.planeacion,
    required this.elegido,
    required this.menor,
    required this.mayor,
    required this.marcas,
    required this.izquierda,
    required this.abajo,
    required this.linea,
    required this.rojo,
    required this.rejilla,
    required this.texto,
    required this.superficie,
  });

  final Planeacion planeacion;
  final DiaDeNegocio? elegido;
  final int menor;
  final int mayor;
  final List<int> marcas;
  final double izquierda;
  final double abajo;
  final Color linea;
  final Color rojo;
  final Color rejilla;
  final TextStyle texto;
  final Color superficie;

  void _escribir(Canvas canvas, String que, Offset donde, {bool derecha = false, bool centro = false}) {
    final t = TextPainter(
      text: TextSpan(text: que, style: texto),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = derecha ? donde.dx - t.width : centro ? donde.dx - t.width / 2 : donde.dx;

    t.paint(canvas, Offset(dx, donde.dy - t.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = planeacion;
    final ancho = size.width - izquierda - AppSpacing.sm;
    final alto = size.height - abajo - 10;
    final rango = math.max(mayor - menor, 1);

    double x(int dia) => izquierda + ancho * dia / p.dias;
    double y(int menores) => 10 + alto * (1 - (menores - menor) / rango);

    final fina = Paint()
      ..color = rejilla
      ..strokeWidth = 1;

    for (final m in marcas) {
      canvas.drawLine(Offset(izquierda, y(m)), Offset(size.width, y(m)), fina);
      _escribir(canvas, importeCorto(m, p.moneda), Offset(izquierda - 10, y(m)), derecha: true);
    }

    // CERO EN ROJO si la línea baja de él.
    if (menor < 0) {
      canvas.drawLine(
        Offset(izquierda, y(0)),
        Offset(size.width, y(0)),
        Paint()
          ..color = rojo.withValues(alpha: 0.6)
          ..strokeWidth = 1.5,
      );
    }

    for (var i = 0; i <= p.dias; i += 7) {
      _escribir(
        canvas,
        diaYMesCortos(p.hoy.masDias(i)).replaceAll('/', ' '),
        Offset(x(i), size.height - abajo / 2),
        centro: true,
      );
    }

    final camino = Path()..moveTo(x(0), y(p.empiezaMenores));
    var altura = y(p.empiezaMenores);

    for (final (i, d) in p.serie.indexed) {
      camino.lineTo(x(i), altura);
      altura = y(d.quedaMenores);
      camino.lineTo(x(i), altura);
    }
    camino.lineTo(x(p.dias), altura);

    final relleno = Path.from(camino)
      ..lineTo(x(p.dias), y(menor))
      ..lineTo(x(0), y(menor))
      ..close();

    canvas
      ..drawPath(
        relleno,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [linea.withValues(alpha: 0.18), linea.withValues(alpha: 0.02)],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        camino,
        Paint()
          ..color = linea
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      );

    // EL PUNTO MÁS BAJO, hueco.
    final bajo = p.masBajo.dia.diasDesde(p.hoy);
    final enBajo = Offset(x(bajo), y(p.masBajo.quedaMenores));
    final esNegativo = p.masBajo.quedaMenores < 0;

    canvas
      ..drawCircle(enBajo, 7, Paint()..color = superficie)
      ..drawCircle(
        enBajo,
        7,
        Paint()
          ..color = esNegativo ? rojo : linea
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    _escribir(
      canvas,
      'Punto más bajo: ${bajo == 0 ? 'hoy' : diaEnPalabras(p.masBajo.dia)}',
      enBajo + const Offset(12, 22),
    );

    // EL DÍA ELEGIDO: una línea punteada y su punto.
    if (elegido case final e?) {
      final i = e.diasDesde(p.hoy);
      if (i >= 0 && i < p.serie.length) {
        final punteada = Paint()
          ..color = linea
          ..strokeWidth = 1.2;
        for (var d = 0.0; d < size.height - abajo; d += 7) {
          canvas.drawLine(Offset(x(i), d), Offset(x(i), math.min(d + 3.5, size.height - abajo)), punteada);
        }
        canvas.drawCircle(Offset(x(i), y(p.serie[i].quedaMenores)), 6, Paint()..color = linea);
      }
    }
  }

  @override
  bool shouldRepaint(_Linea antes) =>
      antes.planeacion != planeacion || antes.elegido != elegido || antes.linea != linea;
}

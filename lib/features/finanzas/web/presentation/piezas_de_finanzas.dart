/// **Las piezas de las pantallas del dinero** (Finanzas 1 y 2): la portada azul con la cifra
/// en grande, los vidrios, las barras, la gráfica del saldo y los iconos de color.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/branding/fondo_azul_seventra.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/finanzas.dart';
import 'piezas_de_documento.dart';

const _radioDeLaPortada = BorderRadius.all(Radius.circular(20));
const _radioDeLaTarjeta = BorderRadius.all(Radius.circular(18));

// ===========================================================================
// Sobre el azul
// ===========================================================================

/// El recuadro azul de SEVENTRA con que abre cada pantalla del dinero.
class PortadaAzul extends StatelessWidget {
  const PortadaAzul({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: _radioDeLaPortada,
      boxShadow: [
        BoxShadow(
          color: AppColors.tinta.withValues(alpha: 0.22),
          blurRadius: 34,
          offset: const Offset(0, 14),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: _radioDeLaPortada,
      child: FondoAzulSeventra(
        anchoDeLaPalomita: 330,
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xxl,
              vertical: AppSpacing.xl,
            ),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// «TU DINERO HOY».
class RotuloClaro extends StatelessWidget {
  const RotuloClaro(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Text(
    texto.toUpperCase(),
    style: AppTypography.label.copyWith(color: AppColors.sobreAzulRotulo, letterSpacing: 1.1),
  );
}

class TextoClaro extends StatelessWidget {
  const TextoClaro(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) =>
      Text(texto, style: AppTypography.body.copyWith(color: AppColors.sobreAzulTexto));
}

/// La cifra en grande. Se encoge antes que cortarse.
class DineroEnGrande extends StatelessWidget {
  const DineroEnGrande(this.menores, {this.moneda = 'MXN', this.tamano = 46, super.key});

  /// Nulo mientras no se lea.
  final int? menores;
  final String moneda;
  final double tamano;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      importeEnPantalla(menores, moneda),
      style: AppTypography.heading1.copyWith(
        fontSize: tamano,
        color: Colors.white,
        letterSpacing: -0.9,
        fontFeatures: AppTypography.dataFeatures,
      ),
    ),
  );
}

/// El botón de la portada: blanco lo principal, con [contorno] lo demás.
class BotonDePortada extends StatelessWidget {
  const BotonDePortada({
    required this.texto,
    required this.alPulsar,
    this.icono,
    this.contorno = false,
    super.key,
  });

  final String texto;
  final VoidCallback? alPulsar;
  final IconData? icono;
  final bool contorno;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(
      backgroundColor: contorno ? Colors.transparent : Colors.white,
      foregroundColor: contorno ? Colors.white : AppColors.accent600,
      iconColor: contorno ? Colors.white : AppColors.accent600,
      textStyle: AppTypography.bodyStrong,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        side: contorno
            ? BorderSide(color: Colors.white.withValues(alpha: 0.5))
            : BorderSide.none,
      ),
    ),
    onPressed: alPulsar,
    icon: icono == null ? null : Icon(icono, size: 19),
    label: Text(texto),
  );
}

/// El mismo botón cuando abre una lista de opciones: «Más ▾» y «Registrar deuda».
class MenuDePortada extends StatelessWidget {
  const MenuDePortada({
    required this.texto,
    required this.acciones,
    this.icono,
    this.contorno = false,
    super.key,
  });

  final String texto;
  final List<RisegMenuAction> acciones;

  /// Sin él, una flecha a la derecha dice que abre.
  final IconData? icono;
  final bool contorno;

  @override
  Widget build(BuildContext context) {
    final tinta = contorno ? Colors.white : AppColors.accent600;

    return RisegActionsMenu(
      tooltip: '',
      actions: acciones,
      boton: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 10),
        decoration: BoxDecoration(
          color: contorno ? Colors.transparent : Colors.white,
          borderRadius: const BorderRadius.all(Radius.circular(10)),
          border: contorno ? Border.all(color: Colors.white.withValues(alpha: 0.5)) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            if (icono case final i?) Icon(i, size: 19, color: tinta),
            Text(texto, style: AppTypography.bodyStrong.copyWith(color: tinta)),
            if (icono == null) Icon(Icons.arrow_drop_down, size: 20, color: tinta),
          ],
        ),
      ),
    );
  }
}

/// «↗ $65,040.00 más que al empezar enero». **Sólo lo bueno va en verde.**
class PildoraClara extends StatelessWidget {
  const PildoraClara(this.texto, {required this.icono, this.buena = true, super.key});

  final String texto;
  final IconData icono;
  final bool buena;

  @override
  Widget build(BuildContext context) {
    final color = buena ? AppColors.sobreAzulVerde : AppColors.sobreAzulTexto;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 6),
      decoration: BoxDecoration(
        color: buena
            ? AppColors.verdeMarcaSobreTinta.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.12),
        borderRadius: AppRadius.fullRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(icono, size: 17, color: color),
          Flexible(
            child: Text(texto, style: AppTypography.bodyStrong.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}

/// Un dato dentro de la portada: «En bancos · $239,790.00».
class Vidrio extends StatelessWidget {
  const Vidrio(
    this.titulo, {
    required this.valor,
    this.nota,
    this.bueno = false,
    this.grande = false,
    super.key,
  });

  final String titulo;
  final String valor;
  final String? nota;
  final bool bueno;
  final bool grande;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.11),
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextoClaro(titulo),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            valor,
            style: AppTypography.heading2.copyWith(
              fontSize: grande ? 24 : 20,
              color: bueno ? AppColors.sobreAzulVerde : Colors.white,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
        ),
        if (nota case final n?)
          Text(n, style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto)),
      ],
    ),
  );
}

/// «De dónde vino» y «En qué se fue»: una barra por parte, con su importe.
class BarrasDeDinero extends StatelessWidget {
  const BarrasDeDinero({
    required this.titulo,
    required this.partes,
    required this.moneda,
    super.key,
  });

  final String titulo;
  final List<({String nombre, int menores})> partes;
  final String moneda;

  @override
  Widget build(BuildContext context) {
    final mayor = partes.fold(0, (m, p) => math.max(m, p.menores));
    final claro = AppTypography.body.copyWith(color: Colors.white);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RotuloClaro(titulo),
        const SizedBox(height: AppSpacing.xs),
        // UNA TABLA y no renglones sueltos: así todas las barras empiezan en el mismo lugar y
        // se miden igual, aunque un importe sea más largo que otro.
        Table(
          columnWidths: const {
            0: FlexColumnWidth(4),
            1: FlexColumnWidth(5),
            2: IntrinsicColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            for (final p in partes)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      p.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: claro,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: mayor == 0 ? 0 : math.max(p.menores / mayor, 0.02),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.sobreAzulBarra,
                          borderRadius: BorderRadius.horizontal(right: Radius.circular(5)),
                        ),
                        child: SizedBox(height: 12),
                      ),
                    ),
                  ),
                  Text(
                    importeEnPantalla(p.menores, moneda),
                    textAlign: TextAlign.right,
                    style: AppTypography.bodyStrong.copyWith(
                      color: Colors.white,
                      fontFeatures: AppTypography.dataFeatures,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

// ===========================================================================
// Tarjetas e iconos
// ===========================================================================

enum TonoDeDinero {
  azul,
  verde,
  naranja,
  gris;

  (Color fondo, Color tinta) en(AppColorScheme colors) => switch (this) {
    azul => (colors.accentSoftBg, colors.accentText),
    verde => (colors.successBg, colors.success),
    naranja => (colors.warningBg, colors.warning),
    gris => (colors.surfaceSunken, colors.textMuted),
  };
}

class IconoDeDinero extends StatelessWidget {
  const IconoDeDinero(this.icono, {required this.tono, this.redondo = false, super.key});

  final IconData icono;
  final TonoDeDinero tono;

  /// En las tablas va redondo y más chico.
  final bool redondo;

  @override
  Widget build(BuildContext context) {
    final (fondo, tinta) = tono.en(context.colors);

    return _Marco(icono, fondo: fondo, tinta: tinta, redondo: redondo);
  }
}

/// El mismo, sobre el azul.
class IconoClaro extends StatelessWidget {
  const IconoClaro(this.icono, {super.key});

  final IconData icono;

  @override
  Widget build(BuildContext context) =>
      _Marco(icono, fondo: Colors.white.withValues(alpha: 0.14), tinta: Colors.white);
}

class _Marco extends StatelessWidget {
  const _Marco(this.icono, {required this.fondo, required this.tinta, this.redondo = false});

  final IconData icono;
  final Color fondo;
  final Color tinta;
  final bool redondo;

  @override
  Widget build(BuildContext context) {
    final lado = redondo ? 38.0 : 44.0;

    return Container(
      width: lado,
      height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(redondo ? lado / 2 : 13),
      ),
      child: Icon(icono, size: redondo ? 19 : 22, color: tinta),
    );
  }
}

/// La tarjeta blanca de una cuenta o de un lado de las categorías.
class TarjetaDeDinero extends StatelessWidget {
  const TarjetaDeDinero({required this.child, this.alPulsar, super.key});

  final Widget child;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: _radioDeLaTarjeta,
        side: BorderSide(color: colors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alPulsar,
        child: Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: child),
      ),
    );
  }
}

/// La tarjeta punteada: lo que todavía falta.
class TarjetaPunteada extends StatelessWidget {
  const TarjetaPunteada({required this.child, this.alPulsar, super.key});

  final Widget child;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return CustomPaint(
      foregroundPainter: _Punteado(colors.accent.withValues(alpha: 0.45)),
      child: Material(
        color: Color.alphaBlend(colors.accentSoftBg.withValues(alpha: 0.5), colors.surface),
        borderRadius: _radioDeLaTarjeta,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alPulsar,
          child: Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: child),
        ),
      ),
    );
  }
}

class _Punteado extends CustomPainter {
  const _Punteado(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final orilla = Path()..addRRect(_radioDeLaTarjeta.toRRect(Offset.zero & size).deflate(1));
    final trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (final tramo in orilla.computeMetrics()) {
      for (var d = 0.0; d < tramo.length; d += 11) {
        canvas.drawPath(tramo.extractPath(d, math.min(d + 6, tramo.length)), trazo);
      }
    }
  }

  @override
  bool shouldRepaint(_Punteado antes) => antes.color != color;
}

/// Las tarjetas de dos en dos, del mismo alto; o una debajo de otra si no caben.
class EnParejas extends StatelessWidget {
  const EnParejas(this.hijos, {this.igualDeAltas = true, super.key});

  final List<Widget> hijos;
  final bool igualDeAltas;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, caja) {
      if (caja.maxWidth < 760) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: hijos,
        );
      }

      Widget pareja(int i) {
        final fila = Row(
          crossAxisAlignment: igualDeAltas
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          spacing: AppSpacing.md,
          children: [
            Expanded(child: hijos[i]),
            Expanded(child: i + 1 < hijos.length ? hijos[i + 1] : const SizedBox.shrink()),
          ],
        );

        return igualDeAltas ? IntrinsicHeight(child: fila) : fila;
      }

      return Column(
        spacing: AppSpacing.md,
        children: [for (var i = 0; i < hijos.length; i += 2) pareja(i)],
      );
    },
  );
}

/// «+$82,490.00» en verde, «−$1,250.00» sin color. **[menores] trae el signo.**
class ImporteConSigno extends StatelessWidget {
  const ImporteConSigno(this.menores, this.moneda, {this.apagado = false, super.key});

  final int menores;
  final String moneda;

  /// Cancelado: ya no cuenta.
  final bool apagado;

  @override
  Widget build(BuildContext context) => Text(
    '${menores > 0 ? '+' : ''}${importeEnPantalla(menores, moneda)}',
    textAlign: TextAlign.right,
    style: AppTypography.bodyStrong.copyWith(
      color: apagado
          ? context.colors.textMuted
          : menores > 0
          ? context.colors.success
          : null,
      decoration: apagado ? TextDecoration.lineThrough : null,
      fontFeatures: AppTypography.dataFeatures,
    ),
  );
}

/// La insignia azul de una categoría. Sin ella, una raya.
class EtiquetaDeCategoria extends StatelessWidget {
  const EtiquetaDeCategoria(this.nombre, {super.key});

  final String? nombre;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final nombre = this.nombre;

    if (nombre == null) {
      return Text('—', style: AppTypography.body.copyWith(color: colors.textMuted));
    }

    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 3),
        decoration: BoxDecoration(
          color: colors.accentSoftBg,
          borderRadius: AppRadius.fullRadius,
        ),
        child: Text(
          nombre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.caption.copyWith(
            color: colors.accentText,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// El icono que le toca a una categoría **por su nombre**: las crea cada empresa.
IconData iconoDeCategoria(String? nombre) {
  final n = (nombre ?? '').toLowerCase();

  for (final (palabras, icono) in const [
    (['cobranza'], Icons.handshake_outlined),
    (['intereses'], Icons.percent_outlined),
    (['renta'], Icons.home_work_outlined),
    (['vehículo', 'vehiculo', 'gasolina'], Icons.local_gas_station_outlined),
    (['oficina', 'papelería', 'papeleria'], Icons.print_outlined),
    (['servicios básicos', 'luz', 'agua'], Icons.bolt_outlined),
    (['uniforme', 'equipo'], Icons.checkroom_outlined),
    (['impuesto'], Icons.receipt_long_outlined),
    (['banc', 'comisi'], Icons.account_balance_outlined),
    (['devoluci'], Icons.replay),
    (['otros'], Icons.sell_outlined),
  ]) {
    if (palabras.any(n.contains)) return icono;
  }

  return Icons.label_outline;
}

// ===========================================================================
// El saldo día con día
// ===========================================================================

/// **Cómo se movió el saldo**: sube o baja en escalón el día en que cambió, y se queda.
class EscalonesDeSaldo extends StatelessWidget {
  const EscalonesDeSaldo({
    required this.puntos,
    required this.desde,
    required this.hasta,
    required this.moneda,
    required this.color,
    this.alto = 64,
    this.conFechas = false,
    super.key,
  });

  final List<({DiaDeNegocio dia, int menores})> puntos;
  final DiaDeNegocio desde;
  final DiaDeNegocio hasta;
  final String moneda;
  final Color color;
  final double alto;

  /// Los días de abajo: el primero, el de en medio y el último.
  final bool conFechas;

  @override
  Widget build(BuildContext context) {
    if (puntos.isEmpty) return SizedBox(height: alto);

    final dias = hasta.diasDesde(desde);
    final grafica = Semantics(
      label:
          'El saldo pasó de ${importeEnPantalla(puntos.first.menores, moneda)} a '
          '${importeEnPantalla(puntos.last.menores, moneda)}.',
      child: SizedBox(
        height: alto,
        width: double.infinity,
        child: CustomPaint(
          painter: _Escalones(
            [
              for (final p in puntos)
                (dias == 0 ? 0.0 : p.dia.diasDesde(desde) / dias, p.menores),
            ],
            color,
          ),
        ),
      ),
    );

    if (!conFechas) return grafica;

    return Column(
      spacing: 6,
      children: [
        grafica,
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final d in {desde, if (dias > 1) desde.masDias(dias ~/ 2), hasta})
              Text(
                diaYMesCortos(d),
                style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto),
              ),
          ],
        ),
      ],
    );
  }
}

class _Escalones extends CustomPainter {
  const _Escalones(this.puntos, this.color);

  /// Qué tan a la derecha va (de 0 a 1), y cuánto había.
  final List<(double, int)> puntos;
  final Color color;

  static const _punto = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final saldos = [for (final (_, m) in puntos) m];
    final menor = saldos.reduce(math.min);
    final rango = saldos.reduce(math.max) - menor;
    final ancho = size.width - _punto - 2;
    final alto = size.height - _punto * 4;

    // SIN CAMBIOS va a media altura: pegada abajo parecería que no hay dinero.
    double y(int m) => _punto * 2 + alto * (rango == 0 ? 0.5 : 1 - (m - menor) / rango);

    final linea = Path()..moveTo(puntos.first.$1 * ancho, y(puntos.first.$2));
    var altura = y(puntos.first.$2);

    for (final (x, m) in puntos.skip(1)) {
      linea.lineTo(x * ancho, altura);
      altura = y(m);
      linea.lineTo(x * ancho, altura);
    }
    linea.lineTo(ancho, altura);

    final relleno = Path.from(linea)
      ..lineTo(ancho, size.height)
      ..lineTo(puntos.first.$1 * ancho, size.height)
      ..close();

    canvas
      ..drawPath(
        relleno,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        linea,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(Offset(ancho, altura), _punto + 2, Paint()..color = Colors.white)
      ..drawCircle(Offset(ancho, altura), _punto, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Escalones antes) => antes.puntos != puntos || antes.color != color;
}

// ===========================================================================
// Capturar dinero
// ===========================================================================

/// Lo que los cuadros del dinero necesitan.
typedef DondeFinanzas = ({
  FinanzasRepositorioHttp repositorio,
  String empresaId,
  GuardiaDeSalida guardia,
});

class CampoDeImporte extends StatelessWidget {
  const CampoDeImporte({
    required this.etiqueta,
    required this.campo,
    required this.alCambiar,
    this.falta,
    super.key,
  });

  final String etiqueta;
  final TextEditingController campo;
  final VoidCallback alCambiar;
  final String? falta;

  @override
  Widget build(BuildContext context) => RisegTextField(
    label: etiqueta,
    controller: campo,
    errorText: falta,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
    onChanged: (_) => alCambiar(),
  );
}

/// Un día que ya pasó, o hoy. **No se propone ninguno.**
class CampoDeFecha extends StatelessWidget {
  const CampoDeFecha({
    required this.etiqueta,
    required this.dia,
    required this.alElegir,
    this.falta,
    this.puedeSerFuturo = false,
    this.alLimpiar,
    super.key,
  });

  final String etiqueta;
  final DiaDeNegocio? dia;
  final ValueChanged<DiaDeNegocio> alElegir;
  final String? falta;

  /// Para lo que todavía no pasa: el próximo pago de una deuda.
  final bool puedeSerFuturo;

  /// Donde no poner fecha también vale.
  final VoidCallback? alLimpiar;

  @override
  Widget build(BuildContext context) => RisegDateField(
    label: etiqueta,
    value: dia?.comoFechaLocal,
    errorText: falta,
    lastDate: puedeSerFuturo ? null : DiaDeNegocio.hoy().comoFechaLocal,
    alLimpiar: alLimpiar,
    onChanged: (v) => alElegir(DiaDeNegocio.deFechaLocal(v)),
  );
}

/// **Ninguna cuenta queda en negativo por dinero que sale.** Nulo si alcanza.
///
/// Con [yaSalia] se corrige: ese dinero ya se había descontado de [cuenta]. El servidor lo
/// vuelve a revisar; aquí se dice antes de guardar.
String? siNoAlcanza(CuentaFinanciera cuenta, int sale, {int yaSalia = 0}) {
  final hay = cuenta.saldoMenores + yaSalia;
  if (sale <= hay || sale <= yaSalia) return null;

  String dinero(int menores) => importeEnPantalla(menores, cuenta.moneda);

  return '${cuenta.nombre} tiene ${dinero(hay)}: faltan ${dinero(sale - hay)}.';
}

/// Las cuentas que se pueden elegir, cada una con lo que tiene. [laQueTenia] sigue ahí al
/// corregir, aunque hoy esté inactiva.
///
/// Con [enEfectivo] las cajas van primero y los bancos dicen «se depositó», como al registrar
/// un pago de cliente: el efectivo dice a qué caja entró (decidido el 16-dic-2026).
List<RisegSelectItem<String>> cuentasPorElegir(
  List<CuentaFinanciera> cuentas, {
  CuentaCorta? laQueTenia,
  bool enEfectivo = false,
}) => [
  for (final c in enEfectivo ? [...cuentas.where((c) => c.esCaja), ...cuentas.where((c) => !c.esCaja)] : cuentas)
    RisegSelectItem(
      value: c.id!,
      label: enEfectivo && !c.esCaja ? '${c.etiqueta} · se depositó' : c.etiqueta,
      icono: c.esCaja ? Icons.payments_outlined : Icons.account_balance_outlined,
      detalle: 'Tiene ${importeEnPantalla(c.saldoMenores, c.moneda)}',
    ),
  if (laQueTenia case CuentaCorta(id: final id?, :final nombre)
      when !cuentas.any((c) => c.id == id))
    RisegSelectItem(value: id, label: '$nombre · inactiva'),
];

/// Si entra en efectivo y la empresa no tiene caja, se le dice dónde agregarla. Nulo si no hace falta.
String? siNoHayCaja(List<CuentaFinanciera>? cuentas, {required bool enEfectivo}) =>
    enEfectivo && cuentas != null && !cuentas.any((c) => c.esCaja)
        ? 'Todavía no tienes una caja: agrégala en Finanzas, en Bancos y efectivo.'
        : null;

/// Lo de antes de empezar ya está en el saldo inicial. Nulo si la fecha vale.
String? siEsAntesDeEmpezar(CuentaFinanciera? cuenta, DiaDeNegocio? dia) =>
    switch (cuenta?.empezo) {
      final empezo? when dia != null && dia.diasDesde(empezo) < 0 =>
        '${cuenta!.nombre} empezó el ${fechaDeNegocioCorta(empezo)}.',
      _ => null,
    };

/// El último día que tiene sentido enseñar de [mes]: hoy, si es el que corre.
DiaDeNegocio finDelMes(DiaDeNegocio mes) {
  final hoy = DiaDeNegocio.hoy();

  return mes.anio == hoy.anio && mes.mes == hoy.mes
      ? hoy
      : DiaDeNegocio(mes.mes == 12 ? mes.anio + 1 : mes.anio, mes.mes % 12 + 1, 1).masDias(-1);
}

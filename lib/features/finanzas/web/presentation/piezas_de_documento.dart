import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/branding/fondo_azul_seventra.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../comercial/web/modelos/cobro.dart';
import '../modelos/documento_por_emitir.dart';

/// `$34,800.00`, `−$318.75` si resta, y «—» sin importe. **El peso no se nombra**; otra
/// moneda sí.
String importeEnPantalla(int? menores, [String? moneda = 'MXN']) {
  if (menores == null) return '—';

  final texto = dineroEnPantalla(menores.abs(), moneda ?? '').trim();
  final sinPesos = texto.endsWith(' MXN') ? texto.substring(0, texto.length - 4) : texto;

  return menores < 0 ? '−$sinPesos' : sinPesos;
}

/// `1/ene al 31/ene/2027`, o con los dos años si cambia.
String periodoEnPantalla(DiaDeNegocio inicio, DiaDeNegocio fin) =>
    '${inicio.anio == fin.anio ? diaYMesCortos(inicio) : fechaDeNegocioCorta(inicio)} '
    'al ${fechaDeNegocioCorta(fin)}';

String conMayuscula(String texto) =>
    texto.isEmpty ? texto : '${texto[0].toUpperCase()}${texto.substring(1)}';

/// Los días de un documento y, debajo, por qué no son los del periodo completo.
///
/// Con **un** servicio se dicen los días que de verdad se le cobran. Con varios, cada uno
/// pudo empezar en otro: se dice el periodo y que van juntos.
({String dias, String? nota}) periodoDelDocumento({
  required DiaDeNegocio inicio,
  required DiaDeNegocio fin,
  required List<ServicioDelDocumento> servicios,
  required String juntosEn,
}) {
  if (servicios.length != 1) {
    return (
      dias: periodoEnPantalla(inicio, fin),
      nota: servicios.isEmpty ? null : 'Juntos en $juntosEn',
    );
  }

  final s = servicios.single;
  final empezo = s.inicio != inicio;
  final termino = s.fin != fin;
  final dias = '${s.dias} ${s.dias == 1 ? 'día' : 'días'}';

  return (
    dias: periodoEnPantalla(s.inicio, s.fin),
    nota: switch ((empezo, termino)) {
      (false, false) => null,
      (true, false) => 'Empezó el ${diaYMesCortos(s.inicio)} · $dias',
      (false, true) => 'Terminó el ${diaYMesCortos(s.fin)} · $dias',
      (true, true) => dias,
    },
  );
}

/// De qué documento se habla, bajo el título de cada cuadro.
String subtituloDe(DocumentoPorEmitir d) =>
    '${d.folio} · ${d.cliente} · ${d.nombresDeServicios} · ${d.documento.corto.toLowerCase()}';

class InsigniaDeDocumento extends StatelessWidget {
  const InsigniaDeDocumento(this.estado, this.documento, {super.key});

  final EstadoDeDocumento estado;
  final DocumentoDeCobro documento;

  @override
  Widget build(BuildContext context) => RisegStatusBadge(
    label: estado.nombreEn(documento),
    tone: switch (estado) {
      EstadoDeDocumento.pendiente => RisegStatusTone.warning,
      EstadoDeDocumento.enPreparacion ||
      EstadoDeDocumento.emitido ||
      EstadoDeDocumento.enviado => RisegStatusTone.info,
      EstadoDeDocumento.aceptado => RisegStatusTone.success,
      EstadoDeDocumento.noRequerido || EstadoDeDocumento.cancelado => RisegStatusTone.neutral,
    },
  );
}

/// El recuadro verde de «lo emitido es lo que se esperaba».
class Coincide extends StatelessWidget {
  const Coincide(this.mensaje, {super.key});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.successBg,
        borderRadius: AppRadius.smRadius,
        border: Border.all(color: colors.success.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.xs,
        children: [
          Icon(Icons.check, size: 18, color: colors.success),
          Expanded(
            child: Text(mensaje, style: AppTypography.caption.copyWith(color: colors.success)),
          ),
        ],
      ),
    );
  }
}

/// «Esperado ······ $33,930.00».
class RenglonDeCuenta extends StatelessWidget {
  const RenglonDeCuenta(this.que, this.cuanto, {this.color, this.total = false, super.key});

  final String que;
  final String cuanto;
  final Color? color;
  final bool total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
    child: Row(
      children: [
        Expanded(child: Text(que, style: total ? AppTypography.heading3 : AppTypography.body)),
        Text(
          cuanto,
          style: (total ? AppTypography.heading2 : AppTypography.body).copyWith(
            color: color,
            fontFeatures: AppTypography.dataFeatures,
          ),
        ),
      ],
    ),
  );
}

/// Una cifra grande de arriba: «POR COBRAR · $158,920.50 · 4 cuentas».
class CifraDeDinero extends StatelessWidget {
  const CifraDeDinero(
    this.etiqueta, {
    required this.menores,
    required this.moneda,
    required this.nota,
    this.alerta = false,
    super.key,
  });

  final String etiqueta;

  /// Nulos mientras no se lean.
  final int? menores;
  final String? moneda;
  final String? nota;

  /// En rojo, si hay algo.
  final bool alerta;

  @override
  Widget build(BuildContext context) => CifraGrande(
    etiqueta,
    valor: importeEnPantalla(menores, moneda),
    nota: nota,
    alerta: alerta && (menores ?? 0) > 0,
  );
}

/// La misma, cuando no es dinero: «62.4 %», «11 días».
class CifraGrande extends StatelessWidget {
  const CifraGrande(
    this.etiqueta, {
    required this.valor,
    required this.nota,
    this.alerta = false,
    super.key,
  });

  final String etiqueta;
  final String valor;
  final String? nota;
  final bool alerta;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return RisegCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: AppTypography.label.copyWith(color: colors.textMuted)),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            valor,
            style: AppTypography.heading1.copyWith(
              color: alerta ? colors.error : null,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
          Text(
            nota ?? ' ',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Los datos de una cuenta o de un pago: de quién es, en qué va, «Más», y un renglón por dato.
class TarjetaDeDatos extends StatelessWidget {
  const TarjetaDeDatos({
    required this.titulo,
    required this.insignia,
    required this.renglones,
    required this.acciones,
    required this.llaveDelMenu,
    super.key,
  });

  final String titulo;
  final Widget insignia;
  final List<(String, Widget)> renglones;

  /// Vacías si no puede hacer ninguna: entonces no hay menú.
  final List<RisegMenuAction> acciones;
  final Key llaveDelMenu;

  static Widget fuerte(String texto) =>
      Text(texto, textAlign: TextAlign.right, style: AppTypography.bodyStrong);

  @override
  Widget build(BuildContext context) => RisegTarjeta(
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.md,
          children: [
            Expanded(
              child: Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [Text(titulo, style: AppTypography.heading2), insignia],
              ),
            ),
            if (acciones.isNotEmpty)
              RisegActionsMenu(menuKey: llaveDelMenu, tooltip: 'Más', actions: acciones),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final (i, (que, valor)) in renglones.indexed) ...[
          if (i > 0) const Divider(height: 1),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              spacing: AppSpacing.md,
              children: [
                Text(que, style: AppTypography.body),
                Expanded(child: Align(alignment: Alignment.centerRight, child: valor)),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

/// El recuadro de las cuentas claras: «Lo que falta», «El dinero». [total] va al final.
class RecuadroDeCuentas extends StatelessWidget {
  const RecuadroDeCuentas({
    required this.titulo,
    required this.renglones,
    required this.total,
    super.key,
  });

  final String titulo;
  final List<(String, String)> renglones;
  final (String, String) total;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: context.colors.accent.withValues(alpha: 0.45)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(titulo, style: AppTypography.heading3),
        const SizedBox(height: AppSpacing.xs),
        for (final (que, cuanto) in renglones) RenglonDeCuenta(que, cuanto),
        const Divider(),
        RenglonDeCuenta(total.$1, total.$2, total: true),
      ],
    ),
  );
}

/// Lo principal y, a su derecha, el resumen; si no caben, el resumen va primero.
class EnDosColumnas extends StatelessWidget {
  const EnDosColumnas({required this.principal, required this.resumen, super.key});

  final List<Widget> principal;
  final List<Widget> resumen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, caja) {
      Widget columna(List<Widget> hijos) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: hijos,
      );

      return caja.maxWidth < 980
          ? columna([...resumen, ...principal])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                Expanded(flex: 7, child: columna(principal)),
                Expanded(flex: 3, child: columna(resumen)),
              ],
            );
    },
  );
}

/// «Por cobrar: ~~$33,930.00~~ → **$33,640.00**». Con [separados], los importes a la derecha.
class AntesYDespues extends StatelessWidget {
  const AntesYDespues(
    this.que, {
    required this.antes,
    required this.despues,
    this.separados = false,
    super.key,
  });

  final String que;
  final String antes;
  final String despues;
  final bool separados;

  @override
  Widget build(BuildContext context) {
    final rotulo = Text(que, style: AppTypography.body);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        spacing: AppSpacing.xs,
        children: [
          if (separados) Expanded(child: rotulo) else rotulo,
          if (antes != despues) ...[
            Text(
              antes,
              style: AppTypography.body.copyWith(
                color: context.colors.textMuted,
                decoration: TextDecoration.lineThrough,
                fontFeatures: AppTypography.dataFeatures,
              ),
            ),
            const Text('→'),
          ],
          Text(
            despues,
            style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
          ),
        ],
      ),
    );
  }
}

/// Un paso del documento: cuándo se emite, cuándo se envió, cuándo se espera el pago.
typedef PasoDelDocumento = ({
  String etiqueta,
  String valor,
  String? nota,

  /// Un festivo o un domingo. **Avisa, y no mueve la fecha.**
  String? aviso,
  String? motivo,
});

/// Los pasos en fila con flechas, o uno debajo del otro si no caben.
class PasosDelDocumento extends StatelessWidget {
  const PasosDelDocumento(this.pasos, {super.key});

  final List<PasoDelDocumento> pasos;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, caja) {
      final apilados = caja.maxWidth < 220.0 * pasos.length;
      final flecha = Icon(
        apilados ? Icons.arrow_downward : Icons.arrow_forward,
        size: 18,
        color: context.colors.accent,
      );

      return apilados
          ? Column(
              spacing: AppSpacing.xs,
              children: [
                for (final (i, p) in pasos.indexed) ...[
                  if (i > 0) flecha,
                  _paso(context, p),
                ],
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.xs,
                children: [
                  for (final (i, p) in pasos.indexed) ...[
                    if (i > 0) Center(child: flecha),
                    Expanded(child: _paso(context, p)),
                  ],
                ],
              ),
            );
    },
  );

  Widget _paso(BuildContext context, PasoDelDocumento p) {
    final colors = context.colors;
    final muda = AppTypography.caption.copyWith(color: colors.textMuted);

    return Tooltip(
      message: p.motivo == null ? '' : 'Motivo: ${p.motivo}',
      child: RecuadroAzul(
        hijo: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.etiqueta.toUpperCase(),
              style: AppTypography.label.copyWith(color: colors.textMuted),
            ),
            Text(p.valor, style: AppTypography.heading3),
            if (p.nota case final n?) Text(n, style: muda),
            if (p.aviso case final a? when a != p.nota)
              Text('Cae en: $a', style: muda.copyWith(color: colors.warning)),
          ],
        ),
      ),
    );
  }
}

/// Un dato con su explicación debajo, en gris. La celda más común de la agenda.
class DosRenglones extends StatelessWidget {
  const DosRenglones(
    this.arriba,
    this.abajo, {
    this.estilo = AppTypography.body,
    this.colorDeArriba,
    this.colorDeAbajo,
    super.key,
  });

  final String arriba;
  final String? abajo;
  final TextStyle estilo;
  final Color? colorDeArriba;
  final Color? colorDeAbajo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        arriba,
        style: estilo.copyWith(color: colorDeArriba),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      if (abajo case final a?)
        Text(
          a,
          style: AppTypography.caption.copyWith(
            color: colorDeAbajo ?? context.colors.textMuted,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
    ],
  );
}

/// El marco de los cuadros de la agenda: título, cuerpo que se desplaza y pie.
class CuadroDeDocumento extends StatelessWidget {
  const CuadroDeDocumento({
    required this.titulo,
    required this.subtitulo,
    required this.cuerpo,
    required this.botones,
    this.alPie,
    this.aviso,
    this.ancho = 820,
    super.key,
  });

  final String titulo;

  /// Nulo si el título ya lo dice todo.
  final String? subtitulo;

  final Widget cuerpo;
  final List<Widget> botones;

  /// A la izquierda de los botones.
  final Widget? alPie;

  /// Lo que se rechazó, en rojo y junto a los botones: es a donde se está mirando.
  final String? aviso;

  final double ancho;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ventana = MediaQuery.sizeOf(context);

    return Dialog(
      backgroundColor: colors.surfaceSunken,
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: math.min(ventana.width, ancho),
          maxHeight: math.min(ventana.height, 860),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.heading2),
              if (subtitulo case final s?)
                Text(s, style: AppTypography.caption.copyWith(color: colors.textMuted)),
              const Divider(height: AppSpacing.xl),
              Flexible(
                child: SingleChildScrollView(
                  child: SizedBox(width: double.infinity, child: cuerpo),
                ),
              ),
              const Divider(height: AppSpacing.xl),
              if (aviso case final a?) ...[
                Text(
                  a,
                  key: const Key('documento-aviso'),
                  style: AppTypography.caption.copyWith(color: colors.error),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: alPie == null ? WrapAlignment.end : WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (alPie case final p?) p,
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: botones,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un botón junto a un campo: baja lo que ocupa la etiqueta del campo.
class AlturaDelCampo extends StatelessWidget {
  const AlturaDelCampo(this.boton, {super.key});

  final Widget boton;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 20), child: boton);
}

/// Los campos en una fila del mismo ancho, o uno debajo del otro si no caben.
class EnFila extends StatelessWidget {
  const EnFila(this.hijos, {super.key});

  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, caja) => caja.maxWidth < 180.0 * hijos.length
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: hijos,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [for (final h in hijos) Expanded(child: h)],
          ),
  );
}

/// La franja azul de arriba: lo más importante, y qué sigue con su botón.
class FranjaAzul extends StatelessWidget {
  const FranjaAzul({
    required this.titulo,
    required this.detalle,
    required this.llaveDelBoton,
    this.boton,
    this.alPulsar,
    super.key,
  });

  final String titulo;
  final String detalle;
  final Key llaveDelBoton;

  /// Sin los dos, no hay botón.
  final String? boton;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: AppRadius.lgRadius,
    child: FondoAzulSeventra(
      anchoDeLaPalomita: 240,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: AppTypography.heading3.copyWith(color: Colors.white)),
                  Text(
                    detalle,
                    style: AppTypography.body.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
              if (boton case final b? when alPulsar != null)
                TextButton(
                  key: llaveDelBoton,
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.tinta,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdRadius),
                  ),
                  onPressed: alPulsar,
                  child: Text(b),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Los botones pegados de «‹ Enero 2027 ›» y «Por cobrar | Vencidas…».
class Segmentos extends StatelessWidget {
  const Segmentos({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: AppRadius.mdRadius,
      border: Border.all(color: context.colors.borderSubtle),
    ),
    child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: children),
  );
}

class Segmento extends StatelessWidget {
  const Segmento({required this.texto, required this.marcado, this.alPulsar, super.key});

  final String texto;
  final bool marcado;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      button: alPulsar != null,
      selected: marcado,
      child: Material(
        color: marcado ? colors.accent : Colors.transparent,
        child: InkWell(
          onTap: marcado ? null : alPulsar,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              texto,
              style: (marcado ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                color: marcado ? Colors.white : colors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El recuadro azul suave de los cálculos y de las fechas.
class RecuadroAzul extends StatelessWidget {
  const RecuadroAzul({required this.hijo, super.key});

  final Widget hijo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Color.alphaBlend(colors.accentSoftBg.withValues(alpha: 0.5), colors.surface),
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.accent.withValues(alpha: 0.25)),
      ),
      child: hijo,
    );
  }
}

/// Pregunta antes de tirar lo capturado en un cuadro. Sin cambios, no pregunta.
Future<bool> seSaleDelCuadro(BuildContext context, {required bool hayCambios}) async {
  if (!hayCambios) return true;

  final salir = await RisegDialog.showConfirmation(
    context: context,
    title: '¿Salir sin guardar?',
    message: 'Se pierde lo que capturaste aquí.',
    confirmLabel: 'Salir sin guardar',
    cancelLabel: 'Seguir capturando',
    destructive: true,
  );

  return salir ?? false;
}

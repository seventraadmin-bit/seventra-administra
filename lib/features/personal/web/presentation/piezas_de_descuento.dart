/// **Las piezas de los préstamos y descuentos** (Nómina 8D): los permisos, la etiqueta de cada
/// estado, la barra de lo cobrado, las pastillas de Activos, Liquidados y Cancelados, la opción
/// con su círculo y la caja de «Lo que pasa».
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/descuentos_repositorio_http.dart';
import '../modelos/descuento.dart';
import 'dialogos_de_nomina.dart';
import 'piezas_de_personal.dart';

/// Los actos de un descuento, **cada uno con su permiso**. Verlos es `descuentos.ver`.
typedef PermisosDeDescuentos = ({bool registrar, bool corregir, bool cancelar});

const PermisosDeDescuentos sinPermisosDeDescuentos = (
  registrar: false,
  corregir: false,
  cancelar: false,
);

/// Lo que los cuadros de un descuento necesitan.
typedef DondeDescuento = ({
  DescuentosRepositorioHttp repositorio,
  String empresaId,
  GuardiaDeSalida guardia,
});

/// «1 persona», «5 personas».
String cuantosDe(int n, String uno, String varios) => n == 1 ? '1 $uno' : '$n $varios';

/// «$750.00 · NOM-000062», «$750.00 · jue 31/dic» o «—».
String proximoCobroEnPalabras(ProximoCobro? p, String moneda) => switch (p) {
  null => '—',
  final x => [
    importeEnPantalla(x.importeMenores, moneda),
    if (x.nomina case final n?) n else if (x.dia case final d?) diaDePagoCorto(d),
  ].join(' · '),
};

/// Activo en verde; **«Ya no está» en rojo** si quien debe ya se dio de baja.
class EtiquetaDeDescuento extends StatelessWidget {
  const EtiquetaDeDescuento({required this.estado, this.yaNoEsta = false, super.key});

  final EstadoDeDescuento estado;
  final bool yaNoEsta;

  @override
  Widget build(BuildContext context) => yaNoEsta
      ? const Etiqueta('Ya no está', tono: TonoDeEtiqueta.rojo)
      : Etiqueta(
          estado.nombre,
          tono: switch (estado) {
            EstadoDeDescuento.activo => TonoDeEtiqueta.verde,
            EstadoDeDescuento.liquidado => TonoDeEtiqueta.azul,
            EstadoDeDescuento.cancelado => TonoDeEtiqueta.gris,
          },
        );
}

/// Cobrado en verde, en la nómina en azul, por cobrar en gris, pasó al final en ámbar.
class EtiquetaDePago extends StatelessWidget {
  const EtiquetaDePago(this.pago, {super.key});

  final PagoDelPlan pago;

  @override
  Widget build(BuildContext context) => pago.porDecidir
      ? const Etiqueta('Por decidir', tono: TonoDeEtiqueta.ambar)
      : Etiqueta(
          pago.estado.nombre,
          tono: switch (pago.estado) {
            EstadoDePagoDelPlan.cobrado => TonoDeEtiqueta.verde,
            EstadoDePagoDelPlan.enLaNomina => TonoDeEtiqueta.azul,
            EstadoDePagoDelPlan.porCobrar => TonoDeEtiqueta.gris,
            EstadoDePagoDelPlan.pasoAlFinal => TonoDeEtiqueta.ambar,
            EstadoDePagoDelPlan.cancelado => TonoDeEtiqueta.gris,
          },
        );
}

/// «$1,000.00 de $2,000.00» con su barra.
class BarraDeLoCobrado extends StatelessWidget {
  const BarraDeLoCobrado({
    required this.cobradoMenores,
    required this.importeMenores,
    required this.moneda,
    super.key,
  });

  final int cobradoMenores;
  final int importeMenores;
  final String moneda;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final avance = importeMenores <= 0 ? 0.0 : (cobradoMenores / importeMenores).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Text(
          '${importeEnPantalla(cobradoMenores, moneda)} de ${importeEnPantalla(importeMenores, moneda)}',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        ClipRRect(
          borderRadius: AppRadius.fullRadius,
          child: LinearProgressIndicator(
            value: avance,
            minHeight: 7,
            backgroundColor: colors.neutralBg,
            color: colors.accent,
          ),
        ),
      ],
    );
  }
}

/// «Activos (5)», «Liquidados (6)» y «Cancelados (1)»: **lo cancelado va en su propia pestaña**.
class PastillasDeDescuentos extends StatelessWidget {
  const PastillasDeDescuentos({
    required this.elegida,
    required this.cuantos,
    required this.alElegir,
    super.key,
  });

  final EstadoDeDescuento elegida;

  /// Nulo mientras se lee.
  final int? Function(EstadoDeDescuento) cuantos;
  final ValueChanged<EstadoDeDescuento> alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        for (final e in EstadoDeDescuento.values)
          Semantics(
            button: true,
            selected: e == elegida,
            child: Material(
              color: e == elegida ? AppColors.tinta : colors.surface,
              shape: StadiumBorder(
                side: BorderSide(color: e == elegida ? AppColors.tinta : colors.borderSubtle),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('descuentos-${e.codigo}'),
                onTap: e == elegida ? null : () => alElegir(e),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                  child: Text(
                    '${e.plural} (${cuantos(e) ?? '…'})',
                    style: AppTypography.bodyStrong.copyWith(
                      color: e == elegida ? Colors.white : colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Un aviso ámbar con su icono, su explicación y, si se puede, a dónde ir: «Ver DES-000006 →».
class AvisoConIcono extends StatelessWidget {
  const AvisoConIcono({
    required this.icono,
    required this.titulo,
    required this.detalle,
    this.accion,
    this.alPulsar,
    super.key,
  });

  final IconData icono;
  final String titulo;
  final String detalle;
  final String? accion;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.warningBg,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        side: BorderSide(color: colors.warning.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: accion == null ? null : alPulsar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          child: Row(
            spacing: AppSpacing.md,
            children: [
              Icon(icono, color: colors.warning, size: 26),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: AppTypography.bodyStrong.copyWith(color: colors.warning)),
                    Text(detalle, style: AppTypography.body),
                  ],
                ),
              ),
              if (accion case final a? when alPulsar != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.xxs,
                  children: [
                    Text(a, style: AppTypography.bodyStrong.copyWith(color: colors.accentText)),
                    Icon(Icons.arrow_forward, size: 18, color: colors.accentText),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Una opción grande con su círculo: «Préstamo de dinero», «Cobrar una parte», «Perdonarlo».
class OpcionConCirculo extends StatelessWidget {
  const OpcionConCirculo({
    required this.titulo,
    required this.elegida,
    required this.alElegir,
    this.detalle,
    super.key,
  });

  final String titulo;
  final String? detalle;
  final bool elegida;
  final VoidCallback? alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      button: true,
      selected: elegida,
      child: Material(
        color: elegida ? colors.accentSoftBg : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdRadius,
          side: BorderSide(color: elegida ? colors.accent : colors.borderSubtle, width: elegida ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alElegir,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
            child: Row(
              spacing: AppSpacing.md,
              children: [
                Icon(
                  elegida ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: elegida ? colors.accent : colors.textMuted,
                  size: 24,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titulo, style: AppTypography.bodyStrong),
                      if (detalle case final d?)
                        Text(d, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Una caja con su título y sus renglones: «Lo que pasa al reprogramar».
class CajaDeRenglones extends StatelessWidget {
  const CajaDeRenglones({required this.titulo, required this.renglones, super.key});

  final String titulo;

  /// (lo que pasa, por qué o cómo).
  final List<(String, String)> renglones;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Text(titulo, style: AppTypography.bodyStrong),
          for (final (que, como) in renglones)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.sm,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.check_circle_outline, size: 18, color: colors.accentText),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(que, style: AppTypography.body),
                      Text(como, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ===========================================================================
// El lado azul de los cuadros
// ===========================================================================

/// El encabezado del lado azul: su icono, qué se hace, sobre qué y de quién.
List<Widget> encabezadoDelAzul(IconData icono, String rotulo, String titulo, String? debajo) => [
  IconoClaro(icono),
  const SizedBox(height: AppSpacing.lg),
  RotuloClaro(rotulo),
  Text(titulo, style: AppTypography.heading2.copyWith(color: Colors.white)),
  if (debajo case final d?) TextoClaro(d),
  const SizedBox(height: AppSpacing.lg),
];

/// «Se le cobra / 4 pagos de $750.00 / de su nómina, empezando en la siguiente».
class VidrioDelAzul extends StatelessWidget {
  const VidrioDelAzul({required this.titulo, required this.valor, this.nota, super.key});

  final String titulo;
  final String valor;
  final String? nota;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.md),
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
            style: AppTypography.heading1.copyWith(
              color: Colors.white,
              fontSize: 28,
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

/// Un renglón del lado azul: «Le debemos (NOM-000062) · $1,750.00».
class RenglonDelAzul extends StatelessWidget {
  const RenglonDelAzul(this.titulo, this.valor, {this.debajo, this.resaltado = false, super.key});

  final String titulo;
  final String valor;
  final String? debajo;

  /// En ámbar: «por decidir».
  final bool resaltado;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.18))),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.body.copyWith(color: Colors.white)),
              if (debajo case final d?)
                Text(d, style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto)),
            ],
          ),
        ),
        // FLEXIBLE: un importe cabe siempre; un texto largo («sin mínimo: no avisa») se
        // acomoda en dos líneas en vez de salirse del azul.
        Flexible(
          child: Text(
            valor,
            textAlign: TextAlign.right,
            style: AppTypography.bodyStrong.copyWith(
              color: resaltado ? const Color(0xFFFFD38A) : Colors.white,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Los pagos de un plan sobre el azul. Si son muchos, los dos primeros, «…» y el último.
class PlanEnElAzul extends StatelessWidget {
  const PlanEnElAzul({required this.plan, required this.moneda, super.key});

  final List<PagoDelPlan> plan;
  final String moneda;

  static const _todosHasta = 5;

  @override
  Widget build(BuildContext context) {
    final renglones = <(String, String, String)>[
      if (plan.length <= _todosHasta)
        for (final (i, p) in plan.indexed) _renglon(i, p)
      else ...[
        _renglon(0, plan[0]),
        _renglon(1, plan[1]),
        ('…', '${plan.length - 3} pagos más', ''),
        _renglon(plan.length - 1, plan.last),
      ],
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        children: [
          for (final (i, (que, cuando, cuanto)) in renglones.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: i == 0
                  ? null
                  : BoxDecoration(
                      border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.12))),
                    ),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  SizedBox(
                    width: 62,
                    child: Text(que, style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto)),
                  ),
                  Expanded(
                    child: Text(
                      cuando,
                      style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto),
                    ),
                  ),
                  Text(
                    cuanto,
                    style: AppTypography.bodyStrong.copyWith(
                      color: Colors.white,
                      fontFeatures: AppTypography.dataFeatures,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  (String, String, String) _renglon(int i, PagoDelPlan p) {
    final cuando = [
      if (p.nomina case final n?) n,
      if (p.dia case final d?) diaDePagoCorto(d),
    ].join(' · ');

    return (
      'Pago ${p.numero ?? i + 1}',
      cuando.isEmpty ? 'sin fecha todavía' : cuando,
      importeEnPantalla(p.importeMenores, moneda),
    );
  }
}

/// «4 pagos de $750.00», «De una vez: $3,000.00» o «3 pagos de $333.33 a $333.34».
String pagosEnPalabras(List<PagoDelPlan> plan, String moneda) {
  if (plan.isEmpty) return '—';

  String dinero(int m) => importeEnPantalla(m, moneda);
  final importes = [for (final p in plan) p.importeMenores];
  final menor = importes.reduce((a, b) => a < b ? a : b);
  final mayor = importes.reduce((a, b) => a > b ? a : b);

  if (plan.length == 1) return 'De una vez: ${dinero(menor)}';

  return menor == mayor
      ? '${plan.length} pagos de ${dinero(menor)}'
      : '${plan.length} pagos de ${dinero(menor)} a ${dinero(mayor)}';
}

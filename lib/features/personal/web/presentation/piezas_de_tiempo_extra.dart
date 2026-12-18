/// **Las piezas de los tiempos extra** (Personal 7C): la etiqueta del origen, el icono de cada
/// costo, las pastillas de Registrados y Cancelados, y cómo se dice un periodo.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/modelos/pago.dart';
import '../datos/tiempos_extra_repositorio_http.dart';
import '../modelos/tiempo_extra.dart';
import 'piezas_de_personal.dart';

/// Los tres actos de un tiempo extra, **cada uno con su permiso**.
typedef PermisosDeTiempoExtra = ({bool registrar, bool corregir, bool cancelar});

const PermisosDeTiempoExtra sinPermisosDeTiempoExtra = (
  registrar: false,
  corregir: false,
  cancelar: false,
);

/// Lo que los cuadros de un tiempo extra necesitan.
typedef DondeTiempoExtra = ({
  TiemposExtraRepositorioHttp repositorio,
  String empresaId,
  GuardiaDeSalida guardia,
});

/// Lo que suele costar además del pago: se ofrecen con un toque.
const sugerenciasDeCosto = ['Traslado', 'Apoyo de transporte', 'Recarga telefónica'];

/// Ausencia en rojo, Vacante en ámbar, Otro en gris.
class EtiquetaDeOrigen extends StatelessWidget {
  const EtiquetaDeOrigen(this.origen, {super.key});

  final OrigenDeTiempoExtra origen;

  @override
  Widget build(BuildContext context) => Etiqueta(
    origen.nombre,
    tono: switch (origen) {
      OrigenDeTiempoExtra.ausencia => TonoDeEtiqueta.rojo,
      OrigenDeTiempoExtra.vacante => TonoDeEtiqueta.ambar,
      OrigenDeTiempoExtra.otro => TonoDeEtiqueta.gris,
    },
  );
}

/// El icono de un costo **por su nombre**: cada quien escribe el suyo.
IconData iconoDeCosto(String concepto) {
  final c = concepto.toLowerCase();

  if (c.contains('traslado') || c.contains('transporte') || c.contains('taxi')) {
    return Icons.directions_car_outlined;
  }
  if (c.contains('recarga') || c.contains('tel')) return Icons.phone_android_outlined;
  if (c.contains('comida') || c.contains('alimento')) return Icons.restaurant_outlined;

  return Icons.receipt_long_outlined;
}

/// El icono de una pieza de dinero.
IconData iconoDePieza(PiezaDeDinero p, {required bool esPago}) => p.conTarjeta
    ? Icons.credit_card
    : esPago
    ? Icons.payments_outlined
    : iconoDeCosto(p.concepto);

/// «Efectivo · Caja chica Matriz» o «Tarjeta · BBVA Oro Empresarial».
String comoSePago(PiezaDeDinero p) =>
    '${p.conTarjeta ? FormaDePago.tarjeta.nombre : p.forma.nombre} · ${p.deDonde}';

/// «del 1 al 17 de diciembre», «del 20 de noviembre al 17 de diciembre».
String periodoEnPalabras(DiaDeNegocio desde, DiaDeNegocio hasta) {
  if (desde.anio != hasta.anio) {
    return 'del ${desde.dia} de ${mesCompleto(desde)} de ${desde.anio} '
        'al ${hasta.dia} de ${mesCompleto(hasta)} de ${hasta.anio}';
  }
  if (desde.mes != hasta.mes) {
    return 'del ${desde.dia} de ${mesCompleto(desde)} al ${hasta.dia} de ${mesCompleto(hasta)}';
  }

  return 'del ${desde.dia} al ${hasta.dia} de ${mesCompleto(hasta)}';
}

/// «3 por faltas, 2 por vacantes y 1 por otro motivo». Sin los que van en cero.
String porOrigenEnPalabras(ResumenDeTiemposExtra r) {
  final partes = [
    if (r.porFaltas > 0) '${r.porFaltas} por ${r.porFaltas == 1 ? 'falta' : 'faltas'}',
    if (r.porVacantes > 0) '${r.porVacantes} por ${r.porVacantes == 1 ? 'vacante' : 'vacantes'}',
    if (r.porOtroMotivo > 0)
      '${r.porOtroMotivo} por ${r.porOtroMotivo == 1 ? 'otro motivo' : 'otros motivos'}',
  ];

  return switch (partes.length) {
    0 => 'Ninguna en este periodo',
    1 => partes.single,
    _ => '${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}',
  };
}

/// «Registrados · 6» y «Cancelados · 1»: **lo cancelado va en su propia pestaña**.
class PastillasDeEstado extends StatelessWidget {
  const PastillasDeEstado({
    required this.elegida,
    required this.cuantas,
    required this.alElegir,
    super.key,
  });

  final EstadoDeTiempoExtra elegida;

  /// Nulo mientras se lee. Con «+» si hay más páginas.
  final Map<EstadoDeTiempoExtra, String> cuantas;
  final ValueChanged<EstadoDeTiempoExtra> alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        for (final e in EstadoDeTiempoExtra.values)
          Semantics(
            button: true,
            selected: e == elegida,
            child: Material(
              color: e == elegida ? colors.accent : colors.surface,
              shape: StadiumBorder(
                side: BorderSide(color: e == elegida ? colors.accent : colors.borderSubtle),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('tiempos-extra-${e.codigo}'),
                onTap: e == elegida ? null : () => alElegir(e),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  child: Text(
                    '${e.plural} · ${cuantas[e] ?? '…'}',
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

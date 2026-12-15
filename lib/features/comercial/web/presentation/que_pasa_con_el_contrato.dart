/// **QUÉ SE DICE DE UN CONTRATO POR ATENDER**, y con qué urgencia.
///
/// En un solo sitio porque lo enseñan dos: la campana y la lista que abre su «Ver todos».
library;

import '../../../../core/avisos/escalones_de_aviso.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/contrato.dart' show EstatusDeContrato;
import '../modelos/contrato_por_atender.dart';

/// La frase y el tono. [hoy] llega de fuera, como en las insignias.
({String texto, RisegStatusTone tono}) quePasaConElContrato(
  ContratoPorAtender c, {
  required DiaDeNegocio hoy,
}) {
  final cuando = fechaDeNegocioCorta(c.fecha);
  final faltan = c.fecha.diasDesde(hoy);

  return switch (c.motivo) {
    MotivoDeAtencion.plazoDeAvisoPasado => (
      texto: 'Se pasó la fecha para avisar: era el $cuando',
      tono: RisegStatusTone.error,
    ),
    MotivoDeAtencion.operaSinContrato => (
      texto:
          '${c.contrato.estatus == EstatusDeContrato.terminado ? 'Terminó' : 'Venció'} '
          'el $cuando y ${_losQueSiguen(c)}',
      tono: RisegStatusTone.warning,
    ),
    MotivoDeAtencion.avisarAlCliente => (
      texto: switch (faltan) {
        <= 0 => 'Hoy es el último día para avisar',
        1 => 'Queda 1 día para avisar, hasta el $cuando',
        _ => 'Quedan $faltan días para avisar, hasta el $cuando',
      },
      tono: RisegStatusTone.warning,
    ),
    MotivoDeAtencion.porVencer => (
      texto: switch (faltan) {
        <= 0 => 'Vence hoy',
        1 => 'Vence en 1 día, el $cuando',
        _ => 'Vence en $faltan días, el $cuando',
      },
      tono: faltan <= escalonMasCortoDeAvisoEnDias
          ? RisegStatusTone.warning
          : RisegStatusTone.neutral,
    ),
    null => (
      texto: 'Revisa este contrato: $cuando',
      tono: RisegStatusTone.neutral,
    ),
  };
}

/// «sus servicios siguen activos» sólo cuando son todos: con uno de tres, sería falso.
String _losQueSiguen(ContratoPorAtender c) {
  final cuantos = c.serviciosSinContrato;

  if (c.servicios == 1) return 'su servicio sigue activo';
  if (cuantos >= c.servicios) return 'sus servicios siguen activos';

  return cuantos == 1
      ? '1 de sus servicios sigue activo'
      : '$cuantos de sus servicios siguen activos';
}

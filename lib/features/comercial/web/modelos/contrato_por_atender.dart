import '../../../../core/fechas/dia_de_negocio.dart';
import 'contrato.dart';

/// Por qué un contrato pide algo. **Lo decide el servidor**: la pantalla pone la frase y el
/// color, nunca si toca avisar.
enum MotivoDeAtencion {
  plazoDeAvisoPasado('notice_missed'),
  operaSinContrato('without_contract'),
  avisarAlCliente('notice_due'),
  porVencer('expiring');

  const MotivoDeAtencion(this.codigo);

  final String codigo;

  static MotivoDeAtencion? deCodigo(String codigo) {
    for (final m in values) {
      if (m.codigo == codigo) return m;
    }

    return null;
  }
}

/// Un renglón de «Contratos por atender»: el contrato más lo que hace falta para leerlo
/// **fuera de su cliente**.
class ContratoPorAtender {
  const ContratoPorAtender({
    required this.contrato,
    required this.cliente,
    required this.servicios,
    required this.serviciosSinContrato,
    required this.motivoCrudo,
    required this.fecha,
  });

  factory ContratoPorAtender.deJson(Map<String, dynamic> json) =>
      ContratoPorAtender(
        contrato: Contrato.deJson(json['contract'] as Map<String, dynamic>),
        cliente: json['clientName'] as String,
        servicios: json['serviceCount'] as int,
        serviciosSinContrato: json['uncoveredServiceCount'] as int,
        motivoCrudo: json['reason'] as String,
        fecha: DiaDeNegocio.deTexto(json['reasonDate'] as String)!,
      );

  final Contrato contrato;
  final String cliente;

  /// Cuántos servicios cubre.
  final int servicios;

  /// Cuántos de ellos siguen activos y ya no tienen ningún contrato vigente.
  final int serviciosSinContrato;

  /// Crudo, por lo mismo que el estatus del contrato: un motivo que esta versión no conozca
  /// tiene que verse, no tirar la lista.
  final String motivoCrudo;

  /// La fecha del motivo: la que la frase nombra.
  final DiaDeNegocio fecha;

  MotivoDeAtencion? get motivo => MotivoDeAtencion.deCodigo(motivoCrudo);
}

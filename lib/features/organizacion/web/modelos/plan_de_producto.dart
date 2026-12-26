import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../cumple/web/modelos/estado_comercial.dart';

/// EL PLAN DE UN PRODUCTO QUE NO ES ADMINISTRA —hoy, Cumple—, para Configuración › Empresas
/// y plan cuando se está en ese producto. Sale de
/// `GET /organizations/{id}/products/{producto}/plan`.
///
/// Existe porque `/capacity` y `/subscription` son **de Administra por contrato**: en Cumple
/// enseñaban el plan de Administra (el dueño lo vio el 23-dic-2026: «cuando estoy en cumple
/// y voy a configuración debería cargar lo de cumple»).
///
/// **El uso puede venir nulo**: Cumple todavía no mide lo que se consume, y un cero diría
/// «no usas nada». Sin uso se enseña solo lo contratado.
class PlanDeProducto {
  const PlanDeProducto({
    required this.producto,
    required this.nombreDelProducto,
    required this.planCodigo,
    required this.planNombre,
    required this.estado,
    required this.capacidades,
    this.periodo,
    this.modulos = const [],
    this.comercial,
  });

  final String producto;
  final String nombreDelProducto;
  final String planCodigo;

  /// «Cumple Esencial». Si el servidor no lo manda, el código.
  final String planNombre;
  final String estado;

  /// `monthly`, `annual`… tal cual; la pantalla lo dice en palabras.
  final String? periodo;
  final List<String> modulos;
  final List<CapacidadDelPlan> capacidades;

  /// CU-10 · en qué va el cobro por periodo; nulo en los productos sin él (Administra).
  final EstadoComercialDeCumple? comercial;

  static Result<PlanDeProducto> desdeJson(Map<String, Object?> json) {
    final producto = json['productCode'];
    final codigo = json['planCode'];
    if (producto is! String || codigo is! String) {
      return const Result.failure(
        ApiJsonInvalidoFailure('El plan del producto no trae su producto o su plan.'),
      );
    }

    final nombre = json['planName'];
    final periodo = json['billingPeriod'];
    final modulos = json['moduleCodes'];
    final capacidades = json['capacities'];

    return Result.ok(
      PlanDeProducto(
        producto: producto,
        nombreDelProducto: json['productName'] is String ? json['productName']! as String : producto,
        planCodigo: codigo,
        planNombre: nombre is String && nombre.trim().isNotEmpty ? nombre : codigo,
        estado: json['status'] is String ? json['status']! as String : '',
        periodo: periodo is String ? periodo : null,
        modulos: [
          if (modulos is List)
            for (final m in modulos)
              if (m is String) m,
        ],
        comercial: EstadoComercialDeCumple.deJson(json['commercial']),
        capacidades: [
          if (capacidades is List)
            for (final c in capacidades.whereType<Map<dynamic, dynamic>>())
              if (CapacidadDelPlan.desdeJson(c) case final cap?) cap,
        ],
      ),
    );
  }
}

/// Una capacidad contratada: «Proveedores vigilados · 10».
class CapacidadDelPlan {
  const CapacidadDelPlan({
    required this.clave,
    required this.nombre,
    required this.unidad,
    required this.contratado,
    this.uso,
  });

  final String clave;
  final String nombre;

  /// `byte` para el espacio; lo demás se cuenta por piezas.
  final String unidad;

  /// Lo incluido más los adicionales.
  final int contratado;

  /// Nulo mientras el producto no lo mida.
  final int? uso;

  bool get esEspacio => unidad == 'byte';

  static CapacidadDelPlan? desdeJson(Map<dynamic, dynamic> json) {
    final clave = json['meterKey'];
    final contratado = json['contractedQuantity'];
    if (clave is! String || contratado is! num) return null;
    final nombre = json['meterName'];
    final uso = json['usage'];
    return CapacidadDelPlan(
      clave: clave,
      nombre: nombre is String && nombre.trim().isNotEmpty ? nombre : clave,
      unidad: json['meterUnit'] is String ? json['meterUnit']! as String : '',
      contratado: contratado.toInt(),
      uso: uso is num ? uso.toInt() : null,
    );
  }
}

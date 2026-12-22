import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';

/// ETAPA 14 · **Lo que el plan permite y lo que ya se usa**, para Configuración › Empresas
/// y plan. Sale de `GET /organizations/{id}/capacity`.
///
/// Empresas y accesos son **topes**: no se pueden pasar. Los empleados son una cuenta
/// **medida**: pasarse no bloquea nada, tiene un margen y su arreglo es comercial. El
/// espacio se contrata pero **no se mide todavía**, así que no se inventa su uso.
class UsoDelPlan {
  const UsoDelPlan({
    required this.planCodigo,
    required this.estado,
    required this.empresas,
    required this.accesos,
    required this.empleados,
    required this.espacioBytes,
    this.planNombre,
    this.modulos = const [],
    this.periodo,
    this.desde,
    this.termina,
  });

  /// La misma lectura con lo que dice la suscripción (`GET …/subscription`): cada
  /// cuánto se paga, desde cuándo y hasta cuándo. Si esa lectura falla, el uso se
  /// enseña igual: es lo importante.
  UsoDelPlan conSuscripcion(Map<String, Object?> json) {
    final sub = json['subscription'];
    if (sub is! Map) return this;
    final p = sub['billingPeriod'];
    final d = sub['serviceStartsAt'];
    final t = sub['serviceEndsAt'];
    return UsoDelPlan(
      planCodigo: planCodigo,
      planNombre: planNombre,
      estado: estado,
      empresas: empresas,
      accesos: accesos,
      empleados: empleados,
      espacioBytes: espacioBytes,
      modulos: modulos,
      periodo: p is String ? p : null,
      desde: d is String ? DateTime.tryParse(d)?.toLocal() : null,
      termina: t is String ? DateTime.tryParse(t)?.toLocal() : null,
    );
  }

  /// `monthly`, `annual`… tal cual; la pantalla lo dice en palabras.
  final String? periodo;
  final DateTime? desde;

  /// Hasta cuándo está pagado el servicio; nulo si no tiene fin fijado.
  final DateTime? termina;

  final String planCodigo;

  /// El nombre para la gente —«Base»—; si el servidor no lo manda, se enseña el código.
  final String? planNombre;

  /// El estado de la suscripción, tal cual lo dice el servidor.
  final String estado;

  final TopeDelPlan empresas;
  final TopeDelPlan accesos;
  final EmpleadosDelPlan empleados;
  final int espacioBytes;

  /// Los módulos que incluye, en su orden. Vacía si el servidor no los manda.
  final List<String> modulos;

  String get nombreDelPlan => planNombre ?? planCodigo;

  static Result<UsoDelPlan> desdeJson(Map<String, Object?> json) {
    final codigo = json['planCode'];
    final estado = json['subscriptionStatus'];
    final empresas = TopeDelPlan.desdeJson(json['companies']);
    final accesos = TopeDelPlan.desdeJson(json['accesses']);
    final empleados = EmpleadosDelPlan.desdeJson(json['employees']);
    final espacio = json['storage'];
    final bytes = espacio is Map ? espacio['totalBytes'] : null;

    final faltantes = <String>[
      if (codigo is! String) 'planCode',
      if (estado is! String) 'subscriptionStatus',
      if (empresas == null) 'companies',
      if (accesos == null) 'accesses',
      if (empleados == null) 'employees',
      if (bytes is! int) 'storage.totalBytes',
    ];

    if (faltantes.isNotEmpty) {
      return Result.failure(
        ApiRespuestaInesperadaFailure('El uso del plan no trae: ${faltantes.join(', ')}.'),
      );
    }

    final nombre = json['planName'];
    final modulos = json['modules'];

    return Result.ok(
      UsoDelPlan(
        planCodigo: codigo! as String,
        planNombre: nombre is String && nombre.trim().isNotEmpty ? nombre.trim() : null,
        estado: estado! as String,
        empresas: empresas!,
        accesos: accesos!,
        empleados: empleados!,
        espacioBytes: bytes! as int,
        modulos: [
          if (modulos is List)
            for (final m in modulos)
              if (m is String && m.trim().isNotEmpty)
                m.trim()
              else if (m is Map && m['name'] is String)
                (m['name'] as String).trim(),
        ],
      ),
    );
  }
}

/// Un tope duro: lo del plan, lo adicional, el total y lo que se usa.
class TopeDelPlan {
  const TopeDelPlan({
    required this.incluido,
    required this.adicional,
    required this.total,
    required this.usado,
  });

  final int incluido;
  final int adicional;
  final int total;
  final int usado;

  int get quedan => total - usado < 0 ? 0 : total - usado;
  bool get lleno => usado >= total;

  static TopeDelPlan? desdeJson(Object? json) {
    if (json is! Map) return null;
    final i = json['included'], e = json['extra'], t = json['total'], u = json['usage'];
    if (i is! int || e is! int || t is! int || u is! int) return null;
    return TopeDelPlan(incluido: i, adicional: e, total: t, usado: u);
  }
}

/// La cuenta de empleados: medida, con margen. `usado` nulo es «no se midió», nunca cero.
class EmpleadosDelPlan {
  const EmpleadosDelPlan({
    required this.incluido,
    required this.adicional,
    required this.total,
    required this.margenEnPuntosBase,
    required this.usado,
  });

  final int incluido;
  final int adicional;
  final int total;

  /// El margen, en centésimas de punto: 1000 es 10 %.
  final int margenEnPuntosBase;
  final int? usado;

  static EmpleadosDelPlan? desdeJson(Object? json) {
    if (json is! Map) return null;
    final i = json['included'], e = json['extra'], t = json['total'];
    final m = json['toleranceBasisPoints'], u = json['usage'];
    if (i is! int || e is! int || t is! int || m is! int) return null;
    return EmpleadosDelPlan(
      incluido: i,
      adicional: e,
      total: t,
      margenEnPuntosBase: m,
      usado: u is int ? u : null,
    );
  }
}

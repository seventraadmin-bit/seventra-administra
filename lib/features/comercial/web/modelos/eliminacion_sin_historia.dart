/// D-112 · **Lo que el servidor contesta al preguntarle si algo se puede eliminar.**
///
/// Vale igual para un cliente, un servicio y una línea comercial: las tres rutas
/// `…/deletion-check` responden con la misma forma.
///
/// ## Por qué se pregunta antes y no se intenta de una vez
///
/// Porque la respuesta cambia lo que se le pide a la persona. Si tiene historia, no tiene
/// caso pedirle un motivo para luego decirle que no: se le explica por qué y se le ofrece
/// terminarlo. Sólo si no tiene historia se abre el diálogo del motivo.
///
/// ⚠️ **Que diga «sí» no garantiza que el borrado pase**: entre la pregunta y el borrado
/// alguien pudo capturarle un contrato. Por eso el `DELETE` puede contestar 409
/// `tiene_historia`, y la pantalla también lo explica.
class VerificacionDeEliminacion {
  const VerificacionDeEliminacion({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.sePuede,
    required this.razones,
    required this.mensaje,
  });

  factory VerificacionDeEliminacion.deJson(Map<String, dynamic> json) =>
      VerificacionDeEliminacion(
        id: json['id'] as String,
        codigo: json['code'] as String? ?? '',
        nombre: json['name'] as String? ?? '',
        sePuede: json['canDelete'] as bool,
        razones: [
          for (final r in (json['reasons'] as List?) ?? const []) r as String,
        ],
        mensaje: json['message'] as String? ?? '',
      );

  final String id;

  /// El folio. **En una línea es el folio de su servicio**: la línea no tiene folio propio.
  final String codigo;
  final String nombre;

  /// `canDelete`: no tiene historia y se puede borrar.
  final bool sePuede;

  /// Lo que lo detiene, ya contado por el servidor: «2 contratos», «1 cobro». Vacío si
  /// se puede.
  final List<String> razones;

  /// La frase completa del servidor, lista para enseñarse.
  final String mensaje;
}

/// Lo que se borró, según el servidor: id, folio y nombre.
class EliminadoSinHistoria {
  const EliminadoSinHistoria({
    required this.id,
    required this.codigo,
    required this.nombre,
  });

  factory EliminadoSinHistoria.deJson(Map<String, dynamic> json) =>
      EliminadoSinHistoria(
        id: json['id'] as String,
        codigo: json['code'] as String? ?? '',
        nombre: json['name'] as String? ?? '',
      );

  final String id;
  final String codigo;
  final String nombre;
}

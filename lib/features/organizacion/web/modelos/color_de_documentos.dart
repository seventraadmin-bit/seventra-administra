/// El color con que salen los PDF de una empresa (etapa 15): sus recibos, resguardos y
/// reportes, con su logo y su nombre.
///
/// ## Cinco y no un selector libre
///
/// Un selector de cualquier color deja elegir un amarillo claro sobre el que el texto
/// blanco de los encabezados no se lee, y el documento sale ilegible sin que nadie lo
/// note hasta imprimirlo. Cinco tonos probados sobre papel no pueden salir mal.
///
/// ## Nulo es Marino
///
/// El servidor guarda `documentColor` y lo manda nulo cuando la empresa nunca eligió;
/// un servidor que todavía no conoce el campo no lo manda. **Las dos cosas se leen
/// igual: Marino, el de fábrica**, que es como salían los documentos hasta hoy.
enum ColorDeDocumentos {
  marino('marino', 'Marino', 0xFF1F3A5F),
  verde('verde', 'Verde', 0xFF1E6B4A),
  vino('vino', 'Vino', 0xFF7A1F2B),
  grafito('grafito', 'Grafito', 0xFF2E2E38),
  ambar('ambar', 'Ámbar', 0xFFB45F06);

  const ColorDeDocumentos(this.codigo, this.nombre, this.argb);

  /// Lo que viaja en `documentColor`.
  final String codigo;

  /// Como se le dice a la persona.
  final String nombre;

  /// El color en `0xAARRGGBB`. **Un entero y no un `Color`**: el modelo no depende de
  /// Flutter, y la pantalla lo convierte donde lo pinta.
  final int argb;

  /// El de fábrica.
  static const ColorDeDocumentos deFabrica = marino;

  /// El que corresponde a lo que mandó el servidor.
  ///
  /// **Un código desconocido también es Marino**, y no un error: si mañana el servidor
  /// ofrece un sexto color que esta versión no conoce, la ficha tiene que seguir
  /// abriendo. Lo que no hace es inventar cuál era.
  static ColorDeDocumentos deCodigo(String? codigo) {
    for (final c in values) {
      if (c.codigo == codigo) return c;
    }

    return deFabrica;
  }
}

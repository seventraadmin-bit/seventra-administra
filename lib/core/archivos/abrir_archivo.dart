import 'dart:typed_data';

// `dart:js_interop` sólo existe en el navegador, y esta aplicación también compila para
// Windows: el mismo patrón que `aviso_de_salida_web.dart`.
import 'abrir_archivo_web.dart' if (dart.library.io) 'abrir_archivo_io.dart';

/// Un archivo ya descargado, listo para enseñarse.
class ArchivoParaAbrir {
  const ArchivoParaAbrir({required this.nombre, required this.tipo, required this.bytes});

  final String nombre;

  /// El que dijo el servidor.
  final String tipo;

  final Uint8List bytes;

  /// 🚫 **Un XML nunca se enseña en una pestaña**: abierto ahí podría ejecutar código con la
  /// sesión de quien lo mira. Se descarga, como todo lo que no sea PDF o imagen.
  bool get seVeEnPestana => const {'application/pdf', 'image/png', 'image/jpeg'}.contains(tipo);
}

typedef AbridorDeArchivo = void Function(ArchivoParaAbrir archivo);

/// Los PDF y las imágenes, en otra pestaña; lo demás se descarga.
void abrirArchivo(ArchivoParaAbrir archivo) => abrirEnElNavegador(archivo);

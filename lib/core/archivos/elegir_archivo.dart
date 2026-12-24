import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Un archivo elegido, **con sus bytes**: en el navegador no hay ruta que leer.
class ArchivoElegido {
  const ArchivoElegido({required this.nombre, required this.bytes});

  final String nombre;
  final Uint8List bytes;
}

/// La forma de [elegirArchivo]. Las pantallas la reciben porque una prueba no puede abrir el
/// diálogo del sistema.
typedef SelectorDeArchivo = Future<ArchivoElegido?> Function(List<String> extensiones);

/// Nulo si se canceló. El filtro es comodidad: quien revisa qué archivo es, es el servidor.
Future<ArchivoElegido?> elegirArchivo(List<String> extensiones) async {
  final seleccion = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: extensiones,
    // SIN ESTO, EN EL NAVEGADOR NO LLEGAN LOS BYTES.
    withData: true,
  );

  return switch (seleccion?.files.singleOrNull) {
    PlatformFile(:final name, :final bytes?) => ArchivoElegido(nombre: name, bytes: bytes),
    _ => null,
  };
}

/// La forma de [elegirVariosArchivos], por la misma razón que [SelectorDeArchivo].
typedef SelectorDeVariosArchivos = Future<List<ArchivoElegido>> Function(List<String> extensiones);

/// Varios a la vez («sube todo junto y Cumple lo acomoda»). Vacío si se canceló.
Future<List<ArchivoElegido>> elegirVariosArchivos(List<String> extensiones) async {
  final seleccion = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: extensiones,
    allowMultiple: true,
    withData: true,
  );

  return [
    for (final f in seleccion?.files ?? const <PlatformFile>[])
      if (f.bytes case final bytes?) ArchivoElegido(nombre: f.name, bytes: bytes),
  ];
}

/// Lo poco que la web necesita del navegador para la entrada (Entrada y seguridad,
/// 28-dic-2026): con qué navegador se entra, sacar el enlace de la barra de direcciones y
/// recargar en la raíz. En el escritorio y en las pruebas no hace nada.
library;

export 'navegador_io.dart' if (dart.library.js_interop) 'navegador_web.dart';

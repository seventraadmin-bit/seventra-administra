import 'dart:js_interop';

@JS('navigator.userAgent')
external String get _userAgent;

@JS('history.replaceState')
external void _replaceState(JSAny? estado, String titulo, String direccion);

@JS('location.assign')
external void _assign(String direccion);

/// `navigator.userAgent`.
String agenteDeUsuario() => _userAgent;

/// Cambia la dirección SIN recargar: el enlace de un solo uso no se queda en el historial.
void reemplazarDireccion(String direccion) => _replaceState(null, '', direccion);

/// Va a otra dirección (recargando).
void irA(String direccion) => _assign(direccion);

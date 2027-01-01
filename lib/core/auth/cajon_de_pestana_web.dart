import 'dart:js_interop';

import 'almacen_sesion_por_pestana.dart';

/// El `sessionStorage` de esta pestaña: sobrevive a F5 y no lo ven las demás.
///
/// **VA EN CLARO**, y no es un retroceso: el cifrado de `flutter_secure_storage` en
/// la web guarda su llave en el mismo `localStorage`, así que sólo protege de quien
/// no puede ejecutar scripts en el origen — y ése tampoco puede leer
/// `sessionStorage`. La defensa real sigue siendo la CSP (ver
/// `AlmacenSesionRemotaWeb`, D-30).
class CajonDeLaPestana implements CajonDeTexto {
  const CajonDeLaPestana();

  @override
  Future<String?> leer(String clave) async => _sessionStorage.getItem(clave);

  @override
  Future<void> escribir(String clave, String valor) async =>
      _sessionStorage.setItem(clave, valor);

  @override
  Future<void> borrar(String clave) async => _sessionStorage.removeItem(clave);
}

@JS('sessionStorage')
external _Almacen get _sessionStorage;

extension type _Almacen._(JSObject _) implements JSObject {
  external String? getItem(String clave);
  external void setItem(String clave, String valor);
  external void removeItem(String clave);
}

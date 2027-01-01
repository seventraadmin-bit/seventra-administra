import 'almacen_sesion_por_pestana.dart';

/// Fuera del navegador no hay pestañas: el escritorio usa
/// `AlmacenSesionRemotaWindows` y nunca construye esto. Existe para que el archivo
/// web compile en la VM, y no guarda nada.
class CajonDeLaPestana implements CajonDeTexto {
  const CajonDeLaPestana();

  @override
  Future<String?> leer(String clave) async => null;

  @override
  Future<void> escribir(String clave, String valor) async {}

  @override
  Future<void> borrar(String clave) async {}
}

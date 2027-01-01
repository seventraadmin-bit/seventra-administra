import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'almacen_sesion_por_pestana.dart';
// `sessionStorage` sólo existe en el navegador; en la VM (pruebas) el cajón de la
// pestaña es memoria.
import 'cajon_de_pestana_web.dart'
    if (dart.library.io) 'cajon_de_pestana_io.dart';

/// La credencial de sesión, en el navegador: **una por pestaña** (ver
/// [AlmacenSesionPorPestana], que es donde vive la regla) sobre dos cajones: el
/// `sessionStorage` de la pestaña y el `localStorage` cifrado del origen.
///
/// **No se reutiliza `AlmacenSesionRemotaWindows`**, y no es por el nombre: es que el
/// modelo de seguridad **no es el mismo y conviene no fingir que lo es**.
///
/// En Windows, `flutter_secure_storage` guarda en el **Almacén de Credenciales del
/// sistema**: otro proceso necesita los permisos del usuario para leerlo. En el
/// navegador no hay llavero; el paquete cifra y guarda en el almacenamiento local del
/// origen, así que:
///
///   · **cualquier script que se ejecute en este origen puede leerlo.** La defensa
///     real no es el cifrado del paquete, es que no haya scripts ajenos — o sea, la
///     CSP y no meter dependencias de terceros en la página;
///   · **se borra si el usuario limpia los datos del sitio**, y entonces hay que
///     volver a entrar. Eso no es un fallo: es lo que hace cualquier aplicación web;
///   · **no viaja entre dispositivos ni entre navegadores.**
///
/// 🚫 **PENDIENTE(D-30) ANTES DEL PILOTO, no antes de producción.** Lo que de verdad reduce
/// el daño si el almacenamiento se filtra es que el *refresh token* viva en una
/// cookie `HttpOnly` que JavaScript no pueda leer — y eso lo decide el **backend**,
/// no esta clase.
///
/// **El límite es el piloto y no producción porque el piloto ya trae datos reales de
/// RISEG**: nombres de empleados, sueldos e INE. Un token robado de este
/// almacenamiento abre una sesión con todo eso detrás, y los dos permisos protegidos
/// —`personal.sueldo.ver` y `personal.sensitive.read`— no defienden de una sesión
/// legítima robada: defienden de un usuario sin permiso.
///
/// Contra el **ensayo**, con datos inventados, el riesgo es aceptable y está escrito.
/// Con datos del piloto dentro, ya no lo es.
class AlmacenSesionRemotaWeb extends AlmacenSesionPorPestana {
  const AlmacenSesionRemotaWeb()
    : super(
        compartido: const CajonSeguroDelOrigen(),
        pestana: const CajonDeLaPestana(),
      );
}

/// El `localStorage` del origen, a través de `flutter_secure_storage` (cifrado),
/// como antes de que hubiera credencial por pestaña.
class CajonSeguroDelOrigen implements CajonDeTexto {
  const CajonSeguroDelOrigen({FlutterSecureStorage? almacen})
    : _almacen = almacen ?? const FlutterSecureStorage();

  final FlutterSecureStorage _almacen;

  @override
  Future<String?> leer(String clave) => _almacen.read(key: clave);

  @override
  Future<void> escribir(String clave, String valor) =>
      _almacen.write(key: clave, value: valor);

  @override
  Future<void> borrar(String clave) => _almacen.delete(key: clave);
}

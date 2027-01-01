import 'dart:convert';

import 'almacen_sesion_remota.dart';
import 'sesion_remota.dart';

/// Un cajón de texto con clave: `localStorage`, `sessionStorage` o memoria.
///
/// Existe para que [AlmacenSesionPorPestana] —que es donde vive la regla— sea
/// código Dart puro y se pueda probar en la VM con cajones en memoria. Las
/// implementaciones del navegador son dos líneas cada una.
abstract interface class CajonDeTexto {
  Future<String?> leer(String clave);

  Future<void> escribir(String clave, String valor);

  Future<void> borrar(String clave);
}

/// Lo implementa el almacén que necesita distinguir **entrar** de **rotar**.
///
/// Sólo en la web importa: entrar cambia la «sesión por omisión» para las pestañas
/// nuevas; rotar el token no debe cambiarla. El gestor pregunta por esta interfaz
/// y, si el almacén no la tiene (escritorio), escribe como siempre.
abstract interface class AlmacenQueDistingueLaEntrada {
  Future<void> escribirAlEntrar(CredencialRemota credencial);
}

/// La credencial de sesión **por pestaña**, en el navegador.
///
/// ## El fallo que esto arregla (1-ene-2027)
///
/// Antes había UNA credencial por origen, en `localStorage`. Con Cumple abierto
/// como facturación en una pestaña y Administra como el Maestro en otra, la última
/// que entraba sobrescribía la credencial; al recargar la primera —o al navegar con
/// recarga—, `restaurar` leía la del Maestro y **la pestaña de facturación se volvía
/// Maestro con todos sus permisos**. La regla del dueño es la contraria: el correo
/// abre lo que tiene asociado; ni la misma empresa ni la misma computadora mezclan
/// identidades.
///
/// ## Dónde queda cada cosa
///
///  · **`sessionStorage` de la pestaña** ([pestana]): la credencial con la que
///    entró esta pestaña, y **la identidad** de la pestaña, que se conserva aunque
///    la credencial se borre. Sobrevive a F5 y no la ven las demás pestañas.
///  · **`localStorage` del origen** ([compartido]):
///      - la **sesión por omisión**: la del último que entró. Sólo la toma una
///        pestaña NUEVA, que aún no tiene identidad;
///      - la **última credencial de cada sesión**, para que dos pestañas de la
///        misma sesión se pasen el token rotado y ninguna presente uno ya
///        consumido (el candado entre pestañas serializa; esto entrega el token).
///
/// ## La regla que no se rompe
///
/// **Una pestaña con identidad nunca devuelve una credencial de otra identidad.**
/// Si la suya ya no está, [leer] devuelve `null` y el portón pide entrar de nuevo.
class AlmacenSesionPorPestana
    implements AlmacenSesionRemota, AlmacenQueDistingueLaEntrada {
  const AlmacenSesionPorPestana({
    required CajonDeTexto compartido,
    required CajonDeTexto pestana,
    DateTime Function()? ahora,
  }) : _compartido = compartido,
       _pestana = pestana,
       _ahora = ahora;

  final CajonDeTexto _compartido;
  final CajonDeTexto _pestana;
  final DateTime Function()? _ahora;

  /// La sesión por omisión: **la misma clave de siempre**, así que quien ya tenía
  /// sesión antes de este cambio la conserva (como pestaña nueva).
  static const String clavePorOmision = AlmacenSesionRemotaWindows.nombreClave;

  /// La última credencial de cada sesión viva, en un solo mapa `sessionId → blob`.
  static const String claveDeSesiones = '$clavePorOmision.sesiones';

  /// La credencial de esta pestaña (en `sessionStorage`).
  static const String claveDePestana = '$clavePorOmision.pestana';

  /// La identidad de esta pestaña. **No se borra al cerrar sesión**: es lo que
  /// impide que, tras un cierre o un 401, la pestaña tome la sesión de otro.
  static const String claveDeIdentidad = '$clavePorOmision.pestana.identidad';

  /// Un tope para el mapa de sesiones: las que se cierran sin despedirse
  /// (pestaña cerrada, datos caducados) no deben acumularse sin fin.
  static const int maximoDeSesiones = 20;

  DateTime _hoy() => (_ahora ?? DateTime.now)().toUtc();

  @override
  Future<CredencialRemota?> leer() async {
    final propia = await _leerCredencial(_pestana, claveDePestana);

    if (propia != null) {
      // SE PREFIERE LA ÚLTIMA DE LA MISMA SESIÓN: otra pestaña de la misma
      // sesión pudo rotar el token, y presentar el de aquí sería reutilizarlo.
      // La misma identidad se comprueba igual, aunque la sesión ya la implica. Se
      // compara el blob entero (token y caducidad) para no tocar el token aquí.
      final ultima = (await _leerSesiones())[propia.sessionId];

      if (ultima != null &&
          ultima.identityId == propia.identityId &&
          ultima.aTexto() != propia.aTexto()) {
        await _escribirSeguro(_pestana, claveDePestana, ultima.aTexto());
        return ultima;
      }

      return propia;
    }

    // SIN CREDENCIAL PROPIA. Si la pestaña ya tuvo identidad, sólo vale una
    // credencial de ESA identidad; si no tuvo nunca, es una pestaña nueva y toma la
    // del último que entró.
    final identidad = await _leerSeguro(_pestana, claveDeIdentidad);
    var porOmision = await _leerCredencial(_compartido, clavePorOmision);

    if (porOmision == null) return null;

    if (identidad != null && identidad != porOmision.identityId) return null;

    final ultima = (await _leerSesiones())[porOmision.sessionId];
    if (ultima != null && ultima.identityId == porOmision.identityId) {
      porOmision = ultima;
    }

    await _escribirSeguro(_pestana, claveDePestana, porOmision.aTexto());
    await _escribirSeguro(_pestana, claveDeIdentidad, porOmision.identityId);

    return porOmision;
  }

  /// Rotar (o cualquier escritura que no sea entrar): la pestaña y su sesión.
  /// La sesión por omisión sólo cambia si es **de la misma sesión** (o no hay).
  @override
  Future<void> escribir(CredencialRemota credencial) =>
      _escribir(credencial, sustituirPorOmision: false);

  /// Entrar: además, pasa a ser la sesión por omisión de las pestañas nuevas.
  @override
  Future<void> escribirAlEntrar(CredencialRemota credencial) =>
      _escribir(credencial, sustituirPorOmision: true);

  Future<void> _escribir(
    CredencialRemota credencial, {
    required bool sustituirPorOmision,
  }) async {
    final texto = credencial.aTexto();

    await _escribirSeguro(_pestana, claveDePestana, texto);
    await _escribirSeguro(_pestana, claveDeIdentidad, credencial.identityId);

    final sesiones = await _leerSesiones();
    sesiones[credencial.sessionId] = credencial;
    await _guardarSesiones(sesiones);

    if (!sustituirPorOmision) {
      final porOmision = await _leerCredencial(_compartido, clavePorOmision);
      if (porOmision != null && porOmision.sessionId != credencial.sessionId) {
        return;
      }
    }

    await _escribirSeguro(_compartido, clavePorOmision, texto);
  }

  /// Cierra **la identidad de esta pestaña** y nada más.
  ///
  /// Se borra la credencial de la pestaña y la de su sesión; la sesión por omisión
  /// sólo si es **de la misma identidad**. La identidad de la pestaña se conserva
  /// (ver [claveDeIdentidad]). Otra identidad abierta en otra pestaña no se toca.
  @override
  Future<void> borrar() async {
    final propia = await _leerCredencial(_pestana, claveDePestana);

    await _borrarSeguro(_pestana, claveDePestana);

    if (propia == null) return;

    final sesiones = await _leerSesiones();
    if (sesiones.remove(propia.sessionId) != null) {
      await _guardarSesiones(sesiones);
    }

    final porOmision = await _leerCredencial(_compartido, clavePorOmision);
    if (porOmision != null && porOmision.identityId == propia.identityId) {
      await _borrarSeguro(_compartido, clavePorOmision);
    }
  }

  // -------------------------------------------------------------------------

  Future<Map<String, CredencialRemota>> _leerSesiones() async {
    final texto = await _leerSeguro(_compartido, claveDeSesiones);
    if (texto == null) return {};

    try {
      final crudo = jsonDecode(texto);
      if (crudo is! Map<String, dynamic>) return {};

      final hoy = _hoy();
      final sesiones = <String, CredencialRemota>{};

      for (final MapEntry(:key, :value) in crudo.entries) {
        if (value is! String) continue;
        final credencial = CredencialRemota.desdeTexto(value);
        if (credencial == null || credencial.sessionId != key) continue;
        if (credencial.haCaducado(hoy)) continue;
        sesiones[key] = credencial;
      }

      return sesiones;
    } on Object {
      return {};
    }
  }

  Future<void> _guardarSesiones(Map<String, CredencialRemota> sesiones) async {
    // Las de caducidad más lejana se quedan si hay que recortar.
    final orden = sesiones.values.toList()
      ..sort((a, b) => b.refreshExpiresAt.compareTo(a.refreshExpiresAt));

    final recortadas = orden.take(maximoDeSesiones);

    if (recortadas.isEmpty) {
      await _borrarSeguro(_compartido, claveDeSesiones);
      return;
    }

    await _escribirSeguro(
      _compartido,
      claveDeSesiones,
      jsonEncode({for (final c in recortadas) c.sessionId: c.aTexto()}),
    );
  }

  Future<CredencialRemota?> _leerCredencial(
    CajonDeTexto cajon,
    String clave,
  ) async {
    final texto = await _leerSeguro(cajon, clave);
    if (texto == null) return null;

    return CredencialRemota.desdeTexto(texto);
  }

  // TODA OPERACIÓN DEL NAVEGADOR PUEDE FALLAR Y NO DEBE TUMBAR NADA: en una ventana
  // privada o con los datos del sitio bloqueados, el acceso lanza. Leer mal es «no
  // hay credencial»; no poder escribir cuesta volver a entrar al recargar.

  static Future<String?> _leerSeguro(CajonDeTexto cajon, String clave) async {
    try {
      final texto = await cajon.leer(clave);
      return (texto == null || texto.isEmpty) ? null : texto;
    } on Object {
      return null;
    }
  }

  static Future<void> _escribirSeguro(
    CajonDeTexto cajon,
    String clave,
    String valor,
  ) async {
    try {
      await cajon.escribir(clave, valor);
    } on Object {
      // Ver arriba.
    }
  }

  static Future<void> _borrarSeguro(CajonDeTexto cajon, String clave) async {
    try {
      await cajon.borrar(clave);
    } on Object {
      // Si no se puede borrar, la sesión ya se invalidó en el servidor.
    }
  }
}

/// Un cajón en memoria. Lo usan las pruebas y el sustituto del escritorio del
/// cajón de pestaña (que en Windows nunca se construye).
class CajonEnMemoria implements CajonDeTexto {
  final Map<String, String> valores = {};

  @override
  Future<String?> leer(String clave) async => valores[clave];

  @override
  Future<void> escribir(String clave, String valor) async =>
      valores[clave] = valor;

  @override
  Future<void> borrar(String clave) async => valores.remove(clave);
}

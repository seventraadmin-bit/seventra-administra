import 'package:shared_preferences/shared_preferences.dart';

/// Dónde se recuerda la última Company elegida.
///
/// GUARDA UN IDENTIFICADOR Y NADA MÁS. No el nombre, no la Organization, no los
/// módulos, no los permisos, no `restricted`, no el contexto: todo eso es autoridad
/// del servidor y cachearlo como verdad produciría una interfaz que muestra
/// permisos de ayer. Lo único que se persiste es **qué empresa abrir primero**, y
/// eso se vuelve a validar siempre contra la lista real (ver `GestorDeCompany`).
///
/// NO ES SECURE STORAGE, y la razón es conceptual antes que práctica: un
/// `companyId` no es una credencial. Guardarlo en DPAPI junto al token de refresco
/// lo vestiría de secreto y ataría una preferencia de interfaz al ciclo de vida de
/// la sesión, cuando debe sobrevivir a un cierre de sesión igual que el tema claro
/// u oscuro.
///
/// **En la web SÍ se indexa por Identity** (1-ene-2027). En el mismo navegador
/// pueden estar abiertas dos identidades a la vez —facturación en Cumple y el
/// Maestro en Administra— y con una sola clave la empresa que eligió una se volvía
/// la recordada de la otra. El servidor seguía descartando lo que no estuviera en
/// la lista de cada una, pero la regla del dueño es que nada se mezcle. La clave
/// lleva el `identityId` (un UUID), **nunca el correo**: no mete un dato personal
/// en claro.
///
/// En el escritorio no se pasa identidad y la clave es la de siempre.
abstract interface class AlmacenCompanyRecordada {
  Future<String?> leer();

  Future<void> escribir(String companyId);

  Future<void> borrar();
}

/// Implementación real — `shared_preferences`, con la convención de clave que ya
/// usa el proyecto (`riseg_one.theme_mode`).
///
/// Deliberadamente separado de Drift, que se reserva para datos de negocio: la
/// empresa que alguien abrió la última vez en este equipo es una preferencia de
/// interfaz, y meterla en la base la incluiría en los respaldos y viajaría a otra
/// instalación al restaurarlos.
class AlmacenCompanyRecordadaPreferencias implements AlmacenCompanyRecordada {
  const AlmacenCompanyRecordadaPreferencias({String? Function()? identidad})
    : _identidad = identidad;

  static const String nombreClave = 'riseg_one.company_activa';

  /// Quién es la identidad activa en este momento (en la web, la de la pestaña).
  /// Sin ella, o si devuelve `null`, se usa [nombreClave] tal cual.
  final String? Function()? _identidad;

  /// La clave para [identityId], o la de siempre si no hay identidad.
  static String claveDe(String? identityId) =>
      (identityId == null || identityId.isEmpty)
      ? nombreClave
      : '$nombreClave.$identityId';

  String get _clave => claveDe(_identidad?.call());

  @override
  Future<String?> leer() async {
    final prefs = await SharedPreferences.getInstance();
    final guardado = prefs.getString(_clave);

    if (guardado == null) return null;

    final limpio = guardado.trim();
    return limpio.isEmpty ? null : limpio;
  }

  @override
  Future<void> escribir(String companyId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clave, companyId);
  }

  @override
  Future<void> borrar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_clave);
  }
}

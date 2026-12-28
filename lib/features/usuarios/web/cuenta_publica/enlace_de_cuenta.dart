/// ENTRADA Y SEGURIDAD (28-dic-2026, D-19) · las páginas de cuenta que abren los enlaces
/// de los correos, ahora dentro de la web (`app.seventra.mx/<página>?token=…`).
///
/// Hasta hoy las servía la API (`IdentityWebEndpoints`); la API conserva sus páginas
/// viejas un tiempo como redirección hacia aquí con el mismo token.
enum PaginaDeCuenta {
  verificarCorreo('/verificar-correo'),
  restablecer('/restablecer'),
  aceptarInvitacion('/aceptar-invitacion'),
  aceptarAcceso('/aceptar-acceso'),
  aceptarProveedor('/aceptar-proveedor');

  const PaginaDeCuenta(this.ruta);

  final String ruta;

  bool get esInvitacion =>
      this == aceptarInvitacion || this == aceptarAcceso || this == aceptarProveedor;

  /// Dónde consulta y acepta cada invitación.
  String? get rutaDeInvitacion => switch (this) {
    aceptarInvitacion => '/invitations',
    aceptarAcceso => '/company-invitations',
    aceptarProveedor => '/cumple-invitations',
    _ => null,
  };
}

/// La página y su enlace, si la dirección es una de ellas.
final class EnlaceDeCuenta {
  const EnlaceDeCuenta(this.pagina, this.token);

  final PaginaDeCuenta pagina;

  /// Vacío si la dirección llegó sin enlace: la página lo dice en vez de fallar.
  final String token;

  @override
  String toString() => 'EnlaceDeCuenta(${pagina.name})';
}

/// Lee la dirección: el camino (`/verificar-correo?token=…`, el de los correos nuevos) o,
/// con la estrategia de almohadilla de esta web, el fragmento (`#/verificar-correo?…`).
/// `/restablecer-contrasena` es el nombre de la página vieja de la API y vale igual.
EnlaceDeCuenta? enlaceDeCuenta(Uri direccion) {
  EnlaceDeCuenta? leer(Uri u) {
    var camino = u.path;
    if (camino.length > 1 && camino.endsWith('/')) camino = camino.substring(0, camino.length - 1);
    if (camino == '/restablecer-contrasena') camino = PaginaDeCuenta.restablecer.ruta;
    final pagina = PaginaDeCuenta.values.where((p) => p.ruta == camino).firstOrNull;
    if (pagina == null) return null;
    final token = (u.queryParameters['token'] ?? u.queryParameters['t'] ?? '').trim();
    return EnlaceDeCuenta(pagina, token);
  }

  final porCamino = leer(direccion);
  if (porCamino != null) return porCamino;

  final fragmento = direccion.fragment;
  if (fragmento.isEmpty) return null;
  final f = Uri.tryParse(fragmento.startsWith('/') ? fragmento : '/$fragmento');
  return f == null ? null : leer(f);
}

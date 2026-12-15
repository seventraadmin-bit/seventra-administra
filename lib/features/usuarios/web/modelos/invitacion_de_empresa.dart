/// Una invitación **por aceptar** a la empresa, tal como la devuelve
/// `GET /companies/{id}/invitations`.
///
/// Las vencidas también vienen —para poder invitar de nuevo con un clic—; las aceptadas
/// y las canceladas no.
class InvitacionDeEmpresa {
  const InvitacionDeEmpresa({
    required this.id,
    required this.correo,
    required this.nombre,
    required this.esMaestro,
    required this.permisos,
    required this.vence,
    required this.vencida,
  });

  factory InvitacionDeEmpresa.deJson(Map<String, dynamic> json) =>
      InvitacionDeEmpresa(
        id: json['id'] as String,
        correo: json['email'] as String,
        nombre: json['displayName'] as String,
        esMaestro: json['role'] == 'maestro',
        permisos: {for (final p in json['permissions'] as List) p as String},
        vence: DateTime.parse(json['expiresAt'] as String),
        vencida: json['isExpired'] as bool,
      );

  final String id;
  final String correo;
  final String nombre;
  final bool esMaestro;
  final Set<String> permisos;
  final DateTime vence;

  /// **Lo dice el servidor** y no el reloj del navegador: de esto depende si todavía
  /// aparta un acceso del plan, y un equipo con la hora mal diría lo contrario.
  final bool vencida;

  String get nombreVisible => nombre.trim().isEmpty ? correo : nombre.trim();
}

/// Lo que pasó al invitar o al reenviar.
///
/// ⚠️ **[correoEnviado] en falso NO es un fallo:** la invitación quedó guardada y aparta
/// su lugar; lo que no salió fue el correo, y se arregla con Reenviar.
class InvitacionEnviada {
  const InvitacionEnviada({
    required this.invitacion,
    required this.correoEnviado,
  });

  factory InvitacionEnviada.deJson(Map<String, dynamic> json) =>
      InvitacionEnviada(
        invitacion: InvitacionDeEmpresa.deJson(
          json['invitation'] as Map<String, dynamic>,
        ),
        correoEnviado: json['emailSent'] as bool,
      );

  final InvitacionDeEmpresa invitacion;
  final bool correoEnviado;
}

/// Qué tiene que ver un correo con **esta** empresa.
enum RelacionConLaEmpresa { ninguna, tieneAcceso, tuvoAcceso, porAceptar }

/// La respuesta a «¿este correo ya está aquí?», antes de invitarlo.
///
/// Habla sólo de esta empresa. Que el correo tenga cuenta en Seventra no se dice, ni el
/// servidor lo manda.
class ConsultaDeCorreo {
  const ConsultaDeCorreo({required this.relacion, this.nombre, this.hasta});

  factory ConsultaDeCorreo.deJson(Map<String, dynamic> json) =>
      ConsultaDeCorreo(
        relacion: switch (json['standing']) {
          'has_access' => RelacionConLaEmpresa.tieneAcceso,
          'had_access' => RelacionConLaEmpresa.tuvoAcceso,
          'pending' => RelacionConLaEmpresa.porAceptar,
          _ => RelacionConLaEmpresa.ninguna,
        },
        nombre: json['displayName'] as String?,
        hasta: json['until'] == null
            ? null
            : DateTime.parse(json['until'] as String),
      );

  final RelacionConLaEmpresa relacion;
  final String? nombre;

  /// Hasta cuándo tuvo acceso; o hasta cuándo vale la invitación que está por aceptar.
  final DateTime? hasta;
}

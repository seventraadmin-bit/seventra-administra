/// **SEVENTRA CUMPLE · CU-3**: lo que la web lee de la invitación del proveedor y de la liga.
///
/// Los nombres de los campos son los del servidor (`CumpleSupplierInvitation`,
/// `CumpleSupplierLink`); aquí se leen y nada más. Las reglas —el límite del plan, quién ve
/// qué, una pendiente por RFC— las pone el servidor.
library;

import 'package:flutter/foundation.dart';

DateTime? _cuando(Object? valor) => valor is String ? DateTime.tryParse(valor)?.toLocal() : null;

List<String> _textos(Object? valor) => [
  if (valor case final List l)
    for (final x in l)
      if (x is String) x,
];

/// Las 32 entidades con su clave ISO, **las mismas que el servidor** (`EstadosDeMexico`).
/// Ciudad de México y Estado de México van primero: son los que cambian lo que se pide.
const List<(String, String)> estadosDeMexico = [
  ('CMX', 'Ciudad de México'),
  ('MEX', 'Estado de México'),
  ('AGU', 'Aguascalientes'),
  ('BCN', 'Baja California'),
  ('BCS', 'Baja California Sur'),
  ('CAM', 'Campeche'),
  ('CHP', 'Chiapas'),
  ('CHH', 'Chihuahua'),
  ('COA', 'Coahuila'),
  ('COL', 'Colima'),
  ('DUR', 'Durango'),
  ('GUA', 'Guanajuato'),
  ('GRO', 'Guerrero'),
  ('HID', 'Hidalgo'),
  ('JAL', 'Jalisco'),
  ('MIC', 'Michoacán'),
  ('MOR', 'Morelos'),
  ('NAY', 'Nayarit'),
  ('NLE', 'Nuevo León'),
  ('OAX', 'Oaxaca'),
  ('PUE', 'Puebla'),
  ('QUE', 'Querétaro'),
  ('ROO', 'Quintana Roo'),
  ('SLP', 'San Luis Potosí'),
  ('SIN', 'Sinaloa'),
  ('SON', 'Sonora'),
  ('TAB', 'Tabasco'),
  ('TAM', 'Tamaulipas'),
  ('TLA', 'Tlaxcala'),
  ('VER', 'Veracruz'),
  ('YUC', 'Yucatán'),
  ('ZAC', 'Zacatecas'),
];

/// «Ciudad de México y Estado de México». Una clave que no se conoce se enseña tal cual.
String nombresDeEstados(List<String> claves) {
  final nombres = [
    for (final c in claves)
      estadosDeMexico.firstWhere((e) => e.$1 == c, orElse: () => (c, c)).$2,
  ];

  return switch (nombres.length) {
    0 => '',
    1 => nombres.first,
    _ => '${nombres.sublist(0, nombres.length - 1).join(', ')} y ${nombres.last}',
  };
}

/// En qué va una invitación. `vencida` no se guarda: la deriva el servidor de la fecha.
enum EstadoDeInvitacion {
  porAceptar('pending', 'Por aceptar'),
  vencida('expired', 'Vencida'),
  aceptada('accepted', 'Aceptada'),
  retirada('revoked', 'Retirada');

  const EstadoDeInvitacion(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDeInvitacion de(String? codigo) =>
      values.firstWhere((e) => e.codigo == codigo, orElse: () => EstadoDeInvitacion.vencida);

  /// Las que todavía se pueden reenviar o retirar.
  bool get abierta => this == porAceptar || this == vencida;
}

@immutable
class InvitacionDeProveedor {
  const InvitacionDeProveedor({
    required this.id,
    required this.razonSocial,
    required this.rfc,
    required this.servicio,
    required this.correo,
    required this.estado,
    required this.invitoNombre,
    required this.creada,
    required this.vence,
    required this.ultimoEnvio,
    required this.estados,
    this.resuelta,
    this.ligaId,
  });

  factory InvitacionDeProveedor.deJson(Map<String, dynamic> j) => InvitacionDeProveedor(
    id: j['id'] as String,
    razonSocial: j['legalName'] as String? ?? '',
    rfc: j['rfc'] as String? ?? '',
    servicio: j['serviceDescription'] as String? ?? '',
    correo: j['email'] as String? ?? '',
    estado: EstadoDeInvitacion.de(j['state'] as String?),
    invitoNombre: j['invitedByName'] as String? ?? '',
    creada: _cuando(j['createdAt']),
    vence: _cuando(j['expiresAt']),
    ultimoEnvio: _cuando(j['lastSentAt']),
    estados: _textos(j['states']),
    resuelta: _cuando(j['resolvedAt']),
    ligaId: j['linkId'] as String?,
  );

  final String id;
  final String razonSocial;
  final String rfc;
  final String servicio;
  final String correo;
  final EstadoDeInvitacion estado;
  final String invitoNombre;
  final DateTime? creada;
  final DateTime? vence;
  final DateTime? ultimoEnvio;
  final List<String> estados;
  final DateTime? resuelta;
  final String? ligaId;
}

/// Lo que regresa invitar o reenviar: la invitación, y si el correo salió.
@immutable
class InvitacionEnviada {
  const InvitacionEnviada({required this.invitacion, required this.correoSalio});

  factory InvitacionEnviada.deJson(Map<String, dynamic> j) => InvitacionEnviada(
    invitacion: InvitacionDeProveedor.deJson(j['invitation'] as Map<String, dynamic>),
    correoSalio: j['emailSent'] as bool? ?? false,
  );

  final InvitacionDeProveedor invitacion;
  final bool correoSalio;
}

/// La liga cliente ⇄ proveedor. Del lado del cliente es «un proveedor»; del lado del
/// proveedor, «un cliente».
@immutable
class LigaDeCumple {
  const LigaDeCumple({
    required this.id,
    required this.clienteNombre,
    required this.proveedorNombre,
    required this.proveedorRfc,
    required this.servicio,
    required this.vigente,
    required this.desde,
    this.terminada,
    this.motivoDeTermino,
    this.proveedorPuedeActuar,
    this.pausado = false,
  });

  factory LigaDeCumple.deJson(Map<String, dynamic> j) => LigaDeCumple(
    id: j['id'] as String,
    clienteNombre: j['clientCompanyName'] as String? ?? '',
    proveedorNombre: j['supplierName'] as String? ?? '',
    proveedorRfc: j['supplierRfc'] as String?,
    servicio: j['serviceDescription'] as String? ?? '',
    vigente: j['status'] == 'active',
    desde: _cuando(j['since']),
    terminada: _cuando(j['endedAt']),
    motivoDeTermino: j['endReason'] as String?,
    proveedorPuedeActuar: j['supplierCanAct'] as bool?,
    pausado: j['paused'] == true,
  );

  final String id;
  final String clienteNombre;
  final String proveedorNombre;
  final String? proveedorRfc;
  final String servicio;
  final bool vigente;
  final DateTime? desde;
  final DateTime? terminada;
  final String? motivoDeTermino;

  /// Sólo del lado del proveedor: falso si la liga terminó o el cliente dejó de pagar Cumple.
  final bool? proveedorPuedeActuar;

  /// CU-10 · sólo del lado del proveedor: el cliente pausó sus solicitudes en Cumple. **No trae
  /// el motivo** — que es su cobro con SEVENTRA — y la pantalla tampoco lo dice.
  final bool pausado;
}

/// Lo que escribe el cliente al invitar.
@immutable
class InvitacionPorMandar {
  const InvitacionPorMandar({
    required this.razonSocial,
    required this.rfc,
    required this.servicio,
    required this.correo,
    required this.estados,
  });

  final String razonSocial;
  final String rfc;
  final String servicio;
  final String correo;
  final List<String> estados;

  Map<String, Object> get json => {
    'legalName': razonSocial.trim(),
    'rfc': rfc.trim(),
    'serviceDescription': servicio.trim(),
    'email': correo.trim(),
    'states': estados,
  };
}

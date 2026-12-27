/// **SEVENTRA CUMPLE · FIRMA DE CONTRATOS** (aprobada el 27 de diciembre de 2026): lo que la web
/// lee de un envío a firmar, de sus firmantes y de la página pública de quien firma.
///
/// Los nombres de los campos son los del servidor (`cumple_signature_request`,
/// `cumple_signature_signer`); aquí se leen y nada más. Las reglas —el turno, el código al
/// correo, el vencimiento, quién puede ver qué— las pone el servidor.
library;

DateTime? _cuando(Object? valor) => valor is String ? DateTime.tryParse(valor)?.toLocal() : null;

String? _texto(Object? valor) => valor is String && valor.trim().isNotEmpty ? valor : null;

int? _entero(Object? valor) => valor is num ? valor.toInt() : null;

/// En qué va un envío.
enum EstadoDelEnvio {
  borrador('borrador', 'Borrador'),
  enviado('enviado', 'Por firmar'),
  firmado('firmado', 'Contrato firmado'),
  detenido('detenido', 'Detenido'),
  cancelado('cancelado', 'Cancelado'),
  vencido('vencido', 'Vencido');

  const EstadoDelEnvio(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDelEnvio deCodigo(Object? c) =>
      values.firstWhere((e) => e.codigo == c, orElse: () => EstadoDelEnvio.borrador);

  /// Lo cancelado va en su propia pestaña.
  bool get esCancelado => this == cancelado;
}

/// En qué va cada firmante.
enum EstadoDelFirmante {
  pendiente('pendiente', 'Espera su turno'),
  notificado('notificado', 'Le llegó el enlace'),
  firmado('firmado', 'Firmó'),
  noFirma('no_firma', 'No firmó');

  const EstadoDelFirmante(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDelFirmante deCodigo(Object? c) =>
      values.firstWhere((e) => e.codigo == c, orElse: () => EstadoDelFirmante.pendiente);
}

/// Por quién firma: la empresa que pide, el proveedor o un testigo.
enum ParteQueFirma {
  cliente('cliente'),
  proveedor('proveedor'),
  testigo('testigo');

  const ParteQueFirma(this.codigo);

  final String codigo;

  static ParteQueFirma deCodigo(Object? c) => values.firstWhere((e) => e.codigo == c, orElse: () => ParteQueFirma.testigo);
}

/// Uno tras otro (cada quien al terminar el anterior) o todos a la vez.
enum OrdenDeFirma {
  secuencial('secuencial', 'Uno tras otro'),
  paralelo('paralelo', 'Todos a la vez');

  const OrdenDeFirma(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static OrdenDeFirma deCodigo(Object? c) => c == 'paralelo' ? paralelo : secuencial;
}

/// Un renglón de la lista de envíos de un servicio.
class EnvioAFirmar {
  const EnvioAFirmar({
    required this.id,
    required this.titulo,
    required this.estado,
    this.creado,
    this.enviado,
    this.vence,
    this.terminado,
    this.firmaron = 0,
    this.firmantes = 0,
  });

  factory EnvioAFirmar.deJson(Map<String, dynamic> j) {
    final lista = j['signers'] is List ? (j['signers'] as List).whereType<Map<String, dynamic>>().toList() : null;
    return EnvioAFirmar(
      id: j['id'] as String? ?? '',
      titulo: _texto(j['title']) ?? 'Contrato',
      estado: EstadoDelEnvio.deCodigo(j['status']),
      creado: _cuando(j['createdAt']),
      enviado: _cuando(j['sentAt']),
      vence: _cuando(j['expiresAt']),
      terminado: _cuando(j['completedAt']),
      firmaron: _entero(j['signersSigned']) ?? _entero(j['signedCount']) ??
          (lista?.where((s) => s['status'] == EstadoDelFirmante.firmado.codigo).length ?? 0),
      firmantes: _entero(j['signersTotal']) ?? _entero(j['signerCount']) ?? (lista?.length ?? 0),
    );
  }

  final String id;
  final String titulo;
  final EstadoDelEnvio estado;
  final DateTime? creado;
  final DateTime? enviado;
  final DateTime? vence;
  final DateTime? terminado;
  final int firmaron;
  final int firmantes;

  /// «Falta 1 firma», «Faltan 2 firmas» o lo que diga el estado.
  String get enQueVa => switch (estado) {
    EstadoDelEnvio.enviado when firmantes > 0 => faltanFirmas(firmantes - firmaron),
    _ => estado.nombre,
  };
}

/// «Falta 1 firma» / «Faltan 3 firmas».
String faltanFirmas(int n) => n == 1 ? 'Falta 1 firma' : 'Faltan $n firmas';

/// Un firmante, como lo ve quien mandó el contrato.
class FirmanteDelEnvio {
  const FirmanteDelEnvio({
    required this.orden,
    required this.nombre,
    required this.correo,
    required this.parte,
    required this.estado,
    this.notificado,
    this.firmo,
    this.motivo,
  });

  factory FirmanteDelEnvio.deJson(Map<String, dynamic> j) => FirmanteDelEnvio(
    orden: _entero(j['order']) ?? 0,
    nombre: _texto(j['name']) ?? '',
    correo: _texto(j['email']) ?? '',
    parte: ParteQueFirma.deCodigo(j['party']),
    estado: EstadoDelFirmante.deCodigo(j['status']),
    notificado: _cuando(j['notifiedAt']),
    firmo: _cuando(j['signedAt']),
    motivo: _texto(j['declinedReason']),
  );

  final int orden;
  final String nombre;
  final String correo;
  final ParteQueFirma parte;
  final EstadoDelFirmante estado;
  final DateTime? notificado;
  final DateTime? firmo;
  final String? motivo;
}

/// Un envío completo: su estado y el de cada firmante.
class DetalleDelEnvio {
  const DetalleDelEnvio({
    required this.id,
    required this.ligaId,
    required this.titulo,
    required this.estado,
    required this.orden,
    required this.firmantes,
    this.paginas,
    this.huella,
    this.creado,
    this.enviado,
    this.vence,
    this.terminado,
    this.motivoDeCancelacion,
    this.puedeGestionar = false,
  });

  factory DetalleDelEnvio.deJson(Map<String, dynamic> j) => DetalleDelEnvio(
    id: j['id'] as String? ?? '',
    ligaId: j['linkId'] as String? ?? '',
    titulo: _texto(j['title']) ?? 'Contrato',
    estado: EstadoDelEnvio.deCodigo(j['status']),
    orden: OrdenDeFirma.deCodigo(j['mode']),
    paginas: _entero(j['pages']),
    huella: _texto(j['originalSha256']),
    creado: _cuando(j['createdAt']),
    enviado: _cuando(j['sentAt']),
    vence: _cuando(j['expiresAt']),
    terminado: _cuando(j['completedAt']),
    motivoDeCancelacion: _texto(j['cancelReason']),
    puedeGestionar: j['canManage'] == true,
    firmantes: [
      if (j['signers'] case final List l)
        for (final s in l)
          if (s is Map<String, dynamic>) FirmanteDelEnvio.deJson(s),
    ]..sort((a, b) => a.orden.compareTo(b.orden)),
  );

  final String id;
  final String ligaId;
  final String titulo;
  final EstadoDelEnvio estado;
  final OrdenDeFirma orden;
  final int? paginas;
  final String? huella;
  final DateTime? creado;
  final DateTime? enviado;
  final DateTime? vence;
  final DateTime? terminado;
  final String? motivoDeCancelacion;
  final bool puedeGestionar;
  final List<FirmanteDelEnvio> firmantes;

  int get firmaron => firmantes.where((f) => f.estado == EstadoDelFirmante.firmado).length;

  String get enQueVa => switch (estado) {
    EstadoDelEnvio.enviado when firmantes.isNotEmpty => faltanFirmas(firmantes.length - firmaron),
    _ => estado.nombre,
  };

  /// Reenviar y cancelar sólo tienen sentido mientras se está firmando.
  bool get enCurso => estado == EstadoDelEnvio.enviado;

  /// Si el envío ya no sigue (cancelado, detenido o vencido), quien no firmó ya no firma: no se le dice
  /// «Le llegó el enlace» ni «Espera su turno».
  bool yaNoFirma(FirmanteDelEnvio f) =>
      (estado == EstadoDelEnvio.cancelado || estado == EstadoDelEnvio.detenido || estado == EstadoDelEnvio.vencido) &&
      (f.estado == EstadoDelFirmante.notificado || f.estado == EstadoDelFirmante.pendiente);

  bool get sePuedeCancelar =>
      estado == EstadoDelEnvio.borrador || estado == EstadoDelEnvio.enviado || estado == EstadoDelEnvio.detenido;
}

/// Un firmante en el formulario de «Enviar a firmar».
class FirmantePorMandar {
  const FirmantePorMandar({required this.nombre, required this.correo, required this.parte});

  final String nombre;
  final String correo;
  final ParteQueFirma parte;

  Map<String, Object?> get json => {'name': nombre.trim(), 'email': correo.trim(), 'party': parte.codigo};
}

/// Lo que se manda con el PDF (o en el `PUT` de un borrador).
class EnvioPorMandar {
  const EnvioPorMandar({required this.orden, required this.firmantes, required this.enviar, this.titulo});

  final String? titulo;
  final OrdenDeFirma orden;
  final List<FirmantePorMandar> firmantes;

  /// Falso: «Guardar borrador».
  final bool enviar;

  Map<String, Object?> get json => {
    if (titulo != null && titulo!.trim().isNotEmpty) 'title': titulo!.trim(),
    'mode': orden.codigo,
    'signers': [for (final f in firmantes) f.json],
    'send': enviar,
  };
}

/// Lo que ve quien firma, sin cuenta: `POST /signing/lookup`.
class ConsultaDeFirma {
  const ConsultaDeFirma({
    required this.empresa,
    required this.titulo,
    required this.firmante,
    required this.estado,
    required this.estadoDelEnvio,
    required this.puedeFirmar,
    this.modo = OrdenDeFirma.secuencial,
    this.tieneLogo = false,
    this.paginas,
    this.paso,
    this.pasos,
    this.correoOculto,
    this.parte = ParteQueFirma.testigo,
  });

  factory ConsultaDeFirma.deJson(Map<String, dynamic> j) => ConsultaDeFirma(
    empresa: _texto(j['companyName']) ?? 'Una empresa',
    tieneLogo: j['hasLogo'] == true,
    titulo: _texto(j['title']) ?? 'Contrato',
    paginas: _entero(j['pages']),
    paso: _entero(j['step']),
    pasos: _entero(j['totalSteps']),
    firmante: _texto(j['signerName']) ?? '',
    correoOculto: _texto(j['emailMasked']),
    parte: ParteQueFirma.deCodigo(j['party']),
    estado: EstadoDelFirmante.deCodigo(j['status']),
    estadoDelEnvio: EstadoDelEnvio.deCodigo(j['requestStatus']),
    puedeFirmar: j['canSign'] == true,
    modo: OrdenDeFirma.deCodigo(j['mode']),
  );

  final String empresa;
  final bool tieneLogo;
  final String titulo;
  final int? paginas;
  final int? paso;
  final int? pasos;
  final String firmante;
  final String? correoOculto;
  final ParteQueFirma parte;
  final EstadoDelFirmante estado;
  final EstadoDelEnvio estadoDelEnvio;
  final bool puedeFirmar;

  /// «Uno tras otro» dice «Paso X de Y»; «todos a la vez», cuántos firman (no hay turnos).
  final OrdenDeFirma modo;

  /// Lo que toca enseñar, en este orden: lo del envío manda sobre lo del firmante.
  QueVeElFirmante get queVe => switch ((estadoDelEnvio, estado)) {
    (EstadoDelEnvio.firmado, _) => QueVeElFirmante.contratoFirmado,
    (EstadoDelEnvio.cancelado, _) => QueVeElFirmante.cancelado,
    (EstadoDelEnvio.vencido, _) => QueVeElFirmante.vencido,
    (_, EstadoDelFirmante.firmado) => QueVeElFirmante.yaFirmaste,
    (_, EstadoDelFirmante.noFirma) => QueVeElFirmante.noFirmaste,
    (EstadoDelEnvio.detenido, _) => QueVeElFirmante.detenido,
    _ when !puedeFirmar => QueVeElFirmante.noEsTuTurno,
    _ => QueVeElFirmante.firmar,
  };
}

enum QueVeElFirmante { firmar, noEsTuTurno, yaFirmaste, noFirmaste, detenido, cancelado, vencido, contratoFirmado }

/// Cómo se hizo la firma.
enum MetodoDeFirma {
  dibujada('dibujada', 'Dibujar'),
  escrita('escrita', 'Escribir'),
  imagen('imagen', 'Subir imagen');

  const MetodoDeFirma(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

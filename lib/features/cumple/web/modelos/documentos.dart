/// **SEVENTRA CUMPLE · CU-4**: lo que la web lee de los documentos del proveedor.
///
/// Los nombres de los campos son los del servidor (`CumpleMonthView`, `CumpleDocumentView`,
/// `CumpleReviewOutcome`…). Aquí se leen y nada más: reconocer, revisar y decidir el estado
/// lo hace el servidor.
library;

DateTime? _cuando(Object? valor) => valor is String ? DateTime.tryParse(valor)?.toLocal() : null;

/// Un día sin hora («2027-01-01»): tal cual, sin pasarlo a otra zona.
DateTime? _dia(Object? valor) => valor is String ? DateTime.tryParse(valor) : null;

String? _texto(Object? valor) => valor is String && valor.isNotEmpty ? valor : null;

int? _entero(Object? valor) => valor is num ? valor.toInt() : null;

/// Arreglo de la corrida (0133): `por_revisar` no es rechazo, lo decide una persona de SEVENTRA.
const veredictoPorRevisar = 'por_revisar';

/// El aviso (no rechazo) de una opinión que conviene renovar para pagar hoy.
const avisoOpinionParaPagar = 'opinion_para_pagar';

List<String> _textos(Object? valor) => [
  if (valor case final List l)
    for (final x in l)
      if (x is String) x,
];

List<T> _lista<T>(Object? valor, T Function(Map<String, dynamic>) leer) => [
  if (valor case final List l)
    for (final x in l)
      if (x is Map<String, dynamic>) leer(x),
];

/// `2026-11` ↔ noviembre de 2026.
abstract final class MesDeCumple {
  static const meses = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
    'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];

  static String clave(DateTime mes) => '${mes.year}-${mes.month.toString().padLeft(2, '0')}';

  static DateTime? deClave(String? clave) {
    if (clave == null || clave.length != 7) return null;
    final a = int.tryParse(clave.substring(0, 4));
    final m = int.tryParse(clave.substring(5, 7));
    return a == null || m == null || m < 1 || m > 12 ? null : DateTime(a, m);
  }

  /// «noviembre de 2026».
  static String enPalabras(String? clave) {
    final d = deClave(clave);
    return d == null ? 'por evento' : '${meses[d.month - 1]} de ${d.year}';
  }

  /// El mes que se entrega por omisión: el anterior (mes vencido).
  static DateTime anterior([DateTime? hoy]) {
    final h = hoy ?? DateTime.now();
    return DateTime(h.year, h.month - 1);
  }
}

/// Cómo va un documento.
enum EstadoDeDocumento {
  falta('Falta'),
  rechazado('Rechazado'),
  incompleto('Incompleto'),

  /// CU-5: completo, pero falta que SEVENTRA o el SAT confirmen que es auténtico.
  enRevision('Pendiente de revisión'),
  listo('Listo');

  const EstadoDeDocumento(this.nombre);

  final String nombre;

  static EstadoDeDocumento deCodigo(Object? c) => switch (c) {
    'listo' => listo,
    'rechazado' => rechazado,
    'incompleto' => incompleto,
    'en_revision' => enRevision,
    _ => falta,
  };
}

/// **En qué formato va una parte, dicho con todas sus letras** (decisión del dueño: «que no
/// pase lo de otros portales, que no dicen qué quieren ni en qué formato»).
String formatosEnPalabras(List<String> tipos, {required bool soloPdfOriginal}) {
  final partes = <String>[
    for (final t in tipos)
      switch (t) {
        'pdf' when soloPdfOriginal => 'el PDF original que bajas del portal (no foto ni escaneo)',
        'pdf' => 'PDF',
        'image' => 'foto (JPG o PNG)',
        'xml_nomina' => 'el XML de cada recibo (puedes subirlos todos juntos en un ZIP)',
        'xml_factura' => 'el XML de la factura',
        'xml_pago' => 'el XML del complemento de pago (uno por cada pago; puedes subir varios o un ZIP)',
        'excel' => 'Excel',
        _ => t,
      },
  ];
  if (partes.isEmpty) return '';
  if (partes.length == 1) return partes.first;
  return '${partes.sublist(0, partes.length - 1).join(', ')} o ${partes.last}';
}

/// Lo que acepta el selector de archivos para una parte (un ZIP siempre: puede traer XML).
List<String> extensionesDe(List<String> tipos) => {
  for (final t in tipos)
    ...switch (t) {
      'pdf' => ['pdf'],
      'image' => ['jpg', 'jpeg', 'png'],
      'xml_nomina' || 'xml_factura' || 'xml_pago' => ['xml', 'zip'],
      'excel' => ['xlsx'],
      _ => <String>[],
    },
}.toList();

/// CU-5: si el archivo es auténtico según su fuente oficial (el SAT, el padrón del REPSE, la
/// línea de captura…). Lo confirma el servidor solo o el Revisor de SEVENTRA.
class Verificacion {
  const Verificacion({required this.estado, required this.metodo, this.resultado, this.cuando, this.quien});

  static Verificacion? deJson(Object? j) => j is Map<String, dynamic>
      ? Verificacion(
          estado: j['status'] as String? ?? 'pendiente',
          metodo: j['method'] as String? ?? '',
          resultado: _texto(j['result']),
          cuando: _cuando(j['checkedAt']),
          quien: _texto(j['checkedBy']),
        )
      : null;

  /// `pendiente`, `verificado` o `rechazado`.
  final String estado;
  final String metodo;
  final String? resultado;
  final DateTime? cuando;

  /// `cumple` (lo confirmó el servidor solo) o `seventra` (una persona de SEVENTRA).
  final String? quien;

  bool get verificado => estado == 'verificado';
  bool get rechazado => estado == 'rechazado';

  /// «Pendiente de revisión», «Verificado con el SAT», «Rechazado».
  String get enPalabras => switch (estado) {
    'verificado' when metodo == 'cep' => quien != 'cumple'
        ? 'Verificado por SEVENTRA'
        : (resultado ?? '').startsWith('Cuadra')
            ? 'Verificado con los recibos de nómina'
            : 'Verificado con la línea de captura',
    'verificado' => 'Verificado con ${fuenteDe(metodo)}',
    'rechazado' => 'Rechazado',
    _ => 'Pendiente de revisión',
  };

  static String fuenteDe(String metodo) => switch (metodo) {
    'sat_cfdi' => 'el SAT',
    'qr' => 'su código QR',
    'repse' => 'el padrón del REPSE',
    'cep' => 'la línea de captura',
    'icsoe' => 'el IMSS',
    _ => 'SEVENTRA',
  };
}

/// Un archivo dentro de una parte de «Este mes».
class ArchivoDeParte {
  const ArchivoDeParte({
    required this.id,
    required this.nombre,
    required this.veredicto,
    this.motivo,
    this.verificacion,
    this.motivoCodigo,
    this.avisos = const [],
    this.codigosDeAviso = const [],
  });

  factory ArchivoDeParte.deJson(Map<String, dynamic> j) => ArchivoDeParte(
    id: j['supplierFileId'] as String,
    nombre: j['fileName'] as String? ?? '',
    veredicto: j['verdict'] as String? ?? '',
    motivo: _texto(j['reason']),
    verificacion: Verificacion.deJson(j['verification']),
    motivoCodigo: _texto(j['reasonCode']),
    avisos: _textos(j['warnings']),
    codigosDeAviso: _textos(j['warningCodes']),
  );

  final String id;
  final String nombre;

  /// `aceptado`, `rechazado` o `por_revisar`.
  final String veredicto;
  final String? motivo;
  final Verificacion? verificacion;
  final String? motivoCodigo;
  final List<String> avisos;
  final List<String> codigosDeAviso;

  bool get aceptado => veredicto == 'aceptado';
  bool get porRevisar => veredicto == veredictoPorRevisar;
}

/// Una parte de un documento: en el pago del IMSS, la cédula del SUA.
class ParteDeDocumento {
  const ParteDeDocumento({
    required this.codigo,
    required this.nombre,
    required this.obligatoria,
    required this.tipos,
    required this.soloPdfOriginal,
    required this.aceptada,
    required this.archivos,
    this.deLaPlantilla = false,
    this.estadoDeLaLista,
    this.esperados,
    this.recibidos,
  });

  factory ParteDeDocumento.deJson(Map<String, dynamic> j) => ParteDeDocumento(
    codigo: j['code'] as String,
    nombre: j['name'] as String? ?? '',
    obligatoria: j['required'] as bool? ?? true,
    tipos: _textos(j['fileKinds']),
    soloPdfOriginal: j['originalPdfOnly'] as bool? ?? false,
    aceptada: j['accepted'] as bool? ?? false,
    archivos: _lista(j['files'], ArchivoDeParte.deJson),
    deLaPlantilla: j['fromStaff'] == true,
    estadoDeLaLista: _texto(j['staffListStatus']),
    esperados: _entero(j['expected']),
    recibidos: _entero(j['received']),
  );

  final String codigo;
  final String nombre;
  final bool obligatoria;
  final List<String> tipos;
  final bool soloPdfOriginal;
  final bool aceptada;
  final List<ArchivoDeParte> archivos;

  /// CU-8B: esta parte la arma Cumple con el personal del servicio y el proveedor la confirma
  /// (la «Lista de trabajadores»). Subir un archivo se sigue aceptando.
  final bool deLaPlantilla;

  /// `por_confirmar`, `confirmada` o `sin_personal` (sólo si [deLaPlantilla]).
  final String? estadoDeLaLista;

  /// Recibos de nómina (0133): cuántos tocan en el mes y cuántos cuentan ya. Nulos en las
  /// demás partes; con 0 esperados (sin personal) no se dice nada.
  final int? esperados;
  final int? recibidos;

  /// «1 de 4», o nulo si esta parte no lleva cuenta.
  String? get cuenta => switch ((esperados, recibidos)) {
    (final e?, final r) when e > 0 => '${r ?? 0} de $e',
    _ => null,
  };

  String get formatos => formatosEnPalabras(tipos, soloPdfOriginal: soloPdfOriginal);
}

/// Un renglón de «Este mes»: un documento que pide un cliente.
class DocumentoDelMes {
  const DocumentoDelMes({
    required this.codigo,
    required this.nombre,
    required this.alcance,
    required this.estado,
    required this.pideLaLey,
    required this.detienePago,
    required this.queSubir,
    required this.deDondeSacarlo,
    required this.partes,
    required this.faltan,
    this.estadoDeLaRepublica,
    this.fechaLimite,
    this.documentoId,
  });

  factory DocumentoDelMes.deJson(Map<String, dynamic> j) => DocumentoDelMes(
    codigo: j['code'] as String,
    nombre: j['name'] as String? ?? '',
    alcance: j['level'] as String? ?? 'empresa',
    estadoDeLaRepublica: _texto(j['stateCode']),
    pideLaLey: j['requestedBy'] != 'cliente',
    detienePago: j['blocksPayment'] as bool? ?? false,
    fechaLimite: _cuando(j['uploadDeadline']),
    documentoId: _texto(j['documentId']),
    estado: EstadoDeDocumento.deCodigo(j['status']),
    faltan: _textos(j['missingPieces']),
    queSubir: j['whatToUpload'] as String? ?? '',
    deDondeSacarlo: j['whereToGet'] as String? ?? '',
    partes: _lista(j['pieces'], ParteDeDocumento.deJson),
  );

  final String codigo;
  final String nombre;

  /// `empresa`, `estado` o `servicio`.
  final String alcance;
  final String? estadoDeLaRepublica;
  final bool pideLaLey;
  final bool detienePago;
  final DateTime? fechaLimite;
  final String? documentoId;
  final EstadoDeDocumento estado;
  final List<String> faltan;
  final String queSubir;
  final String deDondeSacarlo;
  final List<ParteDeDocumento> partes;
}

/// Lo de un cliente en «Este mes».
class ClienteDelMes {
  const ClienteDelMes({
    required this.ligaId,
    required this.nombre,
    required this.puedeEntregar,
    required this.documentos,
    required this.listos,
    required this.total,
    this.servicio,
    this.inicioDelServicio,
    this.finDelServicio,
    this.fechasPorConfirmar = false,
  });

  factory ClienteDelMes.deJson(Map<String, dynamic> j) => ClienteDelMes(
    ligaId: j['linkId'] as String,
    nombre: j['clientName'] as String? ?? '',
    puedeEntregar: j['supplierCanAct'] as bool? ?? true,
    documentos: _lista(j['items'], DocumentoDelMes.deJson),
    listos: (j['ready'] as num?)?.toInt() ?? 0,
    total: (j['total'] as num?)?.toInt() ?? 0,
    servicio: j['service'] as String?,
    inicioDelServicio: _dia(j['serviceStart']),
    finDelServicio: _dia(j['serviceEnd']),
    fechasPorConfirmar: j['serviceDatesPending'] as bool? ?? false,
  );

  /// Corrida 3: el mes es anterior al inicio del servicio.
  static const antesDelInicio = 'antes_del_inicio';

  /// Corrida 3: el mes es posterior al fin del servicio.
  static const terminado = 'terminado';

  final String ligaId;
  final String nombre;
  final bool puedeEntregar;
  final List<DocumentoDelMes> documentos;
  final int listos;
  final int total;

  /// Nulo si en el mes hubo servicio; si no, [antesDelInicio] o [terminado] (entonces no trae documentos).
  final String? servicio;
  final DateTime? inicioDelServicio;
  final DateTime? finDelServicio;

  /// Las fechas salen de un contrato que SEVENTRA todavía revisa: pueden cambiar.
  final bool fechasPorConfirmar;

  bool get sinServicio => servicio != null;
}

/// «Volver a intentar» con lo que no se acomodó: cuántos se revisaron, cuántos quedaron y cuántos siguen.
class ReintentoSinColocar {
  const ReintentoSinColocar({required this.probados, required this.acomodados, required this.siguen});

  factory ReintentoSinColocar.deJson(Map<String, dynamic> j) => ReintentoSinColocar(
    probados: (j['tried'] as num?)?.toInt() ?? 0,
    acomodados: (j['placed'] as num?)?.toInt() ?? 0,
    siguen: (j['stillUnplaced'] as num?)?.toInt() ?? 0,
  );

  final int probados;
  final int acomodados;
  final int siguen;
}

/// Un archivo subido que todavía no está en ningún documento.
class ArchivoSinColocar {
  const ArchivoSinColocar({required this.id, required this.nombre, required this.tipo, this.subido});

  factory ArchivoSinColocar.deJson(Map<String, dynamic> j) => ArchivoSinColocar(
    id: j['supplierFileId'] as String,
    nombre: j['fileName'] as String? ?? '',
    tipo: j['kind'] as String? ?? '',
    subido: _cuando(j['uploadedAt']),
  );

  final String id;
  final String nombre;
  final String tipo;
  final DateTime? subido;
}

/// «Este mes» del proveedor.
class MesDelProveedor {
  const MesDelProveedor({required this.periodo, required this.clientes, required this.sinColocar});

  factory MesDelProveedor.deJson(Map<String, dynamic> j) => MesDelProveedor(
    periodo: j['period'] as String? ?? '',
    clientes: _lista(j['clients'], ClienteDelMes.deJson),
    sinColocar: _lista(j['unplaced'], ArchivoSinColocar.deJson),
  );

  final String periodo;
  final List<ClienteDelMes> clientes;
  final List<ArchivoSinColocar> sinColocar;
}

/// Dónde quedó un archivo y qué dijo la revisión.
class Colocacion {
  const Colocacion({
    required this.documentoId,
    required this.reglaCodigo,
    required this.reglaNombre,
    required this.parteCodigo,
    required this.parteNombre,
    required this.alcance,
    required this.veredicto,
    required this.avisos,
    required this.estadoDelDocumento,
    this.periodo,
    this.estadoDeLaRepublica,
    this.clienteNombre,
    this.motivoCodigo,
    this.motivo,
    this.codigosDeAviso = const [],
    this.noLaPide = false,
  });

  factory Colocacion.deJson(Map<String, dynamic> j) => Colocacion(
    documentoId: j['documentId'] as String,
    reglaCodigo: j['ruleCode'] as String? ?? '',
    reglaNombre: j['ruleName'] as String? ?? '',
    parteCodigo: j['pieceCode'] as String? ?? '',
    parteNombre: j['pieceName'] as String? ?? '',
    periodo: _texto(j['period']),
    alcance: j['scope'] as String? ?? 'empresa',
    estadoDeLaRepublica: _texto(j['stateCode']),
    clienteNombre: _texto(j['clientName']),
    veredicto: j['verdict'] as String? ?? '',
    motivoCodigo: _texto(j['reasonCode']),
    motivo: _texto(j['reason']),
    avisos: _textos(j['warnings']),
    estadoDelDocumento: EstadoDeDocumento.deCodigo(j['documentStatus']),
    codigosDeAviso: _textos(j['warningCodes']),
    noLaPide: j['notRequested'] == true,
  );

  final String documentoId;
  final String reglaCodigo;
  final String reglaNombre;
  final String parteCodigo;
  final String parteNombre;
  final String? periodo;
  final String alcance;
  final String? estadoDeLaRepublica;
  final String? clienteNombre;
  final String veredicto;
  final String? motivoCodigo;
  final String? motivo;
  final List<String> avisos;
  final EstadoDeDocumento estadoDelDocumento;
  final List<String> codigosDeAviso;

  /// La reconoció, pero ningún cliente activo la pide (0133: la CSF del SAT, opiniones apagadas).
  final bool noLaPide;

  bool get aceptado => veredicto == 'aceptado';
  bool get porRevisar => veredicto == veredictoPorRevisar;
}

/// Lo que pasó con un archivo en la revisión.
class Revision {
  const Revision({required this.resultado, required this.colocaciones, this.pista});

  factory Revision.deJson(Map<String, dynamic> j) => Revision(
    resultado: j['outcome'] as String? ?? 'no_aplica',
    colocaciones: _lista(j['placements'], Colocacion.deJson),
    pista: _texto(j['hint']),
  );

  /// `colocado`, `elegir`, `factura` o `no_aplica`.
  final String resultado;
  final List<Colocacion> colocaciones;
  final String? pista;

  bool get hayQueElegir => resultado == 'elegir';
}

/// Un archivo de la subida, con lo que dijo la revisión.
class ArchivoSubido {
  const ArchivoSubido({
    required this.nombre,
    required this.resultado,
    required this.hijos,
    this.id,
    this.tipo,
    this.motivo,
    this.revision,
  });

  factory ArchivoSubido.deJson(Map<String, dynamic> j) => ArchivoSubido(
    nombre: j['name'] as String? ?? '',
    resultado: j['result'] as String? ?? '',
    tipo: _texto(j['kind']),
    id: _texto(j['id']),
    motivo: _texto(j['reason']),
    hijos: _lista(j['children'], ArchivoSubido.deJson),
    revision: switch (j['review']) {
      final Map<String, dynamic> r => Revision.deJson(r),
      _ => null,
    },
  );

  final String nombre;

  /// `guardado`, `duplicado`, `no_se_reconoce` o `rechazado`.
  final String resultado;
  final String? id;
  final String? tipo;
  final String? motivo;
  final List<ArchivoSubido> hijos;
  final Revision? revision;

  bool get guardado => resultado == 'guardado' || resultado == 'duplicado';
}

/// Un archivo dentro del detalle de un documento.
class ArchivoDelDocumento {
  const ArchivoDelDocumento({
    required this.id,
    required this.nombre,
    required this.tipo,
    required this.parteCodigo,
    required this.veredicto,
    required this.avisos,
    required this.decidio,
    this.motivoCodigo,
    this.motivo,
    this.revisionPedida,
    this.resultadoDeRevision,
    this.notaDeRevision,
    this.subido,
    this.verificacion,
    this.codigosDeAviso = const [],
  });

  factory ArchivoDelDocumento.deJson(Map<String, dynamic> j) => ArchivoDelDocumento(
    id: j['supplierFileId'] as String,
    nombre: j['fileName'] as String? ?? '',
    tipo: j['kind'] as String? ?? '',
    parteCodigo: j['pieceCode'] as String? ?? '',
    veredicto: j['verdict'] as String? ?? '',
    motivoCodigo: _texto(j['reasonCode']),
    motivo: _texto(j['reason']),
    avisos: _textos(j['warnings']),
    codigosDeAviso: _textos(j['warningCodes']),
    decidio: j['decidedBy'] as String? ?? 'cumple',
    revisionPedida: _cuando(j['reviewRequestedAt']),
    resultadoDeRevision: _texto(j['reviewResult']),
    notaDeRevision: _texto(j['reviewNote']),
    subido: _cuando(j['createdAt']),
    verificacion: Verificacion.deJson(j['verification']),
  );

  final String id;
  final String nombre;
  final String tipo;
  final String parteCodigo;
  final String veredicto;
  final String? motivoCodigo;
  final String? motivo;
  final List<String> avisos;

  /// `cumple` o `seventra`.
  final String decidio;
  final DateTime? revisionPedida;
  final String? resultadoDeRevision;
  final String? notaDeRevision;
  final DateTime? subido;
  final Verificacion? verificacion;

  final List<String> codigosDeAviso;

  bool get aceptado => veredicto == 'aceptado';
  bool get rechazado => veredicto == 'rechazado';
  bool get porRevisar => veredicto == veredictoPorRevisar;
}

/// Una parte en el detalle de un documento.
class ParteDelDetalle {
  const ParteDelDetalle({
    required this.codigo,
    required this.nombre,
    required this.obligatoria,
    required this.tipos,
    required this.soloPdfOriginal,
    required this.aceptada,
    required this.archivos,
    this.esperados,
    this.recibidos,
  });

  factory ParteDelDetalle.deJson(Map<String, dynamic> j) => ParteDelDetalle(
    codigo: j['code'] as String,
    nombre: j['name'] as String? ?? '',
    obligatoria: j['required'] as bool? ?? true,
    tipos: _textos(j['fileKinds']),
    soloPdfOriginal: j['originalPdfOnly'] as bool? ?? false,
    aceptada: j['accepted'] as bool? ?? false,
    archivos: _lista(j['files'], ArchivoDelDocumento.deJson),
    esperados: _entero(j['expected']),
    recibidos: _entero(j['received']),
  );

  final String codigo;
  final String nombre;
  final bool obligatoria;
  final List<String> tipos;
  final bool soloPdfOriginal;
  final bool aceptada;
  final List<ArchivoDelDocumento> archivos;

  /// Recibos de nómina (0133): «1 de 4».
  final int? esperados;
  final int? recibidos;

  String? get cuenta => switch ((esperados, recibidos)) {
    (final e?, final r) when e > 0 => '${r ?? 0} de $e',
    _ => null,
  };

  String get formatos => formatosEnPalabras(tipos, soloPdfOriginal: soloPdfOriginal);
}

/// Un paso del historial de un documento.
class PasoDelDocumento {
  const PasoDelDocumento({required this.evento, required this.quien, required this.detalles, this.cuando});

  factory PasoDelDocumento.deJson(Map<String, dynamic> j) => PasoDelDocumento(
    evento: j['event'] as String? ?? '',
    quien: j['actorKind'] as String? ?? '',
    detalles: {
      if (j['details'] case final Map<String, dynamic> d)
        for (final e in d.entries)
          if (e.value is String) e.key: e.value as String,
    },
    cuando: _cuando(j['occurredAt']),
  );

  final String evento;
  final String quien;
  final Map<String, String> detalles;
  final DateTime? cuando;

  /// «Cumple lo aceptó», «Lo quitaste»…
  String get enPalabras {
    final sujeto = switch (quien) {
      'proveedor' => 'Tú',
      'seventra' => 'SEVENTRA',
      _ => 'Cumple',
    };
    return switch (evento) {
      'colocado' => '$sujeto lo puso en este documento',
      'aceptado' => 'Cumple lo aceptó',
      'rechazado' => 'Cumple lo rechazó',
      'movido_a' => 'Se movió a ${MesDeCumple.enPalabras(detalles['mes'])}',
      'movido_desde' => 'Llegó desde ${MesDeCumple.enPalabras(detalles['desde'])}',
      'quitado' => '$sujeto lo quitó${detalles['motivo'] != null ? ': ${detalles['motivo']}' : ''}',
      'reemplazado' => 'Lo reemplazó un archivo más nuevo',
      'revision_pedida' => 'Pediste que SEVENTRA lo revise',
      'aceptado_por_seventra' => 'SEVENTRA lo revisó y lo aceptó${detalles['nota'] != null ? ': ${detalles['nota']}' : ''}',
      'sigue_rechazado' => 'SEVENTRA lo revisó y sigue rechazado: ${detalles['nota'] ?? ''}',
      'verificado' => switch (detalles['fuente']) {
          'SAT' => 'Se verificó con el SAT',
          'la línea de captura' => 'Se verificó con la línea de captura del formato',
          'los recibos de nómina' => 'Se verificó con los recibos de nómina del mes',
          _ => 'SEVENTRA lo verificó con la fuente oficial',
        },
      'verificacion_rechazada' => switch (detalles['motivo']) {
          'cfdi_cancelado' => 'El SAT dice que el CFDI está cancelado',
          'cfdi_no_encontrado' => 'El SAT no encontró el CFDI',
          'pago_no_corresponde' => 'El comprobante trae otra línea de captura: es de otro pago',
          _ => 'La fuente oficial dice que no vale${detalles['nota'] != null ? ': ${detalles['nota']}' : ''}',
        },
      'estado' => 'El documento quedó «${EstadoDeDocumento.deCodigo(detalles['ahora']).nombre}»',
      _ => evento,
    };
  }
}

/// El detalle de un documento: qué pasó, qué subir y de dónde sacarlo.
class DetalleDeDocumento {
  const DetalleDeDocumento({
    required this.id,
    required this.reglaCodigo,
    required this.nombre,
    required this.alcance,
    required this.estado,
    required this.queSubir,
    required this.deDondeSacarlo,
    required this.frecuencia,
    required this.partes,
    required this.historial,
    this.periodo,
    this.estadoDeLaRepublica,
    this.ligaId,
    this.clienteNombre,
  });

  factory DetalleDeDocumento.deJson(Map<String, dynamic> j) => DetalleDeDocumento(
    id: j['id'] as String,
    reglaCodigo: j['ruleCode'] as String? ?? '',
    nombre: j['ruleName'] as String? ?? '',
    periodo: _texto(j['period']),
    alcance: j['scope'] as String? ?? 'empresa',
    estadoDeLaRepublica: _texto(j['stateCode']),
    ligaId: _texto(j['linkId']),
    clienteNombre: _texto(j['clientName']),
    estado: EstadoDeDocumento.deCodigo(j['status']),
    queSubir: j['whatToUpload'] as String? ?? '',
    deDondeSacarlo: j['whereToGet'] as String? ?? '',
    frecuencia: j['frequency'] as String? ?? '',
    partes: _lista(j['pieces'], ParteDelDetalle.deJson),
    historial: _lista(j['history'], PasoDelDocumento.deJson),
  );

  final String id;
  final String reglaCodigo;
  final String nombre;
  final String? periodo;
  final String alcance;
  final String? estadoDeLaRepublica;
  final String? ligaId;
  final String? clienteNombre;
  final EstadoDeDocumento estado;
  final String queSubir;
  final String deDondeSacarlo;
  final String frecuencia;
  final List<ParteDelDetalle> partes;
  final List<PasoDelDocumento> historial;
}

/// Del lado del cliente: un documento de su proveedor, con lo aceptado.
class DocumentoParaElCliente {
  const DocumentoParaElCliente({
    required this.id,
    required this.reglaCodigo,
    required this.nombre,
    required this.alcance,
    required this.estado,
    required this.archivos,
    this.periodo,
    this.estadoDeLaRepublica,
    this.desde,
  });

  factory DocumentoParaElCliente.deJson(Map<String, dynamic> j) => DocumentoParaElCliente(
    id: j['id'] as String,
    reglaCodigo: j['ruleCode'] as String? ?? '',
    nombre: j['ruleName'] as String? ?? '',
    periodo: _texto(j['period']),
    alcance: j['scope'] as String? ?? 'empresa',
    estadoDeLaRepublica: _texto(j['stateCode']),
    estado: EstadoDeDocumento.deCodigo(j['status']),
    desde: _cuando(j['statusAt']),
    archivos: _lista(j['files'], ArchivoParaElCliente.deJson),
  );

  final String id;
  final String reglaCodigo;
  final String nombre;
  final String? periodo;
  final String alcance;
  final String? estadoDeLaRepublica;
  final EstadoDeDocumento estado;
  final DateTime? desde;
  final List<ArchivoParaElCliente> archivos;
}

class ArchivoParaElCliente {
  const ArchivoParaElCliente({required this.id, required this.nombre, required this.parte, this.aceptado, this.verificacion});

  factory ArchivoParaElCliente.deJson(Map<String, dynamic> j) => ArchivoParaElCliente(
    id: j['supplierFileId'] as String,
    nombre: j['fileName'] as String? ?? '',
    parte: j['pieceName'] as String? ?? '',
    aceptado: _cuando(j['acceptedAt']),
    verificacion: Verificacion.deJson(j['verification']),
  );

  final String id;
  final String nombre;
  final String parte;
  final DateTime? aceptado;
  final Verificacion? verificacion;
}

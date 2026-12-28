/// **SEVENTRA CUMPLE · CU-12, PAQUETE PARA OTROS PORTALES** (aprobado el 27 de diciembre de
/// 2026): lo que la web lee y manda para armar el ZIP del proveedor.
///
/// El servidor decide qué entra (sólo lo aceptado), cómo se llama cada archivo y qué falta; aquí
/// se lee, se muestra y se arma la **vista previa del nombre** para que el proveedor vea cómo
/// quedará antes de guardar. Nunca se usan CURP, NSS ni salario en un nombre.
library;

DateTime? _cuando(Object? valor) => valor is String ? DateTime.tryParse(valor)?.toLocal() : null;

String? _texto(Object? valor) => valor is String && valor.trim().isNotEmpty ? valor.trim() : null;

int? _entero(Object? valor) => valor is num ? valor.toInt() : null;

List<String> _textos(Object? valor) => [
  if (valor is List)
    for (final x in valor)
      if (x is String && x.trim().isNotEmpty) x.trim(),
];

/// Las piezas con las que se arma el nombre de cada archivo (catálogo cerrado del servidor).
enum PiezaDelNombre {
  rfc('rfc', 'RFC'),
  documento('documento', 'Documento'),
  periodo('periodo', 'Periodo'),
  cliente('cliente', 'Cliente'),
  servicio('servicio', 'Servicio'),
  fechaDeSubida('fecha_subida', 'Fecha de subida');

  const PiezaDelNombre(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static PiezaDelNombre? deCodigo(Object? c) {
    for (final p in values) {
      if (p.codigo == c) return p;
    }
    return null;
  }
}

/// Qué va entre pieza y pieza.
enum SeparadorDelNombre {
  guionBajo('_', 'Guion bajo ( _ )'),
  guion('-', 'Guion ( - )'),
  espacio(' ', 'Espacio');

  const SeparadorDelNombre(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static SeparadorDelNombre deCodigo(Object? c) =>
      values.firstWhere((s) => s.codigo == c, orElse: () => SeparadorDelNombre.guionBajo);
}

/// Cómo se escribe el mes en el nombre.
enum FormatoDelPeriodo {
  anioMes('yyyy-MM'),
  mesAnio('MM-yyyy'),
  abreviado('MMMyyyy');

  const FormatoDelPeriodo(this.codigo);

  final String codigo;

  static const _abreviaturas = ['ENE', 'FEB', 'MAR', 'ABR', 'MAY', 'JUN', 'JUL', 'AGO', 'SEP', 'OCT', 'NOV', 'DIC'];

  static FormatoDelPeriodo deCodigo(Object? c) =>
      values.firstWhere((f) => f.codigo == c, orElse: () => FormatoDelPeriodo.anioMes);

  /// [periodo] en «2026-12».
  String escribir(String periodo) {
    final partes = periodo.split('-');
    if (partes.length != 2) return periodo;
    final (anio, mes) = (partes[0], partes[1]);
    final m = int.tryParse(mes) ?? 1;
    return switch (this) {
      FormatoDelPeriodo.anioMes => '$anio-$mes',
      FormatoDelPeriodo.mesAnio => '$mes-$anio',
      FormatoDelPeriodo.abreviado => '${_abreviaturas[(m - 1).clamp(0, 11)]}$anio',
    };
  }
}

/// Cómo se nombran los archivos y qué entra. Es lo mismo se guarde o no.
class FormaDelPaquete {
  const FormaDelPaquete({
    this.piezas = const [PiezaDelNombre.rfc, PiezaDelNombre.documento, PiezaDelNombre.periodo],
    this.separador = SeparadorDelNombre.guionBajo,
    this.periodo = FormatoDelPeriodo.anioMes,
    this.porCarpetas = true,
    this.sinAcentos = true,
    this.conIndice = true,
    this.conExcel = true,
    this.conSalario = false,
  });

  factory FormaDelPaquete.deJson(Map<String, dynamic> j) {
    final piezas = [
      for (final c in _textos(j['filePattern']))
        if (PiezaDelNombre.deCodigo(c) case final p?) p,
    ];
    return FormaDelPaquete(
      piezas: piezas.isEmpty ? const FormaDelPaquete().piezas : piezas,
      separador: SeparadorDelNombre.deCodigo(j['separator']),
      periodo: FormatoDelPeriodo.deCodigo(j['periodFormat']),
      porCarpetas: j['folderMode'] != 'plano',
      sinAcentos: j['asciiOnly'] != false,
      conIndice: j['includeIndex'] != false,
      conExcel: j['includeStaffExcel'] != false,
      // Apagado salvo que venga prendido a propósito (recomendación 2 aprobada).
      conSalario: j['includeSalary'] == true,
    );
  }

  final List<PiezaDelNombre> piezas;
  final SeparadorDelNombre separador;
  final FormatoDelPeriodo periodo;
  final bool porCarpetas;
  final bool sinAcentos;
  final bool conIndice;
  final bool conExcel;
  final bool conSalario;

  Map<String, Object?> get json => {
    'filePattern': [for (final p in piezas) p.codigo],
    'separator': separador.codigo,
    'periodFormat': periodo.codigo,
    'folderMode': porCarpetas ? 'por_tipo' : 'plano',
    'asciiOnly': sinAcentos,
    'includeIndex': conIndice,
    'includeStaffExcel': conExcel,
    'includeSalary': conExcel && conSalario,
  };

  FormaDelPaquete copiar({
    List<PiezaDelNombre>? piezas,
    SeparadorDelNombre? separador,
    FormatoDelPeriodo? periodo,
    bool? porCarpetas,
    bool? sinAcentos,
    bool? conIndice,
    bool? conExcel,
    bool? conSalario,
  }) => FormaDelPaquete(
    piezas: piezas ?? this.piezas,
    separador: separador ?? this.separador,
    periodo: periodo ?? this.periodo,
    porCarpetas: porCarpetas ?? this.porCarpetas,
    sinAcentos: sinAcentos ?? this.sinAcentos,
    conIndice: conIndice ?? this.conIndice,
    conExcel: conExcel ?? this.conExcel,
    conSalario: conSalario ?? this.conSalario,
  );

  /// «Así se verá»: el nombre de un archivo de ejemplo con esta forma. El de verdad lo pone el
  /// servidor; éste sólo enseña el patrón.
  String ejemplo({
    required String rfc,
    required String periodo,
    String documento = 'Opinión IMSS',
    String cliente = 'Grupo Industrial Demo',
    String servicio = 'Limpieza',
    String fechaDeSubida = '2026-12-03',
  }) {
    String limpio(String s) {
      var t = s.trim();
      if (sinAcentos) {
        // Escritos con \u para que el candado de codificación no los confunda con un «¿» perdido.
        const de = '\u00e1\u00e9\u00ed\u00f3\u00fa\u00fc\u00f1\u00c1\u00c9\u00cd\u00d3\u00da\u00dc\u00d1';
        const a = 'aeiouunAEIOUUN';
        for (var i = 0; i < de.length; i++) {
          t = t.replaceAll(de[i], a[i]);
        }
      }
      // Lo mismo que quita el servidor: lo que Windows no acepta y la puntuación; sin acentos,
      // sólo letras, números y guiones.
      t = t.replaceAll(RegExp(r'[.,;<>:"|?*/\\]'), ' ');
      if (sinAcentos) t = t.replaceAll(RegExp(r'[^A-Za-z0-9\-\s]'), '');
      // Dentro de una pieza las palabras se unen como en el servidor: con acentos, con espacio; sin
      // ellos, con guion (o con «_» si el separador es el guion), para no confundirse con el separador.
      final union = !sinAcentos ? ' ' : (separador == SeparadorDelNombre.guion ? '_' : '-');
      return t.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(union);
    }

    final valores = <PiezaDelNombre, String>{
      PiezaDelNombre.rfc: rfc,
      PiezaDelNombre.documento: documento,
      PiezaDelNombre.periodo: this.periodo.escribir(periodo),
      PiezaDelNombre.cliente: cliente,
      PiezaDelNombre.servicio: servicio,
      PiezaDelNombre.fechaDeSubida: fechaDeSubida,
    };
    final sep = sinAcentos && separador == SeparadorDelNombre.espacio ? '_' : separador.codigo;
    final nombre = [for (final p in piezas) limpio(valores[p]!)].where((s) => s.isNotEmpty).join(sep);
    return '${nombre.isEmpty ? 'documento' : nombre}.pdf';
  }
}

/// Una forma guardada («Portal de Grupo Industrial»). Se archiva, no se borra.
class FormaGuardada {
  const FormaGuardada({
    required this.id,
    required this.nombre,
    required this.forma,
    this.ligaId,
    this.clienteNombre,
    this.archivada,
  });

  factory FormaGuardada.deJson(Map<String, dynamic> j) => FormaGuardada(
    id: _texto(j['id']) ?? '',
    nombre: _texto(j['name']) ?? 'Sin nombre',
    ligaId: _texto(j['linkId']),
    clienteNombre: _texto(j['clientName']) ?? _texto(j['linkName']),
    forma: FormaDelPaquete.deJson(j),
    archivada: _cuando(j['archivedAt']),
  );

  final String id;
  final String nombre;

  /// Nulo: la forma es de un portal externo (sin Cumple).
  final String? ligaId;
  final String? clienteNombre;
  final FormaDelPaquete forma;
  final DateTime? archivada;

  bool get estaArchivada => archivada != null;

  String get paraQuien => ligaId == null ? 'Otro portal (sin Cumple)' : (clienteNombre ?? 'Cliente en Cumple');
}

/// Lo que se manda al guardar una forma.
class FormaPorGuardar {
  const FormaPorGuardar({required this.nombre, required this.forma, this.ligaId});

  final String nombre;
  final String? ligaId;
  final FormaDelPaquete forma;

  Map<String, Object?> get json => {'name': nombre.trim(), 'linkId': ligaId, ...forma.json};
}

/// Cómo va un documento del paquete (los `status` del servidor).
enum EstadoEnElPaquete {
  aceptado('aceptado', 'Aceptado', entra: true),
  seArma('se_arma', 'Se arma solo', entra: true),
  enRevision('en_revision', 'En revisión'),
  incompleto('incompleto', 'Incompleto'),
  falta('falta', 'Falta'),
  rechazado('rechazado', 'Rechazado');

  const EstadoEnElPaquete(this.codigo, this.nombre, {this.entra = false});

  final String codigo;
  final String nombre;

  /// Sólo lo aceptado (y lo que arma Cumple: índice y Excel) entra al ZIP.
  final bool entra;

  static EstadoEnElPaquete deCodigo(Object? c) => switch (c) {
    'aceptado' => EstadoEnElPaquete.aceptado,
    'se_arma' => EstadoEnElPaquete.seArma,
    'en_revision' => EstadoEnElPaquete.enRevision,
    'incompleto' => EstadoEnElPaquete.incompleto,
    'rechazado' => EstadoEnElPaquete.rechazado,
    // Lo que no se reconoce cuenta como faltante: nunca verde por omisión.
    _ => EstadoEnElPaquete.falta,
  };
}

/// Un archivo dentro del ZIP.
class ArchivoDelPaquete {
  const ArchivoDelPaquete({required this.ruta, this.bytes});

  factory ArchivoDelPaquete.deJson(Map<String, dynamic> j) =>
      ArchivoDelPaquete(ruta: _texto(j['zipPath']) ?? _texto(j['originalName']) ?? 'archivo', bytes: _entero(j['bytes']));

  /// «05-Facturas-y-contrato/ABC010101AB1_Factura-del-servicio_2026-11.xml».
  final String ruta;
  final int? bytes;
}

/// Un renglón de «Qué entra».
class DocumentoDelPaquete {
  const DocumentoDelPaquete({
    required this.clave,
    required this.nombre,
    required this.estado,
    required this.archivos,
    this.carpeta,
    this.periodo,
    this.elegido = true,
    this.cuantos,
    this.armadoPorCumple = false,
  });

  factory DocumentoDelPaquete.deJson(Map<String, dynamic> j) => DocumentoDelPaquete(
    clave: _texto(j['ruleCode']) ?? '',
    nombre: _texto(j['ruleName']) ?? _texto(j['ruleCode']) ?? 'Documento',
    estado: EstadoEnElPaquete.deCodigo(j['status']),
    carpeta: _texto(j['folder']),
    periodo: _texto(j['period']),
    elegido: j['included'] != false,
    archivos: [
      if (j['files'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) ArchivoDelPaquete.deJson(x),
    ],
  );

  final String clave;
  final String nombre;
  final EstadoEnElPaquete estado;
  final String? carpeta;
  final String? periodo;

  /// Falso: la forma guardada no lo elige.
  final bool elegido;
  final List<ArchivoDelPaquete> archivos;
  final int? cuantos;

  /// El índice y el Excel: no se eligen por regla, los arma Cumple.
  final bool armadoPorCumple;

  int get numeroDeArchivos => cuantos ?? archivos.length;

  int get bytes => archivos.fold(0, (s, a) => s + (a.bytes ?? 0));

  bool get entra => estado.entra;

  /// Lo que se dice cuando no entra.
  String get porQueNoVa => switch (estado) {
    EstadoEnElPaquete.enRevision => 'Cumple todavía no lo acepta',
    EstadoEnElPaquete.incompleto => 'Le falta una parte',
    EstadoEnElPaquete.rechazado => 'Se rechazó; súbelo de nuevo',
    EstadoEnElPaquete.falta => 'No lo has subido',
    _ => '',
  };
}

/// La vista previa: qué entra, qué no y por qué.
class VistaDelPaquete {
  const VistaDelPaquete({
    required this.documentos,
    this.bytes,
    this.nombreDelZip,
    this.completo = false,
    this.faltaEnTexto = const [],
    this.avisos = const [],
    this.muyGrande = false,
  });

  factory VistaDelPaquete.deJson(Map<String, dynamic> j) {
    final staff = j['staff'];
    return VistaDelPaquete(
      documentos: [
        if (j['items'] case final List l)
          for (final x in l)
            if (x is Map<String, dynamic>) DocumentoDelPaquete.deJson(x),
        // El Excel y el índice no son reglas: Cumple los arma y van en la raíz.
        if (staff is Map<String, dynamic> && staff['included'] == true)
          DocumentoDelPaquete(
            clave: '__excel__',
            nombre: 'Excel del personal (${_entero(staff['people']) ?? 0} personas'
                '${staff['withSalary'] == true ? ', con salario' : ''})',
            estado: EstadoEnElPaquete.seArma,
            archivos: [if (_texto(staff['fileName']) case final n?) ArchivoDelPaquete(ruta: n)],
            cuantos: 1,
            armadoPorCumple: true,
          ),
        if (_texto(j['indexName']) case final n?)
          DocumentoDelPaquete(
            clave: '__indice__',
            nombre: 'Índice del paquete (PDF con tu logo)',
            estado: EstadoEnElPaquete.seArma,
            archivos: [ArchivoDelPaquete(ruta: n)],
            cuantos: 1,
            armadoPorCumple: true,
          ),
      ],
      bytes: _entero(j['bytes']),
      nombreDelZip: _texto(j['zipName']),
      completo: j['complete'] == true,
      faltaEnTexto: _textos(j['missing']),
      avisos: _textos(j['warnings']),
      muyGrande: j['tooLarge'] == true,
    );
  }

  final List<DocumentoDelPaquete> documentos;
  final int? bytes;
  final String? nombreDelZip;

  /// Lo que dice el servidor: verdadero sólo si todo lo elegido está aceptado.
  final bool completo;
  final List<String> faltaEnTexto;
  final List<String> avisos;

  /// Pasa del tope de 200 MB: hay que bajarlo por partes.
  final bool muyGrande;

  List<DocumentoDelPaquete> get faltantes => [for (final d in documentos) if (!d.entra) d];

  int get archivosQueEntran => documentos.where((d) => d.entra).fold(0, (s, d) => s + d.numeroDeArchivos);

  /// Las reglas que se pueden elegir (el índice y el Excel no).
  List<String> get reglas => [for (final d in documentos) if (!d.armadoPorCumple) d.clave];
}

/// «12.4 MB».
String pesoEnTexto(int bytes) =>
    bytes < 1024 * 1024 ? '${(bytes / 1024).ceil()} KB' : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

/// Lo que se pide para la vista previa y para el ZIP (`PackageRequest`).
class PedidoDelPaquete {
  const PedidoDelPaquete({
    required this.periodo,
    this.ligaId,
    this.formaId,
    this.forma,
    this.reglas,
    this.personas = const [],
  });

  /// «2026-11».
  final String periodo;

  /// Nulo: para otro portal (sin Cumple).
  final String? ligaId;
  final String? formaId;

  /// La forma sin guardar, o la guardada cuando se eligen documentos para esta descarga.
  final FormaDelPaquete? forma;

  /// Los documentos elegidos (`includeRules`); nulo = los de la forma.
  final List<String>? reglas;

  /// Sólo para otro portal: el personal que elige.
  final List<String> personas;

  Map<String, Object?> get json => {
    'linkId': ligaId,
    'period': periodo,
    if (formaId != null) 'profileId': formaId,
    if (formaId == null) 'form': {...(forma ?? const FormaDelPaquete()).json, if (reglas case final r?) 'includeRules': r},
    if (ligaId == null) 'workerIds': personas,
  };
}

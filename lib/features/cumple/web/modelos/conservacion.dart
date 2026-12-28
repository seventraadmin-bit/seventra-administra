/// **CU-13 · guardar 5 años.** Hasta cuándo guarda SEVENTRA cada archivo de Cumple.
///
/// El servidor calcula todo con la política vigente (el plazo no vive en la web: si la ley
/// cambia, cambia un dato del servidor). Cada renglón es **un archivo**; la web sólo lo pinta
/// y, si conviene, lo agrupa por proveedor.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';

String? _texto(Object? v) => v is String && v.isNotEmpty ? v : null;
int? _entero(Object? v) => v is num ? v.toInt() : null;

/// Lee `2032-04-30` como **día**, sin hora ni zona: «30/abr/2032» se lee igual en cualquier
/// reloj. Si llega una hora ISO, toma su día.
DiaDeNegocio? diaDeConservacion(Object? valor) {
  final t = _texto(valor);
  if (t == null) return null;
  return DiaDeNegocio.deTexto(t.length > 10 ? t.substring(0, 10) : t);
}

/// Cómo va un archivo (columna `status` del contrato).
enum EstadoDeConservacion {
  /// Lo de la empresa, una firma o el alta de quien sigue en el servicio: el plazo no corre.
  vigente,

  /// Tiene fecha y falta más que el aviso.
  guardado,

  /// Ya entró al aviso: se puede bajar antes de que se borre.
  porBorrar,

  /// SEVENTRA lo retiene (auditoría o juicio).
  conservar,

  /// Ya se borró; queda la constancia.
  borrado;

  static EstadoDeConservacion de(Object? v) => switch (v) {
    'vigente' => vigente,
    'por_borrar' => porBorrar,
    'conservar' => conservar,
    'borrado' => borrado,
    _ => guardado,
  };
}

/// «factura_servicio» → «Factura servicio»; «firma: Contrato» → «Firma: Contrato».
/// [nombres] trae los del catálogo que ya tiene la pantalla (código → nombre).
String nombreDeDocumentos(String codigos, [Map<String, String> nombres = const {}]) {
  if (codigos.trim().isEmpty) return 'Archivo';
  if (codigos.startsWith('cumple.')) return 'Archivo sin colocar en un documento';
  if (codigos.startsWith('firma:')) return 'Firma:${codigos.substring(6)}';
  return codigos
      .split(', ')
      .map((c) => nombres[c] ?? _legible(c))
      .join(', ');
}

String _legible(String codigo) {
  final t = codigo.replaceAll('_', ' ').trim();
  return t.isEmpty ? codigo : '${t[0].toUpperCase()}${t.substring(1)}';
}

/// Un archivo que SEVENTRA guarda (o ya borró).
class ArchivoGuardado {
  const ArchivoGuardado({
    required this.archivoId,
    required this.documentos,
    required this.base,
    required this.estado,
    this.seGuardaHasta,
    this.seBorraDesde,
    this.avisoEnviado = false,
    this.borradoEl,
    this.ligaId,
    this.proveedor,
    this.cliente,
    this.periodo,
    this.nombresDelServidor,
    this.archivoDelProveedorId,
  });

  factory ArchivoGuardado.deJson(Map<String, dynamic> j) => ArchivoGuardado(
    archivoId: _texto(j['fileId']) ?? '',
    documentos: _texto(j['documents']) ?? '',
    base: _texto(j['basisKind']) ?? 'periodo',
    estado: EstadoDeConservacion.de(j['status']),
    seGuardaHasta: diaDeConservacion(j['keepUntil']),
    seBorraDesde: diaDeConservacion(j['deletesFrom']),
    avisoEnviado: j['noticeSent'] == true,
    borradoEl: diaDeConservacion(j['purgedAt']),
    ligaId: _texto(j['linkId']),
    proveedor: _texto(j['supplierName']),
    cliente: _texto(j['clientName']),
    periodo: diaDeConservacion(j['period']),
    nombresDelServidor: switch (j['documentNames']) {
      final List l => _texto(l.whereType<String>().where((x) => x.isNotEmpty).join(', ')),
      final v => _texto(v),
    },
    archivoDelProveedorId: _texto(j['supplierFileId']),
  );

  final String archivoId;

  /// Los códigos de los documentos donde está el archivo, separados por «, ».
  final String documentos;

  /// `periodo`, `empresa`, `personal` o `quitado`.
  final String base;
  final EstadoDeConservacion estado;
  final DiaDeNegocio? seGuardaHasta;
  final DiaDeNegocio? seBorraDesde;
  final bool avisoEnviado;
  final DiaDeNegocio? borradoEl;
  final String? ligaId;
  final String? proveedor;

  /// Del lado del proveedor: de qué cliente(s) es el archivo (`clientName`).
  final String? cliente;

  /// El mes del documento (`period`, el día 1), si es de un mes.
  final DiaDeNegocio? periodo;

  /// Cómo se distingue en la lista: el mes («De enero 2020») o de qué es.
  String get deQueEs => switch (base) {
    'empresa' => 'De la empresa',
    'personal' => 'Alta de una persona',
    'quitado' => 'Quitado sin aceptar',
    _ => periodo == null ? 'De un mes' : 'De ${mesCompleto(periodo!)} ${periodo!.anio}',
  };

  /// `documentNames`: los nombres legibles, si el servidor ya los manda.
  final String? nombresDelServidor;

  /// `supplierFileId`, si el servidor lo manda: une el renglón con la tabla de documentos.
  final String? archivoDelProveedorId;

  /// Qué documento es: el nombre del servidor y, si no viene, el código hecho legible.
  String nombre([Map<String, String> nombres = const {}]) =>
      nombresDelServidor ?? nombreDeDocumentos(documentos, nombres);

  /// Sólo lo que sigue guardado se puede bajar.
  bool get sePuedeBajar => estado != EstadoDeConservacion.borrado;

  /// Lo que dice el contrato que se enseña en cada estado.
  String get enPalabras => switch (estado) {
    EstadoDeConservacion.vigente => 'Se guarda mientras siga vigente',
    EstadoDeConservacion.guardado =>
      seGuardaHasta == null ? 'Se guarda' : 'Se guarda hasta el ${fechaDeNegocioCorta(seGuardaHasta!)}',
    EstadoDeConservacion.porBorrar =>
      seBorraDesde == null ? 'Se borra pronto' : 'Se borra desde el ${fechaDeNegocioCorta(seBorraDesde!)}',
    EstadoDeConservacion.conservar => 'SEVENTRA lo conserva',
    EstadoDeConservacion.borrado =>
      borradoEl == null ? 'Ya se borró' : 'Se borró el ${fechaDeNegocioCorta(borradoEl!)}',
  };
}

/// Los archivos de un proveedor que se borran pronto, juntos para el aviso.
class GrupoPorBorrar {
  const GrupoPorBorrar({required this.nombre, required this.archivos, this.ligaId});

  final String? ligaId;
  final String nombre;
  final List<ArchivoGuardado> archivos;

  /// El primer día en que se puede borrar alguno.
  DiaDeNegocio? get desde {
    DiaDeNegocio? menor;
    for (final a in archivos) {
      final d = a.seBorraDesde;
      if (d != null && (menor == null || d.enTexto.compareTo(menor.enTexto) < 0)) menor = d;
    }
    return menor;
  }

  String get enPalabras {
    final n = archivos.length;
    final cuantos = n == 1 ? '1 archivo' : '$n archivos';
    final d = desde;
    return d == null ? cuantos : '$cuantos · se borran desde el ${fechaDeNegocioCorta(d)}';
  }
}

/// Una lista de archivos guardados: lo que se borra pronto (`/retention/expiring`), lo de un
/// proveedor (`/suppliers/{linkId}/retention`) o todo lo del proveedor (`/retention`, que trae
/// además el plazo y su fundamento).
class ListaDeGuardado {
  const ListaDeGuardado({required this.archivos, this.diasDeAviso, this.anios, this.fundamento});

  factory ListaDeGuardado.deJson(Map<String, dynamic> j) => ListaDeGuardado(
    diasDeAviso: _entero(j['noticeDays']),
    anios: _entero(j['years']),
    fundamento: _texto(j['legalBasis']),
    archivos: [
      if (j['items'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) ArchivoGuardado.deJson(x),
    ],
  );

  final int? diasDeAviso;
  final int? anios;
  final String? fundamento;
  final List<ArchivoGuardado> archivos;

  /// Los renglones que traen `supplierFileId`, por ese id (para la tabla de documentos).
  Map<String, ArchivoGuardado> get porArchivoDelProveedor => {
    for (final a in archivos)
      if (a.archivoDelProveedorId case final id?) id: a,
  };

  List<ArchivoGuardado> get porBorrar => [
    for (final a in archivos)
      if (a.estado == EstadoDeConservacion.porBorrar) a,
  ];

  List<ArchivoGuardado> get vivos => [
    for (final a in archivos)
      if (a.estado != EstadoDeConservacion.borrado) a,
  ];

  List<ArchivoGuardado> get borrados => [
    for (final a in archivos)
      if (a.estado == EstadoDeConservacion.borrado) a,
  ];

  /// Lo que se borra pronto, por proveedor (del lado del proveedor no hay nombre: un grupo).
  List<GrupoPorBorrar> get gruposPorBorrar {
    final grupos = <String, List<ArchivoGuardado>>{};
    final nombres = <String, String>{};
    for (final a in porBorrar) {
      final llave = a.ligaId ?? a.proveedor ?? '';
      (grupos[llave] ??= []).add(a);
      nombres[llave] = a.proveedor ?? '';
    }
    return [
      for (final e in grupos.entries)
        GrupoPorBorrar(ligaId: e.key.isEmpty ? null : e.value.first.ligaId, nombre: nombres[e.key] ?? '', archivos: e.value),
    ];
  }

  /// «SEVENTRA guarda cada documento 5 años … (CFF art. 30)». Sin el plazo, sin número.
  String get nota {
    final plazo = anios == null ? 'el plazo que pide la ley' : (anios == 1 ? '1 año' : '$anios años');
    final ley = fundamento == null ? 'como pide el Código Fiscal' : 'como pide la ley ($fundamento)';
    return 'SEVENTRA guarda cada documento $plazo desde que vence la declaración anual de su año, $ley. '
        'Nadie puede borrarlo antes. Lo de la empresa (acta, REPSE, contrato) se guarda mientras siga vigente '
        'y el plazo corre desde que se reemplaza. Antes de borrar algo te avisamos para que lo descargues.';
  }
}

/// Para la columna «Se guarda hasta» de un documento con varios archivos: primero lo que se
/// borra pronto; luego lo que se guarda con fecha (la más cercana); luego lo demás.
ArchivoGuardado? elQueManda(Iterable<ArchivoGuardado> archivos) {
  ArchivoGuardado? mejor;
  int peso(ArchivoGuardado a) => switch (a.estado) {
    EstadoDeConservacion.porBorrar => 0,
    EstadoDeConservacion.guardado => 1,
    EstadoDeConservacion.conservar => 2,
    EstadoDeConservacion.vigente => 3,
    EstadoDeConservacion.borrado => 4,
  };
  for (final a in archivos) {
    if (mejor == null || peso(a) < peso(mejor)) {
      mejor = a;
    } else if (peso(a) == peso(mejor) && a.seGuardaHasta != null && mejor.seGuardaHasta != null &&
        a.seGuardaHasta!.comoFechaLocal.isBefore(mejor.seGuardaHasta!.comoFechaLocal)) {
      mejor = a;
    }
  }
  return mejor;
}

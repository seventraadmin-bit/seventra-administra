/// **La agenda de documentos** (Cobranza F2): el espejo de `billing/documents`.
///
/// Un documento es una **factura o un recibo que hay que sacar**; lo que pasa al emitirlo vive
/// en `emision.dart`. Los importes y los días **los calcula el servidor**.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../comercial/web/modelos/cobro.dart';
import '../../../comercial/web/modelos/condicion_comercial.dart';
import 'emision.dart';

enum EstadoDeDocumento {
  pendiente('pendiente', 'Pendiente'),
  enPreparacion('en_preparacion', 'En preparación'),
  emitido('emitido', 'Emitido'),
  enviado('enviado', 'Enviado'),
  aceptado('procesado_aceptado', 'Aceptado'),
  noRequerido('no_requerido', 'No se requiere'),
  cancelado('cancelado', 'Cancelado');

  const EstadoDeDocumento(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstadoDeDocumento deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);

  /// Si todavía se trabaja en él.
  bool get vivo => this == pendiente || this == enPreparacion;

  /// Si ya salió. Desde aquí nace lo que se debe.
  bool get yaSeEmitio => this == emitido || this == enviado || this == aceptado;

  /// Una factura está «Emitida»; un recibo, «Emitido».
  String nombreEn(DocumentoDeCobro documento) =>
      documento == DocumentoDeCobro.factura && nombre.endsWith('o')
      ? '${nombre.substring(0, nombre.length - 1)}a'
      : nombre;
}

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  for (final fila in json as List) leer(fila as Map<String, dynamic>),
];

/// Un servicio dentro de un documento, con los días que se le cobran.
class ServicioDelDocumento {
  const ServicioDelDocumento({
    required this.id,
    required this.nombre,
    required this.inicio,
    required this.fin,
    required this.dias,
  });

  factory ServicioDelDocumento.deJson(Map<String, dynamic> json) => ServicioDelDocumento(
    id: json['serviceId'] as String,
    nombre: json['name'] as String,
    inicio: _dia(json['startsOn']),
    fin: _dia(json['endsOn']),
    dias: json['days'] as int,
  );

  final String id;
  final String nombre;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final int dias;
}

/// Un renglón de la agenda.
class DocumentoEnLista {
  const DocumentoEnLista({
    required this.id,
    required this.folio,
    required this.estado,
    required this.documento,
    required this.cliente,
    required this.servicios,
    required this.inicio,
    required this.fin,
    required this.seEmite,
    required this.faltan,
    required this.totalMenores,
    required this.moneda,
    required this.emision,
    required this.cuentaCancelada,
  });

  factory DocumentoEnLista.deJson(Map<String, dynamic> json) => DocumentoEnLista(
    id: json['id'] as String,
    folio: json['code'] as String,
    estado: EstadoDeDocumento.deCodigo(json['status'] as String),
    documento: DocumentoDeCobro.deCodigo(json['documentType'] as String),
    cliente: json['clientName'] as String,
    servicios: _lista(json['services'], ServicioDelDocumento.deJson),
    inicio: _dia(json['periodStartsOn']),
    fin: _dia(json['periodEndsOn']),
    seEmite: _dia(json['issueOn']),
    faltan: json['daysToIssue'] as int?,
    totalMenores: json['totalMinor'] as int?,
    moneda: json['currency'] as String?,
    emision: EmisionDelDocumento.deJson(json['issue']),
    cuentaCancelada: json['receivableCancelled'] as bool,
  );

  /// Nula mientras no se registre.
  final EmisionDelDocumento? emision;

  /// Se emitió y ya no se cobra.
  final bool cuentaCancelada;

  final String id;
  final String folio;
  final EstadoDeDocumento estado;
  final DocumentoDeCobro documento;
  final String cliente;
  final List<ServicioDelDocumento> servicios;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final DiaDeNegocio seEmite;

  /// Días para emitirlo: cero es hoy y negativo, atrasado. Nulo si ya no hay que sacarlo.
  final int? faltan;

  final int? totalMenores;
  final String? moneda;
}

class PaginaDeDocumentos {
  const PaginaDeDocumentos({required this.documentos, required this.siguiente});

  factory PaginaDeDocumentos.deJson(Map<String, dynamic> json) => PaginaDeDocumentos(
    documentos: _lista(json['items'], DocumentoEnLista.deJson),
    siguiente: json['nextCursor'] as String?,
  );

  final List<DocumentoEnLista> documentos;
  final String? siguiente;
}

class ResumenDeLaAgenda {
  const ResumenDeLaAgenda({
    required this.pendientes,
    required this.hoy,
    required this.atrasados,
    required this.totalMenores,
    required this.sinTotal,
    required this.porCrear,
    required this.pendientesDeCualquierMes,
  });

  factory ResumenDeLaAgenda.deJson(Map<String, dynamic> json) => ResumenDeLaAgenda(
    pendientes: json['pending'] as int,
    hoy: json['issuedToday'] as int,
    atrasados: json['overdue'] as int,
    totalMenores: json['expectedTotalMinor'] as int,
    sinTotal: json['withoutTotal'] as int,
    porCrear: json['toCreate'] as int,
    pendientesDeCualquierMes: json['pendingAnyMonth'] as int,
  );

  final int pendientes;
  final int hoy;
  final int atrasados;
  final int totalMenores;

  /// Cuántos no entran en [totalMenores] porque no tienen un total en pesos.
  final int sinTotal;

  /// Cuántos documentos del mes faltan por crear.
  final int porCrear;

  final int pendientesDeCualquierMes;
}

/// La cuenta de un documento. Sin [totalMenores], **no hay un total comparable**.
class CuentaDelDocumento {
  const CuentaDelDocumento({
    required this.lineasMenores,
    required this.faltasMenores,
    required this.ajusteMenores,
    required this.subtotalMenores,
    required this.ivaMenores,
    required this.totalMenores,
    required this.moneda,
  });

  factory CuentaDelDocumento.deJson(Map<String, dynamic> json) => CuentaDelDocumento(
    lineasMenores: json['linesMinor'] as int,
    faltasMenores: json['absencesMinor'] as int,
    ajusteMenores: json['adjustmentMinor'] as int,
    subtotalMenores: json['subtotalMinor'] as int?,
    ivaMenores: json['taxMinor'] as int?,
    totalMenores: json['totalMinor'] as int?,
    moneda: json['currency'] as String?,
  );

  final int lineasMenores;
  final int faltasMenores;
  final int ajusteMenores;
  final int? subtotalMenores;
  final int? ivaMenores;
  final int? totalMenores;
  final String? moneda;
}

/// Un documento que todavía no existe: el que se crearía.
class DocumentoPorCrear {
  const DocumentoPorCrear({
    required this.cliente,
    required this.servicios,
    required this.inicio,
    required this.fin,
    required this.seEmite,
    required this.cuenta,
    required this.documento,
  });

  factory DocumentoPorCrear.deJson(Map<String, dynamic> json) => DocumentoPorCrear(
    cliente: json['clientName'] as String,
    servicios: _lista(json['services'], ServicioDelDocumento.deJson),
    inicio: _dia(json['periodStartsOn']),
    fin: _dia(json['periodEndsOn']),
    seEmite: _dia(json['issueOn']),
    cuenta: CuentaDelDocumento.deJson(json['totals'] as Map<String, dynamic>),
    documento: DocumentoDeCobro.deCodigo(json['documentType'] as String),
  );

  final String cliente;
  final List<ServicioDelDocumento> servicios;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final DiaDeNegocio seEmite;
  final CuentaDelDocumento cuenta;
  final DocumentoDeCobro documento;
}

enum MotivoDeQuedarFuera {
  sinCobro('sin_cobro', 'Todavía no dice cómo se cobra.'),
  seDecideCadaMes(
    'se_decide_cada_mes',
    'Elegiste decidir cada mes con cuáles se junta.',
  ),
  clienteTerminado('cliente_terminado', 'Su cliente está terminado.');

  const MotivoDeQuedarFuera(this.codigo, this.frase);

  final String codigo;
  final String frase;

  static MotivoDeQuedarFuera deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

class ServicioFuera {
  const ServicioFuera({
    required this.servicioId,
    required this.servicio,
    required this.clienteId,
    required this.cliente,
    required this.motivo,
  });

  factory ServicioFuera.deJson(Map<String, dynamic> json) => ServicioFuera(
    servicioId: json['serviceId'] as String,
    servicio: json['serviceName'] as String,
    clienteId: json['clientId'] as String,
    cliente: json['clientName'] as String,
    motivo: MotivoDeQuedarFuera.deCodigo(json['reason'] as String),
  );

  final String servicioId;
  final String servicio;
  final String clienteId;
  final String cliente;
  final MotivoDeQuedarFuera motivo;
}

/// Qué se crearía en un mes y, al confirmar, qué se creó: la misma forma.
class PreparacionDelMes {
  const PreparacionDelMes({
    required this.documentos,
    required this.fuera,
    required this.yaEstaban,
  });

  factory PreparacionDelMes.deJson(Map<String, dynamic> json) => PreparacionDelMes(
    documentos: _lista(json['documents'], DocumentoPorCrear.deJson),
    fuera: _lista(json['leftOut'], ServicioFuera.deJson),
    yaEstaban: json['alreadyPrepared'] as int,
  );

  final List<DocumentoPorCrear> documentos;
  final List<ServicioFuera> fuera;
  final int yaEstaban;
}

/// Un servicio que se puede poner en un documento hecho a mano, o por qué no.
class ServicioParaElegir {
  const ServicioParaElegir({
    required this.id,
    required this.nombre,
    required this.porQueNo,
    required this.documento,
    required this.metodo,
    required this.razonSocial,
    required this.cuentaId,
    required this.cuenta,
  });

  factory ServicioParaElegir.deJson(Map<String, dynamic> json) => ServicioParaElegir(
    id: json['serviceId'] as String,
    nombre: json['name'] as String,
    porQueNo: json['blocked'] as String?,
    documento: switch (json['documentType']) {
      final String codigo => DocumentoDeCobro.deCodigo(codigo),
      _ => null,
    },
    metodo: json['paymentMethod'] as String?,
    razonSocial: ReferenciaConNombre.deJson(json['fiscalEntity']),
    cuentaId: (json['bankAccount'] as Map<String, dynamic>?)?['id'] as String?,
    cuenta: switch (json['totals']) {
      final Map<String, dynamic> t => CuentaDelDocumento.deJson(t),
      _ => null,
    },
  );

  final String id;
  final String nombre;

  /// Escrito por el servidor. Nulo si se puede elegir.
  final String? porQueNo;

  final DocumentoDeCobro? documento;
  final String? metodo;
  final ReferenciaConNombre? razonSocial;
  final String? cuentaId;
  final CuentaDelDocumento? cuenta;

  /// Por qué no puede ir en el mismo documento que [otro], o nulo si sí puede.
  String? porQueNoVaCon(ServicioParaElegir otro) {
    String nombre(DocumentoDeCobro? d) => d == DocumentoDeCobro.recibo ? 'recibo' : 'factura';

    if (documento != otro.documento) {
      return 'No se puede juntar: es ${nombre(documento)} y lo elegido es '
          '${nombre(otro.documento)}.';
    }
    if (razonSocial?.id != otro.razonSocial?.id) {
      return 'No se puede juntar: va a otra razón social.';
    }
    if (metodo != otro.metodo) return 'No se puede juntar: lleva otro método de pago.';
    if (cuentaId != otro.cuentaId) return 'No se puede juntar: se deposita en otra cuenta.';

    return null;
  }
}

/// Una fecha del documento: emitir, pagar o un paso de en medio.
class FechaDelDocumento {
  const FechaDelDocumento({
    required this.lugar,
    required this.etiqueta,
    required this.fecha,
    required this.calculada,
    required this.cambiada,
    required this.motivo,
    required this.cambiadaCon,
    required this.aviso,
  });

  factory FechaDelDocumento.deJson(Map<String, dynamic> json) => FechaDelDocumento(
    lugar: json['position'] as int,
    etiqueta: json['label'] as String,
    fecha: DiaDeNegocio.deTexto(json['date'] as String?),
    calculada: DiaDeNegocio.deTexto(json['calculatedOn'] as String?),
    cambiada: json['changed'] as bool,
    motivo: json['changedReason'] as String?,
    cambiadaCon: json['changedWith'] as int?,
    aviso: json['notice'] as String?,
  );

  final int lugar;
  final String etiqueta;
  final DiaDeNegocio? fecha;

  /// La que salió de la regla del servicio.
  final DiaDeNegocio? calculada;

  final bool cambiada;
  final String? motivo;

  /// El lugar de la fecha con la que se movió.
  final int? cambiadaCon;

  final String? aviso;
}

/// Otra fecha que depende de la que se quiere cambiar.
class FechaQueDepende {
  const FechaQueDepende({
    required this.lugar,
    required this.etiqueta,
    required this.actual,
    required this.nueva,
  });

  factory FechaQueDepende.deJson(Map<String, dynamic> json) => FechaQueDepende(
    lugar: json['position'] as int,
    etiqueta: json['label'] as String,
    actual: DiaDeNegocio.deTexto(json['current'] as String?),
    nueva: DiaDeNegocio.deTexto(json['suggested'] as String?),
  );

  final int lugar;
  final String etiqueta;
  final DiaDeNegocio? actual;
  final DiaDeNegocio? nueva;
}

/// Un renglón de «Qué se cobra»: una foto de la línea, con sus días.
class LineaDelDocumento {
  const LineaDelDocumento({
    required this.servicioId,
    required this.lineaId,
    required this.nombre,
    required this.tipo,
    required this.elementos,
    required this.modo,
    required this.precioMenores,
    required this.moneda,
    required this.iva,
    required this.inicio,
    required this.fin,
    required this.dias,
    required this.importeMenores,
  });

  factory LineaDelDocumento.deJson(Map<String, dynamic> json) => LineaDelDocumento(
    servicioId: json['serviceId'] as String,
    lineaId: json['lineId'] as String,
    nombre: json['name'] as String,
    tipo: TipoDeLinea.values.firstWhere((v) => v.codigo == json['kind']),
    elementos: json['headcount'] as int,
    modo: ModoDeCotizacion.values.firstWhere((v) => v.codigo == json['pricingMode']),
    precioMenores: json['priceMinor'] as int,
    moneda: json['currency'] as String,
    iva: TratamientoDeIva.values.firstWhere((v) => v.codigo == json['taxTreatment']),
    inicio: _dia(json['startsOn']),
    fin: _dia(json['endsOn']),
    dias: json['days'] as int,
    importeMenores: json['subtotalMinor'] as int,
  );

  final String servicioId;
  final String lineaId;
  final String nombre;
  final TipoDeLinea tipo;
  final int elementos;
  final ModoDeCotizacion modo;
  final int precioMenores;
  final String moneda;
  final TratamientoDeIva iva;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final int dias;
  final int importeMenores;
}

/// Una falta con los números de su cuenta.
class FaltaDelDocumento {
  const FaltaDelDocumento({
    required this.id,
    required this.linea,
    required this.dia,
    required this.personas,
    required this.minutos,
    required this.toleranciaMinutos,
    required this.minutosCobrados,
    required this.regla,
    required this.modo,
    required this.precioMenores,
    required this.elementos,
    required this.moneda,
    required this.descuentoMenores,
    required this.observacion,
  });

  factory FaltaDelDocumento.deJson(Map<String, dynamic> json) => FaltaDelDocumento(
    id: json['id'] as String,
    linea: json['lineName'] as String,
    dia: _dia(json['absentOn']),
    personas: json['people'] as int,
    minutos: json['missedMinutes'] as int?,
    toleranciaMinutos: json['toleranceMinutes'] as int?,
    minutosCobrados: json['chargedMinutes'] as int?,
    regla: TipoDeDescuento.deCodigo(json['ruleKind'] as String),
    modo: ModoDeCotizacion.values.firstWhere((v) => v.codigo == json['pricingMode']),
    precioMenores: json['priceMinor'] as int,
    elementos: json['headcount'] as int,
    moneda: json['currency'] as String,
    descuentoMenores: json['discountMinor'] as int,
    observacion: json['notes'] as String?,
  );

  final String id;
  final String linea;
  final DiaDeNegocio dia;
  final int personas;

  /// Nulo es el día completo.
  final int? minutos;

  final int? toleranciaMinutos;

  /// Los que se descuentan, ya sin la tolerancia.
  final int? minutosCobrados;

  final TipoDeDescuento regla;
  final ModoDeCotizacion modo;
  final int precioMenores;
  final int elementos;
  final String moneda;
  final int descuentoMenores;

  /// Lo que aclaró quien la capturó, o nulo.
  final String? observacion;
}

/// Un documento completo.
class DocumentoPorEmitir {
  const DocumentoPorEmitir({
    required this.id,
    required this.folio,
    required this.estado,
    required this.motivoDelEstado,
    required this.version,
    required this.desactualizado,
    required this.documento,
    required this.metodo,
    required this.cliente,
    required this.razonSocial,
    required this.portal,
    required this.portalesDistintos,
    required this.cuentaBancaria,
    required this.inicio,
    required this.fin,
    required this.servicios,
    required this.fechas,
    required this.lineas,
    required this.faltas,
    required this.motivoDelAjuste,
    required this.cuenta,
    required this.correos,
    required this.factura,
    required this.clienteId,
    required this.emision,
    required this.envio,
    required this.porCobrar,
    required this.diasLiberados,
  });

  factory DocumentoPorEmitir.deJson(Map<String, dynamic> json) => DocumentoPorEmitir(
    id: json['id'] as String,
    folio: json['code'] as String,
    estado: EstadoDeDocumento.deCodigo(json['status'] as String),
    motivoDelEstado: json['statusReason'] as String?,
    version: json['version'] as int,
    desactualizado: json['outdated'] as bool,
    documento: DocumentoDeCobro.deCodigo(json['documentType'] as String),
    metodo: MetodoDePago.deCodigo(json['paymentMethod'] as String),
    cliente: json['clientName'] as String,
    razonSocial: ReferenciaConNombre.deJson(json['fiscalEntity']),
    portal: ReferenciaConNombre.deJson(json['clientPortal']),
    portalesDistintos: json['portalsDiffer'] as bool,
    cuentaBancaria: switch (json['bankAccount']) {
      final Map<String, dynamic> c => CuentaParaCobrar.deJson(c),
      _ => null,
    },
    inicio: _dia(json['periodStartsOn']),
    fin: _dia(json['periodEndsOn']),
    servicios: _lista(json['services'], ServicioDelDocumento.deJson),
    fechas: _lista(json['dates'], FechaDelDocumento.deJson),
    lineas: _lista(json['lines'], LineaDelDocumento.deJson),
    faltas: _lista(json['absences'], FaltaDelDocumento.deJson),
    motivoDelAjuste: json['adjustmentReason'] as String?,
    cuenta: CuentaDelDocumento.deJson(json['totals'] as Map<String, dynamic>),
    correos: [for (final c in json['emails'] as List) c as String],
    factura: DatosDeFactura.deJson(json['invoice']),
    clienteId: json['clientId'] as String,
    emision: EmisionDelDocumento.deJson(json['issue']),
    envio: EnvioDelDocumento.deJson(json['sent']),
    porCobrar: PorCobrar.deJson(json['receivable']),
    diasLiberados: json['daysReleased'] as bool,
  );

  final String id;
  final String folio;
  final EstadoDeDocumento estado;
  final String? motivoDelEstado;

  /// Con la que se hace cada acto: si alguien más lo movió, se rechaza.
  final int version;

  /// Los precios, los días o el cobro cambiaron después de prepararlo.
  final bool desactualizado;

  final DocumentoDeCobro documento;
  final MetodoDePago metodo;
  final String cliente;
  final ReferenciaConNombre? razonSocial;
  final ReferenciaConNombre? portal;
  final bool portalesDistintos;
  final CuentaParaCobrar? cuentaBancaria;
  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;
  final List<ServicioDelDocumento> servicios;
  final List<FechaDelDocumento> fechas;
  final List<LineaDelDocumento> lineas;
  final List<FaltaDelDocumento> faltas;
  final String? motivoDelAjuste;
  final CuentaDelDocumento cuenta;
  final List<String> correos;
  final DatosDeFactura? factura;
  final String clienteId;

  /// Nulas mientras no se registren. La cuenta nace con la emisión.
  final EmisionDelDocumento? emision;
  final EnvioDelDocumento? envio;
  final PorCobrar? porCobrar;

  /// Su cuenta se canceló para sacar otra: la agenda vuelve a proponer estos días.
  final bool diasLiberados;

  bool get cuentaCancelada => porCobrar?.cancelada ?? false;

  bool get esFactura => documento == DocumentoDeCobro.factura;

  /// «la factura» o «el recibo», para las frases.
  String get cual => esFactura ? 'la factura' : 'el recibo';

  String get nombresDeServicios => servicios.map((s) => s.nombre).join(' · ');

  /// El total esperado si el ajuste fuera [nuevo], para verlo antes de corregirlo. Nulo si no
  /// habría un total: líneas con distinto IVA. **Al guardar manda el del servidor.**
  int? totalConAjuste(int nuevo) {
    final tratos = {for (final l in lineas) l.iva};
    if (cuenta.moneda == null || tratos.length != 1) return null;

    final subtotal = cuenta.lineasMenores - cuenta.faltasMenores + nuevo;

    return tratos.single == TratamientoDeIva.masIva
        ? subtotal + (subtotal * 16 / 100).round()
        : subtotal;
  }
}

/// **Qué se está viendo en la agenda.** Viaja en la dirección: el enlace se puede pegar y
/// «atrás» vuelve al mismo mes.
class VistaDeAgenda {
  const VistaDeAgenda({
    required this.mes,
    this.deCualquierMes = false,
    this.clienteId,
    this.servicioId,
    this.documento,
    this.estado,
  });

  /// De los parámetros de la dirección. **Lo que no se entienda se ignora.**
  factory VistaDeAgenda.deDireccion(Map<String, String> p, {required DiaDeNegocio hoy}) {
    final partes = (p['mes'] ?? '').split('-');
    final anio = int.tryParse(partes.first);
    final mes = partes.length == 2 ? int.tryParse(partes[1]) : null;
    final seEntiende =
        anio != null && anio >= 2000 && anio <= 2100 && mes != null && mes >= 1 && mes <= 12;

    return VistaDeAgenda(
      mes: seEntiende ? DiaDeNegocio(anio, mes, 1) : DiaDeNegocio(hoy.anio, hoy.mes, 1),
      deCualquierMes: p['ver'] == 'pendientes',
      clienteId: p['cliente'],
      servicioId: p['servicio'],
      documento: DocumentoDeCobro.values
          .where((d) => d.codigo == p['documento'])
          .firstOrNull,
      estado: EstadoDeDocumento.values.where((e) => e.codigo == p['estado']).firstOrNull,
    );
  }

  /// Su día 1.
  final DiaDeNegocio mes;

  /// Los que faltan por sacar, del mes que sea.
  final bool deCualquierMes;

  final String? clienteId;
  final String? servicioId;
  final DocumentoDeCobro? documento;
  final EstadoDeDocumento? estado;

  /// Su propia pestaña. **Fuera de ella no sale ninguno**, tampoco los que tienen su cuenta
  /// cancelada: lo aparta el servidor.
  bool get cancelados => estado == EstadoDeDocumento.cancelado;

  bool get conFiltros =>
      clienteId != null ||
      servicioId != null ||
      documento != null ||
      (estado != null && !cancelados);

  VistaDeAgenda enOtroMes(int cuantos) {
    final movido = DateTime.utc(mes.anio, mes.mes + cuantos);

    return con(mes: DiaDeNegocio(movido.year, movido.month, 1));
  }

  VistaDeAgenda con({
    DiaDeNegocio? mes,
    bool? deCualquierMes,
    String? Function()? clienteId,
    String? Function()? servicioId,
    DocumentoDeCobro? Function()? documento,
    EstadoDeDocumento? Function()? estado,
  }) => VistaDeAgenda(
    mes: mes ?? this.mes,
    deCualquierMes: deCualquierMes ?? this.deCualquierMes,
    clienteId: clienteId == null ? this.clienteId : clienteId(),
    servicioId: servicioId == null ? this.servicioId : servicioId(),
    documento: documento == null ? this.documento : documento(),
    estado: estado == null ? this.estado : estado(),
  );

  Map<String, String> get enDireccion => {
    'mes': '${mes.anio}-${mes.mes.toString().padLeft(2, '0')}',
    if (deCualquierMes) 'ver': 'pendientes',
    if (clienteId case final c?) 'cliente': c,
    if (servicioId case final s?) 'servicio': s,
    if (documento case final d?) 'documento': d.codigo,
    if (estado case final e?) 'estado': e.codigo,
  };

  @override
  bool operator ==(Object other) =>
      other is VistaDeAgenda &&
      other.mes == mes &&
      other.deCualquierMes == deCualquierMes &&
      other.clienteId == clienteId &&
      other.servicioId == servicioId &&
      other.documento == documento &&
      other.estado == estado;

  @override
  int get hashCode =>
      Object.hash(mes, deCualquierMes, clienteId, servicioId, documento, estado);
}

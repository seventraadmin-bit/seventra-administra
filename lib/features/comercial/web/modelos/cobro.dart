/// **Cómo se cobra un servicio** (Cobranza F1): el espejo de `billing-configuration`.
///
/// Las frases —«El día 21», «De la emisión»— **las redacta el servidor**: aquí sólo se
/// guardan. Así la ficha, la vista previa y el historial no pueden decir tres cosas.
library;

import '../../../../core/fechas/dia_de_negocio.dart';

/// Qué documento se le entrega al cliente.
enum DocumentoDeCobro {
  factura('cfdi', 'Factura (CFDI)', 'Factura'),
  recibo('recibo_de_pago', 'Recibo de pago', 'Recibo');

  const DocumentoDeCobro(this.codigo, this.nombre, this.corto);

  final String codigo;
  final String nombre;
  final String corto;

  static DocumentoDeCobro deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

/// Con qué se junta este servicio al cobrarse. **Siempre se elige**: compartir RFC no
/// agrupa nada por sí solo.
enum AgrupacionDeCobro {
  porServicio('por_servicio', 'No, sólo este servicio', 'Este servicio va solo'),
  porRazonSocial(
    'por_entidad_fiscal',
    'Con los de la misma razón social',
    'Se junta con los de la misma razón social',
  ),
  porCliente(
    'por_cliente',
    'Con todos los de este cliente',
    'Se junta con todos los de este cliente',
  ),
  manual('manual', 'Se decide cada mes', 'Se decide cada mes con cuáles se junta');

  const AgrupacionDeCobro(this.codigo, this.nombre, this.enLaFicha);

  final String codigo;
  final String nombre;
  final String enLaFicha;

  static AgrupacionDeCobro deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

enum MetodoDePago {
  pue('pue', 'PUE · En una sola exhibición'),
  ppd('ppd', 'PPD · En parcialidades o diferido'),
  noAplica('no_aplica', 'No aplica');

  const MetodoDePago(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static MetodoDePago deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

/// Las cinco reglas con las que un paso tiene fecha.
enum ReglaDeFecha {
  diaFijo('dia_fijo_del_mes'),
  nesimoDia('n_esimo_dia_semana_del_mes'),
  diasHabiles('dias_habiles_despues_de'),
  diasNaturales('dias_calendario_despues_de'),
  siguienteDia('siguiente_dia_semana_despues_de');

  const ReglaDeFecha(this.codigo);

  final String codigo;

  static ReglaDeFecha deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

enum MesDeLaRegla {
  deInicio('mes_de_inicio', 'del mes en que empieza el periodo'),
  siguiente('mes_siguiente', 'del mes siguiente');

  const MesDeLaRegla(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static MesDeLaRegla? deCodigo(String? codigo) =>
      values.where((v) => v.codigo == codigo).firstOrNull;
}

enum TipoDeDescuento {
  porDia('proporcional_por_dia'),
  porHora('proporcional_por_hora'),
  montoFijo('monto_fijo');

  const TipoDeDescuento(this.codigo);

  final String codigo;

  static TipoDeDescuento deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

/// En qué momento está una forma de cobro. Lo calcula el servidor contra su «hoy».
enum EstadoDelCobro {
  vigente('Vigente'),
  programada('Programada'),
  historica('Histórica'),
  cancelada('Cancelada');

  const EstadoDelCobro(this.nombre);

  final String nombre;
}

/// Los dos pasos que siempre están y no se quitan.
const pasoDeEmision = 'emision';
const pasoDePago = 'pago_esperado';

/// Un paso ya guardado —o devuelto por la vista previa—, con sus palabras.
class EtapaDeCobro {
  const EtapaDeCobro({
    required this.sistema,
    required this.nombre,
    required this.regla,
    required this.mes,
    required this.diaDelMes,
    required this.ordinal,
    required this.diaDeLaSemana,
    required this.dias,
    required this.referencia,
    required this.desdeElCierre,
    required this.etiqueta,
    required this.titular,
    required this.detalle,
  });

  factory EtapaDeCobro.deJson(Map<String, dynamic> json) => EtapaDeCobro(
    sistema: json['systemKind'] as String?,
    nombre: json['name'] as String?,
    regla: ReglaDeFecha.deCodigo(json['ruleKind'] as String),
    mes: MesDeLaRegla.deCodigo(json['monthRelative'] as String?),
    diaDelMes: json['dayOfMonth'] as int?,
    ordinal: json['weekOrdinal'] as int?,
    diaDeLaSemana: json['weekday'] as int?,
    dias: json['offsetDays'] as int?,
    referencia: json['reference'] as int?,
    desdeElCierre: json['referencesPeriodClose'] as bool,
    etiqueta: json['label'] as String,
    titular: json['headline'] as String,
    detalle: json['detail'] as String,
  );

  final String? sistema;
  final String? nombre;
  final ReglaDeFecha regla;
  final MesDeLaRegla? mes;
  final int? diaDelMes;
  final int? ordinal;
  final int? diaDeLaSemana;
  final int? dias;
  final int? referencia;
  final bool desdeElCierre;

  final String etiqueta;
  final String titular;
  final String detalle;
}

class DescuentoDeCobro {
  const DescuentoDeCobro({
    required this.tipo,
    this.toleranciaMinutos,
    this.porDiaMenores,
    this.porHoraMenores,
  });

  factory DescuentoDeCobro.deJson(Map<String, dynamic> json) => DescuentoDeCobro(
    tipo: TipoDeDescuento.deCodigo(json['kind'] as String),
    toleranciaMinutos: json['toleranceMinutes'] as int?,
    porDiaMenores: json['fixedAmountPerDayMinor'] as int?,
    porHoraMenores: json['fixedAmountPerHourMinor'] as int?,
  );

  final TipoDeDescuento tipo;
  final int? toleranciaMinutos;
  final int? porDiaMenores;
  final int? porHoraMenores;

  Map<String, Object?> aJson() => {
    'kind': tipo.codigo,
    'toleranceMinutes': toleranciaMinutos,
    'fixedAmountPerDayMinor': porDiaMenores,
    'fixedAmountPerHourMinor': porHoraMenores,
  };
}

/// Una razón social o un portal citados por una forma de cobro, aunque ya estén archivados.
class ReferenciaConNombre {
  const ReferenciaConNombre({
    required this.id,
    required this.nombre,
    required this.archivada,
  });

  static ReferenciaConNombre? deJson(Object? json) => json is Map<String, dynamic>
      ? ReferenciaConNombre(
          id: json['id'] as String,
          nombre: json['name'] as String,
          archivada: json['archived'] as bool,
        )
      : null;

  final String id;
  final String nombre;
  final bool archivada;
}

/// Una clave del SAT con su nombre: un uso de CFDI o un régimen fiscal.
class ClaveDelSat {
  const ClaveDelSat({required this.codigo, required this.nombre});

  factory ClaveDelSat.deJson(Map<String, dynamic> json) =>
      ClaveDelSat(codigo: json['code'] as String, nombre: json['name'] as String);

  static ClaveDelSat? siHay(Object? json) =>
      json is Map<String, dynamic> ? ClaveDelSat.deJson(json) : null;

  final String codigo;
  final String nombre;

  /// `G03 · Gastos en general`.
  String get etiqueta => '$codigo · $nombre';
}

/// Lo que pide el portal de factura además de la razón social y el método. **Lo que falta
/// viene nulo y se dice**: no impide cobrar, pero sin ello no se puede facturar.
class DatosDeFactura {
  const DatosDeFactura({
    required this.uso,
    required this.rfc,
    required this.regimen,
    required this.codigoPostal,
  });

  static DatosDeFactura? deJson(Object? json) => json is Map<String, dynamic>
      ? DatosDeFactura(
          uso: ClaveDelSat.siHay(json['cfdiUse']),
          rfc: json['taxId'] as String?,
          regimen: ClaveDelSat.siHay(json['fiscalRegime']),
          codigoPostal: json['postalCode'] as String?,
        )
      : null;

  final ClaveDelSat? uso;
  final String? rfc;
  final ClaveDelSat? regimen;
  final String? codigoPostal;
}

/// Una cuenta de la empresa para elegir: **nunca el número completo**.
class CuentaParaCobrar {
  const CuentaParaCobrar({
    required this.id,
    required this.alias,
    required this.banco,
    required this.ultimosCuatro,
    required this.moneda,
    required this.activa,
  });

  factory CuentaParaCobrar.deJson(Map<String, dynamic> json) => CuentaParaCobrar(
    id: json['id'] as String,
    alias: json['alias'] as String,
    banco: json['bank'] as String,
    ultimosCuatro: json['lastFour'] as String,
    moneda: json['currency'] as String,
    activa: json['status'] == 'activa',
  );

  final String id;
  final String alias;
  final String banco;
  final String ultimosCuatro;
  final String moneda;
  final bool activa;

  String get etiqueta => '$alias · $banco · $ultimosCuatro';
}

/// Una fecha de un periodo con su aviso —«Festivo · Año Nuevo», «Domingo»—. **Avisa y no
/// mueve**: la fecha ya viene como la regla la dio.
class FechaDeCobro {
  const FechaDeCobro({required this.fecha, required this.aviso});

  factory FechaDeCobro.deJson(Map<String, dynamic> json) => FechaDeCobro(
    fecha: DiaDeNegocio.deTexto(json['date'] as String?),
    aviso: json['notice'] as String?,
  );

  final DiaDeNegocio? fecha;
  final String? aviso;
}

/// Una forma de cobro con sus fechas de inicio y fin.
class VigenciaDeCobro {
  const VigenciaDeCobro({
    required this.id,
    required this.estado,
    required this.inicio,
    required this.fin,
    required this.laTerminaLaSiguiente,
    required this.documento,
    required this.diaDeInicio,
    required this.periodo,
    required this.resumen,
    required this.agrupacion,
    required this.metodo,
    required this.requiereComplemento,
    required this.razonSocial,
    required this.factura,
    required this.portal,
    required this.cuenta,
    required this.observaciones,
    required this.motivoDeCancelacion,
    required this.version,
    required this.etapas,
    required this.correos,
    required this.descuentos,
  });

  factory VigenciaDeCobro.deJson(Map<String, dynamic> json) => VigenciaDeCobro(
    id: json['id'] as String,
    estado: EstadoDelCobro.values.byName(json['state'] as String),
    inicio: DiaDeNegocio.deTexto(json['startsOn'] as String)!,
    fin: DiaDeNegocio.deTexto(json['endsOn'] as String?),
    laTerminaLaSiguiente: json['endedByNext'] as bool,
    documento: DocumentoDeCobro.deCodigo(json['documentType'] as String),
    diaDeInicio: json['periodStartDay'] as int,
    periodo: json['periodLabel'] as String,
    resumen: json['summary'] as String,
    agrupacion: AgrupacionDeCobro.deCodigo(json['grouping'] as String),
    metodo: MetodoDePago.deCodigo(json['paymentMethod'] as String),
    requiereComplemento: json['requiresComplement'] as bool,
    razonSocial: ReferenciaConNombre.deJson(json['fiscalEntity']),
    factura: DatosDeFactura.deJson(json['invoice']),
    portal: ReferenciaConNombre.deJson(json['clientPortal']),
    cuenta: json['bankAccount'] == null
        ? null
        : CuentaParaCobrar.deJson(json['bankAccount'] as Map<String, dynamic>),
    observaciones: json['notes'] as String?,
    motivoDeCancelacion: json['cancelledReason'] as String?,
    version: json['version'] as int,
    etapas: [
      for (final e in json['stages'] as List)
        EtapaDeCobro.deJson(e as Map<String, dynamic>),
    ],
    correos: [for (final c in json['emails'] as List) c as String],
    descuentos: [
      for (final d in json['discounts'] as List)
        DescuentoDeCobro.deJson(d as Map<String, dynamic>),
    ],
  );

  final String id;
  final EstadoDelCobro estado;
  final DiaDeNegocio inicio;
  final DiaDeNegocio? fin;

  /// Su fin lo puso el cambio que viene después: si ése se cancela, se le quita.
  final bool laTerminaLaSiguiente;

  final DocumentoDeCobro documento;
  final int diaDeInicio;
  final String periodo;
  final String resumen;
  final AgrupacionDeCobro agrupacion;
  final MetodoDePago metodo;
  final bool requiereComplemento;
  final ReferenciaConNombre? razonSocial;

  /// Nulo en un recibo, que no pasa por el portal de factura.
  final DatosDeFactura? factura;

  final ReferenciaConNombre? portal;
  final CuentaParaCobrar? cuenta;
  final String? observaciones;
  final String? motivoDeCancelacion;

  /// Con la que se corrige, se cierra o se cancela: si alguien más la movió, se rechaza.
  final int version;

  final List<EtapaDeCobro> etapas;
  final List<String> correos;
  final List<DescuentoDeCobro> descuentos;

  bool get viva => estado != EstadoDelCobro.cancelada;
}

/// Todo lo que se sabe de cómo se cobra un servicio. Sin [vigencias], le falta decirlo.
class ConfiguracionDeCobro {
  const ConfiguracionDeCobro({
    required this.inicioDelServicio,
    required this.actualId,
    required this.proximoPago,
    required this.vigencias,
  });

  factory ConfiguracionDeCobro.deJson(Map<String, dynamic> json) => ConfiguracionDeCobro(
    inicioDelServicio: DiaDeNegocio.deTexto(json['serviceStartedOn'] as String)!,
    actualId: json['currentTermId'] as String?,
    proximoPago: json['nextPayment'] == null
        ? null
        : FechaDeCobro.deJson(json['nextPayment'] as Map<String, dynamic>),
    vigencias: [
      for (final t in json['terms'] as List)
        VigenciaDeCobro.deJson(t as Map<String, dynamic>),
    ],
  );

  final DiaDeNegocio inicioDelServicio;
  final String? actualId;
  final FechaDeCobro? proximoPago;

  /// De la más reciente a la más antigua, con las canceladas.
  final List<VigenciaDeCobro> vigencias;

  /// La que se enseña en la ficha: la vigente, o la próxima, o la última que hubo.
  VigenciaDeCobro? get actual => vigencias.where((v) => v.id == actualId).firstOrNull;

  /// Sólo la única viva se corrige: con otra detrás ya es historia y se cambia desde una
  /// fecha. El servidor lo exige igual; esto evita ofrecer un botón que contesta que no.
  bool get sePuedeCorregir => vigencias.where((v) => v.viva).length == 1;
}

class PeriodoDeCobro {
  const PeriodoDeCobro({required this.inicio, required this.fin, required this.fechas});

  factory PeriodoDeCobro.deJson(Map<String, dynamic> json) => PeriodoDeCobro(
    inicio: DiaDeNegocio.deTexto(json['startsOn'] as String)!,
    fin: DiaDeNegocio.deTexto(json['endsOn'] as String)!,
    fechas: [
      for (final f in json['stages'] as List)
        FechaDeCobro.deJson(f as Map<String, dynamic>),
    ],
  );

  final DiaDeNegocio inicio;
  final DiaDeNegocio fin;

  /// Una por paso, en el mismo orden que [PeriodosDeCobro.etapas].
  final List<FechaDeCobro> fechas;
}

/// Doce periodos con las fechas de cada paso.
class PeriodosDeCobro {
  const PeriodosDeCobro({required this.etapas, required this.periodos});

  factory PeriodosDeCobro.deJson(Map<String, dynamic> json) => PeriodosDeCobro(
    etapas: [
      for (final e in json['stages'] as List)
        EtapaDeCobro.deJson(e as Map<String, dynamic>),
    ],
    periodos: [
      for (final p in json['periods'] as List)
        PeriodoDeCobro.deJson(p as Map<String, dynamic>),
    ],
  );

  final List<EtapaDeCobro> etapas;
  final List<PeriodoDeCobro> periodos;
}

/// «Del 21 al 20» o «Mes completo».
String periodoCorto(int diaDeInicio) =>
    diaDeInicio == 1 ? 'Mes completo' : 'Del $diaDeInicio al ${diaDeInicio - 1}';

String enMinuscula(String texto) =>
    texto.isEmpty ? texto : texto[0].toLowerCase() + texto.substring(1);

/// Una línea con lo esencial, **con las palabras que devolvió el servidor**.
String resumenDeCobro(
  DocumentoDeCobro documento,
  int diaDeInicio,
  List<EtapaDeCobro> etapas,
) {
  String frase(String sistema) {
    final e = etapas.firstWhere((e) => e.sistema == sistema);

    return '${enMinuscula(e.titular)} ${enMinuscula(e.detalle)}';
  }

  return '${documento.corto}, ${enMinuscula(periodoCorto(diaDeInicio))} · '
      'se emite ${frase(pasoDeEmision)} · se paga ${frase(pasoDePago)}';
}

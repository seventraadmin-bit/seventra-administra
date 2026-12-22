/// **REPORTES 13B** — el reporte General y el de Finanzas por periodo. Los calcula el servidor;
/// aquí sólo se leen. Todo en pesos y por lo que pasó por las cuentas: lo cargado a una tarjeta
/// cuenta cuando se paga.
library;

import '../../../../core/fechas/dia_de_negocio.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

int _menores(Map<String, dynamic> json, String cual) => (json[cual] as num?)?.toInt() ?? 0;

double? _decimal(Object? json) => (json as num?)?.toDouble();

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  for (final fila in (json as List?) ?? const []) leer(fila as Map<String, dynamic>),
];

/// Los periodos que se eligen arriba de Reportes (g13-4).
enum PeriodoElegible {
  esteMes('este_mes', 'Este mes'),
  mesAnterior('mes_anterior', 'Mes anterior'),
  ultimos30('ultimos_30', 'Últimos 30 días'),
  esteAnio('este_anio', 'Este año'),
  elegir('elegir', 'Elegir');

  const PeriodoElegible(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static PeriodoElegible? deCodigo(String? codigo) =>
      values.where((p) => p.codigo == codigo).firstOrNull;
}

/// Lo que se pide: un periodo de la lista o, con [PeriodoElegible.elegir], del [desde] al
/// [hasta], los dos incluidos. Viaja en la dirección.
class PeriodoPedido {
  const PeriodoPedido([this.clave = PeriodoElegible.esteMes, this.desde, this.hasta]);

  /// **Lo que no se entienda se ignora**: «Elegir» sin sus dos días es «Este mes».
  factory PeriodoPedido.deDireccion(Map<String, String> p) {
    final clave = PeriodoElegible.deCodigo(p['periodo']) ?? PeriodoElegible.esteMes;
    final desde = DiaDeNegocio.deTexto(p['desde'] ?? '');
    final hasta = DiaDeNegocio.deTexto(p['hasta'] ?? '');

    if (clave != PeriodoElegible.elegir) return PeriodoPedido(clave);
    if (desde == null || hasta == null) return const PeriodoPedido();

    return PeriodoPedido(clave, desde, hasta);
  }

  final PeriodoElegible clave;
  final DiaDeNegocio? desde;
  final DiaDeNegocio? hasta;

  Map<String, String> get enDireccion => {
    if (clave != PeriodoElegible.esteMes) 'periodo': clave.codigo,
    if (desde case final d? when clave == PeriodoElegible.elegir) 'desde': d.enTexto,
    if (hasta case final h? when clave == PeriodoElegible.elegir) 'hasta': h.enTexto,
  };

  /// Para el servidor.
  Map<String, String> get enConsulta => {
    'period': clave.codigo,
    if (desde case final d? when clave == PeriodoElegible.elegir) 'from': d.enTexto,
    if (hasta case final h? when clave == PeriodoElegible.elegir) 'to': h.enTexto,
  };

  @override
  bool operator ==(Object other) =>
      other is PeriodoPedido && other.clave == clave && other.desde == desde && other.hasta == hasta;

  @override
  int get hashCode => Object.hash(clave, desde, hasta);
}

/// El periodo que contestó el servidor, y con qué lo compara.
class PeriodoDelReporte {
  const PeriodoDelReporte({
    required this.desde,
    required this.hasta,
    required this.anteriorDesde,
    required this.anteriorHasta,
    required this.etiqueta,
    required this.nombreDelAnterior,
  });

  factory PeriodoDelReporte.deJson(Map<String, dynamic> json) => PeriodoDelReporte(
    desde: _dia(json['from']),
    hasta: _dia(json['to']),
    anteriorDesde: _dia(json['previousFrom']),
    anteriorHasta: _dia(json['previousTo']),
    etiqueta: json['label'] as String,
    nombreDelAnterior: json['previousName'] as String,
  );

  final DiaDeNegocio desde;
  final DiaDeNegocio hasta;
  final DiaDeNegocio anteriorDesde;
  final DiaDeNegocio anteriorHasta;

  /// «1 al 22 de diciembre de 2026».
  final String etiqueta;

  /// «noviembre», «2025» o «el periodo anterior».
  final String nombreDelAnterior;
}

/// «Nómina · $168,400.00 · 61.9 %».
class MontoConParte {
  const MontoConParte(this.nombre, this.menores, this.parte);

  factory MontoConParte.deJson(Map<String, dynamic> json) =>
      MontoConParte(json['name'] as String, _menores(json, 'amountMinor'), _decimal(json['percent']));

  final String nombre;
  final int menores;
  final double? parte;
}

class MesDeLaGrafica {
  const MesDeLaGrafica(this.mes, this.entroMenores, this.salioMenores);

  factory MesDeLaGrafica.deJson(Map<String, dynamic> json) =>
      MesDeLaGrafica(_dia(json['month']), _menores(json, 'inMinor'), _menores(json, 'outMinor'));

  final DiaDeNegocio mes;
  final int entroMenores;
  final int salioMenores;
}

/// Lo que se avisa en «Para que lo veas». Sale sólo de los números.
class AvisoDelReporte {
  const AvisoDelReporte({required this.bien, required this.titulo, required this.detalle, this.lleva});

  factory AvisoDelReporte.deJson(Map<String, dynamic> json) => AvisoDelReporte(
    bien: json['kind'] == 'bien',
    titulo: json['title'] as String,
    detalle: json['detail'] as String,
    lleva: json['link'] as String?,
  );

  final bool bien;
  final String titulo;
  final String detalle;

  /// `cartera`, `plazas` o nada.
  final String? lleva;
}

/// Cómo está la empresa hoy. Lo de personal es nulo si quien lo pide no ve Personal.
class ComoEstasHoy {
  const ComoEstasHoy({
    required this.tienesMenores,
    required this.teDebenMenores,
    required this.debesMenores,
    this.personalActivo,
    this.serviciosActivos,
    this.plazas,
    this.cubiertas,
  });

  factory ComoEstasHoy.deJson(Map<String, dynamic> json) => ComoEstasHoy(
    tienesMenores: _menores(json, 'haveMinor'),
    teDebenMenores: _menores(json, 'owedToYouMinor'),
    debesMenores: _menores(json, 'youOweMinor'),
    personalActivo: (json['activeStaff'] as num?)?.toInt(),
    serviciosActivos: (json['activeServices'] as num?)?.toInt(),
    plazas: (json['headcount'] as num?)?.toInt(),
    cubiertas: (json['covered'] as num?)?.toInt(),
  );

  final int tienesMenores;
  final int teDebenMenores;
  final int debesMenores;
  final int? personalActivo;
  final int? serviciosActivos;
  final int? plazas;
  final int? cubiertas;
}

/// El reporte General (g13-4).
class ReporteGeneral {
  const ReporteGeneral({
    required this.periodo,
    required this.entroMenores,
    required this.salioMenores,
    required this.tequedoMenores,
    required this.margen,
    required this.antesEntroMenores,
    required this.antesSalioMenores,
    required this.antesMargen,
    required this.cambioEntro,
    required this.cambioSalio,
    required this.eventos,
    required this.meses,
    required this.enQueSeFue,
    required this.hoy,
    required this.avisos,
    required this.otrasMonedas,
  });

  factory ReporteGeneral.deJson(Map<String, dynamic> json) => ReporteGeneral(
    periodo: PeriodoDelReporte.deJson(json['period'] as Map<String, dynamic>),
    entroMenores: _menores(json, 'inMinor'),
    salioMenores: _menores(json, 'outMinor'),
    tequedoMenores: _menores(json, 'keptMinor'),
    margen: _decimal(json['margin']),
    antesEntroMenores: _menores(json, 'previousInMinor'),
    antesSalioMenores: _menores(json, 'previousOutMinor'),
    antesMargen: _decimal(json['previousMargin']),
    cambioEntro: _decimal(json['inChange']),
    cambioSalio: _decimal(json['outChange']),
    eventos: (json['events'] as num?)?.toInt() ?? 0,
    meses: _lista(json['months'], MesDeLaGrafica.deJson),
    enQueSeFue: _lista(json['spending'], MontoConParte.deJson),
    hoy: ComoEstasHoy.deJson(json['today'] as Map<String, dynamic>),
    avisos: _lista(json['notes'], AvisoDelReporte.deJson),
    otrasMonedas: [for (final m in (json['otherCurrencies'] as List?) ?? const []) m as String],
  );

  final PeriodoDelReporte periodo;
  final int entroMenores;
  final int salioMenores;
  final int tequedoMenores;
  final double? margen;
  final int antesEntroMenores;
  final int antesSalioMenores;
  final double? antesMargen;

  /// Contra el periodo anterior, en porcentaje. Nulo si antes no hubo nada.
  final double? cambioEntro;
  final double? cambioSalio;

  final int eventos;
  final List<MesDeLaGrafica> meses;
  final List<MontoConParte> enQueSeFue;
  final ComoEstasHoy hoy;
  final List<AvisoDelReporte> avisos;
  final List<String> otrasMonedas;
}

/// Lo que entró en el periodo, en la vista «Pagos».
class CobroDelPeriodo {
  const CobroDelPeriodo({
    required this.dia,
    required this.folio,
    required this.deQue,
    required this.cliente,
    required this.concepto,
    required this.forma,
    required this.menores,
  });

  factory CobroDelPeriodo.deJson(Map<String, dynamic> json) => CobroDelPeriodo(
    dia: _dia(json['on']),
    folio: json['code'] as String,
    deQue: json['kind'] as String,
    cliente: json['clientName'] as String?,
    concepto: json['concept'] as String? ?? '',
    forma: json['form'] as String?,
    menores: _menores(json, 'amountMinor'),
  );

  final DiaDeNegocio dia;
  final String folio;

  /// `cobranza`, `evento` u `otro`.
  final String deQue;
  final String? cliente;
  final String concepto;
  final String? forma;
  final int menores;
}

/// Una deuda en la vista «Deudas».
class DeudaDelPeriodo {
  const DeudaDelPeriodo({
    required this.id,
    required this.folio,
    required this.nombre,
    required this.aQuien,
    required this.pagadoMenores,
    required this.interesesMenores,
    required this.cargadoMenores,
    required this.debesMenores,
  });

  factory DeudaDelPeriodo.deJson(Map<String, dynamic> json) => DeudaDelPeriodo(
    id: json['id'] as String,
    folio: json['code'] as String,
    nombre: json['name'] as String,
    aQuien: json['creditor'] as String?,
    pagadoMenores: _menores(json, 'paidMinor'),
    interesesMenores: _menores(json, 'interestMinor'),
    cargadoMenores: _menores(json, 'chargedMinor'),
    debesMenores: _menores(json, 'balanceMinor'),
  );

  final String id;
  final String folio;
  final String nombre;
  final String? aQuien;
  final int pagadoMenores;
  final int interesesMenores;
  final int cargadoMenores;
  final int debesMenores;
}

/// El reporte de Finanzas (g13-6): el Resumen, los Pagos y las Deudas del periodo.
class ReporteDeFinanzas {
  const ReporteDeFinanzas({
    required this.periodo,
    required this.clienteId,
    required this.cliente,
    required this.entroMenores,
    required this.cobranzaMenores,
    required this.eventosMenores,
    required this.otrosMenores,
    required this.salioMenores,
    required this.pagosDeDeudasMenores,
    required this.conTarjetaMenores,
    required this.teDebenMenores,
    required this.debesMenores,
    required this.ingresos,
    required this.egresos,
    required this.pagos,
    required this.deudas,
    required this.otrasMonedas,
  });

  factory ReporteDeFinanzas.deJson(Map<String, dynamic> json) => ReporteDeFinanzas(
    periodo: PeriodoDelReporte.deJson(json['period'] as Map<String, dynamic>),
    clienteId: json['clientId'] as String?,
    cliente: json['clientName'] as String?,
    entroMenores: _menores(json, 'inMinor'),
    cobranzaMenores: _menores(json, 'collectedMinor'),
    eventosMenores: _menores(json, 'eventsMinor'),
    otrosMenores: _menores(json, 'otherInMinor'),
    salioMenores: _menores(json, 'outMinor'),
    pagosDeDeudasMenores: _menores(json, 'debtPaymentsMinor'),
    conTarjetaMenores: _menores(json, 'withCardMinor'),
    teDebenMenores: _menores(json, 'owedToYouMinor'),
    debesMenores: _menores(json, 'youOweMinor'),
    ingresos: _lista(json['income'], MontoConParte.deJson),
    egresos: _lista(json['spending'], MontoConParte.deJson),
    pagos: _lista(json['payments'], CobroDelPeriodo.deJson),
    deudas: _lista(json['debts'], DeudaDelPeriodo.deJson),
    otrasMonedas: [for (final m in (json['otherCurrencies'] as List?) ?? const []) m as String],
  );

  final PeriodoDelReporte periodo;
  final String? clienteId;
  final String? cliente;
  final int entroMenores;
  final int cobranzaMenores;
  final int eventosMenores;
  final int otrosMenores;
  final int salioMenores;
  final int pagosDeDeudasMenores;
  final int conTarjetaMenores;
  final int teDebenMenores;
  final int debesMenores;
  final List<MontoConParte> ingresos;
  final List<MontoConParte> egresos;
  final List<CobroDelPeriodo> pagos;
  final List<DeudaDelPeriodo> deudas;
  final List<String> otrasMonedas;
}

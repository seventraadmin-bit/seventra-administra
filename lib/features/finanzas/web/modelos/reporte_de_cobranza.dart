/// **Los reportes de Cobranza** (F7): la cobranza de un mes y la cartera a hoy. Los dos los
/// calcula el servidor; aquí sólo se leen.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'cuenta_por_cobrar.dart';
import 'pago.dart';
import 'reportes_del_periodo.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  for (final fila in json as List) leer(fila as Map<String, dynamic>),
];

// ===========================================================================
// La cobranza del mes
// ===========================================================================

/// Una cuenta en el mes. **O es cargo del mes o es saldo anterior, nunca las dos.**
class RenglonDelMes {
  const RenglonDelMes({
    required this.cuentaId,
    required this.cliente,
    required this.servicios,
    required this.folio,
    required this.vence,
    required this.deAntes,
    required this.cargoMenores,
    required this.anteriorMenores,
    required this.pagadoMenores,
    required this.faltaMenores,
    required this.estado,
    required this.conPagoParcial,
    required this.diasDeAtraso,
  });

  factory RenglonDelMes.deJson(Map<String, dynamic> json) => RenglonDelMes(
    cuentaId: json['receivableId'] as String,
    cliente: json['clientName'] as String,
    servicios: [for (final s in json['services'] as List) s as String],
    folio: json['folio'] as String,
    vence: _dia(json['dueOn']),
    deAntes: json['fromBefore'] as bool,
    cargoMenores: json['chargeMinor'] as int,
    anteriorMenores: json['previousMinor'] as int,
    pagadoMenores: json['paidMinor'] as int,
    faltaMenores: json['balanceMinor'] as int,
    estado: EstadoDeCuenta.deCodigo(json['state'] as String),
    conPagoParcial: json['partiallyPaid'] as bool,
    diasDeAtraso: json['daysLate'] as int,
  );

  final String cuentaId;
  final String cliente;
  final List<String> servicios;
  final String folio;
  final DiaDeNegocio vence;

  /// Se emitió antes del mes y todavía debía al empezarlo.
  final bool deAntes;

  final int cargoMenores;
  final int anteriorMenores;
  final int pagadoMenores;
  final int faltaMenores;
  final EstadoDeCuenta estado;
  final bool conPagoParcial;
  final int diasDeAtraso;
}

class CobranzaPorMoneda {
  const CobranzaPorMoneda({
    required this.moneda,
    required this.cargosMenores,
    required this.anteriorMenores,
    required this.totalMenores,
    required this.pagadoMenores,
    required this.faltaMenores,
    required this.porcentaje,
    required this.clientesQueDeben,
    required this.porEmitir,
    required this.renglones,
  });

  factory CobranzaPorMoneda.deJson(Map<String, dynamic> json) => CobranzaPorMoneda(
    moneda: json['currency'] as String,
    cargosMenores: json['chargesMinor'] as int,
    anteriorMenores: json['previousMinor'] as int,
    totalMenores: json['totalMinor'] as int,
    pagadoMenores: json['paidMinor'] as int,
    faltaMenores: json['balanceMinor'] as int,
    porcentaje: json['paidPercent'] as num?,
    clientesQueDeben: json['clientsOwing'] as int,
    porEmitir: montoDeJson(json['toIssue']),
    renglones: _lista(json['rows'], RenglonDelMes.deJson),
  );

  final String moneda;
  final int cargosMenores;
  final int anteriorMenores;
  final int totalMenores;
  final int pagadoMenores;
  final int faltaMenores;

  /// Con un decimal. Nulo si no había nada que cobrar.
  final num? porcentaje;

  final int clientesQueDeben;

  /// Documentos del mes que faltan de emitir. **No están sumados.**
  final MontoDeCartera porEmitir;

  final List<RenglonDelMes> renglones;
}

class CobranzaDelMes {
  const CobranzaDelMes({
    required this.mes,
    required this.corte,
    required this.porEmitirSinTotal,
    required this.monedas,
  });

  factory CobranzaDelMes.deJson(Map<String, dynamic> json) => CobranzaDelMes(
    mes: _dia(json['month']),
    corte: _dia(json['cutoff']),
    porEmitirSinTotal: json['toIssueWithoutTotal'] as int,
    monedas: _lista(json['currencies'], CobranzaPorMoneda.deJson),
  );

  final DiaDeNegocio mes;

  /// Hasta qué día se contó: hoy, o el último del mes si ya pasó.
  final DiaDeNegocio corte;

  /// Faltan de emitir y no se sabe por cuánto.
  final int porEmitirSinTotal;

  final List<CobranzaPorMoneda> monedas;
}

// ===========================================================================
// La cartera a hoy
// ===========================================================================

/// [promesa] viene si el tramo es una sola cuenta y la prometieron.
typedef TramoEsperado = ({MontoDeCartera monto, DiaDeNegocio? promesa});

class DeudaDelCliente {
  const DeudaDelCliente({
    required this.clienteId,
    required this.cliente,
    required this.cuantas,
    required this.vencidoMenores,
    required this.saldoMenores,
    required this.folio,
    required this.vence,
    required this.diasDeAtraso,
  });

  factory DeudaDelCliente.deJson(Map<String, dynamic> json) => DeudaDelCliente(
    clienteId: json['clientId'] as String,
    cliente: json['clientName'] as String,
    cuantas: json['count'] as int,
    vencidoMenores: json['overdueMinor'] as int,
    saldoMenores: json['balanceMinor'] as int,
    folio: json['folio'] as String,
    vence: _dia(json['dueOn']),
    diasDeAtraso: json['daysLate'] as int,
  );

  final String clienteId;
  final String cliente;
  final int cuantas;
  final int vencidoMenores;
  final int saldoMenores;

  /// El de su cuenta más atrasada o, si ninguna venció, la que vence primero.
  final String folio;
  final DiaDeNegocio vence;
  final int diasDeAtraso;
}

class CarteraDelReporte {
  const CarteraDelReporte({
    required this.cartera,
    required this.porcentajeVencido,
    required this.atrasoPromedio,
    required this.esperado,
    required this.sinFechaMenores,
    required this.clientes,
  });

  factory CarteraDelReporte.deJson(Map<String, dynamic> json) {
    final esperado = json['expected'] as Map<String, dynamic>;

    TramoEsperado tramo(String cual) {
      final t = esperado[cual] as Map<String, dynamic>;

      return (
        monto: montoDeJson(t),
        promesa: DiaDeNegocio.deTexto(t['promisedOn'] as String?),
      );
    }

    return CarteraDelReporte(
      cartera: Cartera.deJson(json['aging'] as Map<String, dynamic>),
      porcentajeVencido: json['overduePercent'] as num?,
      atrasoPromedio: json['averageDaysLate'] as int?,
      esperado: [
        ('En 7 días', tramo('within7')),
        ('De 8 a 15 días', tramo('days8To15')),
        ('De 16 a 30 días', tramo('days16To30')),
        ('Después', tramo('later')),
      ],
      sinFechaMenores: tramo('withoutDate').monto.menores,
      clientes: _lista(json['clients'], DeudaDelCliente.deJson),
    );
  }

  final Cartera cartera;
  final num? porcentajeVencido;

  /// En días, y pesa más lo que más debe. Nulo si nada ha vencido.
  final int? atrasoPromedio;

  final List<(String, TramoEsperado)> esperado;

  /// Ya venció y nadie ha prometido cuándo lo paga.
  final int sinFechaMenores;

  final List<DeudaDelCliente> clientes;
}

/// Una por moneda; la de pesos va primero y siempre está.
class CarteraAHoy {
  const CarteraAHoy({required this.hoy, required this.monedas});

  factory CarteraAHoy.deJson(Map<String, dynamic> json) => CarteraAHoy(
    hoy: _dia(json['today']),
    monedas: _lista(json['currencies'], CarteraDelReporte.deJson),
  );

  final DiaDeNegocio hoy;
  final List<CarteraDelReporte> monedas;
}

// ===========================================================================
// Qué se está viendo
// ===========================================================================

/// Las vistas de Reportes · Finanzas (g13-6). El nombre viene de F7, cuando sólo eran las dos de
/// cobranza; 13B agregó el Resumen, los Pagos y las Deudas, que van por periodo.
enum ReporteDeCobranza {
  resumen('resumen', 'Resumen'),
  delMes('mes', 'Cobranza del mes'),
  cartera('cartera', 'Cartera a hoy'),
  pagos('pagos', 'Pagos'),
  deudas('deudas', 'Deudas');

  const ReporteDeCobranza(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  /// Las de 13B: van por periodo y no por mes.
  bool get porPeriodo => this == resumen || this == pagos || this == deudas;

  /// Las deudas son de toda la empresa: no se filtran por cliente.
  bool get porCliente => this != deudas;
}

/// Viaja en la dirección, como en las demás pantallas de Finanzas.
class VistaDeReporte {
  const VistaDeReporte({
    required this.mes,
    this.reporte = ReporteDeCobranza.resumen,
    this.clienteId,
    this.periodo = const PeriodoPedido(),
  });

  /// **Lo que no se entienda se ignora.** Un mes que no ha empezado no tiene reporte: se
  /// enseña el de hoy.
  factory VistaDeReporte.deDireccion(Map<String, String> p, {required DiaDeNegocio hoy}) {
    final deHoy = DiaDeNegocio(hoy.anio, hoy.mes, 1);
    final pedido = mesDeLaDireccion(p['mes'], hoy: hoy) ?? deHoy;

    return VistaDeReporte(
      reporte:
          ReporteDeCobranza.values.where((r) => r.codigo == p['ver']).firstOrNull ??
          ReporteDeCobranza.resumen,
      mes: pedido.diasDesde(deHoy) > 0 ? deHoy : pedido,
      clienteId: p['cliente'],
      periodo: PeriodoPedido.deDireccion(p),
    );
  }

  final ReporteDeCobranza reporte;

  /// Su día 1. La cartera no lo usa, y se conserva para cuando se vuelva al mes.
  final DiaDeNegocio mes;

  final String? clienteId;

  /// El de las vistas de 13B; se conserva al pasar por las otras.
  final PeriodoPedido periodo;

  VistaDeReporte con({
    ReporteDeCobranza? reporte,
    DiaDeNegocio? mes,
    String? Function()? clienteId,
    PeriodoPedido? periodo,
  }) => VistaDeReporte(
    reporte: reporte ?? this.reporte,
    mes: mes ?? this.mes,
    clienteId: clienteId == null ? this.clienteId : clienteId(),
    periodo: periodo ?? this.periodo,
  );

  Map<String, String> get enDireccion => {
    'ver': reporte.codigo,
    'mes': mesEnLaDireccion(mes),
    if (clienteId case final c?) 'cliente': c,
    ...periodo.enDireccion,
  };

  @override
  bool operator ==(Object other) =>
      other is VistaDeReporte &&
      other.reporte == reporte &&
      other.mes == mes &&
      other.clienteId == clienteId &&
      other.periodo == periodo;

  @override
  int get hashCode => Object.hash(reporte, mes, clienteId, periodo);
}

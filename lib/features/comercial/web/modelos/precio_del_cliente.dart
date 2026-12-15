// C7-3 · LOS PRECIOS DE UN CLIENTE, LÍNEA POR LÍNEA: lo que cobra hoy y lo programado.
//
// Es la lectura del aumento de precios. No es una [CondicionComercial] con huecos: el servidor
// no manda aquí el horario, y un horario vacío se leería como «sin horario».

import '../../../../core/fechas/dia_de_negocio.dart';
import 'condicion_comercial.dart';

/// Una línea del cliente, con su servicio. Nunca faltan [hoy] y [programado] a la vez.
class PrecioDelCliente {
  const PrecioDelCliente({
    required this.servicioId,
    required this.codigoDelServicio,
    required this.nombreDelServicio,
    required this.lineaId,
    required this.linea,
    required this.tipo,
    required this.estatus,
    required this.puesto,
    required this.turno,
    required this.hoy,
    required this.programado,
  });

  factory PrecioDelCliente.deJson(Map<String, dynamic> json) => PrecioDelCliente(
    servicioId: json['serviceId'] as String,
    codigoDelServicio: json['serviceCode'] as String,
    nombreDelServicio: json['serviceName'] as String,
    lineaId: json['lineId'] as String,
    linea: json['lineName'] as String,
    tipo: TipoDeLinea.deCodigo(json['kind'] as String?),
    estatus: json['status'] as String,
    puesto: json['positionName'] as String?,
    turno: json['shiftModalityName'] as String?,
    hoy: _precio(json['current']),
    programado: _precio(json['scheduled']),
  );

  static PrecioDeLinea? _precio(Object? json) =>
      json == null ? null : PrecioDeLinea.deJson(json as Map<String, dynamic>);

  final String servicioId;
  final String codigoDelServicio;
  final String nombreDelServicio;
  final String lineaId;
  final String linea;
  final TipoDeLinea tipo;
  final String estatus;
  final String? puesto;
  final String? turno;

  /// Lo que cobra hoy, o nulo si todavía no empieza.
  final PrecioDeLinea? hoy;

  /// Lo que ya tiene programado, o nulo.
  final PrecioDeLinea? programado;

  /// ⚠️ Una **retirada** puede seguir cobrando hasta su último día: cuenta en el importe del
  /// cliente y por eso viene, pero no admite precios nuevos.
  bool get estaActiva => estatus == EstatusDeLinea.activa.codigo;

  /// «Guardia · 12×12 · por persona», o «Concepto · por unidad».
  String get comoSeCobra => [
    if (!tipo.esPersonal) tipo.nombre,
    if (tipo.esPersonal)
      for (final dato in [puesto, turno])
        if (dato != null) dato,
    if ((hoy ?? programado)!.modo.esPorPersona) 'por ${tipo.porQue}' else 'total mensual',
  ].join(' · ');
}

/// Lo que una condición cobra.
class PrecioDeLinea {
  const PrecioDeLinea({
    required this.inicio,
    required this.fin,
    required this.cantidad,
    required this.modo,
    required this.menores,
    required this.moneda,
    required this.iva,
    required this.version,
  });

  factory PrecioDeLinea.deJson(Map<String, dynamic> json) {
    final modo = ModoDeCotizacion.deCodigo(json['pricingMode'] as String?);

    return PrecioDeLinea(
      inicio: DiaDeNegocio.deTexto(json['startsOn'] as String?)!,
      fin: DiaDeNegocio.deTexto(json['endsOn'] as String?),
      cantidad: json['headcount'] as int,
      modo: modo,
      menores: json[modo.esPorPersona ? 'unitPriceMinor' : 'monthlyTotalMinor'] as int,
      moneda: json['currency'] as String,
      iva: TratamientoDeIva.deCodigo(json['taxTreatment'] as String?),
      version: json['version'] as int,
    );
  }

  final DiaDeNegocio inicio;

  /// El último día que cobra, **inclusivo**, o nulo si no tiene.
  final DiaDeNegocio? fin;
  final int cantidad;
  final ModoDeCotizacion modo;

  /// El precio **en la forma en que esa línea se cotizó**: por persona, por unidad o total.
  final int menores;
  final String moneda;
  final TratamientoDeIva? iva;
  final int version;

  /// Lo que se cobraría al mes con [precio] en lugar del suyo.
  int alMesCon(int precio) => modo.esPorPersona ? cantidad * precio : precio;

  int get alMes => alMesCon(menores);
}

/// Un precio nuevo tal como viaja.
class PrecioAumentado {
  const PrecioAumentado({
    required this.servicioId,
    required this.lineaId,
    required this.menores,
    required this.modo,
    required this.version,
  });

  final String servicioId;
  final String lineaId;
  final int menores;
  final ModoDeCotizacion modo;
  final int version;

  Map<String, dynamic> aJson() => {
    'serviceId': servicioId,
    'lineId': lineaId,
    // EN LA FORMA DE ESA LÍNEA, y nunca las dos: eso responde `cotizacion_contradictoria`.
    (modo.esPorPersona ? 'unitPriceMinor' : 'monthlyTotalMinor'): menores,
    'expectedVersion': version,
  };
}

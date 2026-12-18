/// **NÓMINA 8C** — pagar una nómina cerrada: sus pagos, a quién cubrió cada uno, y lo que hace
/// falta para pagar uno por uno (la cuenta completa de cada persona y de qué cuenta sale).
///
/// Decisión del dueño (18-dic-2026): al ir pagando se va marcando a quién ya se le pagó, para no
/// pagarle dos veces ni a alguien que ya no está.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/modelos/finanzas.dart';

int _entero(Object? json) => (json as num?)?.toInt() ?? 0;

DateTime? _momento(Object? json) => json is String ? DateTime.tryParse(json)?.toLocal() : null;

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  if (json is List)
    for (final x in json)
      if (x is Map<String, dynamic>) leer(x),
];

/// Cómo se pagó. Un código que la web no conoce se ve como «Otro».
enum FormaDePagoDeNomina {
  transferencia('transferencia', 'Transferencia'),
  efectivo('efectivo', 'Efectivo'),
  cheque('cheque', 'Cheque'),
  otro('otro', 'Otro');

  const FormaDePagoDeNomina(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static FormaDePagoDeNomina de(Object? json) =>
      values.firstWhere((f) => f.codigo == json, orElse: () => otro);
}

/// A quién cubrió un pago y cuánto.
class PagoAPersona {
  const PagoAPersona({
    required this.empleadoId,
    required this.numero,
    required this.nombre,
    required this.importeMenores,
    this.aCuenta,
  });

  factory PagoAPersona.deJson(Map<String, dynamic> j) => PagoAPersona(
    empleadoId: j['employeeId'] as String,
    numero: _entero(j['number']),
    nombre: j['fullName'] as String? ?? '',
    importeMenores: _entero(j['amountMinor']),
    aCuenta: j['paidTo'] as String?,
  );

  final String empleadoId;
  final int numero;
  final String nombre;
  final int importeMenores;

  /// A qué cuenta, como se veía al pagar: «BBVA •••• 3307». Nula en efectivo.
  final String? aCuenta;
}

/// Un pago de una nómina (p8d-1 y p8d-4). Sale de UNA cuenta y es UN egreso en Finanzas.
class PagoDeNomina {
  const PagoDeNomina({
    required this.id,
    required this.folio,
    required this.version,
    required this.pagadoEl,
    required this.forma,
    required this.cuentaId,
    required this.cuenta,
    required this.moneda,
    required this.importeMenores,
    required this.egresoId,
    required this.egreso,
    required this.tieneComprobante,
    required this.personas,
    this.referencia,
    this.notas,
    this.creadoEl,
    this.creadoPor,
    this.canceladoEl,
    this.canceladoPor,
    this.motivoDeCancelacion,
  });

  factory PagoDeNomina.deJson(Map<String, dynamic> j) {
    final cuenta = j['account'] as Map<String, dynamic>? ?? const {};
    final cancelado = j['cancellation'] as Map<String, dynamic>?;

    return PagoDeNomina(
      id: j['id'] as String,
      folio: j['code'] as String? ?? '',
      version: _entero(j['version']),
      pagadoEl: DiaDeNegocio.deTexto(j['paidOn'] as String)!,
      forma: FormaDePagoDeNomina.de(j['form']),
      cuentaId: cuenta['id'] as String?,
      cuenta: cuenta['name'] as String? ?? '',
      moneda: j['currency'] as String? ?? 'MXN',
      importeMenores: _entero(j['amountMinor']),
      egresoId: j['outflowId'] as String? ?? '',
      egreso: j['outflowCode'] as String? ?? '',
      tieneComprobante: j['hasReceipt'] == true,
      personas: _lista(j['people'], PagoAPersona.deJson),
      referencia: j['reference'] as String?,
      notas: j['notes'] as String?,
      creadoEl: _momento(j['createdAt']),
      creadoPor: j['createdBy'] as String?,
      canceladoEl: _momento(cancelado?['at']),
      canceladoPor: cancelado?['by'] as String?,
      motivoDeCancelacion: cancelado?['reason'] as String?,
    );
  }

  final String id;

  /// «PAGN-000012».
  final String folio;

  /// La del pago: va al corregirlo o cancelarlo.
  final int version;
  final DiaDeNegocio pagadoEl;
  final FormaDePagoDeNomina forma;
  final String? cuentaId;

  /// El nombre de la cuenta de la que salió.
  final String cuenta;
  final String moneda;
  final int importeMenores;
  final String egresoId;

  /// El folio de su egreso en Finanzas.
  final String egreso;
  final bool tieneComprobante;
  final List<PagoAPersona> personas;
  final String? referencia;
  final String? notas;
  final DateTime? creadoEl;
  final String? creadoPor;
  final DateTime? canceladoEl;
  final String? canceladoPor;
  final String? motivoDeCancelacion;

  bool get cancelado => motivoDeCancelacion != null;

  /// «Ana López» o «Ana López y 3 más».
  String get aQuien => switch (personas.length) {
    0 => '',
    1 => personas.first.nombre,
    final n => '${personas.first.nombre} y ${n - 1} más',
  };
}

/// Los pagos de una nómina: los vigentes y, aparte, los cancelados.
class PagosDeNomina {
  const PagosDeNomina({required this.vigentes, required this.cancelados});

  factory PagosDeNomina.deJson(Map<String, dynamic> j) => PagosDeNomina(
    vigentes: _lista(j['payments'], PagoDeNomina.deJson),
    cancelados: _lista(j['cancelled'], PagoDeNomina.deJson),
  );

  static const vacios = PagosDeNomina(vigentes: [], cancelados: []);

  final List<PagoDeNomina> vigentes;
  final List<PagoDeNomina> cancelados;

  /// El pago vigente más reciente de una persona: el que se deshace desde su renglón.
  PagoDeNomina? ultimoDe(String empleadoId) {
    for (final p in vigentes.reversed) {
      if (p.personas.any((x) => x.empleadoId == empleadoId)) return p;
    }
    return null;
  }
}

/// La cuenta COMPLETA de una persona, para pagarle. **Sólo con `nomina.registrar_pago`**, y cada
/// consulta queda en la auditoría.
class PersonaParaPagar {
  const PersonaParaPagar({
    required this.empleadoId,
    this.banco,
    this.cuenta,
    this.clabe,
    this.cuentaCambiadaEl,
    this.bajaEl,
  });

  factory PersonaParaPagar.deJson(Map<String, dynamic> j) => PersonaParaPagar(
    empleadoId: j['employeeId'] as String,
    banco: j['bank'] as String?,
    cuenta: j['accountNumber'] as String?,
    clabe: j['clabe'] as String?,
    cuentaCambiadaEl: _momento(j['bankChangedAt']),
    bajaEl: switch (j['leftOn']) {
      final String d => DiaDeNegocio.deTexto(d),
      _ => null,
    },
  );

  final String empleadoId;

  /// Nulo: no tiene datos bancarios, y sólo se le paga en efectivo.
  final String? banco;
  final String? cuenta;
  final String? clabe;

  /// Cuándo se cambió su cuenta por última vez.
  final DateTime? cuentaCambiadaEl;

  /// El día de su baja, si ya no está. Se avisa, pero no se bloquea.
  final DiaDeNegocio? bajaEl;

  bool get tieneBanco => banco != null;
}

/// Lo que hace falta para pagar uno por uno.
class ParaPagar {
  const ParaPagar({required this.hoy, required this.personas, required this.cuentas});

  factory ParaPagar.deJson(Map<String, dynamic> j) => ParaPagar(
    hoy: DiaDeNegocio.deTexto(j['today'] as String? ?? '') ?? DiaDeNegocio.hoy(),
    personas: {
      for (final p in _lista(j['people'], PersonaParaPagar.deJson)) p.empleadoId: p,
    },
    cuentas: _lista(j['accounts'], CuentaFinanciera.deJson),
  );

  final DiaDeNegocio hoy;
  final Map<String, PersonaParaPagar> personas;

  /// Las cuentas activas en la moneda de la nómina, con su saldo.
  final List<CuentaFinanciera> cuentas;
}

/// **Los complementos de pago** (Cobranza F6): qué pagos a facturas PPD faltan de complementar y
/// cuáles ya están. Seventra **anota** el que ya se timbró en otro lado.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'emision.dart';
import 'pago.dart';

DiaDeNegocio _dia(Object? json) => DiaDeNegocio.deTexto(json as String)!;

/// Un pago que todavía no tiene su complemento. **Lo calcula el servidor.**
class PagoPorComplementar {
  const PagoPorComplementar({
    required this.pagoId,
    required this.version,
    required this.folio,
    required this.cliente,
    required this.recibido,
    required this.forma,
    required this.moneda,
    required this.menores,
    required this.foliosDeCuentas,
    required this.sinAplicarMenores,
  });

  factory PagoPorComplementar.deJson(Map<String, dynamic> json) => PagoPorComplementar(
    pagoId: json['paymentId'] as String,
    version: json['version'] as int,
    folio: json['code'] as String,
    cliente: json['clientName'] as String,
    recibido: _dia(json['receivedOn']),
    forma: FormaDePago.deCodigo(json['form'] as String),
    moneda: json['currency'] as String,
    menores: json['amountMinor'] as int,
    foliosDeCuentas: [for (final f in json['folios'] as List) f as String],
    sinAplicarMenores: json['unappliedMinor'] as int,
  );

  /// El mismo, visto desde el pago abierto.
  factory PagoPorComplementar.dePago(Pago p) => PagoPorComplementar(
    pagoId: p.id,
    version: p.version,
    folio: p.folio,
    cliente: p.cliente,
    recibido: p.recibido,
    forma: p.forma,
    moneda: p.moneda,
    menores: p.complemento.menores,
    foliosDeCuentas: p.foliosDeCuentas,
    sinAplicarMenores: p.sinAplicarMenores,
  );

  final String pagoId;

  /// La del **pago**: con ella se registra su complemento.
  final int version;

  final String folio;
  final String cliente;
  final DiaDeNegocio recibido;
  final FormaDePago forma;
  final String moneda;

  /// Lo que aplica a facturas PPD: por eso se timbra.
  final int menores;

  final List<String> foliosDeCuentas;

  /// Con el complemento puesto ya no se puede aplicar.
  final int sinAplicarMenores;
}

class Complemento {
  const Complemento({
    required this.id,
    required this.version,
    required this.nombre,
    required this.folioFiscal,
    required this.serie,
    required this.folio,
    required this.timbrado,
    required this.importeMenores,
    required this.moneda,
    required this.observaciones,
    required this.pagoId,
    required this.folioDelPago,
    required this.recibido,
    required this.forma,
    required this.cliente,
    required this.cancelacion,
    required this.loSustituye,
    required this.faltaElNuevo,
  });

  factory Complemento.deJson(Map<String, dynamic> json) => Complemento(
    id: json['id'] as String,
    version: json['version'] as int,
    nombre: json['name'] as String,
    folioFiscal: json['uuid'] as String,
    serie: json['series'] as String?,
    folio: json['folio'] as String?,
    timbrado: _dia(json['stampedOn']),
    importeMenores: json['amountMinor'] as int,
    moneda: json['currency'] as String,
    observaciones: json['notes'] as String?,
    pagoId: json['paymentId'] as String,
    folioDelPago: json['paymentCode'] as String,
    recibido: _dia(json['receivedOn']),
    forma: FormaDePago.deCodigo(json['form'] as String),
    cliente: json['clientName'] as String,
    cancelacion: CancelacionDePago.deJson(json['cancellation']),
    loSustituye: switch (json['replacedBy']) {
      {'id': final String id, 'name': final String nombre} => (id: id, nombre: nombre),
      _ => null,
    },
    faltaElNuevo: json['needsNew'] as bool,
  );

  final String id;
  final int version;

  /// «CP-231». Sin serie ni folio, el principio del folio fiscal.
  final String nombre;

  final String folioFiscal;
  final String? serie;
  final String? folio;
  final DiaDeNegocio timbrado;
  final int importeMenores;
  final String moneda;
  final String? observaciones;

  final String pagoId;
  final String folioDelPago;

  /// Cuándo y cómo se recibió **el pago**.
  final DiaDeNegocio recibido;
  final FormaDePago forma;

  final String cliente;
  final CancelacionDePago? cancelacion;

  /// El que se registró después para el mismo pago.
  final ({String id, String nombre})? loSustituye;

  /// Se canceló y su pago sigue sin complemento.
  final bool faltaElNuevo;

  bool get cancelado => cancelacion != null;
}

typedef FacturaCubierta = ({String cuentaId, String folio, String servicios, int menores});

class DetalleDeComplemento {
  const DetalleDeComplemento({
    required this.complemento,
    required this.facturas,
    required this.archivos,
  });

  factory DetalleDeComplemento.deJson(Map<String, dynamic> json) => DetalleDeComplemento(
    complemento: Complemento.deJson(json['complement'] as Map<String, dynamic>),
    facturas: [
      for (final f in (json['invoices'] as List).cast<Map<String, dynamic>>())
        (
          cuentaId: f['receivableId'] as String,
          folio: f['folio'] as String,
          servicios: (f['services'] as List).join(' · '),
          menores: f['amountMinor'] as int,
        ),
    ],
    archivos: [
      for (final a in json['files'] as List)
        ArchivoDelDocumento.deJson(a as Map<String, dynamic>),
    ],
  );

  final Complemento complemento;

  /// Las que cubría **al registrarse**.
  final List<FacturaCubierta> facturas;

  /// También los reemplazados.
  final List<ArchivoDelDocumento> archivos;
}

/// Lo que dice el XML. **Sólo propone**: se guarda lo que la persona confirma.
class ComplementoLeido {
  const ComplementoLeido({
    required this.folioFiscal,
    required this.serie,
    required this.folio,
    required this.timbrado,
    required this.importeMenores,
    required this.avisos,
  });

  factory ComplementoLeido.deJson(Map<String, dynamic> json) => ComplementoLeido(
    folioFiscal: json['uuid'] as String,
    serie: json['series'] as String?,
    folio: json['folio'] as String?,
    timbrado: _dia(json['stampedOn']),
    importeMenores: json['amountMinor'] as int,
    avisos: [for (final a in json['warnings'] as List) a as String],
  );

  final String folioFiscal;
  final String? serie;
  final String? folio;
  final DiaDeNegocio timbrado;
  final int importeMenores;

  /// Lo que no coincide con el pago. Vacío es que corresponde.
  final List<String> avisos;
}

/// Una página de los pendientes, de los registrados o de los cancelados.
class PaginaDe<T> {
  const PaginaDe({required this.filas, required this.siguiente});

  static PaginaDe<T> deJson<T>(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) leer,
  ) => PaginaDe(
    filas: [for (final f in json['items'] as List) leer(f as Map<String, dynamic>)],
    siguiente: json['nextCursor'] as String?,
  );

  final List<T> filas;
  final String? siguiente;
}

/// Las tres listas. **Los cancelados nunca salen junto a los registrados.**
enum ListaDeComplementos {
  pendientes('pendientes', 'Pendientes'),
  registrados('registrados', 'Registrados'),
  cancelados('cancelados', 'Cancelados');

  const ListaDeComplementos(this.codigo, this.nombre);

  final String codigo;
  final String nombre;
}

/// **Qué se está viendo.** Viaja en la dirección, como en los pagos.
class VistaDeComplementos {
  const VistaDeComplementos({
    required this.mes,
    this.lista = ListaDeComplementos.pendientes,
    this.clienteId,
    this.texto,
  });

  /// **Lo que no se entienda se ignora.** Sin mes en la dirección es el de hoy.
  factory VistaDeComplementos.deDireccion(Map<String, String> p, {required DiaDeNegocio hoy}) =>
      VistaDeComplementos(
        mes: mesDeLaDireccion(p['mes'], hoy: hoy),
        lista:
            ListaDeComplementos.values.where((l) => l.codigo == p['ver']).firstOrNull ??
            ListaDeComplementos.pendientes,
        clienteId: p['cliente'],
        texto: p['buscar'],
      );

  /// El día 1 del mes en que se timbró. Nulo es «todos los meses». **Los pendientes no lo
  /// usan**: lo de meses pasados es justo lo que se olvida.
  final DiaDeNegocio? mes;

  final ListaDeComplementos lista;
  final String? clienteId;
  final String? texto;

  VistaDeComplementos con({
    DiaDeNegocio? Function()? mes,
    ListaDeComplementos? lista,
    String? Function()? clienteId,
    String? Function()? texto,
  }) => VistaDeComplementos(
    mes: mes == null ? this.mes : mes(),
    lista: lista ?? this.lista,
    clienteId: clienteId == null ? this.clienteId : clienteId(),
    texto: texto == null ? this.texto : texto(),
  );

  Map<String, String> get enDireccion => {
    'ver': lista.codigo,
    'mes': mesEnLaDireccion(mes),
    if (clienteId case final c?) 'cliente': c,
    if (texto case final t?) 'buscar': t,
  };

  @override
  bool operator ==(Object other) =>
      other is VistaDeComplementos &&
      other.mes == mes &&
      other.lista == lista &&
      other.clienteId == clienteId &&
      other.texto == texto;

  @override
  int get hashCode => Object.hash(mes, lista, clienteId, texto);
}

/// Lo que se puede corregir: el folio fiscal y el importe no.
typedef DatosCorregibles = ({
  String? serie,
  String? folio,
  DiaDeNegocio timbrado,
  String? observaciones,
});

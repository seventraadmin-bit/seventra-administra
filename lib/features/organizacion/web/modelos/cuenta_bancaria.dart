/// Una cuenta bancaria de la empresa, como sale en la lista: **sin el número completo**.
class CuentaBancaria {
  const CuentaBancaria({
    required this.id,
    required this.alias,
    required this.banco,
    required this.ultimosCuatro,
    required this.moneda,
    required this.activa,
    required this.servicios,
  });

  factory CuentaBancaria.deJson(Map<String, dynamic> json) => CuentaBancaria(
    id: json['id'] as String,
    alias: json['alias'] as String,
    banco: json['bank'] as String,
    ultimosCuatro: json['lastFour'] as String,
    moneda: json['currency'] as String,
    activa: json['status'] == 'activa',
    servicios: json['services'] as int,
  );

  final String id;
  final String alias;
  final String banco;
  final String ultimosCuatro;
  final String moneda;
  final bool activa;

  /// Cuántos servicios la usan. **Con alguno no se puede desactivar.**
  final int servicios;
}

/// La misma cuenta con su número completo. Sólo la devuelve la ruta de **una** cuenta.
class CuentaBancariaCompleta {
  const CuentaBancariaCompleta({
    required this.id,
    required this.alias,
    required this.bancoCodigo,
    required this.otroBanco,
    required this.clabe,
    required this.numero,
    required this.moneda,
    required this.activa,
  });

  factory CuentaBancariaCompleta.deJson(Map<String, dynamic> json) =>
      CuentaBancariaCompleta(
        id: json['id'] as String,
        alias: json['alias'] as String,
        bancoCodigo: json['bankCode'] as String,
        otroBanco: json['bankOtherName'] as String?,
        clabe: json['clabe'] as String?,
        numero: json['accountNumber'] as String?,
        moneda: json['currency'] as String,
        activa: json['status'] == 'activa',
      );

  final String id;
  final String alias;
  final String bancoCodigo;
  final String? otroBanco;
  final String? clabe;
  final String? numero;
  final String moneda;
  final bool activa;
}

/// Un banco del catálogo. Con [otro] se escribe el nombre a mano.
class Banco {
  const Banco({required this.codigo, required this.nombre});

  factory Banco.deJson(Map<String, dynamic> json) =>
      Banco(codigo: json['code'] as String, nombre: json['name'] as String);

  static const String otro = 'OTRO';

  final String codigo;
  final String nombre;
}

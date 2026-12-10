/// **El dinero, en un solo sitio**: cómo se lee, cómo se teclea y cómo se guarda.
///
/// ## Por qué existe este archivo
///
/// 🚫 **Estas tres funciones estaban copiadas en TRES pantallas** —el formulario de la
/// condición, el sueldo de referencia y la renovación— **con el mismo cuerpo letra por
/// letra**, y W1-C iba a traer la cuarta copia con la renovación del contrato. Tres copias
/// de una regla de dinero son tres sitios donde arreglar el día que alguien escriba
/// `1.005` o una moneda sin centavos, y **el que se olvide seguirá cobrando mal sin que
/// nada falle**.
///
/// ## La regla que las tres comparten
///
/// **El dinero se guarda en enteros menores** —centavos—, nunca en coma flotante: `15000.50`
/// se manda como `1500050`. Eso es de la arquitectura, no de la pantalla, así que la pantalla
/// sólo traduce en los dos sentidos.
library;

/// `1500050` → `$15,000.50 MXN`.
///
/// ⚠️ **Divide entre 100**, que es una suposición sobre la moneda y se dice en voz alta: vale
/// para el peso y el dólar, y **no** para una moneda sin centavos. El día que haya una, el
/// cambio es aquí y en un solo sitio.
String dineroEnPantalla(int menores, String moneda) {
  final pesos = (menores ~/ 100).toString();
  final centavos = (menores % 100).toString().padLeft(2, '0');

  final conSeparadores = StringBuffer();

  for (var i = 0; i < pesos.length; i++) {
    if (i > 0 && (pesos.length - i) % 3 == 0) conSeparadores.write(',');
    conSeparadores.write(pesos[i]);
  }

  return '\$$conSeparadores.$centavos $moneda';
}

/// `15000.50` → `1500050`. **Nulo si el texto no es una cantidad.**
///
/// 🚫 **Tres decimales NO son una cantidad en pesos**, y por eso se rechaza en vez de
/// redondear: `1.005` tecleado de prisa es un dedazo, y redondearlo callaría la pregunta de
/// cuál de los dos precios se pactó.
int? menoresDeTexto(String texto) {
  final limpio = texto.trim();
  if (limpio.isEmpty) return null;

  final partes = limpio.split('.');
  if (partes.length > 2) return null;

  final enteros = int.tryParse(partes[0].isEmpty ? '0' : partes[0]);
  if (enteros == null || enteros < 0) return null;

  if (partes.length == 1) return enteros * 100;

  final decimales = partes[1];
  if (decimales.length > 2) return null;

  final centavos = int.tryParse(decimales.padRight(2, '0'));
  if (centavos == null) return null;

  return enteros * 100 + centavos;
}

/// `1500050` → `15000.50`, y `1500000` → `15000`. **Lo que se pone en un campo editable.**
///
/// ⚠️ **Sin separadores de millar y sin el símbolo**, al contrario que [dineroEnPantalla]: es
/// lo que se teclea, y un campo que naciera con `$15,000.00` obligaría a borrar la coma para
/// poder escribir.
String textoDeMenores(int menores) {
  final centavos = menores % 100;

  return centavos == 0
      ? (menores ~/ 100).toString()
      : '${menores ~/ 100}.${centavos.toString().padLeft(2, '0')}';
}

import 'failure.dart';
import 'result.dart';

/// **LO QUE SE LEYÓ, O POR QUÉ NO SE PUDO: los tres estados en UN valor.**
///
/// ## El defecto que esto cierra ([D-103])
///
/// 🚫 **Lo encontró el dueño en la ronda en pantalla de C5, el 1-dic-2026.** Con un
/// usuario que sólo tiene `clients_services.read`, la pestaña Comercial decía
/// «**Puesto no encontrado**» y los Vínculos «**La empresa todavía no tiene sucursales**».
/// Las dos frases eran **falsas**: el puesto existe y la empresa sí tiene sucursales — lo
/// que pasa es que esas dos lecturas exigen **`organizacion.ver`** y el servidor contesta
/// **403**.
///
/// La causa estaba en una línea que se repetía por toda la web:
///
/// ```dart
/// _puestos = puestos.when(ok: (p) => p, failure: (_) => const []);
/// ```
///
/// ⚠️ **Un fallo se convertía en «no hay ninguno», y entonces la pantalla afirmaba una
/// AUSENCIA que nadie había medido.** No tumbar la pestaña por un catálogo que falla es
/// correcto; **olvidar cuál de las dos cosas pasó** es el defecto.
///
/// ## Por qué un tipo y no dos campos
///
/// Porque con `List<T>?` y un `String?` al lado, los tres estados son un **convenio** que
/// cada pantalla recuerda o no — y seis listas serían doce campos. Aquí **no se puede
/// tener los datos y el motivo a la vez**, ni olvidarse de poner el motivo: el
/// constructor obliga.
///
/// 🔑 **Y la casa ya tenía la regla escrita, sólo que a mano:** la ficha del cliente
/// documenta «*nulo es «no se pudieron leer» y vacío «no tiene ninguno», y la tarjeta los
/// dice distinto*». Esto es esa misma regla, hecha tipo.
class Leido<T> {
  const Leido.datos(List<T> filas) : _filas = filas, noSePudo = null;

  const Leido.noSePudo(String este) : _filas = null, noSePudo = este;

  final List<T>? _filas;

  /// **Por qué no se pudo leer**, ya redactado, o nulo si sí se pudo.
  final String? noSePudo;

  /// ¿Se pudo leer? Si no, [noSePudo] dice por qué.
  bool get sePudo => _filas != null;

  /// Las filas leídas. **Vacía también cuando no se pudo leer**, a propósito: quien sólo
  /// necesita recorrerlas no tiene que decidir nada, y quien tiene que DECIR algo
  /// pregunta por [sePudo] — que es justo el que no se puede ignorar sin que se note.
  List<T> get filas => _filas ?? const [];

  /// ¿Hay de dónde elegir? **Falso cuando no se pudo leer**, porque ofrecer una lista
  /// vacía que nadie pudo traer parece un producto roto.
  bool get hayDeDonde => _filas != null && _filas.isNotEmpty;
}

/// **«No se puede mostrar», y el permiso que falta cuando el servidor dijo 403.**
///
/// El idioma es **el mismo de la lista de clientes** —«No se puede mostrar»—, que es lo
/// que el dueño pidió: una sola frase para «no te lo puedo decir», y «no encontrado»
/// **reservado para cuando de verdad no existe**.
///
/// ⚠️ **Y el motivo sólo se nombra cuando se sabe:** un 403 es una falta de permiso y se
/// dice; una caída de red no lo es, y añadirle «te falta permiso» mandaría a alguien a
/// pedir un permiso que ya tiene. Es el mismo criterio que la tarjeta del supervisor, que
/// ya explica por qué no ofrece elegir.
/// **Lo que se escribe DONDE IRÍA EL DATO**, corto: el motivo largo va debajo.
///
/// Es la misma frase que la columna «Personal» de los dos listados, y por eso no se
/// escribe otra: dos maneras de decir «no te lo puedo decir» se leen como dos causas.
const noSePuedeMostrar = 'No se puede mostrar';

String porQueNoSePudo(Failure fallo, {String? permiso}) {
  final esFaltaDePermiso = fallo is ApiHttpFailure && fallo.statusCode == 403;

  if (esFaltaDePermiso && permiso != null) {
    return 'No se puede mostrar: hace falta permiso de lectura en $permiso.';
  }

  return 'No se puede mostrar: la lectura falló.';
}

/// Lo leído de un `Result`, con el motivo ya redactado si falló.
///
/// [permiso] es el módulo que nombra el mensaje cuando el fallo es un **403**; se omite
/// cuando la lectura no depende de ningún permiso que quien mira pueda no tener.
Leido<T> leido<T>(Result<List<T>> resultado, {String? permiso}) => resultado.when(
  ok: Leido<T>.datos,
  failure: (f) => Leido<T>.noSePudo(porQueNoSePudo(f, permiso: permiso)),
);

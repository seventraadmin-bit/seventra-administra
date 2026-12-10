// W1-C · LA CONDICIÓN DE LA QUE PARTE CADA LÍNEA AL RENOVAR, en UN solo sitio.
//
// 🚫 **Esto estaba dentro del expediente del servicio y se saca aquí porque ahora hay DOS
// renovaciones**: la de un servicio por su cuenta (C3) y la de un contrato, que renueva N
// servicios en una transacción (W0). La pregunta «¿de qué condición parte esta línea?» es la
// misma en las dos, y copiarla habría dejado dos respuestas que se separan el día que una
// cambie — que es exactamente lo que pasó con los escalones del aviso.

import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../modelos/condicion_comercial.dart';

/// **¿El término de este servicio YA PASÓ?** La única pregunta que decide de qué condición
/// parte cada línea, y la misma que contesta el motor al renovar.
///
/// 🔑 **Con el término pasado, ninguna condición está vigente** —murieron con él—, así que la
/// referencia es **la última** que cobró. Es el caso Sportium: el papel venció el 1-dic y en
/// enero hay que renovar partiendo de lo que se cobraba en noviembre.
///
/// **Sin término no ha pasado nada**: el servicio sigue cobrando hoy.
bool elTerminoYaPaso(DiaDeNegocio? termino, DiaDeNegocio hoy) =>
    termino != null && termino.diasDesde(hoy) < 0;

/// **¿ESTA CONDICIÓN SIGUE COBRANDO EN EL PERIODO NUEVO?** De aquí sale la separación que
/// pidió el dueño el 2-dic-2026 al contestar Q5, y que [D-109] convirtió en obligatoria.
///
/// 🔑 **LA FRONTERA ES LA MISMA QUE USA EL MOTOR, y no una parecida.** `CerrarSiHaceFalta`
/// cierra la condición vigente el día anterior al periodo nuevo **sólo si** su término es
/// nulo o **cae en el periodo nuevo o después**; una que ya terminó antes **no se toca**,
/// porque moverla la alargaría. Así que «sigue cobrando» es exactamente
/// `termino == null || termino >= arranque`, y las dos mitades —la pantalla y el motor—
/// parten las líneas por el mismo sitio.
///
/// ⚠️ **[arranque] NULO: no hay pregunta que hacer.** Un borrador puede no tener fecha de
/// inicio, y sin ella no se sabe cuándo empieza el periodo nuevo. Entonces se contesta que
/// **sí sigue**, que es lo que ya hacía la pantalla antes de existir esta regla: dar la línea
/// por «no sigue» sin saber la fecha la retiraría sin que nadie lo decidiera, que es
/// justamente el defecto de [D-109].
bool sigueCobrandoEnElPeriodoNuevo(
  CondicionComercial vigente,
  DiaDeNegocio? arranque,
) {
  if (arranque == null) return true;

  final termino = vigente.termino;

  return termino == null || termino.diasDesde(arranque) >= 0;
}

/// Una línea del servicio con la condición de la que se parte, tal como entra a renovar.
class RenglonDeRenovacion {
  const RenglonDeRenovacion({
    required this.linea,
    required this.vigente,
    required this.tieneProgramada,
  });

  final LineaComercial linea;

  /// La condición de la que se parte: **la que cobra hoy** y, cuando el servicio está
  /// terminado y se está reactivando, **la última que cobró**.
  ///
  /// ⚠️ **Nula** cuando la línea no tiene ninguna: entonces no hay precio que renovar y el
  /// renglón sólo se informa. Y por eso la pantalla dice «Cobraba» en lugar de «Hoy» al
  /// reactivar: en un servicio que paró, «hoy» no cobra nada.
  final CondicionComercial? vigente;

  /// ⚠️ Con una condición **ya programada**, esta línea **no se puede renovar**: una línea no
  /// puede tener dos precios futuros a la vez. Se dice antes de guardar en lugar de dejar que
  /// la petición se rechace.
  final bool tieneProgramada;

  bool get sePuedeRenovar => vigente != null && !tieneProgramada;
}

/// Lo que se decide para una línea al renovar. **Tres salidas y ninguna más**, decisión del
/// dueño del 14 de noviembre de 2026.
///
/// 🚫 **El `switch` que las reparte NO lleva comodín:** una salida nueva tiene que romper la
/// compilación en los dos sitios que las pintan, no caer en una rama genérica.
enum DecisionDeRenovacion {
  /// Estrena condición con **el importe que ya tenía**. 🚫 No es «no la toques».
  mismoPrecio('Mismo precio'),

  /// Estrena condición con **otro importe**.
  precioNuevo('Precio nuevo'),

  /// **Deja de cobrar al término** del periodo que se cierra, y la línea queda retirada.
  darDeBaja('Dar de baja al término');

  const DecisionDeRenovacion(this.enPantalla);

  final String enPantalla;
}

/// El precio de una línea en el periodo nuevo, o su baja.
class PrecioDeRenovacion {
  const PrecioDeRenovacion({
    required this.linea,
    required this.vigente,
    required this.precioNuevoMenores,
    required this.decision,
  });

  final LineaComercial linea;

  /// La condición que se va a cerrar al programar la siguiente. De ella sale **todo lo
  /// demás** —puesto, turno, plazas, IVA y horario—: renovar cambia el precio, no la plaza.
  final CondicionComercial vigente;

  /// El importe del periodo nuevo. **Nulo cuando la línea se da de baja**: no hay condición
  /// nueva, así que no hay precio — y un cero se leería como «gratis».
  final int? precioNuevoMenores;

  final DecisionDeRenovacion decision;

  bool get seDaDeBaja => decision == DecisionDeRenovacion.darDeBaja;

  /// ⚠️ **SE COMPARA CONTRA EL PRECIO EN SU PROPIA FORMA** (0066): una línea cotizada con un
  /// total mensual se renueva con un total, y compararlo contra el unitario —que ahí es
  /// nulo— marcaría como «cambio» cada línea que no cambió.
  bool get cambia => !seDaDeBaja && precioNuevoMenores != vigente.precioQueSeEdita;
}

/// Lee **las líneas activas de un servicio con la condición de la que parte cada una**.
///
/// 🔑 **Devuelve `Result` y no enseña nada:** quien llama decide dónde se dice el fallo —en un
/// aviso flotante, dentro de un panel o en el renglón de ese servicio—, y aquí no hay
/// `BuildContext` que pueda quedar colgado entre dos `await`.
///
/// 🚫 **Un fallo al leer el historial de UNA línea tumba la lectura entera**, y no se devuelve
/// la lista a medias: una línea que se cayera en silencio entraría como «sin cambio» y quien
/// renueve creería que no tenía precio.
///
/// ⚠️ **[ultimaComoReferencia] cambia la pregunta.** Para renovar un servicio que sigue
/// operando la referencia es la condición **vigente**; cuando el término del servicio **ya
/// pasó** —uno terminado que se reactiva, o el caso Sportium, cuyo papel venció y nadie
/// renovó— ninguna lo está, así que es **la última** que tuvo. Es la misma pregunta que
/// `LineasADecidirAsync` contesta en el motor.
Future<Result<List<RenglonDeRenovacion>>> renglonesDeRenovacion({
  required CondicionesRepositorioHttp condiciones,
  required String empresaId,
  required String servicioId,
  required bool ultimaComoReferencia,
}) async {
  // LAS LÍNEAS Y SUS CONDICIONES SE LEEN AL RENOVAR, no al abrir la pantalla: renovar es una
  // acción puntual y la mayoría de las visitas no la hacen.
  final lineas = await condiciones.lineas(
    empresaId: empresaId,
    servicioId: servicioId,
  );

  if (lineas case Err(:final failure)) return Result.failure(failure);

  final renglones = <RenglonDeRenovacion>[];

  for (final linea in (lineas as Ok<List<LineaComercial>>).value) {
    if (!linea.estaActiva) continue;

    final historial = await condiciones.historial(
      empresaId: empresaId,
      servicioId: servicioId,
      lineaId: linea.id,
    );

    if (historial case Err(:final failure)) return Result.failure(failure);

    renglones.add(
      _renglonDe(
        linea,
        (historial as Ok<List<CondicionComercial>>).value,
        ultimaComoReferencia: ultimaComoReferencia,
      ),
    );
  }

  return Result.ok(renglones);
}

/// La regla pura: de un historial, **cuál es la referencia y si estorba una programada**.
///
/// Se separa de la lectura para poder probarla sin red, que es donde vive el riesgo: el orden
/// de las condiciones y cuál cuenta como referencia.
RenglonDeRenovacion _renglonDe(
  LineaComercial linea,
  List<CondicionComercial> condiciones, {
  required bool ultimaComoReferencia,
}) {
  CondicionComercial? referencia;
  var programada = false;

  for (final c in condiciones) {
    if (c.estado == TemporalidadDeCondicion.vigente) referencia = c;
    if (c.estado == TemporalidadDeCondicion.futura) programada = true;
  }

  if (ultimaComoReferencia) {
    // LA MÁS RECIENTE POR FECHA, y no «la primera de la lista»: el orden lo promete la ruta,
    // pero depender de él haría que un cambio de orden eligiera la condición equivocada sin
    // que nada fallara.
    for (final c in condiciones) {
      if (c.inicio == null) continue;

      if (referencia?.inicio == null ||
          c.inicio!.enTexto.compareTo(referencia!.inicio!.enTexto) > 0) {
        referencia = c;
      }
    }
  }

  return RenglonDeRenovacion(
    linea: linea,
    vigente: referencia,
    tieneProgramada: programada,
  );
}

/// La misma regla, expuesta para la prueba. 🚫 **No para la pantalla**: quien pinta usa
/// [renglonesDeRenovacion], que es el camino con la lectura dentro.
RenglonDeRenovacion renglonDeRenovacionDeUnHistorial(
  LineaComercial linea,
  List<CondicionComercial> condiciones, {
  required bool ultimaComoReferencia,
}) => _renglonDe(linea, condiciones, ultimaComoReferencia: ultimaComoReferencia);

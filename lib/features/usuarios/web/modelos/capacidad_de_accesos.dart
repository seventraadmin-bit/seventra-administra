/// Cuántos accesos del plan se usan, tal como lo devuelve
/// `GET /companies/{id}/access-capacity`.
///
/// **LA CIFRA ES DE TODA LA ORGANIZATION, NO DE ESTA EMPRESA**, y es lo que la hace
/// útil: la bolsa del plan se reparte entre todas las empresas del cliente. Por eso la
/// pantalla la enseña con esas palabras —«en todas tus empresas»— y **separada** del
/// número de personas de la lista. Juntarlas haría creer que los accesos libres son
/// para esta empresa, cuando quizá ya no queda ninguno.
///
/// **NO TRAE EL PLAN NI SU PRECIO**, a propósito: el servidor publica aquí sólo la
/// línea de accesos. Un Maestro administra un equipo, no el contrato.
class CapacidadDeAccesos {
  const CapacidadDeAccesos({
    required this.delPlan,
    required this.adicionales,
    required this.total,
    required this.usados,
    required this.libres,
  });

  factory CapacidadDeAccesos.deJson(Map<String, dynamic> json) =>
      CapacidadDeAccesos(
        delPlan: (json['included'] as num).toInt(),
        adicionales: (json['extra'] as num).toInt(),
        total: (json['total'] as num).toInt(),
        usados: (json['usage'] as num).toInt(),
        libres: (json['remaining'] as num).toInt(),
      );

  /// Los que trae el plan contratado.
  final int delPlan;

  /// Los comprados aparte. **Hoy siempre 0**: el adicional de accesos existe en el
  /// catálogo pero no tiene versión vendible, porque no se le inventó precio. Se lee
  /// de todas formas en vez de darlo por cero, para que el día que se venda la
  /// pantalla ya lo diga.
  final int adicionales;

  /// `delPlan + adicionales`. **Lo calcula el servidor**, y aquí no se recalcula:
  /// dos cuentas del mismo número son dos sitios donde pueden discrepar.
  final int total;

  /// Los que se usan ahora, con la **regla del dueño** ya aplicada —el dueño de la
  /// organización cuenta 1 en total, los demás 1 por empresa—.
  final int usados;

  /// `total - usados`, del servidor. Puede ser 0.
  final int libres;

  // =========================================================================
  // LA BARRA: una sola regla, con cuatro salidas
  // =========================================================================
  //
  // 🚫 **LOS UMBRALES VAN POR LOS QUE QUEDAN, NO POR UN PORCENTAJE**, y es decisión del
  // dueño del 30-nov-2026 sobre su propio ejemplo —«al llegar a 4 de 5 y a 5 de 5»—.
  // Escrito como 80 % y 100 %, un plan de **50** pondría el ámbar con **diez libres**
  // —ninguna urgencia— y uno de **5** no lo pondría hasta el cuarto. Lo que decide es **a
  // cuánta gente más se le puede dar acceso**, y eso no es una proporción.
  //
  // ⚠️ **Y la decisión vive aquí y no en el widget**, por lo mismo que la cobertura de un
  // servicio: son cuatro salidas de **una** regla, y repartidas en un `if` de la pantalla
  // el día que entre una quinta habría que acordarse de ese sitio.

  /// **Qué fracción del plan se usa, de 0 a 100**, o **nulo cuando no hay barra que
  /// pintar**.
  ///
  /// 🚫 **NULO CON `total == 0`, y no un cero.** No hay nada que llenar, y `usados / 0`
  /// es `NaN`: una barra con `NaN` no se queda vacía, se pinta **rota**. El texto sí
  /// sale —«0 de 0»—, porque eso sí es cierto.
  ///
  /// ⚠️ **Y un 0 % SÍ pinta barra**, que es distinto: «no usas ninguno de tus cinco» es
  /// una afirmación verdadera y útil. Lo que no pinta nada es **no saberlo**, y eso lo
  /// decide la pantalla, que es la que sabe si la lectura falló.
  double? get porcentajeUsado =>
      total <= 0 ? null : (usados / total) * 100;

  /// **Queda exactamente uno.** El aviso ámbar.
  bool get casiLleno => libres == 1;

  /// **No queda ninguno.** El aviso rojo.
  ///
  /// ⚠️ **Avisa y no bloquea:** quien decide si cabe otro acceso es el servidor, que
  /// responde con su código. La pantalla no esconde el botón por un número.
  bool get lleno => libres <= 0;

  /// Lo que se lee **junto a la barra**.
  ///
  /// La cola sólo aparece cuando hay algo que decir: con cuatro libres de quince, «queda
  /// 4» no añade nada a «11 de 15» y sería ruido en una línea que se mira de paso.
  String get enPantalla {
    final base = '$usados de $total accesos de tu plan, en todas tus empresas';
    final origen = origenDelTotal;
    final conOrigen = origen == null ? base : '$base ($origen)';

    if (lleno) return '$conOrigen · no queda ninguno';
    if (casiLleno) return '$conOrigen · queda 1';

    return conOrigen;
  }

  /// ¿De dónde sale el total? Sólo tiene sentido enseñarlo si hay adicionales.
  ///
  /// Sin adicionales, «15 del plan + 0 adicionales» es ruido; con ellos, explica un
  /// número que de otro modo no se entiende de dónde viene.
  String? get origenDelTotal => adicionales == 0
      ? null
      : '$delPlan del plan + $adicionales ${adicionales == 1 ? "adicional" : "adicionales"}';
}

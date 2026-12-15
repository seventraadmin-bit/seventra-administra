import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';

/// **«3 personas», «1 persona», «Sin personal asignado»**, o nulo cuando no se puede decir.
///
/// ## Por qué la redacción vive en UN solo sitio
///
/// Porque este texto sale en **cuatro pantallas** —el listado de clientes, la ficha del
/// cliente, el listado de servicios y la ficha de un servicio— y el número lo calcula el
/// motor con **una sola definición** justamente para que ninguna pueda decir otra cifra de
/// la misma gente. Si la redacción se copiara, dos pantallas dirían la misma cifra con
/// palabras distintas, y «3 personas» frente a «3 asignados» se leen como dos cosas.
///
/// 🚫 **CERO SE DICE CON PALABRAS Y NULO NO SE DICE:** «0 personas» es un número que se lee
/// como un dato dudoso, y **nulo no es cero** —es «no te lo puedo decir»—, así que quien
/// recibe nulo no pinta nada en una fila estrecha y lo explica **una vez** en el indicador
/// de la cabecera, no una vez por renglón.
String? personalAsignadoEnPantalla(int? personas) {
  if (personas == null) return null;
  if (personas == 0) return 'Sin personal asignado';

  return '$personas ${personas == 1 ? 'persona' : 'personas'}';
}

/// Un cliente, tal como lo devuelve `GET /companies/{id}/clients/{cid}`.
///
/// ## El cliente es la MARCA, no la razón social
///
/// «Sportium» es el cliente; su razón social y su RFC viven en sus **entidades
/// fiscales**, y puede tener varias —Sportium factura distinto por club—. Es la regla
/// del dominio que más se confunde al llegar desde el escritorio, y la frontera
/// congelada la dice en una línea: **`Client != FiscalEntity`**.
///
/// Modelo plano y propio de la web, igual que `Area` y `Sucursal`: el dominio del
/// escritorio habla tipos generados por Drift y aquí no hay Drift.
class Cliente {
  const Cliente({
    required this.id,
    required this.codigo,
    required this.nombreComercial,
    required this.estatus,
    required this.inicioDeLaRelacion,
    required this.observaciones,
    required this.creadoEn,
    required this.actualizadoEn,
  });

  factory Cliente.deJson(Map<String, dynamic> json) => Cliente(
    id: json['id'] as String,
    codigo: json['code'] as String,
    nombreComercial: json['commercialName'] as String,
    estatus: json['status'] as String,
    inicioDeLaRelacion: DiaDeNegocio.deTexto(json['startedOn'] as String?),
    observaciones: json['notes'] as String?,
    creadoEn: DateTime.parse(json['createdAt'] as String),
    actualizadoEn: DateTime.parse(json['updatedAt'] as String),
  );

  final String id;

  /// `CLI-000004`. **Lo asigna el servidor y es inmutable**: no viaja en ningún cuerpo
  /// de petición, porque dejar que el cliente lo eligiera convertiría la referencia
  /// humana en algo que dos capturas pueden duplicar.
  final String codigo;

  final String nombreComercial;

  /// El código del servidor: `active`, `suspended` o `terminated`.
  ///
  /// ⚠️ **SE GUARDA EL CÓDIGO CRUDO Y NO UN `enum`**, y es deliberado. Con un `enum`,
  /// un valor que esta build no conozca —porque el servidor sea más nuevo— sería una
  /// excepción al leer la lista entera, o peor, un `_ => activo` que enseñaría como
  /// activo a un cliente que no lo está. Lo que hay es [estado], que devuelve nulo si no
  /// lo reconoce, y entonces la pantalla enseña el código tal cual: menos bonito que una
  /// insignia, y nunca falso.
  final String estatus;

  /// Desde cuándo es cliente. **No es la fecha de captura**, y el servidor la exige
  /// precisamente por eso: rellenarla sola convertiría una laguna en un hecho falso que
  /// después nadie distingue del real.
  ///
  /// Nula sólo si el servidor mandara algo que no es una fecha; no es un estado del
  /// dominio.
  final DiaDeNegocio? inicioDeLaRelacion;

  final String? observaciones;

  /// Cuándo se **capturó la fila**, que es otra cosa que [inicioDeLaRelacion].
  ///
  /// ⚠️ **D-58 · LAS DOS EXISTEN Y NO SE SUSTITUYEN.** Un cliente que opera desde 2019 y
  /// se capturó en 2026 tiene las dos fechas, y son distintas: una dice cuándo empezó el
  /// negocio y la otra cuándo entró al sistema. Usar una por la otra falsea la antigüedad
  /// de la relación o la historia de la captura, según en qué dirección se confundan.
  final DateTime creadoEn;

  final DateTime actualizadoEn;

  /// El estatus reconocido, o **nulo** si llegó uno que esta build no conoce.
  EstatusDeCliente? get estado => EstatusDeCliente.deCodigo(estatus);
}

/// Una fila del listado: el cliente **y lo que se enseña a su lado**.
///
/// ## Por qué es un tipo aparte de [Cliente] y no el mismo con campos nulos
///
/// Porque es lo que el servidor decidió, y por una razón que vale igual aquí: el cliente
/// que devuelve una ficha **no trae estos conteos**, y publicarlos en nulo haría que la
/// pantalla no pudiera distinguir «cero servicios» de «esta respuesta no los trae».
/// **Ausencia nunca es cero.**
class ClienteEnLista {
  const ClienteEnLista({
    required this.cliente,
    required this.ubicacion,
    required this.serviciosActivos,
    required this.serviciosSuspendidos,
    required this.personalAsignado,
    required this.logotipoFileId,
  });

  factory ClienteEnLista.deJson(Map<String, dynamic> json) => ClienteEnLista(
    cliente: Cliente.deJson(json),
    ubicacion: json['location'] as String?,
    serviciosActivos: json['activeServices'] as int,
    serviciosSuspendidos: json['suspendedServices'] as int,
    // ⚠️ NULO Y AUSENTE SE LEEN IGUAL, Y LAS DOS COSAS SON LA MISMA AFIRMACIÓN: «esta
    // respuesta no dice cuánta gente hay». Nulo llega sin el permiso de Personal;
    // ausente, de una respuesta anterior a la cobertura. Las dos se pintan vacías.
    //
    // 🚫 **Lo que NO se hace es `?? 0`**, que diría «este cliente no tiene a nadie» —una
    // afirmación falsa— en los dos casos. **Ausencia nunca es cero.**
    personalAsignado: json['assignedStaff'] as int?,
    // SE LEE `logoFileId` Y NO `hasLogo`, aunque el servidor manda los dos: el
    // identificador contesta las dos preguntas —si hay y cuál— y dos fuentes para lo
    // mismo pueden discrepar. `hasLogo` se queda para quien lea el JSON a mano.
    logotipoFileId: json['logoFileId'] as String?,
  );

  final Cliente cliente;

  /// «Municipio, Estado» del domicilio de referencia, **ya compuesta por el servidor**,
  /// o nula.
  ///
  /// Nula significa **«sin domicilio de referencia»**, y cómo se dice eso en pantalla
  /// —«No registrada»— es del idioma de la interfaz, no del contrato.
  final String? ubicacion;

  /// Cuántos servicios **activos**. Es la columna «Servicios» del escritorio, que
  /// tampoco cuenta los suspendidos ni los terminados.
  final int serviciosActivos;

  /// Cuántos suspendidos. Hoy no se pinta en una columna propia —el escritorio no la
  /// tiene— y llega porque el servidor lo manda; la ficha sí lo usa.
  final int serviciosSuspendidos;

  /// **Cuántas personas distintas trabajan hoy en los servicios de este cliente**, o nulo
  /// ([D-92], fila 3 de la tabla de paridad de C5).
  ///
  /// «Hoy» es **el día del negocio**, no el del navegador, y por eso el número llega hecho.
  ///
  /// 🚫 **NULO NO ES CERO, y la diferencia se enseña:** «no tiene a nadie» y «no te lo puedo
  /// decir» son dos afirmaciones distintas, y la segunda es la que corresponde a quien no
  /// tiene el permiso de Personal. Quien lo pinte **tiene que distinguirlas**.
  final int? personalAsignado;

  /// **Qué logotipo tiene puesto este cliente**, o nulo si no tiene (CP-20).
  ///
  /// No es una URL y no hace falta que lo sea: la ruta se construye del `id` del cliente,
  /// y de todas formas **`Image.network` no sirve** —el token no viaja en un `<img>` y la
  /// ruta responde `Content-Disposition: attachment`—, así que los bytes se piden con el
  /// cliente autenticado y se pintan con `Image.memory`.
  ///
  /// ⚠️ **Es la IDENTIDAD DE LA VERSIÓN, y por eso es la clave de la caché.** El contenido
  /// de un archivo es inmutable y reemplazar el logotipo estrena archivo, así que este
  /// valor **cambia** y la imagen vieja no se queda pegada — que es la trampa que costó
  /// una entrega en E1.
  final String? logotipoFileId;

  /// Si hay logotipo vigente. **Se deriva**: dos campos para lo mismo pueden discrepar.
  bool get tieneLogotipo => logotipoFileId != null;

  /// «3 personas», o nulo cuando no se puede decir. **La misma redacción que el servicio.**
  String? get personalEnPantalla => personalAsignadoEnPantalla(personalAsignado);
}

/// Una página del listado de clientes.
///
/// [cursorSiguiente] nulo significa **que no hay más**, y es distinto de una cadena vacía:
/// nulo es «ya está todo» y vacío sería un cursor que el servidor no emitió nunca.
///
/// **No trae el total a propósito**, porque el servidor no lo manda: contar costaría otra
/// consulta sobre el mismo predicado para un número que la pantalla no necesita, y el que
/// devolviera ya sería viejo al pintarse.
class PaginaDeClientes {
  const PaginaDeClientes({required this.clientes, required this.cursorSiguiente});

  factory PaginaDeClientes.deJson(Map<String, dynamic> json) => PaginaDeClientes(
    clientes: [
      for (final fila in json['items'] as List)
        ClienteEnLista.deJson(fila as Map<String, dynamic>),
    ],
    cursorSiguiente: json['nextCursor'] as String?,
  );

  final List<ClienteEnLista> clientes;
  final String? cursorSiguiente;

  bool get hayMas => cursorSiguiente != null;
}

/// Los indicadores de la ficha de un cliente.
///
/// **Personal asignado YA ESTÁ**, con C5 ([D-92]): son los **tres** indicadores del
/// escritorio —servicios activos · personal asignado · importe mensual—. Sigue valiendo lo
/// que decía este texto cuando el campo no existía: **ausencia nunca es cero**, así que
/// cuando el número no llega el indicador **no dice cero**, dice que no lo puede decir.
class IndicadoresDeCliente {
  const IndicadoresDeCliente({
    required this.serviciosActivos,
    required this.serviciosSuspendidos,
    required this.personalAsignado,
    required this.importeMensual,
    required this.porCerrar,
  });

  factory IndicadoresDeCliente.deJson(Map<String, dynamic> json) =>
      IndicadoresDeCliente(
        serviciosActivos: json['activeServices'] as int,
        serviciosSuspendidos: json['suspendedServices'] as int,
        // Nulo y ausente, la misma afirmación y el mismo vacío en pantalla. Ver
        // [ClienteEnLista.personalAsignado].
        personalAsignado: json['assignedStaff'] as int?,
        importeMensual: [
          for (final m in json['monthlyAmount'] as List)
            Monto.deJson(m as Map<String, dynamic>),
        ],
        // ⚠️ AUSENTE SE LEE COMO LISTA VACÍA Y NO REVIENTA, igual que en el servicio: es
        // lo que hace al campo aditivo en las dos direcciones.
        porCerrar: [
          for (final m in (json['closingAmount'] as List?) ?? const [])
            MontoPorCerrar.deJson(m as Map<String, dynamic>),
        ],
      );

  final int serviciosActivos;
  final int serviciosSuspendidos;

  /// **Cuántas personas distintas trabajan hoy en los servicios de este cliente**, o nulo.
  ///
  /// Es el **mismo número** que el de la fila del listado y la **suma** de los de sus
  /// servicios, y no por casualidad: el servidor lo calcula con una sola definición, para
  /// que dos pantallas no puedan decir dos cifras de la misma gente.
  ///
  /// 🚫 **Nulo no es cero.** Ver [ClienteEnLista.personalAsignado].
  final int? personalAsignado;

  /// El importe mensual contratado, **una línea por moneda**.
  ///
  /// ⚠️ **ES UNA LISTA Y NO UN NÚMERO**, y lo decidió el servidor: hoy siempre será una
  /// en MXN, y el día que un cliente tenga condiciones en dos monedas el indicador **no
  /// sumará pesos con dólares**. **Vacía no es cero**: significa que no hay condiciones
  /// vigentes, y la pantalla lo dice con palabras y no con un `$0.00`.
  ///
  /// 🚫 **Cuenta SÓLO líneas activas**, igual que el del servicio. Lo que una línea dada de
  /// baja todavía cobra sale aparte, en [porCerrar].
  final List<Monto> importeMensual;

  /// Lo que **deja de cobrarse** en los servicios de este cliente, y hasta cuándo.
  ///
  /// 🚫 **Decisión del dueño del 24-nov-2026, y es una cifra de dinero:** sin ella el importe
  /// del cliente bajaba **el mismo día de la baja** —ese día todavía se factura— mientras el
  /// encabezado del servicio lo decía. **La misma pregunta no puede tener dos respuestas según
  /// la pantalla.**
  final List<MontoPorCerrar> porCerrar;

  /// Lo que la segunda cifra del encabezado dice, o nulo cuando no hay nada por cerrar.
  ///
  /// La redacción vive aquí, y es **la misma** que la del servicio: dos frases distintas para
  /// el mismo dinero se leerían como dos cosas distintas.
  String? get porCerrarEnPantalla => porCerrar.isEmpty
      ? null
      : porCerrar.map((m) => m.enPantalla).join(' · ');
}

/// Un importe **en unidades menores**, con su moneda. Nunca un decimal.
///
/// Es la regla del motor —«dinero en enteros menores»— y vale igual aquí: un `double`
/// que viaja y se vuelve a sumar acumula error, y un importe que se lee de dos maneras
/// deja de ser un importe.
class Monto {
  const Monto({
    required this.moneda,
    required this.menores,
    this.conIvaMenores,
    this.diarioMenores,
    this.diarioConIvaMenores,
  });

  /// ⚠️ **LOS TRES CAMPOS NUEVOS SE LEEN CON OMISIÓN** (14-dic-2026): contra un servidor
  /// anterior llegan ausentes, y la pantalla enseña sólo la cifra sin IVA en lugar de nada.
  factory Monto.deJson(Map<String, dynamic> json) => Monto(
    moneda: json['currency'] as String,
    menores: json['totalMinor'] as int,
    conIvaMenores: json['withVatMinor'] as int?,
    diarioMenores: json['dailyMinor'] as int?,
    diarioConIvaMenores: json['dailyWithVatMinor'] as int?,
  );

  /// `MXN`. El contrato la exige con tres letras mayúsculas.
  final String moneda;

  /// El total **sin IVA**, en centavos. Desde el 14-dic-2026 es sin IVA de verdad: a lo
  /// que se pactó con IVA incluido el servidor se lo quita antes de sumar.
  final int menores;

  /// El mismo dinero **con IVA**, o nulo si el servidor no lo trae.
  final int? conIvaMenores;

  /// **Por día**: el mes entre 30 (regla 5 de cobranza), sin y con IVA.
  final int? diarioMenores;
  final int? diarioConIvaMenores;

  /// ¿Trae las cuatro cifras de la tabla?
  bool get tieneDesglose =>
      conIvaMenores != null &&
      diarioMenores != null &&
      diarioConIvaMenores != null;

  /// `$15,862.07`, y con la moneda detrás sólo si no es MXN: la tabla del importe va en
  /// pesos y repetir «MXN» en cada celda sólo estorba.
  String cifra(int centavos) {
    final texto = Monto(moneda: moneda, menores: centavos).enPantalla;

    return moneda == 'MXN' ? texto.substring(0, texto.length - 4) : texto;
  }

  /// Para la pantalla: `$12,345.00 MXN`.
  ///
  /// ⚠️ **SE DIVIDE ENTRE 100 Y ESO ES UNA SUPOSICIÓN DICHA EN VOZ ALTA.** No todas las
  /// monedas tienen dos decimales —el yen no tiene ninguno—, así que el día que aparezca
  /// una que no sea MXN o USD, el divisor tiene que salir de la moneda y no de aquí. Hoy
  /// el catálogo del servidor sólo admite monedas de dos decimales, y decirlo es mejor
  /// que un `/ 100` suelto que nadie sabrá de dónde vino.
  String get enPantalla {
    // EL SIGNO SE SACA ANTES: con un negativo, partir en pesos y centavos por separado
    // deja un «-12.-50» o un centavo positivo según cómo defina el lenguaje el resto, y
    // Dart no lo define como se espera.
    final absoluto = menores.abs();
    final signo = menores < 0 ? '-' : '';
    final centavos = (absoluto % 100).toString().padLeft(2, '0');

    return '$signo\$${_conComas(absoluto ~/ 100)}.$centavos $moneda';
  }

  /// `1234567` → `1,234,567`. En grupos de tres **desde la derecha**.
  static String _conComas(int n) {
    final digitos = n.toString();
    final grupos = <String>[];

    for (var fin = digitos.length; fin > 0; fin -= 3) {
      grupos.insert(0, digitos.substring(fin - 3 < 0 ? 0 : fin - 3, fin));
    }

    return grupos.join(',');
  }
}

/// Un importe que **deja de cobrarse**, con la fecha hasta la que se cobra.
///
/// ## Por qué la fecha viaja pegada al importe
///
/// Porque sin ella la cifra no sirve: «por cerrar: $9,000.00» no dice si eso se deja de
/// cobrar el mes que viene o el año que viene, y es justo lo que alguien quiere saber al
/// verla.
///
/// 🚫 **Y HAY UN MONTO POR FECHA, no uno por moneda** (dueño, 25-nov-2026): el servidor
/// agrupa por `(moneda, ends_on)`, así que [hasta] es **la fecha exacta** en que ese importe
/// deja de cobrarse. Antes mandaba `max(ends_on)` y la pantalla decía «$49,000 hasta el
/// 5/dic» cuando $19,000 de ese total se iban el 25/nov.
///
/// ⚠️ **VIVE AQUÍ, JUNTO A [Monto], Y NO EN EL MODELO DEL SERVICIO** (24-nov-2026): la
/// enseñan **los dos** encabezados —el del servicio y el del cliente—, y un tipo de dinero
/// que vive dentro de uno de los dos obliga al otro a importarlo del revés.
class MontoPorCerrar {
  const MontoPorCerrar({required this.monto, required this.hasta});

  factory MontoPorCerrar.deJson(Map<String, dynamic> json) => MontoPorCerrar(
    monto: Monto.deJson(json),
    hasta: DiaDeNegocio.deTexto(json['hasta'] as String?),
  );

  final Monto monto;

  /// El último día en que todavía se cobra. **Inclusivo.** Nulo sólo si el servidor manda
  /// algo que no se puede leer como fecha, y entonces la cifra se enseña sin ella en lugar
  /// de no enseñarse.
  final DiaDeNegocio? hasta;

  /// `$9,000.00 MXN (hasta el 14/dic/2026)`.
  String get enPantalla => hasta == null
      ? monto.enPantalla
      : '${monto.enPantalla} (hasta el ${fechaDeNegocioCorta(hasta!)})';
}

/// Los **tres** estatus de un cliente en la nube, con su código y su nombre.
///
/// ## Por qué tres y no los cinco del escritorio — DECISIÓN DEL DUEÑO
///
/// El escritorio tiene cinco: Prospecto, Activo, Suspendido, Terminado y Descartado, y
/// **todo cliente nace Prospecto**. Aquí el alta nace **activo** y la pantalla no habla
/// de prospectos, porque la arquitectura congelada separa **`Client` de `Prospect`**
/// —son dos cosas, no dos estados de una— y el Prospect llega en **5D.10F** con el CRM,
/// antes de que Administra salga a producción (CP-15).
///
/// No es un olvido ni una simplificación: añadir «Prospecto» y «Descartado» al `CHECK`
/// del cliente dejaría **dos sitios donde vive un prospecto**, y la importación del
/// escritorio tendría que decidir fila por fila a cuál de los dos va. Con tres, hay una
/// sola respuesta: un prospecto es un Prospect.
enum EstatusDeCliente {
  activo('active', 'Activo'),
  suspendido('suspended', 'Suspendido'),
  terminado('terminated', 'Terminado');

  const EstatusDeCliente(this.codigo, this.nombre);

  /// El código del servidor. Es el que viaja; el nombre es para la pantalla.
  final String codigo;

  final String nombre;

  /// El estatus de un código, o **nulo** si no es ninguno de los tres.
  ///
  /// Nulo y no una excepción: ver el comentario de [Cliente.estatus].
  static EstatusDeCliente? deCodigo(String codigo) {
    for (final e in values) {
      if (e.codigo == codigo) return e;
    }

    return null;
  }

  /// ¿Es una relación **terminada**?
  ///
  /// Es la frontera del chip «Vigentes / Finalizados» del escritorio, donde
  /// «Finalizados» eran Terminado **o Descartado**. Sin Descartado es un solo estatus, y
  /// por eso la pregunta vive aquí y no como una lista escrita en la pantalla: el día que
  /// haya otro estatus final, se añade en un sitio.
  bool get esFinalizada => this == terminado;
}

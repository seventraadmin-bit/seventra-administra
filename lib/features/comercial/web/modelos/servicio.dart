import '../../../../core/fechas/dia_de_negocio.dart';
// `MontoPorCerrar` VIVE CON `Monto`, en `cliente.dart`: los dos indicadores —el del
// servicio y el del cliente— enseñan la misma cifra, así que el tipo no puede vivir
// dentro del modelo de uno de los dos.
// Y `personalAsignadoEnPantalla` vive allá por la MISMA razón: la fila de un cliente y la
// de un servicio dicen la misma cifra, así que su redacción no puede vivir dentro de uno.
import 'cliente.dart'
    show Monto, MontoPorCerrar, personalAsignadoEnPantalla;

/// Un servicio, tal como lo devuelve `GET /companies/{id}/services/{sid}`.
///
/// ## Qué es un Servicio, y qué NO es
///
/// Es **un contrato de servicio prestado a un cliente** —vigilancia en un club—, con su
/// folio `SRV`, su cliente **fijo para siempre** y su domicilio **operativo**: el lugar
/// donde se presta. Un cliente con cuatro sedes tiene **cuatro servicios**.
///
/// ⚠️ **No se confunde con dos cosas que se parecen.** `Service` **no es** `Quote`: el
/// embudo comercial —cotizar— llega en 5D.10F, y por eso aquí no hay estatus «Cotizado».
/// Y el `Service` del plano de la empresa **no es** el servicio profesional del catálogo
/// de la plataforma, que es otra tabla y otro apartado.
///
/// Modelo plano y propio de la web, igual que [Cliente]: aquí no hay Drift.
class Servicio {
  const Servicio({
    required this.id,
    required this.clienteId,
    required this.codigo,
    required this.nombre,
    required this.tipoId,
    required this.estatus,
    required this.condicionTemporal,
    required this.inicio,
    required this.termino,
    required this.observaciones,
    required this.supervisorEmpleadoId,
    required this.sucursalAdministrativaId,
    required this.contactoResponsableId,
    required this.entidadFiscalId,
    required this.creadoEn,
    required this.actualizadoEn,
  });

  factory Servicio.deJson(Map<String, dynamic> json) => Servicio(
    id: json['id'] as String,
    clienteId: json['clientId'] as String,
    codigo: json['code'] as String,
    nombre: json['name'] as String,
    tipoId: json['serviceTypeId'] as String,
    estatus: json['status'] as String,
    condicionTemporal: json['temporalCondition'] as String,
    inicio: DiaDeNegocio.deTexto(json['startedOn'] as String?),
    termino: DiaDeNegocio.deTexto(json['endedOn'] as String?),
    observaciones: json['notes'] as String?,
    supervisorEmpleadoId: json['supervisorEmployeeId'] as String?,
    sucursalAdministrativaId: json['administrativeBranchId'] as String?,
    contactoResponsableId: json['responsibleContactId'] as String?,
    entidadFiscalId: json['fiscalEntityId'] as String?,
    creadoEn: DateTime.parse(json['createdAt'] as String),
    actualizadoEn: DateTime.parse(json['updatedAt'] as String),
  );

  final String id;

  /// El cliente al que se le presta. **Inmutable**: no viaja en ningún `PATCH`, y el
  /// servidor no ofrece ruta para cambiarlo. Un servicio que cambiara de cliente
  /// reescribiría a quién se le cobró.
  final String clienteId;

  /// `SRV-000001`. Lo asigna el servidor y es inmutable.
  final String codigo;

  final String nombre;
  final String tipoId;

  /// El código del servidor: `active`, `suspended` o `terminated`.
  ///
  /// ⚠️ **SE GUARDA EL CÓDIGO CRUDO Y NO UN `enum`**, por la misma razón que en
  /// [Cliente.estatus]: un valor que esta build no conozca sería una excepción al leer la
  /// lista, o peor, un `_ => activo` que enseñaría como activo lo que no lo está. Lo que
  /// hay es [estado], que devuelve nulo si no lo reconoce.
  final String estatus;

  /// `upcoming`, `inforce` o `expired`, **derivado por el servidor** de las fechas
  /// contra el día de negocio de hoy.
  ///
  /// ⚠️ **`inforce` SIN GUION BAJO**, y no es un descuido del servidor: sale de
  /// `ToString().ToLowerInvariant()` sobre su enumeración. **Se queda así** —decisión del
  /// dueño del 9-nov-2026— y es **la pantalla la que traduce**: cambiar el contrato por
  /// estética no lo vale, y una forma distinta en cada sitio sería peor que una fea.
  ///
  /// **No se deriva aquí**, aunque las dos fechas estén a mano: el único que sabe qué día
  /// es hoy **para el negocio** es el servidor. El navegador tiene otro reloj y otra zona,
  /// y «hoy» calculado en el cliente se equivocaría seis horas al día.
  final String condicionTemporal;

  /// Desde cuándo opera. La exige el servidor en el alta.
  final DiaDeNegocio? inicio;

  /// Último día de vigencia, **inclusivo**, o nulo si no tiene término programado.
  final DiaDeNegocio? termino;

  final String? observaciones;

  /// El empleado que **responde** por el servicio, o nulo.
  ///
  /// 🚫 **NO es personal asignado al servicio.** El supervisor lleva **zona**; quién
  /// trabaja aquí es la cobertura operativa, que llega en C5 y es otra cosa. El nombre y
  /// si sigue activo se piden por su ruta propia: ver [SupervisorDelServicio].
  final String? supervisorEmpleadoId;

  /// La sucursal **propia** que administra este servicio. **No es dónde se presta** —eso
  /// es el servicio mismo—: `Branch` es destino administrativo y `Service` el operativo.
  final String? sucursalAdministrativaId;

  /// El contacto **del cliente** que responde por este servicio.
  final String? contactoResponsableId;

  /// A quién se le factura. Nulo mientras no se asigne.
  final String? entidadFiscalId;

  /// Cuándo se **capturó la fila**. No se confunde con [inicio], que es cuándo empezó a
  /// operar: la primera puede ser de hoy y la segunda de hace tres años.
  final DateTime creadoEn;

  final DateTime actualizadoEn;

  /// El estatus reconocido, o **nulo** si llegó uno que esta build no conoce.
  EstatusDeServicio? get estado => EstatusDeServicio.deCodigo(estatus);

  /// La condición temporal reconocida, o nulo si llegó una desconocida.
  CondicionTemporal? get condicion =>
      CondicionTemporal.deCodigo(condicionTemporal);
}

/// Una fila del listado: el servicio **y lo que se enseña a su lado**.
///
/// ## Por qué es un tipo aparte de [Servicio]
///
/// Porque es lo que el servidor decidió, y la razón vale igual aquí: la ficha **no trae**
/// el nombre del cliente ni la ubicación, y publicarlos en nulo haría que la pantalla no
/// pudiera distinguir «no hay» de «esta respuesta no lo trae». Y al revés: la ficha trae
/// observaciones, vínculos y marcas de tiempo que el listado **no publica**, para que
/// nadie pinte en una fila un dato que no pidió.
class ServicioEnLista {
  const ServicioEnLista({
    required this.id,
    required this.clienteId,
    required this.codigo,
    required this.nombre,
    required this.tipoId,
    required this.estatus,
    required this.condicionTemporal,
    required this.inicio,
    required this.termino,
    required this.clienteNombreComercial,
    required this.clienteLogotipoFileId,
    required this.ubicacion,
    required this.personalAsignado,
  });

  factory ServicioEnLista.deJson(Map<String, dynamic> json) => ServicioEnLista(
    id: json['id'] as String,
    clienteId: json['clientId'] as String,
    codigo: json['code'] as String,
    nombre: json['name'] as String,
    tipoId: json['serviceTypeId'] as String,
    estatus: json['status'] as String,
    condicionTemporal: json['temporalCondition'] as String,
    inicio: DiaDeNegocio.deTexto(json['startedOn'] as String?),
    termino: DiaDeNegocio.deTexto(json['endedOn'] as String?),
    clienteNombreComercial: json['clientCommercialName'] as String,
    // SE LEE EL IDENTIFICADOR Y NO `clientHasLogo`, aunque el servidor manda los dos: el
    // id contesta las dos preguntas —si hay y cuál— y dos fuentes para lo mismo pueden
    // discrepar.
    clienteLogotipoFileId: json['clientLogoFileId'] as String?,
    ubicacion: json['location'] as String?,
    // ⚠️ NULO Y AUSENTE, LA MISMA AFIRMACIÓN: «esta fila no dice cuánta gente hay». Nulo
    // llega sin el permiso de Personal; ausente, de una respuesta anterior a la cobertura.
    //
    // 🚫 **Nunca `?? 0`**: un cero ahí diría «este servicio no tiene a nadie», y con un
    // servicio que sí tiene gente eso es mentira. **Ausencia nunca es cero.**
    personalAsignado: json['assignedStaff'] as int?,
  );

  final String id;
  final String clienteId;
  final String codigo;
  final String nombre;
  final String tipoId;
  final String estatus;
  final String condicionTemporal;
  final DiaDeNegocio? inicio;
  final DiaDeNegocio? termino;

  /// El nombre del cliente, **ya en la fila**: el listado del escritorio lo enseña debajo
  /// del nombre del servicio, y pedirlo por fila sería una petición por fila.
  final String clienteNombreComercial;

  /// **Qué logotipo tiene puesto SU CLIENTE**, o nulo.
  ///
  /// ⚠️ Es la **identidad de la versión**, así que es la clave de la caché: reemplazar el
  /// logotipo estrena archivo y el valor cambia, de modo que la imagen vieja no se queda
  /// pegada. Y como es del **cliente**, dos servicios del mismo cliente comparten clave y
  /// la caché pide los bytes **una vez**.
  final String? clienteLogotipoFileId;

  /// «Municipio, Estado» del domicilio **operativo del servicio**, ya compuesta por el
  /// servidor, o nula.
  ///
  /// ⚠️ **Desde la 0059 no debería ser nula nunca**, porque ningún servicio existe sin
  /// domicilio operativo. La pantalla conserva su «Ubicación no registrada» como **red**,
  /// no como estado esperado.
  final String? ubicacion;

  /// **Cuántas personas distintas trabajan hoy en este servicio**, o nulo. Es el «**N
  /// personas**» de cada fila del escritorio ([D-92]).
  ///
  /// «Hoy» es **el día del negocio**, así que el número llega hecho: una fila que lo
  /// derivara del reloj del navegador diría otra cosa a partir de las 18:00.
  ///
  /// 🚫 **Nulo no es cero**, y la fila tiene que distinguirlo: sin el permiso de Personal
  /// no se enseña un número, se enseña que no se puede enseñar.
  final int? personalAsignado;

  bool get clienteTieneLogotipo => clienteLogotipoFileId != null;

  /// «3 personas», o nulo cuando no se puede decir. **La misma redacción que el cliente.**
  String? get personalEnPantalla => personalAsignadoEnPantalla(personalAsignado);

  EstatusDeServicio? get estado => EstatusDeServicio.deCodigo(estatus);

  CondicionTemporal? get condicion =>
      CondicionTemporal.deCodigo(condicionTemporal);
}

/// Una página del listado de servicios.
///
/// [cursorSiguiente] nulo significa **que no hay más**. No trae el total, por lo mismo que
/// la de clientes: contarlo costaría otra consulta para un número que la pantalla no
/// necesita y que ya sería viejo al pintarse.
class PaginaDeServicios {
  const PaginaDeServicios({
    required this.servicios,
    required this.cursorSiguiente,
  });

  factory PaginaDeServicios.deJson(Map<String, dynamic> json) =>
      PaginaDeServicios(
        servicios: [
          for (final fila in json['items'] as List)
            ServicioEnLista.deJson(fila as Map<String, dynamic>),
        ],
        cursorSiguiente: json['nextCursor'] as String?,
      );

  final List<ServicioEnLista> servicios;
  final String? cursorSiguiente;

  bool get hayMas => cursorSiguiente != null;
}

/// Los indicadores de la ficha de un servicio.
///
/// **El personal asignado y las plazas contratadas YA ESTÁN**, con C5 ([D-92] y el primer
/// tercio de [D-82]). Sigue valiendo lo que este texto decía cuando no existían:
/// **ausencia nunca es cero**, así que cuando el conteo no llega el indicador **no dice
/// cero**.
class IndicadoresDeServicio {
  const IndicadoresDeServicio({
    required this.importeMensual,
    required this.porCerrar,
    required this.antiguedadEnMeses,
    required this.personalAsignado,
    required this.plazasContratadas,
    required this.turnos,
    required this.ivaMixto,
    required this.condicionesProgramadas,
    required this.proximaProgramada,
  });

  factory IndicadoresDeServicio.deJson(Map<String, dynamic> json) =>
      IndicadoresDeServicio(
        importeMensual: [
          for (final m in json['monthlyAmount'] as List)
            Monto.deJson(m as Map<String, dynamic>),
        ],
        // ⚠️ AUSENTE SE LEE COMO LISTA VACÍA Y NO REVIENTA, que es lo que hace a este
        // campo aditivo: una build de la web más nueva que el servidor enseña el
        // encabezado completo sin la segunda cifra, en lugar de no enseñar nada.
        porCerrar: [
          for (final m in (json['closingAmount'] as List?) ?? const [])
            MontoPorCerrar.deJson(m as Map<String, dynamic>),
        ],
        antiguedadEnMeses: json['seniorityMonths'] as int,
        // Nulo sin el permiso de Personal, ausente de una respuesta anterior a la
        // cobertura, y las dos cosas la misma afirmación. 🚫 **Nunca `?? 0`.**
        personalAsignado: json['assignedStaff'] as int?,
        // ⚠️ **NULO AQUÍ SÓLO PUEDE SER «ESTA RESPUESTA NO LO TRAE»**, y es la única razón
        // por la que es anulable: el campo **no depende de ningún permiso** —las plazas son
        // dato comercial— así que el servidor siempre lo manda, y manda un número, nunca
        // nulo. Leerlo como `?? 0` haría que una respuesta vieja dijera «cero plazas
        // contratadas», que es una afirmación falsa sobre un servicio que tiene tres.
        plazasContratadas: json['contractedStaff'] as int?,
        // 🚫 **NULO Y VACÍA NO SON LO MISMO, y es la decisión del dueño del 30-nov-2026:**
        // nulo es «no te lo puedo decir» —sin el permiso de Personal— y `[]` es «nadie tiene
        // turno registrado». Leer una ausencia como `[]` haría que quien no tiene el permiso
        // leyera que NADIE tiene turno, que es falso.
        turnos: (json['shiftModalities'] as List?)
            ?.map((t) => t as String)
            .toList(growable: false),
        // ⚠️ **ANULABLES Y NO `?? false` / `?? 0`**, por lo mismo que las plazas: los tres
        // campos **no dependen de ningún permiso** —son dato comercial—, así que el servidor
        // siempre los manda. Un nulo sólo puede ser «esta respuesta no los trae», y
        // convertirlo en «no mezcla IVA» o «no hay nada programado» sería afirmar algo que
        // nadie dijo. Que lleguen lo vigila `contrato_con_el_servidor_test.dart`.
        ivaMixto: json['mixedTaxTreatment'] as bool?,
        condicionesProgramadas: json['scheduledTerms'] as int?,
        // ⚠️ **UN DÍA DE NEGOCIO Y NO UN `DateTime`**, igual que el inicio y el término de
        // una condición: lo que llega es un día —año, mes y día—, y convertirlo a `DateTime`
        // le pondría una medianoche local que después alguien podría llevar a otro reloj.
        proximaProgramada: DiaDeNegocio.deTexto(json['nextScheduledOn'] as String?),
      );

  /// El importe mensual contratado, **una línea por moneda**. **Vacía no es cero**:
  /// significa que no hay condiciones vigentes.
  ///
  /// 🚫 **Cuenta SÓLO líneas activas** (19-nov-2026). Lo que una línea dada de baja todavía
  /// cobra sale aparte, en [porCerrar]: mezclarlas hacía que el encabezado no se moviera al
  /// dar de baja una línea, que es lo que el dueño midió en su prueba en pantalla.
  final List<Monto> importeMensual;

  /// Lo que **deja de cobrarse**, y hasta cuándo: las líneas ya **no activas** cuya condición
  /// tiene último día de cobro, una línea por moneda.
  ///
  /// 🚫 **Una retirada SIN fecha de término no entra aquí**: sumarla diría que desaparece en
  /// una fecha que no existe. Son las de antes de la decisión del 19-nov-2026, y desde el
  /// 24-nov ninguna ruta puede crear otra.
  final List<MontoPorCerrar> porCerrar;

  /// Lo que la segunda cifra del encabezado dice, o nulo cuando no hay nada por cerrar.
  ///
  /// La redacción vive aquí y no en la pantalla porque es la misma en los dos sitios donde
  /// aparece, y porque **la fecha es parte de la cifra**: «$9,000.00 MXN» sin el «hasta el»
  /// no dice nada que alguien pueda usar.
  String? get porCerrarEnPantalla => porCerrar.isEmpty
      ? null
      : porCerrar.map((m) => m.enPantalla).join(' · ');

  /// Meses **cumplidos** desde el inicio. En un servicio terminado **deja de crecer**: se
  /// mide hasta su término, porque es cuánto duró.
  ///
  /// El número lo da el servidor, que es el único que sabe qué día es hoy para el negocio.
  final int antiguedadEnMeses;

  /// **La X del par: cuántas personas distintas trabajan hoy en este servicio**, o nulo
  /// ([D-92]).
  ///
  /// Cuenta a quien tiene asignación **efectiva** vigente hoy **al servicio**, con línea
  /// comercial o sin ella — porque la línea de una asignación es **opcional**, y contar por
  /// línea esconderría a quien no la tiene.
  ///
  /// 🚫 **Nulo no es cero.** Sin el permiso de Personal el indicador sale **vacío con su
  /// explicación**, nunca en cero.
  final int? personalAsignado;

  /// **La Y del par: cuántas plazas están contratadas hoy**, o nulo si esta respuesta no lo
  /// trae ([D-82], primer tercio — los «elementos comerciales vigentes» del escritorio).
  ///
  /// Es la suma de las plazas de la condición vigente **hoy** de cada línea de tipo
  /// **personal**, **activa o retirada** — una línea retirada que todavía cobra sigue
  /// teniendo plazas contratadas hoy.
  ///
  /// ## 🚫 LA PANTALLA NO SUMA SU PROPIA Y — regla del dueño, 29-nov-2026
  ///
  /// **Este número se lee y se pinta. No se calcula aquí**, aunque se podría: la pantalla
  /// recibe el historial completo de condiciones de cada línea y **el escritorio lo suma
  /// así**. Dos cálculos de lo mismo divergen el día que uno cambie, y **el que diverge en
  /// el navegador no sale en ninguna prueba del servidor** — que es exactamente el «dos
  /// sitios sumando lo mismo» contra el que [D-82] avisa en su propio texto.
  ///
  /// ⚠️ **Es dato COMERCIAL, no de Personal**, así que **se ve sin el permiso de Personal**.
  /// Lo que desaparece sin ese permiso es la X, y entonces **el par no se arma**: ver
  /// [coberturaEnPantalla].
  final int? plazasContratadas;

  /// **Cómo se enseña el par en la cabecera**, o nulo cuando no hay nada que decir.
  ///
  /// ## 🚫 LA ETIQUETA CAMBIA CON LO QUE SE PUEDE DECIR, y es decisión del dueño
  ///
  /// | Lo que llega | Qué se lee |
  /// |---|---|
  /// | las dos cifras | **«Personal asignado: 3 de 3»** |
  /// | sólo las plazas —sin el permiso de Personal— | **«Plazas contratadas: 3»** |
  /// | sólo la gente | **«Personal asignado: 3 personas»** |
  ///
  /// 🚫 **NUNCA «— de 3»**: un guion donde va un número se lee como un cero o como una
  /// pantalla rota, cuando lo que pasa es que **quien mira no tiene permiso para saberlo**.
  /// Sin la X **el par no se arma**, y la cifra comercial se enseña sola **con su nombre
  /// completo**, que sí dice qué es — «Plazas contratadas» no se confunde con gente.
  ///
  /// ⚠️ **Y la decisión vive AQUÍ y no en la pantalla**, porque los tres casos son una sola
  /// regla: repartidos en un `if` de la cabecera, el día que entre un cuarto caso habría
  /// que acordarse de este sitio.
  ({String etiqueta, String valor, String nota})? get coberturaEnPantalla {
    final asignadas = personalAsignado;
    final plazas = plazasContratadas;

    // SIN LA X NO HAY NADA QUE COMPARAR: la cifra comercial se enseña sola y con su
    // nombre completo. Va primero porque es una falta de PERMISO, no un estado del
    // servicio, y decide por encima de todo lo demás.
    if (asignadas == null) {
      if (plazas == null) return null;

      return (
        etiqueta: 'Plazas contratadas',
        valor: '$plazas',
        nota: 'Hace falta el permiso de Personal para ver a la gente.',
      );
    }

    // 🚫 **EL PAR SÓLO SE ARMA CON PLAZAS CONTRATADAS** —decisión del dueño del
    // 2-dic-2026, sobre su propia captura de la ronda ([D-104])—.
    //
    // La ficha de «Vencido con gente» decía «**2 de 0 · Hay más gente asignada que plazas
    // contratadas**», y las dos mitades estaban mal: «2 de 0» **no compara nada** —no hay
    // de qué sobrar— y la nota señalaba como problema que sobrara gente cuando **el
    // problema es que el servicio venció**. Con Y en cero lo único cierto es **cuánta
    // gente hay**.
    //
    // ⚠️ **Y la regla es «Y > 0», no «está vencido»**, a propósito: el servicio **«No
    // cobra»** —activo, vigente y sin ninguna condición que cobre— tiene también cero
    // plazas, y habría dicho «2 de 0» igual de mal. Una regla por el dato cubre los dos
    // estados; una por cada estado se olvida del tercero.
    //
    // 🔑 **El recuadro NO desaparece**, ni siquiera con cero y cero: el encabezado es
    // **igual en todos los servicios**, y un mosaico que a veces está y a veces no obliga
    // a leer la cabecera entera para saber qué falta. Con nadie asignado dice **«Sin
    // personal asignado»**, que es lo mismo que dice la lista de servicios.
    if (plazas == null || plazas == 0) {
      return (
        etiqueta: 'Personal asignado',
        valor: personalAsignadoEnPantalla(asignadas)!,
        nota: 'Personas con asignación vigente hoy.',
      );
    }

    return (
      etiqueta: 'Personal asignado',
      valor: '$asignadas de $plazas',
      // LA NOTA ES NEUTRA SIEMPRE. El aviso de cupo rebasado se mudó a la caja ámbar
      // ([D-104]): un mensaje que significa dinero o riesgo operativo no puede vivir en
      // una línea de texto apagado bajo una cifra.
      nota: 'De las plazas contratadas hoy.',
    );
  }

  /// **Los turnos distintos de quien trabaja hoy**, o nulo cuando no se puede decir (C5,
  /// fila 2 de la tabla de paridad: «Cobertura/turnos»).
  ///
  /// Salen del **mismo predicado** que [personalAsignado] —asignación efectiva vigente hoy en
  /// este servicio—, así que lo que se cuenta y lo que se nombra son la misma gente.
  ///
  /// ## 🚫 NULO Y VACÍA SON DOS RESPUESTAS, y la pantalla las dice distinto
  ///
  /// | Lo que llega | Qué se lee |
  /// |---|---|
  /// | **nulo** —sin el permiso de Personal— | **nada**: la cifra no sale |
  /// | **vacía** | «**Sin turno registrado**» |
  /// | con nombres | los nombres, sin repetir |
  ///
  /// ⚠️ **Y «Sin turno registrado» es verdad en los DOS casos que la dejan vacía:** que no
  /// haya nadie, y que nadie tenga turno puesto —el turno de una asignación es **opcional**—.
  /// Por eso la frase no dice «Sin personal», que sólo sería verdad en uno.
  final List<String>? turnos;

  /// Lo que la cifra de turnos enseña, o nulo cuando no hay nada que decir.
  String? get turnosEnPantalla {
    final lista = turnos;

    if (lista == null) return null;
    if (lista.isEmpty) return 'Sin turno registrado';

    return lista.join(' · ');
  }

  /// Si el **importe mensual mezcla tratamientos de IVA**, o nulo si esta respuesta no lo
  /// trae ([D-82], segundo tercio).
  ///
  /// 🚫 **Lo decide el SERVIDOR y la pantalla no lo deriva**, aunque recibe las condiciones:
  /// derivarlo aquí costaba **una petición por línea** al abrir cada ficha —las condiciones
  /// se leen por una ruta por línea— y obligaba a comparar fechas **contra el reloj del
  /// navegador**, que de las 18:00 a las 23:59 de la Ciudad de México ya está en el día
  /// siguiente. Decisión del dueño, 30-nov-2026.
  final bool? ivaMixto;

  /// Lo que se dice **junto al importe**, o nulo.
  ///
  /// **Con el desglose** (servidor del 14-dic-2026 en adelante) es la nota de la tabla que
  /// aprobó el dueño: al IVA incluido ya se le quitó antes de sumar, así que la cifra sin
  /// IVA ES un subtotal y no hay nada que avisar.
  ///
  /// ⚠️ **Sin el desglose** —un servidor anterior— la suma todavía mezcla, y el aviso del
  /// IVA mixto sigue **pegado a la cifra**: es lo que separa una cifra **comercial** de una
  /// **financiera**, y un aviso en otra parte de la pantalla no acompaña al número.
  String? get notaDelImporteMensual {
    if (importeMensual.isNotEmpty &&
        importeMensual.every((m) => m.tieneDesglose)) {
      return 'Lo que este servicio cobra hoy. El día es el mes entre 30.';
    }

    return ivaMixto == true
        ? 'El IVA se calcula por línea: este importe no es un subtotal.'
        : null;
  }

  /// **Cuántas condiciones empiezan después de hoy**, en cualquier línea, o nulo si esta
  /// respuesta no lo trae ([D-82], tercer tercio).
  final int? condicionesProgramadas;

  /// **Cuándo empieza la próxima**, o nulo si no hay ninguna.
  ///
  /// 🚫 **La comparación con «hoy» la hizo el servidor**, con el día del negocio. Aquí sólo
  /// se escribe la fecha.
  final DiaDeNegocio? proximaProgramada;

  /// Si hay **más gente trabajando que plazas contratadas**.
  ///
  /// ⚠️ **Avisa y no bloquea**, y eso es lo que el escritorio hace: nadie sale de su puesto
  /// por un número. Imponer el cupo es [D-97], en M1, que es la etapa donde se asigna.
  ///
  /// Falso cuando falta cualquiera de los dos: **no se marca lo que no se pudo comparar.**
  ///
  /// 🚫 **Y falso también con CERO plazas** ([D-104], 2-dic-2026): sin plazas contratadas
  /// no hay cupo que rebasar. Un servicio **vencido** y uno que **no cobra nada** tienen
  /// los dos cero, y de los dos ya habla su propio aviso; decir además «sobra gente»
  /// pondría **dos cajas ámbar, una de ellas falsa** — que es exactamente lo que el dueño
  /// vio en la ronda.
  bool get cupoRebasado {
    final asignadas = personalAsignado;
    final plazas = plazasContratadas;

    return asignadas != null && plazas != null && plazas > 0 && asignadas > plazas;
  }

  /// Si **faltan plazas por cubrir**: hay menos gente trabajando que plazas contratadas.
  ///
  /// La misma regla que [cupoRebasado], en la otra dirección — **y la misma cautela**:
  /// nulo en cualquiera de los dos no se marca, y con cero plazas no hay nada que cubrir.
  bool get faltanPlazas {
    final asignadas = personalAsignado;
    final plazas = plazasContratadas;

    return asignadas != null && plazas != null && plazas > 0 && asignadas < plazas;
  }

  /// «Menos de 1 mes», «7 meses», «2 años, 3 meses».
  ///
  /// La redacción es **de la pantalla** y por eso vive aquí y no en el servidor: el
  /// contrato manda el número.
  String get antiguedadEnPantalla {
    if (antiguedadEnMeses < 1) return 'Menos de 1 mes';
    if (antiguedadEnMeses < 12) {
      return '$antiguedadEnMeses ${antiguedadEnMeses == 1 ? 'mes' : 'meses'}';
    }

    final anios = antiguedadEnMeses ~/ 12;
    final meses = antiguedadEnMeses % 12;
    final enAnios = '$anios ${anios == 1 ? 'año' : 'años'}';

    if (meses == 0) return enAnios;

    return '$enAnios, $meses ${meses == 1 ? 'mes' : 'meses'}';
  }
}

/// El supervisor responsable de un servicio, como lo devuelve su ruta propia.
///
/// ## Por qué una ruta propia y no un campo de la ficha
///
/// Porque la ficha ya sabe **si hay uno** —[Servicio.supervisorEmpleadoId]—, así que el
/// nombre se pide **sólo cuando lo hay**, y ninguna mutación del servicio paga una
/// consulta más para devolver un dato que no cambió.
///
/// ⚠️ **[estaActivo] sostiene la insignia «Baja».** Un supervisor que deja de estar activo
/// **no se desvincula solo** —decisión del dueño—, así que la pantalla tiene que poder
/// decir que esa persona ya no está y ofrecer cambiarlo.
class SupervisorDelServicio {
  const SupervisorDelServicio({
    required this.empleadoId,
    required this.numeroDeEmpleado,
    required this.nombreCompleto,
    required this.estaActivo,
  });

  factory SupervisorDelServicio.deJson(Map<String, dynamic> json) =>
      SupervisorDelServicio(
        empleadoId: json['employeeId'] as String,
        numeroDeEmpleado: json['employeeNumber'] as int,
        nombreCompleto: json['fullName'] as String,
        estaActivo: json['isActive'] as bool,
      );

  final String empleadoId;
  final int numeroDeEmpleado;
  final String nombreCompleto;

  /// Si **sigue** activo. Se deriva en el servidor de un periodo laboral abierto.
  final bool estaActivo;
}

/// Un tipo de servicio del catálogo de la empresa: `INTRAMUROS`, `RONDIN`.
///
/// ⚠️ **Es Company-owned y NACE VACÍO**: una empresa nueva no tiene tipos hasta que
/// alguien los crea, así que el alta tiene que poder decir eso en lugar de enseñar un
/// selector vacío sin explicación.
class TipoDeServicio {
  const TipoDeServicio({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.estatus,
  });

  factory TipoDeServicio.deJson(Map<String, dynamic> json) => TipoDeServicio(
    id: json['id'] as String,
    codigo: json['code'] as String,
    nombre: json['name'] as String,
    estatus: json['status'] as String,
  );

  final String id;
  final String codigo;
  final String nombre;

  /// `activa` o `inactiva`. Un tipo **retirado** no se puede elegir para un servicio
  /// nuevo, pero **sí** sirve para filtrar el listado: los servicios que lo usan siguen
  /// ahí. Son dos preguntas distintas.
  final String estatus;

  bool get estaActivo => estatus == 'activa';
}

/// Cuáles de [despues] no estaban en [antes]. Es la resta que evita un mensaje falso.
///
/// La ruta de recomendados es **idempotente** y devuelve el **catálogo resultante**, no lo
/// que creó: al segundo clic devuelve los cuatro otra vez, así que contar su longitud diría
/// «Se agregaron 4» cuando no se creó ninguno. La base queda bien; el mensaje mentiría.
///
/// La cuenta exacta sale de restar, y eso la pantalla ya lo sabe sin pedir nada.
///
/// **Se compara por código y no por id** porque el código es la identidad con la que el
/// servidor se salta los que ya existen.
List<TipoDeServicio> tiposDeServicioNuevos({
  required List<TipoDeServicio> antes,
  required List<TipoDeServicio> despues,
}) {
  final yaEstaban = {for (final t in antes) t.codigo};

  return [
    for (final t in despues)
      if (!yaEstaban.contains(t.codigo)) t,
  ];
}

/// Los **tres** estatus de un servicio, con su código y su nombre.
///
/// ## Por qué tres y no los cuatro del escritorio
///
/// El escritorio tiene **Cotizado**, Activo, Suspendido y Terminado, y todo servicio nace
/// Cotizado. Aquí nace **activo** y no hay «Cotizado», porque la arquitectura congelada
/// separa **`Service` de `Quote`**: cotizar es del embudo comercial y llega en 5D.10F.
/// La consecuencia visible es que el filtro de estatus tiene **tres** valores.
enum EstatusDeServicio {
  activo('active', 'Activo'),
  suspendido('suspended', 'Suspendido'),
  terminado('terminated', 'Terminado');

  const EstatusDeServicio(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstatusDeServicio? deCodigo(String codigo) {
    for (final e in values) {
      if (e.codigo == codigo) return e;
    }

    return null;
  }

  /// ¿Es un servicio **terminado**? Es la frontera del chip «Vigentes / Finalizados», y
  /// vive aquí para que el día que haya otro estatus final se añada en un solo sitio.
  bool get esFinalizado => this == terminado;
}

/// La condición **temporal** de un servicio, derivada por el servidor de sus fechas.
///
/// ⚠️ **No se persiste y no se deriva en la pantalla.** Es un eje distinto del estatus: un
/// servicio puede estar **activo y vencido** sólo si alguien rompió un invariante, y por
/// eso el servidor tiene tres reglas que lo impiden. Aquí sólo se traduce.
enum CondicionTemporal {
  /// Su primer día todavía no llega.
  proxima('upcoming', 'Próximo'),

  /// Opera hoy.
  vigente('inforce', 'Vigente'),

  /// Su término ya pasó.
  vencida('expired', 'Vencido');

  const CondicionTemporal(this.codigo, this.nombre);

  /// ⚠️ `inforce` **sin guion bajo**: es el código que manda el servidor, y **se queda
  /// así** por decisión del dueño. Esta enumeración es justamente el único sitio donde la
  /// traducción vive, así que la fealdad del cable no sale de aquí.
  final String codigo;

  final String nombre;

  static CondicionTemporal? deCodigo(String codigo) {
    for (final c in values) {
      if (c.codigo == codigo) return c;
    }

    return null;
  }
}

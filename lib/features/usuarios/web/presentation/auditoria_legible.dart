import 'dart:convert';

import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../modelos/evento_de_auditoria.dart';

/// **La auditoría dicha en español, para alguien que no programa.**
///
/// El servidor guarda los hechos con la precisión que hace falta para una traza:
/// códigos de entidad y de acción, y el antes y el después como JSON. Eso es lo
/// correcto para la base —sobrevive a cualquier cambio de interfaz— y es **ilegible**
/// para la persona que administra una empresa.
///
/// Aquí vive toda la traducción, y **nada más**: esta clase no pide datos, no pinta y
/// no decide permisos. Por eso se puede probar entera sin tocar un widget, que es lo
/// que hacen sus pruebas.
///
/// ## Las cuatro reglas que la gobiernan
///
///  1. **NUNCA SE MUESTRA JSON.** Ni como respaldo, ni «para depurar», ni cuando algo
///     no se entiende. Si un detalle no se puede interpretar, se dice con palabras;
///     volcar la llave cruda convierte la pantalla en una consola.
///  2. **Lo que cambió, y sólo eso.** Cuando hay antes y después, se comparan y se
///     listan los campos distintos. Repetir los diez que siguen iguales esconde el
///     único que se movió.
///  3. **Los campos técnicos no se muestran.** Identificadores, huellas y marcas
///     internas no le dicen nada a nadie y empujan fuera de la pantalla lo que sí.
///  4. **Un campo sin etiqueta conocida se dice legible, nunca con su clave.** Y hay
///     una prueba en el backend que falla si una entidad auditada escribe una clave
///     que aquí no está traducida: el hueco se descubre al añadirla, no en producción.
class AuditoriaLegible {
  const AuditoriaLegible({
    required this.nombrePorIdentidad,
    required this.nombrePorPermiso,
    this.nombrePorModulo = const {},
  });

  /// Nombres de personas por identidad, de quienes tienen acceso HOY.
  ///
  /// Quien ya no lo tiene no está aquí, y entonces se nombra por su identidad
  /// abreviada. **Nunca se oculta la fila**: una auditoría que esconde lo que no sabe
  /// nombrar deja de servir justo para lo que existe.
  final Map<String, String> nombrePorIdentidad;

  /// Nombres de permisos por código, del catálogo del servidor. Permite decir
  /// «Concedió el permiso Ver personal» en lugar de «Concedió · un permiso».
  final Map<String, String> nombrePorPermiso;

  /// Nombres de módulos por código, **del mismo catálogo**.
  ///
  /// ## Por qué llega de fuera y ya no de un mapa de este repositorio
  ///
  /// La web tenía sus propias siete etiquetas, porque el catálogo del servidor no
  /// mandaba un nombre. **Ya habían derivado**: decía «Compras e inventario» y
  /// «Clientes y servicios» donde `app.platform_module` dice «Compras e Inventario»
  /// y «Clientes y Servicios». Una etiqueta que difiere **no falla, sólo miente un
  /// poco**, y nadie lo nota — que es la peor forma de equivocarse.
  ///
  /// Y esto **no es** el nombre del apartado. El panel de permisos agrupa por
  /// apartado del menú —«Comercial», «Finanzas»— y ahí un módulo y su apartado
  /// deliberadamente no coinciden: la auditoría tiene que decir «activó el módulo
  /// Nómina», no «Personal», porque lo segundo es falso.
  ///
  /// Vacío por omisión: un código sin nombre se muestra humanizado, nunca se oculta.
  final Map<String, String> nombrePorModulo;

  // =========================================================================
  // El título de la fila
  // =========================================================================

  /// La frase que se lee de un barrido: **qué se hizo y sobre qué objeto, nombrado**.
  ///
  /// «Creó el área Monitoreo», no «Creó · un área». El nombre sale del propio registro
  /// —el `after` de un alta lo trae—, así que no hace falta ir a buscarlo.
  String titulo(EventoDeAuditoria e) {
    final antes = _mapa(e.antes);
    final despues = _mapa(e.despues);

    final nombre = _nombreDelObjeto(e, antes, despues);

    // LOS CASOS CON FRASE PROPIA VAN PRIMERO, porque «Concedió el permiso de acceso
    // Ver sueldo» es correcto y suena a traducción automática.
    final propia = _fraseEspecifica(e, antes, despues, nombre);
    if (propia != null) return propia;

    final verbo = _verbo(e, antes, despues);
    final objeto = _ObjetoDeAuditoria.de(e.tipoDeEntidad);

    // SIN NOMBRE SE DICE «un/una», que es la verdad: el registro no lo trae.
    if (nombre == null) return '$verbo ${objeto.indeterminado}';

    return '${_contraer(verbo, objeto.determinado)} $nombre';
  }

  /// **«de» + «el …» = «del …», y «a» + «el …» = «al …».**
  ///
  /// ⚠️ **ESTE DEFECTO LLEVABA MESES ESCRITO Y NO SE PODÍA VER.** El verbo de
  /// `status_changed` es «Cambió el estado **de**» y el objeto determinado es «**el**
  /// portal», así que la frase salía «Cambió el estado **de el** portal aaaaa». No se veía
  /// porque **ningún** evento de cambio de estado traía nombre: todos caían en el camino del
  /// indeterminado —«de un portal»—, que sí lee bien. Apareció el 26-nov-2026, cuando el
  /// servidor empezó a guardar el nombre para que la bitácora dijera **de cuál**.
  ///
  /// 🔑 **Y por eso vive aquí y no en el verbo:** quitarle el «de» a «Cambió el estado de»
  /// rompería el camino del indeterminado, que es el de las filas viejas —append-only— y
  /// seguirá saliendo siempre. Las dos formas tienen que convivir.
  ///
  /// ⚠️ **LAS DOS CONTRACCIONES DEL ESPAÑOL, no sólo la que se vio** —lo pidió el dueño el
  /// 26-nov-2026—: hoy ningún verbo del catálogo acaba en «a», pero **el catálogo crece**, y
  /// «Dio acceso a» o «Asignó a» son verbos perfectamente esperables. El día que entre uno,
  /// lo que tiene que pasar es que se lea bien, no que alguien vea «a el contrato» en
  /// pantalla y haya que arreglarlo otra vez. `_contraccionesSeEscribenBien` lo vigila.
  ///
  /// ⚠️ **Y EL OBJETO PUEDE TRAER SU PROPIA PREPOSICIÓN.** Tres la traen —«al cliente», «al
  /// empleado», «a la persona»— y **no es un descuido**: existe para los verbos que la piden,
  /// donde «Dio de baja **al** empleado Juan» se lee bien y «Dio de baja **el** empleado» no.
  /// Pero con un verbo que ya acaba en preposición salían **dos seguidas**: «Cambió el estado
  /// **de al** cliente». Así que la preposición se decide una sola vez, y **manda la del
  /// verbo**: es la que la frase necesita, y la del objeto sólo es el valor por omisión para
  /// los verbos que no llevan ninguna.
  ///
  /// `de los`, `de las`, `de la` y `a la` **no se contraen**: sólo con `el`.
  static String _contraer(String verbo, String objeto) {
    // 1 · Separar la preposición que trae el objeto, si trae alguna.
    final (String suya, String resto) = switch (objeto) {
      _ when objeto.startsWith('a la ') => ('a', objeto.substring(2)),
      _ when objeto.startsWith('al ') => ('a', 'el ${objeto.substring(3)}'),
      _ => ('', objeto),
    };

    // 2 · La del verbo manda; si no tiene, se usa la del objeto.
    final (String cuerpoDelVerbo, String preposicion) = switch (verbo) {
      _ when verbo.endsWith(' de') => (verbo.substring(0, verbo.length - 3), 'de'),
      _ when verbo.endsWith(' a') => (verbo.substring(0, verbo.length - 2), 'a'),
      _ => (verbo, suya),
    };

    if (preposicion.isEmpty) return '$verbo $resto';

    // 3 · Y las dos contracciones del español, que sólo ocurren con «el».
    final conPreposicion = switch ((preposicion, resto.startsWith('el '))) {
      ('de', true) => 'del ${resto.substring(3)}',
      ('a', true) => 'al ${resto.substring(3)}',
      _ => '$preposicion $resto',
    };

    return '$cuerpoDelVerbo $conPreposicion';
  }

  /// Las frases que no se construyen con «verbo + el objeto».
  String? _fraseEspecifica(
    EventoDeAuditoria e,
    Map<String, Object?> antes,
    Map<String, Object?> despues,
    String? nombre,
  ) {
    final persona = nombre ?? 'alguien';

    return switch ((e.tipoDeEntidad, e.accion)) {
      // Los accesos se cuentan en personas, no en filas: «Dio acceso a Juan Pérez».
      ('company_access', 'granted') => 'Dio acceso a $persona',
      ('company_access', 'revoked') => 'Quitó el acceso a $persona',
      ('company_access', 'role_changed') => 'Cambió el rol de $persona',

      // LA INVITACIÓN (E5) se cuenta por el correo, que el servidor manda tapado: quien
      // se invitó puede no tener cuenta, así que no hay persona que nombrar.
      ('company_invitation', 'created') =>
        'Invitó a ${_texto(despues['email_masked']) ?? 'una persona'}',

      // El permiso ya es «un permiso»: «Concedió el permiso Ver sueldo».
      ('company_access_permission', 'granted') =>
        'Concedió el permiso ${nombre ?? 'desconocido'}',
      ('company_access_permission', 'revoked') =>
        'Retiró el permiso ${nombre ?? 'desconocido'}',

      ('company_module', 'enabled') => 'Activó el módulo ${nombre ?? ''}'.trim(),
      ('company_module', 'disabled') =>
        'Desactivó el módulo ${nombre ?? ''}'.trim(),

      // LOS CUATRO ACTOS DE LA CONTRASEÑA DE UN PORTAL (C4). Tienen frase propia porque
      // «Guardó la contraseña el portal Facturación» es lo que saldría del armado normal
      // —verbo + objeto— y no es español. Y los cuatro se distinguen en la frase, no sólo
      // en el código: mostrar y copiar SON DOS ACTOS, y la bitácora es lo único que queda
      // de un acto que no cambia nada.
      ('client_portal', 'secret_updated') => _delPortal('Guardó la contraseña', nombre),
      ('client_portal', 'secret_cleared') => _delPortal('Borró la contraseña', nombre),
      ('client_portal', 'secret_revealed') => _delPortal('Mostró la contraseña', nombre),
      ('client_portal', 'secret_copied') => _delPortal('Copió la contraseña', nombre),

      // UN CONTRATO SE TERMINA, UNA PERSONA SE DA DE BAJA, y el verbo `terminated` es el
      // mismo para los dos. Sin esta frase saldría «Dio de baja el contrato CTR-000001».
      ('contract', 'terminated') => 'Terminó el contrato ${nombre ?? ''}'.trim(),

      // CÓMO SE COBRA UN SERVICIO (Cobranza F1). `closed` es dejar de cobrar para siempre, y
      // su verbo general dice «Cerró temporalmente», que aquí sería falso.
      ('billing_configuration', 'created') =>
        'Capturó cómo se cobra ${_elServicio(nombre)}',
      ('billing_configuration', 'corrected') =>
        'Corrigió cómo se cobra ${_elServicio(nombre)}',
      ('billing_configuration', 'term_scheduled') =>
        'Programó un cambio en cómo se cobra ${_elServicio(nombre)}',
      ('billing_configuration', 'cancelled') =>
        'Canceló el cambio programado en cómo se cobra ${_elServicio(nombre)}',
      ('billing_configuration', 'closed') =>
        'Puso fecha para dejar de cobrar ${_elServicio(nombre)}',
      ('billing_configuration', 'notes_edited') =>
        'Cambió las observaciones de cómo se cobra ${_elServicio(nombre)}',

      // UN PAGO (Cobranza F5). Los mismos verbos se asientan en el pago y en cada cuenta: en la
      // cuenta bastan los generales.
      ('payment', 'payment_applied') => 'Aplicó dinero ${_delPago(nombre)}',
      ('payment', 'payment_removed') => 'Quitó de una cuenta el dinero ${_delPago(nombre)}',
      ('payment', 'attached') => 'Subió el comprobante ${_delPago(nombre)}',
      ('payment', 'replaced') => 'Reemplazó el comprobante ${_delPago(nombre)}',

      // SU COMPLEMENTO (Cobranza F6), asentado en el pago.
      ('payment', 'complement_registered') => 'Registró el complemento ${_delPago(nombre)}',
      ('payment', 'complement_cancelled') => 'Canceló el complemento ${_delPago(nombre)}',

      // UN DÍA FESTIVO (Cobranza F7) se quita y se vuelve a poner: no se activa.
      ('holiday', 'created') => 'Agregó ${_elFestivo(nombre)}',
      ('holiday', 'disabled') => 'Quitó ${_elFestivo(nombre)}',
      ('holiday', 'enabled') => 'Volvió a poner ${_elFestivo(nombre)}',

      // EL DINERO (Finanzas 1). Una cuenta nace al poner su saldo inicial; lo demás se
      // registra, y una categoría se archiva y se restaura.
      ('financial_account', 'created') => 'Puso el saldo inicial de ${_de('la cuenta', nombre)}',
      ('cash_inflow', 'created') => 'Registró ${_de('el ingreso', nombre)}',
      ('cash_outflow', 'created') => 'Registró ${_de('el egreso', nombre)}',
      ('account_transfer', 'created') => 'Registró ${_de('la transferencia', nombre)}',
      ('cash_inflow', 'attached') => 'Subió el comprobante de ${_de('un ingreso', nombre)}',
      ('cash_inflow', 'replaced') => 'Reemplazó el comprobante de ${_de('un ingreso', nombre)}',
      ('cash_outflow', 'attached') => 'Subió el comprobante de ${_de('un egreso', nombre)}',
      ('cash_outflow', 'replaced') => 'Reemplazó el comprobante de ${_de('un egreso', nombre)}',
      ('financial_category', 'disabled') => 'Archivó ${_de('la categoría', nombre)}',
      ('financial_category', 'enabled') => 'Restauró ${_de('la categoría', nombre)}',

      // LAS DEUDAS (Finanzas 2). Sus pagos y cargos son egresos, con los suyos.
      ('debt', 'created') => 'Registró ${_de('la deuda', nombre)}',

      _ => null,
    };
  }

  static String _de(String objeto, String? nombre) =>
      nombre == null ? objeto : '$objeto $nombre';

  static String _elFestivo(String? nombre) =>
      nombre == null ? 'un día festivo' : 'el día festivo $nombre';

  static String _delPago(String? nombre) => nombre == null ? 'de un pago' : 'del pago $nombre';

  /// «Guardó la contraseña del portal Facturación», o «…de un portal» cuando el registro
  /// no trae el nombre —los eventos de C4 lo traen, los de antes del 26-nov-2026 no—.
  static String _delPortal(String acto, String? nombre) =>
      nombre == null ? '$acto de un portal' : '$acto del portal $nombre';

  static String _elServicio(String? nombre) =>
      nombre == null ? 'un servicio' : 'el servicio $nombre';

  /// El verbo, **derivado del cambio cuando el cambio lo dice mejor**.
  ///
  /// `status_changed` con el estado pasando a inactiva es «Desactivó», no «Cambió el
  /// estado»: la persona que lo lee quiere saber qué pasó, no qué columna se tocó.
  String _verbo(
    EventoDeAuditoria e,
    Map<String, Object?> antes,
    Map<String, Object?> despues,
  ) {
    if (e.accion == 'status_changed' || e.accion == 'updated') {
      final nuevo = despues['status'];

      if (nuevo == 'inactiva' || nuevo == 'revocada') return 'Desactivó';
      if (nuevo == 'activa' && antes['status'] != null) return 'Activó';
    }

    return _verbos[e.accion] ?? _humanizar(e.accion);
  }

  /// Cómo se llama el objeto de este hecho.
  ///
  /// Se busca donde puede estar, **en orden de utilidad**: el nombre, luego el código
  /// —un área sin nombre todavía tiene «MON»—, y para los casos que apuntan a otra
  /// cosa, lo que esa cosa se llame.
  String? _nombreDelObjeto(
    EventoDeAuditoria e,
    Map<String, Object?> antes,
    Map<String, Object?> despues,
  ) {
    switch (e.tipoDeEntidad) {
      case 'company_access':
        final id = _texto(despues['subjectIdentityId'] ?? antes['subjectIdentityId']);
        return id == null ? null : _nombreDeIdentidad(id);

      case 'company_access_permission':
        final codigo = _texto(despues['permission'] ?? antes['permission']);
        return codigo == null ? null : (nombrePorPermiso[codigo] ?? _humanizar(codigo));

      case 'company_module':
        final codigo = _texto(despues['module'] ?? antes['module']);
        return codigo == null
            ? null
            : (nombrePorModulo[codigo] ?? _humanizar(codigo));
    }

    // EL CÓDIGO Y EL NOMBRE, LOS DOS, cuando los dos están: «III · Matriz».
    //
    // ⚠️ ANTES DEVOLVÍA UNO **O** EL OTRO, y se vio en pantalla: el servidor ya mandaba
    // los dos —se arregló para que las transiciones de la sucursal dijeran cuál— y la
    // pantalla seguía mostrando sólo el nombre. La mitad del arreglo estaba hecha y la
    // otra no, que es la forma más fácil de creer que algo quedó resuelto.
    //
    // POR QUÉ LOS DOS Y NO SÓLO EL NOMBRE: el código es lo que la persona busca y
    // reconoce —es lo que ve en los listados y en los documentos— y dos sucursales
    // pueden llamarse parecido. El nombre solo obliga a adivinar cuál era.
    //
    // Y ES CONDICIONAL A PROPÓSITO: la empresa tiene nombre y no tiene código, así que
    // un formato fijo dejaría un « · » colgando.
    // ⚠️ **`commercial_name` Y `legal_name` TAMBIÉN SON EL NOMBRE**, y faltaban: el dueño vio
    // el 29-nov-2026 «Cambió el estado de un cliente». El servidor empezó ese día a escribir
    // el identificador en todo cambio de estado, y el del **cliente** es su **nombre
    // comercial** —así se llama en ese dominio— mientras el de una **razón social** es su
    // **razón social**. 🚫 **Y no se arregló al revés —duplicándolo en una clave `name`—**
    // porque eso dejaría dos claves con el mismo dato dentro del mismo payload, que es un
    // sitio más donde pueden discrepar. El servidor las declara en `AuditIdentifierKeys`.
    final nombre =
        _texto(despues['name']) ??
        _texto(antes['name']) ??
        _texto(despues['commercial_name']) ??
        _texto(antes['commercial_name']) ??
        _texto(despues['legal_name']) ??
        _texto(antes['legal_name']) ??
        // UN INGRESO O UN EGRESO SE RECONOCE POR SU CONCEPTO: «EGR-000004 · Gasolina».
        _texto(despues['concept']) ??
        _texto(antes['concept']);

    // UN COMPLEMENTO SE CONOCE POR SU FOLIO, «CP-231», y no lleva código propio.
    final suCodigo = e.tipoDeEntidad == 'payment_complement' ? 'complement' : 'code';
    final codigo = _texto(despues[suCodigo]) ?? _texto(antes[suCodigo]);

    if (codigo != null && nombre != null) return '$codigo · $nombre';

    return nombre ?? codigo;
  }

  /// Cómo se nombra a quien actuó, o a quien se le hizo algo.
  ///
  /// Tres casos y ninguno «desconocido»: quien sigue teniendo acceso tiene nombre;
  /// quien ya no, se muestra por su identidad abreviada —ocho caracteres bastan para
  /// distinguirla y para buscarla—.
  String _nombreDeIdentidad(String id) =>
      nombrePorIdentidad[id] ??
      'una identidad (${id.length >= 8 ? id.substring(0, 8) : id}…)';

  /// Quién lo hizo.
  String actor(EventoDeAuditoria e) {
    final id = e.identidadDelActor;
    if (id != null) return _nombreDeIdentidad(id);

    return switch (e.tipoDeActor) {
      'identity' => 'Una persona (sin identificar)',
      'system' => 'El sistema',
      'integration' => 'Una integración',
      'seventra_operator' => 'Soporte de SEVENTRA',
      _ => _humanizar(e.tipoDeActor),
    };
  }

  // =========================================================================
  // El detalle
  // =========================================================================

  /// Los campos del detalle, ya traducidos.
  ///
  /// **Con antes y después, sólo los que cambiaron.** Con uno solo —un alta no tiene
  /// antes—, los que trae, sin los técnicos.
  List<CampoLegible> campos(EventoDeAuditoria e) {
    final antes = _mapa(e.antes);
    final despues = _mapa(e.despues);

    final campos = <CampoLegible>[];

    // EL MOTIVO VA PRIMERO cuando lo hay: es lo que una persona escribió a mano, y es
    // lo más informativo de todo el registro.
    if (e.motivo case final m? when m.trim().isNotEmpty) {
      campos.add(
        CampoLegible(
          etiqueta: 'Motivo',
          despues: ValorLegible.texto(m.trim()),
        ),
      );
    }

    final hayDosLados = antes.isNotEmpty && despues.isNotEmpty;

    // LAS CLAVES DE LOS DOS LADOS, sin repetir y en el orden en que vinieron: el
    // servidor las escribe en el orden en que importan.
    final claves = <String>[
      ...despues.keys,
      ...antes.keys.where((k) => !despues.containsKey(k)),
    ];

    for (final clave in claves) {
      if (_esTecnico(clave)) continue;

      // ESTOS DOS YA ESTÁN EN EL TÍTULO. Repetirlos abajo es ruido, y en el caso de
      // `subjectIdentityId` sería además un identificador crudo.
      if (_yaEstaEnElTitulo(e, clave)) continue;

      final valorAntes = antes[clave];
      final valorDespues = despues[clave];

      // SÓLO LO QUE CAMBIÓ, cuando hay con qué comparar.
      if (hayDosLados && _mismoValor(valorAntes, valorDespues)) continue;

      campos.add(
        CampoLegible(
          etiqueta: etiquetaDe(clave),
          antes: valorAntes == null
              ? null
              : _valor(e.tipoDeEntidad, clave, valorAntes),
          despues: valorDespues == null
              ? null
              : _valor(e.tipoDeEntidad, clave, valorDespues),
        ),
      );
    }

    return campos;
  }

  /// El aviso de que un detalle no se pudo interpretar, **en palabras**.
  ///
  /// Devuelve `null` cuando todo fue bien. **No existe un camino que vuelque el JSON**:
  /// si llegara algo con otra forma, la pantalla lo dice y ya. Una consola dentro de la
  /// auditoría no ayuda a quien la está leyendo.
  String? avisoDeFormato(EventoDeAuditoria e) {
    final roto =
        (e.antes != null && _mapaONulo(e.antes) == null) ||
        (e.despues != null && _mapaONulo(e.despues) == null);

    return roto
        ? 'El detalle de este registro llegó en un formato que esta pantalla todavía '
              'no reconoce. El hecho quedó guardado completo.'
        : null;
  }

  bool _yaEstaEnElTitulo(EventoDeAuditoria e, String clave) =>
      (e.tipoDeEntidad == 'company_access' && clave == 'subjectIdentityId') ||
      // En una invitación aceptada, la persona es quien aparece como autora del hecho.
      (e.tipoDeEntidad == 'company_invitation' &&
          (clave == 'subjectIdentityId' ||
              (clave == 'email_masked' && e.accion == 'created'))) ||
      (e.tipoDeEntidad == 'company_access_permission' && clave == 'permission') ||
      (e.tipoDeEntidad == 'company_module' && clave == 'module');

  // =========================================================================
  // Valores
  // =========================================================================

  /// **Recibe el tipo de entidad, y hacía falta.**
  ///
  /// ⚠️ `kind` significa **otra cosa en cada entidad**: en un puesto es operativo o
  /// administrativo, en un portal es de qué es el portal, y en un contacto es a qué se
  /// dedica. Sin el tipo de entidad aquí, un portal de facturación salía **«Billing»** —el
  /// mapa de los puestos no lo tenía y el respaldo humaniza el código—. Es el mismo
  /// defecto que «Active → Terminated», en otra clave.
  ValorLegible _valor(String tipoDeEntidad, String clave, Object? valor) {
    // UN ESTADO ES UN CHIP, no un texto: color más ícono, para que quien no distinga
    // verde de gris siga viendo la diferencia.
    if (clave == 'status' && valor is String) return ValorLegible.estado(valor);

    if (valor is bool) return ValorLegible.texto(valor ? 'Sí' : 'No');

    if (clave == 'role' && valor is String) {
      return ValorLegible.texto(_roles[valor] ?? _humanizar(valor));
    }

    if (clave == 'module' && valor is String) {
      return ValorLegible.texto(nombrePorModulo[valor] ?? _humanizar(valor));
    }

    if (clave == 'permission' && valor is String) {
      return ValorLegible.texto(nombrePorPermiso[valor] ?? _humanizar(valor));
    }

    // EL VOCABULARIO DE `kind` SE ELIGE POR LA ENTIDAD, y un código que su entidad no
    // conoce se humaniza en vez de buscarse en los otros mapas: cruzar vocabularios diría
    // «Operativo» para un portal que se llamara así, que sería mentira y no un hueco.
    if (clave == 'kind' && valor is String) {
      final vocabulario = _tiposPorEntidad[tipoDeEntidad];
      return ValorLegible.texto(vocabulario?[valor] ?? _humanizar(valor));
    }

    // PARA QUÉ SIRVE UN ARCHIVO. Son seis códigos con punto dentro —`client.logo`—, así
    // que el respaldo daría «Client.logo»: ni español ni legible.
    if (clave == 'purpose' && valor is String) {
      return ValorLegible.texto(_propositosDeArchivo[valor] ?? _humanizar(valor));
    }

    // Los vocabularios de la condición comercial. Sus códigos ya están en español, pero
    // el respaldo se come los acentos: `sin_termino` saldría «Sin termino».
    if (valor is String) {
      final mapa = _valoresPorClave[clave];
      if (mapa != null) return ValorLegible.texto(mapa[valor] ?? _humanizar(valor));
    }

    // EL VALOR DEL ESTADO OPERATIVO, en texto y no como chip de estado: un chip verde
    // o gris lo haría parecer lo mismo que `status`, que es justo la confusión que las
    // dos columnas existen para evitar.
    if (clave == 'operational_status' && valor is String) {
      return ValorLegible.texto(_estadosOperativos[valor] ?? _humanizar(valor));
    }

    // LAS FECHAS, EN dd/mmm/aaaa. Se detectan por la clave Y por la forma del valor:
    // sólo por la clave, un `starts_on` con un texto raro se rompería al interpretarlo.
    if (valor is String && _pareceFecha(clave, valor)) {
      final fecha = DateTime.tryParse(valor);
      if (fecha != null) return ValorLegible.fecha(_fechaCorta(fecha));
    }

    if (valor is String) return ValorLegible.texto(valor);
    // EL DINERO LLEGA EN CENTAVOS: sin esto, $34,800.00 se leía «3480000».
    if (valor is int && clave.endsWith('_minor')) {
      final pesos = dineroEnPantalla(valor.abs(), '').trim();
      return ValorLegible.texto(valor < 0 ? '−$pesos' : pesos);
    }
    if (valor is num) return ValorLegible.texto(valor.toString());

    // UNA LISTA O UN OBJETO ANIDADO NO SE VUELCA. Se dice cuántos hay, que es lo
    // único que una persona puede usar sin leer JSON.
    if (valor is List) {
      return ValorLegible.texto(
        valor.length == 1 ? '1 elemento' : '${valor.length} elementos',
      );
    }

    return ValorLegible.texto('(sin detalle legible)');
  }

  static bool _pareceFecha(String clave, String valor) =>
      (clave.endsWith('_on') || clave.endsWith('_at') || clave.contains('date')) &&
      RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(valor);

  /// `18/oct/2026`. El mes **en letras y abreviado** a propósito: `18/10/2026` y
  /// `10/18/2026` se confunden, y tres letras no se confunden con nada.
  static String _fechaCorta(DateTime d) {
    const meses = [
      'ene', 'feb', 'mar', 'abr', 'may', 'jun',
      'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
    ];

    return '${d.day.toString().padLeft(2, '0')}/${meses[d.month - 1]}/${d.year}';
  }

  // =========================================================================
  // Etiquetas
  // =========================================================================

  /// La etiqueta en español de una clave del registro.
  ///
  /// **Pública para que una prueba pueda recorrer el vocabulario entero** y afirmar que
  /// ninguna clave de las entidades auditadas cae en el respaldo.
  static String etiquetaDe(String clave) => _etiquetas[clave] ?? _humanizar(clave);

  /// ¿Tiene esta clave una etiqueta propia, o caería en el respaldo?
  ///
  /// Lo usa la prueba del vocabulario. El respaldo **es legible** —nunca la clave
  /// cruda— pero no es español: `created_count` saldría «Created count».
  static bool tieneEtiqueta(String clave) => _etiquetas.containsKey(clave);

  /// ¿Este verbo está traducido?
  ///
  /// **Existe porque faltaba y se notó tarde.** Había una prueba que exigía etiqueta
  /// para cada CLAVE de los registros, y ninguna que exigiera traducción para cada
  /// VERBO — así que `closed` y `reopened`, que M3 estrenó, salían como «Closed» y
  /// «Reopened»: inglés en una pantalla en español. El respaldo humaniza el código, que
  /// no es JSON pero es igual de ilegible para quien sólo quiere saber qué pasó.
  static bool tieneVerbo(String accion) => _verbos.containsKey(accion);

  /// ¿Esta entidad tiene su sustantivo, con artículo?
  ///
  /// **Existe por lo mismo que [tieneVerbo], y faltaba igual.** Había prueba para las
  /// claves y para los verbos, y ninguna para las ENTIDADES, así que `client_logo` salía
  /// «un registro de tipo Client logo» — medio inglés. El respaldo es legible y es feo a
  /// propósito, pero sin una prueba que lo persiga nadie lo ve hasta que un cliente lo
  /// pregunta.
  static bool tieneFraseDeEntidad(String tipoDeEntidad) =>
      _ObjetoDeAuditoria._conocidos.containsKey(tipoDeEntidad);

  /// ¿Este código de `status` se dice en español?
  ///
  /// **La tercera que faltaba**, y la que el dueño vio como «Active → Terminated».
  static bool tieneEstado(String codigo) =>
      ValorLegible._estados.containsKey(codigo);

  /// ¿Este código de `kind` se dice en español **para esa entidad**?
  static bool tieneTipo(String tipoDeEntidad, String codigo) =>
      _tiposPorEntidad[tipoDeEntidad]?.containsKey(codigo) ?? false;

  /// ¿Es una clave técnica, que no se muestra?
  ///
  /// Identificadores, huellas y marcas internas. **`area_code` no es un identificador**
  /// y sobrevive a este filtro a propósito: es el código que el cliente escribió y
  /// reconoce.
  ///
  /// **Pública desde el 26-nov-2026**, para que la prueba del vocabulario pregunte por
  /// *este* filtro en vez de llevar su propia copia: tenía una, y una copia de un filtro
  /// es un sitio más donde discrepar sin que nada falle.
  static bool esTecnica(String clave) => _esTecnico(clave);

  static bool _esTecnico(String clave) {
    if (clave == 'id') return true;
    if (clave.endsWith('_id') || clave.endsWith('Id')) return true;

    // ⚠️ `key_name` ES LA MARCA DE LA LLAVE DE CIFRADO, y NO SE PINTA NUNCA. Lo encontró
    // el dueño en pantalla el 26-nov-2026: el evento de guardar, mostrar o copiar una
    // contraseña traía la llave como NOMBRE DE RECURSO de Cloud KMS
    // —`projects/<el id del proyecto de SEVENTRA>/locations/…`— y esta pantalla la lee el
    // cliente del SaaS. El servidor ya dejó de escribir la dirección y escribe una etiqueta
    // corta, pero esta mitad NO es redundante y cubre filas que la otra no puede:
    // `audit_event` es append-only con disparador, así que las filas que YA se escribieron
    // se quedan con el nombre completo para siempre y ninguna migración las limpia.
    //
    // 🔑 Y EL FRAGMENTO ES `key_name`, NO EL NOMBRE NUEVO, porque tiene que agarrar LAS
    // DOS CLAVES: la vieja —`key_name`, que es la que llevaba la dirección y la que está
    // escrita en el ensayo— y la nueva —`cipher_key_name`—. Se intentó primero con
    // `cipher_key` y dejaba pasar justo las filas que había que tapar; lo cazó la prueba
    // que usa el payload viejo.
    //
    // Y aunque no filtrara nada, seguiría siendo técnico por la regla 3 de esta clase: con
    // qué llave se selló una contraseña no le dice nada a quien administra una empresa.
    const fragmentos = [
      'hash',
      'checksum',
      'secret',
      'token',
      'salt',
      'fingerprint',
      'key_name',

      // `sha256` es la HUELLA DE UN ARCHIVO, y faltaba: la lista tenía «hash», «checksum»
      // y «fingerprint» pero no el nombre del algoritmo con el que se escribe de verdad.
      // La destapó el barrido del código del servidor, el 26-nov-2026.
      'sha256',
    ];

    final minuscula = clave.toLowerCase();
    return fragmentos.any(minuscula.contains);
  }

  /// El respaldo: una clave convertida en algo que se puede leer.
  ///
  /// `created_count` → «Created count». No es español, y por eso existe la prueba que
  /// exige que ninguna entidad auditada llegue aquí. Pero **es legible**, y entre esto
  /// y mostrar `created_count` no hay duda.
  static String _humanizar(String clave) {
    final conEspacios = clave
        .replaceAll('_', ' ')
        .replaceAllMapped(RegExp('([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .toLowerCase()
        .trim();

    if (conEspacios.isEmpty) return clave;

    return conEspacios[0].toUpperCase() + conEspacios.substring(1);
  }

  // =========================================================================
  // Vocabularios
  // =========================================================================

  /// Las claves de los registros, en español.
  ///
  /// **Están TODAS las de las entidades que esta etapa audita** —empresa, acceso,
  /// permiso de acceso, módulo, área, puesto, sucursal y tipo de sucursal—, y una
  /// prueba del backend falla si alguna de ellas escribe una clave que no esté aquí.
  ///
  /// Las demás se añaden **cuando su módulo se muda**, igual que `apartados_web.dart`: no
  /// se inventa el texto oficial de un campo cuya pantalla no existe.
  static const Map<String, String> _etiquetas = {
    // --- Comunes a casi todo ---------------------------------------------
    'code': 'Código',
    'name': 'Nombre',
    'status': 'Estado',
    'reason': 'Motivo',

    // --- Empresa ----------------------------------------------------------
    'protectedPermissionsGranted': 'Permisos protegidos concedidos',
    'shiftModalitiesSeeded': 'Modalidades de turno iniciales',
    'holidaysSeeded': 'Festivos oficiales iniciales',

    // --- Acceso y permisos ------------------------------------------------
    'role': 'Rol',
    'permission': 'Permiso',

    // --- Módulos ----------------------------------------------------------
    'module': 'Módulo',
    'enabled': 'Habilitado',

    // --- Estructura -------------------------------------------------------
    'kind': 'Tipo',
    'area_code': 'Área',
    'recommended': 'De los recomendados',
    'created_count': 'Cuántos se crearon',

    // EL ESTADO OPERATIVO NO ES EL ESTADO, y la etiqueta tiene que decirlo: si las dos
    // se llamaran «Estado», la traza diría lo mismo para dos hechos distintos —«ya no
    // se usa» y «hoy no abre»— y nadie podría distinguirlos un mes después.
    'operational_status': 'Estado operativo',

    // --- Los dos expedientes (esquema 50) ---------------------------------
    //
    // ⚠️ ESTAS OCHO FALTABAN, y salieron en pantalla: «Contact summary», en inglés
    // humanizado, en una pantalla en español. La prueba del vocabulario existía y no
    // las cazó por una razón que estaba en el BACKEND —su escenario no ejercitaba las
    // rutas del expediente, así que sus claves nunca se medían— y está corregida ahí.
    'legal_name': 'Razón social',
    'tax_id': 'RFC',
    'legal_rep': 'Representante legal',
    'slogan': 'Eslogan',
    'fiscal_regime_code': 'Régimen fiscal',

    // Etapa 15: el color con que salen los PDF de la empresa.
    'document_color': 'Color de los documentos',

    // LOS DOS RESÚMENES NO SON EL DATO, y la etiqueta lo dice: la auditoría guarda una
    // línea —«Av. Independencia 100, Centro, C.P. 50000»— y no las diez claves del
    // domicilio, porque «guarda qué cambió, no documentos».
    'address_summary': 'Domicilio',
    'contact_summary': 'Contacto',

    // Y EL HORARIO ES UNA CUENTA, no la lista: «ningún evento lleva una colección».
    'schedule_blocks': 'Tramos de horario',

    // --- Lo que faltaba de la empresa, los accesos y los archivos ---------
    //
    // ⚠️ ESTAS SIETE TAMBIÉN SE ESCRIBEN HOY y ninguna estaba: el barrido de las claves ya
    // no sale de una lista a mano sino de LEER EL CÓDIGO DEL SERVIDOR, y aparecieron solas.
    //
    // `legalName` y `legal_name` SON DOS CLAVES DISTINTAS para el mismo dato, escritas por
    // dos sitios del servidor con dos estilos. Se traducen las dos igual: inventarse una
    // diferencia para justificar dos nombres sería peor que la inconsistencia.
    'legalName': 'Razón social',
    'access_count': 'Accesos usados',
    'outcome': 'Resultado',
    'original_file_name': 'Nombre del archivo',
    'content_type': 'Tipo de archivo',
    'size_bytes': 'Tamaño',
    'purpose': 'Para qué',

    // --- Comercial: clientes, servicios y contratos (C1 a C6) -------------
    //
    // ⚠️ NINGUNA DE ESTAS ESTABA, y el módulo lleva mudado desde C1. Es el mismo defecto
    // que se arregló con las ocho del expediente, en el mismo sitio y por la misma razón:
    // «se amplía cuando un módulo se muda» y nadie lo amplió. El dueño vio en pantalla
    // «Key name», «Active → Terminated» y «Vinculó un registro de tipo Client logo» el
    // 26-nov-2026, trabajando en el ensayo.
    'commercial_name': 'Nombre comercial',
    'started_on': 'Fecha de inicio',
    'is_primary': 'Principal',

    // LOS DOS DATOS DE CONTACTO VIENEN ENMASCARADOS DEL SERVIDOR, y la etiqueta no lo
    // dice a propósito: lo que se ve es un correo y un teléfono, y que llegue recortado es
    // asunto del servidor, no algo que quien lee la bitácora tenga que entender.
    'email_masked': 'Correo',
    'phone_masked': 'Teléfono',

    // El domicilio de un cliente, un servicio o una entidad fiscal. 🚫 `state` NO se dice
    // «Estado»: ya existe `status` con ese nombre, y la misma palabra para dos hechos
    // distintos es exactamente lo que `operational_status` vino a evitar.
    'municipality': 'Municipio',
    'state': 'Estado (del domicilio)',
    'postal_code': 'Código postal',
    'country': 'País',

    // Las observaciones NO VAN ENTERAS al registro —«guarda qué cambió, no documentos»—,
    // así que lo que se ve es que cambiaron y cuánto miden.
    'notes_length': 'Observaciones (caracteres)',
    'has_description': 'Con descripción',

    // --- Servicios y líneas comerciales (C2 y C3) -------------------------
    'headcount': 'Elementos',
    'pricing_mode': 'Cómo se cobra',
    'schedule_style': 'Forma del horario',
    'shift_period': 'Periodo del turno',
    'shift_minutes': 'Minutos del turno',
    'shift_change_minute': 'Hora de cambio de turno',
    'requires_period': 'Pide periodo del turno',
    'tax_treatment': 'Tratamiento de IVA',
    'currency': 'Moneda',

    // EL DINERO LLEGA EN CENTAVOS y `_valor` lo escribe en pesos.
    'unit_price_minor': 'Precio unitario',
    'monthly_amount_minor': 'Importe mensual',
    'monthly_total_minor': 'Total mensual',
    'salary_minor': 'Sueldo de referencia',
    'bonus_minor': 'Bono de referencia',

    // LAS CUATRO FECHAS DE UNA CONDICIÓN NO SON LA MISMA FECHA, y por eso no comparten
    // etiqueta: desde cuándo cobra, hasta cuándo cobra, hasta cuándo cobró y la nueva.
    'starts_on': 'Desde',
    'ends_on': 'Fecha de término',
    'new_ends_on': 'Nueva fecha de término',
    'stops_charging_on': 'Deja de cobrar el',
    'charges_until': 'Cobra hasta',
    'effective_on': 'Entra en vigor',
    'ended_on': 'Terminó el',
    'terminated_on': 'Fecha de término',
    'termination_reason': 'Motivo del término',
    'term_version': 'Versión de la condición',

    // La salida que se eligió para la vigente al cancelar una programada (D-84).
    'vigente_salida': 'Qué pasa con la vigente',

    // --- Contratos (C6) ---------------------------------------------------
    'signed_on': 'Fecha de firma',
    'auto_renew': 'Renovación automática',
    'notice_days': 'Días de aviso',
    'sequence': 'Consecutivo',
    'title': 'Título',
    'linked_services': 'Servicios vinculados',
    'linked_documents': 'Documentos vinculados',

    // --- Cobertura (C5) ---------------------------------------------------
    //
    // 🔑 **CUÁNTAS ASIGNACIONES CERRÓ EL TÉRMINO DEL SERVICIO**, no quiénes: «ningún evento
    // lleva colección» es regla del servidor, así que el evento trae el número y el QUIÉN se
    // consulta en el personal del servicio, donde cada asignación quedó con su fecha y su
    // motivo. Sale **sólo cuando terminó**: al suspender vale cero y los dos lados coinciden,
    // así que el detalle no lo pinta.
    'assignments_closed': 'Asignaciones cerradas',

    // ⚠️ **Y LAS ANULADAS SON OTRA COSA, no un detalle del mismo número:** una asignación que
    // EMPEZABA DESPUÉS del término no se puede cerrar en esa fecha —`ended_on >= started_on`
    // lo prohíbe—, así que se **anula**: la fila se queda con sus fechas tal como se
    // capturaron, porque eso es lo que la hace traza, y deja de contar. Es el mismo reparto
    // con el que la BAJA de un empleado reconcilia lo que cierra.
    'assignments_invalidated': 'Asignaciones anuladas',

    // --- Cobranza F1: cómo se cobra un servicio y las cuentas bancarias ---
    'document_type': 'Documento que se entrega',
    'period_start_day': 'Día en que empieza el periodo',
    'grouping': 'Se junta con otros servicios',
    'payment_method': 'Método de pago',
    'cfdi_use_code': 'Uso de CFDI',
    'stage_count': 'Fechas del cobro (cuántas)',
    'email_count': 'Correos para el envío (cuántos)',
    'discount_count': 'Descuentos (cuántos)',
    'has_notes': 'Con observaciones',
    'bank_code': 'Banco',
    'bank_other_name': 'Nombre del banco',

    // Dice QUE cambió el número, nunca cuál: la bitácora no guarda cuentas.
    'deposit_details_changed': 'Cambió la CLABE o el número de cuenta',

    // --- Cobranza F2: la agenda de facturas y recibos ---------------------
    'period_starts_on': 'Cobra desde',
    'period_ends_on': 'Cobra hasta',
    'issue_on': 'Se emite el',
    'payment_on': 'Se espera el pago el',
    'service_count': 'Servicios (cuántos)',
    'expected_total_minor': 'Total esperado',
    'stage_name': 'Qué fecha',
    'stage_date': 'Fecha',
    'line_name': 'Puesto o concepto',
    'absent_on': 'Día de la falta',
    'people': 'Personas',
    'missed_minutes': 'Minutos que faltaron',
    'discount_minor': 'Descuento',
    'adjustment_minor': 'Ajuste',

    // --- Cobranza F3: de la emisión en adelante ---------------------------
    'adjustment_reason': 'Motivo del ajuste',
    'issued_folio': 'Folio',
    'issued_uuid': 'Folio fiscal',
    'issued_on': 'Se emitió el',
    'issued_amount_minor': 'Importe emitido',
    'sent_on': 'Se envió el',
    // LO USAN UNA CUENTA POR COBRAR y una deuda (Finanzas 2): en las dos es con cuánto empezó.
    'original_minor': 'Importe original',
    'balance_minor': 'Saldo pendiente',
    'due_on': 'Vence el',

    // Cobranza F4.
    'promised_on': 'Prometió pagar el',
    'days_released': 'Se va a sacar otra factura',

    // Cobranza F5.
    'inflow_code': 'Ingreso',
    'received_minor': 'Importe recibido',
    'applied_minor': 'Aplicado',
    'received_on': 'Se recibió el',
    'payment_form': 'Cómo pagó',
    'bank_account': 'Entró a',
    'payment_reference': 'Referencia',
    'application_count': 'Cuentas que cubre (cuántas)',
    'applied_to': 'Qué cuentas cubre',
    'payment_code': 'Pago',

    // Cobranza F6.
    'complement': 'Complemento',
    'complement_uuid': 'Folio fiscal del complemento',
    'complement_amount_minor': 'Importe del complemento',
    'stamped_on': 'Se timbró el',
    'invoice_count': 'Facturas que cubre (cuántas)',

    // Cobranza F7.
    'holiday_when': 'Cuándo es',

    // Finanzas 1: las cuentas, los ingresos, los egresos, las transferencias y las categorías.
    'opening_minor': 'Saldo inicial',
    'opening_on': 'Cuenta desde el',
    'amount_minor': 'Importe',
    'occurred_on': 'Fecha',
    'concept': 'Concepto',
    'payee': 'A quién se le pagó',
    'category': 'Categoría',
    'service': 'Servicio',
    // D-112 · al eliminar un servicio, el folio de su cliente; y al eliminar un
    // cliente, un servicio o una línea, lo que se fue junto con él («2 contactos, 1
    // razón social y 1 portal»), ya en una frase del servidor.
    'client': 'Cliente',
    'deleted_along': 'Se eliminó junto con',
    'branch': 'Sucursal',
    'area': 'Área',
    'account': 'Cuenta',
    'from_account': 'Salió de',
    'to_account': 'Entró a',
    'applies_to': 'Sirve para',

    // Finanzas 2: las deudas y lo que se les hace.
    'creditor': 'A quién se le debe',
    'originated_on': 'Empezó el',
    'last_four': 'Últimos 4 dígitos',
    'credit_limit_minor': 'Límite de crédito',
    'cut_day': 'Día de corte',
    'due_rule': 'Cuándo se paga',
    'due_days': 'Día o días para pagar',
    'first_paid': 'Ya estaba pagado el mes en que se registró',
    'payment_frequency': 'Cada cuánto se paga',
    'installment_minor': 'Cuánto cada vez',
    'first_due_on': 'Primer pago',
    'last_due_on': 'Último pago',
    'rate': 'Tasa anual',
    'cat': 'CAT',
    'reference': 'Referencia',
    'cancel_kind': 'Por qué se canceló',
    'debt': 'Deuda',
    'debt_role': 'Qué es en la deuda',
    'interest_minor': 'De eso, intereses',
  };

  /// Los verbos. Vocabulario **cerrado y corto** —los de `AuditAction`—, así que
  /// traducirlos entero es razonable y no promete nada que no se pueda cumplir.
  static const Map<String, String> _verbos = {
    'created': 'Creó',
    'updated': 'Cambió',
    'deleted': 'Borró',
    'granted': 'Concedió',
    'revoked': 'Retiró',
    'role_changed': 'Cambió el rol de',
    'enabled': 'Activó',
    'disabled': 'Desactivó',
    'initiated': 'Inició',
    'accepted': 'Aceptó',
    'cancelled': 'Canceló',
    'resent': 'Reenvió',
    'activated': 'Activó',
    'status_changed': 'Cambió el estado de',
    'replaced': 'Reemplazó',
    'corrected': 'Corrigió',
    'uploaded': 'Subió',
    'attached': 'Vinculó',
    'detached': 'Desvinculó',

    // M3. SIN ESTOS DOS, la pantalla mostraba «Closed» y «Reopened» — inglés en una
    // pantalla en español, porque el respaldo para un verbo que no está aquí es
    // humanizar el código tal cual. No es JSON, pero es igual de ilegible para quien
    // sólo quiere saber qué pasó.
    'closed': 'Cerró temporalmente',
    'reopened': 'Reabrió',

    // --- LOS QUE FALTABAN, y aquí están TODOS los de `AuditAction` --------
    //
    // ⚠️ ESTA LISTA ESTABA A MEDIAS Y SE COMPLETA EL 26-nov-2026. Faltaban quince, y
    // cuatro de ellos son los que C4 estrenó: el dueño vio «Secret updated» en la
    // bitácora del ensayo.
    //
    // 🔑 POR QUÉ VAN TODOS Y NO SÓLO LOS DE LOS MÓDULOS MUDADOS, que es la regla para
    // las CLAVES: un verbo no pertenece a una pantalla. `AuditAction` es un catálogo
    // CERRADO y corto, y esta pantalla muestra TODOS los hechos de la empresa, los
    // escriba el módulo que los escriba. Un campo sin pantalla no se puede nombrar sin
    // inventar su texto oficial; un verbo sí, porque el verbo es del hecho.
    'retired': 'Retiró de circulación',
    'purged': 'Borró definitivamente',
    'hired': 'Contrató',
    'terminated': 'Dio de baja',
    'rehired': 'Reingresó',
    'assignment_changed': 'Reasignó',
    'salary_changed': 'Ajustó',
    'invalidated': 'Invalidó',
    'viewed': 'Consultó',
    'voided': 'Anuló',
    'issued': 'Emitió',

    // LOS CUATRO DE C4. Son el respaldo: cuando el hecho es de un portal hay frase
    // propia —«Guardó la contraseña del portal Facturación»—, que es la que se lee. Estos
    // existen para que ningún camino los deje caer al inglés, y para que la prueba del
    // vocabulario los pueda recorrer.
    'secret_updated': 'Guardó la contraseña',
    'secret_cleared': 'Borró la contraseña',
    'secret_revealed': 'Mostró la contraseña',
    'secret_copied': 'Copió la contraseña',

    // Cobranza F1. También son el respaldo: el cobro tiene sus frases propias.
    'term_scheduled': 'Programó un cambio en',
    'notes_edited': 'Cambió las observaciones de',

    // Cobranza F2, sobre un documento de la agenda.
    'date_changed': 'Cambió una fecha de',
    'absence_added': 'Capturó una falta en',
    'absence_removed': 'Quitó una falta de',
    'adjusted': 'Ajustó el importe de',
    'recalculated': 'Volvió a calcular',
    'sent': 'Anotó el envío de',

    // Cobranza F4, sobre una cuenta por cobrar y su documento.
    'promise_set': 'Anotó una promesa de pago en',
    'promise_removed': 'Quitó la promesa de pago de',
    'days_released': 'Liberó los días de',

    // Cobranza F5, sobre una cuenta por cobrar.
    'payment_applied': 'Aplicó un pago a',
    'payment_removed': 'Quitó un pago de',

    // Cobranza F6, sobre un pago.
    'complement_registered': 'Registró el complemento de',
    'complement_cancelled': 'Canceló el complemento de',
  };

  static const Map<String, String> _roles = {
    'maestro': 'Maestro',
    'user': 'Usuario',
  };

  /// Los vocabularios de `kind`, **uno por entidad**.
  ///
  /// Antes había uno solo —el de los puestos— y servía para todas las entidades, así que
  /// un portal de facturación salía **«Billing»**. Separarlos por entidad es lo que
  /// impide, además, que un código de una entidad se traduzca con el nombre de otra.
  static const Map<String, Map<String, String>> _tiposPorEntidad = {
    'position': {'operativo': 'Operativo', 'administrativo': 'Administrativo'},

    // 🚫 LOS CUATRO TIPOS DE PORTAL VIENEN EN INGLÉS DEL SERVIDOR —`billing`,
    // `suppliers`, `payments`, `other`— y son los que el dueño vio sin traducir. Son los
    // mismos cuatro que el formulario de portales de la web ya dice en español; aquí
    // tienen que repetirse porque esto traduce **lo que quedó escrito en la bitácora**,
    // que sobrevive a cualquier cambio de pantalla.
    'client_portal': {
      'billing': 'Facturación',
      'suppliers': 'Proveedores',
      'payments': 'Pagos',
      'other': 'Otro',
    },

    'client_contact': {
      'comercial': 'Comercial',
      'operativo': 'Operativo',
      'cobranza': 'Cobranza',
    },

    'financial_account': {'banco': 'Cuenta bancaria', 'efectivo': 'Caja'},
    'debt': {
      'tarjeta': 'Tarjeta de crédito',
      'prestamo': 'Préstamo',
      'financiamiento': 'Financiamiento',
      'otro': 'Otro adeudo',
    },
  };

  /// Para qué sirve un archivo: los códigos de `purpose`.
  static const Map<String, String> _propositosDeArchivo = {
    'company.logo': 'Logotipo de la empresa',
    'client.logo': 'Logotipo del cliente',
    'client.document': 'Documento del cliente',
    'fiscal_entity.document': 'Documento de la entidad fiscal',
    'contract.document': 'Documento del contrato',
    'contract_amendment.document': 'Documento del convenio',
    'billing_document.pdf': 'Factura o recibo en PDF',
    'billing_document.xml': 'Factura en XML',
    'billing_document.support': 'Otro soporte',
    'payment.receipt': 'Comprobante de pago',
    'payment_complement.pdf': 'Complemento en PDF',
    'payment_complement.xml': 'Complemento en XML',
    'finance.receipt': 'Comprobante',
  };

  /// Vocabularios de valor que **sólo dependen de la clave**, no de la entidad.
  static const Map<String, Map<String, String>> _valoresPorClave = {
    // Finanzas 2: con las mismas palabras que los cuadros de las deudas.
    'due_rule': {
      'dia_fijo': 'Un día fijo del mes',
      'dias_despues': 'Unos días después del corte',
    },
    'payment_frequency': {
      'semanal': 'Cada semana',
      'quincenal': 'Cada quincena',
      'mensual': 'Cada mes',
      'anual': 'Cada año',
    },
    'cancel_kind': {
      'perdonada': 'Ya no se va a pagar',
      'error': 'Se registró por error',
    },
    'debt_role': {'cargo': 'Gasto con tarjeta', 'interes': 'Intereses o comisión', 'pago': 'Pago'},

    'pricing_mode': {
      'por_persona': 'Por persona',
      'total_mensual': 'Total mensual',
    },
    'tax_treatment': {'mas_iva': 'Más IVA', 'iva_incluido': 'IVA incluido'},
    'shift_period': {'diurno': 'Diurno', 'nocturno': 'Nocturno'},
    'schedule_style': {
      'hora_de_cambio': 'Hora de cambio',
      'semanal_precargada': 'Semanal precargada',
      'semanal_vacia': 'Semanal en blanco',
    },

    // LAS TRES SALIDAS DE LA VIGENTE al cancelar una programada (D-84). Se dicen con las
    // mismas palabras que la pantalla que las ofrece: si la bitácora las dijera de otro
    // modo, quien audite no sabría qué botón se apretó.
    'vigente_salida': {
      'sin_termino': 'Sigue cobrando sin fecha de término',
      'misma_fecha': 'Deja de cobrar el día que ya tenía',
      'otra_fecha': 'Otra fecha',
    },

    // Cobranza F1, con las palabras de su pantalla (`comercial/web/modelos/cobro.dart`).
    'document_type': {'cfdi': 'Factura (CFDI)', 'recibo_de_pago': 'Recibo de pago'},
    'grouping': {
      'por_servicio': 'No, sólo este servicio',
      'por_entidad_fiscal': 'Con los de la misma razón social',
      'por_cliente': 'Con todos los de este cliente',
      'manual': 'Se decide cada mes',
    },
    'payment_method': {
      'pue': 'PUE · En una sola exhibición',
      'ppd': 'PPD · En parcialidades o diferido',
      'no_aplica': 'No aplica',
    },
    'payment_form': {
      'transferencia': 'Transferencia',
      'efectivo': 'Efectivo',
      'cheque': 'Cheque',
      'tarjeta': 'Tarjeta',
      'otro': 'Otra forma',
    },

    // Etapa 15: los cinco colores de los documentos, con los nombres del selector de
    // «Tus documentos» (`organizacion/web/modelos/color_de_documentos.dart`). Sin esto,
    // `ambar` saldría «Ambar», sin su acento.
    'document_color': {
      'marino': 'Marino',
      'verde': 'Verde',
      'vino': 'Vino',
      'grafito': 'Grafito',
      'ambar': 'Ámbar',
    },

    // Finanzas 1: para qué sirve una categoría.
    'applies_to': {
      'ingreso': 'Ingresos',
      'egreso': 'Egresos',
      'ambos': 'Ingresos y egresos',
    },
  };

  /// Los dos valores de `operational_status`. **Dos, no tres**: una sucursal cerrada
  /// para siempre se marca inactiva, que es otra columna.
  static const Map<String, String> _estadosOperativos = {
    'operando': 'Operando',
    'cerrada_temporalmente': 'Cerrada temporalmente',
  };

  // =========================================================================
  // JSON, que no sale de aquí
  // =========================================================================

  /// Decodifica un lado del registro. **Un texto ilegible devuelve un mapa vacío**, no
  /// una excepción y no el texto: ningún camino de esta clase deja escapar el JSON.
  static Map<String, Object?> _mapa(String? json) => _mapaONulo(json) ?? const {};

  static Map<String, Object?>? _mapaONulo(String? json) {
    if (json == null || json.trim().isEmpty) return const {};

    try {
      final decodificado = jsonDecode(json);
      return decodificado is Map<String, Object?> ? decodificado : null;
    } on FormatException {
      return null;
    }
  }

  static String? _texto(Object? valor) {
    if (valor is! String) return null;
    final limpio = valor.trim();
    return limpio.isEmpty ? null : limpio;
  }

  /// Igualdad para decidir si un campo cambió. **Compara el texto**, porque el JSON
  /// puede traer `1` donde antes había `1.0` y eso no es un cambio que nadie quiera
  /// leer.
  static bool _mismoValor(Object? a, Object? b) =>
      a == b || (a != null && b != null && a.toString() == b.toString());
}

// ===========================================================================
// Cómo se nombra cada objeto auditado
// ===========================================================================

/// El sustantivo de una entidad, **con su artículo**, para poder escribir una frase.
///
/// El género hace falta: «la sucursal», «el área». Sin él saldría «el sucursal», que
/// es justo la clase de detalle que hace que una pantalla parezca traducida a máquina.
class _ObjetoDeAuditoria {
  const _ObjetoDeAuditoria(this.determinado, this.indeterminado);

  /// «el área», «la sucursal». Para cuando hay nombre: «Creó el área Monitoreo».
  final String determinado;

  /// «un área», «una sucursal». Para cuando el registro no trae nombre.
  final String indeterminado;

  static _ObjetoDeAuditoria de(String tipoDeEntidad) =>
      _conocidos[tipoDeEntidad] ?? _desconocido(tipoDeEntidad);

  /// **Están TODAS las de `AuditEntityType`**, que es un catálogo cerrado.
  ///
  /// ⚠️ **ESTABAN TRECE DE CINCUENTA Y TRES, y se completó el 26-nov-2026.** El dueño vio
  /// en la bitácora del ensayo «Vinculó un registro de tipo Client logo»: medio inglés en
  /// una pantalla en español, salido del respaldo de abajo.
  ///
  /// 🔑 **Por qué van todas y no sólo las de los módulos mudados** —que es la regla para
  /// las claves—: esta pantalla muestra **todos** los hechos de la empresa, los escriba el
  /// módulo que los escriba, y el sustantivo de una entidad no es «el texto oficial de un
  /// campo» que haya que esperar a que su pantalla exista. Es cómo se llama la cosa.
  static const Map<String, _ObjetoDeAuditoria> _conocidos = {
    // --- Plataforma y organización ----------------------------------------
    'organization': _ObjetoDeAuditoria('la organización', 'la organización'),
    'organization_membership': _ObjetoDeAuditoria(
      'la membresía de',
      'una membresía',
    ),
    'organization_membership_permission': _ObjetoDeAuditoria(
      'el permiso de organización',
      'un permiso de organización',
    ),
    'organization_ownership_transfer': _ObjetoDeAuditoria(
      'la transferencia de propiedad',
      'una transferencia de propiedad',
    ),
    'platform_invitation': _ObjetoDeAuditoria('la invitación', 'una invitación'),

    // --- Suscripción (lo que se ve desde Console) --------------------------
    'subscription': _ObjetoDeAuditoria(
      'la línea de suscripción',
      'una línea de suscripción',
    ),
    'subscription_extra': _ObjetoDeAuditoria('el adicional', 'un adicional'),
    'subscription_line_activation': _ObjetoDeAuditoria(
      'la activación de la línea',
      'una activación de línea',
    ),
    'subscription_discount': _ObjetoDeAuditoria('el descuento', 'un descuento'),

    // --- Empresa -----------------------------------------------------------
    'company': _ObjetoDeAuditoria('la empresa', 'la empresa'),
    'company_access': _ObjetoDeAuditoria('el acceso de', 'un acceso'),
    'company_access_permission': _ObjetoDeAuditoria('el permiso', 'un permiso'),
    'company_invitation': _ObjetoDeAuditoria('la invitación de', 'una invitación'),
    'company_module': _ObjetoDeAuditoria('el módulo', 'un módulo'),

    // --- Archivos ----------------------------------------------------------
    //
    // EL ARCHIVO Y SU VÍNCULO SON DOS ENTIDADES, y por eso son dos frases: es lo que
    // permite que la traza distinga «se subió un archivo» de «se cambió el logotipo».
    'file': _ObjetoDeAuditoria('el archivo', 'un archivo'),
    'company_file_slot': _ObjetoDeAuditoria(
      'el archivo de la empresa',
      'un archivo de la empresa',
    ),

    // --- Estructura --------------------------------------------------------
    'area': _ObjetoDeAuditoria('el área', 'un área'),
    'position': _ObjetoDeAuditoria('el puesto', 'un puesto'),
    'branch': _ObjetoDeAuditoria('la sucursal', 'una sucursal'),
    'branch_type': _ObjetoDeAuditoria('el tipo de sucursal', 'un tipo de sucursal'),

    // --- Personal ----------------------------------------------------------
    'person': _ObjetoDeAuditoria('a la persona', 'una persona'),
    'person_address': _ObjetoDeAuditoria(
      'el domicilio de la persona',
      'un domicilio de persona',
    ),
    'employee': _ObjetoDeAuditoria('al empleado', 'un empleado'),
    'employee_assignment': _ObjetoDeAuditoria('la asignación de', 'una asignación'),
    'employment_period': _ObjetoDeAuditoria('el periodo laboral', 'un periodo laboral'),
    'assignment_salary_term': _ObjetoDeAuditoria(
      'el tramo de sueldo',
      'un tramo de sueldo',
    ),
    'employee_photo': _ObjetoDeAuditoria(
      'la fotografía del empleado',
      'una fotografía de empleado',
    ),
    'employee_document': _ObjetoDeAuditoria(
      'el documento del empleado',
      'un documento de empleado',
    ),
    'employee_professional_profile': _ObjetoDeAuditoria(
      'el perfil profesional de',
      'un perfil profesional',
    ),
    'employee_evaluation': _ObjetoDeAuditoria('la evaluación de', 'una evaluación'),
    'employee_evaluation_file': _ObjetoDeAuditoria(
      'el archivo de la evaluación',
      'un archivo de evaluación',
    ),
    'employee_banking': _ObjetoDeAuditoria(
      'los datos bancarios de',
      'unos datos bancarios',
    ),
    'employee_technical_sheet': _ObjetoDeAuditoria(
      'la ficha técnica de',
      'una ficha técnica',
    ),

    // --- Comercial: cliente ------------------------------------------------
    'client': _ObjetoDeAuditoria('al cliente', 'un cliente'),
    'client_address': _ObjetoDeAuditoria(
      'el domicilio del cliente',
      'un domicilio de cliente',
    ),
    'client_contact': _ObjetoDeAuditoria('el contacto', 'un contacto'),

    // LA RAZÓN SOCIAL NO ES EL CLIENTE —`Client != FiscalEntity`—, y la frase lo dice:
    // llamarla «el cliente» colapsaría en la bitácora la frontera que el diseño levanta.
    'fiscal_entity': _ObjetoDeAuditoria('la entidad fiscal', 'una entidad fiscal'),
    'fiscal_entity_address': _ObjetoDeAuditoria(
      'el domicilio de la entidad fiscal',
      'un domicilio de entidad fiscal',
    ),
    'client_portal': _ObjetoDeAuditoria('el portal', 'un portal'),
    'client_logo': _ObjetoDeAuditoria(
      'el logotipo del cliente',
      'un logotipo de cliente',
    ),
    'client_document': _ObjetoDeAuditoria(
      'el documento del cliente',
      'un documento de cliente',
    ),
    'fiscal_entity_document': _ObjetoDeAuditoria(
      'el documento de la entidad fiscal',
      'un documento de entidad fiscal',
    ),

    // --- Comercial: servicio -----------------------------------------------
    //
    // 🚫 EL SERVICIO DE UNA EMPRESA NO ES EL SERVICIO PROFESIONAL DEL CATÁLOGO, y son dos
    // entradas distintas por eso: `service` es el destino operativo y `service_type` es la
    // clase de trabajo que se presta.
    'service': _ObjetoDeAuditoria('el servicio', 'un servicio'),
    'service_address': _ObjetoDeAuditoria(
      'el domicilio del servicio',
      'un domicilio de servicio',
    ),
    'service_type': _ObjetoDeAuditoria('el tipo de servicio', 'un tipo de servicio'),
    'shift_modality': _ObjetoDeAuditoria(
      'la modalidad de turno',
      'una modalidad de turno',
    ),
    'service_commercial_line': _ObjetoDeAuditoria(
      'la línea comercial',
      'una línea comercial',
    ),
    'commercial_line_term': _ObjetoDeAuditoria(
      'la condición comercial',
      'una condición comercial',
    ),
    'commercial_line_salary_reference': _ObjetoDeAuditoria(
      'el sueldo de referencia de',
      'un sueldo de referencia',
    ),

    // --- Comercial: contrato -----------------------------------------------
    'contract': _ObjetoDeAuditoria('el contrato', 'un contrato'),
    'contract_service': _ObjetoDeAuditoria(
      'el servicio del contrato',
      'un servicio del contrato',
    ),
    'contract_amendment': _ObjetoDeAuditoria(
      'el convenio modificatorio',
      'un convenio modificatorio',
    ),
    'contract_document': _ObjetoDeAuditoria(
      'el documento del contrato',
      'un documento del contrato',
    ),
    'contract_amendment_document': _ObjetoDeAuditoria(
      'el documento del convenio',
      'un documento del convenio',
    ),

    // --- Cobranza ----------------------------------------------------------
    'billing_configuration': _ObjetoDeAuditoria(
      'la forma de cobro del servicio',
      'una forma de cobro',
    ),
    'company_bank_account': _ObjetoDeAuditoria(
      'la cuenta bancaria',
      'una cuenta bancaria',
    ),
    'billing_document': _ObjetoDeAuditoria('el documento', 'un documento'),
    'receivable': _ObjetoDeAuditoria('la cuenta por cobrar', 'una cuenta por cobrar'),
    'payment': _ObjetoDeAuditoria('el pago', 'un pago'),
    'payment_complement': _ObjetoDeAuditoria(
      'el complemento de pago',
      'un complemento de pago',
    ),
    'holiday': _ObjetoDeAuditoria('el día festivo', 'un día festivo'),

    // --- Finanzas ------------------------------------------------------------
    'financial_account': _ObjetoDeAuditoria('la cuenta', 'una cuenta'),
    'financial_category': _ObjetoDeAuditoria('la categoría', 'una categoría'),
    'cash_inflow': _ObjetoDeAuditoria('el ingreso', 'un ingreso'),
    'cash_outflow': _ObjetoDeAuditoria('el egreso', 'un egreso'),
    'account_transfer': _ObjetoDeAuditoria('la transferencia', 'una transferencia'),
    'debt': _ObjetoDeAuditoria('la deuda', 'una deuda'),

    // --- Personal y nómina (etapas 7 y 8) ----------------------------------------
    // INICIO 13A — «Lo último que pasó» las enseñó: salían «un registro de tipo Service event».
    'overtime': _ObjetoDeAuditoria('el tiempo extra', 'un tiempo extra'),
    'employee_deduction': _ObjetoDeAuditoria('el descuento', 'un descuento'),
    'payroll': _ObjetoDeAuditoria('la nómina', 'una nómina'),
    'payroll_calendar': _ObjetoDeAuditoria('el calendario de pago', 'un calendario de pago'),
    'payroll_payment': _ObjetoDeAuditoria('el pago de nómina', 'un pago de nómina'),

    // --- Activos (etapa 9) ---------------------------------------------------------
    'asset': _ObjetoDeAuditoria('el activo', 'un activo'),
    'asset_type': _ObjetoDeAuditoria('el tipo de activo', 'un tipo de activo'),
    'asset_receipt': _ObjetoDeAuditoria('el resguardo', 'un resguardo'),
    'asset_settings': _ObjetoDeAuditoria('los ajustes de activos', 'los ajustes de activos'),

    // --- Compras e inventario (etapa 10) ------------------------------------------
    'purchase': _ObjetoDeAuditoria('la compra', 'una compra'),
    'inventory_item': _ObjetoDeAuditoria('el artículo', 'un artículo'),
    'inventory_category': _ObjetoDeAuditoria('la categoría de inventario', 'una categoría de inventario'),
    'inventory_count': _ObjetoDeAuditoria('el conteo', 'un conteo'),
    'inventory_delivery': _ObjetoDeAuditoria('la entrega', 'una entrega'),
    'inventory_package': _ObjetoDeAuditoria('el paquete', 'un paquete'),
    'inventory_settings': _ObjetoDeAuditoria('los ajustes de inventario', 'los ajustes de inventario'),

    // --- Eventos (etapa 12) --------------------------------------------------------
    'service_event': _ObjetoDeAuditoria('el evento', 'un evento'),
  };

  /// Una entidad que todavía no tiene frase. **Se nombra legible, nunca con su código
  /// crudo**: `subscription_extra` sale «el registro de tipo Subscription extra».
  ///
  /// Es fea a propósito — es la señal visible de que falta traducirla— y sigue siendo
  /// infinitamente mejor que esconder la fila.
  static _ObjetoDeAuditoria _desconocido(String tipoDeEntidad) {
    final legible = AuditoriaLegible.etiquetaDe(tipoDeEntidad);

    return _ObjetoDeAuditoria(
      'el registro de tipo $legible,',
      'un registro de tipo $legible',
    );
  }
}

// ===========================================================================
// Lo que la pantalla pinta
// ===========================================================================

/// Un campo del detalle, ya en español.
///
/// Con [antes] y [despues] es un cambio y se lee «Nombre: Monitoreo → Monitoreo
/// central». Con sólo uno de los dos es un valor, de un alta o de una baja.
class CampoLegible {
  const CampoLegible({required this.etiqueta, this.antes, this.despues});

  final String etiqueta;
  final ValorLegible? antes;
  final ValorLegible? despues;

  bool get esCambio => antes != null && despues != null;
}

/// Cómo se pinta un valor. El widget decide la forma; aquí se decide **qué es**.
enum FormaDeValor {
  texto,

  /// Un estado: chip con color e ícono.
  estado,

  /// Una fecha ya formateada como `18/oct/2026`.
  fecha,
}

class ValorLegible {
  const ValorLegible._(this.texto, this.forma, {this.estadoCrudo});

  factory ValorLegible.texto(String texto) =>
      ValorLegible._(texto, FormaDeValor.texto);

  factory ValorLegible.fecha(String texto) =>
      ValorLegible._(texto, FormaDeValor.fecha);

  /// Un estado. Guarda **el código crudo además del texto** porque el color y el ícono
  /// se eligen por el código, no por la traducción.
  factory ValorLegible.estado(String codigo) => ValorLegible._(
    _estados[codigo] ?? AuditoriaLegible.etiquetaDe(codigo),
    FormaDeValor.estado,
    estadoCrudo: codigo,
  );

  final String texto;
  final FormaDeValor forma;
  final String? estadoCrudo;

  /// **Todos los códigos de estado que el servidor escribe en `status`.**
  ///
  /// ⚠️ **Faltaban ocho, y el dueño los vio el 26-nov-2026**: al terminar un cliente la
  /// bitácora decía «Active → Terminated», en inglés, porque el respaldo de esta tabla es
  /// humanizar el código. Son dos vocabularios en una sola tabla —unos en español y otros
  /// en inglés— y no es un descuido: las tablas de la estructura nacieron con códigos en
  /// español y las de Comercial en inglés. **Los códigos no se tocan** —están en la base y
  /// en los contratos HTTP—; lo que se arregla es cómo se dicen.
  static const Map<String, String> _estados = {
    // Estructura, accesos y módulos: códigos en español.
    'activa': 'Activa',
    'inactiva': 'Inactiva',
    'revocada': 'Revocada',

    // Una invitación (E5). `revoked` es la que alguien canceló.
    'pending': 'Por aceptar',
    'accepted': 'Aceptada',
    'revoked': 'Cancelada',

    // Cliente, servicio y contrato.
    'active': 'Activo',
    'suspended': 'Suspendido',
    'terminated': 'Terminado',
    'draft': 'Borrador',

    // Entidad fiscal y portal: se retiran de circulación, no se borran.
    'archived': 'Archivado',

    // Una línea comercial retirada.
    'retired': 'Retirada',

    // Un documento de la agenda.
    'pendiente': 'Pendiente',
    'en_preparacion': 'En preparación',
    'no_requerido': 'No se requiere',
    'cancelado': 'Cancelado',

    // El vínculo de un archivo o de un servicio con su contrato. 🚫 «Sustituido» y
    // «Desvinculado» NO son lo mismo y la traza tiene que distinguirlos: al primero lo
    // reemplazó otro archivo, al segundo lo quitó alguien.
    'vigente': 'Vigente',
    'sustituido': 'Sustituido',
    'desvinculado': 'Desvinculado',
  };
}

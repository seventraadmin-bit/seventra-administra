/// El CONTRATO y lo que cuelga de él, tal como los devuelve el servidor.
///
/// ## Qué es un Contrato, y qué NO es
///
/// Es **el papel**: el instrumento jurídico con su folio `CTR`, su firma, su vigencia, sus
/// convenios modificatorios y la cadena de renovaciones. 🚫 **`Contrato != Servicio`**: el
/// servicio es lo que se opera y se cobra, el contrato es el documento que lo respalda. Un
/// contrato puede cubrir **varios** servicios, y un servicio puede estar cubierto por
/// **varios** contratos a lo largo del tiempo —consecutivos—.
///
/// ⚠️ **Los códigos de estatus y de condición temporal se leen de la instantánea del
/// contrato con el servidor, no de memoria.** La condición temporal de un **servicio** viaja
/// como `inforce` y la de un **contrato** como `in_force`: dos cadenas que parecen la misma
/// hasta que una pantalla se queda sin insignia y nadie sabe por qué.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import 'condicion_comercial.dart' show CondicionComercial, LineaComercial;
import 'servicio.dart' show Servicio;

/// El estatus de un contrato. Tres, y la lista es cerrada.
///
/// 🚫 **No es lo mismo que [CondicionTemporalDeContrato]:** el estatus lo decide una
/// persona —activar, terminar— y la condición temporal la decide **el calendario**. Un
/// contrato `activo` puede estar `vencido`.
enum EstatusDeContrato {
  borrador('draft', 'Borrador'),
  activo('active', 'Activo'),
  terminado('terminated', 'Terminado');

  const EstatusDeContrato(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstatusDeContrato? deCodigo(String? codigo) {
    if (codigo == null) return null;

    for (final e in values) {
      if (e.codigo == codigo) return e;
    }

    return null;
  }
}

/// La condición temporal de un contrato, **tal como la deriva el servidor**.
///
/// Son cinco y la lista está cerrada: el `switch` de `insigniaDeContrato` **no lleva
/// comodín**, así que un miembro nuevo rompe la compilación en vez de caer en una rama
/// genérica.
enum CondicionTemporalDeContrato {
  borrador('draft', 'Borrador'),
  proxima('upcoming', 'Próximo'),
  vigente('in_force', 'Vigente'),
  vencida('expired', 'Vencido'),
  terminada('terminated', 'Terminado');

  const CondicionTemporalDeContrato(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static CondicionTemporalDeContrato? deCodigo(String? codigo) {
    if (codigo == null) return null;

    for (final c in values) {
      if (c.codigo == codigo) return c;
    }

    return null;
  }
}

/// Un contrato, con las tres derivaciones que el servidor resuelve por él.
class Contrato {
  const Contrato({
    required this.id,
    required this.clienteId,
    required this.codigo,
    required this.titulo,
    required this.estatusCrudo,
    required this.condicionTemporalCruda,
    required this.firma,
    required this.inicio,
    required this.finPactado,
    required this.finEfectivo,
    required this.fechaDeAviso,
    required this.diasDeAviso,
    required this.renovacionAutomatica,
    required this.terminadoEn,
    required this.motivoDeTerminacion,
    required this.renuevaAlContratoId,
    required this.sucesorId,
    required this.folioDelSucesor,
    required this.observaciones,
    required this.actualizadoEn,
  });

  factory Contrato.deJson(Map<String, dynamic> json) => Contrato(
    id: json['id'] as String,
    clienteId: json['clientId'] as String,
    codigo: json['code'] as String,
    titulo: json['title'] as String,
    estatusCrudo: json['status'] as String,
    condicionTemporalCruda: json['temporalCondition'] as String,
    firma: DiaDeNegocio.deTexto(json['signedOn'] as String?),
    inicio: DiaDeNegocio.deTexto(json['startsOn'] as String?),
    finPactado: DiaDeNegocio.deTexto(json['endsOn'] as String?),
    finEfectivo: DiaDeNegocio.deTexto(json['effectiveEndDate'] as String?),
    fechaDeAviso: DiaDeNegocio.deTexto(json['noticeDate'] as String?),
    diasDeAviso: json['noticeDays'] as int?,
    renovacionAutomatica: json['autoRenew'] as bool? ?? false,
    terminadoEn: DiaDeNegocio.deTexto(json['terminatedOn'] as String?),
    motivoDeTerminacion: json['terminationReason'] as String?,
    renuevaAlContratoId: json['renewsContractId'] as String?,
    sucesorId: json['renewedByContractId'] as String?,
    folioDelSucesor: json['renewedByContractCode'] as String?,
    observaciones: json['notes'] as String?,
    actualizadoEn: DateTime.parse(json['updatedAt'] as String),
  );

  final String id;

  /// El cliente del contrato. **Inmutable**: no viaja en ningún `PATCH`.
  final String clienteId;

  /// `CTR-000001`. Lo asigna el servidor y es inmutable.
  final String codigo;

  final String titulo;

  /// El código crudo del servidor. [estatus] lo traduce.
  ///
  /// ⚠️ **Se guarda crudo y no un `enum`**, igual que en [Servicio]: un valor que esta
  /// build no conozca sería una excepción al leer la lista, o peor, una rama genérica que
  /// enseñaría como activo lo que no lo está.
  final String estatusCrudo;

  /// El código crudo de la condición temporal. [condicionTemporal] lo traduce.
  final String condicionTemporalCruda;

  /// Obligatorias para activar, así que un contrato activo las tiene las dos.
  final DiaDeNegocio? firma;
  final DiaDeNegocio? inicio;

  /// El fin **pactado** en el papel. Un convenio **no lo sobrescribe**.
  final DiaDeNegocio? finPactado;

  /// El fin **efectivo**: el pactado, movido por los convenios y por la terminación.
  ///
  /// 🚫 **Lo deriva la base y la pantalla NO lo recalcula.** Es lo que se enseña y lo que
  /// decide la insignia; [finPactado] es el dato histórico del papel.
  final DiaDeNegocio? finEfectivo;

  /// El día en que toca avisar: el fin efectivo menos [diasDeAviso]. Derivada.
  final DiaDeNegocio? fechaDeAviso;

  final int? diasDeAviso;
  final bool renovacionAutomatica;

  final DiaDeNegocio? terminadoEn;
  final String? motivoDeTerminacion;

  /// El contrato al que **éste** renueva, si lo hay. Se fija al crear y es inmutable.
  final String? renuevaAlContratoId;

  /// El contrato que renueva a **éste**, y su folio.
  ///
  /// ⚠️ **No viajan mientras el sucesor es un borrador**, así que un nulo aquí significa
  /// «todavía no hay renovación firmada», no «no existe ninguna captura».
  final String? sucesorId;
  final String? folioDelSucesor;

  final String? observaciones;
  final DateTime actualizadoEn;

  EstatusDeContrato? get estatus => EstatusDeContrato.deCodigo(estatusCrudo);

  CondicionTemporalDeContrato? get condicionTemporal =>
      CondicionTemporalDeContrato.deCodigo(condicionTemporalCruda);

  bool get esBorrador => estatusCrudo == EstatusDeContrato.borrador.codigo;

  /// Si **este** contrato es una renovación de otro. Lo que habilita «Renovar».
  bool get esRenovacion => renuevaAlContratoId != null;

  /// **LA FECHA EN QUE ESTE CONTRATO VA A TERMINAR, cuando ya está decidida y todavía no
  /// llega.** Nula en cualquier otro caso.
  ///
  /// ## De dónde sale — decisión del dueño del 10-dic-2026
  ///
  /// Terminar **acepta una fecha futura**: «el cliente avisa hoy y se va a fin de mes, sin
  /// hacer convenio». Hasta esa fecha el contrato **sigue cubriendo**, así que el servidor lo
  /// devuelve con condición temporal **vigente** — y eso es correcto para la cobertura.
  ///
  /// 🚫 **PERO NO PARA LO QUE LA PANTALLA ACONSEJA.** La insignia decía «**Vence en 16
  /// días**» y el dueño lo paró el mismo día: «**vence» se lee como «hay que renovar o
  /// avisar**», y aquí ya nadie va a renovar nada — la decisión está tomada. Así que en este
  /// estado la insignia dice «**Termina el …**», el aviso del plazo **calla** y el menú **no
  /// ofrece renovar**.
  ///
  /// ## ⚠️ POR QUÉ AQUÍ SÍ SE MIRAN DOS EJES
  ///
  /// La insignia de un servicio aprendió a **no** cruzar estatus y condición temporal, porque
  /// `condicionTemporal` ya traía `terminada` como valor suyo. **Este caso es la excepción, y
  /// no por descuido:** es justo el estado en que los dos ejes dicen cosas distintas y las dos
  /// son ciertas —**el estatus dice que alguien ya decidió que se acaba**, y el calendario dice
  /// que **todavía cubre**—. Colapsarlos perdería una de las dos.
  ///
  /// 🔑 **Y VIVE AQUÍ, UNA VEZ, porque lo leen TRES pantallas** —la insignia, el aviso del
  /// plazo y el menú de la fila—: con una copia por sitio, el día que la frontera cambie, dos
  /// de los tres seguirían ofreciendo renovar.
  DiaDeNegocio? terminacionPendiente(DiaDeNegocio hoy) {
    if (estatus != EstatusDeContrato.terminado) return null;

    final cuando = terminadoEn;

    // INCLUSIVO: el último día todavía rige, así que ese día dice «Termina hoy» y no
    // «Terminado». Es la misma frontera que el servidor usa para la condición temporal, y
    // las dos tienen que mover a la vez.
    if (cuando == null || cuando.diasDesde(hoy) < 0) return null;

    // 🚫 **Y LA TERCERA CONDICIÓN, QUE AQUÍ FALTABA: UN CONTRATO CANCELADO NUNCA RIGE.** Lo
    // cazó el dueño el 10-dic-2026 leyendo la regla: CTR-000001 empieza el 31-dic y al
    // cancelarlo hoy queda con `terminated_on = 30-dic`, que **es futuro**, así que con dos
    // condiciones esto devolvía la fecha y la insignia decía «**Termina el 30/dic/2026**» —
    // como si fuera a cubrir hasta entonces—.
    //
    // 🔑 **EL SERVIDOR YA TENÍA LAS TRES**, y es la misma: la terminación cuenta como
    // «pendiente» sólo si cae **dentro de la vida** del contrato. Las dos mitades tienen que
    // decir lo mismo o la pantalla contradice a la condición temporal que recibe.
    if (canceladoAntesDeEmpezar) return null;

    return cuando;
  }

  /// **¿ESTE CONTRATO SE CANCELÓ ANTES DE EMPEZAR?** O sea: nunca rigió ni un día.
  ///
  /// 🔑 **Se mide con sus dos fechas y no con un estado propio**, porque no existe: cancelar
  /// deja el contrato **terminado**, y la única señal de que nunca rigió es que su terminación
  /// caiga **antes** de su inicio — que es lo que la 0071 hizo representable.
  ///
  /// ⚠️ **Sin esto la insignia diría «Terminó el 30/dic/2026»**, que suena a que operó y se
  /// acabó. Nunca operó.
  bool get canceladoAntesDeEmpezar {
    if (estatus != EstatusDeContrato.terminado) return false;

    final cuando = terminadoEn;
    final arranque = inicio;

    if (cuando == null || arranque == null) return false;

    return cuando.diasDesde(arranque) < 0;
  }
}

/// El estatus de un vínculo entre un contrato y un servicio.
enum EstatusDelVinculo {
  vigente('vigente', 'Vigente'),
  desvinculado('desvinculado', 'Desvinculado');

  const EstatusDelVinculo(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static EstatusDelVinculo? deCodigo(String? codigo) {
    if (codigo == null) return null;

    for (final e in values) {
      if (e.codigo == codigo) return e;
    }

    return null;
  }
}

/// La cobertura: qué servicio cubre un contrato, y hasta cuándo lo cubrió.
///
/// ⚠️ **Desvincular NO borra la fila**, la cierra: saber qué cubrió un contrato y hasta
/// cuándo es justo lo que se le pregunta después.
class VinculoDeServicio {
  const VinculoDeServicio({
    required this.id,
    required this.contratoId,
    required this.servicioId,
    required this.estatusCrudo,
    required this.vigente,
    required this.vinculadoEn,
    required this.desvinculadoEn,
  });

  factory VinculoDeServicio.deJson(Map<String, dynamic> json) => VinculoDeServicio(
    id: json['id'] as String,
    contratoId: json['contractId'] as String,
    servicioId: json['serviceId'] as String,
    estatusCrudo: json['status'] as String,
    // LO DICE EL SERVIDOR Y NO SE DEDUCE DEL CÓDIGO: una derivación propia sería una
    // segunda definición de lo mismo.
    vigente: json['isCurrent'] as bool? ?? false,
    vinculadoEn: DateTime.parse(json['linkedAt'] as String),
    desvinculadoEn: json['unlinkedAt'] == null
        ? null
        : DateTime.parse(json['unlinkedAt'] as String),
  );

  final String id;
  final String contratoId;
  final String servicioId;
  final String estatusCrudo;
  final bool vigente;
  final DateTime vinculadoEn;
  final DateTime? desvinculadoEn;

  EstatusDelVinculo? get estatus => EstatusDelVinculo.deCodigo(estatusCrudo);
}

/// Un convenio modificatorio. **Append-only**: no se modifica ni se borra.
///
/// Un convenio firmado es un hecho; se corrige registrando **otro posterior** cuya fecha
/// efectiva lo desplace. Por eso no tiene estatus.
class ConvenioModificatorio {
  const ConvenioModificatorio({
    required this.id,
    required this.contratoId,
    required this.secuencia,
    required this.tipo,
    required this.titulo,
    required this.firma,
    required this.efectoDesde,
    required this.resumen,
    required this.nuevoFin,
    required this.creadoEn,
  });

  factory ConvenioModificatorio.deJson(Map<String, dynamic> json) => ConvenioModificatorio(
    id: json['id'] as String,
    contratoId: json['contractId'] as String,
    secuencia: json['sequence'] as int,
    tipo: json['kind'] as String,
    titulo: json['title'] as String,
    firma: DiaDeNegocio.deTexto(json['signedOn'] as String?),
    efectoDesde: DiaDeNegocio.deTexto(json['effectiveOn'] as String?),
    resumen: json['summary'] as String?,
    nuevoFin: DiaDeNegocio.deTexto(json['newEndsOn'] as String?),
    creadoEn: DateTime.parse(json['createdAt'] as String),
  );

  final String id;
  final String contratoId;

  /// `1`, `2`, `3`… La asigna el servidor bajo el bloqueo del contrato.
  final int secuencia;

  /// El tipo tal como viaja: `prorroga`, `renovacion`… **Crudo a propósito**, por lo mismo
  /// que el estatus del contrato.
  final String tipo;

  final String titulo;
  final DiaDeNegocio? firma;
  final DiaDeNegocio? efectoDesde;
  final String? resumen;

  /// El fin que este convenio le pone al contrato, si lo mueve.
  final DiaDeNegocio? nuevoFin;

  final DateTime creadoEn;

  /// El convenio que escribe una renovación al acortar al contrato anterior.
  bool get esDeRenovacion => tipo == 'renovacion';
}

/// Por qué un servicio cubierto **no se renovó**. Lista cerrada.
enum MotivoDelAvisoDeRenovacion {
  /// El servicio **no tiene término**, así que la renovación **no se lo pone**: ponerle el
  /// del contrato le quitaría vida. Sus precios sí se renuevan.
  sinTermino(
    'sin_termino',
    'No tiene fecha de término, así que su vigencia no se movió. Sus precios sí se '
        'renovaron.',
  ),

  /// El servicio **no tiene ninguna línea que cobre**, así que no hay precio que renovar.
  sinLineasQueCobren(
    'sin_lineas_que_cobren',
    'No tiene ninguna línea que cobre, así que no hubo precios que renovar.',
  );

  const MotivoDelAvisoDeRenovacion(this.codigo, this.enPantalla);

  final String codigo;

  /// Lo que se le dice a quien renovó. **Una ausencia que no se explica es la que acaba
  /// en una llamada preguntando por qué no se cobró.**
  final String enPantalla;

  static MotivoDelAvisoDeRenovacion? deCodigo(String? codigo) {
    if (codigo == null) return null;

    for (final m in values) {
      if (m.codigo == codigo) return m;
    }

    return null;
  }
}

/// Un servicio cubierto que la renovación no renovó, **nombrado**.
class AvisoDeRenovacion {
  const AvisoDeRenovacion({
    required this.servicioId,
    required this.nombreDelServicio,
    required this.motivoCrudo,
  });

  factory AvisoDeRenovacion.deJson(Map<String, dynamic> json) => AvisoDeRenovacion(
    servicioId: json['serviceId'] as String,
    nombreDelServicio: json['serviceName'] as String,
    motivoCrudo: json['kind'] as String,
  );

  final String servicioId;
  final String nombreDelServicio;
  final String motivoCrudo;

  MotivoDelAvisoDeRenovacion? get motivo =>
      MotivoDelAvisoDeRenovacion.deCodigo(motivoCrudo);
}

/// Un servicio renovado: cómo quedó, sus condiciones nuevas y **las líneas que se dieron
/// de baja**.
///
/// ⚠️ Es **la misma forma** que devuelve renovar un servicio por su cuenta, así que la
/// pantalla que sabe leer una renovación sabe leer las N de un contrato.
class ServicioRenovado {
  const ServicioRenovado({
    required this.servicio,
    required this.condiciones,
    required this.lineasDadasDeBaja,
  });

  factory ServicioRenovado.deJson(Map<String, dynamic> json) => ServicioRenovado(
    servicio: Servicio.deJson(json['service'] as Map<String, dynamic>),
    condiciones: [
      for (final t in (json['terms'] as List? ?? const []))
        CondicionComercial.deJson(t as Map<String, dynamic>),
    ],
    // LAS BAJAS VIAJAN APARTE PORQUE SON UNA AUSENCIA: «esta línea no tiene condición
    // nueva» no se puede leer de una lista de condiciones.
    lineasDadasDeBaja: [
      for (final l in (json['terminated'] as List? ?? const []))
        LineaComercial.deJson(l as Map<String, dynamic>),
    ],
  );

  final Servicio servicio;
  final List<CondicionComercial> condiciones;
  final List<LineaComercial> lineasDadasDeBaja;
}

/// Cómo quedó la renovación de un contrato: el contrato **ya activo**, los servicios
/// renovados y los avisos de los que no se renovaron.
class RenovacionDeContrato {
  const RenovacionDeContrato({
    required this.contrato,
    required this.servicios,
    required this.avisos,
  });

  factory RenovacionDeContrato.deJson(Map<String, dynamic> json) => RenovacionDeContrato(
    contrato: Contrato.deJson(json['contract'] as Map<String, dynamic>),
    servicios: [
      for (final s in (json['services'] as List? ?? const []))
        ServicioRenovado.deJson(s as Map<String, dynamic>),
    ],
    avisos: [
      for (final a in (json['notices'] as List? ?? const []))
        AvisoDeRenovacion.deJson(a as Map<String, dynamic>),
    ],
  );

  final Contrato contrato;
  final List<ServicioRenovado> servicios;
  final List<AvisoDeRenovacion> avisos;
}

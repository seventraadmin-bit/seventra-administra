/// **LO QUE EL ASISTENTE LLEVA CAPTURADO, Y QUÉ LE FALTA.** Sin una sola línea de pantalla.
///
/// ## Por qué esto es un archivo aparte
///
/// 🔑 **Porque las reglas del asistente son la mitad que se puede probar sin pintar nada.**
/// «Este paso está completo», «esta línea no se puede guardar», «con este turno el horario
/// es obligatorio»: todo eso decide si el botón «Siguiente» se enciende, y una prueba de
/// pantalla que lo midiera tendría que montar cuatro pasos para afirmar una condición.
///
/// ⚠️ **Y ES MUTABLE A PROPÓSITO.** El asistente lo edita campo por campo dentro de
/// `setState`, que es la forma de esta casa para un formulario largo; un modelo inmutable
/// obligaría a reconstruir el árbol entero en cada tecla.
///
/// ## 🚫 LO QUE ESTE ARCHIVO NO HACE
///
/// **No valida en lugar del servidor.** El servidor sigue siendo el que decide, y sus
/// rechazos llegan con su código y su paso. Esto existe para **no mandar una petición que ya
/// se sabe incompleta**, y para poder decir **qué falta** mientras se captura — no para
/// repetir sus reglas: las fechas, los solapes y la vida del servicio son suyos.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../datos/contratos_repositorio_http.dart';
import '../modelos/condicion_comercial.dart';
import 'captura_del_cobro.dart';

/// Un día de la rejilla semanal, tal como se captura.
class BloqueDelDia {
  BloqueDelDia(this.dia);

  /// ISO: 1 = lunes … 7 = domingo.
  final int dia;

  bool marcado = false;

  /// Minutos desde medianoche. Nulos mientras no se escriban.
  int? desdeMinuto;
  int? hastaMinuto;

  /// ⚠️ **Marcado sin horas NO está listo**, y es justo el caso que el dueño pidió que no se
  /// pueda guardar: un día que alguien marcó y dejó en blanco es una captura a medias que el
  /// servidor aceptaría como «sin horario».
  bool get completo => marcado && desdeMinuto != null && hastaMinuto != null;

  bool get empezado => marcado || desdeMinuto != null || hastaMinuto != null;

  HorarioEnviado? aHorario() => completo
      ? HorarioEnviado(dia: dia, inicioMinuto: desdeMinuto!, finMinuto: hastaMinuto!)
      : null;
}

/// Una línea con su precio, tal como la captura el paso 3.
class CapturaDeLinea {
  CapturaDeLinea({
    this.nombre = '',
    this.tipo = TipoDeLinea.personal,
    this.iva = TratamientoDeIva.masIva,
  }) : horario = [for (var dia = 1; dia <= 7; dia++) BloqueDelDia(dia)];

  String nombre;
  TipoDeLinea tipo;

  /// **Obligatorio en una línea de personal**, y tiene que ser un puesto operativo y activo
  /// —eso lo comprueba el servidor—.
  String? puestoId;

  /// **Obligatorio en una línea de personal.** Decide **cuánto dura el turno**, y de ahí
  /// sale la plaza.
  ModalidadDeTurno? turno;

  /// La hora a la que entra el turno, en minutos. **Sólo cuando el turno se captura con una
  /// hora de cambio**; con rejilla semanal no hay una sola hora de entrada — hay una por día.
  int? entradaMinuto;

  int? cantidad;
  ModoDeCotizacion modo = ModoDeCotizacion.porPersona;
  int? precioMenores;
  TratamientoDeIva iva;
  String? descripcion;

  // --- «Más…»: lo opcional -------------------------------------------------
  String? observaciones;

  /// **Nulos son «no se capturó»**, que no es cero.
  int? sueldoDeReferenciaMenores;
  int? bonoDeReferenciaMenores;

  final List<BloqueDelDia> horario;

  /// El techo de la cantidad que se cobra, **el mismo que el servidor**.
  static const int maxCantidad = 999;

  /// Desde cuántos se pregunta «¿seguro?» (dueño, 18-nov-2026).
  static const int cantidadQueConfirma = 50;

  /// **Elegir el turno, con la rejilla de oficina puesta cuando el catálogo la trae.**
  ///
  /// 🚫 **No pisa lo capturado:** sólo precarga una rejilla que nadie ha empezado.
  void elegirTurno(ModalidadDeTurno? elegido) {
    turno = elegido;

    if (elegido?.rejillaPrecargada != true) return;
    if (horario.any((d) => d.empezado)) return;

    for (final dia in horario.take(5)) {
      dia
        ..marcado = true
        ..desdeMinuto = 9 * 60
        ..hastaMinuto = 17 * 60;
    }
  }

  /// Lo que esta línea cobra al mes, **sólo para enseñarlo**, o nulo si falta un dato: «no
  /// hay dato» y «cobra cero» son cosas distintas.
  int? get importeMenores {
    final precio = precioMenores;
    if (precio == null) return null;
    if (!modo.esPorPersona) return precio;

    final cuantos = cantidad;

    return cuantos == null || cuantos < 1 ? null : precio * cuantos;
  }

  /// 🔑 **LA PLAZA SALE DE LA HORA ESCRITA (H4), y la regla vive en la modalidad.**
  ///
  /// 🚫 **Aquí se mandaba la hora cruda y ningún periodo** (defecto del 11-dic, encontrado el
  /// 14-dic-2026): un 12 × 12 se rechazaba siempre, y las 21:00 se habrían leído como la
  /// entrada del turno de día. Nulo cuando esa hora no es de ninguna de las dos plazas.
  ({PeriodoDeTurno periodo, int horaDeCambio})? get _plaza {
    if (!pideHoraDeEntrada) return null;

    final entrada = entradaMinuto;

    return entrada == null ? null : turno!.plazaDeLaEntrada(entrada);
  }

  /// 🔑 **LA REGLA DEL DUEÑO DEL 11-dic-2026, Y NO SE ATA A LA PALABRA «Personalizado».**
  ///
  /// Él la dijo así: «si el Turno es Personalizado, el horario semanal NO va en "Más…": se
  /// abre directo y es obligatorio para guardar esa línea». 🚫 **Pero «Personalizado» es una
  /// fila de catálogo que alguien puede renombrar**, así que codificar ese nombre habría
  /// dejado la regla colgando de un texto editable.
  ///
  /// Lo que la sostiene es **cómo la modalidad declara que se captura su horario**
  /// —[CapturaDelHorario]—: con una sola hora de cambio, la duración está puesta y el
  /// horario día por día es un detalle; con rejilla semanal **no hay duración que derivar**,
  /// y sin los días y sus horas la línea no dice qué se cobra.
  bool get pideHorarioSemanal =>
      tipo.esPersonal &&
      turno != null &&
      turno!.capturaDelHorario != CapturaDelHorario.horaDeCambio;

  /// Y su contraria: el turno que se captura con **una hora**, la que deriva la plaza (H4).
  bool get pideHoraDeEntrada =>
      tipo.esPersonal &&
      turno != null &&
      turno!.capturaDelHorario == CapturaDelHorario.horaDeCambio;

  /// Qué le falta a esta línea para poder guardarse, **en lenguaje de quien captura**.
  ///
  /// Lista vacía es «está lista». 🚫 **El orden es el de la rejilla**, de izquierda a
  /// derecha: así el primer mensaje señala el primer hueco que la persona vería.
  List<String> loQueFalta() {
    final falta = <String>[];
    final como = nombre.trim().isEmpty ? 'una línea' : '«${nombre.trim()}»';

    if (nombre.trim().isEmpty) falta.add('Falta el nombre de una línea.');

    if (tipo.esPersonal) {
      if (puestoId == null) falta.add('Falta el puesto de $como.');
      if (turno == null) falta.add('Falta el turno de $como.');
    }

    if (pideHoraDeEntrada && entradaMinuto == null) {
      falta.add('Falta la hora de entrada de $como.');
    } else if (pideHoraDeEntrada && _plaza == null) {
      // LA SALIDA SE DICE (dueño, 10-dic-2026): su horario existe, lo que no existe es un
      // rol de dos plazas que lo describa.
      falta.add(
        'La hora de entrada de $como no es de ninguna de las dos plazas de '
        '«${turno!.nombre}». Para otro horario usa un turno que se capture día por día.',
      );
    }

    if (pideHorarioSemanal) {
      if (!horario.any((d) => d.marcado)) {
        falta.add('Falta el horario de $como: marca al menos un día.');
      } else if (horario.any((d) => d.marcado && !d.completo)) {
        falta.add(
          'Falta el horario de un día marcado de $como: un día sin horas no se puede '
          'guardar.',
        );
      }
    }

    if (cantidad == null || cantidad! < 1) {
      falta.add('Falta la cantidad de $como.');
    } else if (cantidad! > maxCantidad) {
      falta.add('La cantidad de $como es demasiada para una sola línea: repártela.');
    }

    if (precioMenores == null || precioMenores! <= 0) {
      falta.add('Falta el precio de $como.');
    }

    // LAS DOS REGLAS DEL SUELDO DE REFERENCIA, las mismas que el formulario de la condición:
    // el sueldo no admite cero, y un bono sin sueldo no se puede guardar.
    if (tipo.esPersonal) {
      if (sueldoDeReferenciaMenores case final sueldo? when sueldo <= 0) {
        falta.add('El sueldo de referencia de $como tiene que ser mayor que cero.');
      } else if (bonoDeReferenciaMenores != null && sueldoDeReferenciaMenores == null) {
        falta.add('Falta el sueldo de referencia de $como: capturaste su bono.');
      }
    }

    return falta;
  }

  bool get lista => loQueFalta().isEmpty;

  /// ⚠️ **Nada que se haya tocado se tira al cambiar de tipo**, y es deliberado: quien se
  /// equivoca de tipo y vuelve atrás recupera lo que escribió. Lo que no corresponde **no
  /// viaja**, que es otra cosa.
  LineaDelAlta aLinea({required DiaDeNegocio inicio}) => LineaDelAlta(
    nombre: nombre.trim(),
    tipo: tipo.codigo,
    condicion: CondicionEnviada(
      inicio: inicio,
      termino: null,
      // 🚫 EN UN CONCEPTO NO VIAJAN NI EL PUESTO NI EL TURNO: mandarlos responde 422, y el
      // servidor tiene razón —el material no ocupa una plaza—.
      puestoId: tipo.esPersonal ? puestoId : null,
      modalidadId: tipo.esPersonal ? turno?.id : null,
      // EL PERIODO SE DERIVA DE LA HORA **y sí viaja** donde hay dos plazas. Donde no las
      // hay, mandarlo se rechaza.
      periodo: pideHoraDeEntrada && turno!.pidePeriodo ? _plaza?.periodo : null,
      plazas: cantidad ?? 0,
      moneda: 'MXN',
      iva: iva,
      descripcion: descripcion?.trim().isEmpty ?? true ? null : descripcion!.trim(),
      // 🚫 **Y SÓLO SI ESTE TURNO LOS PIDE.** Mandar una rejilla con un turno de hora de
      // cambio responde **422 `horario_semanal_no_aplica`**, y es correcto que responda: son
      // dos formas de decir lo mismo.
      horarios: [
        if (pideHorarioSemanal)
          for (final dia in horario)
            if (dia.aHorario() case final h?) h,
      ],
      modo: modo,
      precioUnitarioMenores: modo.esPorPersona ? precioMenores : null,
      totalMensualMenores: modo.esPorPersona ? null : precioMenores,
      horaDeCambioMinuto: _plaza?.horaDeCambio,
      observaciones: observaciones?.trim().isEmpty ?? true
          ? null
          : observaciones!.trim(),
    ),
    // UN CONCEPTO NO TIENE SUELDO: el material no cobra nómina.
    sueldoDeReferenciaMenores: tipo.esPersonal ? sueldoDeReferenciaMenores : null,
    bonoDeReferenciaMenores: tipo.esPersonal ? bonoDeReferenciaMenores : null,
  );
}

/// Un servicio del asistente: **uno que ya existe o uno que nace aquí**, con sus líneas.
class CapturaDeServicio {
  CapturaDeServicio.existente({
    required this.servicioId,
    required this.etiqueta,
    this.inicioDelServicio,
  }) : nuevo = null;

  CapturaDeServicio.nuevo(NuevoServicioDelAlta this.nuevo)
    : servicioId = null,
      etiqueta = nuevo.nombre,
      inicioDelServicio = null;

  final String? servicioId;
  final NuevoServicioDelAlta? nuevo;

  /// **El primer día del servicio que ya existe**, si se conoce (hueco C de C7-1). Nulo
  /// en uno nuevo —su fecha está en [nuevo]— o si no se pudo leer: entonces lo revisa el
  /// servidor al guardar, como antes.
  final DiaDeNegocio? inicioDelServicio;

  /// Desde qué día existe el servicio, sea nuevo o ya existente.
  DiaDeNegocio? get empieza => nuevo?.inicio ?? inicioDelServicio;

  /// Cómo se nombra en pantalla: «SRV-000014 · Deportivo Las Lomas» o el nombre del nuevo.
  final String etiqueta;

  final List<CapturaDeLinea> lineas = [];

  /// **Cómo se cobra un servicio que nace aquí** (Cobranza F1). El que ya existe tiene el
  /// suyo, y se cambia en su ficha.
  CobroListo? cobro;

  bool get faltaElCobro => nuevo != null && cobro == null;

  List<String> loQueFalta() => [
    for (final linea in lineas) ...linea.loQueFalta(),
  ];

  ServicioDelAlta aServicio({required DiaDeNegocio inicio}) {
    final convertidas = [for (final l in lineas) l.aLinea(inicio: inicio)];

    return servicioId != null
        ? ServicioDelAlta.existente(servicioId!, lineas: convertidas)
        : ServicioDelAlta.nuevo(
            nuevo!.conCobro(cobro?.captura.aEnviar()),
            lineas: convertidas,
          );
  }
}

/// Todo lo capturado, y **qué falta en cada paso**.
class CapturaDelContrato {
  CapturaDelContrato({required this.hoy});

  final DiaDeNegocio hoy;

  // --- Paso 1 --------------------------------------------------------------
  String titulo = '';
  DiaDeNegocio? firma;
  DiaDeNegocio? inicio;
  DiaDeNegocio? fin;
  int? diasDeAviso;
  bool renovacionAutomatica = false;
  String? observaciones;

  // --- Paso 2 y 3 ---------------------------------------------------------
  final List<CapturaDeServicio> servicios = [];

  /// 🚫 **¿HAY ALGO QUE COBRE?** Una sola línea capturada ya lo es: en este asistente toda
  /// línea nace con su condición, y una condición **es** un precio con una fecha de inicio.
  bool get cobraAlgo => servicios.any((s) => s.lineas.isNotEmpty);

  /// Qué falta en el **paso 1**.
  ///
  /// ⚠️ **Sin líneas basta el título, y no es un descuido:** el servidor exige el título
  /// para dar de alta el borrador, y la **firma y el inicio los exige al ACTIVAR**. Pedirlos
  /// siempre impediría capturar un contrato que todavía no está firmado, que es un caso
  /// real.
  ///
  /// 🚫 **PERO SI HAY LÍNEAS CON PRECIO, LA FECHA DE INICIO ES OBLIGATORIA DESDE EL
  /// BORRADOR. Regla de dinero del dueño, 11-dic-2026, y paró un defecto mío:** esta clase
  /// derivaba el primer día de las condiciones con `inicio ?? hoy`, así que un borrador sin
  /// fechas capturado hoy habría escrito **condiciones que cobran desde hoy** para un
  /// contrato que empieza en enero. **Eso factura un mes de más**, y el servidor no podía
  /// cazarlo: una condición que empieza hoy es perfectamente válida para él.
  List<String> faltaEnElContrato() => [
    if (titulo.trim().isEmpty) 'Falta el título del contrato.',
    if (cobraAlgo && inicio == null)
      'Falta el primer día de vigencia: hay líneas con precio, y una condición no puede '
          'empezar antes que el contrato.',
    if (fin != null && inicio != null && fin!.diasDesde(inicio!) < 0)
      'La fecha de término no puede ser anterior a la de inicio.',
    if (diasDeAviso != null && diasDeAviso! < 0)
      'Los días de aviso no pueden ser negativos.',
  ];

  /// Qué falta en el **paso 2**. 🚫 **Nada: cero servicios es válido.**
  ///
  /// Un contrato cuya cobertura se captura después es lo que el alta suelta ya permite, y el
  /// servidor lo acepta. Lo que el paso 4 **sí** hace es **avisarlo sin bloquear** (dueño,
  /// 11-dic-2026).
  bool get noCubreNada => servicios.isEmpty;

  /// Qué falta en el **paso 3**: la suma de lo que falta a cada línea.
  ///
  /// 🚫 **Y un servicio nuevo que empieza después que el contrato no puede llevar precios:**
  /// sus condiciones empiezan con el contrato, y la base no deja que una condición empiece
  /// antes que su servicio —igual que RISEG ONE: «Vigente desde no puede ser anterior a la
  /// fecha de inicio del Servicio»—. Del servicio que ya existe no se sabe aquí su inicio, y
  /// lo dice el servidor.
  List<String> faltaEnLasLineas() => [
    for (final servicio in servicios) ...servicio.loQueFalta(),
    if (inicio case final desde?)
      for (final servicio in servicios)
        if (servicio.empieza case final empieza?
            when servicio.lineas.isNotEmpty && empieza.diasDesde(desde) > 0)
          servicio.nuevo != null
              ? 'El servicio «${servicio.etiqueta}» empieza después que el contrato, y sus '
                    'precios cobrarían antes de que exista: en el paso 2 quítalo y agrégalo '
                    'con otra fecha, o cambia el primer día del contrato.'
              // 🔑 EL QUE YA EXISTE TAMBIÉN SE DICE ANTES, con su fecha (hueco C de C7-1).
              // Antes sólo lo decía el servidor al guardar.
              : 'El servicio «${servicio.etiqueta}» empieza el '
                    '${fechaDeNegocioCorta(empieza)}, después que el contrato, y sus líneas '
                    'nuevas cobrarían antes de que exista: cambia el primer día del contrato '
                    'en el paso 1, o quítale las líneas.',
    if (servicios.where((s) => s.faltaElCobro).toList() case final sinCobro
        when sinCobro.isNotEmpty)
      'Falta el cobro de ${sinCobro.length} '
          '${sinCobro.length == 1 ? 'servicio' : 'servicios'}: '
          '${[for (final s in sinCobro) '«${s.etiqueta}»'].join(', ')}.',
  ];

  /// 🔑 **Lo que enciende «Guardar como borrador».**
  bool get puedeGuardar =>
      faltaEnElContrato().isEmpty && faltaEnLasLineas().isEmpty;

  /// Y lo que enciende «Guardar y activar», que **pide dos fechas más**: el servidor las
  /// exige para activar, y ofrecer el botón sin ellas mandaría a recibir un 409.
  List<String> faltaParaActivar() => [
    ...faltaEnElContrato(),
    ...faltaEnLasLineas(),
    if (firma == null) 'Para activarlo hace falta la fecha de firma.',
    if (inicio == null) 'Para activarlo hace falta la fecha de inicio.',
  ];

  bool get puedeActivar => faltaParaActivar().isEmpty;

  int get cuantasLineas =>
      servicios.fold(0, (total, s) => total + s.lineas.length);

  /// Lo que cobran las líneas al mes, **separado por su IVA** y sólo para enseñarlo.
  ///
  /// 🚫 **Nunca un solo total:** sumar «más IVA» con «IVA incluido» da una cifra que no es ni
  /// lo que se factura ni lo que se cobra. Las líneas sin terminar no suman.
  Map<TratamientoDeIva, int> get totales {
    final suma = <TratamientoDeIva, int>{};

    for (final servicio in servicios) {
      for (final linea in servicio.lineas) {
        if (linea.importeMenores case final importe?) {
          suma[linea.iva] = (suma[linea.iva] ?? 0) + importe;
        }
      }
    }

    return suma;
  }

  /// Lo que se manda. **El primer día de las condiciones es el del contrato, y punto.**
  ///
  /// 🚫 **AQUÍ HABÍA UN `inicio ?? hoy` Y ERA UN DEFECTO DE DINERO** (lo paró el dueño el
  /// 11-dic-2026): un borrador sin fechas con líneas capturado hoy habría escrito
  /// condiciones **cobrando desde hoy** para un contrato que empieza en enero. Ahora la
  /// fecha es obligatoria en cuanto hay una línea —ver [faltaEnElContrato]—, así que aquí no
  /// hace falta ningún valor de respaldo: **lo que haría falta inventar es justo lo que no
  /// se puede inventar.**
  ///
  /// ⚠️ **Y SIN LÍNEAS NO SE CONSTRUYE NINGUNA CONDICIÓN**, así que un borrador sin fechas
  /// sigue pudiendo mandarse: lo que no puede es cobrar.
  List<ServicioDelAlta> aServicios() {
    if (inicio case final desde?) {
      return [for (final s in servicios) s.aServicio(inicio: desde)];
    }

    // 🔑 **NO PUEDE PASAR Y SE DICE EN VEZ DE ADIVINAR:** `puedeGuardar` es falso con
    // líneas y sin fecha, así que llegar aquí con una línea significa que alguien se saltó
    // la comprobación — y entonces lo correcto es reventar donde se arregla, no escribir
    // un precio con una fecha inventada.
    if (cobraAlgo) {
      throw StateError(
        'Un contrato con líneas no se puede mandar sin su primer día de vigencia: sus '
        'condiciones cobrarían desde otra fecha.',
      );
    }

    return [for (final s in servicios) s.aServicio(inicio: hoy)];
  }
}

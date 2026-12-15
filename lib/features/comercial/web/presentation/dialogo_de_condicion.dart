import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../organizacion/web/modelos/puesto.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../modelos/cliente.dart' show Monto;
import '../modelos/condicion_comercial.dart';

/// El formulario de una **condición comercial**: lo que se le cobra al cliente durante una
/// vigencia, con su puesto, su turno, sus plazas, su precio, su IVA y su horario semanal.
///
/// ## Por qué es un solo formulario para tres actos
///
/// Crear la primera, programar la siguiente y corregir piden **los mismos campos** y los
/// distingue quién llama. Tres formularios serían tres sitios donde añadir un campo nuevo,
/// y el día que se olvidara uno el precio dejaría de guardarse **sin que nada fallara**.
///
/// Lo que sí cambia según el acto son dos cosas, y las dos vienen de fuera:
///
///  · **el sueldo de referencia se pide SÓLO en la primera.** En las otras dos el servidor
///    lo rechaza con 422, y pedirlo para tirarlo sería hacer teclear un dato que no se
///    guarda;
///  · **el motivo se pide SÓLO al corregir la vigente**, que es la que está cobrando.
///
/// ## 🚫 EL SOLAPE DE HORARIOS NO SE VALIDA AQUÍ, y es deliberado
///
/// La aritmética de la semana —el cruce de medianoche, los 10 080 minutos— vive en el
/// servidor y la garantiza una exclusión del motor, que además **dice qué bloque choca**.
/// Repetirla en la pantalla dejaría dos implementaciones que algún día discreparían, y
/// entonces la pantalla aceptaría algo que la base rechaza o al revés.
///
/// ## 24:00 se captura como 00:00
///
/// El reloj del sistema no puede expresar «24:00», así que **un fin a las 00:00 significa la
/// medianoche como FINAL del día** y se manda como el minuto 1440. El formulario lo dice en
/// voz alta debajo del campo, porque es la clase de regla que alguien descubriría por
/// accidente.
/// ## El alta de la línea usa ESTE MISMO formulario
///
/// Con [pideNombre] en `true` el diálogo pide además **el nombre y el tipo de la línea**, y
/// entonces lo que devuelve crea **la línea y su primera condición en una sola petición**
/// (decisión del dueño del 18-nov-2026, de la tabla de paridad con RISEG ONE).
///
/// 🚫 **No es un formulario distinto a propósito:** dos pantallas con los mismos quince
/// campos serían dos sitios donde añadir el siguiente, y el día que se olvidara uno el
/// precio se guardaría a medias **sin que nada fallara**.
Future<ResultadoDeCondicion?> mostrarDialogoDeCondicion(
  BuildContext context, {
  required String titulo,
  required List<ModalidadDeTurno> modalidades,
  required List<Puesto> puestos,
  required DiaDeNegocio hoy,
  required GuardiaDeSalida guardia,
  required bool pideSueldoDeReferencia,
  required bool pideMotivo,
  CondicionComercial? existente,
  bool pideNombre = false,
  TipoDeLinea tipo = TipoDeLinea.personal,
  Future<Puesto?> Function()? alCrearPuesto,
  Future<List<ModalidadDeTurno>?> Function()? alAgregarModalidades,
}) => showDialog<ResultadoDeCondicion>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoDeCondicion(
    titulo: titulo,
    modalidades: modalidades,
    puestos: puestos,
    hoy: hoy,
    guardia: guardia,
    pideSueldoDeReferencia: pideSueldoDeReferencia,
    pideMotivo: pideMotivo,
    existente: existente,
    pideNombre: pideNombre,
    tipo: tipo,
    alCrearPuesto: alCrearPuesto,
    alAgregarModalidades: alAgregarModalidades,
  ),
);

/// Las llaves de los campos del formulario de condición.
///
/// ## Por qué existen, y por qué no son «para las pruebas»
///
/// Una prueba que busque un campo por su **etiqueta** no lo encuentra: en este sistema de
/// diseño la etiqueta es un `Text` **encima** del campo, no dentro. Así que sin llaves lo
/// único que queda es buscar por posición —`find.byType(TextFormField).at(3)`—, y eso
/// convierte cualquier reordenación del formulario en una prueba que mide otro campo **sin
/// fallar**. Es el mismo defecto que una aserción fijada a un total global.
///
/// Son **públicas** a propósito: la prueba no puede inventárselas, y tenerlas en un solo
/// sitio es lo que impide que el nombre de una se quede viejo en un lado.
class ClavesDeCondicion {
  const ClavesDeCondicion();

  Key get inicio => const Key('condicion-inicio');
  Key get termino => const Key('condicion-termino');
  Key get tipo => const Key('condicion-tipo');
  Key get nombre => const Key('condicion-nombre');
  Key get puesto => const Key('condicion-puesto');
  Key get crearPuesto => const Key('condicion-crear-puesto');
  Key get modalidad => const Key('condicion-modalidad');
  Key get agregarModalidades => const Key('condicion-agregar-modalidades');
  // 🚫 AQUÍ VIVÍA LA LLAVE DEL DESPLEGABLE DEL PERIODO, y se borra con él (H4, 10-dic-2026):
  // el periodo se deriva de la hora de entrada, así que no hay control que nombrar. Una
  // llave sin widget es una prueba que pasa sin mirar nada.
  Key get horaDeCambio => const Key('condicion-hora-de-cambio');
  Key get plazas => const Key('condicion-plazas');
  Key get modo => const Key('condicion-modo');
  Key get precio => const Key('condicion-precio');
  Key get observaciones => const Key('condicion-observaciones');
  Key get total => const Key('condicion-total');
  Key get moneda => const Key('condicion-moneda');
  Key get iva => const Key('condicion-iva');
  Key get descripcion => const Key('condicion-descripcion');
  Key get sueldo => const Key('condicion-sueldo');
  Key get bono => const Key('condicion-bono');
  Key get motivo => const Key('condicion-motivo');
  Key get guardar => const Key('condicion-guardar');
}

const ClavesDeCondicion clavesDeCondicion = ClavesDeCondicion();

/// Lo que el formulario devuelve. El repositorio decide a qué ruta va.
class ResultadoDeCondicion {
  const ResultadoDeCondicion({
    required this.condicion,
    this.nombre,
    this.tipo = TipoDeLinea.personal,
    this.sueldoDeReferenciaMenores,
    this.bonoDeReferenciaMenores,
    this.motivo,
  });

  final CondicionEnviada condicion;

  /// El nombre de la línea. **Sólo en el alta**: en los otros tres actos la línea ya existe
  /// y renombrarla es otra operación.
  final String? nombre;

  /// Personal o concepto. En el alta lo elige quien captura; en los otros actos viene de la
  /// línea y vuelve igual.
  final TipoDeLinea tipo;

  /// Sólo en la primera condición de la línea. Nulo es **«no se capturó»**, que no es cero:
  /// un sueldo de referencia de cero pesos no es una referencia.
  final int? sueldoDeReferenciaMenores;
  final int? bonoDeReferenciaMenores;

  /// Sólo al corregir la vigente.
  final String? motivo;
}

class _DialogoDeCondicion extends StatefulWidget {
  const _DialogoDeCondicion({
    required this.titulo,
    required this.modalidades,
    required this.puestos,
    required this.hoy,
    required this.guardia,
    required this.pideSueldoDeReferencia,
    required this.pideMotivo,
    required this.existente,
    required this.pideNombre,
    required this.tipo,
    required this.alCrearPuesto,
    required this.alAgregarModalidades,
  });

  final String titulo;
  final List<ModalidadDeTurno> modalidades;
  final List<Puesto> puestos;
  final DiaDeNegocio hoy;
  final GuardiaDeSalida guardia;
  final bool pideSueldoDeReferencia;
  final bool pideMotivo;
  final CondicionComercial? existente;

  /// El alta de la línea: pide además el nombre y el tipo.
  final bool pideNombre;

  /// Personal o concepto. En el alta se elige; corrigiendo una condición **viene de la
  /// línea y no se toca**: una línea no cambia de naturaleza a mitad de su vida.
  final TipoDeLinea tipo;

  /// Crear un puesto **sin salir del formulario**.
  ///
  /// 🚫 **Existe porque salir perdía lo capturado.** El dueño lo encontró probando: sin
  /// puestos operativos el formulario sólo decía «se dan de alta en Organización › Puestos»,
  /// y había que salir, crear área y puesto, y volver a empezar.
  final Future<Puesto?> Function()? alCrearPuesto;

  /// Agregar las modalidades recomendadas **desde aquí**, cuando el catálogo está vacío.
  ///
  /// 🚫 **El otro hallazgo de su prueba:** la empresa del ensayo no tenía ni una modalidad y
  /// no había pantalla para dárselas, así que «Modalidad de turno» sólo ofrecía «Sin
  /// modalidad» — y desde la 0066 la modalidad es obligatoria, así que sin esto no se podría
  /// capturar nada.
  final Future<List<ModalidadDeTurno>?> Function()? alAgregarModalidades;

  @override
  State<_DialogoDeCondicion> createState() => _DialogoDeCondicionState();
}

class _DialogoDeCondicionState extends State<_DialogoDeCondicion>
    with DeclaraSuTrabajoSinGuardar<_DialogoDeCondicion> {
  @override
  GuardiaDeSalida get guardia => widget.guardia;

  /// ⚠️ **SE COMPARA CONTRA LO CARGADO**, no contra un «se tocó algo». Es la regla del
  /// dueño: quien escribe un precio y lo deja como estaba no tiene trabajo sin guardar, y
  /// preguntarle sería un diálogo que estorba sin motivo.
  @override
  bool get hayCambiosSinGuardar =>
      _nombre.text.trim().isNotEmpty ||
      _tipo != widget.tipo ||
      _inicio != _inicioInicial ||
      _termino != _terminoInicial ||
      _puestoId != _puestoInicial ||
      _modalidadId != _modalidadInicial ||
      _periodo != _periodoInicial ||
      _horaDeCambio != _horaDeCambioInicial ||
      _plazas.text.trim() != _plazasInicial ||
      _modo != _modoInicial ||
      _precio.text.trim() != _precioInicial ||
      _moneda != _monedaInicial ||
      _iva != _ivaInicial ||
      _descripcion.text.trim() != _descripcionInicial ||
      _observaciones.text.trim() != _observacionesInicial ||
      _sueldo.text.trim().isNotEmpty ||
      _bono.text.trim().isNotEmpty ||
      _motivo.text.trim().isNotEmpty ||
      !_mismoHorario();

  @override
  String get queSePierde => widget.existente == null
      ? 'la condición comercial que estás capturando'
      : 'los cambios de la condición comercial';

  // --- Las bases, perezosas: el mixin registra antes de que esto acabe de armarse ---
  late final DateTime? _inicioInicial = _comoFecha(widget.existente?.inicio);
  late final DateTime? _terminoInicial = _comoFecha(widget.existente?.termino);
  late final String? _puestoInicial = widget.existente?.puestoId;
  late final String? _modalidadInicial = widget.existente?.modalidadId;
  late final PeriodoDeTurno? _periodoInicial = widget.existente?.periodoDelTurno;
  late final TimeOfDay? _horaDeCambioInicial =
      widget.existente?.horaDeCambioMinuto == null
      ? null
      : _comoHora(widget.existente!.horaDeCambioMinuto!);
  late final String _plazasInicial = widget.existente?.plazas.toString() ?? '';
  late final ModoDeCotizacion _modoInicial =
      widget.existente?.modo ?? ModoDeCotizacion.porPersona;

  /// El precio tal como se capturó: **el unitario o el total**, según el modo. Un solo campo
  /// de texto para los dos, porque sólo uno se enseña a la vez.
  late final String _precioInicial = switch (widget.existente) {
    null => '',
    final c when c.modo.esPorPersona => c.precioUnitarioMenores == null
        ? ''
        : textoDeMenores(c.precioUnitarioMenores!),
    final c => c.totalMensualMenores == null ? '' : textoDeMenores(c.totalMensualMenores!),
  };

  late final String _monedaInicial = widget.existente?.moneda ?? 'MXN';
  late final TratamientoDeIva _ivaInicial =
      widget.existente?.tratamientoDeIva ?? TratamientoDeIva.masIva;
  late final String _descripcionInicial = widget.existente?.descripcion ?? '';
  late final String _observacionesInicial = widget.existente?.observaciones ?? '';
  late final List<_BloqueEditable> _horarioInicial = [
    for (final h in widget.existente?.horarios ?? const <BloqueHorario>[])
      _BloqueEditable(
        dia: h.dia,
        inicio: _comoHora(h.inicioMinuto),
        fin: _comoHora(h.finMinuto),
      ),
  ];

  DateTime? _inicio;
  DateTime? _termino;
  String? _puestoId;
  String? _modalidadId;
  /// 🚫 **LOS DOS SON DERIVADOS DESDE H4, y ya no se capturan.** Lo que se escribe es
  /// [_entradaEscrita] —la hora de **esta** plaza—, y de ahí sale el periodo y la hora de
  /// cambio que se guardan. Siguen siendo estado porque son **lo que viaja** en la petición y
  /// lo que el candado de trabajo sin guardar compara.
  PeriodoDeTurno? _periodo;
  TimeOfDay? _horaDeCambio;

  /// **La hora que la persona escribió**, o nula mientras no haya escrito ninguna.
  ///
  /// 🔑 **Existe porque una hora que no describe ninguna plaza tiene que QUEDARSE EN EL
  /// CAMPO.** Si el campo se pintara sólo desde lo derivado, al escribir 14:00 —que no es ni
  /// la de día ni la de noche— el valor se borraría solo y nadie sabría qué pasó.
  TimeOfDay? _entradaEscrita;

  /// **LO QUE EL CAMPO ENSEÑA: lo escrito, y si no, la entrada de la plaza guardada.**
  ///
  /// ⚠️ **Lo derivado va DESPUÉS a propósito:** al abrir una condición nocturna ya guardada,
  /// lo almacenado es la entrada del turno de **día**, así que enseñarlo tal cual mostraría
  /// una hora que nadie escribió. Y no se puede calcular en `initState` porque la modalidad
  /// —de donde sale la duración del turno— llega con el catálogo, más tarde.
  TimeOfDay? get _entrada {
    if (_entradaEscrita case final escrita?) return escrita;

    final guardada = _horaDeCambio;

    if (guardada == null) return null;

    final minuto = _modalidad?.entradaDeLaPlaza(
      guardada.hour * 60 + guardada.minute,
      nocturno: _periodo == PeriodoDeTurno.nocturno,
    );

    return minuto == null ? guardada : _comoHora(minuto);
  }
  ModoDeCotizacion _modo = ModoDeCotizacion.porPersona;
  String _moneda = 'MXN';
  TratamientoDeIva _iva = TratamientoDeIva.masIva;
  late TipoDeLinea _tipo = widget.tipo;

  /// ⚠️ **COPIAS LOCALES Y MUTABLES de los dos catálogos**, porque desde aquí se pueden
  /// crear: un puesto nuevo o las modalidades recomendadas tienen que aparecer en su
  /// desplegable **sin cerrar el formulario**, que es justo lo que se perdía antes.
  late List<Puesto> _puestos = [...widget.puestos];
  late List<ModalidadDeTurno> _modalidades = [...widget.modalidades];

  bool _ocupado = false;

  final _nombre = TextEditingController();
  final _plazas = TextEditingController();
  final _precio = TextEditingController();
  final _descripcion = TextEditingController();
  final _observaciones = TextEditingController();
  final _sueldo = TextEditingController();
  final _bono = TextEditingController();
  final _motivo = TextEditingController();

  final List<_BloqueEditable> _horario = [];

  final Map<String, String> _errores = {};

  @override
  void initState() {
    super.initState();

    final c = widget.existente;

    _inicio = _inicioInicial;
    _termino = _terminoInicial;
    _puestoId = _puestoInicial;
    _modalidadId = _modalidadInicial;
    _periodo = _periodoInicial;
    _horaDeCambio = _horaDeCambioInicial;
    _modo = _modoInicial;
    _moneda = _monedaInicial;
    _iva = _ivaInicial;
    _plazas.text = _plazasInicial;
    _precio.text = _precioInicial;
    _descripcion.text = _descripcionInicial;
    _observaciones.text = _observacionesInicial;

    for (final h in c?.horarios ?? const <BloqueHorario>[]) {
      _horario.add(
        _BloqueEditable(
          dia: h.dia,
          inicio: _comoHora(h.inicioMinuto),
          fin: _comoHora(h.finMinuto),
        ),
      );
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _plazas.dispose();
    _precio.dispose();
    _descripcion.dispose();
    _observaciones.dispose();
    _sueldo.dispose();
    _bono.dispose();
    _motivo.dispose();

    // ⚠️ `super.dispose()` AL FINAL: el mixin libera su registro ahí, y liberarlo antes de
    // soltar los controladores dejaría una ventana en la que el guardia pregunta por un
    // formulario que ya no existe.
    super.dispose();
  }

  /// La modalidad elegida, si está en el catálogo cargado.
  ModalidadDeTurno? get _modalidad =>
      _modalidades.where((m) => m.id == _modalidadId).firstOrNull;

  /// ¿Esta línea lleva puesto, turno y horario? Lo contrario es un concepto que se cobra.
  bool get _esDePersonal => _tipo.esPersonal;

  /// Las modalidades que se pueden elegir: **activas**, más la que la condición ya tiene
  /// —aunque la hayan desactivado después, porque quitarla del desplegable al corregir
  /// borraría el turno de una condición que sí lo tiene—.
  List<ModalidadDeTurno> get _modalidadesElegibles => [
    for (final m in _modalidades)
      if (m.estaActiva || m.id == _modalidadInicial) m,
  ];

  /// La rejilla semanal se pide **sólo** cuando el catálogo de la modalidad lo dice, y nunca
  /// en un concepto.
  bool get _pideRejilla =>
      _esDePersonal && _modalidad != null && !_modalidad!.pideHoraDeCambio;

  /// Y la hora de cambio es la otra mitad de la misma pregunta.
  bool get _pideHoraDeCambio =>
      _esDePersonal && (_modalidad?.pideHoraDeCambio ?? false);

  // 🚫 AQUÍ VIVÍA UN PRELLENADO, Y EL DUEÑO LO QUITÓ el 14 de noviembre de 2026, el mismo
  // día que lo pidió: elegir el turno llenaba la cantidad que se cobra con las personas que
  // ese rol necesita para cubrir 24/7. **Ese campo es DINERO** —el importe mensual del
  // servicio es cantidad × precio—, y las personas necesarias son una referencia de
  // operación: que una decidiera la otra mezclaba dos cosas que se parecen y no son la
  // misma. Ahora las personas **sólo se leen** junto al turno, en su explicación, y la
  // cantidad **se captura a mano siempre**.

  /// Los puestos que una condición admite: **operativos y activos**.
  ///
  /// ⚠️ Un puesto **administrativo** lo rechaza el servidor con un código propio
  /// (`puesto_no_operativo`), porque una condición comercial describe **una plaza que se
  /// presta**. Ofrecerlo aquí sería dejar elegir algo que va a fallar.
  List<Puesto> get _puestosElegibles => [
    for (final p in _puestos)
      if (p.tipo == 'operativo' && p.activo) p,
  ];

  /// Lo que se cobraría al mes con lo capturado, **sólo para enseñarlo**.
  ///
  /// ⚠️ **La cifra que se guarda la deriva el servidor** —el mismo `CASE` que suma los
  /// indicadores—: esto es la ayuda de quien captura, no una segunda verdad. Nulo cuando
  /// todavía no hay con qué calcularla, y entonces no se enseña un cero: «no hay dato» y
  /// «cobra cero» son cosas distintas.
  int? get _totalEnPantalla {
    final precio = menoresDeTexto(_precio.text);
    if (precio == null) return null;

    if (!_modo.esPorPersona) return precio;

    final cantidad = int.tryParse(_plazas.text.trim());
    if (cantidad == null || cantidad <= 0) return null;

    return precio * cantidad;
  }

  /// La cuenta escrita debajo del total: `3 × $15,000.00 · sin IVA`.
  String get _detalleDelTotal {
    final iva = _iva == TratamientoDeIva.noAplica
        ? 'no se factura'
        : 'sin IVA';

    if (!_modo.esPorPersona) return 'Total pactado · $iva';

    final cantidad = int.tryParse(_plazas.text.trim());
    final precio = menoresDeTexto(_precio.text);

    if (cantidad == null || precio == null) return 'Falta la cantidad o el precio · $iva';

    // ⚠️ `Monto` Y NO UN FORMATO PROPIO: es el mismo que pinta el importe del encabezado y
    // el de la tarjeta, así que las tres cifras se leen igual. Dos formatos de dinero en la
    // misma pantalla parecen dos números distintos.
    return '$cantidad × ${Monto(moneda: _moneda, menores: precio).enPantalla} · $iva';
  }

  /// La ayuda de la hora de entrada, **con el horario ya derivado**.
  ///
  /// 🚫 **ANTES SE CONTRADECÍA, y el dueño lo vio el 19-nov-2026:** capturó un 12×12 corrido
  /// **Diurno** con hora 20:00 y la ayuda dijo «esta plaza va de 20:00 a 08:00» — noche en
  /// una plaza de día. No era un error de cálculo: el campo se llamaba «Hora de cambio de
  /// turno» y **no decía de qué plaza era la hora**, así que él puso la de la noche.
  ///
  /// La hora guardada significa **siempre la entrada del turno de DÍA**, y de ahí salen las
  /// dos plazas. Con periodo, la ayuda **enseña las dos** y dice cuál es la de esta
  /// condición; sin periodo no hay dos plazas que enseñar.
  String _ayudaDeLaHoraDeCambio(ModalidadDeTurno modalidad) {
    final escrita = _entrada;

    if (escrita == null) {
      // LA VENTANA SE DICE ANTES DE CAPTURAR, no sólo al rechazar.
      return modalidad.pidePeriodo
          ? 'A qué hora entra ESTA plaza. De ahí sale su salida y si es de día o de noche, '
                'así que no hay que capturarlo día por día: ${_ventanasEnPantalla(modalidad)}.'
          : 'A qué hora entra el turno. De ahí sale el horario, así que no hay que '
                'capturarlo día por día.';
    }

    final minuto = escrita.hour * 60 + escrita.minute;
    final plaza = modalidad.plazaDeLaEntrada(minuto);

    if (!modalidad.pidePeriodo) {
      final turno = modalidad.ventanaDelTurno(minuto);

      return turno == null
          ? 'A qué hora entra el turno.'
          : 'Con esa hora, el turno va de $turno.';
    }

    // 🚫 **LA HORA QUE NO ES DE NINGUNA PLAZA SE DICE AQUÍ TAMBIÉN**, y no sólo al guardar:
    // la ayuda es lo que se lee mientras se escribe.
    if (plaza == null) return _horaQueNoEsDeNadie(modalidad);

    final nocturna = plaza.periodo == PeriodoDeTurno.nocturno;
    final ventana = modalidad.ventanaDelTurno(
      plaza.horaDeCambio,
      nocturno: nocturna,
    );

    return 'Es la plaza de ${nocturna ? 'NOCHE' : 'DÍA'}: ${ventana ?? '—'}'
        '${nocturna ? ', así que cruza la medianoche' : ''}.';
  }

  /// **EL RECHAZO DE UNA HORA QUE NO ES DE NINGUNA PLAZA, en un solo sitio.**
  ///
  /// 🔑 **Y MANDA A «PERSONALIZADO», por decisión del dueño del 10-dic-2026.** Decir sólo las
  /// dos ventanas deja a quien captura sin salida: su horario **existe** —un velador de 14:00
  /// a 02:00, una guardia de ocho horas—, lo que no existe es un **rol de dos plazas** que lo
  /// describa. La salida es la modalidad **Personalizado**, que no pregunta ninguna hora y
  /// captura **los días laborados, el horario de cada día y la cantidad de elementos**.
  ///
  /// 🚫 **Sin esta frase el mensaje era un muro:** la ventana explica por qué se rechaza, no
  /// qué hacer.
  String _horaQueNoEsDeNadie(ModalidadDeTurno modalidad) =>
      'Esa hora no es de ninguna de las dos plazas de «${modalidad.nombre}». '
      '${_ventanasEnPantalla(modalidad)}. Para otro horario usa la modalidad '
      '«Personalizado», que captura los días y las horas uno por uno.';

  /// Las dos ventanas en que puede entrar una plaza, **con la de noche derivada**.
  ///
  /// 🚫 **No se escribe «17:00 a 23:00»:** sale de la duración del turno, y con una
  /// modalidad de otra duración ese literal sería falso.
  String _ventanasEnPantalla(ModalidadDeTurno modalidad) {
    final noche = modalidad.ventanaNocturna;

    final deDia =
        '${BloqueHorario.reloj(ModalidadDeTurno.entradaDiurnaMinima)} y las '
        '${BloqueHorario.reloj(ModalidadDeTurno.entradaDiurnaMaxima)}';

    if (noche == null) return 'La de día entra entre las $deDia';

    return 'La de día entra entre las $deDia; la de noche, entre las '
        '${BloqueHorario.reloj(noche.desde)} y las ${BloqueHorario.reloj(noche.hasta)}';
  }

  /// Si la modalidad trae rejilla **precargada** y la rejilla está vacía, se pone la de
  /// oficina: **lunes a viernes de 09:00 a 17:00**, ocho horas, y **editable**.
  ///
  /// 🚫 **No pisa lo capturado.** Sólo actúa cuando no hay ni un bloque: precargar encima de
  /// un horario que alguien escribió sería borrarle el trabajo.
  void _precargarRejillaSiHaceFalta() {
    if (_modalidad?.rejillaPrecargada != true) return;
    if (_horario.isNotEmpty) return;

    for (var dia = 1; dia <= 5; dia++) {
      _horario.add(
        _BloqueEditable(
          dia: dia,
          inicio: const TimeOfDay(hour: 9, minute: 0),
          fin: const TimeOfDay(hour: 17, minute: 0),
        ),
      );
    }
  }

  /// Crea un puesto **sin cerrar el formulario** y lo deja elegido.
  Future<void> _crearPuesto() async {
    final crear = widget.alCrearPuesto;
    if (crear == null) return;

    setState(() => _ocupado = true);

    final puesto = await crear();

    if (!mounted) return;

    setState(() {
      _ocupado = false;

      if (puesto != null) {
        _puestos = [..._puestos, puesto];
        _puestoId = puesto.id;
        _errores.remove('puesto');
      }
    });
  }

  /// Agrega las modalidades recomendadas y **deja el catálogo listo** aquí mismo.
  Future<void> _agregarModalidades() async {
    final agregar = widget.alAgregarModalidades;
    if (agregar == null) return;

    setState(() => _ocupado = true);

    final catalogo = await agregar();

    if (!mounted) return;

    setState(() {
      _ocupado = false;

      if (catalogo != null) {
        _modalidades = catalogo;
        _errores.remove('modalidad');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final modalidad = _modalidad;

    return AlertDialog(
      title: Text(widget.titulo),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- La línea, sólo al darla de alta --------------------------
              if (widget.pideNombre) ...[
                RisegSelect<TipoDeLinea>(
                  key: clavesDeCondicion.tipo,
                  label: 'Tipo de línea',
                  value: _tipo,
                  helperText: _tipo.esPersonal
                      ? 'Una plaza que se presta: lleva puesto, turno y horario.'
                      : 'Material, equipo u otro concepto: sin puesto, sin turno y '
                            'sin horario.',
                  helperMaxLines: 3,
                  items: [
                    for (final t in TipoDeLinea.values)
                      RisegSelectItem(value: t, label: t.nombre),
                  ],
                  onChanged: (v) => setState(() {
                    _tipo = v ?? TipoDeLinea.personal;

                    // AL PASAR A CONCEPTO SE LIMPIA LO QUE UN CONCEPTO NO TIENE, y no es
                    // cosmética: el servidor responde 422 por cada campo que sobra, y
                    // mandarlos escondidos sería pedir un rechazo por algo que la pantalla
                    // ya no enseña.
                    if (!_tipo.esPersonal) {
                      _puestoId = null;
                      _modalidadId = null;
                      _periodo = null;
                      _horaDeCambio = null;
                      _entradaEscrita = null;
                      _horario.clear();
                      _sueldo.clear();
                      _bono.clear();
                    }

                    _errores.clear();
                  }),
                ),
                const SizedBox(height: AppSpacing.md),
                RisegTextField(
                  key: clavesDeCondicion.nombre,
                  label: 'Nombre de la línea',
                  controller: _nombre,
                  errorText: _errores['nombre'],
                  helperText:
                      'Una línea por cada perfil, turno y costo diferente: «Guardias '
                      'intramuros», «Supervisor».',
                  helperMaxLines: 3,
                  onChanged: (_) => _limpiar('nombre'),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],

              // --- Vigencia -------------------------------------------------
              RisegDateField(
                key: clavesDeCondicion.inicio,
                label: 'Desde',
                value: _inicio,
                errorText: _errores['inicio'],
                helperText: 'El primer día que cobra este precio.',
                onChanged: (v) => setState(() {
                  _inicio = v;
                  _errores.remove('inicio');
                }),
              ),
              const SizedBox(height: AppSpacing.md),
              RisegDateField(
                key: clavesDeCondicion.termino,
                label: 'Hasta (opcional)',
                value: _termino,
                // 🚫 QUITAR LA FECHA, aprobado por el dueño el 25-nov-2026: la ayuda de
                // abajo dice «déjalo vacío si no tiene fecha de fin» y hasta hoy **no se
                // podía vaciar** una vez puesta. El servidor acepta nulo aquí —al crear, al
                // programar y al corregir—, así que lo que faltaba era la pantalla.
                alLimpiar: () => setState(() {
                  _termino = null;
                  _errores.remove('termino');
                }),
                errorText: _errores['termino'],
                // ⚠️ `helperMaxLines` NO ES DECORACIÓN: sin él esta ayuda de tres
                // líneas se cortaba con puntos suspensivos —lo encontró el dueño en su
                // prueba del 18-nov-2026— porque el campo de fecha no lo pasaba a la
                // decoración y Flutter recorta a UNA línea por omisión.
                helperText:
                    'El último día que cobra, incluido. Déjalo vacío si no tiene '
                    'fecha de fin: lo normal es cerrarla o programar la siguiente '
                    'cuando llegue el momento.',
                helperMaxLines: 3,
                onChanged: (v) => setState(() {
                  _termino = v;
                  _errores.remove('termino');
                }),
              ),
              const SizedBox(height: AppSpacing.md),

              // --- Qué se presta --------------------------------------------
              if (_esDePersonal) ...[
                RisegSelect<String>(
                  key: clavesDeCondicion.puesto,
                  label: 'Puesto',
                  value: _puestoId,
                  errorText: _errores['puesto'],
                  helperText: _puestosElegibles.isEmpty
                      ? 'Todavía no hay puestos operativos activos.'
                      : 'Sólo puestos operativos: una condición describe una plaza '
                            'que se presta.',
                  helperMaxLines: 2,
                  items: [
                    for (final p in _puestosElegibles)
                      RisegSelectItem(value: p.id, label: p.nombre),
                  ],
                  onChanged: (v) => setState(() {
                    _puestoId = v;
                    _errores.remove('puesto');
                  }),
                ),
                // 🚫 CREAR EL PUESTO AQUÍ MISMO, sin cerrar el formulario. Antes la
                // pantalla sólo decía dónde se daban de alta, y seguir ese consejo
                // significaba salir y **perder todo lo capturado**.
                if (widget.alCrearPuesto != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: RisegButton(
                      key: clavesDeCondicion.crearPuesto,
                      label: 'Crear un puesto',
                      icon: Icons.add,
                      variant: RisegButtonVariant.ghost,
                      onPressed: _ocupado ? null : _crearPuesto,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
              ],
              const SizedBox(height: AppSpacing.md),
              // --- El turno, sólo en una línea de personal -------------------
              if (_esDePersonal) ...[
                RisegSelect<String?>(
                  key: clavesDeCondicion.modalidad,
                  label: 'Modalidad de turno',
                  value: _modalidadId,
                  errorText: _errores['modalidad'],
                  // ⚠️ LA EXPLICACIÓN DE LA MODALIDAD SE ENSEÑA AQUÍ, y es la mitad del
                  // trabajo de la 0064: lleva cuántas personas hacen falta para cubrir un
                  // puesto 24/7, que es el número que de verdad se usa al cotizar.
                  helperText: modalidad?.explicacion ?? _ayudaDeModalidades,
                  helperMaxLines: 4,
                  // 🚫 YA NO HAY «SIN MODALIDAD», y es la corrección del dueño del
                  // 18-nov-2026: en RISEG ONE la modalidad siempre fue obligatoria, y aquí
                  // era opcional porque la 0019 la dejó nullable — nadie lo decidió.
                  items: [
                    for (final m in _modalidadesElegibles)
                      RisegSelectItem<String?>(value: m.id, label: m.nombre),
                  ],
                  onChanged: (v) => setState(() {
                    _modalidadId = v;

                    // Al cambiar de modalidad, lo que la nueva NO usa se borra. Dejarlo
                    // puesto mandaría un campo sobrante y el servidor contestaría 422 por
                    // algo que la pantalla ya había escondido.
                    if (_modalidad?.pidePeriodo != true) _periodo = null;

                    // ⚠️ **Y LO ESCRITO SE BORRA CON ELLOS**: la misma hora significa otra
                    // plaza con otra duración de turno, así que conservarla dejaría una
                    // derivación hecha con la modalidad vieja.
                    if (_modalidad?.pideHoraDeCambio != true) {
                      _horaDeCambio = null;
                      _entradaEscrita = null;
                    }

                    if (_modalidad?.pideHoraDeCambio == true) _horario.clear();

                    _precargarRejillaSiHaceFalta();

                    _errores
                      ..remove('modalidad')
                      ..remove('periodo')
                      ..remove('horaDeCambio');

                    // 🚫 Y NO SE TOCA LA CANTIDAD QUE SE COBRA. Es dinero y se captura a
                    // mano: ver el comentario de arriba.
                  }),
                ),
                // EL CATÁLOGO VACÍO SE ARREGLA AQUÍ MISMO. Con la modalidad obligatoria,
                // una empresa sin catálogo no podría capturar ni una condición.
                if (_modalidadesElegibles.isEmpty &&
                    widget.alAgregarModalidades != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: RisegButton(
                      key: clavesDeCondicion.agregarModalidades,
                      label: 'Agregar las modalidades recomendadas',
                      icon: Icons.playlist_add,
                      variant: RisegButtonVariant.ghost,
                      onPressed: _ocupado ? null : _agregarModalidades,
                    ),
                  ),
                ],
                // 🚫 **AQUÍ VIVÍA «PERIODO DEL TURNO», Y EL DUEÑO LO QUITÓ el 10-dic-2026
                // (H4): «que escriba el horario y calcule el resto».** Preguntar la hora Y
                // el periodo era pedir dos veces el mismo hecho y dejar que se
                // contradijeran — que es exactamente lo que pasó: 20:00 en una plaza
                // marcada DIURNA. Ahora el periodo **se deriva** de la hora de entrada, y
                // se enseña junto a ella en la ayuda del campo.
                // LA HORA DE CAMBIO, cuando el turno se captura así: UNA sola hora, y de
                // ella sale el horario. 🚫 Y entonces la rejilla semanal no aparece —el
                // ciclo de un 24×24 no cabe en una semana—.
                if (_pideHoraDeCambio) ...[
                  const SizedBox(height: AppSpacing.md),
                  RisegTimeField(
                    key: clavesDeCondicion.horaDeCambio,
                    // 🚫 **«HORA DE ENTRADA», SIN APELLIDO** (H4, 10-dic-2026). Decía «del
                    // turno de DÍA» —que era honesto, porque eso es lo que se guardaba— y
                    // obligaba a quien captura una plaza de noche a hacer la cuenta de
                    // cabeza, o a que la pantalla le rechazara su propia hora. Ahora se
                    // escribe la hora de **esta** plaza y el resto se calcula.
                    label: 'Hora de entrada',
                    value: _entrada,
                    errorText: _errores['horaDeCambio'],
                    helperText: _ayudaDeLaHoraDeCambio(modalidad!),
                    onChanged: (v) => setState(() {
                      _entradaEscrita = v;
                      _errores.remove('horaDeCambio');

                      // LO DERIVADO SE GUARDA EN CUANTO LA HORA SIRVE, y si no sirve se
                      // deja lo que había: el rechazo lo da `_guardar`, nombrando las dos
                      // ventanas. Borrar lo derivado aquí mandaría una condición a medias.
                      final plaza = modalidad.plazaDeLaEntrada(
                        v.hour * 60 + v.minute,
                      );

                      if (plaza == null) return;

                      _periodo = modalidad.pidePeriodo ? plaza.periodo : null;
                      _horaDeCambio = _comoHora(plaza.horaDeCambio);
                    }),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
              ],

              // --- Cuánto ---------------------------------------------------
              //
              // CÓMO SE COTIZÓ, lo primero del dinero: de aquí depende qué precio se pide y
              // cómo se calcula el total. Decisión del dueño del 18-nov-2026.
              RisegSelect<ModoDeCotizacion>(
                key: clavesDeCondicion.modo,
                label: 'Cómo se cotizó',
                value: _modo,
                helperText: _modo.esPorPersona
                    ? 'El total mensual sale de multiplicar: cantidad × precio '
                          'por ${_tipo.porQue}.'
                    : 'Se pactó un total mensual. La cantidad se sigue capturando —la '
                          'operación necesita saber cuántos— pero no multiplica.',
                helperMaxLines: 3,
                items: [
                  for (final m in ModoDeCotizacion.values)
                    RisegSelectItem(value: m, label: m.nombrePara(_tipo)),
                ],
                onChanged: (v) => setState(() {
                  _modo = v ?? ModoDeCotizacion.porPersona;
                  _errores.remove('precio');
                }),
              ),
              const SizedBox(height: AppSpacing.md),
              RisegTextField(
                key: clavesDeCondicion.plazas,
                // 🚫 **«NÚMERO DE ELEMENTOS», nombre del dueño del 19-nov-2026, Y EL ANTERIOR
                // LE HIZO TECLEAR DINERO EN ÉL.** Se llamó «Plazas», luego «Personas en el
                // puesto» y luego «Cantidad que se cobra» —el 14-nov, buscando decir que
                // multiplica el precio—, y en su prueba en pantalla escribió **36000** en este
                // campo creyendo que pedía un importe: «cantidad» en español es **cuánto
                // dinero** tanto como **cuántas cosas**, y junto a un precio gana el dinero.
                //
                // «Elementos» no tiene esa ambigüedad y además es el término que la propia
                // tarjeta ya usaba al leerlo —«2 elementos»—: la pantalla pedía una cosa con
                // un nombre y la mostraba con otro. Lo que multiplica se dice **en la ayuda**,
                // que es donde cabe sin convertir la etiqueta en una frase.
                label: _esDePersonal ? 'Número de elementos' : 'Cantidad',
                controller: _plazas,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                errorText: _errores['plazas'],
                helperText: _modo.esPorPersona
                    ? (_esDePersonal
                          ? 'Cuántas personas cubre esta línea. Si se cotizó por '
                                'persona, multiplica el precio.'
                          : 'Cuántas unidades se cobran. Multiplica el precio.')
                    : 'Con un total mensual pactado, esta cantidad NO multiplica: se '
                          'registra porque la operación necesita saberla.',
                helperMaxLines: 3,
                onChanged: (_) => setState(() => _errores.remove('plazas')),
              ),
              const SizedBox(height: AppSpacing.md),
              RisegTextField(
                key: clavesDeCondicion.precio,
                // EL NOMBRE DEL CAMPO LO DICE EL MODO, no una etiqueta fija: «Precio por
                // plaza» no significaba nada cuando lo pactado es un total. El dueño pidió
                // además que dijera «persona» y no «plaza».
                label: switch ((_modo.esPorPersona, _esDePersonal)) {
                  (true, true) => 'Precio por persona',
                  (true, false) => 'Precio unitario',
                  (false, _) => 'Precio total mensual',
                },
                controller: _precio,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                errorText: _errores['precio'],
                // 🚫 SIN ASTERISCOS: el `helperText` es texto plano y los dos que había se
                // veían literales en pantalla —lo encontró el dueño el 18-nov-2026—.
                helperText: _modo.esPorPersona
                    ? 'Mensual y por cada uno, en $_moneda. Cero es válido: existe el '
                          'servicio de cortesía o incluido.'
                    : 'Lo que se cobra al mes en total, en $_moneda. Cero es válido: '
                          'existe el servicio de cortesía o incluido.',
                helperMaxLines: 3,
                onChanged: (_) => setState(() => _errores.remove('precio')),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: RisegSelect<String>(
                      key: clavesDeCondicion.moneda,
                      label: 'Moneda',
                      value: _moneda,
                      items: const [
                        RisegSelectItem(value: 'MXN', label: 'MXN · pesos'),
                        RisegSelectItem(value: 'USD', label: 'USD · dólares'),
                      ],
                      onChanged: (v) => setState(() => _moneda = v ?? 'MXN'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: RisegSelect<TratamientoDeIva>(
                      key: clavesDeCondicion.iva,
                      label: 'IVA',
                      value: _iva,
                      // 🚫 «No aplica» NO ES UN HUECO: hay servicios que se cobran sin
                      // documento fiscal, y el dueño lo dijo así. Tratar el IVA como
                      // obligatorio obligaría a elegir una respuesta falsa.
                      helperText: _iva == TratamientoDeIva.noAplica
                          ? 'Este servicio no se factura.'
                          : null,
                      items: [
                        for (final t in TratamientoDeIva.values)
                          RisegSelectItem(value: t, label: t.nombre),
                      ],
                      onChanged: (v) =>
                          setState(() => _iva = v ?? TratamientoDeIva.masIva),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // EL TOTAL MENSUAL, GRANDE Y CLARO, en los dos modos: es la cifra por la que
              // se pregunta, y el dueño pidió que se viera. Se calcula aquí sólo para
              // ENSEÑARLA mientras se captura; la que se guarda la deriva el servidor.
              _TotalMensual(
                key: clavesDeCondicion.total,
                menores: _totalEnPantalla,
                moneda: _moneda,
                detalle: _detalleDelTotal,
              ),
              const SizedBox(height: AppSpacing.md),
              RisegTextField(
                key: clavesDeCondicion.descripcion,
                label: 'Descripción (opcional)',
                controller: _descripcion,
                maxLines: 2,
                errorText: _errores['descripcion'],
                helperText: 'Lo que hace falta decir de esta línea en particular.',
                onChanged: (_) => _limpiar('descripcion'),
              ),
              const SizedBox(height: AppSpacing.md),
              // OBSERVACIONES: el campo que RISEG ONE siempre tuvo y que se había perdido
              // en la mudanza. Lo encontró la tabla de paridad del 18-nov-2026.
              RisegTextField(
                key: clavesDeCondicion.observaciones,
                label: 'Observaciones (opcional)',
                controller: _observaciones,
                maxLines: 2,
                errorText: _errores['observaciones'],
                helperText: 'Lo que conviene recordar de cómo se pactó.',
                onChanged: (_) => _limpiar('observaciones'),
              ),

              // --- El horario -----------------------------------------------
              //
              // 🚫 SÓLO CUANDO EL CATÁLOGO DE LA MODALIDAD LO DICE. Antes se enseñaba
              // SIEMPRE —en RISEG ONE sólo aparece en «Personalizado»— y en un turno
              // rotativo la rejilla ni siquiera puede representar el ciclo.
              if (_pideRejilla) ...[
                const SizedBox(height: AppSpacing.lg),
                _RejillaSemanal(
                  bloques: _horario,
                  alCambiar: () => setState(() {}),
                ),
              ],

              // --- El sueldo de referencia, sólo en la primera ---------------
              if (widget.pideSueldoDeReferencia && _esDePersonal) ...[
                const SizedBox(height: AppSpacing.lg),
                RisegFormSection(
                  title: 'Sueldo de referencia (para ofrecer el puesto)',
                  description:
                      'Lo que se ofrece al reclutar para esta línea. 🚫 NO es el '
                      'sueldo de nadie: pre-llena el formulario al asignar personal, '
                      'y el sueldo real de cada persona vive en su asignación. '
                      'Se puede cambiar después sin tocar el precio del cliente.',
                  children: [
                    RisegTextField(
                      key: clavesDeCondicion.sueldo,
                      label: 'Sueldo mensual (opcional)',
                      controller: _sueldo,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      errorText: _errores['sueldo'],
                      helperText:
                          'Déjalo vacío si no hay cifra. Vacío NO es cero: un cero '
                          'se leería como «se ofrece el puesto por nada».',
                      helperMaxLines: 3,
                      onChanged: (_) => _limpiar('sueldo'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    RisegTextField(
                      key: clavesDeCondicion.bono,
                      label: 'Bono (opcional)',
                      controller: _bono,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      errorText: _errores['bono'],
                      helperText: 'Cero sí es una respuesta: «este puesto no lleva bono».',
                      helperMaxLines: 2,
                      onChanged: (_) => _limpiar('bono'),
                    ),
                  ],
                ),
              ],

              // --- El motivo, sólo al corregir la vigente --------------------
              if (widget.pideMotivo) ...[
                const SizedBox(height: AppSpacing.lg),
                RisegTextField(
                  key: clavesDeCondicion.motivo,
                  label: 'Motivo de la corrección',
                  controller: _motivo,
                  maxLines: 2,
                  errorText: _errores['motivo'],
                  helperText:
                      'Esta condición está cobrando, así que la corrección queda en '
                      'la bitácora con su razón. En seis meses alguien preguntará.',
                  helperMaxLines: 3,
                  onChanged: (_) => _limpiar('motivo'),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: clavesDeCondicion.guardar,
          onPressed: _guardar,
          child: const Text('Guardar'),
        ),
      ],
    );
  }

  /// El tope de la descripción. **Lo fija el servidor**, no la pantalla: su validación
  /// rechaza por encima, así que un número mayor aquí dejaría pasar un formulario para que
  /// el servidor lo rechazara después.
  static const int _maxDescripcion = 500;

  /// El techo de la cantidad que se cobra, **el mismo que el servidor** (0066).
  static const int _maxCantidad = 999;

  // 🚫 **LA VENTANA DE LA ENTRADA DEL TURNO DE DÍA SE MUDÓ A `ModalidadDeTurno`** el
  // 10-dic-2026, al derivar la plaza de la hora (H4): la regla que la usa vive ahí, y una
  // ventana en la pantalla con su regla en el modelo son dos piezas que se separan. Se lee
  // como `ModalidadDeTurno.entradaDiurnaMinima`.

  /// Desde cuántos se pregunta «¿seguro?» antes de guardar.
  ///
  /// 🚫 **DECISIÓN DEL DUEÑO, 18-nov-2026: cincuenta.** Capturó 30 000 personas por 15 000
  /// pesos —450 millones— y nada preguntó. El techo y la confirmación son **dos cosas
  /// distintas**: el techo impide lo imposible, y esto hace mirar lo improbable.
  static const int _cantidadQueConfirma = 50;

  static const String _ayudaDeModalidades =
      'Cada modalidad trae su explicación, con cuántas personas hacen falta para '
      'cubrir un puesto 24/7. Se editan en el catálogo de turnos.';

  void _limpiar(String campo) {
    if (_errores.containsKey(campo)) setState(() => _errores.remove(campo));
  }

  bool _mismoHorario() {
    if (_horario.length != _horarioInicial.length) return false;

    for (var i = 0; i < _horario.length; i++) {
      if (_horario[i] != _horarioInicial[i]) return false;
    }

    return true;
  }

  // =========================================================================
  // Guardar
  // =========================================================================

  Future<void> _guardar() async {
    final errores = <String, String>{};

    if (widget.pideNombre && _nombre.text.trim().isEmpty) {
      errores['nombre'] = 'Ponle nombre a la línea.';
    }

    if (_inicio == null) errores['inicio'] = 'Falta la fecha desde la que cobra.';

    if (_inicio != null && _termino != null && _termino!.isBefore(_inicio!)) {
      errores['termino'] = 'No puede terminar antes de empezar.';
    }

    // LO QUE SÓLO EXISTE EN UNA LÍNEA DE PERSONAL. En un concepto no se pide ninguna de las
    // tres cosas, y mandarlas respondería 422.
    if (_esDePersonal) {
      if (_puestoId == null) errores['puesto'] = 'Elige el puesto de la plaza.';

      // 🚫 OBLIGATORIA DESDE LA 0066: antes se podía guardar «Sin modalidad» y el servidor
      // lo aceptaba, que es la deriva que la tabla de paridad encontró.
      if (_modalidadId == null) {
        errores['modalidad'] = _modalidadesElegibles.isEmpty
            ? 'No hay modalidades en el catálogo: agrega las recomendadas.'
            : 'Elige la modalidad del turno.';
      }

      // 🚫 **EL PERIODO YA NO SE COMPRUEBA PORQUE YA NO SE PIDE** (H4): se deriva de la hora
      // de entrada, así que lo único que puede faltar es la hora.
      if (_pideHoraDeCambio && _entrada == null) {
        errores['horaDeCambio'] = 'Di a qué hora entra el turno.';
      }

      // 🚫 **LA HORA TIENE QUE DESCRIBIR UNA DE LAS DOS PLAZAS** (H4, 10-dic-2026). Antes
      // esto exigía que la hora cayera entre las 05:00 y las 11:00 —la del turno de día— y
      // por eso rechazaba las 21:00, que es una plaza de noche perfectamente normal.
      //
      // ⚠️ **SIGUE RECHAZANDO LO MISMO QUE ANTES, menos la mitad que era un falso negativo:**
      // con 14:00 no hay plaza que lo explique, y el mensaje **nombra las dos ventanas** en
      // vez de una. La ventana sale del modelo, que es donde vive la regla.
      //
      // Comprobarlo aquí ahorra el viaje; el 422 `hora_de_entrada_fuera_de_ventana` sigue
      // siendo la garantía, no esto.
      if (_modalidad case final modalidad? when modalidad.pidePeriodo) {
        if (_entrada case final hora?) {
          final minuto = hora.hour * 60 + hora.minute;

          if (modalidad.plazaDeLaEntrada(minuto) == null) {
            errores['horaDeCambio'] = _horaQueNoEsDeNadie(modalidad);
          }
        }
      }
    }

    final plazas = int.tryParse(_plazas.text.trim());

    if (plazas == null || plazas <= 0) {
      errores['plazas'] = 'Tiene que ser un número mayor que cero.';
    }

    // EL TECHO, el mismo que el servidor: 999. Decirlo aquí ahorra un viaje, y el servidor
    // lo vuelve a comprobar porque la pantalla no es una garantía.
    if (plazas != null && plazas > _maxCantidad) {
      errores['plazas'] = 'Son demasiados para una sola línea: repártelos en varias.';
    }

    final precio = menoresDeTexto(_precio.text);

    if (precio == null) {
      errores['precio'] = 'Escribe el precio, por ejemplo 15000 o 15000.50.';
    }

    // ⚠️ EL MENSAJE NO DICE EL NÚMERO, y no es por el candado de textos —que lo cazó
    // porque «500» se parece a un código de estado—: es que decirle a alguien «admite
    // hasta 500 caracteres» le hace CONTAR. Lo que necesita saber es que se pasó y que
    // tiene que recortar. El tope sigue siendo el del servidor, en la constante.
    if (_descripcion.text.trim().length > _maxDescripcion) {
      errores['descripcion'] = 'Se pasó de largo: recórtala un poco.';
    }

    // EL SUELDO Y EL BONO, cada uno con su regla: el sueldo no admite cero y el bono sí.
    int? sueldo;
    int? bono;

    if (widget.pideSueldoDeReferencia) {
      final textoDelSueldo = _sueldo.text.trim();
      final textoDelBono = _bono.text.trim();

      if (textoDelSueldo.isNotEmpty) {
        sueldo = menoresDeTexto(textoDelSueldo);

        if (sueldo == null || sueldo <= 0) {
          errores['sueldo'] = 'Tiene que ser mayor que cero. Si no hay cifra, déjalo vacío.';
        }
      }

      if (textoDelBono.isNotEmpty) {
        bono = menoresDeTexto(textoDelBono);

        if (bono == null) errores['bono'] = 'Escribe una cantidad, por ejemplo 1000.';

        // UN BONO SIN SUELDO NO SE PUEDE GUARDAR, y el servidor lo rechazaría: la fila
        // lleva el sueldo como obligatorio. Se dice aquí para no gastar un viaje.
        if (sueldo == null && errores['sueldo'] == null) {
          errores['sueldo'] = 'Si capturas un bono, el sueldo también hace falta.';
        }
      }
    }

    if (widget.pideMotivo && _motivo.text.trim().isEmpty) {
      errores['motivo'] = 'Di por qué se corrige: es la condición que está cobrando.';
    }

    // LOS BLOQUES, cada uno completo o ninguno. Cero bloques es válido.
    for (final bloque in _horario) {
      if (bloque.inicio == null || bloque.fin == null) {
        errores['horario'] = 'Hay un bloque sin hora de inicio o de fin.';
        break;
      }
    }

    if (errores.isNotEmpty) {
      setState(() {
        _errores
          ..clear()
          ..addAll(errores);
      });

      if (errores['horario'] case final mensaje?) {
        RisegFeedback.showError(context, mensaje);
      }

      return;
    }

    // LA CONFIRMACIÓN DE UNA CANTIDAD GRANDE, con el total escrito dentro: lo que el dueño
    // pidió al ver pasar 450 millones sin una pregunta.
    if (plazas! >= _cantidadQueConfirma) {
      final total = _totalEnPantalla;

      final seguro = await RisegDialog.showConfirmation(
        context: context,
        title: '¿$plazas en una sola línea?',
        message: total == null
            ? 'Son muchos para una sola línea. Revisa la cantidad antes de guardar.'
            : 'Esta línea cobraría '
                  '${Monto(moneda: _moneda, menores: total).enPantalla} al mes. '
                  'Revisa la cantidad y el precio antes de guardar.',
        confirmLabel: 'Sí, es correcto',
        cancelLabel: 'Volver a revisar',
      );

      if (seguro != true || !mounted) return;
    }

    if (!mounted) return;

    Navigator.of(context).pop(
      ResultadoDeCondicion(
        nombre: _nombre.text.trim().isEmpty ? null : _nombre.text.trim(),
        tipo: _tipo,
        condicion: CondicionEnviada(
          // `deFechaLocal` y no el constructor a secas: lo que la persona eligió es un día
          // del calendario, no un instante, y aplicarle el desplazamiento de zona lo
          // movería un día.
          inicio: DiaDeNegocio.deFechaLocal(_inicio!),
          termino: _termino == null ? null : DiaDeNegocio.deFechaLocal(_termino!),
          puestoId: _puestoId,
          modalidadId: _modalidadId,
          periodo: _periodo,
          horaDeCambioMinuto: _horaDeCambio == null
              ? null
              : _horaDeCambio!.hour * 60 + _horaDeCambio!.minute,
          plazas: plazas,
          modo: _modo,
          // UNO DE LOS DOS, SEGÚN EL MODO: el otro viaja nulo. El mismo campo de texto
          // alimenta los dos porque sólo uno se enseña a la vez.
          precioUnitarioMenores: _modo.esPorPersona ? precio : null,
          totalMensualMenores: _modo.esPorPersona ? null : precio,
          moneda: _moneda,
          iva: _iva,
          descripcion: _descripcion.text.trim().isEmpty
              ? null
              : _descripcion.text.trim(),
          observaciones: _observaciones.text.trim().isEmpty
              ? null
              : _observaciones.text.trim(),
          horarios: [
            for (final b in _horario)
              HorarioEnviado(
                dia: b.dia,
                inicioMinuto: b.inicio!.hour * 60 + b.inicio!.minute,
                finMinuto: _finEnMinutos(b.fin!),
              ),
          ],
        ),
        sueldoDeReferenciaMenores: sueldo,
        bonoDeReferenciaMenores: bono,
        motivo: widget.pideMotivo ? _motivo.text.trim() : null,
      ),
    );
  }

  /// ⚠️ **00:00 COMO FIN SIGNIFICA 1440**, la medianoche como FINAL del día.
  ///
  /// El reloj del sistema no sabe decir «24:00» y el contrato exige `1..1440`, así que un
  /// cero se mandaría como un fin inválido. Convertirlo aquí es lo que hace que «de 20:00 a
  /// medianoche» se pueda capturar.
  static int _finEnMinutos(TimeOfDay fin) {
    final minutos = fin.hour * 60 + fin.minute;

    return minutos == 0 ? 1440 : minutos;
  }

  static DateTime? _comoFecha(DiaDeNegocio? dia) => dia?.comoFechaLocal;

  static TimeOfDay _comoHora(int minuto) {
    // 1440 vuelve a ser 00:00 en el reloj, que es cómo se capturó.
    final normalizado = minuto % 1440;

    return TimeOfDay(hour: normalizado ~/ 60, minute: normalizado % 60);
  }

}

/// El **total mensual**, grande y claro, con la cuenta debajo.
///
/// 🚫 **Es la cifra por la que se pregunta**, y el dueño pidió verla en los dos modos: con
/// un precio por persona nadie multiplica de cabeza, y con un total pactado hay que poder
/// comprobar que es el que se negoció.
///
/// ⚠️ **Y no es la verdad: la calcula el servidor.** Esto acompaña a quien captura. Cuando
/// falta un dato **no enseña cero**, porque «no hay dato» y «cobra cero» son cosas
/// distintas y las dos existen.
class _TotalMensual extends StatelessWidget {
  const _TotalMensual({
    required this.menores,
    required this.moneda,
    required this.detalle,
    super.key,
  });

  final int? menores;
  final String moneda;
  final String detalle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOTAL MENSUAL',
            style: AppTypography.label.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            menores == null
                ? 'Falta un dato'
                : Monto(moneda: moneda, menores: menores!).enPantalla,
            style: AppTypography.heading2.copyWith(color: colors.textPrimary),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(detalle, style: AppTypography.caption.copyWith(color: colors.textMuted)),
        ],
      ),
    );
  }
}

/// Un bloque del horario mientras se edita. Mutable a propósito: es estado de formulario.
class _BloqueEditable {
  _BloqueEditable({required this.dia, this.inicio, this.fin});

  int dia;
  TimeOfDay? inicio;
  TimeOfDay? fin;

  @override
  bool operator ==(Object other) =>
      other is _BloqueEditable &&
      other.dia == dia &&
      other.inicio == inicio &&
      other.fin == fin;

  @override
  int get hashCode => Object.hash(dia, inicio, fin);
}

/// El editor del horario semanal: bloques que se añaden y se quitan.
///
/// ## Por qué bloques y no una rejilla de casillas
///
/// Un turno de 24 horas cruza la medianoche y **dos días contiguos no son dos bloques**: son
/// uno que empieza un día y acaba el siguiente. Una rejilla de casillas por hora no puede
/// expresar eso sin inventar una convención, y la convención es exactamente lo que el
/// servidor ya decidió —`inicio == fin` son 24 horas, `fin` menor que `inicio` cruza—.
///
/// **Cero bloques es válido** y significa «sin horario semanal fijo»: un servicio por
/// disponibilidad o bolsa de horas no tiene rejilla. Exigir al menos uno obligaría a inventar
/// un bloque falso de 00:00 a 24:00, que es almacenar un dato que nadie distinguirá después
/// del verdadero.
class _RejillaSemanal extends StatelessWidget {
  const _RejillaSemanal({required this.bloques, required this.alCambiar});

  final List<_BloqueEditable> bloques;
  final VoidCallback alCambiar;

  static const List<String> _dias = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];

  @override
  Widget build(BuildContext context) => RisegFormSection(
    title: 'Horario semanal',
    description:
        'Un bloque por cada tramo que se cubre. Un día sin bloque es descanso. '
        'Si no hay horario fijo —disponibilidad, bolsa de horas—, déjalo vacío.',
    children: [
      if (bloques.isEmpty)
        const Text('Sin horario semanal fijo.', style: AppTypography.caption)
      else
        for (var i = 0; i < bloques.length; i++) ...[
          _FilaDeBloque(
            bloque: bloques[i],
            numero: i + 1,
            dias: _dias,
            alCambiar: alCambiar,
            alQuitar: () {
              bloques.removeAt(i);
              alCambiar();
            },
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      const SizedBox(height: AppSpacing.sm),
      RisegButton(
        label: 'Añadir bloque',
        icon: Icons.add,
        variant: RisegButtonVariant.secondary,
        size: RisegButtonSize.compact,
        onPressed: () {
          bloques.add(
            _BloqueEditable(
              // El día siguiente al último, para que capturar una semana sea pulsar siete
              // veces y ajustar las horas, no elegir el día cada vez.
              dia: bloques.isEmpty ? 1 : (bloques.last.dia % 7) + 1,
              inicio: bloques.lastOrNull?.inicio,
              fin: bloques.lastOrNull?.fin,
            ),
          );

          alCambiar();
        },
      ),
    ],
  );
}

class _FilaDeBloque extends StatelessWidget {
  const _FilaDeBloque({
    required this.bloque,
    required this.numero,
    required this.dias,
    required this.alCambiar,
    required this.alQuitar,
  });

  final _BloqueEditable bloque;
  final int numero;
  final List<String> dias;
  final VoidCallback alCambiar;
  final VoidCallback alQuitar;

  @override
  Widget build(BuildContext context) {
    final cruza =
        bloque.inicio != null &&
        bloque.fin != null &&
        (_minutos(bloque.fin!) <= _minutos(bloque.inicio!));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: RisegSelect<int>(
            label: 'Día $numero',
            value: bloque.dia,
            items: [
              for (var d = 1; d <= 7; d++)
                RisegSelectItem(value: d, label: dias[d - 1]),
            ],
            onChanged: (v) {
              bloque.dia = v ?? bloque.dia;
              alCambiar();
            },
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 3,
          child: RisegTimeField(
            label: 'Entra',
            value: bloque.inicio,
            onChanged: (v) {
              bloque.inicio = v;
              alCambiar();
            },
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 3,
          child: RisegTimeField(
            label: 'Sale',
            value: bloque.fin,
            // ⚠️ LA REGLA DE 00:00 SE DICE EN PANTALLA, porque es la clase de cosa que
            // alguien descubriría por accidente: el reloj no sabe decir «24:00».
            helperText: cruza
                ? 'Termina al día siguiente.'
                : '00:00 es la medianoche del final del día.',
            onChanged: (v) {
              bloque.fin = v;
              alCambiar();
            },
          ),
        ),
        IconButton(
          onPressed: alQuitar,
          icon: const Icon(Icons.close),
          tooltip: 'Quitar este bloque',
        ),
      ],
    );
  }

  static int _minutos(TimeOfDay hora) => hora.hour * 60 + hora.minute;
}

// ===========================================================================
// Cerrar la condición vigente
// ===========================================================================

/// Lo que el diálogo de cierre devuelve.
class CierreDeCondicion {
  const CierreDeCondicion({required this.termino, required this.motivo});

  final DiaDeNegocio termino;
  final String motivo;
}

/// **Poner** —o **cambiar**— el último día de cobro: la fecha y por qué.
///
/// ## 🚫 Son DOS actos, y este diálogo dice cuál de los dos es
///
/// Decisión del dueño del 19 de noviembre de 2026, de su prueba de cierre de C3: «Dejar de
/// cobrar» se podía guardar **dos veces** sobre una condición que ya tenía fecha, y le movía
/// la fecha **sin decir nada**. **Poner** cierra algo que cobraba sin fin; **cambiar**
/// corrige una baja ya decidida. Cada uno tiene su ruta, su código de error y su motivo.
///
/// [terminoActual] es lo que los distingue: nulo es **poner** —y la fecha por omisión es
/// hoy—, y con valor es **cambiar**, con esa fecha precargada.
///
/// ## 🚫 La fecha no se asume, y el motivo no es opcional
///
/// Cerrar con el día equivocado es **facturar un mes de más o de menos**, y el día en que
/// algo dejó de operar lo sabe quien lo cierra, no el reloj del servidor. El motivo queda en
/// la bitácora: «se cerró» sin razón no se puede auditar.
///
/// ## Y se dice qué NO es
///
/// Esto **no retira la línea**: la línea sigue existiendo y se le puede poner otra condición
/// después. Lo que deja de pasar es que cobre.
Future<CierreDeCondicion?> mostrarDialogoDeCierre(
  BuildContext context, {
  required String nombreDeLaLinea,
  required DiaDeNegocio hoy,
  required DiaDeNegocio? inicioDeLaVigente,
  DiaDeNegocio? terminoActual,
}) {
  final cambiando = terminoActual != null;

  DateTime? termino = (terminoActual ?? hoy).comoFechaLocal;
  final motivo = TextEditingController();
  String? errorDeFecha;
  String? errorDeMotivo;

  // ⚠️ EL SELECTOR NO DEJA ELEGIR UN DÍA ANTERIOR AL INICIO DE LA VIGENTE, porque el
  // servidor lo rechaza con su propio código. Impedirlo aquí ahorra el viaje; el 422 sigue
  // siendo la garantía, no esto.
  final minima = inicioDeLaVigente?.comoFechaLocal;

  return RisegDialog.showForm<CierreDeCondicion>(
    context: context,
    title: cambiando
        ? 'Cambiar el último día de cobro de «$nombreDeLaLinea»'
        : 'Poner el último día de cobro de «$nombreDeLaLinea»',
    confirmLabel: cambiando ? 'Cambiar la fecha' : 'Poner la fecha',
    cancelLabel: 'Cancelar',
    destructive: true,
    contentBuilder: (_) => StatefulBuilder(
      builder: (contexto, refrescar) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cambiando
                // ⚠️ SE DICE QUE SE PUEDE ALARGAR, porque es lo que trae a alguien aquí: una
                // baja capturada con una fecha más corta de la que el cliente acabó pidiendo.
                ? 'Corrige una baja ya decidida. Puedes acercar la fecha o alejarla, '
                      'mientras quepa en la vigencia del servicio.\n\n'
                      'Para que la línea vuelva a cobrar sin fin hay que reactivarla: '
                      'aquí la fecha no se puede quitar.'
                : 'La condición se queda entera en el historial con su precio: lo único '
                      'que cambia es que gana fecha de término.\n\n'
                      'Esto NO retira la línea: se le puede poner otra condición después.',
            style: AppTypography.caption,
          ),
          const SizedBox(height: AppSpacing.md),
          RisegDateField(
            key: clavesDeCierre.ultimoDia,
            label: 'Último día que cobra',
            value: termino,
            firstDate: minima,
            errorText: errorDeFecha,
            helperText: 'Incluido: ese día todavía se factura.',
            onChanged: (v) => refrescar(() {
              termino = v;
              errorDeFecha = null;
            }),
          ),
          const SizedBox(height: AppSpacing.md),
          RisegTextField(
            key: clavesDeCierre.motivo,
            label: 'Motivo',
            controller: motivo,
            maxLines: 2,
            errorText: errorDeMotivo,
            helperText: cambiando
                ? 'Por qué cambia la fecha. Queda en la bitácora.'
                : 'Por qué deja de cobrar. Queda en la bitácora.',
            onChanged: (_) {
              if (errorDeMotivo != null) refrescar(() => errorDeMotivo = null);
            },
          ),
        ],
      ),
    ),
    onConfirm: () async {
      final fecha = termino;
      final razon = motivo.text.trim();

      if (fecha == null) errorDeFecha = 'Falta la fecha.';

      if (razon.isEmpty) {
        errorDeMotivo = cambiando
            ? 'Di por qué cambia la fecha.'
            : 'Di por qué deja de cobrar.';
      }

      if (fecha == null || razon.isEmpty) return null;

      return CierreDeCondicion(
        termino: DiaDeNegocio.deFechaLocal(fecha),
        motivo: razon,
      );
    },
  ).whenComplete(motivo.dispose);
}

/// Lo que el diálogo de retiro devuelve. [ultimoDiaQueCobra] es nulo cuando la línea **no
/// cobraba nada**: entonces no hay condición que cerrar y el servidor sólo la retira.
class RetiroDeLinea {
  const RetiroDeLinea({required this.motivo, required this.ultimoDiaQueCobra});

  final String motivo;
  final DiaDeNegocio? ultimoDiaQueCobra;
}

/// **Retirar la línea**: el último día que cobra y por qué, en un solo acto.
///
/// ## 🚫 Por qué este diálogo pide una fecha, desde el 19 de noviembre de 2026
///
/// Hasta ese día retirar **no dejaba de cobrar** —la condición seguía abierta— y el diálogo
/// se limitaba a advertirlo. El dueño lo probó en pantalla, retiró dos líneas, vio el importe
/// quedarse igual y lo zanjó: «entiendo la regla, pero en la práctica confunde». Ahora
/// retirar **cierra la condición vigente y retira la línea en una transacción**, así que la
/// pantalla pide lo único que el servidor no puede saber: **hasta qué día se cobra**.
///
/// ## Y por omisión es hoy, no una fecha vacía
///
/// Es lo que el dueño pidió, y es lo honesto: quien retira una línea casi siempre lo hace el
/// día en que dejó de operar. La fecha sigue siendo **editable** —y el día es **inclusivo**—
/// porque un aviso del cliente puede llegar tarde.
///
/// ## Sin condición vigente, sin fecha
///
/// Entonces no hay nada que cerrar y **mandar una fecha responde 422**. El diálogo no la pide
/// y dice por qué, en lugar de ofrecer un campo que el servidor va a rechazar.
Future<RetiroDeLinea?> mostrarDialogoDeRetiro(
  BuildContext context, {
  required String nombreDeLaLinea,
  required DiaDeNegocio hoy,
  required DiaDeNegocio? inicioDeLaVigente,
  required bool cobraAlgo,
}) {
  DateTime? termino = cobraAlgo ? hoy.comoFechaLocal : null;
  final motivo = TextEditingController();
  String? errorDeFecha;
  String? errorDeMotivo;

  final minima = inicioDeLaVigente?.comoFechaLocal;

  return RisegDialog.showForm<RetiroDeLinea>(
    context: context,
    // 🚫 «DAR DE BAJA» Y NO «RETIRAR», por decisión del dueño del 19-nov-2026: en líneas
    // activas es la ÚNICA acción de dinero, y su nombre tiene que decir lo que hace —la línea
    // deja de cobrar— y no en qué estado la deja.
    title: 'Dar de baja «$nombreDeLaLinea»',
    confirmLabel: 'Dar de baja',
    cancelLabel: 'Cancelar',
    destructive: true,
    contentBuilder: (_) => StatefulBuilder(
      builder: (contexto, refrescar) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cobraAlgo
                ? 'Retirar hace dos cosas a la vez: la línea deja de cobrar el día '
                      'que elijas y no volverá a admitir condiciones nuevas.\n\n'
                      'Su condición se queda entera en el historial con su precio.'
                : 'Esta línea no cobra nada, así que retirar sólo impide ponerle '
                      'condiciones nuevas. No hay nada que cerrar.',
            style: AppTypography.caption,
          ),
          const SizedBox(height: AppSpacing.md),
          if (cobraAlgo) ...[
            RisegDateField(
              key: clavesDeRetiro.ultimoDia,
              label: 'Último día que cobra',
              value: termino,
              firstDate: minima,
              errorText: errorDeFecha,
              helperText: 'Incluido: ese día todavía se factura.',
              onChanged: (v) => refrescar(() {
                termino = v;
                errorDeFecha = null;
              }),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          RisegTextField(
            key: clavesDeRetiro.motivo,
            label: 'Motivo',
            controller: motivo,
            maxLines: 2,
            errorText: errorDeMotivo,
            helperText: 'Por qué se retira. Queda en la bitácora.',
            onChanged: (_) {
              if (errorDeMotivo != null) refrescar(() => errorDeMotivo = null);
            },
          ),
        ],
      ),
    ),
    onConfirm: () async {
      final fecha = termino;
      final razon = motivo.text.trim();

      if (cobraAlgo && fecha == null) errorDeFecha = 'Falta la fecha.';
      if (razon.isEmpty) errorDeMotivo = 'Di por qué se retira.';

      if ((cobraAlgo && fecha == null) || razon.isEmpty) return null;

      return RetiroDeLinea(
        motivo: razon,
        ultimoDiaQueCobra: fecha == null
            ? null
            : DiaDeNegocio.deFechaLocal(fecha),
      );
    },
  ).whenComplete(motivo.dispose);
}

/// Las llaves del diálogo de retiro, para que su prueba toque los campos y no el orden.
const clavesDeRetiro = _ClavesDeRetiro();

class _ClavesDeRetiro {
  const _ClavesDeRetiro();

  Key get ultimoDia => const Key('retiro-ultimo-dia');
  Key get motivo => const Key('retiro-motivo');
}

/// Las llaves del diálogo de cierre. **Las estrenó una prueba que no podía encontrar su
/// campo de motivo** y acabó pescando por tipo de widget: una prueba que busca «el último
/// `TextField` del diálogo» mide el orden de la pantalla, no lo que afirma.
const clavesDeCierre = _ClavesDeCierre();

class _ClavesDeCierre {
  const _ClavesDeCierre();

  Key get ultimoDia => const Key('cierre-ultimo-dia');
  Key get motivo => const Key('cierre-motivo');
}

/// Las llaves del diálogo de **cancelar la programada** (D-84).
const clavesDeCancelacion = _ClavesDeCancelacion();

class _ClavesDeCancelacion {
  const _ClavesDeCancelacion();

  Key get sinTermino => const Key('cancelar-sin-termino');
  Key get errorDeSalida => const Key('cancelar-error-de-salida');
  Key get mismaFecha => const Key('cancelar-misma-fecha');
  Key get otraFecha => const Key('cancelar-otra-fecha');
  Key get fecha => const Key('cancelar-fecha');
  Key get motivo => const Key('cancelar-motivo');
}

/// Las tres salidas que el servidor admite para la condición vigente al cancelar la
/// programada que la cerró (D-84). **Lista cerrada**, y los códigos son el contrato.
enum SalidaDeLaVigente {
  sinTermino('sin_termino'),
  mismaFecha('misma_fecha'),
  otraFecha('otra_fecha');

  const SalidaDeLaVigente(this.codigo);

  final String codigo;
}

/// Lo que el diálogo de cancelación devuelve.
///
/// [salida] es nula cuando esa programación **no cerró ninguna condición**: entonces el
/// diálogo no preguntó nada y cancelar sólo borra.
class CancelacionDeProgramada {
  const CancelacionDeProgramada({this.salida, this.termino, this.motivo});

  final SalidaDeLaVigente? salida;
  final DiaDeNegocio? termino;
  final String? motivo;
}

/// **Cancelar la condición programada** — y, si esa programación cerró la vigente, decidir
/// qué pasa con ella **en el mismo acto**.
///
/// ## 🚫 Por qué este diálogo pregunta, desde el 24 de noviembre de 2026 (D-84)
///
/// Porque programar la siguiente **cierra la vigente el día anterior**. El caso real es
/// **programar en noviembre el aumento de enero**: la vigente queda cerrada el **31-dic**, y
/// si el cliente no acepta el aumento y se cancela la programada, **la línea deja de cobrar
/// el 1-ene sin que nadie lo decida y sin aviso**. Lo dijo el dueño con esas palabras al
/// rechazar que esto quedara como deuda.
///
/// ## Y sólo pregunta cuando hay algo que decidir
///
/// Si [cerroLaVigente] es falso —la fecha de la vigente la puso una persona, o no hay
/// vigente—, esto es la confirmación de antes: cancelar y nada más. **Quién lo sabe es el
/// servidor**, que lo manda en `closedTermId`; la pantalla no lo deduce de las fechas.
///
/// ## 🚫 NINGUNA VIENE MARCADA, y es decisión del dueño (25-nov-2026)
///
/// «Sigue cobrando sin fecha» venía preseleccionada —es lo más común— y él lo quitó con el
/// caso que lo rompe: **si la fecha la puso a propósito, confirmar sin mirar la REABRE**. Una
/// opción marcada es una decisión que el diálogo tomó por él, y aquí las tres mueven dinero.
/// Sin elegir, «Cancelar la condición» no manda nada y lo dice.
///
/// **Y la primera opción respeta la vida del servicio:** si el servicio tiene término, una
/// condición no puede quedar sin fin, así que la opción dice **hasta el término del
/// servicio** y lo nombra, en lugar de ofrecer un «sin fin» que el motor rechazaría.
Future<CancelacionDeProgramada?> mostrarDialogoDeCancelacion(
  BuildContext context, {
  required String nombreDeLaLinea,
  required bool cerroLaVigente,
  required DiaDeNegocio? terminoDeLaVigente,
  required DiaDeNegocio? inicioDeLaVigente,
  required DiaDeNegocio? terminoDelServicio,
}) {
  if (!cerroLaVigente) {
    return RisegDialog.showConfirmation(
      context: context,
      title: 'Cancelar la condición programada de «$nombreDeLaLinea»',
      message:
          'Nunca entró en vigor, así que se elimina y no deja historia.\n\n'
          'Lo que está cobrando hoy NO cambia: su último día de cobro se decidió '
          'aparte, así que se queda como está.',
      confirmLabel: 'Cancelar la condición',
      cancelLabel: 'Dejarla',
      destructive: true,
    ).then((si) => si == true ? const CancelacionDeProgramada() : null);
  }

  // 🚫 NULA A PROPÓSITO: ninguna de las tres viene marcada (dueño, 25-nov-2026).
  SalidaDeLaVigente? salida;
  DateTime? termino = (terminoDeLaVigente ?? terminoDelServicio)?.comoFechaLocal;
  final motivo = TextEditingController();
  String? errorDeSalida;
  String? errorDeFecha;
  String? errorDeMotivo;

  // EL SELECTOR NO BAJA DEL INICIO DE LA VIGENTE NI PASA DEL TÉRMINO DEL SERVICIO: las dos
  // las rechaza el servidor con su propio código, y ahorrar el viaje no sustituye a esa
  // garantía.
  final minima = inicioDeLaVigente?.comoFechaLocal;
  final maxima = terminoDelServicio?.comoFechaLocal;

  // LO QUE DICE LA PRIMERA OPCIÓN DEPENDE DE LA VIDA DEL SERVICIO, y se dice con la fecha
  // escrita: «sin fecha de término» sería mentira en un servicio que termina.
  final sinTerminoDice = terminoDelServicio == null
      ? 'Sigue cobrando sin fecha de término'
      : 'Sigue cobrando hasta el término del servicio '
            '(${fechaDeNegocioCorta(terminoDelServicio)})';

  return RisegDialog.showForm<CancelacionDeProgramada>(
    context: context,
    title: 'Cancelar la condición programada de «$nombreDeLaLinea»',
    confirmLabel: 'Cancelar la condición',
    cancelLabel: 'Dejarla',
    destructive: true,
    contentBuilder: (_) => StatefulBuilder(
      builder: (contexto, refrescar) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Al programarla, la condición que cobra hoy quedó cerrada el '
            '${fechaDeNegocioCorta(terminoDeLaVigente!)}.\n\n'
            'Si se cancela sin decidir nada, la línea deja de cobrar al día '
            'siguiente — y eso nadie lo eligió. Dime qué pasa con ella:',
            style: AppTypography.caption,
          ),
          const SizedBox(height: AppSpacing.md),
          RisegOpcion(
            key: clavesDeCancelacion.sinTermino,
            titulo: sinTerminoDice,
            marcada: salida == SalidaDeLaVigente.sinTermino,
            alPulsar: () => refrescar(() {
              salida = SalidaDeLaVigente.sinTermino;
              errorDeFecha = null;
              errorDeSalida = null;
            }),
          ),
          RisegOpcion(
            key: clavesDeCancelacion.mismaFecha,
            titulo:
                'Deja de cobrar el ${fechaDeNegocioCorta(terminoDeLaVigente)}',
            subtitulo: 'La fecha que tiene hoy se queda.',
            marcada: salida == SalidaDeLaVigente.mismaFecha,
            alPulsar: () => refrescar(() {
              salida = SalidaDeLaVigente.mismaFecha;
              errorDeFecha = null;
              errorDeSalida = null;
            }),
          ),
          RisegOpcion(
            key: clavesDeCancelacion.otraFecha,
            titulo: 'Otra fecha',
            marcada: salida == SalidaDeLaVigente.otraFecha,
            alPulsar: () => refrescar(() {
              salida = SalidaDeLaVigente.otraFecha;
              errorDeSalida = null;
            }),
          ),
          // SIN ELEGIR, SE DICE AQUÍ Y NO EN UN AVISO SUELTO: el error vive pegado a lo que
          // falta, que es la lista de arriba.
          if (errorDeSalida case final error?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              error,
              key: clavesDeCancelacion.errorDeSalida,
              style: AppTypography.caption.copyWith(
                color: contexto.colors.error,
              ),
            ),
          ],
          // EL SELECTOR SÓLO APARECE CON SU OPCIÓN: un campo de fecha que no se usa invita
          // a llenarlo y a creer que decide algo.
          if (salida == SalidaDeLaVigente.otraFecha) ...[
            const SizedBox(height: AppSpacing.md),
            RisegDateField(
              key: clavesDeCancelacion.fecha,
              label: 'Último día que cobra',
              value: termino,
              firstDate: minima,
              lastDate: maxima,
              errorText: errorDeFecha,
              helperText: 'Incluido: ese día todavía se factura.',
              onChanged: (v) => refrescar(() {
                termino = v;
                errorDeFecha = null;
              }),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          RisegTextField(
            key: clavesDeCancelacion.motivo,
            label: 'Motivo',
            controller: motivo,
            maxLines: 2,
            errorText: errorDeMotivo,
            helperText:
                'Por qué se cancela y qué se decidió. Queda en la bitácora.',
            onChanged: (_) {
              if (errorDeMotivo != null) refrescar(() => errorDeMotivo = null);
            },
          ),
        ],
      ),
    ),
    onConfirm: () async {
      final razon = motivo.text.trim();
      final fecha = termino;

      // 🚫 ELEGIR ES OBLIGATORIO (dueño, 25-nov-2026): sin opción marcada no hay decisión, y
      // el diálogo no toma una por él.
      if (salida == null) {
        errorDeSalida = 'Elige qué pasa con la condición que cobra hoy.';
      }

      if (razon.isEmpty) errorDeMotivo = 'Di por qué se cancela.';

      if (salida == SalidaDeLaVigente.otraFecha && fecha == null) {
        errorDeFecha = 'Falta la fecha.';
      }

      if (salida == null ||
          razon.isEmpty ||
          (salida == SalidaDeLaVigente.otraFecha && fecha == null)) {
        return null;
      }

      return CancelacionDeProgramada(
        salida: salida,
        // 🚫 LA FECHA VIAJA SÓLO CON SU SALIDA: mandarla con las otras dos responde 422,
        // porque el dato está y no aplica.
        termino: salida == SalidaDeLaVigente.otraFecha
            ? DiaDeNegocio.deFechaLocal(fecha!)
            : null,
        motivo: razon,
      );
    },
  ).whenComplete(motivo.dispose);
}

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

// LAS CAPACIDADES VIENEN DEL SHELL, no del catálogo de permisos: esta feature no puede
// importar `PermisoCompany` —hay un guardia que lo impide— y no le hace falta.
import '../../../../app/shell/apartados_web.dart' show CapacidadesDeModulo;
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/direcciones/campos_de_domicilio.dart';
import '../../../../core/direcciones/direccion.dart';
import '../../../../core/direcciones/seccion_de_domicilio.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/leido.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart';
import '../../../../core/error/result.dart';
import '../../../../core/estatus/tono_de_estatus.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../personal/web/datos/empleados_repositorio_http.dart';
import '../../../personal/web/modelos/empleado_elegible.dart';
import '../../../organizacion/web/datos/areas_repositorio_http.dart';
import '../../../organizacion/web/datos/puestos_repositorio_http.dart';
import '../../../organizacion/web/datos/sucursales_repositorio_http.dart';
import '../../../organizacion/web/modelos/sucursal.dart';
import '../datos/clientes_repositorio_http.dart';
import '../datos/cobro_repositorio_http.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../datos/contratos_repositorio_http.dart';
import '../datos/servicios_repositorio_http.dart';
import '../modelos/cliente.dart';
import '../modelos/cobro.dart';
import '../modelos/condicion_comercial.dart';
import '../modelos/contacto.dart';
import '../modelos/contrato.dart';
import '../modelos/servicio.dart';
import 'avisos_de_la_ficha_del_servicio.dart';
import 'caja_de_aviso.dart';
import 'cifra_de_documentos.dart';
import 'detalle_de_contrato.dart';
import 'dialogo_de_renovacion.dart';
import 'dialogo_del_termino_del_servicio.dart';
import 'eliminar_sin_historia.dart';
import 'insignia_temporal.dart';
import 'puestos_contratados.dart';
import 'renglones_de_renovacion.dart';
import 'seccion_comercial.dart';
import 'tabla_del_importe.dart';
import 'tarjeta_de_cobro.dart';

/// Dónde pinta la cabecera el par **«3 de 3»** —o las plazas solas—.
///
/// Hace falta una llave porque la pestaña Comercial dice **otro par por línea**, así que
/// buscar «3 de 3» a secas no distinguiría el del servicio del de una de sus líneas, que
/// es justo la comparación que hay que poder hacer.
const claveDeLaCoberturaDelServicio = Key('ficha_servicio_cobertura');

/// Dónde pinta la cabecera los **turnos** de quien trabaja hoy (C5, fila 2).
///
/// Lleva llave por lo mismo que la cobertura: el nombre de una modalidad —«Diurno»— puede
/// aparecer también en la condición de una línea, en la pestaña Comercial, y lo que hay que
/// poder afirmar es que **esta cifra** salió o no salió.
const claveDeLosTurnosDelServicio = Key('ficha_servicio_turnos');

/// **Cuanto hay de un servicio, en un solo sitio**: su ficha, sus indicadores, sus datos
/// generales, su domicilio operativo, su supervisor y sus tres vínculos.
///
/// ## Consultar y editar son DOS DIRECCIONES
///
/// `/comercial/servicios/<id>` y `/comercial/servicios/<id>/editar`, igual que el
/// expediente de un cliente y por la misma razón: **consultar no es cambiar**. Así
/// «atrás» devuelve de la edición a la consulta, el enlace de un servicio se puede pegar
/// sin abrir un formulario, y el `onExit` de la ruta de edición es el que pregunta por el
/// trabajo sin guardar (D-56).
///
/// ## Qué entra en «Guardar» y qué NO, que es la decisión de diseño de esta pantalla
///
/// En el formulario viven **sólo los campos que `PATCH /services/{id}` corrige con un
/// motivo**: nombre, tipo y observaciones, más el domicilio operativo por su `PUT`. Todo
/// lo demás —el estatus, el término, el supervisor y los tres vínculos— tiene **su propia
/// ruta y sus propias reglas**, así que son acciones y no campos.
///
/// 🚫 **Y no es una preferencia estética.** Meter el supervisor en el formulario obligaría
/// a pedir un motivo que su ruta no pide, y meter la entidad fiscal obligaría a lo
/// contrario: pedirlo siempre cuando el servidor sólo lo exige al **cambiarla** (R9). Un
/// formulario que junta reglas distintas acaba mintiendo sobre una de ellas.
///
/// ## Guardar son hasta DOS peticiones, y el servidor no las junta
///
/// El servicio va por `PATCH /services/{id}` **con motivo** y el domicilio por
/// `PUT /services/{id}/address` **sin él**. De ahí tres reglas, las mismas que el
/// expediente de un cliente:
///
///  1. **sólo viaja lo que cambió** —el servidor rechaza un `PATCH` que no cambia nada—;
///  2. **si la segunda falla, la primera ya ocurrió**, y se dice qué quedó guardado. No se
///     intenta deshacer: deshacer una corrección es otra corrección, con su motivo;
///  3. **el domicilio operativo se CORRIGE y no se quita**: desde la 0059 no existe
///     servicio sin domicilio, y el servidor no publica un `DELETE`.
///
/// <b>Importa `design_system_web.dart`, NUNCA el barrel completo.</b> El completo exporta
/// un componente que lee del disco con `dart:io` y rompería la build web.
class ExpedienteServicioWebScreen extends StatefulWidget {
  const ExpedienteServicioWebScreen({
    required this.repositorio,
    required this.clientes,
    required this.sucursales,
    required this.empleados,
    required this.contratos,
    required this.empresaId,
    required this.servicioId,
    required this.capacidades,
    required this.puedeElegirSupervisor,
    required this.condiciones,
    required this.puestos,
    required this.areas,
    required this.puedeTocarPrecios,
    required this.puedeVerSueldos,
    required this.cobro,
    required this.puedeCapturarCobro,
    required this.puedeCorregirCobro,
    required this.guardia,
    required this.editando,
    required this.alIrADentro,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alMoverElTermino,
    this.cuantosDocumentosFaltan,
    this.alVerDocumentos,
    this.hoy = DiaDeNegocio.hoy,
    this.esMaestro = false,
    this.alEliminarse,
    super.key,
  });

  /// D-112 · **Sólo el Maestro ve «Eliminar».** Sale del contexto que confirmó el
  /// servidor; el servidor contesta 403 a cualquier otro.
  final bool esMaestro;

  /// D-112 · Adónde ir **después de eliminar el servicio**, con el id de su cliente: el
  /// portón sabe si se llegó desde la ficha del cliente o desde la lista. Nulo vuelve con
  /// [alVolver].
  final void Function(String clienteId)? alEliminarse;

  /// **Qué día es hoy, para la insignia «Termina el…».**
  ///
  /// ⚠️ **ENTRA POR EL CONSTRUCTOR** por la misma razón que en el listado: con el reloj
  /// leído adentro, una prueba que fije un término a cincuenta días se rompería sola
  /// cincuenta días después. Y es el **día de México**, nunca `DateTime.now()`.
  final DiaDeNegocio Function() hoy;

  final ServiciosRepositorioHttp repositorio;

  /// El repositorio de **clientes**, por dos cosas que son del cliente y no del servicio:
  /// sus **contactos** y sus **entidades fiscales**, que son lo que los dos selectores de
  /// vínculo ofrecen.
  final ClientesRepositorioHttp clientes;

  /// Los **contratos**, para dos cosas: el aviso de operar sin papel vigente (decisiones
  /// **2.5** y **(b)** del dueño, 2-dic-2026) y **enseñar** el contrato en «Contrato y
  /// precios» (C7-4).
  ///
  /// 🚫 **La ficha del servicio NO administra contratos**: se capturan y se renuevan desde el
  /// cliente, porque un contrato siempre es de alguien. Aquí sólo se ven.
  final ContratosRepositorioHttp contratos;

  /// Las sucursales **propias**, para el vínculo administrativo.
  ///
  /// 🚫 **No es dónde se presta el servicio** —eso es el domicilio operativo—: `Branch` es
  /// destino administrativo y `Service` el operativo, que es la regla fundamental de
  /// Personal vista desde el otro lado.
  final SucursalesRepositorioHttp sucursales;

  /// Los empleados, **sólo para el selector del supervisor**.
  final EmpleadosRepositorioHttp empleados;

  final String empresaId;

  /// **El id de la URL**, y de la URL sale sólo esto: dónde estás. Lo que se puede hacer
  /// sigue saliendo del contexto que confirmó el servidor.
  final String servicioId;

  final CapacidadesDeModulo capacidades;

  /// Si a quien mira se le puede **ofrecer el selector** de supervisor.
  ///
  /// ⚠️ **Se resuelve en el SHELL y llega resuelto**, por decisión del dueño, y la razón
  /// es que son **dos módulos**: ver el supervisor es `clients_services.read` —la ruta es
  /// del servicio—, pero **elegirlo** obliga a listar empleados, y eso es
  /// `personal.read`. Quien tenga Comercial y no Personal **ve** quién responde por el
  /// servicio y no se le ofrece cambiarlo: enseñar el selector sería enseñar una puerta
  /// que responde 403.
  ///
  /// Y **no sustituye a `capacidades`**: para cambiarlo hacen falta las dos cosas,
  /// `clients_services.manage` para escribir el vínculo y esto para poder elegir a quién.
  final bool puedeElegirSupervisor;

  /// Las líneas comerciales, sus condiciones y el sueldo de referencia (C3).
  final CondicionesRepositorioHttp condiciones;

  /// Cómo se cobra este servicio (Cobranza F1), y sus dos permisos, resueltos en el shell.
  final CobroRepositorioHttp cobro;
  final bool puedeCapturarCobro;
  final bool puedeCorregirCobro;

  /// El repositorio de **puestos**, para el selector de la condición.
  ///
  /// ⚠️ **El repositorio y no la lista ya cargada**: este expediente no necesita los
  /// puestos para nada más, así que precargarlos sería una lectura que paga todo el mundo
  /// para una pestaña que casi nadie abre. La pestaña los pide al abrirse y se queda con
  /// los **operativos y activos**, los únicos que una condición admite.
  final PuestosRepositorioHttp puestos;

  /// El repositorio de **áreas**, y sólo para una cosa: **crear un puesto sin salir del
  /// formulario de la condición**, que necesita su área.
  final AreasRepositorioHttp areas;

  /// `clients_services.pricing.manage` (migración 0062), resuelto por el **shell**.
  ///
  /// 🚫 **NO es `capacidades.puedeModificar`.** Ese permiso dejó de cubrir las condiciones:
  /// quien lo tenga da de alta líneas —una línea sin condiciones no cobra nada— y **no
  /// puede tocar un precio**. Plegarlo dentro de la misma bandera ofrecería botones que el
  /// servidor contesta con 403, que es lo que `CapacidadesDeModulo` existe para evitar.
  final bool puedeTocarPrecios;

  /// `personal.sueldo.ver`, que es de **otro módulo**, igual que
  /// [puedeElegirSupervisor]: la cifra vive en una línea comercial y lo que protege es
  /// dinero de una persona. **Quien administra precios no la ve por eso.**
  final bool puedeVerSueldos;

  /// D-56 · dónde se registra que hay trabajo sin guardar. **Esta pantalla SÍ lo usa**.
  final GuardiaDeSalida guardia;

  /// Si la dirección dice que se está editando. **No es estado de la pantalla** (D-39).
  final bool editando;

  /// Pide cambiar de modo. `null` vuelve a la consulta, `'editar'` abre la edición.
  ///
  /// **La pantalla pide, no navega:** quien conoce la ruta del apartado es el portón.
  final void Function(String? aDonde) alIrADentro;

  /// Vuelve al listado.
  final VoidCallback alVolver;

  /// Publica cómo se llama el servicio, **para el rastro**. Sale de la fila cargada y
  /// **nunca de la URL**, donde quedaría viejo en cuanto alguien lo renombrara.
  final void Function(String id, String nombre) alConocerElNombre;

  /// **Se movió el término o el estatus**: lo que la campana de avisos cuenta cambió.
  ///
  /// ## Por qué lo avisa la pantalla y no lo adivina nadie
  ///
  /// Estas tres acciones —terminar o reactivar, renovar o extender, y programar el
  /// término— ocurren **sin salir de aquí**, así que ninguna cambia de dirección y nadie
  /// de fuera se entera. El dueño quitó una fecha de término el 13 de noviembre de 2026 y
  /// la campana siguió diciendo «1»: ésta es la mitad que faltaba.
  ///
  /// ⚠️ **ES OBLIGATORIO Y NO TIENE VALOR POR OMISIÓN, a propósito.** Es la lección de
  /// D-56: lo que se puede olvidar se olvida, y el síntoma —un número viejo— se ve igual
  /// que todo bien. Quien monte esta pantalla **tiene que decidir** qué pasa al moverse un
  /// término, aunque sea `() {}`.
  ///
  /// 🚫 **Y NO LO LLAMA UNA CORRECCIÓN DE NOMBRE, TIPO U OBSERVACIONES**: eso no cambia a
  /// quién hay que avisar, y una relectura por cada guardado sería un sondeo con otro
  /// nombre.
  final VoidCallback alMoverElTermino;

  /// D-94 · Cuántas facturas y recibos suyos faltan por sacar, y abrirlos en la agenda.
  final Future<int?> Function()? cuantosDocumentosFaltan;
  final VoidCallback? alVerDocumentos;

  @override
  State<ExpedienteServicioWebScreen> createState() =>
      _ExpedienteServicioWebScreenState();
}

class _ExpedienteServicioWebScreenState
    extends State<ExpedienteServicioWebScreen>
    with DeclaraSuTrabajoSinGuardar<ExpedienteServicioWebScreen> {
  @override
  GuardiaDeSalida get guardia => widget.guardia;

  /// Lo que el servidor devolvió la última vez que esta pantalla y él coincidieron.
  /// **Es la base de la comparación de cambios**, no una copia de cortesía.
  Servicio? _servicio;
  IndicadoresDeServicio? _indicadores;
  int? _documentosPendientes;
  Direccion? _domicilioCargado;
  SupervisorDelServicio? _supervisor;

  /// Lo que se sabe de **los contratos que cubren este servicio**, ya destilado.
  /// ⚠️ **Nulo es «no se pudieron leer»**, y entonces el aviso del papel **calla**.
  ContratosDelServicio? _contratosDelServicio;

  /// Los mismos contratos, enteros, para enseñar uno. Nulo es «no se pudieron leer».
  List<Contrato>? _contratos;

  /// Las líneas con su condición vigente, para «Puestos contratados». Nulo es «no se
  /// pudieron leer».
  List<LineaComercial>? _lineas;
  Leido<ModalidadDeTurno> _modalidades = const Leido.datos([]);

  /// Si se pidió ver todos los avisos y no sólo los primeros.
  bool _todosLosAvisos = false;

  /// **El cliente dueño del servicio**, sólo para la identidad de la cabecera.
  ///
  /// ## Por qué se pide, si la ficha del servicio no lo trae
  ///
  /// La cabecera enseñaba **las iniciales del servicio** —«PRUEBA AAAA» → `PA`—, y el
  /// dueño lo marcó el 13 de noviembre de 2026: en el listado el avatar es **del
  /// cliente**, así que aquí tiene que ser el mismo o las dos pantallas identifican lo
  /// mismo de dos maneras. La respuesta de la ficha **no trae el nombre del cliente a
  /// propósito** —está escrito en su contrato: publicarlo en nulo no dejaría distinguir
  /// «no hay» de «esta respuesta no lo trae»—, así que se pide su ficha.
  ///
  /// Nulo mientras no llega, y nulo también si no se pudo leer: entonces **no hay
  /// avatar**. Es «ausencia nunca es cero» en el único sitio donde se nota — unas
  /// iniciales inventadas serían una identidad inventada.
  Cliente? _cliente;
  Uint8List? _logotipoDelCliente;

  List<TipoDeServicio> _tipos = const [];
  // LOS TRES LLEVAN SU MOTIVO ([D-103]): «no se pudo leer» y «no hay ninguno» son dos
  // respuestas, y los Vínculos las dicen distinto.
  Leido<ContactoDeCliente> _contactos = const Leido.datos([]);

  /// Cómo se cobra, por la razón social que se enseña en «Asignaciones» —se elige en un solo
  /// lugar (CP-03)—. Nulo si no se pudo leer.
  ConfiguracionDeCobro? _cobro;

  Leido<Sucursal> _sucursales = const Leido.datos([]);

  /// El nombre de lo vinculado: **nulo** si no hay nada asignado, el nombre si se pudo
  /// leer, «Asignada» si el id está pero no aparece en la lista, y
  /// [noSePuedeMostrar] cuando la lista **no se pudo leer** — que antes se confundía con
  /// las otras dos.
  static String? _nombreVinculado<T>(
    Leido<T> leido,
    String? id,
    String Function(T) idDe,
    String Function(T) nombre,
  ) {
    if (id == null) return null;
    if (!leido.sePudo) return noSePuedeMostrar;

    return leido.filas.where((x) => idDe(x) == id).map(nombre).firstOrNull ?? 'Asignada';
  }

  Failure? _fallo;
  bool _cargando = true;
  bool _guardando = false;

  /// D-112 · mientras se pregunta si se puede eliminar, o se elimina. **Apaga el botón y
  /// no lo pone a girar**: la mayor parte de ese rato es un diálogo esperando a la persona.
  bool _eliminando = false;

  final _nombre = TextEditingController();
  final _observaciones = TextEditingController();
  final _domicilio = CamposDeDomicilio();

  /// Los de **sólo lectura**.
  ///
  /// ⚠️ **SON CAMPOS DEL ESTADO Y NO SE CREAN EN EL `build`**: un `TextEditingController`
  /// nuevo en cada repintado se queda sin liberar, y aquí hay un repintado por tecla.
  final _folio = TextEditingController();
  final _inicio = TextEditingController();
  final _creado = TextEditingController();
  final _actualizado = TextEditingController();

  String? _tipoId;

  static const _pestanaOperacion = 0;
  static const _pestanaPrecios = 1;
  static const _pestanaDatos = 2;

  /// La pestaña abierta: **Operación · Contrato y precios · Datos generales** (C7-4). Se
  /// abre en Operación; editando, en Datos generales, que es donde está el nombre.
  ///
  /// ⚠️ **SE MUEVE SOLA CUANDO UN ERROR CAE EN OTRA PESTAÑA**, y sin eso el estilo B
  /// habría estrenado un fallo propio: guardar con la colonia vacía señalaría un campo
  /// **que no está a la vista**, y la pantalla parecería no hacer nada. Lo hace
  /// [_pestanaDeLosErrores].
  late int _pestana = widget.editando ? _pestanaDatos : _pestanaOperacion;

  /// Lo que falta por capturar, **por clave del servidor**, para señalarlo en su cuadro.
  ///
  /// Era un `String? _errorDeNombre` hasta el 11 de noviembre de 2026, y con eso los
  /// campos del domicilio no se podían marcar: el único que podía ponerse en rojo era el
  /// nombre, y los demás se descubrían de uno en uno en el aviso del servidor.
  Map<String, String> _faltantes = const {};

  /// Los nodos de foco, en el orden de la pantalla: con el botón al final, un error
  /// arriba se pintaba donde nadie estaba mirando.
  final _focos = RisegFocosDeFormulario(const [
    'name',
    'address.street',
    'address.exteriorNumber',
    'address.interiorNumber',
    'address.neighborhood',
    'address.municipality',
    'address.city',
    'address.state',
    'address.postalCode',
    'address.country',
    'address.landmarks',
  ]);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [
      _nombre,
      _observaciones,
      _folio,
      _inicio,
      _creado,
      _actualizado,
    ]) {
      c.dispose();
    }

    // Los diez del domicilio los libera su juego, que es su dueño.
    _domicilio.dispose();
    // NO ES OPCIONAL: un `FocusNode` sin liberar deja al `FocusManager` con una
    // referencia a un widget desmontado.
    _focos.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ExpedienteServicioWebScreen anterior) {
    super.didUpdateWidget(anterior);

    // ⚠️ **CAMBIAR DE SERVICIO SIN DESMONTAR LA PANTALLA PASA DE VERDAD**: las dos
    // direcciones son la misma ruta con otro `<id>`, así que go_router reutiliza este
    // `State`. Sin esto, el expediente seguiría enseñando el servicio anterior con la URL
    // del nuevo.
    if (anterior.servicioId != widget.servicioId) {
      _todosLosAvisos = false;
      _cargar();
    }

    if (!anterior.editando && widget.editando) _pestana = _pestanaDatos;

    // SALIR DE LA EDICIÓN SIN GUARDAR DEVUELVE LO CARGADO. La pregunta la hizo ya el
    // `onExit` de la ruta; si llegó aquí, es que se eligió salir.
    if (anterior.editando && !widget.editando) _volcar();
  }

  // =========================================================================
  // Cargar
  // =========================================================================

  Future<void> _contarSusDocumentos(String id) async {
    final cuantos = await widget.cuantosDocumentosFaltan?.call();

    if (!mounted || widget.servicioId != id) return;

    setState(() => _documentosPendientes = cuantos);
  }

  /// Las lecturas de la ficha, **en paralelo**.
  ///
  /// ⚠️ **SÓLO EL SERVICIO PUEDE IMPEDIR PINTAR.** Si fallan los indicadores, los tipos o
  /// cualquiera de las tres listas de los selectores, la ficha sale con lo que hay: un
  /// servicio que no se puede consultar porque su lista de sucursales no bajó sería una
  /// pantalla inútil por un selector.
  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final servicio = await widget.repositorio.ver(
      empresaId: widget.empresaId,
      servicioId: widget.servicioId,
    );

    if (!mounted) return;

    final ficha = servicio.when<Servicio?>(ok: (s) => s, failure: (_) => null);

    if (ficha == null) {
      setState(() {
        _fallo = servicio.when(ok: (_) => null, failure: (f) => f);
        _cargando = false;
      });

      return;
    }

    // EL NOMBRE PARA EL RASTRO, en cuanto se conoce y de los datos.
    widget.alConocerElNombre(ficha.id, ficha.nombre);

    // APARTE Y SIN ESPERARLA: llega cuando llega, y la ficha no depende de ella.
    unawaited(_contarSusDocumentos(ficha.id));

    final resto = await Future.wait([
      widget.repositorio.indicadores(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
      ),
      widget.repositorio.domicilio(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
      ),
      widget.repositorio.tipos(widget.empresaId, usados: null),
      widget.clientes.listarContactos(
        empresaId: widget.empresaId,
        clienteId: ficha.clienteId,
      ),
      widget.cobro.ver(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
      ),
      widget.sucursales.listar(widget.empresaId),
      // LA IDENTIDAD DEL CLIENTE, para la cabecera: su nombre comercial y su logotipo.
      // Van en la misma tanda que lo demás —no en una segunda— porque la cabecera se
      // pinta con la ficha, y pedirlas después haría que el avatar apareciera a
      // destiempo encima de un título ya puesto.
      widget.clientes.ver(
        empresaId: widget.empresaId,
        clienteId: ficha.clienteId,
      ),
      widget.clientes.leerLogotipo(
        empresaId: widget.empresaId,
        clienteId: ficha.clienteId,
      ),
      // LOS CONTRATOS QUE CUBREN ESTE SERVICIO, para el aviso de operar sin papel vigente.
      //
      // ⚠️ **Es una lista y no un campo:** un servicio puede estar cubierto por varios
      // consecutivos, y «desde cuándo opera sin contrato» es el final del último.
      widget.contratos.contratos(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
      ),
      // LO CONTRATADO, para «Puestos contratados»: el listado de líneas ya trae la vigente de
      // cada una, así que son dos peticiones fijas y no una por línea.
      widget.condiciones.lineas(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
      ),
      widget.condiciones.modalidades(widget.empresaId),
      // EL SUPERVISOR SE PIDE SÓLO SI LA FICHA DICE QUE HAY UNO: su ruta responde 404
      // cuando no, y pedirlo igual sería pagar una consulta para que conteste «no hay»
      // algo que la ficha ya dijo.
      //
      // ⚠️ **VA AL FINAL, Y LO DE ARRIBA ANTES, POR LOS ÍNDICES:** lo que sigue se lee
      // por posición, y el supervisor es el único que puede no estar. Una lectura nueva
      // metida DESPUÉS de él dejaría su índice apuntando a otra cosa según si hay
      // supervisor o no — y eso no lo ve el compilador.
      if (ficha.supervisorEmpleadoId != null)
        widget.repositorio.supervisor(
          empresaId: widget.empresaId,
          servicioId: widget.servicioId,
        ),
    ]);

    if (!mounted) return;

    setState(() {
      _servicio = ficha;
      _indicadores = resto[0].when<IndicadoresDeServicio?>(
        ok: (v) => v as IndicadoresDeServicio?,
        failure: (_) => null,
      );
      _domicilioCargado = resto[1].when<Direccion?>(
        ok: (v) => v as Direccion?,
        failure: (_) => null,
      );
      // 🚫 **UN FALLO NO ES «NO HAY NINGUNO»** ([D-103]). Los cuatro caían a `const []`, y
      // entonces la pestaña **afirmaba una ausencia que nadie había medido**: «este
      // cliente todavía no tiene razones sociales», «…no tiene contactos», «la empresa
      // todavía no tiene sucursales». La de sucursales la leyó el dueño en la ronda, con
      // un usuario sin `organizacion.ver`; las otras tres sólo se ven si la lectura cae,
      // y son **la misma frase falsa esperando su turno**.
      _tipos = resto[2].when<List<TipoDeServicio>>(
        ok: (v) => v as List<TipoDeServicio>,
        failure: (_) => const [],
      );
      _contactos = leido(resto[3] as Result<List<ContactoDeCliente>>);
      _cobro = resto[4].when<ConfiguracionDeCobro?>(
        ok: (v) => v as ConfiguracionDeCobro,
        failure: (_) => null,
      );
      _sucursales = leido(
        resto[5] as Result<List<Sucursal>>,
        permiso: 'Organización',
      );
      // UN FALLO DEJA LA CABECERA SIN AVATAR, no con uno inventado: el nombre del que
      // salen las iniciales es el del cliente, y no hay de dónde adivinarlo.
      _cliente = resto[6].when<Cliente?>(
        ok: (v) => v as Cliente?,
        failure: (_) => null,
      );
      _logotipoDelCliente = resto[7].when<Uint8List?>(
        ok: (v) => v as Uint8List?,
        failure: (_) => null,
      );
      // 🚫 **UN FALLO DEJA EL AVISO CALLADO, no afirmando que no hay papel:** la función de
      // avisos recibe **nulo** y no dice nada, que es lo mismo que hace con los indicadores
      // caídos.
      _contratos = resto[8].when<List<Contrato>?>(
        ok: (v) => v as List<Contrato>,
        failure: (_) => null,
      );
      _contratosDelServicio = switch (_contratos) {
        final c? => contratosDelServicio(c),
        null => null,
      };
      _lineas = resto[9].when<List<LineaComercial>?>(
        ok: (v) => v as List<LineaComercial>,
        failure: (_) => null,
      );
      _modalidades = leido(resto[10] as Result<List<ModalidadDeTurno>>);
      // ⚠️ EL SUPERVISOR ES EL ÚNICO QUE PUEDE FALTAR, así que se queda **al final**.
      _supervisor = resto.length > 11
          ? resto[11].when<SupervisorDelServicio?>(
              ok: (v) => v as SupervisorDelServicio?,
              failure: (_) => null,
            )
          : null;
      _cargando = false;
    });

    _volcar();
  }

  /// Vuelca lo cargado en los campos. **Es la base de la comparación**, así que se llama
  /// al cargar y al salir de la edición sin guardar.
  void _volcar() {
    final s = _servicio;
    if (s == null) return;

    // UN VOLCADO ESTRENA FORMULARIO: lo volcado es «lo cargado», así que lo que se
    // hubiera guardado antes deja de contar.
    _yaSeGuardo = false;

    _nombre.text = s.nombre;
    _observaciones.text = s.observaciones ?? '';
    _folio.text = s.codigo;
    _inicio.text = switch (s.inicio) {
      final d? => fechaDeNegocioCorta(d),
      null => '—',
    };
    _creado.text = fechaYHora(s.creadoEn);
    _actualizado.text = fechaYHora(s.actualizadoEn);
    _tipoId = s.tipoId;
    _domicilio.volcar(_domicilioCargado);

    setState(() => _faltantes = const {});
  }

  /// Las observaciones escritas, o nulo si quedaron vacías.
  String? get _observacionesEscritas {
    final texto = _observaciones.text.trim();

    return texto.isEmpty ? null : texto;
  }

  // =========================================================================
  // D-56 · lo que se perdería
  // =========================================================================

  /// Si lo de este formulario **ya se guardó**.
  ///
  /// 🚫 **ES LA FALLA DEL 12 DE NOVIEMBRE DE 2026**, la misma que el expediente de un
  /// cliente: guardar navega, navegar pasa por el `onExit` de la ruta, y el `onExit`
  /// compara el formulario **contra la respuesta del servidor**. Una sola comparación que
  /// no coincida deja la pantalla creyendo que hay trabajo sin guardar **justo después de
  /// guardarlo**, y la pregunta bloquea la vuelta a la consulta.
  ///
  /// ⚠️ **No se arregla afinando comparaciones**: lo que se guardó no es trabajo sin
  /// guardar, lo diga la respuesta como lo diga. Se apaga al volcar.
  bool _yaSeGuardo = false;

  /// ⚠️ **SÓLO EDITANDO.** En consulta no hay nada escrito que perder, y preguntar al
  /// salir de una ficha que nadie tocó enseña a ignorar la pregunta.
  @override
  bool get hayCambiosSinGuardar {
    if (!widget.editando) return false;
    if (_yaSeGuardo) return false;

    final s = _servicio;
    if (s == null) return false;

    return _nombre.text.trim() != s.nombre ||
        _observacionesEscritas != s.observaciones ||
        _tipoId != s.tipoId ||
        !_domicilio.igualA(_domicilioCargado);
  }

  /// **El nombre sale del servicio CARGADO, no del campo**: a quien está renombrando, la
  /// pregunta le hablaría de algo que todavía no existe con ese nombre.
  @override
  String get queSePierde => switch (_servicio) {
    final s? => 'el servicio ${s.codigo} ${s.nombre}',
    null => 'este servicio',
  };

  // =========================================================================
  // Pintar
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: _cuerpo(),
        ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    if (_fallo case final f?) {
      return RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo cargar el servicio',
        message: f.message,
        primaryAction: RisegButton(
          label: 'Intentar de nuevo',
          onPressed: _cargar,
        ),
        secondaryAction: RisegButton(
          label: 'Volver a Servicios',
          variant: RisegButtonVariant.secondary,
          onPressed: widget.alVolver,
        ),
      );
    }

    final s = _servicio;
    if (s == null) return const SizedBox.shrink();

    // ===================================================================
    // ESTILO B · PESTAÑAS, elegido por el dueño el 11 de noviembre de 2026
    // ===================================================================
    //
    // La cabecera y las pestañas **se quedan fijas** y sólo rueda el contenido: era el
    // segundo problema que el dueño enumeró —«el expediente es una página larga sin
    // jerarquía»—. Con todo apilado, para saber qué servicio se mira y qué se puede
    // hacer con él había que recorrer la página hasta el final.
    //
    // ⚠️ **LAS ACCIONES DE GUARDAR VIVEN EN LA CABECERA**, no al pie. Con pestañas, un
    // botón al final del contenido **sólo existiría en la pestaña abierta**: quien
    // estuviera en Domicilio no vería «Guardar». Arriba está siempre.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Volver(onVolver: widget.alVolver),
        const SizedBox(height: AppSpacing.sm),
        _cabecera(s),
        // LOS AVISOS VAN ENTRE LA CABECERA Y LAS PESTAÑAS, y es el único sitio donde
        // sirven: dentro de una pestaña sólo los vería quien ya la abrió, y lo que dicen
        // —«no cobra nada», «está vencido y tiene gente»— es de todo el servicio.
        ..._avisosDeLaFicha(s),
        const SizedBox(height: AppSpacing.md),
        RisegTabs(
          tabs: const [
            RisegTabItem(label: 'Operación'),
            RisegTabItem(label: 'Contrato y precios'),
            RisegTabItem(label: 'Datos generales'),
          ],
          selectedIndex: _pestana,
          onChanged: (i) => setState(() => _pestana = i),
        ),
        const SizedBox(height: AppSpacing.md),
        Expanded(
          child: SingleChildScrollView(
            // CADA PESTAÑA CON SU NOMBRE, para que una nueva no enseñe un contenido ajeno.
            child: switch (_pestana) {
              _pestanaOperacion => _contenidoDeOperacion(s),
              _pestanaPrecios => _contenidoDePrecios(s),
              _ => _contenidoDeDatos(s),
            },
          ),
        ),
      ],
    );
  }

  /// **Los avisos de esta ficha**, ya pintados, o nada si no hay ninguno.
  ///
  /// Qué se dice lo decide `avisosDeLaFichaDelServicio`, que es una función pura con sus
  /// propias pruebas. Aquí vive **sólo** el cableado: pasarle lo que la pantalla tiene y
  /// pintar lo que devuelva.
  ///
  /// ⚠️ **ESTE MÉTODO ES LO QUE [D-88] ENSEÑÓ QUE FALTABA.** Un aviso impecable al que
  /// nadie llama deja las dos suites en verde y **no sale nunca en pantalla**, así que la
  /// prueba de cableado afirma que la ficha de verdad los enseña — y no sólo que la función
  /// los devuelve.
  List<Widget> _avisosDeLaFicha(Servicio s) {
    final avisos = avisosDeLaFichaDelServicio(
      estatus: s.estado,
      // LA CONDICIÓN TEMPORAL LLEGA YA CALCULADA, con el día del negocio. La pantalla no
      // la deriva: ni aquí ni en la función.
      condicionTemporal: s.condicion,
      indicadores: _indicadores,
      contratos: _contratosDelServicio,
    );

    if (avisos.isEmpty) return const [];

    // DOS A LA VISTA Y EL RESTO A UN CLIC (C7-4): con cuatro cajas apiladas no se leía
    // ninguna, y las pestañas quedaban fuera de la pantalla.
    final ocultos = avisos.length - avisosALaVista;
    final visibles = _todosLosAvisos ? avisos : avisos.take(avisosALaVista);

    return [
      const SizedBox(height: AppSpacing.md),
      for (final a in visibles)
        Padding(
          key: Key('aviso_de_la_ficha_${a.clave}'),
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: CajaDeAviso(mensaje: a.mensaje, tono: a.tono),
        ),
      if (ocultos > 0)
        TextButton.icon(
          key: const Key('ver_todos_los_avisos'),
          onPressed: () => setState(() => _todosLosAvisos = !_todosLosAvisos),
          icon: Icon(_todosLosAvisos ? Icons.expand_less : Icons.expand_more),
          label: Text(
            _todosLosAvisos
                ? 'Ver menos'
                : 'Ver todo ($ocultos ${ocultos == 1 ? 'aviso' : 'avisos'} más)',
          ),
        ),
    ];
  }

  /// La cabecera: quién es, cómo está, qué se puede hacer y cuánto.
  Widget _cabecera(Servicio s) {
    final estado = s.estado;
    final temporal = insigniaTemporalDe(
      hoy: widget.hoy(),
      estatus: s.estatus,
      condicionTemporal: s.condicionTemporal,
      termino: s.termino,
    );
    final terminado = estado?.esFinalizado ?? false;
    final i = _indicadores;

    return RisegExpedienteHeader(
      titulo: s.nombre,
      subtitulo: switch (_cliente) {
        final c? => '${s.codigo} · ${c.nombreComercial}',
        null => s.codigo,
      },
      // 🚫 **ES LA IDENTIDAD DEL CLIENTE, NO LA DEL SERVICIO.** Aquí había
      // `RisegIniciales(id: s.id, nombre: s.nombre, lado: 40)`, y el dueño lo vio en el
      // ensayo: salía un cuadrito con `PA` —las iniciales de «PRUEBA AAAA»— del tamaño de
      // sus dos letras. Dos cosas estaban mal y las dos se arreglaron: el cuadro no medía
      // —ahora `RisegIniciales` se mide sola— y la identidad era la equivocada.
      //
      // **El avatar de un servicio es el de su cliente**, como en el listado, y al mismo
      // lado que el del expediente de un cliente: es la misma persona reconociendo a la
      // misma empresa en tres pantallas.
      identidad: switch (_cliente) {
        final c? => RisegLogotipoOIniciales(
          id: c.id,
          nombre: c.nombreComercial,
          logotipo: _logotipoDelCliente,
        ),
        // Sin la ficha del cliente no hay avatar: ver el comentario de `_cliente`.
        null => null,
      },
      insignias: [
        // EL TONO Y EL ÍCONO SALEN DE `tonoDelEstatus`, el único sitio. Aquí había DOS
        // `switch` —uno para el color y otro para el ícono— sobre el mismo estatus, que
        // es la misma decisión escrita dos veces en el mismo widget.
        if (estado != null)
          RisegStatusBadge(
            label: estado.nombre,
            tone: tonoDelEstatus(estado.codigo).tono,
            icon: tonoDelEstatus(estado.codigo).icono,
          ),
        if (temporal != null) temporal.pintar(),
      ],
      acciones: [
        if (widget.editando) ...[
          RisegButton(
            label: 'Cancelar',
            variant: RisegButtonVariant.secondary,
            onPressed: _guardando ? null : () => widget.alIrADentro(null),
          ),
          RisegButton(
            label: 'Guardar',
            loading: _guardando,
            onPressed: _guardando ? null : _guardar,
          ),
        ] else if (widget.capacidades.puedeModificar) ...[
          RisegButton(
            label: 'Cambiar estatus',
            variant: RisegButtonVariant.secondary,
            icon: Icons.swap_horiz,
            onPressed: _guardando ? null : _cambiarEstatus,
          ),
          RisegButton(
            label: 'Editar',
            icon: Icons.edit_outlined,
            onPressed: _guardando ? null : () => widget.alIrADentro('editar'),
          ),
        ],
        // D-112 · ELIMINAR VA AL FINAL Y EN ROJO, como el de una sucursal. Sólo el
        // Maestro lo ve, y sólo con los dos permisos que el `DELETE` exige: el de
        // servicios y el de precios.
        if (!widget.editando &&
            widget.esMaestro &&
            widget.capacidades.puedeArchivar &&
            widget.puedeTocarPrecios)
          RisegButton(
            label: 'Eliminar',
            variant: RisegButtonVariant.danger,
            icon: Icons.delete_outline,
            onPressed: _guardando || _eliminando ? null : _eliminar,
          ),
      ],
      cifras: [
        // EL PAR «X DE Y», Y LA DECISIÓN DE CÓMO SE LEE NO ESTÁ AQUÍ: está en el modelo,
        // porque los tres casos —las dos cifras, sólo las plazas, sólo la gente— son una
        // sola regla.
        //
        // 🚫 **EN UN TERMINADO SE ENSEÑA IGUAL**, y es lo correcto aunque suene raro: las
        // dos cifras salen de FECHAS, así que un servicio terminado ayer dice «0 de 0» y
        // uno terminado hoy dice «3 de 3» —la gente de hoy trabajó hoy—. Esconder el par
        // ahí borraría a quien cubrió el último día.
        if (i?.coberturaEnPantalla case final par?)
          RisegCifra(
            par.etiqueta,
            par.valor,
            nota: par.nota,
            clave: claveDeLaCoberturaDelServicio,
          ),
        // LOS TURNOS DE QUIEN TRABAJA HOY (C5, fila 2: «Cobertura/turnos»). Va junto al par
        // porque sale de la MISMA gente y del mismo permiso.
        //
        // 🚫 **SIN EL PERMISO DE PERSONAL NO SALE, y no dice «Sin turno»**: la redacción
        // devuelve nulo y aquí no se pinta nada. Vacía sí sale, y dice «Sin turno
        // registrado» — que es verdad tanto si no hay nadie como si nadie tiene turno
        // puesto.
        if (i?.turnosEnPantalla case final turnos?)
          RisegCifra(
            'Turnos',
            turnos,
            nota: 'Del personal asignado hoy.',
            clave: claveDeLosTurnosDelServicio,
          ),
        if (i != null)
          RisegCifra(
            'Importe contratado',
            // ⚠️ **AUSENCIA NUNCA ES CERO.** Una lista vacía significa que no hay
            // condiciones comerciales vigentes, y «$0.00» diría que el servicio no vale
            // nada. Son dos cosas distintas y se dicen distinto.
            i.importeMensual.isEmpty
                ? 'Sin condiciones vigentes'
                : i.importeMensual.map((m) => m.enPantalla).join(' · '),
            // LA TABLA CON Y SIN IVA, AL MES Y POR DÍA (dueño, 14-dic-2026).
            contenido: i.importeMensual.isEmpty
                ? null
                : TablaDelImporte(montos: i.importeMensual),
            // 🚫 **YA NO SE AVISA DEL IVA MIXTO** cuando llega el desglose: desde el
            // 14-dic-2026 al IVA incluido se le quita antes de sumar, así que la cifra sin
            // IVA ES un subtotal. Contra un servidor anterior el aviso sigue, pegado a la
            // cifra ([D-82], segundo tercio), porque ahí la suma todavía mezcla.
            nota: i.notaDelImporteMensual,
          ),
        // LA SEGUNDA CIFRA, Y SÓLO CUANDO HAY ALGO QUE DECIR (dueño, 19-nov-2026). Antes
        // «Importe mensual» mezclaba las líneas dadas de baja con las que cobran, así que
        // dar de baja una línea no movía el encabezado: lo midió él en su prueba. Ahora la
        // primera cifra es lo que se cobra y ésta es lo que se va, con su fecha.
        //
        // 🚫 Y NO SE ENSEÑA UN «$0.00» cuando no hay nada por cerrar: sería un dato donde
        // no hay ninguno. Ausencia no es cero, igual que arriba.
        if (i?.porCerrarEnPantalla case final porCerrar?)
          RisegCifra('Por cerrar', porCerrar),
        if (i != null)
          RisegCifra(
            terminado ? 'Duró' : 'Antigüedad',
            i.antiguedadEnPantalla,
            // EN UN TERMINADO DEJA DE CRECER: se mide hasta su término, porque lo que
            // dice es cuánto duró.
            nota: terminado ? 'Hasta su término.' : null,
          ),
        ...cifraDeDocumentos(
          _documentosPendientes,
          widget.editando ? null : widget.alVerDocumentos,
        ),
      ],
    );
  }

  /// En qué pestaña cae el primer error, para abrirla antes de pintarlo.
  ///
  /// ⚠️ **SIN ESTO EL ESTILO B ESTRENARÍA UN FALLO PROPIO:** con el domicilio en su
  /// pestaña, guardar con la colonia vacía señalaría un campo que **no está a la vista**,
  /// y la pantalla parecería no hacer nada al pulsar «Guardar».
  int _pestanaDeLosErrores(Map<String, String> faltantes) =>
      faltantes.keys.any((k) => k.startsWith('address.'))
      ? _pestanaOperacion
      : _pestanaDatos;

  // =========================================================================
  // Las tres pestañas
  // =========================================================================

  /// **Operación:** qué se contrató, dónde se presta, quién responde y hasta cuándo.
  Widget _contenidoDeOperacion(Servicio s) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PuestosContratados(lineas: _lineas, modalidades: _modalidades),
      const SizedBox(height: AppSpacing.md),
      LayoutBuilder(
        builder: (context, caja) {
          // EDITANDO O EN ESTRECHO VAN UNA DEBAJO DE OTRA: los diez campos de la dirección
          // no caben en media pantalla.
          if (widget.editando || caja.maxWidth < AppBreakpoints.compact) {
            return Column(
              children: [
                _tarjetaDeLaDireccion(),
                const SizedBox(height: AppSpacing.md),
                _tarjetaDelSupervisor(),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _tarjetaDeLaDireccion()),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: _tarjetaDelSupervisor()),
            ],
          );
        },
      ),
      const SizedBox(height: AppSpacing.md),
      _tarjetaDelTermino(s),
    ],
  );

  /// **Contrato y precios:** el papel que lo cubre y lo que cobra cada línea.
  Widget _contenidoDePrecios(Servicio s) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _tarjetaDelContrato(s),
      const SizedBox(height: AppSpacing.md),
      _seccionDeLineas(s),
      const SizedBox(height: AppSpacing.md),
      TarjetaDeCobro(
        repositorio: widget.cobro,
        clientes: widget.clientes,
        empresaId: widget.empresaId,
        clienteId: s.clienteId,
        servicioId: s.id,
        subtitulo: [
          s.codigo,
          s.nombre,
          if (_cliente case final c?) c.nombreComercial,
        ].join(' · '),
        guardia: widget.guardia,
        hoy: widget.hoy(),
        puedeCapturar: widget.puedeCapturarCobro,
        puedeCorregir: widget.puedeCorregirCobro,
        alLeer: (c) => setState(() => _cobro = c),
      ),
    ],
  );

  Widget _tarjetaDelContrato(Servicio s) {
    final colors = context.colors;
    final contratos = _contratos;
    final contrato = contratos == null ? null : contratoDeLaFicha(contratos);

    return RisegTarjeta(
      titulo: 'Contrato',
      alDerecha: contrato == null
          ? null
          : RisegButton(
              label: 'Ver contrato',
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: () => _verContrato(s, contrato),
            ),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (contrato != null)
            Text.rich(
              key: const Key('contrato_del_servicio'),
              TextSpan(
                children: [
                  const TextSpan(text: 'Contrato: '),
                  TextSpan(
                    text: contrato.codigo,
                    style: AppTypography.bodyStrong,
                  ),
                  TextSpan(text: ' · ${comoVaElContrato(contrato)}'),
                ],
              ),
              style: AppTypography.body,
            )
          else
            Text(
              contratos == null
                  ? 'No se pudo leer su contrato. Recarga la página para intentarlo otra vez.'
                  : 'Este servicio no tiene contrato.',
              style: AppTypography.body,
            ),
          if (contratos != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              contrato == null
                  ? 'Se captura desde el cliente, en sus contratos.'
                  : 'Se renueva desde el contrato, no desde aquí.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  /// Abre el contrato **para leerlo**: se administra desde el cliente.
  Future<void> _verContrato(Servicio s, Contrato contrato) => abrirDetalleDeContrato(
    context,
    repositorio: widget.contratos,
    empresaId: widget.empresaId,
    contrato: contrato,
    hoy: widget.hoy(),
    guardia: widget.guardia,
    serviciosDelCliente: [
      (
        id: s.id,
        codigo: s.codigo,
        nombre: s.nombre,
        activo: s.estado == EstatusDeServicio.activo,
        inicio: s.inicio,
        termino: s.termino,
      ),
    ],
  );

  /// **Datos generales:** lo que se corrige, lo que sólo se lee y las asignaciones.
  Widget _contenidoDeDatos(Servicio s) {
    final editando = widget.editando;
    final puedeEscribir = editando && !_guardando;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RisegTarjeta(
          // LA LETRA CHICA, UNA VEZ POR SECCIÓN Y NO POR CAMPO: era el cuarto problema
          // del dueño. Y dice la consecuencia para quien captura, no el por qué interno.
          nota: editando
              ? 'El cliente queda fijo: no se puede cambiar. La dirección se corrige en '
                    '«Operación».'
              : 'El cliente queda fijo: no se puede cambiar.',
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 🚫 **EN CONSULTA NO HAY UN SOLO CUADRO.** Era el problema de «la vista se
              // ve casi igual que la edición»: un `RisegTextField` apagado con el dato
              // dentro parece un campo que no te dejan tocar, no un dato.
              if (!editando)
                RisegDatoEnLinea(
                  etiqueta: 'Tipo de servicio',
                  valor: _nombreDelTipo(s),
                )
              else
                RisegCuadricula(
                  celdas: [
                    RisegCelda.media(
                      RisegTextField(
                        label: 'Nombre del servicio',
                        controller: _nombre,
                        focusNode: _focos['name'],
                        enabled: puedeEscribir,
                        errorText: _faltantes['name'],
                      ),
                    ),
                    RisegCelda.media(
                      RisegSelect<String?>(
                        label: 'Tipo de servicio',
                        value: _tipoId,
                        enabled: puedeEscribir,
                        items: [
                          // ⚠️ **EL TIPO ACTUAL SE OFRECE AUNQUE ESTÉ RETIRADO.** Si no,
                          // un servicio con un tipo que la empresa desactivó abriría el
                          // expediente con el selector en blanco, y guardar cualquier otra
                          // corrección le cambiaría el tipo sin que nadie lo pidiera. Un
                          // retirado no se puede ELEGIR; el que ya está, se conserva.
                          for (final t in _tipos)
                            if (t.estaActivo || t.id == s.tipoId)
                              RisegSelectItem(
                                value: t.id,
                                label: t.estaActivo
                                    ? t.nombre
                                    : '${t.nombre} (retirado)',
                              ),
                        ],
                        onChanged: (v) => setState(() => _tipoId = v),
                      ),
                    ),
                    RisegCelda.ancha(
                      RisegTextField(
                        label: 'Observaciones',
                        controller: _observaciones,
                        enabled: puedeEscribir,
                        maxLines: 3,
                      ),
                    ),
                  ],
                ),

              // ⚠️ **LO QUE NUNCA SE EDITA ES UN DATO, NO UN CAMPO APAGADO**, y por eso
              // se lee igual en consulta y en edición: el folio y las tres fechas no
              // cambian desde aquí ni en modo edición, así que pintarlos como cuadros
              // deshabilitados sólo invitaba a intentar escribir en ellos.
              if (editando) const SizedBox(height: AppSpacing.md),
              RisegDatoEnLinea(etiqueta: 'Folio', valor: s.codigo),
              RisegDatoEnLinea(
                etiqueta: 'Fecha de inicio',
                valor: _inicio.text,
                vacioDice: 'Sin fecha de inicio',
              ),
              // D-58 · ES OTRA COSA QUE EL INICIO, y por eso están los dos: una es cuándo
              // empezó a operar el servicio y otra cuándo se capturó la fila.
              RisegDatoEnLinea(
                etiqueta: 'Alta en el sistema',
                valor: _creado.text,
              ),
              RisegDatoEnLinea(
                etiqueta: 'Última actualización',
                valor: _actualizado.text,
              ),
              // LAS OBSERVACIONES AL FINAL, y es lo que la captura enseñó: es el único
              // dato largo, y en medio de la lista parte los renglones cortos en dos
              // bloques que ya no se leen como una columna.
              if (!editando)
                RisegDatoEnLinea(
                  etiqueta: 'Observaciones',
                  valor: s.observaciones,
                  vacioDice: 'Sin observaciones',
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // SE GUARDAN AL MOMENTO, cada una por su ruta, así que se ofrecen igual en consulta.
        _tarjetaDeLosVinculos(s),
      ],
    );
  }

  /// Cómo se llama el tipo del servicio, con lo que el catálogo trajo.
  ///
  /// **Nunca un identificador en pantalla:** si el catálogo no cargó, se dice que no se
  /// pudo leer en vez de enseñar un UUID, que no le sirve a nadie.
  String _nombreDelTipo(Servicio s) {
    for (final t in _tipos) {
      if (t.id != s.tipoId) continue;

      return t.estaActivo ? t.nombre : '${t.nombre} (retirado)';
    }

    return '';
  }

  /// **Configuración comercial (C3):** las líneas, lo que cobran hoy y lo que cobrarán.
  ///
  /// ⚠️ **Se monta con `key` del servicio** para que cambiar de expediente no reutilice el
  /// estado de la pestaña: sin ella, abrir otro servicio enseñaría durante un instante las
  /// líneas del anterior — y «durante un instante» es suficiente para que alguien lea un
  /// precio que no es de ese cliente.
  Widget _seccionDeLineas(Servicio s) => SeccionComercial(
    key: ValueKey('comercial-${widget.servicioId}'),
    repositorio: widget.condiciones,
    empresaId: widget.empresaId,
    servicioId: widget.servicioId,
    // PARA «CAMBIAR PRECIOS», que abre el aumento del cliente con todos sus servicios.
    clienteId: s.clienteId,
    nombreDelCliente: _cliente?.nombreComercial,
    puestos: widget.puestos,
    areas: widget.areas,
    puedeAdministrar: widget.capacidades.puedeModificar,
    puedeTocarPrecios: widget.puedeTocarPrecios,
    puedeVerSueldos: widget.puedeVerSueldos,
    hoy: widget.hoy,
    guardia: widget.guardia,
    // LA VIDA DEL SERVICIO BAJA A LA PESTAÑA (D-84): «sigue cobrando sin fecha de término»
    // no puede pasarse de ella, así que el diálogo de cancelar ofrece el término del
    // servicio y lo nombra.
    terminoDelServicio: _servicio?.termino,
    // 🚫 EL AVISO HACIA ARRIBA, que es lo que faltaba: sin esto el encabezado seguía
    // diciendo «Sin condiciones vigentes» después de guardar una condición que sí cobra.
    alCambiarLoQueCobra: _relerLosIndicadores,
    // D-112 · «Eliminar» en el menú de cada línea, sólo para el Maestro.
    esMaestro: widget.esMaestro,
  );

  /// Vuelve a leer **los indicadores y lo contratado**, que es lo que mueve un precio.
  ///
  /// ⚠️ **No recarga el expediente entero**, y es deliberado: lo que cambió es lo que se
  /// cobra, y una recarga completa pediría otra vez el cliente, su logotipo, el domicilio y
  /// las tres listas de los selectores — y además haría parpadear la pestaña que la persona
  /// está mirando.
  Future<void> _relerLosIndicadores() async {
    final (indicadores, lineas) = await (
      widget.repositorio.indicadores(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
      ),
      widget.condiciones.lineas(
        empresaId: widget.empresaId,
        servicioId: widget.servicioId,
      ),
    ).wait;

    if (!mounted) return;

    // «PUESTOS CONTRATADOS» SE LEE DE AQUÍ: sin esto, volver a Operación después de agregar
    // una línea enseñaría la lista de antes.
    lineas.when(ok: (l) => setState(() => _lineas = l), failure: (_) {});

    indicadores.when(
      ok: (i) => setState(() => _indicadores = i),
      // UN FALLO AQUÍ NO ESTORBA: lo que se guardó se guardó, y el encabezado se queda con
      // lo que tenía. Enseñar un error por un indicador que no bajó daría a entender que la
      // condición no se guardó, que es lo contrario de lo que pasó.
      failure: (_) {},
    );
  }

  /// **Dirección:** en consulta como texto, en edición los diez campos.
  Widget _tarjetaDeLaDireccion() => RisegTarjeta(
    titulo: 'Dirección',
    // 🚫 **NINGÚN NÚMERO DE MIGRACIÓN EN LA PANTALLA.** Esto decía «desde la 0059 no
    // existe un servicio sin domicilio operativo», y el dueño lo leyó en el ensayo: a
    // quien captura no le dice nada, y lo vigila `textos_sin_jerga_interna_test.dart`.
    nota: widget.editando
        ? 'Dónde se presta el servicio. Se corrige, pero no se puede dejar vacío.'
        : 'Dónde se presta el servicio.',
    hijo: widget.editando
        ? SeccionDeDomicilio(
            // SIN TÍTULO: ya lo pone la tarjeta, y repetirlo lo diría dos veces.
            titulo: '',
            campos: _domicilio,
            habilitado: !_guardando,
            erroresPorCampo: _faltantes,
            focos: _focos,
            descripcion: '',
          )
        : DomicilioEnDosRenglones(direccion: _domicilioCargado),
  );

  /// El término, con **una sola puerta** para terminar y para programar (C7-4).
  Widget _tarjetaDelTermino(Servicio s) {
    final termino = s.termino;
    final terminado = s.estado?.esFinalizado ?? false;
    final puedeCambiar = widget.capacidades.puedeModificar && !_guardando;

    // 🚫 **UNA SOLA REGLA, LA MISMA QUE EL SERVIDOR: RENOVAR EXIGE EL PERMISO DE PRECIOS.**
    // Lo preguntó el dueño el 14 de noviembre de 2026 al ver que una prueba decía lo
    // contrario, y tenía razón: renovar **reprograma el precio de cada línea** —el periodo
    // nuevo no hereda nada—, así que `POST …/renew` exige `manage` Y `pricing.manage`. Sin
    // el segundo lo que queda es **mover la fecha**, que es «Programar», y eso sí es
    // `manage`. Ofrecer «Renovar» sin el permiso era ofrecer un 403.
    final puedeRenovar = puedeCambiar && widget.puedeTocarPrecios;

    return RisegTarjeta(
      titulo: 'Término',
      nota: terminado
          // EN UN TERMINADO LA FECHA ES UN HECHO, no un plan: no se «programa» algo que
          // ya pasó, así que aquí no se ofrece cambiarla.
          ? 'El servicio ya terminó. Para volver a operarlo, reactívalo desde '
                '«Cambiar estatus».'
          : termino != null && puedeCambiar && !widget.puedeTocarPrecios
          // SE DICE POR QUÉ NO SE OFRECE RENOVAR, en vez de enseñar un botón que falla o
          // esconderlo sin explicación.
          ? 'Cuándo deja de operar. Renovar vuelve a poner el precio de cada línea, así '
                'que pide permiso de precios: sin él sólo se puede mover la fecha.'
          : null,
      hijo: _DatoConBotones(
        texto: termino == null
            ? 'Sin fecha de término'
            : '${terminado ? 'Terminó' : 'Termina'} el ${fechaDeNegocioCorta(termino)}',
        botones: [
          if (puedeCambiar && !terminado) ...[
            if (termino != null && puedeRenovar)
              RisegButton(
                label: 'Renovar / extender',
                variant: RisegButtonVariant.secondary,
                size: RisegButtonSize.compact,
                icon: Icons.event_repeat_outlined,
                onPressed: _renovarOExtender,
              ),
            RisegButton(
              label: 'Terminar o programar su término',
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: _terminarOProgramar,
            ),
          ],
        ],
      ),
    );
  }

  /// Quién RESPONDE por el servicio.
  ///
  /// 🚫 **No es personal asignado al servicio.** La asignación de personal lleva ZONA —lo
  /// dice la 0046—, así que esto nombra a quien responde, no a quien trabaja ahí.
  Widget _tarjetaDelSupervisor() {
    final colors = context.colors;
    final s = _supervisor;
    final puedeEscribir = widget.capacidades.puedeModificar && !_guardando;

    // HACEN FALTA LAS DOS COSAS, y son de dos módulos: escribir el vínculo es de
    // Comercial y elegir a quién obliga a leer Personal.
    final seOfreceElegir = puedeEscribir && widget.puedeElegirSupervisor;

    return RisegTarjeta(
      titulo: 'Supervisor responsable',
      nota: puedeEscribir && !widget.puedeElegirSupervisor
          // SE DICE POR QUÉ NO SE OFRECE, en vez de enseñar un hueco sin explicación.
          ? 'Para elegir un supervisor hace falta permiso de lectura en Personal: '
                'la lista de empleados es de ese módulo.'
          : 'Quién responde por este servicio. Puede ser cualquier empleado activo.',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DatoConBotones(
            texto: s == null
                ? 'Sin supervisor asignado'
                : '${s.nombreCompleto} · empleado ${s.numeroDeEmpleado}',
            botones: [
                // ⚠️ **LA INSIGNIA «BAJA», que es la razón de que esta ruta devuelva
                // `isActive`.** Un supervisor que deja de estar activo NO se desvincula
                // solo —decisión del dueño—, así que la ficha tiene que poder decir que
                // esa persona ya no está en vez de enseñar un nombre que parece vigente.
                if (s != null && !s.estaActivo)
                  const RisegStatusBadge(
                    label: 'Baja',
                    tone: RisegStatusTone.warning,
                    icon: Icons.person_off_outlined,
                  ),
                if (seOfreceElegir)
                  RisegButton(
                    label: s == null ? 'Asignar' : 'Cambiar',
                    variant: RisegButtonVariant.secondary,
                    size: RisegButtonSize.compact,
                    icon: s == null ? Icons.person_add_alt : null,
                    onPressed: _elegirSupervisor,
                  ),
                if (s != null && puedeEscribir)
                  RisegButton(
                    label: 'Quitar',
                    variant: RisegButtonVariant.secondary,
                    size: RisegButtonSize.compact,
                    onPressed: _quitarSupervisor,
                  ),
            ],
          ),
          if (s != null && !s.estaActivo) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Esta persona ya no está activa en la empresa. El servicio conserva '
              'la referencia —no se borra sola— pero conviene nombrar a otra.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tarjetaDeLosVinculos(Servicio s) => RisegTarjeta(
    titulo: 'Asignaciones',
    // LA LETRA CHICA, UNA VEZ POR TARJETA Y EN UNA LÍNEA. Tenía tres frases —cuándo se
    // guardan, cuándo piden motivo y qué es la sucursal propia—, y el dueño lo marcó el
    // 12 de noviembre de 2026: lo que no cabe en una línea no se lee. Lo que cada fila
    // hace al pulsarla ya lo dice su propio diálogo.
    nota: 'Se guardan al momento, cada una por su lado.',
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 🔑 SE ELIGE EN UN SOLO LUGAR (CP-03, 15-dic-2026): en «Cómo se cobra», junto con lo
        // demás que pide el portal de factura. Aquí se lee y se lleva hasta allá.
        RisegDatoEnLinea(
          etiqueta: 'Razón social',
          valor: _cobro == null
              ? noSePuedeMostrar
              : _cobro!.actual?.razonSocial?.nombre,
          vacioDice: 'Sin elegir',
          alFinal: TextButton(
            key: const Key('servicio-ver-como-se-cobra'),
            // EDITANDO NO SE SALTA DE PESTAÑA: lo escrito aquí quedaría fuera de la vista.
            onPressed: widget.editando
                ? null
                : () => setState(() => _pestana = _pestanaPrecios),
            child: const Text('Ver en «Cómo se cobra»'),
          ),
        ),
        _Vinculo(
          etiqueta: 'Contacto responsable',
          valor: _nombreVinculado(
            _contactos,
            s.contactoResponsableId,
            (c) => c.id,
            (c) => c.nombre,
          ),
          puedeCambiar: widget.capacidades.puedeModificar && !_guardando,
          hayDeDonde: _contactos.hayDeDonde,
          vacioDice: _contactos.noSePudo ?? 'Este cliente todavía no tiene contactos.',
          onCambiar: _cambiarContacto,
          onQuitar: s.contactoResponsableId == null ? null : _quitarContacto,
        ),
        _Vinculo(
          // 🚫 LA FRONTERA, DICHA EN LA PANTALLA: `Branch` es destino administrativo y
          // `Service` el operativo. Dónde se presta es el domicilio de la otra pestaña.
          // La etiqueta se dejó corta a propósito —«Sucursal propia que lo administra»
          // partía en dos renglones la columna de etiquetas— y la frontera se dice en la
          // nota de la tarjeta, que se lee una vez.
          etiqueta: 'Sucursal propia',
          valor: _nombreVinculado(
            _sucursales,
            s.sucursalAdministrativaId,
            (b) => b.id,
            (b) => b.nombre,
          ),
          puedeCambiar: widget.capacidades.puedeModificar && !_guardando,
          hayDeDonde: _sucursales.hayDeDonde,
          // 🚫 **ÉSTA ERA LA SEGUNDA FRASE FALSA DE LA RONDA** ([D-103]): con un usuario
          // sin `organizacion.ver`, `/branches` contesta **403**, la lista caía a vacía y
          // la pantalla afirmaba «La empresa todavía no tiene sucursales». ⚠️ Y la leía
          // **aunque no pudiera modificar nada**, porque `_Vinculo` pinta `vacioDice`
          // dentro de `if (!hayDeDonde)`, sin mirar `puedeCambiar`.
          vacioDice: _sucursales.noSePudo ?? 'La empresa todavía no tiene sucursales.',
          onCambiar: _cambiarSucursal,
          onQuitar: s.sucursalAdministrativaId == null ? null : _quitarSucursal,
        ),
      ],
    ),
  );

  // =========================================================================
  // Guardar
  // =========================================================================

  /// Guarda lo que cambió, **y nada más**.
  ///
  /// El motivo se pide **antes** de mandar nada, por lo mismo que el servidor lo valida
  /// primero: no es un campo del formulario, es la condición para corregir.
  Future<void> _guardar() async {
    final s = _servicio;
    if (s == null) return;

    final nombre = _nombre.text.trim();

    final cambioElNombre = nombre != s.nombre;
    final cambioElTipo = _tipoId != null && _tipoId != s.tipoId;
    final cambiaronLasObservaciones = _observacionesEscritas != s.observaciones;

    final cambioElServicio =
        cambioElNombre || cambioElTipo || cambiaronLasObservaciones;
    final cambioElDomicilio = !_domicilio.igualA(_domicilioCargado);

    // ⚠️ **LO QUE FALTA, COMPLETO Y EN SU CAMPO** (11 de noviembre de 2026). Antes sólo
    // se podía señalar el nombre, y los seis campos del domicilio se descubrían de uno en
    // uno: el servidor contesta **el primero que falta y para**.
    //
    // ⚠️ **EL DOMICILIO SE MIRA SÓLO SI CAMBIÓ**, y no es pereza: el que vino del
    // servidor ya pasó por sus reglas, pero una fila vieja —traída del escritorio— podría
    // no cumplirlas, y entonces corregir el NOMBRE se quedaría bloqueado por un código
    // postal que nadie tocó. Lo que se valida es lo que se va a mandar.
    final faltantes = <String, String>{
      if (nombre.isEmpty) 'name': 'Falta el nombre del servicio.',
      if (cambioElDomicilio) ..._domicilio.faltantesSiendoObligatorio,
    };

    if (faltantes.isNotEmpty) {
      setState(() {
        _faltantes = faltantes;
        // ⚠️ **LA PESTAÑA SE MUEVE AL ERROR, y sin esto el estilo B estrenaría un fallo
        // propio:** con el domicilio en su pestaña, señalar la colonia vacía mientras se
        // mira «General» pintaría el error **donde nadie está mirando**, y «Guardar»
        // parecería no hacer nada.
        _pestana = _pestanaDeLosErrores(faltantes);
      });
      _focos.llevarLaVistaAlPrimerError(faltantes);

      return;
    }

    // NADA QUE GUARDAR NO ES UN ERROR: se vuelve a la consulta, que es lo que esa
    // persona quería. Mandar el `PATCH` igual respondería «No hay nada que modificar».
    if (!cambioElServicio && !cambioElDomicilio) {
      widget.alIrADentro(null);

      return;
    }

    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'Corregir el servicio',
      etiquetaMotivo: 'Motivo de la corrección',
      confirmarLabel: 'Guardar',
      cancelarLabel: 'Seguir editando',
      errorMotivoRequerido:
          'Falta el motivo. Queda en la bitácora y es lo que explica por qué '
          'cambió este dato.',
    );

    if (motivo == null || !mounted) return;

    setState(() {
      _guardando = true;
      _faltantes = const {};
    });

    // ⚠️ **EL SERVICIO PRIMERO Y EL DOMICILIO DESPUÉS**, y el orden importa: si falla el
    // primero no se ha tocado nada, y si falla el segundo lo que quedó guardado es una
    // corrección con su motivo en la auditoría — algo que se puede leer y rehacer.
    var guardadoElServicio = false;

    if (cambioElServicio) {
      final resultado = await widget.repositorio.corregir(
        empresaId: widget.empresaId,
        servicioId: s.id,
        motivo: motivo,
        // CADA CAMPO VIAJA SÓLO SI CAMBIÓ: mandando los tres «porque están ahí», un
        // cambio de nombre arrastraría unas observaciones que nadie tocó — y el evento
        // de la auditoría diría que también cambiaron.
        nombre: cambioElNombre ? nombre : null,
        tipoId: cambioElTipo ? _tipoId : null,
        observaciones: cambiaronLasObservaciones ? _observacionesEscritas : null,
      );

      if (!mounted) return;

      final fallo = resultado.when<Failure?>(
        ok: (actualizado) {
          _servicio = actualizado;
          guardadoElServicio = true;

          return null;
        },
        failure: (f) => f,
      );

      if (fallo != null) {
        setState(() => _guardando = false);
        mostrarRechazoDelServidor(context, fallo);

        return;
      }
    }

    if (cambioElDomicilio) {
      final direccion = _domicilio.direccion;

      // VACIARLO NO SE MANDA: el servidor no puede borrarlo —no hay `DELETE` y su `PUT`
      // exige los seis obligatorios— y contestaría «Falta la calle.», que es cierto y no
      // explica qué pasa. Se dice aquí.
      if (direccion == null) {
        setState(() => _guardando = false);

        RisegFeedback.showError(
          context,
          guardadoElServicio
              ? 'Se guardaron los datos del servicio. El domicilio operativo no se '
                    'puede quitar: corrígelo o vuelve a escribirlo como estaba.'
              : 'El domicilio operativo no se puede quitar: corrígelo o vuelve a '
                    'escribirlo como estaba.',
        );

        return;
      }

      final resultado = await widget.repositorio.guardarDomicilio(
        empresaId: widget.empresaId,
        servicioId: s.id,
        domicilio: direccion,
      );

      if (!mounted) return;

      final fallo = resultado.when<Failure?>(
        ok: (d) {
          _domicilioCargado = d;

          return null;
        },
        failure: (f) => f,
      );

      if (fallo != null) {
        setState(() => _guardando = false);

        // SE DICE QUÉ SÍ QUEDÓ GUARDADO. Sin eso, quien lea «Falta la colonia.» pensaría
        // que no se guardó nada y volvería a escribir el nombre. Y no se intenta
        // deshacer: deshacer una corrección es otra corrección, con su motivo.
        RisegFeedback.showError(
          context,
          guardadoElServicio
              ? 'Se guardaron los datos del servicio, pero el domicilio no: '
                    '${MensajesHumanos.deMutacion(fallo)}'
              : MensajesHumanos.deMutacion(fallo),
        );

        return;
      }
    }

    if (!mounted) return;

    // ⚠️ **LA GUARDIA SE APAGA ANTES DE NAVEGAR:** `alIrADentro` pasa por el `onExit` de
    // la ruta, así que apagarla después dejaría salir la pregunta con el formulario ya
    // guardado —y la pantalla se quedaría en la edición—.
    setState(() {
      _guardando = false;
      _yaSeGuardo = true;
    });

    RisegFeedback.showSuccess(context, 'Se guardó el expediente del servicio.');
    widget.alIrADentro(null);
  }

  // =========================================================================
  // El estatus y el término
  // =========================================================================

  /// **Se movió el término o el estatus:** se pinta lo que llegó **y se avisa**.
  ///
  /// ⚠️ **LAS TRES ACCIONES PASAN POR AQUÍ, y de eso se trata.** Antes cada una repetía
  /// el mismo `setState`; con tres copias, la cuarta acción que mueva un término nacería
  /// sin avisar a la campana, y el síntoma —un número viejo— se ve igual que todo bien.
  void _seMovioElTermino(Servicio actualizado) {
    setState(() {
      _servicio = actualizado;
      _guardando = false;
    });

    widget.alMoverElTermino();
  }

  Future<void> _cambiarEstatus() async {
    final s = _servicio;
    if (s == null) return;

    final elegido = await showDialog<EstatusDeServicio>(
      context: context,
      builder: (_) => _DialogoDeEstatus(actual: s.estado),
    );

    if (elegido == null || !mounted) return;

    // ⚠️ **REACTIVAR UN TERMINADO EXIGE DECIDIR SU FECHA**: el servidor responde
    // `fecha_de_termino_requerida` si no llega. Terminar ya no pasa por aquí (C7-4): tiene su
    // propio cuadro, en Operación.
    var retirar = false;

    if (s.estado?.esFinalizado ?? false) {
      // 🚫 **REACTIVAR UN TERMINADO QUE COBRABA ES RENOVARLO** (decisión del dueño,
      // 14-nov-2026), y el servidor lo impone: por aquí responde 409 `renovacion_requerida`.
      // Si no se reprograma el precio de cada línea, el servicio vuelve a operar con sus
      // condiciones muertas en la fecha en que paró — operando sin cobrar.
      final renglones = await _renglonesDeRenovacion(s, ultimaComoReferencia: true);

      if (renglones == null || !mounted) return;

      // LAS QUE COBRABAN HASTA EL DÍA EN QUE PARÓ, que es la misma noción que usa el
      // servidor: una línea que ya había dejado de cobrar antes no se queda sin nada por
      // reactivar, así que no obliga a decidir su precio.
      final cobraban = [
        for (final r in renglones)
          if (r.vigente?.termino != null && r.vigente!.termino == s.termino) r,
      ];

      if (cobraban.isNotEmpty) {
        if (!widget.puedeTocarPrecios) {
          // SE DICE POR QUÉ NO SE PUEDE, en lugar de dejar que el guardado falle con un 409
          // que nadie sabe traducir.
          RisegFeedback.showError(
            context,
            'Reactivar este servicio vuelve a poner el precio de cada línea que cobraba, '
            'y para eso hace falta permiso de precios. Pídelo a quien los administre.',
          );

          return;
        }

        await _reactivarRenovando(s, cobraban);

        return;
      }

      // UN TERMINADO QUE NO COBRABA NADA se reactiva como siempre: no hay precio que
      // reprogramar, y pedir el permiso de precios para una decisión que no existe sería
      // pedirlo por simetría.
      retirar = s.termino != null;
    }

    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'Cambiar el estatus a ${elegido.nombre}',
      etiquetaMotivo: 'Motivo del cambio',
      confirmarLabel: 'Cambiar el estatus',
      cancelarLabel: 'Cancelar',
      errorMotivoRequerido:
          'Falta el motivo. Queda en la bitácora con el estatus anterior y el nuevo.',
    );

    if (motivo == null || !mounted) return;

    setState(() => _guardando = true);

    final resultado = await widget.repositorio.cambiarEstado(
      empresaId: widget.empresaId,
      servicioId: s.id,
      estatus: elegido,
      motivo: motivo,
      retirarTermino: retirar,
    );

    if (!mounted) return;

    resultado.when(
      ok: (actualizado) {
        _seMovioElTermino(actualizado);

        RisegFeedback.showSuccess(
          context,
          // 🚫 SIN «EN», igual que en el cliente: el estatus es un adjetivo del servicio,
          // no un sitio donde se queda. Dueño, 26-nov-2026.
          'El servicio quedó ${elegido.nombre.toLowerCase()}.',
        );
      },
      failure: (f) {
        setState(() => _guardando = false);
        mostrarRechazoDelServidor(context, f);
      },
    );
  }

  /// **Renovar o extender: mueve la fecha de término, o la quita, en un paso.**
  ///
  /// Pedido por el dueño el 11 de noviembre de 2026. El caso real es uno —el contrato se
  /// renovó— y lo que se sabe es **la fecha nueva** o **que ya no hay fecha**, así que las
  /// dos salidas viven en el mismo diálogo en vez de en dos botones que obligan a decidir
  /// cuál se parece más a lo que pasó.
  ///
  /// 🚫 **NO TOCA PRECIOS, y el diálogo lo dice.** Renovar con precios nuevos es otra
  /// cosa: necesita las condiciones comerciales y el contrato, y está comprometido como
  /// `CP-23`. Un botón llamado «Renovar» que moviera la fecha y dejara los precios viejos
  /// **en silencio** facturaría el periodo nuevo al precio anterior.
  /// Las líneas del servicio con la condición de la que parte cada una.
  ///
  /// Devuelve **nulo** cuando algo falló —y entonces ya lo dijo en pantalla—: una línea que
  /// se cayera en silencio entraría como «sin cambio» y quien renueve creería que no tenía
  /// precio.
  ///
  /// ⚠️ **[ultimaComoReferencia] cambia la pregunta.** Para renovar un servicio activo la
  /// referencia es la condición **vigente**; para **reactivar** uno terminado ninguna lo
  /// está —murieron cuando el servicio paró—, así que es **la última** que tuvo.
  Future<List<RenglonDeRenovacion>?> _renglonesDeRenovacion(
    Servicio s, {
    required bool ultimaComoReferencia,
  }) async {
    // 🔑 LA REGLA VIVE EN UN SOLO SITIO desde W1-C: la renovación de un contrato parte de
    // los mismos renglones, y una segunda copia se habría separado de ésta.
    final leidos = await renglonesDeRenovacion(
      condiciones: widget.condiciones,
      empresaId: widget.empresaId,
      servicioId: s.id,
      ultimaComoReferencia: ultimaComoReferencia,
    );

    if (!mounted) return null;

    return leidos.when(
      ok: (renglones) => renglones,
      failure: (f) {
        mostrarRechazoDelServidor(context, f);

        // 🚫 NO SE DEVUELVE UNA LISTA A MEDIAS: una línea que se cayera en silencio entraría
        // como «sin cambio» y quien renueve creería que no tenía precio.
        RisegFeedback.showError(
          context,
          'No se pudieron leer los precios de este servicio, así que no se puede '
          'renovar sin saber qué se está renovando. Inténtalo otra vez.',
        );

        return null;
      },
    );
  }

  Future<void> _renovarOExtender() async {
    final s = _servicio;
    if (s == null) return;

    final renglones = await _renglonesDeRenovacion(s, ultimaComoReferencia: false);

    if (renglones == null || !mounted) return;

    final plan = await mostrarRenovacion(
      context,
      nombreDelServicio: s.nombre,
      terminoActual: s.termino,
      hoy: widget.hoy(),
      renglones: renglones,
      puedeTocarPrecios: widget.puedeTocarPrecios,
      guardia: widget.guardia,
    );

    if (plan == null || !mounted) return;

    await _aplicarRenovacion(s, plan, reactivando: false);
  }

  /// **Reactivar renovando**: el mismo diálogo de tres pasos, en una sola transacción.
  ///
  /// 🚫 **Por qué no es «cambiar el estatus» y luego los precios.** Decisión del dueño del 14
  /// de noviembre de 2026: por separado, el servicio vuelve a operar con sus condiciones
  /// muertas en la fecha en que paró, o sea **operando sin cobrar**. El servidor lo impone —el
  /// cambio de estatus responde 409 en ese caso—, así que esto no es una comodidad de la
  /// pantalla: es el único camino.
  Future<void> _reactivarRenovando(
    Servicio s,
    List<RenglonDeRenovacion> renglones,
  ) async {
    final plan = await mostrarRenovacion(
      context,
      nombreDelServicio: s.nombre,
      terminoActual: s.termino,
      hoy: widget.hoy(),
      renglones: renglones,
      puedeTocarPrecios: widget.puedeTocarPrecios,
      guardia: widget.guardia,
      reactivando: true,
    );

    if (plan == null || !mounted) return;

    // EL MOTIVO, DESPUÉS DEL PLAN Y ANTES DE GUARDAR: reactivar es un cambio de estatus y
    // los cambios de estatus del servicio piden por qué. El servidor lo exige igual.
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'Reactivar ${s.nombre}',
      etiquetaMotivo: 'Motivo de la reactivación',
      confirmarLabel: 'Reactivar',
      cancelarLabel: 'Cancelar',
      errorMotivoRequerido:
          'Falta el motivo. Queda en la bitácora con el estatus anterior y el nuevo.',
    );

    if (motivo == null || !mounted) return;

    await _aplicarRenovacion(s, plan, reactivando: true, motivo: motivo);
  }

  /// Manda la renovación y cuenta lo que pasó. Compartido por renovar y por reactivar,
  /// porque **es la misma petición** con una bandera de diferencia.
  Future<void> _aplicarRenovacion(
    Servicio s,
    PlanDeRenovacion plan, {
    required bool reactivando,
    String? motivo,
  }) async {
    // 🚫 REACTIVAR SIN NADA QUE REPROGRAMAR NO LLEGA AQUÍ: ese caso lo resuelve el cambio de
    // estatus, y pasar por esta ruta mandaría una renovación sin precios, que el servidor
    // rechaza. Lo garantiza el enrutado de `_cambiarEstatus`; esto lo deja escrito.
    assert(
      !reactivando || plan.precios.isNotEmpty,
      'Reactivar por renovación exige al menos una línea que cobraba.',
    );

    setState(() => _guardando = true);

    // ✅ **UNA SOLA PETICIÓN: O ENTERA O NADA** (14-nov-2026). Hasta ese día esto movía la fecha
    // y después programaba cada precio por su cuenta: si el tercero fallaba, el servicio
    // quedaba renovado con dos precios nuevos y el resto **sin precio en el periodo nuevo**,
    // y lo único que lo decía era un «2 de 5» en un aviso. 🚫 **Un servicio medio renovado se
    // factura mal**, así que o se renueva entero o no se renueva.
    //
    // Y sin precios no hay nada que sea atómico: mover la fecha es una sentencia, y su ruta
    // pide otro permiso. Por eso siguen siendo dos caminos.
    final resultado = plan.precios.isEmpty
        ? plan.quitarElTermino
              ? await widget.repositorio.retirarTerminoProgramado(
                  empresaId: widget.empresaId,
                  servicioId: s.id,
                )
              : await widget.repositorio.programarTermino(
                  empresaId: widget.empresaId,
                  servicioId: s.id,
                  termino: plan.termino!,
                )
        : await widget.repositorio.renovar(
            empresaId: widget.empresaId,
            servicioId: s.id,
            termino: plan.termino,
            quitarElTermino: plan.quitarElTermino,
            desdeCuandoLosPrecios: plan.desdeCuandoLosPrecios,
            reactivar: reactivando,
            motivo: motivo,
            precios: [
              for (final p in plan.precios)
                // ⚠️ EL PRECIO VIAJA EN LA FORMA EN QUE ESA LÍNEA SE COTIZÓ (0066): el
                // unitario o el total, nunca los dos. Mandarlo en la otra forma responde
                // 422 `cotizacion_no_coincide`, y es correcto que responda — cambiar de
                // forma es renegociar cómo se cobra, no subir un precio.
                PrecioRenovado(
                  lineaId: p.linea.id,
                  precioUnitarioMenores: p.vigente.modo.esPorPersona
                      ? p.precioNuevoMenores
                      : null,
                  totalMensualMenores: p.vigente.modo.esPorPersona
                      ? null
                      : p.precioNuevoMenores,
                  version: p.vigente.version,
                  darDeBaja: p.seDaDeBaja,
                ),
            ],
          );

    if (!mounted) return;

    final servicioActualizado = resultado.when(
      ok: (actualizado) => actualizado,
      failure: (f) {
        setState(() => _guardando = false);
        mostrarRechazoDelServidor(context, f);

        return null;
      },
    );

    if (servicioActualizado == null) return;

    _seMovioElTermino(servicioActualizado);

    // ⚠️ SE DICEN LOS TRES NÚMEROS, que son tres cosas distintas: cuántas líneas siguen,
    // cuántas con otro importe y cuántas se dieron de baja. Decir sólo «renovado» dejaría la
    // baja —que es la decisión más caliente— sin confirmar en ninguna parte.
    final siguen = plan.precios.length - plan.bajas.length;
    final bajas = plan.bajas.length;
    final cambiaron = plan.cambios.length;

    RisegFeedback.showSuccess(
      context,
      switch ((plan.quitarElTermino, plan.precios.length)) {
        (true, 0) => 'Se quitó la fecha de término. Este servicio no cobra nada.',
        (false, 0) => 'Se movió la fecha de término. Este servicio no cobra nada.',
        _ =>
          [
            reactivando ? 'Reactivado.' : 'Renovado.',
            if (siguen == 0)
              'Ninguna línea sigue cobrando.'
            else
              '$siguen ${siguen == 1 ? 'línea sigue' : 'líneas siguen'} en el periodo nuevo'
                  '${cambiaron == 0 ? ', con el mismo precio.' : ', $cambiaron con precio nuevo.'}',
            if (bajas > 0)
              '${bajas == 1 ? 'Una línea se dio' : '$bajas líneas se dieron'} de baja al término.',
          ].join(' '),
      },
    );
  }

  /// **Terminar o programar su término**, en un solo cuadro (C7-4). La respuesta elige la
  /// ruta: «Ya terminó» cambia el estatus con su motivo; «Va a terminar» sólo pone la fecha.
  Future<void> _terminarOProgramar() async {
    final s = _servicio;
    if (s == null) return;

    // 🚫 **SIN PERMISO DE PRECIOS SÓLO SE PUEDE ACORTAR**, y el selector lo impone en lugar
    // de dejar que el servidor conteste 409 `renovacion_requerida`. La razón es la que el
    // dueño señaló el 14 de noviembre de 2026: **alargar no alarga las condiciones** —ningún
    // `UPDATE` de la fecha del servicio las toca—, así que el servicio operaría el periodo
    // nuevo con todas sus líneas muertas en la fecha vieja. Alargar es **renovar**.
    final soloAcortar = s.termino != null && !widget.puedeTocarPrecios;

    Servicio? actualizado;
    var yaTermino = false;

    final guardado = await mostrarTerminoDelServicio(
      context,
      servicio: '${s.codigo} · ${s.nombre}',
      hoy: widget.hoy(),
      inicio: s.inicio,
      tope: soloAcortar ? s.termino : null,
      guardia: widget.guardia,
      alGuardar: (decidido) async {
        yaTermino = decidido.yaTermino;

        final resultado = decidido.yaTermino
            ? await widget.repositorio.cambiarEstado(
                empresaId: widget.empresaId,
                servicioId: s.id,
                estatus: EstatusDeServicio.terminado,
                motivo: decidido.motivo!,
                termino: decidido.fecha,
              )
            : await widget.repositorio.programarTermino(
                empresaId: widget.empresaId,
                servicioId: s.id,
                termino: decidido.fecha,
              );

        return resultado.when<Failure?>(
          ok: (servicio) {
            actualizado = servicio;

            return null;
          },
          failure: (f) => f,
        );
      },
    );

    final nuevo = actualizado;
    if (!guardado || nuevo == null || !mounted) return;

    _seMovioElTermino(nuevo);

    RisegFeedback.showSuccess(
      context,
      yaTermino ? 'El servicio quedó terminado.' : 'Se programó el término.',
    );
  }

  /// D-112 · **Elimina el servicio, sólo si no tiene historia.**
  ///
  /// Primero pregunta al servidor. Con historia lo explica y ofrece terminarlo —con el
  /// mismo cuadro de «Terminar o programar su término»— si quien mira puede y no está ya
  /// terminado; sin historia pide el motivo y borra, y **sale del expediente**, que ya no
  /// existe.
  Future<void> _eliminar() async {
    final s = _servicio;
    if (s == null) return;

    final puedeTerminarlo =
        widget.capacidades.puedeModificar && !(s.estado?.esFinalizado ?? false);

    setState(() => _eliminando = true);

    final borrado = await eliminarSiNoTieneHistoria(
      context,
      queEs: 'el servicio',
      comoSeLlama: '${s.codigo} · ${s.nombre}',
      queSePierde:
          'El servicio desaparece, con sus líneas comerciales y su domicilio.',
      verificar: () => widget.repositorio.verificarEliminacion(
        empresaId: widget.empresaId,
        servicioId: s.id,
      ),
      eliminar: (motivo) => widget.repositorio.eliminar(
        empresaId: widget.empresaId,
        servicioId: s.id,
        motivo: motivo,
      ),
      enSuLugarDice: puedeTerminarlo ? 'Terminar el servicio' : null,
      enSuLugar: puedeTerminarlo
          ? () async {
              if (mounted) setState(() => _eliminando = false);
              await _terminarOProgramar();
            }
          : null,
    );

    if (!mounted) return;

    setState(() => _eliminando = false);

    if (borrado == null) return;

    RisegFeedback.showSuccess(
      context,
      'Se eliminó el servicio ${borrado.nombre}.',
    );

    // LO QUE SE MOVIÓ ES LO QUE LA CAMPANA CUENTA: un servicio con término programado que
    // desaparece deja de avisar.
    widget.alMoverElTermino();

    final alEliminarse = widget.alEliminarse;
    if (alEliminarse != null) {
      alEliminarse(s.clienteId);
    } else {
      widget.alVolver();
    }
  }

  // =========================================================================
  // El supervisor
  // =========================================================================

  Future<void> _elegirSupervisor() async {
    final s = _servicio;
    if (s == null) return;

    final elegido = await showDialog<EmpleadoElegible>(
      context: context,
      builder: (_) => _DialogoDeSupervisor(
        empleados: widget.empleados,
        empresaId: widget.empresaId,
      ),
    );

    if (elegido == null || !mounted) return;

    setState(() => _guardando = true);

    final resultado = await widget.repositorio.asignarSupervisor(
      empresaId: widget.empresaId,
      servicioId: s.id,
      empleadoId: elegido.id,
    );

    if (!mounted) return;

    resultado.when(
      ok: (actualizado) {
        setState(() {
          _servicio = actualizado;
          // SE PINTA LO ELEGIDO SIN VOLVER A PREGUNTAR: el empleado venía de una lista
          // de ACTIVOS, así que su insignia es la que acaba de verse en el selector.
          _supervisor = SupervisorDelServicio(
            empleadoId: elegido.id,
            numeroDeEmpleado: elegido.numero,
            nombreCompleto: elegido.nombreCompleto,
            estaActivo: elegido.estaActivo,
          );
          _guardando = false;
        });

        RisegFeedback.showSuccess(
          context,
          '${elegido.nombreCompleto} responde por este servicio.',
        );
      },
      failure: (f) {
        setState(() => _guardando = false);
        mostrarRechazoDelServidor(context, f);
      },
    );
  }

  Future<void> _quitarSupervisor() async {
    final s = _servicio;
    if (s == null) return;

    setState(() => _guardando = true);

    final resultado = await widget.repositorio.quitarSupervisor(
      empresaId: widget.empresaId,
      servicioId: s.id,
    );

    if (!mounted) return;

    resultado.when(
      ok: (actualizado) {
        setState(() {
          _servicio = actualizado;
          _supervisor = null;
          _guardando = false;
        });

        RisegFeedback.showSuccess(context, 'El servicio quedó sin supervisor.');
      },
      failure: (f) {
        setState(() => _guardando = false);
        mostrarRechazoDelServidor(context, f);
      },
    );
  }

  // =========================================================================
  // Los dos vínculos que se cambian aquí
  // =========================================================================

  Future<void> _cambiarContacto() async {
    final s = _servicio;
    if (s == null) return;

    final elegido = await _elegirDeUnaLista(
      titulo: 'Contacto responsable',
      opciones: [
        for (final c in _contactos.filas) (valor: c.id, etiqueta: c.nombre),
      ],
      actual: s.contactoResponsableId,
    );

    if (elegido == null || !mounted) return;

    await _aplicar(
      widget.repositorio.asignarContactoResponsable(
        empresaId: widget.empresaId,
        servicioId: s.id,
        contactoId: elegido,
      ),
      exito: 'Se asignó el contacto responsable.',
    );
  }

  Future<void> _quitarContacto() async {
    final s = _servicio;
    if (s == null) return;

    await _aplicar(
      widget.repositorio.quitarContactoResponsable(
        empresaId: widget.empresaId,
        servicioId: s.id,
      ),
      exito: 'Se quitó el contacto responsable.',
    );
  }

  Future<void> _cambiarSucursal() async {
    final s = _servicio;
    if (s == null) return;

    final elegida = await _elegirDeUnaLista(
      titulo: 'Sucursal administrativa',
      opciones: [
        // SÓLO LAS ACTIVAS SE OFRECEN, y la que ya está se conserva aunque no lo esté:
        // la misma regla que el tipo de servicio retirado.
        for (final b in _sucursales.filas)
          if (b.activa || b.id == s.sucursalAdministrativaId)
            (
              valor: b.id,
              etiqueta: b.activa ? b.nombre : '${b.nombre} (inactiva)',
            ),
      ],
      actual: s.sucursalAdministrativaId,
    );

    if (elegida == null || !mounted) return;

    await _aplicar(
      widget.repositorio.asignarSucursalAdministrativa(
        empresaId: widget.empresaId,
        servicioId: s.id,
        sucursalId: elegida,
      ),
      exito: 'Se asignó la sucursal administrativa.',
    );
  }

  Future<void> _quitarSucursal() async {
    final s = _servicio;
    if (s == null) return;

    await _aplicar(
      widget.repositorio.quitarSucursalAdministrativa(
        empresaId: widget.empresaId,
        servicioId: s.id,
      ),
      exito: 'Se quitó la sucursal administrativa.',
    );
  }

  /// Un diálogo que elige **uno** de una lista, o nulo si se cancela.
  Future<String?> _elegirDeUnaLista({
    required String titulo,
    required List<({String valor, String etiqueta})> opciones,
    required String? actual,
  }) => showDialog<String>(
    context: context,
    builder: (_) =>
        _DialogoDeLista(titulo: titulo, opciones: opciones, actual: actual),
  );

  /// Manda una mutación del servicio y refleja lo que devolvió. **Las seis rutas de
  /// vínculo devuelven el servicio entero**, así que su lectura también es una.
  Future<void> _aplicar(
    Future<Result<Servicio>> peticion, {
    required String exito,
  }) async {
    setState(() => _guardando = true);

    final resultado = await peticion;

    if (!mounted) return;

    resultado.when(
      ok: (actualizado) {
        setState(() {
          _servicio = actualizado;
          _guardando = false;
        });

        RisegFeedback.showSuccess(context, exito);
      },
      failure: (f) {
        setState(() => _guardando = false);
        mostrarRechazoDelServidor(context, f);
      },
    );
  }
}

// ===========================================================================
// Las piezas de la ficha
// ===========================================================================

class _Volver extends StatelessWidget {
  const _Volver({required this.onVolver});

  final VoidCallback onVolver;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      onTap: onVolver,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.arrow_back, size: 18, color: colors.textMuted),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'Servicios',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Un dato con sus botones a la derecha, que **bajan de renglón** si no caben: en media
/// pantalla el nombre del supervisor y dos botones no siempre entran juntos.
class _DatoConBotones extends StatelessWidget {
  const _DatoConBotones({required this.texto, required this.botones});

  final String texto;
  final List<Widget> botones;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        Text(texto, style: AppTypography.body),
        if (botones.isNotEmpty)
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: botones,
          ),
      ],
    ),
  );
}

/// Una fila de vínculo: qué está asignado y los dos botones.
///
/// ⚠️ **NO LLEVA SU PROPIA LETRA CHICA**, y es una de las cuatro cosas que el dueño pidió
/// arreglar el 11 de noviembre de 2026: había una nota debajo de cada una de las tres
/// filas, y tres notas seguidas no se leen. Lo que explica las tres va **una vez** en la
/// tarjeta que las contiene. Lo único que sigue aquí es [vacioDice], que **no es ayuda**:
/// es la razón por la que esta fila no tiene botón.
class _Vinculo extends StatelessWidget {
  const _Vinculo({
    required this.etiqueta,
    required this.valor,
    required this.puedeCambiar,
    required this.hayDeDonde,
    required this.vacioDice,
    required this.onCambiar,
    required this.onQuitar,
  });

  final String etiqueta;

  /// Lo asignado, o nulo si no hay nada.
  final String? valor;

  final bool puedeCambiar;

  /// Si hay de dónde elegir. **Sin opciones no se ofrece el botón**: abriría una lista
  /// vacía, que parece un error del producto y no la consecuencia de que el cliente
  /// todavía no tenga contactos.
  final bool hayDeDonde;

  final String vacioDice;
  final VoidCallback onCambiar;
  final VoidCallback? onQuitar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RisegDatoEnLinea(
          etiqueta: etiqueta,
          valor: valor,
          vacioDice: 'Sin asignar',
          alFinal: !puedeCambiar
              ? null
              : Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    if (hayDeDonde)
                      RisegButton(
                        label: valor == null ? 'Asignar' : 'Cambiar',
                        variant: RisegButtonVariant.secondary,
                        size: RisegButtonSize.compact,
                        onPressed: onCambiar,
                      ),
                    if (onQuitar != null)
                      RisegButton(
                        label: 'Quitar',
                        variant: RisegButtonVariant.secondary,
                        size: RisegButtonSize.compact,
                        onPressed: onQuitar,
                      ),
                  ],
                ),
        ),
        // SÓLO CUANDO NO HAY DE DÓNDE ELEGIR, y entonces no es letra chica: es la razón
        // por la que esta fila no tiene botón. Sin ella, el hueco parecería un defecto.
        if (!hayDeDonde)
          Padding(
            padding: const EdgeInsets.only(left: 210, bottom: AppSpacing.xs),
            child: Text(
              vacioDice,
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ),
      ],
    );
  }
}

// ===========================================================================
// Los diálogos
// ===========================================================================

class _DialogoDeEstatus extends StatelessWidget {
  const _DialogoDeEstatus({required this.actual});

  final EstatusDeServicio? actual;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final terminado = actual?.esFinalizado ?? false;

    return AlertDialog(
      backgroundColor: colors.surfaceSunken,
      title: const Text('Cambiar el estatus', style: AppTypography.heading2),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in EstatusDeServicio.values)
            // 🚫 **TERMINADO → SUSPENDIDO ESTÁ PROHIBIDO** y el servidor responde 409.
            // La celda prohibida no se ofrece: un botón que siempre falla es peor que
            // su ausencia, y aquí además confundiría «suspender» con «reactivar».
            //
            // Y **TERMINADO YA NO ESTÁ AQUÍ** (C7-4): terminar vive en Operación, junto a
            // programar el término, para que no haya dos caminos a lo mismo.
            if (e != actual &&
                e != EstatusDeServicio.terminado &&
                !(terminado && e == EstatusDeServicio.suspendido))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  terminado && e == EstatusDeServicio.activo
                      ? 'Reactivar'
                      : e.nombre,
                ),
                subtitle: Text(
                  switch (e) {
                    // ⚠️ YA NO DICE «se retira su fecha de término», porque desde el
                    // 14-nov-2026 no es verdad cuando el servicio cobraba: entonces
                    // reactivar es RENOVAR —el diálogo de tres pasos decide la fecha y el
                    // precio de cada línea— y prometer que se retira sería prometer otra cosa.
                    EstatusDeServicio.activo when terminado =>
                      'Vuelve a operar. Si tenía líneas cobrando, se renueva con sus precios.',
                    EstatusDeServicio.activo => 'Vuelve a operar.',
                    EstatusDeServicio.suspendido =>
                      'Deja de operar temporalmente. Se puede reactivar.',
                    EstatusDeServicio.terminado => '',
                  },
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
                onTap: () => Navigator.of(context).pop(e),
              ),
          if (!terminado)
            Text(
              'Para terminarlo, usa «Terminar o programar su término» en Operación.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
        ],
      ),
      actions: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

// ✅ EL DIÁLOGO DE RENOVACIÓN DE UN PASO YA NO ESTÁ AQUÍ, y lo que decía era verdad
// mientras duró: «no toca precios y lo dice», porque renovar con precios necesitaba las
// condiciones comerciales. **Ya existen** (C3), así que renovar pregunta el precio —tres
// pasos, en `dialogo_de_renovacion.dart`— y el aviso de lo que no hacía sobra.
//
// ⚠️ Lo que NO se cerró con esto es CP-23 entero: la **cadena del contrato** —que un
// contrato renueva a otro— sigue siendo de C6, y el resumen del tercer paso lo dice en voz
// alta en lugar de prometerlo.

/// Elige **uno** de una lista corta.
class _DialogoDeLista extends StatefulWidget {
  const _DialogoDeLista({
    required this.titulo,
    required this.opciones,
    required this.actual,
  });

  final String titulo;
  final List<({String valor, String etiqueta})> opciones;
  final String? actual;

  @override
  State<_DialogoDeLista> createState() => _DialogoDeListaState();
}

class _DialogoDeListaState extends State<_DialogoDeLista> {
  /// Lo marcado **todavía no es lo elegido**: se confirma con «Asignar».
  late String? _marcada = widget.actual;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AlertDialog(
      backgroundColor: colors.surfaceSunken,
      title: Text(widget.titulo, style: AppTypography.heading2),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final o in widget.opciones)
              RisegOpcion(
                titulo: o.etiqueta,
                marcada: o.valor == _marcada,
                alPulsar: () => setState(() => _marcada = o.valor),
              ),
          ],
        ),
      ),
      actions: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        // ⚠️ **ELEGIR NO ES DECIDIR, y antes lo era:** un clic en la fila asignaba y
        // cerraba. El dueño lo pidió el 12 de noviembre de 2026 — la fila marca y el
        // botón decide, así que se puede mirar sin comprometerse.
        RisegButton(
          label: 'Asignar',
          // SIN NADA MARCADO, APAGADO: un botón que no hace nada al pulsarlo enseña que
          // los botones no hacen nada.
          onPressed: _marcada == null || _marcada == widget.actual
              ? null
              : () => Navigator.of(context).pop(_marcada),
        ),
      ],
    );
  }
}

/// Elige al supervisor **buscando en el servidor**.
///
/// ⚠️ **No se filtra en la pantalla.** `GET /employees` pagina por cursor, así que filtrar
/// una página no es filtrar la plantilla: una empresa con trescientos empleados traería
/// los primeros cincuenta y «buscar» entre ellos encontraría a quien cupo, no a quien se
/// busca. El texto va al servidor.
class _DialogoDeSupervisor extends StatefulWidget {
  const _DialogoDeSupervisor({
    required this.empleados,
    required this.empresaId,
  });

  final EmpleadosRepositorioHttp empleados;
  final String empresaId;

  @override
  State<_DialogoDeSupervisor> createState() => _DialogoDeSupervisorState();
}

class _DialogoDeSupervisorState extends State<_DialogoDeSupervisor> {
  final _buscador = TextEditingController();

  /// Quién está marcado. **Todavía no es el supervisor**: eso lo decide «Asignar».
  EmpleadoElegible? _marcado;

  List<EmpleadoElegible>? _empleados;
  Failure? _fallo;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _buscar();
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  Future<void> _buscar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final resultado = await widget.empleados.activos(
      widget.empresaId,
      texto: _buscador.text,
    );

    if (!mounted) return;

    resultado.when(
      ok: (e) => setState(() {
        _empleados = e;
        _cargando = false;
      }),
      failure: (f) => setState(() {
        _fallo = f;
        _cargando = false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AlertDialog(
      backgroundColor: colors.surfaceSunken,
      title: const Text('Elegir supervisor', style: AppTypography.heading2),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: RisegTextField(
                    label: 'Buscar',
                    controller: _buscador,
                    helperText: 'Por nombre o número de empleado.',
                    onSubmitted: (_) => _buscar(),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                RisegButton(
                  label: 'Buscar',
                  variant: RisegButtonVariant.secondary,
                  size: RisegButtonSize.compact,
                  onPressed: _cargando ? null : _buscar,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(child: _cuerpo()),
          ],
        ),
      ),
      actions: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        RisegButton(
          label: 'Asignar',
          onPressed: _marcado == null
              ? null
              : () => Navigator.of(context).pop(_marcado),
        ),
      ],
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    if (_fallo case final f?) {
      return RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron cargar los empleados',
        message: f.message,
        primaryAction: RisegButton(
          label: 'Intentar de nuevo',
          onPressed: _buscar,
        ),
      );
    }

    final empleados = _empleados ?? const <EmpleadoElegible>[];

    if (empleados.isEmpty) {
      // SE DISTINGUE «NO HAY NINGUNO» DE «LA BÚSQUEDA NO ENCONTRÓ», porque son dos
      // problemas distintos y se arreglan distinto.
      return RisegEmptyState(
        icon: Icons.people_outline,
        title: _buscador.text.trim().isEmpty
            ? 'No hay empleados activos'
            : 'Nadie coincide con esa búsqueda',
        message: _buscador.text.trim().isEmpty
            ? 'Sólo un empleado activo puede responder por un servicio, y «activo» '
                  'se deriva de un periodo laboral abierto.'
            : 'Prueba con otra parte del nombre o con el número de empleado.',
      );
    }

    // EL MISMO PATRÓN QUE LA OTRA LISTA: la fila marca y «Asignar» decide.
    return ListView.builder(
      itemCount: empleados.length,
      itemBuilder: (_, i) => RisegOpcion(
        titulo: empleados[i].nombreCompleto,
        subtitulo: 'Empleado ${empleados[i].numero}',
        marcada: empleados[i].id == _marcado?.id,
        alPulsar: () => setState(() => _marcado = empleados[i]),
      ),
    );
  }
}

// LA CAJA ÁMBAR SE MUDÓ a `caja_de_aviso.dart` ([D-104]): la usan esta ficha y la
// tarjeta de la línea, y dos copias se habrían separado el día que una cambiara.

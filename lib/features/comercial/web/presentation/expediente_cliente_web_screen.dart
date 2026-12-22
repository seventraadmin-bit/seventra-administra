import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

// LAS CAPACIDADES VIENEN DEL SHELL, no del catálogo de permisos: esta feature no puede
// importar `PermisoCompany` —hay un guardia que lo impide— y no le hace falta.
import '../../../../app/shell/apartados_web.dart' show CapacidadesDeModulo;
import '../../../../core/archivos/elegir_logotipo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/direcciones/campos_de_domicilio.dart';
import '../../../../core/direcciones/direccion.dart';
import '../../../../core/direcciones/seccion_de_domicilio.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/leido.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart';
import '../../../../core/estatus/tono_de_estatus.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../organizacion/web/datos/areas_repositorio_http.dart';
import '../../../organizacion/web/datos/puestos_repositorio_http.dart';
import '../datos/clientes_repositorio_http.dart';
import '../datos/cobro_repositorio_http.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../datos/contratos_repositorio_http.dart';
import '../datos/servicios_repositorio_http.dart';
import '../modelos/cliente.dart';
import '../modelos/contacto.dart';
import '../modelos/entidad_fiscal.dart';
import '../modelos/servicio.dart';
import 'asistente_de_aumento.dart';
import 'aviso_de_terminar_cliente.dart';
import 'cifra_de_documentos.dart';
import 'eliminar_sin_historia.dart';
import 'insignia_temporal.dart';
import 'seccion_de_contactos.dart';
import 'seccion_de_contratos.dart';
import 'seccion_de_entidades_fiscales.dart';
import 'seccion_de_portales.dart';
import 'tabla_del_importe.dart';

/// Dónde pinta la ficha la razón social y el RFC de la **única** entidad fiscal activa.
///
/// Existe porque desde que la sección de entidades fiscales vive en esta misma pantalla,
/// la razón social **sale dos veces**, y una prueba que buscara el texto a secas no podría
/// distinguir «la ficha la muestra» —que es la regla: sólo con una activa— de «la lista la
/// lista», que es siempre.
const claveDeLaEntidadDeLaFicha = Key('ficha_entidad_fiscal_unica');

/// Dónde pinta la ficha **cuántas personas trabajan hoy** en los servicios del cliente.
///
/// Hace falta por la misma razón que la de arriba: la lista de servicios de esta misma
/// pantalla dice «N personas» por fila, así que buscar un número a secas no distinguiría el
/// indicador del cliente de la cifra de uno de sus servicios — y la regla que hay que poder
/// comprobar es que el del cliente **es la suma** de los de sus servicios.
const claveDelPersonalDelCliente = Key('ficha_personal_asignado');

/// **Cuanto hay de un cliente, en un solo sitio**: su ficha, sus indicadores, sus datos
/// generales y su domicilio de referencia.
///
/// ## Consultar y editar son DOS DIRECCIONES
///
/// `/comercial/clientes/<id>` y `/comercial/clientes/<id>/editar`, igual que la pestaña
/// de Empresa y por la misma razón: **consultar no es cambiar**. Así «atrás» devuelve de
/// la edición a la consulta, el enlace de un cliente se puede pegar sin abrir un
/// formulario, y el `onExit` de la ruta de edición es el que pregunta por el trabajo sin
/// guardar (D-56).
///
/// ## Guardar son hasta DOS peticiones, y el servidor no las junta
///
/// El cliente va por `PATCH /clients/{id}` **con motivo**, y el domicilio por
/// `PUT /clients/{id}/address` **sin él**: son dos rutas y no hay una que escriba las
/// dos cosas en una transacción, al contrario que el expediente de una sucursal. De eso
/// salen tres reglas que esta pantalla implementa y conviene no reinterpretar:
///
///  1. **sólo viaja lo que cambió.** El servidor rechaza un `PATCH` que no cambia nada
///     —«No hay nada que modificar»— así que mandar el cuerpo completo haría que pulsar
///     «Guardar» sin tocar nada respondiera un 400;
///  2. **si una de las dos falla, la otra ya ocurrió**, y se dice qué quedó guardado. No
///     se intenta deshacer: deshacer una corrección es otra corrección, con su motivo y
///     su rastro en la auditoría;
///  3. **el domicilio se CORRIGE y no se borra, y es una decisión del dueño** (D-59), no
///     una limitación que haya que arreglar: no hay caso de negocio para dejar a un
///     cliente sin domicilio una vez capturado. El escritorio permitía vaciarlo —y
///     vaciarlo lo archivaba—. El servidor ya lo imponía: no hay `DELETE` y su `PUT`
///     exige los seis obligatorios. **Capturarlo sigue siendo opcional**; lo que no se
///     puede es quitarlo después, y la letra chica lo dice en lugar de dejar que se
///     descubra con un «Falta la calle.».
///
/// <b>Importa `design_system_web.dart`, NUNCA el barrel completo.</b> El completo
/// exporta un componente que lee del disco con `dart:io` y rompería la build web.
class ExpedienteClienteWebScreen extends StatefulWidget {
  const ExpedienteClienteWebScreen({
    required this.repositorio,
    required this.contratos,
    required this.empresaId,
    required this.clienteId,
    required this.capacidades,
    required this.guardia,
    required this.editando,
    this.puedeVerPortales = false,
    this.puedeAdministrarPortales = false,
    this.puedeRevelarContrasenas = false,
    required this.alIrADentro,
    required this.alVolver,
    required this.alConocerElNombre,
    this.elegirUnLogotipo = elegirLogotipo,
    this.alAbrirServicio,
    this.alVerSusServicios,
    this.hoy = DiaDeNegocio.hoy,
    this.repositorioDeServicios,
    this.repositorioDeCondiciones,
    this.repositorioDePuestos,
    this.repositorioDeAreas,
    this.puedeTocarPrecios = false,
    this.repositorioDeCobro,
    this.puedeCapturarCobro = false,
    this.abrirEn,
    this.alMoverLosContratos,
    this.cuantosDocumentosFaltan,
    this.alVerDocumentos,
    this.susCuentas,
    this.esMaestro = false,
    super.key,
  });

  /// D-112 · **Sólo el Maestro ve «Eliminar».** Sale del contexto que confirmó el
  /// servidor, igual que el de una sucursal; el servidor contesta 403 a cualquier otro.
  final bool esMaestro;

  /// D-95 · Nulo si no puede consultar Finanzas.
  final CuentasDeUnCliente? susCuentas;

  /// D-94 · Cuántas facturas y recibos suyos faltan por sacar, y abrirlos en la agenda.
  /// Llegan hechos desde el portón: esta ficha no conoce Finanzas.
  final Future<int?> Function()? cuantosDocumentosFaltan;
  final VoidCallback? alVerDocumentos;

  /// El `?pestana=` de la dirección, si no se llega a General: `contratos`, desde la campana o
  /// «Contratos por atender»; `razones-sociales`, desde una factura a la que le faltan datos.
  final String? abrirEn;

  /// Cualquier cambio a sus contratos, **para que la campana vuelva a preguntar**: renovar o
  /// terminar pasa sin salir de esta pantalla, así que nadie más se enteraría.
  final VoidCallback? alMoverLosContratos;

  /// Para el **paso 3 del contrato nuevo**: una línea de personal lleva su puesto, y se puede
  /// crear uno ahí mismo —para eso las áreas—. Nulos en las pruebas que no lo miden.
  final PuestosRepositorioHttp? repositorioDePuestos;
  final AreasRepositorioHttp? repositorioDeAreas;

  /// Para leer **los servicios de este cliente**. Nulo en las pruebas que no los miden.
  ///
  /// ⚠️ **ES EL REPOSITORIO DE SERVICIOS Y NO EL DE CLIENTES**, aunque la pantalla sea de
  /// un cliente: la ruta es `GET /services?clientId=…`, del módulo de Servicios, y
  /// meterla en el repositorio de Clientes mezclaría dos contratos en una clase.
  final ServiciosRepositorioHttp? repositorioDeServicios;

  /// Para **renovar el contrato** desde la pestaña Contratos: hay que leer el precio de cada
  /// línea de cada servicio que cubre. **Nulo en las pruebas que no lo miden**, y entonces
  /// «Renovar» no se ofrece.
  final CondicionesRepositorioHttp? repositorioDeCondiciones;

  /// **`clients_services.pricing.manage`**, su propia bandera por lo mismo que los tres de
  /// portales: es un permiso distinto de `manage` desde la migración 0062, y plegarlo dentro
  /// de [capacidades] ofrecería «Renovar» a quien no puede tocar precios.
  final bool puedeTocarPrecios;

  /// Para decir **cómo se cobra** un servicio nuevo dentro de su contrato (Cobranza F1).
  final CobroRepositorioHttp? repositorioDeCobro;
  final bool puedeCapturarCobro;

  /// Abrir uno de sus servicios. Nulo cuando quien monta no sabe navegar ahí.
  final void Function(String servicioId)? alAbrirServicio;

  /// Ver **todos** sus servicios, en Servicios y ya filtrados por él.
  final VoidCallback? alVerSusServicios;

  /// Qué día es hoy, para la insignia «Termina el…» de sus servicios. Entra por el
  /// constructor por lo mismo que en las otras dos pantallas: con el reloj leído adentro,
  /// una prueba se rompe sola al pasar los días.
  final DiaDeNegocio Function() hoy;

  final ClientesRepositorioHttp repositorio;

  /// Para la pestaña **Contratos**.
  ///
  /// ⚠️ **Es REQUERIDO y no nulable, al contrario que [repositorioDeServicios]**, y la
  /// diferencia es a propósito: una pestaña que existe siempre no puede depender de que
  /// quien monta la pantalla se acuerde de cablearla. Nulable, un olvido en el portón se
  /// vería como una pestaña en blanco y no como un error; requerido, **no compila**.
  final ContratosRepositorioHttp contratos;

  final String empresaId;

  /// **El id de la URL**, y de la URL sale sólo esto: dónde estás. Lo que se puede hacer
  /// sigue saliendo del contexto que confirmó el servidor.
  final String clienteId;

  final CapacidadesDeModulo capacidades;

  /// **Los tres de portales, cada uno su propia bandera** (C4).
  ///
  /// 🔑 **No caben en [capacidades], y no es una preferencia:** los tres son códigos
  /// **protegidos e independientes** del `clients_services.manage` que gobierna el resto del
  /// módulo. Plegarlos ahí ofrecería una sección y unos botones que el servidor contesta con
  /// 403, que es exactamente lo que `CapacidadesDeModulo` existe para evitar. Es la misma
  /// forma con la que llegan los precios desde C3.
  ///
  /// **Por omisión las tres en `false`**, que es la línea base con la que se prueban las
  /// pantallas: una prueba que no las pasa mide una persona que no puede ver portales.
  final bool puedeVerPortales;

  /// Alta, corrección, archivar, y **fijar o borrar** la contraseña.
  final bool puedeAdministrarPortales;

  /// **Mostrar y Copiar.** Independiente del anterior: escribir una contraseña no da
  /// derecho a verla.
  final bool puedeRevelarContrasenas;

  /// D-56 · dónde se registra que hay trabajo sin guardar. **Esta pantalla SÍ lo usa**:
  /// es un formulario con «Guardar».
  final GuardiaDeSalida guardia;

  /// Si la dirección dice que se está editando. **No es estado de la pantalla** (D-39).
  final bool editando;

  /// Pide cambiar de modo. `null` vuelve a la consulta, `'editar'` abre la edición.
  ///
  /// **La pantalla pide, no navega:** quien conoce la ruta del apartado es el portón.
  final void Function(String? aDonde) alIrADentro;

  /// Vuelve al listado.
  final VoidCallback alVolver;

  /// Publica cómo se llama el cliente, **para el rastro**.
  ///
  /// Sale de la fila cargada y **nunca de la URL**: en la URL quedaría viejo en cuanto
  /// alguien renombrara al cliente. Es la misma regla que el expediente de una sucursal.
  final void Function(String id, String nombre) alConocerElNombre;

  /// Cómo se elige un logotipo. Por omisión, el selector de verdad; se recibe para que
  /// las pruebas puedan ejercitar lo que pasa **después** de elegir.
  final SelectorDeLogotipo elegirUnLogotipo;

  @override
  State<ExpedienteClienteWebScreen> createState() =>
      _ExpedienteClienteWebScreenState();
}

class _ExpedienteClienteWebScreenState extends State<ExpedienteClienteWebScreen>
    with DeclaraSuTrabajoSinGuardar<ExpedienteClienteWebScreen> {
  @override
  GuardiaDeSalida get guardia => widget.guardia;

  /// Lo que el servidor devolvió la última vez que esta pantalla y él coincidieron.
  /// **Es la base de la comparación de cambios**, no una copia de cortesía.
  Cliente? _cliente;
  IndicadoresDeCliente? _indicadores;
  Direccion? _domicilioCargado;
  List<EntidadFiscal> _entidades = const [];
  Uint8List? _logotipo;
  int? _documentosPendientes;

  /// «$33,930.00». Nulo mientras no se sepa.
  String? _debe;

  Failure? _fallo;
  bool _cargando = true;
  bool _guardando = false;

  /// D-112 · mientras se pregunta si se puede eliminar, o se elimina. **Apaga el botón y
  /// no lo pone a girar**: la mayor parte de ese rato es un diálogo esperando a la persona.
  bool _eliminando = false;

  final _nombre = TextEditingController();
  final _observaciones = TextEditingController();
  final _domicilio = CamposDeDomicilio();

  /// Los tres de **sólo lectura**.
  ///
  /// ⚠️ **SON CAMPOS DEL ESTADO Y NO SE CREAN EN EL `build`**, que es lo que tenía
  /// escrito y es un error de los que no fallan: un `TextEditingController` nuevo en cada
  /// repintado se queda sin liberar, y en esta pantalla hay un repintado por tecla. El
  /// proyecto ya pagó una vez por un controller sin liberar.
  final _folio = TextEditingController();
  final _creado = TextEditingController();
  final _actualizado = TextEditingController();

  /// D-58 · el inicio de la relación, **como fecha y no como texto**.
  ///
  /// `DateTime` y no `DiaDeNegocio` porque es lo que pide el campo del sistema de diseño.
  /// Al mandarlo se convierte con `DiaDeNegocio.deFechaLocal`, **nunca con
  /// `DiaDeNegocio.de`**: lo que la persona eligió es un día del calendario, y aplicarle
  /// el desplazamiento de zona lo correría un día.
  DateTime? _inicioElegido;

  /// Lo que falta por capturar, **por clave del servidor**, para señalarlo en su cuadro.
  ///
  /// Era un `String? _errorDeNombre`, y con eso los seis campos obligatorios del
  /// domicilio no se podían marcar: se descubrían de uno en uno en el aviso del servidor,
  /// que contesta **el primero que falta y para**.
  Map<String, String> _faltantes = const {};

  /// Cuántos servicios se enseñan dentro del expediente del cliente.
  ///
  /// Cinco, y se piden **seis**: así se sabe si hay más sin contar. El listado pagina por
  /// cursor y **no devuelve totales** a propósito (D-67), así que «cuántos son» costaría
  /// traerlos todos.
  static const _cuantosServiciosSeEnsenan = 5;

  /// Cuántos servicios se enumeran **en el aviso de terminar** (D-88).
  ///
  /// ⚠️ **ACOTA LAS PETICIONES, no sólo el alto del diálogo:** el importe de cada servicio
  /// sale de su propio indicador, así que este número es cuántas peticiones se hacen. Diez
  /// cabe en el diálogo y basta para que la decisión sea informada; lo que no quepa se dice
  /// con **«y N más»**, porque una lista acotada que no lo diga se lee como completa.
  static const _cuantosServiciosEnElAviso = 10;

  /// **La única consecuencia de dejar a un cliente fuera de «Activo».**
  ///
  /// Vive aquí y no dentro del `switch` porque **sale por los dos caminos** —con aviso de
  /// D-88 y sin él—, y dos copias del mismo párrafo acaban diciéndolo distinto.
  static const _noAdmiteServiciosNuevos =
      'Mientras el cliente no esté activo no se le pueden crear servicios nuevos. '
      'Los que ya tiene se siguen pudiendo editar.';

  /// Los servicios de este cliente. **Nulo es «todavía no llegaron»** y vacío «no tiene».
  /// **TRES ESTADOS Y UN NULO MÁS** ([D-103]): el nulo de fuera es «todavía no llegaron»
  /// —la tarjeta gira—, y dentro, `Leido` distingue «no se pudieron leer» de «no tiene
  /// ninguno». Antes un fallo caía a `const []` y la tarjeta afirmaba «**este cliente
  /// todavía no tiene servicios**», que es la misma frase falsa de los Vínculos.
  Leido<ServicioEnLista>? _servicios;

  /// Los contactos, **sólo para la lista de correos de cobranza**. Quien los administra es
  /// la pestaña de Contactos, con su propia carga.
  ///
  /// **Nulo es «no se pudieron leer»** y vacío «no tiene ninguno», y la tarjeta los dice
  /// distinto.
  List<ContactoDeCliente>? _contactos;

  /// La pestaña abierta: **General · Domicilio · Contactos · Razones sociales**.
  ///
  /// Se mueve sola cuando un error cae en otra: ver [_pestanaDeLosErrores].
  late int _pestana = _pestanas[widget.abrirEn] ?? 0;

  static const _pestanas = {'razones-sociales': 3, 'contratos': 4};

  /// Los nodos de foco, en el orden de la pantalla.
  final _focos = RisegFocosDeFormulario(const [
    'name',
    'startedOn',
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
    // D-56 · el registro en el guardia lo pone el mixin, en el `super.initState()`.
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [_nombre, _observaciones, _folio, _creado, _actualizado]) {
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
  void didUpdateWidget(ExpedienteClienteWebScreen anterior) {
    super.didUpdateWidget(anterior);

    // ⚠️ **CAMBIAR DE CLIENTE SIN DESMONTAR LA PANTALLA PASA DE VERDAD**: las dos
    // direcciones son la misma ruta con otro `<id>`, así que go_router reutiliza este
    // `State`. Sin esto, el expediente seguiría enseñando el cliente anterior con la URL
    // del nuevo. Es el mismo caso que el expediente de una sucursal resolvió en D-39.
    if (anterior.clienteId != widget.clienteId) _cargar();

    // Y LLEGAR DESDE LA CAMPANA ESTANDO YA EN UN CLIENTE, por lo mismo: el `State` se
    // reutiliza y `initState` no vuelve a correr.
    if (_pestanas[widget.abrirEn] case final pestana?
        when anterior.abrirEn != widget.abrirEn || anterior.clienteId != widget.clienteId) {
      _pestana = pestana;
    }

    // SALIR DE LA EDICIÓN SIN GUARDAR DEVUELVE LO CARGADO. La pregunta la hizo ya el
    // `onExit` de la ruta; si llegó aquí, es que se eligió salir.
    if (anterior.editando && !widget.editando) _volcar();
  }

  // =========================================================================
  // Cargar
  // =========================================================================

  /// Las cinco lecturas de la ficha, **en paralelo**.
  ///
  /// Son cinco rutas porque el servidor las separó a propósito —los indicadores tienen
  /// la suya «para que quien sólo quiere los datos del cliente no pague dos consultas
  /// más»—, y aquí la ficha necesita las cinco. En serie serían cinco viajes seguidos.
  ///
  /// ⚠️ **SÓLO EL CLIENTE PUEDE IMPEDIR PINTAR.** Si fallan los indicadores, las
  /// entidades o el logotipo, la ficha sale con lo que hay y lo que falta se dice en su
  /// sitio: un cliente que no se puede consultar porque su logotipo no bajó sería una
  /// pantalla inútil por un adorno.
  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final id = widget.clienteId;

    final (cliente, indicadores, domicilio, entidades, logotipo, contactos) =
        await (
          widget.repositorio.ver(empresaId: widget.empresaId, clienteId: id),
          widget.repositorio.verIndicadores(
            empresaId: widget.empresaId,
            clienteId: id,
          ),
          widget.repositorio.verDomicilio(
            empresaId: widget.empresaId,
            clienteId: id,
          ),
          widget.repositorio.listarEntidadesFiscales(
            empresaId: widget.empresaId,
            clienteId: id,
          ),
          widget.repositorio.leerLogotipo(
            empresaId: widget.empresaId,
            clienteId: id,
          ),
          // LA SEXTA, Y ES PARA LOS CORREOS DE COBRANZA: la lista de sólo lectura que
          // dice a qué direcciones se le puede mandar la factura a este cliente.
          //
          // ⚠️ **ES EL MISMO DATO QUE LA PESTAÑA DE CONTACTOS, leído dos veces y a
          // propósito.** Esa pestaña lo administra y lo pide cuando se abre; esta tarjeta
          // lo resume en la primera. Compartir una copia obligaría a que la pestaña
          // avisara a la ficha de cada alta y cada baja, y una lista que se queda vieja
          // en la pantalla de cobranza es peor que una consulta más.
          widget.repositorio.listarContactos(
            empresaId: widget.empresaId,
            clienteId: id,
          ),
        ).wait;

    // LOS SERVICIOS VAN APARTE porque su repositorio es OPCIONAL: quien monta esta
    // pantalla sin él —una prueba que mide otra cosa— no tiene por qué fabricarlo.
    // Y no bloquean la ficha: llegan cuando llegan, y mientras tanto su tarjeta espera.
    unawaited(_cargarSusServicios(id));
    unawaited(_contarSusDocumentos(id));
    unawaited(_leerCuantoDebe(id));

    // LA RESPUESTA DE OTRO CLIENTE SE DESCARTA: entre que se pidió y que llegó, la
    // dirección puede haber cambiado a otro id.
    if (!mounted || widget.clienteId != id) return;

    cliente.when(
      failure: (f) => setState(() {
        _fallo = f;
        _cargando = false;
      }),
      ok: (c) {
        setState(() {
          _cliente = c;
          _indicadores = indicadores.when(ok: (i) => i, failure: (_) => null);
          _domicilioCargado = domicilio.when(
            ok: (d) => d,
            failure: (_) => null,
          );
          _entidades = entidades.when(ok: (e) => e, failure: (_) => const []);
          _logotipo = logotipo.when(ok: (b) => b, failure: (_) => null);
          // ⚠️ **NULO SI NO SE PUDIERON LEER, NUNCA UNA LISTA VACÍA.** Una lista vacía
          // afirmaría «este cliente no tiene ningún correo registrado», y en la pantalla
          // de cobranza esa frase hace que alguien capture un correo que ya existe. Las
          // entidades sí caen a vacío porque su tarjeta lo dice de otra manera.
          _contactos = contactos.when(ok: (c) => c, failure: (_) => null);
          _cargando = false;
          _volcar();
        });

        // EL RASTRO SE ENTERA DEL NOMBRE, de la fila cargada y nunca de la URL.
        widget.alConocerElNombre(c.id, '${c.codigo} ${c.nombreComercial}');
      },
    );
  }

  Future<void> _contarSusDocumentos(String id) async {
    final cuantos = await widget.cuantosDocumentosFaltan?.call();

    if (!mounted || widget.clienteId != id) return;

    setState(() => _documentosPendientes = cuantos);
  }

  Future<void> _leerCuantoDebe(String id) async {
    final debe = await widget.susCuentas?.cuantoDebe();

    if (!mounted || widget.clienteId != id) return;

    setState(() => _debe = debe);
  }

  /// Pone lo cargado en el formulario. **Un solo sitio**, para que cargar, guardar y
  /// cancelar no puedan discrepar.
  void _volcar() {
    final c = _cliente;

    // UN VOLCADO ESTRENA FORMULARIO: lo que se vuelque es «lo cargado», así que lo que
    // hubiera guardado antes deja de ser relevante.
    _yaSeGuardo = false;

    _nombre.text = c?.nombreComercial ?? '';
    _observaciones.text = c?.observaciones ?? '';
    _domicilio.volcar(_domicilioCargado);

    _folio.text = c?.codigo ?? '';

    // D-58 · EL SELECTOR SE CARGA CON LO QUE HAY, y nulo es nulo: el campo dice «Elegir
    // fecha» en vez de un texto inventado. No puede pasar con un servidor sano —la
    // exige al crear—, pero un valor fabricado aquí sería peor que un hueco.
    _inicioElegido = c?.inicioDeLaRelacion?.comoFechaLocal;

    _creado.text = c == null ? '' : fechaYHora(c.creadoEn);
    _actualizado.text = c == null ? '' : fechaYHora(c.actualizadoEn);

    _faltantes = const {};
  }

  // =========================================================================
  // D-56 · qué se perdería
  // =========================================================================

  /// **Sólo en edición hay algo que perder**: en consulta los campos no se pueden tocar,
  /// así que una diferencia sólo podría venir de un volcado a medias — y preguntar por
  /// eso sería preguntar por nada.
  /// Si lo de este formulario **ya se guardó**.
  ///
  /// 🚫 **ES LA FALLA DEL 12 DE NOVIEMBRE DE 2026, Y LA PAGÓ EL DUEÑO EN PANTALLA:**
  /// guardaba, leía «Se guardó el expediente del cliente», la pantalla **se quedaba en
  /// `/editar`** y al salir le preguntaban si quería tirar lo que acababa de guardar.
  ///
  /// La causa: guardar navega, navegar pasa por el `onExit` de la ruta, y el `onExit`
  /// pregunta comparando el formulario **contra la respuesta del servidor**. Basta que
  /// una sola comparación no coincida —un texto que el servidor recorta, una fecha que
  /// vuelve con otra forma, un campo que su respuesta no trae— para que la pantalla crea
  /// que hay trabajo sin guardar **justo después de guardarlo**, y entonces la pregunta
  /// bloquea la navegación: se queda en la edición.
  ///
  /// ⚠️ **NO SE ARREGLA AFINANDO LAS COMPARACIONES**, y ésa es la lección: cada una que
  /// se afine deja la siguiente. Lo que se guardó **no es trabajo sin guardar**, lo diga
  /// la respuesta como lo diga. Es el mismo candado que el alta ya tenía.
  ///
  /// Se apaga al volcar —un volcado estrena formulario— así que volver a editar vuelve a
  /// preguntar lo que debe.
  bool _yaSeGuardo = false;

  @override
  bool get hayCambiosSinGuardar {
    if (!widget.editando) return false;
    if (_yaSeGuardo) return false;

    final c = _cliente;
    if (c == null) return false;

    if (_nombre.text.trim() != c.nombreComercial) return true;
    if (_observacionesEscritas != c.observaciones) return true;
    if (_cambioElInicio(c)) return true;

    return !_domicilio.igualA(_domicilioCargado);
  }

  /// D-58 · ¿se movió el inicio de la relación?
  ///
  /// **Se compara por DÍA DE NEGOCIO y no por `DateTime`**, y no es lo mismo: dos
  /// `DateTime` del mismo día con distinta hora son distintos, y el selector devuelve la
  /// medianoche local. Comparar los `DateTime` haría que abrir la edición y no tocar nada
  /// contara como un cambio en cuanto la hora cargada no fuera exactamente 00:00.
  bool _cambioElInicio(Cliente c) {
    final elegido = _inicioElegido;

    if (elegido == null) return c.inicioDeLaRelacion != null;

    return DiaDeNegocio.deFechaLocal(elegido) != c.inicioDeLaRelacion;
  }

  /// Lo escrito en observaciones, **con el vacío como ausencia**: unas observaciones de
  /// cero caracteres no son unas observaciones, y el servidor guarda nulo.
  String? get _observacionesEscritas {
    final texto = _observaciones.text.trim();

    return texto.isEmpty ? null : texto;
  }

  /// **El nombre GUARDADO y no el del campo**: a quien está renombrando, la pregunta le
  /// hablaría de algo que todavía no existe con ese nombre.
  ///
  /// **Y NOMBRA LO QUE SE DESCARTA, no «el expediente».** El expediente tiene partes que
  /// **ya están guardadas** —los contactos y las razones sociales se escriben al momento,
  /// cada uno por su ruta— y decir «el expediente» hacía pensar que también se perdían.
  /// No hay ninguna transacción que abarque la pantalla: lo que «Cancelar» descarta son
  /// los datos del cliente y su domicilio de referencia, que es exactamente lo que
  /// compara [hayCambiosSinGuardar].
  @override
  String get queSePierde {
    final nombre = _cliente?.nombreComercial ?? '';
    final cliente = 'los datos del cliente $nombre'.trimRight();

    return '$cliente: sus contactos y razones sociales ya están guardados';
  }

  // =========================================================================
  // Pintar
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : _cuerpo(),
      ),
    );
  }

  Widget _cuerpo() {
    if (_fallo case final f?) {
      return RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo cargar el cliente',
        message: f.message,
        primaryAction: RisegButton(
          label: 'Intentar de nuevo',
          onPressed: _cargar,
        ),
        secondaryAction: RisegButton(
          label: 'Volver a Clientes',
          variant: RisegButtonVariant.secondary,
          onPressed: widget.alVolver,
        ),
      );
    }

    final cliente = _cliente;
    if (cliente == null) return const SizedBox.shrink();

    // ===================================================================
    // ESTILO B · PESTAÑAS, elegido por el dueño el 11 de noviembre de 2026
    // ===================================================================
    //
    // Cabecera y pestañas fijas, y sólo rueda el contenido. Esta ficha era **el caso más
    // claro de «página larga sin jerarquía»**: ocho secciones apiladas —ficha,
    // indicadores, generales, domicilio, contactos, entidades fiscales y dos avisos de lo
    // que llega después—, así que para llegar a las razones sociales había que pasar por
    // todo lo demás.
    //
    // **«Guardar» vive en la cabecera**: con pestañas, un botón al pie sólo existiría en
    // la pestaña abierta.
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Volver(onPressed: widget.alVolver),
          const SizedBox(height: AppSpacing.sm),
          _cabecera(cliente),
          const SizedBox(height: AppSpacing.md),
          RisegTabs(
            tabs: const [
              RisegTabItem(label: 'General'),
              RisegTabItem(label: 'Domicilio'),
              RisegTabItem(label: 'Contactos'),
              RisegTabItem(label: 'Razones sociales'),
              // W1 · EL CONTRATO SE CREA DESDE EL CLIENTE (dueño, 2-dic-2026), así que su
              // sitio es una pestaña del expediente y no de Comercial: un contrato siempre
              // es de alguien.
              RisegTabItem(label: 'Contratos'),
            ],
            selectedIndex: _pestana,
            onChanged: (i) => setState(() => _pestana = i),
          ),
          const SizedBox(height: AppSpacing.md),
          if (widget.editando) ...[
            // **EL ALCANCE, DICHO DONDE SE VE EN TODA PESTAÑA.** «Guardar» no guarda el
            // expediente entero: los contactos y las razones sociales ya se escribieron
            // solos, cada uno por su ruta. Sin esta línea, el botón promete un acto que
            // abarca la pantalla y no existe ninguna transacción así.
            //
            // Antes vivía junto a los botones del pie; con el estilo B los botones están
            // en la cabecera, y esto va bajo las pestañas para que se lea en las cuatro.
            Text(
              // UNA LÍNEA (12-nov-2026): lo que «Guardar» abarca se dice nombrando las
              // dos pestañas que espera, no enumerando las que no.
              '«Guardar» aplica a General y Domicilio.',
              style: AppTypography.caption.copyWith(
                color: context.colors.textMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Expanded(
            child: SingleChildScrollView(
              child: switch (_pestana) {
                0 => _pestanaGeneral(cliente),
                1 => _pestanaDomicilio(),
                2 => SeccionDeContactos(
                  repositorio: widget.repositorio,
                  empresaId: widget.empresaId,
                  clienteId: widget.clienteId,
                  puedeAdministrar: widget.capacidades.puedeModificar,
                  guardia: widget.guardia,
                ),
                3 => SeccionDeEntidadesFiscales(
                  repositorio: widget.repositorio,
                  empresaId: widget.empresaId,
                  clienteId: widget.clienteId,
                  puedeAdministrar: widget.capacidades.puedeModificar,
                  guardia: widget.guardia,
                  // LA CABECERA SE ENTERA, y hace falta: la razón social y el RFC de
                  // arriba sólo se muestran con **una** entidad activa, así que añadir,
                  // archivar o reactivar una puede hacerlos aparecer o desaparecer.
                  alCambiar: _recargarLasEntidades,
                ),

                4 => SeccionDeContratos(
                  repositorio: widget.contratos,
                  servicios: widget.repositorioDeServicios,
                  condiciones: widget.repositorioDeCondiciones,
                  puestos: widget.repositorioDePuestos,
                  areas: widget.repositorioDeAreas,
                  clientes: widget.repositorio,
                  cobro: widget.repositorioDeCobro,
                  puedeCapturarCobro: widget.puedeCapturarCobro,
                  empresaId: widget.empresaId,
                  clienteId: widget.clienteId,
                  hoy: widget.hoy(),
                  guardia: widget.guardia,
                  puedeAdministrar: widget.capacidades.puedeModificar,
                  puedeTocarPrecios: widget.puedeTocarPrecios,
                  // 🔑 **H14 · LA CABECERA SE ENTERA.** Renovar escribe condiciones, así
                  // que mueve el «Importe mensual contratado» de arriba — y hasta el
                  // 11-dic-2026 esa cifra se quedaba con la de antes **hasta que alguien
                  // recargaba con F5**. La costura era exactamente ésta: razones sociales
                  // ya avisaba y contratos no.
                  alCambiar: () {
                    widget.alMoverLosContratos?.call();
                    return _recargarLosIndicadores();
                  },
                ),

                // 🚫 EL COMODÍN SE FUE, Y ESO ES EL ARREGLO. Hasta W1 la última pestaña
                // era `_ =>`, así que añadir «Contratos» habría enseñado «Razones
                // sociales» dentro de ella **en silencio**: el índice nuevo caía en la
                // rama genérica y nada fallaba. Ahora cada pestaña dice su número y un
                // índice que no existe revienta donde se puede arreglar.
                _ => throw StateError('Pestaña desconocida del expediente: $_pestana.'),
              },
            ),
          ),
        ],
      ),
    );
  }

  /// La cabecera: quién es, cómo está, qué se puede hacer y cuánto.
  Widget _cabecera(Cliente cliente) {
    final e = _unicaEntidadActiva;
    final i = _indicadores;

    return RisegExpedienteHeader(
      titulo: cliente.nombreComercial,
      subtitulo: cliente.codigo,
      // EL MISMO COMPONENTE QUE EL EXPEDIENTE DE UN SERVICIO, y por eso subió al sistema
      // de diseño: «que se vea igual» no se garantiza copiando un widget.
      identidad: RisegLogotipoOIniciales(
        id: cliente.id,
        nombre: cliente.nombreComercial,
        logotipo: _logotipo,
      ),
      insignias: [_InsigniaDeEstatusDeLaFicha(cliente: cliente)],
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
            label: 'Editar logotipo',
            icon: Icons.image_outlined,
            variant: RisegButtonVariant.secondary,
            onPressed: _guardando ? null : _editarLogotipo,
          ),
          RisegButton(
            label: 'Cambiar estatus',
            icon: Icons.swap_horiz,
            variant: RisegButtonVariant.secondary,
            onPressed: _guardando ? null : _cambiarEstatus,
          ),
          RisegButton(
            label: 'Editar',
            icon: Icons.edit_outlined,
            onPressed: _guardando ? null : () => widget.alIrADentro('editar'),
          ),
        ],
        // D-112 · ELIMINAR VA AL FINAL Y EN ROJO, como el de una sucursal: no se pulsa
        // por error, y es de otra categoría que terminar. Sólo el Maestro lo ve.
        if (!widget.editando &&
            widget.esMaestro &&
            widget.capacidades.puedeArchivar)
          RisegButton(
            label: 'Eliminar',
            variant: RisegButtonVariant.danger,
            icon: Icons.delete_outline,
            onPressed: _guardando || _eliminando ? null : _eliminar,
          ),
      ],
      cifras: [
        // LA RAZÓN SOCIAL Y EL RFC SÓLO CON **UNA** ENTIDAD FISCAL ACTIVA: con 0 o 2+
        // sería ambiguo, y es la regla del escritorio. La ficha no elige una, y enseñar
        // «la primera» sería inventar con qué razón social se factura.
        if (e != null)
          RisegCifra(
            'Razón social',
            e.razonSocial,
            // SIN RFC SE DICE, porque es opcional al dar de alta la entidad y
            // **obligatorio para facturar**: un hueco en blanco no avisaría.
            nota: e.rfc ?? 'Sin RFC registrado',
            // LA LLAVE ES PARA LAS PRUEBAS, y hace falta de verdad: la razón social sale
            // aquí y otra vez en la lista de razones sociales, así que una prueba que
            // buscara el texto a secas no podría distinguir «la ficha la muestra» de «la
            // lista la lista».
            clave: claveDeLaEntidadDeLaFicha,
          ),
        // SI NO SE PUDIERON LEER, SE DICE. Un «0 servicios» inventado aquí sería un dato
        // falso con la forma de un dato.
        if (i == null)
          const RisegCifra('Indicadores', 'No se pudieron leer')
        else ...[
          RisegCifra('Servicios activos', '${i.serviciosActivos}'),
          // EL TERCER INDICADOR, Y VA EN MEDIO PORQUE ES DONDE LO TIENE RISEG: servicios
          // activos · personal asignado · importe mensual. El orden de una fila de cifras
          // es parte de lo que se reconoce de un vistazo.
          //
          // 🚫 **NULO NO SE PINTA COMO CERO, se dice.** Un «0» ahí afirmaría que este
          // cliente no tiene a nadie trabajando, que es una afirmación falsa sobre su
          // operación — y la hace creíble el hecho de tener la forma de un dato.
          RisegCifra(
            'Personal asignado',
            i.personalAsignado == null
                ? 'No se puede mostrar'
                : '${i.personalAsignado}',
            nota: i.personalAsignado == null
                ? 'Hace falta el permiso de Personal para contarla.'
                : 'Personas con asignación vigente hoy.',
            clave: claveDelPersonalDelCliente,
          ),
          RisegCifra(
            'Importe contratado',
            // VACÍO NO ES CERO: sin condiciones vigentes no hay importe, y un `$0.00`
            // diría que se contrató algo por cero pesos.
            i.importeMensual.isEmpty
                ? 'Sin condiciones vigentes'
                : i.importeMensual.map((m) => m.enPantalla).join(' · '),
            // LA TABLA CON Y SIN IVA, AL MES Y POR DÍA (dueño, 14-dic-2026). Vacío sigue
            // diciéndose con palabras: una tabla de ceros afirmaría un precio de cero.
            contenido: i.importeMensual.isEmpty
                ? null
                : TablaDelImporte(montos: i.importeMensual),
            // Contra un servidor anterior, sin desglose, sigue la nota de antes: hablar
            // del día sin enseñarlo confundiría.
            nota: i.importeMensual.isNotEmpty &&
                    i.importeMensual.every((m) => m.tieneDesglose)
                ? 'De los servicios no terminados, con los precios vigentes hoy. '
                      'El día es el mes entre 30.'
                : 'Sin IVA, de los servicios no terminados.',
            // C7-3 · SÓLO SI HAY PRECIOS QUE AUMENTAR Y CON QUÉ PERMISO HACERLO. Editando la
            // ficha no se ofrece: son dos trabajos sin guardar a la vez.
            accion: i.importeMensual.isEmpty ||
                    !widget.puedeTocarPrecios ||
                    widget.repositorioDeCondiciones == null ||
                    widget.editando
                ? null
                : RisegButton(
                    label: 'Aumentar precios',
                    icon: Icons.trending_up,
                    variant: RisegButtonVariant.secondary,
                    size: RisegButtonSize.compact,
                    onPressed: _guardando ? null : () => _aumentarPrecios(cliente),
                  ),
          ),
          // LA SEGUNDA CIFRA SÓLO APARECE SI HAY ALGO POR CERRAR: un «Por cerrar: $0.00»
          // permanente diría que siempre se está dando algo de baja.
          if (i.porCerrarEnPantalla case final porCerrar?)
            RisegCifra(
              'Por cerrar',
              porCerrar,
              nota: 'Líneas dadas de baja que todavía cobran hasta esa fecha.',
            ),
        ],
        ...cifraDeDocumentos(
          _documentosPendientes,
          widget.editando ? null : widget.alVerDocumentos,
        ),
        if (widget.susCuentas case final suyas?)
          cifraDeSusCuentas(suyas, debe: _debe, editando: widget.editando),
      ],
    );
  }

  /// En qué pestaña cae el primer error, para abrirla antes de pintarlo.
  int _pestanaDeLosErrores(Map<String, String> faltantes) =>
      faltantes.keys.any((k) => k.startsWith('address.')) ? 1 : 0;

  /// **General:** lo que se corrige, lo que sólo se lee, y lo que llega después.
  Widget _pestanaGeneral(Cliente cliente) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _datosGenerales(cliente),
      const SizedBox(height: AppSpacing.md),
      _loQueNoSeEdita(),
      const SizedBox(height: AppSpacing.md),
      // ⚠️ **SIN REPOSITORIO NO HAY TARJETA, y no es un detalle de pruebas:** una tarjeta
      // que no puede cargar nada se quedaría con el indicador puesto **para siempre**, y
      // un indicador que no se apaga parece lentitud y no ausencia. Es la misma lección
      // de D-74, aplicada antes de que la pague nadie.
      if (widget.repositorioDeServicios != null) ...[
        _serviciosDelCliente(),
        const SizedBox(height: AppSpacing.md),
      ],
      _correosDeCobranza(),
      const SizedBox(height: AppSpacing.md),
      // ✅ **AQUÍ DECÍA «PORTALES · PRÓXIMAMENTE», Y YA NO** (C4). La tarjeta de espera
      // existió porque la sección no podía prometer nada más; ahora existe de verdad.
      //
      // 🔑 **Y SE ENSEÑA SÓLO CON SU PERMISO, que es PROTEGIDO**: un portal es la
      // credencial de otro, así que `clients_services.read` no lo abre y el Maestro no lo
      // hereda por su rol. Sin el permiso **no hay tarjeta** —ni apagada ni con un aviso—,
      // porque quien no puede ver portales no tiene por qué saber que este cliente tiene.
      if (widget.puedeVerPortales)
        SeccionDePortales(
          repositorio: widget.repositorio,
          empresaId: widget.empresaId,
          clienteId: widget.clienteId,
          // ⚠️ **NO ES `capacidades.puedeModificar`.** Administrar portales es su propio
          // código protegido, y plegarlo dentro del `manage` general ofrecería botones que
          // el servidor contesta con 403 — que es exactamente lo que `CapacidadesDeModulo`
          // existe para evitar. Llega como bandera propia, igual que los precios.
          puedeAdministrar: widget.puedeAdministrarPortales,
          puedeRevelar: widget.puedeRevelarContrasenas,
          guardia: widget.guardia,
        ),
    ],
  );

  /// **A qué correos se le puede facturar a este cliente**, de sólo lectura.
  ///
  /// ## Por qué de sólo lectura, y por qué aquí
  ///
  /// Porque **no es un dato nuevo**: son los contactos que tienen correo, y se dan de alta
  /// y se corrigen en la pestaña de Contactos. Poder editarlos también desde aquí
  /// duplicaría esa administración en dos sitios, y dos sitios que escriben la misma lista
  /// acaban discrepando.
  ///
  /// Y va **junto a los portales** porque es la misma pregunta —«con qué se le cobra a este
  /// cliente»—, que es exactamente cómo están agrupados en RISEG.
  ///
  /// ⚠️ **TRES ESTADOS Y TRES FRASES DISTINTAS**: no se pudieron leer · no tiene ninguno ·
  /// aquí están. La primera y la segunda se parecen y significan lo contrario: con «no
  /// tiene ninguno» alguien captura un correo, y si en realidad no se pudieron leer puede
  /// estar capturando uno repetido.
  Widget _correosDeCobranza() {
    final contactos = _contactos;

    // SÓLO LOS QUE TIENEN CORREO, que es la lista que el escritorio enseña: un contacto
    // sin correo no es una dirección a la que mandar nada.
    final conCorreo = contactos
        ?.where((c) => (c.correo ?? '').isNotEmpty)
        .toList();

    return RisegTarjeta(
      titulo: 'Correos de contacto',
      nota: 'Se dan de alta y se corrigen en Contactos.',
      hijo: switch (conCorreo) {
        null => const RisegDatoEnLinea(
          etiqueta: 'Correos',
          valor: null,
          vacioDice: 'No se pudieron leer',
        ),
        [] => const RisegDatoEnLinea(
          etiqueta: 'Correos',
          valor: null,
          vacioDice: 'Ningún contacto de este cliente tiene correo',
        ),
        _ => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final c in conCorreo)
              Padding(
                key: Key('correo_de_contacto_${c.id}'),
                padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                child: Text(
                  // LA MISMA REDACCIÓN QUE RISEG: «Nombre (Puesto) — correo», y sin el
                  // paréntesis cuando no hay puesto. Un «Ana () — ana@…» se lee como un
                  // dato a medio capturar.
                  (c.puesto ?? '').isEmpty
                      ? '${c.nombre} — ${c.correo}'
                      : '${c.nombre} (${c.puesto}) — ${c.correo}',
                  style: AppTypography.body.copyWith(
                    color: context.colors.textPrimary,
                  ),
                ),
              ),
          ],
        ),
      },
    );
  }

  /// **Los servicios de este cliente**, con acceso a cada uno.
  ///
  /// ## Por qué la lista y no sólo un botón
  ///
  /// Aquí había un hueco que decía «los servicios se ven en Servicios, filtrando por él;
  /// verlos aquí dentro **llega con la cobertura del módulo**» — jerga, y un pendiente
  /// sin número. El dueño lo marcó el 12 de noviembre de 2026 y pidió elegir entre la
  /// lista o un botón.
  ///
  /// **Es la lista**, y la razón es la pregunta que trae a alguien a esta pantalla: «¿qué
  /// le estamos prestando a este cliente?». Un botón la contesta **mandándote a otro
  /// sitio**, y al volver has perdido dónde estabas. La lista la contesta aquí, y el
  /// botón se queda para cuando hay más de las que caben.
  ///
  /// ⚠️ **SE PIDEN SEIS PARA ENSEÑAR CINCO**, que es cómo se sabe si hay más sin contar:
  /// el listado pagina por cursor y **no devuelve totales** —decisión de D-67—, así que
  /// preguntar «cuántos son» costaría traerlos todos.
  Widget _serviciosDelCliente() {
    final servicios = _servicios;

    return RisegTarjeta(
      titulo: 'Servicios del cliente',
      alDerecha: widget.alVerSusServicios == null
          ? null
          : RisegButton(
              label: 'Ver en Servicios',
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              icon: Icons.open_in_new,
              onPressed: widget.alVerSusServicios,
            ),
      hijo: switch (servicios) {
        // NULO ES «TODAVÍA NO LLEGARON» Y VACÍO ES «NO TIENE», y se dicen distinto.
        null => const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Center(child: CircularProgressIndicator()),
        ),
        // 🚫 Y «NO SE PUDIERON LEER» ES UNA TERCERA ([D-103]): antes caía a vacío y la
        // tarjeta afirmaba que el cliente no tiene servicios.
        final l when !l.sePudo => RisegDatoEnLinea(
          etiqueta: 'Servicios',
          valor: noSePuedeMostrar,
          vacioDice: l.noSePudo!,
        ),
        final l when l.filas.isEmpty => const RisegDatoEnLinea(
          etiqueta: 'Servicios',
          valor: null,
          vacioDice: 'Este cliente todavía no tiene servicios',
        ),
        _ => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in servicios.filas.take(_cuantosServiciosSeEnsenan))
              RisegDatoEnLinea(
                etiqueta: s.codigo,
                valor: s.nombre,
                alFinal: Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // EL MISMO ÚNICO SITIO que la insignia del cliente. Y **sin ícono a
                    // propósito**: esta insignia va en una fila estrecha de la tarjeta,
                    // donde el ícono roba el ancho del nombre del servicio. Lo que se
                    // unificó es el TONO, que es lo que se veía distinto.
                    if (s.estado case final e?)
                      RisegStatusBadge(
                        label: e.nombre,
                        tone: tonoDelEstatus(e.codigo).tono,
                      ),
                    // LA MISMA INSIGNIA TEMPORAL QUE EL LISTADO Y EL EXPEDIENTE, del
                    // mismo sitio: «Termina el…» a treinta días, y en un terminado
                    // cuándo terminó.
                    if (insigniaTemporalDe(
                      hoy: widget.hoy(),
                      estatus: s.estatus,
                      condicionTemporal: s.condicionTemporal,
                      termino: s.termino,
                    )
                        case final t?)
                      t.pintar(),
                    // CUÁNTA GENTE TIENE ESTE SERVICIO HOY, que es lo que la fila del
                    // escritorio dice. La redacción sale del modelo, **la misma** que usa
                    // el listado de servicios: dos pantallas que dicen la misma cifra con
                    // palabras distintas se leen como dos cifras.
                    //
                    // 🚫 **NULO NO PINTA NADA AQUÍ, y no es un descuido:** lo explica el
                    // indicador de la cabecera, una vez. Repetir «no se puede mostrar» en
                    // cada renglón llenaría la tarjeta de una frase que no es del servicio.
                    if (s.personalEnPantalla case final personas?)
                      Text(
                        personas,
                        style: AppTypography.caption.copyWith(
                          color: context.colors.textMuted,
                        ),
                      ),
                    if (widget.alAbrirServicio case final abrir?)
                      RisegButton(
                        label: 'Abrir',
                        variant: RisegButtonVariant.secondary,
                        size: RisegButtonSize.compact,
                        onPressed: () => abrir(s.id),
                      ),
                  ],
                ),
              ),
            if (servicios.filas.length > _cuantosServiciosSeEnsenan) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Y más. Ábrelos en Servicios.',
                style: AppTypography.caption.copyWith(
                  color: context.colors.textMuted,
                ),
              ),
            ],
          ],
        ),
      },
    );
  }

  /// **Domicilio de referencia:** en consulta como texto, en edición los diez campos.
  Widget _pestanaDomicilio() => RisegTarjeta(
    titulo: 'Domicilio de referencia',
    // LA LETRA CHICA DICE LAS DOS REGLAS, y la segunda es de esta pantalla: el servidor
    // no tiene forma de borrar un domicilio, así que una vez registrado sólo se corrige.
    // Callarlo dejaría que se descubriera con un «Falta la calle.».
    nota: !widget.editando
        ? 'De referencia: no es donde se presta un servicio.'
        : _domicilioCargado == null
        ? 'Opcional: si lo dejas todo vacío, no se guarda domicilio.'
        : 'Una vez registrado, el domicilio se corrige: no se puede quitar desde aquí.',
    hijo: widget.editando
        ? SeccionDeDomicilio(
            campos: _domicilio,
            habilitado: _sePuedeEscribir,
            // ⚠️ **LOS FALTANTES LOS CALCULA LA PANTALLA**, y hasta el 11 de noviembre de
            // 2026 esto iba vacío con esta razón escrita: la respuesta del domicilio de un
            // cliente trae **un mensaje** —«Falta la colonia.»— y no una lista de campos
            // señalados, al contrario que la del expediente de una sucursal.
            //
            // Eso sigue siendo verdad, y la conclusión era la mala: con un solo mensaje
            // por intento, tres campos vacíos son **tres guardados** y tres avisos que se
            // van solos.
            erroresPorCampo: _faltantes,
            focos: _focos,
            // SIN TÍTULO: ya lo pone la tarjeta, y repetirlo lo diría dos veces.
            titulo: '',
            descripcion: '',
          )
        : DomicilioEnTexto(direccion: _domicilioCargado),
  );

  /// Lee **los servicios de este cliente**, si quien montó la pantalla dio el repositorio.
  ///
  /// Pide **uno más de los que se enseñan** para saber si hay más sin contar: el listado
  /// pagina por cursor y no devuelve totales (D-67).
  ///
  /// ⚠️ **UN FALLO AQUÍ NO ROMPE LA FICHA**, y por eso se queda en lista vacía: los
  /// servicios son una sección del expediente, no el expediente. La ficha de un cliente
  /// que no se puede consultar porque su listado de servicios falló sería una pantalla
  /// inútil por una tarjeta.
  Future<void> _cargarSusServicios(String id) async {
    final repositorio = widget.repositorioDeServicios;
    if (repositorio == null) return;

    final resultado = await repositorio.listar(
      widget.empresaId,
      clienteId: id,
      limite: _cuantosServiciosSeEnsenan + 1,
    );

    // LA RESPUESTA DE OTRO CLIENTE SE DESCARTA: entre que se pidió y que llegó, la
    // dirección puede haber cambiado.
    if (!mounted || widget.clienteId != id) return;

    setState(() {
      _servicios = resultado.when(
        ok: (p) => Leido.datos(p.servicios),
        failure: (f) => Leido<ServicioEnLista>.noSePudo(porQueNoSePudo(f)),
      );
    });
  }

  /// Vuelve a leer las entidades fiscales, **para la cabecera**.
  ///
  /// No recarga la ficha entera: lo único que depende de ellas arriba es la razón social
  /// y el RFC, y volver a pedir el cliente, los indicadores, el domicilio y el logotipo
  /// por haber archivado una razón social serían cuatro peticiones de más.
  /// Vuelve a pedir **las cifras de la cabecera** cuando algo que las mueve se confirmó.
  ///
  /// 🔑 **H14 (dueño, 11-dic-2026).** El importe mensual sale de las condiciones vigentes,
  /// y renovar las escribe: sin esto la cifra se quedaba con la que se cargó al abrir, y
  /// sólo un F5 la corregía. La cifra del servidor **era correcta** — faltaba pedirla.
  ///
  /// ⚠️ **Y UN FALLO AQUÍ NO ENSEÑA NADA**, igual que en [_recargarLasEntidades]: la
  /// cabecera se queda con lo último que el servidor confirmó, que es lo más cierto que
  /// hay. Un error por no haber podido refrescar una cifra molestaría sin ofrecer nada que
  /// hacer, y la mutación **sí** se guardó.
  Future<void> _recargarLosIndicadores() async {
    final id = widget.clienteId;

    final resultado = await widget.repositorio.verIndicadores(
      empresaId: widget.empresaId,
      clienteId: id,
    );

    if (!mounted || widget.clienteId != id) return;

    resultado.when(
      ok: (i) => setState(() => _indicadores = i),
      failure: (_) {},
    );
  }

  /// C7-3 · El aumento de precios de todos sus servicios, desde una misma fecha.
  Future<void> _aumentarPrecios(Cliente cliente) async {
    final cuantos = await abrirAsistenteDeAumento(
      context,
      condiciones: widget.repositorioDeCondiciones!,
      empresaId: widget.empresaId,
      clienteId: widget.clienteId,
      nombreDelCliente: cliente.nombreComercial,
      guardia: widget.guardia,
    );

    if (cuantos == null || !mounted) return;

    RisegFeedback.showSuccess(
      context,
      cuantos == 1
          ? 'Se guardó el precio nuevo.'
          : 'Se guardaron los $cuantos precios nuevos.',
    );
    await _recargarLosIndicadores();
  }

  Future<void> _recargarLasEntidades() async {
    final id = widget.clienteId;

    final resultado = await widget.repositorio.listarEntidadesFiscales(
      empresaId: widget.empresaId,
      clienteId: id,
    );

    if (!mounted || widget.clienteId != id) return;

    resultado.when(
      ok: (lista) => setState(() => _entidades = lista),
      // UN FALLO AQUÍ NO CAMBIA NADA: la cabecera sigue con lo que tenía, que es lo
      // último que el servidor confirmó. Enseñar un error por esto molestaría sin
      // ofrecer nada que hacer — la sección de abajo ya dice si no pudo cargar.
      failure: (_) {},
    );
  }

  /// La única entidad fiscal **activa**, o nula si hay cero o más de una.
  EntidadFiscal? get _unicaEntidadActiva {
    final activas = [
      for (final e in _entidades)
        if (e.estaActiva) e,
    ];

    return activas.length == 1 ? activas.single : null;
  }

  /// Si los campos se pueden tocar: **en edición y con permiso**.
  bool get _sePuedeEscribir =>
      widget.editando && widget.capacidades.puedeModificar && !_guardando;

  /// Los datos del cliente: **texto en consulta, campos en edición.**
  ///
  /// 🚫 **ERA EL CUARTO PROBLEMA DEL DUEÑO** —«la vista se ve casi igual que la
  /// edición»—, y aquí era el caso más claro: seis cuadros grises deshabilitados en tres
  /// columnas, cada uno con su letra chica debajo. Un cuadro apagado con el dato dentro
  /// **parece un campo que no te dejan tocar**, no un dato.
  Widget _datosGenerales(Cliente cliente) => RisegTarjeta(
    hijo: widget.editando
        ? RisegCuadricula(
            celdas: [
              RisegCelda.media(
                RisegTextField(
                  label: 'Nombre comercial',
                  controller: _nombre,
                  focusNode: _focos['name'],
                  enabled: _sePuedeEscribir,
                  errorText: _faltantes['name'],
                  // LA ÚNICA AYUDA DE LA TARJETA, y dice lo que no se adivina: quien
                  // llega del escritorio espera escribir aquí la razón social.
                  helperText: 'La marca, no la razón social.',
                ),
              ),
              // ✅ D-58 · YA SE EDITA. El servidor aceptaba `startedOn` en el `PATCH`
              // desde siempre; lo que faltaba era el selector, y mientras tanto el campo
              // decía el dato sin dejar corregirlo.
              RisegCelda.media(
                RisegDateField(
                  label: 'Inicio de la relación',
                  value: _inicioElegido,
                  enabled: _sePuedeEscribir,
                  errorText: _faltantes['startedOn'],
                  onChanged: (v) => setState(() => _inicioElegido = v),
                ),
              ),
              RisegCelda.ancha(
                RisegTextField(
                  label: 'Observaciones',
                  controller: _observaciones,
                  enabled: _sePuedeEscribir,
                  maxLines: 3,
                  helperText: 'El buscador del listado también mira aquí.',
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RisegDatoEnLinea(
                etiqueta: 'Inicio de la relación',
                valor: _inicioElegido == null
                    ? null
                    : fechaDeNegocioCorta(
                        DiaDeNegocio.deFechaLocal(_inicioElegido!),
                      ),
              ),
              RisegDatoEnLinea(
                etiqueta: 'Observaciones',
                valor: cliente.observaciones,
                vacioDice: 'Sin observaciones',
              ),
            ],
          ),
  );

  /// Lo que **no se edita nunca**, en los dos modos y como texto.
  ///
  /// El folio lo asigna el servidor y **no viaja en ningún cuerpo**; las dos fechas las
  /// escribe él. Pintarlos como cuadros deshabilitados sólo invitaba a intentar escribir
  /// en ellos.
  ///
  /// ⚠️ **«ALTA EN EL SISTEMA» E «INICIO DE LA RELACIÓN» ESTÁN LAS DOS A PROPÓSITO**
  /// (D-58): una dice cuándo se capturó la fila y la otra cuándo empezó el negocio. Usar
  /// una por la otra falsea la antigüedad de la relación o la historia de la captura.
  Widget _loQueNoSeEdita() => RisegTarjeta(
    titulo: 'Registro',
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RisegDatoEnLinea(etiqueta: 'Folio', valor: _folio.text),
        RisegDatoEnLinea(
          etiqueta: 'Alta en el sistema',
          valor: _creado.text,
        ),
        RisegDatoEnLinea(
          etiqueta: 'Última actualización',
          valor: _actualizado.text,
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
  /// primero: no es un campo del formulario, es la condición para corregir. Cancelar el
  /// diálogo del motivo no guarda nada y no pierde lo escrito.
  Future<void> _guardar() async {
    final cliente = _cliente;
    if (cliente == null) return;

    final nombre = _nombre.text.trim();

    final cambioElNombre = nombre != cliente.nombreComercial;
    final cambiaronLasObservaciones =
        _observacionesEscritas != cliente.observaciones;
    final cambioElInicio = _cambioElInicio(cliente);
    final cambioElCliente =
        cambioElNombre || cambiaronLasObservaciones || cambioElInicio;
    final cambioElDomicilio = !_domicilio.igualA(_domicilioCargado);

    // ⚠️ **LO QUE FALTA, COMPLETO Y EN SU CAMPO** (11 de noviembre de 2026). Antes eran
    // tres puertas en fila —el nombre, la fecha en un aviso abajo, y el domicilio al
    // servidor—, así que tres campos vacíos eran tres intentos.
    //
    // ⚠️ **EL DOMICILIO SE MIRA SÓLO SI CAMBIÓ:** el que vino del servidor ya pasó por
    // sus reglas, y una fila vieja que no las cumpliera bloquearía corregir el nombre.
    final faltantes = <String, String>{
      // EL NOMBRE VACÍO SE PARA AQUÍ: el servidor también lo rechaza, pero con el campo
      // en blanco no hace falta ir a preguntarlo.
      if (nombre.isEmpty) 'name': 'Falta el nombre comercial.',
      // D-58 · VACIARLO NO SE MANDA. El servidor **exige** la fecha de inicio, así que un
      // `PATCH` sin ella respondería «Falta el inicio de la relación», que es cierto y no
      // explica qué pasa. Se dice aquí, en el campo — antes salía en un aviso abajo, que
      // obliga a buscar cuál de los campos es.
      //
      // ⚠️ **ES UNA RED Y NO UN CAMINO**, y conviene dejarlo escrito para que nadie lo
      // busque en una prueba de pantalla: `RisegDateField` no tiene con qué **quitar** la
      // fecha —su `onChanged` entrega un `DateTime` que no puede ser nulo—, así que hoy
      // esto no se puede provocar desde la pantalla. Se queda porque el día que el campo
      // tenga un aspa, el aviso ya está en su sitio.
      if (cambioElInicio && _inicioElegido == null) 'startedOn':
        'No se puede quitar: elige una fecha.',
      if (cambioElDomicilio) ..._domicilio.faltantes,
    };

    if (faltantes.isNotEmpty) {
      setState(() {
        _faltantes = faltantes;
        // ⚠️ **LA PESTAÑA SE MUEVE AL ERROR:** con el domicilio en su pestaña, señalar la
        // colonia vacía mientras se mira «General» pintaría el error donde nadie está
        // mirando, y «Guardar» parecería no hacer nada.
        _pestana = _pestanaDeLosErrores(faltantes);
      });
      _focos.llevarLaVistaAlPrimerError(faltantes);

      return;
    }

    // NADA QUE GUARDAR NO ES UN ERROR: se vuelve a la consulta, que es lo que esa
    // persona quería. Mandar el `PATCH` igual respondería «No hay nada que modificar».
    if (!cambioElCliente && !cambioElDomicilio) {
      widget.alIrADentro(null);

      return;
    }

    final motivo = await _pedirElMotivo();
    if (motivo == null || !mounted) return;

    setState(() {
      _guardando = true;
      _faltantes = const {};
    });

    // ⚠️ **EL CLIENTE PRIMERO Y EL DOMICILIO DESPUÉS**, y el orden importa: si falla el
    // primero no se ha tocado nada, y si falla el segundo lo que quedó guardado es una
    // corrección con su motivo en la auditoría — algo que se puede leer y rehacer.
    var guardadoElCliente = false;

    if (cambioElCliente) {
      final resultado = await widget.repositorio.modificar(
        empresaId: widget.empresaId,
        clienteId: cliente.id,
        motivo: motivo,
        // ⚠️ **CADA CAMPO VIAJA SÓLO SI CAMBIÓ**, y lo midió una prueba: mandando las
        // observaciones «porque están ahí», un cambio de nombre arrastraba un `notes`
        // que nadie tocó. El servidor compara contra la fila, así que no fallaría — y
        // el evento de la auditoría diría que se cambiaron las observaciones.
        nombreComercial: cambioElNombre ? nombre : null,
        // D-58 · `deFechaLocal` y NO `DiaDeNegocio.de`: lo que la persona eligió es un día
        // del calendario, y aplicarle el desplazamiento de zona lo correría un día.
        inicio: cambioElInicio
            ? DiaDeNegocio.deFechaLocal(_inicioElegido!)
            : null,
        observaciones: cambiaronLasObservaciones ? _observacionesEscritas : null,
        observacionesSeVacian:
            cambiaronLasObservaciones && _observacionesEscritas == null,
      );

      if (!mounted) return;

      final siguio = resultado.when(
        ok: (c) {
          setState(() => _cliente = c);
          widget.alConocerElNombre(c.id, '${c.codigo} ${c.nombreComercial}');

          return true;
        },
        failure: (f) {
          setState(() => _guardando = false);
          mostrarRechazoDelServidor(context, f);

          return false;
        },
      );

      if (!siguio) return;

      guardadoElCliente = true;
    }

    if (cambioElDomicilio) {
      final direccion = _domicilio.direccion;

      // VACIARLO NO SE MANDA: el servidor no puede borrarlo y su `PUT` contestaría
      // «Falta la calle.», que es cierto y no explica qué pasa. Se dice aquí.
      if (direccion == null) {
        setState(() => _guardando = false);

        RisegFeedback.showError(
          context,
          guardadoElCliente
              ? 'Se guardaron los datos del cliente. El domicilio no se puede quitar '
                    'desde aquí: corrígelo o vuelve a escribirlo como estaba.'
              : 'El domicilio no se puede quitar desde aquí: corrígelo o vuelve a '
                    'escribirlo como estaba.',
        );

        return;
      }

      final resultado = await widget.repositorio.guardarDomicilio(
        empresaId: widget.empresaId,
        clienteId: cliente.id,
        direccion: direccion,
      );

      if (!mounted) return;

      final siguio = resultado.when(
        ok: (d) {
          setState(() => _domicilioCargado = d);

          return true;
        },
        failure: (f) {
          setState(() => _guardando = false);

          // SE DICE QUÉ SÍ QUEDÓ GUARDADO. Sin eso, quien lea «Falta la colonia.»
          // pensaría que no se guardó nada y volvería a escribir el nombre.
          RisegFeedback.showError(
            context,
            guardadoElCliente
                ? 'Se guardaron los datos del cliente, pero el domicilio no: '
                      '${MensajesHumanos.deMutacion(f)}'
                : MensajesHumanos.deMutacion(f),
          );

          return false;
        },
      );

      if (!siguio) return;
    }

    // ⚠️ **LA GUARDIA SE APAGA ANTES DE NAVEGAR**, y el orden es la mitad del arreglo:
    // `alIrADentro` pasa por el `onExit` de la ruta, así que si se apagara después, la
    // pregunta saldría con el formulario ya guardado y dejaría la pantalla en la edición.
    setState(() {
      _guardando = false;
      _yaSeGuardo = true;
    });

    RisegFeedback.showSuccess(context, 'Se guardó el expediente del cliente.');
    widget.alIrADentro(null);
  }

  Future<String?> _pedirElMotivo() => mostrarDialogoMotivo(
    context,
    titulo: 'Corregir el cliente',
    etiquetaMotivo: 'Motivo de la corrección',
    confirmarLabel: 'Guardar',
    cancelarLabel: 'Seguir editando',
    errorMotivoRequerido:
        'Falta el motivo. Queda en la bitácora y es lo que explica por qué cambió '
        'este dato.',
  );

  // =========================================================================
  // El estatus y el logotipo
  // =========================================================================

  /// Cambia el estatus, **con motivo**, desde un diálogo.
  ///
  /// ⚠️ **TERMINAR LA RELACIÓN NO BORRA NADA Y TIENE UNA CONSECUENCIA, UNA SOLA**: un
  /// cliente que no está activo **no admite servicios nuevos**. El diálogo lo dice antes
  /// de confirmar, no después.
  ///
  /// <b>LO QUE NO BLOQUEA, y el aviso lo decía mal hasta el 27 de octubre de 2026:</b>
  /// los servicios que ya tiene **se siguen pudiendo editar**. El texto decía «ni editar
  /// los que tiene», que contradice la decisión del dueño —se bloquea crear, no editar— y
  /// además describía una restricción que el servidor no aplica. Un aviso que promete
  /// más de lo que pasa es peor que no avisar: enseña a desconfiar de los avisos.
  ///
  /// [yaElegido] salta el selector: es como entra «Terminarlo» desde el aviso de que no
  /// se puede eliminar (D-112), donde ya se sabe a qué estatus va.
  Future<void> _cambiarEstatus([EstatusDeCliente? yaElegido]) async {
    final cliente = _cliente;
    if (cliente == null) return;

    final elegido =
        yaElegido ??
        await showDialog<EstatusDeCliente>(
          context: context,
          builder: (_) => _DialogoDeEstatus(actual: cliente.estado),
        );

    if (elegido == null || !mounted) return;

    // D-88 · EL AVISO DE LO QUE SIGUE COBRANDO, sólo al TERMINAR y antes de confirmar.
    //
    // Va aquí y no en el diálogo de elegir estatus porque pide al servidor: pedirlo al
    // abrir el selector costaría tres peticiones cada vez que alguien lo abre para mirar.
    final aviso = elegido == EstatusDeCliente.terminado
        ? await _avisoDeTerminar(cliente.id)
        : null;

    if (!mounted) return;

    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'Cambiar el estatus a ${elegido.nombre}',
      etiquetaMotivo: 'Motivo del cambio',
      confirmarLabel: 'Cambiar el estatus',
      cancelarLabel: 'Cancelar',
      errorMotivoRequerido:
          'Falta el motivo. Queda en la bitácora con el estatus anterior y el nuevo.',
      advertencia: switch ((elegido, aviso)) {
        (EstatusDeCliente.activo, _) => null,

        // ⚠️ **SALEN LOS DOS, Y EL DE D-88 PRIMERO.** Lo había escrito como si el aviso
        // de D-88 reemplazara al de siempre «porque dicen lo mismo», y NO DICEN LO MISMO:
        // el de D-88 dice qué le **sigue** cobrando y el de siempre dice qué **ya no se
        // podrá** hacer. Lo que se perdía al taparlo era la única consecuencia que el
        // estatus sí tiene. Lo encontró el dueño en pantalla el 26-nov-2026.
        (_, final a?) => '$a\n\n$_noAdmiteServiciosNuevos',

        _ => _noAdmiteServiciosNuevos,
      },
    );

    if (motivo == null || !mounted) return;

    setState(() => _guardando = true);

    final resultado = await widget.repositorio.modificar(
      empresaId: widget.empresaId,
      clienteId: cliente.id,
      motivo: motivo,
      estatus: elegido,
    );

    if (!mounted) return;

    resultado.when(
      ok: (c) {
        setState(() {
          _cliente = c;
          _guardando = false;
        });

        RisegFeedback.showSuccess(
          context,
          // 🚫 SIN «EN»: el estatus es un adjetivo del cliente, no un sitio donde se
          // queda. «Quedó en activo» es la plantilla asomando. Dueño, 26-nov-2026.
          'El cliente quedó ${elegido.nombre.toLowerCase()}.',
        );
      },
      failure: (f) {
        setState(() => _guardando = false);
        mostrarRechazoDelServidor(context, f);
      },
    );
  }

  /// **Cuántos servicios le siguen cobrando a este cliente, y cuánto** (D-88).
  ///
  /// ## Cuántas peticiones y por qué se acepta
  ///
  /// Pide **dos listados** —activos y suspendidos, porque el filtro del servidor es de un
  /// estatus— y **un indicador por servicio enseñado**, que es de donde sale el importe de
  /// cada uno: el listado no lo trae. Es N+1, con **N acotado a
  /// [_cuantosServiciosEnElAviso]**, en un acto explícito y raro.
  ///
  /// 🔑 **La alternativa era añadir el importe a la respuesta del LISTADO**, y se descartó:
  /// obligaría a cambiar la consulta y el payload de un listado **paginado y compartido** con
  /// la pantalla de Servicios, por una cifra que sólo hace falta en este diálogo.
  ///
  /// ⚠️ **NINGÚN FALLO SE CONVIERTE EN UN CERO.** Si los indicadores del cliente no llegan,
  /// el aviso lo dice; si el listado no llega, salen los números sin la lista. Un fallo que
  /// se leyera como «no tiene servicios» sería peor que no avisar.
  Future<String?> _avisoDeTerminar(String clienteId) async {
    final repositorio = widget.repositorioDeServicios;

    // SIN REPOSITORIO DE SERVICIOS NO SE INVENTA UN SILENCIO: la pantalla puede montarse
    // sin él —una prueba, un contexto reducido—, y entonces lo honesto es decir que no se
    // pudo comprobar, que es exactamente lo que `avisoDeTerminarCliente` responde con los
    // indicadores en nulo.
    if (repositorio == null) {
      return avisoDeTerminarCliente(indicadores: null, servicios: null);
    }

    // LOS INDICADORES SE VUELVEN A PEDIR y no se usa `_indicadores`: el de la ficha se cargó
    // al abrirla y alguien pudo haber creado un servicio desde entonces. Un aviso de dinero
    // no se da con una cifra vieja.
    final indicadores = await widget.repositorio.verIndicadores(
      empresaId: widget.empresaId,
      clienteId: clienteId,
    );

    final i = indicadores.when(ok: (v) => v, failure: (_) => null);
    if (i == null || i.serviciosActivos + i.serviciosSuspendidos == 0) {
      return avisoDeTerminarCliente(indicadores: i, servicios: null);
    }

    // LOS DOS LISTADOS EN PARALELO. El filtro del servidor toma UN estatus, así que pedir
    // los dos es más barato y más exacto que traer todos y filtrar aquí una página que
    // podría venir llena de terminados.
    final listados = await Future.wait([
      for (final e in [EstatusDeServicio.activo, EstatusDeServicio.suspendido])
        repositorio.listar(
          widget.empresaId,
          clienteId: clienteId,
          estatus: e,
          limite: _cuantosServiciosEnElAviso,
        ),
    ]);

    // UN SOLO LISTADO FALLIDO YA HACE LA LISTA INCOMPLETA, y una lista incompleta que no lo
    // diga es peor que ninguna.
    if (listados.any((r) => r.when(ok: (_) => false, failure: (_) => true))) {
      return avisoDeTerminarCliente(indicadores: i, servicios: null);
    }

    final filas = [
      for (final r in listados) ...r.when(ok: (p) => p.servicios, failure: (_) => const []),
    ].take(_cuantosServiciosEnElAviso).toList();

    final montos = await Future.wait([
      for (final s in filas)
        repositorio.indicadores(empresaId: widget.empresaId, servicioId: s.id),
    ]);

    if (!mounted) return null;

    return avisoDeTerminarCliente(
      indicadores: i,
      servicios: [
        for (final (indice, s) in filas.indexed)
          ServicioDelAviso(
            codigo: s.codigo,
            nombre: s.nombre,
            estatus: s.estado,
            // NULO SI SU INDICADOR FALLÓ, y el aviso lo dirá como «importe no consultado».
            // Un cero aquí afirmaría que ese servicio no cobra nada.
            montos: montos[indice].when(
              ok: (v) => v.importeMensual,
              failure: (_) => null,
            ),
            porCerrar: montos[indice].when(
              ok: (v) => v.porCerrar,
              failure: (_) => const [],
            ),
          ),
      ],
    );
  }

  /// D-112 · **Elimina el cliente, sólo si no tiene historia.**
  ///
  /// Primero pregunta al servidor. Con historia lo explica y ofrece terminarlo —si quien
  /// mira puede cambiar el estatus y no está ya terminado—; sin historia pide el motivo y
  /// borra. Al borrar **se vuelve a la lista**, que se recarga al montarse: el expediente
  /// que se estaba mirando ya no existe.
  Future<void> _eliminar() async {
    final cliente = _cliente;
    if (cliente == null) return;

    final puedeTerminarlo =
        widget.capacidades.puedeModificar &&
        cliente.estado != EstatusDeCliente.terminado;

    setState(() => _eliminando = true);

    final borrado = await eliminarSiNoTieneHistoria(
      context,
      queEs: 'el cliente',
      comoSeLlama: '${cliente.codigo} · ${cliente.nombreComercial}',
      queSePierde:
          'El cliente desaparece de la cartera, y con él sus contactos, razones '
          'sociales y portales.',
      verificar: () => widget.repositorio.verificarEliminacion(
        empresaId: widget.empresaId,
        clienteId: cliente.id,
      ),
      eliminar: (motivo) => widget.repositorio.eliminar(
        empresaId: widget.empresaId,
        clienteId: cliente.id,
        motivo: motivo,
      ),
      enSuLugarDice: puedeTerminarlo ? 'Terminar el cliente' : null,
      enSuLugar: puedeTerminarlo
          ? () async {
              if (mounted) setState(() => _eliminando = false);
              await _cambiarEstatus(EstatusDeCliente.terminado);
            }
          : null,
    );

    if (!mounted) return;

    setState(() => _eliminando = false);

    if (borrado == null) return;

    RisegFeedback.showSuccess(
      context,
      'Se eliminó el cliente ${borrado.nombre}.',
    );

    widget.alVolver();
  }

  /// Elige un logotipo nuevo y lo sube, o quita el que hay.
  Future<void> _editarLogotipo() async {
    final cliente = _cliente;
    if (cliente == null) return;

    final elegido = await widget.elegirUnLogotipo(
      context,
      donde: 'la ficha del cliente',
      // AQUÍ SÍ PUEDE HABER UNO ANTERIOR —el cliente ya existe— y sólo se avisa cuando
      // de verdad hay algo que reemplazar.
      queReemplaza: _logotipo == null
          ? null
          : 'Este cliente ya tiene logotipo, y éste lo reemplaza.',
    );

    if (elegido == null || !mounted) return;

    setState(() => _guardando = true);

    final resultado = await widget.repositorio.subirLogotipo(
      empresaId: widget.empresaId,
      clienteId: cliente.id,
      nombreDeArchivo: elegido.nombre,
      bytes: elegido.bytes,
    );

    if (!mounted) return;

    resultado.when(
      ok: (bytes) {
        setState(() {
          _logotipo = bytes;
          _guardando = false;
        });

        RisegFeedback.showSuccess(context, 'Se actualizó el logotipo.');
      },
      failure: (f) {
        setState(() => _guardando = false);
        mostrarRechazoDelServidor(context, f);
      },
    );
  }
}

// ===========================================================================
// La cabecera
// ===========================================================================

class _Volver extends StatelessWidget {
  const _Volver({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.arrow_back, size: 18, color: colors.textMuted),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'Clientes',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

// ⚠️ **AQUÍ VIVÍA `_LogotipoOIniciales`**, y el 13 de noviembre de 2026 subió al sistema
// de diseño como `RisegLogotipoOIniciales`: el expediente de un servicio tenía que
// enseñar lo mismo —el avatar del cliente, al mismo lado—, y «que se vea igual» no se
// garantiza copiando un widget.
//
// Lo que no cambió, y sigue siendo la razón de que esto exista: **`Image.network` NO
// SIRVE** (IF-5). El token no viaja en un `<img>` y la ruta responde `attachment`, así que
// los bytes los pide el repositorio con el cliente autenticado y el componente los pinta
// con `Image.memory`.

/// La insignia de la ficha. **Un estatus desconocido se enseña tal cual**, igual que en
/// el listado: un `_ => activo` pintaría como activo a un cliente que no lo está.
class _InsigniaDeEstatusDeLaFicha extends StatelessWidget {
  const _InsigniaDeEstatusDeLaFicha({required this.cliente});

  final Cliente cliente;

  @override
  Widget build(BuildContext context) {
    // 🔑 **ÉSTA ES LA INSIGNIA QUE EL DUEÑO COMPARÓ CON LA AUDITORÍA** el 26-nov-2026:
    // aquí «Terminado» salía gris y allá rojo. El color sale de `tonoDelEstatus`, que es
    // el único sitio desde hoy.
    final tono = tonoDelEstatus(cliente.estado?.codigo);

    return RisegStatusBadge(
      // UN ESTATUS DESCONOCIDO SE ENSEÑA TAL CUAL, igual que en el listado.
      label: cliente.estado?.nombre ?? cliente.estatus,
      tone: tono.tono,
      icon: tono.icono,
    );
  }
}

// ===========================================================================
// Los indicadores
// ===========================================================================

/// Servicios activos e importe mensual contratado.
///
/// ⚠️ **YA NO SE PINTA AQUÍ: son las CIFRAS DE LA CABECERA** desde el estilo B. Dos
/// tarjetas grandes entre la ficha y los datos eran justo lo que empujaba el resto de la
/// pantalla hacia abajo, y lo que dicen —dos números y un importe— se lee mejor al lado
/// del nombre, que es donde se mira primero.
///
/// **Personal asignado NO está** y llega con la cobertura operativa. No sale en cero:
/// **ausencia nunca es cero**, y un cero diría que el cliente no tiene gente.
// ===========================================================================
// Lo que llegaba después, y ya llegó
// ===========================================================================
//
// ✅ AQUÍ VIVÍA `_LlegaDespues`, la tarjeta de «Portales · Próximamente», y se BORRA con
// C4 en vez de quedarse por si vuelve a hacer falta: era el único sitio que la usaba, y un
// widget que no se usa es código que nadie ejercita —`analyze` lo dice, y en este proyecto
// «limpio» es CERO avisos, `info` incluidos—.
//
// La tarjeta hizo su trabajo: contactos y portales son lo primero que busca quien viene
// del escritorio, y una pantalla que no los menciona parece una a la que le falta algo sin
// que nadie sepa qué. El día que haya otra sección por llegar, se escribe otra vez — son
// treinta líneas, y tenerlas guardadas sin usar cuesta más que volver a escribirlas.

// ===========================================================================
// El diálogo del estatus
// ===========================================================================

/// Elegir el estatus nuevo. **Los tres, y el actual marcado.**
///
/// Elegir el que ya está no hace nada —se cierra sin devolver nada—, porque un cambio de
/// estatus a sí mismo sería un evento en la bitácora que no cambió nada.
class _DialogoDeEstatus extends StatelessWidget {
  const _DialogoDeEstatus({required this.actual});

  final EstatusDeCliente? actual;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AlertDialog(
      title: const Text('Cambiar el estatus'),
      content: SizedBox(
        width: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'El estatus del cliente **no** cambia el de sus servicios: no hay '
                  'cascada.'
                  .replaceAll('**', ''),
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            for (final e in EstatusDeCliente.values)
              ListTile(
                leading: Icon(
                  e == actual
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: e == actual ? colors.accent : colors.textMuted,
                ),
                title: Text(e.nombre),
                subtitle: Text(_queSignifica(e), style: AppTypography.caption),
                // EL ACTUAL NO SE PUEDE ELEGIR: cambiarlo a sí mismo escribiría un
                // evento que no cambió nada.
                enabled: e != actual,
                onTap: () => Navigator.of(context).pop(e),
              ),
          ],
        ),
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

  String _queSignifica(EstatusDeCliente e) => switch (e) {
    EstatusDeCliente.activo => 'Se le pueden crear y editar servicios.',
    EstatusDeCliente.suspendido =>
      'La relación sigue, pero no admite servicios nuevos.',
    EstatusDeCliente.terminado =>
      'La relación terminó. No se borra nada ni se archiva el cliente.',
  };
}

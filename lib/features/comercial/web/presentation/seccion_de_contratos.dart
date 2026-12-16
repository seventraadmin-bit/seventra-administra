import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/error/rechazo_del_servidor.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../organizacion/web/datos/areas_repositorio_http.dart';
import '../../../organizacion/web/datos/puestos_repositorio_http.dart';
import '../datos/clientes_repositorio_http.dart';
import '../datos/cobro_repositorio_http.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../datos/contratos_repositorio_http.dart';
import '../datos/servicios_repositorio_http.dart';
import '../modelos/contrato.dart';
import '../modelos/servicio.dart';
import 'asistente_de_contrato.dart';
import 'aviso_de_la_fecha_limite.dart';
import 'detalle_de_contrato.dart';
import 'dialogo_de_cancelar_contrato.dart';
import 'dialogo_de_renovacion_de_contrato.dart';
import 'dialogo_de_terminar_contrato.dart';
import 'estatus_de_contrato_en_pantalla.dart';
import 'insignia_de_contrato.dart';
import 'panel_de_contrato.dart';
import 'renglones_de_renovacion.dart';

/// **Los contratos del cliente**: el papel que respalda lo que se le opera y se le cobra.
///
/// ## Qué resuelve, y el escritorio no
///
/// 🔑 En RISEG ONE **no existe nada parecido**: ni vigencia del papel, ni renovación que
/// cite a la anterior, ni convenio modificatorio. El servicio llevaba un **texto libre**
/// llamado «referencia contractual», que no podía decir la verdad porque un servicio puede
/// estar cubierto por **varios** contratos consecutivos.
///
/// ## Lo que esta sección enseña
///
/// La cadena del papel con **lo que hay que hacer con ella**: el folio, la vigencia
/// **efectiva** —no la pactada—, y la insignia que dice si vence, cuándo, o con qué contrato
/// sigue. 🚫 **Un contrato ya renovado no dice «Vence en N días»**: eso mandaría a alguien a
/// renovar algo que ya está renovado.
///
/// ⚠️ **El contrato se crea desde el cliente** (decisión del dueño del 2-dic-2026), así que
/// su sitio es éste y no una pestaña propia de Comercial: un contrato siempre es de alguien.
///
/// <b>Importa `design_system_web.dart`, NUNCA el barrel completo</b>, que exporta un
/// componente con `dart:io` y rompería la build web.
class SeccionDeContratos extends StatefulWidget {
  const SeccionDeContratos({
    required this.repositorio,
    required this.empresaId,
    required this.clienteId,
    required this.hoy,
    required this.guardia,
    this.servicios,
    this.condiciones,
    this.puestos,
    this.areas,
    this.clientes,
    this.cobro,
    this.puedeAdministrar = false,
    this.puedeTocarPrecios = false,
    this.puedeCapturarCobro = false,
    this.alCambiar,
    super.key,
  });

  /// **La cabecera del expediente se entera (H14, dueño del 11-dic-2026).**
  ///
  /// 🔑 **De dónde sale:** tras renovar, el «Importe mensual contratado» del cliente seguía
  /// enseñando el de antes **hasta que alguien recargaba con F5**. Medido: la sección de
  /// razones sociales ya tenía este aviso y la cabecera se enteraba; ésta **no lo tenía**,
  /// así que las cifras se quedaban con lo que cargaron al abrir. La cifra del servidor
  /// **era correcta**: lo que faltaba era volver a pedirla.
  ///
  /// ⚠️ **Nulo en las pruebas que no montan la cabecera**, y entonces no se avisa a nadie:
  /// un valor por omisión que recargara algo inexistente sería peor que no avisar.
  final Future<void> Function()? alCambiar;

  final ContratosRepositorioHttp repositorio;

  /// Para ofrecer **los servicios activos del cliente** al dar de alta un contrato.
  ///
  /// ⚠️ **Es el repositorio de Servicios y no el de Contratos**: la ruta es
  /// `GET /services?clientId=…`, de otro módulo, y mezclarlas escondería eso.
  ///
  /// **Nulo en las pruebas que no miden la cobertura**, igual que en el expediente que la
  /// monta. Entonces el alta **no ofrece** elegir servicios —que es la verdad: no hay de
  /// dónde listarlos— en lugar de ofrecer una lista vacía, que se leería como «este cliente
  /// no tiene ninguno».
  final ServiciosRepositorioHttp? servicios;

  /// Para leer **los precios de cada línea** al renovar el contrato.
  ///
  /// ⚠️ **Nulo es «no hay de dónde leerlos»**, y entonces **«Renovar» no se ofrece**: una
  /// renovación de contrato vuelve a poner el precio de todas las líneas que cobran, así que
  /// sin poder leerlas no hay renovación que capturar. Ofrecer el botón y fallar al abrirlo
  /// sería peor que no ofrecerlo.
  final CondicionesRepositorioHttp? condiciones;

  /// Para el **paso 3 del asistente**: una línea de personal lleva su puesto. Nulos es «no hay
  /// de dónde leerlos», y entonces el alta usa el panel, que no captura líneas.
  final PuestosRepositorioHttp? puestos;
  final AreasRepositorioHttp? areas;

  /// Para decir **cómo se cobra** un servicio nuevo dentro del contrato (Cobranza F1). Nulos
  /// es lo mismo que en [puestos]: sin ellos el alta usa el panel.
  final ClientesRepositorioHttp? clientes;
  final CobroRepositorioHttp? cobro;

  /// Sin este permiso el asistente no ofrece agregar un servicio nuevo.
  final bool puedeCapturarCobro;

  final String empresaId;
  final String clienteId;

  /// Alta, corrección, activar, terminar y eliminar un borrador. **Por omisión `false`**,
  /// que es la línea base: una prueba que no lo pasa mide a quien sólo consulta.
  final bool puedeAdministrar;

  /// **`clients_services.pricing.manage`**, que es otro permiso y no una gradación de
  /// [puedeAdministrar].
  ///
  /// 🚫 **Renovar el contrato ESCRIBE PRECIOS y exige los dos** (decisión (a), corregida por
  /// el dueño el 8-dic-2026): «no hubo ajuste» **también** escribe una condición nueva, con
  /// el mismo importe, así que no hay renovación posible sin este permiso. **Lo que queda sin
  /// él es ACTIVAR**, que pone el contrato en vigor y no toca lo que se cobra — y la pantalla
  /// lo dice en vez de ofrecer una opción que acabaría rechazada.
  final bool puedeTocarPrecios;

  /// D-56 · dónde se registra que hay trabajo sin guardar. El panel del contrato es un
  /// formulario con «Guardar».
  final GuardiaDeSalida guardia;

  /// El día de negocio. **Se recibe y no se lee del reloj aquí**, por lo mismo que en
  /// `insigniaDeContrato`: una prueba de pantalla diría cosas distintas según el día en que
  /// se corra.
  final DiaDeNegocio hoy;

  @override
  State<SeccionDeContratos> createState() => _SeccionDeContratosState();
}

class _SeccionDeContratosState extends State<SeccionDeContratos> {
  List<Contrato>? _contratos;
  Failure? _fallo;
  bool _cargando = true;

  /// El primer día de cada servicio del cliente, por su id, leído con la lista.
  final _inicioDeServicio = <String, DiaDeNegocio>{};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(SeccionDeContratos anterior) {
    super.didUpdateWidget(anterior);

    if (anterior.clienteId != widget.clienteId) _cargar();
  }

  /// Recarga **y avisa a la cabecera**, que es lo que toda MUTACIÓN de esta sección usa.
  ///
  /// 🚫 **No se mete el aviso dentro de [_cargar]**, y es deliberado: `_cargar` también
  /// corre al abrir la pestaña y al cambiar de cliente, y entonces esto pediría los
  /// indicadores otra vez cada vez que alguien mira la lista —la cabecera ya los cargó—.
  /// Que sean dos nombres hace visible el olvido: una mutación nueva que llame a `_cargar`
  /// se ve en la revisión.
  Future<void> _recargarYAvisar() async {
    await _cargar();

    if (!mounted) return;

    await widget.alCambiar?.call();
  }

  Future<void> _cargar() async {
    final id = widget.clienteId;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final resultado = await widget.repositorio.contratos(
      empresaId: widget.empresaId,
      clienteId: id,
    );

    // ⚠️ SI EL CLIENTE CAMBIÓ MIENTRAS SE CARGABA, esta respuesta es de otro: pintarla
    // enseñaría los contratos del cliente anterior bajo el nombre del nuevo.
    if (!mounted || widget.clienteId != id) return;

    resultado.when(
      ok: (lista) => setState(() {
        _contratos = lista;
        _cargando = false;
      }),
      failure: (f) => setState(() {
        _fallo = f;
        _cargando = false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) => RisegFormSection(
    title: 'Contratos',
    description:
        'El papel que respalda los servicios de este cliente, con su vigencia y sus '
        'renovaciones.',
    children: [
      if (_cargando)
        const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_fallo case final f?)
        _Aviso(
          icono: Icons.cloud_off_outlined,
          mensaje: 'No se pudieron cargar los contratos: ${f.message}',
          accion: RisegButton(
            label: 'Intentar de nuevo',
            variant: RisegButtonVariant.secondary,
            size: RisegButtonSize.compact,
            onPressed: _cargar,
          ),
        )
      else if ((_contratos ?? const []).isEmpty)
        // 🚫 UN CLIENTE SIN CONTRATO NO ES UN ERROR NI UNA FALTA: cliente y servicio pueden
        // existir sin papel, y entonces no se avisa nada (decisión del dueño). El texto lo
        // dice para que nadie salga a buscar el contrato que no existe.
        const _Aviso(
          icono: Icons.description_outlined,
          mensaje:
              'Este cliente no tiene contratos capturados. Un cliente puede operar sin '
              'contrato: mientras no haya ninguno, no se avisa de vencimientos.',
        )
      else
        for (final c in _contratos!)
          _Fila(
            contrato: c,
            hoy: widget.hoy,
            puedeAdministrar: widget.puedeAdministrar,
            // 🚫 SIN EL PERMISO DE PRECIOS NO HAY «RENOVAR», HAY «ACTIVAR»: renovar escribe
            // una condición nueva en cada línea, también cuando el importe no cambia.
            puedeRenovar: widget.puedeTocarPrecios && widget.condiciones != null,
            onVer: () => _abrirDetalle(c),
            onCorregir: () => _abrirPanel(c),
            onActivar: () => _activar(c),
            onTerminar: () => _terminar(c),
            onCancelar: () => _cancelar(c),
            onCapturarRenovacion: () => _capturarRenovacion(c),
            onRenovar: () => _renovar(c),
          ),

      if (widget.puedeAdministrar) ...[
        const SizedBox(height: AppSpacing.xs),
        Align(
          alignment: Alignment.centerLeft,
          child: RisegButton(
            label: 'Añadir contrato',
            icon: Icons.add,
            variant: RisegButtonVariant.secondary,
            size: RisegButtonSize.compact,
            onPressed: _cargando ? null : () => _abrirPanel(null),
          ),
        ),
      ],
    ],
  );

  /// Abre el panel del contrato. Con [contrato] nulo, da de alta.
  ///
  /// Con [renuevaA] se captura **la renovación de ése**: el papel nuevo nace citándolo y con
  /// su misma cobertura marcada.
  Future<void> _abrirPanel(
    Contrato? contrato, {
    Contrato? renuevaA,
    Set<String> cubre = const {},
  }) async {
    // LOS SERVICIOS ACTIVOS DEL CLIENTE, pedidos AL ABRIR y no al cargar la sección: la
    // lista sólo hace falta para el alta, y pedirla siempre sería una petición de más en
    // cada visita a la pestaña.
    final delCliente = contrato == null ? await _serviciosDelCliente() : null;

    if (!mounted) return;

    // SÓLO LOS ACTIVOS SE OFRECEN PARA CUBRIR: cubrir con un papel nuevo un servicio
    // terminado no es un caso del negocio.
    final paraCubrir = delCliente == null
        ? null
        : [
            for (final s in delCliente)
              if (s.activo) (id: s.id, codigo: s.codigo, nombre: s.nombre),
          ];

    final condiciones = widget.condiciones;
    final puestos = widget.puestos;
    final areas = widget.areas;
    final servicios = widget.servicios;
    final clientes = widget.clientes;
    final cobro = widget.cobro;

    // 🔑 **EL CONTRATO NUEVO SE CAPTURA EN EL ASISTENTE (C7-1), si se pueden tocar precios.**
    // Sin ese permiso el alta completa se rechaza entera, así que queda el panel: captura el
    // papel y su cobertura, y no toca lo que se cobra. La corrección sigue en el panel.
    //
    // 🔑 **C7-2 · LA RENOVACIÓN TAMBIÉN VA POR EL ASISTENTE**, con los datos del anterior y
    // sus servicios marcados. Sin el permiso de precios sigue en el panel, que captura el
    // papel citándolo y no toca lo que se cobra.
    final conAsistente =
        contrato == null &&
        widget.puedeTocarPrecios &&
        paraCubrir != null &&
        condiciones != null &&
        puestos != null &&
        areas != null &&
        servicios != null &&
        clientes != null &&
        cobro != null;

    final ContratoGuardado? guardado;

    if (conAsistente) {
      guardado = await abrirAsistenteDeContrato(
        context,
        repositorio: widget.repositorio,
        condiciones: condiciones,
        puestos: puestos,
        areas: areas,
        servicios: servicios,
        clientes: clientes,
        cobro: cobro,
        puedeCapturarCobro: widget.puedeCapturarCobro,
        empresaId: widget.empresaId,
        clienteId: widget.clienteId,
        guardia: widget.guardia,
        hoy: widget.hoy,
        serviciosDelCliente: paraCubrir,
        renuevaA: renuevaA,
        cubriaElAnterior: cubre,
        inicioDeLosServicios: Map.of(_inicioDeServicio),
      );
    } else {
      guardado = await abrirPanelDeContrato(
        context,
        repositorio: widget.repositorio,
        empresaId: widget.empresaId,
        clienteId: widget.clienteId,
        guardia: widget.guardia,
        hoy: widget.hoy,
        contrato: contrato,
        renuevaA: renuevaA,
        cubreDesdeElPrincipio: cubre,
        serviciosDelCliente: paraCubrir,
      );
    }

    if (guardado == null || !mounted) return;

    await _recargarYAvisar();
    if (!mounted) return;

    // DESDE EL ASISTENTE ESTA LISTA LLEGA SIEMPRE VACÍA: o quedó todo, o no quedó nada. El
    // panel —renovación, y alta sin permiso de precios— vincula aparte y sí puede dejar un
    // papel sin cubrir lo que se pidió; eso se dice nombrado.
    // C7-2 · LOS SERVICIOS QUE LA RENOVACIÓN NO LLEVÓ A PRECIO, con su motivo.
    for (final aviso in guardado.avisos) {
      if (!mounted) return;

      RisegFeedback.showError(context, aviso);
    }

    for (final falta in guardado.sinCubrir) {
      if (!mounted) return;

      RisegFeedback.showError(
        context,
        'El contrato ${guardado.contrato.codigo} se guardó, pero '
        '«${falta.servicio}» no quedó cubierto: ${falta.porque}',
      );
    }
  }

  /// **Todos** los servicios del cliente, o **nulo si no hay de dónde listarlos**.
  ///
  /// ⚠️ **Sin filtrar por estatus, y las páginas se siguen hasta el final.** Son dos
  /// preguntas con una sola lista: para **nombrar** lo que cubre un contrato hacen falta
  /// todos —cubrió un servicio que hoy está terminado— y para **ofrecer qué cubrir**, sólo
  /// los activos. Y con una sola página, un cliente con muchos servicios tendría vínculos
  /// sin nombre **sin que nada lo dijera**.
  Future<List<ServicioDelCliente>?> _serviciosDelCliente() async {
    final repositorio = widget.servicios;

    if (repositorio == null) return null;

    final todos = <ServicioDelCliente>[];
    String? cursor;

    do {
      final pagina = await repositorio.listar(
        widget.empresaId,
        clienteId: widget.clienteId,
        cursor: cursor,
      );

      final leida = pagina.when(ok: (p) => p, failure: (_) => null);

      // SIN SERVICIOS ANTES QUE SIN PANEL: el alta del contrato no depende de ellos —la
      // cobertura se puede capturar después—, así que un fallo al leerlos no puede impedir
      // capturar el papel. Lo leído hasta ahí se conserva.
      if (leida == null) return todos;

      // EL PRIMER DÍA DE CADA SERVICIO, APARTE (hueco C de C7-1): el asistente avisa
      // antes de guardar si el contrato empieza antes que el servicio.
      for (final s in leida.servicios) {
        if (s.inicio case final inicio?) _inicioDeServicio[s.id] = inicio;
      }

      todos.addAll([
        for (final s in leida.servicios)
          (
            id: s.id,
            codigo: s.codigo,
            nombre: s.nombre,
            activo: s.estatus == EstatusDeServicio.activo.codigo,
            inicio: s.inicio,
            termino: s.termino,
          ),
      ]);

      cursor = leida.cursorSiguiente;
    } while (cursor != null);

    return todos;
  }

  /// Abre el expediente del contrato, y recarga si algo cambió dentro.
  Future<void> _abrirDetalle(Contrato contrato) async {
    final servicios = await _serviciosDelCliente();

    if (!mounted) return;

    final cambio = await abrirDetalleDeContrato(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      contrato: contrato,
      hoy: widget.hoy,
      guardia: widget.guardia,
      puedeAdministrar: widget.puedeAdministrar,
      serviciosDelCliente: servicios,
    );

    if (!cambio || !mounted) return;

    await _recargarYAvisar();
  }

  /// **Capturar la renovación de [contrato]:** el papel sucesor, con su misma cobertura.
  ///
  /// 🚫 **Esto NO activa nada y NO toca precios.** Deja un borrador enlazado; renovar de
  /// verdad es el acto siguiente, desde la fila de ese borrador.
  Future<void> _capturarRenovacion(Contrato contrato) async {
    final cubiertos = await widget.repositorio.servicios(
      empresaId: widget.empresaId,
      contratoId: contrato.id,
    );

    if (!mounted) return;

    final vinculos = cubiertos.when(ok: (v) => v, failure: (_) => null);

    if (vinculos == null) {
      // 🚫 NO SE ABRE CON LA COBERTURA A MEDIAS: nacería un papel que cubre menos de lo que
      // cubría el anterior, y eso no se nota hasta que algo deja de cobrarse.
      await cubiertos.when(
        ok: (_) async {},
        failure: (f) async => mostrarRechazoDelServidor(context, f),
      );

      return;
    }

    await _abrirPanel(
      null,
      renuevaA: contrato,
      cubre: {
        for (final v in vinculos)
          if (v.vigente) v.servicioId,
      },
    );
  }

  /// **Renovar el contrato:** activarlo y renovar los precios de todo lo que cubre, en una
  /// sola petición.
  ///
  /// Lee primero **todo lo que hace falta decidir** —los servicios cubiertos y las líneas de
  /// cada uno—, porque el diálogo tiene que abrirse con la lista completa: una renovación a la
  /// que le falte un servicio que sigue cobrando **se rechaza entera**, así que abrirla a
  /// medias sólo serviría para perder la captura al final.
  Future<void> _renovar(Contrato contrato) async {
    final condiciones = widget.condiciones;
    if (condiciones == null) return;

    final cubiertos = await widget.repositorio.servicios(
      empresaId: widget.empresaId,
      contratoId: contrato.id,
    );

    if (!mounted) return;

    final vinculos = cubiertos.when(ok: (v) => v, failure: (_) => null);

    if (vinculos == null) {
      await cubiertos.when(
        ok: (_) async {},
        failure: (f) async => mostrarRechazoDelServidor(context, f),
      );

      return;
    }

    final delCliente = await _serviciosDelCliente();

    if (!mounted) return;

    final paraRenovar = <ServicioParaRenovar>[];

    for (final v in vinculos) {
      if (!v.vigente) continue;

      final servicio = _buscar(delCliente, v.servicioId);

      final renglones = await renglonesDeRenovacion(
        condiciones: condiciones,
        empresaId: widget.empresaId,
        servicioId: v.servicioId,
        // LA MISMA PREGUNTA QUE EL MOTOR: con el término pasado se parte de la última
        // condición que cobró, y si no, de la vigente.
        ultimaComoReferencia: elTerminoYaPaso(servicio?.termino, widget.hoy),
        // 🔑 **EL ÚLTIMO DÍA DEL PERIODO QUE SE CIERRA, y manda sobre «hoy»** (H10): un
        // contrato que arranca el 1-dic renueva lo que se cobraba el **30-nov**, aunque la
        // renovación se capture el 10-dic. Sin esto, una renovación firmada tarde no
        // ofrecía ni una línea.
        //
        // ⚠️ **Nulo si el borrador no tiene fecha de inicio**, y entonces se pregunta por hoy:
        // sin fecha no se sabe qué periodo se cierra, y la activación lo va a rechazar antes.
        diaDelCierre: contrato.inicio?.masDias(-1),
      );

      if (!mounted) return;

      final leidos = renglones.when(ok: (r) => r, failure: (_) => null);

      if (leidos == null) {
        // 🚫 NI UN SERVICIO A MEDIAS: sin sus precios no se sabe qué se está renovando, y
        // una línea que se cayera en silencio entraría como «sin cambio».
        await renglones.when(
          ok: (_) async {},
          failure: (f) async => mostrarRechazoDelServidor(context, f),
        );

        return;
      }

      paraRenovar.add((
        id: v.servicioId,
        codigo: servicio?.codigo ?? '',
        nombre: servicio?.nombre ?? 'Un servicio de este cliente',
        termino: servicio?.termino,
        renglones: leidos,
      ));
    }

    if (!mounted) return;

    if (paraRenovar.isEmpty) {
      RisegFeedback.showError(
        context,
        '${contrato.codigo} no cubre ningún servicio, así que no hay precios que renovar. '
        'Cubre sus servicios, o actívalo desde «Activar».',
      );

      return;
    }

    final renovado = await mostrarRenovacionDeContrato(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      contrato: contrato,
      servicios: paraRenovar,
      guardia: widget.guardia,
      hoy: widget.hoy,
      // EL FOLIO DEL ANTERIOR SALE DE LA LISTA QUE YA ESTÁ CARGADA: son los contratos de
      // este cliente, y el predecesor es uno de ellos.
      folioDelPredecesor: _folioDe(contrato.renuevaAlContratoId),
    );

    if (renovado == null || !mounted) return;

    await _recargarYAvisar();

    if (!mounted) return;

    RisegFeedback.showSuccess(
      context,
      '${renovado.contrato.codigo} quedó vigente y se renovaron los precios de '
      '${renovado.servicios.length} '
      '${renovado.servicios.length == 1 ? 'servicio' : 'servicios'}.',
    );

    // 🚫 LOS QUE NO SE RENOVARON SE DICEN, UNO POR UNO Y CON SU MOTIVO: una ausencia que no
    // se explica es la que acaba en una llamada preguntando por qué no se cobró.
    for (final aviso in renovado.avisos) {
      if (!mounted) return;

      RisegFeedback.showError(
        context,
        '${aviso.nombreDelServicio}: '
        '${aviso.motivo?.enPantalla ?? 'no se renovó.'}',
      );
    }
  }

  static ServicioDelCliente? _buscar(
    List<ServicioDelCliente>? servicios,
    String id,
  ) {
    for (final s in servicios ?? const <ServicioDelCliente>[]) {
      if (s.id == id) return s;
    }

    return null;
  }

  /// El folio de un contrato de este cliente, de la lista ya cargada.
  String? _folioDe(String? contratoId) {
    if (contratoId == null) return null;

    for (final c in _contratos ?? const <Contrato>[]) {
      if (c.id == contratoId) return c.codigo;
    }

    return null;
  }

  Future<void> _activar(Contrato contrato) async {
    final resultado = await widget.repositorio.activar(
      empresaId: widget.empresaId,
      contratoId: contrato.id,
    );

    if (!mounted) return;

    await resultado.when(
      ok: (_) async => _recargarYAvisar(),
      // EL MENSAJE DEL SERVIDOR, que aquí es lo único accionable: nombra el servicio y el
      // otro contrato cuando la activación choca, o dice qué fecha falta.
      failure: (f) async => mostrarRechazoDelServidor(context, f),
    );
  }

  /// **Cancelar un contrato que todavía no empieza** (H11 · 0071).
  ///
  /// 🚫 **No manda fecha**: la pone el servidor en el día anterior al inicio, y desde la 0071
  /// eso significa que el contrato **no ocupa ningún día**.
  Future<void> _cancelar(Contrato contrato) async {
    // CUÁNTOS SERVICIOS IBA A CUBRIR, para poder decir que no les pasa nada. Un fallo no
    // detiene la cancelación: se pasa nulo y la frase sale sin número.
    final cubiertos = await widget.repositorio.servicios(
      empresaId: widget.empresaId,
      contratoId: contrato.id,
    );

    if (!mounted) return;

    final motivo = await mostrarCancelarContrato(
      context,
      contrato: contrato,
      cuantosServicios: cubiertos.when(
        ok: (v) => v.where((s) => s.vigente).length,
        failure: (_) => null,
      ),
    );

    if (motivo == null || !mounted) return;

    final resultado = await widget.repositorio.cancelar(
      empresaId: widget.empresaId,
      contratoId: contrato.id,
      motivo: motivo.isEmpty ? null : motivo,
    );

    if (!mounted) return;

    await resultado.when(
      ok: (_) async => _recargarYAvisar(),
      failure: (f) async => mostrarRechazoDelServidor(context, f),
    );
  }

  Future<void> _terminar(Contrato contrato) async {
    // 🚫 **LA FECHA SE PIDE, NO SE SUPONE** (H11, 10-dic-2026). Antes esto mandaba un motivo
    // y **nada más**, así que el servidor ponía **hoy**: un contrato que terminó la semana
    // pasada quedaba registrado con la fecha de la captura, y lo que queda escrito es
    // cuándo dejó de regir.
    //
    // CUÁNTOS SERVICIOS CUBRE, para poder decir qué les pasa. ⚠️ **Un fallo no detiene la
    // terminación**: se pasa nulo y la frase sale sin número, que es menos que la verdad y
    // no es falso.
    final cubiertos = await widget.repositorio.servicios(
      empresaId: widget.empresaId,
      contratoId: contrato.id,
    );

    if (!mounted) return;

    final cuantos = cubiertos.when(
      ok: (v) => v.where((s) => s.vigente).length,
      failure: (_) => null,
    );

    final decidido = await mostrarTerminarContrato(
      context,
      contrato: contrato,
      hoy: widget.hoy,
      cuantosServicios: cuantos,
    );

    if (decidido == null || !mounted) return;

    final resultado = await widget.repositorio.terminar(
      empresaId: widget.empresaId,
      contratoId: contrato.id,
      fecha: decidido.fecha,
      motivo: decidido.motivo.isEmpty ? null : decidido.motivo,
    );

    if (!mounted) return;

    await resultado.when(
      ok: (_) async => _recargarYAvisar(),
      failure: (f) async => mostrarRechazoDelServidor(context, f),
    );
  }

}

/// Una fila de contrato: quién es, hasta cuándo, y qué hay que hacer.
class _Fila extends StatelessWidget {
  const _Fila({
    required this.contrato,
    required this.hoy,
    required this.puedeAdministrar,
    required this.puedeRenovar,
    required this.onVer,
    required this.onCorregir,
    required this.onActivar,
    required this.onTerminar,
    required this.onCancelar,
    required this.onCapturarRenovacion,
    required this.onRenovar,
  });

  final Contrato contrato;
  final DiaDeNegocio hoy;
  final bool puedeAdministrar;

  /// **`pricing.manage`**, y además que haya de dónde leer los precios.
  final bool puedeRenovar;

  final VoidCallback onVer;
  final VoidCallback onCorregir;
  final VoidCallback onActivar;
  final VoidCallback onTerminar;

  /// 🚫 **Es otra acción, no «terminar con otra fecha»**: la fila ofrece una o la otra según
  /// si el contrato ya empezó.
  final VoidCallback onCancelar;
  final VoidCallback onCapturarRenovacion;
  final VoidCallback onRenovar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final temporal = insigniaDeContrato(
      // 🚫 SIN INSIGNIA ANTES QUE CON UNA INVENTADA: un código que esta build no conozca
      // deja la fila sin etiqueta temporal, y el estatus de al lado sigue diciendo la
      // verdad. Una rama genérica pintaría «Vigente» sobre algo que no lo está.
      condicion: contrato.condicionTemporal ?? CondicionTemporalDeContrato.borrador,
      finEfectivo: contrato.finEfectivo,
      folioDelSucesor: contrato.folioDelSucesor,
      hoy: hoy,
      terminacionPendiente: _terminacionPendiente,
      canceladoAntesDeEmpezar: contrato.canceladoAntesDeEmpezar,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(contrato.codigo, style: AppTypography.bodyStrong),
              Text(contrato.titulo, style: AppTypography.body),
              // 🚫 EL TONO NO SE DECIDE AQUÍ. Sale de `tonoDelEstatus`, que es el único
              // sitio: un `switch` propio volvió a pintar «Terminado» en gris cuando en
              // toda la aplicación es ROJO —terminar es una decisión con consecuencias—, y
              // lo cazó su candado.
              //
              // 🔑 **Y LA ETIQUETA TAMPOCO SE DECIDE AQUÍ (H16 y H17, 11-dic-2026):** sale
              // de `estatusDeContratoEnPantalla`, que es la misma pieza que usa el
              // expediente. Antes esta fila leía la columna cruda y enseñaba «Terminado» en
              // rojo sobre un contrato que **todavía cubría veinte días**, y «Terminado»
              // sobre uno **cancelado que nunca rigió**.
              if (estatusDeContratoEnPantalla(contrato, hoy) case final e?)
                RisegStatusBadge(label: e.etiqueta, tone: e.tono, icon: e.icono),
              if (temporal != null) temporal.pintar(),

              // VER NO PIDE PERMISO DE ESCRITURA, y por eso está fuera del menú: quien sólo
              // consulta tiene que poder abrir el papel, su cobertura y sus convenios.
              RisegButton(
                key: Key('contrato-ver-${contrato.id}'),
                label: 'Ver',
                variant: RisegButtonVariant.ghost,
                size: RisegButtonSize.compact,
                onPressed: onVer,
              ),

              // LAS ACCIONES SALEN DEL ESTADO, no de una lista fija: activar sólo existe
              // en un borrador y terminar sólo en uno activo. Un menú que las ofreciera
              // siempre mandaría a la persona a recibir un 409.
              if (puedeAdministrar && _acciones().isNotEmpty)
                RisegActionsMenu(actions: _acciones()),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            _vigencia(),
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
          // LA FECHA LÍMITE PARA AVISAR, que es la cláusula del papel y no una invención de
          // la pantalla: sale de `notice_days` y la calcula el servidor.
          //
          // 🔑 **Y DESDE LOS QUINCE DÍAS AVISA, decisión (d):** antes esta frase se veía
          // siempre en gris, o sea que la fecha estaba y **no avisaba nunca**. El tono y el
          // texto los decide `avisoDeLaFechaLimite`, que es también quien calla cuando ya
          // hay sucesor.
          if (avisoDeLaFechaLimite(
            fechaDeAviso: contrato.fechaDeAviso,
            condicion: contrato.condicionTemporal,
            folioDelSucesor: contrato.folioDelSucesor,
            hoy: hoy,
            terminacionPendiente: _terminacionPendiente,
          ) case final aviso?)
            aviso.enPantalla(context),
        ],
      ),
    );
  }

  /// Lo que se puede hacer con **este** contrato, según su estado.
  ///
  /// 🚫 **Terminar NO está en un borrador y activar NO está en un activo**, y no es
  /// cosmética: ofrecer una acción que el servidor rechaza con 409 enseña a probar botones.
  ///
  /// 🔑 **Y «Renovar» sólo existe en un borrador QUE CITA A OTRO.** Un borrador cualquiera no
  /// renueva a nadie: no habría a quién acortar ni de qué periodo partir los precios.
  List<RisegMenuAction> _acciones() => [
    // RENOVAR ANTES QUE ACTIVAR EN UNA RENOVACIÓN, porque es lo que de verdad hay que hacer:
    // activar sin renovar deja los precios del periodo anterior.
    if (contrato.esBorrador && contrato.esRenovacion && puedeRenovar)
      RisegMenuAction(
        label: 'Renovar',
        icon: Icons.autorenew,
        onTap: onRenovar,
      ),

    if (contrato.esBorrador)
      RisegMenuAction(
        // ⚠️ SIN EL PERMISO DE PRECIOS LA ETIQUETA LO DICE: activar pone el contrato en
        // vigor y **no** renueva lo que se cobra.
        label: contrato.esRenovacion && !puedeRenovar
            ? 'Activar sin renovar precios'
            : 'Activar',
        icon: Icons.play_circle_outline,
        onTap: onActivar,
      ),

    RisegMenuAction(
      label: 'Corregir',
      icon: Icons.edit_outlined,
      onTap: onCorregir,
    ),

    // CAPTURAR LA RENOVACIÓN EN LO QUE YA RIGE O YA VENCIÓ, y no en un borrador: renovar un
    // papel que todavía no está firmado es corregirlo.
    if (!contrato.esBorrador &&
        contrato.estatus != EstatusDeContrato.terminado &&
        contrato.sucesorId == null)
      RisegMenuAction(
        label: 'Capturar renovación',
        icon: Icons.note_add_outlined,
        onTap: onCapturarRenovacion,
      ),

    // =====================================================================
    // TERMINAR O CANCELAR: LO DECIDE SI YA EMPEZÓ (H11, dueño 10-dic-2026)
    // =====================================================================
    //
    // 🚫 **NO SON LA MISMA ACCIÓN CON OTRA FECHA, y por eso no es el mismo botón:** terminar
    // registra **cuándo dejó de regir** —y pide esa fecha—; cancelar registra que **nunca
    // rigió**, y entonces no hay fecha que pedir.
    //
    // ⚠️ **Y OFRECER «Terminar» EN UNO QUE NO HA EMPEZADO ERA UN CAMINO SIN SALIDA**: el
    // servidor contestaba «la fecha de término no puede ser anterior a la de inicio» —H11—,
    // y el diálogo de fecha ni se podía abrir, porque su primer día admisible quedaba
    // después del último.
    if (contrato.estatus == EstatusDeContrato.activo)
      if (_todaviaNoEmpieza)
        RisegMenuAction(
          label: 'Cancelar antes de que empiece',
          icon: Icons.event_busy_outlined,
          destructive: true,
          onTap: onCancelar,
        )
      else
        RisegMenuAction(
          label: 'Terminar',
          icon: Icons.cancel_outlined,
          destructive: true,
          onTap: onTerminar,
        ),
  ];

  /// ¿Este contrato **todavía no ha regido ningún día**?
  ///
  /// ⚠️ **Se mide contra el día de negocio que llega**, no contra el reloj del navegador: de
  /// las 18:00 a las 23:59 de la Ciudad de México el día UTC ya es el siguiente, y un contrato
  /// que empieza mañana ofrecería terminar en vez de cancelar durante seis horas al día.
  bool get _todaviaNoEmpieza {
    final inicio = contrato.inicio;

    return inicio != null && inicio.diasDesde(hoy) > 0;
  }

  /// **La fecha en que este contrato va a terminar, ya decidida y todavía sin llegar.**
  ///
  /// 🔑 **La leen TRES cosas de esta fila** —la insignia, el aviso del plazo y el menú—, y por
  /// eso se calcula una vez: con una copia por sitio, el día que la frontera cambie, dos de
  /// los tres seguirían ofreciendo renovar.
  DiaDeNegocio? get _terminacionPendiente => contrato.terminacionPendiente(hoy);

  /// La vigencia **efectiva**: la que ya lleva dentro los convenios y la terminación.
  ///
  /// 🚫 **Un contrato sin fin no se enseña con un hueco en blanco:** un hueco se lee «no
  /// sé» donde hay que leer «para siempre».
  String _vigencia() {
    // 🔑 **H17 (dueño, 11-dic-2026): UN CANCELADO NO TIENE PERIODO QUE ENSEÑAR.** Esto
    // decía «Del 31/dic/2026 al 30/dic/2026» —un periodo que acaba antes de empezar— porque
    // el fin efectivo de un cancelado es, por construcción, el día ANTERIOR a su inicio. No
    // es un dato que se pueda redondear: es que no hubo días, y así se dice.
    if (contrato.canceladoAntesDeEmpezar) return 'Cancelado: no rigió ningún día.';

    final inicio = contrato.inicio;

    if (inicio == null) return 'Sin fechas capturadas.';

    final fin = contrato.finEfectivo;

    return fin == null
        ? 'Desde el ${fechaDeNegocioCorta(inicio)}, sin término.'
        : 'Del ${fechaDeNegocioCorta(inicio)} al ${fechaDeNegocioCorta(fin)}.';
  }
}

/// El mismo aviso con icono que usan las otras secciones del expediente.
class _Aviso extends StatelessWidget {
  const _Aviso({required this.icono, required this.mensaje, this.accion});

  final IconData icono;
  final String mensaje;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: AppSizes.iconSm, color: colors.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              mensaje,
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ),
          if (accion != null) ...[
            const SizedBox(width: AppSpacing.sm),
            accion!,
          ],
        ],
      ),
    );
  }
}

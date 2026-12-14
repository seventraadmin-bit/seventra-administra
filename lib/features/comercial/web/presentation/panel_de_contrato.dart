import 'package:flutter/material.dart';

import '../../../../app/shell/se_cierra_al_cambiar_la_direccion.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/contratos_repositorio_http.dart';
import '../modelos/contrato.dart';
import 'captura_del_contrato.dart';

/// Abre el panel del contrato y devuelve lo que se guardó, o nulo si se canceló.
///
/// 🔑 **LA HOJA LA EMPUJA ESTE ARCHIVO, no la sección, y no es un detalle de orden:** una
/// hoja modal no vive en el historial del router —la empuja el `Navigator`—, así que
/// quien la abre tiene que declarar [SeCierraAlCambiarLaDireccion] o se quedaría encima de
/// la pantalla nueva con los campos puestos. Con la apertura aquí, el mixin y el
/// `showModalBottomSheet` están en el mismo sitio y no pueden separarse por descuido.
Future<ContratoGuardado?> abrirPanelDeContrato(
  BuildContext context, {
  required ContratosRepositorioHttp repositorio,
  required String empresaId,
  required String clienteId,
  required GuardiaDeSalida guardia,
  required DiaDeNegocio hoy,
  Contrato? contrato,
  Contrato? renuevaA,
  Set<String> cubreDesdeElPrincipio = const {},
  List<ServicioParaCubrir>? serviciosDelCliente,
}) => showModalBottomSheet<ContratoGuardado>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  builder: (_) => PanelDeContrato(
    repositorio: repositorio,
    empresaId: empresaId,
    clienteId: clienteId,
    guardia: guardia,
    hoy: hoy,
    contrato: contrato,
    renuevaA: renuevaA,
    cubreDesdeElPrincipio: cubreDesdeElPrincipio,
    serviciosDelCliente: serviciosDelCliente,
  ),
);

/// Un servicio que se puede cubrir con el contrato: **lo mínimo para elegirlo**.
///
/// 🔑 **Un registro y no el modelo entero**, y es a propósito: la lista viene del listado
/// paginado de Servicios, así que pedir aquí un `Servicio` completo obligaría a la sección a
/// convertir filas en fichas —o a pedir cada servicio por su cuenta— para enseñar tres
/// casillas.
typedef ServicioParaCubrir = ({String id, String codigo, String nombre});

/// Lo que el panel devuelve al cerrarse guardando.
///
/// ⚠️ **Lleva los servicios que NO se pudieron cubrir, y no es un adorno.** Crear el
/// contrato y cubrir sus servicios son **peticiones distintas** —el servidor no tiene una
/// ruta que haga las dos—, así que el contrato puede quedar creado y un vínculo rechazado:
/// lo más común es que ese servicio ya esté en otro contrato cuyas fechas se encimen. Callar
/// eso dejaría un contrato que **no cubre lo que se pidió** y nadie se enteraría.
///
/// 🔑 **Y DESDE C7-1 ESO YA NO PUEDE PASAR, así que el campo se fue.** El alta de un
/// contrato nuevo viaja por `POST …/contracts/with-services` —C7-0—, que escribe el
/// contrato y su cobertura **en una transacción**: o se guarda todo, o no se guarda nada y
/// el panel dice **qué falló y en qué paso**, sin cerrarse y sin perder lo capturado
/// (decisión del dueño del 10-dic-2026, cambio «b»).
///
/// ⚠️ **PERO LA RENOVACIÓN TODAVÍA NO PASA POR AHÍ**, así que [sinCubrir] sigue existiendo
/// **para ese camino y sólo para ése**: la ruta atómica rechaza `renewsContractId` a
/// propósito, y hasta que C7-2 mueva la renovación al asistente, su cobertura se vincula
/// aparte y puede fallar. 🚫 **Vaciar el campo «porque ya es atómico» habría dejado ese
/// fallo sin voz**, que es peor que el campo.
@immutable
class ContratoGuardado {
  const ContratoGuardado({required this.contrato, this.sinCubrir = const []});

  final Contrato contrato;

  /// Nombre del servicio y por qué no se pudo. **Siempre vacío en un alta nueva**, que es
  /// atómica; sólo se llena capturando una renovación.
  final List<({String servicio, String porque})> sinCubrir;
}

/// **El alta y la corrección de un contrato**, en un panel lateral.
///
/// ## 🔑 EL CONTRATO SE CREA DESDE EL CLIENTE, y aquí se ofrecen SUS servicios
///
/// Decisión del dueño del 2-dic-2026. Un contrato siempre es de alguien, y lo que cubre son
/// servicios **de ese cliente**: ofrecer un selector global permitiría firmar un papel sobre
/// el servicio de otro.
///
/// Se ofrecen **los activos**: cubrir con un papel nuevo un servicio terminado no es un caso
/// del negocio, y para capturar historia se vincula después desde el contrato.
///
/// ## Nace en BORRADOR, y por eso las fechas no son obligatorias
///
/// Un borrador **puede estar incompleto**: se captura lo que se sabe y se completa al tener
/// el papel. **Activarlo** sí exige firma e inicio, y eso lo pide la otra acción.
///
/// ## La matriz de editabilidad es del servidor
///
/// Estando **activo**, la firma y el inicio ya no se tocan, y **la fecha de término sólo
/// cambia por convenio**. El panel apaga esos campos en vez de ofrecerlos para que el
/// servidor conteste 409: un campo que se puede escribir y no se puede guardar es peor que
/// uno apagado con su porqué.
///
/// <b>Importa `design_system_web.dart`, NUNCA el barrel completo</b>, que exporta un
/// componente con `dart:io` y rompería la build web.
class PanelDeContrato extends StatefulWidget {
  const PanelDeContrato({
    required this.repositorio,
    required this.empresaId,
    required this.clienteId,
    required this.guardia,
    required this.hoy,
    this.contrato,
    this.renuevaA,
    this.cubreDesdeElPrincipio = const {},
    this.serviciosDelCliente,
    super.key,
  });

  final ContratosRepositorioHttp repositorio;
  final String empresaId;
  final String clienteId;
  final GuardiaDeSalida guardia;
  final DiaDeNegocio hoy;

  /// Nulo para dar de alta; con valor, se corrige ése.
  final Contrato? contrato;

  /// **El contrato al que el nuevo renueva.** Sólo al dar de alta.
  ///
  /// 🔑 **La renovación ES una creación enlazada**, no un contrato transformado: lo que hay
  /// que poder exhibir son **los dos papeles**. Por eso el enlace se fija aquí, al crear, y
  /// es inmutable después.
  ///
  /// ⚠️ **No propone ninguna fecha**, y es deliberado: las fechas son del papel, y un campo
  /// prellenado con «el día siguiente» se guardaría sin leerlo. Lo que sí hace es **decir**
  /// cuándo acaba el anterior, que es el dato que hace falta para teclear la fecha buena.
  final Contrato? renuevaA;

  /// Los servicios que **nacen marcados** en la cobertura: los que cubre el contrato al que
  /// éste renueva. Se pueden desmarcar — una renovación puede cubrir menos.
  final Set<String> cubreDesdeElPrincipio;

  /// Los servicios **activos** del cliente, para elegir qué cubre.
  ///
  /// Sólo se ofrecen al **dar de alta**: en una corrección, la cobertura se cambia
  /// vinculando y desvinculando, que son actos con su propia huella en la bitácora.
  ///
  /// ⚠️ **Nulo y vacío NO significan lo mismo, y de ahí el nulable:** vacío es «este
  /// cliente no tiene servicios activos» y **nulo** es «no hay de dónde listarlos», que es
  /// lo que pasa en una corrección y en las pruebas que no miden la cobertura. Con nulo el
  /// bloque **no se ofrece**; con vacío se ofrece y dice que no hay ninguno.
  final List<ServicioParaCubrir>? serviciosDelCliente;

  @override
  State<PanelDeContrato> createState() => _PanelDeContratoState();
}

class _PanelDeContratoState extends State<PanelDeContrato>
    with
        DeclaraSuTrabajoSinGuardar<PanelDeContrato>,
        // LA HOJA SE CIERRA SOLA SI CAMBIA LA DIRECCIÓN: sin esto se quedaría encima de
        // la pantalla nueva, con los datos del cliente anterior dentro.
        SeCierraAlCambiarLaDireccion<PanelDeContrato> {
  final _titulo = TextEditingController();
  final _observaciones = TextEditingController();
  final _diasDeAviso = TextEditingController();

  DateTime? _firma;
  DateTime? _inicio;
  DateTime? _fin;
  bool _renovacionAutomatica = false;
  final _cubre = <String>{};

  bool _guardando = false;
  String? _errorDeTitulo;
  String? _errorDeFechas;
  String? _rechazo;

  /// **En qué paso falló el alta y qué pieza**, tal como lo contesta la ruta atómica.
  ///
  /// 🔑 **Nulo cuando el rechazo no lo trae**, que es todo lo demás: una corrección, una
  /// renovación o un 402 de suscripción no tienen «paso». 🚫 **No se inventa uno** ni se
  /// deduce del código: son dos datos distintos, y adivinarlo mandaría a la persona al paso
  /// equivocado.
  String? _dondeFallo;

  /// Los nombres de los pasos, **en el vocabulario del cable**: así se lee el `step` sin
  /// mirar una subcadena del mensaje.
  static const _pasos = {
    'contrato': 'el paso del contrato',
    'servicio': 'el paso de los servicios',
    'cobertura': 'la cobertura de un servicio',
    'linea': 'el paso de las líneas y el precio',
    'activacion': 'la activación',
  };

  bool get _esNuevo => widget.contrato == null;

  /// Se está capturando **el papel que renueva a otro**.
  bool get _esRenovacion => _esNuevo && widget.renuevaA != null;

  /// ¿La cobertura sigue siendo la que traía al abrirse?
  bool get _mismaCobertura =>
      _cubre.length == widget.cubreDesdeElPrincipio.length &&
      _cubre.every(widget.cubreDesdeElPrincipio.contains);

  /// Estando activo o terminado, la firma y el inicio son historia: no se corrigen.
  bool get _fechasEditables => _esNuevo || (widget.contrato?.esBorrador ?? false);

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => _esNuevo
      ? 'el contrato nuevo'
      : 'el contrato ${widget.contrato!.codigo}';

  /// ⚠️ **Se compara contra LO CARGADO y no contra «se tocó algo»**: escribir una letra y
  /// borrarla no es un cambio, y una pregunta que sale por eso enseña a cerrar el diálogo
  /// sin leerlo.
  @override
  bool get hayCambiosSinGuardar {
    final c = widget.contrato;

    if (c == null) {
      return _titulo.text.trim().isNotEmpty ||
          _observaciones.text.trim().isNotEmpty ||
          _diasDeAviso.text.trim().isNotEmpty ||
          _firma != null ||
          _inicio != null ||
          _fin != null ||
          _renovacionAutomatica ||
          // ⚠️ **CONTRA LA COBERTURA CON LA QUE NACIÓ, no contra vacío:** en una renovación
          // las casillas del contrato anterior vienen marcadas, y compararlas con el
          // conjunto vacío haría preguntar «¿salir sin guardar?» al abrir y cerrar sin
          // tocar nada.
          !_mismaCobertura;
    }

    return _titulo.text.trim() != c.titulo ||
        _observaciones.text.trim() != (c.observaciones ?? '') ||
        _diasDeAviso.text.trim() != (c.diasDeAviso?.toString() ?? '') ||
        _comoDia(_firma) != c.firma ||
        _comoDia(_inicio) != c.inicio ||
        _comoDia(_fin) != c.finPactado ||
        _renovacionAutomatica != c.renovacionAutomatica;
  }

  @override
  void initState() {
    super.initState();

    final c = widget.contrato;

    _titulo.text = c?.titulo ?? '';
    _observaciones.text = c?.observaciones ?? '';
    _diasDeAviso.text = c?.diasDeAviso?.toString() ?? '';
    _firma = c?.firma?.comoFechaLocal;
    _inicio = c?.inicio?.comoFechaLocal;

    // LA PACTADA Y NO LA EFECTIVA: lo que se corrige es lo que dice el papel. La efectiva
    // la mueven los convenios, y escribirla aquí borraría esa distinción.
    _fin = c?.finPactado?.comoFechaLocal;
    _renovacionAutomatica = c?.renovacionAutomatica ?? false;

    // LA COBERTURA DEL ANTERIOR, YA MARCADA: una renovación cubre lo mismo salvo que alguien
    // diga otra cosa, y hacer marcar de nuevo doce servicios invita a que se olvide uno.
    _cubre.addAll(widget.cubreDesdeElPrincipio);
  }

  @override
  void dispose() {
    for (final c in [_titulo, _observaciones, _diasDeAviso]) {
      c.dispose();
    }

    super.dispose();
  }

  static DiaDeNegocio? _comoDia(DateTime? fecha) =>
      fecha == null ? null : DiaDeNegocio.deFechaLocal(fecha);

  /// **Lo capturado, leído por las reglas del asistente** ([CapturaDelContrato]).
  ///
  /// 🔑 **De dónde sale (dueño, 11-dic-2026): «que nunca llegue a la persona el error interno
  /// de `aServicios()`».** Ese método **lanza** si hay líneas con precio y no hay fecha de
  /// inicio —porque inventar la fecha factura un mes de más—, y la única forma de que ese
  /// camino sea imposible desde la pantalla es que **el botón lo impida**, no que alguien se
  /// acuerde de comprobarlo.
  ///
  /// ⚠️ **Se construye en cada `build` a propósito.** Es un puñado de campos y ningún
  /// trabajo; guardarlo en el estado obligaría a mantenerlo sincronizado con cada tecla, que
  /// es justo la clase de duplicado que se desincroniza.
  ///
  /// 🚫 **Todavía sin líneas:** la rejilla del paso 3 aún no existe, así que hoy `cobraAlgo`
  /// es falso y la regla de la fecha no puede dispararse desde aquí. **Está cableada antes de
  /// tener a quién bloquear**, y eso es deliberado: cuando la rejilla entre, el botón ya
  /// obedece a la regla y nadie tiene que acordarse de atarlo.
  CapturaDelContrato get _captura {
    final captura = CapturaDelContrato(hoy: widget.hoy)
      ..titulo = _titulo.text
      ..firma = _comoDia(_firma)
      ..inicio = _comoDia(_inicio)
      ..fin = _comoDia(_fin)
      ..diasDeAviso = int.tryParse(_diasDeAviso.text.trim())
      ..observaciones = _observaciones.text;

    for (final servicio in widget.serviciosDelCliente ?? const []) {
      if (!_cubre.contains(servicio.id)) continue;

      captura.servicios.add(
        CapturaDeServicio.existente(
          servicioId: servicio.id,
          etiqueta: '${servicio.codigo} · ${servicio.nombre}',
        ),
      );
    }

    return captura;
  }

  /// Lo primero que falta, o nulo si no falta nada.
  ///
  /// 🚫 **Sólo se enseña cuando ya se capturó algo:** un panel recién abierto con «Falta el
  /// título del contrato» debajo del botón regaña antes de que nadie haya hecho nada, y a un
  /// aviso que sale siempre se deja de mirar.
  String? get _loPrimeroQueFalta {
    if (!hayCambiosSinGuardar) return null;

    final falta = _captura.faltaEnElContrato();

    return falta.isEmpty ? null : falta.first;
  }

  /// La frase de «dónde falló», o **nulo si el rechazo no trae paso**.
  ///
  /// ⚠️ **Un `step` que esta versión no conozca devuelve NULO**, no una frase inventada: se
  /// enseña el mensaje del servidor a secas, que sigue siendo cierto. Un «paso desconocido»
  /// en pantalla no le dice nada a nadie.
  static String? _dondeFalloDe(Failure fallo) {
    if (fallo is! ApiHttpFailure) return null;

    final paso = _pasos[fallo.extra['step']];

    if (paso == null) return null;

    // 🚫 **AQUÍ DECÍA «El servidor rechazó …» Y LO CAZÓ EL CANDADO DE TEXTOS** (14-dic-2026,
    // `textos_sin_jerga_interna_test`). «Servidor» es **plomería nuestra**: a quien captura no
    // le dice nada y no le ofrece nada que hacer. La regla de esa prueba es decir **qué pasa y
    // qué hacer**, en lenguaje de operación — y el porqué va en el código, que es donde sirve.
    return switch (fallo.extra['piece']) {
      final String pieza when pieza.trim().isNotEmpty =>
        'No se guardó nada. Hay que corregir $paso, en «$pieza».',
      _ => 'No se guardó nada. Hay que corregir $paso.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: colors.surfaceSunken,
        child: SizedBox(
          width: 460,
          height: double.infinity,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  switch ((_esRenovacion, _esNuevo)) {
                    (true, _) => 'Renovación de ${widget.renuevaA!.codigo}',
                    (false, true) => 'Nuevo contrato',
                    (false, false) => 'Corregir ${widget.contrato!.codigo}',
                  },
                  style: AppTypography.heading2,
                ),
                if (_esRenovacion) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    // 🚫 SE DICE QUE SON DOS PAPELES Y QUE ESTO NO ACTIVA NADA: activar es
                    // el siguiente acto, y es el que acorta al anterior.
                    'Es un contrato nuevo que cita a ${widget.renuevaA!.codigo}. Nace en '
                    'borrador: al renovarlo entra en vigor y acorta al anterior.',
                    style: AppTypography.caption.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),

                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RisegTextField(
                          label: 'Título',
                          controller: _titulo,
                          enabled: !_guardando,
                          errorText: _errorDeTitulo,
                          autofocus: true,
                          helperText:
                              'Cómo se reconoce este papel: «Vigilancia intramuros 2027».',
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: AppSpacing.md),

                        RisegDateField(
                          label: 'Fecha de firma',
                          value: _firma,
                          enabled: !_guardando && _fechasEditables,
                          helperText: _fechasEditables
                              ? 'Hace falta para activarlo.'
                              : 'Ya se activó: la firma es historia.',
                          onChanged: (v) => setState(() => _firma = v),
                        ),
                        const SizedBox(height: AppSpacing.md),

                        RisegDateField(
                          label: 'Primer día de vigencia',
                          value: _inicio,
                          enabled: !_guardando && _fechasEditables,
                          errorText: _errorDeFechas,
                          helperText: switch ((
                            _fechasEditables,
                            widget.renuevaA?.finEfectivo,
                          )) {
                            // ⚠️ SE DICE LA FECHA Y NO SE RELLENA: lo normal es que el
                            // papel nuevo empiece el día siguiente al anterior, y si queda
                            // un hueco los precios del hueco no se cobran. Prellenarlo lo
                            // haría pasar sin leerse.
                            (true, final fin?) =>
                              '${widget.renuevaA!.codigo} acaba el '
                                  '${fechaDeNegocioCorta(fin)}. Hace falta para activarlo.',
                            (true, _) => 'Hace falta para activarlo.',
                            (false, _) => 'Ya se activó: el inicio es historia.',
                          },
                          onChanged: (v) => setState(() => _inicio = v),
                        ),
                        const SizedBox(height: AppSpacing.md),

                        RisegDateField(
                          label: 'Último día de vigencia',
                          value: _fin,
                          enabled: !_guardando && _fechasEditables,
                          helperText: _fechasEditables
                              ? 'Déjalo vacío si el contrato no tiene término.'
                              : 'Ya se activó: el término se mueve con un convenio.',
                          onChanged: (v) => setState(() => _fin = v),
                        ),
                        const SizedBox(height: AppSpacing.md),

                        RisegTextField(
                          label: 'Plazo de aviso pactado, en días',
                          controller: _diasDeAviso,
                          enabled: !_guardando,
                          keyboardType: TextInputType.number,
                          // LA CLÁUSULA DEL PAPEL, no una preferencia nuestra: con ella el
                          // sistema dice desde cuándo hay que avisar, y sin ella no dice
                          // nada. Por eso es opcional.
                          helperText:
                              'Opcional. Con cuántos días de antelación hay que avisar '
                              'si no se renueva.',
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: AppSpacing.md),

                        RisegCheckbox(
                          label: 'Se renueva automáticamente',
                          value: _renovacionAutomatica,
                          enabled: !_guardando,
                          onChanged: (v) =>
                              setState(() => _renovacionAutomatica = v),
                        ),
                        const SizedBox(height: AppSpacing.md),

                        RisegTextField(
                          label: 'Observaciones',
                          controller: _observaciones,
                          enabled: !_guardando,
                          maxLines: 3,
                          onChanged: (_) => setState(() {}),
                        ),

                        if (widget.serviciosDelCliente case final servicios?) ...[
                          const SizedBox(height: AppSpacing.lg),
                          _Cobertura(
                            servicios: servicios,
                            elegidos: _cubre,
                            habilitado: !_guardando,
                            alCambiar: (id, puesto) => setState(() {
                              puesto ? _cubre.add(id) : _cubre.remove(id);
                            }),
                          ),
                        ],

                        if (_rechazo case final r?) ...[
                          const SizedBox(height: AppSpacing.md),

                          // 🔑 **QUÉ FALLÓ Y EN QUÉ PASO (cambio «b», dueño del
                          // 10-dic-2026).** El alta atómica contesta su rechazo con el paso
                          // y el nombre de la pieza, y aquí es lo primero que se lee: el
                          // mensaje del servidor explica el motivo, pero **no dice a qué
                          // volver**.
                          //
                          // 🚫 **Y NO SE CIERRA NADA.** Lo capturado se queda donde está.
                          if (_dondeFallo case final donde?) ...[
                            Text(
                              donde,
                              style: AppTypography.bodyStrong.copyWith(
                                color: colors.error,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xxs),
                          ],

                          Text(
                            r,
                            style: AppTypography.caption.copyWith(
                              color: colors.error,
                            ),
                          ),

                          if (_dondeFallo != null) ...[
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              // ⚠️ **«ni una fila» TAMBIÉN SE FUE**, aunque el candado no lo
                              // caza: una fila es **nuestra tabla**, no el mundo de quien
                              // captura. Y lo que de verdad hace falta decirle es que **su
                              // captura sigue ahí**.
                              'Nada de lo que capturaste se perdió: corrígelo y vuelve a '
                              'guardar.',
                              style: AppTypography.caption.copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // 🔑 **LO QUE FALTA, ANTES DE PULSAR Y NO DESPUÉS.** Con el botón apagado,
                // nadie puede provocar el mensaje apretando: si no se dice aquí, no se dice.
                if (_loPrimeroQueFalta case final falta?) ...[
                  Text(
                    falta,
                    style: AppTypography.caption.copyWith(color: colors.warning),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    RisegButton(
                      label: 'Cancelar',
                      variant: RisegButtonVariant.secondary,
                      onPressed: _guardando
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    RisegButton(
                      label: 'Guardar',
                      loading: _guardando,
                      // 🚫 **APAGADO MIENTRAS LA CAPTURA NO ESTÉ LISTA, y la regla es UNA:**
                      // `CapturaDelContrato.puedeGuardar`. Con líneas con precio y sin fecha
                      // de inicio esto queda apagado, que es lo que impide llegar al
                      // `StateError` de `aServicios()` — un error interno **no es un mensaje
                      // de pantalla**.
                      onPressed: _guardando || !_captura.puedeGuardar
                          ? null
                          : _guardar,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// **El alta atómica (C7-1):** el contrato y su cobertura en una transacción.
  ///
  /// 🔑 **Devuelve un `Result<Contrato>` para que el resto de [_guardar] no cambie:** los
  /// tres caminos —alta completa, alta suelta de una renovación y corrección— se tratan
  /// igual, y el rechazo sale por el mismo sitio con el mensaje del servidor dentro del
  /// panel.
  ///
  /// ⚠️ **Todavía sin líneas, y es el reparto del bloque:** la cobertura ya viaja; la
  /// rejilla de precios del paso 3 entra con el armazón de cuatro pasos. Mandar `lines`
  /// vacías escribe exactamente lo que el alta escribía antes —el servicio queda cubierto y
  /// sin condición— pero **de una pieza**.
  Future<Result<Contrato>> _altaCompleta({
    required String titulo,
    required int? diasDeAviso,
  }) async {
    final escrito = await widget.repositorio.altaCompleta(
      empresaId: widget.empresaId,
      clienteId: widget.clienteId,
      titulo: titulo,
      firma: _comoDia(_firma),
      inicio: _comoDia(_inicio),
      fin: _comoDia(_fin),
      diasDeAviso: diasDeAviso,
      observaciones: _observaciones.text.trim(),
      servicios: [
        for (final servicio in widget.serviciosDelCliente ?? const [])
          if (_cubre.contains(servicio.id))
            ServicioDelAlta.existente(servicio.id, lineas: const []),
      ],
    );

    return escrito.when(
      ok: (alta) => Result.ok(alta.contrato),
      failure: Result.failure,
    );
  }

  Future<void> _guardar() async {
    final titulo = _titulo.text.trim();

    setState(() {
      _errorDeTitulo = titulo.isEmpty ? 'Falta el título.' : null;

      // LAS DOS FECHAS JUNTAS NO PUEDEN CONTRADECIRSE, y se dice aquí para señalar el
      // campo: el servidor también lo rechaza, pero su respuesta no sabe dónde poner el
      // cursor.
      _errorDeFechas = _inicio != null && _fin != null && _fin!.isBefore(_inicio!)
          ? 'El último día es anterior al primero.'
          : null;
      _rechazo = null;
      _dondeFallo = null;
    });

    if (_errorDeTitulo != null || _errorDeFechas != null) return;

    setState(() => _guardando = true);

    final dias = int.tryParse(_diasDeAviso.text.trim());

    // 🔑 **EL ALTA NUEVA VA POR LA RUTA ATÓMICA (C7-1), salvo si RENUEVA.**
    //
    // `POST …/contracts/with-services` escribe el contrato y su cobertura en **una
    // transacción**, que es el «todo o nada» que el dueño pidió el 10-dic-2026. Antes eran
    // dos peticiones y el contrato podía quedar creado sin cubrir lo que se pidió.
    //
    // 🚫 **Y UNA RENOVACIÓN NO ENTRA POR AHÍ:** esa ruta **rechaza** `renewsContractId`
    // —«un contrato nuevo no renueva a ninguno», decisión del mismo día— porque renovar
    // tiene su propio camino. Mientras la renovación siga capturándose aquí, usa el alta
    // suelta; cuando C7-2 la mueva a este asistente, pasará por `/renew`, que ya es una sola
    // transacción desde W0.
    final resultado = _esNuevo && !_esRenovacion
        ? await _altaCompleta(titulo: titulo, diasDeAviso: dias)
        : _esNuevo
        ? await widget.repositorio.crear(
            empresaId: widget.empresaId,
            clienteId: widget.clienteId,
            titulo: titulo,
            firma: _comoDia(_firma),
            inicio: _comoDia(_inicio),
            fin: _comoDia(_fin),
            diasDeAviso: dias,
            renovacionAutomatica: _renovacionAutomatica,
            // EL ENLACE VA EN EL ALTA, que es donde se fija y donde es inmutable.
            renuevaAlContratoId: widget.renuevaA?.id,
            observaciones: _observaciones.text.trim(),
          )
        : await widget.repositorio.modificar(
            empresaId: widget.empresaId,
            contratoId: widget.contrato!.id,
            titulo: titulo,
            firma: _fechasEditables ? _comoDia(_firma) : null,
            inicio: _fechasEditables ? _comoDia(_inicio) : null,
            fin: _fechasEditables ? _comoDia(_fin) : null,
            diasDeAviso: dias,
            renovacionAutomatica: _renovacionAutomatica,
            observaciones: _observaciones.text.trim(),
          );

    if (!mounted) return;

    final contrato = resultado.when(ok: (c) => c, failure: (_) => null);

    if (contrato == null) {
      setState(() {
        _guardando = false;
        // EL MENSAJE DEL SERVIDOR, TAL CUAL Y DENTRO DEL PANEL: estos rechazos nombran el
        // otro contrato o la fecha que estorba, y en un aviso flotante se iría antes de
        // poder arreglarlo. Lo que la persona escribió **no se tira**.
        _rechazo = resultado.when(ok: (_) => null, failure: (f) => f.message);
        _dondeFallo = resultado.when(ok: (_) => null, failure: _dondeFalloDe);
      });

      return;
    }

    // 🔑 **LOS VÍNCULOS YA VIAJARON CON EL CONTRATO (C7-1).** Aquí había un bucle que los
    // creaba **uno por uno y después**, porque el servidor no tenía una ruta que hiciera las
    // dos cosas: no era atómico, y lo que no se podía cubrir se decía en vez de fingir que
    // sí. Ahora la ruta existe —C7-0— y lo que llega aquí **ya está entero**.
    //
    // ⚠️ **Y UNA RENOVACIÓN SIGUE VINCULANDO APARTE**, porque su alta no pasa por esa ruta.
    // 🚫 **Sus fallos se siguen diciendo, nombrados**: ahí el contrato SÍ puede quedar
    // creado sin cubrir lo que se pidió, y callarlo dejaría un papel que no cubre lo que
    // alguien eligió.
    final sinCubrir = <({String servicio, String porque})>[];

    if (_esRenovacion) {
      for (final servicio in widget.serviciosDelCliente ?? const []) {
        if (!_cubre.contains(servicio.id)) continue;

        final vinculo = await widget.repositorio.vincularServicio(
          empresaId: widget.empresaId,
          contratoId: contrato.id,
          servicioId: servicio.id,
        );

        final fallo = vinculo.when(ok: (_) => null, failure: (f) => f.message);

        if (fallo != null) sinCubrir.add((servicio: servicio.nombre, porque: fallo));
      }

      if (!mounted) return;
    }

    Navigator.of(context).pop(
      ContratoGuardado(contrato: contrato, sinCubrir: sinCubrir),
    );
  }
}

/// Qué servicios del cliente cubre el contrato que se está creando.
class _Cobertura extends StatelessWidget {
  const _Cobertura({
    required this.servicios,
    required this.elegidos,
    required this.habilitado,
    required this.alCambiar,
  });

  final List<ServicioParaCubrir> servicios;
  final Set<String> elegidos;
  final bool habilitado;
  final void Function(String id, bool puesto) alCambiar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Qué servicios cubre', style: AppTypography.bodyStrong),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          // 🚫 NO ES OBLIGATORIO, y se dice: un contrato puede estar firmado antes de que
          // su cobertura se capture, y exigir un servicio obligaría a inventar uno.
          'Opcional. Se puede capturar después, y un servicio puede estar cubierto por '
          'varios contratos consecutivos.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
        const SizedBox(height: AppSpacing.sm),

        if (servicios.isEmpty)
          Text(
            'Este cliente no tiene servicios activos.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          )
        else
          for (final s in servicios)
            RisegCheckbox(
              label: '${s.codigo} · ${s.nombre}',
              value: elegidos.contains(s.id),
              enabled: habilitado,
              onChanged: (v) => alCambiar(s.id, v),
            ),
      ],
    );
  }
}

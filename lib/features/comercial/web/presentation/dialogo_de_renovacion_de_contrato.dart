import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/contratos_repositorio_http.dart';
import '../datos/servicios_repositorio_http.dart' show PrecioRenovado;
import '../modelos/contrato.dart';
import 'renglones_de_renovacion.dart';

/// **Renovar el contrato: «¿hubo ajuste?», y con eso se renueva todo** —el papel y los
/// precios de cada servicio que cubre—.
///
/// ## La pregunta que pidió el dueño, y por qué es UNA
///
/// Decisión del dueño del 2-dic-2026: la renovación **pregunta «¿hubo ajuste?»**, y si hubo
/// se captura **por línea**, con **un porcentaje opcional para prellenar**, **en una sola
/// captura**. Lo más común es que no haya habido —se renueva el mismo papel al mismo precio—,
/// y entonces esta pantalla no pide **ni un número**: con «no hubo» se va directa al resumen.
///
/// 🚫 **«No hubo ajuste» NO es «no toques nada».** Cada línea estrena condición con el mismo
/// importe, porque el periodo nuevo **no hereda** lo pactado: la condición de hoy muere con el
/// periodo que se cierra. Por eso esto escribe precios aunque nadie cambie una cifra, y por
/// eso **exige el permiso de precios**.
///
/// ## 🚫 EL AUMENTO NO SE SUGIERE. El porcentaje lo escribe quien negoció
///
/// El campo del porcentaje **nace vacío** y sólo existe cuando se dijo que hubo ajuste: es una
/// calculadora para no teclear veinte cifras a mano, no una propuesta. Que RISEG suba las
/// tarifas en enero es **costumbre de RISEG**, no una regla del producto, y cada línea queda
/// editable después de aplicarlo.
///
/// ## Lo que NO se pregunta aquí, a propósito
///
/// ⚠️ **Ninguna fecha.** El término de cada servicio y el primer día de los precios **salen
/// del contrato que se activa**; preguntarlos permitiría renovar los precios con un periodo
/// que no es el del papel. Es lo que `POST …/renew` impone, y esta pantalla no lo discute.
///
/// ## Y manda la petición ella misma
///
/// 🔑 **Porque el rechazo no puede costar la captura.** Son N servicios con sus líneas
/// decididas; si el contrato cubre un servicio que vive más allá de su fin, el servidor lo
/// rechaza nombrándolo, y cerrar el diálogo para enseñar el aviso tiraría todo el trabajo.
/// El rechazo se lee **dentro**, con las decisiones puestas.
///
/// <b>Importa `design_system_web.dart`, NUNCA el barrel completo</b>, que exporta un
/// componente con `dart:io` y rompería la build web.
Future<RenovacionDeContrato?> mostrarRenovacionDeContrato(
  BuildContext context, {
  required ContratosRepositorioHttp repositorio,
  required String empresaId,
  required Contrato contrato,
  required List<ServicioParaRenovar> servicios,
  required GuardiaDeSalida guardia,
  required DiaDeNegocio hoy,
  String? folioDelPredecesor,
}) => showDialog<RenovacionDeContrato>(
  context: context,
  barrierDismissible: false,
  builder: (_) => DialogoDeRenovacionDeContrato(
    repositorio: repositorio,
    empresaId: empresaId,
    contrato: contrato,
    servicios: servicios,
    guardia: guardia,
    hoy: hoy,
    folioDelPredecesor: folioDelPredecesor,
  ),
);

/// Un servicio cubierto por el contrato, con **las líneas que hay que decidir**.
///
/// ⚠️ **Los renglones llegan ya leídos.** Leerlos aquí obligaría al diálogo a tener estado de
/// carga y a decidir qué hacer si falla la tercera de cinco: con la lista dentro, **o se abre
/// con todo o no se abre**, que es lo único honesto cuando el servidor exige que no falte
/// ninguno.
typedef ServicioParaRenovar = ({
  String id,
  String codigo,
  String nombre,
  DiaDeNegocio? termino,
  List<RenglonDeRenovacion> renglones,
});

class DialogoDeRenovacionDeContrato extends StatefulWidget {
  const DialogoDeRenovacionDeContrato({
    required this.repositorio,
    required this.empresaId,
    required this.contrato,
    required this.servicios,
    required this.guardia,
    required this.hoy,
    this.folioDelPredecesor,
    super.key,
  });

  final ContratosRepositorioHttp repositorio;
  final String empresaId;

  /// El día de negocio. **Se recibe y no se lee del reloj aquí**: con el reloj leído
  /// adentro, una prueba de pantalla diría cosas distintas según el día en que se corra.
  final DiaDeNegocio hoy;

  /// **El contrato que se activa**: el borrador que renueva a otro.
  final Contrato contrato;

  /// El folio del contrato al que éste renueva, para decir a quién acorta. Nulo si no se
  /// pudo leer: entonces se dice «al anterior» en vez de inventar un folio.
  final String? folioDelPredecesor;

  final List<ServicioParaRenovar> servicios;
  final GuardiaDeSalida guardia;

  @override
  State<DialogoDeRenovacionDeContrato> createState() =>
      _DialogoDeRenovacionDeContratoState();
}

class _DialogoDeRenovacionDeContratoState
    extends State<DialogoDeRenovacionDeContrato>
    with DeclaraSuTrabajoSinGuardar<DialogoDeRenovacionDeContrato> {
  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'la renovación del contrato ${widget.contrato.codigo}';

  /// Contra **lo cargado**: los precios que ya hay y ninguna decisión tomada. Contestar
  /// «no hubo ajuste» y salirse no pierde nada que no se pueda volver a contestar en un
  /// toque; cambiar precios o dar de baja una línea, sí.
  @override
  bool get hayCambiosSinGuardar =>
      _precios.entries.any((e) => e.value.text.trim() != _iniciales[e.key]) ||
      _decisiones.values.any((d) => d != DecisionDeRenovacion.mismoPrecio);

  late final Map<String, String> _iniciales = {
    for (final s in widget.servicios)
      for (final r in s.renglones)
        if (r.vigente case final v?) r.linea.id: textoDeMenores(v.precioQueSeEdita),
  };

  final Map<String, TextEditingController> _precios = {};

  /// Qué se decidió para cada línea. **Ausente es «mismo precio»**, que es la salida que
  /// conserva lo pactado: una renovación que por omisión diera de baja algo sería una trampa.
  final Map<String, DecisionDeRenovacion> _decisiones = {};

  /// El porcentaje que prellena los precios. **Sólo una calculadora**: lo que se manda es
  /// lo que quede en cada campo.
  final _porcentaje = TextEditingController();

  int _paso = 0;

  /// **Sin contestar hasta que alguien conteste.** 🚫 No nace en «no hubo»: la pregunta es el
  /// acto, y darla por contestada se la saltaría.
  bool? _huboAjuste;

  bool _guardando = false;
  Failure? _rechazo;

  @override
  void initState() {
    super.initState();

    // ⚠️ **CADA CAMPO NACE CON EL PRECIO QUE YA HAY**, no con un aumento: dejarlo como está
    // significa «el mismo», y eso es lo que tiene que ser fácil.
    for (final s in widget.servicios) {
      for (final r in s.renglones) {
        if (r.vigente case final v?) {
          _precios[r.linea.id] = TextEditingController(
            text: textoDeMenores(v.precioQueSeEdita),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    for (final c in _precios.values) {
      c.dispose();
    }

    _porcentaje.dispose();

    super.dispose();
  }

  // =========================================================================
  // Lo que se puede y lo que no
  // =========================================================================

  /// Las líneas que **cobran y estorban**: tienen una condición ya programada.
  ///
  /// 🚫 **Bloquean la renovación ENTERA, y no sólo la de su servicio.** La renovación del
  /// contrato vuelve a poner el precio de todas las líneas que cobran, de **todos** los
  /// servicios que cubre, y una línea no puede tener dos precios futuros a la vez.
  List<({ServicioParaRenovar servicio, RenglonDeRenovacion renglon})>
  get _estorban => [
    for (final s in widget.servicios)
      for (final r in s.renglones)
        if (r.vigente != null && r.tieneProgramada) (servicio: s, renglon: r),
  ];

  /// Los servicios que **llevan precios en esta renovación**: los que tienen al menos una
  /// línea que cobra.
  List<ServicioParaRenovar> get _queCobran => [
    for (final s in widget.servicios)
      if (s.renglones.any((r) => r.sePuedeRenovar)) s,
  ];

  /// Los que **no llevan ninguno**, y se dicen igual.
  ///
  /// ⚠️ **Se nombran y NO se mandan**: mandar un servicio sin precios lo rechaza el
  /// servidor, y callarlo dejaría a quien renueva creyendo que se le renovó.
  List<ServicioParaRenovar> get _sinNadaQueCobrar => [
    for (final s in widget.servicios)
      if (!s.renglones.any((r) => r.sePuedeRenovar)) s,
  ];

  /// **Por qué no se puede guardar, o nulo si se puede.** Un solo sitio para los dos sitios
  /// que lo enseñan: con dos textos, uno de los dos acabaría diciendo otra cosa.
  String? get _porQueNoSePuedeGuardar {
    if (_estorban.isNotEmpty) {
      return 'No se puede renovar mientras alguna línea tenga una condición programada: '
          'una renovación vuelve a poner el precio de TODAS las líneas que cobran, y una '
          'línea no puede tener dos precios futuros a la vez.\n\n'
          'Cancela la programada y vuelve aquí: '
          '${_estorban.map((e) => '${e.servicio.nombre} · ${e.renglon.linea.nombre}').join(' · ')}.';
    }

    if (_queCobran.isEmpty) {
      // 🚫 SE DICE ANTES DE MANDARLO: una renovación sin un solo precio no renueva nada, y
      // el camino bueno es activarlo, que es otra acción con su propio botón.
      return 'Ninguno de los servicios que cubre este contrato cobra nada, así que no hay '
          'precios que renovar. Actívalo desde «Activar»: el contrato entra en vigor y '
          'acorta al anterior igual.';
    }

    return null;
  }

  bool get _sePuedeGuardar => _porQueNoSePuedeGuardar == null;

  /// **La decisión de CADA línea que cobra, servicio por servicio**, recalculada en cada paso
  /// para que el resumen no pueda discrepar de lo elegido.
  List<({ServicioParaRenovar servicio, List<PrecioDeRenovacion> precios})>
  get _loQueSeManda => [
    for (final s in _queCobran)
      (
        servicio: s,
        precios: [
          for (final r in s.renglones)
            if (r.sePuedeRenovar)
              if (_decisiones[r.linea.id] ?? DecisionDeRenovacion.mismoPrecio
                  case final decision)
                PrecioDeRenovacion(
                  linea: r.linea,
                  vigente: r.vigente!,
                  decision: decision,
                  precioNuevoMenores: switch (decision) {
                    DecisionDeRenovacion.darDeBaja => null,
                    DecisionDeRenovacion.mismoPrecio => r.vigente!.precioQueSeEdita,
                    // EL CAMPO VACÍO O ILEGIBLE CUENTA COMO EL QUE YA TIENE: dejar la línea
                    // fuera la dejaría sin precio en el periodo nuevo.
                    DecisionDeRenovacion.precioNuevo =>
                      menoresDeTexto(_precios[r.linea.id]!.text) ??
                          r.vigente!.precioQueSeEdita,
                  },
                ),
        ],
      ),
  ];

  List<PrecioDeRenovacion> get _todos => [
    for (final s in _loQueSeManda) ...s.precios,
  ];

  List<PrecioDeRenovacion> get _cambios => [
    for (final p in _todos)
      if (p.cambia) p,
  ];

  List<PrecioDeRenovacion> get _bajas => [
    for (final p in _todos)
      if (p.seDaDeBaja) p,
  ];

  // =========================================================================
  // La pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(switch (_paso) {
      0 => 'Renovar ${widget.contrato.codigo} · ¿hubo ajuste?',
      1 => 'Renovar ${widget.contrato.codigo} · los precios',
      _ => 'Renovar ${widget.contrato.codigo} · qué va a pasar',
    }),
    content: SizedBox(
      width: 640,
      child: SingleChildScrollView(
        child: switch (_paso) {
          0 => _pasoDeLaPregunta(),
          1 => _pasoDeLosPrecios(),
          _ => _pasoDelResumen(),
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: _guardando ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      if (_paso > 0)
        TextButton(
          onPressed: _guardando ? null : _atras,
          child: const Text('Atrás'),
        ),
      if (_paso < 2)
        FilledButton(
          key: const Key('renovacion-contrato-siguiente'),
          onPressed: _huboAjuste == null ? null : _siguiente,
          child: const Text('Siguiente'),
        )
      else
        FilledButton(
          key: const Key('renovacion-contrato-confirmar'),
          // 🚫 **DESHABILITADO Y NO ESCONDIDO**: quien llegó hasta aquí tiene que ver que el
          // botón existe y leer por qué no puede pulsarlo.
          onPressed: _sePuedeGuardar && !_guardando ? _confirmar : null,
          child: Text(_guardando ? 'Renovando…' : 'Renovar'),
        ),
    ],
  );

  // ---------------------------------------------------------------- paso 0

  Widget _pasoDeLaPregunta() {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.contrato.codigo} entra en vigor'
          '${widget.contrato.inicio == null ? '' : ' el ${fechaDeNegocioCorta(widget.contrato.inicio!)}'}'
          ' y acorta '
          '${widget.folioDelPredecesor ?? 'al contrato anterior'}'
          '. Sus precios vuelven a empezar con el periodo nuevo.',
          style: AppTypography.body,
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          // LA CONCORDANCIA VA CON EL SERVICIO, no con las líneas: «1 servicio cobra y
          // tienen 2 líneas» es lo que sale de hacer que cada mitad mire su propio número.
          '${_queCobran.length} '
          '${_queCobran.length == 1 ? 'servicio cubierto cobra, con' : 'servicios cubiertos cobran, con'} '
          '${_todos.length} ${_todos.length == 1 ? 'línea' : 'líneas'} con precio.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
        const SizedBox(height: AppSpacing.lg),

        RisegOpcion(
          key: const Key('renovacion-contrato-sin-ajuste'),
          titulo: 'No hubo ajuste',
          subtitulo:
              'Cada línea sigue con el mismo importe que tiene hoy, en el periodo nuevo.',
          marcada: _huboAjuste == false,
          alPulsar: () => setState(() => _huboAjuste = false),
        ),
        const SizedBox(height: AppSpacing.sm),
        RisegOpcion(
          key: const Key('renovacion-contrato-con-ajuste'),
          titulo: 'Sí, hubo ajuste',
          subtitulo:
              'Se captura línea por línea. Se puede aplicar un porcentaje a todas y '
              'corregir las que se negociaron aparte.',
          marcada: _huboAjuste == true,
          alPulsar: () => setState(() => _huboAjuste = true),
        ),

        if (_porQueNoSePuedeGuardar case final razon?) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            razon,
            style: AppTypography.body.copyWith(color: colors.error),
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------- paso 1

  Widget _pasoDeLosPrecios() {
    if (_porQueNoSePuedeGuardar case final razon?) {
      return Text(razon, style: AppTypography.body);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Cada línea tiene tres salidas: seguir con el mismo precio, poner otro, o darla '
          'de baja al término. Por omisión siguen con el mismo.',
          style: AppTypography.caption,
        ),
        const SizedBox(height: AppSpacing.md),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: RisegTextField(
                key: const Key('renovacion-contrato-porcentaje'),
                label: 'Porcentaje del ajuste',
                controller: _porcentaje,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                // 🚫 NACE VACÍO Y NO PROPONE NADA: el aumento lo negocia quien lo negocia.
                helperText:
                    'Opcional. Al aplicarlo rellena el precio de cada línea, y luego se '
                    'puede corregir una por una.',
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: RisegButton(
                key: const Key('renovacion-contrato-aplicar-porcentaje'),
                label: 'Aplicar a todas',
                variant: RisegButtonVariant.secondary,
                size: RisegButtonSize.compact,
                onPressed: _porcentajeEscrito == null ? null : _aplicarElPorcentaje,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),

        for (final s in _queCobran) ...[
          Text('${s.codigo} · ${s.nombre}', style: AppTypography.bodyStrong),
          if (s.termino case final fin?)
            Text(
              elTerminoYaPaso(fin, widget.hoy)
                  ? 'Su término pasó el ${fechaDeNegocioCorta(fin)}, así que se parte de lo '
                        'que cobraba entonces.'
                  : 'Termina el ${fechaDeNegocioCorta(fin)}.',
              style: AppTypography.caption,
            ),
          const SizedBox(height: AppSpacing.sm),

          for (final r in s.renglones)
            if (r.sePuedeRenovar) ...[
              RisegSelect<DecisionDeRenovacion>(
                key: Key('renovacion-contrato-decision-${r.linea.id}'),
                label: r.linea.nombre,
                value: _decisiones[r.linea.id] ?? DecisionDeRenovacion.mismoPrecio,
                // LA CUENTA SE LEE SEGÚN LA FORMA EN QUE ESA LÍNEA SE COTIZÓ: con un total
                // pactado, «× 3 personas» sería multiplicar algo que no se multiplica.
                helperText: r.vigente!.modo.esPorPersona
                    ? 'Hoy ${dineroEnPantalla(r.vigente!.precioQueSeEdita, r.vigente!.moneda)}'
                          ' × ${r.vigente!.plazas} '
                          '${r.vigente!.plazas == 1 ? 'persona' : 'personas'}.'
                    : 'Hoy ${dineroEnPantalla(r.vigente!.precioQueSeEdita, r.vigente!.moneda)}'
                          ' al mes, en total.',
                helperMaxLines: 2,
                items: [
                  for (final d in DecisionDeRenovacion.values)
                    RisegSelectItem(value: d, label: d.enPantalla),
                ],
                onChanged: (v) => setState(() {
                  _decisiones[r.linea.id] = v ?? DecisionDeRenovacion.mismoPrecio;
                }),
              ),
              // EL CAMPO SÓLO EXISTE CUANDO HAY PRECIO QUE PONER. Enseñarlo apagado en las
              // otras dos salidas invitaría a teclear en un número que no se va a mandar.
              if (_decisiones[r.linea.id] == DecisionDeRenovacion.precioNuevo) ...[
                const SizedBox(height: AppSpacing.sm),
                RisegTextField(
                  key: Key('renovacion-contrato-precio-${r.linea.id}'),
                  label: r.vigente!.modo.esPorPersona
                      ? 'Precio nuevo por persona'
                      : 'Total mensual nuevo',
                  controller: _precios[r.linea.id],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  helperText: 'Viene con el de hoy. Cámbialo por el pactado.',
                  onChanged: (_) => setState(() {}),
                ),
              ],
              if (_decisiones[r.linea.id] == DecisionDeRenovacion.darDeBaja) ...[
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Deja de cobrarse con el periodo nuevo, y la línea queda retirada. Su '
                  'historia se conserva entera.',
                  style: AppTypography.caption,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
            ],

          // LAS QUE NO COBRAN NADA SE ENUMERAN DENTRO DE SU SERVICIO.
          for (final r in s.renglones)
            if (r.vigente == null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  '${r.linea.nombre}: no cobra nada, así que no hay precio que renovar.',
                  style: AppTypography.caption,
                ),
              ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }

  /// El porcentaje tecleado, o nulo si no es un número. **Admite el 0**, que es «0 %» y
  /// significa lo mismo que no haber ajustado esa línea.
  double? get _porcentajeEscrito {
    final texto = _porcentaje.text.trim();
    if (texto.isEmpty) return null;

    final valor = double.tryParse(texto);

    return valor == null || valor < 0 ? null : valor;
  }

  /// Rellena el precio de cada línea con **el de hoy más el porcentaje**, y pone la decisión
  /// en «precio nuevo» para que el campo se vea.
  ///
  /// 🚫 **No toca las que se van a dar de baja**: ésa es una decisión tomada, y un porcentaje
  /// no la deshace.
  void _aplicarElPorcentaje() {
    final porcentaje = _porcentajeEscrito;
    if (porcentaje == null) return;

    setState(() {
      for (final s in _queCobran) {
        for (final r in s.renglones) {
          if (!r.sePuedeRenovar) continue;
          if (_decisiones[r.linea.id] == DecisionDeRenovacion.darDeBaja) continue;

          // SE REDONDEA AL CENTAVO, que es la unidad en la que se guarda el dinero: un
          // tercer decimal no es una cantidad en pesos.
          final nuevo =
              (r.vigente!.precioQueSeEdita * (1 + porcentaje / 100)).round();

          _precios[r.linea.id]!.text = textoDeMenores(nuevo);
          _decisiones[r.linea.id] = DecisionDeRenovacion.precioNuevo;
        }
      }
    });
  }

  // ---------------------------------------------------------------- paso 2

  Widget _pasoDelResumen() {
    final colors = context.colors;
    final cambios = _cambios;
    final bajas = _bajas;
    final siguen = _todos.length - bajas.length;

    final yaDichas = {
      for (final p in [...cambios, ...bajas]) p.linea.id,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.contrato.codigo} queda vigente'
          '${widget.contrato.inicio == null ? '' : ' desde el ${fechaDeNegocioCorta(widget.contrato.inicio!)}'}'
          '${widget.contrato.finPactado == null ? ', sin término' : ' y hasta el ${fechaDeNegocioCorta(widget.contrato.finPactado!)}'}'
          '.',
          style: AppTypography.bodyStrong,
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          // 🚫 LO QUE LE PASA AL ANTERIOR SE DICE, y se dice que es un convenio y no una
          // terminación: terminar es cancelar, y esto no cancela nada.
          '${widget.folioDelPredecesor ?? 'El contrato anterior'} se acorta con un convenio '
          'de renovación, y queda en el historial.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
        const SizedBox(height: AppSpacing.md),

        if (_porQueNoSePuedeGuardar case final razon?)
          Text(razon, style: AppTypography.bodyStrong)
        else ...[
          Text(
            // ⚠️ «VUELVEN A EMPEZAR»: todas las líneas estrenan condición en el periodo
            // nuevo, también las que conservan su importe.
            '${siguen == 0 ? 'Ninguna línea sigue' : '$siguen ${siguen == 1 ? 'línea sigue' : 'líneas siguen'}'} '
            'en el periodo nuevo'
            '${cambios.isEmpty && bajas.isEmpty ? ', con el mismo precio que tienen hoy.' : ':'}',
            style: AppTypography.body,
          ),
          const SizedBox(height: AppSpacing.sm),

          for (final s in _loQueSeManda)
            for (final p in s.precios)
              if (p.cambia || p.seDaDeBaja)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Text(
                    p.seDaDeBaja
                        ? '${s.servicio.nombre} · ${p.linea.nombre}: se da de baja con el '
                              'periodo nuevo, y la línea queda retirada.'
                        : '${s.servicio.nombre} · ${p.linea.nombre}: '
                              '${dineroEnPantalla(p.vigente.precioQueSeEdita, p.vigente.moneda)} → '
                              '${dineroEnPantalla(p.precioNuevoMenores!, p.vigente.moneda)}',
                    style: p.seDaDeBaja
                        ? AppTypography.bodyStrong
                        : AppTypography.body,
                  ),
                ),

          // LAS QUE QUEDAN IGUAL SE ENUMERAN, no se callan: que una línea no aparezca es
          // indistinguible de que nadie la mirara.
          for (final s in _loQueSeManda)
            for (final p in s.precios)
              if (!yaDichas.contains(p.linea.id))
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                  child: Text(
                    '${s.servicio.nombre} · ${p.linea.nombre}: sin cambio',
                    style: AppTypography.caption,
                  ),
                ),
        ],

        // 🚫 LOS QUE NO LLEVAN PRECIOS, NOMBRADOS Y CON SU MOTIVO: una ausencia que no se
        // explica es la que acaba en una llamada preguntando por qué no se cobró.
        if (_sinNadaQueCobrar.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          for (final s in _sinNadaQueCobrar)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: Text(
                '${s.codigo} · ${s.nombre}: no tiene ninguna línea que cobre, así que no '
                'lleva precios en esta renovación.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ),
        ],

        if (_rechazo case final f?) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            // EL MENSAJE DEL SERVIDOR, DENTRO DEL DIÁLOGO Y CON LA CAPTURA PUESTA: nombra el
            // servicio que estorba o la fecha que hay que acortar primero, y en un aviso
            // flotante se iría antes de poder arreglarlo.
            MensajesHumanos.deMutacion(f),
            style: AppTypography.body.copyWith(color: colors.error),
          ),
          if (f case ApiHttpFailure(
            codigo: ContratosRepositorioHttp.codigoNoEsRenovacion,
          )) ...[
            const SizedBox(height: AppSpacing.sm),
            // 🔑 EL ÚNICO RECHAZO CUYA SALIDA ESTÁ AQUÍ: si este contrato no renueva a
            // ninguno, lo que procede es activarlo, y eso lo hace la fila de la que se
            // abrió esto. Los otros tres se arreglan en otra pantalla, y el mensaje dice
            // en cuál.
            Text(
              'Ciérralo y usa «Activar»: este contrato no renueva a ninguno.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ],
        ],
      ],
    );
  }

  // =========================================================================
  // Navegación y envío
  // =========================================================================

  /// Atrás **deshace el salto**: si no hubo ajuste, del resumen se vuelve a la pregunta y no
  /// a un paso de precios que nunca se vio.
  void _atras() => setState(() {
    _paso = _paso == 2 && _huboAjuste != true ? 0 : _paso - 1;
  });

  /// 🔑 **CON «NO HUBO AJUSTE» EL PASO DE LOS PRECIOS SE SALTA**, que es la razón de ser de
  /// la pregunta: la mayoría de las renovaciones no cambian una cifra, y hacer pasar por
  /// veinte campos prellenados es el camino más corto a que nadie los lea.
  void _siguiente() => setState(() => _paso = _huboAjuste == true ? _paso + 1 : 2);

  Future<void> _confirmar() async {
    setState(() {
      _guardando = true;
      _rechazo = null;
    });

    final resultado = await widget.repositorio.renovar(
      empresaId: widget.empresaId,
      contratoId: widget.contrato.id,
      servicios: [
        for (final s in _loQueSeManda)
          ServicioRenovadoEnviado(
            servicioId: s.servicio.id,
            precios: [
              for (final p in s.precios)
                // ⚠️ EL PRECIO VIAJA EN LA FORMA EN QUE ESA LÍNEA SE COTIZÓ (0066): el
                // unitario o el total, nunca los dos. En la otra forma el servidor responde
                // 422, y es correcto que responda: cambiar de forma es renegociar cómo se
                // cobra, no subir un precio.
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
          ),
      ],
    );

    if (!mounted) return;

    final renovado = resultado.when(ok: (r) => r, failure: (_) => null);

    if (renovado == null) {
      setState(() {
        _guardando = false;
        _rechazo = resultado.when(ok: (_) => null, failure: (f) => f);
      });

      return;
    }

    Navigator.of(context).pop(renovado);
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/shell/se_cierra_al_cambiar_la_direccion.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/leido.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../organizacion/web/datos/areas_repositorio_http.dart';
import '../../../organizacion/web/datos/puestos_repositorio_http.dart';
import '../../../organizacion/web/modelos/puesto.dart';
import '../../../organizacion/web/presentation/dialogo_de_puesto_rapido.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../datos/contratos_repositorio_http.dart';
import '../modelos/condicion_comercial.dart';
import 'caja_de_aviso.dart';
import 'captura_del_contrato.dart';
import 'lineas_del_asistente.dart';
import 'panel_de_contrato.dart' show ContratoGuardado, ServicioParaCubrir;

/// Abre el asistente del contrato nuevo y devuelve lo guardado, o nulo si se canceló.
///
/// La hoja la empuja este archivo, por lo mismo que `abrirPanelDeContrato`: el mixin
/// [SeCierraAlCambiarLaDireccion] y quien la abre no pueden separarse por descuido.
Future<ContratoGuardado?> abrirAsistenteDeContrato(
  BuildContext context, {
  required ContratosRepositorioHttp repositorio,
  required CondicionesRepositorioHttp condiciones,
  required PuestosRepositorioHttp puestos,
  required AreasRepositorioHttp areas,
  required String empresaId,
  required String clienteId,
  required GuardiaDeSalida guardia,
  required DiaDeNegocio hoy,
  required List<ServicioParaCubrir> serviciosDelCliente,
}) => showDialog<ContratoGuardado>(
  context: context,
  // UN CLIC FUERA NO TIRA CUATRO PASOS.
  barrierDismissible: false,
  builder: (_) => AsistenteDeContrato(
    repositorio: repositorio,
    condiciones: condiciones,
    puestos: puestos,
    areas: areas,
    empresaId: empresaId,
    clienteId: clienteId,
    guardia: guardia,
    hoy: hoy,
    serviciosDelCliente: serviciosDelCliente,
  ),
);

/// **El contrato nuevo, en cuatro pasos y una sola petición (C7-1).**
///
/// Imágenes aprobadas por el dueño el 10 y el 11-dic-2026: el contrato, sus servicios, las
/// líneas con su precio y el resumen.
///
/// 🔑 **Todo o nada, sin perder lo capturado:** si se rechaza, el asistente sigue abierto,
/// dice en qué paso y lleva a él.
///
/// 🚫 **Escribe precios, así que exige los dos permisos.** Quien sólo administra contratos
/// captura por `PanelDeContrato`, que usa el alta suelta y no toca lo que se cobra.
class AsistenteDeContrato extends StatefulWidget {
  const AsistenteDeContrato({
    required this.repositorio,
    required this.condiciones,
    required this.puestos,
    required this.areas,
    required this.empresaId,
    required this.clienteId,
    required this.guardia,
    required this.hoy,
    required this.serviciosDelCliente,
    super.key,
  });

  final ContratosRepositorioHttp repositorio;
  final CondicionesRepositorioHttp condiciones;
  final PuestosRepositorioHttp puestos;
  final AreasRepositorioHttp areas;
  final String empresaId;
  final String clienteId;
  final GuardiaDeSalida guardia;
  final DiaDeNegocio hoy;

  /// Los servicios **activos** del cliente.
  final List<ServicioParaCubrir> serviciosDelCliente;

  @override
  State<AsistenteDeContrato> createState() => _AsistenteDeContratoState();
}

class _AsistenteDeContratoState extends State<AsistenteDeContrato>
    with
        DeclaraSuTrabajoSinGuardar<AsistenteDeContrato>,
        SeCierraAlCambiarLaDireccion<AsistenteDeContrato> {
  static const _pasos = ['El contrato', 'Sus servicios', 'Líneas y precio', 'Resumen'];

  /// A qué paso se vuelve por cada `step` del rechazo.
  static const _pasoDelRechazo = {
    'contrato': 0,
    'servicio': 1,
    'cobertura': 1,
    'linea': 2,

    // ACTIVAR SE PIDE EN EL RESUMEN, y lo que lo impide puede ser una fecha del paso 1 o un
    // servicio del 2: no se adivina cuál, se queda aquí y se dice.
    'activacion': 3,
  };

  late final _captura = CapturaDelContrato(hoy: widget.hoy);

  /// Cada servicio que alguna vez se marcó, **con sus líneas**: desmarcarlo por error y
  /// volver a marcarlo no tira lo capturado.
  final _porServicio = <String, CapturaDeServicio>{};

  final _titulo = TextEditingController();
  final _diasDeAviso = TextEditingController();
  final _observaciones = TextEditingController();

  Leido<Puesto> _puestos = const Leido.datos([]);
  Leido<ModalidadDeTurno> _turnos = const Leido.datos([]);
  final _lineasQueYaTiene = <String, Leido<String>>{};

  /// Con los catálogos en camino, una lista vacía **no** es «no hay turnos».
  bool _cargandoCatalogos = true;

  int _paso = 0;
  bool _guardando = false;

  String? _rechazo;
  int? _pasoConError;
  String? _piezaConError;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'el contrato nuevo';

  @override
  bool get hayCambiosSinGuardar =>
      _titulo.text.trim().isNotEmpty ||
      _diasDeAviso.text.trim().isNotEmpty ||
      _observaciones.text.trim().isNotEmpty ||
      _captura.firma != null ||
      _captura.inicio != null ||
      _captura.fin != null ||
      _captura.renovacionAutomatica ||
      _captura.servicios.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _cargarCatalogos();
  }

  @override
  void dispose() {
    for (final c in [_titulo, _diasDeAviso, _observaciones]) {
      c.dispose();
    }

    super.dispose();
  }

  Future<void> _reintentarCatalogos() async {
    setState(() => _cargandoCatalogos = true);

    await _cargarCatalogos();
  }

  Future<void> _cargarCatalogos() async {
    final (turnos, puestos) = await (
      widget.condiciones.modalidades(widget.empresaId),
      widget.puestos.listar(widget.empresaId),
    ).wait;

    if (!mounted) return;

    setState(() {
      _cargandoCatalogos = false;
      _turnos = leido(turnos);
      _puestos = leido(puestos, permiso: 'Organización');
    });
  }

  /// Qué cobra ya cada servicio elegido, **para no capturarlo dos veces**.
  Future<void> _cargarLoQueYaTiene() async {
    final porLeer = [
      for (final s in _captura.servicios)
        if (s.servicioId case final id?)
          if (_lineasQueYaTiene[id]?.sePudo != true) id,
    ];

    await Future.wait([
      for (final id in porLeer)
        () async {
          final lineas = leido(
            await widget.condiciones.lineas(
              empresaId: widget.empresaId,
              servicioId: id,
            ),
          );

          if (!mounted) return;

          setState(() {
            _lineasQueYaTiene[id] = lineas.sePudo
                ? Leido.datos([
                    for (final l in lineas.filas)
                      if (l.estaActiva) l.nombre,
                  ])
                : Leido.noSePudo(lineas.noSePudo!);
          });
        }(),
    ]);
  }

  // =========================================================================
  // Moverse entre pasos
  // =========================================================================

  /// Qué impide salir del paso en que se está.
  ///
  /// ⚠️ **El paso 3 vuelve a mirar el contrato:** con la primera línea el primer día de
  /// vigencia pasa a ser obligatorio, y el paso 1 ya quedó atrás.
  List<String> get _loQueFalta => switch (_paso) {
    0 => _captura.faltaEnElContrato(),
    1 => const [],
    2 => [..._captura.faltaEnElContrato(), ..._captura.faltaEnLasLineas()],
    3 => const [],
    _ => throw StateError('Paso desconocido del asistente: $_paso.'),
  };

  Future<void> _siguiente() async {
    if (_loQueFalta.isNotEmpty) return;

    if (_paso == 2 && !await _confirmarCantidades()) return;
    if (!mounted) return;

    _irA(_paso + 1);
  }

  void _irA(int paso) {
    setState(() => _paso = paso);

    if (paso == 2) _cargarLoQueYaTiene();
  }

  /// La pregunta de las cantidades grandes (dueño, 18-nov-2026), **con su total dentro**.
  Future<bool> _confirmarCantidades() async {
    for (final servicio in _captura.servicios) {
      for (final linea in servicio.lineas) {
        final cantidad = linea.cantidad ?? 0;
        if (cantidad < CapturaDeLinea.cantidadQueConfirma) continue;

        final seguro = await RisegDialog.showConfirmation(
          context: context,
          title: '¿$cantidad en una sola línea?',
          message:
              '«${linea.nombre.trim()}» cobraría '
              '${dineroEnPantalla(linea.importeMenores ?? 0, 'MXN')} al mes. Revisa la '
              'cantidad y el precio antes de seguir.',
          confirmLabel: 'Sí, es correcto',
          cancelLabel: 'Volver a revisar',
        );

        if (seguro != true || !mounted) return false;
      }
    }

    return true;
  }

  Future<void> _cancelar() async {
    if (hayCambiosSinGuardar) {
      final salir = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Salir sin guardar?',
        message: 'Se pierde lo capturado en los cuatro pasos.',
        confirmLabel: 'Salir sin guardar',
        cancelLabel: 'Seguir capturando',
        destructive: true,
      );

      if (salir != true || !mounted) return;
    }

    Navigator.of(context).pop();
  }

  // =========================================================================
  // Guardar
  // =========================================================================

  Future<void> _guardar({required bool activar}) async {
    if (activar ? !_captura.puedeActivar : !_captura.puedeGuardar) return;

    setState(() {
      _guardando = true;
      _rechazo = null;
      _pasoConError = null;
      _piezaConError = null;
    });

    final escrito = await widget.repositorio.altaCompleta(
      empresaId: widget.empresaId,
      clienteId: widget.clienteId,
      titulo: _captura.titulo.trim(),
      firma: _captura.firma,
      inicio: _captura.inicio,
      fin: _captura.fin,
      diasDeAviso: _captura.diasDeAviso,
      renovacionAutomatica: _captura.renovacionAutomatica,
      observaciones: _observaciones.text.trim(),
      servicios: _captura.aServicios(),
      activar: activar,
    );

    if (!mounted) return;

    escrito.when(
      ok: (alta) =>
          Navigator.of(context).pop(ContratoGuardado(contrato: alta.contrato)),
      failure: (f) => setState(() {
        _guardando = false;
        _rechazo = f.message;

        // 🚫 UN PASO QUE ESTA VERSIÓN NO CONOZCA NO SE INVENTA: queda el mensaje a secas.
        if (f is ApiHttpFailure) {
          _pasoConError = _pasoDelRechazo[f.extra['step']];

          final pieza = f.extra['piece'];
          _piezaConError = pieza is String && pieza.trim().isNotEmpty ? pieza : null;
        }
      }),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ventana = MediaQuery.sizeOf(context);

    return Dialog(
      backgroundColor: colors.surfaceSunken,
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: SizedBox(
        // EL PASO 3 NECESITA LA REJILLA ENTERA; los otros tres se leen mejor angostos.
        width: math.min(ventana.width, _paso == 2 ? 1320 : 760),
        height: math.min(ventana.height, 760),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                switch (_paso) {
                  0 => 'Contrato nuevo',
                  1 => '¿Qué servicios cubre?',
                  2 => 'Qué se cobra en cada servicio',
                  _ => _rechazo == null ? 'Qué va a pasar al guardar' : 'No se guardó nada',
                },
                style: AppTypography.heading2,
              ),
              const SizedBox(height: AppSpacing.sm),
              _indicador(),
              const Divider(height: AppSpacing.xl),
              Expanded(
                child: SingleChildScrollView(
                  // CADA PASO CON SU DESPLAZAMIENTO: sin la llave, el paso 2 se abriría a
                  // media altura si el 1 se dejó abajo.
                  key: ValueKey('paso-$_paso'),
                  child: switch (_paso) {
                    0 => _pasoDelContrato(),
                    1 => _pasoDeServicios(),
                    2 => PasoDeLineas(
                      servicios: _captura.servicios,
                      puestos: _puestos,
                      turnos: _turnos,
                      lineasQueYaTiene: _lineasQueYaTiene,
                      habilitado: !_guardando,
                      alCambiar: () => setState(() {}),
                      alReintentar: _cargandoCatalogos ? null : _reintentarCatalogos,
                      alCrearPuesto: _puestos.sePudo ? _crearPuesto : null,
                      alAgregarTurnos: _cargandoCatalogos ? null : _agregarTurnos,
                    ),
                    _ => _pasoDelResumen(),
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _pie(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _indicador() {
    final colors = context.colors;

    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: [
        for (final (i, nombre) in _pasos.indexed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                i == _pasoConError
                    ? Icons.error
                    : i < _paso
                    ? Icons.check_circle
                    : i == _paso
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
                color: i == _pasoConError
                    ? colors.error
                    : i < _paso
                    ? colors.success
                    : i == _paso
                    ? colors.accent
                    : colors.textMuted,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                '${i + 1}. $nombre',
                style: (i == _paso ? AppTypography.bodyStrong : AppTypography.body)
                    .copyWith(
                      color: i == _paso ? colors.textPrimary : colors.textMuted,
                    ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _pie() {
    final colors = context.colors;
    final falta = _loQueFalta;

    // EN EL PASO 1 NO SE REGAÑA A QUIEN ACABA DE ABRIR; en los demás ya se capturó algo.
    final seDice = falta.isNotEmpty && (_paso > 0 || hayCambiosSinGuardar);

    final paraActivar = _paso == 3 ? _captura.faltaParaActivar() : const <String>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (seDice)
          Text(
            falta.first,
            style: AppTypography.caption.copyWith(color: colors.warning),
          )
        else if (paraActivar.isNotEmpty)
          Text(
            paraActivar.first,
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        const SizedBox(height: AppSpacing.xs),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                [
                  'Paso ${_paso + 1} de ${_pasos.length}',
                  if (_paso == 1) _cuantosServicios,
                  if (_paso == 2) ...[_cuantasLineas, ..._totalesEnPantalla],
                ].join(' · '),
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
              _botones(puedeSeguir: falta.isEmpty),
            ],
          ),
        ),
      ],
    );
  }

  Widget _botones({required bool puedeSeguir}) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.xs,
    children: [
      RisegButton(
        label: 'Cancelar',
        variant: RisegButtonVariant.ghost,
        onPressed: _guardando ? null : _cancelar,
      ),
      if (_paso > 0)
        RisegButton(
          label: 'Atrás',
          variant: RisegButtonVariant.secondary,
          onPressed: _guardando ? null : () => _irA(_paso - 1),
        ),
      if (_paso < 3)
        RisegButton(
          label: 'Siguiente: ${_pasos[_paso + 1].toLowerCase()}',
          onPressed: puedeSeguir ? _siguiente : null,
        )
      else ...[
        RisegButton(
          label: 'Guardar como borrador',
          variant: RisegButtonVariant.secondary,
          onPressed: _guardando || !_captura.puedeGuardar
              ? null
              : () => _guardar(activar: false),
        ),
        RisegButton(
          label: 'Guardar y activar',
          loading: _guardando,
          onPressed: _guardando || !_captura.puedeActivar
              ? null
              : () => _guardar(activar: true),
        ),
      ],
    ],
  );

  String get _cuantosServicios => switch (_captura.servicios.length) {
    0 => 'ningún servicio elegido',
    1 => '1 servicio elegido',
    final n => '$n servicios elegidos',
  };

  String get _cuantasLineas => switch (_captura.cuantasLineas) {
    0 => 'ninguna línea',
    1 => '1 línea',
    final n => '$n líneas',
  };

  /// Uno por cada IVA: nunca se suman entre sí.
  List<String> get _totalesEnPantalla => [
    for (final MapEntry(key: iva, value: menores) in _captura.totales.entries)
      '${dineroEnPantalla(menores, 'MXN')} al mes ${switch (iva) {
        TratamientoDeIva.masIva => 'más IVA',
        TratamientoDeIva.ivaIncluido => 'con IVA incluido',
        TratamientoDeIva.noAplica => 'sin IVA',
      }}',
  ];

  // --- Paso 1 --------------------------------------------------------------

  static DiaDeNegocio _dia(DateTime d) => DiaDeNegocio.deFechaLocal(d);

  Widget _pasoDelContrato() {
    final inicio = _captura.inicio;
    final fin = _captura.fin;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RisegTextField(
          label: 'Título del contrato',
          controller: _titulo,
          autofocus: true,
          helperText: 'Cómo se reconoce este papel: «Vigilancia intramuros 2027».',
          onChanged: (t) => setState(() => _captura.titulo = t),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (final (etiqueta, valor, ayuda, poner, limpiar) in [
              (
                'Fecha de firma',
                _captura.firma,
                'Hace falta para activarlo.',
                (DiaDeNegocio d) => _captura.firma = d,
                () => _captura.firma = null,
              ),
              (
                'Primer día de vigencia',
                inicio,
                'Los precios cobran desde este día.',
                (DiaDeNegocio d) => _captura.inicio = d,
                () => _captura.inicio = null,
              ),
              (
                'Último día de vigencia',
                fin,
                'Déjalo vacío si no tiene término.',
                (DiaDeNegocio d) => _captura.fin = d,
                () => _captura.fin = null,
              ),
            ])
              SizedBox(
                width: 224,
                child: RisegDateField(
                  label: etiqueta,
                  value: valor?.comoFechaLocal,
                  helperText: ayuda,
                  onChanged: (v) => setState(() => poner(_dia(v))),
                  alLimpiar: () => setState(limpiar),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        RisegTextField(
          label: 'Plazo de aviso pactado, en días',
          controller: _diasDeAviso,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          helperText:
              'Opcional. Con cuántos días de antelación hay que avisar si no se renueva.',
          onChanged: (t) => setState(() => _captura.diasDeAviso = int.tryParse(t)),
        ),
        const SizedBox(height: AppSpacing.md),
        RisegCheckbox(
          label: 'Se renueva automáticamente',
          value: _captura.renovacionAutomatica,
          onChanged: (v) => setState(() => _captura.renovacionAutomatica = v),
        ),
        const SizedBox(height: AppSpacing.md),
        RisegTextField(
          label: 'Observaciones',
          controller: _observaciones,
          maxLines: 3,
          helperText: 'Opcional.',
          onChanged: (t) => setState(() => _captura.observaciones = t),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Es un contrato nuevo: no renueva a ninguno. Para renovar, entra por «Renovar» en '
          'el contrato que se acaba.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    );
  }

  // --- Paso 2 --------------------------------------------------------------

  void _elegir(ServicioParaCubrir servicio, bool puesto) => setState(() {
    if (puesto) {
      _porServicio.putIfAbsent(
        servicio.id,
        () => CapturaDeServicio.existente(
          servicioId: servicio.id,
          etiqueta: '${servicio.codigo} · ${servicio.nombre}',
        ),
      );
    }

    final elegidos = {
      for (final s in _captura.servicios) s.servicioId,
      if (puesto) servicio.id,
    };
    if (!puesto) elegidos.remove(servicio.id);

    // EN EL ORDEN DE LA LISTA y no en el de los clics: es el que se ve en los tres pasos.
    _captura.servicios
      ..clear()
      ..addAll([
        for (final s in widget.serviciosDelCliente)
          if (elegidos.contains(s.id)) _porServicio[s.id]!,
      ]);
  });

  Widget _pasoDeServicios() {
    final colors = context.colors;
    final elegidos = {for (final s in _captura.servicios) s.servicioId};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Servicios activos de este cliente', style: AppTypography.bodyStrong),
        const SizedBox(height: AppSpacing.sm),
        if (widget.serviciosDelCliente.isEmpty)
          Text(
            'Este cliente no tiene servicios activos. Puedes guardar el contrato y cubrirlos '
            'después.',
            style: AppTypography.body.copyWith(color: colors.textMuted),
          )
        else
          for (final s in widget.serviciosDelCliente)
            RisegCheckbox(
              label: '${s.codigo} · ${s.nombre}',
              value: elegidos.contains(s.id),
              onChanged: (v) => _elegir(s, v),
            ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Opcional. Un servicio puede estar cubierto por varios contratos seguidos; lo que no '
          'se puede es que dos contratos con fechas que se encimen cubran el mismo servicio.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }

  // --- Paso 3 --------------------------------------------------------------

  Future<Puesto?> _crearPuesto() async {
    final puesto = await mostrarPuestoRapido(
      context,
      empresaId: widget.empresaId,
      areas: widget.areas,
      puestos: widget.puestos,
      guardia: widget.guardia,
    );

    if (puesto == null || !mounted) return null;

    setState(() => _puestos = Leido.datos([..._puestos.filas, puesto]));

    return puesto;
  }

  Future<void> _agregarTurnos() async {
    final turnos = await widget.condiciones.agregarModalidadesRecomendadas(
      widget.empresaId,
    );

    if (!mounted) return;

    setState(() => _turnos = leido(turnos));
  }

  // --- Paso 4 --------------------------------------------------------------

  Widget _pasoDelResumen() {
    final colors = context.colors;
    final inicio = _captura.inicio;
    final fin = _captura.fin;
    final aviso = _captura.diasDeAviso;

    final vigencia = switch ((inicio, fin)) {
      (final i?, final f?) =>
        'del ${fechaDeNegocioCorta(i)} al ${fechaDeNegocioCorta(f)}',
      (final i?, null) => 'desde el ${fechaDeNegocioCorta(i)}, sin término',
      (null, _) => 'sin primer día de vigencia todavía',
    };

    final puntos = [
      'Se crea «${_captura.titulo.trim()}», $vigencia'
          '${aviso == null ? '' : ', con $aviso días de aviso'}.',
      if (!_captura.noCubreNada)
        'Cubre ${[for (final s in _captura.servicios) s.etiqueta].join('; ')}.',
      if (_captura.cobraAlgo && inicio != null)
        'Se crean con su precio: $_cuantasLineas desde el ${fechaDeNegocioCorta(inicio)}, '
            '${_totalesEnPantalla.join(' y ')}.',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_rechazo case final rechazo?) ...[
          _cajaDelRechazo(rechazo),
          const SizedBox(height: AppSpacing.md),
        ],
        for (final (i, punto) in puntos.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text('${i + 1}. $punto', style: AppTypography.body),
          ),
        // SE AVISA SIN BLOQUEAR (dueño, 11-dic-2026).
        if (_captura.noCubreNada) ...[
          const CajaDeAviso(
            mensaje:
                'Este contrato no cubre ningún servicio: no cobrará nada hasta que lo '
                'vincules.',
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        const Text(
          'Todo o nada: si algo falla, no se guarda nada y lo capturado sigue aquí.',
          style: AppTypography.bodyStrong,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '«Guardar como borrador» deja el contrato sin entrar en vigor hasta que alguien lo '
          'active. «Guardar y activar» lo deja activo, con su vigencia.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
        // 🚫 LA IMAGEN DECÍA «no rige NI COBRA» Y NO ES VERDAD (comprobado el 14-dic-2026): el
        // importe contratado suma las condiciones de cada línea por su fecha y no mira el
        // estado del contrato. Se dice lo que pasa; si un borrador no debe contar, es una
        // decisión de dinero del dueño y su arreglo no está en esta pantalla.
        if (_captura.cobraAlgo && inicio != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'En los dos casos las líneas quedan con su precio desde el '
            '${fechaDeNegocioCorta(inicio)}, también si el contrato se queda en borrador.',
            style: AppTypography.caption.copyWith(color: colors.warning),
          ),
        ],
      ],
    );
  }

  Widget _cajaDelRechazo(String rechazo) {
    final colors = context.colors;
    final paso = _pasoConError;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.errorBg,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (paso != null)
            Text(
              paso == 3
                  ? 'Lo que no se pudo fue activarlo. Revisa sus fechas y sus servicios.'
                  : 'Hay que corregir el paso ${paso + 1} · «${_pasos[paso]}»'
                        '${_piezaConError == null ? '' : ', en «$_piezaConError»'}.',
              style: AppTypography.bodyStrong.copyWith(color: colors.error),
            ),
          Text(rechazo, style: AppTypography.body),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Nada de lo que capturaste se perdió.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
          if (paso != null && paso < 3) ...[
            const SizedBox(height: AppSpacing.sm),
            RisegButton(
              label: 'Ir al paso ${paso + 1} y corregirlo',
              variant: RisegButtonVariant.danger,
              size: RisegButtonSize.compact,
              onPressed: () => _irA(paso),
            ),
          ],
        ],
      ),
    );
  }
}

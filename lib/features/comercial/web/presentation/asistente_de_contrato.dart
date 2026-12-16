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
import '../datos/clientes_repositorio_http.dart';
import '../datos/cobro_repositorio_http.dart';
import '../datos/condiciones_repositorio_http.dart';
import '../datos/contratos_repositorio_http.dart';
import '../datos/servicios_repositorio_http.dart';
import '../modelos/condicion_comercial.dart';
import '../modelos/contrato.dart';
import 'caja_de_aviso.dart';
import 'captura_del_cobro.dart';
import 'captura_del_contrato.dart';
import 'cobertura_del_asistente.dart';
import 'cobro_de_servicio_nuevo.dart';
import 'dialogo_de_cobro.dart';
import 'dialogo_de_servicio_nuevo.dart';
import 'lineas_del_asistente.dart';
import 'panel_de_contrato.dart' show ContratoGuardado, ServicioParaCubrir;
import 'renglones_de_renovacion.dart';
import 'renovacion_del_asistente.dart';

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
  required ServiciosRepositorioHttp servicios,
  required ClientesRepositorioHttp clientes,
  required CobroRepositorioHttp cobro,
  required bool puedeCapturarCobro,
  required String empresaId,
  required String clienteId,
  required GuardiaDeSalida guardia,
  required DiaDeNegocio hoy,
  required List<ServicioParaCubrir> serviciosDelCliente,
  Contrato? renuevaA,
  Set<String> cubriaElAnterior = const {},
  Map<String, DiaDeNegocio> inicioDeLosServicios = const {},
}) => showDialog<ContratoGuardado>(
  context: context,
  // UN CLIC FUERA NO TIRA CUATRO PASOS.
  barrierDismissible: false,
  builder: (_) => AsistenteDeContrato(
    renuevaA: renuevaA,
    cubriaElAnterior: cubriaElAnterior,
    inicioDeLosServicios: inicioDeLosServicios,
    repositorio: repositorio,
    condiciones: condiciones,
    puestos: puestos,
    areas: areas,
    servicios: servicios,
    clientes: clientes,
    cobro: cobro,
    puedeCapturarCobro: puedeCapturarCobro,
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
    required this.servicios,
    required this.clientes,
    required this.cobro,
    required this.puedeCapturarCobro,
    required this.empresaId,
    required this.clienteId,
    required this.guardia,
    required this.hoy,
    required this.serviciosDelCliente,
    this.renuevaA,
    this.cubriaElAnterior = const {},
    this.inicioDeLosServicios = const {},
    super.key,
  });

  /// **El primer día de cada servicio que ya existe**, por su id (hueco C de C7-1). Con
  /// él, el paso 3 avisa **antes de guardar** si el contrato empieza antes que el servicio,
  /// en vez de enterarse por el rechazo del servidor. Un servicio ausente no se revisa aquí.
  final Map<String, DiaDeNegocio> inicioDeLosServicios;

  /// **C7-2 · El contrato que se renueva**, o nulo si es un contrato nuevo. Con él, el
  /// asistente nace con sus datos copiados —salvo las fechas—, sus servicios marcados, y
  /// en el paso 3 pregunta qué pasa con cada línea que ya cobraba.
  final Contrato? renuevaA;

  /// Los servicios que [renuevaA] cubría, para marcarlos desde el principio.
  final Set<String> cubriaElAnterior;

  final ContratosRepositorioHttp repositorio;
  final CondicionesRepositorioHttp condiciones;
  final PuestosRepositorioHttp puestos;
  final AreasRepositorioHttp areas;

  /// Para los tipos de servicio del **servicio nuevo** del paso 2.
  final ServiciosRepositorioHttp servicios;

  /// Para decir **cómo se cobra** cada servicio nuevo (Cobranza F1): sus razones sociales,
  /// contactos y portales son del cliente.
  final ClientesRepositorioHttp clientes;
  final CobroRepositorioHttp cobro;

  /// Sin él no se ofrece agregar un servicio nuevo: no podría guardarse.
  final bool puedeCapturarCobro;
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
  static const _pasos = [
    'El contrato',
    'Sus servicios',
    'Líneas, precio y cobro',
    'Resumen',
  ];

  /// A qué paso se vuelve por cada `step` del rechazo.
  static const _pasoDelRechazo = {
    'contrato': 0,
    'servicio': 1,
    'cobertura': 1,
    'linea': 2,
    'cobro': 2,

    // ACTIVAR SE PIDE EN EL RESUMEN, y lo que lo impide puede ser una fecha del paso 1 o un
    // servicio del 2: no se adivina cuál, se queda aquí y se dice.
    'activacion': 3,
  };

  late final _captura = CapturaDelContrato(hoy: widget.hoy);

  /// Cada servicio que alguna vez se marcó, **con sus líneas**: desmarcarlo por error y
  /// volver a marcarlo no tira lo capturado.
  final _porServicio = <String, CapturaDeServicio>{};

  /// Los servicios que **nacen con este contrato**, en el orden en que se agregaron.
  final _nuevos = <CapturaDeServicio>[];

  /// Los contratos del cliente. **Nulo es «todavía no se leen»**.
  Leido<Contrato>? _contratosDelCliente;

  /// Qué servicios cubre cada contrato que importa, por su id.
  final _vinculosPorContrato = <String, Leido<VinculoDeServicio>>{};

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

  // =========================================================================
  // C7-2 · Renovar con el mismo asistente
  // =========================================================================

  /// Lo decidido de las líneas que ya cobran. Sólo se usa al renovar.
  final _renovacion = RenovacionDeLineas();

  bool get _esRenovacion => widget.renuevaA != null;

  /// Cómo estaba todo al abrir, para no preguntar «¿salir sin guardar?» a quien abre una
  /// renovación —que nace llena— y la cierra sin tocar nada.
  late final String _huellaInicial;

  String get _huella => [
    _titulo.text.trim(),
    _diasDeAviso.text.trim(),
    _observaciones.text.trim(),
    _captura.firma,
    _captura.inicio,
    _captura.fin,
    _captura.renovacionAutomatica,
    ([..._existentesElegidos]..sort()).join(','),
  ].join('|');

  /// **Hasta qué día cobra el anterior**: su fin, o el día antes del nuevo si éste empieza
  /// antes —entonces la activación lo acorta con un convenio—. Nulo si no se sabe.
  DiaDeNegocio? get _ultimoDiaDelAnterior {
    final fin = widget.renuevaA?.finEfectivo ?? widget.renuevaA?.finPactado;
    final inicio = _captura.inicio;

    if (inicio == null) return fin;
    if (fin != null && fin.diasDesde(inicio) < 0) return fin;

    return inicio.masDias(-1);
  }

  /// 🚫 **La renovación tiene que empezar después de que empezó el anterior** (ronda del
  /// dueño, 15-dic-2026): si no, «acortarlo» lo dejaría terminando antes de haber empezado.
  bool get _empiezaAntesQueElAnterior {
    final desde = widget.renuevaA?.inicio;
    final inicio = _captura.inicio;

    return desde != null && inicio != null && inicio.diasDesde(desde) < 1;
  }

  List<String> _faltaContraElAnterior() {
    if (!_empiezaAntesQueElAnterior) return const [];

    final anterior = widget.renuevaA!;
    final desde = anterior.inicio!;

    return [
      'El primer día de vigencia tiene que ser después del '
          '${fechaDeNegocioCorta(desde)}, cuando empezó ${anterior.codigo}: el primero '
          'posible es el ${fechaDeNegocioCorta(desde.masDias(1))}.',
    ];
  }

  /// Los servicios que el anterior cubría y **se quitaron**: no se renuevan.
  List<ServicioParaCubrir> get _noSeRenuevan => [
    for (final s in widget.serviciosDelCliente)
      if (widget.cubriaElAnterior.contains(s.id) && !_existentesElegidos.contains(s.id)) s,
  ];

  /// **El último día propuesto: igual de largo que el anterior**, contado en calendario
  /// —del 1-ene al 31-dic propone otra vez un año—. Se puede cambiar.
  static DiaDeNegocio? _finPropuesto(Contrato anterior, DiaDeNegocio inicio) {
    final desde = anterior.inicio;
    final hasta = anterior.finPactado;

    if (desde == null || hasta == null) return null;

    return DiaDeNegocio.deFechaLocal(
      DateTime(
        inicio.anio + (hasta.anio - desde.anio),
        inicio.mes + (hasta.mes - desde.mes),
        inicio.dia + (hasta.dia - desde.dia),
      ),
    );
  }

  @override
  String get queSePierde => _esRenovacion
      ? 'la renovación de ${widget.renuevaA!.codigo}'
      : 'el contrato nuevo';

  @override
  bool get hayCambiosSinGuardar => _esRenovacion
      ? _huella != _huellaInicial ||
            _nuevos.isNotEmpty ||
            _captura.cuantasLineas > 0 ||
            _renovacion.huboAjuste != null ||
            _renovacion.decisiones.isNotEmpty
      : _titulo.text.trim().isNotEmpty ||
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

    if (widget.renuevaA case final anterior?) {
      // LO DE ESTE PASO VIENE COPIADO DEL ANTERIOR, SALVO LAS FECHAS (pantalla aprobada).
      // 🚫 La firma NO se copia ni se inventa: es un hecho, y se captura cuando ocurre.
      _titulo.text = anterior.titulo;
      _diasDeAviso.text = anterior.diasDeAviso?.toString() ?? '';
      _observaciones.text = anterior.observaciones ?? '';
      _captura
        ..titulo = anterior.titulo
        ..diasDeAviso = anterior.diasDeAviso
        ..observaciones = anterior.observaciones
        ..renovacionAutomatica = anterior.renovacionAutomatica;

      // EL PRIMER DÍA, EL SIGUIENTE AL ÚLTIMO DEL ANTERIOR: así van seguidos y el anterior
      // no cambia. Se puede cambiar.
      if ((anterior.finEfectivo ?? anterior.finPactado) case final fin?) {
        final inicio = fin.masDias(1);

        _captura
          ..inicio = inicio
          ..fin = _finPropuesto(anterior, inicio);
      }

      // LOS QUE CUBRÍA, YA MARCADOS: quitar uno es no renovarlo.
      for (final s in widget.serviciosDelCliente) {
        if (!widget.cubriaElAnterior.contains(s.id)) continue;

        _porServicio[s.id] = CapturaDeServicio.existente(
          servicioId: s.id,
          etiqueta: '${s.codigo} · ${s.nombre}',
          inicioDelServicio: widget.inicioDeLosServicios[s.id],
        );
      }

      _reordenar(widget.cubriaElAnterior);
    }

    _huellaInicial = _huella;
    _cargarCatalogos();
  }

  /// **Lee lo que cobra cada servicio elegido** el día del cierre —el anterior al primer
  /// día—. Se vuelve a leer si el primer día cambió: lo que cobraba ese día es otra pregunta.
  Future<void> _cargarLoQueCobra() async {
    final inicio = _captura.inicio;
    _renovacion.arranque = inicio;

    final porLeer = [
      for (final id in {..._existentesElegidos, ...widget.cubriaElAnterior})
        if (_renovacion.porServicio[id]?.sePudo != true ||
            _renovacion.leidasPara[id] != inicio)
          id,
    ];

    setState(() {
      for (final id in porLeer) {
        _renovacion.porServicio.remove(id);
      }
    });

    await Future.wait([
      for (final id in porLeer)
        () async {
          final renglones = await renglonesDeRenovacion(
            condiciones: widget.condiciones,
            empresaId: widget.empresaId,
            servicioId: id,
            ultimaComoReferencia: false,
            diaDelCierre: inicio?.masDias(-1),
          );

          if (!mounted) return;

          setState(() {
            _renovacion.leidasPara[id] = inicio;
            _renovacion.porServicio[id] = leido(renglones);
          });
        }(),
    ]);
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

  /// Desde qué día importa un contrato: uno que acabó antes **ni cubre hoy ni se encima**.
  DiaDeNegocio get _desdeQueImporta {
    final inicio = _captura.inicio;

    return inicio != null && inicio.diasDesde(widget.hoy) < 0 ? inicio : widget.hoy;
  }

  /// Los contratos del cliente que ocupan algún día desde [_desdeQueImporta].
  ///
  /// 🔑 **Se piden los servicios sólo de éstos**: un cliente con años de historia tendría
  /// decenas de contratos vencidos que ni cubren hoy ni se encimarían.
  List<Contrato> _queImportan(List<Contrato> contratos) => [
    for (final c in contratos)
      // 🔑 EL QUE SE RENUEVA NO ESTORBA: si el nuevo empieza antes de que termine, la
      // activación lo acorta con un convenio, y el paso 1 ya lo dice con la fecha exacta.
      if (c.id != widget.renuevaA?.id)
        if (tramoQueOcupa(c) case final tramo?)
          if (tramo.hasta == null || tramo.hasta!.diasDesde(_desdeQueImporta) >= 0) c,
  ];

  /// **Quién cubre cada servicio** (paso 2). Se lee al entrar al paso, y otra vez si se
  /// vuelve con otra fecha de inicio: sólo lo que falta.
  Future<void> _cargarCobertura() async {
    var contratos = _contratosDelCliente;

    if (contratos == null || !contratos.sePudo) {
      final leidos = leido(
        await widget.repositorio.contratos(
          empresaId: widget.empresaId,
          clienteId: widget.clienteId,
        ),
      );

      if (!mounted) return;

      setState(() => _contratosDelCliente = leidos);
      if (!leidos.sePudo) return;

      contratos = leidos;
    }

    final porLeer = [
      for (final c in _queImportan(contratos.filas))
        if (_vinculosPorContrato[c.id]?.sePudo != true) c.id,
    ];

    await Future.wait([
      for (final id in porLeer)
        () async {
          final vinculos = leido(
            await widget.repositorio.servicios(
              empresaId: widget.empresaId,
              contratoId: id,
            ),
          );

          if (!mounted) return;

          setState(() => _vinculosPorContrato[id] = vinculos);
        }(),
    ]);
  }

  /// Lo leído, junto. **Nulo mientras falte algo por llegar.**
  CoberturaDeServicios? get _cobertura {
    final contratos = _contratosDelCliente;

    if (contratos == null) return null;
    if (!contratos.sePudo) return CoberturaDeServicios.vacia();

    final porServicio = <String, List<Contrato>>{};
    var completa = true;

    for (final c in _queImportan(contratos.filas)) {
      final vinculos = _vinculosPorContrato[c.id];

      if (vinculos == null) return null;

      if (!vinculos.sePudo) {
        completa = false;
        continue;
      }

      for (final v in vinculos.filas) {
        if (v.vigente) (porServicio[v.servicioId] ??= []).add(c);
      }
    }

    return CoberturaDeServicios(porServicio, completa: completa);
  }

  Contrato? _seEncimaCon(String servicioId, CoberturaDeServicios? cobertura) =>
      cobertura?.conQuienSeEncima(
        servicioId,
        inicio: _captura.inicio,
        fin: _captura.fin,
      );

  /// «del 1/ene/2026 al 31/dic/2026» o «desde el 1/ene/2026, sin término».
  static String _vigenciaDe(Contrato contrato) {
    final tramo = tramoQueOcupa(contrato);

    if (tramo == null) return '';

    final hasta = tramo.hasta;

    return hasta == null
        ? 'desde el ${fechaDeNegocioCorta(tramo.desde)}, sin término'
        : 'del ${fechaDeNegocioCorta(tramo.desde)} al ${fechaDeNegocioCorta(hasta)}';
  }

  /// 🚫 **Lo que no deja salir del paso 2:** un servicio marcado que ya está en otro
  /// contrato cuyas fechas se enciman. Pasa si alguien volvió al paso 1 y movió las fechas.
  List<String> _encimados() {
    final cobertura = _cobertura;

    return [
      for (final s in _captura.servicios)
        if (s.servicioId case final id?)
          if (_seEncimaCon(id, cobertura) case final otro?)
            '«${s.etiqueta}» ya está en ${otro.codigo} ${_vigenciaDe(otro)}, y se encima con '
                'las fechas de este contrato: quítalo, o cambia las fechas en el paso 1.',
    ];
  }

  // =========================================================================
  // Moverse entre pasos
  // =========================================================================

  /// Qué impide salir del paso en que se está.
  ///
  /// ⚠️ **El paso 3 vuelve a mirar el contrato:** con la primera línea el primer día de
  /// vigencia pasa a ser obligatorio, y el paso 1 ya quedó atrás.
  List<String> get _loQueFalta => switch (_paso) {
    0 => [..._captura.faltaEnElContrato(), ..._faltaContraElAnterior()],
    1 => _encimados(),
    2 => [
      ..._captura.faltaEnElContrato(),
      ..._faltaContraElAnterior(),
      ..._captura.faltaEnLasLineas(),
    ],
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

    if (paso == 1) _cargarCobertura();

    // AL RENOVAR, LO QUE YA TIENE SE ENSEÑA COMPLETO —con qué pasa con cada línea— y no como
    // el aviso «ya tiene…» del alta.
    if (paso >= 1 && _esRenovacion) _cargarLoQueCobra();
    if (paso == 2 && !_esRenovacion) _cargarLoQueYaTiene();
    if (paso == 2 && _nuevos.isNotEmpty) _cargarLosCobros();
  }

  // =========================================================================
  // Cobranza F1 · Cómo se cobra cada servicio nuevo
  // =========================================================================

  /// Cómo se cobran hoy los servicios elegidos que ya existen, por su id: **para copiarlo**.
  /// Nulo es «no tiene, o no se pudo leer»: entonces no se ofrece, y se configura a mano.
  final _cobroDeLosQueYaExisten = <String, ModeloDeCobro?>{};

  Future<void> _cargarLosCobros() async {
    await Future.wait([
      for (final s in _captura.servicios)
        if (s.servicioId case final id? when !_cobroDeLosQueYaExisten.containsKey(id))
          () async {
            final leido = await widget.cobro.ver(
              empresaId: widget.empresaId,
              servicioId: id,
            );

            if (!mounted) return;

            leido.when(
              ok: (c) => setState(
                () => _cobroDeLosQueYaExisten[id] = switch (c.actual) {
                  final v? => ModeloDeCobro.deVigencia(s.etiqueta, v),
                  null => null,
                },
              ),
              failure: (_) {},
            );
          }(),
    ]);
  }

  List<ModeloDeCobro> _modelosPara(CapturaDeServicio servicio) => [
    for (final s in _captura.servicios)
      if (!identical(s, servicio))
        if (s.cobro case final cobro?)
          ModeloDeCobro(nombre: s.etiqueta, cobro: cobro)
        else if (_cobroDeLosQueYaExisten[s.servicioId] case final modelo?)
          modelo,
  ];

  Widget _comoSeCobra(CapturaDeServicio servicio) => CajaDelCobro(
    key: Key('asistente-cobro-${servicio.etiqueta}'),
    cobro: servicio.cobro,
    modelos: _modelosPara(servicio),
    alConfigurar: _guardando
        ? null
        : () => _configurarElCobro(
            servicio,
            servicio.cobro?.captura ?? CapturaDeCobro(desde: servicio.nuevo!.inicio),
          ),
    alCopiar: (modelo) {
      final copia = modelo.cobro.para(servicio.nuevo!.inicio);

      if (modelo.revisar) {
        _configurarElCobro(servicio, copia.captura);
      } else {
        setState(() => servicio.cobro = copia);
      }
    },
  );

  Future<void> _configurarElCobro(
    CapturaDeServicio servicio,
    CapturaDeCobro inicial,
  ) async {
    final listo = await mostrarDialogoDeCobro(
      context,
      cobro: widget.cobro,
      clientes: widget.clientes,
      empresaId: widget.empresaId,
      clienteId: widget.clienteId,
      subtitulo: '${servicio.etiqueta} · servicio nuevo',
      inicial: inicial,
      guardia: widget.guardia,
      hoy: widget.hoy,
      empiezaElServicio: servicio.nuevo!.inicio,
    );

    if (listo == null || !mounted) return;

    setState(() => servicio.cobro = listo);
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

  /// Lo que impide activar: lo del alta y, al renovar, lo de las líneas que ya cobran.
  List<String> get _faltaParaActivar => [
    ..._captura.faltaParaActivar(),
    if (_esRenovacion) ..._renovacion.faltaParaActivar(_captura.servicios),
  ];

  bool get _puedeActivar => _faltaParaActivar.isEmpty;

  Future<void> _guardar({required bool activar}) async {
    if (activar ? !_puedeActivar : !_captura.puedeGuardar) return;

    setState(() {
      _guardando = true;
      _rechazo = null;
      _pasoConError = null;
      _piezaConError = null;
    });

    final escrito = switch (widget.renuevaA) {
      final anterior? => await widget.repositorio.renovacionCompleta(
        empresaId: widget.empresaId,
        contratoId: anterior.id,
        titulo: _captura.titulo.trim(),
        firma: _captura.firma,
        inicio: _captura.inicio,
        fin: _captura.fin,
        diasDeAviso: _captura.diasDeAviso,
        renovacionAutomatica: _captura.renovacionAutomatica,
        observaciones: _observaciones.text.trim(),
        servicios: _captura.aServicios(),
        precios: _renovacion.aEnviar(_captura.servicios),
        activar: activar,
      ),
      null => await widget.repositorio.altaCompleta(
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
      ),
    };

    if (!mounted) return;

    escrito.when(
      ok: (alta) => Navigator.of(context).pop(
        ContratoGuardado(
          contrato: alta.contrato,
          // LOS SERVICIOS QUE NO LLEVARON PRECIOS SE DICEN CON SU MOTIVO al cerrar, como
          // en la renovación de siempre.
          avisos: [
            // «Sin término» es lo normal y sus precios sí se renovaron: no es un error que
            // decir en rojo (ronda del dueño, 15-dic-2026).
            for (final a in alta.avisos)
              if (a.motivo != MotivoDelAvisoDeRenovacion.sinTermino)
                '${a.nombreDelServicio}: ${a.motivo?.enPantalla ?? 'no se renovó.'}',
          ],
        ),
      ),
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
                  0 => switch (widget.renuevaA) {
                    final anterior? => 'Renovar ${anterior.codigo}',
                    null => 'Contrato nuevo',
                  },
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
                      arriba: _esRenovacion && _renovacion.hayQueDecidir(_captura.servicios)
                          ? PreguntaDelAjuste(
                              renovacion: _renovacion,
                              servicios: _captura.servicios,
                              habilitado: !_guardando,
                              alCambiar: () => setState(() {}),
                            )
                          : null,
                      loQueYaCobra: _esRenovacion ? _loQueYaCobra : null,
                      comoSeCobra: _comoSeCobra,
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

    final paraActivar = _paso == 3 ? _faltaParaActivar : const <String>[];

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
                  if (_paso == 1 && _noSeRenuevan.isNotEmpty)
                    _noSeRenuevan.length == 1
                        ? '1 que venía no se renueva'
                        : '${_noSeRenuevan.length} que venían no se renuevan',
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
          onPressed: _guardando || !_puedeActivar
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

  /// Las líneas que cobrarán: las nuevas y, al renovar, las que ya cobraban y siguen.
  String get _cuantasLineas => switch (_captura.cuantasLineas +
      (_esRenovacion ? _renovacion.cuantasSiguen(_captura.servicios) : 0)) {
    0 => 'ninguna línea',
    1 => '1 línea',
    final n => '$n líneas',
  };

  /// Lo que se cobrará al mes: lo nuevo más, al renovar, lo que ya cobraba y sigue.
  Map<TratamientoDeIva, int> get _totales {
    final suma = {..._captura.totales};

    if (_esRenovacion) {
      for (final MapEntry(key: iva, value: menores)
          in _renovacion.totales(_captura.servicios).entries) {
        suma[iva] = (suma[iva] ?? 0) + menores;
      }
    }

    return suma;
  }

  /// Uno por cada IVA: nunca se suman entre sí.
  List<String> get _totalesEnPantalla => [
    for (final MapEntry(key: iva, value: menores) in _totales.entries)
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
        if (widget.renuevaA case final anterior?) ...[
          CajaDeAviso(
            key: const Key('asistente-renueva-a'),
            mensaje:
                'Renueva a ${anterior.codigo} · ${anterior.titulo}'
                '${_vigenciaDe(anterior).isEmpty ? '' : ', vigente ${_vigenciaDe(anterior)}'}.',
            tono: TonoDeAviso.info,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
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
        if (_avisoDelAnterior() case final aviso?) ...[
          const SizedBox(height: AppSpacing.sm),
          aviso,
        ],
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
          switch (widget.renuevaA) {
            final anterior? =>
              'Lo de este paso viene copiado de ${anterior.codigo}, salvo las fechas y la '
                  'firma. Todo se puede cambiar.',
            null =>
              'Es un contrato nuevo: no renueva a ninguno. Para renovar, entra por '
                  '«Capturar renovación» en el contrato que se acaba.',
          },
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    );
  }

  /// **Qué le pasa al anterior con estas fechas**, dicho con la fecha exacta (corrige H2):
  /// van seguidos y no cambia, se acorta con un convenio, o queda un hueco sin cobrar.
  Widget? _avisoDelAnterior() {
    final anterior = widget.renuevaA;
    final inicio = _captura.inicio;

    // Con un primer día imposible el aviso sería falso; lo que falta ya lo dice abajo.
    if (anterior == null || inicio == null || _empiezaAntesQueElAnterior) return null;

    final fin = anterior.finEfectivo ?? anterior.finPactado;
    final codigo = anterior.codigo;

    if (fin != null && inicio.diasDesde(fin) == 1) {
      return CajaDeAviso(
        key: const Key('asistente-van-seguidos'),
        mensaje:
            'Van seguidos: $codigo cubre hasta el ${fechaDeNegocioCorta(fin)} y éste '
            'empieza el ${fechaDeNegocioCorta(inicio)}. El anterior no cambia.',
        tono: TonoDeAviso.info,
      );
    }

    if (fin != null && inicio.diasDesde(fin) > 1) {
      return CajaDeAviso(
        key: const Key('asistente-hueco'),
        mensaje:
            'Entre el ${fechaDeNegocioCorta(fin.masDias(1))} y el '
            '${fechaDeNegocioCorta(inicio.masDias(-1))} no los cubre ninguno de los dos: '
            'esos días no se cobran.',
      );
    }

    return CajaDeAviso(
      key: const Key('asistente-se-acorta'),
      mensaje:
          'Empieza antes de que termine el anterior. Para que no se encimen, $codigo pasa a '
          'terminar el ${fechaDeNegocioCorta(inicio.masDias(-1))} en lugar '
          '${fin == null ? 'de no tener término' : 'del ${fechaDeNegocioCorta(fin)}'}, con '
          'un convenio de renovación que queda en su historial.',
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
          inicioDelServicio: widget.inicioDeLosServicios[servicio.id],
        ),
      );
    }

    final elegidos = {
      for (final s in _captura.servicios)
        if (s.servicioId case final id?) id,
      if (puesto) servicio.id,
    };
    if (!puesto) elegidos.remove(servicio.id);

    _reordenar(elegidos);
  });

  /// EN EL ORDEN DE LA LISTA y no en el de los clics: es el que se ve en los tres pasos. Los
  /// nuevos van al final, en el orden en que se agregaron.
  void _reordenar(Set<String> elegidos) => _captura.servicios
    ..clear()
    ..addAll([
      for (final s in widget.serviciosDelCliente)
        if (elegidos.contains(s.id)) _porServicio[s.id]!,
      ..._nuevos,
    ]);

  Set<String> get _existentesElegidos => {
    for (final s in _captura.servicios)
      if (s.servicioId case final id?) id,
  };

  Future<void> _agregarNuevo() async {
    final nuevo = await mostrarServicioNuevo(
      context,
      servicios: widget.servicios,
      empresaId: widget.empresaId,
      // EL PRIMER DÍA DEL CONTRATO: un servicio que empieza después dejaría sus precios
      // cobrando antes de que exista.
      inicioPropuesto: _captura.inicio ?? widget.hoy,
      guardia: widget.guardia,
    );

    if (nuevo == null || !mounted) return;

    setState(() {
      _nuevos.add(CapturaDeServicio.nuevo(nuevo));
      _reordenar(_existentesElegidos);
    });
  }

  Future<void> _quitarNuevo(CapturaDeServicio nuevo) async {
    // CON LÍNEAS SE PREGUNTA: quitarlo tira también lo capturado en el paso 3.
    if (nuevo.lineas.isNotEmpty) {
      final quitar = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Quitar «${nuevo.etiqueta}»?',
        message: 'Se pierden también sus líneas y sus precios.',
        confirmLabel: 'Quitar',
        cancelLabel: 'Dejarlo',
        destructive: true,
      );

      if (quitar != true || !mounted) return;
    }

    setState(() {
      _nuevos.remove(nuevo);
      _reordenar(_existentesElegidos);
    });
  }

  /// Bajo cada servicio: **quién lo cubre hoy**, o por qué no se puede marcar.
  String _notaDeCobertura(String servicioId, CoberturaDeServicios? cobertura) {
    if (cobertura == null) return 'Revisando qué contrato lo cubre…';

    if (_seEncimaCon(servicioId, cobertura) case final otro?) {
      return 'No se puede con estas fechas: ${otro.codigo} lo cubre ${_vigenciaDe(otro)}, '
          'y se encimarían.';
    }

    if (cobertura.quienLoCubreHoy(servicioId, widget.hoy) case final hoy?) {
      final hasta = tramoQueOcupa(hoy)?.hasta;

      return 'Hoy lo cubre ${hoy.codigo}, '
          '${hasta == null ? 'sin término' : 'hasta el ${fechaDeNegocioCorta(hasta)}'}.';
    }

    if (!cobertura.completa) {
      return 'No se pudo saber qué contrato lo cubre; se revisa al activar.';
    }

    if (cobertura.quienLoCubrira(servicioId, widget.hoy) case final despues?) {
      return 'Hoy no lo cubre ningún contrato; ${despues.codigo} lo cubrirá desde el '
          '${fechaDeNegocioCorta(tramoQueOcupa(despues)!.desde)}.';
    }

    return 'Hoy no lo cubre ningún contrato.';
  }

  Widget _pasoDeServicios() {
    final colors = context.colors;
    final elegidos = _existentesElegidos;
    final cobertura = _cobertura;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Servicios activos de este cliente', style: AppTypography.bodyStrong),
        const SizedBox(height: AppSpacing.sm),
        if (widget.serviciosDelCliente.isEmpty)
          Text(
            'Este cliente no tiene servicios activos. Agrega uno nuevo aquí, o guarda el '
            'contrato y cúbrelos después.',
            style: AppTypography.body.copyWith(color: colors.textMuted),
          )
        else ...[
          if (_captura.inicio == null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                'Sin primer día de vigencia no se puede saber si se encima con otro '
                'contrato: se revisa al activarlo.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ),
          if (_contratosDelCliente case final leidos? when !leidos.sePudo)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                'No se pudo revisar qué contrato cubre cada servicio: ${leidos.noSePudo} '
                'Al activar se revisa.',
                style: AppTypography.caption.copyWith(color: colors.warning),
              ),
            ),
          if (widget.renuevaA case final anterior?) ...[
            // LOS QUE VENÍAN, ARRIBA Y MARCADOS; los demás, aparte (pantalla aprobada).
            Text(
              'Los que cubría ${anterior.codigo}',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
            for (final s in widget.serviciosDelCliente)
              if (widget.cubriaElAnterior.contains(s.id))
                _renglonDeServicio(s, elegidos.contains(s.id), cobertura),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Otros servicios activos de este cliente',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
            for (final s in widget.serviciosDelCliente)
              if (!widget.cubriaElAnterior.contains(s.id))
                _renglonDeServicio(s, elegidos.contains(s.id), cobertura),
          ] else
            for (final s in widget.serviciosDelCliente)
              _renglonDeServicio(s, elegidos.contains(s.id), cobertura),
        ],
        const SizedBox(height: AppSpacing.md),
        if (_nuevos.isNotEmpty) ...[
          const Text('Servicios nuevos', style: AppTypography.bodyStrong),
          const SizedBox(height: AppSpacing.xs),
          for (final n in _nuevos)
            Row(
              children: [
                Icon(Icons.add_business_outlined, size: 18, color: colors.accent),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    '${n.etiqueta} · se da de alta junto con el contrato',
                    style: AppTypography.body,
                  ),
                ),
                RisegButton(
                  label: 'Quitar',
                  variant: RisegButtonVariant.ghost,
                  size: RisegButtonSize.compact,
                  onPressed: () => _quitarNuevo(n),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
        RisegButton(
          label: 'Agregar un servicio nuevo',
          icon: Icons.add,
          variant: RisegButtonVariant.secondary,
          onPressed: widget.puedeCapturarCobro ? _agregarNuevo : null,
        ),
        if (!widget.puedeCapturarCobro)
          Text(
            'Para agregar un servicio nuevo hay que decir cómo se cobra, y no tienes el '
            'permiso «Configurar el cobro de un servicio».',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        const SizedBox(height: AppSpacing.md),
        Text(
          _esRenovacion
              ? 'Los que venían ya están marcados. Quitar uno es no renovarlo.'
              : 'Opcional. Un servicio puede estar cubierto por varios contratos seguidos; lo '
                    'que no se puede es que dos contratos con fechas que se encimen cubran el '
                    'mismo servicio.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }

  /// La nota de un servicio que **venía en el anterior**. 🔑 Quitarlo es no renovarlo, y eso
  /// se dice con la fecha en que deja de cobrar (regla aprobada con las pantallas de C7-2).
  String _notaDeLoQueVenia(String servicioId, bool marcado) {
    final codigo = widget.renuevaA!.codigo;

    if (!marcado) {
      final ultimo = _ultimoDiaDelAnterior;

      return ultimo == null
          ? 'Venía en $codigo · si no se renueva, sus precios dejan de cobrar cuando termine '
                'el anterior.'
          : 'Venía en $codigo · si no se renueva, sus precios dejan de cobrar el '
                '${fechaDeNegocioCorta(ultimo)}, cuando termina el anterior.';
    }

    final leido = _renovacion.porServicio[servicioId];

    if (leido == null || !leido.sePudo) return 'Venía en $codigo.';

    return switch (leido.filas.where((r) => r.vigente != null).length) {
      0 => 'Venía en $codigo · sin líneas con precio.',
      1 => 'Venía en $codigo · 1 línea con precio.',
      final n => 'Venía en $codigo · $n líneas con precio.',
    };
  }

  Widget _renglonDeServicio(
    ServicioParaCubrir servicio,
    bool marcado,
    CoberturaDeServicios? cobertura,
  ) {
    final colors = context.colors;
    final encima = _seEncimaCon(servicio.id, cobertura) != null;
    final venia = widget.cubriaElAnterior.contains(servicio.id);
    final quitado = venia && !marcado;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RisegCheckbox(
          label: '${servicio.codigo} · ${servicio.nombre}',
          value: marcado,
          // 🚫 EL QUE SE ENCIMA NO SE OFRECE; pero si ya estaba marcado, sí se puede quitar.
          enabled: !encima || marcado,
          onChanged: (v) => _elegir(servicio, v),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 40, bottom: AppSpacing.xs),
          child: Text(
            venia
                ? _notaDeLoQueVenia(servicio.id, marcado)
                : _notaDeCobertura(servicio.id, cobertura),
            style: AppTypography.caption.copyWith(
              color: encima || quitado ? colors.warning : colors.textMuted,
            ),
          ),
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

    if (_esRenovacion) return _resumenDeLaRenovacion(vigencia);

    final puntos = [
      'Se crea «${_captura.titulo.trim()}», $vigencia'
          '${aviso == null ? '' : ', con $aviso días de aviso'}.',
      if (!_captura.noCubreNada)
        'Cubre ${[for (final s in _captura.servicios) s.etiqueta].join('; ')}.',
      if (_nuevos.isNotEmpty)
        '${_nuevos.length == 1 ? 'Da de alta un servicio nuevo' : 'Da de alta ${_nuevos.length} servicios nuevos'}, '
            'con su domicilio: ${[for (final n in _nuevos) n.etiqueta].join('; ')}.',
      ..._cobrosEnElResumen,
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
          '«Guardar como borrador» no rige ni cobra hasta que alguien lo active. '
          '«Guardar y activar» lo deja activo, con su vigencia.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }

  /// **El resumen de la renovación (C7-2):** qué le pasa al anterior, cada cambio de precio,
  /// lo que no se renueva y el total desde el primer día. Pantalla aprobada el 14-dic-2026.
  Widget _resumenDeLaRenovacion(String vigencia) {
    final colors = context.colors;
    final anterior = widget.renuevaA!;
    final inicio = _captura.inicio;
    final aviso = _captura.diasDeAviso;
    final finAnterior = anterior.finEfectivo ?? anterior.finPactado;
    final ultimo = _ultimoDiaDelAnterior;
    String cuanto(int menores) => dineroEnPantalla(menores, 'MXN');

    final cambios = [
      for (final s in _captura.servicios) ...[
        for (final r in _renovacion.renglonesDe(s.servicioId))
          if (r.sePuedeRenovar)
            switch (_renovacion.decisionDe(r)) {
              null => '${s.etiqueta} · ${r.linea.nombre}: falta decir qué pasa',
              DecisionDeRenovacion.darDeBaja =>
                '${s.etiqueta} · ${r.linea.nombre}: ya no se cobra; la línea queda retirada',
              _ when _renovacion.precioDe(r) == r.vigente!.precioQueSeEdita =>
                '${s.etiqueta} · ${r.linea.nombre}: sin cambio, '
                    '${cuanto(r.vigente!.precioQueSeEdita)}',
              _ =>
                '${s.etiqueta} · ${r.linea.nombre}: ${cuanto(r.vigente!.precioQueSeEdita)} → '
                    '${cuanto(_renovacion.precioDe(r)!)}',
            },
        for (final l in s.lineas)
          '${s.etiqueta} · ${l.nombre.trim()}: nueva'
              '${l.importeMenores == null ? '' : ', ${cuanto(l.importeMenores!)} al mes'}',
      ],
    ];

    final puntos = [
      'Se crea «${_captura.titulo.trim()}», $vigencia'
          '${aviso == null ? '' : ', con $aviso días de aviso'}. Renueva a ${anterior.codigo}.',
      if (inicio != null && finAnterior != null && inicio.diasDesde(finAnterior) == 1)
        '${anterior.codigo} no cambia: termina el ${fechaDeNegocioCorta(finAnterior)}, como '
            'estaba. Van seguidos.'
      else if (inicio != null && ultimo != null && ultimo != finAnterior)
        '${anterior.codigo} pasa a terminar el ${fechaDeNegocioCorta(ultimo)}, con un convenio '
            'de renovación que queda en su historial.',
      if (!_captura.noCubreNada)
        'Cubre ${[for (final s in _captura.servicios) s.etiqueta].join('; ')}.',
      if (_nuevos.isNotEmpty)
        '${_nuevos.length == 1 ? 'Da de alta un servicio nuevo' : 'Da de alta ${_nuevos.length} servicios nuevos'}, '
            'con su domicilio: ${[for (final n in _nuevos) n.etiqueta].join('; ')}.',
      ..._cobrosEnElResumen,
      for (final s in _noSeRenuevan)
        '${s.codigo} · ${s.nombre} no se renueva: sus precios dejan de cobrar '
            '${ultimo == null ? 'cuando termine el anterior' : 'el ${fechaDeNegocioCorta(ultimo)}'}.',
      if (_totales.isNotEmpty && inicio != null)
        'Total desde el ${fechaDeNegocioCorta(inicio)}: ${_totalesEnPantalla.join(' y ')}.',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_rechazo case final rechazo?) ...[
          _cajaDelRechazo(rechazo),
          const SizedBox(height: AppSpacing.md),
        ],
        for (final (i, punto) in puntos.indexed) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text('${i + 1}. $punto', style: AppTypography.body),
          ),
          // LOS CAMBIOS DE PRECIO VAN DEBAJO DE «CUBRE», uno por línea: la que no aparece
          // no se sabría si alguien la miró.
          if (i == puntos.indexWhere((p) => p.startsWith('Cubre ')) && cambios.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.lg, bottom: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    inicio == null ? 'Al empezar:' : 'Desde el ${fechaDeNegocioCorta(inicio)}:',
                    style: AppTypography.bodyStrong,
                  ),
                  for (final c in cambios)
                    Text('· $c', style: AppTypography.body),
                ],
              ),
            ),
        ],
        const Text(
          'Todo o nada: si algo falla, no se guarda nada y lo capturado sigue aquí.',
          style: AppTypography.bodyStrong,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '«Guardar como borrador» guarda el contrato, sus servicios y las líneas nuevas, y no '
          'rige ni cobra hasta que alguien lo active; los precios de lo que ya cobraba se '
          'deciden entonces, con «Renovar». «Guardar y activar» lo deja activo con estos '
          'precios.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }

  List<String> get _cobrosEnElResumen => [
    for (final n in _nuevos)
      if (n.cobro case final cobro?) '«${n.etiqueta}» se cobra así: ${cobro.resumen}.',
  ];

  /// Las líneas que ya cobraba un servicio, en el paso 3 de la renovación.
  Widget _loQueYaCobra(CapturaDeServicio servicio) => LineasQueYaCobra(
    servicio: servicio,
    renovacion: _renovacion,
    habilitado: !_guardando,
    alCambiar: () => setState(() {}),
    alReintentar: _cargarLoQueCobra,
  );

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

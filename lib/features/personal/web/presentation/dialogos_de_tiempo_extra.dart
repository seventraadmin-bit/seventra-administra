/// **Registrar, corregir y cancelar un tiempo extra** (Personal 7C).
///
/// Las imágenes aprobadas el 17-dic-2026 son la referencia: a la izquierda, sobre el azul,
/// **cómo va a quedar**; a la derecha, lo que se captura. Registrar va en dos pasos: la
/// cobertura y el pago.
///
/// 🚫 **El servicio NUNCA viene elegido**, ni aunque haya uno solo: siempre lo elige quien
/// registra (decisión del dueño, igual que en PCR RISEG).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/modelos/finanzas.dart';
import '../../../finanzas/web/modelos/pago.dart';
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../modelos/tiempo_extra.dart';
import 'piezas_de_captura.dart';
import 'piezas_de_personal.dart';
import 'piezas_de_tiempo_extra.dart';

Future<DetalleDeTiempoExtra?> mostrarRegistrarTiempoExtra(
  BuildContext context, {
  required DondeTiempoExtra donde,
}) => mostrarCuadro(context, _TiempoExtra(donde: donde));

Future<DetalleDeTiempoExtra?> mostrarCorregirTiempoExtra(
  BuildContext context, {
  required DondeTiempoExtra donde,
  required DetalleDeTiempoExtra tiempoExtra,
}) => mostrarCuadro(context, _TiempoExtra(donde: donde, corrige: tiempoExtra));

Future<DetalleDeTiempoExtra?> mostrarCancelarTiempoExtra(
  BuildContext context, {
  required DondeTiempoExtra donde,
  required DetalleDeTiempoExtra tiempoExtra,
}) => mostrarCuadro(context, _Cancelar(donde: donde, tiempoExtra: tiempoExtra));

/// Lo que se escribe en el motivo de la cobertura: hasta 200 letras.
const notaDelOrigenMaxima = 200;

/// Los campos de la cobertura, con el nombre que les da el motor: si rechaza uno de estos,
/// se vuelve al paso 1.
const _deLaCobertura = {
  'occurredOn',
  'serviceId',
  'origin',
  'absentEmployeeId',
  'absenceReason',
  'vacancyLineId',
  'originNote',
  'coveringEmployeeId',
  'externalName',
  'shiftModalityId',
  'notes',
};

// ===========================================================================
// Un costo mientras se captura
// ===========================================================================

class _Costo {
  _Costo({
    required this.concepto,
    required this.menores,
    required this.forma,
    required this.deDondeId,
    required this.deDondeNombre,
    this.id,
  });

  factory _Costo.dePieza(PiezaDeDinero p) => _Costo(
    id: p.id,
    concepto: p.concepto,
    menores: p.importeMenores,
    forma: p.conTarjeta ? FormaDePago.tarjeta : p.forma,
    deDondeId: (p.tarjeta ?? p.cuenta)?.id ?? '',
    deDondeNombre: p.deDonde,
  );

  /// El del motor al corregir; sin él, es nuevo.
  final String? id;
  final String concepto;
  final int menores;
  final FormaDePago forma;
  final String deDondeId;
  final String deDondeNombre;

  bool get conTarjeta => forma == FormaDePago.tarjeta;

  PiezaPorGuardar get porGuardar => PiezaPorGuardar(
    id: id,
    concepto: concepto,
    importeMenores: menores,
    forma: forma,
    deDondeId: deDondeId,
  );

  String get firma => '$id|$concepto|$menores|${forma.codigo}|$deDondeId';
}

// ===========================================================================
// Registrar y corregir
// ===========================================================================

class _TiempoExtra extends StatefulWidget {
  const _TiempoExtra({required this.donde, this.corrige});

  final DondeTiempoExtra donde;

  /// Nulo al registrar.
  final DetalleDeTiempoExtra? corrige;

  @override
  State<_TiempoExtra> createState() => _TiempoExtraState();
}

class _TiempoExtraState extends State<_TiempoExtra>
    with DeclaraSuTrabajoSinGuardar<_TiempoExtra>, CuadroQueGuarda {
  DetalleDeTiempoExtra? get _antes => widget.corrige;
  TiempoExtraDeLaLista? get _fila => widget.corrige?.fila;
  bool get _corrige => _antes != null;

  final _hoy = DiaDeNegocio.hoy();

  late DiaDeNegocio? _fecha = _fila?.fecha ?? _hoy;

  /// 🚫 **NUNCA se propone**, ni aunque haya uno solo.
  late String? _servicioId = _fila?.servicio.id;

  late OrigenDeTiempoExtra? _origen = _fila?.origen;
  late String? _ausenteId = _fila?.ausente?.empleadoId;
  late MotivoDeFalta? _motivo = _fila?.motivoDeFalta;
  late String? _vacanteId = _fila?.vacante?.lineaId;
  late final _nota = TextEditingController(text: _fila?.notaDelOrigen);
  late bool _deFuera = _fila?.cubreEsExterno ?? false;
  late String? _cubreId = _fila?.cubreEsExterno ?? true ? null : _fila?.cubre.empleadoId;
  late final _externo = TextEditingController(
    text: _fila?.cubreEsExterno ?? false ? _fila?.cubre.nombre : null,
  );
  late String? _turnoId = _fila?.turno.id;
  late final _notas = TextEditingController(text: _antes?.notas);

  late final _pago = TextEditingController(
    text: switch (_antes) {
      final a? => textoDeMenores(a.pago.importeMenores),
      null => '',
    },
  );
  late FormaDePago? _forma = switch (_antes?.pago) {
    final p? => p.conTarjeta ? FormaDePago.tarjeta : p.forma,
    null => null,
  };
  late String? _deDonde = switch (_antes?.pago) {
    final p? => (p.tarjeta ?? p.cuenta)?.id,
    null => null,
  };
  late List<_Costo> _costos = [for (final c in _antes?.costos ?? const <PiezaDeDinero>[]) _Costo.dePieza(c)];

  final _motivoDeCorreccion = TextEditingController();

  int _paso = 1;
  bool _faltasDeLaCobertura = false;

  OpcionesDeTiempoExtra? _opciones;
  Failure? _falloDeOpciones;
  int _lectura = 0;

  /// Lo que el motor rechazó, **en su campo**: la llave es el `field` que devuelve.
  final _delServidor = <String, String>{};

  late final String _alAbrir;

  String get _escrito => [
    _fecha?.enTexto,
    _servicioId,
    _origen?.codigo,
    _ausenteId,
    _motivo?.codigo,
    _vacanteId,
    _nota.text,
    _deFuera,
    _cubreId,
    _externo.text,
    _turnoId,
    _notas.text,
    _pago.text,
    _forma?.codigo,
    _deDonde,
    for (final c in _costos) c.firma,
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'tiempo-extra';

  @override
  String get queSePierde =>
      _corrige ? 'la corrección de ${_fila!.folio}' : 'el tiempo extra que estabas registrando';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (_escrito != _alAbrir || _motivoDeCorreccion.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    _leerOpciones();
  }

  @override
  void dispose() {
    for (final c in [_nota, _externo, _notas, _pago, _motivoDeCorreccion]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _leerOpciones() async {
    final lectura = ++_lectura;

    setState(() => _falloDeOpciones = null);

    final leidas = await widget.donde.repositorio.opciones(
      widget.donde.empresaId,
      servicioId: _servicioId,
      dia: _fecha,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() => leidas.when(ok: (o) => _opciones = o, failure: (f) => _falloDeOpciones = f));
  }

  // =========================================================================
  // Lo elegido
  // =========================================================================

  ServicioCubierto? get _servicio =>
      _opciones?.servicios.where((s) => s.id == _servicioId).firstOrNull ??
      (_fila?.servicio.id == _servicioId ? _fila?.servicio : null);

  List<EmpleadoParaElegir> get _empleados => [
    ...?_opciones?.empleados,
    // QUIEN YA ESTABA sigue ahí al corregir, aunque hoy no esté activo.
    for (final p in [_fila?.ausente, if (!(_fila?.cubreEsExterno ?? true)) _fila?.cubre])
      if (p case PersonaDelTurno(empleadoId: final id?)
          when !(_opciones?.empleados.any((e) => e.id == id) ?? false))
        EmpleadoParaElegir(id: id, numero: p.numero ?? 0, nombre: p.nombre),
  ];

  EmpleadoParaElegir? _empleado(String? id) =>
      _empleados.where((e) => e.id == id).firstOrNull;

  List<VacanteParaElegir> get _vacantes => [
    ...?_opciones?.vacantes,
    if (_fila?.vacante case final v?
        when _servicioId == _fila?.servicio.id &&
            !(_opciones?.vacantes.any((x) => x.lineaId == v.lineaId) ?? false))
      VacanteParaElegir(lineaId: v.lineaId, puesto: v.puesto, turno: v.turno),
  ];

  List<TurnoCorto> get _turnos => [
    ...?_opciones?.turnos,
    if (_fila?.turno case final t?
        when t.id.isNotEmpty && !(_opciones?.turnos.any((x) => x.id == t.id) ?? false))
      t,
  ];

  int get _menoresDelPago => menoresDeTexto(_pago.text) ?? 0;
  int get _menoresDeCostos => _costos.fold(0, (s, c) => s + c.menores);
  int get _total => _menoresDelPago + _menoresDeCostos;
  String get _moneda => _fila?.moneda ?? 'MXN';

  String _dinero(int menores) => importeEnPantalla(menores, _moneda);

  /// Las cuentas y tarjetas que se pueden elegir; la que tenía sigue ahí al corregir.
  List<RisegSelectItem<String>> _dondePuedeSalir(FormaDePago? forma, {DeDonde? laQueTenia}) {
    final o = _opciones;
    final conTarjeta = forma == FormaDePago.tarjeta;
    final items = [
      if (conTarjeta)
        for (final t in o?.tarjetas ?? const <TarjetaParaPagar>[])
          RisegSelectItem(
            value: t.id,
            label: '${t.etiqueta} · te quedan ${importeEnPantalla(t.disponibleMenores, t.moneda)}',
          )
      else
        for (final c in o?.cuentas ?? const <CuentaFinanciera>[])
          RisegSelectItem(
            value: c.id!,
            label: '${c.nombre} · tiene ${importeEnPantalla(c.saldoMenores, c.moneda)}',
          ),
    ];

    return [
      ...items,
      if (laQueTenia case final t? when t.id.isNotEmpty && !items.any((i) => i.value == t.id))
        RisegSelectItem(value: t.id, label: t.nombre),
    ];
  }

  String _nombreDeDonde(FormaDePago? forma, String? id) {
    final o = _opciones;
    final nombre = forma == FormaDePago.tarjeta
        ? o?.tarjetas.where((t) => t.id == id).firstOrNull?.nombre
        : o?.cuentas.where((c) => c.id == id).firstOrNull?.nombre;

    return nombre ??
        switch (_antes?.pago) {
          final p? when (p.tarjeta ?? p.cuenta)?.id == id => p.deDonde,
          _ => '—',
        };
  }

  // =========================================================================
  // Lo que falta
  // =========================================================================

  /// La cobertura: el paso 1.
  Map<String, String> get _faltasCobertura {
    final f = <String, String>{};

    switch (_fecha) {
      case null:
        f['occurredOn'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['occurredOn'] = 'No puede ser en el futuro.';
    }
    if (_servicioId == null) f['serviceId'] = 'Elige el servicio que se cubrió.';

    switch (_origen) {
      case null:
        f['origin'] = 'Elige por qué hizo falta.';
      case OrigenDeTiempoExtra.ausencia:
        if (_ausenteId == null) f['absentEmployeeId'] = 'Elige quién faltó.';
        if (_motivo == null) f['absenceReason'] = 'Elige el motivo de la falta.';
      case OrigenDeTiempoExtra.vacante:
        if (_vacanteId == null) {
          f['vacancyLineId'] = _servicioId != null && _opciones != null && _vacantes.isEmpty
              ? 'Ese servicio no tiene vacantes abiertas.'
              : 'Elige la vacante que se cubrió.';
        }
      case OrigenDeTiempoExtra.otro:
        if (_nota.text.trim().isEmpty) {
          f['originNote'] = 'Escribe por qué se cubrió el turno (hasta 200 letras).';
        }
    }

    if (_deFuera) {
      if (_externo.text.trim().isEmpty) f['externalName'] = 'Escribe el nombre de quien cubrió.';
    } else if (_cubreId == null) {
      f['coveringEmployeeId'] = 'Elige quién cubrió.';
    }
    if (_turnoId == null) f['shiftModalityId'] = 'Elige el turno que se cubrió.';

    return f;
  }

  /// Lo que se ve aunque no se haya intentado guardar: que quien faltó cubra.
  String? get _mismaPersona =>
      !_deFuera && _origen == OrigenDeTiempoExtra.ausencia && _cubreId != null && _cubreId == _ausenteId
      ? 'Quien faltó no puede ser quien cubre.'
      : null;

  /// El pago y los costos: el paso 2.
  Map<String, String> get _faltasDinero {
    final f = <String, String>{};

    if (_menoresDelPago <= 0) f['pay.amountMinor'] = 'Escribe cuánto se pagó por el turno.';
    if (_forma == null) f['pay.form'] = 'Elige la forma de pago.';
    if (_deDonde == null) {
      f['pay.from'] = _forma == FormaDePago.tarjeta
          ? 'Elige a qué tarjeta se carga.'
          : 'Elige de qué cuenta sale.';
    }

    return f;
  }

  /// **Como en Finanzas: si no alcanza, dice cuánto falta y no se registra.** Si una cuenta
  /// paga varias piezas, se suman. Al corregir lo revisa el motor: aquí no se sabe cuánto de
  /// cada cuenta ya era de este tiempo extra.
  Map<String, String> get _faltasDeSaldo {
    final o = _opciones;
    if (_corrige || o == null) return const {};

    final piezas = [
      if ((_forma, _deDonde) case (final forma?, final id?))
        (llave: 'pay.amountMinor', tarjeta: forma == FormaDePago.tarjeta, id: id, menores: _menoresDelPago),
      for (final (i, c) in _costos.indexed)
        (llave: 'costs[$i].amountMinor', tarjeta: c.conTarjeta, id: c.deDondeId, menores: c.menores),
    ];
    final f = <String, String>{};
    final sumas = <(bool, String), int>{};

    for (final p in piezas) {
      final antes = sumas[(p.tarjeta, p.id)] ?? 0;
      final suma = antes + p.menores;
      sumas[(p.tarjeta, p.id)] = suma;

      final (nombre, hay) = p.tarjeta
          ? switch (o.tarjetas.where((t) => t.id == p.id).firstOrNull) {
              final t? => (t.nombre, t.disponibleMenores),
              null => (null, 0),
            }
          : switch (o.cuentas.where((c) => c.id == p.id).firstOrNull) {
              final c? => (c.nombre, c.saldoMenores),
              null => (null, 0),
            };

      if (nombre == null || suma <= hay || antes > hay) continue;

      final total = [for (final x in piezas) if (x.tarjeta == p.tarjeta && x.id == p.id) x.menores]
          .fold(0, (s, m) => s + m);

      f[p.llave] = p.tarjeta
          ? 'En $nombre sólo te quedan disponibles ${_dinero(hay)}: faltan ${_dinero(total - hay)}.'
          : '$nombre tiene ${_dinero(hay)}: faltan ${_dinero(total - hay)}.';
    }

    return f;
  }

  bool get _sinMotivo => _corrige && _motivoDeCorreccion.text.trim().isEmpty;

  @override
  bool get listo =>
      _faltasCobertura.isEmpty &&
      _mismaPersona == null &&
      _faltasDinero.isEmpty &&
      _faltasDeSaldo.isEmpty &&
      !_sinMotivo;

  /// Lo del motor primero; lo de aquí, si ya se intentó seguir.
  String? _falta(String llave, {required bool mostrar, Map<String, String>? de}) =>
      _delServidor[llave] ?? (mostrar && de != null ? de[llave] : null);

  String? _faltaDeCobertura(String llave) =>
      _falta(llave, mostrar: _faltasDeLaCobertura || conFaltas, de: _faltasCobertura);

  String? _faltaDeDinero(String llave) =>
      _falta(llave, mostrar: conFaltas, de: _faltasDinero) ??
      (llave == 'pay.amountMinor' ? _faltasDeSaldo[llave] : null);

  /// Lo del motor sobre un costo: `costs[1].amountMinor`, `costs[1].cardId`…
  String? _faltaDelCosto(int i) =>
      _delServidor.entries.where((e) => e.key.startsWith('costs[$i]')).firstOrNull?.value ??
      _faltasDeSaldo['costs[$i].amountMinor'];

  void _cambia(Iterable<String> llaves, VoidCallback cambio) => setState(() {
    for (final l in llaves) {
      _delServidor.remove(l);
    }
    cambio();
  });

  // =========================================================================
  // Cambiar
  // =========================================================================

  void _elegirServicio(String? id) {
    if (id == _servicioId) return;

    _cambia(['serviceId', 'vacancyLineId'], () {
      _servicioId = id;
      // LAS VACANTES SON DE CADA SERVICIO: la de otro ya no sirve.
      _vacanteId = null;
    });
    _leerOpciones();
  }

  void _elegirFecha(DiaDeNegocio d) {
    _cambia(['occurredOn'], () => _fecha = d);
    if (_servicioId != null) _leerOpciones();
  }

  /// **Al cambiar el origen se limpia lo que ya no aplica.**
  void _elegirOrigen(OrigenDeTiempoExtra o) => _cambia(
    ['origin', 'absentEmployeeId', 'absenceReason', 'vacancyLineId', 'originNote'],
    () {
      _origen = o;
      _ausenteId = null;
      _motivo = null;
      _vacanteId = null;
      _nota.clear();
    },
  );

  void _elegirVacante(String? id) => _cambia(['vacancyLineId', 'shiftModalityId'], () {
    _vacanteId = id;
    final v = _vacantes.where((x) => x.lineaId == id).firstOrNull;

    // AL ELEGIRLA SE LLENA EL TURNO.
    final turno = _turnos
        .where((t) => t.id == v?.turnoId || (v?.turno != null && t.nombre == v?.turno))
        .firstOrNull;
    if (turno != null) _turnoId = turno.id;
  });

  void _quienCubre(bool deFuera) => _cambia(['coveringEmployeeId', 'externalName'], () {
    _deFuera = deFuera;
    if (deFuera) {
      _cubreId = null;
    } else {
      _externo.clear();
    }
  });

  void _elegirForma(FormaDePago? f) => _cambia(['pay.form', 'pay.accountId', 'pay.cardId'], () {
    // DE TARJETA A CUENTA, O AL REVÉS, lo elegido ya no sirve.
    if ((f == FormaDePago.tarjeta) != (_forma == FormaDePago.tarjeta)) _deDonde = null;
    _forma = f;
  });

  void _limpiarCostosDelServidor() =>
      _delServidor.removeWhere((llave, _) => llave.startsWith('costs['));

  Future<void> _capturarCosto({int? cual, String? concepto}) async {
    final antes = cual == null ? null : _costos[cual];
    final costo = await showDialog<_Costo>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CuadroDeCosto(
        antes: antes,
        concepto: concepto,
        opciones: _opciones,
        moneda: _moneda,
        dondePuedeSalir: _dondePuedeSalir,
        nombreDeDonde: _nombreDeDonde,
      ),
    );

    if (costo == null || !mounted) return;

    setState(() {
      _limpiarCostosDelServidor();
      if (cual == null) {
        _costos = [..._costos, costo];
      } else {
        _costos = [..._costos]..[cual] = costo;
      }
    });
  }

  void _quitarCosto(int cual) => setState(() {
    _limpiarCostosDelServidor();
    _costos = [..._costos]..removeAt(cual);
  });

  void _siguiente() {
    setState(() => _faltasDeLaCobertura = true);

    if (_faltasCobertura.isEmpty && _mismaPersona == null) {
      setState(() => _paso = 2);
    }
  }

  // =========================================================================
  // Guardar
  // =========================================================================

  TiempoExtraPorGuardar get _datos => TiempoExtraPorGuardar(
    fecha: _fecha!,
    servicioId: _servicioId!,
    origen: _origen!,
    ausenteId: _ausenteId,
    motivoDeFalta: _motivo,
    vacanteId: _vacanteId,
    notaDelOrigen: _nota.text,
    cubreId: _deFuera ? null : _cubreId,
    nombreDeFuera: _deFuera ? _externo.text : null,
    turnoId: _turnoId!,
    notas: _notas.text,
    pago: PiezaPorGuardar(importeMenores: _menoresDelPago, forma: _forma!, deDondeId: _deDonde!),
    costos: [for (final c in _costos) c.porGuardar],
  );

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final hecho = switch (_antes) {
      final a? => await repositorio.corregir(
        empresaId,
        a.fila.id,
        _datos,
        version: a.version,
        motivo: _motivoDeCorreccion.text,
      ),
      null => await repositorio.registrar(empresaId, _datos),
    };

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: _rechazar);
  }

  /// 🔑 **Un rechazo nunca cierra el cuadro.** Si dice en qué campo, se pinta ahí (y se vuelve
  /// al paso 1 si es de la cobertura); si no, se dice junto a los botones.
  void _rechazar(Failure fallo) {
    final mensaje = MensajesHumanos.deMutacion(fallo);
    final campo = fallo is ApiHttpFailure ? fallo.extra['field'] : null;

    setState(() {
      guardando = false;

      if (campo is String && campo.isNotEmpty) {
        rechazo = null;
        _delServidor[campo] = mensaje;
        if (_deLaCobertura.contains(campo) && !_corrige) _paso = 1;
        if (campo == 'reason') rechazo = mensaje;
      } else {
        rechazo = mensaje;
      }
    });
  }

  Future<void> _salir() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final cancelar = RisegButton(
      label: 'Cancelar',
      variant: RisegButtonVariant.ghost,
      onPressed: guardando ? null : _salir,
    );

    if (_corrige) {
      return CuadroDeDosLados(
        alAzul: _azulDeCorregir(),
        titulo: 'Corregir el tiempo extra',
        aviso: rechazo,
        cuerpo: [
          ..._avisoDeOpciones(),
          ..._cobertura(),
          ..._elDinero(),
          _campoDelMotivo(),
          Text(
            'Si quitas un costo, su egreso se cancela o su cargo se revierte; nada se borra. '
            'Pide el permiso de corregir tiempos extra.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
        botones: [
          cancelar,
          RisegButton(
            key: const Key('tiempo-extra-guardar'),
            label: 'Guardar corrección',
            loading: guardando,
            onPressed: _opciones == null ? null : guardar,
          ),
        ],
      );
    }

    return CuadroDeDosLados(
      // CON VARIOS MOVIMIENTOS el azul trae más que los campos del pago: se ven todos sin desplazar.
      altoMinimo: _paso == 1 ? 440 : 470 + 66.0 * _movimientosQueSeCrean.length,
      alAzul: _paso == 1 ? _azulDeLaCobertura() : _azulDelPago(),
      titulo: _paso == 1 ? '¿Qué turno se cubrió?' : '¿Cuánto y cómo se pagó?',
      aviso: rechazo,
      cuerpo: [..._avisoDeOpciones(), ...(_paso == 1 ? _cobertura() : _elDinero())],
      botones: _paso == 1
          ? [
              cancelar,
              RisegButton(
                key: const Key('tiempo-extra-siguiente'),
                label: 'Siguiente: el pago',
                onPressed: _siguiente,
              ),
            ]
          : [
              TextButton.icon(
                key: const Key('tiempo-extra-atras'),
                onPressed: guardando ? null : () => setState(() => _paso = 1),
                icon: const Icon(Icons.chevron_left),
                label: const Text('Atrás'),
              ),
              cancelar,
              RisegButton(
                key: const Key('tiempo-extra-guardar'),
                label: 'Registrar tiempo extra',
                loading: guardando,
                onPressed: _opciones == null ? null : guardar,
              ),
            ],
    );
  }

  List<Widget> _avisoDeOpciones() => [
    if (_falloDeOpciones case final f?)
      Row(
        children: [
          Expanded(
            child: Text(
              'No se pudo leer lo que se puede elegir. ${MensajesHumanos.deEmpresa(f)}',
              style: AppTypography.caption.copyWith(color: context.colors.error),
            ),
          ),
          TextButton(onPressed: _leerOpciones, child: const Text('Intentar de nuevo')),
        ],
      ),
  ];

  Widget _ayuda(String texto, {IconData? icono}) {
    final muda = AppTypography.caption.copyWith(color: context.colors.textMuted);

    return Row(
      spacing: AppSpacing.xs,
      children: [
        if (icono case final i?) Icon(i, size: 16, color: context.colors.textMuted),
        Expanded(child: Text(texto, style: muda)),
      ],
    );
  }

  Widget _error(String? texto) => texto == null
      ? const SizedBox.shrink()
      : Text(texto, style: AppTypography.caption.copyWith(color: context.colors.error));

  RisegSelect<String> _select(
    String llave,
    String etiqueta,
    String? valor,
    List<RisegSelectItem<String>> items,
    ValueChanged<String?> alElegir, {
    String? falta,
    String? pista,
  }) => RisegSelect<String>(
    key: Key('tiempo-extra-$llave'),
    label: etiqueta,
    // UN VALOR QUE NO ESTÁ EN LA LISTA no se pinta: el menú no lo admite.
    value: items.any((i) => i.value == valor) ? valor : null,
    hint: _opciones == null ? 'Leyendo…' : pista,
    errorText: falta,
    enabled: _opciones != null,
    items: items,
    onChanged: alElegir,
  );

  // ---------------------------------------------------------------- el paso 1

  List<Widget> _cobertura() {
    final servicios = [
      for (final s in [
        ...?_opciones?.servicios,
        if (_fila?.servicio case final s? when !(_opciones?.servicios.any((x) => x.id == s.id) ?? false)) s,
      ])
        RisegSelectItem(value: s.id, label: s.completo),
    ];
    final turno = _select(
      'turno',
      'Turno que se cubrió',
      _turnoId,
      [for (final t in _turnos) RisegSelectItem(value: t.id, label: t.nombre)],
      (v) => _cambia(['shiftModalityId'], () => _turnoId = v),
      falta: _faltaDeCobertura('shiftModalityId'),
    );
    final empleados = _empleados;

    return [
      EnFila([
        CampoDeFecha(
          key: const Key('tiempo-extra-fecha'),
          etiqueta: 'Fecha',
          dia: _fecha,
          falta: _faltaDeCobertura('occurredOn'),
          alElegir: _elegirFecha,
        ),
        _select(
          'servicio',
          'Servicio a cubrir',
          _servicioId,
          servicios,
          _elegirServicio,
          falta: _faltaDeCobertura('serviceId'),
          pista: 'Elige el servicio',
        ),
      ]),
      _ayuda(
        'Siempre lo eliges tú, aunque la persona tenga un solo servicio.',
        icono: Icons.touch_app_outlined,
      ),
      const TituloDeSeccion('¿Por qué hizo falta?'),
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            for (final o in OrigenDeTiempoExtra.values)
              Segmento(
                key: Key('tiempo-extra-origen-${o.codigo}'),
                texto: o.pregunta,
                marcado: o == _origen,
                alPulsar: () => _elegirOrigen(o),
              ),
          ],
        ),
      ),
      if (_faltaDeCobertura('origin') case final f?) _error(f),
      ...switch (_origen) {
        OrigenDeTiempoExtra.ausencia => [
          EnFila([
            _select(
              'ausente',
              'Quién faltó',
              _ausenteId,
              [for (final e in empleados) RisegSelectItem(value: e.id, label: e.enPantalla)],
              (v) => _cambia(['absentEmployeeId'], () => _ausenteId = v),
              falta: _faltaDeCobertura('absentEmployeeId'),
            ),
            turno,
          ]),
          Text('Motivo de la falta', style: AppTypography.label.copyWith(color: context.colors.textMuted)),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final m in MotivoDeFalta.values)
                _Opcion(
                  key: Key('tiempo-extra-motivo-${m.codigo}'),
                  texto: m.nombre,
                  elegida: _motivo == m,
                  alElegir: () => _cambia(['absenceReason'], () => _motivo = m),
                ),
            ],
          ),
          if (_faltaDeCobertura('absenceReason') case final f?) _error(f),
        ],
        OrigenDeTiempoExtra.vacante => [
          EnFila([
            _select(
              'vacante',
              'Vacante que se cubrió',
              _vacanteId,
              [
                for (final v in _vacantes)
                  RisegSelectItem(
                    value: v.lineaId,
                    label: [
                      [v.puesto, if (v.turno case final t?) t].join(' — '),
                      if (v.desde case final d?) 'sin cubrir desde el ${diaYMesCortos(d)}',
                    ].join(' · '),
                  ),
              ],
              _elegirVacante,
              falta: _faltaDeCobertura('vacancyLineId'),
              pista: _servicioId == null ? 'Primero elige el servicio' : null,
            ),
            turno,
          ]),
          _ayuda('Sólo salen las vacantes abiertas de ese servicio. Al elegirla se llena el turno.'),
        ],
        OrigenDeTiempoExtra.otro => [
          EnFila([
            RisegTextField(
              key: const Key('tiempo-extra-nota'),
              label: 'Motivo de la cobertura',
              controller: _nota,
              errorText: _faltaDeCobertura('originNote'),
              maxLines: 2,
              inputFormatters: [LengthLimitingTextInputFormatter(notaDelOrigenMaxima)],
              onChanged: (_) => _cambia(['originNote'], () {}),
            ),
            turno,
          ]),
        ],
        null => [turno],
      },
      const TituloDeSeccion('¿Quién lo cubrió?'),
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            Segmento(
              key: const Key('tiempo-extra-de-la-empresa'),
              texto: 'Alguien de la empresa',
              marcado: !_deFuera,
              alPulsar: () => _quienCubre(false),
            ),
            Segmento(
              key: const Key('tiempo-extra-de-fuera'),
              texto: 'Alguien de fuera',
              marcado: _deFuera,
              alPulsar: () => _quienCubre(true),
            ),
          ],
        ),
      ),
      if (_deFuera)
        RisegTextField(
          key: const Key('tiempo-extra-externo'),
          label: 'Nombre de la persona',
          controller: _externo,
          errorText: _faltaDeCobertura('externalName'),
          inputFormatters: [LengthLimitingTextInputFormatter(160)],
          onChanged: (_) => _cambia(['externalName'], () {}),
        )
      else ...[
        _select(
          'cubre',
          'Persona',
          _cubreId,
          [
            for (final e in empleados)
              if (e.id != _ausenteId || e.id == _cubreId) RisegSelectItem(value: e.id, label: e.enPantalla),
          ],
          (v) => _cambia(['coveringEmployeeId'], () => _cubreId = v),
          falta: _mismaPersona ?? _faltaDeCobertura('coveringEmployeeId'),
        ),
        _ayuda(
          'Aparece todo el personal activo, de cualquier servicio: alguien puede cubrir donde '
          'no trabaja. Quien faltó no puede ser quien cubre.',
        ),
      ],
      RisegTextField(
        key: const Key('tiempo-extra-notas'),
        label: 'Observaciones (si quieres)',
        controller: _notas,
        errorText: _delServidor['notes'],
        maxLines: 2,
        inputFormatters: [LengthLimitingTextInputFormatter(1000)],
        onChanged: (_) => _cambia(['notes'], () {}),
      ),
    ];
  }

  // ---------------------------------------------------------------- el paso 2

  List<Widget> _elDinero() {
    final colors = context.colors;
    final llaveDeDonde = _forma == FormaDePago.tarjeta ? 'pay.cardId' : 'pay.accountId';
    final laQueTenia = switch (_antes?.pago) {
      final p? => p.tarjeta ?? p.cuenta,
      null => null,
    };

    return [
      if (_corrige) const TituloDeSeccion('El pago'),
      EnFila([
        CampoDeImporte(
          key: const Key('tiempo-extra-pago'),
          etiqueta: 'Pago del turno',
          campo: _pago,
          falta: _faltaDeDinero('pay.amountMinor'),
          alCambiar: () => _cambia(['pay.amountMinor'], () {}),
        ),
        RisegSelect<FormaDePago>(
          key: const Key('tiempo-extra-forma'),
          label: 'Forma de pago',
          value: _forma,
          errorText: _faltaDeDinero('pay.form'),
          items: [for (final f in FormaDePago.values) RisegSelectItem(value: f, label: f.nombre)],
          onChanged: _elegirForma,
        ),
      ]),
      _select(
        'de-donde',
        'Sale de',
        _deDonde,
        _dondePuedeSalir(_forma, laQueTenia: laQueTenia),
        (v) => _cambia(['pay.accountId', 'pay.cardId', 'pay.from'], () => _deDonde = v),
        falta: _delServidor[llaveDeDonde] ?? _faltaDeDinero('pay.from'),
        pista: _forma == null ? 'Primero elige la forma de pago' : null,
      ),
      TituloDeSeccion(_corrige ? 'Costos adicionales' : 'Costos adicionales · si los hubo'),
      for (final (i, c) in _costos.indexed) ...[
        _RenglonDeCosto(
          key: Key('tiempo-extra-costo-$i'),
          costo: c,
          moneda: _moneda,
          alEditar: guardando ? null : () => _capturarCosto(cual: i),
          alQuitar: guardando ? null : () => _quitarCosto(i),
          llaveDeQuitar: Key('tiempo-extra-quitar-costo-$i'),
        ),
        if (_faltaDelCosto(i) case final f?)
          Text(
            f,
            key: Key('tiempo-extra-costo-$i-falta'),
            style: AppTypography.caption.copyWith(color: colors.error),
          ),
      ],
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            key: const Key('tiempo-extra-agregar-costo'),
            onPressed: guardando || _opciones == null ? null : () => _capturarCosto(),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Agregar otro costo'),
          ),
          Text(' · sugerencias: ', style: AppTypography.caption.copyWith(color: colors.textMuted)),
          for (final (i, s) in sugerenciasDeCosto.indexed) ...[
            if (i > 0) Text(', ', style: AppTypography.caption.copyWith(color: colors.textMuted)),
            InkWell(
              key: Key('tiempo-extra-sugerencia-$s'),
              onTap: guardando || _opciones == null ? null : () => _capturarCosto(concepto: s),
              child: Text(s, style: AppTypography.caption.copyWith(color: colors.accentText)),
            ),
          ],
        ],
      ),
      if (!_corrige)
        _ayuda(
          'Como en Finanzas: si la cuenta o la tarjeta no alcanzan, te dice cuánto falta y no se '
          'registra.',
          icono: Icons.info_outline,
        ),
    ];
  }

  Widget _campoDelMotivo() {
    final falta = _delServidor['reason'] ??
        (conFaltas && _sinMotivo
            ? 'Escribe por qué lo corriges. Queda en el historial con lo de antes y lo de después.'
            : null);

    return RisegTextField(
      key: const Key('tiempo-extra-motivo'),
      label: 'Motivo de la corrección',
      controller: _motivoDeCorreccion,
      errorText: falta,
      helperText: falta == null
          ? 'Queda en el historial con lo de antes y lo de después.'
          : null,
      maxLines: 2,
      inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
      onChanged: (_) => _cambia(['reason'], () {}),
    );
  }

  // ---------------------------------------------------------------- el azul

  List<Widget> _encabezado(IconData icono, String rotulo, String titulo, String? debajo) => [
    IconoClaro(icono),
    const SizedBox(height: AppSpacing.lg),
    RotuloClaro(rotulo),
    Text(titulo, style: AppTypography.heading2.copyWith(color: Colors.white)),
    if (debajo case final d?) TextoClaro(d),
    const SizedBox(height: AppSpacing.lg),
  ];

  List<Widget> _azulDeLaCobertura() {
    final ausente = _empleado(_ausenteId);
    final cubre = _deFuera ? null : _empleado(_cubreId);
    final nombreDeFuera = _externo.text.trim();
    final servicio = _servicio;

    final loCubrio = switch ((cubre, _deFuera)) {
      (final c?, _) => _PersonaSobreAzul(
        key: const Key('tiempo-extra-lo-cubrio'),
        rotulo: 'Lo cubrió',
        id: c.id,
        nombre: c.nombre,
        nota: 'No. ${c.numero} · ${c.servicio == null ? 'hoy sin asignar' : 'hoy en ${c.servicio}'}',
        verde: true,
      ),
      (null, true) when nombreDeFuera.isNotEmpty => _PersonaSobreAzul(
        key: const Key('tiempo-extra-lo-cubrio'),
        rotulo: 'Lo cubrió',
        id: nombreDeFuera,
        nombre: nombreDeFuera,
        nota: 'Alguien de fuera',
        verde: true,
      ),
      _ => null,
    };

    return [
      ..._encabezado(
        _origen == OrigenDeTiempoExtra.vacante ? Icons.group_add_outlined : Icons.more_time,
        'Registrar tiempo extra',
        _origen == OrigenDeTiempoExtra.vacante ? 'Cubrir una vacante' : 'Quién cubrió un turno',
        'Paso 1 de 2 · la cobertura',
      ),
      ...switch (_origen) {
        OrigenDeTiempoExtra.ausencia => [
          if (ausente != null)
            _PersonaSobreAzul(
              key: const Key('tiempo-extra-falto'),
              rotulo: 'Faltó',
              id: ausente.id,
              nombre: ausente.nombre,
              nota: [
                if (_motivo case final m?) m.nombre,
                if (ausente.servicio case final s?) 'su servicio es $s',
              ].join(' · '),
            )
          else
            const TextoClaro('Elige quién faltó.'),
          const SizedBox(height: AppSpacing.sm),
          const Center(child: Icon(Icons.arrow_downward, color: Colors.white70)),
          const SizedBox(height: AppSpacing.sm),
          loCubrio ?? const TextoClaro('Y quién lo cubrió.'),
          if (ausente != null) ...[
            const SizedBox(height: AppSpacing.lg),
            TextoClaro(
              'La falta queda anotada en el expediente de ${ausente.corto}, para que la nómina '
              'la tome en cuenta.',
            ),
          ],
        ],
        OrigenDeTiempoExtra.vacante => [
          _AvisoSobreAzul(
            icono: Icons.info_outline,
            titulo: 'La vacante sigue abierta',
            detalle:
                'Cubrir un turno no es contratar. ${servicio?.nombre ?? 'El servicio'} sigue con '
                '${switch (_vacantes.where((v) => v.lineaId == _vacanteId).firstOrNull?.faltan) {
                  null || 1 => '1 posición',
                  final n => '$n posiciones',
                }} sin cubrir hasta que asignes a alguien.',
          ),
          const SizedBox(height: AppSpacing.md),
          if (_deFuera)
            const _AvisoSobreAzul(
              icono: Icons.person_outline,
              titulo: 'Alguien de fuera',
              detalle: 'Sólo se guarda su nombre. No se da de alta como empleado.',
            )
          else if (loCubrio != null)
            loCubrio,
        ],
        _ => [
          if (loCubrio case final l?) l,
          if (_deFuera) ...[
            const SizedBox(height: AppSpacing.md),
            const _AvisoSobreAzul(
              icono: Icons.person_outline,
              titulo: 'Alguien de fuera',
              detalle: 'Sólo se guarda su nombre. No se da de alta como empleado.',
            ),
          ],
          if (_origen == null) ...[
            const SizedBox(height: AppSpacing.md),
            const TextoClaro(
              'Si faltó alguien, la falta queda anotada en su expediente para que la nómina la '
              'tome en cuenta.',
            ),
          ],
        ],
      },
    ];
  }

  /// «Eduardo Morales cubrió a Carlos Fernando en Plaza Norte».
  String get _quienCubrioAQuien {
    final cubre = _deFuera ? _externo.text.trim() : (_empleado(_cubreId)?.corto ?? '');
    final donde = _servicio == null ? '' : ' en ${_servicio!.nombre}';

    return switch (_origen) {
      OrigenDeTiempoExtra.ausencia => '$cubre cubrió a ${_empleado(_ausenteId)?.corto ?? ''}$donde',
      OrigenDeTiempoExtra.vacante => '$cubre cubrió una vacante$donde',
      _ => '$cubre cubrió un turno$donde',
    };
  }

  /// Un renglón por movimiento que se va a crear.
  List<({String titulo, String detalle, int menores})> get _movimientosQueSeCrean => [
    (
      titulo: '${_forma == FormaDePago.tarjeta ? 'Cargo a tarjeta' : 'Egreso'} · el pago',
      detalle: [
        _nombreDeDonde(_forma, _deDonde),
        if (_forma case final f? when f != FormaDePago.tarjeta) f.nombre.toLowerCase(),
      ].join(' · '),
      menores: _menoresDelPago,
    ),
    for (final c in _costos)
      (
        titulo: '${c.conTarjeta ? 'Cargo a tarjeta' : 'Egreso'} · costo: ${c.concepto}',
        detalle: [c.deDondeNombre, if (!c.conTarjeta) c.forma.nombre.toLowerCase()].join(' · '),
        menores: c.menores,
      ),
  ];

  List<Widget> _azulDelPago() {
    final movimientos = _movimientosQueSeCrean;

    return [
      ..._encabezado(
        Icons.payments_outlined,
        'Registrar tiempo extra · paso 2 de 2',
        'El pago',
        _quienCubrioAQuien,
      ),
      _VidrioDelTotal(
        key: const Key('tiempo-extra-total'),
        titulo: 'Total',
        menores: _total,
        moneda: _moneda,
        nota: '${_dinero(_menoresDelPago)} del turno + ${_dinero(_menoresDeCostos)} de costos',
      ),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(
        movimientos.length == 1
            ? 'Se crea 1 movimiento'
            : 'Se crean ${movimientos.length} movimientos, cada uno por su lado',
      ),
      Column(
        key: const Key('tiempo-extra-movimientos'),
        children: [
          for (final m in movimientos)
            _RenglonSobreAzul(titulo: m.titulo, detalle: m.detalle, importe: _dinero(m.menores)),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      const TextoClaro(
        'Los verás en Finanzas con la palabra «Tiempo extra» y su folio. No se capturan otra vez.',
      ),
    ];
  }

  List<Widget> _azulDeCorregir() {
    final a = _antes!;
    final f = a.fila;
    final cambios = <Widget>[];

    String deDonde(bool tarjeta, String nombre) => tarjeta ? 'Tarjeta $nombre' : nombre;

    // EL PAGO: SIEMPRE EL MISMO EGRESO.
    final pagoAntes = a.pago;
    final pagoTarjeta = _forma == FormaDePago.tarjeta;
    final cambiaImporte = _menoresDelPago != pagoAntes.importeMenores;
    final cambiaDeDonde = _deDonde != (pagoAntes.tarjeta ?? pagoAntes.cuenta)?.id;
    if (cambiaImporte || cambiaDeDonde || _forma != (pagoAntes.conTarjeta ? FormaDePago.tarjeta : pagoAntes.forma)) {
      cambios.add(
        Vidrio(
          'Pago del turno',
          key: const Key('corregir-pago'),
          valor: cambiaImporte
              ? '${_dinero(pagoAntes.importeMenores)} → ${_dinero(_menoresDelPago)}'
              : cambiaDeDonde
              ? '${deDonde(pagoAntes.conTarjeta, pagoAntes.deDonde)} → '
                    '${deDonde(pagoTarjeta, _nombreDeDonde(_forma, _deDonde))}'
              : '${pagoAntes.forma.nombre} → ${_forma?.nombre ?? '—'}',
          nota: [
            'Se corrige el mismo ${pagoAntes.conTarjeta ? 'movimiento' : 'egreso'}'
                '${pagoAntes.egresoFolio == null ? '' : ' ${pagoAntes.egresoFolio}'}. No se duplica.',
          ].join(),
        ),
      );
    }

    // LOS COSTOS: el que sigue se corrige en su movimiento; el que se quita, se cancela.
    for (final c in a.costos) {
      final ahora = _costos.where((x) => x.id == c.id).firstOrNull;

      if (ahora == null) {
        cambios.add(
          Vidrio(
            'Costo: ${c.concepto}',
            valor: 'Se quita',
            nota: c.conTarjeta
                ? 'Su cargo en ${c.deDonde} se revierte.'
                : 'Su egreso${c.egresoFolio == null ? '' : ' ${c.egresoFolio}'} se cancela.',
          ),
        );
        continue;
      }

      final otroDeDonde = ahora.deDondeId != (c.tarjeta ?? c.cuenta)?.id;
      final otroImporte = ahora.menores != c.importeMenores;
      if (!otroDeDonde && !otroImporte && ahora.concepto == c.concepto && ahora.forma == c.forma) {
        continue;
      }

      cambios.add(
        Vidrio(
          'Costo: ${c.concepto}',
          valor: otroDeDonde
              ? '${c.conTarjeta ? 'Tarjeta' : c.deDonde} → '
                    '${ahora.conTarjeta ? 'Tarjeta' : ahora.deDondeNombre}'
              : otroImporte
              ? '${_dinero(c.importeMenores)} → ${_dinero(ahora.menores)}'
              : ahora.concepto,
          nota: otroDeDonde
              ? 'De ${c.deDonde} pasa a ${ahora.deDondeNombre}, en el mismo movimiento. '
                    'No se duplica.'
              : 'Se corrige el mismo movimiento${c.egresoFolio == null ? '' : ' ${c.egresoFolio}'}.',
        ),
      );
    }

    for (final c in _costos.where((x) => x.id == null)) {
      cambios.add(
        Vidrio(
          'Costo nuevo: ${c.concepto}',
          valor: _dinero(c.menores),
          nota: c.conTarjeta
              ? 'Se carga a ${c.deDondeNombre}.'
              : 'Se crea su egreso, de ${c.deDondeNombre}.',
        ),
      );
    }

    // LA COBERTURA, en una línea.
    final otros = [
      if (_fecha != f.fecha) 'la fecha',
      if (_servicioId != f.servicio.id) 'el servicio',
      if (_origen != f.origen) 'el origen',
      if (_ausenteId != f.ausente?.empleadoId || _motivo != f.motivoDeFalta) 'la falta',
      if (_vacanteId != f.vacante?.lineaId) 'la vacante',
      if (_nota.text.trim() != (f.notaDelOrigen ?? '')) 'el motivo de la cobertura',
      if (_deFuera != f.cubreEsExterno ||
          (_deFuera ? _externo.text.trim() != f.cubre.nombre : _cubreId != f.cubre.empleadoId))
        'quién cubrió',
      if (_turnoId != f.turno.id) 'el turno',
      if (_notas.text.trim() != (a.notas ?? '')) 'las observaciones',
    ];

    return [
      ..._encabezado(
        Icons.edit_outlined,
        'Corregir ${f.folio}',
        'Lo que va a cambiar',
        '${f.servicio.nombre} · ${fechaDeNegocioCorta(f.fecha)}',
      ),
      if (cambios.isEmpty && otros.isEmpty)
        const TextoClaro('Todavía no cambias nada.')
      else ...[
        for (final c in cambios) ...[c, const SizedBox(height: AppSpacing.sm)],
        if (otros.isNotEmpty)
          TextoClaro(
            'También cambia ${otros.length == 1 ? otros.single : '${otros.sublist(0, otros.length - 1).join(', ')} y ${otros.last}'}.',
          ),
      ],
      const SizedBox(height: AppSpacing.md),
      Vidrio(
        'Total nuevo',
        key: const Key('corregir-total'),
        valor: _dinero(_total),
        nota: _total == f.totalMenores ? 'Igual que antes' : 'Antes ${_dinero(f.totalMenores)}',
        bueno: true,
        grande: true,
      ),
    ];
  }
}

// ===========================================================================
// Un costo
// ===========================================================================

typedef _CuentasYTarjetas = List<RisegSelectItem<String>> Function(
  FormaDePago? forma, {
  DeDonde? laQueTenia,
});

/// Capturar o cambiar un costo adicional: qué fue, cuánto, cómo se pagó y de dónde salió.
class _CuadroDeCosto extends StatefulWidget {
  const _CuadroDeCosto({
    required this.antes,
    required this.concepto,
    required this.opciones,
    required this.moneda,
    required this.dondePuedeSalir,
    required this.nombreDeDonde,
  });

  final _Costo? antes;
  final String? concepto;
  final OpcionesDeTiempoExtra? opciones;
  final String moneda;
  final _CuentasYTarjetas dondePuedeSalir;
  final String Function(FormaDePago? forma, String? id) nombreDeDonde;

  @override
  State<_CuadroDeCosto> createState() => _CuadroDeCostoState();
}

class _CuadroDeCostoState extends State<_CuadroDeCosto> {
  late final _concepto = TextEditingController(text: widget.antes?.concepto ?? widget.concepto);
  late final _importe = TextEditingController(
    text: switch (widget.antes) {
      final a? => textoDeMenores(a.menores),
      null => '',
    },
  );
  late FormaDePago? _forma = widget.antes?.forma;
  late String? _deDonde = widget.antes?.deDondeId;
  bool _conFaltas = false;

  @override
  void dispose() {
    _concepto.dispose();
    _importe.dispose();
    super.dispose();
  }

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  Map<String, String> get _faltas => {
    if (_concepto.text.trim().isEmpty) 'concepto': 'Escribe qué fue.',
    if (_menores <= 0) 'importe': 'Escribe cuánto costó.',
    if (_forma == null) 'forma': 'Elige la forma de pago.',
    if (_deDonde == null)
      'de-donde': _forma == FormaDePago.tarjeta ? 'Elige la tarjeta.' : 'Elige de qué cuenta sale.',
  };

  void _guardar() {
    setState(() => _conFaltas = true);

    if (_faltas.isNotEmpty) return;

    Navigator.of(context).pop(
      _Costo(
        id: widget.antes?.id,
        concepto: _concepto.text.trim(),
        menores: _menores,
        forma: _forma!,
        deDondeId: _deDonde!,
        deDondeNombre: widget.nombreDeDonde(_forma, _deDonde),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = _conFaltas ? _faltas : const <String, String>{};
    final antes = widget.antes;
    final items = widget.dondePuedeSalir(
      _forma,
      laQueTenia: antes == null || antes.forma == FormaDePago.tarjeta
          ? null
          : (id: antes.deDondeId, nombre: antes.deDondeNombre),
    );

    return CuadroDeDocumento(
      titulo: antes == null ? 'Agregar un costo adicional' : 'Cambiar el costo',
      subtitulo: 'Cada costo tiene su propio movimiento en Finanzas.',
      ancho: 560,
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final s in sugerenciasDeCosto)
                ActionChip(
                  key: Key('costo-sugerencia-$s'),
                  avatar: Icon(iconoDeCosto(s), size: 18),
                  label: Text(s),
                  onPressed: () => setState(() => _concepto.text = s),
                ),
            ],
          ),
          RisegTextField(
            key: const Key('costo-concepto'),
            label: '¿Qué fue?',
            controller: _concepto,
            errorText: f['concepto'],
            inputFormatters: [LengthLimitingTextInputFormatter(160)],
            onChanged: (_) => setState(() {}),
          ),
          CampoDeImporte(
            key: const Key('costo-importe'),
            etiqueta: 'Importe',
            campo: _importe,
            falta: f['importe'],
            alCambiar: () => setState(() {}),
          ),
          EnFila([
            RisegSelect<FormaDePago>(
              key: const Key('costo-forma'),
              label: 'Forma de pago',
              value: _forma,
              errorText: f['forma'],
              items: [for (final x in FormaDePago.values) RisegSelectItem(value: x, label: x.nombre)],
              onChanged: (v) => setState(() {
                if ((v == FormaDePago.tarjeta) != (_forma == FormaDePago.tarjeta)) _deDonde = null;
                _forma = v;
              }),
            ),
            RisegSelect<String>(
              key: const Key('costo-de-donde'),
              label: 'Sale de',
              value: items.any((i) => i.value == _deDonde) ? _deDonde : null,
              hint: _forma == null ? 'Primero la forma' : null,
              errorText: f['de-donde'],
              items: items,
              onChanged: (v) => setState(() => _deDonde = v),
            ),
          ]),
        ],
      ),
      botones: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        RisegButton(
          key: const Key('costo-guardar'),
          label: antes == null ? 'Agregar costo' : 'Guardar costo',
          onPressed: _guardar,
        ),
      ],
    );
  }
}

// ===========================================================================
// Cancelar
// ===========================================================================

class _Cancelar extends StatefulWidget {
  const _Cancelar({required this.donde, required this.tiempoExtra});

  final DondeTiempoExtra donde;
  final DetalleDeTiempoExtra tiempoExtra;

  @override
  State<_Cancelar> createState() => _CancelarState();
}

class _CancelarState extends State<_Cancelar>
    with DeclaraSuTrabajoSinGuardar<_Cancelar>, CuadroQueGuarda {
  final _motivo = TextEditingController();

  DetalleDeTiempoExtra get _t => widget.tiempoExtra;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'cancelar-tiempo-extra';

  @override
  String get queSePierde => 'la cancelación de ${_t.fila.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  bool get listo => _motivo.text.trim().isNotEmpty;

  @override
  Future<void> mandar() async {
    final r = await widget.donde.repositorio.cancelar(
      widget.donde.empresaId,
      _t.fila.id,
      version: _t.version,
      motivo: _motivo.text,
    );

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = _t.fila;
    String dinero(int m) => importeEnPantalla(m, f.moneda);
    final egresos = _t.piezas.where((p) => !p.conTarjeta).length;
    final cargos = _t.piezas.length - egresos;
    final queSeDeshace = [
      if (egresos > 0) egresos == 1 ? 'El egreso' : 'Los $egresos egresos',
      if (cargos > 0) cargos == 1 ? 'el cargo en tarjeta' : 'los $cargos cargos en tarjeta',
    ];

    return cuadroDeDosLados(
      titulo: 'Cancelar el tiempo extra',
      boton: 'Cancelar tiempo extra',
      destruye: true,
      alAzul: [
        const IconoClaro(Icons.cancel_outlined),
        const SizedBox(height: AppSpacing.lg),
        RotuloClaro('Cancelar ${f.folio}'),
        Text(
          'Se regresa todo su dinero',
          style: AppTypography.heading2.copyWith(color: Colors.white),
        ),
        TextoClaro(
          '${f.servicio.nombre} · ${fechaDeNegocioCorta(f.fecha)} · ${dinero(f.totalMenores)}',
        ),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('Esto se deshace'),
        Column(
          key: const Key('cancelar-se-deshace'),
          children: [
            for (final (i, p) in _t.piezas.indexed)
              _RenglonSobreAzul(
                titulo: p.conTarjeta
                    ? 'Cargo en ${p.deDonde} · ${i == 0 ? 'el pago' : p.concepto}'
                    : '${p.egresoFolio ?? 'Egreso'} · ${i == 0 ? 'el pago' : p.concepto}',
                detalle: p.conTarjeta ? 'Se revierte' : 'Se cancela',
                importe: dinero(p.importeMenores),
              ),
          ],
        ),
        if (f.origen == OrigenDeTiempoExtra.ausencia)
          if (f.ausente case final a?) ...[
            const SizedBox(height: AppSpacing.lg),
            _AvisoSobreAzul(
              titulo: 'La falta de ${a.corto} se quita',
              detalle: 'Ya no aparecerá en su expediente ni en su nómina.',
            ),
          ],
      ],
      cuerpo: [
        AvisoDeDinero(
          tono: TonoDelAviso.rojo,
          titulo: 'Cancela la cobertura y todo su dinero',
          detalle:
              '${queSeDeshace.join(' y ')}. Nada se borra: pasa a la pestaña «Cancelados» con el '
              'motivo.',
        ),
        RisegTextField(
          key: const Key('cancelar-tiempo-extra-motivo'),
          label: 'Motivo de la cancelación',
          controller: _motivo,
          errorText: conFaltas && _motivo.text.trim().isEmpty
              ? 'El motivo es obligatorio para cancelar.'
              : null,
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
          onChanged: (_) => setState(() {}),
        ),
        Text(
          'Pide su propio permiso: quien registra no siempre puede cancelar. Un tiempo extra '
          'cancelado ya no se puede corregir.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    );
  }
}

// ===========================================================================
// Piezas sobre el azul y del formulario
// ===========================================================================

/// Una opción para elegir con un toque: el motivo de la falta.
class _Opcion extends StatelessWidget {
  const _Opcion({required this.texto, required this.elegida, required this.alElegir, super.key});

  final String texto;
  final bool elegida;
  final VoidCallback alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      button: true,
      selected: elegida,
      child: Material(
        color: elegida ? colors.accent : colors.surface,
        shape: StadiumBorder(side: BorderSide(color: elegida ? colors.accent : colors.borderSubtle)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: alElegir,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            child: Text(
              texto,
              style: (elegida ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                color: elegida ? Colors.white : colors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// «Faltó / Carlos Fernando Ríos Lugo / Problemas médicos · su servicio es Plaza Norte».
class _PersonaSobreAzul extends StatelessWidget {
  const _PersonaSobreAzul({
    required this.rotulo,
    required this.id,
    required this.nombre,
    required this.nota,
    this.verde = false,
    super.key,
  });

  final String rotulo;
  final String id;
  final String nombre;
  final String nota;
  final bool verde;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: verde
          ? AppColors.verdeMarcaSobreTinta.withValues(alpha: 0.16)
          : Colors.white.withValues(alpha: 0.11),
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      border: Border.all(
        color: verde
            ? AppColors.sobreAzulVerde.withValues(alpha: 0.45)
            : Colors.white.withValues(alpha: 0.18),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Text(
          rotulo,
          style: AppTypography.body.copyWith(
            color: verde ? AppColors.sobreAzulVerde : AppColors.sobreAzulTexto,
          ),
        ),
        Row(
          spacing: AppSpacing.sm,
          children: [
            InicialesRedondas(id: id, nombre: nombre, lado: 36),
            Expanded(
              child: Text(nombre, style: AppTypography.heading3.copyWith(color: Colors.white)),
            ),
          ],
        ),
        if (nota.isNotEmpty)
          Text(nota, style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto)),
      ],
    ),
  );
}

/// «ⓘ La vacante sigue abierta», con su explicación.
class _AvisoSobreAzul extends StatelessWidget {
  const _AvisoSobreAzul({required this.titulo, required this.detalle, this.icono});

  final IconData? icono;
  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.11),
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        if (icono case final i?) Icon(i, color: Colors.white, size: 22),
        Text(titulo, style: AppTypography.heading3.copyWith(color: Colors.white)),
        Text(detalle, style: AppTypography.body.copyWith(color: AppColors.sobreAzulTexto)),
      ],
    ),
  );
}

/// El total en grande dentro de su vidrio.
class _VidrioDelTotal extends StatelessWidget {
  const _VidrioDelTotal({
    required this.titulo,
    required this.menores,
    required this.moneda,
    required this.nota,
    super.key,
  });

  final String titulo;
  final int menores;
  final String moneda;
  final String nota;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.11),
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextoClaro(titulo),
        DineroEnGrande(menores, moneda: moneda, tamano: 38),
        Text(nota, style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto)),
      ],
    ),
  );
}

/// «Egreso · el pago / Caja chica Matriz · efectivo / $900.00».
class _RenglonSobreAzul extends StatelessWidget {
  const _RenglonSobreAzul({required this.titulo, required this.detalle, required this.importe});

  final String titulo;
  final String detalle;
  final String importe;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.18))),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.bodyStrong.copyWith(color: Colors.white)),
              Text(detalle, style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto)),
            ],
          ),
        ),
        Text(
          importe,
          style: AppTypography.bodyStrong.copyWith(
            color: Colors.white,
            fontFeatures: AppTypography.dataFeatures,
          ),
        ),
      ],
    ),
  );
}

/// Un costo ya capturado: qué, cuánto, cómo y de dónde, con su ✕ para quitarlo.
class _RenglonDeCosto extends StatelessWidget {
  const _RenglonDeCosto({
    required this.costo,
    required this.moneda,
    required this.alEditar,
    required this.alQuitar,
    required this.llaveDeQuitar,
    super.key,
  });

  final _Costo costo;
  final String moneda;
  final VoidCallback? alEditar;
  final VoidCallback? alQuitar;
  final Key llaveDeQuitar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final muda = AppTypography.body.copyWith(color: colors.textMuted);

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdRadius,
        side: BorderSide(color: colors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alEditar,
        child: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.md),
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Icon(iconoDeCosto(costo.concepto), color: colors.accentText, size: 21),
              Expanded(flex: 4, child: Text(costo.concepto, style: AppTypography.bodyStrong)),
              Expanded(
                flex: 3,
                child: Text(
                  importeEnPantalla(costo.menores, moneda),
                  style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                ),
              ),
              Expanded(flex: 3, child: Text(costo.forma.nombre, style: muda)),
              Expanded(
                flex: 4,
                child: Text(costo.deDondeNombre, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              IconButton(
                key: llaveDeQuitar,
                tooltip: 'Quitar',
                onPressed: alQuitar,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

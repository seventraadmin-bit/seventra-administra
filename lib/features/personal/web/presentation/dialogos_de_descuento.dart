/// **Registrar, corregir, reprogramar, abonar y cancelar un préstamo o descuento** (Nómina 8D).
///
/// Las imágenes p8e-2, p8e-5, p8e-6 y p8e-8 son la referencia: a la izquierda, sobre el azul,
/// **cómo va a quedar**; a la derecha, lo que se captura. El plan lo calcula el motor (la vista
/// previa) con el calendario de pago de cada persona: aquí no se inventa ninguna fecha.
///
/// 🚫 Nada se borra: cancelar el saldo o un abono pide su motivo y queda en el historial.
library;

import 'dart:async';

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
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../modelos/descuento.dart';
import 'dialogos_de_nomina.dart';
import 'piezas_de_captura.dart';
import 'piezas_de_descuento.dart';
import 'piezas_de_personal.dart';

Future<DetalleDeDescuento?> mostrarRegistrarDescuento(
  BuildContext context, {
  required DondeDescuento donde,
}) => mostrarCuadro(context, _Descuento(donde: donde));

Future<DetalleDeDescuento?> mostrarCorregirDescuento(
  BuildContext context, {
  required DondeDescuento donde,
  required DetalleDeDescuento descuento,
}) => mostrarCuadro(context, _Descuento(donde: donde, corrige: descuento));

Future<DetalleDeDescuento?> mostrarReprogramarDescuento(
  BuildContext context, {
  required DondeDescuento donde,
  required DetalleDeDescuento descuento,
}) => mostrarCuadro(context, _Reprogramar(donde: donde, descuento: descuento));

Future<DetalleDeDescuento?> mostrarAbonarDescuento(
  BuildContext context, {
  required DondeDescuento donde,
  required DetalleDeDescuento descuento,
}) => mostrarCuadro(context, _Abono(donde: donde, descuento: descuento));

Future<DetalleDeDescuento?> mostrarCorregirAbono(
  BuildContext context, {
  required DondeDescuento donde,
  required DetalleDeDescuento descuento,
  required AbonoDeDescuento abono,
}) => mostrarCuadro(context, _Abono(donde: donde, descuento: descuento, corrige: abono));

Future<DetalleDeDescuento?> mostrarCancelarAbono(
  BuildContext context, {
  required DondeDescuento donde,
  required DetalleDeDescuento descuento,
  required AbonoDeDescuento abono,
}) => mostrarCuadro(context, _CancelarAbono(donde: donde, descuento: descuento, abono: abono));

Future<DetalleDeDescuento?> mostrarCancelarDescuento(
  BuildContext context, {
  required DondeDescuento donde,
  required DetalleDeDescuento descuento,
}) => mostrarCuadro(context, _Cancelar(donde: donde, descuento: descuento));

/// Los mismos topes que el motor.
const maximoDePagos = 104;
const _maximoDelConcepto = 160;
const _maximoDeLaNota = 1000;

/// Lo que tarda en pedirse la vista previa después de la última tecla.
const _esperaDeLaVistaPrevia = Duration(milliseconds: 350);

// ===========================================================================
// Lo común: el rechazo en su campo y lo que se elige
// ===========================================================================

mixin _CuadroDeDescuento<W extends StatefulWidget>
    on State<W>, DeclaraSuTrabajoSinGuardar<W>, CuadroQueGuarda<W> {
  DondeDescuento get donde;

  /// Lo que el motor rechazó, **en su campo**: la llave es el `field` que devuelve.
  final delServidor = <String, String>{};

  /// Los campos que este cuadro pinta; un rechazo de otro se dice junto a los botones.
  Set<String> get camposConLugar;

  ParaElegirDescuento? opciones;
  Failure? falloDeOpciones;

  Future<void> leerOpciones() async {
    setState(() => falloDeOpciones = null);

    final leidas = await donde.repositorio.paraElegir(donde.empresaId);

    if (!mounted) return;

    setState(() => leidas.when(ok: (o) => opciones = o, failure: (f) => falloDeOpciones = f));
  }

  /// 🔑 **Un rechazo nunca cierra el cuadro.** Si dice en qué campo, se pinta ahí; si no, junto
  /// a los botones.
  void rechazar(Failure fallo) {
    final mensaje = MensajesHumanos.deMutacion(fallo);
    final campo = fallo is ApiHttpFailure ? fallo.extra['field'] : null;

    setState(() {
      guardando = false;

      if (campo is String && camposConLugar.contains(campo)) {
        rechazo = null;
        delServidor[campo] = mensaje;
      } else {
        rechazo = mensaje;
      }
    });
  }

  void cambia(Iterable<String> llaves, [VoidCallback? cambio]) => setState(() {
    for (final l in llaves) {
      delServidor.remove(l);
    }
    cambio?.call();
  });

  List<Widget> avisoDeOpciones() => [
    if (falloDeOpciones case final f?)
      Row(
        children: [
          Expanded(
            child: Text(
              'No se pudo leer lo que se puede elegir. ${MensajesHumanos.deEmpresa(f)}',
              style: AppTypography.caption.copyWith(color: context.colors.error),
            ),
          ),
          TextButton(onPressed: leerOpciones, child: const Text('Intentar de nuevo')),
        ],
      ),
  ];

  /// «Operaciones · BBVA •••• 4821 · tiene $18,200.00».
  List<RisegSelectItem<String>> cuentasParaElegir({CuentaDelDescuento? laQueTenia}) {
    final items = [
      for (final c in opciones?.cuentas ?? const <CuentaFinanciera>[])
        RisegSelectItem(
          value: c.id!,
          label: [
            c.nombre,
            if (c.banco case final b?) b,
            if (c.ultimosCuatro case final u?) '•••• $u',
            'tiene ${importeEnPantalla(c.saldoMenores, c.moneda)}',
          ].join(' · '),
        ),
    ];

    return [
      ...items,
      if (laQueTenia case CuentaDelDescuento(id: final id?, :final nombre)
          when !items.any((i) => i.value == id))
        RisegSelectItem(value: id, label: nombre),
    ];
  }

  CuentaFinanciera? cuenta(String? id) =>
      opciones?.cuentas.where((c) => c.id == id).firstOrNull;

  /// Si no llegó ninguna cuenta: quien registra no puede ver las de Finanzas.
  String? get sinCuentas => opciones != null && opciones!.cuentas.isEmpty
      ? 'No hay cuentas que puedas elegir: hay que dar de alta una cuenta en Finanzas, con su '
            'saldo inicial.'
      : null;

  Widget ayuda(String texto, {IconData? icono}) {
    final muda = AppTypography.caption.copyWith(color: context.colors.textMuted);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        if (icono case final i?) Icon(i, size: 16, color: context.colors.textMuted),
        Expanded(child: Text(texto, style: muda)),
      ],
    );
  }

  Widget error(String? texto) => texto == null
      ? const SizedBox.shrink()
      : Text(texto, style: AppTypography.caption.copyWith(color: context.colors.error));

  /// La etiqueta de un grupo de botones: «Cómo se le entrega».
  Widget etiqueta(String texto) =>
      Text(texto, style: AppTypography.label.copyWith(color: context.colors.textMuted));
}

/// «Su siguiente nómina · jue 31/dic» y los días de pago que siguen. El valor vacío es «su
/// siguiente nómina»: no se manda `startsOn`.
List<RisegSelectItem<String>> _iniciosParaElegir(PlanPropuesto? plan, DiaDeNegocio? elegido) {
  final inicios = plan?.inicios ?? const <InicioPosible>[];
  final items = [
    for (final (i, x) in inicios.indexed)
      RisegSelectItem(
        value: i == 0 ? '' : x.dia.enTexto,
        label: [
          if (i == 0) 'Su siguiente nómina',
          if (x.nomina case final n?) n,
          diaDePagoCorto(x.dia),
        ].join(' · '),
      ),
  ];

  return [
    if (items.isEmpty) const RisegSelectItem(value: '', label: 'Su siguiente nómina'),
    ...items,
    if (elegido case final e? when !items.any((i) => i.value == e.enTexto))
      RisegSelectItem(value: e.enTexto, label: diaDePagoCorto(e)),
  ];
}

/// Lo que cabe en «En cuántos pagos»: sólo números.
final _soloNumeros = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)];

// ===========================================================================
// Registrar y corregir
// ===========================================================================

class _Descuento extends StatefulWidget {
  const _Descuento({required this.donde, this.corrige});

  final DondeDescuento donde;

  /// Nulo al registrar.
  final DetalleDeDescuento? corrige;

  @override
  State<_Descuento> createState() => _DescuentoState();
}

class _DescuentoState extends State<_Descuento>
    with
        DeclaraSuTrabajoSinGuardar<_Descuento>,
        CuadroQueGuarda<_Descuento>,
        _CuadroDeDescuento<_Descuento> {
  DetalleDeDescuento? get _antes => widget.corrige;
  bool get _corrige => _antes != null;

  final _hoy = DiaDeNegocio.hoy();

  late ClaseDeDescuento _clase = _antes?.clase ?? ClaseDeDescuento.prestamo;
  late CategoriaDeCobro? _categoria = _antes?.categoria;
  late final _concepto = TextEditingController(text: _antes?.concepto);
  String? _personaId;
  late final _importe = TextEditingController(
    text: switch (_antes) {
      final a? => textoDeMenores(a.importeMenores),
      null => '',
    },
  );
  late String? _cuentaId = _antes?.cuenta?.id;
  late FormaDeDescuento? _forma = _corrige ? _antes?.forma : FormaDeDescuento.transferencia;
  late DiaDeNegocio? _entregado = _antes?.entregado ?? _hoy;
  bool _enVarios = true;
  final _pagos = TextEditingController();
  DiaDeNegocio? _empiezaEn;
  final _motivo = TextEditingController();

  PlanPropuesto? _plan;
  String? _falloDelPlan;
  bool _leyendoElPlan = false;
  Timer? _espera;
  int _lecturaDelPlan = 0;

  late final String _alAbrir;

  String get _escrito => [
    _clase.codigo,
    _categoria?.codigo,
    _concepto.text,
    _personaId,
    _importe.text,
    _cuentaId,
    _forma?.codigo,
    _entregado?.enTexto,
    _enVarios,
    _pagos.text,
    _empiezaEn?.enTexto,
  ].join('|');

  @override
  DondeDescuento get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'descuento';

  @override
  Set<String> get camposConLugar => const {
    'employeeId',
    'kind',
    'category',
    'concept',
    'amountMinor',
    'deliveredOn',
    'accountId',
    'form',
    'installments',
    'startsOn',
    'reason',
  };

  @override
  String get queSePierde => switch (_antes) {
    final a? => 'la corrección de ${a.folio}',
    null => _prestamo ? 'el préstamo que estabas registrando' : 'el cobro que estabas registrando',
  };

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (_escrito != _alAbrir || _motivo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    leerOpciones();
  }

  @override
  void dispose() {
    _espera?.cancel();
    for (final c in [_concepto, _importe, _pagos, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _prestamo => _clase == ClaseDeDescuento.prestamo;

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  /// De una vez es un pago.
  int? get _cuantosPagos => _enVarios ? int.tryParse(_pagos.text.trim()) : 1;

  String get _moneda => _antes?.moneda ?? _plan?.moneda ?? 'MXN';

  String _dinero(int menores) => importeEnPantalla(menores, _moneda);

  PersonaParaDescuento? get _persona =>
      opciones?.personas.where((p) => p.id == _personaId).firstOrNull;

  // =========================================================================
  // La vista previa
  // =========================================================================

  /// Se pide al motor cada que cambia lo que la mueve; la última que llega es la que vale.
  void _pedirElPlan() {
    _espera?.cancel();

    final (persona, pagos) = (_personaId, _cuantosPagos);
    final menores = _menores;

    if (_corrige || persona == null || menores <= 0 || pagos == null || pagos < 1 || pagos > maximoDePagos) {
      setState(() {
        _lecturaDelPlan++;
        _plan = null;
        _falloDelPlan = null;
        _leyendoElPlan = false;
      });
      return;
    }

    setState(() => _leyendoElPlan = true);
    _espera = Timer(_esperaDeLaVistaPrevia, () async {
      final lectura = ++_lecturaDelPlan;
      final leido = await widget.donde.repositorio.vistaPrevia(
        widget.donde.empresaId,
        empleadoId: persona,
        importeMenores: menores,
        pagos: pagos,
        empiezaEn: _empiezaEn,
      );

      if (!mounted || lectura != _lecturaDelPlan) return;

      setState(() {
        _leyendoElPlan = false;
        leido.when(
          ok: (p) {
            _plan = p;
            _falloDelPlan = null;
          },
          failure: (f) {
            _plan = null;
            _falloDelPlan = MensajesHumanos.deEmpresa(f);
          },
        );
      });
    });
  }

  // =========================================================================
  // Lo que falta
  // =========================================================================

  Map<String, String> get _faltas {
    final f = <String, String>{};

    if (!_corrige && _personaId == null) f['employeeId'] = 'Elige a quién se le registra.';
    if (!_prestamo) {
      if (_categoria == null) f['category'] = 'Elige qué se le cobra.';
      if (_concepto.text.trim().isEmpty) f['concept'] = 'Escribe qué se le entregó o qué se dañó.';
    }
    if (_menores <= 0) f['amountMinor'] = 'Escribe cuánto.';

    switch (_entregado) {
      case null:
        f['deliveredOn'] = 'Elige cuándo se le entregó.';
      case final d when d.diasDesde(_hoy) > 0:
        f['deliveredOn'] = 'Esa fecha todavía no llega.';
    }

    if (_prestamo) {
      if (_cuentaId == null) f['accountId'] = sinCuentas ?? 'Elige de qué cuenta sale.';
      if (_forma == null) f['form'] = 'Elige cómo se le entrega.';
    }

    if (!_corrige) {
      switch (_cuantosPagos) {
        case null || < 1:
          f['installments'] = 'Escribe en cuántos pagos se le cobra.';
        case > maximoDePagos:
          f['installments'] = 'Se le cobra en hasta $maximoDePagos pagos.';
        case final n when n > _menores && _menores > 0:
          f['installments'] = 'Son más pagos que centavos: elige menos pagos.';
      }
    }

    if (_corrige && _motivo.text.trim().isEmpty) {
      f['reason'] = 'Escribe por qué lo corriges. Queda en el historial con lo de antes y lo de después.';
    }

    return f;
  }

  /// **Como en Finanzas: si la cuenta no alcanza, dice cuánto falta y no se registra.** Al
  /// corregir lo revisa el motor: aquí no se sabe cuánto de la cuenta ya era de este préstamo.
  String? get _faltaDeSaldo {
    if (_corrige || !_prestamo) return null;

    final c = cuenta(_cuentaId);
    if (c == null || _menores <= c.saldoMenores) return null;

    return '${c.nombre} tiene ${importeEnPantalla(c.saldoMenores, c.moneda)}: faltan '
        '${importeEnPantalla(_menores - c.saldoMenores, c.moneda)}.';
  }

  @override
  bool get listo => _faltas.isEmpty && _faltaDeSaldo == null;

  /// Lo del motor primero; lo de aquí, si ya se intentó guardar.
  String? _falta(String llave) => delServidor[llave] ?? (conFaltas ? _faltas[llave] : null);

  // =========================================================================
  // Cambiar
  // =========================================================================

  /// **Al cambiar de clase se limpia lo que ya no aplica**: un cobro no lleva cuenta, un
  /// préstamo no lleva qué se le cobra.
  void _elegirClase(ClaseDeDescuento c) => cambia(
    ['kind', 'category', 'concept', 'accountId', 'form'],
    () {
      _clase = c;
      _categoria = null;
      _concepto.clear();
      _cuentaId = null;
      _forma = c == ClaseDeDescuento.prestamo ? FormaDeDescuento.transferencia : null;
    },
  );

  void _elegirPersona(String? id) {
    cambia(['employeeId', 'startsOn'], () {
      _personaId = id;
      // LOS DÍAS DE PAGO SON DE SU CALENDARIO: los de otra persona ya no sirven.
      _empiezaEn = null;
    });
    _pedirElPlan();
  }

  void _cambiaElPlan(Iterable<String> llaves, [VoidCallback? cambio]) {
    cambia(llaves, cambio);
    _pedirElPlan();
  }

  // =========================================================================
  // Guardar
  // =========================================================================

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final hecho = switch (_antes) {
      final a? => await repositorio.corregir(
        empresaId,
        a.id,
        CorreccionDeDescuento(
          clase: _clase,
          categoria: _categoria,
          concepto: _concepto.text,
          importeMenores: _menores,
          entregado: _entregado!,
          cuentaId: _cuentaId,
          forma: _forma,
        ),
        version: a.version,
        motivo: _motivo.text,
      ),
      null => await repositorio.registrar(
        empresaId,
        DescuentoPorGuardar(
          empleadoId: _personaId!,
          clase: _clase,
          categoria: _categoria,
          concepto: _concepto.text,
          importeMenores: _menores,
          entregado: _entregado!,
          cuentaId: _cuentaId,
          forma: _forma,
          pagos: _cuantosPagos!,
          empiezaEn: _empiezaEn,
        ),
      ),
    };

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    alAzul: _corrige ? _azulDeCorregir() : _azulDeRegistrar(),
    titulo: _corrige ? 'Corregir ${_antes!.folio}' : '¿Qué le registras?',
    boton: _corrige ? 'Guardar corrección' : (_prestamo ? 'Registrar préstamo' : 'Registrar cobro'),
    sePuede: opciones != null,
    cuerpo: [
      ...avisoDeOpciones(),
      if (!_corrige) ...[
        EnFila([
          OpcionConCirculo(
            key: const Key('descuento-clase-prestamo'),
            titulo: 'Préstamo de dinero',
            detalle: 'Sale de una cuenta tuya y es un egreso en Finanzas',
            elegida: _prestamo,
            alElegir: () => _elegirClase(ClaseDeDescuento.prestamo),
          ),
          OpcionConCirculo(
            key: const Key('descuento-clase-cobro'),
            titulo: 'Cobrar algo que se le entregó',
            detalle: 'Uniforme, herramienta, equipo o algo que se dañó. No sale dinero',
            elegida: !_prestamo,
            alElegir: () => _elegirClase(ClaseDeDescuento.cobro),
          ),
        ]),
        RisegSelect<String>(
          key: const Key('descuento-persona'),
          label: 'Persona',
          value: _persona?.id,
          hint: opciones == null ? 'Leyendo…' : 'Elige a quién',
          errorText: _falta('employeeId'),
          enabled: opciones != null,
          items: [
            for (final p in opciones?.personas ?? const <PersonaParaDescuento>[])
              RisegSelectItem(value: p.id, label: p.enPantalla),
          ],
          onChanged: _elegirPersona,
        ),
      ],
      if (!_prestamo) ...[
        etiqueta('Qué se le cobra'),
        Align(
          alignment: Alignment.centerLeft,
          child: Segmentos(
            children: [
              for (final c in CategoriaDeCobro.values)
                Segmento(
                  key: Key('descuento-categoria-${c.codigo}'),
                  texto: c.nombre,
                  marcado: c == _categoria,
                  alPulsar: () => cambia(['category'], () => _categoria = c),
                ),
            ],
          ),
        ),
        error(_falta('category')),
        RisegTextField(
          key: const Key('descuento-concepto'),
          label: 'Qué se le entregó o qué se dañó',
          controller: _concepto,
          errorText: _falta('concept'),
          hint: 'Ej. 2 camisas y un pantalón',
          inputFormatters: [LengthLimitingTextInputFormatter(_maximoDelConcepto)],
          onChanged: (_) => cambia(['concept']),
        ),
      ],
      EnFila([
        CampoDeImporte(
          key: const Key('descuento-importe'),
          etiqueta: 'Cuánto',
          campo: _importe,
          falta: _falta('amountMinor'),
          alCambiar: () => _cambiaElPlan(['amountMinor', 'installments']),
        ),
        CampoDeFecha(
          key: const Key('descuento-entregado'),
          etiqueta: 'Se le entregó el',
          dia: _entregado,
          falta: _falta('deliveredOn'),
          alElegir: (d) => cambia(['deliveredOn'], () => _entregado = d),
        ),
      ]),
      if (_prestamo) ...[
        RisegSelect<String>(
          key: const Key('descuento-cuenta'),
          label: 'Sale de la cuenta',
          value: _cuentaId,
          hint: opciones == null ? 'Leyendo…' : 'Elige la cuenta',
          errorText: _faltaDeSaldo ?? _falta('accountId') ?? sinCuentas,
          enabled: opciones != null,
          items: cuentasParaElegir(laQueTenia: _antes?.cuenta),
          onChanged: (v) => cambia(['accountId'], () => _cuentaId = v),
        ),
        etiqueta('Cómo se le entrega'),
        Align(
          alignment: Alignment.centerLeft,
          child: Segmentos(
            children: [
              for (final f in FormaDeDescuento.alEntregar)
                Segmento(
                  key: Key('descuento-forma-${f.codigo}'),
                  texto: f.nombre,
                  marcado: f == _forma,
                  alPulsar: () => cambia(['form'], () => _forma = f),
                ),
            ],
          ),
        ),
        error(_falta('form')),
        RisegTextField(
          key: const Key('descuento-concepto'),
          label: 'Para qué (opcional)',
          controller: _concepto,
          errorText: _falta('concept'),
          inputFormatters: [LengthLimitingTextInputFormatter(_maximoDelConcepto)],
          onChanged: (_) => cambia(['concept']),
        ),
      ],
      if (!_corrige) _comoSeLeCobra(),
      if (_corrige) ...[
        _campoDelMotivo(),
        ayuda(
          'Lo que ya se cobró no cambia, y el importe no puede quedar abajo de eso. Si cambia el '
          'importe, los pagos que faltan se ajustan solos.'
          '${_antes!.esPrestamo ? ' Su egreso en Finanzas se corrige igual.' : ''}',
          icono: Icons.info_outline,
        ),
      ],
    ],
  );

  Widget _campoDelMotivo() => RisegTextField(
    key: const Key('descuento-motivo'),
    label: 'Por qué lo corriges',
    controller: _motivo,
    errorText: _falta('reason'),
    helperText: _falta('reason') == null ? 'Queda en el historial con lo de antes y lo de después.' : null,
    maxLines: 2,
    inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
    onChanged: (_) => cambia(['reason']),
  );

  Widget _comoSeLeCobra() {
    final cadaUno = switch ((_cuantosPagos, _menores)) {
      (final n?, final m) when n > 1 && m > 0 => '  →  ${_dinero(m ~/ n)} cada uno',
      _ => null,
    };

    return RecuadroAzul(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          const Text('¿Cómo se le cobra?', style: AppTypography.bodyStrong),
          Align(
            alignment: Alignment.centerLeft,
            child: Segmentos(
              children: [
                Segmento(
                  key: const Key('descuento-de-una-vez'),
                  texto: 'De una vez',
                  marcado: !_enVarios,
                  alPulsar: () => _cambiaElPlan(['installments'], () => _enVarios = false),
                ),
                Segmento(
                  key: const Key('descuento-en-varios'),
                  texto: 'En varios pagos',
                  marcado: _enVarios,
                  alPulsar: () => _cambiaElPlan(['installments'], () => _enVarios = true),
                ),
              ],
            ),
          ),
          EnFila([
            if (_enVarios)
              RisegTextField(
                key: const Key('descuento-pagos'),
                label: 'En cuántos pagos',
                controller: _pagos,
                errorText: _falta('installments'),
                helperText: cadaUno == null ? 'De 2 a $maximoDePagos' : cadaUno.trim(),
                keyboardType: TextInputType.number,
                inputFormatters: _soloNumeros,
                onChanged: (_) => _cambiaElPlan(['installments']),
              ),
            RisegSelect<String>(
              key: const Key('descuento-empieza'),
              label: 'Empieza en',
              value: _empiezaEn?.enTexto ?? '',
              errorText: delServidor['startsOn'],
              enabled: _plan != null,
              hint: 'Su siguiente nómina',
              items: _iniciosParaElegir(_plan, _empiezaEn),
              onChanged: (v) => _cambiaElPlan(
                ['startsOn'],
                () => _empiezaEn = v == null || v.isEmpty ? null : DiaDeNegocio.deTexto(v),
              ),
            ),
          ]),
          ayuda('Si en una nómina no le alcanza, la nómina te pregunta qué hacer antes de cerrarla.'),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- el azul

  List<Widget> _azulDeRegistrar() {
    final persona = _persona;
    final plan = _plan;
    final quien = persona == null ? null : ' a ${persona.corto}';

    return [
      ...encabezadoDelAzul(
        _prestamo ? Icons.payments_outlined : Icons.inventory_2_outlined,
        'Registrar',
        '${_prestamo ? 'Préstamo' : 'Cobro'}${quien ?? ''}',
        switch ((persona, plan)) {
          (final p?, final x?) => [
            'No. ${p.numero}',
            if (x.calendario case final c?) c,
            if (x.frecuencia case final f?) f,
          ].join(' · '),
          (final p?, null) => 'No. ${p.numero}',
          _ => 'Elige a quién y cuánto: aquí ves cómo se le cobra.',
        },
      ),
      if (_falloDelPlan case final f?)
        TextoClaro(f)
      else if (plan == null)
        TextoClaro(_leyendoElPlan ? 'Calculando su plan…' : 'Aquí aparece su plan de pagos.')
      else ...[
        VidrioDelAzul(
          key: const Key('descuento-se-le-cobra'),
          titulo: 'Se le cobra',
          valor: pagosEnPalabras(plan.plan, plan.moneda),
          nota: _empiezaEn == null
              ? 'de su nómina, empezando en la siguiente'
              : 'de su nómina, empezando el ${diaDePagoCorto(_empiezaEn!)}',
        ),
        const SizedBox(height: AppSpacing.md),
        PlanEnElAzul(key: const Key('descuento-plan'), plan: plan.plan, moneda: plan.moneda),
        const SizedBox(height: AppSpacing.md),
        if (plan.calendario == null)
          const TextoClaro(
            'No tiene calendario de pago: no entra a ninguna nómina hasta que se le asigne uno.',
          )
        else
          const TextoClaro(
            'Las fechas salen de su calendario de pago. Si cambia de calendario, el plan se mueve '
            'con él.',
          ),
        if (plan.ultimaNominaMenores case final u?) ...[
          const SizedBox(height: AppSpacing.sm),
          TextoClaro('Su última nómina fue de unos ${importeEnPantalla(u, plan.moneda)} antes de descuentos.'),
        ],
      ],
    ];
  }

  List<Widget> _azulDeCorregir() {
    final a = _antes!;
    final cambiaImporte = _menores != a.importeMenores;

    return [
      ...encabezadoDelAzul(Icons.edit_outlined, 'Corregir', '${a.folio} · ${a.queEs}', '${a.nombre} · No. ${a.numero}'),
      VidrioDelAzul(
        key: const Key('descuento-importe-nuevo'),
        titulo: cambiaImporte ? 'El importe pasa a' : 'Importe',
        valor: _dinero(_menores),
        nota: cambiaImporte ? 'antes ${_dinero(a.importeMenores)}' : 'no cambia',
      ),
      const SizedBox(height: AppSpacing.md),
      RenglonDelAzul('Cobrado', _dinero(a.cobradoMenores)),
      RenglonDelAzul('Le falta pagar', _dinero((_menores - a.cobradoMenores).clamp(0, _menores))),
      if (a.egreso case final e?) ...[
        const SizedBox(height: AppSpacing.md),
        TextoClaro('Su egreso ${e.folio} se corrige igual: no se duplica.'),
      ],
    ];
  }
}

// ===========================================================================
// Reprogramar
// ===========================================================================

class _Reprogramar extends StatefulWidget {
  const _Reprogramar({required this.donde, required this.descuento});

  final DondeDescuento donde;
  final DetalleDeDescuento descuento;

  @override
  State<_Reprogramar> createState() => _ReprogramarState();
}

class _ReprogramarState extends State<_Reprogramar>
    with
        DeclaraSuTrabajoSinGuardar<_Reprogramar>,
        CuadroQueGuarda<_Reprogramar>,
        _CuadroDeDescuento<_Reprogramar> {
  DetalleDeDescuento get _d => widget.descuento;

  late final _pagos = TextEditingController(text: '${_d.pendientes.length.clamp(1, maximoDePagos)}');
  DiaDeNegocio? _empiezaEn;
  final _motivo = TextEditingController();

  PlanPropuesto? _plan;
  String? _falloDelPlan;
  Timer? _espera;
  int _lecturaDelPlan = 0;

  late final String _alAbrir = _pagos.text;

  @override
  DondeDescuento get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'reprogramar';

  @override
  Set<String> get camposConLugar => const {'installments', 'startsOn', 'reason'};

  @override
  String get queSePierde => 'la reprogramación de ${_d.folio}';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (_pagos.text != _alAbrir || _empiezaEn != null || _motivo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _pedirElPlan();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _pagos.dispose();
    _motivo.dispose();
    super.dispose();
  }

  int? get _cuantos => int.tryParse(_pagos.text.trim());

  String _dinero(int m) => importeEnPantalla(m, _d.moneda);

  void _pedirElPlan() {
    _espera?.cancel();

    final pagos = _cuantos;
    if (pagos == null || pagos < 1 || pagos > maximoDePagos || pagos > _d.pendienteMenores) {
      setState(() {
        _lecturaDelPlan++;
        _plan = null;
      });
      return;
    }

    _espera = Timer(_esperaDeLaVistaPrevia, () async {
      final lectura = ++_lecturaDelPlan;
      final leido = await widget.donde.repositorio.vistaPrevia(
        widget.donde.empresaId,
        empleadoId: _d.empleadoId,
        importeMenores: _d.pendienteMenores,
        pagos: pagos,
        empiezaEn: _empiezaEn,
      );

      if (!mounted || lectura != _lecturaDelPlan) return;

      setState(
        () => leido.when(
          ok: (p) {
            _plan = p;
            _falloDelPlan = null;
          },
          failure: (f) {
            _plan = null;
            _falloDelPlan = MensajesHumanos.deEmpresa(f);
          },
        ),
      );
    });
  }

  Map<String, String> get _faltas => {
    if (_cuantos case null || < 1)
      'installments': 'Escribe en cuántos pagos.'
    else if (_cuantos! > maximoDePagos)
      'installments': 'Se le cobra en hasta $maximoDePagos pagos.'
    else if (_cuantos! > _d.pendienteMenores)
      'installments': 'Son más pagos que centavos: elige menos pagos.',
    if (_motivo.text.trim().isEmpty) 'reason': 'Escribe por qué. Queda en el historial.',
  };

  @override
  bool get listo => _faltas.isEmpty;

  String? _falta(String llave) => delServidor[llave] ?? (conFaltas ? _faltas[llave] : null);

  @override
  Future<void> mandar() async {
    final r = await widget.donde.repositorio.reprogramar(
      widget.donde.empresaId,
      _d.id,
      version: _d.version,
      motivo: _motivo.text,
      pagos: _cuantos!,
      empiezaEn: _empiezaEn,
    );

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final pendientes = _d.pendientes;
    final cadaUno = switch (_cuantos) {
      final n? when n > 0 && n <= _d.pendienteMenores => '${_dinero(_d.pendienteMenores ~/ n)} cada uno',
      _ => null,
    };
    final enBorrador = _d.enLaNomina;

    return cuadroDeDosLados(
      titulo: '¿Cómo se le cobra lo que falta?',
      boton: 'Reprogramar',
      alAzul: [
        ...encabezadoDelAzul(
          Icons.event_outlined,
          'Reprogramar',
          '${_d.folio} · ${_d.queEs}',
          '${_d.nombre} · No. ${_d.numero}',
        ),
        VidrioDelAzul(
          key: const Key('reprogramar-lo-que-falta'),
          titulo: 'Lo que falta se reparte de nuevo',
          valor: _dinero(_d.pendienteMenores),
          nota: 'lo cobrado no cambia',
        ),
        if (pendientes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          const TextoClaro('Hoy'),
          const SizedBox(height: AppSpacing.xs),
          PlanEnElAzul(plan: pendientes, moneda: _d.moneda),
        ],
        const SizedBox(height: AppSpacing.md),
        const TextoClaro('Quedaría'),
        const SizedBox(height: AppSpacing.xs),
        if (_plan case final p?)
          PlanEnElAzul(key: const Key('reprogramar-plan'), plan: p.plan, moneda: p.moneda)
        else
          TextoClaro(_falloDelPlan ?? 'Escribe en cuántos pagos: aquí ves cómo queda.'),
      ],
      cuerpo: [
        EnFila([
          RisegTextField(
            key: const Key('reprogramar-pagos'),
            label: 'En cuántos pagos',
            controller: _pagos,
            errorText: _falta('installments'),
            helperText: cadaUno,
            keyboardType: TextInputType.number,
            inputFormatters: _soloNumeros,
            onChanged: (_) {
              cambia(['installments']);
              _pedirElPlan();
            },
          ),
          RisegSelect<String>(
            key: const Key('reprogramar-empieza'),
            label: 'Empieza en',
            value: _empiezaEn?.enTexto ?? '',
            errorText: delServidor['startsOn'],
            enabled: _plan != null,
            items: _iniciosParaElegir(_plan, _empiezaEn),
            onChanged: (v) {
              cambia(['startsOn'], () => _empiezaEn = v == null || v.isEmpty ? null : DiaDeNegocio.deTexto(v));
              _pedirElPlan();
            },
          ),
        ]),
        RisegTextField(
          key: const Key('reprogramar-motivo'),
          label: 'Por qué',
          controller: _motivo,
          errorText: _falta('reason'),
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
          onChanged: (_) => cambia(['reason']),
        ),
        CajaDeRenglones(
          titulo: 'Lo que pasa al reprogramar',
          renglones: [
            (
              'El plan viejo no se borra',
              'sus pagos pendientes quedan cancelados en el historial',
            ),
            (
              'La nómina en borrador se ajusta sola',
              switch ((enBorrador, _plan?.plan.firstOrNull)) {
                (final b?, final nuevo?) when b.enBorrador && nuevo.nomina == b.nomina =>
                  '${b.nomina} pasa de cobrarle ${_dinero(b.importeMenores)} a '
                      '${_dinero(nuevo.importeMenores)}',
                (final b?, _) when b.enBorrador => '${b.nomina} se ajusta con el plan nuevo',
                _ => 'si tiene una en borrador, toma el pago nuevo',
              },
            ),
            (
              'Una nómina cerrada no se toca',
              'si ya se cerró, el cambio empieza en la siguiente',
            ),
          ],
        ),
      ],
    );
  }
}

// ===========================================================================
// Abonar y corregir un abono
// ===========================================================================

class _Abono extends StatefulWidget {
  const _Abono({required this.donde, required this.descuento, this.corrige});

  final DondeDescuento donde;
  final DetalleDeDescuento descuento;

  /// Nulo al abonar.
  final AbonoDeDescuento? corrige;

  @override
  State<_Abono> createState() => _AbonoState();
}

class _AbonoState extends State<_Abono>
    with DeclaraSuTrabajoSinGuardar<_Abono>, CuadroQueGuarda<_Abono>, _CuadroDeDescuento<_Abono> {
  DetalleDeDescuento get _d => widget.descuento;
  AbonoDeDescuento? get _antes => widget.corrige;
  bool get _corrige => _antes != null;

  final _hoy = DiaDeNegocio.hoy();

  late final _importe = TextEditingController(
    text: switch (_antes) {
      final a? => textoDeMenores(a.importeMenores),
      null => '',
    },
  );
  late DiaDeNegocio? _cuando = _antes?.pagadoEl ?? _hoy;

  /// 🚫 **NO SE PROPONE**: cómo pagó lo dice quien lo recibió.
  late FormaDeDescuento? _forma = _antes?.forma;
  late String? _cuentaId = _antes?.cuenta?.id;
  late final _nota = TextEditingController(text: _antes?.notas);
  final _motivo = TextEditingController();

  late final String _alAbrir;

  String get _escrito =>
      [_importe.text, _cuando?.enTexto, _forma?.codigo, _cuentaId, _nota.text].join('|');

  @override
  DondeDescuento get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'abono';

  @override
  Set<String> get camposConLugar => const {'amountMinor', 'paidOn', 'form', 'accountId', 'notes', 'reason'};

  @override
  String get queSePierde => _corrige ? 'la corrección del abono' : 'el abono que estabas registrando';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (_escrito != _alAbrir || _motivo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    leerOpciones();
  }

  @override
  void dispose() {
    for (final c in [_importe, _nota, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  String _dinero(int m) => importeEnPantalla(m, _d.moneda);

  Map<String, String> get _faltas {
    final f = <String, String>{};

    if (!_corrige) {
      if (_menores <= 0) {
        f['amountMinor'] = 'Escribe cuánto abona.';
      } else if (_menores > _d.pendienteMenores) {
        f['amountMinor'] = _d.comprometidoMenores > 0
            ? 'Puedes abonar hasta ${_dinero(_d.pendienteMenores)}: lo demás ya está en una nómina '
                  'cerrada.'
            : 'Debe ${_dinero(_d.pendienteMenores)}: el abono no puede ser mayor.';
      }
    }

    switch (_cuando) {
      case null:
        f['paidOn'] = 'Elige cuándo pagó.';
      case final d when d.diasDesde(_hoy) > 0:
        f['paidOn'] = 'Esa fecha todavía no llega.';
    }
    if (_forma == null) f['form'] = 'Elige cómo pagó.';
    if (_cuentaId == null) f['accountId'] = sinCuentas ?? 'Elige a qué cuenta entra.';
    if (_corrige && _motivo.text.trim().isEmpty) {
      f['reason'] = 'Escribe por qué lo corriges. Queda en el historial.';
    }

    return f;
  }

  @override
  bool get listo => _faltas.isEmpty;

  String? _falta(String llave) => delServidor[llave] ?? (conFaltas ? _faltas[llave] : null);

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final abono = AbonoPorGuardar(
      // AL CORREGIR, EL IMPORTE NO SE MANDA: no cambia.
      importeMenores: _corrige ? null : _menores,
      pagadoEl: _cuando!,
      forma: _forma!,
      cuentaId: _cuentaId!,
      notas: _nota.text,
    );
    final hecho = switch (_antes) {
      final a? => await repositorio.corregirAbono(
        empresaId,
        _d.id,
        a.id,
        abono,
        version: _d.version,
        motivo: _motivo.text,
      ),
      null => await repositorio.abonar(empresaId, _d.id, abono, version: _d.version),
    };

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final queda = (_d.pendienteMenores - _menores).clamp(0, _d.pendienteMenores);
    final nombreDeLaCuenta = cuenta(_cuentaId)?.nombre ?? _antes?.cuenta?.nombre;
    final enBorrador = _d.enLaNomina;

    return cuadroDeDosLados(
      titulo: _corrige ? 'Corregir el abono' : 'Abonar fuera de nómina',
      boton: _corrige ? 'Guardar corrección' : 'Registrar abono',
      sePuede: opciones != null,
      alAzul: [
        InicialesRedondas(id: _d.empleadoId, nombre: _d.nombre, lado: 52),
        const SizedBox(height: AppSpacing.md),
        RotuloClaro('${_d.folio} · ${_d.queEs}'),
        Text(_d.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro(['No. ${_d.numero}', if (_d.concepto case final c?) c].join(' · ')),
        const SizedBox(height: AppSpacing.lg),
        if (_corrige) ...[
          VidrioDelAzul(
            key: const Key('abono-importe'),
            titulo: 'El abono',
            valor: _dinero(_antes!.importeMenores),
            nota: 'el importe no cambia: si está mal, cancélalo y registra otro',
          ),
          if (_antes!.ingresoFolio case final i?) ...[
            const SizedBox(height: AppSpacing.md),
            TextoClaro('Su ingreso $i se corrige igual: no se duplica.'),
          ],
        ] else ...[
          VidrioDelAzul(
            key: const Key('abono-le-falta'),
            titulo: 'Le falta pagar',
            valor: _dinero(_d.pendienteMenores),
            nota: 'de ${_dinero(_d.importeMenores)} · ${_d.pagosCobrados} de ${_d.pagos} pagos cobrados',
          ),
          const SizedBox(height: AppSpacing.md),
          RenglonDelAzul('Con este abono', '− ${_dinero(_menores)}'),
          RenglonDelAzul('Le queda', _dinero(queda)),
          const SizedBox(height: AppSpacing.md),
          if (_menores > 0 && queda == 0)
            TextoClaro(
              [
                'Queda liquidado y pasa a la pestaña «Liquidados».',
                if (enBorrador case final b? when b.enBorrador)
                  'Su pago ${b.numero ?? ''}, que estaba en ${b.nomina} (borrador), se quita solo '
                      'de esa nómina.',
              ].join(' '),
            )
          else
            const TextoClaro('Lo que abona se quita del final de su plan: termina antes.'),
        ],
      ],
      cuerpo: [
        ...avisoDeOpciones(),
        EnFila([
          if (_corrige)
            DatoFijo(etiqueta: 'Cuánto', valor: _dinero(_antes!.importeMenores))
          else
            CampoDeImporte(
              key: const Key('abono-cuanto'),
              etiqueta: 'Cuánto',
              campo: _importe,
              falta: _falta('amountMinor'),
              alCambiar: () => cambia(['amountMinor']),
            ),
          CampoDeFecha(
            key: const Key('abono-cuando'),
            etiqueta: 'Cuándo',
            dia: _cuando,
            falta: _falta('paidOn'),
            alElegir: (d) => cambia(['paidOn'], () => _cuando = d),
          ),
        ]),
        if (!_corrige)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('abono-todo'),
              onPressed: () => cambia(['amountMinor'], () => _importe.text = textoDeMenores(_d.pendienteMenores)),
              child: Text('Todo lo que debe: ${_dinero(_d.pendienteMenores)}'),
            ),
          ),
        etiqueta('Cómo pagó'),
        Align(
          alignment: Alignment.centerLeft,
          child: Segmentos(
            children: [
              for (final f in FormaDeDescuento.alAbonar)
                Segmento(
                  key: Key('abono-forma-${f.codigo}'),
                  texto: f.nombre,
                  marcado: f == _forma,
                  alPulsar: () => cambia(['form'], () => _forma = f),
                ),
            ],
          ),
        ),
        error(_falta('form')),
        RisegSelect<String>(
          key: const Key('abono-cuenta'),
          label: 'Entra a la cuenta',
          value: _cuentaId,
          hint: opciones == null ? 'Leyendo…' : 'Elige la cuenta',
          errorText: _falta('accountId') ?? sinCuentas,
          enabled: opciones != null,
          items: cuentasParaElegir(laQueTenia: _antes?.cuenta),
          onChanged: (v) => cambia(['accountId'], () => _cuentaId = v),
        ),
        RisegTextField(
          key: const Key('abono-nota'),
          label: 'Nota (opcional)',
          controller: _nota,
          errorText: _falta('notes'),
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(_maximoDeLaNota)],
          onChanged: (_) => cambia(['notes']),
        ),
        if (_corrige)
          RisegTextField(
            key: const Key('abono-motivo'),
            label: 'Por qué lo corriges',
            controller: _motivo,
            errorText: _falta('reason'),
            maxLines: 2,
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => cambia(['reason']),
          ),
        AvisoDeDinero(
          tono: TonoDelAviso.ambar,
          titulo: 'Es un ingreso en Finanzas',
          detalle:
              '${_antes?.ingresoFolio ?? 'ING-…'} en ${nombreDeLaCuenta ?? 'la cuenta que elijas'}. '
              'Se corrige y se cancela desde el descuento, no desde Finanzas.',
        ),
      ],
    );
  }
}

// ===========================================================================
// Cancelar un abono
// ===========================================================================

class _CancelarAbono extends StatefulWidget {
  const _CancelarAbono({required this.donde, required this.descuento, required this.abono});

  final DondeDescuento donde;
  final DetalleDeDescuento descuento;
  final AbonoDeDescuento abono;

  @override
  State<_CancelarAbono> createState() => _CancelarAbonoState();
}

class _CancelarAbonoState extends State<_CancelarAbono>
    with
        DeclaraSuTrabajoSinGuardar<_CancelarAbono>,
        CuadroQueGuarda<_CancelarAbono>,
        _CuadroDeDescuento<_CancelarAbono> {
  final _motivo = TextEditingController();

  DetalleDeDescuento get _d => widget.descuento;
  AbonoDeDescuento get _a => widget.abono;

  @override
  DondeDescuento get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'cancelar-abono';

  @override
  Set<String> get camposConLugar => const {'reason'};

  @override
  String get queSePierde => 'la cancelación del abono';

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
    final r = await widget.donde.repositorio.cancelarAbono(
      widget.donde.empresaId,
      _d.id,
      _a.id,
      version: _d.version,
      motivo: _motivo.text,
    );

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    String dinero(int m) => importeEnPantalla(m, _d.moneda);

    return cuadroDeDosLados(
      titulo: '¿Por qué se cancela el abono?',
      boton: 'Cancelar el abono',
      destruye: true,
      alAzul: [
        ...encabezadoDelAzul(
          Icons.cancel_outlined,
          'Cancelar un abono',
          '${dinero(_a.importeMenores)} · ${fechaDeNegocioCorta(_a.pagadoEl)}',
          '${_d.folio} · ${_d.nombre}',
        ),
        RenglonDelAzul('Le falta pagar hoy', dinero(_d.saldoMenores)),
        RenglonDelAzul('Vuelve a deber', '+ ${dinero(_a.importeMenores)}'),
        RenglonDelAzul('Le faltaría pagar', dinero(_d.saldoMenores + _a.importeMenores)),
      ],
      cuerpo: [
        RisegTextField(
          key: const Key('cancelar-abono-motivo'),
          label: 'Motivo',
          controller: _motivo,
          errorText: delServidor['reason'] ??
              (conFaltas && !listo ? 'El motivo es obligatorio para cancelar.' : null),
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
          onChanged: (_) => cambia(['reason']),
        ),
        CajaDeRenglones(
          titulo: 'Lo que pasa',
          renglones: [
            (
              _a.ingresoFolio == null ? 'Su ingreso se cancela' : 'Su ingreso ${_a.ingresoFolio} se cancela',
              'el dinero sale otra vez de ${_a.cuenta?.nombre ?? 'la cuenta'}',
            ),
            ('Lo que pagaba vuelve a deberse', 'se agrega al final de su plan'),
            ('No se borra', 'queda en el descuento como cancelado, con su motivo, quién y cuándo'),
          ],
        ),
      ],
    );
  }
}

// ===========================================================================
// Cancelar el saldo
// ===========================================================================

class _Cancelar extends StatefulWidget {
  const _Cancelar({required this.donde, required this.descuento});

  final DondeDescuento donde;
  final DetalleDeDescuento descuento;

  @override
  State<_Cancelar> createState() => _CancelarState();
}

class _CancelarState extends State<_Cancelar>
    with
        DeclaraSuTrabajoSinGuardar<_Cancelar>,
        CuadroQueGuarda<_Cancelar>,
        _CuadroDeDescuento<_Cancelar> {
  final _motivo = TextEditingController();

  DetalleDeDescuento get _d => widget.descuento;

  @override
  DondeDescuento get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'cancelar-descuento';

  @override
  Set<String> get camposConLugar => const {'reason'};

  @override
  String get queSePierde => 'la cancelación de ${_d.folio}';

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
      _d.id,
      version: _d.version,
      motivo: _motivo.text,
    );

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  /// Como el motor: sin nada cobrado, abonado ni en una nómina cerrada, el egreso se cancela.
  bool get _nadaCobrado => _d.cobradoMenores == 0 && _d.comprometidoMenores == 0;

  @override
  Widget build(BuildContext context) {
    String dinero(int m) => importeEnPantalla(m, _d.moneda);
    final pendientes = _d.pendientes.length;
    final enBorrador = _d.enLaNomina;
    final egreso = _d.egreso;

    return cuadroDeDosLados(
      titulo: '¿Por qué se cancela?',
      boton: 'Cancelar el saldo',
      destruye: true,
      alAzul: [
        ...encabezadoDelAzul(
          Icons.cancel_outlined,
          'Cancelar el saldo',
          '${_d.folio} · ${_d.queEs}',
          '${_d.nombre} · No. ${_d.numero}',
        ),
        RenglonDelAzul(_d.esPrestamo ? 'Se le entregó' : 'Se le cobraba', dinero(_d.importeMenores)),
        RenglonDelAzul('Cobrado', dinero(_d.cobradoMenores)),
        RenglonDelAzul('Se deja de cobrar', dinero(_d.pendienteMenores)),
        const SizedBox(height: AppSpacing.md),
        if (egreso case final e? when _d.esPrestamo && !e.cancelado)
          TextoClaro(
            _nadaCobrado
                ? 'Como no se le ha cobrado nada, también se cancela su egreso ${e.folio} y el dinero '
                      'vuelve a ${e.cuenta ?? _d.cuenta?.nombre ?? 'su cuenta'}. Si ya se le hubiera '
                      'cobrado algo, el egreso se queda y sólo se perdona lo que falta.'
                : 'Como ya se le cobró algo, su egreso ${e.folio} se queda: sólo se perdona lo que '
                      'falta.',
          ),
        if (_d.comprometidoMenores > 0) ...[
          const SizedBox(height: AppSpacing.sm),
          TextoClaro(
            '${dinero(_d.comprometidoMenores)} ya están en una nómina cerrada: se cobran al pagarla.',
          ),
        ],
      ],
      cuerpo: [
        RisegTextField(
          key: const Key('cancelar-descuento-motivo'),
          label: 'Motivo',
          controller: _motivo,
          errorText: delServidor['reason'] ??
              (conFaltas && !listo ? 'El motivo es obligatorio para cancelar.' : null),
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
          onChanged: (_) => cambia(['reason']),
        ),
        CajaDeRenglones(
          titulo: 'Lo que pasa',
          renglones: [
            (
              switch (pendientes) {
                0 => 'No le quedan pagos pendientes',
                1 => 'Su pago pendiente se cancela',
                final n => 'Sus $n pagos pendientes se cancelan',
              },
              switch (enBorrador) {
                final b? when b.enBorrador => 'y el de ${b.nomina} (borrador) se quita solo',
                _ => 'ninguna nómina se lo vuelve a cobrar',
              },
            ),
            ('No se borra', 'va a la pestaña «Cancelados» con su motivo, quién y cuándo'),
            ('Lo cobrado, si hubiera, se queda', 'y sigue en las nóminas que lo cobraron'),
          ],
        ),
      ],
    );
  }
}

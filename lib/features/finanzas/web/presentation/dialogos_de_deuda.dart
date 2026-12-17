/// **Registrar, corregir y cancelar una deuda** (Finanzas 2), con cómo va a quedar a la vista.
library;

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
import '../modelos/deudas.dart';
import '../modelos/finanzas.dart';
import 'cuadro_que_guarda.dart';
import 'piezas_de_deudas.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

Future<Deuda?> mostrarRegistrarDeuda(
  BuildContext context, {
  required DondeFinanzas donde,
  required TipoDeDeuda tipo,
}) => mostrarCuadro(context, _Deuda(donde: donde, tipo: tipo));

/// Su tipo, su importe y con cuánto empezó no cambian: lo demás sí, con motivo.
Future<Deuda?> mostrarCorregirDeuda(
  BuildContext context, {
  required DondeFinanzas donde,
  required Deuda deuda,
}) => mostrarCuadro(context, _Deuda(donde: donde, tipo: deuda.tipo, corrige: deuda));

Future<Deuda?> mostrarCancelarDeuda(
  BuildContext context, {
  required DondeFinanzas donde,
  required Deuda deuda,
}) => mostrarCuadro(context, _Cancelar(donde: donde, deuda: deuda));

/// «Cada cuánto se paga», con lo que no es una frecuencia: sin fecha, o una sola vez.
enum _ComoSePaga {
  sinFecha('Sin fecha de pago'),
  unaVez('En un solo pago'),
  semanal('Cada semana'),
  quincenal('Cada quincena'),
  mensual('Cada mes'),
  anual('Cada año');

  const _ComoSePaga(this.nombre);

  final String nombre;

  FrecuenciaDePago? get frecuencia => switch (this) {
    semanal => FrecuenciaDePago.semanal,
    quincenal => FrecuenciaDePago.quincenal,
    mensual => FrecuenciaDePago.mensual,
    anual => FrecuenciaDePago.anual,
    _ => null,
  };

  bool get periodico => frecuencia != null;

  static _ComoSePaga de(PlanDePagos? plan) => switch (plan?.frecuencia) {
    final f? => values.firstWhere((c) => c.frecuencia == f),
    null when plan?.ultimo != null => unaVez,
    null => sinFecha,
  };
}

/// Lo que no entró a ninguna cuenta: lo pagaron directo a la agencia, por ejemplo.
const _aNinguna = '';

/// `45`, `78.4`. Nulo si no es un porcentaje con hasta dos decimales.
num? _porcentaje(String texto) {
  final limpio = texto.trim();
  if (!RegExp(r'^\d{1,4}(\.\d{1,2})?$').hasMatch(limpio)) return null;

  return num.parse(limpio);
}

String _textoDe(int? menores) => menores == null ? '' : textoDeMenores(menores);

// ===========================================================================
// Registrar y corregir
// ===========================================================================

class _Deuda extends StatefulWidget {
  const _Deuda({required this.donde, required this.tipo, this.corrige});

  final DondeFinanzas donde;
  final TipoDeDeuda tipo;

  /// Nula al registrar.
  final Deuda? corrige;

  @override
  State<_Deuda> createState() => _DeudaState();
}

class _DeudaState extends State<_Deuda> with DeclaraSuTrabajoSinGuardar<_Deuda>, CuadroQueGuarda {
  Deuda? get _antes => widget.corrige;
  TipoDeDeuda get _tipo => widget.tipo;
  bool get _tarjeta => _tipo.esTarjeta;
  bool get _registra => _antes == null;

  late final _nombre = TextEditingController(text: _antes?.nombre);
  late final _aQuien = TextEditingController(text: _antes?.aQuien);
  late final _ultimos = TextEditingController(text: _antes?.tarjeta?.ultimosCuatro);
  late final _limite = TextEditingController(text: _textoDe(_antes?.tarjeta?.limiteMenores));
  final _original = TextEditingController();
  final _debe = TextEditingController();
  late final _corte = TextEditingController(text: '${_antes?.tarjeta?.diaDeCorte ?? ''}');
  late final _dias = TextEditingController(text: '${_antes?.tarjeta?.dias ?? ''}');
  late final _cadaUno = TextEditingController(text: _textoDe(_antes?.plan?.cadaUnoMenores));
  late final _tasa = TextEditingController(
    text: _antes?.tasa == null ? '' : numeroEnTexto(_antes!.tasa!.porciento),
  );
  late final _sobreQue = TextEditingController(text: _antes?.tasa?.referencia);
  late final _cat = TextEditingController(
    text: _antes?.cat == null ? '' : numeroEnTexto(_antes!.cat!.porciento),
  );
  late final _referencia = TextEditingController(text: _antes?.referencia);
  late final _notas = TextEditingController(text: _antes?.observaciones);
  final _motivo = TextEditingController();

  /// Lo aprobado: «Es nuevo» ya marcado.
  bool _esNueva = true;

  DiaDeNegocio? _desde;
  late DiaDeNegocio? _empezo = _antes?.empezo;
  String? _entroA;
  String _moneda = 'MXN';
  late ReglaDeLimite? _regla = _antes?.tarjeta?.regla;
  late bool _yaPague = _antes?.tarjeta?.pagoDelMesHecho ?? false;
  late _ComoSePaga _comoSePaga = _ComoSePaga.de(_antes?.plan);
  late DiaDeNegocio? _primero = _antes?.plan?.primero;
  late DiaDeNegocio? _ultimo = _antes?.plan?.ultimo;
  late ClaseDeTasa? _claseDeTasa = _antes?.tasa?.clase;
  late bool _masIva = _antes?.tasa?.masIva ?? false;
  late bool _catConIva = _antes?.cat?.conIva ?? false;

  /// Abierto de entrada si ya trae algo del contrato.
  late bool _conContrato =
      _antes != null &&
      (_antes!.tasa != null ||
          _antes!.cat != null ||
          _antes!.referencia != null ||
          _antes!.observaciones != null);

  /// Sólo una nueva que no es tarjeta pregunta a qué cuenta entró el dinero.
  List<CuentaFinanciera>? _cuentas;
  Failure? _fallo;

  late final String _alAbrir;

  String get _escrito => [
    for (final c in [
      _nombre,
      _aQuien,
      _ultimos,
      _limite,
      _original,
      _debe,
      _corte,
      _dias,
      _cadaUno,
      _tasa,
      _sobreQue,
      _cat,
      _referencia,
      _notas,
      _motivo,
    ])
      c.text,
    _esNueva,
    _desde?.enTexto,
    _empezo?.enTexto,
    _entroA,
    _moneda,
    _regla,
    _yaPague,
    _comoSePaga,
    _primero?.enTexto,
    _ultimo?.enTexto,
    _claseDeTasa,
    _masIva,
    _catConIva,
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'deuda';

  @override
  String get queSePierde => _registra
      ? '${_tipo.conArticulo} que estabas registrando'
      : 'la corrección de ${_antes!.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    if (_registra && !_tarjeta) _leer();
  }

  @override
  void dispose() {
    for (final c in [
      _nombre,
      _aQuien,
      _ultimos,
      _limite,
      _original,
      _debe,
      _corte,
      _dias,
      _cadaUno,
      _tasa,
      _sobreQue,
      _cat,
      _referencia,
      _notas,
      _motivo,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _leer() async {
    setState(() => _fallo = null);

    final leidas = await widget.donde.repositorio.opciones(empresaId: widget.donde.empresaId);

    if (!mounted) return;

    setState(() => leidas.when(ok: (o) => _cuentas = o.quePuedenMover, failure: (f) => _fallo = f));
  }

  // =========================================================================
  // Lo capturado
  // =========================================================================

  /// La que recibió el dinero. Nula si todavía no se elige, o si no entró a ninguna.
  CuentaFinanciera? get _cuenta => _cuentas?.where((c) => c.id == _entroA).firstOrNull;

  bool get _preguntaLaCuenta => _registra && !_tarjeta && _esNueva;

  /// La de la cuenta, o la elegida en los datos del contrato.
  String get _suMoneda => _antes?.moneda ?? _cuenta?.moneda ?? _moneda;

  int? _menores(TextEditingController c) => menoresDeTexto(c.text);
  int? _entero(TextEditingController c) => int.tryParse(c.text.trim());

  /// Cuánto se va a deber al guardar.
  int get _vaADeber => _antes?.saldoMenores ??
      (!_tarjeta && _esNueva ? _menores(_original) : _menores(_debe)) ??
      0;

  Map<String, String> get _faltas {
    final faltas = <String, String>{};
    void falta(String llave, String texto) => faltas.putIfAbsent(llave, () => texto);

    final (limite, original, debe) = (_menores(_limite), _menores(_original), _menores(_debe));

    if (conFaltas) {
      if (_nombre.text.trim().isEmpty) {
        falta('nombre', 'Escribe cómo ${_tarjeta ? 'la' : 'lo'} llamas.');
      }
      if (_aQuien.text.trim().isEmpty) {
        falta('a-quien', _tarjeta ? 'Escribe de qué banco es.' : 'Escribe a quién le debes.');
      }

      if (_tarjeta) {
        if ((limite ?? 0) == 0) falta('limite', 'Escribe el límite de crédito.');
        if (_registra && debe == null) falta('debe', 'Escribe cuánto debes hoy. Puede ser cero.');
        if (_entero(_corte) is! int || !(_entero(_corte)! >= 1 && _entero(_corte)! <= 31)) {
          falta('corte', 'Escribe un día del 1 al 31.');
        }
        if (_regla == null) falta('regla', 'Elige cuándo se paga.');
      } else if (_registra) {
        if ((original ?? 0) == 0) falta('original', 'Escribe de cuánto fue.');
        if (!_esNueva && (debe ?? 0) == 0) falta('debe', 'Escribe cuánto debes hoy.');
        if (_preguntaLaCuenta && _entroA == null) {
          falta('cuenta', 'Elige a qué cuenta entró el dinero.');
        }
      }

      if (_registra && _desde == null) falta('desde', 'Elige la fecha.');

      if (_comoSePaga.periodico) {
        if ((_menores(_cadaUno) ?? 0) == 0) falta('cada-uno', 'Escribe cuánto se paga cada vez.');
        if (_primero == null) falta('primero', 'Falta la fecha del primer pago.');
      }
      if (_comoSePaga == _ComoSePaga.unaVez && _ultimo == null) {
        falta('ultimo', 'Elige cuándo se paga.');
      }

      if (_claseDeTasa != null && _tasa.text.trim().isEmpty) falta('tasa', 'Escribe la tasa.');
      if (_claseDeTasa == ClaseDeTasa.variable && _sobreQue.text.trim().isEmpty) {
        falta('sobre-que', 'Escribe sobre qué se calcula, por ejemplo TIIE 28 días.');
      }
    }

    // LO QUE ESTÁ MAL SE DICE AL MOMENTO, sin esperar a guardar.
    if (_ultimos.text.trim() case final u when u.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(u)) {
      falta('ultimos', 'Son cuatro números.');
    }
    if (!_registra || _esNueva || _tarjeta) {
      // Nada que comparar.
    } else if (original != null && debe != null && debe > original) {
      falta('debe', 'No puedes deber más de lo que fue la deuda.');
    }
    if (_tarjeta) {
      final dias = _entero(_dias);
      final (tope, cual) = _regla == ReglaDeLimite.diasDespues ? (60, 'de 1 a 60') : (31, 'del 1 al 31');

      if (_dias.text.trim().isNotEmpty && (dias == null || dias < 1 || dias > tope)) {
        falta('dias', 'Escribe un número $cual.');
      } else if (conFaltas && dias == null) {
        falta('dias', _regla == ReglaDeLimite.diasDespues
            ? 'Escribe cuántos días después del corte.'
            : 'Escribe el día límite de pago.');
      }
    }
    if (_primero != null && _ultimo != null && _comoSePaga.periodico &&
        _ultimo!.diasDesde(_primero!) < 0) {
      falta('ultimo', 'El último pago no puede ser antes del primero.');
    }
    if (_tasa.text.trim().isNotEmpty && _porcentaje(_tasa.text) == null) {
      falta('tasa', 'Un número con hasta dos decimales.');
    }
    if (_cat.text.trim().isNotEmpty && _porcentaje(_cat.text) == null) {
      falta('cat', 'Un número con hasta dos decimales.');
    }
    if (_preguntaLaCuenta) {
      if (siEsAntesDeEmpezar(_cuenta, _desde) case final f?) falta('desde', f);
    }
    if (!_tarjeta && _registra && !_esNueva) {
      if (_empezo case final e? when _desde != null && _desde!.diasDesde(e) < 0) {
        falta('empezo', 'Es después de la fecha de lo que debes hoy.');
      }
    }

    return faltas;
  }

  @override
  bool get listo => _faltas.isEmpty && (_registra || _motivo.text.trim().isNotEmpty);

  /// Al registrarla, cuándo vence el pago que «Ya hice el pago…» pregunta. Nulo mientras falten
  /// datos para saberlo, o si ese pago ya había vencido el día en que se empieza a llevar.
  DiaDeNegocio? get _elPagoDeAntes {
    final (corte, dias, desde) = (_entero(_corte), _entero(_dias), _desde);
    if (corte == null || corte < 1 || corte > 31 || _regla == null || dias == null || dias < 1) return null;
    if (desde == null) return null;

    return pagoDelCorteDeAntes(diaDeCorte: corte, regla: _regla!, dias: dias, desde: desde);
  }

  /// Ronda en copia, 17-dic-2026: si el pago del corte anterior ya había vencido, preguntar si
  /// ya se hizo no cambia nada, así que no se pregunta. Mientras falten datos sí aparece.
  bool get _preguntaSiYaPago {
    if (!_registra || _elPagoDeAntes != null) return true;

    final (corte, dias) = (_entero(_corte), _entero(_dias));
    final sabeLasFechas =
        corte != null && corte >= 1 && corte <= 31 && _regla != null && dias != null && dias > 0 && _desde != null;

    return !sabeLasFechas;
  }

  DatosDeDeuda get _datos {
    final tasa = _porcentaje(_tasa.text);
    final cat = _porcentaje(_cat.text);

    return DatosDeDeuda(
      nombre: _nombre.text.trim(),
      aQuien: textoONada(_aQuien),
      empezo: _tarjeta || (_registra && _esNueva) ? null : _empezo,
      tarjeta: _tarjeta
          ? DatosDeTarjeta(
              ultimosCuatro: textoONada(_ultimos),
              limiteMenores: _menores(_limite)!,
              diaDeCorte: _entero(_corte)!,
              regla: _regla!,
              dias: _entero(_dias)!,
              pagoDelMesHecho: _yaPague && _preguntaSiYaPago,
            )
          : null,
      plan: switch (_comoSePaga) {
        _ComoSePaga.sinFecha => null,
        _ComoSePaga.unaVez => (frecuencia: null, cadaUnoMenores: null, primero: null, ultimo: _ultimo),
        final c => (
          frecuencia: c.frecuencia,
          cadaUnoMenores: _menores(_cadaUno),
          primero: _primero,
          ultimo: _ultimo,
        ),
      },
      tasa: switch (_claseDeTasa) {
        final c? when tasa != null => (
          clase: c,
          porciento: tasa,
          referencia: c == ClaseDeTasa.variable ? _sobreQue.text.trim() : null,
          masIva: _masIva,
        ),
        _ => null,
      },
      cat: _tarjeta && cat != null ? (porciento: cat, conIva: _catConIva) : null,
      referencia: textoONada(_referencia),
      observaciones: textoONada(_notas),
    );
  }

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final hecho = switch (_antes) {
      final d? => await repositorio.corregirDeuda(
        empresaId: empresaId,
        deuda: d,
        datos: _datos,
        motivo: _motivo.text.trim(),
      ),
      null => await repositorio.registrarDeuda(
        empresaId: empresaId,
        deuda: NuevaDeuda(
          tipo: _tipo,
          desde: _desde!,
          datos: _datos,
          moneda: _preguntaLaCuenta && _entroA != _aNinguna ? null : _moneda,
          esNueva: _tarjeta ? null : _esNueva,
          originalMenores: _tarjeta ? null : _menores(_original),
          debeMenores: _tarjeta || !_esNueva ? _menores(_debe) : null,
          entroA: _preguntaLaCuenta && _entroA != _aNinguna ? _entroA : null,
        ),
      ),
    };

    if (mounted) hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;

    Widget texto(
      String llave,
      String etiqueta,
      TextEditingController campo, {
      int maximo = 80,
      bool numero = false,
      String? ayuda,
    }) => RisegTextField(
      key: Key('deuda-$llave'),
      label: etiqueta,
      controller: campo,
      errorText: faltas[llave],
      helperText: ayuda,
      keyboardType: numero ? const TextInputType.numberWithOptions(decimal: true) : null,
      inputFormatters: [
        LengthLimitingTextInputFormatter(maximo),
        if (numero) FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
      ],
      onChanged: (_) => setState(() {}),
    );

    Widget importe(String llave, String etiqueta, TextEditingController campo) => CampoDeImporte(
      key: Key('deuda-$llave'),
      etiqueta: etiqueta,
      campo: campo,
      falta: faltas[llave],
      alCambiar: () => setState(() {}),
    );

    Widget fecha(
      String llave,
      String etiqueta,
      DiaDeNegocio? dia,
      ValueChanged<DiaDeNegocio?> poner, {
      bool futuro = false,
      bool opcional = false,
    }) => CampoDeFecha(
      key: Key('deuda-$llave'),
      etiqueta: etiqueta,
      dia: dia,
      falta: faltas[llave],
      puedeSerFuturo: futuro,
      alLimpiar: opcional ? () => setState(() => poner(null)) : null,
      alElegir: (d) => setState(() => poner(d)),
    );

    final rotulo = AppTypography.label.copyWith(color: context.colors.textMuted);

    return cuadroDeDosLados(
      alAzul: _tarjeta ? _azulDeTarjeta() : _azulDeLasDemas(),
      titulo: _registra
          ? (_tarjeta ? 'Registrar tarjeta de crédito' : 'Registrar ${_unOUna()}')
          : 'Corregir datos',
      boton: _registra
          ? 'Registrar ${_tarjeta ? 'tarjeta' : _tipo == TipoDeDeuda.otro ? 'adeudo' : _tipo.nombre.toLowerCase()}'
          : 'Guardar la corrección',
      sePuede: !_preguntaLaCuenta || _cuentas != null,
      cuerpo: [
        if (_fallo case final f?)
          Row(
            children: [
              Expanded(
                child: Text(
                  'No se pudieron leer tus cuentas. ${MensajesHumanos.deEmpresa(f)}',
                  style: AppTypography.caption.copyWith(color: context.colors.error),
                ),
              ),
              TextButton(onPressed: _leer, child: const Text('Intentar de nuevo')),
            ],
          ),
        if (_registra && !_tarjeta)
          Align(
            alignment: Alignment.centerLeft,
            child: Segmentos(
              children: [
                for (final (llave, nombre, nueva) in [
                  ('nueva', 'Es nuevo', true),
                  ('vieja', 'Ya lo venía pagando', false),
                ])
                  Segmento(
                    key: Key('deuda-$llave'),
                    texto: nombre,
                    marcado: _esNueva == nueva,
                    alPulsar: () => setState(() => _esNueva = nueva),
                  ),
              ],
            ),
          ),
        if (_tarjeta) ...[
          EnFila([
            texto('nombre', '¿Cómo la llamas?', _nombre),
            texto('a-quien', 'Banco', _aQuien),
          ]),
          EnFila([
            texto('ultimos', 'Últimos 4 dígitos (si quieres)', _ultimos, maximo: 4, numero: true),
            importe('limite', 'Límite de crédito', _limite),
          ]),
          if (_registra)
            EnFila([
              importe('debe', '¿Cuánto debes hoy?', _debe),
              fecha('desde', '¿En qué fecha?', _desde, (d) => _desde = d),
            ]),
          Text('PARA AVISARTE CUÁNDO PAGAR', style: rotulo),
          EnFila([
            texto('corte', 'Día de corte', _corte, maximo: 2, numero: true),
            RisegSelect<ReglaDeLimite>(
              key: const Key('deuda-regla'),
              label: '¿Cuándo se paga?',
              value: _regla,
              errorText: faltas['regla'],
              items: [for (final r in ReglaDeLimite.values) RisegSelectItem(value: r, label: r.nombre)],
              onChanged: (r) => setState(() => _regla = r),
            ),
            texto(
              'dias',
              _regla == ReglaDeLimite.diasDespues ? 'Días después del corte' : 'Día límite de pago',
              _dias,
              maximo: 2,
              numero: true,
            ),
          ]),
          if (_preguntaSiYaPago)
            RisegCheckbox(
              key: const Key('deuda-ya-pague'),
              label: switch ((_registra, _elPagoDeAntes)) {
                (true, final vence?) => 'Ya hice el pago que vence el ${fechaDeNegocioCorta(vence)}',
                (true, _) => 'Ya hice el pago de este mes',
                _ => 'Cuando la registré, ya había hecho el pago de ese mes',
              },
              value: _yaPague,
              onChanged: (v) => setState(() => _yaPague = v),
            ),
        ] else ...[
          EnFila([
            texto('nombre', '¿Cómo lo llamas?', _nombre),
            texto('a-quien', '¿A quién le debes?', _aQuien),
          ]),
          if (_registra && _esNueva) ...[
            EnFila([
              importe('original', _cuantoFue(), _original),
              fecha('desde', '¿En qué fecha?', _desde, (d) => _desde = d),
            ]),
            _laCuenta(faltas),
          ] else if (_registra) ...[
            EnFila([
              importe('original', '¿De cuánto fue?', _original),
              fecha('empezo', '¿Desde cuándo? (si quieres)', _empezo, (d) => _empezo = d, opcional: true),
            ]),
            EnFila([
              importe('debe', '¿Cuánto debes hoy?', _debe),
              fecha('desde', '¿En qué fecha?', _desde, (d) => _desde = d),
            ]),
          ] else
            fecha('empezo', '¿Desde cuándo? (si quieres)', _empezo, (d) => _empezo = d, opcional: true),
          Text('PARA AVISARTE CUÁNDO PAGAR, SI QUIERES', style: rotulo),
          EnFila([
            RisegSelect<_ComoSePaga>(
              key: const Key('deuda-frecuencia'),
              label: '¿Cada cuánto se paga?',
              value: _comoSePaga,
              items: [for (final c in _ComoSePaga.values) RisegSelectItem(value: c, label: c.nombre)],
              onChanged: (c) => setState(() => _comoSePaga = c!),
            ),
            if (_comoSePaga.periodico)
              importe('cada-uno', '¿Cuánto cada vez?', _cadaUno)
            else if (_comoSePaga == _ComoSePaga.unaVez)
              fecha('ultimo', '¿Cuándo se paga?', _ultimo, (d) => _ultimo = d, futuro: true),
          ]),
          if (_comoSePaga.periodico)
            EnFila([
              // RONDA DE FINANZAS 3 (17-dic): en una que ya se venía pagando, «Primer pago» invitaba a
              // poner el de hace meses, y entonces todos salían atrasados. Se pregunta el que sigue.
              fecha(
                'primero',
                _registra && !_esNueva ? '¿Cuándo es tu próximo pago?' : 'Primer pago',
                _primero,
                (d) => _primero = d,
                futuro: true,
              ),
              fecha(
                'ultimo',
                'Último pago (si quieres)',
                _ultimo,
                (d) => _ultimo = d,
                futuro: true,
                opcional: true,
              ),
            ]),
        ],
        _contrato(texto, faltas),
        if (!_registra) campoDelMotivo('¿Por qué se corrige?', _motivo),
      ],
    );
  }

  String _unOUna() => switch (_tipo) {
    TipoDeDeuda.otro => 'otro adeudo',
    final t => 'un ${t.nombre.toLowerCase()}',
  };

  String _cuantoFue() => switch (_tipo) {
    TipoDeDeuda.prestamo => '¿Cuánto te prestaron?',
    TipoDeDeuda.financiamiento => '¿De cuánto es el financiamiento?',
    _ => '¿De cuánto es?',
  };

  Widget _laCuenta(Map<String, String> faltas) => RisegSelect<String>(
    key: const Key('deuda-cuenta'),
    label: '¿A qué cuenta entró el dinero?',
    value: _cuentas == null ? null : _entroA,
    hint: _cuentas == null ? 'Leyendo tus cuentas…' : null,
    errorText: faltas['cuenta'],
    enabled: _cuentas != null,
    items: [
      ...cuentasPorElegir(_cuentas ?? const []),
      const RisegSelectItem(
        value: _aNinguna,
        label: 'No entró a mis cuentas',
        icono: Icons.block,
        detalle: 'Se pagó directo',
      ),
    ],
    onChanged: (v) => setState(() => _entroA = v),
  );

  Widget _contrato(
    Widget Function(String, String, TextEditingController, {int maximo, bool numero, String? ayuda})
    texto,
    Map<String, String> faltas,
  ) {
    final colors = context.colors;
    final abrir = Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdRadius,
        side: BorderSide(color: colors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('deuda-contrato'),
        onTap: () => setState(() => _conContrato = !_conContrato),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Icon(Icons.receipt_long_outlined, color: colors.accent),
              Expanded(
                child: DosRenglones(
                  'Datos del contrato, si quieres',
                  _tarjeta
                      ? 'Tasa, CAT, referencia y observaciones'
                      : 'Tasa, referencia y observaciones',
                  estilo: AppTypography.bodyStrong,
                ),
              ),
              Text(
                _conContrato ? 'Cerrar' : 'Abrir',
                style: AppTypography.bodyStrong.copyWith(color: colors.accentText),
              ),
              Icon(
                _conContrato ? Icons.expand_less : Icons.expand_more,
                color: colors.accentText,
              ),
            ],
          ),
        ),
      ),
    );

    if (!_conContrato) return abrir;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        abrir,
        EnFila([
          RisegSelect<ClaseDeTasa?>(
            key: const Key('deuda-clase-de-tasa'),
            label: 'Tasa anual',
            value: _claseDeTasa,
            items: [
              const RisegSelectItem(value: null, label: 'No la sé'),
              for (final c in ClaseDeTasa.values) RisegSelectItem(value: c, label: c.nombre),
            ],
            onChanged: (c) => setState(() => _claseDeTasa = c),
          ),
          if (_claseDeTasa == ClaseDeTasa.variable)
            texto('sobre-que', '¿Sobre qué se calcula?', _sobreQue, maximo: 60),
          if (_claseDeTasa != null)
            texto(
              'tasa',
              _claseDeTasa == ClaseDeTasa.variable ? 'Puntos de más' : 'Porcentaje',
              _tasa,
              maximo: 7,
              numero: true,
            ),
        ]),
        if (_claseDeTasa != null)
          RisegCheckbox(
            key: const Key('deuda-mas-iva'),
            label: 'Más IVA',
            value: _masIva,
            onChanged: (v) => setState(() => _masIva = v),
          ),
        if (_tarjeta)
          EnFila([
            texto('cat', 'CAT (si quieres)', _cat, maximo: 7, numero: true),
            Padding(
              padding: const EdgeInsets.only(top: 22),
              child: RisegCheckbox(
                key: const Key('deuda-cat-con-iva'),
                label: 'Con IVA',
                value: _catConIva,
                onChanged: (v) => setState(() => _catConIva = v),
              ),
            ),
          ]),
        EnFila([
          texto('referencia', 'Referencia o número de contrato', _referencia),
          if (_registra && !_preguntaLaCuenta || (_preguntaLaCuenta && _entroA == _aNinguna))
            RisegSelect<String>(
              key: const Key('deuda-moneda'),
              label: 'Moneda',
              value: _moneda,
              items: const [
                RisegSelectItem(value: 'MXN', label: 'Pesos (MXN)'),
                RisegSelectItem(value: 'USD', label: 'Dólares (USD)'),
              ],
              onChanged: (m) => setState(() => _moneda = m!),
            ),
        ]),
        texto('notas', 'Observaciones', _notas, maximo: 1000),
      ],
    );
  }

  // =========================================================================
  // Sobre el azul
  // =========================================================================

  List<Widget> _azulDeTarjeta() {
    final limite = _menores(_limite) ?? _antes?.tarjeta?.limiteMenores ?? 0;
    final (corte, dias) = (_entero(_corte), _entero(_dias));
    final fechas = corte != null && corte >= 1 && corte <= 31 && _regla != null && dias != null && dias > 0
        ? proximasFechasDeTarjeta(
            diaDeCorte: corte,
            regla: _regla!,
            dias: dias,
            hoy: DiaDeNegocio.hoy(),
          )
        : null;

    return [
      TarjetaDibujada(
        nombre: _nombre.text.trim(),
        banco: _aQuien.text.trim(),
        ultimosCuatro: _ultimos.text.trim(),
      ),
      const SizedBox(height: AppSpacing.xl),
      const RotuloClaro('Vas a tener disponible'),
      DineroEnGrande(limite - _vaADeber, moneda: _suMoneda, tamano: 36),
      TextoClaro('de un límite de ${importeEnPantalla(limite, _suMoneda)}'),
      if (fechas != null) ...[
        const SizedBox(height: AppSpacing.lg),
        Vidrio(
          'Próximo corte',
          valor: fechaDeNegocioCorta(fechas.corte),
          nota: 'Pagar a más tardar el ${fechaDeNegocioCorta(fechas.limite)}',
        ),
      ],
    ];
  }

  List<Widget> _azulDeLasDemas() {
    final cuenta = _preguntaLaCuenta ? _cuenta : null;
    final nombre = [_nombre.text.trim(), _aQuien.text.trim()].where((t) => t.isNotEmpty);
    final original = _antes?.originalMenores ?? _menores(_original) ?? 0;

    return [
      IconoClaro(iconoDeDeuda(_tipo).$1),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(_registra ? 'Vas a deber' : 'Debes hoy'),
      DineroEnGrande(_vaADeber, moneda: _suMoneda, tamano: 38),
      if (nombre.isNotEmpty) TextoClaro(nombre.join(' · ')),
      const SizedBox(height: AppSpacing.xl),
      if (cuenta != null) ...[
        Vidrio(
          '${cuenta.nombre} queda en',
          valor: importeEnPantalla(cuenta.saldoMenores + original, cuenta.moneda),
          nota: 'Hoy tiene ${importeEnPantalla(cuenta.saldoMenores, cuenta.moneda)}',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro(
          'El dinero entra a tu cuenta, pero no cuenta como ingreso: lo tienes que devolver.',
        ),
      ] else if (_preguntaLaCuenta && _entroA == _aNinguna)
        const TextoClaro('Ninguna de tus cuentas cambia: sólo apuntas lo que debes.')
      else if (!_esNueva || !_registra)
        Vidrio(
          'Llevas pagado',
          valor: importeEnPantalla(original - _vaADeber, _suMoneda),
          nota: 'de ${importeEnPantalla(original, _suMoneda)}',
          bueno: true,
        ),
    ];
  }
}

// ===========================================================================
// Cancelar
// ===========================================================================

class _Cancelar extends StatefulWidget {
  const _Cancelar({required this.donde, required this.deuda});

  final DondeFinanzas donde;
  final Deuda deuda;

  @override
  State<_Cancelar> createState() => _CancelarState();
}

class _CancelarState extends State<_Cancelar>
    with DeclaraSuTrabajoSinGuardar<_Cancelar>, CuadroQueGuarda {
  final _motivo = TextEditingController();
  PorQueSeCancela? _porque;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'cancelar-deuda';

  @override
  String get queSePierde => 'la cancelación de ${widget.deuda.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_porque != null || _motivo.text.isNotEmpty);

  @override
  bool get listo => _porque != null && _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.cancelarDeuda(
      empresaId: widget.donde.empresaId,
      deuda: widget.deuda,
      porque: _porque!,
      motivo: _motivo.text.trim(),
    );

    if (mounted) hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.deuda;

    return cuadro(
      titulo: '¿Cancelar ${d.nombre}?',
      subtitulo: '${d.folio} · debes ${importeEnPantalla(d.saldoMenores, d.moneda)}',
      boton: 'Cancelar la deuda',
      salir: 'Volver',
      destruye: true,
      cuerpo: [
        const Text('¿Por qué se cancela?', style: AppTypography.bodyStrong),
        for (final p in PorQueSeCancela.values)
          RisegOpcion(
            key: Key('cancelar-deuda-${p.codigo}'),
            titulo: p.nombre,
            subtitulo: p.explicacion,
            marcada: _porque == p,
            alPulsar: () => setState(() => _porque = p),
          ),
        if (conFaltas && _porque == null)
          Text(
            'Elige por qué.',
            style: AppTypography.caption.copyWith(color: context.colors.error),
          ),
        campoDelMotivo('Cuéntalo en pocas palabras', _motivo),
        Text(
          'No tiene regreso. Queda en la pestaña Canceladas.',
          style: AppTypography.body.copyWith(color: context.colors.textMuted),
        ),
      ],
    );
  }
}

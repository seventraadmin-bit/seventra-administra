/// **Pagar una deuda, cargarle intereses a una tarjeta y cancelar lo que se hizo en una deuda**
/// (Finanzas 2), con cómo va a quedar a la vista.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/elegir_archivo.dart';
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
import '../modelos/pago.dart';
import 'cuadro_que_guarda.dart';
import 'dialogos_de_movimiento.dart' show MovimientoGuardado;
import 'dialogos_de_pago.dart' show extensionesDelComprobante;
import 'piezas_de_deudas.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// Con [corrige], el pago que ya estaba: el comprobante se cambia desde su egreso.
Future<MovimientoGuardado?> mostrarPagarDeuda(
  BuildContext context, {
  required DondeFinanzas donde,
  required Deuda deuda,
  SelectorDeArchivo? elegir,
  Movimiento? corrige,
}) => mostrarCuadro(
  context,
  _Pago(donde: donde, deuda: deuda, elegir: corrige == null ? elegir : null, corrige: corrige),
);

/// Sólo a una tarjeta: lo que el banco le cobró y viene en su estado de cuenta.
Future<DetalleDeMovimiento?> mostrarAgregarIntereses(
  BuildContext context, {
  required DondeFinanzas donde,
  required Deuda deuda,
  Movimiento? corrige,
}) => mostrarCuadro(context, _Intereses(donde: donde, deuda: deuda, corrige: corrige));

/// Un pago o unos intereses: la deuda vuelve a como estaba antes de ellos.
Future<DetalleDeMovimiento?> mostrarCancelarEnLaDeuda(
  BuildContext context, {
  required DondeFinanzas donde,
  required Movimiento movimiento,
}) => mostrarCuadro(context, _CancelarEnLaDeuda(donde: donde, movimiento: movimiento));

/// Lo que se dice al terminar de pagar.
void decirQueSePago(BuildContext context, MovimientoGuardado pagado) {
  final m = pagado.detalle.movimiento;

  if (pagado.aviso case final a?) {
    RisegFeedback.showError(context, a);
  } else {
    RisegFeedback.showSuccess(
      context,
      'Quedó el pago de ${importeEnPantalla(m.importeMenores, m.moneda)} como ${m.folio}.',
    );
  }
}

/// «Es antes de que la registraras», o nada.
String? _siEsAntesDeLaDeuda(Deuda deuda, DiaDeNegocio? dia) =>
    dia != null && dia.diasDesde(deuda.desde) < 0
    ? 'Es antes de que la registraras (${fechaDeNegocioCorta(deuda.desde)}).'
    : null;

// ===========================================================================
// Pagar
// ===========================================================================

class _Pago extends StatefulWidget {
  const _Pago({required this.donde, required this.deuda, this.elegir, this.corrige});

  final DondeFinanzas donde;
  final Deuda deuda;
  final SelectorDeArchivo? elegir;
  final Movimiento? corrige;

  @override
  State<_Pago> createState() => _PagoState();
}

class _PagoState extends State<_Pago> with DeclaraSuTrabajoSinGuardar<_Pago>, CuadroQueGuarda {
  Deuda get _deuda => widget.deuda;
  Movimiento? get _antes => widget.corrige;
  bool get _tarjeta => _deuda.esTarjeta;

  late final _importe = TextEditingController(
    text: _antes == null ? '' : textoDeMenores(_antes!.importeMenores),
  );
  late final _intereses = TextEditingController(
    text: switch (_antes?.deuda?.interesesMenores) {
      final i? when i > 0 => textoDeMenores(i),
      _ => '',
    },
  );
  late final _referencia = TextEditingController(text: _antes?.referencia);
  late final _notas = TextEditingController(text: _antes?.observaciones);
  final _motivo = TextEditingController();

  late String? _cuentaId = _antes?.cuenta?.id;
  late DiaDeNegocio? _fecha = _antes?.fecha;
  late FormaDePago? _forma = _antes?.forma;
  ArchivoElegido? _comprobante;

  List<CuentaFinanciera>? _todas;
  Failure? _fallo;

  late final String _alAbrir;

  String get _escrito => [
    _importe.text,
    _intereses.text,
    _referencia.text,
    _notas.text,
    _motivo.text,
    _cuentaId,
    _fecha?.enTexto,
    _forma?.codigo,
    _comprobante?.nombre,
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'pago-de-deuda';

  @override
  String get queSePierde => _antes == null
      ? 'el pago que estabas registrando'
      : 'la corrección del pago ${_antes!.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    _leer();
  }

  @override
  void dispose() {
    for (final c in [_importe, _intereses, _referencia, _notas, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _leer() async {
    setState(() => _fallo = null);

    final leidas = await widget.donde.repositorio.opciones(empresaId: widget.donde.empresaId);

    if (!mounted) return;

    setState(() => leidas.when(ok: (o) => _todas = o.quePuedenMover, failure: (f) => _fallo = f));
  }

  // =========================================================================
  // Las cuentas y las cifras
  // =========================================================================

  /// Sólo las de la moneda de la deuda.
  List<CuentaFinanciera> get _cuentas => [
    for (final c in _todas ?? const <CuentaFinanciera>[])
      if (c.moneda == _deuda.moneda) c,
  ];

  CuentaFinanciera? get _cuenta => _cuentas.where((c) => c.id == _cuentaId).firstOrNull;

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  /// Una tarjeta no los pregunta: los suyos se agregan aparte, como vienen en el estado de cuenta.
  int get _deIntereses => _tarjeta ? 0 : menoresDeTexto(_intereses.text) ?? 0;

  /// Lo que de verdad baja la deuda.
  int get _baja => _menores - _deIntereses;

  /// Lo que se debía antes de este pago: al corregir, lo que bajó el pago que ya estaba vuelve.
  int get _seDebia => _deuda.saldoMenores + switch (_antes) {
    final m? => m.importeMenores - (m.deuda?.interesesMenores ?? 0),
    null => 0,
  };

  int get _yaSalia => switch (_antes) {
    final m? when m.cuenta?.id == _cuentaId => m.importeMenores,
    _ => 0,
  };

  Map<String, String> get _faltas {
    final cuenta = _cuenta;
    final faltas = <String, String>{};
    void falta(String llave, String texto) => faltas.putIfAbsent(llave, () => texto);

    if (conFaltas) {
      if (_menores == 0) falta('importe', 'Escribe cuánto pagaste.');
      if (_cuentaId == null) falta('cuenta', 'Elige de qué cuenta salió.');
      if (_forma == null) falta('forma', 'Elige cómo se pagó.');
      if (_fecha == null) falta('fecha', 'Elige la fecha.');
    }
    if (_deIntereses > _menores) {
      falta('intereses', 'No pueden ser más de lo que pagaste.');
    } else if (_baja > _seDebia) {
      falta(
        'importe',
        'Sobran ${importeEnPantalla(_baja - _seDebia, _deuda.moneda)}: '
            'la deuda es de ${importeEnPantalla(_seDebia, _deuda.moneda)}.',
      );
    }
    if (cuenta != null) {
      if (siNoAlcanza(cuenta, _menores, yaSalia: _yaSalia) case final f?) falta('importe', f);
    }
    if (_siEsAntesDeLaDeuda(_deuda, _fecha) case final f?) falta('fecha', f);
    if (siEsAntesDeEmpezar(cuenta, _fecha) case final f?) falta('fecha', f);

    return faltas;
  }

  @override
  bool get listo => _faltas.isEmpty && (_antes == null || _motivo.text.trim().isNotEmpty);

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final hecho = await repositorio.pagarDeuda(
      empresaId: empresaId,
      deudaId: _deuda.id,
      datos: (
        cuentaId: _cuentaId!,
        importeMenores: _menores,
        interesesMenores: _deIntereses,
        fecha: _fecha!,
        forma: _forma!,
        referencia: textoONada(_referencia),
        observaciones: textoONada(_notas),
      ),
      corrige: _antes,
      motivo: _antes == null ? null : _motivo.text.trim(),
    );

    if (!mounted) return;

    await hecho.when(
      failure: (f) async => seRechazo(f),
      ok: (d) async {
        final guardado = await _guardarComprobante(d);

        if (mounted) cerrarCon(guardado);
      },
    );
  }

  /// El pago **ya quedó**: si el archivo no sube se dice, y no se pierde lo registrado.
  Future<MovimientoGuardado> _guardarComprobante(DetalleDeMovimiento d) async {
    final archivo = _comprobante;
    if (archivo == null) return (detalle: d, aviso: null);

    final subido = await widget.donde.repositorio.subirComprobanteDeDeuda(
      empresaId: widget.donde.empresaId,
      deudaId: _deuda.id,
      movimientoId: d.movimiento.id,
      archivo: archivo,
    );

    return subido.when(
      ok: (conArchivo) => (detalle: conArchivo, aviso: null),
      failure: (f) => (
        detalle: d,
        aviso:
            '${d.movimiento.folio} quedó registrado, pero su comprobante no se guardó: '
            '${MensajesHumanos.deMutacion(f)} Súbelo desde el egreso.',
      ),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;
    final todas = _todas;

    Widget texto(String llave, String etiqueta, TextEditingController campo, {int maximo = 80}) =>
        RisegTextField(
          key: Key('pago-de-deuda-$llave'),
          label: etiqueta,
          controller: campo,
          errorText: faltas[llave],
          inputFormatters: [LengthLimitingTextInputFormatter(maximo)],
          onChanged: (_) => setState(() {}),
        );

    return cuadroDeDosLados(
      alAzul: _alAzul(),
      titulo: _antes == null
          ? 'Registrar un pago a ${_deuda.nombre}'
          : 'Corregir el pago ${_antes!.folio}',
      boton: _antes == null ? 'Registrar pago' : 'Guardar la corrección',
      sePuede: todas != null && (_antes != null || _cuentas.isNotEmpty),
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
        EnFila([
          CampoDeImporte(
            key: const Key('pago-de-deuda-importe'),
            etiqueta: '¿Cuánto pagaste en total?',
            campo: _importe,
            falta: faltas['importe'],
            alCambiar: () => setState(() {}),
          ),
          if (!_tarjeta)
            CampoDeImporte(
              key: const Key('pago-de-deuda-intereses'),
              etiqueta: 'De eso, ¿cuánto fue de intereses?',
              campo: _intereses,
              falta: faltas['intereses'],
              alCambiar: () => setState(() {}),
            ),
        ]),
        if (!_tarjeta)
          Text(
            'Los intereses vienen en tu estado de cuenta. Si no los sabes, déjalo en cero.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        EnFila([
          RisegSelect<String>(
            key: const Key('pago-de-deuda-cuenta'),
            label: '¿De qué cuenta salió?',
            value: todas == null ? null : _cuentaId,
            hint: todas == null ? 'Leyendo tus cuentas…' : null,
            errorText: faltas['cuenta'],
            enabled: todas != null,
            items: cuentasPorElegir(_cuentas, laQueTenia: _antes?.cuenta),
            onChanged: (v) => setState(() => _cuentaId = v),
          ),
          RisegSelect<FormaDePago>(
            key: const Key('pago-de-deuda-forma'),
            label: 'Forma de pago',
            value: _forma,
            errorText: faltas['forma'],
            items: [for (final f in FormaDePago.values) RisegSelectItem(value: f, label: f.nombre)],
            onChanged: (v) => setState(() => _forma = v),
          ),
        ]),
        EnFila([
          CampoDeFecha(
            key: const Key('pago-de-deuda-fecha'),
            etiqueta: 'Fecha',
            dia: _fecha,
            falta: faltas['fecha'],
            alElegir: (d) => setState(() => _fecha = d),
          ),
          texto('referencia', 'Referencia (si quieres)', _referencia),
        ]),
        texto('notas', 'Observaciones (si quieres)', _notas, maximo: 1000),
        if (widget.elegir != null) _elComprobante(),
        if (_antes != null) campoDelMotivo('¿Por qué se corrige?', _motivo),
      ],
    );
  }

  List<Widget> _alAzul() {
    final moneda = _deuda.moneda;
    final cuenta = _cuenta;
    final falta = _seDebia - _baja;

    return [
      IconoClaro(iconoDeDeuda(_deuda.tipo).$1),
      const SizedBox(height: AppSpacing.sm),
      TextoClaro('${_deuda.nombre} · ${_deuda.folio}'),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(_tarjeta ? 'Vas a deber' : 'Te va a faltar pagar'),
      DineroEnGrande(falta < 0 ? 0 : falta, moneda: moneda, tamano: 38),
      TextoClaro(
        _antes == null
            ? 'Hoy debes ${importeEnPantalla(_seDebia, moneda)}'
            : 'Sin este pago debías ${importeEnPantalla(_seDebia, moneda)}',
      ),
      const SizedBox(height: AppSpacing.xl),
      EnFila([
        Vidrio('Baja tu deuda', valor: importeEnPantalla(_baja < 0 ? 0 : _baja, moneda), bueno: true),
        if (!_tarjeta) Vidrio('Se va en intereses', valor: importeEnPantalla(_deIntereses, moneda)),
      ]),
      if (_tarjeta && _deuda.tarjeta != null) ...[
        const SizedBox(height: AppSpacing.md),
        Vidrio(
          'Te van a quedar disponibles',
          valor: importeEnPantalla(
            _deuda.tarjeta!.limiteMenores - (falta < 0 ? 0 : falta),
            moneda,
          ),
        ),
      ],
      if (cuenta != null) ...[
        const SizedBox(height: AppSpacing.md),
        Vidrio(
          '${cuenta.nombre} queda en',
          valor: importeEnPantalla(cuenta.saldoMenores - _menores + _yaSalia, moneda),
          nota: 'Hoy tiene ${importeEnPantalla(cuenta.saldoMenores, moneda)}',
          grande: true,
        ),
      ],
    ];
  }

  Widget _elComprobante() {
    final elegido = _comprobante;

    return TarjetaPunteada(
      key: const Key('pago-de-deuda-comprobante'),
      alPulsar: guardando || elegido != null
          ? null
          : () async {
              final archivo = await widget.elegir!(extensionesDelComprobante);

              if (archivo != null && mounted) setState(() => _comprobante = archivo);
            },
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(
            elegido == null ? Icons.cloud_upload_outlined : Icons.attach_file,
            color: context.colors.accentText,
          ),
          Expanded(
            child: DosRenglones(
              elegido?.nombre ?? 'Agregar comprobante',
              elegido == null
                  ? 'PDF o foto del recibo, si lo tienes'
                  : 'Se guarda junto con el pago',
              estilo: AppTypography.bodyStrong,
              colorDeArriba: context.colors.accentText,
            ),
          ),
          if (elegido != null)
            TextButton(
              key: const Key('pago-de-deuda-quitar-comprobante'),
              onPressed: guardando ? null : () => setState(() => _comprobante = null),
              child: const Text('Quitar'),
            ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Intereses y comisiones de una tarjeta
// ===========================================================================

class _Intereses extends StatefulWidget {
  const _Intereses({required this.donde, required this.deuda, this.corrige});

  final DondeFinanzas donde;
  final Deuda deuda;
  final Movimiento? corrige;

  @override
  State<_Intereses> createState() => _InteresesState();
}

class _InteresesState extends State<_Intereses>
    with DeclaraSuTrabajoSinGuardar<_Intereses>, CuadroQueGuarda {
  Deuda get _deuda => widget.deuda;
  Movimiento? get _antes => widget.corrige;

  late final _concepto = TextEditingController(text: _antes?.concepto);
  late final _importe = TextEditingController(
    text: _antes == null ? '' : textoDeMenores(_antes!.importeMenores),
  );
  late final _notas = TextEditingController(text: _antes?.observaciones);
  final _motivo = TextEditingController();
  late DiaDeNegocio? _fecha = _antes?.fecha;

  late final String _alAbrir;

  String get _escrito =>
      [_concepto.text, _importe.text, _notas.text, _motivo.text, _fecha?.enTexto].join('|');

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  /// Al corregir, lo que ya se había cargado se quita primero.
  int get _yaCargado => _antes?.importeMenores ?? 0;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'intereses';

  @override
  String get queSePierde => _antes == null
      ? 'los intereses que estabas agregando'
      : 'la corrección de ${_antes!.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
  }

  @override
  void dispose() {
    for (final c in [_concepto, _importe, _notas, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _faltas {
    final faltas = <String, String>{};
    void falta(String llave, String texto) => faltas.putIfAbsent(llave, () => texto);
    final disponible = (_deuda.disponibleMenores ?? 0) + _yaCargado;

    if (conFaltas) {
      if (_concepto.text.trim().isEmpty) falta('concepto', 'Escribe qué te cobró el banco.');
      if (_menores == 0) falta('importe', 'Escribe el importe.');
      if (_fecha == null) falta('fecha', 'Elige la fecha.');
    }
    if (_menores > disponible) {
      falta(
        'importe',
        'Sólo te quedan disponibles ${importeEnPantalla(disponible, _deuda.moneda)}.',
      );
    }
    if (_siEsAntesDeLaDeuda(_deuda, _fecha) case final f?) falta('fecha', f);

    return faltas;
  }

  @override
  bool get listo => _faltas.isEmpty && (_antes == null || _motivo.text.trim().isNotEmpty);

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.agregarIntereses(
      empresaId: widget.donde.empresaId,
      deudaId: _deuda.id,
      datos: (
        concepto: _concepto.text.trim(),
        importeMenores: _menores,
        fecha: _fecha!,
        observaciones: textoONada(_notas),
      ),
      corrige: _antes,
      motivo: _antes == null ? null : _motivo.text.trim(),
    );

    if (mounted) hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;
    final moneda = _deuda.moneda;
    final debia = _deuda.saldoMenores - _yaCargado;

    return cuadroDeDosLados(
      alAzul: [
        if (_deuda.tarjeta case final t?)
          TarjetaDibujada(
            nombre: _deuda.nombre,
            banco: _deuda.aQuien ?? '',
            ultimosCuatro: t.ultimosCuatro ?? '',
          ),
        const SizedBox(height: AppSpacing.xl),
        const RotuloClaro('Vas a deber'),
        DineroEnGrande(debia + _menores, moneda: moneda, tamano: 38),
        TextoClaro('Hoy debes ${importeEnPantalla(_deuda.saldoMenores, moneda)}'),
        const SizedBox(height: AppSpacing.lg),
        Vidrio(
          'Te quedan disponibles',
          valor: importeEnPantalla((_deuda.disponibleMenores ?? 0) + _yaCargado - _menores, moneda),
        ),
      ],
      titulo: _antes == null ? 'Agregar intereses o comisiones' : 'Corregir ${_antes!.folio}',
      boton: _antes == null ? 'Agregar a la tarjeta' : 'Guardar la corrección',
      cuerpo: [
        Text(
          'Sirve para que lo que debes aquí sea lo mismo que dice tu estado de cuenta.',
          style: AppTypography.body.copyWith(color: context.colors.textMuted),
        ),
        RisegTextField(
          key: const Key('intereses-concepto'),
          label: '¿Qué te cobró el banco?',
          hint: 'Intereses, comisión por anualidad…',
          controller: _concepto,
          errorText: faltas['concepto'],
          inputFormatters: [LengthLimitingTextInputFormatter(160)],
          onChanged: (_) => setState(() {}),
        ),
        EnFila([
          CampoDeImporte(
            key: const Key('intereses-importe'),
            etiqueta: 'Importe',
            campo: _importe,
            falta: faltas['importe'],
            alCambiar: () => setState(() {}),
          ),
          CampoDeFecha(
            key: const Key('intereses-fecha'),
            etiqueta: 'Fecha',
            dia: _fecha,
            falta: faltas['fecha'],
            alElegir: (d) => setState(() => _fecha = d),
          ),
        ]),
        RisegTextField(
          key: const Key('intereses-notas'),
          label: 'Observaciones (si quieres)',
          controller: _notas,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
          onChanged: (_) => setState(() {}),
        ),
        if (_antes != null) campoDelMotivo('¿Por qué se corrige?', _motivo),
      ],
    );
  }
}

// ===========================================================================
// Cancelar un pago o unos intereses
// ===========================================================================

class _CancelarEnLaDeuda extends StatefulWidget {
  const _CancelarEnLaDeuda({required this.donde, required this.movimiento});

  final DondeFinanzas donde;
  final Movimiento movimiento;

  @override
  State<_CancelarEnLaDeuda> createState() => _CancelarEnLaDeudaState();
}

class _CancelarEnLaDeudaState extends State<_CancelarEnLaDeuda>
    with DeclaraSuTrabajoSinGuardar<_CancelarEnLaDeuda>, CuadroQueGuarda {
  final _motivo = TextEditingController();

  Movimiento get _m => widget.movimiento;
  bool get _esPago => _m.deuda?.papel == PapelEnLaDeuda.pago;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'cancelar-en-la-deuda';

  @override
  String get queSePierde => 'la cancelación de ${_m.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.isNotEmpty;

  @override
  bool get listo => _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.cancelarEnLaDeuda(
      empresaId: widget.donde.empresaId,
      deudaId: _m.deuda!.id,
      movimiento: _m,
      motivo: _motivo.text.trim(),
    );

    if (mounted) hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final importe = importeEnPantalla(_m.importeMenores, _m.moneda);

    return cuadro(
      titulo: _esPago ? '¿Cancelar el pago ${_m.folio}?' : '¿Cancelar ${_m.folio}?',
      subtitulo: '${_m.deuda!.nombre} · $importe',
      boton: _esPago ? 'Cancelar el pago' : 'Cancelar el cargo',
      salir: 'Volver',
      destruye: true,
      cuerpo: [
        Text(
          _esPago
              ? 'La deuda vuelve a subir $importe y el dinero regresa a ${_m.cuenta?.nombre ?? 'su cuenta'}.'
              : 'Lo que debes en ${_m.deuda!.nombre} baja $importe.',
          style: AppTypography.body,
        ),
        campoDelMotivo('¿Por qué se cancela?', _motivo),
        Text(
          'No tiene regreso. Queda en la pestaña Cancelados.',
          style: AppTypography.body.copyWith(color: context.colors.textMuted),
        ),
      ],
    );
  }
}

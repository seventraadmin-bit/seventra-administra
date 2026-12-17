/// **Los cuadros de las cuentas** (Finanzas 1): con cuánto empieza un banco, agregar una caja,
/// cambiarle el nombre y mover dinero entre las propias.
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
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../modelos/finanzas.dart';
import 'archivos_e_historial.dart';
import 'cuadro_que_guarda.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

Future<CuentaFinanciera?> mostrarPonerSaldoInicial(
  BuildContext context, {
  required DondeFinanzas donde,
  required CuentaFinanciera banco,
}) => mostrarCuadro(context, _Empezar(donde: donde, banco: banco));

Future<CuentaFinanciera?> mostrarAgregarCaja(
  BuildContext context, {
  required DondeFinanzas donde,
}) => mostrarCuadro(context, _Empezar(donde: donde));

Future<CuentaFinanciera?> mostrarRenombrarCaja(
  BuildContext context, {
  required DondeFinanzas donde,
  required CuentaFinanciera caja,
}) => mostrarCuadro(context, _Renombrar(donde: donde, caja: caja));

/// Con [desde], esa cuenta ya sale elegida.
Future<Transferencia?> mostrarTransferir(
  BuildContext context, {
  required DondeFinanzas donde,
  String? desde,
}) => mostrarCuadro(context, _Transferir(donde: donde, desde: desde));

/// Una transferencia ya hecha, con lo que se le puede hacer. **Verdadero si cambió.**
Future<bool> mostrarTransferencia(
  BuildContext context, {
  required DondeFinanzas donde,
  required String transferenciaId,
  required bool puedeTransferir,
}) async =>
    await mostrarCuadro<bool>(
      context,
      _VerTransferencia(
        donde: donde,
        transferenciaId: transferenciaId,
        puedeTransferir: puedeTransferir,
      ),
    ) ??
    false;

// ===========================================================================
// Con cuánto empieza
// ===========================================================================

/// Ponerle su saldo inicial a un banco, o agregar una caja con el suyo.
class _Empezar extends StatefulWidget {
  const _Empezar({required this.donde, this.banco});

  final DondeFinanzas donde;

  /// Nulo al agregar una caja.
  final CuentaFinanciera? banco;

  @override
  State<_Empezar> createState() => _EmpezarState();
}

class _EmpezarState extends State<_Empezar>
    with DeclaraSuTrabajoSinGuardar<_Empezar>, CuadroQueGuarda {
  static const _monedas = {'MXN': 'Pesos (MXN)', 'USD': 'Dólares (USD)'};

  final _nombre = TextEditingController();
  final _cuanto = TextEditingController();
  DiaDeNegocio? _desde;
  late String _moneda = widget.banco?.moneda ?? 'MXN';

  bool get _esCaja => widget.banco == null;

  /// Puede ser cero: una cuenta recién abierta no tiene nada.
  int? get _menores => menoresDeTexto(_cuanto.text);

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'saldo-inicial';

  @override
  String get queSePierde => _esCaja ? 'la caja que estabas agregando' : 'el saldo inicial';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo &&
      (_desde != null || _nombre.text.isNotEmpty || _cuanto.text.isNotEmpty);

  @override
  void dispose() {
    _nombre.dispose();
    _cuanto.dispose();
    super.dispose();
  }

  Map<String, String> get _faltas => !conFaltas
      ? const {}
      : {
          if (_esCaja && _nombre.text.trim().isEmpty) 'nombre': 'Escribe cómo se llama.',
          if (_menores == null) 'cuanto': 'Escribe cuánto había. Puede ser cero.',
          if (_desde == null) 'desde': 'Elige la fecha.',
        };

  @override
  bool get listo => _faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final hecho = switch (widget.banco) {
      final b? => await repositorio.abrirBanco(
        empresaId: empresaId,
        bancoId: b.bancoId!,
        menores: _menores!,
        desde: _desde!,
      ),
      null => await repositorio.agregarCaja(
        empresaId: empresaId,
        nombre: _nombre.text.trim(),
        moneda: _moneda,
        menores: _menores!,
        desde: _desde!,
      ),
    };

    if (mounted) hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;
    final banco = widget.banco;
    final nombre = _nombre.text.trim();
    final cuanto = importeEnPantalla(_menores ?? 0, _moneda);

    return cuadroDeDosLados(
      alAzul: [
        IconoClaro(_esCaja ? Icons.payments_outlined : Icons.savings_outlined),
        const SizedBox(height: AppSpacing.md),
        Text(
          banco?.nombre ?? (nombre.isEmpty ? 'Caja nueva' : nombre),
          style: AppTypography.heading2.copyWith(color: Colors.white),
        ),
        TextoClaro(banco?.detalle ?? 'Efectivo'),
        const SizedBox(height: AppSpacing.xxl),
        const RotuloClaro('Va a empezar con'),
        DineroEnGrande(_menores ?? 0, moneda: _moneda, tamano: 36),
        if (_desde case final d?) TextoClaro('el ${fechaDeNegocioCorta(d)}'),
      ],
      titulo: _esCaja ? 'Agregar efectivo' : 'Poner el saldo inicial',
      boton: _esCaja ? 'Agregar la caja' : 'Guardar el saldo',
      cuerpo: [
        if (_esCaja)
          EnFila([
            RisegTextField(
              key: const Key('saldo-inicial-nombre'),
              label: '¿Cómo se llama?',
              hint: 'Caja chica',
              controller: _nombre,
              errorText: faltas['nombre'],
              inputFormatters: [LengthLimitingTextInputFormatter(80)],
              onChanged: (_) => setState(() {}),
            ),
            RisegSelect<String>(
              key: const Key('saldo-inicial-moneda'),
              label: 'Moneda',
              value: _moneda,
              items: [
                for (final MapEntry(:key, :value) in _monedas.entries)
                  RisegSelectItem(value: key, label: value),
              ],
              onChanged: (v) => setState(() => _moneda = v!),
            ),
          ]),
        EnFila([
          CampoDeImporte(
            key: const Key('saldo-inicial-cuanto'),
            etiqueta: '¿Cuánto había?',
            campo: _cuanto,
            falta: faltas['cuanto'],
            alCambiar: () => setState(() {}),
          ),
          CampoDeFecha(
            key: const Key('saldo-inicial-desde'),
            etiqueta: '¿En qué fecha?',
            dia: _desde,
            falta: faltas['desde'],
            alElegir: (d) => setState(() => _desde = d),
          ),
        ]),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(
                text: 'Desde ese día se cuenta todo. ',
                style: AppTypography.bodyStrong,
              ),
              TextSpan(
                text:
                    'Lo que entró o salió antes ya está dentro de los $cuanto y no se suma '
                    'otra vez.',
              ),
            ],
          ),
          style: AppTypography.body,
        ),
        CajaDeAviso(
          mensaje: _esCaja
              ? 'Cuenta bien lo que hay: una vez guardado ya no se cambia.'
              : 'Revísalo con tu estado de cuenta: una vez guardado ya no se cambia.',
        ),
      ],
    );
  }
}

class _Renombrar extends StatefulWidget {
  const _Renombrar({required this.donde, required this.caja});

  final DondeFinanzas donde;
  final CuentaFinanciera caja;

  @override
  State<_Renombrar> createState() => _RenombrarState();
}

class _RenombrarState extends State<_Renombrar>
    with DeclaraSuTrabajoSinGuardar<_Renombrar>, CuadroQueGuarda {
  late final _nombre = TextEditingController(text: widget.caja.nombre);

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'renombrar';

  @override
  String get queSePierde => 'el nombre nuevo de la caja';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _nombre.text.trim() != widget.caja.nombre;

  @override
  bool get listo => _nombre.text.trim().isNotEmpty;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.renombrarCaja(
      empresaId: widget.donde.empresaId,
      caja: widget.caja,
      nombre: _nombre.text.trim(),
    );

    if (mounted) hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    alAzul: [
      const IconoClaro(Icons.payments_outlined),
      const SizedBox(height: AppSpacing.md),
      Text(
        _nombre.text.trim().isEmpty ? widget.caja.nombre : _nombre.text.trim(),
        style: AppTypography.heading2.copyWith(color: Colors.white),
      ),
      const TextoClaro('Efectivo'),
      const SizedBox(height: AppSpacing.xxl),
      const RotuloClaro('Hoy tiene'),
      DineroEnGrande(widget.caja.saldoMenores, moneda: widget.caja.moneda, tamano: 36),
    ],
    titulo: 'Cambiar el nombre',
    boton: 'Guardar el nombre',
    sePuede: hayCambiosSinGuardar,
    cuerpo: [
      RisegTextField(
        key: const Key('renombrar-nombre'),
        label: '¿Cómo se llama?',
        controller: _nombre,
        errorText: conFaltas && !listo ? 'Escribe cómo se llama.' : null,
        inputFormatters: [LengthLimitingTextInputFormatter(80)],
        onChanged: (_) => setState(() {}),
      ),
      const Text(
        'Lo que ya se registró en ella no cambia: sólo se ve con el nombre nuevo.',
        style: AppTypography.body,
      ),
    ],
  );
}

// ===========================================================================
// Transferir
// ===========================================================================

class _Transferir extends StatefulWidget {
  const _Transferir({required this.donde, this.desde, this.corrige});

  final DondeFinanzas donde;
  final String? desde;

  /// Nula al hacer una nueva. **Las cuentas ya no cambian**: para eso se cancela.
  final Transferencia? corrige;

  @override
  State<_Transferir> createState() => _TransferirState();
}

class _TransferirState extends State<_Transferir>
    with DeclaraSuTrabajoSinGuardar<_Transferir>, CuadroQueGuarda {
  late final _importe = TextEditingController(
    text: switch (widget.corrige) {
      final t? => textoDeMenores(t.importeMenores),
      null => '',
    },
  );
  late final _concepto = TextEditingController(text: widget.corrige?.concepto);
  final _motivo = TextEditingController();

  late String? _de = widget.corrige?.de.id ?? widget.desde;
  late String? _a = widget.corrige?.a.id;
  late DiaDeNegocio? _fecha = widget.corrige?.fecha;

  List<CuentaFinanciera>? _cuentas;
  Failure? _fallo;

  late final String _alAbrir;

  String get _escrito => [
    _de,
    _a,
    _fecha?.enTexto,
    _importe.text,
    _concepto.text,
    _motivo.text,
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'transferir';

  @override
  String get queSePierde =>
      widget.corrige == null ? 'la transferencia' : 'la corrección de la transferencia';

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
    for (final c in [_importe, _concepto, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _leer() async {
    setState(() => _fallo = null);

    final leidas = await widget.donde.repositorio.cuentas(empresaId: widget.donde.empresaId);

    if (!mounted) return;

    setState(
      () => leidas.when(
        ok: (todas) => _cuentas = [for (final c in todas) c.cuenta],
        failure: (f) => _fallo = f,
      ),
    );
  }

  CuentaFinanciera? _cuenta(String? id) =>
      id == null ? null : _cuentas?.where((c) => c.id == id).firstOrNull;

  /// Las que pueden dar o recibir, sin la otra y en su misma moneda.
  List<CuentaFinanciera> _elegibles({String? menos, String? moneda}) => [
    for (final c in _cuentas ?? const <CuentaFinanciera>[])
      if (!c.faltaElSaldoInicial &&
          (c.activa || widget.corrige != null) &&
          c.id != menos &&
          (moneda == null || c.moneda == moneda))
        c,
  ];

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  /// Lo que ya se había movido, al corregir.
  int get _yaMovido => widget.corrige?.importeMenores ?? 0;

  Map<String, String> get _faltas {
    final de = _cuenta(_de);

    return {
      if (conFaltas) ...{
        if (_de == null) 'de': 'Elige de cuál sale.',
        if (_a == null) 'a': 'Elige a cuál entra.',
        if (_menores == 0) 'importe': 'Escribe cuánto.',
        if (_fecha == null) 'fecha': 'Elige la fecha.',
      },
      if (de != null)
        if (siNoAlcanza(de, _menores, yaSalia: _yaMovido) case final f?) 'importe': f,
      if (siEsAntesDeEmpezar(de, _fecha) ?? siEsAntesDeEmpezar(_cuenta(_a), _fecha)
          case final f?)
        'fecha': f,
    };
  }

  @override
  bool get listo =>
      _faltas.isEmpty && (widget.corrige == null || _motivo.text.trim().isNotEmpty);

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final datos = (importeMenores: _menores, fecha: _fecha!, concepto: textoONada(_concepto));
    final hecho = switch (widget.corrige) {
      final t? => await repositorio.corregirTransferencia(
        empresaId: empresaId,
        transferencia: t,
        datos: datos,
        motivo: _motivo.text.trim(),
      ),
      null => await repositorio.transferir(
        empresaId: empresaId,
        deCuenta: _de!,
        aCuenta: _a!,
        datos: datos,
      ),
    };

    if (mounted) hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;
    final (de, a) = (_cuenta(_de), _cuenta(_a));
    final corrige = widget.corrige;
    final mueve = _menores - _yaMovido;

    RisegSelect<String> cual(
      String llave,
      String etiqueta,
      String? elegida,
      List<CuentaFinanciera> entre,
      ValueChanged<String?> alElegir,
    ) => RisegSelect<String>(
      key: Key('transferir-$llave'),
      label: etiqueta,
      value: elegida,
      hint: _cuentas == null ? 'Leyendo tus cuentas…' : null,
      errorText: faltas[llave],
      enabled: _cuentas != null && corrige == null,
      items: [for (final c in entre) RisegSelectItem(value: c.id!, label: c.etiqueta)],
      onChanged: alElegir,
    );

    return cuadroDeDosLados(
      alAzul: [
        const RotuloClaro('Así quedan'),
        const SizedBox(height: AppSpacing.md),
        _queda(de, 'La cuenta de la que sale', -mueve),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Center(
            child: PildoraClara(
              importeEnPantalla(_menores, de?.moneda ?? a?.moneda ?? 'MXN'),
              icono: Icons.arrow_downward,
            ),
          ),
        ),
        _queda(a, 'La cuenta a la que entra', mueve),
      ],
      titulo: corrige == null ? 'Transferir entre tus cuentas' : 'Corregir la transferencia',
      boton: corrige == null ? 'Transferir' : 'Guardar la corrección',
      sePuede: _cuentas != null,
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
          cual(
            'de',
            '¿De cuál sale?',
            de?.id,
            _elegibles(menos: _a),
            (v) => setState(() {
              _de = v;
              // OTRA MONEDA: la que recibía ya no sirve.
              if (_cuenta(_a)?.moneda != _cuenta(v)?.moneda) _a = null;
            }),
          ),
          cual(
            'a',
            '¿A cuál entra?',
            a?.id,
            _elegibles(menos: _de, moneda: de?.moneda),
            (v) => setState(() => _a = v),
          ),
        ]),
        EnFila([
          CampoDeImporte(
            key: const Key('transferir-importe'),
            etiqueta: 'Importe',
            campo: _importe,
            falta: faltas['importe'],
            alCambiar: () => setState(() {}),
          ),
          CampoDeFecha(
            key: const Key('transferir-fecha'),
            etiqueta: 'Fecha',
            dia: _fecha,
            falta: faltas['fecha'],
            alElegir: (d) => setState(() => _fecha = d),
          ),
        ]),
        RisegTextField(
          key: const Key('transferir-concepto'),
          label: 'Concepto (si quieres)',
          controller: _concepto,
          inputFormatters: [LengthLimitingTextInputFormatter(160)],
          onChanged: (_) => setState(() {}),
        ),
        if (corrige != null) campoDelMotivo('¿Por qué se corrige?', _motivo),
        Text(
          'No es un ingreso ni un egreso: el dinero sigue siendo tuyo.',
          style: AppTypography.body.copyWith(color: context.colors.textMuted),
        ),
      ],
    );
  }

  Widget _queda(CuentaFinanciera? c, String sinElegir, int cambio) => Vidrio(
    c?.nombre ?? sinElegir,
    valor: c == null ? '—' : importeEnPantalla(c.saldoMenores + cambio, c.moneda),
    nota: c == null ? null : 'Hoy tiene ${importeEnPantalla(c.saldoMenores, c.moneda)}',
    grande: true,
  );
}

class _VerTransferencia extends StatefulWidget {
  const _VerTransferencia({
    required this.donde,
    required this.transferenciaId,
    required this.puedeTransferir,
  });

  final DondeFinanzas donde;
  final String transferenciaId;
  final bool puedeTransferir;

  @override
  State<_VerTransferencia> createState() => _VerTransferenciaState();
}

class _VerTransferenciaState extends State<_VerTransferencia> {
  Transferencia? _transferencia;
  Failure? _fallo;
  bool _cambio = false;
  bool _cancelando = false;

  DondeFinanzas get _donde => widget.donde;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final leida = await _donde.repositorio.transferencia(
      empresaId: _donde.empresaId,
      transferenciaId: widget.transferenciaId,
    );

    if (!mounted) return;

    setState(
      () => leida.when(ok: (t) => _transferencia = t, failure: (f) => _fallo = f),
    );
  }

  void _quedo(Transferencia t) => setState(() {
    _transferencia = t;
    _cambio = true;
  });

  Future<void> _corregir() async {
    final t = await mostrarCuadro<Transferencia>(
      context,
      _Transferir(donde: _donde, corrige: _transferencia),
    );

    if (!mounted) return;
    // TAMBIÉN SI SE SALIÓ: pudo rechazarse porque alguien más la movió.
    if (t == null) return _leer();

    _quedo(t);
  }

  Future<void> _cancelar() async {
    final t = _transferencia!;
    final importe = importeEnPantalla(t.importeMenores, t.moneda);
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: '¿Cancelar esta transferencia?',
      advertencia:
          'Los $importe regresan a ${t.de.nombre} y salen de ${t.a.nombre}. Queda en los '
          'cancelados de las dos cuentas.',
      etiquetaMotivo: '¿Por qué?',
      confirmarLabel: 'Cancelar la transferencia',
      cancelarLabel: 'Volver',
      errorMotivoRequerido: 'Escribe por qué.',
      destructivo: true,
    );

    if (motivo == null || !mounted) return;

    setState(() => _cancelando = true);

    final hecho = await _donde.repositorio.cancelarTransferencia(
      empresaId: _donde.empresaId,
      transferencia: t,
      motivo: motivo,
    );

    if (!mounted) return;

    setState(() => _cancelando = false);
    hecho.when(
      ok: _quedo,
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _transferencia;
    final cancelacion = t?.cancelacion;
    final sePuede = t != null && cancelacion == null && widget.puedeTransferir;

    return CuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.swap_horiz),
        const SizedBox(height: AppSpacing.md),
        Text(
          t?.folio ?? 'Transferencia',
          style: AppTypography.heading2.copyWith(color: Colors.white),
        ),
        if (t != null) ...[
          TextoClaro(fechaDeNegocioCorta(t.fecha)),
          const SizedBox(height: AppSpacing.xl),
          RotuloClaro(cancelacion == null ? 'Se movieron' : 'Se habían movido'),
          DineroEnGrande(t.importeMenores, moneda: t.moneda, tamano: 36),
        ],
      ],
      titulo: 'Transferencia entre tus cuentas',
      cuerpo: [
        if (t == null)
          _fallo == null
              ? const LinearProgressIndicator()
              : Text(
                  'No se pudo abrir. ${MensajesHumanos.deMutacion(_fallo!)}',
                  style: AppTypography.body.copyWith(color: context.colors.error),
                )
        else ...[
          if (cancelacion != null)
            CajaDeAviso(
              mensaje: 'Se canceló el ${fechaCorta(cancelacion.cuando)}: ${cancelacion.motivo}',
            ),
          RisegTarjeta(
            hijo: Column(
              children: [
                _dato('Salió de', t.de.nombre),
                const Divider(height: AppSpacing.xl),
                _dato('Entró a', t.a.nombre),
                if (t.concepto case final c?) ...[
                  const Divider(height: AppSpacing.xl),
                  _dato('Concepto', c),
                ],
              ],
            ),
          ),
          HistorialDeLoQuePaso(
            titulo: 'Qué ha pasado con esta transferencia',
            leer: () => _donde.repositorio.historialDeTransferencia(
              empresaId: _donde.empresaId,
              transferenciaId: t.id,
            ),
            vuelta: t.version,
          ),
        ],
      ],
      botones: [
        RisegButton(
          key: const Key('transferencia-cerrar'),
          label: 'Cerrar',
          variant: RisegButtonVariant.ghost,
          onPressed: _cancelando ? null : () => Navigator.of(context).pop(_cambio),
        ),
        if (sePuede) ...[
          RisegButton(
            key: const Key('transferencia-cancelar'),
            label: 'Cancelar la transferencia',
            variant: RisegButtonVariant.danger,
            loading: _cancelando,
            onPressed: _cancelar,
          ),
          RisegButton(
            key: const Key('transferencia-corregir'),
            label: 'Corregir',
            onPressed: _cancelando ? null : _corregir,
          ),
        ],
      ],
    );
  }

  Widget _dato(String que, String valor) => Row(
    spacing: AppSpacing.md,
    children: [
      Text(que, style: AppTypography.body),
      Expanded(child: TarjetaDeDatos.fuerte(valor)),
    ],
  );
}

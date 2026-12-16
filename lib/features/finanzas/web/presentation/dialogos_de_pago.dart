/// **Los cuadros de un pago**: registrarlo (f5-2), corregirlo (f5-4), aplicar lo que sobró y
/// cancelarlo (f5-5).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/modelos/cobro.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/pagos_repositorio_http.dart';
import '../modelos/pago.dart';
import 'piezas_de_documento.dart';
import 'reparto_del_pago.dart';

const extensionesDelComprobante = ['pdf', 'jpg', 'jpeg', 'png'];

typedef ClientePorElegir = ({String id, String nombre});

/// Lo que todos los cuadros necesitan.
typedef DondeSePaga = ({
  PagosRepositorioHttp repositorio,
  String empresaId,
  GuardiaDeSalida guardia,
});

/// Cómo quedó, y si algo se quedó a medias: el pago se registró y su comprobante no subió.
typedef PagoGuardado = ({DetalleDePago detalle, String? aviso});

/// Con [cliente] ya se sabe de quién es; si no, se elige de [clientes]. Con [cuentaId], esa
/// cuenta ya sale marcada.
Future<PagoGuardado?> mostrarRegistrarPago(
  BuildContext context, {
  required DondeSePaga donde,
  required SelectorDeArchivo elegir,
  ClientePorElegir? cliente,
  Future<Result<List<ClientePorElegir>>> Function()? clientes,
  String? cuentaId,
}) => _mostrar(
  context,
  _Captura(
    donde: donde,
    elegir: elegir,
    cliente: cliente,
    clientes: clientes,
    cuentaId: cuentaId,
  ),
);

Future<PagoGuardado?> mostrarCorregirPago(
  BuildContext context, {
  required DondeSePaga donde,
  required DetalleDePago detalle,
}) => _mostrar(
  context,
  _Captura(
    donde: donde,
    corrige: detalle,
    cliente: (id: detalle.pago.clienteId, nombre: detalle.pago.cliente),
  ),
);

/// Aplica [dinero], que ya entró, a otras cuentas de [cliente].
Future<DetalleDePago?> mostrarAplicarLoQueSobra(
  BuildContext context, {
  required DondeSePaga donde,
  required DineroSinAplicar dinero,
  required ClientePorElegir cliente,
  String? cuentaId,
}) => _mostrar(
  context,
  _Aplicar(donde: donde, dinero: dinero, cliente: cliente, cuentaId: cuentaId),
);

Future<DetalleDePago?> mostrarCancelarPago(
  BuildContext context, {
  required DondeSePaga donde,
  required DetalleDePago detalle,
}) => _mostrar(context, _Cancelar(donde: donde, detalle: detalle));

Future<T?> _mostrar<T>(BuildContext context, Widget cuadro) =>
    showDialog<T>(context: context, barrierDismissible: false, builder: (_) => cuadro);

String _subtitulo(Pago p) => '${p.folio} · ${p.cliente} · ${fechaDeNegocioCorta(p.recibido)}';

String? _oNada(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

/// Lo común: guardar, el rechazo y salir sin guardar.
mixin _CuadroDePago<W extends StatefulWidget> on State<W>, DeclaraSuTrabajoSinGuardar<W> {
  bool guardando = false;
  bool conFaltas = false;
  String? rechazo;

  /// Lo capturado **ya quedó**. El cuadro sigue montado mientras se cierra, y quien lo abrió ya
  /// puede estar navegando: sin esto, el router preguntaría «¿Salir sin guardar?».
  bool yaQuedo = false;

  final _lugarDelMotivo = GlobalKey();
  bool _faltaElMotivo = false;

  DondeSePaga get donde;

  bool get listo;

  Future<void> mandar();

  @override
  GuardiaDeSalida get guardia => donde.guardia;

  Future<void> guardar() async {
    setState(() {
      conFaltas = true;
      rechazo = null;
    });

    if (!listo) return _enseniarElMotivo();

    setState(() => guardando = true);
    await mandar();
  }

  /// El motivo va al final: en una ventana baja su aviso quedaba escondido y el botón parecía
  /// no hacer nada.
  void _enseniarElMotivo() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_lugarDelMotivo.currentContext case final c? when _faltaElMotivo) {
      risegLlevarLaVistaA(c, alineacion: 1);
    }
  });

  void seRechazo(Failure f) => setState(() {
    guardando = false;
    rechazo = MensajesHumanos.deMutacion(f);
  });

  void cerrarCon(Object resultado) {
    yaQuedo = true;
    Navigator.of(context).pop(resultado);
  }

  Future<void> _salir() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  Widget cuadro({
    required String titulo,
    required String subtitulo,
    required String boton,
    required List<Widget> cuerpo,
    String salir = 'Cancelar',
    bool destruye = false,
    bool sePuede = true,
  }) => CuadroDeDocumento(
    titulo: titulo,
    subtitulo: subtitulo,
    aviso: rechazo,
    cuerpo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: cuerpo,
    ),
    botones: [
      RisegButton(
        label: salir,
        variant: RisegButtonVariant.ghost,
        onPressed: guardando ? null : _salir,
      ),
      RisegButton(
        key: const Key('pago-guardar'),
        label: boton,
        variant: destruye ? RisegButtonVariant.danger : RisegButtonVariant.primary,
        loading: guardando,
        onPressed: sePuede ? guardar : null,
      ),
    ],
  );

  Widget campoDelMotivo(String etiqueta, TextEditingController motivo, {String? ayuda}) {
    _faltaElMotivo = conFaltas && motivo.text.trim().isEmpty;

    return KeyedSubtree(
      key: _lugarDelMotivo,
      child: RisegTextField(
        key: const Key('pago-motivo'),
        label: etiqueta,
        controller: motivo,
        errorText: _faltaElMotivo ? 'Escribe por qué.' : null,
        helperText: ayuda,
        inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}

/// Lo que debe el cliente se lee al abrir el cuadro, y de ahí sale el reparto.
mixin _LeeLoQueDebe<W extends StatefulWidget> on _CuadroDePago<W> {
  LoQueSePuedePagar? porPagar;
  Failure? falloAlLeer;
  Reparto? reparto;
  int _lectura = 0;

  void alLeer(LoQueSePuedePagar leido);

  Future<void> leerLoQueDebe(String clienteId) async {
    final lectura = ++_lectura;

    setState(() {
      porPagar = null;
      falloAlLeer = null;
      ponerReparto(null);
    });

    final leido = await donde.repositorio.loQueSePuedePagar(
      empresaId: donde.empresaId,
      clienteId: clienteId,
    );

    if (!mounted || lectura != _lectura) return;

    setState(
      () => leido.when(
        ok: (l) {
          porPagar = l;
          alLeer(l);
        },
        failure: (f) => falloAlLeer = f,
      ),
    );
  }

  void ponerReparto(Reparto? nuevo) {
    final anterior = reparto;
    reparto = nuevo;

    // SUS CAMPOS SIGUEN EN PANTALLA hasta el siguiente cuadro.
    if (anterior != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => anterior.soltar());
    }
  }

  @override
  void dispose() {
    reparto?.soltar();
    super.dispose();
  }

  Widget sinLeer(String clienteId) => switch (falloAlLeer) {
    final f? => Row(
      children: [
        Expanded(
          child: Text(
            'No se pudo leer lo que debe. ${MensajesHumanos.deMutacion(f)}',
            style: AppTypography.body.copyWith(color: context.colors.error),
          ),
        ),
        TextButton(
          onPressed: () => leerLoQueDebe(clienteId),
          child: const Text('Intentar de nuevo'),
        ),
      ],
    ),
    null => const LinearProgressIndicator(),
  };
}

// ===========================================================================
// Registrar y corregir
// ===========================================================================

class _Captura extends StatefulWidget {
  const _Captura({
    required this.donde,
    this.corrige,
    this.cliente,
    this.clientes,
    this.cuentaId,
    this.elegir,
  });

  final DondeSePaga donde;

  /// Nulo al registrar.
  final DetalleDePago? corrige;

  final ClientePorElegir? cliente;
  final Future<Result<List<ClientePorElegir>>> Function()? clientes;
  final String? cuentaId;
  final SelectorDeArchivo? elegir;

  @override
  State<_Captura> createState() => _CapturaState();
}

class _CapturaState extends State<_Captura>
    with DeclaraSuTrabajoSinGuardar<_Captura>, _CuadroDePago, _LeeLoQueDebe {
  Pago? get _pago => widget.corrige?.pago;
  bool get _corrige => _pago != null;

  late final _importe = TextEditingController(
    text: switch (_pago?.importeMenores) {
      final m? => textoDeMenores(m),
      null => '',
    },
  );
  late final _referencia = TextEditingController(text: _pago?.referencia);
  late final _notas = TextEditingController(text: _pago?.observaciones);
  final _motivo = TextEditingController();

  late DiaDeNegocio? _recibido = _pago?.recibido;
  late FormaDePago? _forma = _pago?.forma;
  late String? _entroA = _pago?.entroA?.id;
  late String _moneda = _pago?.moneda ?? 'MXN';

  /// Lo eligió la persona: ya no se propone.
  late bool _eligioDonde = _corrige;

  List<ClientePorElegir>? _clientes;
  Failure? _sinClientes;
  late String? _clienteId = widget.cliente?.id;
  ArchivoElegido? _comprobante;

  late String _alAbrir;

  String get _escrito => [
    _clienteId,
    _importe.text,
    _recibido?.enTexto,
    _forma?.codigo,
    _entroA,
    _moneda,
    _referencia.text,
    _notas.text,
    _motivo.text,
    _comprobante?.nombre,
    for (final r in reparto?.marcados ?? const <RenglonDeReparto>[])
      '${r.cuenta.id}=${r.campo.text}',
  ].join('|');

  @override
  DondeSePaga get donde => widget.donde;

  @override
  String get queSePierde => _corrige ? 'la corrección del pago' : 'el pago que estabas registrando';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;

    if (widget.cliente case final c?) {
      _clientes = [c];
      leerLoQueDebe(c.id);
    } else {
      _leerClientes();
    }
  }

  @override
  void dispose() {
    for (final c in [_importe, _referencia, _notas, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _leerClientes() async {
    setState(() => _sinClientes = null);

    final leidos = await widget.clientes!();

    if (!mounted) return;

    setState(
      () => leidos.when(ok: (c) => _clientes = c, failure: (f) => _sinClientes = f),
    );
  }

  // =========================================================================
  // El reparto
  // =========================================================================

  int? get _total => menoresDeTexto(_importe.text);

  Set<String> get _monedas => {'MXN', for (final c in porPagar?.cuentas ?? const <CuentaPorPagar>[]) c.cuenta.moneda};

  @override
  void alLeer(LoQueSePuedePagar leido) {
    final limpio = !hayCambiosSinGuardar;

    if (!_corrige) {
      final suya = leido.cuentas.where((c) => c.cuenta.id == widget.cuentaId).firstOrNull;
      final monedas = {for (final c in leido.cuentas) c.cuenta.moneda};

      _moneda = suya?.cuenta.moneda ?? (monedas.length == 1 ? monedas.single : 'MXN');
    }
    _armarReparto();
    if (limpio) _alAbrir = _escrito;
  }

  void _armarReparto() {
    final suyas = widget.corrige?.aplicaciones ?? const <AplicacionDePago>[];
    final yaPagadas = {for (final a in suyas) a.cuenta.id};
    final renglones = [
      for (final a in suyas) RenglonDeReparto(a.cuenta, yaTenia: a.menores),
      for (final c in porPagar!.cuentas)
        if (c.cuenta.moneda == _moneda && !yaPagadas.contains(c.cuenta.id))
          RenglonDeReparto(c.cuenta, depositaEn: c.depositaEn),
    ]..sort((a, b) => a.cuenta.vence.enTexto.compareTo(b.cuenta.vence.enTexto));
    final nuevo = Reparto(renglones);

    for (final r in renglones) {
      if (r.cuenta.id == widget.cuentaId) nuevo.marcar(r, si: true, total: _total);
    }
    ponerReparto(nuevo);
    _proponerDonde();
  }

  List<CuentaParaCobrar> get _bancarias => [
    for (final b in porPagar?.bancarias ?? const <CuentaParaCobrar>[])
      if (b.moneda == _moneda) b,
    // LA QUE YA TENÍA sigue ahí aunque hoy esté inactiva.
    if (_pago?.entroA case final b?
        when !(porPagar?.bancarias.any((x) => x.id == b.id) ?? false))
      b,
  ];

  /// Donde ese cliente debía depositar. **Sólo propone**, y el efectivo no entra a ninguna.
  void _proponerDonde() {
    if (_eligioDonde) return;

    final r = reparto!;
    final candidatas = r.vacio ? r.renglones : r.marcados;

    _entroA = _forma == FormaDePago.efectivo
        ? null
        : candidatas
              .map((x) => x.depositaEn)
              .nonNulls
              .where((id) => _bancarias.any((b) => b.id == id))
              .firstOrNull;
  }

  void _alMover() => setState(_proponerDonde);

  // =========================================================================
  // Guardar
  // =========================================================================

  Map<String, String> get _faltas => !conFaltas
      ? const {}
      : {
          if (_clienteId == null) 'cliente': 'Elige de quién es el pago.',
          if ((_total ?? 0) == 0) 'importe': 'Escribe cuánto recibiste.',
          if (_recibido == null) 'recibido': 'Falta la fecha en que se recibió.',
          if (_forma == null) 'forma': 'Elige cómo pagó.',
        };

  @override
  bool get listo {
    final r = reparto;
    if (r == null || _faltas.isNotEmpty) return false;
    if (!r.completo(_moneda) || (_corrige && _motivo.text.trim().isEmpty)) return false;
    if (r.aplicado <= _total!) return true;

    rechazo =
        'Repartiste ${importeEnPantalla(r.aplicado, _moneda)} y recibiste '
        '${importeEnPantalla(_total, _moneda)}. Baja lo de alguna cuenta.';
    return false;
  }

  @override
  Future<void> mandar() async {
    final datos = (
      importeMenores: _total!,
      recibido: _recibido!,
      forma: _forma!,
      entroA: _entroA,
      referencia: _oNada(_referencia),
      observaciones: _oNada(_notas),
    );
    final hecho = switch (_pago) {
      final p? => await donde.repositorio.corregir(
        empresaId: donde.empresaId,
        pago: p,
        datos: datos,
        reparto: reparto!.porCuenta,
        motivo: _motivo.text.trim(),
      ),
      null => await donde.repositorio.registrar(
        empresaId: donde.empresaId,
        clienteId: _clienteId!,
        moneda: _moneda,
        datos: datos,
        reparto: reparto!.porCuenta,
      ),
    };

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
  Future<PagoGuardado> _guardarComprobante(DetalleDePago d) async {
    final archivo = _comprobante;
    if (archivo == null) return (detalle: d, aviso: null);

    final subido = await donde.repositorio.subirComprobante(
      empresaId: donde.empresaId,
      pagoId: d.pago.id,
      archivo: archivo,
    );

    return subido.when(
      ok: (conArchivo) => (detalle: conArchivo, aviso: null),
      failure: (f) => (
        detalle: d,
        aviso:
            '${d.pago.folio} quedó registrado, pero su comprobante no se guardó: '
            '${MensajesHumanos.deMutacion(f)} Súbelo desde el pago.',
      ),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;
    final r = reparto;

    final importe = RisegTextField(
      key: const Key('pago-importe'),
      label: 'Importe recibido${_moneda == 'MXN' ? '' : ' · $_moneda'}',
      controller: _importe,
      errorText: faltas['importe'],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      onChanged: (_) => setState(() => reparto?.recalcular(_total)),
    );
    final recibido = RisegDateField(
      key: const Key('pago-recibido'),
      label: '¿Cuándo se recibió?',
      value: _recibido?.comoFechaLocal,
      errorText: faltas['recibido'],
      lastDate: DiaDeNegocio.hoy().comoFechaLocal,
      onChanged: (v) => setState(() => _recibido = DiaDeNegocio.deFechaLocal(v)),
    );
    final forma = RisegSelect<FormaDePago>(
      key: const Key('pago-forma'),
      label: '¿Cómo pagó?',
      value: _forma,
      errorText: faltas['forma'],
      items: [for (final f in FormaDePago.values) RisegSelectItem(value: f, label: f.nombre)],
      onChanged: (v) => setState(() {
        _forma = v;
        if (reparto != null) _proponerDonde();
      }),
    );
    final donde = RisegSelect<String?>(
      key: const Key('pago-entro-a'),
      label: '¿A qué cuenta entró?',
      value: _entroA,
      enabled: porPagar != null,
      items: [
        const RisegSelectItem(value: null, label: 'A ninguna'),
        for (final b in _bancarias) RisegSelectItem(value: b.id, label: b.etiqueta),
      ],
      onChanged: (v) => setState(() {
        _entroA = v;
        _eligioDonde = true;
      }),
    );
    final referencia = RisegTextField(
      key: const Key('pago-referencia'),
      label: 'Referencia · opcional',
      controller: _referencia,
      inputFormatters: [LengthLimitingTextInputFormatter(80)],
      onChanged: (_) => setState(() {}),
    );
    final notas = RisegTextField(
      key: const Key('pago-notas'),
      label: 'Observaciones · opcional',
      controller: _notas,
      inputFormatters: [LengthLimitingTextInputFormatter(1000)],
      onChanged: (_) => setState(() {}),
    );

    return cuadro(
      titulo: _corrige ? 'Corregir el pago' : 'Registrar un pago',
      subtitulo: switch (_pago) {
        final p? => _subtitulo(p),
        null => 'Anota el dinero que ya recibiste y a qué cuentas corresponde.',
      },
      boton: _corrige ? 'Guardar la corrección' : 'Registrar el pago',
      sePuede: _clienteId == null || r != null,
      cuerpo: [
        if (_corrige) ...[
          EnFila([importe, recibido]),
          EnFila([forma, donde]),
          EnFila([referencia, notas]),
        ] else ...[
          EnFila([_cliente(faltas['cliente']), importe]),
          EnFila([recibido, forma]),
          EnFila([donde, referencia]),
          if (_monedas.length > 1) _cualMoneda(),
        ],
        if (_clienteId case final id?)
          if (r == null) sinLeer(id) else ..._reparto(r),
        if (_corrige) ...[
          if (r != null) _loQueCambia(r),
          campoDelMotivo('¿Por qué se corrige?', _motivo),
        ] else ...[
          EnFila([_elComprobante(), notas]),
        ],
      ],
    );
  }

  Widget _cliente(String? falta) => switch (_sinClientes) {
    final f? => Row(
      children: [
        Expanded(
          child: Text(
            'No se pudieron leer los clientes. ${MensajesHumanos.deEmpresa(f)}',
            style: AppTypography.caption.copyWith(color: context.colors.error),
          ),
        ),
        TextButton(onPressed: _leerClientes, child: const Text('Intentar de nuevo')),
      ],
    ),
    null => RisegSelect<String>(
      key: const Key('pago-cliente'),
      label: 'Cliente',
      value: _clienteId,
      hint: _clientes == null ? 'Leyendo los clientes…' : null,
      errorText: falta,
      enabled: widget.cliente == null && _clientes != null,
      items: [
        for (final c in _clientes ?? const <ClientePorElegir>[])
          RisegSelectItem(value: c.id, label: c.nombre),
      ],
      onChanged: (id) {
        if (id == null || id == _clienteId) return;

        setState(() {
          _clienteId = id;
          _eligioDonde = false;
        });
        leerLoQueDebe(id);
      },
    ),
  };

  Widget _cualMoneda() => Segmentos(
    children: [
      for (final m in _monedas)
        Segmento(
          key: Key('pago-moneda-$m'),
          texto: m == 'MXN' ? 'Pesos' : m,
          marcado: m == _moneda,
          alPulsar: () => setState(() {
            _moneda = m;
            _eligioDonde = false;
            _armarReparto();
          }),
        ),
    ],
  );

  List<Widget> _reparto(Reparto r) {
    final total = _total ?? 0;
    final sinAplicar = _corrige
        ? 0
        : porPagar!.sinAplicar
              .where((d) => d.moneda == _moneda)
              .fold(0, (suma, d) => suma + d.menores);

    return [
      if (r.renglones.isEmpty)
        CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje:
              'Este cliente no debe nada${_moneda == 'MXN' ? '' : ' en $_moneda'}. Puedes '
              'registrar el pago: queda sin aplicar hasta su siguiente factura o recibo.',
        )
      else
        TablaDeReparto(
          reparto: r,
          moneda: _moneda,
          total: _total,
          conFaltas: conFaltas,
          corrige: _corrige,
          alCambiar: _alMover,
        ),
      if (!_corrige && r.renglones.isNotEmpty && total > 0 && r.aplicado <= total)
        CajaDeAviso(
          key: const Key('pago-como-queda'),
          tono: TonoDeAviso.info,
          mensaje: r.comoQueda(total, _moneda),
        ),
      if (sinAplicar > 0)
        CajaDeAviso(
          key: const Key('pago-ya-tenia'),
          tono: TonoDeAviso.info,
          mensaje:
              'De pagos anteriores ya tiene ${importeEnPantalla(sinAplicar, _moneda)} sin aplicar. '
              'Para usarlos, abre ese pago o la cuenta: aquí sólo va el dinero nuevo.',
        ),
    ];
  }

  Widget _elComprobante() {
    final colors = context.colors;
    final archivo = _comprobante;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Comprobante · opcional', style: AppTypography.label.copyWith(color: colors.textMuted)),
        const SizedBox(height: AppSpacing.xxs),
        if (archivo == null)
          RisegButton(
            key: const Key('pago-comprobante'),
            label: 'Elegir PDF o imagen',
            icon: Icons.attach_file,
            variant: RisegButtonVariant.secondary,
            onPressed: guardando ? null : _elegirComprobante,
          )
        else
          Row(
            children: [
              Expanded(child: Text(archivo.nombre, overflow: TextOverflow.ellipsis)),
              TextButton(
                key: const Key('pago-quitar-comprobante'),
                onPressed: guardando ? null : () => setState(() => _comprobante = null),
                child: const Text('Quitar'),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _elegirComprobante() async {
    final elegido = await widget.elegir!(extensionesDelComprobante);

    if (elegido != null && mounted) setState(() => _comprobante = elegido);
  }

  /// Sólo lo que de verdad se mueve.
  Widget _loQueCambia(Reparto r) {
    final p = _pago!;
    final total = _total;

    if (total == null) return const SizedBox.shrink();

    String dinero(int m) => importeEnPantalla(m, _moneda);
    String falta(int m) => m == 0 ? 'nada' : dinero(m);

    final cambios = [
      if (total != p.importeMenores)
        AntesYDespues('Importe:', antes: dinero(p.importeMenores), despues: dinero(total)),
      if (_recibido case final d? when d != p.recibido)
        AntesYDespues(
          'Se recibió:',
          antes: fechaDeNegocioCorta(p.recibido),
          despues: fechaDeNegocioCorta(d),
        ),
      for (final x in r.renglones)
        if ((r.marcado(x) ? x.importe ?? 0 : 0) case final ahora when ahora != x.yaTenia && ahora <= x.debe)
          AntesYDespues(
            'A ${x.cuenta.folio} le falta:',
            antes: falta(x.cuenta.saldoMenores),
            despues: falta(x.debe - ahora),
          ),
      if (total - r.aplicado case final sobra when sobra >= 0 && sobra != p.sinAplicarMenores)
        AntesYDespues('Sin aplicar:', antes: dinero(p.sinAplicarMenores), despues: dinero(sobra)),
    ];

    return cambios.isEmpty
        ? const SizedBox.shrink()
        : RecuadroAzul(
            key: const Key('pago-lo-que-cambia'),
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Lo que cambia', style: AppTypography.heading3),
                ...cambios,
              ],
            ),
          );
  }
}

// ===========================================================================
// Aplicar lo que sobró
// ===========================================================================

class _Aplicar extends StatefulWidget {
  const _Aplicar({
    required this.donde,
    required this.dinero,
    required this.cliente,
    required this.cuentaId,
  });

  final DondeSePaga donde;
  final DineroSinAplicar dinero;
  final ClientePorElegir cliente;
  final String? cuentaId;

  @override
  State<_Aplicar> createState() => _AplicarState();
}

class _AplicarState extends State<_Aplicar>
    with DeclaraSuTrabajoSinGuardar<_Aplicar>, _CuadroDePago, _LeeLoQueDebe {
  /// El recién leído: pudo moverse desde que se abrió la pantalla.
  late DineroSinAplicar _dinero = widget.dinero;
  Map<String, int> _alAbrir = const {};

  @override
  DondeSePaga get donde => widget.donde;

  @override
  String get queSePierde => 'a qué cuentas ibas a aplicar el dinero';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && '${reparto?.porCuenta ?? const {}}' != '$_alAbrir';

  @override
  void initState() {
    super.initState();
    leerLoQueDebe(widget.cliente.id);
  }

  @override
  void alLeer(LoQueSePuedePagar leido) {
    _dinero =
        leido.sinAplicar.where((d) => d.pagoId == _dinero.pagoId).firstOrNull ?? _dinero;

    final nuevo = Reparto([
      for (final c in leido.cuentas)
        if (c.cuenta.moneda == _dinero.moneda) RenglonDeReparto(c.cuenta),
    ]);

    for (final r in nuevo.renglones) {
      if (r.cuenta.id == widget.cuentaId) nuevo.marcar(r, si: true, total: _dinero.menores);
    }
    ponerReparto(nuevo);
    _alAbrir = nuevo.porCuenta;
  }

  @override
  bool get listo {
    final r = reparto;
    if (r == null || !r.completo(_dinero.moneda)) return false;

    rechazo = r.vacio
        ? 'Marca a qué cuenta se aplica.'
        : r.aplicado > _dinero.menores
        ? 'Sólo quedan ${importeEnPantalla(_dinero.menores, _dinero.moneda)} por aplicar.'
        : null;
    return rechazo == null;
  }

  @override
  Future<void> mandar() async {
    final hecho = await donde.repositorio.aplicar(
      empresaId: donde.empresaId,
      dinero: _dinero,
      reparto: reparto!.porCuenta,
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final r = reparto;

    return cuadro(
      titulo: 'Aplicar lo que falta',
      subtitulo:
          '${_dinero.folio} · ${widget.cliente.nombre} · quedan '
          '${importeEnPantalla(_dinero.menores, _dinero.moneda)}',
      boton: 'Aplicar',
      sePuede: r != null && r.renglones.isNotEmpty,
      cuerpo: [
        if (r == null)
          sinLeer(widget.cliente.id)
        else if (r.renglones.isEmpty)
          const CajaDeAviso(
            tono: TonoDeAviso.info,
            mensaje:
                'Este cliente no debe nada por ahora. Cuando salga su siguiente factura o recibo, '
                'Seventra te lo ofrece en esa cuenta.',
          )
        else ...[
          TablaDeReparto(
            reparto: r,
            moneda: _dinero.moneda,
            total: _dinero.menores,
            conFaltas: conFaltas,
            alCambiar: () => setState(() {}),
          ),
          if (!r.vacio && r.aplicado <= _dinero.menores)
            CajaDeAviso(
              key: const Key('pago-como-queda'),
              tono: TonoDeAviso.info,
              mensaje: r.comoQueda(_dinero.menores, _dinero.moneda),
            ),
        ],
      ],
    );
  }
}

// ===========================================================================
// Cancelar
// ===========================================================================

class _Cancelar extends StatefulWidget {
  const _Cancelar({required this.donde, required this.detalle});

  final DondeSePaga donde;
  final DetalleDePago detalle;

  @override
  State<_Cancelar> createState() => _CancelarState();
}

class _CancelarState extends State<_Cancelar>
    with DeclaraSuTrabajoSinGuardar<_Cancelar>, _CuadroDePago {
  final _motivo = TextEditingController();

  @override
  DondeSePaga get donde => widget.donde;

  @override
  String get queSePierde => 'la cancelación del pago';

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
    final hecho = await donde.repositorio.cancelar(
      empresaId: donde.empresaId,
      pago: widget.detalle.pago,
      motivo: _motivo.text.trim(),
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.detalle.pago;
    final aplicaciones = widget.detalle.aplicaciones;
    final dinero = AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures);

    return cuadro(
      titulo: 'Cancelar el pago',
      subtitulo: _subtitulo(p),
      boton: 'Cancelar el pago',
      salir: 'Volver',
      destruye: true,
      cuerpo: [
        CajaDeAviso(
          mensaje:
              'No se puede deshacer. Los ${importeEnPantalla(p.importeMenores, p.moneda)} dejan de '
              'contar como recibidos'
              '${switch (aplicaciones.length) {
                0 => '.',
                1 => ' y una cuenta vuelve a deber:',
                final n => ' y $n cuentas vuelven a deber:',
              }}',
        ),
        if (aplicaciones.isNotEmpty)
          RisegTableBase<AplicacionDePago>(
            rows: aplicaciones,
            columns: [
              RisegColumn(
                label: 'CUENTA',
                cellBuilder: (a) => DosRenglones(
                  a.cuenta.folio,
                  a.cuenta.nombresDeServicios,
                  estilo: AppTypography.bodyStrong,
                ),
              ),
              RisegColumn(
                label: 'SE LE QUITA',
                width: 150,
                alignment: TextAlign.right,
                cellBuilder: (a) => Text(
                  importeEnPantalla(a.menores, p.moneda),
                  textAlign: TextAlign.right,
                  style: dinero,
                ),
              ),
              RisegColumn(
                label: 'VUELVE A DEBER',
                width: 150,
                alignment: TextAlign.right,
                cellBuilder: (a) => Text(
                  importeEnPantalla(a.cuenta.saldoMenores + a.menores, p.moneda),
                  textAlign: TextAlign.right,
                  style: dinero.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        campoDelMotivo(
          '¿Por qué se cancela?',
          _motivo,
          ayuda: 'El pago y su comprobante se conservan, en la pestaña Cancelados.',
        ),
      ],
    );
  }
}

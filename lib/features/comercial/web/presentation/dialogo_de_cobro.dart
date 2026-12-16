import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/direcciones/direccion.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/leido.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/fiscal/regimen_fiscal.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/clientes_repositorio_http.dart';
import '../datos/cobro_repositorio_http.dart';
import '../modelos/cobro.dart';
import '../modelos/contacto.dart';
import '../modelos/entidad_fiscal.dart';
import '../modelos/portal_de_cliente.dart';
import 'caja_de_aviso.dart';
import 'captura_del_cobro.dart';
import 'datos_para_facturar.dart';
import 'ejemplo_del_cobro.dart';
import 'paso_de_cobro_en_frase.dart';
import 'tabla_de_periodos.dart';

/// Qué se está haciendo con el cobro. Cambia lo que se dice y si se pide motivo.
enum ActoDeCobro { crear, programar, corregir }

/// Guarda el cobro de un servicio que ya existe.
typedef GuardarCobro =
    Future<Result<ConfiguracionDeCobro>> Function(CobroEnviado cobro, String motivo);

/// Abre **«Cómo se cobra»** en dos pasos y devuelve el cobro ya revisado, o nulo.
///
/// Sin [alGuardar] **no guarda nada**: lo devuelve para el alta de un servicio que todavía
/// no existe, que lo manda junto con lo demás.
Future<CobroListo?> mostrarDialogoDeCobro(
  BuildContext context, {
  required CobroRepositorioHttp cobro,
  required ClientesRepositorioHttp clientes,
  required String empresaId,
  required String clienteId,
  required String subtitulo,
  required CapturaDeCobro inicial,
  required GuardiaDeSalida guardia,
  required DiaDeNegocio hoy,
  ActoDeCobro acto = ActoDeCobro.crear,
  DiaDeNegocio? empiezaElServicio,
  VigenciaDeCobro? partiendoDe,
  GuardarCobro? alGuardar,
}) => showDialog<CobroListo>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoDeCobro(
    cobro: cobro,
    clientes: clientes,
    empresaId: empresaId,
    clienteId: clienteId,
    subtitulo: subtitulo,
    inicial: inicial,
    guardia: guardia,
    hoy: hoy,
    acto: acto,
    empiezaElServicio: empiezaElServicio,
    partiendoDe: partiendoDe,
    alGuardar: alGuardar,
  ),
);

class ClavesDeCobro {
  const ClavesDeCobro();

  Key get factura => const Key('cobro-factura');
  Key get recibo => const Key('cobro-recibo');
  Key get razonSocial => const Key('cobro-razon-social');
  Key get usoDeCfdi => const Key('cobro-uso-de-cfdi');
  Key get metodo => const Key('cobro-metodo');
  Key get agrupacion => const Key('cobro-agrupacion');
  Key get diaDeInicio => const Key('cobro-dia-de-inicio');
  Key get agregarPaso => const Key('cobro-agregar-paso');
  Key get cuenta => const Key('cobro-cuenta');
  Key get otroCorreo => const Key('cobro-otro-correo');
  Key get agregarCorreo => const Key('cobro-agregar-correo');
  Key get nada => const Key('cobro-descuento-nada');
  Key get porDia => const Key('cobro-descuento-dia');
  Key get porHora => const Key('cobro-descuento-hora');
  Key get montoFijo => const Key('cobro-descuento-fijo');
  Key get tolerancia => const Key('cobro-tolerancia');
  Key get montoPorDia => const Key('cobro-monto-dia');
  Key get montoPorHora => const Key('cobro-monto-hora');
  Key get desde => const Key('cobro-desde');
  Key get portal => const Key('cobro-portal');
  Key get observaciones => const Key('cobro-observaciones');
  Key get motivo => const Key('cobro-motivo');
  Key get siguiente => const Key('cobro-siguiente');
  Key get guardar => const Key('cobro-guardar');
}

const ClavesDeCobro clavesDeCobro = ClavesDeCobro();

class _DialogoDeCobro extends StatefulWidget {
  const _DialogoDeCobro({
    required this.cobro,
    required this.clientes,
    required this.empresaId,
    required this.clienteId,
    required this.subtitulo,
    required this.inicial,
    required this.guardia,
    required this.hoy,
    required this.acto,
    required this.empiezaElServicio,
    required this.partiendoDe,
    required this.alGuardar,
  });

  final CobroRepositorioHttp cobro;
  final ClientesRepositorioHttp clientes;
  final String empresaId;
  final String clienteId;
  final String subtitulo;
  final CapturaDeCobro inicial;
  final GuardiaDeSalida guardia;
  final DiaDeNegocio hoy;
  final ActoDeCobro acto;
  final DiaDeNegocio? empiezaElServicio;
  final VigenciaDeCobro? partiendoDe;
  final GuardarCobro? alGuardar;

  @override
  State<_DialogoDeCobro> createState() => _DialogoDeCobroState();
}

class _DialogoDeCobroState extends State<_DialogoDeCobro>
    with DeclaraSuTrabajoSinGuardar<_DialogoDeCobro> {
  // UNA COPIA: cancelar tiene que dejar lo de antes como estaba.
  late final CapturaDeCobro _c = widget.inicial.copia(desde: widget.inicial.desde);

  /// Se toma **al abrir**, en `initState`: perezosa se calcularía al primer «¿hay cambios?»,
  /// que llega cuando ya los hay, y nunca se preguntaría antes de tirarlos.
  late final String _huellaInicial;

  late final _diaDeInicio = TextEditingController(text: _c.diaDeInicio?.toString());
  late final _tolerancia = TextEditingController(text: _c.toleranciaMinutos?.toString());
  late final _porDia = TextEditingController(text: _dinero(_c.porDiaMenores));
  late final _porHora = TextEditingController(text: _dinero(_c.porHoraMenores));
  late final _observaciones = TextEditingController(text: _c.observaciones);
  final _otroCorreo = TextEditingController();
  final _motivo = TextEditingController();

  Leido<EntidadFiscal>? _razones;
  Leido<ContactoDeCliente>? _contactos;
  Leido<PortalDeCliente>? _portales;
  Leido<CuentaParaCobrar>? _cuentas;
  Leido<ClaveDelSat>? _usos;
  List<RegimenFiscal> _regimenes = const [];

  /// El domicilio fiscal de cada razón social que se ha elegido: de ahí sale el código
  /// postal. Sin entrada, se está leyendo.
  final _domicilios = <String, Result<Direccion?>>{};

  /// El primer periodo con las fechas que salen de lo capturado, y los pasos **como estaban
  /// al pedirlo**: si después se mueve uno, cada fecha sigue siendo la suya.
  (PeriodoDeCobro, List<EtapaEnCaptura>)? _ejemplo;
  Timer? _esperaDelEjemplo;
  String? _ejemploPedido;
  bool _calculando = false;

  /// Los doce periodos ya calculados: con ellos se está en el paso 2.
  PeriodosDeCobro? _vista;

  bool _trabajando = false;

  /// Se pintan las faltas **después del primer intento**: nadie quiere un formulario que
  /// nace en rojo.
  bool _mostrarFaltas = false;
  final _delServidor = <String, String>{};
  String? _rechazo;
  String? _errorDelCorreo;

  bool get _corrige => widget.acto == ActoDeCobro.corregir;

  static String? _dinero(int? menores) => menores == null ? null : textoDeMenores(menores);

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'cómo se cobra el servicio';

  @override
  bool get hayCambiosSinGuardar =>
      _c.huella != _huellaInicial ||
      _motivo.text.trim().isNotEmpty ||
      _otroCorreo.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _huellaInicial = _c.huella;
    _cargar();
    _pedirEjemplo();
    _leerDomicilio();
  }

  @override
  void dispose() {
    _esperaDelEjemplo?.cancel();

    for (final c in [
      _diaDeInicio,
      _tolerancia,
      _porDia,
      _porHora,
      _observaciones,
      _otroCorreo,
      _motivo,
    ]) {
      c.dispose();
    }

    super.dispose();
  }

  Future<void> _cargar() async {
    final (razones, contactos, portales, cuentas, usos, regimenes) = await (
      widget.clientes.listarEntidadesFiscales(
        empresaId: widget.empresaId,
        clienteId: widget.clienteId,
      ),
      widget.clientes.listarContactos(
        empresaId: widget.empresaId,
        clienteId: widget.clienteId,
      ),
      widget.clientes.listarPortales(
        empresaId: widget.empresaId,
        clienteId: widget.clienteId,
      ),
      widget.cobro.cuentas(widget.empresaId),
      widget.cobro.usosDeCfdi(widget.empresaId),
      widget.clientes.listarRegimenes(empresaId: widget.empresaId),
    ).wait;

    if (!mounted) return;

    setState(() {
      _razones = leido(razones);
      _contactos = leido(contactos);
      _portales = leido(portales, permiso: 'Portales');
      _cuentas = leido(cuentas);
      _usos = leido(usos);
      // SIN EL CATÁLOGO se ve la clave sola, que es lo que pide el portal.
      _regimenes = regimenes.when(ok: (r) => r, failure: (_) => const []);
    });
  }

  Future<void> _leerDomicilio() async {
    final id = _c.razonSocialId;

    if (id == null || _domicilios[id] is Ok<Direccion?>) return;

    final leido = await widget.clientes.verDomicilioFiscal(
      empresaId: widget.empresaId,
      clienteId: widget.clienteId,
      entidadId: id,
    );

    if (mounted) setState(() => _domicilios[id] = leido);
  }

  void _poner(VoidCallback cambio) {
    setState(() {
      cambio();
      _delServidor.clear();
      _rechazo = null;
    });
    _pedirEjemplo();
  }

  /// Pide las fechas del ejemplo cuando algo que las mueve cambió. **Espera a que se deje de
  /// escribir** y no dice nada si no se puede: lo que falta o no cuadra se dice al avanzar.
  void _pedirEjemplo() {
    final dia = _c.diaDeInicio;

    if (dia == null || dia < 1 || dia > 31) {
      _esperaDelEjemplo?.cancel();
      _ejemploPedido = null;
      setState(() {
        _ejemplo = null;
        _calculando = false;
      });
      return;
    }

    final desde = _c.desde ?? widget.empiezaElServicio ?? widget.hoy;
    final etapas = _c.etapasDeEjemplo();
    final pedido = jsonEncode([desde.enTexto, dia, etapas]);

    if (pedido == _ejemploPedido) return;

    final pasos = [..._c.etapas];

    _ejemploPedido = pedido;
    _esperaDelEjemplo?.cancel();
    setState(() => _calculando = true);

    _esperaDelEjemplo = Timer(const Duration(milliseconds: 350), () async {
      final vista = await widget.cobro.vistaPrevia(
        empresaId: widget.empresaId,
        desde: desde,
        diaDeInicio: dia,
        etapas: etapas,
      );

      // SI YA SE CAMBIÓ OTRA COSA, esta respuesta es de lo de antes.
      if (!mounted || _ejemploPedido != pedido) return;

      setState(() {
        _calculando = false;
        _ejemplo = vista.when(
          ok: (v) => switch (v.periodos.firstOrNull) {
            final primero? => (primero, pasos),
            null => null,
          },
          failure: (_) => null,
        );
      });
    });
  }

  Map<String, String> get _faltas => {
    if (_mostrarFaltas) ...{
      ..._c.loQueFalta(),
      if (_corrige && _motivo.text.trim().isEmpty) 'reason': 'Escribe por qué se corrige.',
    },
    ..._delServidor,
  };

  // =========================================================================
  // Avanzar y guardar
  // =========================================================================

  Future<void> _siguiente() async {
    final pendiente = _otroCorreo.text.trim();

    // UN CORREO ESCRITO Y SIN AGREGAR SE PERDERÍA SIN QUE NADIE LO NOTE.
    if (pendiente.isNotEmpty && !_agregarCorreo()) return;

    setState(() {
      _mostrarFaltas = true;
      _rechazo = null;
      // Lo que dijo el servidor la vez pasada se vuelve a preguntar: pudo arreglarse fuera.
      _delServidor.clear();
    });

    if (_faltas.isNotEmpty) return;

    setState(() => _trabajando = true);

    final cobro = _c.aEnviar();
    final vista = await widget.cobro.vistaPrevia(
      empresaId: widget.empresaId,
      desde: cobro.desde,
      diaDeInicio: cobro.diaDeInicio,
      etapas: cobro.etapas,
    );

    if (!mounted) return;

    vista.when(
      ok: (v) => setState(() {
        _trabajando = false;
        _vista = v;
      }),
      failure: _rechazar,
    );
  }

  Future<void> _guardar() async {
    final vista = _vista!;
    final listo = CobroListo(
      captura: _c,
      resumen: resumenDeCobro(_c.documento!, _c.diaDeInicio!, vista.etapas),
    );
    final guardar = widget.alGuardar;

    if (guardar == null) {
      Navigator.of(context).pop(listo);
      return;
    }

    final desde = _c.desde!;

    if (!_corrige && desde.diasDesde(widget.hoy) < 0) {
      final seguro = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Empieza en una fecha que ya pasó?',
        message:
            'Se cobra así desde el ${fechaDeNegocioCorta(desde)}. Si ya entregaste un '
            'documento de esos días, revisa que siga siendo correcto.',
        confirmLabel: 'Sí, desde ese día',
        cancelLabel: 'Volver a revisar',
      );

      if (seguro != true || !mounted) return;
    }

    setState(() {
      _trabajando = true;
      _rechazo = null;
    });

    final resultado = await guardar(_c.aEnviar(), _motivo.text.trim());

    if (!mounted) return;

    resultado.when(
      ok: (_) => Navigator.of(context).pop(listo),
      failure: _rechazar,
    );
  }

  /// 🔑 **Un rechazo nunca cierra el cuadro.** Si dice en qué campo, se vuelve al paso 1 y
  /// se pinta ahí; si no, se dice arriba.
  void _rechazar(Failure fallo) {
    final mensaje = MensajesHumanos.deMutacion(fallo);
    final extra = fallo is ApiHttpFailure ? fallo.extra : const <String, Object?>{};
    final campo = switch (extra['stage']) {
      final int lugar => CapturaDeCobro.claveDelPaso(lugar),
      _ => extra['field'],
    };

    setState(() {
      _trabajando = false;
      _rechazo = mensaje;

      if (campo is String) {
        _delServidor[campo] = mensaje;
        _vista = null;
      }
    });
  }

  Future<void> _cancelar() async {
    if (hayCambiosSinGuardar) {
      final salir = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Salir sin guardar?',
        message: 'Se pierde lo que capturaste de cómo se cobra.',
        confirmLabel: 'Salir sin guardar',
        cancelLabel: 'Seguir capturando',
        destructive: true,
      );

      if (salir != true || !mounted) return;
    }

    Navigator.of(context).pop();
  }

  bool _agregarCorreo() {
    final correo = _otroCorreo.text.trim();

    if (!CapturaDeCobro.esCorreo(correo)) {
      setState(() => _errorDelCorreo = 'Ese correo no está bien escrito.');

      return false;
    }

    _poner(() {
      _errorDelCorreo = null;
      _c.ponerCorreo(correo, puesto: true);
      _otroCorreo.clear();
    });

    return true;
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ventana = MediaQuery.sizeOf(context);
    final vista = _vista;

    return Dialog(
      backgroundColor: colors.surfaceSunken,
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: SizedBox(
        width: math.min(ventana.width, 1000),
        height: math.min(ventana.height, 860),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                vista != null
                    ? '¿Así se va a cobrar?'
                    : switch (widget.acto) {
                        ActoDeCobro.crear => 'Cómo se cobra',
                        ActoDeCobro.programar => 'Cambiar cómo se cobra desde una fecha',
                        ActoDeCobro.corregir => 'Corregir cómo se cobra',
                      },
                style: AppTypography.heading2,
              ),
              Text(
                widget.subtitulo,
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
              const SizedBox(height: AppSpacing.sm),
              _indicador(),
              const Divider(height: AppSpacing.xl),
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(vista == null ? 'cobro-1' : 'cobro-2'),
                  child: vista == null ? _formulario() : _revision(vista),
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
    final paso = _vista == null ? 0 : 1;

    return Wrap(
      spacing: AppSpacing.md,
      children: [
        for (final (i, nombre) in const ['Cómo se cobra', 'Revisa las fechas'].indexed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                i < paso
                    ? Icons.check_circle
                    : i == paso
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
                color: i < paso
                    ? colors.success
                    : i == paso
                    ? colors.accent
                    : colors.textMuted,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                '${i + 1}. $nombre',
                style: (i == paso ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                  color: i == paso ? colors.textPrimary : colors.textMuted,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _pie() {
    final colors = context.colors;
    final enElDos = _vista != null;
    final faltas = _faltas;

    // UN RECHAZO SIN CAMPO NO TIENE OTRO LUGAR DONDE VERSE; con faltas, se dice cuántas.
    final aviso =
        _rechazo ??
        switch (faltas.length) {
          0 => null,
          1 => faltas.values.first,
          final n => 'Faltan $n cosas por revisar: están marcadas en rojo.',
        };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (aviso != null) ...[
          Text(
            aviso,
            key: const Key('cobro-aviso'),
            style: AppTypography.caption.copyWith(color: colors.error),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                enElDos ? 'Paso 2 de 2' : 'Paso 1 de 2 · Nada se guarda todavía',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  RisegButton(
                    label: 'Cancelar',
                    variant: RisegButtonVariant.ghost,
                    onPressed: _trabajando ? null : _cancelar,
                  ),
                  if (enElDos)
                    RisegButton(
                      label: 'Atrás',
                      variant: RisegButtonVariant.secondary,
                      onPressed: _trabajando
                          ? null
                          : () => setState(() {
                              _vista = null;
                              _rechazo = null;
                            }),
                    ),
                  if (enElDos)
                    RisegButton(
                      key: clavesDeCobro.guardar,
                      label: widget.alGuardar == null ? 'Cobrar así' : 'Guardar',
                      loading: _trabajando,
                      onPressed: _trabajando ? null : _guardar,
                    )
                  else
                    RisegButton(
                      key: clavesDeCobro.siguiente,
                      label: 'Siguiente: revisa las fechas',
                      loading: _trabajando,
                      onPressed: _trabajando ? null : _siguiente,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --- Paso 1 --------------------------------------------------------------

  Widget _formulario() {
    final colors = context.colors;
    final faltas = _faltas;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.acto == ActoDeCobro.programar) ...[
          const CajaDeAviso(
            tono: TonoDeAviso.info,
            mensaje:
                'Viene copiado de como se cobra hoy. Cambia lo que haga falta y di desde qué '
                'día: lo de antes termina solo el día anterior.',
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        _documento(faltas),
        const SizedBox(height: AppSpacing.md),
        _dias(faltas),
        const SizedBox(height: AppSpacing.md),
        _enDosColumnas(_cuentaYCorreos(faltas), _descuento(faltas)),
        const SizedBox(height: AppSpacing.md),
        RisegTarjeta(
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _enDosColumnas(
                RisegDateField(
                  key: clavesDeCobro.desde,
                  label: 'Se cobra así desde',
                  value: _c.desde?.comoFechaLocal,
                  errorText: faltas['startsOn'],
                  helperText: switch (widget.empiezaElServicio) {
                    final d? => 'El servicio empieza el ${fechaDeNegocioCorta(d)}.',
                    null => null,
                  },
                  onChanged: (v) => _poner(() => _c.desde = DiaDeNegocio.deFechaLocal(v)),
                ),
                _selectorDePortal(faltas),
              ),
              const SizedBox(height: AppSpacing.md),
              RisegTextField(
                key: clavesDeCobro.observaciones,
                label: 'Observaciones (opcional)',
                controller: _observaciones,
                maxLines: 2,
                errorText: faltas['notes'],
                inputFormatters: [LengthLimitingTextInputFormatter(2000)],
                onChanged: (t) => _poner(() => _c.observaciones = t),
              ),
              if (_corrige) ...[
                const SizedBox(height: AppSpacing.md),
                RisegTextField(
                  key: clavesDeCobro.motivo,
                  label: 'Por qué se corrige',
                  controller: _motivo,
                  errorText: faltas['reason'],
                  helperText: 'Queda en la bitácora.',
                  inputFormatters: [LengthLimitingTextInputFormatter(500)],
                  onChanged: (_) => _poner(() {}),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Corregir cambia lo que estuvo mal desde el principio. Si el trato con el '
                  'cliente cambió, usa «Cambiar desde una fecha».',
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _enDosColumnas(Widget izquierda, Widget derecha) => LayoutBuilder(
    builder: (context, caja) => caja.maxWidth < 720
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [izquierda, const SizedBox(height: AppSpacing.md), derecha],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: izquierda),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: derecha),
            ],
          ),
  );

  Widget _error(String? texto) => texto == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xxs),
          child: Text(
            texto,
            style: AppTypography.caption.copyWith(color: context.colors.error),
          ),
        );

  /// Lo elegido que **ya no está en la lista** —se archivó, o no se puede leer— sigue
  /// viéndose con su nombre: sin esto el selector saldría vacío y parecería que se perdió.
  List<RisegSelectItem<String?>> _conElElegido(
    List<RisegSelectItem<String?>> opciones,
    String? elegido,
    String? nombre,
  ) => [
    ...opciones,
    if (elegido != null && !opciones.any((o) => o.value == elegido))
      RisegSelectItem(value: elegido, label: '${nombre ?? 'El que ya tenía'} (no disponible)'),
  ];

  Widget _documento(Map<String, String> faltas) {
    final colors = context.colors;
    final recibo = _c.documento == DocumentoDeCobro.recibo;
    final razones = _razones;

    return RisegTarjeta(
      titulo: '¿Qué documento se entrega?',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _enDosColumnas(
            RisegOpcion(
              key: clavesDeCobro.factura,
              titulo: 'Factura (CFDI)',
              subtitulo: 'Lleva los datos que pide el portal de factura.',
              marcada: _c.documento == DocumentoDeCobro.factura,
              alPulsar: () => _poner(() => _c.elegirDocumento(DocumentoDeCobro.factura)),
            ),
            RisegOpcion(
              key: clavesDeCobro.recibo,
              titulo: 'Recibo de pago',
              subtitulo: 'Sólo si las líneas no llevan IVA.',
              marcada: recibo,
              alPulsar: () => _poner(() => _c.elegirDocumento(DocumentoDeCobro.recibo)),
            ),
          ),
          _error(faltas['documentType']),
          const SizedBox(height: AppSpacing.xs),
          _enDosColumnas(
              RisegSelect<String?>(
                key: clavesDeCobro.razonSocial,
                label: recibo
                    ? 'Razón social (opcional)'
                    : 'Razón social que recibe la factura',
                value: _c.razonSocialId,
                hint: razones == null ? 'Leyendo…' : 'Elige',
                errorText: faltas['fiscalEntityId'],
                helperText: razones == null
                    ? null
                    : !razones.sePudo
                    ? razones.noSePudo
                    : razones.filas.any((r) => r.estaActiva)
                    ? null
                    : 'Este cliente no tiene razones sociales activas: se dan de alta en su '
                          'expediente.',
                items: _conElElegido(
                  [
                    if (recibo) const RisegSelectItem(value: null, label: 'Sin indicar'),
                    for (final r in razones?.filas ?? const <EntidadFiscal>[])
                      if (r.estaActiva) RisegSelectItem(value: r.id, label: r.razonSocial),
                  ],
                  _c.razonSocialId,
                  widget.partiendoDe?.razonSocial?.nombre,
                ),
                onChanged: (v) {
                  _poner(() => _c.razonSocialId = v);
                  _leerDomicilio();
                },
              ),
              recibo ? _agrupacion(faltas) : _usoDeCfdi(faltas),
          ),
          if (!recibo) ...[
            const SizedBox(height: AppSpacing.md),
            _enDosColumnas(
              RisegSelect<MetodoDePago>(
                key: clavesDeCobro.metodo,
                label: 'Método de pago',
                value: _c.metodo,
                hint: 'Elige',
                errorText: faltas['paymentMethod'] ?? faltas['requiresComplement'],
                items: [
                  // «NO APLICA» ES DE LOS RECIBOS, que no preguntan el método.
                  for (final m in const [MetodoDePago.pue, MetodoDePago.ppd])
                    RisegSelectItem(value: m, label: m.nombre),
                ],
                onChanged: (v) => _poner(() => _c.metodo = v),
              ),
              _agrupacion(faltas),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Con PPD, en el portal la forma de pago va «99 · Por definir» y cada pago '
              'necesita su complemento. Con PUE, el pago es en una sola exhibición.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
            ..._deEstaRazonSocial(),
          ],
        ],
      ),
    );
  }

  Widget _agrupacion(Map<String, String> faltas) => RisegSelect<AgrupacionDeCobro>(
    key: clavesDeCobro.agrupacion,
    label: 'Se junta con otros servicios',
    value: _c.agrupacion,
    hint: 'Elige',
    errorText: faltas['grouping'],
    items: [
      for (final a in AgrupacionDeCobro.values) RisegSelectItem(value: a, label: a.nombre),
    ],
    onChanged: (v) => _poner(() => _c.agrupacion = v),
  );

  Widget _usoDeCfdi(Map<String, String> faltas) {
    final usos = _usos;

    return RisegSelect<String?>(
      key: clavesDeCobro.usoDeCfdi,
      label: 'Uso de CFDI',
      value: _c.usoDeCfdi,
      hint: usos == null ? 'Leyendo…' : 'Elige',
      errorText: faltas['cfdiUse'],
      helperText: usos == null || usos.sePudo ? null : usos.noSePudo,
      items: _conElElegido(
        [
          for (final u in usos?.filas ?? const <ClaveDelSat>[])
            RisegSelectItem(value: u.codigo, label: u.etiqueta),
        ],
        _c.usoDeCfdi,
        widget.partiendoDe?.factura?.uso?.etiqueta,
      ),
      onChanged: (v) => _poner(() => _c.usoDeCfdi = v),
    );
  }

  /// Lo que el portal pide y ya se sabe de la razón social elegida. **Lo que falta se dice y
  /// no impide guardar**: se captura en el cliente, no aquí.
  List<Widget> _deEstaRazonSocial() {
    final razon = _razones?.filas.where((r) => r.id == _c.razonSocialId).firstOrNull;

    if (razon == null) return const [];

    final domicilio = _domicilios[razon.id];
    final codigoPostal = domicilio?.when(ok: (d) => d?.codigoPostal, failure: (_) => null);
    final regimen = _regimenes.where((r) => r.codigo == razon.regimenFiscal).firstOrNull;
    final faltan = [
      if (razon.rfc == null) 'el RFC',
      if (domicilio is Ok<Direccion?> && codigoPostal == null) 'el código postal',
      if (razon.regimenFiscal == null) 'el régimen fiscal',
    ];
    final enLista = faltan.length < 2
        ? faltan.join()
        : '${faltan.take(faltan.length - 1).join(', ')} y ${faltan.last}';

    return [
      const SizedBox(height: AppSpacing.md),
      RecuadroFiscal(
        key: const Key('cobro-de-esta-razon-social'),
        hijo: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'DE ESTA RAZÓN SOCIAL',
              style: AppTypography.label.copyWith(color: context.colors.textMuted),
            ),
            const SizedBox(height: AppSpacing.sm),
            RisegFieldGrid(
              children: [
                DatoFiscal('RFC', razon.rfc),
                DatoFiscal(
                  'Código postal',
                  codigoPostal,
                  enVezDelValor: switch (domicilio) {
                    null => 'Leyendo…',
                    Ok<Direccion?>() => null,
                    _ => noSePuedeMostrar,
                  },
                ),
                DatoFiscal('Régimen fiscal', razon.regimenFiscal, nota: regimen?.nombre),
              ],
            ),
          ],
        ),
      ),
      if (faltan.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.sm),
        CajaDeAviso(
          mensaje:
              '${faltan.length == 1 ? 'Falta' : 'Faltan'} $enLista de esta razón social. '
              'Puedes guardar y seguir; sin ${faltan.length == 1 ? 'él' : 'ellos'} no se '
              'puede facturar. Se captura en el cliente, en «Razones sociales».',
        ),
      ],
    ];
  }

  Widget _dias(Map<String, String> faltas) {
    final colors = context.colors;
    final dia = _c.diaDeInicio;
    final ejemplo = switch (_ejemplo) {
      (final periodo, final pasos) => EjemploDelCobro(
        periodo: periodo,
        etapas: pasos,
        documento: _c.documento,
      ),
      null => null,
    };
    final cadaDocumento = _c.documento == DocumentoDeCobro.recibo ? 'recibo' : 'factura';

    return RisegTarjeta(
      titulo: '¿Qué días?',
      nota:
          'Elige a la izquierda. A la derecha ves la fecha que sale, con el primer mes que '
          'vas a cobrar.',
      hijo: AnimatedOpacity(
        // MIENTRAS SE VUELVE A CALCULAR, lo de antes se ve apagado: ya no es seguro.
        duration: const Duration(milliseconds: 120),
        opacity: _calculando && ejemplo != null ? 0.75 : 1,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RenglonDeDias(
            nombre: NombreDelRenglon('Qué días cobras', 'El periodo de cada $cadaDocumento'),
            ejemplo: RecuadroDeEjemplo(
              cuando: ejemplo?.cuando,
              fecha: ejemplo == null
                  ? null
                  : rangoDeFechas(ejemplo.periodo.inicio, ejemplo.periodo.fin),
            ),
            error: faltas['periodStartDay'],
            frase: [
              const Text('Empieza el día', style: AppTypography.body),
              NumeroEnFrase(
                key: clavesDeCobro.diaDeInicio,
                etiqueta: 'Día en que empieza el periodo',
                controlador: _diaDeInicio,
                alCambiar: (n) => _poner(() => _c.diaDeInicio = n),
              ),
              if (dia != null && dia >= 1 && dia <= 31)
                Text(
                  dia == 1
                      ? 'y termina el último día del mes'
                      : 'y termina el día ${dia - 1} del mes siguiente',
                  style: AppTypography.body,
                ),
            ],
          ),
          for (final (i, paso) in _c.etapas.indexed)
            PasoDeCobroEnFrase(
              // POR IDENTIDAD: al mover un paso, lo escrito se mueve con él.
              key: ObjectKey(paso),
              paso: paso,
              lugar: i,
              todos: _c.etapas,
              documento: _c.documento,
              ejemplo: ejemplo,
              error: faltas[CapturaDeCobro.claveDelPaso(i)],
              alCambiar: () => _poner(() {}),
              alMover: (cuanto) => _poner(() => _c.moverPaso(paso, cuanto)),
              alQuitar: () => _poner(() => _c.quitarPaso(paso)),
            ),
          _error(faltas['stages']),
          if (ejemplo != null && _c.etapas.every((e) => e.tieneFecha()))
            LineaDelCobro(ejemplo: ejemplo),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                key: clavesDeCobro.agregarPaso,
                onPressed: _c.etapas.length >= 20 ? null : () => _poner(_c.agregarPaso),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar otro paso'),
              ),
              Text(
                '· carga a portal, validación, revisión, autorización…',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ],
        ),
      ),
    );
  }

  Widget _cuentaYCorreos(Map<String, String> faltas) {
    final colors = context.colors;
    final cuentas = _cuentas;
    final contactos = [
      for (final c in _contactos?.filas ?? const <ContactoDeCliente>[])
        if ((c.correo ?? '').trim().isNotEmpty) c,
    ];
    final deContactos = {for (final c in contactos) c.correo!.trim().toLowerCase()};
    final otros = [
      for (final c in _c.correos)
        if (!deContactos.contains(c.toLowerCase())) c,
    ];

    return RisegTarjeta(
      titulo: '¿A qué cuenta deposita?',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RisegSelect<String?>(
            key: clavesDeCobro.cuenta,
            label: 'Cuenta de la empresa',
            value: _c.cuentaId,
            errorText: faltas['bankAccountId'],
            helperMaxLines: 3,
            helperText: cuentas == null
                ? null
                : !cuentas.sePudo
                ? cuentas.noSePudo
                : cuentas.filas.isEmpty
                ? 'Todavía no hay cuentas. Se dan de alta en Organización › Cuentas bancarias.'
                : null,
            items: _conElElegido(
              [
                const RisegSelectItem(value: null, label: 'Sin indicar'),
                for (final c in cuentas?.filas ?? const <CuentaParaCobrar>[])
                  RisegSelectItem(value: c.id, label: c.etiqueta),
              ],
              _c.cuentaId,
              widget.partiendoDe?.cuenta?.alias,
            ),
            onChanged: (v) => _poner(() => _c.cuentaId = v),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text('¿A quién se le envía?', style: AppTypography.heading3),
          const SizedBox(height: AppSpacing.xs),
          if (_contactos case final leidos? when !leidos.sePudo)
            Text(
              'Contactos: ${leidos.noSePudo}',
              style: AppTypography.caption.copyWith(color: colors.warning),
            ),
          for (final c in contactos)
            RisegCheckbox(
              label: '${c.nombre} · ${c.correo!.trim()}',
              value: _c.tieneCorreo(c.correo!),
              onChanged: (v) => _poner(() => _c.ponerCorreo(c.correo!, puesto: v)),
            ),
          for (final correo in otros)
            RisegCheckbox(
              label: correo,
              value: true,
              onChanged: (_) => _poner(() => _c.ponerCorreo(correo, puesto: false)),
            ),
          const SizedBox(height: AppSpacing.xs),
          RisegTextField(
            key: clavesDeCobro.otroCorreo,
            label: 'Agregar otro correo',
            controller: _otroCorreo,
            errorText: _errorDelCorreo ?? faltas['emails'],
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => setState(() => _errorDelCorreo = null),
            onSubmitted: (_) => _agregarCorreo(),
            suffixAction: IconButton(
              key: clavesDeCobro.agregarCorreo,
              tooltip: 'Agregar este correo',
              icon: const Icon(Icons.add),
              onPressed: _agregarCorreo,
            ),
          ),
        ],
      ),
    );
  }

  Widget _descuento(Map<String, String> faltas) {
    final elegidos = _c.descuentos;

    bool tiene(TipoDeDescuento t) => elegidos?.contains(t) ?? false;

    return RisegTarjeta(
      titulo: 'Si falta personal, ¿qué se descuenta?',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (clave, titulo, nota, marcada, tipo) in [
            (
              clavesDeCobro.nada,
              'Nada',
              'No se pactó descuento.',
              elegidos != null && elegidos.isEmpty,
              null,
            ),
            (
              clavesDeCobro.porDia,
              'Por día completo',
              'Precio por persona entre 30.',
              tiene(TipoDeDescuento.porDia),
              TipoDeDescuento.porDia,
            ),
            (
              clavesDeCobro.porHora,
              'Por hora',
              'Precio por persona entre 720, después de la tolerancia.',
              tiene(TipoDeDescuento.porHora),
              TipoDeDescuento.porHora,
            ),
            (
              clavesDeCobro.montoFijo,
              'Un monto fijo',
              'Tú pones cuánto por día o por hora.',
              tiene(TipoDeDescuento.montoFijo),
              TipoDeDescuento.montoFijo,
            ),
          ])
            RisegOpcion(
              key: clave,
              titulo: titulo,
              subtitulo: nota,
              marcada: marcada,
              alPulsar: () => _poner(() => _c.pulsarDescuento(tipo)),
            ),
          if (tiene(TipoDeDescuento.porDia) != tiene(TipoDeDescuento.porHora))
            Text(
              'Por día y por hora se pueden elegir los dos.',
              style: AppTypography.caption.copyWith(color: context.colors.textMuted),
            ),
          if (tiene(TipoDeDescuento.montoFijo)) ...[
            const SizedBox(height: AppSpacing.xs),
            _enPareja(
              _monto(
                clavesDeCobro.montoPorDia,
                'Por cada día, en pesos',
                _porDia,
                (n) => _c.porDiaMenores = n,
              ),
              _monto(
                clavesDeCobro.montoPorHora,
                'Por cada hora, en pesos',
                _porHora,
                (n) => _c.porHoraMenores = n,
              ),
            ),
          ],
          if (_c.pideTolerancia) ...[
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: 240,
              child: RisegTextField(
                key: clavesDeCobro.tolerancia,
                label: 'Tolerancia por cada falta, en minutos',
                controller: _tolerancia,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                onChanged: (t) => _poner(() => _c.toleranciaMinutos = int.tryParse(t)),
              ),
            ),
          ],
          _error(faltas['discounts']),
        ],
      ),
    );
  }

  Widget _enPareja(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: AppSpacing.sm),
      Expanded(child: b),
    ],
  );

  Widget _monto(
    Key clave,
    String etiqueta,
    TextEditingController controlador,
    void Function(int?) alCambiar,
  ) => RisegTextField(
    key: clave,
    label: etiqueta,
    controller: controlador,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
    onChanged: (t) => _poner(() => alCambiar(menoresDeTexto(t))),
  );

  Widget _selectorDePortal(Map<String, String> faltas) {
    final portales = _portales;

    return RisegSelect<String?>(
      key: clavesDeCobro.portal,
      label: 'Portal del cliente (opcional)',
      value: _c.portalId,
      errorText: faltas['clientPortalId'],
      helperText: portales == null || portales.sePudo ? null : portales.noSePudo,
      items: _conElElegido(
        [
          const RisegSelectItem(value: null, label: 'Ninguno'),
          for (final p in portales?.filas ?? const <PortalDeCliente>[])
            if (p.estaActivo) RisegSelectItem(value: p.id, label: p.nombre),
        ],
        _c.portalId,
        widget.partiendoDe?.portal?.nombre,
      ),
      onChanged: (v) => _poner(() => _c.portalId = v),
    );
  }

  // --- Paso 2 --------------------------------------------------------------

  Widget _revision(PeriodosDeCobro vista) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.accentSoftBg,
            borderRadius: AppRadius.mdRadius,
          ),
          child: Text.rich(
            key: const Key('cobro-en-una-frase'),
            TextSpan(
              children: [
                TextSpan(
                  text: '${periodoCorto(_c.diaDeInicio!)}. ',
                  style: AppTypography.bodyStrong,
                ),
                TextSpan(
                  text: [
                    for (final e in vista.etapas)
                      '${e.etiqueta}: ${enMinuscula(e.titular)} ${enMinuscula(e.detalle)}',
                  ].join(' · '),
                ),
              ],
            ),
            style: AppTypography.body.copyWith(color: colors.accentText),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TablaDePeriodos(vista: vista),
        const SizedBox(height: AppSpacing.md),
        const NotaDeQueNoSeMueven(),
      ],
    );
  }
}

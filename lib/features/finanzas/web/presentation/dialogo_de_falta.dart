import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'cuenta_de_la_falta.dart';
import 'piezas_de_documento.dart';

/// **«Capturar una falta»** (f2-4). Enseña cuánto se descuenta antes de guardar.
///
/// [alGuardar] recibe el documento como quedó **cada vez**: con «Guardar y capturar otra» el
/// cuadro sigue abierto y la siguiente se manda con la versión nueva.
Future<void> mostrarCapturarFalta(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required DocumentoPorEmitir documento,
  required GuardiaDeSalida guardia,
  required ValueChanged<DocumentoPorEmitir> alGuardar,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _CapturarFalta(
    repositorio: repositorio,
    empresaId: empresaId,
    documento: documento,
    guardia: guardia,
    alGuardar: alGuardar,
  ),
);

class _CapturarFalta extends StatefulWidget {
  const _CapturarFalta({
    required this.repositorio,
    required this.empresaId,
    required this.documento,
    required this.guardia,
    required this.alGuardar,
  });

  final DocumentosRepositorioHttp repositorio;
  final String empresaId;
  final DocumentoPorEmitir documento;
  final GuardiaDeSalida guardia;
  final ValueChanged<DocumentoPorEmitir> alGuardar;

  @override
  State<_CapturarFalta> createState() => _CapturarFaltaState();
}

/// Qué quedó sin cubrir. **El servicio se cobra por día** (regla del dueño, 15-dic-2026): si el día
/// no se cubrió, se descuenta lo que cuesta ese día, no lo que gana quien faltó.
enum _Alcance { dia, parte, horas }

class _CapturarFaltaState extends State<_CapturarFalta>
    with DeclaraSuTrabajoSinGuardar<_CapturarFalta> {
  late DocumentoPorEmitir _documento = widget.documento;

  /// Las de personal, una vez cada una: una línea que cambió de precio trae dos renglones.
  late final Map<String, String> _lineas = {
    for (final l in widget.documento.lineas)
      if (l.tipo.esPersonal)
        l.lineaId: widget.documento.servicios.length == 1
            ? l.nombre
            : '${l.nombre} · ${_servicio(l.servicioId)}',
  };

  late String? _linea = _lineas.length == 1 ? _lineas.keys.single : null;
  DiaDeNegocio? _dia;

  /// Nulo mientras no se elige.
  _Alcance? _alcance;

  /// Cuántos se cobran de esa línea ese día: es lo que cuesta un día **sin cubrir**.
  int get _elementos {
    final dia = _dia?.enTexto;
    final suyas = _documento.lineas.where((l) => l.lineaId == _linea);
    final delDia = suyas.where(
      (l) =>
          dia == null ||
          (l.inicio.enTexto.compareTo(dia) <= 0 && dia.compareTo(l.fin.enTexto) <= 0),
    );

    return (delDia.firstOrNull ?? suyas.firstOrNull)?.elementos ?? 1;
  }

  /// Con uno solo no hay nada que contar, ni manera de cubrir una parte.
  int? get _cuantas =>
      _alcance == _Alcance.dia
          ? _elementos
          : _elementos == 1
          ? 1
          : int.tryParse(_personas.text);

  bool get _sinHoras =>
      _alcance == _Alcance.horas && _horas.text.isEmpty && _minutos.text.isEmpty;

  final _personas = TextEditingController();
  final _horas = TextEditingController();
  final _minutos = TextEditingController();
  final _observacion = TextEditingController();

  FaltaDelDocumento? _cuenta;
  String? _noSePuede;
  Timer? _espera;
  int _pedido = 0;

  bool _guardando = false;
  bool _mostrarFaltas = false;
  String? _rechazo;

  String _servicio(String id) =>
      widget.documento.servicios.where((s) => s.id == id).firstOrNull?.nombre ?? '';

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'la falta que estabas capturando';

  @override
  bool get hayCambiosSinGuardar =>
      _dia != null ||
      _alcance != null ||
      _personas.text.isNotEmpty ||
      _horas.text.isNotEmpty ||
      _minutos.text.isNotEmpty ||
      _observacion.text.isNotEmpty;

  @override
  void dispose() {
    _espera?.cancel();
    _personas.dispose();
    _horas.dispose();
    _minutos.dispose();
    _observacion.dispose();
    super.dispose();
  }

  FaltaEnviada? get _falta {
    final personas = _cuantas;

    if (_linea == null || _dia == null || _alcance == null || personas == null) return null;

    if (_sinHoras) return null;

    final porHoras = _alcance == _Alcance.horas;

    return FaltaEnviada(
      lineaId: _linea!,
      dia: _dia!,
      personas: personas,
      horas: porHoras ? int.tryParse(_horas.text) ?? 0 : null,
      minutos: porHoras ? int.tryParse(_minutos.text) ?? 0 : null,
      observacion: _observacion.text.trim().isEmpty ? null : _observacion.text.trim(),
    );
  }

  Map<String, String> get _faltas => _mostrarFaltas
      ? {
          if (_linea == null) 'linea': 'Elige la línea.',
          if (_dia == null) 'dia': 'Falta el día.',
          if (_alcance == null) 'cuanto': 'Elige qué quedó sin cubrir.',
          if (_cuantas == null) 'personas': 'Escribe cuántas.',
          if (_sinHoras) 'horas': 'Escribe cuánto tiempo faltó.',
        }
      : const {};

  /// Vuelve a pedir la cuenta cuando algo cambió, sin preguntar a cada tecla.
  void _cambio([VoidCallback? cambio]) {
    _espera?.cancel();
    final pedido = ++_pedido;

    setState(() {
      cambio?.call();
      if (_elementos == 1 && _alcance == _Alcance.parte) _alcance = null;
      _cuenta = null;
      _noSePuede = null;
      _rechazo = null;
    });

    final falta = _falta;
    if (falta == null) return;

    _espera = Timer(const Duration(milliseconds: 300), () async {
      final leida = await widget.repositorio.cuantoDescuenta(
        empresaId: widget.empresaId,
        documentoId: _documento.id,
        falta: falta,
      );

      if (!mounted || pedido != _pedido) return;

      setState(
        () => leida.when(
          ok: (f) => _cuenta = f,
          failure: (f) => _noSePuede = MensajesHumanos.deMutacion(f),
        ),
      );
    });
  }

  Future<void> _guardar({required bool otra}) async {
    setState(() {
      _mostrarFaltas = true;
      _rechazo = null;
    });

    final falta = _falta;
    if (falta == null) return;

    setState(() => _guardando = true);

    final hecho = await widget.repositorio.capturarFalta(widget.empresaId, _documento, falta);

    if (!mounted) return;

    hecho.when(
      ok: (documento) {
        widget.alGuardar(documento);

        if (!otra) {
          Navigator.of(context).pop();
          return;
        }

        _espera?.cancel();
        _pedido++;
        setState(() {
          _documento = documento;
          _guardando = false;
          _mostrarFaltas = false;
          _dia = null;
          _alcance = null;
          _cuenta = null;
          _noSePuede = null;
          _personas.clear();
          _horas.clear();
          _minutos.clear();
          _observacion.clear();
        });
        RisegFeedback.showSuccess(context, 'Falta guardada. Captura la siguiente.');
      },
      failure: (f) => setState(() {
        _guardando = false;
        _rechazo = MensajesHumanos.deMutacion(f);
      }),
    );
  }

  Future<void> _cancelar() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final faltas = _faltas;
    final d = _documento;

    return CuadroDeDocumento(
      titulo: 'Capturar una falta',
      subtitulo: '${d.folio} · ${d.nombresDeServicios} · '
          'del ${periodoEnPantalla(d.inicio, d.fin)}',
      aviso: _rechazo,
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          EnFila([
            RisegSelect<String?>(
              key: const Key('falta-linea'),
              label: 'Línea',
              value: _linea,
              hint: 'Elige',
              errorText: faltas['linea'],
              items: [
                for (final MapEntry(:key, :value) in _lineas.entries)
                  RisegSelectItem(value: key, label: value),
              ],
              onChanged: (v) => _cambio(() => _linea = v),
            ),
            RisegDateField(
              key: const Key('falta-dia'),
              label: 'Qué día',
              value: _dia?.comoFechaLocal,
              errorText: faltas['dia'],
              firstDate: d.inicio.comoFechaLocal,
              lastDate: d.fin.comoFechaLocal,
              onChanged: (v) => _cambio(() => _dia = DiaDeNegocio.deFechaLocal(v)),
            ),
          ]),
          EnFila([
            RisegOpcion(
              key: const Key('falta-completo'),
              titulo: 'No se cubrió el día',
              subtitulo: 'Se descuenta lo que cuesta el día.',
              marcada: _alcance == _Alcance.dia,
              alPulsar: () => _cambio(() => _alcance = _Alcance.dia),
            ),
            if (_elementos > 1)
              RisegOpcion(
                key: const Key('falta-parte'),
                titulo: 'Se cubrió una parte',
                subtitulo: 'Faltaron algunos de los $_elementos.',
                marcada: _alcance == _Alcance.parte,
                alPulsar: () => _cambio(() => _alcance = _Alcance.parte),
              ),
            RisegOpcion(
              key: const Key('falta-horas'),
              titulo: 'Faltaron horas',
              subtitulo: 'Llegó tarde o se fue antes.',
              marcada: _alcance == _Alcance.horas,
              alPulsar: () => _cambio(() => _alcance = _Alcance.horas),
            ),
          ]),
          if (faltas['cuanto'] case final f?)
            Text(f, style: AppTypography.caption.copyWith(color: colors.error)),
          if (_alcance == _Alcance.parte || _alcance == _Alcance.horas)
            EnFila([
              if (_elementos > 1)
                _numero('Cuántas personas faltaron', _personas, 3, faltas['personas']),
              if (_alcance == _Alcance.horas) ...[
                _numero('Horas', _horas, 2, faltas['horas']),
                _numero('Minutos', _minutos, 2, null),
              ],
            ]),
          RisegTextField(
            key: const Key('falta-observacion'),
            label: 'Observación (opcional)',
            controller: _observacion,
            helperText: 'Se ve en el documento, junto a la falta. No cambia el descuento.',
            inputFormatters: [LengthLimitingTextInputFormatter(500)],
            onChanged: (_) => setState(() {}),
          ),
          _loQueSeDescuenta(),
          Text(
            'La regla es la que pactaste en este servicio. La tolerancia se aplica a cada '
            'falta, no a la suma.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
      botones: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: _guardando ? null : _cancelar,
        ),
        RisegButton(
          key: const Key('falta-guardar-y-otra'),
          label: 'Guardar y capturar otra',
          variant: RisegButtonVariant.secondary,
          onPressed: _guardando ? null : () => _guardar(otra: true),
        ),
        RisegButton(
          key: const Key('falta-guardar'),
          label: 'Guardar',
          loading: _guardando,
          onPressed: () => _guardar(otra: false),
        ),
      ],
    );
  }

  Widget _numero(String etiqueta, TextEditingController c, int cifras, String? error) =>
      RisegTextField(
        key: Key('falta-$etiqueta'),
        label: etiqueta,
        controller: c,
        errorText: error,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(cifras),
        ],
        onChanged: (_) => _cambio(),
      );

  Widget _loQueSeDescuenta() {
    final colors = context.colors;
    final cuenta = _cuenta;

    return RecuadroAzul(
      hijo: Column(
        key: const Key('falta-cuenta'),
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.xxs,
        children: [
          if (_noSePuede case final n?)
            Text(n, style: AppTypography.body.copyWith(color: colors.error))
          else if (cuenta == null)
            Text(
              _falta == null ? 'Aquí verás cuánto se descuenta.' : 'Calculando…',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            )
          else ...[
            Text(
              cuenta.descuentoMenores == 0
                  ? 'No se descuenta nada'
                  : 'Se descuentan ${importeEnPantalla(cuenta.descuentoMenores, cuenta.moneda)}',
              style: AppTypography.heading3,
            ),
            for (final frase in cuentaDeLaFalta(cuenta))
              Text(frase, style: AppTypography.body),
          ],
        ],
      ),
    );
  }
}

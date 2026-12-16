import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

/// **«Cambiar el ajuste»**: una cantidad que se quita o se agrega antes del IVA, con su motivo.
/// Devuelve el documento como quedó, o nulo si se canceló.
Future<DocumentoPorEmitir?> mostrarAjuste(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required DocumentoPorEmitir documento,
  required GuardiaDeSalida guardia,
}) => showDialog<DocumentoPorEmitir>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _Ajuste(
    repositorio: repositorio,
    empresaId: empresaId,
    documento: documento,
    guardia: guardia,
  ),
);

class _Ajuste extends StatefulWidget {
  const _Ajuste({
    required this.repositorio,
    required this.empresaId,
    required this.documento,
    required this.guardia,
  });

  final DocumentosRepositorioHttp repositorio;
  final String empresaId;
  final DocumentoPorEmitir documento;
  final GuardiaDeSalida guardia;

  @override
  State<_Ajuste> createState() => _AjusteState();
}

class _AjusteState extends State<_Ajuste> with DeclaraSuTrabajoSinGuardar<_Ajuste> {
  int get _anterior => widget.documento.cuenta.ajusteMenores;

  /// Nulo mientras no se elige.
  late bool? _resta = _anterior == 0 ? null : _anterior < 0;

  late final String _importeAlAbrir = _anterior == 0 ? '' : textoDeMenores(_anterior.abs());
  late final _importe = TextEditingController(text: _importeAlAbrir);
  final _motivo = TextEditingController();

  bool _guardando = false;
  bool _mostrarFaltas = false;
  String? _rechazo;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'el ajuste que estabas capturando';

  @override
  bool get hayCambiosSinGuardar =>
      _importe.text != _importeAlAbrir || _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _importe.dispose();
    _motivo.dispose();
    super.dispose();
  }

  Map<String, String> _faltas({required bool quitar}) => {
    if (!quitar) ...{
      if (_resta == null) 'tipo': 'Elige si se quita o se agrega.',
      if ((menoresDeTexto(_importe.text) ?? 0) == 0) 'importe': 'Escribe cuánto, en pesos.',
    },
    if (_motivo.text.trim().isEmpty) 'motivo': 'Escribe por qué.',
  };

  bool _quitando = false;

  Future<void> _guardar({required bool quitar}) async {
    setState(() {
      _quitando = quitar;
      _mostrarFaltas = true;
      _rechazo = null;
    });

    if (_faltas(quitar: quitar).isNotEmpty) return;

    setState(() => _guardando = true);

    final importe = quitar ? 0 : menoresDeTexto(_importe.text)!;
    final hecho = await widget.repositorio.ajustar(
      widget.empresaId,
      widget.documento,
      importeMenores: _resta == true ? -importe : importe,
      motivo: _motivo.text.trim(),
    );

    if (!mounted) return;

    hecho.when(
      ok: (d) => Navigator.of(context).pop(d),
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
    final faltas = _mostrarFaltas ? _faltas(quitar: _quitando) : const <String, String>{};

    return CuadroDeDocumento(
      ancho: 640,
      titulo: _anterior == 0 ? 'Agregar un ajuste' : 'Cambiar el ajuste',
      subtitulo: '${widget.documento.folio} · ${widget.documento.nombresDeServicios}',
      aviso: _rechazo,
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          EnFila([
            RisegOpcion(
              key: const Key('ajuste-quita'),
              titulo: 'Se quita',
              subtitulo: 'El documento baja.',
              marcada: _resta == true,
              alPulsar: () => setState(() => _resta = true),
            ),
            RisegOpcion(
              key: const Key('ajuste-agrega'),
              titulo: 'Se agrega',
              subtitulo: 'El documento sube.',
              marcada: _resta == false,
              alPulsar: () => setState(() => _resta = false),
            ),
          ]),
          if (faltas['tipo'] case final f?)
            Text(f, style: AppTypography.caption.copyWith(color: colors.error)),
          RisegTextField(
            key: const Key('ajuste-importe'),
            label: 'Cuánto, en pesos y sin IVA',
            controller: _importe,
            errorText: faltas['importe'],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => setState(() {}),
          ),
          RisegTextField(
            key: const Key('ajuste-motivo'),
            label: '¿Por qué?',
            controller: _motivo,
            errorText: faltas['motivo'],
            helperText: 'Se ve en el documento, junto al ajuste.',
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      botones: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: _guardando ? null : _cancelar,
        ),
        if (_anterior != 0)
          RisegButton(
            key: const Key('ajuste-quitar'),
            label: 'Quitar el ajuste',
            variant: RisegButtonVariant.secondary,
            onPressed: _guardando ? null : () => _guardar(quitar: true),
          ),
        RisegButton(
          key: const Key('ajuste-guardar'),
          label: 'Guardar',
          loading: _guardando,
          onPressed: () => _guardar(quitar: false),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

/// **«Cambiar una fecha de este documento»** (f2-5). Devuelve el documento como quedó, o nulo.
///
/// Las que dependían de ella **no se mueven solas**: se ofrecen con su fecha nueva, marcadas,
/// y cada una se puede dejar como estaba.
Future<DocumentoPorEmitir?> mostrarCambiarFecha(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required DocumentoPorEmitir documento,
  required GuardiaDeSalida guardia,
}) => showDialog<DocumentoPorEmitir>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _CambiarFecha(
    repositorio: repositorio,
    empresaId: empresaId,
    documento: documento,
    guardia: guardia,
  ),
);

class _CambiarFecha extends StatefulWidget {
  const _CambiarFecha({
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
  State<_CambiarFecha> createState() => _CambiarFechaState();
}

class _CambiarFechaState extends State<_CambiarFecha>
    with DeclaraSuTrabajoSinGuardar<_CambiarFecha> {
  int? _lugar;
  DiaDeNegocio? _nueva;
  final _motivo = TextEditingController();

  /// Nulo mientras se leen: sin ellas no se puede cambiar, porque no se ofrecieron.
  List<FechaQueDepende>? _dependen = const [];
  final _seQuedan = <int>{};
  int _lectura = 0;

  bool _guardando = false;
  bool _mostrarFaltas = false;
  String? _rechazo;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'la fecha que estabas cambiando';

  @override
  bool get hayCambiosSinGuardar => _nueva != null || _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  FechaDelDocumento? get _elegida =>
      widget.documento.fechas.where((f) => f.lugar == _lugar).firstOrNull;

  Future<void> _cambio(VoidCallback cambio) async {
    final lectura = ++_lectura;

    setState(() {
      cambio();
      _rechazo = null;
      _seQuedan.clear();
      _dependen = const [];
    });

    final (lugar, nueva) = (_lugar, _nueva);

    if (lugar == null || nueva == null || nueva == _elegida?.fecha) return;

    setState(() => _dependen = null);

    final leidas = await widget.repositorio.fechasQueDependen(
      empresaId: widget.empresaId,
      documentoId: widget.documento.id,
      lugar: lugar,
      fecha: nueva,
    );

    if (!mounted || lectura != _lectura) return;

    setState(
      () => leidas.when(
        ok: (f) => _dependen = [
          for (final x in f)
            if (x.nueva != null) x,
        ],
        failure: (f) => _rechazo = MensajesHumanos.deMutacion(f),
      ),
    );
  }

  Map<String, String> get _faltas => _mostrarFaltas
      ? {
          if (_lugar == null) 'cual': 'Elige qué fecha cambia.',
          if (_nueva == null)
            'nueva': 'Falta la fecha nueva.'
          else if (_nueva == _elegida?.fecha)
            'nueva': 'Ya es esa fecha.',
          if (_motivo.text.trim().isEmpty) 'motivo': 'Escribe por qué cambia.',
        }
      : const {};

  Future<void> _guardar() async {
    setState(() {
      _mostrarFaltas = true;
      _rechazo = null;
    });

    final dependen = _dependen;
    if (_faltas.isNotEmpty || dependen == null) return;

    setState(() => _guardando = true);

    final hecho = await widget.repositorio.cambiarFecha(
      widget.empresaId,
      widget.documento,
      lugar: _lugar!,
      fecha: _nueva!,
      conEllas: [
        for (final f in dependen)
          if (!_seQuedan.contains(f.lugar)) f,
      ],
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
    final d = widget.documento;
    final faltas = _faltas;
    final dependen = _dependen;

    return CuadroDeDocumento(
      titulo: 'Cambiar una fecha de este documento',
      subtitulo: '${d.folio} · ${d.nombresDeServicios}',
      aviso: _rechazo,
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          EnFila([
            RisegSelect<int?>(
              key: const Key('fecha-cual'),
              label: 'Qué fecha',
              value: _lugar,
              hint: 'Elige',
              errorText: faltas['cual'],
              helperText: switch (_elegida) {
                final e? => 'Hoy dice: ${_dia(e.fecha)}',
                null => null,
              },
              items: [
                for (final f in d.fechas) RisegSelectItem(value: f.lugar, label: f.etiqueta),
              ],
              onChanged: (v) => _cambio(() => _lugar = v),
            ),
            RisegDateField(
              key: const Key('fecha-nueva'),
              label: 'Nueva fecha',
              value: _nueva?.comoFechaLocal,
              errorText: faltas['nueva'],
              helperText: switch (_nueva) {
                final n? => fechaConDiaDeLaSemana(n).split(' ').first,
                null => null,
              },
              onChanged: (v) => _cambio(() => _nueva = DiaDeNegocio.deFechaLocal(v)),
            ),
          ]),
          if (dependen == null && _rechazo == null)
            Text(
              'Revisando qué otras fechas dependen de ésta…',
              style: AppTypography.caption.copyWith(color: context.colors.textMuted),
            )
          else if (dependen != null && dependen.isNotEmpty)
            _lasQueDependen(dependen),
          RisegTextField(
            key: const Key('fecha-motivo'),
            label: '¿Por qué cambia?',
            controller: _motivo,
            errorText: faltas['motivo'],
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => setState(() {}),
          ),
          const CajaDeAviso(
            tono: TonoDeAviso.info,
            mensaje: 'Sólo cambia este documento. El siguiente mes sigue con la regla del '
                'servicio.',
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
          key: const Key('fecha-guardar'),
          label: 'Cambiar la fecha',
          loading: _guardando,
          onPressed: dependen == null ? null : _guardar,
        ),
      ],
    );
  }

  static String _dia(DiaDeNegocio? d) => d == null ? 'sin fecha' : fechaDeNegocioCorta(d);

  Widget _lasQueDependen(List<FechaQueDepende> dependen) => RisegTarjeta(
    titulo: 'Estas dependen de «${_elegida!.etiqueta}»',
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in dependen)
          RisegCheckbox(
            key: Key('fecha-depende-${f.lugar}'),
            label: '${f.etiqueta}: del ${_dia(f.actual)} al ${_dia(f.nueva)}',
            value: !_seQuedan.contains(f.lugar),
            onChanged: (v) => setState(
              () => v ? _seQuedan.remove(f.lugar) : _seQuedan.add(f.lugar),
            ),
          ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          'Quita la marca si alguna se queda como estaba.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    ),
  );
}

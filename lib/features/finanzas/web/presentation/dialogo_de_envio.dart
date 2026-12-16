import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

/// **«Registrar el envío»** (f3-4): cuándo y a quién se mandó. Seventra no manda el correo.
Future<DocumentoPorEmitir?> mostrarEnvio(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required DocumentoPorEmitir documento,
  required GuardiaDeSalida guardia,
}) => showDialog<DocumentoPorEmitir>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _Envio(
    repositorio: repositorio,
    empresaId: empresaId,
    documento: documento,
    guardia: guardia,
  ),
);

class _Envio extends StatefulWidget {
  const _Envio({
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
  State<_Envio> createState() => _EnvioState();
}

class _EnvioState extends State<_Envio> with DeclaraSuTrabajoSinGuardar<_Envio> {
  static final _correo = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  late final List<String> _correos = [...widget.documento.correos];
  final _otro = TextEditingController();
  final _notas = TextEditingController();
  DiaDeNegocio? _fecha;

  bool _guardando = false;
  bool _mostrarFaltas = false;
  String? _correoMalo;
  String? _rechazo;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'el envío que estabas anotando';

  @override
  bool get hayCambiosSinGuardar =>
      _fecha != null ||
      _otro.text.trim().isNotEmpty ||
      _notas.text.trim().isNotEmpty ||
      _correos.join('|') != widget.documento.correos.join('|');

  @override
  void dispose() {
    _otro.dispose();
    _notas.dispose();
    super.dispose();
  }

  /// Falso si lo escrito no es un correo. Vacío está bien: no hay nada que agregar.
  bool _agregar() {
    final escrito = _otro.text.trim();
    final sirve = escrito.isEmpty || _correo.hasMatch(escrito);

    setState(() {
      _correoMalo = sirve ? null : 'Ese correo no está completo.';

      if (!sirve || escrito.isEmpty) return;
      if (!_correos.any((c) => c.toLowerCase() == escrito.toLowerCase())) _correos.add(escrito);
      _otro.clear();
    });

    return sirve;
  }

  Future<void> _guardar() async {
    setState(() {
      _mostrarFaltas = true;
      _rechazo = null;
    });

    // LO QUE QUEDÓ ESCRITO SIN «AGREGAR» también cuenta: perderlo en silencio sería peor.
    if (!_agregar() || _fecha == null) return;

    setState(() => _guardando = true);

    final hecho = await widget.repositorio.enviar(
      widget.empresaId,
      widget.documento,
      fecha: _fecha!,
      observaciones: _notas.text.trim().isEmpty ? null : _notas.text.trim(),
      correos: _correos,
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
    final emitido = widget.documento.emision!.fecha;

    return CuadroDeDocumento(
      titulo: 'Registrar el envío',
      subtitulo: subtituloDe(widget.documento),
      aviso: _rechazo,
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 300,
              child: RisegDateField(
                key: const Key('envio-fecha'),
                label: 'Fecha en que se envió',
                value: _fecha?.comoFechaLocal,
                errorText: _mostrarFaltas && _fecha == null
                    ? 'Falta la fecha en que se envió.'
                    : null,
                helperText: 'Se emitió el ${fechaDeNegocioCorta(emitido)}.',
                firstDate: emitido.comoFechaLocal,
                lastDate: DiaDeNegocio.hoy().comoFechaLocal,
                onChanged: (v) => setState(() => _fecha = DiaDeNegocio.deFechaLocal(v)),
              ),
            ),
          ),
          RisegTarjeta(
            titulo: '¿A quién se envió?',
            nota: 'Son los correos de «Cómo se cobra». Quita o agrega los que de verdad usaste.',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                if (_correos.isEmpty)
                  Text(
                    'Ninguno. Está bien si lo entregaste en persona o en un portal.',
                    style: AppTypography.body.copyWith(color: colors.textMuted),
                  )
                else
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final c in _correos)
                        InputChip(
                          key: Key('envio-correo-$c'),
                          label: Text(c),
                          backgroundColor: colors.accentSoftBg,
                          deleteButtonTooltipMessage: 'Quitar $c',
                          onDeleted: () => setState(() => _correos.remove(c)),
                        ),
                    ],
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.md,
                  children: [
                    Expanded(
                      child: RisegTextField(
                        key: const Key('envio-otro'),
                        label: 'Agregar otro correo',
                        controller: _otro,
                        errorText: _correoMalo,
                        keyboardType: TextInputType.emailAddress,
                        onSubmitted: (_) => _agregar(),
                      ),
                    ),
                    AlturaDelCampo(
                      RisegButton(
                        key: const Key('envio-agregar'),
                        label: 'Agregar',
                        variant: RisegButtonVariant.secondary,
                        onPressed: _agregar,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          RisegTextField(
            key: const Key('envio-notas'),
            label: 'Observaciones · opcional',
            controller: _notas,
            inputFormatters: [LengthLimitingTextInputFormatter(1000)],
            onChanged: (_) => setState(() {}),
          ),
          const CajaDeAviso(
            tono: TonoDeAviso.info,
            mensaje: 'Seventra no manda el correo: aquí queda anotado cuándo y a quién lo enviaste.',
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
          key: const Key('envio-guardar'),
          label: 'Registrar el envío',
          loading: _guardando,
          onPressed: _guardar,
        ),
      ],
    );
  }
}

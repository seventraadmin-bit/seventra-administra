// C7-4 · TERMINAR Y PROGRAMAR EL TÉRMINO SON UNA SOLA PUERTA (pantallas aprobadas el
// 15-dic-2026).
//
// Antes vivían en dos sitios —«Cambiar estatus» y «Programar»— y había que saber cuál era
// cuál. Aquí se pregunta qué pasó, y la ruta del servidor la elige la respuesta.

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';

/// Lo decidido: si **ya terminó** o **va a terminar**, su último día y, si ya terminó, por
/// qué.
typedef TerminoDelServicio = ({bool yaTermino, DiaDeNegocio fecha, String? motivo});

/// Abre el cuadro. **Guarda sin cerrarse**: si el servidor lo rechaza, la razón se lee aquí
/// mismo y lo escrito no se pierde. Devuelve `true` si se guardó.
///
/// [tope] es el último día admitido al programar: sin permiso de precios un término sólo se
/// puede adelantar, porque alargarlo dejaría a sus líneas sin cobrar.
Future<bool> mostrarTerminoDelServicio(
  BuildContext context, {
  required String servicio,
  required DiaDeNegocio hoy,
  required DiaDeNegocio? inicio,
  required DiaDeNegocio? tope,
  required GuardiaDeSalida guardia,
  required Future<Failure?> Function(TerminoDelServicio) alGuardar,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DialogoDelTerminoDelServicio(
        servicio: servicio,
        hoy: hoy,
        inicio: inicio,
        tope: tope,
        guardia: guardia,
        alGuardar: alGuardar,
      ),
    ) ??
    false;

class DialogoDelTerminoDelServicio extends StatefulWidget {
  const DialogoDelTerminoDelServicio({
    required this.servicio,
    required this.hoy,
    required this.inicio,
    required this.tope,
    required this.guardia,
    required this.alGuardar,
    super.key,
  });

  /// `SRV-000014 · Acceso principal`.
  final String servicio;

  final DiaDeNegocio hoy;
  final DiaDeNegocio? inicio;
  final DiaDeNegocio? tope;
  final GuardiaDeSalida guardia;
  final Future<Failure?> Function(TerminoDelServicio) alGuardar;

  @override
  State<DialogoDelTerminoDelServicio> createState() =>
      _DialogoDelTerminoDelServicioState();
}

class _DialogoDelTerminoDelServicioState extends State<DialogoDelTerminoDelServicio>
    with DeclaraSuTrabajoSinGuardar<DialogoDelTerminoDelServicio> {
  final _motivo = TextEditingController();

  /// Nada viene elegido: las dos respuestas tienen consecuencias distintas.
  bool? _yaTermino;
  DiaDeNegocio? _fecha;

  String? _errorDeOpcion;
  String? _errorDeFecha;
  String? _errorDeMotivo;
  String? _rechazo;
  bool _guardando = false;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar =>
      _yaTermino != null || _fecha != null || _motivo.text.trim().isNotEmpty;

  @override
  String get queSePierde => 'el término de ${widget.servicio}';

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  /// Con el tope ya pasado no queda ningún día que programar.
  bool get _sePuedeProgramar =>
      widget.tope == null || widget.tope!.diasDesde(widget.hoy) >= 0;

  DiaDeNegocio? get _desde {
    final inicio = widget.inicio;
    if (_yaTermino ?? false) return inicio;
    if (inicio != null && inicio.diasDesde(widget.hoy) > 0) return inicio;

    return widget.hoy;
  }

  DiaDeNegocio? get _hasta => (_yaTermino ?? false) ? widget.hoy : widget.tope;

  void _elegir({required bool yaTermino}) => setState(() {
    _yaTermino = yaTermino;
    _errorDeOpcion = null;
    _errorDeFecha = null;
    _errorDeMotivo = null;
    _rechazo = null;

    // UNA FECHA QUE YA NO CABE SE VACÍA: conservarla guardaría un día imposible.
    final fecha = _fecha;
    if (fecha == null) return;

    final antes = _desde != null && fecha.diasDesde(_desde!) < 0;
    final despues = _hasta != null && fecha.diasDesde(_hasta!) > 0;

    if (antes || despues) _fecha = null;
  });

  Future<void> _guardar() async {
    final yaTermino = _yaTermino;
    final fecha = _fecha;
    final motivo = _motivo.text.trim();

    setState(() {
      _errorDeOpcion = yaTermino == null ? 'Elige una de las dos.' : null;
      _errorDeFecha = yaTermino != null && fecha == null
          ? 'Falta el último día que opera.'
          : null;
      _errorDeMotivo = (yaTermino ?? false) && motivo.isEmpty
          ? 'Falta el motivo. Queda en la bitácora del servicio.'
          : null;
      _rechazo = null;
    });

    if (yaTermino == null || fecha == null || _errorDeMotivo != null) return;

    setState(() => _guardando = true);

    final fallo = await widget.alGuardar((
      yaTermino: yaTermino,
      fecha: fecha,
      motivo: yaTermino ? motivo : null,
    ));

    if (!mounted) return;

    if (fallo == null) {
      Navigator.of(context).pop(true);

      return;
    }

    setState(() {
      _guardando = false;
      _rechazo = MensajesHumanos.deMutacion(fallo);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final yaTermino = _yaTermino;

    return AlertDialog(
      backgroundColor: colors.surfaceSunken,
      title: const Text(
        'Terminar o programar su término',
        style: AppTypography.heading2,
      ),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.servicio,
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
              const SizedBox(height: AppSpacing.md),
              RisegOpcion(
                titulo: 'Ya terminó',
                subtitulo: 'Dejó de operar hoy o en una fecha pasada.',
                marcada: yaTermino == true,
                alPulsar: () {
                  if (!_guardando) _elegir(yaTermino: true);
                },
              ),
              if (_sePuedeProgramar)
                RisegOpcion(
                  titulo: 'Va a terminar',
                  subtitulo: 'Sigue operando hasta el día que pongas.',
                  marcada: yaTermino == false,
                  alPulsar: () {
                    if (!_guardando) _elegir(yaTermino: false);
                  },
                ),
              if (_errorDeOpcion case final e?)
                Text(e, style: AppTypography.caption.copyWith(color: colors.error)),
              if (yaTermino != null) ...[
                const SizedBox(height: AppSpacing.sm),
                RisegDateField(
                  key: const Key('termino-del-servicio-fecha'),
                  label: 'Último día que opera',
                  value: _fecha?.comoFechaLocal,
                  errorText: _errorDeFecha,
                  enabled: !_guardando,
                  firstDate: _desde?.comoFechaLocal,
                  lastDate: _hasta?.comoFechaLocal,
                  helperText: !yaTermino && widget.tope != null
                      ? 'No más allá del ${fechaDeNegocioCorta(widget.tope!)}: alargarlo '
                            'cambia lo que se cobra y pide permiso de precios.'
                      : null,
                  helperMaxLines: 3,
                  onChanged: (v) => setState(() {
                    _fecha = DiaDeNegocio.deFechaLocal(v);
                    _errorDeFecha = null;
                    _rechazo = null;
                  }),
                ),
              ],
              if (yaTermino ?? false) ...[
                const SizedBox(height: AppSpacing.sm),
                RisegTextField(
                  key: const Key('termino-del-servicio-motivo'),
                  label: 'Por qué terminó',
                  controller: _motivo,
                  enabled: !_guardando,
                  maxLines: 2,
                  errorText: _errorDeMotivo,
                  helperText: 'Para volver a operarlo después hay que reactivarlo.',
                  onChanged: (_) => setState(() => _errorDeMotivo = null),
                ),
              ],
              if (_rechazo case final r?) ...[
                const SizedBox(height: AppSpacing.md),
                RechazoEnElCuadro(
                  key: const Key('termino-del-servicio-rechazo'),
                  mensaje: r,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: _guardando ? null : () => Navigator.of(context).pop(false),
        ),
        RisegButton(
          label: 'Guardar',
          loading: _guardando,
          onPressed: _guardando ? null : _guardar,
        ),
      ],
    );
  }
}

/// Un rechazo del servidor **con sus renglones**: la primera frase y el nombre de cada línea
/// en negritas, y sus motivos con viñeta. Un mensaje de una sola frase se lee igual de bien.
class RechazoEnElCuadro extends StatelessWidget {
  const RechazoEnElCuadro({required this.mensaje, super.key});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final renglones = [
      for (final r in mensaje.split('\n'))
        if (r.trim().isNotEmpty) r.trim(),
    ];

    bool esVineta(int i) => i < renglones.length && renglones[i].startsWith('•');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.errorBg,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < renglones.length; i++)
            Padding(
              padding: EdgeInsets.only(
                top: i == 0 || esVineta(i) ? 0 : AppSpacing.sm,
                left: esVineta(i) ? AppSpacing.sm : 0,
              ),
              child: Text(
                renglones[i],
                // EL NOMBRE DE LA LÍNEA es el renglón que abre sus viñetas.
                style: (i == 0 || (!esVineta(i) && esVineta(i + 1))
                        ? AppTypography.bodyStrong
                        : AppTypography.body)
                    .copyWith(color: colors.error),
              ),
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/contratos_repositorio_http.dart';
import '../modelos/contrato.dart';

/// **Registrar un convenio modificatorio** sobre un contrato activo.
///
/// ## Qué es un convenio, y por qué no se corrige
///
/// Es **otro papel firmado** que modifica el primero: una prórroga, un cambio de alcance, una
/// adenda. 🚫 **No se modifica ni se borra**, porque un papel firmado es un hecho: lo que se
/// hace es registrar **otro posterior** cuya fecha efectiva lo desplace. Por eso este
/// formulario sólo da de alta.
///
/// ## 🔑 Con «nuevo último día» cambia la vigencia EFECTIVA sin tocar la pactada
///
/// El fin pactado del contrato **se queda como está** —es lo que dice el papel original— y el
/// convenio escribe el fin que de verdad rige. Así quedan los dos hechos legibles por
/// separado, que es justo lo que no se podía con un texto libre.
///
/// ## El tipo es texto con formato, y NO un catálogo
///
/// Decisión del motor, y se respeta en vez de inventar una lista: el producto local no tiene
/// contratos, así que **no hay taxonomía previa que copiar** y cualquier lista cerrada sería
/// inventada por nosotros. El formato lo hace agrupable —minúsculas, dígitos y guion bajo—; el
/// vocabulario lo fija el uso.
///
/// <b>Importa `design_system_web.dart`, NUNCA el barrel completo</b>, que exporta un
/// componente con `dart:io` y rompería la build web.
Future<ConvenioModificatorio?> mostrarDialogoDeConvenio(
  BuildContext context, {
  required ContratosRepositorioHttp repositorio,
  required String empresaId,
  required Contrato contrato,
  required GuardiaDeSalida guardia,
}) => showDialog<ConvenioModificatorio>(
  context: context,
  barrierDismissible: false,
  builder: (_) => DialogoDeConvenio(
    repositorio: repositorio,
    empresaId: empresaId,
    contrato: contrato,
    guardia: guardia,
  ),
);

class DialogoDeConvenio extends StatefulWidget {
  const DialogoDeConvenio({
    required this.repositorio,
    required this.empresaId,
    required this.contrato,
    required this.guardia,
    super.key,
  });

  final ContratosRepositorioHttp repositorio;
  final String empresaId;
  final Contrato contrato;
  final GuardiaDeSalida guardia;

  @override
  State<DialogoDeConvenio> createState() => _DialogoDeConvenioState();
}

class _DialogoDeConvenioState extends State<DialogoDeConvenio>
    with DeclaraSuTrabajoSinGuardar<DialogoDeConvenio> {
  final _tipo = TextEditingController();
  final _titulo = TextEditingController();
  final _resumen = TextEditingController();

  DateTime? _firma;
  DateTime? _efectoDesde;
  DateTime? _nuevoFin;

  bool _guardando = false;
  String? _errorDeTipo;
  String? _errorDeTitulo;
  String? _errorDeFirma;
  String? _errorDeEfecto;
  String? _rechazo;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'el convenio de ${widget.contrato.codigo}';

  /// Contra **lo cargado**, que aquí es un formulario en blanco: cualquier campo escrito es
  /// trabajo que se pierde.
  @override
  bool get hayCambiosSinGuardar =>
      _tipo.text.trim().isNotEmpty ||
      _titulo.text.trim().isNotEmpty ||
      _resumen.text.trim().isNotEmpty ||
      _firma != null ||
      _efectoDesde != null ||
      _nuevoFin != null;

  @override
  void dispose() {
    for (final c in [_tipo, _titulo, _resumen]) {
      c.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AlertDialog(
      title: Text('Registrar convenio de ${widget.contrato.codigo}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RisegTextField(
                key: const Key('convenio-tipo'),
                label: 'Tipo',
                controller: _tipo,
                enabled: !_guardando,
                errorText: _errorDeTipo,
                autofocus: true,
                // ⚠️ SE DICE EL FORMATO Y SE OFRECE EL VOCABULARIO EN USO, sin cerrarlo: el
                // tipo agrupa convenios parecidos, y la lista la fija el uso.
                helperText:
                    'En minúsculas y sin acentos, como «prorroga» o '
                    '«cambio_de_alcance». Agrupa los convenios parecidos.',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.md),

              RisegTextField(
                key: const Key('convenio-titulo'),
                label: 'Título',
                controller: _titulo,
                enabled: !_guardando,
                errorText: _errorDeTitulo,
                helperText: 'Cómo se reconoce este papel.',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.md),

              RisegDateField(
                key: const Key('convenio-firma'),
                label: 'Fecha de firma',
                value: _firma,
                enabled: !_guardando,
                errorText: _errorDeFirma,
                helperText: 'El día en que se firmó.',
                onChanged: (v) => setState(() {
                  _firma = v;
                  _errorDeFirma = null;
                }),
              ),
              const SizedBox(height: AppSpacing.md),

              RisegDateField(
                key: const Key('convenio-efecto'),
                label: 'Surte efecto desde',
                value: _efectoDesde,
                enabled: !_guardando,
                errorText: _errorDeEfecto,
                // SEPARADA DE LA FIRMA A PROPÓSITO: se firma en septiembre lo que empieza a
                // regir en enero, y juntarlas perdería esa distinción.
                helperText: 'Puede ser muy posterior a la firma.',
                onChanged: (v) => setState(() {
                  _efectoDesde = v;
                  _errorDeEfecto = null;
                }),
              ),
              const SizedBox(height: AppSpacing.md),

              RisegDateField(
                key: const Key('convenio-nuevo-fin'),
                label: 'Nuevo último día de vigencia',
                value: _nuevoFin,
                enabled: !_guardando,
                // NO ANTES DE QUE EL CONTRATO EMPIECE: un fin anterior al inicio no es una
                // vigencia, y aquí el selector puede impedirlo en vez de dejar que se
                // capture para rechazarlo después.
                firstDate: widget.contrato.inicio?.comoFechaLocal,
                helperText:
                    'Opcional. Sólo si este convenio mueve hasta cuándo vale el contrato. '
                    'El último día pactado se queda escrito como estaba.',
                onChanged: (v) => setState(() => _nuevoFin = v),
              ),
              const SizedBox(height: AppSpacing.md),

              RisegTextField(
                key: const Key('convenio-resumen'),
                label: 'Resumen',
                controller: _resumen,
                enabled: !_guardando,
                maxLines: 3,
                helperText: 'Opcional. Qué cambia, en una o dos frases.',
                onChanged: (_) => setState(() {}),
              ),

              if (_rechazo case final r?) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  r,
                  style: AppTypography.caption.copyWith(color: colors.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('convenio-guardar'),
          onPressed: _guardando ? null : _guardar,
          child: Text(_guardando ? 'Guardando…' : 'Guardar'),
        ),
      ],
    );
  }

  /// Minúsculas, dígitos y guion bajo, hasta 40, empezando por letra. **Espejo de la regla
  /// del motor**, para poder señalar el campo en vez de recibir un rechazo sin cursor.
  static final _formatoDelTipo = RegExp(r'^[a-z][a-z0-9_]{0,39}$');

  Future<void> _guardar() async {
    final tipo = _tipo.text.trim().toLowerCase();
    final titulo = _titulo.text.trim();

    setState(() {
      _errorDeTipo = tipo.isEmpty
          ? 'Falta el tipo.'
          : _formatoDelTipo.hasMatch(tipo)
          ? null
          : 'Sólo minúsculas, dígitos y guion bajo, empezando por letra.';
      _errorDeTitulo = titulo.isEmpty ? 'Falta el título.' : null;
      // LAS DOS FECHAS SON OBLIGATORIAS, y se dice aquí para señalar el campo: un convenio
      // sin firma no es un convenio, es una intención.
      _errorDeFirma = _firma == null ? 'Falta la fecha de firma.' : null;
      _errorDeEfecto = _efectoDesde == null
          ? 'Falta desde cuándo surte efecto.'
          : null;
      _rechazo = null;
    });

    if (_errorDeTipo != null ||
        _errorDeTitulo != null ||
        _errorDeFirma != null ||
        _errorDeEfecto != null) {
      return;
    }

    setState(() => _guardando = true);

    final resultado = await widget.repositorio.crearConvenio(
      empresaId: widget.empresaId,
      contratoId: widget.contrato.id,
      tipo: tipo,
      titulo: titulo,
      firma: DiaDeNegocio.deFechaLocal(_firma!),
      efectoDesde: DiaDeNegocio.deFechaLocal(_efectoDesde!),
      resumen: _resumen.text.trim().isEmpty ? null : _resumen.text.trim(),
      nuevoFin: _nuevoFin == null
          ? null
          : DiaDeNegocio.deFechaLocal(_nuevoFin!),
    );

    if (!mounted) return;

    final convenio = resultado.when(ok: (c) => c, failure: (_) => null);

    if (convenio == null) {
      setState(() {
        _guardando = false;
        // EL RECHAZO, DENTRO DEL FORMULARIO: lo que la persona escribió no se tira.
        _rechazo = resultado.when(
          ok: (_) => null,
          failure: MensajesHumanos.deMutacion,
        );
      });

      return;
    }

    Navigator.of(context).pop(convenio);
  }
}

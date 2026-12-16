import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

/// **«Corregir el ajuste de un documento ya emitido»** (f3-7). Sólo el administrador, y sólo
/// mueve lo que se esperaba cobrar.
Future<DocumentoPorEmitir?> mostrarAjusteEmitido(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required DocumentoPorEmitir documento,
  required GuardiaDeSalida guardia,
}) => showDialog<DocumentoPorEmitir>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _AjusteEmitido(
    repositorio: repositorio,
    empresaId: empresaId,
    documento: documento,
    guardia: guardia,
  ),
);

/// Con signo: `-341.25` → `-34125`. Vacío o ilegible, nulo.
int? ajusteDeTexto(String texto) {
  final limpio = texto.trim().replaceFirst('−', '-');
  final resta = limpio.startsWith('-');
  final menores = menoresDeTexto(resta ? limpio.substring(1) : limpio);

  return menores == null ? null : (resta ? -menores : menores);
}

class _AjusteEmitido extends StatefulWidget {
  const _AjusteEmitido({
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
  State<_AjusteEmitido> createState() => _AjusteEmitidoState();
}

class _AjusteEmitidoState extends State<_AjusteEmitido>
    with DeclaraSuTrabajoSinGuardar<_AjusteEmitido> {
  DocumentoPorEmitir get _d => widget.documento;

  final _correcto = TextEditingController();
  late final _delAjuste = TextEditingController(text: _d.motivoDelAjuste);
  final _motivo = TextEditingController();

  bool _guardando = false;
  bool _mostrarFaltas = false;
  String? _rechazo;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'la corrección del ajuste';

  @override
  bool get hayCambiosSinGuardar =>
      _correcto.text.isNotEmpty ||
      _delAjuste.text.trim() != (_d.motivoDelAjuste ?? '') ||
      _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _correcto.dispose();
    _delAjuste.dispose();
    _motivo.dispose();
    super.dispose();
  }

  int? get _nuevo => ajusteDeTexto(_correcto.text);

  Map<String, String> get _faltas => _mostrarFaltas
      ? {
          if (_nuevo == null) 'correcto': 'Escribe cuánto debió ser. Cero lo quita.',
          if (_nuevo != 0 && _delAjuste.text.trim().isEmpty)
            'delAjuste': 'Escribe por qué existe el ajuste.',
          if (_motivo.text.trim().isEmpty) 'motivo': 'Escribe por qué se corrige.',
        }
      : const {};

  Future<void> _guardar() async {
    setState(() {
      _mostrarFaltas = true;
      _rechazo = null;
    });

    if (_faltas.isNotEmpty) return;

    setState(() => _guardando = true);

    final hecho = await widget.repositorio.corregirAjuste(
      widget.empresaId,
      _d,
      importeMenores: _nuevo!,
      motivoDelAjuste: _nuevo == 0 ? null : _delAjuste.text.trim(),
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
    final faltas = _faltas;

    return CuadroDeDocumento(
      titulo: 'Corregir el ajuste de un documento ya emitido',
      subtitulo: subtituloDe(_d),
      aviso: _rechazo,
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          CajaDeAviso(
            mensaje:
                'Sólo el administrador de la empresa puede hacerlo. Corrige lo que se esperaba '
                'cobrar; no toca ${_d.cual}, ni el importe emitido, ni lo que se debe.',
          ),
          EnFila([
            RisegTextField(
              label: 'Ajuste de hoy',
              enabled: false,
              hint: importeEnPantalla(_d.cuenta.ajusteMenores, _d.cuenta.moneda),
            ),
            RisegTextField(
              key: const Key('ajuste-correcto'),
              label: 'Ajuste correcto, sin IVA',
              controller: _correcto,
              errorText: faltas['correcto'],
              helperText: 'Con − si se quita. Cero lo elimina.',
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-−]'))],
              onChanged: (_) => setState(() {}),
            ),
          ]),
          RisegTextField(
            key: const Key('ajuste-del-ajuste'),
            label: 'Motivo del ajuste',
            controller: _delAjuste,
            errorText: faltas['delAjuste'],
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => setState(() {}),
          ),
          if (_nuevo case final n?) _comparacion(n),
          RisegTextField(
            key: const Key('ajuste-por-que'),
            label: '¿Por qué se corrige?',
            controller: _motivo,
            errorText: faltas['motivo'],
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
        RisegButton(
          key: const Key('ajuste-corregir'),
          label: 'Corregir el ajuste',
          loading: _guardando,
          onPressed: _guardar,
        ),
      ],
    );
  }

  Widget _comparacion(int nuevo) {
    final moneda = _d.cuenta.moneda;
    final esperado = _d.totalConAjuste(nuevo);

    // LÍNEAS CON DISTINTO IVA: no hay un total que comparar, y sumarlo sería inventarlo.
    if (esperado == null) return const SizedBox.shrink();

    final emitido = _d.emision!.importeMenores;

    return RecuadroAzul(
      key: const Key('ajuste-comparacion'),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Así queda la comparación', style: AppTypography.heading3),
          AntesYDespues(
            'Esperado',
            antes: importeEnPantalla(_d.cuenta.totalMenores, moneda),
            despues: importeEnPantalla(esperado, moneda),
            separados: true,
          ),
          RenglonDeCuenta('Emitido · no cambia', importeEnPantalla(emitido, moneda)),
          RenglonDeCuenta(
            'Diferencia',
            importeEnPantalla(emitido - esperado, moneda),
            color: emitido == esperado ? null : context.colors.warning,
          ),
        ],
      ),
    );
  }
}

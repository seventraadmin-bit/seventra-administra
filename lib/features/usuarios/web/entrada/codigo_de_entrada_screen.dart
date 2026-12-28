import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/auth/auth_api.dart' show RetoDeCodigo;
import '../../../../core/auth/gestor_de_sesion.dart';
import '../../../../core/branding/marca_producto.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/result.dart';
import 'textos_de_entrada.dart';

/// ENTRADA Y SEGURIDAD (imagen 3 aprobada, 28-dic-2026) · «Confirma que eres tú».
///
/// La segunda mitad de la entrada cuando el servidor pide el código: seis casillas,
/// «Recordar este equipo 30 días» y reenviar con cuenta regresiva.
///
/// **UN SOLO CAMPO DE TEXTO DEBAJO DE LAS SEIS CASILLAS**, y no seis campos: así pegar el
/// código del correo funciona de una vez y el navegador ofrece el autocompletado de
/// códigos de un solo uso. Las casillas sólo pintan lo que hay en el campo.
class CodigoDeEntradaScreen extends StatefulWidget {
  const CodigoDeEntradaScreen({
    required this.gestor,
    required this.reto,
    required this.alVolver,
    this.alEntrar,
    super.key,
  });

  final GestorDeSesion gestor;
  final RetoDeCodigo reto;

  /// Vuelve a la entrada; con texto, lo enseña allí (p. ej. «el intento ya no sirve»).
  final void Function([String? aviso]) alVolver;
  final VoidCallback? alEntrar;

  static const int digitos = 6;

  @override
  State<CodigoDeEntradaScreen> createState() => _CodigoDeEntradaScreenState();
}

class _CodigoDeEntradaScreenState extends State<CodigoDeEntradaScreen> {
  final _campo = TextEditingController();
  final _foco = FocusNode();
  Timer? _reloj;

  bool _recordar = true;
  bool _enviando = false;
  String? _error;
  String? _aviso;
  late int _esperaReenvio = widget.reto.reenviarTrasSegundos;

  @override
  void initState() {
    super.initState();
    _campo.addListener(() => setState(() {}));
    _arrancarReloj();
  }

  void _arrancarReloj() {
    _reloj?.cancel();
    if (_esperaReenvio <= 0) return;
    _reloj = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _esperaReenvio--);
      if (_esperaReenvio <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _campo.dispose();
    _foco.dispose();
    super.dispose();
  }

  String get _codigo => _campo.text;

  Future<void> _confirmar() async {
    if (_codigo.length != CodigoDeEntradaScreen.digitos) {
      setState(() => _error = 'Escribe los ${CodigoDeEntradaScreen.digitos} números del correo.');
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
      _aviso = null;
    });

    final r = await widget.gestor.confirmarCodigo(
      challengeId: widget.reto.challengeId,
      codigo: _codigo,
      recordarEquipo: _recordar,
    );
    if (r is Ok) widget.alEntrar?.call();
    if (!mounted) return;

    r.when(
      ok: (_) => setState(() => _enviando = false),
      failure: (fallo) {
        final f = fallaDelCodigo(fallo);
        if (f.salida == SalidaDelCodigo.volverAEntrar) {
          widget.alVolver(f.mensaje);
          return;
        }
        setState(() {
          _enviando = false;
          _error = f.mensaje;
          _campo.clear();
        });
        _foco.requestFocus();
      },
    );
  }

  Future<void> _reenviar() async {
    setState(() {
      _enviando = true;
      _error = null;
      _aviso = null;
    });
    final r = await widget.gestor.reenviarCodigo(challengeId: widget.reto.challengeId);
    if (!mounted) return;

    r.when(
      ok: (v) => setState(() {
        _enviando = false;
        _aviso = 'Te mandamos un código nuevo. El anterior ya no sirve.';
        _esperaReenvio = v.reenviarTrasSegundos;
        _campo.clear();
        _arrancarReloj();
      }),
      failure: (fallo) {
        final f = fallaDelCodigo(fallo);
        if (f.salida == SalidaDelCodigo.volverAEntrar) {
          widget.alVolver(f.mensaje);
          return;
        }
        setState(() {
          _enviando = false;
          _error = f.mensaje;
          if (segundosDeEspera(fallo) case final s?) {
            _esperaReenvio = s;
            _arrancarReloj();
          }
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final m = _esperaReenvio ~/ 60;
    final s = (_esperaReenvio % 60).toString().padLeft(2, '0');

    return Scaffold(
      key: const Key('codigo_pantalla'),
      backgroundColor: const Color(0xFFF2F3F2),
      body: Column(
        children: [
          Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            color: Colors.white,
            child: Row(
              children: [
                const LogotipoProducto(ancho: 130, sobreFondoOscuro: false),
                const Spacer(),
                Text('Paso 2 de 2', style: AppTypography.body.copyWith(color: colors.textMuted)),
              ],
            ),
          ),
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFEDF2FA), Color(0xFFF2F3F2)],
                ),
              ),
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Card(
                      elevation: 4,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xxl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Confirma que eres tú', style: AppTypography.heading2),
                            const SizedBox(height: AppSpacing.sm),
                            Text.rich(
                              TextSpan(
                                children: [
                                  const TextSpan(
                                    text: 'Es la primera vez que entras desde este equipo. '
                                        'Te mandamos un código de 6 números a ',
                                  ),
                                  TextSpan(
                                    text: widget.reto.correoOculto.isEmpty
                                        ? 'tu correo'
                                        : widget.reto.correoOculto,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  const TextSpan(text: '.'),
                                ],
                              ),
                              style: AppTypography.body.copyWith(color: colors.textMuted),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            _Casillas(
                              campo: _campo,
                              foco: _foco,
                              habilitado: !_enviando,
                              alCompletar: _confirmar,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Vence en 10 minutos.',
                              style: AppTypography.caption.copyWith(color: colors.textMuted),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                _error!,
                                key: const Key('codigo_error'),
                                style: AppTypography.body.copyWith(color: colors.error),
                              ),
                            ],
                            if (_aviso != null) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                _aviso!,
                                key: const Key('codigo_aviso'),
                                style: AppTypography.body.copyWith(color: colors.success),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.md),
                            InkWell(
                              key: const Key('codigo_recordar'),
                              onTap: () => setState(() => _recordar = !_recordar),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: _recordar,
                                    onChanged: (v) => setState(() => _recordar = v ?? false),
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  const Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(top: 10),
                                      child: Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text: 'Recordar este equipo 30 días. ',
                                              style: TextStyle(fontWeight: FontWeight.w700),
                                            ),
                                            TextSpan(
                                              text: 'No lo marques en una computadora prestada o pública.',
                                            ),
                                          ],
                                        ),
                                        style: AppTypography.body,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            RisegButton(
                              key: const Key('codigo_confirmar'),
                              label: 'Confirmar y entrar',
                              onPressed: _enviando ? null : _confirmar,
                              loading: _enviando,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '¿No te llegó? Revisa en spam.',
                                    style: AppTypography.body.copyWith(color: colors.textMuted),
                                  ),
                                ),
                                if (_esperaReenvio > 0)
                                  Text(
                                    'Reenviar en $m:$s',
                                    key: const Key('codigo_reenviar_espera'),
                                    style: AppTypography.body.copyWith(color: colors.textMuted),
                                  )
                                else
                                  TextButton(
                                    key: const Key('codigo_reenviar'),
                                    onPressed: _enviando ? null : _reenviar,
                                    child: const Text('Reenviar código'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                key: const Key('codigo_volver'),
                                onPressed: _enviando ? null : () => widget.alVolver(),
                                child: const Text('Entrar con otra cuenta'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Las seis casillas, sobre un campo de texto que recibe lo que se teclea o se pega.
class _Casillas extends StatelessWidget {
  const _Casillas({
    required this.campo,
    required this.foco,
    required this.habilitado,
    required this.alCompletar,
  });

  final TextEditingController campo;
  final FocusNode foco;
  final bool habilitado;
  final VoidCallback alCompletar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texto = campo.text;

    return Stack(
      children: [
        // El campo de verdad: invisible, pero recibe el foco, el teclado y el pegado.
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextField(
              key: const Key('codigo_campo'),
              controller: campo,
              focusNode: foco,
              enabled: habilitado,
              autofocus: true,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              maxLength: CodigoDeEntradaScreen.digitos,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              showCursor: false,
              decoration: const InputDecoration(counterText: '', border: InputBorder.none),
              onChanged: (v) {
                if (v.length == CodigoDeEntradaScreen.digitos) alCompletar();
              },
            ),
          ),
        ),
        IgnorePointer(
          child: Row(
            children: [
              for (var i = 0; i < CodigoDeEntradaScreen.digitos; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Container(
                  width: 52,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: i == texto.length ? colors.accent : const Color(0xFFD5DBE3),
                      width: i == texto.length ? 2 : 1,
                    ),
                  ),
                  child: Text(
                    i < texto.length ? texto[i] : '',
                    style: AppTypography.heading2.copyWith(fontSize: 28),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

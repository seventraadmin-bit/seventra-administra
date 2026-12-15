// E5 · QUITAR EL ACCESO. Dice qué pasa y qué NO pasa antes de confirmar, porque las dos
// dudas de quien lo pulsa son siempre las mismas: si se borra lo que hizo esa persona, y
// si pierde también sus otras empresas.

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../datos/usuarios_repositorio_http.dart';
import '../modelos/miembro_de_empresa.dart';
import 'recuadro_de_aviso.dart';

/// Devuelve `true` si el acceso **ya se quitó**.
Future<bool?> mostrarQuitarAcceso(
  BuildContext context, {
  required UsuariosRepositorioHttp repositorio,
  required String empresaId,
  required String nombreDeLaEmpresa,
  required MiembroDeEmpresa miembro,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoDeQuitarAcceso(
    repositorio: repositorio,
    empresaId: empresaId,
    nombreDeLaEmpresa: nombreDeLaEmpresa,
    miembro: miembro,
  ),
);

class _DialogoDeQuitarAcceso extends StatefulWidget {
  const _DialogoDeQuitarAcceso({
    required this.repositorio,
    required this.empresaId,
    required this.nombreDeLaEmpresa,
    required this.miembro,
  });

  final UsuariosRepositorioHttp repositorio;
  final String empresaId;
  final String nombreDeLaEmpresa;
  final MiembroDeEmpresa miembro;

  @override
  State<_DialogoDeQuitarAcceso> createState() => _DialogoDeQuitarAccesoState();
}

class _DialogoDeQuitarAccesoState extends State<_DialogoDeQuitarAcceso> {
  bool _quitando = false;
  String? _error;

  Future<void> _quitar() async {
    setState(() {
      _quitando = true;
      _error = null;
    });

    final r = await widget.repositorio.quitarAcceso(
      empresaId: widget.empresaId,
      identidadId: widget.miembro.identidadId,
    );

    if (!mounted) return;

    r.when(
      ok: (_) => Navigator.of(context).pop(true),
      failure: (f) => setState(() {
        _quitando = false;
        _error = f.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final miembro = widget.miembro;

    return AlertDialog(
      title: Text('¿Quitarle el acceso a ${miembro.nombreVisible}?'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Punto(
                'Deja de entrar a ${widget.nombreDeLaEmpresa}. Su cuenta y sus otras '
                'empresas siguen igual.',
              ),
              const _Punto(
                'Lo que hizo no se borra: sigue en Auditoría con su nombre.',
              ),
              const _Punto('Se libera 1 acceso de tu plan.'),
              if (miembro.permisos > 0) ...[
                const SizedBox(height: AppSpacing.sm),
                RecuadroDeAviso(
                  tono: RisegStatusTone.warning,
                  destacado: miembro.permisos == 1
                      ? 'Su permiso no se guarda.'
                      : 'Sus ${miembro.permisos} permisos no se guardan.',
                  mensaje:
                      'Si después le vuelves a dar acceso, empieza sin ninguno y hay que '
                      'marcarlos otra vez.',
                ),
              ],
              if (_error case final e?) ...[
                const SizedBox(height: AppSpacing.sm),
                RecuadroDeAviso(tono: RisegStatusTone.error, mensaje: e),
              ],
            ],
          ),
        ),
      ),
      actions: [
        RisegButton(
          label: 'Volver',
          variant: RisegButtonVariant.ghost,
          onPressed: _quitando ? null : () => Navigator.of(context).pop(false),
        ),
        RisegButton(
          key: const Key('quitar-acceso-confirmar'),
          label: 'Quitar acceso',
          variant: RisegButtonVariant.danger,
          loading: _quitando,
          onPressed: _quitar,
        ),
      ],
    );
  }
}

class _Punto extends StatelessWidget {
  const _Punto(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('•  ', style: AppTypography.body),
        Expanded(child: Text(texto, style: AppTypography.body)),
      ],
    ),
  );
}

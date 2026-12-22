/// INICIO 13A — **el buscador de la barra de arriba**: personas, clientes, servicios, eventos,
/// activos, artículos y compras, en una sola caja.
///
/// ## Busca en lo que esa sesión puede ver
///
/// El buscador no sabe de permisos: el portón le da sólo las fuentes de los módulos que esa
/// sesión puede abrir, y cada fuente usa la misma lista que su pantalla. Por eso no hay un
/// resultado que lleve a una puerta cerrada.
///
/// 🚫 **No busca por CURP, RFC ni NSS**: las listas buscan por nombre, folio y lo que cada una
/// enseña, nunca por los datos protegidos.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';

/// Un resultado: qué es, un dato para distinguirlo y a dónde lleva.
typedef ResultadoDeBusqueda = ({String titulo, String detalle, VoidCallback alAbrir});

/// Dónde se busca: «Personal», «Clientes»…
typedef FuenteDeBusqueda = ({
  String nombre,
  IconData icono,
  Future<List<ResultadoDeBusqueda>> Function(String texto) buscar,
});

/// Lo que se ve en la barra: una caja que abre el buscador. También con Ctrl K.
class CajaDeBusqueda extends StatelessWidget {
  const CajaDeBusqueda({required this.fuentes, this.compacta = false, super.key});

  final List<FuenteDeBusqueda> fuentes;

  /// Sin espacio, sólo la lupa.
  final bool compacta;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    void abrir() => unawaited(abrirBuscador(context, fuentes));

    return compacta
          ? IconButton(
              key: const Key('buscador-abrir'),
              tooltip: 'Buscar (Ctrl K)',
              icon: const Icon(Icons.search),
              onPressed: abrir,
            )
          : Material(
              color: colors.surfaceSunken,
              shape: StadiumBorder(side: BorderSide(color: colors.borderSubtle)),
              child: InkWell(
                key: const Key('buscador-abrir'),
                customBorder: const StadiumBorder(),
                onTap: abrir,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380, minWidth: 220),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                    child: Row(
                      spacing: AppSpacing.xs,
                      children: [
                        Icon(Icons.search, size: 20, color: colors.textMuted),
                        Expanded(
                          child: Text(
                            'Buscar personas, clientes, eventos…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body.copyWith(color: colors.textMuted),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            border: Border.all(color: colors.borderSubtle),
                            borderRadius: const BorderRadius.all(Radius.circular(6)),
                          ),
                          child: Text('Ctrl K', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
  }
}

/// Ctrl K (o ⌘ K) desde cualquier parte del marco.
Map<ShortcutActivator, VoidCallback> atajosDelBuscador(VoidCallback abrir) => {
  const SingleActivator(LogicalKeyboardKey.keyK, control: true): abrir,
  const SingleActivator(LogicalKeyboardKey.keyK, meta: true): abrir,
};

Future<void> abrirBuscador(BuildContext context, List<FuenteDeBusqueda> fuentes) async {
  final elegido = await showDialog<ResultadoDeBusqueda>(
    context: context,
    builder: (_) => DialogoDeBusqueda(fuentes: fuentes),
  );
  elegido?.alAbrir();
}

class DialogoDeBusqueda extends StatefulWidget {
  const DialogoDeBusqueda({required this.fuentes, super.key});

  final List<FuenteDeBusqueda> fuentes;

  @override
  State<DialogoDeBusqueda> createState() => _DialogoDeBusquedaState();
}

/// Lo que respondió una fuente: sus resultados, o que no se pudo.
typedef _Respuesta = ({FuenteDeBusqueda fuente, List<ResultadoDeBusqueda>? resultados});

class _DialogoDeBusquedaState extends State<DialogoDeBusqueda> {
  final _texto = TextEditingController();
  Timer? _espera;
  int _busqueda = 0;

  /// Nulo antes de escribir; vacío mientras se busca la primera vez.
  List<_Respuesta>? _respuestas;
  bool _buscando = false;

  static const _maximoPorFuente = 5;

  @override
  void dispose() {
    _espera?.cancel();
    _texto.dispose();
    super.dispose();
  }

  void _alEscribir(String texto) {
    _espera?.cancel();
    // DOS LETRAS COMO MÍNIMO: con una, todas las listas responden con todo.
    if (texto.trim().length < 2) {
      setState(() {
        _respuestas = null;
        _buscando = false;
      });
      return;
    }
    _espera = Timer(const Duration(milliseconds: 300), () => _buscar(texto.trim()));
  }

  Future<void> _buscar(String texto) async {
    final esta = ++_busqueda;
    setState(() => _buscando = true);

    final respuestas = await Future.wait([
      for (final f in widget.fuentes)
        f.buscar(texto).then<_Respuesta>(
          (r) => (fuente: f, resultados: r),
          onError: (Object _) => (fuente: f, resultados: null),
        ),
    ]);

    if (!mounted || esta != _busqueda) return;
    setState(() {
      _buscando = false;
      _respuestas = respuestas;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final respuestas = _respuestas;
    final conAlgo = respuestas?.where((r) => r.resultados?.isNotEmpty ?? false).toList();
    final fallaron = respuestas?.where((r) => r.resultados == null).map((r) => r.fuente.nombre).toList() ?? const [];

    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(AppSpacing.lg, 80, AppSpacing.lg, AppSpacing.lg),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: TextField(
                key: const Key('buscador-texto'),
                controller: _texto,
                autofocus: true,
                onChanged: _alEscribir,
                textInputAction: TextInputAction.search,
                onSubmitted: (t) {
                  // ENTER ABRE EL PRIMERO, que es lo que se espera de un buscador.
                  final primero = conAlgo?.firstOrNull?.resultados?.firstOrNull;
                  if (primero != null) Navigator.of(context).pop(primero);
                },
                decoration: InputDecoration(
                  hintText: 'Nombre, folio, cliente, servicio…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _buscando
                      ? const Padding(
                          padding: EdgeInsets.all(AppSpacing.sm),
                          child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : null,
                  border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                ),
              ),
            ),
            Divider(height: 1, color: colors.borderSubtle),
            Flexible(
              child: switch ((respuestas, conAlgo)) {
                (null, _) => _Ayuda(
                  widget.fuentes.isEmpty
                      ? 'Todavía no tienes módulos donde buscar.'
                      : 'Busca en ${_lista(widget.fuentes.map((f) => f.nombre.toLowerCase()).toList())}.',
                ),
                (_, final c?) when c.isEmpty => _Ayuda(
                  fallaron.isEmpty ? 'No se encontró nada con «${_texto.text.trim()}».' : 'No se pudo buscar. Intenta de nuevo.',
                ),
                (_, final c?) => ListView(
                  key: const Key('buscador-resultados'),
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  children: [
                    for (final r in c) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.xxs),
                        child: Text(
                          r.fuente.nombre.toUpperCase(),
                          style: AppTypography.label.copyWith(color: colors.textMuted),
                        ),
                      ),
                      for (final x in r.resultados!.take(_maximoPorFuente))
                        ListTile(
                          dense: true,
                          leading: Icon(r.fuente.icono, color: colors.accent),
                          title: Text(x.titulo, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: x.detalle.isEmpty ? null : Text(x.detalle, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Icon(Icons.chevron_right, color: colors.textMuted),
                          onTap: () => Navigator.of(context).pop(x),
                        ),
                    ],
                    if (fallaron.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Text(
                          'No se pudo buscar en ${_lista(fallaron.map((f) => f.toLowerCase()).toList())}.',
                          style: AppTypography.caption.copyWith(color: colors.textMuted),
                        ),
                      ),
                  ],
                ),
                _ => const SizedBox.shrink(),
              },
            ),
          ],
        ),
      ),
    );
  }

  static String _lista(List<String> cosas) => switch (cosas.length) {
    0 => '',
    1 => cosas.first,
    _ => '${cosas.sublist(0, cosas.length - 1).join(', ')} y ${cosas.last}',
  };
}

class _Ayuda extends StatelessWidget {
  const _Ayuda(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Text(texto, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
  );
}

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/conservacion.dart';
import 'piezas_de_cumple.dart';

/// **CU-13 · guardar 5 años.** Lo que SEVENTRA guarda, archivo por archivo: hasta cuándo, lo
/// que se borra pronto (con **Descargar**) y, en su propia pestaña, lo ya borrado.
///
/// * Cliente, en la ficha del proveedor: `suppliers/{linkId}/retention` ([ligaId] dado).
/// * Proveedor, en «Este mes»: `/cumple/retention` ([ligaId] nulo), que trae el plazo y su
///   fundamento para la nota.
class TarjetaDeGuardado extends StatefulWidget {
  const TarjetaDeGuardado({
    required this.repositorio,
    required this.empresaId,
    this.ligaId,
    this.nombres = const {},
    this.abrir = abrirArchivo,
    this.alCargar,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String? ligaId;

  /// Código de documento → nombre, si la pantalla ya los tiene.
  final Map<String, String> nombres;
  final void Function(ArchivoParaAbrir) abrir;

  /// Avisa a la pantalla lo que se cargó (la ficha lo usa para la tabla de documentos).
  final ValueChanged<ListaDeGuardado>? alCargar;

  @override
  State<TarjetaDeGuardado> createState() => _TarjetaDeGuardadoState();
}

class _TarjetaDeGuardadoState extends State<TarjetaDeGuardado> {
  ListaDeGuardado? _lista;
  Failure? _fallo;
  bool _borrados = false;
  String? _bajando;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);
    final r = widget.ligaId == null
        ? await widget.repositorio.loQueGuardamos(widget.empresaId)
        : await widget.repositorio.guardadoDelProveedor(widget.empresaId, widget.ligaId!);
    if (!mounted) return;
    setState(() => r.when(ok: (l) => _lista = l, failure: (f) => _fallo = f));
    if (_lista case final l?) widget.alCargar?.call(l);
  }

  Future<void> _bajar(ArchivoGuardado a) async {
    setState(() => _bajando = a.archivoId);
    final r = await widget.repositorio.bajarGuardado(
      widget.empresaId,
      a,
      ligaId: widget.ligaId,
      nombre: a.nombre(widget.nombres),
    );
    if (!mounted) return;
    setState(() => _bajando = null);
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lista = _lista;
    return TemaDeCumple(
      child: RisegTarjeta(
        key: const Key('cumple-guardado'),
        titulo: widget.ligaId == null ? 'Lo que guardamos' : 'Lo que SEVENTRA guarda de este proveedor',
        hijo: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            if (_fallo case final f?)
              RisegEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'No se pudo cargar lo que se guarda',
                message: MensajesHumanos.deEmpresa(f),
                primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
              )
            else if (lista == null)
              const Padding(padding: EdgeInsets.all(AppSpacing.lg), child: Center(child: CircularProgressIndicator()))
            else ...[
              Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<bool>(
                  key: const Key('cumple-guardado-pestanas'),
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: ColoresDeCumple.verde,
                    selectedForegroundColor: Colors.white,
                    foregroundColor: ColoresDeCumple.verde,
                  ),
                  segments: [
                    ButtonSegment(value: false, label: Text('Guardado (${lista.vivos.length})')),
                    ButtonSegment(value: true, label: Text('Borrados (${lista.borrados.length})')),
                  ],
                  selected: {_borrados},
                  onSelectionChanged: (v) => setState(() => _borrados = v.first),
                ),
              ),
              ListaDeArchivosGuardados(
                archivos: _borrados ? lista.borrados : lista.vivos,
                nombres: widget.nombres,
                vacio: _borrados ? 'Todavía no se ha borrado nada.' : 'Todavía no hay archivos aceptados que guardar.',
                bajando: _bajando,
                alBajar: _bajando == null ? _bajar : null,
              ),
              Row(
                key: const Key('cumple-guardado-nota'),
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xs,
                children: [
                  Icon(Icons.lock_clock_outlined, size: 16, color: colors.textMuted),
                  Expanded(child: Text(lista.nota, style: AppTypography.caption.copyWith(color: colors.textMuted))),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Los renglones, uno por archivo: qué documento es, cómo va y, si sigue guardado, Descargar.
class ListaDeArchivosGuardados extends StatelessWidget {
  const ListaDeArchivosGuardados({
    required this.archivos,
    this.nombres = const {},
    this.conProveedor = false,
    this.vacio = 'No hay nada aquí.',
    this.bajando,
    this.alBajar,
    super.key,
  });

  final List<ArchivoGuardado> archivos;
  final Map<String, String> nombres;
  final bool conProveedor;
  final String vacio;
  final String? bajando;
  final Future<void> Function(ArchivoGuardado)? alBajar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (archivos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(vacio, key: const Key('cumple-guardado-vacio'), style: AppTypography.body.copyWith(color: colors.textMuted)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in archivos)
          Container(
            key: Key('cumple-guardado-${a.archivoId}'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
            child: Row(
              spacing: AppSpacing.md,
              children: [
                Expanded(
                  flex: 3,
                  child: NombreYDetalle(
                    a.nombre(nombres),
                    [
                      if (conProveedor && a.proveedor != null) a.proveedor!,
                      switch (a.base) {
                        'empresa' => 'De la empresa',
                        'personal' => 'Alta de una persona',
                        'quitado' => 'Quitado sin aceptar',
                        _ => 'De un mes',
                      },
                    ].join(' · '),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    a.enPalabras,
                    key: Key('cumple-guardado-estado-${a.archivoId}'),
                    style: AppTypography.body.copyWith(
                      color: switch (a.estado) {
                        EstadoDeConservacion.porBorrar => const Color(0xFF8A5A12),
                        EstadoDeConservacion.borrado => colors.textMuted,
                        _ => null,
                      },
                      fontWeight: a.estado == EstadoDeConservacion.porBorrar ? FontWeight.w600 : null,
                    ),
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: a.sePuedeBajar && alBajar != null || bajando == a.archivoId
                      ? Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            key: Key('cumple-guardado-bajar-${a.archivoId}'),
                            onPressed: alBajar == null ? null : () => alBajar!(a),
                            icon: bajando == a.archivoId
                                ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.download_outlined, size: 16),
                            label: const Text('Descargar'),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// «Ver documentos» del aviso: la lista de lo que se borra pronto, con Descargar.
Future<void> mostrarLoQueSeBorra(
  BuildContext context, {
  required CumpleRepositorioHttp repositorio,
  required String empresaId,
  required ListaDeGuardado lista,
  required bool delLadoDelCliente,
  void Function(ArchivoParaAbrir) abrir = abrirArchivo,
}) => showDialog<void>(
  context: context,
  builder: (_) => _DialogoPorBorrar(
    repositorio: repositorio,
    empresaId: empresaId,
    lista: lista,
    delLadoDelCliente: delLadoDelCliente,
    abrir: abrir,
  ),
);

class _DialogoPorBorrar extends StatefulWidget {
  const _DialogoPorBorrar({
    required this.repositorio,
    required this.empresaId,
    required this.lista,
    required this.delLadoDelCliente,
    required this.abrir,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final ListaDeGuardado lista;
  final bool delLadoDelCliente;
  final void Function(ArchivoParaAbrir) abrir;

  @override
  State<_DialogoPorBorrar> createState() => _DialogoPorBorrarState();
}

class _DialogoPorBorrarState extends State<_DialogoPorBorrar> {
  String? _bajando;

  Future<void> _bajar(ArchivoGuardado a) async {
    setState(() => _bajando = a.archivoId);
    final Result<ArchivoParaAbrir> r = await widget.repositorio.bajarGuardado(
      widget.empresaId,
      a,
      ligaId: widget.delLadoDelCliente ? a.ligaId : null,
      nombre: a.nombre(),
    );
    if (!mounted) return;
    setState(() => _bajando = null);
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: AlertDialog(
      key: const Key('cumple-por-borrar-dialogo'),
      title: const Text('Lo que se borra pronto'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: ListaDeArchivosGuardados(
            archivos: widget.lista.porBorrar,
            conProveedor: widget.delLadoDelCliente,
            bajando: _bajando,
            alBajar: _bajando == null ? _bajar : null,
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar'))],
    ),
  );
}

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import '../modelos/emision.dart';

/// Lo que se lee aparte del documento, y se vuelve a leer cuando cambia [cual].
///
/// Si falla se dice **en su tarjeta**: lo demás del documento se puede usar igual.
abstract class _LeeAparte<W extends StatefulWidget, T> extends State<W> {
  List<T>? filas;
  Failure? fallo;
  int _lectura = 0;

  Future<Result<List<T>>> leer();

  @override
  void initState() {
    super.initState();
    cargar();
  }

  Future<void> cargar() async {
    final lectura = ++_lectura;
    final leidas = await leer();

    if (!mounted || lectura != _lectura) return;

    leidas.when(
      ok: poner,
      failure: (f) => setState(() => fallo = f),
    );
  }

  void poner(List<T> nuevas) => setState(() {
    filas = nuevas;
    fallo = null;
  });

  Widget contenido(BuildContext context, List<T> filas);

  Widget alLeer(BuildContext context) => switch ((filas, fallo)) {
    (final f?, _) => contenido(context, f),
    (_, final f?) => Row(
      children: [
        Expanded(
          child: Text(
            'No se pudo leer. ${MensajesHumanos.deMutacion(f)}',
            style: AppTypography.body.copyWith(color: context.colors.textMuted),
          ),
        ),
        TextButton(onPressed: cargar, child: const Text('Intentar de nuevo')),
      ],
    ),
    _ => const LinearProgressIndicator(),
  };
}

/// **«Archivos»**: el PDF, el XML y los soportes. Reemplazar conserva el anterior.
class ArchivosDeUnDocumento extends StatefulWidget {
  const ArchivosDeUnDocumento({
    required this.repositorio,
    required this.empresaId,
    required this.documento,
    required this.puedeCambiar,
    required this.elegir,
    required this.abrir,
    required this.alCambiar,
    super.key,
  });

  final DocumentosRepositorioHttp repositorio;
  final String empresaId;
  final DocumentoPorEmitir documento;
  final bool puedeCambiar;
  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  /// Se subió algo: el historial creció.
  final VoidCallback alCambiar;

  @override
  State<ArchivosDeUnDocumento> createState() => _ArchivosState();
}

class _ArchivosState extends _LeeAparte<ArchivosDeUnDocumento, ArchivoDelDocumento> {
  bool _trabajando = false;
  bool _conReemplazados = false;

  @override
  Future<Result<List<ArchivoDelDocumento>>> leer() => widget.repositorio.archivos(
    empresaId: widget.empresaId,
    documentoId: widget.documento.id,
  );

  @override
  void didUpdateWidget(ArchivosDeUnDocumento antes) {
    super.didUpdateWidget(antes);

    // LA EMISIÓN PUEDE TRAER SU XML, que se sube sin pasar por aquí.
    if (antes.documento.id != widget.documento.id ||
        antes.documento.version != widget.documento.version) {
      cargar();
    }
  }

  Future<void> _subir(ClaseDeArchivo clase, {String? reemplaza}) async {
    final elegido = await widget.elegir(clase.extensiones);

    if (elegido == null || !mounted) return;

    setState(() => _trabajando = true);

    final subido = await widget.repositorio.subirArchivo(
      empresaId: widget.empresaId,
      documentoId: widget.documento.id,
      clase: clase,
      archivo: elegido,
      reemplaza: reemplaza,
    );

    if (!mounted) return;

    setState(() => _trabajando = false);
    subido.when(
      ok: (f) {
        poner(f);
        widget.alCambiar();
        RisegFeedback.showSuccess(context, 'Se guardó ${elegido.nombre}.');
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _abrir(ArchivoDelDocumento archivo) async {
    setState(() => _trabajando = true);

    final bajado = await widget.repositorio.bajarArchivo(
      empresaId: widget.empresaId,
      documentoId: widget.documento.id,
      archivo: archivo,
    );

    if (!mounted) return;

    setState(() => _trabajando = false);
    bajado.when(
      ok: widget.abrir,
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) => RisegTarjeta(
    key: const Key('documento-archivos'),
    titulo: 'Archivos',
    hijo: alLeer(context),
  );

  @override
  Widget contenido(BuildContext context, List<ArchivoDelDocumento> filas) {
    final d = widget.documento;
    final vigentes = filas.where((a) => a.vigente);
    final reemplazados = filas.where((a) => !a.vigente).toList();
    final deQue = d.documento.corto;

    ArchivoDelDocumento? elDe(ClaseDeArchivo c) =>
        vigentes.where((a) => a.clase == c).firstOrNull;

    final renglones = [
      _renglon(ClaseDeArchivo.pdf, '$deQue en PDF', elDe(ClaseDeArchivo.pdf)),
      if (d.esFactura)
        _renglon(ClaseDeArchivo.xml, '$deQue en XML', elDe(ClaseDeArchivo.xml)),
      for (final a in vigentes.where((a) => a.clase == ClaseDeArchivo.soporte))
        _renglon(ClaseDeArchivo.soporte, 'Otro soporte', a),
      if (widget.puedeCambiar) _renglon(ClaseDeArchivo.soporte, 'Otro soporte', null),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in renglones.indexed) ...[
          if (i > 0) const Divider(height: AppSpacing.lg),
          r,
        ],
        if (reemplazados.isNotEmpty) ...[
          const Divider(height: AppSpacing.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('archivos-reemplazados'),
              onPressed: () => setState(() => _conReemplazados = !_conReemplazados),
              child: Text(
                _conReemplazados
                    ? 'Ocultar los reemplazados'
                    : 'Ver los reemplazados (${reemplazados.length})',
              ),
            ),
          ),
          if (_conReemplazados)
            for (final a in reemplazados)
              _renglon(a.clase, 'Reemplazado · lo subió ${a.quien}', a, conservado: true),
        ],
      ],
    );
  }

  Widget _renglon(
    ClaseDeArchivo clase,
    String titulo,
    ArchivoDelDocumento? archivo, {
    bool conservado = false,
  }) => RenglonDeArchivo(
    clase: clase,
    titulo: titulo,
    archivo: archivo,
    trabajando: _trabajando,
    alAbrir: _abrir,
    alSubir: widget.puedeCambiar && !conservado
        ? () => _subir(clase, reemplaza: archivo?.id)
        : null,
  );
}

/// Un archivo, o el hueco donde va: qué es, cómo se llama, abrirlo y cambiarlo.
class RenglonDeArchivo extends StatelessWidget {
  const RenglonDeArchivo({
    required this.clase,
    required this.titulo,
    required this.archivo,
    required this.trabajando,
    required this.alAbrir,
    required this.alSubir,
    super.key,
  });

  final ClaseDeArchivo clase;
  final String titulo;

  /// Nulo si todavía no se sube.
  final ArchivoDelDocumento? archivo;

  /// Se está subiendo o bajando algo: sus botones esperan.
  final bool trabajando;

  final ValueChanged<ArchivoDelDocumento> alAbrir;

  /// Agregarlo o reemplazarlo. Nulo si no se puede.
  final VoidCallback? alSubir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final archivo = this.archivo;
    final llave = archivo?.id ?? clase.codigo;

    return Row(
      spacing: AppSpacing.md,
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.accentSoftBg,
            borderRadius: AppRadius.mdRadius,
          ),
          child: clase == ClaseDeArchivo.soporte
              ? Icon(archivo == null ? Icons.add : Icons.attach_file, size: 18, color: colors.accent)
              : Text(
                  clase.codigo.toUpperCase(),
                  style: AppTypography.label.copyWith(color: colors.accentText),
                ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.bodyStrong),
              Text(
                switch (archivo) {
                  final a? => [
                    a.nombre,
                    if (a.bytes case final b?) _tamano(b),
                    fechaCorta(a.cuando),
                  ].join(' · '),
                  null when clase == ClaseDeArchivo.soporte =>
                    'Orden de compra, acuse del portal… PDF o imagen.',
                  null => 'Todavía no se sube.',
                },
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ),
        if (archivo != null)
          TextButton(
            key: Key('archivo-abrir-$llave'),
            onPressed: trabajando ? null : () => alAbrir(archivo),
            child: Text(clase == ClaseDeArchivo.xml ? 'Descargar' : 'Abrir'),
          ),
        if (alSubir != null)
          TextButton(
            key: Key('archivo-subir-$llave'),
            onPressed: trabajando ? null : alSubir,
            child: Text(archivo == null ? 'Agregar' : 'Reemplazar'),
          ),
      ],
    );
  }

  static String _tamano(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// **«Qué ha pasado con…»** un documento o una cuenta, lo último primero.
class HistorialDeLoQuePaso extends StatefulWidget {
  const HistorialDeLoQuePaso({
    required this.titulo,
    required this.leer,
    required this.vuelta,
    super.key,
  });

  final String titulo;
  final Future<Result<List<SucesoDelDocumento>>> Function() leer;

  /// De quién es y cuánto le ha pasado: si cambia, se vuelve a leer.
  final Object vuelta;

  @override
  State<HistorialDeLoQuePaso> createState() => _HistorialState();
}

class _HistorialState extends _LeeAparte<HistorialDeLoQuePaso, SucesoDelDocumento> {
  static const _aLaVista = 5;

  bool _completo = false;

  @override
  Future<Result<List<SucesoDelDocumento>>> leer() => widget.leer();

  @override
  void didUpdateWidget(HistorialDeLoQuePaso antes) {
    super.didUpdateWidget(antes);

    if (antes.vuelta != widget.vuelta) cargar();
  }

  @override
  Widget build(BuildContext context) =>
      RisegTarjeta(titulo: widget.titulo, hijo: alLeer(context));

  @override
  Widget contenido(BuildContext context, List<SucesoDelDocumento> filas) {
    final muda = AppTypography.caption.copyWith(color: context.colors.textMuted);
    final visibles = _completo ? filas : filas.take(_aLaVista).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in visibles.indexed) ...[
          if (i > 0) const Divider(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              SizedBox(width: 130, child: Text(fechaYHora(s.cuando), style: muda)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.titulo, style: AppTypography.bodyStrong),
                    Text([s.quien ?? 'Seventra', s.detalle].nonNulls.join(' · '), style: muda),
                  ],
                ),
              ),
            ],
          ),
        ],
        if (filas.length > _aLaVista)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('historial-completo'),
              onPressed: () => setState(() => _completo = !_completo),
              child: Text(_completo ? 'Ver menos' : 'Ver todo (${filas.length})'),
            ),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart' show nombresDeEstados;
import '../modelos/documentos.dart';
import 'piezas_de_cumple.dart';

/// **DOCUMENTOS DE UN PROVEEDOR** (CU-4), del lado del cliente, dentro de su ficha: mes por
/// mes, qué entregó y cómo va cada documento. Sólo se ven los archivos ACEPTADOS (lo
/// rechazado lo corrige el proveedor y no se le enseña al cliente), y se pueden bajar.
class DocumentosDelProveedor extends StatefulWidget {
  const DocumentosDelProveedor({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    this.hoy,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;

  /// Sólo para las pruebas.
  final DateTime? hoy;

  @override
  State<DocumentosDelProveedor> createState() => _DocumentosDelProveedorState();
}

class _DocumentosDelProveedorState extends State<DocumentosDelProveedor> {
  late DateTime _mes = MesDeCumple.anterior(widget.hoy);
  List<DocumentoParaElCliente> _documentos = const [];
  Failure? _fallo;
  bool _cargando = true;
  String? _bajando;

  String get _periodo => MesDeCumple.clave(_mes);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.documentosDelProveedor(widget.empresaId, widget.ligaId, _periodo);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: (l) => _documentos = l, failure: (f) => _fallo = f);
    });
  }

  void _cambiar(int cuantos) {
    setState(() => _mes = DateTime(_mes.year, _mes.month + cuantos));
    _cargar();
  }

  Future<void> _bajar(DocumentoParaElCliente d, ArchivoParaElCliente a) async {
    setState(() => _bajando = a.id);
    final r = await widget.repositorio.bajarDelProveedor(widget.empresaId, widget.ligaId, d.id, a);
    if (!mounted) return;
    setState(() => _bajando = null);
    r.when(ok: abrirArchivo, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TemaDeCumple(
      child: RisegTarjeta(
      titulo: 'Documentos',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('documentos-mes-anterior'),
                tooltip: 'Mes anterior',
                onPressed: () => _cambiar(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text(MesDeCumple.enPalabras(_periodo), style: AppTypography.bodyStrong),
              IconButton(
                key: const Key('documentos-mes-siguiente'),
                tooltip: 'Mes siguiente',
                onPressed: () => _cambiar(1),
                icon: const Icon(Icons.chevron_right),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'Ves lo que ya pasó la revisión. Lo rechazado lo corrige el proveedor.',
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (_fallo case final f?)
            RisegEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudieron cargar los documentos',
              message: MensajesHumanos.deEmpresa(f),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          else
            RisegTableBase<DocumentoParaElCliente>(
              key: const Key('cumple-documentos-del-proveedor'),
              loading: _cargando,
              rows: _documentos,
              emptyState: RisegEmptyState(
                icon: Icons.folder_open_outlined,
                title: 'Nada entregado en ${MesDeCumple.enPalabras(_periodo)}',
                message: 'Cuando el proveedor suba sus documentos de ese mes, aparecen aquí.',
              ),
              columns: [
                RisegColumn(
                  label: 'DOCUMENTO',
                  cellBuilder: (d) => NombreYDetalle(
                    d.nombre,
                    switch (d.alcance) {
                      'estado' => nombresDeEstados([if (d.estadoDeLaRepublica case final e?) e]),
                      'servicio' => 'Del servicio que te presta',
                      _ => 'De toda la empresa',
                    },
                  ),
                ),
                RisegColumn(
                  label: 'CÓMO VA',
                  width: 150,
                  cellBuilder: (d) => Align(
                    alignment: Alignment.centerLeft,
                    child: RisegStatusBadge(
                      label: d.estado.nombre,
                      tone: switch (d.estado) {
                        EstadoDeDocumento.listo => RisegStatusTone.success,
                        EstadoDeDocumento.rechazado => RisegStatusTone.error,
                        _ => RisegStatusTone.warning,
                      },
                    ),
                  ),
                ),
                RisegColumn(
                  label: 'ARCHIVOS ACEPTADOS',
                  cellBuilder: (d) => d.archivos.isEmpty
                      ? Text('—', style: AppTypography.body.copyWith(color: colors.textMuted))
                      : Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xxs,
                          children: [
                            for (final a in d.archivos)
                              Tooltip(
                                message: '${a.parte} · aceptado el ${diaDe(a.aceptado)}'
                                    '${a.verificacion == null ? '' : ' · ${a.verificacion!.enPalabras}'}',
                                child: TextButton.icon(
                                  onPressed: _bajando == null ? () => _bajar(d, a) : null,
                                  icon: _bajando == a.id
                                      ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                      : const Icon(Icons.download_outlined, size: 16),
                                  label: Text(a.verificacion == null ? a.nombre : '${a.nombre} · ${a.verificacion!.enPalabras}'),
                                ),
                              ),
                          ],
                        ),
                ),
                RisegColumn(
                  label: 'SE GUARDA HASTA',
                  width: 170,
                  cellBuilder: (d) {
                    final g = d.seGuardaHasta;
                    return Text(
                      g.texto,
                      key: Key('documentos-guarda-${d.id}'),
                      style: g.dia == null
                          ? AppTypography.body.copyWith(color: colors.textMuted)
                          : AppTypography.body,
                    );
                  },
                ),
              ],
            ),
          if (_fallo == null) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              key: const Key('documentos-nota-conservacion'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_clock_outlined, size: 16, color: colors.textMuted),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'SEVENTRA guarda cada documento 5 años desde que vence la declaración anual de su año, '
                    'como pide el Código Fiscal. Nadie puede borrarlo antes. Los de la empresa (acta, REPSE, '
                    'contrato) se guardan mientras estén vigentes y el plazo corre desde que se reemplazan.',
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
    );
  }
}

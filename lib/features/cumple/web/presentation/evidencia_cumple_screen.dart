import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/documentos.dart';
import '../modelos/semaforo.dart';
import 'piezas_de_cumple.dart';

/// **EVIDENCIA** (Cumple CU-6B, imagen E aprobada), del lado del cliente: los pagos que se
/// marcaron en un mes, de qué color estaban al pagar y quién los autorizó, y el **expediente** de
/// cada uno — un ZIP con el PDF (con el logo de la empresa) y los archivos originales que se
/// revisaron —. «Descargar todo el mes» junta los expedientes del mes en un solo ZIP.
///
/// Cada descarga queda en la bitácora. Los importes sólo se ven con «Ver importes y facturas».
class EvidenciaCumpleScreen extends StatefulWidget {
  const EvidenciaCumpleScreen({
    required this.repositorio,
    required this.empresaId,
    this.abrir = abrirArchivo,
    this.hoy,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final void Function(ArchivoParaAbrir) abrir;

  /// Para las pruebas.
  final DateTime? hoy;

  @override
  State<EvidenciaCumpleScreen> createState() => _EvidenciaCumpleScreenState();
}

class _EvidenciaCumpleScreenState extends State<EvidenciaCumpleScreen> {
  late DateTime _mes;
  EvidenciaDelMes? _evidencia;
  Failure? _fallo;
  bool _cargando = true;
  String? _bajando;

  @override
  void initState() {
    super.initState();
    final h = widget.hoy ?? DateTime.now();
    _mes = DateTime(h.year, h.month);
    _cargar();
  }

  @override
  void didUpdateWidget(EvidenciaCumpleScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _cargar();
  }

  String get _clave => MesDeCumple.clave(_mes);

  bool get _esEsteMes {
    final h = widget.hoy ?? DateTime.now();
    return _mes.year == h.year && _mes.month == h.month;
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.evidencia(widget.empresaId, mes: _clave);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: (e) => _evidencia = e, failure: (f) => _fallo = f);
    });
  }

  Future<void> _moverMes(int cuantos) async {
    _mes = DateTime(_mes.year, _mes.month + cuantos);
    await _cargar();
  }

  Future<void> _bajar(String quien, Future<Result<ArchivoParaAbrir>> Function() pedir) async {
    if (_bajando != null) return;
    setState(() => _bajando = quien);
    final r = await pedir();
    if (!mounted) return;
    setState(() => _bajando = null);
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  Future<void> _expediente(PagoConEvidencia p) =>
      _bajar(p.id, () => widget.repositorio.expediente(widget.empresaId, p));

  Future<void> _todoElMes() => _bajar('mes', () => widget.repositorio.evidenciaDelMes(widget.empresaId, _clave));

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [_franja(), _cuerpo(), _queTrae()],
        ),
      ),
    ),
  );

  Widget _franja() {
    final e = _evidencia;
    final total = e?.pagos.length ?? 0;
    const blanco = BorderSide(color: Colors.white);

    return FranjaDeCumple(
      key: const Key('evidencia-franja'),
      antetitulo: 'Evidencia › ${MesDeCumple.enPalabras(_clave)}',
      titulo: 'Lo que pagaste y con qué lo revisaste',
      detalle: 'Cada pago guarda de qué color estaba ese día, quién lo autorizó y los documentos del '
          'proveedor. Descárgalo para una auditoría, el SAT o tu contador.',
      accion: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          OutlinedButton.icon(
            key: const Key('evidencia-mes-anterior'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, iconColor: Colors.white, side: blanco),
            onPressed: _cargando ? null : () => _moverMes(-1),
            icon: const Icon(Icons.chevron_left),
            label: const Text('Mes anterior'),
          ),
          OutlinedButton.icon(
            key: const Key('evidencia-mes-siguiente'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, iconColor: Colors.white, side: blanco),
            onPressed: _cargando || _esEsteMes ? null : () => _moverMes(1),
            icon: const Icon(Icons.chevron_right),
            label: const Text('Mes siguiente'),
          ),
          FilledButton.icon(
            key: const Key('evidencia-mes-zip'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: ColoresDeCumple.verde,
              iconColor: ColoresDeCumple.verde,
            ),
            onPressed: total == 0 || _bajando != null ? null : _todoElMes,
            icon: _bajando == 'mes'
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.folder_zip_outlined),
            label: const Text('Descargar todo el mes (ZIP)'),
          ),
        ],
      ),
      abajo: e == null
          ? null
          : Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                CifraEnLaFranja(nombre: 'Pagos marcados', cifra: '$total'),
                if (e.conImportes)
                  CifraEnLaFranja(
                    key: const Key('evidencia-pagado'),
                    nombre: 'Pagado en el mes',
                    cifra: dineroEnPantalla(e.pagado, 'MXN'),
                  ),
                CifraEnLaFranja(nombre: 'Pagados con faltantes', cifra: '${e.conFaltantes}'),
                const CifraEnLaFranja(nombre: 'Cada descarga', cifra: 'Queda registrada'),
              ],
            ),
    );
  }

  Widget _cuerpo() {
    if (_fallo case final f?) {
      return RisegTarjeta(
        hijo: RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo cargar la evidencia',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
      );
    }

    final pagos = _evidencia?.pagos ?? const <PagoConEvidencia>[];
    final conImportes = _evidencia?.conImportes ?? false;

    return RisegTarjeta(
      hijo: RisegTableBase<PagoConEvidencia>(
        key: const Key('evidencia-lista'),
        loading: _cargando,
        rows: pagos,
        emptyState: RisegEmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'En ${MesDeCumple.enPalabras(_clave)} no hay pagos marcados',
          message: 'Los pagos se marcan en «Pagos». Elige otro mes para ver su evidencia.',
        ),
        columns: [
          RisegColumn(
            label: 'PAGO',
            width: 130,
            cellBuilder: (p) => NombreYDetalle(
              p.diaDePago == null ? '—' : diaDePagoLargo(p.diaDePago!),
              p.salioEl == null || p.salioEl == p.diaDePago ? '' : 'Salió el ${diaDePagoLargo(p.salioEl!)}',
            ),
          ),
          RisegColumn(label: 'PROVEEDOR Y SERVICIO', cellBuilder: (p) => NombreYDetalle(p.proveedor, p.servicio)),
          if (conImportes)
            RisegColumn(
              label: 'IMPORTE',
              width: 150,
              cellBuilder: (p) => Text(
                p.importe == null ? '—' : dineroEnPantalla(p.importe!, 'MXN'),
                key: Key('evidencia-importe-${p.id}'),
                style: AppTypography.bodyStrong,
              ),
            ),
          RisegColumn(
            label: 'CÓMO ESTABA',
            cellBuilder: (p) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                InsigniaDelSemaforo(p.color),
                Text(
                  p.conFaltantes && (p.motivo?.isNotEmpty ?? false)
                      ? 'Por ${p.marcoElPago}: «${p.motivo}»'
                      : 'Marcó: ${p.marcoElPago}',
                  key: Key('evidencia-quien-${p.id}'),
                  style: AppTypography.caption.copyWith(
                    color: p.conFaltantes ? const Color(0xFFB42318) : context.colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          RisegColumn(
            label: '',
            width: 160,
            cellBuilder: (p) => Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: Key('evidencia-expediente-${p.id}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ColoresDeCumple.verde,
                  side: const BorderSide(color: ColoresDeCumple.verde),
                ),
                onPressed: _bajando != null ? null : () => _expediente(p),
                icon: _bajando == p.id
                    ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.download_outlined, size: 18),
                label: const Text('Expediente'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _queTrae() => Container(
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF7F1),
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: ColoresDeCumple.verde, width: 2),
    ),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        const Icon(Icons.inventory_2_outlined, color: ColoresDeCumple.verde, size: 28),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Qué trae cada expediente', style: AppTypography.bodyStrong),
              Text(
                'Un PDF con el logo de tu empresa: el pago, de qué color estaba y por qué, quién lo '
                'marcó, sus facturas, los documentos del servicio de ese mes y los dos anteriores, y el '
                'cruce del personal. Junto van los archivos originales tal como los subió el proveedor. '
                'No lleva CURP ni NSS de los trabajadores.',
                style: AppTypography.body.copyWith(color: context.colors.textMuted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

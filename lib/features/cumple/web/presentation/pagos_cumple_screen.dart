import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/semaforo.dart';
import 'piezas_de_cumple.dart';

/// **PAGOS** (Cumple 5C, imagen 10 aprobada), del lado del cliente: la lista de pagos de un
/// día — el siguiente día de pago, o el que se elija —, con qué se puede pagar y qué no, el
/// Excel para quien paga en el banco y «Marcar pagados».
///
/// Lo que está en rojo sólo lo marca quien tiene `cumple.pagos.con_faltantes`, escribiendo el
/// motivo. Cumple recomienda; no mueve dinero.
///
/// CU-6 (imagen C aprobada): con «Ver importes y facturas», cada renglón trae su factura y lo que
/// se le debe; al marcar se dice qué día salió el dinero y cuánto se pagó (editable por renglón,
/// si fue parcial). Sin ese permiso la lista se ve igual, sin pesos.
class PagosCumpleScreen extends StatefulWidget {
  const PagosCumpleScreen({
    required this.repositorio,
    required this.empresaId,
    required this.puedeMarcar,
    required this.puedeConFaltantes,
    this.abrir = abrirArchivo,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;

  /// `cumple.pagos.registrar`.
  final bool puedeMarcar;

  /// `cumple.pagos.con_faltantes`.
  final bool puedeConFaltantes;

  final void Function(ArchivoParaAbrir) abrir;

  @override
  State<PagosCumpleScreen> createState() => _PagosCumpleScreenState();
}

class _PagosCumpleScreenState extends State<PagosCumpleScreen> {
  PagosDelDia? _pagos;
  DiaDeNegocio? _dia;
  Failure? _fallo;
  bool _cargando = true;
  final Set<String> _elegidos = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(PagosCumpleScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.pagosDelDia(widget.empresaId, dia: _dia);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _elegidos.clear();
      r.when(ok: (p) => _pagos = p, failure: (f) => _fallo = f);
    });
  }

  void _error(Failure f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f));

  DiaDeNegocio? get _diaMostrado => _pagos?.dia ?? _dia;

  bool get _yaPaso {
    final d = _diaMostrado;
    return d != null && d.enTexto.compareTo(DiaDeNegocio.hoy().enTexto) <= 0;
  }

  Future<void> _otroDia() async {
    final hoy = DiaDeNegocio.hoy().comoFechaLocal;
    final elegido = await showDatePicker(
      context: context,
      initialDate: _diaMostrado?.comoFechaLocal ?? hoy,
      firstDate: DateTime(hoy.year - 1),
      lastDate: DateTime(hoy.year + 1, 12, 31),
    );
    if (elegido == null || !mounted) return;
    _dia = DiaDeNegocio.deFechaLocal(elegido);
    await _cargar();
  }

  Future<void> _excel() async {
    final r = await widget.repositorio.excelDePagos(widget.empresaId, dia: _diaMostrado);
    if (!mounted) return;
    r.when(ok: widget.abrir, failure: _error);
  }

  Future<void> _marcar() async {
    final pagos = _pagos;
    final dia = _diaMostrado;
    if (pagos == null || dia == null || _elegidos.isEmpty) return;

    final elegidos = pagos.renglones.where((r) => _elegidos.contains(r.ligaId)).toList();
    final enRojo = elegidos.where((r) => r.color == ColorDelSemaforo.rojo || r.detenido).toList();

    if (enRojo.isNotEmpty && !widget.puedeConFaltantes) {
      RisegFeedback.showError(
        context,
        'A ${enRojo.first.proveedor} Cumple recomienda no pagarle. Sólo quien tiene el permiso '
        '«pagar aunque falten documentos» puede marcarlo.',
      );
      return;
    }

    // CU-6: una sola ventana — qué día salió el dinero, cuánto se pagó a cada uno (si se ven los
    // importes) y, si alguno está en rojo, por qué se paga.
    final hoy = DiaDeNegocio.hoy();
    var salio = dia.enTexto.compareTo(hoy.enTexto) <= 0 ? dia : hoy;
    final conImportes = pagos.conImportes;
    final importes = {
      for (final r in elegidos) r.ligaId: TextEditingController(text: textoDeMenores(r.porPagar ?? 0)),
    };
    final texto = TextEditingController();

    int? centavosDe(String t) => menoresDeTexto(t.replaceAll(',', '').replaceAll(r'$', ''));
    int total() => importes.values.fold(0, (s, c) => s + (centavosDe(c.text) ?? 0));

    final ok = await RisegDialog.showForm<bool>(
      context: context,
      title: enRojo.isEmpty ? 'Marcar pagados' : 'Pagar aunque falten documentos',
      confirmLabel: 'Marcar pagados',
      cancelLabel: 'Cancelar',
      destructive: enRojo.isNotEmpty,
      contentBuilder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              Text(
                elegidos.length == 1
                    ? 'Vas a marcar el pago a ${elegidos.first.proveedor}.'
                    : 'Vas a marcar ${elegidos.length} pagos.',
                style: AppTypography.body,
              ),
              InkWell(
                key: const Key('pagos-salio-el'),
                onTap: () async {
                  final elegido = await showDatePicker(
                    context: ctx,
                    initialDate: salio.comoFechaLocal,
                    firstDate: DateTime(hoy.comoFechaLocal.year - 1),
                    lastDate: hoy.comoFechaLocal,
                  );
                  if (elegido != null) setLocal(() => salio = DiaDeNegocio.deFechaLocal(elegido));
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: '¿Qué día salió el dinero?',
                    suffixIcon: Icon(Icons.event_outlined),
                  ),
                  child: Text(diaDePagoLargo(salio), style: AppTypography.bodyStrong),
                ),
              ),
              if (conImportes) ...[
                for (final r in elegidos)
                  TextField(
                    key: Key('pagos-importe-${r.ligaId}'),
                    controller: importes[r.ligaId],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: elegidos.length == 1 ? 'Total que pagaste' : 'Pagaste a ${r.proveedor}',
                      prefixText: r'$ ',
                      helperText: 'Lo que se le debe de sus facturas: ${dineroEnPantalla(r.porPagar ?? 0, 'MXN')}. '
                          'Si pagaste menos, escribe lo que pagaste.',
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                if (elegidos.length > 1)
                  Text('Total: ${dineroEnPantalla(total(), 'MXN')}', style: AppTypography.bodyStrong),
              ],
              if (enRojo.isNotEmpty) ...[
                Text(
                  'Cumple recomienda no pagarle a ${enRojo.map((r) => r.proveedor).join(', ')}. Si ya le pagaste, '
                  'escribe por qué. Queda registrado quién lo marcó y con qué documentos.',
                ),
                TextField(
                  key: const Key('pagos-motivo'),
                  controller: texto,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Motivo'),
                ),
              ],
            ],
          ),
        ),
      ),
      onConfirm: () async {
        if (conImportes && importes.values.any((c) => centavosDe(c.text) == null)) {
          RisegFeedback.showError(context, 'Escribe cada importe en pesos y centavos, por ejemplo 12500.50.');
          return null;
        }
        if (enRojo.isNotEmpty && texto.text.trim().length < 5) {
          RisegFeedback.showError(context, 'Escribe por qué lo pagas, con al menos 5 letras.');
          return null;
        }
        return true;
      },
    );
    if (ok != true || !mounted) return;

    final r = await widget.repositorio.marcarPagados(
      widget.empresaId,
      ligas: elegidos.map((e) => e.ligaId).toList(),
      dia: dia,
      motivo: enRojo.isEmpty ? null : texto.text,
      salioEl: salio,
      importes: conImportes
          ? {
              for (final e in elegidos)
                // Sólo lo que se cambió: si es lo que se debía, el servidor lo toma de las facturas.
                if (centavosDe(importes[e.ligaId]!.text) case final c? when c != (e.porPagar ?? 0)) e.ligaId: c,
            }
          : const {},
    );
    if (!mounted) return;
    r.when(
      ok: (m) => RisegFeedback.showSuccess(
        context,
        m.yaEstaban == 0
            ? 'Listo: ${m.marcados == 1 ? 'quedó marcado 1 pago' : 'quedaron marcados ${m.marcados} pagos'}.'
            : 'Listo: ${m.marcados} nuevos; ${m.yaEstaban} ya estaban marcados.',
      ),
      failure: _error,
    );
    await _cargar();
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [_franja(), _cuerpo()],
        ),
      ),
    ),
  );

  Widget _franja() {
    final p = _pagos;
    final dia = _diaMostrado;
    final total = p?.renglones.length ?? 0;
    final manana = DiaDeNegocio.hoy().masDias(1);
    final esManana = dia != null && dia == manana;

    return FranjaDeCumple(
      key: const Key('pagos-franja'),
      antetitulo: dia == null ? 'Lista de pagos' : 'Lista de pagos del ${diaDePagoLargo(dia)}',
      titulo: p == null
          ? 'Pagos'
          : total == 0
          ? 'Ese día no le toca pago a ningún proveedor'
          : '${esManana ? 'Mañana puedes' : 'Puedes'} pagar ${p.sePuedenPagar} de $total',
      detalle: 'Revisado hoy contra lo que subió cada proveedor, el SAT y el padrón del REPSE. '
          'Cumple te recomienda; tú decides y registras el pago.',
      accion: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          OutlinedButton.icon(
            key: const Key('pagos-otro-dia'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              iconColor: Colors.white,
              side: const BorderSide(color: Colors.white),
            ),
            onPressed: _otroDia,
            icon: const Icon(Icons.event_outlined),
            label: const Text('Otro día'),
          ),
          FilledButton.icon(
            key: const Key('pagos-excel'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: ColoresDeCumple.verde,
              iconColor: ColoresDeCumple.verde,
            ),
            onPressed: total == 0 ? null : _excel,
            icon: const Icon(Icons.download_outlined),
            label: const Text('Descargar Excel'),
          ),
        ],
      ),
      abajo: p == null
          ? null
          : Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                CifraEnLaFranja(nombre: 'Puedes pagar', cifra: '${p.sePuedenPagar}'),
                if (p.conImportes)
                  CifraEnLaFranja(
                    key: const Key('pagos-por-pagar'),
                    nombre: 'Por pagar a los que sí',
                    cifra: dineroEnPantalla(p.porPagarLoQueSePuede, 'MXN'),
                  ),
                CifraEnLaFranja(nombre: 'Detenidos o no pagar', cifra: '${p.detenidos}'),
                CifraEnLaFranja(nombre: 'Marcados como pagados', cifra: '${p.marcados} de $total'),
                const CifraEnLaFranja(nombre: 'Se liberan solos', cifra: 'En cuanto suban'),
              ],
            ),
    );
  }

  Widget _cuerpo() {
    if (_fallo case final f?) {
      return RisegTarjeta(
        hijo: RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo cargar la lista de pagos',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
      );
    }

    final renglones = _pagos?.renglones ?? const <RenglonDePago>[];
    final marcable = widget.puedeMarcar && _yaPaso;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        RisegTarjeta(
          hijo: RisegTableBase<RenglonDePago>(
            key: const Key('pagos-lista'),
            loading: _cargando,
            rows: renglones,
            emptyState: const RisegEmptyState(
              icon: Icons.payments_outlined,
              title: 'Sin pagos ese día',
              message: 'Elige «Otro día» para ver otra lista.',
            ),
            columns: [
              if (marcable)
                RisegColumn(
                  label: '',
                  width: 56,
                  cellBuilder: (r) => Checkbox(
                    key: Key('pagos-elegir-${r.ligaId}'),
                    value: r.pagado != null || _elegidos.contains(r.ligaId),
                    onChanged: r.pagado != null
                        ? null
                        : (v) => setState(() => v == true ? _elegidos.add(r.ligaId) : _elegidos.remove(r.ligaId)),
                  ),
                ),
              RisegColumn(label: 'PROVEEDOR Y SERVICIO', cellBuilder: (r) => NombreYDetalle(r.proveedor, r.servicio)),
              RisegColumn(
                label: 'DOCUMENTOS',
                cellBuilder: (r) => Text(
                  r.documentos,
                  style: AppTypography.body.copyWith(
                    color: r.color == ColorDelSemaforo.rojo ? const Color(0xFFB42318) : null,
                  ),
                ),
              ),
              if (_pagos?.conImportes ?? false) ...[
                RisegColumn(
                  label: 'FACTURA',
                  width: 170,
                  cellBuilder: (r) => switch (r.facturas) {
                    null || [] => Text('Sin factura', style: AppTypography.body.copyWith(color: const Color(0xFFB42318))),
                    final l => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l.map((f) => f.nombre).join(', '), style: AppTypography.bodyStrong),
                        Text(
                          l.every((f) => f.verificada) ? 'Vigente en el SAT' : 'En revisión con el SAT',
                          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                        ),
                      ],
                    ),
                  },
                ),
                RisegColumn(
                  label: 'IMPORTE',
                  width: 150,
                  cellBuilder: (r) => Text(
                    r.porPagar == null ? '—' : dineroEnPantalla(r.porPagar!, 'MXN'),
                    key: Key('pagos-importe-de-${r.ligaId}'),
                    style: AppTypography.bodyStrong,
                  ),
                ),
              ],
              RisegColumn(
                label: '¿PAGAR?',
                width: 150,
                cellBuilder: (r) => Align(
                  alignment: Alignment.centerLeft,
                  child: InsigniaDelSemaforo(r.color, texto: r.detenido ? 'Detenido' : null),
                ),
              ),
              RisegColumn(
                label: 'PAGADO',
                width: 150,
                cellBuilder: (r) => Text(
                  switch (r.pagado) {
                    null => '—',
                    final p => [
                      p.conFaltantes ? 'Sí, con faltantes' : 'Sí',
                      if (p.importe case final i?) dineroEnPantalla(i, 'MXN'),
                      if (p.salioEl case final s?) 'el ${diaDePagoLargo(s)}',
                    ].join(' · '),
                  },
                  style: AppTypography.body,
                ),
              ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, c) {
            const libera = _Recuadro(
              icono: Icons.lock_open_outlined,
              titulo: 'Si suben lo que falta, se libera solo',
              texto: 'Te avisamos por correo en cuanto un pago detenido se libere. No tienes que hacer nada.',
            );
            final marcar = _Recuadro(
              icono: Icons.done_all,
              titulo: 'Después de pagar, márcalo aquí',
              texto: !widget.puedeMarcar
                  ? 'Pídele a quien administra Cumple el permiso para marcar pagos.'
                  : !_yaPaso
                  ? 'Se marca el día de pago o después: primero se paga.'
                  : 'Elige los que pagaste. Queda registrado quién pagó, cuándo y con qué documentos.',
              accion: marcable
                  ? RisegButton(
                      key: const Key('pagos-marcar'),
                      label: 'Marcar pagados',
                      onPressed: _elegidos.isEmpty ? null : _marcar,
                    )
                  : null,
            );
            if (c.maxWidth < 900) return Column(spacing: AppSpacing.md, children: [libera, marcar]);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [const Expanded(child: libera), Expanded(child: marcar)],
            );
          },
        ),
      ],
    );
  }
}

class _Recuadro extends StatelessWidget {
  const _Recuadro({required this.icono, required this.titulo, required this.texto, this.accion});

  final IconData icono;
  final String titulo;
  final String texto;
  final Widget? accion;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF7F1),
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: ColoresDeCumple.verde, width: 2),
    ),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        Icon(icono, color: ColoresDeCumple.verde, size: 28),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.bodyStrong),
              Text(texto, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
            ],
          ),
        ),
        if (accion case final a?) a,
      ],
    ),
  );
}

/// **UN TIEMPO EXTRA** (Personal 7C): la cobertura, el dinero pieza por pieza con su
/// movimiento en Finanzas, y lo que le ha pasado.
///
/// Sus egresos **sólo se corrigen o se cancelan desde aquí**: en Finanzas salen sin esos
/// botones.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/tiempos_extra_repositorio_http.dart';
import '../modelos/tiempo_extra.dart';
import 'dialogos_de_tiempo_extra.dart';
import 'piezas_de_personal.dart';
import 'piezas_de_tiempo_extra.dart';

class TiempoExtraWebScreen extends StatefulWidget {
  const TiempoExtraWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.tiempoExtraId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    this.alAbrirEgreso,
    super.key,
  });

  final TiemposExtraRepositorioHttp repositorio;
  final String empresaId;
  final String tiempoExtraId;
  final PermisosDeTiempoExtra permisos;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Nulo si no puede ver Finanzas: el folio se ve, sin enlace.
  final ValueChanged<String>? alAbrirEgreso;

  @override
  State<TiempoExtraWebScreen> createState() => _TiempoExtraState();
}

class _TiempoExtraState extends State<TiempoExtraWebScreen> {
  DetalleDeTiempoExtra? _detalle;
  List<EventoDeTiempoExtra>? _historial;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(TiempoExtraWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.tiempoExtraId != widget.tiempoExtraId || antes.empresaId != widget.empresaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.tiempoExtraId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.detalle(widget.empresaId, id);

    if (!mounted || id != widget.tiempoExtraId) return;

    leido.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.fila.id, d.fila.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historial(widget.empresaId, id);

    if (!mounted || id != widget.tiempoExtraId) return;

    // SIN HISTORIAL SE VE TODO LO DEMÁS: la tarjeta lo dice.
    // DEL MÁS RECIENTE AL PRIMERO, como dice la tarjeta: el motor los da en el orden en que pasaron.
    final enOrden = leido.when(ok: (h) => [...h], failure: (_) => <EventoDeTiempoExtra>[])
      ..sort((a, b) => (b.cuando ?? DateTime(0)).compareTo(a.cuando ?? DateTime(0)));
    setState(() => _historial = enOrden);
  }

  void _poner(DetalleDeTiempoExtra d) {
    setState(() {
      _detalle = d;
      _historial = null;
    });
    _leerHistorial(d.fila.id);
  }

  DondeTiempoExtra? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  Future<void> _corregir() async {
    final donde = _donde;
    if (donde == null) return;

    final hecho = await mostrarCorregirTiempoExtra(context, donde: donde, tiempoExtra: _detalle!);

    if (!mounted) return;
    // TAMBIÉN SI SE SALIÓ: pudo rechazarse porque alguien más lo movió.
    if (hecho == null) return _cargar();

    _poner(hecho);
    RisegFeedback.showSuccess(context, 'El tiempo extra quedó corregido.');
  }

  Future<void> _cancelar() async {
    final donde = _donde;
    if (donde == null) return;

    final hecho = await mostrarCancelarTiempoExtra(context, donde: donde, tiempoExtra: _detalle!);

    if (!mounted) return;
    if (hecho == null) return _cargar();

    _poner(hecho);
    RisegFeedback.showSuccess(context, 'El tiempo extra quedó cancelado.');
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_detalle, _fallo)) {
      (final d?, _) => _contenido(d),
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo abrir el tiempo extra',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Ya no está en esta empresa.'
            : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Tiempos extra', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeTiempoExtra d) {
    final tarjetas = [_cobertura(d), _dinero(d)];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('tiempo-extra-volver'),
              onPressed: widget.alVolver,
              icon: const Icon(Icons.chevron_left, size: 18),
              label: const Text('Tiempos extra'),
            ),
          ),
          _portada(d),
          if (d.cancelacion case final c?)
            CajaDeAviso(
              key: const Key('tiempo-extra-cancelado'),
              mensaje: [
                'Se canceló',
                if (c.cuando case final x?) ' el ${fechaCorta(x)}',
                if (c.quien case final q?) ' · $q',
                ': ${c.motivo}',
              ].join(),
            ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 980
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.md,
                    children: tarjetas,
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.md,
                    children: [for (final t in tarjetas) Expanded(child: t)],
                  ),
          ),
          _historialDe(),
        ],
      ),
    );
  }

  Widget _portada(DetalleDeTiempoExtra d) {
    final f = d.fila;
    final puede = widget.guardia != null && !d.cancelado;

    return PortadaAzul(
      key: const Key('tiempo-extra-portada'),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.md,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              RotuloClaro('Tiempo extra · ${fechaDeNegocioCorta(f.fecha)}'),
              Text(f.folio, style: AppTypography.heading1.copyWith(color: Colors.white)),
              TextoClaro(
                [
                  f.servicio.nombre,
                  if (f.turno.nombre.isNotEmpty) f.turno.nombre,
                  if (d.registradoPor case final r?) 'registrado por $r',
                ].join(' · '),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  PildoraClara(
                    d.cancelado ? 'Cancelado' : 'Registrado',
                    icono: d.cancelado ? Icons.block : Icons.check_circle_outline,
                    buena: !d.cancelado,
                  ),
                  PildoraClara(
                    'Total ${importeEnPantalla(f.totalMenores, f.moneda)}',
                    icono: Icons.payments_outlined,
                  ),
                ],
              ),
            ],
          ),
          if (puede)
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                if (widget.permisos.corregir)
                  BotonDePortada(
                    key: const Key('tiempo-extra-corregir'),
                    texto: 'Corregir',
                    icono: Icons.edit_outlined,
                    alPulsar: _corregir,
                  ),
                if (widget.permisos.cancelar)
                  BotonDePortada(
                    key: const Key('tiempo-extra-cancelar'),
                    texto: 'Cancelar',
                    contorno: true,
                    alPulsar: _cancelar,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _cobertura(DetalleDeTiempoExtra d) {
    final f = d.fila;
    final colors = context.colors;

    Widget persona(String rotulo, PersonaDelTurno p, String? debajo, {bool verde = false}) =>
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: verde ? colors.successBg : colors.surfaceSunken,
            borderRadius: AppRadius.mdRadius,
          ),
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              InicialesRedondas(id: p.empleadoId ?? p.nombre, nombre: p.nombre, lado: 38),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rotulo,
                      style: AppTypography.caption.copyWith(
                        color: verde ? colors.success : colors.textMuted,
                      ),
                    ),
                    Text(p.nombre, style: AppTypography.bodyStrong),
                    if (debajo case final x?)
                      Text(x, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
        );

    final cubre = persona(
      'Lo cubrió',
      f.cubre,
      f.cubreEsExterno
          ? 'Alguien de fuera'
          : [if (f.cubre.numero case final n?) 'No. $n'].join(),
      verde: true,
    );

    return TarjetaConIcono(
      key: const Key('tiempo-extra-cobertura'),
      icono: Icons.swap_horiz,
      titulo: 'La cobertura',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          if (f.origen == OrigenDeTiempoExtra.ausencia && f.ausente != null) ...[
            persona(
              ['Faltó', if (f.motivoDeFalta case final m?) m.nombre.toLowerCase()].join(' · '),
              f.ausente!,
              f.ausente!.numero == null ? null : 'No. ${f.ausente!.numero}',
            ),
            Center(child: Icon(Icons.arrow_downward, color: colors.textMuted)),
          ],
          cubre,
          DatosEnDosColumnas([
            (nombre: 'Servicio', valor: f.servicio.completo),
            (nombre: 'Turno', valor: f.turno.nombre.isEmpty ? '—' : f.turno.nombre),
            (
              nombre: 'Origen',
              valor: switch (f.origen) {
                OrigenDeTiempoExtra.ausencia => 'Faltó alguien',
                OrigenDeTiempoExtra.vacante =>
                  'Vacante${f.vacante == null ? '' : ' · ${f.vacante!.enPantalla}'}',
                OrigenDeTiempoExtra.otro =>
                  'Otro motivo${f.notaDelOrigen == null ? '' : ' · ${f.notaDelOrigen}'}',
              },
            ),
            (nombre: 'Fecha', valor: fechaDeNegocioCorta(f.fecha)),
            (nombre: 'Observaciones', valor: d.notas ?? '—'),
          ]),
        ],
      ),
    );
  }

  Widget _dinero(DetalleDeTiempoExtra d) {
    final colors = context.colors;
    final moneda = d.fila.moneda;

    Widget renglon(PiezaDeDinero p, {required bool esPago}) {
      final folio = p.egresoFolio;
      final abrir = widget.alAbrirEgreso;

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            IconoDeDinero(
              iconoDePieza(p, esPago: esPago),
              tono: p.conTarjeta ? TonoDeDinero.naranja : TonoDeDinero.azul,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(esPago ? 'Pago del turno' : 'Costo: ${p.concepto}', style: AppTypography.bodyStrong),
                  Text(
                    comoSePago(p),
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  importeEnPantalla(p.importeMenores, moneda),
                  style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                ),
                switch ((folio, p.egresoId, abrir)) {
                  (final f?, final id?, final a?) => InkWell(
                    key: Key('tiempo-extra-egreso-$id'),
                    onTap: () => a(id),
                    child: Text(
                      f,
                      style: AppTypography.caption.copyWith(
                        color: colors.accentText,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                  (final f?, _, _) => Text(
                    f,
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                  _ => Text(
                    p.conTarjeta ? 'Cargo en tarjeta' : '',
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                },
              ],
            ),
          ],
        ),
      );
    }

    return TarjetaConIcono(
      key: const Key('tiempo-extra-dinero'),
      icono: Icons.payments_outlined,
      titulo: 'El dinero',
      subtitulo: 'Cada pieza con su movimiento en Finanzas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          renglon(d.pago, esPago: true),
          for (final c in d.costos) ...[const Divider(height: 1), renglon(c, esPago: false)],
          const Divider(height: AppSpacing.lg),
          Row(
            children: [
              const Expanded(child: Text('Total', style: AppTypography.heading3)),
              Text(
                importeEnPantalla(d.fila.totalMenores, moneda),
                key: const Key('tiempo-extra-detalle-total'),
                style: AppTypography.heading3.copyWith(fontFeatures: AppTypography.dataFeatures),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const NotaConCandado('Estos movimientos sólo se corrigen o cancelan desde aquí.'),
        ],
      ),
    );
  }

  Widget _historialDe() {
    final colors = context.colors;
    final historial = _historial;

    return TarjetaConIcono(
      key: const Key('tiempo-extra-historial'),
      icono: Icons.history,
      titulo: 'Historial',
      subtitulo: 'Lo que le ha pasado, del más reciente al primero',
      child: switch (historial) {
        null => const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Center(child: CircularProgressIndicator()),
        ),
        [] => Text(
          'Todavía no hay nada que contar.',
          style: AppTypography.body.copyWith(color: colors.textMuted),
        ),
        final h => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in h)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.sm,
                  children: [
                    Icon(
                      switch (e.tipo) {
                        'cancelado' => Icons.block,
                        'corregido' => Icons.edit_outlined,
                        _ => Icons.add_circle_outline,
                      },
                      size: 20,
                      color: e.tipo == 'cancelado' ? colors.error : colors.accentText,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              e.nombre,
                              if (e.quien case final q?) 'por $q',
                            ].join(' '),
                            style: AppTypography.bodyStrong,
                          ),
                          for (final c in e.cambios)
                            Text(
                              '${c.que}: ${c.antes ?? '—'} → ${c.despues ?? '—'}',
                              style: AppTypography.caption,
                            ),
                          if (e.motivo case final m?)
                            Text(
                              'Motivo: $m',
                              style: AppTypography.caption.copyWith(color: colors.textMuted),
                            ),
                        ],
                      ),
                    ),
                    if (e.cuando case final c?)
                      Text(
                        fechaYHora(c),
                        style: AppTypography.caption.copyWith(color: colors.textMuted),
                      ),
                  ],
                ),
              ),
          ],
        ),
      },
    );
  }
}

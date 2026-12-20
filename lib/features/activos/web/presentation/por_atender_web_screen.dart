/// **POR ATENDER** (9B, p9a-6): lo que vence o ya toca servicio, los resguardos que no se han
/// firmado y lo que no se ha devuelto.
///
/// Verlo pide `PermisoCompany.vehiculosVer`, el de la pestaña. Renovar, registrar el servicio y subir el
/// firmado piden `PermisoCompany.vehiculosOperar`; sin él, cada renglón sólo abre su activo.
library;

import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/activos_repositorio_http.dart';
import '../modelos/activo.dart';
import 'dialogos_de_activo.dart';
import 'piezas_de_activo.dart';
import 'tablas_de_servicio.dart' show TablaSencilla;

class PorAtenderWebScreen extends StatefulWidget {
  const PorAtenderWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrir,
    this.elegir = elegirArchivo,
    super.key,
  });

  final ActivosRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeActivos permisos;
  final GuardiaDeSalida? guardia;

  /// Abre el expediente de un activo.
  final ValueChanged<String> alAbrir;
  final SelectorDeArchivo elegir;

  @override
  State<PorAtenderWebScreen> createState() => _PorAtenderState();
}

class _PorAtenderState extends State<PorAtenderWebScreen> {
  PorAtender? _datos;
  Failure? _fallo;
  bool _cargando = true;

  /// Nulo: todo.
  ClaseDePendiente? _clase;

  /// El renglón que se está atendiendo.
  int? _ocupado;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(PorAtenderWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _datos = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leido = await widget.repositorio.porAtender(widget.empresaId);

    if (!mounted) return;

    setState(() {
      _cargando = false;
      leido.when(ok: (d) => _datos = d, failure: (f) => _fallo = f);
    });
  }

  DondeActivo? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  /// Lee el activo, abre su cuadro y, si quedó, vuelve a leer lo pendiente.
  Future<void> _conElActivo(
    int i,
    PendienteDeActivo p,
    Future<DetalleDeActivo?> Function(DondeActivo donde, DetalleDeActivo d) abrir,
    String exito,
  ) async {
    final donde = _donde;
    if (donde == null) return;

    setState(() => _ocupado = i);
    final leido = await widget.repositorio.detalle(widget.empresaId, p.activoId);
    if (!mounted) return;
    setState(() => _ocupado = null);

    final d = leido.when(ok: (x) => x, failure: (f) {
      RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f));
      return null;
    });
    if (d == null) return;

    final hecho = await abrir(donde, d);
    if (!mounted || hecho == null) return;

    RisegFeedback.showSuccess(context, exito);
    _cargar();
  }

  void _renovar(int i, PendienteDeActivo p) => _conElActivo(i, p, (donde, d) async {
    final v = d.vencimientos.where((x) => x.id == p.vencimientoId).firstOrNull;
    if (v == null || !v.vigente) {
      RisegFeedback.showError(context, 'Ese vencimiento ya cambió. Se vuelve a leer.');
      _cargar();
      return null;
    }

    return mostrarVencimientoDeActivo(context, donde: donde, activo: d, renueva: v);
  }, 'Quedó renovado.');

  void _registrarServicio(int i, PendienteDeActivo p) => _conElActivo(
    i,
    p,
    (donde, d) => mostrarGastoDeActivo(context, donde: donde, activo: d, clase: ClaseDeGasto.servicio, elegir: widget.elegir),
    'Quedó el servicio: ya está en Finanzas.',
  );

  /// 9C: la recarga o la renta de una línea.
  void _registrarRecarga(int i, PendienteDeActivo p) => _conElActivo(
    i,
    p,
    (donde, d) => mostrarGastoDeActivo(
      context,
      donde: donde,
      activo: d,
      clase: d.linea?.plan.gasto ?? ClaseDeGasto.recarga,
      elegir: widget.elegir,
    ),
    'Quedó registrada: ya está en Finanzas.',
  );

  Future<void> _subirFirmado(int i, PendienteDeActivo p) async {
    final id = p.resguardoId;
    final archivo = await widget.elegir(const ['pdf', 'png', 'jpg', 'jpeg']);
    if (id == null || archivo == null || !mounted) return;

    setState(() => _ocupado = i);
    final Result<Resguardo> r = await widget.repositorio.subirFirmado(widget.empresaId, id, archivo);
    if (!mounted) return;
    setState(() => _ocupado = null);

    r.when(
      ok: (_) {
        RisegFeedback.showSuccess(context, 'Se subió el resguardo firmado.');
        _cargar();
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_datos, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo leer lo que hay por atender',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final d?, _) => Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                _portada(d),
                _pastillas(d),
                _tabla(d),
                Text(
                  'Cada tipo dice con cuántos días avisa (pestaña «Tipos»). El servicio avisa también cuando falta '
                  'una décima parte de los km o las horas. Al renovar, el anterior queda en el historial con su '
                  'documento.',
                  style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                ),
              ],
            ),
          ),
          if (_cargando) const LinearProgressIndicator(),
        ],
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _portada(PorAtender d) {
    final vidrios = [
      Vidrio(
        'Vencido',
        key: const Key('por-atender-vencido'),
        valor: '${d.vencidos}',
        nota: d.vencidos == 0 ? 'nada se ha pasado' : 'ya se pasó: atiéndelo primero',
        grande: true,
      ),
      Vidrio(
        'En los próximos días',
        key: const Key('por-atender-pronto'),
        valor: '${d.pronto}',
        nota: '${cuantosDe(d.prontoVencimientos, 'vencimiento', 'vencimientos')} · '
            '${cuantosDe(d.prontoServicios, 'servicio', 'servicios')}'
            '${d.prontoRecargas == 0 ? '' : ' · ${cuantosDe(d.prontoRecargas, 'recarga', 'recargas')}'}',
        grande: true,
      ),
      Vidrio(
        'Resguardos sin firmar',
        key: const Key('por-atender-resguardos'),
        valor: '${d.resguardosSinFirmar}',
        nota: 'entregados hace más de 3 días',
        grande: true,
      ),
      Vidrio(
        'Sin devolver',
        key: const Key('por-atender-sin-devolver'),
        valor: '${d.sinDevolver}',
        nota: 'de alguien que ya se fue',
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('por-atender-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          const RotuloClaro('Por atender'),
          Text('Lo que vence o toca servicio', style: AppTypography.heading2.copyWith(color: Colors.white)),
          const TextoClaro('Seguros, verificaciones, garantías, servicios, resguardos y lo que no se ha devuelto.'),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  Widget _pastillas(PorAtender d) {
    int cuantos(ClaseDePendiente c) => d.renglones.where((r) => r.clase == c).length;

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        Pastilla(
          key: const Key('por-atender-todo'),
          texto: 'Todo (${d.renglones.length})',
          elegida: _clase == null,
          alPulsar: () => setState(() => _clase = null),
        ),
        for (final c in ClaseDePendiente.values)
          Pastilla(
            key: Key('por-atender-${c.codigo}'),
            texto: '${c.nombre} (${cuantos(c)})',
            elegida: _clase == c,
            alPulsar: () => setState(() => _clase = c),
          ),
      ],
    );
  }

  Widget _tabla(PorAtender d) {
    final colors = context.colors;
    final opera = widget.permisos.operar && widget.guardia != null;
    final renglones = [
      for (final (i, r) in d.renglones.indexed)
        if (_clase == null || r.clase == _clase) (i, r),
    ];

    Widget accion(int i, PendienteDeActivo r) {
      if (_ocupado == i) {
        return const SizedBox(
          width: 150,
          child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))),
        );
      }

      final (texto, alPulsar) = switch (r.clase) {
        ClaseDePendiente.vencimiento when opera && r.vencimientoId != null => ('Renovar', () => _renovar(i, r)),
        ClaseDePendiente.servicio when opera => ('Registrar servicio', () => _registrarServicio(i, r)),
        ClaseDePendiente.recarga when opera => ('Registrar ${r.titulo.toLowerCase()}', () => _registrarRecarga(i, r)),
        ClaseDePendiente.resguardo when opera && r.resguardoId != null => ('Subir firmado', () => _subirFirmado(i, r)),
        ClaseDePendiente.sinDevolver when opera => ('Resolver', () => widget.alAbrir(r.activoId)),
        _ => ('Ver', () => widget.alAbrir(r.activoId)),
      };

      return SizedBox(
        width: 150,
        child: Align(
          alignment: Alignment.centerRight,
          child: TextButton(key: Key('por-atender-accion-$i'), onPressed: _ocupado == null ? alPulsar : null, child: Text(texto)),
        ),
      );
    }

    Color tono(PendienteDeActivo r) => switch (r) {
      PendienteDeActivo(vencido: true) => colors.error,
      PendienteDeActivo(clase: ClaseDePendiente.vencimiento || ClaseDePendiente.servicio || ClaseDePendiente.recarga) =>
        colors.warning,
      _ => colors.textMuted,
    };

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: d.nadaPendiente
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  Icon(Icons.check_circle_outline, color: colors.success),
                  const Expanded(
                    child: Text(
                      'Todo al día: nada vence pronto, ningún servicio toca y no hay resguardos pendientes.',
                      style: AppTypography.body,
                    ),
                  ),
                ],
              ),
            )
          : TablaSencilla(
              columnas: const [('Qué', 5), ('Activo', 4), ('Cuándo', 3)],
              vacia: 'Nada de esto por ahora.',
              filas: [
                for (final (i, r) in renglones)
                  [
                    Row(
                      spacing: AppSpacing.sm,
                      children: [
                        Etiqueta(
                          r.clase.nombre,
                          tono: r.vencido ? TonoDeEtiqueta.rojo : TonoDeEtiqueta.ambar,
                        ),
                        Expanded(child: ArribaYAbajo(r.titulo, [r.detalle, r.extra].nonNulls.join(' · '))),
                      ],
                    ),
                    InkWell(
                      key: Key('por-atender-activo-$i'),
                      onTap: () => widget.alAbrir(r.activoId),
                      child: Row(
                        spacing: AppSpacing.sm,
                        children: [
                          IconoDeActivo(r.familia, lado: 30),
                          Expanded(
                            child: ArribaYAbajo(
                              '${r.folio} · ${r.nombre}',
                              r.quienLoTiene == null ? null : 'lo tiene ${r.quienLoTiene}',
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (r.dia case final dia?) Text(diaDeActivo(dia), style: AppTypography.body),
                        Text(r.cuanto, style: AppTypography.caption.copyWith(color: tono(r))),
                      ],
                    ),
                    accion(i, r),
                  ],
              ],
            ),
    );
  }
}

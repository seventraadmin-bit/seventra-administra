import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/campana.dart';
import 'piezas_de_cumple.dart';

/// **MIS CORREOS DE CUMPLE** (CU-9B), en Configuración: qué correos de Cumple le llegan a quien
/// tiene la sesión. Cada uno es suyo: nadie ve ni cambia los de otro.
///
/// Un correo al día a la hora del resumen con lo de Cumple; lo urgente (un pago detenido) sale
/// al momento. Cada interruptor **se guarda al cambiarlo**, sin botón de guardar; si falla,
/// vuelve a como estaba. Al Maestro, «se detuvo un pago» siempre le llega y no se apaga.
class MisCorreosCumpleScreen extends StatefulWidget {
  const MisCorreosCumpleScreen({required this.repositorio, required this.empresaId, super.key});

  final CumpleRepositorioHttp repositorio;
  final String empresaId;

  @override
  State<MisCorreosCumpleScreen> createState() => _MisCorreosCumpleScreenState();
}

class _MisCorreosCumpleScreenState extends State<MisCorreosCumpleScreen> {
  MisCorreosDeCumple? _correos;
  Failure? _fallo;
  bool _cargando = true;
  final Set<String> _guardando = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(MisCorreosCumpleScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.misCorreos(widget.empresaId);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: (c) => _correos = c, failure: (f) => _fallo = f);
    });
  }

  void _poner(String codigo, bool prendido) {
    final c = _correos;
    if (c == null) return;
    _correos = MisCorreosDeCumple(
      hora: c.hora,
      esMaestro: c.esMaestro,
      grupos: [for (final g in c.grupos) g.codigo == codigo ? g.conPrendido(prendido) : g],
    );
  }

  Future<void> _cambiar(CorreoDeCumple g, bool prendido) async {
    if (g.fijo || _guardando.contains(g.codigo)) return;
    setState(() {
      _guardando.add(g.codigo);
      _poner(g.codigo, prendido);
    });
    final r = await widget.repositorio.cambiarCorreo(widget.empresaId, g.codigo, prendido: prendido);
    if (!mounted) return;
    setState(() {
      _guardando.remove(g.codigo);
      r.when(ok: (_) {}, failure: (_) => _poner(g.codigo, !prendido));
    });
    r.when(
      ok: (_) => RisegFeedback.showSuccess(
        context,
        prendido ? 'Listo: te llegará «${g.nombre}».' : 'Listo: ya no te llegará «${g.nombre}».',
      ),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            FranjaDeCumple(
              titulo: 'Mis correos de Cumple',
              detalle: 'Te llega un correo al día a las ${_correos?.hora ?? '07:00'} con lo de Cumple. '
                  'Lo urgente, al momento. Elige cuáles quieres recibir; sólo cambia para ti.',
            ),
            ..._cuerpo(),
          ],
        ),
      ),
    ),
  );

  List<Widget> _cuerpo() {
    if (_fallo case final f?) {
      return [
        RisegTarjeta(
          hijo: RisegEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'No se pudieron cargar tus correos',
            message: MensajesHumanos.deEmpresa(f),
            primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
          ),
        ),
      ];
    }
    final c = _correos;
    if (_cargando && c == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(child: CircularProgressIndicator(color: ColoresDeCumple.verde)),
        ),
      ];
    }
    if (c == null) return const [];

    final cliente = [for (final g in c.grupos) if (g.lado == 'cliente') g];
    final proveedor = [for (final g in c.grupos) if (g.lado == 'proveedor') g];

    return [
      if (cliente.isNotEmpty) _bloque('Como cliente', 'De los proveedores que te entregan documentos.', cliente),
      if (proveedor.isNotEmpty) _bloque('Como proveedor', 'De lo que te piden tus clientes.', proveedor),
    ];
  }

  Widget _bloque(String titulo, String detalle, List<CorreoDeCumple> grupos) => RisegTarjeta(
    key: Key('correos-${titulo == 'Como cliente' ? 'cliente' : 'proveedor'}'),
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(titulo, style: AppTypography.heading3),
        const SizedBox(height: AppSpacing.xxs),
        Text(detalle, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
        const SizedBox(height: AppSpacing.sm),
        for (final (i, g) in grupos.indexed) ...[
          if (i > 0) Divider(height: 1, color: context.colors.borderSubtle),
          _renglon(g),
        ],
      ],
    ),
  );

  Widget _renglon(CorreoDeCumple g) {
    final colors = context.colors;
    return Padding(
      key: Key('correo-${g.codigo}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Row(
                  spacing: AppSpacing.xs,
                  children: [
                    Flexible(child: Text(g.nombre, style: AppTypography.bodyStrong)),
                    _Etiqueta(texto: g.alMomento ? 'Al momento' : 'En el correo del día', urgente: g.alMomento),
                  ],
                ),
                if (g.descripcion.isNotEmpty)
                  Text(g.descripcion, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                if (g.fijo)
                  Text(
                    'Como Maestro, éste siempre te llega.',
                    style: AppTypography.caption.copyWith(color: ColoresDeCumple.verde, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Switch(
            key: Key('interruptor-${g.codigo}'),
            value: g.fijo || g.prendido,
            onChanged: g.fijo || _guardando.contains(g.codigo) ? null : (v) => _cambiar(g, v),
            // ⚠️ COLORES PUESTOS A MANO: sin ellos el interruptor toma el azul de Administra.
            activeTrackColor: ColoresDeCumple.verde,
            inactiveTrackColor: colors.borderSubtle,
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
            thumbColor: WidgetStateProperty.resolveWith((_) => Colors.white),
            trackColor: WidgetStateProperty.resolveWith((s) {
              if (g.fijo) return ColoresDeCumple.verdeClaro.withValues(alpha: 0.55);
              return s.contains(WidgetState.selected) ? ColoresDeCumple.verde : colors.borderSubtle;
            }),
          ),
        ],
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta({required this.texto, required this.urgente});

  final String texto;
  final bool urgente;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: urgente ? const Color(0xFFFDECEC) : ColoresDeCumple.verdeSuave,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      texto,
      style: AppTypography.caption.copyWith(
        color: urgente ? const Color(0xFFB42318) : ColoresDeCumple.verde,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

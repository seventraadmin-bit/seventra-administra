import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/contratos_repositorio_http.dart';
import '../modelos/contrato_por_atender.dart';
import 'que_pasa_con_el_contrato.dart';

/// Los grupos de la lista.
enum GrupoPorAtender {
  todos('Todos', null),
  vencidos('Vencidos', {MotivoDeAtencion.operaSinContrato}),
  porVencer('Por vencer', {MotivoDeAtencion.porVencer}),
  avisar('Avisar al cliente', {
    MotivoDeAtencion.avisarAlCliente,
    MotivoDeAtencion.plazoDeAvisoPasado,
  });

  const GrupoPorAtender(this.nombre, this.motivos);

  final String nombre;

  /// Nulo es «sin filtrar».
  final Set<MotivoDeAtencion>? motivos;

  bool incluye(ContratoPorAtender c) =>
      motivos == null || motivos!.contains(c.motivo);
}

/// **CONTRATOS POR ATENDER**, de todos los clientes: a donde lleva «Ver todos» de la campana.
///
/// Aprobada por el dueño el 15 de diciembre de 2026. 🚫 **No es un listado de contratos:**
/// salen sólo los que piden algo, y uno deja de salir cuando se resuelve. El contrato se
/// sigue administrando desde su cliente, y por eso cada renglón lleva allá.
///
/// Los grupos se filtran aquí y no en el servidor porque la respuesta **llega entera**: no
/// pagina, y son los pocos que piden algo.
class ContratosPorAtenderWebScreen extends StatefulWidget {
  const ContratosPorAtenderWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.alAbrirCliente,
    this.hoy = DiaDeNegocio.hoy,
    super.key,
  });

  final ContratosRepositorioHttp repositorio;
  final String empresaId;

  /// Abre los contratos de ese cliente. La pantalla pide; quien navega es el portón.
  final void Function(String clienteId) alAbrirCliente;

  final DiaDeNegocio Function() hoy;

  @override
  State<ContratosPorAtenderWebScreen> createState() =>
      _ContratosPorAtenderWebScreenState();
}

class _ContratosPorAtenderWebScreenState
    extends State<ContratosPorAtenderWebScreen> {
  List<ContratoPorAtender>? _contratos;
  Failure? _fallo;
  bool _cargando = true;
  GrupoPorAtender _grupo = GrupoPorAtender.todos;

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

    final resultado = await widget.repositorio.porAtender(
      empresaId: widget.empresaId,
    );

    if (!mounted) return;

    setState(() {
      _cargando = false;
      resultado.when(
        ok: (lista) => _contratos = lista,
        failure: (f) => _fallo = f,
      );
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surface,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const RisegSectionHeader(
              title: 'Contratos por atender',
              description:
                  'De todos tus clientes. Uno sale de aquí cuando se resuelve, no por '
                  'haberlo visto.',
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final g in GrupoPorAtender.values)
                  ChoiceChip(
                    label: Text(g.nombre),
                    selected: _grupo == g,
                    onSelected: (_) => setState(() => _grupo = g),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(child: _cuerpo(context)),
          ],
        ),
      ),
    ),
  );

  Widget _cuerpo(BuildContext context) {
    if (_fallo case final f?) {
      return RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron cargar los contratos',
        message: f.message,
        primaryAction: RisegButton(
          label: 'Intentar de nuevo',
          onPressed: _cargar,
        ),
      );
    }

    final colors = context.colors;
    final hoy = widget.hoy();

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.borderSubtle),
        borderRadius: AppRadius.lgRadius,
      ),
      clipBehavior: Clip.antiAlias,
      child: RisegTableBase<ContratoPorAtender>(
        loading: _cargando,
        rows: [
          for (final c in _contratos ?? const <ContratoPorAtender>[])
            if (_grupo.incluye(c)) c,
        ],
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm + AppSpacing.xxs,
        onRowTap: (c) => widget.alAbrirCliente(c.contrato.clienteId),
        emptyState: _vacio(),
        columns: [
          RisegColumn(
            label: 'Contrato',
            width: 130,
            cellBuilder: (c) => Text(
              c.contrato.codigo,
              style: AppTypography.body.copyWith(color: colors.accent),
            ),
          ),
          RisegColumn(
            label: 'Cliente',
            cellBuilder: (c) => Text(
              c.cliente,
              style: AppTypography.bodyStrong,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          RisegColumn(
            label: 'Qué pasa',
            // LA FRASE MÁS LARGA TIENE QUE CABER ENTERA: cortada, pierde la fecha.
            width: 400,
            cellBuilder: (c) {
              final aviso = quePasaConElContrato(c, hoy: hoy);

              return Align(
                alignment: Alignment.centerLeft,
                child: RisegStatusBadge(label: aviso.texto, tone: aviso.tono),
              );
            },
          ),
          RisegColumn(
            label: 'Vence',
            width: 120,
            cellBuilder: (c) => _dia(c.contrato.finEfectivo),
          ),
          RisegColumn(
            label: 'Avisar antes del',
            width: 140,
            // YA TERMINADO NO HAY NADA QUE AVISAR: el plazo sale del último día pactado, y
            // uno terminado antes enseñaba una fecha posterior a su propio fin.
            cellBuilder: (c) => _dia(
              c.motivo == MotivoDeAtencion.operaSinContrato
                  ? null
                  : c.contrato.fechaDeAviso,
            ),
          ),
          RisegColumn(
            label: 'Servicios',
            width: 90,
            alignment: TextAlign.right,
            cellBuilder: (c) =>
                Text('${c.servicios}', textAlign: TextAlign.right),
          ),
        ],
      ),
    );
  }

  Widget _dia(DiaDeNegocio? dia) =>
      Text(dia == null ? '—' : fechaDeNegocioCorta(dia));

  Widget _vacio() => _grupo == GrupoPorAtender.todos
      ? const RisegEmptyState(
          icon: Icons.event_available_outlined,
          title: 'Nada por atender',
          message: 'Ningún contrato pide algo por ahora.',
        )
      : RisegEmptyState(
          icon: Icons.event_available_outlined,
          title: 'Nada en «${_grupo.nombre}»',
          message: 'Los demás contratos por atender están en «Todos».',
        );
}

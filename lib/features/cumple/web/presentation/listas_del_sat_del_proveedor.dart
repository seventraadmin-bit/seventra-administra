import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/listas_del_sat.dart';
import '../modelos/repse.dart';
import 'piezas_de_cumple.dart';
import 'repse_del_proveedor.dart';

/// **REVISADO EN LAS LISTAS DEL SAT** (CU-7A, pantalla B), del lado del cliente, dentro de la
/// ficha del proveedor: la 69-B, la 69-B Bis y las del artículo 69, con la fecha de cada lista.
///
/// En la 69-B, definitivo detiene el pago y presunto es amarillo; las otras sólo avisan.
///
/// CU-7B (imagen B aprobada): arriba, el REPSE según el padrón de la Secretaría del Trabajo y la
/// actividad con la que presta ESTE servicio. La tarjeta se llama «Revisado en las fuentes oficiales».
class ListasDelSatDelProveedor extends StatefulWidget {
  const ListasDelSatDelProveedor({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;

  @override
  State<ListasDelSatDelProveedor> createState() => _ListasDelSatDelProveedorState();
}

class _ListasDelSatDelProveedorState extends State<ListasDelSatDelProveedor> {
  List<ListaDelSat>? _listas;
  RepseDelProveedor? _repse;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);
    final r = await widget.repositorio.listasDelSat(widget.empresaId, widget.ligaId);
    final repse = await widget.repositorio.repseDelProveedor(widget.empresaId, widget.ligaId);
    if (!mounted) return;
    setState(() {
      r.when(ok: (l) => _listas = l, failure: (f) => _fallo = f);
      // Sin REPSE la tarjeta sigue con las listas; el renglón lo dice.
      _repse = repse.when(ok: (x) => x, failure: (_) => null);
    });
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: RisegTarjeta(
      key: const Key('cumple-listas-del-sat'),
      titulo: 'Revisado en las fuentes oficiales',
      hijo: switch ((_fallo, _listas)) {
        (final Failure f, _) => RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudieron cargar las listas del SAT',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
        (_, null) => const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
        (_, final List<ListaDelSat> listas) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Text(
              'Cumple consulta el padrón del REPSE y cruza el RFC del proveedor con las listas públicas del SAT '
              'en cuanto cambian.',
              style: AppTypography.body.copyWith(color: context.colors.textMuted),
            ),
            RenglonDelRepse(repse: _repse),
            for (final l in listas) _Renglon(l),
          ],
        ),
      },
    ),
  );
}

class _Renglon extends StatelessWidget {
  const _Renglon(this.l);

  final ListaDelSat l;

  @override
  Widget build(BuildContext context) {
    final (etiqueta, tono, detalle) = switch (l) {
      ListaDelSat(sinRevisar: true) => ('Sin revisar', RisegStatusTone.neutral, 'Todavía no se ha bajado esta lista.'),
      ListaDelSat(aparece: false) => ('No aparece', RisegStatusTone.success, null),
      ListaDelSat(efecto: 'rojo') => (
        l.situacion ?? 'Definitivo',
        RisegStatusTone.error,
        'Definitivo: sus facturas no tienen efecto. Detiene el pago.',
      ),
      ListaDelSat(efecto: 'amarillo') => (
        l.situacion ?? 'Presunto',
        RisegStatusTone.warning,
        'Presunto: si queda definitivo, sus facturas no tendrán efecto y habrá 30 días para corregir. '
            'No detiene el pago.',
      ),
      _ => (l.situacion ?? 'Aparece', RisegStatusTone.warning, 'Aviso: no detiene el pago.'),
    };
    final cuando = [
      if (l.actualizadaAl case final f?) 'Lista al ${fechaCorta(f)}',
      if (l.revisada case final r?) 'revisada el ${fechaCorta(r)}',
    ].join(' · ');

    return Container(
      key: Key('cumple-lista-${l.tipo}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: context.colors.borderSubtle))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          Expanded(
            flex: 3,
            child: NombreYDetalle(l.nombre, l.queEs),
          ),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                RisegStatusBadge(label: etiqueta, tone: tono),
                if (detalle != null)
                  Text(detalle, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
              ],
            ),
          ),
          SizedBox(
            width: 190,
            child: Text(cuando, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
          ),
        ],
      ),
    );
  }
}

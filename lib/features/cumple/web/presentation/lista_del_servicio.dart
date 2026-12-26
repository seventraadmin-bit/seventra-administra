import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/contrato.dart';
import '../modelos/documentos.dart' show MesDeCumple;
import 'piezas_de_cumple.dart';

const _ambar = Color(0xFF8A6100);
const _ambarFondo = Color(0xFFFFF5E0);
const _ambarBorde = Color(0xFFF1D9A6);

/// **LA LISTA DE TRABAJADORES DEL SERVICIO** (CU-8B), del lado del proveedor, en «Este mes»:
/// ya no se sube. Cumple la arma con el personal del servicio del mes y el proveedor la confirma
/// con un botón. Si el personal cambia después, se confirma de nuevo.
class ListaDelServicio extends StatefulWidget {
  const ListaDelServicio({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    required this.periodo,
    this.puedeConfirmar = true,
    this.alCambiar,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;

  /// `yyyy-MM`.
  final String periodo;

  /// Falso si el cliente tiene Cumple en pausa.
  final bool puedeConfirmar;

  /// Al confirmar: el documento queda listo y el mes cambia.
  final VoidCallback? alCambiar;

  @override
  State<ListaDelServicio> createState() => _ListaDelServicioState();
}

class _ListaDelServicioState extends State<ListaDelServicio> {
  ListaDeTrabajadores? _lista;
  Failure? _fallo;
  bool _confirmando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ListaDelServicio antes) {
    super.didUpdateWidget(antes);
    if (antes.periodo != widget.periodo || antes.ligaId != widget.ligaId) _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);
    final r = await widget.repositorio.listaDelServicio(widget.empresaId, widget.ligaId, widget.periodo);
    if (!mounted) return;
    setState(() => r.when(ok: (l) => _lista = l, failure: (f) => _fallo = f));
  }

  Future<void> _confirmar() async {
    setState(() => _confirmando = true);
    final r = await widget.repositorio.confirmarLista(widget.empresaId, widget.ligaId, widget.periodo);
    if (!mounted) return;
    setState(() => _confirmando = false);
    r.when(
      ok: (l) {
        setState(() => _lista = l);
        RisegFeedback.showSuccess(context, 'Listo. Confirmaste la lista de ${MesDeCumple.enPalabras(widget.periodo)}.');
        widget.alCambiar?.call();
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mes = MesDeCumple.enPalabras(widget.periodo);
    final l = _lista;
    if (_fallo case final f?) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(child: Text(MensajesHumanos.deEmpresa(f), style: AppTypography.body.copyWith(color: colors.error))),
            TextButton(
              onPressed: _cargar,
              style: TextButton.styleFrom(foregroundColor: ColoresDeCumple.verde),
              child: const Text('Intentar de nuevo'),
            ),
          ],
        ),
      );
    }
    if (l == null) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.sm),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final porConfirmar = !l.confirmada || l.cambioDespues;
    final (texto, ambar) = switch (l) {
      ListaDeTrabajadores(sinPersonal: true) => (
        'Todavía no hay nadie en este servicio. Agrega a tu personal en «Personal del servicio» y aquí '
            'aparece la lista para confirmarla.',
        true,
      ),
      ListaDeTrabajadores(cambioDespues: true) => ('Tu personal cambió: confírmala de nuevo.', true),
      ListaDeTrabajadores(confirmada: true) => (
        'Confirmaste la lista de $mes${l.confirmadaEl == null ? '' : ' el ${fechaCorta(l.confirmadaEl!)}'}.',
        false,
      ),
      _ => (
        'Ya no hace falta subirla: Cumple la arma con tu personal del servicio. Revisa que esté completa '
            'y confírmala.',
        true,
      ),
    };

    return Container(
      key: Key('cumple-lista-del-servicio-${widget.ligaId}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: ambar ? _ambarFondo : ColoresDeCumple.verdeSuave,
        border: Border.all(color: ambar ? _ambarBorde : ColoresDeCumple.verdeClaro.withValues(alpha: .4)),
        borderRadius: AppRadius.mdRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              Icon(
                ambar ? Icons.fact_check_outlined : Icons.check_circle_outline,
                color: ambar ? _ambar : ColoresDeCumple.verde,
              ),
              Expanded(
                child: Text(
                  texto,
                  key: const Key('cumple-lista-del-servicio-estado'),
                  style: AppTypography.body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          for (final t in l.trabajadores)
            Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
              child: Row(
                spacing: AppSpacing.md,
                children: [
                  Expanded(flex: 3, child: Text(t.nombre, style: AppTypography.bodyStrong)),
                  Expanded(
                    flex: 2,
                    child: Text(t.puesto ?? '—', style: AppTypography.body.copyWith(color: colors.textMuted)),
                  ),
                ],
              ),
            ),
          if (porConfirmar && !l.sinPersonal && widget.puedeConfirmar)
            Align(
              alignment: Alignment.centerRight,
              child: RisegButton(
                key: const Key('cumple-lista-confirmar'),
                label: 'Confirmar la lista de $mes',
                icon: Icons.check,
                size: RisegButtonSize.compact,
                loading: _confirmando,
                onPressed: _confirmando ? null : _confirmar,
              ),
            ),
        ],
      ),
    );
  }
}

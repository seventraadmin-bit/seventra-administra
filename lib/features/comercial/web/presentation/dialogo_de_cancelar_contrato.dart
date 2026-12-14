// W1-F · CANCELAR UN CONTRATO ANTES DE QUE EMPIECE. No rige ni un día.
//
// 🚫 **DE DÓNDE SALE — H11, ronda del dueño del 10-dic-2026.** Un contrato **Próximo**
// —CTR-000001, inicio 31-dic— **no se podía terminar nunca**: la pantalla mandaba hoy y el
// servidor contestaba «la fecha de término no puede ser anterior a la de inicio». Su decisión:
// **«a un contrato que no ha empezado no se le ofrece Terminar: sólo Cancelar antes de que
// empiece, sin días vigentes»**.
//
// 🔑 **Y «SIN DÍAS VIGENTES» ES LA MIGRACIÓN 0071**, aprobada por él el mismo día: la fecha va
// en el **día anterior al inicio**, y entonces el contrato **no ocupa ningún día** — así que
// otro contrato puede empezar justo ahí. La pone el servidor; esta pantalla **no pide fecha**.

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/contrato.dart';
import 'caja_de_aviso.dart';

/// **Cancela un contrato que todavía no empieza.** Devuelve el motivo, o nulo si se desiste.
///
/// ⚠️ **[cuantosServicios] nulo es «no se pudieron leer»**, y entonces la frase sale **sin
/// número** en vez de inventar un cero.
Future<String?> mostrarCancelarContrato(
  BuildContext context, {
  required Contrato contrato,
  required int? cuantosServicios,
}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoDeCancelarContrato(
    contrato: contrato,
    cuantosServicios: cuantosServicios,
  ),
);

class _DialogoDeCancelarContrato extends StatefulWidget {
  const _DialogoDeCancelarContrato({
    required this.contrato,
    required this.cuantosServicios,
  });

  final Contrato contrato;
  final int? cuantosServicios;

  @override
  State<_DialogoDeCancelarContrato> createState() =>
      _DialogoDeCancelarContratoState();
}

class _DialogoDeCancelarContratoState
    extends State<_DialogoDeCancelarContrato> {
  final _motivo = TextEditingController();

  String? _error;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final contrato = widget.contrato;
    final inicio = contrato.inicio;

    return AlertDialog(
      title: Text('Cancelar ${contrato.codigo} antes de que empiece'),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(contrato.titulo, style: AppTypography.caption),
              const SizedBox(height: AppSpacing.md),

              // 🔑 **POR QUÉ NO SE PIDE FECHA, dicho antes de nada.** Es la pregunta que
              // cualquiera se hace al ver un diálogo de término sin su campo de fecha.
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.infoBg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: colors.info),
                ),
                child: Text(
                  inicio == null
                      ? 'Este contrato todavía no ha regido ningún día, así que no hay '
                            'fecha de término que pedir: se cancela, no se termina.'
                      : 'Empieza el ${fechaDeNegocioCorta(inicio)}, así que todavía no ha '
                            'regido ningún día. No hay fecha de término que pedir ni días '
                            'vigentes que contar: se cancela, no se termina.',
                  style: AppTypography.caption.copyWith(color: colors.info),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              RisegTextField(
                key: const Key('cancelar-contrato-motivo'),
                label: 'Por qué se cancela',
                controller: _motivo,
                maxLines: 3,
                errorText: _error,
                helperText: 'Queda en la bitácora del contrato, que no se borra.',
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: AppSpacing.md),

              // ⚠️ **QUÉ LES PASA A LOS SERVICIOS QUE IBA A CUBRIR** (dueño, 14-dic-2026): los
              // precios que iban a empezar con él se quitan, y los de hoy no cambian. La
              // segunda mitad importa: si al programar esos precios el de hoy ganó un último
              // día, **lo conserva**, y después de él la línea ya no cobra.
              if (widget.cuantosServicios != 0)
                const CajaDeAviso(
                  mensaje:
                      'Los precios que iban a empezar con este contrato se quitan y no llegan '
                      'a cobrar. Lo que hoy se cobra no cambia: si un precio ya tiene último '
                      'día, ese día deja de cobrar.',
                ),

              const SizedBox(height: AppSpacing.xs),
              Text(
                // 🔑 LA CONSECUENCIA QUE IMPORTA, y es la razón de la 0071: el hueco queda
                // libre, así que se puede capturar otro contrato que empiece ese mismo día.
                'Al cancelarlo, su periodo queda libre: se puede capturar otro contrato que '
                'empiece el mismo día.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('No, dejarlo'),
        ),
        FilledButton(
          key: const Key('cancelar-contrato-confirmar'),
          style: FilledButton.styleFrom(backgroundColor: colors.error),
          onPressed: _confirmar,
          child: const Text('Cancelar el contrato'),
        ),
      ],
    );
  }

  void _confirmar() {
    final motivo = _motivo.text.trim();

    setState(() => _error = motivo.isEmpty ? 'Di por qué se cancela.' : null);

    if (_error != null) return;

    Navigator.of(context).pop(motivo);
  }
}

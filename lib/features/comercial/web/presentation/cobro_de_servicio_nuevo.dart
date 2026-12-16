import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../modelos/cobro.dart';
import 'captura_del_cobro.dart';

/// El cobro de otro servicio, listo para copiarse con «Igual que…».
class ModeloDeCobro {
  const ModeloDeCobro({required this.nombre, required this.cobro, this.revisar = false});

  /// De un servicio que ya existe. 🚫 **Lo archivado no se copia**: el servidor no lo acepta
  /// en un cobro nuevo, así que se quita y [revisar] obliga a pasar por el cuadro.
  factory ModeloDeCobro.deVigencia(String nombre, VigenciaDeCobro v) {
    final captura = CapturaDeCobro.deVigencia(v, desde: null);
    var revisar = false;

    if (v.razonSocial?.archivada ?? false) {
      captura.razonSocialId = null;
      revisar = true;
    }
    if (v.portal?.archivada ?? false) {
      captura.portalId = null;
      revisar = true;
    }
    if (v.cuenta case final c? when !c.activa) {
      captura.cuentaId = null;
      revisar = true;
    }

    return ModeloDeCobro(
      nombre: nombre,
      revisar: revisar,
      cobro: CobroListo(
        captura: captura,
        resumen: resumenDeCobro(v.documento, v.diaDeInicio, v.etapas),
      ),
    );
  }

  final String nombre;
  final CobroListo cobro;
  final bool revisar;
}

/// **Cómo se cobra un servicio que todavía no existe** (Cobranza F1, imagen 4): azul cuando
/// ya se dijo, ámbar mientras falta.
class CajaDelCobro extends StatelessWidget {
  const CajaDelCobro({
    required this.cobro,
    required this.alConfigurar,
    this.modelos = const [],
    this.alCopiar,
    super.key,
  });

  final CobroListo? cobro;

  /// Abre el cuadro. Nulo apaga los botones.
  final VoidCallback? alConfigurar;

  final List<ModeloDeCobro> modelos;
  final void Function(ModeloDeCobro modelo)? alCopiar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final listo = cobro;
    final color = listo == null ? colors.warning : colors.info;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: listo == null ? colors.warningBg : colors.infoBg,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: color),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: listo == null ? 'Falta decir cómo se cobra.\n' : 'Cómo se cobra: ',
                  style: AppTypography.bodyStrong,
                ),
                TextSpan(
                  text: listo == null
                      ? 'Un servicio nuevo no se guarda sin esto.'
                      : enMinuscula(listo.resumen),
                ),
              ],
            ),
            style: AppTypography.body.copyWith(color: color),
          ),
          if (listo != null)
            RisegButton(
              label: 'Cambiar',
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: alConfigurar,
            )
          else
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                if (alCopiar case final copiar?)
                  // CON MUCHOS SERVICIOS, UN MENÚ: diez botones taparían el que importa.
                  if (modelos.length > 2)
                    PopupMenuButton<ModeloDeCobro>(
                      tooltip: 'Copiar el cobro de otro servicio',
                      enabled: alConfigurar != null,
                      onSelected: copiar,
                      itemBuilder: (_) => [
                        for (final m in modelos)
                          PopupMenuItem(value: m, child: Text(m.nombre)),
                      ],
                      child: const Padding(
                        padding: EdgeInsets.all(AppSpacing.xs),
                        child: Text('Igual que…', style: AppTypography.bodyStrong),
                      ),
                    )
                  else
                    for (final m in modelos)
                      RisegButton(
                        label: 'Igual que ${m.nombre}',
                        variant: RisegButtonVariant.secondary,
                        size: RisegButtonSize.compact,
                        onPressed: alConfigurar == null ? null : () => copiar(m),
                      ),
                RisegButton(
                  label: 'Configurar',
                  size: RisegButtonSize.compact,
                  onPressed: alConfigurar,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

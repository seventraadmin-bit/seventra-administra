import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';

/// Las facturas y los recibos que faltan por sacar, en la cabecera de un cliente o de un
/// servicio (D-94), con la puerta a la agenda ya filtrada.
///
/// **Sólo sale si hay alguno**: un «0» permanente diría que aquí siempre falta algo.
List<RisegCifra> cifraDeDocumentos(int? cuantos, VoidCallback? alVer) => [
  if (cuantos != null && cuantos > 0)
    RisegCifra(
      'Facturas y recibos',
      cuantos == 1 ? '1 pendiente' : '$cuantos pendientes',
      accion: alVer == null
          ? null
          : RisegButton(
              label: 'Ver en la agenda',
              icon: Icons.receipt_long_outlined,
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: alVer,
            ),
    ),
];

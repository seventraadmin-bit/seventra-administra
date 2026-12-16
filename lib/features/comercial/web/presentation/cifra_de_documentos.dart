import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';

/// Lo que debe un cliente y las puertas a Finanzas, ya filtradas por él (D-95). **Llega hecho
/// desde el portón**: esta ficha no conoce Finanzas.
typedef CuentasDeUnCliente = ({
  Future<String?> Function() cuantoDebe,
  VoidCallback alVerCuentas,
  VoidCallback alVerPagos,
});

/// [debe] es nulo mientras no se sepa. Con la ficha en edición no se ofrece irse.
RisegCifra cifraDeSusCuentas(
  CuentasDeUnCliente suyas, {
  required String? debe,
  required bool editando,
}) {
  Widget boton(String llave, String texto, IconData icono, VoidCallback alPulsar) => RisegButton(
    key: Key(llave),
    label: texto,
    icon: icono,
    variant: RisegButtonVariant.secondary,
    size: RisegButtonSize.compact,
    onPressed: alPulsar,
  );

  return RisegCifra(
    'Por cobrar',
    debe ?? '—',
    accion: editando
        ? null
        : Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              boton(
                'cliente-ver-cuentas',
                'Ver cuentas por cobrar',
                Icons.request_quote_outlined,
                suyas.alVerCuentas,
              ),
              boton(
                'cliente-ver-pagos',
                'Ver pagos',
                Icons.payments_outlined,
                suyas.alVerPagos,
              ),
            ],
          ),
  );
}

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

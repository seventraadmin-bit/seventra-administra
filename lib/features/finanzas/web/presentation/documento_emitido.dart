/// **Las partes de un documento ya emitido** (f3-3): la franja con lo que sigue, el importe
/// emitido contra el esperado y lo que se debe.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

/// Qué factura es y **qué falta hacer**, con su botón.
class FranjaDeEmitido extends StatelessWidget {
  const FranjaDeEmitido({
    required this.documento,
    required this.alEnviar,
    required this.alAceptar,
    super.key,
  });

  final DocumentoPorEmitir documento;

  /// Nulos si no se puede: sin permiso, o mientras se guarda otra cosa.
  final VoidCallback? alEnviar;
  final VoidCallback? alAceptar;

  @override
  Widget build(BuildContext context) {
    final d = documento;
    final e = d.emision!;
    final (genero, la) = d.esFactura ? ('a', 'la') : ('o', 'lo');

    final (sigue, boton, alPulsar) = switch (d.estado) {
      _ when d.porCobrar!.cancelada => (
        d.diasLiberados
            ? 'Su cuenta por cobrar se canceló para sacar otra'
            : 'Su cuenta por cobrar se canceló: ya no se va a cobrar',
        null,
        null,
      ),
      EstadoDeDocumento.emitido => (
        'Falta enviar$la al cliente',
        'Registrar el envío',
        alEnviar,
      ),
      EstadoDeDocumento.enviado => (
        'Enviad$genero el ${fechaDeNegocioCorta(d.envio!.fecha)}${_aCuantos(d.envio!.correos)} · '
            'Falta que el cliente $la acepte',
        'Ya $la aceptó',
        alAceptar,
      ),
      _ => ('El cliente ya $la aceptó', null, null),
    };

    return FranjaAzul(
      key: const Key('documento-franja'),
      titulo:
          '${d.documento.corto} ${e.folio} · emitid$genero el ${fechaDeNegocioCorta(e.fecha)}',
      detalle: [
        if (e.folioFiscal case final f?) 'Folio fiscal $f',
        sigue,
      ].join(' · '),
      llaveDelBoton: const Key('documento-lo-que-sigue'),
      boton: boton,
      alPulsar: alPulsar,
    );
  }

  static String _aCuantos(List<String> correos) => switch (correos.length) {
    0 => '',
    1 => ' a ${correos.single}',
    final n => ' a $n correos',
  };
}

/// Emitido, enviado, aceptado y cuándo se espera el pago, con los pasos propios del cliente.
List<PasoDelDocumento> pasosDeEmitido(DocumentoPorEmitir d) {
  final genero = d.esFactura ? 'a' : 'o';
  final vence = d.porCobrar!.vence;
  final aceptado = d.estado == EstadoDeDocumento.aceptado;

  PasoDelDocumento paso(String etiqueta, String valor, [String? nota]) =>
      (etiqueta: etiqueta, valor: valor, nota: nota, aviso: null, motivo: null);

  return [
    paso('Emitid$genero', fechaDeNegocioCorta(d.emision!.fecha), 'Registrad$genero'),
    paso(
      'Enviad$genero',
      switch (d.envio) {
        final e? => fechaDeNegocioCorta(e.fecha),
        _ when aceptado => 'Sin anotar',
        _ => 'Pendiente',
      },
      d.envio?.observaciones,
    ),
    for (final f in d.fechas.skip(1).take(d.fechas.length - 2))
      paso(f.etiqueta, f.fecha == null ? 'Sin fecha' : fechaDeNegocioCorta(f.fecha!)),
    paso('Aceptad$genero por el cliente', aceptado ? 'Sí' : 'Pendiente'),
    paso(
      'Se espera el pago',
      fechaDeNegocioCorta(vence),
      fechaConDiaDeLaSemana(vence).split(' ').first,
    ),
  ];
}

class ImporteEmitido extends StatelessWidget {
  const ImporteEmitido(this.documento, {super.key});

  final DocumentoPorEmitir documento;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final moneda = documento.cuenta.moneda;
    final esperado = documento.cuenta.totalMenores;
    final emitido = documento.emision!.importeMenores;
    final diferencia = esperado == null ? null : emitido - esperado;

    return Container(
      key: const Key('documento-emitido'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Importe emitido', style: AppTypography.heading3),
          const SizedBox(height: AppSpacing.xs),
          RenglonDeCuenta('Esperado', importeEnPantalla(esperado, moneda)),
          const Divider(),
          RenglonDeCuenta('Emitido', importeEnPantalla(emitido, moneda), total: true),
          if (diferencia != null) ...[
            const SizedBox(height: AppSpacing.sm),
            if (diferencia == 0)
              const Coincide('Sin diferencia')
            else
              CajaDeAviso(
                mensaje:
                    'Se emitió por ${importeEnPantalla(diferencia.abs(), moneda)} '
                    '${diferencia > 0 ? 'más' : 'menos'} que lo esperado.',
              ),
          ],
          if (documento.emision!.observaciones case final o?) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Observaciones: $o',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class TarjetaPorCobrar extends StatelessWidget {
  const TarjetaPorCobrar(this.documento, {required this.alVerCuenta, super.key});

  final DocumentoPorEmitir documento;

  /// Nulo si no puede consultar las cuentas por cobrar.
  final ValueChanged<String>? alVerCuenta;

  @override
  Widget build(BuildContext context) {
    final c = documento.porCobrar!;

    return RisegTarjeta(
      key: const Key('documento-por-cobrar'),
      titulo: 'Por cobrar',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            importeEnPantalla(c.saldoMenores, c.moneda),
            style: AppTypography.heading1.copyWith(fontFeatures: AppTypography.dataFeatures),
          ),
          Text(
            switch (c) {
              _ when c.cancelada => 'Esta cuenta se canceló: ya no se cobra.',
              _ when c.originalMenores == 0 => 'Se emitió en cero: no hay nada que cobrar.',
              _ =>
                'Vence el ${fechaDeNegocioCorta(c.vence)}'
                    '${c.tienePagos ? ' · de ${importeEnPantalla(c.originalMenores, c.moneda)}' : ' · sin pagos todavía'}',
            },
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
          if (alVerCuenta case final ver?)
            TextButton(
              key: const Key('documento-ver-cuenta'),
              onPressed: () => ver(c.id),
              child: const Text('Ver la cuenta'),
            ),
        ],
      ),
    );
  }
}

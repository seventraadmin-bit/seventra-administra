/// **Las piezas de Deudas y crédito** (Finanzas 2): la tarjeta dibujada, la barra de avance y
/// los iconos de cada tipo de deuda.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/deudas.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

(IconData, TonoDeDinero) iconoDeDeuda(TipoDeDeuda tipo) => switch (tipo) {
  TipoDeDeuda.tarjeta => (Icons.credit_card_outlined, TonoDeDinero.verde),
  TipoDeDeuda.prestamo => (Icons.account_balance_outlined, TonoDeDinero.azul),
  TipoDeDeuda.financiamiento => (Icons.local_shipping_outlined, TonoDeDinero.naranja),
  TipoDeDeuda.otro => (Icons.person_outline, TonoDeDinero.gris),
};

/// La tarjeta de crédito, dibujada en el verde de la marca.
class TarjetaDibujada extends StatelessWidget {
  const TarjetaDibujada({
    required this.nombre,
    required this.banco,
    required this.ultimosCuatro,
    super.key,
  });

  /// Vacíos mientras se capturan.
  final String nombre;
  final String banco;
  final String ultimosCuatro;

  static const ancho = 274.0;

  @override
  Widget build(BuildContext context) {
    final claro = AppTypography.bodyStrong.copyWith(color: Colors.white);

    return Container(
      width: ancho,
      height: 166,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 18),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppColors.tarjetaDeVerde,
          stops: [0, 0.45, 1],
        ),
        boxShadow: [
          BoxShadow(color: Colors.black45, blurRadius: 30, offset: Offset(0, 14)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: AppSpacing.xs,
            children: [
              Expanded(
                child: Text(banco, maxLines: 1, overflow: TextOverflow.ellipsis, style: claro),
              ),
              const Icon(Icons.credit_card_outlined, color: Colors.white, size: 25),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(6)),
              gradient: LinearGradient(colors: AppColors.chipDeTarjeta),
            ),
            child: SizedBox(width: 38, height: 28),
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '•••• •••• •••• ${ultimosCuatro.isEmpty ? '••••' : ultimosCuatro}',
              style: AppTypography.heading3.copyWith(color: Colors.white, letterSpacing: 2),
            ),
          ),
          Text(
            nombre,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Cuánto se usa del límite, o cuánto se lleva pagado. Con [sobreAzul], la de una portada.
class BarraDeAvance extends StatelessWidget {
  const BarraDeAvance(this.deuda, {this.sobreAzul = false, super.key});

  final Deuda deuda;
  final bool sobreAzul;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (barra, fondo) = sobreAzul
        ? (AppColors.verdeMarcaSobreTinta, Colors.white.withValues(alpha: 0.18))
        : (deuda.esTarjeta ? colors.success : colors.accent, colors.accentSoftBg);

    return ClipRRect(
      borderRadius: AppRadius.smRadius,
      child: LinearProgressIndicator(
        value: deuda.avance,
        minHeight: 9,
        color: barra,
        backgroundColor: fondo,
        semanticsLabel: deuda.esTarjeta ? 'Cuánto usas de tu límite' : 'Cuánto llevas pagado',
      ),
    );
  }
}

/// Un pago que viene: el día en un recuadro, de qué deuda es y cuánto.
class RenglonPorPagar extends StatelessWidget {
  const RenglonPorPagar(this.pago, {required this.moneda, required this.alPulsar, super.key});

  final PorPagar pago;
  final String moneda;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final claro = AppTypography.bodyStrong.copyWith(color: Colors.white);
    final nota = pago.atrasado
        ? 'ya se pasó su fecha'
        : pago.tipo.esTarjeta
        ? 'lo que debes hoy'
        : null;

    return InkWell(
      onTap: alPulsar,
      borderRadius: AppRadius.mdRadius,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            Semantics(
              label: fechaDeNegocioCorta(pago.dia),
              excludeSemantics: true,
              child: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: const BorderRadius.all(Radius.circular(12)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${pago.dia.dia}', style: claro.copyWith(fontSize: 17, height: 1.1)),
                    Text(
                      _mesCorto(pago.dia),
                      style: AppTypography.caption.copyWith(color: Colors.white, height: 1.1),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pago.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body.copyWith(color: Colors.white),
                  ),
                  if (nota != null)
                    Row(
                      spacing: AppSpacing.xxs,
                      children: [
                        if (pago.atrasado)
                          const Icon(Icons.warning_amber, size: 15, color: Colors.white),
                        Text(
                          nota,
                          style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            Text(
              importeEnPantalla(pago.menores, moneda),
              style: claro.copyWith(
                fontSize: 16,
                fontFeatures: AppTypography.dataFeatures,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _mesCorto(DiaDeNegocio dia) => diaYMesCortos(dia).split('/').last;
}

/// «Corte **20/feb/2027**».
class DatoEnLinea extends StatelessWidget {
  const DatoEnLinea(this.que, this.valor, {this.alerta = false, super.key});

  final String que;
  final String valor;
  final bool alerta;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: '$que ',
      children: [TextSpan(text: valor, style: AppTypography.bodyStrong)],
    ),
    style: AppTypography.body.copyWith(color: alerta ? context.colors.error : null),
  );
}

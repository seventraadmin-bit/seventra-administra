/// **A qué cuentas va el dinero de un pago**: la tabla de f5-2 y f5-4. La comparten registrar,
/// corregir y aplicar lo que sobró.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/pago.dart';
import 'piezas_de_documento.dart';

class RenglonDeReparto {
  /// [yaTenia] es lo que este mismo pago ya le cubre: al corregir, sin él vuelve a deberlo.
  RenglonDeReparto(this.cuenta, {this.depositaEn, this.yaTenia = 0})
    : campo = TextEditingController(text: yaTenia == 0 ? '' : textoDeMenores(yaTenia));

  final CuentaPorCobrar cuenta;
  final String? depositaEn;
  final int yaTenia;
  final TextEditingController campo;

  /// La persona escribió su importe: ya no se le mueve solo.
  bool _aMano = false;

  /// Lo más que se le puede aplicar.
  int get debe => cuenta.saldoMenores + yaTenia;

  int? get importe => menoresDeTexto(campo.text);
}

/// El reparto mientras se captura. **El dinero va a las cuentas en el orden en que se marcan**,
/// y lo que alguien escribió a mano se respeta.
class Reparto {
  Reparto(this.renglones) {
    for (final r in renglones) {
      if (r.yaTenia == 0) continue;

      _marcados.add(r);
      r._aMano = true;
    }
  }

  final List<RenglonDeReparto> renglones;
  final _marcados = <RenglonDeReparto>[];

  bool marcado(RenglonDeReparto r) => _marcados.contains(r);

  bool get vacio => _marcados.isEmpty;

  Iterable<RenglonDeReparto> get marcados => renglones.where(marcado);

  int get aplicado => _marcados.fold(0, (suma, r) => suma + (r.importe ?? 0));

  Map<String, int> get porCuenta => {for (final r in marcados) r.cuenta.id: r.importe ?? 0};

  void marcar(RenglonDeReparto r, {required bool si, required int? total}) {
    _marcados.remove(r);
    r._aMano = false;

    if (si) {
      _marcados.add(r);
    } else {
      r.campo.clear();
    }
    recalcular(total);
  }

  void escribir(RenglonDeReparto r, {required int? total}) {
    r._aMano = true;
    recalcular(total);
  }

  /// Sin saber cuánto se recibió, no hay qué repartir.
  void recalcular(int? total) {
    final aMano = _marcados
        .where((r) => r._aMano)
        .fold<int>(0, (suma, r) => suma + (r.importe ?? 0));
    var queda = math.max<int>(0, (total ?? 0) - aMano);

    for (final r in _marcados.where((r) => !r._aMano)) {
      final suyo = math.min(r.debe, queda);

      r.campo.text = suyo == 0 ? '' : textoDeMenores(suyo);
      queda -= suyo;
    }
  }

  /// La más antigua primero. Con [soloLasMarcadas] no agrega otras cuentas.
  void desdeLaMasAntigua(int total, {required bool soloLasMarcadas}) {
    final suyas = soloLasMarcadas ? marcados.toList() : renglones;

    for (final r in suyas) {
      r._aMano = false;
    }
    _marcados
      ..clear()
      ..addAll(suyas);
    recalcular(total);
    _marcados.removeWhere((r) => r.campo.text.isEmpty);
  }

  /// Qué le pasa a una cuenta marcada. Nulo si está bien.
  String? falta(RenglonDeReparto r, String moneda) => switch (r.importe) {
    null || 0 => 'Escribe cuánto, o quita la marca.',
    final m when m > r.debe => 'Sólo debe ${importeEnPantalla(r.debe, moneda)}.',
    _ => null,
  };

  bool completo(String moneda) => _marcados.every((r) => falta(r, moneda) == null);

  /// «A-1042 y A-1055 quedan pagadas. A A-1061 todavía le faltan $8,150.00.»
  String comoQueda(int total, String moneda) {
    final pagadas = [
      for (final r in marcados)
        if (r.importe == r.debe) r.cuenta.folio,
    ];
    final sobra = total - aplicado;

    return [
      if (pagadas.isNotEmpty)
        '${enLista(pagadas)} ${pagadas.length == 1 ? 'queda pagada' : 'quedan pagadas'}.',
      for (final r in marcados)
        if (r.importe case final m? when m > 0 && m < r.debe)
          'A ${r.cuenta.folio} todavía le faltan ${importeEnPantalla(r.debe - m, moneda)}.',
      if (sobra > 0)
        '${importeEnPantalla(sobra, moneda)} quedan sin aplicar: después los puedes usar en otra '
            'factura o recibo de este cliente.',
    ].join(' ');
  }

  void soltar() {
    for (final r in renglones) {
      r.campo.dispose();
    }
  }
}

class TablaDeReparto extends StatelessWidget {
  const TablaDeReparto({
    required this.reparto,
    required this.moneda,
    required this.total,
    required this.conFaltas,
    required this.alCambiar,
    this.corrige = false,
    super.key,
  });

  final Reparto reparto;
  final String moneda;

  /// Lo recibido. Nulo mientras no se escriba.
  final int? total;

  /// Si ya se intentó guardar.
  final bool conFaltas;

  final bool corrige;
  final VoidCallback alCambiar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final recibido = total;
    final sobra = (recibido ?? 0) - reparto.aplicado;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('¿Qué cuentas paga?', style: AppTypography.heading3),
            if (reparto.renglones.length > 1)
              TextButton(
                key: const Key('pago-repartir'),
                onPressed: (recibido ?? 0) == 0
                    ? null
                    : () {
                        reparto.desdeLaMasAntigua(
                          recibido!,
                          soloLasMarcadas: corrige && !reparto.vacio,
                        );
                        alCambiar();
                      },
                child: const Text('Repartir desde la más antigua'),
              ),
          ],
        ),
        LayoutBuilder(
          builder: (context, caja) {
            final ancha = caja.maxWidth >= 600;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ancha) _encabezado(context),
                const Divider(height: 1),
                for (final r in reparto.renglones) ...[
                  _renglon(context, r, ancha: ancha),
                  const Divider(height: 1),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.lg,
          children: [
            _suma(context, 'Aplicado', reparto.aplicado),
            _suma(
              context,
              sobra < 0 ? 'Te pasas por' : 'Falta aplicar',
              sobra.abs(),
              color: sobra < 0 ? colors.error : null,
            ),
          ],
        ),
      ],
    );
  }

  static const _margen = EdgeInsets.symmetric(
    horizontal: AppSpacing.xs,
    vertical: AppSpacing.xs,
  );

  Widget _encabezado(BuildContext context) {
    Widget titulo(String texto, {int flex = 1, TextAlign lado = TextAlign.left}) => Expanded(
      flex: flex,
      child: Text(
        texto,
        textAlign: lado,
        style: AppTypography.label.copyWith(color: context.colors.textMuted),
      ),
    );

    return Padding(
      padding: _margen,
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          const SizedBox(width: 32),
          titulo('CUENTA', flex: 4),
          titulo('VENCE', flex: 3),
          titulo(
            corrige ? 'DEBE SIN ESTE PAGO' : 'FALTA POR PAGAR',
            flex: 3,
            lado: TextAlign.right,
          ),
          titulo('SE LE APLICA', flex: 3, lado: TextAlign.right),
        ],
      ),
    );
  }

  Widget _renglon(BuildContext context, RenglonDeReparto r, {required bool ancha}) {
    final colors = context.colors;
    final c = r.cuenta;
    final marcado = reparto.marcado(r);
    final debe = importeEnPantalla(r.debe, moneda);
    final atrasada = (c.faltan ?? 0) < 0;

    final campo = !marcado
        ? Text('—', textAlign: TextAlign.right, style: AppTypography.body.copyWith(color: colors.textMuted))
        : Semantics(
            label: 'Cuánto se le aplica a ${c.folio}',
            child: TextField(
              key: Key('reparto-importe-${c.id}'),
              controller: r.campo,
              textAlign: TextAlign.right,
              style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: colors.surface,
                border: const OutlineInputBorder(borderRadius: AppRadius.mdRadius),
                errorText: conFaltas ? reparto.falta(r, moneda) : null,
                errorMaxLines: 2,
              ),
              onChanged: (_) {
                reparto.escribir(r, total: total);
                alCambiar();
              },
            ),
          );

    return Padding(
      padding: _margen,
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          SizedBox(
            width: 32,
            child: Semantics(
              label: 'Pagar ${c.folio}',
              child: Checkbox(
                key: Key('reparto-${c.id}'),
                value: marcado,
                activeColor: colors.accent,
                onChanged: (v) {
                  reparto.marcar(r, si: v ?? false, total: total);
                  alCambiar();
                },
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: DosRenglones(
              c.folio,
              ancha ? c.nombresDeServicios : 'Debe $debe',
              estilo: AppTypography.bodyStrong,
            ),
          ),
          if (ancha) ...[
            Expanded(
              flex: 3,
              child: DosRenglones(
                fechaDeNegocioCorta(c.vence),
                c.cuantoFalta,
                colorDeAbajo: atrasada ? colors.error : null,
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                debe,
                textAlign: TextAlign.right,
                style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
              ),
            ),
          ],
          Expanded(flex: 3, child: campo),
        ],
      ),
    );
  }

  Widget _suma(BuildContext context, String que, int cuanto, {Color? color}) => Text.rich(
    TextSpan(
      style: AppTypography.body.copyWith(color: color),
      children: [
        TextSpan(text: '$que  '),
        TextSpan(
          text: importeEnPantalla(cuanto, moneda),
          style: AppTypography.heading3.copyWith(
            color: color,
            fontFeatures: AppTypography.dataFeatures,
          ),
        ),
      ],
    ),
  );
}

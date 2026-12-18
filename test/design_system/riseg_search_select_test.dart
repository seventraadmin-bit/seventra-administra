import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:riseg_one/app/theme/app_theme.dart';
import 'package:riseg_one/core/design_system/design_system.dart';

/// Lo encontró el dueño el 18-dic-2026 en «Cambiar de servicio»: con el cliente debajo del
/// nombre, cada renglón de la lista se desbordaba 3 píxeles y salía la franja amarilla y negra.
void main() {
  for (final escala in [1.0, 1.3]) {
    testWidgets('los renglones con cliente caben completos, con la letra al ${(escala * 100).round()} %',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: MediaQueryData(size: const Size(1400, 900), textScaler: TextScaler.linear(escala)),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 600,
                  child: RisegSearchSelect<String>(
                    label: 'Servicio',
                    hint: 'Escribe el nombre del servicio o del cliente',
                    textoSinResultados: 'Ningún servicio activo se llama así.',
                    value: null,
                    onChanged: (_) {},
                    opciones: [
                      for (var i = 0; i < 10; i++)
                        RisegSearchOption(value: '$i', etiqueta: 'Servicio $i', detalle: 'Cliente $i'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();

      expect(find.text('Cliente 0'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'ningún renglón se desborda');
    });
  }
}

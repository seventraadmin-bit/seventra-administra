import 'package:flutter/material.dart';

import '../design_system/tokens/app_colors.dart';

/// El degradado azul de Seventra con la palomita asomando por la esquina.
///
/// Los cuatro tonos son **los mismos que las páginas que se abren desde el correo**: quien
/// acepta una invitación, quien inicia sesión y quien ya está trabajando tienen que sentir
/// que es el mismo lugar. Por eso vive en la marca y no en una pantalla.
class FondoAzulSeventra extends StatelessWidget {
  /// `verde`: los tonos de **Seventra Cumple** (la página «Crea tu cuenta» del proveedor).
  const FondoAzulSeventra({
    required this.child,
    this.anchoDeLaPalomita = 620,
    bool verde = false,
    super.key,
  }) : _degradado = verde ? _verdeAlAncho : _aLoAncho;

  /// Para una barra alta y angosta: la luz entra por arriba a la derecha y se apaga hacia
  /// abajo, así que los menús de abajo quedan sobre tinta.
  ///
  /// `verde` (CU-3): la misma barra con los tonos de **Seventra Cumple**, para que se
  /// sepa a simple vista en qué producto se está.
  const FondoAzulSeventra.lateral({
    required this.child,
    required this.anchoDeLaPalomita,
    bool verde = false,
    super.key,
  }) : _degradado = verde ? _verdeAlAlto : _aLoAlto;

  final Widget child;
  final double anchoDeLaPalomita;
  final Gradient _degradado;

  static const _tonos = [
    Color(0xFF2F6BC0),
    Color(0xFF1F4F93),
    Color(0xFF122F5C),
    AppColors.tinta,
  ];

  static const _tonosDeCumple = [
    Color(0xFF2FA060),
    Color(0xFF1E7F45),
    Color(0xFF125530),
    Color(0xFF0B2E1C),
  ];

  static const _verdeAlAlto = RadialGradient(
    center: Alignment.topRight,
    radius: 2.6,
    colors: _tonosDeCumple,
    stops: [0, 0.34, 0.7, 1],
  );

  static const _verdeAlAncho = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: _tonosDeCumple,
    stops: [0, 0.38, 0.74, 1],
  );

  static const _aLoAncho = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: _tonos,
    stops: [0, 0.38, 0.74, 1],
  );

  static const _aLoAlto = RadialGradient(
    center: Alignment.topRight,
    radius: 2.6,
    colors: _tonos,
    stops: [0, 0.34, 0.7, 1],
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(gradient: _degradado),
    child: Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned(
          right: -anchoDeLaPalomita * 0.2,
          bottom: -anchoDeLaPalomita * 0.24,
          child: IgnorePointer(
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [Color(0x05FFFFFF), Color(0x4D8FC0FF)],
              ).createShader(r),
              child: Image.asset(
                'assets/images/seventra-palomita.png',
                width: anchoDeLaPalomita,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

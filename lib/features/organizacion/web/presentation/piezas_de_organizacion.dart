/// **Las piezas que comparten las pestañas de Organización** (etapa 15): las pestañas de
/// activas e inactivas, la barra de arriba, la cuadrícula de tarjetas y la tarjeta blanca.
///
/// ## Por qué un archivo propio y no cada pantalla con lo suyo
///
/// Porque el reclamo del dueño fue justo ése: Organización «descuadraba» con el resto
/// del sistema. Cada pestaña se había hecho por su cuenta —una con interruptor, otra con
/// tabla, otra con filas— y lo que tienen que tener es **el mismo lenguaje** que Finanzas
/// y Empresas y plan. Escrito una sola vez, no puede volver a separarse.
///
/// Lo que ya existía en Finanzas —la portada azul, los vidrios, la tarjeta punteada— se
/// usa de allí, como hacen Activos y Compras: tener dos portadas azules sería el mismo
/// problema otra vez.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';

/// El radio de las tarjetas: el mismo que las de Finanzas y Empresas y plan.
const radioDeTarjetaDeOrganizacion = BorderRadius.all(Radius.circular(18));

/// «Activas · 4 | Inactivas · 0», como en Empresas y plan.
///
/// **Pestañas y no un interruptor de «mostrar inactivas»**: el interruptor mezclaba lo
/// vivo con lo archivado en una sola lista, y la regla del dueño es que en toda lista lo
/// activo y lo cancelado van separados.
class PestanasDeEstado extends StatelessWidget {
  const PestanasDeEstado({
    required this.activas,
    required this.inactivas,
    required this.enInactivas,
    required this.alElegir,
    this.masculino = false,
    super.key,
  });

  final int activas;
  final int inactivas;
  final bool enInactivas;
  final ValueChanged<bool> alElegir;

  /// «Activos» para los puestos; «Activas» para lo demás.
  final bool masculino;

  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(
    showSelectedIcon: false,
    segments: [
      ButtonSegment(
        value: false,
        label: Text('${masculino ? 'Activos' : 'Activas'} · $activas'),
      ),
      ButtonSegment(
        value: true,
        label: Text('${masculino ? 'Inactivos' : 'Inactivas'} · $inactivas'),
      ),
    ],
    selected: {enInactivas},
    onSelectionChanged: (s) => alElegir(s.first),
  );
}

/// La barra de arriba: las pestañas y el buscador a la izquierda, los botones a la
/// derecha.
///
/// **Un `Wrap` y no una fila**: a 420 px los botones bajan de renglón en vez de salirse
/// de la pantalla, que es lo que hacía la fila con el título y los dos botones.
class BarraDeLista extends StatelessWidget {
  const BarraDeLista({
    required this.izquierda,
    this.derecha = const [],
    super.key,
  });

  final List<Widget> izquierda;
  final List<Widget> derecha;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpacing.md,
    runSpacing: AppSpacing.sm,
    children: [
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: izquierda,
      ),
      if (derecha.isNotEmpty)
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: derecha,
        ),
    ],
  );
}

/// Las tarjetas de tres en tres en escritorio, de dos en una tableta y de una en un
/// celular, **del mismo alto en cada renglón**.
///
/// ⚠️ **NO ES UNA LISTA PEREZOSA, y es a propósito.** Una `GridView` desmonta las
/// tarjetas que salen de la vista, y si una tenía un menú abierto al achicar la ventana
/// el menú se queda sin botón y la pantalla entera se cae. Son decenas de filas, no
/// miles: no hay nada que ahorrar construyéndolas a medias.
class CuadriculaDeTarjetas extends StatelessWidget {
  const CuadriculaDeTarjetas({
    required this.hijos,
    this.maximoDeColumnas = 3,
    this.anchoMinimo = 300,
    super.key,
  });

  final List<Widget> hijos;
  final int maximoDeColumnas;

  /// Por debajo de esto una tarjeta ya no cabe bien y se pasa a menos columnas.
  final double anchoMinimo;

  static const _hueco = AppSpacing.md;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, caja) {
      final cuantas = ((caja.maxWidth + _hueco) / (anchoMinimo + _hueco))
          .floor()
          .clamp(1, maximoDeColumnas);

      // DE UNA EN UNA TAMBIÉN VA CON SU ALTO PROPIO FIJADO: las tarjetas empujan su
      // pie hacia abajo con un `Spacer`, y sin un alto que repartir el `Spacer` no
      // tendría de dónde. Por lo mismo, **una tarjeta de aquí no puede llevar un
      // `LayoutBuilder` dentro**: el alto intrínseco no se puede medir a través de él.
      if (cuantas == 1) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: _hueco,
          children: [for (final h in hijos) IntrinsicHeight(child: h)],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _hueco,
        children: [
          for (var i = 0; i < hijos.length; i += cuantas)
            // EL MISMO ALTO EN EL RENGLÓN: una sucursal sin tipo no tiene por qué
            // quedar más chaparra que su vecina.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _hueco,
                children: [
                  for (var j = i; j < i + cuantas; j++)
                    Expanded(
                      child: j < hijos.length ? hijos[j] : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

/// La tarjeta blanca de Organización, con su borde suave y, si se toca, su tinta.
class TarjetaDeOrganizacion extends StatelessWidget {
  const TarjetaDeOrganizacion({
    required this.child,
    this.alTocar,
    this.relleno = const EdgeInsets.all(AppSpacing.lg),
    super.key,
  });

  final Widget child;
  final VoidCallback? alTocar;
  final EdgeInsetsGeometry relleno;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radioDeTarjetaDeOrganizacion,
        side: BorderSide(color: colors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(padding: relleno, child: child),
      ),
    );
  }
}

/// El icono en su recuadro de color suave, como los de Finanzas.
class IconoEnRecuadro extends StatelessWidget {
  const IconoEnRecuadro(
    this.icono, {
    this.fondo,
    this.tinta,
    this.lado = 44,
    super.key,
  });

  final IconData icono;
  final Color? fondo;
  final Color? tinta;
  final double lado;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: lado,
      height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo ?? colors.accentSoftBg,
        borderRadius: BorderRadius.circular(lado * 0.3),
      ),
      child: Icon(icono, size: lado * 0.5, color: tinta ?? colors.accentText),
    );
  }
}

/// El renglón de abajo de una tarjeta: «Ver expediente ›».
///
/// **No es un botón aparte**: lo que abre es la tarjeta entera. Esto sólo dice qué pasa
/// al tocarla, que es lo que una tarjeta sin rótulo no deja adivinar.
class PieDeTarjeta extends StatelessWidget {
  const PieDeTarjeta(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: AppSpacing.lg, color: colors.borderSubtle),
        Row(
          children: [
            Expanded(
              child: Text(
                texto,
                style: AppTypography.body.copyWith(color: colors.textMuted),
              ),
            ),
            Icon(Icons.chevron_right, color: colors.textMuted),
          ],
        ),
      ],
    );
  }
}

/// El color de un grupo —un área— por su lugar en la lista, de la paleta de categorías
/// del sistema y con su versión para el tema oscuro.
Color colorDeGrupo(BuildContext context, int indice) {
  final paleta = Theme.of(context).brightness == Brightness.dark
      ? AppColors.categoricaDark
      : AppColors.categoricaLight;

  return paleta[indice % paleta.length];
}

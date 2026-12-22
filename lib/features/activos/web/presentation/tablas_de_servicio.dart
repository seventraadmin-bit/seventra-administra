/// Las tablas del expediente de un activo en 9B (p9a-3): lo que vence, los gastos y el
/// kilometraje. Sólo pintan: cada acción la decide la pantalla, con su permiso.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../modelos/activo.dart';
import 'piezas_de_activo.dart';

/// Una acción de un renglón, en su menú «⋯».
typedef AccionDeRenglon = ({String texto, IconData icono, VoidCallback alPulsar, bool destruye});

/// Encabezado en versalitas y renglones con la misma proporción.
class TablaSencilla extends StatelessWidget {
  const TablaSencilla({required this.columnas, required this.filas, this.vacia, this.aLaDerecha = const {}, super.key});

  /// El título de cada columna y cuánto ocupa.
  final List<(String, int)> columnas;
  final List<List<Widget>> filas;

  /// Lo que se dice si no hay renglones.
  final String? vacia;

  /// Las columnas de importes (por su número, desde 0): su título va a la derecha, como sus cifras.
  final Set<int> aLaDerecha;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    Widget fila(List<Widget> celdas, {bool arriba = false}) => Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(border: arriba ? null : Border(top: BorderSide(color: colors.borderSubtle))),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          for (final (i, c) in celdas.indexed)
            if (i < columnas.length) Expanded(flex: columnas[i].$2, child: c) else c,
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        fila(
          [
            for (final (i, (t, _)) in columnas.indexed)
              Text(
                t.toUpperCase(),
                textAlign: aLaDerecha.contains(i) ? TextAlign.right : TextAlign.left,
                style: AppTypography.label.copyWith(color: colors.textMuted, letterSpacing: 0.6),
              ),
            const SizedBox(width: 40),
          ],
          arriba: true,
        ),
        if (filas.isEmpty && vacia != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(vacia!, style: AppTypography.body.copyWith(color: colors.textMuted)),
          ),
        for (final f in filas) fila(f),
      ],
    );
  }
}

/// «⋯» con las acciones de un renglón; un hueco del mismo ancho si no hay ninguna.
class MenuDeRenglon extends StatelessWidget {
  const MenuDeRenglon(this.acciones, {this.ocupado = false, super.key});

  final List<AccionDeRenglon> acciones;
  final bool ocupado;

  @override
  Widget build(BuildContext context) {
    if (ocupado) {
      return const SizedBox(
        width: 40,
        child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (acciones.isEmpty) return const SizedBox(width: 40);

    return SizedBox(
      width: 40,
      child: PopupMenuButton<int>(
        tooltip: 'Más',
        icon: const Icon(Icons.more_horiz),
        onSelected: (i) => acciones[i].alPulsar(),
        itemBuilder: (context) => [
          for (final (i, a) in acciones.indexed)
            PopupMenuItem(
              key: Key('accion-${a.texto}'),
              value: i,
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  Icon(a.icono, size: 18, color: a.destruye ? context.colors.error : null),
                  Flexible(child: Text(a.texto, style: TextStyle(color: a.destruye ? context.colors.error : null))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// «Vencido hace 3 días» en rojo, «En 22 días» en ámbar si ya está dentro del aviso, «Al día» en verde.
(String, TonoDeEtiqueta) estadoDeVencimiento(VencimientoDeActivo v, DiaDeNegocio hoy, int diasDeAviso) {
  if (v.cancelado) return ('Cancelado', TonoDeEtiqueta.gris);
  if (!v.vigente) return ('Renovado', TonoDeEtiqueta.gris);

  final d = v.diasQueFaltan(hoy);

  return switch (d) {
    < 0 => ('Vencido hace ${-d} ${d == -1 ? 'día' : 'días'}', TonoDeEtiqueta.rojo),
    0 => ('Vence hoy', TonoDeEtiqueta.rojo),
    _ when d <= diasDeAviso => ('En $d ${d == 1 ? 'día' : 'días'}', TonoDeEtiqueta.ambar),
    _ => ('Al día', TonoDeEtiqueta.verde),
  };
}

class TablaDeVencimientos extends StatelessWidget {
  const TablaDeVencimientos({
    required this.vencimientos,
    required this.hoy,
    required this.diasDeAviso,
    required this.acciones,
    this.ocupado,
    super.key,
  });

  final List<VencimientoDeActivo> vencimientos;
  final DiaDeNegocio hoy;
  final int diasDeAviso;
  final List<AccionDeRenglon> Function(VencimientoDeActivo v) acciones;

  /// El id del que se está subiendo o bajando.
  final String? ocupado;

  @override
  Widget build(BuildContext context) => TablaSencilla(
    columnas: const [('Documento', 5), ('Vence', 3), ('Estado', 3)],
    vacia: 'No tiene nada que venza.',
    filas: [
      for (final v in vencimientos)
        [
          ArribaYAbajo(
            v.nombre,
            [
              switch (v.documento) {
                final d? => d.nombre,
                null => 'sin documento',
              },
              if (v.nota case final n?) n,
              if (v.cerrado case final c? when v.cancelado) 'motivo: ${c.motivo}',
            ].join(' · '),
            key: Key('vencimiento-${v.nombre}'),
          ),
          Text(diaDeActivo(v.vence), style: AppTypography.body),
          Align(
            alignment: Alignment.centerLeft,
            child: switch (estadoDeVencimiento(v, hoy, diasDeAviso)) {
              (final t, final tono) => Etiqueta(t, tono: tono),
            },
          ),
          MenuDeRenglon(acciones(v), ocupado: ocupado == v.id, key: Key('menu-vencimiento-${v.nombre}-${v.estado}')),
        ],
    ],
  );
}

class TablaDeGastos extends StatelessWidget {
  const TablaDeGastos({required this.gastos, required this.acciones, this.ocupado, this.vacia, super.key});

  final List<GastoDeActivo> gastos;
  final List<AccionDeRenglon> Function(GastoDeActivo g) acciones;
  final String? ocupado;
  final String? vacia;

  @override
  Widget build(BuildContext context) => TablaSencilla(
    columnas: const [('Gasto', 5), ('Fecha', 2), ('Cuenta', 3), ('Importe', 2)],
    vacia: vacia ?? 'Todavía no tiene gastos.',
    filas: [
      for (final g in gastos)
        [
          ArribaYAbajo(
            [g.clase.nombre, if (g.proveedor case final p?) p].join(' · '),
            [
              g.folio,
              if (g.lectura case final l? when l.vigente) l.enTexto,
              if (g.nota case final n?) n,
              if (g.factura != null) 'con factura',
              if (g.cancelado case final c?) 'cancelado: ${c.motivo}',
            ].join(' · '),
            key: Key('gasto-${g.folio}'),
          ),
          Text(diaDeActivo(g.dia), style: AppTypography.body),
          Text(
            [g.cuenta ?? '—', if (!g.conTarjeta && g.forma.isNotEmpty) g.forma].join(' · '),
            style: AppTypography.body,
          ),
          Text(
            importeEnPantalla(g.importeMenores, g.moneda),
            textAlign: TextAlign.right,
            style: AppTypography.bodyStrong.copyWith(
              decoration: g.vigente ? null : TextDecoration.lineThrough,
              color: g.vigente ? null : context.colors.textMuted,
            ),
          ),
          MenuDeRenglon(acciones(g), ocupado: ocupado == g.id, key: Key('menu-gasto-${g.folio}')),
        ],
    ],
  );
}

class TablaDeLecturas extends StatelessWidget {
  const TablaDeLecturas({required this.lecturas, required this.gastos, required this.acciones, this.vacia, super.key});

  final List<Lectura> lecturas;

  /// Para decir con qué gasto se capturó.
  final List<GastoDeActivo> gastos;
  final List<AccionDeRenglon> Function(Lectura l) acciones;
  final String? vacia;

  @override
  Widget build(BuildContext context) => TablaSencilla(
    columnas: const [('Lectura', 3), ('Fecha', 2), ('Quién', 3), ('De dónde', 4)],
    vacia: vacia ?? 'Todavía no se captura ninguna.',
    filas: [
      for (final l in lecturas)
        [
          Text(
            l.enTexto,
            key: Key('lectura-${l.valor}'),
            style: AppTypography.bodyStrong.copyWith(
              decoration: l.vigente ? null : TextDecoration.lineThrough,
              color: l.vigente ? null : context.colors.textMuted,
            ),
          ),
          Text(diaDeActivo(l.dia), style: AppTypography.body),
          ArribaYAbajo(l.quien, l.cuando == null ? '' : fechaYHora(l.cuando!)),
          Text(
            [
              switch (gastos.where((g) => g.id == l.gastoId).firstOrNull) {
                final g? => 'Con el gasto ${g.folio}',
                null => l.gastoId == null ? 'Capturada a mano' : 'Con un gasto',
              },
              if (l.nota case final n?) n,
              if (l.cancelada case final c?) 'cancelada: ${c.motivo}',
            ].join(' · '),
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
          MenuDeRenglon(acciones(l), key: Key('menu-lectura-${l.id}')),
        ],
    ],
  );
}

// C7-4 · QUÉ SE CONTRATÓ, CON SU HORARIO Y SIN DINERO: lo primero que ve quien opera el
// servicio (pantallas aprobadas el 15-dic-2026).

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/leido.dart';
import '../modelos/condicion_comercial.dart';

/// La tarjeta «Puestos contratados».
///
/// Sale del **listado de líneas**, que ya trae la condición vigente de cada una: no pide el
/// historial línea por línea (decisión del dueño del 30-nov-2026).
class PuestosContratados extends StatelessWidget {
  const PuestosContratados({
    required this.lineas,
    required this.modalidades,
    super.key,
  });

  /// Nula si no se pudieron leer.
  final List<LineaComercial>? lineas;

  final Leido<ModalidadDeTurno> modalidades;

  ModalidadDeTurno? _modalidad(CondicionComercial c) =>
      modalidades.filas.where((m) => m.id == c.modalidadId).firstOrNull;

  String _turno(CondicionComercial c) {
    if (!modalidades.sePudo) return modalidades.noSePudo!;

    final nombre = _modalidad(c)?.nombre ?? 'Sin modalidad de turno';
    final periodo = c.periodoDelTurno;

    return periodo == null ? nombre : '$nombre · ${periodo.nombre}';
  }

  /// `07:00 a 19:00`, o los días con su horario cuando el turno es por semana.
  String _horario(CondicionComercial c) {
    final ventana = _modalidad(c)?.ventanaDelTurno(
      c.horaDeCambioMinuto,
      nocturno: c.periodoDelTurno == PeriodoDeTurno.nocturno,
    );

    if (ventana != null) return ventana;
    if (c.horarios.isEmpty) return 'Sin horario semanal fijo';

    return [
      for (final h in c.horarios) '${h.nombreDelDia} ${h.enPantalla}',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) => RisegTarjeta(
    titulo: 'Puestos contratados',
    nota:
        'Qué se contrató, con su horario. Sin dinero: los precios están en '
        '«Contrato y precios».',
    hijo: _contenido(context),
  );

  Widget _contenido(BuildContext context) {
    final colors = context.colors;

    if (lineas == null) {
      return const Text(
        'No se pudieron leer los puestos contratados. Recarga la página para intentarlo '
        'otra vez.',
        style: AppTypography.body,
      );
    }

    // SÓLO PERSONAL: material y equipo no ocupan una plaza ni tienen turno.
    final puestos = [
      for (final l in lineas!)
        if (l.tipo.esPersonal && l.vigente != null && !l.esperaContrato) l,
    ];

    if (puestos.isEmpty) {
      return const Text(
        'Hoy no tiene puestos contratados.',
        style: AppTypography.body,
      );
    }

    final cabeza = AppTypography.caption.copyWith(color: colors.textMuted);

    Widget celda(String texto, TextStyle estilo, {bool derecha = false}) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.sm,
      ),
      child: Text(
        texto,
        style: estilo,
        textAlign: derecha ? TextAlign.right : TextAlign.left,
      ),
    );

    final raya = BoxDecoration(
      border: Border(bottom: BorderSide(color: colors.borderSubtle)),
    );

    return Table(
      key: const Key('puestos-contratados'),
      columnWidths: const {
        0: FlexColumnWidth(3),
        1: FlexColumnWidth(3),
        2: FlexColumnWidth(4),
        3: FlexColumnWidth(1.4),
      },
      children: [
        TableRow(
          decoration: raya,
          children: [
            celda('LÍNEA', cabeza),
            celda('TURNO', cabeza),
            celda('HORARIO', cabeza),
            celda('PLAZAS', cabeza, derecha: true),
          ],
        ),
        for (final l in puestos)
          TableRow(
            decoration: raya,
            children: [
              celda(l.nombre, AppTypography.bodyStrong),
              celda(_turno(l.vigente!), AppTypography.body),
              celda(_horario(l.vigente!), AppTypography.body),
              celda('${l.vigente!.plazas}', AppTypography.body, derecha: true),
            ],
          ),
      ],
    );
  }
}

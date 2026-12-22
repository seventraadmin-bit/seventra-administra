/// Las pestañas **Personal y turnos** (g12-5) y **Otros costos** (g12-8) de la ficha de un evento (12B).
///
/// Lo quitado y lo cancelado va en su propia pestaña, con su motivo: no se borra nada.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../activos/web/presentation/piezas_de_activo.dart' show Pastilla;
import '../../../activos/web/presentation/tablas_de_servicio.dart' show TablaSencilla;
import '../../../finanzas/web/modelos/finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart' show importeEnPantalla;
import '../../../personal/web/presentation/piezas_de_personal.dart' show ArribaYAbajo, Etiqueta, TarjetaConIcono, TonoDeEtiqueta;
import '../modelos/eventos.dart';
import 'dialogos_de_personal.dart' show cruzaLaMedianoche, turnoEnTexto;
import 'piezas_de_eventos.dart';

/// Una opción del menú ⋯ de un renglón.
typedef OpcionDeRenglon = ({String llave, String texto, IconData icono, VoidCallback alPulsar});

/// Lo que se puede hacer desde la pestaña del personal. Nulo: no se puede.
typedef AccionesDePersonal = ({
  VoidCallback? agregar,
  VoidCallback? pagar,
  void Function(PersonaDeEvento p)? corregir,
  void Function(PersonaDeEvento p)? quitar,
  void Function(PersonaDeEvento p, TurnoDeEvento t)? cancelarTurno,
  void Function(PagoDeEvento pago)? revertir,
  void Function(PagoDeEvento pago)? recibo,
});

typedef AccionesDeCostos = ({
  VoidCallback? agregar,
  void Function(CostoDeEvento c)? pagar,
  void Function(CostoDeEvento c)? corregir,
  void Function(CostoDeEvento c)? cancelar,
  void Function(PagoDeEvento pago)? revertir,
});

class MenuDeRenglon extends StatelessWidget {
  const MenuDeRenglon({required this.opciones, super.key});

  final List<OpcionDeRenglon> opciones;

  @override
  Widget build(BuildContext context) => opciones.isEmpty
      ? const SizedBox(width: 40)
      : PopupMenuButton<VoidCallback>(
          tooltip: 'Más',
          icon: const Icon(Icons.more_horiz),
          onSelected: (f) => f(),
          itemBuilder: (_) => [
            for (final o in opciones)
              PopupMenuItem(
                key: Key(o.llave),
                value: o.alPulsar,
                child: Row(spacing: AppSpacing.sm, children: [Icon(o.icono, size: 18), Flexible(child: Text(o.texto))]),
              ),
          ],
        );
}

Widget _cifra(BuildContext context, String texto, {bool tachado = false, bool fuerte = false}) => Text(
  texto,
  textAlign: TextAlign.right,
  style: (fuerte ? AppTypography.bodyStrong : AppTypography.body).copyWith(
    fontFeatures: AppTypography.dataFeatures,
    decoration: tachado ? TextDecoration.lineThrough : null,
    color: tachado ? context.colors.textMuted : null,
  ),
);

/// `Egreso EGR-000123 · Caja chica`.
String comoSePago(Movimiento m) => [
  m.folio,
  if (m.deuda case final d? when d.esTarjeta) d.nombre else if (m.cuenta?.nombre case final c?) c,
].join(' · ');

// ===========================================================================
// Personal y turnos
// ===========================================================================

class PestanaDePersonal extends StatefulWidget {
  const PestanaDePersonal({required this.detalle, required this.acciones, super.key});

  final DetalleDeEvento detalle;
  final AccionesDePersonal acciones;

  @override
  State<PestanaDePersonal> createState() => _PestanaDePersonalState();
}

class _PestanaDePersonalState extends State<PestanaDePersonal> {
  bool _quitados = false;

  DetalleDeEvento get _d => widget.detalle;

  PagoDeEvento? _pagoDe(TurnoDeEvento t) => _d.pagos.where((p) => p.id == t.pagoId).firstOrNull;

  ({String texto, TonoDeEtiqueta tono}) _estado(PersonaDeEvento p, TurnoDeEvento t) => switch (t.estado) {
    _ when !t.vigente => (texto: 'Cancelado', tono: TonoDeEtiqueta.gris),
    EstadoDePago.pagado => (texto: 'Pagado', tono: TonoDeEtiqueta.verde),
    _ when t.nominaFolio != null => switch (t.nominaEstado) {
      'pagada' => (texto: 'Pagado en ${t.nominaFolio}', tono: TonoDeEtiqueta.verde),
      'cerrada' => (texto: 'En ${t.nominaFolio} · cerrada', tono: TonoDeEtiqueta.azul),
      _ => (texto: 'En ${t.nominaFolio}', tono: TonoDeEtiqueta.azul),
    },
    _ when p.como == ComoSeLePaga.nomina => (texto: 'Con su nómina', tono: TonoDeEtiqueta.azul),
    _ => (texto: 'Por pagar', tono: TonoDeEtiqueta.ambar),
  };

  List<OpcionDeRenglon> _opciones(PersonaDeEvento p, TurnoDeEvento t) {
    final a = widget.acciones;
    final pago = _pagoDe(t);

    return [
      if (a.corregir case final f?) (llave: 'personal-corregir-${t.id}', texto: 'Corregir', icono: Icons.edit_outlined, alPulsar: () => f(p)),
      if (a.cancelarTurno case final f? when t.porPagar && p.turnosVigentes.length > 1)
        (llave: 'personal-cancelar-turno-${t.id}', texto: 'Cancelar este turno', icono: Icons.event_busy_outlined, alPulsar: () => f(p, t)),
      if (a.recibo case final f? when pago != null)
        (llave: 'personal-recibo-${t.id}', texto: 'Recibo para firmar', icono: Icons.picture_as_pdf_outlined, alPulsar: () => f(pago)),
      if (a.revertir case final f? when pago != null && pago.vigente)
        (llave: 'personal-revertir-${t.id}', texto: 'Revertir el pago ${pago.egreso.folio}', icono: Icons.undo, alPulsar: () => f(pago)),
      if (a.quitar case final f? when !p.turnosVigentes.any((x) => !x.porPagar))
        (llave: 'personal-quitar-${t.id}', texto: 'Quitar del evento', icono: Icons.person_remove_outlined, alPulsar: () => f(p)),
    ];
  }

  Widget _grupo(String puesto, List<PersonaDeEvento> personas) {
    final colors = context.colors;
    final turnos = [for (final p in personas) ...p.turnosVigentes];
    turnos.sort((a, b) => a.entra.compareTo(b.entra));
    final cruza = turnos.any((t) => cruzaLaMedianoche(t.entra, t.sale));
    final subtitulo = [
      personas.length == 1 ? '1 persona' : '${personas.length} personas',
      if (turnos.firstOrNull case final t?) '${diaDeEvento(t.entra)} ${horaDeEvento(t.entra)}',
      if (cruza) 'cruza la medianoche',
    ].join(' · ');

    return TarjetaConIcono(
      key: Key('personal-grupo-$puesto'),
      icono: Icons.badge_outlined,
      titulo: puesto,
      subtitulo: subtitulo,
      derecha: widget.acciones.agregar == null
          ? null
          : TextButton.icon(onPressed: widget.acciones.agregar, icon: const Icon(Icons.add, size: 18), label: const Text('Agregar')),
      child: TablaSencilla(
        columnas: const [('Persona', 5), ('Turno', 5), ('Pago', 3), ('Cómo se le paga', 3), ('Estado', 3), ('', 1)],
        aLaDerecha: const {2},
        filas: [
          for (final p in personas)
            for (final (i, t) in p.turnos.indexed)
              [
                i == 0 ? ArribaYAbajo(p.nombre, p.quienEs) : Text('', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                ArribaYAbajo(
                  diaDeEvento(t.entra),
                  [
                    turnoEnTexto(t.entra, t.sale),
                    if (t.cancelacion case final c?) 'cancelado: ${c.motivo}',
                  ].join(' · '),
                ),
                _cifra(context, importeEnPantalla(t.pagoMenores), tachado: !t.vigente),
                Text(i == 0 ? '${p.como.nombre}\n${importeEnPantalla(p.tarifaMenores)} ${p.base.unidad}' : '', style: AppTypography.caption),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Etiqueta(_estado(p, t).texto, tono: _estado(p, t).tono, key: Key('personal-estado-${t.id}')),
                ),
                if (t.vigente) MenuDeRenglon(key: Key('personal-mas-${t.id}'), opciones: _opciones(p, t)) else const SizedBox(width: 40),
              ],
        ],
      ),
    );
  }

  Widget _losQuitados(List<PersonaDeEvento> quitados) => TarjetaConIcono(
    key: const Key('personal-quitados'),
    icono: Icons.person_off_outlined,
    titulo: 'Quitados del evento',
    subtitulo: 'Con su motivo, quién y cuándo',
    child: TablaSencilla(
      columnas: const [('Persona', 5), ('Puesto', 4), ('Motivo', 8)],
      vacia: 'No se ha quitado a nadie.',
      filas: [
        for (final p in quitados)
          [
            ArribaYAbajo(p.nombre, p.quienEs),
            Text(p.puesto),
            ArribaYAbajo(
              p.cancelacion?.motivo ?? '',
              [if (p.cancelacion?.quien case final q?) q, if (p.cancelacion?.cuando case final c?) fechaYHora(c)].join(' · '),
            ),
          ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final vigentes = _d.personalVigente;
    final quitados = [
      for (final p in _d.personal)
        if (p.cancelacion != null) p,
    ];

    final porPuesto = <String, List<PersonaDeEvento>>{};
    for (final p in vigentes) {
      porPuesto.putIfAbsent(p.puesto, () => []).add(p);
    }

    final aparte = vigentes.where((p) => p.como == ComoSeLePaga.aparte).fold(0, (s, p) => s + p.porPagarMenores);
    final nomina = vigentes.where((p) => p.como == ComoSeLePaga.nomina).fold(0, (s, p) => s + p.porPagarMenores);
    final total = vigentes.fold(0, (s, p) => s + p.pagoMenores);
    final pagado = total - aparte - nomina;
    final a = widget.acciones;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                Pastilla(
                  key: const Key('personal-van'),
                  texto: 'Van (${vigentes.length})',
                  elegida: !_quitados,
                  alPulsar: () => setState(() => _quitados = false),
                ),
                Pastilla(
                  key: const Key('personal-ver-quitados'),
                  texto: 'Quitados (${quitados.length})',
                  elegida: _quitados,
                  alPulsar: () => setState(() => _quitados = true),
                ),
              ],
            ),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                if (a.pagar case final f? when aparte > 0)
                  RisegButton(
                    key: const Key('personal-pagar'),
                    label: 'Pagar al personal',
                    icon: Icons.payments_outlined,
                    variant: RisegButtonVariant.secondary,
                    onPressed: f,
                  ),
                if (a.agregar case final f?)
                  RisegButton(key: const Key('personal-agregar'), label: 'Agregar persona', icon: Icons.person_add_alt, onPressed: f),
              ],
            ),
          ],
        ),
        if (_quitados)
          _losQuitados(quitados)
        else if (vigentes.isEmpty)
          RisegEmptyState(
            icon: Icons.groups_outlined,
            title: 'Todavía no hay personal en este evento',
            message: 'Agrega a quien va: un empleado o alguien de fuera, su puesto, sus turnos y lo que se le paga.',
            primaryAction: a.agregar == null ? null : RisegButton(label: 'Agregar persona', onPressed: a.agregar),
          )
        else ...[
          for (final MapEntry(:key, :value) in porPuesto.entries) _grupo(key, value),
          Text(
            [
              'Personal: ${importeEnPantalla(total)}',
              if (aparte > 0) '${importeEnPantalla(aparte)} por pagar aparte',
              if (nomina > 0) '${importeEnPantalla(nomina)} con su nómina',
              if (pagado > 0) '${importeEnPantalla(pagado)} pagado',
            ].join(' · '),
            key: const Key('personal-pie'),
            textAlign: TextAlign.right,
            style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures, color: colors.textMuted),
          ),
        ],
      ],
    );
  }
}

// ===========================================================================
// Otros costos
// ===========================================================================

class PestanaDeCostos extends StatefulWidget {
  const PestanaDeCostos({required this.detalle, required this.acciones, this.alAbrirEgreso, super.key});

  final DetalleDeEvento detalle;
  final AccionesDeCostos acciones;
  final void Function(Movimiento m)? alAbrirEgreso;

  @override
  State<PestanaDeCostos> createState() => _PestanaDeCostosState();
}

class _PestanaDeCostosState extends State<PestanaDeCostos> {
  bool _cancelados = false;

  DetalleDeEvento get _d => widget.detalle;

  List<OpcionDeRenglon> _opciones(CostoDeEvento c) {
    final a = widget.acciones;
    final pago = _d.pagos.where((p) => p.id == c.pagoId && p.vigente).firstOrNull;

    return [
      if (a.pagar case final f? when pago == null)
        (llave: 'costo-pagar-${c.id}', texto: 'Pagar', icono: Icons.payments_outlined, alPulsar: () => f(c)),
      if (a.corregir case final f? when pago == null)
        (llave: 'costo-corregir-${c.id}', texto: 'Corregir', icono: Icons.edit_outlined, alPulsar: () => f(c)),
      if (a.revertir case final f? when pago != null)
        (llave: 'costo-revertir-${c.id}', texto: 'Revertir el pago ${pago.egreso.folio}', icono: Icons.undo, alPulsar: () => f(pago)),
      if (a.cancelar case final f? when pago == null)
        (llave: 'costo-cancelar-${c.id}', texto: 'Cancelar el costo', icono: Icons.block, alPulsar: () => f(c)),
    ];
  }

  Widget _pago(Movimiento? m) => switch ((m, widget.alAbrirEgreso)) {
    (null, _) => Text('—', style: AppTypography.body.copyWith(color: context.colors.textMuted)),
    (final m?, final abrir?) => InkWell(
      key: Key('costo-abrir-${m.folio}'),
      onTap: () => abrir(m),
      child: Text(comoSePago(m), style: AppTypography.body.copyWith(color: context.colors.accentText, decoration: TextDecoration.underline)),
    ),
    (final m?, null) => Text(comoSePago(m)),
  };

  /// EVENTUALES 12B — lo que salió de la bodega para el evento: su costo es lo que vale lo entregado.
  Widget _material(List<MaterialDeEvento> material) {
    final vale = material.fold(0, (s, x) => s + x.valeMenores);

    return TarjetaConIcono(
      key: const Key('costos-material'),
      icono: Icons.inventory_2_outlined,
      titulo: _cancelados ? 'Material de entregas canceladas' : 'Material de la bodega',
      subtitulo: _cancelados
          ? 'Ya no cuesta: la entrega se canceló en Compras e inventario'
          : 'Lo que se entregó al evento en Compras e inventario, con lo que vale',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          TablaSencilla(
            columnas: const [('Entrega', 3), ('Fecha', 2), ('Lo que se entregó', 7), ('Vale', 3)],
            aLaDerecha: const {3},
            vacia: 'Todavía no sale material de la bodega para este evento.',
            filas: [
              for (final x in material)
                [
                  ArribaYAbajo(x.folio, x.bodega, key: Key('material-${x.entregaId}')),
                  Text(fechaDeNegocioCorta(x.dia)),
                  Text(x.resumen),
                  _cifra(context, importeEnPantalla(x.valeMenores), tachado: x.cancelada, fuerte: !x.cancelada),
                ],
            ],
          ),
          if (!_cancelados && material.isNotEmpty)
            Text(
              'Vale ${importeEnPantalla(vale)}',
              key: const Key('costos-material-total'),
              textAlign: TextAlign.right,
              style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final vigentes = [
      for (final c in _d.costos)
        if (c.vigente) c,
    ];
    final cancelados = [
      for (final c in _d.costos)
        if (!c.vigente) c,
    ];
    final lista = _cancelados ? cancelados : vigentes;
    final material = [
      for (final x in _d.material)
        if (x.cancelada == _cancelados) x,
    ];
    final cuantoMaterial = _d.material.where((x) => !x.cancelada).length;
    final total = vigentes.fold(0, (s, c) => s + c.importeMenores);
    final porPagar = vigentes.where((c) => c.pago == null).fold(0, (s, c) => s + c.importeMenores);
    final a = widget.acciones;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                Pastilla(
                  key: const Key('costos-vigentes'),
                  texto: 'Vigentes (${vigentes.length + cuantoMaterial})',
                  elegida: !_cancelados,
                  alPulsar: () => setState(() => _cancelados = false),
                ),
                Pastilla(
                  key: const Key('costos-cancelados'),
                  texto: 'Cancelados (${cancelados.length + _d.material.length - cuantoMaterial})',
                  elegida: _cancelados,
                  alPulsar: () => setState(() => _cancelados = true),
                ),
              ],
            ),
            if (a.agregar case final f?)
              RisegButton(key: const Key('costos-agregar'), label: 'Agregar costo', icon: Icons.add, onPressed: f),
          ],
        ),
        TarjetaConIcono(
          key: const Key('costos-tabla'),
          icono: Icons.receipt_outlined,
          titulo: _cancelados ? 'Costos cancelados' : 'Otros costos',
          subtitulo: _cancelados
              ? 'Con su motivo, quién y cuándo'
              : 'Transporte, alimentos, renta de equipo, material: todo lo que cuesta el evento además del personal',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              TablaSencilla(
                columnas: const [('Concepto', 5), ('Fecha', 2), ('Monto', 3), ('Cómo se pagó', 4), ('Estado', 3), ('', 1)],
                aLaDerecha: const {2},
                vacia: _cancelados ? 'No hay costos cancelados.' : 'Todavía no hay otros costos.',
                filas: [
                  for (final c in lista)
                    [
                      ArribaYAbajo(c.concepto, [
                        if (c.detalle case final d?) d,
                        if (c.cancelacion case final x?) 'cancelado: ${x.motivo}',
                      ].join(' · ')),
                      Text(fechaDeNegocioCorta(c.dia)),
                      _cifra(context, importeEnPantalla(c.importeMenores), tachado: !c.vigente, fuerte: c.vigente),
                      _pago(c.pago),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Etiqueta(
                          key: Key('costo-estado-${c.id}'),
                          switch (c.estado) {
                            _ when !c.vigente => 'Cancelado',
                            EstadoDePago.pagado => 'Pagado',
                            _ => 'Por pagar',
                          },
                          tono: switch (c.estado) {
                            _ when !c.vigente => TonoDeEtiqueta.gris,
                            EstadoDePago.pagado => TonoDeEtiqueta.verde,
                            _ => TonoDeEtiqueta.ambar,
                          },
                        ),
                      ),
                      if (c.vigente) MenuDeRenglon(key: Key('costo-mas-${c.id}'), opciones: _opciones(c)) else const SizedBox(width: 40),
                    ],
                ],
              ),
              if (!_cancelados && vigentes.isNotEmpty)
                Text(
                  'Total ${importeEnPantalla(total)}${porPagar > 0 ? ' · ${importeEnPantalla(porPagar)} por pagar' : ' · todo pagado'}',
                  key: const Key('costos-total'),
                  textAlign: TextAlign.right,
                  style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                ),
            ],
          ),
        ),
        if (!_cancelados || material.isNotEmpty) _material(material),
        if (!_cancelados)
          LayoutBuilder(
            builder: (context, caja) {
              final tarjetas = [
                TarjetaConIcono(
                  key: const Key('costos-pagar-nota'),
                  icono: Icons.payments_outlined,
                  titulo: 'Pagar',
                  child: Text(
                    'Cada costo se paga desde aquí, de una cuenta, una caja o una tarjeta: queda como egreso de Finanzas '
                    'ligado al evento.',
                    style: AppTypography.body.copyWith(color: colors.textMuted),
                  ),
                ),
                TarjetaConIcono(
                  key: const Key('costos-inventario-nota'),
                  icono: Icons.inventory_2_outlined,
                  titulo: 'Del inventario',
                  child: Text(
                    'Si el material sale de tu bodega, se entrega al evento en Compras e inventario y su costo aparece '
                    'aquí solo. No es un pago.',
                    style: AppTypography.body.copyWith(color: colors.textMuted),
                  ),
                ),
              ];

              return caja.maxWidth < 760
                  ? Column(spacing: AppSpacing.md, children: tarjetas)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.md,
                      children: [for (final t in tarjetas) Expanded(child: t)],
                    );
            },
          ),
      ],
    );
  }
}

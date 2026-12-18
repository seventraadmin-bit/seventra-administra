/// **NÓMINA 8B** — una nómina abierta (p8c-1 y p8c-8): su portada con el total y lo que se puede
/// hacer, el aviso de lo que falta decidir, y tres pestañas: las personas con su renglón, quién
/// quedó fuera y el historial. Tocar a una persona abre su renglón.
///
/// Ver pide `payroll.read`; revisar y actualizar desde Personal, `nomina.modificar`; cerrar,
/// `payroll.close`; corregir una cerrada, `nomina.corregir`; cancelar, `nomina.cancelar`.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/nomina_repositorio_http.dart';
import '../modelos/nomina.dart';
import 'dialogos_de_nomina.dart';
import 'dialogos_de_revision.dart';
import 'piezas_de_personal.dart';

/// Lo que puede hacer con una nómina, además de verla.
typedef PermisosDeRevision = ({bool modificar, bool cerrar, bool corregir, bool cancelar});

enum _Pestana { personas, fuera, historial }

class NominaDetalleWeb extends StatefulWidget {
  const NominaDetalleWeb({
    required this.repositorio,
    required this.empresaId,
    required this.nominaId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    this.alConocerElNombre,
    this.alVerExpediente,
    super.key,
  });

  final NominaRepositorioHttp repositorio;
  final String empresaId;
  final String nominaId;
  final PermisosDeRevision permisos;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre)? alConocerElNombre;
  final ValueChanged<String>? alVerExpediente;

  @override
  State<NominaDetalleWeb> createState() => _NominaDetalleState();
}

class _NominaDetalleState extends State<NominaDetalleWeb> {
  DetalleDeNomina? _nomina;
  List<SucesoDeNomina>? _historial;
  Failure? _fallo;
  _Pestana _pestana = _Pestana.personas;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(NominaDetalleWeb antes) {
    super.didUpdateWidget(antes);

    if (antes.nominaId != widget.nominaId || antes.empresaId != widget.empresaId) {
      _nomina = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.nominaId;
    setState(() => _fallo = null);

    final leida = await widget.repositorio.detalle(widget.empresaId, id);

    if (!mounted || id != widget.nominaId) return;

    leida.when(
      ok: (n) {
        _poner(n);
        widget.alConocerElNombre?.call(n.id, n.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  void _poner(DetalleDeNomina n) {
    setState(() {
      _nomina = n;
      _historial = null;
    });
    _leerHistorial(n.id);
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historial(widget.empresaId, id);
    if (!mounted || id != widget.nominaId) return;

    // SIN HISTORIAL SE VE TODO LO DEMÁS: la pestaña lo dice.
    setState(() => _historial = leido.when(ok: (h) => h, failure: (_) => const <SucesoDeNomina>[]));
  }

  DondeDeNomina? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  bool get _puedeRevisar => _nomina!.enBorrador && widget.permisos.modificar && _donde != null;
  bool get _puedeCorregir => _nomina!.cerrada && widget.permisos.corregir && _donde != null;

  bool get _puedeCancelar =>
      (_nomina!.enBorrador || _nomina!.cerrada) && widget.permisos.cancelar && _donde != null;

  /// Tras un cambio: lo que devolvió el motor. Si no devolvió nada, pudo ser que alguien más la
  /// cambió: se vuelve a leer.
  Future<void> _tras(DetalleDeNomina? hecha, String aviso) async {
    if (!mounted) return;
    if (hecha == null) return _cargar();

    _poner(hecha);
    RisegFeedback.showSuccess(context, aviso);
  }

  Future<void> _abrirRenglon(RenglonDeNomina r) async {
    final n = _nomina!;
    final modo = _puedeRevisar
        ? ModoDelRenglon.revisar
        : _puedeCorregir
        ? ModoDelRenglon.corregir
        : ModoDelRenglon.ver;

    final hecha = await mostrarRenglonDeNomina(
      context,
      donde: _donde,
      nomina: n,
      renglon: r,
      modo: modo,
      alVerExpediente: widget.alVerExpediente,
    );

    if (hecha != null) {
      await _tras(hecha, modo == ModoDelRenglon.corregir
          ? 'Se corrigió el renglón de ${r.nombre}.'
          : 'Se guardó el renglón de ${r.nombre}.');
    } else if (modo != ModoDelRenglon.ver) {
      // Pudo rechazarse porque alguien más la cambió: lo de la pantalla no debe quedarse viejo.
      await _cargar();
    }
  }

  Future<void> _actualizar() async {
    final hecha = await mostrarActualizarDesdePersonal(context, donde: _donde!, nomina: _nomina!);
    await _tras(hecha, 'La nómina quedó al día con Personal.');
  }

  Future<void> _cerrar() async {
    final hecha = await mostrarCerrarNomina(context, donde: _donde!, nomina: _nomina!);
    await _tras(hecha, 'La nómina quedó cerrada: sus importes ya están fijos.');
  }

  Future<void> _cancelar() async {
    final hecha = await mostrarCancelarNomina(context, donde: _donde!, nomina: _nomina!);
    await _tras(hecha, 'La nómina quedó cancelada. Su periodo quedó libre.');
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => switch ((_nomina, _fallo)) {
    (final n?, _) => _contenido(n),
    (_, final f?) => RisegEmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'No se pudo abrir la nómina',
      message: f is ApiHttpFailure && f.statusCode == 404 ? 'Ya no está en esta empresa.' : MensajesHumanos.deEmpresa(f),
      primaryAction: RisegButton(label: 'Volver a las nóminas', onPressed: widget.alVolver),
    ),
    _ => const Padding(
      padding: EdgeInsets.all(AppSpacing.xxl),
      child: Center(child: CircularProgressIndicator()),
    ),
  };

  Widget _contenido(DetalleDeNomina n) {
    final colors = context.colors;

    return Column(
      key: const Key('nomina-detalle'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        _portada(n),
        if (n.cancelacion case final c?)
          CajaDeAviso(
            key: const Key('nomina-cancelada'),
            mensaje: [
              'Se canceló',
              if (c.cuando case final x?) ' el ${fechaCorta(x)}',
              if (c.quien case final q?) ' · $q',
              ': ${c.motivo}',
            ].join(),
          ),
        if (n.enBorrador && n.pendientes > 0) _avisoDePendientes(n),
        if (n.enBorrador && n.porRevisar > 0) _avisoPorRevisar(n),
        Align(
          alignment: Alignment.centerLeft,
          child: _Pestanas(
            elegida: _pestana,
            opciones: [
              (_Pestana.personas, 'Personas (${n.renglones.length})'),
              (_Pestana.fuera, 'Quedaron fuera (${n.fuera.length})'),
              (_Pestana.historial, 'Historial'),
            ],
            alElegir: (p) => setState(() => _pestana = p),
          ),
        ),
        switch (_pestana) {
          _Pestana.personas => _personas(n),
          _Pestana.fuera => _fuera(n),
          _Pestana.historial => _historialDe(n),
        },
        if (_pestana == _Pestana.personas)
          Text(
            n.enBorrador
                ? 'Haz clic en una persona para revisar su renglón. Mientras está en borrador, todo se puede '
                      'cambiar; lo que captures a mano se queda aunque actualices desde Personal.'
                : n.cerrada
                ? 'Está cerrada: sus importes ya no cambian con Personal. Para cambiar algo, abre a la persona y '
                      'corrígelo con motivo.'
                : 'Ya sólo se consulta.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        if (_pestana == _Pestana.historial) _alPie(n),
      ],
    );
  }

  // --- La portada ---------------------------------------------------------

  Widget _portada(DetalleDeNomina n) {
    final porDia = n.renglones.where((r) => r.porDia).length;
    final faltas = n.renglones.fold(0, (s, r) => s + r.faltasQueCuentan);
    final descuentosExtra = n.renglones.fold(0, (s, r) => s + r.ajustes.where((a) => !a.esPago).length);
    final pagosExtra = n.renglones.fold(0, (s, r) => s + r.ajustes.where((a) => a.esPago).length);
    final conBonos = {
      for (final r in n.renglones)
        for (final b in r.bonos)
          if (b.montoMenores > 0) b.nombre,
    };

    final vidrios = n.enBorrador || n.estado == EstadoDeNomina.cancelada
        ? [
            Vidrio(
              'Personas',
              key: const Key('nomina-vidrio-personas'),
              valor: '${n.renglones.length}',
              nota: porDia == 0
                  ? 'Todas con sueldo mensual'
                  : '${n.renglones.length - porDia} con sueldo mensual · $porDia por día',
              grande: true,
            ),
            Vidrio(
              'Sueldos',
              valor: importeEnPantalla(n.sueldosMenores, n.moneda),
              nota: '${n.fin.diasDesde(n.inicio) + 1} días del periodo',
              grande: true,
            ),
            Vidrio(
              'Bonos y otros pagos',
              valor: importeEnPantalla(n.bonosYPagosMenores, n.moneda),
              nota: [
                if (conBonos.isNotEmpty) conBonos.take(2).join(', '),
                if (pagosExtra > 0) pagosExtra == 1 ? '1 pago extra' : '$pagosExtra pagos extra',
              ].join(' y ').ifEmpty('Ninguno'),
              grande: true,
            ),
            Vidrio(
              'Descuentos',
              key: const Key('nomina-vidrio-descuentos'),
              valor: importeEnPantalla(n.descuentosMenores, n.moneda),
              // LO QUE SUMA, dicho completo: una falta y un uniforme no son «1 falta».
              nota: switch ((faltas, descuentosExtra)) {
                (0, 0) => 'Sin faltas ni descuentos',
                _ => [
                  if (faltas > 0) faltas == 1 ? '1 falta' : '$faltas faltas',
                  if (descuentosExtra > 0) descuentosExtra == 1 ? '1 descuento más' : '$descuentosExtra descuentos más',
                ].join(' y '),
              },
              grande: true,
            ),
          ]
        : [
            Vidrio('Personas', valor: '${n.renglones.length}', grande: true),
            Vidrio(
              'Cerrada',
              key: const Key('nomina-vidrio-cerrada'),
              valor: n.cerradaEl == null ? '—' : _diaDeLaSemanaYFecha(n.cerradaEl!),
              nota: n.cerradaPor == null ? null : 'por ${n.cerradaPor}',
              grande: true,
            ),
            Vidrio(
              'Correcciones',
              key: const Key('nomina-vidrio-correcciones'),
              valor: '${n.correcciones}',
              nota: n.correcciones == 0 ? 'ninguna' : 'con su motivo',
              grande: true,
            ),
            Vidrio(
              'Pagado',
              valor: importeEnPantalla(n.estado == EstadoDeNomina.pagada ? n.totalMenores : 0, n.moneda),
              nota: 'se paga el ${diaDePagoCorto(n.pago)}',
              grande: true,
            ),
          ];

    final botones = [
      if (_puedeRevisar)
        BotonDePortada(
          key: const Key('nomina-actualizar'),
          texto: 'Actualizar desde Personal',
          icono: Icons.sync,
          contorno: true,
          alPulsar: _actualizar,
        ),
      if (n.enBorrador && widget.permisos.cerrar && _donde != null)
        BotonDePortada(
          key: const Key('nomina-cerrar'),
          texto: 'Cerrar nómina',
          icono: Icons.lock_outline,
          alPulsar: _cerrar,
        ),
      if (_puedeCancelar)
        n.enBorrador
            ? MenuDePortada(
                key: const Key('nomina-mas'),
                texto: '',
                icono: Icons.more_horiz,
                contorno: true,
                acciones: [
                  RisegMenuAction(
                    key: const Key('nomina-cancelar'),
                    label: 'Cancelar nómina',
                    icon: Icons.cancel_outlined,
                    destructive: true,
                    onTap: _cancelar,
                  ),
                ],
              )
            : BotonDePortada(
                key: const Key('nomina-cancelar'),
                texto: 'Cancelar nómina',
                icono: Icons.cancel_outlined,
                alPulsar: _cancelar,
              ),
    ];

    return PortadaAzul(
      key: const Key('nomina-detalle-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,
                  children: [
                    RotuloClaro('${n.folio} · ${n.calendario} · ${n.frecuencia.nombre}'.toUpperCase()),
                    Text(
                      periodoDeNominaEnPalabras(n.frecuencia, n.inicio, n.fin),
                      style: AppTypography.heading1.copyWith(color: Colors.white),
                    ),
                    TextoClaro('Se paga el ${diaDePagoCorto(n.pago)}'),
                  ],
                ),
              ),
              _EstadoEnLaPortada(n.estado),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const TextoClaro('Total a pagar'),
                  DineroEnGrande(n.totalMenores, moneda: n.moneda, key: const Key('nomina-total')),
                ],
              ),
              if (botones.isNotEmpty) Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.xs, children: botones),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.sm,
                    children: [for (final v in vidrios) Expanded(child: v)],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _avisoDePendientes(DetalleDeNomina n) {
    final primera = [
      for (final r in n.renglones)
        for (final f in r.faltasCubiertas)
          if (f.pendiente) (r, f),
    ];
    final (r, f) = primera.first;
    final cuantas = n.pendientes == 1 ? '1 falta cubierta por decidir' : '${n.pendientes} faltas cubiertas por decidir';

    return _Aviso(
      key: const Key('nomina-aviso-pendientes'),
      icono: Icons.event_busy_outlined,
      titulo: cuantas,
      texto: '${r.nombre} faltó el ${diaYMes(f.dia)}'
          '${f.cubrio == null ? '' : ' y lo cubrió ${f.cubrio}'} (${f.folio}). Decide si se descuenta antes de cerrar.',
      accion: _puedeRevisar ? 'Revisar' : null,
      alPulsar: () => _abrirRenglon(r),
    );
  }

  Widget _avisoPorRevisar(DetalleDeNomina n) {
    final r = n.renglones.firstWhere((r) => r.porRevisar != null);

    return _Aviso(
      key: const Key('nomina-aviso-por-revisar'),
      icono: Icons.person_search_outlined,
      titulo: n.porRevisar == 1 ? '1 persona por revisar' : '${n.porRevisar} personas por revisar',
      texto: '${r.nombre}: ${r.porRevisar}',
      accion: _puedeRevisar ? 'Revisar' : null,
      alPulsar: () => _abrirRenglon(r),
    );
  }

  // --- Las personas -------------------------------------------------------

  Widget _personas(DetalleDeNomina n) {
    final colors = context.colors;

    String dias(RenglonDeNomina r) => switch (r) {
      _ when r.porDia => '${r.diasTrabajados ?? 0} · por día',
      _ when r.faltasQueCuentan > 0 =>
        '${r.diasPagables} · ${r.faltasQueCuentan == 1 ? '1 falta' : '${r.faltasQueCuentan} faltas'}',
      _ => '${r.diasPagables}',
    };

    String oGuion(int menores) => menores == 0 ? '—' : importeEnPantalla(menores, n.moneda);

    return RisegTarjeta(
      hijo: RisegTableBase<RenglonDeNomina>(
        key: const Key('nomina-personas'),
        loading: false,
        rows: n.renglones,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: _abrirRenglon,
        emptyState: const RisegEmptyState(
          icon: Icons.groups_outlined,
          title: 'Nadie en esta nómina',
          message: 'Actualízala desde Personal o cancélala.',
        ),
        columns: [
          RisegColumn(
            label: 'PERSONA',
            cellBuilder: (r) => Row(
              key: Key('nomina-renglon-${r.numero}'),
              spacing: AppSpacing.sm,
              children: [
                InicialesRedondas(id: r.empleadoId, nombre: r.nombre, lado: 38),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.nombre, style: AppTypography.bodyStrong, overflow: TextOverflow.ellipsis),
                      Text('No. ${r.numero}', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          RisegColumn(label: 'DÍAS', width: 120, cellBuilder: (r) => Text(dias(r))),
          _dinero('SUELDO', (r) => importeEnPantalla(r.sueldoMenores, n.moneda)),
          _dinero('BONOS Y PAGOS', (r) => oGuion(r.bonosYPagosMenores)),
          _dinero('DESCUENTOS', (r) => oGuion(r.descuentosMenores)),
          _dinero('TOTAL', (r) => importeEnPantalla(r.totalMenores, n.moneda), fuerte: true),
          RisegColumn(
            label: 'ESTADO',
            width: 130,
            cellBuilder: (r) => Etiqueta(
              key: Key('nomina-estado-${r.numero}'),
              r.estado.nombre,
              tono: switch (r.estado) {
                EstadoDelRenglon.lista => TonoDeEtiqueta.verde,
                EstadoDelRenglon.porDecidir => TonoDeEtiqueta.ambar,
                EstadoDelRenglon.porRevisar => TonoDeEtiqueta.rojo,
              },
            ),
          ),
        ],
      ),
    );
  }

  RisegColumn<RenglonDeNomina> _dinero(String titulo, String Function(RenglonDeNomina) valor, {bool fuerte = false}) =>
      RisegColumn(
        label: titulo,
        width: 140,
        alignment: TextAlign.right,
        cellBuilder: (r) => Text(
          valor(r),
          style: (fuerte ? AppTypography.bodyStrong : AppTypography.body).copyWith(
            fontFeatures: AppTypography.dataFeatures,
          ),
        ),
      );

  // --- Quedaron fuera -----------------------------------------------------

  Widget _fuera(DetalleDeNomina n) {
    final colors = context.colors;

    if (n.fuera.isEmpty) {
      return const RisegTarjeta(
        hijo: RisegEmptyState(
          icon: Icons.check_circle_outline,
          title: 'Nadie quedó fuera',
          message: 'Todas las personas con calendario y sueldo entraron.',
        ),
      );
    }

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, f) in n.fuera.indexed)
            Container(
              key: Key('nomina-fuera-${f.numero}'),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle)),
              ),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  InicialesRedondas(id: f.empleadoId, nombre: f.nombre, lado: 34),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${f.nombre} · No. ${f.numero}', style: AppTypography.bodyStrong),
                        Text(f.motivo, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                      ],
                    ),
                  ),
                  if (widget.alVerExpediente case final abrir?)
                    TextButton(
                      key: Key('nomina-fuera-${f.numero}-expediente'),
                      onPressed: () => abrir(f.empleadoId),
                      child: const Text('Ver expediente'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // --- El historial -------------------------------------------------------

  Widget _historialDe(DetalleDeNomina n) {
    final colors = context.colors;
    final historial = _historial;

    if (historial == null) return const LinearProgressIndicator();

    if (historial.isEmpty) {
      return const RisegTarjeta(
        hijo: RisegEmptyState(
          icon: Icons.history,
          title: 'Sin historial',
          message: 'No se pudo leer, o todavía no hay pasos que contar.',
        ),
      );
    }

    return RisegTarjeta(
      hijo: Column(
        key: const Key('nomina-historial'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, s) in historial.indexed)
            Container(
              key: Key('nomina-suceso-$i'),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.md,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: _Punto(s.tipo),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.titulo, style: AppTypography.bodyStrong),
                        Text(
                          [
                            if (s.quien case final q?) q,
                            if (s.cuando case final c?) fechaYHora(c),
                            ...s.cambios,
                            if (s.motivo case final m?) '«$m»',
                          ].join(' · '),
                          style: AppTypography.caption.copyWith(color: colors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (s.totalMenores case final t?)
                    Text(
                      importeEnPantalla(t, n.moneda),
                      style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Al pie del historial (p8c-8): qué pasa al cancelar y quién puede hacer qué.
  Widget _alPie(DetalleDeNomina n) {
    final tarjetas = [
      TarjetaConIcono(
        icono: Icons.cancel_outlined,
        titulo: 'Cancelar nómina',
        subtitulo: 'Sólo si todavía no tiene ningún pago',
        child: Text(
          'Pide motivo. La nómina queda en la pestaña Canceladas con su motivo, nada se borra, y su '
          'periodo queda libre para generarla otra vez.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ),
      TarjetaConIcono(
        icono: Icons.lock_outline,
        titulo: 'Quién puede hacer qué',
        subtitulo: 'Permisos de nómina',
        child: Text(
          'Ver: ver nómina · Armar y actualizar: modificar · Cerrar: cerrar · Corregir una cerrada: '
          'corregir · Cancelar: cancelar.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 760
          ? Column(spacing: AppSpacing.md, children: tarjetas)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [for (final t in tarjetas) Expanded(child: t)],
            ),
    );
  }
}

String _diaDeLaSemanaYFecha(DateTime d) {
  const dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
  const meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  return '${dias[d.weekday - 1]} ${d.day}/${meses[d.month - 1]}';
}

extension on String {
  String ifEmpty(String otro) => isEmpty ? otro : this;
}

// ===========================================================================
// Piezas
// ===========================================================================

class _EstadoEnLaPortada extends StatelessWidget {
  const _EstadoEnLaPortada(this.estado);

  final EstadoDeNomina estado;

  @override
  Widget build(BuildContext context) {
    final (fondo, tinta) = switch (estado) {
      EstadoDeNomina.borrador => (const Color(0xFFFDF1DC), const Color(0xFF8A5A00)),
      EstadoDeNomina.cerrada => (Colors.white, AppColors.accent600),
      EstadoDeNomina.pagada => (const Color(0xFFDDF3E4), const Color(0xFF1B6B3A)),
      EstadoDeNomina.cancelada => (const Color(0xFFE9E9EC), const Color(0xFF4A4A55)),
    };

    return Container(
      key: const Key('nomina-estado'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: fondo, borderRadius: AppRadius.fullRadius),
      child: Text(estado.nombre, style: AppTypography.bodyStrong.copyWith(color: tinta)),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({
    required this.icono,
    required this.titulo,
    required this.texto,
    required this.alPulsar,
    this.accion,
    super.key,
  });

  final IconData icono;
  final String titulo;
  final String texto;
  final String? accion;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.warningBg,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.warning.withValues(alpha: 0.5)),
      ),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Icon(icono, color: colors.warning),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong.copyWith(color: colors.warning)),
                Text(texto, style: AppTypography.caption.copyWith(color: colors.textPrimary)),
              ],
            ),
          ),
          if (accion case final a?)
            TextButton.icon(
              key: Key('${(key as ValueKey<String>?)?.value ?? 'aviso'}-accion'),
              onPressed: alPulsar,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: Text(a),
            ),
        ],
      ),
    );
  }
}

class _Punto extends StatelessWidget {
  const _Punto(this.tipo);

  final String tipo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return switch (tipo) {
      'cerrada' => _circulo(colors.success, relleno: true),
      'corregida' => _circulo(colors.accent, relleno: false),
      'cancelada' => _circulo(colors.error, relleno: true),
      _ => _circulo(colors.textMuted, relleno: true),
    };
  }

  Widget _circulo(Color color, {required bool relleno}) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: relleno ? color : Colors.transparent,
      border: Border.all(color: color, width: 2.5),
    ),
  );
}

class _Pestanas extends StatelessWidget {
  const _Pestanas({required this.elegida, required this.opciones, required this.alElegir});

  final _Pestana elegida;
  final List<(_Pestana, String)> opciones;
  final ValueChanged<_Pestana> alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final (valor, texto) in opciones)
          Material(
            key: Key('nomina-pestana-${valor.name}'),
            color: valor == elegida ? colors.textPrimary : colors.surface,
            shape: StadiumBorder(side: BorderSide(color: valor == elegida ? colors.textPrimary : colors.borderSubtle)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => alElegir(valor),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                child: Text(
                  texto,
                  style: (valor == elegida ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                    color: valor == elegida ? colors.surface : colors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

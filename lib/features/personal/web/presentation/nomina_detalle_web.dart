/// **NÓMINA 8B** — una nómina abierta (p8c-1 y p8c-8): su portada con el total y lo que se puede
/// hacer, el aviso de lo que falta decidir, y tres pestañas: las personas con su renglón, quién
/// quedó fuera y el historial. Tocar a una persona abre su renglón.
///
/// Ver pide `payroll.read`; revisar y actualizar desde Personal, `nomina.modificar`; cerrar,
/// `payroll.close`; corregir una cerrada, `nomina.corregir`; cancelar, `nomina.cancelar`.
library;

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/nomina_repositorio_http.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/nomina.dart';
import '../modelos/pagos_de_nomina.dart';
import 'dialogos_de_nomina.dart';
import 'dialogos_de_pago.dart';
import 'dialogos_de_revision.dart';
import 'piezas_de_personal.dart';

/// Lo que puede hacer con una nómina, además de verla.
typedef PermisosDeRevision = ({
  bool modificar,
  bool cerrar,
  bool corregir,
  bool cancelar,
  bool registrarPago,
  bool corregirPago,
  bool cancelarPago,
});

enum _Pestana { personas, pagos, canceladas, fuera, historial }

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
    this.personal,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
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

  /// NÓMINA 8C — para capturar los datos bancarios de quien no tiene, al pagar. Nulo sin
  /// `personal.sensitive.manage`.
  final PersonalRepositorioHttp? personal;

  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<NominaDetalleWeb> createState() => _NominaDetalleState();
}

class _NominaDetalleState extends State<NominaDetalleWeb> {
  DetalleDeNomina? _nomina;
  List<SucesoDeNomina>? _historial;
  PagosDeNomina? _pagos;
  Failure? _fallo;

  /// Qué PDF se está bajando: 'dispersion' o 'recibos'.
  String? _bajando;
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
    if (n.sePaga || n.estado == EstadoDeNomina.cancelada) _leerPagos(n.id);
  }

  Future<void> _leerPagos(String id) async {
    final leidos = await widget.repositorio.pagos(widget.empresaId, id);
    if (!mounted || id != widget.nominaId) return;

    setState(() => _pagos = leidos.when(ok: (p) => p, failure: (_) => PagosDeNomina.vacios));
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

  DondePagar? get _dondePagar => switch (widget.guardia) {
    final g? => (
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      guardia: g,
      personal: widget.personal,
      elegir: widget.elegir,
      abrir: widget.abrir,
    ),
    null => null,
  };

  PermisosDePago get _permisosDePago => (
    registrar: widget.permisos.registrarPago,
    corregir: widget.permisos.corregirPago,
    cancelar: widget.permisos.cancelarPago,
  );

  bool get _puedePagar => _nomina!.cerrada && widget.permisos.registrarPago && _dondePagar != null;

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

  Future<void> _pagarUnoPorUno() async {
    final cambio = await mostrarPagarUnoPorUno(
      context,
      donde: _dondePagar!,
      nomina: _nomina!,
      pagos: _pagos ?? PagosDeNomina.vacios,
      permisos: _permisosDePago,
    );
    if (cambio == true && mounted) await _cargar();
  }

  Future<void> _abrirPago(PagoDeNomina p) async {
    final donde = _dondePagar;
    if (donde == null) return;

    final cambio = await mostrarPagoDeNomina(
      context,
      donde: donde,
      nomina: _nomina!,
      pago: p,
      permisos: _permisosDePago,
    );
    if (cambio == true && mounted) await _cargar();
  }

  Future<void> _bajar(String cual) async {
    final n = _nomina!;
    setState(() => _bajando = cual);

    final r = cual == 'dispersion'
        ? await widget.repositorio.bajarDispersion(widget.empresaId, n)
        : await widget.repositorio.bajarRecibos(widget.empresaId, n);
    if (!mounted) return;

    setState(() => _bajando = null);
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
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
        if (n.enBorrador && n.descuentosPorDecidir > 0) _avisoDeDescuentos(n),
        if (n.enBorrador && n.porRevisar > 0) _avisoPorRevisar(n),
        if (n.cerrada && n.renglones.any((r) => r.cuentaEnPantalla == null && !r.pagado)) _avisoSinBanco(n),
        Align(
          alignment: Alignment.centerLeft,
          child: _Pestanas(
            elegida: _pestana,
            opciones: [
              (_Pestana.personas, 'Personas (${n.renglones.length})'),
              if (n.sePaga) (_Pestana.pagos, 'Pagos (${_pagos?.vigentes.length ?? 0})'),
              if (_pagos?.cancelados case final c? when c.isNotEmpty)
                (_Pestana.canceladas, 'Pagos cancelados (${c.length})'),
              (_Pestana.fuera, 'Quedaron fuera (${n.fuera.length})'),
              (_Pestana.historial, 'Historial'),
            ],
            alElegir: (p) => setState(() => _pestana = p),
          ),
        ),
        switch (_pestana) {
          _Pestana.personas => _personas(n),
          _Pestana.pagos => _listaDePagos(n, _pagos?.vigentes, cancelados: false),
          _Pestana.canceladas => _listaDePagos(n, _pagos?.cancelados, cancelados: true),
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
                      'corrígelo con motivo. La nómina queda «Pagada» sola cuando a todos se les pagó lo que les toca.'
                : 'Ya sólo se consulta.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        if (_pestana == _Pestana.pagos)
          Text(
            'Cada pago sale de una cuenta y es un egreso en Finanzas. Haz clic en uno para ver a quién cubrió, '
            'subir su comprobante, corregirlo o cancelarlo.',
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
    // EVENTUALES 12B — los turnos de eventos que entran solos con su nómina.
    final turnosDeEventos = n.renglones.fold(0, (s, r) => s + r.turnosDeEventos.length);
    // NÓMINA 8D — los pagos de préstamos y descuentos al personal que esta nómina cobra.
    final programados = n.renglones.fold(0, (s, r) => s + r.cobros.where((c) => c.cobraMenores > 0).length);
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
                if (turnosDeEventos > 0)
                  turnosDeEventos == 1 ? '1 turno de evento' : '$turnosDeEventos turnos de eventos',
              ].join(' y ').ifEmpty('Ninguno'),
              grande: true,
            ),
            Vidrio(
              'Descuentos',
              key: const Key('nomina-vidrio-descuentos'),
              valor: importeEnPantalla(n.descuentosMenores, n.moneda),
              // LO QUE SUMA, dicho completo: una falta y un uniforme no son «1 falta».
              nota: switch ((faltas, descuentosExtra + programados)) {
                (0, 0) => 'Sin faltas ni descuentos',
                _ => [
                  if (faltas > 0) faltas == 1 ? '1 falta' : '$faltas faltas',
                  if (descuentosExtra > 0) descuentosExtra == 1 ? '1 descuento más' : '$descuentosExtra descuentos más',
                  if (programados > 0) programados == 1 ? '1 pago de préstamo o descuento' : '$programados pagos de préstamos o descuentos',
                ].join(' y '),
              },
              grande: true,
            ),
          ]
        : [
            Vidrio(
              'Le toca a todos',
              key: const Key('nomina-vidrio-le-toca'),
              valor: importeEnPantalla(n.totalMenores, n.moneda),
              nota: n.renglones.length == 1 ? '1 persona' : '${n.renglones.length} personas',
              grande: true,
            ),
            Vidrio(
              'Pagado',
              key: const Key('nomina-vidrio-pagado'),
              valor: importeEnPantalla(n.pagadoMenores, n.moneda),
              nota: switch (_pagos?.vigentes.length) {
                null => null,
                0 => 'todavía nada',
                1 => 'en 1 pago · 1 egreso',
                final p => 'en $p pagos · $p egresos',
              },
              grande: true,
            ),
            Vidrio(
              'Falta',
              key: const Key('nomina-vidrio-falta'),
              valor: importeEnPantalla(n.porPagarMenores, n.moneda),
              nota: _quienesFaltan(n),
              grande: true,
            ),
            Vidrio(
              'Cerrada',
              key: const Key('nomina-vidrio-cerrada'),
              valor: n.cerradaEl == null ? '—' : _diaDeLaSemanaYFecha(n.cerradaEl!),
              nota: [
                if (n.cerradaPor case final q?) 'por $q',
                if (n.correcciones > 0) n.correcciones == 1 ? '1 corrección' : '${n.correcciones} correcciones',
              ].join(' · '),
              grande: true,
            ),
          ];

    final botones = [
      if (n.sePaga && widget.permisos.registrarPago)
        BotonDePortada(
          key: const Key('nomina-dispersion'),
          texto: _bajando == 'dispersion' ? 'Preparando…' : 'PDF de dispersión',
          icono: Icons.picture_as_pdf_outlined,
          contorno: true,
          alPulsar: () => _bajando == null ? _bajar('dispersion') : null,
        ),
      if (n.sePaga)
        BotonDePortada(
          key: const Key('nomina-recibos'),
          texto: _bajando == 'recibos' ? 'Preparando…' : 'Recibos',
          icono: Icons.receipt_outlined,
          contorno: true,
          alPulsar: () => _bajando == null ? _bajar('recibos') : null,
        ),
      if (_puedePagar)
        BotonDePortada(
          key: const Key('nomina-pagar'),
          texto: 'Pagar uno por uno',
          icono: Icons.payments_outlined,
          alPulsar: _pagarUnoPorUno,
        ),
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
      if (_puedeCancelar && n.pagadoMenores == 0)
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: AppSpacing.xs,
                children: [
                  _EstadoEnLaPortada(n.estado),
                  if (n.sePaga)
                    TextoClaro(
                      '${n.personasPagadas} de ${n.renglones.length} personas pagadas',
                      key: const Key('nomina-personas-pagadas'),
                    ),
                ],
              ),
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
                children: n.sePaga
                    ? [
                        const TextoClaro('Pagado'),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          spacing: AppSpacing.sm,
                          children: [
                            DineroEnGrande(n.pagadoMenores, moneda: n.moneda, key: const Key('nomina-pagado')),
                            Text(
                              'de ${importeEnPantalla(n.totalMenores, n.moneda)}',
                              key: const Key('nomina-total'),
                              style: AppTypography.heading3.copyWith(color: AppColors.sobreAzulTexto),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        SizedBox(
                          width: 420,
                          child: ClipRRect(
                            borderRadius: AppRadius.fullRadius,
                            child: LinearProgressIndicator(
                              value: n.totalMenores <= 0 ? 0 : (n.pagadoMenores / n.totalMenores).clamp(0.0, 1.0),
                              minHeight: 8,
                              color: const Color(0xFF3CC56E),
                              backgroundColor: Colors.white.withValues(alpha: 0.2),
                            ),
                          ),
                        ),
                      ]
                    : [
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

  /// «Carlos una parte · Raúl todo».
  String _quienesFaltan(DetalleDeNomina n) {
    final faltan = [for (final r in n.renglones) if (!r.pagado) r];
    if (faltan.isEmpty) return 'A todos se les pagó';

    final dichos = [
      for (final r in faltan.take(2)) '${r.nombre.split(' ').first} ${r.pagadoMenores > 0 ? 'una parte' : 'todo'}',
    ];

    return [...dichos, if (faltan.length > 2) 'y ${faltan.length - 2} más'].join(' · ');
  }

  /// 8C — quien no tiene datos bancarios no sale con cuenta en la dispersión.
  Widget _avisoSinBanco(DetalleDeNomina n) {
    final sin = [for (final r in n.renglones) if (r.cuentaEnPantalla == null && !r.pagado) r];
    final r = sin.first;

    return _Aviso(
      key: const Key('nomina-aviso-sin-banco'),
      icono: Icons.warning_amber_rounded,
      titulo: sin.length == 1
          ? '${r.nombre} no tiene datos bancarios'
          : '${sin.length} personas no tienen datos bancarios',
      texto: 'No salen en la dispersión con cuenta: págales en efectivo desde una caja, o captura su cuenta '
          'al pagar uno por uno o en Personal.',
      accion: widget.alVerExpediente == null ? null : 'Ir a Personal',
      alPulsar: () => widget.alVerExpediente?.call(r.empleadoId),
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

  /// NÓMINA 8D — a un pago de un préstamo o descuento no le alcanza: la nómina no se cierra.
  Widget _avisoDeDescuentos(DetalleDeNomina n) {
    final r = n.renglones.firstWhere((r) => r.descuentosPorDecidir > 0);
    final c = r.cobros.firstWhere((c) => c.porDecidir);

    return _Aviso(
      key: const Key('nomina-aviso-descuentos'),
      icono: Icons.savings_outlined,
      titulo: n.descuentosPorDecidir == 1
          ? '1 descuento por decidir'
          : '${n.descuentosPorDecidir} descuentos por decidir',
      texto: 'A ${r.nombre} no le alcanza el ${c.cualPago} de ${c.folio} '
          '(${importeEnPantalla(c.pagoMenores, r.moneda)}). Decide qué se cobra: sin eso la nómina '
          'no se puede cerrar.',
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
          if (n.sePaga) ...[
            RisegColumn(
              label: 'COBRA EN',
              width: 200,
              cellBuilder: (r) => switch (r.cuentaEnPantalla) {
                final c? => Text(c, key: Key('nomina-cuenta-${r.numero}')),
                null => Etiqueta('Sin datos bancarios', key: Key('nomina-cuenta-${r.numero}'), tono: TonoDeEtiqueta.ambar),
              },
            ),
            _dinero('LE TOCA', (r) => importeEnPantalla(r.totalMenores, n.moneda)),
            _dinero('PAGADO', (r) => oGuion(r.pagadoMenores)),
            _dinero('FALTA', (r) => oGuion(r.porPagarMenores), fuerte: true),
            RisegColumn(
              label: 'ESTADO',
              width: 120,
              cellBuilder: (r) => switch (r) {
                _ when r.pagado => Etiqueta('Pagado', key: Key('nomina-pago-${r.numero}'), tono: TonoDeEtiqueta.verde),
                _ when r.pagadoMenores > 0 =>
                  Etiqueta('Parcial', key: Key('nomina-pago-${r.numero}'), tono: TonoDeEtiqueta.ambar),
                _ => Etiqueta('Pendiente', key: Key('nomina-pago-${r.numero}'), tono: TonoDeEtiqueta.gris),
              },
            ),
          ] else ...[
          RisegColumn(label: 'DÍAS', width: 120, cellBuilder: (r) => Text(dias(r))),
          _dinero('SUELDO', (r) => importeEnPantalla(r.sueldoMenores, n.moneda)),
          _dinero('BONOS Y PAGOS', (r) => oGuion(r.bonosYPagosMenores)),
          // NÓMINA 8D — con sus préstamos y descuentos; «por decidir» si a uno no le alcanza.
          RisegColumn(
            label: 'DESCUENTOS',
            width: 140,
            alignment: TextAlign.right,
            cellBuilder: (r) => r.descuentosPorDecidir > 0
                ? Column(
                    key: Key('nomina-descuentos-${r.numero}'),
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        oGuion(r.descuentosMenores),
                        style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
                      ),
                      Text(
                        'por decidir',
                        style: AppTypography.caption.copyWith(color: colors.warning),
                      ),
                    ],
                  )
                : Text(
                    oGuion(r.descuentosMenores),
                    key: Key('nomina-descuentos-${r.numero}'),
                    style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
                  ),
          ),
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
        ],
      ),
    );
  }

  // --- Los pagos (8C) -----------------------------------------------------

  Widget _listaDePagos(DetalleDeNomina n, List<PagoDeNomina>? pagos, {required bool cancelados}) {
    final colors = context.colors;

    if (pagos == null) return const LinearProgressIndicator();

    String personas(PagoDeNomina p) =>
        '${p.personas.length} · ${[for (final x in p.personas.take(4)) x.nombre.split(' ').first].join(', ')}'
        '${p.personas.length > 4 ? '…' : ''}';

    return RisegTarjeta(
      hijo: RisegTableBase<PagoDeNomina>(
        key: Key(cancelados ? 'nomina-pagos-cancelados' : 'nomina-pagos'),
        loading: false,
        rows: pagos,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: _abrirPago,
        emptyState: RisegEmptyState(
          icon: Icons.payments_outlined,
          title: cancelados ? 'Ningún pago cancelado' : 'Todavía no hay pagos',
          message: cancelados
              ? 'Aquí quedan los pagos que se cancelan, con su motivo.'
              : 'Con «Pagar uno por uno» vas marcando a quién ya le pagaste.',
        ),
        columns: [
          RisegColumn(
            label: 'FOLIO',
            width: 130,
            cellBuilder: (p) => Text(p.folio, key: Key('nomina-pago-folio-${p.folio}'), style: AppTypography.bodyStrong),
          ),
          RisegColumn(label: 'FECHA', width: 110, cellBuilder: (p) => Text(diaDePagoCorto(p.pagadoEl))),
          RisegColumn(
            label: 'PERSONAS',
            cellBuilder: (p) => Text(personas(p), overflow: TextOverflow.ellipsis),
          ),
          RisegColumn(label: 'SALE DE', width: 160, cellBuilder: (p) => Text(p.cuenta, overflow: TextOverflow.ellipsis)),
          RisegColumn(label: 'FORMA', width: 120, cellBuilder: (p) => Text(p.forma.nombre)),
          RisegColumn(label: 'EGRESO', width: 120, cellBuilder: (p) => Text(p.egreso)),
          RisegColumn<PagoDeNomina>(
            label: 'IMPORTE',
            width: 130,
            alignment: TextAlign.right,
            cellBuilder: (p) => Text(
              importeEnPantalla(p.importeMenores, p.moneda),
              style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
            ),
          ),
          RisegColumn(
            label: cancelados ? 'MOTIVO' : 'COMPROBANTE',
            width: cancelados ? 220 : 140,
            cellBuilder: (p) => cancelados
                ? Text(p.motivoDeCancelacion ?? '', overflow: TextOverflow.ellipsis)
                : p.tieneComprobante
                ? const Etiqueta('Tiene', tono: TonoDeEtiqueta.verde)
                : const Etiqueta('Falta subirlo', tono: TonoDeEtiqueta.ambar),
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

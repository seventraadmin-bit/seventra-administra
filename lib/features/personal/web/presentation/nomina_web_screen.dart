/// **NÓMINA 8A** (Personal › Nómina): dos partes con sus pastillas.
///
///  · **Nóminas** (p8b-7): lo pagado en el año, lo que sigue en cada calendario y la lista, con
///    las canceladas en su propia pestaña. Desde aquí se genera una (p8b-8).
///  · **Cómo pagas** (p8b-1 y p8b-6): los calendarios de la empresa con sus reglas, y quién va
///    en cada uno, con el cambio a varias personas a la vez.
///
/// Ver pide `payroll.read`; cambiar calendarios y quién va en ellos, `nomina.configurar`;
/// generar, `nomina.crear`.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/nomina_repositorio_http.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/nomina.dart';
import 'dialogos_de_nomina.dart';
import 'nomina_detalle_web.dart';
import 'piezas_de_personal.dart';

typedef PermisosDeNomina = ({
  bool configurar,
  bool generar,
  bool modificar,
  bool cerrar,
  bool corregir,
  bool cancelar,
  bool registrarPago,
  bool corregirPago,
  bool cancelarPago,
});

class NominaWebScreen extends StatefulWidget {
  const NominaWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    this.alVerExpediente,
    this.nominaId,
    this.alAbrir,
    this.alVolver,
    this.alConocerElNombre,
    this.personal,
    this.abrirAlEntrar = false,
    super.key,
  });

  /// INICIO 13A — entrar con «Generar nómina» ya abierto, cuando ya se leyeron los calendarios.
  final bool abrirAlEntrar;

  final NominaRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeNomina permisos;
  final GuardiaDeSalida? guardia;

  /// Abre el expediente de una persona.
  final ValueChanged<String>? alVerExpediente;

  /// NÓMINA 8B — la que está abierta (`…/nomina/<id>`). Nula, la lista.
  final String? nominaId;

  /// Abrir una y volver a la lista, por la dirección. Sin ellos se abre aquí mismo.
  final ValueChanged<String>? alAbrir;
  final VoidCallback? alVolver;
  final void Function(String id, String nombre)? alConocerElNombre;

  /// NÓMINA 8C — para capturar datos bancarios al pagar. Nulo sin `personal.sensitive.manage`.
  final PersonalRepositorioHttp? personal;

  @override
  State<NominaWebScreen> createState() => _NominaState();
}

class _NominaState extends State<NominaWebScreen> {
  bool _comoPagas = false;

  /// La abierta cuando nadie lleva la dirección.
  String? _abiertaAqui;

  String? get _abierta => widget.nominaId ?? _abiertaAqui;

  void _abrir(String id) {
    if (widget.alAbrir case final abrir?) return abrir(id);
    setState(() => _abiertaAqui = id);
  }

  void _volver() {
    if (widget.nominaId != null) return widget.alVolver?.call();
    setState(() => _abiertaAqui = null);
  }

  void _elegirParte(bool comoPagas) {
    if (_abierta != null) _volver();
    setState(() => _comoPagas = comoPagas);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Pildoras<bool>(
              llave: 'nomina-parte',
              opciones: const [(false, 'Nóminas'), (true, 'Cómo pagas')],
              elegida: _abierta == null && _comoPagas,
              alElegir: _elegirParte,
            ),
          ),
          if (_abierta case final id?)
            NominaDetalleWeb(
              key: ValueKey('nomina-${widget.empresaId}-$id'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              nominaId: id,
              permisos: (
                modificar: widget.permisos.modificar,
                cerrar: widget.permisos.cerrar,
                corregir: widget.permisos.corregir,
                cancelar: widget.permisos.cancelar,
                registrarPago: widget.permisos.registrarPago,
                corregirPago: widget.permisos.corregirPago,
                cancelarPago: widget.permisos.cancelarPago,
              ),
              personal: widget.personal,
              guardia: widget.guardia,
              alVolver: _volver,
              alConocerElNombre: widget.alConocerElNombre,
              alVerExpediente: widget.alVerExpediente,
            )
          else if (_comoPagas)
            _ComoPagas(key: ValueKey('como-${widget.empresaId}'), pantalla: widget)
          else
            _Nominas(
              key: ValueKey('nominas-${widget.empresaId}'),
              pantalla: widget,
              alIrAComoPagas: () => setState(() => _comoPagas = true),
              alAbrir: _abrir,
            ),
        ],
      ),
    ),
  );
}

DondeDeNomina? _donde(NominaWebScreen p) => switch (p.guardia) {
  final g? => (repositorio: p.repositorio, empresaId: p.empresaId, guardia: g),
  null => null,
};

// ===========================================================================
// Nóminas (p8b-7)
// ===========================================================================

class _Nominas extends StatefulWidget {
  const _Nominas({required this.pantalla, required this.alIrAComoPagas, required this.alAbrir, super.key});

  final NominaWebScreen pantalla;
  final VoidCallback alIrAComoPagas;
  final ValueChanged<String> alAbrir;

  @override
  State<_Nominas> createState() => _NominasState();
}

class _NominasState extends State<_Nominas> {
  final _hoy = DiaDeNegocio.hoy();
  late int _anio = _hoy.anio;
  String? _calendarioId;
  EstadoDeNomina? _estado;
  bool _canceladas = false;

  ResumenDeNomina? _resumen;
  List<CalendarioDeNomina> _calendarios = const [];
  List<NominaDeLaLista>? _filas;
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  NominaWebScreen get _p => widget.pantalla;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final (lista, resumen, calendarios) = await (
      _p.repositorio.lista(
        _p.empresaId,
        estado: _canceladas ? EstadoDeNomina.cancelada : _estado,
        calendarioId: _calendarioId,
        anio: _anio,
      ),
      _p.repositorio.resumen(_p.empresaId, anio: _anio),
      _p.repositorio.comoPagas(_p.empresaId),
    ).wait;

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      lista.when(ok: (l) => _filas = l, failure: (f) => _fallo = f);
      _resumen = resumen.when(ok: (r) => r, failure: (_) => null);
      _calendarios = calendarios.when(ok: (c) => c.calendarios, failure: (_) => const []);
    });

    if (_p.abrirAlEntrar && !_yaSeAbrio && _p.permisos.generar && _p.guardia != null && _calendarios.isNotEmpty) {
      _yaSeAbrio = true;
      unawaited(_generar());
    }
  }

  /// El alta que pidió el Inicio se abre una sola vez, no en cada lectura.
  bool _yaSeAbrio = false;

  void _filtrar(VoidCallback cambio) {
    setState(cambio);
    _cargar();
  }

  bool get _hayFiltros => _calendarioId != null || _estado != null || _anio != _hoy.anio;

  Future<void> _generar() async {
    final donde = _donde(_p);
    if (donde == null) return;

    final hecha = await mostrarGenerarNomina(
      context,
      donde: donde,
      calendarios: _calendarios,
      alVerExpediente: _p.alVerExpediente,
    );

    if (hecha == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se generó la nómina ${hecha.folio}, en borrador.');
    // SE ABRE PARA REVISARLA: es lo siguiente que toca (p8c-1).
    widget.alAbrir(hecha.id);
  }

  @override
  Widget build(BuildContext context) => switch ((_filas, _fallo)) {
    (_, final f?) => RisegEmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'No se pudieron leer las nóminas',
      message: MensajesHumanos.deEmpresa(f),
      primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
    ),
    (final filas?, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        if (_cargando) const LinearProgressIndicator(),
        _portada(),
        _barra(),
        _tabla(filas),
      ],
    ),
    _ => const Padding(
      padding: EdgeInsets.all(AppSpacing.xxl),
      child: Center(child: CircularProgressIndicator()),
    ),
  };

  Widget _portada() {
    final r = _resumen;
    final puedeGenerar = _p.permisos.generar && _p.guardia != null;
    final vidrios = [
      for (final n in r?.proximas ?? const <ProximaDeUnCalendario>[])
        Vidrio(
          '${n.calendario} · próxima',
          key: Key('nomina-proxima-${n.calendarioId}'),
          valor: n.totalMenores == null ? 'Sin generar' : importeEnPantalla(n.totalMenores, r!.moneda),
          nota: '${_periodoCorto(n)} · se paga ${_cuando(n.pago)}',
          grande: true,
        ),
      if ((r?.sinCalendario ?? 0) > 0)
        Vidrio(
          'Sin calendario',
          key: const Key('nomina-sin-calendario'),
          valor: r!.sinCalendario == 1 ? '1 persona' : '${r.sinCalendario} personas',
          nota: 'No entra a ninguna nómina',
          grande: true,
        ),
    ];

    return PortadaAzul(
      key: const Key('nomina-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RotuloClaro('Nómina · $_anio'),
                  DineroEnGrande(r?.pagadoMenores ?? 0, moneda: r?.moneda ?? 'MXN'),
                  TextoClaro(
                    _calendarios.isEmpty
                        ? 'pagados este año · todavía no tienes calendarios de pago'
                        : 'pagados este año en tus ${_calendarios.length == 1 ? 'calendario' : '${_calendarios.length} calendarios'}',
                  ),
                ],
              ),
              if (puedeGenerar && _calendarios.isNotEmpty)
                BotonDePortada(
                  key: const Key('nomina-generar'),
                  texto: 'Generar nómina',
                  icono: Icons.receipt_long_outlined,
                  alPulsar: _generar,
                )
              else if (_calendarios.isEmpty)
                BotonDePortada(
                  key: const Key('nomina-ir-a-como-pagas'),
                  texto: 'Decir cómo pagas',
                  icono: Icons.calendar_month_outlined,
                  alPulsar: widget.alIrAComoPagas,
                ),
            ],
          ),
          if (vidrios.isNotEmpty)
            LayoutBuilder(
              builder: (context, caja) => caja.maxWidth < 760
                  ? Column(spacing: AppSpacing.sm, children: vidrios)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.sm,
                      children: [for (final v in vidrios.take(4)) Expanded(child: v)],
                    ),
            ),
        ],
      ),
    );
  }

  String _periodoCorto(ProximaDeUnCalendario n) {
    final c = _calendarios.where((c) => c.id == n.calendarioId).firstOrNull;
    return periodoDeNominaEnPalabras(c?.frecuencia ?? FrecuenciaDeNomina.quincenal, n.inicio, n.fin);
  }

  String _cuando(DiaDeNegocio d) => d == _hoy ? 'hoy, ${diaDePagoCorto(d)}' : 'el ${diaDePagoCorto(d)}';

  Widget _barra() => Wrap(
    spacing: AppSpacing.md,
    runSpacing: AppSpacing.sm,
    crossAxisAlignment: WrapCrossAlignment.end,
    children: [
      SizedBox(
        width: 220,
        child: RisegSelect<String?>(
          key: const Key('nomina-filtro-calendario'),
          label: 'Calendario',
          value: _calendarioId,
          items: [
            const RisegSelectItem(value: null, label: 'Todos'),
            for (final c in _calendarios) RisegSelectItem(value: c.id, label: c.nombre),
          ],
          onChanged: (v) => _filtrar(() => _calendarioId = v),
        ),
      ),
      SizedBox(
        width: 140,
        child: RisegSelect<int>(
          key: const Key('nomina-filtro-anio'),
          label: 'Año',
          value: _anio,
          items: [for (var a = _hoy.anio + 1; a >= _hoy.anio - 4; a--) RisegSelectItem(value: a, label: '$a')],
          onChanged: (v) => _filtrar(() => _anio = v ?? _hoy.anio),
        ),
      ),
      if (!_canceladas)
        SizedBox(
          width: 180,
          child: RisegSelect<EstadoDeNomina?>(
            key: const Key('nomina-filtro-estado'),
            label: 'Estatus',
            value: _estado,
            items: [
              const RisegSelectItem(value: null, label: 'Todos'),
              for (final e in EstadoDeNomina.values)
                if (e != EstadoDeNomina.cancelada) RisegSelectItem(value: e, label: e.nombre),
            ],
            onChanged: (v) => _filtrar(() => _estado = v),
          ),
        ),
      if (_hayFiltros)
        TextButton(
          key: const Key('nomina-limpiar'),
          onPressed: () => _filtrar(() {
            _calendarioId = null;
            _estado = null;
            _anio = _hoy.anio;
          }),
          child: const Text('Limpiar filtros'),
        ),
      Segmentos(
        children: [
          Segmento(
            key: const Key('nomina-activas'),
            texto: 'Nóminas',
            marcado: !_canceladas,
            alPulsar: () => _filtrar(() => _canceladas = false),
          ),
          Segmento(
            key: const Key('nomina-canceladas'),
            texto: 'Canceladas',
            marcado: _canceladas,
            alPulsar: () => _filtrar(() => _canceladas = true),
          ),
        ],
      ),
    ],
  );

  Widget _tabla(List<NominaDeLaLista> filas) {
    final colors = context.colors;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RisegTableBase<NominaDeLaLista>(
            key: const Key('nomina-tabla'),
            loading: false,
            rows: filas,
            hoverColor: colors.accentSoftBg,
            rowVerticalPadding: AppSpacing.sm,
            conLineas: true,
            onRowTap: (n) => widget.alAbrir(n.id),
            emptyState: _canceladas
                ? const RisegEmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Ninguna nómina cancelada',
                    message: 'Si se cancela una, aquí queda con su motivo.',
                  )
                : _hayFiltros
                ? const RisegEmptyState(
                    icon: Icons.filter_alt_off_outlined,
                    title: 'Ninguna con esos filtros',
                    message: 'Cambia el año o quita los filtros para ver más.',
                  )
                : RisegEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Todavía no hay nóminas',
                    message: _calendarios.isEmpty
                        ? 'Primero di cómo pagas: crea tus calendarios de pago en «Cómo pagas».'
                        : 'Genera la primera con «Generar nómina».',
                  ),
            columns: [
              RisegColumn(
                label: 'PERIODO',
                cellBuilder: (n) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(periodoDeNominaEnPalabras(n.frecuencia, n.inicio, n.fin), style: AppTypography.bodyStrong),
                    Text(n.folio, style: AppTypography.caption.copyWith(color: colors.accentText)),
                  ],
                ),
              ),
              RisegColumn(
                label: 'CALENDARIO',
                width: 170,
                cellBuilder: (n) => Etiqueta(n.calendario),
              ),
              RisegColumn(
                label: 'FECHA DE PAGO',
                width: 160,
                cellBuilder: (n) => Text('${diaDePagoCorto(n.pago)}/${n.pago.anio}'),
              ),
              RisegColumn(label: 'PERSONAS', width: 100, cellBuilder: (n) => Text('${n.personas}')),
              RisegColumn(
                label: 'TOTAL',
                width: 150,
                alignment: TextAlign.right,
                cellBuilder: (n) => Text(
                  importeEnPantalla(n.totalMenores, n.moneda),
                  style: AppTypography.bodyStrong.copyWith(
                    fontFeatures: AppTypography.dataFeatures,
                    decoration: n.estado == EstadoDeNomina.cancelada ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              RisegColumn(
                label: 'ESTATUS',
                width: 130,
                cellBuilder: (n) => Etiqueta(
                  n.estado.nombre,
                  tono: switch (n.estado) {
                    EstadoDeNomina.borrador => TonoDeEtiqueta.ambar,
                    EstadoDeNomina.cerrada => TonoDeEtiqueta.azul,
                    EstadoDeNomina.pagada => TonoDeEtiqueta.verde,
                    EstadoDeNomina.cancelada => TonoDeEtiqueta.gris,
                  },
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              'Cada calendario lleva sus propias nóminas, con un folio para todas. Las canceladas van '
              'en su propia pestaña. No es nómina fiscal: no calcula ISR ni IMSS.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Cómo pagas (p8b-1 y p8b-6)
// ===========================================================================

class _ComoPagas extends StatefulWidget {
  const _ComoPagas({required this.pantalla, super.key});

  final NominaWebScreen pantalla;

  @override
  State<_ComoPagas> createState() => _ComoPagasState();
}

class _ComoPagasState extends State<_ComoPagas> {
  final _hoy = DiaDeNegocio.hoy();
  final _lugarDeLasPersonas = GlobalKey();

  bool _cancelados = false;
  ComoPagas? _activos;
  List<CalendarioDeNomina>? _deCancelados;
  List<PersonaEnCalendario>? _personas;
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  String? _filtroDestino;
  String? _filtroCalendario;
  final _elegidas = <String>{};

  NominaWebScreen get _p => widget.pantalla;

  bool get _puedeConfigurar => _p.permisos.configurar && _p.guardia != null;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final (activos, cancelados, personas) = await (
      _p.repositorio.comoPagas(_p.empresaId),
      _p.repositorio.comoPagas(_p.empresaId, cancelados: true),
      _p.repositorio.personas(_p.empresaId),
    ).wait;

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      activos.when(ok: (a) => _activos = a, failure: (f) => _fallo = f);
      _deCancelados = cancelados.when(ok: (c) => c.calendarios, failure: (_) => const []);
      personas.when(ok: (p) => _personas = p, failure: (f) => _fallo ??= f);
      _elegidas.retainWhere((id) => _personas?.any((p) => p.empleadoId == id) ?? false);
    });
  }

  Future<void> _nuevo() async {
    final donde = _donde(_p);
    if (donde == null) return;

    final hecho = await mostrarCalendarioDeNomina(context, donde: donde);
    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se guardó el calendario «${hecho.nombre}».');
    await _cargar();
  }

  Future<void> _corregir(CalendarioDeNomina c) async {
    final donde = _donde(_p);
    if (donde == null) return;

    final hecho = await mostrarCalendarioDeNomina(context, donde: donde, calendario: c);
    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se cambió el calendario «${hecho.nombre}».');
    await _cargar();
  }

  Future<void> _cancelar(CalendarioDeNomina c) async {
    final donde = _donde(_p);
    if (donde == null) return;

    final hecho = await mostrarCancelarCalendario(context, donde: donde, calendario: c);
    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se canceló el calendario «${hecho.nombre}».');
    await _cargar();
  }

  Future<void> _cambiar(List<PersonaEnCalendario> personas) async {
    final donde = _donde(_p);
    final calendarios = _activos?.calendarios ?? const [];
    if (donde == null || personas.isEmpty) return;

    if (calendarios.isEmpty) {
      RisegFeedback.showError(context, 'Primero crea un calendario con «Nuevo calendario».');
      return;
    }

    final cambios = await mostrarCambiarDeCalendario(
      context,
      donde: donde,
      calendarios: calendarios,
      personas: personas,
    );
    if (cambios == null || !mounted) return;

    final desde = cambios.map((c) => c.desde).toSet();
    RisegFeedback.showSuccess(
      context,
      '${cambios.length == 1 ? 'Quedó 1 persona' : 'Quedaron ${cambios.length} personas'} en su nuevo '
      'calendario${desde.length == 1 ? ' desde el ${fechaDeNegocioCorta(desde.single)}' : ''}.',
    );
    _elegidas.clear();
    await _cargar();
  }

  void _verSinCalendario() {
    setState(() => _filtroCalendario = '');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_lugarDeLasPersonas.currentContext case final c?) risegLlevarLaVistaA(c);
    });
  }

  @override
  Widget build(BuildContext context) => switch ((_activos, _fallo)) {
    (_, final f?) => RisegEmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'No se pudo leer cómo pagas',
      message: MensajesHumanos.deEmpresa(f),
      primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
    ),
    (final a?, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        if (_cargando) const LinearProgressIndicator(),
        _portada(a),
        if (a.sinCalendario > 0) _avisoSinCalendario(a),
        Align(
          alignment: Alignment.centerLeft,
          child: Segmentos(
            children: [
              Segmento(
                key: const Key('como-pagas-activos'),
                texto: 'Calendarios',
                marcado: !_cancelados,
                alPulsar: () => setState(() => _cancelados = false),
              ),
              Segmento(
                key: const Key('como-pagas-cancelados'),
                texto: 'Cancelados (${_deCancelados?.length ?? 0})',
                marcado: _cancelados,
                alPulsar: () => setState(() => _cancelados = true),
              ),
            ],
          ),
        ),
        _tarjetas(_cancelados ? (_deCancelados ?? const []) : a.calendarios),
        Text(
          'Ninguna regla viene fija: cada empresa pone la suya. Cambiar un calendario vale para los '
          'periodos que todavía no tienen nómina; las ya generadas no se tocan.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
        KeyedSubtree(key: _lugarDeLasPersonas, child: _personasYSuCalendario(a)),
      ],
    ),
    _ => const Padding(
      padding: EdgeInsets.all(AppSpacing.xxl),
      child: Center(child: CircularProgressIndicator()),
    ),
  };

  Widget _portada(ComoPagas a) {
    final proximos = [
      for (final c in a.calendarios)
        for (final p in c.proximos)
          if (p.pago.diasDesde(_hoy) >= 0) (c, p),
    ]..sort((x, y) => x.$2.pago.diasDesde(y.$2.pago));
    final proximo = proximos.firstOrNull;
    final personas = _personas ?? const [];
    final conCalendario = personas.where((p) => p.calendarioId != null).length;
    final sinCalendario = personas.where((p) => p.calendarioId == null).toList();

    final vidrios = [
      Vidrio(
        'Próximo pago',
        key: const Key('como-pagas-proximo'),
        valor: proximo == null ? '—' : diaDePagoCorto(proximo.$2.pago),
        nota: proximo == null
            ? 'Cuando tengas un calendario'
            : '${proximo.$1.nombre} · ${periodoDeNominaEnPalabras(proximo.$1.frecuencia, proximo.$2.inicio, proximo.$2.fin).toLowerCase()}'
                  '${proximo.$2.aviso == null ? '' : ' · ${proximo.$2.aviso}'}',
        grande: true,
      ),
      Vidrio(
        'Personas con calendario',
        key: const Key('como-pagas-personas'),
        valor: '$conCalendario de ${personas.length}',
        nota: switch (sinCalendario) {
          [] => 'Todas entran a su nómina',
          [final s] => '${s.nombre} todavía no tiene',
          final l => '${l.length} todavía no tienen',
        },
        grande: true,
      ),
      const Vidrio(
        'Días festivos',
        valor: 'Los de tu empresa',
        nota: 'Configuración › Festivos · se usan para mover el pago',
        grande: true,
      ),
    ];
    final n = a.calendarios.length;

    return PortadaAzul(
      key: const Key('como-pagas-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const RotuloClaro('Cómo paga tu empresa'),
                  Text(
                    n == 0 ? 'Sin calendarios de pago' : n == 1 ? '1 calendario de pago' : '$n calendarios de pago',
                    key: const Key('como-pagas-cuantos'),
                    style: AppTypography.heading1.copyWith(color: Colors.white),
                  ),
                  const TextoClaro(
                    'Cada empresa decide cada cuánto paga, cuándo corta y qué día paga. Puedes tener varios a la vez.',
                  ),
                ],
              ),
              if (_puedeConfigurar)
                BotonDePortada(
                  key: const Key('como-pagas-nuevo'),
                  texto: 'Nuevo calendario',
                  icono: Icons.add,
                  alPulsar: _nuevo,
                ),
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

  Widget _avisoSinCalendario(ComoPagas a) {
    final colors = context.colors;
    final sin = (_personas ?? const []).where((p) => p.calendarioId == null).toList();

    return Container(
      key: const Key('como-pagas-aviso'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.warningBg,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Icon(Icons.person_off_outlined, color: colors.warning),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.sinCalendario == 1 ? '1 persona sin calendario' : '${a.sinCalendario} personas sin calendario',
                  style: AppTypography.bodyStrong.copyWith(color: colors.warning),
                ),
                Text(
                  sin.length == 1
                      ? '${sin.single.nombre} no entra a ninguna nómina hasta que le asignes uno.'
                      : 'No entran a ninguna nómina hasta que les asignes uno.',
                ),
              ],
            ),
          ),
          TextButton(
            key: const Key('como-pagas-ver-sin-calendario'),
            onPressed: _verSinCalendario,
            child: Text(_puedeConfigurar ? 'Asignar →' : 'Ver quiénes →'),
          ),
        ],
      ),
    );
  }

  Widget _tarjetas(List<CalendarioDeNomina> calendarios) {
    if (calendarios.isEmpty) {
      return RisegTarjeta(
        hijo: _cancelados
            ? const RisegEmptyState(
                icon: Icons.inbox_outlined,
                title: 'Ningún calendario cancelado',
                message: 'Si se cancela uno, aquí queda con su motivo.',
              )
            : RisegEmptyState(
                icon: Icons.calendar_month_outlined,
                title: 'Todavía no dices cómo pagas',
                message:
                    'Crea un calendario por cada forma de pagar: por ejemplo «Campo» cada semana y '
                    '«Oficina» cada quincena.',
                primaryAction: _puedeConfigurar
                    ? RisegButton(key: const Key('como-pagas-primero'), label: 'Nuevo calendario', onPressed: _nuevo)
                    : null,
              ),
      );
    }

    return LayoutBuilder(
      builder: (context, caja) {
        final porFila = caja.maxWidth < 900 ? 1 : 2;
        final ancho = (caja.maxWidth - AppSpacing.md * (porFila - 1)) / porFila;

        return Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (final c in calendarios)
              SizedBox(
                width: ancho,
                child: _TarjetaDeCalendario(
                  calendario: c,
                  alCambiar: _puedeConfigurar && !c.cancelado ? () => _corregir(c) : null,
                  alCancelar: _puedeConfigurar && !c.cancelado ? () => _cancelar(c) : null,
                ),
              ),
          ],
        );
      },
    );
  }

  // --- Quién va en cada calendario (p8b-6) ---------------------------------

  Widget _personasYSuCalendario(ComoPagas a) {
    final colors = context.colors;
    final personas = _personas ?? const <PersonaEnCalendario>[];
    final destinos = {for (final p in personas) if (p.destino != null) p.destino!}.toList()..sort();
    final filas = [
      for (final p in personas)
        if ((_filtroDestino == null || p.destino == _filtroDestino) &&
            (_filtroCalendario == null ||
                (_filtroCalendario == '' ? p.calendarioId == null : p.calendarioId == _filtroCalendario)))
          p,
    ];
    final elegidas = [for (final p in personas) if (_elegidas.contains(p.empleadoId)) p];
    final porDefecto = [
      for (final c in a.calendarios)
        if (c.reglas.porDefecto != CalendarioPorDefecto.ninguno)
          '«${c.nombre}» si va a ${c.reglas.porDefecto == CalendarioPorDefecto.servicio ? 'un servicio' : 'una sucursal'}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        const Text('Quién va en cada calendario', style: AppTypography.heading3),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.successBg,
            borderRadius: AppRadius.lgRadius,
            border: Border.all(color: colors.success.withValues(alpha: 0.35)),
          ),
          child: Row(
            spacing: AppSpacing.md,
            children: [
              Icon(Icons.info_outline, color: colors.success),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Cada persona va en un solo calendario', style: AppTypography.bodyStrong.copyWith(color: colors.success)),
                    Text(
                      porDefecto.isEmpty
                          ? 'Al dar de alta a alguien no se le pone ninguno solo: se asigna aquí.'
                          : 'Al dar de alta se pone el de su destino: ${porDefecto.join(', ')}. Lo puedes cambiar aquí.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                SizedBox(
                  width: 260,
                  child: RisegSelect<String?>(
                    key: const Key('como-pagas-filtro-destino'),
                    label: 'Servicio o sucursal',
                    value: _filtroDestino,
                    items: [
                      const RisegSelectItem(value: null, label: 'Todos'),
                      for (final d in destinos) RisegSelectItem(value: d, label: d),
                    ],
                    onChanged: (v) => setState(() => _filtroDestino = v),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: RisegSelect<String?>(
                    key: const Key('como-pagas-filtro-calendario'),
                    label: 'Calendario',
                    value: _filtroCalendario,
                    items: [
                      const RisegSelectItem(value: null, label: 'Todos'),
                      for (final c in a.calendarios) RisegSelectItem(value: c.id, label: c.nombre),
                      const RisegSelectItem(value: '', label: 'Sin calendario'),
                    ],
                    onChanged: (v) => setState(() => _filtroCalendario = v),
                  ),
                ),
              ],
            ),
            if (_puedeConfigurar)
              RisegButton(
                key: const Key('como-pagas-cambiar'),
                label: elegidas.isEmpty
                    ? 'Elige a quién cambiar'
                    : elegidas.length == 1
                    ? 'Cambiar a 1 seleccionada'
                    : 'Cambiar a ${elegidas.length} seleccionadas',
                icon: Icons.swap_horiz,
                onPressed: elegidas.isEmpty ? null : () => _cambiar(elegidas),
              ),
          ],
        ),
        RisegTarjeta(
          hijo: RisegTableBase<PersonaEnCalendario>(
            key: const Key('como-pagas-tabla'),
            loading: false,
            rows: filas,
            hoverColor: colors.accentSoftBg,
            rowVerticalPadding: AppSpacing.xs,
            conLineas: true,
            emptyState: const RisegEmptyState(
              icon: Icons.people_outline,
              title: 'Nadie con esos filtros',
              message: 'Quita los filtros para ver a todo el personal activo.',
            ),
            columns: [
              if (_puedeConfigurar)
                RisegColumn(
                  label: '',
                  width: 56,
                  cellBuilder: (p) => Checkbox(
                    key: Key('como-pagas-elegir-${p.numero}'),
                    value: _elegidas.contains(p.empleadoId),
                    onChanged: (v) => setState(() {
                      if (v ?? false) {
                        _elegidas.add(p.empleadoId);
                      } else {
                        _elegidas.remove(p.empleadoId);
                      }
                    }),
                  ),
                ),
              RisegColumn(
                label: 'PERSONA',
                cellBuilder: (p) => Row(
                  spacing: AppSpacing.sm,
                  children: [
                    InicialesRedondas(id: p.empleadoId, nombre: p.nombre, lado: 36),
                    Expanded(child: ArribaYAbajo(p.nombre, 'No. ${p.numero}')),
                  ],
                ),
              ),
              RisegColumn(
                label: 'DESTINO',
                cellBuilder: (p) => p.destino == null
                    ? const Etiqueta('Sin asignar', tono: TonoDeEtiqueta.ambar)
                    : ArribaYAbajo(p.destino!, p.cliente ?? (p.tipoDeDestino == 'sucursal' ? 'Sucursal' : null)),
              ),
              RisegColumn(
                label: 'CALENDARIO',
                width: 200,
                cellBuilder: (p) => p.calendario == null
                    ? const Etiqueta('Sin calendario', tono: TonoDeEtiqueta.rojo)
                    : Etiqueta('${p.calendario} · ${p.frecuencia?.nombre.toLowerCase() ?? ''}'),
              ),
              RisegColumn(
                label: 'DESDE',
                width: 140,
                cellBuilder: (p) => switch (p.desde) {
                  final d? => Text(fechaDeNegocioCorta(d)),
                  null when _puedeConfigurar => TextButton(
                    key: Key('como-pagas-asignar-${p.numero}'),
                    onPressed: () => _cambiar([p]),
                    child: const Text('Asignar'),
                  ),
                  null => const Text('—'),
                },
              ),
            ],
          ),
        ),
        Text(
          'Un cambio vale desde el primer periodo que todavía no tiene nómina: lo anterior se paga en el '
          'calendario de antes. Nunca se le paga dos veces el mismo día ni se le queda un día sin pagar.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }
}

class _TarjetaDeCalendario extends StatelessWidget {
  const _TarjetaDeCalendario({required this.calendario, this.alCambiar, this.alCancelar});

  final CalendarioDeNomina calendario;
  final VoidCallback? alCambiar;
  final VoidCallback? alCancelar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = calendario.reglas;
    final acordado = r.bonoAcordado;
    final otros = r.otrosBonos.toList();

    return RisegTarjeta(
      key: Key('como-pagas-calendario-${calendario.nombre}'),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            spacing: AppSpacing.md,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: colors.accentSoftBg, borderRadius: AppRadius.mdRadius),
                child: Icon(Icons.calendar_month_outlined, color: colors.accentText),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(calendario.nombre, style: AppTypography.heading3),
                    Text(
                      calendario.cancelado
                          ? 'Cancelado · ${calendario.motivoDeCancelacion ?? ''}'
                          : r.frecuencia.nombre,
                      style: AppTypography.body.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              if (alCambiar case final c?)
                TextButton.icon(
                  key: Key('como-pagas-cambiar-${calendario.nombre}'),
                  onPressed: c,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Cambiar'),
                ),
              if (alCancelar case final c?)
                IconButton(
                  key: Key('como-pagas-cancelar-${calendario.nombre}'),
                  tooltip: 'Cancelar el calendario',
                  onPressed: c,
                  icon: const Icon(Icons.block_outlined),
                ),
            ],
          ),
          EnFila([
            _Dato('Corte', r.corteEnPalabras),
            _Dato('Se paga', r.pagoEnPalabras),
            _Dato('Personas', calendario.personas == 1 ? '1 persona' : '${calendario.personas} personas'),
          ]),
          _Linea('Día de sueldo', r.sueldoEnPalabras),
          _Linea(
            'Bono acordado',
            acordado == null ? 'No se paga en este calendario' : '${acordado.cuando.nombre} · ${acordado.conFaltas.nombre.toLowerCase()}',
          ),
          _Linea(
            otros.length > 1 ? 'Otros bonos' : 'Otro bono',
            otros.isEmpty
                ? '—'
                : otros.map((b) => '${b.nombre} ${importeEnPantalla(b.montoMenores)} · ${b.cuando.nombre.toLowerCase()}').join('\n'),
          ),
          _Linea('Si cae en festivo o fin de semana', '${r.siCaeEnFestivo.titulo} ${r.siCaeEnFestivo.detalle}'),
          if (calendario.proximos.firstOrNull case final p? when !calendario.cancelado)
            _Linea(
              'Próximo pago',
              '${diaDePagoCorto(p.pago)} · ${periodoDeNominaEnPalabras(r.frecuencia, p.inicio, p.fin).toLowerCase()}'
                  '${p.aviso == null ? '' : ' · ${p.aviso}'}',
            ),
        ],
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.etiqueta, this.valor);

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(color: context.colors.surfaceSunken, borderRadius: AppRadius.mdRadius),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
        Text(valor, style: AppTypography.bodyStrong),
      ],
    ),
  );
}

class _Linea extends StatelessWidget {
  const _Linea(this.etiqueta, this.valor);

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    decoration: BoxDecoration(border: Border(top: BorderSide(color: context.colors.borderSubtle))),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.md,
      children: [
        Text(etiqueta, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
        Expanded(child: Text(valor, textAlign: TextAlign.right, style: AppTypography.bodyStrong)),
      ],
    ),
  );
}

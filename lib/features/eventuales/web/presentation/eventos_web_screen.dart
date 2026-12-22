/// **EVENTUALES** (12A, g12-1): los trabajos de una sola vez del mes, con lo que se vende, lo que cuesta, lo que deja
/// y lo que falta cobrar.
///
/// Las pestañas «Vigentes» y «Cancelados» (🚫 nunca juntos). Registrar pide `PermisoCompany.eventualesCrear`.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../activos/web/presentation/piezas_de_activo.dart' show Pastilla;
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/eventuales_repositorio_http.dart';
import '../modelos/eventos.dart';
import 'dialogo_de_evento.dart';
import 'piezas_de_eventos.dart';

const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', //
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Cuáles de los vigentes se enseñan.
enum _Cuales { todos, proximos, terminados }

class EventosWebScreen extends StatefulWidget {
  const EventosWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrir,
    this.abrirAlEntrar = false,
    super.key,
  });

  final EventualesRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeEventos permisos;
  final GuardiaDeSalida? guardia;
  final ValueChanged<String> alAbrir;

  /// INICIO 13A — entrar con el formulario de alta ya abierto: lo pide un atajo del Inicio.
  final bool abrirAlEntrar;

  @override
  State<EventosWebScreen> createState() => _EventosState();
}

class _EventosState extends State<EventosWebScreen> {
  bool _cancelados = false;
  _Cuales _cuales = _Cuales.todos;
  late DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  final _buscar = TextEditingController();
  Timer? _espera;

  ListaDeEventos? _lista;
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
    if (widget.abrirAlEntrar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.permisos.registrar && widget.guardia != null) _registrar();
      });
    }
  }

  @override
  void didUpdateWidget(EventosWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _lista = null;
      _cargar();
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leida = await widget.repositorio.eventos(widget.empresaId, mes: _mes, cancelados: _cancelados, buscar: _buscar.text);

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      leida.when(ok: (l) => _lista = l, failure: (f) => _fallo = f);
    });
  }

  void _elegir(VoidCallback cambio) {
    setState(cambio);
    _cargar();
  }

  void _moverMes(int n) => _elegir(() => _mes = DateTime(_mes.year, _mes.month + n));

  String get _mesEnPalabras => '${_meses[_mes.month - 1]} ${_mes.year}';

  void _alBuscar(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), _cargar);
  }

  Future<void> _registrar() async {
    final guardia = widget.guardia;
    if (guardia == null) return;

    final hecho = await mostrarRegistrarEvento(
      context,
      donde: (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: guardia),
      puedeCobrar: widget.permisos.cobrar,
    );

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Quedó el evento ${hecho.evento.folio}.');
    widget.alAbrir(hecho.evento.id);
  }

  List<Evento> _filtrados(List<Evento> eventos) => switch ((_cancelados, _cuales)) {
    (true, _) || (_, _Cuales.todos) => eventos,
    (_, _Cuales.proximos) => [for (final e in eventos) if (e.estado != EstadoDeEvento.terminado) e],
    (_, _Cuales.terminados) => [for (final e in eventos) if (e.estado == EstadoDeEvento.terminado) e],
  };

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_lista, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer los eventos',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final l?, _) => Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                _portada(l.totales),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Pastilla(
                          key: const Key('eventos-vigentes'),
                          texto: 'Vigentes (${l.totales.cuantos})',
                          elegida: !_cancelados,
                          alPulsar: () => _elegir(() => _cancelados = false),
                        ),
                        Pastilla(
                          key: const Key('eventos-cancelados'),
                          texto: 'Cancelados (${l.cancelados})',
                          elegida: _cancelados,
                          alPulsar: () => _elegir(() => _cancelados = true),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton(
                          key: const Key('eventos-mes-anterior'),
                          tooltip: 'Mes anterior',
                          onPressed: () => _moverMes(-1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Text(conMayuscula(_mesEnPalabras), key: const Key('eventos-mes'), style: AppTypography.heading3),
                        IconButton(
                          key: const Key('eventos-mes-siguiente'),
                          tooltip: 'Mes siguiente',
                          onPressed: () => _moverMes(1),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!_cancelados)
                          Segmentos(
                            children: [
                              for (final (c, texto) in [
                                (_Cuales.todos, 'Todos'),
                                (_Cuales.proximos, 'Próximos'),
                                (_Cuales.terminados, 'Terminados'),
                              ])
                                Segmento(
                                  key: Key('eventos-${c.name}'),
                                  texto: texto,
                                  marcado: _cuales == c,
                                  alPulsar: () => setState(() => _cuales = c),
                                ),
                            ],
                          ),
                        SizedBox(
                          width: 300,
                          child: RisegTextField(
                            key: const Key('eventos-buscar'),
                            label: 'Buscar',
                            hint: 'Folio, nombre, quién lo pide o lugar',
                            controller: _buscar,
                            prefixIcon: Icons.search,
                            onChanged: _alBuscar,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                _tabla(_filtrados(l.eventos)),
                Text(
                  'Lo que se vende y lo que deja va sin IVA; lo que falta cobrar va con IVA, como en Finanzas. Cada cobro '
                  'entra a su cuenta como ingreso. Los cancelados van en su pestaña con su motivo: nada se borra.',
                  style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                ),
              ],
            ),
          ),
          if (_cargando) const LinearProgressIndicator(),
        ],
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _portada(TotalesDeEventos t) {
    String eventos(int n) => n == 1 ? '1 evento' : '$n eventos';

    final vidrios = [
      Vidrio(
        'Vendido en ${_meses[_mes.month - 1]}',
        key: const Key('eventos-vendido'),
        valor: importeEnPantalla(t.vendidoMenores),
        nota: '${eventos(t.cuantos)} · sin IVA',
        grande: true,
      ),
      Vidrio(
        'Costos',
        key: const Key('eventos-costos'),
        valor: importeEnPantalla(t.costoMenores),
        nota: 'personal y otros costos',
        grande: true,
      ),
      Vidrio(
        'Dejan',
        key: const Key('eventos-dejan'),
        valor: importeEnPantalla(t.dejaMenores),
        nota: '${t.dejaPct.toStringAsFixed(1)} % de lo vendido',
        grande: true,
      ),
      Vidrio(
        'Por cobrar',
        key: const Key('eventos-por-cobrar'),
        valor: importeEnPantalla(t.porCobrarMenores),
        nota: 'con IVA',
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('eventos-portada'),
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
                  const RotuloClaro('Eventuales'),
                  Text('Trabajos de una sola vez', style: AppTypography.heading1.copyWith(color: Colors.white)),
                  const TextoClaro(
                    'Una boda, una expo, una limpieza después de un concierto, un mantenimiento de un día: '
                    'cuánto se cobra, cuánto cuesta y cuánto deja',
                  ),
                ],
              ),
              if (widget.permisos.registrar && widget.guardia != null)
                BotonDePortada(key: const Key('eventos-registrar'), texto: 'Nuevo evento', icono: Icons.add, alPulsar: _registrar),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  Widget _tabla(List<Evento> filas) {
    final colors = context.colors;
    TextStyle cifra([bool fuerte = false]) =>
        (fuerte ? AppTypography.bodyStrong : AppTypography.body).copyWith(fontFeatures: AppTypography.dataFeatures);

    return RisegTarjeta(
      hijo: RisegTableBase<Evento>(
        key: const Key('eventos-tabla'),
        loading: false,
        rows: filas,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: (e) => widget.alAbrir(e.id),
        emptyState: switch ((_cancelados, _buscar.text.trim().isNotEmpty)) {
          (_, true) => const RisegEmptyState(icon: Icons.search_off, title: 'Nada con eso', message: 'Prueba con otra palabra u otro mes.'),
          (false, _) => RisegEmptyState(
            icon: Icons.event_outlined,
            title: 'Ningún evento en $_mesEnPalabras',
            message: 'Registra un trabajo de una sola vez: lo pide un cliente o alguien de fuera.',
          ),
          (true, _) => RisegEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Ninguno cancelado en $_mesEnPalabras',
            message: 'Lo que se cancela queda aquí con su motivo.',
          ),
        },
        // El nombre del evento es lo que se busca con la vista; con columnas más anchas quedaba en
        // «Limpieza prof…» (ronda del 21-dic-2026).
        columns: [
          RisegColumn(
            label: 'EVENTO',
            cellBuilder: (e) => ArribaYAbajo(e.nombre, '${e.folio} · ${diaDeEvento(e.inicia)} · ${e.lugar}'),
          ),
          RisegColumn(label: 'QUIÉN LO PIDE', width: 190, cellBuilder: (e) => ArribaYAbajo(e.quien.nombre, quienEsDeEvento(e))),
          RisegColumn(
            label: 'SE VENDE',
            width: 115,
            alignment: TextAlign.right,
            cellBuilder: (e) => Text(importeEnPantalla(e.resultado.vendidoMenores), style: cifra()),
          ),
          RisegColumn(
            label: 'CUESTA',
            width: 105,
            alignment: TextAlign.right,
            cellBuilder: (e) => Text(importeEnPantalla(e.resultado.costoMenores), style: cifra()),
          ),
          RisegColumn(
            label: 'DEJA',
            width: 115,
            alignment: TextAlign.right,
            cellBuilder: (e) => Text(importeEnPantalla(e.resultado.dejaMenores), style: cifra(true)),
          ),
          RisegColumn(
            label: 'POR COBRAR',
            width: 115,
            alignment: TextAlign.right,
            cellBuilder: (e) => Text(e.faltaMenores == 0 ? '—' : importeEnPantalla(e.faltaMenores), style: cifra()),
          ),
          RisegColumn(
            label: 'ESTADO',
            width: 180,
            cellBuilder: (e) {
              final s = estadoDeEvento(e);
              return Etiqueta(s.texto, tono: s.tono);
            },
          ),
        ],
      ),
    );
  }
}

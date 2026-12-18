/// **TIEMPOS EXTRA** (Personal 7C): quién cubrió qué turno, por qué y cuánto costó.
///
/// Arriba, el resumen del periodo; abajo, la lista con sus filtros. **Lo cancelado va en su
/// propia pestaña** y no cuenta en el resumen. Para verla basta el permiso de ver Personal.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/tiempos_extra_repositorio_http.dart';
import '../modelos/tiempo_extra.dart';
import 'dialogos_de_tiempo_extra.dart';
import 'piezas_de_personal.dart';
import 'piezas_de_tiempo_extra.dart';

class TiemposExtraWebScreen extends StatefulWidget {
  const TiemposExtraWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrir,
    super.key,
  });

  final TiemposExtraRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeTiempoExtra permisos;
  final GuardiaDeSalida? guardia;
  final ValueChanged<String> alAbrir;

  @override
  State<TiemposExtraWebScreen> createState() => _TiemposExtraState();
}

class _TiemposExtraState extends State<TiemposExtraWebScreen> {
  final _hoy = DiaDeNegocio.hoy();

  late DiaDeNegocio _desde = DiaDeNegocio(_hoy.anio, _hoy.mes, 1);
  late DiaDeNegocio _hasta = _hoy;
  String? _servicioId;
  OrigenDeTiempoExtra? _origen;
  EstadoDeTiempoExtra _estado = EstadoDeTiempoExtra.registrado;

  ResumenDeTiemposExtra? _resumen;
  final _paginas = <EstadoDeTiempoExtra, PaginaDeTiemposExtra>{};
  final _filas = <EstadoDeTiempoExtra, List<TiempoExtraDeLaLista>>{};
  Failure? _fallo;
  bool _cargando = true;
  bool _cargandoMas = false;
  int _lectura = 0;

  /// Los servicios que se pueden elegir en el filtro: los de las opciones, y los que ya
  /// salieron en la lista.
  final _servicios = <String, String>{};

  @override
  void initState() {
    super.initState();
    _cargar();
    _leerServicios();
  }

  @override
  void didUpdateWidget(TiemposExtraWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _servicios.clear();
      _servicioId = null;
      _cargar();
      _leerServicios();
    }
  }

  Future<void> _leerServicios() async {
    final leidas = await widget.repositorio.opciones(widget.empresaId);

    if (!mounted) return;

    if (leidas case Ok(value: final o)) {
      setState(() {
        for (final s in o.servicios) {
          _servicios[s.id] = s.nombre;
        }
      });
    }
  }

  Future<_Pagina> _pagina(EstadoDeTiempoExtra estado, {String? cursor}) =>
      widget.repositorio.lista(
        widget.empresaId,
        desde: _desde,
        hasta: _hasta,
        servicioId: _servicioId,
        origen: _origen,
        estado: estado,
        cursor: cursor,
      );

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final (registrados, cancelados, resumen) = await (
      _pagina(EstadoDeTiempoExtra.registrado),
      _pagina(EstadoDeTiempoExtra.cancelado),
      widget.repositorio.resumen(widget.empresaId, desde: _desde, hasta: _hasta),
    ).wait;

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;

      for (final (estado, leida) in [
        (EstadoDeTiempoExtra.registrado, registrados),
        (EstadoDeTiempoExtra.cancelado, cancelados),
      ]) {
        leida.when(
          ok: (p) {
            _paginas[estado] = p;
            _filas[estado] = p.filas;
            for (final f in p.filas) {
              _servicios[f.servicio.id] = f.servicio.nombre;
            }
          },
          failure: (f) => _fallo ??= f,
        );
      }

      // EL RESUMEN NO DETIENE LA LISTA: sin él, las cifras dicen «—».
      _resumen = resumen.when(ok: (r) => r, failure: (_) => null);
    });
  }

  Future<void> _cargarMas() async {
    final cursor = _paginas[_estado]?.siguiente;
    if (cursor == null) return;

    final estado = _estado;
    final lectura = _lectura;

    setState(() => _cargandoMas = true);

    final leida = await _pagina(estado, cursor: cursor);

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargandoMas = false;
      leida.when(
        ok: (p) {
          _paginas[estado] = p;
          _filas[estado] = [...?_filas[estado], ...p.filas];
        },
        failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
      );
    });
  }

  void _filtrar(VoidCallback cambio) {
    setState(cambio);
    _cargar();
  }

  bool get _hayFiltros =>
      _servicioId != null ||
      _origen != null ||
      _desde != DiaDeNegocio(_hoy.anio, _hoy.mes, 1) ||
      _hasta != _hoy;

  void _limpiar() => _filtrar(() {
    _servicioId = null;
    _origen = null;
    _desde = DiaDeNegocio(_hoy.anio, _hoy.mes, 1);
    _hasta = _hoy;
  });

  Future<void> _registrar() async {
    final guardia = widget.guardia;
    if (guardia == null) return;

    final hecho = await mostrarRegistrarTiempoExtra(
      context,
      donde: (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: guardia),
    );

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se registró el tiempo extra ${hecho.fila.folio}.');
    widget.alAbrir(hecho.fila.id);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final filas = _filas[_estado];

    return Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: switch ((filas, _fallo)) {
        (_, final f?) => RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudieron leer los tiempos extra',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
        (final lista?, _) => Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [_portada(), _barra(), _tabla(lista)],
              ),
            ),
            if (_cargando) const LinearProgressIndicator(),
          ],
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _portada() {
    final r = _resumen;
    final puedeRegistrar = widget.permisos.registrar && widget.guardia != null;

    final vidrios = [
      Vidrio(
        'Coberturas',
        key: const Key('tiempos-extra-coberturas'),
        valor: r == null ? '—' : '${r.coberturas}',
        nota: r == null ? null : porOrigenEnPalabras(r),
        grande: true,
      ),
      Vidrio(
        'Servicios cubiertos',
        key: const Key('tiempos-extra-servicios'),
        valor: r == null ? '—' : '${r.serviciosCubiertos}',
        nota: switch (r?.servicioQueMasPidio) {
          final t? when t.cuantas > 1 => '${t.nombre} es el que más pidió: ${t.cuantas}',
          _ => null,
        },
        grande: true,
      ),
      Vidrio(
        'Faltas cubiertas',
        key: const Key('tiempos-extra-faltas'),
        valor: r == null ? '—' : '${r.faltasCubiertas}',
        nota: 'Se anotan en el expediente de quien faltó',
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('tiempos-extra-portada'),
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
                  RotuloClaro('Tiempos extra · ${periodoEnPalabras(_desde, _hasta)}'),
                  DineroEnGrande(r?.totalMenores ?? 0, moneda: r?.moneda ?? 'MXN'),
                  const TextoClaro('pagados para cubrir turnos, con sus costos adicionales'),
                ],
              ),
              if (puedeRegistrar)
                BotonDePortada(
                  key: const Key('tiempos-extra-registrar'),
                  texto: 'Registrar tiempo extra',
                  icono: Icons.add,
                  alPulsar: _registrar,
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(
                    spacing: AppSpacing.sm,
                    children: [for (final v in vidrios) Expanded(child: v)],
                  ),
          ),
        ],
      ),
    );
  }

  String _cuantas(EstadoDeTiempoExtra e) => switch (_filas[e]) {
    null => '…',
    final l => '${l.length}${_paginas[e]?.siguiente == null ? '' : '+'}',
  };

  Widget _barra() {
    final servicios = _servicios.entries.toList()..sort((a, b) => a.value.compareTo(b.value));

    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        SizedBox(
          width: 170,
          child: CampoDeFecha(
            key: const Key('tiempos-extra-desde'),
            etiqueta: 'Desde',
            dia: _desde,
            alElegir: (d) => _filtrar(() {
              _desde = d;
              if (_hasta.diasDesde(d) < 0) _hasta = d;
            }),
          ),
        ),
        SizedBox(
          width: 170,
          child: CampoDeFecha(
            key: const Key('tiempos-extra-hasta'),
            etiqueta: 'Hasta',
            dia: _hasta,
            alElegir: (d) => _filtrar(() {
              _hasta = d;
              if (d.diasDesde(_desde) < 0) _desde = d;
            }),
          ),
        ),
        SizedBox(
          width: 240,
          child: RisegSelect<String?>(
            key: const Key('tiempos-extra-filtro-servicio'),
            label: 'Servicio',
            value: _servicioId,
            items: [
              const RisegSelectItem(value: null, label: 'Todos'),
              for (final MapEntry(:key, :value) in servicios) RisegSelectItem(value: key, label: value),
            ],
            onChanged: (v) => _filtrar(() => _servicioId = v),
          ),
        ),
        SizedBox(
          width: 190,
          child: RisegSelect<OrigenDeTiempoExtra?>(
            key: const Key('tiempos-extra-filtro-origen'),
            label: 'Origen',
            value: _origen,
            items: [
              const RisegSelectItem(value: null, label: 'Todos'),
              for (final o in OrigenDeTiempoExtra.values) RisegSelectItem(value: o, label: o.nombre),
            ],
            onChanged: (v) => _filtrar(() => _origen = v),
          ),
        ),
        if (_hayFiltros)
          TextButton(
            key: const Key('tiempos-extra-limpiar'),
            onPressed: _limpiar,
            child: const Text('Limpiar filtros'),
          ),
        PastillasDeEstado(
          elegida: _estado,
          cuantas: {for (final e in EstadoDeTiempoExtra.values) e: _cuantas(e)},
          alElegir: (e) => setState(() => _estado = e),
        ),
      ],
    );
  }

  Widget _tabla(List<TiempoExtraDeLaLista> filas) {
    final colors = context.colors;
    final siguiente = _paginas[_estado]?.siguiente;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RisegTableBase<TiempoExtraDeLaLista>(
            key: const Key('tiempos-extra-tabla'),
            loading: false,
            rows: filas,
            hoverColor: colors.accentSoftBg,
            rowVerticalPadding: AppSpacing.sm,
            conLineas: true,
            onRowTap: (t) => widget.alAbrir(t.id),
            emptyState: _estado == EstadoDeTiempoExtra.cancelado
                ? const RisegEmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Ningún tiempo extra cancelado',
                    message: 'Si se cancela uno, aquí queda con su motivo.',
                  )
                : _hayFiltros
                ? const RisegEmptyState(
                    icon: Icons.filter_alt_off_outlined,
                    title: 'Ninguno con esos filtros',
                    message: 'Cambia las fechas o quita los filtros para ver más.',
                  )
                : const RisegEmptyState(
                    icon: Icons.more_time,
                    title: 'Todavía no hay tiempos extra este mes',
                    message: 'Cuando alguien cubra un turno, regístralo aquí con lo que se pagó.',
                  ),
            columns: [
              RisegColumn(
                label: 'FOLIO',
                width: 130,
                cellBuilder: (t) => Text(
                  t.folio,
                  style: AppTypography.bodyStrong.copyWith(color: colors.accentText),
                ),
              ),
              RisegColumn(
                label: 'FECHA',
                width: 120,
                cellBuilder: (t) => Text(fechaDeNegocioCorta(t.fecha)),
              ),
              RisegColumn(
                label: 'SERVICIO',
                cellBuilder: (t) => ArribaYAbajo(t.servicio.nombre, t.servicio.dondeQueda),
              ),
              RisegColumn(
                label: 'ORIGEN',
                width: 130,
                cellBuilder: (t) => Align(
                  alignment: Alignment.centerLeft,
                  child: EtiquetaDeOrigen(t.origen),
                ),
              ),
              RisegColumn(
                label: 'QUIÉN CUBRIÓ',
                cellBuilder: (t) => Row(
                  spacing: AppSpacing.sm,
                  children: [
                    InicialesRedondas(
                      id: t.cubre.empleadoId ?? t.cubre.nombre,
                      nombre: t.cubre.nombre,
                      lado: 32,
                    ),
                    Expanded(child: ArribaYAbajo(t.cubre.nombre, t.quienCubrioDebajo)),
                  ],
                ),
              ),
              RisegColumn(
                label: 'TURNO',
                width: 170,
                cellBuilder: (t) => Text(t.turno.nombre, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              RisegColumn(
                label: 'TOTAL',
                width: 130,
                alignment: TextAlign.right,
                cellBuilder: (t) => Text(
                  importeEnPantalla(t.totalMenores, t.moneda),
                  style: AppTypography.bodyStrong.copyWith(
                    fontFeatures: AppTypography.dataFeatures,
                    decoration: t.cancelado ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ],
          ),
          if (siguiente != null)
            Center(
              child: TextButton(
                key: const Key('tiempos-extra-mas'),
                onPressed: _cargandoMas ? null : _cargarMas,
                child: Text(_cargandoMas ? 'Leyendo…' : 'Ver más'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              'El total es el pago más sus costos adicionales. Los cancelados van en su propia '
              'pestaña y no cuentan en el resumen. Para verla basta el permiso de ver Personal.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

typedef _Pagina = Result<PaginaDeTiemposExtra>;

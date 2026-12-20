/// **ACTIVOS** (9A, p9a-1): todo lo que tiene la empresa y quién tiene cada cosa.
///
/// Arriba, cuántos hay y dónde están; luego los tipos, las pestañas «Activos» y «Dados de baja»
/// (🚫 nunca juntos) y la tabla. Dar de alta pide `PermisoCompany.vehiculosCrear`.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/dialogos_de_nomina.dart' show diaDePagoCorto;
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/activos_repositorio_http.dart';
import '../modelos/activo.dart';
import 'dialogos_de_activo.dart';
import 'piezas_de_activo.dart';

class ActivosWebScreen extends StatefulWidget {
  const ActivosWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrir,
    super.key,
  });

  final ActivosRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeActivos permisos;
  final GuardiaDeSalida? guardia;
  final ValueChanged<String> alAbrir;

  @override
  State<ActivosWebScreen> createState() => _ActivosState();
}

class _ActivosState extends State<ActivosWebScreen> {
  EstadoDeActivo _estado = EstadoDeActivo.activos;
  String? _tipoId;
  final _buscar = TextEditingController();
  Timer? _espera;

  ListaDeActivos? _lista;
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ActivosWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _lista = null;
      _tipoId = null;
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

    final leida = await widget.repositorio.lista(
      widget.empresaId,
      estado: _estado,
      tipoId: _tipoId,
      buscar: _buscar.text,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      leida.when(ok: (l) => _lista = l, failure: (f) => _fallo = f);
    });
  }

  void _elegirEstado(EstadoDeActivo e) {
    setState(() => _estado = e);
    _cargar();
  }

  void _elegirTipo(String? id) {
    setState(() => _tipoId = id);
    _cargar();
  }

  void _alBuscar(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), _cargar);
  }

  Future<void> _nuevo() async {
    final guardia = widget.guardia;
    if (guardia == null) return;

    final hecho = await mostrarNuevoActivo(
      context,
      donde: (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: guardia),
    );

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se dio de alta ${hecho.folio}.');
    widget.alAbrir(hecho.id);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_lista, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer los activos',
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
                _portada(l.resumen),
                if (l.resumen.resguardosSinFirmar > 0 && _estado == EstadoDeActivo.activos)
                  _avisoDeResguardos(l.resumen.resguardosSinFirmar),
                _tipos(l),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        Pastilla(
                          key: const Key('activos-activos'),
                          texto: 'Activos (${l.vigentes})',
                          elegida: _estado == EstadoDeActivo.activos,
                          alPulsar: () => _elegirEstado(EstadoDeActivo.activos),
                        ),
                        Pastilla(
                          key: const Key('activos-baja'),
                          texto: 'Dados de baja (${l.deBaja})',
                          elegida: _estado == EstadoDeActivo.baja,
                          alPulsar: () => _elegirEstado(EstadoDeActivo.baja),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 320,
                      child: RisegTextField(
                        key: const Key('activos-buscar'),
                        label: 'Buscar',
                        hint: 'Folio, nombre, serie, placas o quién lo tiene',
                        controller: _buscar,
                        prefixIcon: Icons.search,
                        onChanged: _alBuscar,
                      ),
                    ),
                  ],
                ),
                _tabla(l.activos),
                Text(
                  'Cada empresa crea sus propios tipos (pestaña «Tipos»). Lo que se vende, se roba o ya no '
                  'sirve se da de baja con su motivo y pasa a «Dados de baja»; nada se borra. Lo que se '
                  'compra por cantidad (papel, químicos, bolsas) va en Compras e inventario.',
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

  Widget _portada(ResumenDeActivos r) {
    final puedeCrear = widget.permisos.crear && widget.guardia != null;

    final vidrios = [
      Vidrio(
        'Activos',
        key: const Key('activos-total'),
        valor: '${r.total}',
        nota: r.costoMenores > 0 ? 'valen ${importeEnPantalla(r.costoMenores)} de compra' : 'sin costo capturado',
        grande: true,
      ),
      Vidrio(
        'Con alguien',
        key: const Key('activos-con-alguien'),
        valor: '${r.conAlguien}',
        nota: '${cuantosDe(r.personas, 'persona', 'personas')} · ${cuantosDe(r.servicios, 'servicio', 'servicios')}',
        grande: true,
      ),
      Vidrio(
        'En bodega o sucursal',
        key: const Key('activos-en-bodega'),
        valor: '${r.enBodega}',
        nota: r.fuera == 0 ? 'ninguno fuera' : '${r.fuera} fuera (taller…)',
        grande: true,
      ),
      Vidrio(
        'Resguardos sin firmar',
        key: const Key('activos-sin-firmar'),
        valor: '${r.resguardosSinFirmar}',
        nota: r.resguardosSinFirmar == 0 ? 'todos firmados' : 'sube la hoja firmada',
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('activos-portada'),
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
                  const RotuloClaro('Activos'),
                  Text('Todo lo que tiene tu empresa', style: AppTypography.heading1.copyWith(color: Colors.white)),
                  const TextoClaro(
                    'Vehículos, maquinaria, herramienta, cómputo, celulares, muebles… y quién tiene cada cosa',
                  ),
                ],
              ),
              if (puedeCrear)
                BotonDePortada(
                  key: const Key('activos-nuevo'),
                  texto: 'Nuevo activo',
                  icono: Icons.add,
                  alPulsar: _nuevo,
                ),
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

  Widget _avisoDeResguardos(int n) => Container(
    key: const Key('activos-aviso-resguardos'),
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: context.colors.warningBg,
      borderRadius: AppRadius.mdRadius,
      border: Border.all(color: context.colors.warning.withValues(alpha: 0.4)),
    ),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        Icon(Icons.draw_outlined, color: context.colors.warning),
        Expanded(
          child: Text(
            n == 1
                ? 'Hay 1 resguardo sin firmar. Ábrelo, imprímelo y sube la hoja firmada: el aviso se quita solo.'
                : 'Hay $n resguardos sin firmar. Ábrelos, imprímelos y sube la hoja firmada: el aviso se quita solo.',
            style: AppTypography.body.copyWith(color: context.colors.warning),
          ),
        ),
      ],
    ),
  );

  Widget _tipos(ListaDeActivos l) {
    final todos = l.porTipo.fold<int>(0, (s, t) => s + t.cuantos);

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        Pastilla(
          key: const Key('activos-tipo-todos'),
          texto: 'Todos $todos',
          elegida: _tipoId == null,
          azul: true,
          alPulsar: () => _elegirTipo(null),
        ),
        for (final t in l.porTipo)
          Pastilla(
            key: Key('activos-tipo-${t.tipoId}'),
            texto: '${t.nombre} ${t.cuantos}',
            elegida: _tipoId == t.tipoId,
            azul: true,
            alPulsar: () => _elegirTipo(t.tipoId),
          ),
      ],
    );
  }

  Widget _tabla(List<ActivoEnLista> filas) {
    final colors = context.colors;
    final deBaja = _estado == EstadoDeActivo.baja;
    final buscando = _buscar.text.trim().isNotEmpty || _tipoId != null;

    return RisegTarjeta(
      hijo: RisegTableBase<ActivoEnLista>(
        key: const Key('activos-tabla'),
        loading: false,
        rows: filas,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: (a) => widget.alAbrir(a.id),
        emptyState: switch ((deBaja, buscando)) {
          (_, true) => const RisegEmptyState(
            icon: Icons.search_off,
            title: 'Nada con eso',
            message: 'Prueba con otra palabra o elige «Todos».',
          ),
          (false, _) => const RisegEmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'Todavía no hay activos',
            message: 'Da de alta lo que tiene tu empresa y a quién se lo entregaste.',
          ),
          (true, _) => const RisegEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Ninguno dado de baja',
            message: 'Lo que se venda, se pierda o ya no sirva queda aquí con su motivo.',
          ),
        },
        columns: [
          RisegColumn(
            label: 'FOLIO',
            width: 115,
            cellBuilder: (a) => Text(a.folio, style: AppTypography.bodyStrong),
          ),
          RisegColumn(
            label: 'QUÉ ES',
            cellBuilder: (a) => Row(
              spacing: AppSpacing.sm,
              children: [
                IconoDeActivo(a.familia),
                Expanded(
                  child: ArribaYAbajo(a.nombre, [a.tipo, if (a.abajo.isNotEmpty) a.abajo].join(' · ')),
                ),
              ],
            ),
          ),
          RisegColumn(
            label: deBaja ? 'BAJA' : 'QUIÉN LO TIENE',
            cellBuilder: (a) => switch ((a.donde, a.baja)) {
              (_, final b?) => ArribaYAbajo(
                diaDePagoCorto(b.dia),
                [if (b.comprador case final c?) 'a $c', if (b.nota case final n?) n].join(' · '),
              ),
              (final d?, _) => Row(
                spacing: AppSpacing.sm,
                children: [
                  Icon(iconoDeDonde(d.donde), size: 20, color: colors.textMuted),
                  Expanded(child: ArribaYAbajo(d.nombre, '${d.abajo} · desde ${diaDePagoCorto(d.desde)}')),
                ],
              ),
              _ => const Text('—'),
            },
          ),
          RisegColumn(
            label: 'COSTO',
            width: 130,
            alignment: TextAlign.right,
            cellBuilder: (a) => Text(
              a.costoMenores == null ? '—' : importeEnPantalla(a.costoMenores),
              style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
            ),
          ),
          RisegColumn(
            label: 'ESTADO',
            width: 170,
            cellBuilder: (a) => EtiquetaDeActivo(key: Key('activos-estado-${a.folio}'), donde: a.donde, baja: a.baja),
          ),
        ],
      ),
    );
  }
}

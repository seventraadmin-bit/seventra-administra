/// **ENTREGAS** (10B): lo que sale de la bodega a una persona o a un servicio.
///
/// Arriba, el resumen; las pestañas «Entregas», «Canceladas» (🚫 nunca juntas) y «En lavandería o
/// reparación», con su «Regresó»; abajo, los paquetes. Entregar y recibir piden
/// `PermisoCompany.inventarioCrear`; los paquetes, `inventarioCorregir`.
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
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/entregas.dart';
import 'dialogos_de_entrega.dart';
import 'piezas_de_inventario.dart';

enum _Pestana { entregas, canceladas, fuera }

class EntregasWebScreen extends StatefulWidget {
  const EntregasWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrir,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeInventario permisos;
  final GuardiaDeSalida? guardia;
  final ValueChanged<String> alAbrir;

  @override
  State<EntregasWebScreen> createState() => _EntregasState();
}

class _EntregasState extends State<EntregasWebScreen> {
  _Pestana _pestana = _Pestana.entregas;
  final _buscar = TextEditingController();
  Timer? _espera;

  ListaDeEntregas? _lista;
  List<Paquete>? _paquetes;
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
    _leerPaquetes();
  }

  @override
  void didUpdateWidget(EntregasWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _lista = null;
      _paquetes = null;
      _cargar();
      _leerPaquetes();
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

    final leida = await widget.repositorio.entregas(
      widget.empresaId,
      canceladas: _pestana == _Pestana.canceladas,
      buscar: _buscar.text,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      leida.when(ok: (l) => _lista = l, failure: (f) => _fallo = f);
    });
  }

  Future<void> _leerPaquetes() async {
    final leidos = await widget.repositorio.paquetes(widget.empresaId);

    if (!mounted) return;

    setState(() => _paquetes = leidos.when(ok: (p) => p, failure: (_) => const []));
  }

  void _elegir(_Pestana p) {
    final antes = _pestana;
    setState(() => _pestana = p);
    if ((antes == _Pestana.canceladas) != (p == _Pestana.canceladas)) _cargar();
  }

  void _alBuscar(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), _cargar);
  }

  DondeInventario? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  Future<void> _entregar({String? personaId, List<ParaEntregar> llevar = const []}) async {
    final donde = _donde;
    if (donde == null) return;

    final hecha = await mostrarEntregar(context, donde: donde, personaId: personaId, llevar: llevar);

    if (hecha == null || !mounted) return;

    RisegFeedback.showSuccess(
      context,
      hecha.resguardo == null
          ? 'Quedó la entrega ${hecha.folio}.'
          : 'Quedó la entrega ${hecha.folio} con su resguardo ${hecha.resguardo!.folio}.',
    );
    widget.alAbrir(hecha.id);
  }

  Future<void> _recibir() async {
    final donde = _donde;
    if (donde == null) return;

    final opciones = await widget.repositorio.opcionesDeEntrega(widget.empresaId);
    if (!mounted) return;

    final personas = opciones.when(ok: (o) => o.personas, failure: (_) => const <PersonaParaEntregar>[]);
    final hecho = await mostrarRecibir(context, donde: donde, personas: personas);

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Quedó lo que regresó de ${hecho.tiene.nombre}.');
    await _cargar();

    if (hecho.reemplazo.isNotEmpty && mounted) {
      await _entregar(personaId: hecho.tiene.personaId, llevar: hecho.reemplazo);
    }
  }

  Future<void> _regreso(Fuera f) async {
    final donde = _donde;
    if (donde == null) return;

    final opciones = await widget.repositorio.opcionesDeEntrega(widget.empresaId);
    if (!mounted) return;

    final hecho = await mostrarRegreso(
      context,
      donde: donde,
      fuera: f,
      bodegas: opciones.when(ok: (o) => o.bodegas, failure: (_) => const []),
    );

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Quedó: ${f.que} regresó.');
    await _cargar();
  }

  Future<void> _paquete({Paquete? corrige}) async {
    final donde = _donde;
    if (donde == null) return;

    final opciones = await widget.repositorio.opcionesDeEntrega(widget.empresaId);
    if (!mounted) return;

    final articulos = opciones.when(ok: (o) => o.articulos, failure: (_) => const <ArticuloParaEntregar>[]);
    final hecho = await mostrarPaquete(context, donde: donde, articulos: articulos, corrige: corrige);

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(
      context,
      corrige == null ? 'Quedó el paquete ${hecho.nombre}.' : 'Quedó corregido ${hecho.nombre}.',
    );
    await _leerPaquetes();
  }

  Future<void> _archivar(Paquete p) async {
    final hecho = await widget.repositorio.archivarPaquete(widget.empresaId, p.id, version: p.version);

    if (!mounted) return;

    hecho.when(
      ok: (_) {
        RisegFeedback.showSuccess(context, 'Se archivó ${p.nombre}. Las entregas que lo usaron no cambian.');
        _leerPaquetes();
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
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
        title: 'No se pudieron leer las entregas',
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
                          key: const Key('entregas-vigentes'),
                          texto: 'Entregas (${l.vigentes})',
                          elegida: _pestana == _Pestana.entregas,
                          alPulsar: () => _elegir(_Pestana.entregas),
                        ),
                        Pastilla(
                          key: const Key('entregas-canceladas'),
                          texto: 'Canceladas (${l.canceladas})',
                          elegida: _pestana == _Pestana.canceladas,
                          alPulsar: () => _elegir(_Pestana.canceladas),
                        ),
                        Pastilla(
                          key: const Key('entregas-fuera'),
                          texto: 'En lavandería o reparación (${l.fuera.length})',
                          elegida: _pestana == _Pestana.fuera,
                          alPulsar: () => _elegir(_Pestana.fuera),
                        ),
                      ],
                    ),
                    if (_pestana != _Pestana.fuera)
                      SizedBox(
                        width: 320,
                        child: RisegTextField(
                          key: const Key('entregas-buscar'),
                          label: 'Buscar',
                          hint: 'Folio, persona, servicio o artículo',
                          controller: _buscar,
                          prefixIcon: Icons.search,
                          onChanged: _alBuscar,
                        ),
                      ),
                  ],
                ),
                if (_pestana == _Pestana.fuera) _fuera(l.fuera) else _tabla(l.entregas),
                _paquetesDe(),
                Text(
                  'Lo usado nunca se mezcla con lo nuevo: lo que regresa bien entra como usado y se elige al entregar. '
                  'A una persona sale su resguardo (RES-…, el mismo de Activos) y lo que se cobra crea su descuento. '
                  'A un servicio es consumo. Una entrega se cancela con su motivo mientras no haya regresado nada.',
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

  Widget _portada(ResumenDeEntregas r) {
    final puede = widget.permisos.crear && widget.guardia != null;
    final vidrios = [
      Vidrio(
        'Entregas del mes',
        key: const Key('entregas-del-mes'),
        valor: '${r.cuantas}',
        // CORTA, PARA QUE QUEPA EN UN RENGLÓN: LO QUE ES CERO NO SE DICE.
        nota: switch ([
          if (r.piezas > 0) r.piezas == 1 ? '1 pieza' : '${r.piezas} piezas',
          if (r.personas > 0) r.personas == 1 ? '1 persona' : '${r.personas} personas',
          if (r.servicios > 0) r.servicios == 1 ? '1 servicio' : '${r.servicios} servicios',
        ].join(' · ')) {
          '' => 'ninguna todavía',
          final x => x,
        },
        grande: true,
      ),
      Vidrio(
        'Valor de lo entregado',
        key: const Key('entregas-valor'),
        valor: importeEnPantalla(r.valorMenores),
        nota: 'lo usado, a su valor de usado',
        grande: true,
      ),
      Vidrio(
        'Se cobra',
        key: const Key('entregas-cobro'),
        valor: importeEnPantalla(r.cobroMenores),
        nota: r.cobroMenores == 0 ? 'nada este mes' : 'en descuentos de nómina',
        grande: true,
      ),
      Vidrio(
        'Resguardos sin firmar',
        key: const Key('entregas-sin-firmar'),
        valor: '${r.sinFirmar}',
        nota: r.sinFirmar == 0 ? 'todos firmados' : 'sube la foto del firmado',
        grande: true,
      ),
      Vidrio(
        'En lavandería o reparación',
        key: const Key('entregas-fuera-total'),
        valor: '${r.fuera}',
        nota: r.fuera == 0 ? 'nada fuera' : 'esperan su «Regresó»',
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('entregas-portada'),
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
                  const RotuloClaro('Entregas'),
                  Text(
                    'Uniforme, equipo y lo que sale de la bodega',
                    style: AppTypography.heading1.copyWith(color: Colors.white),
                  ),
                  const TextoClaro('A una persona con su resguardo, o a un servicio como consumo'),
                ],
              ),
              if (puede)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    BotonDePortada(
                      key: const Key('entregas-recibir'),
                      texto: 'Recibir lo que regresa',
                      icono: Icons.assignment_return_outlined,
                      contorno: true,
                      alPulsar: _recibir,
                    ),
                    BotonDePortada(
                      key: const Key('entregas-entregar'),
                      texto: 'Entregar',
                      icono: Icons.add,
                      alPulsar: _entregar,
                    ),
                  ],
                ),
            ],
          ),
          LayoutBuilder(
            builder:
                (context, caja) =>
                    caja.maxWidth < 900
                        ? Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            for (final v in vidrios)
                              SizedBox(
                                width: caja.maxWidth < 560 ? caja.maxWidth : (caja.maxWidth - AppSpacing.sm) / 2,
                                child: v,
                              ),
                          ],
                        )
                        : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  Widget _tabla(List<EntregaEnLista> filas) {
    final colors = context.colors;
    final canceladas = _pestana == _Pestana.canceladas;

    return RisegTarjeta(
      hijo: RisegTableBase<EntregaEnLista>(
        key: const Key('entregas-tabla'),
        loading: false,
        rows: filas,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: (e) => widget.alAbrir(e.id),
        emptyState: switch ((canceladas, _buscar.text.trim().isNotEmpty)) {
          (_, true) => const RisegEmptyState(
            icon: Icons.search_off,
            title: 'Nada con eso',
            message: 'Prueba con otra palabra.',
          ),
          (false, _) => const RisegEmptyState(
            icon: Icons.checkroom_outlined,
            title: 'Todavía no hay entregas',
            message: 'Entrega uniforme o equipo a una persona, con su resguardo, o a un servicio como consumo.',
          ),
          (true, _) => const RisegEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Ninguna cancelada',
            message: 'Lo que se cancela queda aquí con su motivo.',
          ),
        },
        columns: [
          RisegColumn(label: 'FOLIO', width: 120, cellBuilder: (e) => Text(e.folio, style: AppTypography.bodyStrong)),
          RisegColumn(label: 'FECHA', width: 100, cellBuilder: (e) => Text(diaDeInventario(e.dia))),
          RisegColumn(
            label: 'A QUIÉN',
            width: 230,
            cellBuilder:
                (e) => ArribaYAbajo(e.quien, [e.aQuien.nombre, if (e.detalleDeQuien case final d?) d].join(' · ')),
          ),
          RisegColumn(
            label: 'LO QUE SE LLEVÓ',
            cellBuilder:
                (e) => ArribaYAbajo(
                  e.resumen,
                  [
                    'de ${e.bodega}',
                    if (e.activos > 0) e.activos == 1 ? '1 activo' : '${e.activos} activos',
                  ].join(' · '),
                ),
          ),
          RisegColumn(
            label: 'VALOR',
            width: 120,
            alignment: TextAlign.right,
            cellBuilder:
                (e) => Text(
                  importeEnPantalla(e.valorMenores, e.moneda),
                  style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
                ),
          ),
          RisegColumn(
            label: 'SE COBRA',
            width: 120,
            alignment: TextAlign.right,
            cellBuilder:
                (e) => Text(
                  e.cobroMenores == 0 ? '—' : importeEnPantalla(e.cobroMenores, e.moneda),
                  style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                ),
          ),
          RisegColumn(
            label: 'RESGUARDO',
            width: 140,
            cellBuilder:
                (e) => switch ((e.resguardo, e.firmado)) {
                  (null, _) => Text(
                    e.aQuien == AQuien.servicio ? 'consumo' : '—',
                    style: AppTypography.body.copyWith(color: colors.textMuted),
                  ),
                  (final r?, true) => Etiqueta('$r · firmado', tono: TonoDeEtiqueta.verde),
                  (final r?, false) => Etiqueta('$r · sin firmar', tono: TonoDeEtiqueta.ambar),
                },
          ),
        ],
      ),
    );
  }

  Widget _fuera(List<Fuera> fuera) {
    final colors = context.colors;
    final puede = widget.permisos.crear && widget.guardia != null;

    return RisegTarjeta(
      hijo: RisegTableBase<Fuera>(
        key: const Key('entregas-tabla-fuera'),
        loading: false,
        rows: fuera,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: (f) => widget.alAbrir(f.entregaId),
        emptyState: const RisegEmptyState(
          icon: Icons.local_laundry_service_outlined,
          title: 'Nada en lavandería ni en reparación',
          message: 'Lo que regresa y necesita lavarse o arreglarse espera aquí su «Regresó».',
        ),
        columns: [
          RisegColumn(
            label: 'DÓNDE',
            width: 140,
            cellBuilder:
                (f) => Etiqueta(
                  f.como.nombre,
                  tono: f.como == ComoRegresa.lavanderia ? TonoDeEtiqueta.azul : TonoDeEtiqueta.ambar,
                ),
          ),
          RisegColumn(label: 'QUÉ', cellBuilder: (f) => ArribaYAbajo(f.que, f.lugar ?? '')),
          RisegColumn(label: 'DE QUIÉN', width: 220, cellBuilder: (f) => ArribaYAbajo(f.persona, f.entrega)),
          RisegColumn(label: 'DESDE', width: 110, cellBuilder: (f) => Text(diaDeInventario(f.desde))),
          RisegColumn(
            label: '',
            width: 130,
            cellBuilder:
                (f) =>
                    puede
                        ? TextButton.icon(
                          key: Key('entregas-regreso-${f.parteId}'),
                          onPressed: () => _regreso(f),
                          icon: const Icon(Icons.check, size: 18),
                          label: const Text('Regresó'),
                        )
                        : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _paquetesDe() {
    final colors = context.colors;
    final puede = widget.permisos.corregir && widget.guardia != null;

    return TarjetaConIcono(
      key: const Key('entregas-paquetes'),
      icono: Icons.inventory_outlined,
      titulo: 'Paquetes',
      subtitulo: 'Lo que se entrega junto; la talla se elige al entregar',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          switch (_paquetes) {
            null => const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Center(child: CircularProgressIndicator()),
            ),
            [] => Text(
              'Todavía no hay paquetes. Con uno, «Uniforme de guardia completo» llena la entrega de un clic.',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            ),
            final ps => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, p) in ps.indexed)
                  Container(
                    key: Key('entregas-paquete-${p.id}'),
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    decoration: BoxDecoration(
                      border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle)),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: ArribaYAbajo(p.nombre, p.resumen)),
                        if (puede) ...[
                          TextButton(onPressed: () => _paquete(corrige: p), child: const Text('Corregir')),
                          TextButton(onPressed: () => _archivar(p), child: const Text('Archivar')),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          },
          if (puede)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('entregas-nuevo-paquete'),
                onPressed: _paquete,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Nuevo paquete'),
              ),
            ),
        ],
      ),
    );
  }
}

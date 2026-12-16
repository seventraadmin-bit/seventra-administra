import 'package:flutter/material.dart';

import '../../../../core/branding/fondo_azul_seventra.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/datos/clientes_repositorio_http.dart';
import '../../../comercial/web/modelos/cliente.dart';
import '../../../comercial/web/modelos/cobro.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'dialogo_de_crear_el_mes.dart';
import 'dialogo_de_documento_a_mano.dart';
import 'piezas_de_documento.dart';

/// **LA AGENDA: qué facturas y recibos hay que sacar** (Cobranza F2).
///
/// Aprobada por el dueño en las imágenes f2-1 y f2-2. Se busca **por la fecha en que se
/// emite**, no por el mes que se cobra: uno del 21/dic al 20/ene que se emite en enero está
/// en enero.
///
/// Lo que se está viendo llega en [vista] y sale por [alCambiarVista], porque vive en la
/// dirección: quien navega es el portón.
class AgendaWebScreen extends StatefulWidget {
  const AgendaWebScreen({
    required this.repositorio,
    required this.clientes,
    required this.empresaId,
    required this.vista,
    required this.puedeCrear,
    required this.guardia,
    required this.alCambiarVista,
    required this.alAbrirDocumento,
    required this.alAbrirServicio,
    this.hoy = DiaDeNegocio.hoy,
    super.key,
  });

  final DocumentosRepositorioHttp repositorio;
  final ClientesRepositorioHttp clientes;
  final String empresaId;
  final VistaDeAgenda vista;
  final bool puedeCrear;
  final GuardiaDeSalida guardia;
  final ValueChanged<VistaDeAgenda> alCambiarVista;
  final ValueChanged<String> alAbrirDocumento;

  /// A decir cómo se cobra un servicio que quedó fuera del mes.
  final ValueChanged<String> alAbrirServicio;

  final DiaDeNegocio Function() hoy;

  @override
  State<AgendaWebScreen> createState() => _AgendaWebScreenState();
}

class _AgendaWebScreenState extends State<AgendaWebScreen> {
  List<DocumentoEnLista> _documentos = const [];
  String? _siguiente;
  Failure? _fallo;
  Failure? _falloDeMas;
  bool _cargando = true;
  bool _cargandoMas = false;
  ResumenDeLaAgenda? _resumen;
  List<Cliente> _clientes = const [];

  /// Cada lectura lleva su número: la que llega tarde, de lo que ya no se ve, se tira.
  int _lectura = 0;

  VistaDeAgenda get _vista => widget.vista;

  @override
  void initState() {
    super.initState();
    _cargar();
    _cargarClientes();
  }

  @override
  void didUpdateWidget(AgendaWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.vista != widget.vista || antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargarClientes() async {
    final leidos = await widget.clientes.listar(
      widget.empresaId,
      conServicios: true,
      limite: 200,
    );

    if (!mounted) return;

    // SIN LA LISTA sólo se pierde el filtro, no la agenda.
    leidos.when(
      ok: (p) => setState(() => _clientes = [for (final c in p.clientes) c.cliente]),
      failure: (_) {},
    );
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _cargandoMas = false;
      _fallo = null;
      _falloDeMas = null;
    });

    final (pagina, resumen) = await (
      widget.repositorio.listar(empresaId: widget.empresaId, vista: _vista),
      widget.repositorio.resumen(empresaId: widget.empresaId, mes: _vista.mes),
    ).wait;

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      pagina.when(
        ok: (p) {
          _documentos = p.documentos;
          _siguiente = p.siguiente;
        },
        failure: (f) {
          _documentos = const [];
          _siguiente = null;
          _fallo = f;
        },
      );
      _resumen = resumen.when(ok: (r) => r, failure: (_) => null);
    });
  }

  Future<void> _cargarMas() async {
    final lectura = _lectura;

    setState(() {
      _cargandoMas = true;
      _falloDeMas = null;
    });

    final pagina = await widget.repositorio.listar(
      empresaId: widget.empresaId,
      vista: _vista,
      cursor: _siguiente,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargandoMas = false;
      pagina.when(
        ok: (p) {
          _documentos = [..._documentos, ...p.documentos];
          _siguiente = p.siguiente;
        },
        failure: (f) => _falloDeMas = f,
      );
    });
  }

  // =========================================================================
  // Crear
  // =========================================================================

  Future<void> _crearLosDelMes() async {
    final salida = await mostrarCrearElMes(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      mes: _vista.mes,
    );

    if (!mounted || salida == null) return;

    switch (salida) {
      case SeCrearon(:final cuantos):
        RisegFeedback.showSuccess(
          context,
          cuantos == 1 ? 'Se creó 1 documento.' : 'Se crearon $cuantos documentos.',
        );
        await _cargar();
      case DecirComoSeCobra(:final servicioId):
        widget.alAbrirServicio(servicioId);
      case HacerloAMano(:final cliente):
        await _hacerAMano(cliente);
    }
  }

  Future<void> _hacerAMano([ClienteParaElegir? cliente]) async {
    final delFiltro = _clientes.where((c) => c.id == _vista.clienteId).firstOrNull;
    final creados = await mostrarDocumentoAMano(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      clientes: _clientes,
      elegido:
          cliente ??
          (delFiltro == null
              ? null
              : (id: delFiltro.id, nombre: delFiltro.nombreComercial)),
      mes: _vista.mes,
      guardia: widget.guardia,
    );

    if (!mounted || creados == null) return;

    RisegFeedback.showSuccess(
      context,
      creados.length == 1
          ? 'Se creó ${creados.single.folio}.'
          : 'Se crearon ${creados.length} documentos.',
    );
    await _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          RisegSectionHeader(
            title: 'Agenda',
            description: 'Las facturas y los recibos que hay que sacar, y cuándo.',
            secondaryAction: widget.puedeCrear
                ? RisegButton(
                    key: const Key('agenda-a-mano'),
                    label: 'Hacer uno a mano',
                    variant: RisegButtonVariant.secondary,
                    onPressed: _hacerAMano,
                  )
                : null,
          ),
          if (!_vista.deCualquierMes && widget.puedeCrear && (_resumen?.porCrear ?? 0) > 0)
            _franja(_resumen!.porCrear),
          _mesYVista(),
          if (!_vista.deCualquierMes) _cifras(),
          _lista(),
        ],
      ),
    ),
  );

  Widget _franja(int cuantos) {
    final mes = mesCompleto(_vista.mes);

    return ClipRRect(
      borderRadius: AppRadius.lgRadius,
      child: FondoAzulSeventra(
        anchoDeLaPalomita: 240,
        child: Padding(
          key: const Key('agenda-franja'),
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cuantos == 1
                          ? 'Hay 1 documento de $mes sin crear'
                          : 'Hay $cuantos documentos de $mes sin crear',
                      style: AppTypography.heading3.copyWith(color: Colors.white),
                    ),
                    Text(
                      'Se calculan con lo que capturaste en cada servicio. Antes de crear, '
                      'ves cuáles son.',
                      style: AppTypography.body.copyWith(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
                TextButton(
                  key: const Key('agenda-crear-los-del-mes'),
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.tinta,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdRadius),
                  ),
                  onPressed: _crearLosDelMes,
                  child: Text(cuantos == 1 ? 'Ver y crear 1' : 'Ver y crear los $cuantos'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mesYVista() {
    final sinMes = _vista.deCualquierMes;
    final cuantos = _resumen?.pendientesDeCualquierMes;
    final revisar = widget.puedeCrear && !sinMes && _resumen?.porCrear == 0;

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        children: [
          if (sinMes)
            const Text('Pendientes de cualquier mes', style: AppTypography.heading3)
          else
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              children: [
                _Segmentos(
                  children: [
                    IconButton(
                      key: const Key('agenda-mes-anterior'),
                      tooltip: 'Mes anterior',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => widget.alCambiarVista(_vista.enOtroMes(-1)),
                    ),
                    _Segmento(
                      texto: '${conMayuscula(mesCompleto(_vista.mes))} ${_vista.mes.anio}',
                      marcado: true,
                    ),
                    IconButton(
                      key: const Key('agenda-mes-siguiente'),
                      tooltip: 'Mes siguiente',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => widget.alCambiarVista(_vista.enOtroMes(1)),
                    ),
                  ],
                ),
                // SIN NADA POR CREAR NO HAY FRANJA, y quien quedó fuera del mes no se
                // vería en ninguna parte.
                if (revisar)
                  TextButton(
                    key: const Key('agenda-revisar-el-mes'),
                    onPressed: _crearLosDelMes,
                    child: const Text('¿Falta alguno? Revisar el mes'),
                  ),
              ],
            ),
          _Segmentos(
            children: [
              _Segmento(
                key: const Key('agenda-este-mes'),
                texto: 'Este mes',
                marcado: !sinMes,
                alPulsar: () => widget.alCambiarVista(_vista.con(deCualquierMes: false)),
              ),
              _Segmento(
                key: const Key('agenda-de-cualquier-mes'),
                texto:
                    'Pendientes de cualquier mes${cuantos == null ? '' : ' · $cuantos'}',
                marcado: sinMes,
                // LOS QUE FALTAN POR SACAR SON PENDIENTES: un filtro de estado que venga
                // del mes los dejaría en cero.
                alPulsar: () => widget.alCambiarVista(
                  _vista.con(deCualquierMes: true, estado: () => null),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cifras() {
    final r = _resumen;
    final sinTotal = r?.sinTotal ?? 0;

    return RisegKpiGrid(
      children: [
        RisegStatCard(label: 'PENDIENTES', value: '${r?.pendientes ?? '—'}'),
        RisegStatCard(label: 'SE EMITEN HOY', value: '${r?.hoy ?? '—'}'),
        RisegStatCard(
          label: 'ATRASADOS',
          value: '${r?.atrasados ?? '—'}',
          deltaTone: (r?.atrasados ?? 0) > 0 ? RisegStatusTone.warning : null,
        ),
        RisegStatCard(
          label: 'TOTAL ESPERADO CON IVA',
          value: importeEnPantalla(r?.totalMenores),
          delta: switch (sinTotal) {
            0 => null,
            1 => 'Sin contar 1 que no tiene total',
            _ => 'Sin contar $sinTotal que no tienen total',
          },
        ),
      ],
    );
  }

  Widget _filtros() {
    final clienteElegido = _vista.clienteId;
    final servicioElegido = _vista.servicioId;
    final conocido = _clientes.any((c) => c.id == clienteElegido);

    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        SizedBox(
          width: 260,
          child: RisegSelect<String?>(
            key: const Key('agenda-filtro-cliente'),
            label: 'Cliente',
            value: clienteElegido,
            items: [
              const RisegSelectItem(value: null, label: 'Todos los clientes'),
              for (final c in _clientes) RisegSelectItem(value: c.id, label: c.nombreComercial),
              if (clienteElegido != null && !conocido)
                RisegSelectItem(
                  value: clienteElegido,
                  label: _documentos.firstOrNull?.cliente ?? 'El cliente elegido',
                ),
            ],
            onChanged: (v) =>
                widget.alCambiarVista(_vista.con(clienteId: () => v, servicioId: () => null)),
          ),
        ),
        SizedBox(
          width: 190,
          child: RisegSelect<DocumentoDeCobro?>(
            key: const Key('agenda-filtro-documento'),
            label: 'Documento',
            value: _vista.documento,
            items: [
              const RisegSelectItem(value: null, label: 'Factura y recibo'),
              for (final d in DocumentoDeCobro.values)
                RisegSelectItem(value: d, label: d.corto),
            ],
            onChanged: (v) => widget.alCambiarVista(_vista.con(documento: () => v)),
          ),
        ),
        // LOS DE CUALQUIER MES ya son sólo los que faltan por sacar.
        if (!_vista.deCualquierMes)
          SizedBox(
            width: 200,
            child: RisegSelect<EstadoDeDocumento?>(
              key: const Key('agenda-filtro-estado'),
              label: 'Estado',
              value: _vista.estado,
              items: [
                const RisegSelectItem(value: null, label: 'Todos los estados'),
                for (final e in EstadoDeDocumento.values)
                  RisegSelectItem(value: e, label: e.nombre),
              ],
              onChanged: (v) => widget.alCambiarVista(_vista.con(estado: () => v)),
            ),
          ),
        if (servicioElegido != null)
          InputChip(
            key: const Key('agenda-filtro-servicio'),
            label: Text('Sólo ${_nombreDelServicio(servicioElegido) ?? 'un servicio'}'),
            deleteButtonTooltipMessage: 'Quitar',
            onDeleted: () =>
                widget.alCambiarVista(_vista.con(servicioId: () => null)),
          ),
      ],
    );
  }

  String? _nombreDelServicio(String id) {
    for (final d in _documentos) {
      for (final s in d.servicios) {
        if (s.id == id) return s.nombre;
      }
    }

    return null;
  }

  Widget _lista() {
    final colors = context.colors;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _filtros(),
          const SizedBox(height: AppSpacing.md),
          if (_fallo case final f?)
            RisegEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudo cargar la agenda',
              message: MensajesHumanos.deEmpresa(f),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          else
            RisegTableBase<DocumentoEnLista>(
              loading: _cargando,
              rows: _documentos,
              hoverColor: colors.accentSoftBg,
              rowVerticalPadding: AppSpacing.sm,
              onRowTap: (d) => widget.alAbrirDocumento(d.id),
              emptyState: _vacio(),
              columns: _columnas(colors),
            ),
          if (_falloDeMas case final f?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'No se pudieron traer más. ${MensajesHumanos.deEmpresa(f)}',
                style: AppTypography.caption.copyWith(color: colors.error),
              ),
            ),
          if (_siguiente != null && !_cargando)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Center(
                child: RisegButton(
                  key: const Key('agenda-cargar-mas'),
                  label: 'Cargar más',
                  variant: RisegButtonVariant.secondary,
                  loading: _cargandoMas,
                  onPressed: _cargarMas,
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<RisegColumn<DocumentoEnLista>> _columnas(AppColorScheme colors) => [
    RisegColumn(
      label: 'DOCUMENTO',
      width: 140,
      cellBuilder: (d) => DosRenglones(
        d.folio,
        [d.documento.corto, d.emision?.folio].nonNulls.join(' '),
        estilo: AppTypography.bodyStrong,
        colorDeArriba: colors.accentText,
      ),
    ),
    RisegColumn(
      label: 'CLIENTE Y SERVICIO',
      cellBuilder: (d) => DosRenglones(
        d.cliente,
        d.servicios.map((s) => s.nombre).join(' · '),
        estilo: AppTypography.bodyStrong,
      ),
    ),
    RisegColumn(
      label: 'PERIODO',
      width: 230,
      cellBuilder: (d) {
        final periodo = periodoDelDocumento(
          inicio: d.inicio,
          fin: d.fin,
          servicios: d.servicios,
          juntosEn: d.documento == DocumentoDeCobro.recibo ? 'un recibo' : 'una factura',
        );

        return DosRenglones(periodo.dias, periodo.nota);
      },
    ),
    RisegColumn(
      label: 'SE EMITE',
      width: 150,
      cellBuilder: (d) => DosRenglones(
        fechaDeNegocioCorta(d.seEmite),
        switch (d.faltan) {
          0 => 'Hoy',
          final int n when n == -1 => 'Atrasado 1 día',
          final int n when n < 0 => 'Atrasado ${-n} días',
          _ => switch (d.emision?.fecha) {
            final f? => 'Salió el ${fechaDeNegocioCorta(f)}',
            null => null,
          },
        },
        colorDeAbajo: d.emision == null ? colors.warning : null,
      ),
    ),
    RisegColumn(
      label: 'TOTAL ESPERADO',
      width: 150,
      alignment: TextAlign.right,
      cellBuilder: (d) => Text(
        importeEnPantalla(d.totalMenores, d.moneda),
        textAlign: TextAlign.right,
        style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
      ),
    ),
    RisegColumn(
      label: 'ESTADO',
      width: 150,
      cellBuilder: (d) => Align(
        alignment: Alignment.centerLeft,
        child: InsigniaDeDocumento(d.estado, d.documento),
      ),
    ),
  ];

  Widget _vacio() {
    if (_vista.conFiltros) {
      return RisegEmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: 'Nada con esos filtros',
        message: 'Quítalos para ver lo demás.',
        primaryAction: RisegButton(
          label: 'Quitar los filtros',
          variant: RisegButtonVariant.secondary,
          onPressed: () => widget.alCambiarVista(
            VistaDeAgenda(mes: _vista.mes, deCualquierMes: _vista.deCualquierMes),
          ),
        ),
      );
    }

    if (_vista.deCualquierMes) {
      return const RisegEmptyState(
        icon: Icons.task_alt,
        title: 'No hay nada pendiente',
        message: 'Todos los documentos creados ya se resolvieron.',
      );
    }

    final mes = '${mesCompleto(_vista.mes)} ${_vista.mes.anio}';
    final hayPorCrear = (_resumen?.porCrear ?? 0) > 0;

    return RisegEmptyState(
      icon: Icons.receipt_long_outlined,
      title: 'Todavía no hay documentos de $mes',
      message: hayPorCrear
          ? 'Créalos desde el aviso de arriba.'
          : 'Ningún servicio emite algo en este mes.',
    );
  }
}

/// Los botones pegados de «‹ Enero 2027 ›» y «Este mes | Pendientes…».
class _Segmentos extends StatelessWidget {
  const _Segmentos({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: AppRadius.mdRadius,
      border: Border.all(color: context.colors.borderSubtle),
    ),
    child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: children),
  );
}

class _Segmento extends StatelessWidget {
  const _Segmento({required this.texto, required this.marcado, this.alPulsar, super.key});

  final String texto;
  final bool marcado;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      button: alPulsar != null,
      selected: marcado,
      child: Material(
        color: marcado ? colors.accent : Colors.transparent,
        child: InkWell(
          onTap: marcado ? null : alPulsar,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              texto,
              style: (marcado ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                color: marcado ? Colors.white : colors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

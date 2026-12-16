import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/datos/clientes_repositorio_http.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/complementos_repositorio_http.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../modelos/complemento.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/pago.dart';
import 'dialogos_de_complemento.dart';
import 'filtros_de_finanzas.dart';
import 'piezas_de_documento.dart';

/// **COMPLEMENTOS DE PAGO** (f6-1 y f6-6): qué pagos faltan de complementar y cuáles ya están.
/// Los cancelados, en su pestaña.
///
/// Lo que se está viendo llega en [vista] y sale por [alCambiarVista]: vive en la dirección.
class ComplementosWebScreen extends StatefulWidget {
  const ComplementosWebScreen({
    required this.repositorio,
    required this.cuentas,
    required this.clientes,
    required this.empresaId,
    required this.vista,
    required this.puedeRegistrar,
    required this.guardia,
    required this.alCambiarVista,
    required this.alAbrirComplemento,
    required this.alAbrirPago,
    this.elegir = elegirArchivo,
    super.key,
  });

  final ComplementosRepositorioHttp repositorio;

  /// De aquí salen los clientes del filtro si no puede consultar Comercial.
  final CuentasPorCobrarRepositorioHttp cuentas;

  /// **Nulo si no puede consultar a los clientes.**
  final ClientesRepositorioHttp? clientes;

  final String empresaId;
  final VistaDeComplementos vista;
  final bool puedeRegistrar;
  final GuardiaDeSalida guardia;
  final ValueChanged<VistaDeComplementos> alCambiarVista;
  final ValueChanged<String> alAbrirComplemento;
  final ValueChanged<String> alAbrirPago;
  final SelectorDeArchivo elegir;

  @override
  State<ComplementosWebScreen> createState() => _ComplementosWebScreenState();
}

class _ComplementosWebScreenState extends State<ComplementosWebScreen> {
  late final _buscar = TextEditingController(text: widget.vista.texto);
  Timer? _espera;
  List<ClientePorElegir> _clientes = const [];

  /// Nulo mientras no se lea, o si no se pudo leer.
  int? _faltan;

  /// Cambia cuando lo que se ve pudo quedar viejo: la lista se vuelve a leer.
  int _vuelta = 0;

  VistaDeComplementos get _vista => widget.vista;

  @override
  void initState() {
    super.initState();
    _contar();
    _cargarClientes();
  }

  @override
  void didUpdateWidget(ComplementosWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.vista == widget.vista) return;

    // SI ALGUIEN ESTÁ ESCRIBIENDO, MANDA LO QUE ESCRIBE: lo de la dirección va atrasado.
    final texto = _vista.texto ?? '';
    if (!(_espera?.isActive ?? false) && texto != _buscar.text.trim()) _buscar.text = texto;

    if (antes.vista.clienteId != _vista.clienteId) _contar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargarClientes() async {
    final leidos = await leerClientesPorElegir(
      empresaId: widget.empresaId,
      clientes: widget.clientes,
      cuentas: widget.cuentas,
      // QUIEN YA PAGÓ TODO también tiene complementos.
      listas: const {ListaDeCuentas.porCobrar, ListaDeCuentas.pagadas},
    );

    if (!mounted) return;

    // SIN LA LISTA sólo se pierde el filtro.
    leidos.when(ok: (c) => setState(() => _clientes = c), failure: (_) {});
  }

  Future<void> _contar() async {
    final cliente = _vista.clienteId;
    final cuantos = await widget.repositorio.cuantosFaltan(
      empresaId: widget.empresaId,
      clienteId: cliente,
    );

    if (!mounted || cliente != _vista.clienteId) return;

    setState(() => _faltan = cuantos.when(ok: (n) => n, failure: (_) => null));
  }

  void _alEscribir(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), () {
      final texto = _buscar.text.trim();

      widget.alCambiarVista(_vista.con(texto: () => texto.isEmpty ? null : texto));
    });
  }

  Future<void> _registrar(PagoPorComplementar pago) async {
    final guardado = await mostrarRegistrarComplemento(
      context,
      donde: (
        repositorio: widget.repositorio,
        empresaId: widget.empresaId,
        guardia: widget.guardia,
      ),
      pago: pago,
      elegir: widget.elegir,
    );

    if (!mounted) return;

    if (guardado == null) {
      // PUDO RECHAZARSE porque alguien más movió el pago.
      setState(() => _vuelta++);
      unawaited(_contar());
      return;
    }

    final k = guardado.detalle.complemento;

    if (guardado.aviso case final a?) {
      RisegFeedback.showError(context, a);
    } else {
      RisegFeedback.showSuccess(
        context,
        '${k.nombre} quedó registrado. ${k.folioDelPago} ya está bloqueado.',
      );
    }
    widget.alAbrirComplemento(k.id);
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
          _filtros(),
          if (_vista.lista == ListaDeComplementos.pendientes) ...[
            const CajaDeAviso(
              tono: TonoDeAviso.info,
              mensaje:
                  'Estos pagos son de facturas en parcialidades o diferidas (PPD) y todavía no '
                  'tienen su complemento.',
            ),
            _pendientes(),
          ] else
            _complementos(),
        ],
      ),
    ),
  );

  Widget _filtros() {
    final elegido = _vista.clienteId;
    final cliente = _clientes.isEmpty && elegido == null
        ? null
        : SizedBox(
            width: 240,
            child: FiltroDeCliente(
              key: const Key('complementos-filtro-cliente'),
              clientes: _clientes,
              elegido: elegido,
              nombreDelElegido: null,
              alElegir: (v) => widget.alCambiarVista(_vista.con(clienteId: () => v)),
            ),
          );
    final mes = _vista.lista == ListaDeComplementos.pendientes
        ? null
        : SizedBox(
            width: 200,
            child: FiltroDeMes(
              key: const Key('complementos-filtro-mes'),
              etiqueta: 'Mes en que se timbró',
              mes: _vista.mes,
              alElegir: (v) => widget.alCambiarVista(_vista.con(mes: () => v)),
            ),
          );
    final listas = Segmentos(
      children: [
        for (final l in ListaDeComplementos.values)
          Segmento(
            key: Key('complementos-${l.codigo}'),
            texto: l == ListaDeComplementos.pendientes && (_faltan ?? 0) > 0
                ? '${l.nombre} · $_faltan'
                : l.nombre,
            marcado: l == _vista.lista,
            alPulsar: () => widget.alCambiarVista(_vista.con(lista: l)),
          ),
      ],
    );
    final buscador = RisegSearchField(
      key: const Key('complementos-buscar'),
      hint: 'Buscar por folio',
      controller: _buscar,
      onChanged: _alEscribir,
    );

    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 1000
          ? Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                listas,
                if (cliente != null) cliente,
                if (mes != null) mes,
                buscador,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: AppSpacing.md,
              children: [
                listas,
                if (cliente != null) cliente,
                if (mes != null) mes,
                Expanded(child: buscador),
              ],
            ),
    );
  }

  Text _dinero(int menores, String moneda) => Text(
    importeEnPantalla(menores, moneda),
    textAlign: TextAlign.right,
    style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
  );

  Widget _pendientes() {
    final azul = context.colors.accentText;

    return _Lista<PagoPorComplementar>(
      key: const Key('complementos-los-pendientes'),
      cual: (_vista.clienteId, _vista.texto, _vuelta),
      leer: (cursor) => widget.repositorio.pendientes(
        empresaId: widget.empresaId,
        vista: _vista,
        cursor: cursor,
      ),
      noSePudo: 'No se pudieron cargar los pagos por complementar',
      vacio: _vacio(),
      alAbrir: (p) => widget.alAbrirPago(p.pagoId),
      acciones: widget.puedeRegistrar
          ? (p) => RisegButton(
              key: Key('complementos-registrar-${p.pagoId}'),
              label: 'Registrar complemento',
              variant: RisegButtonVariant.secondary,
              onPressed: () => _registrar(p),
            )
          : null,
      columnas: [
        RisegColumn(
          label: 'PAGO',
          width: 170,
          cellBuilder: (p) => DosRenglones(
            p.folio,
            p.forma.nombre,
            estilo: AppTypography.bodyStrong,
            colorDeArriba: azul,
          ),
        ),
        RisegColumn(
          label: 'CLIENTE',
          cellBuilder: (p) => DosRenglones(
            p.cliente,
            enLista(p.foliosDeCuentas),
            estilo: AppTypography.bodyStrong,
          ),
        ),
        RisegColumn(
          label: 'SE RECIBIÓ',
          width: 130,
          cellBuilder: (p) =>
              Text(fechaDeNegocioCorta(p.recibido), style: AppTypography.body),
        ),
        RisegColumn(
          label: 'NECESITA COMPLEMENTO',
          width: 200,
          alignment: TextAlign.right,
          cellBuilder: (p) => _dinero(p.menores, p.moneda),
        ),
      ],
    );
  }

  Widget _complementos() {
    final colors = context.colors;
    final cancelados = _vista.lista == ListaDeComplementos.cancelados;

    return _Lista<Complemento>(
      key: const Key('complementos-los-registrados'),
      cual: (_vista, _vuelta),
      leer: (cursor) => widget.repositorio.listar(
        empresaId: widget.empresaId,
        vista: _vista,
        cursor: cursor,
      ),
      noSePudo: 'No se pudieron cargar los complementos',
      vacio: _vacio(),
      alAbrir: (k) => widget.alAbrirComplemento(k.id),
      columnas: [
        RisegColumn(
          label: 'COMPLEMENTO',
          width: 160,
          cellBuilder: (k) => DosRenglones(
            k.nombre,
            '${k.folioFiscal.substring(0, 8)}…',
            estilo: AppTypography.bodyStrong,
            colorDeArriba: colors.accentText,
          ),
        ),
        RisegColumn(
          label: 'CLIENTE',
          cellBuilder: (k) => DosRenglones(
            k.cliente,
            'Pago ${k.folioDelPago}',
            estilo: AppTypography.bodyStrong,
          ),
        ),
        RisegColumn(
          label: 'SE TIMBRÓ',
          width: 130,
          cellBuilder: (k) =>
              Text(fechaDeNegocioCorta(k.timbrado), style: AppTypography.body),
        ),
        RisegColumn(
          label: 'IMPORTE',
          width: 150,
          alignment: TextAlign.right,
          cellBuilder: (k) => _dinero(k.importeMenores, k.moneda),
        ),
        if (cancelados)
          RisegColumn(
            label: 'POR QUÉ SE CANCELÓ',
            width: 280,
            cellBuilder: (k) => DosRenglones(
              k.cancelacion?.motivo ?? '',
              loQueLeSigue(k),
              colorDeAbajo: k.faltaElNuevo ? colors.warning : null,
            ),
          )
        else
          RisegColumn(
            label: 'ESTADO',
            width: 140,
            cellBuilder: (k) =>
                Align(alignment: Alignment.centerLeft, child: InsigniaDeComplemento(k)),
          ),
      ],
    );
  }

  Widget _vacio() {
    final pendientes = _vista.lista == ListaDeComplementos.pendientes;
    final filtrado = _vista.clienteId != null || _vista.texto != null;
    final mes = pendientes ? null : _vista.mes;

    if (filtrado || mes != null) {
      return RisegEmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: mes != null && !filtrado
            ? 'Nada en ${mesCompleto(mes)} de ${mes.anio}'
            : 'Nada con esos filtros',
        message: pendientes ? 'Puedes verlos todos.' : 'Puedes verlos de todos los meses.',
        primaryAction: RisegButton(
          key: const Key('complementos-quitar-filtros'),
          label: 'Quitar los filtros',
          variant: RisegButtonVariant.secondary,
          onPressed: () => widget.alCambiarVista(
            VistaDeComplementos(mes: pendientes ? _vista.mes : null, lista: _vista.lista),
          ),
        ),
      );
    }

    final (titulo, mensaje) = switch (_vista.lista) {
      ListaDeComplementos.pendientes => (
        'No falta ningún complemento',
        'Cuando te paguen una factura en parcialidades o diferida (PPD), el pago sale aquí.',
      ),
      ListaDeComplementos.registrados => (
        'Todavía no hay complementos',
        'Se registran desde «Pendientes» o desde el pago.',
      ),
      ListaDeComplementos.cancelados => (
        'No hay complementos cancelados',
        'Los que se cancelen quedan aquí, con su motivo.',
      ),
    };

    return RisegEmptyState(
      icon: pendientes ? Icons.task_alt_outlined : Icons.receipt_outlined,
      title: titulo,
      message: mensaje,
    );
  }
}

/// Qué pasó después de cancelarlo. Nulo si no hay nada que decir.
String? loQueLeSigue(Complemento k) => switch (k.loSustituye) {
  final s? => 'Lo sustituye ${s.nombre}',
  null when k.faltaElNuevo => 'Falta registrar el nuevo',
  null => null,
};

class InsigniaDeComplemento extends StatelessWidget {
  const InsigniaDeComplemento(this.complemento, {super.key});

  final Complemento complemento;

  @override
  Widget build(BuildContext context) => complemento.cancelado
      ? const RisegStatusBadge(label: 'Cancelado', tone: RisegStatusTone.neutral)
      : const RisegStatusBadge(label: 'Registrado', tone: RisegStatusTone.success);
}

/// Una lista que se lee por páginas, y se vuelve a leer desde el principio si cambia [cual].
class _Lista<T> extends StatefulWidget {
  const _Lista({
    required this.cual,
    required this.leer,
    required this.columnas,
    required this.vacio,
    required this.noSePudo,
    required this.alAbrir,
    this.acciones,
    super.key,
  });

  final Object cual;
  final Future<Result<PaginaDe<T>>> Function(String? cursor) leer;
  final List<RisegColumn<T>> columnas;
  final Widget vacio;
  final String noSePudo;
  final ValueChanged<T> alAbrir;
  final Widget Function(T)? acciones;

  @override
  State<_Lista<T>> createState() => _ListaState<T>();
}

class _ListaState<T> extends State<_Lista<T>> {
  List<T> _filas = [];
  String? _siguiente;
  Failure? _fallo;
  Failure? _falloDeMas;
  bool _cargando = true;
  bool _cargandoMas = false;

  /// Cada lectura lleva su número: la que llega tarde, de lo que ya no se ve, se tira.
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(_Lista<T> antes) {
    super.didUpdateWidget(antes);

    if (antes.cual != widget.cual) _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _cargandoMas = false;
      _fallo = null;
      _falloDeMas = null;
    });

    final pagina = await widget.leer(null);

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      _filas = [];
      _siguiente = null;
      pagina.when(ok: _agregar, failure: (f) => _fallo = f);
    });
  }

  Future<void> _cargarMas() async {
    final lectura = _lectura;

    setState(() {
      _cargandoMas = true;
      _falloDeMas = null;
    });

    final pagina = await widget.leer(_siguiente);

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargandoMas = false;
      pagina.when(ok: _agregar, failure: (f) => _falloDeMas = f);
    });
  }

  void _agregar(PaginaDe<T> p) {
    _filas = [..._filas, ...p.filas];
    _siguiente = p.siguiente;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_fallo case final f?)
            RisegEmptyState(
              icon: Icons.cloud_off_outlined,
              title: widget.noSePudo,
              message: MensajesHumanos.deEmpresa(f),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          else
            RisegTableBase<T>(
              loading: _cargando,
              rows: _filas,
              hoverColor: colors.accentSoftBg,
              rowVerticalPadding: AppSpacing.sm,
              onRowTap: widget.alAbrir,
              rowActionsBuilder: widget.acciones,
              actionsWidth: 230,
              emptyState: widget.vacio,
              columns: widget.columnas,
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
                  key: const Key('complementos-cargar-mas'),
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
}

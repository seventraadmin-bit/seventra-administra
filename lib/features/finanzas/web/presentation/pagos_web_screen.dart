import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/datos/clientes_repositorio_http.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../datos/pagos_repositorio_http.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/pago.dart';
import 'dialogos_de_pago.dart';
import 'piezas_de_documento.dart';

class InsigniaDePago extends StatelessWidget {
  const InsigniaDePago(this.estado, {super.key});

  final EstadoDePago estado;

  @override
  Widget build(BuildContext context) => RisegStatusBadge(
    label: estado.nombre,
    tone: switch (estado) {
      EstadoDePago.aplicado => RisegStatusTone.success,
      EstadoDePago.faltaAplicar => RisegStatusTone.warning,
      EstadoDePago.cancelado => RisegStatusTone.neutral,
    },
  );
}

/// **PAGOS** (f5-1): qué dinero entró y qué cuentas cubrió. Los cancelados, en su pestaña.
///
/// Lo que se está viendo llega en [vista] y sale por [alCambiarVista]: vive en la dirección.
class PagosWebScreen extends StatefulWidget {
  const PagosWebScreen({
    required this.repositorio,
    required this.cuentas,
    required this.clientes,
    required this.empresaId,
    required this.vista,
    required this.puedeRegistrar,
    required this.guardia,
    required this.alCambiarVista,
    required this.alAbrirPago,
    this.elegir = elegirArchivo,
    super.key,
  });

  final PagosRepositorioHttp repositorio;

  /// De aquí salen los clientes si no puede consultar Comercial: los que deben algo.
  final CuentasPorCobrarRepositorioHttp cuentas;

  /// **Nulo si no puede consultar a los clientes.**
  final ClientesRepositorioHttp? clientes;

  final String empresaId;
  final VistaDePagos vista;
  final bool puedeRegistrar;
  final GuardiaDeSalida guardia;
  final ValueChanged<VistaDePagos> alCambiarVista;
  final ValueChanged<String> alAbrirPago;
  final SelectorDeArchivo elegir;

  @override
  State<PagosWebScreen> createState() => _PagosWebScreenState();
}

class _PagosWebScreenState extends State<PagosWebScreen> {
  late final _buscar = TextEditingController(text: widget.vista.texto);
  Timer? _espera;

  List<Pago> _pagos = const [];
  String? _siguiente;
  Failure? _fallo;
  Failure? _falloDeMas;
  bool _cargando = true;
  bool _cargandoMas = false;

  /// Nulos mientras no se lean, o si no se pudieron leer.
  List<PagosPorMoneda>? _totales;
  List<ClientePorElegir> _clientes = const [];

  /// Cada lectura lleva su número: la que llega tarde, de lo que ya no se ve, se tira.
  int _lectura = 0;

  VistaDePagos get _vista => widget.vista;

  @override
  void initState() {
    super.initState();
    _cargar();
    _cargarClientes();
  }

  @override
  void didUpdateWidget(PagosWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.vista == widget.vista && antes.empresaId == widget.empresaId) return;

    // SI ALGUIEN ESTÁ ESCRIBIENDO, MANDA LO QUE ESCRIBE: lo de la dirección va atrasado.
    final texto = _vista.texto ?? '';
    if (!(_espera?.isActive ?? false) && texto != _buscar.text.trim()) _buscar.text = texto;

    _cargar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargarClientes() async {
    final leidos = await _leerClientes();

    if (!mounted) return;

    // SIN LA LISTA sólo se pierde el filtro; al registrar se vuelve a pedir.
    leidos.when(ok: (c) => setState(() => _clientes = c), failure: (_) {});
  }

  /// **Todos, página por página**: a quien no salga no se le podría registrar un pago.
  Future<Result<List<ClientePorElegir>>> _leerClientes() async {
    final clientes = widget.clientes;
    final todos = <String, String>{};
    String? cursor;

    do {
      final Result<(Map<String, String>, String?)> pagina;

      if (clientes != null) {
        final leida = await clientes.listar(widget.empresaId, limite: 200, cursor: cursor);

        pagina = leida.when(
          ok: (p) => Result.ok((
            {for (final c in p.clientes) c.cliente.id: c.cliente.nombreComercial},
            p.cursorSiguiente,
          )),
          failure: Result.failure,
        );
      } else {
        final leida = await widget.cuentas.listar(
          empresaId: widget.empresaId,
          vista: const VistaDeCuentas(),
          cursor: cursor,
        );

        pagina = leida.when(
          ok: (p) => Result.ok((
            {for (final c in p.cuentas) c.clienteId: c.cliente},
            p.siguiente,
          )),
          failure: Result.failure,
        );
      }

      switch (pagina) {
        case Ok(value: (final nuevos, final siguiente)):
          todos.addAll(nuevos);
          cursor = siguiente;
        case Err(:final failure):
          return Result.failure(failure);
      }
    } while (cursor != null);

    return Result.ok(
      [for (final MapEntry(:key, :value) in todos.entries) (id: key, nombre: value)]
        ..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase())),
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

    final (pagina, totales) = await (
      widget.repositorio.listar(empresaId: widget.empresaId, vista: _vista),
      widget.repositorio.totales(empresaId: widget.empresaId, vista: _vista),
    ).wait;

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      pagina.when(
        ok: (p) {
          _pagos = p.pagos;
          _siguiente = p.siguiente;
        },
        failure: (f) {
          _pagos = const [];
          _siguiente = null;
          _fallo = f;
        },
      );
      _totales = totales.when(ok: (t) => t, failure: (_) => null);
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
          _pagos = [..._pagos, ...p.pagos];
          _siguiente = p.siguiente;
        },
        failure: (f) => _falloDeMas = f,
      );
    });
  }

  void _alEscribir(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), () {
      final texto = _buscar.text.trim();

      widget.alCambiarVista(_vista.con(texto: () => texto.isEmpty ? null : texto));
    });
  }

  Future<void> _registrar() async {
    final guardado = await mostrarRegistrarPago(
      context,
      donde: (
        repositorio: widget.repositorio,
        empresaId: widget.empresaId,
        guardia: widget.guardia,
      ),
      elegir: widget.elegir,
      clientes: _leerClientes,
    );

    if (guardado == null || !mounted) return;

    if (guardado.aviso case final a?) {
      RisegFeedback.showError(context, a);
    } else {
      RisegFeedback.showSuccess(context, '${guardado.detalle.pago.folio} quedó registrado.');
    }

    // SE ABRE: pudo recibirse en un mes que no es el que se está viendo.
    widget.alAbrirPago(guardado.detalle.pago.id);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final totales = _totales;

    return Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            if (totales == null)
              _cifras(null)
            else
              for (final t in totales) ...[
                if (totales.length > 1)
                  Text(
                    t.moneda == 'MXN' ? 'En pesos' : 'En ${t.moneda}',
                    style: AppTypography.heading3,
                  ),
                _cifras(t),
              ],
            _filtros(),
            _lista(),
          ],
        ),
      ),
    );
  }

  Widget _cifras(PagosPorMoneda? t) {
    final mes = _vista.mes;

    Widget cifra(String etiqueta, MontoDeCartera? monto, String uno, String varios) =>
        CifraDeDinero(
          etiqueta,
          menores: monto?.menores,
          moneda: t?.moneda,
          nota: switch (monto?.cuantas) {
            null => null,
            1 => '1 $uno',
            final n => '$n $varios',
          },
        );

    return RisegKpiGrid(
      children: [
        cifra(
          mes == null ? 'RECIBIDO' : 'RECIBIDO EN ${mesCompleto(mes).toUpperCase()}',
          t?.recibido,
          'pago',
          'pagos',
        ),
        cifra('APLICADO A CUENTAS', t?.aplicado, 'cuenta', 'cuentas'),
        cifra('FALTA APLICAR', t?.sinAplicar, 'pago', 'pagos'),
      ],
    );
  }

  static String _mesEnPantalla(DiaDeNegocio mes) => '${conMayuscula(mesCompleto(mes))} ${mes.anio}';

  /// El último año y, si es otro, el que se está viendo.
  List<DiaDeNegocio> get _meses {
    final hoy = DiaDeNegocio.hoy();
    final ultimos = [
      for (var i = 0; i < 12; i++)
        if (DateTime.utc(hoy.anio, hoy.mes - i) case final d) DiaDeNegocio(d.year, d.month, 1),
    ];

    return [
      ...ultimos,
      if (_vista.mes case final m? when !ultimos.contains(m)) m,
    ]..sort((a, b) => b.enTexto.compareTo(a.enTexto));
  }

  Widget _filtros() {
    final elegido = _vista.clienteId;
    final conocido = _clientes.any((c) => c.id == elegido);

    final cliente = _clientes.isEmpty && elegido == null
        ? null
        : RisegSelect<String?>(
            key: const Key('pagos-filtro-cliente'),
            label: 'Cliente',
            value: elegido,
            items: [
              const RisegSelectItem(value: null, label: 'Todos los clientes'),
              for (final c in _clientes) RisegSelectItem(value: c.id, label: c.nombre),
              if (elegido != null && !conocido)
                RisegSelectItem(
                  value: elegido,
                  label: _pagos.firstOrNull?.cliente ?? 'El cliente elegido',
                ),
            ],
            onChanged: (v) => widget.alCambiarVista(_vista.con(clienteId: () => v)),
          );
    final mes = RisegSelect<DiaDeNegocio?>(
      key: const Key('pagos-filtro-mes'),
      label: 'Mes en que se recibió',
      value: _vista.mes,
      items: [
        const RisegSelectItem(value: null, label: 'Todos los meses'),
        for (final m in _meses) RisegSelectItem(value: m, label: _mesEnPantalla(m)),
      ],
      onChanged: (v) => widget.alCambiarVista(_vista.con(mes: () => v)),
    );
    final listas = Segmentos(
      children: [
        for (final l in ListaDePagos.values)
          Segmento(
            key: Key('pagos-${l.codigo}'),
            texto: l.nombre,
            marcado: l == _vista.lista,
            alPulsar: () => widget.alCambiarVista(
              _vista.con(
                lista: l,
                // LO QUE FALTA APLICAR SE BUSCA EN TODOS LOS MESES: lo de meses pasados es
                // justo lo que se olvida.
                mes: l == ListaDePagos.faltaAplicar ? () => null : null,
              ),
            ),
          ),
      ],
    );
    final buscador = RisegSearchField(
      key: const Key('pagos-buscar'),
      hint: 'Buscar por folio o referencia',
      controller: _buscar,
      onChanged: _alEscribir,
    );
    final registrar = !widget.puedeRegistrar
        ? null
        : RisegButton(
            key: const Key('pagos-registrar'),
            label: 'Registrar un pago',
            onPressed: _registrar,
          );

    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 1200
          ? Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                if (cliente != null) SizedBox(width: 240, child: cliente),
                SizedBox(width: 200, child: mes),
                listas,
                buscador,
                if (registrar != null) registrar,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: AppSpacing.md,
              children: [
                if (cliente != null) SizedBox(width: 240, child: cliente),
                SizedBox(width: 200, child: mes),
                listas,
                Expanded(child: buscador),
                if (registrar != null) registrar,
              ],
            ),
    );
  }

  Widget _lista() {
    final colors = context.colors;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_fallo case final f?)
            RisegEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudieron cargar los pagos',
              message: MensajesHumanos.deEmpresa(f),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          else
            RisegTableBase<Pago>(
              loading: _cargando,
              rows: _pagos,
              hoverColor: colors.accentSoftBg,
              rowVerticalPadding: AppSpacing.sm,
              onRowTap: (p) => widget.alAbrirPago(p.id),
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
                  key: const Key('pagos-cargar-mas'),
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

  List<RisegColumn<Pago>> _columnas(AppColorScheme colors) {
    Widget dinero(String texto, TextStyle estilo) => Text(
      texto,
      textAlign: TextAlign.right,
      style: estilo.copyWith(fontFeatures: AppTypography.dataFeatures),
    );

    return [
      RisegColumn(
        label: 'PAGO',
        width: 180,
        cellBuilder: (p) => DosRenglones(
          p.folio,
          p.referencia == null ? 'Sin referencia' : 'Ref. ${p.referencia}',
          estilo: AppTypography.bodyStrong,
          colorDeArriba: colors.accentText,
        ),
      ),
      RisegColumn(
        label: 'CLIENTE',
        cellBuilder: (p) => DosRenglones(
          p.cliente,
          p.foliosDeCuentas.isEmpty ? 'Sin cuentas' : enLista(p.foliosDeCuentas),
          estilo: AppTypography.bodyStrong,
        ),
      ),
      RisegColumn(
        label: 'SE RECIBIÓ',
        width: 150,
        cellBuilder: (p) => DosRenglones(fechaDeNegocioCorta(p.recibido), p.forma.nombre),
      ),
      RisegColumn(
        label: 'IMPORTE',
        width: 150,
        alignment: TextAlign.right,
        cellBuilder: (p) => dinero(
          importeEnPantalla(p.importeMenores, p.moneda),
          AppTypography.bodyStrong,
        ),
      ),
      RisegColumn(
        label: 'FALTA APLICAR',
        width: 150,
        alignment: TextAlign.right,
        cellBuilder: (p) => dinero(
          p.sinAplicarMenores == 0 ? '—' : importeEnPantalla(p.sinAplicarMenores, p.moneda),
          AppTypography.body,
        ),
      ),
      RisegColumn(
        label: 'ESTADO',
        width: 150,
        cellBuilder: (p) =>
            Align(alignment: Alignment.centerLeft, child: InsigniaDePago(p.estado)),
      ),
    ];
  }

  Widget _vacio() {
    final filtrado = _vista.clienteId != null || _vista.texto != null;

    if (filtrado || _vista.mes != null) {
      return RisegEmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: switch (_vista.mes) {
          final m? when !filtrado => 'Nada en ${mesCompleto(m)} de ${m.anio}',
          _ => 'Nada con esos filtros',
        },
        message: 'Puedes verlos de todos los meses.',
        primaryAction: RisegButton(
          key: const Key('pagos-quitar-filtros'),
          label: 'Quitar los filtros',
          variant: RisegButtonVariant.secondary,
          onPressed: () =>
              widget.alCambiarVista(VistaDePagos(mes: null, lista: _vista.lista)),
        ),
      );
    }

    final (titulo, mensaje) = switch (_vista.lista) {
      ListaDePagos.activos => (
        'Todavía no hay pagos',
        'Cuando un cliente te pague, regístralo aquí o desde su cuenta por cobrar.',
      ),
      ListaDePagos.faltaAplicar => (
        'Todo está aplicado',
        'Aquí sale el dinero que entró y todavía no cubre ninguna cuenta.',
      ),
      ListaDePagos.cancelados => (
        'No hay pagos cancelados',
        'Los que se cancelen quedan aquí, con su motivo.',
      ),
    };

    return RisegEmptyState(icon: Icons.payments_outlined, title: titulo, message: mensaje);
  }
}

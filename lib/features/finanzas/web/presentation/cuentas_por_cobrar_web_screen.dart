import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../comercial/web/datos/clientes_repositorio_http.dart';
import '../../../comercial/web/modelos/cliente.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../modelos/cuenta_por_cobrar.dart';
import 'cuenta_por_cobrar_web_screen.dart';
import 'piezas_de_documento.dart';

/// **CUENTAS POR COBRAR** (f4-1): quién debe, cuánto y desde cuándo.
///
/// Lo que se está viendo llega en [vista] y sale por [alCambiarVista], como en la agenda: vive
/// en la dirección.
class CuentasPorCobrarWebScreen extends StatefulWidget {
  const CuentasPorCobrarWebScreen({
    required this.repositorio,
    required this.clientes,
    required this.empresaId,
    required this.vista,
    required this.alCambiarVista,
    required this.alAbrirCuenta,
    super.key,
  });

  final CuentasPorCobrarRepositorioHttp repositorio;

  /// Para el filtro. **Nulo si no puede consultar a los clientes**, y entonces no se ofrece.
  final ClientesRepositorioHttp? clientes;

  final String empresaId;
  final VistaDeCuentas vista;
  final ValueChanged<VistaDeCuentas> alCambiarVista;
  final ValueChanged<String> alAbrirCuenta;

  @override
  State<CuentasPorCobrarWebScreen> createState() => _CuentasPorCobrarWebScreenState();
}

class _CuentasPorCobrarWebScreenState extends State<CuentasPorCobrarWebScreen> {
  late final _buscar = TextEditingController(text: widget.vista.texto);
  Timer? _espera;

  List<CuentaPorCobrar> _cuentas = const [];
  String? _siguiente;
  Failure? _fallo;
  Failure? _falloDeMas;
  bool _cargando = true;
  bool _cargandoMas = false;

  /// Nula mientras no se lean, o si no se pudieron leer.
  List<Cartera>? _cartera;
  List<Cliente> _clientes = const [];

  /// Cada lectura lleva su número: la que llega tarde, de lo que ya no se ve, se tira.
  int _lectura = 0;

  VistaDeCuentas get _vista => widget.vista;

  @override
  void initState() {
    super.initState();
    _cargar();
    _cargarClientes();
  }

  @override
  void didUpdateWidget(CuentasPorCobrarWebScreen antes) {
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
    final leidos = await widget.clientes?.listar(widget.empresaId, limite: 200);

    if (!mounted || leidos == null) return;

    // SIN LA LISTA sólo se pierde el filtro.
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

    final (pagina, cartera) = await (
      widget.repositorio.listar(empresaId: widget.empresaId, vista: _vista),
      widget.repositorio.cartera(empresaId: widget.empresaId, clienteId: _vista.clienteId),
    ).wait;

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      pagina.when(
        ok: (p) {
          _cuentas = p.cuentas;
          _siguiente = p.siguiente;
        },
        failure: (f) {
          _cuentas = const [];
          _siguiente = null;
          _fallo = f;
        },
      );
      _cartera = cartera.when(ok: (c) => c, failure: (_) => null);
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
          _cuentas = [..._cuentas, ...p.cuentas];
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

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final cartera = _cartera;

    return Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            if (cartera == null)
              _cifras(null)
            else
              for (final c in cartera) ...[
                if (cartera.length > 1)
                  Text(
                    c.moneda == 'MXN' ? 'En pesos' : 'En ${c.moneda}',
                    style: AppTypography.heading3,
                  ),
                _cifras(c),
                if (c.total.menores > 0) _DesdeCuando(c),
              ],
            _filtros(),
            _lista(),
            Text(
              'Las cuentas nacen solas al registrar la emisión en la Agenda. Aquí no se crean a '
              'mano.',
              style: AppTypography.caption.copyWith(color: context.colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cifras(Cartera? c) {
    final colors = context.colors;

    Widget cifra(String etiqueta, MontoDeCartera? monto, {bool alerta = false}) => RisegCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: AppTypography.label.copyWith(color: colors.textMuted)),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            importeEnPantalla(monto?.menores, c?.moneda),
            style: AppTypography.heading1.copyWith(
              color: alerta && (monto?.menores ?? 0) > 0 ? colors.error : null,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
          Text(
            monto == null ? ' ' : _cuantas(monto.cuantas),
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );

    return RisegKpiGrid(
      children: [
        cifra('POR COBRAR', c?.total),
        cifra('VENCIDO', c?.vencido, alerta: true),
        cifra('VENCE EN 7 DÍAS', c?.enSieteDias),
        cifra('MÁS ADELANTE', c?.despues),
      ],
    );
  }

  Widget _filtros() {
    final elegido = _vista.clienteId;
    final conocido = _clientes.any((c) => c.id == elegido);

    final cliente = widget.clientes == null && elegido == null
        ? null
        : RisegSelect<String?>(
            key: const Key('cuentas-filtro-cliente'),
            label: 'Cliente',
            value: elegido,
            items: [
              const RisegSelectItem(value: null, label: 'Todos los clientes'),
              for (final c in _clientes) RisegSelectItem(value: c.id, label: c.nombreComercial),
              if (elegido != null && !conocido)
                RisegSelectItem(
                  value: elegido,
                  label: _cuentas.firstOrNull?.cliente ?? 'El cliente elegido',
                ),
            ],
            onChanged: (v) => widget.alCambiarVista(_vista.con(clienteId: () => v)),
          );
    final listas = Segmentos(
      children: [
        for (final l in ListaDeCuentas.values)
          Segmento(
            key: Key('cuentas-${l.codigo}'),
            texto: l.nombre,
            marcado: l == _vista.lista,
            alPulsar: () => widget.alCambiarVista(_vista.con(lista: l)),
          ),
      ],
    );
    final buscador = RisegSearchField(
      key: const Key('cuentas-buscar'),
      hint: 'Buscar por folio o cliente',
      controller: _buscar,
      onChanged: _alEscribir,
    );

    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 960
          ? Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                if (cliente != null) SizedBox(width: 260, child: cliente),
                listas,
                buscador,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: AppSpacing.md,
              children: [
                if (cliente != null) SizedBox(width: 260, child: cliente),
                listas,
                Expanded(child: buscador),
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
              title: 'No se pudieron cargar las cuentas',
              message: MensajesHumanos.deEmpresa(f),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          else
            RisegTableBase<CuentaPorCobrar>(
              loading: _cargando,
              rows: _cuentas,
              hoverColor: colors.accentSoftBg,
              rowVerticalPadding: AppSpacing.sm,
              onRowTap: (c) => widget.alAbrirCuenta(c.id),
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
                  key: const Key('cuentas-cargar-mas'),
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

  List<RisegColumn<CuentaPorCobrar>> _columnas(AppColorScheme colors) {
    RisegColumn<CuentaPorCobrar> importe(
      String etiqueta,
      int? Function(CuentaPorCobrar) menores,
      TextStyle estilo,
    ) => RisegColumn(
      label: etiqueta,
      width: 140,
      alignment: TextAlign.right,
      cellBuilder: (c) {
        final cuanto = menores(c);
        return Text(
          cuanto == null ? '—' : importeEnPantalla(cuanto, c.moneda),
          textAlign: TextAlign.right,
          style: estilo.copyWith(fontFeatures: AppTypography.dataFeatures),
        );
      },
    );

    return [
      RisegColumn(
        label: 'FOLIO',
        width: 120,
        cellBuilder: (c) => DosRenglones(
          c.folio,
          c.documento.corto,
          estilo: AppTypography.bodyStrong,
          colorDeArriba: colors.accentText,
        ),
      ),
      RisegColumn(
        label: 'CLIENTE',
        cellBuilder: (c) => DosRenglones(
          c.cliente,
          c.servicios.length == 1 ? c.servicios.single : '${c.servicios.length} servicios',
          estilo: AppTypography.bodyStrong,
        ),
      ),
      importe('IMPORTE', (c) => c.originalMenores, AppTypography.body),
      // CANCELADA, YA NO FALTA NADA: su saldo se conserva, y no se le está cobrando a nadie.
      importe(
        'FALTA POR PAGAR',
        (c) => c.cancelacion == null ? c.saldoMenores : null,
        AppTypography.bodyStrong,
      ),
      RisegColumn(
        label: 'VENCE',
        width: 270,
        cellBuilder: (c) => DosRenglones(
          fechaDeNegocioCorta(c.vence),
          switch (c.cancelacion) {
            final x? => 'Se canceló el ${fechaCorta(x.cuando)}',
            null when c.seCobra => [
              c.cuantoFalta,
              if (c.prometida case final p?) 'prometió el ${fechaDeNegocioCorta(p)}',
            ].join(' · '),
            null => null,
          },
        ),
      ),
      RisegColumn(
        label: 'ESTADO',
        width: 190,
        cellBuilder: (c) =>
            Align(alignment: Alignment.centerLeft, child: InsigniaDeCuenta(c)),
      ),
    ];
  }

  Widget _vacio() {
    if (_vista.conFiltros) {
      return RisegEmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: 'Nada con esos filtros',
        message: 'Quítalos para ver lo demás.',
        primaryAction: RisegButton(
          key: const Key('cuentas-quitar-filtros'),
          label: 'Quitar los filtros',
          variant: RisegButtonVariant.secondary,
          onPressed: () => widget.alCambiarVista(VistaDeCuentas(lista: _vista.lista)),
        ),
      );
    }

    final (titulo, mensaje) = switch (_vista.lista) {
      ListaDeCuentas.porCobrar => (
        'No te deben nada',
        'Al registrar la emisión de una factura o un recibo, aquí aparece lo que falta por '
            'cobrar.',
      ),
      ListaDeCuentas.vencidas => ('No hay nada vencido', 'Todo lo que te deben está a tiempo.'),
      ListaDeCuentas.pagadas => (
        'Todavía no hay cuentas pagadas',
        'Las que se paguen completas quedan aquí.',
      ),
      ListaDeCuentas.canceladas => (
        'No hay cuentas canceladas',
        'Las que se cancelen quedan aquí, con su motivo.',
      ),
    };

    return RisegEmptyState(
      icon: Icons.account_balance_wallet_outlined,
      title: titulo,
      message: mensaje,
    );
  }
}

String _cuantas(int n) => n == 1 ? '1 cuenta' : '$n cuentas';

/// «¿Desde cuándo te deben?»: lo que falta por cobrar, partido por cuánto lleva vencido. La
/// leyenda dice cada importe, así que **el color nunca es lo único**.
class _DesdeCuando extends StatelessWidget {
  const _DesdeCuando(this.cartera);

  final Cartera cartera;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tramos = [
      for (final (i, (nombre, monto)) in cartera.porAntiguedad.indexed)
        (
          nombre: nombre,
          monto: monto,
          color: i == 0 ? colors.accent : context.coloresDeAntiguedad[i - 1],
        ),
    ];

    String importe(MontoDeCartera m) => importeEnPantalla(m.menores, cartera.moneda);

    return RisegTarjeta(
      key: Key('cuentas-antiguedad-${cartera.moneda}'),
      titulo: '¿Desde cuándo te deben?',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(
              height: 14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 2,
                children: [
                  for (final t in tramos)
                    if (t.monto.menores > 0)
                      Expanded(
                        flex: math.max(
                          1,
                          (t.monto.menores / cartera.total.menores * 1000).round(),
                        ),
                        child: Tooltip(
                          message:
                              '${t.nombre}: ${importe(t.monto)} · ${_cuantas(t.monto.cuantas)}',
                          child: ColoredBox(color: t.color),
                        ),
                      ),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final t in tramos)
                if (t.monto.menores > 0)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: AppSpacing.xs,
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: t.color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      Text(t.nombre, style: AppTypography.body),
                      Text(
                        importe(t.monto),
                        style: AppTypography.bodyStrong.copyWith(
                          fontFeatures: AppTypography.dataFeatures,
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    '${t.nombre}: nada',
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

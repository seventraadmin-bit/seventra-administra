import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../activos/web/presentation/piezas_de_activo.dart' show cuantosDe;
import '../../../finanzas/web/presentation/filtros_de_finanzas.dart' show FiltroDeMes;
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/reportes_de_inventario.dart';
import 'piezas_de_inventario.dart';

/// **LOS REPORTES DE COMPRAS E INVENTARIO** (p10-12): lo que hay y cuánto vale, lo que se gasta en cada
/// servicio, las compras por proveedor y las entregas a personas; y cada reporte en PDF con el logotipo de la
/// empresa o en Excel. Lo que se ve vive en la dirección. No guarda nada.
class ReportesInventarioWebScreen extends StatefulWidget {
  const ReportesInventarioWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.vista,
    required this.alCambiarVista,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final VistaDeReporteDeInventario vista;
  final ValueChanged<VistaDeReporteDeInventario> alCambiarVista;
  final AbridorDeArchivo abrir;

  @override
  State<ReportesInventarioWebScreen> createState() => _ReportesInventarioWebScreenState();
}

class _ReportesInventarioWebScreenState extends State<ReportesInventarioWebScreen> {
  ReportesDeInventario? _r;
  Failure? _fallo;

  /// Cada lectura lleva su número: la que llega tarde, de lo que ya no se ve, se tira.
  int _lectura = 0;

  /// Lo que se está bajando: «resumen-pdf», «compras-excel»…
  String? _bajando;

  VistaDeReporteDeInventario get _vista => widget.vista;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ReportesInventarioWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.vista != widget.vista || antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _r = null;
      _fallo = null;
    });

    final leido = await widget.repositorio.reportes(widget.empresaId, _vista);

    if (!mounted || lectura != _lectura) return;

    leido.when(ok: (r) => setState(() => _r = r), failure: (f) => setState(() => _fallo = f));
  }

  Future<void> _bajar(ReporteDeInventario r, {required bool excel}) async {
    setState(() => _bajando = '${r.codigo}-${excel ? 'excel' : 'pdf'}');

    final archivo = await widget.repositorio.bajarReporte(widget.empresaId, _vista, r, excel: excel);

    if (!mounted) return;

    setState(() => _bajando = null);
    archivo.when(
      ok: widget.abrir,
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
    );
  }

  String _dinero(int menores) => importeEnPantalla(menores, _r?.moneda ?? 'MXN');

  String get _delMes => mesCompleto(_vista.mes);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [_barra(), ..._cuerpo()],
      ),
    ),
  );

  /// Lo elegido, sólo si ya está en la lista: mientras se lee, o si ya no existe, dice «Todas».
  static String? _elegido(String? id, List<OpcionDeReporte>? opciones) =>
      opciones?.any((o) => o.id == id) ?? false ? id : null;

  Widget _barra() {
    final r = _r;
    final listo = r != null && _bajando == null;

    Widget boton(String llave, String texto, IconData icono, {required bool excel}) => RisegButton(
      key: Key(llave),
      label: texto,
      icon: icono,
      variant: RisegButtonVariant.ghost,
      loading: _bajando == 'resumen-${excel ? 'excel' : 'pdf'}',
      onPressed: listo ? () => _bajar(ReporteDeInventario.resumen, excel: excel) : null,
    );

    final filtros = [
      SizedBox(
        width: 210,
        child: FiltroDeMes(
          key: const Key('inv-reportes-mes'),
          etiqueta: 'Periodo',
          mes: _vista.mes,
          conTodos: false,
          alElegir: (m) => widget.alCambiarVista(_vista.con(mes: m)),
        ),
      ),
      SizedBox(
        width: 210,
        child: RisegSelect<String?>(
          key: const Key('inv-reportes-bodega'),
          label: 'Bodega',
          value: _elegido(_vista.bodegaId, r?.bodegas),
          items: [
            const RisegSelectItem(value: null, label: 'Todas'),
            for (final b in r?.bodegas ?? const <OpcionDeReporte>[]) RisegSelectItem(value: b.id, label: b.nombre),
          ],
          onChanged: (b) => widget.alCambiarVista(_vista.con(bodegaId: () => b)),
        ),
      ),
      SizedBox(
        width: 210,
        child: RisegSelect<String?>(
          key: const Key('inv-reportes-categoria'),
          label: 'Categoría',
          value: _elegido(_vista.categoriaId, r?.categorias),
          items: [
            const RisegSelectItem(value: null, label: 'Todas'),
            for (final c in r?.categorias ?? const <OpcionDeReporte>[]) RisegSelectItem(value: c.id, label: c.nombre),
          ],
          onChanged: (c) => widget.alCambiarVista(_vista.con(categoriaId: () => c)),
        ),
      ),
    ];
    final bajar = [
      boton('inv-reportes-pdf', 'PDF con tu logotipo', Icons.picture_as_pdf_outlined, excel: false),
      boton('inv-reportes-excel', 'Excel', Icons.download_outlined, excel: true),
    ];

    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 1000
          ? Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [...filtros, ...bajar],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: AppSpacing.md,
              children: [...filtros, const Spacer(), ...bajar],
            ),
    );
  }

  List<Widget> _cuerpo() {
    if (_fallo case final f?) {
      return [
        RisegTarjeta(
          hijo: RisegEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'No se pudieron cargar los reportes',
            message: MensajesHumanos.deEmpresa(f),
            primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
          ),
        ),
      ];
    }

    final r = _r;

    if (r == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    Widget par(Widget a, Widget b) => LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 1000
          ? Column(spacing: AppSpacing.md, children: [a, b])
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [Expanded(child: a), Expanded(child: b)],
              ),
            ),
    );

    return [
      par(_loQueHay(r), _porServicio(r)),
      par(_porProveedor(r), _aPersonas(r)),
      _otros(),
      Text(
        'Lo que hay se cuenta al día de hoy, o al último día del mes si ya pasó. Lo que se gasta en cada servicio '
        'junta lo que se le entregó al servicio y lo que se le entregó a su personal mientras trabajaba ahí.',
        style: AppTypography.caption.copyWith(color: context.colors.textMuted),
      ),
    ];
  }

  Widget _tarjeta(String llave, String titulo, String nota, List<Widget> hijos) => Container(
    key: Key(llave),
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border.all(color: context.colors.borderSubtle),
      borderRadius: AppRadius.lgRadius,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Text(titulo, style: AppTypography.heading3),
        Text(nota, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
        const SizedBox(height: AppSpacing.sm),
        ...hijos,
      ],
    ),
  );

  Widget _seccion(String texto) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Text(
      texto.toUpperCase(),
      style: AppTypography.caption.copyWith(color: context.colors.accentText, letterSpacing: 1.2),
    ),
  );

  Widget _vacio(String texto) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Text(texto, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
  );

  /// Una barra por renglón, todas contra el más grande de su grupo.
  List<Widget> _barras(String llave, List<MontoDeReporte> montos, {String Function(MontoDeReporte)? nota}) {
    final colors = context.colors;
    final mayor = montos.fold<int>(0, (m, x) => x.menores > m ? x.menores : m);

    return [
      for (final (i, m) in montos.indexed)
        Padding(
          key: Key('$llave-$i'),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            spacing: AppSpacing.md,
            children: [
              SizedBox(
                width: 190,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.nombre, style: AppTypography.body),
                    if (nota?.call(m) case final n? when n.isNotEmpty)
                      Text(n, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  height: 14,
                  alignment: Alignment.centerLeft,
                  child: mayor <= 0 || m.menores <= 0
                      ? null
                      : FractionallySizedBox(
                          widthFactor: (m.menores / mayor).clamp(0.02, 1.0),
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.accent.withValues(alpha: 0.45),
                              borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                            ),
                          ),
                        ),
                ),
              ),
              SizedBox(
                width: 130,
                child: Text(
                  _dinero(m.menores),
                  textAlign: TextAlign.end,
                  style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _loQueHay(ReportesDeInventario r) => _tarjeta(
    'inv-reportes-hay',
    'Lo que hay y cuánto vale',
    'al ${diaDeInventario(r.alDia)} · lo nuevo a costo promedio, lo usado a lo que vale usado',
    r.porBodega.isEmpty
        ? [_vacio('No hay nada en existencia.')]
        : [
            _seccion('Por bodega'),
            ..._barras('inv-reportes-bodega', r.porBodega),
            _seccion('Por categoría'),
            ..._barras('inv-reportes-cat', r.porCategoria),
          ],
  );

  Widget _porServicio(ReportesDeInventario r) => _tarjeta(
    'inv-reportes-servicios',
    'Lo que se gasta en cada servicio',
    'entregas a servicios y a su personal',
    [
      _seccion(_delMes),
      if (r.porServicio.isEmpty)
        _vacio('En $_delMes no se entregó nada a ningún servicio ni a su personal.')
      else
        ..._barras('inv-reportes-servicio', r.porServicio),
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Text(
          'Sirve para saber si lo que cobras a cada cliente cubre lo que consume: limpieza, uniformes de su '
          'personal, papel.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ),
    ],
  );

  Widget _porProveedor(ReportesDeInventario r) => _tarjeta(
    'inv-reportes-proveedores',
    'Compras por proveedor',
    '$_delMes · ${cuantosDe(r.compras, 'compra', 'compras')}',
    r.porProveedor.isEmpty
        ? [_vacio('En $_delMes no se registró ninguna compra.')]
        : _barras(
            'inv-reportes-proveedor',
            r.porProveedor,
            nota: (m) => switch (m.cuantas) {
              null || 0 => '',
              final n => cuantosDe(n, 'compra', 'compras'),
            },
          ),
  );

  Widget _aPersonas(ReportesDeInventario r) {
    final colors = context.colors;
    final numeros = AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures);

    TableRow renglon(List<Widget> celdas, {bool linea = true}) => TableRow(
      decoration: linea ? BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))) : null,
      children: [
        for (final c in celdas) Padding(padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.xs), child: c),
      ],
    );
    Text encabezado(String t, {bool derecha = false}) => Text(
      t,
      textAlign: derecha ? TextAlign.end : TextAlign.start,
      style: AppTypography.caption.copyWith(color: colors.textMuted, letterSpacing: 1.1),
    );

    return _tarjeta(
      'inv-reportes-personas',
      'Entregas a personas',
      _delMes,
      r.personas.isEmpty
          ? [_vacio('En $_delMes no se le entregó nada a nadie.')]
          : [
              Table(
                columnWidths: const {
                  0: FlexColumnWidth(3),
                  1: FlexColumnWidth(3),
                  2: FlexColumnWidth(2),
                  3: FlexColumnWidth(2),
                },
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  renglon([
                    encabezado('PERSONA'),
                    encabezado('LO QUE SE LLEVÓ'),
                    encabezado('VALOR', derecha: true),
                    encabezado('SE COBRA', derecha: true),
                  ], linea: false),
                  for (final (i, p) in r.personas.indexed)
                    renglon([
                      Column(
                        key: Key('inv-reportes-persona-$i'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.nombre, style: AppTypography.bodyStrong),
                          if (p.detalle.isNotEmpty)
                            Text(p.detalle, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                        ],
                      ),
                      Text(p.queSeLlevo, style: AppTypography.body),
                      Text(_dinero(p.menores), textAlign: TextAlign.end, style: numeros),
                      Text(p.cobraMenores == 0 ? 'No' : _dinero(p.cobraMenores), textAlign: TextAlign.end, style: numeros),
                    ]),
                  if (r.personasMas > 0)
                    renglon([
                      Text(
                        r.personasMas == 1 ? '1 persona más' : '${r.personasMas} personas más',
                        key: const Key('inv-reportes-personas-mas'),
                        style: AppTypography.bodyStrong,
                      ),
                      const SizedBox.shrink(),
                      Text(_dinero(r.personasMasMenores), textAlign: TextAlign.end, style: numeros),
                      const SizedBox.shrink(),
                    ]),
                ],
              ),
            ],
    );
  }

  /// Los demás reportes, cada uno en PDF o en Excel, con los mismos filtros.
  Widget _otros() {
    final colors = context.colors;
    final listo = _r != null && _bajando == null;

    return _tarjeta(
      'inv-reportes-otros',
      'Más reportes',
      'con el periodo, la bodega y la categoría de arriba; el PDF lleva el logotipo de tu empresa',
      [
        for (final r in ReporteDeInventario.values.skip(1))
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.nombre, style: AppTypography.bodyStrong),
                      Text(r.queTrae, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    ],
                  ),
                ),
                for (final excel in [false, true])
                  RisegButton(
                    key: Key('inv-reportes-${r.codigo}-${excel ? 'excel' : 'pdf'}'),
                    label: excel ? 'Excel' : 'PDF',
                    size: RisegButtonSize.compact,
                    variant: RisegButtonVariant.ghost,
                    loading: _bajando == '${r.codigo}-${excel ? 'excel' : 'pdf'}',
                    onPressed: listo ? () => _bajar(r, excel: excel) : null,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

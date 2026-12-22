/// **REPORTES 13C**: Personal y nómina (g13-7), Operación (g13-8) y Patrimonio y bajas (g13-9).
/// Los tres van por periodo, como el General, y se bajan en PDF (con el logo de la empresa) y en
/// Excel. El periodo y el filtro viven en la dirección.
library;

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/reportes_repositorio_http.dart';
import '../modelos/reportes_13c.dart';
import '../modelos/reportes_del_periodo.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_planeacion.dart';
import 'piezas_de_reportes.dart';

String _personas(int n) => cuantos(n, 'persona', 'personas');

String _piezas(int n) => cuantos(n, 'pieza', 'piezas');

// --- LA BASE COMÚN ------------------------------------------------------------

/// Carga un reporte, lo vuelve a pedir cuando cambia lo pedido y baja sus archivos.
class _PantallaDeReporte<T> extends StatefulWidget {
  const _PantallaDeReporte({
    required this.pedido,
    required this.cargar,
    required this.bajar,
    required this.periodo,
    required this.alCambiarPeriodo,
    required this.etiqueta,
    required this.prefijo,
    required this.cuerpo,
    required this.abrir,
    this.filtro,
    super.key,
  });

  /// Lo que se pidió; si cambia, se vuelve a cargar.
  final Object pedido;
  final Future<Result<T>> Function() cargar;
  final Future<Result<ArchivoParaAbrir>> Function(T reporte, bool pdf) bajar;
  final PeriodoPedido periodo;
  final ValueChanged<PeriodoPedido> alCambiarPeriodo;
  final String Function(T) etiqueta;
  final String prefijo;
  final List<Widget> Function(BuildContext context, T reporte) cuerpo;
  final AbridorDeArchivo abrir;

  /// El filtro de al lado del periodo (área o servicio), si lo hay.
  final Widget Function(T? reporte)? filtro;

  @override
  State<_PantallaDeReporte<T>> createState() => _PantallaDeReporteState<T>();
}

class _PantallaDeReporteState<T> extends State<_PantallaDeReporte<T>> {
  T? _reporte;
  Failure? _fallo;
  bool? _bajando;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(_PantallaDeReporte<T> antes) {
    super.didUpdateWidget(antes);

    if (antes.pedido != widget.pedido) _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _reporte = null;
      _fallo = null;
    });

    final leido = await widget.cargar();

    if (!mounted || lectura != _lectura) return;

    leido.when(
      ok: (r) => setState(() => _reporte = r),
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _bajar(bool pdf) async {
    final r = _reporte;
    if (r == null) return;

    setState(() => _bajando = pdf);
    final archivo = await widget.bajar(r, pdf);
    if (!mounted) return;

    setState(() => _bajando = null);
    archivo.when(
      ok: widget.abrir,
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _reporte;

    return Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    BarraDePeriodo(
                      pedido: widget.periodo,
                      etiqueta: r == null ? null : widget.etiqueta(r),
                      alElegir: widget.alCambiarPeriodo,
                    ),
                    if (widget.filtro case final f?) f(r),
                  ],
                ),
                BotonesDeDescarga(prefijo: widget.prefijo, bajando: _bajando, alBajar: r == null ? null : _bajar),
              ],
            ),
            if (_fallo case final f?)
              RisegTarjeta(
                hijo: RisegEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'No se pudo cargar el reporte',
                  message: MensajesHumanos.deEmpresa(f),
                  primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
                ),
              )
            else if (r == null)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              ...widget.cuerpo(context, r),
          ],
        ),
      ),
    );
  }
}

/// «Todas las áreas» o una; «Todos los servicios» o uno.
class _Filtro extends StatelessWidget {
  const _Filtro({
    required this.llave,
    required this.todos,
    required this.opciones,
    required this.elegido,
    required this.nombreDelElegido,
    required this.alElegir,
  });

  final String llave;
  final String todos;
  final List<OpcionDeFiltro> opciones;
  final String? elegido;

  /// Por si el elegido ya no viene en la lista: que no se pierda de vista.
  final String? nombreDelElegido;
  final ValueChanged<String?> alElegir;

  @override
  Widget build(BuildContext context) {
    final lista = [
      ...opciones,
      if (elegido case final e? when opciones.every((o) => o.id != e)) OpcionDeFiltro(e, nombreDelElegido ?? '…'),
    ];

    return SizedBox(
      key: Key(llave),
      width: 250,
      child: DropdownButtonFormField<String?>(
        // Cambia de llave con lo elegido: así se pone al día cuando cambia la dirección.
        key: ValueKey(elegido),
        value: elegido,
        isExpanded: true,
        decoration: const InputDecoration(isDense: true),
        items: [
          DropdownMenuItem(value: null, child: Text(todos)),
          for (final o in lista)
            DropdownMenuItem(value: o.id, child: Text(o.nombre, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: alElegir,
      ),
    );
  }
}

/// Una tabla de renglones; cada celda puede ser un texto o algo más (una etiqueta de estado).
class _Tabla extends StatelessWidget {
  const _Tabla({required this.columnas, required this.filas, this.vacio});

  /// El nombre, cuánto pesa y si va a la derecha.
  final List<(String, int, bool)> columnas;
  final List<(Key, List<Object>)> filas;
  final String? vacio;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (filas.isEmpty && vacio != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Text(vacio!, style: AppTypography.body.copyWith(color: colors.textMuted)),
      );
    }

    final cabeza = AppTypography.caption.copyWith(color: colors.textMuted, fontWeight: FontWeight.w700, letterSpacing: 0.6);

    Widget fila(List<Object> celdas, {TextStyle? estilo, Key? key}) => Container(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          for (final (i, (_, peso, derecha)) in columnas.indexed)
            Expanded(
              flex: peso,
              child: Align(
                alignment: derecha ? Alignment.centerRight : Alignment.centerLeft,
                child: switch (i < celdas.length ? celdas[i] : '') {
                  final Widget w => w,
                  final texto => Text(
                    '$texto',
                    textAlign: derecha ? TextAlign.right : TextAlign.left,
                    style: (estilo ?? AppTypography.body).copyWith(
                      fontFeatures: derecha ? AppTypography.dataFeatures : null,
                    ),
                  ),
                },
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        fila([for (final c in columnas) c.$1.toUpperCase()], estilo: cabeza),
        for (final (key, celdas) in filas) fila(celdas, key: key),
      ],
    );
  }
}

/// Dos tarjetas lado a lado si caben; si no, una bajo la otra.
Widget _lado(List<Widget> tarjetas) => LayoutBuilder(
  builder: (context, caja) => caja.maxWidth < 1100
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.lg, children: tarjetas)
      : IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.lg,
            children: [for (final t in tarjetas) Expanded(child: t)],
          ),
        ),
);

Widget _nota(BuildContext context, String texto) =>
    Text(texto, style: AppTypography.caption.copyWith(color: context.colors.textMuted));

/// El periodo para el nombre del archivo: «2026-12-01 a 2026-12-22».
String _fechasDe(PeriodoDelReporte p) => '${p.desde.enTexto} a ${p.hasta.enTexto}';

// --- PERSONAL Y NÓMINA (g13-7) -----------------------------------------------

class ReportePersonalWebScreen extends StatelessWidget {
  const ReportePersonalWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.pedido,
    required this.alCambiar,
    this.alAbrirPersona,
    this.alAbrirNomina,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ReportesRepositorioHttp repositorio;
  final String empresaId;
  final PedidoDeReporte pedido;
  final ValueChanged<PedidoDeReporte> alCambiar;
  final ValueChanged<String>? alAbrirPersona;
  final ValueChanged<String>? alAbrirNomina;
  final AbridorDeArchivo abrir;

  @override
  Widget build(BuildContext context) => _PantallaDeReporte<ReporteDePersonal>(
    pedido: pedido,
    prefijo: 'personal',
    periodo: pedido.periodo,
    abrir: abrir,
    alCambiarPeriodo: (p) => alCambiar(pedido.con(periodo: p)),
    etiqueta: (r) => r.periodo.etiqueta,
    cargar: () => repositorio.personal(empresaId: empresaId, pedido: pedido),
    bajar: (r, pdf) => repositorio.archivoDe13C(
      empresaId: empresaId,
      cual: 'staff',
      pedido: pedido,
      campoDelFiltro: 'areaId',
      pdf: pdf,
      nombre: 'Personal y nómina ${_fechasDe(r.periodo)}',
    ),
    filtro: (r) => _Filtro(
      llave: 'personal-filtro-area',
      todos: 'Todas las áreas',
      opciones: r?.areas ?? const [],
      elegido: pedido.filtro,
      nombreDelElegido: r?.area,
      alElegir: (a) => alCambiar(pedido.con(filtro: () => a)),
    ),
    cuerpo: _cuerpo,
  );

  List<Widget> _cuerpo(BuildContext context, ReporteDePersonal r) {
    final colors = context.colors;
    final nominas = r.nominas;

    (String, RisegStatusTone) estado(String e) => switch (e) {
      'pagada' => ('Pagada', RisegStatusTone.success),
      'cerrada' => ('Cerrada · por pagar', RisegStatusTone.warning),
      _ => ('Borrador', RisegStatusTone.info),
    };

    (String, RisegStatusTone) movimiento(MovimientoDePersonal m) => switch (m.tipo) {
      'alta' => ('Alta', RisegStatusTone.success),
      'reingreso' => ('Reingreso', RisegStatusTone.info),
      'baja' => (m.detalle.isEmpty ? 'Baja' : 'Baja · ${m.detalle.toLowerCase()}', RisegStatusTone.error),
      _ => ('Cambio de servicio', RisegStatusTone.warning),
    };

    final meses = r.diasPromedio == null ? null : r.diasPromedio! / 30.4;

    return [
      enColumnas([
        CifraDeReporte(
          key: const Key('personal-activos'),
          icono: Icons.groups_outlined,
          tono: colors.info,
          titulo: 'Personal activo',
          valor: '${r.activos}',
          nota: '${r.enServicios} en servicios · ${r.enOficina} en la oficina',
        ),
        CifraDeReporte(
          key: const Key('personal-altas'),
          icono: Icons.person_add_alt_outlined,
          tono: colorDeLoQueEntra,
          titulo: 'Altas',
          valor: '${r.altas}',
          nota: r.reingresos == 0 ? 'ningún reingreso' : 'y ${cuantos(r.reingresos, 'reingreso', 'reingresos')}',
        ),
        CifraDeReporte(
          key: const Key('personal-bajas'),
          icono: Icons.person_remove_outlined,
          tono: colors.error,
          titulo: 'Bajas',
          valor: '${r.bajas}',
          nota: 'rotación ${parteEnPantalla(r.rotacion)}',
        ),
        if (nominas != null)
          CifraDeReporte(
            key: const Key('personal-nomina'),
            icono: Icons.receipt_long_outlined,
            tono: colors.accent,
            titulo: 'Nómina pagada',
            valor: importeEnPantalla(nominas.pagadoMenores),
            nota: nominas.pendienteMenores == 0
                ? 'nada por pagar'
                : 'falta pagar ${importeEnPantalla(nominas.pendienteMenores)}',
          ),
      ]),
      _lado([
        TarjetaConTitulo(
          key: const Key('personal-por-que'),
          titulo: 'Por qué se fueron',
          subtitulo: r.bajas == 0 ? 'Nadie se fue en este periodo' : 'Las ${_personas(r.bajas)} que se fueron',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              BarrasDeParte(
                partes: [for (final m in r.porMotivo) if (m.cuantos > 0) MontoConParte(m.nombre, m.cuantos, null)],
                vacio: 'No hubo bajas.',
                color: colors.error,
                enTexto: _personas,
              ),
              if (r.bajas > 0) ...[
                const Divider(),
                _renglon('Duraron en promedio', 'de su alta a su baja', switch (meses) {
                  null => '—',
                  final m when m < 1 => cuantos(r.diasPromedio!.round(), 'día', 'días'),
                  final m => cuantos(m.round(), 'mes', 'meses'),
                }),
                _renglon('Se pueden recontratar', 'según el motivo de su baja', '${r.recontratables} de ${r.bajas}'),
              ],
            ],
          ),
        ),
        if (nominas != null)
          TarjetaConTitulo(
            key: const Key('personal-nominas'),
            titulo: 'Las nóminas del periodo',
            subtitulo: 'Por su fecha de pago; son de toda la empresa',
            child: _Tabla(
              vacio: 'No hay nóminas con fecha de pago en este periodo.',
              columnas: const [('Nómina', 5, false), ('Personas', 2, true), ('Total', 3, true), ('Pagado', 3, true), ('Cómo va', 4, false)],
              filas: [
                for (final n in nominas.nominas)
                  (
                    Key('personal-nomina-${n.folio}'),
                    [
                      Tooltip(
                        message: 'Abrir ${n.folio}',
                        child: InkWell(
                          onTap: alAbrirNomina == null ? null : () => alAbrirNomina!(n.id),
                          child: Text('${n.folio} · ${n.etiqueta}', overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      '${n.personas}',
                      importeEnPantalla(n.totalMenores),
                      n.estado == 'borrador' ? '—' : importeEnPantalla(n.pagadoMenores),
                      RisegStatusBadge(label: estado(n.estado).$1, tone: estado(n.estado).$2),
                    ],
                  ),
              ],
            ),
          ),
      ]),
      TarjetaConTitulo(
        key: const Key('personal-movimientos'),
        titulo: 'Movimientos del periodo',
        subtitulo: 'Altas, bajas, reingresos y cambios de servicio',
        child: _Tabla(
          vacio: 'No hubo movimientos en este periodo.',
          columnas: const [('Fecha', 2, false), ('Persona', 4, false), ('Movimiento', 4, false), ('Dónde', 6, false)],
          filas: [
            for (final (i, m) in r.movimientos.indexed)
              (
                Key('personal-movimiento-$i'),
                [
                  fechaDeNegocioCorta(m.dia),
                  InkWell(
                    onTap: alAbrirPersona == null ? null : () => alAbrirPersona!(m.empleadoId),
                    child: Text(m.nombre, style: AppTypography.bodyStrong, overflow: TextOverflow.ellipsis),
                  ),
                  RisegStatusBadge(label: movimiento(m).$1, tone: movimiento(m).$2),
                  m.donde.isEmpty ? '—' : m.donde,
                ],
              ),
          ],
        ),
      ),
      _nota(
        context,
        [
          'La rotación son las bajas entre el personal del periodo.',
          if (r.area case final a?) 'Sólo el personal de $a; las nóminas son de toda la empresa.',
          if (r.movimientosRecortados) 'Hay más movimientos: el Excel los trae todos.',
        ].join(' '),
      ),
    ];
  }

  static Widget _renglon(String titulo, String nota, String valor) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(titulo, style: AppTypography.bodyStrong), Text(nota, style: AppTypography.caption)],
          ),
        ),
        Text(valor, style: AppTypography.bodyStrong),
      ],
    ),
  );
}

// --- OPERACIÓN (g13-8) --------------------------------------------------------

class ReporteOperacionWebScreen extends StatelessWidget {
  const ReporteOperacionWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.periodo,
    required this.alCambiarPeriodo,
    this.alAbrirEvento,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ReportesRepositorioHttp repositorio;
  final String empresaId;
  final PeriodoPedido periodo;
  final ValueChanged<PeriodoPedido> alCambiarPeriodo;
  final ValueChanged<String>? alAbrirEvento;
  final AbridorDeArchivo abrir;

  static const _cafe = Color(0xFF8A4B08);
  static const _verdeAzul = Color(0xFF0E6E70);

  @override
  Widget build(BuildContext context) => _PantallaDeReporte<ReporteDeOperacion>(
    pedido: periodo,
    prefijo: 'operacion',
    periodo: periodo,
    abrir: abrir,
    alCambiarPeriodo: alCambiarPeriodo,
    etiqueta: (r) => r.periodo.etiqueta,
    cargar: () => repositorio.operacion(empresaId: empresaId, periodo: periodo),
    bajar: (r, pdf) => repositorio.archivoDe13C(
      empresaId: empresaId,
      cual: 'operations',
      pedido: PedidoDeReporte(periodo: periodo),
      campoDelFiltro: 'x',
      pdf: pdf,
      nombre: 'Operación ${_fechasDe(r.periodo)}',
    ),
    cuerpo: _cuerpo,
  );

  List<Widget> _cuerpo(BuildContext context, ReporteDeOperacion r) {
    final colors = context.colors;
    final (compras, bodega, activos, eventos) = (r.compras, r.bodega, r.activos, r.eventos);

    return [
      enColumnas([
        if (compras != null)
          CifraDeReporte(
            key: const Key('operacion-compras'),
            icono: Icons.shopping_cart_outlined,
            tono: _cafe,
            titulo: 'Compras',
            valor: importeEnPantalla(compras.totalMenores),
            nota: '${cuantos(compras.cuantas, 'compra', 'compras')} · '
                '${importeEnPantalla(compras.aLaBodegaMenores)} a la bodega',
          ),
        if (bodega != null)
          CifraDeReporte(
            key: const Key('operacion-bodega'),
            icono: Icons.inventory_2_outlined,
            tono: _verdeAzul,
            titulo: 'Bodega hoy',
            valor: importeEnPantalla(bodega.valorMenores),
            nota: '${_piezas(bodega.piezas)} · '
                '${bodega.bajoElMinimo == 0 ? 'nada bajo el mínimo' : cuantos(bodega.bajoElMinimo, 'artículo bajo el mínimo', 'artículos bajo el mínimo')}',
          ),
        if (activos != null)
          CifraDeReporte(
            key: const Key('operacion-activos'),
            icono: Icons.directions_car_outlined,
            tono: colors.textMuted,
            titulo: 'Activos',
            valor: importeEnPantalla(activos.gastadoMenores),
            nota: 'gastado en ellos · ${activos.porVencer == 0 ? 'nada por vencer' : '${activos.porVencer} por vencer'}',
          ),
        if (eventos != null)
          CifraDeReporte(
            key: const Key('operacion-eventos'),
            icono: Icons.celebration_outlined,
            tono: colors.info,
            titulo: 'Eventos',
            valor: importeEnPantalla(eventos.vendidoMenores),
            nota: 'dejaron ${importeEnPantalla(eventos.dejoMenores)} · ${parteEnPantalla(eventos.dejoParte)}',
          ),
      ]),
      if (compras != null || bodega != null)
        _lado([
          if (compras != null)
            TarjetaConTitulo(
              key: const Key('operacion-por-proveedor'),
              titulo: 'Compras por proveedor',
              child: BarrasDeParte(partes: compras.porProveedor, vacio: 'No hubo compras en este periodo.', color: _cafe),
            ),
          if (bodega != null)
            TarjetaConTitulo(
              key: const Key('operacion-salio'),
              titulo: 'Lo que salió de la bodega',
              subtitulo: 'Entregas a personas, servicios y eventos',
              child: BarrasDeParte(
                // LO QUE ESTÁ EN CERO NO SE PINTA: «A servicios · $0.00» no dice nada.
                partes: [for (final p in bodega.salio) if (p.menores > 0) p],
                vacio: 'No salió nada de la bodega en este periodo.',
                color: _verdeAzul,
                colorDe: (p) => p.nombre.startsWith('Bajas') ? colors.error : null,
              ),
            ),
        ]),
      if (activos != null && activos.porTipo.isNotEmpty)
        TarjetaConTitulo(
          key: const Key('operacion-gastos-activos'),
          titulo: 'En qué se gastó en los activos',
          child: BarrasDeParte(partes: activos.porTipo, vacio: '', color: colors.textMuted),
        ),
      if (eventos != null)
        TarjetaConTitulo(
          key: const Key('operacion-eventos-tabla'),
          titulo: 'Eventos del periodo',
          subtitulo: 'Lo que se vendió, lo que costó y lo que dejó cada uno · sin IVA',
          child: _Tabla(
            vacio: 'No hubo eventos en este periodo.',
            columnas: const [('Evento', 6, false), ('Se vendió', 3, true), ('Costó', 3, true), ('Dejó', 3, true), ('Por cobrar', 3, true)],
            filas: [
              for (final e in eventos.eventos)
                (
                  Key('operacion-evento-${e.folio}'),
                  [
                    InkWell(
                      onTap: alAbrirEvento == null ? null : () => alAbrirEvento!(e.id),
                      child: Text('${e.folio} · ${e.nombre}', overflow: TextOverflow.ellipsis),
                    ),
                    importeEnPantalla(e.vendidoMenores),
                    importeEnPantalla(e.costoMenores),
                    Text(importeEnPantalla(e.dejoMenores), style: AppTypography.bodyStrong),
                    e.porCobrarMenores == 0 ? '—' : importeEnPantalla(e.porCobrarMenores),
                  ],
                ),
            ],
          ),
        ),
      _nota(
        context,
        'La bodega es lo que hay hoy; lo demás es del periodo. Cada parte se ve sólo con el permiso de su módulo.',
      ),
    ];
  }
}

// --- PATRIMONIO Y BAJAS (g13-9) ------------------------------------------------

class ReportePatrimonioWebScreen extends StatelessWidget {
  const ReportePatrimonioWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.pedido,
    required this.alCambiar,
    this.alAbrirPersona,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ReportesRepositorioHttp repositorio;
  final String empresaId;
  final PedidoDeReporte pedido;
  final ValueChanged<PedidoDeReporte> alCambiar;
  final ValueChanged<String>? alAbrirPersona;
  final AbridorDeArchivo abrir;

  @override
  Widget build(BuildContext context) => _PantallaDeReporte<ReporteDePatrimonio>(
    pedido: pedido,
    prefijo: 'patrimonio',
    periodo: pedido.periodo,
    abrir: abrir,
    alCambiarPeriodo: (p) => alCambiar(pedido.con(periodo: p)),
    etiqueta: (r) => r.periodo.etiqueta,
    cargar: () => repositorio.patrimonio(empresaId: empresaId, pedido: pedido),
    bajar: (r, pdf) => repositorio.archivoDe13C(
      empresaId: empresaId,
      cual: 'separations',
      pedido: pedido,
      campoDelFiltro: 'serviceId',
      pdf: pdf,
      nombre: 'Patrimonio y bajas ${_fechasDe(r.periodo)}',
    ),
    filtro: (r) => _Filtro(
      llave: 'patrimonio-filtro-servicio',
      todos: 'Todos los servicios',
      opciones: r?.servicios ?? const [],
      elegido: pedido.filtro,
      nombreDelElegido: r?.servicio,
      alElegir: (s) => alCambiar(pedido.con(filtro: () => s)),
    ),
    cuerpo: _cuerpo,
  );

  List<Widget> _cuerpo(BuildContext context, ReporteDePatrimonio r) {
    final colors = context.colors;

    (String, RisegStatusTone) estado(BajaConBienes b) => switch (b.estado) {
      'resuelta' => ('Resuelta', RisegStatusTone.success),
      'resuelta_descuento' => ('Resuelta con descuento', RisegStatusTone.success),
      _ => (b.falta.isEmpty ? 'Falta resolver' : b.falta, RisegStatusTone.warning),
    };

    return [
      enColumnas([
        CifraDeReporte(
          key: const Key('patrimonio-con-bienes'),
          icono: Icons.assignment_return_outlined,
          tono: colors.info,
          titulo: 'Bajas con bienes',
          valor: '${r.conBienes}',
          nota: r.bajas == 1 ? 'de la única baja del periodo' : 'de las ${r.bajas} bajas del periodo',
        ),
        CifraDeReporte(
          key: const Key('patrimonio-recuperado'),
          icono: Icons.check_circle_outline,
          tono: colorDeLoQueEntra,
          titulo: 'Se recuperó',
          valor: parteEnPantalla(r.recuperado),
          nota: '${r.regresaron} de ${_piezas(r.piezas)} · ${importeEnPantalla(r.recuperadoMenores)}',
        ),
        CifraDeReporte(
          key: const Key('patrimonio-falta'),
          icono: Icons.warning_amber_rounded,
          tono: colors.warning,
          titulo: 'Falta resolver',
          valor: cuantos(r.pendientes, 'baja', 'bajas'),
          nota: r.pendientes == 0 ? 'todo resuelto' : importeEnPantalla(r.pendienteMenores),
        ),
        CifraDeReporte(
          key: const Key('patrimonio-descontado'),
          icono: Icons.payments_outlined,
          tono: colors.error,
          titulo: 'Se descontó',
          valor: importeEnPantalla(r.descontadoMenores),
          nota: 'en su última nómina',
        ),
      ]),
      TarjetaConTitulo(
        key: const Key('patrimonio-personas'),
        titulo: 'Qué pasó con lo de cada baja',
        subtitulo: 'Lo entregado por pieza y por cantidad',
        child: _Tabla(
          vacio: 'Nadie que se fue en este periodo tenía algo a su cargo.',
          columnas: const [
            ('Persona', 4, false),
            ('Se fue', 4, false),
            ('Tenía', 3, true),
            ('Regresó', 2, true),
            ('Se descontó', 3, true),
            ('Cómo va', 4, false),
          ],
          filas: [
            for (final b in r.personas)
              (
                Key('patrimonio-persona-${b.empleadoId}'),
                [
                  InkWell(
                    onTap: alAbrirPersona == null ? null : () => alAbrirPersona!(b.empleadoId),
                    child: Text(b.nombre, style: AppTypography.bodyStrong, overflow: TextOverflow.ellipsis),
                  ),
                  [fechaDeNegocioCorta(b.seFue), if (b.servicio case final s?) s].join(' · '),
                  [if (b.piezas > 0) _piezas(b.piezas), if (b.nombresDeActivos.isNotEmpty) b.nombresDeActivos].join(' · '),
                  [
                    if (b.piezas > 0 || b.regresaronBienes == 0) '${b.regresaron}',
                    if (b.regresaronBienes > 0) cuantos(b.regresaronBienes, 'bien', 'bienes'),
                  ].join(' · '),
                  b.descontadoMenores == 0 && b.estado == 'pendiente' ? '—' : importeEnPantalla(b.descontadoMenores),
                  RisegStatusBadge(label: estado(b).$1, tone: estado(b).$2),
                ],
              ),
          ],
        ),
      ),
      _lado([
        TarjetaConTitulo(
          key: const Key('patrimonio-como-regreso'),
          titulo: 'Cómo regresó lo que regresó',
          child: BarrasDeParte(
            partes: [for (final c in r.comoRegreso) if (c.cuantos > 0) MontoConParte(c.nombre, c.cuantos, null)],
            vacio: 'No regresó nada en este periodo.',
            color: colorDeLoQueEntra,
            enTexto: _piezas,
            colorDe: (p) => p.nombre.startsWith('Dañ') ? colors.error : null,
          ),
        ),
        TarjetaConTitulo(
          key: const Key('patrimonio-por-servicio'),
          titulo: 'Por servicio',
          subtitulo: 'Dónde se pierde más',
          child: BarrasDeParte(
            partes: r.porServicio,
            vacio: 'No se perdió nada en este periodo.',
            color: const Color(0xFF8A4B08),
          ),
        ),
      ]),
      _nota(context, 'Cuenta a quienes se dieron de baja en el periodo, con lo que tenían a su cargo al irse.'),
    ];
  }
}

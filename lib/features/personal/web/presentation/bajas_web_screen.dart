import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/plantilla.dart';
import 'piezas_de_personal.dart';

/// El periodo de las bajas.
enum PeriodoDeBajas {
  esteMes('Este mes'),
  tresMeses('Últimos 3 meses'),
  esteAnio('Este año'),
  elegido('Elegir fechas');

  const PeriodoDeBajas(this.nombre);

  final String nombre;
}

enum OrdenDeBajas {
  reciente('La más reciente'),
  antigua('La más antigua'),
  menos('Duró menos'),
  mas('Duró más');

  const OrdenDeBajas(this.nombre);

  final String nombre;
}

/// **BAJAS** (Personal 6): quién se fue, cuándo, por qué y cuánto duró. La rotación, la
/// permanencia y la rotación temprana del periodo.
///
/// Cada baja es un periodo cerrado con lo que la persona hacía **al salir**.
class BajasWebScreen extends StatefulWidget {
  const BajasWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.alAbrir,
    super.key,
  });

  final PersonalRepositorioHttp repositorio;
  final String empresaId;
  final ValueChanged<String> alAbrir;

  @override
  State<BajasWebScreen> createState() => _BajasState();
}

class _BajasState extends State<BajasWebScreen> {
  InformeDeBajas? _informe;
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  PeriodoDeBajas _periodo = PeriodoDeBajas.tresMeses;
  DateTimeRange? _elegidas;

  final _buscar = TextEditingController();
  String _texto = '';
  String? _servicioId;
  String? _motivo;
  OrdenDeBajas _orden = OrdenDeBajas.reciente;

  final _hoy = DiaDeNegocio.hoy();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(BajasWebScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _cargar();
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  (DiaDeNegocio?, DiaDeNegocio?) get _fechas {
    final h = _hoy;
    final finDeMes =
        (h.mes == 12 ? DiaDeNegocio(h.anio + 1, 1, 1) : DiaDeNegocio(h.anio, h.mes + 1, 1))
            .masDias(-1);

    return switch (_periodo) {
      PeriodoDeBajas.esteMes => (null, null),
      PeriodoDeBajas.tresMeses => (
        h.mes > 2 ? DiaDeNegocio(h.anio, h.mes - 2, 1) : DiaDeNegocio(h.anio - 1, h.mes + 10, 1),
        finDeMes,
      ),
      PeriodoDeBajas.esteAnio => (DiaDeNegocio(h.anio, 1, 1), DiaDeNegocio(h.anio, 12, 31)),
      PeriodoDeBajas.elegido => (
        _elegidas == null ? null : DiaDeNegocio.deFechaLocal(_elegidas!.start),
        _elegidas == null ? null : DiaDeNegocio.deFechaLocal(_elegidas!.end),
      ),
    };
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;
    final (desde, hasta) = _fechas;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leido = await widget.repositorio.bajas(widget.empresaId, desde: desde, hasta: hasta);

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      leido.when(
        ok: (i) {
          _informe = i;
          // LO ELEGIDO QUE YA NO ESTÁ EN ESTE PERIODO se suelta: si no, la tabla saldría
          // vacía sin que se vea por qué.
          if (!i.bajas.any((b) => b.servicioId == _servicioId)) _servicioId = null;
          if (!i.bajas.any((b) => b.motivo == _motivo)) _motivo = null;
        },
        failure: (f) => _fallo = f,
      );
    });
  }

  Future<void> _elegirPeriodo(PeriodoDeBajas p) async {
    if (p == PeriodoDeBajas.elegido) {
      final rango = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: _hoy.comoFechaLocal,
        initialDateRange: _elegidas,
        helpText: 'Las bajas entre',
        saveText: 'Ver',
      );

      if (rango == null || !mounted) return;
      _elegidas = rango;
    }

    setState(() => _periodo = p);
    await _cargar();
  }

  List<Baja> _visibles(InformeDeBajas i) {
    final t = _texto.trim().toLowerCase();
    final lista = [
      for (final b in i.bajas)
        if ((t.isEmpty || b.nombre.toLowerCase().contains(t) || '${b.numero}' == t) &&
            (_servicioId == null || b.servicioId == _servicioId) &&
            (_motivo == null || b.motivo == _motivo))
          b,
    ];

    int porSalida(Baja a, Baja b) => b.salida.diasDesde(a.salida);

    lista.sort(switch (_orden) {
      OrdenDeBajas.reciente => porSalida,
      OrdenDeBajas.antigua => (a, b) => -porSalida(a, b),
      OrdenDeBajas.menos => (a, b) => a.dias.compareTo(b.dias),
      OrdenDeBajas.mas => (a, b) => b.dias.compareTo(a.dias),
    });

    return lista;
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_informe, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer las bajas',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final i?, _) => Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                _portada(i),
                if (_aviso(i) case final a?) a,
                _graficas(i),
                _barra(i),
                _tabla(i),
              ],
            ),
          ),
          if (_cargando) const LinearProgressIndicator(),
        ],
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  static String _rango(DiaDeNegocio desde, DiaDeNegocio hasta) => desde.anio == hasta.anio
      ? 'del ${diaEnPalabras(desde)} al ${diaEnPalabras(hasta)} de ${hasta.anio}'
      : 'del ${diaEnPalabras(desde)} de ${desde.anio} al ${diaEnPalabras(hasta)} de ${hasta.anio}';

  static String _decimal(double x) =>
      x == x.roundToDouble() ? '${x.round()}' : x.toStringAsFixed(1);

  Widget _portada(InformeDeBajas i) {
    final titulo = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RotuloClaro('Bajas · ${_periodo.nombre}'),
        TextoClaro(_rango(i.desde, i.hasta)),
      ],
    );

    final periodos = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        children: [
          for (final p in PeriodoDeBajas.values)
            Material(
              color: p == _periodo ? Colors.white : Colors.transparent,
              child: InkWell(
                key: Key('bajas-periodo-${p.name}'),
                onTap: p == _periodo && p != PeriodoDeBajas.elegido
                    ? null
                    : () => _elegirPeriodo(p),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Text(
                    p.nombre,
                    style: AppTypography.body.copyWith(
                      color: p == _periodo ? AppColors.accent600 : Colors.white,
                      fontWeight: p == _periodo ? FontWeight.w600 : null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final meses = i.mesesPromedio;
    final plantilla = i.plantillaPromedio;

    final vidrios = [
      Vidrio(
        'Bajas',
        valor: '${i.cuantas}',
        nota: plantilla == 0 ? 'sin plantilla en el periodo' : 'de una plantilla de ${_decimal(plantilla)}',
        grande: true,
      ),
      Vidrio(
        'Rotación',
        valor: i.rotacion == null ? '—' : '${_decimal(i.rotacion!)} %',
        nota: 'bajas ÷ plantilla promedio',
        grande: true,
      ),
      Vidrio(
        'Se quedaron en promedio',
        valor: switch (meses) {
          null => '—',
          < 1 => cuantos(i.diasPromedio!.round(), 'día', 'días'),
          final m => '${_decimal(m)} ${_decimal(m) == '1' ? 'mes' : 'meses'}',
        },
        nota: 'antes de irse',
        grande: true,
      ),
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          border: i.tempranas > 0
              ? Border.all(color: const Color(0xFFE0B252), width: 1.2)
              : null,
        ),
        child: Vidrio(
          'Se fueron antes de 30 días',
          valor: '${i.tempranas}',
          nota: 'rotación temprana',
          grande: true,
        ),
      ),
    ];

    return PortadaAzul(
      key: const Key('bajas-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [titulo, periodos],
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

  Widget? _aviso(InformeDeBajas i) {
    final tempranas = [for (final b in i.bajas) if (b.esTemprana) b];

    if (i.tempranas == 0) return null;

    String corto(String n) => n.split(' ').take(2).join(' ');

    return AvisoDeDinero(
      key: const Key('bajas-tempranas'),
      tono: TonoDelAviso.ambar,
      titulo: i.tempranas == 1
          ? '1 persona se fue antes de cumplir 30 días'
          : '${i.tempranas} personas se fueron antes de cumplir 30 días',
      detalle: tempranas
          .take(6)
          .map(
            (b) => '${corto(b.nombre)} (${cuantos(b.dias, 'día', 'días')}'
                '${b.servicio == null ? '' : ', ${b.servicio}'})',
          )
          .join(' · '),
    );
  }

  Widget _graficas(InformeDeBajas i) {
    final total = i.cuantas;

    final tarjetas = [
      TarjetaConTitulo(
        key: const Key('bajas-por-mes'),
        titulo: 'Bajas por mes',
        child: BarrasPorMes(i.porMes),
      ),
      TarjetaConTitulo(
        key: const Key('bajas-por-motivo'),
        titulo: 'Por qué se fueron',
        child: i.porMotivo.isEmpty
            ? const Text('Nadie se fue en este periodo.')
            : BarrasDeConteo([
                for (final m in i.porMotivo)
                  (
                    nombre: m.nombre,
                    cuantas: m.cuantas,
                    texto: '${m.cuantas} · ${total == 0 ? 0 : (m.cuantas * 100 / total).round()} %',
                    alerta: false,
                  ),
              ]),
      ),
      TarjetaConTitulo(
        key: const Key('bajas-por-permanencia'),
        titulo: 'Cuánto duraron',
        child: BarrasDeConteo([
          for (final t in i.porPermanencia)
            (nombre: t.nombre, cuantas: t.cuantas, texto: '${t.cuantas}', alerta: t.esTemprano),
        ]),
      ),
    ];

    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 900
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: tarjetas,
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [for (final t in tarjetas) Expanded(child: t)],
              ),
            ),
    );
  }

  Widget _barra(InformeDeBajas i) {
    final servicios = <String, String>{
      for (final b in i.bajas)
        if (b.servicioId case final id?) id: b.servicio ?? '',
    };
    final motivos = {for (final b in i.bajas) b.motivo}.toList()..sort();

    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        SizedBox(
          width: 300,
          child: RisegSearchField(
            key: const Key('bajas-buscar'),
            hint: 'Buscar por nombre o número',
            controller: _buscar,
            onChanged: (t) => setState(() => _texto = t),
          ),
        ),
        SizedBox(
          width: 220,
          child: RisegSelect<String?>(
            key: const Key('bajas-filtro-servicio'),
            label: 'Servicio',
            value: _servicioId,
            items: [
              const RisegSelectItem(value: null, label: 'Todos'),
              for (final MapEntry(:key, :value) in servicios.entries)
                RisegSelectItem(value: key, label: value),
            ],
            onChanged: (v) => setState(() => _servicioId = v),
          ),
        ),
        SizedBox(
          width: 220,
          child: RisegSelect<String?>(
            key: const Key('bajas-filtro-motivo'),
            label: 'Motivo',
            value: _motivo,
            items: [
              const RisegSelectItem(value: null, label: 'Todos'),
              for (final m in motivos) RisegSelectItem(value: m, label: m),
            ],
            onChanged: (v) => setState(() => _motivo = v),
          ),
        ),
        SizedBox(
          width: 200,
          child: RisegSelect<OrdenDeBajas>(
            key: const Key('bajas-orden'),
            label: 'Ordenar',
            value: _orden,
            items: [for (final o in OrdenDeBajas.values) RisegSelectItem(value: o, label: o.nombre)],
            onChanged: (o) => setState(() => _orden = o ?? OrdenDeBajas.reciente),
          ),
        ),
      ],
    );
  }

  Widget _tabla(InformeDeBajas i) {
    final colors = context.colors;
    final filas = _visibles(i);

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RisegTableBase<Baja>(
            loading: false,
            rows: filas,
            hoverColor: colors.accentSoftBg,
            rowVerticalPadding: AppSpacing.sm,
            conLineas: true,
            onRowTap: (b) => widget.alAbrir(b.empleadoId),
            emptyState: i.bajas.isEmpty
                ? const RisegEmptyState(
                    icon: Icons.sentiment_satisfied_alt_outlined,
                    title: 'Nadie se fue en este periodo',
                    message: 'Cuando alguien se dé de baja, aquí verás cuándo, por qué y cuánto duró.',
                  )
                : const RisegEmptyState(
                    icon: Icons.filter_alt_off_outlined,
                    title: 'Nadie con esos filtros',
                    message: 'Quita la búsqueda o los filtros para ver todas.',
                  ),
            columns: [
              RisegColumn(
                label: '',
                width: 58,
                cellBuilder: (b) => FotoDeEmpleado(
                  key: ValueKey('foto-${b.periodoId}'),
                  repositorio: widget.repositorio,
                  empresaId: widget.empresaId,
                  empleadoId: b.empleadoId,
                  nombre: b.nombre,
                  fotoId: b.fotoId,
                ),
              ),
              RisegColumn(label: 'NOMBRE', cellBuilder: (b) => NombreYNumero(b.nombre, b.numero)),
              RisegColumn(
                label: 'HACÍA',
                width: 260,
                cellBuilder: (b) => Text(
                  b.hacia.isEmpty ? '—' : b.hacia,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              RisegColumn(
                label: 'INGRESÓ',
                width: 120,
                cellBuilder: (b) => Text(fechaDeNegocioCorta(b.ingreso)),
              ),
              RisegColumn(
                label: 'SALIÓ',
                width: 120,
                cellBuilder: (b) => Text(fechaDeNegocioCorta(b.salida)),
              ),
              RisegColumn(
                label: 'DURÓ',
                width: 140,
                cellBuilder: (b) => Text(
                  duracion(b.ingreso, b.salida),
                  style: b.esTemprana
                      ? AppTypography.body.copyWith(color: colors.warning, fontWeight: FontWeight.w600)
                      : null,
                ),
              ),
              RisegColumn(
                label: 'POR QUÉ',
                width: 210,
                cellBuilder: (b) => EtiquetaDeMotivo(b.motivo, avisa: b.avisaAlRecontratar),
              ),
            ],
          ),
          if (i.cortada)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'Se muestran las primeras ${i.bajas.length}; las cifras de arriba cuentan todas. '
                'Elige un periodo más corto para verlas una por una.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Gráficas
// ===========================================================================

const _mesesCortos = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic', //
];

/// Una barra por mes, de abajo hacia arriba, con su número encima.
class BarrasPorMes extends StatelessWidget {
  const BarrasPorMes(this.meses, {super.key});

  final List<BajasPorMes> meses;

  static const _alto = 150.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mayor = meses.fold(0, (m, x) => math.max(m, x.cuantas));
    // CON MUCHOS MESES el año se lee en la etiqueta: «ene 27».
    final variosAnios = meses.map((m) => m.anio).toSet().length > 1;

    return SizedBox(
      height: _alto + 50,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: meses.length > 6 ? 4 : AppSpacing.md,
        children: [
          for (final m in meses)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('${m.cuantas}', style: AppTypography.bodyStrong),
                  const SizedBox(height: 4),
                  Container(
                    height: mayor == 0 ? 2 : math.max(2, _alto * m.cuantas / mayor),
                    decoration: BoxDecoration(
                      color: m.cuantas == 0 ? colors.borderSubtle : colors.accent,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_mesesCortos[m.mes - 1]}${variosAnios ? ' ${m.anio % 100}' : ''}',
                    maxLines: 1,
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Una barra por renglón, todas desde el mismo lugar. [alerta] la pinta en ámbar.
class BarrasDeConteo extends StatelessWidget {
  const BarrasDeConteo(this.partes, {super.key});

  final List<({String nombre, int cuantas, String texto, bool alerta})> partes;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mayor = partes.fold(0, (m, p) => math.max(m, p.cuantas));

    return Table(
      columnWidths: const {
        0: FlexColumnWidth(5),
        1: FlexColumnWidth(4),
        2: IntrinsicColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        for (final p in partes)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Stack(
                  children: [
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: colors.surfaceSunken,
                        borderRadius: AppRadius.fullRadius,
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: mayor == 0 || p.cuantas == 0 ? 0 : p.cuantas / mayor,
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: p.alerta ? colors.warning : colors.accent,
                          borderRadius: AppRadius.fullRadius,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                p.texto,
                textAlign: TextAlign.right,
                style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
              ),
            ],
          ),
      ],
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../modelos/documentos.dart';
import 'piezas_de_cumple.dart';

/// **Los meses de «Este mes»** (rediseño aprobado, enero de 2027): la tira de meses con su
/// porcentaje, el anillo de avance y la vista «Todos los meses».
///
/// El porcentaje de cada mes se saca de lo mismo que ya da el servidor (`/cumple/month`),
/// pidiendo sólo los meses que se enseñan; aquí no se inventa nada.

/// «Ene», «Feb»… como en la tira.
const abreviaturasDeMes = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];

/// «Noviembre».
String mesConMayuscula(DateTime m) {
  final n = MesDeCumple.meses[m.month - 1];
  return '${n[0].toUpperCase()}${n.substring(1)}';
}

/// «17 nov.».
String diaCorto(DateTime d) => '${d.day} ${abreviaturasDeMes[d.month - 1].toLowerCase()}.';

/// «17 de noviembre».
String diaLargo(DateTime d) => '${d.day} de ${MesDeCumple.meses[d.month - 1]}';

/// Los colores de cada estado, los de las imágenes aprobadas.
abstract final class TonosDeCumple {
  static const rojo = Color(0xFFC62828);
  static const rojoSuave = Color(0xFFFDECEC);
  static const azul = Color(0xFF1D4ED8);
  static const azulSuave = Color(0xFFE8EEFB);
  static const ambar = Color(0xFFB7650B);
  static const ambarSuave = Color(0xFFFDF1DF);
  static const verdeSuave = Color(0xFFE9F4EC);
  static const gris = Color(0xFF9AA3AF);
  static const grisSuave = Color(0xFFEDF0F3);
}

/// Lo que falta todavía: no está, se rechazó o está a medias.
bool documentoFalta(DocumentoDelMes d) =>
    d.estado == EstadoDeDocumento.falta ||
    d.estado == EstadoDeDocumento.rechazado ||
    d.estado == EstadoDeDocumento.incompleto;

/// Las cuentas de un mes (de un cliente o de todos), tal como las da el servidor.
class ResumenDelMes {
  const ResumenDelMes({
    required this.total,
    required this.listos,
    required this.enRevision,
    required this.faltan,
    required this.detienen,
    this.primeraFecha,
    this.sinServicio,
    this.inicioDelServicio,
    this.finDelServicio,
    this.fechasPorConfirmar = false,
  });

  factory ResumenDelMes.de(MesDelProveedor mes, {String? ligaId}) {
    final clientes = [
      for (final c in mes.clientes)
        if (ligaId == null || c.ligaId == ligaId) c,
    ];
    final documentos = [for (final c in clientes) ...c.documentos];
    // Corrida 3: el mes va «sin servicio» sólo si ningún cliente (de los que se ven) tuvo servicio.
    final fuera = clientes.isNotEmpty && clientes.every((c) => c.sinServicio);
    final inicios = [for (final c in clientes) if (c.inicioDelServicio case final f?) f]..sort();
    final fines = [for (final c in clientes) if (c.finDelServicio case final f?) f]..sort();
    final pendientes = documentos.where(documentoFalta).toList();
    final fechas = [
      for (final d in pendientes)
        if (d.fechaLimite case final f?) f,
    ]..sort();
    return ResumenDelMes(
      total: documentos.length,
      listos: documentos.where((d) => d.estado == EstadoDeDocumento.listo).length,
      enRevision: documentos.where((d) => d.estado == EstadoDeDocumento.enRevision).length,
      faltan: pendientes.length,
      detienen: pendientes.where((d) => d.detienePago).length,
      primeraFecha: fechas.firstOrNull,
      sinServicio: !fuera
          ? null
          : clientes.every((c) => c.servicio == ClienteDelMes.terminado)
              ? ClienteDelMes.terminado
              : ClienteDelMes.antesDelInicio,
      inicioDelServicio: inicios.firstOrNull,
      finDelServicio: fines.lastOrNull,
      fechasPorConfirmar: clientes.any((c) => c.fechasPorConfirmar),
    );
  }

  /// Nulo si hubo servicio; si no, `antes_del_inicio` o `terminado`: el mes va en gris, sin
  /// porcentaje, sin «Subir» y sin contar como faltante.
  final String? sinServicio;
  final DateTime? inicioDelServicio;
  final DateTime? finDelServicio;

  /// Alguna fecha sale de un contrato que SEVENTRA todavía revisa.
  final bool fechasPorConfirmar;

  bool get conServicio => sinServicio == null;

  final int total;
  final int listos;
  final int enRevision;

  /// Lo que todavía hay que subir (incluye lo que detiene el pago).
  final int faltan;

  /// De lo que falta, lo que detiene el pago.
  final int detienen;

  /// La fecha límite más cercana de lo que falta.
  final DateTime? primeraFecha;

  bool get completo => total > 0 && listos == total;

  /// «64 %»: redondeado, pero nunca 100 si algo falta.
  int get porciento => porcientoDe(listos, total);

  static int porcientoDe(int listos, int total) {
    if (total == 0) return 0;
    final p = (listos * 100 / total).round();
    return listos < total && p == 100 ? 99 : p;
  }

  /// El color del mes: verde completo, rojo si algo detiene el pago, ámbar si falta algo.
  Color get color => !conServicio
      ? TonosDeCumple.gris
      : completo
      ? ColoresDeCumple.verde
      : detienen > 0
          ? TonosDeCumple.rojo
          : total == 0
              ? TonosDeCumple.gris
              : TonosDeCumple.ambar;

  /// «Completo», «Falta 1», «2 detienen el pago»…
  String get enPalabras {
    if (sinServicio == ClienteDelMes.terminado) return 'Terminó';
    if (sinServicio != null) return 'Sin servicio';
    if (total == 0) return 'Sin documentos';
    if (completo) return 'Completo';
    if (detienen > 0) return detienen == 1 ? '1 detiene el pago' : '$detienen detienen el pago';
    if (faltan > 0) return 'Falta $faltan';
    return enRevision == 1 ? '1 en revisión' : '$enRevision en revisión';
  }
}

// -----------------------------------------------------------------------------
// El anillo
// -----------------------------------------------------------------------------

/// El círculo de avance: la parte hecha en [color] sobre [fondo].
class AnilloDeAvance extends StatelessWidget {
  const AnilloDeAvance({
    required this.valor,
    required this.tamano,
    required this.grosor,
    required this.color,
    required this.fondo,
    this.centro,
    super.key,
  });

  final double valor;
  final double tamano;
  final double grosor;
  final Color color;
  final Color fondo;
  final Widget? centro;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: tamano,
    child: CustomPaint(
      painter: _PintorDelAnillo(valor: valor.clamp(0, 1).toDouble(), grosor: grosor, color: color, fondo: fondo),
      child: Center(child: centro),
    ),
  );
}

class _PintorDelAnillo extends CustomPainter {
  const _PintorDelAnillo({required this.valor, required this.grosor, required this.color, required this.fondo});

  final double valor;
  final double grosor;
  final Color color;
  final Color fondo;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(grosor / 2, grosor / 2, size.width - grosor, size.height - grosor);
    final pincel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, pincel..color = fondo);
    if (valor > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * valor, false, pincel..color = color);
  }

  @override
  bool shouldRepaint(_PintorDelAnillo antes) =>
      antes.valor != valor || antes.color != color || antes.fondo != fondo || antes.grosor != grosor;
}

// -----------------------------------------------------------------------------
// La tira de meses (computadora) y las pastillas (teléfono)
// -----------------------------------------------------------------------------

/// Cómo se ve un mes en la tira.
class MesDeLaTira {
  const MesDeLaTira({required this.mes, required this.resumen, required this.abre, this.cargando = false});

  final DateTime mes;

  /// Nulo mientras se lee, si no se pudo leer o si el mes todavía no abre.
  final ResumenDelMes? resumen;

  /// El mes todavía no se entrega: «Abre el 1 de feb.».
  final bool abre;
  final bool cargando;

  String get clave => MesDeCumple.clave(mes);
  String get nombreCorto => '${abreviaturasDeMes[mes.month - 1]} ${mes.year}';
}

/// La fila de meses de arriba: cada mes con su porcentaje y su color, un clic para cambiar,
/// y al final «Ver todos los meses».
class TiraDeMeses extends StatelessWidget {
  const TiraDeMeses({
    required this.meses,
    required this.elegido,
    required this.enCurso,
    required this.alElegir,
    required this.alVerTodos,
    required this.alAnterior,
    required this.alSiguiente,
    super.key,
  });

  final List<MesDeLaTira> meses;
  final DateTime elegido;

  /// El mes que se está entregando ahora (el anterior al de hoy).
  final DateTime enCurso;
  final ValueChanged<DateTime> alElegir;
  final VoidCallback alVerTodos;
  final VoidCallback alAnterior;
  final VoidCallback alSiguiente;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      _Flecha(llave: const Key('este-mes-anterior'), ayuda: 'Mes anterior', icono: Icons.chevron_left, alTocar: alAnterior),
      const SizedBox(width: AppSpacing.xs),
      for (final m in meses) ...[
        Expanded(
          child: _TarjetaDeMes(
            mes: m,
            elegido: m.mes == elegido,
            enCurso: m.mes == enCurso,
            alTocar: () => alElegir(m.mes),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
      ],
      SizedBox(width: 140, height: 140, child: _VerTodos(alTocar: alVerTodos)),
      const SizedBox(width: AppSpacing.xs),
      _Flecha(llave: const Key('este-mes-siguiente'), ayuda: 'Mes siguiente', icono: Icons.chevron_right, alTocar: alSiguiente),
    ],
  );
}

class _Flecha extends StatelessWidget {
  const _Flecha({required this.llave, required this.ayuda, required this.icono, required this.alTocar});

  final Key llave;
  final String ayuda;
  final IconData icono;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    key: llave,
    tooltip: ayuda,
    onPressed: alTocar,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white,
      side: BorderSide(color: context.colors.borderSubtle),
      foregroundColor: context.colors.textPrimary,
    ),
    icon: Icon(icono),
  );
}

class _TarjetaDeMes extends StatelessWidget {
  const _TarjetaDeMes({required this.mes, required this.elegido, required this.enCurso, required this.alTocar});

  final MesDeLaTira mes;
  final bool elegido;
  final bool enCurso;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = mes.resumen;
    final color = mes.abre ? TonosDeCumple.gris : r?.color ?? TonosDeCumple.gris;
    // Corrida 3: un mes sin servicio va en gris, sin porcentaje.
    final sinServicio = r != null && !r.conServicio;
    final detalle = switch (r) {
      _ when mes.abre => 'Abre el 1 de ${abreviaturasDeMes[mes.mes.month % 12].toLowerCase()}.',
      _ when mes.cargando => 'Leyendo…',
      null => 'No se pudo leer',
      final r when enCurso && !r.completo && r.total > 0 =>
        r.detienen > 0 ? 'En curso · ${r.enPalabras}' : 'En curso · ${r.enPalabras.toLowerCase()}',
      final r => r.enPalabras,
    };
    return Material(
      color: mes.abre || sinServicio ? const Color(0xFFF7F8FA) : Colors.white,
      borderRadius: AppRadius.lgRadius,
      child: InkWell(
        key: Key('este-mes-tira-${mes.clave}'),
        borderRadius: AppRadius.lgRadius,
        onTap: alTocar,
        child: Container(
          height: 140,
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.sm),
          decoration: BoxDecoration(
            borderRadius: AppRadius.lgRadius,
            border: Border.all(
              color: elegido ? ColoresDeCumple.verde : colors.borderSubtle,
              width: elegido ? 2.5 : 1,
            ),
            boxShadow: elegido
                ? const [BoxShadow(color: Color(0x261E7F45), blurRadius: 14, offset: Offset(0, 4))]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      mes.nombreCorto,
                      style: AppTypography.bodyStrong.copyWith(
                        fontSize: 15,
                        color: mes.abre ? TonosDeCumple.gris : colors.textPrimary,
                      ),
                    ),
                  ),
                  if (!mes.abre && r != null)
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                mes.abre || r == null || sinServicio ? '—' : '${r.porciento} %',
                style: AppTypography.heading2.copyWith(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: mes.abre || r == null || sinServicio
                      ? TonosDeCumple.gris
                      : r.completo
                          ? ColoresDeCumple.verde
                          : enCurso
                              ? colors.textPrimary
                              : color,
                ),
              ),
              Expanded(
                child: Text(
                  detalle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(color: colors.textMuted, fontSize: 12.5),
                ),
              ),
              if (!mes.abre && r != null && r.total > 0)
                ClipRRect(
                  borderRadius: AppRadius.smRadius,
                  child: LinearProgressIndicator(
                    value: r.listos / r.total,
                    minHeight: 5,
                    color: r.completo || enCurso ? ColoresDeCumple.verdeClaro : color,
                    backgroundColor: TonosDeCumple.grisSuave,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VerTodos extends StatelessWidget {
  const _VerTodos({required this.alTocar});

  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => Material(
    color: TonosDeCumple.verdeSuave,
    borderRadius: AppRadius.lgRadius,
    child: InkWell(
      key: const Key('este-mes-ver-todos'),
      borderRadius: AppRadius.lgRadius,
      onTap: alTocar,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: AppRadius.lgRadius,
          border: Border.all(color: ColoresDeCumple.verde.withValues(alpha: 0.6), width: 1.5),
        ),
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.apps_rounded, color: ColoresDeCumple.verde, size: 34),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Ver todos\nlos meses',
              textAlign: TextAlign.center,
              style: AppTypography.bodyStrong.copyWith(color: ColoresDeCumple.verde, fontSize: 15),
            ),
          ],
        ),
        ),
      ),
    ),
  );
}

/// En el teléfono: los meses como pastillas que se deslizan, y «Todos» al final.
class PastillasDeMeses extends StatefulWidget {
  const PastillasDeMeses({
    required this.meses,
    required this.elegido,
    required this.alElegir,
    required this.alVerTodos,
    super.key,
  });

  final List<MesDeLaTira> meses;
  final DateTime elegido;
  final ValueChanged<DateTime> alElegir;
  final VoidCallback alVerTodos;

  @override
  State<PastillasDeMeses> createState() => _PastillasDeMesesState();
}

class _PastillasDeMesesState extends State<PastillasDeMeses> {
  /// La pastilla del mes elegido: se desliza para que quede a la vista.
  final _llaveDelElegido = GlobalKey();

  @override
  void initState() {
    super.initState();
    _mostrarElegido();
  }

  @override
  void didUpdateWidget(PastillasDeMeses antes) {
    super.didUpdateWidget(antes);
    // También cuando llegan los porcentajes: las pastillas cambian de ancho.
    int leidos(List<MesDeLaTira> m) => m.where((x) => x.resumen != null).length;
    if (antes.elegido != widget.elegido || leidos(antes.meses) != leidos(widget.meses)) _mostrarElegido();
  }

  void _mostrarElegido() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final contexto = _llaveDelElegido.currentContext;
    if (contexto != null) Scrollable.ensureVisible(contexto, alignment: 0.4);
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final meses = widget.meses;
    final elegido = widget.elegido;
    Widget pastilla({
      required Key llave,
      required Widget hijo,
      required bool activa,
      required VoidCallback alTocar,
      bool apagada = false,
      Key? llaveDeFuera,
    }) =>
        Padding(
          key: llaveDeFuera,
          padding: const EdgeInsets.only(right: AppSpacing.xs),
          child: Material(
            color: activa ? ColoresDeCumple.verde : Colors.white,
            shape: StadiumBorder(side: BorderSide(color: activa ? ColoresDeCumple.verde : colors.borderSubtle)),
            child: InkWell(
              key: llave,
              customBorder: const StadiumBorder(),
              onTap: alTocar,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                child: DefaultTextStyle.merge(
                  style: AppTypography.bodyStrong.copyWith(
                    fontSize: 15,
                    color: activa ? Colors.white : apagada ? TonosDeCumple.gris : colors.textPrimary,
                  ),
                  child: hijo,
                ),
              ),
            ),
          ),
        );

    return SizedBox(
      height: 44,
      child: SingleChildScrollView(
        key: const Key('este-mes-pastillas'),
        scrollDirection: Axis.horizontal,
        child: Row(
        children: [
          for (final m in meses)
            pastilla(
              llaveDeFuera: m.mes == elegido ? _llaveDelElegido : null,
              llave: Key('este-mes-tira-${m.clave}'),
              activa: m.mes == elegido,
              apagada: m.abre,
              alTocar: () => widget.alElegir(m.mes),
              hijo: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (m.mes != elegido && !m.abre && m.resumen != null) ...[
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: m.resumen!.color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Text(switch (m.resumen) {
                    _ when m.abre => abreviaturasDeMes[m.mes.month - 1],
                    final r? when !r.conServicio => '${abreviaturasDeMes[m.mes.month - 1]} · ${r.enPalabras}',
                    final r? when !r.completo || m.mes == elegido => '${abreviaturasDeMes[m.mes.month - 1]} ${r.porciento} %',
                    _ => abreviaturasDeMes[m.mes.month - 1],
                  }),
                ],
              ),
            ),
          pastilla(llave: const Key('este-mes-ver-todos'), activa: false, alTocar: widget.alVerTodos, hijo: const Text('Todos')),
        ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// «Todos los meses»
// -----------------------------------------------------------------------------

/// El resumen del año: cuatro datos arriba y el anillo de avance de cada mes.
class TodosLosMeses extends StatelessWidget {
  const TodosLosMeses({
    required this.anio,
    required this.enCurso,
    required this.elegido,
    required this.hoy,
    required this.resumenDe,
    required this.cargando,
    required this.alCambiarAnio,
    required this.alElegir,
    required this.alVolver,
    this.selectorDeCliente,
    super.key,
  });

  final int anio;
  final DateTime enCurso;
  final DateTime elegido;
  final DateTime hoy;

  /// El resumen de cada mes ya leído («2026-11»), o nulo.
  final ResumenDelMes? Function(String clave) resumenDe;
  final bool Function(String clave) cargando;
  final ValueChanged<int> alCambiarAnio;
  final ValueChanged<DateTime> alElegir;
  final VoidCallback alVolver;
  final Widget? selectorDeCliente;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final meses = [for (var m = 1; m <= 12; m++) DateTime(anio, m)];
    final abiertos = [for (final m in meses) if (!m.isAfter(enCurso)) m];
    final leidos = [
      for (final m in abiertos)
        if (resumenDe(MesDeCumple.clave(m)) case final r?) (mes: m, r: r),
    ];
    final conDocumentos = leidos.where((x) => x.r.total > 0).toList();
    final completos = conDocumentos.where((x) => x.r.completo).length;
    final listos = leidos.fold(0, (s, x) => s + x.r.listos);
    final total = leidos.fold(0, (s, x) => s + x.r.total);
    final detienen = leidos.fold(0, (s, x) => s + x.r.detienen);
    final mesesQueDetienen = [for (final x in leidos) if (x.r.detienen > 0) x.mes];
    final hoyDia = DateTime(hoy.year, hoy.month, hoy.day);
    final fechas = [for (final x in leidos) if (x.r.primeraFecha case final f?) f]..sort();
    final siguiente = fechas.where((f) => !f.isBefore(hoyDia)).firstOrNull;
    final vencida = siguiente == null ? fechas.firstOrNull : null;

    return LayoutBuilder(
      builder: (context, caja) {
        final angosto = caja.maxWidth < 760;
        final columnas = caja.maxWidth >= 1100 ? 4 : caja.maxWidth >= 760 ? 3 : angosto && caja.maxWidth >= 520 ? 2 : 1;
        final cuadros = [
          _Dato(
            titulo: 'Meses completos',
            valor: '$completos de ${conDocumentos.length}',
            color: ColoresDeCumple.verde,
            nota: anio == hoy.year || anio == enCurso.year ? 'en lo que va del año' : 'en $anio',
          ),
          _Dato(
            titulo: 'Avance del año',
            valor: '${ResumenDelMes.porcientoDe(listos, total)} %',
            nota: '$listos de $total documentos listos',
          ),
          _Dato(
            titulo: 'Detienen el pago hoy',
            valor: '$detienen',
            color: detienen > 0 ? TonosDeCumple.rojo : ColoresDeCumple.verde,
            nota: switch (mesesQueDetienen.length) {
              0 => 'nada detiene tu pago',
              1 => detienen == 1
                  ? 'en ${MesDeCumple.meses[mesesQueDetienen.single.month - 1]}'
                  : detienen == 2
                      ? 'los dos en ${MesDeCumple.meses[mesesQueDetienen.single.month - 1]}'
                      : 'todos en ${MesDeCumple.meses[mesesQueDetienen.single.month - 1]}',
              final n => 'en $n meses',
            },
          ),
          _Dato(
            titulo: 'Siguiente fecha límite',
            valor: switch ((siguiente, vencida)) {
              (final f?, _) => diaCorto(f),
              (_, final f?) => diaCorto(f),
              _ => '—',
            },
            color: vencida != null ? TonosDeCumple.rojo : null,
            nota: switch ((siguiente, vencida)) {
              (final f?, _) => switch (f.difference(hoyDia).inDays) {
                0 => 'es hoy',
                1 => 'falta 1 día',
                final n => 'faltan $n días',
              },
              (_, _?) => 'ya pasó: súbelo cuanto antes',
              _ => 'no hay nada pendiente',
            },
          ),
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('este-mes-volver-de-todos'),
                onPressed: alVolver,
                icon: const Icon(Icons.arrow_back),
                label: Text('Volver a ${MesDeCumple.enPalabras(MesDeCumple.clave(elegido))}'),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Todos los meses', style: AppTypography.heading1.copyWith(fontSize: angosto ? 28 : 36)),
                    Text(
                      'Elige un mes para ver qué falta. Un clic y te lleva directo.',
                      style: AppTypography.body.copyWith(color: colors.textMuted, fontSize: 16),
                    ),
                  ],
                ),
                if (selectorDeCliente case final s?) s,
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.sm,
                  children: [
                    _BotonDeAnio(
                      llave: const Key('todos-anio-anterior'),
                      ayuda: 'Año anterior',
                      icono: Icons.chevron_left,
                      alTocar: () => alCambiarAnio(anio - 1),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: AppRadius.mdRadius,
                        border: Border.all(color: colors.borderSubtle),
                      ),
                      child: Text('$anio', key: const Key('todos-anio'), style: AppTypography.heading3),
                    ),
                    _BotonDeAnio(
                      llave: const Key('todos-anio-siguiente'),
                      ayuda: 'Año siguiente',
                      icono: Icons.chevron_right,
                      alTocar: anio >= enCurso.year ? null : () => alCambiarAnio(anio + 1),
                    ),
                  ],
                ),
                const Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _Leyenda(color: ColoresDeCumple.verdeClaro, texto: 'Completo'),
                    _Leyenda(color: TonosDeCumple.ambar, texto: 'Le falta algo'),
                    _Leyenda(color: TonosDeCumple.rojo, texto: 'Detiene el pago'),
                    _Leyenda(color: Color(0xFFCBD2DA), texto: 'No abre'),
                  ],
                ),
              ],
            ),
            _Rejilla(columnas: angosto ? (caja.maxWidth >= 520 ? 2 : 1) : 4, espacio: AppSpacing.lg, hijos: cuadros),
            _Rejilla(
              columnas: columnas,
              espacio: AppSpacing.lg,
              hijos: [
                for (final m in meses)
                  _TarjetaDelAnio(
                    mes: m,
                    resumen: resumenDe(MesDeCumple.clave(m)),
                    abre: m.isAfter(enCurso),
                    cargando: cargando(MesDeCumple.clave(m)),
                    elegido: m == elegido,
                    alTocar: () => alElegir(m),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Una rejilla simple de [columnas] del mismo ancho.
class _Rejilla extends StatelessWidget {
  const _Rejilla({required this.columnas, required this.espacio, required this.hijos});

  final int columnas;
  final double espacio;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: espacio,
    children: [
      for (var i = 0; i < hijos.length; i += columnas)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: espacio,
            children: [
              for (var j = i; j < i + columnas; j++)
                Expanded(child: j < hijos.length ? hijos[j] : const SizedBox.shrink()),
            ],
          ),
        ),
    ],
  );
}

class _BotonDeAnio extends StatelessWidget {
  const _BotonDeAnio({required this.llave, required this.ayuda, required this.icono, required this.alTocar});

  final Key llave;
  final String ayuda;
  final IconData icono;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    key: llave,
    tooltip: ayuda,
    onPressed: alTocar,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white,
      side: BorderSide(color: context.colors.borderSubtle),
    ),
    icon: Icon(icono),
  );
}

class _Leyenda extends StatelessWidget {
  const _Leyenda({required this.color, required this.texto});

  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 11, height: 11, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: AppSpacing.xs),
      Text(texto, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
    ],
  );
}

class _Dato extends StatelessWidget {
  const _Dato({required this.titulo, required this.valor, required this.nota, this.color});

  final String titulo;
  final String valor;
  final String nota;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: context.colors.borderSubtle),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
        const SizedBox(height: AppSpacing.xs),
        Text(
          valor,
          style: AppTypography.heading1.copyWith(
            fontSize: 34,
            fontWeight: FontWeight.w800,
            color: color ?? context.colors.textPrimary,
          ),
        ),
        Text(nota, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
      ],
    ),
  );
}

class _TarjetaDelAnio extends StatelessWidget {
  const _TarjetaDelAnio({
    required this.mes,
    required this.resumen,
    required this.abre,
    required this.cargando,
    required this.elegido,
    required this.alTocar,
  });

  final DateTime mes;
  final ResumenDelMes? resumen;
  final bool abre;
  final bool cargando;
  final bool elegido;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = resumen;
    final apagado = abre || r == null;
    final color = apagado ? const Color(0xFFCBD2DA) : r.completo ? ColoresDeCumple.verdeClaro : r.color;
    final (chip, fondoChip, tintaChip) = switch (r) {
      _ when abre => (null, null, null),
      null => (cargando ? 'Leyendo…' : 'No se pudo leer', TonosDeCumple.grisSuave, colors.textMuted),
      final r when !r.conServicio => (r.enPalabras, TonosDeCumple.grisSuave, colors.textMuted),
      final r when r.total == 0 => ('Sin documentos', TonosDeCumple.grisSuave, colors.textMuted),
      final r when r.completo => ('Completo', TonosDeCumple.verdeSuave, ColoresDeCumple.verde),
      final r when r.detienen > 0 => (r.enPalabras, TonosDeCumple.rojoSuave, TonosDeCumple.rojo),
      final r when r.faltan > 0 => ('Falta ${r.faltan} · no detiene', TonosDeCumple.ambarSuave, TonosDeCumple.ambar),
      final r => (r.enPalabras, TonosDeCumple.azulSuave, TonosDeCumple.azul),
    };
    return Material(
      color: abre ? const Color(0xFFF7F8FA) : Colors.white,
      borderRadius: AppRadius.lgRadius,
      child: InkWell(
        key: Key('todos-mes-${MesDeCumple.clave(mes)}'),
        borderRadius: AppRadius.lgRadius,
        onTap: alTocar,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: AppRadius.lgRadius,
            border: Border.all(color: elegido ? ColoresDeCumple.verde : colors.borderSubtle, width: elegido ? 2.5 : 1),
          ),
          child: Row(
            children: [
              AnilloDeAvance(
                valor: apagado || r.total == 0 ? 0 : r.listos / r.total,
                tamano: 80,
                grosor: 8,
                color: color,
                fondo: TonosDeCumple.grisSuave,
                centro: Text(
                  apagado || r.total == 0 ? '—' : '${r.porciento}%',
                  style: AppTypography.heading3.copyWith(
                    fontWeight: FontWeight.w800,
                    color: apagado ? TonosDeCumple.gris : r.completo ? ColoresDeCumple.verde : r.color,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (elegido)
                      Text('Abrir ›', style: AppTypography.caption.copyWith(color: ColoresDeCumple.verde, fontWeight: FontWeight.w700)),
                    Text(
                      mesConMayuscula(mes),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: AppTypography.heading3.copyWith(color: abre ? TonosDeCumple.gris : colors.textPrimary),
                    ),
                    Text(
                      abre
                          ? 'Abre el 1 de ${MesDeCumple.meses[mes.month % 12]}'
                          : r == null
                              ? ''
                              : '${r.listos} de ${r.total} listos',
                      style: AppTypography.body.copyWith(color: colors.textMuted),
                    ),
                    if (chip != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
                        decoration: BoxDecoration(color: fondoChip, borderRadius: BorderRadius.circular(999)),
                        child: Text(chip, style: AppTypography.bodyStrong.copyWith(color: tintaChip, fontSize: 12.5)),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

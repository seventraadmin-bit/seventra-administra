import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/planeacion.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';
import 'piezas_de_planeacion.dart';

/// Lo que se dice mientras no exista Personal.
const textoDeLaNomina = 'Ya cuenta la nómina por pagar y los cobros de eventos';

/// **RESUMEN** (Finanzas 3): «¿Cómo estoy hoy?». Cuánto tengo, cuánto me deben, cuánto debo,
/// qué viene en 30 días, qué pide atención y cómo me fue en el mes. Sólo lee.
class ResumenWebScreen extends StatefulWidget {
  const ResumenWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.alVerPlaneacion,
    required this.alVerCuentas,
    required this.alAbrirCuenta,
    required this.alVerCategorias,
    required this.alVerDeudas,
    required this.alAbrirDeuda,
    required this.alAbrirCobro,
    this.alAbrirEvento,
    this.alAbrirNomina,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final String empresaId;
  final VoidCallback alVerPlaneacion;
  final VoidCallback alVerCuentas;
  final ValueChanged<String> alAbrirCuenta;
  final VoidCallback alVerCategorias;
  final VoidCallback alVerDeudas;
  final ValueChanged<String> alAbrirDeuda;
  final ValueChanged<String> alAbrirCobro;

  /// 12C · lo que debe un evento lleva a su ficha.
  final ValueChanged<String>? alAbrirEvento;

  /// Lo que falta pagar de una nómina lleva a ella.
  final ValueChanged<String>? alAbrirNomina;

  @override
  State<ResumenWebScreen> createState() => _ResumenState();
}

class _ResumenState extends State<ResumenWebScreen> {
  ResumenDeFinanzas? _resumen;
  Failure? _fallo;

  /// El de «El mes». Nulo es éste.
  DiaDeNegocio? _mes;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ResumenWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _resumen = null;
      _mes = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final (empresaId, mes) = (widget.empresaId, _mes);

    setState(() => _fallo = null);

    final leido = await widget.repositorio.panorama(empresaId: empresaId, mes: mes);

    if (!mounted || empresaId != widget.empresaId || mes != _mes) return;

    setState(() => leido.when(ok: (r) => _resumen = r, failure: (f) => _fallo = f));
  }

  void _verMes(DiaDeNegocio? mes) {
    setState(() => _mes = mes);
    _cargar();
  }

  Future<void> _elegirMes(DiaDeNegocio hoy) async {
    final meses = [
      for (var i = 0; i < 24; i++)
        if (DateTime.utc(hoy.anio, hoy.mes - i) case final d) DiaDeNegocio(d.year, d.month, 1),
    ];

    final elegido = await showDialog<DiaDeNegocio>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('¿Qué mes quieres ver?'),
        children: [
          for (final m in meses)
            SimpleDialogOption(
              key: Key('resumen-mes-${m.enTexto}'),
              onPressed: () => Navigator.pop(context, m),
              child: Text('${conMayuscula(mesCompleto(m))} ${m.anio}'),
            ),
        ],
      ),
    );

    if (elegido != null && mounted) _verMes(elegido);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_resumen, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo leer tu resumen',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final r?, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            _portada(r),
            ..._avisos(r.enPesos),
            LayoutBuilder(
              builder: (context, caja) {
                final mes = _elMes(r);
                final lado = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.md,
                  children: [_cuentas(r.enPesos), _loQueViene(r.enPesos)],
                );

                return caja.maxWidth < 1000
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpacing.md,
                        children: [mes, lado],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: AppSpacing.md,
                        children: [
                          Expanded(flex: 3, child: mes),
                          Expanded(flex: 2, child: lado),
                        ],
                      );
              },
            ),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  // -------------------------------------------------------------------------
  // La portada
  // -------------------------------------------------------------------------

  Widget _portada(ResumenDeFinanzas r) {
    final pesos = r.enPesos;
    final p = pesos.proximos30;
    String dinero(int m) => importeEnPantalla(m, pesos.moneda);
    final otras = [
      for (final m in r.enOtras)
        if (m.tienesMenores != 0) importeEnPantalla(m.tienesMenores, m.moneda),
    ];

    final atrasoDeDeudas = p.debesAtrasado.length;
    final hoy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RotuloClaro('Tienes hoy'),
        DineroEnGrande(pesos.tienesMenores, tamano: 52),
        TextoClaro(
          '${switch (p.cuentas) {
            0 => 'Todavía no tienes cuentas con saldo',
            1 => 'en 1 cuenta',
            _ => 'en ${p.cuentas} cuentas',
          }} · ${diaConSemana(r.hoy)}',
        ),
        if (otras.isNotEmpty) TextoClaro('Y además ${otras.join(' y ')}'),
        const SizedBox(height: AppSpacing.lg),
        _dos(
          Vidrio(
            'Te deben',
            key: const Key('resumen-te-deben'),
            valor: dinero(pesos.teDebenMenores),
            nota: switch ((pesos.teDebenMenores, p.teDebenAtrasadoMenores)) {
              (0, _) => 'Nadie te debe',
              (_, 0) => 'nada atrasado',
              (_, final a) => '${dinero(a)} ya atrasado',
            },
            grande: true,
          ),
          Vidrio(
            'Debes',
            key: const Key('resumen-debes'),
            valor: dinero(pesos.debesMenores),
            nota: pesos.deudas == 0
                ? 'Sin deudas'
                : '${cuantos(pesos.deudas, 'deuda', 'deudas')} · '
                      '${atrasoDeDeudas == 0 ? 'al corriente' : cuantos(atrasoDeDeudas, 'pago atrasado', 'pagos atrasados')}',
            grande: true,
          ),
        ),
      ],
    );

    final viene = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        const RotuloClaro('Los próximos 30 días'),
        _dos(
          Vidrio(
            'Entra',
            valor: dinero(p.entraMenores),
            nota: p.cobros == 0 ? 'ningún cobro' : 'de ${cuantos(p.cobros, 'cobro', 'cobros')}',
            grande: true,
          ),
          Vidrio(
            'Sale',
            valor: dinero(p.saleMenores),
            nota: p.pagos == 0
                ? 'ningún pago'
                : 'de ${cuantos(p.pagos, 'pago', 'pagos')}',
            grande: true,
          ),
        ),
        Vidrio(
          'Quedarías con',
          key: const Key('resumen-quedarias'),
          valor: dinero(p.terminaMenores),
          nota: 'el ${diaEnPalabras(p.hasta)} · ${_comoBaja(p)}',
          grande: true,
        ),
        const AvisoDeLaNomina(textoDeLaNomina),
      ],
    );

    return PortadaAzul(
      key: const Key('resumen-portada'),
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth < 860
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.xl,
                children: [hoy, viene],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xxxl,
                children: [Expanded(child: hoy), Expanded(child: viene)],
              ),
      ),
    );
  }

  static Widget _dos(Widget a, Widget b) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [Expanded(child: a), Expanded(child: b)],
    ),
  );

  String _comoBaja(Planeacion p) {
    String dinero(int m) => importeEnPantalla(m, p.moneda);

    // RONDA 17-DIC: si lo más bajo es con lo que terminas, «antes pasas por» repetía el mismo
    // número. Entonces se dice desde cuándo estarías en negativo.
    if (p.primerNegativo case final n?) {
      return p.masBajo.quedaMenores == p.terminaMenores
          ? 'en negativo desde el ${diaEnPalabras(n.dia)}'
          : 'antes pasas por ${dinero(p.masBajo.quedaMenores)}';
    }
    if (p.nuncaBaja) return 'nunca bajas de lo que tienes hoy';

    return 'lo más bajo: ${dinero(p.masBajo.quedaMenores)} el ${diaEnPalabras(p.masBajo.dia)}';
  }

  // -------------------------------------------------------------------------
  // Los avisos: nada inventado, todo sale de lo de arriba
  // -------------------------------------------------------------------------

  List<Widget> _avisos(ResumenDeMoneda pesos) {
    final p = pesos.proximos30;
    String dinero(int m) => importeEnPantalla(m, p.moneda);

    return [
      if (p.primerNegativo case final n?)
        AvisoDeDinero(
          key: const Key('resumen-aviso-negativo'),
          tono: TonoDelAviso.rojo,
          titulo: 'Te quedarías en negativo el ${diaEnPalabras(n.dia)}: ${dinero(n.quedaMenores)}',
          detalle: _porQueNegativo(p, n.dia),
          accion: 'Ver en Planeación',
          alPulsar: widget.alVerPlaneacion,
        ),
      if (p.debesAtrasado case final atrasados when atrasados.isNotEmpty)
        AvisoDeDinero(
          key: const Key('resumen-aviso-deudas'),
          tono: TonoDelAviso.ambar,
          titulo: atrasados.length == 1
              ? '1 pago atrasado'
              : '${atrasados.length} pagos atrasados',
          detalle: atrasados.length == 1
              ? '${atrasados.single.nombre} · ${dinero(atrasados.single.menores)} · tocaba el '
                    '${diaEnPalabras(atrasados.single.vencio)}'
              : '${_nombres(atrasados)} · ${dinero(p.debesAtrasadoMenores)}',
          accion: atrasados.length == 1 ? 'Registrar pago' : 'Ver tus deudas',
          alPulsar: switch (atrasados) {
            [final a] when a.origen == OrigenEnPlaneacion.deuda => () => widget.alAbrirDeuda(a.id),
            [final a] when a.origen == OrigenEnPlaneacion.nomina && widget.alAbrirNomina != null =>
              () => widget.alAbrirNomina!(a.id),
            _ => widget.alVerDeudas,
          },
        ),
      if (p.teDebenAtrasado case final atrasados when atrasados.isNotEmpty)
        AvisoDeDinero(
          key: const Key('resumen-aviso-cobros'),
          tono: TonoDelAviso.ambar,
          titulo: switch ((atrasados.length, atrasados.every((a) => a.prometido == null))) {
            (1, true) => '1 cobro atrasado sin promesa de pago',
            (final n, true) => '$n cobros atrasados sin promesa de pago',
            (1, false) => '1 cobro atrasado',
            (final n, false) => '$n cobros atrasados',
          },
          detalle: '${_nombres(atrasados)} · ${dinero(p.teDebenAtrasadoMenores)}',
          accion: 'Poner promesa',
          alPulsar: widget.alVerPlaneacion,
        ),
    ];
  }

  static String _nombres(List<Atrasado> atrasados) {
    final nombres = {for (final a in atrasados) a.nombre}.toList();

    return switch (nombres.length) {
      1 => nombres.single,
      2 => '${nombres.first} y ${nombres.last}',
      3 => '${nombres[0]}, ${nombres[1]} y ${nombres[2]}',
      _ => '${nombres[0]}, ${nombres[1]} y ${nombres.length - 2} más',
    };
  }

  /// «Para ese día salen $69,900.00 en pagos y el cobro de Plaza Norte entra hasta
  /// el 8 de enero.»
  static String _porQueNegativo(Planeacion p, DiaDeNegocio dia) {
    final sale = [
      for (final r in p.renglones)
        if (!r.esCobro && r.dia.diasDesde(dia) <= 0) -r.menores,
    ].fold(0, (s, m) => s + m);
    final despues = p.renglones.where((r) => r.esCobro && r.dia.diasDesde(dia) > 0).firstOrNull;

    return [
      'Para ese día salen ${importeEnPantalla(sale, p.moneda)} en pagos',
      if (despues != null)
        ' y el cobro de ${despues.nombre} entra hasta el ${diaEnPalabras(despues.dia)}',
      '.',
    ].join();
  }

  // -------------------------------------------------------------------------
  // El mes
  // -------------------------------------------------------------------------

  Widget _elMes(ResumenDeFinanzas r) {
    final colors = context.colors;
    final m = r.enPesos.mes;
    final moneda = r.enPesos.moneda;
    String dinero(int x) => importeEnPantalla(x, moneda);
    final esteMes = DiaDeNegocio(r.hoy.anio, r.hoy.mes, 1);
    final anterior = DiaDeNegocio.deFechaLocal(DateTime(r.hoy.anio, r.hoy.mes - 1));
    final muda = AppTypography.body.copyWith(color: colors.textMuted);

    Widget cifra(String que, String valor, String nota, Color? color, Key key) => Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(que, style: muda),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            valor,
            style: AppTypography.heading1.copyWith(
              fontSize: 30,
              color: color,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
        ),
        Text(nota, style: AppTypography.caption.copyWith(color: colors.textMuted)),
      ],
    );

    final porcentaje = m.porcentajeQueQuedo;
    final cifras = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.lg,
      children: [
        Expanded(
          child: cifra(
            'Entró',
            dinero(m.entroMenores),
            'cobranza y otros ingresos',
            colors.success,
            const Key('resumen-entro'),
          ),
        ),
        Expanded(
          child: cifra(
            'Gastaste',
            dinero(m.gastasteMenores),
            'sin lo que bajó tus deudas',
            null,
            const Key('resumen-gastaste'),
          ),
        ),
        Expanded(
          child: cifra(
            'Te quedó',
            dinero(m.tequedoMenores),
            porcentaje == null ? '—' : '$porcentaje % de lo que entró',
            m.tequedoMenores < 0 ? colors.error : colors.accentText,
            const Key('resumen-te-quedo'),
          ),
        ),
      ],
    );

    final enQueSeFue = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _rotulo('En qué se fue'),
        if (m.enQueSeFue.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text('No hubo gastos este mes.', style: muda),
          )
        else
          BarrasDelMes(
            moneda: moneda,
            partes: [
              for (final g in m.enQueSeFue)
                (
                  nombre: g.intereses
                      ? 'Intereses y comisiones'
                      : g.nombre ?? 'Sin categoría',
                  menores: g.menores,
                ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: widget.alVerCategorias,
            child: const Text('Ver Categorías'),
          ),
        ),
      ],
    );

    Widget comoSePago(IconData icono, String que, String nota, int menores, Key key) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          IconoDeDinero(icono, tono: TonoDeDinero.azul, redondo: true),
          // RONDA 17-DIC: la nota baja de renglón como en la imagen aprobada; no se corta.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(que, style: AppTypography.bodyStrong),
                Text(nota, style: AppTypography.caption.copyWith(color: colors.textMuted)),
              ],
            ),
          ),
          Text(
            dinero(menores),
            style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
          ),
        ],
      ),
    );

    final pago = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _rotulo('Cómo se pagó'),
        comoSePago(
          Icons.account_balance_outlined,
          'De tus cuentas',
          'transferencias y efectivo',
          m.deCuentasMenores,
          const Key('resumen-de-cuentas'),
        ),
        Divider(color: colors.borderSubtle),
        comoSePago(
          Icons.credit_card,
          'Con tarjeta',
          'sale de tus cuentas al pagarla',
          m.conTarjetaMenores,
          const Key('resumen-con-tarjeta'),
        ),
        if (m.bajasteMenores > 0) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            key: const Key('resumen-bajaste'),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.accentSoftBg.withValues(alpha: 0.6),
              borderRadius: const BorderRadius.all(Radius.circular(14)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Bajaste tus deudas', style: AppTypography.bodyStrong),
                    ),
                    Text(
                      dinero(m.bajasteMenores),
                      style: AppTypography.bodyStrong.copyWith(
                        fontFeatures: AppTypography.dataFeatures,
                      ),
                    ),
                  ],
                ),
                Text(
                  'Salió de tus cuentas, pero no es gasto: es lo que dejaste de deber.',
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    final titulo = '${conMayuscula(mesCompleto(m.mes))}${m.mes.anio == r.hoy.anio ? '' : ' ${m.mes.anio}'}';

    return TarjetaConTitulo(
      key: const Key('resumen-el-mes'),
      titulo: titulo,
      subtitulo: 'Lo que entró y lo que gastaste en el mes',
      derecha: Segmentos(
        children: [
          Segmento(
            key: const Key('resumen-este-mes'),
            texto: 'Este mes',
            marcado: m.mes == esteMes,
            alPulsar: () => _verMes(null),
          ),
          Segmento(
            key: const Key('resumen-mes-anterior'),
            texto: 'Mes anterior',
            marcado: m.mes == anterior,
            alPulsar: () => _verMes(anterior),
          ),
          Segmento(
            key: const Key('resumen-elegir-mes'),
            texto: 'Elegir mes',
            marcado: m.mes != esteMes && m.mes != anterior,
            alPulsar: () => _elegirMes(r.hoy),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cifras,
          Divider(height: AppSpacing.xxl, color: colors.borderSubtle),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 620
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.lg,
                    children: [enQueSeFue, pago],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.xl,
                    children: [
                      Expanded(flex: 3, child: enQueSeFue),
                      Expanded(flex: 2, child: pago),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _rotulo(String texto) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Text(
      texto.toUpperCase(),
      style: AppTypography.label.copyWith(color: context.colors.textMuted, letterSpacing: 1.1),
    ),
  );

  // -------------------------------------------------------------------------
  // A la derecha
  // -------------------------------------------------------------------------

  Widget _cuentas(ResumenDeMoneda pesos) => TarjetaConTitulo(
    key: const Key('resumen-cuentas'),
    titulo: 'Tus cuentas',
    enlace: 'Bancos y efectivo',
    alPulsarEnlace: widget.alVerCuentas,
    child: pesos.cuentas.isEmpty
        ? Text(
            'Todavía no tienes cuentas con saldo. Ábrelas en Bancos y efectivo.',
            style: AppTypography.body.copyWith(color: context.colors.textMuted),
          )
        : Column(
            children: [
              for (final (i, c) in pesos.cuentas.indexed) ...[
                if (i > 0) Divider(color: context.colors.borderSubtle),
                InkWell(
                  key: Key('resumen-cuenta-${c.id}'),
                  onTap: c.id == null ? null : () => widget.alAbrirCuenta(c.id!),
                  borderRadius: AppRadius.mdRadius,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                    child: Row(
                      spacing: AppSpacing.md,
                      children: [
                        IconoDeDinero(
                          c.esCaja ? Icons.payments_outlined : Icons.account_balance_outlined,
                          tono: TonoDeDinero.azul,
                          redondo: true,
                        ),
                        Expanded(
                          child: DosRenglones(
                            c.nombre,
                            c.esCaja
                                ? 'Efectivo'
                                : [
                                    if (c.banco case final b?) b,
                                    if (c.ultimosCuatro case final u?) '•• $u',
                                  ].join(' '),
                            estilo: AppTypography.bodyStrong,
                          ),
                        ),
                        Text(
                          importeEnPantalla(c.saldoMenores, c.moneda),
                          style: AppTypography.bodyStrong.copyWith(
                            fontFeatures: AppTypography.dataFeatures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
  );

  Widget _loQueViene(ResumenDeMoneda pesos) {
    final p = pesos.proximos30;

    return TarjetaConTitulo(
      key: const Key('resumen-lo-que-viene'),
      titulo: 'Lo que viene',
      enlace: 'Ver Planeación',
      alPulsarEnlace: widget.alVerPlaneacion,
      child: p.renglones.isEmpty
          ? Text(
              'Nada en los próximos 30 días.',
              style: AppTypography.body.copyWith(color: context.colors.textMuted),
            )
          : Column(
              children: [
                for (final (i, x) in p.renglones.take(4).indexed) ...[
                  if (i > 0) Divider(color: context.colors.borderSubtle),
                  RenglonQueViene(
                    x,
                    moneda: p.moneda,
                    alPulsar: () => switch (x.origen) {
                      OrigenEnPlaneacion.cobro => widget.alAbrirCobro(x.id),
                      OrigenEnPlaneacion.evento => widget.alAbrirEvento?.call(x.id),
                      OrigenEnPlaneacion.nomina => widget.alAbrirNomina?.call(x.id),
                      OrigenEnPlaneacion.deuda => widget.alAbrirDeuda(x.id),
                    },
                  ),
                ],
              ],
            ),
    );
  }
}

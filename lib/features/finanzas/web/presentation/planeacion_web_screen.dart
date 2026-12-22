import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/planeacion.dart';
import 'dialogos_de_cuenta.dart';
import 'dialogos_de_pago_de_deuda.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';
import 'piezas_de_planeacion.dart';

/// **PLANEACIÓN** (Finanzas 3): «¿Me va a alcanzar?». Empieza hoy con lo que tienes y, día por
/// día, suma lo que entra y resta lo que sale. **Sólo lo que ya existe**: lo atrasado va
/// aparte, nunca en una fecha inventada.
class PlaneacionWebScreen extends StatefulWidget {
  const PlaneacionWebScreen({
    required this.repositorio,
    required this.cuentasPorCobrar,
    required this.empresaId,
    required this.puedePrometer,
    required this.puedePagarDeudas,
    required this.guardia,
    required this.alAbrirCobro,
    required this.alAbrirDeuda,
    this.alAbrirEvento,
    this.alAbrirNomina,
    this.elegir = elegirArchivo,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final CuentasPorCobrarRepositorioHttp cuentasPorCobrar;
  final String empresaId;

  /// El permiso de Cuentas por cobrar para anotar una promesa de pago.
  final bool puedePrometer;

  /// El de registrar el pago de una deuda.
  final bool puedePagarDeudas;

  final GuardiaDeSalida guardia;
  final ValueChanged<String> alAbrirCobro;
  final ValueChanged<String> alAbrirDeuda;

  /// 12C · lo que debe un evento lleva a su ficha.
  final ValueChanged<String>? alAbrirEvento;

  /// Lo que falta pagar de una nómina lleva a ella.
  final ValueChanged<String>? alAbrirNomina;

  final SelectorDeArchivo elegir;

  @override
  State<PlaneacionWebScreen> createState() => _PlaneacionState();
}

class _PlaneacionState extends State<PlaneacionWebScreen> {
  PlaneacionConMonedas? _leida;
  Failure? _fallo;
  PlazoDePlaneacion _plazo = PlazoDePlaneacion.treinta;
  String _moneda = 'MXN';
  DiaDeNegocio? _elegido;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(PlaneacionWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _leida = null;
      _moneda = 'MXN';
      _elegido = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final (empresaId, plazo, moneda) = (widget.empresaId, _plazo, _moneda);

    setState(() => _fallo = null);

    final leida = await widget.repositorio.planeacion(
      empresaId: empresaId,
      plazo: plazo,
      moneda: moneda,
    );

    if (!mounted || empresaId != widget.empresaId || plazo != _plazo || moneda != _moneda) {
      return;
    }

    setState(
      () => leida.when(
        ok: (l) {
          _leida = l;
          final p = l.planeacion;

          // EL DÍA ELEGIDO SE QUEDA si sigue a la vista; si no, el primero en que pasa algo.
          if (_elegido case final e? when e.diasDesde(p.hasta) <= 0) return;
          _elegido = p.renglones.firstOrNull?.dia ?? p.hoy;
        },
        failure: (f) => _fallo = f,
      ),
    );
  }

  void _verPlazo(PlazoDePlaneacion plazo) {
    setState(() => _plazo = plazo);
    _cargar();
  }

  void _verMoneda(String moneda) {
    setState(() {
      _moneda = moneda;
      _elegido = null;
    });
    _cargar();
  }

  Future<void> _prometer(Atrasado cobro) async {
    final leida = await widget.cuentasPorCobrar.ver(
      empresaId: widget.empresaId,
      cuentaId: cobro.id,
    );

    if (!mounted) return;

    final cuenta = leida.when(ok: (d) => d.cuenta, failure: (_) => null);

    if (cuenta == null) {
      RisegFeedback.showError(context, 'No se pudo abrir la cuenta de ${cobro.nombre}.');
      return;
    }

    final hecho = await mostrarActoDeCuenta(
      context,
      ActoDeCuenta.promesa,
      repositorio: widget.cuentasPorCobrar,
      empresaId: widget.empresaId,
      cuenta: cuenta,
      guardia: widget.guardia,
    );

    if (!mounted) return;
    if (hecho != null) RisegFeedback.showSuccess(context, hecho);

    await _cargar();
  }

  Future<void> _pagar(Atrasado pago) async {
    final leida = await widget.repositorio.deuda(empresaId: widget.empresaId, deudaId: pago.id);

    if (!mounted) return;

    final deuda = leida.when(ok: (d) => d.deuda, failure: (_) => null);

    if (deuda == null) {
      RisegFeedback.showError(context, 'No se pudo abrir ${pago.nombre}.');
      return;
    }

    final pagado = await mostrarPagarDeuda(
      context,
      donde: (
        repositorio: widget.repositorio,
        empresaId: widget.empresaId,
        guardia: widget.guardia,
      ),
      deuda: deuda,
      elegir: widget.elegir,
    );

    if (!mounted) return;
    if (pagado != null) decirQueSePago(context, pagado);

    await _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_leida, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo leer tu planeación',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final l?, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            _portada(l.planeacion),
            _barra(l),
            _dosColumnas(
              izquierda: [_grafica(l.planeacion)],
              derecha: [_elDia(l.planeacion)],
              ancha: 3,
              angosta: 2,
            ),
            _dosColumnas(
              izquierda: [_semanas(l.planeacion), _todo(l.planeacion)],
              derecha: [
                _teDeben(l.planeacion),
                _debes(l.planeacion),
                _queCuenta(),
              ],
              ancha: 5,
              angosta: 4,
            ),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _dosColumnas({
    required List<Widget> izquierda,
    required List<Widget> derecha,
    required int ancha,
    required int angosta,
  }) => LayoutBuilder(
    builder: (context, caja) {
      Widget columna(List<Widget> hijos) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: hijos,
      );

      return caja.maxWidth < 1000
          ? columna([...izquierda, ...derecha])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                Expanded(flex: ancha, child: columna(izquierda)),
                Expanded(flex: angosta, child: columna(derecha)),
              ],
            );
    },
  );

  String _dinero(Planeacion p, int menores) => importeEnPantalla(menores, p.moneda);

  // -------------------------------------------------------------------------
  // La portada
  // -------------------------------------------------------------------------

  Widget _portada(Planeacion p) {
    final hoy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RotuloClaro('Hoy tienes'),
        DineroEnGrande(p.empiezaMenores, moneda: p.moneda, tamano: 52),
        TextoClaro(
          '${switch (p.cuentas) {
            0 => 'sin cuentas con saldo',
            1 => 'en 1 cuenta',
            _ => 'en ${p.cuentas} cuentas',
          }} · ${p.moneda == 'MXN' ? 'pesos' : p.moneda}',
        ),
        const SizedBox(height: AppSpacing.lg),
        const AvisoDeLaNomina(
          'Cuenta los cobros emitidos y de eventos, los pagos de deudas y las nóminas por '
          'pagar.',
        ),
      ],
    );

    final bajo = p.masBajo;
    final cuatro = Column(
      spacing: AppSpacing.sm,
      children: [
        _dos(
          Vidrio(
            'En ${p.dias} días tendrías',
            key: const Key('planeacion-tendrias'),
            valor: _dinero(p, p.terminaMenores),
            nota: 'el ${diaConSemana(p.hasta)}',
            grande: true,
          ),
          Vidrio(
            'Punto más bajo',
            key: const Key('planeacion-mas-bajo'),
            valor: _dinero(p, bajo.quedaMenores),
            nota: switch ((bajo.dia == p.hoy, p.nuncaBaja)) {
              (true, true) => 'hoy: nunca bajas de aquí',
              (_, _) when bajo.quedaMenores < 0 => 'el ${diaEnPalabras(bajo.dia)}: en negativo',
              _ => 'el ${diaEnPalabras(bajo.dia)}',
            },
            grande: true,
          ),
        ),
        _dos(
          Vidrio(
            'Entra',
            valor: _dinero(p, p.entraMenores),
            nota: p.cobros == 0 ? 'ningún cobro' : 'de ${cuantos(p.cobros, 'cobro', 'cobros')}',
            grande: true,
          ),
          Vidrio(
            'Sale',
            valor: _dinero(p, p.saleMenores),
            nota: p.pagos == 0
                ? 'ningún pago'
                : 'de ${cuantos(p.pagos, 'pago', 'pagos')}',
            grande: true,
          ),
        ),
      ],
    );

    return PortadaAzul(
      key: const Key('planeacion-portada'),
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth < 860
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.xl,
                children: [hoy, cuatro],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xxxl,
                children: [Expanded(child: hoy), Expanded(child: cuatro)],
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

  Widget _barra(PlaneacionConMonedas l) => Wrap(
    spacing: AppSpacing.md,
    runSpacing: AppSpacing.sm,
    crossAxisAlignment: WrapCrossAlignment.center,
    alignment: WrapAlignment.spaceBetween,
    children: [
      Wrap(
        spacing: AppSpacing.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Segmentos(
            children: [
              for (final plazo in PlazoDePlaneacion.values)
                Segmento(
                  key: Key('planeacion-${plazo.dias}'),
                  texto: plazo.nombre,
                  marcado: plazo == _plazo,
                  alPulsar: () => _verPlazo(plazo),
                ),
            ],
          ),
          if (l.monedas.length > 1)
            SizedBox(
              width: 200,
              child: RisegSelect<String>(
                key: const Key('planeacion-moneda'),
                label: 'Moneda',
                value: _moneda,
                items: [
                  for (final m in l.monedas)
                    RisegSelectItem(value: m, label: m == 'MXN' ? 'Pesos (MXN)' : m),
                ],
                onChanged: (m) {
                  if (m != null) _verMoneda(m);
                },
              ),
            ),
        ],
      ),
      Text(
        'Toca un día para ver qué entra y qué sale',
        style: AppTypography.body.copyWith(color: context.colors.textMuted),
      ),
    ],
  );

  // -------------------------------------------------------------------------
  // La gráfica y el día elegido
  // -------------------------------------------------------------------------

  Widget _grafica(Planeacion p) => TarjetaConTitulo(
    key: const Key('planeacion-grafica'),
    titulo: 'Cuánto vas a tener, día por día',
    child: GraficaDePlaneacion(
      planeacion: p,
      elegido: _elegido,
      alElegir: (d) => setState(() => _elegido = d),
    ),
  );

  Widget _elDia(Planeacion p) {
    final dia = _elegido ?? p.hoy;
    final suyos = p.delDia(dia);
    final entra = [for (final r in suyos) if (r.menores > 0) r];
    final sale = [for (final r in suyos) if (r.menores < 0) r];
    final queda = p.serie.where((d) => d.dia == dia).firstOrNull?.quedaMenores ?? p.empiezaMenores;
    final colors = context.colors;

    Widget lado(String que, List<RenglonDePlaneacion> renglones, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          renglones.isEmpty
              ? que.toUpperCase()
              : '${que.toUpperCase()} · ${_dinero(p, renglones.fold(0, (s, r) => s + r.menores.abs()))}',
          style: AppTypography.label.copyWith(color: color, letterSpacing: 1.1),
        ),
        Divider(color: colors.borderSubtle),
        if (renglones.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text('Nada ese día.', style: AppTypography.body.copyWith(color: colors.textMuted)),
          ),
        for (final r in renglones)
          RenglonQueViene(r, moneda: p.moneda, alPulsar: () => _abrir(r)),
      ],
    );

    return TarjetaConTitulo(
      key: const Key('planeacion-el-dia'),
      titulo: conMayuscula(diaConSemana(dia)),
      subtitulo: 'Quedas en ${_dinero(p, queda)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          lado('Entra', entra, colors.success),
          lado('Sale', sale, colors.textMuted),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.accentSoftBg.withValues(alpha: 0.5),
              borderRadius: const BorderRadius.all(Radius.circular(14)),
            ),
            child: Column(
              spacing: AppSpacing.xs,
              children: [
                _renglonDeTotal('Empiezas el día con', _dinero(p, p.empiezaElDia(dia))),
                _renglonDeTotal('Terminas con', _dinero(p, queda), alerta: queda < 0),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _renglonDeTotal(String que, String valor, {bool alerta = false}) => Row(
    children: [
      Expanded(child: Text(que)),
      Text(
        valor,
        style: AppTypography.bodyStrong.copyWith(
          color: alerta ? context.colors.error : null,
          fontFeatures: AppTypography.dataFeatures,
        ),
      ),
    ],
  );

  void _abrir(RenglonDePlaneacion r) => _abrirOrigen(r.origen, r.id);

  void _abrirOrigen(OrigenEnPlaneacion origen, String id) => switch (origen) {
    OrigenEnPlaneacion.cobro => widget.alAbrirCobro(id),
    OrigenEnPlaneacion.evento => widget.alAbrirEvento?.call(id),
    OrigenEnPlaneacion.nomina => widget.alAbrirNomina?.call(id),
    OrigenEnPlaneacion.deuda => widget.alAbrirDeuda(id),
  };

  // -------------------------------------------------------------------------
  // Semana por semana y todo lo que viene
  // -------------------------------------------------------------------------

  Widget _semanas(Planeacion p) {
    final colors = context.colors;
    final encabezado = AppTypography.label.copyWith(color: colors.textMuted, letterSpacing: 1.1);
    final dato = AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures);

    Widget celda(Widget hijo, {bool derecha = true}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.xs),
      child: Align(alignment: derecha ? Alignment.centerRight : Alignment.centerLeft, child: hijo),
    );

    Widget importe(int menores, {Color? color}) => Text(
      menores == 0 ? '—' : _dinero(p, menores),
      style: dato.copyWith(color: menores == 0 ? colors.textMuted : color),
    );

    return TarjetaConTitulo(
      key: const Key('planeacion-semanas'),
      titulo: 'Semana por semana',
      subtitulo: 'Del ${diaConSemana(p.hoy)} al ${diaConSemana(p.hasta)}',
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(3),
          1: FlexColumnWidth(3),
          2: FlexColumnWidth(3),
          3: FlexColumnWidth(3),
        },
        border: TableBorder(horizontalInside: BorderSide(color: colors.borderSubtle)),
        children: [
          TableRow(
            children: [
              celda(Text('SEMANA', style: encabezado), derecha: false),
              celda(Text('ENTRA', style: encabezado)),
              celda(Text('SALE', style: encabezado)),
              celda(Text('TERMINAS CON', style: encabezado)),
            ],
          ),
          for (final s in p.semanas)
            TableRow(
              key: ValueKey('planeacion-semana-${s.desde.enTexto}'),
              children: [
                celda(Text(rangoCorto(s.desde, s.hasta), style: AppTypography.bodyStrong), derecha: false),
                celda(importe(s.entraMenores, color: colors.success)),
                celda(importe(s.saleMenores)),
                celda(
                  Text(
                    _dinero(p, s.terminaMenores),
                    style: dato.copyWith(color: s.terminaMenores < 0 ? colors.error : null),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _todo(Planeacion p) => TarjetaConTitulo(
    key: const Key('planeacion-todo'),
    titulo: 'Todo lo que viene',
    subtitulo: '${cuantos(p.renglones.length, 'movimiento', 'movimientos')} en ${p.dias} días',
    child: p.renglones.isEmpty
        ? Text(
            'Nada por ahora: ni cobros ni pagos en estos días.',
            style: AppTypography.body.copyWith(color: context.colors.textMuted),
          )
        : Column(
            children: [
              for (final (i, r) in p.renglones.indexed) ...[
                if (i > 0) Divider(color: context.colors.borderSubtle),
                RenglonQueViene(r, moneda: p.moneda, alPulsar: () => _abrir(r)),
              ],
            ],
          ),
  );

  // -------------------------------------------------------------------------
  // Lo atrasado, aparte
  // -------------------------------------------------------------------------

  Widget _teDeben(Planeacion p) {
    final colors = context.colors;
    final atrasados = p.teDebenAtrasado;

    return TarjetaConTitulo(
      key: const Key('planeacion-te-deben'),
      titulo: 'Te deben, ya atrasado',
      subtitulo: 'No entra en la línea hasta que tenga promesa de pago',
      borde: atrasados.isEmpty ? null : colors.warning.withValues(alpha: 0.5),
      derecha: atrasados.isEmpty
          ? null
          : Text(
              _dinero(p, p.teDebenAtrasadoMenores),
              style: AppTypography.heading2.copyWith(fontFeatures: AppTypography.dataFeatures),
            ),
      child: atrasados.isEmpty
          ? _nadaAtrasado('Nadie te debe nada atrasado.')
          : Column(
              children: [
                for (final (i, a) in atrasados.indexed) ...[
                  if (i > 0) Divider(color: colors.borderSubtle),
                  _atrasado(
                    p,
                    a,
                    detalle: [
                      a.folio,
                      'venció el ${diaEnPalabras(a.vencio)}',
                      if (a.prometido case final x?) 'prometió el ${diaEnPalabras(x)}',
                      'hace ${cuantos(a.diasDeAtraso, 'día', 'días')}',
                    ].join(' · '),
                    // A un evento no se le pone promesa: se cobra desde su ficha.
                    boton: widget.puedePrometer && a.origen == OrigenEnPlaneacion.cobro
                        ? RisegButton(
                            key: Key('planeacion-prometer-${a.id}'),
                            label: a.prometido == null
                                ? 'Poner promesa de pago'
                                : 'Cambiar la promesa',
                            variant: RisegButtonVariant.secondary,
                            onPressed: () => _prometer(a),
                          )
                        : null,
                    alPulsar: () => _abrirOrigen(a.origen, a.id),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _debes(Planeacion p) {
    final colors = context.colors;
    final atrasados = p.debesAtrasado;

    return TarjetaConTitulo(
      key: const Key('planeacion-debes'),
      titulo: 'Debes, ya atrasado',
      borde: atrasados.isEmpty ? null : colors.warning.withValues(alpha: 0.5),
      derecha: atrasados.isEmpty
          ? null
          : Text(
              _dinero(p, p.debesAtrasadoMenores),
              style: AppTypography.heading2.copyWith(fontFeatures: AppTypography.dataFeatures),
            ),
      child: atrasados.isEmpty
          ? _nadaAtrasado('Ningún pago atrasado.')
          : Column(
              children: [
                for (final (i, a) in atrasados.indexed) ...[
                  if (i > 0) Divider(color: colors.borderSubtle),
                  _atrasado(
                    p,
                    a,
                    detalle:
                        '${a.folio} · tocaba el ${diaEnPalabras(a.vencio)} · '
                        'hace ${cuantos(a.diasDeAtraso, 'día', 'días')}',
                    // Una nómina atrasada se paga desde la nómina, no aquí.
                    boton: widget.puedePagarDeudas && a.origen == OrigenEnPlaneacion.deuda
                        ? RisegButton(
                            key: Key('planeacion-pagar-${a.id}'),
                            label: 'Registrar pago',
                            variant: RisegButtonVariant.secondary,
                            onPressed: () => _pagar(a),
                          )
                        : null,
                    alPulsar: () => _abrirOrigen(a.origen, a.id),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _atrasado(
    Planeacion p,
    Atrasado a, {
    required String detalle,
    required Widget? boton,
    required VoidCallback alPulsar,
  }) => InkWell(
    key: Key('planeacion-atrasado-${a.id}'),
    onTap: alPulsar,
    borderRadius: AppRadius.mdRadius,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          const IconoDeDinero(Icons.schedule, tono: TonoDeDinero.naranja, redondo: true),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                DosRenglones(a.nombre, detalle, estilo: AppTypography.bodyStrong),
                if (boton != null) boton,
              ],
            ),
          ),
          Text(
            _dinero(p, a.menores),
            style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
          ),
        ],
      ),
    ),
  );

  Widget _nadaAtrasado(String texto) => Row(
    spacing: AppSpacing.sm,
    children: [
      Icon(Icons.check_circle_outline, color: context.colors.success),
      Expanded(child: Text(texto)),
    ],
  );

  Widget _queCuenta() => Container(
    key: const Key('planeacion-nomina'),
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: context.colors.infoBg,
      borderRadius: const BorderRadius.all(Radius.circular(18)),
      border: Border.all(color: context.colors.info.withValues(alpha: 0.3)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.md,
      children: [
        Icon(Icons.info_outline, color: context.colors.info),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Qué cuenta la Planeación', style: AppTypography.bodyStrong),
              Text(
                'Sólo lo que ya está en SEVENTRA: cobros emitidos, cobros de eventos, pagos de '
                'deudas y la nómina por pagar. Lo que no se ha registrado no se ve aquí.',
                style: AppTypography.body.copyWith(color: context.colors.textMuted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

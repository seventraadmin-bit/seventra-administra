import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/deudas.dart';
import '../modelos/finanzas.dart';
import 'archivos_e_historial.dart';
import 'deudas_web_screen.dart' show PermisosDeDeudas, accionesDeLaDeuda;
import 'dialogos_de_deuda.dart';
import 'dialogos_de_pago_de_deuda.dart';
import 'piezas_de_deudas.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// **UNA DEUDA** (Finanzas 2): cuánto se debe, cuándo se paga y todo lo que le ha pasado, con
/// cuánto quedó después de cada cosa. Sus pagos se corrigen y se cancelan aquí.
class DeudaWebScreen extends StatefulWidget {
  const DeudaWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.deudaId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirMovimiento,
    this.elegir = elegirArchivo,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final String empresaId;
  final String deudaId;
  final PermisosDeDeudas permisos;
  final GuardiaDeSalida guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Todo lo de una deuda es un egreso: ahí está su comprobante.
  final ValueChanged<String> alAbrirMovimiento;
  final SelectorDeArchivo elegir;

  @override
  State<DeudaWebScreen> createState() => _DeudaState();
}

class _DeudaState extends State<DeudaWebScreen> {
  DetalleDeDeuda? _detalle;
  Failure? _fallo;
  bool _cancelados = false;
  int _vuelta = 0;

  DondeFinanzas get _donde => (
    repositorio: widget.repositorio,
    empresaId: widget.empresaId,
    guardia: widget.guardia,
  );

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(DeudaWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.deudaId != widget.deudaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.deudaId;

    setState(() => _fallo = null);

    final leida = await widget.repositorio.deuda(empresaId: widget.empresaId, deudaId: id);

    if (!mounted || id != widget.deudaId) return;

    leida.when(
      ok: (d) {
        setState(() {
          _detalle = d;
          _vuelta++;
        });
        widget.alConocerElNombre(id, d.deuda.nombre);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  // =========================================================================
  // Lo que se hace
  // =========================================================================

  Future<void> _pagar({Movimiento? corrige}) async {
    final pagado = await mostrarPagarDeuda(
      context,
      donde: _donde,
      deuda: _detalle!.deuda,
      elegir: widget.elegir,
      corrige: corrige,
    );

    if (!mounted) return;
    if (pagado != null) {
      corrige == null
          ? decirQueSePago(context, pagado)
          : RisegFeedback.showSuccess(context, 'El pago ${corrige.folio} quedó corregido.');
    }

    // TAMBIÉN SI SE SALIÓ: pudo rechazarse porque alguien más la movió.
    await _cargar();
  }

  Future<void> _intereses({Movimiento? corrige}) async {
    final hecho = await mostrarAgregarIntereses(
      context,
      donde: _donde,
      deuda: _detalle!.deuda,
      corrige: corrige,
    );

    if (!mounted) return;
    if (hecho != null) {
      RisegFeedback.showSuccess(
        context,
        corrige == null
            ? 'Se agregaron como ${hecho.movimiento.folio}.'
            : '${corrige.folio} quedó corregido.',
      );
    }

    await _cargar();
  }

  Future<void> _cancelarMovimiento(Movimiento m) async {
    final hecho = await mostrarCancelarEnLaDeuda(context, donde: _donde, movimiento: m);

    if (!mounted) return;
    if (hecho != null) {
      RisegFeedback.showSuccess(context, '${m.folio} se canceló. Quedó en la pestaña Cancelados.');
    }

    await _cargar();
  }

  Future<void> _corregir() async {
    final quedo = await mostrarCorregirDeuda(context, donde: _donde, deuda: _detalle!.deuda);

    if (!mounted) return;
    if (quedo != null) RisegFeedback.showSuccess(context, 'Los datos quedaron corregidos.');

    await _cargar();
  }

  Future<void> _cancelar() async {
    final quedo = await mostrarCancelarDeuda(context, donde: _donde, deuda: _detalle!.deuda);

    if (!mounted) return;
    if (quedo != null) RisegFeedback.showSuccess(context, '${quedo.nombre} pasó a Canceladas.');

    await _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_detalle, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo abrir la deuda',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Ya no está en esta empresa.'
            : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Deudas y crédito', onPressed: widget.alVolver),
      ),
      (final d?, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.alVolver,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Todas las deudas'),
              ),
            ),
            _portada(d),
            if (d.deuda.cancelacion case final x?)
              CajaDeAviso(
                mensaje:
                    '${d.deuda.canceladaPorError ? 'Se canceló porque se registró por error' : 'Ya no se va a pagar'}'
                    ' (${fechaCorta(x.cuando)}): ${x.motivo}',
              ),
            _barra(d),
            _movimientos(d),
            _contrato(d.deuda),
            HistorialDeLoQuePaso(
              key: const Key('deuda-historial'),
              titulo: 'Qué ha pasado con esta deuda',
              leer: () => widget.repositorio.historialDeDeuda(
                empresaId: widget.empresaId,
                deudaId: widget.deudaId,
              ),
              vuelta: (d.deuda.id, d.deuda.version, _vuelta),
            ),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  // =========================================================================
  // La portada
  // =========================================================================

  Widget _botones(Deuda deuda) {
    final acciones = accionesDeLaDeuda(
      deuda,
      widget.permisos,
      alCorregir: _corregir,
      alCancelar: _cancelar,
    );

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        if (acciones.isNotEmpty)
          MenuDePortada(
            key: const Key('deuda-mas'),
            texto: 'Más',
            acciones: acciones,
            contorno: true,
          ),
        if (widget.permisos.pagar && deuda.activa && deuda.saldoMenores > 0)
          BotonDePortada(
            key: const Key('deuda-pagar'),
            texto: 'Registrar pago',
            alPulsar: _pagar,
          ),
      ],
    );
  }

  Widget _portada(DetalleDeDeuda d) {
    final deuda = d.deuda;

    return PortadaAzul(
      key: const Key('deuda-portada'),
      child: LayoutBuilder(
        builder: (context, caja) {
          final angosta = caja.maxWidth < 820;
          final cifras = deuda.esTarjeta ? _cifrasDeTarjeta(d) : _cifrasDeLasDemas(d);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.lg,
            children: [
              if (deuda.esTarjeta && !angosta)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xxxl,
                  children: [
                    _tarjeta(deuda),
                    Expanded(child: cifras),
                  ],
                )
              else ...[
                if (deuda.esTarjeta) Align(alignment: Alignment.centerLeft, child: _tarjeta(deuda)),
                cifras,
              ],
              EnFila(_vidrios(d)),
            ],
          );
        },
      ),
    );
  }

  Widget _tarjeta(Deuda deuda) => TarjetaDibujada(
    nombre: deuda.nombre,
    banco: deuda.aQuien ?? '',
    ultimosCuatro: deuda.tarjeta?.ultimosCuatro ?? '',
  );

  Widget _cifrasDeTarjeta(DetalleDeDeuda d) {
    final deuda = d.deuda;
    final limite = deuda.tarjeta!.limiteMenores;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const RotuloClaro('Debes hoy'),
                  DineroEnGrande(deuda.saldoMenores, moneda: deuda.moneda),
                ],
              ),
            ),
            _botones(deuda),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        BarraDeAvance(deuda, sobreAzul: true),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(child: TextoClaro('Usas el ${deuda.avanceEnTexto}')),
            _conCifraVerde(
              'Te quedan ',
              importeEnPantalla(deuda.disponibleMenores ?? 0, deuda.moneda),
              ' de ${importeEnPantalla(limite, deuda.moneda)}',
            ),
          ],
        ),
      ],
    );
  }

  Widget _cifrasDeLasDemas(DetalleDeDeuda d) {
    final deuda = d.deuda;
    final original = deuda.originalMenores;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            IconoClaro(iconoDeDeuda(deuda.tipo).$1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(deuda.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
                  TextoClaro(
                    [deuda.tipo.nombre, deuda.aQuien, deuda.folio].nonNulls.join(' · '),
                  ),
                ],
              ),
            ),
            _botones(deuda),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        RotuloClaro(
          switch (deuda.estado) {
            EstadoDeDeuda.liquidada => 'Liquidada',
            EstadoDeDeuda.cancelada => 'Debías al cancelarla',
            EstadoDeDeuda.activa => 'Te falta pagar',
          },
        ),
        DineroEnGrande(deuda.saldoMenores, moneda: deuda.moneda),
        if (original != null) ...[
          const SizedBox(height: AppSpacing.md),
          BarraDeAvance(deuda, sobreAzul: true),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _conCifraVerde(
                  'Llevas pagados ',
                  importeEnPantalla(deuda.pagadoMenores, deuda.moneda),
                  ' · ${deuda.avanceEnTexto}',
                ),
              ),
              TextoClaro('de ${importeEnPantalla(original, deuda.moneda)}'),
            ],
          ),
        ],
      ],
    );
  }

  /// «Te quedan **$67,544.00** de $80,000.00»: la cifra que importa, en verde.
  Widget _conCifraVerde(String antes, String cifra, String despues) {
    final estilo = AppTypography.body.copyWith(color: Colors.white.withValues(alpha: 0.85));

    return Text.rich(
      TextSpan(
        style: estilo,
        children: [
          TextSpan(text: antes),
          TextSpan(
            text: cifra,
            style: AppTypography.bodyStrong.copyWith(color: AppColors.verdeMarcaSobreTinta),
          ),
          TextSpan(text: despues),
        ],
      ),
    );
  }

  List<Widget> _vidrios(DetalleDeDeuda d) {
    final (deuda, cal) = (d.deuda, d.calendario);

    if (deuda.esTarjeta) {
      return [
        Vidrio(
          'Próximo corte',
          valor: cal.corte == null ? '—' : fechaDeNegocioCorta(cal.corte!),
        ),
        Vidrio(
          cal.atrasada ? 'Se tenía que pagar el' : 'Pagar a más tardar el',
          valor: cal.limite == null ? '—' : fechaDeNegocioCorta(cal.limite!),
        ),
        if (cal.ultimoPagado case (:final vencia, :final pagado)?)
          Vidrio(
            'Pago de ${mesCompleto(vencia)}',
            valor: 'Hecho el ${diaYMesCortos(pagado)}',
            bueno: true,
          )
        else
          Vidrio(
            'Para no pagar intereses',
            valor: importeEnPantalla(deuda.saldoMenores, deuda.moneda),
          ),
      ];
    }

    final plan = deuda.plan;

    return [
      Vidrio(
        cal.atrasada ? 'Se tenía que pagar el' : 'Próximo pago',
        valor: cal.limite == null ? 'Sin fecha' : fechaDeNegocioCorta(cal.limite!),
      ),
      Vidrio(
        plan?.frecuencia?.nombre ?? 'Cada vez',
        valor: importeEnPantalla(cal.sigueMenores ?? plan?.cadaUnoMenores, deuda.moneda),
      ),
      Vidrio(
        'Intereses pagados en ${DiaDeNegocio.hoy().anio}',
        valor: importeEnPantalla(d.interesesDelAnioMenores, deuda.moneda),
      ),
    ];
  }

  // =========================================================================
  // Lo que le ha pasado
  // =========================================================================

  Widget _barra(DetalleDeDeuda d) {
    final deuda = d.deuda;

    return Row(
      spacing: AppSpacing.md,
      children: [
        Expanded(
          child: Text(
            deuda.esTarjeta ? 'Movimientos' : 'Pagos',
            style: AppTypography.heading3,
          ),
        ),
        if (deuda.esTarjeta && deuda.activa && widget.permisos.pagar)
          OutlinedButton.icon(
            key: const Key('deuda-intereses'),
            onPressed: _intereses,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Intereses o comisión'),
          ),
        Segmentos(
          children: [
            for (final (llave, nombre, si) in [
              ('vigentes', 'Vigentes', false),
              ('cancelados', 'Cancelados', true),
            ])
              Segmento(
                key: Key('deuda-$llave'),
                texto: nombre,
                marcado: _cancelados == si,
                alPulsar: () => setState(() => _cancelados = si),
              ),
          ],
        ),
      ],
    );
  }

  Widget _movimientos(DetalleDeDeuda d) {
    final colors = context.colors;
    final deuda = d.deuda;
    final moneda = deuda.moneda;
    final filas = _cancelados ? d.cancelados : d.movimientos;
    final conIntereses = !deuda.esTarjeta;

    Widget cifra(int? menores, {bool fuerte = false, Color? color}) => Text(
      importeEnPantalla(menores, moneda),
      textAlign: TextAlign.right,
      style: (fuerte ? AppTypography.bodyStrong : AppTypography.body).copyWith(
        color: _cancelados ? colors.textMuted : color,
        decoration: _cancelados ? TextDecoration.lineThrough : null,
        fontFeatures: AppTypography.dataFeatures,
      ),
    );

    // UN PAGO BAJA LO QUE SE DEBE: va en verde, porque es bueno.
    Widget cambio(int menores) => Text(
      '${menores > 0 ? '+' : menores < 0 ? '−' : ''}${importeEnPantalla(menores.abs(), moneda)}',
      textAlign: TextAlign.right,
      style: AppTypography.bodyStrong.copyWith(
        color: _cancelados
            ? colors.textMuted
            : menores < 0
            ? colors.success
            : null,
        decoration: _cancelados ? TextDecoration.lineThrough : null,
        fontFeatures: AppTypography.dataFeatures,
      ),
    );

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RisegTableBase<LineaDeDeuda>(
            key: const Key('deuda-tabla'),
            rows: filas,
            hoverColor: colors.accentSoftBg,
            rowVerticalPadding: AppSpacing.sm,
            conLineas: true,
            onRowTap: (l) => widget.alAbrirMovimiento(l.movimiento.id),
            emptyState: RisegEmptyState(
              icon: deuda.esTarjeta ? Icons.credit_card : Icons.payments_outlined,
              title: _cancelados
                  ? 'Nada cancelado'
                  : deuda.esTarjeta
                  ? 'Sin movimientos todavía'
                  : 'Sin pagos todavía',
              message: _cancelados
                  ? 'Lo que se cancele queda aquí y no cuenta en lo que debes.'
                  : deuda.esTarjeta
                  ? 'Lo que pagues con ella en Egresos y sus pagos aparecen aquí.'
                  : 'Cada pago que registres aparece aquí, con cuánto bajó la deuda.',
            ),
            columns: [
              RisegColumn(label: '', width: 46, cellBuilder: (l) => _icono(l.movimiento)),
              RisegColumn(
                label: 'MOVIMIENTO',
                cellBuilder: (l) => DosRenglones(
                  _titulo(l.movimiento),
                  l.movimiento.folio,
                  estilo: AppTypography.bodyStrong,
                  colorDeAbajo: colors.accentText,
                ),
              ),
              RisegColumn(
                label: 'FECHA',
                width: 120,
                cellBuilder: (l) =>
                    Text(fechaDeNegocioCorta(l.movimiento.fecha), style: AppTypography.body),
              ),
              if (conIntereses) ...[
                RisegColumn(
                  label: 'PAGASTE',
                  width: 130,
                  alignment: TextAlign.right,
                  cellBuilder: (l) => cifra(l.movimiento.importeMenores, fuerte: true),
                ),
                RisegColumn(
                  label: 'INTERESES',
                  width: 120,
                  alignment: TextAlign.right,
                  cellBuilder: (l) => cifra(l.movimiento.deuda?.interesesMenores ?? 0),
                ),
              ],
              RisegColumn(
                label: conIntereses ? 'BAJÓ LA DEUDA' : 'IMPORTE',
                width: 140,
                alignment: TextAlign.right,
                cellBuilder: (l) => cambio(l.cambioMenores),
              ),
              if (!_cancelados)
                RisegColumn(
                  label: conIntereses ? 'TE FALTA' : 'QUEDASTE DEBIENDO',
                  width: 160,
                  alignment: TextAlign.right,
                  cellBuilder: (l) => cifra(l.quedoMenores, fuerte: conIntereses),
                ),
              RisegColumn(
                label: '',
                width: 48,
                cellBuilder: (l) => _menuDe(l.movimiento, deuda),
              ),
            ],
          ),
          if (!_cancelados) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  const SizedBox(width: 46),
                  Expanded(
                    child: Text(
                      '${deuda.originalMenores != null && deuda.debiaMenores == deuda.originalMenores ? 'Empezó en' : 'Lo que ya debías'}'
                      ' · ${fechaDeNegocioCorta(deuda.desde)}',
                      style: AppTypography.body.copyWith(color: colors.textMuted),
                    ),
                  ),
                  // DEBAJO DE LA ÚLTIMA CIFRA: el hueco es el del menú de cada renglón.
                  Padding(
                    padding: const EdgeInsets.only(right: 48 + AppSpacing.sm),
                    child: cifra(deuda.debiaMenores),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _titulo(Movimiento m) => switch (m.deuda?.papel) {
    PapelEnLaDeuda.pago => 'Pago desde ${m.cuenta?.nombre ?? 'una cuenta'}',
    _ => m.concepto,
  };

  Widget _icono(Movimiento m) => switch (m.deuda?.papel) {
    PapelEnLaDeuda.pago => const IconoDeDinero(
      Icons.check_circle_outline,
      tono: TonoDeDinero.verde,
      redondo: true,
    ),
    PapelEnLaDeuda.interes => const IconoDeDinero(
      Icons.percent,
      tono: TonoDeDinero.gris,
      redondo: true,
    ),
    _ => IconoDeDinero(
      iconoDeCategoria(m.categoria?.nombre ?? m.concepto),
      tono: TonoDeDinero.naranja,
      redondo: true,
    ),
  };

  /// Un pago o unos intereses se corrigen y se cancelan aquí; un gasto, desde su egreso.
  Widget _menuDe(Movimiento m, Deuda deuda) {
    final papel = m.deuda?.papel;
    final acciones = [
      RisegMenuAction(
        key: Key('deuda-abrir-${m.id}'),
        label: 'Abrir el egreso',
        icon: Icons.open_in_new,
        onTap: () => widget.alAbrirMovimiento(m.id),
      ),
      if (!m.cancelado && deuda.cancelacion == null && papel != PapelEnLaDeuda.cargo) ...[
        if (widget.permisos.corregirPago)
          RisegMenuAction(
            key: Key('deuda-corregir-movimiento-${m.id}'),
            label: 'Corregir',
            icon: Icons.edit_outlined,
            onTap: () =>
                papel == PapelEnLaDeuda.pago ? _pagar(corrige: m) : _intereses(corrige: m),
          ),
        if (widget.permisos.cancelarPago)
          RisegMenuAction(
            key: Key('deuda-cancelar-movimiento-${m.id}'),
            label: 'Cancelar',
            icon: Icons.block,
            destructive: true,
            onTap: () => _cancelarMovimiento(m),
          ),
      ],
    ];

    return RisegActionsMenu(
      key: Key('deuda-movimiento-mas-${m.id}'),
      tooltip: 'Más',
      actions: acciones,
    );
  }

  // =========================================================================
  // El contrato
  // =========================================================================

  Widget _contrato(Deuda deuda) {
    final datos = [
      if (deuda.tasaEnTexto case final t?) ('Tasa anual', t),
      if (deuda.catEnTexto case final c?) ('CAT', c),
      if (deuda.referencia case final r?) ('Referencia', r),
      if (deuda.empezo case final e?) ('Empezó', fechaDeNegocioCorta(e)),
      if (deuda.entroA case final c?) ('El dinero entró a', c.nombre),
      if (deuda.observaciones case final o?) ('Observaciones', o),
    ];

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Datos del contrato', style: AppTypography.heading3)),
              if (widget.permisos.corregir && deuda.cancelacion == null)
                TextButton(
                  key: const Key('deuda-corregir-datos'),
                  onPressed: _corregir,
                  child: const Text('Corregir datos'),
                ),
            ],
          ),
          if (datos.isEmpty)
            Text(
              'Sin tasa ni referencia. Puedes agregarlas con «Corregir datos».',
              style: AppTypography.body.copyWith(color: context.colors.textMuted),
            )
          else
            Wrap(
              spacing: AppSpacing.xxxl,
              runSpacing: AppSpacing.md,
              children: [
                for (final (que, valor) in datos)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 200, maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          que,
                          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                        ),
                        Text(valor, style: AppTypography.bodyStrong),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

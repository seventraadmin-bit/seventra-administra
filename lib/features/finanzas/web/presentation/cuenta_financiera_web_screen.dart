import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/finanzas.dart';
import 'dialogos_de_cuenta_financiera.dart';
import 'filtros_de_finanzas.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// **UNA CUENTA** (Finanzas 1): cuánto hay, cómo se movió en el mes y cuánto quedó después de
/// cada movimiento. Los cancelados, en su pestaña.
class CuentaFinancieraWebScreen extends StatefulWidget {
  const CuentaFinancieraWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.cuentaId,
    required this.mes,
    required this.puedeTransferir,
    required this.guardia,
    required this.alCambiarMes,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirMovimiento,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final String empresaId;
  final String cuentaId;

  /// Su día 1. Vive en la dirección.
  final DiaDeNegocio mes;

  final bool puedeTransferir;
  final GuardiaDeSalida guardia;
  final ValueChanged<DiaDeNegocio> alCambiarMes;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Un pago, un ingreso o un egreso: cada uno tiene su pantalla.
  final ValueChanged<LineaDeCuenta> alAbrirMovimiento;

  @override
  State<CuentaFinancieraWebScreen> createState() => _CuentaFinancieraState();
}

class _CuentaFinancieraState extends State<CuentaFinancieraWebScreen> {
  DetalleDeCuenta? _detalle;
  Failure? _fallo;
  bool _cancelados = false;

  /// Cada lectura lleva su número: la de un mes que ya no se ve se tira.
  int _lectura = 0;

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
  void didUpdateWidget(CuentaFinancieraWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.cuentaId != widget.cuentaId) _detalle = null;
    if (antes.cuentaId != widget.cuentaId || antes.mes != widget.mes) _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() => _fallo = null);

    final leida = await widget.repositorio.cuenta(
      empresaId: widget.empresaId,
      cuentaId: widget.cuentaId,
      mes: widget.mes,
    );

    if (!mounted || lectura != _lectura) return;

    leida.when(
      ok: (d) {
        setState(() => _detalle = d);
        widget.alConocerElNombre(widget.cuentaId, d.cuenta.nombre);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _transferir() async {
    final t = await mostrarTransferir(context, donde: _donde, desde: widget.cuentaId);

    if (!mounted) return;
    if (t != null) {
      RisegFeedback.showSuccess(
        context,
        '${t.folio}: ${importeEnPantalla(t.importeMenores, t.moneda)} pasaron a ${t.a.nombre}.',
      );
    }
    await _cargar();
  }

  Future<void> _abrir(LineaDeCuenta linea) async {
    if (linea.origen != OrigenDeLinea.transferencia) return widget.alAbrirMovimiento(linea);

    final cambio = await mostrarTransferencia(
      context,
      donde: _donde,
      transferenciaId: linea.origenId,
      puedeTransferir: widget.puedeTransferir,
    );

    if (cambio && mounted) await _cargar();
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
        title: 'No se pudo abrir la cuenta',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Ya no está en esta empresa.'
            : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(
          label: 'Volver a Bancos y efectivo',
          onPressed: widget.alVolver,
        ),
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
                label: const Text('Todas las cuentas'),
              ),
            ),
            _portada(d),
            _barra(),
            _movimientos(d),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _portada(DetalleDeCuenta d) {
    final (cuenta, mes) = (d.cuenta, d.mes);
    final hasta = finDelMes(widget.mes);
    final nombreDelMes = mesCompleto(widget.mes);
    final empezoEnElMes = _empezoEnElMes(cuenta);

    // UN MES DE ANTES DE QUE EMPEZARA: no había nada que contar, y cero sería mentira.
    String cifra(int menores) =>
        importeEnPantalla(_todaviaNoEmpezaba(cuenta) ? null : menores, cuenta.moneda);

    final saldo = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: AppSpacing.sm,
          children: [
            IconoClaro(
              cuenta.esCaja ? Icons.payments_outlined : Icons.account_balance_outlined,
            ),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cuenta.nombre,
                    style: AppTypography.heading2.copyWith(color: Colors.white),
                  ),
                  TextoClaro(
                    cuenta.activa ? cuenta.detalle : '${cuenta.detalle} · inactiva',
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        RotuloClaro('Saldo al ${fechaDeNegocioCorta(hasta)}'),
        DineroEnGrande(
          _todaviaNoEmpezaba(cuenta) ? null : mes.terminoMenores,
          moneda: cuenta.moneda,
        ),
        if (_todaviaNoEmpezaba(cuenta))
          TextoClaro('Esta cuenta empezó el ${fechaDeNegocioCorta(cuenta.empezo!)}.'),
      ],
    );
    final grafica = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: AppSpacing.md,
      children: [
        if (widget.puedeTransferir && cuenta.activa)
          BotonDePortada(
            key: const Key('cuenta-transferir'),
            texto: 'Transferir',
            icono: Icons.swap_horiz,
            alPulsar: _transferir,
          ),
        EscalonesDeSaldo(
          puntos: mes.puntos,
          desde: widget.mes,
          hasta: hasta,
          moneda: cuenta.moneda,
          color: AppColors.sobreAzulBarra,
          alto: 120,
          conFechas: true,
        ),
      ],
    );
    final vidrios = [
      Vidrio(
        empezoEnElMes ? 'Empezó con' : 'Al empezar $nombreDelMes',
        valor: cifra(mes.empezoMenores),
      ),
      Vidrio(
        'Entró en $nombreDelMes',
        valor: '${mes.entroMenores > 0 ? '+' : ''}${cifra(mes.entroMenores)}',
        bueno: mes.entroMenores > 0,
      ),
      Vidrio('Salió en $nombreDelMes', valor: cifra(-mes.salioMenores)),
    ];

    return PortadaAzul(
      key: const Key('cuenta-portada'),
      child: LayoutBuilder(
        builder: (context, caja) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            if (caja.maxWidth < 820) ...[
              saldo,
              grafica,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xxxl,
                children: [
                  Expanded(flex: 2, child: saldo),
                  Expanded(flex: 3, child: grafica),
                ],
              ),
            EnFila(vidrios),
          ],
        ),
      ),
    );
  }

  bool _empezoEnElMes(CuentaFinanciera c) =>
      c.empezo!.anio == widget.mes.anio && c.empezo!.mes == widget.mes.mes;

  bool _todaviaNoEmpezaba(CuentaFinanciera c) =>
      finDelMes(widget.mes).diasDesde(c.empezo!) < 0;

  Widget _barra() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.end,
    spacing: AppSpacing.md,
    runSpacing: AppSpacing.sm,
    children: [
      Segmentos(
        children: [
          for (final (llave, nombre, si) in [
            ('movimientos', 'Movimientos', false),
            ('cancelados', 'Cancelados', true),
          ])
            Segmento(
              key: Key('cuenta-$llave'),
              texto: nombre,
              marcado: _cancelados == si,
              alPulsar: () => setState(() => _cancelados = si),
            ),
        ],
      ),
      SizedBox(
        width: 200,
        child: FiltroDeMes(
          key: const Key('cuenta-mes'),
          etiqueta: 'Mes',
          mes: widget.mes,
          conTodos: false,
          alElegir: (m) => widget.alCambiarMes(m!),
        ),
      ),
    ],
  );

  Widget _movimientos(DetalleDeCuenta d) {
    final colors = context.colors;
    final moneda = d.cuenta.moneda;
    final filas = _cancelados ? d.cancelados : d.movimientos;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RisegTableBase<LineaDeCuenta>(
            key: const Key('cuenta-tabla'),
            rows: filas,
            hoverColor: colors.accentSoftBg,
            rowVerticalPadding: AppSpacing.sm,
            conLineas: true,
            onRowTap: _abrir,
            emptyState: RisegEmptyState(
              icon: Icons.swap_vert,
              title: _cancelados
                  ? 'Nada cancelado en ${mesCompleto(widget.mes)}'
                  : 'Sin movimientos en ${mesCompleto(widget.mes)}',
              message: _cancelados
                  ? 'Lo que se cancele queda aquí y no cuenta en el saldo.'
                  : _todaviaNoEmpezaba(d.cuenta)
                  ? 'Lo de antes de empezar ya está dentro del saldo inicial.'
                  : 'El saldo se quedó igual todo el mes.',
            ),
            columns: [
              RisegColumn(label: '', width: 46, cellBuilder: _icono),
              RisegColumn(
                label: 'MOVIMIENTO',
                cellBuilder: (l) => DosRenglones(
                  l.titulo,
                  [l.folio, if (_esTransferencia(l)) l.concepto].nonNulls.join(' · '),
                  estilo: AppTypography.bodyStrong,
                  colorDeAbajo: colors.accentText,
                ),
              ),
              RisegColumn(
                label: 'FECHA',
                width: 120,
                cellBuilder: (l) =>
                    Text(fechaDeNegocioCorta(l.fecha), style: AppTypography.body),
              ),
              RisegColumn(
                label: 'IMPORTE',
                width: 150,
                alignment: TextAlign.right,
                cellBuilder: (l) => ImporteConSigno(l.menores, moneda, apagado: _cancelados),
              ),
              if (!_cancelados)
                RisegColumn(
                  label: 'QUEDÓ EN',
                  width: 150,
                  alignment: TextAlign.right,
                  cellBuilder: (l) => _cifra(l.quedoEnMenores, moneda),
                ),
            ],
          ),
          if (!_cancelados && filas.isNotEmpty) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  // DEBAJO DE LOS NOMBRES: el hueco es el de la columna del icono.
                  const SizedBox(width: 46),
                  Expanded(
                    child: Text(
                      _empezoEnElMes(d.cuenta)
                          ? 'Saldo inicial · ${fechaDeNegocioCorta(d.cuenta.empezo!)}'
                          : 'Al empezar ${mesCompleto(widget.mes)}',
                      style: AppTypography.body.copyWith(color: colors.textMuted),
                    ),
                  ),
                  _cifra(d.mes.empezoMenores, moneda),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static bool _esTransferencia(LineaDeCuenta l) => l.origen == OrigenDeLinea.transferencia;

  Widget _icono(LineaDeCuenta l) => _esTransferencia(l)
      ? const IconoDeDinero(Icons.swap_horiz, tono: TonoDeDinero.azul, redondo: true)
      : l.menores < 0
      ? const IconoDeDinero(Icons.north_east, tono: TonoDeDinero.naranja, redondo: true)
      : const IconoDeDinero(Icons.south_west, tono: TonoDeDinero.verde, redondo: true);

  Widget _cifra(int? menores, String moneda) => Text(
    importeEnPantalla(menores, moneda),
    textAlign: TextAlign.right,
    style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
  );
}

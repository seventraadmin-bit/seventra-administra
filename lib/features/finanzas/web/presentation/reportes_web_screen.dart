import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../comercial/web/datos/clientes_repositorio_http.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../datos/reportes_repositorio_http.dart';
import '../modelos/cuenta_por_cobrar.dart';
import '../modelos/reporte_de_cobranza.dart';
import '../modelos/reportes_del_periodo.dart';
import 'cartera_a_hoy.dart';
import 'cobranza_del_mes.dart';
import 'filtros_de_finanzas.dart';
import 'piezas_de_reportes.dart';
import 'vistas_de_finanzas.dart';

/// **LOS REPORTES DE FINANZAS** (f7-1, f7-2 y g13-6): el Resumen, la cobranza del mes, la cartera a
/// hoy, los Pagos y las Deudas, cada uno en PDF con el logo de la empresa y en Excel. Lo que se ve
/// vive en la dirección.
class ReportesWebScreen extends StatefulWidget {
  const ReportesWebScreen({
    required this.repositorio,
    required this.cuentas,
    required this.clientes,
    required this.empresaId,
    required this.vista,
    required this.alCambiarVista,
    required this.alAbrirCuenta,
    required this.alVerCuentasDe,
    required this.alVerLaAgenda,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ReportesRepositorioHttp repositorio;

  /// Las dos, para el filtro. Sin [clientes] —no puede consultarlos— salen de las cuentas.
  final CuentasPorCobrarRepositorioHttp cuentas;
  final ClientesRepositorioHttp? clientes;

  final String empresaId;
  final VistaDeReporte vista;
  final ValueChanged<VistaDeReporte> alCambiarVista;
  final ValueChanged<String> alAbrirCuenta;

  /// Lo que debe un cliente.
  final ValueChanged<String> alVerCuentasDe;

  /// Los documentos de ese mes. Nulo si no puede ver la agenda.
  final ValueChanged<DiaDeNegocio>? alVerLaAgenda;

  final AbridorDeArchivo abrir;

  @override
  State<ReportesWebScreen> createState() => _ReportesWebScreenState();
}

class _ReportesWebScreenState extends State<ReportesWebScreen> {
  CobranzaDelMes? _delMes;
  CarteraAHoy? _cartera;
  ReporteDeFinanzas? _finanzas;
  Failure? _fallo;

  /// Cuál se está bajando: `true` el PDF, `false` el Excel.
  bool? _bajando;
  List<ClientePorElegir> _clientes = const [];

  /// Cada lectura lleva su número: la que llega tarde, de lo que ya no se ve, se tira.
  int _lectura = 0;

  VistaDeReporte get _vista => widget.vista;
  bool get _esDelMes => _vista.reporte == ReporteDeCobranza.delMes;

  @override
  void initState() {
    super.initState();
    _cargar();
    _cargarClientes();
  }

  @override
  void didUpdateWidget(ReportesWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.vista != widget.vista || antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargarClientes() async {
    final leidos = await leerClientesPorElegir(
      empresaId: widget.empresaId,
      clientes: widget.clientes,
      cuentas: widget.cuentas,
      listas: const {ListaDeCuentas.porCobrar, ListaDeCuentas.pagadas},
    );

    if (!mounted) return;

    // SIN LA LISTA sólo se pierde el filtro.
    leidos.when(ok: (c) => setState(() => _clientes = c), failure: (_) {});
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _delMes = null;
      _cartera = null;
      _finanzas = null;
      _fallo = null;
    });

    void poner(VoidCallback que) {
      if (mounted && lectura == _lectura) setState(que);
    }

    if (_vista.reporte.porPeriodo) {
      final leido = await widget.repositorio.finanzas(
        empresaId: widget.empresaId,
        periodo: _vista.periodo,
        clienteId: _vista.reporte.porCliente ? _vista.clienteId : null,
      );

      leido.when(
        ok: (r) => poner(() => _finanzas = r),
        failure: (f) => poner(() => _fallo = f),
      );
    } else if (_esDelMes) {
      final leido = await widget.repositorio.delMes(
        empresaId: widget.empresaId,
        mes: _vista.mes,
        clienteId: _vista.clienteId,
      );

      leido.when(
        ok: (r) => poner(() => _delMes = r),
        failure: (f) => poner(() => _fallo = f),
      );
    } else {
      final leida = await widget.repositorio.cartera(
        empresaId: widget.empresaId,
        clienteId: _vista.clienteId,
      );

      leida.when(
        ok: (r) => poner(() => _cartera = r),
        failure: (f) => poner(() => _fallo = f),
      );
    }
  }

  Future<void> _bajar(bool pdf) async {
    setState(() => _bajando = pdf);

    final archivo = await widget.repositorio.archivoDeFinanzas(
      empresaId: widget.empresaId,
      vista: _vista.reporte.porCliente ? _vista : _vista.con(clienteId: () => null),
      pdf: pdf,
    );

    if (!mounted) return;

    setState(() => _bajando = null);
    archivo.when(
      ok: widget.abrir,
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [_barra(), _vistas(), const SizedBox(height: AppSpacing.xs), ..._reporte()],
      ),
    ),
  );

  /// «Resumen · Cobranza del mes · Cartera a hoy · Pagos · Deudas», como píldoras (g13-6).
  Widget _vistas() {
    final colors = context.colors;

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final r in ReporteDeCobranza.values)
          Semantics(
            button: true,
            selected: r == _vista.reporte,
            child: Material(
              key: Key('reportes-${r.codigo}'),
              color: r == _vista.reporte ? colors.textPrimary : colors.surface,
              shape: StadiumBorder(side: BorderSide(color: r == _vista.reporte ? colors.textPrimary : colors.borderSubtle)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: r == _vista.reporte ? null : () => widget.alCambiarVista(_vista.con(reporte: r)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                  child: Text(
                    r.nombre,
                    style: (r == _vista.reporte ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                      color: r == _vista.reporte ? colors.surface : colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _barra() {
    final hay = _delMes != null || _cartera != null || _finanzas != null;
    final descargas = BotonesDeDescarga(bajando: _bajando, alBajar: hay ? _bajar : null);
    final filtros = [
      if (_vista.reporte.porPeriodo)
        BarraDePeriodo(
          pedido: _vista.periodo,
          etiqueta: _finanzas?.periodo.etiqueta,
          alElegir: (p) => widget.alCambiarVista(_vista.con(periodo: p)),
        ),
      if (_esDelMes)
        SizedBox(
          width: 190,
          child: FiltroDeMes(
            key: const Key('reportes-filtro-mes'),
            etiqueta: 'Mes',
            mes: _vista.mes,
            conTodos: false,
            alElegir: (m) => widget.alCambiarVista(_vista.con(mes: m)),
          ),
        ),
      if (_vista.reporte.porCliente)
        SizedBox(
          width: 260,
          child: FiltroDeCliente(
            key: const Key('reportes-filtro-cliente'),
            clientes: _clientes,
            elegido: _vista.clienteId,
            nombreDelElegido: null,
            alElegir: (c) => widget.alCambiarVista(_vista.con(clienteId: () => c)),
          ),
        ),
    ];

    // EL PERIODO CON SU ETIQUETA Y EL CLIENTE no siempre caben en un renglón: lo que no quepa
    // baja, y las descargas se quedan a la derecha.
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: filtros,
        ),
        descargas,
      ],
    );
  }

  List<Widget> _reporte() {
    if (_fallo case final f?) {
      return [
        RisegTarjeta(
          hijo: RisegEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'No se pudo cargar el reporte',
            message: MensajesHumanos.deEmpresa(f),
            primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
          ),
        ),
      ];
    }

    Widget deMoneda(String moneda) =>
        Text(moneda == 'MXN' ? 'En pesos' : 'En $moneda', style: AppTypography.heading3);

    if (_finanzas case final r?) {
      return [
        switch (_vista.reporte) {
          ReporteDeCobranza.pagos => PagosDelPeriodoEnPantalla(r),
          ReporteDeCobranza.deudas => DeudasDelPeriodoEnPantalla(r),
          _ => ResumenDeFinanzasEnPantalla(r),
        },
      ];
    }

    if (_delMes case final r?) {
      return [
        for (final (i, c) in r.monedas.indexed) ...[
          if (r.monedas.length > 1) deMoneda(c.moneda),
          CobranzaDelMesEnPantalla(
            reporte: r,
            moneda: c,
            // NO SE SABE EN QUÉ MONEDA SERÍAN: se dicen una vez, con los pesos.
            sinTotal: i == 0 ? r.porEmitirSinTotal : 0,
            alAbrirCuenta: widget.alAbrirCuenta,
            alVerLaAgenda: widget.alVerLaAgenda,
          ),
        ],
      ];
    }

    if (_cartera case final r?) {
      return [
        for (final c in r.monedas) ...[
          if (r.monedas.length > 1) deMoneda(c.cartera.moneda),
          CarteraEnPantalla(c, alVerCuentasDe: widget.alVerCuentasDe),
        ],
      ];
    }

    return const [
      Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      ),
    ];
  }
}

/// «62.4 %», y «100 %» sin decimales de sobra.
String porcentajeEnPantalla(num? p) {
  if (p == null) return '—';

  final texto = p.toStringAsFixed(1);

  return '${texto.endsWith('.0') ? texto.substring(0, texto.length - 2) : texto} %';
}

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
import 'cartera_a_hoy.dart';
import 'cobranza_del_mes.dart';
import 'filtros_de_finanzas.dart';
import 'piezas_de_documento.dart';

/// **LOS REPORTES DE FINANZAS** (f7-1 y f7-2): la cobranza del mes y la cartera a hoy, y los
/// dos en Excel. Lo que se ve vive en la dirección.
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
  Failure? _fallo;
  bool _bajando = false;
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
      _fallo = null;
    });

    void poner(VoidCallback que) {
      if (mounted && lectura == _lectura) setState(que);
    }

    if (_esDelMes) {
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

  Future<void> _bajarExcel() async {
    setState(() => _bajando = true);

    final libro = await widget.repositorio.excel(empresaId: widget.empresaId, vista: _vista);

    if (!mounted) return;

    setState(() => _bajando = false);
    libro.when(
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
        children: [_barra(), ..._reporte()],
      ),
    ),
  );

  Widget _barra() {
    final excel = RisegButton(
      key: const Key('reportes-excel'),
      label: 'Descargar Excel',
      variant: RisegButtonVariant.secondary,
      loading: _bajando,
      onPressed: _delMes == null && _cartera == null ? null : _bajarExcel,
    );
    final filtros = [
      Segmentos(
        children: [
          for (final r in ReporteDeCobranza.values)
            Segmento(
              key: Key('reportes-${r.codigo}'),
              texto: r.nombre,
              marcado: r == _vista.reporte,
              alPulsar: () => widget.alCambiarVista(_vista.con(reporte: r)),
            ),
        ],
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

    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 1000
          ? Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [...filtros, excel],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: AppSpacing.md,
              children: [...filtros, const Spacer(), excel],
            ),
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

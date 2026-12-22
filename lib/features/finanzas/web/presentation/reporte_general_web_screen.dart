/// **REPORTES 13B · GENERAL** (g13-4): cómo le fue a la empresa en un periodo, contra el anterior,
/// en qué se fue el dinero y lo que conviene revisar. Lo baja en PDF con el logo de la empresa y
/// en Excel. El periodo vive en la dirección.
library;

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../datos/reportes_repositorio_http.dart';
import '../modelos/reportes_del_periodo.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_planeacion.dart';
import 'piezas_de_reportes.dart';

class ReporteGeneralWebScreen extends StatefulWidget {
  const ReporteGeneralWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.periodo,
    required this.alCambiarPeriodo,
    this.alVerCartera,
    this.alVerPlazas,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ReportesRepositorioHttp repositorio;
  final String empresaId;
  final PeriodoPedido periodo;
  final ValueChanged<PeriodoPedido> alCambiarPeriodo;

  /// A dónde lleva «Ver» de la cobranza atrasada. Nulo si no puede ir.
  final VoidCallback? alVerCartera;

  /// A dónde lleva «Ver» de las plazas sin cubrir. Nulo si no puede ir.
  final VoidCallback? alVerPlazas;

  final AbridorDeArchivo abrir;

  @override
  State<ReporteGeneralWebScreen> createState() => _ReporteGeneralState();
}

class _ReporteGeneralState extends State<ReporteGeneralWebScreen> {
  ReporteGeneral? _reporte;
  Failure? _fallo;
  bool? _bajando;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ReporteGeneralWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.periodo != widget.periodo || antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _reporte = null;
      _fallo = null;
    });

    final leido = await widget.repositorio.general(empresaId: widget.empresaId, periodo: widget.periodo);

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

    final archivo = await widget.repositorio.archivoDelGeneral(
      empresaId: widget.empresaId,
      periodo: widget.periodo,
      pdf: pdf,
      nombre: 'Reporte general ${r.periodo.desde.enTexto} a ${r.periodo.hasta.enTexto}',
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
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              BarraDePeriodo(
                pedido: widget.periodo,
                etiqueta: _reporte?.periodo.etiqueta,
                alElegir: widget.alCambiarPeriodo,
              ),
              BotonesDeDescarga(
                prefijo: 'general',
                bajando: _bajando,
                alBajar: _reporte == null ? null : _bajar,
              ),
            ],
          ),
          ..._cuerpo(),
        ],
      ),
    ),
  );

  List<Widget> _cuerpo() {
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

    final r = _reporte;
    if (r == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    final colors = context.colors;
    final antes = r.periodo.nombreDelAnterior;

    // SUBIR LO QUE ENTRA ES BUENO; subir lo que sale, no.
    (String, Color?) contra(double? cambio, {required bool subirEsBueno}) => switch (cambio) {
      null => ('nada que comparar en $antes', null),
      0 => ('igual que $antes', null),
      final c => (
        '${c > 0 ? '↑' : '↓'} ${parteEnPantalla(c.abs())} contra $antes',
        (c > 0) == subirEsBueno ? colors.success : colors.error,
      ),
    };

    final (notaEntro, tonoEntro) = contra(r.cambioEntro, subirEsBueno: true);
    final (notaSalio, tonoSalio) = contra(r.cambioSalio, subirEsBueno: false);
    final hoy = r.hoy;

    return [
      enColumnas([
        CifraDeReporte(
          key: const Key('general-entro'),
          icono: Icons.trending_up,
          tono: colorDeLoQueEntra,
          titulo: 'Entró',
          valor: importeEnPantalla(r.entroMenores),
          nota: notaEntro,
          tonoDeLaNota: tonoEntro,
        ),
        CifraDeReporte(
          key: const Key('general-salio'),
          icono: Icons.trending_down,
          tono: colorDeLoQueSale,
          titulo: 'Salió',
          valor: importeEnPantalla(r.salioMenores),
          nota: notaSalio,
          tonoDeLaNota: tonoSalio,
        ),
        CifraDeReporte(
          key: const Key('general-te-quedo'),
          icono: Icons.account_balance_outlined,
          tono: colors.accent,
          titulo: 'Te quedó',
          valor: importeEnPantalla(r.tequedoMenores),
          nota: 'margen ${parteEnPantalla(r.margen)} · $antes ${parteEnPantalla(r.antesMargen)}',
        ),
        if (hoy.personalActivo case final activos?)
          CifraDeReporte(
            key: const Key('general-personal'),
            icono: Icons.groups_outlined,
            tono: colors.info,
            titulo: 'Personal activo',
            valor: '$activos',
            nota: '${cuantos(hoy.serviciosActivos ?? 0, 'servicio', 'servicios')} · '
                '${cuantos(r.eventos, 'evento', 'eventos')}',
          )
        else
          CifraDeReporte(
            key: const Key('general-eventos'),
            icono: Icons.celebration_outlined,
            tono: colors.info,
            titulo: 'Eventos',
            valor: '${r.eventos}',
            nota: 'con algún día en el periodo',
          ),
      ]),
      LayoutBuilder(
        builder: (context, caja) {
          final grafica = TarjetaConTitulo(
            key: const Key('general-grafica'),
            titulo: 'Los últimos seis meses',
            subtitulo: 'Lo que entró y lo que salió, mes por mes',
            derecha: const LeyendaEntraSale(),
            child: BarrasDeMeses(meses: r.meses),
          );
          final seFue = TarjetaConTitulo(
            key: const Key('general-en-que-se-fue'),
            titulo: 'En qué se fue',
            subtitulo: 'Lo que salió en el periodo, por de dónde viene',
            child: BarrasDeParte(partes: r.enQueSeFue, vacio: 'No salió nada de tus cuentas en este periodo.'),
          );

          return caja.maxWidth < 1100
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.lg, children: [grafica, seFue])
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.lg,
                    children: [Expanded(flex: 4, child: grafica), Expanded(flex: 3, child: seFue)],
                  ),
                );
        },
      ),
      TarjetaConTitulo(
        key: const Key('general-para-que-lo-veas'),
        titulo: 'Para que lo veas',
        subtitulo: 'Lo que cambió y conviene revisar. Sale sólo de los números',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            if (r.avisos.isEmpty)
              Text('Nada fuera de lo normal en este periodo.', style: AppTypography.body.copyWith(color: colors.textMuted)),
            for (final a in r.avisos)
              AvisoEnReporte(
                aviso: a,
                alVer: switch (a.lleva) {
                  'cartera' => widget.alVerCartera,
                  'plazas' => widget.alVerPlazas,
                  _ => null,
                },
              ),
            if (r.otrasMonedas.isNotEmpty)
              Text(
                'También hubo movimientos en ${r.otrasMonedas.join(', ')}; este reporte suma sólo pesos.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
          ],
        ),
      ),
      Text(
        'Cuenta lo que entró y salió de tus cuentas: lo cargado a una tarjeta cuenta cuando pagas la tarjeta. '
        'El PDF lleva el logo de tu empresa; el Excel, también los seis meses.',
        style: AppTypography.caption.copyWith(color: colors.textMuted),
      ),
    ];
  }
}

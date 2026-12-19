/// **PRÉSTAMOS Y DESCUENTOS** (Nómina 8D): lo que el personal le debe a la empresa (p8e-1).
///
/// Arriba, lo que falta cobrar; un aviso por cada persona que ya no está y debe; abajo, la lista
/// con sus pestañas. **Lo liquidado y lo cancelado van cada uno en su pestaña**; nada se borra.
/// Para verla hace falta `descuentos.ver`; registrar pide `descuentos.crear`.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/descuentos_repositorio_http.dart';
import '../modelos/descuento.dart';
import 'dialogos_de_descuento.dart';
import 'dialogos_de_nomina.dart';
import 'piezas_de_descuento.dart';
import 'piezas_de_personal.dart';

class DescuentosWebScreen extends StatefulWidget {
  const DescuentosWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrir,
    super.key,
  });

  final DescuentosRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeDescuentos permisos;
  final GuardiaDeSalida? guardia;
  final ValueChanged<String> alAbrir;

  @override
  State<DescuentosWebScreen> createState() => _DescuentosState();
}

class _DescuentosState extends State<DescuentosWebScreen> {
  EstadoDeDescuento _estado = EstadoDeDescuento.activo;

  /// Cada pestaña se lee al abrirla, y se guarda.
  final _listas = <EstadoDeDescuento, ListaDeDescuentos>{};
  ResumenDeDescuentos? _resumen;
  List<DescuentoDeLaLista> _deQuienYaNoEsta = const [];
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(DescuentosWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _listas.clear();
      _resumen = null;
      _cargar();
    }
  }

  /// Lee la pestaña elegida. El resumen y quien ya no está vienen con cualquiera.
  Future<void> _cargar() async {
    final lectura = ++_lectura;
    final estado = _estado;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leida = await widget.repositorio.lista(widget.empresaId, estado: estado);

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      leida.when(
        ok: (l) {
          _listas[estado] = l;
          _resumen = l.resumen;
          _deQuienYaNoEsta = l.deQuienYaNoEsta;
        },
        failure: (f) => _fallo = f,
      );
    });
  }

  void _elegir(EstadoDeDescuento e) {
    setState(() => _estado = e);
    _cargar();
  }

  Future<void> _registrar() async {
    final guardia = widget.guardia;
    if (guardia == null) return;

    final hecho = await mostrarRegistrarDescuento(
      context,
      donde: (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: guardia),
    );

    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se registró ${hecho.folio}.');
    widget.alAbrir(hecho.id);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final lista = _listas[_estado];

    return Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: switch ((lista, _fallo)) {
        (_, final f?) => RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudieron leer los préstamos y descuentos',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
        (final l?, _) => Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [
                  _portada(),
                  for (final d in _deQuienYaNoEsta) _avisoDeQuienYaNoEsta(d),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PastillasDeDescuentos(
                      elegida: _estado,
                      cuantos: (e) => _resumen?.cuantos(e),
                      alElegir: _elegir,
                    ),
                  ),
                  _tabla(l.filas),
                  Text(
                    'Préstamo = salió dinero de una cuenta (es un egreso en Finanzas). Lo demás es algo que '
                    'se le entregó o que se dañó: no sale dinero, sólo se cobra. Lo liquidado y lo '
                    'cancelado va en su pestaña; nada se borra.',
                    style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                  ),
                ],
              ),
            ),
            if (_cargando) const LinearProgressIndicator(),
          ],
        ),
        _ when _listas.isNotEmpty => const LinearProgressIndicator(),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _portada() {
    final r = _resumen;
    final moneda = r?.moneda ?? 'MXN';
    final puedeRegistrar = widget.permisos.registrar && widget.guardia != null;
    String dinero(int? m) => m == null ? '—' : importeEnPantalla(m, moneda);

    final vidrios = [
      Vidrio(
        'Por cobrar',
        key: const Key('descuentos-por-cobrar'),
        valor: dinero(r?.porCobrarMenores),
        nota: r == null
            ? null
            : '${cuantosDe(r.descuentos, 'descuento', 'descuentos')} · ${cuantosDe(r.personas, 'persona', 'personas')}',
        grande: true,
      ),
      Vidrio(
        'Préstamos',
        key: const Key('descuentos-prestamos'),
        valor: dinero(r?.prestamosMenores),
        nota: r == null ? null : cuantosDe(r.prestamos, 'préstamo de dinero', 'préstamos de dinero'),
        grande: true,
      ),
      Vidrio(
        'En la próxima nómina',
        key: const Key('descuentos-proxima'),
        valor: dinero(r?.proximaNominaMenores),
        nota: switch (r) {
          null => null,
          ResumenDeDescuentos(proximaNomina: null, proximoDiaDePago: null) => 'Ninguna por ahora',
          final x => [
            if (x.proximaNomina case final n?) n,
            if (x.proximoDiaDePago case final d?) diaDePagoCorto(d),
          ].join(' · '),
        },
        grande: true,
      ),
      Vidrio(
        'De quien ya no está',
        key: const Key('descuentos-ya-no-esta'),
        valor: dinero(r?.deQuienYaNoEstaMenores),
        nota: switch (r?.personasQueYaNoEstan) {
          null => null,
          0 => 'Nadie',
          final n => '${cuantosDe(n, 'persona', 'personas')} · decide qué hacer',
        },
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('descuentos-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const RotuloClaro('Préstamos y descuentos'),
                  Text(
                    'Lo que el personal te debe',
                    style: AppTypography.heading1.copyWith(color: Colors.white),
                  ),
                  const TextoClaro('Se cobra solo, en cada nómina, según el calendario de cada persona'),
                ],
              ),
              if (puedeRegistrar)
                BotonDePortada(
                  key: const Key('descuentos-registrar'),
                  texto: 'Registrar',
                  icono: Icons.add,
                  alPulsar: _registrar,
                ),
            ],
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

  Widget _avisoDeQuienYaNoEsta(DescuentoDeLaLista d) => AvisoConIcono(
    key: Key('descuentos-ya-no-esta-${d.id}'),
    icono: Icons.person_off_outlined,
    titulo: '${d.nombre} ya no está y debe ${importeEnPantalla(d.saldoMenores, d.moneda)}',
    detalle:
        '${switch (d.seFueEl) {
          final s? => 'Se dio de baja el ${diaDePagoCorto(s)} y al darlo de baja',
          null => 'Al darlo de baja',
        }} se dejó el saldo para después.${switch (d.proximo) {
          ProximoCobro(nomina: final n?, :final importeMenores) =>
            ' ${importeEnPantalla(importeMenores, d.moneda)} se le cobran en su última nómina, $n.',
          _ => '',
        }} Puedes cobrarle con un abono o perdonarlo con motivo.',
    accion: 'Ver ${d.folio}',
    alPulsar: () => widget.alAbrir(d.id),
  );

  Widget _tabla(List<DescuentoDeLaLista> filas) {
    final colors = context.colors;
    final muda = AppTypography.caption.copyWith(color: colors.textMuted);

    return RisegTarjeta(
      hijo: RisegTableBase<DescuentoDeLaLista>(
        key: const Key('descuentos-tabla'),
        loading: false,
        rows: filas,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: (d) => widget.alAbrir(d.id),
        emptyState: switch (_estado) {
          EstadoDeDescuento.activo => const RisegEmptyState(
            icon: Icons.savings_outlined,
            title: 'Nadie te debe nada',
            message: 'Cuando prestes dinero o le cobres algo a alguien, regístralo aquí y se cobra solo en su nómina.',
          ),
          EstadoDeDescuento.liquidado => const RisegEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Ninguno liquidado todavía',
            message: 'Cuando alguien termine de pagar, aquí queda con todo su historial.',
          ),
          EstadoDeDescuento.cancelado => const RisegEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Ninguno cancelado',
            message: 'Si se cancela un saldo, aquí queda con su motivo.',
          ),
        },
        columns: [
          RisegColumn(
            label: 'FOLIO',
            width: 105,
            cellBuilder: (d) => Text(d.folio, style: AppTypography.bodyStrong),
          ),
          RisegColumn(
            label: 'PERSONA',
            cellBuilder: (d) => Row(
              spacing: AppSpacing.sm,
              children: [
                InicialesRedondas(id: d.empleadoId, nombre: d.nombre, lado: 34),
                Expanded(child: ArribaYAbajo(d.nombre, 'No. ${d.numero}')),
              ],
            ),
          ),
          RisegColumn(
            label: 'QUÉ ES',
            width: 115,
            cellBuilder: (d) => d.clase == ClaseDeDescuento.cobro && d.concepto != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.queEs),
                      Text(d.concepto!, style: muda, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  )
                : Text(d.queEs),
          ),
          RisegColumn(
            label: 'DESDE',
            width: 85,
            cellBuilder: (d) => Text(diaDePagoCorto(d.entregado)),
          ),
          RisegColumn(
            label: 'COBRADO',
            width: 145,
            cellBuilder: (d) => BarraDeLoCobrado(
              cobradoMenores: d.cobradoMenores,
              importeMenores: d.importeMenores,
              moneda: d.moneda,
            ),
          ),
          RisegColumn(
            label: 'SALDO',
            width: 100,
            alignment: TextAlign.right,
            cellBuilder: (d) => Text(
              importeEnPantalla(d.saldoMenores, d.moneda),
              style: AppTypography.bodyStrong.copyWith(
                fontFeatures: AppTypography.dataFeatures,
                decoration: d.estado == EstadoDeDescuento.cancelado ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          RisegColumn(
            label: 'PRÓXIMO COBRO',
            width: 165,
            cellBuilder: (d) => Text(
              // Quien ya no está todavía puede tener un pago en su última nómina: ese sí se ve.
              d.estado != EstadoDeDescuento.activo || d.yaNoEsta && d.proximo?.nomina == null
                  ? '—'
                  : proximoCobroEnPalabras(d.proximo, d.moneda),
            ),
          ),
          RisegColumn(
            label: 'ESTADO',
            width: 105,
            cellBuilder: (d) => EtiquetaDeDescuento(
              key: Key('descuentos-estado-${d.folio}'),
              estado: d.estado,
              yaNoEsta: d.yaNoEsta,
            ),
          ),
        ],
      ),
    );
  }
}

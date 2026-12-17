import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/festivos_repositorio_http.dart';
import '../modelos/festivo.dart';
import 'dialogos_de_festivo.dart';
import 'piezas_de_documento.dart';

/// **LOS DÍAS FESTIVOS** (f7-4), en Configuración: los de la lista oficial y los de la empresa.
/// Los quitados, en su pestaña, y de ahí se vuelven a poner.
class FestivosWebScreen extends StatefulWidget {
  const FestivosWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.puedeCorregir,
    required this.guardia,
    super.key,
  });

  final FestivosRepositorioHttp repositorio;
  final String empresaId;

  /// Agregar, corregir, quitar y volver a poner.
  final bool puedeCorregir;

  final GuardiaDeSalida guardia;

  @override
  State<FestivosWebScreen> createState() => _FestivosWebScreenState();
}

class _FestivosWebScreenState extends State<FestivosWebScreen> {
  int _anio = DiaDeNegocio.hoy().anio;
  bool _quitados = false;

  List<Festivo> _festivos = const [];
  Failure? _fallo;
  bool _cargando = true;

  /// El que se está volviendo a poner.
  String? _regresando;

  /// Cada lectura lleva su número: la que llega tarde, de lo que ya no se ve, se tira.
  int _lectura = 0;

  DondeSeCorrigenFestivos get _donde => (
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
  void didUpdateWidget(FestivosWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) _cargar();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leidos = await widget.repositorio.listar(
      empresaId: widget.empresaId,
      anio: _anio,
      quitados: _quitados,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      _festivos = const [];
      leidos.when(ok: (f) => _festivos = f, failure: (f) => _fallo = f);
    });
  }

  void _ver({int? anio, bool? quitados}) {
    _anio = anio ?? _anio;
    _quitados = quitados ?? _quitados;
    _cargar();
  }

  // =========================================================================
  // Los actos
  // =========================================================================

  /// **Se vuelve a leer aunque no se haya guardado**: pudo rechazarse porque alguien más lo movió.
  void _alCerrar(Festivo? guardado, String Function(Festivo) mensaje) {
    if (!mounted) return;

    if (guardado != null) RisegFeedback.showSuccess(context, mensaje(guardado));

    // EL DE UNA SOLA VEZ sólo sale en su año: sin esto parecería que no se guardó.
    _ver(anio: guardado?.regla.anio);
  }

  Future<void> _agregar() async => _alCerrar(
    await mostrarAgregarFestivo(context, donde: _donde),
    (f) => '«${f.nombre}» ya cuenta como día festivo.',
  );

  Future<void> _corregir(Festivo f) async => _alCerrar(
    await mostrarCorregirFestivo(context, donde: _donde, festivo: f),
    (f) => '«${f.nombre}» quedó corregido.',
  );

  Future<void> _quitar(Festivo f) async {
    final quitado = await mostrarQuitarFestivo(context, donde: _donde, festivo: f);

    if (!mounted) return;

    if (quitado != null) {
      RisegFeedback.showSuccess(context, '«${quitado.nombre}» ya no cuenta como día festivo.');
    }
    _cargar();
  }

  Future<void> _volverAPoner(Festivo f) async {
    setState(() => _regresando = f.id);

    final puesto = await widget.repositorio.volverAPoner(widget.empresaId, f);

    if (!mounted) return;

    setState(() => _regresando = null);
    puesto.when(
      ok: (p) => RisegFeedback.showSuccess(
        context,
        '«${p.nombre}» ya cuenta otra vez como día festivo.',
      ),
      failure: (e) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(e)),
    );
    _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          _barra(),
          const CajaDeAviso(
            tono: TonoDeAviso.info,
            mensaje:
                'Sirven para contar los días hábiles de la cobranza y para avisarte si una fecha '
                'cae en festivo. No mueven ninguna fecha.',
          ),
          RisegTarjeta(hijo: _lista()),
        ],
      ),
    ),
  );

  Widget _barra() {
    final hoy = DiaDeNegocio.hoy().anio;
    final anios = {for (var a = hoy - 1; a <= hoy + 3; a++) a, _anio}.toList()..sort();

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            Segmentos(
              children: [
                for (final (codigo, nombre, quitados) in const [
                  ('vigentes', 'Vigentes', false),
                  ('quitados', 'Quitados', true),
                ])
                  Segmento(
                    key: Key('festivos-$codigo'),
                    texto: nombre,
                    marcado: quitados == _quitados,
                    alPulsar: () => _ver(quitados: quitados),
                  ),
              ],
            ),
            // LOS QUITADOS salen todos, del año que sean.
            if (!_quitados)
              SizedBox(
                width: 130,
                child: RisegSelect<int>(
                  key: const Key('festivos-anio'),
                  label: 'Año',
                  value: _anio,
                  items: [for (final a in anios) RisegSelectItem(value: a, label: '$a')],
                  onChanged: (a) => _ver(anio: a),
                ),
              ),
          ],
        ),
        if (widget.puedeCorregir)
          RisegButton(
            key: const Key('festivos-agregar'),
            label: 'Agregar un día',
            onPressed: _agregar,
          ),
      ],
    );
  }

  Widget _lista() {
    if (_fallo case final f?) {
      return RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron cargar los días festivos',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      );
    }

    final muda = AppTypography.caption.copyWith(color: context.colors.textMuted);

    return RisegTableBase<Festivo>(
      key: const Key('festivos-la-lista'),
      loading: _cargando,
      rows: _festivos,
      actionsWidth: _quitados ? 170 : 110,
      rowActionsBuilder: !widget.puedeCorregir
          ? null
          : _quitados
          ? _botonDeVolver
          : _menu,
      emptyState: RisegEmptyState(
        icon: Icons.event_busy_outlined,
        title: _quitados ? 'No se ha quitado ninguno' : 'Ningún día festivo en $_anio',
        message: _quitados
            ? 'Los que se quiten quedan aquí, con su motivo, y se pueden volver a poner.'
            : 'Sin ellos, sólo los fines de semana dejan de contar como días hábiles.',
      ),
      columns: [
        RisegColumn(
          label: 'DÍA',
          cellBuilder: (f) => Text(f.nombre, style: AppTypography.bodyStrong),
        ),
        RisegColumn(
          label: 'CUÁNDO ES',
          cellBuilder: (f) => Text(f.cuandoEs, style: AppTypography.body),
        ),
        if (_quitados) ...[
          RisegColumn(
            label: 'SE QUITÓ',
            width: 220,
            cellBuilder: (f) => switch (f.quitado) {
              null => const SizedBox.shrink(),
              final q => DosRenglones(
                fechaCorta(q.cuando),
                q.quien == null ? null : 'Lo quitó ${q.quien}',
              ),
            },
          ),
          RisegColumn(
            label: 'POR QUÉ',
            cellBuilder: (f) => Text(f.quitado?.motivo ?? '', style: AppTypography.body),
          ),
        ] else ...[
          RisegColumn(
            label: 'EN $_anio',
            width: 210,
            cellBuilder: (f) => Text(
              switch (f.fecha) {
                null => '—',
                final d => fechaConDiaDeLaSemana(d),
              },
              style: AppTypography.body,
            ),
          ),
          RisegColumn(
            label: '',
            width: 220,
            cellBuilder: (f) => Text(f.deDondeSalio, style: muda),
          ),
        ],
      ],
    );
  }

  Widget _menu(Festivo f) => RisegActionsMenu(
    menuKey: Key('festivos-mas-${f.id}'),
    tooltip: 'Corregir o quitar',
    texto: 'Más',
    actions: [
      RisegMenuAction(
        key: const Key('festivos-corregir'),
        label: 'Corregir',
        icon: Icons.edit_outlined,
        onTap: () => _corregir(f),
      ),
      RisegMenuAction(
        key: const Key('festivos-quitar'),
        label: 'Quitar',
        icon: Icons.event_busy_outlined,
        destructive: true,
        onTap: () => _quitar(f),
      ),
    ],
  );

  Widget _botonDeVolver(Festivo f) => RisegButton(
    key: Key('festivos-volver-${f.id}'),
    label: 'Volver a poner',
    variant: RisegButtonVariant.secondary,
    loading: _regresando == f.id,
    onPressed: _regresando == null ? () => _volverAPoner(f) : null,
  );
}

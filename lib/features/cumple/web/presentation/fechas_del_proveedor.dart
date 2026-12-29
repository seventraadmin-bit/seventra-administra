import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/ajustes.dart';
import 'ajustes_cumple_screen.dart';
import 'piezas_de_cumple.dart';

/// **FECHAS DE ESTE PROVEEDOR** (imagen M4), en la ficha del proveedor.
///
/// Usa las fechas de todos los proveedores o unas propias; dónde da el servicio (decide qué
/// impuesto sobre nómina le toca) y qué impuesto retiene y paga el cliente (ése no se le
/// pide). Si alguna fecha queda antes de lo que da la ley, avisa con «Cambiar al N».
///
/// Sólo el Administrador (`cumple.fechas.editar`) cambia; los demás ven.
class FechasDelProveedorTarjeta extends StatefulWidget {
  const FechasDelProveedorTarjeta({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    required this.puedeCambiar,
    this.guardia,
    this.hoy,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;
  final bool puedeCambiar;
  final GuardiaDeSalida? guardia;

  /// Para las pruebas: con qué día se escoge el periodo del calendario.
  final DateTime Function()? hoy;

  @override
  State<FechasDelProveedorTarjeta> createState() => _FechasDelProveedorTarjetaState();
}

/// El impuesto sobre nómina de cada estado que el cliente puede pedir (y retener).
const _impuestoDelEstado = {'CMX': 'isn_cdmx', 'MEX': 'isn_edomex'};

class _FechasDelProveedorTarjetaState extends State<FechasDelProveedorTarjeta> with DeclaraSuTrabajoSinGuardar {
  final _sinGuardia = GuardiaDeSalida();

  @override
  GuardiaDeSalida get guardia => widget.guardia ?? _sinGuardia;

  @override
  bool get hayCambiosSinGuardar => _guardadas != null && _difiere;

  @override
  String get queSePierde => 'las fechas de este proveedor';

  FechasDelProveedor? _guardadas;
  AjustesDeCumple? _generales;
  CalendarioDelProveedor? _calendario;
  Failure? _fallo;
  bool _cargando = true;
  bool _guardando = false;
  String? _errorAlGuardar;

  // El formulario.
  bool _propias = false;
  bool _porDiaDelMes = false;
  int _diaDelMes = 15;
  int _semana = 1;
  int _diaDeLaSemana = 4;
  int? _diaLimite;
  int? _tolerancia;
  List<String> _estados = [];
  Set<String> _retengo = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(FechasDelProveedorTarjeta antes) {
    super.didUpdateWidget(antes);
    if (antes.ligaId != widget.ligaId || antes.empresaId != widget.empresaId) _cargar();
  }

  String get _periodo {
    final h = widget.hoy?.call() ?? DateTime.now();
    return periodoDe(DateTime.utc(h.year, h.month - 1));
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.fechasDelProveedor(widget.empresaId, widget.ligaId);
    final g = await widget.repositorio.ajustes(widget.empresaId);
    final c = await widget.repositorio.calendarioDelProveedor(widget.empresaId, widget.ligaId, _periodo);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      g.when(ok: (v) => _generales = v, failure: (_) {});
      c.when(ok: (v) => _calendario = v, failure: (_) => _calendario = null);
      r.when(ok: _poner, failure: (f) => _fallo = f);
    });
  }

  void _poner(FechasDelProveedor f) {
    _guardadas = f;
    _propias = f.tieneFechasPropias;
    final general = _generales?.fechas;
    final p = f.diaDePago ?? general?.diaDePago;
    _porDiaDelMes = p?.esDelMes ?? false;
    _diaDelMes = p?.dia ?? 15;
    _semana = p?.semana ?? 1;
    _diaDeLaSemana = p?.diaDeLaSemana ?? 4;
    _diaLimite = f.diaLimite ?? general?.diaLimite;
    _tolerancia = f.toleranciaHabiles;
    _estados = [...f.estados];
    _retengo = {...f.loRetieneElCliente};
    _puesto = _formulario;
  }

  FechasDelProveedor? _puesto;

  DiaDePago get _diaDePago =>
      _porDiaDelMes ? DiaDePago.delMes(_diaDelMes) : DiaDePago.deLaSemana(diaDeLaSemana: _diaDeLaSemana, semana: _semana);

  /// Lo que se manda: con «las de todos», las fechas van nulas (el servidor usa las generales).
  FechasDelProveedor get _formulario => FechasDelProveedor(
    diaDePago: _propias ? _diaDePago : null,
    diaLimite: _propias ? _diaLimite : null,
    toleranciaHabiles: _propias ? _tolerancia : null,
    estados: _estados,
    loRetieneElCliente: [
      for (final e in _estados)
        if (_impuestoDelEstado[e] case final c? when _retengo.contains(c)) c,
    ],
  );

  bool get _difiere {
    final a = _puesto;
    if (a == null) return false;
    final b = _formulario;
    return a.diaDePago != b.diaDePago ||
        a.diaLimite != b.diaLimite ||
        a.toleranciaHabiles != b.toleranciaHabiles ||
        a.estados.join(',') != b.estados.join(',') ||
        a.loRetieneElCliente.join(',') != b.loRetieneElCliente.join(',');
  }

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _errorAlGuardar = null;
    });
    final r = await widget.repositorio.guardarFechasDelProveedor(widget.empresaId, widget.ligaId, _formulario);
    if (!mounted) return;
    setState(() => _guardando = false);
    r.when(
      ok: (_) {
        RisegFeedback.showSuccess(context, 'Guardado. Vale desde hoy y queda en el historial.');
        _cargar();
      },
      failure: (f) {
        final m = MensajesHumanos.deMutacion(f);
        setState(() => _errorAlGuardar = m);
        RisegFeedback.showError(context, m);
      },
    );
  }

  Future<void> _cambiarAl(int dia) async {
    setState(() {
      _propias = true;
      _diaLimite = dia;
    });
    await _guardar();
  }

  @override
  Widget build(BuildContext context) {
    return RisegTarjeta(
      key: const Key('fechas-del-proveedor'),
      titulo: 'Fechas de este proveedor',
      nota: 'Cuándo le pagas, hasta cuándo sube sus documentos y dónde da el servicio.',
      alDerecha: widget.puedeCambiar && _guardadas != null
          ? RisegButton(
              key: const Key('fechas-proveedor-guardar'),
              label: _guardando ? 'Guardando…' : 'Guardar fechas',
              loading: _guardando,
              onPressed: _guardando || !_difiere ? null : _guardar,
            )
          : null,
      hijo: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_fallo case final f?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Text(
            'No se pudieron cargar las fechas de este proveedor. ${MensajesHumanos.deEmpresa(f)}',
            key: const Key('fechas-proveedor-fallo'),
            style: AppTypography.body.copyWith(color: context.colors.textMuted),
          ),
          RisegButton(label: 'Intentar de nuevo', variant: RisegButtonVariant.secondary, onPressed: _cargar),
        ],
      );
    }
    if (_cargando && _guardadas == null) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Center(child: CircularProgressIndicator(color: ColoresDeCumple.verde)),
      );
    }
    final edita = widget.puedeCambiar && !_guardando;
    final colors = context.colors;
    final general = _generales?.fechas;
    final sugerido = _calendario?.diaSugerido;
    final antes = _calendario?.antesQueLaLey ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        const Text('¿Qué fechas usa?', style: AppTypography.bodyStrong),
        SegmentedButton<bool>(
          key: const Key('fechas-proveedor-tipo'),
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: ColoresDeCumple.verde,
            selectedForegroundColor: Colors.white,
            foregroundColor: ColoresDeCumple.verde,
          ),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Las de todos mis proveedores')),
            ButtonSegment(value: true, label: Text('Fechas propias')),
          ],
          selected: {_propias},
          onSelectionChanged: edita ? (v) => setState(() => _propias = v.first) : null,
        ),
        if (!_propias)
          Text(
            general?.diaDePago == null
                ? 'Todavía no pones tu día de pago general: hazlo en Configuración › Cumple: fechas y documentos.'
                : 'Le pagas ${general!.diaDePago!.enPalabras}; fecha límite: '
                      '${general.diaLimite == null ? 'fin de mes' : 'día ${general.diaLimite}'}.',
            key: const Key('fechas-proveedor-generales'),
            style: AppTypography.body.copyWith(color: colors.textMuted),
          )
        else
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              SizedBox(
                width: 200,
                child: RisegSelect<bool>(
                  key: const Key('fechas-proveedor-cada'),
                  label: 'Le pagas',
                  value: _porDiaDelMes,
                  items: const [
                    RisegSelectItem(value: true, label: 'Un día del mes'),
                    RisegSelectItem(value: false, label: 'Un día de la semana'),
                  ],
                  enabled: edita,
                  onChanged: edita ? (v) => setState(() => _porDiaDelMes = v ?? _porDiaDelMes) : null,
                ),
              ),
              if (_porDiaDelMes)
                SizedBox(
                  width: 140,
                  child: RisegSelect<int>(
                    key: const Key('fechas-proveedor-dia-del-mes'),
                    label: '¿Qué día?',
                    value: _diaDelMes,
                    items: [for (var d = 1; d <= 31; d++) RisegSelectItem(value: d, label: 'Día $d')],
                    enabled: edita,
                    onChanged: edita ? (v) => setState(() => _diaDelMes = v ?? _diaDelMes) : null,
                  ),
                )
              else ...[
                SizedBox(
                  width: 160,
                  child: RisegSelect<int>(
                    key: const Key('fechas-proveedor-semana'),
                    label: '¿Qué semana?',
                    value: _semana,
                    items: const [
                      RisegSelectItem(value: 1, label: 'La primera'),
                      RisegSelectItem(value: 2, label: 'La segunda'),
                      RisegSelectItem(value: 3, label: 'La tercera'),
                      RisegSelectItem(value: 4, label: 'La cuarta'),
                      RisegSelectItem(value: 5, label: 'La última'),
                    ],
                    enabled: edita,
                    onChanged: edita ? (v) => setState(() => _semana = v ?? _semana) : null,
                  ),
                ),
                SizedBox(
                  width: 160,
                  child: RisegSelect<int>(
                    key: const Key('fechas-proveedor-dia-de-la-semana'),
                    label: '¿Qué día?',
                    value: _diaDeLaSemana,
                    items: [
                      for (var d = 1; d <= 7; d++)
                        RisegSelectItem(
                          value: d,
                          label: DiaDePago.nombresDeDias[d - 1][0].toUpperCase() +
                              DiaDePago.nombresDeDias[d - 1].substring(1),
                        ),
                    ],
                    enabled: edita,
                    onChanged: edita ? (v) => setState(() => _diaDeLaSemana = v ?? _diaDeLaSemana) : null,
                  ),
                ),
              ],
              SizedBox(
                width: 200,
                child: RisegSelect<int?>(
                  key: const Key('fechas-proveedor-dia-limite'),
                  label: 'Fecha límite',
                  value: _diaLimite,
                  items: [
                    const RisegSelectItem<int?>(value: null, label: 'Fin de mes (sugerido)'),
                    for (var d = 1; d <= 31; d++) RisegSelectItem<int?>(value: d, label: 'Día $d'),
                  ],
                  enabled: edita,
                  onChanged: edita ? (v) => setState(() => _diaLimite = v) : null,
                ),
              ),
              SizedBox(
                width: 200,
                child: RisegSelect<int?>(
                  key: const Key('fechas-proveedor-tolerancia'),
                  label: 'Tolerancia (días hábiles)',
                  value: _tolerancia,
                  items: [
                    RisegSelectItem<int?>(
                      value: null,
                      label: 'La general (${general?.toleranciaHabiles ?? 2})',
                    ),
                    for (var d = 0; d <= 15; d++) RisegSelectItem<int?>(value: d, label: '$d'),
                  ],
                  enabled: edita,
                  onChanged: edita ? (v) => setState(() => _tolerancia = v) : null,
                ),
              ),
            ],
          ),
        const Text('¿En qué estados da el servicio?', style: AppTypography.bodyStrong),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final e in _estados)
              InputChip(
                key: Key('estado-$e'),
                label: Text('${estadosDeMexico[e] ?? e} ($e)'),
                onDeleted: edita ? () => setState(() => _estados.remove(e)) : null,
                deleteButtonTooltipMessage: 'Quitar',
              ),
            if (edita)
              SizedBox(
                width: 220,
                child: RisegSelect<String>(
                  key: const Key('fechas-proveedor-otro-estado'),
                  label: '+ Otro estado',
                  value: null,
                  hint: 'Elige un estado',
                  items: [
                    for (final MapEntry(:key, :value) in estadosDeMexico.entries)
                      if (!_estados.contains(key)) RisegSelectItem(value: key, label: value),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _estados = [..._estados, v]);
                  },
                ),
              ),
            if (_estados.isEmpty && !edita)
              Text('Sin estados todavía.', style: AppTypography.body.copyWith(color: colors.textMuted)),
          ],
        ),
        for (final e in _estados)
          if (_impuestoDelEstado[e] case final codigo?)
            InkWell(
              key: Key('retengo-$codigo'),
              onTap: edita ? () => setState(() => _retengo.contains(codigo) ? _retengo.remove(codigo) : _retengo.add(codigo)) : null,
              borderRadius: BorderRadius.circular(8),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  InterruptorDeCumple(
                    key: Key('retengo-$codigo-interruptor'),
                    valor: _retengo.contains(codigo),
                    alCambiar: edita
                        ? (v) => setState(() => v ? _retengo.add(codigo) : _retengo.remove(codigo))
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      'El impuesto sobre nómina ${e == 'MEX' ? 'del Estado de México' : 'de la Ciudad de México'} '
                      'lo retengo y pago yo: no se le pide.',
                      style: AppTypography.body,
                    ),
                  ),
                ],
              ),
            ),
        if (antes.isNotEmpty && sugerido != null)
          AvisoDeCumple(
            key: const Key('fechas-proveedor-antes-que-la-ley'),
            icono: Icons.priority_high,
            ambar: true,
            texto: avisoAntesQueLaLey(antes),
            accion: widget.puedeCambiar
                ? RisegButton(
                    key: const Key('fechas-proveedor-cambiar'),
                    label: 'Cambiar al $sugerido',
                    variant: RisegButtonVariant.secondary,
                    onPressed: _guardando ? null : () => _cambiarAl(sugerido),
                  )
                : null,
          ),
        if (_errorAlGuardar case final e?)
          Text(
            e,
            key: const Key('fechas-proveedor-error'),
            style: AppTypography.caption.copyWith(color: const Color(0xFFB42318), fontWeight: FontWeight.w600),
          ),
        if (_calendario case final c? when c.renglones.isNotEmpty) _tabla(c),
      ],
    );
  }

  Widget _tabla(CalendarioDelProveedor c) {
    final colors = context.colors;
    final encabezado = AppTypography.caption.copyWith(
      color: colors.textMuted,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
    );
    String deDonde(String s) => switch (s) {
      'proveedor' => 'propia',
      'cliente' => 'general',
      _ => 'sugerida',
    };
    return Column(
      key: const Key('fechas-proveedor-tabla'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          c.periodo == null ? 'Así quedan sus documentos' : 'Así quedan sus documentos de ${mesYAnio(c.periodo!)}',
          style: AppTypography.bodyStrong,
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(flex: 4, child: Text('DOCUMENTO', style: encabezado)),
            Expanded(flex: 2, child: Text('FECHA DE LEY', style: encabezado)),
            Expanded(flex: 3, child: Text('PARA ESTE PROVEEDOR', style: encabezado)),
            Expanded(flex: 2, child: Text('SI FALTA', style: encabezado)),
          ],
        ),
        for (final r in c.renglones)
          Container(
            key: Key('calendario-${r.codigo}'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
            child: Row(
              children: [
                Expanded(flex: 4, child: Text(r.nombre, style: AppTypography.body)),
                Expanded(
                  flex: 2,
                  child: Text(r.fechaDeLey == null ? '—' : fechaCorta(r.fechaDeLey!), style: AppTypography.body),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    r.fechaLimite == null ? '—' : '${fechaCorta(r.fechaLimite!)} (${deDonde(r.deDonde)})',
                    style: AppTypography.body.copyWith(
                      color: r.antesQueLaLey ? const Color(0xFF7A4B00) : null,
                      fontWeight: r.antesQueLaLey ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    r.recomiendaNoPagar ? 'No pagar' : 'Sólo avisa',
                    style: AppTypography.caption.copyWith(
                      color: r.recomiendaNoPagar ? const Color(0xFFB42318) : colors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

}

/// El aviso de «pides antes de lo que da la ley», con la fecha de ley de CADA documento
/// (ronda del 29-dic-2026: el IMSS vence el 17 y el ISR, según el RFC, hasta el 24; una sola
/// fecha para todos decía algo falso de alguno).
String avisoAntesQueLaLey(List<RenglonDelCalendario> antes) {
  final partes = [
    for (final r in antes)
      '${r.nombre} el ${r.fechaLimite == null ? '—' : fechaCorta(r.fechaLimite!)}'
          '${r.fechaDeLey == null ? '' : ' (la ley da hasta el ${fechaCorta(r.fechaDeLey!)})'}',
  ];
  final lista = partes.length <= 1
      ? partes.join()
      : '${partes.sublist(0, partes.length - 1).join('; ')} y ${partes.last}';
  return 'Pides antes de lo que da la ley: $lista. Puede que esos comprobantes todavía no existan.';
}

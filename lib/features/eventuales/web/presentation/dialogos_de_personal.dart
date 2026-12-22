/// Los cuadros del **personal y los otros costos** de un evento (12B): agregar o corregir a una persona con sus
/// turnos (g12-6), pagar al personal (g12-7), y agregar, corregir y pagar un otro costo (g12-8).
///
/// Quitar a una persona, cancelar un turno o un costo y revertir un pago usan el cuadro con motivo de siempre.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/modelos/finanzas.dart';
import '../../../finanzas/web/modelos/pago.dart' show FormaDePago;
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_descuento.dart' show RenglonDelAzul, VidrioDelAzul;
import '../../../personal/web/presentation/piezas_de_personal.dart' show ArribaYAbajo;
import '../modelos/eventos.dart';
import 'dialogos_de_evento.dart' show ConCamposDeEvento;
import 'piezas_de_eventos.dart';

/// Agregar a alguien ([persona] nula) o corregirlo.
Future<DetalleDeEvento?> mostrarPersonaDeEvento(
  BuildContext context, {
  required DondeEventos donde,
  required DetalleDeEvento evento,
  PersonaDeEvento? persona,
}) => mostrarCuadro(context, _Persona(donde: donde, detalle: evento, antes: persona));

Future<DetalleDeEvento?> mostrarPagarAlPersonal(BuildContext context, {required DondeEventos donde, required DetalleDeEvento evento}) =>
    mostrarCuadro(context, _PagarAlPersonal(donde: donde, detalle: evento));

/// Agregar un otro costo ([costo] nulo) o corregirlo.
Future<DetalleDeEvento?> mostrarCostoDeEvento(
  BuildContext context, {
  required DondeEventos donde,
  required DetalleDeEvento evento,
  CostoDeEvento? costo,
}) => mostrarCuadro(context, _Costo(donde: donde, detalle: evento, antes: costo));

Future<DetalleDeEvento?> mostrarPagarCosto(
  BuildContext context, {
  required DondeEventos donde,
  required DetalleDeEvento evento,
  required CostoDeEvento costo,
}) => mostrarCuadro(context, _PagarCosto(donde: donde, detalle: evento, costo: costo));

/// `17:00 a 03:00 · 10 h`.
String turnoEnTexto(DateTime entra, DateTime sale) => '${horaDeEvento(entra)} a ${horaDeEvento(sale)} · ${horasEnTexto(sale.difference(entra).inMinutes / 60)}';

/// `10 h`, `7.5 h`.
String horasEnTexto(double horas) =>
    '${horas == horas.roundToDouble() ? horas.round() : horas.toStringAsFixed(horas * 10 == (horas * 10).roundToDouble() ? 1 : 2)} h';

/// ¿Cruza la medianoche?
bool cruzaLaMedianoche(DateTime entra, DateTime sale) =>
    sale.year != entra.year || sale.month != entra.month || sale.day != entra.day;

// ===========================================================================
// De dónde sale el dinero: una cuenta o caja, o una tarjeta
// ===========================================================================

/// Lo común de pagar al personal y pagar un costo.
mixin _DeDondeSale<W extends StatefulWidget> on State<W>, DeclaraSuTrabajoSinGuardar<W>, CuadroQueGuarda<W>, ConCamposDeEvento<W> {
  final hoy = DiaDeNegocio.hoy();

  OpcionesDeEvento? opciones;
  Object? falloDeOpciones;

  bool conTarjeta = false;
  String? cuentaId;
  String? tarjetaId;
  FormaDePago forma = FormaDePago.transferencia;
  late DiaDeNegocio? dia = hoy;

  DondeEventos get donde;

  /// Cuánto sale, para ver si alcanza.
  int get sale;

  CuentaFinanciera? get cuenta => opciones?.cuentas.where((c) => c.id == cuentaId).firstOrNull;
  TarjetaParaPagar? get tarjeta => opciones?.tarjetas.where((t) => t.id == tarjetaId).firstOrNull;

  String get deDonde => [conTarjeta, cuentaId, tarjetaId, forma.codigo, dia?.enTexto].join('|');

  Future<void> leerOpciones() async {
    setState(() => falloDeOpciones = null);
    final leidas = await donde.repositorio.opciones(donde.empresaId);
    if (!mounted) return;

    setState(
      () => leidas.when(
        ok: (o) {
          opciones = o;
          if (cuentaId == null && o.cuentas.length == 1) cuentaId = o.cuentas.single.id;
        },
        failure: (f) => falloDeOpciones = f,
      ),
    );
  }

  Map<String, String> faltasDelPago() {
    final f = <String, String>{};

    switch (dia) {
      case null:
        f['occurredOn'] = 'Elige la fecha.';
      case final d when d.diasDesde(hoy) > 0:
        f['occurredOn'] = 'Esa fecha todavía no llega.';
    }
    if (conTarjeta) {
      switch (tarjeta) {
        case null:
          f['cardId'] = 'Elige la tarjeta.';
        case final t when sale > t.disponibleMenores:
          f['cardId'] = '${t.nombre} tiene ${importeEnPantalla(t.disponibleMenores, t.moneda)} disponibles.';
        case final t when dia != null && dia!.diasDesde(t.desde) < 0:
          f['occurredOn'] = 'Es antes de que registraras la tarjeta (${fechaDeNegocioCorta(t.desde)}).';
        case _:
      }
    } else {
      switch (cuenta) {
        case null:
          f['accountId'] = 'Elige de qué cuenta sale.';
        case final c:
          if (siNoAlcanza(c, sale) case final x?) f['accountId'] = x;
          if (siEsAntesDeEmpezar(c, dia) case final x?) f['occurredOn'] = x;
      }
    }

    return f;
  }

  PagoPorGuardar get pagoPorGuardar => PagoPorGuardar(
    cuentaId: conTarjeta ? null : cuentaId,
    tarjetaId: conTarjeta ? tarjetaId : null,
    forma: conTarjeta ? null : forma.codigo,
    dia: dia!,
  );

  /// `sale de Caja chica`, `cargo a BBVA ·· 4410`.
  String? get notaDeDonde => switch ((conTarjeta, cuenta, tarjeta)) {
    (true, _, final t?) => 'cargo a ${t.etiqueta}: queda en lo que se le debe a la tarjeta',
    (false, final c?, _) => 'sale de ${c.etiqueta} como egreso de Finanzas',
    _ => null,
  };

  List<Widget> camposDelPago(String prefijo) {
    final o = opciones;
    final tarjetas = o?.tarjetas ?? const <TarjetaParaPagar>[];

    return [
      if (falloDeOpciones != null)
        Row(
          children: [
            Expanded(
              child: Text(
                'No se pudieron leer las cuentas: vuelve a intentar.',
                style: AppTypography.caption.copyWith(color: context.colors.error),
              ),
            ),
            TextButton(onPressed: leerOpciones, child: const Text('Intentar de nuevo')),
          ],
        ),
      Text('Sale de *', style: AppTypography.label.copyWith(color: context.colors.textMuted)),
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            Segmento(
              key: Key('$prefijo-con-cuenta'),
              texto: 'Una cuenta o caja',
              marcado: !conTarjeta,
              alPulsar: () => cambia(['accountId', 'cardId'], () => conTarjeta = false),
            ),
            Segmento(
              key: Key('$prefijo-con-tarjeta'),
              texto: 'Una tarjeta de crédito',
              marcado: conTarjeta,
              alPulsar: () => cambia(['accountId', 'cardId'], () => conTarjeta = true),
            ),
          ],
        ),
      ),
      if (conTarjeta)
        RisegSelect<String>(
          key: Key('$prefijo-tarjeta'),
          label: 'Tarjeta *',
          value: tarjetaId,
          hint: o == null ? 'Leyendo…' : (tarjetas.isEmpty ? 'No hay tarjetas: se registran en Finanzas' : 'Elige la tarjeta'),
          errorText: falta('cardId'),
          enabled: o != null && tarjetas.isNotEmpty,
          items: [
            for (final t in tarjetas)
              RisegSelectItem(
                value: t.id,
                label: t.etiqueta,
                icono: Icons.credit_card,
                detalle: 'Disponible ${importeEnPantalla(t.disponibleMenores, t.moneda)}',
              ),
          ],
          onChanged: (v) => cambia(['cardId', 'occurredOn'], () => tarjetaId = v),
        )
      else
        EnFila([
          RisegSelect<FormaDePago>(
            key: Key('$prefijo-forma'),
            label: 'Cómo',
            value: forma,
            errorText: falta('form'),
            items: [
              for (final f in FormaDePago.values)
                if (f != FormaDePago.tarjeta) RisegSelectItem(value: f, label: f.nombre),
            ],
            onChanged: (v) => cambia(['form'], () => forma = v ?? forma),
          ),
          RisegSelect<String>(
            key: Key('$prefijo-cuenta'),
            label: forma == FormaDePago.efectivo ? '¿De qué caja sale? *' : 'Cuenta *',
            value: cuentaId,
            hint: o == null ? 'Leyendo…' : (o.cuentas.isEmpty ? 'No hay cuentas en pesos' : 'Elige de qué cuenta sale'),
            errorText: falta('accountId'),
            helperText: siNoHayCaja(o?.cuentas, enEfectivo: forma == FormaDePago.efectivo),
            enabled: o != null && o.cuentas.isNotEmpty,
            items: cuentasPorElegir(o?.cuentas ?? const [], enEfectivo: forma == FormaDePago.efectivo),
            onChanged: (v) => cambia(['accountId', 'occurredOn'], () => cuentaId = v),
          ),
        ]),
      CampoDeFecha(
        key: Key('$prefijo-dia'),
        etiqueta: 'Fecha *',
        dia: dia,
        falta: falta('occurredOn'),
        alElegir: (d) => cambia(['occurredOn'], () => dia = d),
      ),
    ];
  }
}

// ===========================================================================
// Agregar o corregir a una persona
// ===========================================================================

/// Un renglón de turnos mientras se captura.
class _Renglon {
  _Renglon({required this.dia, required this.entra, required this.sale, this.id, this.pagado = false, this.enNomina});

  final String? id;

  /// Ya se pagó, o está en una nómina cerrada: no se mueve.
  final bool pagado;

  /// La nómina cerrada en que va, si por eso no se mueve.
  final String? enNomina;
  DiaDeNegocio? dia;
  TimeOfDay? entra;
  TimeOfDay? sale;

  DateTime? get desde => switch ((dia, entra)) {
    (final d?, final e?) => DateTime(d.anio, d.mes, d.dia, e.hour, e.minute),
    _ => null,
  };

  /// Si sale a la misma hora o antes de entrar, es del día siguiente.
  DateTime? get hasta => switch ((desde, sale)) {
    (final d?, final s?) => switch (DateTime(d.year, d.month, d.day, s.hour, s.minute)) {
      final h when !h.isAfter(d) => h.add(const Duration(days: 1)),
      final h => h,
    },
    _ => null,
  };

  TurnoPorGuardar? get turno => switch ((desde, hasta)) {
    (final d?, final h?) => TurnoPorGuardar(id: id, entra: d, sale: h),
    _ => null,
  };

  String get escrito => [id, dia?.enTexto, entra?.hour, entra?.minute, sale?.hour, sale?.minute].join(',');
}

class _Persona extends StatefulWidget {
  const _Persona({required this.donde, required this.detalle, required this.antes});

  final DondeEventos donde;
  final DetalleDeEvento detalle;
  final PersonaDeEvento? antes;

  @override
  State<_Persona> createState() => _PersonaState();
}

class _PersonaState extends State<_Persona>
    with DeclaraSuTrabajoSinGuardar<_Persona>, CuadroQueGuarda<_Persona>, ConCamposDeEvento<_Persona> {
  Evento get _ev => widget.detalle.evento;
  PersonaDeEvento? get _antes => widget.antes;
  bool get _corrige => _antes != null;

  OpcionesDeEvento? _opciones;
  bool _noSeLeyeron = false;

  late bool _deFuera = _antes?.deFuera ?? false;
  late String? _empleadoId = _antes?.empleadoId;
  late final _nombre = TextEditingController(text: _antes?.deFuera ?? false ? _antes!.nombre : '');
  late final _telefono = TextEditingController(text: _antes?.telefono ?? '');
  late String? _puestoId = _antes?.puestoId;
  late BaseDePago _base = _antes?.base ?? BaseDePago.turno;
  late final _tarifa = TextEditingController(text: _antes == null ? '' : textoDeMenores(_antes!.tarifaMenores));
  late ComoSeLePaga _como = _antes?.como ?? ComoSeLePaga.aparte;
  late final _nota = TextEditingController(text: _antes?.nota ?? '');
  final _motivo = TextEditingController();
  late final List<_Renglon> _turnos = _antes == null
      ? [
          _Renglon(
            dia: DiaDeNegocio(_ev.inicia.year, _ev.inicia.month, _ev.inicia.day),
            entra: TimeOfDay.fromDateTime(_ev.inicia),
            sale: TimeOfDay.fromDateTime(_ev.termina),
          ),
        ]
      : [
          for (final t in _antes!.turnosVigentes)
            _Renglon(
              id: t.id,
              pagado: !t.porPagar,
              enNomina: t.enNominaCerrada ? t.nominaFolio : null,
              dia: DiaDeNegocio(t.entra.year, t.entra.month, t.entra.day),
              entra: TimeOfDay.fromDateTime(t.entra),
              sale: TimeOfDay.fromDateTime(t.sale),
            ),
        ];

  /// Los otros turnos del empleado elegido; nulo mientras se leen.
  List<TurnoEnOtroEvento>? _agenda;
  String? _agendaDe;

  late final String _alAbrir = _escrito;

  String get _escrito => [
    _deFuera,
    _empleadoId,
    _nombre.text,
    _telefono.text,
    _puestoId,
    _base.codigo,
    _tarifa.text,
    _como.codigo,
    _nota.text,
    for (final t in _turnos) t.escrito,
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'persona';

  @override
  String get queSePierde => _corrige ? 'lo que corregiste de ${_antes!.nombre}' : 'la persona que agregabas a ${_ev.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  Set<String> get camposConLugar => const {'employeeId', 'externalName', 'positionId', 'payBasis', 'rateMinor', 'payMode', 'shifts'};

  int? get _tarifaMenores => menoresDeTexto(_tarifa.text);

  EmpleadoParaEvento? get _empleado => _empleadosPorElegir.where((e) => e.id == _empleadoId).firstOrNull;

  /// Los empleados que todavía no están en el evento.
  List<EmpleadoParaEvento> get _empleadosPorElegir {
    final yaVan = {
      for (final p in widget.detalle.personalVigente)
        if (p.empleadoId case final id? when id != _antes?.empleadoId) id,
    };

    final elegibles = [
      for (final e in _opciones?.empleados ?? const <EmpleadoParaEvento>[])
        if (!yaVan.contains(e.id)) e,
    ];

    // Al corregir, la persona sigue en la lista aunque hoy ya no salga entre los empleados activos.
    if (_antes case PersonaDeEvento(empleadoId: final id?) when _opciones != null && !elegibles.any((e) => e.id == id)) {
      elegibles.add((id: id, numero: _antes!.numero ?? 0, nombre: _antes!.nombre, puesto: _antes!.puesto, servicio: null));
    }

    return elegibles;
  }

  int _pagoDe(_Renglon r) => switch ((r.turno, _tarifaMenores)) {
    (final t?, final tarifa?) => PersonaPorGuardar.pagoDe(_base, tarifa, t),
    _ => 0,
  };

  int get _total => _turnos.fold(0, (s, r) => s + _pagoDe(r));

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};

    if (_deFuera && _nombre.text.trim().isEmpty) f['externalName'] = 'Escribe el nombre de quien va.';
    if (!_deFuera && _empleadoId == null) f['employeeId'] = 'Elige al empleado.';
    if (_puestoId == null) f['positionId'] = 'Elige el puesto en el evento.';
    if (_tarifaMenores case null || <= 0) f['rateMinor'] = 'Escribe el pago acordado.';
    if (_turnos.isEmpty) f['shifts'] = 'Agrega al menos un turno.';

    for (final (i, r) in _turnos.indexed) {
      if (r.dia == null) f['shifts[$i].day'] = 'Elige el día.';
      if (r.entra == null) f['shifts[$i].startsAt'] = 'Elige a qué hora entra.';
      if (r.sale == null) f['shifts[$i].endsAt'] = 'Elige a qué hora sale.';
    }

    final ordenados = [
      for (final r in _turnos)
        if (r.turno case final t?) t,
    ]..sort((a, b) => a.entra.compareTo(b.entra));
    for (var i = 1; i < ordenados.length; i++) {
      if (ordenados[i].entra.isBefore(ordenados[i - 1].sale)) {
        f['shifts'] = 'Dos turnos se enciman: el de las ${horaDeEvento(ordenados[i].entra)} empieza antes de que acabe el otro.';
      }
    }

    return f;
  }

  @override
  void initState() {
    super.initState();
    _alAbrir;
    _leer();
    if (_empleadoId case final id?) _leerAgenda(id);
  }

  Future<void> _leer() async {
    setState(() => _noSeLeyeron = false);
    final leidas = await widget.donde.repositorio.opciones(widget.donde.empresaId);
    if (!mounted) return;

    setState(
      () => leidas.when(
        ok: (o) {
          _opciones = o;
          if (_puestoId == null && o.puestos.length == 1) _puestoId = o.puestos.single.id;
        },
        failure: (_) => _noSeLeyeron = true,
      ),
    );
  }

  Future<void> _leerAgenda(String empleadoId) async {
    setState(() {
      _agenda = null;
      _agendaDe = empleadoId;
    });

    final leida = await widget.donde.repositorio.agendaDelEmpleado(widget.donde.empresaId, _ev.id, empleadoId);

    if (!mounted || _agendaDe != empleadoId) return;
    setState(() => _agenda = leida.when(ok: (a) => a, failure: (_) => const []));
  }

  @override
  void dispose() {
    for (final c in [_nombre, _telefono, _tarifa, _nota, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  void _otroTurno() => cambia(['shifts'], () {
    final ultimo = _turnos.lastOrNull;
    _turnos.add(
      _Renglon(
        dia: ultimo?.dia?.masDias(1) ?? DiaDeNegocio(_ev.inicia.year, _ev.inicia.month, _ev.inicia.day),
        entra: ultimo?.entra ?? TimeOfDay.fromDateTime(_ev.inicia),
        sale: ultimo?.sale ?? TimeOfDay.fromDateTime(_ev.termina),
      ),
    );
  });

  @override
  Future<void> mandar() async {
    final p = PersonaPorGuardar(
      empleadoId: _deFuera ? null : _empleadoId,
      nombre: _deFuera ? _nombre.text : null,
      telefono: _deFuera ? _telefono.text : null,
      puestoId: _puestoId!,
      base: _base,
      tarifaMenores: _tarifaMenores!,
      como: _deFuera ? ComoSeLePaga.aparte : _como,
      nota: _nota.text,
      turnos: [for (final r in _turnos) r.turno!],
    );
    final (r, e) = (widget.donde.repositorio, widget.donde.empresaId);

    final hecho = switch (_antes) {
      final a? => await r.corregirPersona(e, _ev.id, a.id, p, version: _ev.version, motivo: _motivo.text),
      null => await r.agregarPersona(e, _ev.id, p, version: _ev.version),
    };

    if (!mounted) return;
    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  // -------------------------------------------------------------------------

  Widget _renglonDeTurno(int i, _Renglon r) {
    final colors = context.colors;
    final hasta = r.hasta;
    final cruza = switch ((r.desde, hasta)) {
      (final d?, final h?) => cruzaLaMedianoche(d, h),
      _ => false,
    };
    final cambiaElTurno = !r.pagado && !guardando;

    return Row(
      key: Key('persona-turno-$i'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Expanded(
          flex: 4,
          child: r.pagado
              ? Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: ArribaYAbajo(diaDeEvento(r.desde!), r.enNomina != null ? 'en ${r.enNomina}: no se mueve' : 'pagado: no se mueve'),
                )
              : CampoDeFecha(
                  key: Key('persona-turno-$i-dia'),
                  etiqueta: 'Día',
                  dia: r.dia,
                  puedeSerFuturo: true,
                  falta: falta('shifts[$i].day'),
                  alElegir: (d) => cambia(['shifts', 'shifts[$i].startsAt'], () => r.dia = d),
                ),
        ),
        Expanded(
          flex: 3,
          child: RisegTimeField(
            key: Key('persona-turno-$i-entra'),
            label: 'Entra',
            value: r.entra,
            enabled: cambiaElTurno,
            errorText: falta('shifts[$i].startsAt'),
            onChanged: (t) => cambia(['shifts', 'shifts[$i].startsAt'], () => r.entra = t),
          ),
        ),
        Expanded(
          flex: 3,
          child: RisegTimeField(
            key: Key('persona-turno-$i-sale'),
            label: 'Sale',
            value: r.sale,
            enabled: cambiaElTurno,
            helperText: cruza && hasta != null ? 'del ${diaDeEvento(hasta)}' : null,
            errorText: falta('shifts[$i].endsAt'),
            onChanged: (t) => cambia(['shifts', 'shifts[$i].endsAt'], () => r.sale = t),
          ),
        ),
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: ArribaYAbajo(
              importeEnPantalla(_pagoDe(r)),
              switch (r.turno) {
                final t? => horasEnTexto(t.horas),
                null => '—',
              },
            ),
          ),
        ),
        SizedBox(
          width: 40,
          child: r.pagado || _turnos.length == 1
              ? const SizedBox.shrink()
              : IconButton(
                  key: Key('persona-turno-$i-quitar'),
                  tooltip: r.id == null ? 'Quitar este turno' : 'Quitar este turno: se cancela al guardar',
                  icon: Icon(Icons.close, color: colors.textMuted),
                  onPressed: guardando ? null : () => cambia(['shifts'], () => _turnos.removeAt(i)),
                ),
        ),
      ],
    );
  }

  Widget _losTurnos() {
    final colors = context.colors;

    return Container(
      key: const Key('persona-turnos'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: falta('shifts') == null ? colors.borderSubtle : colors.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Turnos', style: AppTypography.bodyStrong)),
              Segmentos(
                children: [
                  for (final b in BaseDePago.values)
                    Segmento(
                      key: Key('persona-${b.codigo}'),
                      texto: b.nombre,
                      marcado: _base == b,
                      alPulsar: () => cambia(['payBasis', 'rateMinor'], () => _base = b),
                    ),
                ],
              ),
            ],
          ),
          for (final (i, r) in _turnos.indexed) _renglonDeTurno(i, r),
          if (falta('shifts') case final x?) Text(x, style: AppTypography.caption.copyWith(color: colors.error)),
          Row(
            children: [
              if (_turnos.length < 31)
                TextButton.icon(
                  key: const Key('persona-otro-turno'),
                  onPressed: guardando ? null : _otroTurno,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Otro turno'),
                ),
              const Spacer(),
              Text(
                '${_turnos.length == 1 ? '1 turno' : '${_turnos.length} turnos'} · ${importeEnPantalla(_total)}',
                key: const Key('persona-total'),
                style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _alAzul() {
    final porPuesto = <String, int>{};
    for (final p in widget.detalle.personalVigente) {
      if (p.id == _antes?.id) continue;
      porPuesto.update(p.puesto, (n) => n + 1, ifAbsent: () => 1);
    }
    final puesto = _opciones?.puestos.where((p) => p.id == _puestoId).firstOrNull;
    if (puesto != null) porPuesto.update(puesto.nombre, (n) => n + 1, ifAbsent: () => 1);

    final hastaAhora = widget.detalle.personalVigente.where((p) => p.id != _antes?.id).fold(0, (s, p) => s + p.pagoMenores) + _total;
    final empleado = _empleado;

    return [
      const IconoClaro(Icons.badge_outlined),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(_corrige ? 'Corregir a una persona' : 'Agregar persona'),
      Text(_ev.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
      TextoClaro('${_ev.folio} · ${cuandoDeEvento(_ev.inicia, _ev.termina)}'),
      const SizedBox(height: AppSpacing.lg),
      if (porPuesto.isEmpty)
        const TextoClaro('Todavía no hay nadie en el evento.')
      else
        for (final MapEntry(:key, :value) in porPuesto.entries) RenglonDelAzul(key, value == 1 ? '1 persona' : '$value personas'),
      const SizedBox(height: AppSpacing.lg),
      VidrioDelAzul(
        titulo: 'Personal hasta ahora',
        valor: importeEnPantalla(hastaAhora),
        nota: 'lo que cuesta el personal del evento, con esta persona',
      ),
      if (!_deFuera && empleado != null) ...[
        const SizedBox(height: AppSpacing.md),
        VidrioDelAzul(
          key: const Key('persona-agenda'),
          titulo: '${empleado.nombre} esos días',
          valor: switch (_agenda) {
            null => 'Leyendo…',
            [] => 'Libre',
            final a => a.length == 1 ? '1 turno en otro evento' : '${a.length} turnos en otros eventos',
          },
          nota: switch (_agenda) {
            null || [] => 'no tiene turnos en otros eventos del día antes al día después',
            final a => [for (final t in a.take(3)) '${t.folio} · ${diaDeEvento(t.entra)} ${turnoEnTexto(t.entra, t.sale)}'].join('\n'),
          },
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final o = _opciones;
    final empleados = _empleadosPorElegir;
    final pagados = _turnos.where((t) => t.pagado && t.enNomina == null).length;
    final enNomina = _turnos.where((t) => t.enNomina != null).toList();

    return cuadroDeDosLados(
      alAzul: _alAzul(),
      titulo: 'Quién va',
      boton: _corrige ? 'Guardar los cambios' : 'Agregar al evento',
      sePuede: o != null,
      cuerpo: [
        if (_noSeLeyeron)
          Row(
            children: [
              Expanded(
                child: Text(
                  'No se pudieron leer los puestos y los empleados.',
                  style: AppTypography.caption.copyWith(color: context.colors.error),
                ),
              ),
              TextButton(onPressed: _leer, child: const Text('Intentar de nuevo')),
            ],
          ),
        if (!_corrige)
          Align(
            alignment: Alignment.centerLeft,
            child: Segmentos(
              children: [
                Segmento(
                  key: const Key('persona-empleado'),
                  texto: 'Un empleado',
                  marcado: !_deFuera,
                  alPulsar: () => cambia(['employeeId', 'externalName'], () => _deFuera = false),
                ),
                Segmento(
                  key: const Key('persona-de-fuera'),
                  texto: 'Alguien de fuera',
                  marcado: _deFuera,
                  alPulsar: () => cambia(['employeeId', 'externalName', 'payMode'], () => _deFuera = true),
                ),
              ],
            ),
          ),
        if (_deFuera)
          EnFila([
            RisegTextField(
              key: const Key('persona-nombre'),
              label: 'Nombre *',
              controller: _nombre,
              errorText: falta('externalName'),
              inputFormatters: [LengthLimitingTextInputFormatter(200)],
              onChanged: (_) => cambia(['externalName']),
            ),
            RisegTextField(
              key: const Key('persona-telefono'),
              label: 'Teléfono (opcional)',
              controller: _telefono,
              keyboardType: TextInputType.phone,
              inputFormatters: [LengthLimitingTextInputFormatter(30)],
              onChanged: (_) => cambia(const []),
            ),
          ])
        else
          RisegSelect<String>(
            key: const Key('persona-empleado-elegido'),
            label: 'Empleado *',
            value: _empleadoId,
            hint: o == null ? 'Leyendo…' : (empleados.isEmpty ? 'No hay empleados activos por agregar' : 'Elige al empleado'),
            errorText: falta('employeeId'),
            helperText: _corrige ? 'La persona no cambia: para poner a otra, quita a ésta y agrega a la otra.' : null,
            enabled: !_corrige && o != null && empleados.isNotEmpty,
            items: [
              for (final e in empleados)
                RisegSelectItem(
                  value: e.id,
                  label: e.nombre,
                  icono: Icons.person_outline,
                  detalle: ['No. ${e.numero}', if (e.puesto case final p?) p, if (e.servicio case final s?) s].join(' · '),
                ),
            ],
            onChanged: (v) {
              cambia(['employeeId'], () => _empleadoId = v);
              if (v != null) _leerAgenda(v);
            },
          ),
        EnFila([
          RisegSelect<String>(
            key: const Key('persona-puesto'),
            label: 'Puesto en el evento *',
            value: _puestoId,
            hint: o == null ? 'Leyendo…' : (o.puestos.isEmpty ? 'No hay puestos: se agregan en Personal' : 'Elige el puesto'),
            errorText: falta('positionId'),
            enabled: o != null && o.puestos.isNotEmpty,
            items: [
              for (final p in o?.puestos ?? const <PuestoParaEvento>[])
                RisegSelectItem(value: p.id, label: p.nombre, detalle: p.area.isEmpty ? null : p.area),
            ],
            onChanged: (v) => cambia(['positionId'], () => _puestoId = v),
          ),
          RisegTextField(
            key: const Key('persona-tarifa'),
            label: 'Pago acordado * (${_base.unidad})',
            controller: _tarifa,
            errorText: falta('rateMinor'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => cambia(['rateMinor']),
          ),
        ]),
        _losTurnos(),
        if (pagados > 0)
          CajaDeAviso(
            key: const Key('persona-pagados'),
            tono: TonoDeAviso.info,
            mensaje: '${pagados == 1 ? 'Un turno ya se pagó' : '$pagados turnos ya se pagaron'}: no se mueven. Para '
                'cambiarlos, primero se revierte su pago.',
          ),
        if (enNomina.isNotEmpty)
          CajaDeAviso(
            key: const Key('persona-en-nomina'),
            tono: TonoDeAviso.info,
            mensaje: '${enNomina.length == 1 ? 'Un turno ya está' : '${enNomina.length} turnos ya están'} en la nómina '
                '${{for (final t in enNomina) t.enNomina}.join(', ')}, cerrada: se le paga con ella y no se mueve. Para '
                'cambiarlo, primero se cancela esa nómina.',
          ),
        if (!_deFuera)
          Row(
            children: [
              const Expanded(child: Text('Cómo se le paga', style: AppTypography.body)),
              Segmentos(
                children: [
                  for (final c in ComoSeLePaga.values)
                    Segmento(
                      key: Key('persona-${c.codigo}'),
                      texto: c.nombre,
                      marcado: _como == c,
                      alPulsar: () => cambia(['payMode'], () => _como = c),
                    ),
                ],
              ),
            ],
          ),
        if (falta('payMode') case final x?) Text(x, style: AppTypography.caption.copyWith(color: context.colors.error)),
        Text(
          _deFuera || _como == ComoSeLePaga.aparte
              ? 'Aparte: se le paga desde aquí, con «Pagar al personal», y sale de una cuenta o caja como egreso.'
              : 'Con su nómina: cada turno entra solo a la nómina de su periodo, como «Evento ${widget.detalle.evento.folio}». '
                    'Cuando esa nómina se cierra, el turno ya no se mueve.',
          key: const Key('persona-como-nota'),
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
        RisegTextField(
          key: const Key('persona-nota'),
          label: 'Notas (opcional)',
          hint: 'Ej. lleva su uniforme',
          controller: _nota,
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) => cambia(const []),
        ),
        if (_corrige)
          RisegTextField(
            key: const Key('persona-motivo'),
            label: 'Por qué se corrige (opcional)',
            controller: _motivo,
            helperText: 'Queda en el historial del evento.',
            inputFormatters: [LengthLimitingTextInputFormatter(500)],
          ),
      ],
    );
  }
}

// ===========================================================================
// Pagar al personal
// ===========================================================================

class _PagarAlPersonal extends StatefulWidget {
  const _PagarAlPersonal({required this.donde, required this.detalle});

  final DondeEventos donde;
  final DetalleDeEvento detalle;

  @override
  State<_PagarAlPersonal> createState() => _PagarAlPersonalState();
}

class _PagarAlPersonalState extends State<_PagarAlPersonal>
    with
        DeclaraSuTrabajoSinGuardar<_PagarAlPersonal>,
        CuadroQueGuarda<_PagarAlPersonal>,
        ConCamposDeEvento<_PagarAlPersonal>,
        _DeDondeSale<_PagarAlPersonal> {
  Evento get _ev => widget.detalle.evento;

  /// A quienes se les paga desde aquí y todavía se les debe algo.
  late final List<PersonaDeEvento> _aparte = [
    for (final p in widget.detalle.personalVigente)
      if (p.como == ComoSeLePaga.aparte && p.porPagarMenores > 0) p,
  ];

  late final List<PersonaDeEvento> _conNomina = [
    for (final p in widget.detalle.personalVigente)
      if (p.como == ComoSeLePaga.nomina && p.porPagarMenores > 0) p,
  ];

  late final Set<String> _marcados = {for (final p in _aparte) p.id};

  late final String _alAbrir = _escrito;

  String get _escrito => [deDonde, ..._marcados.toList()..sort()].join('|');

  @override
  DondeEventos get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'pagar-personal';

  @override
  String get queSePierde => 'el pago al personal de ${_ev.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  Set<String> get camposConLugar => const {'staffIds', 'accountId', 'cardId', 'form', 'occurredOn'};

  @override
  int get sale => _aparte.where((p) => _marcados.contains(p.id)).fold(0, (s, p) => s + p.porPagarMenores);

  @override
  Map<String, String> get faltas => {
    if (_marcados.isEmpty) 'staffIds': 'Marca a quién se le paga.',
    ...faltasDelPago(),
  };

  @override
  void initState() {
    super.initState();
    _alAbrir;
    leerOpciones();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.pagarAlPersonal(
      widget.donde.empresaId,
      _ev.id,
      [for (final p in _aparte) if (_marcados.contains(p.id)) p.id],
      pagoPorGuardar,
      version: _ev.version,
    );

    if (!mounted) return;
    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  Widget _persona(PersonaDeEvento p, {required bool marcable}) {
    final turnos = p.turnosVigentes.where((t) => t.porPagar).toList();

    return Row(
      key: Key('pagar-personal-${p.id}'),
      spacing: AppSpacing.sm,
      children: [
        Expanded(
          child: RisegCheckbox(
            // La nota no se acomoda en dos renglones: va corta, y lo demás en la etiqueta.
            label: [p.nombre, p.puesto, if (marcable) turnos.length == 1 ? '1 turno' : '${turnos.length} turnos'].join(' · '),
            value: marcable && _marcados.contains(p.id),
            enabled: marcable && !guardando,
            nota: marcable ? null : 'con su nómina',
            onChanged: (v) => cambia(['staffIds', 'accountId', 'cardId'], () => v ? _marcados.add(p.id) : _marcados.remove(p.id)),
          ),
        ),
        Text(
          importeEnPantalla(p.porPagarMenores),
          style: AppTypography.bodyStrong.copyWith(
            fontFeatures: AppTypography.dataFeatures,
            color: marcable ? null : context.colors.textMuted,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final porPagar = _aparte.fold(0, (s, p) => s + p.porPagarMenores);
    final enNomina = _conNomina.fold(0, (s, p) => s + p.porPagarMenores);
    final n = _marcados.length;
    final todos = n == _aparte.length;

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.groups_outlined),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('Pagar al personal'),
        Text(_ev.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro('${_ev.folio} · ${diaDeEvento(_ev.inicia)}'),
        const SizedBox(height: AppSpacing.lg),
        RenglonDelAzul('Por pagar aparte', importeEnPantalla(porPagar)),
        RenglonDelAzul('Con su nómina', importeEnPantalla(enNomina)),
        RenglonDelAzul('Se paga hoy', importeEnPantalla(sale), resaltado: true),
        const SizedBox(height: AppSpacing.lg),
        VidrioDelAzul(
          titulo: 'Sale de',
          valor: switch ((conTarjeta, cuenta, tarjeta)) {
            (true, _, final t?) => t.etiqueta,
            (false, final c?, _) => c.etiqueta,
            _ => 'Elige de dónde',
          },
          nota: n == 0 ? 'marca a quién se le paga' : 'un egreso por persona, con su nombre',
        ),
      ],
      titulo: 'A quién se le paga',
      boton: n == 0 ? 'Pagar' : (n == 1 ? 'Pagar a 1 persona' : 'Pagar a $n personas'),
      sePuede: opciones != null && _aparte.isNotEmpty,
      cuerpo: [
        Container(
          key: const Key('pagar-personal-lista'),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: AppRadius.mdRadius,
            border: Border.all(color: falta('staffIds') == null ? colors.borderSubtle : colors.error),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.xs,
            children: [
              if (_aparte.isEmpty)
                Text('No hay a quién pagarle aparte: ya se les pagó a todos.', style: AppTypography.body.copyWith(color: colors.textMuted))
              else
                RisegCheckbox(
                  key: const Key('pagar-personal-todos'),
                  label: 'Todos',
                  value: todos,
                  enabled: !guardando,
                  onChanged: (_) => cambia(['staffIds', 'accountId', 'cardId'], () {
                    if (todos) {
                      _marcados.clear();
                    } else {
                      _marcados.addAll(_aparte.map((p) => p.id));
                    }
                  }),
                ),
              for (final p in _aparte) _persona(p, marcable: true),
              for (final p in _conNomina) _persona(p, marcable: false),
              if (falta('staffIds') case final x?) Text(x, style: AppTypography.caption.copyWith(color: colors.error)),
            ],
          ),
        ),
        ...camposDelPago('pagar-personal'),
        CajaDeAviso(
          key: const Key('pagar-personal-aviso'),
          tono: TonoDeAviso.info,
          mensaje: [
            'A cada persona se le pagan todos sus turnos por pagar, con un egreso a su nombre en Finanzas.',
            if (_conNomina.isNotEmpty)
              '${_conNomina.length == 1 ? 'A 1 persona' : 'A ${_conNomina.length} personas'} se le paga con su nómina: no '
                  'sale de aquí.',
            'Si fue un error, el pago se revierte desde el evento, con su motivo.',
          ].join(' '),
        ),
      ],
    );
  }
}

// ===========================================================================
// Agregar o corregir un otro costo
// ===========================================================================

class _Costo extends StatefulWidget {
  const _Costo({required this.donde, required this.detalle, required this.antes});

  final DondeEventos donde;
  final DetalleDeEvento detalle;
  final CostoDeEvento? antes;

  @override
  State<_Costo> createState() => _CostoState();
}

class _CostoState extends State<_Costo> with DeclaraSuTrabajoSinGuardar<_Costo>, CuadroQueGuarda<_Costo>, ConCamposDeEvento<_Costo> {
  Evento get _ev => widget.detalle.evento;
  CostoDeEvento? get _antes => widget.antes;

  late final _concepto = TextEditingController(text: _antes?.concepto ?? '');
  late final _detalle = TextEditingController(text: _antes?.detalle ?? '');
  late final _cuanto = TextEditingController(text: _antes == null ? '' : textoDeMenores(_antes!.importeMenores));
  late DiaDeNegocio? _dia = _antes?.dia ?? DiaDeNegocio(_ev.inicia.year, _ev.inicia.month, _ev.inicia.day);
  final _motivo = TextEditingController();

  late final String _alAbrir = _escrito;

  String get _escrito => [_concepto.text, _detalle.text, _cuanto.text, _dia?.enTexto].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'costo';

  @override
  String get queSePierde => _antes == null ? 'el costo que agregabas a ${_ev.folio}' : 'lo que corregiste del costo';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  Set<String> get camposConLugar => const {'concept', 'occurredOn', 'amountMinor'};

  int? get _menores => menoresDeTexto(_cuanto.text);

  @override
  Map<String, String> get faltas => {
    if (_concepto.text.trim().isEmpty) 'concept': 'Escribe qué es: transporte, alimentos, renta de equipo, material…',
    if (_dia == null) 'occurredOn': 'Elige la fecha.',
    if (_menores case null || <= 0) 'amountMinor': 'Escribe cuánto cuesta.',
  };

  @override
  void initState() {
    super.initState();
    _alAbrir;
  }

  @override
  void dispose() {
    for (final c in [_concepto, _detalle, _cuanto, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final c = CostoPorGuardar(concepto: _concepto.text, detalle: _detalle.text, dia: _dia!, importeMenores: _menores!);
    final (r, e) = (widget.donde.repositorio, widget.donde.empresaId);

    final hecho = switch (_antes) {
      final a? => await r.corregirCosto(e, _ev.id, a.id, c, version: _ev.version, motivo: _motivo.text),
      null => await r.agregarCosto(e, _ev.id, c, version: _ev.version),
    };

    if (!mounted) return;
    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final otros = widget.detalle.costos.where((c) => c.vigente && c.id != _antes?.id).fold(0, (s, c) => s + c.importeMenores);
    final pagado = _antes?.pagoId != null;

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.receipt_outlined),
        const SizedBox(height: AppSpacing.lg),
        RotuloClaro(_antes == null ? 'Otro costo' : 'Corregir el costo'),
        Text(_ev.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro('${_ev.folio} · ${diaDeEvento(_ev.inicia)}'),
        const SizedBox(height: AppSpacing.lg),
        RenglonDelAzul('Otros costos', importeEnPantalla(otros)),
        RenglonDelAzul('Éste', importeEnPantalla(_menores ?? 0)),
        RenglonDelAzul('Con éste', importeEnPantalla(otros + (_menores ?? 0)), resaltado: true),
        const SizedBox(height: AppSpacing.lg),
        const VidrioDelAzul(
          titulo: 'Después',
          valor: 'Se paga desde aquí',
          nota: 'de una cuenta, una caja o una tarjeta; o se deja por pagar',
        ),
      ],
      titulo: 'El costo',
      boton: _antes == null ? 'Agregar el costo' : 'Guardar los cambios',
      altoMinimo: 560,
      cuerpo: [
        RisegTextField(
          key: const Key('costo-concepto'),
          label: 'Concepto *',
          hint: 'Ej. Transporte del personal',
          controller: _concepto,
          errorText: falta('concept'),
          inputFormatters: [LengthLimitingTextInputFormatter(200)],
          onChanged: (_) => cambia(['concept']),
        ),
        RisegTextField(
          key: const Key('costo-detalle'),
          label: 'Detalle (opcional)',
          hint: 'Ej. 2 camionetas, ida y vuelta',
          controller: _detalle,
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) => cambia(const []),
        ),
        EnFila([
          CampoDeFecha(
            key: const Key('costo-dia'),
            etiqueta: 'Fecha *',
            dia: _dia,
            puedeSerFuturo: true,
            falta: falta('occurredOn'),
            alElegir: (d) => cambia(['occurredOn'], () => _dia = d),
          ),
          RisegTextField(
            key: const Key('costo-cuanto'),
            label: 'Monto *',
            controller: _cuanto,
            errorText: falta('amountMinor'),
            enabled: !pagado,
            helperText: pagado ? 'Ya se pagó: para cambiar el monto, primero se revierte su pago.' : null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => cambia(['amountMinor']),
          ),
        ]),
        if (_antes != null)
          RisegTextField(
            key: const Key('costo-motivo'),
            label: 'Por qué se corrige (opcional)',
            controller: _motivo,
            helperText: 'Queda en el historial del evento.',
            inputFormatters: [LengthLimitingTextInputFormatter(500)],
          ),
      ],
    );
  }
}

// ===========================================================================
// Pagar un otro costo
// ===========================================================================

class _PagarCosto extends StatefulWidget {
  const _PagarCosto({required this.donde, required this.detalle, required this.costo});

  final DondeEventos donde;
  final DetalleDeEvento detalle;
  final CostoDeEvento costo;

  @override
  State<_PagarCosto> createState() => _PagarCostoState();
}

class _PagarCostoState extends State<_PagarCosto>
    with
        DeclaraSuTrabajoSinGuardar<_PagarCosto>,
        CuadroQueGuarda<_PagarCosto>,
        ConCamposDeEvento<_PagarCosto>,
        _DeDondeSale<_PagarCosto> {
  Evento get _ev => widget.detalle.evento;
  CostoDeEvento get _c => widget.costo;

  late final String _alAbrir = deDonde;

  @override
  DondeEventos get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'pagar-costo';

  @override
  String get queSePierde => 'el pago de ${_c.concepto}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && deDonde != _alAbrir;

  @override
  Set<String> get camposConLugar => const {'accountId', 'cardId', 'form', 'occurredOn'};

  @override
  int get sale => _c.importeMenores;

  @override
  Map<String, String> get faltas => faltasDelPago();

  @override
  void initState() {
    super.initState();
    _alAbrir;
    leerOpciones();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.pagarCosto(widget.donde.empresaId, _ev.id, _c.id, pagoPorGuardar, version: _ev.version);

    if (!mounted) return;
    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    alAzul: [
      const IconoClaro(Icons.payments_outlined),
      const SizedBox(height: AppSpacing.lg),
      const RotuloClaro('Pagar un costo'),
      Text(_c.concepto, style: AppTypography.heading2.copyWith(color: Colors.white)),
      TextoClaro([_ev.folio, if (_c.detalle case final d?) d].join(' · ')),
      const SizedBox(height: AppSpacing.lg),
      RenglonDelAzul('Monto', importeEnPantalla(_c.importeMenores), resaltado: true),
      RenglonDelAzul('Fecha del costo', fechaDeNegocioCorta(_c.dia)),
      const SizedBox(height: AppSpacing.lg),
      VidrioDelAzul(titulo: 'Sale de', valor: notaDeDonde == null ? 'Elige de dónde' : importeEnPantalla(sale), nota: notaDeDonde ?? ''),
    ],
    titulo: 'Con qué se paga',
    boton: 'Pagar ${importeEnPantalla(_c.importeMenores)}',
    sePuede: opciones != null,
    cuerpo: [
      ...camposDelPago('pagar-costo'),
      const CajaDeAviso(
        key: Key('pagar-costo-aviso'),
        tono: TonoDeAviso.info,
        mensaje: 'Se crea un egreso en Finanzas ligado a este evento. Si fue un error, el pago se revierte desde el '
            'evento, con su motivo, y el costo vuelve a «Por pagar».',
      ),
    ],
  );
}

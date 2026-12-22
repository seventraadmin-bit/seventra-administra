/// **NÓMINA 8B** — los cuadros de revisar una nómina: el renglón de una persona (p8c-2, p8c-3,
/// p8c-4 y p8c-7), actualizar desde Personal (p8c-5), cerrar (p8c-6) y cancelar.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../eventuales/web/presentation/dialogos_de_personal.dart' show turnoEnTexto;
import '../../../eventuales/web/presentation/piezas_de_eventos.dart' show diaDeEvento;
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart' show AvisoDeDinero, TonoDelAviso;
import '../modelos/nomina.dart';
import 'dialogos_de_nomina.dart';
import 'piezas_de_descuento.dart' show OpcionConCirculo;
import 'piezas_de_personal.dart';

/// Qué se puede hacer con el renglón: revisarlo en borrador, corregirlo ya cerrado, o sólo verlo.
enum ModoDelRenglon { revisar, corregir, ver }

const _maximoDeAjustes = 20;
const _maximoDelConcepto = 120;
const _maximoDeLasNotas = 1000;

String _dinero(int menores, String moneda) => importeEnPantalla(menores, moneda);

String _personas(int n) => n == 1 ? '1 persona' : '$n personas';

// ===========================================================================
// El renglón de una persona
// ===========================================================================

/// Devuelve la nómina como quedó, o nulo si no se guardó nada.
Future<DetalleDeNomina?> mostrarRenglonDeNomina(
  BuildContext context, {
  required DondeDeNomina? donde,
  required DetalleDeNomina nomina,
  required RenglonDeNomina renglon,
  required ModoDelRenglon modo,
  ValueChanged<String>? alVerExpediente,
}) {
  if (modo == ModoDelRenglon.ver || donde == null) {
    return showDialog<DetalleDeNomina>(
      context: context,
      builder: (_) => _RenglonParaVer(nomina: nomina, renglon: renglon, alVerExpediente: alVerExpediente),
    );
  }

  return mostrarCuadro(
    context,
    _Renglon(
      donde: donde,
      nomina: nomina,
      renglon: renglon,
      corregir: modo == ModoDelRenglon.corregir,
      alVerExpediente: alVerExpediente,
    ),
  );
}

/// Lo de una falta cubierta mientras se captura.
class _DecisionEnCaptura {
  _DecisionEnCaptura(FaltaCubierta f)
    : decision = f.decision,
      otro = f.otroMenores != null,
      monto = TextEditingController(text: f.otroMenores == null ? '' : textoDeMenores(f.otroMenores!)),
      motivo = TextEditingController(text: f.motivo ?? '');

  String decision;
  bool otro;
  final TextEditingController monto;
  final TextEditingController motivo;

  bool get conOtro => decision == 'descontar' && otro;

  void dispose() {
    monto.dispose();
    motivo.dispose();
  }
}

/// NÓMINA 8D — lo de un pago de un descuento que no alcanza, mientras se captura.
class _CobroEnCaptura {
  _CobroEnCaptura(CobroDelRenglon c)
    : decision = c.decision,
      cuanto = TextEditingController(text: c.parteMenores == null ? '' : textoDeMenores(c.parteMenores!)),
      porque = TextEditingController(text: c.motivo ?? '');

  DecisionDeCobro? decision;
  final TextEditingController cuanto;
  final TextEditingController porque;

  int? get parteMenores => menoresDeTexto(cuanto.text);

  /// Una parte es más que nada y menos que el pago completo.
  bool parteValida(int pagoMenores) =>
      decision != DecisionDeCobro.parte || ((parteMenores ?? 0) > 0 && parteMenores! < pagoMenores);

  void dispose() {
    cuanto.dispose();
    porque.dispose();
  }
}

/// Lo de un bono mientras se captura.
class _BonoEnCaptura {
  _BonoEnCaptura(BonoDelRenglon b) : aMano = b.aMano, motivo = TextEditingController(text: b.motivoAMano ?? '');

  String? aMano;
  final TextEditingController motivo;
}

class _Renglon extends StatefulWidget {
  const _Renglon({
    required this.donde,
    required this.nomina,
    required this.renglon,
    required this.corregir,
    this.alVerExpediente,
  });

  final DondeDeNomina donde;
  final DetalleDeNomina nomina;
  final RenglonDeNomina renglon;
  final bool corregir;
  final ValueChanged<String>? alVerExpediente;

  @override
  State<_Renglon> createState() => _RenglonState();
}

class _RenglonState extends State<_Renglon>
    with DeclaraSuTrabajoSinGuardar<_Renglon>, CuadroQueGuarda<_Renglon> {
  RenglonDeNomina get _r => widget.renglon;

  late final _decisiones = [for (final f in _r.faltasCubiertas) _DecisionEnCaptura(f)];
  late final _faltas = TextEditingController(text: _r.porDia ? '' : '${_r.faltas}');
  late bool _faltasOtro = _r.faltasOtroMenores != null;
  late final _faltasMonto = TextEditingController(
    text: _r.faltasOtroMenores == null ? '' : textoDeMenores(_r.faltasOtroMenores!),
  );
  late final _faltasMotivo = TextEditingController(text: _r.faltasMotivo ?? '');
  late final _dias = TextEditingController(text: _r.porDia ? '${_r.diasTrabajados ?? 0}' : '');
  late final _bonos = [for (final b in _r.bonos) _BonoEnCaptura(b)];

  /// NÓMINA 8D — por pago de descuento; si al recalcular aparece otro, se agrega.
  late final _cobros = {for (final c in _r.cobros) c.pagoId: _CobroEnCaptura(c)};
  late final _ajustes = [..._r.ajustes];
  late final _notas = TextEditingController(text: _r.notas ?? '');
  final _motivo = TextEditingController();

  // El ajuste que se está agregando.
  bool _agregando = false;
  bool _nuevoEsPago = true;
  final _nuevoConcepto = TextEditingController();
  final _nuevoMonto = TextEditingController();
  bool _nuevoConFaltas = false;

  bool _quitando = false;

  /// Cómo va a quedar, según el motor.
  late RenglonDeNomina _vista = _r;
  String? _problemaDeVista;
  Timer? _espera;
  int _lectura = 0;

  late final String _inicial = _huella();

  @override
  void dispose() {
    _espera?.cancel();
    for (final d in _decisiones) {
      d.dispose();
    }
    for (final b in _bonos) {
      b.motivo.dispose();
    }
    for (final c in _cobros.values) {
      c.dispose();
    }
    _faltas.dispose();
    _faltasMonto.dispose();
    _faltasMotivo.dispose();
    _dias.dispose();
    _notas.dispose();
    _motivo.dispose();
    _nuevoConcepto.dispose();
    _nuevoMonto.dispose();
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_huella() != _inicial || _motivo.text.trim().isNotEmpty);

  @override
  String get queSePierde => 'lo que capturaste en el renglón de ${_r.nombre}';

  @override
  String get llave => 'renglon';

  // --- lo capturado --------------------------------------------------------

  int? get _faltasCapturadas => _r.porDia ? 0 : int.tryParse(_faltas.text.trim().isEmpty ? '0' : _faltas.text.trim());

  int? get _diasCapturados => _r.porDia ? int.tryParse(_dias.text.trim()) : null;

  bool get _faltasConOtro => !_r.porDia && (_faltasCapturadas ?? 0) > 0 && _faltasOtro;

  String? get _faltaEnFaltas => switch (_faltasCapturadas) {
    null => 'Escribe un número.',
    final n when n > _r.diasPagables => 'En este periodo tiene ${_r.diasPagables} días: no puede faltar más.',
    _ => null,
  };

  String? get _faltaEnDias => switch (_diasCapturados) {
    null => 'Escribe cuántos días trabajó.',
    final n when n > _r.diasPagables => 'Van de 0 a ${_r.diasPagables}.',
    _ => null,
  };

  bool _otroListo(TextEditingController monto, TextEditingController motivo) =>
      menoresDeTexto(monto.text) != null && motivo.text.trim().isNotEmpty;

  /// Lo que basta para que el motor pueda calcularlo.
  bool get _calculable =>
      (_r.porDia ? _faltaEnDias == null : _faltaEnFaltas == null) &&
      _decisiones.every((d) => !d.conOtro || menoresDeTexto(d.monto.text) != null) &&
      (!_faltasConOtro || menoresDeTexto(_faltasMonto.text) != null) &&
      _cobrosVistos.every((c) => _cobro(c).parteValida(c.pagoMenores));

  /// NÓMINA 8D — los pagos de descuentos como los calculó el motor la última vez.
  List<CobroDelRenglon> get _cobrosVistos => _vista.cobros.isEmpty ? _r.cobros : _vista.cobros;

  _CobroEnCaptura _cobro(CobroDelRenglon c) => _cobros.putIfAbsent(c.pagoId, () => _CobroEnCaptura(c));

  @override
  bool get listo =>
      _calculable &&
      _decisiones.every((d) => !d.conOtro || _otroListo(d.monto, d.motivo)) &&
      (!_faltasConOtro || _otroListo(_faltasMonto, _faltasMotivo)) &&
      _bonos.every((b) => b.aMano == null || b.motivo.text.trim().isNotEmpty) &&
      (!widget.corregir || _motivo.text.trim().isNotEmpty);

  CapturaDelRenglon _captura({bool paraVer = false}) => CapturaDelRenglon(
    version: widget.nomina.version,
    decisiones: [
      for (final (i, f) in _r.faltasCubiertas.indexed)
        (
          tiempoExtraId: f.tiempoExtraId,
          decision: _decisiones[i].decision,
          otroMenores: _decisiones[i].conOtro ? menoresDeTexto(_decisiones[i].monto.text) : null,
          motivo: _decisiones[i].conOtro && _decisiones[i].motivo.text.trim().isNotEmpty
              ? _decisiones[i].motivo.text.trim()
              : (_decisiones[i].conOtro && paraVer ? '—' : null),
        ),
    ],
    faltas: _r.porDia ? null : _faltasCapturadas ?? 0,
    faltasOtroMenores: _faltasConOtro ? menoresDeTexto(_faltasMonto.text) : null,
    faltasMotivo: !_faltasConOtro
        ? null
        : _faltasMotivo.text.trim().isNotEmpty
        ? _faltasMotivo.text.trim()
        : (paraVer ? '—' : null),
    diasTrabajados: _diasCapturados,
    bonos: [
      for (final (i, b) in _bonos.indexed)
        (
          posicion: i,
          aMano: b.aMano,
          motivo: b.aMano == null
              ? null
              : b.motivo.text.trim().isNotEmpty
              ? b.motivo.text.trim()
              : (paraVer ? '—' : null),
        ),
    ],
    ajustes: _ajustes,
    notas: _notas.text.trim(),
    motivo: widget.corregir && !paraVer ? _motivo.text.trim() : null,
    // EN UNA CERRADA lo que se cobra ya no cambia: se mueve desde el descuento.
    cobros: widget.corregir
        ? null
        : [
            for (final MapEntry(key: id, value: c) in _cobros.entries)
              if (c.decision case final d?)
                (
                  pagoId: id,
                  decision: d,
                  parteMenores: d == DecisionDeCobro.parte ? c.parteMenores : null,
                  motivo: c.porque.text.trim().isEmpty ? null : c.porque.text.trim(),
                ),
          ],
  );

  /// Lo capturado, para saber si cambió algo (sin el motivo de la corrección).
  String _huella() => jsonEncode(_captura(paraVer: true).enJson);

  /// Cada cambio: se repinta, y en un momento el motor dice cómo queda.
  void _cambio() {
    setState(() {});
    _espera?.cancel();
    if (!_calculable) return;
    _espera = Timer(const Duration(milliseconds: 350), _probar);
  }

  Future<void> _probar() async {
    final lectura = ++_lectura;
    final d = widget.donde;
    final probado = await d.repositorio.probarRenglon(
      d.empresaId,
      widget.nomina.id,
      _r.empleadoId,
      _captura(paraVer: true),
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      switch (probado) {
        case Ok(:final value):
          _vista = value;
          _problemaDeVista = null;
        case Err(:final failure):
          _problemaDeVista = MensajesHumanos.deMutacion(failure);
      }
    });
  }

  @override
  Future<void> mandar() async {
    _espera?.cancel();
    final d = widget.donde;
    final hecho = await d.repositorio.guardarRenglon(d.empresaId, widget.nomina.id, _r.empleadoId, _captura());

    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  Future<void> _quitar() async {
    setState(() {
      guardando = true;
      rechazo = null;
    });

    final d = widget.donde;
    final hecho = await d.repositorio.quitarRenglon(
      d.empresaId,
      widget.nomina.id,
      _r.empleadoId,
      version: widget.nomina.version,
    );

    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  void _anadirAjuste() {
    final monto = menoresDeTexto(_nuevoMonto.text);
    final concepto = _nuevoConcepto.text.trim();

    if (monto == null || monto <= 0 || concepto.isEmpty) {
      setState(() => _nuevoConFaltas = true);
      return;
    }

    _ajustes.add(AjusteDelRenglon(esPago: _nuevoEsPago, concepto: concepto, montoMenores: monto));
    _nuevoConcepto.clear();
    _nuevoMonto.clear();
    _agregando = false;
    _nuevoConFaltas = false;
    _cambio();
  }

  // --- el cuadro -----------------------------------------------------------

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    alAzul: [
      ..._azulDelRenglon(widget.nomina, _vista, antes: _r),
      if (_problemaDeVista case final p?) ...[
        const SizedBox(height: AppSpacing.sm),
        TextoClaro(p),
      ],
    ],
    titulo: widget.corregir ? 'Corregir su renglón' : 'Su renglón',
    boton: widget.corregir ? 'Guardar corrección' : 'Guardar',
    sePuede: !guardando,
    cuerpo: [
      if (widget.corregir)
        const CajaDeAviso(
          key: Key('renglon-cerrada'),
          tono: TonoDeAviso.info,
          mensaje:
              'Esta nómina ya está cerrada. Lo que cambies se guarda como corrección, con su motivo, y '
              'queda en el historial.',
        ),
      if (_r.porRevisar case final motivo?) _porRevisar(motivo),
      if (_r.faltasCubiertas.isNotEmpty) _faltasCubiertas(),
      if (_r.porDia) _diasTrabajados() else _otrasFaltas(),
      if (_r.bonos.isNotEmpty) _seccionDeBonos(),
      if (_r.turnosDeEventos.isNotEmpty) _turnosDeEventos(),
      if (_cobrosVistos.isNotEmpty) _descuentosProgramados(),
      _otrosPagos(),
      RisegTextField(
        key: const Key('renglon-notas'),
        label: 'Notas (opcional)',
        controller: _notas,
        minLines: 1,
        maxLines: 3,
        inputFormatters: [LengthLimitingTextInputFormatter(_maximoDeLasNotas)],
        onChanged: (_) => _cambio(),
      ),
      if (widget.corregir) campoDelMotivo('¿Por qué se corrige?', _motivo),
      if (widget.alVerExpediente case final ver?)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('renglon-expediente'),
            onPressed: guardando
                ? null
                : () async {
                    final salir = await _puedeSalir();
                    if (!salir || !context.mounted) return;
                    yaQuedo = true;
                    Navigator.of(context).pop();
                    ver(_r.empleadoId);
                  },
            icon: const Icon(Icons.badge_outlined, size: 18),
            label: const Text('Ver su expediente'),
          ),
        ),
    ],
  );

  Future<bool> _puedeSalir() => seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

  Widget _porRevisar(String motivo) => _Seccion(
    llave: 'renglon-por-revisar',
    titulo: 'Quedó «Por revisar»',
    hijos: [
      _Nota(motivo),
      if (!widget.corregir)
        if (_quitando)
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const _Nota('Se quita de esta nómina y ya no vuelve a entrar al actualizar.'),
              RisegButton(
                key: const Key('renglon-quitar-si'),
                label: 'Sí, quitarla',
                variant: RisegButtonVariant.danger,
                loading: guardando,
                onPressed: guardando ? null : _quitar,
              ),
              RisegButton(
                label: 'No',
                variant: RisegButtonVariant.ghost,
                onPressed: guardando ? null : () => setState(() => _quitando = false),
              ),
            ],
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: RisegButton(
              key: const Key('renglon-quitar'),
              label: 'Quitar de esta nómina',
              icon: Icons.person_remove_outlined,
              variant: RisegButtonVariant.secondary,
              onPressed: guardando ? null : () => setState(() => _quitando = true),
            ),
          ),
    ],
  );

  /// EVENTUALES 12B — sus turnos de eventos «con su nómina». Aquí sólo se ven: entran solos y se
  /// corrigen en el evento, que pone al día esta nómina mientras sea borrador.
  Widget _turnosDeEventos() => _Seccion(
    llave: 'renglon-eventos',
    titulo: 'Turnos de eventos',
    hijos: [
      for (final t in _r.turnosDeEventos)
        _Linea(
          '${t.eventoCodigo} · ${t.eventoNombre}',
          _dinero(t.pagoMenores, _r.moneda),
          debajo: '${t.puesto} · ${diaDeEvento(t.inicia)}, ${turnoEnTexto(t.inicia, t.termina)}',
        ),
      const _Nota('Entran solos con su nómina. Para cambiarlos, se corrigen en el evento.'),
    ],
  );

  /// NÓMINA 8D (p8e-4) — los pagos de sus préstamos y descuentos. Si no le alcanza, se decide
  /// aquí qué se cobra; lo que no, pasa al final de su plan.
  Widget _descuentosProgramados() {
    final cobros = _cobrosVistos;
    final moneda = _r.moneda;
    String dinero(int m) => _dinero(m, moneda);

    return _Seccion(
      llave: 'renglon-descuentos',
      titulo: 'Descuentos programados',
      hijos: [
        for (final (i, c) in cobros.indexed) ...[
          if (i > 0) const Divider(height: 1),
          ..._unCobro(i, c, cobros, dinero),
        ],
      ],
    );
  }

  List<Widget> _unCobro(int i, CobroDelRenglon c, List<CobroDelRenglon> cobros, String Function(int) dinero) {
    final x = _cobro(c);
    final sePuedeDecidir = !widget.corregir && (c.porDecidir || x.decision != null);

    // LO QUE ALCANZA: lo que le toca antes de descuentos, menos lo que cobran los demás.
    final otros = cobros.where((o) => o.pagoId != c.pagoId).fold(0, (s, o) => s + o.cobraMenores);
    final alcanza = (_vista.antesDeDescuentosMenores - otros).clamp(0, c.pagoMenores);

    void elegir(DecisionDeCobro d) {
      x.decision = d;
      _cambio();
    }

    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${c.folio} · ${c.queEs}', style: AppTypography.bodyStrong),
                _Nota(
                  [
                    if (c.concepto case final k?) k,
                    c.cualPago,
                    'saldo ${dinero(c.saldoMenores)}',
                  ].join(' · '),
                ),
              ],
            ),
          ),
          Text(dinero(c.pagoMenores), style: AppTypography.bodyStrong),
        ],
      ),
      if (!sePuedeDecidir)
        _Nota(switch (c.decision) {
          null => 'Se cobra completo.',
          DecisionDeCobro.alcance => 'Se cobra lo que alcanzó: ${dinero(c.cobraMenores)}.',
          DecisionDeCobro.parte => 'Se cobra una parte: ${dinero(c.cobraMenores)}.',
          DecisionDeCobro.no => 'Esta vez no se cobra: pasa al final de su plan.',
        })
      else ...[
        if (c.porDecidir)
          AvisoDeDinero(
            key: Key('renglon-cobro-$i-aviso'),
            tono: TonoDelAviso.ambar,
            titulo: 'No le alcanza el pago de esta ${_periodo()}',
            detalle:
                'Le tocan ${dinero(alcanza)} y el ${c.cualPago} de su descuento es de '
                '${dinero(c.pagoMenores)}. Decide qué hacer: lo que no se cobre ahora se agrega al '
                'final de su plan.',
          ),
        OpcionConCirculo(
          key: Key('renglon-cobro-$i-alcance'),
          titulo: 'Cobrar lo que alcance: ${dinero(alcanza)}',
          detalle: 'Le queda ${dinero(0)} a pagar · ${dinero(c.pagoMenores - alcanza)} pasan al final',
          elegida: x.decision == DecisionDeCobro.alcance,
          alElegir: () => elegir(DecisionDeCobro.alcance),
        ),
        OpcionConCirculo(
          key: Key('renglon-cobro-$i-parte'),
          titulo: 'Cobrar una parte',
          detalle: 'Tú dices cuánto · el resto pasa al final',
          elegida: x.decision == DecisionDeCobro.parte,
          alElegir: () => elegir(DecisionDeCobro.parte),
        ),
        if (x.decision == DecisionDeCobro.parte)
          Padding(
            padding: const EdgeInsets.only(left: 34),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 260,
                child: CampoDeImporte(
                  key: Key('renglon-cobro-$i-cuanto'),
                  etiqueta: 'Cuánto',
                  campo: x.cuanto,
                  falta: x.parteValida(c.pagoMenores) || !conFaltas && x.cuanto.text.isEmpty
                      ? null
                      : 'Más de ${dinero(0)} y menos de ${dinero(c.pagoMenores)}.',
                  alCambiar: _cambio,
                ),
              ),
            ),
          ),
        OpcionConCirculo(
          key: Key('renglon-cobro-$i-no'),
          titulo: 'Esta vez no',
          detalle: 'Los ${dinero(c.pagoMenores)} completos pasan al final de su plan',
          elegida: x.decision == DecisionDeCobro.no,
          alElegir: () => elegir(DecisionDeCobro.no),
        ),
        RisegTextField(
          key: Key('renglon-cobro-$i-porque'),
          label: 'Por qué (opcional)',
          controller: x.porque,
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
          onChanged: (_) => _cambio(),
        ),
        if (x.decision != null && !c.porDecidir)
          _Nota(
            'Así queda: se cobran ${dinero(c.cobraMenores)}'
            '${c.pasaAlFinalMenores > 0 ? ' y ${dinero(c.pasaAlFinalMenores)} pasan al final de su plan' : ''}. '
            'Queda en el historial del renglón y en el del descuento.',
          )
        else if (x.decision == null)
          const _Nota('Falta decidir: sin decisión la nómina no se puede cerrar.'),
      ],
    ];
  }

  /// «semana», «quincena» o «nómina».
  String _periodo() => switch (widget.nomina.frecuencia) {
    FrecuenciaDeNomina.semanal => 'semana',
    FrecuenciaDeNomina.quincenal => 'quincena',
    _ => 'nómina',
  };

  Widget _faltasCubiertas() => _Seccion(
    llave: 'renglon-cubiertas',
    titulo: 'Faltas cubiertas con tiempo extra',
    derecha: 'Nunca se descuentan solas',
    hijos: [
      for (final (i, f) in _r.faltasCubiertas.indexed) ...[
        if (i > 0) const Divider(height: 1),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${nombreDelDiaDeLaSemana(f.dia.comoFechaLocal.weekday)} ${diaYMes(f.dia)}',
                  style: AppTypography.bodyStrong,
                ),
                _Nota(
                  [
                    if (f.cubrio case final c?) 'Lo cubrió $c',
                    f.folio,
                    'ya se pagó en Tiempos extra',
                  ].join(' · '),
                ),
              ],
            ),
            Pildoras<String>(
              llave: 'renglon-falta-$i',
              opciones: const [('descontar', 'Descontar'), ('no_descontar', 'No descontar')],
              elegida: _decisiones[i].decision,
              alElegir: (v) {
                _decisiones[i].decision = v;
                _cambio();
              },
            ),
          ],
        ),
        if (_decisiones[i].decision == 'descontar') ...[
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const _Nota('Cuánto se descuenta'),
              Pildoras<bool>(
                llave: 'renglon-falta-$i-cuanto',
                opciones: [(false, 'Un día de sueldo · ${_dinero(_r.unaFaltaMenores, _r.moneda)}'), (true, 'Otro')],
                elegida: _decisiones[i].otro,
                alElegir: (v) {
                  _decisiones[i].otro = v;
                  _cambio();
                },
              ),
            ],
          ),
          if (_decisiones[i].otro)
            _ImporteYMotivo(
              llave: 'renglon-falta-$i',
              monto: _decisiones[i].monto,
              motivo: _decisiones[i].motivo,
              conFaltas: conFaltas,
              alCambiar: _cambio,
            ),
        ],
        if (_decisiones[i].decision == 'pendiente')
          const _Nota('Falta decidir: sin decisión la nómina no se puede cerrar.'),
      ],
    ],
  );

  Widget _otrasFaltas() {
    final n = _faltasCapturadas ?? 0;

    return _Seccion(
      llave: 'renglon-otras-faltas',
      titulo: 'Otras faltas',
      hijos: [
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 160,
              child: RisegTextField(
                key: const Key('renglon-faltas'),
                label: 'Faltas sin cubrir',
                controller: _faltas,
                errorText: _faltaEnFaltas,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
                onChanged: (_) => _cambio(),
              ),
            ),
            if (n == 0)
              _Nota(
                'Se propone un día de sueldo por falta: ${_dinero(_r.unaFaltaMenores, _r.moneda)}. Con «Otro» '
                'escribes el importe y el motivo.',
              )
            else
              Pildoras<bool>(
                llave: 'renglon-faltas-cuanto',
                opciones: [
                  (false, '${n == 1 ? 'Un día' : '$n días'} de sueldo · ${_dinero(_r.unaFaltaMenores * n, _r.moneda)}'),
                  (true, 'Otro'),
                ],
                elegida: _faltasOtro,
                alElegir: (v) {
                  _faltasOtro = v;
                  _cambio();
                },
              ),
          ],
        ),
        if (_faltasConOtro)
          _ImporteYMotivo(
            llave: 'renglon-faltas',
            monto: _faltasMonto,
            motivo: _faltasMotivo,
            conFaltas: conFaltas,
            alCambiar: _cambio,
          ),
      ],
    );
  }

  Widget _diasTrabajados() => _Seccion(
    llave: 'renglon-dias-trabajados',
    titulo: 'Días trabajados',
    hijos: [
      Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 160,
            child: RisegTextField(
              key: const Key('renglon-dias'),
              label: 'Días trabajados',
              controller: _dias,
              errorText: _faltaEnDias,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
              onChanged: (_) => _cambio(),
            ),
          ),
          _Nota(
            'Cobra por día: ${_dinero(_r.tarifaDiariaMenores ?? 0, _r.moneda)}. Se propusieron los días que '
            'tuvo asignados; van de 0 a ${_r.diasPagables}.',
          ),
        ],
      ),
    ],
  );

  Widget _seccionDeBonos() => _Seccion(
    llave: 'renglon-bonos',
    titulo: 'Bonos',
    hijos: [
      for (final (i, b) in _r.bonos.indexed) ...[
        if (i > 0) const Divider(height: 1),
        _bono(i, b),
      ],
    ],
  );

  Widget _bono(int i, BonoDelRenglon b) {
    final captura = _bonos[i];
    final nombre = b.acordado ? 'Bono acordado' : b.nombre;

    // COMO VA A QUEDAR, no como se abrió: al descontar una falta, el bono se pierde y lo que se
    // ofrece es devolverlo.
    final v = i < _vista.bonos.length ? _vista.bonos[i] : b;
    final sinFaltas = v.aMano == null && v.loPerdio;
    final queLePasa = switch (captura.aMano) {
      'devuelto' => 'Se le devuelve con motivo.',
      'quitado' => 'Se le quita con motivo.',
      _ when sinFaltas => '${b.reglaEnPalabras}: con sus faltas ya no le toca completo.',
      _ when b.nominalMenores == 0 && b.mensual => 'Va en el pago del mes que le toca, no en este.',
      _ when b.nominalMenores == 0 => 'No toca en este pago.',
      _ => b.reglaEnPalabras,
    };

    final Widget derecha = switch (captura.aMano) {
      final _? => TextButton(
        key: Key('renglon-bono-$i-deshacer'),
        onPressed: () {
          captura.aMano = null;
          _cambio();
        },
        child: const Text('Deshacer'),
      ),
      null when sinFaltas => TextButton(
        key: Key('renglon-bono-$i-devolver'),
        onPressed: () {
          captura.aMano = 'devuelto';
          _cambio();
        },
        child: const Text('Devolverlo con motivo'),
      ),
      null when v.montoMenores > 0 => TextButton(
        key: Key('renglon-bono-$i-quitar'),
        onPressed: () {
          captura.aMano = 'quitado';
          _cambio();
        },
        child: const Text('Quitarlo con motivo'),
      ),
      null => const Etiqueta('No toca', tono: TonoDeEtiqueta.gris),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.nominalMenores > 0 ? '$nombre · ${_dinero(b.nominalMenores, _r.moneda)}' : nombre,
                    style: AppTypography.bodyStrong,
                  ),
                  _Nota(queLePasa),
                ],
              ),
            ),
            derecha,
          ],
        ),
        if (captura.aMano != null)
          RisegTextField(
            key: Key('renglon-bono-$i-motivo'),
            label: captura.aMano == 'devuelto' ? '¿Por qué se devuelve?' : '¿Por qué se quita?',
            controller: captura.motivo,
            errorText: conFaltas && captura.motivo.text.trim().isEmpty ? 'Escribe por qué.' : null,
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => _cambio(),
          ),
      ],
    );
  }

  Widget _otrosPagos() {
    final colors = context.colors;
    final conceptoFalta = _nuevoConFaltas && _nuevoConcepto.text.trim().isEmpty ? 'Escribe el concepto.' : null;
    final montoFalta = _nuevoConFaltas && (menoresDeTexto(_nuevoMonto.text) ?? 0) <= 0 ? 'Escribe el importe.' : null;

    return _Seccion(
      llave: 'renglon-ajustes',
      titulo: 'Otros pagos y descuentos',
      accion: _agregando || _ajustes.length >= _maximoDeAjustes
          ? null
          : TextButton.icon(
              key: const Key('renglon-agregar'),
              onPressed: () => setState(() => _agregando = true),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Agregar'),
            ),
      hijos: [
        if (_ajustes.isEmpty && !_agregando) const _Nota('Ninguno.'),
        for (final (i, a) in _ajustes.indexed)
          Row(
            key: Key('renglon-ajuste-$i'),
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.concepto, style: AppTypography.body),
                    _Nota([
                      a.esPago ? 'Pago' : 'Descuento',
                      if (a.agregadoPor case final p?) 'agregó $p',
                      if (a.agregadoEl case final c?) fechaYHora(c),
                    ].join(' · ')),
                  ],
                ),
              ),
              Text(
                '${a.esPago ? '+' : '−'} ${_dinero(a.montoMenores, _r.moneda)}',
                style: AppTypography.bodyStrong.copyWith(color: a.esPago ? colors.success : colors.error),
              ),
              IconButton(
                key: Key('renglon-ajuste-$i-quitar'),
                tooltip: 'Quitar',
                onPressed: () {
                  _ajustes.removeAt(i);
                  _cambio();
                },
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        if (_agregando) ...[
          Pildoras<bool>(
            llave: 'renglon-ajuste-tipo',
            opciones: const [(true, 'Pago'), (false, 'Descuento')],
            elegida: _nuevoEsPago,
            alElegir: (v) => setState(() => _nuevoEsPago = v),
          ),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              SizedBox(
                width: 280,
                child: RisegTextField(
                  key: const Key('renglon-ajuste-concepto'),
                  label: 'Concepto',
                  hint: _nuevoEsPago ? 'Ej. apoyo de transporte' : 'Ej. uniforme extraviado',
                  controller: _nuevoConcepto,
                  errorText: conceptoFalta,
                  inputFormatters: [LengthLimitingTextInputFormatter(_maximoDelConcepto)],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(
                width: 160,
                child: CampoDeImporte(
                  key: const Key('renglon-ajuste-monto'),
                  etiqueta: 'Importe',
                  campo: _nuevoMonto,
                  falta: montoFalta,
                  alCambiar: () => setState(() {}),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: AppSpacing.sm,
            children: [
              RisegButton(
                label: 'No agregar',
                variant: RisegButtonVariant.ghost,
                onPressed: () => setState(() {
                  _agregando = false;
                  _nuevoConFaltas = false;
                  _nuevoConcepto.clear();
                  _nuevoMonto.clear();
                }),
              ),
              RisegButton(
                key: const Key('renglon-ajuste-anadir'),
                label: _nuevoEsPago ? 'Agregar pago' : 'Agregar descuento',
                variant: RisegButtonVariant.secondary,
                onPressed: _anadirAjuste,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// El renglón de una nómina que sólo se ve: pagada, cancelada o sin permiso de cambiarla.
class _RenglonParaVer extends StatelessWidget {
  const _RenglonParaVer({required this.nomina, required this.renglon, this.alVerExpediente});

  final DetalleDeNomina nomina;
  final RenglonDeNomina renglon;
  final ValueChanged<String>? alVerExpediente;

  @override
  Widget build(BuildContext context) {
    final r = renglon;
    final colors = context.colors;

    return CuadroDeDosLados(
      alAzul: _azulDelRenglon(nomina, r),
      titulo: 'Su renglón',
      cuerpo: [
        if (r.porRevisar case final m?) CajaDeAviso(mensaje: 'Por revisar: $m'),
        if (r.faltasCubiertas.isNotEmpty)
          _Seccion(
            llave: 'ver-cubiertas',
            titulo: 'Faltas cubiertas con tiempo extra',
            hijos: [
              for (final f in r.faltasCubiertas)
                _Linea(
                  '${nombreDelDiaDeLaSemana(f.dia.comoFechaLocal.weekday)} ${diaYMes(f.dia)} · ${f.folio}',
                  switch (f.decision) {
                    'descontar' => 'Se descuenta ${_dinero(f.descuentoMenores, r.moneda)}',
                    'no_descontar' => 'No se descuenta',
                    _ => 'Sin decidir',
                  },
                  debajo: f.motivo,
                ),
            ],
          ),
        if (r.porDia)
          _Seccion(
            llave: 'ver-dias',
            titulo: 'Días trabajados',
            hijos: [_Linea('Trabajó', '${r.diasTrabajados ?? 0} de ${r.diasPagables}')],
          )
        else if (r.faltas > 0)
          _Seccion(
            llave: 'ver-faltas',
            titulo: 'Otras faltas',
            hijos: [_Linea(r.faltas == 1 ? '1 falta' : '${r.faltas} faltas', '', debajo: r.faltasMotivo)],
          ),
        if (r.bonos.isNotEmpty)
          _Seccion(
            llave: 'ver-bonos',
            titulo: 'Bonos',
            hijos: [
              for (final b in r.bonos)
                _Linea(
                  b.acordado ? 'Bono acordado' : b.nombre,
                  _dinero(b.montoMenores, r.moneda),
                  debajo: b.motivoAMano ?? b.reglaEnPalabras,
                ),
            ],
          ),
        if (r.turnosDeEventos.isNotEmpty)
          _Seccion(
            llave: 'ver-eventos',
            titulo: 'Turnos de eventos',
            hijos: [
              for (final t in r.turnosDeEventos)
                _Linea(
                  '${t.eventoCodigo} · ${t.eventoNombre}',
                  '+ ${_dinero(t.pagoMenores, r.moneda)}',
                  debajo: '${t.puesto} · ${diaDeEvento(t.inicia)}, ${turnoEnTexto(t.inicia, t.termina)}',
                ),
            ],
          ),
        if (r.cobros.isNotEmpty)
          _Seccion(
            llave: 'ver-descuentos',
            titulo: 'Descuentos programados',
            hijos: [
              for (final c in r.cobros)
                _Linea(
                  '${c.folio} · ${c.queEs} · ${c.cualPago}',
                  c.porDecidir ? 'Por decidir' : '− ${_dinero(c.cobraMenores, r.moneda)}',
                  debajo: [
                    if (c.pasaAlFinalMenores > 0)
                      '${_dinero(c.pasaAlFinalMenores, r.moneda)} pasan al final de su plan',
                    if (c.motivo case final m?) m,
                  ].join(' · '),
                ),
            ],
          ),
        if (r.ajustes.isNotEmpty)
          _Seccion(
            llave: 'ver-ajustes',
            titulo: 'Otros pagos y descuentos',
            hijos: [
              for (final a in r.ajustes)
                _Linea(a.concepto, '${a.esPago ? '+' : '−'} ${_dinero(a.montoMenores, r.moneda)}'),
            ],
          ),
        if (r.notas case final n? when n.isNotEmpty)
          _Seccion(llave: 'ver-notas', titulo: 'Notas', hijos: [Text(n, style: AppTypography.body)]),
        if (nomina.estado == EstadoDeNomina.cerrada)
          Text(
            'Está cerrada: para cambiar algo se necesita el permiso de corregir nóminas.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
      ],
      botones: [
        if (alVerExpediente case final ver?)
          RisegButton(
            label: 'Ver su expediente',
            variant: RisegButtonVariant.ghost,
            onPressed: () {
              Navigator.of(context).pop();
              ver(r.empleadoId);
            },
          ),
        RisegButton(
          key: const Key('renglon-cerrar'),
          label: 'Cerrar',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// El lado azul del renglón: cómo queda, con lo que el motor calculó.
List<Widget> _azulDelRenglon(DetalleDeNomina n, RenglonDeNomina r, {RenglonDeNomina? antes}) {
  final otrasFaltas = r.descuentoPorFaltasMenores -
      r.faltasCubiertas.where((f) => f.seDescuenta).fold<int>(0, (s, f) => s + f.descuentoMenores);

  return [
    Row(
      spacing: AppSpacing.md,
      children: [
        InicialesRedondas(id: r.empleadoId, nombre: r.nombre, lado: 44),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.nombre, style: AppTypography.heading3.copyWith(color: Colors.white)),
              TextoClaro('No. ${r.numero}'),
            ],
          ),
        ),
      ],
    ),
    const SizedBox(height: AppSpacing.lg),
    RotuloClaro(periodoDeNominaEnPalabras(n.frecuencia, n.inicio, n.fin)),
    const SizedBox(height: AppSpacing.xs),
    _Claro(
      r.porDia
          ? 'Sueldo · ${r.diasTrabajados ?? 0} días de ${_dinero(r.tarifaDiariaMenores ?? 0, r.moneda)}'
          : 'Sueldo · ${r.diasPagables} días',
      _dinero(r.sueldoMenores, r.moneda),
    ),
    for (final b in r.bonos)
      if (b.nominalMenores > 0 || b.montoMenores > 0)
        _Claro(
          b.acordado ? 'Bono acordado' : b.nombre,
          _dinero(b.montoMenores, r.moneda),
          tachado: b.montoMenores != b.nominalMenores ? _dinero(b.nominalMenores, r.moneda) : null,
        ),
    for (final f in r.faltasCubiertas)
      if (f.seDescuenta) _Claro('Falta del ${diaYMes(f.dia)}', '− ${_dinero(f.descuentoMenores, r.moneda)}'),
    if (otrasFaltas > 0)
      _Claro(r.faltas == 1 ? '1 falta' : '${r.faltas} faltas', '− ${_dinero(otrasFaltas, r.moneda)}'),
    for (final a in r.ajustes)
      _Claro(a.concepto, '${a.esPago ? '+' : '−'} ${_dinero(a.montoMenores, r.moneda)}'),
    // EVENTUALES 12B — sus turnos de eventos, uno por evento.
    for (final MapEntry(key: evento, value: turnos) in r.turnosPorEvento.entries)
      _Claro(
        'Evento $evento · ${turnos.length == 1 ? '1 turno' : '${turnos.length} turnos'}',
        _dinero(turnos.fold(0, (s, t) => s + t.pagoMenores), r.moneda),
      ),
    // NÓMINA 8D — sus préstamos y descuentos, después de todo lo demás.
    if (r.cobros.isNotEmpty) ...[
      _Claro('Antes de descuentos', _dinero(r.antesDeDescuentosMenores, r.moneda)),
      for (final c in r.cobros)
        _Claro(
          [c.folio, if (c.concepto case final k?) k.toLowerCase() else c.queEs.toLowerCase()].join(' · '),
          c.porDecidir ? 'por decidir' : '− ${_dinero(c.cobraMenores, r.moneda)}',
        ),
    ],
    const SizedBox(height: AppSpacing.md),
    if (r.descuentosPorDecidir > 0)
      const Vidrio(
        'Le toca',
        key: Key('renglon-le-toca'),
        valor: 'por decidir',
        nota: 'la nómina no se cierra hasta decidirlo',
        grande: true,
      )
    else
      Vidrio(
        'Le toca',
        key: const Key('renglon-le-toca'),
        valor: _dinero(r.totalMenores, r.moneda),
        nota: antes != null && antes.totalMenores != r.totalMenores
            ? 'Antes de estos cambios: ${_dinero(antes.totalMenores, r.moneda)}'
            : null,
        grande: true,
      ),
    if (!r.porDia && r.diaDeSueldoMenores > 0) ...[
      const SizedBox(height: AppSpacing.md),
      TextoClaro('Día de sueldo: ${_dinero(r.diaDeSueldoMenores, r.moneda)} · reglas de «${n.calendario}».'),
    ],
  ];
}

// ===========================================================================
// Actualizar desde Personal (p8c-5)
// ===========================================================================

Future<DetalleDeNomina?> mostrarActualizarDesdePersonal(
  BuildContext context, {
  required DondeDeNomina donde,
  required DetalleDeNomina nomina,
}) => mostrarCuadro(context, _Actualizar(donde: donde, nomina: nomina));

class _Actualizar extends StatefulWidget {
  const _Actualizar({required this.donde, required this.nomina});

  final DondeDeNomina donde;
  final DetalleDeNomina nomina;

  @override
  State<_Actualizar> createState() => _ActualizarState();
}

class _ActualizarState extends State<_Actualizar>
    with DeclaraSuTrabajoSinGuardar<_Actualizar>, CuadroQueGuarda<_Actualizar> {
  CambiosDesdePersonal? _cambios;
  String? _problema;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final d = widget.donde;
    final leido = await d.repositorio.verQueCambiaDesdePersonal(d.empresaId, widget.nomina.id);

    if (!mounted) return;

    setState(() {
      switch (leido) {
        case Ok(:final value):
          _cambios = value;
        case Err(:final failure):
          _problema = MensajesHumanos.deEmpresa(failure);
      }
    });
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => false;

  @override
  String get queSePierde => 'la actualización';

  @override
  String get llave => 'actualizar';

  @override
  bool get listo => _cambios?.cambios.isNotEmpty ?? false;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final hecho = await d.repositorio.actualizarDesdePersonal(
      d.empresaId,
      widget.nomina.id,
      version: widget.nomina.version,
    );

    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.nomina;
    final c = _cambios;

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.sync),
        const SizedBox(height: AppSpacing.md),
        const RotuloClaro('Actualizar desde Personal'),
        Text('${n.folio} · ${n.calendario}', style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro(periodoDeNominaEnPalabras(n.frecuencia, n.inicio, n.fin)),
        const SizedBox(height: AppSpacing.md),
        if (c != null)
          Vidrio(
            'Total',
            key: const Key('actualizar-total'),
            valor: c.totalAntesMenores == c.totalDespuesMenores
                ? _dinero(c.totalAntesMenores, n.moneda)
                : '${_dinero(c.totalAntesMenores, n.moneda)} → ${_dinero(c.totalDespuesMenores, n.moneda)}',
            nota: c.personasAntes == c.personasDespues
                ? _personas(c.personasAntes)
                : '${_personas(c.personasAntes)} → ${c.personasDespues}',
            grande: true,
          ),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro('Sólo mientras está en borrador. Una nómina cerrada ya no cambia con Personal.'),
      ],
      titulo: 'Esto cambió en Personal',
      boton: 'Actualizar',
      sePuede: listo && !guardando,
      cuerpo: [
        if (_problema case final p?)
          Text(p, style: AppTypography.body.copyWith(color: context.colors.error))
        else if (c == null)
          const LinearProgressIndicator()
        else if (c.cambios.isEmpty)
          const _Nota('Nada cambió en Personal desde que se generó o actualizó: no hay nada que actualizar.')
        else
          for (final (i, k) in c.cambios.indexed) _CambioDePersonal(k, llave: 'actualizar-cambio-$i', moneda: n.moneda),
        const _Seccion(
          llave: 'actualizar-se-queda',
          titulo: 'Lo que capturaste a mano se queda',
          hijos: [
            _Nota(
              'Las faltas, las decisiones sobre faltas cubiertas, los bonos devueltos o quitados, los otros '
              'pagos y descuentos, los días trabajados y las notas. Sólo se recalcula lo que viene de Personal: '
              'los días, el sueldo y los bonos que nadie tocó.',
            ),
          ],
        ),
      ],
    );
  }
}

class _CambioDePersonal extends StatelessWidget {
  const _CambioDePersonal(this.cambio, {required this.llave, required this.moneda});

  final CambioDesdePersonal cambio;
  final String llave;
  final String moneda;

  @override
  Widget build(BuildContext context) {
    final k = cambio;
    final colors = context.colors;
    final (icono, titulo, color) = switch (k.tipo) {
      'entra' => (Icons.person_add_alt_outlined, 'Entra ${k.nombre} · No. ${k.numero}', colors.success),
      'sale' => (Icons.person_remove_outlined, 'Sale ${k.nombre} · No. ${k.numero}', colors.error),
      'por_revisar' => (Icons.help_outline, '${k.nombre} · queda «Por revisar»', colors.warning),
      _ => (Icons.trending_up, '${k.nombre} · cambia', colors.info),
    };
    final diferencia = switch ((k.antesMenores, k.despuesMenores)) {
      (final a?, final d?) when a != d => ' · ${d > a ? '+' : '−'} ${_dinero((d - a).abs(), moneda)}',
      (null, final d?) => ' · ${_dinero(d, moneda)}',
      (final a?, null) => ' · − ${_dinero(a, moneda)}',
      _ => '',
    };

    return Container(
      key: Key(llave),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(icono, size: 18, color: color),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong),
                _Nota('${k.detalle}$diferencia'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Cerrar (p8c-6)
// ===========================================================================

Future<DetalleDeNomina?> mostrarCerrarNomina(
  BuildContext context, {
  required DondeDeNomina donde,
  required DetalleDeNomina nomina,
}) => mostrarCuadro(context, _Cerrar(donde: donde, nomina: nomina));

class _Cerrar extends StatefulWidget {
  const _Cerrar({required this.donde, required this.nomina});

  final DondeDeNomina donde;
  final DetalleDeNomina nomina;

  @override
  State<_Cerrar> createState() => _CerrarState();
}

class _CerrarState extends State<_Cerrar> with DeclaraSuTrabajoSinGuardar<_Cerrar>, CuadroQueGuarda<_Cerrar> {
  DetalleDeNomina get _n => widget.nomina;

  List<RenglonDeNomina> get _sinDecidir => [for (final r in _n.renglones) if (r.pendientes > 0) r];
  List<RenglonDeNomina> get _porRevisar => [for (final r in _n.renglones) if (r.porRevisar != null) r];
  List<RenglonDeNomina> get _negativos => [for (final r in _n.renglones) if (r.totalMenores < 0) r];

  /// NÓMINA 8D — a quien no le alcanza un pago de un descuento y falta decidir.
  List<RenglonDeNomina> get _descuentosSinDecidir => [
    for (final r in _n.renglones)
      if (r.descuentosPorDecidir > 0) r,
  ];

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => false;

  @override
  String get queSePierde => 'el cierre';

  @override
  String get llave => 'cerrar';

  @override
  bool get listo =>
      _sinDecidir.isEmpty &&
      _descuentosSinDecidir.isEmpty &&
      _porRevisar.isEmpty &&
      _negativos.isEmpty &&
      _n.renglones.isNotEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final hecho = await d.repositorio.cerrar(d.empresaId, _n.id, version: _n.version);

    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  String _nombres(List<RenglonDeNomina> rs) => rs.map((r) => r.nombre).join(', ');

  @override
  Widget build(BuildContext context) {
    final n = _n;
    final decididas = [
      for (final r in n.renglones)
        for (final f in r.faltasCubiertas)
          if (!f.pendiente) '${r.nombre}: ${f.seDescuenta ? 'se descuenta' : 'no se descuenta'} la del ${diaYMes(f.dia)}',
    ];

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.lock_outline),
        const SizedBox(height: AppSpacing.md),
        const RotuloClaro('Cerrar nómina'),
        Text('${n.folio} · ${n.calendario}', style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro('${periodoDeNominaEnPalabras(n.frecuencia, n.inicio, n.fin)} · se paga el ${diaDePagoCorto(n.pago)}'),
        const SizedBox(height: AppSpacing.md),
        Vidrio(
          'Queda fija en',
          key: const Key('cerrar-total'),
          valor: _dinero(n.totalMenores, n.moneda),
          nota: 'a ${_personas(n.renglones.length)}',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro('Cerrar no paga: el pago, con su egreso en Finanzas y el PDF de dispersión, es el siguiente paso.'),
      ],
      titulo: 'Antes de cerrar',
      boton: 'Cerrar nómina',
      sePuede: listo && !guardando,
      cuerpo: [
        _Revision(
          llave: 'cerrar-faltas',
          bien: _sinDecidir.isEmpty,
          titulo: _sinDecidir.isEmpty
              ? 'Todas las faltas cubiertas tienen decisión'
              : 'Faltan decisiones de faltas cubiertas',
          detalle: _sinDecidir.isEmpty
              ? (decididas.isEmpty ? 'No hubo faltas cubiertas.' : decididas.join(' · '))
              : 'Decide en su renglón: ${_nombres(_sinDecidir)}.',
        ),
        if (_n.renglones.any((r) => r.cobros.isNotEmpty))
          _Revision(
            llave: 'cerrar-descuentos',
            bien: _descuentosSinDecidir.isEmpty,
            titulo: _descuentosSinDecidir.isEmpty
                ? 'Los préstamos y descuentos alcanzan o ya se decidió'
                : 'A algunos pagos de préstamos o descuentos no les alcanza',
            detalle: _descuentosSinDecidir.isEmpty
                ? null
                : 'Decide qué se cobra en su renglón: ${_nombres(_descuentosSinDecidir)}.',
          ),
        _Revision(
          llave: 'cerrar-por-revisar',
          bien: _porRevisar.isEmpty,
          titulo: _porRevisar.isEmpty ? 'Nadie quedó «Por revisar»' : 'Hay quien quedó «Por revisar»',
          detalle: _porRevisar.isEmpty ? null : 'Revisa o quita de la nómina a: ${_nombres(_porRevisar)}.',
        ),
        _Revision(
          llave: 'cerrar-negativos',
          bien: _negativos.isEmpty,
          titulo: _negativos.isEmpty ? 'Ningún total queda en negativo' : 'Hay totales en negativo',
          detalle: _negativos.isEmpty ? null : _nombres(_negativos),
        ),
        _Revision(
          llave: 'cerrar-fuera',
          bien: true,
          titulo: n.fuera.isEmpty ? 'Nadie quedó fuera' : 'Quienes quedaron fuera tienen su motivo',
          detalle: n.fuera.isEmpty
              ? null
              : '${_personas(n.fuera.length)}: ${[for (final f in n.fuera) '${f.nombre}, ${f.motivo.toLowerCase()}'].join(' · ')}',
        ),
        const _Seccion(
          llave: 'cerrar-al-cerrar',
          titulo: 'Al cerrar',
          hijos: [
            _Nota(
              'Los importes quedan fijos y ya no cambian con Personal. Si después hay que cambiar algo, se '
              'corrige con motivo y queda en el historial. Si falta una decisión, el botón no se activa y '
              'aquí se dice cuál.',
            ),
          ],
        ),
      ],
    );
  }
}

class _Revision extends StatelessWidget {
  const _Revision({required this.llave, required this.bien, required this.titulo, this.detalle});

  final String llave;
  final bool bien;
  final String titulo;
  final String? detalle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      key: Key(llave),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.md,
        children: [
          Icon(
            bien ? Icons.check_circle : Icons.error,
            key: Key('$llave-${bien ? 'bien' : 'falta'}'),
            size: 22,
            color: bien ? colors.success : colors.warning,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong),
                if (detalle case final d?) _Nota(d),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Cancelar
// ===========================================================================

Future<DetalleDeNomina?> mostrarCancelarNomina(
  BuildContext context, {
  required DondeDeNomina donde,
  required DetalleDeNomina nomina,
}) => mostrarCuadro(context, _Cancelar(donde: donde, nomina: nomina));

class _Cancelar extends StatefulWidget {
  const _Cancelar({required this.donde, required this.nomina});

  final DondeDeNomina donde;
  final DetalleDeNomina nomina;

  @override
  State<_Cancelar> createState() => _CancelarState();
}

class _CancelarState extends State<_Cancelar>
    with DeclaraSuTrabajoSinGuardar<_Cancelar>, CuadroQueGuarda<_Cancelar> {
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.trim().isNotEmpty;

  @override
  String get queSePierde => 'el motivo de la cancelación';

  @override
  String get llave => 'cancelar-nomina';

  @override
  bool get listo => _motivo.text.trim().isNotEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final n = widget.nomina;
    final hecho = await d.repositorio.cancelarNomina(d.empresaId, n.id, version: n.version, motivo: _motivo.text);

    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.nomina;

    return cuadro(
      titulo: 'Cancelar la nómina ${n.folio}',
      subtitulo: 'No se borra: queda en la pestaña de canceladas, con su motivo y su historial.',
      boton: 'Cancelar nómina',
      salir: 'Volver',
      destruye: true,
      cuerpo: [
        _Nota(
          n.cerrada
              ? 'Está cerrada pero sin pagar: al cancelarla, su periodo queda libre para generar otra.'
              : 'Su periodo queda libre para generar otra. Lo capturado en sus renglones se queda en ella.',
        ),
        campoDelMotivo('¿Por qué la cancelas?', _motivo),
      ],
    );
  }
}

// ===========================================================================
// Piezas
// ===========================================================================

/// Un bloque blanco con su título, como en las imágenes.
class _Seccion extends StatelessWidget {
  const _Seccion({required this.llave, required this.titulo, required this.hijos, this.derecha, this.accion});

  final String llave;
  final String titulo;
  final List<Widget> hijos;

  /// Una nota a la derecha del título.
  final String? derecha;

  /// Un botón a la derecha del título.
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      key: Key(llave),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            children: [
              Expanded(child: Text(titulo, style: AppTypography.bodyStrong)),
              if (derecha case final d?) _Nota(d),
              if (accion case final a?) a,
            ],
          ),
          ...hijos,
        ],
      ),
    );
  }
}

/// «Otro»: el importe y por qué.
class _ImporteYMotivo extends StatelessWidget {
  const _ImporteYMotivo({
    required this.llave,
    required this.monto,
    required this.motivo,
    required this.conFaltas,
    required this.alCambiar,
  });

  final String llave;
  final TextEditingController monto;
  final TextEditingController motivo;
  final bool conFaltas;
  final VoidCallback alCambiar;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.md,
    runSpacing: AppSpacing.sm,
    children: [
      SizedBox(
        width: 160,
        child: CampoDeImporte(
          key: Key('$llave-otro-monto'),
          etiqueta: 'Cuánto se descuenta',
          campo: monto,
          falta: monto.text.trim().isNotEmpty && menoresDeTexto(monto.text) == null
              ? 'Revisa el importe.'
              : conFaltas && menoresDeTexto(monto.text) == null
              ? 'Escribe el importe.'
              : null,
          alCambiar: alCambiar,
        ),
      ),
      SizedBox(
        width: 320,
        child: RisegTextField(
          key: Key('$llave-otro-motivo'),
          label: '¿Por qué ese importe?',
          controller: motivo,
          errorText: conFaltas && motivo.text.trim().isEmpty ? 'Escribe por qué.' : null,
          inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
          onChanged: (_) => alCambiar(),
        ),
      ),
    ],
  );
}

/// Un renglón del lado azul. Si cambió, el importe de antes va tachado.
class _Claro extends StatelessWidget {
  const _Claro(this.titulo, this.valor, {this.tachado});

  final String titulo;
  final String valor;
  final String? tachado;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.18)))),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Expanded(child: Text(titulo, style: AppTypography.body.copyWith(color: Colors.white))),
        if (tachado case final t?)
          Text(
            t,
            style: AppTypography.body.copyWith(
              color: AppColors.sobreAzulTexto,
              decoration: TextDecoration.lineThrough,
              decorationColor: AppColors.sobreAzulTexto,
            ),
          ),
        Text(valor, textAlign: TextAlign.right, style: AppTypography.bodyStrong.copyWith(color: Colors.white)),
      ],
    ),
  );
}

/// Un dato de sólo ver: a la izquierda qué es, a la derecha cuánto.
class _Linea extends StatelessWidget {
  const _Linea(this.titulo, this.valor, {this.debajo});

  final String titulo;
  final String valor;
  final String? debajo;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: AppTypography.body),
            if (debajo case final d? when d.isNotEmpty) _Nota(d),
          ],
        ),
      ),
      Text(valor, style: AppTypography.bodyStrong),
    ],
  );
}

class _Nota extends StatelessWidget {
  const _Nota(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) =>
      Text(texto, style: AppTypography.caption.copyWith(color: context.colors.textMuted));
}

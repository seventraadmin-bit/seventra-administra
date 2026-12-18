/// **NÓMINA 8A** — los cuadros: un calendario en tres pasos (p8b-2 a p8b-5), cambiar a varias
/// personas de calendario (p8b-6), generar una nómina (p8b-8), cancelar un calendario y ver
/// una nómina generada.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/nomina_repositorio_http.dart';
import '../modelos/nomina.dart';

typedef DondeDeNomina = ({NominaRepositorioHttp repositorio, String empresaId, GuardiaDeSalida guardia});

const _diasCortos = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

/// `jue 24/dic`.
String diaDePagoCorto(DiaDeNegocio d) => '${_diasCortos[d.comoFechaLocal.weekday - 1]} ${diaYMes(d)}';

// ===========================================================================
// Un calendario, en tres pasos
// ===========================================================================

/// Nuevo con [calendario] nulo; con él, corregirlo (pide motivo).
Future<CalendarioDeNomina?> mostrarCalendarioDeNomina(
  BuildContext context, {
  required DondeDeNomina donde,
  CalendarioDeNomina? calendario,
}) => mostrarCuadro(context, _Calendario(donde: donde, calendario: calendario));

class _Calendario extends StatefulWidget {
  const _Calendario({required this.donde, this.calendario});

  final DondeDeNomina donde;
  final CalendarioDeNomina? calendario;

  @override
  State<_Calendario> createState() => _CalendarioState();
}

class _BonoEnCaptura {
  _BonoEnCaptura({String nombre = '', String monto = '', this.cuando = CuandoSePagaElBono.cadaPago, this.conFaltas = BonoConFaltas.conUna})
    : nombre = TextEditingController(text: nombre),
      monto = TextEditingController(text: monto);

  final TextEditingController nombre;
  final TextEditingController monto;
  CuandoSePagaElBono cuando;
  BonoConFaltas conFaltas;

  void dispose() {
    nombre.dispose();
    monto.dispose();
  }
}

class _CalendarioState extends State<_Calendario> with DeclaraSuTrabajoSinGuardar<_Calendario> {
  final _hoy = DiaDeNegocio.hoy();
  late final ReglasDeCalendario? _antes = widget.calendario?.reglas;
  bool get _corrigiendo => widget.calendario != null;

  int _paso = 1;
  bool _guardando = false;
  bool _yaQuedo = false;
  bool _conFaltas = false;
  String? _rechazo;

  late final _nombre = TextEditingController(text: _antes?.nombre ?? '');
  late final _diasDespues = TextEditingController(text: '${_antes?.diasDespues ?? 3}');
  final _motivo = TextEditingController();

  late FrecuenciaDeNomina _frecuencia = _antes?.frecuencia ?? FrecuenciaDeNomina.semanal;
  late ReglaDePago _reglaDePago = _antes?.reglaDePago ?? ReglaDePago.diaDeLaSemana;
  late int _inicioDeSemana = _antes?.inicioDeSemana ?? 1;
  late int _diaDePago = _antes?.diaDePago ?? 5;
  late int _semanaDePago = _antes?.semanaDePago ?? 1;
  late int _diaDelMes = _antes?.diaDelMes ?? 20;
  late int _mesDePago = _antes?.mesDePago ?? 0;
  late int _segundoDiaDelMes = _antes?.segundoDiaDelMes ?? 5;
  late int _segundoMesDePago = _antes?.segundoMesDePago ?? 1;
  late SiCaeEnFestivo _siCaeEnFestivo = _antes?.siCaeEnFestivo ?? SiCaeEnFestivo.adelanta;
  late DiaNegocioOpcional _primerPeriodo = DiaNegocioOpcional(_antes?.primerPeriodo);
  late CalendarioPorDefecto _porDefecto = _antes?.porDefecto ?? CalendarioPorDefecto.ninguno;

  late DiaDeSueldo _diaDeSueldo = _antes?.diaDeSueldo ?? DiaDeSueldo.treinta;
  late PeriodoCompleto _periodoCompleto = _antes?.periodoCompleto ?? PeriodoCompleto.diasDelPeriodo;
  late DescuentoPorFalta _descuento = _antes?.descuentoPorFalta ?? DescuentoPorFalta.dia;

  late bool _conAcordado = _antes == null || _antes.bonoAcordado != null;
  late CuandoSePagaElBono _acordadoCuando = _antes?.bonoAcordado?.cuando ?? CuandoSePagaElBono.ultimoPagoDelMes;
  late BonoConFaltas _acordadoConFaltas = _antes?.bonoAcordado?.conFaltas ?? BonoConFaltas.conUna;
  late final List<_BonoEnCaptura> _otros = [
    for (final b in _antes?.otrosBonos ?? const <BonoDeCalendario>[])
      _BonoEnCaptura(
        nombre: b.nombre,
        monto: b.montoMenores == null ? '' : (b.montoMenores! / 100).toStringAsFixed(2),
        cuando: b.cuando,
        conFaltas: b.conFaltas,
      ),
  ];

  List<PeriodoDeNomina>? _fechas;
  String? _problemaDeFechas;
  Timer? _espera;
  int _consulta = 0;

  @override
  void initState() {
    super.initState();
    _primerPeriodo = DiaNegocioOpcional(_primerPeriodo.dia ?? _opcionesDelPrimerPeriodo().$2);
    _probarFechas();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _nombre.dispose();
    _diasDespues.dispose();
    _motivo.dispose();
    for (final b in _otros) {
      b.dispose();
    }
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => !_yaQuedo && (_corrigiendo || _nombre.text.trim().isNotEmpty);

  @override
  String get queSePierde => 'el calendario de pago';

  // --- Las reglas, como van quedando ---------------------------------------

  ReglasDeCalendario get _reglas {
    final regla = _reglaValida;
    return ReglasDeCalendario(
      nombre: _nombre.text,
      frecuencia: _frecuencia,
      primerPeriodo: _primerPeriodo.dia ?? _hoy,
      reglaDePago: regla,
      siCaeEnFestivo: _siCaeEnFestivo,
      inicioDeSemana: _frecuencia == FrecuenciaDeNomina.semanal ? _inicioDeSemana : null,
      diaDePago: regla == ReglaDePago.diaDeLaSemana ? _diaDePago : null,
      semanaDePago: regla == ReglaDePago.diaDeLaSemana ? _semanaDePago : null,
      diasDespues: regla == ReglaDePago.diasDespues ? int.tryParse(_diasDespues.text.trim()) : null,
      diaDelMes: regla == ReglaDePago.diaDelMes ? _diaDelMes : null,
      mesDePago: regla == ReglaDePago.diaDelMes ? _mesDePago : null,
      segundoDiaDelMes: regla == ReglaDePago.diaDelMes && _frecuencia == FrecuenciaDeNomina.quincenal
          ? _segundoDiaDelMes
          : null,
      segundoMesDePago: regla == ReglaDePago.diaDelMes && _frecuencia == FrecuenciaDeNomina.quincenal
          ? _segundoMesDePago
          : null,
      diaDeSueldo: _diaDeSueldo,
      periodoCompleto: _periodoCompleto,
      descuentoPorFalta: _descuento,
      porDefecto: _porDefecto,
      bonos: [
        if (_conAcordado)
          BonoDeCalendario(
            acordado: true,
            nombre: 'Bono acordado',
            montoMenores: null,
            cuando: _acordadoCuando,
            conFaltas: _acordadoConFaltas,
          ),
        for (final b in _otros)
          BonoDeCalendario(
            acordado: false,
            nombre: b.nombre.text,
            montoMenores: menoresDeTexto(b.monto.text),
            cuando: b.cuando,
            conFaltas: b.conFaltas,
          ),
      ],
    );
  }

  /// Las reglas de pago que tiene cada frecuencia.
  List<ReglaDePago> get _reglasPosibles => switch (_frecuencia) {
    FrecuenciaDeNomina.semanal => const [ReglaDePago.diaDeLaSemana, ReglaDePago.diasDespues],
    FrecuenciaDeNomina.catorcenal => const [ReglaDePago.diasDespues],
    _ => const [ReglaDePago.diaDelMes, ReglaDePago.diasDespues],
  };

  ReglaDePago get _reglaValida =>
      _reglasPosibles.contains(_reglaDePago) ? _reglaDePago : _reglasPosibles.first;

  /// Los inicios que se pueden elegir y el que se propone: el periodo de hoy.
  (List<DiaDeNegocio>, DiaDeNegocio) _opcionesDelPrimerPeriodo() {
    switch (_frecuencia) {
      case FrecuenciaDeNomina.semanal:
        final atras = (_hoy.comoFechaLocal.weekday - _inicioDeSemana + 7) % 7;
        final deHoy = _hoy.masDias(-atras);
        return ([for (var i = -6; i <= 8; i++) deHoy.masDias(7 * i)], deHoy);
      case FrecuenciaDeNomina.catorcenal:
        final atras = (_hoy.comoFechaLocal.weekday - 1) % 7;
        final deHoy = _hoy.masDias(-atras);
        return ([for (var i = -42; i <= 56; i++) deHoy.masDias(i)], deHoy);
      case FrecuenciaDeNomina.quincenal:
        final deHoy = DiaDeNegocio(_hoy.anio, _hoy.mes, _hoy.dia <= 15 ? 1 : 16);
        final opciones = <DiaDeNegocio>[];
        for (var m = -3; m <= 3; m++) {
          final fecha = DateTime(_hoy.anio, _hoy.mes + m);
          opciones
            ..add(DiaDeNegocio(fecha.year, fecha.month, 1))
            ..add(DiaDeNegocio(fecha.year, fecha.month, 16));
        }
        return (opciones, deHoy);
      case FrecuenciaDeNomina.mensual:
        final deHoy = DiaDeNegocio(_hoy.anio, _hoy.mes, 1);
        return (
          [
            for (var m = -3; m <= 3; m++)
              DiaDeNegocio(DateTime(_hoy.anio, _hoy.mes + m).year, DateTime(_hoy.anio, _hoy.mes + m).month, 1),
          ],
          deHoy,
        );
    }
  }

  String _periodoQueEmpieza(DiaDeNegocio inicio) {
    final fin = switch (_frecuencia) {
      FrecuenciaDeNomina.semanal => inicio.masDias(6),
      FrecuenciaDeNomina.catorcenal => inicio.masDias(13),
      FrecuenciaDeNomina.quincenal =>
        inicio.dia == 1
            ? DiaDeNegocio(inicio.anio, inicio.mes, 15)
            : DiaDeNegocio.deFechaLocal(DateTime(inicio.anio, inicio.mes + 1, 0)),
      FrecuenciaDeNomina.mensual => DiaDeNegocio.deFechaLocal(DateTime(inicio.anio, inicio.mes + 1, 0)),
    };
    return periodoDeNominaEnPalabras(_frecuencia, inicio, fin);
  }

  void _cambiar(VoidCallback cambio, {bool reiniciaElPrimerPeriodo = false}) {
    setState(() {
      cambio();
      if (reiniciaElPrimerPeriodo) {
        final (opciones, deHoy) = _opcionesDelPrimerPeriodo();
        if (_frecuencia == FrecuenciaDeNomina.catorcenal) {
          _primerPeriodo = DiaNegocioOpcional(_primerPeriodo.dia ?? deHoy);
        } else if (!opciones.contains(_primerPeriodo.dia)) {
          _primerPeriodo = DiaNegocioOpcional(deHoy);
        }
      }
    });
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), _probarFechas);
  }

  Future<void> _probarFechas() async {
    final consulta = ++_consulta;
    final leidas = await widget.donde.repositorio.probarFechas(widget.donde.empresaId, _reglas);

    if (!mounted || consulta != _consulta) return;

    setState(() {
      switch (leidas) {
        case Ok(:final value):
          _fechas = value;
          _problemaDeFechas = null;
        case Err(:final failure):
          _fechas = const [];
          _problemaDeFechas = MensajesHumanos.deMutacion(failure);
      }
    });
  }

  // --- Avanzar y guardar ---------------------------------------------------

  List<String> get _faltasDelPaso1 => [
    if (_nombre.text.trim().isEmpty) 'nombre',
    if (_reglaValida == ReglaDePago.diasDespues && !_diasDespuesValidos) 'dias',
  ];

  bool get _diasDespuesValidos {
    final n = int.tryParse(_diasDespues.text.trim());
    return n != null && n >= 0 && n <= 31;
  }

  List<String> get _faltasDelPaso3 => [
    for (final (i, b) in _otros.indexed) ...[
      if (b.nombre.text.trim().isEmpty) 'nombre-$i',
      if ((menoresDeTexto(b.monto.text) ?? 0) <= 0) 'monto-$i',
    ],
    if (_corrigiendo && _motivo.text.trim().isEmpty) 'motivo',
  ];

  void _alPaso(int paso) => setState(() {
    _paso = paso;
    _conFaltas = false;
    _rechazo = null;
  });

  void _siguiente() {
    setState(() => _conFaltas = true);
    if (_paso == 1 && (_faltasDelPaso1.isNotEmpty || _problemaDeFechas != null)) return;
    _alPaso(_paso + 1);
  }

  Future<void> _guardar() async {
    setState(() {
      _conFaltas = true;
      _rechazo = null;
    });

    if (_faltasDelPaso3.isNotEmpty) return;

    setState(() => _guardando = true);

    final d = widget.donde;
    final c = widget.calendario;
    final guardado = c == null
        ? await d.repositorio.crear(d.empresaId, _reglas)
        : await d.repositorio.corregir(d.empresaId, c.id, _reglas, version: c.version, motivo: _motivo.text);

    if (!mounted) return;

    switch (guardado) {
      case Ok(:final value):
        _yaQuedo = true;
        Navigator.of(context).pop(value);
      case Err(:final failure):
        _seRechazo(failure);
    }
  }

  void _seRechazo(Failure f) => setState(() {
    _guardando = false;
    _rechazo = MensajesHumanos.deMutacion(f);
  });

  Future<void> _salir() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);
    if (salir && mounted) Navigator.of(context).pop();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => CuadroDeDosLados(
    key: const Key('calendario'),
    altoMinimo: 560,
    alAzul: _azul(),
    titulo: switch (_paso) {
      1 => '¿Cada cuánto pagas?',
      2 => '¿Cómo se calcula el sueldo?',
      _ => '¿Qué bonos pagas?',
    },
    aviso: _rechazo,
    cuerpo: switch (_paso) {
      1 => _paso1(),
      2 => _paso2(),
      _ => _paso3(),
    },
    botones: [
      if (_paso > 1)
        RisegButton(
          key: const Key('calendario-atras'),
          label: 'Atrás',
          icon: Icons.chevron_left,
          variant: RisegButtonVariant.ghost,
          onPressed: _guardando ? null : () => _alPaso(_paso - 1),
        ),
      RisegButton(label: 'Cancelar', variant: RisegButtonVariant.ghost, onPressed: _guardando ? null : _salir),
      if (_paso < 3)
        RisegButton(
          key: const Key('calendario-siguiente'),
          label: _paso == 1 ? 'Siguiente: el sueldo' : 'Siguiente: los bonos',
          onPressed: _siguiente,
        )
      else
        RisegButton(
          key: const Key('calendario-guardar'),
          label: _corrigiendo ? 'Guardar los cambios' : 'Guardar calendario',
          loading: _guardando,
          onPressed: _guardar,
        ),
    ],
  );

  // --- El lado azul --------------------------------------------------------

  List<Widget> _azul() {
    final nombre = _nombre.text.trim().isEmpty ? 'Sin nombre' : _nombre.text.trim();

    return [
      const IconoClaro(Icons.calendar_month_outlined),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro('${_corrigiendo ? 'Cambiar calendario' : 'Nuevo calendario'} · paso $_paso de 3'),
      Text(
        _paso == 1 ? '$nombre · ${_frecuencia.nombre.toLowerCase()}' : switch (_paso) {
          2 => 'El sueldo de ${_unPeriodo()}',
          _ => 'Los bonos',
        },
        key: const Key('calendario-titulo-azul'),
        style: AppTypography.heading2.copyWith(color: Colors.white),
      ),
      const SizedBox(height: AppSpacing.md),
      ...switch (_paso) {
        1 => _azulDeFechas(),
        2 => _azulDelSueldo(),
        _ => _azulDeBonos(),
      },
    ];
  }

  String _unPeriodo() => switch (_frecuencia) {
    FrecuenciaDeNomina.semanal => 'una semana',
    FrecuenciaDeNomina.catorcenal => 'una catorcena',
    FrecuenciaDeNomina.quincenal => 'una quincena',
    FrecuenciaDeNomina.mensual => 'un mes',
  };

  List<Widget> _azulDeFechas() {
    final fechas = _fechas;
    return [
      const TextoClaro('Así quedan los próximos pagos'),
      const SizedBox(height: AppSpacing.sm),
      if (_problemaDeFechas case final p?)
        Text(p, key: const Key('calendario-problema'), style: AppTypography.body.copyWith(color: const Color(0xFFFFD58A)))
      else if (fechas == null)
        const TextoClaro('Calculando…')
      else
        for (final f in fechas) _PagoEnElAzul(frecuencia: _frecuencia, periodo: f),
      const SizedBox(height: AppSpacing.md),
      const TextoClaro(
        'Los festivos salen de los de tu empresa (Configuración › Festivos). Si agregas uno, los '
        'pagos se recorren solos.',
      ),
    ];
  }

  List<Widget> _azulDelSueldo() {
    const mensual = 1200000;
    final divisor = switch (_diaDeSueldo) {
      DiaDeSueldo.treinta => 30.0,
      DiaDeSueldo.treintaPuntoCuatro => 30.4,
      DiaDeSueldo.diasDelMes => 31.0,
    };
    final dia = (mensual / divisor).round();
    final dias = switch (_frecuencia) {
      FrecuenciaDeNomina.semanal => 7,
      FrecuenciaDeNomina.catorcenal => 14,
      FrecuenciaDeNomina.quincenal => 15,
      FrecuenciaDeNomina.mensual => 30,
    };
    final completo = _periodoCompleto == PeriodoCompleto.parteFija
        ? (mensual *
                  switch (_frecuencia) {
                    FrecuenciaDeNomina.semanal => 12 / 52,
                    FrecuenciaDeNomina.catorcenal => 12 / 26,
                    FrecuenciaDeNomina.quincenal => 0.5,
                    FrecuenciaDeNomina.mensual => 1.0,
                  })
              .round()
        // COMO EL MOTOR: el día sin redondear por los días, y se redondea al final.
        : (mensual / divisor * dias).round();
    final unaFalta = _descuento == DescuentoPorFalta.dia ? dia : (dia * 7 / 6).round();

    return [
      const TextoClaro('Con un sueldo de ejemplo de \$12,000.00 al mes'),
      const SizedBox(height: AppSpacing.md),
      Vidrio(
        'Un periodo completo',
        key: const Key('calendario-ejemplo'),
        valor: importeEnPantalla(completo),
        nota: _periodoCompleto == PeriodoCompleto.parteFija
            ? 'una parte fija del mes'
            // Si el día no es exacto, «15 × $394.74» no daría el total: se dice de dónde sale.
            : dia * dias == completo
            ? '$dias días × ${importeEnPantalla(dia)}'
            : '$dias días de \$12,000.00 ÷ ${divisor.toString().replaceAll('.0', '')}',
        grande: true,
      ),
      const SizedBox(height: AppSpacing.md),
      _RenglonClaro('Su día', importeEnPantalla(dia),
          debajo: '\$12,000.00 ÷ ${_diaDeSueldo == DiaDeSueldo.diasDelMes ? '31 (en diciembre)' : divisor.toString().replaceAll('.0', '')}'),
      _RenglonClaro('Con 1 falta', importeEnPantalla(completo - unaFalta),
          debajo: 'se descuentan ${importeEnPantalla(unaFalta)}'),
      const SizedBox(height: AppSpacing.md),
      const TextoClaro(
        'El sueldo de cada persona sigue en su expediente, con su historial. El calendario sólo '
        'dice cómo se reparte. A quien cobra por día se le pagan sus días trabajados.',
      ),
    ];
  }

  List<Widget> _azulDeBonos() => [
    const TextoClaro('Así se pagan en este calendario'),
    const SizedBox(height: AppSpacing.sm),
    if (_conAcordado)
      _RenglonClaro('Bono acordado', _acordadoCuando.nombre, debajo: _acordadoConFaltas.nombre),
    for (final b in _otros)
      _RenglonClaro(
        b.nombre.text.trim().isEmpty ? 'Otro bono' : b.nombre.text.trim(),
        importeEnPantalla(menoresDeTexto(b.monto.text)),
        debajo: '${b.cuando.nombre} · ${b.conFaltas.nombre.toLowerCase()}',
      ),
    if (!_conAcordado && _otros.isEmpty) const TextoClaro('Este calendario no paga bonos.'),
    const SizedBox(height: AppSpacing.md),
    const TextoClaro('En el renglón de cada persona se puede devolver o quitar un bono a mano, con motivo.'),
  ];

  // --- Paso 1: cada cuánto ---------------------------------------------------

  List<Widget> _paso1() {
    final (cercanas, _) = _opcionesDelPrimerPeriodo();
    // Un calendario de hace tiempo empezó fuera de las fechas cercanas: la suya también se ofrece.
    final opciones = [
      if (_primerPeriodo.dia case final d? when !cercanas.contains(d)) d,
      ...cercanas,
    ];
    final regla = _reglaValida;
    final faltas = _conFaltas ? _faltasDelPaso1 : const <String>[];

    return [
      RisegTextField(
        key: const Key('calendario-nombre'),
        label: 'Nombre del calendario',
        hint: 'Campo, Oficina, Fines de semana…',
        controller: _nombre,
        errorText: faltas.contains('nombre') ? 'Ponle un nombre.' : null,
        inputFormatters: [LengthLimitingTextInputFormatter(80)],
        onChanged: (_) => setState(() {}),
      ),
      Pildoras<FrecuenciaDeNomina>(
        llave: 'calendario-frecuencia',
        opciones: [for (final f in FrecuenciaDeNomina.values) (f, f.nombre)],
        elegida: _frecuencia,
        alElegir: (f) => _cambiar(() {
          _frecuencia = f;
          if (f == FrecuenciaDeNomina.quincenal) {
            _diaDelMes = 20;
            _mesDePago = 0;
            _segundoDiaDelMes = 5;
            _segundoMesDePago = 1;
          } else if (f == FrecuenciaDeNomina.mensual) {
            _diaDelMes = 31;
            _mesDePago = 0;
          }
          _reglaDePago = _reglasPosibles.first;
        }, reiniciaElPrimerPeriodo: true),
      ),
      const _Subtitulo('El corte'),
      ...switch (_frecuencia) {
        FrecuenciaDeNomina.semanal => [
          EnFila([
            RisegSelect<int>(
              key: const Key('calendario-inicio-semana'),
              label: 'La semana empieza el',
              value: _inicioDeSemana,
              items: [for (var d = 1; d <= 7; d++) RisegSelectItem(value: d, label: _mayuscula(diaDeLaSemana(d)))],
              onChanged: (v) => _cambiar(() => _inicioDeSemana = v ?? 1, reiniciaElPrimerPeriodo: true),
            ),
            _Fijo('Y termina el', _mayuscula(diaDeLaSemana(_inicioDeSemana + 6))),
          ]),
        ],
        FrecuenciaDeNomina.catorcenal => [
          const _Nota('Cada periodo dura 14 días, contados desde el primero que pagará.'),
        ],
        FrecuenciaDeNomina.quincenal => [
          const EnFila([
            _Fijo('Primera quincena', 'Del 1 al 15'),
            _Fijo('Segunda quincena', 'Del 16 al último día del mes'),
          ]),
        ],
        FrecuenciaDeNomina.mensual => [const _Fijo('El mes', 'Del 1 al último día')],
      },
      const _Subtitulo('El pago'),
      if (_reglasPosibles.length > 1)
        Pildoras<ReglaDePago>(
          llave: 'calendario-regla',
          opciones: [
            for (final r in _reglasPosibles)
              (
                r,
                switch (r) {
                  ReglaDePago.diaDeLaSemana => 'Un día de la semana',
                  ReglaDePago.diaDelMes => 'Un día del mes',
                  ReglaDePago.diasDespues => 'Días después del corte',
                },
              ),
          ],
          elegida: regla,
          alElegir: (r) => _cambiar(() => _reglaDePago = r),
        ),
      ...switch (regla) {
        ReglaDePago.diaDeLaSemana => [
          EnFila([
            RisegSelect<int>(
              key: const Key('calendario-dia-pago'),
              label: 'Se paga el',
              value: _diaDePago,
              items: [for (var d = 1; d <= 7; d++) RisegSelectItem(value: d, label: _mayuscula(diaDeLaSemana(d)))],
              onChanged: (v) => _cambiar(() => _diaDePago = v ?? 5),
            ),
            RisegSelect<int>(
              key: const Key('calendario-semana-pago'),
              label: 'De qué semana',
              value: _semanaDePago,
              items: const [
                RisegSelectItem(value: 0, label: 'La misma del corte'),
                RisegSelectItem(value: 1, label: 'La siguiente al corte'),
                RisegSelectItem(value: 2, label: 'La de después'),
              ],
              onChanged: (v) => _cambiar(() => _semanaDePago = v ?? 1),
            ),
          ]),
        ],
        ReglaDePago.diasDespues => [
          RisegTextField(
            key: const Key('calendario-dias-despues'),
            label: 'Días después del último día del periodo',
            controller: _diasDespues,
            keyboardType: TextInputType.number,
            errorText: faltas.contains('dias') ? 'De 0 a 31 días.' : null,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
            onChanged: (_) => _cambiar(() {}),
          ),
        ],
        // CADA PAGO EN SU FILA: con las dos quincenas en una, «Del mes siguiente» no cabe.
        ReglaDePago.diaDelMes => [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: [
            _DiaDelMes(
              llave: 'calendario-dia-mes',
              etiqueta: _frecuencia == FrecuenciaDeNomina.quincenal ? 'La primera se paga el' : 'Se paga el',
              dia: _diaDelMes,
              mes: _mesDePago,
              alCambiar: (d, m) => _cambiar(() {
                _diaDelMes = d;
                _mesDePago = m;
              }),
            ),
            if (_frecuencia == FrecuenciaDeNomina.quincenal)
              _DiaDelMes(
                llave: 'calendario-segundo-dia-mes',
                etiqueta: 'La segunda se paga el',
                dia: _segundoDiaDelMes,
                mes: _segundoMesDePago,
                alCambiar: (d, m) => _cambiar(() {
                  _segundoDiaDelMes = d;
                  _segundoMesDePago = m;
                }),
              ),
          ]),
        ],
      },
      Text(
        'Si el día de pago cae en festivo, sábado o domingo',
        style: AppTypography.body.copyWith(color: context.colors.textMuted),
      ),
      EnFila([
        for (final s in SiCaeEnFestivo.values)
          RisegOpcion(
            key: Key('calendario-festivo-${s.codigo}'),
            titulo: s.titulo,
            subtitulo: s.detalle,
            marcada: _siCaeEnFestivo == s,
            alPulsar: () => _cambiar(() => _siCaeEnFestivo = s),
          ),
      ]),
      if (_frecuencia == FrecuenciaDeNomina.catorcenal)
        CampoDeFecha(
          key: const Key('calendario-primer-periodo'),
          etiqueta: 'El primer periodo que pagará empieza el',
          dia: _primerPeriodo.dia,
          puedeSerFuturo: true,
          alElegir: (d) => _cambiar(() => _primerPeriodo = DiaNegocioOpcional(d)),
        )
      else
        RisegSelect<DiaDeNegocio>(
          key: const Key('calendario-primer-periodo'),
          label: 'Primer periodo que pagará',
          value: _primerPeriodo.dia,
          items: [for (final o in opciones) RisegSelectItem(value: o, label: _periodoQueEmpieza(o))],
          onChanged: (v) => _cambiar(() => _primerPeriodo = DiaNegocioOpcional(v)),
        ),
      RisegSelect<CalendarioPorDefecto>(
        key: const Key('calendario-por-defecto'),
        label: 'Al dar de alta a alguien, se le pone este calendario',
        value: _porDefecto,
        items: [
          for (final p in CalendarioPorDefecto.values) RisegSelectItem(value: p, label: '${p.titulo} · ${p.detalle}'),
        ],
        onChanged: (v) => setState(() => _porDefecto = v ?? CalendarioPorDefecto.ninguno),
      ),
    ];
  }

  // --- Paso 2: el sueldo -----------------------------------------------------

  List<Widget> _paso2() => [
    const _Subtitulo('Su día de sueldo'),
    EnFila([
      for (final d in DiaDeSueldo.values)
        RisegOpcion(
          key: Key('calendario-divisor-${d.codigo}'),
          titulo: d.titulo,
          subtitulo: d.detalle,
          marcada: _diaDeSueldo == d,
          alPulsar: () => setState(() => _diaDeSueldo = d),
        ),
    ]),
    const _Subtitulo('Un periodo completo paga'),
    EnFila([
      for (final p in PeriodoCompleto.values)
        RisegOpcion(
          key: Key('calendario-completo-${p.codigo}'),
          titulo: p.titulo,
          subtitulo: p.detalle,
          marcada: _periodoCompleto == p,
          alPulsar: () => setState(() => _periodoCompleto = p),
        ),
    ]),
    const _Nota('Si entró, salió o cambió de sueldo a mitad del periodo, se pagan sus días reales.'),
    const _Subtitulo('Las faltas'),
    EnFila([
      for (final f in DescuentoPorFalta.values)
        RisegOpcion(
          key: Key('calendario-falta-${f.codigo}'),
          titulo: f.titulo,
          subtitulo: f.detalle,
          marcada: _descuento == f,
          alPulsar: () => setState(() => _descuento = f),
        ),
    ]),
    const _Nota('Esto no calcula ISR, IMSS ni timbra recibos: es cuánto se le paga a cada quien.'),
  ];

  // --- Paso 3: los bonos -----------------------------------------------------

  List<Widget> _paso3() {
    final faltas = _conFaltas ? _faltasDelPaso3 : const <String>[];

    return [
      _TarjetaDeBono(
        titulo: 'Bono acordado',
        nota: 'el de su sueldo en Personal: cada persona tiene el suyo',
        alQuitar: _conAcordado ? () => setState(() => _conAcordado = false) : null,
        llave: 'calendario-acordado',
        hijo: _conAcordado
            ? EnFila([
                _CuandoSePaga(
                  llave: 'calendario-acordado-cuando',
                  valor: _acordadoCuando,
                  alCambiar: (v) => setState(() => _acordadoCuando = v),
                ),
                _ConFaltas(
                  llave: 'calendario-acordado-faltas',
                  valor: _acordadoConFaltas,
                  alCambiar: (v) => setState(() => _acordadoConFaltas = v),
                ),
              ])
            : Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('calendario-acordado-poner'),
                  onPressed: () => setState(() => _conAcordado = true),
                  icon: const Icon(Icons.add),
                  label: const Text('Pagar el bono acordado en este calendario'),
                ),
              ),
      ),
      for (final (i, b) in _otros.indexed)
        _TarjetaDeBono(
          titulo: b.nombre.text.trim().isEmpty ? 'Otro bono' : b.nombre.text.trim(),
          llave: 'calendario-bono-$i',
          alQuitar: () => setState(() => _otros.removeAt(i).dispose()),
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              EnFila([
                RisegTextField(
                  key: Key('calendario-bono-$i-nombre'),
                  label: 'Nombre',
                  hint: 'Puntualidad, despensa…',
                  controller: b.nombre,
                  errorText: faltas.contains('nombre-$i') ? 'Ponle un nombre.' : null,
                  inputFormatters: [LengthLimitingTextInputFormatter(80)],
                  onChanged: (_) => setState(() {}),
                ),
                RisegTextField(
                  key: Key('calendario-bono-$i-monto'),
                  label: 'Monto por pago',
                  hint: '150.00',
                  controller: b.monto,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  errorText: faltas.contains('monto-$i') ? 'Pon cuánto se paga.' : null,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  onChanged: (_) => setState(() {}),
                ),
              ]),
              EnFila([
                _CuandoSePaga(
                  llave: 'calendario-bono-$i-cuando',
                  valor: b.cuando,
                  alCambiar: (v) => setState(() => b.cuando = v),
                ),
                _ConFaltas(
                  llave: 'calendario-bono-$i-faltas',
                  valor: b.conFaltas,
                  alCambiar: (v) => setState(() => b.conFaltas = v),
                ),
              ]),
            ],
          ),
        ),
      if (_otros.length < 11)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('calendario-otro-bono'),
            onPressed: () => setState(() => _otros.add(_BonoEnCaptura())),
            icon: const Icon(Icons.add),
            label: const Text('Agregar otro bono · despensa, asistencia, productividad…'),
          ),
        ),
      if (_corrigiendo) ...[
        const _Nota(
          'El cambio vale para los periodos que todavía no tienen nómina; las ya generadas no se tocan.',
        ),
        RisegTextField(
          key: const Key('calendario-motivo'),
          label: '¿Por qué lo cambias?',
          controller: _motivo,
          errorText: faltas.contains('motivo') ? 'Escribe por qué.' : null,
          inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
          onChanged: (_) => setState(() {}),
        ),
      ],
    ];
  }
}

/// Un día que puede faltar, para no confundir «sin elegir» con un día.
class DiaNegocioOpcional {
  const DiaNegocioOpcional(this.dia);

  final DiaDeNegocio? dia;
}

String _mayuscula(String t) => t.isEmpty ? t : '${t[0].toUpperCase()}${t.substring(1)}';

// ===========================================================================
// Piezas
// ===========================================================================

/// Una fila de pastillas: se elige una.
class Pildoras<T> extends StatelessWidget {
  const Pildoras({
    required this.llave,
    required this.opciones,
    required this.elegida,
    required this.alElegir,
    super.key,
  });

  final String llave;
  final List<(T, String)> opciones;
  final T elegida;
  final ValueChanged<T> alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final (i, (valor, texto)) in opciones.indexed)
          Semantics(
            button: true,
            selected: valor == elegida,
            child: Material(
              key: Key('$llave-$i'),
              color: valor == elegida ? colors.accent : colors.surface,
              shape: StadiumBorder(
                side: BorderSide(color: valor == elegida ? colors.accent : colors.borderSubtle),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => alElegir(valor),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                  child: Text(
                    texto,
                    style: (valor == elegida ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                      color: valor == elegida ? Colors.white : colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Subtitulo extends StatelessWidget {
  const _Subtitulo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs),
    child: Text(
      texto.toUpperCase(),
      style: AppTypography.label.copyWith(color: context.colors.textMuted, letterSpacing: 1),
    ),
  );
}

class _Nota extends StatelessWidget {
  const _Nota(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) =>
      Text(texto, style: AppTypography.caption.copyWith(color: context.colors.textMuted));
}

/// Un dato que no se elige: sale de lo demás.
class _Fijo extends StatelessWidget {
  const _Fijo(this.etiqueta, this.valor);

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
    decoration: BoxDecoration(
      color: context.colors.surfaceSunken,
      borderRadius: AppRadius.mdRadius,
      border: Border.all(color: context.colors.borderSubtle),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
        Text(valor, style: AppTypography.body),
      ],
    ),
  );
}

class _DiaDelMes extends StatelessWidget {
  const _DiaDelMes({
    required this.llave,
    required this.etiqueta,
    required this.dia,
    required this.mes,
    required this.alCambiar,
  });

  final String llave;
  final String etiqueta;
  final int dia;
  final int mes;
  final void Function(int dia, int mes) alCambiar;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppSpacing.sm,
    children: [
      Expanded(
        child: RisegSelect<int>(
          key: Key(llave),
          label: etiqueta,
          value: dia,
          items: [
            for (var d = 1; d <= 30; d++) RisegSelectItem(value: d, label: 'Día $d'),
            const RisegSelectItem(value: 31, label: 'El último día'),
          ],
          onChanged: (v) => alCambiar(v ?? dia, mes),
        ),
      ),
      Expanded(
        child: RisegSelect<int>(
          key: Key('$llave-mes'),
          label: 'De qué mes',
          value: mes,
          items: const [
            RisegSelectItem(value: 0, label: 'Del mismo mes'),
            RisegSelectItem(value: 1, label: 'Del mes siguiente'),
          ],
          onChanged: (v) => alCambiar(dia, v ?? mes),
        ),
      ),
    ],
  );
}

class _CuandoSePaga extends StatelessWidget {
  const _CuandoSePaga({required this.llave, required this.valor, required this.alCambiar});

  final String llave;
  final CuandoSePagaElBono valor;
  final ValueChanged<CuandoSePagaElBono> alCambiar;

  @override
  Widget build(BuildContext context) => RisegSelect<CuandoSePagaElBono>(
    key: Key(llave),
    label: 'Cuándo se paga',
    value: valor,
    items: [for (final c in CuandoSePagaElBono.values) RisegSelectItem(value: c, label: c.nombre)],
    onChanged: (v) => alCambiar(v ?? valor),
  );
}

class _ConFaltas extends StatelessWidget {
  const _ConFaltas({required this.llave, required this.valor, required this.alCambiar});

  final String llave;
  final BonoConFaltas valor;
  final ValueChanged<BonoConFaltas> alCambiar;

  @override
  Widget build(BuildContext context) => RisegSelect<BonoConFaltas>(
    key: Key(llave),
    label: 'Con faltas',
    value: valor,
    items: [for (final c in BonoConFaltas.values) RisegSelectItem(value: c, label: c.nombre)],
    onChanged: (v) => alCambiar(v ?? valor),
  );
}

class _TarjetaDeBono extends StatelessWidget {
  const _TarjetaDeBono({
    required this.titulo,
    required this.hijo,
    required this.llave,
    this.nota,
    this.alQuitar,
  });

  final String titulo;
  final String? nota;
  final Widget hijo;
  final String llave;
  final VoidCallback? alQuitar;

  @override
  Widget build(BuildContext context) => Container(
    key: Key(llave),
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: context.colors.borderSubtle),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: titulo, style: AppTypography.bodyStrong),
                    if (nota case final n?)
                      TextSpan(
                        text: '  ·  $n',
                        style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                      ),
                  ],
                ),
              ),
            ),
            if (alQuitar case final q?)
              IconButton(
                key: Key('$llave-quitar'),
                tooltip: 'Quitar este bono',
                onPressed: q,
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        hijo,
      ],
    ),
  );
}

/// Un renglón del lado azul: a la izquierda qué es, a la derecha cuánto o cuándo.
class _RenglonClaro extends StatelessWidget {
  const _RenglonClaro(this.titulo, this.valor, {this.debajo});

  final String titulo;
  final String valor;
  final String? debajo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.18))),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.body.copyWith(color: Colors.white)),
              if (debajo case final d?)
                Text(d, style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto)),
            ],
          ),
        ),
        Flexible(
          child: Text(
            valor,
            textAlign: TextAlign.right,
            style: AppTypography.bodyStrong.copyWith(color: Colors.white),
          ),
        ),
      ],
    ),
  );
}

class _PagoEnElAzul extends StatelessWidget {
  const _PagoEnElAzul({required this.frecuencia, required this.periodo});

  final FrecuenciaDeNomina frecuencia;
  final PeriodoDeNomina periodo;

  @override
  Widget build(BuildContext context) => _RenglonClaro(
    periodoDeNominaEnPalabras(frecuencia, periodo.inicio, periodo.fin),
    diaDePagoCorto(periodo.pago),
    debajo: periodo.aviso ?? '${periodo.dias} días',
  );
}

// ===========================================================================
// Cancelar un calendario
// ===========================================================================

Future<CalendarioDeNomina?> mostrarCancelarCalendario(
  BuildContext context, {
  required DondeDeNomina donde,
  required CalendarioDeNomina calendario,
}) => mostrarCuadro(context, _CancelarCalendario(donde: donde, calendario: calendario));

class _CancelarCalendario extends StatefulWidget {
  const _CancelarCalendario({required this.donde, required this.calendario});

  final DondeDeNomina donde;
  final CalendarioDeNomina calendario;

  @override
  State<_CancelarCalendario> createState() => _CancelarCalendarioState();
}

class _CancelarCalendarioState extends State<_CancelarCalendario>
    with DeclaraSuTrabajoSinGuardar<_CancelarCalendario>, CuadroQueGuarda<_CancelarCalendario> {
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
  String get llave => 'cancelar-calendario';

  @override
  bool get listo => _motivo.text.trim().isNotEmpty;

  @override
  Future<void> mandar() async {
    final c = widget.calendario;
    final hecho = await widget.donde.repositorio.cancelar(
      widget.donde.empresaId,
      c.id,
      version: c.version,
      motivo: _motivo.text,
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
  Widget build(BuildContext context) => cuadro(
    titulo: 'Cancelar el calendario «${widget.calendario.nombre}»',
    subtitulo: 'No se borra: queda en la pestaña de cancelados, con su motivo.',
    boton: 'Cancelar calendario',
    salir: 'Volver',
    destruye: true,
    cuerpo: [
      const _Nota(
        'Sólo se puede cancelar sin personas y sin nóminas en borrador. Cambia antes a su gente de '
        'calendario.',
      ),
      campoDelMotivo('¿Por qué lo cancelas?', _motivo),
    ],
  );
}

// ===========================================================================
// Cambiar a varias personas de calendario
// ===========================================================================

Future<List<CambioDeCalendario>?> mostrarCambiarDeCalendario(
  BuildContext context, {
  required DondeDeNomina donde,
  required List<CalendarioDeNomina> calendarios,
  required List<PersonaEnCalendario> personas,
}) => mostrarCuadro(context, _CambiarDeCalendario(donde: donde, calendarios: calendarios, personas: personas));

class _CambiarDeCalendario extends StatefulWidget {
  const _CambiarDeCalendario({required this.donde, required this.calendarios, required this.personas});

  final DondeDeNomina donde;
  final List<CalendarioDeNomina> calendarios;
  final List<PersonaEnCalendario> personas;

  @override
  State<_CambiarDeCalendario> createState() => _CambiarDeCalendarioState();
}

class _CambiarDeCalendarioState extends State<_CambiarDeCalendario>
    with DeclaraSuTrabajoSinGuardar<_CambiarDeCalendario>, CuadroQueGuarda<_CambiarDeCalendario> {
  String? _calendarioId;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => false;

  @override
  String get queSePierde => 'el cambio de calendario';

  @override
  String get llave => 'cambiar-calendario';

  @override
  bool get listo => _calendarioId != null;

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.asignar(
      widget.donde.empresaId,
      calendarioId: _calendarioId!,
      empleados: [for (final p in widget.personas) p.empleadoId],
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
    final n = widget.personas.length;

    return cuadro(
      titulo: n == 1 ? 'Cambiar de calendario a ${widget.personas.single.nombre}' : 'Cambiar de calendario a $n personas',
      subtitulo: n == 1 ? null : widget.personas.map((p) => p.nombre).join(' · '),
      boton: 'Cambiar',
      cuerpo: [
        for (final c in widget.calendarios)
          RisegOpcion(
            key: Key('cambiar-calendario-${c.id}'),
            titulo: c.nombre,
            subtitulo: '${c.frecuencia.nombre} · ${c.personas == 1 ? '1 persona' : '${c.personas} personas'}',
            marcada: _calendarioId == c.id,
            alPulsar: () => setState(() => _calendarioId = c.id),
          ),
        if (conFaltas && _calendarioId == null)
          Text('Elige el calendario.', style: AppTypography.caption.copyWith(color: context.colors.error)),
        const _Nota(
          'Vale desde el primer periodo que todavía no tiene nómina: lo anterior se paga en el '
          'calendario de antes. Nunca se le paga dos veces el mismo día ni se le queda un día sin pagar.',
        ),
      ],
    );
  }
}

// ===========================================================================
// Generar una nómina
// ===========================================================================

/// [alVerExpediente] abre el expediente de quien quedó fuera.
Future<DetalleDeNomina?> mostrarGenerarNomina(
  BuildContext context, {
  required DondeDeNomina donde,
  required List<CalendarioDeNomina> calendarios,
  ValueChanged<String>? alVerExpediente,
}) => mostrarCuadro(
  context,
  _GenerarNomina(donde: donde, calendarios: calendarios, alVerExpediente: alVerExpediente),
);

class _GenerarNomina extends StatefulWidget {
  const _GenerarNomina({required this.donde, required this.calendarios, this.alVerExpediente});

  final DondeDeNomina donde;
  final List<CalendarioDeNomina> calendarios;
  final ValueChanged<String>? alVerExpediente;

  @override
  State<_GenerarNomina> createState() => _GenerarNominaState();
}

class _GenerarNominaState extends State<_GenerarNomina>
    with DeclaraSuTrabajoSinGuardar<_GenerarNomina>, CuadroQueGuarda<_GenerarNomina> {
  late CalendarioDeNomina? _calendario = widget.calendarios.firstOrNull;
  List<PeriodoDeNomina>? _periodos;
  PeriodoDeNomina? _periodo;
  ArmadoDeNomina? _armado;
  String? _problema;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    if (_calendario case final c?) _leerPeriodos(c);
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => false;

  @override
  String get queSePierde => 'la nómina';

  @override
  String get llave => 'generar';

  @override
  bool get listo => _calendario != null && _periodo != null && (_armado?.renglones.isNotEmpty ?? false);

  Future<void> _leerPeriodos(CalendarioDeNomina c) async {
    final lectura = ++_lectura;
    setState(() {
      _calendario = c;
      _periodos = null;
      _periodo = null;
      _armado = null;
      _problema = null;
    });

    final leidos = await widget.donde.repositorio.periodos(widget.donde.empresaId, c.id);

    if (!mounted || lectura != _lectura) return;

    switch (leidos) {
      case Ok(:final value):
        final libres = [for (final p in value) if (!p.yaTieneNomina) p];
        setState(() => _periodos = libres);
        if (libres.firstOrNull case final p?) await _armar(p);
      case Err(:final failure):
        setState(() => _problema = MensajesHumanos.deEmpresa(failure));
    }
  }

  Future<void> _armar(PeriodoDeNomina p) async {
    final c = _calendario;
    if (c == null) return;

    final lectura = ++_lectura;
    setState(() {
      _periodo = p;
      _armado = null;
      _problema = null;
    });

    final armado = await widget.donde.repositorio.armar(widget.donde.empresaId, calendarioId: c.id, inicio: p.inicio);

    if (!mounted || lectura != _lectura) return;

    setState(() {
      switch (armado) {
        case Ok(:final value):
          _armado = value;
        case Err(:final failure):
          _problema = MensajesHumanos.deEmpresa(failure);
      }
    });
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.generar(
      widget.donde.empresaId,
      calendarioId: _calendario!.id,
      inicio: _periodo!.inicio,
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
  Widget build(BuildContext context) => cuadroDeDosLados(
    alAzul: _azul(),
    titulo: '¿Qué nómina generas?',
    boton: 'Generar nómina',
    sePuede: listo,
    cuerpo: _cuerpo(),
  );

  List<Widget> _azul() {
    final c = _calendario;
    final p = _periodo;
    final a = _armado;

    return [
      const IconoClaro(Icons.receipt_long_outlined),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro('Generar nómina${c == null ? '' : ' · ${c.nombre}'}'),
      Text(
        p == null || c == null ? 'Elige el periodo' : periodoDeNominaEnPalabras(c.frecuencia, p.inicio, p.fin),
        key: const Key('generar-periodo-azul'),
        style: AppTypography.heading2.copyWith(color: Colors.white),
      ),
      if (p != null)
        TextoClaro('Se paga el ${diaDePagoCorto(p.pago)}${p.aviso == null ? '' : ' · ${p.aviso}'}'),
      const SizedBox(height: AppSpacing.md),
      if (a != null)
        Vidrio(
          'Entran',
          key: const Key('generar-entran'),
          valor: a.renglones.length == 1 ? '1 persona' : '${a.renglones.length} personas',
          nota: '${importeEnPantalla(a.totalMenores, a.moneda)} con sus bonos, antes de faltas',
          grande: true,
        ),
      if (c != null) ...[
        const SizedBox(height: AppSpacing.md),
        RotuloClaro('Con las reglas de «${c.nombre}»'),
        _RenglonClaro('Día de sueldo', c.reglas.diaDeSueldo.titulo.toLowerCase()),
        _RenglonClaro('Periodo completo', c.reglas.periodoCompleto.titulo.toLowerCase()),
        for (final b in c.reglas.bonos)
          _RenglonClaro(
            b.acordado ? 'Bono acordado' : b.nombre,
            _seVaAPagar(b, a) ? (b.acordado ? 'va' : importeEnPantalla(b.montoMenores)) : 'no va',
            debajo: '${b.cuando.nombre} · ${b.conFaltas.nombre.toLowerCase()}',
          ),
      ],
    ];
  }

  /// Si el bono toca en este pago (sin contar faltas, que se ven en cada renglón).
  bool _seVaAPagar(BonoDeCalendario b, ArmadoDeNomina? a) => switch (b.cuando) {
    CuandoSePagaElBono.ultimoPagoDelMes => a?.ultimoPagoDelMes ?? false,
    CuandoSePagaElBono.primerPagoDelMes => a?.primerPagoDelMes ?? false,
    CuandoSePagaElBono.soloAMano => false,
    _ => true,
  };

  List<Widget> _cuerpo() {
    final c = _calendario;
    final a = _armado;
    final periodos = _periodos;
    final colors = context.colors;

    if (widget.calendarios.isEmpty) {
      return [const _Nota('Primero crea un calendario en «Cómo pagas».')];
    }

    return [
      Text('Calendario', style: AppTypography.body.copyWith(color: colors.textMuted)),
      EnFila([
        for (final k in widget.calendarios)
          RisegOpcion(
            key: Key('generar-calendario-${k.id}'),
            titulo: k.nombre,
            subtitulo: '${k.frecuencia.nombre} · ${k.personas == 1 ? '1 persona' : '${k.personas} personas'}',
            marcada: c?.id == k.id,
            alPulsar: () => _leerPeriodos(k),
          ),
      ]),
      if (periodos == null && _problema == null)
        const LinearProgressIndicator()
      else if (periodos != null && periodos.isEmpty)
        const _Nota('Ese calendario no tiene periodos sin nómina por ahora.')
      else if (periodos != null)
        RisegSelect<PeriodoDeNomina>(
          key: const Key('generar-periodo'),
          label: 'Periodo',
          value: _periodo,
          items: [
            for (final (i, p) in periodos.indexed)
              RisegSelectItem(
                value: p,
                label: '${periodoDeNominaEnPalabras(c!.frecuencia, p.inicio, p.fin)}'
                    '${i == 0 ? ' · el primero sin nómina' : ''}',
              ),
          ],
          onChanged: (p) {
            if (p != null) _armar(p);
          },
        ),
      const _Nota('Sólo salen los periodos de ese calendario que todavía no tienen nómina. Uno por periodo.'),
      if (_problema case final p?)
        Text(p, key: const Key('generar-problema'), style: AppTypography.body.copyWith(color: colors.error)),
      if (a != null) ...[
        if (a.faltasCubiertas.isNotEmpty) ...[
          const _Subtitulo('Para revisar en su renglón'),
          _Aviso(
            llave: 'generar-faltas',
            icono: Icons.event_busy_outlined,
            tono: _TonoDeAviso.verde,
            titulo: a.faltasCubiertas.length == 1
                ? '1 falta cubierta con tiempo extra'
                : '${a.faltasCubiertas.length} faltas cubiertas con tiempo extra',
            detalle: [
              for (final (r, f) in a.faltasCubiertas) '${r.nombre} faltó el ${diaYMes(f.dia)} (${f.folio})',
            ].join(' · '),
            nota: 'Tú decides si se descuenta; nunca se descuenta sola.',
          ),
        ],
        if (a.renglones.any((r) => r.porDia))
          const _Nota('Quien cobra por día entra sin sueldo: sus días trabajados se capturan en su renglón.'),
        if (a.renglones.isEmpty)
          const _Nota('Nadie entra en este periodo: revisa quién va en este calendario y su sueldo.'),
        if (a.fuera.isNotEmpty) ...[
          _Subtitulo('Quedan fuera · ${a.fuera.length}'),
          for (final f in a.fuera)
            _Aviso(
              llave: 'generar-fuera-${f.numero}',
              icono: Icons.person_off_outlined,
              tono: _TonoDeAviso.ambar,
              titulo: '${f.nombre} · No. ${f.numero}',
              detalle: f.motivo,
              accion: widget.alVerExpediente == null
                  ? null
                  : ('Ver expediente', () {
                      Navigator.of(context).pop();
                      widget.alVerExpediente!(f.empleadoId);
                    }),
            ),
        ],
      ] else if (_periodo != null && _problema == null)
        const LinearProgressIndicator(),
    ];
  }
}

enum _TonoDeAviso { verde, ambar }

class _Aviso extends StatelessWidget {
  const _Aviso({
    required this.llave,
    required this.icono,
    required this.tono,
    required this.titulo,
    required this.detalle,
    this.nota,
    this.accion,
  });

  final String llave;
  final IconData icono;
  final _TonoDeAviso tono;
  final String titulo;
  final String detalle;
  final String? nota;
  final (String, VoidCallback)? accion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (tinta, fondo) = tono == _TonoDeAviso.verde
        ? (colors.success, colors.successBg)
        : (colors.warning, colors.warningBg);

    return Container(
      key: Key(llave),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: tinta.withValues(alpha: 0.35)),
      ),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Icon(icono, color: tinta),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong.copyWith(color: tinta)),
                Text(detalle, style: AppTypography.body),
                if (nota case final n?) Text(n, style: AppTypography.caption.copyWith(color: colors.textMuted)),
              ],
            ),
          ),
          if (accion case (final texto, final alPulsar))
            TextButton(key: Key('$llave-accion'), onPressed: alPulsar, child: Text('$texto →')),
        ],
      ),
    );
  }
}

// ===========================================================================
// Ver una nómina generada (el detalle completo llega en 8B)
// ===========================================================================

Future<void> mostrarNomina(
  BuildContext context, {
  required NominaRepositorioHttp repositorio,
  required String empresaId,
  required String nominaId,
}) => showDialog<void>(
  context: context,
  builder: (_) => _VerNomina(repositorio: repositorio, empresaId: empresaId, nominaId: nominaId),
);

class _VerNomina extends StatefulWidget {
  const _VerNomina({required this.repositorio, required this.empresaId, required this.nominaId});

  final NominaRepositorioHttp repositorio;
  final String empresaId;
  final String nominaId;

  @override
  State<_VerNomina> createState() => _VerNominaState();
}

class _VerNominaState extends State<_VerNomina> {
  Result<DetalleDeNomina>? _leida;

  @override
  void initState() {
    super.initState();
    widget.repositorio.detalle(widget.empresaId, widget.nominaId).then((r) {
      if (mounted) setState(() => _leida = r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return switch (_leida) {
      null => const Dialog(child: Padding(padding: EdgeInsets.all(AppSpacing.xl), child: LinearProgressIndicator())),
      Err(:final failure) => CuadroDeDocumento(
        titulo: 'No se pudo leer la nómina',
        subtitulo: MensajesHumanos.deEmpresa(failure),
        cuerpo: const SizedBox.shrink(),
        botones: [RisegButton(label: 'Cerrar', onPressed: () => Navigator.of(context).pop())],
      ),
      Ok(value: final n) => CuadroDeDocumento(
        key: const Key('nomina-detalle'),
        ancho: 900,
        titulo: '${n.folio} · ${periodoDeNominaEnPalabras(n.frecuencia, n.inicio, n.fin)}',
        subtitulo: '${n.calendario} · se paga el ${diaDePagoCorto(n.pago)} · ${n.estado.nombre}',
        cuerpo: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            for (final r in n.renglones)
              _RenglonDeLaNomina(r),
            const Divider(),
            Row(
              children: [
                const Expanded(child: Text('Total', style: AppTypography.bodyStrong)),
                Text(importeEnPantalla(n.totalMenores, n.moneda), style: AppTypography.heading3),
              ],
            ),
            if (n.fuera.isNotEmpty) ...[
              _Subtitulo('Quedaron fuera · ${n.fuera.length}'),
              for (final f in n.fuera) Text('${f.nombre} · No. ${f.numero}: ${f.motivo}', style: AppTypography.body),
            ],
            Text(
              'Revisar cada renglón, las faltas, cerrarla y pagarla llega con la siguiente parte de Nómina.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ],
        ),
        botones: [RisegButton(label: 'Cerrar', onPressed: () => Navigator.of(context).pop())],
      ),
    };
  }
}

class _RenglonDeLaNomina extends StatelessWidget {
  const _RenglonDeLaNomina(this.r);

  final RenglonDeNomina r;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sueldo = r.porDia
        ? 'Por día · ${importeEnPantalla(r.tarifaDiariaMenores, r.moneda)} · sus días se capturan en su renglón'
        : '${r.diasPagables} días · sueldo ${importeEnPantalla(r.sueldoMenores, r.moneda)}';
    // UN BONO QUE NO TOCA NO SE NOMBRA: «Bono acordado $0.00» sólo estorba (ronda de Nómina 8A).
    final queTocan = [for (final b in r.bonos) if (b.montoMenores > 0) b];
    final bonos = queTocan.isEmpty
        ? 'sin bonos'
        : queTocan.map((b) => '${b.nombre} ${importeEnPantalla(b.montoMenores, r.moneda)}').join(' · ');

    return Container(
      key: Key('nomina-renglon-${r.numero}'),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r.nombre} · No. ${r.numero}', style: AppTypography.bodyStrong),
                Text('$sueldo · $bonos', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                for (final f in r.faltasCubiertas)
                  Text(
                    'Faltó el ${diaYMes(f.dia)}, cubierta con ${f.folio}: por decidir si se descuenta',
                    style: AppTypography.caption.copyWith(color: colors.warning),
                  ),
              ],
            ),
          ),
          Text(importeEnPantalla(r.totalMenores, r.moneda), style: AppTypography.bodyStrong),
        ],
      ),
    );
  }
}

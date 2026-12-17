/// **Los cuadros de un día festivo**: agregarlo (f7-5), corregirlo y quitarlo.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/festivos_repositorio_http.dart';
import '../modelos/festivo.dart';
import 'cuadro_que_guarda.dart';
import 'piezas_de_documento.dart';

/// Lo que los tres cuadros necesitan.
typedef DondeSeCorrigenFestivos = ({
  FestivosRepositorioHttp repositorio,
  String empresaId,
  GuardiaDeSalida guardia,
});

Future<Festivo?> mostrarAgregarFestivo(
  BuildContext context, {
  required DondeSeCorrigenFestivos donde,
}) => mostrarCuadro(context, _Capturar(donde: donde, festivo: null));

Future<Festivo?> mostrarCorregirFestivo(
  BuildContext context, {
  required DondeSeCorrigenFestivos donde,
  required Festivo festivo,
}) => mostrarCuadro(context, _Capturar(donde: donde, festivo: festivo));

Future<Festivo?> mostrarQuitarFestivo(
  BuildContext context, {
  required DondeSeCorrigenFestivos donde,
  required Festivo festivo,
}) => mostrarCuadro(context, _Quitar(donde: donde, festivo: festivo));

const _noMueveNada =
    'Cambia cómo se cuentan los días hábiles en los documentos que todavía no creas. Los que ya '
    'están en la Agenda no se mueven.';

// ===========================================================================
// Agregar y corregir
// ===========================================================================

class _Capturar extends StatefulWidget {
  const _Capturar({required this.donde, required this.festivo});

  final DondeSeCorrigenFestivos donde;

  /// El que se corrige. Nulo si es nuevo.
  final Festivo? festivo;

  @override
  State<_Capturar> createState() => _CapturarState();
}

class _CapturarState extends State<_Capturar>
    with DeclaraSuTrabajoSinGuardar<_Capturar>, CuadroQueGuarda {
  static const _cuales = ['Primer', 'Segundo', 'Tercer', 'Cuarto', 'Último'];

  Festivo? get _corrige => widget.festivo;

  late final _nombre = TextEditingController(text: _corrige?.nombre);
  late final _dia = TextEditingController(text: _corrige?.regla.dia?.toString());
  final _motivo = TextEditingController();

  late ClaseDeFestivo? _clase = _corrige?.regla.clase;
  late int? _mes = _corrige?.regla.mes;
  late int? _cual = _corrige?.regla.cual;
  late int? _diaDeLaSemana = _corrige?.regla.diaDeLaSemana;
  late DiaDeNegocio? _fecha = switch (_corrige?.regla) {
    ReglaDeFestivo(:final anio?, :final mes, :final dia?) => DiaDeNegocio(anio, mes, dia),
    _ => null,
  };

  Timer? _espera;

  /// De qué regla es lo que se enseña: lo de otra, que llegó tarde, se tira.
  ReglaDeFestivo? _consultada;
  PrevioDeFestivo? _previo;
  String? _falloDelPrevio;

  late final String _alAbrir;

  String get _escrito => [
    _nombre.text,
    _dia.text,
    _motivo.text,
    _clase?.codigo,
    _mes,
    _cual,
    _diaDeLaSemana,
    _fecha?.enTexto,
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'festivo';

  @override
  String get queSePierde =>
      _corrige == null ? 'el día festivo que estabas agregando' : 'la corrección del día festivo';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    _consultar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    for (final c in [_nombre, _dia, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Nula mientras le falte algo.
  ReglaDeFestivo? get _regla => switch ((_clase, _mes, int.tryParse(_dia.text), _fecha)) {
    (ClaseDeFestivo.diaFijo, final mes?, final dia?, _) => ReglaDeFestivo(
      clase: ClaseDeFestivo.diaFijo,
      mes: mes,
      dia: dia,
    ),
    (ClaseDeFestivo.diaDeLaSemana, final mes?, _, _)
        when _cual != null && _diaDeLaSemana != null =>
      ReglaDeFestivo(
        clase: ClaseDeFestivo.diaDeLaSemana,
        mes: mes,
        cual: _cual,
        diaDeLaSemana: _diaDeLaSemana,
      ),
    (ClaseDeFestivo.unaSolaVez, _, _, final f?) => ReglaDeFestivo(
      clase: ClaseDeFestivo.unaSolaVez,
      anio: f.anio,
      mes: f.mes,
      dia: f.dia,
    ),
    _ => null,
  };

  // =========================================================================
  // Los que siguen
  // =========================================================================

  void _cambiar(VoidCallback que) {
    setState(que);

    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), _consultar);
  }

  Future<void> _consultar() async {
    final regla = _regla;
    if (regla == _consultada) return;

    _consultada = regla;
    final previo = regla == null
        ? null
        : await widget.donde.repositorio.previo(
            empresaId: widget.donde.empresaId,
            regla: regla,
          );

    if (!mounted || regla != _consultada) return;

    setState(() {
      _previo = null;
      _falloDelPrevio = null;
      previo?.when(
        ok: (p) => _previo = p,
        failure: (f) => _falloDelPrevio = MensajesHumanos.deMutacion(f),
      );
    });
  }

  // =========================================================================
  // Guardar
  // =========================================================================

  Map<String, String> get _faltas => !conFaltas
      ? const {}
      : {
          if (_nombre.text.trim().isEmpty) 'nombre': 'Escribe cómo se llama.',
          ...switch (_clase) {
            null => {'clase': 'Elige cuándo es.'},
            ClaseDeFestivo.diaFijo => {
              if (int.tryParse(_dia.text) == null) 'dia': 'Escribe el día.',
              if (_mes == null) 'mes': 'Elige el mes.',
            },
            ClaseDeFestivo.diaDeLaSemana => {
              if (_cual == null) 'cual': 'Elige cuál.',
              if (_diaDeLaSemana == null) 'semana': 'Elige el día de la semana.',
              if (_mes == null) 'mes': 'Elige el mes.',
            },
            ClaseDeFestivo.unaSolaVez => {if (_fecha == null) 'fecha': 'Elige la fecha.'},
          },
        };

  @override
  bool get listo =>
      _faltas.isEmpty && (_corrige == null || _motivo.text.trim().isNotEmpty);

  @override
  Future<void> mandar() async {
    final (:repositorio, :empresaId, guardia: _) = widget.donde;
    final nombre = _nombre.text.trim();
    final regla = _regla!;

    final hecho = switch (_corrige) {
      null => await repositorio.agregar(empresaId: empresaId, nombre: nombre, regla: regla),
      final f => await repositorio.corregir(
        empresaId,
        f,
        nombre: nombre,
        regla: regla,
        motivo: _motivo.text.trim(),
      ),
    };

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;

    return cuadro(
      titulo: _corrige == null ? 'Agregar un día festivo' : 'Corregir el día festivo',
      subtitulo: switch (_corrige) {
        null => null,
        final f => '${f.nombre} · ${f.cuandoEs}',
      },
      boton: _corrige == null ? 'Agregar el día' : 'Guardar la corrección',
      cuerpo: [
        RisegTextField(
          key: const Key('festivo-nombre'),
          label: '¿Cómo se llama?',
          controller: _nombre,
          errorText: faltas['nombre'],
          inputFormatters: [LengthLimitingTextInputFormatter(120)],
          onChanged: (_) => setState(() {}),
        ),
        _cuandoEs(faltas['clase']),
        ..._campos(faltas),
        if (_falloDelPrevio case final f?)
          CajaDeAviso(key: const Key('festivo-previo-fallo'), mensaje: f),
        if (_previo case final p?) _siguientes(p),
        const CajaDeAviso(mensaje: _noMueveNada),
        if (_corrige != null) campoDelMotivo('¿Por qué se corrige?', _motivo),
      ],
    );
  }

  Widget _cuandoEs(String? falta) {
    final opciones = [
      for (final c in ClaseDeFestivo.values)
        RisegOpcion(
          key: Key('festivo-${c.codigo}'),
          titulo: c.nombre,
          subtitulo: c.ejemplo,
          marcada: c == _clase,
          alPulsar: () => _cambiar(() => _clase = c),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        const Text('¿Cuándo es?', style: AppTypography.bodyStrong),
        LayoutBuilder(
          builder: (context, caja) => caja.maxWidth < 600
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: opciones)
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.sm,
                    children: [for (final o in opciones) Expanded(child: o)],
                  ),
                ),
        ),
        if (falta != null)
          Text(falta, style: AppTypography.caption.copyWith(color: context.colors.error)),
      ],
    );
  }

  List<Widget> _campos(Map<String, String> faltas) {
    final mes = _elegir(
      'mes',
      'Mes',
      _mes,
      {for (var m = 1; m <= 12; m++) m: conMayuscula(mesCompleto(DiaDeNegocio(2000, m, 1)))},
      faltas['mes'],
      (m) => _mes = m,
    );

    return switch (_clase) {
      null => const [],
      ClaseDeFestivo.diaFijo => [
        EnFila([
          RisegTextField(
            key: const Key('festivo-dia'),
            label: 'Día',
            controller: _dia,
            errorText: faltas['dia'],
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            onChanged: (_) => _cambiar(() {}),
          ),
          mes,
        ]),
      ],
      ClaseDeFestivo.diaDeLaSemana => [
        EnFila([
          _elegir(
            'cual',
            'Cuál',
            _cual,
            {for (final (i, c) in _cuales.indexed) i + 1: c},
            faltas['cual'],
            (c) => _cual = c,
          ),
          _elegir(
            'semana',
            'Día de la semana',
            _diaDeLaSemana,
            {for (var d = 1; d <= 7; d++) d: nombreDelDiaDeLaSemana(d)},
            faltas['semana'],
            (d) => _diaDeLaSemana = d,
          ),
          mes,
        ]),
      ],
      ClaseDeFestivo.unaSolaVez => [
        RisegDateField(
          key: const Key('festivo-fecha'),
          label: 'Fecha',
          value: _fecha?.comoFechaLocal,
          errorText: faltas['fecha'],
          firstDate: const DiaDeNegocio(2000, 1, 1).comoFechaLocal,
          lastDate: const DiaDeNegocio(2100, 12, 31).comoFechaLocal,
          onChanged: (v) => _cambiar(() => _fecha = DiaDeNegocio.deFechaLocal(v)),
        ),
      ],
    };
  }

  Widget _elegir(
    String cual,
    String etiqueta,
    int? elegido,
    Map<int, String> opciones,
    String? falta,
    ValueChanged<int?> alElegir,
  ) => RisegSelect<int>(
    key: Key('festivo-$cual'),
    label: etiqueta,
    value: elegido,
    hint: 'Elige',
    errorText: falta,
    items: [
      for (final MapEntry(:key, :value) in opciones.entries)
        RisegSelectItem(value: key, label: value),
    ],
    onChanged: (v) => _cambiar(() => alElegir(v)),
  );

  Widget _siguientes(PrevioDeFestivo p) => RecuadroAzul(
    key: const Key('festivo-siguientes'),
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xxs,
      children: [
        Text(
          p.siguientes.length == 1 ? 'El siguiente' : 'Los siguientes',
          style: AppTypography.bodyStrong,
        ),
        Text(
          p.siguientes.isEmpty
              ? 'Ninguno: esa fecha ya pasó.'
              : p.siguientes.map(fechaConDiaDeLaSemana).join(' · '),
          style: AppTypography.body,
        ),
      ],
    ),
  );
}

// ===========================================================================
// Quitar
// ===========================================================================

class _Quitar extends StatefulWidget {
  const _Quitar({required this.donde, required this.festivo});

  final DondeSeCorrigenFestivos donde;
  final Festivo festivo;

  @override
  State<_Quitar> createState() => _QuitarState();
}

class _QuitarState extends State<_Quitar>
    with DeclaraSuTrabajoSinGuardar<_Quitar>, CuadroQueGuarda {
  final _motivo = TextEditingController();

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'festivo';

  @override
  String get queSePierde => 'el motivo por el que quitabas el día festivo';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.isNotEmpty;

  @override
  bool get listo => _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.quitar(
      widget.donde.empresaId,
      widget.festivo,
      motivo: _motivo.text.trim(),
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) => cuadro(
    titulo: 'Quitar el día festivo',
    subtitulo: '${widget.festivo.nombre} · ${widget.festivo.cuandoEs}',
    boton: 'Quitar el día',
    salir: 'Volver',
    destruye: true,
    cuerpo: [
      const CajaDeAviso(mensaje: _noMueveNada),
      campoDelMotivo(
        '¿Por qué se quita?',
        _motivo,
        ayuda: 'Queda en la pestaña «Quitados», y de ahí se puede volver a poner.',
      ),
    ],
  );
}

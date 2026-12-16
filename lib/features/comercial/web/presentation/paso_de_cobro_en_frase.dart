import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../modelos/cobro.dart';
import 'captura_del_cobro.dart';

const diasDeLaSemana = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

const _ordinales = ['primer', 'segundo', 'tercer', 'cuarto', 'último'];

/// Un selector **dentro de una frase**: sin título encima, porque la frase ya dice qué es.
/// [etiqueta] la lee un lector de pantalla.
class SelectorEnFrase<T extends Object> extends StatelessWidget {
  const SelectorEnFrase({
    required this.etiqueta,
    required this.ancho,
    required this.valor,
    required this.opciones,
    required this.alElegir,
    super.key,
  });

  final String etiqueta;
  final double ancho;
  final T? valor;
  final List<(T, String)> opciones;
  final ValueChanged<T> alElegir;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: ancho,
    child: Semantics(
      label: etiqueta,
      child: DropdownButtonFormField<T>(
        value: valor,
        isExpanded: true,
        isDense: true,
        hint: const Text('Elige'),
        style: AppTypography.body.copyWith(color: context.colors.textPrimary),
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
        ),
        items: [
          for (final (v, nombre) in opciones)
            DropdownMenuItem(
              value: v,
              child: Text(nombre, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => v == null ? null : alElegir(v),
      ),
    ),
  );
}

/// Un número dentro de una frase.
class NumeroEnFrase extends StatelessWidget {
  const NumeroEnFrase({
    required this.etiqueta,
    required this.controlador,
    required this.alCambiar,
    super.key,
  });

  final String etiqueta;
  final TextEditingController controlador;
  final ValueChanged<int?> alCambiar;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 64,
    child: Semantics(
      label: etiqueta,
      child: TextField(
        controller: controlador,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        style: AppTypography.body.copyWith(color: context.colors.textPrimary),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.sm,
          ),
        ),
        onChanged: (t) => alCambiar(int.tryParse(t)),
      ),
    ),
  );
}

/// Un renglón de «¿Qué días?»: el nombre a la izquierda, la frase en medio, y a la derecha
/// «Fija» o las flechas y la ✕.
class RenglonDeDias extends StatelessWidget {
  const RenglonDeDias({
    required this.nombre,
    required this.frase,
    this.alFinal,
    this.error,
    super.key,
  });

  final Widget nombre;
  final List<Widget> frase;
  final Widget? alFinal;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final cuerpo = Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: frase,
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 620
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: nombre),
                          if (alFinal case final f?) f,
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      cuerpo,
                    ],
                  )
                : Row(
                    children: [
                      SizedBox(width: 170, child: nombre),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: cuerpo),
                      if (alFinal case final f?) f,
                    ],
                  ),
          ),
          if (error case final e?) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(e, style: AppTypography.caption.copyWith(color: colors.error)),
          ],
        ],
      ),
    );
  }
}

/// **Un paso del cobro, armado como una frase** (Cobranza F1, imagen 2).
class PasoDeCobroEnFrase extends StatefulWidget {
  const PasoDeCobroEnFrase({
    required this.paso,
    required this.lugar,
    required this.todos,
    required this.alCambiar,
    this.alMover,
    this.alQuitar,
    this.error,
    super.key,
  });

  final EtapaEnCaptura paso;
  final int lugar;
  final List<EtapaEnCaptura> todos;
  final VoidCallback alCambiar;
  final void Function(int cuanto)? alMover;
  final VoidCallback? alQuitar;
  final String? error;

  @override
  State<PasoDeCobroEnFrase> createState() => _PasoDeCobroEnFraseState();
}

class _PasoDeCobroEnFraseState extends State<PasoDeCobroEnFrase> {
  EtapaEnCaptura get _p => widget.paso;

  late final _nombre = TextEditingController(text: _p.nombre);
  late final _dia = TextEditingController(text: _p.diaDelMes?.toString());
  late final _dias = TextEditingController(text: _p.dias?.toString());

  static const _elCierre = 'cierre';

  @override
  void dispose() {
    _nombre.dispose();
    _dia.dispose();
    _dias.dispose();
    super.dispose();
  }

  void _poner(VoidCallback cambio) {
    cambio();
    widget.alCambiar();
  }

  Key _clave(String parte) => Key('cobro-paso-${widget.lugar}-$parte');

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return RenglonDeDias(
      error: widget.error,
      nombre: _p.esFija
          ? Text(_p.etiqueta, style: AppTypography.bodyStrong)
          : TextField(
              key: _clave('nombre'),
              controller: _nombre,
              style: AppTypography.bodyStrong.copyWith(color: colors.textPrimary),
              inputFormatters: [LengthLimitingTextInputFormatter(80)],
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Nombre del paso',
              ),
              onChanged: (t) => _poner(() => _p.nombre = t),
            ),
      frase: [
        SelectorEnFrase<FormaDeFecha>(
          key: _clave('forma'),
          etiqueta: 'Cuándo: ${_p.etiqueta}',
          ancho: 248,
          valor: _p.forma,
          opciones: [for (final f in FormaDeFecha.values) (f, f.nombre)],
          alElegir: (f) => _poner(() => _p.forma = f),
        ),
        ...switch (_p.forma) {
          null => const <Widget>[],
          FormaDeFecha.diaFijo => [
            const Text('día', style: AppTypography.body),
            NumeroEnFrase(
              key: _clave('dia'),
              etiqueta: 'Día del mes',
              controlador: _dia,
              alCambiar: (n) => _poner(() => _p.diaDelMes = n),
            ),
            _mes(),
          ],
          FormaDeFecha.nesimoDia => [
            const Text('el', style: AppTypography.body),
            SelectorEnFrase<int>(
              key: _clave('ordinal'),
              etiqueta: 'Cuál del mes',
              ancho: 116,
              valor: _p.ordinal,
              opciones: [for (final (i, o) in _ordinales.indexed) (i + 1, o)],
              alElegir: (v) => _poner(() => _p.ordinal = v),
            ),
            _diaDeLaSemana(),
            _mes(),
          ],
          FormaDeFecha.diasDespues => [
            NumeroEnFrase(
              key: _clave('dias'),
              etiqueta: 'Cuántos días',
              controlador: _dias,
              alCambiar: (n) => _poner(() => _p.dias = n),
            ),
            SelectorEnFrase<bool>(
              key: _clave('habiles'),
              etiqueta: 'Hábiles o naturales',
              ancho: 158,
              valor: _p.habiles,
              opciones: const [(false, 'días naturales'), (true, 'días hábiles')],
              alElegir: (v) => _poner(() => _p.habiles = v),
            ),
            ..._despuesDe(),
          ],
          FormaDeFecha.siguienteDia => [_diaDeLaSemana(), ..._despuesDe()],
        },
      ],
      alFinal: _p.esFija
          ? Text('Fija', style: AppTypography.caption.copyWith(color: colors.textMuted))
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (icono, ayuda, accion) in [
                  (Icons.arrow_upward, 'Subir este paso', () => widget.alMover?.call(-1)),
                  (Icons.arrow_downward, 'Bajar este paso', () => widget.alMover?.call(1)),
                  (Icons.close, 'Quitar este paso', () => widget.alQuitar?.call()),
                ])
                  IconButton(
                    tooltip: ayuda,
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: accion,
                    icon: Icon(icono),
                  ),
              ],
            ),
    );
  }

  Widget _mes() => SelectorEnFrase<MesDeLaRegla>(
    key: _clave('mes'),
    etiqueta: 'De qué mes',
    ancho: 284,
    valor: _p.mes,
    opciones: [for (final m in MesDeLaRegla.values) (m, m.nombre)],
    alElegir: (v) => _poner(() => _p.mes = v),
  );

  Widget _diaDeLaSemana() => SelectorEnFrase<int>(
    key: _clave('semana'),
    etiqueta: 'Día de la semana',
    ancho: 130,
    valor: _p.diaDeLaSemana,
    opciones: [for (final (i, d) in diasDeLaSemana.indexed) (i + 1, d)],
    alElegir: (v) => _poner(() => _p.diaDeLaSemana = v),
  );

  List<Widget> _despuesDe() => [
    const Text('después de', style: AppTypography.body),
    SelectorEnFrase<Object>(
      key: _clave('desde'),
      etiqueta: 'Después de qué',
      ancho: 200,
      valor: _p.desdeElCierre ? _elCierre : _p.desde,
      opciones: [
        // 🚫 UN PASO NO CUENTA DESDE SÍ MISMO.
        for (final e in widget.todos)
          if (!identical(e, _p)) (e, '«${e.etiqueta}»'),
        (_elCierre, 'que cierra el periodo'),
      ],
      alElegir: (v) => _poner(() {
        _p
          ..desde = v is EtapaEnCaptura ? v : null
          ..desdeElCierre = v == _elCierre;
      }),
    ),
  ];
}

// C7-2 · RENOVAR CON EL MISMO ASISTENTE: lo que se decide de las líneas que YA cobran.
//
// 🔑 **El alta (C7-1) sólo captura líneas nuevas; la renovación además decide qué pasa con
// cada línea que el servicio ya cobraba**: sigue con el mismo precio, pasa a otro, o ya no se
// cobra. Son las tres salidas de `POST …/renew`, y por eso se mandan con la misma forma
// ([ServicioRenovadoEnviado]). Las pantallas las aprobó el dueño el 14-dic-2026.
//
// ⚠️ **La regla de cada línea es la del diálogo de renovación** —[sigueCobrandoEnElPeriodoNuevo],
// [RenglonDeRenovacion]—, y no se copia: se importa. Lo que cambia es dónde se pregunta.
//
// <b>Importa `design_system_web.dart`, NUNCA el barrel completo</b>, que exporta un
// componente con `dart:io` y rompería la build web.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/leido.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/contratos_repositorio_http.dart' show ServicioRenovadoEnviado;
import '../datos/servicios_repositorio_http.dart' show PrecioRenovado;
import '../modelos/condicion_comercial.dart';
import 'captura_del_contrato.dart';
import 'renglones_de_renovacion.dart';

/// Cómo se nombra cada salida **en el asistente**, como en las pantallas aprobadas.
///
/// 🚫 «Ya no se cobra» y no «Dar de baja al término»: en el asistente la fecha ya está dicha
/// en la misma fila («Cobra hasta el …»), y el dueño aprobó ese texto.
String salidaEnElAsistente(DecisionDeRenovacion d) => switch (d) {
  DecisionDeRenovacion.mismoPrecio => 'Mismo precio',
  DecisionDeRenovacion.precioNuevo => 'Precio nuevo',
  DecisionDeRenovacion.darDeBaja => 'Ya no se cobra',
};

/// **Lo decidido de las líneas que ya cobran**, servicio por servicio. Sin widgets: lo leen
/// el paso 3, el resumen, el pie y el envío, y con una sola fuente no pueden discrepar.
class RenovacionDeLineas {
  /// Las líneas de cada servicio que ya existía, leídas **para el día del cierre**: el
  /// anterior al primer día del contrato nuevo.
  final Map<String, Leido<RenglonDeRenovacion>> porServicio = {};

  /// Para qué primer día se leyó cada servicio. Si el primer día cambia, se vuelven a leer:
  /// lo que cobraba el día del cierre es otra pregunta.
  final Map<String, DiaDeNegocio?> leidasPara = {};

  /// **Sin contestar hasta que alguien conteste** (decisión del dueño, 10-dic-2026): la
  /// pregunta es el acto, y darla por contestada se la saltaría.
  bool? huboAjuste;

  /// Lo elegido por línea. **Ausente es «mismo precio» en la que sigue cobrando**, y «sin
  /// contestar» en la que ya no cobraba al empezar el periodo nuevo.
  final Map<String, DecisionDeRenovacion> decisiones = {};

  /// El precio escrito por línea, en texto, tal como está en su campo.
  final Map<String, String> precios = {};

  /// Sube cada vez que algo **reescribe** los precios desde fuera del campo —el
  /// porcentaje—, para que los campos se rehagan con el texto nuevo.
  int generacion = 0;

  /// El primer día del contrato nuevo. Lo pone el asistente.
  DiaDeNegocio? arranque;

  List<RenglonDeRenovacion> renglonesDe(String? servicioId) =>
      servicioId == null ? const [] : porServicio[servicioId]?.filas ?? const [];

  bool sigue(RenglonDeRenovacion r) =>
      sigueCobrandoEnElPeriodoNuevo(r.vigente!, arranque);

  /// 🔑 **LA DECISIÓN EFECTIVA DE UNA LÍNEA, EN UN SOLO SITIO.** Nula es «sin contestar» —o
  /// que la línea no tiene nada que renovar—, y entonces no viaja.
  DecisionDeRenovacion? decisionDe(RenglonDeRenovacion r) {
    if (!r.sePuedeRenovar) return null;

    final elegida = decisiones[r.linea.id];

    if (elegida == null) return sigue(r) ? DecisionDeRenovacion.mismoPrecio : null;

    // CON «NO HUBO AJUSTE» NO HAY PRECIO NUEVO: lo que se escribió antes de cambiar la
    // respuesta no puede viajar escondido.
    if (elegida == DecisionDeRenovacion.precioNuevo && huboAjuste != true) {
      return DecisionDeRenovacion.mismoPrecio;
    }

    return elegida;
  }

  /// Las salidas que se ofrecen: sin ajuste, no hay «Precio nuevo».
  List<DecisionDeRenovacion> get salidas => [
    DecisionDeRenovacion.mismoPrecio,
    if (huboAjuste == true) DecisionDeRenovacion.precioNuevo,
    DecisionDeRenovacion.darDeBaja,
  ];

  /// El precio que la línea tendrá desde el primer día, en la forma en que se cotizó.
  int? precioDe(RenglonDeRenovacion r) => switch (decisionDe(r)) {
    null || DecisionDeRenovacion.darDeBaja => null,
    DecisionDeRenovacion.mismoPrecio => r.vigente!.precioQueSeEdita,
    // EL CAMPO VACÍO O ILEGIBLE CUENTA COMO EL QUE YA TIENE, igual que en el diálogo.
    DecisionDeRenovacion.precioNuevo =>
      menoresDeTexto(precios[r.linea.id] ?? '') ?? r.vigente!.precioQueSeEdita,
  };

  /// Lo que la línea cobrará al mes desde el primer día, sin el IVA que se suma aparte.
  int? importeDe(RenglonDeRenovacion r) {
    final precio = precioDe(r);

    if (precio == null) return null;

    return r.vigente!.modo.esPorPersona ? precio * r.vigente!.plazas : precio;
  }

  /// ¿Algún servicio elegido tiene una línea que decidir?
  bool hayQueDecidir(List<CapturaDeServicio> servicios) => servicios.any(
    (s) => renglonesDe(s.servicioId).any((r) => r.sePuedeRenovar),
  );

  /// **Lo que impide ACTIVAR la renovación.** Como borrador no se manda ningún precio, así
  /// que nada de esto bloquea guardarlo.
  List<String> faltaParaActivar(List<CapturaDeServicio> servicios) => [
    for (final s in servicios)
      if (s.servicioId case final id?) ...[
        if (porServicio[id] == null)
          'Todavía se están leyendo los precios de «${s.etiqueta}».'
        else if (porServicio[id]!.noSePudo case final porque?)
          'No se pudieron leer los precios de «${s.etiqueta}»: $porque Vuelve al paso 3 '
              'para intentarlo de nuevo.',
        for (final r in renglonesDe(id))
          if (r.vigente != null && r.tieneProgramada)
            '«${s.etiqueta} · ${r.linea.nombre}» tiene un precio programado: cancélalo en '
                'el servicio antes de renovar, porque una línea no puede tener dos precios '
                'futuros a la vez.'
          else if (r.sePuedeRenovar && decisionDe(r) == null)
            'Falta decir qué pasa con «${s.etiqueta} · ${r.linea.nombre}»: cobraba hasta el '
                '${fechaDeNegocioCorta(r.vigente!.termino!)}.',
      ],
    if (huboAjuste == null && hayQueDecidir(servicios))
      'Falta contestar en el paso 3 si hubo ajuste de precio.',
  ];

  /// Los precios que viajan al activar: por servicio, **cada línea que cobra**.
  List<ServicioRenovadoEnviado> aEnviar(List<CapturaDeServicio> servicios) => [
    for (final s in servicios)
      if (s.servicioId case final id?)
        if (renglonesDe(id).where((r) => decisionDe(r) != null).toList()
            case final decididas when decididas.isNotEmpty)
          ServicioRenovadoEnviado(
            servicioId: id,
            precios: [
              for (final r in decididas)
                PrecioRenovado(
                  lineaId: r.linea.id,
                  precioUnitarioMenores: r.vigente!.modo.esPorPersona ? precioDe(r) : null,
                  totalMensualMenores: r.vigente!.modo.esPorPersona ? null : precioDe(r),
                  version: r.vigente!.version,
                  darDeBaja: decisionDe(r) == DecisionDeRenovacion.darDeBaja,
                ),
            ],
          ),
  ];

  /// Lo que cobran desde el primer día las líneas que ya existían, por tratamiento de IVA.
  Map<TratamientoDeIva, int> totales(List<CapturaDeServicio> servicios) {
    final suma = <TratamientoDeIva, int>{};

    for (final s in servicios) {
      for (final r in renglonesDe(s.servicioId)) {
        final importe = importeDe(r);
        final iva = r.vigente?.tratamientoDeIva;

        if (importe == null || iva == null) continue;

        suma[iva] = (suma[iva] ?? 0) + importe;
      }
    }

    return suma;
  }

  /// Cuántas líneas que ya existían siguen cobrando.
  int cuantasSiguen(List<CapturaDeServicio> servicios) => servicios.fold(
    0,
    (n, s) => n + renglonesDe(s.servicioId).where((r) => importeDe(r) != null).length,
  );

  /// **El porcentaje sólo rellena**: cada precio se puede cambiar después. Se redondea al
  /// centavo, que es la unidad en que se guarda el dinero.
  void aplicarPorcentaje(double porcentaje, List<CapturaDeServicio> servicios) {
    for (final s in servicios) {
      for (final r in renglonesDe(s.servicioId)) {
        final decision = decisionDe(r);

        // LA QUE YA NO SE COBRA O FALTA POR CONTESTAR NO SE TOCA: ponerle precio la
        // metería en la renovación sin que nadie lo decidiera.
        if (decision == null || decision == DecisionDeRenovacion.darDeBaja) continue;

        final nuevo = (r.vigente!.precioQueSeEdita * (1 + porcentaje / 100)).round();

        precios[r.linea.id] = textoDeMenores(nuevo);
        decisiones[r.linea.id] = DecisionDeRenovacion.precioNuevo;
      }
    }

    generacion++;
  }
}

// ===========================================================================
// La pregunta del ajuste, arriba del paso 3
// ===========================================================================

/// «¿Hubo ajuste de precio?», con el porcentaje opcional y «Aplicar a todas».
///
/// 🚫 **EL AUMENTO NO SE SUGIERE**: el porcentaje nace vacío y sólo existe cuando se dijo
/// que hubo ajuste. Es una calculadora, no una propuesta.
class PreguntaDelAjuste extends StatefulWidget {
  const PreguntaDelAjuste({
    required this.renovacion,
    required this.servicios,
    required this.habilitado,
    required this.alCambiar,
    super.key,
  });

  final RenovacionDeLineas renovacion;
  final List<CapturaDeServicio> servicios;
  final bool habilitado;
  final VoidCallback alCambiar;

  @override
  State<PreguntaDelAjuste> createState() => _PreguntaDelAjusteState();
}

class _PreguntaDelAjusteState extends State<PreguntaDelAjuste> {
  final _porcentaje = TextEditingController();

  @override
  void dispose() {
    _porcentaje.dispose();

    super.dispose();
  }

  double? get _escrito {
    final valor = double.tryParse(_porcentaje.text.trim());

    return valor == null || valor < 0 ? null : valor;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = widget.renovacion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('¿Hubo ajuste de precio?', style: AppTypography.bodyStrong),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            for (final (valor, texto) in [
              (false, 'No, los mismos precios'),
              (true, 'Sí, hubo ajuste'),
            ])
              SizedBox(
                width: 260,
                child: RisegOpcion(
                  key: Key('asistente-ajuste-${valor ? 'si' : 'no'}'),
                  titulo: texto,
                  marcada: r.huboAjuste == valor,
                  alPulsar: () {
                    if (!widget.habilitado) return;

                    r.huboAjuste = valor;
                    widget.alCambiar();
                  },
                ),
              ),
          ],
        ),
        if (r.huboAjuste == true) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 220,
                child: RisegTextField(
                  key: const Key('asistente-porcentaje'),
                  label: 'Porcentaje (opcional)',
                  controller: _porcentaje,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: RisegButton(
                  key: const Key('asistente-aplicar-porcentaje'),
                  label: 'Aplicar a todas',
                  variant: RisegButtonVariant.secondary,
                  size: RisegButtonSize.compact,
                  onPressed: !widget.habilitado || _escrito == null
                      ? null
                      : () {
                          r.aplicarPorcentaje(_escrito!, widget.servicios);
                          widget.alCambiar();
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'El porcentaje sólo rellena los precios; cada uno se puede cambiar después. '
            'Nada viene sugerido.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
        if (r.huboAjuste == false) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Con «No», cada línea sigue en el periodo nuevo con el precio que tenía. Se puede '
            'elegir «Ya no se cobra» en cualquiera.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ],
    );
  }
}

// ===========================================================================
// Las líneas que ya cobraba un servicio, dentro de su bloque del paso 3
// ===========================================================================

/// La tabla de las líneas que **ya cobraba** un servicio: cuánto cobraba, qué pasa, y el
/// precio desde el primer día del contrato nuevo.
class LineasQueYaCobra extends StatelessWidget {
  const LineasQueYaCobra({
    required this.servicio,
    required this.renovacion,
    required this.habilitado,
    required this.alCambiar,
    this.alReintentar,
    super.key,
  });

  final CapturaDeServicio servicio;
  final RenovacionDeLineas renovacion;
  final bool habilitado;
  final VoidCallback alCambiar;
  final VoidCallback? alReintentar;

  static const _anchos = [70.0, 130.0, 190.0, 170.0, 110.0, 130.0];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final id = servicio.servicioId;

    if (id == null) return const SizedBox.shrink();

    final leido = renovacion.porServicio[id];

    if (leido == null) {
      return Text(
        'Leyendo lo que cobra este servicio…',
        style: AppTypography.caption.copyWith(color: colors.textMuted),
      );
    }

    if (leido.noSePudo case final porque?) {
      return Row(
        children: [
          Expanded(
            child: Text(
              'No se pudo leer lo que cobra este servicio: $porque',
              style: AppTypography.caption.copyWith(color: colors.error),
            ),
          ),
          if (alReintentar != null)
            RisegButton(
              label: 'Intentar de nuevo',
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: habilitado ? alReintentar : null,
            ),
        ],
      );
    }

    final conPrecio = [
      for (final r in leido.filas)
        if (r.vigente != null) r,
    ];

    if (conPrecio.isEmpty) {
      return Text(
        'Este servicio no tiene ninguna línea con precio. Agrega las que se cobran, o déjalo '
        'así: el contrato lo cubre pero no cobra nada por él.',
        style: AppTypography.caption.copyWith(color: colors.warning),
      );
    }

    final arranque = renovacion.arranque;

    // ⚠️ EN UNA VENTANA ANGOSTA LA TABLA SE DESPLAZA DE LADO en vez de desbordarse: sus
    // columnas tienen ancho fijo para que el precio y el importe se lean alineados.
    return LayoutBuilder(
      builder: (context, espacio) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: espacio.maxWidth < _anchoMinimo ? _anchoMinimo : espacio.maxWidth,
          child: _tabla(context, conPrecio, arranque),
        ),
      ),
    );
  }

  /// Las columnas fijas más un mínimo para el nombre de la línea.
  static final double _anchoMinimo =
      _anchos.fold<double>(0, (a, b) => a + b + AppSpacing.sm) + 220;

  Widget _tabla(
    BuildContext context,
    List<RenglonDeRenovacion> conPrecio,
    DiaDeNegocio? arranque,
  ) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fila(
          context,
          [
            'Línea',
            'Cant.',
            'Cobraba',
            'Qué pasa',
            arranque == null ? 'Precio' : 'Precio desde el ${fechaDeNegocioCorta(arranque)}',
            'IVA',
            'Al mes',
          ].map(
            (t) => Text(
              t.toUpperCase(),
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ).toList(),
        ),
        const Divider(height: AppSpacing.sm),
        for (final r in conPrecio) ...[
          _renglon(context, r),
          const SizedBox(height: AppSpacing.xs),
        ],
      ],
    );
  }

  Widget _fila(BuildContext context, List<Widget> celdas) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: celdas.first),
      for (final (i, celda) in celdas.skip(1).indexed)
        Padding(
          padding: const EdgeInsets.only(left: AppSpacing.sm),
          child: SizedBox(width: _anchos[i], child: celda),
        ),
    ],
  );

  Widget _renglon(BuildContext context, RenglonDeRenovacion r) {
    final colors = context.colors;
    final vigente = r.vigente!;
    final decision = renovacion.decisionDe(r);
    final importe = renovacion.importeDe(r);
    String cuanto(int menores) => dineroEnPantalla(menores, vigente.moneda);

    // LA PROGRAMADA BLOQUEA Y SE DICE EN SU FILA: no hay salida que elegir mientras exista.
    if (r.tieneProgramada) {
      return _fila(context, [
        Text(r.linea.nombre, style: AppTypography.body),
        Text('${vigente.plazas}'),
        Text(cuanto(vigente.precioQueSeEdita)),
        Text(
          'Tiene un precio programado: cancélalo antes de renovar.',
          style: AppTypography.caption.copyWith(color: colors.error),
        ),
        const SizedBox.shrink(),
        const SizedBox.shrink(),
        const SizedBox.shrink(),
      ]);
    }

    final termino = vigente.termino;
    final noSigue = !renovacion.sigue(r);

    return _fila(context, [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.linea.nombre, style: AppTypography.body),
          Text(
            noSigue && termino != null
                ? 'Dejó de cobrar el ${fechaDeNegocioCorta(termino)}: elige si sigue.'
                : vigente.modo.esPorPersona
                ? 'Por ${r.linea.tipo.porQue} × ${r.linea.tipo.cantidadEnPantalla(vigente.plazas)}'
                : 'Total mensual',
            style: AppTypography.caption.copyWith(
              color: noSigue ? colors.warning : colors.textMuted,
            ),
          ),
        ],
      ),
      Text('${vigente.plazas}', style: AppTypography.body),
      Text(cuanto(vigente.precioQueSeEdita), style: AppTypography.body),
      RisegSelect<DecisionDeRenovacion>(
        key: Key('asistente-salida-${r.linea.id}'),
        label: 'Qué pasa',
        value: decision,
        hint: 'Falta elegir',
        items: [
          for (final d in renovacion.salidas)
            RisegSelectItem(value: d, label: salidaEnElAsistente(d)),
        ],
        onChanged: habilitado
            ? (v) {
                if (v == null) return;

                renovacion.decisiones[r.linea.id] = v;
                alCambiar();
              }
            : null,
      ),
      switch (decision) {
        DecisionDeRenovacion.precioNuevo => _CampoDelPrecio(
          key: ValueKey('asistente-precio-${r.linea.id}-${renovacion.generacion}'),
          inicial: renovacion.precios[r.linea.id] ?? textoDeMenores(vigente.precioQueSeEdita),
          habilitado: habilitado,
          alEscribir: (t) {
            renovacion.precios[r.linea.id] = t;
            alCambiar();
          },
        ),
        DecisionDeRenovacion.darDeBaja => Text(
          switch ((noSigue ? termino : null, renovacion.arranque)) {
            (final fin?, _) =>
              'Cobró hasta el ${fechaDeNegocioCorta(fin)} y la línea queda retirada',
            (null, final inicio?) =>
              'Cobra hasta el ${fechaDeNegocioCorta(inicio.masDias(-1))} y la línea '
                  'queda retirada',
            (null, null) => 'Deja de cobrar con el periodo nuevo y la línea queda retirada',
          },
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
        DecisionDeRenovacion.mismoPrecio => Text(
          cuanto(vigente.precioQueSeEdita),
          style: AppTypography.body,
        ),
        null => const SizedBox.shrink(),
      },
      Text(vigente.tratamientoDeIva?.nombre ?? '', style: AppTypography.body),
      Text(
        importe == null ? '—' : cuanto(importe),
        style: decision == DecisionDeRenovacion.darDeBaja
            ? AppTypography.body.copyWith(
                color: colors.textMuted,
                decoration: TextDecoration.lineThrough,
              )
            : AppTypography.bodyStrong,
      ),
    ]);
  }
}

class _CampoDelPrecio extends StatefulWidget {
  const _CampoDelPrecio({
    required this.inicial,
    required this.habilitado,
    required this.alEscribir,
    super.key,
  });

  final String inicial;
  final bool habilitado;
  final ValueChanged<String> alEscribir;

  @override
  State<_CampoDelPrecio> createState() => _CampoDelPrecioState();
}

class _CampoDelPrecioState extends State<_CampoDelPrecio> {
  late final _texto = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _texto.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RisegTextField(
    label: 'Precio nuevo',
    controller: _texto,
    enabled: widget.habilitado,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
    onChanged: widget.alEscribir,
  );
}

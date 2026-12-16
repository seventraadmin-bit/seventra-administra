import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/leido.dart';
import '../../../organizacion/web/modelos/puesto.dart';
import '../modelos/condicion_comercial.dart';
import 'captura_del_contrato.dart';

/// Las llaves de una línea del asistente, **por servicio y posición**.
///
/// Públicas por lo mismo que `ClavesDeCondicion`: en este sistema de diseño la etiqueta es un
/// texto encima del campo, así que una prueba sin llaves buscaría por posición.
class ClavesDeLinea {
  const ClavesDeLinea(this.servicio, this.linea);

  final int servicio;
  final int linea;

  Key _de(String campo) => Key('asistente-$servicio-$linea-$campo');

  Key get tipo => _de('tipo');
  Key get nombre => _de('nombre');
  Key get puesto => _de('puesto');
  Key get turno => _de('turno');
  Key get entrada => _de('entrada');
  Key get cantidad => _de('cantidad');
  Key get precio => _de('precio');
  Key get modo => _de('modo');
  Key get iva => _de('iva');
  Key get mas => _de('mas');
  Key get quitar => _de('quitar');
  Key dia(int dia) => _de('dia-$dia');
}

/// **El paso 3: qué se cobra en cada servicio.**
///
/// Aprobado por el dueño el 11-dic-2026 con Puesto, Turno, Tipo por fila y «Más…», y con su
/// ajuste: un turno que se captura día por día **abre su horario solo**, fuera de «Más…».
///
/// Las reglas no viven aquí: las dice [CapturaDeLinea]. Esto las pinta.
class PasoDeLineas extends StatelessWidget {
  const PasoDeLineas({
    required this.servicios,
    required this.puestos,
    required this.turnos,
    required this.lineasQueYaTiene,
    required this.habilitado,
    required this.alCambiar,
    this.alCrearPuesto,
    this.alAgregarTurnos,
    this.alReintentar,
    this.arriba,
    this.loQueYaCobra,
    this.comoSeCobra,
    super.key,
  });

  /// **C7-2 · Sólo al renovar:** la pregunta «¿Hubo ajuste de precio?», encima de todo.
  final Widget? arriba;

  /// **C7-2 · Sólo al renovar:** las líneas que el servicio ya cobraba, con qué pasa con
  /// cada una, antes de las nuevas. Nulo en el alta.
  final Widget Function(CapturaDeServicio servicio)? loQueYaCobra;

  /// **Cobranza F1 · Sólo en un servicio nuevo:** cómo se cobra, debajo de sus líneas.
  final Widget Function(CapturaDeServicio servicio)? comoSeCobra;

  final List<CapturaDeServicio> servicios;
  final Leido<Puesto> puestos;
  final Leido<ModalidadDeTurno> turnos;

  /// Los nombres de las líneas activas de cada servicio, por su id.
  ///
  /// 🚫 **Es aviso de dinero:** lo que se añade aquí se cobra **además** de lo que el servicio
  /// ya tiene, y sin verlo alguien capturaría la misma guardia dos veces.
  final Map<String, Leido<String>> lineasQueYaTiene;

  final bool habilitado;
  final VoidCallback alCambiar;

  /// Crear un puesto o traer los turnos recomendados **sin salir**: salir perdería los pasos
  /// ya capturados. Nulos cuando no se puede.
  final Future<Puesto?> Function()? alCrearPuesto;
  final Future<void> Function()? alAgregarTurnos;

  /// Volver a pedir los puestos y los turnos que no se pudieron leer.
  final Future<void> Function()? alReintentar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (servicios.isEmpty) {
      return Text(
        'Este contrato todavía no cubre ningún servicio, así que no hay líneas que capturar. '
        'Puedes seguir al resumen o volver a elegir servicios.',
        style: AppTypography.body.copyWith(color: colors.textMuted),
      );
    }

    final avisos = [
      if (!puestos.sePudo) 'Puestos: ${puestos.noSePudo}',
      if (!turnos.sePudo) 'Turnos: ${turnos.noSePudo}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final aviso in avisos) ...[
          Text(aviso, style: AppTypography.caption.copyWith(color: colors.error)),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (avisos.isNotEmpty && alReintentar != null) ...[
          RisegButton(
            label: 'Intentar de nuevo',
            variant: RisegButtonVariant.secondary,
            size: RisegButtonSize.compact,
            onPressed: habilitado ? () => alReintentar!() : null,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (turnos.sePudo && turnos.filas.isEmpty && alAgregarTurnos != null) ...[
          Text(
            'Todavía no hay turnos en el catálogo, y una línea de personal necesita uno.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
          RisegButton(
            label: 'Agregar los turnos recomendados',
            variant: RisegButtonVariant.secondary,
            size: RisegButtonSize.compact,
            onPressed: habilitado ? () => alAgregarTurnos!() : null,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (arriba case final pregunta?) ...[
          pregunta,
          const Divider(height: AppSpacing.xxl),
        ],
        for (final (i, servicio) in servicios.indexed) ...[
          if (i > 0) const Divider(height: AppSpacing.xxl),
          _delServicio(context, i, servicio),
        ],
      ],
    );
  }

  Widget _delServicio(BuildContext context, int i, CapturaDeServicio servicio) {
    final colors = context.colors;
    final yaTiene = lineasQueYaTiene[servicio.servicioId];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(servicio.etiqueta, style: AppTypography.bodyStrong),
            if (servicio.nuevo != null)
              const RisegStatusBadge(label: 'Servicio nuevo', tone: RisegStatusTone.info),
          ],
        ),
        if (yaTiene != null && !yaTiene.sePudo)
          Text(
            'No se pudo revisar qué líneas tiene ya este servicio. Lo que añadas se cobra '
            'además de ellas.',
            style: AppTypography.caption.copyWith(color: colors.warning),
          )
        else if (yaTiene != null && yaTiene.filas.isNotEmpty)
          Text(
            'Ya tiene: ${yaTiene.filas.join(', ')}. Lo que añadas aquí se cobra además de '
            'eso.',
            style: AppTypography.caption.copyWith(color: colors.warning),
          ),
        const SizedBox(height: AppSpacing.sm),
        if (loQueYaCobra case final yaCobra?) ...[
          yaCobra(servicio),
          const SizedBox(height: AppSpacing.md),
        ],
        for (final (j, linea) in servicio.lineas.indexed) ...[
          _FilaDeLinea(
            // POR IDENTIDAD Y NO POR POSICIÓN: al quitar la primera, los textos de la segunda
            // se quedarían en los campos de la que se fue.
            key: ObjectKey(linea),
            claves: ClavesDeLinea(i, j),
            linea: linea,
            puestos: puestos.filas,
            turnos: turnos.filas,
            habilitado: habilitado,
            alCambiar: alCambiar,
            alCrearPuesto: alCrearPuesto,
            alQuitar: () {
              servicio.lineas.remove(linea);
              alCambiar();
            },
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        RisegButton(
          key: Key('asistente-$i-anadir'),
          label: 'Añadir una línea a este servicio',
          icon: Icons.add,
          variant: RisegButtonVariant.secondary,
          size: RisegButtonSize.compact,
          onPressed: habilitado
              ? () {
                  servicio.lineas.add(CapturaDeLinea());
                  alCambiar();
                }
              : null,
        ),
        if (comoSeCobra case final cobro? when servicio.nuevo != null) ...[
          const SizedBox(height: AppSpacing.md),
          cobro(servicio),
        ],
      ],
    );
  }
}

class _FilaDeLinea extends StatefulWidget {
  const _FilaDeLinea({
    required this.claves,
    required this.linea,
    required this.puestos,
    required this.turnos,
    required this.habilitado,
    required this.alCambiar,
    required this.alQuitar,
    required this.alCrearPuesto,
    super.key,
  });

  final ClavesDeLinea claves;
  final CapturaDeLinea linea;
  final List<Puesto> puestos;
  final List<ModalidadDeTurno> turnos;
  final bool habilitado;
  final VoidCallback alCambiar;
  final VoidCallback alQuitar;
  final Future<Puesto?> Function()? alCrearPuesto;

  @override
  State<_FilaDeLinea> createState() => _FilaDeLineaState();
}

class _FilaDeLineaState extends State<_FilaDeLinea> {
  CapturaDeLinea get _l => widget.linea;

  // NACEN DE LO CAPTURADO: al volver de otro paso esta fila se monta otra vez.
  late final _nombre = TextEditingController(text: _l.nombre);
  late final _cantidad = TextEditingController(text: _l.cantidad?.toString());
  late final _precio = TextEditingController(text: _dinero(_l.precioMenores));
  late final _descripcion = TextEditingController(text: _l.descripcion);
  late final _observaciones = TextEditingController(text: _l.observaciones);
  late final _sueldo = TextEditingController(text: _dinero(_l.sueldoDeReferenciaMenores));
  late final _bono = TextEditingController(text: _dinero(_l.bonoDeReferenciaMenores));

  bool _masAbierto = false;

  static String? _dinero(int? menores) =>
      menores == null ? null : textoDeMenores(menores);

  static final _numeros = [FilteringTextInputFormatter.digitsOnly];
  static final _importe = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];

  static const _dias = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];

  @override
  void dispose() {
    for (final c in [
      _nombre,
      _cantidad,
      _precio,
      _descripcion,
      _observaciones,
      _sueldo,
      _bono,
    ]) {
      c.dispose();
    }

    super.dispose();
  }

  void _poner(VoidCallback cambio) {
    setState(cambio);
    widget.alCambiar();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final personal = _l.tipo.esPersonal;
    final titulo = _l.nombre.trim().isEmpty ? 'esta línea' : '«${_l.nombre.trim()}»';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _rejilla([
            (
              118,
              RisegSelect<TipoDeLinea>(
                key: widget.claves.tipo,
                label: 'Tipo',
                value: _l.tipo,
                enabled: widget.habilitado,
                items: [
                  for (final t in TipoDeLinea.values)
                    RisegSelectItem(value: t, label: t.nombre),
                ],
                onChanged: (t) => _poner(() => _l.tipo = t ?? _l.tipo),
              ),
            ),
            (
              180,
              RisegTextField(
                key: widget.claves.nombre,
                label: 'Línea',
                controller: _nombre,
                enabled: widget.habilitado,
                onChanged: (t) => _poner(() => _l.nombre = t),
              ),
            ),
            (150, personal ? _puesto() : _noAplica('Puesto')),
            (150, personal ? _turno() : _noAplica('Turno')),
            (
              120,
              _l.pideHoraDeEntrada
                  ? RisegTimeField(
                      key: widget.claves.entrada,
                      label: 'Entra',
                      value: _hora(_l.entradaMinuto),
                      enabled: widget.habilitado,
                      onChanged: (h) => _poner(() => _l.entradaMinuto = _minutos(h)),
                    )
                  : _noAplica('Entra', texto: '—'),
            ),
            (
              84,
              RisegTextField(
                key: widget.claves.cantidad,
                label: 'Cantidad',
                controller: _cantidad,
                enabled: widget.habilitado,
                keyboardType: TextInputType.number,
                inputFormatters: _numeros,
                onChanged: (t) => _poner(() => _l.cantidad = int.tryParse(t)),
              ),
            ),
            (
              112,
              RisegTextField(
                key: widget.claves.precio,
                label: 'Precio',
                controller: _precio,
                enabled: widget.habilitado,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _importe,
                onChanged: (t) => _poner(() => _l.precioMenores = menoresDeTexto(t)),
              ),
            ),
            (
              150,
              RisegSelect<ModoDeCotizacion>(
                key: widget.claves.modo,
                label: 'Cómo se cobra',
                value: _l.modo,
                enabled: widget.habilitado,
                items: [
                  // 🔑 «POR UNIDAD» EN UN CONCEPTO (dueño, 14-dic-2026): ahí se cobra
                  // material, maquinaria o radios, y «por persona» no dice nada de eso.
                  RisegSelectItem(
                    value: ModoDeCotizacion.porPersona,
                    label: _l.tipo.esPersonal ? 'Por persona' : 'Por unidad',
                  ),
                  const RisegSelectItem(
                    value: ModoDeCotizacion.totalMensual,
                    label: 'Total mensual',
                  ),
                ],
                onChanged: (m) => _poner(() => _l.modo = m ?? _l.modo),
              ),
            ),
            (
              130,
              RisegSelect<TratamientoDeIva>(
                key: widget.claves.iva,
                label: 'IVA',
                value: _l.iva,
                enabled: widget.habilitado,
                items: [
                  for (final t in TratamientoDeIva.values)
                    RisegSelectItem(value: t, label: t.nombre),
                ],
                onChanged: (t) => _poner(() => _l.iva = t ?? _l.iva),
              ),
            ),
          ]),
          if (_plazaEnPantalla case final plaza?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(plaza, style: AppTypography.caption.copyWith(color: colors.textMuted)),
          ],
          // 🔑 FUERA DE «MÁS…» Y SIN QUE NADIE LO ABRA (dueño, 11-dic-2026): sin los días y
          // sus horas, esta línea no dice qué se cobra.
          if (_l.pideHorarioSemanal) ...[
            const SizedBox(height: AppSpacing.md),
            Text('El horario de $titulo', style: AppTypography.bodyStrong),
            Text(
              'Obligatorio para guardar esta línea. Para terminar a medianoche, pon 00:00.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
            for (final dia in _l.horario) _filaDelDia(dia),
          ],
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            children: [
              TextButton(
                key: widget.claves.mas,
                onPressed: () => setState(() => _masAbierto = !_masAbierto),
                child: Text(_masAbierto ? 'Menos' : 'Más… de $titulo'),
              ),
              if (personal && widget.alCrearPuesto != null)
                TextButton(
                  onPressed: widget.habilitado ? _crearPuesto : null,
                  child: const Text('Crear un puesto'),
                ),
              TextButton(
                key: widget.claves.quitar,
                onPressed: widget.habilitado ? widget.alQuitar : null,
                child: const Text('Quitar esta línea'),
              ),
            ],
          ),
          if (_masAbierto) _mas(personal),
        ],
      ),
    );
  }

  /// En ancho, una sola fila; en angosto, los mismos campos se acomodan hacia abajo.
  Widget _rejilla(List<(double, Widget)> campos) => LayoutBuilder(
    builder: (context, caja) {
      final ancho = campos.fold<double>(0, (s, c) => s + c.$1 + AppSpacing.xs);

      // CON HOLGURA: en un portátil de 1366 faltan unos puntos, y tirar el IVA a un segundo
      // renglón por eso rompe la rejilla que se aprobó.
      if (caja.maxWidth < ancho * 0.92) {
        return Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.sm,
          children: [for (final (w, campo) in campos) SizedBox(width: w, child: campo)],
        );
      }

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (w, campo)) in campos.indexed) ...[
            if (i > 0) const SizedBox(width: AppSpacing.xs),
            Expanded(flex: w.round(), child: campo),
          ],
        ],
      );
    },
  );

  Widget _noAplica(String etiqueta, {String texto = 'No aplica'}) => RisegTextField(
    key: ValueKey('no-aplica-$etiqueta'),
    label: etiqueta,
    hint: texto,
    enabled: false,
  );

  /// Sólo **operativos y activos**: los demás se rechazan al guardar.
  Widget _puesto() => RisegSelect<String>(
    key: widget.claves.puesto,
    label: 'Puesto',
    value: _l.puestoId,
    hint: 'Elige',
    enabled: widget.habilitado,
    items: [
      for (final p in widget.puestos)
        if (p.tipo == 'operativo' && p.activo)
          RisegSelectItem(value: p.id, label: p.nombre),
    ],
    onChanged: (id) => _poner(() => _l.puestoId = id),
  );

  Widget _turno() => RisegSelect<String>(
    key: widget.claves.turno,
    label: 'Turno',
    value: _l.turno?.id,
    hint: 'Elige',
    enabled: widget.habilitado,
    items: [
      for (final t in widget.turnos)
        if (t.estaActiva) RisegSelectItem(value: t.id, label: t.nombre),
    ],
    onChanged: (id) => _poner(
      () => _l.elegirTurno(widget.turnos.where((t) => t.id == id).firstOrNull),
    ),
  );

  Future<void> _crearPuesto() async {
    final puesto = await widget.alCrearPuesto!();

    if (puesto == null || !mounted) return;

    _poner(() => _l.puestoId = puesto.id);
  }

  Widget _filaDelDia(BloqueDelDia dia) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs),
    child: Wrap(
      spacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 150,
          child: RisegCheckbox(
            key: widget.claves.dia(dia.dia),
            label: _dias[dia.dia - 1],
            value: dia.marcado,
            enabled: widget.habilitado,
            onChanged: (v) => _poner(() => dia.marcado = v),
          ),
        ),
        if (dia.marcado) ...[
          SizedBox(
            width: 150,
            child: RisegTimeField(
              label: 'De',
              value: _hora(dia.desdeMinuto),
              enabled: widget.habilitado,
              onChanged: (h) => _poner(() => dia.desdeMinuto = _minutos(h)),
            ),
          ),
          SizedBox(
            width: 150,
            child: RisegTimeField(
              label: 'A',
              value: _hora(dia.hastaMinuto),
              enabled: widget.habilitado,
              // 00:00 COMO FIN ES LA MEDIANOCHE DEL FINAL DEL DÍA, el minuto 1440.
              onChanged: (h) => _poner(
                () => dia.hastaMinuto = _minutos(h) == 0 ? 1440 : _minutos(h),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _mas(bool personal) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: AppSpacing.xs),
      RisegTextField(
        label: 'Descripción (opcional)',
        controller: _descripcion,
        enabled: widget.habilitado,
        // EL TOPE ES EL DEL SERVIDOR: se frena al escribir y no al guardar.
        inputFormatters: [LengthLimitingTextInputFormatter(500)],
        onChanged: (t) => _poner(() => _l.descripcion = t),
      ),
      const SizedBox(height: AppSpacing.sm),
      RisegTextField(
        label: 'Observaciones (opcional)',
        controller: _observaciones,
        enabled: widget.habilitado,
        maxLines: 2,
        onChanged: (t) => _poner(() => _l.observaciones = t),
      ),
      if (personal) ...[
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            SizedBox(
              width: 260,
              child: RisegTextField(
                label: 'Sueldo de referencia (opcional)',
                controller: _sueldo,
                enabled: widget.habilitado,
                inputFormatters: _importe,
                onChanged: (t) =>
                    _poner(() => _l.sueldoDeReferenciaMenores = menoresDeTexto(t)),
              ),
            ),
            SizedBox(
              width: 260,
              child: RisegTextField(
                label: 'Bono de referencia (opcional)',
                controller: _bono,
                enabled: widget.habilitado,
                inputFormatters: _importe,
                onChanged: (t) =>
                    _poner(() => _l.bonoDeReferenciaMenores = menoresDeTexto(t)),
              ),
            ),
          ],
        ),
      ],
    ],
  );

  /// Qué plaza describe la hora escrita, **para leerla mientras se captura**.
  String? get _plazaEnPantalla {
    final turno = _l.turno;
    final entrada = _l.entradaMinuto;

    if (!_l.pideHoraDeEntrada || turno == null || entrada == null) return null;

    final plaza = turno.plazaDeLaEntrada(entrada);
    if (plaza == null) return null;

    final nocturna = plaza.periodo == PeriodoDeTurno.nocturno;
    final ventana = turno.ventanaDelTurno(plaza.horaDeCambio, nocturno: nocturna);
    if (ventana == null) return null;

    return turno.pidePeriodo
        ? 'Es la plaza de ${nocturna ? 'noche' : 'día'}: $ventana.'
        : 'El turno va de $ventana.';
  }

  static int _minutos(TimeOfDay h) => h.hour * 60 + h.minute;

  static TimeOfDay? _hora(int? minuto) => minuto == null
      ? null
      : TimeOfDay(hour: minuto % 1440 ~/ 60, minute: minuto % 60);
}

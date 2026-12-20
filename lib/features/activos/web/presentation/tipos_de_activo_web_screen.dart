/// **TIPOS DE ACTIVO** (9A, p9a-9): cada empresa crea los suyos y decide qué pide cada uno.
///
/// A la izquierda, la lista (vigentes o archivados, 🚫 nunca juntos) y el texto que lleva el
/// resguardo; a la derecha, el tipo elegido. Cambiar algo pide `PermisoCompany.vehiculosModificar`. Los
/// vencimientos que se sugieren llegan en 9B: aquí sólo con cuánto avisa.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/activos_repositorio_http.dart';
import '../modelos/activo.dart';
import 'piezas_de_activo.dart';

/// El editor de un tipo nuevo.
const _nuevo = '';

class TiposDeActivoWebScreen extends StatefulWidget {
  const TiposDeActivoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.puedeModificar,
    required this.guardia,
    super.key,
  });

  final ActivosRepositorioHttp repositorio;
  final String empresaId;
  final bool puedeModificar;
  final GuardiaDeSalida? guardia;

  @override
  State<TiposDeActivoWebScreen> createState() => _TiposState();
}

class _TiposState extends State<TiposDeActivoWebScreen> {
  bool _archivados = false;
  List<TipoDeActivo>? _tipos;
  Failure? _fallo;
  int _lectura = 0;

  /// El que se ve a la derecha: un id, [_nuevo] o nada.
  String? _elegido;
  bool _sucio = false;

  AjustesDeActivos? _ajustes;

  bool get _puede => widget.puedeModificar && widget.guardia != null;

  @override
  void initState() {
    super.initState();
    _cargar();
    _leerAjustes();
  }

  @override
  void didUpdateWidget(TiposDeActivoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _tipos = null;
      _elegido = null;
      _cargar();
      _leerAjustes();
    }
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() => _fallo = null);

    final leidos = await widget.repositorio.tipos(widget.empresaId, archivados: _archivados);

    if (!mounted || lectura != _lectura) return;

    setState(
      () => leidos.when(
        ok: (t) {
          _tipos = t;
          if (_elegido != _nuevo && !t.any((x) => x.id == _elegido)) _elegido = t.firstOrNull?.id;
        },
        failure: (f) => _fallo = f,
      ),
    );
  }

  Future<void> _leerAjustes() async {
    final leidos = await widget.repositorio.ajustes(widget.empresaId);

    if (mounted) setState(() => leidos.when(ok: (a) => _ajustes = a, failure: (_) {}));
  }

  /// Antes de dejar un tipo con cambios, se pregunta.
  Future<bool> _puedeDejarlo() async => !_sucio || await seSaleDelCuadro(context, hayCambios: true);

  Future<void> _elegir(String? id) async {
    if (id == _elegido || !await _puedeDejarlo() || !mounted) return;

    setState(() {
      _elegido = id;
      _sucio = false;
    });
  }

  Future<void> _verArchivados(bool archivados) async {
    if (archivados == _archivados || !await _puedeDejarlo() || !mounted) return;

    setState(() {
      _archivados = archivados;
      _elegido = null;
      _sucio = false;
      _tipos = null;
    });
    _cargar();
  }

  Future<void> _agregarSugeridos() async {
    final r = await widget.repositorio.agregarSugeridos(widget.empresaId);

    if (!mounted) return;

    r.when(
      ok: (x) {
        RisegFeedback.showSuccess(
          context,
          x.agregados == 0 ? 'Ya tenías todos los sugeridos.' : 'Se agregaron ${cuantosDe(x.agregados, 'tipo', 'tipos')}.',
        );
        setState(() {
          _archivados = false;
          _tipos = x.tipos;
          _elegido ??= x.tipos.firstOrNull?.id;
        });
      },
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  void _quedo(TipoDeActivo t, String mensaje) {
    RisegFeedback.showSuccess(context, mensaje);
    setState(() {
      _sucio = false;
      _elegido = t.archivado == _archivados ? t.id : null;
    });
    _cargar();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_tipos, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer los tipos',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final t?, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: LayoutBuilder(
          builder: (context, caja) {
            final izquierda = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [_lista(t), if (_ajustes case final a?) _TextoDelResguardo(
                key: ValueKey('resguardo-${a.version}'),
                ajustes: a,
                puede: _puede,
                guardar: (texto) => widget.repositorio.guardarAjustes(widget.empresaId, texto, version: a.version),
                alGuardar: (nuevo) => setState(() => _ajustes = nuevo),
              )],
            );
            final derecha = _derecha(t);

            return caja.maxWidth < 980
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: [izquierda, derecha])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.md,
                    children: [Expanded(child: izquierda), Expanded(child: derecha)],
                  );
          },
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _lista(List<TipoDeActivo> tipos) {
    final colors = context.colors;

    return RisegTarjeta(
      hijo: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Row(
              children: [
                const Expanded(
                  child: ArribaYAbajo('Tipos de activo', 'Cada empresa crea los suyos'),
                ),
                if (_puede && !_archivados)
                  RisegButton(
                    key: const Key('tipos-nuevo'),
                    label: 'Nuevo tipo',
                    icon: Icons.add,
                    onPressed: () => _elegir(_nuevo),
                  ),
              ],
            ),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                Pastilla(
                  key: const Key('tipos-vigentes'),
                  texto: 'Vigentes',
                  elegida: !_archivados,
                  alPulsar: () => _verArchivados(false),
                ),
                Pastilla(
                  key: const Key('tipos-archivados'),
                  texto: 'Archivados',
                  elegida: _archivados,
                  alPulsar: () => _verArchivados(true),
                ),
              ],
            ),
            if (tipos.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: Column(
                  spacing: AppSpacing.sm,
                  children: [
                    Text(
                      _archivados ? 'Ningún tipo archivado.' : 'Todavía no hay tipos.',
                      style: AppTypography.bodyStrong,
                    ),
                    if (!_archivados && _puede)
                      RisegButton(
                        key: const Key('tipos-sugeridos'),
                        label: 'Agregar los sugeridos',
                        icon: Icons.auto_awesome_outlined,
                        onPressed: _agregarSugeridos,
                      ),
                  ],
                ),
              ),
            for (final t in tipos)
              Material(
                key: Key('tipos-${t.id}'),
                color: t.id == _elegido ? colors.accentSoftBg : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.mdRadius,
                  side: BorderSide(color: t.id == _elegido ? colors.accent : Colors.transparent, width: 2),
                ),
                child: InkWell(
                  borderRadius: AppRadius.mdRadius,
                  onTap: () => _elegir(t.id),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Row(
                      spacing: AppSpacing.sm,
                      children: [
                        IconoDeActivo(t.familia),
                        Expanded(
                          child: ArribaYAbajo(
                            t.nombre,
                            t.loQuePide.isEmpty ? 'sólo la ficha general' : t.loQuePide.join(' · ').toLowerCase(),
                          ),
                        ),
                        Text('${t.cuantos}', style: AppTypography.body.copyWith(color: colors.textMuted)),
                      ],
                    ),
                  ),
                ),
              ),
            if (!_archivados && tipos.isNotEmpty && _puede)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('tipos-sugeridos'),
                  onPressed: _agregarSugeridos,
                  icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: const Text('Agregar los sugeridos que falten'),
                ),
              ),
            Text(
              'Te sugerimos vehículo, maquinaria, herramienta, cómputo, celular, línea, mobiliario y equipo de '
              'protección. Puedes cambiarles el nombre, archivarlos o crear otros: radios, armas, uniformes, '
              'equipo médico, cámaras…',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _derecha(List<TipoDeActivo> tipos) {
    final elegido = _elegido;
    final tipo = tipos.where((t) => t.id == elegido).firstOrNull;
    final guardia = widget.guardia;

    if (elegido == null || (elegido != _nuevo && tipo == null)) {
      return const RisegTarjeta(
        hijo: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: RisegEmptyState(
            icon: Icons.category_outlined,
            title: 'Elige un tipo',
            message: 'Aquí ves y cambias lo que pide.',
          ),
        ),
      );
    }

    if (guardia == null) return const SizedBox.shrink();

    return _Editor(
      // CON LA VERSIÓN: al guardar una corrección, el editor vuelve a empezar con lo que quedó.
      key: ValueKey('$elegido·${tipo?.version}'),
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      guardia: guardia,
      tipo: tipo,
      puede: _puede,
      alCambiar: (sucio) {
        if (sucio != _sucio) setState(() => _sucio = sucio);
      },
      alQuedar: _quedo,
      alCancelar: () => setState(() {
        _sucio = false;
        _elegido = elegido == _nuevo ? tipos.firstOrNull?.id : elegido;
      }),
    );
  }
}

// ===========================================================================
// El tipo elegido
// ===========================================================================

class _Editor extends StatefulWidget {
  const _Editor({
    required this.repositorio,
    required this.empresaId,
    required this.guardia,
    required this.tipo,
    required this.puede,
    required this.alCambiar,
    required this.alQuedar,
    required this.alCancelar,
    super.key,
  });

  final ActivosRepositorioHttp repositorio;
  final String empresaId;
  final GuardiaDeSalida guardia;

  /// Nulo: uno nuevo.
  final TipoDeActivo? tipo;
  final bool puede;
  final ValueChanged<bool> alCambiar;
  final void Function(TipoDeActivo t, String mensaje) alQuedar;
  final VoidCallback alCancelar;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> with DeclaraSuTrabajoSinGuardar<_Editor> {
  TipoDeActivo? get _t => widget.tipo;

  late final _nombre = TextEditingController(text: _t?.nombre);
  late FamiliaDeActivo _familia = _t?.familia ?? FamiliaDeActivo.otro;
  late bool _km = _t?.llevaKm ?? false;
  late bool _horas = _t?.llevaHoras ?? false;
  late bool _placas = _t?.llevaPlacas ?? false;
  late bool _talla = _t?.llevaTalla ?? false;
  late bool _resguardo = _t?.pideResguardo ?? true;
  late bool _condicion = _t?.pideCondicion ?? true;
  late final _aviso = TextEditingController(text: '${_t?.diasDeAviso ?? 30}');
  late final _cadaKm = TextEditingController(text: _t?.plan.cadaKm?.toString() ?? '');
  late final _cadaHoras = TextEditingController(text: _t?.plan.cadaHoras?.toString() ?? '');
  late final _cadaMeses = TextEditingController(text: _t?.plan.cadaMeses?.toString() ?? '');

  /// Separados por coma: «Seguro, Verificación, Tarjeta de circulación».
  late final _sugeridos = TextEditingController(text: (_t?.sugeridos ?? const <String>[]).join(', '));
  late final _campos = [
    for (final c in _t?.campos ?? const <CampoPropio>[])
      (id: c.id, nombre: TextEditingController(text: c.etiqueta), clase: c.clase),
  ];

  final _delServidor = <String, String>{};
  String? _rechazo;
  bool _guardando = false;
  bool _intento = false;
  late final String _alAbrir;
  bool _yaQuedo = false;

  String get _escrito => [
    _nombre.text,
    _familia.codigo,
    _km,
    _horas,
    _placas,
    _talla,
    _resguardo,
    _condicion,
    _aviso.text,
    _cadaKm.text,
    _cadaHoras.text,
    _cadaMeses.text,
    _sugeridos.text,
    for (final c in _campos) '${c.id}:${c.nombre.text}:${c.clase.codigo}',
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar => !_yaQuedo && _escrito != _alAbrir;

  @override
  String get queSePierde => _t == null ? 'el tipo que estabas creando' : 'los cambios de ${_t!.nombre}';

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
  }

  @override
  void dispose() {
    _nombre.dispose();
    for (final c in [_aviso, _cadaKm, _cadaHoras, _cadaMeses, _sugeridos]) {
      c.dispose();
    }
    for (final c in _campos) {
      c.nombre.dispose();
    }
    super.dispose();
  }

  void _cambia(String? llave, [VoidCallback? cambio]) {
    setState(() {
      if (llave != null) _delServidor.remove(llave);
      _rechazo = null;
      cambio?.call();
    });
    widget.alCambiar(hayCambiosSinGuardar);
  }

  Map<String, String> get _faltas {
    final f = <String, String>{};
    final aviso = int.tryParse(_aviso.text.trim());

    if (_nombre.text.trim().isEmpty) f['name'] = 'Escribe el nombre del tipo.';
    if (aviso == null || aviso < 1 || aviso > 365) f['noticeDays'] = 'Avisa de 1 a 365 días antes.';
    if (_campos.any((c) => c.nombre.text.trim().isEmpty)) f['customFields'] = 'Cada dato propio lleva su nombre.';
    for (final (llave, c, usa) in [
      ('serviceEveryKm', _cadaKm, _km),
      ('serviceEveryHours', _cadaHoras, _horas),
      ('serviceEveryMonths', _cadaMeses, true),
    ]) {
      if (usa && c.text.trim().isNotEmpty && (int.tryParse(c.text.trim()) ?? 0) <= 0) f[llave] = 'Escribe más de 0.';
    }
    if ((int.tryParse(_cadaMeses.text.trim()) ?? 0) > 120) f['serviceEveryMonths'] = 'Hasta 120 meses.';
    final sugeridos = _listaDeSugeridos;
    if (sugeridos.length > 12) {
      f['suggestedDeadlines'] = 'Hasta 12.';
    } else if (sugeridos.any((s) => s.length > 60)) {
      f['suggestedDeadlines'] = 'Cada uno, hasta 60 letras.';
    } else if ({for (final s in sugeridos) s.toLowerCase()}.length != sugeridos.length) {
      f['suggestedDeadlines'] = 'Hay uno repetido.';
    }

    return f;
  }

  List<String> get _listaDeSugeridos => [
    for (final s in _sugeridos.text.split(','))
      if (s.trim().isNotEmpty) s.trim(),
  ];

  int? _numero(TextEditingController c) => int.tryParse(c.text.trim());

  String? _falta(String llave) => _delServidor[llave] ?? (_intento ? _faltas[llave] : null);

  Future<void> _guardar() async {
    setState(() => _intento = true);
    if (_faltas.isNotEmpty) return;

    setState(() => _guardando = true);

    final datos = TipoPorGuardar(
      nombre: _nombre.text,
      familia: _familia,
      llevaKm: _km,
      llevaHoras: _horas,
      llevaPlacas: _placas,
      llevaTalla: _talla,
      campos: [for (final c in _campos) CampoPropio(id: c.id, etiqueta: c.nombre.text, clase: c.clase)],
      pideResguardo: _resguardo,
      pideCondicion: _condicion,
      diasDeAviso: int.parse(_aviso.text.trim()),
      plan: PlanDeServicio(
        cadaKm: _km ? _numero(_cadaKm) : null,
        cadaHoras: _horas ? _numero(_cadaHoras) : null,
        cadaMeses: _numero(_cadaMeses),
      ),
      sugeridos: _listaDeSugeridos,
    );
    final r = switch (_t) {
      final t? => await widget.repositorio.corregirTipo(widget.empresaId, t.id, datos, version: t.version),
      null => await widget.repositorio.crearTipo(widget.empresaId, datos),
    };

    if (!mounted) return;

    r.when(
      ok: (t) {
        _yaQuedo = true;
        setState(() => _guardando = false);
        widget.alQuedar(t, _t == null ? 'Se creó «${t.nombre}».' : 'Se guardó «${t.nombre}».');
      },
      failure: _rechazar,
    );
  }

  Future<void> _archivar() async {
    final t = _t;
    if (t == null) return;

    final archivar = !t.archivado;
    if (archivar &&
        await RisegDialog.showConfirmation(
              context: context,
              title: '¿Archivar «${t.nombre}»?',
              message: 'Ya no se ofrece al dar de alta. ${cuantosDe(t.cuantos, 'El activo que tiene no cambia', 'Los ${t.cuantos} activos que tiene no cambian')}, '
                  'y se puede reactivar cuando quieras.',
              confirmLabel: 'Archivar',
              cancelLabel: 'No',
            ) !=
            true) {
      return;
    }

    setState(() => _guardando = true);

    final r = await widget.repositorio.archivarTipo(widget.empresaId, t.id, version: t.version, archivar: archivar);

    if (!mounted) return;

    r.when(
      ok: (x) {
        _yaQuedo = true;
        widget.alQuedar(x, archivar ? 'Se archivó «${x.nombre}».' : 'Se reactivó «${x.nombre}».');
      },
      failure: _rechazar,
    );
  }

  void _rechazar(Failure fallo) {
    final mensaje = MensajesHumanos.deMutacion(fallo);
    final campo = fallo is ApiHttpFailure ? fallo.extra['field'] : null;

    setState(() {
      _guardando = false;
      if (campo is String && const {'name', 'family', 'noticeDays', 'customFields', 'serviceEveryKm', 'serviceEveryHours', 'serviceEveryMonths', 'suggestedDeadlines'}.contains(campo)) {
        _delServidor[campo] = mensaje;
      } else {
        _rechazo = mensaje;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = _t;
    final puede = widget.puede && !(t?.archivado ?? false);

    return RisegTarjeta(
      hijo: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            Row(
              children: [
                Expanded(
                  child: ArribaYAbajo(
                    t?.nombre ?? 'Nuevo tipo',
                    t == null ? 'Decide qué pide además de la ficha general' : cuantosDe(t.cuantos, 'activo con este tipo', 'activos con este tipo'),
                  ),
                ),
                if (t != null && widget.puede)
                  TextButton(
                    key: const Key('tipo-archivar'),
                    onPressed: _guardando ? null : _archivar,
                    child: Text(t.archivado ? 'Reactivar tipo' : 'Archivar tipo'),
                  ),
              ],
            ),
            if (t?.archivado ?? false)
              Text(
                'Está archivado: no se ofrece al dar de alta. Reactívalo para cambiarlo.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            RisegTextField(
              key: const Key('tipo-nombre'),
              label: 'Nombre',
              controller: _nombre,
              enabled: puede,
              errorText: _falta('name'),
              helperText: 'El folio es ACT-, el mismo para todos los tipos',
              inputFormatters: [LengthLimitingTextInputFormatter(60)],
              onChanged: (_) => _cambia('name'),
            ),
            RisegSelect<String>(
              key: const Key('tipo-familia'),
              label: 'Cómo se dibuja',
              value: _familia.codigo,
              enabled: puede,
              errorText: _falta('family'),
              items: [
                for (final f in FamiliaDeActivo.values) RisegSelectItem(value: f.codigo, label: f.nombre),
              ],
              onChanged: (v) => _cambia('family', () => _familia = FamiliaDeActivo.deCodigo(v)),
            ),
            _Seccion(
              titulo: 'Datos que pide además de la ficha general',
              hijos: [
                _SiNo('Kilometraje', 'lectura de kilómetros · sólo se agrega', _km, puede, (v) => _cambia(null, () => _km = v), 'km'),
                _SiNo('Horómetro', 'lectura de horas de uso · sólo se agrega', _horas, puede, (v) => _cambia(null, () => _horas = v), 'horas'),
                _SiNo('Placas', null, _placas, puede, (v) => _cambia(null, () => _placas = v), 'placas'),
                _SiNo('Talla', null, _talla, puede, (v) => _cambia(null, () => _talla = v), 'talla'),
                for (final (i, c) in _campos.indexed)
                  Row(
                    key: Key('tipo-campo-$i'),
                    spacing: AppSpacing.sm,
                    children: [
                      Expanded(
                        child: RisegTextField(
                          label: 'Dato propio',
                          controller: c.nombre,
                          enabled: puede,
                          inputFormatters: [LengthLimitingTextInputFormatter(40)],
                          onChanged: (_) => _cambia('customFields'),
                        ),
                      ),
                      Segmentos(
                        children: [
                          for (final k in ClaseDeCampo.values)
                            Segmento(
                              texto: k.nombre,
                              marcado: k == c.clase,
                              alPulsar: puede
                                  ? () => _cambia('customFields', () => _campos[i] = (id: c.id, nombre: c.nombre, clase: k))
                                  : null,
                            ),
                        ],
                      ),
                      if (puede)
                        IconButton(
                          tooltip: 'Quitar',
                          onPressed: () => _cambia('customFields', () {
                            // Se suelta después del cuadro: el campo todavía lo está usando.
                            final quitado = _campos.removeAt(i).nombre;
                            WidgetsBinding.instance.addPostFrameCallback((_) => quitado.dispose());
                          }),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                    ],
                  ),
                if (_falta('customFields') case final f?)
                  Text(f, style: AppTypography.caption.copyWith(color: colors.error)),
                if (puede && _campos.length < 12)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('tipo-agregar-campo'),
                      onPressed: () => _cambia(
                        'customFields',
                        () => _campos.add((id: null, nombre: TextEditingController(), clase: ClaseDeCampo.texto)),
                      ),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Agregar un dato propio (texto, número o fecha)'),
                    ),
                  ),
              ],
            ),
            _Seccion(
              titulo: 'Vencimientos',
              hijos: [
                RisegTextField(
                  key: const Key('tipo-aviso'),
                  label: 'Avisar con cuántos días de anticipación',
                  controller: _aviso,
                  enabled: puede,
                  errorText: _falta('noticeDays'),
                  helperText: 'Para lo que vence (seguro, verificación, garantía…) y para el servicio.',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                  onChanged: (_) => _cambia('noticeDays'),
                ),
                RisegTextField(
                  key: const Key('tipo-sugeridos'),
                  label: 'Lo que suele vencerle (opcional)',
                  hint: 'Seguro, Verificación, Tarjeta de circulación',
                  controller: _sugeridos,
                  enabled: puede,
                  errorText: _falta('suggestedDeadlines'),
                  helperText: 'Separados por coma. Se ofrecen al agregar un vencimiento a cada activo.',
                  inputFormatters: [LengthLimitingTextInputFormatter(800)],
                  onChanged: (_) => _cambia('suggestedDeadlines'),
                ),
              ],
            ),
            _Seccion(
              titulo: 'Servicio',
              hijos: [
                Text(
                  'Cada cuánto le toca a los nuevos de este tipo, lo que llegue primero. Vacío: no lleva. Cada activo '
                  'lo puede cambiar.',
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final (llave, etiqueta, c, usa) in [
                      ('serviceEveryKm', 'Cada cuántos km', _cadaKm, _km),
                      ('serviceEveryHours', 'Cada cuántas horas', _cadaHoras, _horas),
                      ('serviceEveryMonths', 'O cada cuántos meses', _cadaMeses, true),
                    ])
                      if (usa)
                        SizedBox(
                          width: 200,
                          child: RisegTextField(
                            key: Key('tipo-$llave'),
                            label: etiqueta,
                            controller: c,
                            enabled: puede,
                            errorText: _falta(llave),
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
                            onChanged: (_) => _cambia(llave),
                          ),
                        ),
                  ],
                ),
              ],
            ),
            _Seccion(
              titulo: 'Al entregarlo a una persona',
              hijos: [
                _SiNo('Pedir resguardo firmado', 'sale el PDF al entregar', _resguardo, puede, (v) => _cambia(null, () => _resguardo = v), 'resguardo'),
                _SiNo('Pedir la condición', 'buena, regular o mala', _condicion, puede, (v) => _cambia(null, () => _condicion = v), 'condicion'),
              ],
            ),
            if (_rechazo case final r?) Text(r, style: AppTypography.body.copyWith(color: colors.error)),
            if (puede)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  TextButton(
                    key: const Key('tipo-cancelar'),
                    onPressed: _guardando
                        ? null
                        : () async {
                            if (await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar)) widget.alCancelar();
                          },
                    child: const Text('Cancelar'),
                  ),
                  RisegButton(
                    key: const Key('tipo-guardar'),
                    label: t == null ? 'Crear tipo' : 'Guardar',
                    loading: _guardando,
                    onPressed: _guardando ? null : _guardar,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.hijos});

  final String titulo;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      borderRadius: AppRadius.mdRadius,
      border: Border.all(color: context.colors.borderSubtle),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [Text(titulo, style: AppTypography.bodyStrong), ...hijos],
    ),
  );
}

class _SiNo extends StatelessWidget {
  const _SiNo(this.titulo, this.detalle, this.valor, this.puede, this.alCambiar, this.llave);

  final String titulo;
  final String? detalle;
  final bool valor;
  final bool puede;
  final ValueChanged<bool> alCambiar;
  final String llave;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: ArribaYAbajo(titulo, detalle)),
      Segmentos(
        children: [
          Segmento(key: Key('tipo-$llave-si'), texto: 'Sí', marcado: valor, alPulsar: puede ? () => alCambiar(true) : null),
          Segmento(key: Key('tipo-$llave-no'), texto: 'No', marcado: !valor, alPulsar: puede ? () => alCambiar(false) : null),
        ],
      ),
    ],
  );
}

// ===========================================================================
// El texto del resguardo
// ===========================================================================

class _TextoDelResguardo extends StatefulWidget {
  const _TextoDelResguardo({
    required this.ajustes,
    required this.puede,
    required this.guardar,
    required this.alGuardar,
    super.key,
  });

  final AjustesDeActivos ajustes;
  final bool puede;
  final Future<Result<AjustesDeActivos>> Function(String texto) guardar;
  final ValueChanged<AjustesDeActivos> alGuardar;

  @override
  State<_TextoDelResguardo> createState() => _TextoDelResguardoState();
}

class _TextoDelResguardoState extends State<_TextoDelResguardo> {
  late final _texto = TextEditingController(text: widget.ajustes.textoDelResguardo);
  bool _editando = false;
  bool _guardando = false;
  String? _rechazo;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_texto.text.trim().isEmpty) return setState(() => _rechazo = 'Escribe el texto del resguardo.');

    setState(() {
      _guardando = true;
      _rechazo = null;
    });

    final r = await widget.guardar(_texto.text);

    if (!mounted) return;

    r.when(
      ok: (a) {
        RisegFeedback.showSuccess(context, 'Se guardó el texto del resguardo.');
        widget.alGuardar(a);
      },
      failure: (f) => setState(() {
        _guardando = false;
        _rechazo = MensajesHumanos.deMutacion(f);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('tipos-texto-resguardo'),
      icono: Icons.description_outlined,
      titulo: 'Texto del resguardo',
      subtitulo: widget.ajustes.esElDeSiempre
          ? 'El que trae SEVENTRA; cámbialo por el de tu empresa'
          : 'El que escribió tu empresa. Va en cada resguardo nuevo',
      derecha: widget.puede && !_editando
          ? TextButton(
              key: const Key('tipos-texto-cambiar'),
              onPressed: () => setState(() => _editando = true),
              child: const Text('Cambiar'),
            )
          : null,
      child: _editando
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sm,
              children: [
                RisegTextField(
                  key: const Key('tipos-texto'),
                  label: 'Lo que firma quien recibe',
                  controller: _texto,
                  errorText: _rechazo,
                  minLines: 4,
                  maxLines: 10,
                  inputFormatters: [LengthLimitingTextInputFormatter(3000)],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: AppSpacing.sm,
                  children: [
                    TextButton(
                      onPressed: _guardando
                          ? null
                          : () => setState(() {
                              _editando = false;
                              _texto.text = widget.ajustes.textoDelResguardo;
                            }),
                      child: const Text('Cancelar'),
                    ),
                    RisegButton(
                      key: const Key('tipos-texto-guardar'),
                      label: 'Guardar',
                      loading: _guardando,
                      onPressed: _guardando ? null : _guardar,
                    ),
                  ],
                ),
              ],
            )
          : Text(widget.ajustes.textoDelResguardo, style: AppTypography.body.copyWith(color: colors.textMuted)),
    );
  }
}

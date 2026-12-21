/// **Los cuadros de un artículo** (10A): darlo de alta o corregirlo (p10-2), sus mínimos, una
/// entrada, un traspaso, un ajuste contra lo contado, cancelar un movimiento, archivarlo; y las
/// categorías y cuánto vale lo usado.
///
/// A la izquierda, sobre el azul, **qué es y cómo va a quedar**; a la derecha, lo que se captura.
/// 🚫 Nada se borra: lo que se cancela o se archiva pide su motivo.
library;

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
import '../../../personal/web/presentation/piezas_de_descuento.dart'
    show CajaDeRenglones, RenglonDelAzul, VidrioDelAzul, encabezadoDelAzul;
import '../modelos/inventario.dart';
import 'piezas_de_inventario.dart';

/// [bodegas]: para poner los mínimos desde el alta. Vacía: se ponen después.
Future<DetalleDeArticulo?> mostrarNuevoArticulo(
  BuildContext context, {
  required DondeInventario donde,
  List<Bodega> bodegas = const [],
}) => mostrarCuadro(context, _Articulo(donde: donde, bodegas: bodegas));

Future<DetalleDeArticulo?> mostrarCorregirArticulo(
  BuildContext context, {
  required DondeInventario donde,
  required DetalleDeArticulo articulo,
}) => mostrarCuadro(context, _Articulo(donde: donde, bodegas: articulo.bodegas, corrige: articulo));

Future<DetalleDeArticulo?> mostrarMinimos(
  BuildContext context, {
  required DondeInventario donde,
  required DetalleDeArticulo articulo,
}) => mostrarCuadro(context, _Minimos(donde: donde, articulo: articulo));

/// Lo que ya había al empezar, o lo que llegó sin compra.
Future<DetalleDeArticulo?> mostrarEntrada(
  BuildContext context, {
  required DondeInventario donde,
  required DetalleDeArticulo articulo,
}) => mostrarCuadro(context, _Movimiento(donde: donde, articulo: articulo, clase: ClaseDeMovimientoDeInventario.entrada));

Future<DetalleDeArticulo?> mostrarTraspaso(
  BuildContext context, {
  required DondeInventario donde,
  required DetalleDeArticulo articulo,
  ParaTraspasar? lleva,
}) => mostrarCuadro(
  context,
  _Movimiento(donde: donde, articulo: articulo, clase: ClaseDeMovimientoDeInventario.traspaso, lleva: lleva),
);

/// De qué bodega a cuál, qué talla y cuántas: «Pasar de bodega» desde «Por atender».
typedef ParaTraspasar = ({String desde, String hacia, String talla, int cantidad});

/// Lo que se contó contra lo que dice el sistema.
Future<DetalleDeArticulo?> mostrarAjuste(
  BuildContext context, {
  required DondeInventario donde,
  required DetalleDeArticulo articulo,
}) => mostrarCuadro(context, _Movimiento(donde: donde, articulo: articulo, clase: ClaseDeMovimientoDeInventario.ajuste));

/// Pide un motivo y hace algo con él: cancelar un movimiento, archivar o reactivar.
Future<T?> mostrarConMotivo<T extends Object>(
  BuildContext context, {
  required GuardiaDeSalida guardia,
  required String llave,
  required String titulo,
  required IconData icono,
  required String rotulo,
  required String queEs,
  required String detalle,
  required String boton,
  required String etiquetaDelMotivo,
  required List<(String, String)> loQuePasa,
  required Future<Result<T>> Function(String motivo) hacer,
  bool destruye = true,
}) => mostrarCuadro(
  context,
  _ConMotivo<T>(
    guardia: guardia,
    llave: llave,
    titulo: titulo,
    icono: icono,
    rotulo: rotulo,
    queEs: queEs,
    detalle: detalle,
    boton: boton,
    etiquetaDelMotivo: etiquetaDelMotivo,
    loQuePasa: loQuePasa,
    hacer: hacer,
    destruye: destruye,
  ),
);

/// Las categorías de la empresa: crearlas, cambiarles el nombre, archivarlas y reactivarlas.
Future<void> mostrarCategorias(
  BuildContext context, {
  required DondeInventario donde,
  required PermisosDeInventario puede,
}) => mostrarCuadro<void>(context, _Categorias(donde: donde, puede: puede));

Future<AjustesDeInventario?> mostrarValorDeLoUsado(BuildContext context, {required DondeInventario donde}) =>
    mostrarCuadro(context, _ValorDeLoUsado(donde: donde));

/// Los mismos topes que el motor.
List<TextInputFormatter> _hasta(int n) => [LengthLimitingTextInputFormatter(n)];

final _soloDigitos = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)];

// ===========================================================================
// Lo común: el rechazo en su campo
// ===========================================================================

mixin _CuadroDeInventario<W extends StatefulWidget> on State<W>, DeclaraSuTrabajoSinGuardar<W>, CuadroQueGuarda<W> {
  /// Lo que el motor rechazó, **en su campo**: la llave es el `field` que devuelve.
  final delServidor = <String, String>{};

  /// Los campos que este cuadro pinta; un rechazo de otro se dice junto a los botones.
  Set<String> get camposConLugar;

  /// Lo que falta según la pantalla, por campo.
  Map<String, String> get faltas;

  @override
  bool get listo => faltas.isEmpty;

  /// 🔑 **Un rechazo nunca cierra el cuadro.** Si dice en qué campo, se pinta ahí.
  void rechazar(Failure fallo) {
    final mensaje = MensajesHumanos.deMutacion(fallo);
    final campo = fallo is ApiHttpFailure ? fallo.extra['field'] : null;

    setState(() {
      guardando = false;

      if (campo is String && camposConLugar.contains(campo)) {
        rechazo = null;
        delServidor[campo] = mensaje;
      } else {
        rechazo = mensaje;
      }
    });
  }

  void cambia(Iterable<String> llaves, [VoidCallback? cambio]) => setState(() {
    for (final l in llaves) {
      delServidor.remove(l);
    }
    cambio?.call();
  });

  /// Lo del motor primero; lo de aquí, si ya se intentó guardar.
  String? falta(String llave) => delServidor[llave] ?? (conFaltas ? faltas[llave] : null);

  Widget error(String? texto) => texto == null
      ? const SizedBox.shrink()
      : Text(texto, style: AppTypography.caption.copyWith(color: context.colors.error));

  Widget etiqueta(String texto) => Text(texto, style: AppTypography.label.copyWith(color: context.colors.textMuted));

  Widget ayuda(String texto, {IconData? icono}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.xs,
    children: [
      if (icono case final i?) Icon(i, size: 16, color: context.colors.textMuted),
      Expanded(child: Text(texto, style: AppTypography.caption.copyWith(color: context.colors.textMuted))),
    ],
  );

  /// Un renglón con su pregunta a la izquierda y sus opciones a la derecha.
  Widget pregunta(String titulo, String debajo, Widget opciones) => Row(
    spacing: AppSpacing.md,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: AppTypography.bodyStrong),
            Text(debajo, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
          ],
        ),
      ),
      opciones,
    ],
  );

  Widget siONo(String llave, bool valor, ValueChanged<bool> alCambiar, {String si = 'Sí', String no = 'No'}) => Segmentos(
    children: [
      Segmento(key: Key('$llave-si'), texto: si, marcado: valor, alPulsar: () => alCambiar(true)),
      Segmento(key: Key('$llave-no'), texto: no, marcado: !valor, alPulsar: () => alCambiar(false)),
    ],
  );

  Widget caja(String titulo, List<Widget> hijos) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: context.colors.surface,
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

/// Un campo chico para un número entero: los mínimos y las cantidades.
class _CampoDeCantidad extends StatelessWidget {
  const _CampoDeCantidad({
    required this.etiqueta,
    required this.campo,
    required this.alCambiar,
    this.ayuda,
    this.ancho = 110,
    super.key,
  });

  final String etiqueta;
  final TextEditingController campo;
  final VoidCallback alCambiar;
  final String? ayuda;
  final double ancho;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: ancho,
    child: RisegTextField(
      label: etiqueta,
      controller: campo,
      helperText: ayuda,
      keyboardType: TextInputType.number,
      inputFormatters: _soloDigitos,
      onChanged: (_) => alCambiar(),
    ),
  );
}

// ===========================================================================
// Los mínimos: por bodega, todas las tallas juntas o talla por talla
// ===========================================================================

/// Los campos de los mínimos, con lo que ya había. La llave es `bodega|talla`.
class _CamposDeMinimos {
  _CamposDeMinimos(List<MinimoDeArticulo> antes) {
    for (final m in antes) {
      _antes['${m.bodegaId}|${m.talla}'] = m.minimo;
      campo(m.bodegaId, m.talla).text = '${m.minimo}';
    }
  }

  final _campos = <String, TextEditingController>{};
  final _antes = <String, int>{};

  TextEditingController campo(String bodegaId, String talla) =>
      _campos.putIfAbsent('$bodegaId|$talla', TextEditingController.new);

  String get escrito => [for (final e in _campos.entries) '${e.key}=${e.value.text}'].join('|');

  /// Los que cambiaron, con las tallas que hoy tiene el artículo. Vacío o cero: sin mínimo.
  List<MinimoPorGuardar> cambiados(List<String> tallas) => [
    for (final e in _campos.entries)
      if (e.key.split('|') case [final bodega, final talla] when talla.isEmpty || tallas.contains(talla))
        if ((int.tryParse(e.value.text.trim()) ?? 0) case final n when n != (_antes[e.key] ?? 0))
          (bodegaId: bodega, talla: talla, minimo: n),
  ];

  void dispose() {
    for (final c in _campos.values) {
      c.dispose();
    }
  }
}

/// Una bodega por renglón: «Todas juntas» y, si va por talla, una casilla por talla.
List<Widget> _renglonesDeMinimos(
  BuildContext context,
  _CamposDeMinimos campos,
  List<Bodega> bodegas,
  List<String> tallas,
  String unidad,
  VoidCallback alCambiar,
) => [
  for (final b in bodegas)
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Text(b.nombre, style: AppTypography.bodyStrong),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _CampoDeCantidad(
              key: Key('minimo-${b.id}-todas'),
              etiqueta: tallas.isEmpty ? 'Mínimo' : 'Todas juntas',
              campo: campos.campo(b.id, ''),
              ancho: tallas.isEmpty ? 140 : 120,
              alCambiar: alCambiar,
            ),
            for (final t in tallas)
              _CampoDeCantidad(
                key: Key('minimo-${b.id}-$t'),
                etiqueta: 'Talla $t',
                campo: campos.campo(b.id, t),
                ancho: 96,
                alCambiar: alCambiar,
              ),
          ],
        ),
      ],
    ),
  if (bodegas.isEmpty)
    Text(
      'No hay bodegas: las bodegas son las sucursales activas de Organización.',
      style: AppTypography.caption.copyWith(color: context.colors.textMuted),
    ),
  Text(
    tallas.isEmpty
        ? 'En $unidad. Vacío o cero: no avisa. Nuevas y usadas cuentan juntas.'
        : '«Todas juntas» cuenta todas las tallas de esa bodega; la de una talla, sólo esa. Vacío o cero: no '
              'avisa. Nuevas y usadas cuentan juntas.',
    style: AppTypography.caption.copyWith(color: context.colors.textMuted),
  ),
];

/// «3 de cada talla · la 27, 5», «10 en total», «sin mínimo: no avisa».
String _minimosEnPalabras(_CamposDeMinimos c, String bodegaId, List<String> tallas) {
  int n(String t) => int.tryParse(c.campo(bodegaId, t).text.trim()) ?? 0;
  final juntas = n('');
  final porTalla = [for (final t in tallas) if (n(t) > 0) '$t: ${n(t)}'];

  return [if (juntas > 0) '$juntas en total', ...porTalla].join(' · ').ifEmpty('sin mínimo: no avisa');
}

extension on String {
  String ifEmpty(String otro) => isEmpty ? otro : this;
}

// ===========================================================================
// Dar de alta y corregir (p10-2)
// ===========================================================================

const _nueva = '__nueva__';

class _Articulo extends StatefulWidget {
  const _Articulo({required this.donde, required this.bodegas, this.corrige});

  final DondeInventario donde;
  final List<Bodega> bodegas;
  final DetalleDeArticulo? corrige;

  @override
  State<_Articulo> createState() => _ArticuloState();
}

class _ArticuloState extends State<_Articulo>
    with DeclaraSuTrabajoSinGuardar<_Articulo>, CuadroQueGuarda<_Articulo>, _CuadroDeInventario<_Articulo> {
  DetalleDeArticulo? get _antes => widget.corrige;
  bool get _corrige => _antes != null;

  List<CategoriaDeInventario>? _categorias;
  Failure? _falloDeCategorias;

  late String? _categoriaId = _antes?.categoria.id;
  final _nuevaCategoria = TextEditingController();
  late final _nombre = TextEditingController(text: _antes?.nombre);
  late final _unidad = TextEditingController(text: _antes?.unidad ?? 'pieza');
  late final _costo = TextEditingController(
    text: switch (_antes?.costoDeReferenciaMenores) {
      final c? => textoDeMenores(c),
      null => '',
    },
  );
  late bool _porTalla = _antes?.porTalla ?? false;
  late final List<String> _tallas = [...?_antes?.tallas];
  final _tallaNueva = TextEditingController();
  late bool _regresa = _antes?.regresa ?? false;
  late bool _seReusa = _antes?.seReusa ?? false;
  late bool _enResguardo = _antes?.vaEnResguardo ?? true;
  late bool _seCobra = _antes?.descuentos != null;
  late final _descuentos = TextEditingController(text: '${_antes?.descuentos ?? 1}');
  late final _notas = TextEditingController(text: _antes?.notas);
  final _motivo = TextEditingController();
  late final _minimos = _CamposDeMinimos(const []);

  late final String _alAbrir;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'articulo';

  @override
  Set<String> get camposConLugar => const {
    'name',
    'categoryId',
    'unit',
    'sizes',
    'referenceCostMinor',
    'reusable',
    'chargeInstallments',
    'notes',
    'reason',
  };

  String get _escrito => [
    _categoriaId,
    _nuevaCategoria.text,
    for (final c in [_nombre, _unidad, _costo, _descuentos, _notas]) c.text,
    _porTalla,
    _tallas.join(','),
    _regresa,
    _seReusa,
    _enResguardo,
    _seCobra,
    _minimos.escrito,
  ].join('|');

  @override
  String get queSePierde => _corrige ? 'la corrección de ${_antes!.nombre}' : 'el artículo que estabas dando de alta';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_escrito != _alAbrir || _motivo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    _leerCategorias();
  }

  Future<void> _leerCategorias() async {
    setState(() => _falloDeCategorias = null);

    final leidas = await widget.donde.repositorio.categorias(widget.donde.empresaId);

    if (!mounted) return;

    setState(
      () => leidas.when(
        ok: (c) {
          _categorias = c;
          // Sin categorías, la primera se crea aquí mismo.
          if (c.isEmpty && !_corrige) _categoriaId = _nueva;
        },
        failure: (f) => _falloDeCategorias = f,
      ),
    );
  }

  @override
  void dispose() {
    for (final c in [_nuevaCategoria, _nombre, _unidad, _costo, _tallaNueva, _descuentos, _notas, _motivo]) {
      c.dispose();
    }
    _minimos.dispose();
    super.dispose();
  }

  List<String> get _tallasQueVan => _porTalla ? _tallas : const [];

  void _agregarTalla() {
    final partes = [
      for (final t in _tallaNueva.text.split(RegExp(r'[,;]')))
        if (t.trim() case final x when x.isNotEmpty) x,
    ];
    if (partes.isEmpty) return;

    cambia(['sizes'], () {
      for (final t in partes) {
        if (!_tallas.any((x) => x.toLowerCase() == t.toLowerCase())) _tallas.add(t);
      }
      _tallaNueva.clear();
    });
  }

  /// La talla con existencia no se quita: lo dice el servidor; aquí, se avisa antes.
  bool _tieneExistencia(String talla) => _antes?.existencias.any((e) => e.talla == talla && e.total != 0) ?? false;

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};

    if (_nombre.text.trim().isEmpty) f['name'] = 'Escribe el nombre del artículo.';
    if (_categoriaId == null) f['categoryId'] = 'Elige la categoría.';
    if (_categoriaId == _nueva && _nuevaCategoria.text.trim().isEmpty) f['categoryId'] = 'Escribe el nombre de la categoría.';
    if (_unidad.text.trim().isEmpty) f['unit'] = 'Escribe cómo se cuenta: pieza, par, caja…';
    if (_costo.text.trim().isNotEmpty && menoresDeTexto(_costo.text) == null) f['referenceCostMinor'] = 'Escribe el costo.';
    if (_porTalla && _tallas.isEmpty) f['sizes'] = 'Agrega las tallas, o di que no se maneja por talla.';
    if (_seCobra && !switch (int.tryParse(_descuentos.text.trim())) { final n? when n >= 1 && n <= 24 => true, _ => false }) {
      f['chargeInstallments'] = 'De 1 a 24 descuentos.';
    }
    if (_corrige && _motivo.text.trim().isEmpty) f['reason'] = 'Escribe por qué lo corriges.';

    return f;
  }

  ArticuloPorGuardar _ficha(String categoriaId) => ArticuloPorGuardar(
    nombre: _nombre.text,
    categoriaId: categoriaId,
    unidad: _unidad.text,
    tallas: _tallasQueVan,
    costoDeReferenciaMenores: menoresDeTexto(_costo.text),
    regresa: _regresa,
    seReusa: _regresa && _seReusa,
    vaEnResguardo: _enResguardo,
    descuentos: _seCobra ? int.tryParse(_descuentos.text.trim()) : null,
    notas: _notas.text,
  );

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);

    // La categoría nueva se crea primero; si el artículo no queda, ya existe y no se repite.
    if (_categoriaId == _nueva) {
      final creada = await repositorio.crearCategoria(empresaId, _nuevaCategoria.text);
      if (!mounted) return;

      final (nueva, fallo) = creada.when<(CategoriaDeInventario?, Failure?)>(ok: (c) => (c, null), failure: (f) => (null, f));
      if (nueva == null) {
        return setState(() {
          guardando = false;
          delServidor['categoryId'] = MensajesHumanos.deMutacion(fallo!);
        });
      }

      setState(() {
        _categorias = [...?_categorias, nueva];
        _categoriaId = nueva.id;
        _nuevaCategoria.clear();
      });
    }

    final ficha = _ficha(_categoriaId!);
    final hecho = switch (_antes) {
      final a? => await repositorio.corregirArticulo(empresaId, a.id, ficha, version: a.version, motivo: _motivo.text),
      null => await repositorio.crearArticulo(empresaId, ficha, minimos: _minimos.cambiados(_tallasQueVan)),
    };

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final categorias = _categorias;

    return cuadroDeDosLados(
      alAzul: _azul(),
      titulo: _corrige ? 'Corregir ${_antes!.nombre}' : 'El artículo',
      boton: _corrige ? 'Guardar corrección' : 'Guardar',
      sePuede: categorias != null,
      cuerpo: [
        if (_falloDeCategorias case final f?)
          Row(
            children: [
              Expanded(
                child: Text(
                  'No se pudieron leer las categorías. ${MensajesHumanos.deEmpresa(f)}',
                  style: AppTypography.caption.copyWith(color: context.colors.error),
                ),
              ),
              TextButton(onPressed: _leerCategorias, child: const Text('Intentar de nuevo')),
            ],
          ),
        EnFila([
          RisegTextField(
            key: const Key('articulo-nombre'),
            label: 'Nombre *',
            hint: 'Ej. Botas dieléctricas',
            controller: _nombre,
            errorText: falta('name'),
            inputFormatters: _hasta(120),
            onChanged: (_) => cambia(['name']),
          ),
          RisegSelect<String>(
            key: const Key('articulo-categoria'),
            label: 'Categoría *',
            value: _categoriaId,
            hint: categorias == null ? 'Leyendo…' : 'Elige la categoría',
            errorText: _categoriaId == _nueva ? null : falta('categoryId'),
            enabled: categorias != null,
            items: [
              for (final c in categorias ?? const <CategoriaDeInventario>[]) RisegSelectItem(value: c.id, label: c.nombre),
              if (_antes?.categoria case final a? when !(categorias ?? const []).any((c) => c.id == a.id))
                RisegSelectItem(value: a.id, label: a.nombre),
              const RisegSelectItem(value: _nueva, label: '+ Nueva categoría', icono: Icons.add),
            ],
            onChanged: (v) => cambia(['categoryId'], () => _categoriaId = v),
          ),
        ]),
        if (_categoriaId == _nueva)
          RisegTextField(
            key: const Key('articulo-nueva-categoria'),
            label: 'Nombre de la categoría nueva *',
            hint: 'Ej. Uniformes · Limpieza · Papelería',
            controller: _nuevaCategoria,
            errorText: falta('categoryId'),
            inputFormatters: _hasta(60),
            onChanged: (_) => cambia(['categoryId']),
          ),
        EnFila([
          RisegTextField(
            key: const Key('articulo-unidad'),
            label: 'Se cuenta por *',
            hint: 'pieza, par, caja de 100…',
            controller: _unidad,
            errorText: falta('unit'),
            inputFormatters: _hasta(40),
            onChanged: (_) => cambia(['unit']),
          ),
          CampoDeImporte(
            key: const Key('articulo-costo'),
            etiqueta: 'Costo de referencia (opcional)',
            campo: _costo,
            falta: falta('referenceCostMinor'),
            alCambiar: () => cambia(['referenceCostMinor']),
          ),
        ]),
        caja('Tallas', [
          pregunta(
            'Se maneja por talla',
            'cada talla lleva su propia existencia',
            siONo('articulo-por-talla', _porTalla, (v) => cambia(['sizes'], () => _porTalla = v)),
          ),
          if (_porTalla) ...[
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final t in _tallas)
                  InputChip(
                    key: Key('articulo-talla-$t'),
                    label: Text(t),
                    onDeleted: _tieneExistencia(t) ? null : () => cambia(['sizes'], () => _tallas.remove(t)),
                    tooltip: _tieneExistencia(t) ? 'Tiene existencia: no se quita' : null,
                  ),
              ],
            ),
            Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(
                  child: RisegTextField(
                    key: const Key('articulo-talla-nueva'),
                    label: 'Agregar talla',
                    hint: 'Ej. 27 · o varias: CH, M, G, XG',
                    controller: _tallaNueva,
                    inputFormatters: _hasta(200),
                    onSubmitted: (_) => _agregarTalla(),
                  ),
                ),
                RisegButton(
                  key: const Key('articulo-agregar-talla'),
                  label: 'Agregar',
                  variant: RisegButtonVariant.secondary,
                  onPressed: _agregarTalla,
                ),
              ],
            ),
          ],
          error(falta('sizes')),
        ]),
        if (!_corrige && widget.bodegas.isNotEmpty)
          caja('Mínimo en cada bodega (opcional)', [
            ..._renglonesDeMinimos(context, _minimos, widget.bodegas, _tallasQueVan, _unidad.text.trim(), () => setState(() {})),
          ]),
        caja('Al entregarlo', [
          pregunta(
            '¿Lo regresa?',
            'al irse o cuando se cambia',
            siONo('articulo-regresa', _regresa, (v) => cambia(['reusable'], () => _regresa = v), si: 'Lo regresa', no: 'Se queda con él'),
          ),
          if (_regresa)
            pregunta(
              '¿Se vuelve a entregar usado?',
              'lo que regresa bien queda aparte, como usado',
              siONo('articulo-se-reusa', _seReusa, (v) => cambia(['reusable'], () => _seReusa = v)),
            ),
          error(falta('reusable')),
          pregunta(
            'Va en el resguardo',
            'el que se firma al entregar',
            siONo('articulo-resguardo', _enResguardo, (v) => cambia([], () => _enResguardo = v)),
          ),
          pregunta(
            '¿Se le cobra?',
            'con descuentos en su nómina · se puede cambiar en cada entrega',
            siONo('articulo-se-cobra', _seCobra, (v) => cambia(['chargeInstallments'], () => _seCobra = v)),
          ),
          if (_seCobra)
            _CampoDeCantidad(
              key: const Key('articulo-descuentos'),
              etiqueta: 'En cuántos descuentos',
              campo: _descuentos,
              ancho: 200,
              ayuda: falta('chargeInstallments') ?? 'a costo promedio',
              alCambiar: () => cambia(['chargeInstallments']),
            ),
        ]),
        RisegTextField(
          key: const Key('articulo-notas'),
          label: 'Notas (opcional)',
          controller: _notas,
          errorText: falta('notes'),
          maxLines: 2,
          inputFormatters: _hasta(500),
          onChanged: (_) => cambia(['notes']),
        ),
        if (_corrige)
          RisegTextField(
            key: const Key('articulo-motivo'),
            label: 'Por qué lo corriges',
            controller: _motivo,
            errorText: falta('reason'),
            helperText: falta('reason') == null ? 'Queda en el historial con lo de antes y lo de después.' : null,
            maxLines: 2,
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => cambia(['reason']),
          ),
      ],
    );
  }

  List<Widget> _azul() {
    final nombre = _nombre.text.trim();
    final categoria = _categoriaId == _nueva
        ? _nuevaCategoria.text.trim()
        : _categorias?.where((c) => c.id == _categoriaId).firstOrNull?.nombre ?? _antes?.categoria.nombre ?? '';
    final unidad = _unidad.text.trim();

    return [
      IconoDeCategoria(categoria, lado: 44, sobreAzul: true),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(_corrige ? 'Corregir artículo' : 'Nuevo artículo'),
      Text(nombre.isEmpty ? 'Escribe qué es' : nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
      TextoClaro([if (categoria.isNotEmpty) categoria, if (unidad.isNotEmpty) 'se cuenta por $unidad'].join(' · ')),
      const SizedBox(height: AppSpacing.lg),
      if (_antes case final a?) ...[
        RenglonDelAzul('Hay hoy', cantidadCon(a.hay, a.unidad), debajo: '${a.nuevas} nuevas · ${a.usadas} usadas'),
        const RenglonDelAzul('Lo que hay', 'no cambia aquí', debajo: 'para eso son la entrada, el traspaso y el ajuste'),
      ] else ...[
        RenglonDelAzul('Empieza con', cantidadCon(0, unidad.isEmpty ? 'piezas' : unidad)),
        const RenglonDelAzul('Entra al inventario', 'al registrar una compra'),
        const RenglonDelAzul('O con', 'una entrada de lo que ya tienes'),
        for (final b in widget.bodegas.take(4))
          RenglonDelAzul('Mínimo · ${b.nombre}', _minimosEnPalabras(_minimos, b.id, _tallasQueVan)),
      ],
      const SizedBox(height: AppSpacing.lg),
      const VidrioDelAzul(
        titulo: '¿Cada pieza tiene número de serie?',
        valor: 'Va en Activos',
        nota: 'ahí se sigue una por una, con su resguardo y su historial',
      ),
    ];
  }
}

// ===========================================================================
// Los mínimos de un artículo
// ===========================================================================

class _Minimos extends StatefulWidget {
  const _Minimos({required this.donde, required this.articulo});

  final DondeInventario donde;
  final DetalleDeArticulo articulo;

  @override
  State<_Minimos> createState() => _MinimosState();
}

class _MinimosState extends State<_Minimos>
    with DeclaraSuTrabajoSinGuardar<_Minimos>, CuadroQueGuarda<_Minimos>, _CuadroDeInventario<_Minimos> {
  DetalleDeArticulo get _a => widget.articulo;
  late final _campos = _CamposDeMinimos(_a.minimos);
  late final String _alAbrir;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'minimos';

  @override
  Set<String> get camposConLugar => const {};

  @override
  String get queSePierde => 'los mínimos de ${_a.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _campos.escrito != _alAbrir;

  @override
  Map<String, String> get faltas => {
    if (_campos.cambiados(_a.tallas).isEmpty) 'minimums': 'No cambiaste ningún mínimo.',
  };

  @override
  void initState() {
    super.initState();
    _alAbrir = _campos.escrito;
  }

  @override
  void dispose() {
    _campos.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.guardarMinimos(
      widget.donde.empresaId,
      _a.id,
      _campos.cambiados(_a.tallas),
      version: _a.version,
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    titulo: '¿Cuándo debe avisar?',
    boton: 'Guardar mínimos',
    alAzul: [
      ...encabezadoDelAzul(Icons.notifications_active_outlined, 'Mínimos', _a.nombre, '${_a.categoria.nombre} · ${_a.unidad}'),
      for (final b in _a.bodegas) RenglonDelAzul(b.nombre, _minimosEnPalabras(_campos, b.id, _a.tallas)),
      const SizedBox(height: AppSpacing.lg),
      const VidrioDelAzul(titulo: 'Si baja de ahí', valor: 'Avisa', nota: 'en la lista de artículos y al registrar una compra'),
    ],
    cuerpo: [
      ..._renglonesDeMinimos(context, _campos, _a.bodegas, _a.tallas, _a.unidad, () => cambia(['minimums'])),
      error(falta('minimums')),
    ],
  );
}

// ===========================================================================
// Entrada, traspaso y ajuste
// ===========================================================================

class _Movimiento extends StatefulWidget {
  const _Movimiento({required this.donde, required this.articulo, required this.clase, this.lleva});

  final DondeInventario donde;
  final DetalleDeArticulo articulo;
  final ClaseDeMovimientoDeInventario clase;
  final ParaTraspasar? lleva;

  @override
  State<_Movimiento> createState() => _MovimientoState();
}

class _MovimientoState extends State<_Movimiento>
    with DeclaraSuTrabajoSinGuardar<_Movimiento>, CuadroQueGuarda<_Movimiento>, _CuadroDeInventario<_Movimiento> {
  final _hoy = DiaDeNegocio.hoy();

  DetalleDeArticulo get _a => widget.articulo;
  bool get _entrada => widget.clase == ClaseDeMovimientoDeInventario.entrada;
  bool get _traspaso => widget.clase == ClaseDeMovimientoDeInventario.traspaso;
  bool get _ajuste => widget.clase == ClaseDeMovimientoDeInventario.ajuste;

  late String? _bodegaId = widget.lleva?.desde ?? (_a.bodegas.length == 1 ? _a.bodegas.single.id : _laQueTieneMas);
  late String? _aBodegaId = widget.lleva?.hacia;
  late DiaDeNegocio? _dia = _hoy;
  EstadoDePieza _estado = EstadoDePieza.nuevo;
  late final _costo = TextEditingController(
    text: switch (_a.costoPromedioMenores ?? _a.costoDeReferenciaMenores) {
      final c? => textoDeMenores(c),
      null => '',
    },
  );
  final _nota = TextEditingController();
  final _cantidades = <String, TextEditingController>{};

  late final String _alAbrir;

  /// Para sacar algo, la bodega con más existencia; para meter, ninguna.
  String? get _laQueTieneMas {
    if (_entrada || _a.existencias.isEmpty) return null;

    final porBodega = <String, int>{};
    for (final e in _a.existencias) {
      porBodega[e.bodegaId] = (porBodega[e.bodegaId] ?? 0) + e.total;
    }

    return (porBodega.entries.toList()..sort((x, y) => y.value.compareTo(x.value))).first.key;
  }

  TextEditingController _campo(String talla) => _cantidades.putIfAbsent(talla, TextEditingController.new);

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => switch (widget.clase) {
    ClaseDeMovimientoDeInventario.traspaso => 'traspaso',
    ClaseDeMovimientoDeInventario.ajuste => 'ajuste',
    _ => 'entrada',
  };

  @override
  Set<String> get camposConLugar => const {
    'branchId',
    'fromBranchId',
    'toBranchId',
    'on',
    'condition',
    'unitCostMinor',
    'note',
    'reason',
    'quantities',
  };

  String get _escrito => [
    _bodegaId,
    _aBodegaId,
    _dia?.enTexto,
    _estado.codigo,
    _costo.text,
    _nota.text,
    for (final e in _cantidades.entries) '${e.key}=${e.value.text}',
  ].join('|');

  @override
  String get queSePierde => switch (widget.clase) {
    ClaseDeMovimientoDeInventario.traspaso => 'el traspaso',
    ClaseDeMovimientoDeInventario.ajuste => 'el ajuste',
    _ => 'la entrada',
  };

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    if (widget.lleva case final l?) _campo(l.talla).text = '${l.cantidad}';
    _alAbrir = _escrito;
  }

  @override
  void dispose() {
    _costo.dispose();
    _nota.dispose();
    for (final c in _cantidades.values) {
      c.dispose();
    }
    super.dispose();
  }

  int _hay(String talla, [String? bodega]) => switch (bodega ?? _bodegaId) {
    final b? => _a.hayDe(b, talla, _estado),
    null => 0,
  };

  /// En un ajuste se escribe lo que se contó; lo que se manda es la diferencia.
  int? _escritoEn(String talla) => int.tryParse(_campo(talla).text.trim());

  List<CantidadPorTalla> get _loQueVa => [
    for (final t in _a.tallasOUna)
      if (_escritoEn(t) case final n?)
        if (_ajuste ? n - _hay(t) : n case final x when x != 0) (talla: t, cantidad: x),
  ];

  int get _piezas => _loQueVa.fold(0, (s, c) => s + c.cantidad);

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};

    if (_bodegaId == null) f[_traspaso ? 'fromBranchId' : 'branchId'] = 'Elige la bodega.';
    if (_traspaso) {
      if (_aBodegaId == null) f['toBranchId'] = 'Elige a qué bodega va.';
      if (_aBodegaId != null && _aBodegaId == _bodegaId) f['toBranchId'] = 'Elige otra bodega.';
    }
    switch (_dia) {
      case null:
        f['on'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['on'] = 'Esa fecha todavía no llega.';
    }
    if (_entrada && _estado == EstadoDePieza.nuevo && menoresDeTexto(_costo.text) == null) {
      f['unitCostMinor'] = 'Escribe cuánto costó cada uno.';
    }
    if (_ajuste && _nota.text.trim().isEmpty) f['reason'] = 'Escribe el motivo del ajuste.';

    if (_loQueVa.isEmpty) {
      f['quantities'] = _ajuste ? 'Lo contado es igual a lo que hay: no hay qué ajustar.' : 'Escribe al menos una cantidad.';
    } else if (!_entrada) {
      for (final c in _loQueVa) {
        final hay = _hay(c.talla);
        final sale = _traspaso ? c.cantidad : -c.cantidad;
        if (sale > hay) {
          f['quantities'] = '${c.talla.isEmpty ? 'Hay' : 'De la talla ${c.talla} hay'} ${cantidadCon(hay, _a.unidad)} '
              '${_estado.plural}: no alcanza.';
          break;
        }
      }
    }

    return f;
  }

  @override
  Future<void> mandar() async {
    final (r, e, a) = (widget.donde.repositorio, widget.donde.empresaId, _a);
    final hecho = switch (widget.clase) {
      ClaseDeMovimientoDeInventario.traspaso => await r.traspaso(
        e,
        a.id,
        version: a.version,
        deBodegaId: _bodegaId!,
        aBodegaId: _aBodegaId!,
        dia: _dia!,
        estado: _estado,
        nota: _nota.text,
        cantidades: _loQueVa,
      ),
      ClaseDeMovimientoDeInventario.ajuste => await r.ajuste(
        e,
        a.id,
        version: a.version,
        bodegaId: _bodegaId!,
        dia: _dia!,
        estado: _estado,
        motivo: _nota.text,
        cantidades: _loQueVa,
      ),
      _ => await r.entrada(
        e,
        a.id,
        version: a.version,
        bodegaId: _bodegaId!,
        dia: _dia!,
        estado: _estado,
        // LO USADO NO MUEVE EL COSTO PROMEDIO (es el de lo nuevo): entra con lo que vale lo usado.
        costoMenores: _estado == EstadoDePieza.usado ? (a.usadaValeMenores ?? 0) : menoresDeTexto(_costo.text),
        nota: _nota.text,
        cantidades: _loQueVa,
      ),
    };

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  String _bodega(String? id) => _a.bodegas.where((b) => b.id == id).firstOrNull?.nombre ?? '—';

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    titulo: switch (widget.clase) {
      ClaseDeMovimientoDeInventario.traspaso => '¿Qué pasa a otra bodega?',
      ClaseDeMovimientoDeInventario.ajuste => '¿Cuánto contaste?',
      _ => '¿Qué entra?',
    },
    boton: switch (widget.clase) {
      ClaseDeMovimientoDeInventario.traspaso => 'Pasar a la otra bodega',
      ClaseDeMovimientoDeInventario.ajuste => 'Ajustar',
      _ => 'Registrar entrada',
    },
    alAzul: _azul(),
    cuerpo: [
      if (_a.bodegas.isEmpty)
        ayuda('No hay bodegas: las bodegas son las sucursales activas de Organización.', icono: Icons.info_outline),
      EnFila([
        RisegSelect<String>(
          key: Key('$llave-bodega'),
          label: _traspaso ? 'Sale de *' : 'Bodega *',
          value: _bodegaId,
          hint: 'Elige la bodega',
          errorText: falta(_traspaso ? 'fromBranchId' : 'branchId'),
          items: [for (final b in _a.bodegas) RisegSelectItem(value: b.id, label: b.nombre)],
          onChanged: (v) => cambia(['branchId', 'fromBranchId', 'quantities'], () => _bodegaId = v),
        ),
        if (_traspaso)
          RisegSelect<String>(
            key: const Key('traspaso-a'),
            label: 'Va a *',
            value: _aBodegaId,
            hint: 'Elige a dónde',
            errorText: falta('toBranchId'),
            items: [
              for (final b in _a.bodegas)
                if (b.id != _bodegaId) RisegSelectItem(value: b.id, label: b.nombre),
            ],
            onChanged: (v) => cambia(['toBranchId'], () => _aBodegaId = v),
          )
        else
          CampoDeFecha(
            key: Key('$llave-dia'),
            etiqueta: _ajuste ? 'Se contó el' : 'Entró el',
            dia: _dia,
            falta: falta('on'),
            alElegir: (d) => cambia(['on'], () => _dia = d),
          ),
      ]),
      if (_traspaso)
        CampoDeFecha(
          key: const Key('traspaso-dia'),
          etiqueta: 'Pasó el',
          dia: _dia,
          falta: falta('on'),
          alElegir: (d) => cambia(['on'], () => _dia = d),
        ),
      etiqueta('¿Nuevo o usado?'),
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            for (final e in EstadoDePieza.values)
              Segmento(
                key: Key('$llave-estado-${e.codigo}'),
                texto: e.nombre,
                marcado: e == _estado,
                alPulsar: () => cambia(['condition', 'quantities'], () => _estado = e),
              ),
          ],
        ),
      ),
      if (_estado == EstadoDePieza.usado)
        ayuda(
          _entrada
              ? 'Lo usado nunca vuelve a contar como nuevo: queda aparte y vale el ${_a.usadoPct} % del costo promedio.'
              : 'Sólo se mueve lo usado; lo nuevo sigue como está.',
          icono: Icons.info_outline,
        ),
      error(falta('condition')),
      if (_entrada && _estado == EstadoDePieza.nuevo)
        CampoDeImporte(
          key: const Key('entrada-costo'),
          etiqueta: 'Costo de cada uno *',
          campo: _costo,
          falta: falta('unitCostMinor'),
          alCambiar: () => cambia(['unitCostMinor']),
        ),
      caja(_ajuste ? 'Lo que contaste' : 'Cuántos', [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final t in _a.tallasOUna)
              _CampoDeCantidad(
                key: Key('$llave-cantidad-${t.isEmpty ? 'unica' : t}'),
                etiqueta: t.isEmpty ? (_ajuste ? 'Contaste' : 'Cantidad') : 'Talla $t',
                campo: _campo(t),
                ancho: t.isEmpty ? 160 : 104,
                ayuda: switch ((_bodegaId, _ajuste, _escritoEn(t))) {
                  (null, _, _) => null,
                  (_, true, final n?) when n != _hay(t) => switch (n - _hay(t)) {
                    1 => 'sobra 1',
                    -1 => 'falta 1',
                    final x when x > 0 => 'sobran $x',
                    final x => 'faltan ${-x}',
                  },
                  _ when _entrada => 'hay ${_hay(t)}',
                  _ => 'hay ${_hay(t)}',
                },
                alCambiar: () => cambia(['quantities']),
              ),
          ],
        ),
        error(falta('quantities')),
      ]),
      RisegTextField(
        key: Key('$llave-nota'),
        label: _ajuste ? 'Motivo del ajuste *' : 'Nota (opcional)',
        hint: _ajuste ? 'Ej. Conteo de fin de mes: 2 se mancharon y se tiraron' : 'Ej. Lo que había al empezar',
        controller: _nota,
        errorText: falta(_ajuste ? 'reason' : 'note'),
        maxLines: 2,
        inputFormatters: _hasta(500),
        onChanged: (_) => cambia(['note', 'reason']),
      ),
    ],
  );

  List<Widget> _azul() {
    final piezas = _piezas;
    final costo = _estado == EstadoDePieza.usado ? _a.usadaValeMenores : menoresDeTexto(_costo.text);

    return [
      ...encabezadoDelAzul(
        switch (widget.clase) {
          ClaseDeMovimientoDeInventario.traspaso => Icons.sync_alt,
          ClaseDeMovimientoDeInventario.ajuste => Icons.fact_check_outlined,
          _ => Icons.move_to_inbox_outlined,
        },
        switch (widget.clase) {
          ClaseDeMovimientoDeInventario.traspaso => 'Pasar a otra bodega',
          ClaseDeMovimientoDeInventario.ajuste => 'Ajustar contra lo contado',
          _ => 'Entrada',
        },
        _a.nombre,
        '${_a.categoria.nombre} · ${_a.unidad}',
      ),
      if (_traspaso) ...[
        RenglonDelAzul('Sale de', _bodega(_bodegaId)),
        RenglonDelAzul('Va a', _bodega(_aBodegaId)),
      ] else
        RenglonDelAzul('Bodega', _bodega(_bodegaId)),
      RenglonDelAzul('Cómo', _estado == EstadoDePieza.nuevo ? 'nuevo' : 'usado', debajo: _traspaso ? 'sigue igual en la otra bodega' : null),
      const SizedBox(height: AppSpacing.lg),
      if (_ajuste)
        VidrioDelAzul(
          titulo: 'El ajuste',
          valor: piezas == 0 ? 'sin cambio' : '${piezas > 0 ? '+' : ''}${numeroConComas(piezas)}',
          nota: piezas < 0 ? 'faltan contra lo que decía el sistema' : piezas > 0 ? 'sobran: se suman' : 'escribe lo que contaste',
        )
      else
        VidrioDelAzul(
          titulo: _traspaso ? 'Pasan' : 'Entran',
          valor: cantidadCon(piezas, _a.unidad),
          nota: _entrada && costo != null && piezas > 0
              ? 'valen ${importeEnPantalla(costo * piezas, _a.moneda)} · sin egreso: para comprar, «Registrar compra»'
              : _entrada
              ? 'sin egreso: lo que se compra va en «Registrar compra»'
              : 'la existencia total no cambia',
        ),
    ];
  }
}

// ===========================================================================
// Con motivo: cancelar un movimiento, archivar, reactivar
// ===========================================================================

class _ConMotivo<T extends Object> extends StatefulWidget {
  const _ConMotivo({
    required this.guardia,
    required this.llave,
    required this.titulo,
    required this.icono,
    required this.rotulo,
    required this.queEs,
    required this.detalle,
    required this.boton,
    required this.etiquetaDelMotivo,
    required this.loQuePasa,
    required this.hacer,
    required this.destruye,
  });

  final GuardiaDeSalida guardia;
  final String llave;
  final String titulo;
  final IconData icono;
  final String rotulo;
  final String queEs;
  final String detalle;
  final String boton;
  final String etiquetaDelMotivo;
  final List<(String, String)> loQuePasa;
  final Future<Result<T>> Function(String motivo) hacer;
  final bool destruye;

  @override
  State<_ConMotivo<T>> createState() => _ConMotivoState<T>();
}

class _ConMotivoState<T extends Object> extends State<_ConMotivo<T>>
    with DeclaraSuTrabajoSinGuardar<_ConMotivo<T>>, CuadroQueGuarda<_ConMotivo<T>>, _CuadroDeInventario<_ConMotivo<T>> {
  final _motivo = TextEditingController();

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get llave => widget.llave;

  @override
  Set<String> get camposConLugar => const {};

  @override
  String get queSePierde => 'el motivo que escribiste';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Map<String, String> get faltas => {if (_motivo.text.trim().isEmpty) 'reason': 'Escribe por qué.'};

  @override
  Future<void> mandar() async {
    final r = await widget.hacer(_motivo.text);

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    titulo: widget.titulo,
    boton: widget.boton,
    destruye: widget.destruye,
    alAzul: [
      ...encabezadoDelAzul(widget.icono, widget.rotulo, widget.queEs, widget.detalle),
      const VidrioDelAzul(titulo: 'Nada se borra', valor: 'Queda en el historial', nota: 'con su motivo, quién y cuándo'),
    ],
    cuerpo: [
      campoDelMotivo(widget.etiquetaDelMotivo, _motivo),
      CajaDeRenglones(titulo: 'Lo que pasa', renglones: widget.loQuePasa),
    ],
  );
}

// ===========================================================================
// Las categorías
// ===========================================================================

class _Categorias extends StatefulWidget {
  const _Categorias({required this.donde, required this.puede});

  final DondeInventario donde;
  final PermisosDeInventario puede;

  @override
  State<_Categorias> createState() => _CategoriasState();
}

class _CategoriasState extends State<_Categorias> {
  bool _archivadas = false;
  List<CategoriaDeInventario>? _lista;
  Failure? _fallo;
  String? _aviso;

  /// La que se está renombrando, o `''` para la nueva.
  String? _editando;
  final _nombre = TextEditingController();
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _leer() async {
    setState(() => _fallo = null);

    final leidas = await widget.donde.repositorio.categorias(widget.donde.empresaId, archivadas: _archivadas);

    if (!mounted) return;

    setState(() => leidas.when(ok: (l) => _lista = l, failure: (f) => _fallo = f));
  }

  void _editar(String? id, [String texto = '']) => setState(() {
    _editando = id;
    _nombre.text = texto;
    _aviso = null;
  });

  Future<void> _hacer(Future<Result<CategoriaDeInventario>> Function() hacer, String exito) async {
    setState(() {
      _ocupado = true;
      _aviso = null;
    });

    final r = await hacer();

    if (!mounted) return;

    setState(() => _ocupado = false);
    r.when(
      ok: (_) {
        _editar(null);
        RisegFeedback.showSuccess(context, exito);
        _leer();
      },
      failure: (f) => setState(() => _aviso = MensajesHumanos.deMutacion(f)),
    );
  }

  void _guardarNombre(CategoriaDeInventario? c) {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) return setState(() => _aviso = 'Escribe el nombre de la categoría.');

    final (r, e) = (widget.donde.repositorio, widget.donde.empresaId);

    _hacer(
      () => c == null ? r.crearCategoria(e, nombre) : r.renombrarCategoria(e, c.id, nombre, version: c.version),
      c == null ? 'Quedó la categoría $nombre.' : 'Quedó como $nombre.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lista = _lista;
    final puede = widget.puede;

    Widget campoDeNombre(CategoriaDeInventario? c) => Row(
      spacing: AppSpacing.sm,
      children: [
        Expanded(
          child: RisegTextField(
            key: Key(c == null ? 'categoria-nueva' : 'categoria-nombre-${c.id}'),
            label: c == null ? 'Categoría nueva' : 'Nombre',
            hint: 'Ej. Uniformes · Limpieza · Papelería',
            controller: _nombre,
            autofocus: true,
            inputFormatters: _hasta(60),
            onSubmitted: (_) => _guardarNombre(c),
          ),
        ),
        RisegButton(
          key: const Key('categoria-guardar'),
          label: 'Guardar',
          loading: _ocupado,
          onPressed: () => _guardarNombre(c),
        ),
        TextButton(onPressed: _ocupado ? null : () => _editar(null), child: const Text('Cancelar')),
      ],
    );

    return CuadroDeDocumento(
      titulo: 'Categorías',
      subtitulo: 'Cada empresa crea las suyas. Archivar una no toca sus artículos: sólo deja de ofrecerse.',
      aviso: _aviso,
      ancho: 640,
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Segmentos(
            children: [
              Segmento(
                key: const Key('categorias-vigentes'),
                texto: 'Vigentes',
                marcado: !_archivadas,
                alPulsar: () {
                  setState(() => _archivadas = false);
                  _leer();
                },
              ),
              Segmento(
                key: const Key('categorias-archivadas'),
                texto: 'Archivadas',
                marcado: _archivadas,
                alPulsar: () {
                  setState(() => _archivadas = true);
                  _leer();
                },
              ),
            ],
          ),
          if (_fallo case final f?)
            Text('No se pudieron leer. ${MensajesHumanos.deEmpresa(f)}', style: AppTypography.caption.copyWith(color: colors.error)),
          if (lista == null && _fallo == null) const Center(child: CircularProgressIndicator()),
          if (lista != null && lista.isEmpty)
            Text(
              _archivadas ? 'Ninguna archivada.' : 'Todavía no hay categorías.',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            ),
          for (final c in lista ?? const <CategoriaDeInventario>[])
            if (_editando == c.id)
              campoDeNombre(c)
            else
              Container(
                key: Key('categoria-${c.id}'),
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
                child: Row(
                  spacing: AppSpacing.sm,
                  children: [
                    IconoDeCategoria(c.nombre, lado: 32),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.nombre, style: AppTypography.bodyStrong),
                          Text(
                            c.articulos == 1 ? '1 artículo' : '${c.articulos} artículos',
                            style: AppTypography.caption.copyWith(color: colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    if (!_archivadas && puede.corregir)
                      TextButton(
                        key: Key('categoria-renombrar-${c.id}'),
                        onPressed: _ocupado ? null : () => _editar(c.id, c.nombre),
                        child: const Text('Cambiar nombre'),
                      ),
                    if (puede.archivar)
                      TextButton(
                        key: Key('categoria-${_archivadas ? 'reactivar' : 'archivar'}-${c.id}'),
                        onPressed: _ocupado
                            ? null
                            : () => _hacer(
                                () => widget.donde.repositorio.archivarCategoria(
                                  widget.donde.empresaId,
                                  c.id,
                                  version: c.version,
                                  archivar: !_archivadas,
                                ),
                                _archivadas ? 'Se reactivó ${c.nombre}.' : 'Se archivó ${c.nombre}.',
                              ),
                        child: Text(_archivadas ? 'Reactivar' : 'Archivar'),
                      ),
                  ],
                ),
              ),
          if (!_archivadas && puede.crear)
            if (_editando == '')
              campoDeNombre(null)
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('categorias-agregar'),
                  onPressed: _ocupado ? null : () => _editar(''),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar categoría'),
                ),
              ),
        ],
      ),
      botones: [
        RisegButton(
          key: const Key('categorias-cerrar'),
          label: 'Listo',
          onPressed: _ocupado ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

// ===========================================================================
// Cuánto vale lo usado
// ===========================================================================

class _ValorDeLoUsado extends StatefulWidget {
  const _ValorDeLoUsado({required this.donde});

  final DondeInventario donde;

  @override
  State<_ValorDeLoUsado> createState() => _ValorDeLoUsadoState();
}

class _ValorDeLoUsadoState extends State<_ValorDeLoUsado>
    with DeclaraSuTrabajoSinGuardar<_ValorDeLoUsado>, CuadroQueGuarda<_ValorDeLoUsado>, _CuadroDeInventario<_ValorDeLoUsado> {
  AjustesDeInventario? _ajustes;
  Failure? _fallo;
  final _pct = TextEditingController();

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'valor-usado';

  @override
  Set<String> get camposConLugar => const {'usedValuePct'};

  @override
  String get queSePierde => 'cuánto vale lo usado';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _ajustes != null && _pct.text.trim() != '${_ajustes!.usadoPct}';

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final leidos = await widget.donde.repositorio.ajustes(widget.donde.empresaId);

    if (!mounted) return;

    setState(
      () => leidos.when(
        ok: (a) {
          _ajustes = a;
          _pct.text = '${a.usadoPct}';
        },
        failure: (f) => _fallo = f,
      ),
    );
  }

  @override
  void dispose() {
    _pct.dispose();
    super.dispose();
  }

  int? get _valor => int.tryParse(_pct.text.trim());

  @override
  Map<String, String> get faltas => {
    if (!switch (_valor) { final n? when n >= 0 && n <= 100 => true, _ => false }) 'usedValuePct': 'De 0 a 100 %.',
  };

  @override
  Future<void> mandar() async {
    final a = _ajustes!;
    final hecho = await widget.donde.repositorio.guardarAjustes(
      widget.donde.empresaId,
      _valor!,
      version: a.deSiempre ? 0 : a.version,
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    titulo: '¿Cuánto vale lo usado?',
    boton: 'Guardar',
    sePuede: _ajustes != null,
    alAzul: [
      ...encabezadoDelAzul(Icons.percent, 'Lo usado', 'Vale el ${_valor ?? '—'} %', 'del costo promedio de cada artículo'),
      VidrioDelAzul(
        titulo: 'Si una playera costó \$200.00',
        valor: _valor == null ? '—' : importeEnPantalla(200 * _valor!),
        nota: 'vale usada',
      ),
    ],
    cuerpo: [
      if (_fallo case final f?)
        Text('No se pudo leer. ${MensajesHumanos.deEmpresa(f)}', style: AppTypography.caption.copyWith(color: context.colors.error)),
      _CampoDeCantidad(
        key: const Key('valor-usado-pct'),
        etiqueta: '% del costo promedio',
        campo: _pct,
        ancho: 220,
        ayuda: falta('usedValuePct') ?? 'De 0 a 100. Si nunca se cambia, es el 50 %.',
        alCambiar: () => cambia(['usedValuePct']),
      ),
      const CajaDeRenglones(
        titulo: 'Dónde se usa',
        renglones: [
          ('En lo que vale el inventario', 'cada pieza usada cuenta a este valor'),
          ('Si se pierde o no se regresa', 'es lo que vale al cobrarla'),
          ('Lo usado nunca vuelve a contar como nuevo', 'aunque se lave o se repare'),
        ],
      ),
    ],
  );
}

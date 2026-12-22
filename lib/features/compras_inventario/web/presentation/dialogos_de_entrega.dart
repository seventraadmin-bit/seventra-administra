/// **Los cuadros de las entregas** (10B): entregar (p10-6), recibir lo que regresa (p10-8), el
/// «Regresó» de lavandería o reparación, y un paquete.
///
/// A la izquierda, sobre el azul, a quién y cómo va a quedar; a la derecha, lo que se captura.
/// **Lo usado nunca se mezcla con lo nuevo**: al entregar se elige en cada artículo, y lo que
/// regresa bien entra como usado.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_descuento.dart' show RenglonDelAzul, VidrioDelAzul;
import '../../../personal/web/presentation/piezas_de_personal.dart' show ArribaYAbajo;
import '../modelos/entregas.dart';
import '../modelos/inventario.dart';
import 'piezas_de_inventario.dart';

/// Lo que se lleva, para abrir «Entregar» ya lleno (el reemplazo de lo que regresó).
typedef ParaEntregar = ({String articuloId, String talla, int cantidad});

/// [personaId]: ya elegida. [llevar]: los renglones con los que empieza.
Future<DetalleDeEntrega?> mostrarEntregar(
  BuildContext context, {
  required DondeInventario donde,
  String? personaId,
  List<ParaEntregar> llevar = const [],
}) => mostrarCuadro(context, _Entregar(donde: donde, personaId: personaId, llevar: llevar));

/// Lo que quedó y, si pidió reemplazo, lo que se le vuelve a entregar.
typedef Recibido = ({LoQueTiene tiene, List<ParaEntregar> reemplazo});

/// [personaId]: de quién; nulo, se elige en el cuadro de entre [personas].
Future<Recibido?> mostrarRecibir(
  BuildContext context, {
  required DondeInventario donde,
  String? personaId,
  List<PersonaParaEntregar> personas = const [],
}) => mostrarCuadro(context, _Recibir(donde: donde, personaId: personaId, personas: personas));

Future<List<Fuera>?> mostrarRegreso(
  BuildContext context, {
  required DondeInventario donde,
  required Fuera fuera,
  required List<Bodega> bodegas,
}) => mostrarCuadro(context, _Regreso(donde: donde, fuera: fuera, bodegas: bodegas));

Future<Paquete?> mostrarPaquete(
  BuildContext context, {
  required DondeInventario donde,
  required List<ArticuloParaEntregar> articulos,
  Paquete? corrige,
}) => mostrarCuadro(context, _Paquete(donde: donde, articulos: articulos, corrige: corrige));

String _iniciales(String nombre) {
  final partes = nombre.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';

  return (partes.first[0] + (partes.length > 1 ? partes[1][0] : '')).toUpperCase();
}

/// El círculo con las iniciales, sobre el azul.
class _Iniciales extends StatelessWidget {
  const _Iniciales(this.nombre);

  final String nombre;

  @override
  Widget build(BuildContext context) => Container(
    width: 56,
    height: 56,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
    child: Text(_iniciales(nombre), style: AppTypography.heading3.copyWith(color: Colors.white)),
  );
}

/// Una tarjeta blanca con su título, como en las imágenes.
class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.titulo, required this.children, this.derecha, super.key});

  final String titulo;
  final Widget? derecha;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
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
          Row(children: [Expanded(child: Text(titulo, style: AppTypography.bodyStrong)), if (derecha case final w?) w]),
          ...children,
        ],
      ),
    );
  }
}

// ===========================================================================
// Entregar (p10-6)
// ===========================================================================

class _Linea {
  _Linea({this.articuloId, this.talla = '', int cantidad = 1}) : cantidad = TextEditingController(text: '$cantidad');

  String? articuloId;
  String talla;
  EstadoDePieza estado = EstadoDePieza.nuevo;
  final TextEditingController cantidad;

  int? get piezas => int.tryParse(cantidad.text.trim());

  String get escrito => [articuloId, talla, estado.codigo, cantidad.text].join(',');
}

class _ActivoEnLaEntrega {
  _ActivoEnLaEntrega(this.activo);

  final ActivoParaEntregar activo;
  String? condicion;
}

class _Entregar extends StatefulWidget {
  const _Entregar({required this.donde, required this.llevar, this.personaId});

  final DondeInventario donde;
  final String? personaId;
  final List<ParaEntregar> llevar;

  @override
  State<_Entregar> createState() => _EntregarState();
}

class _EntregarState extends State<_Entregar> with DeclaraSuTrabajoSinGuardar<_Entregar>, CuadroQueGuarda<_Entregar> {
  final _hoy = DiaDeNegocio.hoy();

  OpcionesDeEntrega? _opciones;
  Failure? _falloDeOpciones;

  AQuien _aQuien = AQuien.persona;
  late String? _personaId = widget.personaId;
  String? _servicioId;
  String? _eventoId;
  String? _bodegaId;
  late DiaDeNegocio? _dia = _hoy;
  String? _paqueteId;
  bool _resguardo = true;
  bool _resguardoTocado = false;
  final _notas = TextEditingController();
  late final List<_Linea> _lineas = [
    for (final l in widget.llevar) _Linea(articuloId: l.articuloId, talla: l.talla, cantidad: l.cantidad),
  ];
  final _activos = <_ActivoEnLaEntrega>[];
  final _delServidor = <String, String>{};

  late final String _alAbrir = _escrito;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'entregar';

  String get _escrito => [
    _aQuien.codigo,
    _personaId,
    _servicioId,
    _eventoId,
    _bodegaId,
    _dia?.enTexto,
    _paqueteId,
    _resguardo,
    _notas.text,
    for (final l in _lineas) l.escrito,
    for (final a in _activos) '${a.activo.id}:${a.condicion}',
  ].join('|');

  @override
  String get queSePierde => 'la entrega que estabas capturando';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    _leerOpciones();
  }

  @override
  void dispose() {
    _notas.dispose();
    for (final l in _lineas) {
      l.cantidad.dispose();
    }
    super.dispose();
  }

  Future<void> _leerOpciones() async {
    setState(() => _falloDeOpciones = null);

    final leidas = await widget.donde.repositorio.opcionesDeEntrega(widget.donde.empresaId);

    if (!mounted) return;

    setState(
      () => leidas.when(
        ok: (o) {
          _opciones = o;
          if (_bodegaId == null && o.bodegas.isNotEmpty) {
            // La bodega que más tiene de lo que se lleva; si no, la primera.
            _bodegaId = o.bodegas.length == 1 ? o.bodegas.single.id : o.bodegas.first.id;
          }
          if (_lineas.isEmpty) _lineas.add(_Linea());
        },
        failure: (f) => _falloDeOpciones = f,
      ),
    );
  }

  void _cambia(Iterable<String> llaves, [VoidCallback? cambio]) => setState(() {
    for (final l in llaves) {
      _delServidor.remove(l);
    }
    cambio?.call();
  });

  String? _falta(String llave) => _delServidor[llave] ?? (conFaltas ? _faltas[llave] : null);

  ArticuloParaEntregar? _articulo(_Linea l) => _opciones?.articulos.where((a) => a.id == l.articuloId).firstOrNull;

  PersonaParaEntregar? get _persona => _opciones?.personas.where((p) => p.id == _personaId).firstOrNull;
  /// El servicio o el evento elegido.
  ServicioParaEntregar? get _servicio => switch (_aQuien) {
    AQuien.evento => _opciones?.eventos.where((s) => s.id == _eventoId).firstOrNull,
    _ => _opciones?.servicios.where((s) => s.id == _servicioId).firstOrNull,
  };
  bool get _aPersona => _aQuien == AQuien.persona;

  int _valorDe(_Linea l) => (_articulo(l)?.valorDe(l.estado) ?? 0) * (l.piezas ?? 0);

  int? _cobroDe(_Linea l) {
    final a = _articulo(l);
    if (!_aPersona || a?.plazos == null) return null;
    final v = _valorDe(l);

    return v > 0 ? v : null;
  }

  int get _valor => _lineas.fold(0, (s, l) => s + _valorDe(l));
  int get _cobro => _lineas.fold(0, (s, l) => s + (_cobroDe(l) ?? 0));

  /// Si algo va en el resguardo (o va un activo), sale por omisión.
  bool get _algoVaEnElResguardo => _activos.isNotEmpty || _lineas.any((l) => _articulo(l)?.vaEnElResguardo ?? false);

  bool get _conResguardo => _aPersona && (_resguardoTocado ? _resguardo : _algoVaEnElResguardo);

  String? _faltaDe(_Linea l, int n) {
    String de(String que) => 'Renglón $n: $que';
    final a = _articulo(l);

    if (a == null) return de('elige el artículo.');
    if (a.tallas.isNotEmpty && l.talla.isEmpty) return de('elige la talla.');
    if (l.piezas == null || l.piezas! < 1) return de('escribe cuántos.');
    if (_bodegaId case final b?) {
      final hay = a.cuantasHay(b, l.talla, l.estado);
      final pide = _lineas
          .where((x) => x.articuloId == l.articuloId && x.talla == l.talla && x.estado == l.estado)
          .fold(0, (s, x) => s + (x.piezas ?? 0));
      if (pide > hay) {
        return de(
          'de ${a.nombre}${l.talla.isEmpty ? '' : ' talla ${l.talla}'} ${l.estado == EstadoDePieza.usado ? 'usadas' : 'nuevas'} hay $hay.',
        );
      }
    }

    return null;
  }

  Map<String, String> get _faltas {
    final f = <String, String>{};

    if (_aPersona && _personaId == null) f['employeeId'] = 'Elige a quién se le entrega.';
    if (_aQuien == AQuien.servicio && _servicioId == null) f['serviceId'] = 'Elige el servicio.';
    if (_aQuien == AQuien.evento && _eventoId == null) f['serviceEventId'] = 'Elige el evento.';
    if (_bodegaId == null) f['branchId'] = 'Elige de qué bodega sale.';
    switch (_dia) {
      case null:
        f['on'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['on'] = 'Esa fecha todavía no llega.';
    }
    if (_lineas.isEmpty) f['lines'] = 'Agrega al menos un artículo.';
    for (final (i, l) in _lineas.indexed) {
      if (_faltaDe(l, i + 1) case final x?) {
        f['lines'] = x;
        break;
      }
    }
    final repetidos = <String>{};
    for (final l in _lineas) {
      final k = '${l.articuloId}|${l.talla}|${l.estado.codigo}';
      if (!repetidos.add(k) && f['lines'] == null) {
        f['lines'] = 'Un artículo con la misma talla y estado está dos veces: súmalo en un renglón.';
      }
    }
    for (final a in _activos) {
      if (a.activo.pideCondicion && a.condicion == null) f['assets'] = 'Elige cómo está ${a.activo.folio}.';
    }

    return f;
  }

  @override
  bool get listo => _faltas.isEmpty;

  EntregaPorGuardar get _entrega => EntregaPorGuardar(
    aQuien: _aQuien,
    personaId: _personaId,
    servicioId: _servicioId,
    eventoId: _eventoId,
    bodegaId: _bodegaId,
    dia: _dia!,
    paqueteId: _paqueteId,
    resguardo: _aPersona ? _conResguardo : null,
    notas: _notas.text,
    renglones: [
      for (final l in _lineas) (articuloId: l.articuloId!, talla: l.talla, estado: l.estado, cantidad: l.piezas ?? 0),
    ],
    activos: [
      if (_aPersona)
        for (final a in _activos) (activoId: a.activo.id, condicion: a.condicion),
    ],
  );

  static const _camposConLugar = {'employeeId', 'serviceId', 'branchId', 'on', 'lines', 'assets', 'notes', 'receipt'};

  @override
  Future<void> mandar() async {
    final hecha = await widget.donde.repositorio.entregar(widget.donde.empresaId, _entrega);

    if (!mounted) return;

    hecha.when(
      ok: cerrarCon,
      failure: (f) {
        final campo = f is ApiHttpFailure ? f.extra['field'] : null;
        final lugar =
            campo is String
                ? (campo.startsWith('lines') ? 'lines' : (campo.startsWith('assets') ? 'assets' : campo))
                : null;

        if (lugar != null && _camposConLugar.contains(lugar)) {
          setState(() {
            guardando = false;
            rechazo = null;
            _delServidor[lugar] = MensajesHumanos.deMutacion(f);
          });
        } else {
          seRechazo(f);
        }
      },
    );
  }

  void _ponerPaquete(String? id) => _cambia(['lines'], () {
    _paqueteId = id;
    final p = _opciones?.paquetes.where((x) => x.id == id).firstOrNull;
    if (p == null) return;

    for (final l in _lineas) {
      l.cantidad.dispose();
    }
    _lineas
      ..clear()
      ..addAll([
        for (final r in p.renglones.where((r) => !r.archivado)) _Linea(articuloId: r.articuloId, cantidad: r.cantidad),
      ]);
  });

  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final o = _opciones;

    return cuadroDeDosLados(
      alAzul: _azul(),
      titulo: '¿A quién se le entrega?',
      boton: 'Entregar',
      sePuede: o != null,
      cuerpo: [
        if (_falloDeOpciones case final f?)
          Row(
            children: [
              Expanded(
                child: Text(
                  'No se pudo leer lo que se puede entregar. ${MensajesHumanos.deEmpresa(f)}',
                  style: AppTypography.caption.copyWith(color: context.colors.error),
                ),
              ),
              TextButton(onPressed: _leerOpciones, child: const Text('Intentar de nuevo')),
            ],
          ),
        if (widget.personaId == null)
          Align(
            alignment: Alignment.centerLeft,
            child: Segmentos(
              children: [
                for (final q in AQuien.values)
                  Segmento(
                    key: Key('entregar-a-${q.codigo}'),
                    texto: q.nombre,
                    marcado: _aQuien == q,
                    alPulsar: () => _cambia(['employeeId', 'serviceId', 'serviceEventId', 'assets'], () => _aQuien = q),
                  ),
              ],
            ),
          ),
        EnFila([
          if (_aPersona)
            RisegSelect<String>(
              key: const Key('entregar-persona'),
              label: 'Persona *',
              value: _personaId,
              hint: o == null ? 'Leyendo…' : 'Elige a quién',
              errorText: _falta('employeeId'),
              enabled: o != null && widget.personaId == null,
              items: [
                for (final p in o?.personas ?? const <PersonaParaEntregar>[])
                  RisegSelectItem(value: p.id, label: '${p.nombre} · No. ${p.numero}', detalle: p.puesto),
              ],
              onChanged: (v) => _cambia(['employeeId'], () => _personaId = v),
            )
          else if (_aQuien == AQuien.evento)
            RisegSelect<String>(
              key: const Key('entregar-evento'),
              label: 'Evento *',
              value: _eventoId,
              hint: o == null ? 'Leyendo…' : (o.eventos.isEmpty ? 'No hay eventos vigentes' : 'Elige el evento'),
              errorText: _falta('serviceEventId'),
              helperText: 'Lo que vale aparece solo en los costos del evento.',
              enabled: o != null && o.eventos.isNotEmpty,
              items: [
                for (final s in o?.eventos ?? const <ServicioParaEntregar>[])
                  RisegSelectItem(value: s.id, label: '${s.codigo} · ${s.nombre}', detalle: s.cliente),
              ],
              onChanged: (v) => _cambia(['serviceEventId'], () => _eventoId = v),
            )
          else
            RisegSelect<String>(
              key: const Key('entregar-servicio'),
              label: 'Servicio *',
              value: _servicioId,
              hint: o == null ? 'Leyendo…' : 'Elige el servicio',
              errorText: _falta('serviceId'),
              enabled: o != null,
              items: [
                for (final s in o?.servicios ?? const <ServicioParaEntregar>[])
                  RisegSelectItem(value: s.id, label: s.nombre, detalle: s.cliente),
              ],
              onChanged: (v) => _cambia(['serviceId'], () => _servicioId = v),
            ),
          RisegSelect<String>(
            key: const Key('entregar-bodega'),
            label: 'Sale de *',
            value: _bodegaId,
            hint: 'Elige la bodega',
            errorText: _falta('branchId'),
            enabled: o != null,
            items: [for (final b in o?.bodegas ?? const <Bodega>[]) RisegSelectItem(value: b.id, label: b.nombre)],
            onChanged: (v) => _cambia(['branchId', 'lines'], () => _bodegaId = v),
          ),
        ]),
        EnFila([
          CampoDeFecha(
            key: const Key('entregar-dia'),
            etiqueta: 'Fecha *',
            dia: _dia,
            falta: _falta('on'),
            alElegir: (d) => _cambia(['on'], () => _dia = d),
          ),
          RisegSelect<String>(
            key: const Key('entregar-paquete'),
            label: 'Paquete (opcional)',
            value: _paqueteId ?? '',
            enabled: o != null,
            items: [
              const RisegSelectItem(value: '', label: 'Sin paquete'),
              for (final p in o?.paquetes ?? const <Paquete>[])
                RisegSelectItem(value: p.id, label: p.nombre, detalle: p.resumen),
            ],
            onChanged: (v) => _ponerPaquete(v == null || v.isEmpty ? null : v),
          ),
        ]),
        _loQueSeLleva(o),
        if (_aPersona) ..._activosDeLaEntrega(o),
        if (_aPersona)
          _Tarjeta(
            key: const Key('entregar-resguardo'),
            titulo: 'Resguardo',
            children: [
              Row(
                children: [
                  const Expanded(child: ArribaYAbajo('Sacar resguardo para firmar', 'con el logotipo de tu empresa')),
                  Segmentos(
                    children: [
                      Segmento(
                        key: const Key('entregar-resguardo-si'),
                        texto: 'Sí',
                        marcado: _conResguardo,
                        alPulsar:
                            () => _cambia(['receipt'], () {
                              _resguardoTocado = true;
                              _resguardo = true;
                            }),
                      ),
                      Segmento(
                        key: const Key('entregar-resguardo-no'),
                        texto: 'No',
                        marcado: !_conResguardo,
                        alPulsar:
                            () => _cambia(['receipt'], () {
                              _resguardoTocado = true;
                              _resguardo = false;
                            }),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ..._avisos(),
        RisegTextField(
          key: const Key('entregar-notas'),
          label: 'Notas (opcional)',
          controller: _notas,
          errorText: _falta('notes'),
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) => _cambia(['notes']),
        ),
        CajaDeAviso(
          key: const Key('entregar-aviso'),
          tono: TonoDeAviso.info,
          mensaje:
              _aPersona
                  ? 'Sale de la bodega con lo que vale cada pieza (lo usado, al ${o?.usadoPct ?? 50} % del costo). Lo que se '
                      'cobra crea su descuento (DES-…) desde la siguiente nómina.'
                  : _aQuien == AQuien.evento
                  ? 'A un evento es consumo: no regresa, no se cobra y no lleva resguardo. Lo que vale se suma a los costos del evento.'
                  : 'A un servicio es consumo: no regresa, no se cobra y no lleva resguardo.',
        ),
      ],
    );
  }

  Widget _loQueSeLleva(OpcionesDeEntrega? o) {
    final colors = context.colors;

    return _Tarjeta(
      key: const Key('entregar-renglones'),
      titulo: 'Lo que se lleva',
      children: [
        for (final (i, l) in _lineas.indexed) _linea(o, l, i),
        if (_falta('lines') case final x?) Text(x, style: AppTypography.caption.copyWith(color: colors.error)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('entregar-agregar'),
            onPressed: () => _cambia(['lines'], () => _lineas.add(_Linea())),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Agregar otro artículo'),
          ),
        ),
      ],
    );
  }

  Widget _linea(OpcionesDeEntrega? o, _Linea l, int i) {
    final colors = context.colors;
    final a = _articulo(l);
    final llave = 'entregar-renglon-$i';
    final bodega = _bodegaId;
    void cambia(VoidCallback c) => _cambia(['lines'], c);

    final nuevas = a == null || bodega == null ? 0 : a.cuantasHay(bodega, l.talla, EstadoDePieza.nuevo);
    final usadas = a == null || bodega == null ? 0 : a.cuantasHay(bodega, l.talla, EstadoDePieza.usado);
    final cobro = _cobroDe(l);

    final articulo = RisegSelect<String>(
      key: Key('$llave-articulo'),
      label: 'Artículo',
      value: l.articuloId,
      hint: o == null ? 'Leyendo…' : (o.articulos.isEmpty ? 'No hay artículos' : 'Elige'),
      enabled: o != null,
      items: [
        for (final x in o?.articulos ?? const <ArticuloParaEntregar>[])
          RisegSelectItem(
            value: x.id,
            label: x.nombre,
            detalle: [x.categoria, if (x.seRegresa) 'lo regresa' else 'se queda con él'].join(' · '),
          ),
      ],
      onChanged: (v) => cambia(() {
        l.articuloId = v;
        l.talla = '';
        l.estado = EstadoDePieza.nuevo;
      }),
    );

    return Container(
      key: Key(llave),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          // ARRIBA, QUÉ: EL ARTÍCULO, SU TALLA Y SI VA NUEVO O USADO.
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: AppSpacing.sm,
            children: [
              Expanded(child: articulo),
              if (a != null && a.tallas.isNotEmpty)
                SizedBox(
                  width: 110,
                  child: RisegSelect<String>(
                    key: Key('$llave-talla'),
                    label: 'Talla',
                    value: l.talla.isEmpty ? null : l.talla,
                    hint: 'Elige',
                    items: [for (final t in a.tallas) RisegSelectItem(value: t, label: t)],
                    onChanged: (v) => cambia(() => l.talla = v ?? ''),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Segmentos(
                  children: [
                    for (final e in EstadoDePieza.values)
                      Segmento(
                        key: Key('$llave-${e.codigo}'),
                        texto: e == EstadoDePieza.nuevo ? 'Nueva' : 'Usada',
                        marcado: l.estado == e,
                        alPulsar: () => cambia(() => l.estado = e),
                      ),
                  ],
                ),
              ),
            ],
          ),
          // ABAJO, CUÁNTO: CUÁNTAS, CUÁNTAS HAY Y LO QUE SE COBRA.
          Row(
            spacing: AppSpacing.md,
            children: [
              SizedBox(
                width: 140,
                child: RisegTextField(
                  key: Key('$llave-cantidad'),
                  label: a == null ? 'Cantidad' : 'Cantidad · ${a.unidad}',
                  controller: l.cantidad,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  onChanged: (_) => cambia(() {}),
                ),
              ),
              Expanded(
                child: ArribaYAbajo(
                  a == null ? '—' : 'Hay $nuevas ${nuevas == 1 ? 'nueva' : 'nuevas'}',
                  a == null ? '' : '$usadas ${usadas == 1 ? 'usada' : 'usadas'}${bodega == null ? '' : ' en esta bodega'}',
                ),
              ),
              Expanded(
                child: ArribaYAbajo(
                  cobro == null ? 'No se cobra' : 'Se cobra ${importeEnPantalla(cobro)}',
                  cobro == null ? '' : (a!.plazos! > 1 ? 'en ${a.plazos} descuentos' : 'en un descuento'),
                ),
              ),
              if (_lineas.length > 1)
                IconButton(
                  key: Key('$llave-quitar'),
                  tooltip: 'Quitar',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => cambia(() {
                    _lineas.remove(l);
                    l.cantidad.dispose();
                  }),
                )
              else
                const SizedBox(width: 40),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _activosDeLaEntrega(OpcionesDeEntrega? o) {
    final colors = context.colors;
    final libres = [
      for (final a in o?.activos ?? const <ActivoParaEntregar>[])
        if (!_activos.any((x) => x.activo.id == a.id)) a,
    ];
    if (_activos.isEmpty && libres.isEmpty) return const [];

    return [
      _Tarjeta(
        key: const Key('entregar-activos'),
        titulo: 'Activos en la misma entrega',
        children: [
          for (final x in _activos)
            Row(
              key: Key('entregar-activo-${x.activo.folio}'),
              spacing: AppSpacing.sm,
              children: [
                Expanded(
                  child: ArribaYAbajo(
                    '${x.activo.folio} · ${x.activo.nombre}',
                    [x.activo.tipo, if (x.activo.donde case final w?) w].join(' · '),
                  ),
                ),
                if (x.activo.pideCondicion)
                  Segmentos(
                    children: [
                      for (final (c, t) in const [('buena', 'Buena'), ('regular', 'Regular'), ('mala', 'Mala')])
                        Segmento(
                          key: Key('entregar-activo-${x.activo.folio}-$c'),
                          texto: t,
                          marcado: x.condicion == c,
                          alPulsar: () => _cambia(['assets'], () => x.condicion = c),
                        ),
                    ],
                  ),
                IconButton(
                  tooltip: 'Quitar',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => _cambia(['assets'], () => _activos.remove(x)),
                ),
              ],
            ),
          if (libres.isNotEmpty)
            SizedBox(
              width: 360,
              child: RisegSelect<String>(
                key: const Key('entregar-agregar-activo'),
                label: 'Agregar un activo',
                value: null,
                hint: 'Un radio, un celular…: va en el mismo resguardo',
                items: [
                  for (final a in libres)
                    RisegSelectItem(value: a.id, label: '${a.folio} · ${a.nombre}', detalle: a.donde ?? a.tipo),
                ],
                onChanged:
                    (v) => _cambia(['assets'], () {
                      final a = libres.where((x) => x.id == v).firstOrNull;
                      if (a != null) _activos.add(_ActivoEnLaEntrega(a));
                    }),
              ),
            ),
          if (_falta('assets') case final x?) Text(x, style: AppTypography.caption.copyWith(color: colors.error)),
        ],
      ),
    ];
  }

  /// Lo verde (hay usadas que podrías dar) y lo ámbar (queda bajo el mínimo).
  List<Widget> _avisos() {
    final bodega = _bodegaId;
    final o = _opciones;
    if (bodega == null || o == null) return const [];

    final avisos = <Widget>[];
    for (final l in _lineas) {
      final a = _articulo(l);
      if (a == null || (a.tallas.isNotEmpty && l.talla.isEmpty)) continue;
      final talla = l.talla.isEmpty ? '' : ' talla ${l.talla}';

      final usadas = a.cuantasHay(bodega, l.talla, EstadoDePieza.usado);
      if (l.estado == EstadoDePieza.nuevo && usadas > 0) {
        avisos.add(
          CajaDeAviso(
            key: Key('entregar-hay-usadas-${a.id}-${l.talla}'),
            tono: TonoDeAviso.info,
            mensaje:
                'Hay $usadas de ${a.nombre}$talla usadas en buen estado. Si se las das usadas, cuentan a '
                '${importeEnPantalla(a.usadoMenores)} cada una y guardas las nuevas. Se elige en cada artículo.',
          ),
        );
      }

      if (a.minimoEn(bodega, l.talla) case final m?) {
        final quedan =
            m.deLaTalla
                ? a.cuantasHay(bodega, l.talla, EstadoDePieza.nuevo) + usadas - (l.piezas ?? 0)
                : a.totalEn(bodega) - _lineas.where((x) => x.articuloId == a.id).fold(0, (s, x) => s + (x.piezas ?? 0));
        if (quedan < m.minimo && quedan >= 0) {
          avisos.add(
            CajaDeAviso(
              key: Key('entregar-minimo-${a.id}-${l.talla}'),
              mensaje:
                  '${a.nombre}${m.deLaTalla ? talla : ''} queda en $quedan y el mínimo es ${m.minimo}. '
                  'Aparecerá en «Por atender» para que lo compres.',
            ),
          );
        }
      }
    }

    return avisos;
  }

  List<Widget> _azul() {
    final p = _persona;
    final s = _servicio;
    final nombre = switch (_aQuien) {
      AQuien.persona => p?.nombre ?? 'Elige a quién',
      AQuien.servicio => s?.nombre ?? 'Elige el servicio',
      AQuien.evento => s == null ? 'Elige el evento' : '${s.codigo} · ${s.nombre}',
    };
    final piezas = _lineas.fold(0, (x, l) => x + (l.piezas ?? 0));

    return [
      // Un evento no tiene iniciales: su folio daría «E·».
      if (_aQuien == AQuien.evento)
        const IconoClaro(Icons.event_outlined)
      else if ((_aPersona && p != null) || (!_aPersona && s != null))
        _Iniciales(nombre)
      else
        const IconoClaro(Icons.checkroom_outlined),
      const SizedBox(height: AppSpacing.lg),
      const RotuloClaro('Entregar'),
      Text(nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
      TextoClaro(
        [
          if (_aPersona && p != null) ...['No. ${p.numero}', if (p.puesto case final w?) w],
          if (!_aPersona && s?.cliente != null) s!.cliente!,
          if (_dia case final d?) _aQuien == AQuien.evento ? 'se entrega el ${fechaDeNegocioCorta(d)}' : fechaDeNegocioCorta(d),
        ].join(' · '),
      ),
      const SizedBox(height: AppSpacing.lg),
      RenglonDelAzul('Se lleva', piezas == 0 ? 'nada todavía' : '$piezas ${piezas == 1 ? 'pieza' : 'piezas'}'),
      RenglonDelAzul('Valor', importeEnPantalla(_valor)),
      if (_aPersona)
        RenglonDelAzul('Se le cobra', _cobro == 0 ? 'nada' : importeEnPantalla(_cobro), resaltado: _cobro > 0),
      if (_activos.isNotEmpty) RenglonDelAzul('Activos', _activos.map((a) => a.activo.folio).join(' · ')),
      const SizedBox(height: AppSpacing.lg),
      VidrioDelAzul(
        titulo: 'Al guardar',
        valor: !_aPersona ? 'es consumo' : (_conResguardo ? 'sale su resguardo' : 'sin resguardo'),
        nota:
            !_aPersona
                ? (_aQuien == AQuien.evento ? 'del evento: no regresa ni se cobra' : 'del servicio: no regresa ni se cobra')
                : (_conResguardo ? 'RES-… para imprimir y firmar' : 'lo puedes pedir con «Sí»'),
      ),
    ];
  }
}

// ===========================================================================
// Recibir lo que regresa (p10-8)
// ===========================================================================

class _Parte {
  _Parte({required this.como, int cantidad = 0}) : cantidad = TextEditingController(text: '$cantidad');

  ComoRegresa como;
  final TextEditingController cantidad;
  final lugar = TextEditingController();
  final motivo = TextEditingController();
  String? bodegaId;

  int get piezas => int.tryParse(cantidad.text.trim()) ?? 0;

  String get escrito => [como.codigo, cantidad.text, lugar.text, motivo.text, bodegaId].join(',');

  void dispose() {
    cantidad.dispose();
    lugar.dispose();
    motivo.dispose();
  }
}

class _Recibir extends StatefulWidget {
  const _Recibir({required this.donde, required this.personas, this.personaId});

  final DondeInventario donde;
  final String? personaId;
  final List<PersonaParaEntregar> personas;

  @override
  State<_Recibir> createState() => _RecibirState();
}

class _RecibirState extends State<_Recibir> with DeclaraSuTrabajoSinGuardar<_Recibir>, CuadroQueGuarda<_Recibir> {
  final _hoy = DiaDeNegocio.hoy();

  late String? _personaId = widget.personaId;
  LoQueTiene? _tiene;
  Failure? _falloDeLoQueTiene;
  bool _leyendo = false;
  late DiaDeNegocio? _dia = _hoy;
  bool _reemplazo = false;
  final _partes = <String, List<_Parte>>{};
  String? _faltaDelServidor;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'recibir';

  @override
  String get queSePierde => 'lo que estabas recibiendo';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _partes.values.any((ps) => ps.any((p) => p.piezas > 0));

  @override
  void initState() {
    super.initState();
    if (_personaId != null) _leer();
  }

  @override
  void dispose() {
    for (final ps in _partes.values) {
      for (final p in ps) {
        p.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _leer() async {
    final id = _personaId;
    if (id == null) return;

    setState(() {
      _leyendo = true;
      _falloDeLoQueTiene = null;
    });

    final leido = await widget.donde.repositorio.loQueTiene(widget.donde.empresaId, id);

    if (!mounted || id != _personaId) return;

    setState(() {
      _leyendo = false;
      leido.when(
        ok: (t) {
          _tiene = t;
          for (final ps in _partes.values) {
            for (final p in ps) {
              p.dispose();
            }
          }
          _partes
            ..clear()
            ..addAll({
              for (final a in t.articulos)
                a.renglonId: [
                  _Parte(como: a.seVuelveAEntregar ? ComoRegresa.usado : ComoRegresa.lavanderia)
                    ..bodegaId = t.bodegas.length == 1 ? t.bodegas.single.id : null,
                ],
            });
        },
        failure: (f) => _falloDeLoQueTiene = f,
      );
    });
  }

  void _cambia([VoidCallback? cambio]) => setState(() {
    _faltaDelServidor = null;
    cambio?.call();
  });

  Iterable<(LoQueTieneDeUnArticulo, _Parte)> get _conCantidad sync* {
    for (final a in _tiene?.articulos ?? const <LoQueTieneDeUnArticulo>[]) {
      for (final p in _partes[a.renglonId] ?? const <_Parte>[]) {
        if (p.piezas > 0) yield (a, p);
      }
    }
  }

  String? get _falta {
    if (_personaId == null) return 'Elige de quién regresa.';
    final t = _tiene;
    if (t == null) return 'Espera a que se lea lo que tiene.';
    if (_dia == null) return 'Elige la fecha.';
    if (_dia!.diasDesde(_hoy) > 0) return 'Esa fecha todavía no llega.';
    if (_conCantidad.isEmpty) return 'Escribe cuánto regresa de algo.';

    for (final a in t.articulos) {
      final suma = (_partes[a.renglonId] ?? const <_Parte>[]).fold(0, (s, p) => s + p.piezas);
      if (suma > a.tiene) return 'De ${a.nombre} tiene ${a.tiene} y escribiste $suma.';
    }
    for (final (a, p) in _conCantidad) {
      if (p.como == ComoRegresa.usado && !a.seVuelveAEntregar) {
        return '${a.articulo} no se vuelve a entregar: va a lavandería, a reparación o se desecha.';
      }
      if (p.como == ComoRegresa.usado && p.bodegaId == null) return '${a.nombre}: elige la bodega a donde entra.';
      if (p.como == ComoRegresa.desecho && p.motivo.text.trim().isEmpty) {
        return '${a.nombre}: escribe por qué se desecha.';
      }
    }

    return null;
  }

  @override
  bool get listo => _falta == null;

  @override
  Future<void> mandar() async {
    final t = _tiene!;
    final hecho = await widget.donde.repositorio.recibir(widget.donde.empresaId, t.personaId, [
      for (final (a, p) in _conCantidad)
        (
          renglonId: a.renglonId,
          cantidad: p.piezas,
          como: p.como,
          bodegaId: p.como == ComoRegresa.usado ? p.bodegaId : null,
          lugar: p.como.saleFuera ? p.lugar.text : null,
          motivo: p.como == ComoRegresa.desecho ? p.motivo.text : null,
        ),
    ], dia: _dia!);

    if (!mounted) return;

    hecho.when(
      ok: (quedo) {
        final reemplazo = <ParaEntregar>[];
        if (_reemplazo) {
          final juntos = <String, ParaEntregar>{};
          for (final (a, p) in _conCantidad) {
            final k = '${a.articuloId}|${a.talla}';
            final antes = juntos[k];
            juntos[k] = (articuloId: a.articuloId, talla: a.talla, cantidad: (antes?.cantidad ?? 0) + p.piezas);
          }
          reemplazo.addAll(juntos.values);
        }
        cerrarCon((tiene: quedo, reemplazo: reemplazo));
      },
      failure:
          (f) => setState(() {
            guardando = false;
            _faltaDelServidor = MensajesHumanos.deMutacion(f);
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = _tiene;

    return cuadroDeDosLados(
      alAzul: _azul(),
      titulo: '¿Cómo regresa cada cosa?',
      boton: 'Recibir',
      sePuede: t != null && t.articulos.isNotEmpty,
      cuerpo: [
        if (widget.personaId == null)
          RisegSelect<String>(
            key: const Key('recibir-persona'),
            label: '¿De quién regresa? *',
            value: _personaId,
            hint: 'Elige a la persona',
            items: [
              for (final p in widget.personas)
                RisegSelectItem(value: p.id, label: '${p.nombre} · No. ${p.numero}', detalle: p.puesto),
            ],
            onChanged: (v) {
              _cambia(() {
                _personaId = v;
                _tiene = null;
              });
              _leer();
            },
          ),
        CampoDeFecha(
          key: const Key('recibir-dia'),
          etiqueta: 'Fecha *',
          dia: _dia,
          falta: conFaltas && _dia == null ? 'Elige la fecha.' : null,
          alElegir: (d) => _cambia(() => _dia = d),
        ),
        if (_leyendo) const LinearProgressIndicator(),
        if (_falloDeLoQueTiene case final f?)
          Text(
            'No se pudo leer lo que tiene. ${MensajesHumanos.deEmpresa(f)}',
            style: AppTypography.caption.copyWith(color: colors.error),
          ),
        if (t != null && t.articulos.isEmpty)
          const RisegEmptyState(
            icon: Icons.checkroom_outlined,
            title: 'No tiene nada que regresar',
            message: 'Lo que se le entregó ya regresó o era para él.',
          ),
        if (t != null)
          for (final a in t.articulos) _articulo(t, a),
        if (t != null && t.articulos.isNotEmpty)
          _Tarjeta(
            key: const Key('recibir-reemplazo'),
            titulo: '¿Le das reemplazo?',
            derecha: Segmentos(
              children: [
                Segmento(
                  key: const Key('recibir-reemplazo-si'),
                  texto: 'Sí',
                  marcado: _reemplazo,
                  alPulsar: () => _cambia(() => _reemplazo = true),
                ),
                Segmento(
                  key: const Key('recibir-reemplazo-no'),
                  texto: 'No',
                  marcado: !_reemplazo,
                  alPulsar: () => _cambia(() => _reemplazo = false),
                ),
              ],
            ),
            children: [
              Text(
                'abre «Entregar» con lo mismo y sale un resguardo nuevo',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        if ((conFaltas ? _falta : null) ?? _faltaDelServidor case final x?)
          Text(x, key: const Key('recibir-falta'), style: AppTypography.caption.copyWith(color: colors.error)),
        Text(
          'Lo usado nunca se mezcla con lo nuevo. Lo que se desecha sale con su motivo. Lo de lavandería o reparación '
          'espera su «Regresó» en Entregas.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
    );
  }

  Widget _articulo(LoQueTiene t, LoQueTieneDeUnArticulo a) {
    final partes = _partes[a.renglonId] ?? const <_Parte>[];
    final regresa = partes.fold(0, (s, p) => s + p.piezas);
    final llave = 'recibir-${a.renglonId}';

    return _Tarjeta(
      key: Key(llave),
      titulo: '${a.nombre} · ${a.estado == EstadoDePieza.usado ? 'usada' : 'nueva'}',
      derecha: Text(
        'tiene ${a.tiene} · regresa $regresa',
        style: AppTypography.caption.copyWith(color: context.colors.textMuted),
      ),
      children: [
        Text(
          '${a.entrega}${a.resguardo == null ? '' : ' · ${a.resguardo}'} · ${diaDeInventario(a.dia)}',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
        for (final (i, p) in partes.indexed) _parte(t, a, p, '$llave-$i'),
        if (regresa < a.tiene && partes.length < 4)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: Key('$llave-dividir'),
              onPressed: () => _cambia(() => _partes[a.renglonId] = [...partes, _Parte(como: ComoRegresa.desecho)]),
              icon: const Icon(Icons.call_split, size: 18),
              label: const Text('Parte regresa de otra forma'),
            ),
          ),
      ],
    );
  }

  Widget _parte(LoQueTiene t, LoQueTieneDeUnArticulo a, _Parte p, String llave) {
    final opciones = [
      for (final c in ComoRegresa.alRecibir)
        if (c != ComoRegresa.usado || a.seVuelveAEntregar) c,
    ];

    final lado = switch (p.como) {
      ComoRegresa.usado => RisegSelect<String>(
        key: Key('$llave-bodega'),
        label: 'Queda en · como usado',
        value: p.bodegaId,
        hint: 'Elige la bodega',
        items: [for (final b in t.bodegas) RisegSelectItem(value: b.id, label: b.nombre)],
        onChanged: (v) => _cambia(() => p.bodegaId = v),
      ),
      ComoRegresa.lavanderia => RisegTextField(
        key: Key('$llave-lugar'),
        label: 'Lavandería (opcional)',
        controller: p.lugar,
        inputFormatters: [LengthLimitingTextInputFormatter(120)],
        onChanged: (_) => _cambia(),
      ),
      ComoRegresa.reparacion => RisegTextField(
        key: Key('$llave-lugar'),
        label: 'Con quién y qué tiene (opcional)',
        controller: p.lugar,
        inputFormatters: [LengthLimitingTextInputFormatter(120)],
        onChanged: (_) => _cambia(),
      ),
      _ => RisegTextField(
        key: Key('$llave-motivo'),
        label: 'Por qué *',
        controller: p.motivo,
        inputFormatters: [LengthLimitingTextInputFormatter(300)],
        onChanged: (_) => _cambia(),
      ),
    };

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 80,
          child: RisegTextField(
            key: Key('$llave-cantidad'),
            label: 'Cuántas',
            controller: p.cantidad,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            onChanged: (_) => _cambia(),
          ),
        ),
        Segmentos(
          children: [
            for (final c in opciones)
              Segmento(
                key: Key('$llave-${c.codigo}'),
                texto: c.nombre,
                marcado: p.como == c,
                alPulsar:
                    () => _cambia(() {
                      p.como = c;
                      if (c == ComoRegresa.usado && p.bodegaId == null && t.bodegas.length == 1) {
                        p.bodegaId = t.bodegas.single.id;
                      }
                    }),
              ),
          ],
        ),
        SizedBox(width: 260, child: lado),
      ],
    );
  }

  List<Widget> _azul() {
    final t = _tiene;
    final regresa = _conCantidad.fold(0, (s, x) => s + x.$2.piezas);

    return [
      if (t != null) _Iniciales(t.nombre) else const IconoClaro(Icons.assignment_return_outlined),
      const SizedBox(height: AppSpacing.lg),
      const RotuloClaro('Recibir lo que regresa'),
      Text(t?.nombre ?? 'Elige a la persona', style: AppTypography.heading2.copyWith(color: Colors.white)),
      if (t != null) TextoClaro(['No. ${t.numero}', if (t.puesto case final w?) w].join(' · ')),
      const SizedBox(height: AppSpacing.lg),
      RenglonDelAzul('Tiene', t == null ? '—' : '${t.piezas} ${t.piezas == 1 ? 'pieza' : 'piezas'}'),
      if (t != null && t.resguardos.isNotEmpty)
        RenglonDelAzul(t.resguardos.length == 1 ? 'Resguardo' : 'Resguardos', t.resguardos.join(' · ')),
      RenglonDelAzul('Regresa hoy', regresa == 0 ? 'nada todavía' : (regresa == 1 ? '1 pieza' : '$regresa piezas')),
      const SizedBox(height: AppSpacing.lg),
      const VidrioDelAzul(
        titulo: 'Lo que regresa bien',
        valor: 'queda como usado',
        nota: 'aparte de lo nuevo, listo para volver a entregarse · lo de lavandería o reparación espera su «Regresó»',
      ),
    ];
  }
}

// ===========================================================================
// «Regresó» de lavandería o reparación
// ===========================================================================

class _Regreso extends StatefulWidget {
  const _Regreso({required this.donde, required this.fuera, required this.bodegas});

  final DondeInventario donde;
  final Fuera fuera;
  final List<Bodega> bodegas;

  @override
  State<_Regreso> createState() => _RegresoState();
}

class _RegresoState extends State<_Regreso> with DeclaraSuTrabajoSinGuardar<_Regreso>, CuadroQueGuarda<_Regreso> {
  final _hoy = DiaDeNegocio.hoy();
  late DiaDeNegocio? _dia = _hoy;
  ComoRegresa _como = ComoRegresa.usado;
  late String? _bodegaId =
      widget.bodegas.any((b) => b.id == widget.fuera.bodegaId)
          ? widget.fuera.bodegaId
          : (widget.bodegas.length == 1 ? widget.bodegas.single.id : null);
  final _motivo = TextEditingController();

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'regreso';

  @override
  String get queSePierde => 'el regreso';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  String? get _falta => switch (_como) {
    _ when _dia == null => 'Elige la fecha.',
    ComoRegresa.usado when _bodegaId == null => 'Elige a qué bodega entra.',
    ComoRegresa.desecho when _motivo.text.trim().isEmpty => 'Escribe por qué se desecha.',
    _ => null,
  };

  @override
  bool get listo => _falta == null;

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.regreso(
      widget.donde.empresaId,
      widget.fuera.parteId,
      dia: _dia!,
      como: _como,
      bodegaId: _como == ComoRegresa.usado ? _bodegaId : null,
      motivo: _como == ComoRegresa.desecho ? _motivo.text : null,
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fuera;
    final de = f.como == ComoRegresa.lavanderia ? 'lavandería' : 'reparación';

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.local_laundry_service_outlined),
        const SizedBox(height: AppSpacing.lg),
        RotuloClaro('Regresó de $de'),
        Text(f.que, style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro(
          [f.persona, f.entrega, 'salió ${diaDeInventario(f.desde)}', if (f.lugar case final w?) w].join(' · '),
        ),
      ],
      titulo: '¿Cómo regresó?',
      boton: 'Regresó',
      cuerpo: [
        Align(
          alignment: Alignment.centerLeft,
          child: Segmentos(
            children: [
              for (final c in const [ComoRegresa.usado, ComoRegresa.desecho])
                Segmento(
                  key: Key('regreso-${c.codigo}'),
                  texto: c.nombre,
                  marcado: _como == c,
                  alPulsar: () => setState(() => _como = c),
                ),
            ],
          ),
        ),
        EnFila([
          CampoDeFecha(
            key: const Key('regreso-dia'),
            etiqueta: 'Fecha *',
            dia: _dia,
            alElegir: (d) => setState(() => _dia = d),
          ),
          if (_como == ComoRegresa.usado)
            RisegSelect<String>(
              key: const Key('regreso-bodega'),
              label: 'Entra a · como usado *',
              value: _bodegaId,
              hint: 'Elige la bodega',
              items: [for (final b in widget.bodegas) RisegSelectItem(value: b.id, label: b.nombre)],
              onChanged: (v) => setState(() => _bodegaId = v),
            )
          else
            RisegTextField(
              key: const Key('regreso-motivo'),
              label: 'Por qué se desecha *',
              controller: _motivo,
              inputFormatters: [LengthLimitingTextInputFormatter(300)],
              onChanged: (_) => setState(() {}),
            ),
        ]),
        if (conFaltas ? _falta : null case final x?)
          Text(x, style: AppTypography.caption.copyWith(color: context.colors.error)),
      ],
    );
  }
}

// ===========================================================================
// Un paquete
// ===========================================================================

class _RenglonDePaquete {
  _RenglonDePaquete({this.articuloId, int cantidad = 1}) : cantidad = TextEditingController(text: '$cantidad');

  String? articuloId;
  final TextEditingController cantidad;

  int? get piezas => int.tryParse(cantidad.text.trim());
}

class _Paquete extends StatefulWidget {
  const _Paquete({required this.donde, required this.articulos, this.corrige});

  final DondeInventario donde;
  final List<ArticuloParaEntregar> articulos;
  final Paquete? corrige;

  @override
  State<_Paquete> createState() => _PaqueteState();
}

class _PaqueteState extends State<_Paquete> with DeclaraSuTrabajoSinGuardar<_Paquete>, CuadroQueGuarda<_Paquete> {
  late final _nombre = TextEditingController(text: widget.corrige?.nombre);
  late final List<_RenglonDePaquete> _renglones = switch (widget.corrige) {
    final p? => [for (final r in p.renglones) _RenglonDePaquete(articuloId: r.articuloId, cantidad: r.cantidad)],
    null => [_RenglonDePaquete()],
  };

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'paquete';

  @override
  String get queSePierde => 'el paquete';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _nombre.text.trim() != (widget.corrige?.nombre ?? '');

  @override
  void dispose() {
    _nombre.dispose();
    for (final r in _renglones) {
      r.cantidad.dispose();
    }
    super.dispose();
  }

  String? get _falta {
    if (_nombre.text.trim().isEmpty) return 'Escribe el nombre del paquete.';
    if (_renglones.isEmpty) return 'Agrega al menos un artículo.';
    for (final (i, r) in _renglones.indexed) {
      if (r.articuloId == null) return 'Renglón ${i + 1}: elige el artículo.';
      if ((r.piezas ?? 0) < 1) return 'Renglón ${i + 1}: escribe cuántos.';
      if (_renglones.take(i).any((x) => x.articuloId == r.articuloId)) return 'Renglón ${i + 1}: ese artículo ya está.';
    }

    return null;
  }

  @override
  bool get listo => _falta == null;

  @override
  Future<void> mandar() async {
    final p = widget.corrige;
    final hecho = await widget.donde.repositorio.guardarPaquete(
      widget.donde.empresaId,
      _nombre.text,
      [for (final r in _renglones) (articuloId: r.articuloId!, cantidad: r.piezas!)],
      id: p?.id,
      version: p?.version,
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    alAzul: [
      const IconoClaro(Icons.inventory_outlined),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(widget.corrige == null ? 'Nuevo paquete' : 'Corregir paquete'),
      Text(
        _nombre.text.trim().isEmpty ? 'Ponle nombre' : _nombre.text.trim(),
        style: AppTypography.heading2.copyWith(color: Colors.white),
      ),
      const TextoClaro('Lo que se entrega junto: la talla se elige al entregar'),
    ],
    titulo: 'El paquete',
    boton: widget.corrige == null ? 'Guardar paquete' : 'Guardar corrección',
    cuerpo: [
      RisegTextField(
        key: const Key('paquete-nombre'),
        label: 'Nombre *',
        hint: 'Ej. Uniforme de guardia completo',
        controller: _nombre,
        inputFormatters: [LengthLimitingTextInputFormatter(80)],
        onChanged: (_) => setState(() {}),
      ),
      for (final (i, r) in _renglones.indexed)
        Row(
          key: Key('paquete-renglon-$i'),
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: RisegSelect<String>(
                key: Key('paquete-renglon-$i-articulo'),
                label: 'Artículo',
                value: r.articuloId,
                hint: 'Elige',
                items: [
                  for (final a in widget.articulos) RisegSelectItem(value: a.id, label: a.nombre, detalle: a.categoria),
                ],
                onChanged: (v) => setState(() => r.articuloId = v),
              ),
            ),
            SizedBox(
              width: 100,
              child: RisegTextField(
                key: Key('paquete-renglon-$i-cantidad'),
                label: 'Cuántos',
                controller: r.cantidad,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (_renglones.length > 1)
              IconButton(
                tooltip: 'Quitar',
                icon: const Icon(Icons.close, size: 18),
                onPressed:
                    () => setState(() {
                      _renglones.remove(r);
                      r.cantidad.dispose();
                    }),
              ),
          ],
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('paquete-agregar'),
          onPressed: () => setState(() => _renglones.add(_RenglonDePaquete())),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Agregar artículo'),
        ),
      ),
      if (conFaltas ? _falta : null case final x?)
        Text(x, style: AppTypography.caption.copyWith(color: context.colors.error)),
    ],
  );
}

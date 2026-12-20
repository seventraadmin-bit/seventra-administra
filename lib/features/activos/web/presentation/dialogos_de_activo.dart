/// **Dar de alta, corregir, entregar, dar de baja y reactivar un activo** (9A), y en
/// [dialogos_de_servicio.dart] los gastos, el kilometraje, los vencimientos y el servicio (9B).
///
/// Las imágenes p9a-2, p9a-4 y p9a-11 son la referencia: a la izquierda, sobre el azul, **qué
/// es y cómo va a quedar**; a la derecha, lo que se captura.
///
/// 🚫 Nada se borra: la baja pide su motivo, y reactivar también.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/modelos/finanzas.dart';
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_captura.dart' show AvisoVerde;
import '../../../personal/web/presentation/piezas_de_descuento.dart'
    show CajaDeRenglones, RenglonDelAzul, VidrioDelAzul, encabezadoDelAzul;
import '../datos/activos_repositorio_http.dart';
import '../modelos/activo.dart';
import 'piezas_de_activo.dart';

part 'dialogos_de_servicio.dart';

Future<DetalleDeActivo?> mostrarNuevoActivo(BuildContext context, {required DondeActivo donde}) =>
    mostrarCuadro(context, _Activo(donde: donde));

Future<DetalleDeActivo?> mostrarCorregirActivo(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
}) => mostrarCuadro(context, _Activo(donde: donde, corrige: activo));

Future<DetalleDeActivo?> mostrarEntregarActivo(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
}) => mostrarCuadro(context, _Entregar(donde: donde, activo: activo));

Future<DetalleDeActivo?> mostrarBajaDeActivo(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
}) => mostrarCuadro(context, _Baja(donde: donde, activo: activo));

Future<DetalleDeActivo?> mostrarReactivarActivo(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
}) => mostrarCuadro(context, _Entregar(donde: donde, activo: activo, reactiva: true));

/// 9C · pone la línea en otro celular, o la deja sola (p9a-8, «Cambiar de celular»).
Future<DetalleDeActivo?> mostrarCambiarDeCelular(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
}) => mostrarCuadro(context, _Celular(donde: donde, activo: activo));

/// Los mismos topes que el motor.
List<TextInputFormatter> _hasta(int n) => [LengthLimitingTextInputFormatter(n)];

// ===========================================================================
// Lo común: el rechazo en su campo
// ===========================================================================

mixin _CuadroDeActivo<W extends StatefulWidget> on State<W>, DeclaraSuTrabajoSinGuardar<W>, CuadroQueGuarda<W> {
  DondeActivo get donde;

  /// Lo que el motor rechazó, **en su campo**: la llave es el `field` que devuelve.
  final delServidor = <String, String>{};

  /// Los campos que este cuadro pinta; un rechazo de otro se dice junto a los botones.
  Set<String> get camposConLugar;

  /// Lo que falta según la pantalla, por campo.
  Map<String, String> get faltas;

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

  Widget avisoDeLectura(Failure? f, VoidCallback reintentar) => switch (f) {
    null => const SizedBox.shrink(),
    final x => Row(
      children: [
        Expanded(
          child: Text(
            'No se pudo leer lo que se puede elegir. ${MensajesHumanos.deEmpresa(x)}',
            style: AppTypography.caption.copyWith(color: context.colors.error),
          ),
        ),
        TextButton(onPressed: reintentar, child: const Text('Intentar de nuevo')),
      ],
    ),
  };

  Widget segmentosDeCondicion(CondicionDeActivo? elegida, ValueChanged<CondicionDeActivo> alElegir, String llave) =>
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            for (final c in CondicionDeActivo.values)
              Segmento(
                key: Key('$llave-${c.codigo}'),
                texto: c.nombre,
                marcado: c == elegida,
                alPulsar: () => alElegir(c),
              ),
          ],
        ),
      );
}

// ===========================================================================
// Dónde queda: al dar de alta, al entregar y al reactivar
// ===========================================================================

mixin _EligeDonde<W extends StatefulWidget>
    on State<W>, DeclaraSuTrabajoSinGuardar<W>, CuadroQueGuarda<W>, _CuadroDeActivo<W> {
  final hoy = DiaDeNegocio.hoy();

  OpcionesDeEntrega? opciones;
  Failure? falloDeOpciones;

  DondeEsta elegido = DondeEsta.persona;
  String? personaId;
  String? servicioId;
  String? sucursalId;
  final lugar = TextEditingController();
  late DiaDeNegocio? dia = hoy;
  CondicionDeActivo? condicion;
  final loQueVa = TextEditingController();

  /// Nulo: lo que diga el tipo.
  bool? conResguardo;

  /// El tipo del activo que se entrega: decide si pide condición y resguardo.
  TipoDeActivo? get tipoQueSeEntrega;

  static const camposDeDonde = {
    'holder',
    'kind',
    'employeeId',
    'serviceId',
    'branchId',
    'place',
    'on',
    'condition',
    'conditionNote',
    'accessories',
  };

  Future<void> leerOpciones() async {
    setState(() => falloDeOpciones = null);

    final leidas = await donde.repositorio.aQuien(donde.empresaId);

    if (!mounted) return;

    setState(() => leidas.when(ok: (o) => opciones = o, failure: (f) => falloDeOpciones = f));
  }

  void disposeDonde() {
    lugar.dispose();
    loQueVa.dispose();
  }

  String get escritoDeDonde =>
      [elegido.codigo, personaId, servicioId, sucursalId, lugar.text, dia?.enTexto, condicion?.codigo, loQueVa.text, conResguardo]
          .join('|');

  PersonaParaEntregar? get persona => opciones?.personas.where((p) => p.id == personaId).firstOrNull;

  bool get sacaResguardo => elegido == DondeEsta.persona && (conResguardo ?? tipoQueSeEntrega?.pideResguardo ?? true);

  bool get pideCondicion => elegido == DondeEsta.persona && (tipoQueSeEntrega?.pideCondicion ?? false);

  Map<String, String> get faltasDeDonde {
    final f = <String, String>{};

    switch (elegido) {
      case DondeEsta.persona when personaId == null:
        f['employeeId'] = 'Elige a la persona.';
      case DondeEsta.servicio when servicioId == null:
        f['serviceId'] = 'Elige el servicio.';
      case DondeEsta.sucursal when sucursalId == null:
        f['branchId'] = 'Elige la sucursal o bodega.';
      case DondeEsta.fuera when lugar.text.trim().isEmpty:
        f['place'] = 'Escribe dónde está: el taller, por ejemplo.';
      default:
        break;
    }

    switch (dia) {
      case null:
        f['on'] = 'Elige la fecha.';
      case final d when d.diasDesde(hoy) > 0:
        f['on'] = 'Esa fecha todavía no llega.';
    }

    if (pideCondicion && condicion == null) f['condition'] = 'Este tipo pide la condición al entregarlo.';

    return f;
  }

  Entrega entrega({List<OtroBien> otros = const []}) => Entrega(
    donde: elegido,
    empleadoId: personaId,
    servicioId: servicioId,
    sucursalId: sucursalId,
    lugar: lugar.text,
    dia: dia,
    condicion: condicion,
    loQueVa: loQueVa.text,
    conResguardo: elegido == DondeEsta.persona ? sacaResguardo : null,
    otros: otros,
  );

  String get comoQueda => switch (elegido) {
    DondeEsta.persona => persona?.nombre ?? 'la persona que elijas',
    DondeEsta.servicio =>
      opciones?.servicios.where((s) => s.id == servicioId).firstOrNull?.nombre ?? 'el servicio que elijas',
    DondeEsta.sucursal =>
      opciones?.sucursales.where((s) => s.id == sucursalId).firstOrNull?.nombre ?? 'la sucursal que elijas',
    DondeEsta.fuera => lugar.text.trim().isEmpty ? 'fuera de la empresa' : lugar.text.trim(),
  };

  /// «Una persona / Un servicio / Bodega o sucursal / Fuera», y lo que pide cada uno.
  List<Widget> camposDonde({required String llave, List<Widget> antesDelResguardo = const []}) {
    final o = opciones;

    return [
      avisoDeLectura(falloDeOpciones, leerOpciones),
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            for (final d in DondeEsta.values)
              Segmento(
                key: Key('$llave-donde-${d.codigo}'),
                texto: d.nombre,
                marcado: d == elegido,
                alPulsar: () => cambia(camposDeDonde, () => elegido = d),
              ),
          ],
        ),
      ),
      error(falta('kind') ?? delServidor['holder']),
      switch (elegido) {
        DondeEsta.persona => RisegSelect<String>(
          key: Key('$llave-persona'),
          label: 'Persona',
          value: persona?.id,
          hint: o == null ? 'Leyendo…' : 'Elige a quién',
          errorText: falta('employeeId'),
          enabled: o != null,
          items: [
            for (final p in o?.personas ?? const <PersonaParaEntregar>[])
              RisegSelectItem(value: p.id, label: [p.enPantalla, if (p.puesto case final x?) x].join(' · ')),
          ],
          onChanged: (v) => cambia(['employeeId', 'holder'], () => personaId = v),
        ),
        DondeEsta.servicio => RisegSelect<String>(
          key: Key('$llave-servicio'),
          label: 'Servicio',
          value: servicioId,
          hint: o == null ? 'Leyendo…' : 'Elige el servicio',
          errorText: falta('serviceId'),
          enabled: o != null,
          items: [
            for (final s in o?.servicios ?? const <LugarParaEntregar>[])
              RisegSelectItem(value: s.id, label: s.enPantalla),
          ],
          onChanged: (v) => cambia(['serviceId', 'holder'], () => servicioId = v),
        ),
        DondeEsta.sucursal => RisegSelect<String>(
          key: Key('$llave-sucursal'),
          label: 'Sucursal o bodega',
          value: sucursalId,
          hint: o == null ? 'Leyendo…' : 'Elige dónde queda',
          errorText: falta('branchId'),
          enabled: o != null,
          items: [
            for (final s in o?.sucursales ?? const <LugarParaEntregar>[])
              RisegSelectItem(value: s.id, label: s.enPantalla),
          ],
          onChanged: (v) => cambia(['branchId', 'holder'], () => sucursalId = v),
        ),
        DondeEsta.fuera => RisegTextField(
          key: Key('$llave-lugar'),
          label: 'Dónde está',
          hint: 'Ej. Taller Hernández',
          controller: lugar,
          errorText: falta('place'),
          inputFormatters: _hasta(120),
          onChanged: (_) => cambia(['place', 'holder']),
        ),
      },
      if (o != null && elegido == DondeEsta.servicio && o.servicios.isEmpty)
        ayuda('No hay servicios vigentes.', icono: Icons.info_outline),
      if (o != null && elegido == DondeEsta.sucursal && o.sucursales.isEmpty)
        ayuda('No hay sucursales activas: dalas de alta en Organización.', icono: Icons.info_outline),
      CampoDeFecha(
        key: Key('$llave-dia'),
        etiqueta: elegido == DondeEsta.persona ? 'Se le entrega el' : 'Desde el',
        dia: dia,
        falta: falta('on'),
        alElegir: (d) => cambia(['on'], () => dia = d),
      ),
      etiqueta(pideCondicion ? 'Condición *' : 'Condición'),
      segmentosDeCondicion(condicion, (c) => cambia(['condition'], () => condicion = c), '$llave-condicion'),
      error(falta('condition')),
      RisegTextField(
        key: Key('$llave-lo-que-va'),
        label: 'Lo que va con él (opcional)',
        hint: 'Ej. cargador, funda y mochila',
        controller: loQueVa,
        errorText: falta('accessories'),
        inputFormatters: _hasta(300),
        onChanged: (_) => cambia(['accessories']),
      ),
      ...antesDelResguardo,
      if (elegido == DondeEsta.persona)
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Sacar resguardo para firmar', style: AppTypography.bodyStrong),
                  Text(
                    'con el logotipo de tu empresa',
                    style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                  ),
                ],
              ),
            ),
            Segmentos(
              children: [
                Segmento(
                  key: Key('$llave-resguardo-si'),
                  texto: 'Sí',
                  marcado: sacaResguardo,
                  alPulsar: () => cambia([], () => conResguardo = true),
                ),
                Segmento(
                  key: Key('$llave-resguardo-no'),
                  texto: 'No',
                  marcado: !sacaResguardo,
                  alPulsar: () => cambia([], () => conResguardo = false),
                ),
              ],
            ),
          ],
        ),
      if (persona case final p? when elegido == DondeEsta.persona && p.cuantos > 0)
        ayuda(
          '${p.nombre.split(' ').first} ya tiene ${cuantosDe(p.cuantos, 'activo', 'activos')} a cargo.',
          icono: Icons.info_outline,
        ),
    ];
  }

  /// El vidrio del azul: «Al guardar sale su resguardo».
  Widget vidrioDelResguardo() => sacaResguardo
      ? const VidrioDelAzul(
          titulo: 'Al guardar',
          valor: 'sale su resguardo',
          nota: 'para imprimir y firmar · después subes la foto firmada',
        )
      : VidrioDelAzul(titulo: 'Queda en', valor: comoQueda, nota: 'sin resguardo');
}

// ===========================================================================
// Dar de alta y corregir
// ===========================================================================

class _Activo extends StatefulWidget {
  const _Activo({required this.donde, this.corrige});

  final DondeActivo donde;
  final DetalleDeActivo? corrige;

  @override
  State<_Activo> createState() => _ActivoState();
}

class _ActivoState extends State<_Activo>
    with DeclaraSuTrabajoSinGuardar<_Activo>, CuadroQueGuarda<_Activo>, _CuadroDeActivo<_Activo>, _EligeDonde<_Activo> {
  DetalleDeActivo? get _antes => widget.corrige;
  bool get _corrige => _antes != null;

  List<TipoDeActivo>? _tipos;
  Failure? _falloDeTipos;

  late String? _tipoId = _antes?.tipo.id;
  late final _nombre = TextEditingController(text: _antes?.nombre);
  late final _marca = TextEditingController(text: _antes?.marca);
  late final _modelo = TextEditingController(text: _antes?.modelo);
  late final _serie = TextEditingController(text: _antes?.serie);
  late final _placas = TextEditingController(text: _antes?.placas);
  late final _talla = TextEditingController(text: _antes?.talla);
  late final _costo = TextEditingController(
    text: switch (_antes?.costoMenores) {
      final c? => textoDeMenores(c),
      null => '',
    },
  );
  late DiaDeNegocio? _compra = _antes?.compra;
  late final _proveedor = TextEditingController(text: _antes?.proveedor);
  late final _notas = TextEditingController(text: _antes?.notas);
  final _propios = <String, TextEditingController>{};
  final _motivo = TextEditingController();

  // 9C · la línea (p9a-8).
  LineaDeActivo? get _lineaAntes => _antes?.linea;
  late PlanDeLinea _plan = _lineaAntes?.plan ?? PlanDeLinea.prepago;
  late final _numero = TextEditingController(text: _lineaAntes?.numero);
  late final _compania = TextEditingController(text: _lineaAntes?.compania);
  late final _chip = TextEditingController(text: _lineaAntes?.chip);
  late final _paquete = TextEditingController(
    text: switch (_lineaAntes?.paqueteMenores) {
      final c? => textoDeMenores(c),
      null => '',
    },
  );
  late final _cadaDias = TextEditingController(text: _lineaAntes?.cadaDias?.toString());
  late final _renta = TextEditingController(
    text: switch (_lineaAntes?.rentaMenores) {
      final c? => textoDeMenores(c),
      null => '',
    },
  );
  late final _corte = TextEditingController(text: _lineaAntes?.diaDeCorte?.toString());

  /// Sólo al darla de alta: el celular en que va. Nulo: va sola, y se dice dónde queda.
  String? _celularId;
  List<ActivoEnLista>? _celulares;

  bool get _esLinea => _tipo?.familia == FamiliaDeActivo.linea;
  bool get _vaEnCelular => !_corrige && _esLinea && _celularId != null;

  late final String _alAbrir;

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'activo';

  @override
  TipoDeActivo? get tipoQueSeEntrega => _tipo;

  TipoDeActivo? get _tipo => _tipos?.where((t) => t.id == _tipoId).firstOrNull ?? _antes?.tipo;

  @override
  Set<String> get camposConLugar => {
    'typeId',
    'name',
    'brand',
    'model',
    'serialNumber',
    'plates',
    'size',
    'costMinor',
    'purchasedOn',
    'supplier',
    'customValues',
    'notes',
    'reason',
    'line.number',
    'line.carrier',
    'line.iccid',
    'line.plan',
    'line.packageMinor',
    'line.packageEveryDays',
    'line.rentMinor',
    'line.cutDay',
    'phoneId',
    if (!_corrige) ..._EligeDonde.camposDeDonde,
  };

  String get _escrito => [
    _tipoId,
    for (final c in [_nombre, _marca, _modelo, _serie, _placas, _talla, _costo, _proveedor, _notas]) c.text,
    _compra?.enTexto,
    for (final e in _propios.entries) '${e.key}=${e.value.text}',
    if (_esLinea) ...[_plan.codigo, for (final c in _deLinea) c.text, _celularId],
    if (!_corrige) escritoDeDonde,
  ].join('|');

  List<TextEditingController> get _deLinea => [_numero, _compania, _chip, _paquete, _cadaDias, _renta, _corte];

  @override
  String get queSePierde => _corrige ? 'la corrección de ${_antes!.folio}' : 'el activo que estabas dando de alta';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_escrito != _alAbrir || _motivo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    for (final c in _antes?.tipo.campos ?? const <CampoPropio>[]) {
      if (c.id case final id?) _propios[id] = TextEditingController(text: _antes!.valoresPropios[id]);
    }
    _alAbrir = _escrito;
    _leerTipos();
    if (!_corrige) {
      leerOpciones();
      _leerCelulares();
    }
  }

  /// 9C: los celulares vigentes, para elegir en cuál va la línea.
  Future<void> _leerCelulares() async {
    final leidos = await donde.repositorio.lista(donde.empresaId);

    if (!mounted) return;

    setState(
      () => _celulares = leidos.when(
        ok: (l) => [for (final a in l.activos) if (a.familia == FamiliaDeActivo.celular) a],
        failure: (_) => const [],
      ),
    );
  }

  Future<void> _leerTipos() async {
    setState(() => _falloDeTipos = null);

    final leidos = await donde.repositorio.tipos(donde.empresaId);

    if (!mounted) return;

    setState(() => leidos.when(ok: (t) => _tipos = t, failure: (f) => _falloDeTipos = f));
  }

  @override
  void dispose() {
    for (final c in [_nombre, _marca, _modelo, _serie, _placas, _talla, _costo, _proveedor, _notas, _motivo, ..._deLinea]) {
      c.dispose();
    }
    for (final c in _propios.values) {
      c.dispose();
    }
    disposeDonde();
    super.dispose();
  }

  TextEditingController _propio(String id) => _propios.putIfAbsent(id, TextEditingController.new);

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};

    if (_tipoId == null) f['typeId'] = 'Elige el tipo.';
    if (_nombre.text.trim().isEmpty) f['name'] = 'Escribe qué es.';
    if (_costo.text.trim().isNotEmpty && menoresDeTexto(_costo.text) == null) f['costMinor'] = 'Escribe el costo.';
    if (_compra case final c? when c.diasDesde(hoy) > 0) f['purchasedOn'] = 'Esa fecha todavía no llega.';

    for (final c in _tipo?.campos ?? const <CampoPropio>[]) {
      final texto = c.id == null ? '' : _propio(c.id!).text.trim();
      if (texto.isEmpty) continue;
      if (c.clase == ClaseDeCampo.numero && num.tryParse(texto.replaceAll(',', '')) == null) {
        f['customValues'] = '«${c.etiqueta}» es un número.';
      }
    }

    if (_esLinea) {
      final digitos = _numero.text.replaceAll(RegExp(r'[^0-9]'), '').length;
      if (_numero.text.trim().isEmpty) {
        f['line.number'] = 'Escribe el número de la línea.';
      } else if (digitos < 7 || digitos > 15) {
        f['line.number'] = 'Revisa el número: van de 7 a 15 dígitos.';
      }

      if (_plan == PlanDeLinea.prepago) {
        if (_paquete.text.trim().isNotEmpty && menoresDeTexto(_paquete.text) == null) f['line.packageMinor'] = 'Escribe cuánto es el paquete.';
        if (_cadaDias.text.trim().isNotEmpty && !_entre(_cadaDias.text, 1, 365)) f['line.packageEveryDays'] = 'De 1 a 365 días.';
      } else {
        if (_renta.text.trim().isNotEmpty && menoresDeTexto(_renta.text) == null) f['line.rentMinor'] = 'Escribe cuánto es la renta.';
        if (_corte.text.trim().isNotEmpty && !_entre(_corte.text, 1, 31)) f['line.cutDay'] = 'Del 1 al 31.';
      }
    }

    if (_corrige) {
      if (_motivo.text.trim().isEmpty) f['reason'] = 'Escribe por qué lo corriges.';
    } else if (!_vaEnCelular) {
      f.addAll(faltasDeDonde);
    }

    return f;
  }

  @override
  bool get listo => faltas.isEmpty;

  static bool _entre(String texto, int de, int a) => switch (int.tryParse(texto.trim())) {
    final n? => n >= de && n <= a,
    null => false,
  };

  LineaPorGuardar? get _linea => _esLinea
      ? LineaPorGuardar(
          numero: _numero.text,
          plan: _plan,
          compania: _compania.text,
          chip: _chip.text,
          paqueteMenores: menoresDeTexto(_paquete.text),
          cadaDias: int.tryParse(_cadaDias.text.trim()),
          rentaMenores: menoresDeTexto(_renta.text),
          diaDeCorte: int.tryParse(_corte.text.trim()),
          celularId: _corrige ? null : _celularId,
        )
      : null;

  FichaDeActivo get _ficha {
    final t = _tipo;

    return FichaDeActivo(
      tipoId: _tipoId!,
      nombre: _nombre.text,
      marca: _marca.text,
      modelo: _modelo.text,
      serie: _serie.text,
      placas: t?.llevaPlacas ?? false ? _placas.text : null,
      talla: t?.llevaTalla ?? false ? _talla.text : null,
      costoMenores: menoresDeTexto(_costo.text),
      compra: _compra,
      proveedor: _proveedor.text,
      valoresPropios: {
        for (final c in t?.campos ?? const <CampoPropio>[])
          if (c.id case final id?) id: _propio(id).text,
      },
      notas: _notas.text,
      linea: _linea,
    );
  }

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (donde.repositorio, donde.empresaId);
    final hecho = switch (_antes) {
      final a? => await repositorio.corregir(empresaId, a.id, _ficha, version: a.version, motivo: _motivo.text),
      null => await repositorio.registrar(empresaId, _ficha, _vaEnCelular ? null : entrega()),
    };

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final t = _tipo;
    final tipos = _tipos;

    return cuadroDeDosLados(
      alAzul: _azul(),
      titulo: _corrige ? 'Corregir ${_antes!.folio}' : '¿Qué das de alta?',
      boton: _corrige ? 'Guardar corrección' : 'Dar de alta',
      sePuede: tipos != null && (_corrige || opciones != null),
      cuerpo: [
        avisoDeLectura(_falloDeTipos, _leerTipos),
        if (tipos != null && tipos.isEmpty)
          ayuda('Todavía no hay tipos: agrégalos en la pestaña «Tipos».', icono: Icons.info_outline),
        RisegSelect<String>(
          key: const Key('activo-tipo'),
          label: 'Tipo',
          value: t?.id,
          hint: tipos == null ? 'Leyendo…' : 'Elige el tipo',
          errorText: falta('typeId'),
          enabled: tipos != null,
          items: [
            for (final x in tipos ?? const <TipoDeActivo>[]) RisegSelectItem(value: x.id, label: x.nombre),
            if (_antes?.tipo case final a? when !(tipos ?? const []).any((x) => x.id == a.id))
              RisegSelectItem(value: a.id, label: a.nombre),
          ],
          onChanged: (v) => cambia(['typeId', 'customValues'], () => _tipoId = v),
        ),
        if (_esLinea) ..._camposDeLinea(),
        RisegTextField(
          key: const Key('activo-nombre'),
          label: 'Qué es',
          hint: 'Ej. Nissan NP300 2022 · Laptop Dell Latitude 5440',
          controller: _nombre,
          errorText: falta('name'),
          inputFormatters: _hasta(120),
          onChanged: (_) => cambia(['name']),
        ),
        EnFila([
          RisegTextField(
            key: const Key('activo-marca'),
            label: 'Marca',
            controller: _marca,
            errorText: falta('brand'),
            inputFormatters: _hasta(80),
            onChanged: (_) => cambia(['brand']),
          ),
          RisegTextField(
            key: const Key('activo-modelo'),
            label: 'Modelo',
            controller: _modelo,
            errorText: falta('model'),
            inputFormatters: _hasta(80),
            onChanged: (_) => cambia(['model']),
          ),
        ]),
        EnFila([
          RisegTextField(
            key: const Key('activo-serie'),
            label: 'Número de serie',
            controller: _serie,
            errorText: falta('serialNumber'),
            inputFormatters: _hasta(80),
            onChanged: (_) => cambia(['serialNumber']),
          ),
          if (t?.llevaPlacas ?? false)
            RisegTextField(
              key: const Key('activo-placas'),
              label: 'Placas',
              controller: _placas,
              errorText: falta('plates'),
              inputFormatters: _hasta(20),
              onChanged: (_) => cambia(['plates']),
            ),
          if (t?.llevaTalla ?? false)
            RisegTextField(
              key: const Key('activo-talla'),
              label: 'Talla',
              controller: _talla,
              errorText: falta('size'),
              inputFormatters: _hasta(20),
              onChanged: (_) => cambia(['size']),
            ),
        ]),
        for (final c in t?.campos ?? const <CampoPropio>[])
          if (c.id case final id?)
            c.clase == ClaseDeCampo.fecha
                ? CampoDeFecha(
                    key: Key('activo-propio-$id'),
                    etiqueta: c.etiqueta,
                    dia: DiaDeNegocio.deTexto(_propio(id).text),
                    puedeSerFuturo: true,
                    alElegir: (d) => cambia(['customValues'], () => _propio(id).text = d.enTexto),
                    alLimpiar: () => cambia(['customValues'], () => _propio(id).clear()),
                  )
                : RisegTextField(
                    key: Key('activo-propio-$id'),
                    label: c.etiqueta,
                    controller: _propio(id),
                    keyboardType: c.clase == ClaseDeCampo.numero ? TextInputType.number : null,
                    inputFormatters: _hasta(120),
                    onChanged: (_) => cambia(['customValues']),
                  ),
        error(falta('customValues')),
        EnFila([
          CampoDeImporte(
            key: const Key('activo-costo'),
            etiqueta: 'Costo (opcional)',
            campo: _costo,
            falta: falta('costMinor'),
            alCambiar: () => cambia(['costMinor']),
          ),
          CampoDeFecha(
            key: const Key('activo-compra'),
            etiqueta: 'Se compró el (opcional)',
            dia: _compra,
            falta: falta('purchasedOn'),
            alElegir: (d) => cambia(['purchasedOn'], () => _compra = d),
            alLimpiar: () => cambia(['purchasedOn'], () => _compra = null),
          ),
        ]),
        RisegTextField(
          key: const Key('activo-proveedor'),
          label: 'Proveedor (opcional)',
          controller: _proveedor,
          errorText: falta('supplier'),
          inputFormatters: _hasta(120),
          onChanged: (_) => cambia(['supplier']),
        ),
        RisegTextField(
          key: const Key('activo-notas'),
          label: 'Notas (opcional)',
          controller: _notas,
          errorText: falta('notes'),
          maxLines: 2,
          inputFormatters: _hasta(500),
          onChanged: (_) => cambia(['notes']),
        ),
        if (_corrige)
          RisegTextField(
            key: const Key('activo-motivo'),
            label: 'Por qué lo corriges',
            controller: _motivo,
            errorText: falta('reason'),
            helperText: falta('reason') == null ? 'Queda en el historial con lo de antes y lo de después.' : null,
            maxLines: 2,
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => cambia(['reason']),
          )
        else if (_vaEnCelular)
          ayuda('Queda con quien tenga el celular, y lo sigue a donde vaya.', icono: Icons.info_outline)
        else ...[
          const SizedBox(height: AppSpacing.sm),
          const Text('¿Dónde queda?', style: AppTypography.heading3),
          ...camposDonde(llave: 'activo'),
        ],
      ],
    );
  }

  /// 9C: número, compañía, chip, el plan y, al darla de alta, el celular en que va.
  List<Widget> _camposDeLinea() {
    final celulares = _celulares;

    return [
      EnFila([
        RisegTextField(
          key: const Key('linea-numero'),
          label: 'Número *',
          hint: 'Ej. 81 2345 6789',
          controller: _numero,
          errorText: falta('line.number'),
          keyboardType: TextInputType.phone,
          inputFormatters: _hasta(20),
          onChanged: (_) => cambia(['line.number']),
        ),
        RisegTextField(
          key: const Key('linea-compania'),
          label: 'Compañía',
          hint: 'Ej. Telcel',
          controller: _compania,
          errorText: falta('line.carrier'),
          inputFormatters: _hasta(40),
          onChanged: (_) => cambia(['line.carrier']),
        ),
      ]),
      RisegTextField(
        key: const Key('linea-chip'),
        label: 'Chip · ICCID (opcional)',
        controller: _chip,
        errorText: falta('line.iccid'),
        inputFormatters: _hasta(25),
        onChanged: (_) => cambia(['line.iccid']),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            for (final p in PlanDeLinea.values)
              Segmento(
                key: Key('linea-plan-${p.codigo}'),
                texto: p == PlanDeLinea.prepago ? 'Prepago' : 'De plan',
                marcado: p == _plan,
                alPulsar: () => cambia(['line.plan'], () => _plan = p),
              ),
          ],
        ),
      ),
      if (_plan == PlanDeLinea.prepago)
        EnFila([
          CampoDeImporte(
            key: const Key('linea-paquete'),
            etiqueta: 'Paquete (opcional)',
            campo: _paquete,
            falta: falta('line.packageMinor'),
            alCambiar: () => cambia(['line.packageMinor']),
          ),
          RisegTextField(
            key: const Key('linea-cada-dias'),
            label: 'Cada cuántos días',
            hint: 'Ej. 30',
            controller: _cadaDias,
            errorText: falta('line.packageEveryDays'),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, ..._hasta(3)],
            onChanged: (_) => cambia(['line.packageEveryDays']),
          ),
        ])
      else
        EnFila([
          CampoDeImporte(
            key: const Key('linea-renta'),
            etiqueta: 'Renta del mes (opcional)',
            campo: _renta,
            falta: falta('line.rentMinor'),
            alCambiar: () => cambia(['line.rentMinor']),
          ),
          RisegTextField(
            key: const Key('linea-corte'),
            label: 'Día de corte',
            hint: 'Del 1 al 31',
            controller: _corte,
            errorText: falta('line.cutDay'),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, ..._hasta(2)],
            onChanged: (_) => cambia(['line.cutDay']),
          ),
        ]),
      if (!_corrige)
        RisegSelect<String>(
          key: const Key('linea-celular'),
          label: '¿Va en un celular?',
          value: _celularId ?? '',
          hint: celulares == null ? 'Leyendo…' : 'Va sola',
          errorText: falta('phoneId'),
          enabled: celulares != null,
          items: [
            const RisegSelectItem(value: '', label: 'No: va sola'),
            for (final c in celulares ?? const <ActivoEnLista>[])
              RisegSelectItem(
                value: c.id,
                label: [c.folio, c.nombre, if (c.donde?.nombre case final n?) n].join(' · '),
              ),
          ],
          onChanged: (v) => cambia(['phoneId', 'holder'], () => _celularId = v == null || v.isEmpty ? null : v),
        ),
    ];
  }

  List<Widget> _azul() {
    final t = _tipo;
    final nombre = _nombre.text.trim();

    return [
      ...encabezadoDelAzul(
        t == null ? Icons.inventory_2_outlined : iconoDeFamilia(t.familia),
        _corrige ? 'Corregir' : 'Nuevo activo',
        nombre.isEmpty ? (t?.nombre ?? 'Elige el tipo y escribe qué es') : nombre,
        [
          if (_antes case final a?) a.folio else 'El folio sale al guardar',
          if (t != null) t.nombre,
        ].join(' · '),
      ),
      if (t != null && t.loQuePide.isNotEmpty) ...[
        TextoClaro('Este tipo pide: ${t.loQuePide.join(', ').toLowerCase()}.'),
        const SizedBox(height: AppSpacing.md),
      ],
      if (_vaEnCelular)
        VidrioDelAzul(
          titulo: 'Queda',
          valor: 'con el celular',
          nota: _celulares?.where((c) => c.id == _celularId).firstOrNull?.donde?.nombre ?? 'y lo sigue a donde vaya',
        )
      else if (!_corrige)
        vidrioDelResguardo(),
      if (_corrige)
        TextoClaro(
          _esLinea
              ? 'Dónde está y el celular no cambian aquí: para eso es «Cambiar de celular».'
              : 'Dónde está no cambia aquí: para eso es «Entregar».',
        ),
    ];
  }
}

// ===========================================================================
// Entregar y reactivar
// ===========================================================================

class _Entregar extends StatefulWidget {
  const _Entregar({required this.donde, required this.activo, this.reactiva = false});

  final DondeActivo donde;
  final DetalleDeActivo activo;
  final bool reactiva;

  @override
  State<_Entregar> createState() => _EntregarState();
}

class _EntregarState extends State<_Entregar>
    with
        DeclaraSuTrabajoSinGuardar<_Entregar>,
        CuadroQueGuarda<_Entregar>,
        _CuadroDeActivo<_Entregar>,
        _EligeDonde<_Entregar> {
  DetalleDeActivo get _a => widget.activo;
  bool get _reactiva => widget.reactiva;

  final _motivo = TextEditingController();

  /// Los otros que se pueden agregar al mismo resguardo.
  List<ActivoEnLista>? _otrosPosibles;
  final _otros = <({ActivoEnLista activo, CondicionDeActivo? condicion})>[];

  late final String _alAbrir;

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => _reactiva ? 'reactivar' : 'entregar';

  @override
  TipoDeActivo? get tipoQueSeEntrega => _a.tipo;

  @override
  Set<String> get camposConLugar => {..._EligeDonde.camposDeDonde, 'reason', 'also'};

  @override
  String get queSePierde => _reactiva ? 'la reactivación de ${_a.folio}' : 'la entrega de ${_a.folio}';

  String get _escrito => [escritoDeDonde, for (final o in _otros) '${o.activo.id}:${o.condicion?.codigo}'].join('|');

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_escrito != _alAbrir || _motivo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    leerOpciones();
    if (!_reactiva) _leerOtros();
  }

  Future<void> _leerOtros() async {
    final leida = await donde.repositorio.lista(donde.empresaId);

    if (!mounted) return;

    setState(
      () => _otrosPosibles = leida.when(
        ok: (l) => [for (final x in l.activos) if (x.id != _a.id) x],
        failure: (_) => const [],
      ),
    );
  }

  @override
  void dispose() {
    _motivo.dispose();
    disposeDonde();
    super.dispose();
  }

  @override
  Map<String, String> get faltas => {
    ...faltasDeDonde,
    if (_reactiva && _motivo.text.trim().isEmpty) 'reason': 'Escribe por qué se reactiva.',
  };

  @override
  bool get listo => faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (donde.repositorio, donde.empresaId);
    final hecho = _reactiva
        ? await repositorio.reactivar(empresaId, _a.id, entrega(), version: _a.version, motivo: _motivo.text)
        : await repositorio.entregar(
            empresaId,
            _a.id,
            entrega(
              otros: [
                for (final o in _otros) (activoId: o.activo.id, condicion: o.condicion, loQueVa: null),
              ],
            ),
            version: _a.version,
          );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    alAzul: _azul(),
    titulo: _reactiva ? '¿Por qué se reactiva y dónde queda?' : '¿A quién se le entrega?',
    boton: _reactiva ? 'Reactivar' : 'Entregar',
    sePuede: opciones != null,
    cuerpo: [
      if (_reactiva) ...[
        RisegTextField(
          key: const Key('reactivar-motivo'),
          label: 'Por qué se reactiva',
          controller: _motivo,
          errorText: falta('reason'),
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
          onChanged: (_) => cambia(['reason']),
        ),
        if (_a.baja?.venta case final v? when !v.cancelada)
          ayuda(
            'Su venta entró como ingreso ${v.folio}: al reactivarlo ese ingreso se cancela y el dinero sale '
            'de ${v.cuenta ?? 'su cuenta'}.',
            icono: Icons.info_outline,
          ),
      ],
      ...camposDonde(
        llave: llave,
        antesDelResguardo: [
          if (!_reactiva && elegido == DondeEsta.persona && sacaResguardo) _otrosBienes(),
        ],
      ),
    ],
  );

  Widget _otrosBienes() {
    final posibles = [
      for (final x in _otrosPosibles ?? const <ActivoEnLista>[])
        if (!_otros.any((o) => o.activo.id == x.id)) x,
    ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: context.colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          const Text('Otros bienes en el mismo resguardo', style: AppTypography.bodyStrong),
          for (final (i, o) in _otros.indexed)
            Row(
              key: Key('entregar-otro-${o.activo.folio}'),
              spacing: AppSpacing.sm,
              children: [
                Expanded(child: Text('${o.activo.folio} · ${o.activo.nombre}', style: AppTypography.body)),
                segmentosDeCondicion(
                  o.condicion,
                  (c) => cambia(['also'], () => _otros[i] = (activo: o.activo, condicion: c)),
                  'entregar-otro-${o.activo.folio}-condicion',
                ),
                IconButton(
                  tooltip: 'Quitar',
                  onPressed: () => cambia(['also'], () => _otros.removeAt(i)),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          RisegSelect<String>(
            key: const Key('entregar-agregar-otro'),
            label: 'Agregar otro bien',
            value: null,
            hint: _otrosPosibles == null ? 'Leyendo…' : 'Elige uno',
            enabled: posibles.isNotEmpty,
            items: [
              for (final x in posibles)
                RisegSelectItem(
                  value: x.id,
                  label: '${x.folio} · ${x.nombre}${x.donde == null ? '' : ' · hoy en ${x.donde!.nombre}'}',
                ),
            ],
            onChanged: (v) => cambia(['also'], () {
              final x = posibles.where((p) => p.id == v).firstOrNull;
              if (x != null) _otros.add((activo: x, condicion: null));
            }),
          ),
          error(delServidor['also']),
        ],
      ),
    );
  }

  List<Widget> _azul() {
    final hoyEn = _a.donde;

    return [
      ...encabezadoDelAzul(
        iconoDeFamilia(_a.tipo.familia),
        _reactiva ? 'Reactivar' : 'Entregar',
        _a.nombre,
        [_a.folio, _a.tipo.nombre, if (_a.serie case final s?) 'serie $s'].join(' · '),
      ),
      if (hoyEn != null) ...[
        RenglonDelAzul('Hoy está en', hoyEn.nombre),
        RenglonDelAzul('Desde', diaDeActivo(hoyEn.desde)),
        if (hoyEn.condicion case final c?) RenglonDelAzul('Condición', c.nombre),
      ] else if (_a.baja case final b?) ...[
        RenglonDelAzul('Se dio de baja', diaDeActivo(b.dia)),
        RenglonDelAzul('Motivo', b.motivo.nombre),
      ],
      const SizedBox(height: AppSpacing.md),
      vidrioDelResguardo(),
      if (_otros.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.sm),
        TextoClaro('Van ${_otros.length + 1} bienes en el mismo resguardo.'),
      ],
    ];
  }
}

// ===========================================================================
// Dar de baja
// ===========================================================================

class _Baja extends StatefulWidget {
  const _Baja({required this.donde, required this.activo});

  final DondeActivo donde;
  final DetalleDeActivo activo;

  @override
  State<_Baja> createState() => _BajaState();
}

class _BajaState extends State<_Baja> with DeclaraSuTrabajoSinGuardar<_Baja>, CuadroQueGuarda<_Baja>, _CuadroDeActivo<_Baja> {
  DetalleDeActivo get _a => widget.activo;

  final _hoy = DiaDeNegocio.hoy();
  MotivoDeBaja? _motivo;
  late DiaDeNegocio? _dia = _hoy;
  final _nota = TextEditingController();
  final _comprador = TextEditingController();
  final _importe = TextEditingController();
  String? _cuentaId;
  FormaDeCobro? _forma = FormaDeCobro.transferencia;
  List<CuentaFinanciera>? _cuentas;

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'baja';

  @override
  Set<String> get camposConLugar => const {'reason', 'on', 'note', 'buyer', 'saleAmountMinor', 'accountId', 'form'};

  @override
  String get queSePierde => 'la baja de ${_a.folio}';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (_motivo != null || [_nota, _comprador, _importe].any((c) => c.text.trim().isNotEmpty));

  @override
  void initState() {
    super.initState();
    _leerCuentas();
  }

  Future<void> _leerCuentas() async {
    final c = await donde.repositorio.cuentas(donde.empresaId);

    if (mounted) setState(() => _cuentas = c);
  }

  @override
  void dispose() {
    for (final c in [_nota, _comprador, _importe]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _vendido => _motivo == MotivoDeBaja.vendido;

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  bool get _conDinero => _vendido && _menores > 0;

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};

    if (_motivo == null) f['reason'] = 'Elige por qué se da de baja.';
    switch (_dia) {
      case null:
        f['on'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['on'] = 'Esa fecha todavía no llega.';
    }
    if (_motivo == MotivoDeBaja.otro && _nota.text.trim().isEmpty) f['note'] = 'Escribe por qué.';
    if (_vendido && _importe.text.trim().isNotEmpty && menoresDeTexto(_importe.text) == null) {
      f['saleAmountMinor'] = 'Escribe en cuánto se vendió.';
    }
    if (_conDinero) {
      if (_cuentaId == null) {
        f['accountId'] = (_cuentas?.isEmpty ?? false)
            ? 'No hay cuentas que puedas elegir: da de alta una en Finanzas.'
            : 'Elige a qué cuenta entra el dinero.';
      }
      if (_forma == null) f['form'] = 'Elige cómo pagó.';
    }

    return f;
  }

  @override
  bool get listo => faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final r = await donde.repositorio.darDeBaja(
      donde.empresaId,
      _a.id,
      BajaPorGuardar(
        motivo: _motivo!,
        dia: _dia!,
        nota: _nota.text,
        comprador: _comprador.text,
        importeMenores: _vendido ? menoresDeTexto(_importe.text) : null,
        cuentaId: _cuentaId,
        forma: _forma,
      ),
      version: _a.version,
    );

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final cuenta = _cuentas?.where((c) => c.id == _cuentaId).firstOrNull;

    return cuadroDeDosLados(
      titulo: '¿Por qué se da de baja?',
      boton: 'Dar de baja',
      destruye: true,
      alAzul: [
        ...encabezadoDelAzul(
          Icons.archive_outlined,
          'Dar de baja',
          _a.nombre,
          [_a.folio, _a.tipo.nombre].join(' · '),
        ),
        if (_a.donde case final d?) RenglonDelAzul('Hoy está en', d.nombre),
        if (_a.costoMenores case final c?) RenglonDelAzul('Costó', importeEnPantalla(c)),
        const SizedBox(height: AppSpacing.md),
        if (_conDinero)
          VidrioDelAzul(
            titulo: 'Entra a ${cuenta?.nombre ?? 'la cuenta que elijas'}',
            valor: importeEnPantalla(_menores),
            nota: 'como un ingreso en Finanzas',
          )
        else
          const VidrioDelAzul(titulo: 'Pasa a', valor: 'Dados de baja', nota: 'con su motivo · nada se borra'),
      ],
      cuerpo: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final m in MotivoDeBaja.values)
              Pastilla(
                key: Key('baja-motivo-${m.codigo}'),
                texto: m.nombre,
                elegida: m == _motivo,
                azul: true,
                alPulsar: () => cambia(['reason', 'buyer', 'saleAmountMinor', 'accountId', 'form'], () => _motivo = m),
              ),
          ],
        ),
        error(falta('reason')),
        CampoDeFecha(
          key: const Key('baja-dia'),
          etiqueta: _vendido ? 'Se vendió el' : 'Fecha',
          dia: _dia,
          falta: falta('on'),
          alElegir: (d) => cambia(['on'], () => _dia = d),
        ),
        if (_vendido) ...[
          RisegTextField(
            key: const Key('baja-comprador'),
            label: 'A quién se vendió (opcional)',
            controller: _comprador,
            errorText: falta('buyer'),
            inputFormatters: _hasta(120),
            onChanged: (_) => cambia(['buyer']),
          ),
          CampoDeImporte(
            key: const Key('baja-importe'),
            etiqueta: 'En cuánto (opcional)',
            campo: _importe,
            falta: falta('saleAmountMinor'),
            alCambiar: () => cambia(['saleAmountMinor']),
          ),
          // LA CUENTA Y CÓMO PAGÓ SALEN DESDE QUE SE ELIGE «SE VENDIÓ», no al escribir el importe.
          // En el navegador, lo que aparece mientras alguien escribe le quita el cursor al campo:
          // se escribía 250000 y quedaba 2 (lo cazó la ronda del 19-dic-2026). Sólo se piden si
          // hubo importe.
          if (_vendido) ...[
            RisegSelect<String>(
              key: const Key('baja-cuenta'),
              label: _conDinero ? 'Entra a la cuenta' : 'Entra a la cuenta (si hubo importe)',
              value: _cuentaId,
              hint: _cuentas == null ? 'Leyendo…' : 'Elige la cuenta',
              errorText: falta('accountId'),
              enabled: _cuentas != null,
              items: [
                for (final c in _cuentas ?? const <CuentaFinanciera>[])
                  RisegSelectItem(
                    value: c.id!,
                    label: [c.nombre, if (c.banco case final b?) b, if (c.ultimosCuatro case final u?) '•••• $u']
                        .join(' · '),
                  ),
              ],
              onChanged: (v) => cambia(['accountId'], () => _cuentaId = v),
            ),
            etiqueta('Cómo pagó'),
            Align(
              alignment: Alignment.centerLeft,
              child: Segmentos(
                children: [
                  for (final f in FormaDeCobro.values)
                    Segmento(
                      key: Key('baja-forma-${f.codigo}'),
                      texto: f.nombre,
                      marcado: f == _forma,
                      alPulsar: () => cambia(['form'], () => _forma = f),
                    ),
                ],
              ),
            ),
            error(falta('form')),
          ],
        ],
        RisegTextField(
          key: const Key('baja-nota'),
          label: _motivo == MotivoDeBaja.otro ? 'Por qué' : 'Nota (opcional)',
          controller: _nota,
          errorText: falta('note'),
          maxLines: 2,
          inputFormatters: _hasta(500),
          onChanged: (_) => cambia(['note']),
        ),
        CajaDeRenglones(
          titulo: 'Lo que pasa',
          renglones: [
            if (_a.donde case final d?) ('Deja de estar con ${d.nombre}', 'queda en su historial de quién lo ha tenido'),
            ('No se borra', 'pasa a «Dados de baja» con su motivo, quién y cuándo'),
            ('Si fue un error', 'se reactiva con su motivo${_conDinero ? ' y su ingreso se cancela' : ''}'),
          ],
        ),
      ],
    );
  }
}

// ===========================================================================
// 9C · Cambiar de celular
// ===========================================================================

class _Celular extends StatefulWidget {
  const _Celular({required this.donde, required this.activo});

  final DondeActivo donde;
  final DetalleDeActivo activo;

  @override
  State<_Celular> createState() => _CelularState();
}

class _CelularState extends State<_Celular>
    with DeclaraSuTrabajoSinGuardar<_Celular>, CuadroQueGuarda<_Celular>, _CuadroDeActivo<_Celular> {
  DetalleDeActivo get _a => widget.activo;
  String? get _antes => _a.linea?.celular?.id;

  /// Nulo: va sola.
  late String? _celularId = _antes;
  List<ActivoEnLista>? _celulares;

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'celular';

  @override
  Set<String> get camposConLugar => {'phoneId'};

  @override
  String get queSePierde => 'el cambio de celular de ${_a.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _celularId != _antes;

  @override
  Map<String, String> get faltas => {
    if (_celularId == _antes)
      'phoneId': _antes == null ? 'Ya va sola: elige un celular.' : 'Ya va en ese celular: elige otro, o que vaya sola.',
  };

  @override
  bool get listo => faltas.isEmpty;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final leida = await donde.repositorio.lista(donde.empresaId);

    if (!mounted) return;

    setState(
      () => _celulares = leida.when(
        ok: (l) => [for (final x in l.activos) if (x.familia == FamiliaDeActivo.celular) x],
        failure: (_) => const [],
      ),
    );
  }

  ActivoEnLista? get _elegido => _celulares?.where((c) => c.id == _celularId).firstOrNull;

  @override
  Future<void> mandar() async {
    final hecho = await donde.repositorio.cambiarDeCelular(donde.empresaId, _a.id, _celularId, version: _a.version);

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final celulares = _celulares;

    return cuadroDeDosLados(
      alAzul: [
        ...encabezadoDelAzul(
          Icons.sim_card_outlined,
          'Cambiar de celular',
          'Línea ${_a.linea?.numero ?? ''}',
          [_a.folio, if (_a.linea?.celular case final c?) 'hoy en ${c.folio} ${c.nombre}' else 'hoy va sola'].join(' · '),
        ),
        VidrioDelAzul(
          titulo: 'Queda',
          valor: switch (_elegido) {
            final c? => 'con ${c.donde?.nombre ?? c.folio}',
            null => _celularId == null ? 'donde está hoy' : '…',
          },
          nota: _celularId == null ? 'va sola: se entrega aparte' : 'sigue al celular a donde vaya',
        ),
      ],
      titulo: '¿En qué celular va?',
      boton: 'Guardar',
      sePuede: celulares != null,
      cuerpo: [
        RisegSelect<String>(
          key: const Key('celular-elegir'),
          label: 'Celular',
          value: _celularId ?? '',
          hint: celulares == null ? 'Leyendo…' : 'Elige uno',
          errorText: falta('phoneId'),
          enabled: celulares != null,
          items: [
            const RisegSelectItem(value: '', label: 'Ninguno: va sola'),
            // EL DE HOY SIEMPRE ESTÁ, AUNQUE LA LISTA NO HAYA LLEGADO O NO LO TRAIGA.
            if (_a.linea?.celular case final hoy? when !(celulares ?? const <ActivoEnLista>[]).any((c) => c.id == hoy.id))
              RisegSelectItem(value: hoy.id, label: '${hoy.folio} · ${hoy.nombre}'),
            for (final c in celulares ?? const <ActivoEnLista>[])
              RisegSelectItem(
                value: c.id,
                label: [c.folio, c.nombre, if (c.donde?.nombre case final n?) n].join(' · '),
              ),
          ],
          onChanged: (v) => cambia(['phoneId'], () => _celularId = v == null || v.isEmpty ? null : v),
        ),
        ayuda(
          'La línea queda con quien tenga el celular y lo sigue a donde vaya. Sola, se entrega aparte.',
          icono: Icons.info_outline,
        ),
      ],
    );
  }
}

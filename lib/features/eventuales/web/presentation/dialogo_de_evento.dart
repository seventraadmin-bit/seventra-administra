/// **Registrar y corregir un evento** (12A, g12-2 y g12-3), en dos pasos.
///
/// 1. **El evento**: qué, quién lo pide (un cliente o alguien de fuera), cuándo y dónde, y a nombre de quién se
///    factura.
/// 2. **Lo que se cobra**: las partidas, el IVA, cuándo se espera cobrar y, si ya pagó algo, el anticipo, que entra a
///    su cuenta como ingreso de Finanzas.
///
/// A la izquierda, sobre el azul, cómo va quedando.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/modelos/finanzas.dart';
import '../../../finanzas/web/modelos/pago.dart' show FormaDePago;
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_descuento.dart' show RenglonDelAzul, VidrioDelAzul;
import '../modelos/eventos.dart';
import 'piezas_de_eventos.dart';

/// [puedeCobrar]: sin `eventualesCobrar` no se ofrece el anticipo.
Future<DetalleDeEvento?> mostrarRegistrarEvento(
  BuildContext context, {
  required DondeEventos donde,
  required bool puedeCobrar,
}) => mostrarCuadro(context, _Evento(donde: donde, puedeCobrar: puedeCobrar));

Future<DetalleDeEvento?> mostrarCorregirEvento(
  BuildContext context, {
  required DondeEventos donde,
  required DetalleDeEvento evento,
}) => mostrarCuadro(context, _Evento(donde: donde, puedeCobrar: false, corrige: evento));

final _rfc = RegExp(r'^[A-ZÑ&]{3,4}[0-9]{6}[A-Z0-9]{3}$');
final _correo = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// «1,200.50» → 1200.5; nulo si no es un número.
double? _numero(String texto) => double.tryParse(texto.replaceAll(',', '').trim());

String _cantidadEnTexto(double c) => c == c.roundToDouble() ? '${c.round()}' : '$c';

/// Una partida, como se está capturando.
class _Partida {
  _Partida({String concepto = '', String cantidad = '1', String precio = ''})
    : concepto = TextEditingController(text: concepto),
      cantidad = TextEditingController(text: cantidad),
      precio = TextEditingController(text: precio);

  final TextEditingController concepto;
  final TextEditingController cantidad;
  final TextEditingController precio;

  double? get piezas => _numero(cantidad.text);
  int? get precioMenores => menoresDeTexto(precio.text);
  int get importe => ((piezas ?? 0) * (precioMenores ?? 0)).round();

  String get escrito => [concepto.text, cantidad.text, precio.text].join(',');

  PartidaPorGuardar get partida =>
      PartidaPorGuardar(concepto: concepto.text, cantidad: piezas ?? 0, precioMenores: precioMenores ?? 0);

  void dispose() {
    concepto.dispose();
    cantidad.dispose();
    precio.dispose();
  }
}

class _Evento extends StatefulWidget {
  const _Evento({required this.donde, required this.puedeCobrar, this.corrige});

  final DondeEventos donde;
  final bool puedeCobrar;
  final DetalleDeEvento? corrige;

  @override
  State<_Evento> createState() => _EventoState();
}

class _EventoState extends State<_Evento> with DeclaraSuTrabajoSinGuardar<_Evento>, CuadroQueGuarda<_Evento> {
  final _hoy = DiaDeNegocio.hoy();

  DetalleDeEvento? get _antes => widget.corrige;
  Evento? get _ev => _antes?.evento;
  bool get _corrige => _antes != null;

  /// Con factura vigente, lo que se cobra ya no cambia.
  bool get _cobroFijo => _ev?.conFactura ?? false;

  int _paso = 1;

  OpcionesDeEvento? _opciones;
  Failure? _falloDeOpciones;

  late final _nombre = TextEditingController(text: _ev?.nombre);
  late bool _deFuera = _ev?.quien.deFuera ?? false;
  late String? _clienteId = _ev?.quien.clienteId;
  late final _quien = TextEditingController(text: _ev?.quien.deFuera ?? true ? _ev?.quien.nombre : _ev?.quien.contacto);
  late final _telefono = TextEditingController(text: _ev?.quien.telefono);
  late final _correoDeQuien = TextEditingController(text: _ev?.quien.correo);

  late DiaDeNegocio? _diaInicia = _ev == null ? null : DiaDeNegocio.deFechaLocal(_ev!.inicia);
  late TimeOfDay? _horaInicia = _ev == null ? null : TimeOfDay.fromDateTime(_ev!.inicia);
  late DiaDeNegocio? _diaTermina = _ev == null ? null : DiaDeNegocio.deFechaLocal(_ev!.termina);
  late TimeOfDay? _horaTermina = _ev == null ? null : TimeOfDay.fromDateTime(_ev!.termina);

  late final _lugar = TextEditingController(text: _ev?.lugar);
  late final _direccion = TextEditingController(text: _antes?.direccion);
  late final _contactoEnElLugar = TextEditingController(text: _antes?.contactoEnElLugar);
  late final _telefonoDelLugar = TextEditingController(text: _antes?.telefonoDelLugar);
  late final _instrucciones = TextEditingController(text: _antes?.instrucciones);

  late bool _factura = _ev?.llevaFactura ?? false;

  /// Una razón social del cliente; nula si el receptor se captura aquí.
  late String? _razonId = _antes?.receptor?.razonSocialId;
  late final _receptor = TextEditingController(text: _antes?.receptor?.razonSocialId == null ? _antes?.receptor?.nombre : null);
  late final _rfcDelReceptor = TextEditingController(text: _antes?.receptor?.razonSocialId == null ? _antes?.receptor?.rfc : null);
  late String? _regimen = _antes?.receptor?.razonSocialId == null ? _antes?.receptor?.regimen : null;
  late final _codigoPostal = TextEditingController(
    text: _antes?.receptor?.razonSocialId == null ? _antes?.receptor?.codigoPostal : null,
  );

  late final List<_Partida> _partidas;
  late TratoDeIva _iva = _ev?.iva ?? TratoDeIva.masIva;
  late DiaDeNegocio? _seEspera = _ev?.seEspera;
  late final _nota = TextEditingController(text: _antes?.nota);

  bool _anticipo = false;
  final _cuanto = TextEditingController();
  String? _cuentaId;
  FormaDePago _forma = FormaDePago.transferencia;
  late DiaDeNegocio? _diaDelAnticipo = _hoy;
  final _referencia = TextEditingController();

  final _motivo = TextEditingController();

  /// Lo que el motor rechazó, **en su campo**.
  final _delServidor = <String, String>{};

  late final String _alAbrir;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'evento';

  static const _delPaso1 = {
    'name', 'clientId', 'requesterName', 'requesterPhone', 'requesterEmail', 'invoiceRequired', 'fiscalEntityId', //
    'receiverLegalName', 'receiverTaxId', 'receiverRegimeCode', 'receiverPostalCode', 'startsAt', 'endsAt', 'place',
    'address', 'siteContact', 'sitePhone', 'instructions',
  };
  static const _delPaso2 = {
    'taxTreatment', 'lines', 'expectedPaymentOn', 'notes', 'accountId', 'amountMinor', 'occurredOn', 'form', 'reason',
  };

  String get _escrito => [
    _nombre.text,
    _deFuera,
    _clienteId,
    _quien.text,
    _telefono.text,
    _correoDeQuien.text,
    _diaInicia?.enTexto,
    _horaInicia,
    _diaTermina?.enTexto,
    _horaTermina,
    _lugar.text,
    _direccion.text,
    _contactoEnElLugar.text,
    _telefonoDelLugar.text,
    _instrucciones.text,
    _factura,
    _razonId,
    _receptor.text,
    _rfcDelReceptor.text,
    _regimen,
    _codigoPostal.text,
    for (final p in _partidas) p.escrito,
    _iva.codigo,
    _seEspera?.enTexto,
    _nota.text,
    _anticipo,
    _cuanto.text,
    _cuentaId,
    _referencia.text,
  ].join('|');

  @override
  String get queSePierde => _corrige ? 'la corrección de ${_ev!.folio}' : 'el evento que estabas registrando';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_escrito != _alAbrir || _motivo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _partidas = switch (_antes) {
      final a? => [
        for (final p in a.partidas)
          _Partida(concepto: p.concepto, cantidad: _cantidadEnTexto(p.cantidad), precio: textoDeMenores(p.precioMenores)),
      ],
      null => [_Partida()],
    };
    _alAbrir = _escrito;
    _leerOpciones();
  }

  Future<void> _leerOpciones() async {
    setState(() => _falloDeOpciones = null);

    final leidas = await widget.donde.repositorio.opciones(widget.donde.empresaId);

    if (!mounted) return;

    setState(
      () => leidas.when(
        ok: (o) {
          _opciones = o;
          if (_cuentaId == null && o.cuentas.length == 1) _cuentaId = o.cuentas.single.id;
        },
        failure: (f) => _falloDeOpciones = f,
      ),
    );
  }

  @override
  void dispose() {
    for (final c in [
      _nombre, _quien, _telefono, _correoDeQuien, _lugar, _direccion, _contactoEnElLugar, _telefonoDelLugar, //
      _instrucciones, _receptor, _rfcDelReceptor, _codigoPostal, _nota, _cuanto, _referencia, _motivo,
    ]) {
      c.dispose();
    }
    for (final p in _partidas) {
      p.dispose();
    }
    super.dispose();
  }

  void _cambia(Iterable<String> llaves, [VoidCallback? cambio]) => setState(() {
    for (final l in llaves) {
      _delServidor.remove(l);
    }
    cambio?.call();
  });

  String? _falta(String llave) => _delServidor[llave] ?? (conFaltas ? _faltas[llave] : null);

  // =========================================================================
  // Las cuentas
  // =========================================================================

  ClienteParaEvento? get _cliente => _opciones?.clientes.where((c) => c.id == _clienteId).firstOrNull;
  CuentaFinanciera? get _cuenta => _opciones?.cuentas.where((c) => c.id == _cuentaId).firstOrNull;

  static DateTime? _junta(DiaDeNegocio? d, TimeOfDay? h) =>
      d == null || h == null ? null : DateTime(d.anio, d.mes, d.dia, h.hour, h.minute);

  DateTime? get _inicia => _junta(_diaInicia, _horaInicia);
  DateTime? get _termina => _junta(_diaTermina, _horaTermina);

  int get _suma => _partidas.fold(0, (s, p) => s + p.importe);
  ({int subtotal, int iva, int total}) get _cuenta3 => _iva.cuenta(_suma);
  int? get _anticipoMenores => _anticipo ? menoresDeTexto(_cuanto.text) : null;

  String? _faltaDe(_Partida p, int n) {
    String de(String que) => 'Partida $n: $que';

    if (p.concepto.text.trim().isEmpty) return de('escribe el concepto.');
    if (p.piezas == null || p.piezas! <= 0) return de('escribe la cantidad.');
    if (p.precioMenores == null) return de('escribe el precio.');
    return null;
  }

  Map<String, String> get _faltasDelPaso1 {
    final f = <String, String>{};

    if (_nombre.text.trim().isEmpty) f['name'] = 'Escribe el nombre del evento.';
    if (_deFuera && _quien.text.trim().isEmpty) f['requesterName'] = 'Escribe quién lo pide.';
    if (!_deFuera && _clienteId == null) f['clientId'] = 'Elige al cliente.';
    if (_correoDeQuien.text.trim() case final c when c.isNotEmpty && !_correo.hasMatch(c)) {
      f['requesterEmail'] = 'Ese correo no se ve bien.';
    }
    if (_inicia == null) f['startsAt'] = 'Elige el día y la hora en que empieza.';
    if (_termina == null) f['endsAt'] = 'Elige el día y la hora en que termina.';
    if ((_inicia, _termina) case (final i?, final t?)) {
      if (!t.isAfter(i)) f['endsAt'] = 'Debe terminar después de empezar.';
      if (t.difference(i).inDays > 31) f['endsAt'] = 'Un evento dura hasta 31 días.';
    }
    if (_lugar.text.trim().isEmpty) f['place'] = 'Escribe el lugar.';

    if (_factura && _razonId == null) {
      if (_receptor.text.trim().isEmpty) f['receiverLegalName'] = 'Escribe la razón social.';
      if (!_rfc.hasMatch(_rfcDelReceptor.text.trim().toUpperCase())) f['receiverTaxId'] = 'El RFC lleva 12 o 13 letras y números.';
      if (_regimen == null) f['receiverRegimeCode'] = 'Elige el régimen fiscal.';
      if (!RegExp(r'^\d{5}$').hasMatch(_codigoPostal.text.trim())) f['receiverPostalCode'] = 'El código postal lleva 5 números.';
    }

    return f;
  }

  Map<String, String> get _faltas {
    final f = {..._faltasDelPaso1};

    for (final (i, p) in _partidas.indexed) {
      if (_faltaDe(p, i + 1) case final x?) {
        f['lines'] = x;
        break;
      }
    }
    if (_partidas.isEmpty) f['lines'] = 'Agrega lo que se cobra.';
    if (f['lines'] == null && _cuenta3.total <= 0) f['lines'] = 'El total debe ser mayor que cero.';
    if (_corrige && _cuenta3.total < _ev!.cobradoMenores) {
      f['lines'] = 'Ya se cobraron ${importeEnPantalla(_ev!.cobradoMenores)}: el total no puede ser menor.';
    }

    if (_anticipo) {
      switch (_anticipoMenores) {
        case null || <= 0:
          f['amountMinor'] = 'Escribe cuánto pagó.';
        case final a when a > _cuenta3.total:
          f['amountMinor'] = 'Es más que el total (${importeEnPantalla(_cuenta3.total)}).';
      }
      if (_cuentaId == null) f['accountId'] = 'Elige a qué cuenta entró.';
      switch (_diaDelAnticipo) {
        case null:
          f['occurredOn'] = 'Elige la fecha.';
        case final d when d.diasDesde(_hoy) > 0:
          f['occurredOn'] = 'Esa fecha todavía no llega.';
      }
      if (siEsAntesDeEmpezar(_cuenta, _diaDelAnticipo) case final x?) f['occurredOn'] = x;
    }

    return f;
  }

  @override
  bool get listo => _paso == 1 ? _faltasDelPaso1.isEmpty : _faltas.isEmpty;

  EventoPorGuardar get _evento => EventoPorGuardar(
    nombre: _nombre.text,
    clienteId: _deFuera ? null : _clienteId,
    quienLoPide: _quien.text,
    telefono: _telefono.text,
    correo: _correoDeQuien.text,
    llevaFactura: _factura,
    razonSocialId: _deFuera ? null : _razonId,
    receptor: _receptor.text,
    rfc: _rfcDelReceptor.text,
    regimen: _regimen,
    codigoPostal: _codigoPostal.text,
    inicia: _inicia!,
    termina: _termina!,
    lugar: _lugar.text,
    direccion: _direccion.text,
    contactoEnElLugar: _contactoEnElLugar.text,
    telefonoDelLugar: _telefonoDelLugar.text,
    instrucciones: _instrucciones.text,
    iva: _iva,
    partidas: [for (final p in _partidas) p.partida],
    seEspera: _seEspera,
    nota: _nota.text,
    anticipo: _anticipo
        ? CobroPorGuardar(
            cuentaId: _cuentaId!,
            importeMenores: _anticipoMenores!,
            dia: _diaDelAnticipo!,
            forma: _forma.codigo,
            nota: _referencia.text,
          )
        : null,
  );

  void _rechazar(Failure fallo) {
    final mensaje = MensajesHumanos.deMutacion(fallo);
    final campo = fallo is ApiHttpFailure ? fallo.extra['field'] : null;

    setState(() {
      guardando = false;

      if (campo is String && (_delPaso1.contains(campo) || _delPaso2.contains(campo))) {
        rechazo = null;
        _delServidor[campo] = mensaje;
        if (_delPaso1.contains(campo)) _paso = 1;
      } else {
        rechazo = mensaje;
      }
    });
  }

  @override
  Future<void> mandar() async {
    if (_paso == 1) {
      return setState(() {
        guardando = false;
        conFaltas = false;
        _paso = 2;
      });
    }

    final (r, e) = (widget.donde.repositorio, widget.donde.empresaId);
    final hecho = switch (_antes) {
      final a? => await r.corregir(e, a.evento.id, _evento, version: a.evento.version, motivo: _motivo.text),
      null => await r.registrar(e, _evento),
    };

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: _rechazar);
  }

  void _agregar() => _cambia(['lines'], () => _partidas.add(_Partida()));

  void _quitar(_Partida p) => _cambia(['lines'], () {
    _partidas.remove(p);
    p.dispose();
  });

  // =========================================================================
  // El cuadro
  // =========================================================================

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    alAzul: _paso == 1 ? _azulDelEvento() : _azulDelCobro(),
    titulo: _paso == 1 ? (_corrige ? 'Corregir ${_ev!.folio}' : 'El evento') : 'Lo que se cobra',
    boton: switch ((_paso, _corrige)) {
      (1, _) => 'Siguiente: lo que se cobra',
      (_, true) => 'Guardar corrección',
      _ => 'Registrar evento',
    },
    sePuede: _opciones != null,
    cuerpo: [
      if (_falloDeOpciones case final f?)
        Row(
          children: [
            Expanded(
              child: Text(
                'No se pudo leer lo que se puede elegir. ${MensajesHumanos.deEmpresa(f)}',
                style: AppTypography.caption.copyWith(color: context.colors.error),
              ),
            ),
            TextButton(onPressed: _leerOpciones, child: const Text('Intentar de nuevo')),
          ],
        ),
      if (_paso == 1) ..._elEvento() else ..._loQueSeCobra(),
    ],
  );

  Widget _seccion(String texto) =>
      Text(texto.toUpperCase(), style: AppTypography.label.copyWith(color: context.colors.textMuted, letterSpacing: 1));

  Widget _caja(String titulo, List<Widget> hijos, {Key? key, String? nota}) {
    final colors = context.colors;

    return Container(
      key: key,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Row(
            children: [
              Expanded(child: Text(titulo, style: AppTypography.bodyStrong)),
              if (nota != null) Text(nota, style: AppTypography.caption.copyWith(color: colors.textMuted)),
            ],
          ),
          ...hijos,
        ],
      ),
    );
  }

  /// «¿Lleva factura?» y su Sí / No.
  Widget _siNo(String pregunta, String ayuda, bool valor, ValueChanged<bool> alCambiar, {required String llave}) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(pregunta, style: AppTypography.bodyStrong),
            Text(ayuda, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
          ],
        ),
      ),
      Segmentos(
        children: [
          Segmento(key: Key('$llave-si'), texto: 'Sí', marcado: valor, alPulsar: () => alCambiar(true)),
          Segmento(key: Key('$llave-no'), texto: 'No', marcado: !valor, alPulsar: () => alCambiar(false)),
        ],
      ),
    ],
  );

  RisegTextField _texto(
    String llave,
    String etiqueta,
    TextEditingController c, {
    String? campo,
    String? hint,
    int largo = 200,
    int lineas = 1,
    TextInputType? teclado,
    bool enabled = true,
  }) => RisegTextField(
    key: Key('evento-$llave'),
    label: etiqueta,
    hint: hint,
    controller: c,
    enabled: enabled,
    maxLines: lineas,
    keyboardType: teclado,
    errorText: campo == null ? null : _falta(campo),
    inputFormatters: [LengthLimitingTextInputFormatter(largo)],
    onChanged: (_) => _cambia([if (campo != null) campo]),
  );

  List<Widget> _elEvento() {
    final o = _opciones;
    final cliente = _cliente;
    final razones = cliente?.razones ?? const <RazonParaEvento>[];
    final rfc = _rfcDelReceptor.text.trim();
    final regimenes = [
      for (final r in o?.regimenes ?? const <RegimenFiscal>[])
        if (rfc.length != 12 && rfc.length != 13 || (rfc.length == 12 ? r.moral : r.fisica)) r,
    ];

    return [
      _texto('nombre', 'Nombre del evento *', _nombre, campo: 'name', hint: 'Ej. Boda Garza Treviño · Expo Hogar', largo: 160),
      _seccion('Quién lo pide'),
      Wrap(
        spacing: AppSpacing.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Segmentos(
            children: [
              Segmento(
                key: const Key('evento-un-cliente'),
                texto: 'Un cliente',
                marcado: !_deFuera,
                alPulsar: () => _cambia(['clientId', 'requesterName'], () => _deFuera = false),
              ),
              Segmento(
                key: const Key('evento-de-fuera'),
                texto: 'Alguien de fuera',
                marcado: _deFuera,
                alPulsar: () => _cambia(['clientId', 'requesterName', 'fiscalEntityId'], () {
                  _deFuera = true;
                  _razonId = null;
                }),
              ),
            ],
          ),
          Text(
            _deFuera ? 'alguien de fuera no se da de alta como cliente' : 'uno de tus clientes de Comercial',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
      ),
      if (_deFuera)
        EnFila([
          _texto('quien', 'Nombre *', _quien, campo: 'requesterName', hint: 'Ej. Familia Garza Treviño', largo: 160),
          _texto('telefono', 'Teléfono', _telefono, campo: 'requesterPhone', largo: 30, teclado: TextInputType.phone),
        ])
      else
        EnFila([
          RisegSelect<String>(
            key: const Key('evento-cliente'),
            label: 'Cliente *',
            value: _clienteId,
            hint: o == null ? 'Leyendo…' : (o.clientes.isEmpty ? 'No hay clientes: elige «Alguien de fuera»' : 'Elige al cliente'),
            errorText: _falta('clientId'),
            enabled: o != null && o.clientes.isNotEmpty,
            items: [
              for (final c in o?.clientes ?? const <ClienteParaEvento>[])
                RisegSelectItem(value: c.id, label: c.nombre, detalle: c.folio),
            ],
            onChanged: (v) => _cambia(['clientId', 'fiscalEntityId'], () {
              _clienteId = v;
              _razonId = null;
            }),
          ),
          _texto('quien', 'Con quién se habló', _quien, campo: 'requesterName', hint: 'Ej. Ana Lucía Garza', largo: 160),
        ]),
      EnFila([
        if (!_deFuera) _texto('telefono', 'Teléfono', _telefono, campo: 'requesterPhone', largo: 30, teclado: TextInputType.phone),
        _texto('correo', 'Correo', _correoDeQuien, campo: 'requesterEmail', largo: 160, teclado: TextInputType.emailAddress),
      ]),
      _seccion('Cuándo y dónde'),
      EnFila([
        CampoDeFecha(
          key: const Key('evento-dia-inicia'),
          etiqueta: 'Empieza *',
          dia: _diaInicia,
          puedeSerFuturo: true,
          falta: _falta('startsAt'),
          alElegir: (d) => _cambia(['startsAt', 'endsAt'], () {
            _diaInicia = d;
            _diaTermina ??= d;
          }),
        ),
        RisegTimeField(
          key: const Key('evento-hora-inicia'),
          label: 'A las *',
          value: _horaInicia,
          onChanged: (h) => _cambia(['startsAt', 'endsAt'], () => _horaInicia = h),
        ),
      ]),
      EnFila([
        CampoDeFecha(
          key: const Key('evento-dia-termina'),
          etiqueta: 'Termina *',
          dia: _diaTermina,
          puedeSerFuturo: true,
          falta: _falta('endsAt'),
          alElegir: (d) => _cambia(['endsAt'], () => _diaTermina = d),
        ),
        RisegTimeField(
          key: const Key('evento-hora-termina'),
          label: 'A las *',
          value: _horaTermina,
          onChanged: (h) => _cambia(['endsAt'], () => _horaTermina = h),
        ),
      ]),
      EnFila([
        _texto('lugar', 'Lugar *', _lugar, campo: 'place', hint: 'Ej. Hacienda Los Encinos', largo: 160),
        _texto('direccion', 'Dirección', _direccion, campo: 'address', hint: 'Calle, número, colonia, ciudad', largo: 300),
      ]),
      EnFila([
        _texto('contacto-lugar', 'Contacto en el lugar', _contactoEnElLugar, campo: 'siteContact', hint: 'Ej. Héctor Ruiz · coordinador', largo: 160),
        _texto('telefono-lugar', 'Su teléfono', _telefonoDelLugar, campo: 'sitePhone', largo: 30, teclado: TextInputType.phone),
      ]),
      _texto(
        'instrucciones',
        'Instrucciones para el personal',
        _instrucciones,
        campo: 'instructions',
        hint: 'Ej. Llegar 30 min antes. Ropa negra formal. Acceso por la puerta de servicio.',
        largo: 2000,
        lineas: 3,
      ),
      _caja('Factura', key: const Key('evento-factura'), [
        _siNo(
          '¿Lleva factura?',
          'quién lo pide y a nombre de quién se factura pueden ser distintos',
          _factura,
          (v) => _cambia(['invoiceRequired', 'fiscalEntityId'], () => _factura = v),
          llave: 'evento-factura',
        ),
        if (_cobroFijo)
          Text(
            'Ya tiene factura: para cambiar esto, primero se cancela la factura.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        if (_factura && !_deFuera && razones.isNotEmpty)
          RisegSelect<String>(
            key: const Key('evento-razon'),
            label: 'A nombre de',
            value: _razonId ?? '',
            items: [
              for (final r in razones) RisegSelectItem(value: r.id, label: r.nombre, detalle: r.rfc ?? 'sin RFC'),
              const RisegSelectItem(value: '', label: 'Otra: la escribo aquí'),
            ],
            errorText: _falta('fiscalEntityId'),
            onChanged: (v) => _cambia(['fiscalEntityId'], () => _razonId = v == null || v.isEmpty ? null : v),
          ),
        if (_factura && _razonId == null) ...[
          EnFila([
            _texto('receptor', 'Razón social *', _receptor, campo: 'receiverLegalName', largo: 200),
            RisegTextField(
              key: const Key('evento-rfc'),
              label: 'RFC *',
              controller: _rfcDelReceptor,
              errorText: _falta('receiverTaxId'),
              inputFormatters: [
                LengthLimitingTextInputFormatter(13),
                TextInputFormatter.withFunction((_, n) => n.copyWith(text: n.text.toUpperCase())),
              ],
              onChanged: (_) => _cambia(['receiverTaxId', 'receiverRegimeCode']),
            ),
          ]),
          EnFila([
            RisegSelect<String>(
              key: const Key('evento-regimen'),
              label: 'Régimen fiscal *',
              value: regimenes.any((r) => r.codigo == _regimen) ? _regimen : null,
              hint: o == null ? 'Leyendo…' : 'Elige el régimen',
              errorText: _falta('receiverRegimeCode'),
              enabled: o != null,
              items: [for (final r in regimenes) RisegSelectItem(value: r.codigo, label: '${r.codigo} · ${r.nombre}')],
              onChanged: (v) => _cambia(['receiverRegimeCode'], () => _regimen = v),
            ),
            RisegTextField(
              key: const Key('evento-cp'),
              label: 'Código postal *',
              controller: _codigoPostal,
              errorText: _falta('receiverPostalCode'),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
              onChanged: (_) => _cambia(['receiverPostalCode']),
            ),
          ]),
        ],
      ]),
    ];
  }

  List<Widget> _loQueSeCobra() {
    final o = _opciones;
    final colors = context.colors;
    final c = _cuenta3;

    return [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('evento-atras'),
          onPressed: () => setState(() => _paso = 1),
          icon: const Icon(Icons.chevron_left, size: 18),
          label: const Text('El evento'),
        ),
      ),
      if (_cobroFijo)
        const CajaDeAviso(
          key: Key('evento-con-factura'),
          tono: TonoDeAviso.info,
          mensaje: 'Ya tiene factura vigente: lo que se cobra no cambia. Para cambiarlo, primero se cancela la factura.',
        ),
      _caja('Partidas', key: const Key('evento-partidas'), nota: 'o una sola, con el total', [
        for (final (i, p) in _partidas.indexed)
          Row(
            key: Key('evento-partida-$i'),
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: _texto('partida-$i-concepto', 'Concepto', p.concepto, hint: 'Ej. Guardias · 10 h', largo: 200, enabled: !_cobroFijo),
              ),
              // El concepto es lo que más se lee: en la ronda del 21-dic quedaba en «Ej. Guard…».
              SizedBox(
                width: 76,
                child: RisegTextField(
                  key: Key('evento-partida-$i-cantidad'),
                  label: 'Cantidad',
                  controller: p.cantidad,
                  enabled: !_cobroFijo,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')), LengthLimitingTextInputFormatter(9)],
                  onChanged: (_) => _cambia(['lines']),
                ),
              ),
              SizedBox(
                width: 116,
                child: RisegTextField(
                  key: Key('evento-partida-$i-precio'),
                  label: 'Precio',
                  controller: p.precio,
                  enabled: !_cobroFijo,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  onChanged: (_) => _cambia(['lines']),
                ),
              ),
              SizedBox(
                width: 96,
                child: AlturaDelCampo(
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      importeEnPantalla(p.importe),
                      style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 32,
                child: _partidas.length > 1 && !_cobroFijo
                    ? AlturaDelCampo(
                        IconButton(
                          key: Key('evento-partida-$i-quitar'),
                          tooltip: 'Quitar',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => _quitar(p),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        if (_falta('lines') case final x?) Text(x, style: AppTypography.caption.copyWith(color: colors.error)),
        if (!_cobroFijo)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('evento-agregar-partida'),
              onPressed: _agregar,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Agregar partida'),
            ),
          ),
      ]),
      _caja('IVA', key: const Key('evento-iva'), [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Los precios son', style: AppTypography.bodyStrong),
                  Text(_iva.explicacion, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                ],
              ),
            ),
            Segmentos(
              children: [
                for (final t in TratoDeIva.values)
                  Segmento(
                    key: Key('evento-iva-${t.codigo}'),
                    texto: t.nombre,
                    marcado: _iva == t,
                    alPulsar: _cobroFijo ? null : () => _cambia(['taxTreatment', 'lines'], () => _iva = t),
                  ),
              ],
            ),
          ],
        ),
        Text(
          'Subtotal ${importeEnPantalla(c.subtotal)} · IVA ${importeEnPantalla(c.iva)} · Total ${importeEnPantalla(c.total)}',
          key: const Key('evento-totales'),
          style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
        ),
      ]),
      EnFila([
        CampoDeFecha(
          key: const Key('evento-se-espera'),
          etiqueta: _anticipo ? 'Se espera cobrar el resto' : 'Se espera cobrar',
          dia: _seEspera,
          puedeSerFuturo: true,
          falta: _falta('expectedPaymentOn'),
          alElegir: (d) => _cambia(['expectedPaymentOn'], () => _seEspera = d),
          alLimpiar: () => _cambia(['expectedPaymentOn'], () => _seEspera = null),
        ),
        _texto('nota', 'Nota (opcional)', _nota, campo: 'notes', largo: 1000),
      ]),
      if (!_corrige && widget.puedeCobrar)
        _caja('Anticipo o cobro hoy', key: const Key('evento-anticipo'), [
          _siNo(
            '¿Ya pagó algo?',
            'entra a la cuenta como cualquier ingreso de Finanzas',
            _anticipo,
            (v) => _cambia(['amountMinor', 'accountId', 'occurredOn'], () => _anticipo = v),
            llave: 'evento-anticipo',
          ),
          if (_anticipo) ...[
            EnFila([
              RisegTextField(
                key: const Key('evento-anticipo-cuanto'),
                label: 'Cuánto *',
                controller: _cuanto,
                errorText: _falta('amountMinor'),
                helperText: switch (_anticipoMenores) {
                  final a? when c.total > 0 && a > 0 => '${(a * 100 / c.total).toStringAsFixed(0)} % del total',
                  _ => null,
                },
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                onChanged: (_) => _cambia(['amountMinor']),
              ),
              RisegSelect<FormaDePago>(
                key: const Key('evento-anticipo-forma'),
                label: 'Cómo',
                value: _forma,
                items: [for (final f in FormaDePago.values) RisegSelectItem(value: f, label: f.nombre)],
                onChanged: (v) => _cambia(['form'], () => _forma = v ?? _forma),
              ),
            ]),
            EnFila([
              RisegSelect<String>(
                key: const Key('evento-anticipo-cuenta'),
                label: _forma == FormaDePago.efectivo ? '¿A qué caja entró? *' : 'Entró a *',
                value: _cuentaId,
                hint: o == null ? 'Leyendo…' : (o.cuentas.isEmpty ? 'No hay cuentas en pesos: se dan de alta en Finanzas' : 'Elige la cuenta'),
                errorText: _falta('accountId'),
                helperText: siNoHayCaja(o?.cuentas, enEfectivo: _forma == FormaDePago.efectivo),
                enabled: o != null && o.cuentas.isNotEmpty,
                items: cuentasPorElegir(o?.cuentas ?? const [], enEfectivo: _forma == FormaDePago.efectivo),
                onChanged: (v) => _cambia(['accountId', 'occurredOn'], () => _cuentaId = v),
              ),
              CampoDeFecha(
                key: const Key('evento-anticipo-dia'),
                etiqueta: 'Fecha *',
                dia: _diaDelAnticipo,
                falta: _falta('occurredOn'),
                alElegir: (d) => _cambia(['occurredOn'], () => _diaDelAnticipo = d),
              ),
            ]),
            _texto('anticipo-referencia', 'Referencia (opcional)', _referencia, hint: 'Ej. SPEI 4471209', largo: 500),
          ],
        ]),
      if (_corrige)
        RisegTextField(
          key: const Key('evento-motivo'),
          label: 'Por qué lo corriges (opcional)',
          controller: _motivo,
          helperText: 'Queda en el historial.',
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) => setState(() {}),
        ),
    ];
  }

  // =========================================================================
  // El azul
  // =========================================================================

  String get _quienEnTexto => switch ((_deFuera, _cliente)) {
    (true, _) when _quien.text.trim().isNotEmpty => _quien.text.trim(),
    (false, final c?) => c.nombre,
    _ => 'falta',
  };

  List<Widget> _azulDelEvento() {
    final (inicia, termina) = (_inicia, _termina);
    final nombre = _nombre.text.trim();

    return [
      const IconoClaro(Icons.event_outlined),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(_corrige ? 'Corregir · 1 de 2' : 'Nuevo evento · 1 de 2'),
      Text(nombre.isEmpty ? 'Escribe el nombre' : nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
      TextoClaro(switch ((inicia, termina)) {
        (final i?, final t?) when t.isAfter(i) => '${cuandoDeEvento(i, t)} · ${duracionDeEvento(i, t)}',
        _ => 'elige cuándo empieza y cuándo termina',
      }),
      const SizedBox(height: AppSpacing.lg),
      RenglonDelAzul('Lo pide', _quienEnTexto),
      RenglonDelAzul('Es', _deFuera ? 'de fuera · sin alta de cliente' : 'cliente'),
      RenglonDelAzul('Factura', switch ((_factura, _razonId, _cliente)) {
        (false, _, _) => 'no',
        (true, final id?, final c?) => 'sí · a nombre de ${c.razones.where((r) => r.id == id).firstOrNull?.nombre ?? ''}',
        _ when _receptor.text.trim().isNotEmpty => 'sí · a nombre de ${_receptor.text.trim()}',
        _ => 'sí',
      }),
      const SizedBox(height: AppSpacing.lg),
      const VidrioDelAzul(
        titulo: 'Sigue',
        valor: 'Lo que se cobra',
        nota: 'partidas, IVA y anticipo; el personal se agrega después, en la ficha',
      ),
    ];
  }

  List<Widget> _azulDelCobro() {
    final c = _cuenta3;
    final anticipo = _anticipoMenores ?? 0;
    final cobrado = _ev?.cobradoMenores ?? anticipo;
    final falta = c.total - cobrado;
    final cuenta = _cuenta;

    return [
      const IconoClaro(Icons.payments_outlined),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(_corrige ? 'Corregir · 2 de 2' : 'Nuevo evento · 2 de 2'),
      Text('Lo que se cobra', style: AppTypography.heading2.copyWith(color: Colors.white)),
      TextoClaro([
        if (_nombre.text.trim().isNotEmpty) _nombre.text.trim(),
        if (_inicia case final i?) diaDeEvento(i),
      ].join(' · ')),
      const SizedBox(height: AppSpacing.lg),
      RenglonDelAzul('Subtotal', importeEnPantalla(c.subtotal)),
      RenglonDelAzul(_iva == TratoDeIva.sinIva ? 'IVA' : 'IVA 16 %', importeEnPantalla(c.iva)),
      RenglonDelAzul('Total', importeEnPantalla(c.total), resaltado: true),
      if (_corrige)
        RenglonDelAzul('Ya cobrado', importeEnPantalla(cobrado))
      else if (_anticipo)
        RenglonDelAzul('Anticipo', importeEnPantalla(anticipo)),
      RenglonDelAzul(
        'Falta',
        [importeEnPantalla(falta < 0 ? 0 : falta), if (_seEspera case final d?) fechaDeNegocioCorta(d)].join(' · '),
      ),
      const SizedBox(height: AppSpacing.lg),
      VidrioDelAzul(
        titulo: 'Al guardar',
        valor: _corrige ? 'Se corrige en su lugar' : 'Queda por cobrar',
        nota: switch ((_anticipo, cuenta)) {
          (true, final x?) => 'y el anticipo entra a ${x.etiqueta} como ingreso',
          _ when _corrige => 'lo cobrado no cambia; queda en el historial',
          _ => 'cada cobro entra a su cuenta como ingreso de Finanzas',
        },
      ),
    ];
  }
}

/// Los cuadros de la ficha de un evento (12A): **registrar un cobro**, **registrar la factura** y **cancelar el
/// evento** (g12-10), que enseña antes lo que va a pasar.
///
/// Cancelar un cobro y cancelar la factura usan el cuadro con motivo de siempre.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/elegir_archivo.dart';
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
import '../../../personal/web/presentation/piezas_de_personal.dart' show ArribaYAbajo;
import '../modelos/eventos.dart';
import 'piezas_de_eventos.dart';

Future<DetalleDeEvento?> mostrarCobrarEvento(BuildContext context, {required DondeEventos donde, required DetalleDeEvento evento}) =>
    mostrarCuadro(context, _Cobro(donde: donde, detalle: evento));

Future<DetalleDeEvento?> mostrarFacturaDeEvento(
  BuildContext context, {
  required DondeEventos donde,
  required DetalleDeEvento evento,
  SelectorDeArchivo elegir = elegirArchivo,
}) => mostrarCuadro(context, _Factura(donde: donde, detalle: evento, elegir: elegir));

Future<DetalleDeEvento?> mostrarCancelarEvento(
  BuildContext context, {
  required DondeEventos donde,
  required DetalleDeEvento evento,
  required AntesDeCancelar antes,
}) => mostrarCuadro(context, _Cancelar(donde: donde, detalle: evento, antes: antes));

/// El rechazo en su campo, como en todos los cuadros del dinero.
mixin ConCamposDeEvento<W extends StatefulWidget> on State<W>, DeclaraSuTrabajoSinGuardar<W>, CuadroQueGuarda<W> {
  final delServidor = <String, String>{};

  Set<String> get camposConLugar;
  Map<String, String> get faltas;

  @override
  bool get listo => faltas.isEmpty;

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

  String? falta(String llave) => delServidor[llave] ?? (conFaltas ? faltas[llave] : null);
}

// ===========================================================================
// Registrar un cobro
// ===========================================================================

class _Cobro extends StatefulWidget {
  const _Cobro({required this.donde, required this.detalle});

  final DondeEventos donde;
  final DetalleDeEvento detalle;

  @override
  State<_Cobro> createState() => _CobroState();
}

class _CobroState extends State<_Cobro> with DeclaraSuTrabajoSinGuardar<_Cobro>, CuadroQueGuarda<_Cobro>, ConCamposDeEvento<_Cobro> {
  final _hoy = DiaDeNegocio.hoy();

  Evento get _ev => widget.detalle.evento;

  OpcionesDeEvento? _opciones;
  Failure? _falloDeOpciones;

  late final _cuanto = TextEditingController(text: textoDeMenores(_ev.faltaMenores));
  String? _cuentaId;
  FormaDePago _forma = FormaDePago.transferencia;
  late DiaDeNegocio? _dia = _hoy;
  final _referencia = TextEditingController();

  late final String _alAbrir = _escrito;

  String get _escrito => [_cuanto.text, _cuentaId, _forma.codigo, _dia?.enTexto, _referencia.text].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'cobro';

  @override
  String get queSePierde => 'el cobro de ${_ev.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  Set<String> get camposConLugar => const {'amountMinor', 'accountId', 'occurredOn', 'form', 'notes'};

  int? get _menores => menoresDeTexto(_cuanto.text);
  CuentaFinanciera? get _cuenta => _opciones?.cuentas.where((c) => c.id == _cuentaId).firstOrNull;

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};

    switch (_menores) {
      case null || <= 0:
        f['amountMinor'] = 'Escribe cuánto pagó.';
      case final m when m > _ev.faltaMenores:
        f['amountMinor'] = 'Sólo faltan ${importeEnPantalla(_ev.faltaMenores)}.';
    }
    if (_cuentaId == null) f['accountId'] = 'Elige a qué cuenta entró.';
    switch (_dia) {
      case null:
        f['occurredOn'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['occurredOn'] = 'Esa fecha todavía no llega.';
    }
    if (siEsAntesDeEmpezar(_cuenta, _dia) case final x?) f['occurredOn'] = x;

    return f;
  }

  @override
  void initState() {
    super.initState();
    _alAbrir;
    _leer();
  }

  Future<void> _leer() async {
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
    _cuanto.dispose();
    _referencia.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.cobrar(
      widget.donde.empresaId,
      _ev.id,
      CobroPorGuardar(cuentaId: _cuentaId!, importeMenores: _menores!, dia: _dia!, forma: _forma.codigo, nota: _referencia.text),
      version: _ev.version,
    );

    if (!mounted) return;
    hecho.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final o = _opciones;
    final entra = _menores ?? 0;

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.payments_outlined),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('Registrar cobro'),
        Text(_ev.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro('${_ev.folio} · ${diaDeEvento(_ev.inicia)} · ${_ev.quien.nombre}'),
        const SizedBox(height: AppSpacing.lg),
        RenglonDelAzul('Total con IVA', importeEnPantalla(_ev.totalMenores)),
        RenglonDelAzul('Ya cobrado', importeEnPantalla(_ev.cobradoMenores)),
        RenglonDelAzul('Falta', importeEnPantalla(_ev.faltaMenores), resaltado: true),
        const SizedBox(height: AppSpacing.lg),
        VidrioDelAzul(
          titulo: 'Después de este cobro',
          valor: 'Faltan ${importeEnPantalla((_ev.faltaMenores - entra).clamp(0, _ev.faltaMenores))}',
          nota: switch (_cuenta) {
            final c? => 'entra a ${c.etiqueta} como ingreso de Finanzas',
            null => 'elige a qué cuenta entró',
          },
        ),
      ],
      titulo: 'El cobro',
      boton: 'Registrar cobro',
      sePuede: o != null,
      cuerpo: [
        if (_falloDeOpciones case final f?)
          Row(
            children: [
              Expanded(
                child: Text(
                  'No se pudieron leer las cuentas. ${MensajesHumanos.deEmpresa(f)}',
                  style: AppTypography.caption.copyWith(color: context.colors.error),
                ),
              ),
              TextButton(onPressed: _leer, child: const Text('Intentar de nuevo')),
            ],
          ),
        EnFila([
          RisegTextField(
            key: const Key('cobro-cuanto'),
            label: 'Cuánto *',
            controller: _cuanto,
            errorText: falta('amountMinor'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => cambia(['amountMinor']),
          ),
          RisegSelect<FormaDePago>(
            key: const Key('cobro-forma'),
            label: 'Cómo',
            value: _forma,
            items: [for (final f in FormaDePago.values) RisegSelectItem(value: f, label: f.nombre)],
            onChanged: (v) => cambia(['form'], () => _forma = v ?? _forma),
          ),
        ]),
        EnFila([
          RisegSelect<String>(
            key: const Key('cobro-cuenta'),
            label: _forma == FormaDePago.efectivo ? '¿A qué caja entró? *' : 'Entró a *',
            value: _cuentaId,
            hint: o == null ? 'Leyendo…' : (o.cuentas.isEmpty ? 'No hay cuentas en pesos' : 'Elige la cuenta'),
            errorText: falta('accountId'),
            helperText: siNoHayCaja(o?.cuentas, enEfectivo: _forma == FormaDePago.efectivo),
            enabled: o != null && o.cuentas.isNotEmpty,
            items: cuentasPorElegir(o?.cuentas ?? const [], enEfectivo: _forma == FormaDePago.efectivo),
            onChanged: (v) => cambia(['accountId', 'occurredOn'], () => _cuentaId = v),
          ),
          CampoDeFecha(
            key: const Key('cobro-dia'),
            etiqueta: 'Fecha *',
            dia: _dia,
            falta: falta('occurredOn'),
            alElegir: (d) => cambia(['occurredOn'], () => _dia = d),
          ),
        ]),
        RisegTextField(
          key: const Key('cobro-referencia'),
          label: 'Referencia (opcional)',
          hint: 'Ej. SPEI 4471209',
          controller: _referencia,
          errorText: falta('notes'),
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) => cambia(['notes']),
        ),
        const CajaDeAviso(
          key: Key('cobro-aviso'),
          tono: TonoDeAviso.info,
          mensaje: 'Se crea un ingreso ING-… en Finanzas ligado a este evento. Si fue un error, se cancela desde aquí, '
              'con su motivo.',
        ),
      ],
    );
  }
}

// ===========================================================================
// Registrar la factura
// ===========================================================================

class _Factura extends StatefulWidget {
  const _Factura({required this.donde, required this.detalle, required this.elegir});

  final DondeEventos donde;
  final DetalleDeEvento detalle;
  final SelectorDeArchivo elegir;

  @override
  State<_Factura> createState() => _FacturaState();
}

class _FacturaState extends State<_Factura>
    with DeclaraSuTrabajoSinGuardar<_Factura>, CuadroQueGuarda<_Factura>, ConCamposDeEvento<_Factura> {
  final _hoy = DiaDeNegocio.hoy();

  Evento get _ev => widget.detalle.evento;

  final _folio = TextEditingController();
  final _uuid = TextEditingController();
  late DiaDeNegocio? _dia = _hoy;
  final _archivos = <ArchivoElegido>[];

  static final _formaDelUuid = RegExp(r'^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'factura';

  @override
  String get queSePierde => 'la factura de ${_ev.folio}';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (_folio.text.trim().isNotEmpty || _uuid.text.trim().isNotEmpty || _archivos.isNotEmpty);

  @override
  Set<String> get camposConLugar => {'folio', campoDelFolioFiscal, 'issuedOn'};

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};

    if (_folio.text.trim().isEmpty) f['folio'] = 'Escribe el folio.';
    if (_uuid.text.trim() case final u when u.isNotEmpty && !_formaDelUuid.hasMatch(u)) {
      f[campoDelFolioFiscal] = 'El folio fiscal tiene 36 letras y números, con guiones.';
    }
    switch (_dia) {
      case null:
        f['issuedOn'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['issuedOn'] = 'Esa fecha todavía no llega.';
    }

    return f;
  }

  @override
  void dispose() {
    _folio.dispose();
    _uuid.dispose();
    super.dispose();
  }

  Future<void> _elegir() async {
    final archivo = await widget.elegir(const ['pdf', 'xml', 'png', 'jpg', 'jpeg']);
    if (archivo == null || !mounted) return;

    final esXml = archivo.nombre.toLowerCase().endsWith('.xml');
    setState(
      () => _archivos
        ..removeWhere((f) => f.nombre.toLowerCase().endsWith('.xml') == esXml)
        ..add(archivo),
    );
  }

  @override
  Future<void> mandar() async {
    final (r, e) = (widget.donde.repositorio, widget.donde.empresaId);
    final hecha = await r.facturar(e, _ev.id, version: _ev.version, folio: _folio.text, uuid: _uuid.text, dia: _dia!.enTexto);

    if (!mounted) return;

    final (detalle, fallo) = hecha.when<(DetalleDeEvento?, Failure?)>(ok: (d) => (d, null), failure: (f) => (null, f));
    if (detalle == null) return rechazar(fallo!);

    // Los archivos, ya con la factura registrada. Si no suben, se suben desde la ficha.
    var ultimo = detalle;
    var noSubio = false;
    for (final a in _archivos) {
      (await r.subirFactura(e, _ev.id, a)).when(ok: (d) => ultimo = d, failure: (_) => noSubio = true);
    }

    if (!mounted) return;
    if (noSubio) RisegFeedback.showError(context, 'La factura quedó, pero no se subió un archivo: súbelo desde la ficha.');

    cerrarCon(ultimo);
  }

  @override
  Widget build(BuildContext context) {
    final receptor = widget.detalle.receptor;

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.receipt_long_outlined),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('Registrar la factura'),
        Text(_ev.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro('${_ev.folio} · ${importeEnPantalla(_ev.totalMenores)} con IVA'),
        const SizedBox(height: AppSpacing.lg),
        RenglonDelAzul('A nombre de', receptor?.nombre ?? '—'),
        RenglonDelAzul('RFC', receptor?.rfc ?? '—'),
        RenglonDelAzul('Régimen · CP', [receptor?.regimen ?? '—', receptor?.codigoPostal ?? '—'].join(' · ')),
        const SizedBox(height: AppSpacing.lg),
        const VidrioDelAzul(
          titulo: 'Se hace por fuera',
          valor: 'Aquí se registra',
          nota: 'en tu sistema de facturación; aquí quedan su folio, su folio fiscal y sus archivos',
        ),
      ],
      titulo: 'La factura',
      boton: 'Registrar la factura',
      cuerpo: [
        EnFila([
          RisegTextField(
            key: const Key('factura-folio'),
            label: 'Folio *',
            hint: 'Ej. A-1042',
            controller: _folio,
            errorText: falta('folio'),
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            onChanged: (_) => cambia(['folio']),
          ),
          CampoDeFecha(
            key: const Key('factura-dia'),
            etiqueta: 'Fecha *',
            dia: _dia,
            falta: falta('issuedOn'),
            alElegir: (d) => cambia(['issuedOn'], () => _dia = d),
          ),
        ]),
        RisegTextField(
          key: const Key('factura-folio-fiscal'),
          label: 'Folio fiscal (opcional)',
          hint: '8 · 4 · 4 · 4 · 12 letras y números',
          controller: _uuid,
          errorText: falta(campoDelFolioFiscal),
          inputFormatters: [LengthLimitingTextInputFormatter(36)],
          onChanged: (_) => cambia([campoDelFolioFiscal]),
        ),
        Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: Text(
                _archivos.isEmpty ? 'El PDF y el XML: ahora o después, desde la ficha' : _archivos.map((f) => f.nombre).join(' · '),
                key: const Key('factura-archivos'),
                style: AppTypography.caption.copyWith(color: context.colors.textMuted),
              ),
            ),
            RisegButton(
              key: const Key('factura-elegir'),
              label: _archivos.isEmpty ? 'Subir PDF o XML' : 'Otro',
              icon: Icons.upload_file,
              variant: RisegButtonVariant.secondary,
              onPressed: _elegir,
            ),
          ],
        ),
        const CajaDeAviso(
          key: Key('factura-aviso'),
          tono: TonoDeAviso.info,
          mensaje: 'Mientras la factura esté vigente, lo que se cobra no cambia y el evento no se puede cancelar: '
              'primero se cancela la factura.',
        ),
      ],
    );
  }
}

// ===========================================================================
// Cancelar el evento
// ===========================================================================

class _Cancelar extends StatefulWidget {
  const _Cancelar({required this.donde, required this.detalle, required this.antes});

  final DondeEventos donde;
  final DetalleDeEvento detalle;
  final AntesDeCancelar antes;

  @override
  State<_Cancelar> createState() => _CancelarState();
}

class _CancelarState extends State<_Cancelar> with DeclaraSuTrabajoSinGuardar<_Cancelar>, CuadroQueGuarda<_Cancelar> {
  Evento get _ev => widget.detalle.evento;

  final _motivo = TextEditingController();
  bool _regresar = true;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'cancelar-evento';

  @override
  String get queSePierde => 'la cancelación de ${_ev.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.trim().isNotEmpty;

  @override
  bool get listo => _motivo.text.trim().isNotEmpty && widget.antes.sePuede;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await widget.donde.repositorio.cancelar(
      widget.donde.empresaId,
      _ev.id,
      version: _ev.version,
      motivo: _motivo.text,
      regresar: _regresar,
    );

    if (!mounted) return;
    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  Widget _caja(String titulo, List<Widget> hijos, {Key? key}) {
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
        spacing: AppSpacing.sm,
        children: [Text(titulo, style: AppTypography.bodyStrong), ...hijos],
      ),
    );
  }

  Widget _renglon(String que, String debajo, String? cuanto) => Row(
    children: [
      Expanded(child: ArribaYAbajo(que, debajo)),
      if (cuanto != null) Text(cuanto, style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final a = widget.antes;
    final cobros = a.cobros;
    final hayCobros = cobros.isNotEmpty;

    String cuenta(Movimiento m) => m.cuenta?.nombre ?? 'su cuenta';

    final cobrosEnRenglones = [
      for (final c in cobros)
        _renglon(
          'Cobro ${c.folio} · ${fechaDeNegocioCorta(c.fecha)}',
          _regresar ? 'sale de ${cuenta(c)} como egreso: se le regresa a ${_ev.quien.nombre}' : 'se queda en ${cuenta(c)}',
          importeEnPantalla(c.importeMenores),
        ),
    ];

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.cancel_outlined),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('Cancelar el evento'),
        Text(_ev.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro('${_ev.folio} · ${diaDeEvento(_ev.inicia)}'),
        const SizedBox(height: AppSpacing.lg),
        RenglonDelAzul('Se regresa', importeEnPantalla(hayCobros && _regresar ? a.cobradoMenores : 0)),
        RenglonDelAzul('Se queda', importeEnPantalla(hayCobros && !_regresar ? a.cobradoMenores : 0)),
        RenglonDelAzul('Ya no se cobra', importeEnPantalla(_ev.faltaMenores)),
        const SizedBox(height: AppSpacing.lg),
        const VidrioDelAzul(
          titulo: 'Después',
          valor: 'Pestaña «Cancelados»',
          nota: 'con su motivo y todo lo que tenía; no se borra nada',
        ),
      ],
      titulo: 'Esto es lo que va a pasar',
      boton: 'Cancelar el evento',
      destruye: true,
      sePuede: a.sePuede,
      cuerpo: [
        if (!a.sePuede)
          CajaDeAviso(
            key: const Key('cancelar-evento-no-se-puede'),
            mensaje: a.porQueNo ?? 'Tiene una factura vigente: primero se cancela la factura.',
          ),
        if (hayCobros) ...[
          _caja('Lo cobrado: ${importeEnPantalla(a.cobradoMenores)}', key: const Key('cancelar-evento-cobros'), [
            Row(
              children: [
                const Expanded(child: Text('¿Se le regresa el dinero?', style: AppTypography.body)),
                Segmentos(
                  children: [
                    Segmento(
                      key: const Key('cancelar-evento-regresar'),
                      texto: 'Sí, se regresa',
                      marcado: _regresar,
                      alPulsar: () => setState(() => _regresar = true),
                    ),
                    Segmento(
                      key: const Key('cancelar-evento-se-queda'),
                      texto: 'No, se queda',
                      marcado: !_regresar,
                      alPulsar: () => setState(() => _regresar = false),
                    ),
                  ],
                ),
              ],
            ),
            ...cobrosEnRenglones,
          ]),
        ],
        if (a.turnosPorPagar > 0 || a.personalPagadoMenores > 0 || a.costosPorPagar > 0 || a.costosPagadosMenores > 0)
          _caja('El personal y los otros costos', key: const Key('cancelar-evento-personal-y-costos'), [
            if (a.turnosPorPagar > 0)
              _renglon(
                a.turnosPorPagar == 1 ? 'Se cancela 1 turno por pagar' : 'Se cancelan ${a.turnosPorPagar} turnos por pagar',
                'ya no se le pagan: quedan tachados, con el motivo',
                importeEnPantalla(a.personalPorPagarMenores),
              ),
            if (a.personalPagadoMenores > 0)
              _renglon(
                'Lo ya pagado al personal',
                'se queda pagado; si hay que recuperarlo, primero se revierte su pago',
                importeEnPantalla(a.personalPagadoMenores),
              ),
            if (a.costosPorPagar > 0)
              _renglon(
                a.costosPorPagar == 1 ? 'Se cancela 1 costo por pagar' : 'Se cancelan ${a.costosPorPagar} costos por pagar',
                'ya no se pagan',
                importeEnPantalla(a.costosPorPagarMenores),
              ),
            if (a.costosPagadosMenores > 0)
              _renglon(
                'Los costos ya pagados',
                'se quedan pagados; si hay que recuperarlos, primero se revierte su pago',
                importeEnPantalla(a.costosPagadosMenores),
              ),
          ]),
        _caja('Se deshace', key: const Key('cancelar-evento-se-deshace'), [
          _renglon(
            'Lo que falta cobrar',
            _ev.faltaMenores == 0 ? 'ya estaba cobrado todo' : 'ya no se espera cobrarlo',
            importeEnPantalla(_ev.faltaMenores),
          ),
          if (!hayCobros) _renglon('Sin cobros', 'no entró dinero por este evento', null),
        ]),
        campoDelMotivo('Por qué se cancela *', _motivo, ayuda: 'Queda en el historial y en la pestaña «Cancelados».'),
      ],
    );
  }
}

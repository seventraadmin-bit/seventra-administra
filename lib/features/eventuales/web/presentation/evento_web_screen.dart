/// **UN EVENTO** (12A, g12-4 y g12-9): qué, quién lo pide, cuándo y dónde; lo que se cobra, sus cobros y su factura;
/// y lo que le ha pasado.
///
/// Corregir pide `PermisoCompany.eventualesCorregir`; los cobros, `eventualesCobrar`; la factura, `eventualesFacturar`;
/// cancelar, `eventualesCancelar`.
///
/// El personal y los otros costos (12B, g12-5 y g12-8) van en sus pestañas: agregarlos y corregirlos pide
/// `eventualesCorregir`; pagarlos, `eventualesPagar`; revertir un pago, `eventualesRevertirPago`.
library;

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../activos/web/presentation/piezas_de_activo.dart' show Pastilla;
import '../../../activos/web/presentation/tablas_de_servicio.dart' show TablaSencilla;
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../compras_inventario/web/presentation/dialogos_de_inventario.dart' show mostrarConMotivo;
import '../../../compras_inventario/web/presentation/piezas_de_inventario.dart' show MasDePortada;
import '../../../finanzas/web/modelos/finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/eventuales_repositorio_http.dart';
import '../modelos/eventos.dart';
import 'dialogo_de_evento.dart';
import 'dialogos_de_evento.dart';
import 'dialogos_de_personal.dart';
import 'pestanas_de_personal.dart';
import 'piezas_de_eventos.dart';

enum _Seccion { resumen, personal, costos, cobro }

class EventoWebScreen extends StatefulWidget {
  const EventoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.eventoId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    this.alAbrirMovimiento,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final EventualesRepositorioHttp repositorio;
  final String empresaId;
  final String eventoId;
  final PermisosDeEventos permisos;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Abre un ingreso o un egreso en Finanzas. Nulo si no puede verlos: el folio, sin enlace.
  final void Function(Movimiento m, {required bool egreso})? alAbrirMovimiento;
  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<EventoWebScreen> createState() => _EventoState();
}

class _EventoState extends State<EventoWebScreen> {
  DetalleDeEvento? _detalle;
  List<SucesoDeEvento>? _historial;
  Failure? _fallo;
  _Seccion _seccion = _Seccion.resumen;

  /// Lo que se está subiendo o bajando: `pdf` o `xml`.
  String? _ocupado;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(EventoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.eventoId != widget.eventoId || antes.empresaId != widget.empresaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.eventoId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.evento(widget.empresaId, id);

    if (!mounted || id != widget.eventoId) return;

    leido.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.evento.id, d.evento.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historial(widget.empresaId, id);

    if (!mounted || id != widget.eventoId) return;

    setState(() => _historial = leido.when(ok: (h) => h, failure: (_) => const []));
  }

  void _poner(DetalleDeEvento d) {
    setState(() {
      _detalle = d;
      _historial = null;
    });
    _leerHistorial(d.evento.id);
  }

  DondeEventos? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  /// Abre un cuadro; al volver, pone lo que regresó o vuelve a leer.
  Future<void> _conCuadro(Future<DetalleDeEvento?> Function(DondeEventos donde, DetalleDeEvento d) abrir, String aviso) async {
    final (donde, d) = (_donde, _detalle);
    if (donde == null || d == null) return;

    final hecho = await abrir(donde, d);

    if (!mounted) return;
    if (hecho == null) return _cargar();

    _poner(hecho);
    RisegFeedback.showSuccess(context, aviso);
  }

  Future<void> _corregir() =>
      _conCuadro((donde, d) => mostrarCorregirEvento(context, donde: donde, evento: d), 'Quedó corregido.');

  Future<void> _cobrar() => _conCuadro((donde, d) => mostrarCobrarEvento(context, donde: donde, evento: d), 'Quedó el cobro.');

  Future<void> _facturar() => _conCuadro(
    (donde, d) => mostrarFacturaDeEvento(context, donde: donde, evento: d, elegir: widget.elegir),
    'Quedó registrada la factura.',
  );

  Future<void> _cancelarCobro(Movimiento c) => _conCuadro(
    (donde, d) => mostrarConMotivo<DetalleDeEvento>(
      context,
      guardia: donde.guardia,
      llave: 'cancelar-cobro',
      titulo: '¿Por qué se cancela el cobro ${c.folio}?',
      icono: Icons.block,
      rotulo: 'Cancelar cobro',
      queEs: '${importeEnPantalla(c.importeMenores)} · ${c.cuenta?.nombre ?? ''}',
      detalle: '${c.folio} · ${fechaDeNegocioCorta(c.fecha)}',
      boton: 'Cancelar con este motivo',
      etiquetaDelMotivo: 'Por qué se cancela',
      loQuePasa: [
        ('Se cancela su ingreso en Finanzas', 'el dinero ya no cuenta en ${c.cuenta?.nombre ?? 'la cuenta'}'),
        ('El evento lo vuelve a deber', 'falta cobrar ${importeEnPantalla(d.evento.faltaMenores + c.importeMenores)}'),
        ('No se borra', 'queda cancelado con su motivo, quién y cuándo'),
      ],
      hacer: (m) => widget.repositorio.cancelarCobro(widget.empresaId, d.evento.id, c.id, version: d.evento.version, motivo: m),
    ),
    'Se canceló el cobro ${c.folio}.',
  );

  Future<void> _cancelarFactura() => _conCuadro(
    (donde, d) => mostrarConMotivo<DetalleDeEvento>(
      context,
      guardia: donde.guardia,
      llave: 'cancelar-factura',
      titulo: '¿Por qué se canceló la factura?',
      icono: Icons.receipt_long_outlined,
      rotulo: 'Cancelar la factura',
      queEs: 'Factura ${d.factura?.folio ?? ''}',
      detalle: '${d.evento.folio} · ${d.evento.nombre}',
      boton: 'Anotar la cancelación',
      etiquetaDelMotivo: 'Por qué se canceló',
      loQuePasa: const [
        ('Se anota que se canceló', 'la cancelación se hace en tu sistema de facturación; aquí sólo se registra'),
        ('Se conserva', 'con sus archivos, su motivo, quién y cuándo'),
        ('Después', 'se puede corregir lo que se cobra, registrar otra factura o cancelar el evento'),
      ],
      hacer: (m) => widget.repositorio.cancelarFactura(widget.empresaId, d.evento.id, version: d.evento.version, motivo: m),
    ),
    'Quedó anotada la cancelación de la factura.',
  );

  Future<void> _cancelar() async {
    final d = _detalle;
    if (d == null) return;

    final antes = await widget.repositorio.antesDeCancelar(widget.empresaId, d.evento.id);

    if (!mounted) return;

    final (a, fallo) = antes.when<(AntesDeCancelar?, Failure?)>(ok: (a) => (a, null), failure: (f) => (null, f));
    if (a == null) return RisegFeedback.showError(context, MensajesHumanos.deEmpresa(fallo!));

    await _conCuadro(
      (donde, d) => mostrarCancelarEvento(context, donde: donde, evento: d, antes: a),
      'Se canceló ${d.evento.folio}.',
    );
  }

  // -------------------------------------------------------------------------
  // 12B · el personal y los otros costos
  // -------------------------------------------------------------------------

  Future<void> _agregarPersona() =>
      _conCuadro((donde, d) => mostrarPersonaDeEvento(context, donde: donde, evento: d), 'Quedó en el evento.');

  Future<void> _corregirPersona(PersonaDeEvento p) => _conCuadro(
    (donde, d) => mostrarPersonaDeEvento(context, donde: donde, evento: d, persona: p),
    'Quedó corregido ${p.nombre}.',
  );

  Future<void> _pagarAlPersonal() =>
      _conCuadro((donde, d) => mostrarPagarAlPersonal(context, donde: donde, evento: d), 'Quedó el pago al personal.');

  Future<void> _quitarPersona(PersonaDeEvento p) => _conCuadro(
    (donde, d) => mostrarConMotivo<DetalleDeEvento>(
      context,
      guardia: donde.guardia,
      llave: 'quitar-persona',
      titulo: '¿Por qué se quita a ${p.nombre} del evento?',
      icono: Icons.person_remove_outlined,
      rotulo: 'Quitar del evento',
      queEs: '${p.nombre} · ${p.puesto}',
      detalle: '${d.evento.folio} · ${p.turnosVigentes.length == 1 ? '1 turno' : '${p.turnosVigentes.length} turnos'} · '
          '${importeEnPantalla(p.pagoMenores)}',
      boton: 'Quitar con este motivo',
      etiquetaDelMotivo: 'Por qué se quita',
      loQuePasa: [
        ('Se cancelan sus turnos', 'ya no cuentan en lo que cuesta el evento'),
        ('No se borra', 'queda en «Quitados», con su motivo, quién y cuándo'),
      ],
      hacer: (m) => widget.repositorio.quitarPersona(widget.empresaId, d.evento.id, p.id, version: d.evento.version, motivo: m),
    ),
    'Se quitó a ${p.nombre} del evento.',
  );

  Future<void> _cancelarTurno(PersonaDeEvento p, TurnoDeEvento t) => _conCuadro(
    (donde, d) => mostrarConMotivo<DetalleDeEvento>(
      context,
      guardia: donde.guardia,
      llave: 'cancelar-turno',
      titulo: '¿Por qué se cancela este turno?',
      icono: Icons.event_busy_outlined,
      rotulo: 'Cancelar un turno',
      queEs: '${p.nombre} · ${diaDeEvento(t.entra)}',
      detalle: '${turnoEnTexto(t.entra, t.sale)} · ${importeEnPantalla(t.pagoMenores)}',
      boton: 'Cancelar con este motivo',
      etiquetaDelMotivo: 'Por qué se cancela: por ejemplo, no se presentó',
      loQuePasa: [
        ('Ya no se le paga', 'el evento cuesta ${importeEnPantalla(t.pagoMenores)} menos'),
        ('No se borra', 'queda tachado, con su motivo, quién y cuándo'),
      ],
      hacer: (m) =>
          widget.repositorio.cancelarTurno(widget.empresaId, d.evento.id, p.id, t.id, version: d.evento.version, motivo: m),
    ),
    'Se canceló el turno.',
  );

  Future<void> _revertirPago(PagoDeEvento pago) => _conCuadro(
    (donde, d) => mostrarConMotivo<DetalleDeEvento>(
      context,
      guardia: donde.guardia,
      llave: 'revertir-pago',
      titulo: '¿Por qué se revierte el pago ${pago.egreso.folio}?',
      icono: Icons.undo,
      rotulo: 'Revertir un pago',
      queEs: '${pago.para} · ${importeEnPantalla(pago.importeMenores)}',
      detalle: '${comoSePago(pago.egreso)} · ${fechaDeNegocioCorta(pago.egreso.fecha)}',
      boton: 'Revertir con este motivo',
      etiquetaDelMotivo: 'Por qué se revierte',
      loQuePasa: [
        ('Se cancela su egreso en Finanzas', 'el dinero vuelve a contar en ${pago.egreso.cuenta?.nombre ?? 'su cuenta o tarjeta'}'),
        (
          pago.clase == 'costo' ? 'El costo vuelve a «Por pagar»' : 'Sus turnos vuelven a «Por pagar»',
          'se puede volver a pagar desde el evento',
        ),
        ('No se borra', 'el egreso queda cancelado, con su motivo, quién y cuándo'),
      ],
      hacer: (m) => widget.repositorio.revertirPago(widget.empresaId, d.evento.id, pago.id, version: d.evento.version, motivo: m),
    ),
    'Se revirtió el pago ${pago.egreso.folio}.',
  );

  Future<void> _agregarCosto() =>
      _conCuadro((donde, d) => mostrarCostoDeEvento(context, donde: donde, evento: d), 'Quedó el costo.');

  Future<void> _corregirCosto(CostoDeEvento c) =>
      _conCuadro((donde, d) => mostrarCostoDeEvento(context, donde: donde, evento: d, costo: c), 'Quedó corregido el costo.');

  Future<void> _pagarCosto(CostoDeEvento c) =>
      _conCuadro((donde, d) => mostrarPagarCosto(context, donde: donde, evento: d, costo: c), 'Quedó pagado ${c.concepto}.');

  Future<void> _cancelarCosto(CostoDeEvento c) => _conCuadro(
    (donde, d) => mostrarConMotivo<DetalleDeEvento>(
      context,
      guardia: donde.guardia,
      llave: 'cancelar-costo',
      titulo: '¿Por qué se cancela ${c.concepto}?',
      icono: Icons.block,
      rotulo: 'Cancelar un costo',
      queEs: '${c.concepto} · ${importeEnPantalla(c.importeMenores)}',
      detalle: [d.evento.folio, fechaDeNegocioCorta(c.dia), if (c.detalle case final x?) x].join(' · '),
      boton: 'Cancelar con este motivo',
      etiquetaDelMotivo: 'Por qué se cancela',
      loQuePasa: [
        ('Ya no cuenta', 'el evento cuesta ${importeEnPantalla(c.importeMenores)} menos'),
        ('No se borra', 'queda en «Cancelados», con su motivo, quién y cuándo'),
      ],
      hacer: (m) => widget.repositorio.cancelarCosto(widget.empresaId, d.evento.id, c.id, version: d.evento.version, motivo: m),
    ),
    'Se canceló ${c.concepto}.',
  );

  Future<void> _ocupadoEn<T>(String que, Future<Result<T>> Function() hacer, void Function(T) alTerminar) async {
    setState(() => _ocupado = que);

    final r = await hacer();

    if (!mounted) return;

    setState(() => _ocupado = null);
    r.when(ok: alTerminar, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)));
  }

  Future<void> _subir(String clase) async {
    final d = _detalle;
    final archivo = await widget.elegir(clase == 'xml' ? const ['xml'] : const ['pdf', 'png', 'jpg', 'jpeg']);
    if (archivo == null || d == null || !mounted) return;

    await _ocupadoEn(clase, () => widget.repositorio.subirFactura(widget.empresaId, d.evento.id, archivo), (hecho) {
      _poner(hecho);
      RisegFeedback.showSuccess(context, clase == 'xml' ? 'Se subió el XML.' : 'Se subió el PDF.');
    });
  }

  Future<void> _ver(ArchivoDeEvento a) async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn(a.clase, () => widget.repositorio.bajarArchivo(widget.empresaId, d.evento.id, a), widget.abrir);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_detalle, _fallo)) {
      (final d?, _) => _contenido(d),
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudo abrir el evento',
        message: f is ApiHttpFailure && f.statusCode == 404 ? 'Ya no está en esta empresa.' : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Eventuales', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _dosColumnas(Widget izquierda, Widget derecha) => LayoutBuilder(
    builder: (context, caja) => caja.maxWidth < 980
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: [izquierda, derecha])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [Expanded(child: izquierda), Expanded(child: derecha)],
          ),
  );

  Widget _contenido(DetalleDeEvento d) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('evento-volver'),
            onPressed: widget.alVolver,
            icon: const Icon(Icons.chevron_left, size: 18),
            label: const Text('Eventuales'),
          ),
        ),
        _portada(d),
        if (d.evento.cancelacion case final c?)
          CajaDeAviso(
            key: const Key('evento-cancelado'),
            mensaje: [
              'Se canceló',
              if (c.cuando case final x?) 'el ${fechaCorta(x)}',
              if (c.quien case final q?) 'por $q',
              ': ${c.motivo}',
            ].join(' ').replaceAll(' :', ':'),
          ),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            Pastilla(
              key: const Key('evento-resumen'),
              texto: 'Resumen',
              elegida: _seccion == _Seccion.resumen,
              alPulsar: () => setState(() => _seccion = _Seccion.resumen),
            ),
            Pastilla(
              key: const Key('evento-personal'),
              texto: 'Personal y turnos (${d.personalVigente.length})',
              elegida: _seccion == _Seccion.personal,
              alPulsar: () => setState(() => _seccion = _Seccion.personal),
            ),
            Pastilla(
              key: const Key('evento-costos'),
              texto: 'Otros costos (${d.costos.where((c) => c.vigente).length + d.material.where((x) => !x.cancelada).length})',
              elegida: _seccion == _Seccion.costos,
              alPulsar: () => setState(() => _seccion = _Seccion.costos),
            ),
            Pastilla(
              key: const Key('evento-cobro-y-factura'),
              texto: 'Cobro y factura',
              elegida: _seccion == _Seccion.cobro,
              alPulsar: () => setState(() => _seccion = _Seccion.cobro),
            ),
          ],
        ),
        switch (_seccion) {
          _Seccion.resumen => _dosColumnas(
            _elEvento(d),
            Column(spacing: AppSpacing.md, children: [_loQueSeCobra(d), _historialDe()]),
          ),
          _Seccion.personal => PestanaDePersonal(key: const Key('evento-pestana-personal'), detalle: d, acciones: _accionesDePersonal(d)),
          _Seccion.costos => PestanaDeCostos(
            key: const Key('evento-pestana-costos'),
            detalle: d,
            acciones: _accionesDeCostos(d),
            alAbrirEgreso: switch (widget.alAbrirMovimiento) {
              final abrir? => (m) => abrir(m, egreso: true),
              null => null,
            },
          ),
          _Seccion.cobro => _dosColumnas(_cuentaPorCobrar(d), _factura(d)),
        },
      ],
    ),
  );

  AccionesDePersonal _accionesDePersonal(DetalleDeEvento d) {
    final p = widget.permisos;
    final vivo = widget.guardia != null && !d.evento.cancelado;

    return (
      agregar: vivo && p.corregir ? _agregarPersona : null,
      pagar: vivo && p.pagar ? _pagarAlPersonal : null,
      corregir: vivo && p.corregir ? _corregirPersona : null,
      quitar: vivo && p.corregir ? _quitarPersona : null,
      cancelarTurno: vivo && p.corregir ? _cancelarTurno : null,
      revertir: vivo && p.revertirPago ? _revertirPago : null,
      recibo: _recibo,
    );
  }

  /// 12C · la hoja del evento, sin dinero, para el personal y el cliente: basta con ver el evento.
  Future<void> _hoja() async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn('hoja', () => widget.repositorio.bajarHoja(widget.empresaId, d.evento), widget.abrir);
  }

  /// El recibo para firmar de un pago al personal: basta con ver el evento.
  Future<void> _recibo(PagoDeEvento pago) async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn('recibo', () => widget.repositorio.bajarRecibo(widget.empresaId, d.evento.id, pago), widget.abrir);
  }

  AccionesDeCostos _accionesDeCostos(DetalleDeEvento d) {
    final p = widget.permisos;
    final vivo = widget.guardia != null && !d.evento.cancelado;

    return (
      agregar: vivo && p.corregir ? _agregarCosto : null,
      pagar: vivo && p.pagar ? _pagarCosto : null,
      corregir: vivo && p.corregir ? _corregirCosto : null,
      cancelar: vivo && p.corregir ? _cancelarCosto : null,
      revertir: vivo && p.revertirPago ? _revertirPago : null,
    );
  }

  Widget _portada(DetalleDeEvento d) {
    final e = d.evento;
    final p = widget.permisos;
    final vivo = widget.guardia != null && !e.cancelado;
    final r = e.resultado;
    final estado = estadoDeEvento(e);
    final dias = DateTime(e.inicia.year, e.inicia.month, e.inicia.day).difference(DateTime.now().copyWith(hour: 0, minute: 0, second: 0, millisecond: 0, microsecond: 0)).inDays;
    // Cancelado ya no falta nada, pero eso no es «ya está cobrado todo»: lo cobrado se regresó o
    // se quedó, y eso es lo que se dice (ronda del 21-dic-2026).
    final regresado = d.devoluciones.where((x) => x.cancelacion == null).fold(0, (s, x) => s + x.importeMenores);
    final notaDeCobrado = switch ((e.cancelado, e.cobradoMenores, regresado)) {
      (true, 0, _) => 'no se cobró nada',
      (true, final c, 0) => 'se quedó todo: ${importeEnPantalla(c)}',
      (true, final c, final g) when g >= c => 'se regresó todo',
      (true, final c, final g) => 'se regresaron ${importeEnPantalla(g)} · se quedaron ${importeEnPantalla(c - g)}',
      _ when e.faltaMenores == 0 => 'ya está cobrado todo',
      _ => 'faltan ${importeEnPantalla(e.faltaMenores)}',
    };

    final mas = [
      if (vivo && p.facturar && e.conFactura)
        (llave: 'evento-cancelar-factura', texto: 'Anotar que se canceló la factura', icono: Icons.receipt_long_outlined, alPulsar: _cancelarFactura),
      if (vivo && p.cancelar) (llave: 'evento-cancelar', texto: 'Cancelar el evento', icono: Icons.block, alPulsar: _cancelar),
    ];

    final vidrios = [
      Vidrio(
        'Se vende',
        key: const Key('evento-se-vende'),
        valor: importeEnPantalla(r.vendidoMenores),
        nota: e.cancelado
            ? 'se iba a vender: se canceló'
            : (e.iva == TratoDeIva.sinIva ? 'sin IVA' : 'sin IVA · ${importeEnPantalla(e.totalMenores)} con IVA'),
        grande: true,
      ),
      Vidrio(
        'Cuesta',
        key: const Key('evento-cuesta'),
        valor: importeEnPantalla(r.costoMenores),
        nota: r.costoMenores == 0
            ? 'el personal y los otros costos se agregan aquí'
            : [
                if (r.personalMenores > 0 || r.otrosMenores == 0 && r.materialMenores == 0)
                  'personal ${importeEnPantalla(r.personalMenores)}',
                if (r.otrosMenores > 0) 'otros ${importeEnPantalla(r.otrosMenores)}',
                if (r.materialMenores > 0) 'material ${importeEnPantalla(r.materialMenores)}',
              ].join(' · '),
        grande: true,
      ),
      Vidrio(
        'Deja',
        key: const Key('evento-deja'),
        valor: importeEnPantalla(r.dejaMenores),
        nota: e.cancelado ? 'si se hubiera hecho' : '${r.dejaPct.toStringAsFixed(1)} % de lo vendido',
        grande: true,
      ),
      Vidrio(
        'Cobrado',
        key: const Key('evento-cobrado'),
        valor: importeEnPantalla(e.cobradoMenores),
        nota: notaDeCobrado,
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('evento-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RotuloClaro([e.folio, 'lo pide ${e.quien.nombre}', if (e.quien.deFuera) 'de fuera'].join(' · ')),
                  Text(e.nombre, style: AppTypography.heading1.copyWith(color: Colors.white)),
                  TextoClaro('${cuandoDeEvento(e.inicia, e.termina)} · ${e.lugar}'),
                ],
              ),
              Etiqueta(
                key: const Key('evento-estado'),
                switch (e.estado) {
                  EstadoDeEvento.proximo when dias == 1 => 'Próximo · mañana',
                  EstadoDeEvento.proximo when dias > 1 => 'Próximo · en $dias días',
                  _ => estado.texto,
                },
                tono: estado.tono,
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  if (vivo && p.corregir)
                    BotonDePortada(
                      key: const Key('evento-corregir'),
                      texto: 'Corregir',
                      icono: Icons.edit_outlined,
                      contorno: true,
                      alPulsar: _corregir,
                    ),
                  BotonDePortada(
                    key: const Key('evento-hoja'),
                    texto: 'Hoja del evento',
                    icono: Icons.description_outlined,
                    contorno: true,
                    alPulsar: _hoja,
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  if (vivo && p.cobrar && e.faltaMenores > 0)
                    BotonDePortada(
                      key: const Key('evento-cobrar'),
                      texto: 'Registrar cobro',
                      icono: Icons.payments_outlined,
                      alPulsar: _cobrar,
                    ),
                  MasDePortada(key: const Key('evento-mas'), opciones: mas),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dato(String titulo, String valor, {Key? key}) {
    final colors = context.colors;

    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: AppTypography.bodyStrong),
          Text(valor, style: AppTypography.body.copyWith(color: colors.textMuted)),
        ],
      ),
    );
  }

  Widget _elEvento(DetalleDeEvento d) {
    final e = d.evento;
    final q = e.quien;
    final r = d.receptor;

    return TarjetaConIcono(
      key: const Key('evento-el-evento'),
      icono: Icons.event_outlined,
      titulo: 'El evento',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dato('Cuándo', '${cuandoDeEvento(e.inicia, e.termina)} · ${duracionDeEvento(e.inicia, e.termina)}'),
          _dato('Dónde', [e.lugar, if (d.direccion case final x?) x].join(' · ')),
          if (d.contactoEnElLugar != null || d.telefonoDelLugar != null)
            _dato('Contacto en el lugar', [if (d.contactoEnElLugar case final v?) v, if (d.telefonoDelLugar case final v?) v].join(' · ')),
          _dato(
            'Lo pide',
            [
              if (q.deFuera) q.nombre else '${q.nombre}${q.folioDelCliente == null ? '' : ' (${q.folioDelCliente})'}',
              if (!q.deFuera && q.contacto != null) q.contacto!,
              if (q.telefono case final v?) v,
              if (q.correo case final v?) v,
            ].join(' · '),
          ),
          _dato('Factura', switch ((e.llevaFactura, r)) {
            (false, _) => 'no lleva',
            (true, final x?) => [
              x.nombre,
              if (x.rfc case final v?) v,
              if (x.regimen case final g?) 'régimen $g',
              if (x.codigoPostal case final cp?) 'CP $cp',
            ].join(' · '),
            _ => 'sí lleva',
          }),
          if (d.instrucciones case final i?) _dato('Instrucciones', i),
          if (d.nota case final n?) _dato('Nota', n),
          _dato('Lo registró', [d.quien, if (d.alta case final a?) fechaYHora(a)].join(' · ')),
        ],
      ),
    );
  }

  Widget _loQueSeCobra(DetalleDeEvento d) {
    final e = d.evento;

    return TarjetaConIcono(
      key: const Key('evento-lo-que-se-cobra'),
      icono: Icons.list_alt,
      titulo: 'Lo que se cobra',
      subtitulo: '${e.iva.nombre} · total ${importeEnPantalla(e.totalMenores)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          TablaSencilla(
            // «CANTIDAD» en mayúsculas no cabía en 2 y se partía en dos renglones (ronda del 21-dic).
            columnas: const [('Concepto', 6), ('Cantidad', 3), ('Precio', 3), ('Importe', 3)],
            filas: [
              for (final p in d.partidas)
                [
                  Text(p.concepto),
                  Text(p.cantidad == p.cantidad.roundToDouble() ? '${p.cantidad.round()}' : '${p.cantidad}', textAlign: TextAlign.right),
                  Text(importeEnPantalla(p.precioMenores), textAlign: TextAlign.right),
                  Text(
                    importeEnPantalla(p.importeMenores),
                    textAlign: TextAlign.right,
                    style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                  ),
                ],
            ],
          ),
          Text(
            'Subtotal ${importeEnPantalla(e.subtotalMenores)} · IVA ${importeEnPantalla(e.ivaMenores)} · '
            'Total ${importeEnPantalla(e.totalMenores)}',
            key: const Key('evento-totales'),
            textAlign: TextAlign.right,
            style: AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures),
          ),
        ],
      ),
    );
  }

  Widget _folio(Movimiento m, {required bool egreso}) {
    final abrir = widget.alAbrirMovimiento;

    return abrir == null
        ? Text(m.folio, style: AppTypography.bodyStrong)
        : InkWell(
            key: Key('evento-abrir-${m.folio}'),
            onTap: () => abrir(m, egreso: egreso),
            child: Text(
              m.folio,
              style: AppTypography.bodyStrong.copyWith(color: context.colors.accentText, decoration: TextDecoration.underline),
            ),
          );
  }

  Widget _cuentaPorCobrar(DetalleDeEvento d) {
    final e = d.evento;
    final colors = context.colors;
    final puedeCancelar = widget.permisos.cobrar && widget.guardia != null && !e.cancelado;

    Widget renglon(String titulo, String debajo, String valor, {Color? color, bool grande = false}) => Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
      child: Row(
        children: [
          Expanded(child: ArribaYAbajo(titulo, debajo)),
          Text(
            valor,
            style: (grande ? AppTypography.heading3 : AppTypography.bodyStrong).copyWith(
              color: color,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
        ],
      ),
    );

    return TarjetaConIcono(
      key: const Key('evento-cuenta-por-cobrar'),
      icono: Icons.account_balance_wallet_outlined,
      titulo: 'Lo que se cobra',
      subtitulo: 'Cada cobro entra a su cuenta como ingreso de Finanzas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          renglon(
            'Total con IVA',
            '${importeEnPantalla(e.subtotalMenores)} + ${importeEnPantalla(e.ivaMenores)}',
            importeEnPantalla(e.totalMenores),
            grande: true,
          ),
          renglon(
            'Cobrado',
            e.totalMenores == 0 ? '' : '${(e.cobradoMenores * 100 / e.totalMenores).toStringAsFixed(0)} % del total',
            importeEnPantalla(e.cobradoMenores),
            color: colors.success,
          ),
          renglon(
            'Falta',
            switch ((e.seEspera, e.cancelado)) {
              (_, true) => 'el evento se canceló: ya no se cobra',
              _ when e.faltaMenores <= 0 => 'ya está cobrado todo',
              (final s?, _) => 'se espera el ${fechaDeNegocioCorta(s)}',
              _ => 'sin fecha esperada',
            },
            importeEnPantalla(e.faltaMenores),
            grande: true,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('COBROS', style: AppTypography.label.copyWith(color: colors.textMuted, letterSpacing: 1)),
          if (d.cobros.isEmpty)
            Text('Todavía no hay cobros.', style: AppTypography.body.copyWith(color: colors.textMuted))
          else
            TablaSencilla(
              // Con 2 el botón se partía en «Canc / elar» (ronda del 21-dic-2026).
              columnas: const [('Ingreso', 3), ('Fecha', 3), ('Cómo', 4), ('Monto', 3), ('', 3)],
              filas: [
                for (final c in d.cobros)
                  [
                    _folio(c, egreso: false),
                    Text(fechaDeNegocioCorta(c.fecha)),
                    ArribaYAbajo(
                      [c.forma.nombre, if (c.cuenta?.nombre case final v?) v].join(' · '),
                      c.cancelacion == null ? '' : 'cancelado: ${c.cancelacion!.motivo}',
                    ),
                    Text(
                      importeEnPantalla(c.importeMenores),
                      textAlign: TextAlign.right,
                      style: AppTypography.body.copyWith(
                        fontFeatures: AppTypography.dataFeatures,
                        decoration: c.cancelacion == null ? null : TextDecoration.lineThrough,
                      ),
                    ),
                    if (puedeCancelar && c.cancelacion == null)
                      TextButton(key: Key('evento-cancelar-${c.folio}'), onPressed: () => _cancelarCobro(c), child: const Text('Cancelar'))
                    else
                      const SizedBox.shrink(),
                  ],
              ],
            ),
          if (d.devoluciones.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text('SE REGRESÓ AL CANCELAR', style: AppTypography.label.copyWith(color: colors.textMuted, letterSpacing: 1)),
            TablaSencilla(
              columnas: const [('Egreso', 3), ('Fecha', 3), ('De', 5), ('Monto', 3)],
              filas: [
                for (final x in d.devoluciones)
                  [
                    _folio(x, egreso: true),
                    Text(fechaDeNegocioCorta(x.fecha)),
                    Text(x.cuenta?.nombre ?? '—'),
                    Text(importeEnPantalla(x.importeMenores), textAlign: TextAlign.right),
                  ],
              ],
            ),
          ],
          if (widget.permisos.cobrar && widget.guardia != null && !e.cancelado && e.faltaMenores > 0)
            Align(
              alignment: Alignment.centerRight,
              child: RisegButton(
                key: const Key('evento-cobrar-abajo'),
                label: 'Registrar cobro',
                icon: Icons.payments_outlined,
                onPressed: _cobrar,
              ),
            ),
        ],
      ),
    );
  }

  Widget _factura(DetalleDeEvento d) {
    final e = d.evento;
    final f = d.factura;
    final r = d.receptor;
    final colors = context.colors;
    final puede = widget.permisos.facturar && widget.guardia != null && !e.cancelado;

    Widget boton(String texto, String que, VoidCallback alPulsar, {Key? key}) => TextButton(
      key: key,
      onPressed: _ocupado == null ? alPulsar : null,
      child: _ocupado == que
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(texto),
    );

    Widget archivo(String clase, String nombre) {
      final a = d.archivos.where((x) => x.clase == clase && x.vigente).firstOrNull;

      return Padding(
        key: Key('evento-archivo-$clase'),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            Icon(clase == 'xml' ? Icons.code : Icons.picture_as_pdf_outlined, color: colors.textMuted),
            Expanded(
              child: ArribaYAbajo(nombre, switch (a) {
                null => 'Todavía no se sube',
                final x => [x.nombre, x.quien, if (x.cuando case final c?) fechaCorta(c)].join(' · '),
              }),
            ),
            if (a != null) boton('Ver', clase, () => _ver(a), key: Key('evento-ver-$clase')),
            if (puede && f != null && f.vigente)
              boton(a == null ? 'Subir' : 'Sustituir', clase, () => _subir(clase), key: Key('evento-subir-$clase')),
          ],
        ),
      );
    }

    return TarjetaConIcono(
      key: const Key('evento-factura'),
      icono: Icons.receipt_long_outlined,
      titulo: 'Factura',
      subtitulo: 'Se hace en tu sistema de facturación y aquí se registra, igual que en Cobranza',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!e.llevaFactura)
            _dato('No lleva factura', 'Si la pide, corrige el evento y marca «Sí» en factura.')
          else ...[
            _dato('A nombre de', [r?.nombre ?? '—', if (r?.rfc case final v?) v].join(' · ')),
            _dato('Régimen y código postal', [r?.regimen ?? '—', r?.codigoPostal ?? '—'].join(' · ')),
            if (f != null) ...[
              _dato(
                f.vigente ? 'Factura ${f.folio}' : 'Factura ${f.folio} · cancelada',
                [
                  fechaDeNegocioCorta(f.dia),
                  if (f.uuid case final u?) u,
                  if (f.quien case final v?) v,
                  if (f.cancelacion case final c?) 'motivo: ${c.motivo}',
                ].join(' · '),
                key: const Key('evento-factura-registrada'),
              ),
              archivo('pdf', 'PDF'),
              archivo('xml', 'XML'),
            ],
            if (puede && (f == null || !f.vigente)) ...[
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                key: const Key('evento-registrar-factura'),
                onPressed: _facturar,
                icon: const Icon(Icons.note_add_outlined),
                label: const Text('Registrar la factura: folio, folio fiscal y fecha; y si quieres, su PDF y su XML'),
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Mientras haya una factura vigente, el evento no se puede cancelar ni cambiar lo que se cobra: primero se '
            'cancela la factura.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _historialDe() {
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('evento-historial'),
      icono: Icons.history,
      titulo: 'Lo que pasó',
      child: switch (_historial) {
        null => const Padding(padding: EdgeInsets.all(AppSpacing.md), child: Center(child: CircularProgressIndicator())),
        [] => Text('Todavía no hay nada que contar.', style: AppTypography.body.copyWith(color: colors.textMuted)),
        final h => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, s) in h.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.titulo, style: AppTypography.bodyStrong),
                    Text(
                      // «Prueba Uno:» encabeza sus cambios: va seguido de un espacio, no de « · ».
                      [
                        if (s.quien case final v?) v,
                        if (s.cuando case final c?) fechaYHora(c),
                        ...s.cambios,
                      ].join(' · ').replaceAll(': · ', ': '),
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                    if (s.motivo case final m?) Text('Motivo: $m', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
          ],
        ),
      },
    );
  }
}

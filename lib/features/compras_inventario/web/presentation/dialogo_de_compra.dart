/// **Registrar y corregir una compra** (10A, p10-5).
///
/// A la izquierda, sobre el azul, cuánto va a inventario, a activos y a gasto directo, el total y
/// de dónde sale; a la derecha, el proveedor, con qué se pagó y lo que se compró.
///
/// Cada compra es un egreso en Finanzas: con cuenta, sale de ella; con tarjeta, queda como cargo.
/// Lo de inventario entra solo a su bodega, como nuevo; un activo se da de alta como ACT-… por pieza.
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
import '../modelos/inventario.dart';
import 'piezas_de_inventario.dart';

/// [articuloId]: la primera partida ya trae ese artículo. [lleva]: además su bodega, su talla y cuántas (desde «Por atender»).
Future<DetalleDeCompra?> mostrarRegistrarCompra(
  BuildContext context, {
  required DondeInventario donde,
  String? articuloId,
  ParaComprar? lleva,
  SelectorDeArchivo elegir = elegirArchivo,
}) => mostrarCuadro(context, _Compra(donde: donde, articuloId: articuloId ?? lleva?.articuloId, lleva: lleva, elegir: elegir));

/// Lo que falta de un artículo en una bodega: la compra lo trae puesto.
typedef ParaComprar = ({String articuloId, String? bodegaId, String talla, int cantidad});

Future<DetalleDeCompra?> mostrarCorregirCompra(
  BuildContext context, {
  required DondeInventario donde,
  required DetalleDeCompra compra,
}) => mostrarCuadro(context, _Compra(donde: donde, corrige: compra, elegir: elegirArchivo));

/// La factura: PDF, su foto, o el XML.
const extensionesDeFactura = ['pdf', 'xml', 'png', 'jpg', 'jpeg'];

/// Un renglón de lo que se compró, como se está capturando.
class _Renglon {
  _Renglon({
    this.id,
    this.destino = DestinoDePartida.inventario,
    this.articuloId,
    this.bodegaId,
    this.talla = '',
    this.tipoId,
    this.categoriaId,
    String concepto = '',
    String cantidad = '1',
    String precio = '',
    this.fija = false,
  }) : concepto = TextEditingController(text: concepto),
       cantidad = TextEditingController(text: cantidad),
       precio = TextEditingController(text: precio);

  /// Al corregir: la partida que ya estaba.
  final String? id;

  /// Ya dio de alta sus activos: al corregir, no se toca.
  final bool fija;

  DestinoDePartida destino;
  String? articuloId;
  String? bodegaId;
  String talla;
  String? tipoId;
  String? categoriaId;
  final TextEditingController concepto;
  final TextEditingController cantidad;
  final TextEditingController precio;

  int? get piezas => int.tryParse(cantidad.text.trim());
  int? get precioMenores => menoresDeTexto(precio.text);
  int get importe => (piezas ?? 0) * (precioMenores ?? 0);

  String get escrito => [destino.codigo, articuloId, bodegaId, talla, tipoId, categoriaId, concepto.text, cantidad.text, precio.text].join(',');

  PartidaPorGuardar get partida => PartidaPorGuardar(
    id: id,
    destino: destino,
    articuloId: articuloId,
    bodegaId: bodegaId,
    talla: talla,
    tipoId: tipoId,
    concepto: concepto.text,
    categoriaId: categoriaId,
    cantidad: piezas ?? 0,
    precioMenores: precioMenores ?? 0,
  );

  void dispose() {
    concepto.dispose();
    cantidad.dispose();
    precio.dispose();
  }
}

class _Compra extends StatefulWidget {
  const _Compra({required this.donde, required this.elegir, this.articuloId, this.lleva, this.corrige});

  final DondeInventario donde;
  final String? articuloId;
  final ParaComprar? lleva;
  final DetalleDeCompra? corrige;
  final SelectorDeArchivo elegir;

  @override
  State<_Compra> createState() => _CompraState();
}

class _CompraState extends State<_Compra> with DeclaraSuTrabajoSinGuardar<_Compra>, CuadroQueGuarda<_Compra> {
  final _hoy = DiaDeNegocio.hoy();

  DetalleDeCompra? get _antes => widget.corrige;
  bool get _corrige => _antes != null;

  OpcionesDeCompra? _opciones;
  Failure? _falloDeOpciones;

  late final _proveedor = TextEditingController(text: _antes?.proveedor);
  late final _folio = TextEditingController(text: _antes?.folioDeFactura);
  late DiaDeNegocio? _dia = _antes?.dia ?? _hoy;
  late bool _conTarjeta = _antes?.conTarjeta ?? false;
  late String? _cuentaId = _antes?.egreso?.cuenta?.id;
  String? _tarjetaId;
  late FormaDePago _forma = switch (_antes?.egreso?.forma) {
    final f? when f != FormaDePago.tarjeta => f,
    _ => FormaDePago.transferencia,
  };
  late final _notas = TextEditingController(text: _antes?.notas);
  final _motivo = TextEditingController();
  late final List<_Renglon> _renglones;

  /// La factura que se sube al guardar: el PDF (o su foto) y el XML.
  final _facturas = <ArchivoElegido>[];

  /// Lo que el motor rechazó, **en su campo**.
  final _delServidor = <String, String>{};

  late final String _alAbrir;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'compra';

  static const _camposConLugar = {'supplier', 'invoiceFolio', 'occurredOn', 'accountId', 'cardId', 'form', 'notes', 'lines', 'reason'};

  String get _escrito => [
    _proveedor.text,
    _folio.text,
    _dia?.enTexto,
    _conTarjeta,
    _cuentaId,
    _tarjetaId,
    _forma.codigo,
    _notas.text,
    for (final r in _renglones) r.escrito,
    _facturas.length,
  ].join('|');

  @override
  String get queSePierde => _corrige ? 'la corrección de ${_antes!.folio}' : 'la compra que estabas registrando';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_escrito != _alAbrir || _motivo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _renglones = switch (_antes) {
      final a? => [
        for (final p in a.partidas)
          _Renglon(
            id: p.id,
            destino: p.destino,
            articuloId: p.articuloId,
            bodegaId: p.bodegaId,
            talla: p.talla,
            tipoId: p.tipoId,
            categoriaId: p.categoriaId,
            concepto: p.concepto ?? '',
            cantidad: '${p.cantidad}',
            precio: textoDeMenores(p.precioMenores),
            fija: p.destino == DestinoDePartida.activo,
          ),
      ],
      null => [
        switch (widget.lleva) {
          final l? => _Renglon(articuloId: l.articuloId, bodegaId: l.bodegaId, talla: l.talla, cantidad: '${l.cantidad}'),
          null => _Renglon(articuloId: widget.articuloId),
        },
      ],
    };
    if (_antes?.conTarjeta ?? false) _tarjetaId = _antes?.egreso?.deuda?.id;
    _alAbrir = _escrito;
    _leerOpciones();
  }

  Future<void> _leerOpciones() async {
    setState(() => _falloDeOpciones = null);

    final leidas = await widget.donde.repositorio.opcionesDeCompra(widget.donde.empresaId);

    if (!mounted) return;

    setState(
      () => leidas.when(
        ok: (o) {
          _opciones = o;
          // Con una sola bodega o una sola cuenta, ya está elegida.
          for (final r in _renglones) {
            if (r.bodegaId == null && o.bodegas.length == 1 && r.destino != DestinoDePartida.gasto) r.bodegaId = o.bodegas.single.id;
            if (r.articuloId case final id? when r.precio.text.isEmpty) {
              final a = o.articulos.where((x) => x.id == id).firstOrNull;
              if (a?.precioSugerido case final p?) r.precio.text = textoDeMenores(p);
            }
          }
          if (_cuentaId == null && o.cuentas.length == 1) _cuentaId = o.cuentas.single.id;
        },
        failure: (f) => _falloDeOpciones = f,
      ),
    );
  }

  @override
  void dispose() {
    for (final c in [_proveedor, _folio, _notas, _motivo]) {
      c.dispose();
    }
    for (final r in _renglones) {
      r.dispose();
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

  int get _total => _renglones.fold(0, (s, r) => s + r.importe);

  CuentaFinanciera? get _cuenta => _opciones?.cuentas.where((c) => c.id == _cuentaId).firstOrNull;
  TarjetaParaPagar? get _tarjeta => _opciones?.tarjetas.where((t) => t.id == _tarjetaId).firstOrNull;

  ArticuloParaComprar? _articulo(_Renglon r) => _opciones?.articulos.where((a) => a.id == r.articuloId).firstOrNull;

  /// Lo que falta, por renglón: «Partida 2: elige el artículo.»
  String? _faltaDe(_Renglon r, int n) {
    String de(String que) => 'Partida $n: $que';

    if (r.piezas == null || r.piezas! < 1) return de('escribe la cantidad.');
    if (r.precioMenores == null) return de('escribe el precio.');

    return switch (r.destino) {
      DestinoDePartida.inventario when r.articuloId == null => de('elige el artículo.'),
      DestinoDePartida.inventario when r.bodegaId == null => de('elige la bodega.'),
      DestinoDePartida.inventario when (_articulo(r)?.tallas.isNotEmpty ?? false) && r.talla.isEmpty => de('elige la talla.'),
      DestinoDePartida.activo when r.tipoId == null => de('elige el tipo de activo.'),
      DestinoDePartida.activo when r.concepto.text.trim().isEmpty => de('escribe qué es el activo.'),
      DestinoDePartida.activo when r.bodegaId == null => de('elige en qué sucursal queda.'),
      DestinoDePartida.activo when r.piezas! > 50 => de('son hasta 50 activos por partida.'),
      DestinoDePartida.gasto when r.concepto.text.trim().isEmpty => de('escribe en qué se gastó.'),
      _ => null,
    };
  }

  Map<String, String> get _faltas {
    final f = <String, String>{};

    if (_proveedor.text.trim().isEmpty) f['supplier'] = 'Escribe el proveedor.';
    switch (_dia) {
      case null:
        f['occurredOn'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['occurredOn'] = 'Esa fecha todavía no llega.';
    }
    if (_conTarjeta && _tarjetaId == null) f['cardId'] = 'Elige la tarjeta.';
    if (!_conTarjeta && _cuentaId == null) f['accountId'] = 'Elige de qué cuenta sale.';
    if (_conTarjeta ? null : _cuenta case final c?) {
      final yaSalia = _antes?.egreso?.cuenta?.id == c.id ? _antes!.totalMenores : 0;
      if (siNoAlcanza(c, _total, yaSalia: yaSalia) case final x?) f['accountId'] = x;
      if (siEsAntesDeEmpezar(c, _dia) case final x?) f['occurredOn'] = x;
    }
    if (_conTarjeta ? _tarjeta : null case final t? when !_corrige && _total > t.disponibleMenores) {
      f['cardId'] = '${t.nombre} tiene ${importeEnPantalla(t.disponibleMenores, t.moneda)} disponibles.';
    }

    for (final (i, r) in _renglones.indexed) {
      if (_faltaDe(r, i + 1) case final x?) {
        f['lines'] = x;
        break;
      }
    }
    if (_renglones.isEmpty) f['lines'] = 'Agrega lo que se compró.';
    if (f['lines'] == null && _total <= 0) f['lines'] = 'El total de la compra debe ser mayor que cero.';
    if (_corrige && _motivo.text.trim().isEmpty) f['reason'] = 'Escribe por qué la corriges.';

    return f;
  }

  @override
  bool get listo => _faltas.isEmpty;

  CompraPorGuardar get _compra => CompraPorGuardar(
    proveedor: _proveedor.text,
    folioDeFactura: _folio.text,
    dia: _dia!,
    cuentaId: _conTarjeta ? null : _cuentaId,
    tarjetaId: _conTarjeta ? _tarjetaId : null,
    forma: _conTarjeta ? null : _forma.codigo,
    notas: _notas.text,
    partidas: [for (final r in _renglones) r.partida],
  );

  void _rechazar(Failure fallo) {
    final mensaje = MensajesHumanos.deMutacion(fallo);
    final campo = fallo is ApiHttpFailure ? fallo.extra['field'] : null;

    setState(() {
      guardando = false;

      if (campo is String && _camposConLugar.contains(campo)) {
        rechazo = null;
        _delServidor[campo] = mensaje;
      } else {
        rechazo = mensaje;
      }
    });
  }

  @override
  Future<void> mandar() async {
    final (r, e) = (widget.donde.repositorio, widget.donde.empresaId);
    final hecha = switch (_antes) {
      final a? => await r.corregirCompra(e, a.id, _compra, version: a.version, motivo: _motivo.text),
      null => await r.registrarCompra(e, _compra),
    };

    if (!mounted) return;

    final (compra, fallo) = hecha.when<(DetalleDeCompra?, Failure?)>(ok: (c) => (c, null), failure: (f) => (null, f));
    if (compra == null) return _rechazar(fallo!);

    // La factura, ya con la compra hecha. Si no sube, la compra ya quedó: se sube desde ella.
    var ultima = compra;
    var noSubio = false;
    for (final archivo in _facturas) {
      final subida = await r.subirFactura(e, compra.id, archivo);
      subida.when(ok: (c) => ultima = c, failure: (_) => noSubio = true);
    }

    if (!mounted) return;
    if (noSubio) {
      RisegFeedback.showError(context, 'La compra ${compra.folio} quedó, pero no se subió la factura: súbela desde la compra.');
    }

    cerrarCon(ultima);
  }

  Future<void> _elegirFactura() async {
    final archivo = await widget.elegir(extensionesDeFactura);
    if (archivo == null || !mounted) return;

    final esXml = archivo.nombre.toLowerCase().endsWith('.xml');

    setState(() {
      // Uno de cada clase: el nuevo sustituye al que ya se había elegido.
      _facturas
        ..removeWhere((f) => f.nombre.toLowerCase().endsWith('.xml') == esXml)
        ..add(archivo);
      if (_folio.text.trim().isEmpty) {
        final sinExtension = archivo.nombre.replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), '');
        if (sinExtension.length <= 60) _folio.text = sinExtension;
      }
    });
  }

  void _agregar() => setState(() {
    final o = _opciones;
    _renglones.add(_Renglon(bodegaId: o != null && o.bodegas.length == 1 ? o.bodegas.single.id : null));
  });

  void _quitar(_Renglon r) => _cambia(['lines'], () {
    _renglones.remove(r);
    r.dispose();
  });

  // =========================================================================
  // El cuadro
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final o = _opciones;

    return cuadroDeDosLados(
      alAzul: _azul(),
      titulo: _corrige ? 'Corregir ${_antes!.folio}' : 'La compra',
      boton: _corrige ? 'Guardar corrección' : 'Registrar compra',
      sePuede: o != null,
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
        EnFila([
          RisegTextField(
            key: const Key('compra-proveedor'),
            label: 'Proveedor *',
            hint: 'Ej. Distribuidora Limpio del Norte',
            controller: _proveedor,
            errorText: _falta('supplier'),
            inputFormatters: [LengthLimitingTextInputFormatter(120)],
            onChanged: (_) => _cambia(['supplier']),
          ),
          CampoDeFecha(
            key: const Key('compra-dia'),
            etiqueta: 'Fecha *',
            dia: _dia,
            falta: _falta('occurredOn'),
            alElegir: (d) => _cambia(['occurredOn'], () => _dia = d),
          ),
        ]),
        ..._sugerencias(),
        EnFila([
          RisegTextField(
            key: const Key('compra-folio'),
            label: 'Folio de la factura (opcional)',
            hint: 'Ej. A-18832',
            controller: _folio,
            errorText: _falta('invoiceFolio'),
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            onChanged: (_) => _cambia(['invoiceFolio']),
          ),
          if (!_corrige)
            AlturaDelCampo(
              Row(
                spacing: AppSpacing.sm,
                children: [
                  Expanded(
                    child: Text(
                      _facturas.isEmpty ? 'Factura: la puedes subir ahora o cuando llegue' : _facturas.map((f) => f.nombre).join(' · '),
                      key: const Key('compra-facturas'),
                      style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  RisegButton(
                    key: const Key('compra-elegir-factura'),
                    label: _facturas.isEmpty ? 'Subir factura' : 'Otra',
                    icon: Icons.upload_file,
                    variant: RisegButtonVariant.secondary,
                    onPressed: _elegirFactura,
                  ),
                ],
              ),
            ),
        ]),
        ..._conQueSePago(o),
        _loQueSeCompro(o),
        RisegTextField(
          key: const Key('compra-notas'),
          label: 'Notas (opcional)',
          controller: _notas,
          errorText: _falta('notes'),
          maxLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
          onChanged: (_) => _cambia(['notes']),
        ),
        if (_corrige)
          campoDelMotivo('Por qué la corriges', _motivo, ayuda: 'Queda en el historial; el egreso se corrige en su lugar.')
        else
          const CajaDeAviso(
            key: Key('compra-aviso'),
            tono: TonoDeAviso.info,
            mensaje: 'Se crea un egreso en Finanzas ligado a esta compra. Con tarjeta, queda como cargo a la tarjeta. Lo '
                'de inventario entra solo a su bodega, como nuevo; si una partida es un activo, al guardar se da de alta '
                'como ACT-… con este costo, en la sucursal que elijas.',
          ),
      ],
    );
  }

  /// Los proveedores que ya se usaron y empiezan igual: un clic y queda escrito.
  List<Widget> _sugerencias() {
    final escrito = _proveedor.text.trim().toLowerCase();
    if (escrito.isEmpty) return const [];

    final parecidos = [
      for (final p in _opciones?.proveedores ?? const <String>[])
        if (p.toLowerCase().contains(escrito) && p.toLowerCase() != escrito) p,
    ].take(4).toList();

    if (parecidos.isEmpty) return const [];

    return [
      Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          for (final p in parecidos)
            ActionChip(
              key: Key('compra-proveedor-$p'),
              avatar: const Icon(Icons.history, size: 16),
              label: Text(p),
              onPressed: () => _cambia(['supplier'], () => _proveedor.text = p),
            ),
        ],
      ),
    ];
  }

  List<Widget> _conQueSePago(OpcionesDeCompra? o) {
    final tarjetas = o?.tarjetas ?? const <TarjetaParaPagar>[];

    return [
      Text('¿Con qué se pagó? *', style: AppTypography.label.copyWith(color: context.colors.textMuted)),
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            Segmento(
              key: const Key('compra-con-cuenta'),
              texto: 'Una cuenta',
              marcado: !_conTarjeta,
              alPulsar: () => _cambia(['accountId', 'cardId'], () => _conTarjeta = false),
            ),
            Segmento(
              key: const Key('compra-con-tarjeta'),
              texto: 'Una tarjeta de crédito',
              marcado: _conTarjeta,
              alPulsar: () => _cambia(['accountId', 'cardId'], () => _conTarjeta = true),
            ),
          ],
        ),
      ),
      if (_conTarjeta)
        RisegSelect<String>(
          key: const Key('compra-tarjeta'),
          label: 'Tarjeta *',
          value: _tarjetaId,
          hint: o == null ? 'Leyendo…' : (tarjetas.isEmpty ? 'No hay tarjetas: se registran en Finanzas' : 'Elige la tarjeta'),
          errorText: _falta('cardId'),
          enabled: o != null && tarjetas.isNotEmpty,
          items: [
            for (final t in tarjetas)
              RisegSelectItem(
                value: t.id,
                label: t.etiqueta,
                icono: Icons.credit_card,
                detalle: 'Disponible ${importeEnPantalla(t.disponibleMenores, t.moneda)}',
              ),
          ],
          onChanged: (v) => _cambia(['cardId'], () => _tarjetaId = v),
        )
      else
        EnFila([
          RisegSelect<String>(
            key: const Key('compra-cuenta'),
            label: 'Cuenta *',
            value: _cuentaId,
            hint: o == null ? 'Leyendo…' : 'Elige de qué cuenta sale',
            errorText: _falta('accountId'),
            enabled: o != null,
            items: cuentasPorElegir(o?.cuentas ?? const [], laQueTenia: _antes?.egreso?.cuenta),
            onChanged: (v) => _cambia(['accountId', 'occurredOn'], () => _cuentaId = v),
          ),
          RisegSelect<FormaDePago>(
            key: const Key('compra-forma'),
            label: 'Cómo se pagó',
            value: _forma,
            errorText: _falta('form'),
            items: [
              for (final f in FormaDePago.values)
                if (f != FormaDePago.tarjeta) RisegSelectItem(value: f, label: f.nombre),
            ],
            onChanged: (v) => _cambia(['form'], () => _forma = v ?? _forma),
          ),
        ]),
    ];
  }

  Widget _loQueSeCompro(OpcionesDeCompra? o) {
    final colors = context.colors;

    return Container(
      key: const Key('compra-partidas'),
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
          const Text('Lo que se compró', style: AppTypography.bodyStrong),
          for (final (i, r) in _renglones.indexed) _renglon(o, r, i),
          if (_falta('lines') case final x?) Text(x, style: AppTypography.caption.copyWith(color: colors.error)),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            children: [
              TextButton.icon(
                key: const Key('compra-agregar'),
                onPressed: _agregar,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar: algo de inventario, un activo o un gasto directo'),
              ),
              Text('Total ${importeEnPantalla(_total)}', key: const Key('compra-total'), style: AppTypography.heading3),
            ],
          ),
        ],
      ),
    );
  }

  Widget _renglon(OpcionesDeCompra? o, _Renglon r, int i) {
    final colors = context.colors;
    final articulo = _articulo(r);
    final tallas = articulo?.tallas ?? const <String>[];
    final llave = 'compra-partida-$i';
    final bodegas = o?.bodegas ?? const <Bodega>[];

    void cambia(VoidCallback c) => _cambia(['lines'], c);

    final cantidadYPrecio = [
      SizedBox(
        width: 110,
        child: RisegTextField(
          key: Key('$llave-cantidad'),
          label: r.destino == DestinoDePartida.inventario && articulo != null ? 'Cantidad · ${articulo.unidad}' : 'Cantidad',
          controller: r.cantidad,
          enabled: !r.fija,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
          onChanged: (_) => cambia(() {}),
        ),
      ),
      SizedBox(
        width: 140,
        child: RisegTextField(
          key: Key('$llave-precio'),
          label: 'Precio de cada uno',
          controller: r.precio,
          enabled: !r.fija,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          onChanged: (_) => cambia(() {}),
        ),
      ),
    ];

    return Container(
      key: Key(llave),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              Text('${i + 1}', style: AppTypography.bodyStrong.copyWith(color: colors.textMuted)),
              if (r.fija)
                Expanded(
                  child: Text(
                    'Activo · ya se dio de alta: no se cambia aquí',
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                )
              else
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Segmentos(
                      children: [
                        for (final d in DestinoDePartida.values)
                          Segmento(
                            key: Key('$llave-${d.codigo}'),
                            texto: d.nombre,
                            marcado: r.destino == d,
                            alPulsar: () => cambia(() {
                              r.destino = d;
                              if (d == DestinoDePartida.gasto) r.bodegaId = null;
                              if (d != DestinoDePartida.gasto && r.bodegaId == null && bodegas.length == 1) {
                                r.bodegaId = bodegas.single.id;
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
                ),
              Text(
                importeEnPantalla(r.importe),
                style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
              ),
              if (!r.fija && _renglones.length > 1)
                IconButton(
                  key: Key('$llave-quitar'),
                  tooltip: 'Quitar',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => _quitar(r),
                ),
            ],
          ),
          switch (r.destino) {
            DestinoDePartida.inventario => Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.start,
              children: [
                SizedBox(
                  width: 260,
                  child: RisegSelect<String>(
                    key: Key('$llave-articulo'),
                    label: 'Artículo',
                    value: r.articuloId,
                    hint: o == null ? 'Leyendo…' : (o.articulos.isEmpty ? 'No hay artículos: dalos de alta' : 'Elige'),
                    enabled: o != null,
                    items: [
                      for (final a in o?.articulos ?? const <ArticuloParaComprar>[])
                        RisegSelectItem(value: a.id, label: a.nombre, detalle: '${a.categoria} · ${a.unidad}'),
                    ],
                    onChanged: (v) => cambia(() {
                      r.articuloId = v;
                      r.talla = '';
                      final a = _articulo(r);
                      if (a?.precioSugerido case final p? when r.precio.text.trim().isEmpty) r.precio.text = textoDeMenores(p);
                    }),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: RisegSelect<String>(
                    key: Key('$llave-bodega'),
                    label: 'Bodega',
                    value: r.bodegaId,
                    hint: 'Elige',
                    enabled: o != null,
                    items: [for (final b in bodegas) RisegSelectItem(value: b.id, label: b.nombre)],
                    onChanged: (v) => cambia(() => r.bodegaId = v),
                  ),
                ),
                if (tallas.isNotEmpty)
                  SizedBox(
                    width: 110,
                    child: RisegSelect<String>(
                      key: Key('$llave-talla'),
                      label: 'Talla',
                      value: r.talla.isEmpty ? null : r.talla,
                      hint: 'Elige',
                      items: [for (final t in tallas) RisegSelectItem(value: t, label: t)],
                      onChanged: (v) => cambia(() => r.talla = v ?? ''),
                    ),
                  ),
                ...cantidadYPrecio,
              ],
            ),
            DestinoDePartida.activo => Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                SizedBox(
                  width: 200,
                  child: RisegSelect<String>(
                    key: Key('$llave-tipo'),
                    label: 'Tipo de activo',
                    value: r.tipoId,
                    hint: o == null ? 'Leyendo…' : 'Elige',
                    enabled: o != null && !r.fija,
                    items: [
                      for (final t in o?.tipos ?? const <TipoParaComprar>[]) RisegSelectItem(value: t.id, label: t.nombre),
                    ],
                    onChanged: (v) => cambia(() => r.tipoId = v),
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: RisegTextField(
                    key: Key('$llave-concepto'),
                    label: 'Qué es',
                    hint: 'Ej. Escalera de aluminio',
                    controller: r.concepto,
                    enabled: !r.fija,
                    inputFormatters: [LengthLimitingTextInputFormatter(120)],
                    onChanged: (_) => cambia(() {}),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: RisegSelect<String>(
                    key: Key('$llave-sucursal'),
                    label: 'Queda en',
                    value: r.bodegaId,
                    hint: 'Elige la sucursal',
                    enabled: o != null && !r.fija,
                    items: [for (final b in bodegas) RisegSelectItem(value: b.id, label: b.nombre)],
                    onChanged: (v) => cambia(() => r.bodegaId = v),
                  ),
                ),
                ...cantidadYPrecio,
              ],
            ),
            DestinoDePartida.gasto => Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                SizedBox(
                  width: 260,
                  child: RisegTextField(
                    key: Key('$llave-concepto'),
                    label: 'En qué se gastó',
                    hint: 'Ej. Flete · focos',
                    controller: r.concepto,
                    inputFormatters: [LengthLimitingTextInputFormatter(120)],
                    onChanged: (_) => cambia(() {}),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: RisegSelect<String>(
                    key: Key('$llave-categoria'),
                    label: 'Categoría (opcional)',
                    value: r.categoriaId ?? '',
                    enabled: o != null,
                    items: [
                      const RisegSelectItem(value: '', label: 'Sin categoría'),
                      for (final c in o?.deEgreso ?? const <CategoriaDeGasto>[]) RisegSelectItem(value: c.id, label: c.nombre),
                    ],
                    onChanged: (v) => cambia(() => r.categoriaId = v == null || v.isEmpty ? null : v),
                  ),
                ),
                ...cantidadYPrecio,
              ],
            ),
          },
          if (r.destino == DestinoDePartida.activo && !r.fija && (r.piezas ?? 0) > 1)
            Text(
              'Se dan de alta ${r.piezas} activos, uno por pieza, cada uno con su folio.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          if (r.fija)
            Text(
              [for (final p in _antes!.partidas.where((p) => p.id == r.id)) for (final a in p.activos) a.folio].join(' · '),
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
        ],
      ),
    );
  }

  List<Widget> _azul() {
    int de(DestinoDePartida d) => _renglones.where((r) => r.destino == d).fold(0, (s, r) => s + r.importe);
    int cuantas(DestinoDePartida d) => _renglones.where((r) => r.destino == d).length;
    String renglon(DestinoDePartida d) => switch (cuantas(d)) {
      0 => 'ninguna',
      1 => '1 partida · ${importeEnPantalla(de(d))}',
      final n => '$n partidas · ${importeEnPantalla(de(d))}',
    };
    final proveedor = _proveedor.text.trim();
    final activos = _renglones.where((r) => r.destino == DestinoDePartida.activo).fold(0, (s, r) => s + (r.piezas ?? 0));

    return [
      const IconoClaro(Icons.shopping_cart_outlined),
      const SizedBox(height: AppSpacing.lg),
      RotuloClaro(_corrige ? 'Corregir compra' : 'Registrar compra'),
      Text(proveedor.isEmpty ? 'Escribe el proveedor' : proveedor, style: AppTypography.heading2.copyWith(color: Colors.white)),
      TextoClaro([
        if (_dia case final d?) fechaDeNegocioCorta(d),
        if (_antes case final a?) a.folio else 'el folio COM-… sale al guardar',
      ].join(' · ')),
      const SizedBox(height: AppSpacing.lg),
      RenglonDelAzul('A inventario', renglon(DestinoDePartida.inventario)),
      RenglonDelAzul('Gasto directo', renglon(DestinoDePartida.gasto)),
      RenglonDelAzul(
        'Activos',
        activos == 0 ? 'ninguno' : (activos == 1 ? '1 · ${importeEnPantalla(de(DestinoDePartida.activo))}' : '$activos · ${importeEnPantalla(de(DestinoDePartida.activo))}'),
      ),
      const SizedBox(height: AppSpacing.lg),
      VidrioDelAzul(
        titulo: 'Total de la compra',
        valor: importeEnPantalla(_total),
        nota: switch ((_conTarjeta, _cuenta, _tarjeta)) {
          (false, final c?, _) => 'sale de ${c.etiqueta} · tiene ${importeEnPantalla(c.saldoMenores, c.moneda)}',
          (true, _, final t?) => 'se carga a ${t.etiqueta} · disponible ${importeEnPantalla(t.disponibleMenores, t.moneda)}',
          _ => 'elige con qué se pagó',
        },
      ),
    ];
  }
}

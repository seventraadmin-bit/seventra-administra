/// **Registrar y corregir un ingreso o un egreso** (Finanzas 1), con cómo queda la cuenta a la
/// vista.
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
import '../modelos/finanzas.dart';
import '../modelos/pago.dart';
import 'cuadro_que_guarda.dart';
import 'dialogos_de_pago.dart' show extensionesDelComprobante;
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// Lo que va antes del id de una tarjeta en «¿Con qué se pagó?», para no confundirla con una cuenta.
const _deTarjeta = 'tarjeta:';

/// Cómo quedó, y si algo se quedó a medias: se registró y su comprobante no subió.
typedef MovimientoGuardado = ({DetalleDeMovimiento detalle, String? aviso});

Future<MovimientoGuardado?> mostrarRegistrarMovimiento(
  BuildContext context, {
  required DondeFinanzas donde,
  required ClaseDeMovimiento clase,
  required SelectorDeArchivo elegir,
}) => mostrarCuadro(context, _Movimiento(donde: donde, clase: clase, elegir: elegir));

Future<MovimientoGuardado?> mostrarCorregirMovimiento(
  BuildContext context, {
  required DondeFinanzas donde,
  required ClaseDeMovimiento clase,
  required Movimiento movimiento,
}) => mostrarCuadro(context, _Movimiento(donde: donde, clase: clase, corrige: movimiento));

class _Movimiento extends StatefulWidget {
  const _Movimiento({required this.donde, required this.clase, this.corrige, this.elegir});

  final DondeFinanzas donde;
  final ClaseDeMovimiento clase;

  /// Nulo al registrar.
  final Movimiento? corrige;

  /// Nulo al corregir: el comprobante se cambia desde el movimiento.
  final SelectorDeArchivo? elegir;

  @override
  State<_Movimiento> createState() => _MovimientoState();
}

class _MovimientoState extends State<_Movimiento>
    with DeclaraSuTrabajoSinGuardar<_Movimiento>, CuadroQueGuarda {
  Movimiento? get _antes => widget.corrige;
  ClaseDeMovimiento get _clase => widget.clase;
  bool get _egreso => _clase.esEgreso;

  late final _concepto = TextEditingController(text: _antes?.concepto);
  late final _aQuien = TextEditingController(text: _antes?.aQuien);
  late final _notas = TextEditingController(text: _antes?.observaciones);
  late final _importe = TextEditingController(
    text: switch (_antes) {
      final m? => textoDeMenores(m.importeMenores),
      null => '',
    },
  );
  final _motivo = TextEditingController();

  /// La cuenta elegida, o la tarjeta con [_deTarjeta] por delante.
  late String? _cuentaId =
      _antes?.cuenta?.id ??
      switch (_antes?.deuda) {
        DeudaDelMovimiento(papel: PapelEnLaDeuda.cargo, :final id) => '$_deTarjeta$id',
        _ => null,
      };
  late DiaDeNegocio? _fecha = _antes?.fecha;
  late FormaDePago? _forma = _antes?.forma;
  late String? _categoria = _antes?.categoria?.id;
  late String? _servicio = _antes?.servicio?.id;
  late String? _sucursal = _antes?.sucursal?.id;
  late String? _area = _antes?.area?.id;
  ArchivoElegido? _comprobante;

  OpcionesDeMovimiento? _opciones;
  Failure? _fallo;

  late final String _alAbrir;

  String get _escrito => [
    _concepto.text,
    _aQuien.text,
    _notas.text,
    _importe.text,
    _motivo.text,
    _cuentaId,
    _fecha?.enTexto,
    _forma?.codigo,
    _categoria,
    _servicio,
    _sucursal,
    _area,
    _comprobante?.nombre,
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'movimiento';

  @override
  String get queSePierde => _antes == null
      ? 'el ${_clase.nombre} que estabas registrando'
      : 'la corrección del ${_clase.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
    _leer();
  }

  @override
  void dispose() {
    for (final c in [_concepto, _aQuien, _notas, _importe, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _leer() async {
    setState(() => _fallo = null);

    final leidas = await widget.donde.repositorio.opciones(empresaId: widget.donde.empresaId);

    if (!mounted) return;

    setState(() => leidas.when(ok: (o) => _opciones = o, failure: (f) => _fallo = f));
  }

  // =========================================================================
  // Las cuentas
  // =========================================================================

  /// Al corregir no se puede cambiar de moneda: sólo salen las de la suya.
  List<CuentaFinanciera> get _cuentas => [
    for (final c in _opciones?.quePuedenMover ?? const <CuentaFinanciera>[])
      if (_antes == null || c.moneda == _antes!.moneda) c,
  ];

  CuentaFinanciera? get _cuenta => _cuentas.where((c) => c.id == _cuentaId).firstOrNull;

  /// **Las tarjetas de crédito**: sólo para un egreso, y al corregir, sólo las de su moneda.
  List<TarjetaParaPagar> get _tarjetas => [
    if (_egreso)
      for (final t in _opciones?.tarjetas ?? const <TarjetaParaPagar>[])
        if (_antes == null || t.moneda == _antes!.moneda) t,
  ];

  String? get _tarjetaId => switch (_cuentaId) {
    final id? when id.startsWith(_deTarjeta) => id.substring(_deTarjeta.length),
    _ => null,
  };

  TarjetaParaPagar? get _tarjeta => _tarjetas.where((t) => t.id == _tarjetaId).firstOrNull;

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  /// Lo que este mismo movimiento ya movió de la cuenta elegida: no se cuenta dos veces.
  int get _yaMovido => switch (_antes) {
    final m? when m.cuenta != null && m.cuenta?.id == _cuentaId => m.importeMenores,
    _ => 0,
  };

  /// Lo mismo, si ya estaba cargado a la tarjeta elegida.
  int get _yaCargado => switch (_antes?.deuda) {
    final d? when d.papel == PapelEnLaDeuda.cargo && d.id == _tarjetaId => _antes!.importeMenores,
    _ => 0,
  };

  Map<String, String> get _faltas {
    final cuenta = _cuenta;
    final tarjeta = _tarjeta;
    final faltas = <String, String>{};
    void falta(String llave, String texto) => faltas.putIfAbsent(llave, () => texto);

    if (conFaltas) {
      if (_concepto.text.trim().isEmpty) {
        falta('concepto', _egreso ? 'Escribe en qué se gastó.' : 'Escribe de qué es.');
      }
      if (_menores == 0) falta('importe', 'Escribe el importe.');
      if (_cuentaId == null) {
        falta(
          'cuenta',
          !_egreso
              ? 'Elige a qué cuenta entró.'
              : _tarjetas.isEmpty
              ? 'Elige de qué cuenta salió.'
              : 'Elige con qué se pagó.',
        );
      }
      if (_forma == null && _tarjetaId == null) {
        falta('forma', _egreso ? 'Elige cómo se pagó.' : 'Elige cómo entró.');
      }
      if (_fecha == null) falta('fecha', 'Elige la fecha.');
    }
    if (_egreso && cuenta != null) {
      if (siNoAlcanza(cuenta, _menores, yaSalia: _yaMovido) case final f?) falta('importe', f);
    }
    if (tarjeta != null && _menores > tarjeta.disponibleMenores + _yaCargado) {
      falta(
        'importe',
        'En la tarjeta sólo te quedan disponibles '
            '${importeEnPantalla(tarjeta.disponibleMenores + _yaCargado, tarjeta.moneda)}.',
      );
    }
    if (siEsAntesDeEmpezar(cuenta, _fecha) case final f?) falta('fecha', f);
    if (tarjeta != null && _fecha != null && _fecha!.diasDesde(tarjeta.desde) < 0) {
      falta(
        'fecha',
        'Es antes de que registraras la tarjeta (${fechaDeNegocioCorta(tarjeta.desde)}).',
      );
    }

    return faltas;
  }

  @override
  bool get listo => _faltas.isEmpty && (_antes == null || _motivo.text.trim().isNotEmpty);

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final tarjetaId = _tarjetaId;
    final datos = (
      cuentaId: tarjetaId == null ? _cuentaId : null,
      tarjetaId: tarjetaId,
      importeMenores: _menores,
      fecha: _fecha!,
      forma: tarjetaId == null ? _forma : null,
      concepto: _concepto.text.trim(),
      aQuien: textoONada(_aQuien),
      categoriaId: _categoria,
      servicioId: _servicio,
      sucursalId: _sucursal,
      areaId: _area,
      observaciones: textoONada(_notas),
    );
    final hecho = switch (_antes) {
      final m? => await repositorio.corregir(
        empresaId: empresaId,
        clase: _clase,
        movimiento: m,
        datos: datos,
        motivo: _motivo.text.trim(),
      ),
      null => await repositorio.registrar(empresaId: empresaId, clase: _clase, datos: datos),
    };

    if (!mounted) return;

    await hecho.when(
      failure: (f) async => seRechazo(f),
      ok: (d) async {
        final guardado = await _guardarComprobante(d);

        if (mounted) cerrarCon(guardado);
      },
    );
  }

  /// El movimiento **ya quedó**: si el archivo no sube se dice, y no se pierde lo registrado.
  Future<MovimientoGuardado> _guardarComprobante(DetalleDeMovimiento d) async {
    final archivo = _comprobante;
    if (archivo == null) return (detalle: d, aviso: null);

    final subido = await widget.donde.repositorio.subirComprobante(
      empresaId: widget.donde.empresaId,
      clase: _clase,
      movimientoId: d.movimiento.id,
      archivo: archivo,
    );

    return subido.when(
      ok: (conArchivo) => (detalle: conArchivo, aviso: null),
      failure: (f) => (
        detalle: d,
        aviso:
            '${d.movimiento.folio} quedó registrado, pero su comprobante no se guardó: '
            '${MensajesHumanos.deMutacion(f)} Súbelo desde el ${_clase.nombre}.',
      ),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;
    final cuenta = _cuenta;
    final opciones = _opciones;

    Widget texto(
      String llave,
      String etiqueta,
      TextEditingController campo, {
      int maximo = 160,
    }) => RisegTextField(
      key: Key('movimiento-$llave'),
      label: etiqueta,
      controller: campo,
      errorText: faltas[llave],
      inputFormatters: [LengthLimitingTextInputFormatter(maximo)],
      onChanged: (_) => setState(() {}),
    );

    final concepto = texto('concepto', _egreso ? '¿En qué se gastó?' : '¿De qué es?', _concepto);
    final importe = CampoDeImporte(
      key: const Key('movimiento-importe'),
      etiqueta: 'Importe',
      campo: _importe,
      falta: faltas['importe'],
      alCambiar: () => setState(() {}),
    );
    final tarjetas = _tarjetas;
    final donde = RisegSelect<String>(
      key: const Key('movimiento-cuenta'),
      label: !_egreso
          ? '¿A qué cuenta entró?'
          : tarjetas.isEmpty
          ? '¿De qué cuenta salió?'
          : '¿Con qué se pagó?',
      value: opciones == null ? null : _cuentaId,
      hint: opciones == null ? 'Leyendo tus cuentas…' : null,
      errorText: faltas['cuenta'],
      enabled: opciones != null,
      items: [
        ...cuentasPorElegir(_cuentas, laQueTenia: _antes?.cuenta),
        for (final t in tarjetas)
          RisegSelectItem(
            value: '$_deTarjeta${t.id}',
            label: t.etiqueta,
            icono: Icons.credit_card,
            detalle: 'Te quedan ${importeEnPantalla(t.disponibleMenores, t.moneda)}',
          ),
      ],
      onChanged: (v) => setState(() => _cuentaId = v),
    );
    final forma = RisegSelect<FormaDePago>(
      key: const Key('movimiento-forma'),
      label: _egreso ? 'Forma de pago' : '¿Cómo entró?',
      value: _forma,
      errorText: faltas['forma'],
      items: [for (final f in FormaDePago.values) RisegSelectItem(value: f, label: f.nombre)],
      onChanged: (v) => setState(() => _forma = v),
    );
    final fecha = CampoDeFecha(
      key: const Key('movimiento-fecha'),
      etiqueta: 'Fecha',
      dia: _fecha,
      falta: faltas['fecha'],
      alElegir: (d) => setState(() => _fecha = d),
    );

    return cuadroDeDosLados(
      alAzul: _alAzul(cuenta),
      titulo: '${_antes == null ? 'Registrar' : 'Corregir el'} ${_clase.nombre}',
      boton: _antes == null ? 'Registrar ${_clase.nombre}' : 'Guardar la corrección',
      sePuede: opciones != null && (_antes != null || _cuentas.isNotEmpty || tarjetas.isNotEmpty),
      cuerpo: [
        if (_fallo case final f?)
          Row(
            children: [
              Expanded(
                child: Text(
                  'No se pudieron leer tus cuentas. ${MensajesHumanos.deEmpresa(f)}',
                  style: AppTypography.caption.copyWith(color: context.colors.error),
                ),
              ),
              TextButton(onPressed: _leer, child: const Text('Intentar de nuevo')),
            ],
          ),
        if (opciones != null && _antes == null && _cuentas.isEmpty && tarjetas.isEmpty)
          const CajaDeAviso(
            key: Key('movimiento-sin-cuentas'),
            mensaje:
                'Primero di en dónde está tu dinero: en Bancos y efectivo, ponle su saldo '
                'inicial a un banco o agrega una caja.',
          ),
        EnFila([concepto, importe]),
        // CON TARJETA no se pregunta la forma: ya se sabe cómo se pagó.
        EnFila([donde, if (_tarjetaId == null) forma]),
        EnFila([
          fecha,
          if (_egreso) texto('a-quien', '¿A quién se le pagó? (si quieres)', _aQuien),
        ]),
        Text(
          'PARA TUS REPORTES, SI QUIERES',
          style: AppTypography.label.copyWith(color: context.colors.textMuted),
        ),
        EnFila([
          _opcional(
            'categoria',
            'Categoría',
            _categoria,
            opciones?.categoriasDe(_clase),
            _antes?.categoria,
            (v) => _categoria = v,
            ninguna: 'Sin categoría',
          ),
          _opcional(
            'servicio',
            'Servicio',
            _servicio,
            opciones?.servicios,
            _antes?.servicio,
            (v) => _servicio = v,
          ),
        ]),
        EnFila([
          _opcional(
            'sucursal',
            'Sucursal',
            _sucursal,
            opciones?.sucursales,
            _antes?.sucursal,
            (v) => _sucursal = v,
            ninguna: 'Ninguna',
          ),
          _opcional(
            'area',
            'Área',
            _area,
            opciones?.areas,
            _antes?.area,
            (v) => _area = v,
            ninguna: 'Ninguna',
          ),
        ]),
        texto('notas', 'Observaciones', _notas, maximo: 1000),
        if (widget.elegir != null) _elComprobante(),
        if (_antes != null) campoDelMotivo('¿Por qué se corrige?', _motivo),
      ],
    );
  }

  List<Widget> _alAzul(CuentaFinanciera? cuenta) {
    final moneda = _antes?.moneda ?? cuenta?.moneda ?? 'MXN';
    final cambio = (_menores - _yaMovido) * (_egreso ? -1 : 1);
    final deQue = [_concepto.text.trim(), _aQuien.text.trim()].where((t) => t.isNotEmpty);

    if (_tarjeta case final t?) {
      return [
        const RotuloClaro('Se carga a tu tarjeta'),
        DineroEnGrande(_menores, moneda: t.moneda, tamano: 38),
        if (deQue.isNotEmpty) TextoClaro(deQue.join(' · ')),
        const SizedBox(height: AppSpacing.xl),
        Vidrio(
          'Te quedan disponibles',
          valor: importeEnPantalla(t.disponibleMenores + _yaCargado - _menores, t.moneda),
          nota: t.etiqueta,
          grande: true,
        ),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro(
          'Tus cuentas no cambian hoy. El dinero sale cuando pagues la tarjeta.',
        ),
      ];
    }

    return [
      RotuloClaro(_egreso ? 'Va a salir' : 'Va a entrar'),
      DineroEnGrande(_menores, moneda: moneda, tamano: 38),
      if (deQue.isNotEmpty) TextoClaro(deQue.join(' · ')),
      if (cuenta != null) ...[
        const SizedBox(height: AppSpacing.xl),
        Vidrio(
          '${cuenta.nombre} queda en',
          valor: importeEnPantalla(cuenta.saldoMenores + cambio, cuenta.moneda),
          nota: 'Hoy tiene ${importeEnPantalla(cuenta.saldoMenores, cuenta.moneda)}',
          grande: true,
        ),
      ],
    ];
  }

  Widget _opcional(
    String llave,
    String etiqueta,
    String? elegida,
    List<NombreConId>? entre,
    NombreConId? laQueTenia,
    ValueChanged<String?> poner, {
    String ninguna = 'Ninguno',
  }) => RisegSelect<String?>(
    key: Key('movimiento-$llave'),
    label: etiqueta,
    value: elegida,
    enabled: entre != null,
    items: [
      RisegSelectItem(value: null, label: ninguna),
      for (final x in entre ?? const <NombreConId>[])
        RisegSelectItem(value: x.id, label: x.nombre),
      // LA QUE YA TENÍA sigue ahí aunque hoy esté archivada.
      if (laQueTenia != null && !(entre?.any((x) => x.id == laQueTenia.id) ?? false))
        RisegSelectItem(value: laQueTenia.id, label: laQueTenia.nombre),
    ],
    onChanged: (v) => setState(() => poner(v)),
  );

  Widget _elComprobante() {
    final elegido = _comprobante;

    return TarjetaPunteada(
      key: const Key('movimiento-comprobante'),
      alPulsar: guardando || elegido != null
          ? null
          : () async {
              final archivo = await widget.elegir!(extensionesDelComprobante);

              if (archivo != null && mounted) setState(() => _comprobante = archivo);
            },
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(
            elegido == null ? Icons.cloud_upload_outlined : Icons.attach_file,
            color: context.colors.accentText,
          ),
          Expanded(
            child: DosRenglones(
              elegido?.nombre ?? 'Agregar comprobante',
              elegido == null
                  ? 'PDF o foto del recibo, si lo tienes'
                  : 'Se guarda junto con el ${_clase.nombre}',
              estilo: AppTypography.bodyStrong,
              colorDeArriba: context.colors.accentText,
            ),
          ),
          if (elegido != null)
            TextButton(
              key: const Key('movimiento-quitar-comprobante'),
              onPressed: guardando ? null : () => setState(() => _comprobante = null),
              child: const Text('Quitar'),
            ),
        ],
      ),
    );
  }
}

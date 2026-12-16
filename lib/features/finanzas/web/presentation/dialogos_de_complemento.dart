/// **Los cuadros de un complemento de pago**: registrarlo (f6-2), corregirlo y cancelarlo (f6-5).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/complementos_repositorio_http.dart';
import '../modelos/complemento.dart';
import '../modelos/emision.dart';
import 'cuadro_que_guarda.dart';
import 'piezas_de_documento.dart';

/// Lo que los tres cuadros necesitan.
typedef DondeSeComplementa = ({
  ComplementosRepositorioHttp repositorio,
  String empresaId,
  GuardiaDeSalida guardia,
});

/// Cómo quedó, y si algo se quedó a medias: se registró y uno de sus archivos no subió.
typedef ComplementoGuardado = ({DetalleDeComplemento detalle, String? aviso});

Future<ComplementoGuardado?> mostrarRegistrarComplemento(
  BuildContext context, {
  required DondeSeComplementa donde,
  required PagoPorComplementar pago,
  required SelectorDeArchivo elegir,
}) => mostrarCuadro(context, _Registrar(donde: donde, pago: pago, elegir: elegir));

Future<DetalleDeComplemento?> mostrarCorregirComplemento(
  BuildContext context, {
  required DondeSeComplementa donde,
  required Complemento complemento,
}) => mostrarCuadro(context, _Corregir(donde: donde, complemento: complemento));

Future<DetalleDeComplemento?> mostrarCancelarComplemento(
  BuildContext context, {
  required DondeSeComplementa donde,
  required Complemento complemento,
}) => mostrarCuadro(context, _Cancelar(donde: donde, complemento: complemento));

String _subtitulo(Complemento k) => '${k.nombre} · ${k.cliente} · pago ${k.folioDelPago}';

mixin _CuadroDeComplemento<W extends StatefulWidget> on CuadroQueGuarda<W> {
  DondeSeComplementa get donde;

  @override
  String get llave => 'complemento';

  @override
  GuardiaDeSalida get guardia => donde.guardia;

  Widget campo(
    String cual,
    String etiqueta,
    TextEditingController texto, {
    required int maximo,
    String? falta,
  }) => RisegTextField(
    key: Key('complemento-$cual'),
    label: etiqueta,
    controller: texto,
    errorText: falta,
    inputFormatters: [LengthLimitingTextInputFormatter(maximo)],
    onChanged: (_) => setState(() {}),
  );

  Widget campoDeLaFecha(
    DiaDeNegocio? fecha, {
    required DiaDeNegocio recibido,
    required String? falta,
    required ValueChanged<DiaDeNegocio> alCambiar,
  }) => RisegDateField(
    key: const Key('complemento-timbrado'),
    label: '¿Cuándo se timbró?',
    value: fecha?.comoFechaLocal,
    errorText: falta,
    // NO SE PUDO TIMBRAR antes de recibir el dinero.
    firstDate: recibido.comoFechaLocal,
    lastDate: DiaDeNegocio.hoy().comoFechaLocal,
    onChanged: (v) => alCambiar(DiaDeNegocio.deFechaLocal(v)),
  );
}

// ===========================================================================
// Registrar
// ===========================================================================

class _Registrar extends StatefulWidget {
  const _Registrar({required this.donde, required this.pago, required this.elegir});

  final DondeSeComplementa donde;
  final PagoPorComplementar pago;
  final SelectorDeArchivo elegir;

  @override
  State<_Registrar> createState() => _RegistrarState();
}

class _RegistrarState extends State<_Registrar>
    with DeclaraSuTrabajoSinGuardar<_Registrar>, CuadroQueGuarda, _CuadroDeComplemento {
  static final _formatoFiscal = RegExp(
    r'^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$',
  );

  PagoPorComplementar get _pago => widget.pago;

  final _fiscal = TextEditingController();
  final _serie = TextEditingController();
  final _folio = TextEditingController();
  late final _importe = TextEditingController(text: textoDeMenores(_pago.menores));
  final _notas = TextEditingController();
  DiaDeNegocio? _timbrado;

  ArchivoElegido? _xml;
  ArchivoElegido? _pdf;
  ComplementoLeido? _leido;
  String? _falloDelXml;
  bool _leyendo = false;

  late final String _alAbrir;

  String get _escrito => [
    for (final c in [_fiscal, _serie, _folio, _importe, _notas]) c.text,
    _timbrado?.enTexto,
    _xml?.nombre,
    _pdf?.nombre,
  ].join('|');

  @override
  DondeSeComplementa get donde => widget.donde;

  @override
  String get queSePierde => 'el complemento que estabas registrando';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
  }

  @override
  void dispose() {
    for (final c in [_fiscal, _serie, _folio, _importe, _notas]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _subirXml() async {
    final archivo = await widget.elegir(ClaseDeArchivo.xml.extensiones);

    if (archivo == null || !mounted) return;

    setState(() {
      _leyendo = true;
      _falloDelXml = null;
    });

    final leido = await donde.repositorio.leerXml(
      empresaId: donde.empresaId,
      pagoId: _pago.pagoId,
      archivo: archivo,
    );

    if (!mounted) return;

    setState(() {
      _leyendo = false;
      leido.when(
        ok: (k) {
          _xml = archivo;
          _leido = k;
          _fiscal.text = k.folioFiscal;
          // LA SERIE Y EL FOLIO VAN JUNTOS: si cambió el archivo, no queda la del anterior.
          _serie.text = k.serie ?? '';
          _folio.text = k.folio ?? '';
          _timbrado = k.timbrado;
          _importe.text = textoDeMenores(k.importeMenores);
        },
        failure: (f) => _falloDelXml = MensajesHumanos.deMutacion(f),
      );
    });
  }

  Future<void> _elegirPdf() async {
    final elegido = await widget.elegir(ClaseDeArchivo.pdf.extensiones);

    if (elegido != null && mounted) setState(() => _pdf = elegido);
  }

  // =========================================================================
  // Guardar
  // =========================================================================

  int? get _importeEscrito => menoresDeTexto(_importe.text);
  String get _fiscalEscrito => _fiscal.text.trim().toUpperCase();

  Map<String, String> get _faltas => !conFaltas
      ? const {}
      : {
          if (_fiscalEscrito.isEmpty)
            'fiscal': 'Escribe el folio fiscal.'
          else if (!_formatoFiscal.hasMatch(_fiscalEscrito))
            'fiscal': 'No está completo: son 32 letras y números separados por guiones.',
          if (_timbrado == null) 'timbrado': 'Falta la fecha en que se timbró.',
          if ((_importeEscrito ?? 0) == 0) 'importe': 'Escribe el importe del complemento.',
        };

  @override
  bool get listo => _faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final hecho = await donde.repositorio.registrar(
      empresaId: donde.empresaId,
      pago: _pago,
      folioFiscal: _fiscalEscrito,
      serie: textoONada(_serie),
      folio: textoONada(_folio),
      timbrado: _timbrado!,
      importeMenores: _importeEscrito!,
      observaciones: textoONada(_notas),
    );

    if (!mounted) return;

    await hecho.when(
      failure: (f) async => seRechazo(f),
      ok: (d) async {
        final guardado = await _guardarArchivos(d);

        if (mounted) cerrarCon(guardado);
      },
    );
  }

  /// El complemento **ya quedó**: si un archivo no sube se dice, y no se pierde lo registrado.
  Future<ComplementoGuardado> _guardarArchivos(DetalleDeComplemento registrado) async {
    var detalle = registrado;
    final avisos = <String>[];

    for (final (clase, archivo) in [(ClaseDeArchivo.xml, _xml), (ClaseDeArchivo.pdf, _pdf)]) {
      if (archivo == null) continue;

      final subido = await donde.repositorio.subirArchivo(
        empresaId: donde.empresaId,
        complementoId: registrado.complemento.id,
        clase: clase,
        archivo: archivo,
      );

      subido.when(
        ok: (d) => detalle = d,
        failure: (f) => avisos.add(
          'su ${clase.codigo.toUpperCase()} no se guardó: ${MensajesHumanos.deMutacion(f)}',
        ),
      );
    }

    return (
      detalle: detalle,
      aviso: avisos.isEmpty
          ? null
          : '${registrado.complemento.nombre} quedó registrado, pero ${avisos.join(' Y ')} '
                'Agrégalo en «Archivos».',
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;
    String dinero(int m) => importeEnPantalla(m, _pago.moneda);

    return cuadro(
      titulo: 'Registrar el complemento',
      subtitulo: [
        _pago.folio,
        _pago.cliente,
        dinero(_pago.menores),
        fechaDeNegocioCorta(_pago.recibido),
      ].join(' · '),
      boton: 'Registrar el complemento',
      sePuede: !_leyendo,
      cuerpo: [
        _elXml(),
        ..._corresponde(dinero),
        campo(
          'fiscal',
          'Folio fiscal',
          _fiscal,
          maximo: 36,
          falta: faltas['fiscal'],
        ),
        EnFila([
          campo('serie', 'Serie · opcional', _serie, maximo: 25),
          campo('folio', 'Folio · opcional', _folio, maximo: 40),
        ]),
        EnFila([
          campoDeLaFecha(
            _timbrado,
            recibido: _pago.recibido,
            falta: faltas['timbrado'],
            alCambiar: (d) => setState(() => _timbrado = d),
          ),
          RisegTextField(
            key: const Key('complemento-importe'),
            label: 'Importe${_pago.moneda == 'MXN' ? '' : ' · ${_pago.moneda}'}',
            controller: _importe,
            errorText: faltas['importe'],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            onChanged: (_) => setState(() {}),
          ),
        ]),
        EnFila([
          ArchivoPorGuardar(
            etiqueta: 'PDF · opcional',
            boton: 'Elegir el PDF',
            llave: const Key('complemento-pdf'),
            llaveDeQuitar: const Key('complemento-quitar-pdf'),
            nombre: _pdf?.nombre,
            alElegir: guardando ? null : _elegirPdf,
            alQuitar: guardando ? null : () => setState(() => _pdf = null),
          ),
          campo('notas', 'Observaciones · opcional', _notas, maximo: 1000),
        ]),
        if (_pago.sinAplicarMenores > 0)
          CajaDeAviso(
            key: const Key('complemento-sobra'),
            mensaje:
                'A este pago le sobran ${dinero(_pago.sinAplicarMenores)} sin aplicar, y con el '
                'complemento puesto ya no se podrán aplicar. Si van a otra factura, aplícalos '
                'antes. Después tendrías que cancelar este complemento y registrar el que lo '
                'sustituye.',
          ),
        const CajaDeAviso(
          mensaje:
              'Al registrarlo, el pago queda bloqueado. Su importe, fecha, forma y reparto ya no '
              'cambian mientras el complemento siga vigente.',
        ),
      ],
    );
  }

  /// **Avisa y no impide**: el complemento ya se timbró, y manda.
  List<Widget> _corresponde(String Function(int) dinero) {
    final leido = _leido;
    final escrito = _importeEscrito;
    final esElDelXml =
        leido != null &&
        leido.folioFiscal == _fiscalEscrito &&
        leido.importeMenores == escrito;

    if (esElDelXml) {
      return leido.avisos.isEmpty
          ? const [
              Coincide(
                'Corresponde a este pago: mismo cliente, mismas facturas y mismo importe.',
              ),
            ]
          : [for (final a in leido.avisos) CajaDeAviso(mensaje: a)];
    }

    final diferencia = (escrito ?? _pago.menores) - _pago.menores;

    return [
      if (diferencia != 0)
        CajaDeAviso(
          key: const Key('complemento-diferencia'),
          mensaje:
              'Son ${dinero(diferencia.abs())} ${diferencia > 0 ? 'más' : 'menos'} que lo que este '
              'pago cubre de facturas en parcialidades o diferidas, ${dinero(_pago.menores)}. Se '
              'puede registrar así: revisa que el importe esté bien.',
        ),
    ];
  }

  Widget _elXml() {
    final colors = context.colors;

    return RecuadroAzul(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            spacing: AppSpacing.md,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Sube el XML y se llena solo', style: AppTypography.heading3),
                    Text(
                      switch (_xml) {
                        final x? => '${x.nombre} · leído',
                        null =>
                          'También puedes escribir los datos. Seventra no timbra: aquí anotas el '
                              'complemento que ya sacaste.',
                      },
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              RisegButton(
                key: const Key('complemento-subir-xml'),
                label: _xml == null ? 'Subir XML' : 'Cambiar',
                variant: RisegButtonVariant.secondary,
                loading: _leyendo,
                onPressed: guardando ? null : _subirXml,
              ),
            ],
          ),
          if (_falloDelXml case final f?)
            Text(
              f,
              key: const Key('complemento-xml-fallo'),
              style: AppTypography.caption.copyWith(color: colors.error),
            ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Corregir
// ===========================================================================

class _Corregir extends StatefulWidget {
  const _Corregir({required this.donde, required this.complemento});

  final DondeSeComplementa donde;
  final Complemento complemento;

  @override
  State<_Corregir> createState() => _CorregirState();
}

class _CorregirState extends State<_Corregir>
    with DeclaraSuTrabajoSinGuardar<_Corregir>, CuadroQueGuarda, _CuadroDeComplemento {
  Complemento get _k => widget.complemento;

  late final _serie = TextEditingController(text: _k.serie);
  late final _folio = TextEditingController(text: _k.folio);
  late final _notas = TextEditingController(text: _k.observaciones);
  final _motivo = TextEditingController();
  late DiaDeNegocio _timbrado = _k.timbrado;

  @override
  DondeSeComplementa get donde => widget.donde;

  @override
  String get queSePierde => 'la corrección del complemento';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo &&
      (_serie.text != (_k.serie ?? '') ||
          _folio.text != (_k.folio ?? '') ||
          _notas.text != (_k.observaciones ?? '') ||
          _timbrado != _k.timbrado ||
          _motivo.text.isNotEmpty);

  @override
  bool get listo => _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    for (final c in [_serie, _folio, _notas, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await donde.repositorio.corregir(
      empresaId: donde.empresaId,
      complemento: _k,
      datos: (
        serie: textoONada(_serie),
        folio: textoONada(_folio),
        timbrado: _timbrado,
        observaciones: textoONada(_notas),
      ),
      motivo: _motivo.text.trim(),
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) => cuadro(
    titulo: 'Corregir el complemento',
    subtitulo: _subtitulo(_k),
    boton: 'Guardar la corrección',
    cuerpo: [
      const CajaDeAviso(
        tono: TonoDeAviso.info,
        mensaje:
            'El folio fiscal y el importe no se corrigen. Si están mal, cancela este complemento '
            'y registra el correcto.',
      ),
      EnFila([
        campo('serie', 'Serie · opcional', _serie, maximo: 25),
        campo('folio', 'Folio · opcional', _folio, maximo: 40),
      ]),
      EnFila([
        campoDeLaFecha(
          _timbrado,
          recibido: _k.recibido,
          falta: null,
          alCambiar: (d) => setState(() => _timbrado = d),
        ),
        campo('notas', 'Observaciones · opcional', _notas, maximo: 1000),
      ]),
      campoDelMotivo('¿Por qué se corrige?', _motivo),
    ],
  );
}

// ===========================================================================
// Cancelar
// ===========================================================================

class _Cancelar extends StatefulWidget {
  const _Cancelar({required this.donde, required this.complemento});

  final DondeSeComplementa donde;
  final Complemento complemento;

  @override
  State<_Cancelar> createState() => _CancelarState();
}

class _CancelarState extends State<_Cancelar>
    with DeclaraSuTrabajoSinGuardar<_Cancelar>, CuadroQueGuarda, _CuadroDeComplemento {
  final _motivo = TextEditingController();

  @override
  DondeSeComplementa get donde => widget.donde;

  @override
  String get queSePierde => 'la cancelación del complemento';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.isNotEmpty;

  @override
  bool get listo => _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final hecho = await donde.repositorio.cancelar(
      empresaId: donde.empresaId,
      complemento: widget.complemento,
      motivo: _motivo.text.trim(),
    );

    if (!mounted) return;

    hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) => cuadro(
    titulo: 'Cancelar el complemento',
    subtitulo: _subtitulo(widget.complemento),
    boton: 'Cancelar el complemento',
    salir: 'Volver',
    destruye: true,
    cuerpo: [
      const CajaDeAviso(
        mensaje:
            'No se puede deshacer. Aquí solo queda anotado: la cancelación ante el SAT se hace en '
            'tu portal de facturación.',
      ),
      RecuadroAzul(
        hijo: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Qué pasa después', style: AppTypography.heading3),
            Text(
              'El pago ${widget.complemento.folioDelPago} se desbloquea y vuelve a Pendientes. '
              'Podrás registrar el complemento que lo sustituye.',
              style: AppTypography.body,
            ),
          ],
        ),
      ),
      campoDelMotivo(
        '¿Por qué se cancela?',
        _motivo,
        ayuda: 'El complemento y sus archivos se conservan en la pestaña «Cancelados».',
      ),
    ],
  );
}

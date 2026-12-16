import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import '../modelos/emision.dart';
import 'piezas_de_documento.dart';

/// Cómo quedó, y si algo se quedó a medias: la factura se registró y su XML no subió.
typedef EmisionGuardada = ({DocumentoPorEmitir documento, String? aviso});

/// **«Registrar la emisión»** (f3-1) y **«Corregir los datos de la emisión»** (f3-5): los mismos
/// campos. Al corregir se agrega el motivo y ya no se toca cuándo se espera el pago.
Future<EmisionGuardada?> mostrarEmision(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required DocumentoPorEmitir documento,
  required GuardiaDeSalida guardia,
  required SelectorDeArchivo elegir,
}) => showDialog<EmisionGuardada>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _Emision(
    repositorio: repositorio,
    empresaId: empresaId,
    documento: documento,
    guardia: guardia,
    elegir: elegir,
  ),
);

class _Emision extends StatefulWidget {
  const _Emision({
    required this.repositorio,
    required this.empresaId,
    required this.documento,
    required this.guardia,
    required this.elegir,
  });

  final DocumentosRepositorioHttp repositorio;
  final String empresaId;
  final DocumentoPorEmitir documento;
  final GuardiaDeSalida guardia;
  final SelectorDeArchivo elegir;

  @override
  State<_Emision> createState() => _EmisionState();
}

class _EmisionState extends State<_Emision> with DeclaraSuTrabajoSinGuardar<_Emision> {
  static final _formatoFiscal = RegExp(
    r'^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$',
  );

  DocumentoPorEmitir get _d => widget.documento;
  EmisionDelDocumento? get _actual => _d.emision;
  bool get _corrige => _actual != null;
  int? get _esperado => _d.cuenta.totalMenores;

  late final _folio = TextEditingController(text: _actual?.folio);
  late final _fiscal = TextEditingController(text: _actual?.folioFiscal);
  late final _importe = TextEditingController(
    text: switch (_actual?.importeMenores ?? _esperado) {
      final m? => textoDeMenores(m),
      null => '',
    },
  );
  late final _notas = TextEditingController(text: _actual?.observaciones);
  final _motivo = TextEditingController();
  late DiaDeNegocio? _fecha = _actual?.fecha;
  late DiaDeNegocio? _sePaga = _d.fechas.last.fecha;

  late final String _alAbrir;

  /// Para saber si se escribió algo, comparado con lo que traía.
  String get _escrito => [
    _folio.text,
    _fiscal.text,
    _importe.text,
    _notas.text,
    _motivo.text,
    _fecha?.enTexto,
    _sePaga?.enTexto,
  ].join('|');

  ArchivoElegido? _xml;
  FacturaLeida? _leida;
  String? _falloDelXml;
  bool _leyendo = false;

  /// Cuándo tocaría el pago si se emitió en [_fecha], según la regla del servicio.
  DiaDeNegocio? _pagoSegunRegla;
  int _lectura = 0;

  bool _guardando = false;
  bool _mostrarFaltas = false;
  String? _rechazo;

  @override
  void initState() {
    super.initState();
    _alAbrir = _escrito;
  }

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'los datos de la emisión';

  @override
  bool get hayCambiosSinGuardar => _escrito != _alAbrir;

  @override
  void dispose() {
    for (final c in [_folio, _fiscal, _importe, _notas, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  // =========================================================================
  // El XML
  // =========================================================================

  Future<void> _subirXml() async {
    final archivo = await widget.elegir(ClaseDeArchivo.xml.extensiones);

    if (archivo == null || !mounted) return;

    setState(() {
      _leyendo = true;
      _falloDelXml = null;
    });

    final leida = await widget.repositorio.leerXml(
      empresaId: widget.empresaId,
      documentoId: _d.id,
      archivo: archivo,
    );

    if (!mounted) return;

    setState(() => _leyendo = false);
    leida.when(
      ok: (f) {
        setState(() {
          _xml = archivo;
          _leida = f;
          // SIN FOLIO EN LA FACTURA se queda lo que haya escrito la persona.
          if (f.folio case final folio?) _folio.text = folio;
          _fiscal.text = f.folioFiscal;
          _importe.text = textoDeMenores(f.importeMenores);
        });
        _cambiarFecha(f.fecha);
      },
      failure: (f) => setState(() => _falloDelXml = MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _cambiarFecha(DiaDeNegocio fecha) async {
    final lectura = ++_lectura;

    setState(() {
      _fecha = fecha;
      _pagoSegunRegla = null;
    });

    if (_corrige || fecha == _d.fechas.first.fecha) return;

    final dependen = await widget.repositorio.fechasQueDependen(
      empresaId: widget.empresaId,
      documentoId: _d.id,
      lugar: _d.fechas.first.lugar,
      fecha: fecha,
    );

    if (!mounted || lectura != _lectura) return;

    // SI NO SE PUDO PREGUNTAR, no se ofrece nada: la fecha del documento sigue puesta.
    dependen.when(
      ok: (f) => setState(
        () => _pagoSegunRegla = f
            .where((x) => x.lugar == _d.fechas.last.lugar)
            .firstOrNull
            ?.nueva,
      ),
      failure: (_) {},
    );
  }

  // =========================================================================
  // Guardar
  // =========================================================================

  int? get _importeEscrito => menoresDeTexto(_importe.text);

  String? get _fiscalEscrito {
    final texto = _fiscal.text.trim().toUpperCase();

    return texto.isEmpty ? null : texto;
  }

  String? get _notasEscritas => _notas.text.trim().isEmpty ? null : _notas.text.trim();

  Map<String, String> get _faltas => _mostrarFaltas
      ? {
          if (_folio.text.trim().isEmpty) 'folio': 'Escribe el folio.',
          if (_fecha == null) 'fecha': 'Falta la fecha en que se emitió.',
          if (_importeEscrito == null) 'importe': 'Escribe el total, en pesos.',
          if (_fiscalEscrito case final f? when !_formatoFiscal.hasMatch(f))
            'fiscal': 'No está completo: son 32 letras y números separados por guiones.',
          if (!_corrige && _sePaga == null) 'pago': 'Falta cuándo se espera el pago.',
          if (_corrige && _motivo.text.trim().isEmpty) 'motivo': 'Escribe por qué se corrige.',
        }
      : const {};

  Future<void> _guardar() async {
    setState(() {
      _mostrarFaltas = true;
      _rechazo = null;
    });

    if (_faltas.isNotEmpty) return;

    setState(() => _guardando = true);

    final hecho = _corrige
        ? await widget.repositorio.corregirEmision(
            widget.empresaId,
            _d,
            folio: _folio.text.trim(),
            folioFiscal: _fiscalEscrito,
            fecha: _fecha!,
            importeMenores: _importeEscrito!,
            observaciones: _notasEscritas,
            motivo: _motivo.text.trim(),
          )
        : await widget.repositorio.emitir(
            widget.empresaId,
            _d,
            folio: _folio.text.trim(),
            folioFiscal: _fiscalEscrito,
            fecha: _fecha!,
            importeMenores: _importeEscrito!,
            observaciones: _notasEscritas,
            sePaga: _sePaga!,
          );

    if (!mounted) return;

    await hecho.when(
      ok: (d) async {
        final aviso = await _guardarElXml();

        if (mounted) Navigator.of(context).pop((documento: d, aviso: aviso));
      },
      failure: (f) async => setState(() {
        _guardando = false;
        _rechazo = MensajesHumanos.deMutacion(f);
      }),
    );
  }

  /// La emisión **ya quedó**: si el archivo no sube se dice, y no se pierde lo registrado.
  Future<String?> _guardarElXml() async {
    final xml = _xml;
    if (xml == null) return null;

    final subido = await widget.repositorio.subirArchivo(
      empresaId: widget.empresaId,
      documentoId: _d.id,
      clase: ClaseDeArchivo.xml,
      archivo: xml,
    );

    return subido.when(
      ok: (_) => null,
      failure: (f) =>
          'La factura quedó registrada, pero su XML no se guardó: '
          '${MensajesHumanos.deMutacion(f)} Agrégalo en «Archivos».',
    );
  }

  Future<void> _cancelar() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;
    final delDocumento = _d.esFactura ? 'de la factura' : 'del recibo';
    final hoy = DiaDeNegocio.hoy().comoFechaLocal;

    final fiscal = RisegTextField(
      key: const Key('emision-fiscal'),
      label: 'Folio fiscal · opcional',
      controller: _fiscal,
      errorText: faltas['fiscal'],
      onChanged: (_) => setState(() {}),
    );
    final notas = RisegTextField(
      key: const Key('emision-notas'),
      label: 'Observaciones · opcional',
      controller: _notas,
      helperText: _d.esFactura ? null : 'Se imprimen en el recibo.',
      inputFormatters: [LengthLimitingTextInputFormatter(1000)],
      onChanged: (_) => setState(() {}),
    );
    final importe = RisegTextField(
      key: const Key('emision-importe'),
      label: 'Total $delDocumento${(_d.cuenta.ivaMenores ?? 0) == 0 ? '' : ', con IVA'}',
      controller: _importe,
      errorText: faltas['importe'],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      onChanged: (_) => setState(() {}),
    );

    return CuadroDeDocumento(
      titulo: _corrige ? 'Corregir los datos de la emisión' : 'Registrar la emisión',
      subtitulo: subtituloDe(_d),
      aviso: _rechazo,
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          if (!_corrige && _d.esFactura) _elXml(),
          EnFila([
            RisegTextField(
              key: const Key('emision-folio'),
              label: 'Folio $delDocumento',
              controller: _folio,
              errorText: faltas['folio'],
              inputFormatters: [LengthLimitingTextInputFormatter(60)],
              onChanged: (_) => setState(() {}),
            ),
            RisegDateField(
              key: const Key('emision-fecha'),
              label: 'Fecha en que se emitió',
              value: _fecha?.comoFechaLocal,
              errorText: faltas['fecha'],
              lastDate: hoy,
              onChanged: (v) => _cambiarFecha(DiaDeNegocio.deFechaLocal(v)),
            ),
          ]),
          if (_d.esFactura)
            _corrige && _fiscalEscrito != null
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.md,
                    children: [
                      Expanded(child: fiscal),
                      AlturaDelCampo(
                        RisegButton(
                          key: const Key('emision-quitar-fiscal'),
                          label: 'Quitar',
                          variant: RisegButtonVariant.secondary,
                          onPressed: () => setState(_fiscal.clear),
                        ),
                      ),
                    ],
                  )
                : fiscal,
          if (_corrige)
            EnFila([importe, notas])
          else ...[
            EnFila([
              importe,
              RisegDateField(
                key: const Key('emision-pago'),
                label: 'Se espera el pago',
                value: _sePaga?.comoFechaLocal,
                errorText: faltas['pago'],
                onChanged: (v) => setState(() => _sePaga = DiaDeNegocio.deFechaLocal(v)),
              ),
            ]),
            if (_pagoSegunRegla case final p? when p != _sePaga)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('emision-pago-segun-regla'),
                  onPressed: () => setState(() => _sePaga = p),
                  child: Text(
                    'Emitida ese día, el pago tocaría el ${fechaDeNegocioCorta(p)}. Usar esa fecha',
                  ),
                ),
              ),
          ],
          _comparacion(),
          if (_corrige) ...[
            if (_loQueSeDebe() case final cambio?) cambio,
            RisegTextField(
              key: const Key('emision-motivo'),
              label: '¿Por qué se corrige?',
              controller: _motivo,
              errorText: faltas['motivo'],
              helperText: 'Se guarda lo anterior, lo nuevo, quién lo cambió y por qué.',
              inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
              onChanged: (_) => setState(() {}),
            ),
          ] else ...[
            notas,
            if (_importeEscrito case final m? when _sePaga != null)
              CajaDeAviso(
                tono: TonoDeAviso.info,
                mensaje:
                    'Al registrarla quedan ${importeEnPantalla(m, _d.cuenta.moneda)} por cobrar '
                    'a ${_d.cliente}, con vencimiento el ${fechaDeNegocioCorta(_sePaga!)}. '
                    '${_d.esFactura ? 'Seventra no timbra: aquí anotas la factura que ya sacaste.' : ''}',
              ),
          ],
        ],
      ),
      botones: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: _guardando ? null : _cancelar,
        ),
        RisegButton(
          key: const Key('emision-guardar'),
          label: _corrige ? 'Guardar la corrección' : 'Registrar la emisión',
          loading: _guardando,
          onPressed: _leyendo ? null : _guardar,
        ),
      ],
    );
  }

  Widget _elXml() {
    final colors = context.colors;
    final muda = AppTypography.caption.copyWith(color: colors.textMuted);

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
                    Text(
                      _xml == null ? '¿Tienes el XML de la factura?' : 'Se llenó con ${_xml!.nombre}',
                      style: AppTypography.heading3,
                    ),
                    Text(
                      _xml == null
                          ? 'Súbelo y se llenan solos el folio, el folio fiscal, la fecha y el '
                                'importe. También puedes escribirlos.'
                          : 'Revisa los datos. El archivo se guarda con el documento al registrar.',
                      style: muda,
                    ),
                  ],
                ),
              ),
              RisegButton(
                key: const Key('emision-subir-xml'),
                label: _xml == null ? 'Subir XML' : 'Cambiar',
                variant: RisegButtonVariant.secondary,
                loading: _leyendo,
                onPressed: _guardando ? null : _subirXml,
              ),
            ],
          ),
          if (_falloDelXml case final f?)
            Text(
              f,
              key: const Key('emision-xml-fallo'),
              style: AppTypography.caption.copyWith(color: colors.error),
            ),
          for (final aviso in _leida?.avisos ?? const <String>[]) CajaDeAviso(mensaje: aviso),
        ],
      ),
    );
  }

  /// **Avisa y no impide**: la factura ya existe, y manda.
  Widget _comparacion() {
    final c = _d.cuenta;
    final escrito = _importeEscrito;

    if (escrito == null) return const SizedBox.shrink();

    final esperado = _esperado;
    if (esperado == null) {
      return const CajaDeAviso(
        tono: TonoDeAviso.info,
        mensaje: 'Este documento no tiene un total esperado con qué compararlo.',
      );
    }

    final diferencia = escrito - esperado;
    String dinero(int? m) => importeEnPantalla(m, c.moneda);

    if (diferencia != 0) {
      return CajaDeAviso(
        key: const Key('emision-diferencia'),
        mensaje:
            'Son ${dinero(diferencia.abs())} ${diferencia > 0 ? 'más' : 'menos'} que lo esperado, '
            '${dinero(esperado)}. Se puede registrar así: revisa que el total esté bien.',
      );
    }

    return Coincide(
      (c.ivaMenores ?? 0) == 0
          ? 'Coincide con lo esperado: ${dinero(esperado)}'
          : 'Coincide con lo esperado: ${dinero(c.subtotalMenores)} + IVA ${dinero(c.ivaMenores)} '
                '= ${dinero(esperado)}',
    );
  }

  /// Lo que cambia en la cuenta. Nulo si el importe queda igual.
  Widget? _loQueSeDebe() {
    final cuenta = _d.porCobrar;
    final nuevo = _importeEscrito;

    if (cuenta == null || nuevo == null || nuevo == _actual!.importeMenores) return null;

    final colors = context.colors;

    if (cuenta.cancelada) {
      return const CajaDeAviso(
        mensaje: 'La cuenta por cobrar se canceló: el importe ya no se puede corregir.',
      );
    }

    if (cuenta.tienePagos) {
      return const CajaDeAviso(
        mensaje: 'Ya hay un pago aplicado a esta cuenta: el importe ya no se puede corregir.',
      );
    }

    return RecuadroAzul(
      key: const Key('emision-lo-que-se-debe'),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('También cambia lo que se debe', style: AppTypography.heading3),
          AntesYDespues(
            'Por cobrar:',
            antes: importeEnPantalla(cuenta.saldoMenores, cuenta.moneda),
            despues: importeEnPantalla(nuevo, cuenta.moneda),
          ),
          Text(
            'Se puede porque todavía no tiene pagos.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}

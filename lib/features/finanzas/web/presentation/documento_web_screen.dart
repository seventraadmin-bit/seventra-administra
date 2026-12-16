import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/modelos/cobro.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../comercial/web/presentation/datos_para_facturar.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'archivos_e_historial.dart';
import 'cuenta_de_la_falta.dart';
import 'datos_que_faltan.dart';
import 'dialogo_de_ajuste.dart';
import 'dialogo_de_ajuste_emitido.dart';
import 'dialogo_de_emision.dart';
import 'dialogo_de_envio.dart';
import 'dialogo_de_falta.dart';
import 'dialogo_de_fecha.dart';
import 'dialogo_de_recalculo.dart';
import 'documento_emitido.dart';
import 'piezas_de_documento.dart';

/// **UN DOCUMENTO DE LA AGENDA** (f2-3): cuándo se emite, qué se cobra y cuánto se espera. Ya
/// emitido (f3-3): qué factura es, a quién se envió y cuánto se debe por ella.
///
/// Todo acto contesta el documento como quedó, así que la pantalla **pinta lo que el servidor
/// guardó** y no lo que se tecleó.
class DocumentoWebScreen extends StatefulWidget {
  const DocumentoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.documentoId,
    required this.puedeCorregir,
    required this.esAdministrador,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    required this.alAbrirCliente,
    required this.alVerCuenta,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final DocumentosRepositorioHttp repositorio;
  final String empresaId;
  final String documentoId;
  final bool puedeCorregir;

  /// Para corregir el ajuste de uno ya emitido, que es sólo suyo.
  final bool esAdministrador;

  final GuardiaDeSalida guardia;
  final VoidCallback alVolver;

  /// A completar los datos fiscales que faltan.
  final ValueChanged<String> alAbrirCliente;

  /// A su cuenta por cobrar. Nulo si no puede consultarlas.
  final ValueChanged<String>? alVerCuenta;

  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  /// Su folio, para el rastro.
  final void Function(String id, String nombre) alConocerElNombre;

  @override
  State<DocumentoWebScreen> createState() => _DocumentoWebScreenState();
}

class _DocumentoWebScreenState extends State<DocumentoWebScreen> {
  DocumentoPorEmitir? _documento;
  Failure? _fallo;
  bool _trabajando = false;

  /// Cuántos archivos se han subido aquí: el documento no cambia de versión, y el historial sí
  /// crece.
  int _subidos = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(DocumentoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.documentoId != widget.documentoId) {
      _documento = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.documentoId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.ver(empresaId: widget.empresaId, documentoId: id);

    if (!mounted || id != widget.documentoId) return;

    leido.when(ok: _poner, failure: (f) => setState(() => _fallo = f));
  }

  void _poner(DocumentoPorEmitir d) {
    setState(() => _documento = d);
    widget.alConocerElNombre(d.id, d.folio);
  }

  // =========================================================================
  // Los actos
  // =========================================================================

  Future<void> _hacer(
    Future<Result<DocumentoPorEmitir>> Function(DocumentoPorEmitir d) acto,
    String hecho,
  ) async {
    setState(() => _trabajando = true);

    final resultado = await acto(_documento!);

    if (!mounted) return;

    setState(() => _trabajando = false);
    resultado.when(
      ok: (d) {
        _poner(d);
        RisegFeedback.showSuccess(context, hecho);
      },
      failure: (f) {
        RisegFeedback.showError(context, MensajesHumanos.deMutacion(f));

        // ALGUIEN MÁS LO MOVIÓ: lo que se ve ya no es lo que hay.
        if (f is ApiHttpFailure && f.statusCode == 409) _cargar();
      },
    );
  }

  Future<void> _conMotivo({
    required String titulo,
    required String advertencia,
    required String confirmar,
    required Future<Result<DocumentoPorEmitir>> Function(DocumentoPorEmitir d, String motivo)
    acto,
    required String hecho,
  }) async {
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: titulo,
      advertencia: advertencia,
      etiquetaMotivo: '¿Por qué?',
      confirmarLabel: confirmar,
      cancelarLabel: 'Volver',
      errorMotivoRequerido: 'Escribe por qué.',
    );

    if (motivo == null || !mounted) return;

    await _hacer((d) => acto(d, motivo), hecho);
  }

  Future<void> _noSeRequiere() => _conMotivo(
    titulo: '¿No se requiere este documento?',
    advertencia:
        'Es para cuando este mes no había que sacarlo. Deja de contar como pendiente.',
    confirmar: 'No se requiere',
    acto: (d, motivo) =>
        widget.repositorio.noSeRequiere(widget.empresaId, d, motivo: motivo),
    hecho: 'El documento quedó como «No se requiere».',
  );

  Future<void> _cancelar() => _conMotivo(
    titulo: '¿Cancelar este documento?',
    advertencia:
        'Es para cuando se preparó mal. Esos días quedan libres y se puede crear otro.',
    confirmar: 'Cancelar el documento',
    acto: (d, motivo) => widget.repositorio.cancelar(widget.empresaId, d, motivo: motivo),
    hecho: 'El documento se canceló.',
  );

  Future<void> _quitarFalta(FaltaDelDocumento falta) => _conMotivo(
    titulo: '¿Quitar esta falta?',
    advertencia:
        '${falta.linea}, ${fechaDeNegocioCorta(falta.dia)}: ${queFalto(falta)}. Se deja de '
        'descontar ${importeEnPantalla(falta.descuentoMenores, falta.moneda)}.',
    confirmar: 'Quitar la falta',
    acto: (d, motivo) => widget.repositorio.quitarFalta(
      widget.empresaId,
      d,
      faltaId: falta.id,
      motivo: motivo,
    ),
    hecho: 'La falta se quitó.',
  );

  Future<void> _capturarFalta() => mostrarCapturarFalta(
    context,
    repositorio: widget.repositorio,
    empresaId: widget.empresaId,
    documento: _documento!,
    guardia: widget.guardia,
    alGuardar: (d) {
      if (mounted) _poner(d);
    },
  );

  Future<void> _ponerLoQueDevuelva(
    Future<DocumentoPorEmitir?> cuadro,
    String hecho,
  ) async {
    final documento = await cuadro;

    if (documento == null || !mounted) return;

    _poner(documento);
    RisegFeedback.showSuccess(context, hecho);
  }

  void _cambiarFecha() => _ponerLoQueDevuelva(
    mostrarCambiarFecha(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      documento: _documento!,
      guardia: widget.guardia,
    ),
    'La fecha cambió sólo en este documento.',
  );

  void _cambiarAjuste() => _ponerLoQueDevuelva(
    mostrarAjuste(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      documento: _documento!,
      guardia: widget.guardia,
    ),
    'El ajuste quedó guardado.',
  );

  void _recalcular() => _ponerLoQueDevuelva(
    mostrarRecalculo(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      documento: _documento!,
    ),
    'El documento se volvió a calcular.',
  );

  // --- De la emisión en adelante --------------------------------------------

  Future<void> _emitir() async {
    final d = _documento!;

    // SE DICE ANTES DE CAPTURAR: enterarse al guardar sería haber escrito todo en balde.
    if (d.esFactura && datosQueExigeElSat(d).any((x) => x.$2 == null)) {
      final completar = await mostrarDatosQueFaltan(context, d);

      if (completar && mounted) widget.alAbrirCliente(d.clienteId);
      return;
    }

    await _abrirEmision(d.esFactura ? 'La factura quedó registrada.' : 'El recibo quedó registrado.');
  }

  Future<void> _abrirEmision(String hecho) async {
    final guardada = await mostrarEmision(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      documento: _documento!,
      guardia: widget.guardia,
      elegir: widget.elegir,
    );

    if (guardada == null || !mounted) return;

    _poner(guardada.documento);

    if (guardada.aviso case final a?) {
      RisegFeedback.showError(context, a);
    } else {
      RisegFeedback.showSuccess(context, hecho);
    }
  }

  void _enviar() => _ponerLoQueDevuelva(
    mostrarEnvio(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      documento: _documento!,
      guardia: widget.guardia,
    ),
    'El envío quedó anotado.',
  );

  Future<void> _aceptar() async {
    final d = _documento!;
    final si = await RisegDialog.showConfirmation(
      context: context,
      title: '¿El cliente ya aceptó ${d.cual}?',
      message:
          '${d.envio == null ? 'No has anotado el envío, y después ya no se podrá. ' : ''}'
          'Desde aquí ya no se corrigen los datos de la emisión ni del envío.',
      confirmLabel: 'Sí, ya ${d.esFactura ? 'la' : 'lo'} aceptó',
      cancelLabel: 'Todavía no',
    );

    if (si != true || !mounted) return;

    await _hacer(
      (d) => widget.repositorio.aceptar(widget.empresaId, d),
      'Quedó anotado que el cliente ${d.esFactura ? 'la' : 'lo'} aceptó.',
    );
  }

  Future<void> _quitarElEnvio() => _conMotivo(
    titulo: '¿Quitar el envío?',
    advertencia:
        'Se borran la fecha y los correos, para anotarlo bien. Quedan en el historial. Lo '
        'emitido y lo que se debe no cambian.',
    confirmar: 'Quitar el envío',
    acto: (d, motivo) =>
        widget.repositorio.regresarAEmitido(widget.empresaId, d, motivo: motivo),
    hecho: 'El envío se quitó.',
  );

  void _corregirAjuste() => _ponerLoQueDevuelva(
    mostrarAjusteEmitido(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      documento: _documento!,
      guardia: widget.guardia,
    ),
    'El ajuste quedó corregido.',
  );

  Future<void> _verRecibo() async {
    setState(() => _trabajando = true);

    final bajado = await widget.repositorio.bajarRecibo(widget.empresaId, _documento!);

    if (!mounted) return;

    setState(() => _trabajando = false);
    bajado.when(
      ok: widget.abrir,
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final d = _documento;

    return Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: switch ((d, _fallo)) {
        (final d?, _) => _contenido(d),
        (_, final f?) => RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo abrir el documento',
          message: f is ApiHttpFailure && f.statusCode == 404
              ? 'Ya no está en esta empresa.'
              : MensajesHumanos.deMutacion(f),
          primaryAction: RisegButton(label: 'Volver a la agenda', onPressed: widget.alVolver),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _contenido(DocumentoPorEmitir d) {
    final editable = widget.puedeCorregir && d.estado.vivo;
    final emitido = d.estado.yaSeEmitio;
    final puede = widget.puedeCorregir && !_trabajando;

    final archivos = ArchivosDeUnDocumento(
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      documento: d,
      puedeCambiar: widget.puedeCorregir && (d.estado.vivo || emitido),
      elegir: widget.elegir,
      abrir: widget.abrir,
      alCambiar: () => setState(() => _subidos++),
    );
    final historial = HistorialDeLoQuePaso(
      key: const Key('documento-historial'),
      titulo: 'Qué ha pasado con este documento',
      leer: () =>
          widget.repositorio.historial(empresaId: widget.empresaId, documentoId: d.id),
      vuelta: (d.id, d.version, _subidos),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.alVolver,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Agenda'),
            ),
          ),
          if (emitido)
            FranjaDeEmitido(
              documento: d,
              alEnviar: puede ? _enviar : null,
              alAceptar: puede ? _aceptar : null,
            ),
          if (d.motivoDelEstado case final m? when !d.estado.vivo && !emitido)
            CajaDeAviso(tono: TonoDeAviso.info, mensaje: '${d.estado.nombreEn(d.documento)}: $m'),
          if (d.desactualizado && d.estado.vivo)
            CajaDeAviso(
              mensaje:
                  'Los precios, los días o la forma de cobro cambiaron después de crear este '
                  'documento.${editable ? ' Con «Volver a calcular» ves qué cambiaría.' : ''}',
            ),
          _cabecera(d, editable: editable),
          LayoutBuilder(
            builder: (context, caja) {
              final izquierda = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [
                  // YA EMITIDO, lo que se busca es el archivo y qué ha pasado.
                  if (emitido) ...[archivos, historial],
                  _queSeCobra(d),
                  _faltas(d, editable: editable),
                  if (d.esFactura)
                    DatosParaFacturar(
                      razonSocial: d.razonSocial,
                      factura: d.factura,
                      metodo: d.metodo,
                    ),
                  if (!emitido) ...[archivos, historial],
                ],
              );
              final derecha = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [
                  if (emitido) ...[
                    ImporteEmitido(d),
                    TarjetaPorCobrar(d, alVerCuenta: widget.alVerCuenta),
                  ],
                  _total(d, editable: editable),
                ],
              );

              return caja.maxWidth < 980
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.md,
                      children: [izquierda, derecha],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.md,
                      children: [
                        Expanded(flex: 7, child: izquierda),
                        Expanded(flex: 3, child: derecha),
                      ],
                    );
            },
          ),
        ],
      ),
    );
  }

  Widget _cabecera(DocumentoPorEmitir d, {required bool editable}) {
    final colors = context.colors;
    final emitido = d.estado.yaSeEmitio;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${d.cliente} · ${d.nombresDeServicios}',
                          style: AppTypography.heading2,
                        ),
                        InsigniaDeDocumento(d.estado, d.documento),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        d.documento.nombre,
                        if (d.metodo == MetodoDePago.ppd) 'pago en parcialidades (PPD)',
                        if (d.metodo == MetodoDePago.pue) 'pago en una sola exhibición (PUE)',
                        // LA DE LA FACTURA se dice una sola vez, en «Datos para facturar».
                        if (d.documento == DocumentoDeCobro.recibo)
                          if (d.razonSocial case final r?) r.nombre,
                        'del ${periodoEnPantalla(d.inicio, d.fin)}',
                      ].join(' · '),
                      style: AppTypography.body.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (!d.esFactura && (d.estado.vivo || emitido) && !d.cuentaCancelada)
                      RisegButton(
                        key: const Key('documento-recibo'),
                        label: d.estado.vivo ? 'Ver el recibo previo' : 'Ver el recibo',
                        variant: RisegButtonVariant.secondary,
                        onPressed: _trabajando ? null : _verRecibo,
                      ),
                    if (editable) ...[
                      RisegButton(
                        key: const Key('documento-recalcular'),
                        label: 'Volver a calcular',
                        variant: RisegButtonVariant.secondary,
                        onPressed: _trabajando ? null : _recalcular,
                      ),
                      RisegButton(
                        key: const Key('documento-emitir'),
                        label: 'Registrar la emisión',
                        onPressed: _trabajando ? null : _emitir,
                      ),
                    ],
                    if (_acciones(d) case final acciones when acciones.isNotEmpty)
                      RisegActionsMenu(
                        menuKey: const Key('documento-mas'),
                        tooltip: 'Más',
                        actions: _trabajando ? const [] : acciones,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          PasosDelDocumento(emitido ? pasosDeEmitido(d) : _fechas(d)),
          if (editable) ...[
            const SizedBox(height: AppSpacing.xs),
            TextButton(
              key: const Key('documento-cambiar-fecha'),
              onPressed: _trabajando ? null : _cambiarFecha,
              child: const Text('Cambiar una fecha de este documento'),
            ),
          ],
        ],
      ),
    );
  }

  List<RisegMenuAction> _acciones(DocumentoPorEmitir d) => [
    if (widget.puedeCorregir) ...[
      if (d.estado.vivo) ..._mas(d),
      if (d.estado == EstadoDeDocumento.emitido || d.estado == EstadoDeDocumento.enviado)
        RisegMenuAction(
          key: const Key('documento-corregir-emision'),
          label: 'Corregir los datos de la emisión',
          icon: Icons.edit_outlined,
          onTap: () => _abrirEmision('La emisión quedó corregida.'),
        ),
      if (d.estado == EstadoDeDocumento.emitido && !d.cuentaCancelada)
        RisegMenuAction(
          key: const Key('documento-aceptar'),
          label: 'El cliente ya ${d.esFactura ? 'la' : 'lo'} aceptó',
          icon: Icons.task_alt,
          onTap: _aceptar,
        ),
      if (d.estado == EstadoDeDocumento.enviado)
        RisegMenuAction(
          key: const Key('documento-quitar-envio'),
          label: 'Quitar el envío',
          icon: Icons.undo,
          onTap: _quitarElEnvio,
        ),
      if (d.estado.yaSeEmitio && widget.esAdministrador)
        RisegMenuAction(
          key: const Key('documento-corregir-ajuste'),
          label: 'Corregir el ajuste',
          icon: Icons.tune,
          onTap: _corregirAjuste,
        ),
    ],
  ];

  List<RisegMenuAction> _mas(DocumentoPorEmitir d) => [
    if (d.estado == EstadoDeDocumento.pendiente)
      RisegMenuAction(
        key: const Key('documento-empezar'),
        label: 'Marcar en preparación',
        icon: Icons.play_arrow_outlined,
        onTap: () => _hacer(
          (d) => widget.repositorio.empezar(widget.empresaId, d),
          'El documento está en preparación.',
        ),
      )
    else
      RisegMenuAction(
        key: const Key('documento-regresar'),
        label: 'Regresar a pendiente',
        icon: Icons.undo,
        onTap: () => _hacer(
          (d) => widget.repositorio.regresar(widget.empresaId, d),
          'El documento regresó a pendiente.',
        ),
      ),
    RisegMenuAction(
      key: const Key('documento-no-se-requiere'),
      label: 'No se requiere',
      icon: Icons.do_not_disturb_on_outlined,
      onTap: _noSeRequiere,
    ),
    RisegMenuAction(
      key: const Key('documento-cancelar'),
      label: 'Cancelar',
      icon: Icons.cancel_outlined,
      destructive: true,
      onTap: _cancelar,
    ),
  ];

  List<PasoDelDocumento> _fechas(DocumentoPorEmitir d) => [
    for (final f in d.fechas) _fecha(d, f),
  ];

  PasoDelDocumento _fecha(DocumentoPorEmitir d, FechaDelDocumento f) {
    final conCual = d.fechas.where((o) => o.lugar == f.cambiadaCon).firstOrNull;

    final nota = switch (f) {
      _ when f.fecha == null => 'Se pone cuando pase el paso anterior',
      _ when conCual != null => 'Cambiada con «${conCual.etiqueta}»',
      _ when f.cambiada && f.calculada != null =>
        'Antes: ${fechaDeNegocioCorta(f.calculada!)} · cambiada a mano',
      _ when f.cambiada => 'Cambiada a mano',
      _ => fechaConDiaDeLaSemana(f.fecha!).split(' ').first,
    };

    return (
      etiqueta: f.etiqueta,
      valor: f.fecha == null ? 'Sin fecha' : fechaDeNegocioCorta(f.fecha!),
      nota: nota,
      aviso: f.aviso,
      motivo: f.motivo,
    );
  }

  Widget _queSeCobra(DocumentoPorEmitir d) {
    final colors = context.colors;
    final servicios = {for (final s in d.servicios) s.id: s};
    final cifra = AppTypography.body.copyWith(fontFeatures: AppTypography.dataFeatures);

    String? nota(LineaDelDocumento l) {
      final partes = [
        if (d.servicios.length > 1) servicios[l.servicioId]?.nombre,
        if (l.inicio != d.inicio) 'Desde el ${fechaDeNegocioCorta(l.inicio)}',
        if (l.fin != d.fin) 'Hasta el ${fechaDeNegocioCorta(l.fin)}',
      ].nonNulls;

      return partes.isEmpty ? null : partes.join(' · ');
    }

    RisegColumn<LineaDelDocumento> numero(
      String etiqueta,
      double ancho,
      String Function(LineaDelDocumento) texto, {
      bool fuerte = false,
    }) => RisegColumn(
      label: etiqueta,
      width: ancho,
      alignment: TextAlign.right,
      cellBuilder: (l) => Text(
        texto(l),
        textAlign: TextAlign.right,
        style: fuerte
            ? AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures)
            : cifra,
      ),
    );

    return RisegTarjeta(
      titulo: 'Qué se cobra',
      hijo: RisegTableBase<LineaDelDocumento>(
        rows: d.lineas,
        rowVerticalPadding: AppSpacing.sm,
        emptyState: Text(
          'En estos días no hay ninguna línea con precio.',
          style: AppTypography.body.copyWith(color: colors.textMuted),
        ),
        columns: [
          RisegColumn(
            label: 'LÍNEA',
            cellBuilder: (l) =>
                DosRenglones(l.nombre, nota(l), estilo: AppTypography.bodyStrong),
          ),
          numero('CANT.', 70, (l) => '${l.elementos}'),
          numero(
            'PRECIO',
            130,
            (l) =>
                '${importeEnPantalla(l.precioMenores, l.moneda)}'
                '${l.modo.esPorPersona ? '' : '\ntotal al mes'}',
          ),
          numero('DÍAS', 64, (l) => '${l.dias}'),
          RisegColumn(label: 'IVA', width: 110, cellBuilder: (l) => Text(l.iva.nombre)),
          numero(
            'IMPORTE',
            130,
            (l) => importeEnPantalla(l.importeMenores, l.moneda),
            fuerte: true,
          ),
        ],
      ),
    );
  }

  Widget _faltas(DocumentoPorEmitir d, {required bool editable}) {
    final colors = context.colors;
    final hayPersonal = d.lineas.any((l) => l.tipo.esPersonal);

    return RisegTarjeta(
      titulo: 'Faltas del periodo',
      alDerecha: editable && hayPersonal
          ? RisegButton(
              key: const Key('documento-capturar-falta'),
              label: 'Capturar falta',
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: _trabajando ? null : _capturarFalta,
            )
          : null,
      hijo: d.faltas.isEmpty
          ? Text(
              hayPersonal
                  ? 'No se ha capturado ninguna.'
                  : 'Este documento no cobra personal.',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            )
          : RisegTableBase<FaltaDelDocumento>(
              rows: d.faltas,
              rowVerticalPadding: AppSpacing.sm,
              actionsWidth: 52,
              rowActionsBuilder: editable
                  ? (f) => IconButton(
                      key: Key('quitar-falta-${f.id}'),
                      tooltip: 'Quitar esta falta',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: _trabajando ? null : () => _quitarFalta(f),
                    )
                  : null,
              columns: [
                RisegColumn(
                  label: 'DÍA',
                  width: 110,
                  cellBuilder: (f) => Text(fechaDeNegocioCorta(f.dia)),
                ),
                RisegColumn(
                  label: 'LÍNEA',
                  width: 140,
                  cellBuilder: (f) => Text(f.linea),
                ),
                RisegColumn(
                  label: 'QUÉ FALTÓ',
                  width: 170,
                  cellBuilder: (f) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(queFalto(f)),
                      if (f.observacion case final o?)
                        Text(
                          o,
                          style: AppTypography.caption.copyWith(color: colors.textMuted),
                        ),
                    ],
                  ),
                ),
                RisegColumn(
                  label: 'CUENTA',
                  cellBuilder: (f) => Text(
                    cuentaDeLaFalta(f).join('\n'),
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                ),
                RisegColumn(
                  label: 'DESCUENTO',
                  width: 110,
                  alignment: TextAlign.right,
                  cellBuilder: (f) => Text(
                    importeEnPantalla(-f.descuentoMenores, f.moneda),
                    textAlign: TextAlign.right,
                    style: AppTypography.bodyStrong.copyWith(
                      color: colors.warning,
                      fontFeatures: AppTypography.dataFeatures,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _total(DocumentoPorEmitir d, {required bool editable}) {
    final colors = context.colors;
    final c = d.cuenta;
    final rotulo = AppTypography.label.copyWith(color: colors.textMuted);

    Widget renglon(String que, int? menores, {bool total = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        children: [
          Expanded(
            child: Text(que, style: total ? AppTypography.heading3 : AppTypography.body),
          ),
          Text(
            importeEnPantalla(menores, c.moneda),
            style: (total ? AppTypography.heading2 : AppTypography.body).copyWith(
              color: (menores ?? 0) < 0 ? colors.warning : null,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
        ],
      ),
    );

    return Container(
      key: const Key('documento-total'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Total esperado', style: AppTypography.heading3),
          const SizedBox(height: AppSpacing.xs),
          renglon('Importe', c.lineasMenores),
          if (c.faltasMenores != 0) renglon('Faltas', -c.faltasMenores),
          if (c.ajusteMenores != 0) ...[
            renglon('Ajuste', c.ajusteMenores),
            if (d.motivoDelAjuste case final m?)
              Text(
                'Motivo: $m',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
          ],
          if (c.totalMenores == null) ...[
            const Divider(),
            const CajaDeAviso(
              mensaje:
                  'No hay un total: se juntan líneas con distinto IVA y un ajuste, o con '
                  'monedas distintas. Sumarlas daría un número falso.',
            ),
          ] else ...[
            renglon('Subtotal', c.subtotalMenores),
            renglon('IVA 16 %', c.ivaMenores),
            const Divider(),
            renglon('Total', c.totalMenores, total: true),
          ],
          if (editable)
            TextButton(
              key: const Key('documento-ajuste'),
              onPressed: _trabajando ? null : _cambiarAjuste,
              child: Text(c.ajusteMenores == 0 ? 'Agregar un ajuste' : 'Cambiar el ajuste'),
            ),
          const Divider(height: AppSpacing.xl),
          Text('SE DEPOSITA EN', style: rotulo),
          Text(d.cuentaBancaria?.etiqueta ?? 'Sin indicar'),
          const SizedBox(height: AppSpacing.sm),
          Text('SE ENVÍA A', style: rotulo),
          if (d.correos.isEmpty) const Text('Sin indicar'),
          for (final correo in d.correos) Text(correo),
          if (d.portal != null || d.portalesDistintos) ...[
            const SizedBox(height: AppSpacing.sm),
            Text('PORTAL DEL CLIENTE', style: rotulo),
            Text(
              d.portal?.nombre ??
                  'Sus servicios usan portales distintos: revisa en cuál se sube.',
            ),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/firma.dart';
import 'piezas_de_cumple.dart';

/// El tono de cada estado del envío, en un solo sitio.
RisegStatusTone tonoDelEnvio(EstadoDelEnvio e) => switch (e) {
  EstadoDelEnvio.firmado => RisegStatusTone.success,
  EstadoDelEnvio.enviado => RisegStatusTone.info,
  EstadoDelEnvio.borrador => RisegStatusTone.neutral,
  EstadoDelEnvio.detenido || EstadoDelEnvio.vencido => RisegStatusTone.warning,
  EstadoDelEnvio.cancelado => RisegStatusTone.error,
};

RisegStatusTone tonoDelFirmante(EstadoDelFirmante e) => switch (e) {
  EstadoDelFirmante.firmado => RisegStatusTone.success,
  EstadoDelFirmante.notificado => RisegStatusTone.info,
  EstadoDelFirmante.pendiente => RisegStatusTone.neutral,
  EstadoDelFirmante.noFirma => RisegStatusTone.error,
};

/// «Mi empresa», el nombre del proveedor o «Testigo».
String porQuienFirma(ParteQueFirma p, {required String proveedor, String empresa = 'Mi empresa'}) => switch (p) {
  ParteQueFirma.cliente => empresa,
  ParteQueFirma.proveedor => proveedor,
  ParteQueFirma.testigo => 'Testigo',
};

/// **FIRMA DE CONTRATOS** (imágenes 1 y 3 aprobadas el 27 de diciembre de 2026), del lado del
/// cliente, en la ficha del proveedor: los contratos que mandó a firmar a este servicio, con
/// pestañas Activos y Cancelados, «Enviar a firmar» (con el permiso «Mandar contratos a firmar»)
/// y el detalle de en qué va cada firmante.
class FirmaDeContratos extends StatefulWidget {
  const FirmaDeContratos({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    required this.proveedorNombre,
    this.puedeMandar = false,
    this.guardia,
    this.elegirUno = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;
  final String proveedorNombre;

  /// El de la sesión: el formulario se registra para no perder lo escrito al salir.
  final GuardiaDeSalida? guardia;

  /// `cumple.contratos.firmar`. Sin él se ve en qué va, pero no se manda nada.
  final bool puedeMandar;

  /// Sólo para las pruebas.
  final SelectorDeArchivo elegirUno;
  final void Function(ArchivoParaAbrir) abrir;

  @override
  State<FirmaDeContratos> createState() => _FirmaDeContratosState();
}

class _FirmaDeContratosState extends State<FirmaDeContratos> {
  List<EnvioAFirmar> _envios = const [];
  Failure? _fallo;
  bool _cargando = true;
  bool _cancelados = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.enviosAFirmar(widget.empresaId, widget.ligaId);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: (l) => _envios = l, failure: (f) => _fallo = f);
    });
  }

  Future<void> _nuevo() async {
    final mandado = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TemaDeCumple(
        child: FormularioDeEnvioAFirmar(
          repositorio: widget.repositorio,
          empresaId: widget.empresaId,
          ligaId: widget.ligaId,
          proveedorNombre: widget.proveedorNombre,
          guardia: widget.guardia,
          elegirUno: widget.elegirUno,
        ),
      ),
    );
    if (mandado == true && mounted) await _cargar();
  }

  Future<void> _abrir(EnvioAFirmar e) async {
    await showDialog<void>(
      context: context,
      builder: (_) => TemaDeCumple(
        child: DetalleDelEnvioAFirmar(
          repositorio: widget.repositorio,
          empresaId: widget.empresaId,
          envioId: e.id,
          proveedorNombre: widget.proveedorNombre,
          puedeMandar: widget.puedeMandar,
          elegirUno: widget.elegirUno,
          abrir: widget.abrir,
        ),
      ),
    );
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: RisegTarjeta(
      key: const Key('cumple-firma-de-contratos'),
      titulo: 'Firma de contratos',
      nota: 'Sube el PDF, pon a los firmantes en orden y a cada uno le llega un enlace a su correo. '
          'El enlace vence a los 15 días.',
      alDerecha: widget.puedeMandar
          ? RisegButton(
              key: const Key('firma-enviar-a-firmar'),
              label: 'Enviar a firmar',
              icon: Icons.draw_outlined,
              onPressed: _nuevo,
            )
          : null,
      hijo: _fallo != null
          ? RisegEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudieron cargar los contratos a firmar',
              message: MensajesHumanos.deEmpresa(_fallo!),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          : _lista(context),
    ),
  );

  Widget _lista(BuildContext context) {
    final activos = _envios.where((e) => !e.estado.esCancelado).toList();
    final cancelados = _envios.where((e) => e.estado.esCancelado).toList();
    final filas = _cancelados ? cancelados : activos;
    final mudo = AppTypography.caption.copyWith(color: context.colors.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            ChoiceChip(
              key: const Key('firma-tab-activos'),
              label: Text('Activos (${activos.length})'),
              selected: !_cancelados,
              onSelected: (_) => setState(() => _cancelados = false),
            ),
            ChoiceChip(
              key: const Key('firma-tab-cancelados'),
              label: Text('Cancelados (${cancelados.length})'),
              selected: _cancelados,
              onSelected: (_) => setState(() => _cancelados = true),
            ),
          ],
        ),
        RisegTableBase<EnvioAFirmar>(
          key: const Key('firma-lista'),
          loading: _cargando,
          rows: filas,
          onRowTap: _abrir,
          emptyState: RisegEmptyState(
            icon: Icons.draw_outlined,
            title: _cancelados ? 'Ningún envío cancelado' : 'Todavía no mandas contratos a firmar',
            message: _cancelados
                ? 'Lo que canceles aparece aquí, con su motivo.'
                : 'Con «Enviar a firmar» subes el contrato y Cumple lo hace llegar a cada firmante.',
          ),
          columns: [
            RisegColumn(label: 'CONTRATO', cellBuilder: (e) => NombreYDetalle(e.titulo, e.creado == null ? null : 'Creado el ${fechaCorta(e.creado!)}')),
            RisegColumn(
              label: 'EN QUÉ VA',
              width: 200,
              cellBuilder: (e) => Align(
                alignment: Alignment.centerLeft,
                child: RisegStatusBadge(label: e.enQueVa, tone: tonoDelEnvio(e.estado)),
              ),
            ),
            RisegColumn(
              label: 'FIRMAS',
              width: 90,
              cellBuilder: (e) => Text(e.firmantes == 0 ? '—' : '${e.firmaron} de ${e.firmantes}', style: AppTypography.body),
            ),
            RisegColumn(
              label: 'CUÁNDO',
              width: 190,
              cellBuilder: (e) => Text(
                switch (e.estado) {
                  EstadoDelEnvio.firmado when e.terminado != null => 'Firmado el ${fechaCorta(e.terminado!)}',
                  EstadoDelEnvio.enviado when e.vence != null => 'Vence el ${fechaCorta(e.vence!)}',
                  EstadoDelEnvio.borrador => 'Sin enviar',
                  _ when e.enviado != null => 'Enviado el ${fechaCorta(e.enviado!)}',
                  _ => '—',
                },
                style: mudo,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Un renglón del formulario: lo que se va escribiendo de cada firmante.
class _Renglon {
  _Renglon({String nombre = '', String correo = '', this.parte = ParteQueFirma.cliente})
    : nombre = TextEditingController(text: nombre),
      correo = TextEditingController(text: correo);

  final TextEditingController nombre;
  final TextEditingController correo;
  ParteQueFirma parte;

  void dispose() {
    nombre.dispose();
    correo.dispose();
  }
}

final _formaDeCorreo = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// **ENVIAR EL CONTRATO A FIRMAR** (imagen 1): el PDF, el orden y los firmantes, del 1 al 10.
/// Con [borrador], cambia uno ya guardado (el PDF ya está subido y no se cambia).
class FormularioDeEnvioAFirmar extends StatefulWidget {
  const FormularioDeEnvioAFirmar({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    required this.proveedorNombre,
    this.borrador,
    this.guardia,
    this.elegirUno = elegirArchivo,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;
  final String proveedorNombre;
  final DetalleDelEnvio? borrador;
  final GuardiaDeSalida? guardia;
  final SelectorDeArchivo elegirUno;

  @override
  State<FormularioDeEnvioAFirmar> createState() => _FormularioDeEnvioAFirmarState();
}

class _FormularioDeEnvioAFirmarState extends State<FormularioDeEnvioAFirmar> with DeclaraSuTrabajoSinGuardar {
  final _sinGuardia = GuardiaDeSalida();

  @override
  GuardiaDeSalida get guardia => widget.guardia ?? _sinGuardia;

  @override
  bool get hayCambiosSinGuardar =>
      !_guardado && (_pdf != null || _renglones.any((r) => r.nombre.text.trim().isNotEmpty || r.correo.text.trim().isNotEmpty));

  @override
  String get queSePierde => 'el contrato que ibas a mandar a firmar';

  bool _guardado = false;
  ArchivoElegido? _pdf;
  late final TextEditingController _titulo;
  OrdenDeFirma _orden = OrdenDeFirma.secuencial;
  final List<_Renglon> _renglones = [];
  String? _error;
  bool _ocupada = false;

  @override
  void initState() {
    super.initState();
    final b = widget.borrador;
    _titulo = TextEditingController(text: b?.titulo ?? '');
    if (b != null) {
      _orden = b.orden;
      for (final f in b.firmantes) {
        _renglones.add(_Renglon(nombre: f.nombre, correo: f.correo, parte: f.parte));
      }
    }
    if (_renglones.isEmpty) {
      _renglones
        ..add(_Renglon())
        ..add(_Renglon(parte: ParteQueFirma.proveedor));
    }
  }

  @override
  void dispose() {
    _titulo.dispose();
    for (final r in _renglones) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _elegirPdf() async {
    final a = await widget.elegirUno(const ['pdf']);
    if (a == null || !mounted) return;
    setState(() {
      _pdf = a;
      _error = null;
      if (_titulo.text.trim().isEmpty) {
        _titulo.text = a.nombre.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      }
    });
  }

  String? _revisar() {
    if (widget.borrador == null && _pdf == null) return 'Sube el contrato en PDF.';
    if (_renglones.isEmpty) return 'Agrega al menos a un firmante.';
    for (final (i, r) in _renglones.indexed) {
      if (r.nombre.text.trim().isEmpty) return 'Escribe el nombre del firmante ${i + 1}.';
      if (!_formaDeCorreo.hasMatch(r.correo.text.trim())) return 'Revisa el correo del firmante ${i + 1}.';
    }
    final correos = _renglones.map((r) => r.correo.text.trim().toLowerCase()).toList();
    if (correos.toSet().length != correos.length) return 'Hay un correo repetido: cada firmante lleva el suyo.';
    return null;
  }

  Future<void> _guardar({required bool enviar}) async {
    final error = _revisar();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final envio = EnvioPorMandar(
      titulo: _titulo.text,
      orden: _orden,
      enviar: enviar,
      firmantes: [
        for (final r in _renglones) FirmantePorMandar(nombre: r.nombre.text, correo: r.correo.text, parte: r.parte),
      ],
    );
    setState(() {
      _ocupada = true;
      _error = null;
    });

    final b = widget.borrador;
    final Failure? fallo;
    if (b == null) {
      final r = await widget.repositorio.mandarAFirmar(
        widget.empresaId,
        widget.ligaId,
        nombre: _pdf!.nombre,
        bytes: _pdf!.bytes,
        envio: envio,
      );
      fallo = r.when(ok: (_) => null, failure: (f) => f);
    } else {
      final r = await widget.repositorio.cambiarBorrador(widget.empresaId, b.id, envio);
      var f = r.when(ok: (_) => null, failure: (f) => f);
      if (f == null && enviar) {
        f = (await widget.repositorio.enviarBorrador(widget.empresaId, b.id)).when(ok: (_) => null, failure: (f) => f);
      }
      fallo = f;
    }
    if (!mounted) return;
    setState(() => _ocupada = false);

    if (fallo != null) {
      setState(() => _error = MensajesHumanos.deMutacion(fallo!));
      return;
    }
    _guardado = true;
    RisegFeedback.showSuccess(
      context,
      enviar
          ? (_orden == OrdenDeFirma.secuencial
                ? 'Listo. Le llegó el enlace a ${_renglones.first.nombre.text.trim()}; luego sigue el siguiente.'
                : 'Listo. A cada firmante le llegó su enlace.')
          : 'Guardaste el borrador. Lo mandas cuando quieras.',
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mudo = AppTypography.caption.copyWith(color: colors.textMuted);
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            key: const Key('firma-formulario'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              const Text('Enviar el contrato a firmar', style: AppTypography.heading2),
              Text('Proveedor: ${widget.proveedorNombre}', style: mudo),
              _seccion(
                'Contrato (PDF)',
                widget.borrador != null
                    ? Text(
                        '${widget.borrador!.titulo}.pdf${widget.borrador!.paginas != null ? ' · ${widget.borrador!.paginas} páginas' : ''} · ya está subido',
                        style: AppTypography.body,
                      )
                    : Wrap(
                        spacing: AppSpacing.md,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          RisegButton(
                            key: const Key('firma-subir-pdf'),
                            label: _pdf == null ? 'Subir el PDF' : 'Cambiar el PDF',
                            icon: Icons.upload_file_outlined,
                            variant: RisegButtonVariant.secondary,
                            onPressed: _ocupada ? null : _elegirPdf,
                          ),
                          Text(_pdf?.nombre ?? 'Un PDF de hasta 20 MB, sin contraseña.', style: _pdf == null ? mudo : AppTypography.bodyStrong),
                        ],
                      ),
              ),
              RisegTextField(
                key: const Key('firma-titulo'),
                label: 'Nombre del contrato',
                controller: _titulo,
                hint: 'Contrato de limpieza 2027',
              ),
              _seccion(
                'Orden',
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final o in OrdenDeFirma.values)
                      ChoiceChip(
                        key: Key('firma-orden-${o.codigo}'),
                        label: Text(
                          o == OrdenDeFirma.secuencial ? 'Uno tras otro (cada quien al terminar el anterior)' : 'Todos a la vez',
                        ),
                        selected: _orden == o,
                        onSelected: _ocupada ? null : (_) => setState(() => _orden = o),
                      ),
                  ],
                ),
              ),
              _seccion(
                'Firmantes',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.sm,
                  children: [
                    for (final (i, r) in _renglones.indexed) _renglon(i, r),
                    if (_renglones.length < 10)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('firma-agregar-firmante'),
                          onPressed: _ocupada
                              ? null
                              : () => setState(() => _renglones.add(_Renglon(parte: ParteQueFirma.testigo))),
                          icon: const Icon(Icons.add),
                          label: const Text('Agregar firmante'),
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                'Si el representante del proveedor ya tiene cuenta en Cumple, le llega el enlace igual que a los demás.',
                style: mudo,
              ),
              if (_error case final e?)
                Container(
                  key: const Key('firma-formulario-error'),
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: const BoxDecoration(color: Color(0xFFFDE6E6), borderRadius: AppRadius.mdRadius),
                  child: Text(e, style: AppTypography.body.copyWith(color: const Color(0xFFB42318))),
                ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  RisegButton(
                    label: 'Cancelar',
                    variant: RisegButtonVariant.ghost,
                    onPressed: _ocupada ? null : () => Navigator.of(context).pop(false),
                  ),
                  RisegButton(
                    key: const Key('firma-guardar-borrador'),
                    label: 'Guardar borrador',
                    variant: RisegButtonVariant.secondary,
                    onPressed: _ocupada ? null : () => _guardar(enviar: false),
                  ),
                  RisegButton(
                    key: const Key('firma-mandar'),
                    label: 'Enviar a firmar',
                    icon: Icons.send_outlined,
                    loading: _ocupada,
                    onPressed: _ocupada ? null : () => _guardar(enviar: true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seccion(String nombre, Widget hijo) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.xs,
    children: [Text(nombre, style: AppTypography.label), hijo],
  );

  Widget _renglon(int i, _Renglon r) => Row(
    key: Key('firma-firmante-$i'),
    crossAxisAlignment: CrossAxisAlignment.center,
    spacing: AppSpacing.sm,
    children: [
      _Numero(i + 1),
      Expanded(
        flex: 3,
        child: RisegTextField(key: Key('firma-nombre-$i'), label: 'Nombre', controller: r.nombre),
      ),
      Expanded(
        flex: 4,
        child: RisegTextField(
          key: Key('firma-correo-$i'),
          label: 'Correo',
          controller: r.correo,
          keyboardType: TextInputType.emailAddress,
        ),
      ),
      Expanded(
        flex: 3,
        child: DropdownButtonFormField<ParteQueFirma>(
          key: Key('firma-parte-$i'),
          value: r.parte,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Firma por'),
          items: [
            for (final p in ParteQueFirma.values)
              DropdownMenuItem(
                value: p,
                child: Text(porQuienFirma(p, proveedor: widget.proveedorNombre), overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _ocupada ? null : (p) => setState(() => r.parte = p ?? r.parte),
        ),
      ),
      IconButton(
        tooltip: 'Subir',
        onPressed: i == 0 || _ocupada
            ? null
            : () => setState(() {
                final x = _renglones.removeAt(i);
                _renglones.insert(i - 1, x);
              }),
        icon: const Icon(Icons.arrow_upward, size: 18),
      ),
      IconButton(
        key: Key('firma-quitar-$i'),
        tooltip: 'Quitar',
        onPressed: _renglones.length == 1 || _ocupada
            ? null
            : () => setState(() => _renglones.removeAt(i).dispose()),
        icon: const Icon(Icons.close, size: 18),
      ),
    ],
  );
}

/// El circulito verde con el orden.
class _Numero extends StatelessWidget {
  const _Numero(this.n, {this.gris = false});

  final int n;
  final bool gris;

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    alignment: Alignment.center,
    decoration: BoxDecoration(shape: BoxShape.circle, color: gris ? const Color(0xFFC5CCD8) : ColoresDeCumple.verde),
    child: Text('$n', style: AppTypography.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
  );
}

/// **EN QUÉ VA** (imagen 3): cada firmante con su estado, Reenviar, Cancelar con motivo, «Ver el
/// contrato» y, al terminar, «Descargar el firmado».
class DetalleDelEnvioAFirmar extends StatefulWidget {
  const DetalleDelEnvioAFirmar({
    required this.repositorio,
    required this.empresaId,
    required this.envioId,
    required this.proveedorNombre,
    this.puedeMandar = false,
    this.elegirUno = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String envioId;
  final String proveedorNombre;
  final bool puedeMandar;
  final SelectorDeArchivo elegirUno;
  final void Function(ArchivoParaAbrir) abrir;

  @override
  State<DetalleDelEnvioAFirmar> createState() => _DetalleDelEnvioAFirmarState();
}

class _DetalleDelEnvioAFirmarState extends State<DetalleDelEnvioAFirmar> {
  DetalleDelEnvio? _envio;
  Failure? _fallo;
  bool _ocupada = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);
    final r = await widget.repositorio.envioAFirmar(widget.empresaId, widget.envioId);
    if (!mounted) return;
    setState(() => r.when(ok: (e) => _envio = e, failure: (f) => _fallo = f));
  }

  bool get _gestiona => widget.puedeMandar && (_envio?.puedeGestionar ?? false);

  Future<void> _hacer(Future<Failure?> Function() accion, String listo) async {
    setState(() => _ocupada = true);
    final fallo = await accion();
    if (!mounted) return;
    setState(() => _ocupada = false);
    if (fallo != null) {
      RisegFeedback.showError(context, MensajesHumanos.deMutacion(fallo));
      return;
    }
    RisegFeedback.showSuccess(context, listo);
    await _cargar();
  }

  Future<void> _reenviar(FirmanteDelEnvio f) => _hacer(
    () async => (await widget.repositorio.reenviarAFirmante(widget.empresaId, widget.envioId, f.orden)).when(
      ok: (_) => null,
      failure: (x) => x,
    ),
    'Le mandamos un enlace nuevo a ${f.nombre}. El anterior ya no sirve.',
  );

  Future<void> _cancelar() async {
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'Cancelar el envío',
      etiquetaMotivo: '¿Por qué lo cancelas?',
      confirmarLabel: 'Cancelar el envío',
      cancelarLabel: 'No cancelar',
      errorMotivoRequerido: 'Escribe por qué lo cancelas.',
      advertencia: 'Los enlaces dejan de servir. Lo que ya se firmó queda en la historia.',
      destructivo: true,
    );
    if (motivo == null || !mounted) return;
    await _hacer(
      () async => (await widget.repositorio.cancelarEnvio(widget.empresaId, widget.envioId, motivo)).when(
        ok: (_) => null,
        failure: (x) => x,
      ),
      'Cancelaste el envío. Lo ves en Cancelados.',
    );
  }

  Future<void> _enviarBorrador() => _hacer(
    () async => (await widget.repositorio.enviarBorrador(widget.empresaId, widget.envioId)).when(
      ok: (_) => null,
      failure: (x) => x,
    ),
    'Listo. Ya salió el enlace.',
  );

  Future<void> _editarBorrador(DetalleDelEnvio e) async {
    final listo = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TemaDeCumple(
        child: FormularioDeEnvioAFirmar(
          repositorio: widget.repositorio,
          empresaId: widget.empresaId,
          ligaId: e.ligaId,
          proveedorNombre: widget.proveedorNombre,
          borrador: e,
          elegirUno: widget.elegirUno,
        ),
      ),
    );
    if (listo == true && mounted) await _cargar();
  }

  Future<void> _bajar({required bool firmado}) async {
    final e = _envio!;
    setState(() => _ocupada = true);
    final r = firmado
        ? await widget.repositorio.contratoFirmado(widget.empresaId, e.id, e.titulo)
        : await widget.repositorio.contratoOriginal(widget.empresaId, e.id, e.titulo);
    if (!mounted) return;
    setState(() => _ocupada = false);
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(AppSpacing.lg),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 820),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: switch ((_fallo, _envio)) {
          (final Failure f, _) => RisegEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'No se pudo cargar el contrato',
            message: MensajesHumanos.deEmpresa(f),
            primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
          ),
          (_, null) => const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          ),
          (_, final DetalleDelEnvio e) => _cuerpo(context, e),
        },
      ),
    ),
  );

  Widget _cuerpo(BuildContext context, DetalleDelEnvio e) {
    final mudo = AppTypography.caption.copyWith(color: context.colors.textMuted);
    return Column(
      key: const Key('firma-detalle'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Row(
          children: [
            Expanded(child: Text(e.titulo, style: AppTypography.heading2)),
            RisegStatusBadge(key: const Key('firma-detalle-estado'), label: e.enQueVa, tone: tonoDelEnvio(e.estado)),
          ],
        ),
        Text(
          [
            e.orden == OrdenDeFirma.secuencial ? 'Uno tras otro' : 'Todos a la vez',
            if (e.paginas != null) '${e.paginas} páginas',
            if (e.enviado != null) 'enviado el ${fechaYHora(e.enviado!)}',
            if (e.enCurso && e.vence != null) 'vence el ${fechaCorta(e.vence!)}',
            if (e.terminado != null) 'firmado el ${fechaYHora(e.terminado!)}',
          ].join(' · '),
          style: mudo,
        ),
        if (e.estado == EstadoDelEnvio.cancelado && e.motivoDeCancelacion != null)
          _Aviso('Se canceló: ${e.motivoDeCancelacion}', color: const Color(0xFFB42318), fondo: const Color(0xFFFDE6E6)),
        if (e.estado == EstadoDelEnvio.detenido)
          const _Aviso(
            'Alguien dijo que no firma, así que el contrato se detuvo. Cancélalo y, si hace falta, mándalo otra vez.',
            color: Color(0xFF8A6100),
            fondo: Color(0xFFFFF5E0),
          ),
        if (e.estado == EstadoDelEnvio.vencido)
          const _Aviso(
            'Pasaron los 15 días y no firmaron todos. Si todavía lo necesitas, mándalo otra vez.',
            color: Color(0xFF8A6100),
            fondo: Color(0xFFFFF5E0),
          ),
        RisegTableBase<FirmanteDelEnvio>(
          key: const Key('firma-firmantes'),
          rows: e.firmantes,
          columns: [
            RisegColumn(
              label: 'FIRMANTE',
              cellBuilder: (f) => Row(
                spacing: AppSpacing.sm,
                children: [
                  _Numero(f.orden, gris: f.estado == EstadoDelFirmante.pendiente),
                  Flexible(
                    child: NombreYDetalle(
                      '${f.nombre} · ${porQuienFirma(f.parte, proveedor: widget.proveedorNombre, empresa: 'Mi empresa')}',
                      f.correo,
                    ),
                  ),
                ],
              ),
            ),
            RisegColumn(
              label: 'ESTADO',
              width: 170,
              cellBuilder: (f) => Align(
                alignment: Alignment.centerLeft,
                child: e.yaNoFirma(f)
                    ? const RisegStatusBadge(label: 'Ya no firma', tone: RisegStatusTone.neutral)
                    : RisegStatusBadge(label: f.estado.nombre, tone: tonoDelFirmante(f.estado)),
              ),
            ),
            RisegColumn(
              label: 'CUÁNDO',
              width: 230,
              cellBuilder: (f) => e.yaNoFirma(f) ? Text('—', style: mudo) : switch (f.estado) {
                EstadoDelFirmante.firmado => Text(f.firmo == null ? '—' : fechaYHora(f.firmo!), style: AppTypography.body),
                EstadoDelFirmante.noFirma => Text(f.motivo ?? 'Sin motivo', style: mudo),
                EstadoDelFirmante.notificado => Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.xs,
                  children: [
                    if (e.vence != null) Text('vence el ${fechaCorta(e.vence!)}', style: mudo),
                    if (_gestiona && e.enCurso)
                      TextButton(
                        key: Key('firma-reenviar-${f.orden}'),
                        onPressed: _ocupada ? null : () => _reenviar(f),
                        child: const Text('Reenviar'),
                      ),
                  ],
                ),
                EstadoDelFirmante.pendiente => Text(
                  e.estado == EstadoDelEnvio.borrador ? 'Aún no se manda' : 'Le llega al firmar el anterior',
                  style: mudo,
                ),
              },
            ),
          ],
        ),
        if (e.huella case final h? when e.estado == EstadoDelEnvio.firmado)
          Text('Huella del contrato original: ${h.length > 12 ? '${h.substring(0, 6)}…${h.substring(h.length - 6)}' : h}', style: mudo),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            RisegButton(
              key: const Key('firma-ver-contrato'),
              label: 'Ver el contrato',
              icon: Icons.picture_as_pdf_outlined,
              variant: RisegButtonVariant.secondary,
              onPressed: _ocupada ? null : () => _bajar(firmado: false),
            ),
            if (e.estado == EstadoDelEnvio.firmado)
              RisegButton(
                key: const Key('firma-descargar-firmado'),
                label: 'Descargar el firmado',
                icon: Icons.download_outlined,
                onPressed: _ocupada ? null : () => _bajar(firmado: true),
              ),
            if (_gestiona && e.estado == EstadoDelEnvio.borrador) ...[
              RisegButton(
                key: const Key('firma-editar-borrador'),
                label: 'Cambiar',
                icon: Icons.edit_outlined,
                variant: RisegButtonVariant.secondary,
                onPressed: _ocupada ? null : () => _editarBorrador(e),
              ),
              RisegButton(
                key: const Key('firma-enviar-borrador'),
                label: 'Enviar a firmar',
                icon: Icons.send_outlined,
                onPressed: _ocupada ? null : _enviarBorrador,
              ),
            ],
            if (_gestiona && e.sePuedeCancelar)
              RisegButton(
                key: const Key('firma-cancelar'),
                label: 'Cancelar el envío',
                icon: Icons.block,
                variant: RisegButtonVariant.danger,
                onPressed: _ocupada ? null : _cancelar,
              ),
            RisegButton(
              label: 'Cerrar',
              variant: RisegButtonVariant.ghost,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso(this.texto, {required this.color, required this.fondo});

  final String texto;
  final Color color;
  final Color fondo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(color: fondo, borderRadius: AppRadius.mdRadius),
    child: Text(texto, style: AppTypography.body.copyWith(color: color)),
  );
}

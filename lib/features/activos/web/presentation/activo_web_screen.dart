/// **UN ACTIVO** (9A y 9B, p9a-3): su ficha, dónde está, quién lo ha tenido, sus archivos, lo que
/// vence, sus gastos, su kilometraje y lo que le ha pasado.
///
/// Cada botón, con su permiso: entregar, subir archivos, registrar gastos, capturar el kilometraje y
/// los vencimientos piden `PermisoCompany.vehiculosOperar`; corregir y cada cuánto toca servicio,
/// `PermisoCompany.vehiculosModificar`; dar de baja y reactivar, `PermisoCompany.vehiculosArchivar`; cancelar un gasto,
/// una lectura o un vencimiento, `PermisoCompany.vehiculosCancelar`.
library;

import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/activos_repositorio_http.dart';
import '../modelos/activo.dart';
import 'dialogos_de_activo.dart';
import 'piezas_de_activo.dart';
import 'tablas_de_servicio.dart';

/// Lo que se puede subir: PDF o imagen.
const _extensiones = ['pdf', 'png', 'jpg', 'jpeg'];

class ActivoWebScreen extends StatefulWidget {
  const ActivoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.activoId,
    required this.permisos,
    required this.guardia,
    required this.alVolver,
    required this.alConocerElNombre,
    this.alVerExpediente,
    this.elegir = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final ActivosRepositorioHttp repositorio;
  final String empresaId;
  final String activoId;
  final PermisosDeActivos permisos;
  final GuardiaDeSalida? guardia;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;

  /// Nulo si no puede ver Personal: el nombre, sin enlace.
  final ValueChanged<String>? alVerExpediente;
  final SelectorDeArchivo elegir;
  final AbridorDeArchivo abrir;

  @override
  State<ActivoWebScreen> createState() => _ActivoState();
}

/// Las pastillas del expediente.
enum _Pestana { resumen, gastos, kilometraje, documentos, historial }

class _ActivoState extends State<ActivoWebScreen> {
  final _hoy = DiaDeNegocio.hoy();
  _Pestana _pestana = _Pestana.resumen;

  /// En «Gastos» y «Kilometraje»: lo cancelado va en su propia pestaña.
  bool _cancelados = false;
  DetalleDeActivo? _detalle;
  List<SucesoDeActivo>? _historial;
  Failure? _fallo;

  /// Lo que se está subiendo o bajando: `factura`, `foto`, `firmado`, `pdf`.
  String? _ocupado;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(ActivoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.activoId != widget.activoId || antes.empresaId != widget.empresaId) {
      _detalle = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.activoId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.detalle(widget.empresaId, id);

    if (!mounted || id != widget.activoId) return;

    leido.when(
      ok: (d) {
        _poner(d);
        widget.alConocerElNombre(d.id, d.folio);
      },
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _leerHistorial(String id) async {
    final leido = await widget.repositorio.historial(widget.empresaId, id);

    if (!mounted || id != widget.activoId) return;

    final enOrden = leido.when(ok: (h) => [...h], failure: (_) => <SucesoDeActivo>[])
      ..sort((a, b) => (b.cuando ?? DateTime(0)).compareTo(a.cuando ?? DateTime(0)));
    setState(() => _historial = enOrden);
  }

  void _poner(DetalleDeActivo d) {
    setState(() {
      _detalle = d;
      _historial = null;
    });
    _leerHistorial(d.id);
  }

  DondeActivo? get _donde => switch (widget.guardia) {
    final g? => (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: g),
    null => null,
  };

  /// Abre un cuadro; si quedó, se pinta como quedó. **También si se salió** se vuelve a leer.
  Future<void> _acto(
    Future<DetalleDeActivo?> Function(DondeActivo donde, DetalleDeActivo d) abrir,
    String exito,
  ) async {
    final donde = _donde;
    final d = _detalle;
    if (donde == null || d == null) return;

    final hecho = await abrir(donde, d);

    if (!mounted) return;
    if (hecho == null) return _cargar();

    _poner(hecho);
    RisegFeedback.showSuccess(context, exito);
  }

  void _entregar() => _acto((donde, d) => mostrarEntregarActivo(context, donde: donde, activo: d), 'Quedó entregado.');

  void _corregir() => _acto((donde, d) => mostrarCorregirActivo(context, donde: donde, activo: d), 'Quedó corregido.');

  void _darDeBaja() => _acto((donde, d) => mostrarBajaDeActivo(context, donde: donde, activo: d), 'Se dio de baja.');

  void _reactivar() => _acto((donde, d) => mostrarReactivarActivo(context, donde: donde, activo: d), 'Se reactivó.');

  // ---------------------------------------------------------------- 9B

  void _registrarGasto() => _acto(
    (donde, d) => mostrarGastoDeActivo(context, donde: donde, activo: d, elegir: widget.elegir),
    'Quedó el gasto: ya está en Finanzas.',
  );

  void _corregirGasto(GastoDeActivo g) => _acto(
    (donde, d) => mostrarGastoDeActivo(context, donde: donde, activo: d, corrige: g),
    'Quedó corregido el gasto ${g.folio}.',
  );

  void _cancelarGasto(GastoDeActivo g) => _acto(
    (donde, d) => mostrarCancelacionDeActivo(
      context,
      donde: donde,
      activo: d,
      llave: 'cancelar-gasto',
      titulo: '¿Por qué se cancela el gasto ${g.folio}?',
      queEs: '${g.clase.nombre} · ${importeEnPantalla(g.importeMenores, g.moneda)}',
      detalle: '${g.folio} · ${diaDeActivo(g.dia)}',
      loQuePasa: [
        ('Se cancela su egreso en Finanzas', 'el dinero regresa a ${g.cuenta ?? 'la cuenta'}'),
        if (g.lectura case final l? when l.vigente) ('Su lectura también se cancela', l.enTexto),
        ('No se borra', 'queda en «Cancelados» con su motivo, quién y cuándo'),
      ],
      hacer: (m) => widget.repositorio.cancelarGasto(widget.empresaId, d.id, g.id, version: d.version, motivo: m),
    ),
    'Se canceló el gasto ${g.folio}.',
  );

  void _capturarLectura() => _acto(
    (donde, d) => mostrarLecturaDeActivo(context, donde: donde, activo: d),
    'Quedó capturado.',
  );

  void _cancelarLectura(Lectura l) => _acto(
    (donde, d) => mostrarCancelacionDeActivo(
      context,
      donde: donde,
      activo: d,
      llave: 'cancelar-lectura',
      titulo: '¿Por qué se cancela esta lectura?',
      queEs: l.enTexto,
      detalle: '${diaDeActivo(l.dia)} · ${l.quien}',
      loQuePasa: const [
        ('Deja de contar', 'para el próximo servicio y para las siguientes lecturas'),
        ('No se borra', 'queda en «Canceladas» con su motivo'),
        ('Si era otro número', 'captura el bueno después de cancelar'),
      ],
      hacer: (m) => widget.repositorio.cancelarLectura(widget.empresaId, d.id, l.id, version: d.version, motivo: m),
    ),
    'Se canceló la lectura.',
  );

  void _agregarVencimiento([String? nombre]) => _acto(
    (donde, d) => mostrarVencimientoDeActivo(context, donde: donde, activo: d, nombre: nombre),
    'Quedó el vencimiento.',
  );

  void _renovar(VencimientoDeActivo v) => _acto(
    (donde, d) => mostrarVencimientoDeActivo(context, donde: donde, activo: d, renueva: v),
    'Quedó renovado ${v.nombre}.',
  );

  void _cancelarVencimiento(VencimientoDeActivo v) => _acto(
    (donde, d) => mostrarCancelacionDeActivo(
      context,
      donde: donde,
      activo: d,
      llave: 'cancelar-vencimiento',
      titulo: '¿Por qué se cancela ${v.nombre}?',
      queEs: v.nombre,
      detalle: 'vence el ${diaDeActivo(v.vence)}',
      loQuePasa: const [
        ('Deja de avisar', 'ya no sale en «Por atender»'),
        ('No se borra', 'queda en el historial con su motivo y su documento'),
      ],
      hacer: (m) =>
          widget.repositorio.cancelarVencimiento(widget.empresaId, d.id, v.id, version: d.version, motivo: m),
    ),
    'Se canceló ${v.nombre}.',
  );

  void _plan() => _acto((donde, d) => mostrarPlanDeServicio(context, donde: donde, activo: d), 'Quedó el servicio.');

  // ---------------------------------------------------------------- 9C

  void _cambiarDeCelular() => _acto(
    (donde, d) => mostrarCambiarDeCelular(context, donde: donde, activo: d),
    'Quedó: la línea sigue a su celular.',
  );

  Future<void> _subirDocumento(VencimientoDeActivo v) async {
    final d = _detalle;
    final archivo = await widget.elegir(_extensiones);
    if (archivo == null || d == null || !mounted) return;

    await _ocupadoEn(v.id, () => widget.repositorio.subirDocumento(widget.empresaId, d.id, v.id, archivo), (hecho) {
      _poner(hecho);
      RisegFeedback.showSuccess(context, 'Se subió el documento de ${v.nombre}.');
    });
  }

  Future<void> _verDocumento(VencimientoDeActivo v, ArchivoDeActivo a) async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn(v.id, () => widget.repositorio.bajarArchivo(widget.empresaId, d.id, a), widget.abrir);
  }

  Future<void> _subirFactura(GastoDeActivo g) async {
    final d = _detalle;
    final archivo = await widget.elegir(_extensiones);
    if (archivo == null || d == null || !mounted) return;

    await _ocupadoEn(g.id, () => widget.repositorio.subirFactura(widget.empresaId, d.id, g.id, archivo), (hecho) {
      _poner(hecho);
      RisegFeedback.showSuccess(context, 'Se subió la factura de ${g.folio}.');
    });
  }

  Future<void> _verFactura(GastoDeActivo g, ArchivoDeActivo a) async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn(g.id, () => widget.repositorio.bajarFactura(widget.empresaId, d.id, g, a), widget.abrir);
  }

  /// Puede hacer algo con el activo: tiene la guardia y no está dado de baja.
  bool get _vivo => widget.guardia != null && !(_detalle?.estaDeBaja ?? true);

  List<AccionDeRenglon> _accionesDeGasto(GastoDeActivo g) {
    final p = widget.permisos;

    return [
      if (g.factura case final f?) (texto: 'Ver factura', icono: Icons.receipt_long_outlined, alPulsar: () => _verFactura(g, f), destruye: false),
      if (_vivo && g.vigente && p.operar) ...[
        (texto: g.factura == null ? 'Subir factura' : 'Sustituir factura', icono: Icons.upload_file, alPulsar: () => _subirFactura(g), destruye: false),
        (texto: 'Corregir', icono: Icons.edit_outlined, alPulsar: () => _corregirGasto(g), destruye: false),
      ],
      if (_vivo && g.vigente && p.cancelar)
        (texto: 'Cancelar', icono: Icons.block, alPulsar: () => _cancelarGasto(g), destruye: true),
    ];
  }

  List<AccionDeRenglon> _accionesDeLectura(Lectura l) => [
    if (_vivo && l.vigente && widget.permisos.cancelar)
      (texto: 'Cancelar', icono: Icons.block, alPulsar: () => _cancelarLectura(l), destruye: true),
  ];

  List<AccionDeRenglon> _accionesDeVencimiento(VencimientoDeActivo v) {
    final p = widget.permisos;

    return [
      if (v.documento case final a?) (texto: 'Ver documento', icono: Icons.description_outlined, alPulsar: () => _verDocumento(v, a), destruye: false),
      if (_vivo && v.vigente && p.operar) ...[
        (texto: 'Renovar', icono: Icons.autorenew, alPulsar: () => _renovar(v), destruye: false),
        (texto: v.documento == null ? 'Subir documento' : 'Sustituir documento', icono: Icons.upload_file, alPulsar: () => _subirDocumento(v), destruye: false),
      ],
      if (_vivo && v.vigente && p.cancelar)
        (texto: 'Cancelar', icono: Icons.block, alPulsar: () => _cancelarVencimiento(v), destruye: true),
    ];
  }

  // ---------------------------------------------------------------- archivos

  Future<void> _ocupadoEn<T>(String que, Future<Result<T>> Function() hacer, void Function(T) alTerminar) async {
    setState(() => _ocupado = que);

    final r = await hacer();

    if (!mounted) return;

    setState(() => _ocupado = null);
    r.when(ok: alTerminar, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)));
  }

  Future<void> _subir(String clase) async {
    final d = _detalle;
    final archivo = await widget.elegir(_extensiones);
    if (archivo == null || d == null || !mounted) return;

    await _ocupadoEn(
      clase,
      () => widget.repositorio.subir(widget.empresaId, d.id, clase: clase, archivo: archivo),
      (hecho) {
        _poner(hecho);
        RisegFeedback.showSuccess(context, clase == 'factura' ? 'Se subió la factura.' : 'Se subió la foto.');
      },
    );
  }

  Future<void> _ver(ArchivoDeActivo a) async {
    final d = _detalle;
    if (d == null) return;

    await _ocupadoEn(a.clase, () => widget.repositorio.bajarArchivo(widget.empresaId, d.id, a), widget.abrir);
  }

  Future<void> _resguardoEnPdf(ResguardoCorto r) =>
      _ocupadoEn('pdf', () => widget.repositorio.resguardoEnPdf(widget.empresaId, r), widget.abrir);

  Future<void> _subirFirmado(ResguardoCorto r) async {
    final archivo = await widget.elegir(_extensiones);
    if (archivo == null || !mounted) return;

    await _ocupadoEn('firmado', () => widget.repositorio.subirFirmado(widget.empresaId, r.id, archivo), (_) {
      RisegFeedback.showSuccess(context, 'Se subió el resguardo firmado.');
      _cargar();
    });
  }

  Future<void> _verFirmado(ResguardoCorto r) async {
    setState(() => _ocupado = 'firmado');

    final leido = await widget.repositorio.resguardo(widget.empresaId, r.id);

    if (!mounted) return;

    final firmado = leido.when(ok: (x) => x.firmado, failure: (_) => null);
    if (firmado == null) {
      setState(() => _ocupado = null);
      return RisegFeedback.showError(context, 'No se pudo leer el resguardo firmado.');
    }

    await _ocupadoEn('firmado', () => widget.repositorio.bajarFirmado(widget.empresaId, r.id, firmado), widget.abrir);
  }

  Future<void> _bienesACargo(Tenencia t) => _ocupadoEn(
    'pdf',
    () => widget.repositorio.bienesACargo(widget.empresaId, t.empleadoId!, int.tryParse(t.detalle?.replaceAll(RegExp(r'\D'), '') ?? '') ?? 0),
    widget.abrir,
  );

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
        title: 'No se pudo abrir el activo',
        message: f is ApiHttpFailure && f.statusCode == 404 ? 'Ya no está en esta empresa.' : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Volver a Activos', onPressed: widget.alVolver),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _contenido(DetalleDeActivo d) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('activo-volver'),
            onPressed: widget.alVolver,
            icon: const Icon(Icons.chevron_left, size: 18),
            label: const Text('Activos'),
          ),
        ),
        _portada(d),
        if (d.baja case final b?)
          CajaDeAviso(
            key: const Key('activo-de-baja'),
            mensaje: [
              'Se dio de baja el ${diaDeActivo(b.dia)} · ${b.motivo.nombre}',
              if (b.comprador case final c?) ' · a $c',
              if (b.venta case final v?)
                ' · ${importeEnPantalla(v.importeMenores)} entraron como ${v.folio}${v.cancelada ? ' (cancelado)' : ''}'
                    '${v.cuenta == null ? '' : ' a ${v.cuenta}'}',
              if (b.nota case final n?) ' · $n',
              ' · ${b.quien}',
            ].join(),
          ),
        if (d.donde?.resguardo case final r? when !r.firmado)
          CajaDeAviso(
            key: const Key('activo-sin-firmar'),
            mensaje: 'El resguardo ${r.folio} está sin firmar. Imprímelo, que lo firme y sube la hoja firmada.',
          ),
        _pastillas(d),
        switch (_pestana) {
          _Pestana.resumen => _resumen(d),
          _Pestana.gastos => _gastos(d),
          _Pestana.kilometraje => _kilometraje(d),
          _Pestana.documentos => _documentos(d),
          _Pestana.historial => _dosColumnas([_historialDe()], [_quienLoHaTenido(d)]),
        },
        Text(
          d.linea != null
              ? 'La línea sigue al celular: si el celular cambia de manos, la línea también. Cada recarga o renta es un '
                    'egreso en Finanzas con su cuenta; se corrige o cancela desde aquí.'
              : 'Cada gasto es un egreso en Finanzas con su cuenta; se corrige o cancela desde aquí. El kilometraje sólo se '
                    'agrega, nunca se cambia: si se capturó mal, se cancela con su motivo. Quién lo ha tenido nunca se borra, y '
                    'cada archivo nuevo sustituye al anterior, que se conserva.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    ),
  );

  Widget _dosColumnas(List<Widget> izquierda, List<Widget> derecha) => LayoutBuilder(
    builder: (context, caja) {
      Widget columna(List<Widget> hijos) =>
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: hijos);

      return caja.maxWidth < 980
          ? columna([...izquierda, ...derecha])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [Expanded(flex: 3, child: columna(izquierda)), Expanded(flex: 2, child: columna(derecha))],
            );
    },
  );

  Widget _pastillas(DetalleDeActivo d) {
    final lectura = d.claseDeLectura;
    final documentos = d.vencimientos.where((v) => v.vigente).length;

    Widget pastilla(_Pestana p, String texto) => Pastilla(
      key: Key('activo-pestana-${p.name}'),
      texto: texto,
      elegida: _pestana == p,
      alPulsar: () => setState(() {
        _pestana = p;
        _cancelados = false;
      }),
    );

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        pastilla(_Pestana.resumen, 'Resumen'),
        pastilla(_Pestana.gastos, 'Gastos (${d.gastos.where((g) => g.vigente).length})'),
        if (lectura != null)
          pastilla(
            _Pestana.kilometraje,
            '${lectura == ClaseDeLectura.km ? 'Kilometraje' : 'Horas'} (${d.lecturas.where((l) => l.vigente).length})',
          ),
        pastilla(_Pestana.documentos, 'Documentos ($documentos)'),
        pastilla(_Pestana.historial, 'Historial'),
      ],
    );
  }

  /// Vigentes y cancelados, cada uno en su pestaña.
  Widget _vigentesYCancelados(int vigentes, int cancelados, {String femenino = ''}) => Wrap(
    spacing: AppSpacing.sm,
    children: [
      Pastilla(
        key: const Key('activo-vigentes'),
        texto: 'Vigente${femenino}s ($vigentes)',
        elegida: !_cancelados,
        azul: true,
        alPulsar: () => setState(() => _cancelados = false),
      ),
      Pastilla(
        key: const Key('activo-cancelados'),
        texto: 'Cancelad${femenino.isEmpty ? 'o' : 'a'}s ($cancelados)',
        elegida: _cancelados,
        azul: true,
        alPulsar: () => setState(() => _cancelados = true),
      ),
    ],
  );

  Widget _boton(String texto, VoidCallback alPulsar, {Key? key, IconData icono = Icons.add}) =>
      TextButton.icon(key: key, onPressed: alPulsar, icon: Icon(icono, size: 18), label: Text(texto));

  Widget _loQueVence(DetalleDeActivo d) => TarjetaConIcono(
    key: const Key('activo-vencimientos'),
    icono: Icons.event_outlined,
    titulo: 'Lo que vence',
    subtitulo: 'Avisa ${d.tipo.diasDeAviso} días antes. Al renovar, el anterior queda en el historial',
    derecha: _vivo && widget.permisos.operar
        ? _boton('Agregar', _agregarVencimiento, key: const Key('activo-agregar-vencimiento'))
        : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        TablaDeVencimientos(
          vencimientos: d.vencimientosVigentes,
          hoy: _hoy,
          diasDeAviso: d.tipo.diasDeAviso,
          acciones: _accionesDeVencimiento,
          ocupado: _ocupado,
        ),
        if (_vivo && widget.permisos.operar)
          if ([
            for (final s in d.tipo.sugeridos)
              if (!d.vencimientosVigentes.any((v) => v.nombre.toLowerCase() == s.toLowerCase())) s,
          ] case final faltan when faltan.isNotEmpty)
            Wrap(
              spacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Le suele vencer:', style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
                for (final s in faltan)
                  TextButton(key: Key('activo-sugerido-$s'), onPressed: () => _agregarVencimiento(s), child: Text('+ $s')),
              ],
            ),
      ],
    ),
  );

  Widget _gastosRecientes(DetalleDeActivo d) {
    final vigentes = [for (final g in d.gastos) if (g.vigente) g];

    return TarjetaConIcono(
      key: const Key('activo-gastos'),
      icono: Icons.receipt_long_outlined,
      titulo: _tituloDeGastos(d),
      subtitulo: vigentes.length > 5 ? 'Los últimos 5 de ${vigentes.length}' : 'Cada uno es un egreso en Finanzas',
      derecha: vigentes.length > 5
          ? _boton('Ver todos', () => setState(() => _pestana = _Pestana.gastos), icono: Icons.chevron_right)
          : null,
      child: TablaDeGastos(gastos: vigentes.take(5).toList(), acciones: _accionesDeGasto, ocupado: _ocupado),
    );
  }

  /// «Gastos»; en una línea, «Recargas» o «Rentas».
  String _tituloDeGastos(DetalleDeActivo d) => switch (d.linea) {
    final l? => l.esPrepago ? 'Recargas' : 'Rentas',
    null => 'Gastos',
  };

  Widget _resumen(DetalleDeActivo d) => d.linea != null
      ? _dosColumnas([_gastosRecientes(d), _ficha(d), _archivos(d)], [_historialDe(cuantos: 6), _quienLoHaTenido(d)])
      : _dosColumnas(
          [_loQueVence(d), _gastosRecientes(d), _ficha(d), _archivos(d)],
          [if (d.lineas.isNotEmpty) _lineasDelCelular(d), _quienLoHaTenido(d), _historialDe(cuantos: 6)],
        );

  /// 9C: las líneas que lleva un celular. Van con él a donde vaya.
  Widget _lineasDelCelular(DetalleDeActivo d) => TarjetaConIcono(
    key: const Key('activo-lineas'),
    icono: Icons.sim_card_outlined,
    titulo: d.lineas.length == 1 ? 'Su línea' : 'Sus líneas',
    subtitulo: 'Van con el celular a donde vaya',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final l in d.lineas)
          _renglon(l.folio, [l.numero, if (l.compania case final c?) c, l.plan.nombre].join(' · ')),
      ],
    ),
  );

  Widget _gastos(DetalleDeActivo d) {
    final s = d.servicio;
    final cancelados = [for (final g in d.gastos) if (!g.vigente) g];
    final vigentes = [for (final g in d.gastos) if (g.vigente) g];

    return TarjetaConIcono(
      key: const Key('activo-gastos'),
      icono: Icons.receipt_long_outlined,
      titulo: _tituloDeGastos(d),
      subtitulo: d.linea != null
          ? 'En ${s.anio}: ${importeEnPantalla(s.gastadoMenores)}'
          : 'En ${s.anio}: ${importeEnPantalla(s.gastadoMenores)} · gasolina ${importeEnPantalla(s.gasolinaMenores)} · '
                'servicio y otros ${importeEnPantalla(s.gastadoMenores - s.gasolinaMenores)}',
      derecha: _vivo && widget.permisos.operar ? _boton(_textoDeRegistrar(d), _registrarGasto) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          _vigentesYCancelados(vigentes.length, cancelados.length),
          TablaDeGastos(
            gastos: _cancelados ? cancelados : vigentes,
            acciones: _accionesDeGasto,
            ocupado: _ocupado,
            vacia: _cancelados ? 'No tiene gastos cancelados.' : null,
          ),
        ],
      ),
    );
  }

  Widget _kilometraje(DetalleDeActivo d) {
    final canceladas = [for (final l in d.lecturas) if (!l.vigente) l];
    final vigentes = [for (final l in d.lecturas) if (l.vigente) l];
    final plan = d.servicio.plan;
    final proximo = d.servicio.proximo;
    final km = d.claseDeLectura == ClaseDeLectura.km;

    return _dosColumnas(
      [
        TarjetaConIcono(
          key: const Key('activo-lecturas'),
          icono: km ? Icons.speed : Icons.timer_outlined,
          titulo: km ? 'Kilometraje' : 'Horas de uso',
          subtitulo: 'Sólo se agrega, nunca se cambia',
          derecha: _vivo && widget.permisos.operar ? _boton('Capturar', _capturarLectura) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              _vigentesYCancelados(vigentes.length, canceladas.length, femenino: 'a'),
              TablaDeLecturas(
                lecturas: _cancelados ? canceladas : vigentes,
                gastos: d.gastos,
                acciones: _accionesDeLectura,
                vacia: _cancelados ? 'No tiene lecturas canceladas.' : null,
              ),
            ],
          ),
        ),
      ],
      [
        TarjetaConIcono(
          key: const Key('activo-servicio'),
          icono: Icons.build_circle_outlined,
          titulo: 'Servicio',
          subtitulo: plan.lleva ? '${plan.enTexto}, lo que llegue primero' : 'No lleva servicio',
          derecha: _vivo && widget.permisos.modificar
              ? _boton('Cambiar', _plan, key: const Key('activo-cambiar-plan'), icono: Icons.edit_outlined)
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (proximo != null) ...[
                _renglon('Próximo', proximo.enTexto(diaDeActivo)),
                _renglon('Falta', proximo.loQueFalta),
                _renglon(
                  'El último',
                  switch (proximo.ultimoDia) {
                    final u? => [
                      diaDeActivo(u),
                      if (proximo.ultimoKm case final k?) '${numeroConComas(k)} km',
                      if (proximo.ultimasHoras case final h?) '${numeroConComas(h)} h',
                    ].join(' · '),
                    null => 'Todavía no se registra ninguno: se cuenta desde la compra y la primera lectura',
                  },
                ),
              ] else
                Text(
                  plan.lleva ? 'Captura el kilometraje para saber cuándo toca.' : 'Si lleva, di cada cuánto.',
                  style: AppTypography.body.copyWith(color: context.colors.textMuted),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _documentos(DetalleDeActivo d) {
    final cerrados = [for (final v in d.vencimientos) if (!v.vigente) v]
      ..sort((a, b) => (b.cerrado?.cuando ?? DateTime(0)).compareTo(a.cerrado?.cuando ?? DateTime(0)));

    return _dosColumnas(
      [
        _loQueVence(d),
        if (cerrados.isNotEmpty)
          TarjetaConIcono(
            key: const Key('activo-vencimientos-cerrados'),
            icono: Icons.history,
            titulo: 'Renovados y cancelados',
            child: TablaDeVencimientos(
              vencimientos: cerrados,
              hoy: _hoy,
              diasDeAviso: d.tipo.diasDeAviso,
              acciones: _accionesDeVencimiento,
              ocupado: _ocupado,
            ),
          ),
      ],
      [_archivos(d)],
    );
  }

  /// «Registrar gasto»; en una línea, «Registrar recarga» o «Registrar renta».
  String _textoDeRegistrar(DetalleDeActivo d) => switch (d.linea) {
    final l? => 'Registrar ${l.plan.gasto.nombre.toLowerCase()}',
    null => 'Registrar gasto',
  };

  /// 9C (p9a-8): paquete o renta, la próxima, lo gastado y desde cuándo.
  List<Widget> _vidriosDeLinea(DetalleDeActivo d, LineaDeActivo l) {
    final s = d.servicio;
    final anio = s.anio == 0 ? _hoy.anio : s.anio;
    final pagos = d.gastos.where((g) => g.vigente && g.clase == l.plan.gasto && g.dia.anio == anio).length;
    final cuantas = l.esPrepago ? (pagos == 1 ? 'recarga' : 'recargas') : (pagos == 1 ? 'renta' : 'rentas');

    return [
      Vidrio(
        l.esPrepago ? 'Paquete' : 'Renta',
        key: const Key('linea-paquete'),
        valor: switch (l.esPrepago ? l.paqueteMenores : l.rentaMenores) {
          final m? => importeEnPantalla(m),
          null => '—',
        },
        nota: l.esPrepago
            ? (l.cadaDias == null ? 'sin decir cada cuántos días' : 'cada ${l.cadaDias} días')
            : (l.diaDeCorte == null ? 'sin día de corte' : 'corte el día ${l.diaDeCorte}'),
        grande: true,
      ),
      Vidrio(
        l.esPrepago ? 'Próxima recarga' : 'Próxima renta',
        key: const Key('linea-proxima'),
        valor: switch (l.proximo) {
          final x? => diaDeActivo(x.dia),
          null => '—',
        },
        nota: switch (l.proximo) {
          final x? => x.cuanto,
          null => l.esPrepago ? 'se sabe con la primera recarga' : 'falta el día de corte',
        },
        grande: true,
      ),
      Vidrio(
        'Gastado en $anio',
        key: const Key('activo-gastado'),
        valor: importeEnPantalla(s.gastadoMenores),
        nota: '$pagos $cuantas',
        grande: true,
      ),
      Vidrio(
        'Desde',
        key: const Key('linea-desde'),
        valor: switch ((d.compra, d.alta)) {
          (final c?, _) => diaDeActivo(c),
          (null, final a?) => fechaCorta(a),
          _ => '—',
        },
        nota: d.compra != null ? 'se compró' : 'se dio de alta',
        grande: true,
      ),
    ];
  }

  Widget _portada(DetalleDeActivo d) {
    final p = widget.permisos;
    final puede = widget.guardia != null;
    final donde = d.donde;
    final s = d.servicio;
    final linea = d.linea;
    final celular = linea?.celular;
    final lectura = d.claseDeLectura;
    final debajo = linea != null ? linea.debajo : [
      if ([d.marca, d.modelo].nonNulls.join(' ') case final m when m.isNotEmpty) m,
      if (d.placas case final x?) 'placas $x',
      if (d.serie case final x?) 'serie $x',
      if (d.talla case final x?) 'talla $x',
      if (d.compra case final c?) 'comprado el ${diaDeActivo(c)}',
    ].join(' · ');

    final vidrios = linea != null ? _vidriosDeLinea(d, linea) : [
      if (lectura != null)
        Vidrio(
          lectura.nombre,
          key: const Key('activo-lectura'),
          valor: s.ultimaDe(lectura)?.enTexto ?? '—',
          nota: switch (s.ultimaDe(lectura)) {
            final l? => '${diaDeActivo(l.dia)} · ${l.quien}',
            null => 'todavía no se captura',
          },
          grande: true,
        )
      else
        Vidrio(
          'Dónde está',
          key: const Key('activo-donde'),
          valor: donde?.nombre ?? '—',
          nota: donde == null ? 'dado de baja' : '${donde.abajo} · desde ${diaDeActivo(donde.desde)}',
          grande: true,
        ),
      if (s.plan.lleva)
        Vidrio(
          'Próximo servicio',
          key: const Key('activo-proximo-servicio'),
          valor: switch (s.proximo) {
            final x? => switch ((x.enKm, x.enHoras, x.dia)) {
              (final k?, _, _) => '${numeroConComas(k)} km',
              (_, final h?, _) => '${numeroConComas(h)} h',
              (_, _, final f?) => diaDeActivo(f),
              _ => '—',
            },
            null => '—',
          },
          nota: switch (s.proximo) {
            final x? => [
              if (x.dia case final f? when x.enKm != null || x.enHoras != null) 'o el ${diaDeActivo(f)}',
              x.loQueFalta,
            ].join(' · '),
            null => s.plan.enTexto,
          },
          grande: true,
        )
      else
        Vidrio(
          'Resguardo',
          key: const Key('activo-resguardo'),
          valor: donde?.resguardo?.folio ?? '—',
          nota: switch (donde?.resguardo) {
            null => donde?.esPersona ?? false ? 'se entregó sin resguardo' : 'sólo a una persona',
            final r => r.firmado ? 'firmado' : 'sin firmar',
          },
          grande: true,
        ),
      Vidrio(
        'Gastado en ${s.anio == 0 ? _hoy.anio : s.anio}',
        key: const Key('activo-gastado'),
        valor: importeEnPantalla(s.gastadoMenores),
        nota: 'gasolina ${importeEnPantalla(s.gasolinaMenores)} · servicio y otros '
            '${importeEnPantalla(s.gastadoMenores - s.gasolinaMenores)}',
        grande: true,
      ),
      Vidrio(
        'Costo',
        key: const Key('activo-costo'),
        valor: d.costoMenores == null ? '—' : importeEnPantalla(d.costoMenores),
        nota: switch ((d.proveedor, d.vigenteDe('factura'))) {
          (final x?, _?) => 'de $x · con factura',
          (final x?, null) => 'de $x',
          (null, _?) => 'con factura',
          _ => 'sin proveedor',
        },
        grande: true,
      ),
    ];

    final mas = <(String, String, IconData, VoidCallback)>[
      if (!d.estaDeBaja && p.operar) ('activo-agregar-vencimiento-menu', 'Agregar un vencimiento', Icons.event_outlined, _agregarVencimiento),
      if (!d.estaDeBaja && p.modificar && linea == null)
        ('activo-plan', 'Cada cuánto toca servicio', Icons.build_circle_outlined, _plan),
      if (!d.estaDeBaja && p.modificar) ('activo-corregir', 'Corregir la ficha', Icons.edit_outlined, _corregir),
      if (!d.estaDeBaja && p.archivar) ('activo-dar-de-baja', 'Dar de baja', Icons.archive_outlined, _darDeBaja),
    ];

    return PortadaAzul(
      key: const Key('activo-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,
                  children: [
                    RotuloClaro('${d.folio} · ${d.tipo.nombre}'),
                    Row(
                      spacing: AppSpacing.sm,
                      children: [
                        IconoClaro(iconoDeFamilia(d.tipo.familia)),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                linea != null ? 'Línea ${linea.numero}' : d.nombre,
                                style: AppTypography.heading2.copyWith(color: Colors.white),
                              ),
                              if (debajo.isNotEmpty) TextoClaro(debajo),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PildoraClara(
                switch ((donde, d.baja)) {
                  (_, final b?) => b.motivo.nombre,
                  (Tenencia(donde: DondeEsta.persona || DondeEsta.servicio), _) => 'Con alguien',
                  (Tenencia(donde: DondeEsta.sucursal), _) => 'En bodega',
                  _ => 'Fuera',
                },
                key: const Key('activo-estado'),
                icono: d.estaDeBaja ? Icons.archive_outlined : Icons.check_circle_outline,
                buena: !d.estaDeBaja,
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              if (donde case final t?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.sm,
                  children: [
                    if (t.empleadoId case final id?) InicialesRedondas(id: id, nombre: t.nombre, lado: 36),
                    Text.rich(
                      TextSpan(
                        style: AppTypography.body.copyWith(color: AppColors.sobreAzulTexto),
                        children: celular != null
                            ? [
                                const TextSpan(text: 'Va en el celular '),
                                TextSpan(
                                  text: '${celular.folio} ${celular.nombre}',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                                TextSpan(text: t.esPersona ? ', que trae ' : ', que está en '),
                                TextSpan(
                                  text: t.nombre,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                                if (t.detalle case final x?) TextSpan(text: ' · $x'),
                              ]
                            : [
                                TextSpan(text: t.esPersona ? 'Lo trae ' : 'Está en '),
                                TextSpan(
                                  text: t.nombre,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                                TextSpan(text: ' · desde ${diaDeActivo(t.desde)}'),
                              ],
                      ),
                    ),
                    if ((t.empleadoId, widget.alVerExpediente) case (final id?, final ver?))
                      InkWell(
                        key: const Key('activo-expediente'),
                        onTap: () => ver(id),
                        child: Text(
                          'ver su expediente',
                          style: AppTypography.body.copyWith(
                            color: Colors.white,
                            decoration: TextDecoration.underline,
                            decorationColor: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              if (puede)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (!d.estaDeBaja && p.operar)
                      BotonDePortada(
                        key: const Key('activo-registrar-gasto'),
                        texto: _textoDeRegistrar(d),
                        icono: linea != null ? Icons.add : Icons.receipt_long_outlined,
                        alPulsar: _registrarGasto,
                      ),
                    if (!d.estaDeBaja && p.operar && linea != null)
                      BotonDePortada(
                        key: const Key('activo-cambiar-celular'),
                        texto: 'Cambiar de celular',
                        icono: Icons.smartphone,
                        contorno: true,
                        alPulsar: _cambiarDeCelular,
                      ),
                    if (!d.estaDeBaja && p.operar && lectura != null)
                      BotonDePortada(
                        key: const Key('activo-capturar-lectura'),
                        texto: lectura == ClaseDeLectura.km ? 'Kilometraje' : 'Horas',
                        icono: lectura == ClaseDeLectura.km ? Icons.speed : Icons.timer_outlined,
                        contorno: true,
                        alPulsar: _capturarLectura,
                      ),
                    if (!d.estaDeBaja && p.operar && celular == null)
                      BotonDePortada(
                        key: const Key('activo-entregar'),
                        texto: 'Cambiar quién lo tiene',
                        icono: Icons.swap_horiz,
                        contorno: true,
                        alPulsar: _entregar,
                      ),
                    if (mas.isNotEmpty)
                      PopupMenuButton<int>(
                        key: const Key('activo-mas'),
                        tooltip: 'Más',
                        onSelected: (i) => mas[i].$4(),
                        itemBuilder: (context) => [
                          for (final (i, m) in mas.indexed)
                            PopupMenuItem(
                              key: Key(m.$1),
                              value: i,
                              child: Row(spacing: AppSpacing.sm, children: [Icon(m.$3, size: 18), Flexible(child: Text(m.$2))]),
                            ),
                        ],
                        child: IgnorePointer(
                          child: BotonDePortada(texto: '⋯ Más', contorno: true, alPulsar: () {}),
                        ),
                      ),
                    if (d.estaDeBaja && p.archivar)
                      BotonDePortada(
                        key: const Key('activo-reactivar'),
                        texto: 'Reactivar',
                        icono: Icons.unarchive_outlined,
                        contorno: true,
                        alPulsar: _reactivar,
                      ),
                  ],
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  Widget _renglon(String titulo, String valor) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 170,
          child: Text(titulo, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
        ),
        Expanded(child: Text(valor, style: AppTypography.body)),
      ],
    ),
  );

  Widget _ficha(DetalleDeActivo d) => TarjetaConIcono(
    key: const Key('activo-ficha'),
    icono: Icons.badge_outlined,
    titulo: 'Ficha',
    subtitulo: 'Dado de alta por ${d.quienLoDioDeAlta}${d.alta == null ? '' : ' el ${fechaCorta(d.alta!)}'}',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _renglon('Tipo', d.tipo.nombre),
        if (d.linea case final l?) ...[
          _renglon('Número', l.numero),
          if (l.compania case final c?) _renglon('Compañía', c),
          _renglon('Plan', l.plan.nombre),
          if (l.chip case final c?) _renglon('Chip (ICCID)', c),
          _renglon('Celular', switch (l.celular) {
            final c? => '${c.folio} · ${c.nombre}',
            null => 'va sola',
          }),
        ],
        if (d.marca case final x?) _renglon('Marca', x),
        if (d.modelo case final x?) _renglon('Modelo', x),
        if (d.serie case final x?) _renglon('Serie', x),
        if (d.placas case final x?) _renglon('Placas', x),
        if (d.talla case final x?) _renglon('Talla', x),
        for (final c in d.tipo.campos)
          if (d.valoresPropios[c.id] case final v?) _renglon(c.etiqueta, v),
        if (d.costoMenores case final c?) _renglon('Costo', importeEnPantalla(c)),
        if (d.compra case final c?) _renglon('Se compró el', diaDeActivo(c)),
        if (d.proveedor case final x?) _renglon('Proveedor', x),
        if (d.notas case final x?) _renglon('Notas', x),
      ],
    ),
  );

  Widget _archivos(DetalleDeActivo d) {
    final puedeSubir = widget.permisos.operar && widget.guardia != null && !d.estaDeBaja;
    final resguardo = d.donde?.resguardo;

    Widget renglon({
      required Key key,
      required IconData icono,
      required String titulo,
      required String detalle,
      required List<Widget> acciones,
    }) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(icono, color: context.colors.textMuted),
          Expanded(child: ArribaYAbajo(titulo, detalle)),
          ...acciones,
        ],
      ),
    );

    Widget boton(String texto, String que, VoidCallback alPulsar, {Key? key}) => TextButton(
      key: key,
      onPressed: _ocupado == null ? alPulsar : null,
      child: _ocupado == que
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(texto),
    );

    List<Widget> deUnArchivo(String clase, String nombre) {
      final a = d.vigenteDe(clase);

      return [
        renglon(
          key: Key('activo-archivo-$clase'),
          icono: clase == 'foto' ? Icons.photo_outlined : Icons.receipt_long_outlined,
          titulo: nombre,
          detalle: switch (a) {
            null => 'Todavía no se sube',
            final x => [x.nombre, x.quien, if (x.cuando case final c?) fechaCorta(c)].join(' · '),
          },
          acciones: [
            if (a != null) boton('Ver', clase, () => _ver(a), key: Key('activo-ver-$clase')),
            if (puedeSubir)
              boton(a == null ? 'Subir' : 'Sustituir', clase, () => _subir(clase), key: Key('activo-subir-$clase')),
          ],
        ),
      ];
    }

    return TarjetaConIcono(
      key: const Key('activo-archivos'),
      icono: Icons.folder_outlined,
      titulo: 'Archivos',
      subtitulo: 'PDF o imagen. Uno nuevo sustituye al anterior, que se conserva',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (resguardo case final r?)
            renglon(
              key: const Key('activo-archivo-resguardo'),
              icono: r.firmado ? Icons.verified_outlined : Icons.draw_outlined,
              titulo: 'Resguardo ${r.folio}',
              detalle: r.firmado ? 'Firmado' : 'Sin firmar: imprímelo y sube la hoja firmada',
              acciones: [
                boton('PDF', 'pdf', () => _resguardoEnPdf(r), key: const Key('activo-resguardo-pdf')),
                if (r.firmado) boton('Ver firmado', 'firmado', () => _verFirmado(r), key: const Key('activo-ver-firmado')),
                if (puedeSubir)
                  boton(
                    r.firmado ? 'Sustituir firmado' : 'Subir firmado',
                    'firmado',
                    () => _subirFirmado(r),
                    key: const Key('activo-subir-firmado'),
                  ),
              ],
            ),
          ...deUnArchivo('factura', 'Factura'),
          ...deUnArchivo('foto', 'Foto'),
          if (d.donde case final t? when t.esPersona && t.empleadoId != null)
            renglon(
              key: const Key('activo-bienes-a-cargo'),
              icono: Icons.inventory_outlined,
              titulo: 'Todo lo que tiene a cargo ${t.nombre.split(' ').first}',
              detalle: 'Una hoja con todos sus bienes, para revisarla y firmarla',
              acciones: [boton('PDF', 'pdf', () => _bienesACargo(t))],
            ),
        ],
      ),
    );
  }

  Widget _quienLoHaTenido(DetalleDeActivo d) {
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('activo-quien'),
      icono: Icons.people_outline,
      titulo: 'Quién lo ha tenido',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in d.tenencias.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: AppSpacing.xs,
                    children: [
                      Icon(iconoDeDonde(t.donde), size: 16, color: colors.textMuted),
                      Expanded(child: Text(t.nombre, style: AppTypography.bodyStrong)),
                      if (t.hasta == null && !d.estaDeBaja) const Etiqueta('Hoy'),
                    ],
                  ),
                  Text(
                    [
                      if (t.detalle case final x?) x,
                      t.hasta == null ? 'desde ${diaDeActivo(t.desde)}' : '${diaDeActivo(t.desde)} a ${fechaCorta(t.hasta!)}',
                      if (t.condicion case final c?) 'condición ${c.nombre.toLowerCase()}',
                      if (t.loQueVa case final x?) 'con $x',
                      if (t.resguardo case final r?) 'resguardo ${r.folio} ${r.firmado ? 'firmado' : 'sin firmar'}',
                      if (t.entrego case final x?) 'entregó $x',
                    ].join(' · '),
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Con [cuantos], sólo los más recientes y un enlace a todo.
  Widget _historialDe({int? cuantos}) {
    final colors = context.colors;
    final todos = _historial;
    final mas = cuantos != null && (todos?.length ?? 0) > cuantos;

    return TarjetaConIcono(
      key: const Key('activo-historial'),
      icono: Icons.history,
      titulo: 'Historial',
      derecha: mas
          ? _boton('Ver todo', () => setState(() => _pestana = _Pestana.historial), icono: Icons.chevron_right)
          : null,
      child: switch (mas ? todos!.take(cuantos).toList() : todos) {
        null => const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Center(child: CircularProgressIndicator()),
        ),
        [] => Text('Todavía no hay nada que contar.', style: AppTypography.body.copyWith(color: colors.textMuted)),
        final h => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, e) in h.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: colors.borderSubtle))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.queFue, style: AppTypography.bodyStrong),
                    Text(
                      [if (e.quien case final q?) q, if (e.cuando case final c?) fechaYHora(c), ...e.cambios].join(' · '),
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                    if (e.motivo case final m?)
                      Text('${e.rotuloDelMotivo}: $m', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
          ],
        ),
      },
    );
  }
}

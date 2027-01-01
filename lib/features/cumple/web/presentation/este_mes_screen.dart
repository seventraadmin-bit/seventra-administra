import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart' show nombresDeEstados;
import '../modelos/documentos.dart';
import 'contrato_del_proveedor.dart';
import 'lista_del_servicio.dart';
import 'lo_que_guardamos.dart';
import 'piezas_de_cumple.dart';

/// **ESTE MES** (CU-4), del lado del proveedor. Imágenes aprobadas 3, 4 y 5:
///
/// * qué pide cada cliente, documento por documento, con **cada parte por su nombre y en qué
///   formato** («que no pase lo de otros portales, que no dicen qué quieren ni en qué formato»);
/// * «Subir documentos»: todo junto y Cumple lo acomoda, o «Subir aquí» en la parte exacta;
/// * lo que subió se puede **quitar**, con motivo;
/// * un documento rechazado dice qué pasó, qué subir y de dónde sacarlo.
///
/// Reconocer y revisar lo hace el servidor; aquí sólo se pinta lo que dice.
class EsteMesScreen extends StatefulWidget {
  const EsteMesScreen({
    required this.repositorio,
    required this.empresaId,
    this.elegirVarios = elegirVariosArchivos,
    this.elegirUno = elegirArchivo,
    this.abrir = abrirArchivo,
    this.hoy,
    this.guardia,
    super.key,
  });

  /// El de la sesión: lo corregido del contrato (CU-8A) no se pierde sin preguntar.
  final GuardiaDeSalida? guardia;

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final SelectorDeVariosArchivos elegirVarios;
  final SelectorDeArchivo elegirUno;

  /// «Ver»: abre el archivo subido en el navegador.
  final AbridorDeArchivo abrir;

  /// Sólo para las pruebas.
  final DateTime? hoy;

  @override
  State<EsteMesScreen> createState() => _EsteMesScreenState();
}

/// Todo lo que se puede subir de una vez.
const _extensionesDeTodo = ['pdf', 'xml', 'zip', 'xlsx', 'jpg', 'jpeg', 'png'];

class _EsteMesScreenState extends State<EsteMesScreen> {
  late DateTime _mesElegido = MesDeCumple.anterior(widget.hoy);
  MesDelProveedor? _mes;
  Failure? _fallo;
  bool _cargando = true;
  bool _subiendo = false;

  /// «3 de 9»: cuántos van de la subida en curso.
  int _subidos = 0;
  int _porSubir = 0;

  /// La hoja de «Revisamos tus archivos» (imagen 4), si se acaba de subir algo.
  List<ArchivoSubido>? _resultados;

  /// El documento abierto (imagen 5).
  String? _documentoAbierto;

  String get _periodo => MesDeCumple.clave(_mesElegido);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(EsteMesScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) {
      _resultados = null;
      _documentoAbierto = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.mes(widget.empresaId, _periodo);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: (m) => _mes = m, failure: (f) => _fallo = f);
    });
  }

  /// Después de confirmar la lista: el mes cambia sin quitar la pantalla de enfrente.
  Future<void> _recargarEnSilencio() async {
    final r = await widget.repositorio.mes(widget.empresaId, _periodo);
    if (!mounted) return;
    r.when(ok: (m) => setState(() => _mes = m), failure: (_) {});
  }

  void _cambiarMes(int cuantos) {
    setState(() => _mesElegido = DateTime(_mesElegido.year, _mesElegido.month + cuantos));
    _cargar();
  }

  // ---------------------------------------------------------------------------
  // Subir
  // ---------------------------------------------------------------------------

  Future<void> _subirTodo() async {
    final archivos = await widget.elegirVarios(_extensionesDeTodo);
    if (archivos.isEmpty || !mounted) return;
    await _subir(archivos);
  }

  /// «Subir aquí» / «Subir otro»: en la parte exacta de un documento. Toda parte admite más de
  /// un archivo (recibos de nómina, varias hojas), así que se pueden elegir varios de una vez;
  /// sólo la lista de la plantilla se sube de uno en uno.
  Future<void> _subirAqui({
    required String ligaId,
    required String regla,
    required String parte,
    required List<String> tipos,
    String? periodo,
    bool varios = true,
  }) async {
    final extensiones = extensionesDe(tipos);
    final List<ArchivoElegido> archivos;
    if (varios) {
      archivos = await widget.elegirVarios(extensiones);
    } else {
      final uno = await widget.elegirUno(extensiones);
      archivos = [if (uno != null) uno];
    }
    if (archivos.isEmpty || !mounted) return;
    await _subir(archivos, ligaId: ligaId, regla: regla, parte: parte, periodo: periodo);
  }

  Future<void> _subir(
    List<ArchivoElegido> archivos, {
    String? ligaId,
    String? regla,
    String? parte,
    String? periodo,
  }) async {
    setState(() {
      _subiendo = true;
      _subidos = 0;
      _porSubir = archivos.length;
    });
    final resultados = <ArchivoSubido>[];
    Failure? fallo;
    // Uno por uno: un archivo malo no tumba a los demás.
    for (final a in archivos) {
      final r = await widget.repositorio.subir(
        widget.empresaId,
        nombre: a.nombre,
        bytes: a.bytes,
        periodo: periodo ?? _periodo,
        ligaId: ligaId,
        regla: regla,
        parte: parte,
      );
      r.when(ok: resultados.addAll, failure: (f) => fallo = f);
      if (mounted) setState(() => _subidos++);
    }
    if (!mounted) return;
    setState(() {
      _subiendo = false;
      if (resultados.isNotEmpty) {
        _resultados = resultados;
        _documentoAbierto = null;
      }
    });
    if (fallo case final f?) RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f));
    await _cargar();
  }

  // ---------------------------------------------------------------------------
  // Quitar, colocar
  // ---------------------------------------------------------------------------

  Future<void> _quitar(String documentoId, String archivoId, String nombre) async {
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'Quitar «$nombre»',
      etiquetaMotivo: '¿Por qué lo quitas?',
      advertencia: 'Se quita de este documento. Queda en tu historial con la fecha y el motivo.',
      confirmarLabel: 'Quitar',
      cancelarLabel: 'Cancelar',
      errorMotivoRequerido: 'Escribe por qué lo quitas.',
      destructivo: true,
    );
    if (motivo == null || !mounted) return;
    final r = await widget.repositorio.quitar(widget.empresaId, documentoId, archivoId, motivo);
    if (!mounted) return;
    r.when(
      ok: (_) => RisegFeedback.showSuccess(context, 'Listo: «$nombre» ya no está en el documento.'),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
    );
    await _cargar();
    _refrescarDetalle();
  }

  /// «Ver» (S8): abre el archivo que subió, el PDF tal cual.
  Future<void> _ver(String archivoId, String nombre) async {
    final r = await widget.repositorio.abrirEntrega(widget.empresaId, archivoId, nombre: nombre);
    if (!mounted) return;
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  /// «Quitar» de un archivo sin acomodar (S8): con motivo; queda en el historial, no se borra.
  Future<void> _quitarSinColocar(String archivoId, String nombre) async {
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'Quitar «$nombre»',
      etiquetaMotivo: '¿Por qué lo quitas?',
      advertencia: 'Sale de «Archivos sin acomodar». Queda en tu historial con la fecha y el motivo.',
      confirmarLabel: 'Quitar',
      cancelarLabel: 'Cancelar',
      errorMotivoRequerido: 'Escribe por qué lo quitas.',
      destructivo: true,
    );
    if (motivo == null || !mounted) return;
    final r = await widget.repositorio.quitarEntrega(widget.empresaId, archivoId, motivo);
    if (!mounted) return;
    r.when(
      ok: (_) => RisegFeedback.showSuccess(context, 'Listo: quitaste «$nombre».'),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
    );
    await _cargar();
  }

  /// «¿Qué documento es?»: el proveedor dice dónde va un archivo que Cumple no reconoció.
  Future<void> _elegirDocumento(String archivoId, String nombre) async {
    final mes = _mes;
    if (mes == null) return;
    final opciones = [
      for (final c in mes.clientes)
        if (c.puedeEntregar)
          for (final d in c.documentos)
            for (final p in d.partes) _Opcion(cliente: c, documento: d, parte: p),
    ];
    final elegida = await showDialog<_Opcion>(
      context: context,
      builder: (_) => _DialogoQueDocumentoEs(nombre: nombre, opciones: opciones),
    );
    if (elegida == null || !mounted) return;
    final r = await widget.repositorio.asignar(
      widget.empresaId,
      archivoId,
      regla: elegida.documento.codigo,
      parte: elegida.parte.codigo,
      periodo: _periodo,
      ligaId: elegida.cliente.ligaId,
    );
    if (!mounted) return;
    r.when(
      ok: (rev) => setState(() {
        _resultados = [ArchivoSubido(nombre: nombre, resultado: 'guardado', id: archivoId, hijos: const [], revision: rev)];
      }),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
    );
    await _cargar();
  }

  final _llaveDelDetalle = GlobalKey<_DetalleState>();

  void _refrescarDetalle() => _llaveDelDetalle.currentState?._cargar();

  // ---------------------------------------------------------------------------
  // Pantalla
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => TemaDeCumple(child: Builder(builder: _pantalla));

  Widget _pantalla(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: switch ((_documentoAbierto, _resultados)) {
            (final id?, _) => _Detalle(
              key: _llaveDelDetalle,
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              documentoId: id,
              alVolver: () => setState(() => _documentoAbierto = null),
              alQuitar: _quitar,
              alVer: _ver,
              alSubir: _subirAqui,
              alCambiar: _cargar,
            ),
            (_, final r?) => _Resultados(
              resultados: r,
              mes: _mes,
              periodo: _periodo,
              alVolver: () => setState(() => _resultados = null),
              alSubirMas: _subiendo ? null : _subirTodo,
              alAbrir: (id) => setState(() => _documentoAbierto = id),
              alElegir: _elegirDocumento,
            ),
            _ => _vistaDelMes(),
          },
        ),
        if (_subiendo)
          Positioned.fill(
            child: ColoredBox(
              color: const Color(0x66FFFFFF),
              child: Center(child: _Revisando(subidos: _subidos, total: _porSubir)),
            ),
          ),
      ],
    ),
  );

  Widget _vistaDelMes() {
    if (_fallo case final f?) {
      return RisegTarjeta(
        hijo: RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudieron cargar tus documentos',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
      );
    }
    final mes = _mes;
    if (mes == null || (_cargando && mes.periodo != _periodo)) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.huge),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final documentos = [for (final c in mes.clientes) ...c.documentos];
    final listos = documentos.where((d) => d.estado == EstadoDeDocumento.listo).length;
    final faltan = documentos.length - listos;
    final pendientes = [
      for (final d in documentos)
        if (d.estado != EstadoDeDocumento.listo && d.fechaLimite != null) d.fechaLimite!,
    ]..sort();
    final detienen = [
      for (final c in mes.clientes)
        if (c.documentos.any((d) => d.detienePago && d.estado != EstadoDeDocumento.listo)) c.nombre,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        _Encabezado(
          periodo: _periodo,
          faltan: faltan,
          listos: listos,
          total: documentos.length,
          primeraFecha: pendientes.firstOrNull,
          alAnterior: () => _cambiarMes(-1),
          alSiguiente: () => _cambiarMes(1),
          alSubir: _subiendo || mes.clientes.isEmpty ? null : _subirTodo,
        ),
        if (detienen.isNotEmpty)
          _Aviso(
            icono: Icons.payments_outlined,
            titulo: 'Si falta algo que detiene el pago, ${_unirNombres(detienen)} no '
                '${detienen.length == 1 ? 'podrá' : 'podrán'} liberar el pago de ${MesDeCumple.enPalabras(_periodo)}',
            detalle: 'Abajo dice qué detiene el pago y qué no.',
          ),
        if (mes.sinColocar.isNotEmpty) _SinColocar(
            archivos: mes.sinColocar,
            alElegir: _elegirDocumento,
            alVer: _ver,
            alQuitar: _quitarSinColocar,
          ),
        if (mes.clientes.isEmpty)
          const RisegTarjeta(
            hijo: RisegEmptyState(
              icon: Icons.handshake_outlined,
              title: 'Todavía ningún cliente te pide documentos',
              message: 'Cuando una empresa te invite y aceptes, aquí aparece lo que te pide cada mes.',
            ),
          ),
        for (final c in mes.clientes)
          _TarjetaDeCliente(
            cliente: c,
            periodo: _periodo,
            alAbrir: (id) => setState(() => _documentoAbierto = id),
            alQuitar: _quitar,
            alSubir: _subirAqui,
            contrato: (ligaId, alVer) => AvisoDelContrato(
              key: Key('cumple-contrato-$ligaId'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: ligaId,
              alVerElContrato: alVer,
              guardia: widget.guardia,
            ),
            lista: (ligaId, puedeConfirmar) => ListaDelServicio(
              key: Key('cumple-lista-$ligaId-$_periodo'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              ligaId: ligaId,
              periodo: _periodo,
              puedeConfirmar: puedeConfirmar,
              alCambiar: _recargarEnSilencio,
            ),
          ),
        // CU-13 · lo que SEVENTRA guarda de lo suyo, hasta cuándo, y bajarlo antes de que se borre.
        TarjetaDeGuardado(
          key: const Key('cumple-lo-que-guardamos'),
          repositorio: widget.repositorio,
          empresaId: widget.empresaId,
          nombres: {for (final d in documentos) d.codigo: d.nombre},
        ),
      ],
    );
  }
}

String _unirNombres(List<String> n) =>
    n.length == 1 ? n.first : '${n.sublist(0, n.length - 1).join(', ')} y ${n.last}';

String _lugar(String alcance, String? estado) => switch (alcance) {
  'estado' => estado == null ? 'Un estado' : nombresDeEstados([estado]),
  'servicio' => 'Este servicio',
  _ => 'Toda la empresa',
};

/// Lo que dicen los avisos de la revisión, en palabras.
String _aviso(String codigo) => switch (codigo) {
  'fecha_sin_confirmar' => 'No pudimos leer la fecha: revisa que sea del mes correcto.',
  'sentido_sin_confirmar' => 'No pudimos confirmar si la opinión es positiva: revísala.',
  'sin_leer' => 'No pudimos leer el contenido; una persona lo revisará si hace falta.',
  _ => codigo,
};

RisegStatusBadge _insignia(EstadoDeDocumento e) => RisegStatusBadge(
  label: e.nombre,
  tone: switch (e) {
    EstadoDeDocumento.listo => RisegStatusTone.success,
    EstadoDeDocumento.rechazado => RisegStatusTone.error,
    EstadoDeDocumento.incompleto => RisegStatusTone.warning,
    EstadoDeDocumento.falta => RisegStatusTone.warning,
    EstadoDeDocumento.enRevision => RisegStatusTone.info,
  },
);

/// Un solo chip por archivo (no «Aceptado» y junto «Pendiente de revisión»): rechazado, recibido
/// sin verificar todavía, o verificado con su fuente.
/// `por_revisar` (0133) no es rechazo: lo decide una persona de SEVENTRA (regla 19).
RisegStatusBadge insigniaDelArchivo(String veredicto, Verificacion? v) => switch ((veredicto, v)) {
  (veredictoPorRevisar, _) => const RisegStatusBadge(label: 'Para revisión', tone: RisegStatusTone.warning),
  ('aceptado', final v?) when v.verificado || v.rechazado => insigniaDeVerificacion(v),
  ('aceptado', null) => const RisegStatusBadge(label: 'Aceptado', tone: RisegStatusTone.success),
  ('aceptado', _) => const RisegStatusBadge(label: 'Recibido · falta verificar', tone: RisegStatusTone.info),
  _ => const RisegStatusBadge(label: 'Rechazado', tone: RisegStatusTone.error),
};

/// CU-5: cómo va la verificación de un archivo con su fuente oficial.
RisegStatusBadge insigniaDeVerificacion(Verificacion v) => RisegStatusBadge(
  label: v.enPalabras,
  tone: v.verificado
      ? RisegStatusTone.success
      : v.rechazado
          ? RisegStatusTone.error
          : RisegStatusTone.info,
);

// -----------------------------------------------------------------------------
// Imagen 3 · el encabezado verde
// -----------------------------------------------------------------------------

class _Encabezado extends StatelessWidget {
  const _Encabezado({
    required this.periodo,
    required this.faltan,
    required this.listos,
    required this.total,
    required this.primeraFecha,
    required this.alAnterior,
    required this.alSiguiente,
    required this.alSubir,
  });

  final String periodo;
  final int faltan;
  final int listos;
  final int total;
  final DateTime? primeraFecha;
  final VoidCallback alAnterior;
  final VoidCallback alSiguiente;
  final VoidCallback? alSubir;

  @override
  Widget build(BuildContext context) {
    const claro = Color(0xFFD5EEDF);
    final hoy = DateTime.now();
    final vencido = primeraFecha != null && primeraFecha!.isBefore(DateTime(hoy.year, hoy.month, hoy.day));
    final titulo = switch ((total, faltan)) {
      (0, _) => 'Nada que entregar este mes',
      (_, 0) => 'Todo listo',
      (_, 1) => 'Te falta 1 documento',
      (_, final n) => 'Te faltan $n documentos',
    };
    final detalle = switch ((faltan, primeraFecha)) {
      (0, _) => 'Tus clientes ya tienen todo lo de ${MesDeCumple.enPalabras(periodo)}.',
      (_, final f?) when vencido => 'Ya pasó la fecha límite del ${diaDe(f)}. Súbelo cuanto antes.',
      (_, final f?) => 'Todavía estás en plazo. Lo primero vence el ${diaDe(f)}.',
      _ => 'Sube lo que falta cuando lo tengas.',
    };

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: const BoxDecoration(
        borderRadius: AppRadius.lgRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ColoresDeCumple.verdeClaro, ColoresDeCumple.verde, ColoresDeCumple.tinta],
          stops: [0, 0.45, 1],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: const Key('este-mes-anterior'),
                        tooltip: 'Mes anterior',
                        onPressed: alAnterior,
                        icon: const Icon(Icons.chevron_left, color: Colors.white),
                      ),
                      Text(
                        'DOCUMENTOS DE ${MesDeCumple.enPalabras(periodo).toUpperCase()}',
                        style: AppTypography.label.copyWith(color: claro, letterSpacing: 1.2),
                      ),
                      IconButton(
                        key: const Key('este-mes-siguiente'),
                        tooltip: 'Mes siguiente',
                        onPressed: alSiguiente,
                        icon: const Icon(Icons.chevron_right, color: Colors.white),
                      ),
                    ],
                  ),
                  Text(titulo, style: AppTypography.heading1.copyWith(color: Colors.white, fontSize: 34)),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(detalle, style: AppTypography.body.copyWith(color: claro, fontSize: 16)),
                ],
              ),
              FilledButton.icon(
                key: const Key('este-mes-subir'),
                onPressed: alSubir,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: ColoresDeCumple.verde,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                  textStyle: AppTypography.bodyStrong.copyWith(fontSize: 15),
                ),
                icon: const Icon(Icons.cloud_upload_outlined, color: ColoresDeCumple.verde),
                label: const Text('Subir documentos'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              _CajaDeCifra(nombre: 'Listos', valor: '$listos de $total'),
              _CajaDeCifra(
                nombre: 'Primera fecha límite',
                valor: primeraFecha == null ? '—' : diaDe(primeraFecha),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CajaDeCifra extends StatelessWidget {
  const _CajaDeCifra({required this.nombre, required this.valor});

  final String nombre;
  final String valor;

  @override
  Widget build(BuildContext context) => Container(
    width: 260,
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(nombre, style: AppTypography.body.copyWith(color: const Color(0xFFD5EEDF))),
        Text(valor, style: AppTypography.heading2.copyWith(color: Colors.white)),
      ],
    ),
  );
}

/// La franja amarilla (o roja) de «detiene el pago».
class _Aviso extends StatelessWidget {
  const _Aviso({required this.icono, required this.titulo, required this.detalle, this.grave = false});

  final IconData icono;
  final String titulo;
  final String detalle;
  final bool grave;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tono = grave ? colors.error : colors.warning;
    final fondo = grave ? colors.errorBg : colors.warningBg;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: tono, width: 2),
      ),
      child: Row(
        children: [
          Icon(icono, color: tono, size: 30),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong.copyWith(fontSize: 16)),
                Text(detalle, style: AppTypography.body.copyWith(color: colors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Lo que pide cada cliente
// -----------------------------------------------------------------------------

typedef _AlQuitar = Future<void> Function(String documentoId, String archivoId, String nombre);
typedef _AlSubirAqui = Future<void> Function({
  required String ligaId,
  required String regla,
  required String parte,
  required List<String> tipos,
  String? periodo,
  bool varios,
});

/// El aviso del contrato de un servicio (CU-8A): la liga y cómo abrir el documento.
typedef _AvisoDelContrato = Widget Function(String ligaId, VoidCallback alVer);

/// La lista de trabajadores que arma Cumple (CU-8B): la liga y si se puede confirmar.
typedef _ListaDelServicio = Widget Function(String ligaId, bool puedeConfirmar);

class _TarjetaDeCliente extends StatelessWidget {
  const _TarjetaDeCliente({
    required this.cliente,
    required this.periodo,
    required this.alAbrir,
    required this.alQuitar,
    required this.alSubir,
    this.contrato,
    this.lista,
  });

  final ClienteDelMes cliente;
  final String periodo;
  final ValueChanged<String> alAbrir;
  final _AlQuitar alQuitar;
  final _AlSubirAqui alSubir;
  final _AvisoDelContrato? contrato;
  final _ListaDelServicio? lista;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ordenados = [...cliente.documentos]
      ..sort((a, b) => (a.fechaLimite ?? DateTime(9999)).compareTo(b.fechaLimite ?? DateTime(9999)));
    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Lo que te pide ${cliente.nombre}', style: AppTypography.heading3)),
              Text('${cliente.listos} de ${cliente.total} listos',
                  style: AppTypography.body.copyWith(color: colors.textMuted)),
            ],
          ),
          if (cliente.total > 0) ...[
            const SizedBox(height: AppSpacing.xs),
            ClipRRect(
              borderRadius: AppRadius.smRadius,
              child: LinearProgressIndicator(
                value: cliente.listos / cliente.total,
                minHeight: 8,
                color: ColoresDeCumple.verde,
                backgroundColor: colors.neutralBg,
              ),
            ),
          ],
          if (!cliente.puedeEntregar) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Este cliente tiene Cumple en pausa: por ahora no se le entrega nada.',
              style: AppTypography.body.copyWith(color: colors.warning),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          for (final d in ordenados)
            _RenglonDeDocumento(
              key: Key('documento-${cliente.ligaId}-${d.codigo}-${d.estadoDeLaRepublica ?? ''}'),
              documento: d,
              cliente: cliente,
              periodo: periodo,
              alAbrir: alAbrir,
              alQuitar: alQuitar,
              alSubir: alSubir,
              contrato: contrato,
              lista: lista,
            ),
        ],
      ),
    );
  }
}

/// Un documento: renglón con fecha, quién lo pide y si detiene el pago; al abrirlo, sus partes.
class _RenglonDeDocumento extends StatelessWidget {
  const _RenglonDeDocumento({
    required this.documento,
    required this.cliente,
    required this.periodo,
    required this.alAbrir,
    required this.alQuitar,
    required this.alSubir,
    this.contrato,
    this.lista,
    super.key,
  });

  final DocumentoDelMes documento;
  final ClienteDelMes cliente;
  final String periodo;
  final ValueChanged<String> alAbrir;
  final _AlQuitar alQuitar;
  final _AlSubirAqui alSubir;

  /// CU-8A: en el «Contrato firmado», lo que Cumple leyó y falta confirmar.
  final _AvisoDelContrato? contrato;

  /// CU-8B: en la «Lista de trabajadores», la que armó Cumple para confirmarla.
  final _ListaDelServicio? lista;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final d = documento;
    final lugar = d.alcance == 'empresa' ? null : _lugar(d.alcance, d.estadoDeLaRepublica);
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.xs),
      decoration: BoxDecoration(
        border: Border.all(color: colors.borderSubtle),
        borderRadius: AppRadius.mdRadius,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: d.estado == EstadoDeDocumento.rechazado,
          tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
          expandedAlignment: Alignment.centerLeft,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          title: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xxs,
            children: [
              SizedBox(width: 320, child: NombreYDetalle(d.nombre, lugar)),
              _Dato('ENTREGA A MÁS TARDAR', d.fechaLimite == null ? '—' : diaDe(d.fechaLimite)),
              _Dato('QUIÉN LO PIDE', d.pideLaLey ? 'La ley' : 'Tu cliente'),
              _Dato('¿DETIENE EL PAGO?', d.detienePago ? 'Sí' : 'No'),
              _insignia(d.estado),
            ],
          ),
          children: [
            if (d.queSubir.isNotEmpty) _Bloque(titulo: 'Qué subir', texto: d.queSubir),
            if (d.deDondeSacarlo.isNotEmpty) _Bloque(titulo: 'De dónde sacarlo', texto: d.deDondeSacarlo),
            const SizedBox(height: AppSpacing.xs),
            for (final (i, p) in d.partes.indexed) ...[
              _ParteDelMes(
                numero: i + 1,
                parte: p,
                puedeSubir: cliente.puedeEntregar,
                alSubir: () => alSubir(
                  ligaId: cliente.ligaId,
                  regla: d.codigo,
                  parte: p.codigo,
                  tipos: p.tipos,
                  periodo: periodo,
                  varios: !p.deLaPlantilla,
                ),
                alQuitar: d.documentoId == null ? null : (a) => alQuitar(d.documentoId!, a.id, a.nombre),
              ),
              if ((p.deLaPlantilla, lista) case (true, final l?)) l(cliente.ligaId, cliente.puedeEntregar),
            ],
            if ((contrato, d.documentoId) case (final aviso?, final id?) when d.codigo == 'contrato_servicio')
              aviso(cliente.ligaId, () => alAbrir(id)),
            if (d.documentoId case final id?)
              Align(
                alignment: Alignment.centerRight,
                child: RisegButton(
                  label: d.estado == EstadoDeDocumento.rechazado ? 'Ver qué hacer' : 'Ver el documento',
                  variant: d.estado == EstadoDeDocumento.rechazado
                      ? RisegButtonVariant.primary
                      : RisegButtonVariant.secondary,
                  onPressed: () => alAbrir(id),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.nombre, this.valor);

  final String nombre;
  final String valor;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 150,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(nombre, style: AppTypography.caption.copyWith(color: context.colors.textMuted, letterSpacing: 0.6)),
        Text(valor, style: AppTypography.body),
      ],
    ),
  );
}

class _Bloque extends StatelessWidget {
  const _Bloque({required this.titulo, required this.texto});

  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: AppTypography.bodyStrong.copyWith(color: ColoresDeCumple.verde)),
        Text(texto, style: AppTypography.body),
      ],
    ),
  );
}

/// Una parte: su nombre, **en qué formato**, lo que ya subió (con «Quitar») y «Subir aquí».
class _ParteDelMes extends StatelessWidget {
  const _ParteDelMes({
    required this.numero,
    required this.parte,
    required this.puedeSubir,
    required this.alSubir,
    required this.alQuitar,
  });

  final int numero;
  final ParteDeDocumento parte;
  final bool puedeSubir;
  final VoidCallback alSubir;
  final ValueChanged<ArchivoDeParte>? alQuitar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: parte.aceptada ? ColoresDeCumple.verdeSuave : colors.surfaceSunken,
        borderRadius: AppRadius.mdRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: parte.aceptada ? ColoresDeCumple.verde : colors.neutralBg,
            child: parte.aceptada
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text('$numero', style: AppTypography.caption.copyWith(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      parte.obligatoria ? parte.nombre : '${parte.nombre} (si aplica)',
                      style: AppTypography.bodyStrong,
                    ),
                    if (parte.cuenta case final cuenta?)
                      RisegStatusBadge(
                        key: Key('cumple-cuenta-${parte.codigo}'),
                        label: cuenta,
                        tone: (parte.recibidos ?? 0) >= (parte.esperados ?? 0)
                            ? RisegStatusTone.success
                            : RisegStatusTone.warning,
                      ),
                  ],
                ),
                Text(
                  parte.deLaPlantilla
                      ? 'La arma Cumple con tu personal del servicio: sólo confírmala. Si prefieres, también puedes subirla.'
                      : 'Formato: ${parte.formatos}',
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
                for (final a in parte.archivos)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxs),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.xs,
                      children: [
                        Icon(Icons.description_outlined, size: 16, color: colors.textMuted),
                        Text(a.nombre, style: AppTypography.body),
                        insigniaDelArchivo(a.veredicto, a.verificacion),
                        if (!a.aceptado && a.motivo != null)
                          Text(
                            a.motivo!,
                            style: AppTypography.caption.copyWith(color: a.porRevisar ? colors.textMuted : colors.error),
                          ),
                        for (final aviso in a.avisos)
                          Text(
                            aviso,
                            style: AppTypography.caption.copyWith(color: colors.warning, fontWeight: FontWeight.w600),
                          ),
                        if (alQuitar case final q?)
                          TextButton(onPressed: () => q(a), child: const Text('Quitar')),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (puedeSubir && parte.deLaPlantilla)
            TextButton.icon(
              key: Key('cumple-subir-lista-${parte.codigo}'),
              onPressed: alSubir,
              style: TextButton.styleFrom(foregroundColor: ColoresDeCumple.verde),
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: const Text('Subir un archivo'),
            )
          else if (puedeSubir)
            RisegButton(
              label: parte.archivos.isEmpty ? 'Subir aquí' : 'Subir otro',
              size: RisegButtonSize.compact,
              variant: RisegButtonVariant.secondary,
              icon: Icons.upload_file_outlined,
              onPressed: alSubir,
            ),
        ],
      ),
    );
  }
}

/// Lo que subió y Cumple no supo dónde va.
class _SinColocar extends StatelessWidget {
  const _SinColocar({required this.archivos, required this.alElegir, required this.alVer, required this.alQuitar});

  final List<ArchivoSinColocar> archivos;
  final Future<void> Function(String archivoId, String nombre) alElegir;
  final Future<void> Function(String archivoId, String nombre) alVer;
  final Future<void> Function(String archivoId, String nombre) alQuitar;

  @override
  Widget build(BuildContext context) => RisegTarjeta(
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Archivos sin acomodar', style: AppTypography.heading3),
        Text(
          'No supimos qué documento es cada uno. Dinos tú y lo revisamos.',
          style: AppTypography.body.copyWith(color: context.colors.textMuted),
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final a in archivos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.help_outline),
            title: Text(a.nombre, style: AppTypography.body),
            subtitle: Text('Subido el ${diaDe(a.subido)}', style: AppTypography.caption),
            trailing: Wrap(
              spacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  key: Key('sin-colocar-ver-${a.id}'),
                  onPressed: () => alVer(a.id, a.nombre),
                  child: const Text('Ver'),
                ),
                TextButton(
                  key: Key('sin-colocar-quitar-${a.id}'),
                  onPressed: () => alQuitar(a.id, a.nombre),
                  child: const Text('Quitar'),
                ),
                RisegButton(
                  label: '¿Qué documento es?',
                  size: RisegButtonSize.compact,
                  onPressed: () => alElegir(a.id, a.nombre),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Opcion {
  const _Opcion({required this.cliente, required this.documento, required this.parte});

  final ClienteDelMes cliente;
  final DocumentoDelMes documento;
  final ParteDeDocumento parte;
}

class _DialogoQueDocumentoEs extends StatelessWidget {
  const _DialogoQueDocumentoEs({required this.nombre, required this.opciones});

  final String nombre;
  final List<_Opcion> opciones;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('¿Qué documento es «$nombre»?'),
    content: SizedBox(
      width: 560,
      height: 420,
      child: opciones.isEmpty
          ? const Text('Este mes ningún cliente te pide documentos.')
          : ListView(
              children: [
                for (final o in opciones)
                  ListTile(
                    title: Text('${o.documento.nombre} · ${o.parte.nombre}', style: AppTypography.bodyStrong),
                    subtitle: Text(
                      '${o.cliente.nombre} · ${_lugar(o.documento.alcance, o.documento.estadoDeLaRepublica)}'
                      ' · ${o.parte.formatos}',
                      style: AppTypography.caption,
                    ),
                    onTap: () => Navigator.of(context).pop(o),
                  ),
              ],
            ),
    ),
    actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar'))],
  );
}

/// Mientras sube: cuántos van («3 de 9») con su barra, para que no parezca atorado.
class _Revisando extends StatelessWidget {
  const _Revisando({required this.subidos, required this.total});

  final int subidos;
  final int total;

  @override
  Widget build(BuildContext context) {
    final enCurso = (subidos + 1).clamp(1, total < 1 ? 1 : total);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: RisegTarjeta(
        hijo: Column(
          key: const Key('cumple-subiendo'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(color: ColoresDeCumple.verde, strokeWidth: 3),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    total > 1
                        ? 'Subiendo y revisando $enCurso de $total…'
                        : 'Subiendo y revisando tu archivo…',
                    style: AppTypography.bodyStrong,
                  ),
                ),
              ],
            ),
            if (total > 1) ...[
              const SizedBox(height: AppSpacing.sm),
              ClipRRect(
                borderRadius: AppRadius.smRadius,
                child: LinearProgressIndicator(
                  value: subidos / total,
                  minHeight: 8,
                  color: ColoresDeCumple.verde,
                  backgroundColor: context.colors.neutralBg,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                subidos == 1 ? 'Ya va 1 revisado.' : 'Ya van $subidos revisados.',
                style: AppTypography.caption.copyWith(color: context.colors.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Imagen 4 · «Revisamos tus archivos»
// -----------------------------------------------------------------------------

/// Un renglón de la tabla: UN archivo (o un ZIP) con todos los lugares donde quedó. Un mismo
/// archivo que Cumple puso en dos documentos va en un solo renglón, no repetido.
class _Renglon {
  const _Renglon({
    required this.archivo,
    this.colocaciones = const [],
    this.padre,
    this.dentro = 0,
    this.dentroListos = 0,
  });

  final ArchivoSubido archivo;
  final List<Colocacion> colocaciones;
  final String? padre;

  /// La que se abre con «Ver» / «Ver qué hacer»: la primera que no pasó, o la primera.
  Colocacion? get colocacion => colocaciones.where((c) => !c.aceptado).firstOrNull ?? colocaciones.firstOrNull;

  /// Lo que no pasó está «para revisión» (ninguno rechazado): lo decide SEVENTRA, no hay que corregir.
  bool get soloPorRevisar =>
      !esZip && colocaciones.any((c) => c.porRevisar) && colocaciones.every((c) => c.aceptado || c.porRevisar);

  /// La reconoció pero ningún cliente la pide (0133).
  bool get noLaPide => colocaciones.isNotEmpty && colocaciones.every((c) => c.noLaPide);

  /// Alguna pasó y otra no.
  bool get enParte => !esZip && colocaciones.any((c) => c.aceptado) && colocaciones.any((c) => !c.aceptado);

  /// Un ZIP va en UN renglón (imagen 4: «nomina_noviembre.zip · 24 recibos XML»).
  final int dentro;
  final int dentroListos;

  bool get esZip => dentro > 0;
  bool get listo => esZip ? dentroListos == dentro : colocaciones.isNotEmpty && colocaciones.every((c) => c.aceptado);
  bool get hayQueElegir => !esZip && (archivo.revision?.hayQueElegir ?? false);
}

/// «1 recibido, 2 para revisión y 1 por corregir».
String _enLista(List<String> partes) => switch (partes.length) {
  0 => 'nada',
  1 => partes.single,
  _ => '${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}',
};

/// Un ZIP: cuántos traía y cuántos pasaron. Se enseña el primero que falló, para «Ver qué hacer».
_Renglon _renglonDeZip(ArchivoSubido zip) {
  final hijos = _renglones(zip.hijos);
  final malo = hijos.where((h) => !h.listo).firstOrNull;
  return _Renglon(
    archivo: zip,
    colocaciones: [if ((malo ?? hijos.firstOrNull)?.colocacion case final c?) c],
    dentro: hijos.length,
    dentroListos: hijos.where((h) => h.listo).length,
  );
}

List<_Renglon> _renglones(List<ArchivoSubido> archivos, [String? padre]) => [
  for (final a in archivos)
    if (a.hijos.isNotEmpty)
      _renglonDeZip(a)
    else if (a.revision?.colocaciones case final c? when c.isNotEmpty)
      _Renglon(archivo: a, colocaciones: c, padre: padre)
    else
      _Renglon(archivo: a, padre: padre),
];

class _Resultados extends StatelessWidget {
  const _Resultados({
    required this.resultados,
    required this.mes,
    required this.periodo,
    required this.alVolver,
    required this.alSubirMas,
    required this.alAbrir,
    required this.alElegir,
  });

  final List<ArchivoSubido> resultados;
  final MesDelProveedor? mes;
  final String periodo;
  final VoidCallback alVolver;
  final VoidCallback? alSubirMas;
  final ValueChanged<String> alAbrir;
  final Future<void> Function(String archivoId, String nombre) alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final renglones = _renglones(resultados);
    final listos = renglones.where((r) => r.listo).length;
    final revisar = renglones.where((r) => !r.listo && r.soloPorRevisar).length;
    final corregir = renglones.length - listos - revisar;
    final documentos = [for (final c in mes?.clientes ?? const <ClienteDelMes>[]) ...c.documentos];
    final listosDelMes = documentos.where((d) => d.estado == EstadoDeDocumento.listo).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('resultados-volver'),
            onPressed: alVolver,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Volver a este mes'),
          ),
        ),
        Text(
          'Revisamos tus archivos: ${_enLista([
            if (listos > 0) listos == 1 ? '1 recibido' : '$listos recibidos',
            if (revisar > 0) '$revisar para revisión',
            if (corregir > 0) corregir == 1 ? '1 por corregir' : '$corregir por corregir',
          ])}',
          style: AppTypography.heading1.copyWith(fontSize: 30),
        ),
        Text(
          '${MesDeCumple.enPalabras(periodo)} · No tuviste que decir qué era cada uno.',
          style: AppTypography.body.copyWith(color: colors.textMuted),
        ),
        Material(
          color: ColoresDeCumple.verdeSuave,
          borderRadius: AppRadius.lgRadius,
          child: InkWell(
            borderRadius: AppRadius.lgRadius,
            onTap: alSubirMas,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                borderRadius: AppRadius.lgRadius,
                border: Border.all(color: ColoresDeCumple.verde, width: 2),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.cloud_upload_outlined, color: ColoresDeCumple.verde, size: 32),
                  const SizedBox(width: AppSpacing.md),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Sube aquí todos tus archivos juntos', style: AppTypography.heading3),
                        Text(
                          'PDF original, XML, Excel o ZIP. Cumple reconoce cada uno y lo acomoda en su lugar.',
                          style: AppTypography.body.copyWith(color: colors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        RisegTarjeta(
          hijo: RisegTableBase<_Renglon>(
            key: const Key('cumple-resultados'),
            rows: renglones,
            emptyState: const RisegEmptyState(
              icon: Icons.inbox_outlined,
              title: 'No llegó ningún archivo',
              message: 'Vuelve a intentarlo.',
            ),
            columns: [
              RisegColumn(
                label: 'ARCHIVO QUE SUBISTE',
                cellBuilder: (r) => NombreYDetalle(
                  r.archivo.nombre,
                  r.esZip ? '${r.dentro} archivos dentro' : (r.padre == null ? null : 'Dentro de ${r.padre}'),
                ),
              ),
              RisegColumn(label: 'QUÉ ES', cellBuilder: (r) => _QueEs(r)),
              RisegColumn(
                label: 'DÓNDE QUEDÓ',
                width: 220,
                cellBuilder: (r) => Text(
                  r.colocaciones.isEmpty
                      ? 'Sin colocar'
                      : {
                          for (final c in r.colocaciones)
                            [
                              if (c.clienteNombre != null) c.clienteNombre!,
                              _lugar(c.alcance, c.estadoDeLaRepublica),
                            ].join(' · '),
                        }.join('\n'),
                  style: AppTypography.body,
                ),
              ),
              RisegColumn(
                label: 'RESULTADO',
                width: 190,
                cellBuilder: (r) => Align(
                  alignment: Alignment.centerLeft,
                  child: switch ((r.listo, r.colocacion, r.hayQueElegir)) {
                    // Recibido no es verificado: nunca verde por omisión.
                    (true, _, _) when r.noLaPide =>
                      const RisegStatusBadge(label: 'Recibido · no la piden', tone: RisegStatusTone.neutral),
                    (true, _, _) => const RisegStatusBadge(label: 'Recibido · falta verificar', tone: RisegStatusTone.info),
                    _ when r.soloPorRevisar => const RisegStatusBadge(label: 'Para revisión', tone: RisegStatusTone.warning),
                    _ when r.enParte => const RisegStatusBadge(label: 'Rechazado en parte', tone: RisegStatusTone.warning),
                    (_, _, true) => const RisegStatusBadge(label: 'Dinos qué es', tone: RisegStatusTone.warning),
                    (_, null, _) => const RisegStatusBadge(label: 'No se reconoce', tone: RisegStatusTone.warning),
                    _ => const RisegStatusBadge(label: 'Rechazado', tone: RisegStatusTone.error),
                  },
                ),
              ),
              RisegColumn(
                label: '',
                width: 170,
                cellBuilder: (r) => switch ((r.colocacion, r.archivo.id)) {
                  (final c?, _) when c.aceptado => TextButton(
                    onPressed: () => alAbrir(c.documentoId),
                    child: const Text('Ver'),
                  ),
                  (final c?, _) => RisegButton(
                    label: 'Ver qué hacer',
                    size: RisegButtonSize.compact,
                    onPressed: () => alAbrir(c.documentoId),
                  ),
                  (null, final id?) when r.archivo.guardado => RisegButton(
                    label: '¿Qué documento es?',
                    size: RisegButtonSize.compact,
                    onPressed: () => alElegir(id, r.archivo.nombre),
                  ),
                  _ => const SizedBox.shrink(),
                },
              ),
            ],
          ),
        ),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: ColoresDeCumple.verdeSuave,
                  borderRadius: AppRadius.lgRadius,
                  border: Border.all(color: ColoresDeCumple.verde, width: 2),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_outlined, color: ColoresDeCumple.verde, size: 30),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Los subiste una sola vez', style: AppTypography.bodyStrong.copyWith(fontSize: 16)),
                          const Text(
                            'También valen para tus otros clientes que usan Cumple. Cada uno ve sólo lo que le corresponde.',
                            style: AppTypography.body,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (documentos.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: RisegTarjeta(
                  hijo: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${MesDeCumple.enPalabras(periodo)}: $listosDelMes de ${documentos.length} listos',
                        style: AppTypography.bodyStrong.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ClipRRect(
                        borderRadius: AppRadius.smRadius,
                        child: LinearProgressIndicator(
                          value: listosDelMes / documentos.length,
                          minHeight: 8,
                          color: ColoresDeCumple.verde,
                          backgroundColor: colors.neutralBg,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        '¿Te equivocaste de archivo? Quítalo tú desde «Ver».',
                        style: AppTypography.caption.copyWith(color: colors.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _QueEs extends StatelessWidget {
  const _QueEs(this.r);

  final _Renglon r;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (!r.esZip && r.colocaciones.length > 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in r.colocaciones)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: c.reglaNombre, style: AppTypography.bodyStrong),
                    TextSpan(
                      text: c.aceptado
                          ? ' · ${[c.parteNombre, if (c.periodo != null) MesDeCumple.enPalabras(c.periodo)].join(' · ')}'
                          : ' · ${c.motivo ?? (c.porRevisar ? 'SEVENTRA lo revisa.' : 'No pasó la revisión')}',
                      style: AppTypography.caption.copyWith(
                        color: c.aceptado || c.porRevisar ? colors.textMuted : colors.error,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    final c = r.colocacion;
    final nombre = c == null ? (r.hayQueElegir ? 'Puede ser varios documentos' : 'No lo reconocimos') : c.reglaNombre;
    final detalle = switch (c) {
      final c? when r.esZip =>
        '${r.dentroListos} de ${r.dentro} aceptados'
            '${r.listo ? '' : ' · ${c.motivo ?? 'alguno no pasó la revisión'}'}',
      final c? when c.porRevisar => c.motivo ?? 'SEVENTRA lo revisa.',
      final c? when !c.aceptado => c.motivo ?? 'No pasó la revisión',
      final c? when c.noLaPide => 'La reconocimos, pero este cliente no la pide.',
      final c? => [c.parteNombre, if (c.periodo != null) MesDeCumple.enPalabras(c.periodo)].join(' · '),
      null => r.archivo.motivo ?? r.archivo.revision?.pista ?? 'Dinos tú qué documento es.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(nombre, style: AppTypography.bodyStrong),
        Text(
          detalle,
          style: AppTypography.caption.copyWith(
            color: c != null && !c.aceptado && !c.porRevisar ? colors.error : colors.textMuted,
          ),
        ),
        if (!r.esZip)
          for (final aviso in c?.avisos ?? const <String>[])
            Text(aviso, style: AppTypography.caption.copyWith(color: colors.warning, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Imagen 5 · el documento: qué pasó, qué subir, de dónde sacarlo
// -----------------------------------------------------------------------------

class _Detalle extends StatefulWidget {
  const _Detalle({
    required this.repositorio,
    required this.empresaId,
    required this.documentoId,
    required this.alVolver,
    required this.alQuitar,
    required this.alVer,
    required this.alSubir,
    required this.alCambiar,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String documentoId;
  final VoidCallback alVolver;
  final _AlQuitar alQuitar;
  final Future<void> Function(String archivoId, String nombre) alVer;
  final _AlSubirAqui alSubir;
  final Future<void> Function() alCambiar;

  @override
  State<_Detalle> createState() => _DetalleState();
}

class _DetalleState extends State<_Detalle> {
  DetalleDeDocumento? _doc;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(_Detalle antes) {
    super.didUpdateWidget(antes);
    if (antes.documentoId != widget.documentoId) _cargar();
  }

  Future<void> _cargar() async {
    final r = await widget.repositorio.documento(widget.empresaId, widget.documentoId);
    if (!mounted) return;
    setState(() => r.when(ok: (d) {
          _doc = d;
          _fallo = null;
        }, failure: (f) => _fallo = f));
  }

  Future<void> _mover(ArchivoDelDocumento a) async {
    final doc = _doc!;
    final base = MesDeCumple.deClave(doc.periodo) ?? DateTime.now();
    final meses = [for (var i = -6; i <= 1; i++) if (i != 0) MesDeCumple.clave(DateTime(base.year, base.month + i))];
    final elegido = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('¿De qué mes es «${a.nombre}»?'),
        children: [
          for (final m in meses.reversed)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(m),
              child: Text('Moverlo a ${MesDeCumple.enPalabras(m)}', style: AppTypography.body),
            ),
        ],
      ),
    );
    if (elegido == null || !mounted) return;
    final r = await widget.repositorio.mover(widget.empresaId, doc.id, a.id, elegido);
    if (!mounted) return;
    r.when(
      ok: (rev) => RisegFeedback.showSuccess(
        context,
        rev.colocaciones.any((c) => c.aceptado)
            ? 'Listo: quedó en ${MesDeCumple.enPalabras(elegido)} y pasó la revisión.'
            : rev.colocaciones.any((c) => c.porRevisar)
                ? 'Lo movimos a ${MesDeCumple.enPalabras(elegido)}. SEVENTRA lo revisa.'
                : 'Lo movimos a ${MesDeCumple.enPalabras(elegido)}, pero ahí tampoco pasó la revisión.',
      ),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
    );
    await widget.alCambiar();
    await _cargar();
  }

  Future<void> _pedirRevision(ArchivoDelDocumento a) async {
    var comentario = '';
    final ok = await RisegDialog.showForm<bool>(
      context: context,
      title: 'Que SEVENTRA revise «${a.nombre}»',
      confirmLabel: 'Pedir revisión',
      cancelLabel: 'Cancelar',
      contentBuilder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Si la revisión automática se equivocó, una persona lo revisa. Respondemos en un día hábil.'),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            decoration: const InputDecoration(labelText: '¿Por qué crees que está bien? (opcional)'),
            onChanged: (v) => comentario = v,
          ),
        ],
      ),
      onConfirm: () async => true,
    );
    if (ok != true || !mounted) return;
    final r = await widget.repositorio.pedirRevision(widget.empresaId, _doc!.id, a.id, comentario);
    if (!mounted) return;
    r.when(
      ok: (_) => RisegFeedback.showSuccess(context, 'Listo: SEVENTRA ya recibió aviso.'),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)),
    );
    await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final volver = Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const Key('detalle-volver'),
        onPressed: widget.alVolver,
        icon: const Icon(Icons.arrow_back),
        label: const Text('Volver a este mes'),
      ),
    );
    if (_fallo case final f?) {
      return Column(children: [
        volver,
        RisegTarjeta(
          hijo: RisegEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'No se pudo abrir el documento',
            message: MensajesHumanos.deEmpresa(f),
            primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
          ),
        ),
      ]);
    }
    final doc = _doc;
    if (doc == null) {
      return const Padding(padding: EdgeInsets.all(AppSpacing.huge), child: Center(child: CircularProgressIndicator()));
    }

    final rechazados = [for (final p in doc.partes) ...p.archivos.where((a) => a.rechazado)];
    final rechazado = doc.estado == EstadoDeDocumento.rechazado;
    final porSubir = doc.partes.where((p) => p.obligatoria && !p.aceptada).toList();
    final parteASubir = porSubir.firstOrNull ?? doc.partes.firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        volver,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rechazado ? 'Documento rechazado: qué pasó y qué subir' : doc.nombre,
                    style: AppTypography.heading1.copyWith(fontSize: 30),
                  ),
                  Text(
                    [
                      doc.nombre,
                      MesDeCumple.enPalabras(doc.periodo),
                      if (doc.clienteNombre != null) 'para ${doc.clienteNombre}',
                      _lugar(doc.alcance, doc.estadoDeLaRepublica),
                    ].join(' · '),
                    style: AppTypography.body.copyWith(color: colors.textMuted),
                  ),
                ],
              ),
            ),
            _insignia(doc.estado),
          ],
        ),
        if (rechazado && doc.clienteNombre != null)
          _Aviso(
            grave: true,
            icono: Icons.payments_outlined,
            titulo: '${doc.clienteNombre} podría no liberar el pago de ${MesDeCumple.enPalabras(doc.periodo)}',
            detalle: 'si no lo corriges a tiempo. Revisa abajo qué pasó y sube el correcto.',
          ),
        _Fila(
          children: [
            _TarjetaNumerada(
              numero: 1,
              titulo: 'Qué pasó',
              hijo: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (rechazados.isEmpty && doc.estado == EstadoDeDocumento.listo)
                    const Text('Pasó la revisión. No tienes que hacer nada más.', style: AppTypography.body),
                  if (rechazados.isEmpty && doc.estado == EstadoDeDocumento.enRevision)
                    const Text(
                      'Está completo. Falta confirmar con la fuente oficial que los archivos son auténticos; '
                      'te avisamos si algo no cuadra.',
                      style: AppTypography.body,
                    ),
                  if (rechazados.isEmpty && doc.estado != EstadoDeDocumento.listo && doc.estado != EstadoDeDocumento.enRevision)
                    Text(
                      porSubir.isEmpty
                          ? 'Falta que lo revisemos.'
                          : 'Falta: ${porSubir.map((p) => p.nombre).join(', ')}.',
                      style: AppTypography.body,
                    ),
                  for (final a in rechazados) ...[
                    Text(a.nombre, style: AppTypography.bodyStrong),
                    Text(a.motivo ?? 'No pasó la revisión.', style: AppTypography.body.copyWith(color: colors.error)),
                    for (final av in a.avisos)
                      Text(_aviso(av), style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    if (a.revisionPedida != null && a.resultadoDeRevision == null)
                      Text('SEVENTRA lo está revisando.', style: AppTypography.caption.copyWith(color: colors.info)),
                    if (a.notaDeRevision case final n?)
                      Text('SEVENTRA: $n', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    const SizedBox(height: AppSpacing.xs),
                  ],
                ],
              ),
            ),
            _TarjetaNumerada(
              numero: 2,
              titulo: 'Qué subir',
              hijo: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (doc.queSubir.isNotEmpty) Text(doc.queSubir, style: AppTypography.body),
                  const SizedBox(height: AppSpacing.xs),
                  for (final (i, p) in doc.partes.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '${i + 1}. ${p.nombre}', style: AppTypography.bodyStrong),
                            TextSpan(
                              text: '  ·  ${p.formatos}${p.obligatoria ? '' : ' (si aplica)'}',
                              style: AppTypography.caption.copyWith(color: colors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _TarjetaNumerada(
              numero: 3,
              titulo: 'De dónde sacarlo',
              hijo: Text(
                doc.deDondeSacarlo.isEmpty ? 'Del portal donde lo tramitas.' : doc.deDondeSacarlo,
                style: AppTypography.body,
              ),
            ),
          ],
        ),
        for (final a in rechazados)
          _Fila(
            children: [
              _CajaDeAccion(
                icono: Icons.drive_file_move_outline,
                titulo: a.motivoCodigo == 'otro_mes' ? '¿Tu archivo sí es de otro mes?' : '¿Lo subiste en el mes equivocado?',
                detalle: 'Muévelo a ese mes sin volver a subirlo.',
                boton: 'Moverlo a otro mes',
                alPulsar: () => _mover(a),
              ),
              _CajaDeAccion(
                icono: Icons.support_agent_outlined,
                titulo: a.revisionPedida == null ? '¿Crees que está bien?' : 'SEVENTRA ya recibió aviso',
                detalle: 'Si la revisión automática se equivocó, una persona lo acepta. Respondemos en un día hábil.',
                boton: 'Creo que está bien',
                alPulsar: a.revisionPedida == null ? () => _pedirRevision(a) : null,
              ),
            ],
          ),
        RisegTarjeta(
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Lo que has subido a este documento', style: AppTypography.heading3),
              const SizedBox(height: AppSpacing.xs),
              for (final p in doc.partes) ...[
                Text(
                  p.cuenta == null ? p.nombre : '${p.nombre} · ${p.cuenta}',
                  style: AppTypography.bodyStrong.copyWith(color: ColoresDeCumple.verde),
                ),
                if (p.archivos.isEmpty)
                  Text('Nada todavía.', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                for (final a in p.archivos)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      a.aceptado
                          ? Icons.check_circle_outline
                          : a.porRevisar
                              ? Icons.hourglass_top_outlined
                              : Icons.cancel_outlined,
                      color: a.aceptado
                          ? ColoresDeCumple.verde
                          : a.porRevisar
                              ? colors.warning
                              : colors.error,
                    ),
                    title: Wrap(
                      spacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        InkWell(
                          key: Key('detalle-nombre-${a.id}'),
                          onTap: () => widget.alVer(a.id, a.nombre),
                          child: Text(
                            a.nombre,
                            style: AppTypography.body.copyWith(
                              color: ColoresDeCumple.verde,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                        insigniaDelArchivo(a.veredicto, a.verificacion),
                        if (a.porRevisar && a.motivo != null)
                          Text(a.motivo!, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                        for (final aviso in a.avisos)
                          Text(aviso, style: AppTypography.caption.copyWith(color: colors.warning, fontWeight: FontWeight.w600)),
                      ],
                    ),
                    subtitle: Text(
                      [
                        if (a.subido != null) 'Subido el ${diaDe(a.subido)}',
                        if (a.decidio == 'seventra') 'revisado por SEVENTRA',
                      ].join(' · '),
                      style: AppTypography.caption,
                    ),
                    trailing: Wrap(
                      spacing: AppSpacing.xs,
                      children: [
                        TextButton(
                          key: Key('detalle-ver-${a.id}'),
                          onPressed: () => widget.alVer(a.id, a.nombre),
                          child: const Text('Ver'),
                        ),
                        TextButton(
                          onPressed: () => widget.alQuitar(doc.id, a.id, a.nombre),
                          child: const Text('Quitar'),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.xs),
              ],
            ],
          ),
        ),
        if (doc.historial.isNotEmpty)
          RisegTarjeta(
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Historial', style: AppTypography.heading3),
                const SizedBox(height: AppSpacing.xs),
                for (final h in doc.historial)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 120,
                          child: Text(diaDe(h.cuando), style: AppTypography.caption.copyWith(color: colors.textMuted)),
                        ),
                        Expanded(child: Text(h.enPalabras, style: AppTypography.body)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Lo que quitas o rechazamos se conserva en tu historial con la fecha y el motivo.',
                style: AppTypography.body.copyWith(color: colors.textMuted),
              ),
            ),
            if (parteASubir != null && doc.ligaId != null)
              RisegButton(
                key: const Key('detalle-subir'),
                label: rechazado ? 'Subir el correcto' : 'Subir ${parteASubir.nombre.toLowerCase()}',
                icon: Icons.cloud_upload_outlined,
                onPressed: () => widget.alSubir(
                  ligaId: doc.ligaId!,
                  regla: doc.reglaCodigo,
                  parte: parteASubir.codigo,
                  tipos: parteASubir.tipos,
                  periodo: doc.periodo,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TarjetaNumerada extends StatelessWidget {
  const _TarjetaNumerada({required this.numero, required this.titulo, required this.hijo});

  final int numero;
  final String titulo;
  final Widget hijo;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 220),
    child: RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: ColoresDeCumple.verde,
                child: Text('$numero', style: AppTypography.bodyStrong.copyWith(color: Colors.white)),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(titulo, style: AppTypography.heading3),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          hijo,
        ],
      ),
    ),
  );
}

class _CajaDeAccion extends StatelessWidget {
  const _CajaDeAccion({
    required this.icono,
    required this.titulo,
    required this.detalle,
    required this.boton,
    required this.alPulsar,
  });

  final IconData icono;
  final String titulo;
  final String detalle;
  final String boton;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 90),
    child: Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: ColoresDeCumple.verdeSuave,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: ColoresDeCumple.verde, width: 2),
      ),
      child: Row(
        children: [
          Icon(icono, color: ColoresDeCumple.verde, size: 28),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong.copyWith(fontSize: 16)),
                Text(detalle, style: AppTypography.body),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          RisegButton(label: boton, variant: RisegButtonVariant.secondary, onPressed: alPulsar),
        ],
      ),
    ),
  );
}


/// Tarjetas lado a lado y del mismo alto en pantalla ancha (imagen 5); una bajo otra en angosta.
class _Fila extends StatelessWidget {
  const _Fila({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth < 900
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: children,
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [for (final h in children) Expanded(child: h)],
            ),
          ),
  );
}

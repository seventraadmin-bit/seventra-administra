import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart';
import '../modelos/documentos.dart';
import '../modelos/paquete.dart';
import '../modelos/personal.dart';
import 'piezas_de_cumple.dart';

/// **PAQUETE PARA PORTALES** (Cumple CU-12, imágenes 1 a 3 aprobadas el 27 de diciembre de 2026),
/// del lado del proveedor: para un cliente en Cumple o para otro portal sin Cumple, y un mes,
/// descarga de un jalón sus documentos aceptados, ordenados y con nombres claros, con el índice en
/// PDF y el Excel del personal.
///
/// **Sólo entra lo aceptado.** Lo que está en revisión, rechazado o falta se dice antes de
/// descargar y el índice lo repite: el paquete nunca sale «completo» si le falta algo.
class PaquetePortalesScreen extends StatefulWidget {
  const PaquetePortalesScreen({
    required this.repositorio,
    required this.empresaId,
    this.guardia,
    this.abrir = abrirArchivo,
    this.alSubirLoQueFalta,
    this.hoy,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final GuardiaDeSalida? guardia;
  final void Function(ArchivoParaAbrir) abrir;

  /// «Subir lo que falta»: lleva a «Este mes».
  final VoidCallback? alSubirLoQueFalta;

  /// Para las pruebas.
  final DateTime? hoy;

  @override
  State<PaquetePortalesScreen> createState() => _PaquetePortalesScreenState();
}

/// «Otro portal (sin Cumple)» en el selector de destino.
const _otroPortal = '__otro_portal__';

class _PaquetePortalesScreenState extends State<PaquetePortalesScreen> {
  late DateTime _mes;
  List<LigaDeCumple> _clientes = const [];
  List<FormaGuardada> _formas = const [];
  List<PersonaDelPersonal>? _personal;
  final Set<String> _personasElegidas = {};

  /// El id de la liga o [_otroPortal]; nulo mientras carga.
  String? _destino;
  String? _formaId;
  FormaDelPaquete _formaSuelta = const FormaDelPaquete();
  final Set<String> _fuera = {};

  VistaDelPaquete? _vista;
  Failure? _fallo;
  bool _cargando = true;
  bool _armando = false;
  bool _bajando = false;

  @override
  void initState() {
    super.initState();
    _mes = MesDeCumple.anterior(widget.hoy);
    _inicio();
  }

  @override
  void didUpdateWidget(PaquetePortalesScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.empresaId != widget.empresaId) _inicio();
  }

  String get _clave => MesDeCumple.clave(_mes);

  bool get _esOtroPortal => _destino == _otroPortal;

  String? get _ligaId => _esOtroPortal ? null : _destino;

  LigaDeCumple? get _cliente => _clientes.where((c) => c.id == _destino).firstOrNull;

  List<FormaGuardada> get _formasDelDestino =>
      [for (final f in _formas) if (!f.estaArchivada && f.ligaId == _ligaId) f];

  FormaGuardada? get _forma => _formas.where((f) => f.id == _formaId).firstOrNull;

  FormaDelPaquete get _formaEnUso => _forma?.forma ?? _formaSuelta;

  String get _paraQuien => _esOtroPortal ? 'otro portal' : (_cliente?.clienteNombre ?? 'tu cliente');

  List<String> get _personas => [..._personasElegidas]..sort();

  /// La vista previa va con la forma tal cual: trae TODOS los documentos, y los que la forma no
  /// elige vienen con `included: false` (se muestran desmarcados).
  PedidoDelPaquete get _pedido => PedidoDelPaquete(
    periodo: _clave,
    ligaId: _ligaId,
    formaId: _formaId,
    forma: _formaId == null ? _formaSuelta : null,
    personas: _personas,
  );

  /// El ZIP: si el proveedor cambió qué entra, se manda la forma con esos documentos.
  PedidoDelPaquete get _pedidoDelZip {
    final vista = _vista;
    final cambio = vista != null && vista.documentos.any((d) => !d.armadoPorCumple && (d.elegido == _fuera.contains(d.clave)));
    if (!cambio) return _pedido;
    return PedidoDelPaquete(
      periodo: _clave,
      ligaId: _ligaId,
      forma: _formaEnUso,
      reglas: [for (final r in vista.reglas) if (!_fuera.contains(r)) r],
      personas: _personas,
    );
  }

  int? get _bytesQueEntran {
    final v = _vista;
    if (v == null) return null;
    final elegidos = v.documentos.where((d) => d.entra && !_fuera.contains(d.clave));
    final suma = elegidos.fold(0, (s, d) => s + d.bytes);
    return suma == 0 ? v.bytes : suma;
  }

  static const _tope = 200 * 1024 * 1024;

  bool get _muyGrande {
    final b = _bytesQueEntran;
    return b != null && b > _tope || (_vista?.muyGrande ?? false) && _fuera.isEmpty;
  }

  String get _rfc => _clientes.map((c) => c.proveedorRfc).whereType<String>().firstOrNull ?? 'RFC';

  /// El documento del ejemplo «Así se llaman los archivos»: uno que sí está en el mes elegido
  /// (de preferencia uno que entra), no uno fijo.
  String get _documentoDeEjemplo {
    final docs = [for (final d in _vista?.documentos ?? const <DocumentoDelPaquete>[]) if (!d.armadoPorCumple) d];
    return (docs.where((d) => d.entra).firstOrNull ?? docs.firstOrNull)?.nombre ?? 'Documento';
  }

  /// Sin clientes en Cumple no hay nada que juntar: el apartado es para proveedores.
  bool get _sinClientes => !_cargando && _fallo == null && _clientes.isEmpty;

  Future<void> _inicio() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final clientes = await widget.repositorio.clientes(widget.empresaId);
    final formas = await widget.repositorio.formasDelPaquete(widget.empresaId);
    if (!mounted) return;
    Failure? fallo;
    clientes.when(ok: (l) => _clientes = [for (final c in l) if (c.vigente) c], failure: (f) => fallo = f);
    // Sin formas guardadas se puede seguir: se usa la forma de siempre.
    formas.when(ok: (l) => _formas = l, failure: (_) => _formas = const []);
    setState(() {
      _fallo = fallo;
      _destino ??= _clientes.isEmpty ? _otroPortal : _clientes.first.id;
      _elegirFormaDelDestino();
      _cargando = false;
    });
    // Sin clientes no hay paquete que armar: sólo el aviso para proveedores.
    if (fallo == null && _clientes.isNotEmpty) await _armar();
  }

  void _elegirFormaDelDestino() {
    final propias = _formasDelDestino;
    if (!propias.any((f) => f.id == _formaId)) _formaId = propias.firstOrNull?.id;
  }

  Future<void> _armar() async {
    if (_destino == null) return;
    setState(() {
      _armando = true;
      _fallo = null;
    });
    if (_esOtroPortal && _personal == null) {
      final p = await widget.repositorio.todoElPersonal(widget.empresaId);
      if (!mounted) return;
      p.when(ok: (l) => _personal = l, failure: (_) => _personal = const []);
    }
    final r = await widget.repositorio.vistaDelPaquete(widget.empresaId, _pedido);
    if (!mounted) return;
    setState(() {
      _armando = false;
      r.when(ok: (v) {
        _vista = v;
        _fuera
          ..clear()
          ..addAll([for (final d in v.documentos) if (!d.elegido) d.clave]);
      }, failure: (f) {
        _vista = null;
        _fallo = f;
      });
    });
  }

  Future<void> _cambiarDestino(String? destino) async {
    if (destino == null || destino == _destino) return;
    setState(() {
      _destino = destino;
      _fuera.clear();
      _elegirFormaDelDestino();
    });
    await _armar();
  }

  Future<void> _moverMes(int cuantos) async {
    setState(() => _mes = DateTime(_mes.year, _mes.month + cuantos));
    await _armar();
  }

  Future<void> _cambiarForma(String? id) async {
    setState(() => _formaId = id);
    await _armar();
  }

  Future<void> _nombresYCarpetas() async {
    final forma = _forma;
    final resultado = await showDialog<_FormaElegida>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TemaDeCumple(
        child: FormaDelPaqueteDialogo(
          repositorio: widget.repositorio,
          empresaId: widget.empresaId,
          ligaId: _ligaId,
          paraQuien: _paraQuien,
          rfc: _rfc,
          periodo: _clave,
          documento: _documentoDeEjemplo,
          guardada: forma,
          inicial: _formaEnUso,
          guardia: widget.guardia,
        ),
      ),
    );
    if (resultado == null || !mounted) return;
    if (resultado.formaId case final id?) {
      await _releerFormas();
      // Si la lista todavía no la trae, se usa igual lo que se eligió, sin guardar.
      final esta = _formasDelDestino.any((f) => f.id == id);
      _formaId = esta ? id : null;
      if (!esta) _formaSuelta = resultado.forma;
    } else {
      _formaId = null;
      _formaSuelta = resultado.forma;
    }
    await _armar();
  }

  Future<void> _releerFormas() async {
    final r = await widget.repositorio.formasDelPaquete(widget.empresaId);
    if (!mounted) return;
    r.when(ok: (l) => setState(() => _formas = l), failure: (_) {});
  }

  Future<void> _formasGuardadas() async {
    await showDialog<void>(
      context: context,
      builder: (_) => TemaDeCumple(
        child: FormasGuardadasDialogo(repositorio: widget.repositorio, empresaId: widget.empresaId, formas: _formas),
      ),
    );
    if (!mounted) return;
    await _releerFormas();
    setState(_elegirFormaDelDestino);
    await _armar();
  }

  Future<void> _descargar() async {
    final vista = _vista;
    if (vista == null || _bajando) return;
    final faltan = [for (final d in vista.faltantes) if (!_fuera.contains(d.clave)) d];
    if (faltan.isNotEmpty) {
      final seguir = await showDialog<bool>(
        context: context,
        builder: (_) => TemaDeCumple(child: _LoQueFalta(faltan: faltan, alSubir: widget.alSubirLoQueFalta)),
      );
      if (seguir != true || !mounted) return;
    }
    setState(() => _bajando = true);
    final nombre = vista.nombreDelZip ?? 'Paquete ${_esOtroPortal ? 'otro portal' : _paraQuien} ${MesDeCumple.enPalabras(_clave)}.zip';
    final r = await widget.repositorio.descargarPaquete(widget.empresaId, _pedidoDelZip, nombre);
    if (!mounted) return;
    setState(() => _bajando = false);
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: Scaffold(
      backgroundColor: context.colors.surfaceSunken,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            _franja(),
            if (_cargando)
              const Center(child: Padding(padding: EdgeInsets.all(AppSpacing.xl), child: CircularProgressIndicator()))
            else if (_sinClientes)
              const _ParaProveedores(key: Key('paquete-para-proveedores'))
            else ...[
              _paraQuienYMes(),
              if (_esOtroPortal) _elegirPersonal(),
              _queEntra(),
              _nota(),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _franja() {
    final v = _vista;
    final faltan = v?.faltantes.where((d) => !_fuera.contains(d.clave)).length ?? 0;
    const blanco = BorderSide(color: Colors.white);

    return FranjaDeCumple(
      key: const Key('paquete-franja'),
      antetitulo: 'Paquete para portales › ${MesDeCumple.enPalabras(_clave)}',
      titulo: 'Tus documentos, listos para otros portales',
      detalle: 'Descarga de un jalón lo que Cumple ya aceptó, ordenado y con nombres claros, para '
          'subirlo al portal de proveedores de cada cliente, aunque ese cliente no use Cumple.',
      accion: _sinClientes ? null : Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          OutlinedButton.icon(
            key: const Key('paquete-mes-anterior'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, iconColor: Colors.white, side: blanco),
            onPressed: _armando ? null : () => _moverMes(-1),
            icon: const Icon(Icons.chevron_left),
            label: const Text('Mes anterior'),
          ),
          OutlinedButton.icon(
            key: const Key('paquete-mes-siguiente'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, iconColor: Colors.white, side: blanco),
            onPressed: _armando ? null : () => _moverMes(1),
            icon: const Icon(Icons.chevron_right),
            label: const Text('Mes siguiente'),
          ),
        ],
      ),
      abajo: v == null || _sinClientes
          ? null
          : Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                CifraEnLaFranja(
                  key: const Key('paquete-cifra-entran'),
                  nombre: 'Archivos que entran',
                  cifra: '${v.documentos.where((d) => d.entra && !_fuera.contains(d.clave)).fold(0, (n, d) => n + d.numeroDeArchivos)}',
                ),
                CifraEnLaFranja(
                  key: const Key('paquete-cifra-faltan'),
                  nombre: faltan == 0 ? 'Le falta' : 'Le faltan',
                  cifra: faltan == 0 ? 'Nada' : '$faltan',
                ),
                if (_bytesQueEntran case final b?) CifraEnLaFranja(nombre: 'Pesa más o menos', cifra: pesoEnTexto(b)),
              ],
            ),
    );
  }

  Widget _paraQuienYMes() {
    final formas = _formasDelDestino;
    final forma = _formaEnUso;

    return RisegTarjeta(
      key: const Key('paquete-para-quien'),
      titulo: '¿Para quién es el paquete?',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              SizedBox(
                width: 380,
                child: DropdownButtonFormField<String>(
                  key: const Key('paquete-destino'),
                  value: _destino,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Para quién'),
                  items: [
                    for (final c in _clientes)
                      DropdownMenuItem(value: c.id, child: Text('${c.clienteNombre} (cliente en Cumple)', overflow: TextOverflow.ellipsis)),
                    const DropdownMenuItem(value: _otroPortal, child: Text('Otro portal (sin Cumple)')),
                  ],
                  onChanged: _armando ? null : _cambiarDestino,
                ),
              ),
              SizedBox(
                width: 380,
                child: DropdownButtonFormField<String?>(
                  key: ValueKey('paquete-forma-$_destino-$_formaId'),
                  value: _formaId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Forma guardada'),
                  items: [
                    const DropdownMenuItem<String?>(child: Text('La de siempre (sin guardar)')),
                    for (final f in formas) DropdownMenuItem<String?>(value: f.id, child: Text(f.nombre, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: _armando ? null : _cambiarForma,
                ),
              ),
            ],
          ),
          Text(
            'Así se llaman los archivos: ${forma.ejemplo(rfc: _rfc, periodo: _clave, documento: _documentoDeEjemplo)}'
            '${forma.porCarpetas ? ' · una carpeta por tipo' : ' · todo en una carpeta'}'
            '${forma.conExcel ? ' · con el Excel del personal' : ''}',
            key: const Key('paquete-asi-se-llaman'),
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
          Text(
            _esOtroPortal
                ? 'Para un portal sin Cumple entran sólo los documentos de la empresa (opiniones, REPSE, '
                      'pagos) y el personal que elijas. No lleva facturas ni importes.'
                : 'Para un cliente en Cumple entran sus documentos, su personal, sus facturas y su contrato; '
                      'nunca los de otro cliente.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                key: const Key('paquete-nombres'),
                style: OutlinedButton.styleFrom(foregroundColor: ColoresDeCumple.verde, side: const BorderSide(color: ColoresDeCumple.verde)),
                onPressed: _armando ? null : _nombresYCarpetas,
                icon: const Icon(Icons.drive_file_rename_outline, size: 18),
                label: const Text('Nombres y carpetas…'),
              ),
              TextButton.icon(
                key: const Key('paquete-formas'),
                style: TextButton.styleFrom(foregroundColor: ColoresDeCumple.verde),
                onPressed: _armando ? null : _formasGuardadas,
                icon: const Icon(Icons.bookmarks_outlined, size: 18),
                label: const Text('Formas guardadas'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _elegirPersonal() {
    final personal = _personal;

    return RisegTarjeta(
      key: const Key('paquete-personal'),
      titulo: 'Personal que va en el Excel',
      nota: 'Elige a quién da de alta ese portal. Si no eliges a nadie, el Excel no se incluye.',
      hijo: personal == null
          ? const Padding(padding: EdgeInsets.all(AppSpacing.md), child: LinearProgressIndicator())
          : personal.isEmpty
          ? const Text('Todavía no tienes personal registrado en Cumple.')
          : Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final p in personal)
                  FilterChip(
                    key: Key('paquete-persona-${p.personaId}'),
                    selected: _personasElegidas.contains(p.personaId),
                    label: Text(p.puesto.isEmpty ? p.nombre : '${p.nombre} · ${p.puesto}'),
                    onSelected: _armando
                        ? null
                        : (si) {
                            setState(() => si ? _personasElegidas.add(p.personaId) : _personasElegidas.remove(p.personaId));
                            _armar();
                          },
                  ),
              ],
            ),
    );
  }

  Widget _queEntra() {
    if (_fallo case final f?) {
      return RisegTarjeta(
        hijo: RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo armar el paquete',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _armar),
        ),
      );
    }
    final docs = _vista?.documentos ?? const <DocumentoDelPaquete>[];

    return RisegTarjeta(
      titulo: 'Qué entra',
      alDerecha: FilledButton.icon(
        key: const Key('paquete-descargar'),
        style: FilledButton.styleFrom(backgroundColor: ColoresDeCumple.verde),
        onPressed: _armando || _bajando || _muyGrande || docs.every((d) => !d.entra || _fuera.contains(d.clave)) ? null : _descargar,
        icon: _bajando
            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.folder_zip_outlined),
        label: const Text('Descargar paquete'),
      ),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          if (_muyGrande)
            const _Aviso(
              key: Key('paquete-muy-grande'),
              texto: 'El paquete pasa de 200 MB. Desmarca algunos documentos y bájalo por partes.',
              grave: true,
            ),
          for (final a in _vista?.avisos ?? const <String>[]) _Aviso(texto: a),
          RisegTableBase<DocumentoDelPaquete>(
        key: const Key('paquete-lista'),
        loading: _armando,
        rows: docs,
        emptyState: RisegEmptyState(
          icon: Icons.folder_off_outlined,
          title: 'No hay documentos para ${MesDeCumple.enPalabras(_clave)}',
          message: 'Cuando Cumple acepte tus documentos de ese mes, aparecerán aquí.',
        ),
        columns: [
          RisegColumn(
            label: '',
            width: 56,
            cellBuilder: (d) => Checkbox(
              key: Key('paquete-incluir-${d.clave}'),
              value: !_fuera.contains(d.clave),
              onChanged: _armando || d.armadoPorCumple
                  ? null
                  : (si) {
                      setState(() => si == true ? _fuera.remove(d.clave) : _fuera.add(d.clave));
                    },
            ),
          ),
          RisegColumn(label: 'DOCUMENTO', cellBuilder: (d) => NombreYDetalle(d.nombre, d.carpeta)),
          RisegColumn(
            label: 'CÓMO VA',
            width: 200,
            cellBuilder: (d) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                _EstadoEnElPaquete(d.estado, key: Key('paquete-estado-${d.clave}')),
                if (!d.entra)
                  Text(d.porQueNoVa, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
              ],
            ),
          ),
          RisegColumn(
            label: 'ARCHIVOS',
            width: 300,
            cellBuilder: (d) => d.entra
                ? NombreYDetalle(
                    '${d.numeroDeArchivos}',
                    d.archivos.isEmpty
                        ? null
                        : (d.archivos.length == 1 ? d.archivos.first.ruta : '${d.archivos.first.ruta} y ${d.archivos.length - 1} más'),
                  )
                : const Text('—'),
          ),
        ],
      ),
        ],
      ),
    );
  }

  Widget _nota() => Container(
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF7F1),
      borderRadius: AppRadius.lgRadius,
      border: Border.all(color: ColoresDeCumple.verde, width: 2),
    ),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        const Icon(Icons.inventory_2_outlined, color: ColoresDeCumple.verde, size: 28),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Qué trae el ZIP', style: AppTypography.bodyStrong),
              Text(
                'Los archivos exactamente como Cumple los aceptó, sin tocarlos; un índice en PDF con tu logo '
                'que dice qué va, qué falta y la huella de cada archivo; y el Excel del personal con las '
                'columnas del formato de carga masiva. Las personas van por su nombre, nunca con su CURP, '
                'NSS ni salario en el nombre del archivo. Cada descarga queda registrada.',
                style: AppTypography.body.copyWith(color: context.colors.textMuted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Un aviso del servidor («2 personas sin alta del IMSS subida») o el del tope.
/// Sin clientes en Cumple: el apartado es para proveedores y todavía no hay qué juntar.
class _ParaProveedores extends StatelessWidget {
  const _ParaProveedores({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(color: context.colors.surface, borderRadius: AppRadius.mdRadius),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        const Icon(Icons.inventory_2_outlined, color: ColoresDeCumple.verde, size: 36),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              const Text('Este apartado es para proveedores', style: AppTypography.bodyStrong),
              Text(
                'Cuando un cliente te invite a Cumple podrás armar aquí tus paquetes: tus documentos del mes, '
                'ordenados y con nombres claros, listos para subir al portal que te pidan.',
                style: AppTypography.body.copyWith(color: context.colors.textMuted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.texto, this.grave = false, super.key});

  final String texto;
  final bool grave;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(
      color: grave ? const Color(0xFFFDE7E7) : const Color(0xFFFFF4D6),
      borderRadius: AppRadius.mdRadius,
    ),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        Icon(grave ? Icons.block : Icons.info_outline, size: 18, color: grave ? const Color(0xFFB42318) : const Color(0xFF8A5A00)),
        Expanded(child: Text(texto, style: AppTypography.caption.copyWith(color: grave ? const Color(0xFFB42318) : const Color(0xFF8A5A00)))),
      ],
    ),
  );
}

/// La pastilla de «Cómo va».
class _EstadoEnElPaquete extends StatelessWidget {
  const _EstadoEnElPaquete(this.estado, {super.key});

  final EstadoEnElPaquete estado;

  @override
  Widget build(BuildContext context) {
    final (fondo, tinta) = switch (estado) {
      EstadoEnElPaquete.aceptado || EstadoEnElPaquete.seArma => (const Color(0xFFE3F5EA), ColoresDeCumple.verde),
      EstadoEnElPaquete.enRevision => (const Color(0xFFFFF4D6), const Color(0xFF8A5A00)),
      EstadoEnElPaquete.falta || EstadoEnElPaquete.rechazado || EstadoEnElPaquete.incompleto =>
        (const Color(0xFFFDE7E7), const Color(0xFFB42318)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Text(estado.nombre, style: AppTypography.caption.copyWith(color: tinta, fontWeight: FontWeight.w700)),
    );
  }
}

/// Imagen 3: antes de descargar, lo que falta.
class _LoQueFalta extends StatelessWidget {
  const _LoQueFalta({required this.faltan, this.alSubir});

  final List<DocumentoDelPaquete> faltan;
  final VoidCallback? alSubir;

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('paquete-lo-que-falta'),
    title: Text('Al paquete le ${faltan.length == 1 ? 'falta 1 cosa' : 'faltan ${faltan.length} cosas'}'),
    content: SizedBox(
      width: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          for (final d in faltan)
            Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(child: Text(d.nombre, style: AppTypography.bodyStrong)),
                _EstadoEnElPaquete(d.estado),
                Expanded(child: Text(d.porQueNoVa, style: AppTypography.caption.copyWith(color: context.colors.textMuted))),
              ],
            ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'El índice del paquete dirá lo mismo, para que quien lo reciba sepa qué falta y no lo dé por completo.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
      ),
    ),
    actions: [
      if (alSubir case final ir?)
        TextButton(
          key: const Key('paquete-subir-lo-que-falta'),
          onPressed: () {
            Navigator.of(context).pop(false);
            ir();
          },
          child: const Text('Subir lo que falta'),
        )
      else
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Volver')),
      FilledButton(
        key: const Key('paquete-descargar-de-todos-modos'),
        style: FilledButton.styleFrom(backgroundColor: ColoresDeCumple.verde),
        onPressed: () => Navigator.of(context).pop(true),
        child: const Text('Descargar de todos modos'),
      ),
    ],
  );
}

/// Lo que regresa «Nombres y carpetas…»: una forma guardada (su id) o una suelta.
class _FormaElegida {
  const _FormaElegida({required this.forma, this.formaId});

  final FormaDelPaquete forma;
  final String? formaId;
}

/// Imagen 2: cómo se llama cada archivo, carpetas o todo junto, y guardarla por portal.
class FormaDelPaqueteDialogo extends StatefulWidget {
  const FormaDelPaqueteDialogo({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    required this.paraQuien,
    required this.rfc,
    required this.periodo,
    required this.inicial,
    this.documento = 'Documento',
    this.guardada,
    this.guardia,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String? ligaId;
  final String paraQuien;
  final String rfc;
  final String periodo;
  final FormaDelPaquete inicial;

  /// Un documento que sí está en el mes elegido, para el «Así se verá».
  final String documento;
  final FormaGuardada? guardada;
  final GuardiaDeSalida? guardia;

  @override
  State<FormaDelPaqueteDialogo> createState() => _FormaDelPaqueteDialogoState();
}

class _FormaDelPaqueteDialogoState extends State<FormaDelPaqueteDialogo> with DeclaraSuTrabajoSinGuardar {
  final _sinGuardia = GuardiaDeSalida();

  @override
  GuardiaDeSalida get guardia => widget.guardia ?? _sinGuardia;

  @override
  bool get hayCambiosSinGuardar => !_listo && (_cambiada || _nombre.text.trim() != (widget.guardada?.nombre ?? ''));

  @override
  String get queSePierde => 'los nombres y carpetas del paquete';

  late FormaDelPaquete _forma;
  late final TextEditingController _nombre;
  bool _cambiada = false;
  bool _listo = false;
  bool _ocupada = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _forma = widget.inicial;
    _nombre = TextEditingController(text: widget.guardada?.nombre ?? '');
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _cambiar(FormaDelPaquete f) => setState(() {
    _forma = f;
    _cambiada = true;
  });

  void _quitarPieza(PiezaDelNombre p) {
    if (_forma.piezas.length <= 1) return;
    _cambiar(_forma.copiar(piezas: [..._forma.piezas]..remove(p)));
  }

  /// Sin nombre se usa sólo esta vez; con nombre se guarda para ese portal.
  Future<void> _aceptar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) {
      _listo = true;
      Navigator.of(context).pop(_FormaElegida(forma: _forma));
      return;
    }
    if (nombre.length > 80) {
      setState(() => _error = 'El nombre puede tener hasta 80 letras.');
      return;
    }
    setState(() {
      _ocupada = true;
      _error = null;
    });
    final porGuardar = FormaPorGuardar(nombre: nombre, ligaId: widget.ligaId, forma: _forma);
    final guardada = widget.guardada;
    final String? id;
    if (guardada == null) {
      final r = await widget.repositorio.guardarForma(widget.empresaId, porGuardar);
      id = r.when(ok: (i) => i, failure: (f) {
        _error = MensajesHumanos.deEmpresa(f);
        return null;
      });
    } else {
      final r = await widget.repositorio.cambiarForma(widget.empresaId, guardada.id, porGuardar);
      id = r.when(ok: (_) => guardada.id, failure: (f) {
        _error = MensajesHumanos.deEmpresa(f);
        return null;
      });
    }
    if (!mounted) return;
    if (id == null) {
      setState(() => _ocupada = false);
      return;
    }
    _listo = true;
    Navigator.of(context).pop(_FormaElegida(forma: _forma, formaId: id));
  }

  @override
  Widget build(BuildContext context) {
    final faltan = [for (final p in PiezaDelNombre.values) if (!_forma.piezas.contains(p)) p];

    return AlertDialog(
      key: const Key('paquete-forma-dialogo'),
      title: Text('Nombres y carpetas · ${widget.paraQuien}'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              const Text('Cómo se llama cada archivo', style: AppTypography.bodyStrong),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(border: Border.all(color: const Color(0xFFD5D9DF)), borderRadius: AppRadius.mdRadius),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final (i, p) in _forma.piezas.indexed) ...[
                      if (i > 0) Text(_forma.separador == SeparadorDelNombre.espacio ? '·' : _forma.separador.codigo),
                      InputChip(
                        key: Key('paquete-pieza-${p.codigo}'),
                        label: Text(p.nombre),
                        showCheckmark: false,
                        backgroundColor: const Color(0xFFE3F5EA),
                        side: BorderSide.none,
                        labelStyle: AppTypography.bodyStrong.copyWith(color: ColoresDeCumple.verde),
                        deleteIconColor: ColoresDeCumple.verde,
                        // El servidor exige que el nombre lleve el documento.
                        onDeleted: p == PiezaDelNombre.documento || _forma.piezas.length <= 1 ? null : () => _quitarPieza(p),
                      ),
                    ],
                  ],
                ),
              ),
              if (faltan.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Agregar:', style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
                    for (final p in faltan)
                      ActionChip(
                        key: Key('paquete-agregar-${p.codigo}'),
                        avatar: const Icon(Icons.add, size: 16),
                        label: Text(p.nombre),
                        onPressed: () => _cambiar(_forma.copiar(piezas: [..._forma.piezas, p])),
                      ),
                  ],
                ),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                color: const Color(0xFFEFF7F1),
                child: Text(
                  'Así se verá: ${_forma.ejemplo(rfc: widget.rfc, periodo: widget.periodo, documento: widget.documento)}',
                  key: const Key('paquete-asi-se-vera'),
                  style: AppTypography.bodyStrong.copyWith(color: ColoresDeCumple.verde),
                ),
              ),
              Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.md,
                children: [
                  SizedBox(
                    width: 280,
                    child: DropdownButtonFormField<SeparadorDelNombre>(
                      key: const Key('paquete-separador'),
                      isExpanded: true,
                      value: _forma.separador,
                      decoration: const InputDecoration(labelText: 'Separador'),
                      items: [for (final s in SeparadorDelNombre.values) DropdownMenuItem(value: s, child: Text(s.nombre))],
                      onChanged: (s) => s == null ? null : _cambiar(_forma.copiar(separador: s)),
                    ),
                  ),
                  SizedBox(
                    width: 280,
                    child: DropdownButtonFormField<FormatoDelPeriodo>(
                      key: const Key('paquete-periodo'),
                      isExpanded: true,
                      value: _forma.periodo,
                      decoration: const InputDecoration(labelText: 'Periodo'),
                      items: [
                        for (final f in FormatoDelPeriodo.values) DropdownMenuItem(value: f, child: Text(f.escribir(widget.periodo))),
                      ],
                      onChanged: (f) => f == null ? null : _cambiar(_forma.copiar(periodo: f)),
                    ),
                  ),
                ],
              ),
              const Text('Carpetas', style: AppTypography.bodyStrong),
              SegmentedButton<bool>(
                key: const Key('paquete-carpetas'),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: ColoresDeCumple.verde,
                  selectedForegroundColor: Colors.white,
                  foregroundColor: ColoresDeCumple.verde,
                ),
                segments: const [
                  ButtonSegment(value: true, label: Text('Una carpeta por tipo (Empresa, Pagos, Nómina…)')),
                  ButtonSegment(value: false, label: Text('Todo en una sola carpeta')),
                ],
                selected: {_forma.porCarpetas},
                onSelectionChanged: (v) => _cambiar(_forma.copiar(porCarpetas: v.first)),
              ),
              CheckboxListTile(
                key: const Key('paquete-sin-acentos'),
                value: _forma.sinAcentos,
                onChanged: (v) => _cambiar(_forma.copiar(sinAcentos: v ?? true)),
                title: const Text('Sin acentos ni espacios (para portales viejos)'),
              ),
              CheckboxListTile(
                key: const Key('paquete-con-indice'),
                value: _forma.conIndice,
                onChanged: (v) => _cambiar(_forma.copiar(conIndice: v ?? true)),
                title: const Text('Incluir el índice en PDF'),
              ),
              CheckboxListTile(
                key: const Key('paquete-con-excel'),
                value: _forma.conExcel,
                onChanged: (v) => _cambiar(_forma.copiar(conExcel: v ?? true, conSalario: v == true && _forma.conSalario)),
                title: const Text('Incluir el Excel del personal'),
                subtitle: const Text('Nombre, RFC, CURP, NSS, puesto, tipo de contrato y de nómina.'),
              ),
              if (_forma.conExcel)
                CheckboxListTile(
                  key: const Key('paquete-con-salario'),
                  value: _forma.conSalario,
                  onChanged: (v) => _cambiar(_forma.copiar(conSalario: v ?? false)),
                  title: const Text('Incluir también el salario diario'),
                  subtitle: const Text('Es un dato delicado y casi ningún portal lo pide. Va apagado.'),
                ),
              TextField(
                key: const Key('paquete-forma-nombre'),
                controller: _nombre,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Guardar como (opcional)',
                  hintText: 'Por ejemplo: Portal de Grupo Industrial',
                  helperText: 'Con nombre, queda guardada para este portal y cualquier usuario de tu empresa la puede usar.',
                ),
              ),
              if (_error case final e?) Text(e, key: const Key('paquete-forma-error'), style: const TextStyle(color: Color(0xFFB42318))),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _ocupada
              ? null
              : () {
                  _listo = true;
                  Navigator.of(context).pop();
                },
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('paquete-forma-aceptar'),
          style: FilledButton.styleFrom(backgroundColor: ColoresDeCumple.verde),
          onPressed: _ocupada ? null : _aceptar,
          child: Text(_nombre.text.trim().isEmpty ? 'Usar sólo esta vez' : 'Guardar'),
        ),
      ],
    );
  }
}

/// Las formas guardadas: Activas y Archivadas, cada una en su pestaña.
class FormasGuardadasDialogo extends StatefulWidget {
  const FormasGuardadasDialogo({required this.repositorio, required this.empresaId, required this.formas, super.key});

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final List<FormaGuardada> formas;

  @override
  State<FormasGuardadasDialogo> createState() => _FormasGuardadasDialogoState();
}

class _FormasGuardadasDialogoState extends State<FormasGuardadasDialogo> {
  late List<FormaGuardada> _formas = widget.formas;
  bool _archivadas = false;
  String? _ocupada;

  Future<void> _archivar(FormaGuardada f) async {
    final seguro = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        key: const Key('paquete-archivar-confirmar'),
        title: Text('¿Archivar «${f.nombre}»?'),
        content: const Text(
          'Pasa a «Archivadas» y deja de aparecer al armar el paquete. No se borra: '
          'puedes regresarla a «Activas» cuando quieras.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancelar')),
          FilledButton(
            key: const Key('paquete-archivar-si'),
            style: FilledButton.styleFrom(backgroundColor: ColoresDeCumple.verde),
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
    if (seguro != true || !mounted) return;
    setState(() => _ocupada = f.id);
    final r = await widget.repositorio.archivarForma(widget.empresaId, f.id);
    if (!mounted) return;
    r.when(
      ok: (_) => setState(() {
        _formas = [
          for (final x in _formas)
            if (x.id == f.id)
              FormaGuardada(id: x.id, nombre: x.nombre, forma: x.forma, ligaId: x.ligaId, clienteNombre: x.clienteNombre, archivada: DateTime.now())
            else
              x,
        ];
      }),
      failure: (e) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(e)),
    );
    setState(() => _ocupada = null);
  }

  Future<void> _regresar(FormaGuardada f) async {
    setState(() => _ocupada = f.id);
    final r = await widget.repositorio.regresarForma(widget.empresaId, f.id);
    if (!mounted) return;
    r.when(
      ok: (_) => setState(() {
        _formas = [
          for (final x in _formas)
            if (x.id == f.id)
              FormaGuardada(id: x.id, nombre: x.nombre, forma: x.forma, ligaId: x.ligaId, clienteNombre: x.clienteNombre)
            else
              x,
        ];
      }),
      failure: (e) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(e)),
    );
    setState(() => _ocupada = null);
  }

  @override
  Widget build(BuildContext context) {
    final lista = [for (final f in _formas) if (f.estaArchivada == _archivadas) f];

    return AlertDialog(
      key: const Key('paquete-formas-dialogo'),
      title: const Text('Formas guardadas'),
      content: SizedBox(
        width: 620,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            SegmentedButton<bool>(
              key: const Key('paquete-formas-pestanas'),
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: ColoresDeCumple.verde,
                selectedForegroundColor: Colors.white,
                foregroundColor: ColoresDeCumple.verde,
              ),
              segments: [
                ButtonSegment(value: false, label: Text('Activas (${_formas.where((f) => !f.estaArchivada).length})')),
                ButtonSegment(value: true, label: Text('Archivadas (${_formas.where((f) => f.estaArchivada).length})')),
              ],
              selected: {_archivadas},
              onSelectionChanged: (s) => setState(() => _archivadas = s.first),
            ),
            if (lista.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  _archivadas ? 'No hay formas archivadas.' : 'Todavía no guardas ninguna. Se guardan desde «Nombres y carpetas…».',
                  style: AppTypography.body.copyWith(color: context.colors.textMuted),
                ),
              )
            else
              for (final f in lista)
                ListTile(
                  key: Key('paquete-forma-${f.id}'),
                  title: Text(f.nombre),
                  subtitle: Text('${f.paraQuien} · ${f.forma.ejemplo(rfc: 'RFC', periodo: '2026-12')}'),
                  trailing: f.estaArchivada
                      ? TextButton(
                          key: Key('paquete-regresar-${f.id}'),
                          onPressed: _ocupada != null ? null : () => _regresar(f),
                          child: const Text('Volver a activas'),
                        )
                      : TextButton(
                          key: Key('paquete-archivar-${f.id}'),
                          onPressed: _ocupada != null ? null : () => _archivar(f),
                          child: const Text('Archivar'),
                        ),
                ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar'))],
    );
  }
}

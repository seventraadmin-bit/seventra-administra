import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart';
import '../modelos/documentos.dart' show MesDeCumple;
import '../modelos/personal.dart';
import 'piezas_de_cumple.dart';

/// **PERSONAL DEL SERVICIO** (Cumple 5B, 0117), del lado del proveedor: la gente asignada a cada
/// cliente. Se agrega a mano, con Excel o se trae de otro servicio; «Editar · Eliminar» por
/// persona. «Eliminar» quita a la persona del servicio desde un día (no dice si dejó la empresa).
class PersonalScreen extends StatefulWidget {
  const PersonalScreen({
    required this.repositorio,
    required this.empresaId,
    required this.guardia,
    this.elegirUno = elegirArchivo,
    this.abrir = abrirArchivo,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;

  /// Lo escrito en «Agregar» o «Editar» no se pierde sin preguntar.
  final GuardiaDeSalida guardia;
  final SelectorDeArchivo elegirUno;
  final void Function(ArchivoParaAbrir) abrir;

  @override
  State<PersonalScreen> createState() => _PersonalScreenState();
}

class _PersonalScreenState extends State<PersonalScreen> {
  static final _compacto = TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    minimumSize: const Size(0, 36),
  );

  List<LigaDeCumple> _clientes = const [];
  String? _ligaId;
  late String _periodo = MesDeCumple.clave(MesDeCumple.anterior());
  bool _yaNoEstan = false;
  List<PersonaDelServicio> _estan = const [];
  List<PersonaDelServicio> _seFueron = const [];
  Failure? _fallo;
  bool _cargando = true;

  /// Personas cuya alta del IMSS se está subiendo ahora («Subiendo alta…»).
  final Set<String> _subiendoAlta = {};

  /// El alta que no se pudo subir, con el porqué (se queda a la vista en su renglón).
  final Map<String, String> _altaRechazada = {};

  LigaDeCumple? get _liga => _clientes.where((l) => l.id == _ligaId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _cargarClientes();
  }

  Future<void> _cargarClientes() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.clientes(widget.empresaId);
    if (!mounted) return;
    r.when(
      ok: (l) {
        _clientes = l.where((c) => c.vigente).toList();
        _ligaId ??= _clientes.firstOrNull?.id;
      },
      failure: (f) => _fallo = f,
    );
    if (_fallo == null && _ligaId != null) {
      await _cargar();
    } else {
      setState(() => _cargando = false);
    }
  }

  Future<void> _cargar() async {
    final liga = _ligaId;
    if (liga == null) return;
    setState(() => _cargando = true);
    final estan = await widget.repositorio.personal(widget.empresaId, liga, periodo: _periodo);
    final seFueron = await widget.repositorio.personal(widget.empresaId, liga, periodo: _periodo, yaNoEstan: true);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _fallo = null;
      estan.when(ok: (l) => _estan = l, failure: (f) => _fallo = f);
      seFueron.when(ok: (l) => _seFueron = l, failure: (f) => _fallo ??= f);
    });
  }

  void _error(Failure f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f));

  // ---------------------------------------------------------------------------
  // Agregar y editar
  // ---------------------------------------------------------------------------

  Future<void> _agregar() async {
    final liga = _liga;
    if (liga == null) return;
    final formulario = GlobalKey<_FormularioDePersonaState>();
    ArchivoElegido? alta;
    final guardada = await RisegDialog.showForm<PersonaDelServicio>(
      context: context,
      title: 'Agregar persona a «${liga.servicio}»',
      confirmLabel: 'Guardar',
      cancelLabel: 'Cancelar',
      contentBuilder: (_) => _FormularioDePersona(
        key: formulario,
        guardia: widget.guardia,
        inicial: DatosDePersona(desde: DateTime.now()),
        conFecha: true,
        alElegirAlta: () async {
          alta = await widget.elegirUno(const ['pdf']);
          return alta?.nombre;
        },
      ),
      onConfirm: () async {
        final estado = formulario.currentState!;
        final datos = estado.datos();
        if (datos == null) return null;
        final r = await widget.repositorio.agregarPersona(widget.empresaId, liga.id, datos);
        return r.when(ok: (p) => p, failure: (f) {
          estado.mostrarError(MensajesHumanos.deEmpresa(f));
          return null;
        });
      },
    );
    if (guardada == null || !mounted) return;
    // Aparece de inmediato en la lista; el alta sube después, con su «Subiendo alta…».
    setState(() {
      _estan = [..._estan.where((p) => p.asignacionId != guardada.asignacionId), guardada];
    });
    RisegFeedback.showSuccess(context, 'Listo: ${guardada.nombre} quedó en el servicio.');
    if (alta case final a?) await _mandarAlta(guardada, a, avisarSiSale: false);
    if (!mounted) return;
    await _cargar();
  }

  /// Sube el alta de [p]. Si no se puede, dice por qué y lo deja escrito en su renglón.
  Future<bool> _mandarAlta(PersonaDelServicio p, ArchivoElegido a, {bool avisarSiSale = true}) async {
    setState(() {
      _subiendoAlta.add(p.personaId);
      _altaRechazada.remove(p.personaId);
    });
    final r = await widget.repositorio.subirAlta(widget.empresaId, p.personaId, a.nombre, a.bytes);
    if (!mounted) return false;
    final motivo = r.when<String?>(ok: (_) => null, failure: motivoDelAlta);
    setState(() {
      _subiendoAlta.remove(p.personaId);
      if (motivo != null) _altaRechazada[p.personaId] = motivo;
    });
    if (motivo == null) {
      if (avisarSiSale) RisegFeedback.showSuccess(context, 'Listo: se subió el alta de ${p.nombre}.');
      return true;
    }
    await RisegDialog.showInformational(
      context: context,
      title: 'No se subió el alta de ${p.nombre}',
      message: '$motivo\n\nSube el PDF del alta que descargas del IDSE o del Escritorio Virtual del IMSS, '
          'con «Subir» en su renglón.',
      dismissLabel: 'Entendido',
    );
    return false;
  }

  Future<void> _editar(PersonaDelServicio p) async {
    final r = await widget.repositorio.datosDePersona(widget.empresaId, p.personaId);
    if (!mounted) return;
    final inicial = r.when<DatosDePersona?>(ok: (d) => d, failure: (f) {
      _error(f);
      return null;
    });
    if (inicial == null) return;
    final formulario = GlobalKey<_FormularioDePersonaState>();
    final ok = await RisegDialog.showForm<bool>(
      context: context,
      title: 'Editar a ${p.nombre}',
      confirmLabel: 'Guardar',
      cancelLabel: 'Cancelar',
      contentBuilder: (_) => _FormularioDePersona(key: formulario, guardia: widget.guardia, inicial: inicial, conFecha: false),
      onConfirm: () async {
        final estado = formulario.currentState!;
        final datos = estado.datos();
        if (datos == null) return null;
        final g = await widget.repositorio.editarPersona(widget.empresaId, p.personaId, datos);
        return g.when(ok: (_) => true, failure: (f) {
          estado.mostrarError(MensajesHumanos.deEmpresa(f));
          return null;
        });
      },
    );
    if (ok != true || !mounted) return;
    RisegFeedback.showSuccess(context, 'Listo: se guardaron los cambios.');
    await _cargar();
  }

  Future<void> _subirAlta(PersonaDelServicio p) async {
    final a = await widget.elegirUno(const ['pdf']);
    if (a == null || !mounted) return;
    await _mandarAlta(p, a);
    if (!mounted) return;
    await _cargar();
  }

  // ---------------------------------------------------------------------------
  // Eliminar (quitar del servicio) y traer
  // ---------------------------------------------------------------------------

  Future<void> _eliminar(PersonaDelServicio p) async {
    var desde = DateTime.now();
    final ok = await RisegDialog.showForm<bool>(
      context: context,
      title: 'Quitar a ${p.nombre} del servicio',
      confirmLabel: 'Eliminar del servicio',
      cancelLabel: 'Cancelar',
      destructive: true,
      contentBuilder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            const Text(
              'No dice si dejó la empresa: sólo que ya no está en este servicio. Sigue contando en los '
              'meses en que sí estuvo y pasa a «Ya no están». Si se agregó por error y todavía no cuenta '
              'en ningún mes, se quita del todo.',
            ),
            OutlinedButton.icon(
              key: const Key('personal-eliminar-fecha'),
              icon: const Icon(Icons.event_outlined),
              label: Text('Ya no está desde el ${diaDe(desde)}'),
              onPressed: () async {
                final elegido = await showDatePicker(
                  context: ctx,
                  initialDate: desde,
                  firstDate: p.desde ?? DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 60)),
                );
                if (elegido != null) setLocal(() => desde = elegido);
              },
            ),
          ],
        ),
      ),
      onConfirm: () async => true,
    );
    if (ok != true || !mounted) return;
    final r = await widget.repositorio.quitarDelServicio(widget.empresaId, _ligaId!, p.asignacionId, desde);
    if (!mounted) return;
    r.when(
      ok: (borrada) => RisegFeedback.showSuccess(
        context,
        borrada
            ? 'Listo: ${p.nombre} se quitó del todo (no contaba en ningún mes).'
            : 'Listo: ${p.nombre} pasó a «Ya no están».',
      ),
      failure: _error,
    );
    await _cargar();
  }

  Future<void> _traer() async {
    final liga = _liga;
    if (liga == null) return;
    final r = await widget.repositorio.todoMiPersonal(widget.empresaId, liga.id);
    if (!mounted) return;
    final todos = r.when<List<PersonaDelPersonal>?>(ok: (l) => l, failure: (f) {
      _error(f);
      return null;
    });
    if (todos == null) return;
    final disponibles = todos.where((p) => !p.enEsteServicio).toList();
    final elegidas = <String>{};
    var desde = DateTime.now();
    final ok = await RisegDialog.showForm<bool>(
      context: context,
      title: 'Traer de mi personal a «${liga.servicio}»',
      confirmLabel: 'Traer',
      cancelLabel: 'Cancelar',
      contentBuilder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => SizedBox(
          width: 520,
          child: disponibles.isEmpty
              ? const Text('Toda tu gente registrada ya está en este servicio. Usa «Agregar persona» o «Carga con Excel».')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Elige de la gente que ya registraste para otro cliente, sin volver a capturarla.'),
                    const SizedBox(height: AppSpacing.sm),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 340),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final p in disponibles)
                            CheckboxListTile(
                              value: elegidas.contains(p.personaId),
                              onChanged: (v) => setLocal(() => v == true ? elegidas.add(p.personaId) : elegidas.remove(p.personaId)),
                              title: Text(p.nombre, style: AppTypography.bodyStrong),
                              subtitle: Text('${p.puesto} · ${p.identificacion}', style: AppTypography.caption),
                            ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.event_outlined),
                      label: Text('Entran al servicio el ${diaDe(desde)}'),
                      onPressed: () async {
                        final elegido = await showDatePicker(
                          context: ctx,
                          initialDate: desde,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 60)),
                        );
                        if (elegido != null) setLocal(() => desde = elegido);
                      },
                    ),
                  ],
                ),
        ),
      ),
      onConfirm: () async => elegidas.isEmpty ? null : true,
    );
    if (ok != true || !mounted) return;
    final t = await widget.repositorio.traerPersonal(widget.empresaId, liga.id, elegidas.toList(), desde);
    if (!mounted) return;
    t.when(
      ok: (n) => RisegFeedback.showSuccess(context, n == 1 ? 'Listo: se trajo 1 persona.' : 'Listo: se trajeron $n personas.'),
      failure: _error,
    );
    await _cargar();
  }

  // ---------------------------------------------------------------------------
  // Excel
  // ---------------------------------------------------------------------------

  Future<void> _bajarFormato() async {
    final r = await widget.repositorio.formatoDePersonal(widget.empresaId);
    if (!mounted) return;
    r.when(ok: widget.abrir, failure: _error);
  }

  Future<void> _cargarExcel() async {
    final liga = _liga;
    if (liga == null) return;
    final archivo = await widget.elegirUno(const ['xlsx']);
    if (archivo == null || !mounted) return;
    final vista = await widget.repositorio.cargarExcel(
      widget.empresaId,
      liga.id,
      archivo.nombre,
      archivo.bytes,
      guardar: false,
    );
    if (!mounted) return;
    final resultado = vista.when<ResultadoDeCarga?>(ok: (v) => v, failure: (f) {
      _error(f);
      return null;
    });
    if (resultado == null) return;
    final guardar = await RisegDialog.showForm<bool>(
      context: context,
      title: 'Carga con Excel · ${archivo.nombre}',
      confirmLabel: resultado.listas == 0 ? 'Cerrar' : 'Guardar las ${resultado.listas}',
      cancelLabel: 'Cancelar',
      contentBuilder: (_) => _VistaDeCarga(resultado: resultado),
      onConfirm: () async => resultado.listas > 0,
    );
    if (guardar != true || !mounted) return;
    final g = await widget.repositorio.cargarExcel(widget.empresaId, liga.id, archivo.nombre, archivo.bytes, guardar: true);
    if (!mounted) return;
    g.when(
      ok: (r) => RisegFeedback.showSuccess(
        context,
        'Listo: se guardaron ${r.listas}. Las altas del IMSS se suben persona por persona.',
      ),
      failure: _error,
    );
    await _cargar();
  }

  // ---------------------------------------------------------------------------
  // La pantalla
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => TemaDeCumple(child: Builder(builder: _pantalla));

  Widget _pantalla(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          FranjaDeCumple(
            titulo: _liga == null ? 'Personal' : 'Personal de «${_liga!.servicio}»',
            detalle: 'La gente que asignas a cada cliente. Cada mes Cumple la cruza con los recibos de '
                'nómina, la cédula del IMSS y el banco, persona por persona.',
          ),
          if (_fallo case final f?)
            RisegTarjeta(
              hijo: RisegEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'No se pudo cargar tu personal',
                message: MensajesHumanos.deEmpresa(f),
                primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargarClientes),
              ),
            )
          else if (!_cargando && _clientes.isEmpty)
            const RisegTarjeta(
              hijo: RisegEmptyState(
                icon: Icons.handshake_outlined,
                title: 'Ningún cliente todavía',
                message: 'Cuando una empresa te invite y aceptes, aquí registras a la gente de su servicio.',
              ),
            )
          else ...[
            _controles(),
            if (!_yaNoEstan && _estan.any((p) => !p.tieneAlta))
              _AvisoSinAlta(personas: _estan.where((p) => !p.tieneAlta).toList()),
            RisegTarjeta(hijo: _tabla()),
          ],
        ],
      ),
    ),
  );

  Widget _controles() {
    final meses = [for (var i = 0; i < 6; i++) MesDeCumple.clave(DateTime(DateTime.now().year, DateTime.now().month - i))];
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (_clientes.length > 1)
          DropdownButton<String>(
            key: const Key('personal-cliente'),
            value: _ligaId,
            items: [
              for (final c in _clientes)
                DropdownMenuItem(value: c.id, child: Text('${c.clienteNombre} · ${c.servicio}')),
            ],
            onChanged: (v) {
              setState(() => _ligaId = v);
              _cargar();
            },
          ),
        DropdownButton<String>(
          key: const Key('personal-mes'),
          value: _periodo,
          items: [for (final m in meses) DropdownMenuItem(value: m, child: Text('Cruce de ${MesDeCumple.enPalabras(m)}'))],
          onChanged: (v) {
            if (v == null) return;
            setState(() => _periodo = v);
            _cargar();
          },
        ),
        const SizedBox(width: AppSpacing.md),
        RisegButton(key: const Key('personal-agregar'), label: '+ Agregar persona', onPressed: _agregar),
        OutlinedButton.icon(
          key: const Key('personal-traer'),
          onPressed: _traer,
          icon: const Icon(Icons.group_add_outlined),
          label: const Text('Traer de mi personal'),
        ),
        OutlinedButton.icon(
          key: const Key('personal-excel'),
          onPressed: _cargarExcel,
          icon: const Icon(Icons.table_view_outlined),
          label: const Text('Carga con Excel'),
        ),
        TextButton.icon(
          key: const Key('personal-formato'),
          onPressed: _bajarFormato,
          icon: const Icon(Icons.download_outlined),
          label: const Text('Bajar el formato'),
        ),
      ],
    );
  }

  Widget _tabla() {
    final filas = _yaNoEstan ? _seFueron : _estan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            ChoiceChip(
              key: const Key('personal-tab-estan'),
              label: Text('En el servicio (${_estan.length})'),
              selected: !_yaNoEstan,
              onSelected: (_) => setState(() => _yaNoEstan = false),
            ),
            ChoiceChip(
              key: const Key('personal-tab-se-fueron'),
              label: Text('Ya no están (${_seFueron.length})'),
              selected: _yaNoEstan,
              onSelected: (_) => setState(() => _yaNoEstan = true),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        RisegTableBase<PersonaDelServicio>(
          key: const Key('cumple-personal'),
          loading: _cargando,
          rows: filas,
          emptyState: RisegEmptyState(
            icon: Icons.badge_outlined,
            title: _yaNoEstan ? 'Nadie ha salido del servicio' : 'Todavía no hay nadie en este servicio',
            message: _yaNoEstan
                ? 'Quien quites con «Eliminar» aparece aquí, con el día en que dejó de estar.'
                : 'Agrega a tu gente a mano, con el Excel, o tráela de otro servicio.',
          ),
          columns: [
            RisegColumn(label: 'PERSONA', cellBuilder: (p) => NombreYDetalle(p.nombre, p.identificacion)),
            RisegColumn(label: 'PUESTO', cellBuilder: (p) => Text(p.puesto, style: AppTypography.body)),
            RisegColumn(
              label: 'NÓMINA',
              width: 110,
              cellBuilder: (p) => Text(nombreDe(nominasDeCumple, p.nomina), style: AppTypography.body),
            ),
            RisegColumn(
              label: _yaNoEstan ? 'ESTUVO' : 'DESDE',
              width: _yaNoEstan ? 200 : 120,
              cellBuilder: (p) => Text(
                _yaNoEstan ? '${diaDe(p.desde)} al ${diaDe(p.hasta)}' : diaDe(p.desde),
                style: AppTypography.body,
              ),
            ),
            RisegColumn(
              label: 'ALTA DEL IMSS',
              width: 170,
              cellBuilder: (p) => Align(
                alignment: Alignment.centerLeft,
                child: switch ((_subiendoAlta.contains(p.personaId), p.tieneAlta, _altaRechazada[p.personaId])) {
                  (true, _, _) => Row(
                    key: Key('personal-subiendo-alta-${p.personaId}'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          'Subiendo alta…',
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  (_, true, _) => const RisegStatusBadge(label: 'Subida', tone: RisegStatusTone.success),
                  (_, _, final motivo) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        style: _compacto,
                        onPressed: () => _subirAlta(p),
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: Text(motivo == null ? 'Subir' : 'Subir otro PDF'),
                      ),
                      if (motivo != null)
                        Tooltip(
                          message: motivo,
                          child: Text(
                            motivo,
                            key: Key('personal-alta-rechazada-${p.personaId}'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption.copyWith(color: context.colors.error),
                          ),
                        ),
                    ],
                  ),
                },
              ),
            ),
            RisegColumn(
              label: MesDeCumple.enPalabras(_periodo).toUpperCase(),
              width: 190,
              cellBuilder: (p) => Align(alignment: Alignment.centerLeft, child: EtiquetaDelCruce(cruce: p.mes)),
            ),
            if (!_yaNoEstan)
              RisegColumn(
                label: '',
                width: 230,
                cellBuilder: (p) => Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton(
                      key: Key('personal-editar-${p.asignacionId}'),
                      style: _compacto,
                      onPressed: () => _editar(p),
                      child: const Text('Editar'),
                    ),
                    const Text('·'),
                    TextButton(
                      key: Key('personal-eliminar-${p.asignacionId}'),
                      style: _compacto,
                      onPressed: () => _eliminar(p),
                      child: const Text('Eliminar'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// La etiqueta del cruce del mes: verde si cuadra, rojo con la razón si no, gris si espera.
class EtiquetaDelCruce extends StatelessWidget {
  const EtiquetaDelCruce({required this.cruce, super.key});

  final CruceDelMes? cruce;

  @override
  Widget build(BuildContext context) => switch (cruce) {
    null => const RisegStatusBadge(label: 'Esperando recibos', tone: RisegStatusTone.neutral),
    final c => RisegStatusBadge(
      label: c.enPalabras,
      tone: switch (c.veredicto) {
        VeredictoDelMes.cuadra => RisegStatusTone.success,
        VeredictoDelMes.noCuadra => RisegStatusTone.error,
        VeredictoDelMes.esperando => RisegStatusTone.neutral,
      },
    ),
  };
}

/// Por qué no entró un alta. Lo que el servidor rechaza del archivo (400/409/422: «El alta del
/// IMSS va en PDF», «Ese PDF no es un alta del IMSS») ya viene escrito para el proveedor y se
/// dice tal cual; antes salía «No se pudo abrir la empresa», que no dice nada.
String motivoDelAlta(Failure f) => switch (f) {
  ApiHttpFailure(statusCode: 400 || 409 || 422, :final message) when message.trim().isNotEmpty => message,
  _ => MensajesHumanos.deEmpresa(f),
};

class _AvisoSinAlta extends StatelessWidget {
  const _AvisoSinAlta({required this.personas});

  final List<PersonaDelServicio> personas;

  @override
  Widget build(BuildContext context) {
    final quien = personas.length == 1 ? '${personas.first.nombre} no tiene' : '${personas.length} personas no tienen';
    return Container(
      key: const Key('personal-sin-alta'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E5),
        border: Border.all(color: const Color(0xFFF1D9A6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFB7791F)),
          Expanded(
            child: Text(
              '$quien su alta del IMSS. Súbela (el PDF del IDSE o del Escritorio Virtual) con «Subir» para que '
              'cuente en el servicio.',
              style: AppTypography.body,
            ),
          ),
        ],
      ),
    );
  }
}

class _VistaDeCarga extends StatelessWidget {
  const _VistaDeCarga({required this.resultado});

  final ResultadoDeCarga resultado;

  @override
  Widget build(BuildContext context) {
    final bien = resultado.renglones.where((r) => r.resultado == 'bien').toList();
    final otros = resultado.renglones.where((r) => r.resultado != 'bien').toList();
    return SizedBox(
      width: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              RisegStatusBadge(label: '${resultado.listas} listas para guardar', tone: RisegStatusTone.success),
              if (resultado.conError > 0)
                RisegStatusBadge(
                  label: resultado.conError == 1 ? '1 con un error' : '${resultado.conError} con un error',
                  tone: RisegStatusTone.error,
                ),
              if (resultado.yaEstaban > 0)
                RisegStatusBadge(
                  label: resultado.yaEstaban == 1 ? '1 ya estaba' : '${resultado.yaEstaban} ya estaban',
                  tone: RisegStatusTone.neutral,
                ),
            ],
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: ListView(
              shrinkWrap: true,
              children: [
                if (bien.isNotEmpty)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.check_circle_outline, color: Color(0xFF1E8E4E)),
                    title: Text(
                      bien.length == 1 ? bien.first.nombre : '${bien.first.nombre} y ${bien.length - 1} más',
                      style: AppTypography.bodyStrong,
                    ),
                    subtitle: const Text('Bien'),
                  ),
                for (final r in otros)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      r.resultado == 'error' ? Icons.error_outline : Icons.info_outline,
                      color: r.resultado == 'error' ? const Color(0xFFC0392B) : null,
                    ),
                    title: Text('Fila ${r.fila} · ${r.nombre}', style: AppTypography.bodyStrong),
                    subtitle: Text(r.resultado == 'ya_estaba' ? 'Ya está en este servicio' : r.razon),
                  ),
              ],
            ),
          ),
          if (resultado.conError > 0)
            Text(
              'Las que tienen error no se guardan: corrígelas en el Excel y vuelve a subirlo, o agrégalas a mano.',
              style: AppTypography.caption.copyWith(color: context.colors.textMuted),
            ),
        ],
      ),
    );
  }
}

/// El formulario de una persona: los mismos datos que pide Vendor, cada uno con para qué sirve.
class _FormularioDePersona extends StatefulWidget {
  const _FormularioDePersona({
    required this.guardia,
    required this.inicial,
    required this.conFecha,
    this.alElegirAlta,
    super.key,
  });

  final GuardiaDeSalida guardia;
  final DatosDePersona inicial;
  final bool conFecha;
  final Future<String?> Function()? alElegirAlta;

  @override
  State<_FormularioDePersona> createState() => _FormularioDePersonaState();
}

class _FormularioDePersonaState extends State<_FormularioDePersona> with DeclaraSuTrabajoSinGuardar {
  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar =>
      _nombres.text != widget.inicial.nombres ||
      _apellidos.text != widget.inicial.apellidos ||
      _rfc.text != widget.inicial.rfc ||
      _curp.text != widget.inicial.curp ||
      _nss.text != widget.inicial.nss ||
      _puesto.text != widget.inicial.puesto;

  @override
  String get queSePierde => 'los datos de la persona';

  late final _nombres = TextEditingController(text: widget.inicial.nombres);
  late final _apellidos = TextEditingController(text: widget.inicial.apellidos);
  late final _rfc = TextEditingController(text: widget.inicial.rfc);
  late final _curp = TextEditingController(text: widget.inicial.curp);
  late final _nss = TextEditingController(text: widget.inicial.nss);
  late final _puesto = TextEditingController(text: widget.inicial.puesto);
  late final _salario = TextEditingController(
    text: widget.inicial.salarioDiario == null ? '' : widget.inicial.salarioDiario!.toStringAsFixed(2),
  );
  late String _nomina = widget.inicial.nomina.isEmpty ? 'quincenal' : widget.inicial.nomina;
  late String _contrato = widget.inicial.contrato.isEmpty ? 'indeterminado' : widget.inicial.contrato;
  late DateTime _desde = widget.inicial.desde ?? DateTime.now();
  String? _alta;
  String? _error;

  @override
  void dispose() {
    for (final c in [_nombres, _apellidos, _rfc, _curp, _nss, _puesto, _salario]) {
      c.dispose();
    }
    super.dispose();
  }

  void mostrarError(String mensaje) => setState(() => _error = mensaje);

  /// Lo escrito, o nulo (con el error a la vista) si falta algo que se ve sin ir al servidor.
  DatosDePersona? datos() {
    final salario = double.tryParse(_salario.text.replaceAll(r'$', '').replaceAll(',', '').trim());
    final falta = [
      if (_nombres.text.trim().isEmpty) 'el nombre',
      if (_apellidos.text.trim().isEmpty) 'los apellidos',
      if (_rfc.text.trim().isEmpty) 'el RFC',
      if (_curp.text.trim().isEmpty) 'la CURP',
      if (_nss.text.trim().isEmpty) 'el número de seguro social',
      if (_puesto.text.trim().isEmpty) 'el puesto',
      if (salario == null || salario <= 0) 'el salario diario',
    ];
    if (falta.isNotEmpty) {
      mostrarError('Falta ${falta.join(', ')}.');
      return null;
    }
    setState(() => _error = null);
    return DatosDePersona(
      nombres: _nombres.text,
      apellidos: _apellidos.text,
      rfc: _rfc.text,
      curp: _curp.text,
      nss: _nss.text,
      puesto: _puesto.text,
      nomina: _nomina,
      contrato: _contrato,
      salarioDiario: salario,
      desde: widget.conFecha ? _desde : null,
    );
  }

  Widget _campo(String clave, TextEditingController c, String etiqueta, {String? ayuda}) => TextField(
    key: Key('persona-$clave'),
    controller: c,
    decoration: InputDecoration(labelText: etiqueta, helperText: ayuda),
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 560,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(child: _campo('nombres', _nombres, 'Nombre(s)')),
            Expanded(child: _campo('apellidos', _apellidos, 'Apellidos')),
          ],
        ),
        _campo('rfc', _rfc, 'RFC', ayuda: 'Para encontrar su recibo de nómina'),
        _campo('curp', _curp, 'CURP', ayuda: 'La del recibo y del IMSS'),
        _campo('nss', _nss, 'Número de seguro social', ayuda: 'Para el pago del IMSS (11 dígitos)'),
        _campo('puesto', _puesto, 'Puesto'),
        Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: const Key('persona-nomina'),
                value: _nomina,
                decoration: const InputDecoration(labelText: 'Cómo se le paga'),
                items: [for (final (c, n) in nominasDeCumple) DropdownMenuItem(value: c, child: Text(n))],
                onChanged: (v) => setState(() => _nomina = v ?? _nomina),
              ),
            ),
            Expanded(
              child: _campo('salario', _salario, 'Salario diario', ayuda: 'Para compararlo con el IMSS'),
            ),
          ],
        ),
        DropdownButtonFormField<String>(
          key: const Key('persona-contrato'),
          value: _contrato,
          decoration: const InputDecoration(labelText: 'Tipo de contrato'),
          items: [for (final (c, n) in contratosDeCumple) DropdownMenuItem(value: c, child: Text(n))],
          onChanged: (v) => setState(() => _contrato = v ?? _contrato),
        ),
        if (widget.conFecha)
          OutlinedButton.icon(
            key: const Key('persona-desde'),
            icon: const Icon(Icons.event_outlined),
            label: Text('Entra al servicio el ${diaDe(_desde)}'),
            onPressed: () async {
              final elegido = await showDatePicker(
                context: context,
                initialDate: _desde,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 60)),
              );
              if (elegido != null) setState(() => _desde = elegido);
            },
          ),
        if (widget.alElegirAlta case final elegir?)
          OutlinedButton.icon(
            key: const Key('persona-alta'),
            icon: const Icon(Icons.attach_file),
            label: Text(_alta == null ? 'Alta del IMSS (PDF del IDSE o del Escritorio Virtual)' : 'Alta: $_alta'),
            onPressed: () async {
              final nombre = await elegir();
              if (nombre != null) setState(() => _alta = nombre);
            },
          ),
        Text(
          'La CURP, el número de seguro social y el salario se guardan cifrados. Tu cliente ve el nombre y el '
          'puesto; de la CURP y del seguro social sólo los últimos dígitos.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
        if (_error case final e?)
          Text(e, key: const Key('persona-error'), style: AppTypography.body.copyWith(color: const Color(0xFFC0392B))),
      ],
    ),
  );
}

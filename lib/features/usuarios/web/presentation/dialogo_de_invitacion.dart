// E5 · INVITAR A UNA PERSONA. Es la única forma de que alguien nuevo entre a la empresa.
//
// Quien invita escribe el correo, dice qué va a ser y qué puede hacer. La contraseña la
// crea la otra persona, en la página a la que la lleva el correo: aquí nunca se ve.

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import '../../../../app/shell/apartados_web.dart' as apartados;
import '../../../../app/shell/plantillas_de_permisos.dart';
import '../../../../app/shell/se_cierra_al_cambiar_la_direccion.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/usuarios_repositorio_http.dart';
import '../modelos/capacidad_de_accesos.dart';
import '../modelos/invitacion_de_empresa.dart';
import '../modelos/permiso_de_empresa.dart';
import 'recuadro_de_aviso.dart';

/// Abre el cuadro y **envía desde dentro**: si el servidor dice que no, lo escrito sigue
/// ahí. Devuelve lo enviado, o nulo si se desistió.
///
/// [aRepetir] llena el cuadro con una invitación vencida.
Future<InvitacionEnviada?> mostrarInvitarPersona(
  BuildContext context, {
  required UsuariosRepositorioHttp repositorio,
  required String empresaId,
  required GuardiaDeSalida guardia,
  required List<PermisoDeEmpresa> catalogo,
  required CapacidadDeAccesos? capacidad,
  InvitacionDeEmpresa? aRepetir,
}) => showDialog<InvitacionEnviada>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoDeInvitacion(
    repositorio: repositorio,
    empresaId: empresaId,
    guardia: guardia,
    catalogo: catalogo,
    capacidad: capacidad,
    aRepetir: aRepetir,
  ),
);

class _DialogoDeInvitacion extends StatefulWidget {
  const _DialogoDeInvitacion({
    required this.repositorio,
    required this.empresaId,
    required this.guardia,
    required this.catalogo,
    required this.capacidad,
    required this.aRepetir,
  });

  final UsuariosRepositorioHttp repositorio;
  final String empresaId;
  final GuardiaDeSalida guardia;
  final List<PermisoDeEmpresa> catalogo;
  final CapacidadDeAccesos? capacidad;
  final InvitacionDeEmpresa? aRepetir;

  @override
  State<_DialogoDeInvitacion> createState() => _DialogoDeInvitacionState();
}

class _DialogoDeInvitacionState extends State<_DialogoDeInvitacion>
    with
        DeclaraSuTrabajoSinGuardar<_DialogoDeInvitacion>,
        SeCierraAlCambiarLaDireccion<_DialogoDeInvitacion> {
  late final _correo = TextEditingController(text: widget.aRepetir?.correo);
  late final _nombre = TextEditingController(text: widget.aRepetir?.nombre);
  final _focoDelCorreo = FocusNode();

  late bool _comoMaestro = widget.aRepetir?.esMaestro ?? false;
  late Set<String> _marcados = _marcadosAlAbrir;

  PlantillaDePermisos? _plantilla;
  bool _verTodos = false;
  bool _enviando = false;

  String? _errorDeCorreo;
  String? _errorDeNombre;
  String? _errorAlEnviar;

  /// La respuesta sobre el correo escrito, y de qué correo es. Sin lo segundo, una
  /// respuesta lenta se quedaría pintada debajo de otro correo.
  ConsultaDeCorreo? _consulta;
  String? _correoConsultado;

  /// Los ordinarios de los módulos que ya están en la web: los mismos que se ven en la
  /// ficha de la persona. Los protegidos no van en una invitación.
  late final List<PermisoDeEmpresa> _elegibles = [
    for (final p in widget.catalogo)
      if (!p.protegido && apartados.permisosVisiblesDe(p.modulo)) p,
  ];

  late final Map<String, String?> _moduloPorCodigo = {
    for (final p in _elegibles) p.codigo: p.modulo,
  };

  /// Sólo los que hoy se pueden elegir: una invitación vieja puede traer alguno que ya no.
  late final Set<String> _marcadosAlAbrir = {
    for (final codigo in widget.aRepetir?.permisos ?? const <String>{})
      if (_moduloPorCodigo.containsKey(codigo)) codigo,
  };

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar =>
      _correo.text.trim() != (widget.aRepetir?.correo ?? '') ||
      _nombre.text.trim() != (widget.aRepetir?.nombre ?? '') ||
      _comoMaestro != (widget.aRepetir?.esMaestro ?? false) ||
      !setEquals(_marcados, _marcadosAlAbrir);

  @override
  String get queSePierde => 'la invitación que estás preparando';

  @override
  void initState() {
    super.initState();

    _focoDelCorreo.addListener(() {
      if (!_focoDelCorreo.hasFocus) _consultarCorreo();
    });

    if (widget.aRepetir != null) _consultarCorreo();
  }

  @override
  void dispose() {
    _correo.dispose();
    _nombre.dispose();
    _focoDelCorreo.dispose();
    super.dispose();
  }

  static bool _pareceCorreo(String texto) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(texto);

  /// Pregunta qué tiene que ver ese correo con la empresa, **para avisar antes de enviar**.
  ///
  /// Si la pregunta falla no se dice nada: es un aviso de cortesía, y quien decide es el
  /// servidor al enviar.
  Future<void> _consultarCorreo() async {
    final correo = _correo.text.trim();
    if (!_pareceCorreo(correo) || correo == _correoConsultado) return;

    _correoConsultado = correo;

    final r = await widget.repositorio.consultarCorreo(widget.empresaId, correo);

    if (!mounted || _correoConsultado != correo) return;

    setState(
      () => _consulta = r.when(ok: (c) => c, failure: (_) => null),
    );
  }

  void _elegirPlantilla(PlantillaDePermisos plantilla) => setState(() {
    _plantilla = plantilla;
    _marcados = plantilla.marcadosDe(_moduloPorCodigo);

    // CON «NINGUNA» SE ABRE LA LISTA: si no, quedaría una elección que no enseña nada.
    _verTodos = plantilla == PlantillaDePermisos.ninguna;
  });

  /// Marca o desmarca **arrastrando su Consultar**, igual que en la ficha: poder guardar
  /// sin poder ver el formulario no le sirve a nadie.
  void _alternar(String codigo, bool marcado) => setState(() {
    if (marcado) {
      _marcados = {..._marcados, codigo};

      final lectura = apartados.lecturaQueImplica(codigo);
      if (lectura != null) _marcados.add(lectura);

      return;
    }

    if (apartados.laLecturaEstaRetenida(codigo, _marcados)) return;

    _marcados = {..._marcados}..remove(codigo);
  });

  Future<void> _enviar() async {
    final correo = _correo.text.trim();
    final nombre = _nombre.text.trim();

    setState(() {
      _errorAlEnviar = null;
      _errorDeCorreo = correo.isEmpty
          ? 'Escribe su correo.'
          : _pareceCorreo(correo)
          ? null
          : 'Revisa el correo: parece incompleto.';
      _errorDeNombre = nombre.isEmpty ? 'Escribe su nombre.' : null;
    });

    if (_errorDeCorreo != null || _errorDeNombre != null) return;

    setState(() => _enviando = true);

    final r = await widget.repositorio.invitar(
      empresaId: widget.empresaId,
      nombre: nombre,
      correo: correo,
      comoMaestro: _comoMaestro,
      // UN MAESTRO YA LOS TIENE TODOS POR SU ROL: mandarle filas sería prometer algo que
      // no cambia nada.
      permisos: _comoMaestro ? const {} : _marcados,
    );

    if (!mounted) return;

    r.when(
      ok: (enviada) => Navigator.of(context).pop(enviada),
      failure: (f) => setState(() {
        _enviando = false;
        _errorAlEnviar = f.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return AlertDialog(
      title: const Text('Invitar a una persona'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Le llega un correo con un enlace. Ahí crea su propia contraseña: tú '
                'nunca la ves.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
              const SizedBox(height: AppSpacing.md),
              RisegTextField(
                key: const Key('invitar-correo'),
                label: 'Correo',
                controller: _correo,
                focusNode: _focoDelCorreo,
                autofocus: widget.aRepetir == null,
                enabled: !_enviando,
                keyboardType: TextInputType.emailAddress,
                errorText: _errorDeCorreo,
                onChanged: (_) => setState(() {
                  _errorDeCorreo = null;
                  _consulta = null;
                  _correoConsultado = null;
                }),
              ),
              if (_avisoDelCorreo() case final aviso?) ...[
                const SizedBox(height: AppSpacing.xs),
                aviso,
              ],
              const SizedBox(height: AppSpacing.md),
              RisegTextField(
                key: const Key('invitar-nombre'),
                label: 'Nombre',
                controller: _nombre,
                enabled: !_enviando,
                errorText: _errorDeNombre,
                onChanged: (_) => setState(() => _errorDeNombre = null),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Text('¿Qué va a ser?', style: AppTypography.bodyStrong),
              const SizedBox(height: AppSpacing.xs),
              RisegOpcion(
                titulo: 'Usuario',
                subtitulo: 'Sólo puede hacer lo que le marques.',
                marcada: !_comoMaestro,
                alPulsar: () => setState(() => _comoMaestro = false),
              ),
              RisegOpcion(
                titulo: 'Maestro',
                subtitulo:
                    'Administra la empresa: ve y hace todo, menos lo protegido. También '
                    'puede invitar y quitar personas.',
                marcada: _comoMaestro,
                alPulsar: () => setState(() => _comoMaestro = true),
              ),
              if (!_comoMaestro) ..._susPermisos(colors),
              const SizedBox(height: AppSpacing.md),
              const RecuadroDeAviso(
                tono: RisegStatusTone.warning,
                mensaje:
                    'Los permisos protegidos (sueldos, expediente sensible y accesos a '
                    'portales) no van en la invitación. Se dan uno por uno, en su '
                    'ficha, cuando ya aceptó.',
              ),
              if (widget.capacidad case final c?) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _cuantosQuedan(c),
                  style: AppTypography.caption.copyWith(
                    color: c.lleno ? colors.error : colors.textMuted,
                  ),
                ),
              ],
              if (_errorAlEnviar case final e?) ...[
                const SizedBox(height: AppSpacing.sm),
                RecuadroDeAviso(tono: RisegStatusTone.error, mensaje: e),
              ],
            ],
          ),
        ),
      ),
      actions: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
        ),
        RisegButton(
          key: const Key('invitar-enviar'),
          label: 'Enviar invitación',
          loading: _enviando,
          onPressed: _enviar,
        ),
      ],
    );
  }

  /// ⚠️ **Avisa y no bloquea**, tampoco con cero: quien decide si cabe otro acceso es el
  /// servidor —reemplazar una invitación, por ejemplo, no gasta uno más—.
  static String _cuantosQuedan(CapacidadDeAccesos c) {
    if (c.lleno) {
      return 'No te quedan accesos en tu plan. Para invitar a alguien más hay que '
          'liberar uno o ampliar el plan.';
    }

    return c.casiLleno
        ? 'Te queda 1 acceso en tu plan. Esta invitación lo aparta.'
        : 'Te quedan ${c.libres} accesos en tu plan. Esta invitación aparta uno.';
  }

  Widget? _avisoDelCorreo() {
    final consulta = _consulta;
    if (consulta == null) return null;

    final quien = (consulta.nombre ?? '').trim().isEmpty
        ? 'Esta persona'
        : consulta.nombre!.trim();

    return switch (consulta.relacion) {
      RelacionConLaEmpresa.ninguna => null,
      RelacionConLaEmpresa.tieneAcceso => RecuadroDeAviso(
        tono: RisegStatusTone.warning,
        destacado: '$quien ya tiene acceso a esta empresa.',
        mensaje: 'Lo que puede hacer se cambia en su ficha, sin invitarla otra vez.',
      ),
      RelacionConLaEmpresa.porAceptar => RecuadroDeAviso(
        destacado: '$quien ya tiene una invitación por aceptar.',
        mensaje:
            'Si envías ésta, la anterior deja de servir. No aparta un acceso más.',
      ),
      RelacionConLaEmpresa.tuvoAcceso => RecuadroDeAviso(
        destacado: consulta.hasta == null
            ? '$quien ya tuvo acceso a esta empresa.'
            : '$quien ya tuvo acceso a esta empresa, hasta el '
                  '${fechaCorta(consulta.hasta!)}.',
        mensaje:
            'Sus permisos de antes no regresan: marca los que va a tener ahora.',
      ),
    };
  }

  List<Widget> _susPermisos(AppColorScheme colors) {
    final todos = _verTodos;
    final enResumen =
        _plantilla?.resumenDe(_moduloPorCodigo) ?? _marcadosAlAbrir.toList();

    return [
      const SizedBox(height: AppSpacing.md),
      const Text('Sus permisos', style: AppTypography.bodyStrong),
      const SizedBox(height: AppSpacing.xxs),
      Text(
        'Empieza con una plantilla o márcalos tú. La plantilla es un punto de partida; '
        'puedes cambiarla.',
        style: AppTypography.caption.copyWith(color: colors.textMuted),
      ),
      const SizedBox(height: AppSpacing.xs),
      Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          for (final p in PlantillaDePermisos.values)
            ChoiceChip(
              label: Text(p.nombre),
              selected: _plantilla == p,
              onSelected: _enviando ? null : (_) => _elegirPlantilla(p),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      RisegCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _marcados.length == 1
                        ? '1 permiso marcado'
                        : '${_marcados.length} permisos marcados',
                    style: AppTypography.bodyStrong,
                  ),
                ),
                TextButton(
                  key: const Key('invitar-ver-todos'),
                  onPressed: () => setState(() => _verTodos = !_verTodos),
                  child: Text(
                    todos ? 'Ver menos' : 'Ver los ${_elegibles.length} permisos',
                  ),
                ),
              ],
            ),
            if (todos)
              for (final grupo in _porModulo.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    apartados.nombreDelGrupoDePermisos(grupo.key),
                    style: AppTypography.label.copyWith(color: colors.textMuted),
                  ),
                ),
                for (final p in grupo.value) _casilla(p),
              ]
            else
              for (final p in _elegibles)
                if (enResumen.contains(p.codigo)) _casilla(p),
          ],
        ),
      ),
    ];
  }

  Widget _casilla(PermisoDeEmpresa p) => RisegCheckbox(
    label: p.nombre,
    value: _marcados.contains(p.codigo),
    enabled: !_enviando,
    onChanged: (v) => _alternar(p.codigo, v),
  );

  Map<String?, List<PermisoDeEmpresa>> get _porModulo {
    final grupos = <String?, List<PermisoDeEmpresa>>{};

    for (final p in _elegibles) {
      grupos.putIfAbsent(p.modulo, () => []).add(p);
    }

    return grupos;
  }
}

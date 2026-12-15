// E5 · REASIGNAR LA ADMINISTRACIÓN. Para cuando quien administra la empresa se va o cambia.
//
// Los tres pasos —nombrar, entregar lo protegido y decidir qué pasa con uno— se mandan en
// UNA petición, y el servidor hace todo o nada. Sueltos dejaban un hueco: una empresa con
// un Maestro que no puede ver sueldos y que ya no tiene a quién pedírselo.

import 'package:flutter/material.dart';

import '../../../../app/shell/se_cierra_al_cambiar_la_direccion.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/result.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/usuarios_repositorio_http.dart';
import '../modelos/miembro_de_empresa.dart';
import '../modelos/permiso_de_empresa.dart';
import 'recuadro_de_aviso.dart';

/// Cómo quedó la reasignación.
class Reasignacion {
  const Reasignacion({required this.aQuien, required this.meFui});

  final MiembroDeEmpresa aQuien;

  /// Quien reasignó **ya no tiene acceso** a esta empresa.
  final bool meFui;
}

Future<Reasignacion?> mostrarReasignar(
  BuildContext context, {
  required UsuariosRepositorioHttp repositorio,
  required String empresaId,
  required GuardiaDeSalida guardia,
  required MiembroDeEmpresa yo,
  required List<MiembroDeEmpresa> losDemas,
  required List<PermisoDeEmpresa> catalogo,
}) => showDialog<Reasignacion>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoDeReasignar(
    repositorio: repositorio,
    empresaId: empresaId,
    guardia: guardia,
    yo: yo,
    losDemas: losDemas,
    protegidos: [for (final p in catalogo) if (p.protegido) p],
  ),
);

class _DialogoDeReasignar extends StatefulWidget {
  const _DialogoDeReasignar({
    required this.repositorio,
    required this.empresaId,
    required this.guardia,
    required this.yo,
    required this.losDemas,
    required this.protegidos,
  });

  final UsuariosRepositorioHttp repositorio;
  final String empresaId;
  final GuardiaDeSalida guardia;
  final MiembroDeEmpresa yo;
  final List<MiembroDeEmpresa> losDemas;
  final List<PermisoDeEmpresa> protegidos;

  @override
  State<_DialogoDeReasignar> createState() => _DialogoDeReasignarState();
}

class _DialogoDeReasignarState extends State<_DialogoDeReasignar>
    with
        DeclaraSuTrabajoSinGuardar<_DialogoDeReasignar>,
        SeCierraAlCambiarLaDireccion<_DialogoDeReasignar> {
  /// Quién tiene hoy cada permiso, por identidad. **Nulo mientras no se haya leído**:
  /// sin esto no se puede decir qué falta por entregar, y decir «nada» sería falso.
  Map<String, Set<String>>? _tienen;
  String? _falloAlLeer;

  MiembroDeEmpresa? _aQuien;
  final _entregados = <String>{};

  /// Nulo es «todavía no decide», y por eso no hay ninguna opción marcada al abrir.
  bool? _meVoy;

  bool _enviando = false;
  String? _error;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar =>
      _aQuien != null || _entregados.isNotEmpty || _meVoy != null;

  @override
  String get queSePierde => 'la reasignación que estás preparando';

  @override
  void initState() {
    super.initState();
    _leer();
  }

  /// Lo mío y lo de cualquiera que tenga algo protegido: con eso se sabe cuál soy la única
  /// persona en tener.
  Future<void> _leer() async {
    setState(() => _falloAlLeer = null);

    final conProtegidos = [
      widget.yo,
      for (final m in widget.losDemas)
        if (m.protegidos > 0) m,
    ];

    final respuestas = await Future.wait([
      for (final m in conProtegidos)
        widget.repositorio.permisosDe(widget.empresaId, m.accesoId),
    ]);

    if (!mounted) return;

    final tienen = <String, Set<String>>{};

    for (final (i, respuesta) in respuestas.indexed) {
      switch (respuesta) {
        case Ok(:final value):
          tienen[conProtegidos[i].identidadId] = value;
        case Err(:final failure):
          setState(() => _falloAlLeer = failure.message);
          return;
      }
    }

    setState(() => _tienen = tienen);
  }

  Set<String> _deQuien(MiembroDeEmpresa m) =>
      _tienen?[m.identidadId] ?? const {};

  /// Los protegidos **que yo tengo**. Sólo se puede entregar lo propio.
  List<PermisoDeEmpresa> get _mios => [
    for (final p in widget.protegidos)
      if (_deQuien(widget.yo).contains(p.codigo)) p,
  ];

  bool _yaLoTiene(PermisoDeEmpresa p) =>
      _aQuien != null && _deQuien(_aQuien!).contains(p.codigo);

  /// Los que nadie más tiene y todavía no entrego. Si me voy, se perderían.
  List<PermisoDeEmpresa> get _seQuedarianSinNadie => [
    for (final p in _mios)
      if (!_entregados.contains(p.codigo) &&
          !widget.losDemas.any((m) => _deQuien(m).contains(p.codigo)))
        p,
  ];

  /// Mientras no diga que se queda, se cuenta con que se va: es la respuesta que exige
  /// entregarlos, y más vale saberlo antes de elegir.
  List<PermisoDeEmpresa> get _faltanPorEntregar =>
      _aQuien == null || _meVoy == false ? const [] : _seQuedarianSinNadie;

  String? get _queFalta {
    final faltan = _faltanPorEntregar.length;

    final partes = [
      if (_aQuien == null) 'elegir quién queda a cargo',
      if (faltan == 1) '1 permiso por entregar',
      if (faltan > 1) '$faltan permisos por entregar',
      if (_meVoy == null) 'elegir qué pasa contigo',
    ];

    if (partes.isEmpty) return null;
    if (partes.length == 1) return 'Falta: ${partes.single}.';

    return 'Faltan: ${partes.take(partes.length - 1).join(', ')} y ${partes.last}.';
  }

  void _elegir(MiembroDeEmpresa m) => setState(() {
    if (_aQuien?.identidadId == m.identidadId) return;

    _aQuien = m;

    // LO MARCADO ERA PARA OTRA PERSONA. Se empieza de nuevo: entregar un sueldo se decide
    // por cada quien.
    _entregados.clear();
  });

  Future<void> _reasignar() async {
    final aQuien = _aQuien!;
    final meVoy = _meVoy!;

    setState(() {
      _enviando = true;
      _error = null;
    });

    final r = await widget.repositorio.reasignarAdministracion(
      empresaId: widget.empresaId,
      identidadId: aQuien.identidadId,
      permisos: _entregados,
      meVoy: meVoy,
    );

    if (!mounted) return;

    r.when(
      ok: (_) => Navigator.of(context).pop(
        Reasignacion(aQuien: aQuien, meFui: meVoy),
      ),
      failure: (f) => setState(() {
        _enviando = false;
        _error = f.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final falta = _queFalta;

    return AlertDialog(
      title: const Text('Reasignar la administración'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Para cuando quien administra la empresa se va o cambia. Los tres pasos '
                'se hacen juntos, para que la empresa nunca se quede sin quien la '
                'administre.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_falloAlLeer case final f?)
                _noSePudoLeer(f)
              else if (_tienen == null)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                _Paso(
                  numero: 1,
                  titulo: '¿Quién queda a cargo?',
                  children: _quien(colors),
                ),
                _Paso(
                  numero: 2,
                  titulo: 'Entrégale los permisos protegidos',
                  children: _que(colors),
                ),
                _Paso(
                  numero: 3,
                  titulo:
                      '¿Qué pasa contigo, ${widget.yo.nombreVisible.split(' ').first}?',
                  children: [
                    RisegOpcion(
                      titulo: 'Quitar mi acceso a esta empresa',
                      subtitulo: 'Sales al confirmar. No podrás deshacerlo tú.',
                      marcada: _meVoy == true,
                      alPulsar: () => setState(() => _meVoy = true),
                    ),
                    RisegOpcion(
                      titulo: 'Me quedo también como Maestro',
                      subtitulo: 'Las dos personas administran la empresa.',
                      marcada: _meVoy == false,
                      alPulsar: () => setState(() => _meVoy = false),
                    ),
                  ],
                ),
              ],
              if (_error case final e?)
                RecuadroDeAviso(tono: RisegStatusTone.error, mensaje: e),
              if (_tienen != null && falta != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  falta,
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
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
          key: const Key('reasignar-confirmar'),
          label: 'Reasignar',
          loading: _enviando,
          onPressed: _tienen == null || falta != null ? null : _reasignar,
        ),
      ],
    );
  }

  Widget _noSePudoLeer(String mensaje) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      RecuadroDeAviso(
        tono: RisegStatusTone.error,
        destacado: 'No se pudo leer quién tiene los permisos protegidos.',
        mensaje: mensaje,
      ),
      const SizedBox(height: AppSpacing.sm),
      RisegButton(
        label: 'Intentar de nuevo',
        variant: RisegButtonVariant.secondary,
        onPressed: _leer,
      ),
    ],
  );

  List<Widget> _quien(AppColorScheme colors) => [
    for (final m in widget.losDemas)
      RisegOpcion(
        titulo: m.nombreVisible,
        subtitulo: m.esMaestro
            ? '${m.correo} · hoy ya es Maestro'
            : _aQuien?.identidadId == m.identidadId
            ? '${m.correo} · hoy es Usuario y pasa a Maestro'
            : '${m.correo} · hoy es Usuario',
        marcada: _aQuien?.identidadId == m.identidadId,
        alPulsar: () => _elegir(m),
      ),
    Text(
      widget.losDemas.isEmpty
          ? 'Todavía no hay nadie más con acceso. Primero invita a la persona y espera a '
                'que acepte.'
          : 'Si no está en la lista, primero invítala y espera a que acepte.',
      style: AppTypography.caption.copyWith(color: colors.textMuted),
    ),
  ];

  List<Widget> _que(AppColorScheme colors) {
    if (_mios.isEmpty) {
      return [
        Text(
          'Tú no tienes ninguno, así que aquí no hay nada que entregar.',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ];
    }

    final faltan = _faltanPorEntregar;

    return [
      Text(
        'Sólo puedes entregar los que tú tienes. Márcalos uno por uno.',
        style: AppTypography.caption.copyWith(color: colors.textMuted),
      ),
      const SizedBox(height: AppSpacing.xxs),
      for (final p in _mios)
        RisegCheckbox(
          label: p.nombre,
          value: _yaLoTiene(p) || _entregados.contains(p.codigo),
          enabled: _aQuien != null && !_yaLoTiene(p),
          nota: _yaLoTiene(p) ? 'Ya lo tiene' : null,
          onChanged: (v) => setState(
            () => v ? _entregados.add(p.codigo) : _entregados.remove(p.codigo),
          ),
        ),
      if (faltan.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.xs),
        RecuadroDeAviso(
          tono: RisegStatusTone.warning,
          destacado: faltan.length == 1
              ? 'Falta «${faltan.single.nombre}».'
              // Con más de tres, la lista repetía entera la de arriba.
              : faltan.length > 3
              ? 'Faltan ${faltan.length} permisos por entregar.'
              : 'Faltan ${faltan.map((p) => '«${p.nombre}»').join(', ')}.',
          mensaje: faltan.length == 1
              ? 'Si te vas sin entregarlo, nadie más lo tendría. Márcalo para continuar.'
              : 'Si te vas sin entregarlos, nadie más los tendría. Márcalos para '
                    'continuar.',
        ),
      ],
    ];
  }
}

class _Paso extends StatelessWidget {
  const _Paso({
    required this.numero,
    required this.titulo,
    required this.children,
  });

  final int numero;
  final String titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: colors.accentSoftBg,
            child: Text(
              '$numero',
              style: AppTypography.label.copyWith(color: colors.accentText),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong),
                const SizedBox(height: AppSpacing.xs),
                ...children,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

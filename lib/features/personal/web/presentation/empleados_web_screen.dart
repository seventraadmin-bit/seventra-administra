import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/captura.dart';
import '../modelos/movimientos.dart';
import '../modelos/plantilla.dart';
import 'alta_de_empleado.dart';
import 'piezas_de_personal.dart';

/// **EMPLEADOS** (Personal 6): quién trabaja hoy, dónde, con qué turno y desde cuándo.
///
/// Sólo los activos: quien se fue está en «Bajas», con lo que hacía al salir.
class EmpleadosWebScreen extends StatefulWidget {
  const EmpleadosWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.alAbrir,
    required this.alVerBajas,
    this.captura,
    this.guardia,
    this.alDarDeAlta,
    this.elegir = elegirArchivo,
    this.abrirAlEntrar = false,
    super.key,
  });

  final PersonalRepositorioHttp repositorio;
  final String empresaId;
  final ValueChanged<String> alAbrir;
  final VoidCallback alVerBajas;

  /// PERSONAL 7A — con permiso de administrar Personal aparece «Dar de alta».
  final PermisosDeCaptura? captura;
  final GuardiaDeSalida? guardia;

  /// Tras el alta: el portón abre el expediente nuevo.
  final ValueChanged<AltaHecha>? alDarDeAlta;
  final SelectorDeArchivo elegir;

  /// INICIO 13A — entrar con el formulario de alta ya abierto: lo pide un atajo del Inicio.
  final bool abrirAlEntrar;

  @override
  State<EmpleadosWebScreen> createState() => _EmpleadosState();
}

class _EmpleadosState extends State<EmpleadosWebScreen> {
  ResumenDePlantilla? _resumen;
  Failure? _falloDelResumen;

  List<EmpleadoDeLaLista> _empleados = const [];
  String? _siguiente;
  bool _cargando = true;
  bool _cargandoMas = false;
  Failure? _fallo;
  Failure? _falloDeMas;

  /// Sin permiso de Organización o de Comercial no hay catálogo: el filtro no aparece.
  List<OpcionDeFiltro>? _puestos;
  List<OpcionDeFiltro>? _turnos;

  FiltrosDeEmpleados _filtros = const FiltrosDeEmpleados();
  final _buscar = TextEditingController();
  Timer? _espera;

  /// La lectura vigente: una respuesta vieja no pisa a una nueva.
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _todo();
    if (widget.abrirAlEntrar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _puedeDarDeAlta) _darDeAlta();
      });
    }
  }

  @override
  void didUpdateWidget(EmpleadosWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _filtros = const FiltrosDeEmpleados();
      _buscar.clear();
      _resumen = null;
      _puestos = null;
      _turnos = null;
      _todo();
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  void _todo() {
    _cargarResumen();
    _cargarCatalogos();
    _cargarVacantes();
    _cargar();
  }

  /// PERSONAL 7B — las posiciones contratadas con menos gente de la que pide el cliente.
  /// Si no se pueden leer, la sección no aparece: no es lo principal de esta pantalla.
  List<Vacante> _vacantes = const [];
  bool _todasLasVacantes = false;

  Future<void> _cargarVacantes() async {
    final empresaId = widget.empresaId;
    final leidas = await widget.repositorio.vacantes(empresaId);

    if (!mounted || empresaId != widget.empresaId) return;

    setState(() => _vacantes = leidas.when(ok: (v) => v, failure: (_) => const []));
  }

  Future<void> _cargarResumen() async {
    final empresaId = widget.empresaId;

    setState(() => _falloDelResumen = null);

    final leido = await widget.repositorio.resumen(empresaId);

    if (!mounted || empresaId != widget.empresaId) return;

    setState(() => leido.when(ok: (r) => _resumen = r, failure: (f) => _falloDelResumen = f));
  }

  Future<void> _cargarCatalogos() async {
    final empresaId = widget.empresaId;
    final (puestos, turnos) = await (
      widget.repositorio.puestos(empresaId),
      widget.repositorio.turnos(empresaId),
    ).wait;

    if (!mounted || empresaId != widget.empresaId) return;

    setState(() {
      _puestos = puestos.when(ok: (p) => p, failure: (_) => null);
      _turnos = turnos.when(ok: (t) => t, failure: (_) => null);
    });
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _fallo = null;
      _falloDeMas = null;
    });

    final pagina = await widget.repositorio.empleados(widget.empresaId, filtros: _filtros);

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      pagina.when(
        ok: (p) {
          _empleados = p.empleados;
          _siguiente = p.siguiente;
        },
        failure: (f) {
          _empleados = const [];
          _siguiente = null;
          _fallo = f;
        },
      );
    });
  }

  Future<void> _cargarMas() async {
    final lectura = _lectura;

    setState(() {
      _cargandoMas = true;
      _falloDeMas = null;
    });

    final pagina = await widget.repositorio.empleados(
      widget.empresaId,
      filtros: _filtros,
      cursor: _siguiente,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargandoMas = false;
      pagina.when(
        ok: (p) {
          _empleados = [..._empleados, ...p.empleados];
          _siguiente = p.siguiente;
        },
        failure: (f) => _falloDeMas = f,
      );
    });
  }

  void _filtrar(FiltrosDeEmpleados filtros) {
    setState(() => _filtros = filtros);
    _cargar();
  }

  void _alEscribir(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), () {
      final texto = _buscar.text.trim();

      _filtrar(_filtros.con(texto: () => texto.isEmpty ? null : texto));
    });
  }

  void _quitarFiltros() {
    _buscar.clear();
    _filtrar(const FiltrosDeEmpleados());
  }

  DiaDeNegocio get _hoy => _resumen?.hoy ?? DiaDeNegocio.hoy();

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          _portada(),
          if (_vacantes.isNotEmpty) _sinCubrir(),
          _barra(),
          _lista(),
        ],
      ),
    ),
  );

  Widget _portada() {
    final r = _resumen;

    if (r == null) {
      return PortadaAzul(
        key: const Key('empleados-portada'),
        child: SizedBox(
          height: 150,
          child: Center(
            child: switch (_falloDelResumen) {
              final f? => Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.sm,
                children: [
                  TextoClaro('No se pudo leer la plantilla. ${MensajesHumanos.deEmpresa(f)}'),
                  BotonDePortada(texto: 'Intentar de nuevo', alPulsar: _cargarResumen),
                ],
              ),
              null => const CircularProgressIndicator(color: Colors.white),
            },
          ),
        ),
      );
    }

    final porcentaje = r.porcentajeAsignado;

    final izquierda = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RotuloClaro('Plantilla activa'),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            cuantos(r.activos, 'persona', 'personas'),
            key: const Key('empleados-activos'),
            style: AppTypography.heading1.copyWith(
              fontSize: 50,
              color: Colors.white,
              letterSpacing: -1,
            ),
          ),
        ),
        TextoClaro('trabajando hoy · ${diaConSemana(r.hoy)}'),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            if (r.activos > 0)
              PildoraClara(
                '${cuantos(r.asignados, 'asignada', 'asignadas')}'
                '${porcentaje == null ? '' : ' · $porcentaje %'}',
                icono: Icons.check_circle_outline,
              ),
            if (r.sinAsignar > 0)
              PildoraClara(
                '${r.sinAsignar} sin asignar',
                icono: Icons.warning_amber_outlined,
                buena: false,
              ),
          ],
        ),
        if (_puedeDarDeAlta) ...[
          const SizedBox(height: AppSpacing.lg),
          BotonDePortada(
            key: const Key('empleados-dar-de-alta'),
            texto: 'Dar de alta',
            icono: Icons.person_add_alt_1_outlined,
            alPulsar: _darDeAlta,
          ),
        ],
      ],
    );

    String enLugares(ConteoDePlantilla c, String uno, String varios) => [
      'en ${cuantos(c.lugares, uno, varios)}',
      if (c.activos > 0 && c.asignados == c.activos)
        c.activos == 1 ? 'asignada' : 'todas asignadas'
      else
        cuantos(c.asignados, 'asignada', 'asignadas'),
    ].join(' · ');

    final entraron = r.entradas.map((e) => _nombreCorto(e.nombre)).toList();

    final vidrios = Column(
      spacing: AppSpacing.sm,
      children: [
        Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: Vidrio(
                'Operativa',
                valor: '${r.operativa.activos}',
                nota: enLugares(r.operativa, 'servicio', 'servicios'),
                grande: true,
              ),
            ),
            Expanded(
              child: Vidrio(
                'Administrativa',
                valor: '${r.administrativa.activos}',
                nota: enLugares(r.administrativa, 'sucursal', 'sucursales'),
                grande: true,
              ),
            ),
          ],
        ),
        Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: Vidrio(
                'Entraron este mes',
                valor: '${r.entraronEsteMes}',
                nota: switch (entraron.length) {
                  0 => 'nadie todavía',
                  1 => entraron.single,
                  _ when r.entraronEsteMes > entraron.length =>
                    '${entraron.join(', ')} y más',
                  _ =>
                    '${entraron.sublist(0, entraron.length - 1).join(', ')} y ${entraron.last}',
                },
                grande: true,
              ),
            ),
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  key: const Key('empleados-ver-bajas'),
                  onTap: widget.alVerBajas,
                  child: Vidrio(
                    'Bajas este mes',
                    valor: '${r.bajasEsteMes}',
                    nota: 'ver en Bajas →',
                    grande: true,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );

    return PortadaAzul(
      key: const Key('empleados-portada'),
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth < 860
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.lg,
                children: [izquierda, vidrios],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                spacing: AppSpacing.xxl,
                children: [Expanded(child: izquierda), Expanded(child: vidrios)],
              ),
      ),
    );
  }

  bool get _puedeDarDeAlta =>
      widget.guardia != null && (widget.captura?.administra ?? false);

  Future<void> _darDeAlta() async {
    final hecha = await mostrarAltaDeEmpleado(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      guardia: widget.guardia!,
      permisos: widget.captura!,
      elegir: widget.elegir,
    );

    if (hecha == null || !mounted) return;

    if (widget.alDarDeAlta case final abrir?) {
      abrir(hecha);
    } else {
      _todo();
    }
  }

  /// «Héctor Navarro»: el primer nombre y el primer apellido. Con dos palabras, las dos.
  static String _nombreCorto(String completo) {
    final p = completo.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();

    return switch (p.length) {
      <= 2 => p.join(' '),
      3 => '${p[0]} ${p[1]}',
      _ => '${p[0]} ${p[p.length - 2]}',
    };
  }

  Widget _barra() {
    RisegSelect<T?> filtro<T extends Object>(
      String llave,
      String etiqueta,
      String todos,
      T? elegido,
      List<(T, String)> entre,
      ValueChanged<T?> alElegir,
    ) => RisegSelect<T?>(
      key: Key('empleados-filtro-$llave'),
      label: etiqueta,
      value: elegido,
      items: [
        RisegSelectItem(value: null, label: todos),
        for (final (valor, nombre) in entre) RisegSelectItem(value: valor, label: nombre),
      ],
      onChanged: alElegir,
    );

    final contados = _filtros.hayAlguno || _siguiente != null
        ? '${_empleados.length}${_siguiente != null ? '+' : ''}'
        : '${_empleados.length}';

    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        SizedBox(
          width: 300,
          child: RisegSearchField(
            key: const Key('empleados-buscar'),
            hint: 'Buscar por nombre o número',
            controller: _buscar,
            onChanged: _alEscribir,
          ),
        ),
        if (_puestos case final puestos? when puestos.isNotEmpty)
          SizedBox(
            width: 200,
            child: filtro<String>(
              'puesto',
              'Puesto',
              'Todos',
              _filtros.puestoId,
              [for (final p in puestos) (p.id, p.nombre)],
              (v) => _filtrar(_filtros.con(puestoId: () => v)),
            ),
          ),
        SizedBox(
          width: 180,
          child: filtro<String>(
            'asignacion',
            'Asignación',
            'Todas',
            _filtros.asignacion,
            const [('assigned', 'Asignados'), ('unassigned', 'Sin asignar')],
            (v) => _filtrar(_filtros.con(asignacion: () => v)),
          ),
        ),
        if (_turnos case final turnos? when turnos.isNotEmpty)
          SizedBox(
            width: 200,
            child: filtro<String>(
              'turno',
              'Turno',
              'Todos',
              _filtros.turnoId,
              [for (final t in turnos) (t.id, t.nombre)],
              (v) => _filtrar(_filtros.con(turnoId: () => v)),
            ),
          ),
        SizedBox(
          width: 190,
          child: filtro<Plantilla>(
            'plantilla',
            'Plantilla',
            'Todas',
            _filtros.plantilla,
            const [
              (Plantilla.operativa, 'Operativa'),
              (Plantilla.administrativa, 'Administrativa'),
              (Plantilla.desconocida, 'Sin plantilla'),
            ],
            (v) => _filtrar(_filtros.con(plantilla: () => v)),
          ),
        ),
        if (!_cargando && _fallo == null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              '$contados ${_empleados.length == 1 && _siguiente == null ? 'persona' : 'personas'}',
              key: const Key('empleados-cuantos'),
              style: AppTypography.body.copyWith(color: context.colors.textMuted),
            ),
          ),
      ],
    );
  }

  /// «Posiciones sin cubrir»: cuántas faltan, dónde y desde cuándo, con a quién ponerle.
  Widget _sinCubrir() {
    final colors = context.colors;
    final faltan = _vacantes.fold(0, (s, v) => s + v.faltan);
    final sinAsignar = _resumen?.sinAsignar ?? 0;
    final visibles = _todasLasVacantes ? _vacantes : _vacantes.take(5).toList();

    return RisegTarjeta(
      key: const Key('empleados-sin-cubrir'),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Row(
            spacing: AppSpacing.md,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                decoration: BoxDecoration(color: colors.warningBg, borderRadius: AppRadius.mdRadius),
                child: Text(
                  cuantos(faltan, 'vacante', 'vacantes'),
                  key: const Key('empleados-vacantes'),
                  style: AppTypography.heading2.copyWith(color: colors.warning),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Posiciones sin cubrir', style: AppTypography.heading3),
                    Text(
                      'Lo que el cliente contrató y hoy no tiene a nadie. '
                      '${sinAsignar > 0 ? 'Tienes ${cuantos(sinAsignar, 'persona', 'personas')} sin asignar.' : ''}',
                      style: AppTypography.body.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              if (sinAsignar > 0)
                RisegButton(
                  key: const Key('empleados-ver-sin-asignar'),
                  label: 'Ver a los sin asignar',
                  variant: RisegButtonVariant.secondary,
                  onPressed: () => _filtrar(_filtros.con(asignacion: () => 'unassigned')),
                ),
            ],
          ),
          for (final (i, v) in visibles.indexed) ...[
            if (i > 0) Divider(height: 1, color: colors.borderSubtle),
            Row(
              key: Key('vacante-${v.lineaId}'),
              spacing: AppSpacing.md,
              children: [
                Icon(Icons.shield_outlined, color: colors.warning),
                Expanded(
                  flex: 3,
                  child: ArribaYAbajo(
                    [v.servicio, if (v.cliente case final c?) c].join(' · '),
                    [v.puesto ?? v.linea, if (v.turno case final t?) t].join(' · '),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: ArribaYAbajo(
                    'Faltan ${v.faltan} de ${v.plazas}',
                    'desde el ${fechaDeNegocioCorta(v.desde)} · '
                        '${cuantos(_hoy.diasDesde(v.desde), 'día', 'días')}',
                  ),
                ),
                if (sinAsignar > 0)
                  TextButton(
                    key: Key('vacante-asignar-${v.lineaId}'),
                    onPressed: () => _filtrar(_filtros.con(asignacion: () => 'unassigned')),
                    child: const Text('Asignar a alguien'),
                  ),
                if (_puedeDarDeAlta)
                  TextButton(
                    key: Key('vacante-dar-de-alta-${v.lineaId}'),
                    onPressed: _darDeAlta,
                    child: const Text('Dar de alta'),
                  ),
              ],
            ),
          ],
          if (_vacantes.length > visibles.length)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('vacantes-ver-todas'),
                onPressed: () => setState(() => _todasLasVacantes = true),
                child: Text('Ver las ${_vacantes.length}'),
              ),
            ),
          Text(
            '«Asignar a alguien» te enseña a los sin asignar: abre su expediente y usa '
            '«Asignar».',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _lista() {
    final colors = context.colors;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_fallo case final f?)
            RisegEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudieron leer los empleados',
              message: MensajesHumanos.deEmpresa(f),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          else
            RisegTableBase<EmpleadoDeLaLista>(
              loading: _cargando,
              rows: _empleados,
              hoverColor: colors.accentSoftBg,
              rowVerticalPadding: AppSpacing.sm,
              conLineas: true,
              onRowTap: (e) => widget.alAbrir(e.id),
              emptyState: _vacio(),
              columns: _columnas(),
            ),
          if (_falloDeMas case final f?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'No se pudieron traer más. ${MensajesHumanos.deEmpresa(f)}',
                style: AppTypography.caption.copyWith(color: colors.error),
              ),
            ),
          if (_siguiente != null && !_cargando)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Center(
                child: RisegButton(
                  key: const Key('empleados-cargar-mas'),
                  label: 'Cargar más',
                  variant: RisegButtonVariant.secondary,
                  loading: _cargandoMas,
                  onPressed: _cargarMas,
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<RisegColumn<EmpleadoDeLaLista>> _columnas() => [
    RisegColumn(
      label: '',
      width: 58,
      cellBuilder: (e) => FotoDeEmpleado(
        key: ValueKey('foto-${e.id}'),
        repositorio: widget.repositorio,
        empresaId: widget.empresaId,
        empleadoId: e.id,
        nombre: e.nombreCompleto,
        fotoId: e.fotoId,
      ),
    ),
    RisegColumn(
      label: 'NOMBRE',
      cellBuilder: (e) => NombreYNumero(e.nombreCompleto, e.numero),
    ),
    RisegColumn(
      label: 'PUESTO',
      width: 190,
      cellBuilder: (e) => switch (e.puesto) {
        final p? => Etiqueta(p),
        null => const Text('—'),
      },
    ),
    const RisegColumn(label: 'DÓNDE TRABAJA', width: 210, cellBuilder: dondeTrabajaEnLista),
    RisegColumn(
      label: 'TURNO',
      width: 150,
      cellBuilder: (e) => Text(e.turno ?? '—', maxLines: 2, overflow: TextOverflow.ellipsis),
    ),
    RisegColumn(
      label: 'INGRESÓ',
      width: 110,
      cellBuilder: (e) => Text(switch (e.ingreso) {
        final d? => fechaDeNegocioCorta(d),
        null => '—',
      }),
    ),
    RisegColumn(
      label: 'ANTIGÜEDAD',
      width: 140,
      cellBuilder: (e) => Text(switch (e.ingreso) {
        final d? => antiguedad(d, _hoy),
        null => '—',
      }),
    ),
  ];

  Widget _vacio() {
    if (_filtros.hayAlguno) {
      return RisegEmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: 'Nadie con esos filtros',
        message: 'Puedes ver a toda la plantilla.',
        primaryAction: RisegButton(
          key: const Key('empleados-quitar-filtros'),
          label: 'Quitar los filtros',
          variant: RisegButtonVariant.secondary,
          onPressed: _quitarFiltros,
        ),
      );
    }

    return RisegEmptyState(
      icon: Icons.people_outline,
      title: 'Todavía no hay empleados',
      message: 'Cuando des de alta a tu gente, aquí verás quién trabaja hoy, '
          'dónde y desde cuándo.',
      primaryAction: _puedeDarDeAlta
          ? RisegButton(
              key: const Key('empleados-vacio-dar-de-alta'),
              label: 'Dar de alta al primero',
              onPressed: _darDeAlta,
            )
          : null,
    );
  }
}

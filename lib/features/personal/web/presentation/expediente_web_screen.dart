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
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/captura.dart';
import '../modelos/movimientos.dart';
import '../modelos/plantilla.dart';
import '../modelos/tiempo_extra.dart';
import 'alta_de_empleado.dart';
import 'dialogos_del_expediente.dart';
import 'movimientos_del_expediente.dart';
import 'piezas_de_captura.dart';
import 'piezas_de_personal.dart';

/// Lo que quien mira puede ver aparte de `personal.read`.
typedef PermisosDelExpediente = ({bool protegidos, bool sueldo});

/// **EXPEDIENTE** (Personal 6): todo de una persona en una pantalla. Azul si trabaja aquí;
/// **gris** si ya se fue, con su baja y los antecedentes que conviene revisar.
///
/// **Personal 7A** le agrega la captura: corregir datos, domicilio, banco, documentos,
/// evaluaciones y la foto, cada uno con su permiso. Sin [captura] ni [guardia], sólo lee.
///
/// **Personal 7B** le agrega mover: cambiar de servicio, retirar del servicio, cambiar el
/// sueldo ([cambiaSueldo]), dar de baja, reingresar y generar la ficha técnica.
class ExpedienteWebScreen extends StatefulWidget {
  const ExpedienteWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.empleadoId,
    required this.permisos,
    required this.volverA,
    required this.alVolver,
    required this.alConocerElNombre,
    this.abrir = abrirArchivo,
    this.captura,
    this.guardia,
    this.elegir = elegirArchivo,
    this.recienDadoDeAlta,
    this.cambiaSueldo = false,
    this.alAbrirTiempoExtra,
    this.veDescuentos = false,
    this.bienesEnLaBaja,
    this.uniformeEnLaBaja,
    super.key,
  });

  /// PERSONAL 7C — abrir el tiempo extra de una falta cubierta. Nulo: el folio, sin enlace.
  final ValueChanged<String>? alAbrirTiempoExtra;

  /// PERSONAL 7A — lo que quien mira puede capturar. Nulo: sólo consulta.
  final PermisosDeCaptura? captura;

  /// PERSONAL 7B — `personal.sueldo.cambiar`. Aparte de ver el sueldo.
  final bool cambiaSueldo;

  /// NÓMINA 8D — `descuentos.ver`: al dar de baja, se pregunta qué pasa con lo que debe.
  final bool veDescuentos;

  /// ACTIVOS 9C — si puede mover activos: al dar de baja se resuelve lo que tiene a cargo.
  final PermisosDeBienesEnLaBaja? bienesEnLaBaja;

  /// COMPRAS E INVENTARIO 10B — si puede recibir uniforme: al dar de baja se recibe lo que tiene.
  final PermisosDeUniformeEnLaBaja? uniformeEnLaBaja;

  /// Donde se registran las ventanas de captura. Sin él, no se captura.
  final GuardiaDeSalida? guardia;

  final SelectorDeArchivo elegir;

  /// Si se acaba de dar de alta aquí mismo: el aviso verde de arriba.
  final AltaHecha? recienDadoDeAlta;

  final PersonalRepositorioHttp repositorio;
  final String empresaId;
  final String empleadoId;
  final PermisosDelExpediente permisos;

  /// «Empleados» o «Bajas»: de dónde se llegó.
  final String volverA;
  final VoidCallback alVolver;
  final void Function(String id, String nombre) alConocerElNombre;
  final AbridorDeArchivo abrir;

  @override
  State<ExpedienteWebScreen> createState() => _ExpedienteState();
}

class _ExpedienteState extends State<ExpedienteWebScreen> {
  EmpleadoDeLaLista? _empleado;
  Failure? _fallo;

  // CADA BLOQUE, APARTE. Nulo: se está leyendo.
  Result<DatosDeLaPersona>? _persona;
  Result<List<PeriodoLaboral>>? _trayectoria;
  Result<List<Antecedente>>? _antecedentes;
  Result<List<DocumentoDelEmpleado>>? _documentos;
  Map<String, String> _tipos = const {};
  Result<List<FichaEmitida>>? _fichas;
  Result<List<TramoDeSueldo>>? _sueldos;
  Result<List<Evaluacion>>? _evaluaciones;
  Result<DatosBancarios>? _banco;
  Result<List<DestinoDelHistorial>>? _destinos;

  /// PERSONAL 7C — los tiempos extra en los que faltó.
  Result<PaginaDeTiemposExtra>? _faltas;

  List<TipoDeDocumento> _listaDeTipos = const [];

  bool _todosLosDocumentos = false;
  String? _abriendo;

  /// El aviso verde del alta, hasta que se cierra.
  bool _sinAvisoDeAlta = false;

  bool _subiendoFoto = false;

  final _hoy = DiaDeNegocio.hoy();

  String get _e => widget.empresaId;
  String get _id => widget.empleadoId;
  PersonalRepositorioHttp get _r => widget.repositorio;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);

    final leido = await _r.empleado(_e, _id);

    if (!mounted) return;

    switch (leido) {
      case Ok(:final value):
        setState(() => _empleado = value);
        widget.alConocerElNombre(_id, value.nombreCompleto);
        _cargarBloques(value);
      case Err(:final failure):
        setState(() => _fallo = failure);
    }
  }

  void _cargarBloques(EmpleadoDeLaLista e) {
    void cuando<T>(Future<Result<T>> lectura, void Function(Result<T>) guardar) {
      lectura.then((r) {
        if (mounted) setState(() => guardar(r));
      });
    }

    cuando(_r.persona(_e, e.personaId), (r) => _persona = r);
    cuando(_r.trayectoria(_e, _id), (r) => _trayectoria = r);
    cuando(_r.destinos(_e, _id), (r) => _destinos = r);
    cuando(_r.antecedentes(_e, _id), (r) => _antecedentes = r);
    cuando(_r.documentos(_e, _id), (r) => _documentos = r);
    cuando(_r.tiposDeDocumento(_e), (r) {
      _tipos = r.when(ok: (t) => {for (final x in t) x.codigo: x.nombre}, failure: (_) => {});
      _listaDeTipos = r.when(
        ok: (t) => [...t]..sort((a, b) => a.orden.compareTo(b.orden)),
        failure: (_) => const [],
      );
    });
    cuando(_r.fichas(_e, _id), (r) => _fichas = r);
    cuando(
      _r.tiemposExtra.lista(_e, ausenteId: _id, estado: EstadoDeTiempoExtra.registrado),
      (r) => _faltas = r,
    );
    if (widget.permisos.sueldo) cuando(_r.sueldos(_e, _id), (r) => _sueldos = r);
    if (widget.permisos.protegidos) {
      cuando(_r.evaluaciones(_e, _id), (r) => _evaluaciones = r);
      cuando(_r.banco(_e, _id), (r) => _banco = r);
    }
  }

  // =========================================================================
  // Capturar (Personal 7A)
  // =========================================================================

  PermisosDeCaptura? get _captura => widget.guardia == null ? null : widget.captura;

  bool get _administra => _captura?.administra ?? false;
  bool get _administraProtegidos => _captura?.administraProtegidos ?? false;

  DondeCaptura _donde(EmpleadoDeLaLista e) => (
    repositorio: _r,
    empresaId: _e,
    guardia: widget.guardia!,
    empleadoId: e.id,
    personaId: e.personaId,
    nombre: e.nombreCompleto,
    rotulo: ['No. ${e.numero}', if (e.puesto case final p?) p].join(' · '),
  );

  /// Lo que cambió se vuelve a leer entero: es una persona, no una lista.
  Future<void> _trasCapturar(Future<bool?> ventana) async {
    if (await ventana != true || !mounted) return;

    setState(() {
      _persona = null;
      _trayectoria = null;
      _destinos = null;
      _antecedentes = null;
      _documentos = null;
      _fichas = null;
      _sueldos = null;
      _evaluaciones = null;
      _banco = null;
      _faltas = null;
    });
    await _cargar();
  }

  Future<void> _subirFoto(EmpleadoDeLaLista e) async {
    final f = await widget.elegir(const ['jpg', 'jpeg', 'png']);

    if (f == null || !mounted) return;

    setState(() => _subiendoFoto = true);

    final r = await _r.subirFoto(_e, e.id, nombre: f.nombre, bytes: f.bytes);

    if (!mounted) return;

    setState(() => _subiendoFoto = false);

    switch (r) {
      case Ok():
        await _trasCapturar(Future.value(true));
      case Err(:final failure):
        RisegFeedback.showError(
          context,
          'No se pudo guardar la foto. ${MensajesHumanos.deMutacion(failure)}',
        );
    }
  }

  void _adjuntar(EmpleadoDeLaLista e) => _trasCapturar(
    mostrarAdjuntarDocumento(
      context,
      donde: _donde(e),
      tipos: _listaDeTipos,
      vigentes: _documentos?.when(ok: (d) => d, failure: (_) => null) ?? const [],
      elegir: widget.elegir,
    ),
  );

  void _evaluar(EmpleadoDeLaLista e, TipoDeEvaluacion tipo) => _trasCapturar(
    mostrarEvaluacion(context, donde: _donde(e), tipo: tipo, elegir: widget.elegir),
  );

  void _domicilioNuevo(EmpleadoDeLaLista e) => _trasCapturar(
    mostrarDomicilio(
      context,
      donde: _donde(e),
      actual: _persona?.when(ok: (p) => p.domicilio, failure: (_) => null),
    ),
  );

  // =========================================================================
  // Mover (Personal 7B)
  // =========================================================================

  /// El destino que tiene abierto, si se sabe.
  DestinoDelHistorial? get _destinoAbierto => _destinos
      ?.when(ok: (d) => d.where((x) => x.estaAbierto).firstOrNull, failure: (_) => null);

  DondeEsta _dondeEsta(EmpleadoDeLaLista e) => (
    lugar: e.dondeTrabaja,
    desde:
        _destinoAbierto?.desde ??
        _persona?.when(ok: (p) => p.asignacionDesde, failure: (_) => null),
  );

  TramoDeSueldo? get _sueldoDeHoy =>
      _sueldos?.when(ok: (t) => TramoDeSueldo.vigente(t, _hoy), failure: (_) => null);

  void _cambiarDeServicio(EmpleadoDeLaLista e) => _trasCapturar(
    mostrarCambiarDeServicio(
      context,
      donde: _donde(e),
      actual: e.estaAsignado ? _dondeEsta(e) : (lugar: null, desde: _destinoAbierto?.desde),
      veSueldo: _captura?.sueldo ?? false,
      // SIN PERMISO DE CAMBIAR SUELDOS, mover conserva el que tiene (dueño, 17-dic-2026).
      poneSueldo: widget.cambiaSueldo && widget.permisos.sueldo,
      sueldoActual: _sueldoDeHoy,
    ),
  );

  void _retirar(EmpleadoDeLaLista e) =>
      _trasCapturar(mostrarRetirar(context, donde: _donde(e), actual: _dondeEsta(e)));

  void _cambiarSueldo(EmpleadoDeLaLista e) =>
      _trasCapturar(mostrarCambiarSueldo(context, donde: _donde(e), actual: _sueldoDeHoy));

  /// Sólo quien cambia sueldos, y sólo un tramo vigente o programado que el servidor nombró.
  bool _puedeCorregir(TramoDeSueldo? t) =>
      widget.cambiaSueldo &&
      widget.permisos.sueldo &&
      t != null &&
      t.valido &&
      t.id != null &&
      (t.hasta == null || t.hasta!.diasDesde(_hoy) >= 0);

  void _anularSueldo(EmpleadoDeLaLista e, TramoDeSueldo t) =>
      _trasCapturar(mostrarAnularSueldo(context, donde: _donde(e), tramo: t));

  void _darDeBaja(EmpleadoDeLaLista e) => _trasCapturar(
    mostrarDarDeBaja(
      context,
      donde: _donde(e),
      actual: _dondeEsta(e),
      ingreso: e.ingreso,
      veDescuentos: widget.veDescuentos,
      bienes: widget.bienesEnLaBaja,
      uniforme: widget.uniformeEnLaBaja,
    ),
  );

  void _reingresar(EmpleadoDeLaLista e) => _trasCapturar(
    mostrarReingresar(
      context,
      donde: _donde(e),
      numero: e.numero,
      antecedentes: _antecedentes?.when(ok: (a) => a, failure: (_) => null) ?? const [],
      veSueldo: _captura?.sueldo ?? false,
    ),
  );

  void _generarFicha(EmpleadoDeLaLista e) => _trasCapturar(
    mostrarFichaTecnica(
      context,
      donde: _donde(e),
      protegidos: widget.permisos.protegidos,
      abrir: widget.abrir,
    ),
  );

  /// Los botones de la portada: lo que se le hace a la persona entera.
  Widget? _accionesDeLaPortada(EmpleadoDeLaLista e) {
    if (!_administra) return null;

    final claro = AppTypography.bodyStrong.copyWith(color: Colors.white);
    final borde = BorderSide(color: Colors.white.withValues(alpha: 0.45));

    ButtonStyle estilo({Color? fondo}) => OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      // EL TEMA PINTA EL ÍCONO DE AZUL: sobre la portada azul casi no se veía.
      iconColor: Colors.white,
      backgroundColor: fondo,
      side: fondo == null ? borde : BorderSide.none,
      textStyle: claro,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
    );

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: e.estaActivo
          ? [
              OutlinedButton.icon(
                key: const Key('expediente-generar-ficha'),
                style: estilo(),
                onPressed: () => _generarFicha(e),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Generar ficha técnica'),
              ),
              OutlinedButton.icon(
                key: const Key('expediente-dar-de-baja'),
                style: estilo(fondo: context.colors.error),
                onPressed: () => _darDeBaja(e),
                icon: const Icon(Icons.person_remove_outlined, size: 18),
                label: const Text('Dar de baja'),
              ),
            ]
          : [
              OutlinedButton.icon(
                key: const Key('expediente-reingresar'),
                style: estilo(fondo: AppColors.verdeMarcaSobreTinta.withValues(alpha: 0.35)),
                onPressed: () => _reingresar(e),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text('Reingresar'),
              ),
            ],
    );
  }

  /// Lo que le falta a su expediente, en orden. Vacío mientras no se sepa.
  List<({String nombre, bool hecho, VoidCallback? capturar})> _paraCompletar(
    EmpleadoDeLaLista e,
  ) {
    final persona = _persona?.when(ok: (p) => p, failure: (_) => null);
    final documentos = _documentos?.when(ok: (d) => d, failure: (_) => null);

    if (persona == null || documentos == null) return const [];

    bool tiene(String tipo) => documentos.any((d) => d.tipo == tipo && d.vigente);
    final evaluaciones = widget.permisos.protegidos
        ? _evaluaciones?.when(ok: (x) => x, failure: (_) => null)
        : null;

    return [
      (nombre: 'Datos personales', hecho: true, capturar: null),
      (nombre: 'Foto', hecho: e.fotoId != null, capturar: () => _subirFoto(e)),
      (
        nombre: 'INE y comprobante de domicilio',
        hecho: tiene('ine') && tiene('comprobante_domicilio'),
        capturar: () => _adjuntar(e),
      ),
      (nombre: 'Domicilio', hecho: persona.domicilio != null, capturar: () => _domicilioNuevo(e)),
      if (evaluaciones != null)
        for (final t in TipoDeEvaluacion.values)
          (
            nombre: t.nombre,
            hecho: evaluaciones.any((x) => x.tipo == t.codigo && x.activa),
            capturar: _administraProtegidos ? () => _evaluar(e, t) : null,
          ),
    ];
  }

  Widget? _avisosDelAlta() {
    final alta = widget.recienDadoDeAlta;

    if (alta == null || _sinAvisoDeAlta) return null;

    final primerNombre = alta.nombre.split(' ').first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        AvisoVerde(
          key: const Key('expediente-recien-dado-de-alta'),
          titulo: '$primerNombre ya es el No. ${alta.numero}',
          detalle: alta.sinGuardar.isEmpty
              ? 'Quedó dado de alta. Lo que falte de su expediente lo capturas aquí abajo.'
              : 'Quedó dado de alta.',
          alCerrar: () => setState(() => _sinAvisoDeAlta = true),
        ),
        if (alta.sinGuardar.isNotEmpty)
          AvisoDeDinero(
            key: const Key('expediente-alta-sin-guardar'),
            tono: TonoDelAviso.ambar,
            titulo: 'No se pudo guardar: ${alta.sinGuardar.join(', ')}',
            detalle: 'El empleado ya existe. Vuelve a subirlo desde aquí.',
          ),
        if (alta.parecidos.isNotEmpty)
          AvisoDeDinero(
            key: const Key('expediente-alta-parecidos'),
            tono: TonoDelAviso.ambar,
            titulo: 'Hay alguien con el mismo nombre y fecha de nacimiento',
            detalle:
                '${alta.parecidos.map((p) => p.nombre).join(', ')}. Pueden ser dos personas '
                'distintas: sólo te avisamos.',
          ),
      ],
    );
  }

  Future<void> _abrirArchivo(String clave, Future<Result<ArchivoParaAbrir>> lectura) async {
    setState(() => _abriendo = clave);

    final leido = await lectura;

    if (!mounted) return;
    setState(() => _abriendo = null);

    leido.when(
      ok: widget.abrir,
      failure: (f) => RisegFeedback.showError(
        context,
        'No se pudo abrir el archivo. ${MensajesHumanos.deEmpresa(f)}',
      ),
    );
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_empleado, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.person_off_outlined,
        title: 'No se pudo abrir el expediente',
        message: f is ApiHttpFailure && f.statusCode == 404
            ? 'Esa persona no está en esta empresa.'
            : MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(
          label: 'Volver a ${widget.volverA}',
          onPressed: widget.alVolver,
        ),
      ),
      (final e?, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('expediente-volver'),
                onPressed: widget.alVolver,
                icon: const Icon(Icons.chevron_left, size: 20),
                label: Text(widget.volverA),
              ),
            ),
            if (_avisosDelAlta() case final a?) a,
            _portada(e),
            if (!e.estaActivo)
              if (_aviso() case final a?) a,
            _cuerpo(e),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  PeriodoLaboral? get _abierto => _trayectoria
      ?.when(ok: (t) => t.where((p) => p.estaAbierto).firstOrNull, failure: (_) => null);

  PeriodoLaboral? get _ultimo =>
      _trayectoria?.when(ok: (t) => t.firstOrNull, failure: (_) => null);

  Widget _portada(EmpleadoDeLaLista e) {
    final deBaja = !e.estaActivo;
    final desde = _persona?.when(ok: (p) => p.asignacionDesde, failure: (_) => null);
    final ultimo = _ultimo;

    final textos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RotuloClaro(['No. ${e.numero}', if (e.puesto case final p?) p].join(' · ')),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            e.nombreCompleto,
            key: const Key('expediente-nombre'),
            style: AppTypography.heading1.copyWith(
              fontSize: 40,
              color: Colors.white,
              letterSpacing: -0.8,
            ),
          ),
        ),
        TextoClaro(
          deBaja
              ? switch (e.ultimaBaja) {
                  final d? => 'Ya no trabaja aquí desde el ${_enPalabras(d)}',
                  null => 'Ya no trabaja aquí',
                }
              : [
                  e.dondeTrabaja ?? 'Sin asignar',
                  if (e.turno case final t?) t,
                  if (desde case final d?) 'desde el ${_enPalabras(d)}',
                ].join(' · '),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (deBaja)
              const PildoraClara('De baja', icono: Icons.person_off_outlined, buena: false)
            else
              const PildoraClara('Activo', icono: Icons.check_circle_outline),
            TextoClaro(switch ((deBaja, e.ingreso, ultimo)) {
              (false, final i?, _) =>
                'Ingresó el ${fechaDeNegocioCorta(i)} · ${antiguedad(i, _hoy)}',
              (true, _, final u?) when u.salida != null =>
                'Trabajó del ${fechaDeNegocioCorta(u.ingreso)} al '
                    '${fechaDeNegocioCorta(u.salida!)} · ${duracion(u.ingreso, u.salida!)}',
              _ => '',
            }),
          ],
        ),
        if (_accionesDeLaPortada(e) case final a?) ...[
          const SizedBox(height: AppSpacing.md),
          a,
        ],
      ],
    );

    final foto = FotoDeEmpleado(
      repositorio: _r,
      empresaId: _e,
      empleadoId: e.id,
      nombre: e.nombreCompleto,
      fotoId: e.fotoId,
      lado: 120,
      borde: Colors.white.withValues(alpha: 0.25),
    );

    final abierto = _abierto;

    // PERSONAL 7A — mientras le falte algo, en lugar del aniversario va cuánto lleva.
    final completar = _administra && !deBaja ? _paraCompletar(e) : const [];
    final hechas = completar.where((x) => x.hecho).length;

    final vidrios = deBaja || e.ingreso == null
        ? null
        : SizedBox(
            width: 250,
            child: Column(
              spacing: AppSpacing.sm,
              children: [
                if (completar.isNotEmpty && hechas < completar.length)
                  Vidrio(
                    'Su expediente va en',
                    key: const Key('expediente-va-en'),
                    valor: '$hechas de ${completar.length}',
                    nota: 'lo que falta está abajo',
                    grande: true,
                  )
                else
                  Vidrio(
                    'Próximo aniversario',
                    valor: diaEnPalabras(proximoAniversario(e.ingreso!, _hoy)),
                    nota: 'faltan ${tiempoEntre(_hoy, proximoAniversario(e.ingreso!, _hoy))}',
                    grande: true,
                  ),
                Vidrio(
                  'Días laborados',
                  valor: abierto == null ? '…' : '${abierto.dias}',
                  nota: 'en este periodo',
                  grande: true,
                ),
              ],
            ),
          );

    return PortadaDePersona(
      key: Key(deBaja ? 'expediente-portada-baja' : 'expediente-portada'),
      deBaja: deBaja,
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth < 760
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.md,
                children: [foto, textos, if (vidrios case final v?) v],
              )
            : Row(
                spacing: AppSpacing.xl,
                children: [foto, Expanded(child: textos), if (vidrios case final v?) v],
              ),
      ),
    );
  }

  static String _enPalabras(DiaDeNegocio d) => '${diaEnPalabras(d)} de ${d.anio}';

  Widget? _aviso() {
    final antecedentes = _antecedentes?.when(ok: (a) => a, failure: (_) => null) ?? const [];

    if (antecedentes.isEmpty) return null;

    return AvisoDeDinero(
      key: const Key('expediente-antecedentes'),
      tono: TonoDelAviso.ambar,
      titulo: 'Tiene antecedentes que conviene revisar antes de recontratarlo',
      detalle:
          '${antecedentes.map((a) => '${a.motivo} (${fechaDeNegocioCorta(a.dia)})').join(' · ')}. '
          'No impide el reingreso: sólo avisa.',
    );
  }

  Widget _cuerpo(EmpleadoDeLaLista e) {
    final izquierda = [
      if (e.estaActivo)
        if (_completarTarjeta(e) case final c?) c,
      _datos(e),
      if (e.estaActivo)
        if (_domicilio(e) case final d?) d,
      _historial(),
    ];
    final derecha = [
      if (e.estaActivo) ...[
        _dondeTrabaja(e),
        if (_evaluacionesTarjeta(e) case final t?) t,
      ] else
        _laBaja(),
      if (_faltasTarjeta() case final f?) f,
      _documentosTarjeta(e),
      _fichasTarjeta(),
    ];

    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 900
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [...izquierda, ...derecha],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                Expanded(
                  flex: 11,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.md,
                    children: izquierda,
                  ),
                ),
                Expanded(
                  flex: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.md,
                    children: derecha,
                  ),
                ),
              ],
            ),
    );
  }

  /// Leyendo, un renglón que espera; con error, lo dice sin tumbar el expediente.
  Widget? _estado<T>(Result<T>? r, String que) => switch (r) {
    null => const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Center(child: CircularProgressIndicator()),
    ),
    Err(:final failure) => Text(
      'No se pudo leer $que. ${MensajesHumanos.deEmpresa(failure)}',
      style: AppTypography.body.copyWith(color: context.colors.error),
    ),
    Ok() => null,
  };

  String _o(String? valor) => valor == null || valor.isEmpty ? '—' : valor;

  /// «Para completar su expediente»: lo hecho con palomita y lo que falta con su botón.
  Widget? _completarTarjeta(EmpleadoDeLaLista e) {
    if (!_administra) return null;

    final completar = _paraCompletar(e);

    if (completar.isEmpty || completar.every((x) => x.hecho)) return null;

    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('expediente-completar'),
      icono: Icons.task_alt,
      titulo: 'Para completar su expediente',
      subtitulo: 'Toca cada uno para capturarlo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, x) in completar.indexed) ...[
            if (i > 0) Divider(height: AppSpacing.md, color: colors.borderSubtle),
            Row(
              key: Key('completar-${x.nombre}'),
              spacing: AppSpacing.sm,
              children: [
                Icon(
                  x.hecho ? Icons.check_circle_outline : Icons.radio_button_unchecked,
                  size: 21,
                  color: x.hecho ? colors.success : colors.textDisabled,
                ),
                Expanded(
                  child: Text(
                    x.nombre,
                    style: x.hecho
                        ? AppTypography.body.copyWith(color: colors.textMuted)
                        : AppTypography.bodyStrong,
                  ),
                ),
                if (!x.hecho)
                  if (x.capturar case final c?)
                    TextButton.icon(
                      key: Key('completar-capturar-${x.nombre}'),
                      onPressed: _subiendoFoto ? null : c,
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.chevron_right, size: 18),
                      label: const Text('Capturar'),
                    )
                  else
                    Text(
                      'Con permiso de datos protegidos',
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _datos(EmpleadoDeLaLista e) {
    final r = _persona;
    final persona = r?.when(ok: (p) => p, failure: (_) => null);

    // CURP, RFC, NSS, teléfono, correo y banco los ve SÓLO quien tiene el permiso de datos
    // protegidos (decisión del dueño, 17-dic-2026). El servidor ya los manda vacíos sin él;
    // la pantalla, además, ni los pinta: en su lugar va una sola nota con candado.
    final protegidos = widget.permisos.protegidos;

    final banco = switch ((protegidos, _banco)) {
      (false, _) => '',
      (true, null) => '…',
      (true, Ok(:final value)) => value.enPantalla,
      (true, Err(:final failure)) when failure is ApiHttpFailure && failure.statusCode == 404 =>
        'Sin capturar',
      (true, Err()) => 'No se pudo leer',
    };

    return TarjetaConIcono(
      key: const Key('expediente-datos'),
      icono: Icons.badge_outlined,
      titulo: 'Datos personales y contacto',
      derecha: _administra && e.estaActivo && (persona?.sePuedeCorregir ?? false)
          ? RisegButton(
              key: const Key('expediente-corregir'),
              label: 'Corregir',
              icon: Icons.edit_outlined,
              variant: RisegButtonVariant.secondary,
              onPressed: () => _trasCapturar(
                mostrarCorregirDatos(
                  context,
                  donde: _donde(e),
                  persona: persona!,
                  protegidos: protegidos,
                ),
              ),
            )
          : null,
      child:
          _estado(r, 'los datos personales') ??
          switch (r!) {
            Ok(value: final p) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                DatosEnDosColumnas([
                  (
                    nombre: 'Fecha de nacimiento',
                    valor: '${fechaDeNegocioCorta(p.nacimiento)} · ${edad(p.nacimiento, _hoy)} años',
                  ),
                  (
                    nombre: 'Sexo · estado civil',
                    valor: '${p.sexoEnPantalla} · ${p.estadoCivilEnPantalla}',
                  ),
                  if (protegidos) ...[
                    (nombre: 'CURP', valor: _o(p.curp)),
                    (nombre: 'RFC', valor: _o(p.rfc)),
                    (nombre: 'NSS', valor: _o(p.nss)),
                  ],
                  (nombre: 'Nacionalidad', valor: conMayuscula(p.nacionalidad)),
                  if (protegidos) ...[
                    (nombre: 'Teléfono', valor: _o(p.telefono)),
                    (nombre: 'Correo', valor: _o(p.correo)),
                  ],
                  (nombre: 'En caso de emergencia', valor: _o(p.enCasoDeEmergencia)),
                  if (protegidos) (nombre: 'Banco', valor: banco),
                ]),
                if (!protegidos)
                  const NotaConCandado(
                    'CURP, RFC, NSS, teléfono, correo y banco: sólo con el permiso de '
                    'datos protegidos.',
                    key: Key('expediente-datos-protegidos'),
                  ),
                if (_administraProtegidos && e.estaActivo)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('expediente-banco'),
                      onPressed: () => _trasCapturar(mostrarBanco(context, donde: _donde(e))),
                      icon: const Icon(Icons.account_balance_outlined, size: 18),
                      label: Text(
                        _banco is Ok<DatosBancarios>
                            ? 'Cambiar dónde le depositas'
                            : 'Capturar dónde le depositas',
                      ),
                    ),
                  ),
              ],
            ),
            Err() => const SizedBox.shrink(),
          },
    );
  }

  Widget? _domicilio(EmpleadoDeLaLista e) {
    final leida = _persona?.when(ok: (p) => p, failure: (_) => null);
    final d = leida?.domicilio;

    // SIN DOMICILIO, la tarjeta sólo aparece para quien puede capturarlo.
    if (d == null && !(_administra && leida != null)) return null;

    final boton = _administra
        ? TextButton(
            key: const Key('expediente-domicilio-capturar'),
            onPressed: () => _domicilioNuevo(e),
            child: Text(d == null ? 'Capturar' : 'Corregir'),
          )
        : null;

    if (d == null) {
      return TarjetaConIcono(
        key: const Key('expediente-domicilio'),
        icono: Icons.place_outlined,
        titulo: 'Domicilio',
        derecha: boton,
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            Icon(Icons.home_outlined, color: context.colors.textDisabled),
            Text(
              'Todavía no lo capturas.',
              style: AppTypography.body.copyWith(color: context.colors.textMuted),
            ),
          ],
        ),
      );
    }

    return TarjetaConIcono(
      key: const Key('expediente-domicilio'),
      icono: Icons.place_outlined,
      titulo: 'Domicilio',
      derecha: boton,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in d.renglones) SelectableText(r, style: AppTypography.body),
          if (d.referencias case final ref? when ref.isNotEmpty)
            Text(
              ref,
              style: AppTypography.caption.copyWith(color: context.colors.textMuted),
            ),
        ],
      ),
    );
  }

  Widget _historial() {
    final r = _trayectoria;
    final colors = context.colors;

    return TarjetaConIcono(
      key: const Key('expediente-historial'),
      icono: Icons.history,
      titulo: 'Historial laboral',
      subtitulo: 'Cada periodo, con lo que hacía al salir',
      child:
          _estado(r, 'el historial laboral') ??
          switch (r!) {
            Ok(value: final periodos) when periodos.isEmpty => Text(
              'Sin periodos.',
              style: AppTypography.body.copyWith(color: colors.textMuted),
            ),
            Ok(value: final periodos) => Column(
              children: [
                for (final (i, (dia: _, :periodo, :falta)) in _renglonesDelHistorial(periodos).indexed) ...[
                  if (i > 0) Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                  if (falta != null)
                    _faltaEnElHistorial(falta)
                  else if (periodo case (final orden, final p))
                  Row(
                    key: Key('periodo-${p.id}'),
                    spacing: AppSpacing.md,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.estaAbierto
                              ? colors.success
                              : orden == 0
                              ? colors.error
                              : colors.textDisabled,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${fechaDeNegocioCorta(p.ingreso)} — '
                              '${p.salida == null ? 'hoy' : fechaDeNegocioCorta(p.salida!)}',
                              style: AppTypography.bodyStrong,
                            ),
                            Text(
                              [
                                if (p.hacia.isNotEmpty) p.hacia,
                                if (p.salida case final s?) duracion(p.ingreso, s),
                              ].join(' · '),
                              style: AppTypography.caption.copyWith(color: colors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      if (p.estaAbierto)
                        const Etiqueta('Actual', tono: TonoDeEtiqueta.verde)
                      else if (p.motivo case final m?)
                        EtiquetaDeMotivo(m, avisa: p.avisaAlRecontratar),
                    ],
                  ),
                ],
              ],
            ),
            Err() => const SizedBox.shrink(),
          },
    );
  }

  /// PERSONAL 7C — las faltas cubiertas con tiempo extra; nulo mientras se leen, o si no se
  /// pudieron leer (el resto del expediente no se detiene por ellas).
  List<TiempoExtraDeLaLista> get _faltasCubiertas => switch (_faltas) {
    Ok(value: final p) => [
      for (final t in p.filas)
        if (t.origen == OrigenDeTiempoExtra.ausencia && !t.cancelado) t,
    ],
    _ => const [],
  };

  /// Los periodos y las faltas, del más reciente al primero.
  List<
    ({DiaDeNegocio dia, (int, PeriodoLaboral)? periodo, TiempoExtraDeLaLista? falta})
  >
  _renglonesDelHistorial(List<PeriodoLaboral> periodos) => [
    for (final (i, p) in periodos.indexed)
      (dia: p.salida ?? _hoy, periodo: (i, p), falta: null),
    for (final t in _faltasCubiertas) (dia: t.fecha, periodo: null, falta: t),
  ]..sort((a, b) => b.dia.diasDesde(a.dia));

  /// «Faltó · 17/dic/2026 · Problemas médicos · cubierto con TEX-000016».
  Widget _faltaEnElHistorial(TiempoExtraDeLaLista t) {
    final colors = context.colors;

    return Row(
      key: Key('falta-${t.id}'),
      spacing: AppSpacing.md,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(shape: BoxShape.circle, color: colors.warning),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Faltó · ${fechaDeNegocioCorta(t.fecha)}', style: AppTypography.bodyStrong),
              Text(
                [
                  if (t.motivoDeFalta case final m?) m.nombre,
                  'cubierto con ${t.folio}',
                ].join(' · '),
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ),
        const Etiqueta('Falta', tono: TonoDeEtiqueta.ambar),
      ],
    );
  }

  /// PERSONAL 7C — «Faltas cubiertas»: sólo si hay alguna.
  Widget? _faltasTarjeta() {
    final faltas = _faltasCubiertas;
    if (faltas.isEmpty) return null;

    final colors = context.colors;
    final abrir = widget.alAbrirTiempoExtra;

    return TarjetaConIcono(
      key: const Key('expediente-faltas'),
      icono: Icons.event_busy_outlined,
      titulo: 'Faltas cubiertas',
      subtitulo: 'Las que se cubrieron con tiempo extra · las tomará la nómina',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in faltas.indexed) ...[
            if (i > 0) Divider(height: AppSpacing.lg, color: colors.borderSubtle),
            Row(
              spacing: AppSpacing.md,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          fechaDeNegocioCorta(t.fecha),
                          if (t.motivoDeFalta case final m?) m.nombre,
                        ].join(' · '),
                        style: AppTypography.bodyStrong,
                      ),
                      Text(
                        'Lo cubrió ${t.cubre.nombre} en ${t.servicio.nombre}',
                        style: AppTypography.caption.copyWith(color: colors.textMuted),
                      ),
                    ],
                  ),
                ),
                if (abrir != null)
                  TextButton(
                    key: Key('expediente-falta-${t.id}'),
                    onPressed: () => abrir(t.id),
                    child: Text(t.folio),
                  )
                else
                  Text(t.folio, style: AppTypography.caption.copyWith(color: colors.textMuted)),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Text(
            'Sólo se anotan las faltas. Si el turno se cubrió por una vacante u otro motivo, '
            'aquí no aparece.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _dondeTrabaja(EmpleadoDeLaLista e) {
    final desde = _persona?.when(ok: (p) => p.asignacionDesde, failure: (_) => null);
    final sueldo = _sueldos?.when(
      ok: (t) => TramoDeSueldo.vigente(t, _hoy),
      failure: (_) => null,
    );

    final datos = <Dato>[
      if (e.servicio case final s?)
        (nombre: 'Servicio', valor: s)
      else if (e.sucursal case final s?)
        (nombre: 'Sucursal', valor: s)
      else
        (nombre: 'Servicio', valor: 'Sin asignar'),
      (nombre: 'Desde', valor: desde == null ? '—' : fechaDeNegocioCorta(desde)),
      (nombre: 'Turno', valor: _o(e.turno)),
      (nombre: 'Plantilla', valor: e.plantilla?.nombre ?? '—'),
      if (widget.permisos.sueldo) ...[
        (
          nombre: sueldo?.porDia ?? false ? 'Pago por día' : 'Sueldo mensual',
          valor: switch ((_sueldos, sueldo)) {
            (null, _) => '…',
            (_, final s?) => importeEnPantalla(s.diarioMenores ?? s.mensualMenores, s.moneda),
            _ => 'Sin sueldo vigente',
          },
        ),
        (
          nombre: 'Bono mensual',
          valor: sueldo == null ? '—' : importeEnPantalla(sueldo.bonoMenores, sueldo.moneda),
        ),
      ],
    ];

    final colors = context.colors;

    // PERSONAL 7B — sus destinos de antes, el más nuevo primero. El abierto ya está arriba.
    final antes = _destinos
            ?.when(ok: (d) => d.where((x) => !x.estaAbierto).toList(), failure: (_) => null) ??
        const <DestinoDelHistorial>[];

    // Los tramos que no son el de hoy: los programados y los de antes.
    final otrosSueldos = widget.permisos.sueldo
        ? (_sueldos?.when(
                ok: (t) => [for (final x in t) if (!identical(x, sueldo)) x]
                  ..sort((a, b) => b.desde.diasDesde(a.desde)),
                failure: (_) => null,
              ) ??
              const <TramoDeSueldo>[])
        : const <TramoDeSueldo>[];

    // UN TRAMO DE ANTES SIN FECHA DE FIN se acabó cuando empezó el siguiente bueno: el día
    // antes. Sin esto un sueldo viejo se leía «desde el …», como si siguiera.
    final buenos = [
      for (final x in _sueldos?.when(ok: (t) => t, failure: (_) => null) ?? const <TramoDeSueldo>[])
        if (x.valido) x,
    ];
    DiaDeNegocio? hastaDe(TramoDeSueldo t) {
      if (t.hasta case final h?) return h;
      if (!t.valido) return null;
      DiaDeNegocio? siguiente;
      for (final x in buenos) {
        if (x.desde.diasDesde(t.desde) > 0 &&
            (siguiente == null || x.desde.diasDesde(siguiente) < 0)) {
          siguiente = x.desde;
        }
      }
      return siguiente?.masDias(-1);
    }

    return TarjetaConIcono(
      key: const Key('expediente-donde'),
      icono: Icons.work_outline,
      titulo: 'Dónde trabaja',
      derecha: _administra
          ? RisegButton(
              key: Key(e.estaAsignado ? 'expediente-cambiar-servicio' : 'expediente-asignar'),
              label: e.estaAsignado ? 'Cambiar de servicio' : 'Asignar',
              icon: e.estaAsignado ? Icons.swap_horiz : Icons.add_location_alt_outlined,
              variant: RisegButtonVariant.secondary,
              onPressed: () => _cambiarDeServicio(e),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          DatosEnDosColumnas(datos),
          if (_administra || (widget.cambiaSueldo && widget.permisos.sueldo))
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                if (_administra && e.estaAsignado)
                  TextButton.icon(
                    key: const Key('expediente-retirar'),
                    onPressed: () => _retirar(e),
                    icon: const Icon(Icons.logout, size: 18),
                    label: const Text('Retirar del servicio'),
                  ),
                if (widget.cambiaSueldo && widget.permisos.sueldo && e.estaAsignado)
                  TextButton.icon(
                    key: const Key('expediente-cambiar-sueldo'),
                    onPressed: _sueldos == null ? null : () => _cambiarSueldo(e),
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('Cambiar sueldo y bono'),
                  ),
                if (_puedeCorregir(sueldo))
                  TextButton.icon(
                    key: const Key('expediente-corregir-sueldo'),
                    onPressed: () => _anularSueldo(e, sueldo!),
                    icon: const Icon(Icons.edit_note, size: 18),
                    label: const Text('Corregir el de hoy'),
                  ),
              ],
            ),
          if (otrosSueldos.isNotEmpty) ...[
            Divider(height: AppSpacing.md, color: colors.borderSubtle),
            const Text('Su sueldo en el tiempo', style: AppTypography.bodyStrong),
            for (final t in otrosSueldos.take(4))
              Row(
                key: Key('sueldo-tramo-${t.desde.enTexto}'),
                spacing: AppSpacing.sm,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${sueldoDelTramo(t)} + '
                          '${importeEnPantalla(t.bonoMenores, t.moneda)} de bono',
                          style: AppTypography.bodyStrong.copyWith(
                            // ANULADO: se ve, tachado, con su motivo. Nunca se borra.
                            decoration: t.valido ? null : TextDecoration.lineThrough,
                            color: t.valido ? null : colors.textMuted,
                          ),
                        ),
                        Text(
                          [
                            if (hastaDe(t) case final h?)
                              'del ${fechaDeNegocioCorta(t.desde)} al ${fechaDeNegocioCorta(h)}'
                            else
                              'desde el ${fechaDeNegocioCorta(t.desde)}',
                            if (!t.valido)
                              if (t.porQueSeAnulo case final m?) 'anulado: $m',
                          ].join(' · '),
                          style: AppTypography.caption.copyWith(color: colors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (!t.valido)
                    const Etiqueta('Anulado', tono: TonoDeEtiqueta.ambar)
                  else if (t.desde.diasDesde(_hoy) > 0) ...[
                    const Etiqueta('Programado', tono: TonoDeEtiqueta.azul),
                    if (_puedeCorregir(t))
                      TextButton(
                        key: Key('sueldo-corregir-${t.desde.enTexto}'),
                        onPressed: () => _anularSueldo(e, t),
                        child: const Text('Corregir'),
                      ),
                  ] else
                    const Etiqueta('Antes', tono: TonoDeEtiqueta.gris),
                ],
              ),
          ],
          if (antes.isNotEmpty) ...[
            Divider(height: AppSpacing.md, color: colors.borderSubtle),
            const Text('Dónde estuvo antes', style: AppTypography.bodyStrong),
            for (final d in antes.take(5))
              Row(
                key: Key('destino-${d.id}'),
                spacing: AppSpacing.sm,
                children: [
                  Icon(Icons.place_outlined, size: 18, color: colors.textDisabled),
                  Expanded(
                    child: ArribaYAbajo(
                      [d.donde, if (d.puesto case final p?) p].join(' · '),
                      [
                        '${fechaDeNegocioCorta(d.desde)} — ${fechaDeNegocioCorta(d.hasta!)}',
                        if (d.observaciones case final o? when o.isNotEmpty) o,
                      ].join(' · '),
                    ),
                  ),
                  if (d.porQueSalio case final m?) Etiqueta(m, tono: TonoDeEtiqueta.gris),
                ],
              ),
          ],
          const NotaConCandado('El sueldo sólo lo ve quien tiene el permiso de sueldos.'),
        ],
      ),
    );
  }

  Widget? _evaluacionesTarjeta(EmpleadoDeLaLista e) {
    if (!widget.permisos.protegidos) return null;

    final r = _evaluaciones;
    final colors = context.colors;

    Widget? capturar(String tipo, {required bool hay}) {
      if (!_administraProtegidos) return null;

      final t = TipoDeEvaluacion.values.firstWhere((x) => x.codigo == tipo);

      return TextButton(
        key: Key('evaluacion-capturar-$tipo'),
        onPressed: () => _evaluar(e, t),
        child: Text(hay ? 'Actualizar' : 'Capturar'),
      );
    }

    Widget renglon(String tipo, String nombre, List<Evaluacion> todas) {
      final ultima = todas.where((x) => x.tipo == tipo && x.activa).firstOrNull;

      if (ultima == null) {
        return Row(
          children: [
            Expanded(child: ArribaYAbajo(nombre, 'Sin capturar')),
            const Etiqueta('Pendiente', tono: TonoDeEtiqueta.ambar),
            if (capturar(tipo, hay: false) case final b?) b,
          ],
        );
      }

      if (tipo == 'drug_test') {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.xs,
          children: [
            Row(
              children: [
                Expanded(child: Text(nombre, style: AppTypography.bodyStrong)),
                Text(
                  fechaDeNegocioCorta(ultima.dia),
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
                if (capturar(tipo, hay: true) case final b?) b,
              ],
            ),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final s in ultima.sustancias)
                  switch (s.resultado) {
                    'negative' => Etiqueta('${s.sustancia} −', tono: TonoDeEtiqueta.verde),
                    'positive' => Etiqueta('${s.sustancia} +', tono: TonoDeEtiqueta.ambar),
                    _ => Etiqueta('${s.sustancia} no aplica', tono: TonoDeEtiqueta.gris),
                  },
              ],
            ),
          ],
        );
      }

      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nombre, style: AppTypography.bodyStrong),
                Text(
                  [
                    fechaDeNegocioCorta(ultima.dia),
                    if (ultima.resumen case final r?) r,
                  ].join(' · '),
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
          const Etiqueta('Capturado', tono: TonoDeEtiqueta.verde),
          if (capturar(tipo, hay: true) case final b?) b,
        ],
      );
    }

    return TarjetaConIcono(
      key: const Key('expediente-evaluaciones'),
      icono: Icons.verified_outlined,
      titulo: 'Evaluaciones',
      child:
          _estado(r, 'las evaluaciones') ??
          switch (r!) {
            Ok(value: final todas) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                renglon('psychological', 'Perfil psicológico', todas),
                Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                renglon('socioeconomic', 'Estudio socioeconómico', todas),
                Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                renglon('drug_test', 'Antidoping', todas),
              ],
            ),
            Err() => const SizedBox.shrink(),
          },
    );
  }

  Widget _laBaja() {
    final u = _ultimo;

    return TarjetaConIcono(
      key: const Key('expediente-la-baja'),
      icono: Icons.person_off_outlined,
      titulo: 'La baja',
      child:
          _estado(_trayectoria, 'la baja') ??
          (u == null || u.salida == null
              ? const Text('Sin periodo cerrado.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DatosEnDosColumnas([
                      (nombre: 'Fecha', valor: fechaDeNegocioCorta(u.salida!)),
                      (nombre: 'Motivo', valor: _o(u.motivo)),
                      (nombre: 'Puesto al salir', valor: _o(u.puesto)),
                      if (u.sucursal != null && u.servicio == null)
                        (nombre: 'Sucursal al salir', valor: u.sucursal!)
                      else
                        (nombre: 'Servicio al salir', valor: _o(u.servicio)),
                      (nombre: 'Turno al salir', valor: _o(u.turno)),
                      (nombre: 'Permanencia', valor: duracion(u.ingreso, u.salida!)),
                    ]),
                    if (u.observaciones case final o? when o.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Observaciones',
                              style: AppTypography.caption.copyWith(
                                color: context.colors.textMuted,
                              ),
                            ),
                            Text(o, style: AppTypography.body),
                          ],
                        ),
                      ),
                  ],
                )),
    );
  }

  Widget _renglonDeArchivo({
    required Key llave,
    required String clave,
    required IconData icono,
    required String texto,
    String? nota,
    required VoidCallback alAbrir,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        Icon(icono, size: 20, color: context.colors.textMuted),
        Expanded(child: ArribaYAbajo(texto, nota)),
        TextButton(
          key: llave,
          onPressed: _abriendo == null ? alAbrir : null,
          child: _abriendo == clave
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Abrir'),
        ),
      ],
    ),
  );

  Widget _documentosTarjeta(EmpleadoDeLaLista e) {
    final r = _documentos;
    final todos = r?.when(ok: (d) => d, failure: (_) => null) ?? const [];
    final visibles = _todosLosDocumentos ? todos : todos.take(4).toList();

    String nombreDe(DocumentoDelEmpleado d) =>
        _tipos[d.tipo] ?? conMayuscula(d.tipo.replaceAll('_', ' '));

    return TarjetaConIcono(
      key: const Key('expediente-documentos'),
      icono: Icons.folder_outlined,
      titulo: 'Documentos',
      subtitulo: r == null ? null : cuantos(todos.length, 'archivo', 'archivos'),
      derecha: _administra && e.estaActivo && _listaDeTipos.isNotEmpty
          ? RisegButton(
              key: const Key('expediente-adjuntar'),
              label: 'Adjuntar',
              icon: Icons.cloud_upload_outlined,
              variant: RisegButtonVariant.secondary,
              onPressed: () => _adjuntar(e),
            )
          : null,
      child:
          _estado(r, 'los documentos') ??
          (todos.isEmpty
              ? Text(
                  'Todavía no tiene documentos.',
                  style: AppTypography.body.copyWith(color: context.colors.textMuted),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final d in visibles)
                      _renglonDeArchivo(
                        llave: Key('documento-abrir-${d.id}'),
                        clave: d.id,
                        icono: Icons.description_outlined,
                        texto: [nombreDe(d), if (d.numero case final n?) n].join(' · '),
                        nota: d.vence == null ? null : 'Vence el ${fechaDeNegocioCorta(d.vence!)}',
                        alAbrir: () => _abrirArchivo(
                          d.id,
                          _r.bajarDocumento(_e, _id, d, nombre: nombreDe(d)),
                        ),
                      ),
                    if (todos.length > visibles.length)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          key: const Key('documentos-ver-todos'),
                          onPressed: () => setState(() => _todosLosDocumentos = true),
                          child: Text('Ver los ${todos.length}'),
                        ),
                      ),
                  ],
                )),
    );
  }

  Widget _fichasTarjeta() {
    final r = _fichas;
    final fichas = r?.when(ok: (f) => f, failure: (_) => null) ?? const [];

    return TarjetaConIcono(
      key: const Key('expediente-fichas'),
      icono: Icons.picture_as_pdf_outlined,
      titulo: 'Ficha técnica',
      subtitulo: 'Un PDF con su expediente, para el cliente',
      child:
          _estado(r, 'las fichas técnicas') ??
          (fichas.isEmpty
              ? Text(
                  'Todavía no tiene fichas emitidas.',
                  style: AppTypography.body.copyWith(color: context.colors.textMuted),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final f in fichas)
                      _renglonDeArchivo(
                        llave: Key('ficha-abrir-${f.id}'),
                        clave: f.id,
                        icono: Icons.picture_as_pdf_outlined,
                        texto: f.folio,
                        nota: fechaYHora(f.emitida),
                        alAbrir: () => _abrirArchivo(f.id, _r.bajarFicha(_e, _id, f)),
                      ),
                  ],
                )),
    );
  }
}

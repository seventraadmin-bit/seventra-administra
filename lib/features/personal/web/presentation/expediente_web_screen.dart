import 'package:flutter/material.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/plantilla.dart';
import 'piezas_de_personal.dart';

/// Lo que quien mira puede ver aparte de `personal.read`.
typedef PermisosDelExpediente = ({bool protegidos, bool sueldo});

/// **EXPEDIENTE** (Personal 6): todo de una persona en una pantalla. Azul si trabaja aquí;
/// **gris** si ya se fue, con su baja y los antecedentes que conviene revisar.
///
/// Sólo lee. Capturar, asignar, dar de baja y generar la ficha técnica llegan en la etapa 7.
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
    super.key,
  });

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

  bool _todosLosDocumentos = false;
  String? _abriendo;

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
    cuando(_r.antecedentes(_e, _id), (r) => _antecedentes = r);
    cuando(_r.documentos(_e, _id), (r) => _documentos = r);
    cuando(_r.tiposDeDocumento(_e), (r) {
      _tipos = r.when(ok: (t) => {for (final x in t) x.codigo: x.nombre}, failure: (_) => {});
    });
    cuando(_r.fichas(_e, _id), (r) => _fichas = r);
    if (widget.permisos.sueldo) cuando(_r.sueldos(_e, _id), (r) => _sueldos = r);
    if (widget.permisos.protegidos) {
      cuando(_r.evaluaciones(_e, _id), (r) => _evaluaciones = r);
      cuando(_r.banco(_e, _id), (r) => _banco = r);
    }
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
    final vidrios = deBaja || e.ingreso == null
        ? null
        : SizedBox(
            width: 250,
            child: Column(
              spacing: AppSpacing.sm,
              children: [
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
      _datos(),
      if (e.estaActivo)
        if (_domicilio() case final d?) d,
      _historial(),
    ];
    final derecha = [
      if (e.estaActivo) ...[
        _dondeTrabaja(e),
        if (_evaluacionesTarjeta() case final t?) t,
      ] else
        _laBaja(),
      _documentosTarjeta(),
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

  Widget _datos() {
    final r = _persona;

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
              ],
            ),
            Err() => const SizedBox.shrink(),
          },
    );
  }

  Widget? _domicilio() {
    final d = _persona?.when(ok: (p) => p.domicilio, failure: (_) => null);

    if (d == null) return null;

    return TarjetaConIcono(
      key: const Key('expediente-domicilio'),
      icono: Icons.place_outlined,
      titulo: 'Domicilio',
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
                for (final (i, p) in periodos.indexed) ...[
                  if (i > 0) Divider(height: AppSpacing.lg, color: colors.borderSubtle),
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
                              : i == 0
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
          nombre: 'Sueldo mensual',
          valor: switch ((_sueldos, sueldo)) {
            (null, _) => '…',
            (_, final s?) => importeEnPantalla(s.mensualMenores, s.moneda),
            _ => 'Sin sueldo vigente',
          },
        ),
        (
          nombre: 'Bono mensual',
          valor: sueldo == null ? '—' : importeEnPantalla(sueldo.bonoMenores, sueldo.moneda),
        ),
      ],
    ];

    return TarjetaConIcono(
      key: const Key('expediente-donde'),
      icono: Icons.work_outline,
      titulo: 'Dónde trabaja',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          DatosEnDosColumnas(datos),
          const NotaConCandado('El sueldo sólo lo ve quien tiene el permiso de sueldos.'),
        ],
      ),
    );
  }

  Widget? _evaluacionesTarjeta() {
    if (!widget.permisos.protegidos) return null;

    final r = _evaluaciones;
    final colors = context.colors;

    Widget renglon(String tipo, String nombre, List<Evaluacion> todas) {
      final ultima = todas.where((x) => x.tipo == tipo && x.activa).firstOrNull;

      if (ultima == null) {
        return Row(
          children: [
            Expanded(child: ArribaYAbajo(nombre, 'Sin capturar')),
            const Etiqueta('Pendiente', tono: TonoDeEtiqueta.ambar),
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

  Widget _documentosTarjeta() {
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

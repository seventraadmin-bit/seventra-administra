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
import 'complementos_de_pago.dart';
import 'contrato_del_proveedor.dart';
import 'lista_del_servicio.dart';
import 'lo_que_guardamos.dart';
import 'meses_de_cumple.dart';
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

  /// Cada mes leído, por su clave («2026-11»): el elegido y los de la tira. Con esto se saca
  /// el porcentaje de cada mes sin pedirle nada nuevo al servidor.
  final _meses = <String, MesDelProveedor>{};

  /// Los meses que se están leyendo para la tira o «Todos los meses», y los que fallaron.
  final _leyendo = <String>{};
  final _fallidos = <String>{};

  /// El último mes de la tira (son seis).
  DateTime? _finDeLaTira;

  /// «Todos los meses» abierto, y de qué año.
  bool _verTodos = false;
  int _anioDeTodos = DateTime.now().year;

  /// El cliente elegido arriba a la derecha; nulo = todos.
  String? _ligaElegida;

  MesDelProveedor? get _mes => _meses[_periodo];

  DateTime get _hoy => widget.hoy ?? DateTime.now();

  /// El mes que se entrega ahora (mes vencido): los que siguen todavía no abren.
  DateTime get _enCurso => MesDeCumple.anterior(widget.hoy);

  Failure? _fallo;
  bool _cargando = true;
  bool _subiendo = false;
  bool _reintentando = false;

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
      _meses.clear();
      _leyendo.clear();
      _fallidos.clear();
      _ligaElegida = null;
      _verTodos = false;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final periodo = _periodo;
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.mes(widget.empresaId, periodo);
    if (!mounted) return;
    setState(() {
      if (periodo == _periodo) _cargando = false;
      r.when(
        ok: (m) {
          _meses[periodo] = m;
          _fallidos.remove(periodo);
        },
        failure: (f) {
          if (periodo == _periodo) _fallo = f;
        },
      );
    });
    _pedirMeses(_mesesDeLaTira);
  }

  /// Después de confirmar la lista: el mes cambia sin quitar la pantalla de enfrente.
  Future<void> _recargarEnSilencio() async {
    final periodo = _periodo;
    final r = await widget.repositorio.mes(widget.empresaId, periodo);
    if (!mounted) return;
    r.when(ok: (m) => setState(() => _meses[periodo] = m), failure: (_) {});
  }

  /// Los seis meses de la tira: por omisión, cuatro atrás del que se entrega, ése y el siguiente.
  List<DateTime> get _mesesDeLaTira {
    final fin = _finDeLaTira ?? DateTime(_enCurso.year, _enCurso.month + 1);
    return [for (var i = 5; i >= 0; i--) DateTime(fin.year, fin.month - i)];
  }

  /// Lee, en paralelo, los meses que falten de [meses] (sólo los que ya abrieron).
  Future<void> _pedirMeses(Iterable<DateTime> meses) async {
    final empresa = widget.empresaId;
    final claves = [
      for (final m in meses)
        if (!m.isAfter(_enCurso)) MesDeCumple.clave(m),
    ].where((c) => !(c == _periodo && _cargando) && !_meses.containsKey(c) && !_leyendo.contains(c)).toSet();
    if (claves.isEmpty || !mounted) return;
    setState(() => _leyendo.addAll(claves));
    await Future.wait([
      for (final c in claves)
        widget.repositorio.mes(empresa, c).then((r) {
          if (!mounted || empresa != widget.empresaId) return;
          setState(() {
            _leyendo.remove(c);
            r.when(ok: (m) => _meses[c] = m, failure: (_) => _fallidos.add(c));
          });
        }),
    ]);
  }

  void _cambiarMes(int cuantos) => _elegirMes(DateTime(_mesElegido.year, _mesElegido.month + cuantos));

  /// Un clic en la tira, en las pastillas o en «Todos los meses».
  void _elegirMes(DateTime mes) {
    final tira = _mesesDeLaTira;
    setState(() {
      _mesElegido = mes;
      _verTodos = false;
      if (mes.isAfter(tira.last)) _finDeLaTira = mes;
      if (mes.isBefore(tira.first)) _finDeLaTira = DateTime(mes.year, mes.month + 5);
    });
    _cargar();
  }

  void _abrirTodos() {
    setState(() {
      _verTodos = true;
      _anioDeTodos = _mesElegido.year;
    });
    _pedirMeses([for (var m = 1; m <= 12; m++) DateTime(_anioDeTodos, m)]);
  }

  void _cambiarAnio(int anio) {
    setState(() => _anioDeTodos = anio);
    _pedirMeses([for (var m = 1; m <= 12; m++) DateTime(anio, m)]);
  }

  /// El resumen de un mes ya leído, con el cliente elegido.
  ResumenDelMes? _resumenDe(String clave) =>
      _meses[clave] == null ? null : ResumenDelMes.de(_meses[clave]!, ligaId: _ligaElegida);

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

  /// «Volver a intentar» (corrida 3): Cumple reconoce otra vez lo que no acomodó, con el catálogo vigente.
  Future<void> _reintentar() async {
    setState(() => _reintentando = true);
    final r = await widget.repositorio.reintentarSinColocar(widget.empresaId);
    if (!mounted) return;
    setState(() => _reintentando = false);
    r.when(
      ok: (x) => x.acomodados == 0
          ? RisegFeedback.showError(context, 'Todavía no reconocemos ninguno. Dinos tú qué documento es cada uno.')
          : RisegFeedback.showSuccess(
              context,
              x.siguen == 0
                  ? 'Listo: acomodamos ${x.acomodados == 1 ? 'el archivo' : 'los ${x.acomodados} archivos'}.'
                  : 'Acomodamos ${x.acomodados} de ${x.probados}. Los demás siguen aquí: dinos qué documento es cada uno.',
            ),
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
            _ when _verTodos => _todos(),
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

    return LayoutBuilder(
      builder: (context, caja) {
        final angosto = caja.maxWidth < 760;
        final mes = _mes;
        final tira = [
          for (final m in _mesesDeLaTira)
            MesDeLaTira(
              mes: m,
              abre: m.isAfter(_enCurso),
              resumen: _resumenDe(MesDeCumple.clave(m)),
              cargando: _leyendo.contains(MesDeCumple.clave(m)) || (MesDeCumple.clave(m) == _periodo && _cargando),
            ),
        ];
        final colors = context.colors;
        final titulo = Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Este mes', style: AppTypography.heading1.copyWith(fontSize: angosto ? 28 : 36)),
                if (angosto && mes != null && mes.clientes.isNotEmpty)
                  _selectorDeCliente(mes, angosto: true)
                else
                  Text(
                    'Lo que te pide tu cliente, mes por mes',
                    style: AppTypography.body.copyWith(color: colors.textMuted, fontSize: 16),
                  ),
              ],
            ),
            if (!angosto && mes != null && mes.clientes.isNotEmpty) _selectorDeCliente(mes, angosto: false),
          ],
        );
        final meses = angosto
            ? PastillasDeMeses(meses: tira, elegido: _mesElegido, alElegir: _elegirMes, alVerTodos: _abrirTodos)
            : TiraDeMeses(
                meses: tira,
                elegido: _mesElegido,
                enCurso: _enCurso,
                alElegir: _elegirMes,
                alVerTodos: _abrirTodos,
                alAnterior: () => _cambiarMes(-1),
                alSiguiente: () => _cambiarMes(1),
              );

        if (mes == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.lg,
            children: [
              titulo,
              meses,
              const Padding(
                padding: EdgeInsets.all(AppSpacing.huge),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          );
        }

        final clientes = [
          for (final c in mes.clientes)
            if (_ligaElegida == null || c.ligaId == _ligaElegida) c,
        ];
        final resumen = ResumenDelMes.de(mes, ligaId: _ligaElegida);
        final varios = clientes.length > 1;
        final renglones = [
          for (final c in clientes)
            for (final d in c.documentos) (cliente: c, documento: d),
        ]..sort((a, b) => (a.documento.fechaLimite ?? DateTime(9999)).compareTo(b.documento.fechaLimite ?? DateTime(9999)));
        final detienen = [for (final r in renglones) if (documentoFalta(r.documento) && r.documento.detienePago) r];
        final faltan = [for (final r in renglones) if (documentoFalta(r.documento) && !r.documento.detienePago) r];
        final enRevision = [for (final r in renglones) if (r.documento.estado == EstadoDeDocumento.enRevision) r];
        final listos = [for (final r in renglones) if (r.documento.estado == EstadoDeDocumento.listo) r];
        final quienesDetienen = {for (final r in detienen) r.cliente.nombre}.toList();

        Widget renglon(({ClienteDelMes cliente, DocumentoDelMes documento}) r, _Grupo grupo) => _RenglonDeDocumento(
          key: Key('documento-${r.cliente.ligaId}-${r.documento.codigo}-${r.documento.estadoDeLaRepublica ?? ''}'),
          documento: r.documento,
          cliente: r.cliente,
          periodo: _periodo,
          grupo: grupo,
          angosto: angosto,
          hoy: _hoy,
          mostrarCliente: varios,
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
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            titulo,
            meses,
            // Corrida 3: un mes fuera del servicio va en gris, sin porcentaje y sin «Subir».
            if (!resumen.conServicio)
              _SinServicio(periodo: _periodo, resumen: resumen)
            else
              _Avance(
                periodo: _periodo,
                resumen: resumen,
                hoy: _hoy,
                angosto: angosto,
                alSubir: _subiendo || mes.clientes.isEmpty ? null : _subirTodo,
              ),
            for (final c in clientes)
              if (c.fechasPorConfirmar)
                Row(
                  key: Key('este-mes-fechas-por-confirmar-${c.ligaId}'),
                  children: [
                    Icon(Icons.schedule, color: colors.textMuted, size: 20),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        '${varios ? '${c.nombre}: f' : 'F'}echas del contrato por confirmar. '
                        'SEVENTRA las revisa; mientras, los meses del servicio pueden cambiar.',
                        style: AppTypography.body.copyWith(color: colors.textMuted),
                      ),
                    ),
                  ],
                ),
            if (resumen.conServicio)
              for (final c in clientes)
                if (c.sinServicio)
                  Text(
                    '${c.nombre}: ${_porQueSinServicio(c.servicio, c.inicioDelServicio, c.finDelServicio)}',
                    key: Key('este-mes-cliente-sin-servicio-${c.ligaId}'),
                    style: AppTypography.body.copyWith(color: colors.textMuted),
                  ),
            if (mes.sinColocar.isNotEmpty)
              _SinColocar(
                archivos: mes.sinColocar,
                alElegir: _elegirDocumento,
                alVer: _ver,
                alQuitar: _quitarSinColocar,
                alReintentar: _reintentando ? null : _reintentar,
                angosto: angosto,
              ),
            for (final c in clientes)
              if (!c.puedeEntregar)
                Text(
                  '${c.nombre} tiene Cumple en pausa: por ahora no se le entrega nada.',
                  style: AppTypography.bodyStrong.copyWith(color: colors.warning),
                ),
            if (mes.clientes.isEmpty)
              const RisegTarjeta(
                hijo: RisegEmptyState(
                  icon: Icons.handshake_outlined,
                  title: 'Todavía ningún cliente te pide documentos',
                  message: 'Cuando una empresa te invite y aceptes, aquí aparece lo que te pide cada mes.',
                ),
              )
            else if (renglones.isEmpty && resumen.conServicio)
              RisegTarjeta(
                hijo: Text(
                  'En ${MesDeCumple.enPalabras(_periodo)} no te piden documentos.',
                  style: AppTypography.body.copyWith(color: colors.textMuted),
                ),
              ),
            if (detienen.isNotEmpty)
              _Seccion(
                key: const Key('este-mes-seccion-detienen'),
                grupo: _Grupo.detiene,
                cuenta: detienen.length,
                nota: 'Sin esto, ${_unirNombres(quienesDetienen)} no '
                    '${quienesDetienen.length == 1 ? 'puede' : 'pueden'} liberar tu pago',
                angosto: angosto,
                hijos: [for (final r in detienen) renglon(r, _Grupo.detiene)],
              ),
            if (faltan.isNotEmpty)
              _Seccion(
                key: const Key('este-mes-seccion-falta'),
                grupo: _Grupo.falta,
                cuenta: faltan.length,
                nota: 'Súbelo a tiempo, aunque no detenga el pago',
                angosto: angosto,
                hijos: [for (final r in faltan) renglon(r, _Grupo.falta)],
              ),
            if (enRevision.isNotEmpty)
              _Seccion(
                key: const Key('este-mes-seccion-revision'),
                grupo: _Grupo.revision,
                cuenta: enRevision.length,
                nota: 'Ya los tenemos; tú no tienes que hacer nada',
                angosto: angosto,
                hijos: [for (final r in enRevision) renglon(r, _Grupo.revision)],
              ),
            if (listos.isNotEmpty)
              _Seccion(
                key: const Key('este-mes-seccion-listo'),
                grupo: _Grupo.listo,
                cuenta: listos.length,
                nota: 'Verificados, no tienes que volver a subirlos',
                angosto: angosto,
                dosColumnas: !angosto,
                cuantosSeVen: angosto ? 3 : null,
                hijos: [for (final r in listos) renglon(r, _Grupo.listo)],
              ),
            // CU-13 · lo que SEVENTRA guarda de lo suyo, hasta cuándo, y bajarlo antes de que se borre.
            TarjetaDeGuardado(
              key: const Key('cumple-lo-que-guardamos'),
              repositorio: widget.repositorio,
              empresaId: widget.empresaId,
              nombres: {for (final c in mes.clientes) for (final d in c.documentos) d.codigo: d.nombre},
            ),
          ],
        );
      },
    );
  }

  /// «Todos los meses»: el resumen del año.
  Widget _todos() => TodosLosMeses(
    anio: _anioDeTodos,
    enCurso: _enCurso,
    elegido: _mesElegido,
    hoy: _hoy,
    resumenDe: _resumenDe,
    cargando: _leyendo.contains,
    alCambiarAnio: _cambiarAnio,
    alElegir: _elegirMes,
    alVolver: () => setState(() => _verTodos = false),
    selectorDeCliente: switch (_mes) {
      final m? when m.clientes.isNotEmpty => _selectorDeCliente(m, angosto: false),
      _ => null,
    },
  );

  /// Arriba a la derecha: el cliente. Con varios, se elige uno o todos.
  Widget _selectorDeCliente(MesDelProveedor mes, {required bool angosto}) {
    final colors = context.colors;
    final elegido = mes.clientes.where((c) => c.ligaId == _ligaElegida).firstOrNull;
    final nombre = elegido?.nombre ?? (mes.clientes.length == 1 ? mes.clientes.single.nombre : 'Todos tus clientes');
    final iniciales = nombre
        .split(RegExp(r'\s+'))
        .where((p) => p.length > 2 && p[0].toUpperCase() == p[0])
        .take(2)
        .map((p) => p[0])
        .join();
    final varios = mes.clientes.length > 1;
    final cuerpo = angosto
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Cliente: ', style: AppTypography.body.copyWith(color: colors.textMuted, fontSize: 16)),
              Text(nombre, style: AppTypography.bodyStrong.copyWith(fontSize: 16)),
              if (varios) Icon(Icons.arrow_drop_down, color: colors.textMuted),
            ],
          )
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: AppRadius.lgRadius,
              border: Border.all(color: colors.borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: TonosDeCumple.grisSuave, borderRadius: AppRadius.mdRadius),
                  child: Text(
                    varios && elegido == null ? '∗' : (iniciales.isEmpty ? nombre.characters.first : iniciales),
                    style: AppTypography.bodyStrong,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Cliente', style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    Text(nombre, style: AppTypography.bodyStrong.copyWith(fontSize: 16)),
                  ],
                ),
                if (varios) ...[
                  const SizedBox(width: AppSpacing.md),
                  Icon(Icons.arrow_drop_down, color: colors.textMuted),
                ],
              ],
            ),
          );
    if (!varios) return KeyedSubtree(key: const Key('este-mes-cliente'), child: cuerpo);
    return PopupMenuButton<String>(
      key: const Key('este-mes-cliente'),
      tooltip: 'Elegir cliente',
      onSelected: (v) => setState(() => _ligaElegida = v.isEmpty ? null : v),
      itemBuilder: (_) => [
        const PopupMenuItem(value: '', child: Text('Todos tus clientes')),
        for (final c in mes.clientes) PopupMenuItem(value: c.ligaId, child: Text(c.nombre)),
      ],
      child: cuerpo,
    );
  }
}

/// Corrida 3: «el servicio empieza el 1 de enero de 2027» / «el servicio terminó el …».
String _porQueSinServicio(String? servicio, DateTime? inicio, DateTime? fin) {
  String dia(DateTime d) => '${diaLargo(d)} de ${d.year}';
  return switch (servicio) {
    ClienteDelMes.terminado when fin != null => 'el servicio terminó el ${dia(fin)}',
    ClienteDelMes.terminado => 'el servicio ya terminó',
    _ when inicio != null => 'el servicio empieza el ${dia(inicio)}',
    _ => 'en este mes todavía no había servicio',
  };
}

/// Corrida 3: el mes fuera del servicio, en gris: sin porcentaje, sin «Subir» y sin faltantes.
class _SinServicio extends StatelessWidget {
  const _SinServicio({required this.periodo, required this.resumen});

  final String periodo;
  final ResumenDelMes resumen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final r = resumen;
    final porque = _porQueSinServicio(r.sinServicio, r.inicioDelServicio, r.finDelServicio);
    return Container(
      key: const Key('este-mes-sin-servicio'),
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: TonosDeCumple.grisSuave,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        children: [
          const Icon(Icons.event_busy_outlined, color: TonosDeCumple.gris, size: 40),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${MesDeCumple.enPalabras(periodo)[0].toUpperCase()}${MesDeCumple.enPalabras(periodo).substring(1)}: ${r.enPalabras.toLowerCase()}',
                  style: AppTypography.heading2.copyWith(color: colors.textPrimary, fontSize: 26),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'En este mes no se entrega nada: $porque.',
                  style: AppTypography.body.copyWith(color: colors.textMuted, fontSize: 17),
                ),
              ],
            ),
          ),
        ],
      ),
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
// El círculo verde grande: cómo va el mes
// -----------------------------------------------------------------------------

class _Avance extends StatelessWidget {
  const _Avance({
    required this.periodo,
    required this.resumen,
    required this.hoy,
    required this.angosto,
    required this.alSubir,
  });

  final String periodo;
  final ResumenDelMes resumen;
  final DateTime hoy;
  final bool angosto;
  final VoidCallback? alSubir;

  @override
  Widget build(BuildContext context) {
    const claro = Color(0xFFD5EEDF);
    final r = resumen;
    final mes = MesDeCumple.deClave(periodo) ?? DateTime(hoy.year, hoy.month);
    final fecha = r.primeraFecha;
    final vencido = fecha != null && fecha.isBefore(DateTime(hoy.year, hoy.month, hoy.day));
    final frase = switch (r) {
      _ when r.total == 0 => 'nada que entregar',
      _ when r.completo => 'todo listo',
      _ when r.faltan == 0 => 'ya subiste todo',
      _ when r.porciento >= 80 => 'ya casi',
      _ when r.porciento >= 40 => 'vas a la mitad',
      _ => 'vas empezando',
    };
    final titulo = angosto
        ? '${frase[0].toUpperCase()}${frase.substring(1)}'
        : '${mesConMayuscula(mes)} ${mes.year}: $frase';
    String documentos(int n) => n == 1 ? '1 documento' : '$n documentos';
    final queFalta = switch (r) {
      _ when r.total == 0 => 'Este mes tus clientes no te piden documentos.',
      _ when r.completo => 'Tus clientes ya tienen todo lo de ${MesDeCumple.enPalabras(periodo)}.',
      _ when r.detienen > 0 && angosto =>
        '${documentos(r.detienen)} ${r.detienen == 1 ? 'detiene' : 'detienen'} el pago.',
      _ when r.detienen > 0 =>
        'Te ${r.detienen == 1 ? 'falta' : 'faltan'} ${documentos(r.detienen)} que '
            '${r.detienen == 1 ? 'detiene' : 'detienen'} el pago.',
      _ when r.faltan > 0 =>
        'Te ${r.faltan == 1 ? 'falta' : 'faltan'} ${documentos(r.faltan)}; ninguno detiene el pago.',
      _ => 'Falta que lo verifiquemos; tú no tienes que hacer nada.',
    };
    final estiloDetalle = AppTypography.body.copyWith(color: Colors.white, fontSize: angosto ? 15 : 17);
    final detalle = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: queFalta),
          if (fecha != null && r.faltan > 0) ...[
            TextSpan(
              text: vencido
                  ? ' Ya pasó la fecha límite del '
                  : angosto
                      ? ' Vence el '
                      : ' La primera fecha límite es el ',
            ),
            TextSpan(
              text: angosto ? diaCorto(fecha) : diaLargo(fecha),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            TextSpan(text: vencido ? ': súbelo cuanto antes.' : angosto ? '' : '.'),
          ],
        ],
      ),
      key: const Key('este-mes-detalle'),
      style: estiloDetalle,
    );

    final anillo = AnilloDeAvance(
      key: const Key('este-mes-anillo'),
      valor: r.total == 0 ? 0 : r.listos / r.total,
      tamano: angosto ? 150 : 200,
      grosor: angosto ? 14 : 18,
      color: Colors.white,
      fondo: Colors.white.withValues(alpha: 0.22),
      centro: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${r.porciento} %',
            key: const Key('este-mes-porciento'),
            style: AppTypography.heading1.copyWith(
              color: Colors.white,
              fontSize: angosto ? 38 : 52,
              fontWeight: FontWeight.w800,
              height: 1.05,
            ),
          ),
          Text(
            '${r.listos} de ${r.total} listos',
            key: const Key('este-mes-listos-de'),
            style: AppTypography.body.copyWith(color: Colors.white, fontSize: angosto ? 14 : 16),
          ),
        ],
      ),
    );

    final cuentas = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        _Cuenta(llave: const Key('este-mes-cuenta-faltan'), numero: r.faltan, texto: 'faltan', blanca: true, chica: angosto),
        _Cuenta(llave: const Key('este-mes-cuenta-revision'), numero: r.enRevision, texto: 'en revisión', chica: angosto),
        _Cuenta(llave: const Key('este-mes-cuenta-listos'), numero: r.listos, texto: 'listos', chica: angosto),
      ],
    );

    final subir = FilledButton(
      key: const Key('este-mes-subir'),
      onPressed: alSubir,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: ColoresDeCumple.verde,
        disabledBackgroundColor: Colors.white.withValues(alpha: 0.5),
        minimumSize: Size(angosto ? double.infinity : 0, 0),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md + 2),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdRadius),
        textStyle: AppTypography.bodyStrong.copyWith(fontSize: 18),
      ),
      child: const Text('Subir documentos'),
    );

    return Container(
      padding: EdgeInsets.all(angosto ? AppSpacing.lg : AppSpacing.xl),
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: AppRadius.lgRadius,
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF1B7440), ColoresDeCumple.verde, Color(0xFF2E9E5B)],
          stops: [0, 0.55, 1],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // El círculo claro de fondo, como en la imagen aprobada.
          Positioned(
            right: angosto ? -120 : -60,
            top: angosto ? -60 : -90,
            child: IgnorePointer(
              child: Container(
                width: angosto ? 320 : 380,
                height: angosto ? 320 : 380,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.07)),
              ),
            ),
          ),
          if (angosto)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                Row(
                  children: [
                    anillo,
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(titulo, style: AppTypography.heading2.copyWith(color: Colors.white, fontSize: 22)),
                          const SizedBox(height: AppSpacing.xxs),
                          detalle,
                        ],
                      ),
                    ),
                  ],
                ),
                cuentas,
                subir,
              ],
            )
          else
            Row(
              children: [
                anillo,
                const SizedBox(width: AppSpacing.xxl),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titulo, style: AppTypography.heading1.copyWith(color: Colors.white, fontSize: 32)),
                      const SizedBox(height: AppSpacing.xs),
                      detalle,
                      const SizedBox(height: AppSpacing.lg),
                      cuentas,
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xl),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    subir,
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: 240,
                      child: Text(
                        'Puedes elegir varios archivos a la vez: PDF, XML, Excel o ZIP',
                        textAlign: TextAlign.center,
                        style: AppTypography.body.copyWith(color: claro),
                      ),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Cuenta extends StatelessWidget {
  const _Cuenta({required this.llave, required this.numero, required this.texto, this.blanca = false, this.chica = false});

  final Key llave;
  final int numero;
  final String texto;

  /// «2 faltan» va en blanco con el número en rojo, para que se vea primero.
  final bool blanca;

  /// En el teléfono, más angosta para que quepan las tres en una línea.
  final bool chica;

  @override
  Widget build(BuildContext context) {
    final rojo = blanca && numero > 0;
    return Container(
      key: llave,
      padding: EdgeInsets.symmetric(horizontal: chica ? AppSpacing.sm : AppSpacing.lg, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: rojo ? Colors.white : Colors.white.withValues(alpha: 0.14),
        borderRadius: AppRadius.mdRadius,
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$numero',
              style: TextStyle(fontSize: chica ? 20 : 24, fontWeight: FontWeight.w800, color: rojo ? TonosDeCumple.rojo : Colors.white),
            ),
            TextSpan(
              text: '  $texto',
              style: TextStyle(fontSize: chica ? 14 : 16, color: rojo ? TonosDeCumple.rojo : Colors.white),
            ),
          ],
        ),
      ),
    );
  }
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

/// Las secciones del mes, en este orden.
enum _Grupo {
  detiene('Falta y detiene el pago', TonosDeCumple.rojo, TonosDeCumple.rojoSuave, Color(0xFF9B1C1C)),
  falta('Falta, pero no detiene el pago', TonosDeCumple.ambar, TonosDeCumple.ambarSuave, Color(0xFF8A4B06)),
  revision('En revisión', TonosDeCumple.azul, TonosDeCumple.azulSuave, Color(0xFF1E3A8A)),
  listo('Listo', ColoresDeCumple.verde, TonosDeCumple.verdeSuave, Color(0xFF14532D));

  const _Grupo(this.titulo, this.color, this.fondo, this.tinta);

  final String titulo;
  final Color color;
  final Color fondo;
  final Color tinta;

  bool get esFalta => this == detiene || this == falta;
}

/// Una sección: su encabezado de color con cuántos son, y sus renglones.
class _Seccion extends StatefulWidget {
  const _Seccion({
    required this.grupo,
    required this.cuenta,
    required this.nota,
    required this.angosto,
    required this.hijos,
    this.dosColumnas = false,
    this.cuantosSeVen,
    super.key,
  });

  final _Grupo grupo;
  final int cuenta;
  final String nota;
  final bool angosto;
  final List<Widget> hijos;
  final bool dosColumnas;

  /// En el teléfono, «Listo» enseña sólo los primeros y «y 4 más · Ver todos».
  final int? cuantosSeVen;

  @override
  State<_Seccion> createState() => _SeccionState();
}

class _SeccionState extends State<_Seccion> {
  bool _todos = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.grupo;
    final borde = context.colors.borderSubtle;
    final limite = widget.cuantosSeVen;
    final visibles = !_todos && limite != null && widget.hijos.length > limite + 1
        ? widget.hijos.take(limite).toList()
        : widget.hijos;
    final ocultos = widget.hijos.length - visibles.length;

    Widget conLinea(Widget w) => DecoratedBox(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: borde))),
      child: w,
    );

    final Widget cuerpo;
    if (widget.dosColumnas && visibles.length > 1) {
      final mitad = (visibles.length + 1) ~/ 2;
      cuerpo = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final w in visibles.take(mitad)) conLinea(w)],
            ),
          ),
          Container(width: 1, color: borde),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border(left: BorderSide(color: borde))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final w in visibles.skip(mitad)) conLinea(w)],
              ),
            ),
          ),
        ],
      );
    } else {
      cuerpo = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final w in visibles) conLinea(w)],
      );
    }

    final titulo = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(color: g.color, borderRadius: BorderRadius.circular(999)),
          child: Text('${widget.cuenta}', style: AppTypography.bodyStrong.copyWith(color: Colors.white)),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(g.titulo, style: AppTypography.heading3.copyWith(color: g.tinta, fontSize: 21)),
        ),
      ],
    );
    final nota = Text(
      widget.nota,
      style: AppTypography.body.copyWith(color: context.colors.textMuted, fontSize: widget.angosto ? 15 : 16),
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: g.fondo,
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: widget.angosto ? AppSpacing.md : AppSpacing.lg,
            ),
            child: widget.angosto
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpacing.xs, children: [titulo, nota])
                : Row(children: [Expanded(child: titulo), const SizedBox(width: AppSpacing.md), Flexible(child: nota)]),
          ),
          cuerpo,
          if (ocultos > 0)
            conLinea(
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                  child: TextButton(
                    key: Key('este-mes-ver-mas-${g.name}'),
                    onPressed: () => setState(() => _todos = true),
                    child: Text('y $ocultos más · Ver todos'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Un documento: en su sección, con lo que hace falta a la vista; al abrirlo, sus partes
/// (cada una con su formato, lo subido con «Quitar» y «Subir aquí»).
class _RenglonDeDocumento extends StatelessWidget {
  const _RenglonDeDocumento({
    required this.documento,
    required this.cliente,
    required this.periodo,
    required this.grupo,
    required this.angosto,
    required this.hoy,
    required this.mostrarCliente,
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
  final _Grupo grupo;
  final bool angosto;
  final DateTime hoy;

  /// Con varios clientes, cada renglón dice de quién es.
  final bool mostrarCliente;
  final ValueChanged<String> alAbrir;
  final _AlQuitar alQuitar;
  final _AlSubirAqui alSubir;

  /// CU-8A: en el «Contrato firmado», lo que Cumple leyó y falta confirmar.
  final _AvisoDelContrato? contrato;

  /// CU-8B: en la «Lista de trabajadores», la que armó Cumple para confirmarla.
  final _ListaDelServicio? lista;

  /// La parte que lleva cuenta («1 de 4» recibos), si le faltan.
  ParteDeDocumento? get _conCuenta => documento.partes
      .where((p) => p.cuenta != null && (p.recibidos ?? 0) < (p.esperados ?? 0))
      .firstOrNull;

  /// A dónde va el botón del renglón: la primera parte que falta (nunca la lista que arma Cumple).
  ParteDeDocumento? get _parteQueFalta =>
      _conCuenta ?? documento.partes.where((p) => !p.deLaPlantilla && !p.aceptada).firstOrNull;

  /// El primer archivo rechazado con su motivo, en palabras.
  String? get _motivo => [
    for (final p in documento.partes)
      for (final a in p.archivos)
        if (a.veredicto == 'rechazado' && a.motivo != null) a.motivo!,
  ].firstOrNull;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final d = documento;
    final rechazado = d.estado == EstadoDeDocumento.rechazado;
    final cuenta = _conCuenta;
    final esperados = cuenta?.esperados ?? 0;
    final recibidos = cuenta?.recibidos ?? 0;
    final parte = grupo.esFalta && cliente.puedeEntregar ? _parteQueFalta : null;
    final lugar = d.alcance == 'empresa' ? null : _lugar(d.alcance, d.estadoDeLaRepublica);
    final archivos = [for (final p in d.partes) ...p.archivos];
    final partesQueFaltan = d.partes.where((p) => !p.aceptada && p.obligatoria).length;

    final subtitulo = [
      if (mostrarCliente) cliente.nombre,
      if (lugar != null) lugar,
      if (cuenta != null)
        '$esperados recibos este mes · ${esperados - recibidos == 1 ? 'falta 1' : 'faltan ${esperados - recibidos}'}',
      if (grupo.esFalta && cuenta == null && !rechazado)
        [
          d.pideLaLey ? 'Lo pide la ley' : 'Lo pide tu cliente',
          if (partesQueFaltan > 1) 'faltan $partesQueFaltan partes',
        ].join(' · '),
      // Cualquier parte que lleve cuenta (recibos, comprobantes del banco…) la dice aunque ya
      // esté completa: «4 de 4», no sólo «Listo».
      for (final p in d.partes)
        if (p.cuenta != null && !identical(p, cuenta)) '${p.nombre}: ${p.cuenta}',
      if (grupo == _Grupo.revision && archivos.isNotEmpty)
        archivos.length == 1 ? archivos.single.nombre : '${archivos.length} archivos',
    ].join(' · ');

    // «1 de 4 recibidos» grande, o el «!» de lo rechazado.
    final Widget? indicador = switch ((cuenta, rechazado)) {
      (final c?, _) => Column(
        key: Key('cumple-cuenta-grande-${c.codigo}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$recibidos de $esperados',
            style: AppTypography.heading2.copyWith(color: TonosDeCumple.rojo, fontWeight: FontWeight.w800, fontSize: 26),
          ),
          Text('recibidos', style: AppTypography.caption.copyWith(color: colors.textMuted, fontSize: 13)),
        ],
      ),
      (_, true) => Text(
        '!',
        style: AppTypography.heading1.copyWith(color: TonosDeCumple.rojo, fontWeight: FontWeight.w900, fontSize: 34),
      ),
      _ when grupo.esFalta => Icon(Icons.upload_file_outlined, color: grupo.color, size: 28),
      _ => null,
    };

    Widget segmento(int i) => Container(
      width: angosto ? null : 64,
      height: 7,
      decoration: BoxDecoration(
        color: i < recibidos ? ColoresDeCumple.verdeClaro : TonosDeCumple.grisSuave,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    final Widget? barra = cuenta == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: esperados <= 12
                ? Row(
                    spacing: 6,
                    children: [
                      for (var i = 0; i < esperados; i++) angosto ? Expanded(child: segmento(i)) : segmento(i),
                    ],
                  )
                : ClipRRect(
                    borderRadius: AppRadius.smRadius,
                    child: LinearProgressIndicator(
                      value: recibidos / esperados,
                      minHeight: 7,
                      color: ColoresDeCumple.verdeClaro,
                      backgroundColor: TonosDeCumple.grisSuave,
                    ),
                  ),
          );

    final textoDelMotivo = rechazado ? _motivo : null;
    final Widget? motivo = textoDelMotivo == null
        ? null
        : Container(
            margin: const EdgeInsets.only(top: AppSpacing.xs),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
            decoration: const BoxDecoration(
              color: TonosDeCumple.rojoSuave,
              border: Border(left: BorderSide(color: TonosDeCumple.rojo, width: 3)),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Motivo: ',
                    style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF9B1C1C)),
                  ),
                  TextSpan(text: textoDelMotivo),
                ],
              ),
              key: Key('este-mes-motivo-${d.codigo}'),
              style: AppTypography.body.copyWith(fontSize: 15),
            ),
          );

    final nombre = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xxs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(d.nombre, style: AppTypography.bodyStrong.copyWith(fontSize: 17)),
        if (rechazado)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
            decoration: BoxDecoration(color: TonosDeCumple.rojoSuave, borderRadius: BorderRadius.circular(999)),
            child: Text('Rechazado', style: AppTypography.body.copyWith(color: TonosDeCumple.rojo)),
          ),
      ],
    );

    final centro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        nombre,
        if (subtitulo.isNotEmpty)
          Text(subtitulo, style: AppTypography.body.copyWith(color: colors.textMuted, fontSize: 15)),
        if (barra != null) barra,
        if (motivo != null) motivo,
      ],
    );

    final limite = d.fechaLimite;
    final vencido = limite != null && limite.isBefore(DateTime(hoy.year, hoy.month, hoy.day));
    final Widget? fecha = grupo.esFalta && limite != null
        ? Column(
            crossAxisAlignment: angosto ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                vencido ? 'Venció el' : 'Entrega a más tardar',
                style: AppTypography.body.copyWith(color: colors.textMuted, fontSize: 15),
              ),
              Text(diaCorto(limite), style: AppTypography.bodyStrong.copyWith(color: grupo.color, fontSize: 16)),
            ],
          )
        : null;

    final Widget? boton = parte == null
        ? null
        : FilledButton(
            key: Key('este-mes-subir-${cliente.ligaId}-${d.codigo}-${d.estadoDeLaRepublica ?? ''}'),
            onPressed: () => alSubir(
              ligaId: cliente.ligaId,
              regla: d.codigo,
              parte: parte.codigo,
              tipos: parte.tipos,
              periodo: periodo,
            ),
            style: FilledButton.styleFrom(
              backgroundColor: ColoresDeCumple.verde,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdRadius),
              textStyle: AppTypography.bodyStrong.copyWith(fontSize: 16),
            ),
            child: Text(switch (parte) {
              _ when identical(parte, cuenta) => 'Subir los ${esperados - recibidos}',
              _ when rechazado => 'Subir otra',
              _ => 'Subir',
            }),
          );

    final Widget? chip = switch (grupo) {
      _Grupo.revision => const _Chip(
        texto: 'Recibido · falta verificar',
        color: TonosDeCumple.azul,
        fondo: TonosDeCumple.azulSuave,
      ),
      _Grupo.listo => const _Chip(texto: 'Verificado', color: ColoresDeCumple.verde, fondo: TonosDeCumple.verdeSuave),
      _ => null,
    };
    final documentoId = d.documentoId;
    final Widget? ver = grupo == _Grupo.revision && documentoId != null
        ? OutlinedButton(
            key: Key('este-mes-ver-$documentoId'),
            onPressed: () => alAbrir(documentoId),
            style: OutlinedButton.styleFrom(
              foregroundColor: ColoresDeCumple.verde,
              side: const BorderSide(color: ColoresDeCumple.verde, width: 1.5),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
              shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdRadius),
              textStyle: AppTypography.bodyStrong.copyWith(fontSize: 16),
            ),
            child: const Text('Ver'),
          )
        : null;

    final acciones = <Widget>[
      if (fecha != null) fecha,
      if (chip != null) chip,
      if (boton != null) boton,
      if (ver != null) ver,
    ];

    final Widget titulo = angosto
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              if (cuenta != null)
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$recibidos de $esperados',
                        style: const TextStyle(color: TonosDeCumple.rojo, fontWeight: FontWeight.w800, fontSize: 26),
                      ),
                      TextSpan(text: '  recibidos', style: TextStyle(color: colors.textMuted, fontSize: 14)),
                    ],
                  ),
                  key: Key('cumple-cuenta-grande-${cuenta.codigo}'),
                )
              else if (rechazado && indicador != null)
                indicador,
              centro,
              if (acciones.isNotEmpty)
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: acciones,
                ),
            ],
          )
        : Row(
            children: [
              if (grupo.esFalta) SizedBox(width: 96, child: Center(child: indicador)),
              Expanded(child: centro),
              if (acciones.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.md),
                Row(mainAxisSize: MainAxisSize.min, spacing: AppSpacing.md, children: acciones),
              ],
            ],
          );

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.fromLTRB(
          grupo.esFalta && !angosto ? AppSpacing.xs : AppSpacing.xl,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        childrenPadding: EdgeInsets.fromLTRB(
          grupo.esFalta && !angosto ? 96 + AppSpacing.xs : AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.md,
        ),
        expandedAlignment: Alignment.centerLeft,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: titulo,
        children: [
          Text(
            [
              d.pideLaLey ? 'Lo pide la ley' : 'Lo pide tu cliente',
              d.detienePago ? 'detiene el pago' : 'no detiene el pago',
              if (limite != null) 'entrega a más tardar el ${diaDe(limite)}',
            ].join(' · '),
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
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
              alQuitar: documentoId == null ? null : (a) => alQuitar(documentoId, a.id, a.nombre),
            ),
            if ((p.deLaPlantilla, lista) case (true, final l?)) l(cliente.ligaId, cliente.puedeEntregar),
          ],
          if ((contrato, documentoId) case (final aviso?, final id?) when d.codigo == 'contrato_servicio')
            aviso(cliente.ligaId, () => alAbrir(id)),
          if (documentoId != null)
            Align(
              alignment: Alignment.centerRight,
              child: RisegButton(
                label: rechazado ? 'Ver qué hacer' : 'Ver el documento',
                variant: rechazado ? RisegButtonVariant.primary : RisegButtonVariant.secondary,
                onPressed: () => alAbrir(documentoId),
              ),
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.texto, required this.color, required this.fondo});

  final String texto;
  final Color color;
  final Color fondo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
    decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
    child: Text(texto, style: AppTypography.body.copyWith(color: color, fontSize: 15.5)),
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
                      // Que se sepa que el selector deja marcar varios (Ctrl o Mayús + clic).
                      : 'Formato: ${parte.formatos}. Puedes elegir varios archivos a la vez.',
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

/// Lo que subió y Cumple no supo dónde va: «Ver», «Quitar» (con motivo) y «¿Qué documento es?».
class _SinColocar extends StatelessWidget {
  const _SinColocar({
    required this.archivos,
    required this.alElegir,
    required this.alVer,
    required this.alQuitar,
    this.alReintentar,
    this.angosto = false,
  });

  final List<ArchivoSinColocar> archivos;
  final Future<void> Function(String archivoId, String nombre) alElegir;
  final Future<void> Function(String archivoId, String nombre) alVer;
  final Future<void> Function(String archivoId, String nombre) alQuitar;

  /// «Volver a intentar»: nulo mientras se intenta.
  final Future<void> Function()? alReintentar;
  final bool angosto;

  @override
  Widget build(BuildContext context) {
    final borde = context.colors.borderSubtle;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(color: borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: TonosDeCumple.ambarSuave,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(color: TonosDeCumple.ambar, borderRadius: BorderRadius.circular(999)),
                      child: Text('${archivos.length}', style: AppTypography.bodyStrong.copyWith(color: Colors.white)),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      'Archivos sin acomodar',
                      style: AppTypography.heading3.copyWith(color: const Color(0xFF8A4B06), fontSize: 21),
                    ),
                  ],
                ),
                Text(
                  'No supimos qué documento es cada uno. Dinos tú y lo revisamos, o vuelve a intentar: '
                  'si cambió lo que pide la ley, quizá ya los reconozcamos.',
                  style: AppTypography.body.copyWith(color: context.colors.textMuted, fontSize: 15),
                ),
                const SizedBox(height: AppSpacing.xs),
                OutlinedButton.icon(
                  key: const Key('sin-colocar-reintentar'),
                  onPressed: alReintentar,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Volver a intentar'),
                ),
              ],
            ),
          ),
          for (final a in archivos)
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: borde))),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.sm),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.xs,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.help_outline, color: context.colors.textMuted),
                      const SizedBox(width: AppSpacing.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(a.nombre, style: AppTypography.bodyStrong.copyWith(fontSize: 16)),
                          Text('Subido el ${diaDe(a.subido)}', style: AppTypography.caption),
                        ],
                      ),
                    ],
                  ),
                  Wrap(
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
                        style: TextButton.styleFrom(foregroundColor: TonosDeCumple.rojo),
                        child: const Text('Quitar'),
                      ),
                      RisegButton(
                        label: '¿Qué documento es?',
                        size: RisegButtonSize.compact,
                        onPressed: () => alElegir(a.id, a.nombre),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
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
        // REP (0134): en el «Complemento de pago», cada factura PPD pagada ese mes y su complemento.
        if ((doc.reglaCodigo, doc.ligaId) case ('complemento_pago', final liga?))
          ComplementosDePagoTarjeta(
            key: ValueKey('rep-${doc.id}'),
            repositorio: widget.repositorio,
            empresaId: widget.empresaId,
            ligaId: liga,
            delCliente: false,
            periodo: doc.periodo,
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

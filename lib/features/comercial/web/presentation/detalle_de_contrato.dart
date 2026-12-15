import 'package:flutter/material.dart';

import '../../../../app/shell/se_cierra_al_cambiar_la_direccion.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/rechazo_del_servidor.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/contratos_repositorio_http.dart';
import '../modelos/contrato.dart';
import 'aviso_de_la_fecha_limite.dart';
import 'dialogo_de_convenio.dart';
import 'estatus_de_contrato_en_pantalla.dart';
import 'insignia_de_contrato.dart';

/// Abre el expediente del contrato. Devuelve **`true` si algo cambió** y hay que recargar la
/// sección —se vinculó, se desvinculó, se registró un convenio o se eliminó el borrador—.
///
/// 🔑 **LA HOJA LA EMPUJA ESTE ARCHIVO**, igual que el panel: una hoja modal no vive en el
/// historial del router, así que quien la abre declara [SeCierraAlCambiarLaDireccion] o se
/// quedaría encima de la pantalla nueva.
Future<bool> abrirDetalleDeContrato(
  BuildContext context, {
  required ContratosRepositorioHttp repositorio,
  required String empresaId,
  required Contrato contrato,
  required DiaDeNegocio hoy,
  required GuardiaDeSalida guardia,
  bool puedeAdministrar = false,
  List<ServicioDelCliente>? serviciosDelCliente,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DetalleDeContrato(
        repositorio: repositorio,
        empresaId: empresaId,
        contrato: contrato,
        hoy: hoy,
        guardia: guardia,
        puedeAdministrar: puedeAdministrar,
        serviciosDelCliente: serviciosDelCliente,
      ),
    ) ??
    false;

/// Un servicio del cliente tal como lo necesita el detalle.
///
/// ⚠️ **Lleva `activo` porque son DOS preguntas distintas y una sola lista:** para **nombrar**
/// un vínculo hacen falta todos —un contrato cubrió un servicio que hoy está terminado, y el
/// id crudo no le dice nada a nadie—, y para **ofrecer qué vincular** sólo los activos.
///
/// Y lleva **`termino`** porque la misma lista contesta la pregunta de la que sale cada precio
/// al renovar: si el término de ese servicio ya pasó, se parte de lo último que cobró.
///
/// Y **`inicio`** porque un contrato no cubre a un servicio antes de que el servicio exista.
typedef ServicioDelCliente = ({
  String id,
  String codigo,
  String nombre,
  bool activo,
  DiaDeNegocio? inicio,
  DiaDeNegocio? termino,
});

/// **El expediente del contrato**: el papel entero, su cadena, lo que cubre y sus convenios.
///
/// ## Por qué es una hoja y no una dirección propia
///
/// Porque **un contrato siempre es de alguien** —decisión del dueño del 2-dic-2026— y se llega
/// a él desde su cliente. Una dirección propia obligaría a contestar «¿de quién es éste?» en
/// cada visita, que es la pregunta que el expediente del cliente ya tiene contestada.
///
/// ## Lo que enseña, y el escritorio no tenía
///
/// 🚫 En RISEG ONE no existe nada de esto: el servicio llevaba un **texto libre** llamado
/// «referencia contractual». Aquí están el folio, la vigencia **pactada y la efectiva** —que
/// un convenio separa—, la cadena de renovaciones, **qué servicios cubre y hasta cuándo los
/// cubrió**, y los convenios uno por uno.
///
/// <b>Importa `design_system_web.dart`, NUNCA el barrel completo</b>, que exporta un
/// componente con `dart:io` y rompería la build web.
class DetalleDeContrato extends StatefulWidget {
  const DetalleDeContrato({
    required this.repositorio,
    required this.empresaId,
    required this.contrato,
    required this.hoy,
    required this.guardia,
    this.puedeAdministrar = false,
    this.serviciosDelCliente,
    super.key,
  });

  final ContratosRepositorioHttp repositorio;
  final String empresaId;

  /// El contrato con el que se abrió. **La hoja lo relee** en cuanto algo lo mueve —un
  /// convenio cambia su fin efectivo—, así que esto es el punto de partida y no la verdad.
  final Contrato contrato;

  final DiaDeNegocio hoy;
  final GuardiaDeSalida guardia;

  /// Vincular, desvincular, registrar convenio y eliminar un borrador.
  final bool puedeAdministrar;

  /// **Todos** los servicios del cliente, para nombrar los vínculos y ofrecer qué vincular.
  ///
  /// ⚠️ **Nulo y vacío no significan lo mismo:** nulo es «no hay de dónde listarlos» —y
  /// entonces un vínculo se enseña sin nombre en vez de con un id— y vacío es «este cliente
  /// no tiene servicios».
  final List<ServicioDelCliente>? serviciosDelCliente;

  @override
  State<DetalleDeContrato> createState() => _DetalleDeContratoState();
}

class _DetalleDeContratoState extends State<DetalleDeContrato>
    with SeCierraAlCambiarLaDireccion<DetalleDeContrato> {
  late Contrato _contrato = widget.contrato;

  List<VinculoDeServicio>? _vinculos;
  List<ConvenioModificatorio>? _convenios;
  List<Contrato>? _renovaciones;

  /// El contrato al que **éste** renueva, leído sólo si lo hay: su folio es lo que se enseña,
  /// y el modelo sólo trae el id.
  Contrato? _predecesor;

  Failure? _fallo;
  bool _cargando = true;

  /// Si algo cambió, para que la sección recargue al cerrar.
  bool _algoCambio = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final id = _contrato.id;

    // LAS TRES LISTAS A LA VEZ: son tres rutas distintas y ninguna depende de otra, así que
    // pedirlas en fila sólo haría esperar tres veces.
    final (vinculos, convenios, renovaciones) = await (
      widget.repositorio.servicios(
        empresaId: widget.empresaId,
        contratoId: id,
        // CON LOS DESVINCULADOS: saber qué cubrió un contrato y hasta cuándo es justo lo que
        // se le pregunta después.
        todos: true,
      ),
      widget.repositorio.convenios(empresaId: widget.empresaId, contratoId: id),
      widget.repositorio.renovaciones(
        empresaId: widget.empresaId,
        contratoId: id,
      ),
    ).wait;

    final predecesor = _contrato.renuevaAlContratoId == null
        ? null
        : await widget.repositorio.contrato(
            empresaId: widget.empresaId,
            contratoId: _contrato.renuevaAlContratoId!,
          );

    if (!mounted) return;

    setState(() {
      _cargando = false;

      // 🚫 EL PRIMER FALLO MANDA Y NO SE PINTA MEDIA HOJA: con los convenios caídos, una
      // vigencia efectiva sin su convenio se lee como un dato y es una media verdad.
      _fallo = [
        vinculos,
        convenios,
        renovaciones,
      ].map((r) => r.when(ok: (_) => null, failure: (f) => f)).firstWhere(
        (f) => f != null,
        orElse: () => null,
      );

      _vinculos = vinculos.when(ok: (v) => v, failure: (_) => null);
      _convenios = convenios.when(ok: (c) => c, failure: (_) => null);
      _renovaciones = renovaciones.when(ok: (r) => r, failure: (_) => null);

      // EL PREDECESOR NO TUMBA LA HOJA: sin él se dice «renueva a otro contrato» en vez de
      // su folio, que es menos cierto pero no es falso.
      _predecesor = predecesor?.when(ok: (c) => c, failure: (_) => null);
    });
  }

  /// El nombre de un servicio por su id, o nulo si no hay de dónde sacarlo.
  ServicioDelCliente? _servicio(String id) {
    for (final s in widget.serviciosDelCliente ?? const <ServicioDelCliente>[]) {
      if (s.id == id) return s;
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: colors.surfaceSunken,
        child: SizedBox(
          width: 560,
          height: double.infinity,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _cabecera(),
                const SizedBox(height: AppSpacing.lg),

                Expanded(
                  child: _cargando
                      ? const Center(child: CircularProgressIndicator())
                      : SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_fallo case final f?) ...[
                                Text(
                                  'No se pudo leer todo el contrato: ${f.message}',
                                  style: AppTypography.caption.copyWith(
                                    color: colors.error,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                RisegButton(
                                  label: 'Intentar de nuevo',
                                  variant: RisegButtonVariant.secondary,
                                  size: RisegButtonSize.compact,
                                  onPressed: _cargar,
                                ),
                                const SizedBox(height: AppSpacing.lg),
                              ],

                              _elPapel(),
                              const SizedBox(height: AppSpacing.lg),
                              _laCadena(),
                              const SizedBox(height: AppSpacing.lg),
                              _losServicios(),
                              const SizedBox(height: AppSpacing.lg),
                              _losConvenios(),
                            ],
                          ),
                        ),
                ),

                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    // 🚫 ELIMINAR SÓLO EN UN BORRADOR, y es el único borrado físico del
                    // dominio: alcanza a algo que nunca estuvo vigente.
                    if (widget.puedeAdministrar && _contrato.esBorrador) ...[
                      RisegButton(
                        key: const Key('contrato-eliminar-borrador'),
                        label: 'Eliminar borrador',
                        variant: RisegButtonVariant.danger,
                        onPressed: _eliminar,
                      ),
                      const Spacer(),
                    ],
                    RisegButton(
                      label: 'Cerrar',
                      variant: RisegButtonVariant.secondary,
                      onPressed: () =>
                          Navigator.of(context).pop(_algoCambio),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // Cabecera
  // =========================================================================

  Widget _cabecera() {
    final temporal = insigniaDeContrato(
      // 🚫 SIN INSIGNIA ANTES QUE CON UNA INVENTADA: un código que esta build no conozca
      // deja la cabecera sin etiqueta temporal, y el estatus de al lado sigue diciendo la
      // verdad.
      condicion:
          _contrato.condicionTemporal ?? CondicionTemporalDeContrato.borrador,
      finEfectivo: _contrato.finEfectivo,
      folioDelSucesor: _contrato.folioDelSucesor,
      hoy: widget.hoy,
      // «Termina el …» en vez de «Vence en N días» cuando la terminación ya está decidida
      // y todavía no llega (dueño, 10-dic-2026).
      terminacionPendiente: _contrato.terminacionPendiente(widget.hoy),
      canceladoAntesDeEmpezar: _contrato.canceladoAntesDeEmpezar,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_contrato.codigo, style: AppTypography.heading2),
        const SizedBox(height: AppSpacing.xxs),
        Text(_contrato.titulo, style: AppTypography.body),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            // EL TONO SALE DE `tonoDelEstatus` y LA ETIQUETA DE
            // `estatusDeContratoEnPantalla` (H16 y H17), que es la misma pieza que usa la
            // fila del listado: leer la columna cruda aquí dejaría el expediente diciendo
            // «Terminado» mientras la fila dice «Activo», y es el mismo contrato.
            if (estatusDeContratoEnPantalla(_contrato, widget.hoy) case final e?)
              RisegStatusBadge(label: e.etiqueta, tone: e.tono, icon: e.icono),
            // CP-17 · LA ETIQUETA TAMBIÉN AQUÍ, no sólo en la lista del cliente: quien abre
            // el contrato para decidir si lo renueva tiene que ver que vence sin volver.
            if (temporal != null) temporal.pintar(),
          ],
        ),

        // LA FECHA LÍMITE PARA AVISAR, CON SU URGENCIA (decisión (d)). Va en la cabecera y
        // no sólo como un dato de «El papel»: ahí abajo es un campo que se consulta, y aquí
        // es parte de en qué estado está este contrato hoy.
        if (avisoDeLaFechaLimite(
          fechaDeAviso: _contrato.fechaDeAviso,
          condicion: _contrato.condicionTemporal,
          folioDelSucesor: _contrato.folioDelSucesor,
          hoy: widget.hoy,
          terminacionPendiente: _contrato.terminacionPendiente(widget.hoy),
        ) case final aviso?) ...[
          const SizedBox(height: AppSpacing.xs),
          aviso.enPantalla(context),
        ],
      ],
    );
  }

  // =========================================================================
  // El papel
  // =========================================================================

  Widget _elPapel() => _Bloque(
    titulo: 'El papel',
    children: [
      _Dato('Firma', _dia(_contrato.firma)),
      _Dato('Primer día de vigencia', _dia(_contrato.inicio)),
      // 🔑 LAS DOS FECHAS DE FIN, Y SEPARADAS: la pactada es el dato del papel y la efectiva
      // es la que rige. Un convenio mueve la segunda y NO sobrescribe la primera, así que
      // enseñar sólo una perdería el hecho de que hubo convenio.
      _Dato(
        'Último día pactado',
        _contrato.finPactado == null ? 'Sin término' : _dia(_contrato.finPactado),
      ),
      // 🔑 **H17 · UN CANCELADO NO TIENE «último día efectivo» QUE SIGNIFIQUE ALGO.** Por
      // construcción cae el día ANTERIOR al inicio, así que esa fecha sola se lee como un
      // periodo al revés —«empieza el 31, acaba el 30»—. Se dice el hecho y no la fecha.
      if (_contrato.canceladoAntesDeEmpezar)
        const _Dato(
          'Cancelado',
          'No rigió ningún día: se canceló antes de que empezara.',
        )
      else if (_contrato.finEfectivo != _contrato.finPactado)
        _Dato(
          'Último día efectivo',
          _contrato.finEfectivo == null
              ? 'Sin término'
              : _dia(_contrato.finEfectivo),
        ),
      _Dato(
        'Plazo de aviso pactado',
        _contrato.diasDeAviso == null
            ? 'No se pactó'
            : '${_contrato.diasDeAviso} días'
                  '${_contrato.fechaDeAviso == null ? '' : ', hasta el ${fechaDeNegocioCorta(_contrato.fechaDeAviso!)}'}',
      ),
      _Dato(
        'Renovación automática',
        _contrato.renovacionAutomatica ? 'Sí' : 'No',
      ),
      if (_contrato.terminadoEn case final cuando?)
        _Dato(
          'Terminado',
          'El ${fechaDeNegocioCorta(cuando)}'
              '${_contrato.motivoDeTerminacion == null ? '' : ' · ${_contrato.motivoDeTerminacion}'}',
        ),
      if (_contrato.observaciones case final notas?)
        if (notas.trim().isNotEmpty) _Dato('Observaciones', notas),
    ],
  );

  // =========================================================================
  // La cadena
  // =========================================================================

  Widget _laCadena() {
    final renovaciones = _renovaciones ?? const <Contrato>[];

    return _Bloque(
      titulo: 'La cadena del papel',
      children: [
        if (_contrato.renuevaAlContratoId != null)
          _Dato(
            'Renueva a',
            // SIN EL FOLIO SE DICE QUE RENUEVA, no se calla: callarlo escondería la mitad
            // de la cadena por no haber podido leer una fila.
            _predecesor?.codigo ?? 'otro contrato',
          ),

        if (renovaciones.isEmpty)
          Text(
            // 🚫 NO SE DICE «NO SE HA RENOVADO» EN UN TERMINADO: un contrato terminado no
            // espera renovación, y el texto mandaría a buscar una que nadie va a capturar.
            _contrato.estatus == EstatusDeContrato.terminado
                ? 'No lo renueva ningún contrato.'
                : 'Todavía no hay renovación capturada.',
            style: AppTypography.caption,
          )
        else
          for (final r in renovaciones)
            _Dato(
              'Lo renueva',
              '${r.codigo} · ${r.estatus?.nombre ?? r.estatusCrudo}'
              // ⚠️ UN SUCESOR EN BORRADOR SE DICE QUE ESTÁ SIN FIRMAR: mientras no se
              // active, nadie firmó nada que rija y este contrato sigue venciendo.
              '${r.esBorrador ? ' —capturado, sin activar—' : ''}',
            ),
      ],
    );
  }

  // =========================================================================
  // Los servicios que cubre
  // =========================================================================

  Widget _losServicios() {
    final vinculos = _vinculos ?? const <VinculoDeServicio>[];
    final vigentes = [
      for (final v in vinculos)
        if (v.vigente) v,
    ];
    final cerrados = [
      for (final v in vinculos)
        if (!v.vigente) v,
    ];

    return _Bloque(
      titulo: 'Qué servicios cubre',
      children: [
        if (vinculos.isEmpty)
          const Text(
            // 🚫 NO ES UNA FALTA: un contrato puede estar firmado y vigente antes de que su
            // cobertura se capture.
            'No cubre ningún servicio todavía. Se puede capturar después.',
            style: AppTypography.caption,
          ),

        for (final v in vigentes) _filaDeVinculo(v, cerrado: false),
        for (final v in cerrados) _filaDeVinculo(v, cerrado: true),

        if (widget.puedeAdministrar &&
            _contrato.estatus != EstatusDeContrato.terminado) ...[
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: RisegButton(
              key: const Key('contrato-vincular-servicio'),
              label: 'Cubrir otro servicio',
              icon: Icons.add,
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: _porVincular.isEmpty ? null : _vincular,
            ),
          ),
          if (_porVincular.isEmpty)
            Text(
              widget.serviciosDelCliente == null
                  ? 'No hay de dónde listar los servicios de este cliente.'
                  : 'Todos los servicios activos de este cliente ya están cubiertos por '
                        'este contrato.',
              style: AppTypography.caption,
            ),
        ],
      ],
    );
  }

  /// Desde cuándo cubre **de verdad**: el inicio del contrato, o el del servicio si empezó
  /// después.
  ///
  /// 🚫 **EL DÍA DE LA CAPTURA NO CUENTA** (dueño, 15-dic-2026: «si capturo un contrato que
  /// comenzó en enero sí debe decir que cubre desde enero»). Reemplaza la regla del 11-dic,
  /// que tomaba la más tardía entre el inicio y el día en que se vinculó. Sólo se usa el
  /// vínculo si el contrato todavía no tiene fecha de inicio.
  String _desdeCuandoCubre(VinculoDeServicio v) {
    final delContrato = _contrato.inicio ?? DiaDeNegocio.de(v.vinculadoEn);
    final delServicio = _servicio(v.servicioId)?.inicio;
    final desde = delServicio != null && delServicio.diasDesde(delContrato) > 0
        ? delServicio
        : delContrato;

    return '${desde.diasDesde(widget.hoy) > 0 ? 'Cubrirá' : 'Cubre'} desde el '
        '${fechaDeNegocioCorta(desde)}';
  }

  Widget _filaDeVinculo(VinculoDeServicio v, {required bool cerrado}) {
    final colors = context.colors;
    final servicio = _servicio(v.servicioId);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  servicio == null
                      // 🚫 NUNCA UN IDENTIFICADOR EN PANTALLA: no le dice nada a nadie.
                      ? 'Un servicio de este cliente'
                      : '${servicio.codigo} · ${servicio.nombre}',
                  style: AppTypography.body,
                ),
                Text(
                  cerrado
                      ? 'Desvinculado'
                            '${v.desvinculadoEn == null ? '' : ' el ${fechaDeNegocioCorta(DiaDeNegocio.de(v.desvinculadoEn!))}'}'
                      : _desdeCuandoCubre(v),
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
          if (!cerrado && widget.puedeAdministrar)
            RisegButton(
              key: Key('contrato-desvincular-${v.servicioId}'),
              label: 'Desvincular',
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: () => _desvincular(v),
            ),
        ],
      ),
    );
  }

  /// Los servicios **activos** del cliente que este contrato no cubre ya.
  List<ServicioDelCliente> get _porVincular {
    final cubiertos = {
      for (final v in _vinculos ?? const <VinculoDeServicio>[])
        if (v.vigente) v.servicioId,
    };

    return [
      for (final s in widget.serviciosDelCliente ?? const <ServicioDelCliente>[])
        if (s.activo && !cubiertos.contains(s.id)) s,
    ];
  }

  // =========================================================================
  // Los convenios
  // =========================================================================

  Widget _losConvenios() {
    final convenios = _convenios ?? const <ConvenioModificatorio>[];

    return _Bloque(
      titulo: 'Convenios modificatorios',
      children: [
        if (convenios.isEmpty)
          const Text('No tiene convenios.', style: AppTypography.caption),

        for (final c in convenios)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${c.secuencia}. ${c.titulo}',
                  style: AppTypography.bodyStrong,
                ),
                Text(
                  [
                    c.tipo,
                    if (c.firma case final f?) 'firmado el ${fechaDeNegocioCorta(f)}',
                    if (c.efectoDesde case final e?)
                      'efecto desde el ${fechaDeNegocioCorta(e)}',
                    if (c.nuevoFin case final n?)
                      'nuevo término el ${fechaDeNegocioCorta(n)}',
                  ].join(' · '),
                  style: AppTypography.caption,
                ),
                if (c.resumen case final resumen?)
                  if (resumen.trim().isNotEmpty)
                    Text(resumen, style: AppTypography.caption),
              ],
            ),
          ),

        // 🚫 SÓLO SOBRE UN CONTRATO ACTIVO: un borrador se corrige, y un terminado ya no se
        // modifica.
        if (widget.puedeAdministrar &&
            _contrato.estatus == EstatusDeContrato.activo) ...[
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: RisegButton(
              key: const Key('contrato-registrar-convenio'),
              label: 'Registrar convenio',
              icon: Icons.add,
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: _registrarConvenio,
            ),
          ),
        ],
      ],
    );
  }

  // =========================================================================
  // Las acciones
  // =========================================================================

  Future<void> _vincular() async {
    final elegido = await showDialog<ServicioDelCliente>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Text('Cubrir otro servicio'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  // ⚠️ SE DICE LA REGLA QUE SORPRENDE: un servicio puede estar cubierto por
                  // varios contratos, y lo que se rechaza es que dos se encimen.
                  'Un servicio puede estar cubierto por varios contratos consecutivos. Lo '
                  'que no se puede es que dos contratos con fechas que se encimen cubran '
                  'el mismo servicio.',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: AppSpacing.md),
                for (final s in _porVincular)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: RisegOpcion(
                      key: Key('contrato-elegir-servicio-${s.id}'),
                      titulo: '${s.codigo} · ${s.nombre}',
                      marcada: false,
                      alPulsar: () => Navigator.of(dialogo).pop(s),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogo).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );

    if (elegido == null || !mounted) return;

    // =======================================================================
    // CUBRIR CON UN PAPEL QUE YA NO ESTÁ VIGENTE PIDE CONFIRMACIÓN (Q2)
    // =======================================================================
    //
    // 🔑 **La confirmación la añadió el dueño el 2-dic-2026 al contestar Q2**, sobre una
    // propuesta que permitía vincular a un contrato vencido **a secas**: hace falta para
    // capturar historia —el caso Sportium—, pero **nunca es lo que se quiere por descuido**.
    // Faltaba, y la encontró él en pantalla el 10-dic (H6).
    //
    // ⚠️ **SE DICE LA CONSECUENCIA, que es lo que nadie espera:** el servicio **empieza a dar
    // el aviso ámbar** de «opera sin contrato vigente» en ese momento. Una confirmación que
    // sólo pregunte «¿seguro?» no informa de nada.
    //
    // 🚫 **SIN COMODÍN:** un estado nuevo del contrato tiene que romper aquí y decidirse, no
    // caer en una rama que lo deje pasar sin preguntar.
    final yaNoCubre = switch (_contrato.condicionTemporal) {
      CondicionTemporalDeContrato.vencida => true,
      // ⚠️ **ESTA RAMA NO SE ALCANZA HOY, y se queda escrita a propósito:** la sección de
      // cobertura esconde «Cubrir otro servicio» cuando el contrato está **terminado**, así
      // que por aquí sólo llega el vencido. El día que ese botón se abra, la confirmación ya
      // está decidida en vez de faltar otra vez.
      CondicionTemporalDeContrato.terminada => true,
      // Un BORRADOR y uno PRÓXIMO no sorprenden a nadie: el primero todavía no rige y el
      // segundo va a regir. Y el vigente es el caso normal.
      CondicionTemporalDeContrato.borrador => false,
      CondicionTemporalDeContrato.proxima => false,
      CondicionTemporalDeContrato.vigente => false,
      null => false,
    };

    if (yaNoCubre) {
      final fin = _contrato.finEfectivo;

      final confirmado = await RisegDialog.showConfirmation(
        context: context,
        title: 'Cubrir con un contrato que ya no está vigente',
        message:
            '${_contrato.codigo} '
            '${_contrato.condicionTemporal == CondicionTemporalDeContrato.terminada ? 'está terminado' : 'ya venció'}'
            '${fin == null ? '' : ' el ${fechaDeNegocioCorta(fin)}'}. Se puede cubrir '
            '«${elegido.nombre}» con él —así se captura un contrato que ya pasó—, y el '
            'servicio empezará a avisar que opera sin contrato vigente.',
        confirmLabel: 'Cubrirlo igual',
        cancelLabel: 'Cancelar',
      );

      if (confirmado != true || !mounted) return;
    }

    final resultado = await widget.repositorio.vincularServicio(
      empresaId: widget.empresaId,
      contratoId: _contrato.id,
      servicioId: elegido.id,
    );

    if (!mounted) return;

    await resultado.when(
      ok: (_) async {
        _algoCambio = true;
        await _recargarElContrato();
      },
      // EL MENSAJE NOMBRA EL OTRO CONTRATO cuando las fechas se encimen, que es lo único
      // accionable.
      failure: (f) async => mostrarRechazoDelServidor(context, f),
    );
  }

  Future<void> _desvincular(VinculoDeServicio v) async {
    final servicio = _servicio(v.servicioId);

    final confirmado = await RisegDialog.showConfirmation(
      context: context,
      title: 'Dejar de cubrir',
      message:
          '${servicio == null ? 'Este servicio' : '«${servicio.nombre}»'} deja de estar '
          'cubierto por ${_contrato.codigo}. La fila se cierra con la fecha de hoy y '
          'queda en el historial del contrato: no se borra.',
      confirmLabel: 'Desvincular',
      cancelLabel: 'Cancelar',
    );

    if (confirmado != true || !mounted) return;

    final resultado = await widget.repositorio.desvincularServicio(
      empresaId: widget.empresaId,
      contratoId: _contrato.id,
      servicioId: v.servicioId,
    );

    if (!mounted) return;

    await resultado.when(
      ok: (_) async {
        _algoCambio = true;
        await _recargarElContrato();
      },
      failure: (f) async => mostrarRechazoDelServidor(context, f),
    );
  }

  Future<void> _registrarConvenio() async {
    final convenio = await mostrarDialogoDeConvenio(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      contrato: _contrato,
      guardia: widget.guardia,
    );

    if (convenio == null || !mounted) return;

    // 🔑 EL CONTRATO SE RELEE, no se parchea: un convenio con fecha nueva mueve el fin
    // EFECTIVO y con él la insignia, y recomponerlo aquí sería una segunda fórmula.
    _algoCambio = true;
    await _recargarElContrato();
  }

  Future<void> _eliminar() async {
    final confirmado = await RisegDialog.showConfirmation(
      context: context,
      title: 'Eliminar ${_contrato.codigo}',
      message:
          'Se elimina el borrador y no se puede deshacer. Sólo se puede con algo que '
          'nunca estuvo vigente: un contrato activo no vuelve a borrador.\n\n'
          'Las líneas que se capturaron con él quedan retiradas y pierden su precio. '
          'Las demás líneas del servicio no cambian.',
      confirmLabel: 'Eliminar',
      cancelLabel: 'Cancelar',
      destructive: true,
    );

    if (confirmado != true || !mounted) return;

    final resultado = await widget.repositorio.eliminarBorrador(
      empresaId: widget.empresaId,
      contratoId: _contrato.id,
    );

    if (!mounted) return;

    await resultado.when(
      // ⚠️ SE CIERRA LA HOJA: el contrato que enseñaba ya no existe, y quedarse abierta
      // dejaría botones que operan sobre una fila borrada.
      ok: (_) async => Navigator.of(context).pop(true),
      failure: (f) async => mostrarRechazoDelServidor(context, f),
    );
  }

  /// Relee el contrato y sus listas. **Después de cada acción que lo mueva.**
  Future<void> _recargarElContrato() async {
    final leido = await widget.repositorio.contrato(
      empresaId: widget.empresaId,
      contratoId: _contrato.id,
    );

    if (!mounted) return;

    leido.when(
      ok: (c) => setState(() => _contrato = c),
      // SI NO SE PUDO RELEER, lo que se enseña sigue siendo lo último leído y las listas se
      // recargan igual: media hoja vieja es mejor que una hoja vacía.
      failure: (_) {},
    );

    await _cargar();
  }

  static String _dia(DiaDeNegocio? dia) =>
      dia == null ? 'Sin capturar' : fechaDeNegocioCorta(dia);
}

/// Un apartado del expediente, con su título.
class _Bloque extends StatelessWidget {
  const _Bloque({required this.titulo, required this.children});

  final String titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(titulo, style: AppTypography.bodyStrong),
      const SizedBox(height: AppSpacing.sm),
      ...children,
    ],
  );
}

/// Una etiqueta con su valor, como en los demás expedientes.
class _Dato extends StatelessWidget {
  const _Dato(this.etiqueta, this.valor);

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 180,
            child: Text(
              etiqueta,
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ),
          Expanded(child: Text(valor, style: AppTypography.body)),
        ],
      ),
    );
  }
}

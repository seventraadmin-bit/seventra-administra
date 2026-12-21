/// **Mover en el expediente** (Personal 7B): cambiar de servicio, retirar del servicio,
/// cambiar el sueldo y el bono, dar de baja, reingresar y generar la ficha técnica. Cada uno
/// devuelve `true` si quedó, y el expediente vuelve a leer lo que cambió.
///
/// Las imágenes aprobadas el 17-dic-2026 son la referencia: a la izquierda, sobre el azul,
/// **cómo va a quedar**; a la derecha, lo que se captura.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../../../activos/web/modelos/activo.dart' as act;
import '../../../activos/web/presentation/piezas_de_activo.dart' as pa;
import '../../../compras_inventario/web/modelos/entregas.dart' as inv;
import '../modelos/captura.dart';
import '../modelos/descuento.dart';
import '../modelos/movimientos.dart';
import '../modelos/plantilla.dart';
import 'dialogos_del_expediente.dart';
import 'piezas_de_captura.dart';
import 'piezas_de_descuento.dart';
import 'piezas_de_personal.dart';

/// Dónde está hoy, para decirlo sobre el azul.
typedef DondeEsta = ({String? lugar, DiaDeNegocio? desde});

Future<bool?> mostrarCambiarDeServicio(
  BuildContext context, {
  required DondeCaptura donde,
  required DondeEsta actual,
  required bool veSueldo,
  required bool poneSueldo,
  TramoDeSueldo? sueldoActual,
}) => mostrarCuadro(
  context,
  _Cambiar(
    donde: donde,
    actual: actual,
    veSueldo: veSueldo,
    poneSueldo: poneSueldo,
    sueldoActual: sueldoActual,
  ),
);

Future<bool?> mostrarRetirar(
  BuildContext context, {
  required DondeCaptura donde,
  required DondeEsta actual,
}) => mostrarCuadro(context, _Retirar(donde: donde, actual: actual));

Future<bool?> mostrarCambiarSueldo(
  BuildContext context, {
  required DondeCaptura donde,
  required TramoDeSueldo? actual,
}) => mostrarCuadro(context, _Sueldo(donde: donde, actual: actual));

/// Un tramo mal capturado **no se edita**: se anula con su motivo y en su lugar queda el
/// bueno, con las mismas fechas. El anulado se sigue viendo, tachado.
Future<bool?> mostrarAnularSueldo(
  BuildContext context, {
  required DondeCaptura donde,
  required TramoDeSueldo tramo,
}) => mostrarCuadro(context, _Anular(donde: donde, tramo: tramo));

Future<bool?> mostrarDarDeBaja(
  BuildContext context, {
  required DondeCaptura donde,
  required DondeEsta actual,
  required DiaDeNegocio? ingreso,
  bool veDescuentos = false,
  PermisosDeBienesEnLaBaja? bienes,
  PermisosDeUniformeEnLaBaja? uniforme,
}) => mostrarCuadro(
  context,
  _Baja(donde: donde, actual: actual, ingreso: ingreso, veDescuentos: veDescuentos, bienes: bienes, uniforme: uniforme),
);

/// ACTIVOS 9C — lo que puede hacer quien da de baja con los bienes que tiene la persona. Nulo
/// si no puede moverlos: entonces no se pregunta, y lo suyo queda «Sin devolver».
typedef PermisosDeBienesEnLaBaja = ({bool darDeBaja, bool cobrar});

/// COMPRAS E INVENTARIO 10B — si puede recibir el uniforme de quien se va. Nulo: no se pregunta
/// y lo suyo sigue a su nombre.
typedef PermisosDeUniformeEnLaBaja = ({bool cobrar});

Future<bool?> mostrarReingresar(
  BuildContext context, {
  required DondeCaptura donde,
  required int numero,
  required List<Antecedente> antecedentes,
  required bool veSueldo,
}) => mostrarCuadro(
  context,
  _Reingreso(donde: donde, numero: numero, antecedentes: antecedentes, veSueldo: veSueldo),
);

Future<bool?> mostrarFichaTecnica(
  BuildContext context, {
  required DondeCaptura donde,
  required bool protegidos,
  required AbridorDeArchivo abrir,
}) => mostrarCuadro(context, _Ficha(donde: donde, protegidos: protegidos, abrir: abrir));

// ===========================================================================
// Piezas comunes
// ===========================================================================

/// El encabezado del lado azul: sus iniciales, qué se hace y de quién.
List<Widget> _quien(DondeCaptura d, String que) => [
  InicialesRedondas(id: d.empleadoId, nombre: d.nombre, lado: 64),
  const SizedBox(height: AppSpacing.lg),
  RotuloClaro(que),
  Text(d.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
  TextoClaro(d.rotulo),
  const SizedBox(height: AppSpacing.lg),
];

class _Falta extends StatelessWidget {
  const _Falta(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) =>
      Text(texto, style: AppTypography.caption.copyWith(color: context.colors.error));
}

/// Una opción para elegir con un toque: un motivo de retiro o de baja. El triángulo dice que
/// quien lo recontrate va a ver un aviso.
class _Opcion extends StatelessWidget {
  const _Opcion({
    required this.texto,
    required this.elegida,
    required this.alElegir,
    this.avisa = false,
    super.key,
  });

  final String texto;
  final bool elegida;
  final bool avisa;
  final VoidCallback alElegir;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      button: true,
      selected: elegida,
      child: Material(
        color: elegida ? colors.accentSoftBg : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.fullRadius,
          side: BorderSide(color: elegida ? colors.accent : colors.borderSubtle, width: elegida ? 2 : 1),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: alElegir,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (avisa) Icon(Icons.warning_amber_rounded, size: 18, color: colors.warning),
                Text(
                  texto,
                  style: (elegida ? AppTypography.bodyStrong : AppTypography.body).copyWith(
                    color: elegida ? colors.accentText : colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _campoDeNotas(
  String llave,
  String etiqueta,
  TextEditingController c,
  VoidCallback alCambiar, {
  String? falta,
}) => RisegTextField(
  key: Key(llave),
  label: etiqueta,
  controller: c,
  errorText: falta,
  maxLines: 3,
  helperMaxLines: 3,
  inputFormatters: [LengthLimitingTextInputFormatter(observacionesMaximas)],
  onChanged: (_) => alCambiar(),
);

/// **Elegir un destino**, igual que en el alta: un servicio con su posición o una sucursal
/// con su puesto, y el sueldo y el bono. Lo usan cambiar de servicio y reingresar.
mixin _EligeDestino<W extends StatefulWidget> on State<W> {
  DondeCaptura get dc;
  bool get veSueldo;

  /// Si se escribe el sueldo del destino. Sin el permiso de cambiar sueldos, no: se conserva
  /// el que ya tiene (dueño, 17-dic-2026).
  bool get poneSueldo => true;

  /// Con qué empiezan sus llaves: `cambiar-servicio`.
  String get prefijo;

  DondeTrabaja dondeVa = DondeTrabaja.servicio;
  Result<List<ServicioParaElegir>>? servicios;
  String? servicioId;
  Result<List<PosicionDelServicio>>? posiciones;
  String? lineaId;
  Map<String, String> puestos = const {};
  Map<String, String> modalidades = const {};
  Result<List<OpcionParaElegir>>? sucursales;
  String? sucursalId;
  String? puestoId;
  final sueldo = TextEditingController();
  final bono = TextEditingController();

  /// Con él, [sueldo] es lo de un día.
  bool porDia = false;

  Future<void> leerDestinos() async {
    final r = dc.repositorio;
    final e = dc.empresaId;
    final leidos = await r.serviciosActivos(e);
    final suc = await r.sucursales(e);
    final pue = await r.puestosActivos(e);
    final tur = await r.turnos(e);

    if (!mounted) return;

    setState(() {
      servicios = leidos;
      sucursales = suc;
      puestos = pue.when(ok: (p) => {for (final x in p) x.id: x.nombre}, failure: (_) => {});
      modalidades = tur.when(ok: (t) => {for (final x in t) x.id: x.nombre}, failure: (_) => {});
      // SIN PERMISO DE COMERCIAL NO HAY SERVICIOS: se abre en sucursal.
      if (leidos.isFailure && dondeVa == DondeTrabaja.servicio) dondeVa = DondeTrabaja.sucursal;
    });
  }

  Future<void> elegirServicio(String? id) async {
    setState(() {
      servicioId = id;
      posiciones = null;
      lineaId = null;
    });

    if (id == null) return;

    final leidas = await dc.repositorio.posiciones(dc.empresaId, id, conSueldo: veSueldo);

    if (!mounted || servicioId != id) return;

    setState(() => posiciones = leidas);
  }

  void elegirPosicion(PosicionDelServicio p) => setState(() {
    lineaId = p.lineaId;

    if (p.sueldo case final s?) {
      porDia = false;
      sueldo.text = textoDeMenores(s.sueldoMenores);
      bono.text = textoDeMenores(s.bonoMenores ?? 0);
    }
  });

  PosicionDelServicio? get posicion => posiciones
      ?.when(ok: (p) => p, failure: (_) => const <PosicionDelServicio>[])
      .where((p) => p.lineaId == lineaId)
      .firstOrNull;

  String? get nombreDelServicio => servicios
      ?.when(ok: (s) => s, failure: (_) => const <ServicioParaElegir>[])
      .where((s) => s.id == servicioId)
      .firstOrNull
      ?.nombre;

  String? get nombreDeLaSucursal => sucursales
      ?.when(ok: (s) => s, failure: (_) => const <OpcionParaElegir>[])
      .where((s) => s.id == sucursalId)
      .firstOrNull
      ?.nombre;

  /// «Hospital San Rafael», o nulo si todavía no se elige.
  String? get adondeVa => switch (dondeVa) {
    DondeTrabaja.servicio => nombreDelServicio,
    DondeTrabaja.sucursal => nombreDeLaSucursal,
    DondeTrabaja.todaviaNo => 'Sin asignar',
  };

  Map<String, String> faltasDelDestino({required bool conFaltas}) {
    final f = <String, String>{};
    final s = menoresDeTexto(sueldo.text);

    if (conFaltas) {
      switch (dondeVa) {
        case DondeTrabaja.servicio:
          if (servicioId == null) {
            f['servicio'] = 'Elige el servicio.';
          } else if (posicion == null) {
            f['posicion'] = 'Elige en qué posición.';
          } else if (posicion!.puestoId == null) {
            f['posicion'] = 'Esta posición no tiene puesto: corrígela en Comercial o elige otra.';
          }
        case DondeTrabaja.sucursal:
          if (sucursalId == null) f['sucursal'] = 'Elige la sucursal.';
          if (puestoId == null) f['puesto'] = 'Elige su puesto.';
        case DondeTrabaja.todaviaNo:
          break;
      }

      if (poneSueldo && dondeVa != DondeTrabaja.todaviaNo && (s ?? 0) <= 0) {
        f['sueldo'] = faltaElSueldo(porDia);
      }
    }

    if (bono.text.trim().isNotEmpty && menoresDeTexto(bono.text) == null) {
      f['bono'] = 'Escribe una cantidad.';
    }

    return f;
  }

  ContratacionPorGuardar destino(DiaDeNegocio desde) {
    final p = posicion;

    return switch (dondeVa) {
      DondeTrabaja.servicio => ContratacionPorGuardar(
        ingreso: desde,
        puestoId: p?.puestoId,
        servicioId: servicioId,
        lineaId: p?.lineaId,
        modalidadId: p?.modalidadId,
        turno: p?.turno,
        sueldoMenores: menoresDeTexto(sueldo.text),
        bonoMenores: menoresDeTexto(bono.text),
        moneda: p?.sueldo?.moneda ?? 'MXN',
        conservaSueldo: !poneSueldo,
        porDia: porDia,
      ),
      DondeTrabaja.sucursal => ContratacionPorGuardar(
        ingreso: desde,
        puestoId: puestoId,
        sucursalId: sucursalId,
        sueldoMenores: menoresDeTexto(sueldo.text),
        bonoMenores: menoresDeTexto(bono.text),
        conservaSueldo: !poneSueldo,
        porDia: porDia,
      ),
      DondeTrabaja.todaviaNo => ContratacionPorGuardar(ingreso: desde),
    };
  }

  Widget selectorDeDonde({required bool conTodaviaNo}) {
    final sinServicios = servicios?.isFailure ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Segmentos(
          children: [
            for (final (d, texto) in [
              (DondeTrabaja.servicio, 'En un servicio'),
              (DondeTrabaja.sucursal, 'En una sucursal'),
              if (conTodaviaNo) (DondeTrabaja.todaviaNo, 'Todavía no sé'),
            ])
              Segmento(
                key: Key('$prefijo-donde-${d.name}'),
                texto: texto,
                marcado: dondeVa == d,
                alPulsar: d == DondeTrabaja.servicio && sinServicios
                    ? null
                    : () => setState(() => dondeVa = d),
              ),
          ],
        ),
        if (sinServicios)
          const NotaConCandado('Para elegir un servicio hace falta el permiso de Comercial.'),
      ],
    );
  }

  List<Widget> sueldoYBono(Map<String, String> f, {String? nota}) => [
    ComoSeLePaga(prefijo: '$prefijo-sueldo', porDia: porDia, alCambiar: (v) => setState(() => porDia = v)),
    EnFila([
      CampoDeImporte(
        key: Key('$prefijo-sueldo'),
        etiqueta: etiquetaDelSueldo(porDia),
        campo: sueldo,
        falta: f['sueldo'],
        alCambiar: () => setState(() {}),
      ),
      CampoDeImporte(
        key: Key('$prefijo-bono'),
        etiqueta: 'Bono al mes',
        campo: bono,
        falta: f['bono'],
        alCambiar: () => setState(() {}),
      ),
    ]),
    if (nota case final n?) NotaConCandado(n),
  ];

  List<Widget> enServicio(Map<String, String> f) {
    final leidos = servicios;

    if (leidos == null) return const [Center(child: CircularProgressIndicator())];

    final lista = leidos.when(ok: (s) => s, failure: (_) => const <ServicioParaElegir>[]);
    final p = posicion;

    return [
      RisegSearchSelect<String>(
        key: Key('$prefijo-servicio'),
        label: 'Servicio',
        hint: 'Escribe el nombre del servicio o del cliente',
        textoSinResultados: 'Ningún servicio activo se llama así.',
        value: servicioId,
        opciones: [
          for (final s in lista) RisegSearchOption(value: s.id, etiqueta: s.nombre, detalle: s.cliente),
        ],
        onChanged: elegirServicio,
      ),
      if (f['servicio'] case final x?) _Falta(x),
      if (servicioId != null) ...[
        const TituloDeSeccion('¿En qué posición?'),
        switch (posiciones) {
          null => const Center(child: CircularProgressIndicator()),
          Err(:final failure) => _Falta(
            'No se pudieron leer sus posiciones. ${MensajesHumanos.deEmpresa(failure)}',
          ),
          Ok(:final value) when value.isEmpty => const _Falta(
            'Este servicio no tiene posiciones contratadas vigentes. Elige otro.',
          ),
          Ok(:final value) => Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final x in value)
                TarjetaDePosicion(
                  key: Key('$prefijo-posicion-${x.lineaId}'),
                  posicion: x,
                  puesto: puestos[x.puestoId],
                  turno: modalidades[x.modalidadId],
                  elegida: x.lineaId == lineaId,
                  alElegir: () => elegirPosicion(x),
                ),
            ],
          ),
        },
        if (f['posicion'] case final x?) _Falta(x),
        if (p != null && p.llena)
          AvisoDeDinero(
            key: Key('$prefijo-llena'),
            tono: TonoDelAviso.ambar,
            titulo: 'Esta posición ya está llena: ${p.asignados} de ${p.plazas}',
            detalle: 'Puedes seguir si es una cobertura o una suplencia. Sólo te avisamos.',
          ),
      ],
    ];
  }

  List<Widget> enSucursal(Map<String, String> f) {
    final leidas = sucursales;

    if (leidas == null) return const [Center(child: CircularProgressIndicator())];

    if (leidas case Err()) {
      return const [NotaConCandado('Para elegir una sucursal hace falta el permiso de Organización.')];
    }

    return [
      EnFila([
        RisegSelect<String>(
          key: Key('$prefijo-sucursal'),
          label: 'Sucursal',
          value: sucursalId,
          errorText: f['sucursal'],
          items: [
            for (final s in leidas.when(ok: (s) => s, failure: (_) => const <OpcionParaElegir>[]))
              RisegSelectItem(value: s.id, label: s.nombre),
          ],
          onChanged: (v) => setState(() => sucursalId = v),
        ),
        RisegSelect<String>(
          key: Key('$prefijo-puesto'),
          label: 'Puesto',
          value: puestoId,
          errorText: f['puesto'],
          items: [
            for (final MapEntry(:key, :value) in puestos.entries)
              RisegSelectItem(value: key, label: value),
          ],
          onChanged: (v) => setState(() => puestoId = v),
        ),
      ]),
    ];
  }
}

// ===========================================================================
// Cambiar de servicio
// ===========================================================================

class _Cambiar extends StatefulWidget {
  const _Cambiar({
    required this.donde,
    required this.actual,
    required this.veSueldo,
    required this.poneSueldo,
    required this.sueldoActual,
  });

  final DondeCaptura donde;
  final DondeEsta actual;
  final bool veSueldo;
  final bool poneSueldo;
  final TramoDeSueldo? sueldoActual;

  @override
  State<_Cambiar> createState() => _CambiarState();
}

class _CambiarState extends State<_Cambiar>
    with DeclaraSuTrabajoSinGuardar<_Cambiar>, CuadroQueGuarda, _EligeDestino<_Cambiar> {
  final _hoy = DiaDeNegocio.hoy();
  late DiaDeNegocio _desde = _hoy;
  final _notas = TextEditingController();

  @override
  DondeCaptura get dc => widget.donde;

  @override
  bool get veSueldo => widget.veSueldo;

  @override
  bool get poneSueldo => widget.poneSueldo;

  @override
  String get prefijo => 'cambiar';

  @override
  String get llave => 'cambiar';

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get queSePierde => 'el cambio de servicio de ${widget.donde.nombre}';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (servicioId != null || sucursalId != null || _notas.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();

    // CON LO QUE GANA HOY: si a dónde va tiene referencia, la posición la cambia.
    if (widget.sueldoActual case final s?) {
      porDia = s.porDia;
      sueldo.text = textoDeMenores(s.diarioMenores ?? s.mensualMenores);
      bono.text = textoDeMenores(s.bonoMenores);
    }

    leerDestinos();
  }

  @override
  void dispose() {
    sueldo.dispose();
    bono.dispose();
    _notas.dispose();
    super.dispose();
  }

  String? get _faltaLaFecha =>
      faltaEnElCambio(_desde, hoy: _hoy, desdeActual: widget.actual.desde);

  Map<String, String> get _faltas => {
    ...faltasDelDestino(conFaltas: conFaltas),
    if (_faltaLaFecha case final x?) 'fecha': x,
  };

  @override
  bool get listo => faltasDelDestino(conFaltas: true).isEmpty && _faltaLaFecha == null;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final r = await d.repositorio.cambiarDeServicio(d.empresaId, d.empleadoId, destino(_desde));

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = _faltas;
    final antes = widget.actual;
    final total = (menoresDeTexto(sueldo.text) ?? 0) + (menoresDeTexto(bono.text) ?? 0);

    return cuadroDeDosLados(
      titulo: 'Cambiar de servicio',
      boton: 'Guardar el cambio',
      alAzul: [
        ..._quien(widget.donde, 'Cambiar de servicio a'),
        Vidrio(
          'Hoy está en',
          key: const Key('cambiar-antes'),
          valor: antes.lugar ?? 'Sin asignar',
          nota: antes.desde == null ? null : 'desde el ${fechaDeNegocioCorta(antes.desde!)}',
        ),
        const SizedBox(height: AppSpacing.sm),
        const Icon(Icons.arrow_downward, color: Colors.white70),
        const SizedBox(height: AppSpacing.sm),
        Vidrio(
          'Va a estar en',
          key: const Key('cambiar-despues'),
          valor: adondeVa ?? 'Elige a dónde',
          nota: 'desde el ${fechaDeNegocioCorta(_desde)}',
          bueno: adondeVa != null,
          grande: true,
        ),
        if (antes.lugar != null) ...[
          const SizedBox(height: AppSpacing.md),
          TextoClaro(
            'En ${antes.lugar} queda hasta el ${fechaDeNegocioCorta(_desde.masDias(-1))}, '
            'el día antes del cambio.',
          ),
        ],
        if (poneSueldo && total > 0) ...[
          const SizedBox(height: AppSpacing.lg),
          const RotuloClaro('Va a ganar al mes'),
          DineroEnGrande(total, tamano: 32),
        ],
      ],
      cuerpo: [
        const TituloDeSeccion('¿A dónde va?'),
        selectorDeDonde(conTodaviaNo: false),
        ...switch (dondeVa) {
          DondeTrabaja.sucursal => enSucursal(f),
          _ => enServicio(f),
        },
        CampoDeFecha(
          key: const Key('cambiar-fecha'),
          etiqueta: 'Empieza ahí el',
          dia: _desde,
          falta: f['fecha'],
          alElegir: (d) => setState(() => _desde = d),
        ),
        const TituloDeSeccion('Su sueldo ahí'),
        if (!poneSueldo)
          const NotaConCandado(
            key: Key('cambiar-conserva-sueldo'),
            'Conserva el sueldo que tiene hoy. Cambiarlo pide el permiso de sueldos.',
          )
        else ...sueldoYBono(
          f,
          nota: posicion?.sueldo != null
              ? 'Ya viene con el sueldo de referencia de esa posición. Si a él le toca '
                    'distinto, cámbialo aquí.'
              : widget.sueldoActual != null
              ? 'Viene con lo que gana hoy. Si en el servicio nuevo gana distinto, cámbialo.'
              : null,
        ),
        _campoDeNotas('cambiar-notas', 'Notas (si quieres)', _notas, () => setState(() {})),
      ],
    );
  }
}

// ===========================================================================
// Retirar del servicio
// ===========================================================================

class _Retirar extends StatefulWidget {
  const _Retirar({required this.donde, required this.actual});

  final DondeCaptura donde;
  final DondeEsta actual;

  @override
  State<_Retirar> createState() => _RetirarState();
}

class _RetirarState extends State<_Retirar>
    with DeclaraSuTrabajoSinGuardar<_Retirar>, CuadroQueGuarda {
  final _hoy = DiaDeNegocio.hoy();
  late DiaDeNegocio _ultimoDia = _hoy;
  String? _motivo;
  final _notas = TextEditingController();

  @override
  String get llave => 'retirar';

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get queSePierde => 'el retiro de ${widget.donde.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_motivo != null || _notas.text.trim().isNotEmpty);

  @override
  void dispose() {
    _notas.dispose();
    super.dispose();
  }

  Map<String, String> _faltasCon({required bool todas}) {
    final f = <String, String>{};

    if (_ultimoDia.diasDesde(_hoy) > 0) f['fecha'] = 'No puede ser en el futuro.';
    if (widget.actual.desde case final d? when _ultimoDia.diasDesde(d) < 0) {
      f['fecha'] = 'Empezó ahí el ${fechaDeNegocioCorta(d)}: no puede salir antes.';
    }

    if (todas) {
      if (_motivo == null) f['motivo'] = 'Elige por qué sale del servicio.';
      if (_motivo == retiroOtro && _notas.text.trim().isEmpty) {
        f['notas'] = 'Con «Otro» escribe por qué sale, para que se entienda después.';
      }
    }

    return f;
  }

  @override
  bool get listo => _faltasCon(todas: true).isEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final r = await d.repositorio.retirar(
      d.empresaId,
      d.empleadoId,
      RetiroPorGuardar(ultimoDia: _ultimoDia, motivo: _motivo!, notas: _notas.text),
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = _faltasCon(todas: conFaltas);

    return cuadroDeDosLados(
      titulo: 'Retirar del servicio',
      boton: 'Retirar del servicio',
      alAzul: [
        ..._quien(widget.donde, 'Retirar del servicio a'),
        Vidrio(
          'Sale de',
          key: const Key('retirar-de'),
          valor: widget.actual.lugar ?? 'Sin asignar',
          nota: 'su último día ahí es el ${fechaDeNegocioCorta(_ultimoDia)}',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.md),
        const Vidrio(
          'Y queda',
          valor: 'Sin asignar',
          nota: 'No es una baja: sigue siendo empleado y conserva su número.',
          bueno: true,
        ),
      ],
      cuerpo: [
        CampoDeFecha(
          key: const Key('retirar-fecha'),
          etiqueta: 'Último día en el servicio',
          dia: _ultimoDia,
          falta: f['fecha'],
          alElegir: (d) => setState(() => _ultimoDia = d),
        ),
        const TituloDeSeccion('¿Por qué sale del servicio?'),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final MapEntry(:key, :value) in motivosDeRetiro.entries)
              _Opcion(
                key: Key('retirar-motivo-$key'),
                texto: value,
                elegida: _motivo == key,
                alElegir: () => setState(() => _motivo = key),
              ),
          ],
        ),
        if (f['motivo'] case final x?) _Falta(x),
        _campoDeNotas(
          'retirar-notas',
          _motivo == retiroOtro ? 'Escribe por qué sale' : 'Observaciones (si quieres)',
          _notas,
          () => setState(() {}),
          falta: f['notas'],
        ),
      ],
    );
  }
}

// ===========================================================================
// Sueldo y bono
// ===========================================================================

class _Sueldo extends StatefulWidget {
  const _Sueldo({required this.donde, required this.actual});

  final DondeCaptura donde;
  final TramoDeSueldo? actual;

  @override
  State<_Sueldo> createState() => _SueldoState();
}

class _SueldoState extends State<_Sueldo>
    with DeclaraSuTrabajoSinGuardar<_Sueldo>, CuadroQueGuarda {
  final _hoy = DiaDeNegocio.hoy();
  late DiaDeNegocio _desde = _hoy;
  late bool _porDia = widget.actual?.porDia ?? false;
  late final _sueldo = TextEditingController(
    text: widget.actual == null ? null : textoDeMenores(widget.actual!.diarioMenores ?? widget.actual!.mensualMenores),
  );
  late final _bono = TextEditingController(
    text: widget.actual == null ? null : textoDeMenores(widget.actual!.bonoMenores),
  );
  final _notas = TextEditingController();
  late final String _alAbrir = '$_porDia|${_sueldo.text}|${_bono.text}';

  @override
  void initState() {
    super.initState();
    _alAbrir;
  }

  @override
  String get llave => 'sueldo';

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get queSePierde => 'el cambio de sueldo de ${widget.donde.nombre}';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && ('$_porDia|${_sueldo.text}|${_bono.text}' != _alAbrir || _notas.text.trim().isNotEmpty);

  @override
  void dispose() {
    _sueldo.dispose();
    _bono.dispose();
    _notas.dispose();
    super.dispose();
  }

  bool get _programado => _desde.diasDesde(_hoy) > 0;

  Map<String, String> get _faltas {
    final f = <String, String>{};
    final s = menoresDeTexto(_sueldo.text);

    if (conFaltas && (s ?? 0) <= 0) f['sueldo'] = faltaElSueldo(_porDia);
    if (_bono.text.trim().isNotEmpty && menoresDeTexto(_bono.text) == null) {
      f['bono'] = 'Escribe una cantidad.';
    }
    if (widget.actual case final a? when _desde.diasDesde(a.desde) <= 0) {
      f['fecha'] = 'Lo que gana hoy empezó el ${fechaDeNegocioCorta(a.desde)}: elige un día después.';
    }

    return f;
  }

  @override
  bool get listo =>
      (menoresDeTexto(_sueldo.text) ?? 0) > 0 &&
      !_faltas.containsKey('bono') &&
      !_faltas.containsKey('fecha');

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final r = await d.repositorio.cambiarSueldo(
      d.empresaId,
      d.empleadoId,
      SueldoPorGuardar(
        desde: _desde,
        sueldoMenores: menoresDeTexto(_sueldo.text)!,
        bonoMenores: menoresDeTexto(_bono.text) ?? 0,
        notas: _notas.text,
        moneda: widget.actual?.moneda ?? 'MXN',
        porDia: _porDia,
      ),
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = _faltas;
    final a = widget.actual;
    final nuevo = menoresDeTexto(_sueldo.text) ?? 0;
    final nuevoBono = menoresDeTexto(_bono.text) ?? 0;

    return cuadroDeDosLados(
      titulo: 'Cambiar sueldo y bono',
      boton: _programado ? 'Programar el cambio' : 'Guardar el cambio',
      alAzul: [
        ..._quien(widget.donde, 'Cambiar el sueldo de'),
        if (a != null)
          Vidrio(
            'Gana hoy',
            key: const Key('sueldo-hoy'),
            valor: a.porDia ? sueldoDelTramo(a) : importeEnPantalla(a.totalMenores, a.moneda),
            nota: a.porDia
                ? 'más ${importeEnPantalla(a.bonoMenores, a.moneda)} de bono al mes'
                : '${importeEnPantalla(a.mensualMenores, a.moneda)} + '
                      '${importeEnPantalla(a.bonoMenores, a.moneda)} de bono',
          ),
        const SizedBox(height: AppSpacing.md),
        RotuloClaro(
          '${_programado ? 'Desde el ${fechaDeNegocioCorta(_desde)} va a ganar' : 'Va a ganar'}${_porDia ? ' por día' : ''}',
        ),
        DineroEnGrande(_porDia ? nuevo : nuevo + nuevoBono, tamano: 36),
        TextoClaro(
          _porDia
              ? 'por cada día que trabaje · más ${importeEnPantalla(nuevoBono)} de bono al mes'
              : '${importeEnPantalla(nuevo)} + ${importeEnPantalla(nuevoBono)} de bono',
        ),
        const SizedBox(height: AppSpacing.md),
        if (!_porDia && !(a?.porDia ?? false))
        Vidrio(
          'Su día de sueldo',
          key: const Key('sueldo-dia'),
          // EL DÍA ES DEL SUELDO, SIN EL BONO: igual que en el alta («el sueldo del mes entre
          // 30»). El bono no se reparte por día.
          valor: a == null
              ? importeEnPantalla(sueldoDelDia(nuevo))
              : 'pasa de ${importeEnPantalla(sueldoDelDia(a.mensualMenores))} a '
                    '${importeEnPantalla(sueldoDelDia(nuevo))}',
          nota: 'el sueldo del mes entre 30, sin el bono',
        ),
      ],
      cuerpo: [
        ComoSeLePaga(prefijo: 'sueldo-sueldo', porDia: _porDia, alCambiar: (v) => setState(() => _porDia = v)),
        EnFila([
          CampoDeImporte(
            key: const Key('sueldo-sueldo'),
            etiqueta: etiquetaDelSueldo(_porDia),
            campo: _sueldo,
            falta: f['sueldo'],
            alCambiar: () => setState(() {}),
          ),
          CampoDeImporte(
            key: const Key('sueldo-bono'),
            etiqueta: 'Bono al mes',
            campo: _bono,
            falta: f['bono'],
            alCambiar: () => setState(() {}),
          ),
        ]),
        CampoDeFecha(
          key: const Key('sueldo-fecha'),
          etiqueta: 'Desde el',
          dia: _desde,
          falta: f['fecha'],
          puedeSerFuturo: true,
          alElegir: (d) => setState(() => _desde = d),
        ),
        if (_programado)
          AvisoVerde(
            key: const Key('sueldo-programado'),
            titulo: 'Queda programado',
            detalle:
                'Hasta el ${fechaDeNegocioCorta(_desde.masDias(-1))} sigue ganando lo de hoy. '
                'El ${fechaDeNegocioCorta(_desde)} cambia solo.',
          ),
        _campoDeNotas('sueldo-notas', '¿Por qué cambia? (si quieres)', _notas, () => setState(() {})),
        const NotaConCandado(
          'Lo que ya ganó no se toca: el cambio cuenta desde la fecha que elijas.',
        ),
      ],
    );
  }
}

// ===========================================================================
// Anular un sueldo mal capturado
// ===========================================================================

class _Anular extends StatefulWidget {
  const _Anular({required this.donde, required this.tramo});

  final DondeCaptura donde;
  final TramoDeSueldo tramo;

  @override
  State<_Anular> createState() => _AnularState();
}

class _AnularState extends State<_Anular>
    with DeclaraSuTrabajoSinGuardar<_Anular>, CuadroQueGuarda {
  late bool _porDia = widget.tramo.porDia;
  late final _sueldo = TextEditingController(
    text: textoDeMenores(widget.tramo.diarioMenores ?? widget.tramo.mensualMenores),
  );
  late final _bono = TextEditingController(text: textoDeMenores(widget.tramo.bonoMenores));
  final _motivo = TextEditingController();

  @override
  String get llave => 'anular';

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get queSePierde => 'la corrección del sueldo de ${widget.donde.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _sueldo.dispose();
    _bono.dispose();
    _motivo.dispose();
    super.dispose();
  }

  @override
  bool get listo =>
      (menoresDeTexto(_sueldo.text) ?? 0) > 0 &&
      (_bono.text.trim().isEmpty || menoresDeTexto(_bono.text) != null) &&
      _motivo.text.trim().isNotEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final r = await d.repositorio.anularSueldo(
      d.empresaId,
      d.empleadoId,
      widget.tramo.id!,
      sueldoMenores: menoresDeTexto(_sueldo.text)!,
      bonoMenores: menoresDeTexto(_bono.text) ?? 0,
      motivo: _motivo.text,
      moneda: widget.tramo.moneda,
      porDia: _porDia,
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tramo;
    final sinSueldo = conFaltas && (menoresDeTexto(_sueldo.text) ?? 0) <= 0;

    return cuadroDeDosLados(
      titulo: 'Corregir un sueldo mal capturado',
      boton: 'Anular y guardar el bueno',
      alAzul: [
        ..._quien(widget.donde, 'Corregir el sueldo de'),
        Vidrio(
          'Se anula',
          key: const Key('anular-el-malo'),
          valor: t.porDia ? sueldoDelTramo(t) : importeEnPantalla(t.totalMenores, t.moneda),
          nota:
              '${sueldoDelTramo(t)} + '
              '${importeEnPantalla(t.bonoMenores, t.moneda)} de bono, desde el '
              '${fechaDeNegocioCorta(t.desde)}',
        ),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro(
          'No se borra: se queda en su historial tachado, con el motivo que escribas. En su '
          'lugar queda el bueno, con las mismas fechas.',
        ),
      ],
      cuerpo: [
        ComoSeLePaga(prefijo: 'anular-sueldo', porDia: _porDia, alCambiar: (v) => setState(() => _porDia = v)),
        EnFila([
          CampoDeImporte(
            key: const Key('anular-sueldo'),
            etiqueta: _porDia ? 'El pago bueno por día' : 'El sueldo bueno al mes',
            campo: _sueldo,
            falta: sinSueldo ? faltaElSueldo(_porDia) : null,
            alCambiar: () => setState(() {}),
          ),
          CampoDeImporte(
            key: const Key('anular-bono'),
            etiqueta: 'El bono bueno al mes',
            campo: _bono,
            alCambiar: () => setState(() {}),
          ),
        ]),
        campoDelMotivo('¿Qué estaba mal?', _motivo),
      ],
    );
  }
}

// ===========================================================================
// Dar de baja
// ===========================================================================

class _Baja extends StatefulWidget {
  const _Baja({
    required this.donde,
    required this.actual,
    required this.ingreso,
    required this.veDescuentos,
    this.bienes,
    this.uniforme,
  });

  final DondeCaptura donde;
  final DondeEsta actual;
  final DiaDeNegocio? ingreso;

  /// ACTIVOS 9C — si puede moverlos, antes de dar de baja se resuelve cada bien que tiene.
  final PermisosDeBienesEnLaBaja? bienes;

  /// COMPRAS E INVENTARIO 10B — si puede recibirlo, se decide su uniforme en el mismo paso.
  final PermisosDeUniformeEnLaBaja? uniforme;

  /// NÓMINA 8D — si puede ver los descuentos, antes de dar de baja se pregunta qué pasa con
  /// lo que debe. Si no, no se consulta: el motor rechaza la baja y su mensaje lo dice.
  final bool veDescuentos;

  @override
  State<_Baja> createState() => _BajaState();
}

/// Lo que se decide de un descuento con saldo, mientras se captura.
class _SaldoPorDecidir {
  _SaldoPorDecidir(this.descuento, this.decidible);

  final DescuentoDeLaLista descuento;

  /// Lo que se puede cobrar o perdonar; lo de una nómina cerrada ya no se mueve.
  final int decidible;
  DecisionEnLaBaja? decision;
  final cuanto = TextEditingController();
  final porque = TextEditingController();

  int get cuantoMenores => menoresDeTexto(cuanto.text) ?? 0;

  /// Lo que se le cobra en su última nómina con lo decidido.
  int get seCobra => switch (decision) {
    DecisionEnLaBaja.cobrarTodo => decidible,
    DecisionEnLaBaja.cobrarParte => cuantoMenores,
    _ => 0,
  };

  String? get falta => switch (decision) {
    null => 'Elige qué pasa con este saldo.',
    DecisionEnLaBaja.cobrarParte when cuantoMenores <= 0 || cuantoMenores >= decidible =>
      'Se pueden cobrar de \$0.01 a ${importeEnPantalla(decidible - 1, descuento.moneda)}: lo '
          'demás queda para después.',
    DecisionEnLaBaja.perdonar when porque.text.trim().isEmpty => 'Escribe por qué se perdona.',
    _ => null,
  };

  SaldoEnLaBaja get enLaBaja => (
    descuentoId: descuento.id,
    decision: decision!,
    importeMenores: decision == DecisionEnLaBaja.cobrarParte ? cuantoMenores : null,
    motivo: decision == DecisionEnLaBaja.perdonar ? porque.text : null,
  );

  void dispose() {
    cuanto.dispose();
    porque.dispose();
  }
}

/// ACTIVOS 9C — lo que se decide de un bien que tiene a cargo, mientras se captura.
class _BienPorResolver {
  _BienPorResolver(this.bien);

  final act.BienACargo bien;
  act.QuePasaConElBien? quePasa;
  act.DondeEsta donde = act.DondeEsta.sucursal;
  String? sucursalId;
  String? servicioId;
  String? empleadoId;
  final lugar = TextEditingController();
  act.CondicionDeActivo? condicion;
  final quePaso = TextEditingController();
  act.MotivoDeBaja motivo = act.MotivoDeBaja.robado;
  bool cobrar = false;
  late final cuanto = TextEditingController(
    text: switch (bien.costoMenores) {
      final c? => textoDeMenores(c),
      null => '',
    },
  );

  String? get falta => switch (quePasa) {
    null => 'Elige qué pasa con ${bien.folio}.',
    act.QuePasaConElBien.devolvio => switch (donde) {
      act.DondeEsta.sucursal when sucursalId == null => 'Elige en qué sucursal o bodega queda.',
      act.DondeEsta.servicio when servicioId == null => 'Elige en qué servicio queda.',
      act.DondeEsta.fuera when lugar.text.trim().isEmpty => 'Escribe dónde queda.',
      _ => null,
    },
    act.QuePasaConElBien.pasa when empleadoId == null => 'Elige a quién pasa.',
    act.QuePasaConElBien.pasa when bien.pideCondicion && condicion == null => 'Elige en qué condición pasa.',
    act.QuePasaConElBien.perdido when quePaso.text.trim().isEmpty => 'Escribe qué pasó.',
    act.QuePasaConElBien.perdido when cobrar && (menoresDeTexto(cuanto.text) ?? 0) <= 0 =>
      'Escribe cuánto se le cobra, o elige que no.',
    _ => null,
  };

  act.BienEnLaBaja get enLaBaja => act.BienEnLaBaja(
    activoId: bien.id,
    quePasa: quePasa!,
    donde: donde,
    sucursalId: sucursalId,
    servicioId: servicioId,
    lugar: lugar.text,
    condicion: condicion,
    empleadoId: empleadoId,
    quePaso: quePaso.text,
    motivo: motivo,
    cobroMenores: cobrar ? menoresDeTexto(cuanto.text) : null,
  );

  void dispose() {
    lugar.dispose();
    quePaso.dispose();
    cuanto.dispose();
  }
}

/// COMPRAS E INVENTARIO 10B — lo que regresa de un artículo de su uniforme (p10-11).
class _RopaPorResolver {
  _RopaPorResolver(this.articulo)
    : regreso = TextEditingController(text: '${articulo.tiene}'),
      como = articulo.seVuelveAEntregar ? inv.ComoRegresa.usado : inv.ComoRegresa.lavanderia;

  final inv.LoQueTieneDeUnArticulo articulo;
  final TextEditingController regreso;
  inv.ComoRegresa como;

  int? get piezas => int.tryParse(regreso.text.trim());
  int get faltan => articulo.tiene - (piezas ?? 0).clamp(0, articulo.tiene);
  int get cobro => faltan * articulo.costoMenores;

  String? get falta => switch (piezas) {
    null => '${articulo.nombre}: escribe cuántas regresó.',
    final n when n < 0 || n > articulo.tiene => 'De ${articulo.nombre} tiene ${articulo.tiene}: escribe de 0 a ${articulo.tiene}.',
    _ => null,
  };

  inv.ArticuloEnLaBaja get enLaBaja => (renglonId: articulo.renglonId, regreso: piezas ?? 0, como: como);

  void dispose() => regreso.dispose();
}

/// Los pasos de la baja: los datos, lo que tiene a cargo (9C) y lo que debe (8D).
const _pasoDeDatos = 1;
const _pasoDeBienes = 2;
const _pasoDeSaldos = 3;

class _BajaState extends State<_Baja> with DeclaraSuTrabajoSinGuardar<_Baja>, CuadroQueGuarda {
  final _hoy = DiaDeNegocio.hoy();
  late DiaDeNegocio _ultimoDia = _hoy;
  Result<List<MotivoDeBaja>>? _motivos;
  String? _motivo;
  final _notas = TextEditingController();

  /// NÓMINA 8D — el paso 2 sólo sale si debe algo.
  int _paso = _pasoDeDatos;
  SaldosParaLaBaja? _saldos;
  List<_SaldoPorDecidir> _porDecidir = const [];

  /// ACTIVOS 9C — lo que tiene a cargo y a quién o dónde puede ir.
  act.BienesACargo? _bienes;
  act.OpcionesDeEntrega? _opciones;
  List<_BienPorResolver> _porResolver = const [];

  /// COMPRAS E INVENTARIO 10B — su uniforme y equipo, y lo que se decide de él.
  inv.LoQueTiene? _ropa;
  List<_RopaPorResolver> _ropaPorResolver = const [];
  String? _bodegaDeLaRopa;
  bool? _cobrarRopa;
  bool _yaLeyoLoQueTiene = false;

  @override
  String get llave => 'baja';

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get queSePierde => 'la baja de ${widget.donde.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_motivo != null || _notas.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final d = widget.donde;
    final r = await d.repositorio.motivosDeBaja(d.empresaId);

    if (mounted) setState(() => _motivos = r);
  }

  @override
  void dispose() {
    _notas.dispose();
    for (final s in _porDecidir) {
      s.dispose();
    }
    for (final b in _porResolver) {
      b.dispose();
    }
    for (final x in _ropaPorResolver) {
      x.dispose();
    }
    super.dispose();
  }

  MotivoDeBaja? get _elegido => _motivos
      ?.when(ok: (m) => m, failure: (_) => const <MotivoDeBaja>[])
      .where((m) => m.codigo == _motivo)
      .firstOrNull;

  Map<String, String> _faltasCon({required bool todas}) {
    final f = <String, String>{};

    if (_ultimoDia.diasDesde(_hoy) > 0) f['fecha'] = 'No puede ser en el futuro.';
    if (widget.ingreso case final i? when _ultimoDia.diasDesde(i) < 0) {
      f['fecha'] = 'Entró el ${fechaDeNegocioCorta(i)}: no puede salir antes.';
    }

    if (todas) {
      if (_motivo == null) f['motivo'] = 'Elige el motivo de la baja.';
      if ((_elegido?.pideObservaciones ?? false) && _notas.text.trim().isEmpty) {
        f['notas'] = 'Con este motivo escribe qué pasó, para que se entienda después.';
      }
    }

    return f;
  }

  @override
  bool get listo =>
      _faltasCon(todas: true).isEmpty &&
      (_paso == _pasoDeDatos || (_porResolver.every((b) => b.falta == null) && _faltaDeLaRopa == null)) &&
      (_paso != _pasoDeSaldos || _porDecidir.every((s) => s.falta == null));

  /// ACTIVOS 9C — lo que tiene a cargo, una vez. Si el módulo está apagado para la empresa, no hay nada que resolver.
  Future<bool> _leerBienes() async {
    final d = widget.donde;
    final (leidos, opciones) = await (
      d.repositorio.activos.bienesEnLaBaja(d.empresaId, d.empleadoId),
      d.repositorio.activos.aQuien(d.empresaId),
    ).wait;

    if (!mounted) return false;

    switch (leidos) {
      case Err(:final failure) when failure is ApiHttpFailure && failure.statusCode == 403:
        _bienes = null;
        _porResolver = const [];
        return true;
      case Err(:final failure):
        seRechazo(failure);
        return false;
      case Ok(value: final b):
        _bienes = b;
        _porResolver = [for (final x in b.bienes) _BienPorResolver(x)];
    }

    _opciones = opciones.when(ok: (o) => o, failure: (_) => null);
    return true;
  }

  /// COMPRAS E INVENTARIO 10B — su uniforme, una vez. Sin el módulo o sin permiso, nada que recibir.
  Future<bool> _leerRopa() async {
    final d = widget.donde;
    final leido = await d.repositorio.inventario.loQueTiene(d.empresaId, d.empleadoId);

    if (!mounted) return false;

    switch (leido) {
      case Err(:final failure) when failure is ApiHttpFailure && (failure.statusCode == 403 || failure.statusCode == 404):
        _ropa = null;
        _ropaPorResolver = const [];
        return true;
      case Err(:final failure):
        seRechazo(failure);
        return false;
      case Ok(value: final t):
        _ropa = t;
        _ropaPorResolver = [for (final a in t.articulos) _RopaPorResolver(a)];
        if (t.bodegas.length == 1) _bodegaDeLaRopa = t.bodegas.single.id;
        if (widget.uniforme?.cobrar != true) _cobrarRopa = false;
        return true;
    }
  }

  Future<bool> _leerLoQueTiene() async {
    if (widget.bienes != null && !await _leerBienes()) return false;
    if (widget.uniforme != null && !await _leerRopa()) return false;

    _yaLeyoLoQueTiene = true;
    return true;
  }

  int get _cobroDeLaRopa => _ropaPorResolver.fold(0, (s, x) => s + x.cobro);

  String? get _faltaDeLaRopa {
    for (final x in _ropaPorResolver) {
      if (x.falta case final f?) return f;
    }
    if (_ropaPorResolver.any((x) => (x.piezas ?? 0) > 0 && x.como == inv.ComoRegresa.usado) && _bodegaDeLaRopa == null) {
      return 'Elige la bodega a donde entra lo que regresó bien.';
    }
    if (_ropaPorResolver.any((x) => x.faltan > 0) && _cobrarRopa == null) return 'Elige si se le cobra lo que no regresó.';

    return null;
  }

  Map<String, Object?>? get _uniformeEnJson => _ropaPorResolver.isEmpty
      ? null
      : inv.UniformeEnLaBaja(
          bodegaId: _bodegaDeLaRopa,
          cobrar: _cobrarRopa ?? false,
          articulos: [for (final x in _ropaPorResolver) x.enLaBaja],
        ).json;

  @override
  Future<void> mandar() async {
    final d = widget.donde;

    // ACTIVOS 9C Y 10B — ANTES QUE NADA, LO QUE TIENE A CARGO: activos y uniforme. Se consulta
    // una vez; si tiene algo, se resuelve en su paso.
    if (_paso == _pasoDeDatos && (widget.bienes != null || widget.uniforme != null)) {
      if (!_yaLeyoLoQueTiene && !await _leerLoQueTiene()) return;

      if (_porResolver.isNotEmpty || _ropaPorResolver.isNotEmpty) {
        setState(() {
          _paso = _pasoDeBienes;
          guardando = false;
          conFaltas = false;
        });
        return;
      }
    }

    // NÓMINA 8D — ANTES DE DAR DE BAJA, LO QUE DEBE. Se consulta una vez; si debe algo, se
    // decide en su paso.
    if (_paso != _pasoDeSaldos && widget.veDescuentos) {
      if (_saldos == null) {
        final leido = await d.repositorio.descuentos.paraLaBaja(d.empresaId, d.empleadoId);

        if (!mounted) return;

        switch (leido) {
          case Err(:final failure):
            return seRechazo(failure);
          case Ok(value: final saldos):
            _saldos = saldos;
            _porDecidir = [
              for (final (i, x) in saldos.descuentos.indexed)
                if (saldos.decidible(i) > 0) _SaldoPorDecidir(x, saldos.decidible(i)),
            ];
        }
      }

      if (_porDecidir.isNotEmpty) {
        setState(() {
          _paso = _pasoDeSaldos;
          guardando = false;
          // LO QUE FALTA DEL PASO 2 se dice hasta que se intente dar de baja ahí.
          conFaltas = false;
        });
        return;
      }
    }

    final r = await d.repositorio.darDeBaja(
      d.empresaId,
      d.empleadoId,
      BajaPorGuardar(
        ultimoDia: _ultimoDia,
        motivo: _motivo!,
        notas: _notas.text,
        saldos: [for (final s in _porDecidir) s.enLaBaja],
        bienes: widget.bienes == null || _bienes == null ? null : [for (final b in _porResolver) b.enLaBaja.enJson],
        uniforme: _uniformeEnJson,
      ),
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  Future<void> _salir() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_paso == _pasoDeSaldos) return _paso2();
    if (_paso == _pasoDeBienes) return _pasoDeLosBienes();

    final f = _faltasCon(todas: conFaltas);
    final ingreso = widget.ingreso;
    final elegido = _elegido;

    return cuadroDeDosLados(
      titulo: 'Dar de baja',
      boton: 'Dar de baja',
      destruye: true,
      alAzul: [
        ..._quien(widget.donde, 'Dar de baja a'),
        if (ingreso != null)
          Vidrio(
            'Trabajó con nosotros',
            key: const Key('baja-permanencia'),
            valor: duracion(ingreso, _ultimoDia),
            nota:
                'del ${fechaDeNegocioCorta(ingreso)} al ${fechaDeNegocioCorta(_ultimoDia)} · '
                '${cuantos(_ultimoDia.diasDesde(ingreso) + 1, 'día', 'días')}',
            grande: true,
          ),
        const SizedBox(height: AppSpacing.md),
        Vidrio('Sale de', valor: widget.actual.lugar ?? 'Sin asignar'),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro(
          'Su expediente se queda: lo encuentras en Bajas y se puede reingresar con el mismo '
          'número.',
        ),
      ],
      cuerpo: [
        CampoDeFecha(
          key: const Key('baja-fecha'),
          etiqueta: 'Último día que trabajó',
          dia: _ultimoDia,
          falta: f['fecha'],
          alElegir: (d) => setState(() => _ultimoDia = d),
        ),
        const TituloDeSeccion('Motivo'),
        switch (_motivos) {
          null => const Center(child: CircularProgressIndicator()),
          Err(:final failure) => _Falta(
            'No se pudieron leer los motivos. ${MensajesHumanos.deEmpresa(failure)}',
          ),
          Ok(:final value) => Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final m in value)
                _Opcion(
                  key: Key('baja-motivo-${m.codigo}'),
                  texto: m.nombre,
                  avisa: m.avisaAlRecontratar,
                  elegida: _motivo == m.codigo,
                  alElegir: () => setState(() => _motivo = m.codigo),
                ),
            ],
          ),
        },
        if (f['motivo'] case final x?) _Falta(x),
        if (elegido != null && elegido.avisaAlRecontratar)
          const AvisoDeDinero(
            key: Key('baja-avisa'),
            tono: TonoDelAviso.ambar,
            titulo: 'Este motivo deja un aviso',
            detalle: 'Si alguien lo quiere recontratar, va a ver este antecedente antes.',
          )
        else
          Row(
            spacing: 6,
            children: [
              Icon(Icons.warning_amber_rounded, size: 16, color: context.colors.warning),
              Expanded(
                child: Text(
                  'Los del triángulo dejan un aviso para quien lo quiera recontratar.',
                  style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                ),
              ),
            ],
          ),
        _campoDeNotas(
          'baja-notas',
          (elegido?.pideObservaciones ?? false) ? 'Escribe qué pasó' : 'Observaciones (si quieres)',
          _notas,
          () => setState(() {}),
          falta: f['notas'],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- el paso 2

  /// NÓMINA 8D (p8e-7) — **tiene saldo por cobrar**: qué pasa con cada descuento antes de darlo
  /// de baja. Ninguna opción viene elegida: lo decide quien da de baja.
  Widget _paso2() {
    final s = _saldos!;
    final moneda = _porDecidir.first.descuento.moneda;
    String dinero(int m) => importeEnPantalla(m, moneda);
    final antes = s.totalAntesDeDescuentosMenores;
    final todo = _porDecidir.fold(0, (t, x) => t + x.decidible);
    final decidido = _porDecidir.every((x) => x.decision != null);
    final seCobra = _porDecidir.fold(0, (t, x) => t + x.seCobra);

    return CuadroDeDosLados(
      titulo: 'Tiene saldo por cobrar',
      aviso: rechazo,
      alAzul: [
        ..._quien(widget.donde, 'Dar de baja'),
        if ((s.nomina, s.totalMenores) case (final n?, final t?))
          RenglonDelAzul('Le debemos ($n)', dinero(t)),
        for (final x in _porDecidir)
          RenglonDelAzul('Nos debe (${x.descuento.folio})', dinero(x.decidible)),
        if (antes != null) ...[
          const SizedBox(height: AppSpacing.md),
          VidrioDelAzul(
            key: const Key('baja-le-tocan'),
            titulo: decidido ? 'Con lo que decidiste, en su última nómina' : 'Si se cobra todo en su última nómina',
            valor: 'le tocan ${dinero((antes - (decidido ? seCobra : todo)).clamp(0, antes))}',
            nota: 'en vez de ${dinero(s.totalMenores ?? antes)}',
          ),
          if (antes - (decidido ? seCobra : todo) < 0) ...[
            const SizedBox(height: AppSpacing.sm),
            const TextoClaro(
              'No le alcanza para cobrarlo todo: la nómina te va a preguntar qué hacer antes de '
              'cerrarla.',
            ),
          ],
        ] else ...[
          const SizedBox(height: AppSpacing.md),
          const TextoClaro('No tiene una nómina en borrador: lo que se cobre entra en la siguiente que se genere.'),
        ],
      ],
      cuerpo: [
        for (final x in _porDecidir) ..._decidir(x, s, dinero),
        Text(
          'Lo que quede sin cobrar aparece en «De quien ya no está», arriba de la lista de '
          'Descuentos, hasta que se le cobre con un abono o se perdone.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
      botones: [
        TextButton.icon(
          key: const Key('baja-anterior'),
          onPressed: guardando
              ? null
              : () => setState(() => _paso = _porResolver.isEmpty && _ropaPorResolver.isEmpty ? _pasoDeDatos : _pasoDeBienes),
          icon: const Icon(Icons.chevron_left),
          label: const Text('Anterior'),
        ),
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: guardando ? null : _salir,
        ),
        RisegButton(
          key: const Key('baja-guardar'),
          label: 'Dar de baja',
          variant: RisegButtonVariant.danger,
          loading: guardando,
          onPressed: guardar,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- lo que tiene a cargo (9C)

  /// ACTIVOS 9C (p9a-10) — **lo que tiene a cargo**: cada bien se resuelve antes de darlo de baja.
  /// Nada viene elegido: lo decide quien da de baja.
  Widget _pasoDeLosBienes() {
    final b = _bienes;
    final ropa = _ropa;
    final piezas = _ropaPorResolver.fold(0, (s, x) => s + x.articulo.tiene);
    final resguardos = {...?b?.resguardos, ...?ropa?.resguardos}.toList();
    final hayDeuda = widget.veDescuentos && (_saldos == null || _porDecidir.isNotEmpty);

    return CuadroDeDosLados(
      titulo: 'Lo que tiene a cargo',
      aviso: rechazo,
      alAzul: [
        ..._quien(widget.donde, 'Dar de baja'),
        RenglonDelAzul(
          'Tiene a cargo',
          [
            if (b != null && b.bienes.isNotEmpty) cuantos(b.bienes.length, 'activo', 'activos'),
            if (piezas > 0) cuantos(piezas, 'artículo', 'artículos'),
          ].join(' · '),
        ),
        if (b != null && b.costoMenores > 0) RenglonDelAzul('Valen de compra', importeEnPantalla(b.costoMenores)),
        // LOS FOLIOS VAN DEBAJO: VARIOS A LA DERECHA APLASTAN EL TÍTULO.
        if (resguardos.isNotEmpty) RenglonDelAzul('Resguardos', '${resguardos.length}', debajo: resguardos.join(' · ')),
        if (_cobroDeLaRopa > 0 && _cobrarRopa != false)
          RenglonDelAzul('Se le cobraría', importeEnPantalla(_cobroDeLaRopa), resaltado: true),
        const SizedBox(height: AppSpacing.md),
        const VidrioDelAzul(
          key: Key('baja-bienes-resuelve'),
          titulo: 'Antes de darlo de baja',
          valor: 'resuelve cada uno',
          nota: 'nada se queda sin dueño',
        ),
      ],
      cuerpo: [
        for (final x in _porResolver) _resolver(x),
        if (ropa != null && _ropaPorResolver.isNotEmpty) ..._laRopa(ropa),
        Text(
          [
            if (widget.bienes?.cobrar ?? false) 'El cobro crea un descuento (DES-…) que entra en su última nómina, igual que en Descuentos.',
            if (_porResolver.isNotEmpty) 'Lo que pasa a otra persona saca su resguardo nuevo para firmar.',
          ].join(' '),
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
      botones: [
        TextButton.icon(
          key: const Key('baja-anterior'),
          onPressed: guardando ? null : () => setState(() => _paso = _pasoDeDatos),
          icon: const Icon(Icons.chevron_left),
          label: const Text('Anterior'),
        ),
        RisegButton(label: 'Cancelar', variant: RisegButtonVariant.ghost, onPressed: guardando ? null : _salir),
        RisegButton(
          key: const Key('baja-guardar'),
          label: hayDeuda ? 'Siguiente' : 'Dar de baja',
          variant: hayDeuda ? RisegButtonVariant.primary : RisegButtonVariant.danger,
          loading: guardando,
          onPressed: guardar,
        ),
      ],
    );
  }

  /// COMPRAS E INVENTARIO 10B (p10-11) — su uniforme y equipo: cuántas regresó de cada cosa y si
  /// se cobra lo que falta.
  List<Widget> _laRopa(inv.LoQueTiene t) {
    final colors = context.colors;
    final hayUsado = _ropaPorResolver.any((x) => (x.piezas ?? 0) > 0 && x.como == inv.ComoRegresa.usado);
    final faltan = _ropaPorResolver.where((x) => x.faltan > 0).toList();
    final puedeCobrar = widget.uniforme?.cobrar ?? false;
    final falta = conFaltas ? _faltaDeLaRopa : null;

    String corto(inv.ComoRegresa c) => switch (c) {
      inv.ComoRegresa.usado => 'Usado',
      inv.ComoRegresa.lavanderia => 'Lavandería',
      _ => 'Se desecha',
    };

    return [
      Container(
        key: const Key('baja-uniforme'),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: AppRadius.mdRadius,
          border: Border.all(color: colors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Row(
              children: [
                const Expanded(child: Text('Uniforme y equipo', style: AppTypography.bodyStrong)),
                Text(t.resguardos.join(' · '), style: AppTypography.caption.copyWith(color: colors.textMuted)),
              ],
            ),
            for (final x in _ropaPorResolver)
              Container(
                key: Key('baja-uniforme-${x.articulo.renglonId}'),
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
                child: Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 220,
                      child: ArribaYAbajo(
                        x.articulo.articulo,
                        [
                          if (x.articulo.talla.isNotEmpty) 'talla ${x.articulo.talla}',
                          'tiene ${x.articulo.tiene}',
                          if (x.articulo.estado.codigo == 'usado') 'usada',
                        ].join(' · '),
                      ),
                    ),
                    SizedBox(
                      width: 90,
                      child: RisegTextField(
                        key: Key('baja-uniforme-${x.articulo.renglonId}-regreso'),
                        label: 'Regresó',
                        controller: x.regreso,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if ((x.piezas ?? 0) > 0)
                      Segmentos(
                        children: [
                          for (final c in inv.ComoRegresa.alDarDeBaja)
                            if (c != inv.ComoRegresa.usado || x.articulo.seVuelveAEntregar)
                              Segmento(
                                key: Key('baja-uniforme-${x.articulo.renglonId}-${c.codigo}'),
                                texto: corto(c),
                                marcado: x.como == c,
                                alPulsar: () => setState(() => x.como = c),
                              ),
                        ],
                      ),
                    Text(
                      x.faltan == 0 ? '—' : '${x.faltan} · se cobra ${importeEnPantalla(x.cobro)}',
                      style: x.faltan == 0 ? AppTypography.body.copyWith(color: colors.textMuted) : AppTypography.bodyStrong,
                    ),
                  ],
                ),
              ),
            if (hayUsado)
              SizedBox(
                width: 320,
                child: RisegSelect<String>(
                  key: const Key('baja-uniforme-bodega'),
                  label: 'Lo que regresó bien entra a *',
                  value: _bodegaDeLaRopa,
                  hint: 'Elige la bodega',
                  items: [for (final b in t.bodegas) RisegSelectItem(value: b.id, label: b.nombre)],
                  onChanged: (v) => setState(() => _bodegaDeLaRopa = v),
                ),
              ),
          ],
        ),
      ),
      if (faltan.isNotEmpty)
        Container(
          key: const Key('baja-uniforme-cobro'),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: AppRadius.mdRadius,
            border: Border.all(color: colors.warning),
          ),
          child: Row(
            spacing: AppSpacing.md,
            children: [
              Icon(Icons.payments_outlined, color: colors.warning),
              Expanded(
                child: ArribaYAbajo(
                  _cobrarRopa == false
                      ? 'No se le cobra lo que no regresó'
                      : 'Se le cobra ${importeEnPantalla(_cobroDeLaRopa)} en su última nómina',
                  puedeCobrar
                      ? 'lo que no regresó, a lo que valía al entregarse'
                      : 'cobrarlo pide poder registrar descuentos',
                ),
              ),
              if (puedeCobrar)
                Segmentos(
                  children: [
                    Segmento(
                      key: const Key('baja-uniforme-cobrar'),
                      texto: 'Cobrar',
                      marcado: _cobrarRopa == true,
                      alPulsar: () => setState(() => _cobrarRopa = true),
                    ),
                    Segmento(
                      key: const Key('baja-uniforme-no-cobrar'),
                      texto: 'No cobrar',
                      marcado: _cobrarRopa == false,
                      alPulsar: () => setState(() => _cobrarRopa = false),
                    ),
                  ],
                ),
            ],
          ),
        ),
      if (falta != null) _Falta(falta),
      Text(
        'Lo que regresa entra a la bodega como usado, va a lavandería o se desecha, igual que en «Recibir lo que regresa».',
        style: AppTypography.caption.copyWith(color: colors.textMuted),
      ),
    ];
  }

  Widget _resolver(_BienPorResolver x) {
    final colors = context.colors;
    final b = x.bien;
    final o = _opciones;
    final permisos = widget.bienes!;
    final folio = b.folio;
    void cambia(VoidCallback c) => setState(c);

    final debajo = [
      'desde ${pa.diaDeActivo(b.desde)}',
      if (b.lineas.isNotEmpty) b.lineas.map((l) => l.numero).join(' · '),
      if (b.condicion case final c?) 'condición ${c.nombre.toLowerCase()}',
      if (b.costoMenores case final c? when b.lineas.isEmpty && b.condicion == null) 'costó ${importeEnPantalla(c)}',
    ].join(' · ');

    Widget condicion(String llave) => Segmentos(
      children: [
        for (final c in act.CondicionDeActivo.values)
          Segmento(
            key: Key('$llave-${c.codigo}'),
            texto: c.nombre,
            marcado: c == x.condicion,
            alPulsar: () => cambia(() => x.condicion = c),
          ),
      ],
    );

    final opciones = [
      act.QuePasaConElBien.devolvio,
      act.QuePasaConElBien.pasa,
      if (permisos.darDeBaja) act.QuePasaConElBien.perdido,
    ];

    return Container(
      key: Key('baja-bien-$folio'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(
          color: x.quePasa == act.QuePasaConElBien.perdido ? colors.warning : colors.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.xs),
                decoration: BoxDecoration(color: colors.surfaceSunken, borderRadius: AppRadius.mdRadius),
                child: Icon(pa.iconoDeFamilia(b.familia), size: 20, color: colors.textMuted),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$folio · ${b.nombre}${b.lineas.isEmpty ? '' : b.lineas.length == 1 ? ' y su línea' : ' y sus líneas'}',
                      style: AppTypography.bodyStrong,
                    ),
                    Text(debajo, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Segmentos(
              children: [
                for (final q in opciones)
                  Segmento(
                    key: Key('baja-bien-$folio-${q.codigo}'),
                    texto: q.nombre,
                    marcado: q == x.quePasa,
                    alPulsar: () => cambia(() => x.quePasa = q),
                  ),
              ],
            ),
          ),
          ...switch (x.quePasa) {
            null => [if (conFaltas) _Falta(x.falta!)],
            act.QuePasaConElBien.devolvio => [
              Align(
                alignment: Alignment.centerLeft,
                child: Segmentos(
                  children: [
                    for (final dd in [act.DondeEsta.sucursal, act.DondeEsta.servicio, act.DondeEsta.fuera])
                      Segmento(
                        key: Key('baja-bien-$folio-donde-${dd.codigo}'),
                        texto: dd.nombre,
                        marcado: dd == x.donde,
                        alPulsar: () => cambia(() => x.donde = dd),
                      ),
                  ],
                ),
              ),
              EnFila([
                switch (x.donde) {
                  act.DondeEsta.servicio => RisegSelect<String>(
                    key: Key('baja-bien-$folio-servicio'),
                    label: 'Queda en el servicio',
                    value: x.servicioId,
                    hint: o == null ? 'No se pudo leer' : 'Elige el servicio',
                    enabled: o != null,
                    items: [for (final s in o?.servicios ?? const <act.LugarParaEntregar>[]) RisegSelectItem(value: s.id, label: s.enPantalla)],
                    onChanged: (v) => cambia(() => x.servicioId = v),
                  ),
                  act.DondeEsta.fuera => RisegTextField(
                    key: Key('baja-bien-$folio-lugar'),
                    label: 'Dónde queda',
                    hint: 'Ej. Taller Hernández',
                    controller: x.lugar,
                    inputFormatters: [LengthLimitingTextInputFormatter(120)],
                    onChanged: (_) => cambia(() {}),
                  ),
                  _ => RisegSelect<String>(
                    key: Key('baja-bien-$folio-sucursal'),
                    label: 'Queda en',
                    value: x.sucursalId,
                    hint: o == null ? 'No se pudo leer' : 'Elige la sucursal o bodega',
                    enabled: o != null,
                    items: [for (final s in o?.sucursales ?? const <act.LugarParaEntregar>[]) RisegSelectItem(value: s.id, label: s.enPantalla)],
                    onChanged: (v) => cambia(() => x.sucursalId = v),
                  ),
                },
              ]),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Condición', style: AppTypography.label.copyWith(color: colors.textMuted)),
                  condicion('baja-bien-$folio-condicion'),
                ],
              ),
              if (conFaltas && x.falta != null) _Falta(x.falta!),
            ],
            act.QuePasaConElBien.pasa => [
              RisegSelect<String>(
                key: Key('baja-bien-$folio-persona'),
                label: 'A quién',
                value: x.empleadoId,
                hint: o == null ? 'No se pudo leer' : 'Elige a la persona',
                enabled: o != null,
                items: [
                  for (final p in o?.personas ?? const <act.PersonaParaEntregar>[])
                    if (p.id != widget.donde.empleadoId) RisegSelectItem(value: p.id, label: p.enPantalla),
                ],
                onChanged: (v) => cambia(() => x.empleadoId = v),
              ),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(b.pideCondicion ? 'Condición *' : 'Condición', style: AppTypography.label.copyWith(color: colors.textMuted)),
                  condicion('baja-bien-$folio-condicion'),
                ],
              ),
              if (conFaltas && x.falta != null) _Falta(x.falta!),
            ],
            act.QuePasaConElBien.perdido => [
              EnFila([
                RisegTextField(
                  key: Key('baja-bien-$folio-que-paso'),
                  label: 'Qué pasó *',
                  hint: 'Ej. dice que se lo robaron en la obra',
                  controller: x.quePaso,
                  inputFormatters: [LengthLimitingTextInputFormatter(300)],
                  onChanged: (_) => cambia(() {}),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Segmentos(
                    children: [
                      for (final m in [act.MotivoDeBaja.robado, act.MotivoDeBaja.danado])
                        Segmento(
                          key: Key('baja-bien-$folio-motivo-${m.codigo}'),
                          texto: m.nombre,
                          marcado: m == x.motivo,
                          alPulsar: () => cambia(() => x.motivo = m),
                        ),
                    ],
                  ),
                ),
              ]),
              if (permisos.cobrar)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('¿Se le cobra?', style: AppTypography.label.copyWith(color: colors.textMuted)),
                    Segmentos(
                      children: [
                        Segmento(
                          key: Key('baja-bien-$folio-cobrar-no'),
                          texto: 'No',
                          marcado: !x.cobrar,
                          alPulsar: () => cambia(() => x.cobrar = false),
                        ),
                        Segmento(
                          key: Key('baja-bien-$folio-cobrar-si'),
                          texto: 'Sí, con un descuento',
                          marcado: x.cobrar,
                          alPulsar: () => cambia(() => x.cobrar = true),
                        ),
                      ],
                    ),
                  ],
                ),
              EnFila([
                if (x.cobrar && permisos.cobrar)
                  CampoDeImporte(
                    key: Key('baja-bien-$folio-cuanto'),
                    etiqueta: 'Cuánto · en su última nómina',
                    campo: x.cuanto,
                    alCambiar: () => cambia(() {}),
                  ),
                Text(
                  'El activo se da de baja · motivo «${x.motivo.nombre}»'
                  '${b.lineas.isEmpty ? '' : ', con su línea'}',
                  style: AppTypography.body.copyWith(color: colors.textMuted),
                ),
              ]),
              if (conFaltas && x.falta != null) _Falta(x.falta!),
            ],
          },
        ],
      ),
    );
  }

  /// Sólo la primera letra, y no en un folio ni una sigla («ENT-000001», «IMSS»): lo demás se
  /// queda como se escribió, con sus nombres propios.
  static String _conMinuscula(String t) {
    if (t.isEmpty) return t;
    if (t.length > 1 && t[1] != t[1].toLowerCase()) return t;

    return t[0].toLowerCase() + t.substring(1);
  }

  List<Widget> _decidir(_SaldoPorDecidir x, SaldosParaLaBaja s, String Function(int) dinero) {
    final d = x.descuento;
    final folio = d.folio;
    final que = [_conMinuscula(d.queEs), if (d.concepto case final c?) _conMinuscula(c)].join(': ');
    final enSuNomina = s.nomina ?? 'Su última nómina';
    final antes = s.totalAntesDeDescuentosMenores;

    return [
      AvisoDeDinero(
        key: Key('baja-saldo-$folio'),
        tono: TonoDelAviso.ambar,
        titulo: 'Debe ${dinero(x.decidible)} de $que ($folio)',
        detalle: 'Antes de darlo de baja, decide qué pasa con ese saldo.',
      ),
      OpcionConCirculo(
        key: Key('baja-saldo-$folio-cobrar_todo'),
        titulo: 'Cobrarlo completo en su última nómina',
        detalle: [
          '$enSuNomina le cobra los ${dinero(x.decidible)} de una vez',
          if (antes case final a? when _porDecidir.length == 1 && a >= x.decidible)
            'le tocan ${dinero(a - x.decidible)}',
        ].join(': '),
        elegida: x.decision == DecisionEnLaBaja.cobrarTodo,
        alElegir: () => setState(() => x.decision = DecisionEnLaBaja.cobrarTodo),
      ),
      OpcionConCirculo(
        key: Key('baja-saldo-$folio-cobrar_parte'),
        titulo: 'Cobrar lo que se pueda y decidir el resto después',
        detalle: 'Tú dices cuánto en su última nómina; lo demás queda «De quien ya no está»',
        elegida: x.decision == DecisionEnLaBaja.cobrarParte,
        alElegir: x.decidible < 2 ? null : () => setState(() => x.decision = DecisionEnLaBaja.cobrarParte),
      ),
      if (x.decision == DecisionEnLaBaja.cobrarParte)
        Padding(
          padding: const EdgeInsets.only(left: 34),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 260,
              child: CampoDeImporte(
                key: Key('baja-saldo-$folio-cuanto'),
                etiqueta: 'Cuánto',
                campo: x.cuanto,
                falta: conFaltas ? x.falta : null,
                alCambiar: () => setState(() {}),
              ),
            ),
          ),
        ),
      OpcionConCirculo(
        key: Key('baja-saldo-$folio-perdonar'),
        titulo: 'Perdonarlo',
        detalle: 'Se cancela el saldo con su motivo. No se borra: queda en «Cancelados»',
        elegida: x.decision == DecisionEnLaBaja.perdonar,
        alElegir: () => setState(() => x.decision = DecisionEnLaBaja.perdonar),
      ),
      if (x.decision == DecisionEnLaBaja.perdonar)
        Padding(
          padding: const EdgeInsets.only(left: 34),
          child: RisegTextField(
            key: Key('baja-saldo-$folio-motivo'),
            label: 'Por qué se perdona',
            controller: x.porque,
            errorText: conFaltas ? x.falta : null,
            maxLines: 2,
            inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
            onChanged: (_) => setState(() {}),
          ),
        ),
      if (conFaltas && x.decision == null) _Falta(x.falta!),
      const SizedBox(height: AppSpacing.sm),
    ];
  }
}

// ===========================================================================
// Reingresar
// ===========================================================================

class _Reingreso extends StatefulWidget {
  const _Reingreso({
    required this.donde,
    required this.numero,
    required this.antecedentes,
    required this.veSueldo,
  });

  final DondeCaptura donde;
  final int numero;
  final List<Antecedente> antecedentes;
  final bool veSueldo;

  @override
  State<_Reingreso> createState() => _ReingresoState();
}

class _ReingresoState extends State<_Reingreso>
    with DeclaraSuTrabajoSinGuardar<_Reingreso>, CuadroQueGuarda, _EligeDestino<_Reingreso> {
  DiaDeNegocio _ingreso = DiaDeNegocio.hoy();
  bool _reviso = false;

  @override
  DondeCaptura get dc => widget.donde;

  @override
  bool get veSueldo => widget.veSueldo;

  @override
  String get prefijo => 'reingreso';

  @override
  String get llave => 'reingreso';

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get queSePierde => 'el reingreso de ${widget.donde.nombre}';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (servicioId != null || sucursalId != null || sueldo.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    leerDestinos();
  }

  @override
  void dispose() {
    sueldo.dispose();
    bono.dispose();
    super.dispose();
  }

  bool get _conAntecedentes => widget.antecedentes.isNotEmpty;

  Map<String, String> _faltasCon({required bool todas}) => {
    ...faltasDelDestino(conFaltas: todas),
    if (todas && _conAntecedentes && !_reviso)
      'reviso': 'Marca que revisaste sus antecedentes para poder reingresarlo.',
  };

  @override
  bool get listo => _faltasCon(todas: true).isEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final c = destino(_ingreso);
    final r = await d.repositorio.reingresar(
      d.empresaId,
      d.empleadoId,
      ReingresoPorGuardar(
        ingreso: _ingreso,
        revisoAntecedentes: _reviso,
        puestoId: c.puestoId,
        servicioId: c.servicioId,
        lineaId: c.lineaId,
        modalidadId: c.modalidadId,
        turno: c.turno,
        sucursalId: c.sucursalId,
        sueldoMenores: c.sueldoMenores,
        bonoMenores: c.bonoMenores,
        moneda: c.moneda,
        porDia: c.porDia,
      ),
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = _faltasCon(todas: conFaltas);

    return cuadroDeDosLados(
      titulo: 'Reingresar',
      boton: 'Reingresar',
      alAzul: [
        ..._quien(widget.donde, 'Reingresar a'),
        Vidrio(
          'Conserva su número',
          key: const Key('reingreso-numero'),
          valor: 'No. ${widget.numero}',
          nota: 'y todo su expediente: lo de antes se queda en su historial',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.md),
        Vidrio(
          'Entra a trabajar el',
          valor: fechaDeNegocioCorta(_ingreso),
          nota: adondeVa ?? 'elige a dónde',
          bueno: adondeVa != null,
        ),
      ],
      cuerpo: [
        if (_conAntecedentes) ...[
          AvisoDeDinero(
            key: const Key('reingreso-antecedentes'),
            tono: TonoDelAviso.ambar,
            titulo: 'Tiene antecedentes que conviene revisar',
            detalle: [
              for (final a in widget.antecedentes)
                '${a.motivo} (${fechaDeNegocioCorta(a.dia)})'
                    '${a.observaciones == null ? '' : ': ${a.observaciones}'}',
            ].join(' · '),
          ),
          RisegCheckbox(
            key: const Key('reingreso-reviso'),
            label: 'Lo revisé y aun así lo quiero recontratar',
            value: _reviso,
            onChanged: (v) => setState(() => _reviso = v),
          ),
          if (f['reviso'] case final x?) _Falta(x),
        ],
        const TituloDeSeccion('¿Dónde va a trabajar?'),
        selectorDeDonde(conTodaviaNo: true),
        ...switch (dondeVa) {
          DondeTrabaja.servicio => enServicio(f),
          DondeTrabaja.sucursal => enSucursal(f),
          DondeTrabaja.todaviaNo => [
            Text(
              'Queda como «Sin asignar». Su servicio o su sucursal se le dan después, desde su '
              'expediente.',
              style: AppTypography.body.copyWith(color: context.colors.textMuted),
            ),
          ],
        },
        CampoDeFecha(
          key: const Key('reingreso-fecha'),
          etiqueta: 'Entra a trabajar el',
          dia: _ingreso,
          puedeSerFuturo: true,
          alElegir: (d) => setState(() => _ingreso = d),
        ),
        if (dondeVa != DondeTrabaja.todaviaNo) ...[
          const TituloDeSeccion('Su sueldo'),
          ...sueldoYBono(f),
        ],
      ],
    );
  }
}

// ===========================================================================
// Ficha técnica
// ===========================================================================

class _Ficha extends StatefulWidget {
  const _Ficha({required this.donde, required this.protegidos, required this.abrir});

  final DondeCaptura donde;
  final bool protegidos;
  final AbridorDeArchivo abrir;

  @override
  State<_Ficha> createState() => _FichaState();
}

class _FichaState extends State<_Ficha> with DeclaraSuTrabajoSinGuardar<_Ficha> {
  Result<OpcionesDeFicha>? _opciones;
  final Set<String> _marcadas = {};
  final Map<String, String> _evaluaciones = {};
  bool _viendo = false;
  bool _generando = false;
  bool _yaQuedo = false;
  String? _rechazo;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get queSePierde => 'la ficha técnica de ${widget.donde.nombre}';

  /// Elegir secciones no es trabajo escrito: cerrar no pierde nada que costara.
  @override
  bool get hayCambiosSinGuardar => false;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final d = widget.donde;
    final r = await d.repositorio.opcionesDeFicha(d.empresaId, d.empleadoId);

    if (!mounted) return;

    setState(() {
      _opciones = r;

      if (r case Ok(:final value)) {
        for (final s in value.secciones) {
          if (s.fija || (s.disponible && _sePuede(s))) _marcadas.add(s.codigo);
        }
        for (final tipo in evaluacionDeLaSeccion.values) {
          if (value.de(tipo).firstOrNull case final e?) _evaluaciones[tipo] = e.id;
        }
      }
    });
  }

  /// Lo sensible —teléfono y correo, las evaluaciones— sólo con el permiso de datos protegidos.
  bool _sePuede(SeccionDisponible s) => !s.sensible || widget.protegidos;

  FichaPorPedir get _pedido {
    final secciones = _opciones?.when(ok: (o) => o.secciones, failure: (_) => null) ?? const [];

    return FichaPorPedir(
      secciones: [
        for (final s in secciones)
          if (_marcadas.contains(s.codigo)) s.codigo,
      ],
      evaluaciones: _evaluaciones,
    );
  }

  Future<void> _verComoQueda() async {
    setState(() {
      _viendo = true;
      _rechazo = null;
    });

    final d = widget.donde;
    final r = await d.repositorio.vistaPreviaDeFicha(d.empresaId, d.empleadoId, _pedido);

    if (!mounted) return;

    setState(() => _viendo = false);

    switch (r) {
      case Ok(:final value):
        widget.abrir(value);
      case Err(:final failure):
        setState(() => _rechazo = MensajesHumanos.deMutacion(failure));
    }
  }

  Future<void> _generar() async {
    setState(() {
      _generando = true;
      _rechazo = null;
    });

    final d = widget.donde;
    final r = await d.repositorio.generarFicha(d.empresaId, d.empleadoId, _pedido);

    if (!mounted) return;

    switch (r) {
      case Ok(:final value):
        final pdf = await d.repositorio.bajarFicha(
          d.empresaId,
          d.empleadoId,
          FichaEmitida(value.id, value.folio, DateTime.now()),
        );
        if (pdf case Ok(value: final archivo)) widget.abrir(archivo);
        if (!mounted) return;
        _yaQuedo = true;
        Navigator.of(context).pop(true);
      case Err(:final failure):
        setState(() {
          _generando = false;
          _rechazo = MensajesHumanos.deMutacion(failure);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ocupado = _viendo || _generando;
    final opciones = _opciones;
    final colors = context.colors;
    final cuantas = _marcadas.length;

    return CuadroDeDosLados(
      key: const Key('ficha'),
      titulo: 'Generar ficha técnica',
      aviso: _rechazo,
      alAzul: [
        ..._quien(widget.donde, 'Ficha técnica de'),
        Vidrio(
          'Va a llevar',
          key: const Key('ficha-cuantas'),
          valor: cuantos(cuantas, 'sección', 'secciones'),
          nota: 'nombre, edad y experiencia van siempre',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.md),
        const Vidrio(
          'Nunca lleva',
          valor: 'CURP, RFC ni NSS',
          nota: 'Es para el cliente: sus datos protegidos no salen.',
        ),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro(
          'Al generarla se le da un folio y queda en su expediente. «Ver cómo queda» no la '
          'guarda.',
        ),
      ],
      cuerpo: switch (opciones) {
        null => const [Center(child: CircularProgressIndicator())],
        Err(:final failure) => [
          _Falta('No se pudieron leer las secciones. ${MensajesHumanos.deEmpresa(failure)}'),
        ],
        Ok(:final value) => [
          const TituloDeSeccion('¿Qué secciones lleva?'),
          for (final s in value.secciones) ...[
            RisegCheckbox(
              key: Key('ficha-seccion-${s.codigo}'),
              label: s.nombre,
              value: _marcadas.contains(s.codigo),
              enabled: !s.fija && s.disponible && _sePuede(s) && !ocupado,
              nota: s.fija
                  ? 'Va siempre'
                  : !s.disponible
                  ? 'No lo tiene capturado'
                  : !_sePuede(s)
                  ? 'Con permiso de datos protegidos'
                  : null,
              onChanged: (v) => setState(() => v ? _marcadas.add(s.codigo) : _marcadas.remove(s.codigo)),
            ),
            if (evaluacionDeLaSeccion[s.codigo] case final tipo?
                when _marcadas.contains(s.codigo) && value.de(tipo).length > 1)
              Padding(
                padding: const EdgeInsets.only(left: 40, bottom: AppSpacing.sm),
                child: RisegSelect<String>(
                  key: Key('ficha-evaluacion-$tipo'),
                  label: '¿Cuál?',
                  value: _evaluaciones[tipo],
                  items: [
                    for (final e in value.de(tipo))
                      RisegSelectItem(
                        value: e.id,
                        label: 'La del ${fechaDeNegocioCorta(e.dia)}${e.esLaUltima ? ' (la última)' : ''}',
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    if (v != null) _evaluaciones[tipo] = v;
                  }),
                ),
              ),
          ],
          Text(
            'CURP, RFC y NSS nunca salen en la ficha.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      },
      botones: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: ocupado || _yaQuedo ? null : () => Navigator.of(context).pop(),
        ),
        RisegButton(
          key: const Key('ficha-ver'),
          label: 'Ver cómo queda',
          icon: Icons.visibility_outlined,
          variant: RisegButtonVariant.secondary,
          loading: _viendo,
          onPressed: opciones is Ok<OpcionesDeFicha> && !ocupado ? _verComoQueda : null,
        ),
        RisegButton(
          key: const Key('ficha-generar'),
          label: 'Generar PDF',
          icon: Icons.picture_as_pdf_outlined,
          loading: _generando,
          onPressed: opciones is Ok<OpcionesDeFicha> && !ocupado ? _generar : null,
        ),
      ],
    );
  }
}

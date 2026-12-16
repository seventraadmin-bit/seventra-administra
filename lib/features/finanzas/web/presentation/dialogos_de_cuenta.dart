/// **Los tres cuadros de una cuenta por cobrar**: la promesa de pago (f4-3), corregirla (f4-4)
/// y cancelarla (f4-5).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../modelos/cuenta_por_cobrar.dart';
import 'piezas_de_documento.dart';

enum ActoDeCuenta { promesa, corregir, cancelar }

/// Devuelve qué se hizo, para decirlo, o nulo si se salió sin guardar.
Future<String?> mostrarActoDeCuenta(
  BuildContext context,
  ActoDeCuenta acto, {
  required CuentasPorCobrarRepositorioHttp repositorio,
  required String empresaId,
  required CuentaPorCobrar cuenta,
  required GuardiaDeSalida guardia,
}) {
  final de = (repositorio: repositorio, empresaId: empresaId, cuenta: cuenta, guardia: guardia);

  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => switch (acto) {
      ActoDeCuenta.promesa => _Promesa(de),
      ActoDeCuenta.corregir => _Correccion(de),
      ActoDeCuenta.cancelar => _Cancelacion(de),
    },
  );
}

typedef _DeCual = ({
  CuentasPorCobrarRepositorioHttp repositorio,
  String empresaId,
  CuentaPorCobrar cuenta,
  GuardiaDeSalida guardia,
});

/// Lo común: el motivo, lo que falta por llenar, el rechazo y salir sin guardar.
abstract class _Cuadro extends StatefulWidget {
  const _Cuadro(this.de);

  final _DeCual de;
}

abstract class _EstadoDelCuadro extends State<_Cuadro>
    with DeclaraSuTrabajoSinGuardar<_Cuadro> {
  late final motivo = TextEditingController(text: motivoAlAbrir);

  bool guardando = false;
  bool _mostrarFaltas = false;
  String? _rechazo;

  CuentaPorCobrar get cuenta => widget.de.cuenta;

  /// «la factura» o «el recibo».
  String get laFactura => cuenta.esFactura ? 'la factura' : 'el recibo';

  String get motivoAlAbrir => '';

  Map<String, String> get loQueFalta;

  Future<Result<CuentaPorCobrar>> acto();

  String get hecho;

  Map<String, String> get faltas => _mostrarFaltas ? loQueFalta : const {};

  @override
  GuardiaDeSalida get guardia => widget.de.guardia;

  @override
  bool get hayCambiosSinGuardar => motivo.text != motivoAlAbrir;

  @override
  void dispose() {
    motivo.dispose();
    super.dispose();
  }

  Future<void> guardar() async {
    setState(() {
      _mostrarFaltas = true;
      _rechazo = null;
    });

    if (loQueFalta.isEmpty) await mandar(acto, hecho);
  }

  Future<void> mandar(
    Future<Result<CuentaPorCobrar>> Function() acto,
    String hecho,
  ) async {
    setState(() => guardando = true);

    final resultado = await acto();

    if (!mounted) return;

    resultado.when(
      ok: (_) => Navigator.of(context).pop(hecho),
      failure: (f) => setState(() {
        guardando = false;
        _rechazo = MensajesHumanos.deMutacion(f);
      }),
    );
  }

  Future<void> _salir() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  Widget campoDelMotivo(String etiqueta, {String? ayuda}) => RisegTextField(
    key: const Key('cuenta-motivo'),
    label: etiqueta,
    controller: motivo,
    errorText: faltas['motivo'],
    helperText: ayuda,
    inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
    onChanged: (_) => setState(() {}),
  );

  Widget cuadro({
    required String titulo,
    required List<Widget> cuerpo,
    required String boton,
    String salir = 'Cancelar',
    bool destruye = false,
    Widget? alPie,
  }) => CuadroDeDocumento(
    titulo: titulo,
    subtitulo: [
      '${cuenta.documento.corto} ${cuenta.folio}',
      cuenta.cliente,
      cuenta.nombresDeServicios,
    ].join(' · '),
    aviso: _rechazo,
    alPie: alPie,
    cuerpo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: cuerpo,
    ),
    botones: [
      RisegButton(
        label: salir,
        variant: RisegButtonVariant.ghost,
        onPressed: guardando ? null : _salir,
      ),
      RisegButton(
        key: const Key('cuenta-guardar'),
        label: boton,
        variant: destruye ? RisegButtonVariant.danger : RisegButtonVariant.primary,
        loading: guardando,
        onPressed: guardar,
      ),
    ],
  );
}

// ===========================================================================
// La promesa de pago
// ===========================================================================

class _Promesa extends _Cuadro {
  const _Promesa(super.de);

  @override
  State<_Cuadro> createState() => _PromesaState();
}

class _PromesaState extends _EstadoDelCuadro {
  late DiaDeNegocio? _fecha = cuenta.prometida;

  @override
  String get queSePierde => 'la promesa de pago que estabas anotando';

  @override
  String get motivoAlAbrir => cuenta.loQueDijo ?? '';

  @override
  bool get hayCambiosSinGuardar => super.hayCambiosSinGuardar || _fecha != cuenta.prometida;

  @override
  Map<String, String> get loQueFalta => {
    if (_fecha == null) 'fecha': 'Falta la fecha en que va a pagar.',
    if (motivo.text.trim().isEmpty) 'motivo': 'Escribe qué te dijo.',
  };

  @override
  String get hecho => 'La promesa quedó anotada.';

  @override
  Future<Result<CuentaPorCobrar>> acto() => widget.de.repositorio.prometer(
    widget.de.empresaId,
    cuenta,
    fecha: _fecha!,
    loQueDijo: motivo.text.trim(),
  );

  Future<void> _quitar() async {
    final porque = await mostrarDialogoMotivo(
      context,
      titulo: '¿Quitar la promesa?',
      advertencia: 'La cuenta queda sin fecha prometida. Lo que se debe no cambia.',
      etiquetaMotivo: '¿Por qué?',
      confirmarLabel: 'Quitar la promesa',
      cancelarLabel: 'Volver',
      errorMotivoRequerido: 'Escribe por qué.',
    );

    if (porque == null || !mounted) return;

    await mandar(
      () => widget.de.repositorio.quitarPromesa(widget.de.empresaId, cuenta, motivo: porque),
      'La promesa se quitó.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final vence = fechaDeNegocioCorta(cuenta.vence);
    final vencida = cuenta.estado == EstadoDeCuenta.vencida;
    final yaHabia = cuenta.prometida != null;

    return cuadro(
      titulo: yaHabia ? 'Cambiar la promesa de pago' : 'Anotar una promesa de pago',
      boton: 'Guardar la promesa',
      alPie: yaHabia
          ? TextButton(
              key: const Key('cuenta-quitar-promesa'),
              onPressed: guardando ? null : _quitar,
              child: const Text('Quitar la promesa'),
            )
          : null,
      cuerpo: [
        EnFila([
          RisegDateField(
            label: vencida ? 'Venció' : 'Vence',
            value: cuenta.vence.comoFechaLocal,
            enabled: false,
            onChanged: (_) {},
          ),
          RisegDateField(
            key: const Key('cuenta-prometida'),
            label: '¿Cuándo va a pagar?',
            value: _fecha?.comoFechaLocal,
            errorText: faltas['fecha'],
            firstDate: DiaDeNegocio.hoy().comoFechaLocal,
            onChanged: (v) => setState(() => _fecha = DiaDeNegocio.deFechaLocal(v)),
          ),
        ]),
        campoDelMotivo('¿Qué te dijo?'),
        CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje:
              '${vencida ? 'La cuenta sigue vencida desde el $vence: la promesa no borra el atraso.' : 'La cuenta sigue venciendo el $vence: la promesa no mueve esa fecha.'}'
              ' Te sirve para saber cuándo esperar el dinero.',
        ),
      ],
    );
  }
}

// ===========================================================================
// Corregir
// ===========================================================================

class _Correccion extends _Cuadro {
  const _Correccion(super.de);

  @override
  State<_Cuadro> createState() => _CorreccionState();
}

class _CorreccionState extends _EstadoDelCuadro {
  late DiaDeNegocio _vence = cuenta.vence;
  late final _notas = TextEditingController(text: cuenta.observaciones);

  @override
  String get queSePierde => 'la corrección de la cuenta';

  @override
  bool get hayCambiosSinGuardar =>
      super.hayCambiosSinGuardar ||
      _vence != cuenta.vence ||
      _notas.text != (cuenta.observaciones ?? '');

  @override
  Map<String, String> get loQueFalta => {
    if (motivo.text.trim().isEmpty) 'motivo': 'Escribe por qué se corrige.',
  };

  @override
  String get hecho => 'La cuenta quedó corregida.';

  @override
  Future<Result<CuentaPorCobrar>> acto() => widget.de.repositorio.corregir(
    widget.de.empresaId,
    cuenta,
    vence: _vence,
    observaciones: _notas.text.trim().isEmpty ? null : _notas.text.trim(),
    motivo: motivo.text.trim(),
  );

  @override
  void dispose() {
    _notas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => cuadro(
    titulo: 'Corregir la cuenta',
    boton: 'Guardar la corrección',
    cuerpo: [
      EnFila([
        RisegDateField(
          key: const Key('cuenta-vence'),
          label: 'Fecha de vencimiento',
          value: _vence.comoFechaLocal,
          onChanged: (v) => setState(() => _vence = DiaDeNegocio.deFechaLocal(v)),
        ),
        RisegTextField(
          key: const Key('cuenta-notas'),
          label: 'Observaciones',
          controller: _notas,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
          onChanged: (_) => setState(() {}),
        ),
      ]),
      if (_vence != cuenta.vence) _loQueCambia(),
      campoDelMotivo(
        '¿Por qué se corrige?',
        ayuda:
            'Úsalo si la fecha estaba mal. Si el cliente va a pagar después, anota una promesa. '
            'El importe se corrige en la emisión del documento.',
      ),
    ],
  );

  Widget _loQueCambia() {
    final faltan = cuenta.faltan;
    // EL MISMO «HOY» CON QUE EL SERVIDOR CONTÓ LOS DÍAS, y no otro reloj.
    final nuevo = faltan == null ? null : _vence.diasDesde(cuenta.vence) + faltan;
    final (titulo, efecto) = switch ((faltan, nuevo)) {
      (final int a, final int b) when a < 0 && b < 0 => (
        'Cambia desde cuándo está vencida',
        'pasa de ${-a} a ${_dias(-b)} de atraso',
      ),
      (final int a, int _) when a < 0 => (
        'Cambia desde cuándo está vencida',
        'deja de estar vencida',
      ),
      (int _, final int b) when b < 0 => (
        'Cambia desde cuándo está vencida',
        'queda vencida, con ${_dias(-b)} de atraso',
      ),
      _ => ('Cambia cuándo vence', null),
    };

    return RecuadroAzul(
      key: const Key('cuenta-lo-que-cambia'),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: AppTypography.heading3),
          Text.rich(
            TextSpan(
              style: AppTypography.body,
              children: [
                const TextSpan(text: 'Vence: '),
                TextSpan(
                  text: fechaDeNegocioCorta(cuenta.vence),
                  style: TextStyle(
                    color: context.colors.textMuted,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                const TextSpan(text: ' → '),
                TextSpan(text: fechaDeNegocioCorta(_vence), style: AppTypography.bodyStrong),
                if (efecto != null) TextSpan(text: ' · $efecto'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _dias(int n) => n == 1 ? '1 día' : '$n días';
}

// ===========================================================================
// Cancelar
// ===========================================================================

class _Cancelacion extends _Cuadro {
  const _Cancelacion(super.de);

  @override
  State<_Cuadro> createState() => _CancelacionState();
}

class _CancelacionState extends _EstadoDelCuadro {
  /// Nulo mientras no se elige: **no se supone**.
  bool? _vaOtra;

  @override
  String get queSePierde => 'la cancelación de la cuenta';

  @override
  bool get hayCambiosSinGuardar => super.hayCambiosSinGuardar || _vaOtra != null;

  @override
  Map<String, String> get loQueFalta => {
    if (_vaOtra == null)
      'otra':
          'Elige si vas a sacar ${cuenta.esFactura ? 'otra factura' : 'otro recibo'} o ya no '
          'se va a cobrar.',
    if (motivo.text.trim().isEmpty) 'motivo': 'Escribe por qué se cancela.',
  };

  @override
  String get hecho => _vaOtra!
      ? 'La cuenta se canceló. La agenda vuelve a proponer ese periodo.'
      : 'La cuenta se canceló.';

  @override
  Future<Result<CuentaPorCobrar>> acto() => widget.de.repositorio.cancelar(
    widget.de.empresaId,
    cuenta,
    vaOtraFactura: _vaOtra!,
    motivo: motivo.text.trim(),
  );

  @override
  Widget build(BuildContext context) => cuadro(
    titulo: 'Cancelar la cuenta por cobrar',
    boton: 'Cancelar la cuenta',
    salir: 'Volver',
    destruye: true,
    cuerpo: [
      CajaDeAviso(
        mensaje:
            'Dejas de cobrar ${importeEnPantalla(cuenta.saldoMenores, cuenta.moneda)}. '
            'No se puede deshacer.'
            '${cuenta.esFactura ? ' Seventra no cancela la factura ante el SAT: eso se hace donde la sacaste.' : ''}',
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RisegOpcion(
            key: const Key('cuenta-va-otra'),
            titulo:
                '${conMayuscula(laFactura)} se canceló y voy a sacar '
                '${cuenta.esFactura ? 'otra' : 'otro'}',
            subtitulo:
                'El periodo del ${periodoEnPantalla(cuenta.inicio, cuenta.fin)} queda libre y la '
                'agenda lo vuelve a proponer.',
            marcada: _vaOtra == true,
            alPulsar: () => setState(() => _vaOtra = true),
          ),
          RisegOpcion(
            key: const Key('cuenta-ya-no'),
            titulo: 'Ya no se va a cobrar',
            subtitulo: 'El periodo queda cerrado: la agenda no lo vuelve a proponer.',
            marcada: _vaOtra == false,
            alPulsar: () => setState(() => _vaOtra = false),
          ),
          if (faltas['otra'] case final f?)
            Text(f, style: AppTypography.caption.copyWith(color: context.colors.error)),
        ],
      ),
      campoDelMotivo(
        '¿Por qué se cancela?',
        ayuda:
            'Si ya tuviera un pago, primero habría que quitarlo: nunca se cancela un pago por su '
            'cuenta.',
      ),
    ],
  );
}

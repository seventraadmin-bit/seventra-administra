import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/branding/fondo_azul_seventra.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/rechazo_del_servidor.dart' show motivoMaximo;
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import 'piezas_de_documento.dart';

/// Sólo se cierra con sus botones: un clic afuera tiraría lo capturado.
Future<T?> mostrarCuadro<T>(BuildContext context, Widget cuadro) =>
    showDialog<T>(context: context, barrierDismissible: false, builder: (_) => cuadro);

String? textoONada(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

/// Lo común de los cuadros de un pago y de su complemento: guardar, el rechazo, el motivo y
/// salir sin guardar.
mixin CuadroQueGuarda<W extends StatefulWidget> on State<W>, DeclaraSuTrabajoSinGuardar<W> {
  bool guardando = false;
  bool conFaltas = false;
  String? rechazo;

  /// Lo capturado **ya quedó**. El cuadro sigue montado mientras se cierra, y quien lo abrió ya
  /// puede estar navegando: sin esto, el router preguntaría «¿Salir sin guardar?».
  bool yaQuedo = false;

  final _lugarDelMotivo = GlobalKey();
  bool _faltaElMotivo = false;

  /// Con qué empiezan las llaves de sus botones: `pago-guardar`.
  String get llave;

  bool get listo;

  Future<void> mandar();

  Future<void> guardar() async {
    setState(() {
      conFaltas = true;
      rechazo = null;
    });

    if (!listo) return _enseniarElMotivo();

    setState(() => guardando = true);
    await mandar();
  }

  /// El motivo va al final: en una ventana baja su aviso quedaba escondido y el botón parecía
  /// no hacer nada.
  void _enseniarElMotivo() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_lugarDelMotivo.currentContext case final c? when _faltaElMotivo) {
      risegLlevarLaVistaA(c, alineacion: 1);
    }
  });

  void seRechazo(Failure f) => setState(() {
    guardando = false;
    rechazo = MensajesHumanos.deMutacion(f);
  });

  void cerrarCon(Object resultado) {
    yaQuedo = true;
    Navigator.of(context).pop(resultado);
  }

  Future<void> _salir() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  Widget cuadro({
    required String titulo,
    required String? subtitulo,
    required String boton,
    required List<Widget> cuerpo,
    String salir = 'Cancelar',
    bool destruye = false,
    bool sePuede = true,
  }) => CuadroDeDocumento(
    titulo: titulo,
    subtitulo: subtitulo,
    aviso: rechazo,
    cuerpo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: cuerpo,
    ),
    botones: _botones(salir: salir, boton: boton, destruye: destruye, sePuede: sePuede),
  );

  /// El de los cuadros del dinero: a la izquierda, sobre el azul, **cómo va a quedar**.
  Widget cuadroDeDosLados({
    required List<Widget> alAzul,
    required String titulo,
    required String boton,
    required List<Widget> cuerpo,
    bool destruye = false,
    bool sePuede = true,
    double altoMinimo = 440,
  }) => CuadroDeDosLados(
    alAzul: alAzul,
    altoMinimo: altoMinimo,
    titulo: titulo,
    aviso: rechazo,
    cuerpo: cuerpo,
    botones: _botones(salir: 'Cancelar', boton: boton, destruye: destruye, sePuede: sePuede),
  );

  List<Widget> _botones({
    required String salir,
    required String boton,
    required bool destruye,
    required bool sePuede,
  }) => [
    RisegButton(
      label: salir,
      variant: RisegButtonVariant.ghost,
      onPressed: guardando ? null : _salir,
    ),
    RisegButton(
      key: Key('$llave-guardar'),
      label: boton,
      variant: destruye ? RisegButtonVariant.danger : RisegButtonVariant.primary,
      loading: guardando,
      onPressed: sePuede ? guardar : null,
    ),
  ];

  Widget campoDelMotivo(String etiqueta, TextEditingController motivo, {String? ayuda}) {
    _faltaElMotivo = conFaltas && motivo.text.trim().isEmpty;

    return KeyedSubtree(
      key: _lugarDelMotivo,
      child: RisegTextField(
        key: Key('$llave-motivo'),
        label: etiqueta,
        controller: motivo,
        errorText: _faltaElMotivo ? 'Escribe por qué.' : null,
        helperText: ayuda,
        inputFormatters: [LengthLimitingTextInputFormatter(motivoMaximo)],
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}

/// Un cuadro partido en dos: el lado azul y lo que se captura. En una ventana angosta, el azul
/// queda arriba.
class CuadroDeDosLados extends StatelessWidget {
  const CuadroDeDosLados({
    required this.alAzul,
    required this.titulo,
    required this.cuerpo,
    required this.botones,
    this.aviso,
    this.altoMinimo = 440,
    super.key,
  });

  final List<Widget> alAzul;
  final String titulo;
  final List<Widget> cuerpo;
  final List<Widget> botones;

  /// Lo que se rechazó, en rojo y junto a los botones.
  final String? aviso;

  /// El alto mínimo con el azul al lado: súbelo si el azul trae más que los campos.
  final double altoMinimo;

  static const _anchoDelAzul = 320.0;

  @override
  Widget build(BuildContext context) {
    final ventana = MediaQuery.sizeOf(context);
    final apilado = ventana.width < 800;
    final azul = FondoAzulSeventra(
      anchoDeLaPalomita: 300,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: alAzul,
          ),
        ),
      ),
    );
    final campos = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: cuerpo,
    );
    final pie = [
      if (aviso case final a?)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Text(
            a,
            key: const Key('documento-aviso'),
            style: AppTypography.caption.copyWith(color: context.colors.error),
          ),
        ),
      const SizedBox(height: AppSpacing.lg),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: botones,
      ),
    ];
    final encabezado = Text(titulo, style: AppTypography.heading2);

    return Dialog(
      backgroundColor: context.colors.surfaceSunken,
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 960,
          maxHeight: math.min(ventana.height, 860),
        ),
        child: apilado
            ? SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    azul,
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          encabezado,
                          const SizedBox(height: AppSpacing.md),
                          campos,
                          ...pie,
                        ],
                      ),
                    ),
                  ],
                ),
              )
            // EL ALTO LO PONEN LOS CAMPOS, y el azul lo llena: no es una fila porque medir
            // su alto de antemano no se puede con campos que se acomodan según el ancho.
            : Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: _anchoDelAzul,
                    child: azul,
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: altoMinimo),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        _anchoDelAzul + AppSpacing.xxl,
                        AppSpacing.xxl,
                        AppSpacing.xxl,
                        AppSpacing.xxl,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          encabezado,
                          const SizedBox(height: AppSpacing.md),
                          Flexible(child: SingleChildScrollView(child: campos)),
                          ...pie,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Un archivo que se guarda junto con lo demás, y que se puede quitar antes.
class ArchivoPorGuardar extends StatelessWidget {
  const ArchivoPorGuardar({
    required this.etiqueta,
    required this.boton,
    required this.llave,
    required this.llaveDeQuitar,
    required this.nombre,
    required this.alElegir,
    required this.alQuitar,
    super.key,
  });

  final String etiqueta;
  final String boton;
  final Key llave;
  final Key llaveDeQuitar;

  /// El elegido. Nulo si todavía no hay.
  final String? nombre;

  /// Nulos mientras se guarda.
  final VoidCallback? alElegir;
  final VoidCallback? alQuitar;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(etiqueta, style: AppTypography.label.copyWith(color: context.colors.textMuted)),
      const SizedBox(height: AppSpacing.xxs),
      if (nombre case final n?)
        Row(
          children: [
            Expanded(child: Text(n, overflow: TextOverflow.ellipsis)),
            TextButton(key: llaveDeQuitar, onPressed: alQuitar, child: const Text('Quitar')),
          ],
        )
      else
        RisegButton(
          key: llave,
          label: boton,
          icon: Icons.attach_file,
          variant: RisegButtonVariant.secondary,
          onPressed: alElegir,
        ),
    ],
  );
}

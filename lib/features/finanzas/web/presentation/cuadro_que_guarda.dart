import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    botones: [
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
    ],
  );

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

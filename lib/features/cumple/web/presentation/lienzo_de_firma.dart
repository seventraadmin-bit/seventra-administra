import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';

/// El tamaño de la imagen de una firma. Cabe holgada en los 300 KB que acepta el servidor.
const anchoDeFirma = 600;
const altoDeFirma = 200;

/// La tinta de las firmas: azul de pluma, como en la hoja de firmas aprobada.
const tintaDeFirma = Color(0xFF1D2A5A);

/// Lo que se dibujó en el lienzo. Los trazos se guardan **de 0 a 1**, así que el lienzo puede
/// cambiar de ancho sin deformar la firma.
class ControlDeLienzo extends ChangeNotifier {
  final List<List<Offset>> _trazos = [];

  List<List<Offset>> get trazos => List.unmodifiable(_trazos);

  /// Sin al menos un trazo con dos puntos no hay firma.
  bool get vacio => !_trazos.any((t) => t.length > 1);

  void empezar(Offset p) {
    _trazos.add([p]);
    notifyListeners();
  }

  void seguir(Offset p) {
    if (_trazos.isEmpty) return;
    _trazos.last.add(p);
    notifyListeners();
  }

  void limpiar() {
    _trazos.clear();
    notifyListeners();
  }

  /// Sólo para las pruebas: una firma hecha.
  void dibujarDePrueba() {
    _trazos
      ..clear()
      ..add([const Offset(0.1, 0.6), const Offset(0.3, 0.3), const Offset(0.5, 0.7), const Offset(0.8, 0.4)]);
    notifyListeners();
  }

  /// La firma en PNG, de [anchoDeFirma] × [altoDeFirma], fondo transparente.
  Future<Uint8List> aPng() => _pintarPng((canvas, tam) => _PintorDeTrazos.pintar(canvas, tam, _trazos));
}

/// «Escribir»: el nombre en letra de pluma, en PNG.
Future<Uint8List> firmaEscritaPng(String nombre) => _pintarPng((canvas, tam) {
  final texto = TextPainter(
    text: TextSpan(text: nombre.trim(), style: estiloDeFirmaEscrita(44)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: tam.width - 40);
  texto.paint(canvas, Offset((tam.width - texto.width) / 2, (tam.height - texto.height) / 2));
});

/// La letra de la firma escrita: cursiva y con la tinta de pluma.
TextStyle estiloDeFirmaEscrita(double tamano) => TextStyle(
  fontSize: tamano,
  fontStyle: FontStyle.italic,
  fontWeight: FontWeight.w500,
  color: tintaDeFirma,
  fontFamily: 'Segoe Script',
  fontFamilyFallback: const ['Brush Script MT', 'cursive'],
);

/// «Subir imagen»: cualquier PNG o JPG, a PNG y a lo mucho de [anchoDeFirma] de ancho.
Future<Uint8List?> imagenDeFirmaAPng(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final cuadro = await codec.getNextFrame();
    var imagen = cuadro.image;
    if (imagen.width > anchoDeFirma) {
      final alto = (imagen.height * anchoDeFirma / imagen.width).round();
      final otro = await ui.instantiateImageCodec(bytes, targetWidth: anchoDeFirma, targetHeight: alto);
      imagen = (await otro.getNextFrame()).image;
    }
    final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
    return datos?.buffer.asUint8List();
  } on Object {
    return null;
  }
}

Future<Uint8List> _pintarPng(void Function(Canvas canvas, Size tam) pintar) async {
  final grabadora = ui.PictureRecorder();
  const tam = Size(anchoDeFirma * 1.0, altoDeFirma * 1.0);
  final canvas = Canvas(grabadora, Offset.zero & tam);
  pintar(canvas, tam);
  final imagen = await grabadora.endRecording().toImage(anchoDeFirma, altoDeFirma);
  final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
  return datos!.buffer.asUint8List();
}

/// El lienzo donde se dibuja la firma con el dedo o el ratón.
class LienzoDeFirma extends StatelessWidget {
  const LienzoDeFirma({required this.control, super.key});

  final ControlDeLienzo control;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final ancho = limites.maxWidth.isFinite ? limites.maxWidth : anchoDeFirma.toDouble();
      final tam = Size(ancho, ancho * altoDeFirma / anchoDeFirma);
      Offset normal(Offset p) => Offset((p.dx / tam.width).clamp(0, 1), (p.dy / tam.height).clamp(0, 1));
      return GestureDetector(
        key: const Key('firma-lienzo'),
        onPanStart: (d) => control.empezar(normal(d.localPosition)),
        onPanUpdate: (d) => control.seguir(normal(d.localPosition)),
        child: Container(
          width: tam.width,
          height: tam.height,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: AppRadius.mdRadius,
            border: Border.all(color: const Color(0xFFB8C2D3), width: 2),
          ),
          child: ListenableBuilder(
            listenable: control,
            builder: (_, _) => Stack(
              children: [
                if (control.vacio)
                  Center(
                    child: Text(
                      'Firma aquí con el ratón o con el dedo',
                      style: AppTypography.body.copyWith(color: const Color(0xFF9AA5B8)),
                    ),
                  ),
                Positioned.fill(child: CustomPaint(painter: _PintorDeTrazos(control.trazos))),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _PintorDeTrazos extends CustomPainter {
  _PintorDeTrazos(this.trazos);

  final List<List<Offset>> trazos;

  static void pintar(Canvas canvas, Size tam, List<List<Offset>> trazos) {
    final pluma = Paint()
      ..color = tintaDeFirma
      ..strokeWidth = (tam.width / anchoDeFirma) * 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final t in trazos) {
      if (t.length < 2) continue;
      final camino = Path()..moveTo(t.first.dx * tam.width, t.first.dy * tam.height);
      for (final p in t.skip(1)) {
        camino.lineTo(p.dx * tam.width, p.dy * tam.height);
      }
      canvas.drawPath(camino, pluma);
    }
  }

  @override
  void paint(Canvas canvas, Size size) => pintar(canvas, size, trazos);

  @override
  bool shouldRepaint(_PintorDeTrazos antes) => true;
}

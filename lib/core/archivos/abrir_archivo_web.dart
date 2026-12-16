import 'dart:async';
import 'dart:js_interop';

import 'abrir_archivo.dart';

/// La contraparte está en `abrir_archivo_io.dart`.
void abrirEnElNavegador(ArchivoParaAbrir archivo) {
  final direccion = _crearDireccion(
    _Blob([archivo.bytes.toJS].toJS, _Opciones(type: archivo.tipo)),
  );

  // CON LAS VENTANAS BLOQUEADAS `open` contesta nulo: entonces se descarga.
  if (!archivo.seVeEnPestana || _abrir(direccion, '_blank') == null) {
    _crearElemento('a')
      ..href = direccion
      ..download = archivo.nombre
      ..click();
  }

  // La pestaña lee la dirección después de abrirse: soltarla ya la dejaría en blanco.
  Timer(const Duration(minutes: 1), () => _soltarDireccion(direccion));
}

@JS('URL.createObjectURL')
external String _crearDireccion(JSObject contenido);

@JS('URL.revokeObjectURL')
external void _soltarDireccion(String direccion);

@JS('window.open')
external JSObject? _abrir(String direccion, String donde);

@JS('document.createElement')
external _Enlace _crearElemento(String etiqueta);

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSUint8Array> partes, _Opciones opciones);
}

extension type _Opciones._(JSObject _) implements JSObject {
  external factory _Opciones({String type});
}

extension type _Enlace._(JSObject _) implements JSObject {
  external set href(String valor);
  external set download(String valor);
  external void click();
}

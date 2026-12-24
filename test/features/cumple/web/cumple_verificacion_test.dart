import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/features/cumple/web/modelos/documentos.dart';

/// CU-5 · La verificación con la fuente oficial, como la manda el servidor.
void main() {
  test('«en_revision» es «Pendiente de revisión»', () {
    expect(EstadoDeDocumento.deCodigo('en_revision'), EstadoDeDocumento.enRevision);
    expect(EstadoDeDocumento.enRevision.nombre, 'Pendiente de revisión');
  });

  test('un archivo trae su verificación y se dice en palabras', () {
    final a = ArchivoDeParte.deJson({
      'supplierFileId': 'f1',
      'fileName': 'recibos.zip',
      'verdict': 'aceptado',
      'verification': {'status': 'verificado', 'method': 'sat_cfdi', 'name': 'Nómina', 'result': 'Vigente'},
    });
    expect(a.verificacion!.enPalabras, 'Verificado con el SAT');

    final p = ArchivoParaElCliente.deJson({
      'supplierFileId': 'f2',
      'fileName': 'opinion.pdf',
      'pieceName': 'Opinión',
      'verification': {'status': 'pendiente', 'method': 'qr'},
    });
    expect(p.verificacion!.enPalabras, 'Pendiente de revisión');

    final r = ArchivoDelDocumento.deJson({
      'supplierFileId': 'f3',
      'fileName': 'repse.pdf',
      'verification': {'status': 'rechazado', 'method': 'repse'},
    });
    expect(r.verificacion!.rechazado, isTrue);
    expect(ArchivoDeParte.deJson({'supplierFileId': 'f4'}).verificacion, isNull);
  });

  test('un pago del banco dice con qué se amarró (0115, sin CEP)', () {
    Verificacion pago(String? resultado, String? quien) => Verificacion.deJson({
          'status': 'verificado',
          'method': 'cep',
          'result': resultado,
          'checkedBy': quien,
        })!;
    expect(pago('Misma línea de captura que Formato de pago SIPARE', 'cumple').enPalabras,
        'Verificado con la línea de captura');
    expect(pago('Cuadra con los 12 recibos del mes', 'cumple').enPalabras, 'Verificado con los recibos de nómina');
    expect(pago('Válido', 'seventra').enPalabras, 'Verificado por SEVENTRA');
    expect(
      const PasoDelDocumento(evento: 'verificacion_rechazada', quien: 'cumple', detalles: {'motivo': 'pago_no_corresponde'})
          .enPalabras,
      'El comprobante trae otra línea de captura: es de otro pago',
    );
    expect(
      const PasoDelDocumento(evento: 'verificado', quien: 'cumple', detalles: {'fuente': 'la línea de captura'}).enPalabras,
      'Se verificó con la línea de captura del formato',
    );
  });

  test('el historial dice quién verificó', () {
    expect(
      const PasoDelDocumento(evento: 'verificado', quien: 'cumple', detalles: {'fuente': 'SAT'}).enPalabras,
      'Se verificó con el SAT',
    );
    expect(
      const PasoDelDocumento(evento: 'verificacion_rechazada', quien: 'seventra', detalles: {'nota': 'Opinión negativa'})
          .enPalabras,
      'La fuente oficial dice que no vale: Opinión negativa',
    );
  });
}

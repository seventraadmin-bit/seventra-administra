// Los complementos de ejemplo, con la forma exacta de `billing/complements`.
import 'package:http/http.dart' as http;

import '../../comercial/web/cobro_de_prueba.dart';
import 'pagos_de_prueba.dart';

const uuidDePrueba = '7C1D4E20-58AB-4F0E-9B6A-2D93E17A0C55';

Map<String, dynamic> pendienteEnJson({int sobra = 0}) => {
  'paymentId': 'p14',
  'version': 3,
  'code': 'PAG-000014',
  'clientId': 'c1',
  'clientName': 'Residencial Los Encinos',
  'receivedOn': '2026-12-10',
  'form': 'transferencia',
  'currency': 'MXN',
  'amountMinor': 6000000,
  'folios': ['A-1042', 'A-1055', 'A-1061'],
  'unappliedMinor': sobra,
};

Map<String, dynamic> complementoEnJson({
  String id = 'k1',
  String nombre = 'CP-231',
  Map<String, dynamic>? cancelacion,
  Map<String, dynamic>? loSustituye,
}) => {
  'id': id,
  'version': 2,
  'state': cancelacion == null ? 'registrado' : 'cancelado',
  'name': nombre,
  'uuid': uuidDePrueba,
  'series': 'CP',
  'folio': nombre.split('-').last,
  'stampedOn': '2026-12-11',
  'amountMinor': 6000000,
  'currency': 'MXN',
  'notes': null,
  'paymentId': 'p14',
  'paymentCode': 'PAG-000014',
  'receivedOn': '2026-12-10',
  'form': 'transferencia',
  'clientId': 'c1',
  'clientName': 'Residencial Los Encinos',
  'cancellation': cancelacion,
  'replacedBy': loSustituye,
  'needsNew': cancelacion != null && loSustituye == null,
};

const complementoCancelado = {
  'cancelledAt': '2026-12-14T18:00:00Z',
  'cancelledBy': 'Lucía Ramos',
  'reason': 'Forma de pago equivocada',
};

Map<String, dynamic> archivoEnJson({
  required String id,
  String clase = 'xml',
  bool vigente = true,
}) => {
  'id': id,
  'category': clase,
  'isCurrent': vigente,
  'fileName': '$id.$clase',
  'contentType': clase == 'pdf' ? 'application/pdf' : 'application/xml',
  'sizeBytes': 12000,
  'linkedBy': 'Lucía Ramos',
  'linkedAt': '2026-12-11T18:00:00Z',
};

Map<String, dynamic> detalleDeComplementoEnJson({
  Map<String, dynamic>? complemento,
  List<Map<String, dynamic>> archivos = const [],
}) => {
  'complement': complemento ?? complementoEnJson(),
  'invoices': [
    {
      'receivableId': 'x1',
      'folio': 'A-1042',
      'services': ['Acceso principal'],
      'amountMinor': 3393000,
    },
    {
      'receivableId': 'x5',
      'folio': 'A-1055',
      'services': ['Estacionamiento'],
      'amountMinor': 2607000,
    },
  ],
  'files': archivos,
};

Map<String, dynamic> xmlEnJson({int importe = 6000000, List<String> avisos = const []}) => {
  'uuid': uuidDePrueba,
  'series': 'CP',
  'folio': '231',
  'stampedOn': '2026-12-11',
  'amountMinor': importe,
  'currency': 'MXN',
  'warnings': avisos,
};

/// Contesta los complementos. Cada prueba cambia sólo lo suyo antes de caer aquí.
http.Response respuestaDeComplementos(http.Request p, {Map<String, dynamic>? detalle}) {
  final ruta = p.url.path;

  if (!ruta.contains('/complements')) return respuestaDePagos(p);
  if (ruta.endsWith('/content')) {
    return http.Response.bytes([1, 2], 200, headers: {'content-type': 'application/xml'});
  }
  if (ruta.endsWith('/history')) {
    return enJson([
      {
        'occurredAt': '2026-12-11T16:42:00Z',
        'by': 'Lucía Ramos',
        'title': 'Se registró',
        'detail': r'$60,000.00, timbrado el 11/dic/2026',
      },
    ]);
  }
  if (ruta.endsWith('/summary')) return enJson({'pending': 3});
  if (ruta.endsWith('/pending')) {
    return enJson({
      'items': [pendienteEnJson()],
      'nextCursor': null,
    });
  }
  if (ruta.endsWith('/read-xml')) return enJson(xmlEnJson());
  if (p.method == 'GET' && ruta.endsWith('/complements')) {
    return enJson({
      'items': p.url.queryParameters['state'] == 'cancelados'
          ? [
              complementoEnJson(
                id: 'k3',
                nombre: 'CP-226',
                cancelacion: complementoCancelado,
                loSustituye: {'id': 'k1', 'name': 'CP-231'},
              ),
              complementoEnJson(
                id: 'k4',
                nombre: 'CP-220',
                cancelacion: complementoCancelado,
              ),
            ]
          : [complementoEnJson()],
      'nextCursor': null,
    });
  }

  // Uno, y lo que contesta cada acto: el complemento completo.
  return enJson(detalle ?? detalleDeComplementoEnJson());
}

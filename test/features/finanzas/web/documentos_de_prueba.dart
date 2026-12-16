// Los documentos de ejemplo de la agenda, con la forma exacta de `billing/documents`.
import 'package:http/http.dart' as http;

import '../../comercial/web/cobro_de_prueba.dart';

Map<String, dynamic> servicioEnJson({
  String id = 's1',
  String nombre = 'Acceso principal',
  String desde = '2027-01-01',
  String hasta = '2027-01-31',
  int dias = 30,
}) => {'serviceId': id, 'name': nombre, 'startsOn': desde, 'endsOn': hasta, 'days': dias};

Map<String, dynamic> renglonEnJson({
  String id = 'd1',
  String folio = 'DOC-000001',
  String estado = 'pendiente',
  String documento = 'cfdi',
  String cliente = 'Plaza Ejemplo',
  List<Map<String, dynamic>>? servicios,
  String emite = '2027-01-29',
  int? faltan = 3,
  int? total = 3480000,
}) => {
  'id': id,
  'code': folio,
  'status': estado,
  'documentType': documento,
  'clientName': cliente,
  'services': servicios ?? [servicioEnJson()],
  'periodStartsOn': '2027-01-01',
  'periodEndsOn': '2027-01-31',
  'issueOn': emite,
  'daysToIssue': faltan,
  'totalMinor': total,
  'currency': 'MXN',
  'receivableCancelled': false,
};

Map<String, dynamic> resumenEnJson({int porCrear = 0, int atrasados = 1}) => {
  'pending': 3,
  'issuedToday': 1,
  'overdue': atrasados,
  'expectedTotalMinor': 9280000,
  'withoutTotal': 0,
  'toCreate': porCrear,
  'pendingAnyMonth': 5,
};

Map<String, dynamic> cuentaEnJson({
  int lineas = 3000000,
  int faltas = 0,
  int ajuste = 0,
  int? total,
}) {
  final subtotal = lineas - faltas + ajuste;
  final iva = (subtotal * 16 / 100).round();

  return {
    'linesMinor': lineas,
    'absencesMinor': faltas,
    'adjustmentMinor': ajuste,
    'subtotalMinor': subtotal,
    'taxMinor': iva,
    'totalMinor': total ?? subtotal + iva,
    'currency': 'MXN',
  };
}

Map<String, dynamic> faltaEnJson() => {
  'id': 'f1',
  'lineName': 'Guardia A',
  'absentOn': '2027-01-12',
  'people': 1,
  'missedMinutes': 180,
  'toleranceMinutes': 15,
  'chargedMinutes': 165,
  'ruleKind': 'proporcional_por_hora',
  'pricingMode': 'por_persona',
  'priceMinor': 1500000,
  'headcount': 2,
  'currency': 'MXN',
  'discountMinor': 5729,
  'notes': 'Avisó por teléfono',
};

Map<String, dynamic> _fecha(
  int lugar,
  String etiqueta,
  String? fecha, {
  String? calculada,
  String? aviso,
}) => {
  'position': lugar,
  'label': etiqueta,
  'date': fecha,
  'calculatedOn': calculada ?? fecha,
  'changed': calculada != null,
  'changedReason': calculada == null ? null : 'Lo pidió el cliente',
  'changedWith': null,
  'notice': aviso,
};

Map<String, dynamic> documentoEnJson({Map<String, Object?> cambios = const {}}) => {
  'id': 'd1',
  'code': 'DOC-000001',
  'status': 'pendiente',
  'statusReason': null,
  'version': 4,
  'outdated': false,
  'documentType': 'cfdi',
  'paymentMethod': 'ppd',
  'clientId': 'c1',
  'clientName': 'Plaza Ejemplo',
  'fiscalEntity': {'id': 'r1', 'name': 'Empresa de ejemplo', 'archived': false},
  'clientPortal': null,
  'portalsDiffer': false,
  'bankAccount': {
    'id': 'b1',
    'alias': 'Operativa',
    'bank': 'BBVA',
    'lastFour': '1234',
    'currency': 'MXN',
    'status': 'activa',
  },
  'periodStartsOn': '2027-01-01',
  'periodEndsOn': '2027-01-31',
  'services': [servicioEnJson()],
  'dates': [
    _fecha(1, 'Se emite', '2027-01-29', calculada: '2027-01-31'),
    _fecha(2, 'Se entrega en el portal', '2027-02-01', aviso: 'Festivo · Constitución'),
    _fecha(3, 'Se espera el pago', '2027-03-01'),
  ],
  'lines': [
    {
      'serviceId': 's1',
      'lineId': 'l1',
      'name': 'Guardia A',
      'kind': 'personal',
      'headcount': 2,
      'pricingMode': 'por_persona',
      'priceMinor': 1500000,
      'currency': 'MXN',
      'taxTreatment': 'mas_iva',
      'startsOn': '2027-01-01',
      'endsOn': '2027-01-31',
      'days': 30,
      'subtotalMinor': 3000000,
    },
  ],
  'absences': [faltaEnJson()],
  'adjustmentReason': null,
  'totals': cuentaEnJson(faltas: 5729),
  'emails': ['pagos@ejemplo.mx'],
  'invoice': {
    'cfdiUse': {'code': 'G03', 'name': 'Gastos en general'},
    'taxId': 'EEJ010101AB1',
    'fiscalRegime': {'code': '601', 'name': 'General de Ley Personas Morales'},
    'postalCode': '50000',
  },
  'daysReleased': false,
  ...cambios,
};

const folioFiscalDePrueba = '3F2B8C10-7A41-4D52-9E08-1C6A5B7D9E23';

/// El documento de [documentoEnJson] ya emitido, por lo mismo que se esperaba.
Map<String, Object?> yaEmitido({
  String estado = 'emitido',
  int importe = 3473354,
  bool cancelada = false,
}) => {
  'status': estado,
  'issue': {
    'folio': 'A-1042',
    'uuid': folioFiscalDePrueba,
    'issuedOn': '2026-12-10',
    'amountMinor': importe,
    'notes': null,
  },
  'sent': estado == 'enviado'
      ? {
          'sentOn': '2026-12-11',
          'notes': null,
          'emails': ['pagos@ejemplo.mx'],
        }
      : null,
  'receivable': {
    'id': 'x1',
    'cancelled': cancelada,
    'currency': 'MXN',
    'originalMinor': importe,
    'balanceMinor': importe,
    'dueOn': '2027-01-15',
  },
};

Map<String, dynamic> archivoEnJson({
  String id = 'a1',
  String clase = 'pdf',
  String nombre = 'A-1042.pdf',
  String tipo = 'application/pdf',
  bool vigente = true,
}) => {
  'id': id,
  'category': clase,
  'isCurrent': vigente,
  'replacesId': null,
  'fileName': nombre,
  'contentType': tipo,
  'sizeBytes': 186000,
  'linkedBy': 'Lucía Ramos',
  'linkedAt': '2026-12-10T16:42:00Z',
};

Map<String, dynamic> facturaLeidaEnJson({List<String> avisos = const []}) => {
  'folio': 'A-1042',
  'uuid': folioFiscalDePrueba,
  'issuedOn': '2026-12-10',
  'amountMinor': 3473354,
  'currency': 'MXN',
  'warnings': avisos,
};

Map<String, dynamic> porCrearEnJson({
  String cliente = 'Plaza Ejemplo',
  List<Map<String, dynamic>>? servicios,
}) => {
  'clientName': cliente,
  'services': servicios ?? [servicioEnJson()],
  'periodStartsOn': '2027-01-01',
  'periodEndsOn': '2027-01-31',
  'issueOn': '2027-01-29',
  'documentType': 'cfdi',
  'totals': cuentaEnJson(),
};

Map<String, dynamic> preparacionEnJson() => {
  'documents': [
    porCrearEnJson(),
    porCrearEnJson(
      cliente: 'Torre Norte',
      servicios: [
        servicioEnJson(id: 's2', nombre: 'Caseta', desde: '2027-01-17', dias: 14),
      ],
    ),
  ],
  'leftOut': [
    {
      'serviceId': 's9',
      'serviceName': 'Patio',
      'clientId': 'c2',
      'clientName': 'Torre Norte',
      'reason': 'sin_cobro',
    },
  ],
  'alreadyPrepared': 1,
};

List<Map<String, dynamic>> paraElegirEnJson() => [
  for (final (i, nombre) in ['Acceso principal', 'Estacionamiento', 'Azotea'].indexed)
    {
      'serviceId': 's${i + 1}',
      'name': nombre,
      'blocked': i == 2 ? 'Ya tiene un documento en esos días: DOC-000007.' : null,
      'documentType': 'cfdi',
      'paymentMethod': 'ppd',
      'fiscalEntity': {'id': 'r1', 'name': 'Empresa de ejemplo', 'archived': false},
      'bankAccount': null,
      'totals': cuentaEnJson(),
    },
];

Map<String, dynamic> clienteEnJson(String id, String nombre) => {
  'id': id,
  'code': 'CLI-00000${id.substring(1)}',
  'commercialName': nombre,
  'status': 'active',
  'startedOn': '2026-01-01',
  'notes': null,
  'createdAt': '2026-01-01T00:00:00Z',
  'updatedAt': '2026-01-01T00:00:00Z',
  'location': null,
  'activeServices': 1,
  'suspendedServices': 0,
  'assignedStaff': null,
  'logoFileId': null,
};

/// Contesta toda la agenda. Cada prueba cambia sólo lo suyo antes de caer aquí.
http.Response respuestaDeAgenda(
  http.Request p, {
  int porCrear = 0,
  Map<String, dynamic>? documento,
}) {
  final ruta = p.url.path;
  final d = documento ?? documentoEnJson();

  if (ruta.endsWith('/history')) {
    return enJson([
      {
        'occurredAt': '2026-12-10T16:42:00Z',
        'by': 'Lucía Ramos',
        'title': 'Se registró la emisión',
        'detail': r'A-1042 por $34,733.54',
      },
    ]);
  }
  if (ruta.endsWith('/read-xml')) return enJson(facturaLeidaEnJson());
  if (ruta.endsWith('/files')) {
    return enJson([
      archivoEnJson(),
      archivoEnJson(id: 'a0', nombre: 'mal.pdf', vigente: false),
    ], p.method == 'POST' ? 201 : 200);
  }
  if (ruta.endsWith('/content') || ruta.endsWith('/receipt')) {
    return http.Response.bytes([37, 80, 68, 70], 200);
  }
  if (ruta.endsWith('/clients')) {
    return enJson({
      'items': [clienteEnJson('c1', 'Plaza Ejemplo'), clienteEnJson('c2', 'Torre Norte')],
      'nextCursor': null,
    });
  }
  if (ruta.endsWith('/summary')) return enJson(resumenEnJson(porCrear: porCrear));
  if (ruta.endsWith('/manual/services')) return enJson(paraElegirEnJson());
  if (ruta.endsWith('/manual/preview')) return enJson([porCrearEnJson()]);
  if (ruta.endsWith('/manual')) return enJson([renglonEnJson()], 201);
  if (ruta.endsWith('/recalculate/preview')) {
    return enJson({
      'before': d,
      'after': {...d, 'totals': cuentaEnJson(lineas: 3200000, faltas: 5729)},
    });
  }
  if (ruta.endsWith('/absences/preview')) return enJson(faltaEnJson());
  if (ruta.endsWith('/dates/preview')) {
    return enJson([
      {
        'position': 3,
        'label': 'Se espera el pago',
        'current': '2027-03-01',
        'suggested': '2027-03-05',
      },
    ]);
  }
  if (ruta.endsWith('/documents/preview') || ruta.endsWith('/documents/prepare')) {
    return enJson(preparacionEnJson());
  }
  if (ruta.endsWith('/billing/documents')) {
    return enJson({
      'items': [
        renglonEnJson(faltan: -2, emite: '2027-01-10'),
        renglonEnJson(
          id: 'd2',
          folio: 'DOC-000002',
          documento: 'recibo_de_pago',
          cliente: 'Torre Norte',
          estado: 'en_preparacion',
          faltan: 0,
          total: 928000,
          servicios: [
            servicioEnJson(id: 's2', nombre: 'Caseta', desde: '2027-01-17', dias: 14),
          ],
        ),
        renglonEnJson(id: 'd3', folio: 'DOC-000003', estado: 'no_requerido', faltan: null),
      ],
      'nextCursor': null,
    });
  }

  // Lo demás es un documento: verlo, o un acto, que contesta cómo quedó.
  return enJson(d);
}

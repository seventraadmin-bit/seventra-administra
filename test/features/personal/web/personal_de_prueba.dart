// Personal 6 — los datos de ejemplo, con la forma exacta de las rutas del motor.
import 'package:http/http.dart' as http;

import '../../comercial/web/cobro_de_prueba.dart';

const carlosId = '0193f0a0-0000-7000-8000-00000000c017';
const carlosPersona = '0193f0a0-0000-7000-8000-00000000p017';
const jorgeId = '0193f0a0-0000-7000-8000-00000000c029';
const jorgePersona = '0193f0a0-0000-7000-8000-00000000p029';

Map<String, dynamic> empleadoEnJson({
  String id = carlosId,
  int numero = 17,
  String persona = carlosPersona,
  String nombre = 'Carlos Fernando Ríos Lugo',
  bool activo = true,
  String? servicio = 'Plaza Norte',
  String? sucursal,
  String? turno = '12 × 12 nocturno',
  String? plantilla = 'operativa',
  String ingreso = '2024-05-02',
  String? baja,
}) => {
  'id': id,
  'employeeNumber': numero,
  'personId': persona,
  'fullName': nombre,
  'isActive': activo,
  'currentPeriodStartedOn': activo ? ingreso : null,
  'lastPeriodEndedOn': baja,
  'positionId': 'pos-guardia',
  'positionName': 'Guardia',
  'positionKind': 'operativo',
  'branchId': sucursal == null ? null : 'suc-1',
  'branchName': sucursal,
  'photoFileId': null,
  'serviceId': servicio == null ? null : 'srv-plaza',
  'serviceName': servicio,
  'serviceMunicipality': servicio == null ? null : 'Monterrey',
  'serviceState': servicio == null ? null : 'N.L.',
  'shiftModalityId': turno == null ? null : 'turno-12',
  'shiftModalityName': turno,
  'staffing': activo ? plantilla : null,
  'isAssigned': activo && (servicio != null || sucursal != null),
};

final jorgeEnJson = empleadoEnJson(
  id: jorgeId,
  numero: 29,
  persona: jorgePersona,
  nombre: 'Jorge Alberto Fuentes Garza',
  activo: false,
  servicio: null,
  turno: null,
  baja: '2026-12-09',
);

Map<String, dynamic> resumenEnJson() => {
  'today': '2026-12-17',
  'active': 48,
  'assigned': 45,
  'unassigned': 3,
  'operational': {'active': 41, 'assigned': 38, 'places': 9},
  'administrative': {'active': 7, 'assigned': 7, 'places': 2},
  'unknownStaffing': 0,
  'hiresThisMonth': 2,
  'recentHires': [
    {'employeeId': 'e39', 'employeeNumber': 39, 'fullName': 'Héctor Navarro Peña', 'on': '2026-12-02'},
    {'employeeId': 'e41', 'employeeNumber': 41, 'fullName': 'Sofía Benítez Lara', 'on': '2026-12-02'},
  ],
  'terminationsThisMonth': 4,
};

Map<String, dynamic> personaEnJson() => {
  'person': {
    'id': carlosPersona,
    'fullName': 'Carlos Fernando Ríos Lugo',
    'sex': 'masculino',
    'birthDate': '1994-09-14',
    'maritalStatus': 'casado',
    'nationality': 'mexicana',
    'curp': 'RILC940914HNLSGR08',
    'rfc': 'RILC940914QK3',
    'nss': '43139455127',
    'phone': '8123456789',
    'email': 'carlos.rios@ejemplo.mx',
    'possibleDuplicates': null,
    'emergencyContactName': 'Martha Lugo',
    'emergencyContactPhone': '8198765432',
    'emergencyContactRelation': 'madre',
  },
  'address': {
    'id': 'dom-1',
    'street': 'Av. Fidel Velázquez',
    'exteriorNumber': '2140',
    'interiorNumber': '5',
    'neighborhood': 'Mitras Norte',
    'municipality': 'Monterrey',
    'city': null,
    'state': 'Nuevo León',
    'postalCode': '64320',
    'country': 'MX',
    'landmarks': null,
  },
  'employeeId': carlosId,
  'employeeNumber': 17,
  'isActive': true,
  'currentPeriod': null,
  'currentAssignment': {
    'id': 'asg-1',
    'positionId': 'pos-guardia',
    'positionKind': 'operativo',
    'branchId': null,
    'startedOn': '2024-05-02',
    'endedOn': null,
    'endReason': null,
    'isOpen': true,
    'employmentPeriodId': 'per-1',
    'status': 'effective',
  },
  'tenure': null,
};

Map<String, dynamic> periodoEnJson({
  String id = 'per-1',
  String inicio = '2024-05-02',
  String? fin,
  int dias = 960,
  String? motivo,
  bool avisa = false,
  String? servicio = 'Plaza Norte',
  String? notas,
}) => {
  'periodId': id,
  'startedOn': inicio,
  'endedOn': fin,
  'daysWorked': dias,
  'reasonCode': motivo?.toLowerCase(),
  'reasonName': motivo,
  'generatesRehireWarning': avisa,
  'notes': notas,
  'positionName': 'Guardia',
  'serviceName': servicio,
  'branchName': null,
  'shiftModalityName': '12 × 12 nocturno',
};

Map<String, dynamic> bajaEnJson({
  required String id,
  required String nombre,
  required int numero,
  required String inicio,
  required String fin,
  required int dias,
  required String motivo,
  bool avisa = false,
  String servicio = 'Plaza Norte',
}) => {
  'periodId': 'p-$id',
  'employeeId': id,
  'employeeNumber': numero,
  'fullName': nombre,
  'photoFileId': null,
  'startedOn': inicio,
  'endedOn': fin,
  'daysWorked': dias,
  'reasonCode': motivo.toLowerCase(),
  'reasonName': motivo,
  'generatesRehireWarning': avisa,
  'notes': null,
  'positionId': 'pos-guardia',
  'positionName': 'Guardia',
  'serviceId': 'srv-${servicio.hashCode}',
  'serviceName': servicio,
  'branchId': null,
  'branchName': null,
  'shiftModalityId': null,
  'shiftModalityName': null,
  'isEarly': dias < 30,
};

Map<String, dynamic> informeEnJson() => {
  'from': '2026-10-01',
  'to': '2026-12-17',
  'count': 3,
  'headcountAtStart': 47,
  'headcountAtEnd': 49,
  'rotationPercent': 6.38,
  'averageStayDays': 253.33,
  'earlyCount': 1,
  'byMonth': [
    {'year': 2026, 'month': 10, 'count': 0},
    {'year': 2026, 'month': 11, 'count': 1},
    {'year': 2026, 'month': 12, 'count': 2},
  ],
  'byReason': [
    {'code': 'abandono', 'name': 'Abandono de servicio', 'count': 2},
    {'code': 'renuncia', 'name': 'Renuncia', 'count': 1},
  ],
  'byStay': [
    {'code': 'menos_de_30_dias', 'minDays': 0, 'maxDays': 30, 'count': 1},
    {'code': '1_a_3_meses', 'minDays': 30, 'maxDays': 90, 'count': 1},
    {'code': '3_a_6_meses', 'minDays': 90, 'maxDays': 180, 'count': 0},
    {'code': '6_a_12_meses', 'minDays': 180, 'maxDays': 365, 'count': 0},
    {'code': 'mas_de_1_ano', 'minDays': 365, 'maxDays': null, 'count': 1},
  ],
  'topServices': <Object>[],
  'items': [
    bajaEnJson(
      id: jorgeId,
      nombre: 'Jorge Alberto Fuentes Garza',
      numero: 29,
      inicio: '2026-11-03',
      fin: '2026-12-09',
      dias: 37,
      motivo: 'Abandono de servicio',
      avisa: true,
      servicio: 'Residencial Los Encinos',
    ),
    bajaEnJson(
      id: 'e44',
      nombre: 'Iván Torres Medina',
      numero: 44,
      inicio: '2026-11-20',
      fin: '2026-12-02',
      dias: 13,
      motivo: 'Abandono de servicio',
      avisa: true,
    ),
    bajaEnJson(
      id: 'e12',
      nombre: 'Patricia Garza Rendón',
      numero: 12,
      inicio: '2023-02-09',
      fin: '2026-11-01',
      dias: 1362,
      motivo: 'Renuncia',
      servicio: 'Hospital San Rafael',
    ),
  ],
  'itemsTruncated': false,
};

/// Contesta todo lo de Personal. Lo que no reconoce, 404.
http.Response respuestaDePersonal(http.Request p) {
  final ruta = p.url.path;

  if (ruta.endsWith('/personnel/overview')) return enJson(resumenEnJson());
  if (ruta.endsWith('/personnel/terminations')) return enJson(informeEnJson());
  if (ruta.endsWith('/employees')) {
    return enJson({
      'items': [
        empleadoEnJson(),
        empleadoEnJson(
          id: 'e31',
          numero: 31,
          persona: 'p31',
          nombre: 'Eduardo Morales Treviño',
          servicio: null,
          turno: null,
          plantilla: 'operativa',
          ingreso: '2025-10-01',
        ),
        empleadoEnJson(
          id: 'e21',
          numero: 21,
          persona: 'p21',
          nombre: 'Laura Patricia Gómez Salas',
          servicio: null,
          sucursal: 'Matriz',
          turno: null,
          plantilla: 'administrativa',
          ingreso: '2024-07-15',
        ),
      ],
      'nextCursor': null,
    });
  }
  if (ruta.endsWith('/positions')) {
    return enJson([
      {'id': 'pos-guardia', 'name': 'Guardia'},
      {'id': 'pos-super', 'name': 'Supervisora'},
    ]);
  }
  if (ruta.endsWith('/shift-modalities')) {
    return enJson([
      {'id': 'turno-12', 'name': '12 × 12 nocturno'},
    ]);
  }
  if (ruta.endsWith('/employees/$carlosId')) return enJson(empleadoEnJson());
  if (ruta.endsWith('/employees/$jorgeId')) return enJson(jorgeEnJson);
  if (ruta.contains('/people/')) return enJson(personaEnJson());
  if (ruta.endsWith('/employees/$carlosId/career')) {
    return enJson([
      periodoEnJson(),
      periodoEnJson(
        id: 'per-0',
        inicio: '2022-01-11',
        fin: '2023-11-30',
        dias: 689,
        motivo: 'Renuncia',
        servicio: 'Hospital San Rafael',
      ),
    ]);
  }
  if (ruta.endsWith('/employees/$jorgeId/career')) {
    return enJson([
      periodoEnJson(
        id: 'per-9',
        inicio: '2026-11-03',
        fin: '2026-12-09',
        dias: 37,
        motivo: 'Abandono de servicio',
        avisa: true,
        servicio: 'Residencial Los Encinos',
        notas: 'Dejó de presentarse desde el 6 de diciembre.',
      ),
    ]);
  }
  if (ruta.endsWith('/rehire-warning')) {
    final deJorge = ruta.contains(jorgeId);

    return enJson({
      'hasWarnings': deJorge,
      'items': [
        if (deJorge)
          {
            'reasonCode': 'abandono',
            'reasonName': 'Abandono de servicio',
            'endedOn': '2026-12-09',
            'notes': null,
          },
      ],
    });
  }
  if (ruta.endsWith('/employee-document-types')) {
    return enJson([
      {'code': 'ine', 'name': 'INE', 'allowsMultiple': false, 'sortOrder': 1},
    ]);
  }
  if (ruta.endsWith('/documents')) {
    return enJson([
      {
        'id': 'doc-1',
        'documentType': 'ine',
        'allowsMultiple': false,
        'fileId': 'f1',
        'status': 'current',
        'isCurrent': true,
        'documentNumber': null,
        'issuedOn': null,
        'expiresOn': null,
        'notes': null,
        'contentType': 'application/pdf',
        'sizeBytes': 1200,
        'linkedAt': '2024-05-02T10:00:00Z',
        'unlinkedAt': null,
      },
    ]);
  }
  if (ruta.endsWith('/documents/doc-1/content')) {
    return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
  }
  if (ruta.endsWith('/technical-sheets')) {
    return enJson([
      {
        'id': 'ficha-1',
        'sheetNumber': 12,
        'folio': 'FICHA-000012',
        'employmentPeriodId': 'per-1',
        'issuedWhileInactive': false,
        'templateVersion': 1,
        'snapshotSchemaVersion': 1,
        'containsSensitiveData': false,
        'issuedBy': 'u1',
        'issuedAt': '2026-12-03T16:42:00Z',
      },
    ]);
  }
  if (ruta.endsWith('/salary-terms')) {
    return enJson([
      {
        'id': 's1',
        'assignmentId': 'asg-1',
        'monthlySalaryMinor': 1140000,
        'monthlyBonusMinor': 80000,
        'currency': 'MXN',
        'startsOn': '2024-05-02',
        'endsOn': null,
        'notes': null,
        'isValid': true,
        'invalidatedAt': null,
        'invalidationReason': null,
      },
    ]);
  }
  if (ruta.endsWith('/evaluations')) {
    return enJson([
      {
        'id': 'ev1',
        'employeeId': carlosId,
        'evaluationType': 'drug_test',
        'evaluatedOn': '2024-04-20',
        'summary': null,
        'notes': null,
        'state': 'active',
        'isActive': true,
        'hasReport': false,
        'substances': [
          {'substance': 'AMP', 'result': 'negative'},
          {'substance': 'OPI', 'result': 'not_applicable'},
        ],
      },
    ]);
  }
  if (ruta.endsWith('/banking')) {
    return enJson({
      'id': 'b1',
      'employeeId': carlosId,
      'bankCode': 'BBVA',
      'bankName': 'BBVA',
      'bankOtherName': null,
      'accountNumberMasked': null,
      'clabeMasked': '•••• 4471',
      'hasAccountNumber': false,
      'hasClabe': true,
    });
  }

  return enJson(const {'code': 'no_encontrado'}, 404);
}

// ACTIVOS 9A — la lista, dar de alta ya entregado, el expediente con sus botones, entregar con
// otros bienes en el mismo resguardo, dar de baja con venta y los tipos.
// ACTIVOS 9B — el expediente con lo que vence, sus gastos y su kilometraje; registrar un gasto
// (un egreso en Finanzas), capturar el kilometraje, renovar y cancelar con motivo, y «Por atender».
//
// Lo que defienden: que lo dado de baja vaya en su propia pestaña, que cada botón aparezca sólo
// con su permiso, que se mande sólo lo que aplica (placas sólo si el tipo las pide, el dinero de
// la venta sólo si se vendió con importe) y que nada se borre.
// ACTIVOS 9C — la línea en su celular: su recarga, cambiarla de celular, darla de alta sin persona,
// la recarga en «Por atender», y lo que se manda por cada bien al dar de baja a alguien.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riseg_one/core/archivos/abrir_archivo.dart';
import 'package:riseg_one/core/archivos/elegir_archivo.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/activos/web/datos/activos_repositorio_http.dart';
import 'package:riseg_one/features/activos/web/modelos/activo.dart';
import 'package:riseg_one/features/activos/web/presentation/activo_web_screen.dart';
import 'package:riseg_one/features/activos/web/presentation/activos_web_screen.dart';
import 'package:riseg_one/features/activos/web/presentation/dialogos_de_activo.dart' show masMeses;
import 'package:riseg_one/features/activos/web/presentation/piezas_de_activo.dart';
import 'package:riseg_one/features/activos/web/presentation/por_atender_web_screen.dart';
import 'package:riseg_one/features/activos/web/presentation/tipos_de_activo_web_screen.dart';
import 'package:riseg_one/features/finanzas/web/presentation/piezas_de_finanzas.dart' show CampoDeFecha;
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

import '../../comercial/web/cobro_de_prueba.dart';

const PermisosDeActivos _todo = (crear: true, modificar: true, operar: true, archivar: true, cancelar: true);

const _anaId = '0193f0a0-0000-7000-8000-00000000a201';

Map<String, dynamic> _tipo({
  String id = 'tip-veh',
  String nombre = 'Vehículo',
  String familia = 'vehiculo',
  bool placas = true,
  bool resguardo = true,
  bool condicion = true,
  bool archivado = false,
  int cuantos = 2,
}) => {
  'id': id,
  'version': 1,
  'name': nombre,
  'family': familia,
  'tracksKm': familia == 'vehiculo',
  'tracksHours': false,
  'hasPlates': placas,
  'hasSize': false,
  'customFields': [
    if (familia == 'vehiculo') {'id': 'cp-color', 'label': 'Color', 'kind': 'texto'},
  ],
  'requiresReceipt': resguardo,
  'requiresCondition': condicion,
  'noticeDays': 30,
  'archived': archivado,
  'assetCount': cuantos,
};

Map<String, dynamic> _conAna({bool firmado = false}) => {
  'id': 'cus-1',
  'kind': 'persona',
  'employeeId': _anaId,
  'serviceId': null,
  'branchId': null,
  'name': 'Ana Ruiz',
  'detail': 'No. 201',
  'since': '2026-12-15',
  'condition': 'buena',
  'conditionNote': null,
  'accessories': 'Gato y llanta de refacción',
  'receipt': {'id': 'res-1', 'code': 'RES-000001', 'signed': firmado},
  'deliveredBy': 'Ronda Claude',
  'createdAt': '2026-12-15T16:00:00Z',
  'endedAt': null,
};

Map<String, dynamic> _enBodega() => {
  'id': 'cus-2',
  'kind': 'sucursal',
  'employeeId': null,
  'serviceId': null,
  'branchId': 'suc-1',
  'name': 'Bodega Matriz',
  'detail': 'BOD',
  'since': '2026-12-10',
  'condition': null,
  'conditionNote': null,
  'accessories': null,
  'receipt': null,
  'deliveredBy': 'Ronda Claude',
  'createdAt': '2026-12-10T16:00:00Z',
  'endedAt': null,
};

Map<String, dynamic> _enLista({
  String id = 'act-1',
  String folio = 'ACT-000001',
  String nombre = 'Nissan NP300 2022',
  Map<String, dynamic>? donde,
  Map<String, dynamic>? baja,
}) => {
  'id': id,
  'code': folio,
  'name': nombre,
  'typeId': 'tip-veh',
  'typeName': 'Vehículo',
  'family': 'vehiculo',
  'brand': 'Nissan',
  'model': 'NP300',
  'serialNumber': '3N6AD33A',
  'plates': 'SRK-482-B',
  'size': null,
  'costMinor': 38900000,
  'currency': 'MXN',
  'holder': baja == null ? (donde ?? _conAna()) : null,
  'disposal': baja,
};

Map<String, dynamic> _baja() => {
  'on': '2026-12-18',
  'reason': 'vendido',
  'note': null,
  'buyer': 'Juan Pérez',
  'by': 'Ronda Claude',
  'at': '2026-12-18T18:00:00Z',
  'sale': {'inflowId': 'ing-1', 'code': 'ING-000004', 'amountMinor': 1500000, 'accountName': 'Caja', 'cancelled': false},
};

Map<String, dynamic> _listaEnJson(String estado) => {
  'summary': {
    'total': 2,
    'costMinor': 39800000,
    'currency': 'MXN',
    'withSomeone': 1,
    'people': 1,
    'services': 0,
    'inStorage': 1,
    'outside': 0,
    'unsignedReceipts': 1,
  },
  'byType': [
    {'typeId': 'tip-veh', 'name': 'Vehículo', 'family': 'vehiculo', 'count': 1},
    {'typeId': 'tip-com', 'name': 'Cómputo', 'family': 'computo', 'count': 1},
  ],
  'assets': [
    if (estado == 'baja')
      _enLista(id: 'act-9', folio: 'ACT-000009', nombre: 'Tsuru 2010', baja: _baja())
    else ...[
      _enLista(),
      _enLista(id: 'act-2', folio: 'ACT-000002', nombre: 'Laptop Lenovo E14', donde: _enBodega()),
    ],
  ],
  'activeCount': 2,
  'disposedCount': 1,
};

Map<String, dynamic> _detalleEnJson({
  String id = 'act-1',
  bool deBaja = false,
  bool firmado = false,
  bool servicio = false,
  bool gastoNuevo = false,
}) => {
  'id': id,
  'version': 4,
  'code': deBaja ? 'ACT-000009' : 'ACT-000001',
  'name': deBaja ? 'Tsuru 2010' : 'Nissan NP300 2022',
  'type': {
    ..._tipo(),
    if (servicio) ...{
      'service': {'everyKm': 5000, 'everyHours': null, 'everyMonths': 6},
      'suggestedDeadlines': ['Seguro', 'Verificación', 'Tarjeta de circulación'],
    },
  },
  if (servicio) ..._servicioEnJson(gastoNuevo: gastoNuevo),
  'brand': 'Nissan',
  'model': 'NP300',
  'serialNumber': '3N6AD33A',
  'plates': 'SRK-482-B',
  'size': null,
  'costMinor': 38900000,
  'currency': 'MXN',
  'purchasedOn': '2022-03-15',
  'supplier': 'Nissan Valle',
  'customValues': {'cp-color': 'Blanca'},
  'notes': null,
  'createdAt': '2026-12-10T16:00:00Z',
  'createdBy': 'Ronda Claude',
  'holder': deBaja ? null : _conAna(firmado: firmado),
  'custodies': [
    if (!deBaja) _conAna(firmado: firmado),
    {..._enBodega(), 'endedAt': '2026-12-15T16:00:00Z'},
  ],
  'files': <Object>[],
  'disposal': deBaja ? _baja() : null,
};

Map<String, dynamic> _opciones() => {
  'people': [
    {'id': _anaId, 'number': 201, 'fullName': 'Ana Ruiz', 'position': 'Guardia', 'assetCount': 1},
    {'id': 'emp-beto', 'number': 202, 'fullName': 'Beto Lara', 'position': null, 'assetCount': 0},
  ],
  'services': [
    {'id': 'ser-1', 'code': 'SER-1', 'name': 'Plaza Norte', 'detail': 'Grupo Norte'},
  ],
  'branches': [
    {'id': 'suc-1', 'code': 'BOD', 'name': 'Bodega Matriz', 'detail': 'BOD'},
  ],
};

// ---------------------------------------------------------------------------
// 9B
// ---------------------------------------------------------------------------

final _hoy = DiaDeNegocio.hoy();

Map<String, dynamic> _lecturaEnJson({
  String id = 'lec-1',
  int valor = 48210,
  String gasto = 'gas-1',
  Map<String, dynamic>? cancelada,
}) => {
  'id': id,
  'kind': 'km',
  'value': valor,
  'on': '2026-12-10',
  'note': null,
  'by': 'Ronda Claude',
  'at': '2026-12-10T16:00:00Z',
  'cancellation': cancelada,
  'expenseId': gasto,
  'assetId': 'act-5',
};

Map<String, dynamic> _gastoEnJson({
  String id = 'gas-1',
  String folio = 'EGR-000231',
  String clase = 'servicio',
  int importe = 120000,
  Map<String, dynamic>? lectura,
  Map<String, dynamic>? cancelado,
}) => {
  'id': id,
  'kind': clase,
  'outflowId': 'egr-$id',
  'code': folio,
  'amountMinor': importe,
  'currency': 'MXN',
  'on': '2026-12-10',
  'form': 'transferencia',
  'accountId': 'cta-1',
  'cardId': null,
  'accountName': 'Operaciones',
  'supplier': 'Taller Hernández',
  'note': 'Afinación',
  'reading': lectura,
  'receipt': null,
  'cancellation': cancelado,
  'by': 'Ronda Claude',
  'at': '2026-12-10T16:00:00Z',
};

Map<String, dynamic> _vencimientoEnJson(String id, String nombre, int enDias) => {
  'id': id,
  'name': nombre,
  'note': null,
  'dueOn': _hoy.masDias(enDias).enTexto,
  'status': 'vigente',
  'replacesId': null,
  'document': null,
  'documents': <Object>[],
  'by': 'Ronda Claude',
  'at': '2026-12-10T16:00:00Z',
  'closed': null,
  'assetId': 'act-5',
};

const _cancelado = {'by': 'Ronda Claude', 'at': '2026-12-11T16:00:00Z', 'reason': 'Se capturó dos veces'};

Map<String, dynamic> _servicioEnJson({bool gastoNuevo = false}) => {
  'service': {
    'plan': {'everyKm': 5000, 'everyHours': null, 'everyMonths': 6},
    'next': {
      'atKm': 53210,
      'atHours': null,
      'on': '2027-06-10',
      'kmLeft': 5000,
      'hoursLeft': null,
      'daysLeft': 170,
      'due': false,
      'overdue': false,
      'lastOn': '2026-12-10',
      'lastKm': 48210,
      'lastHours': null,
    },
    'lastKm': _lecturaEnJson(),
    'lastHours': null,
    'year': 2026,
    'spentMinor': 250000,
    'fuelMinor': 130000,
    'expenseCount': 2,
  },
  'expenses': [
    if (gastoNuevo) _gastoEnJson(id: 'gas-new', folio: 'EGR-000240', importe: 30000),
    _gastoEnJson(lectura: _lecturaEnJson()),
    _gastoEnJson(id: 'gas-0', folio: 'EGR-000200', clase: 'gasolina', importe: 80000, cancelado: _cancelado),
  ],
  'readings': [
    _lecturaEnJson(),
    _lecturaEnJson(id: 'lec-0', valor: 50000, gasto: 'gas-0', cancelada: _cancelado),
  ],
  'deadlines': [
    _vencimientoEnJson('ven-2', 'Verificación', 200),
    _vencimientoEnJson('ven-1', 'Seguro', 22),
  ],
};

Map<String, dynamic> _deDondeEnJson() => {
  'accounts': [
    {
      'id': 'cta-1',
      'version': 1,
      'kind': 'banco',
      'bankAccountId': 'ban-1',
      'name': 'Operaciones',
      'bankLabel': 'BBVA',
      'lastFour': '4821',
      'currency': 'MXN',
      'status': 'activa',
      'openingMinor': 0,
      'openingOn': '2026-01-01',
      'balanceMinor': 50000,
    },
  ],
  'cards': [
    {'id': 'tar-1', 'name': 'Amex', 'creditor': 'Amex', 'lastFour': '1002', 'currency': 'MXN', 'availableMinor': 1000000, 'openingOn': '2026-01-01'},
  ],
};

Map<String, dynamic> _pendiente(String clase, {int? falta, String? unidad, bool vencido = false, String? ven, String? res}) => {
  'kind': clase,
  'title': switch (clase) {
    'vencimiento' => 'Seguro',
    'servicio' => 'Servicio',
    'resguardo' => 'Resguardo RES-000007 sin firmar',
    _ => 'Sin devolver',
  },
  'detail': null,
  'assetId': 'act-5',
  'assetVersion': 4,
  'assetCode': 'ACT-000005',
  'assetName': 'Nissan NP300 2022',
  'family': 'vehiculo',
  'holderName': 'Ana Ruiz',
  'dueOn': falta == null || unidad != 'dias' ? null : _hoy.masDias(falta).enTexto,
  'left': falta,
  'leftUnit': unidad,
  'overdue': vencido,
  'deadlineId': ven,
  'receiptId': res,
  'employeeId': null,
  'extra': null,
};

Map<String, dynamic> _pendientesEnJson() => {
  'overdue': 1,
  'soon': 1,
  'soonDeadlines': 0,
  'soonServices': 1,
  'unsignedReceipts': 1,
  'notReturned': 1,
  'items': [
    _pendiente('vencimiento', falta: -3, unidad: 'dias', vencido: true, ven: 'ven-1'),
    _pendiente('servicio', falta: 300, unidad: 'km'),
    _pendiente('resguardo', res: 'res-7'),
    _pendiente('sin_devolver'),
  ],
};

// ---------------------------------------------------------------------------
// 9C
// ---------------------------------------------------------------------------

/// Con un tipo de línea, uno de celular y un celular en la lista: para el alta de una línea.
var _conLineas = false;

Map<String, dynamic> _celularEnLista() => {
  ..._enLista(id: 'act-6', folio: 'ACT-000041', nombre: 'Samsung A15'),
  'typeId': 'tip-cel',
  'typeName': 'Celular',
  'family': 'celular',
  'plates': null,
};

Map<String, dynamic> _lineaEnJson({bool sola = false}) => {
  ..._detalleEnJson(id: 'act-7'),
  'code': 'ACT-000042',
  'name': 'Línea de Ana',
  'type': _tipo(id: 'tip-lin', nombre: 'Línea', familia: 'linea', placas: false, resguardo: false, condicion: false),
  'brand': null,
  'model': null,
  'serialNumber': null,
  'plates': null,
  'costMinor': null,
  'purchasedOn': null,
  'supplier': null,
  'customValues': <String, Object?>{},
  'line': {
    'number': '81 2345 6789',
    'carrier': 'Telcel',
    'plan': 'prepago',
    'iccid': null,
    'packageMinor': 20000,
    'packageEveryDays': 30,
    'rentMinor': null,
    'cutDay': null,
    'phone': sola ? null : {'id': 'act-6', 'code': 'ACT-000041', 'name': 'Samsung A15'},
    'next': {
      'kind': 'recarga',
      'on': _hoy.masDias(4).enTexto,
      'daysLeft': 4,
      'amountMinor': 20000,
      'due': true,
      'overdue': false,
    },
  },
};

Map<String, dynamic> _celularEnJson() => {
  ..._detalleEnJson(id: 'act-6'),
  'code': 'ACT-000041',
  'name': 'Samsung A15',
  'type': _tipo(id: 'tip-cel', nombre: 'Celular', familia: 'celular', placas: false),
  'plates': null,
  'customValues': <String, Object?>{},
  'lines': [
    {'id': 'act-7', 'code': 'ACT-000042', 'number': '81 2345 6789', 'carrier': 'Telcel', 'plan': 'prepago'},
  ],
};

http.Response _respuesta(http.Request p) {
  final ruta = p.url.path;
  final q = p.url.queryParameters;

  if (p.method == 'GET' && ruta.endsWith('/assets/act-7')) return enJson(_lineaEnJson());
  if (p.method == 'GET' && ruta.endsWith('/assets/act-6')) return enJson(_celularEnJson());
  if (p.method == 'POST' && ruta.endsWith('/assets/act-7/phone')) return enJson(_lineaEnJson(sola: true));
  if (p.method == 'POST' && ruta.endsWith('/assets/act-7/expenses')) return enJson(_lineaEnJson(), 201);
  if (_conLineas && p.method == 'GET' && ruta.endsWith('/assets/types') && q['status'] != 'archivados') {
    return enJson([
      _tipo(),
      _tipo(id: 'tip-lin', nombre: 'Línea', familia: 'linea', placas: false, resguardo: false, condicion: false, cuantos: 0),
      _tipo(id: 'tip-cel', nombre: 'Celular', familia: 'celular', placas: false, cuantos: 1),
    ]);
  }
  if (_conLineas && p.method == 'GET' && ruta.endsWith('/assets')) {
    return enJson({..._listaEnJson('activos'), 'assets': [_enLista(), _celularEnLista()]});
  }
  if (_conLineas && p.method == 'GET' && ruta.endsWith('/assets/pending')) {
    final base = _pendientesEnJson();
    return enJson({
      ...base,
      'soonRecharges': 1,
      'items': [
        ...base['items'] as List,
        {
          ..._pendiente('recarga', falta: 4, unidad: 'dias'),
          'title': 'Recarga',
          'detail': 'Línea 81 2345 6789',
          'assetId': 'act-7',
          'assetCode': 'ACT-000042',
          'assetName': 'Línea de Ana',
          'family': 'linea',
          'extra': 20000,
        },
      ],
    });
  }

  if (p.method == 'GET' && ruta.endsWith('/assets/types')) {
    return enJson(q['status'] == 'archivados'
        ? [_tipo(id: 'tip-rad', nombre: 'Radio', familia: 'radio', archivado: true, cuantos: 0)]
        : [_tipo(), _tipo(id: 'tip-com', nombre: 'Cómputo', familia: 'computo', placas: false, cuantos: 1)]);
  }
  if (p.method == 'GET' && ruta.endsWith('/assets/settings')) {
    return enJson({'version': 0, 'receiptBody': 'Recibo en buen estado los bienes…', 'isDefault': true});
  }
  if (p.method == 'GET' && ruta.endsWith('/assets/holders')) return enJson(_opciones());
  if (p.method == 'GET' && ruta.endsWith('/assets/accounts')) {
    return enJson([
      {
        'id': 'caja-1',
        'version': 1,
        'kind': 'efectivo',
        'bankAccountId': null,
        'name': 'Caja',
        'bankLabel': null,
        'lastFour': null,
        'currency': 'MXN',
        'status': 'activa',
        'openingMinor': 0,
        'openingOn': '2026-01-01',
        'balanceMinor': 500000,
      },
    ]);
  }
  if (p.method == 'GET' && ruta.endsWith('/assets/payment-sources')) return enJson(_deDondeEnJson());
  if (p.method == 'GET' && ruta.endsWith('/assets/pending')) return enJson(_pendientesEnJson());
  if (p.method == 'GET' && ruta.endsWith('/assets')) return enJson(_listaEnJson(q['status'] ?? 'activos'));
  if (p.method == 'GET' && ruta.endsWith('/assets/act-1')) return enJson(_detalleEnJson());
  if (p.method == 'GET' && ruta.endsWith('/assets/act-5')) return enJson(_detalleEnJson(id: 'act-5', servicio: true));
  if (p.method == 'POST' && ruta.endsWith('/assets/act-5/expenses')) {
    return enJson(_detalleEnJson(id: 'act-5', servicio: true, gastoNuevo: true), 201);
  }
  if (p.method == 'POST' && ruta.contains('/assets/act-5')) return enJson(_detalleEnJson(id: 'act-5', servicio: true));
  if (p.method == 'POST' && ruta.endsWith('/asset-receipts/res-7/signed')) {
    return enJson({
      'id': 'res-7',
      'code': 'RES-000007',
      'employeeId': _anaId,
      'employeeNumber': 201,
      'employeeName': 'Ana Ruiz',
      'deliveredOn': '2026-12-10',
      'deliveredBy': 'Ronda Claude',
      'body': 'Recibo en buen estado…',
      'items': <Object>[],
      'signed': null,
    });
  }
  if (p.method == 'GET' && ruta.endsWith('/assets/act-9')) return enJson(_detalleEnJson(id: 'act-9', deBaja: true));
  if (p.method == 'GET' && ruta.endsWith('/history')) {
    return enJson([
      {'kind': 'alta', 'reason': null, 'changes': <String>[], 'by': 'Ronda Claude', 'at': '2026-12-10T16:00:00Z'},
    ]);
  }
  if (p.method == 'GET' && ruta.endsWith('/asset-receipts/res-1/pdf')) {
    return http.Response.bytes([37, 80, 68, 70], 200, headers: {'content-type': 'application/pdf'});
  }
  if (p.method == 'POST' && ruta.endsWith('/assets')) return enJson({..._detalleEnJson(), 'id': 'act-new'}, 201);
  if (p.method == 'POST' && ruta.contains('/assets/act-')) return enJson(_detalleEnJson());
  if (p.method == 'POST' && ruta.contains('/assets/types/') && ruta.endsWith('/correct')) return enJson({..._tipo(), 'version': 2});
  if (p.method == 'POST' && ruta.endsWith('/assets/types')) {
    return enJson(_tipo(id: 'tip-new', nombre: 'Herramienta', familia: 'herramienta', placas: false, cuantos: 0), 201);
  }

  return enJson({'code': 'no_encontrado', 'message': 'No existe.'}, 404);
}

void main() {
  final pedidos = <http.Request>[];
  final abiertos = <String>[];

  setUp(() {
    pedidos.clear();
    abiertos.clear();
    _conLineas = false;
  });

  Iterable<http.Request> con(String metodo, String fin) =>
      pedidos.where((p) => p.method == metodo && p.url.path.endsWith(fin));

  Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

  Future<void> montar(WidgetTester tester, Widget Function(ActivosRepositorioHttp r) pantalla) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = ActivosRepositorioHttp(
      await apiDePrueba((p) {
        pedidos.add(p);
        return _respuesta(p);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: MarcaSeventra.tema(),
        home: pantalla(repositorio),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget lista(ActivosRepositorioHttp r, {PermisosDeActivos permisos = _todo}) => ActivosWebScreen(
    repositorio: r,
    empresaId: empresaDePrueba,
    permisos: permisos,
    guardia: GuardiaDeSalida(),
    alAbrir: (id) => abiertos.add('abrir $id'),
  );

  Widget detalle(ActivosRepositorioHttp r, {String id = 'act-1', PermisosDeActivos permisos = _todo}) =>
      ActivoWebScreen(
        repositorio: r,
        empresaId: empresaDePrueba,
        activoId: id,
        permisos: permisos,
        guardia: GuardiaDeSalida(),
        alVolver: () {},
        alConocerElNombre: (_, _) {},
        abrir: (ArchivoParaAbrir a) => abiertos.add('archivo ${a.nombre}'),
        elegir: (_) async => ArchivoElegido(nombre: 'factura.pdf', bytes: Uint8List.fromList([37, 80, 68, 70])),
      );

  Future<void> elegir<T>(WidgetTester tester, String llave, T valor) async {
    tester.widget<RisegSelect<T>>(find.byKey(Key(llave))).onChanged!(valor);
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String llave) => pulsarClave(tester, Key(llave));

  Future<void> escribir(WidgetTester tester, String llave, String texto) async {
    await escribirEnClave(tester, Key(llave), texto);
    await tester.pumpAndSettle();
  }

  Finder dentroDe(String llave, String texto) =>
      find.descendant(of: find.byKey(Key(llave)), matching: find.text(texto));

  /// Abre «⋯ Más» del expediente y elige.
  Future<void> delMenu(WidgetTester tester, String llave) async {
    await tocar(tester, 'activo-mas');
    await tocar(tester, llave);
  }

  // =========================================================================
  group('la lista', () {
    testWidgets('cuántos hay y dónde, los tipos, y lo dado de baja aparte', (tester) async {
      await montar(tester, (r) => lista(r));

      expect(dentroDe('activos-total', '2'), findsOneWidget);
      expect(dentroDe('activos-total', 'valen \$398,000.00 de compra'), findsOneWidget);
      expect(dentroDe('activos-con-alguien', '1 persona · 0 servicios'), findsOneWidget);
      expect(dentroDe('activos-sin-firmar', '1'), findsOneWidget);
      expect(find.byKey(const Key('activos-aviso-resguardos')), findsOneWidget);

      expect(find.text('Todos 2'), findsOneWidget);
      expect(find.text('Vehículo 1'), findsOneWidget);
      expect(find.text('Activos (2)'), findsOneWidget);
      expect(find.text('Dados de baja (1)'), findsOneWidget);

      expect(dentroDe('activos-estado-ACT-000001', 'Resguardo sin firmar'), findsOneWidget);
      expect(dentroDe('activos-estado-ACT-000002', 'En bodega'), findsOneWidget);

      // EL TIPO FILTRA EN EL SERVIDOR.
      await tester.tap(find.text('Cómputo 1'));
      await tester.pumpAndSettle();
      expect(con('GET', '/assets').last.url.queryParameters['typeId'], 'tip-com');

      // LO DADO DE BAJA VA EN SU PROPIA PESTAÑA.
      await tocar(tester, 'activos-baja');
      expect(con('GET', '/assets').last.url.queryParameters['status'], 'baja');
      expect(find.text('ACT-000009'), findsOneWidget);
      expect(find.text('ACT-000001'), findsNothing);
      expect(dentroDe('activos-estado-ACT-000009', 'Se vendió'), findsOneWidget);

      await tester.tap(find.text('ACT-000009'));
      await tester.pumpAndSettle();
      expect(abiertos, ['abrir act-9']);
    });

    testWidgets('sin el permiso de crear no hay botón', (tester) async {
      await montar(tester, (r) => lista(r, permisos: sinPermisosDeActivos));

      expect(find.byKey(const Key('activos-portada')), findsOneWidget);
      expect(find.byKey(const Key('activos-nuevo')), findsNothing);
    });
  });

  // =========================================================================
  group('dar de alta', () {
    testWidgets('pide el tipo, qué es y dónde queda; manda placas y sus datos propios', (tester) async {
      await montar(tester, (r) => lista(r));
      await tocar(tester, 'activos-nuevo');

      expect(find.text('¿Qué das de alta?'), findsOneWidget);

      await tocar(tester, 'activo-guardar');
      expect(con('POST', '/assets'), isEmpty);
      expect(find.text('Elige el tipo.'), findsOneWidget);
      expect(find.text('Elige a la persona.'), findsOneWidget);

      await elegir(tester, 'activo-tipo', 'tip-veh');
      expect(find.byKey(const Key('activo-placas')), findsOneWidget);
      expect(find.byKey(const Key('activo-propio-cp-color')), findsOneWidget);

      await escribir(tester, 'activo-nombre', 'Nissan NP300 2022');
      await escribir(tester, 'activo-placas', 'SRK-482-B');
      await escribir(tester, 'activo-propio-cp-color', 'Blanca');
      await escribir(tester, 'activo-costo', '389000');
      await elegir(tester, 'activo-persona', _anaId);

      // EL TIPO PIDE LA CONDICIÓN.
      await tocar(tester, 'activo-guardar');
      expect(con('POST', '/assets'), isEmpty);
      expect(find.text('Este tipo pide la condición al entregarlo.'), findsOneWidget);

      await tocar(tester, 'activo-condicion-buena');
      await tocar(tester, 'activo-guardar');

      final mandado = cuerpo(con('POST', '/assets').single);
      expect(mandado['typeId'], 'tip-veh');
      expect(mandado['name'], 'Nissan NP300 2022');
      expect(mandado['plates'], 'SRK-482-B');
      expect(mandado['costMinor'], 38900000);
      expect(mandado['customValues'], {'cp-color': 'Blanca'});
      final holder = mandado['holder'] as Map<String, dynamic>;
      expect(holder['kind'], 'persona');
      expect(holder['employeeId'], _anaId);
      expect(holder['condition'], 'buena');
      expect(holder['receipt'], isTrue);
      expect(holder['on'], DiaDeNegocio.hoy().enTexto);
      expect(holder.containsKey('also'), isFalse);
      expect(abiertos, ['abrir act-new']);
    });

    testWidgets('a una bodega: no manda persona ni resguardo', (tester) async {
      await montar(tester, (r) => lista(r));
      await tocar(tester, 'activos-nuevo');

      await elegir(tester, 'activo-tipo', 'tip-com');
      expect(find.byKey(const Key('activo-placas')), findsNothing);
      await escribir(tester, 'activo-nombre', 'Laptop Lenovo E14');
      await tocar(tester, 'activo-donde-sucursal');
      await elegir(tester, 'activo-sucursal', 'suc-1');
      expect(find.byKey(const Key('activo-resguardo-si')), findsNothing);
      await tocar(tester, 'activo-guardar');

      final mandado = cuerpo(con('POST', '/assets').single);
      final holder = mandado['holder'] as Map<String, dynamic>;
      expect(mandado['plates'], isNull);
      expect(holder['kind'], 'sucursal');
      expect(holder['branchId'], 'suc-1');
      expect(holder['employeeId'], isNull);
      expect(holder['receipt'], isNull);
    });
  });

  // =========================================================================
  group('el expediente', () {
    testWidgets('con todos los permisos: sus botones, dónde está y quién lo ha tenido', (tester) async {
      await montar(tester, (r) => detalle(r));

      // UN VEHÍCULO LLEVA KILOMETRAJE: ES SU PRIMER VIDRIO; QUIÉN LO TRAE VA EN LA PORTADA.
      expect(find.byKey(const Key('activo-lectura')), findsOneWidget);
      expect(find.byKey(const Key('activo-donde')), findsNothing);
      expect(dentroDe('activo-quien', 'Ana Ruiz'), findsOneWidget);
      expect(dentroDe('activo-resguardo', 'RES-000001'), findsOneWidget);
      expect(dentroDe('activo-resguardo', 'sin firmar'), findsOneWidget);
      expect(find.byKey(const Key('activo-sin-firmar')), findsOneWidget);
      expect(dentroDe('activo-ficha', 'Blanca'), findsOneWidget);
      expect(dentroDe('activo-quien', 'Bodega Matriz'), findsOneWidget);
      expect(dentroDe('activo-historial', 'Se dio de alta'), findsOneWidget);

      for (final b in ['activo-registrar-gasto', 'activo-capturar-lectura', 'activo-entregar', 'activo-mas', 'activo-subir-firmado']) {
        expect(find.byKey(Key(b)), findsOneWidget, reason: b);
      }
      expect(find.byKey(const Key('activo-reactivar')), findsNothing);

      // CORREGIR Y DAR DE BAJA, EN «⋯ MÁS».
      await tocar(tester, 'activo-mas');
      for (final b in ['activo-agregar-vencimiento-menu', 'activo-plan', 'activo-corregir', 'activo-dar-de-baja']) {
        expect(find.byKey(Key(b)), findsOneWidget, reason: b);
      }
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      // EL RESGUARDO EN PDF, CON SU FOLIO.
      await tocar(tester, 'activo-resguardo-pdf');
      expect(abiertos, ['archivo Resguardo_RES-000001.pdf']);
    });

    testWidgets('sin permisos sólo se consulta', (tester) async {
      await montar(tester, (r) => detalle(r, permisos: sinPermisosDeActivos));

      for (final b in ['activo-registrar-gasto', 'activo-capturar-lectura', 'activo-entregar', 'activo-mas', 'activo-subir-firmado']) {
        expect(find.byKey(Key(b)), findsNothing, reason: b);
      }
      expect(find.byKey(const Key('activo-resguardo-pdf')), findsOneWidget);
    });

    testWidgets('uno dado de baja: su venta, y sólo «Reactivar»', (tester) async {
      await montar(tester, (r) => detalle(r, id: 'act-9'));

      expect(find.byKey(const Key('activo-de-baja')), findsOneWidget);
      expect(find.textContaining('ING-000004'), findsOneWidget);
      expect(find.byKey(const Key('activo-reactivar')), findsOneWidget);
      expect(find.byKey(const Key('activo-entregar')), findsNothing);
      expect(find.byKey(const Key('activo-registrar-gasto')), findsNothing);
      expect(find.byKey(const Key('activo-mas')), findsNothing);
    });

    testWidgets('entregar a otra persona con otro bien en el mismo resguardo', (tester) async {
      await montar(tester, (r) => detalle(r));
      await tocar(tester, 'activo-entregar');

      expect(find.text('¿A quién se le entrega?'), findsOneWidget);
      await elegir(tester, 'entregar-persona', 'emp-beto');
      await tocar(tester, 'entregar-condicion-regular');
      await elegir(tester, 'entregar-agregar-otro', 'act-2');
      await tocar(tester, 'entregar-otro-ACT-000002-condicion-buena');
      await tocar(tester, 'entregar-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-1/deliver').single);
      expect(mandado['version'], 4);
      expect(mandado['kind'], 'persona');
      expect(mandado['employeeId'], 'emp-beto');
      expect(mandado['condition'], 'regular');
      expect(mandado['receipt'], isTrue);
      expect(mandado['also'], [
        {'assetId': 'act-2', 'condition': 'buena', 'accessories': null},
      ]);
    });

    testWidgets('dar de baja vendido con importe: la cuenta y cómo pagó', (tester) async {
      await montar(tester, (r) => detalle(r));
      await delMenu(tester, 'activo-dar-de-baja');

      await tocar(tester, 'baja-motivo-vendido');
      await escribir(tester, 'baja-comprador', 'Juan Pérez');
      await escribir(tester, 'baja-importe', '15000');

      // CON DINERO, LA CUENTA ES OBLIGATORIA.
      await tocar(tester, 'baja-guardar');
      expect(con('POST', '/dispose'), isEmpty);
      expect(find.text('Elige a qué cuenta entra el dinero.'), findsOneWidget);

      await elegir(tester, 'baja-cuenta', 'caja-1');
      await tocar(tester, 'baja-forma-efectivo');
      await tocar(tester, 'baja-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-1/dispose').single);
      expect(mandado['reason'], 'vendido');
      expect(mandado['buyer'], 'Juan Pérez');
      expect(mandado['saleAmountMinor'], 1500000);
      expect(mandado['accountId'], 'caja-1');
      expect(mandado['form'], 'efectivo');
      expect(mandado['version'], 4);
    });

    testWidgets('vendido: la cuenta sale antes de escribir el importe', (tester) async {
      // En el navegador, lo que aparece mientras se escribe le quita el cursor al campo: se
      // escribía 250000 y quedaba 2. Por eso nada aparece al teclear el importe.
      await montar(tester, (r) => detalle(r));
      await delMenu(tester, 'activo-dar-de-baja');
      await tocar(tester, 'baja-motivo-vendido');

      expect(find.byKey(const Key('baja-cuenta')), findsOneWidget);
      expect(find.byKey(const Key('baja-forma-efectivo')), findsOneWidget);

      // Sin importe no se piden: se da de baja sin dinero.
      await tocar(tester, 'baja-guardar');
      final mandado = cuerpo(con('POST', '/assets/act-1/dispose').single);
      expect(mandado['accountId'], isNull);
      expect(mandado['saleAmountMinor'], isNull);
    });

    testWidgets('dar de baja porque ya no sirve no manda dinero', (tester) async {
      await montar(tester, (r) => detalle(r));
      await delMenu(tester, 'activo-dar-de-baja');

      await tocar(tester, 'baja-motivo-no_sirve');
      expect(find.byKey(const Key('baja-importe')), findsNothing);
      await tocar(tester, 'baja-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-1/dispose').single);
      expect(mandado['reason'], 'no_sirve');
      expect(mandado['saleAmountMinor'], isNull);
      expect(mandado['accountId'], isNull);
      expect(mandado['buyer'], isNull);
    });
  });

  // =========================================================================
  group('9B · el expediente', () {
    Widget conServicio(ActivosRepositorioHttp r, {PermisosDeActivos permisos = _todo}) =>
        detalle(r, id: 'act-5', permisos: permisos);

    testWidgets('vidrios, pestañas, lo que vence y los gastos, con lo cancelado aparte', (tester) async {
      await montar(tester, conServicio);

      expect(dentroDe('activo-lectura', '48,210 km'), findsOneWidget);
      expect(dentroDe('activo-proximo-servicio', '53,210 km'), findsOneWidget);
      expect(dentroDe('activo-gastado', '\$2,500.00'), findsOneWidget);

      // LO QUE VENCE, POR FECHA: AMBAR SI YA ESTÁ DENTRO DEL AVISO.
      expect(dentroDe('activo-vencimientos', 'En 22 días'), findsOneWidget);
      expect(dentroDe('activo-vencimientos', 'Al día'), findsOneWidget);
      expect(find.byKey(const Key('activo-sugerido-Tarjeta de circulación')), findsOneWidget);
      expect(find.byKey(const Key('activo-sugerido-Seguro')), findsNothing);

      // EN EL RESUMEN SÓLO LOS VIGENTES.
      expect(find.text('EGR-000231 · 48,210 km · Afinación'), findsOneWidget);
      expect(find.textContaining('EGR-000200'), findsNothing);

      await tocar(tester, 'activo-pestana-gastos');
      expect(find.text('Gastos (1)'), findsOneWidget);
      expect(find.textContaining('EGR-000200'), findsNothing);
      await tocar(tester, 'activo-cancelados');
      expect(find.textContaining('EGR-000200'), findsOneWidget);
      expect(find.textContaining('EGR-000231'), findsNothing);

      await tocar(tester, 'activo-pestana-kilometraje');
      expect(find.byKey(const Key('lectura-48210')), findsOneWidget);
      expect(find.byKey(const Key('lectura-50000')), findsNothing);
      expect(find.text('Con el gasto EGR-000231'), findsOneWidget);
    });

    testWidgets('registrar un gasto: lo que falta, el saldo, el kilometraje y lo que manda', (tester) async {
      await montar(tester, conServicio);
      await tocar(tester, 'activo-registrar-gasto');

      expect(find.text('¿Qué se gastó?'), findsOneWidget);
      await tocar(tester, 'gasto-guardar');
      expect(con('POST', '/expenses'), isEmpty);
      expect(find.text('Elige qué fue.'), findsOneWidget);
      expect(find.text('Escribe cuánto fue.'), findsOneWidget);
      expect(find.text('Elige de qué cuenta sale.'), findsOneWidget);

      await tocar(tester, 'gasto-clase-servicio');
      await escribir(tester, 'gasto-importe', '1200');
      await escribir(tester, 'gasto-lectura', '48000');
      await elegir(tester, 'gasto-de-donde', 'cta-1');
      await tocar(tester, 'gasto-guardar');

      // COMO EN FINANZAS: SI NO ALCANZA, DICE CUÁNTO FALTA. Y EL KILOMETRAJE NO BAJA.
      expect(con('POST', '/expenses'), isEmpty);
      expect(find.textContaining('faltan \$700.00'), findsOneWidget);
      expect(find.textContaining('No puede ser menos que el último: 48,210 km'), findsOneWidget);

      await escribir(tester, 'gasto-importe', '300');
      await escribir(tester, 'gasto-lectura', '49000');
      // UN SERVICIO DICE CUÁNDO QUEDARÍA EL SIGUIENTE.
      expect(find.text('54,000 km'), findsOneWidget);
      await escribir(tester, 'gasto-proveedor', 'Taller Hernández');
      await tocar(tester, 'gasto-factura');
      await tocar(tester, 'gasto-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-5/expenses').single);
      expect(mandado['kind'], 'servicio');
      expect(mandado['amountMinor'], 30000);
      expect(mandado['accountId'], 'cta-1');
      expect(mandado['cardId'], isNull);
      expect(mandado['form'], 'transferencia');
      expect(mandado['reading'], 49000);
      expect(mandado['supplier'], 'Taller Hernández');
      expect(mandado['occurredOn'], DiaDeNegocio.hoy().enTexto);
      expect(mandado['version'], 4);

      // LA FACTURA SE SUBE DESPUÉS, AL GASTO NUEVO.
      expect(con('POST', '/assets/act-5/expenses/gas-new/receipt'), hasLength(1));
    });

    testWidgets('con tarjeta se carga a la tarjeta, no sale de una cuenta', (tester) async {
      await montar(tester, conServicio);
      await tocar(tester, 'activo-registrar-gasto');

      await tocar(tester, 'gasto-clase-gasolina');
      await escribir(tester, 'gasto-importe', '800');
      await tocar(tester, 'gasto-forma-tarjeta');
      await elegir(tester, 'gasto-de-donde', 'tar-1');
      await tocar(tester, 'gasto-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-5/expenses').single);
      expect(mandado['cardId'], 'tar-1');
      expect(mandado['accountId'], isNull);
      expect(mandado['form'], 'tarjeta');
    });

    testWidgets('cancelar un gasto pide su motivo y dice que el dinero regresa', (tester) async {
      await montar(tester, conServicio);
      await tocar(tester, 'menu-gasto-EGR-000231');
      await tocar(tester, 'accion-Cancelar');

      expect(find.text('Se cancela su egreso en Finanzas'), findsOneWidget);
      expect(find.text('Su lectura también se cancela'), findsOneWidget);
      await tocar(tester, 'cancelar-gasto-guardar');
      expect(con('POST', '/cancel'), isEmpty);

      await escribir(tester, 'cancelar-gasto-motivo', 'Se registró en el activo equivocado');
      await tocar(tester, 'cancelar-gasto-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-5/expenses/gas-1/cancel').single);
      expect(mandado, {'version': 4, 'reason': 'Se registró en el activo equivocado'});
    });

    testWidgets('capturar el kilometraje: nunca baja', (tester) async {
      await montar(tester, conServicio);
      await tocar(tester, 'activo-capturar-lectura');

      await escribir(tester, 'lectura-valor', '40000');
      await tocar(tester, 'lectura-guardar');
      expect(con('POST', '/readings'), isEmpty);
      expect(find.textContaining('No puede ser menos que el último'), findsOneWidget);

      await escribir(tester, 'lectura-valor', '48900');
      expect(find.text('690 km'), findsOneWidget);
      await tocar(tester, 'lectura-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-5/readings').single);
      expect(mandado['kind'], 'km');
      expect(mandado['value'], 48900);
      expect(mandado['on'], DiaDeNegocio.hoy().enTexto);
    });

    testWidgets('agregar uno sugerido y renovar: la fecha nueva va después', (tester) async {
      await montar(tester, conServicio);
      await tocar(tester, 'activo-sugerido-Tarjeta de circulación');

      expect(find.text('¿Qué vence?'), findsOneWidget);
      tester.widget<CampoDeFecha>(find.byKey(const Key('vencimiento-dia'))).alElegir(_hoy.masDias(365));
      await tester.pumpAndSettle();
      await tocar(tester, 'vencimiento-guardar');

      final agregado = cuerpo(con('POST', '/assets/act-5/deadlines').single);
      expect(agregado['name'], 'Tarjeta de circulación');
      expect(agregado['dueOn'], _hoy.masDias(365).enTexto);

      await tocar(tester, 'menu-vencimiento-Seguro-vigente');
      await tocar(tester, 'accion-Renovar');
      expect(find.text('Renovar Seguro'), findsOneWidget);
      tester.widget<CampoDeFecha>(find.byKey(const Key('vencimiento-dia'))).alElegir(_hoy.masDias(10));
      await tester.pumpAndSettle();
      await tocar(tester, 'vencimiento-guardar');
      expect(con('POST', '/renew'), isEmpty);
      expect(find.textContaining('que es cuando vencía'), findsOneWidget);

      tester.widget<CampoDeFecha>(find.byKey(const Key('vencimiento-dia'))).alElegir(_hoy.masDias(387));
      await tester.pumpAndSettle();
      await tocar(tester, 'vencimiento-guardar');
      final renovado = cuerpo(con('POST', '/assets/act-5/deadlines/ven-1/renew').single);
      expect(renovado['dueOn'], _hoy.masDias(387).enTexto);
      expect(renovado['version'], 4);
    });

    testWidgets('cada acción con su permiso: sin cancelar no hay «Cancelar»', (tester) async {
      await montar(
        tester,
        (r) => conServicio(r, permisos: (crear: false, modificar: false, operar: true, archivar: false, cancelar: false)),
      );

      expect(find.byKey(const Key('activo-registrar-gasto')), findsOneWidget);
      await tocar(tester, 'menu-gasto-EGR-000231');
      expect(find.byKey(const Key('accion-Corregir')), findsOneWidget);
      expect(find.byKey(const Key('accion-Cancelar')), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      // SIN MODIFICAR NO SE CAMBIA EL PLAN NI LA FICHA.
      await tocar(tester, 'activo-mas');
      expect(find.byKey(const Key('activo-plan')), findsNothing);
      expect(find.byKey(const Key('activo-corregir')), findsNothing);
      expect(find.byKey(const Key('activo-agregar-vencimiento-menu')), findsOneWidget);
    });

    testWidgets('el plan de servicio manda lo que llegue primero', (tester) async {
      await montar(tester, conServicio);
      await delMenu(tester, 'activo-plan');

      await tocar(tester, 'plan-guardar');
      expect(find.text('No cambiaste nada.'), findsOneWidget);

      await escribir(tester, 'plan-serviceEveryKm', '10000');
      await escribir(tester, 'plan-serviceEveryMonths', '');
      await tocar(tester, 'plan-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-5/service-plan').single);
      expect(mandado, {'everyKm': 10000, 'everyHours': null, 'everyMonths': null, 'version': 4});
    });
  });

  // =========================================================================
  group('9B · por atender', () {
    Widget porAtender(ActivosRepositorioHttp r, {PermisosDeActivos permisos = _todo}) => PorAtenderWebScreen(
      repositorio: r,
      empresaId: empresaDePrueba,
      permisos: permisos,
      guardia: GuardiaDeSalida(),
      alAbrir: (id) => abiertos.add('abrir $id'),
      elegir: (_) async => ArchivoElegido(nombre: 'firmado.pdf', bytes: Uint8List.fromList([37, 80, 68, 70])),
    );

    testWidgets('cuántos, por clase, y la acción de cada renglón', (tester) async {
      await montar(tester, porAtender);

      expect(dentroDe('por-atender-vencido', '1'), findsOneWidget);
      expect(dentroDe('por-atender-resguardos', '1'), findsOneWidget);
      expect(find.text('Vencido hace 3 días'), findsOneWidget);
      expect(find.text('Faltan 300 km'), findsOneWidget);
      expect(find.text('Renovar'), findsOneWidget);
      expect(find.text('Registrar servicio'), findsOneWidget);
      expect(find.text('Subir firmado'), findsOneWidget);
      expect(find.text('Resolver'), findsOneWidget);

      await tocar(tester, 'por-atender-resguardo');
      expect(find.text('Renovar'), findsNothing);
      expect(find.text('Subir firmado'), findsOneWidget);

      // EL FIRMADO SE SUBE DESDE AQUÍ, Y SE VUELVE A LEER.
      await tocar(tester, 'por-atender-accion-2');
      expect(con('POST', '/asset-receipts/res-7/signed'), hasLength(1));
      expect(con('GET', '/assets/pending'), hasLength(2));

      await tocar(tester, 'por-atender-todo');
      await tocar(tester, 'por-atender-activo-0');
      expect(abiertos, ['abrir act-5']);
    });

    testWidgets('renovar desde aquí abre el cuadro del activo', (tester) async {
      await montar(tester, porAtender);
      await tocar(tester, 'por-atender-accion-0');

      expect(con('GET', '/assets/act-5'), hasLength(1));
      expect(find.text('Renovar Seguro'), findsOneWidget);
    });

    testWidgets('sin operar, cada renglón sólo se ve', (tester) async {
      await montar(tester, (r) => porAtender(r, permisos: sinPermisosDeActivos));

      expect(find.text('Renovar'), findsNothing);
      expect(find.text('Ver'), findsNWidgets(4));
    });
  });

  // =========================================================================
  group('9C · líneas', () {
    testWidgets('el expediente de una línea: su paquete, la próxima recarga y que sigue a su celular', (tester) async {
      await montar(tester, (r) => detalle(r, id: 'act-7'));

      expect(find.text('Línea 81 2345 6789'), findsOneWidget);
      expect(find.text('Telcel · prepago'), findsOneWidget);
      expect(find.textContaining('Va en el celular ACT-000041 Samsung A15, que trae Ana Ruiz'), findsOneWidget);
      expect(dentroDe('linea-paquete', '\$200.00'), findsOneWidget);
      expect(dentroDe('linea-paquete', 'cada 30 días'), findsOneWidget);
      expect(dentroDe('linea-proxima', 'en 4 días'), findsOneWidget);
      expect(find.byKey(const Key('linea-desde')), findsOneWidget);

      // SE REGISTRA SU RECARGA Y SE CAMBIA DE CELULAR; NO SE ENTREGA APARTE NI LLEVA PLAN DE SERVICIO.
      expect(dentroDe('activo-registrar-gasto', 'Registrar recarga'), findsOneWidget);
      expect(find.byKey(const Key('activo-cambiar-celular')), findsOneWidget);
      expect(find.byKey(const Key('activo-entregar')), findsNothing);
      expect(find.byKey(const Key('activo-capturar-lectura')), findsNothing);
    });

    testWidgets('sin operar no hay recarga ni cambio de celular', (tester) async {
      await montar(tester, (r) => detalle(r, id: 'act-7', permisos: sinPermisosDeActivos));

      expect(find.byKey(const Key('activo-registrar-gasto')), findsNothing);
      expect(find.byKey(const Key('activo-cambiar-celular')), findsNothing);
    });

    testWidgets('registrar la recarga: sólo recarga u otro, con el paquete ya puesto', (tester) async {
      await montar(tester, (r) => detalle(r, id: 'act-7'));
      await tocar(tester, 'activo-registrar-gasto');

      expect(find.byKey(const Key('gasto-clase-recarga')), findsOneWidget);
      expect(find.byKey(const Key('gasto-clase-otro')), findsOneWidget);
      expect(find.byKey(const Key('gasto-clase-servicio')), findsNothing);
      expect(find.byKey(const Key('gasto-clase-renta')), findsNothing);
      expect(find.byKey(const Key('gasto-lectura')), findsNothing);

      await elegir(tester, 'gasto-de-donde', 'cta-1');
      await tocar(tester, 'gasto-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-7/expenses').single);
      expect(mandado['kind'], 'recarga');
      expect(mandado['amountMinor'], 20000);
      expect(mandado['reading'], isNull);
    });

    testWidgets('cambiar de celular: dejarla sola manda el celular vacío', (tester) async {
      await montar(tester, (r) => detalle(r, id: 'act-7'));
      await tocar(tester, 'activo-cambiar-celular');

      expect(find.text('¿En qué celular va?'), findsOneWidget);
      expect(find.text('ACT-000042 · hoy en ACT-000041 Samsung A15'), findsOneWidget);

      // EL MISMO CELULAR NO ES UN CAMBIO.
      await elegir(tester, 'celular-elegir', 'act-6');
      await tocar(tester, 'celular-guardar');
      expect(con('POST', '/assets/act-7/phone'), isEmpty);
      expect(find.text('Ya va en ese celular: elige otro, o que vaya sola.'), findsOneWidget);

      await elegir(tester, 'celular-elegir', '');
      await tocar(tester, 'celular-guardar');

      final mandado = cuerpo(con('POST', '/assets/act-7/phone').single);
      expect(mandado['phoneId'], isNull);
      expect(mandado['version'], 4);
    });

    testWidgets('un celular dice qué líneas lleva', (tester) async {
      await montar(tester, (r) => detalle(r, id: 'act-6'));

      expect(dentroDe('activo-lineas', 'Su línea'), findsOneWidget);
      expect(find.textContaining('81 2345 6789'), findsWidgets);
    });

    testWidgets('dar de alta una línea en un celular: sin persona ni resguardo, queda con el celular', (tester) async {
      _conLineas = true;
      await montar(tester, (r) => lista(r));
      await tocar(tester, 'activos-nuevo');

      await elegir(tester, 'activo-tipo', 'tip-lin');
      expect(find.byKey(const Key('linea-numero')), findsOneWidget);
      expect(find.byKey(const Key('activo-placas')), findsNothing);

      await escribir(tester, 'activo-nombre', 'Línea de Ana');
      await escribir(tester, 'linea-numero', '81 23');
      await elegir(tester, 'linea-celular', 'act-6');
      await tocar(tester, 'activo-guardar');
      expect(con('POST', '/assets'), isEmpty);
      expect(find.text('Revisa el número: van de 7 a 15 dígitos.'), findsOneWidget);

      await escribir(tester, 'linea-numero', '81 2345 6789');
      await escribir(tester, 'linea-compania', 'Telcel');
      await escribir(tester, 'linea-paquete', '200');
      await escribir(tester, 'linea-cada-dias', '30');
      expect(find.text('con el celular'), findsOneWidget);
      await tocar(tester, 'activo-guardar');

      final mandado = cuerpo(con('POST', '/assets').single);
      expect(mandado['typeId'], 'tip-lin');
      expect(mandado.containsKey('holder'), isFalse);
      expect(mandado['line'], {
        'number': '81 2345 6789',
        'carrier': 'Telcel',
        'plan': 'prepago',
        'iccid': null,
        'packageMinor': 20000,
        'packageEveryDays': 30,
        'rentMinor': null,
        'cutDay': null,
        'phoneId': 'act-6',
      });
    });

    testWidgets('por atender: la recarga que toca se registra desde ahí', (tester) async {
      _conLineas = true;
      await montar(
        tester,
        (r) => PorAtenderWebScreen(
          repositorio: r,
          empresaId: empresaDePrueba,
          permisos: _todo,
          guardia: GuardiaDeSalida(),
          alAbrir: (id) => abiertos.add('abrir $id'),
          elegir: (_) async => null,
        ),
      );

      expect(find.textContaining('1 recarga'), findsOneWidget);
      await tester.tap(find.text('Registrar recarga'));
      await tester.pumpAndSettle();

      expect(con('GET', '/assets/act-7'), hasLength(1));
      expect(find.text('¿Qué se gastó?'), findsOneWidget);
      expect(find.byKey(const Key('gasto-clase-recarga')), findsOneWidget);
    });
  });

  // =========================================================================
  group('los tipos', () {
    Widget tipos(ActivosRepositorioHttp r, {bool puede = true}) => TiposDeActivoWebScreen(
      repositorio: r,
      empresaId: empresaDePrueba,
      puedeModificar: puede,
      guardia: GuardiaDeSalida(),
    );

    testWidgets('la lista, el elegido, el texto del resguardo y los archivados aparte', (tester) async {
      await montar(tester, (r) => tipos(r));

      expect(find.byKey(const Key('tipos-tip-veh')), findsOneWidget);
      expect(find.byKey(const Key('tipos-tip-com')), findsOneWidget);
      expect(find.byKey(const Key('tipo-nombre')), findsOneWidget);
      expect(find.text('Recibo en buen estado los bienes…'), findsOneWidget);

      await tocar(tester, 'tipos-archivados');
      expect(con('GET', '/assets/types').last.url.queryParameters['status'], 'archivados');
      expect(find.byKey(const Key('tipos-tip-rad')), findsOneWidget);
      expect(find.byKey(const Key('tipos-tip-veh')), findsNothing);
      expect(find.text('Reactivar tipo'), findsOneWidget);
    });

    testWidgets('crear uno manda lo que pide', (tester) async {
      await montar(tester, (r) => tipos(r));
      await tocar(tester, 'tipos-nuevo');

      await escribir(tester, 'tipo-nombre', 'Herramienta');
      await elegir(tester, 'tipo-familia', 'herramienta');
      await tocar(tester, 'tipo-agregar-campo');
      await escribirEnClave(tester, const Key('tipo-campo-0'), 'Voltaje');
      await tester.pumpAndSettle();
      await tocar(tester, 'tipo-resguardo-no');
      await tocar(tester, 'tipo-guardar');

      final mandado = cuerpo(con('POST', '/assets/types').single);
      expect(mandado['name'], 'Herramienta');
      expect(mandado['family'], 'herramienta');
      expect(mandado['requiresReceipt'], isFalse);
      expect(mandado['noticeDays'], 30);
      expect(mandado['customFields'], [
        {'label': 'Voltaje', 'kind': 'texto'},
      ]);
      // 9B: UNA HERRAMIENTA NO LLEVA KM; VACÍO ES SIN SERVICIO.
      expect(mandado['serviceEveryKm'], isNull);
      expect(mandado['serviceEveryMonths'], isNull);
      expect(mandado['suggestedDeadlines'], isEmpty);
    });

    testWidgets('9B: cada cuánto toca servicio y lo que suele vencerle', (tester) async {
      await montar(tester, (r) => tipos(r));
      await tocar(tester, 'tipos-tip-veh');

      await escribir(tester, 'tipo-serviceEveryKm', '5000');
      await escribir(tester, 'tipo-serviceEveryMonths', '6');
      await escribir(tester, 'tipo-sugeridos', 'Seguro, Verificación, seguro');
      await tocar(tester, 'tipo-guardar');
      expect(con('POST', '/assets/types/tip-veh/correct'), isEmpty);
      expect(find.text('Hay uno repetido.'), findsOneWidget);

      await escribir(tester, 'tipo-sugeridos', 'Seguro, Verificación');
      await tocar(tester, 'tipo-guardar');

      final mandado = cuerpo(con('POST', '/assets/types/tip-veh/correct').single);
      expect(mandado['serviceEveryKm'], 5000);
      expect(mandado['serviceEveryHours'], isNull);
      expect(mandado['serviceEveryMonths'], 6);
      expect(mandado['suggestedDeadlines'], ['Seguro', 'Verificación']);
    });

    testWidgets('sin permiso no se cambia nada', (tester) async {
      await montar(tester, (r) => tipos(r, puede: false));

      expect(find.byKey(const Key('tipos-nuevo')), findsNothing);
      expect(find.byKey(const Key('tipo-guardar')), findsNothing);
      expect(find.byKey(const Key('tipo-archivar')), findsNothing);
    });
  });

  // =========================================================================
  group('lo que se lee', () {
    test('un activo con baja y venta', () {
      final d = DetalleDeActivo.deJson(_detalleEnJson(id: 'act-9', deBaja: true));

      expect(d.estaDeBaja, isTrue);
      expect(d.donde, isNull);
      expect(d.baja!.motivo, MotivoDeBaja.vendido);
      expect(d.baja!.venta!.importeMenores, 1500000);
      expect(d.tipo.loQuePide, contains('Placas'));
      expect(d.valoresPropios['cp-color'], 'Blanca');
      // SIN LO DE 9B, VACÍO: NO TRUENA.
      expect(d.servicio.plan.lleva, isFalse);
      expect(d.gastos, isEmpty);
    });

    test('9B: el servicio, los gastos, las lecturas y lo que vence', () {
      final d = DetalleDeActivo.deJson(_detalleEnJson(id: 'act-5', servicio: true));

      expect(d.servicio.plan.enTexto, 'cada 5,000 km o 6 meses');
      expect(d.servicio.ultimoKm!.enTexto, '48,210 km');
      expect(d.servicio.proximo!.loQueFalta, 'faltan 5,000 km · faltan 170 días');
      expect(d.gastos.first.lectura!.valor, 48210);
      expect(d.gastos.last.vigente, isFalse);
      expect(d.lecturas.where((l) => l.vigente), hasLength(1));
      expect(d.vencimientosVigentes.map((v) => v.nombre), ['Seguro', 'Verificación']);
      expect(d.claseDeLectura, ClaseDeLectura.km);
      expect(d.tipo.sugeridos, contains('Tarjeta de circulación'));
    });

    test('9B: los números, los meses y cuánto falta', () {
      expect(numeroConComas(1234567), '1,234,567');
      expect(numeroConComas(-300), '-300');
      expect(masMeses(const DiaDeNegocio(2026, 8, 31), 6), const DiaDeNegocio(2027, 2, 28));
      expect(masMeses(const DiaDeNegocio(2026, 12, 10), 1), const DiaDeNegocio(2027, 1, 10));

      final p = PorAtender.deJson(_pendientesEnJson());
      expect(p.renglones.map((r) => r.cuanto), ['Vencido hace 3 días', 'Faltan 300 km', '', '']);
      expect(p.vencidos, 1);
    });

    test('9B: motivo sólo en lo que se corrige o se cancela, y el año cuando no es éste', () {
      SucesoDeActivo de(String clase) => SucesoDeActivo.deJson({'kind': clase, 'reason': 'x'});
      expect(['vencimiento', 'gasto', 'lectura', 'documento', 'vencimiento_renovado'].map((c) => de(c).rotuloDelMotivo).toSet(), {'Nota'});
      expect(['baja', 'gasto_corregido', 'gasto_cancelado', 'lectura_cancelada'].map((c) => de(c).rotuloDelMotivo).toSet(), {'Motivo'});

      final hoy = DiaDeNegocio.hoy();
      expect(diaDeActivo(hoy), isNot(contains('/${hoy.anio}')));
      expect(diaDeActivo(DiaDeNegocio(hoy.anio + 1, 1, 8)), endsWith('8/ene/${hoy.anio + 1}'));
    });

    test('9C: la línea, el celular, lo que se les gasta y lo que se manda al dar de baja', () {
      final l = DetalleDeActivo.deJson(_lineaEnJson());
      expect(l.linea!.debajo, 'Telcel · prepago');
      expect(l.linea!.celular!.folio, 'ACT-000041');
      expect(l.linea!.proximo!.cuanto, 'en 4 días');
      expect(l.clasesDeGasto, [ClaseDeGasto.recarga, ClaseDeGasto.otro]);
      expect(SucesoDeActivo.deJson({'kind': 'celular'}).queFue, 'Se cambió de celular');

      final c = DetalleDeActivo.deJson(_celularEnJson());
      expect(c.linea, isNull);
      expect(c.lineas.single.numero, '81 2345 6789');
      expect(c.clasesDeGasto, isNot(contains(ClaseDeGasto.recarga)));
      expect(c.clasesDeGasto, isNot(contains(ClaseDeGasto.renta)));

      final renta = ProximoPagoDeLinea.deJson({'kind': 'renta', 'on': '2026-12-01', 'daysLeft': -2, 'due': true, 'overdue': true});
      expect(renta.cuanto, 'se pasó por 2 días');
      expect(PorAtender.deJson({..._pendientesEnJson(), 'soonRecharges': 2}).prontoRecargas, 2);

      // DE PLAN NO MANDA EL PAQUETE; DE PREPAGO NO MANDA LA RENTA.
      const dePlan = LineaPorGuardar(numero: ' 81 2345 6789 ', plan: PlanDeLinea.plan, paqueteMenores: 20000, rentaMenores: 35000, diaDeCorte: 5);
      expect(dePlan.enJson['number'], '81 2345 6789');
      expect(dePlan.enJson['packageMinor'], isNull);
      expect(dePlan.enJson['rentMinor'], 35000);
      expect(dePlan.enJson['cutDay'], 5);

      // CADA DECISIÓN MANDA SÓLO LO SUYO.
      const devolvio = BienEnLaBaja(
        activoId: 'a',
        quePasa: QuePasaConElBien.devolvio,
        donde: DondeEsta.sucursal,
        sucursalId: 'suc-1',
        servicioId: 'ser-1',
        lugar: 'x',
        condicion: CondicionDeActivo.buena,
      );
      expect(devolvio.enJson, {
        'assetId': 'a',
        'action': 'devolvio',
        'kind': 'sucursal',
        'branchId': 'suc-1',
        'serviceId': null,
        'place': null,
        'condition': 'buena',
      });
      const pasa = BienEnLaBaja(activoId: 'b', quePasa: QuePasaConElBien.pasa, empleadoId: 'emp-beto', sucursalId: 'suc-1');
      expect(pasa.enJson, {'assetId': 'b', 'action': 'pasa', 'employeeId': 'emp-beto', 'condition': null});
      const perdido = BienEnLaBaja(
        activoId: 'c',
        quePasa: QuePasaConElBien.perdido,
        quePaso: '  Se lo robaron  ',
        motivo: MotivoDeBaja.robado,
        cobroMenores: 150000,
      );
      expect(perdido.enJson, {
        'assetId': 'c',
        'action': 'perdido',
        'reason': 'Se lo robaron',
        'disposalReason': 'robado',
        'chargeMinor': 150000,
      });
    });
  });
}

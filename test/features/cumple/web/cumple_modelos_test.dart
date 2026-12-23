import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/features/cumple/web/modelos/cumple.dart';

/// CU-3 · Lo que la web lee del servidor de Cumple, con los nombres que el servidor usa.
void main() {
  test('una invitación trae sus estados, su estado y cuándo vence', () {
    final i = InvitacionDeProveedor.deJson({
      'id': 'inv-1',
      'legalName': 'Limpieza Demo SA de CV',
      'rfc': 'LDE010101AB1',
      'serviceDescription': 'Limpieza',
      'email': 'facturacion@demo.mx',
      'state': 'pending',
      'invitedByName': 'Ana Demo',
      'createdAt': '2026-12-23T10:00:00-06:00',
      'expiresAt': '2026-12-30T10:00:00-06:00',
      'lastSentAt': '2026-12-23T10:00:00-06:00',
      'states': ['CMX', 'MEX'],
    });

    expect(i.estado, EstadoDeInvitacion.porAceptar);
    expect(i.estados, ['CMX', 'MEX']);
    expect(i.vence, isNotNull);
  });

  test('un estado que la web no conoce no revienta la lista', () {
    expect(EstadoDeInvitacion.de('algo-nuevo'), isA<EstadoDeInvitacion>());
  });

  test('la liga dice si está vigente y si el proveedor puede actuar', () {
    final l = LigaDeCumple.deJson({
      'id': 'liga-1',
      'clientCompanyName': 'Cliente Demo',
      'supplierName': 'Limpieza Demo',
      'serviceDescription': 'Limpieza',
      'status': 'active',
      'since': '2026-12-23T10:00:00-06:00',
      'supplierCanAct': false,
    });

    expect(l.vigente, isTrue);
    expect(l.proveedorPuedeActuar, isFalse);
  });

  test('los 32 estados, con la Ciudad y el Estado de México primero', () {
    expect(estadosDeMexico.length, 32);
    expect(estadosDeMexico.take(2).map((e) => e.$1), ['CMX', 'MEX']);
    expect(estadosDeMexico.map((e) => e.$1).toSet().length, 32);
  });
}

// M4-B · LA FRASE DE UN CONTRATO POR ATENDER, que enseñan la campana y la lista.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato_por_atender.dart';
import 'package:riseg_one/features/comercial/web/presentation/contratos_por_atender_web_screen.dart';
import 'package:riseg_one/features/comercial/web/presentation/que_pasa_con_el_contrato.dart';

void main() {
  final hoy = DiaDeNegocio.deTexto('2026-12-15')!;

  ContratoPorAtender uno(
    String motivo,
    String fecha, {
    String estatus = 'active',
    int servicios = 1,
    int sinContrato = 0,
  }) => ContratoPorAtender.deJson({
    'contract': {
      'id': 'c1',
      'clientId': 'k1',
      'code': 'CTR-000001',
      'title': 'Vigilancia',
      'status': estatus,
      'temporalCondition': 'in_force',
      'updatedAt': '2026-01-01T12:00:00Z',
    },
    'clientName': 'Plaza',
    'serviceCount': servicios,
    'uncoveredServiceCount': sinContrato,
    'reason': motivo,
    'reasonDate': fecha,
  });

  void dice(ContratoPorAtender c, String texto, RisegStatusTone tono) {
    final aviso = quePasaConElContrato(c, hoy: hoy);

    expect(aviso.texto, texto);
    expect(aviso.tono, tono);
  }

  test('el plazo para avisar', () {
    dice(
      uno('notice_missed', '2026-12-10'),
      'Se pasó la fecha para avisar: era el 10/dic/2026',
      RisegStatusTone.error,
    );
    dice(
      uno('notice_due', '2026-12-21'),
      'Quedan 6 días para avisar, hasta el 21/dic/2026',
      RisegStatusTone.warning,
    );
    dice(
      uno('notice_due', '2026-12-16'),
      'Queda 1 día para avisar, hasta el 16/dic/2026',
      RisegStatusTone.warning,
    );
    dice(
      uno('notice_due', '2026-12-15'),
      'Hoy es el último día para avisar',
      RisegStatusTone.warning,
    );
  });

  test('el vencimiento: ámbar desde 15 días, gris antes', () {
    dice(uno('expiring', '2026-12-15'), 'Vence hoy', RisegStatusTone.warning);
    dice(
      uno('expiring', '2026-12-30'),
      'Vence en 15 días, el 30/dic/2026',
      RisegStatusTone.warning,
    );
    dice(
      uno('expiring', '2026-12-31'),
      'Vence en 16 días, el 31/dic/2026',
      RisegStatusTone.neutral,
    );
  });

  test('sin contrato vigente: venció o terminó, y cuántos siguen', () {
    const ambar = RisegStatusTone.warning;

    dice(
      uno('without_contract', '2026-11-30', sinContrato: 1),
      'Venció el 30/nov/2026 y su servicio sigue activo',
      ambar,
    );
    dice(
      uno('without_contract', '2026-11-30', servicios: 3, sinContrato: 3),
      'Venció el 30/nov/2026 y sus servicios siguen activos',
      ambar,
    );
    dice(
      uno(
        'without_contract',
        '2026-11-30',
        estatus: 'terminated',
        servicios: 3,
        sinContrato: 1,
      ),
      'Terminó el 30/nov/2026 y 1 de sus servicios sigue activo',
      ambar,
    );
  });

  test('un motivo que esta versión no conoce se ve en «Todos» y no revienta', () {
    final raro = uno('otro', '2026-12-20');

    dice(raro, 'Revisa este contrato: 20/dic/2026', RisegStatusTone.neutral);
    expect(GrupoPorAtender.todos.incluye(raro), isTrue);
    expect(GrupoPorAtender.vencidos.incluye(raro), isFalse);
  });

  test('«Avisar al cliente» junta el que se acerca y el que ya se pasó', () {
    expect(
      GrupoPorAtender.avisar.incluye(uno('notice_missed', '2026-12-10')),
      isTrue,
    );
    expect(
      GrupoPorAtender.avisar.incluye(uno('notice_due', '2026-12-21')),
      isTrue,
    );
    expect(
      GrupoPorAtender.avisar.incluye(uno('expiring', '2026-12-21')),
      isFalse,
    );
  });
}

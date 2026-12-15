// QUIÉN CUBRE CADA SERVICIO Y CON QUIÉN SE ENCIMARÍA EL CONTRATO NUEVO — C7-1, paso 2
//
// La frontera es la de la base (`contract_service_sin_solape`, 0070): tramos inclusivos,
// consecutivos sí, el borrador y el cancelado antes de empezar no ocupan nada.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/presentation/cobertura_del_asistente.dart';

void main() {
  const servicio = 's1';
  const hoy = DiaDeNegocio(2026, 12, 14);

  Contrato contrato(
    String codigo, {
    String status = 'active',
    String? inicio = '2026-01-01',
    String? fin,
    String? terminado,
  }) => Contrato.deJson({
    'id': 'id-$codigo',
    'clientId': 'c1',
    'code': codigo,
    'title': codigo,
    'status': status,
    'temporalCondition': 'in_force',
    'startsOn': inicio,
    'endsOn': fin,
    'terminatedOn': terminado,
    'effectiveEndDate': terminado ?? fin,
    'updatedAt': '2026-01-01T00:00:00Z',
  });

  CoberturaDeServicios cubre(List<Contrato> contratos) =>
      CoberturaDeServicios({servicio: contratos}, completa: true);

  test('el borrador y el cancelado antes de empezar no ocupan nada', () {
    expect(tramoQueOcupa(contrato('B', status: 'draft')), isNull);
    expect(
      tramoQueOcupa(
        contrato('C', status: 'terminated', inicio: '2027-01-01', terminado: '2026-12-31'),
      ),
      isNull,
    );
    expect(tramoQueOcupa(contrato('S', inicio: null)), isNull);
  });

  test('consecutivos no se enciman; un día compartido sí', () {
    final anterior = cubre([contrato('A', fin: '2026-12-31')]);

    expect(
      anterior.conQuienSeEncima(servicio, inicio: const DiaDeNegocio(2027, 1, 1), fin: null),
      isNull,
    );
    expect(
      anterior
          .conQuienSeEncima(servicio, inicio: const DiaDeNegocio(2026, 12, 31), fin: null)
          ?.codigo,
      'A',
    );
  });

  test('sin término se encima con todo lo que venga después', () {
    final abierto = cubre([contrato('A')]);

    expect(
      abierto
          .conQuienSeEncima(
            servicio,
            inicio: const DiaDeNegocio(2030, 1, 1),
            fin: const DiaDeNegocio(2030, 12, 31),
          )
          ?.codigo,
      'A',
    );
  });

  test('un contrato nuevo que acaba antes de que empiece el otro no se encima', () {
    final futuro = cubre([contrato('F', inicio: '2027-06-01')]);

    expect(
      futuro.conQuienSeEncima(
        servicio,
        inicio: const DiaDeNegocio(2027, 1, 1),
        fin: const DiaDeNegocio(2027, 5, 31),
      ),
      isNull,
    );
  });

  test('sin primer día no se puede saber, y no se inventa', () {
    expect(
      cubre([contrato('A')]).conQuienSeEncima(servicio, inicio: null, fin: null),
      isNull,
    );
  });

  test('quién cubre hoy y quién cubrirá', () {
    final cobertura = cubre([
      contrato('VIEJO', fin: '2025-12-31', inicio: '2025-01-01'),
      contrato('HOY', fin: '2026-12-31'),
      contrato('LUEGO', inicio: '2027-01-01'),
    ]);

    expect(cobertura.quienLoCubreHoy(servicio, hoy)?.codigo, 'HOY');
    expect(cobertura.quienLoCubrira(servicio, hoy)?.codigo, 'LUEGO');
    expect(cobertura.quienLoCubreHoy('otro', hoy), isNull);
  });

  test('un contrato terminado con fecha futura todavía cubre hoy', () {
    final cobertura = cubre([
      contrato('T', status: 'terminated', terminado: '2026-12-20'),
    ]);

    expect(cobertura.quienLoCubreHoy(servicio, hoy)?.codigo, 'T');
  });
}

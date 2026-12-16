// CÓMO SE COBRA UN SERVICIO: QUÉ FALTA Y QUÉ VIAJA, sin pintar nada — Cobranza F1
//
//  1. **nada se propone**: en blanco faltan todas las decisiones, incluida «Nada» en los
//     descuentos;
//  2. cada campo se llama como lo llama el servidor, para que un rechazo suyo se pinte ahí;
//  3. copiar y corregir no se llevan cambios del original.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/modelos/cobro.dart';
import 'package:riseg_one/features/comercial/web/presentation/captura_del_cobro.dart';
import 'package:riseg_one/features/comercial/web/presentation/cobro_de_servicio_nuevo.dart';

import 'cobro_de_prueba.dart';

void main() {
  final enero = DiaDeNegocio.deTexto('2026-01-01')!;

  VigenciaDeCobro vigencia([Map<String, Object?> cambios = const {}]) =>
      VigenciaDeCobro.deJson(vigenciaEnJson(cambios: cambios));

  test('🚫 en blanco NADA está propuesto: faltan todas las decisiones', () {
    expect(CapturaDeCobro().loQueFalta().keys, {
      'documentType',
      'grouping',
      'periodStartDay',
      'stage-0',
      'stage-1',
      'discounts',
      'startsOn',
    });
  });

  test('una factura pide razón social, uso de CFDI y método; un recibo no', () {
    final c = capturaCompleta()..elegirDocumento(DocumentoDeCobro.factura);

    expect(c.loQueFalta().keys, {'fiscalEntityId', 'cfdiUse', 'paymentMethod'});

    // AL PASAR A RECIBO EL USO SE QUITA: el servidor rechaza un recibo que lo lleve.
    c
      ..usoDeCfdi = 'G03'
      ..elegirDocumento(DocumentoDeCobro.recibo);
    expect(c.loQueFalta(), isEmpty);
    expect(c.aEnviar().aJson()['paymentMethod'], MetodoDePago.noAplica.codigo);
    expect(c.aEnviar().aJson()['cfdiUse'], isNull);
  });

  test('el uso de CFDI guardado vuelve al corregir y viaja con su clave', () {
    final c = CapturaDeCobro.deVigencia(
      VigenciaDeCobro.deJson(facturaEnJson()),
      desde: enero,
    );

    expect(c.loQueFalta(), isEmpty);
    expect(c.copia(desde: enero).aEnviar().aJson()['cfdiUse'], 'G03');
  });

  test('🔑 el ejemplo se puede pedir con renglones sin llenar', () {
    final c = capturaCompleta();
    final [emision, pago] = c.etapas;
    emision.forma = null;

    // AL QUE LE FALTA ALGO NO SE LE ENSEÑA FECHA, ni al que cuenta desde él.
    expect((emision.tieneFecha(), pago.tieneFecha()), (false, true));
    pago
      ..forma = FormaDeFecha.diasDespues
      ..dias = 7
      ..habiles = true
      ..desde = emision;
    expect(pago.tieneFecha(), isFalse);

    // Y LOS DOS VIAJAN COMPLETOS: sin eso el servidor no calcula ninguno.
    for (final etapa in c.etapasDeEjemplo()) {
      expect(etapa['ruleKind'], ReglaDeFecha.diasNaturales.codigo);
      expect(etapa['offsetDays'], 0);
    }

    // DOS PASOS QUE SE SEÑALAN UNO AL OTRO no se quedan dando vueltas.
    emision
      ..forma = FormaDeFecha.diasDespues
      ..dias = 1
      ..habiles = false
      ..desde = pago;
    expect(emision.tieneFecha(), isFalse);
  });

  test('el complemento de pago existe con PPD y sólo con PPD', () {
    final c = capturaCompleta()
      ..elegirDocumento(DocumentoDeCobro.factura)
      ..razonSocialId = 'r1'
      ..metodo = MetodoDePago.ppd;

    expect(c.aEnviar().aJson()['requiresComplement'], isTrue);

    c.metodo = MetodoDePago.pue;
    expect(c.aEnviar().aJson()['requiresComplement'], isFalse);
  });

  test('por día y por hora van juntos; «Nada» y el monto fijo, solos', () {
    final c = capturaCompleta()
      ..pulsarDescuento(TipoDeDescuento.porDia)
      ..pulsarDescuento(TipoDeDescuento.porHora);

    expect(c.descuentos, {TipoDeDescuento.porDia, TipoDeDescuento.porHora});
    // POR HORA PIDE LA TOLERANCIA, y cero es una respuesta.
    expect(c.loQueFalta().keys, {'discounts'});
    c.toleranciaMinutos = 0;
    expect(c.loQueFalta(), isEmpty);

    c.pulsarDescuento(TipoDeDescuento.montoFijo);
    expect(c.descuentos, {TipoDeDescuento.montoFijo});
    expect(c.loQueFalta()['discounts'], contains('Falta el monto'));

    c.pulsarDescuento(null);
    expect(c.descuentos, isEmpty);
    expect(c.loQueFalta(), isEmpty);
  });

  group('los pasos', () {
    test('uno agregado va antes del pago, y sin nombre ni fecha no pasa', () {
      final c = capturaCompleta()..agregarPaso();

      expect([for (final e in c.etapas) e.sistema], [pasoDeEmision, null, pasoDePago]);
      expect(c.loQueFalta()['stage-1'], 'Ponle nombre a este paso.');
    });

    test('🔑 al moverlos, «después de» sigue señalando al MISMO paso', () {
      final c = capturaCompleta();
      c.agregarPaso();
      final [emite, revision, pago] = [...c.etapas];

      revision
        ..nombre = 'Revisión'
        ..forma = FormaDeFecha.diaFijo
        ..diaDelMes = 5
        ..mes = MesDeLaRegla.siguiente;
      pago
        ..forma = FormaDeFecha.diasDespues
        ..dias = 10
        ..habiles = true
        ..desde = revision;

      c.moverPaso(revision, -1);
      expect(c.etapas, [revision, emite, pago]);

      final enviado = (c.aEnviar().aJson()['stages']! as List).last as Map;
      expect(enviado['reference'], 0);
      expect(enviado['ruleKind'], ReglaDeFecha.diasHabiles.codigo);
      // LO QUE SU REGLA NO USA NO VIAJA: el servidor rechaza lo que sobra.
      expect(enviado['dayOfMonth'], isNull);
      expect(enviado['monthRelative'], isNull);

      // Y SI ESE PASO SE QUITA, el que contaba desde él vuelve a preguntar.
      c.quitarPaso(revision);
      expect(c.loQueFalta().values, ['Falta después de qué.']);
    });

    test('cero días hábiles no es una fecha; cero naturales es el mismo día', () {
      final c = capturaCompleta();
      c.etapas.last
        ..forma = FormaDeFecha.diasDespues
        ..dias = 0
        ..habiles = true
        ..desdeElCierre = true;

      expect(c.loQueFalta()['stage-1'], 'En días hábiles, el mínimo es 1.');
      c.etapas.last.habiles = false;
      expect(c.loQueFalta(), isEmpty);
    });
  });

  group('copiar', () {
    test('mover la copia no toca el original, ni al revés', () {
      final original = capturaCompleta();
      final copia = original.copia(desde: enero);

      copia.etapas.last.diaDelMes = 20;
      copia.ponerCorreo('pagos@cliente.mx', puesto: true);

      expect(original.etapas.last.diaDelMes, 10);
      expect(original.correos, isEmpty);
      expect(copia.huella, isNot(original.huella));
    });

    test('a otro servicio va con SU fecha y sin las observaciones del primero', () {
      final modelo = ModeloDeCobro.deVigencia(
        'Deportivo',
        vigencia({'notes': 'Preguntar por Lupita'}),
      );
      final julio = DiaDeNegocio.deTexto('2026-07-01')!;
      final copia = modelo.cobro.para(julio);

      expect(modelo.revisar, isFalse);
      expect(copia.captura.desde, julio);
      expect(copia.captura.observaciones, isNull);
    });

    test('🚫 lo archivado no se copia, y obliga a revisar', () {
      final modelo = ModeloDeCobro.deVigencia(
        'Deportivo',
        vigencia({
          'documentType': DocumentoDeCobro.factura.codigo,
          'paymentMethod': MetodoDePago.pue.codigo,
          'fiscalEntity': {'id': 'r1', 'name': 'Deportivo SA', 'archived': true},
        }),
      );

      expect(modelo.revisar, isTrue);
      expect(modelo.cobro.captura.razonSocialId, isNull);
    });
  });

  test('un correo repetido con otras mayúsculas no se agrega dos veces', () {
    final c = CapturaDeCobro()
      ..ponerCorreo('pagos@cliente.mx', puesto: true)
      ..ponerCorreo(' Pagos@Cliente.mx ', puesto: true);

    expect(c.correos, ['Pagos@Cliente.mx']);
    expect(CapturaDeCobro.esCorreo('pagos@cliente'), isFalse);
  });
}

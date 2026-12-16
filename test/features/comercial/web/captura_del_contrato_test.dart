// LAS REGLAS DEL ASISTENTE DE CONTRATO — C7-1, sin pantalla.
//
// 🔑 **POR QUÉ SIN PANTALLA.** Lo que estas pruebas miden decide si «Siguiente» y los dos
// botones de guardar se encienden. Medirlo pintando el asistente obligaría a montar cuatro
// pasos para afirmar una condición, y entonces cada regla costaría un `pumpAndSettle`.
//
// 🚫 **Y LA REGLA QUE EL DUEÑO AÑADIÓ AL APROBAR EL PASO 3 (11-dic-2026) VIVE AQUÍ:** con un
// turno que se captura por rejilla semanal, **el horario es obligatorio** — no un detalle
// detrás de «Más…»—. Un día marcado y vacío **no se puede guardar**.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/modelos/condicion_comercial.dart';
import 'package:riseg_one/features/comercial/web/presentation/captura_del_cobro.dart';
import 'package:riseg_one/features/comercial/web/presentation/captura_del_contrato.dart';

import 'cobro_de_prueba.dart';

void main() {
  const hoy = DiaDeNegocio(2026, 12, 11);

  /// Un turno de **duración fija**, que se captura con una sola hora: el 12 × 12 de H4.
  ModalidadDeTurno docePorDoce() => ModalidadDeTurno.deJson({
    'id': '0193f0aa-0000-7000-8000-00000000bb12',
    'code': '12X12',
    'name': '12 × 12',
    'requiresPeriod': false,
    'scheduleStyle': 'hora_de_cambio',
    'shiftMinutes': 720,
    'status': 'activa',
  });

  /// Un turno **sin duración que derivar**: el «Personalizado» del dueño. Lo que lo define
  /// **no es su nombre** —una fila de catálogo se puede renombrar— sino que su horario se
  /// captura por rejilla.
  ModalidadDeTurno personalizado() => ModalidadDeTurno.deJson({
    'id': '0193f0aa-0000-7000-8000-00000000bbff',
    'code': 'PERSONALIZADO',
    'name': 'Personalizado',
    'requiresPeriod': false,
    'scheduleStyle': 'semanal_vacia',
    'shiftMinutes': null,
    'status': 'activa',
  });

  CapturaDeLinea unaLineaDePersonal({ModalidadDeTurno? turno}) =>
      CapturaDeLinea(nombre: 'Guardia de acceso')
        ..puestoId = '0193f0aa-0000-7000-8000-00000000aaaa'
        ..turno = turno
        ..cantidad = 4
        ..precioMenores = 1500000;

  CapturaDelContrato conUnaLinea(CapturaDeLinea linea) {
    final captura = CapturaDelContrato(hoy: hoy)
      ..titulo = 'Vigilancia intramuros 2027'
      ..inicio = const DiaDeNegocio(2027, 1, 1);

    captura.servicios.add(
      CapturaDeServicio.existente(
        servicioId: '0193f0aa-0000-7000-8000-000000000001',
        etiqueta: 'SRV-000014 · Deportivo Las Lomas',
      )..lineas.add(linea),
    );

    return captura;
  }

  // =========================================================================
  // 1 · El paso 1
  // =========================================================================

  group('el contrato', () {
    test('🔑 sólo el TÍTULO bloquea guardar; la firma y el inicio bloquean ACTIVAR', () {
      final captura = CapturaDelContrato(hoy: hoy);

      expect(captura.faltaEnElContrato(), ['Falta el título del contrato.']);

      captura.titulo = 'Vigilancia intramuros 2027';

      // ✅ CON EL TÍTULO YA SE PUEDE GUARDAR UN BORRADOR, aunque no haya ni una fecha.
      //
      // ⚠️ **Y no es laxitud: es lo que el servidor exige.** Pedir la firma aquí impediría
      // capturar un contrato que todavía no está firmado, que es un caso real — la firma y
      // el inicio los exige **al activar**.
      expect(captura.faltaEnElContrato(), isEmpty);
      expect(captura.puedeGuardar, isTrue);

      // 🚫 Y ACTIVAR PIDE LAS DOS, con su frase: ofrecer el botón sin ellas mandaría a
      // recibir un 409 del servidor.
      expect(captura.puedeActivar, isFalse);
      expect(captura.faltaParaActivar(), hasLength(2));
      expect(captura.faltaParaActivar().first, contains('firma'));

      captura
        ..firma = const DiaDeNegocio(2026, 12, 15)
        ..inicio = const DiaDeNegocio(2027, 1, 1);

      expect(captura.puedeActivar, isTrue);
    });

    test('un fin anterior al inicio se dice antes de mandarlo', () {
      final captura = CapturaDelContrato(hoy: hoy)
        ..titulo = 'Vigilancia'
        ..inicio = const DiaDeNegocio(2027, 1, 1)
        ..fin = const DiaDeNegocio(2026, 12, 31);

      expect(captura.faltaEnElContrato().single, contains('anterior a la de inicio'));
    });
  });

  // =========================================================================
  // 2 · Cero servicios
  // =========================================================================

  test('🚫 CERO SERVICIOS NO BLOQUEA, y se puede decir que no cubre nada', () {
    // **Decisión del dueño del 11-dic-2026:** se permite, y el paso 4 **avisa sin
    // bloquear** —«no cobrará nada hasta que lo vincules»—. Un contrato cuya cobertura se
    // captura después es lo que el alta suelta ya permite.
    final captura = CapturaDelContrato(hoy: hoy)..titulo = 'Sin cobertura todavía';

    expect(captura.noCubreNada, isTrue);
    expect(captura.puedeGuardar, isTrue);
    expect(captura.aServicios(), isEmpty);
  });

  // =========================================================================
  // 3 · Las líneas
  // =========================================================================

  group('una línea de personal', () {
    test('sin puesto y sin turno dice que faltan los dos', () {
      final linea = CapturaDeLinea(nombre: 'Guardia de acceso')
        ..cantidad = 4
        ..precioMenores = 1500000;

      expect(linea.loQueFalta(), hasLength(2));
      expect(linea.loQueFalta()[0], contains('puesto'));
      expect(linea.loQueFalta()[1], contains('turno'));

      // 🔑 **Y NOMBRA LA LÍNEA**, no dice «una línea»: con cinco líneas en la rejilla, un
      // mensaje genérico no señala cuál.
      expect(linea.loQueFalta()[0], contains('«Guardia de acceso»'));
    });

    test('con un turno de hora de cambio pide LA HORA y no la rejilla', () {
      final linea = unaLineaDePersonal(turno: docePorDoce());

      expect(linea.pideHoraDeEntrada, isTrue);
      expect(linea.pideHorarioSemanal, isFalse);
      expect(linea.loQueFalta().single, contains('hora de entrada'));

      linea.entradaMinuto = 420;
      expect(linea.lista, isTrue);
    });

    // 🚫 **EL DEFECTO QUE ESTAS TRES ENCONTRARON (14-dic-2026).** El modelo mandaba
    // `periodo: null` y la hora tal como se escribió. Con un 12 × 12 de verdad —que **sí**
    // pide periodo, al contrario que el `docePorDoce()` de arriba— el alta entera se
    // rechazaba, y las 21:00 viajaban como si fueran la entrada del turno de día.
    ModalidadDeTurno conDosPlazas() => ModalidadDeTurno.deJson({
      'id': '0193f0aa-0000-7000-8000-00000000bb13',
      'code': '12X12_CORRIDO',
      'name': '12 × 12 corrido',
      'requiresPeriod': true,
      'scheduleStyle': 'hora_de_cambio',
      'shiftMinutes': 720,
      'status': 'activa',
    });

    Map<String, Object?> condicionDe(CapturaDeLinea linea) =>
        linea.aLinea(inicio: const DiaDeNegocio(2027, 1, 1)).aJson()['firstTerm']
            as Map<String, Object?>;

    test('🔑 la entrada de DÍA manda su periodo y su hora', () {
      final term = condicionDe(
        unaLineaDePersonal(turno: conDosPlazas())..entradaMinuto = 7 * 60,
      );

      expect(term['shiftPeriod'], 'diurno');
      expect(term['shiftChangeMinute'], 7 * 60);
    });

    test('🔑 la de NOCHE manda «nocturno» y la entrada del turno de DÍA', () {
      final term = condicionDe(
        unaLineaDePersonal(turno: conDosPlazas())..entradaMinuto = 21 * 60,
      );

      expect(term['shiftPeriod'], 'nocturno');
      expect(term['shiftChangeMinute'], 9 * 60);
    });

    test('🚫 una hora que no es de ninguna plaza no se puede guardar', () {
      final linea = unaLineaDePersonal(turno: conDosPlazas())
        ..entradaMinuto = 14 * 60;

      expect(linea.lista, isFalse);
      expect(linea.loQueFalta().single, contains('no es de ninguna de las dos plazas'));
    });

    test('⚠️ y un turno sin dos plazas NO manda periodo: mandarlo se rechaza', () {
      final term = condicionDe(
        unaLineaDePersonal(turno: docePorDoce())..entradaMinuto = 14 * 60,
      );

      expect(term['shiftPeriod'], isNull);
      expect(term['shiftChangeMinute'], 14 * 60);
    });
  });

  // =========================================================================
  // 4 · LA REGLA DEL 11-dic: el turno por rejilla
  // =========================================================================

  group('🔑 un turno que se captura por rejilla exige su horario', () {
    test('lo pide, y NO pide la hora de entrada', () {
      final linea = unaLineaDePersonal(turno: personalizado());

      expect(linea.pideHorarioSemanal, isTrue);

      // 🚫 **Y «Entra» se apaga:** esa columna es la hora que deriva la plaza de un turno de
      // duración fija. Con rejilla no hay una sola hora de entrada — hay una por día.
      expect(linea.pideHoraDeEntrada, isFalse);
    });

    test('sin ningún día marcado NO se puede guardar', () {
      final linea = unaLineaDePersonal(turno: personalizado());

      expect(linea.lista, isFalse);
      expect(linea.loQueFalta().single, contains('marca al menos un día'));
    });

    test('⚠️ UN DÍA MARCADO Y VACÍO TAMPOCO: es el caso que el dueño pidió cerrar', () {
      // El sábado completo y el domingo marcado **sin horas**. Sin esta mitad, la línea se
      // guardaría y el servidor recibiría la rejilla **sin el domingo** —que para él es
      // válido: «ese día no se trabaja»—, así que nadie se enteraría de que se perdió.
      final linea = unaLineaDePersonal(turno: personalizado());

      linea.horario[5]
        ..marcado = true
        ..desdeMinuto = 420
        ..hastaMinuto = 1140;

      linea.horario[6].marcado = true;

      expect(linea.lista, isFalse);
      expect(linea.loQueFalta().single, contains('un día sin horas no se puede guardar'));

      // ✅ Y CON SUS HORAS, lista.
      linea.horario[6]
        ..desdeMinuto = 480
        ..hastaMinuto = 1080;

      expect(linea.lista, isTrue);
    });

    test('y la rejilla viaja con los días completos', () {
      final linea = unaLineaDePersonal(turno: personalizado());

      linea.horario[5]
        ..marcado = true
        ..desdeMinuto = 420
        ..hastaMinuto = 1140;

      final enviada = linea.aLinea(inicio: const DiaDeNegocio(2027, 1, 1)).aJson();
      final term = enviada['firstTerm'] as Map<String, Object?>;

      expect(term['schedules'], hasLength(1));
      expect((term['schedules'] as List).single, {
        'dayOfWeek': 6,
        'startMinute': 420,
        'endMinute': 1140,
      });

      // 🚫 Y LA HORA DE CAMBIO NO VIAJA: mandarla con este turno responde 422.
      expect(term['shiftChangeMinute'], isNull);
    });
  });

  // =========================================================================
  // 5 · Un concepto
  // =========================================================================

  test('🚫 un CONCEPTO no pide puesto, ni turno, ni horario — y no los manda', () {
    final linea = CapturaDeLinea(nombre: 'Radios y uniformes', tipo: TipoDeLinea.concepto)
      ..cantidad = 1
      ..modo = ModoDeCotizacion.totalMensual
      ..precioMenores = 320000
      ..iva = TratamientoDeIva.noAplica
      // ⚠️ SE DEJAN PUESTOS A PROPÓSITO: quien se equivoca de tipo y vuelve atrás recupera
      // lo que escribió. Lo que no corresponde **no viaja**, que es otra cosa.
      ..puestoId = '0193f0aa-0000-7000-8000-00000000aaaa'
      ..turno = personalizado();

    expect(linea.pideHorarioSemanal, isFalse);
    expect(linea.pideHoraDeEntrada, isFalse);
    expect(linea.lista, isTrue);

    final term =
        linea.aLinea(inicio: const DiaDeNegocio(2027, 1, 1)).aJson()['firstTerm']
            as Map<String, Object?>;

    expect(term['positionId'], isNull);
    expect(term['shiftModalityId'], isNull);
    expect(term['schedules'], isEmpty);

    // ✅ Y EL TOTAL MENSUAL VIAJA SOLO, sin unitario: mandar los dos responde
    // 422 `cotizacion_contradictoria`, y es correcto que responda.
    expect(term['monthlyTotalMinor'], 320000);
    expect(term['unitPriceMinor'], isNull);
    expect(term['taxTreatment'], 'no_aplica');
  });

  // =========================================================================
  // 6 · De dónde sale el primer día de los precios
  // =========================================================================

  group('el inicio de las condiciones', () {
    test('es el del CONTRATO, no hoy', () {
      final captura = conUnaLinea(
        unaLineaDePersonal(turno: docePorDoce())..entradaMinuto = 420,
      );

      final term =
          (captura.aServicios().single.aJson()['lines'] as List).single
              as Map<String, Object?>;

      expect(
        ((term['firstTerm'] as Map)['startsOn']),
        '2027-01-01',
      );
    });

    test('🚫 y NUNCA es hoy: sin fecha y con líneas, no se manda — revienta', () {
      // =====================================================================
      // LA REGLA DE DINERO DEL DUEÑO — 11 de diciembre de 2026
      // =====================================================================
      //
      // 🚫 **ESTA PRUEBA SUSTITUYE A UNA MÍA QUE AFIRMABA LO CONTRARIO.** La anterior se
      // llamaba «y es HOY cuando el borrador todavía no tiene fechas» y defendía un
      // `inicio ?? hoy` que yo había escrito: «una condición sin fecha no existe, así que
      // algo hay que poner». **Eso factura un mes de más.** Un borrador capturado hoy para
      // un contrato que empieza en enero habría escrito condiciones **cobrando desde hoy**,
      // y el servidor no podía cazarlo: una condición que empieza hoy le parece válida.
      //
      // Su decisión: **con líneas con precio, la fecha de inicio es obligatoria desde el
      // borrador.** Así que ya no hay valor de respaldo que probar — hay una regla que
      // impide llegar aquí, y el camino imposible **revienta** en vez de inventar.
      final captura = conUnaLinea(
        unaLineaDePersonal(turno: docePorDoce())..entradaMinuto = 420,
      )..inicio = null;

      expect(captura.cobraAlgo, isTrue);
      expect(captura.puedeGuardar, isFalse);
      expect(
        captura.faltaEnElContrato().single,
        contains('no puede empezar antes que el contrato'),
      );

      expect(captura.aServicios, throwsStateError);
    });

    test('⚠️ pero un borrador SIN líneas sigue pudiendo ir sin fechas', () {
      // La otra mitad de su regla, y hace falta: sin esto, pedir la fecha siempre impediría
      // capturar un contrato que todavía no está firmado — que es un caso real y es por lo
      // que el borrador existe. Lo que no puede es **cobrar**.
      final captura = CapturaDelContrato(hoy: hoy)..titulo = 'Papel sin cobertura';

      expect(captura.cobraAlgo, isFalse);
      expect(captura.puedeGuardar, isTrue);
      expect(captura.aServicios(), isEmpty);
    });
  });

  // =========================================================================
  // 7 · Lo que el paso 3 suma
  // =========================================================================

  test('lo que falta en el paso 3 es la suma de las líneas de TODOS los servicios', () {
    final captura = CapturaDelContrato(hoy: hoy)..titulo = 'Vigilancia';

    captura.servicios.addAll([
      CapturaDeServicio.existente(servicioId: 's1', etiqueta: 'SRV-000014')
        ..lineas.add(CapturaDeLinea(nombre: 'Sin precio')..cantidad = 1),
      CapturaDeServicio.existente(servicioId: 's2', etiqueta: 'SRV-000021')
        ..lineas.add(CapturaDeLinea()..cantidad = 1..precioMenores = 100),
    ]);

    // Dos servicios, dos líneas incompletas, y **cada hueco dicho una vez**: la primera le
    // falta puesto, turno y precio; la segunda, nombre, puesto y turno.
    expect(captura.faltaEnLasLineas(), hasLength(6));
    expect(captura.puedeGuardar, isFalse);
    expect(captura.cuantasLineas, 2);
  });

  test('🚫 un servicio NUEVO que empieza después que el contrato no lleva precios', () {
    CapturaDeServicio nuevo(DiaDeNegocio inicio) => CapturaDeServicio.nuevo(
      NuevoServicioDelAlta(
        nombre: 'Alberca',
        tipoDeServicioId: 't1',
        inicio: inicio,
        domicilio: const {},
      ),
    );

    final captura = CapturaDelContrato(hoy: hoy)
      ..titulo = 'Vigilancia'
      ..inicio = const DiaDeNegocio(2027, 1, 1);

    final tarde = nuevo(const DiaDeNegocio(2027, 2, 1));
    captura.servicios.add(tarde);

    // 🚫 F1 · TODO SERVICIO NUEVO DICE CÓMO SE COBRA, tenga o no tenga líneas.
    final cobro = CobroListo(captura: capturaCompleta(), resumen: 'Recibo');
    expect(captura.faltaEnLasLineas(), ['Falta el cobro de 1 servicio: «Alberca».']);
    tarde.cobro = cobro;

    // SIN LÍNEAS NO HAY NADA QUE COBRE ANTES DE TIEMPO.
    expect(captura.faltaEnLasLineas(), isEmpty);

    tarde.lineas.add(
      CapturaDeLinea(nombre: 'Radios', tipo: TipoDeLinea.concepto)
        ..cantidad = 1
        ..precioMenores = 100,
    );
    expect(
      captura.faltaEnLasLineas().single,
      contains('«Alberca» empieza después que el contrato'),
    );

    // EL MISMO DÍA QUE EL CONTRATO, sí.
    captura.servicios
      ..clear()
      ..add(
        nuevo(const DiaDeNegocio(2027, 1, 1))
          ..cobro = cobro
          ..lineas.addAll(tarde.lineas),
      );
    expect(captura.faltaEnLasLineas(), isEmpty);
  });

  test('🔑 uno que YA EXISTE y empieza después que el contrato se dice antes de guardar', () {
    // Cierra el hueco C del cierre de C7-1: antes sólo lo decía el servidor al guardar.
    CapturaDeServicio existente(DiaDeNegocio? inicio) => CapturaDeServicio.existente(
      servicioId: 's1',
      etiqueta: 'SRV-000014 · Deportivo',
      inicioDelServicio: inicio,
    )..lineas.add(
        CapturaDeLinea(nombre: 'Radios', tipo: TipoDeLinea.concepto)
          ..cantidad = 1
          ..precioMenores = 100,
      );

    final captura = CapturaDelContrato(hoy: hoy)
      ..titulo = 'Vigilancia'
      ..inicio = const DiaDeNegocio(2027, 1, 1);

    captura.servicios.add(existente(const DiaDeNegocio(2027, 2, 1)));
    expect(
      captura.faltaEnLasLineas().single,
      contains('«SRV-000014 · Deportivo» empieza el 1/feb/2027, después que el contrato'),
    );
    expect(captura.puedeGuardar, isFalse);

    // EL MISMO DÍA, ANTES, O SIN SABERLO: no se dice (sin fecha, lo revisa el servidor).
    for (final inicio in [
      const DiaDeNegocio(2027, 1, 1),
      const DiaDeNegocio(2026, 5, 1),
      null,
    ]) {
      captura.servicios
        ..clear()
        ..add(existente(inicio));
      expect(captura.faltaEnLasLineas(), isEmpty);
    }
  });
}

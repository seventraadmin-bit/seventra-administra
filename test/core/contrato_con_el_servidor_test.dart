// EL CONTRATO CON EL SERVIDOR, LEÍDO CON LOS MODELOS DE VERDAD.
//
// ===========================================================================
// POR QUÉ EXISTE, Y ES UNA PANTALLA ROTA DEL 11 DE NOVIEMBRE DE 2026
// ===========================================================================
//
// D-58 añadió `createdAt` a la FICHA de un cliente (`ClientResponse`) y **no a la FILA**
// (`ClientListItemResponse`). La web lee las dos con el **mismo** constructor —
// `ClienteEnLista.deJson` llama a `Cliente.deJson`— así que leer el listado **lanzaba**, y
// **Comercial → Clientes se quedaba cargando para siempre**. Lo encontró el dueño en
// pantalla.
//
// ===========================================================================
// 🚫 POR QUÉ NINGUNA DE LAS DOS SUITES PODÍA VERLO
// ===========================================================================
//
// Porque **se mienten por separado**. Las del servidor afirman sobre **sus** respuestas;
// éstas, sobre **JSON inventado a mano** — y el inventado sí traía `createdAt`, porque lo
// escribió quien sabía que hacía falta. Dos lados verdes y el contrato roto en medio.
// **Ningún número de pruebas de un lado cierra ese hueco**: hay que cruzar.
//
// ===========================================================================
// CÓMO SE CRUZA
// ===========================================================================
//
// La suite del BACKEND arma un escenario por HTTP, pide estas rutas, normaliza lo que
// varía —ids, fechas y horas, el valor y nunca la forma— y deja el cuerpo en
// `seventra-backend/docs/contrato-web/`. Esta prueba lo lee y lo parsea **con los modelos
// que usa la aplicación**. Si el servidor deja de mandar un campo que un modelo exige,
// falla aquí y no en una pantalla.
//
// ⚠️ **Y la frescura la vigila el otro lado**: la prueba del backend FALLA si la
// instantánea guardada está vieja, así que una captura que nadie regenera no puede
// quedarse mintiendo.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/features/comercial/web/modelos/cliente.dart';
import 'package:riseg_one/features/comercial/web/modelos/condicion_comercial.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato.dart';
import 'package:riseg_one/features/comercial/web/modelos/contrato_por_atender.dart';
import 'package:riseg_one/features/comercial/web/modelos/servicio.dart';
import 'package:riseg_one/features/personal/web/modelos/empleado_elegible.dart';

/// La raíz de este repositorio, subiendo hasta encontrar `pubspec.yaml`.
Directory _raiz() {
  var directorio = Directory.current;

  while (!File('${directorio.path}/pubspec.yaml').existsSync()) {
    final padre = directorio.parent;

    if (padre.path == directorio.path) {
      fail('No se encontró la raíz del repositorio (pubspec.yaml).');
    }

    directorio = padre;
  }

  return directorio;
}

void main() {
  final carpeta = Directory(
    '${_raiz().parent.path}/seventra-backend/docs/contrato-web',
  );

  /// Lee una instantánea, o salta diciéndolo.
  ///
  /// ⚠️ **SE SALTA Y LO DICE**, nunca pasa en silencio: un guardia que no encuentra lo
  /// que vigila y contesta «verde» enseña a confiar en una comprobación que no ocurrió.
  Object? instantanea(String archivo) {
    final f = File('${carpeta.path}/$archivo');

    if (!f.existsSync()) {
      markTestSkipped(
        'No se encontró «${f.path}». Las instantáneas del contrato las genera la suite '
        'del BACKEND (ContratoConLaWebTests), así que esto sólo se puede comprobar con '
        'los dos repositorios al lado.',
      );

      return null;
    }

    return jsonDecode(f.readAsStringSync());
  }

  group('el contrato con el servidor se lee con los modelos de la aplicación', () {
    test('el LISTADO de clientes — el que se rompió', () {
      final json = instantanea('clientes-listado.json');
      if (json == null) return;

      final pagina = PaginaDeClientes.deJson(json as Map<String, dynamic>);

      // ⚠️ **UNA FILA AL MENOS**, y no es un detalle: con `items` vacío esto parsearía
      // perfectamente sin leer un solo campo de un cliente, que es justo lo que había
      // que comprobar. Una instantánea vacía no vigila nada.
      expect(pagina.clientes, isNotEmpty);

      final cliente = pagina.clientes.first.cliente;

      // Y LAS DOS FECHAS, que es el campo concreto que faltaba (D-58 / D-74).
      expect(cliente.creadoEn, isA<DateTime>());
      expect(cliente.inicioDeLaRelacion, isNotNull);
      expect(cliente.codigo, isNotEmpty);

      // 🚫 **C5 · EL CONTEO DE PERSONAL TIENE QUE SEGUIR LLEGANDO** (D-92). La captura se
      // toma **con** el permiso de Personal, así que aquí **nulo significa que el servidor
      // dejó de mandarlo** — y entonces la columna del listado diría «No se puede
      // mostrar» a todo el mundo, en silencio y sin que ninguna prueba de pantalla lo
      // notara: las de pantalla responden un JSON escrito a mano, que sí lo trae.
      expect(
        pagina.clientes.first.personalAsignado,
        isNotNull,
        reason:
            'La fila del listado tiene que traer cuánta gente trabaja hoy en '
            'los servicios del cliente.',
      );
    });

    test('la FICHA de un cliente', () {
      final json = instantanea('clientes-ficha.json');
      if (json == null) return;

      final cliente = Cliente.deJson(json as Map<String, dynamic>);

      expect(cliente.creadoEn, isA<DateTime>());
      expect(cliente.actualizadoEn, isA<DateTime>());
      expect(cliente.estado, isNotNull);
    });

    test('los indicadores de un cliente', () {
      final json = instantanea('clientes-indicadores.json');
      if (json == null) return;

      final i = IndicadoresDeCliente.deJson(json as Map<String, dynamic>);

      expect(i.serviciosActivos, isNonNegative);

      // C5 · EL TERCER INDICADOR (D-92). El del escritorio tiene tres y la nube tenía dos.
      expect(i.personalAsignado, isNotNull);
    });

    test('el LISTADO de servicios', () {
      final json = instantanea('servicios-listado.json');
      if (json == null) return;

      final pagina = PaginaDeServicios.deJson(json as Map<String, dynamic>);

      expect(pagina.servicios, isNotEmpty);

      final fila = pagina.servicios.first;

      expect(fila.clienteNombreComercial, isNotEmpty);

      // LA CONDICIÓN TEMPORAL TIENE QUE SER UNA QUE LA WEB RECONOZCA. Si el servidor
      // mandara un código nuevo, `deCodigo` devolvería nulo y la insignia desaparecería
      // sin que nada fallara — por eso se afirma aquí y no en la pantalla.
      expect(CondicionTemporal.deCodigo(fila.condicionTemporal), isNotNull);
      expect(EstatusDeServicio.deCodigo(fila.estatus), isNotNull);

      // C5 · EL «N PERSONAS» DE LA FILA (D-92).
      expect(fila.personalAsignado, isNotNull);
    });

    test('la FICHA de un servicio', () {
      final json = instantanea('servicios-ficha.json');
      if (json == null) return;

      final servicio = Servicio.deJson(json as Map<String, dynamic>);

      expect(servicio.creadoEn, isA<DateTime>());
      expect(servicio.estado, isNotNull);
      expect(CondicionTemporal.deCodigo(servicio.condicionTemporal), isNotNull);
    });

    test('los indicadores de un servicio', () {
      final json = instantanea('servicios-indicadores.json');
      if (json == null) return;

      final i = IndicadoresDeServicio.deJson(json as Map<String, dynamic>);

      expect(i.antiguedadEnMeses, isNonNegative);

      // C5 · LAS DOS MITADES DEL PAR «X DE Y» (D-92 y el primer tercio de D-82).
      //
      // 🔑 **Y LAS PLAZAS SON EL CASO MÁS ESTRECHO DE LOS DOS**, porque **no dependen de
      // ningún permiso**: son dato comercial, así que el servidor las manda siempre. Un
      // nulo aquí sólo puede significar que dejó de mandarlas — y entonces la ficha no
      // armaría el par **y no diría por qué**.
      expect(i.personalAsignado, isNotNull);
      expect(
        i.plazasContratadas,
        isNotNull,
        reason:
            'Las plazas contratadas no dependen de ningún permiso: si no llegan, '
            'es que el servidor dejó de mandarlas.',
      );

      // Y EL PAR SE ARMA, que es lo que la cabecera pinta.
      expect(i.coberturaEnPantalla, isNotNull);

      // 🚫 **C5 · LOS TRES CAMPOS DEL 30-NOV-2026 TIENEN QUE SEGUIR LLEGANDO.** Los tres
      // son **dato comercial** y **no dependen de ningún permiso**, así que un nulo aquí
      // sólo puede significar que el servidor dejó de mandarlos — y entonces el encabezado
      // callaría: ni la nota del IVA junto al importe, ni el aviso de lo programado.
      // Ninguna prueba de pantalla lo vería: responden un JSON escrito a mano.
      expect(
        i.ivaMixto,
        isNotNull,
        reason:
            'El aviso de IVA mixto va PEGADO al importe, y sin este campo la cifra '
            'comercial se leería como si fuera financiera.',
      );

      expect(
        i.condicionesProgramadas,
        isNotNull,
        reason:
            'Sin este conteo, la ficha no dice que el importe va a cambiar — y '
            'derivarlo en la web costaba una petición por línea.',
      );

      // ⚠️ **LOS TURNOS, CON SU LISTA POBLADA.** La captura se toma **con** el permiso de
      // Personal y con una persona asignada **con turno**, así que aquí la lista tiene que
      // traer algo: una lista vacía parsearía igual y **no vigilaría que lo que lleva
      // dentro son CADENAS**, que es la regresión que de verdad rompería la cifra.
      expect(i.turnos, isNotNull);
      expect(
        i.turnos,
        isNotEmpty,
        reason:
            'El escenario del contrato asigna a una persona con su turno: si la '
            'lista llega vacía, la instantánea dejó de capturar la forma.',
      );
      expect(i.turnosEnPantalla, isNotNull);
    });

    test('el LISTADO de líneas comerciales de un servicio', () {
      // C5 · LA X DE CADA LÍNEA (fila 4 de la tabla de paridad). 🔑 Es la ruta que hace
      // VISIBLE el número que el aviso de cupo ya contaba: hasta ahora el conteo por línea
      // sólo se ejecutaba **al escribir** una condición.
      final json = instantanea('servicios-lineas.json');
      if (json == null) return;

      final lineas = [
        for (final l in json as List)
          LineaComercial.deJson(l as Map<String, dynamic>),
      ];

      // UNA FILA AL MENOS: con la lista vacía esto parsearía sin leer un solo campo.
      expect(lineas, isNotEmpty);

      final linea = lineas.first;

      expect(linea.nombre, isNotEmpty);
      expect(linea.estatus, isNotEmpty);

      expect(
        linea.personalAsignado,
        isNotNull,
        reason:
            'La fila de la línea tiene que traer cuánta gente trabaja hoy en ella: '
            'es el mismo número que el aviso de cupo, y sin él la tarjeta no lo dice.',
      );

      // C7-4 · SU CONDICIÓN VIGENTE, que es de donde sale «Puestos contratados».
      expect(linea.vigente, isNotNull);
      expect(linea.vigente!.plazas, isPositive);
    });

    test('el supervisor de un servicio', () {
      final json = instantanea('servicios-supervisor.json');
      if (json == null) return;

      final s = SupervisorDelServicio.deJson(json as Map<String, dynamic>);

      expect(s.nombreCompleto, isNotEmpty);
      expect(s.numeroDeEmpleado, isPositive);
    });

    test('el catálogo de tipos de servicio', () {
      final json = instantanea('tipos-de-servicio.json');
      if (json == null) return;

      final tipos = [
        for (final t in json as List) TipoDeServicio.deJson(t as Map<String, dynamic>),
      ];

      expect(tipos, isNotEmpty);
      expect(tipos.first.codigo, isNotEmpty);
    });

    test('los empleados, que son de OTRO módulo y se leen igual', () {
      // El selector del supervisor lee `GET /employees`, que es de Personal y exige
      // `personal.read`. Su forma también es un contrato aunque Personal no esté mudado.
      final json = instantanea('empleados.json');
      if (json == null) return;

      final sobre = json as Map<String, dynamic>;
      final empleados = [
        for (final e in sobre['items'] as List)
          EmpleadoElegible.deJson(e as Map<String, dynamic>),
      ];

      expect(empleados, isNotEmpty);
      expect(empleados.first.nombreCompleto, isNotEmpty);
      expect(empleados.first.enPantalla, contains('·'));
    });

    // =======================================================================
    // W1 · CONTRATOS
    // =======================================================================
    //
    // 🔑 EL MODELO DE CONTRATOS NACIÓ LEYENDO ESTO, no al revés: la condición temporal de
    // un SERVICIO viaja como `inforce` y la de un CONTRATO como `in_force`, y las dos
    // parecen la misma hasta que una pantalla se queda sin insignia.

    test('el LISTADO de contratos, con sus derivaciones', () {
      final json = instantanea('contratos-listado.json');
      if (json == null) return;

      final contratos = [
        for (final c in json as List) Contrato.deJson(c as Map<String, dynamic>),
      ];

      // DOS AL MENOS: la instantánea lleva un contrato y su renovación, y con una sola
      // fila los campos del sucesor nunca se leerían.
      expect(contratos.length, greaterThanOrEqualTo(2));

      // 🚫 LOS CÓDIGOS SE TRADUCEN, no se guardan y se olvidan: un `null` aquí significa
      // que el servidor manda un código que esta build no conoce, y entonces la insignia
      // y el estatus se quedarían en blanco sin decir por qué.
      for (final c in contratos) {
        expect(
          c.estatus,
          isNotNull,
          reason: 'Estatus de contrato desconocido: «${c.estatusCrudo}».',
        );
        expect(
          c.condicionTemporal,
          isNotNull,
          reason:
              'Condición temporal desconocida: «${c.condicionTemporalCruda}». '
              'La de un servicio es «inforce» y la de un contrato «in_force».',
        );
        expect(c.codigo, isNotEmpty);
      }
    });

    test('los contratos POR ATENDER, con su motivo', () {
      final json = instantanea('contratos-por-atender.json');
      if (json == null) return;

      final lista = [
        for (final c in json as List)
          ContratoPorAtender.deJson(c as Map<String, dynamic>),
      ];

      expect(lista, isNotEmpty);

      for (final c in lista) {
        expect(c.motivo, isNotNull, reason: 'Motivo desconocido: «${c.motivoCrudo}».');
        expect(c.cliente, isNotEmpty);
      }
    });

    test('la FICHA de un contrato, con el folio de su sucesor', () {
      final json = instantanea('contratos-ficha.json');
      if (json == null) return;

      final contrato = Contrato.deJson(json as Map<String, dynamic>);

      expect(contrato.estatus, isNotNull);
      expect(contrato.condicionTemporal, isNotNull);

      // EL FIN EFECTIVO Y LA FECHA DE AVISO SON DERIVADAS, y la pantalla no las recalcula:
      // si dejaran de llegar, la insignia y la campana se quedarían mudas.
      expect(contrato.finEfectivo, isNotNull);
      expect(contrato.fechaDeAviso, isNotNull);

      // 🔑 CP-17 · EL SUCESOR, que es lo que permite decir «Renovado por CTR-…» en vez de
      // «Vencido» a secas. La captura se toma con la renovación YA ACTIVA, así que un nulo
      // aquí significa que el servidor dejó de mandarlo.
      expect(contrato.sucesorId, isNotNull);
      expect(
        contrato.folioDelSucesor,
        isNotNull,
        reason: 'La ficha tiene que traer el FOLIO del sucesor, que es lo que se lee.',
      );
    });

    test('los servicios que cubre un contrato', () {
      final json = instantanea('contratos-servicios.json');
      if (json == null) return;

      final vinculos = [
        for (final v in json as List)
          VinculoDeServicio.deJson(v as Map<String, dynamic>),
      ];

      expect(vinculos, isNotEmpty);
      expect(vinculos.first.estatus, isNotNull);
      expect(vinculos.first.vigente, isTrue);
    });

    test('los convenios, con el que escribe una renovación', () {
      final json = instantanea('contratos-convenios.json');
      if (json == null) return;

      final convenios = [
        for (final c in json as List)
          ConvenioModificatorio.deJson(c as Map<String, dynamic>),
      ];

      expect(convenios, isNotEmpty);

      // EL DE RENOVACIÓN LO ESCRIBE EL SERVIDOR AL RENOVAR, y es el que mueve el fin del
      // contrato anterior: sin `newEndsOn` la ficha no podría decir hasta cuándo quedó.
      final renovacion = convenios.firstWhere((c) => c.esDeRenovacion);

      expect(renovacion.secuencia, isPositive);
      expect(renovacion.nuevoFin, isNotNull);
      expect(renovacion.resumen, isNotNull);
    });

    test('las renovaciones de un contrato', () {
      final json = instantanea('contratos-renovaciones.json');
      if (json == null) return;

      final renovaciones = [
        for (final c in json as List) Contrato.deJson(c as Map<String, dynamic>),
      ];

      expect(renovaciones, isNotEmpty);

      // LA QUE RENUEVA CITA A SU PREDECESOR, y es la condición que habilita «Renovar».
      expect(renovaciones.first.renuevaAlContratoId, isNotNull);
      expect(renovaciones.first.esRenovacion, isTrue);
    });

    test('la RENOVACIÓN de un contrato: el sobre entero', () {
      final json = instantanea('contratos-renovacion.json');
      if (json == null) return;

      final r = RenovacionDeContrato.deJson(json as Map<String, dynamic>);

      // EL CONTRATO VUELVE YA ACTIVO: es lo que la ficha necesita para refrescarse sin
      // volver a pedirlo.
      expect(r.contrato.estatus, EstatusDeContrato.activo);

      // CADA SERVICIO VIENE CON LA MISMA FORMA que renovar uno por su cuenta.
      expect(r.servicios, isNotEmpty);

      final servicio = r.servicios.first;

      expect(servicio.servicio.codigo, isNotEmpty);
      expect(servicio.condiciones, isNotEmpty);
      expect(servicio.condiciones.first.precioUnitarioMenores, isPositive);

      // 🚫 LOS AVISOS SON UNA AUSENCIA NOMBRADA, y por eso se exigen traducidos: un código
      // que esta build no conozca dejaría al usuario sin saber por qué un servicio de su
      // contrato no se renovó.
      expect(r.avisos, isNotEmpty);

      for (final aviso in r.avisos) {
        expect(
          aviso.motivo,
          isNotNull,
          reason: 'Motivo de aviso desconocido: «${aviso.motivoCrudo}».',
        );
        expect(aviso.nombreDelServicio, isNotEmpty);
        expect(aviso.motivo!.enPantalla, isNotEmpty);
      }
    });
  });
}

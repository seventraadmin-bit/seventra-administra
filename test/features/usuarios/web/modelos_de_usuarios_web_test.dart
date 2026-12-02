import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/features/usuarios/web/modelos/capacidad_de_accesos.dart';
import 'package:riseg_one/features/usuarios/web/modelos/miembro_de_empresa.dart';
import 'package:riseg_one/features/usuarios/web/modelos/permiso_de_empresa.dart';

/// Los tres modelos de la pantalla de Usuarios, contra las respuestas **reales** del
/// servidor.
///
/// POR QUÉ CON JSON LITERAL Y NO CON OBJETOS CONSTRUIDOS A MANO: lo que puede romperse
/// aquí es el **nombre de un campo**, y un objeto construido en Dart no lo ejerce. El
/// JSON de estas pruebas está copiado de los contratos del backend —
/// `CompanyAccessMemberResponse`, el catálogo de `platform_permission` y
/// `AccessCapacityResponse`—, así que si alguien renombra `permissionCount` o
/// `maestroAutoGrant`, esto se cae aquí y no en el navegador.
void main() {
  group('MiembroDeEmpresa.deJson', () {
    // La fila tal como la manda `GET /companies/{id}/access`.
    const maestro = '''
      {
        "accessId": "01a15071-2e91-798d-aa4e-44c09ff69d1e",
        "identityId": "01a15071-0001-7000-8000-000000000001",
        "email": "marlon@ejemplo.mx",
        "displayName": "Marlon Rios",
        "role": "maestro",
        "grantedAt": "2026-10-18T19:00:00+00:00",
        "permissionCount": 6,
        "protectedPermissionCount": 6
      }
    ''';

    test('lee los campos del contrato', () {
      final m = MiembroDeEmpresa.deJson(
        jsonDecode(maestro) as Map<String, dynamic>,
      );

      expect(m.accesoId, '01a15071-2e91-798d-aa4e-44c09ff69d1e');
      expect(m.identidadId, '01a15071-0001-7000-8000-000000000001');
      expect(m.correo, 'marlon@ejemplo.mx');
      expect(m.nombre, 'Marlon Rios');
      expect(m.permisos, 6);

      // LOS DOS CONTADORES SE LEEN POR SEPARADO. Aquí coinciden porque el primer
      // Maestro recibe grants explícitos exactamente de los seis protegidos, y eso
      // es lo que mide `CompanyAccessListTests` en el backend.
      expect(m.protegidos, 6);
    });

    test('«es Maestro» se DERIVA del rol, no es un campo', () {
      // El servidor manda `role`, y lo que la pantalla pregunta es si esta persona
      // administra la empresa. Un booleano aparte serían dos verdades.
      expect(
        MiembroDeEmpresa.deJson(jsonDecode(maestro) as Map<String, dynamic>)
            .esMaestro,
        isTrue,
      );

      final usuario = jsonDecode(maestro) as Map<String, dynamic>
        ..['role'] = 'user';

      expect(MiembroDeEmpresa.deJson(usuario).esMaestro, isFalse);
    });

    test('un rol DESCONOCIDO no se toma por Maestro', () {
      // Si el servidor añadiera un rol nuevo, lo peligroso sería que la pantalla lo
      // pintara como administrador. Se pide `== maestro`, no `!= user`.
      final raro = jsonDecode(maestro) as Map<String, dynamic>
        ..['role'] = 'supervisor';

      expect(MiembroDeEmpresa.deJson(raro).esMaestro, isFalse);
    });

    test('sin nombre se muestra el correo, que nunca falta', () {
      final sinNombre = jsonDecode(maestro) as Map<String, dynamic>
        ..['displayName'] = '   ';

      expect(
        MiembroDeEmpresa.deJson(sinNombre).nombreVisible,
        'marlon@ejemplo.mx',
      );
    });
  });

  group('PermisoDeEmpresa.deJson', () {
    const corriente = '''
      {
        "code": "personal.ver",
        "name": "Ver personal",
        "moduleCode": "personal",
        "maestroAutoGrant": true
      }
    ''';

    const protegido = '''
      {
        "code": "personal.sueldo.ver",
        "name": "Ver sueldo",
        "moduleCode": "personal",
        "maestroAutoGrant": false
      }
    ''';

    const delNucleo = '''
      {
        "code": "company.audit.read",
        "name": "Leer la auditoría de la empresa",
        "moduleCode": null,
        "maestroAutoGrant": true
      }
    ''';

    test('«protegido» es la NEGACIÓN de maestroAutoGrant', () {
      // Es fácil leerlo al revés, y leerlo al revés enseñaría como protegidos los 97
      // que no lo son —y como corrientes los seis que sí—.
      expect(
        PermisoDeEmpresa.deJson(
          jsonDecode(corriente) as Map<String, dynamic>,
        ).protegido,
        isFalse,
      );

      expect(
        PermisoDeEmpresa.deJson(
          jsonDecode(protegido) as Map<String, dynamic>,
        ).protegido,
        isTrue,
      );
    });

    test('un módulo nulo es DEL NÚCLEO, no un módulo llamado «null»', () {
      final p = PermisoDeEmpresa.deJson(
        jsonDecode(delNucleo) as Map<String, dynamic>,
      );

      expect(p.modulo, isNull);
      expect(p.esDelNucleo, isTrue);
      expect(p.nombre, 'Leer la auditoría de la empresa');
    });

    test('el nombre viene del servidor y no se reescribe aquí', () {
      // El catálogo es del servidor. Si esta prueba empezara a afirmar un texto
      // propio, sería la señal de que alguien replicó el catálogo en el cliente.
      expect(
        PermisoDeEmpresa.deJson(
          jsonDecode(corriente) as Map<String, dynamic>,
        ).nombre,
        'Ver personal',
      );
    });
  });

  group('CapacidadDeAccesos.deJson', () {
    // `GET /companies/{id}/access-capacity` con el plan `large`: 15 accesos, 0
    // adicionales, 4 en uso.
    const respuesta = '''
      {
        "companyId": "01a15071-2e91-798d-aa4e-44c09ff69d1e",
        "included": 15,
        "extra": 0,
        "total": 15,
        "usage": 4,
        "remaining": 11
      }
    ''';

    test('lee las cinco cifras', () {
      final c = CapacidadDeAccesos.deJson(
        jsonDecode(respuesta) as Map<String, dynamic>,
      );

      expect(c.delPlan, 15);
      expect(c.adicionales, 0);
      expect(c.total, 15);
      expect(c.usados, 4);
      expect(c.libres, 11);
    });

    test('el TOTAL es el del servidor, no una suma hecha aquí', () {
      // Si el cliente recalculara, habría dos cuentas del mismo número. Se comprueba
      // con un cuerpo deliberadamente incoherente: el modelo tiene que reflejarlo tal
      // cual, no «corregirlo».
      final incoherente = jsonDecode(respuesta) as Map<String, dynamic>
        ..['total'] = 99;

      expect(CapacidadDeAccesos.deJson(incoherente).total, 99);
    });

    test('sin adicionales NO se explica el origen del total', () {
      // «15 del plan + 0 adicionales» es ruido. El origen sólo aparece cuando hay
      // algo que explicar.
      expect(
        CapacidadDeAccesos.deJson(
          jsonDecode(respuesta) as Map<String, dynamic>,
        ).origenDelTotal,
        isNull,
      );
    });

    test('con adicionales se explica, y en singular cuando es uno', () {
      final conDos = jsonDecode(respuesta) as Map<String, dynamic>
        ..['extra'] = 2
        ..['total'] = 17;

      expect(
        CapacidadDeAccesos.deJson(conDos).origenDelTotal,
        '15 del plan + 2 adicionales',
      );

      final conUno = jsonDecode(respuesta) as Map<String, dynamic>
        ..['extra'] = 1
        ..['total'] = 16;

      expect(
        CapacidadDeAccesos.deJson(conUno).origenDelTotal,
        '15 del plan + 1 adicional',
      );
    });

    test('cero libres es un DATO, y se lee tal cual', () {
      // Un plan al tope responde `remaining: 0`, y eso no es «no se pudo averiguar».
      // La pantalla distingue las dos cosas porque la segunda es `null` arriba, no un
      // cero aquí.
      final alTope = jsonDecode(respuesta) as Map<String, dynamic>
        ..['usage'] = 15
        ..['remaining'] = 0;

      final c = CapacidadDeAccesos.deJson(alTope);

      expect(c.usados, 15);
      expect(c.libres, 0);
    });
  });

  // =========================================================================
  // LA BARRA DEL PLAN · los umbrales van por los que QUEDAN
  // =========================================================================
  //
  // 🚫 **DECISIÓN DEL DUEÑO DEL 30-NOV-2026, sobre su propio ejemplo.** Pidió que el
  // color cambiara «al llegar a 4 de 5 y a 5 de 5», y eso NO es un porcentaje: escrito
  // como 80 % y 100 %, un plan de **50** pondría el ámbar con **diez libres** —ninguna
  // urgencia— y uno de **5** no lo pondría hasta el cuarto. Lo que decide es a cuánta
  // gente más se le puede dar acceso.
  //
  // ⚠️ **Y la decisión se prueba AQUÍ y no en el widget**: son cuatro salidas de una
  // regla, y una prueba de pantalla por salida no diría cuál de las cuatro se rompió.
  group('CapacidadDeAccesos · la barra del plan', () {
    CapacidadDeAccesos de({required int total, required int usados}) =>
        CapacidadDeAccesos(
          delPlan: total,
          adicionales: 0,
          total: total,
          usados: usados,
          libres: total - usados,
        );

    test('vacía: 0 de 5 pinta barra en cero, azul', () {
      // 🔑 **UN 0 % SÍ PINTA**, y es distinto de no tener dato: «no usas ninguno de tus
      // cinco» es una afirmación verdadera y útil.
      final c = de(total: 5, usados: 0);

      expect(c.porcentajeUsado, 0);
      expect(c.casiLleno, isFalse);
      expect(c.lleno, isFalse);
      expect(c.enPantalla, '0 de 5 accesos de tu plan, en todas tus empresas');
    });

    test('a la mitad: 2 de 5 sigue azul y sin cola', () {
      final c = de(total: 5, usados: 2);

      expect(c.porcentajeUsado, 40);
      expect(c.casiLleno, isFalse);
      expect(c.lleno, isFalse);

      // La cola sólo sale cuando hay algo que decir: «quedan 3» no añade nada a «2 de 5».
      expect(c.enPantalla, '2 de 5 accesos de tu plan, en todas tus empresas');
    });

    test('casi llena: 4 de 5 es ÁMBAR, y lo dice', () {
      final c = de(total: 5, usados: 4);

      expect(c.porcentajeUsado, 80);
      expect(c.casiLleno, isTrue);
      expect(c.lleno, isFalse);
      expect(
        c.enPantalla,
        '4 de 5 accesos de tu plan, en todas tus empresas · queda 1',
      );
    });

    test('llena: 5 de 5 es ROJO, y lo dice', () {
      final c = de(total: 5, usados: 5);

      expect(c.porcentajeUsado, 100);
      expect(c.casiLleno, isFalse);
      expect(c.lleno, isTrue);
      expect(
        c.enPantalla,
        '5 de 5 accesos de tu plan, en todas tus empresas · no queda ninguno',
      );
    });

    test('🚫 EL UMBRAL ES POR LOS QUE QUEDAN, no por el 80 %: un plan de 50', () {
      // ESTA ES LA FALSIFICACIÓN QUE PIDIÓ EL DUEÑO. Con la regla escrita como un
      // porcentaje, 40 de 50 es el 80 % y saldría ÁMBAR — con DIEZ libres. Con la regla
      // por los que quedan, sigue azul; el ámbar llega en 49.
      final cuarenta = de(total: 50, usados: 40);

      expect(cuarenta.porcentajeUsado, 80);
      expect(
        cuarenta.casiLleno,
        isFalse,
        reason:
            'Con diez accesos libres no hay nada que avisar. Si esto sale cierto, '
            'el umbral volvió a ser un porcentaje.',
      );
      expect(cuarenta.lleno, isFalse);

      // Y donde SÍ llega, en el mismo plan.
      expect(de(total: 50, usados: 49).casiLleno, isTrue);
      expect(de(total: 50, usados: 50).lleno, isTrue);
    });

    test('con el total en CERO no hay barra, y el texto sí sale', () {
      // 🚫 **NULO Y NO UN CERO.** `usados / 0` es `NaN`, y una barra con `NaN` no se
      // queda vacía: se pinta ROTA. Y una barra vacía diría «no usas ninguno de tus
      // cero», que no significa nada.
      final c = de(total: 0, usados: 0);

      expect(c.porcentajeUsado, isNull);

      // ⚠️ **Y SÍ LLEVA LA COLA, que es lo correcto y lo que mi primera versión de esta
      // prueba negaba:** con el total en cero `lleno` es CIERTO —no cabe nadie más— así
      // que «no queda ninguno» es exactamente la verdad. Sin barra y en rojo.
      expect(
        c.enPantalla,
        '0 de 0 accesos de tu plan, en todas tus empresas · no queda ninguno',
      );

      expect(c.lleno, isTrue);
    });

    test('un libre NEGATIVO se lee como lleno, no como «queda -1»', () {
      // Puede pasar si una empresa baja de plan con más accesos de los que el plan
      // nuevo trae —`ReplaceAsync` no comprueba capacidad al bajar, que es parte de
      // CP-10—. La pantalla tiene que decir «no queda ninguno», no un número negativo.
      final c = de(total: 5, usados: 7);

      expect(c.libres, -2);
      expect(c.lleno, isTrue);
      expect(c.casiLleno, isFalse);
      expect(c.enPantalla, contains('no queda ninguno'));
    });

    test('el origen del total viaja también en la línea de la barra', () {
      const c = CapacidadDeAccesos(
        delPlan: 15,
        adicionales: 2,
        total: 17,
        usados: 16,
        libres: 1,
      );

      expect(
        c.enPantalla,
        '16 de 17 accesos de tu plan, en todas tus empresas '
        '(15 del plan + 2 adicionales) · queda 1',
      );
    });
  });

  group('MiembroDeEmpresa.alcanceVisible', () {
    MiembroDeEmpresa miembro({
      required bool esMaestro,
      required int permisos,
      int protegidos = 0,
    }) => MiembroDeEmpresa(
      accesoId: 'a',
      identidadId: 'i',
      correo: 'x@ejemplo.mx',
      nombre: 'X',
      esMaestro: esMaestro,
      permisos: permisos,
      protegidos: protegidos,
    );

    // ⚠️ ESTE GRUPO CAMBIÓ EL 19 DE OCTUBRE DE 2026, y conviene decir por qué, porque
    // una de las pruebas que había afirmaba justo lo contrario de lo que ahora se
    // exige.
    //
    // Antes decía «NO dice N protegidos, porque el número no lo sostiene», y era
    // correcto: `permissionCount` cuenta TODAS las concesiones, así que llamarlas
    // protegidas habría sido falso en cuanto alguien concediera una ordinaria.
    //
    // Ahora el servidor manda `protectedPermissionCount` aparte, el número SÍ se
    // sostiene, y la prueba que lo prohibía se sustituye por las que lo exigen. No es
    // relajar una afirmación: es que la razón para no decirlo desapareció.

    test('un Maestro NO recibe «todos los permisos» a secas', () {
      // LA CORRECCIÓN QUE EL NÚMERO PERMITE. Un Maestro deriva los ORDINARIOS por su
      // rol, pero los protegidos los tiene como concesiones explícitas y SE LE PUEDEN
      // RETIRAR. Decirle «todos» a quien tiene cuatro de seis sería mentir en el
      // resumen de lo que esa persona puede hacer.
      expect(
        miembro(esMaestro: true, permisos: 6, protegidos: 6).alcanceVisible,
        'Todos los ordinarios y 6 protegidos',
      );

      expect(
        miembro(esMaestro: true, permisos: 2, protegidos: 1).alcanceVisible,
        'Todos los ordinarios y 1 protegido',
      );
    });

    test('un Maestro SIN protegidos lo dice, en vez de callarlo', () {
      // Es un estado real —se le retiraron— y es exactamente lo que alguien necesita
      // ver antes de preguntarse por qué no puede abrir un sueldo.
      expect(
        miembro(esMaestro: true, permisos: 0).alcanceVisible,
        'Todos los ordinarios, ninguno protegido',
      );
    });

    test('a los demás se les cuentan sus permisos, con el singular bien', () {
      expect(miembro(esMaestro: false, permisos: 1).alcanceVisible, '1 permiso');
      expect(miembro(esMaestro: false, permisos: 4).alcanceVisible, '4 permisos');
    });

    test('y los protegidos se dicen aparte, no se suman al total', () {
      // LOS DOS NÚMEROS SON DOS COSAS: cuatro concesiones de las que una es
      // protegida. Si el texto dijera «5» estaría sumando lo que ya está contado.
      expect(
        miembro(esMaestro: false, permisos: 4, protegidos: 1).alcanceVisible,
        '4 permisos, 1 protegido',
      );

      expect(
        miembro(esMaestro: false, permisos: 6, protegidos: 2).alcanceVisible,
        '6 permisos, 2 protegidos',
      );
    });

    test('sin protegidos NO se añade «0 protegidos» al que no es Maestro', () {
      // Decir «4 permisos, 0 protegidos» es ruido: lo normal es no tener ninguno.
      expect(
        miembro(esMaestro: false, permisos: 4).alcanceVisible,
        '4 permisos',
      );
    });

    test('cero permisos se dice, no se calla', () {
      // Alguien con acceso y sin permisos entra y no puede hacer nada: es un estado
      // real y la lista tiene que delatarlo.
      expect(miembro(esMaestro: false, permisos: 0).alcanceVisible, '0 permisos');
    });

    test('y en ningún caso aparece jerga', () {
      // El texto original era «6 + su rol»: sólo se entendía sabiendo que los
      // permisos de un Maestro no son filas.
      for (final m in [
        miembro(esMaestro: true, permisos: 6, protegidos: 6),
        miembro(esMaestro: false, permisos: 3, protegidos: 1),
      ]) {
        expect(m.alcanceVisible, isNot(contains('rol')));
        expect(m.alcanceVisible, isNot(contains('+')));
      }
    });
  });
}

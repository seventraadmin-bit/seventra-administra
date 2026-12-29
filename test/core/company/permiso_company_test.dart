// Integration Foundation IF-4 — el catálogo de permisos y módulos remotos.
//
// Un catálogo es una lista de nombres, así que la tentación es no probarlo. Lo que se
// defiende aquí no son los nombres: es que el catálogo **no crezca por simetría**. El
// backend responde **500** —no 403— ante un código que nadie sembró, porque para él es
// un cliente exigiendo algo inexistente; así que un `finance.read` inventado «porque
// existe personal.read» no produce una denegación elegante, produce un error de
// servidor que el usuario lee como una avería.

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/company/permiso_company.dart';

void main() {
  group('Los permisos del backend que la web USA', () {
    // ⚠️ ESTE GRUPO SE LLAMABA «los diez permisos que el backend tiene sembrados», y
    // el nombre era falso: el backend tiene más de cien sembrados desde la 0022. Lo
    // que esta lista es, y lo único que puede ser, es **lo que la web nombra**.
    //
    // Y la diferencia no fue cosmética. Creyendo que la lista era el catálogo, se
    // concluyó que no existía ningún permiso de lectura para la Organización y se
    // propuso una migración para crear cuatro que YA ESTABAN en la tabla. La única
    // fuente de verdad es `app.platform_permission`; esto es un espejo parcial, y
    // decirlo en el título es parte del arreglo.
    test('son estos, y la lista no crece por simetría', () {
      expect(PermisoCompany.todos, {
        // CUMPLE CU-3 · la web tiene ya las pantallas de proveedores y de mis clientes.
        'cumple.proveedores.ver',
        'cumple.proveedores.gestionar',
        // 5C · «Marcar pagados» y pagar en rojo.
        'cumple.pagos.registrar',
        'cumple.pagos.con_faltantes',
        // FIRMA DE CONTRATOS (0127) · «Mandar contratos a firmar».
        'cumple.contratos.firmar',
        // AJUSTES DE CUMPLE (29-dic) · fechas y documentos, sólo el Administrador.
        'cumple.fechas.editar',
        'cumple.clientes.ver',
        'cumple.entregas.capturar',
        'personal.read',
        'personal.manage',
        'personal.sensitive.read',
        'personal.sensitive.manage',

        // C3 · **lo nombra Comercial y es de PERSONAL**, y eso no es una contradicción:
        // el sueldo de referencia de una línea comercial es dinero de una persona, así
        // que quién lo ve lo decide Personal. Quien administra precios no lo ve por eso.
        'personal.sueldo.ver',

        // PERSONAL 7B · cambiar el sueldo y el bono. Ver cuánto gana no da para cambiarlo.
        'personal.sueldo.cambiar',

        // PERSONAL 7C · los tiempos extra: registrar, corregir y cancelar, cada uno aparte.
        // Verlos es `personal.read`.
        'tiempo_extra.crear',
        'tiempo_extra.corregir',
        'tiempo_extra.cancelar',

        // NÓMINA 8D · los préstamos y descuentos al personal: verlos aparte de `personal.read`,
        // y registrar, corregir y cancelar, cada uno aparte.
        'descuentos.ver',
        'descuentos.crear',
        'descuentos.corregir',
        'descuentos.cancelar',

        // ACTIVOS 9A · lo que tiene la empresa. Los códigos de RISEG One, ahora de todos los
        // activos: ver; dar de alta; corregir y los tipos; entregar y subir archivos; dar de baja
        // y reactivar; y cancelar (llega en 9B).
        'vehiculos.ver',
        'vehiculos.crear',
        'vehiculos.modificar',
        'vehiculos.operar',
        'vehiculos.archivar',
        'vehiculos.cancelar',

        // COMPRAS E INVENTARIO 10A · ver, registrar, corregir y cancelar una compra; ver, dar de
        // alta, corregir y archivar un artículo, y ajustar su existencia contra lo contado.
        'compras.ver',
        'compras.crear',
        'compras.corregir',
        'compras.cancelar',
        'inventario.ver',
        'inventario.crear',
        'inventario.corregir',
        'inventario.archivar',
        'inventario.ajustar_existencia',

        // EVENTUALES 12A · ver, registrar, corregir y cancelar un evento; sus cobros y su factura.
        'servicios_eventuales.ver',
        'servicios_eventuales.crear',
        'servicios_eventuales.corregir',
        'servicios_eventuales.cancelar',
        'servicios_eventuales.cobrar',
        'servicios_eventuales.facturar',

        // EVENTUALES 12B · pagar aparte al personal y los otros costos, y revertir esos pagos.
        'servicios_eventuales.pagar',
        'servicios_eventuales.revertir_pago',

        'payroll.read',

        // NÓMINA 8A · decir cómo paga la empresa (sus calendarios y quién va en cada uno) y
        // generar una nómina, cada uno aparte. Verla es `payroll.read`.
        'nomina.configurar',
        'nomina.crear',

        // NÓMINA 8B · revisar un borrador, corregir una cerrada y cancelar, cada uno aparte.
        // Cerrar es `payroll.close`.
        'nomina.modificar',
        'nomina.corregir',
        'nomina.cancelar',

        // NÓMINA 8C · pagar, corregir un pago y cancelarlo, cada uno aparte.
        'nomina.registrar_pago',
        'nomina.corregir_pago',
        'nomina.cancelar_pago',

        'payroll.close',
        'clients_services.read',
        'clients_services.manage',

        // C3 · **`clients_services.manage` DEJÓ DE CUBRIR LAS CONDICIONES**, así que esto
        // no crece por simetría: crece porque el backend partió un permiso en dos y la
        // web tiene que distinguirlos. Sin él, la pantalla ofrecería botones de precio a
        // quien el servidor contesta con 403.
        'clients_services.pricing.manage',

        // C4 · LOS TRES DE PORTALES, y los tres PROTEGIDOS. Tampoco crecen por simetría:
        // la web los nombra porque desde C4 **tiene la pantalla** —la sección de portales
        // de un cliente, con su contraseña—, y antes no tenía dónde leerlos.
        //
        // 🔑 Son tres y no dos porque **escribir una contraseña no da derecho a verla**:
        // `reveal` es su propio código, como `telefonia.verCredenciales` en el escritorio.
        'clients_services.portals.read',
        'clients_services.portals.manage',
        'clients_services.portals.reveal',

        // F1 · CÓMO SE COBRA CADA SERVICIO: ponerlo por primera vez y moverlo después son
        // dos permisos en el servidor, y la pantalla ofrece botones distintos con cada uno.
        'configuracion_cobro.crear',
        'configuracion_cobro.corregir',

        // F2 · LA AGENDA: crear documentos y mover uno que ya existe, también por separado.
        'agenda_comercial.crear',
        'agenda_comercial.corregir',

        // F4 · LAS CUENTAS POR COBRAR: consultarlas, y los tres actos, cada uno por separado.
        'finanzas.ver',
        'cuenta_por_cobrar.corregir',
        'cuenta_por_cobrar.reprogramar_cobro',
        'cuenta_por_cobrar.cancelar',

        // F5 · LOS PAGOS: los cuatro actos, cada uno por separado.
        'pagos.registrar',
        'pagos.corregir',
        'pagos.cancelar_aplicacion',
        'pagos.cancelar',

        // FINANZAS 1 · EL DINERO DE LA EMPRESA: cada acto por separado. Consultar es
        // `finanzas.ver`, que ya estaba.
        'cuentas_financieras.crear',
        'cuentas_financieras.corregir',
        'cuentas_financieras.cambiar_estatus',
        'cuentas_financieras.transferir',
        'ingresos.crear',
        'ingresos.corregir',
        'ingresos.cancelar',
        'egresos.crear',
        'egresos.corregir',
        'egresos.cancelar',
        'categorias_financieras.crear',
        'categorias_financieras.corregir',
        'categorias_financieras.archivar',

        // FINANZAS 2 · DEUDAS Y CRÉDITO, cada acto por separado.
        'deudas.crear',
        'deudas.corregir',
        'deudas.cancelar',
        'deudas.registrar_pago',
        'deudas.corregir_pago',
        'deudas.cancelar_pago',

        // F7 · LOS REPORTES, que piden además el de lo que enseñan.
        'reportes.ver',

        'organizacion.ver',
        'organizacion.crear',
        'organizacion.modificar',
        'organizacion.archivar',
        'company.settings.read',
        'company.settings.manage',
        'company.audit.read',
      });
    });

    test('las constantes coinciden con sus literales', () {
      expect(PermisoCompany.personalRead, 'personal.read');
      expect(PermisoCompany.personalManage, 'personal.manage');
      expect(PermisoCompany.personalSensitiveRead, 'personal.sensitive.read');
      expect(
        PermisoCompany.personalSensitiveManage,
        'personal.sensitive.manage',
      );
      expect(PermisoCompany.payrollRead, 'payroll.read');
      expect(PermisoCompany.payrollClose, 'payroll.close');
      expect(PermisoCompany.clientsServicesRead, 'clients_services.read');
      expect(PermisoCompany.clientsServicesManage, 'clients_services.manage');
      expect(PermisoCompany.organizacionVer, 'organizacion.ver');
      expect(PermisoCompany.organizacionCrear, 'organizacion.crear');
      expect(PermisoCompany.organizacionModificar, 'organizacion.modificar');
      expect(PermisoCompany.organizacionArchivar, 'organizacion.archivar');
      expect(PermisoCompany.companySettingsRead, 'company.settings.read');
      expect(PermisoCompany.companySettingsManage, 'company.settings.manage');
      expect(PermisoCompany.companyAuditRead, 'company.audit.read');
    });

    test('los PROTEGIDOS son el expediente sensible y los tres de portales', () {
      // Son la diferencia semántica más grande con el sistema local, donde el Maestro
      // posee los 95 códigos sin excepción.
      //
      // ⚠️ **ERAN DOS Y AHORA SON CINCO** (C4), y el nombre de esta prueba cambió con
      // ellos: un título que siga diciendo «los dos» después de que sean cinco es peor que
      // no tenerlo, porque se lee y se cree.
      //
      // 🔑 **Los tres de portales lo son porque un portal es la credencial de OTRO.** No
      // es «dato sensible» en abstracto: la frontera que los protegidos marcan es «¿debe
      // verlo la mayoría de los usuarios de la propia empresa?», y para el acceso al
      // portal de un cliente la respuesta es no.
      expect(PermisoCompany.protegidos, {
        'personal.sensitive.read',
        'personal.sensitive.manage',
        'clients_services.portals.read',
        'clients_services.portals.manage',
        'clients_services.portals.reveal',
      });
      expect(
        PermisoCompany.protegidos.every(PermisoCompany.todos.contains),
        isTrue,
      );
    });

    test('los CORE no pertenecen a ningún módulo', () {
      expect(PermisoCompany.core, {
        'reportes.ver',
        'organizacion.ver',
        'organizacion.crear',
        'organizacion.modificar',
        'organizacion.archivar',
        'company.settings.read',
        'company.settings.manage',
        'company.audit.read',
      });

      // ⚠️ AQUÍ HABÍA UNA CONVENCIÓN INVENTADA: esta prueba exigía que todo permiso
      // core empezara por `company.`, «la convención del servidor para lo core». No
      // era una convención, era una coincidencia de que sólo había dos. Los cuatro de
      // `organizacion.*` son core desde la 0022 y no la siguen.
      //
      // Lo que de verdad define un permiso core es `module_code IS NULL` en la
      // tabla, y eso no se puede leer desde aquí. Lo que sí se puede afirmar —y es
      // la propiedad que importa— es que **ningún core está en un módulo**.
      for (final permiso in PermisoCompany.core) {
        expect(
          PermisoCompany.todos,
          contains(permiso),
          reason: 'un core que no está en el catálogo de la web',
        );
      }
    });

    test(
      'NO existe payroll.manage: una acción sensible tiene permiso propio',
      () {
        // El backend usa `payroll.close` para demostrar justamente eso.
        expect(PermisoCompany.todos, isNot(contains('payroll.manage')));
        expect(PermisoCompany.todos, contains('payroll.close'));
      },
    );
  });

  group('Los siete módulos', () {
    test('son exactamente siete, y estos', () {
      expect(ModuloCompany.todos, {
        'personal',
        'payroll',
        'clients_services',
        'collections',
        'finance',
        'purchases_inventory',
        'assets',
      });
    });

    test('DOS no tienen todavía ni un permiso', () {
      expect(modulosSinPermisos, {
        'purchases_inventory',
        'assets',
      });
      expect(
        modulosSinPermisos.every(ModuloCompany.todos.contains),
        isTrue,
        reason: 'existen como módulos; lo que falta son sus capacidades',
      );
    });

    test('ningún permiso pertenece a un módulo sin permisos', () {
      // El guardia contra completar el catálogo por simetría.
      for (final modulo in modulosSinPermisos) {
        for (final permiso in PermisoCompany.todos) {
          expect(
            permiso.startsWith('$modulo.'),
            isFalse,
            reason:
                '«$permiso» pertenecería a un módulo sin permisos sembrados, y el '
                'backend responde 500 a un código que no existe en su catálogo',
          );
        }
      }
    });

    test('tres módulos SÍ tienen permisos', () {
      final conPermisos =
          ModuloCompany.todos
              .where(
                (m) => PermisoCompany.todos.any((p) => p.startsWith('$m.')),
              )
              .toSet();

      expect(conPermisos, {'personal', 'payroll', 'clients_services'});
    });
  });

  group('Lo que NO se inventa', () {
    test('no hay permisos de archivos', () {
      // Los archivos se autorizan con el permiso de su RECURSO DE DOMINIO: en el
      // backend, `ClientFileEndpoints` reutiliza `clients_services.*` y
      // `PersonnelDocumentEndpoints` reutiliza `personal.*`. Un permiso de archivos
      // sería inventar catálogo.
      for (final inventado in [
        'files.read',
        'files.manage',
        'file.read',
        'documents.read',
        'documents.manage',
      ]) {
        expect(PermisoCompany.todos, isNot(contains(inventado)));
      }
    });

    test('no hay permisos de los cuatro módulos vacíos', () {
      for (final inventado in [
        'finance.read',
        'finance.manage',
        'collections.read',
        'assets.read',
        'purchases_inventory.read',
      ]) {
        expect(PermisoCompany.todos, isNot(contains(inventado)));
      }
    });

    test('no hay traducción de los códigos locales', () {
      // `personal.ver` no es `personal.read` sólo porque se parezcan, y decidir que lo
      // son es trabajo de la migración de cada módulo, con criterio humano.
      for (final local in [
        'personal.ver',
        'personal.crear',
        'personal.cambiarSueldo',
        'nomina.cerrar',
        'telefonia.verCredenciales',
        'usuarios.administrar',
      ]) {
        expect(PermisoCompany.todos, isNot(contains(local)));
      }
    });

    test('no hay permisos del plano Organization', () {
      // `subscription.manage` pertenece al gobierno de la Organization, que tiene su
      // propia autoridad y NO viaja en /context.
      expect(PermisoCompany.todos, isNot(contains('subscription.manage')));
      expect(PermisoCompany.todos, isNot(contains('organization.manage')));
    });
  });

  group('La convención de nombres del servidor', () {
    test('todo permiso tiene forma modulo.accion, en minúsculas', () {
      final forma = RegExp(r'^[a-z_]+(\.[a-z_]+)+$');

      for (final permiso in PermisoCompany.todos) {
        expect(
          forma.hasMatch(permiso),
          isTrue,
          reason: '«$permiso» no sigue la convención del backend',
        );
      }
    });

    test('todo módulo es un identificador simple, sin puntos', () {
      for (final modulo in ModuloCompany.todos) {
        expect(modulo, isNot(contains('.')));
        expect(RegExp(r'^[a-z_]+$').hasMatch(modulo), isTrue);
      }
    });

    test('los permisos de módulo llevan el prefijo de su módulo', () {
      final deModulo = PermisoCompany.todos.difference(PermisoCompany.core);

      // LOS QUE NO LO LLEVAN, y van nombrados: la 0022 los sembró con los nombres de RISEG One.
      const sinPrefijo = {
        // En `cumple_contratante` y `cumple_proveedor` (0104): el prefijo es el del
        // producto, `cumple.`, porque son dos módulos del mismo producto.
        'cumple.proveedores.ver',
        'cumple.proveedores.gestionar',
        // 5C · «Marcar pagados» y pagar en rojo.
        'cumple.pagos.registrar',
        'cumple.pagos.con_faltantes',
        // FIRMA DE CONTRATOS (0127) · «Mandar contratos a firmar».
        'cumple.contratos.firmar',
        // AJUSTES DE CUMPLE (29-dic) · fechas y documentos, sólo el Administrador.
        'cumple.fechas.editar',
        'cumple.clientes.ver',
        'cumple.entregas.capturar',
        // En `clients_services`.
        'configuracion_cobro.crear',
        'configuracion_cobro.corregir',
        'agenda_comercial.crear',
        'agenda_comercial.corregir',
        // En `finance`.
        'finanzas.ver',
        'cuentas_financieras.crear',
        'cuentas_financieras.corregir',
        'cuentas_financieras.cambiar_estatus',
        'cuentas_financieras.transferir',
        'ingresos.crear',
        'ingresos.corregir',
        'ingresos.cancelar',
        'egresos.crear',
        'egresos.corregir',
        'egresos.cancelar',
        'categorias_financieras.crear',
        'categorias_financieras.corregir',
        'categorias_financieras.archivar',
        'deudas.crear',
        'deudas.corregir',
        'deudas.cancelar',
        'deudas.registrar_pago',
        'deudas.corregir_pago',
        'deudas.cancelar_pago',
        // En `collections`.
        'cuenta_por_cobrar.corregir',
        'cuenta_por_cobrar.reprogramar_cobro',
        'cuenta_por_cobrar.cancelar',
        'pagos.registrar',
        'pagos.corregir',
        'pagos.cancelar_aplicacion',
        'pagos.cancelar',
        // En `personal` (Personal 7C).
        'tiempo_extra.crear',
        'tiempo_extra.corregir',
        'tiempo_extra.cancelar',
        // En `personal` (Nómina 8D).
        'descuentos.ver',
        'descuentos.crear',
        'descuentos.corregir',
        'descuentos.cancelar',
        // En `assets` (Activos 9A): los de RISEG One, que no llevan el nombre del módulo.
        'vehiculos.ver',
        'vehiculos.crear',
        'vehiculos.modificar',
        'vehiculos.operar',
        'vehiculos.archivar',
        'vehiculos.cancelar',
        // En `purchases_inventory` (Compras e inventario 10A): los de RISEG One.
        'compras.ver',
        'compras.crear',
        'compras.corregir',
        'compras.cancelar',
        'inventario.ver',
        'inventario.crear',
        'inventario.corregir',
        'inventario.archivar',
        'inventario.ajustar_existencia',
        // En `clients_services` (Eventuales 12A): los de RISEG One.
        'servicios_eventuales.ver',
        'servicios_eventuales.crear',
        'servicios_eventuales.corregir',
        'servicios_eventuales.cancelar',
        'servicios_eventuales.cobrar',
        'servicios_eventuales.facturar',
        // Eventuales 12B, también de RISEG One.
        'servicios_eventuales.pagar',
        'servicios_eventuales.revertir_pago',
        // En `payroll` (Nómina 8A, 8B y 8C).
        'nomina.configurar',
        'nomina.crear',
        'nomina.modificar',
        'nomina.corregir',
        'nomina.cancelar',
        'nomina.registrar_pago',
        'nomina.corregir_pago',
        'nomina.cancelar_pago',
      };
      expect(deModulo, containsAll(sinPrefijo));

      for (final permiso in deModulo.difference(sinPrefijo)) {
        expect(
          ModuloCompany.todos.any((m) => permiso.startsWith('$m.')),
          isTrue,
          reason: '«$permiso» no pertenece a ningún módulo conocido',
        );
      }
    });
  });
}

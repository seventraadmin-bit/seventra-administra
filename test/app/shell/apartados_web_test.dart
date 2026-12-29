import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/app/shell/apartados_web.dart';
import 'package:riseg_one/core/company/permiso_company.dart';

/// El registro único de la estructura de Administra en la nube.
///
/// ## Qué protege, que no es el orden del menú
///
/// Lo que de verdad se vigila son **dos propiedades**, y las dos producen fallos
/// silenciosos si se rompen:
///
///  1. **Cada módulo del servidor pertenece a exactamente un apartado.** Un módulo
///     huérfano haría que sus permisos salieran con su código crudo —«assets»— en
///     lugar de «Activos», y que nunca se mostraran porque ningún apartado dice si
///     está mudado.
///  2. **El grupo de permisos se llama como el apartado.** No por dos textos iguales
///     en dos archivos, sino porque **sale del mismo sitio**. Si alguien renombrara el
///     apartado y no el grupo, el menú diría una cosa y los permisos otra.
///
/// ## Lo que NO se fija
///
/// **No se exige la lista exacta de apartados.** Se acota el número, se afirma que los
/// nueve decididos están y en qué orden relativo, y se niega lo que la propiedad
/// prohíbe. Un décimo apartado es una decisión legítima y no tiene por qué romper
/// esto; lo que sí rompe es un módulo sin apartado.
void main() {
  group('Los apartados decididos están, y en orden', () {
    test('el número está acotado, no clavado', () {
      // Nueve hoy. La cota deja crecer sin que esta prueba se convierta en un
      // trámite, y sigue cazando una lista que se duplique por un mal `merge`.
      expect(apartados.length, greaterThanOrEqualTo(9));
      // 5C sumó «Pagos» de Cumple: quince.
      // CU-12 (27-dic-2026) sumó «Paquete para portales» del proveedor: diecisiete.
      expect(apartados.length, lessThanOrEqualTo(17));
    });

    test('los nueve están, en el orden del menú', () {
      const decididos = [
        'Inicio',
        'Organización',
        'Comercial',
        'Finanzas',
        'Personal',
        'Compras e inventario',
        'Activos',
        'Reportes',
        'Configuración',
      ];

      final nombres = apartados.map((a) => a.nombre).toList();

      // ORDEN RELATIVO, no posiciones absolutas: si mañana se intercala uno, lo que
      // importa es que Personal siga antes de Reportes, no que sea el quinto.
      var desde = 0;
      for (final nombre in decididos) {
        final donde = nombres.indexOf(nombre, desde);

        expect(
          donde,
          isNonNegative,
          reason: 'Falta el apartado «$nombre», o quedó fuera de orden.',
        );

        desde = donde + 1;
      }
    });

    test('ningún nombre se repite', () {
      final nombres = apartados.map((a) => a.nombre).toList();

      expect(nombres.toSet().length, nombres.length);
    });

    test('ninguna ruta se repite: es la clave de las Key de prueba', () {
      final rutas = apartados.map((a) => a.ruta).toList();

      expect(rutas.toSet().length, rutas.length);
    });
  });

  group('Cada módulo del servidor tiene exactamente un apartado', () {
    test('ninguno se queda huérfano', () {
      // ÉSTE ES EL FALLO SILENCIOSO QUE LA PRUEBA EXISTE PARA EVITAR: un módulo sin
      // apartado no tiene nombre legible ni forma de saber si está mudado, así que
      // sus permisos saldrían con el código crudo y nunca se mostrarían.
      final huerfanos = [
        for (final m in ModuloCompany.todos)
          if (apartadoDelModulo(m) == null) m,
      ];

      expect(
        huerfanos,
        isEmpty,
        reason:
            'Estos módulos del servidor no pertenecen a ningún apartado, así que sus '
            'permisos saldrían con su código: ${huerfanos.join(', ')}',
      );
    });

    test('ninguno pertenece a dos', () {
      final duenos = <String, List<String>>{};

      for (final a in apartados) {
        for (final m in a.modulos) {
          duenos.putIfAbsent(m, () => []).add(a.nombre);
        }
      }

      final compartidos = duenos.entries.where((e) => e.value.length > 1).toList();

      expect(
        compartidos,
        isEmpty,
        reason:
            'Un módulo con dos apartados haría que sus permisos se titularan de dos '
            'formas distintas según quién pregunte: '
            '${compartidos.map((e) => '${e.key} → ${e.value.join(" y ")}').join('; ')}',
      );
    });

    test('los apartados del NÚCLEO no reclaman ningún módulo', () {
      // Dashboard, Organización, Reportes y Configuración no dependen de nada
      // contratado. Si uno reclamara un módulo, apagarlo escondería la estructura o
      // la auditoría, que son core.
      for (final nombre in [
        'Inicio',
        'Organización',
        'Reportes',
        'Configuración',
      ]) {
        final a = apartados.firstWhere((x) => x.nombre == nombre);

        expect(a.modulos, isEmpty, reason: '«$nombre» es del núcleo.');
      }
    });
  });

  group('El grupo de permisos se llama como el apartado', () {
    test('las dos uniones decididas para la nube', () {
      // No es que dos textos coincidan: es que el nombre SALE del apartado. Si
      // alguien renombrara el menú, esto cambiaría con él.
      expect(
        nombreDelGrupoDePermisos(ModuloCompany.purchasesInventory),
        'Compras e inventario',
      );
      expect(nombreDelGrupoDePermisos(ModuloCompany.assets), 'Activos');
    });

    test('nómina se agrupa bajo Personal, y cobranza bajo Finanzas', () {
      // El servidor tiene siete módulos y el menú nueve apartados: dos apartados
      // cubren dos módulos cada uno. Los permisos de nómina se buscan en Personal.
      expect(nombreDelGrupoDePermisos(ModuloCompany.payroll), 'Personal');
      expect(nombreDelGrupoDePermisos(ModuloCompany.collections), 'Finanzas');
    });

    test('el núcleo tiene su propio título', () {
      expect(nombreDelGrupoDePermisos(null), 'Núcleo de la empresa');
    });

    test('un módulo DESCONOCIDO se muestra con su código, no se oculta', () {
      // Si el servidor sembrara uno nuevo, aparecería feo —visible, corregible— en
      // vez de desaparecer con sus permisos dentro.
      expect(nombreDelGrupoDePermisos('modulo_nuevo'), 'modulo_nuevo');
    });
  });

  group('Qué permisos se muestran hoy', () {
    test('el NÚCLEO siempre, porque no depende de nada contratado', () {
      expect(permisosVisiblesDe(null), isTrue);
    });

    test('los de un módulo se muestran si y sólo si tiene pantalla', () {
      // ⚠️ **ESTA PRUEBA ESPERABA QUE LA LISTA ESTUVIERA VACÍA**, y era verdad mientras
      // lo único mudado fuera el núcleo. C1 mudó `clients_services` y la prueba se puso
      // roja por un cambio **correcto**, que es justo lo que la regla de este proyecto
      // prohíbe: «una prueba nunca se fija a un total global NI A UNA LISTA EXACTA».
      //
      // Así que lo que se afirma ahora es la **propiedad** —«se muestran los permisos de
      // un módulo cuando ese módulo tiene pantalla»— que no hay que actualizar al mudar
      // el siguiente. Un cero que se mantuviera solo tampoco protegía nada: cazaba el
      // caso contrario —permisos visibles sin pantalla— sólo porque todavía no había
      // ninguno visible.
      for (final m in ModuloCompany.todos) {
        expect(
          permisosVisiblesDe(m),
          apartadoDelModulo(m)?.mudado ?? false,
          reason:
              'Los permisos de «$m» no siguen a su pantalla. Mostrarlos sin ella haría '
              'que conceder uno no surtiera efecto, y una casilla que se marca sin '
              'hacer nada es peor que una que no está.',
        );
      }
    });

    test('hoy se muestran los de Clientes y servicios, y NO los de todos', () {
      final visibles = [
        for (final m in ModuloCompany.todos)
          if (permisosVisiblesDe(m)) m,
      ];

      // LO OBLIGATORIO SÍ SE EXIGE: C1 mudó la pestaña de Clientes, así que sus permisos
      // tienen que salir en el panel — si no, el Maestro no podría concederlos.
      expect(visibles, contains(ModuloCompany.clientsServices));

      // Y LA RED DE LA RED: que NO salgan todos. Sin esto, un `permisosVisiblesDe` que
      // devolviera siempre `true` pasaría las dos pruebas de este grupo.
      //
      // ⚠️ DESDE LA ETAPA 10 YA SALEN TODOS: Compras e inventario era el último módulo sin
      // pantalla. La red que queda es la prueba de arriba (cada módulo sigue a su apartado) y
      // la de abajo (un módulo desconocido no sale).
      expect(visibles, unorderedEquals(ModuloCompany.todos));
    });

    test('un módulo DESCONOCIDO no se muestra', () {
      // Fail-closed: lo que no está declarado no se enseña.
      expect(permisosVisiblesDe('modulo_nuevo'), isFalse);
    });
  });

  group('Las pestañas', () {
    test('un apartado está mudado si y sólo si tiene una pestaña mudada', () {
      for (final a in apartados) {
        expect(
          a.mudado,
          a.pestanas.any((p) => p.mudada),
          reason: '«${a.nombre}» discrepa entre `mudado` y sus pestañas.',
        );
      }
    });

    test('Organización lleva las del escritorio en su orden, y las cuentas bancarias', () {
      // EL ORDEN ES EL DEL ESCRITORIO, y es lo que esta prueba fija: ahí Empresa va
      // primero aunque todavía no tenga pantalla. Reordenarlas «para que la mudada
      // quede al principio» rompería el parecido que la mudanza persigue.
      final org = apartados.firstWhere((a) => a.nombre == 'Organización');

      expect(org.pestanas.map((p) => p.nombre), [
        'Empresa',
        'Sucursales',
        'Puestos',
        'Áreas',
        // F1 · SÓLO DE LA WEB, y al final: es donde se cobra a los clientes.
        'Cuentas bancarias',
      ]);

      // ⚠️ ACTUALIZADA AL MUDAR EMPRESA, y es la última vez que este renglón se mueve:
      // **Organización ya está mudada COMPLETA**. Antes afirmaba
      // `['sucursales', 'puestos', 'areas']` con Empresa en la otra lista.
      //
      // Se sigue afirmando la PROPIEDAD y no el número: todas las pestañas están
      // mudadas, y por tanto **ninguna** queda pendiente. Decir «las cuatro» y nada
      // más dejaría pasar que apareciera una quinta sin pantalla.
      expect(
        org.pestanas.where((p) => p.mudada).map((p) => p.id),
        ['empresa', 'sucursales', 'puestos', 'areas', 'cuentas'],
      );

      expect(org.pestanas.where((p) => !p.mudada), isEmpty);

      // Y las dos listas juntas son todas: ninguna pestaña se queda sin clasificar.
      expect(org.pestanasMudadas.length, org.pestanas.length);
    });

    test('Comercial lleva las TRES del escritorio sin la Agenda, en su orden', () {
      // EL ESCRITORIO TIENE CUATRO —Clientes, Servicios, Agenda y Eventuales— y aquí
      // van tres. No es una pérdida: la Agenda es «Documentos por emitir», depende de
      // la configuración de cobro y del documento emitido, y eso es 5D.11. Su pestaña
      // está en Finanzas, y esta prueba fija las dos mitades de esa decisión —que aquí
      // NO esté y que allá SÍ— para que no vuelva a quedar en dos sitios ni en ninguno.
      // ⚠️ **NO SE CLAVA LA LISTA EXACTA**, que en esta suite ya rompió pruebas trece
      // veces: se exige que las tres obligatorias estén **en ese orden relativo**, se
      // niega lo que la decisión prohíbe —la Agenda— y se acota el número. Una pestaña
      // nueva de Comercial es una decisión legítima; la Agenda aquí, no.
      final comercial = apartados.firstWhere((a) => a.nombre == 'Comercial');
      final ids = comercial.pestanas.map((p) => p.id).toList();

      expect(ids, containsAllInOrder(['clientes', 'servicios', 'eventuales']));
      expect(ids.length, lessThanOrEqualTo(5));

      // LA AGENDA NO ESTÁ AQUÍ, por ningún nombre.
      expect(ids, isNot(contains('agenda')));
      expect(
        comercial.pestanas.map((p) => p.nombre),
        isNot(contains('Agenda')),
      );

      // ✅ C2 — SERVICIOS YA TIENE PANTALLA. Estuvo con «Próximamente» desde C1 y se
      // encendió al cerrar C2: listado, alta, catálogo de tipos y expediente.
      final servicios = comercial.pestanas.firstWhere((p) => p.id == 'servicios');

      expect(servicios.nombre, 'Servicios');
      expect(servicios.mudada, isTrue);
      expect(servicios.permiso, PermisoCompany.clientsServicesRead);

      // ✅ EVENTUALES 12A — YA TIENE PANTALLA, con su propio permiso de ver: quien ve
      // Servicios no por eso ve lo que se cobra en un evento.
      final eventuales = comercial.pestanas.firstWhere((p) => p.id == 'eventuales');

      expect(eventuales.nombre, 'Eventuales');
      expect(eventuales.mudada, isTrue);
      expect(eventuales.permiso, PermisoCompany.eventualesVer);
    });

    test('la Agenda está en Finanzas y pide el permiso que piden sus rutas', () {
      final finanzas = apartados.firstWhere((a) => a.nombre == 'Finanzas');
      final agenda = finanzas.pestanas.firstWhere((p) => p.id == 'agenda');

      expect(agenda.nombre, 'Agenda');
      expect(agenda.mudada, isTrue);
      expect(finanzas.mudado, isTrue);

      // EL DE COMERCIAL: la agenda sale de los servicios y de cómo se cobran.
      expect(agenda.permiso, PermisoCompany.clientsServicesRead);
    });

    test('Cuentas por cobrar pide el de Finanzas, y no el de Comercial', () {
      final finanzas = apartados.firstWhere((a) => a.nombre == 'Finanzas');

      List<String> vistas(Set<String> permisos) => [
        for (final p in pestanasPara(finanzas, esMaestro: false, permisos: permisos)) p.id,
      ];

      expect(vistas({PermisoCompany.clientsServicesRead}), ['agenda']);
      expect(vistas({PermisoCompany.finanzasVer}), contains('cuentas-por-cobrar'));
      expect(vistas({PermisoCompany.finanzasVer}), isNot(contains('agenda')));
    });

    test('los tres actos de una cuenta por cobrar van cada uno con su permiso', () {
      final actos = {
        PermisoCompany.cuentaPorCobrarReprogramarCobro: puedeAnotarPromesas,
        PermisoCompany.cuentaPorCobrarCorregir: puedeCorregirCuentasPorCobrar,
        PermisoCompany.cuentaPorCobrarCancelar: puedeCancelarCuentasPorCobrar,
      };

      for (final suyo in actos.keys) {
        for (final MapEntry(key: permiso, value: puede) in actos.entries) {
          expect(puede({suyo}), permiso == suyo, reason: '$suyo → $permiso');
        }
      }
    });

    test('Pagos y Complementos se consultan con el de Finanzas, y cada acto va con el suyo', () {
      final finanzas = apartados.firstWhere((a) => a.nombre == 'Finanzas');

      for (final id in ['pagos', 'complementos']) {
        final pestana = finanzas.pestanas.firstWhere((p) => p.id == id);

        expect(pestana.mudada, isTrue);
        expect(pestana.permiso, PermisoCompany.finanzasVer);
      }

      final actos = {
        PermisoCompany.pagosRegistrar: puedeRegistrarPagos,
        PermisoCompany.pagosCorregir: puedeCorregirPagos,
        PermisoCompany.pagosCancelarAplicacion: puedeQuitarPagosDeUnaCuenta,
        PermisoCompany.pagosCancelar: puedeCancelarPagos,
      };

      for (final suyo in actos.keys) {
        for (final MapEntry(key: permiso, value: puede) in actos.entries) {
          expect(puede({suyo}), permiso == suyo, reason: '$suyo → $permiso');
        }
      }
    });

    // FINANZAS 3 — regla del dueño (17-dic-2026): Resumen y Planeación van primero, y
    // quien sólo ve Finanzas entra al Resumen.
    test('Resumen y Planeación van primero y se ven con el de Finanzas', () {
      final finanzas = apartados.firstWhere((a) => a.nombre == 'Finanzas');

      expect([for (final p in finanzas.pestanas.take(2)) p.id], ['resumen', 'planeacion']);
      for (final p in finanzas.pestanas.take(2)) {
        expect(p.mudada, isTrue);
        expect(p.permiso, PermisoCompany.finanzasVer);
      }
      expect(
        primeraDisponible(
          pestanasPara(finanzas, esMaestro: false, permisos: {PermisoCompany.finanzasVer}),
        )?.id,
        'resumen',
      );
    });

    test('el dinero se consulta con el de Finanzas, y cada acto va con el suyo', () {
      final finanzas = apartados.firstWhere((a) => a.nombre == 'Finanzas');

      for (final id in ['ingresos', 'egresos', 'bancos-y-efectivo', 'categorias']) {
        final pestana = finanzas.pestanas.firstWhere((p) => p.id == id);

        expect(pestana.mudada, isTrue);
        expect(pestana.permiso, PermisoCompany.finanzasVer);
      }

      final actos = <String, bool Function(Set<String>)>{
        PermisoCompany.cuentasFinancierasCrear: (p) => loQuePuedeConLasCuentas(p).agregar,
        PermisoCompany.cuentasFinancierasCorregir: (p) => loQuePuedeConLasCuentas(p).corregir,
        PermisoCompany.cuentasFinancierasCambiarEstatus:
            (p) => loQuePuedeConLasCuentas(p).cambiarEstatus,
        PermisoCompany.cuentasFinancierasTransferir:
            (p) => loQuePuedeConLasCuentas(p).transferir,
        PermisoCompany.ingresosCrear: (p) => loQuePuedeConLosIngresos(p).registrar,
        PermisoCompany.ingresosCorregir: (p) => loQuePuedeConLosIngresos(p).corregir,
        PermisoCompany.ingresosCancelar: (p) => loQuePuedeConLosIngresos(p).cancelar,
        PermisoCompany.egresosCrear: (p) => loQuePuedeConLosEgresos(p).registrar,
        PermisoCompany.egresosCorregir: (p) => loQuePuedeConLosEgresos(p).corregir,
        PermisoCompany.egresosCancelar: (p) => loQuePuedeConLosEgresos(p).cancelar,
        PermisoCompany.categoriasFinancierasCrear: (p) => loQuePuedeConLasCategorias(p).crear,
        PermisoCompany.categoriasFinancierasCorregir:
            (p) => loQuePuedeConLasCategorias(p).corregir,
        PermisoCompany.categoriasFinancierasArchivar:
            (p) => loQuePuedeConLasCategorias(p).archivar,
      };

      for (final suyo in actos.keys) {
        for (final MapEntry(key: permiso, value: puede) in actos.entries) {
          expect(puede({suyo}), permiso == suyo, reason: '$suyo → $permiso');
        }
      }
    });

    test('un reporte pide los DOS permisos, y su rótulo se pinta aunque vaya solo', () {
      final reportes = apartados.firstWhere((a) => a.nombre == 'Reportes');

      List<String> suyas(Set<String> permisos) => [
        for (final p in pestanasPara(reportes, esMaestro: false, permisos: permisos)) p.id,
      ];

      expect(suyas({PermisoCompany.reportesVer}), isEmpty);
      expect(suyas({PermisoCompany.finanzasVer}), isEmpty);
      expect(suyas({PermisoCompany.reportesVer, PermisoCompany.finanzasVer}), ['general', 'finanzas']);

      // 13C: Personal y Patrimonio piden ver Personal; Operación, cualquiera de sus módulos.
      expect(suyas({PermisoCompany.reportesVer, PermisoCompany.personalRead}), ['personal', 'patrimonio']);
      expect(suyas({PermisoCompany.reportesVer, PermisoCompany.inventarioVer}), ['operacion']);
      expect(suyas({PermisoCompany.reportesVer, PermisoCompany.eventualesVer}), ['operacion']);
      expect(suyas({PermisoCompany.inventarioVer, PermisoCompany.personalRead}), isEmpty);

      expect(reportes.pintaRotulos(reportes.pestanas), isTrue);
      expect(reportes.pintaRotulos(const []), isFalse);

      // LOS DEMÁS NO: una sola pestaña sigue sin pintarse.
      final config = apartados.firstWhere((a) => a.nombre == 'Configuración');
      expect(config.pintaRotulos([config.pestanas.first]), isFalse);
    });

    test('Configuración lleva Usuarios, Auditoría y Días festivos, con sus exigencias', () {
      final config = apartados.firstWhere((a) => a.nombre == 'Configuración');

      expect(
        config.pestanas.map((p) => p.nombre),
        ['Usuarios', 'Auditoría', 'Días festivos', 'Empresas y plan', 'Cumple: fechas y documentos', 'Mis correos de Cumple'],
      );

      // CU-9 · MIS CORREOS DE CUMPLE: de quien tiene la sesión, y sólo con un permiso de Cumple
      // (esos permisos sólo los traen sus módulos).
      final correos = config.pestanas.firstWhere((p) => p.id == 'correos-cumple');
      expect(correos.algunoDe, [PermisoCompany.cumpleProveedoresVer, PermisoCompany.cumpleClientesVer]);
      expect(
        pestanasPara(config, esMaestro: true, permisos: {PermisoCompany.companyAuditRead}).map((p) => p.id),
        isNot(contains('correos-cumple')),
      );
      expect(
        pestanasPara(config, esMaestro: false, permisos: {PermisoCompany.cumpleClientesVer}).map((p) => p.id),
        contains('correos-cumple'),
      );

      // AJUSTES DE CUMPLE (29-dic) · lo ve quien ve a los proveedores; sólo el Administrador lo cambia.
      final ajustes = config.pestanas.firstWhere((p) => p.id == 'cumple-ajustes');
      expect(ajustes.permiso, PermisoCompany.cumpleProveedoresVer);
      expect(
        pestanasPara(config, esMaestro: false, permisos: {PermisoCompany.cumpleClientesVer}).map((p) => p.id),
        isNot(contains('cumple-ajustes')),
      );
      expect(
        pestanasPara(config, esMaestro: false, permisos: {PermisoCompany.cumpleProveedoresVer}).map((p) => p.id),
        contains('cumple-ajustes'),
      );
      expect(puedeEditarFechasDeCumple({PermisoCompany.cumpleProveedoresVer}), isFalse);
      expect(puedeEditarFechasDeCumple({PermisoCompany.cumpleFechasEditar}), isTrue);

      // ETAPA 14 · EMPRESAS Y PLAN ES DE LA ORGANIZACIÓN, no de la empresa: no pide un
      // permiso de Company y sólo se ofrece con la autoridad de la organización.
      final empresas = config.pestanas.firstWhere((p) => p.id == 'empresas');
      expect(empresas.deOrganizacion, isTrue);
      expect(empresas.permiso, isNull);
      expect(
        pestanasPara(config, esMaestro: true, permisos: PermisoCompany.todos)
            .map((p) => p.id),
        isNot(contains('empresas')),
      );
      expect(
        pestanasPara(
          config,
          esMaestro: true,
          permisos: PermisoCompany.todos,
          puedeAdministrarEmpresas: true,
        ).map((p) => p.id),
        contains('empresas'),
      );
      expect(esDeOrganizacion(config, 'empresas'), isTrue);
      expect(esDeOrganizacion(config, 'usuarios'), isFalse);
      expect(
        config.pestanas.firstWhere((p) => p.id == 'festivos').permiso,
        PermisoCompany.clientsServicesRead,
      );

      final usuarios = config.pestanas.firstWhere((p) => p.id == 'usuarios');
      final auditoria = config.pestanas.firstWhere((p) => p.id == 'auditoria');

      // USUARIOS ES DE MAESTRO: todas sus rutas lo exigen y a otro le responderían
      // 403, así que ofrecerla sería enseñar una puerta cerrada.
      expect(usuarios.soloMaestro, isTrue);
      expect(usuarios.permiso, isNull);

      // AUDITORÍA VA POR PERMISO, NO POR ROL, y la diferencia importa: se le puede
      // conceder a alguien que no administra el equipo.
      expect(auditoria.soloMaestro, isFalse);
      expect(auditoria.permiso, PermisoCompany.companyAuditRead);
    });

    test('Respaldo y Bóveda NO están, y no es un olvido', () {
      // El respaldo portable y la bóveda local son del producto de escritorio, donde
      // los datos viven en el disco de quien los usa. En la nube el respaldo es del
      // servidor.
      final config = apartados.firstWhere((a) => a.nombre == 'Configuración');
      final nombres = config.pestanas.map((p) => p.nombre).toList();

      expect(nombres, isNot(contains('Respaldo')));
      expect(nombres, isNot(contains('Bóveda')));
    });

    test('ninguna pestaña exige un permiso que no existe', () {
      // Un permiso mal tecleado no falla: simplemente no coincide nunca y la pestaña
      // no aparece — el peor fallo posible, porque parece una decisión.
      for (final a in apartados) {
        for (final p in a.pestanas) {
          for (final codigo in [p.permiso, p.ademas].nonNulls) {
            expect(
              PermisoCompany.todos,
              contains(codigo),
              reason:
                  'La pestaña «${p.nombre}» de «${a.nombre}» exige «$codigo», que no '
                  'está en el catálogo.',
            );
          }
        }
      }
    });

    test('ningún id de pestaña se repite dentro de su apartado', () {
      // El id es lo que se recuerda para volver a la pestaña elegida. Repetido,
      // volver abriría la otra.
      for (final a in apartados) {
        final ids = a.pestanas.map((p) => p.id).toList();

        expect(ids.toSet().length, ids.length, reason: 'En «${a.nombre}».');
      }
    });
  });

  group('Qué hacer con un apartado, según quién pregunta', () {
    final organizacion = apartados.firstWhere((a) => a.nombre == 'Organización');
    final configuracion = apartados.firstWhere((a) => a.nombre == 'Configuración');
    // EL INICIO SE MUDÓ EN LA ETAPA 13 y ya no queda ninguno sin mudar: el ejemplo es uno
    // inventado, con la misma forma que tuvieron todos antes de tener pantalla.
    const sinMudar = ApartadoDeAdministra(
      ruta: '/por-mudar',
      nombre: 'Por mudar',
      icono: Icons.hourglass_empty,
      modulos: {},
      pestanas: [PestanaDeApartado(id: 'x', nombre: 'X', mudada: false)],
    );

    test('un apartado SIN mudar NO APARECE, ni para el Maestro', () {
      // ⚠️ ESTA PRUEBA AFIRMABA «Próximamente», y el valor del enum ya no existe.
      //
      // Un apartado sin mudar salía en el menú con esa insignia y al abrirlo decía
      // «todavía se usa desde la aplicación de escritorio». Ese texto es INTERNO:
      // tiene sentido para RISEG, que es piloto y sí tiene escritorio, y ninguno para
      // un cliente nuevo. Lo vio el dueño probando con una cuenta de usuario, y la
      // decisión fue dejar de enseñar lo que no se puede abrir.
      //
      // Ni para el Maestro con todos los permisos: lo que falta no es permiso, es
      // pantalla.
      expect(
        queHacerCon(
          sinMudar,
          esMaestro: true,
          permisos: PermisoCompany.todos,
        ),
        QueHacerConElApartado.noAparece,
      );
    });

    test('y los DOS motivos de «no aparece» son indistinguibles a propósito', () {
      // Sin mudar, y mudado sin nada para esta persona. No se distinguen porque la
      // persona no puede hacer nada distinto en un caso y en el otro: la diferencia
      // es de nuestro calendario, no de su trabajo.
      expect(
        queHacerCon(sinMudar, esMaestro: true, permisos: PermisoCompany.todos),
        queHacerCon(configuracion, esMaestro: false, permisos: const {}),
      );
    });

    test('Organización NO APARECE con cero permisos', () {
      // ⚠️ ESTA PRUEBA AFIRMABA LO CONTRARIO —«se abre con sólo tener acceso»— con
      // esta razón: «leer la estructura basta con estar dentro de la empresa, y así lo
      // expone el servidor». La segunda mitad era cierta y era el defecto: el servidor
      // servía las listas y el expediente fiscal sin pedir ningún permiso, y se vio en
      // pantalla con un usuario de rol Usuario y cero permisos.
      //
      // Desde el 21 de octubre de 2026 las lecturas exigen `organizacion.ver` —la
      // estructura— y `company.settings.read` —el expediente—, así que el apartado no
      // tiene nada que ofrecer a quien no tiene ninguno de los dos.
      expect(
        queHacerCon(organizacion, esMaestro: false, permisos: const {}),
        QueHacerConElApartado.noAparece,
      );
    });

    test('y SÍ se abre con el permiso de consultar la estructura', () {
      // EL CONTRAPUNTO, para que lo de arriba no pase por «nunca aparece».
      expect(
        queHacerCon(
          organizacion,
          esMaestro: false,
          permisos: {PermisoCompany.organizacionVer},
        ),
        QueHacerConElApartado.seAbre,
      );
    });

    test('Configuración NO APARECE para quien no es Maestro ni lee auditoría', () {
      // ÉSTE ES EL CASO QUE NO SE PUEDE CONFUNDIR CON «Próximamente». El apartado
      // está mudado; lo que pasa es que no es para esta persona.
      expect(
        queHacerCon(configuracion, esMaestro: false, permisos: const {}),
        QueHacerConElApartado.noAparece,
      );
    });

    test('Configuración se abre para un Maestro', () {
      expect(
        queHacerCon(configuracion, esMaestro: true, permisos: const {}),
        QueHacerConElApartado.seAbre,
      );

      // Y le ofrece las dos: Usuarios por su rol, Auditoría porque un Maestro hereda
      // los permisos core.
      expect(
        pestanasPara(
          configuracion,
          esMaestro: true,
          permisos: {PermisoCompany.companyAuditRead},
        ).map((p) => p.id),
        ['usuarios', 'auditoria'],
      );
    });

    test('con sólo el permiso de auditoría se abre, y con UNA sola pestaña', () {
      // Alguien de cumplimiento puede leer la auditoría sin administrar el equipo.
      // Entonces Configuración existe para él y Usuarios no está.
      final pestanas = pestanasPara(
        configuracion,
        esMaestro: false,
        permisos: {PermisoCompany.companyAuditRead},
      );

      expect(
        queHacerCon(
          configuracion,
          esMaestro: false,
          permisos: {PermisoCompany.companyAuditRead},
        ),
        QueHacerConElApartado.seAbre,
      );

      expect(pestanas.map((p) => p.id), ['auditoria']);
    });

    test('un Maestro SIN el permiso de auditoría no ve esa pestaña', () {
      // En la práctica un Maestro lo hereda, pero la pestaña no lo da por hecho: lee
      // los permisos EFECTIVOS que calculó el servidor, no una regla propia.
      expect(
        pestanasPara(
          configuracion,
          esMaestro: true,
          permisos: const {},
        ).map((p) => p.id),
        ['usuarios'],
      );
    });

    test('ningún apartado mudado se queda sin pestañas para un Maestro', () {
      // Si pasara, el Maestro vería un apartado que no puede abrir — y con la regla
      // de arriba, ni lo vería. Sería un apartado invisible para todos.
      for (final a in apartados) {
        if (!a.mudado) continue;

        expect(
          pestanasPara(a, esMaestro: true, permisos: PermisoCompany.todos),
          isNotEmpty,
          reason: '«${a.nombre}» está mudado y nadie podría abrirlo.',
        );
      }
    });
  });

  group('El nombre del MÓDULO no es el del apartado', () {
    // ⚠️ ESTA DIFERENCIA LA CAZÓ LA SUITE COMPLETA, y por eso tiene su propio grupo.
    //
    // Al unificar los nombres en un solo archivo, la auditoría empezó a decir «Activó
    // el módulo Personal» cuando el hecho registrado era `module: payroll`. Eso es
    // FALSO: lo que se encendió fue Nómina. Son dos preguntas y tienen dos respuestas.

    // ⚠️ «la auditoría nombra el hecho exacto» SE MUDÓ a
    // `auditoria_legible_test.dart` el 19 de octubre de 2026, con el mapa de siete
    // etiquetas que vivía en este archivo. Ahora el nombre del módulo lo manda el
    // servidor —`moduleName` del catálogo—, así que la comparación correcta es contra
    // lo que el servidor manda, y eso sólo se puede hacer donde se inyecta.
    //
    // Lo que se queda aquí es la otra mitad: el apartado, que SÍ decide la web.

    test('el panel de permisos agrupa por apartado', () {
      expect(nombreDelGrupoDePermisos(ModuloCompany.payroll), 'Personal');
      expect(nombreDelGrupoDePermisos(ModuloCompany.collections), 'Finanzas');
    });

    test('TODOS los módulos tienen apartado, o sus permisos saldrían sin título', () {
      // La mitad que vive aquí: un módulo sin apartado haría que sus permisos se
      // titularan con el código crudo en el panel.
      //
      // Sustituye a «los siete módulos tienen nombre propio», que comprobaba el mapa
      // de etiquetas retirado. Esto es más fuerte: el apartado SÍ es decisión de la
      // web, así que su ausencia sí es un defecto de este archivo.
      final sinApartado = [
        for (final m in ModuloCompany.todos)
          if (apartadoDelModulo(m) == null) m,
      ];

      expect(
        sinApartado,
        isEmpty,
        reason:
            'Los permisos de estos módulos saldrían con su código como título: '
            '${sinApartado.join(', ')}',
      );
    });

    test('un módulo DESCONOCIDO se titula con su código, no se oculta', () {
      // Un módulo nuevo del servidor aparece feo y corregible, nunca desaparecido con
      // sus permisos dentro.
      expect(nombreDelGrupoDePermisos('modulo_nuevo'), 'modulo_nuevo');
    });
  });

  group('Las pestañas se muestran TODAS, mudadas o no', () {
    final organizacion = apartados.firstWhere((a) => a.nombre == 'Organización');

    test('Organización las enseña todas, en el orden del escritorio', () {
      // Mostrar sólo las dos que tienen pantalla haría pensar que el producto perdió
      // Empresa y Puestos. Aparecen, y al abrirlas se explica.
      //
      // ⚠️ ESTO SE MEDÍA CON CERO PERMISOS, y pasaba porque ninguna pestaña exigía
      // ninguno. Ahora las cuatro exigen el suyo, así que la prueba del ORDEN se mide
      // con los dos permisos de lectura: lo que se afirma aquí es el orden, no quién
      // las ve, y eso último tiene sus propias pruebas.
      expect(
        pestanasPara(
          organizacion,
          esMaestro: false,
          permisos: {
            PermisoCompany.organizacionVer,
            PermisoCompany.companySettingsRead,
          },
        ).map((p) => p.nombre),
        ['Empresa', 'Sucursales', 'Puestos', 'Áreas', 'Cuentas bancarias'],
      );
    });

    test('`pestanasPara` NO filtra por mudada, y se mide con las dos clases', () {
      // ⚠️ ESTA PRUEBA DEJÓ DE PODER USAR UN APARTADO REAL, y la versión anterior ya
      // decía qué hacer: «si TODAS están mudadas, cambia el apartado de ejemplo por
      // uno que tenga pestañas pendientes». Hoy **no hay ninguno**: Organización y
      // Configuración están completas y los demás apartados no tienen pestañas.
      //
      // Así que la mezcla la pone la prueba. Es más fuerte que antes, no más débil:
      // la propiedad —`pestanasPara` devuelve las dos clases, mudadas y no— se mide
      // sobre la función y deja de depender de que el producto esté a medias. Si
      // alguna vez alguien le añade un filtro por `mudada`, esto falla aunque ya no
      // quede ninguna pestaña pendiente en todo el producto.
      // El ícono se toma de un apartado real para no importar `material` sólo por
      // esto: aquí no se mide nada del ícono.
      final mezclado = ApartadoDeAdministra(
        ruta: '/ejemplo',
        nombre: 'Ejemplo',
        icono: organizacion.icono,
        modulos: const {},
        pestanas: const [
          PestanaDeApartado(id: 'con', nombre: 'Con pantalla', mudada: true),
          PestanaDeApartado(id: 'sin', nombre: 'Sin pantalla', mudada: false),
        ],
      );

      final suyas = pestanasPara(
        mezclado,
        esMaestro: false,
        permisos: const {},
      );

      expect(suyas.map((p) => p.id), ['con', 'sin']);
    });

    test('y hoy Organización las tiene TODAS mudadas, que es lo que cambió', () {
      // El hecho del producto, por separado de la propiedad de la función: la
      // pestaña Empresa dejó de ser un «Próximamente» al cerrarse el expediente.
      final suyas = pestanasPara(
        organizacion,
        esMaestro: false,
        permisos: const {},
      );

      expect(suyas.where((p) => !p.mudada), isEmpty);
    });

    test('la que exige rol o permiso SÍ se filtra, y no es lo mismo', () {
      // Una pestaña sin mudar se enseña y se explica —va a llegar—. Una que no te
      // toca no se enseña: no tenerla no es algo que esté por llegar.
      final configuracion = apartados.firstWhere((a) => a.nombre == 'Configuración');

      expect(
        pestanasPara(configuracion, esMaestro: false, permisos: const {}),
        isEmpty,
      );
    });
  });

  group('Quién puede EDITAR la configuración de la empresa', () {
    // La pregunta de los dos expedientes —empresa y sucursal—: los dos se LEEN con
    // sólo tener acceso a la Company y se EDITAN con `company.settings.manage`.
    //
    // VIVE EN ESTE ARCHIVO Y NO EN LA PANTALLA porque ninguna feature puede conocer
    // el catálogo de permisos, y las dos formas de saltárselo están cerradas por dos
    // guardias distintos: el literal lo caza «los literales del catálogo tienen un
    // dueño único» y el import de `PermisoCompany` lo caza «ninguna feature la
    // consume». Se intentó por los dos caminos y los dos fallaron.

    test('con el permiso sí, y sin él no', () {
      expect(
        puedeEditarLaConfiguracionDeLaEmpresa({
          PermisoCompany.companySettingsManage,
        }),
        isTrue,
      );

      expect(puedeEditarLaConfiguracionDeLaEmpresa(const {}), isFalse);
    });

    test('OTRO permiso no sirve, ni siquiera uno del mismo apartado', () {
      // `company.audit.read` es del mismo núcleo y de la misma pestaña vecina. Si
      // esto pasara, leer la auditoría daría permiso de reescribir el RFC.
      expect(
        puedeEditarLaConfiguracionDeLaEmpresa({
          PermisoCompany.companyAuditRead,
        }),
        isFalse,
      );
    });

    test('NO existe una puerta de Maestro en el cliente, y es deliberado', () {
      // EL BYPASS DEL MAESTRO DEJÓ DE SER INCONDICIONAL EN EL SERVIDOR, y los
      // permisos efectivos que llegan en `/context` YA incluyen lo que le toca por
      // ser Maestro. Añadir aquí un `|| esMaestro` sería reimplementar en el cliente
      // una regla que el servidor cambió, y las dos discreparían el día que un
      // permiso cambie de familia.
      //
      // La firma es la prueba: la función recibe **sólo permisos**. Si algún día
      // alguien le añade un `esMaestro`, esto deja de compilar y el diff obliga a
      // explicar por qué el cliente decide algo que el servidor ya decidió.
      expect(puedeEditarLaConfiguracionDeLaEmpresa, isA<bool Function(Set<String>)>());
    });

    test('y el permiso que exige es el del catálogo, no un texto parecido', () {
      // Se compara contra la constante y no contra `'company.settings.manage'`
      // escrito aquí: un literal en la prueba no cazaría una errata en el código,
      // porque la errata estaría en los dos sitios.
      expect(
        puedeEditarLaConfiguracionDeLaEmpresa({'company.settings.manage '}),
        isFalse,
        reason: 'Un permiso con un espacio de más no es el permiso.',
      );

      expect(PermisoCompany.core, contains(PermisoCompany.companySettingsManage));
    });
  });

  group('Por dónde se empieza', () {
    final organizacion = apartados.firstWhere((a) => a.nombre == 'Organización');

    test('Organización ahora SÍ empieza por Empresa, porque ya tiene pantalla', () {
      // ⚠️ ESTO CAMBIÓ DE RESULTADO AL MUDAR EMPRESA, y es el cambio que se quería:
      // antes `primeraDisponible` saltaba a Sucursales porque Empresa era un
      // «Próximamente», y abrir ahí habría recibido a todo el mundo con un aviso. Hoy
      // la primera de la lista y la primera disponible **coinciden**, así que entrar
      // a Organización abre Empresa, igual que en el escritorio.
      final suyas = pestanasPara(
        organizacion,
        esMaestro: true,
        permisos: PermisoCompany.todos,
      );

      expect(suyas.first.id, 'empresa');
      expect(primeraDisponible(suyas)?.id, 'empresa');
    });

    test('pero SALTA la que no tiene pantalla, y eso se mide aparte', () {
      // LA PROPIEDAD QUE EL CASO DE ARRIBA YA NO PUEDE MEDIR. Mientras Empresa estaba
      // pendiente, Organización servía de ejemplo de «la primera de la lista no es la
      // primera disponible»; al mudarse, las dos coinciden y el caso dejó de
      // distinguir entre las dos reglas.
      //
      // Se mide con una lista propia para que la regla siga vigilada **aunque no
      // quede ninguna pestaña pendiente en el producto**. Sin esto, cambiar
      // `primeraDisponible` por un `pestanas.first` pasaría la suite entera.
      const conPendienteAlFrente = [
        PestanaDeApartado(id: 'sin', nombre: 'Sin pantalla', mudada: false),
        PestanaDeApartado(id: 'con', nombre: 'Con pantalla', mudada: true),
      ];

      expect(primeraDisponible(conPendienteAlFrente)?.id, 'con');
    });

    test('sin ninguna mudada devuelve null, y no finge', () {
      // Quien llama no debería haber llegado ahí —`queHacerCon` ya lo dijo— y un
      // «primera de la lista» escondería ese error.
      const ninguna = [
        PestanaDeApartado(id: 'a', nombre: 'A', mudada: false),
        PestanaDeApartado(id: 'b', nombre: 'B', mudada: false),
      ];

      expect(primeraDisponible(ninguna), isNull);
    });

    test('la SESIÓN empieza en el Inicio, que ya tiene pantalla (etapa 13)', () {
      // Antes el Dashboard estaba sin pantalla y la sesión empezaba en Organización. Como
      // sale del MISMO registro, al mudarse el Inicio la sesión empezó ahí sin tocar la pantalla.
      final primero = primerApartadoConPantalla(
        esMaestro: true,
        permisos: PermisoCompany.todos,
      );

      expect(primero?.nombre, 'Inicio');
      expect(apartados.first.nombre, 'Inicio');
      expect(apartados.first.mudado, isTrue);
    });

    test('quien no es Maestro empieza en el Inicio SI puede consultar algo más', () {
      // ⚠️ ANTES DECÍA «también empieza en Organización», con cero permisos, porque
      // «su estructura se lee con sólo tener acceso». Eso era el defecto, no la
      // propiedad.
      expect(
        primerApartadoConPantalla(
          esMaestro: false,
          permisos: {PermisoCompany.organizacionVer},
        )?.nombre,
        'Inicio',
      );
    });

    test('y quien NO tiene ningún permiso no empieza en ninguna parte', () {
      // DEVUELVE NULO, Y NO FINGE. Un usuario con acceso a la empresa y cero permisos
      // no tiene nada que abrir, y el portón ya sabe qué hacer con eso: su propio
      // comentario dice que abrir el primero del menú es lo único que queda y que su
      // «Próximamente» lo explica.
      //
      // ES UN ESTADO REAL Y NUEVO: hasta hoy no existía, porque Organización se abría
      // para cualquiera. Lo que el dueño verá al probar con cero permisos.
      expect(
        primerApartadoConPantalla(esMaestro: false, permisos: const {}),
        isNull,
      );
    });
  });

  group('Las pestañas tienen ícono propio', () {
    // ⚠️ SIN ESTO TODAS SALÍAN CON EL ÍCONO DEL APARTADO, y Puestos enseñaba el mismo
    // edificio que Empresa: las dos parecían la misma cosa sin terminar. Lo cazó una
    // revisión en pantalla, no una prueba.
    test('ninguna pestaña de Organización repite el ícono de otra', () {
      final org = apartados.firstWhere((a) => a.nombre == 'Organización');
      final iconos = [for (final p in org.pestanas) p.icono];

      expect(iconos, everyElement(isNotNull));
      expect(
        iconos.toSet().length,
        iconos.length,
        reason: 'Dos pestañas con el mismo ícono se leen como la misma cosa.',
      );
    });

    test('y ninguna repite el del apartado que las contiene', () {
      for (final a in apartados) {
        for (final p in a.pestanas) {
          if (p.icono == null) continue;

          expect(
            p.icono,
            isNot(equals(a.icono)),
            reason:
                'La pestaña «${p.nombre}» usa el mismo ícono que «${a.nombre}», así '
                'que su aviso de «Próximamente» no se distingue del del apartado.',
          );
        }
      }
    });

    test('Organización ya no espera ninguna pestaña', () {
      // Cerró con el expediente de la empresa. Antes este renglón decía «sólo espera
      // Empresa»; se afirma el vacío y no una lista, así que una pestaña nueva sin
      // pantalla lo rompe en vez de colarse.
      final org = apartados.firstWhere((a) => a.nombre == 'Organización');

      expect(org.pestanas.where((p) => !p.mudada), isEmpty);
    });
  });

  // CU-3 · Un menú por producto: Administra, Cumple, o los dos.
  group('Los productos de la empresa', () {
    const verProveedores = {PermisoCompany.cumpleProveedoresVer};

    test('los módulos dicen qué productos tiene la empresa', () {
      expect(productosDeLaEmpresa({'cumple_contratante'}), {ProductoDelMenu.cumple});
      expect(productosDeLaEmpresa({'payroll', 'clients'}), {ProductoDelMenu.administra});
      expect(
        productosDeLaEmpresa({'payroll', 'cumple_contratante'}),
        {ProductoDelMenu.administra, ProductoDelMenu.cumple},
      );
      // Sin módulos, como antes: Administra.
      expect(productosDeLaEmpresa(const {}), {ProductoDelMenu.administra});
    });

    test('una empresa sólo de Cumple no ve Organización aunque sea Maestro', () {
      final org = apartados.firstWhere((a) => a.ruta == '/organizacion');
      expect(
        queHacerCon(org, esMaestro: true, permisos: const {}, productos: {ProductoDelMenu.cumple}),
        QueHacerConElApartado.noAparece,
      );
    });

    test('una empresa sólo de Administra no ve Proveedores aunque tenga el permiso', () {
      expect(
        queHacerCon(apartadoProveedores, esMaestro: false, permisos: verProveedores, productos: {ProductoDelMenu.administra}),
        QueHacerConElApartado.noAparece,
      );
      expect(
        queHacerCon(apartadoProveedores, esMaestro: false, permisos: verProveedores, productos: {ProductoDelMenu.cumple}),
        QueHacerConElApartado.seAbre,
      );
    });

    test('Configuración es de los dos productos', () {
      final configuracion = apartados.firstWhere((a) => a.ruta == '/configuracion');
      expect(configuracion.producto, ProductoDelMenu.ambos);
    });

    test('quien tiene sólo Cumple entra a su Inicio de Cumple, no a Configuración', () {
      final primero = primerApartadoConPantalla(
        esMaestro: true,
        permisos: PermisoCompany.todos,
        productos: {ProductoDelMenu.cumple},
      );
      expect(primero?.producto, ProductoDelMenu.cumple);
    });

    test('sin decir productos, todo sigue como antes: Cumple no se cuela', () {
      final primero = primerApartadoConPantalla(esMaestro: true, permisos: PermisoCompany.todos);
      expect(primero?.producto, ProductoDelMenu.administra);
    });
  });
}

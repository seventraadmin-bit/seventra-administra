// Integration Foundation IF-3 — los LÍMITES de la etapa, verificados sobre el árbol
// de código.
//
// IF-3 construye el motor de la Company remota **sin convertirlo en contexto visible
// del producto**. Es la misma transición deliberada que IF-2, y por el mismo motivo:
// los once módulos visibles siguen siendo locales y no dependen de la Company, así
// que un selector encima de ellos mentiría —se cambiaría de empresa y no cambiaría
// nada—. Estas pruebas impiden que la transición se suelde sin darse cuenta.
//
// SE IGNORAN LOS COMENTARIOS, y es el sexto tropiezo del proyecto con lo mismo: el
// backend lo tuvo tres veces con `COMMENT ON`, el guardia de `/api/v1` una y el de
// IF-2 otra. Un guardia que se dispara contra su propia explicación obliga a borrar
// la explicación, que es lo contrario de lo que se quiere.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/company/almacen_company_recordada.dart';
import 'package:riseg_one/core/company/company_ruta.dart';

/// Los archivos que IF-3 añade.
const List<String> _archivosDeIF3 = [
  'lib/core/company/company_remota.dart',
  'lib/core/company/company_api.dart',
  'lib/core/company/almacen_company_recordada.dart',
  'lib/core/company/gestor_de_company.dart',
  'lib/core/company/company_providers.dart',
  'lib/core/company/company_ruta.dart',
];

/// Cómo se reconoce, desde fuera, que un archivo habla de la Company remota.
const List<String> _simbolosDeCompany = [
  'CompanyDisponible',
  'CompanyContext',
  'EstadoCompany',
  'GestorDeCompany',
  'CompanyApi',
  'CompanyRuta',
  'AlmacenCompanyRecordada',
  'companyIdActivoProvider',
  'gestorDeCompanyProvider',
  'estadoCompanyProvider',
  'companyContextProvider',
  'core/company/',
];

void main() {
  String normalizar(String ruta) => ruta.replaceAll(r'\', '/');

  List<File> fuentesDeLib() =>
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
          .toList();

  /// El código sin las líneas de comentario. Ver la nota de cabecera.
  String sinComentarios(String fuente) => fuente
      .split('\n')
      .where((linea) => !linea.trimLeft().startsWith('//'))
      .join('\n');

  String codigoDe(String ruta) => sinComentarios(File(ruta).readAsStringSync());

  // =========================================================================
  group('El producto no conoce todavía la Company', () {
    test('el router, el shell y el arranque la ignoran por completo', () {
      for (final ruta in [
        'lib/app/router/app_router.dart',
        'lib/app/bootstrap.dart',
        'lib/app/shell/app_shell_screen.dart',
        'lib/app/shell/widgets/app_top_bar.dart',
        'lib/app/shell/widgets/app_sidebar.dart',
        'lib/app/shell/shell_permissions.dart',
        'lib/features/usuarios/presentation/auth/login_screen.dart',
      ]) {
        final codigo = codigoDe(ruta);

        for (final simbolo in _simbolosDeCompany) {
          expect(
            codigo,
            isNot(contains(simbolo)),
            reason:
                '$ruta no debe conocer «$simbolo»: hoy sus datos no dependen de '
                'la Company, y sugerir que sí lo hacen sería una mentira visible',
          );
        }
      }
    });

    test('SÓLO el controlador de sesión consume la capa de Company', () {
      // IF-5 — antes esto exigía que NINGUNA feature la consumiera. El cutover la
      // conectó, y lo que importa ahora es que la Company se resuelva en UN sitio:
      // si cada módulo la resolviera por su cuenta, dos pantallas podrían acabar
      // mirando empresas distintas en la misma sesión.
      //
      // M3 AÑADE LA PRIMERA DE LA MUDANZA, y usar `CompanyRuta` es justo lo correcto:
      // `AreasRepositorioHttp` **recibe** el `empresaId` en cada método y no lo
      // resuelve ni lo guarda. `CompanyRuta` tampoco —su propio doc lo dice: «no
      // guarda ninguna Company y no la lee de ningún estado global»—.
      //
      // Lo que esta prueba vigila es que nadie RESUELVA la Company por su cuenta.
      // Componer una ruta con la empresa que te pasaron no es eso; al contrario,
      // interpolarla a mano para no tocar este archivo habría roto el guardia del
      // dueño único del prefijo — el mismo problema por el otro lado.
      // EL PORTÓN WEB AÑADE DOS, y ninguno RESUELVE la empresa: `porton_web.dart`
      // observa el estado que `GestorDeCompany` publica y monta la pantalla que
      // corresponde, y `selector_de_empresa_screen.dart` recibe la lista ya
      // resuelta y llama a `cambiarA`. La resolución —`GET /companies`, la
      // preferencia recordada, el contexto— sigue ocurriendo en un solo sitio.
      //
      // Lo que esta prueba vigila no es «quién menciona Company», es quién decide
      // cuál es. Una pantalla que pinta la lista que le dieron no decide nada; de
      // hecho el selector **no comprueba si hay una sola empresa**, porque eso ya lo
      // resolvió el gestor antes de publicar que hay que elegir.
      //
      // SON RUTAS EXACTAS, NO LA CARPETA `features/usuarios/web/`.
      const permitidos = [
        'lib/features/usuarios/presentation/sesion_controller.dart',
        'lib/features/organizacion/web/datos/areas_repositorio_http.dart',
        'lib/features/usuarios/web/porton_web.dart',
        'lib/features/usuarios/web/selector_de_empresa_screen.dart',

        // M3 y 2A AÑADEN DOS REPOSITORIOS, y ninguno RESUELVE la empresa: **reciben**
        // el `empresaId` en cada método y lo componen con `CompanyRuta`, que tampoco
        // la guarda. Interpolar la ruta a mano para no tocar este archivo habría roto
        // el guardia del dueño único del prefijo — el mismo problema por el otro lado.
        'lib/features/organizacion/web/datos/puestos_repositorio_http.dart',
        'lib/features/organizacion/web/datos/sucursales_repositorio_http.dart',
        'lib/features/usuarios/web/datos/usuarios_repositorio_http.dart',

        // ESQUEMA 50 — los dos expedientes. Tampoco RESUELVE la empresa: recibe el
        // `empresaId` en cada método y lo compone con `CompanyRuta`.
        'lib/features/organizacion/web/datos/expedientes_repositorio_http.dart',

        // E1 AÑADE DOS, y la primera es la que hay que justificar.
        //
        // `empresas_web_screen.dart` es la pestaña Empresa: lista → ficha → editar.
        // **Tiene exactamente la forma del selector de empresa**, que esta misma
        // lista ya admite: recibe `disponibles` del marco —ya resuelta— y llama a
        // `cambiarA` cuando alguien toca otra fila. No descubre empresas, no lee la
        // preferencia recordada y no pide `GET /companies`: pedirla aquí habría sido
        // una segunda resolución, y dos pantallas podrían acabar mirando listas
        // distintas en la misma sesión.
        //
        // Y cuando el nombre comercial cambia, **le pide al gestor que revalide** en
        // vez de recomponer el contexto por su cuenta — otra vez: usar la resolución,
        // no hacerla.
        'lib/features/organizacion/web/presentation/empresas_web_screen.dart',

        // El del logotipo: **recibe** el `empresaId` y lo compone con `CompanyRuta`,
        // igual que los cinco repositorios de arriba.
        'lib/features/organizacion/web/datos/logotipo_repositorio_http.dart',

        // E1-B AÑADE DOS, y las dos son interfaz que ENSEÑA empresas sin resolver
        // ninguna.
        //
        // `tarjeta_de_empresa.dart` pinta una `CompanyDisponible` —nombre, razón
        // social, rol, logotipo— y no tiene ni una llamada: recibe la empresa y la
        // caché de logotipos por constructor, y lo que hace al pulsarla lo decide
        // quien la coloca.
        'lib/features/usuarios/web/tarjeta_de_empresa.dart',

        // C1 — la cartera comercial. **Recibe** el `empresaId` en cada método y lo
        // compone con `CompanyRuta`, exactamente igual que los seis repositorios de
        // arriba: no lee la preferencia recordada, no pide `GET /companies` y no publica
        // ningún contexto. Interpolar la ruta a mano para no tocar este archivo habría
        // roto el guardia del dueño único del prefijo — el mismo problema por el otro
        // lado.
        'lib/features/comercial/web/datos/clientes_repositorio_http.dart',

        // C2 — los servicios. Lo mismo que el de clientes y por la misma razón:
        // **recibe** el `empresaId` en cada método y lo compone con `CompanyRuta`. No
        // resuelve ninguna empresa, no lee la preferencia recordada, no pide
        // `GET /companies` y no publica ningún contexto.
        'lib/features/comercial/web/datos/servicios_repositorio_http.dart',

        // C3 — las líneas comerciales, sus condiciones y el sueldo de referencia. Igual
        // que los dos de arriba: **recibe** el `empresaId` en cada método y lo compone
        // con `CompanyRuta`. No resuelve ninguna empresa, no lee la preferencia
        // recordada, no pide `GET /companies` y no publica ningún contexto.
        'lib/features/comercial/web/datos/condiciones_repositorio_http.dart',

        // W1 — los contratos. Igual que los de arriba: **recibe** el `empresaId` en cada
        // método y lo compone con `CompanyRuta`. No resuelve ninguna empresa.
        'lib/features/comercial/web/datos/contratos_repositorio_http.dart',

        // F1 — cómo se cobra y las cuentas bancarias. Igual que los de arriba: **reciben**
        // el `empresaId` en cada método y lo componen con `CompanyRuta`.
        'lib/features/comercial/web/datos/cobro_repositorio_http.dart',
        'lib/features/organizacion/web/datos/cuentas_bancarias_repositorio_http.dart',

        // F2 — la agenda de facturas y recibos. Igual que los de arriba.
        'lib/features/finanzas/web/datos/documentos_repositorio_http.dart',

        // F4 — las cuentas por cobrar. Igual que los de arriba.
        'lib/features/finanzas/web/datos/cuentas_por_cobrar_repositorio_http.dart',

        // F5 — los pagos. Igual que los de arriba.
        'lib/features/finanzas/web/datos/pagos_repositorio_http.dart',

        // F6 — los complementos de pago. Igual que los de arriba.
        'lib/features/finanzas/web/datos/complementos_repositorio_http.dart',

        // F7 — los reportes y los días festivos. Igual que los de arriba.
        'lib/features/finanzas/web/datos/reportes_repositorio_http.dart',
        'lib/features/finanzas/web/datos/festivos_repositorio_http.dart',

        // Finanzas 1 — las cuentas, los ingresos, los egresos y las categorías. Igual.
        'lib/features/finanzas/web/datos/finanzas_repositorio_http.dart',

        // Personal 6 — la lista, el expediente y las bajas, sólo para leer. Igual.
        'lib/features/personal/web/datos/personal_repositorio_http.dart',

        // Personal 7C — los tiempos extra. Igual: recibe el `empresaId` en cada método.
        'lib/features/personal/web/datos/tiempos_extra_repositorio_http.dart',

        // Nómina 8A — los calendarios y las nóminas. Igual: recibe el `empresaId` en cada método.
        'lib/features/personal/web/datos/nomina_repositorio_http.dart',

        // Nómina 8D — los préstamos y descuentos. Igual: recibe el `empresaId` en cada método.
        'lib/features/personal/web/datos/descuentos_repositorio_http.dart',

        // Activos 9A. Igual: recibe el `empresaId` en cada método.
        'lib/features/activos/web/datos/activos_repositorio_http.dart',

        // Compras e inventario 10A. Igual: recibe el `empresaId` en cada método.
        'lib/features/compras_inventario/web/datos/compras_inventario_repositorio_http.dart',

        // Eventuales 12A. Igual: recibe el `empresaId` en cada método.
        'lib/features/eventuales/web/datos/eventuales_repositorio_http.dart',

        // Cumple CU-3. Igual: recibe el `empresaId` en cada método.
        'lib/features/cumple/web/datos/cumple_repositorio_http.dart',

        // C2 — los empleados, para el selector del supervisor. Igual que los dos de
        // arriba: **recibe** el `empresaId` y lo compone con `CompanyRuta`. No resuelve
        // ninguna empresa, no lee la preferencia recordada, no pide `GET /companies` y
        // no publica ningún contexto.
        'lib/features/personal/web/datos/empleados_repositorio_http.dart',

        // E2 — la administración de empresas. **No resuelve la empresa activa**: pide
        // las de la Organization por su id, que recibe, y llama a las rutas de
        // administración. No lee la preferencia recordada, no pide `GET /companies` y no
        // publica ningún contexto.
        'lib/features/organizacion/web/datos/empresas_repositorio_http.dart',

        // E2 — su pantalla. Recibe la autoridad YA RESUELTA y la caché de logotipos, y
        // lo único que hace con la capa de Company es leer `AutoridadDeOrganizacion`
        // para saber qué ofrecer. **No decide autorización con ella**: el servidor vuelve
        // a decidir en cada petición, y por eso un botón de más aquí no abre nada.
        'lib/features/organizacion/web/presentation/empresas_administracion_screen.dart',

        // `marco_administra.dart` es la cáscara, y su barra inferior es desde E1-B el
        // ÚNICO sitio donde se cambia de empresa. Aun así **no cambia nada**: recibe
        // la lista ya resuelta y la activa, abre el menú y avisa de qué se eligió. Los
        // tres pasos que sí son del cambio —preguntar por el trabajo sin guardar,
        // llamar a `cambiarA` y anunciar el resultado— viven en el portón, que es
        // quien tiene el gestor. Si estuvieran aquí, el cambio de empresa viviría en
        // la pieza que pinta el marco.
        'lib/features/usuarios/web/marco_administra.dart',
      ];

      final infractores = <String>[];

      for (final archivo in fuentesDeLib()) {
        final ruta = normalizar(archivo.path);
        if (!ruta.contains('/features/')) continue;
        if (permitidos.contains(ruta)) continue;

        final codigo = sinComentarios(archivo.readAsStringSync());

        if (_simbolosDeCompany.any(codigo.contains)) infractores.add(ruta);
      }

      expect(infractores, isEmpty);
    });

    test('la capa de Company sigue siendo MOTOR, y no crece sin que se note', () {
      final archivos =
          fuentesDeLib()
              .map((f) => normalizar(f.path))
              .where((ruta) => ruta.toLowerCase().contains('company'))
              .toList()
            ..sort();

      // IF-4 añadió la vista de autorización y su catálogo de permisos. Se suman al
      // inventario en vez de ampliar `_archivosDeIF3`, que sigue significando
      // exactamente lo que dice; quedan sujetos a la comprobación de widgets del bucle
      // de abajo, y sus propias fronteras las vigila `autorizacion_arquitectura_test`.
      const deIF4 = [
        'lib/core/company/autorizacion_company.dart',
        'lib/core/company/permiso_company.dart',
      ];

      // ⚠️⚠️ ESTA PRUEBA SE FIJABA A UNA LISTA EXACTA, y es la DÉCIMA vez que este
      // proyecto tropieza con lo mismo. La regla ya está escrita y la rompí igual:
      //
      //   «una prueba nunca se fija a un total global NI A UNA LISTA EXACTA
      //    (permisos, tablas, migraciones, archivos): se acota con <= N, se afirma
      //    que lo obligatorio está, y se niega lo que la propiedad prohíbe».
      //
      // Con la lista exacta, **añadir un archivo correcto rompía la prueba** —le pasó
      // a E1-B con la caché de logotipos y el guardia de salida— y la única salida era
      // editar la lista, que es exactamente el gesto que convierte un guardia en un
      // trámite. Y al revés: no cazaba nada que la forma de abajo no cace.
      //
      // Así que se acota por ARRIBA, se exige que estén los que de verdad tienen que
      // estar, y la propiedad —«motor, no interfaz»— se comprueba archivo por archivo
      // en el bucle de abajo, que es lo que esta prueba protege de verdad.
      expect(
        archivos.length,
        lessThanOrEqualTo(16),
        reason:
            'La capa de Company tiene ${archivos.length} archivos. Si de verdad hacen '
            'falta tantos, sube el tope en un commit que lo explique: el número está '
            'para que crecer sea una decisión, no un descuido.\n${archivos.join('\n')}',
      );

      // LO OBLIGATORIO SÍ SE EXIGE: estos existen porque la arquitectura los necesita,
      // y si alguno desapareciera no sería una limpieza, sería otra arquitectura.
      for (final obligatorio in [..._archivosDeIF3, ...deIF4]) {
        expect(
          archivos,
          contains(obligatorio),
          reason: '$obligatorio es parte del motor de Company y tiene que estar',
        );
      }

      for (final ruta in archivos) {
        final codigo = codigoDe(ruta);

        expect(
          codigo,
          isNot(contains('package:flutter/material.dart')),
          reason: '$ruta no dibuja nada: IF-3 es motor, no interfaz',
        );
        expect(codigo, isNot(contains('extends StatelessWidget')));
        expect(codigo, isNot(contains('extends ConsumerWidget')));
      }
    });
  });

  // =========================================================================
  group('Empresa local != Company SaaS', () {
    test('los archivos de IF-3 no conocen la Empresa ni el Usuario locales', () {
      // Se buscan los símbolos CONCRETOS de la Empresa local, no la palabra
      // «Empresa»: el código de error del backend es literalmente
      // `empresa_no_disponible`, y el ayudante que lo reconoce se llama
      // `esEmpresaNoDisponible`. Prohibir la palabra obligaría a renombrar en inglés
      // algo que el servidor nombra en español, que es peor que el riesgo que evita.
      const prohibidos = [
        'EmpresaData',
        'EmpresaRepository',
        'obtenerActiva',
        // 🔖 `razonSocial` ESTABA EN ESTA LISTA Y SE QUITÓ (E1-B, 21 de octubre de
        // 2026), por el mismo razonamiento que el párrafo de arriba aplica a la palabra
        // «Empresa»: no es un símbolo del modelo local, es el nombre en español de un
        // dato fiscal que los DOS modelos tienen legítimamente.
        //
        // `GET /companies` devuelve `legalName`, y el proyecto ya llama a eso
        // `razonSocial` en `ExpedienteDeEmpresa`. Mantener la prohibición habría
        // obligado a inventarle otro nombre al mismo dato sólo en la capa de Company
        // —`nombreLegal`, por ejemplo—, dejando el único sitio del código donde la
        // razón social se llama de otra manera. Eso es peor que el riesgo que evitaba.
        //
        // LO QUE SIGUE CAZANDO UNA FUGA DE VERDAD: los TIPOS (`EmpresaData`,
        // `EmpresaRepository`, `AppDatabase`, `SesionUsuario`), los identificadores
        // locales (`empresaId`, `usuarioId`, `actorUsuarioId`), `drift` y
        // `logoAttachmentId`, que sí son símbolos del modelo local y no palabras del
        // dominio. Una fuga real trae uno de ésos; no puede traer sólo un sustantivo.
        'logoAttachmentId',
        'empresaId',
        'SesionUsuario',
        'usuarioId',
        'actorUsuarioId',
        'AppDatabase',
        'drift',
      ];

      for (final ruta in _archivosDeIF3) {
        final codigo = codigoDe(ruta);

        for (final simbolo in prohibidos) {
          expect(
            codigo,
            isNot(contains(simbolo)),
            reason: '$ruta no debe conocer «$simbolo»',
          );
        }
      }
    });

    test('NO hay emparejamiento por nombre, razón social, RFC ni logotipo', () {
      // La prueba mira la CONVIVENCIA de símbolos: un archivo que hable de la
      // Company y a la vez de la identidad fiscal o del logotipo de la Empresa es
      // exactamente la forma que tendría el vínculo prohibido.
      // ⚠️ `razonSocial` SALIÓ DE ESTA LISTA CON EL ESQUEMA 50, y conviene decir por
      // qué, porque quitar una sonda de un guardia de arquitectura es exactamente la
      // clase de cambio que se hace por comodidad.
      //
      // La premisa cambió. Cuando se escribió esta prueba, la Company era **sólo** el
      // inquilino remoto: no tenía identidad fiscal, así que un archivo que hablara
      // de Company y dijera `razonSocial` sólo podía estar leyendo la de la Empresa
      // legacy. Desde la 0050 la Company **tiene la suya** —`company.legal_name`, su
      // RFC, su régimen y su domicilio—, y el expediente que la edita dice
      // `razonSocial` porque es su nombre en español, no porque toque nada local.
      //
      // Las otras tres sondas NO son palabras de concepto, son símbolos de la CAPA
      // legacy: un método de su repositorio, una columna de su tabla Drift y su clase
      // de repositorio. Ésas siguen siendo la única forma de leer la Empresa local, y
      // por tanto la única forma que puede tener el vínculo prohibido. La regla no se
      // relaja: lo que se retira es una sonda que dejó de distinguir.
      //
      // Y el camino real sigue cerrado por dos lados: aquí, y en la prueba hermana que
      // prohíbe `drift` en los archivos de IF-3.
      const senasDeLaEmpresaLocal = [
        'obtenerActiva()',
        'logoAttachmentId',
        'EmpresaRepository',
      ];

      final sospechosos = <String>[];

      for (final archivo in fuentesDeLib()) {
        final codigo = sinComentarios(archivo.readAsStringSync());

        final hablaDeCompany = _simbolosDeCompany.any(codigo.contains);
        final hablaDeEmpresa = senasDeLaEmpresaLocal.any(codigo.contains);

        if (hablaDeCompany && hablaDeEmpresa) {
          sospechosos.add(normalizar(archivo.path));
        }
      }

      expect(
        sospechosos,
        isEmpty,
        reason:
            'la Empresa legacy es el emisor local de documentos y la adscripción '
            'de un Empleado; la Company es el inquilino remoto. No hay vínculo',
      );
    });

    test('los consumidores de Empresa.obtenerActiva() no aumentan', () {
      // Catorce archivos tocan `obtenerActiva()` en código: el contrato, su
      // implementación y DOCE consumidores reales. Que la cifra esté fijada aquí es
      // lo que hace visible cualquier intento de resolver la Empresa desde la capa
      // de Company.
      final archivos =
          fuentesDeLib()
              .where(
                (f) => sinComentarios(
                  f.readAsStringSync(),
                ).contains('obtenerActiva()'),
              )
              .map((f) => normalizar(f.path))
              .toList()
            ..sort();

      expect(archivos, [
        'lib/app/bootstrap.dart',
        'lib/features/inventario/domain/usecases/generar_documento_resguardo_usecase.dart',
        'lib/features/nomina/domain/usecases/generar_nomina_dispersion_pdf_usecase.dart',
        'lib/features/organizacion/data/repositories/empresa_repository_impl.dart',
        'lib/features/organizacion/domain/repositories/empresa_repository.dart',
        'lib/features/organizacion/domain/usecases/actualizar_empresa_usecase.dart',
        'lib/features/organizacion/domain/usecases/generar_recibo_pago_pdf_usecase.dart',
        'lib/features/organizacion/domain/usecases/obtener_empresa_activa_usecase.dart',
        'lib/features/personal/domain/usecases/generar_ficha_tecnica_empleado_usecase.dart',
        'lib/features/personal/presentation/empleados/empleado_expediente_screen.dart',
        'lib/features/personal/presentation/empleados/widgets/crear_empleado_dialog.dart',
        'lib/features/reportes/domain/usecases/exportar_patrimonio_usecase.dart',
        'lib/features/reportes/domain/usecases/exportar_reporte_finanzas_pdf_usecase.dart',
        'lib/features/reportes/domain/usecases/exportar_reporte_general_pdf_usecase.dart',
      ]);
    });

    test('la propiedad local sigue donde estaba: Empleado.empresaId intacto', () {
      // `empresaId` **sí** se estampa en filas de negocio —es la adscripción del
      // periodo laboral vigente— y esta etapa NO lo toca. Que aparezca en dos
      // tablas y en ninguna parte de la capa de Company es lo que se fija.
      final tablas =
          fuentesDeLib()
              .where((f) => normalizar(f.path).contains('/data/tables/'))
              .where(
                (f) =>
                    sinComentarios(f.readAsStringSync()).contains('empresaId'),
              )
              .map((f) => normalizar(f.path))
              .toList()
            ..sort();

      expect(tablas, [
        'lib/features/organizacion/data/tables/empresa_attachment_table.dart',
        'lib/features/personal/data/tables/empleado_table.dart',
      ]);
    });
  });

  // =========================================================================
  group('Cómo viaja la Company', () {
    test('el prefijo dinámico tiene un dueño único', () {
      // Si cada repositorio interpolara `/companies/$id`, migrar el plano operativo
      // obligaría a tocar doscientos archivos y una barra de más produciría un 404
      // indistinguible de «no tienes acceso». La constante de la colección vive en
      // el mismo archivo, así que `CompanyApi` no necesita el literal; si alguna vez
      // lo necesitara legítimamente, ESTA lista es donde se añade.
      final duenos = <String>[];

      for (final archivo in fuentesDeLib()) {
        final codigo = sinComentarios(archivo.readAsStringSync());

        if (codigo.contains("'/companies") || codigo.contains('"/companies')) {
          duenos.add(normalizar(archivo.path));
        }
      }

      expect(duenos, ['lib/core/company/company_ruta.dart']);
    });

    test('la ruta se compone con la empresa dentro', () {
      const companyId = '0193f0a0-0000-7000-8000-000000000001';

      expect(
        CompanyRuta.de(companyId, '/context'),
        '/companies/$companyId/context',
      );
      expect(CompanyRuta.coleccion, '/companies');
    });

    test('NO existe ningún encabezado de empresa en todo lib/', () {
      // El backend lo dice en su propio código: no hay `currentCompanyId` en el
      // servidor. Un encabezado global sería un segundo canal para lo mismo, y el
      // que no manda.
      for (final archivo in fuentesDeLib()) {
        final codigo = sinComentarios(archivo.readAsStringSync());

        expect(codigo, isNot(contains('X-Company')), reason: archivo.path);
        expect(codigo, isNot(contains('x-company')), reason: archivo.path);
        expect(
          codigo,
          isNot(contains('currentCompanyId')),
          reason: archivo.path,
        );
      }
    });

    test('el cliente autenticado de IF-2 NO aprendió nada de Company', () {
      // La política de empresa no puede colarse en el transporte: cada endpoint
      // construye su ruta con alcance explícito.
      final codigo = codigoDe('lib/core/api/api_client_autenticado.dart');

      expect(codigo, isNot(contains('Company')));
      expect(codigo, isNot(contains('company')));
    });
  });

  // =========================================================================
  group('La preferencia guarda un identificador y nada más', () {
    test('no usa el almacén seguro: un companyId no es credencial', () {
      final codigo = codigoDe(
        'lib/core/company/almacen_company_recordada.dart',
      );

      expect(codigo, isNot(contains('FlutterSecureStorage')));
      expect(codigo, isNot(contains('flutter_secure_storage')));
      expect(codigo, contains('shared_preferences'));
    });

    test('no persiste nada del contexto', () {
      final codigo = codigoDe(
        'lib/core/company/almacen_company_recordada.dart',
      );

      for (final prohibido in [
        'companyName',
        'organizationName',
        'effectivePermissions',
        'enabledModules',
        'restricted',
        'isMaestro',
      ]) {
        expect(codigo, isNot(contains(prohibido)), reason: prohibido);
      }
    });

    test('la clave sigue la convención y no colisiona', () {
      expect(
        AlmacenCompanyRecordadaPreferencias.nombreClave,
        'riseg_one.company_activa',
      );

      final claves = <String>{};

      for (final archivo in fuentesDeLib()) {
        final codigo = sinComentarios(archivo.readAsStringSync());

        for (final coincidencia in RegExp(
          r"'riseg_one\.[a-z_]+'",
        ).allMatches(codigo)) {
          claves.add(coincidencia.group(0)!);
        }
      }

      expect(claves, contains("'riseg_one.company_activa'"));
      expect(
        claves.where((c) => c == "'riseg_one.company_activa'"),
        hasLength(1),
        reason: 'una sola definición de la clave',
      );
    });
  });

  // =========================================================================
  group('Permisos y restricted YA se aplican (IF-5)', () {
    test('se conservan en el contexto', () {
      final codigo = codigoDe('lib/core/company/company_remota.dart');

      for (final campo in [
        'isMaestro',
        'restricted',
        'enabledModules',
        'effectivePermissions',
      ]) {
        expect(codigo, contains(campo), reason: '$campo debe parsearse');
      }
    });

    test('los campos del contexto se leen en UN solo sitio de features/', () {
      // IF-5 — antes esto exigía que NADIE los consumiera, porque la autorización
      // todavía era local. Ahora se aplican, y lo que se vigila es que se lean UNA
      // vez: el sitio donde nace la sesión. Leerlos en cada pantalla haría que dos
      // partes de la interfaz pudieran discrepar sobre lo que dijo el servidor.
      //
      // LA WEB TIENE SU PROPIO «UN SOLO SITIO», Y ES `porton_web.dart`. No es una
      // excepción a la regla: es la misma regla en el otro producto. El portón
      // observa el estado y decide qué pantalla y qué pestaña se montan —exactamente
      // el papel que `sesion_controller` hace en el escritorio—, y las dos guardas de
      // arriba ya lo reconocen así. **Ninguna pantalla de la web los lee**: reciben
      // por constructor lo que el portón ya decidió, y por eso el apartado de
      // Auditoría no comprueba su propio permiso.
      //
      // SIGUEN SIENDO DOS RUTAS EXACTAS. Con el prefijo de la carpeta, cualquier
      // pantalla futura podría leerlos sin que nadie lo decidiera.
      const permitidos = [
        'lib/features/usuarios/presentation/sesion_controller.dart',
        'lib/features/usuarios/web/porton_web.dart',
      ];

      final infractores = <String>[];

      for (final archivo in fuentesDeLib()) {
        final ruta = normalizar(archivo.path);
        if (!ruta.contains('lib/app/') && !ruta.contains('/features/')) continue;
        if (permitidos.contains(ruta)) continue;

        final codigo = sinComentarios(archivo.readAsStringSync());

        for (final campo in ['effectivePermissions', 'enabledModules', 'isMaestro']) {
          if (codigo.contains(campo)) infractores.add(ruta);
        }
      }

      expect(infractores, isEmpty);
    });

    test('no hay estado de Organization independiente', () {
      // `CompanyContext` ya trae `organizationId` y `organizationName`: un estado
      // aparte sería una segunda fuente de verdad para lo mismo.
      for (final archivo in fuentesDeLib()) {
        final codigo = sinComentarios(archivo.readAsStringSync());

        expect(codigo, isNot(contains('organizationActiva')));
        expect(codigo, isNot(contains('organizationIdActivo')));
      }
    });
  });

  // =========================================================================
  group('El alcance de IF-3', () {
    test('IF-2 no se modificó', () {
      for (final ruta in [
        'lib/core/auth/gestor_de_sesion.dart',
        'lib/core/auth/auth_api.dart',
        'lib/core/auth/sesion_remota.dart',
        'lib/core/auth/almacen_sesion_remota.dart',
      ]) {
        final codigo = codigoDe(ruta);

        for (final simbolo in _simbolosDeCompany) {
          expect(
            codigo,
            isNot(contains(simbolo)),
            reason: '$ruta → $simbolo: el motor de sesión no conoce empresas',
          );
        }
      }
    });

    test('la capa de Company sí consume el cliente autenticado de IF-2', () {
      expect(
        codigoDe('lib/core/company/company_api.dart'),
        contains('ApiClientAutenticado'),
      );
      expect(
        codigoDe('lib/core/company/company_providers.dart'),
        contains('apiClientAutenticadoProvider'),
      );
    });

    test('la etapa no trajo ningún paquete nuevo', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();

      // Se ancla al inicio de la línea de dependencia: `contains('hive:')` se
      // dispararía contra `archive:`, que sí está y es legítimo desde la Etapa 14C.
      for (final descartado in [
        'dio',
        'hive',
        'get_it',
        'freezed',
        'json_serializable',
        'cookie_jar',
      ]) {
        expect(
          RegExp('^\\s+$descartado:', multiLine: true).hasMatch(pubspec),
          isFalse,
          reason: '$descartado no se añadió en IF-3',
        );
      }

      // Los tres que hacen falta ya estaban.
      expect(pubspec, contains('http: ^1.6.0'));
      expect(pubspec, contains('shared_preferences: ^2.3.3'));
      expect(pubspec, contains('flutter_riverpod: ^2.6.1'));
    });
  });
}

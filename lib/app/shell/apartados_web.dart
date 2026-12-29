/// **EL ÚNICO SITIO QUE DECIDE LA ESTRUCTURA DE ADMINISTRA EN LA NUBE.**
///
/// De aquí salen tres cosas que antes se decidían por separado y podían discrepar:
///
///  1. **el menú lateral** —apartados, nombres, iconos y orden—;
///  2. **las pestañas** de cada apartado, y cuál ya está mudada;
///  3. **los grupos del panel de permisos**, con su nombre y si se muestran.
///
/// Que salgan del mismo sitio es la decisión, no una comodidad: el grupo de permisos
/// de Compras se llama «Compras e inventario» **porque el apartado se llama así**, no
/// porque alguien escribiera el mismo texto en dos archivos. Dos listas paralelas
/// acaban divergiendo, y el síntoma —un menú que dice una cosa y un permiso que dice
/// otra— se descubre tarde.
///
/// ## Cómo se muda un módulo
///
/// Una línea: `mudada: false` → `mudada: true` en su pestaña. Con eso aparece en el
/// menú sin «Próximamente», se abre su pantalla y sus permisos salen en el panel.
///
/// ## La regla de los permisos que esto implementa
///
/// **Los permisos de un módulo aparecen cuando ese módulo se muda.** Mostrar hoy los
/// 103 del catálogo haría que un Maestro concediera `nomina.ver` en la nube y no
/// pasara nada: el módulo que lo lee sigue en SQLite, en el escritorio. Una casilla
/// que se marca sin surtir efecto es peor que una que no está, porque parece que el
/// trabajo quedó hecho.
///
/// ## Dos uniones decididas para la nube
///
/// El escritorio tiene **once** entradas planas; aquí hay **nueve**, porque
/// `Inventario`+`Compras` van juntas y `Vehículos`+`Telefonía` también. No es
/// capricho: son exactamente los módulos `purchases_inventory` y `assets` del
/// servidor, así que el menú y el catálogo de permisos acaban diciendo lo mismo.
///
/// Y «Activos» aquí **no es el módulo que se retiró tras la Etapa 10** —aquél era un
/// placeholder sin tabla, repositorio ni pantalla—: es un contenedor de pestañas con
/// Vehículos y Telefonía dentro.
library;

import 'package:flutter/material.dart';

import '../../core/company/permiso_company.dart';

/// Una pestaña dentro de un apartado.
@immutable
class PestanaDeApartado {
  const PestanaDeApartado({
    required this.id,
    required this.nombre,
    required this.mudada,
    this.icono,
    this.permiso,
    this.ademas,
    this.algunoDe = const [],
    this.soloMaestro = false,
    this.deOrganizacion = false,
  });

  /// Clave corta y estable. Se usa para las `Key` de prueba y para saber qué pintar.
  final String id;

  final String nombre;

  /// Su ícono **propio**, para el aviso de «Próximamente».
  ///
  /// ⚠️ **SIN ESTO TODAS LAS PESTAÑAS DE UN APARTADO SALÍAN CON EL MISMO ÍCONO**, el
  /// del apartado: Puestos enseñaba el mismo edificio que Empresa, y las dos parecían
  /// la misma cosa sin terminar. Lo cazó una revisión en pantalla.
  ///
  /// `null` cae al del apartado, que sigue siendo razonable para una pestaña sin
  /// ícono decidido.
  final IconData? icono;

  /// **LA ÚNICA LÍNEA QUE SE CAMBIA AL MUDAR UN MÓDULO.**
  final bool mudada;

  /// El permiso que hace falta para ofrecerla, o `null` si basta tener acceso.
  ///
  /// **OFRECERLA NO ES AUTORIZARLA.** El servidor vuelve a decidir en cada petición;
  /// esto sólo evita enseñar una puerta que va a responder 403.
  final String? permiso;

  /// Otro permiso que **también** hace falta, junto con [permiso]: un reporte pide el de
  /// Reportes y el de lo que enseña.
  final String? ademas;

  /// Permisos de los que basta **uno**, además de los anteriores: Reportes › Operación junta
  /// compras, bodega, activos y eventos, y se ofrece a quien vea cualquiera de ellos.
  final List<String> algunoDe;

  /// ¿Sólo para el Maestro de la empresa? El rol no es un permiso, así que va aparte.
  final bool soloMaestro;

  /// ¿Pide autoridad de **Organization** —Owner, o Admin con `companies.manage`— en vez
  /// de un permiso de Company? Es la de Configuración › Empresas y plan (etapa 14).
  ///
  /// Esa autoridad llega **después** del contexto, en otra petición, así que el guardia
  /// del router no la conoce: deja pasar la dirección y la pantalla decide (ver
  /// [esDeOrganizacion]). El menú sí la oculta a quien no la tiene.
  final bool deOrganizacion;
}

/// **De qué producto es un apartado** (CU-3). La misma web sirve Administra y Cumple: el menú
/// enseña los del producto que se está usando, y si la empresa tiene los dos, arriba del
/// menú se cambia entre uno y otro.
enum ProductoDelMenu {
  administra('Administra'),
  cumple('Cumple'),

  /// Configuración: usuarios y auditoría son de la empresa, use el producto que use.
  ambos('');

  const ProductoDelMenu(this.nombre);

  final String nombre;
}

/// Qué productos tiene la empresa, **de sus módulos habilitados**, que confirma el servidor.
///
/// Cumple, si tiene un módulo `cumple_…`. Administra, si tiene cualquier otro —o si no tiene
/// Cumple, para que una empresa de Administra sin módulos siga viendo lo de siempre—.
Set<ProductoDelMenu> productosDeLaEmpresa(Set<String> modulos) {
  final cumple = modulos.any((m) => m.startsWith('cumple_'));
  final otros = modulos.any((m) => !m.startsWith('cumple_'));

  return {
    if (otros || !cumple) ProductoDelMenu.administra,
    if (cumple) ProductoDelMenu.cumple,
  };
}

/// Un apartado del menú lateral.
@immutable
class ApartadoDeAdministra {
  const ApartadoDeAdministra({
    required this.ruta,
    required this.nombre,
    required this.icono,
    required this.modulos,
    required this.pestanas,
    this.pintaUnaSola = false,
    this.producto = ProductoDelMenu.administra,
    this.esResumen = false,
  });

  /// De qué producto es. Ver [ProductoDelMenu].
  final ProductoDelMenu producto;

  /// ¿Es el «Inicio» de su producto? Aparece sólo si hay OTRO apartado de ese producto que
  /// abrir: resume los demás, y sin ninguno no tiene nada que decir.
  final bool esResumen;

  /// La ruta, igual que en el escritorio —`/organizacion`, `/configuracion`—. Es
  /// también la clave de las `Key` de prueba del menú.
  final String ruta;

  final String nombre;
  final IconData icono;

  /// Los módulos del servidor que este apartado representa, **de
  /// [ModuloCompany]**, nunca escritos a mano.
  ///
  /// Vacío = **del núcleo**: Dashboard, Organización, Reportes y Configuración no
  /// dependen de ningún módulo contratado.
  ///
  /// Son varios porque el menú agrupa: `Personal` cubre `personal` y `payroll`, y
  /// `Finanzas` cubre `finance` y `collections`. Así los permisos de nómina salen bajo
  /// «Personal», que es donde el usuario los va a buscar.
  final Set<String> modulos;

  /// Sus pestañas, en orden. **Vacío significa que el apartado no está mudado**: lo
  /// que no tiene ni una pantalla no tiene pestañas que enseñar.
  ///
  /// ⚠️ **AL REVÉS NO SE CUMPLE:** un apartado sin mudar PUEDE tener pestañas declaradas.
  /// No se ve hasta que estrene su primera pestaña mudada, y eso lo decide [mudado].
  final List<PestanaDeApartado> pestanas;

  /// Enseña el rótulo de su pestaña **aunque sea la única**. Reportes: sin él, nada diría de
  /// qué es el reporte que se está viendo.
  final bool pintaUnaSola;

  /// Si se pintan los rótulos de [suyas], las que le tocan a esta persona.
  bool pintaRotulos(List<PestanaDeApartado> suyas) =>
      suyas.length > 1 || (pintaUnaSola && suyas.isNotEmpty);

  /// ¿Hay algo que abrir aquí? Basta **una** pestaña mudada.
  bool get mudado => pestanas.any((p) => p.mudada);

  /// Las pestañas con pantalla. Es lo que se pinta.
  List<PestanaDeApartado> get pestanasMudadas =>
      pestanas.where((p) => p.mudada).toList();
}

/// **Los nueve apartados, en el orden del menú.**
///
/// Los iconos son **los mismos de `shellModuleDefs`** del escritorio: Organización
/// lleva `apartment_outlined` allá y aquí. Los dos contenedores nuevos toman el icono
/// del módulo que más los representa —`inventory_2_outlined` y
/// `directions_car_outlined`—, que es el que el escritorio ya usaba para Inventario y
/// Vehículos.
const List<ApartadoDeAdministra> apartados = [
  ApartadoDeAdministra(
    ruta: '/dashboard',
    nombre: 'Inicio',
    icono: Icons.dashboard_outlined,
    modulos: {},
    esResumen: true,
    // INICIO 13A — la primera pantalla de todos. No pide permiso propio: cada parte se enseña
    // sólo si esa sesión puede ver su módulo, y eso lo decide el portón.
    pestanas: [
      PestanaDeApartado(id: 'inicio', nombre: 'Inicio', mudada: true, icono: Icons.home_outlined),
    ],
  ),

  // --- MUDADO EN PARTE ---------------------------------------------------
  ApartadoDeAdministra(
    ruta: '/organizacion',
    nombre: 'Organización',
    icono: Icons.apartment_outlined,
    modulos: {},
    pestanas: [
      // ⚠️ LAS CUATRO DECLARAN SU PERMISO, Y NINGUNA LO HACÍA. Con `permiso: null`
      // el apartado se ofrecía a cualquiera con acceso a la empresa, así que un
      // usuario de cero permisos veía «Organización» en el menú, entraba, y el
      // servidor le servía las listas —porque tampoco las pedía—. Cerrado el
      // servidor, esto es lo que evita ofrecer una puerta que responderá 403.
      //
      // EMPRESA PIDE EL DEL EXPEDIENTE y las otras tres el de la ESTRUCTURA: son
      // dos familias, y la frontera decide quién ve el RFC.
      PestanaDeApartado(
        id: 'empresa',
        nombre: 'Empresa',
        mudada: true,
        icono: Icons.business_outlined,
        permiso: PermisoCompany.companySettingsRead,
      ),
      PestanaDeApartado(
        id: 'sucursales',
        nombre: 'Sucursales',
        mudada: true,
        icono: Icons.store_outlined,
        permiso: PermisoCompany.organizacionVer,
      ),
      PestanaDeApartado(
        id: 'puestos',
        nombre: 'Puestos',
        mudada: true,
        icono: Icons.badge_outlined,
        permiso: PermisoCompany.organizacionVer,
      ),
      PestanaDeApartado(
        id: 'areas',
        nombre: 'Áreas',
        mudada: true,
        icono: Icons.account_tree_outlined,
        permiso: PermisoCompany.organizacionVer,
      ),
      // COBRANZA F1 — dónde le depositan a la empresa. Es del EXPEDIENTE, como Empresa:
      // el número de una cuenta no lo ve quien sólo consulta la lista de áreas.
      PestanaDeApartado(
        id: 'cuentas',
        nombre: 'Cuentas bancarias',
        mudada: true,
        icono: Icons.account_balance_wallet_outlined,
        permiso: PermisoCompany.companySettingsRead,
      ),
    ],
  ),

  // --- MUDADO EN PARTE ---------------------------------------------------
  //
  // ⚠️ **EL MÓDULO LO FILTRA EL PERMISO, Y NO HACE FALTA MIRAR `modulos` AQUÍ.** Los
  // permisos efectivos que devuelve `/context` ya **excluyen los de un módulo
  // apagado** —el servidor los resuelve con `PermissionPossession`, que recibe si el
  // módulo está habilitado— así que una empresa que no contrató `clients_services` no
  // trae `clients_services.read` y esta pestaña no se le ofrece. `modulos` sigue
  // sirviendo para agrupar los permisos en el panel, que es para lo que nació.
  ApartadoDeAdministra(
    ruta: '/comercial',
    nombre: 'Comercial',
    icono: Icons.handshake_outlined,
    modulos: {ModuloCompany.clientsServices},
    pestanas: [
      PestanaDeApartado(
        id: 'clientes',
        nombre: 'Clientes',
        mudada: true,
        // ÍCONO PROPIO Y NO EL DEL APARTADO: una prueba lo exige, y con razón —el aviso
        // de «Próximamente» de una pestaña no se distinguiría del del apartado—.
        icono: Icons.contact_page_outlined,
        permiso: PermisoCompany.clientsServicesRead,
      ),
      // ✅ C2 — SERVICIOS YA TIENE PANTALLA. Estuvo aquí con `mudada: false` desde C1
      // porque esconderla haría pensar que el producto perdió la mitad de «Clientes y
      // servicios»; ahora el listado, el alta, el catálogo de tipos y el expediente
      // están, y la pestaña se enciende.
      PestanaDeApartado(
        id: 'servicios',
        nombre: 'Servicios',
        mudada: true,
        icono: Icons.design_services_outlined,
        permiso: PermisoCompany.clientsServicesRead,
      ),
      // EVENTUALES, POR LO MISMO QUE SERVICIOS. En el escritorio Comercial tiene
      // Clientes, Servicios, Agenda y Eventuales; esconder dos de las cuatro haría
      // pensar que el producto perdió la mitad del apartado.
      //
      // **LA AGENDA NO ESTÁ AQUÍ, y no es un olvido:** es «Documentos por emitir»,
      // con folio DOC, y depende de la configuración de cobro y del documento
      // emitido, que son 5D.11. Su pestaña vive en Finanzas. Decidido el 27 de
      // octubre de 2026 y escrito en `docs/mudanza-a-la-nube.md`.
      //
      // EVENTUALES 12A (aprobado el 21-dic-2026): un trabajo de una sola vez, para cualquier giro.
      // La 0098 sembró su propio permiso de ver: enseña cuánto se vende y cuánto deja, y eso no
      // se presta de Servicios.
      PestanaDeApartado(
        id: 'eventuales',
        nombre: 'Eventuales',
        mudada: true,
        icono: Icons.event_available_outlined,
        permiso: PermisoCompany.eventualesVer,
      ),
    ],
  ),

  ApartadoDeAdministra(
    ruta: '/finanzas',
    nombre: 'Finanzas',
    icono: Icons.account_balance_outlined,
    modulos: {ModuloCompany.finance, ModuloCompany.collections},
    pestanas: [
      // FINANZAS 3 — «¿cómo estoy hoy?» y «¿me va a alcanzar?». Van primero, como en RISEG
      // ONE: entrar a Finanzas abre el Resumen. Sólo leen, con el permiso de ver Finanzas.
      // Aprobado por el dueño el 17-dic-2026.
      PestanaDeApartado(
        id: 'resumen',
        nombre: 'Resumen',
        mudada: true,
        icono: Icons.dashboard_outlined,
        permiso: PermisoCompany.finanzasVer,
      ),
      PestanaDeApartado(
        id: 'planeacion',
        nombre: 'Planeación',
        mudada: true,
        icono: Icons.timeline,
        permiso: PermisoCompany.finanzasVer,
      ),
      // COBRANZA F2 — las facturas y los recibos que hay que sacar. El escritorio la
      // cuelga de Comercial; aquí es la primera pestaña de Finanzas, que reúne Cobranza.
      //
      // PIDE EL DE COMERCIAL porque sus rutas lo piden: sale de los servicios y de cómo
      // se cobran.
      PestanaDeApartado(
        id: 'agenda',
        nombre: 'Agenda',
        mudada: true,
        icono: Icons.receipt_long_outlined,
        permiso: PermisoCompany.clientsServicesRead,
      ),
      // COBRANZA F4 — quién debe, cuánto y desde cuándo. Pide el de Finanzas: quien sólo
      // atiende a los clientes no ve cuánto deben.
      PestanaDeApartado(
        id: 'cuentas-por-cobrar',
        nombre: 'Cuentas por cobrar',
        mudada: true,
        icono: Icons.request_quote_outlined,
        permiso: PermisoCompany.finanzasVer,
      ),
      // COBRANZA F5 — el dinero que entró y qué cuentas cubrió.
      PestanaDeApartado(
        id: 'pagos',
        nombre: 'Pagos',
        mudada: true,
        icono: Icons.payments_outlined,
        permiso: PermisoCompany.finanzasVer,
      ),
      // COBRANZA F6 — qué pagos faltan de complementar y cuáles ya están.
      PestanaDeApartado(
        id: 'complementos',
        nombre: 'Complementos',
        mudada: true,
        icono: Icons.receipt_outlined,
        permiso: PermisoCompany.finanzasVer,
      ),
      // FINANZAS 1 — todo lo que entra, todo lo que sale, dónde está y en qué se va.
      PestanaDeApartado(
        id: 'ingresos',
        nombre: 'Ingresos',
        mudada: true,
        icono: Icons.south_west,
        permiso: PermisoCompany.finanzasVer,
      ),
      PestanaDeApartado(
        id: 'egresos',
        nombre: 'Egresos',
        mudada: true,
        icono: Icons.north_east,
        permiso: PermisoCompany.finanzasVer,
      ),
      PestanaDeApartado(
        id: 'bancos-y-efectivo',
        nombre: 'Bancos y efectivo',
        mudada: true,
        icono: Icons.savings_outlined,
        permiso: PermisoCompany.finanzasVer,
      ),
      // FINANZAS 2 — tarjetas de crédito, préstamos, financiamientos y otros adeudos.
      PestanaDeApartado(
        id: 'deudas-y-credito',
        nombre: 'Deudas y crédito',
        mudada: true,
        icono: Icons.credit_card,
        permiso: PermisoCompany.finanzasVer,
      ),
      PestanaDeApartado(
        id: 'categorias',
        nombre: 'Categorías',
        mudada: true,
        icono: Icons.sell_outlined,
        permiso: PermisoCompany.finanzasVer,
      ),
    ],
  ),

  ApartadoDeAdministra(
    ruta: '/personal',
    nombre: 'Personal',
    icono: Icons.people_outline,
    modulos: {ModuloCompany.personal, ModuloCompany.payroll},
    pestanas: [
      // PERSONAL 6 — quién trabaja hoy, dónde y desde cuándo; su expediente; y quién se
      // fue, por qué y cuánto duró. Sólo consultar: capturar llega en la etapa 7.
      PestanaDeApartado(
        id: 'empleados',
        nombre: 'Empleados',
        mudada: true,
        icono: Icons.badge_outlined,
        permiso: PermisoCompany.personalRead,
      ),
      PestanaDeApartado(
        id: 'bajas',
        nombre: 'Bajas',
        mudada: true,
        icono: Icons.person_off_outlined,
        permiso: PermisoCompany.personalRead,
      ),
      // PERSONAL 7C — quién cubrió un turno y cuánto se pagó. Verlo es el mismo permiso de
      // Empleados; registrar, corregir y cancelar piden cada uno el suyo.
      PestanaDeApartado(
        id: 'tiempos-extra',
        nombre: 'Tiempos extra',
        mudada: true,
        icono: Icons.more_time,
        permiso: PermisoCompany.personalRead,
      ),
      // NÓMINA 8A — cómo paga cada empresa, la lista de nóminas y generarlas. Verla pide el
      // permiso de ver la nómina; configurar y generar, cada uno el suyo.
      PestanaDeApartado(
        id: 'nomina',
        nombre: 'Nómina',
        mudada: true,
        icono: Icons.receipt_long_outlined,
        permiso: PermisoCompany.payrollRead,
      ),
      // NÓMINA 8D — lo que el personal le debe a la empresa y cómo se le cobra en cada nómina.
      // Verlo pide su propio permiso, no el de Empleados: lo que debe cada quien no lo ve
      // cualquiera.
      PestanaDeApartado(
        id: 'descuentos',
        nombre: 'Descuentos',
        mudada: true,
        icono: Icons.savings_outlined,
        permiso: PermisoCompany.descuentosVer,
      ),
    ],
  ),

  // LAS DOS UNIONES. En el escritorio son cuatro entradas planas; aquí dos
  // contenedores, que es lo que el servidor ya llama `purchases_inventory` y `assets`.
  ApartadoDeAdministra(
    ruta: '/compras-inventario',
    nombre: 'Compras e inventario',
    icono: Icons.inventory_2_outlined,
    modulos: {ModuloCompany.purchasesInventory},
    pestanas: [
      // COMPRAS E INVENTARIO 10A — lo que se cuenta por cantidad, nuevo y usado, por talla y bodega.
      PestanaDeApartado(
        id: 'articulos',
        nombre: 'Artículos',
        mudada: true,
        icono: Icons.category_outlined,
        permiso: PermisoCompany.inventarioVer,
      ),
      // Cada compra es un egreso en Finanzas; lo de inventario entra solo a su bodega.
      PestanaDeApartado(
        id: 'compras',
        nombre: 'Compras',
        mudada: true,
        icono: Icons.shopping_cart_outlined,
        permiso: PermisoCompany.comprasVer,
      ),
      // COMPRAS E INVENTARIO 10B — lo que sale a una persona (con su resguardo) o a un servicio.
      PestanaDeApartado(
        id: 'entregas',
        nombre: 'Entregas',
        mudada: true,
        icono: Icons.checkroom_outlined,
        permiso: PermisoCompany.inventarioVer,
      ),
      // COMPRAS E INVENTARIO 10C — lo que falta comprar, lo que está fuera y lo que no ha regresado.
      // «por-atender» ya es de Activos: los ids de pestaña no se repiten.
      PestanaDeApartado(
        id: 'atender',
        nombre: 'Por atender',
        mudada: true,
        icono: Icons.notification_important_outlined,
        permiso: PermisoCompany.inventarioVer,
      ),
      // COMPRAS E INVENTARIO 10C — lo que hay, lo que se gasta en cada servicio, las compras y las entregas, en
      // pantalla, en PDF con el logotipo de la empresa y en Excel.
      PestanaDeApartado(
        id: 'reportes',
        nombre: 'Reportes',
        mudada: true,
        icono: Icons.bar_chart_outlined,
        permiso: PermisoCompany.inventarioVer,
      ),
    ],
  ),

  ApartadoDeAdministra(
    ruta: '/activos',
    nombre: 'Activos',
    icono: Icons.directions_car_outlined,
    modulos: {ModuloCompany.assets},
    pestanas: [
      // ACTIVOS 9A — todo lo que tiene la empresa, pieza por pieza, y quién tiene cada cosa.
      PestanaDeApartado(
        id: 'activos',
        nombre: 'Activos',
        mudada: true,
        icono: Icons.inventory_2_outlined,
        permiso: PermisoCompany.vehiculosVer,
      ),
      // ACTIVOS 9B — lo que vence o toca servicio, resguardos sin firmar y lo que no se ha devuelto.
      PestanaDeApartado(
        id: 'por-atender',
        nombre: 'Por atender',
        mudada: true,
        icono: Icons.notifications_active_outlined,
        permiso: PermisoCompany.vehiculosVer,
      ),
      // Los tipos los crea cada empresa; verlos es el mismo permiso, cambiarlos pide modificar.
      PestanaDeApartado(
        id: 'tipos-de-activo',
        nombre: 'Tipos',
        mudada: true,
        icono: Icons.category_outlined,
        permiso: PermisoCompany.vehiculosVer,
      ),
    ],
  ),

  ApartadoDeAdministra(
    ruta: '/reportes',
    nombre: 'Reportes',
    icono: Icons.bar_chart_outlined,
    modulos: {},
    pintaUnaSola: true,
    pestanas: [
      // REPORTES 13B — cómo le fue a la empresa en un periodo, contra el anterior, en PDF y Excel.
      // Habla de dinero: pide también ver Finanzas. Lo de Personal lo decide el servidor.
      PestanaDeApartado(
        id: 'general',
        nombre: 'General',
        mudada: true,
        icono: Icons.insights_outlined,
        permiso: PermisoCompany.reportesVer,
        ademas: PermisoCompany.finanzasVer,
      ),
      // COBRANZA F7 y 13B — el Resumen, la cobranza del mes, la cartera a hoy, los Pagos y las
      // Deudas. Las demás de RISEG One llegan con su módulo.
      PestanaDeApartado(
        id: 'finanzas',
        nombre: 'Finanzas',
        mudada: true,
        icono: Icons.query_stats_outlined,
        permiso: PermisoCompany.reportesVer,
        ademas: PermisoCompany.finanzasVer,
      ),
      // 13C — Personal y nómina, Operación, y Patrimonio y bajas.
      PestanaDeApartado(
        id: 'personal',
        nombre: 'Personal y nómina',
        mudada: true,
        icono: Icons.badge_outlined,
        permiso: PermisoCompany.reportesVer,
        ademas: PermisoCompany.personalRead,
      ),
      PestanaDeApartado(
        id: 'operacion',
        nombre: 'Operación',
        mudada: true,
        icono: Icons.local_shipping_outlined,
        permiso: PermisoCompany.reportesVer,
        algunoDe: [
          PermisoCompany.comprasVer,
          PermisoCompany.inventarioVer,
          PermisoCompany.vehiculosVer,
          PermisoCompany.eventualesVer,
        ],
      ),
      PestanaDeApartado(
        id: 'patrimonio',
        nombre: 'Patrimonio y bajas',
        mudada: true,
        icono: Icons.assignment_return_outlined,
        permiso: PermisoCompany.reportesVer,
        ademas: PermisoCompany.personalRead,
      ),
    ],
  ),

  // --- MUDADO EN PARTE ---------------------------------------------------
  //
  // Respaldo y Bóveda NO se mudan, y no es un pendiente: el respaldo portable y la
  // bóveda local son del producto de escritorio, donde los datos viven en el disco de
  // quien los usa. En la nube el respaldo es del servidor.
  ApartadoDeAdministra(
    ruta: '/configuracion',
    nombre: 'Configuración',
    icono: Icons.settings_outlined,
    modulos: {},
    // Usuarios y auditoría son de la empresa: salen en el menú de Administra y en el de Cumple.
    producto: ProductoDelMenu.ambos,
    pestanas: [
      PestanaDeApartado(
        id: 'usuarios',
        nombre: 'Usuarios',
        mudada: true,
        icono: Icons.people_outline,
        soloMaestro: true,
      ),
      PestanaDeApartado(
        id: 'auditoria',
        nombre: 'Auditoría',
        mudada: true,
        icono: Icons.history,
        permiso: PermisoCompany.companyAuditRead,
      ),
      // COBRANZA F7 — con ellos se cuentan los días hábiles de la agenda, y por eso los ve
      // quien ve la agenda.
      PestanaDeApartado(
        id: 'festivos',
        nombre: 'Días festivos',
        mudada: true,
        icono: Icons.event_busy_outlined,
        permiso: PermisoCompany.clientsServicesRead,
      ),
      // ETAPA 14 — las empresas de la organización y el uso del plan. No es de una
      // empresa sino de la organización, y por eso no pide un permiso de Company.
      PestanaDeApartado(
        id: 'empresas',
        nombre: 'Empresas y plan',
        mudada: true,
        icono: Icons.workspace_premium_outlined,
        deOrganizacion: true,
      ),
      // AJUSTES DE CUMPLE (29-dic) · día de pago, fecha límite, tolerancia y documentos que se
      // piden. Lo ve quien ve a los proveedores; sólo el Administrador lo cambia.
      PestanaDeApartado(
        id: 'cumple-ajustes',
        nombre: 'Cumple: fechas y documentos',
        mudada: true,
        icono: Icons.event_note_outlined,
        permiso: PermisoCompany.cumpleProveedoresVer,
      ),
      // CU-9 · qué correos de Cumple le llegan a quien tiene la sesión. Sólo con Cumple: esos
      // permisos sólo los traen sus módulos.
      PestanaDeApartado(
        id: 'correos-cumple',
        nombre: 'Mis correos de Cumple',
        mudada: true,
        icono: Icons.mark_email_read_outlined,
        algunoDe: [PermisoCompany.cumpleProveedoresVer, PermisoCompany.cumpleClientesVer],
      ),
    ],
  ),

  // --- SEVENTRA CUMPLE · CU-3 ----------------------------------------------
  // En verde y con su propio menú. Sólo lo que ya existe: subir documentos, fechas,
  // semáforo y pagos llegan con CU-4 a CU-6, y hasta entonces no se enseñan.
  ApartadoDeAdministra(
    ruta: '/cumple',
    // «Resumen» y no «Inicio»: el nombre de un apartado es único, porque de él sale el
    // título de su grupo en el panel de permisos.
    nombre: 'Resumen',
    icono: Icons.space_dashboard_outlined,
    modulos: {},
    producto: ProductoDelMenu.cumple,
    esResumen: true,
    pestanas: [
      PestanaDeApartado(
        id: 'resumen-cumple',
        nombre: 'Resumen',
        mudada: true,
        icono: Icons.insights_outlined,
        algunoDe: [PermisoCompany.cumpleProveedoresVer, PermisoCompany.cumpleClientesVer],
      ),
    ],
  ),
  ApartadoDeAdministra(
    ruta: '/proveedores',
    nombre: 'Proveedores',
    icono: Icons.groups_outlined,
    modulos: {'cumple_contratante'},
    producto: ProductoDelMenu.cumple,
    pestanas: [
      PestanaDeApartado(
        id: 'vigentes',
        nombre: 'Vigentes',
        mudada: true,
        icono: Icons.verified_outlined,
        permiso: PermisoCompany.cumpleProveedoresVer,
      ),
      PestanaDeApartado(
        id: 'invitaciones',
        nombre: 'Invitaciones',
        mudada: true,
        icono: Icons.mark_email_unread_outlined,
        permiso: PermisoCompany.cumpleProveedoresVer,
      ),
      PestanaDeApartado(
        id: 'terminados',
        nombre: 'Terminados',
        mudada: true,
        icono: Icons.history_outlined,
        permiso: PermisoCompany.cumpleProveedoresVer,
      ),
    ],
  ),
  // 5C · la lista de pagos de un día, el Excel y «Marcar pagados» (imagen 10).
  ApartadoDeAdministra(
    ruta: '/pagos-cumple',
    nombre: 'Pagos',
    icono: Icons.payments_outlined,
    // Vacío a propósito, como «Este mes»: `cumple_contratante` es de Proveedores (un módulo, un
    // apartado). Lo esconde `cumple.proveedores.ver`, que sólo trae ese módulo.
    modulos: {},
    producto: ProductoDelMenu.cumple,
    pestanas: [
      PestanaDeApartado(
        id: 'pagos-cumple',
        nombre: 'Pagos del día',
        mudada: true,
        icono: Icons.event_available_outlined,
        permiso: PermisoCompany.cumpleProveedoresVer,
      ),
    ],
  ),
  // CU-6B · los pagos del mes y el expediente de cada uno (imagen E).
  ApartadoDeAdministra(
    ruta: '/evidencia-cumple',
    nombre: 'Evidencia',
    icono: Icons.inventory_2_outlined,
    // Vacío a propósito, como «Pagos»: lo esconde `cumple.proveedores.ver`.
    modulos: {},
    producto: ProductoDelMenu.cumple,
    pestanas: [
      PestanaDeApartado(
        id: 'evidencia-cumple',
        nombre: 'Pagos del mes',
        mudada: true,
        icono: Icons.folder_zip_outlined,
        permiso: PermisoCompany.cumpleProveedoresVer,
      ),
    ],
  ),
  // CU-4 · lo que cada cliente pide este mes: subir, ver qué pasó, corregir.
  ApartadoDeAdministra(
    ruta: '/este-mes',
    nombre: 'Este mes',
    icono: Icons.calendar_month_outlined,
    // Vacío A PROPÓSITO: `cumple_proveedor` es de «Mis clientes» (un módulo, un apartado:
    // de ahí sale el grupo del panel de permisos). Lo que esconde «Este mes» a quien no es
    // proveedor es el permiso `cumple.entregas.capturar`, que sólo trae ese módulo.
    modulos: {},
    producto: ProductoDelMenu.cumple,
    pestanas: [
      PestanaDeApartado(
        id: 'este-mes',
        nombre: 'Este mes',
        mudada: true,
        icono: Icons.upload_file_outlined,
        permiso: PermisoCompany.cumpleEntregasCapturar,
      ),
    ],
  ),
  // 5B · la gente que el proveedor asigna a cada cliente, con su cruce del mes.
  ApartadoDeAdministra(
    ruta: '/personal-cumple',
    // «Personal» a secas ya es el apartado de Administra: los nombres no se repiten.
    nombre: 'Personal del servicio',
    icono: Icons.badge_outlined,
    // Vacío a propósito, como «Este mes»: lo esconde el permiso de capturar entregas.
    modulos: {},
    producto: ProductoDelMenu.cumple,
    pestanas: [
      PestanaDeApartado(
        id: 'personal-cumple',
        nombre: 'Personal del servicio',
        mudada: true,
        icono: Icons.assignment_ind_outlined,
        permiso: PermisoCompany.cumpleEntregasCapturar,
      ),
    ],
  ),
  // CU-12 · el paquete para otros portales (imágenes 1 a 3 aprobadas el 27-dic-2026).
  ApartadoDeAdministra(
    ruta: '/paquete-portales',
    nombre: 'Paquete para portales',
    icono: Icons.outbox_outlined,
    // Vacío a propósito, como «Este mes»: lo esconde el permiso de capturar entregas.
    modulos: {},
    producto: ProductoDelMenu.cumple,
    pestanas: [
      PestanaDeApartado(
        id: 'paquete-portales',
        nombre: 'Paquete para portales',
        mudada: true,
        icono: Icons.folder_zip_outlined,
        permiso: PermisoCompany.cumpleEntregasCapturar,
      ),
    ],
  ),
  ApartadoDeAdministra(
    ruta: '/mis-clientes',
    nombre: 'Mis clientes',
    icono: Icons.handshake_outlined,
    modulos: {'cumple_proveedor'},
    producto: ProductoDelMenu.cumple,
    pestanas: [
      PestanaDeApartado(
        id: 'mis-clientes',
        nombre: 'Mis clientes',
        mudada: true,
        icono: Icons.business_outlined,
        permiso: PermisoCompany.cumpleClientesVer,
      ),
    ],
  ),
];

/// El apartado Proveedores de Cumple, por su nombre y no por un literal suelto.
final ApartadoDeAdministra apartadoProveedores = apartados.firstWhere(
  (a) => a.ruta == '/proveedores',
);

/// 5C · Pagos, del lado del cliente.
final ApartadoDeAdministra apartadoPagosDeCumple = apartados.firstWhere(
  (a) => a.ruta == '/pagos-cumple',
);

/// Mis clientes, del lado del proveedor.
final ApartadoDeAdministra apartadoMisClientes = apartados.firstWhere(
  (a) => a.ruta == '/mis-clientes',
);

/// CU-3 · ver proveedores (lado del cliente).
/// Ajustes de Cumple: cambiar fechas y documentos (el Administrador).
bool puedeEditarFechasDeCumple(Set<String> permisos) => permisos.contains(PermisoCompany.cumpleFechasEditar);

bool puedeVerProveedoresDeCumple(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cumpleProveedoresVer);

/// CU-3 · invitar, reenviar, retirar, terminar y pedir el cambio de correo.
bool puedeGestionarProveedoresDeCumple(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cumpleProveedoresGestionar);

/// FIRMA DE CONTRATOS · «Enviar a firmar», en la ficha del proveedor.
bool puedeMandarContratosAFirmar(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cumpleContratosFirmar);

/// Del lado del proveedor: «Entregar como mi contrato» es una entrega más.
bool puedeEntregarEnCumple(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cumpleEntregasCapturar);

/// 5C · «Marcar pagados».
bool puedeMarcarPagosDeCumple(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cumplePagosRegistrar);

/// 5C · marcar pagado a quien está en rojo (permiso protegido).
bool puedePagarEnRojoEnCumple(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cumplePagosConFaltantes);

/// CU-3 · ver a los clientes (lado del proveedor).
bool puedeVerClientesDeCumple(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cumpleClientesVer);

/// **El apartado Comercial, por su nombre y no por un literal suelto.**
///
/// 🚫 **EXISTE POR LA FALLA DEL 13 DE NOVIEMBRE DE 2026.** La campana de avisos componía
/// la dirección de Servicios con la ruta escrita a mano —`'comercial'`, sin la barra—, y
/// el resultado era una dirección **relativa** que no casa con ninguna ruta: pulsar un
/// aviso **no hacía nada**, y en la web compilada ni siquiera dejaba un error.
///
/// La regla que esto deja: **quien necesite la ruta de un apartado fuera del recorrido
/// del menú la pide aquí.** Los literales se quedan en [apartados], que es su único
/// dueño, y una errata de una letra deja de ser invisible.
final ApartadoDeAdministra apartadoComercial = apartados.firstWhere(
  (a) => a.ruta == '/comercial',
);

/// **El apartado Inicio**: el primero, y donde empieza la sesión.
final ApartadoDeAdministra apartadoInicio = apartados.first;

/// **El apartado Finanzas**, por lo mismo que [apartadoComercial]: desde un cliente y desde un
/// servicio se abre su agenda.
final ApartadoDeAdministra apartadoFinanzas = apartados.firstWhere(
  (a) => a.ruta == '/finanzas',
);

/// **El apartado Reportes** (13B): el General lleva a la cartera de Finanzas.
final ApartadoDeAdministra apartadoReportes = apartados.firstWhere(
  (a) => a.ruta == '/reportes',
);

/// **El apartado Personal**: desde Empleados se abre Bajas, y de las dos un expediente.
final ApartadoDeAdministra apartadoPersonal = apartados.firstWhere(
  (a) => a.ruta == '/personal',
);

/// **El apartado Compras e inventario**: un egreso abre su compra, y una compra sus artículos.
final ApartadoDeAdministra apartadoComprasInventario = apartados.firstWhere(
  (a) => a.ruta == '/compras-inventario',
);

/// **El apartado Activos**: «Por atender» y la campana abren un activo en su pestaña.
final ApartadoDeAdministra apartadoActivos = apartados.firstWhere(
  (a) => a.ruta == '/activos',
);

/// Qué ve un expediente además de `personal.read`. **Cada uno aparte**: el Maestro no hereda
/// los datos protegidos, y el sueldo es otro permiso.
({bool protegidos, bool sueldo}) loQueVeDelExpediente(Set<String> permisos) => (
  protegidos: permisos.contains(PermisoCompany.personalSensitiveRead),
  sueldo: permisos.contains(PermisoCompany.personalSueldoVer),
);

/// PERSONAL 7A — qué puede **capturar** quien mira (el `PermisosDeCaptura` de Personal).
///
/// `personal.manage` da el alta y lo común; los datos protegidos piden los suyos, y
/// **administrarlos no implica verlos**: quien sólo los administra los escribe en blanco.
({bool administra, bool protegidos, bool administraProtegidos, bool sueldo})
loQuePuedeCapturar(Set<String> permisos) => (
  administra: permisos.contains(PermisoCompany.personalManage),
  protegidos: permisos.contains(PermisoCompany.personalSensitiveRead),
  administraProtegidos: permisos.contains(PermisoCompany.personalSensitiveManage),
  sueldo: permisos.contains(PermisoCompany.personalSueldoVer),
);

/// INICIO 13A — qué partes del Inicio ve: el dinero, la plantilla y lo último que pasó. Cada
/// una con el mismo permiso que la pantalla de donde sale.
bool puedeVerFinanzas(Set<String> permisos) => permisos.contains(PermisoCompany.finanzasVer);

bool puedeVerPersonal(Set<String> permisos) => permisos.contains(PermisoCompany.personalRead);

bool puedeVerLaAuditoria(Set<String> permisos) => permisos.contains(PermisoCompany.companyAuditRead);

/// PERSONAL 7B — cambiar el sueldo y el bono. **Pide los dos**: quien no ve cuánto gana no
/// tiene con qué compararlo.
bool puedeCambiarSueldo(Set<String> permisos) =>
    permisos.contains(PermisoCompany.personalSueldoCambiar) &&
    permisos.contains(PermisoCompany.personalSueldoVer);

/// PERSONAL 7C — los tres actos de un tiempo extra, **cada uno con su permiso**: ninguno trae
/// a otro. Verlos es `personal.read`, el de la pestaña.
({bool registrar, bool corregir, bool cancelar}) loQuePuedeConLosTiemposExtra(
  Set<String> permisos,
) => (
  registrar: permisos.contains(PermisoCompany.tiempoExtraCrear),
  corregir: permisos.contains(PermisoCompany.tiempoExtraCorregir),
  cancelar: permisos.contains(PermisoCompany.tiempoExtraCancelar),
);

/// NÓMINA 8A, 8B y 8C — qué puede hacer en la pestaña Nómina, además de verla. Pagar, corregir un
/// pago y cancelarlo van cada uno con su permiso.
({
  bool configurar,
  bool generar,
  bool modificar,
  bool cerrar,
  bool corregir,
  bool cancelar,
  bool registrarPago,
  bool corregirPago,
  bool cancelarPago,
})
loQuePuedeConLaNomina(Set<String> permisos) => (
  configurar: permisos.contains(PermisoCompany.nominaConfigurar),
  generar: permisos.contains(PermisoCompany.nominaCrear),
  modificar: permisos.contains(PermisoCompany.nominaModificar),
  cerrar: permisos.contains(PermisoCompany.payrollClose),
  corregir: permisos.contains(PermisoCompany.nominaCorregir),
  cancelar: permisos.contains(PermisoCompany.nominaCancelar),
  registrarPago: permisos.contains(PermisoCompany.nominaRegistrarPago),
  corregirPago: permisos.contains(PermisoCompany.nominaCorregirPago),
  cancelarPago: permisos.contains(PermisoCompany.nominaCancelarPago),
);

/// NÓMINA 8C — ¿puede abrir una nómina desde su egreso? Pide ver la nómina.
bool puedeVerLaNomina(Set<String> permisos) => permisos.contains(PermisoCompany.payrollRead);

/// ¿Puede abrir un tiempo extra desde un egreso? Pide ver Personal.
bool puedeVerTiemposExtra(Set<String> permisos) =>
    permisos.contains(PermisoCompany.personalRead);

/// NÓMINA 8D — los actos de un préstamo o descuento, **cada uno con su permiso**: registrar;
/// corregir, reprogramar y abonar; y cancelar. Verlos es `descuentos.ver`, el de la pestaña.
({bool registrar, bool corregir, bool cancelar}) loQuePuedeConLosDescuentos(
  Set<String> permisos,
) => (
  registrar: permisos.contains(PermisoCompany.descuentosCrear),
  corregir: permisos.contains(PermisoCompany.descuentosCorregir),
  cancelar: permisos.contains(PermisoCompany.descuentosCancelar),
);

/// ACTIVOS 9A y 9B — los actos de un activo, **cada uno con su permiso**. Verlos es `PermisoCompany.vehiculosVer`;
/// cancelar un gasto, una lectura o un vencimiento es `PermisoCompany.vehiculosCancelar`.
({bool crear, bool modificar, bool operar, bool archivar, bool cancelar}) loQuePuedeConLosActivos(Set<String> permisos) => (
  crear: permisos.contains(PermisoCompany.vehiculosCrear),
  modificar: permisos.contains(PermisoCompany.vehiculosModificar),
  operar: permisos.contains(PermisoCompany.vehiculosOperar),
  archivar: permisos.contains(PermisoCompany.vehiculosArchivar),
  cancelar: permisos.contains(PermisoCompany.vehiculosCancelar),
);

/// COMPRAS E INVENTARIO 10A — los actos de un artículo, **cada uno con su permiso**. Verlos es
/// `PermisoCompany.inventarioVer`.
({bool crear, bool corregir, bool archivar, bool ajustar}) loQuePuedeConElInventario(Set<String> permisos) => (
  crear: permisos.contains(PermisoCompany.inventarioCrear),
  corregir: permisos.contains(PermisoCompany.inventarioCorregir),
  archivar: permisos.contains(PermisoCompany.inventarioArchivar),
  ajustar: permisos.contains(PermisoCompany.inventarioAjustarExistencia),
);

/// COMPRAS E INVENTARIO 10A — los actos de una compra. Verlas es `PermisoCompany.comprasVer`.
({bool registrar, bool corregir, bool cancelar}) loQuePuedeConLasCompras(Set<String> permisos) => (
  registrar: permisos.contains(PermisoCompany.comprasCrear),
  corregir: permisos.contains(PermisoCompany.comprasCorregir),
  cancelar: permisos.contains(PermisoCompany.comprasCancelar),
);

/// ¿Puede abrir una compra desde su egreso o desde un artículo? Es el permiso de la pestaña.
bool puedeVerCompras(Set<String> permisos) => permisos.contains(PermisoCompany.comprasVer);

/// EVENTUALES 12A y 12B — los actos de un evento. Verlos es `PermisoCompany.eventualesVer`.
({bool registrar, bool corregir, bool cancelar, bool cobrar, bool facturar, bool pagar, bool revertirPago})
loQuePuedeConLosEventos(Set<String> permisos) => (
  registrar: permisos.contains(PermisoCompany.eventualesCrear),
  corregir: permisos.contains(PermisoCompany.eventualesCorregir),
  cancelar: permisos.contains(PermisoCompany.eventualesCancelar),
  cobrar: permisos.contains(PermisoCompany.eventualesCobrar),
  facturar: permisos.contains(PermisoCompany.eventualesFacturar),
  pagar: permisos.contains(PermisoCompany.eventualesPagar),
  revertirPago: permisos.contains(PermisoCompany.eventualesRevertirPago),
);

/// ¿Puede abrir un evento desde su cobro en Finanzas? Es el permiso de la pestaña.
bool puedeVerEventos(Set<String> permisos) => permisos.contains(PermisoCompany.eventualesVer);

/// ¿Puede abrir un artículo desde una compra?
bool puedeVerInventario(Set<String> permisos) => permisos.contains(PermisoCompany.inventarioVer);

/// ACTIVOS 9B — ¿ve lo que hay por atender en la campana? Es el permiso de la pestaña.
bool puedeVerActivos(Set<String> permisos) => permisos.contains(PermisoCompany.vehiculosVer);

/// ACTIVOS 9C — al dar de baja a alguien, ¿puede resolver lo que tiene a cargo? Pide ver y mover
/// activos; darlos por perdidos pide darlos de baja, y cobrarlos, registrar descuentos.
({bool darDeBaja, bool cobrar})? bienesEnLaBaja(Set<String> permisos) =>
    permisos.contains(PermisoCompany.vehiculosVer) && permisos.contains(PermisoCompany.vehiculosOperar)
    ? (
        darDeBaja: permisos.contains(PermisoCompany.vehiculosArchivar),
        cobrar: permisos.contains(PermisoCompany.descuentosCrear),
      )
    : null;

/// COMPRAS E INVENTARIO 10B — al dar de baja a alguien, ¿puede recibir su uniforme y equipo?
/// Pide entregar y recibir; cobrar lo que no regresó, registrar descuentos.
({bool cobrar})? uniformeEnLaBaja(Set<String> permisos) =>
    permisos.contains(PermisoCompany.inventarioVer) && permisos.contains(PermisoCompany.inventarioCrear)
    ? (cobrar: permisos.contains(PermisoCompany.descuentosCrear))
    : null;

/// ¿Puede ver lo que debe cada quien? Desde un egreso o ingreso, y al dar de baja.
bool puedeVerDescuentos(Set<String> permisos) =>
    permisos.contains(PermisoCompany.descuentosVer);

/// ¿Puede abrir el expediente de una persona desde su descuento? Pide ver Personal.
bool puedeVerExpedientes(Set<String> permisos) =>
    permisos.contains(PermisoCompany.personalRead);

/// **El apartado Organización**, por lo mismo: de ahí vienen los bancos.
final ApartadoDeAdministra apartadoOrganizacion = apartados.firstWhere(
  (a) => a.ruta == '/organizacion',
);

/// Qué hacer con un apartado para una persona concreta.
///
/// **DOS CASOS: se abre, o no aparece.**
///
/// ## Aquí hubo un tercero, y se retiró el 21 de octubre de 2026
///
/// Un apartado **sin mudar** aparecía en el menú con la insignia «Próximamente», y al
/// abrirlo decía: «Este apartado todavía se usa **desde la aplicación de escritorio**.
/// Lo estamos trayendo a la web módulo por módulo».
///
/// Ese texto es **interno**. Tiene sentido para RISEG, que es cliente piloto y sí usa
/// el escritorio, y no lo tiene para ningún cliente nuevo: a quien contrata Administra
/// en la nube se le estaría nombrando un producto que no tiene y una mudanza que no le
/// incumbe. Lo vio el dueño probando con una cuenta de usuario.
///
/// **Así que lo que no está mudado no se enseña.** Un menú con siete entradas que no
/// llevan a ninguna parte tampoco es un buen anuncio de lo que se compró.
///
/// La consecuencia, y por eso esto no es sólo quitar una línea: **una persona puede
/// quedarse sin ningún apartado visible**. Antes era imposible, porque Dashboard y los
/// demás sin mudar aparecían para todo el mundo. Ahora pasa con quien no tiene ningún
/// permiso, y el portón lo recibe con una bienvenida que lo explica en vez de con una
/// pantalla en blanco.
enum QueHacerConElApartado {
  /// Tiene al menos una pestaña que esta persona puede abrir.
  seAbre,

  /// No aparece en el menú. Por una de dos razones, y las dos son correctas:
  ///
  ///  · **no está mudado** —no hay nada que abrir todavía—;
  ///  · está mudado **pero esta persona no tiene nada dentro**, que es el caso de
  ///    quien no es Maestro y no puede leer la auditoría: Configuración existe y no
  ///    es para él.
  ///
  /// No se distinguen porque **la persona no puede hacer nada distinto** en un caso y
  /// en el otro, y la diferencia es de nuestro calendario, no de su trabajo.
  noAparece,
}

/// La decisión, **sin widgets y sin contexto**: recibe lo que el servidor confirmó ya
/// convertido en dos datos simples.
///
/// Está aquí y no en la pantalla para poder probarla sola.
///
/// [productos]: los que tiene la empresa ([productosDeLaEmpresa]). Nulo, todos: así lo
/// preguntan las pruebas de siempre y quien no sabe todavía los módulos.
QueHacerConElApartado queHacerCon(
  ApartadoDeAdministra apartado, {
  required bool esMaestro,
  required Set<String> permisos,
  Set<ProductoDelMenu>? productos,
}) {
  // LO QUE NO ESTÁ MUDADO NO SE ENSEÑA. Ver el comentario del enum: su aviso nombraba
  // la aplicación de escritorio, que es un producto que un cliente nuevo no tiene.
  if (!apartado.mudado) return QueHacerConElApartado.noAparece;

  // CU-3 · LO DE UN PRODUCTO QUE LA EMPRESA NO TIENE NO SE ENSEÑA: un proveedor con sólo
  // Cumple no ve la Organización de Administra aunque su Maestro tenga esos permisos.
  if (productos != null && apartado.producto != ProductoDelMenu.ambos && !productos.contains(apartado.producto)) {
    return QueHacerConElApartado.noAparece;
  }

  // INICIO 13A — EL INICIO APARECE SÓLO SI HAY OTRO APARTADO QUE ABRIR. Resume los demás; sin
  // ninguno no tiene nada que decir, y quien no tiene accesos debe ver su pantalla de «sin
  // accesos», no un Inicio vacío. CU-3: cuenta sólo los de SU producto.
  if (apartado.esResumen) {
    return apartados.any(
          (a) =>
              !a.esResumen &&
              a.producto == apartado.producto &&
              queHacerCon(a, esMaestro: esMaestro, permisos: permisos, productos: productos) ==
                  QueHacerConElApartado.seAbre,
        )
        ? QueHacerConElApartado.seAbre
        : QueHacerConElApartado.noAparece;
  }

  final suyas = pestanasPara(apartado, esMaestro: esMaestro, permisos: permisos);

  // NINGUNA PESTAÑA SUYA ESTÁ MUDADA → no tiene nada que abrir. Pasa cuando las
  // mudadas son justo las que esta persona no puede ver.
  return suyas.any((p) => p.mudada)
      ? QueHacerConElApartado.seAbre
      : QueHacerConElApartado.noAparece;
}

/// Las pestañas que este apartado le muestra **a esta persona**.
///
/// **INCLUYE LAS QUE NO ESTÁN MUDADAS**, y es deliberado: Organización enseña sus
/// cuatro —Empresa, Sucursales, Puestos, Áreas— en el orden del escritorio desde el
/// primer día, y al abrir una que no tiene pantalla se explica. Mostrar sólo dos haría
/// pensar que el producto perdió las otras.
///
/// Lo que sí filtra es **a quién le toca**: el rol y el permiso que la pestaña exige.
/// Eso no se enseña y se explica — no tenerlo no es algo que vaya a llegar.
///
/// **FILTRAR NO ES AUTORIZAR.** El servidor vuelve a decidir en cada petición; lo que
/// se evita es ofrecer una puerta que va a cerrarse en la cara.
List<PestanaDeApartado> pestanasPara(
  ApartadoDeAdministra apartado, {
  required bool esMaestro,
  required Set<String> permisos,
  bool puedeAdministrarEmpresas = false,
}) => [
  for (final p in apartado.pestanas)
    if (!p.deOrganizacion || puedeAdministrarEmpresas)
    if (!p.soloMaestro || esMaestro)
      if ([p.permiso, p.ademas].nonNulls.every(permisos.contains))
        if (p.algunoDe.isEmpty || p.algunoDe.any(permisos.contains)) p,
];

/// ¿La pestaña [pestanaId] de [apartado] pide autoridad de Organization?
///
/// El guardia del router **no la redirige**: esa autoridad llega en otra petición,
/// después del contexto, y redirigir antes de saberla echaría de la pantalla a quien sí
/// la tiene al recargar. La pantalla espera la respuesta y, sin autoridad, lo dice.
bool esDeOrganizacion(ApartadoDeAdministra apartado, String? pestanaId) =>
    apartado.pestanas.any((p) => p.id == pestanaId && p.deOrganizacion);

/// ¿Puede esta persona **editar** la configuración de la empresa?
///
/// Es la pregunta de los dos expedientes —el de la empresa y el de una sucursal—: los
/// dos se LEEN con sólo tener acceso a la Company, y se EDITAN con
/// `company.settings.manage`.
///
/// ## Por qué vive aquí y no en la pantalla que la necesita
///
/// Porque **ninguna feature puede conocer el catálogo de permisos**, y las dos formas
/// de saltarse eso están cerradas a propósito por dos guardias distintos: escribir el
/// literal `'company.settings.manage'` lo caza «los literales del catálogo tienen un
/// dueño único», e importar `PermisoCompany` desde `features/` lo caza «ninguna
/// feature la consume». Lo intenté por los dos caminos y los dos fallaron, que es
/// exactamente lo que esos guardias existen para hacer.
///
/// Este archivo es el sitio correcto: ya es el dueño del registro que dice qué permiso
/// exige cada pestaña, y no está bajo `features/`.
///
/// **FILTRAR NO ES AUTORIZAR**, igual que en [pestanasPara]: el servidor vuelve a
/// decidir en cada `PUT`. Lo que esto evita es ofrecer un formulario que va a
/// responder 403 al guardar.
bool puedeEditarLaConfiguracionDeLaEmpresa(Set<String> permisos) =>
    permisos.contains(PermisoCompany.companySettingsManage);

/// Si se le puede **ofrecer el selector de supervisor** al expediente de un servicio.
///
/// ⚠️ **SON DOS MÓDULOS, y por eso esto existe aparte de `CapacidadesDeModulo`.** Ver
/// quién responde por un servicio es `clients_services.read` —la ruta es del servicio—,
/// pero **elegirlo** obliga a listar empleados, y `GET /employees` exige
/// **`personal.read`**. Quien tenga Comercial y no Personal ve el supervisor y no se le
/// ofrece cambiarlo: enseñar el selector sería enseñar una puerta que responde 403.
///
/// Vive aquí por lo mismo que la de arriba: este archivo es el dueño de los literales
/// del catálogo, y una feature no puede importar [PermisoCompany].
///
/// **FILTRAR NO ES AUTORIZAR**: el servidor vuelve a decidir en cada petición.
bool puedeElegirUnSupervisor(Set<String> permisos) =>
    permisos.contains(PermisoCompany.personalRead);

/// ¿Se le puede ofrecer **abrir o cambiar una condición comercial**?
///
/// 🚫 **NO es `clients_services.manage`.** Desde la migración 0062 ese permiso **dejó de
/// cubrir las condiciones**: quien lo tenga da de alta clientes, servicios y **líneas** —una
/// línea sin condiciones no cobra nada— y no puede tocar un precio. Plegarlo dentro de
/// `puedeModificar` ofrecería botones que el servidor contesta con 403.
///
/// Vive aquí y no en la pantalla por lo mismo que [puedeElegirUnSupervisor]: ninguna feature
/// puede conocer el catálogo de permisos, y hay dos guardias que lo impiden.
bool puedeTocarPrecios(Set<String> permisos) =>
    permisos.contains(PermisoCompany.clientsServicesPricingManage);

/// ¿Se le puede ofrecer **decir cómo se cobra** un servicio que no lo tiene? (Cobranza F1)
///
/// Tampoco es `clients_services.manage`: quien da de alta un servicio **tiene que decir cómo
/// se cobra**, así que el alta pide los dos.
bool puedeCapturarCobro(Set<String> permisos) =>
    permisos.contains(PermisoCompany.configuracionCobroCrear);

/// ¿Se le puede ofrecer **mover un cobro ya puesto**: corregirlo, cambiarlo desde una fecha,
/// cancelar ese cambio o dejar de cobrar? Y los días festivos, con los que se cuentan sus días
/// hábiles. Ninguno de los dos permisos trae al otro.
bool puedeCorregirCobro(Set<String> permisos) =>
    permisos.contains(PermisoCompany.configuracionCobroCorregir);

/// ¿Se le puede ofrecer **crear documentos** en la agenda, los del mes o uno a mano?
bool puedeCrearEnLaAgenda(Set<String> permisos) =>
    permisos.contains(PermisoCompany.agendaComercialCrear);

/// ¿Se le puede ofrecer **mover un documento que ya existe**? Ninguno de los dos trae al otro.
bool puedeCorregirLaAgenda(Set<String> permisos) =>
    permisos.contains(PermisoCompany.agendaComercialCorregir);

/// ¿Puede consultar la agenda, los clientes y los servicios? Para no ofrecerle un enlace que
/// le contestaría que no.
bool puedeVerComercial(Set<String> permisos) =>
    permisos.contains(PermisoCompany.clientsServicesRead);

/// Los cuatro actos de un pago (Cobranza F5), **cada uno con su permiso**: ninguno trae a otro.
/// Registrar, corregir y cancelar valen también para su complemento (F6), como en RISEG One.
bool puedeRegistrarPagos(Set<String> permisos) =>
    permisos.contains(PermisoCompany.pagosRegistrar);

bool puedeCorregirPagos(Set<String> permisos) =>
    permisos.contains(PermisoCompany.pagosCorregir);

bool puedeQuitarPagosDeUnaCuenta(Set<String> permisos) =>
    permisos.contains(PermisoCompany.pagosCancelarAplicacion);

bool puedeCancelarPagos(Set<String> permisos) =>
    permisos.contains(PermisoCompany.pagosCancelar);

/// Qué puede hacer con las cuentas de dinero (Finanzas 1), **cada acto con su permiso**.
({bool agregar, bool corregir, bool cambiarEstatus, bool transferir})
loQuePuedeConLasCuentas(Set<String> permisos) => (
  agregar: permisos.contains(PermisoCompany.cuentasFinancierasCrear),
  corregir: permisos.contains(PermisoCompany.cuentasFinancierasCorregir),
  cambiarEstatus: permisos.contains(PermisoCompany.cuentasFinancierasCambiarEstatus),
  transferir: permisos.contains(PermisoCompany.cuentasFinancierasTransferir),
);

({bool registrar, bool corregir, bool cancelar}) loQuePuedeConLosIngresos(
  Set<String> permisos,
) => (
  registrar: permisos.contains(PermisoCompany.ingresosCrear),
  corregir: permisos.contains(PermisoCompany.ingresosCorregir),
  cancelar: permisos.contains(PermisoCompany.ingresosCancelar),
);

({bool registrar, bool corregir, bool cancelar}) loQuePuedeConLosEgresos(
  Set<String> permisos,
) => (
  registrar: permisos.contains(PermisoCompany.egresosCrear),
  corregir: permisos.contains(PermisoCompany.egresosCorregir),
  cancelar: permisos.contains(PermisoCompany.egresosCancelar),
);

({bool crear, bool corregir, bool archivar}) loQuePuedeConLasCategorias(
  Set<String> permisos,
) => (
  crear: permisos.contains(PermisoCompany.categoriasFinancierasCrear),
  corregir: permisos.contains(PermisoCompany.categoriasFinancierasCorregir),
  archivar: permisos.contains(PermisoCompany.categoriasFinancierasArchivar),
);

/// Lo que puede hacer en Deudas y crédito (Finanzas 2). Consultar es `finanzas.ver`.
({
  bool registrar,
  bool corregir,
  bool cancelar,
  bool pagar,
  bool corregirPago,
  bool cancelarPago,
})
loQuePuedeConLasDeudas(Set<String> permisos) => (
  registrar: permisos.contains(PermisoCompany.deudasCrear),
  corregir: permisos.contains(PermisoCompany.deudasCorregir),
  cancelar: permisos.contains(PermisoCompany.deudasCancelar),
  pagar: permisos.contains(PermisoCompany.deudasRegistrarPago),
  corregirPago: permisos.contains(PermisoCompany.deudasCorregirPago),
  cancelarPago: permisos.contains(PermisoCompany.deudasCancelarPago),
);

/// ¿Puede abrir Cuentas bancarias, en Organización? Para no ofrecerle un enlace que le
/// contestaría que no.
bool puedeVerCuentasBancarias(Set<String> permisos) =>
    permisos.contains(PermisoCompany.companySettingsRead);

/// ¿Puede consultar las cuentas por cobrar y los pagos? (Cobranza F4 y F5)
bool puedeVerCuentasPorCobrar(Set<String> permisos) =>
    permisos.contains(PermisoCompany.finanzasVer);

/// Los tres actos de una cuenta, **cada uno con su permiso**: ninguno trae a otro.
bool puedeAnotarPromesas(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cuentaPorCobrarReprogramarCobro);

bool puedeCorregirCuentasPorCobrar(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cuentaPorCobrarCorregir);

bool puedeCancelarCuentasPorCobrar(Set<String> permisos) =>
    permisos.contains(PermisoCompany.cuentaPorCobrarCancelar);

/// ¿Se le puede enseñar el **sueldo de referencia** de una línea comercial?
///
/// ⚠️ **Es un permiso de PERSONAL**, no de Comercial: la cifra vive dentro de una línea
/// comercial, pero lo que protege es dinero de una persona. **Quien administra precios no la
/// ve por eso**, y quien la ve no la cambia sin [puedeTocarPrecios].
bool puedeVerSueldosDeReferencia(Set<String> permisos) =>
    permisos.contains(PermisoCompany.personalSueldoVer);

/// ¿Se le pueden enseñar **los portales** de un cliente? (C4)
///
/// 🚫 **NO es `clients_services.read`.** Los portales se estrecharon en la migración 0042, y
/// la razón vale más que la fecha: **un portal es la credencial de otro**. Los tres códigos
/// son **protegidos**, así que el Maestro no los hereda — enseñar la sección «porque es
/// Maestro» ofrecería una tarjeta que el servidor contesta con 403.
///
/// Vive aquí y no en la pantalla por lo mismo que [puedeTocarPrecios]: ninguna feature puede
/// conocer el catálogo de permisos, y hay dos guardias que lo impiden.
bool puedeVerPortales(Set<String> permisos) =>
    permisos.contains(PermisoCompany.clientsServicesPortalsRead);

/// ¿Se le puede ofrecer **dar de alta, corregir o archivar un portal**, y **fijar o borrar su
/// contraseña**?
///
/// ⚠️ **Independiente de [puedeVerPortales]**, en los dos sentidos: el catálogo los tiene
/// como dos códigos distintos y tenerlos no es una escalera. Lo normal es tener los dos, y la
/// pantalla no da por hecho ninguno.
bool puedeAdministrarPortales(Set<String> permisos) =>
    permisos.contains(PermisoCompany.clientsServicesPortalsManage);

/// ¿Se le puede ofrecer **Mostrar y Copiar** la contraseña de un portal?
///
/// 🔑 **ESCRIBIR UNA CONTRASEÑA NO DA DERECHO A VERLA**, y esta bandera existe para que la
/// pantalla no lo confunda: quien administra portales la **fija** y, sin este permiso, los
/// dos botones de revelar salen **apagados con su porqué** — no escondidos, porque escondidos
/// harían pensar que la función no existe.
///
/// Es el precedente de Telefonía en el escritorio: allá revelar credenciales tiene su propio
/// permiso, **que ninguna plantilla concede**.
bool puedeRevelarContrasenasDePortales(Set<String> permisos) =>
    permisos.contains(PermisoCompany.clientsServicesPortalsReveal);

/// La lectura que **arrastra** esta escritura, o `null` si no es una escritura
/// emparejada.
///
/// La usa el panel de permisos: marcar «Modificar la organización» marca «Consultar
/// la organización», porque conceder la escritura sin la lectura produce una cuenta
/// que puede guardar y no puede ver el formulario.
///
/// **Vive aquí y no en la pantalla** por lo mismo que
/// [puedeEditarLaConfiguracionDeLaEmpresa]: ninguna feature puede conocer el catálogo
/// de permisos, y hay dos guardias que lo impiden.
String? lecturaQueImplica(String escritura) =>
    PermisoCompany.lecturaQueImplica[escritura];

/// Si esta lectura **no se puede desmarcar** porque queda una escritura suya marcada.
///
/// Sólo mira **su propia familia**: «Consultar la empresa» la retienen las escrituras
/// del expediente, no las de la estructura.
bool laLecturaEstaRetenida(String lectura, Set<String> marcados) =>
    PermisoCompany.escriturasQueDependenDe(lectura).any(marcados.contains);

/// **LO QUE UNA PERSONA PUEDE HACER EN UNA PANTALLA, en un solo objeto.**
///
/// ## Por qué existe, y qué costó no tenerlo
///
/// Las tres pantallas de la estructura —Áreas, Puestos, Sucursales— recibían `bool`
/// sueltos, y cada una los cableaba a mano. El resultado fue el previsible: Áreas y
/// Puestos sólo recibían `esMaestro` —que gobierna el BORRADO— y sus botones de alta no
/// colgaban de nada; Sucursales recibía un flag que gobernaba sólo el expediente y
/// dejaba abiertas otras cuatro acciones. Un usuario con cero permisos veía todo.
///
/// Y al arreglarlo a mano se me olvidó el **estado vacío**, que tiene su propio botón de
/// alta aparte del encabezado. Tres pantallas, tres cableados, tres oportunidades de
/// olvidar lo mismo.
///
/// ## Qué resuelve para el módulo siguiente
///
/// Una pantalla pide `CapacidadesDeModulo` y pregunta `puedeCrear`, `puedeModificar`,
/// `puedeArchivar`. Añadir un módulo es llamar a [CapacidadesDeModulo.de] con sus cuatro
/// códigos; **ninguna feature necesita conocer un literal del catálogo**, que es lo que
/// los dos guardias de arquitectura impiden a propósito.
///
/// **FILTRAR NO ES AUTORIZAR.** El servidor vuelve a decidir en cada petición. Esto
/// evita ofrecer una puerta que va a cerrarse en la cara, y que alguien confunda
/// «no veo el botón» con «no tengo permiso».
@immutable
class CapacidadesDeModulo {
  const CapacidadesDeModulo({
    required this.puedeVer,
    required this.puedeCrear,
    required this.puedeModificar,
    required this.puedeArchivar,
  });

  /// Nada: ni ver. Es la línea base con la que se prueban las pantallas.
  const CapacidadesDeModulo.ninguna()
    : puedeVer = false,
      puedeCrear = false,
      puedeModificar = false,
      puedeArchivar = false;

  /// Las cuatro de la ESTRUCTURA de la organización, resueltas de los permisos
  /// efectivos que confirmó el servidor.
  factory CapacidadesDeModulo.deLaOrganizacion(Set<String> permisos) =>
      CapacidadesDeModulo.de(
        permisos,
        ver: PermisoCompany.organizacionVer,
        crear: PermisoCompany.organizacionCrear,
        modificar: PermisoCompany.organizacionModificar,
        archivar: PermisoCompany.organizacionArchivar,
      );

  /// Las de **Clientes y servicios**.
  ///
  /// ⚠️ **LAS TRES ESCRITURAS SON EL MISMO CÓDIGO, y no es un atajo mío: es el catálogo.**
  /// El módulo `clients_services` tiene **dos** permisos —`.read` y `.manage`— y el
  /// backend lo razona: «Contratos y Archivos de cliente reutilizan este mismo permiso,
  /// sin código propio». Archivar un cliente —terminar la relación— también es `manage`,
  /// porque no hay un permiso aparte para archivar.
  ///
  /// **Esto NO ensancha ningún permiso**: traduce al objeto de la pantalla exactamente lo
  /// que el servidor va a exigir. Lo que evita es que cada botón de Clientes pregunte por
  /// `puedeModificar` y alguien cablee ahí un permiso que no existe.
  ///
  /// Y `crm.manage` **no está**, a propósito: llega en 5D.10F con el CRM, y la conversión
  /// de un prospecto exigirá **los dos**. Sumarlo hoy sería declarar una capacidad que
  /// ninguna ruta lee.
  factory CapacidadesDeModulo.deClientes(Set<String> permisos) =>
      CapacidadesDeModulo.de(
        permisos,
        ver: PermisoCompany.clientsServicesRead,
        crear: PermisoCompany.clientsServicesManage,
        modificar: PermisoCompany.clientsServicesManage,
        archivar: PermisoCompany.clientsServicesManage,
      );

  /// La forma genérica. Un módulo nuevo pasa sus cuatro códigos y ya está.
  factory CapacidadesDeModulo.de(
    Set<String> permisos, {
    required String ver,
    required String crear,
    required String modificar,
    required String archivar,
  }) => CapacidadesDeModulo(
    puedeVer: permisos.contains(ver),
    puedeCrear: permisos.contains(crear),
    puedeModificar: permisos.contains(modificar),
    puedeArchivar: permisos.contains(archivar),
  );

  /// Consultar la lista.
  final bool puedeVer;

  /// Crear una entidad nueva. Gobierna el botón de alta **y el del estado vacío**.
  final bool puedeCrear;

  /// Corregir lo que existe: gobierna si el panel es formulario o ficha.
  final bool puedeModificar;

  /// Mover el interruptor, en las dos direcciones. El borrado físico exige además
  /// ser Maestro, y eso va aparte porque un rol no es un permiso.
  final bool puedeArchivar;

  /// ¿Hay algo que escribir desde esta pantalla?
  ///
  /// Es la pregunta de los adornos que no pertenecen a una acción concreta —un
  /// encabezado de columna de acciones, una leyenda de «pulsa para editar»—, no la
  /// de un botón: cada botón pregunta por SU capacidad.
  bool get puedeAlgo => puedeCrear || puedeModificar || puedeArchivar;

  @override
  bool operator ==(Object other) =>
      other is CapacidadesDeModulo &&
      other.puedeVer == puedeVer &&
      other.puedeCrear == puedeCrear &&
      other.puedeModificar == puedeModificar &&
      other.puedeArchivar == puedeArchivar;

  @override
  int get hashCode =>
      Object.hash(puedeVer, puedeCrear, puedeModificar, puedeArchivar);

  @override
  String toString() =>
      'CapacidadesDeModulo(ver: $puedeVer, crear: $puedeCrear, '
      'modificar: $puedeModificar, archivar: $puedeArchivar)';
}

/// Cuál se abre al entrar a un apartado: **la primera disponible**.
///
/// No la primera de la lista. En Organización el orden del escritorio empieza por
/// Empresa, que todavía no tiene pantalla; abrir ahí recibiría a todo el mundo con un
/// «Próximamente» teniendo Sucursales y Áreas al lado.
///
/// Si ninguna está mudada devuelve `null`: quien llama no debería haber llegado aquí
/// —[queHacerCon] ya lo dijo— y un «primera de la lista» escondería ese error.
PestanaDeApartado? primeraDisponible(List<PestanaDeApartado> pestanas) {
  for (final p in pestanas) {
    if (p.mudada) return p;
  }

  return null;
}

/// El primer apartado que **tiene algo que abrir**, para recibir a quien entra.
///
/// Sale del mismo registro que todo lo demás, así que el día que Dashboard se mude,
/// la sesión empezará ahí sin tocar una línea de la pantalla.
///
/// Devuelve `null` si no hay ninguno, que sería un producto sin nada dentro: quien
/// llama lo trata como lo que es, un estado imposible, en vez de abrir el primero.
ApartadoDeAdministra? primerApartadoConPantalla({
  required bool esMaestro,
  required Set<String> permisos,
  Set<ProductoDelMenu>? productos,
}) {
  // CU-3 · PRIMERO LO DE UN PRODUCTO, y Configuración —que es de los dos— al final: un
  // proveedor con sólo Cumple entra a su Inicio verde, no a Usuarios.
  for (final deLosDos in [false, true]) {
    for (final a in apartados) {
      if ((a.producto == ProductoDelMenu.ambos) != deLosDos) continue;
      if (queHacerCon(a, esMaestro: esMaestro, permisos: permisos, productos: productos) ==
          QueHacerConElApartado.seAbre) {
        return a;
      }
    }
  }

  return null;
}

/// El apartado que **representa** un módulo del servidor, o `null` si ninguno.
///
/// Es lo que permite que el grupo de permisos de `purchases_inventory` se titule
/// «Compras e inventario»: el nombre sale del menú, no de un segundo diccionario.
ApartadoDeAdministra? apartadoDelModulo(String? moduloCode) {
  if (moduloCode == null) return null;

  for (final a in apartados) {
    if (a.modulos.contains(moduloCode)) return a;
  }

  return null;
}

/// ¿Se muestran los permisos de este módulo? `null` es el **núcleo**.
///
/// **EL NÚCLEO SIEMPRE SE MUESTRA**, porque no depende de ningún módulo contratado:
/// configurar la empresa, la auditoría, los usuarios, la estructura y los reportes
/// existen siempre, y parte de eso ya está en la nube.
bool permisosVisiblesDe(String? moduloCode) {
  if (moduloCode == null) return true;

  return apartadoDelModulo(moduloCode)?.mudado ?? false;
}

/// Cómo se titula **el grupo de permisos** de un módulo. `null` es el núcleo.
///
/// Devuelve el nombre del **APARTADO**, no el del módulo, y eso es la decisión: los
/// permisos de nómina se buscan en «Personal», que es donde está la pestaña. Así el
/// panel de permisos y el menú dicen lo mismo **porque sale del mismo sitio**, no
/// porque dos textos coincidan.
///
/// **Un módulo sin apartado NO se oculta**: se muestra con su propio código. Si el
/// servidor sembrara un módulo nuevo, aparecería con su código feo —visible,
/// corregible— en vez de desaparecer con sus permisos dentro, que es la clase de
/// ausencia silenciosa que más cuesta encontrar.
String nombreDelGrupoDePermisos(String? moduloCode) {
  if (moduloCode == null) return 'Núcleo de la empresa';

  return apartadoDelModulo(moduloCode)?.nombre ?? moduloCode;
}

// ⚠️ AQUÍ VIVÍAN LAS SIETE ETIQUETAS DE LOS MÓDULOS, y se retiraron el 19 de octubre
// de 2026 porque el catálogo del servidor ya manda `moduleName`.
//
// POR QUÉ SE RETIRARON Y NO SE DEJARON «POR SI ACASO»: habían DERIVADO. Decían
// «Compras e inventario» y «Clientes y servicios» donde `app.platform_module` dice
// «Compras e Inventario» y «Clientes y Servicios». Dos de siete, y nadie lo notó
// porque una etiqueta que difiere no falla: sólo miente un poco.
//
// Ahora el nombre del módulo lo inyecta la pantalla de auditoría desde el mismo
// catálogo del que ya saca los nombres de permisos. Si no hubiera catálogo, se
// humaniza el código —«Payroll»—, que se ve claramente sin curar y, sobre todo, NO
// dice «Personal» cuando el hecho fue Nómina.
//
// LO QUE SÍ SE QUEDA AQUÍ es [nombreDelGrupoDePermisos], que es otra pregunta: el
// panel agrupa por APARTADO del menú —«Comercial», «Finanzas»—, y eso es una decisión
// del cliente, no un dato del servidor. La diferencia entre las dos la cazó una prueba
// cuando la auditoría empezó a decir «Activó el módulo Personal» siendo `payroll`, y
// sigue vigilada: ahora en `auditoria_legible_test.dart`, donde se puede comparar el
// nombre que manda el servidor contra el apartado que decide la web.

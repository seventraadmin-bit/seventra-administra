/// El catálogo de permisos y módulos del backend SaaS, **espejo exacto** de
/// `PermissionCode` y `ModuleCode` del servidor.
///
/// POR QUÉ EXISTE: es el dueño único de estos literales, igual que `ApiConfig` lo es
/// de `/api/v1` y `CompanyRuta` del prefijo de empresa. Un `'personal.read'` escrito
/// a mano en una pantalla es una cadena que nadie renombra cuando el catálogo cambia,
/// y un error de teclado en ella no falla: **devuelve `false` en silencio** y la
/// acción desaparece de la interfaz sin que nada lo señale.
///
/// LO QUE ESTE ARCHIVO **NO** ES:
///
///  · **No es autorización.** Son nombres. Quién posee qué lo calcula el servidor y
///    viaja en `CompanyContext.effectivePermissions`.
///  · **No es una tabla de traducción.** No hay ni habrá aquí correspondencia con los
///    95 códigos del sistema local: `personal.ver` no es `personal.read` sólo porque
///    se parezcan, y decidir que lo son es trabajo de la migración de cada módulo, con
///    criterio humano.
///  · **No se completa por simetría.** Ver [modulosSinPermisos].
///
/// EL CATÁLOGO ESTÁ INCOMPLETO A PROPÓSITO, y saberlo evita un error concreto: pedir
/// un permiso que el servidor no tiene sembrado **no produce un 403**, produce un
/// **500**, porque para el backend es un endpoint exigiendo algo que nadie creó. Así
/// que aquí sólo están los diez que existen de verdad.
library;

/// Los diez permisos que el backend tiene sembrados hoy.
///
/// Convención del servidor: `modulo.accion`, y un nivel más para lo sensible
/// (`personal.sensitive.read`). Los que no pertenecen a ningún módulo llevan el
/// prefijo `company.` y son **core**: apagar módulos nunca los desactiva.
class PermisoCompany {
  const PermisoCompany._();

  // --- Módulo personal ---------------------------------------------------

  /// Consultar expedientes de personal. Ordinario: el Maestro lo hereda.
  static const String personalRead = 'personal.read';

  /// Crear y corregir personal. **No implica** [personalRead]: son dos códigos
  /// independientes, y el backend los exige por separado.
  static const String personalManage = 'personal.manage';

  /// Consultar evaluaciones —psicológica, socioeconómica, antidoping— y datos
  /// bancarios.
  ///
  /// **PROTEGIDO** (`maestro_auto_grant = false` en el catálogo del servidor): el
  /// Maestro **no lo hereda por su rol**. Lo recibe como concesión explícita al
  /// crearse la Company, y puede delegarlo o retirarlo. Que un dato esté en el
  /// expediente no lo hace visible a todo el que administre personal.
  static const String personalSensitiveRead = 'personal.sensitive.read';

  /// Registrar, corregir y anular evaluaciones, y capturar datos bancarios.
  ///
  /// **PROTEGIDO**, por lo mismo. Y no implica [personalSensitiveRead].
  static const String personalSensitiveManage = 'personal.sensitive.manage';

  /// Ver el **sueldo** de un empleado y el **sueldo de referencia** de una línea comercial.
  ///
  /// ⚠️ **Es de Personal y gobierna algo que vive en Comercial**, y eso es deliberado: lo
  /// que protege es una cantidad de dinero de una persona, y ese criterio ya lo decide
  /// Personal. **Quien administra precios no ve sueldos por eso.**
  static const String personalSueldoVer = 'personal.sueldo.ver';

  /// PERSONAL 7B — **cambiar** el sueldo y el bono de un empleado, o anular un tramo mal
  /// capturado. Aparte de [personalSueldoVer]: ver cuánto gana no da para cambiarlo.
  static const String personalSueldoCambiar = 'personal.sueldo.cambiar';

  /// PERSONAL 7C — registrar un tiempo extra, con su pago y sus costos. Verlos es
  /// [personalRead]. Los tres están en el catálogo desde la migración 0022.
  static const String tiempoExtraCrear = 'tiempo_extra.crear';

  /// Corregir un tiempo extra registrado, con motivo. **Aparte de registrar.**
  static const String tiempoExtraCorregir = 'tiempo_extra.corregir';

  /// Cancelar un tiempo extra y todo su dinero. **Su propio permiso**: quien registra no
  /// siempre puede cancelar.
  static const String tiempoExtraCancelar = 'tiempo_extra.cancelar';

  /// NÓMINA 8D — ver los préstamos y descuentos al personal, su plan y su historial. **Aparte
  /// de [personalRead]**: lo que debe cada quien no lo ve cualquiera que ve la lista de
  /// empleados. Los cuatro están en el catálogo desde la migración 0022.
  static const String descuentosVer = 'descuentos.ver';

  /// Registrar un préstamo (con su egreso) o un cobro.
  static const String descuentosCrear = 'descuentos.crear';

  /// Corregir, reprogramar y registrar o corregir un abono.
  static const String descuentosCorregir = 'descuentos.corregir';

  /// Cancelar el saldo o un abono. **Su propio permiso**, aparte de corregir.
  static const String descuentosCancelar = 'descuentos.cancelar';

  // --- Módulo assets (ACTIVOS 9A) -----------------------------------------
  // Los códigos se quedan como `vehiculos.*` (el catálogo los tiene desde 0006/0022); sólo
  // cambió lo que dicen: ahora son de todos los activos, no sólo de vehículos.

  /// Ver los activos, sus tipos, su historial y sus resguardos.
  static const String vehiculosVer = 'vehiculos.ver';

  /// Dar de alta un activo.
  static const String vehiculosCrear = 'vehiculos.crear';

  /// Corregir la ficha de un activo, y los tipos y el texto del resguardo.
  static const String vehiculosModificar = 'vehiculos.modificar';

  /// Entregarlo (cambiar quién lo tiene) y subir sus archivos y el resguardo firmado.
  static const String vehiculosOperar = 'vehiculos.operar';

  /// Darlo de baja y reactivarlo.
  static const String vehiculosArchivar = 'vehiculos.archivar';

  /// Cancelar (llega en 9B, con lecturas y gastos).
  static const String vehiculosCancelar = 'vehiculos.cancelar';

  // --- Módulo purchases_inventory (COMPRAS E INVENTARIO 10A) ----------------
  // Los códigos nacieron en la 0022; en la 0095 sólo cambió lo que dicen.

  /// Ver las compras, su factura y su historial.
  static const String comprasVer = 'compras.ver';

  /// Registrar una compra (y subir su factura).
  static const String comprasCrear = 'compras.crear';

  /// Corregir una compra.
  static const String comprasCorregir = 'compras.corregir';

  /// Cancelar una compra: el dinero regresa y sale lo que entró. **Su propio permiso.**
  static const String comprasCancelar = 'compras.cancelar';

  /// Ver los artículos, lo que hay y sus movimientos.
  static const String inventarioVer = 'inventario.ver';

  // --- Módulo clients_services · EVENTUALES 12A --------------------------------
  // Los códigos nacieron en la 0022; «ver», en la 0098. Un evento es un trabajo de una sola vez.

  /// Ver los eventos: lo que se vende, lo que cuesta, lo que deja, sus cobros y su factura.
  static const String eventualesVer = 'servicios_eventuales.ver';

  /// Registrar un evento, con su anticipo.
  static const String eventualesCrear = 'servicios_eventuales.crear';

  /// Corregir un evento.
  static const String eventualesCorregir = 'servicios_eventuales.corregir';

  /// Cancelar un evento. **Su propio permiso.**
  static const String eventualesCancelar = 'servicios_eventuales.cancelar';

  /// Registrar y cancelar los cobros de un evento.
  static const String eventualesCobrar = 'servicios_eventuales.cobrar';

  /// Registrar la factura de un evento, subir su PDF y XML, y cancelarla.
  static const String eventualesFacturar = 'servicios_eventuales.facturar';

  /// Pagarle al personal de un evento y pagar sus otros costos (12B).
  static const String eventualesPagar = 'servicios_eventuales.pagar';

  /// Revertir un pago al personal o de un costo, con motivo (12B).
  static const String eventualesRevertirPago = 'servicios_eventuales.revertir_pago';

  /// Dar de alta artículos, entradas y traspasos.
  static const String inventarioCrear = 'inventario.crear';

  /// Corregir artículos, categorías, mínimos y cuánto vale lo usado.
  static const String inventarioCorregir = 'inventario.corregir';

  /// Archivar un artículo o reactivarlo.
  static const String inventarioArchivar = 'inventario.archivar';

  /// Ajustar la existencia contra lo contado y cancelar movimientos.
  static const String inventarioAjustarExistencia = 'inventario.ajustar_existencia';

  // --- Módulo payroll ----------------------------------------------------

  static const String payrollRead = 'payroll.read';

  /// Cerrar nómina. **No existe `payroll.manage`**: el backend demuestra aquí que una
  /// acción sensible merece su propio permiso en vez de caber en un «administrar».
  static const String payrollClose = 'payroll.close';

  /// NÓMINA 8A — cambiar cómo paga la empresa: sus calendarios, los bonos y quién va en cada
  /// uno. Cambia cuánto se paga, por eso es aparte de ver.
  static const String nominaConfigurar = 'nomina.configurar';

  /// NÓMINA 8A — generar una nómina de un periodo.
  static const String nominaCrear = 'nomina.crear';

  /// NÓMINA 8B — revisar una nómina en borrador y actualizarla desde Personal.
  static const String nominaModificar = 'nomina.modificar';

  /// NÓMINA 8B — cambiar una nómina ya cerrada, siempre con motivo.
  static const String nominaCorregir = 'nomina.corregir';

  /// NÓMINA 8B — cancelar una nómina, con motivo.
  static const String nominaCancelar = 'nomina.cancelar';

  /// NÓMINA 8C — pagar una nómina cerrada: uno por uno o varios, y sacar el PDF de dispersión.
  /// También deja ver las cuentas completas de cada persona, y cada consulta queda en la auditoría.
  static const String nominaRegistrarPago = 'nomina.registrar_pago';

  /// NÓMINA 8C — corregir un pago (fecha, cuenta, referencia), siempre con motivo.
  static const String nominaCorregirPago = 'nomina.corregir_pago';

  /// NÓMINA 8C — cancelar un pago, con motivo: el dinero vuelve a su cuenta.
  static const String nominaCancelarPago = 'nomina.cancelar_pago';

  // --- Módulo clients_services -------------------------------------------

  static const String clientsServicesRead = 'clients_services.read';

  /// Administrar clientes, servicios, líneas comerciales, contratos y sus archivos.
  ///
  /// Cubre un territorio mucho más amplio que cualquier permiso local equivalente: en
  /// el backend, Contratos y Archivos de cliente **reutilizan este mismo permiso**, sin
  /// código propio.
  static const String clientsServicesManage = 'clients_services.manage';

  /// **Cambiar precios y condiciones comerciales** (migración 0062, C3).
  ///
  /// 🚫 **[clientsServicesManage] DEJÓ DE CUBRIR LAS CONDICIONES**, y ésa es la razón de
  /// que este código exista. Quien tenga `manage` da de alta clientes, servicios y
  /// **líneas** —una línea sin condiciones no cobra nada— y **no puede abrir ni cambiar
  /// una sola condición**.
  ///
  /// ⚠️ **Y NO SE PLIEGA DENTRO DE `puedeModificar`.** Un permiso no se ensancha para una
  /// capacidad nueva: si esto se tradujera a la misma bandera que `manage`, la pantalla
  /// ofrecería botones que el servidor contesta con 403 — que es exactamente lo que
  /// `CapacidadesDeModulo` existe para evitar. Llega al expediente como una bandera propia.
  ///
  /// **No es protegido**, y el backend lo razona: con un solo Maestro, un permiso de
  /// precios protegido sería un precio que el dueño no podría cambiar nunca.
  static const String clientsServicesPricingManage = 'clients_services.pricing.manage';

  // --- Los TRES de portales, y los tres PROTEGIDOS ------------------------
  //
  // 🔑 UN PORTAL ES LA CREDENCIAL DE OTRO, no un dato más del cliente, y por eso los tres
  // son protegidos: el Maestro NO los hereda por su rol y hay que concederlos. Los dos
  // primeros se estrecharon en la migración 0042 —antes entraban con
  // `clients_services.read`— y el tercero nace con la 0069, que es la que le da al portal
  // la contraseña que hasta entonces no tenía.
  //
  // ⚠️ Y SON TRES CÓDIGOS INDEPENDIENTES, no una escalera. Tener `manage` no da `read`, y
  // ninguno de los dos da `reveal`: ESCRIBIR UNA CONTRASEÑA NO DA DERECHO A VERLA, que es
  // el precedente exacto de Telefonía en el escritorio —allá revelar credenciales tiene su
  // propio permiso, que ninguna plantilla concede—.

  /// Consultar los portales de un cliente: nombre, tipo, dirección y usuario.
  ///
  /// **No incluye la contraseña**, ni siquiera saber cuál es: eso es
  /// [clientsServicesPortalsReveal].
  static const String clientsServicesPortalsRead = 'clients_services.portals.read';

  /// Registrar, corregir y archivar portales, **y fijar o borrar su contraseña**.
  ///
  /// Que escribir la contraseña vaya aquí y verla vaya aparte no es una asimetría: quien
  /// configura un acceso **lo recibe por otro canal** y lo captura; quien lo consulta
  /// después está haciendo otra cosa, y es la que deja rastro.
  static const String clientsServicesPortalsManage = 'clients_services.portals.manage';

  /// **Ver la contraseña de un portal** —mostrarla o copiarla— (migración 0069).
  ///
  /// Es el único permiso del catálogo que gobierna un acto que **no cambia nada**, así que
  /// su rastro es sólo el evento de la bitácora: uno por acto, y sin la contraseña dentro.
  static const String clientsServicesPortalsReveal =
      'clients_services.portals.reveal';

  // --- Cómo se cobra un servicio (Cobranza F1) ----------------------------
  //
  // Son del módulo `clients_services` aunque su código no empiece así: los sembró la 0022.

  /// Configurar el cobro de un servicio que todavía no lo tiene, también al darlo de alta.
  static const String configuracionCobroCrear = 'configuracion_cobro.crear';

  /// Mover un cobro **que ya está puesto**: corregirlo, cambiarlo desde una fecha, cancelar
  /// ese cambio y dejar de cobrar.
  static const String configuracionCobroCorregir = 'configuracion_cobro.corregir';

  // --- La agenda de documentos (Cobranza F2) ------------------------------
  //
  // También de `clients_services`, por la 0022. Consultarla es [clientsServicesRead].

  /// Crear los documentos del mes, o uno a mano.
  static const String agendaComercialCrear = 'agenda_comercial.crear';

  /// Mover uno que ya existe: estado, fechas, faltas, ajuste y volver a calcularlo.
  static const String agendaComercialCorregir = 'agenda_comercial.corregir';

  // --- Las cuentas por cobrar (Cobranza F4) -------------------------------

  /// Consultarlas. Es del módulo `finance`.
  static const String finanzasVer = 'finanzas.ver';

  // Los tres actos son de `collections`, y ninguno trae a otro.

  /// Corregir el vencimiento y las observaciones.
  static const String cuentaPorCobrarCorregir = 'cuenta_por_cobrar.corregir';

  /// Anotar, cambiar o quitar una promesa de pago.
  static const String cuentaPorCobrarReprogramarCobro = 'cuenta_por_cobrar.reprogramar_cobro';

  /// Dejar de cobrarla. No tiene regreso.
  static const String cuentaPorCobrarCancelar = 'cuenta_por_cobrar.cancelar';

  // --- Los pagos (Cobranza F5) --------------------------------------------
  //
  // También de `collections`. Consultarlos es [finanzasVer], y ninguno de los cuatro trae a otro.

  /// Registrar un pago, aplicar lo que sobró y subir su comprobante.
  static const String pagosRegistrar = 'pagos.registrar';

  /// Corregir uno ya registrado y reemplazar su comprobante.
  static const String pagosCorregir = 'pagos.corregir';

  /// Quitarlo de una de sus cuentas: ella vuelve a deber.
  static const String pagosCancelarAplicacion = 'pagos.cancelar_aplicacion';

  /// Cancelarlo. No tiene regreso.
  static const String pagosCancelar = 'pagos.cancelar';

  // --- El dinero de la empresa (Finanzas 1) -------------------------------
  //
  // Del módulo `finance`. Consultarlo todo es [finanzasVer], y ningún acto trae a otro.

  /// Poner el saldo inicial de un banco y agregar una caja.
  static const String cuentasFinancierasCrear = 'cuentas_financieras.crear';

  static const String cuentasFinancierasCorregir = 'cuentas_financieras.corregir';

  /// Dejar de usar una caja, y volver a usarla.
  static const String cuentasFinancierasCambiarEstatus =
      'cuentas_financieras.cambiar_estatus';

  /// Transferir entre cuentas, y corregir o cancelar una transferencia.
  static const String cuentasFinancierasTransferir = 'cuentas_financieras.transferir';

  static const String ingresosCrear = 'ingresos.crear';
  static const String ingresosCorregir = 'ingresos.corregir';
  static const String ingresosCancelar = 'ingresos.cancelar';

  static const String egresosCrear = 'egresos.crear';
  static const String egresosCorregir = 'egresos.corregir';
  static const String egresosCancelar = 'egresos.cancelar';

  static const String categoriasFinancierasCrear = 'categorias_financieras.crear';
  static const String categoriasFinancierasCorregir = 'categorias_financieras.corregir';

  /// Archivar una categoría, y volver a usarla.
  static const String categoriasFinancierasArchivar = 'categorias_financieras.archivar';

  // FINANZAS 2 · DEUDAS Y CRÉDITO: cada acto por separado, como en RISEG One. Consultarlas
  // es `finanzas.ver`; cargar un gasto a una tarjeta es `egresos.crear`.
  static const String deudasCrear = 'deudas.crear';
  static const String deudasCorregir = 'deudas.corregir';
  static const String deudasCancelar = 'deudas.cancelar';
  static const String deudasRegistrarPago = 'deudas.registrar_pago';
  static const String deudasCorregirPago = 'deudas.corregir_pago';
  static const String deudasCancelarPago = 'deudas.cancelar_pago';

  // --- Core (sin módulo) -------------------------------------------------
  //
  // ⚠️ AQUÍ FALTABAN CINCO, y el hueco costó un agujero de lectura. Este espejo
  // declaraba DOS códigos core, el de C# declaraba los mismos dos, y de ahí se
  // concluyó que el catálogo tenía dos. `app.platform_permission` tenía DIEZ, y
  // cuatro eran exactamente los que hacían falta para cerrar Organización:
  // estaban sembrados desde la 0022, salían en la pantalla de permisos, se
  // podían conceder, y NINGUNA ruta los leía.
  //
  // Los diez core de la tabla son: los cuatro de `organizacion.*`, los tres de
  // `company.settings.read|manage` y `company.audit.read`, los tres de
  // `usuarios.*` y `reportes.ver`. Los de `usuarios.*` todavía no gobiernan nada y
  // por eso no están aquí: este espejo lista lo que la WEB usa, y añadir un código
  // que nadie lee invitaría a gatear con él. `reportes.ver` entró con Cobranza F7.

  /// Consultar la **estructura**: áreas, puestos, sucursales y tipos.
  ///
  /// No cubre el expediente fiscal, que tiene [companySettingsRead]. La frontera
  /// decide quién ve el RFC.
  static const String organizacionVer = 'organizacion.ver';

  /// Crear áreas, puestos, sucursales y tipos.
  static const String organizacionCrear = 'organizacion.crear';

  /// Corregir lo que existe, y **cerrar o reabrir** una sucursal: es reversible y
  /// no la da de baja.
  static const String organizacionModificar = 'organizacion.modificar';

  /// Desactivar y reactivar —**las dos direcciones**— y participar en el borrado
  /// físico, que además exige ser Maestro.
  static const String organizacionArchivar = 'organizacion.archivar';

  /// Consultar el **expediente** de la empresa y de una sucursal. Lo siembra la
  /// 0052, y es el único que de verdad faltaba en el catálogo.
  static const String companySettingsRead = 'company.settings.read';

  /// Configurar la empresa: el expediente. **Core**: no depende de ningún módulo.
  static const String companySettingsManage = 'company.settings.manage';

  /// Consultar la auditoría de la empresa. Core.
  static const String companyAuditRead = 'company.audit.read';

  /// Entrar a Reportes. Core, y **no basta por sí solo**: cada reporte pide además el
  /// permiso de lo que enseña.
  static const String reportesVer = 'reportes.ver';

  // --- SEVENTRA CUMPLE · lado del cliente (módulo cumple_contratante, 0104) ------
  // Los códigos nacieron en la 0104. CU-3 estrena la web de Cumple.

  /// Ver a los proveedores ligados y las invitaciones.
  static const String cumpleProveedoresVer = 'cumple.proveedores.ver';

  /// Invitar, reenviar, retirar, terminar la liga y pedir el cambio de correo.
  static const String cumpleProveedoresGestionar = 'cumple.proveedores.gestionar';

  /// 5C · «Marcar pagados» en la lista de pagos del día.
  static const String cumplePagosRegistrar = 'cumple.pagos.registrar';

  /// 5C · marcar pagado a quien está en rojo, con motivo. **Protegido**: el Maestro no lo
  /// hereda por su rol.
  static const String cumplePagosConFaltantes = 'cumple.pagos.con_faltantes';

  /// FIRMA DE CONTRATOS (0127) · «Mandar contratos a firmar». Ver en qué va lo puede quien ya ve
  /// al proveedor.
  static const String cumpleContratosFirmar = 'cumple.contratos.firmar';

  /// AJUSTES DE CUMPLE (29-dic) · cambiar el día de pago, la fecha límite, la tolerancia, los
  /// documentos que se piden y las fechas de cada proveedor. El Administrador; los demás ven.
  static const String cumpleFechasEditar = 'cumple.fechas.editar';

  // --- SEVENTRA CUMPLE · lado del proveedor (módulo cumple_proveedor, 0104) -----

  /// Ver a los clientes que lo invitaron.
  static const String cumpleClientesVer = 'cumple.clientes.ver';

  /// Subir lo que le piden sus clientes.
  static const String cumpleEntregasCapturar = 'cumple.entregas.capturar';

  /// Los que la web usa, para pruebas y para recorrer el catálogo. **No es una
  /// concesión**: enumerar los códigos que existen no dice que alguien los posea.
  static const Set<String> todos = {
    cumpleProveedoresVer,
    cumpleProveedoresGestionar,
    cumplePagosRegistrar,
    cumplePagosConFaltantes,
    cumpleContratosFirmar,
    cumpleFechasEditar,
    cumpleClientesVer,
    cumpleEntregasCapturar,
    personalRead,
    personalManage,
    personalSensitiveRead,
    personalSensitiveManage,
    personalSueldoVer,
    personalSueldoCambiar,
    tiempoExtraCrear,
    tiempoExtraCorregir,
    tiempoExtraCancelar,
    descuentosVer,
    descuentosCrear,
    descuentosCorregir,
    descuentosCancelar,
    vehiculosVer,
    vehiculosCrear,
    vehiculosModificar,
    vehiculosOperar,
    vehiculosArchivar,
    vehiculosCancelar,
    comprasVer,
    comprasCrear,
    comprasCorregir,
    comprasCancelar,
    inventarioVer,
    inventarioCrear,
    inventarioCorregir,
    inventarioArchivar,
    inventarioAjustarExistencia,
    eventualesVer,
    eventualesCrear,
    eventualesCorregir,
    eventualesCancelar,
    eventualesCobrar,
    eventualesFacturar,
    eventualesPagar,
    eventualesRevertirPago,
    payrollRead,
    payrollClose,
    nominaConfigurar,
    nominaCrear,
    nominaModificar,
    nominaCorregir,
    nominaCancelar,
    nominaRegistrarPago,
    nominaCorregirPago,
    nominaCancelarPago,
    clientsServicesRead,
    clientsServicesManage,
    clientsServicesPricingManage,
    clientsServicesPortalsRead,
    clientsServicesPortalsManage,
    clientsServicesPortalsReveal,
    configuracionCobroCrear,
    configuracionCobroCorregir,
    agendaComercialCrear,
    agendaComercialCorregir,
    finanzasVer,
    cuentaPorCobrarCorregir,
    cuentaPorCobrarReprogramarCobro,
    cuentaPorCobrarCancelar,
    pagosRegistrar,
    pagosCorregir,
    pagosCancelarAplicacion,
    pagosCancelar,
    cuentasFinancierasCrear,
    cuentasFinancierasCorregir,
    cuentasFinancierasCambiarEstatus,
    cuentasFinancierasTransferir,
    ingresosCrear,
    ingresosCorregir,
    ingresosCancelar,
    egresosCrear,
    egresosCorregir,
    egresosCancelar,
    categoriasFinancierasCrear,
    categoriasFinancierasCorregir,
    categoriasFinancierasArchivar,
    deudasCrear,
    deudasCorregir,
    deudasCancelar,
    deudasRegistrarPago,
    deudasCorregirPago,
    deudasCancelarPago,
    organizacionVer,
    organizacionCrear,
    organizacionModificar,
    organizacionArchivar,
    companySettingsRead,
    companySettingsManage,
    companyAuditRead,
    reportesVer,
  };

  /// Los **protegidos**, que el Maestro no hereda por su rol.
  ///
  /// Se listan porque es la diferencia semántica más grande con el sistema local
  /// —donde el Maestro posee los 95 códigos sin excepción— y la que produciría una
  /// interfaz mentirosa si alguien tradujera «es Maestro» por «puede todo».
  ///
  /// ⚠️ **Eran DOS y ahora son CINCO** (C4): los tres de portales también lo son. El
  /// catálogo del servidor tiene además los dos de sueldo, que esta web todavía no lee —este
  /// espejo lista lo que la web usa, y añadir un código que nadie lee invitaría a gatear
  /// con él—.
  static const Set<String> protegidos = {
    personalSensitiveRead,
    personalSensitiveManage,
    clientsServicesPortalsRead,
    clientsServicesPortalsManage,
    clientsServicesPortalsReveal,
  };

  /// Los **core**: no pertenecen a ningún módulo, así que apagar módulos no los
  /// desactiva.
  ///
  /// ⚠️ **NO TODOS EMPIEZAN POR `company.`**, y una prueba lo daba por hecho. La
  /// convención que parecía existir era una coincidencia de que sólo había dos:
  /// los cuatro de `organizacion.*` son core y no la siguen. Lo que define un
  /// permiso core es `module_code IS NULL` en la tabla, nada del nombre.
  static const Set<String> core = {
    organizacionVer,
    organizacionCrear,
    organizacionModificar,
    organizacionArchivar,
    companySettingsRead,
    companySettingsManage,
    companyAuditRead,
    reportesVer,
  };

  /// Las cuatro **parejas Consultar → escritura** del panel de permisos.
  ///
  /// Marcar una escritura marca su lectura, y la lectura **no se puede quitar**
  /// mientras quede una escritura marcada de su propia familia. Vive aquí porque
  /// este archivo es el dueño de los literales, y la pantalla no puede conocerlos.
  ///
  /// **Sólo SU lectura.** Marcar «Configurar la empresa» marca «Consultar la
  /// empresa», no «Consultar la organización»: son dos familias y colapsarlas
  /// daría el RFC a quien pidió ver la lista de áreas.
  static const Map<String, String> lecturaQueImplica = {
    organizacionCrear: organizacionVer,
    organizacionModificar: organizacionVer,
    organizacionArchivar: organizacionVer,
    companySettingsManage: companySettingsRead,
  };

  /// Las escrituras que dependen de esta lectura, o vacío si no es una lectura
  /// emparejada. Es la pregunta que hace la pantalla al intentar DESMARCAR.
  static Set<String> escriturasQueDependenDe(String lectura) => {
    for (final par in lecturaQueImplica.entries)
      if (par.value == lectura) par.key,
  };
}

/// Los siete módulos de la plataforma. Espejo de `app.platform_module`, cuya tabla es
/// la fuente de verdad.
class ModuloCompany {
  const ModuloCompany._();

  static const String personal = 'personal';
  static const String payroll = 'payroll';
  static const String clientsServices = 'clients_services';
  static const String collections = 'collections';
  static const String finance = 'finance';
  static const String purchasesInventory = 'purchases_inventory';
  static const String assets = 'assets';

  static const Set<String> todos = {
    personal,
    payroll,
    clientsServices,
    collections,
    finance,
    purchasesInventory,
    assets,
  };
}

/// Los módulos que **existen y de los que la web todavía no usa ni un permiso**. Cobranza F4
/// sacó de aquí a `finance` y `collections`.
///
/// Está aquí para que nadie los complete por simetría. La tentación es real —«si hay
/// `personal.read`, habrá `finance.read`»— y el resultado no es una denegación
/// elegante: el backend responde **500**, porque un código fuera de su catálogo
/// significa que un cliente exige algo que nadie sembró, y eso es un error de
/// programación, no una negativa legítima.
///
/// Cuando el servidor siembre esos permisos, se añaden a [PermisoCompany] y esta lista
/// se encoge.
const Set<String> modulosSinPermisos = {
  ModuloCompany.purchasesInventory,
  ModuloCompany.assets,
};

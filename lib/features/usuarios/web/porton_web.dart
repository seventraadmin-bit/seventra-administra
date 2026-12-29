import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/shell/rutas_web.dart' as rutas;
import '../../../core/auth/gestor_de_sesion.dart';
import '../../../core/auth/sesion_remota.dart';
import '../../../core/branding/marca_producto.dart';
import '../../../core/company/company_remota.dart';
import '../../../core/company/gestor_de_company.dart';
// D-56 · EL AVISO DE `beforeunload` SÓLO EXISTE EN EL NAVEGADOR, y esta aplicación
// también compila para Windows: la importación condicional deja el escritorio —y la
// suite, que corre en la VM— con la versión que no hace nada. Es el mismo patrón que
// `candado_entre_pestanas_web.dart` ya usa para la Web Locks API.
import '../../../core/trabajo_sin_guardar/aviso_de_salida.dart';
import '../../../core/trabajo_sin_guardar/aviso_de_salida_web.dart'
    if (dart.library.io) '../../../core/trabajo_sin_guardar/aviso_de_salida_io.dart';
import '../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../core/company/logotipos_de_empresa.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/mensajes_humanos.dart';
import '../../../app/shell/apartados_web.dart' as apartados;
import '../../../app/shell/shell_destinations.dart';
import '../../../app/theme/modo_de_tema_web.dart';
import '../../../core/design_system/design_system_web.dart';
import '../../../core/company/autoridad_de_organizacion.dart';
import '../../../core/fechas/fecha_en_pantalla.dart';
import '../../activos/web/datos/activos_repositorio_http.dart';
import '../../activos/web/presentation/activo_web_screen.dart';
import '../../activos/web/modelos/activo.dart' show ClaseDePendiente;
import '../../activos/web/presentation/activos_web_screen.dart';
import '../../activos/web/presentation/por_atender_web_screen.dart';
import '../../activos/web/presentation/tipos_de_activo_web_screen.dart';
import '../../compras_inventario/web/datos/compras_inventario_repositorio_http.dart';
import '../../compras_inventario/web/presentation/articulo_web_screen.dart';
import '../../compras_inventario/web/presentation/articulos_web_screen.dart';
import '../../compras_inventario/web/presentation/compra_web_screen.dart';
import '../../eventuales/web/datos/eventuales_repositorio_http.dart';
import '../../cumple/web/datos/cumple_repositorio_http.dart';
import '../../cumple/web/modelos/campana.dart';
import '../../cumple/web/presentation/avisos_de_cumple.dart';
import '../../cumple/web/presentation/ajustes_cumple_screen.dart';
import '../../cumple/web/presentation/mis_correos_cumple_screen.dart';
import '../../cumple/web/presentation/este_mes_screen.dart';
import '../../cumple/web/presentation/ficha_de_proveedor_screen.dart';
import '../../cumple/web/presentation/inicio_cumple_screen.dart';
import '../../cumple/web/presentation/invitar_proveedor_screen.dart';
import '../../cumple/web/presentation/mis_clientes_screen.dart';
import '../../cumple/web/presentation/evidencia_cumple_screen.dart';
import '../../cumple/web/presentation/pagos_cumple_screen.dart';
import '../../cumple/web/presentation/paquete_portales_screen.dart';
import '../../cumple/web/presentation/personal_screen.dart';
import '../../cumple/web/presentation/proveedores_cumple_screen.dart';
import '../../eventuales/web/modelos/eventos.dart' show ClaseDeEventoPorAtender, Evento;
import '../../eventuales/web/presentation/evento_web_screen.dart';
import '../../eventuales/web/presentation/eventos_web_screen.dart';
import '../../compras_inventario/web/presentation/compras_web_screen.dart';
import '../../compras_inventario/web/presentation/entrega_web_screen.dart';
import '../../compras_inventario/web/presentation/conteo_web_screen.dart';
import '../../compras_inventario/web/presentation/entregas_web_screen.dart';
import '../../compras_inventario/web/modelos/por_atender.dart';
import '../../compras_inventario/web/presentation/por_atender_inventario_web_screen.dart';
import '../../compras_inventario/web/modelos/reportes_de_inventario.dart';
import '../../compras_inventario/web/presentation/reportes_inventario_web_screen.dart';
import '../../avisos/web/presentation/campana_de_avisos.dart';
import '../../../core/error/result.dart';
import '../../../core/fechas/dia_de_negocio.dart';
import '../../comercial/web/datos/clientes_repositorio_http.dart';
import '../../comercial/web/datos/cobro_repositorio_http.dart';
import '../../comercial/web/datos/condiciones_repositorio_http.dart';
import '../../comercial/web/datos/contratos_repositorio_http.dart';
import '../../comercial/web/presentation/insignia_temporal.dart';
import '../../comercial/web/datos/servicios_repositorio_http.dart';
import '../../comercial/web/presentation/alta_servicio_web_screen.dart';
import '../../comercial/web/presentation/clientes_web_screen.dart';
import '../../comercial/web/presentation/contratos_por_atender_web_screen.dart';
import '../../comercial/web/presentation/expediente_cliente_web_screen.dart';
import '../../comercial/web/presentation/expediente_servicio_web_screen.dart';
import '../../comercial/web/presentation/que_pasa_con_el_contrato.dart';
import '../../comercial/web/presentation/servicios_web_screen.dart';
import '../../comercial/web/presentation/modalidades_de_turno_web_screen.dart';
import '../../comercial/web/presentation/tipos_de_servicio_web_screen.dart';
import '../../finanzas/web/datos/complementos_repositorio_http.dart';
import '../../finanzas/web/datos/cuentas_por_cobrar_repositorio_http.dart';
import '../../finanzas/web/datos/documentos_repositorio_http.dart';
import '../../finanzas/web/datos/festivos_repositorio_http.dart';
import '../../finanzas/web/datos/finanzas_repositorio_http.dart';
import '../../finanzas/web/datos/pagos_repositorio_http.dart';
import '../../finanzas/web/datos/reportes_repositorio_http.dart';
import '../../finanzas/web/modelos/complemento.dart';
import '../../finanzas/web/modelos/cuenta_por_cobrar.dart';
import '../../finanzas/web/modelos/documento_por_emitir.dart';
import '../../finanzas/web/modelos/finanzas.dart';
import '../../finanzas/web/modelos/pago.dart';
import '../../finanzas/web/modelos/reporte_de_cobranza.dart';
import '../../finanzas/web/modelos/reportes_13c.dart';
import '../../finanzas/web/modelos/reportes_del_periodo.dart';
import '../../finanzas/web/presentation/agenda_web_screen.dart';
import '../../finanzas/web/presentation/bancos_y_efectivo_web_screen.dart';
import '../../finanzas/web/presentation/categorias_web_screen.dart';
import '../../finanzas/web/presentation/complemento_web_screen.dart';
import '../../finanzas/web/presentation/complementos_web_screen.dart';
import '../../finanzas/web/presentation/cuenta_financiera_web_screen.dart';
import '../../finanzas/web/presentation/cuenta_por_cobrar_web_screen.dart';
import '../../finanzas/web/presentation/deuda_web_screen.dart';
import '../../finanzas/web/presentation/deudas_web_screen.dart';
import '../../finanzas/web/presentation/cuentas_por_cobrar_web_screen.dart';
import '../../finanzas/web/presentation/documento_web_screen.dart';
import '../../finanzas/web/presentation/festivos_web_screen.dart';
import '../../finanzas/web/presentation/movimiento_web_screen.dart';
import '../../finanzas/web/presentation/movimientos_web_screen.dart';
import '../../finanzas/web/presentation/pago_web_screen.dart';
import '../../finanzas/web/presentation/pagos_web_screen.dart';
import '../../finanzas/web/presentation/piezas_de_documento.dart' show importeEnPantalla;
import '../../finanzas/web/presentation/planeacion_web_screen.dart';
import '../../finanzas/web/presentation/reporte_general_web_screen.dart';
import '../../finanzas/web/presentation/reportes_13c_web_screen.dart';
import '../../finanzas/web/presentation/reportes_web_screen.dart';
import '../../finanzas/web/presentation/resumen_web_screen.dart';
import '../../personal/web/datos/empleados_repositorio_http.dart';
import '../../personal/web/datos/personal_repositorio_http.dart';
import '../../personal/web/presentation/alta_de_empleado.dart';
import '../../personal/web/presentation/bajas_web_screen.dart';
import '../../personal/web/presentation/descuento_web_screen.dart';
import '../../personal/web/presentation/descuentos_web_screen.dart';
import '../../personal/web/presentation/empleados_web_screen.dart';
import '../../personal/web/presentation/expediente_web_screen.dart';
import '../../personal/web/presentation/tiempo_extra_web_screen.dart';
import '../../personal/web/presentation/nomina_web_screen.dart';
import '../../personal/web/presentation/tiempos_extra_web_screen.dart';
import '../../organizacion/web/datos/areas_repositorio_http.dart';
import '../../organizacion/web/datos/cuentas_bancarias_repositorio_http.dart';
import '../../organizacion/web/datos/empresas_repositorio_http.dart';
import '../../organizacion/web/datos/expedientes_repositorio_http.dart';
import '../../organizacion/web/datos/logotipo_repositorio_http.dart';
import '../../organizacion/web/datos/puestos_repositorio_http.dart';
import '../../organizacion/web/datos/sucursales_repositorio_http.dart';
import '../../organizacion/web/modelos/organizacion_propia.dart';
import '../../organizacion/web/presentation/areas_web_screen.dart';
import '../../organizacion/web/presentation/cuentas_bancarias_web_screen.dart';
import '../../organizacion/web/presentation/empresas_administracion_screen.dart';
import '../../organizacion/web/presentation/empresas_web_screen.dart';
import '../../organizacion/web/presentation/primera_empresa_screen.dart';
import '../../organizacion/web/presentation/puestos_web_screen.dart';
import '../../organizacion/web/presentation/sucursales_web_screen.dart';

import '../../../core/branding/fondo_azul_seventra.dart';
import 'datos/usuarios_repositorio_http.dart';
import 'entrada/eleccion_de_producto_screen.dart';
import 'login_web_screen.dart';
import 'mi_cuenta/mi_cuenta_repositorio_http.dart';
import 'mi_cuenta/mi_cuenta_web_screen.dart';
import 'marca_seventra.dart';
import 'marco_administra.dart';
import '../../inicio/web/presentation/buscador_global.dart';
import '../../inicio/web/presentation/inicio_web_screen.dart';
import '../../personal/web/modelos/plantilla.dart' show FiltrosDeEmpleados;
import 'presentation/auditoria_legible.dart';
import 'presentation/auditoria_web_screen.dart';
import 'presentation/sin_accesos_web_screen.dart';
import 'presentation/usuarios_web_screen.dart';
import 'selector_de_empresa_screen.dart';

/// El portón de Administra en la nube: **quién entra, a qué empresa, y qué ve**.
///
/// ES EL ÚNICO SITIO QUE DECIDE QUÉ PANTALLA SE MUESTRA, y por eso ni el login ni el
/// selector navegan: publican su resultado en su gestor y éste reacciona. Dos sitios
/// decidiendo lo mismo es cómo se acaba viendo el selector después de haber entrado.
///
/// LAS DOS PREGUNTAS SON SEPARADAS Y SE RESUELVEN EN ORDEN:
///
/// ```
/// ¿quién eres?            ¿con qué empresa?
/// ─────────────           ─────────────────
/// sin resolver  → espera
/// no autenticado → LOGIN
/// sin confirmar → aviso y reintentar     (hay credencial, no hubo respuesta)
/// autenticado   →        sin resolver     → resolver() y espera
///                        sin acceso       → aviso, sin salida más que salir
///                        hay que elegir   → SELECTOR
///                        activa           → ÁREAS
///                        no resuelta      → aviso y reintentar
/// ```
///
/// ✅ **YA HAY ROUTER, Y LAS DOS PREGUNTAS DE ARRIBA SIGUEN MANDANDO** (D-39). Aquí decía
/// «no hay `go_router` y es deliberado», con su razón: una ruta que se pudiera escribir a
/// mano prometería una pantalla que la sesión quizá no permite. **Esa razón no se
/// abandonó: se implementó.** Mientras no hay empresa abierta el guardia del router no
/// toca la dirección y este portón sigue decidiendo qué se ve —login, selector, espera o
/// aviso—; cuando la empresa abre, la dirección pedida se recupera **sólo si esta sesión
/// la puede ver**.
///
/// Así que de la dirección sale **dónde estás** —apartado, pestaña y lo que se abrió
/// dentro— y del contexto que confirmó el servidor sale **qué puedes**. Nunca al revés.
///
/// ✅ **`restricted` SE ESCUCHA desde C1** (era la deuda D-46), por los dos lados y en ese
/// orden de autoridad:
///
///  · **al intentar**, que es quien manda: el 402 del servidor lo traduce
///    [MensajesHumanos.deMutacion] en un solo sitio, para las dieciséis mutaciones que
///    antes mostraban «no permite la operación normal» tal como llegaba;
///  · **antes de intentar**, en la franja del pie: «Suscripción limitada: sólo consulta»,
///    para no enterarse después de haber llenado un formulario.
///
/// **No se deshabilita ningún botón.** Quien decide si una escritura procede es el
/// servidor, y una pantalla que los apaga por su cuenta acaba apagándolos cuando no debía
/// —y entonces nadie puede ver el mensaje que lo explica—.
class PortonWeb extends StatefulWidget {
  const PortonWeb({
    required this.repositorioDeLogotipos,
    this.repositorioDeMiCuenta,
    required this.gestorDeSesion,
    required this.gestorDeCompany,
    required this.guardia,
    required this.repositorioDeAreas,
    required this.repositorioDeClientes,
    required this.repositorioDeContratos,
    required this.repositorioDeCondiciones,
    required this.repositorioDeCobro,
    required this.repositorioDeDocumentos,
    required this.repositorioDeCuentasPorCobrar,
    required this.repositorioDePagos,
    required this.repositorioDeComplementos,
    required this.repositorioDeFinanzas,
    required this.repositorioDeReportes,
    required this.repositorioDeFestivos,
    required this.repositorioDeCuentas,
    required this.repositorioDeEmpresas,
    required this.repositorioDeExpedientes,
    required this.repositorioDePuestos,
    required this.repositorioDeServicios,
    required this.repositorioDeSucursales,
    required this.repositorioDeUsuarios,
    required this.repositorioDeEmpleados,
    required this.repositorioDePersonal,
    required this.modoDeTema,
    this.repositorioDeActivos,
    this.repositorioDeCompras,
    this.repositorioDeEventos,
    this.repositorioDeCumple,
    this.relecturaDeAvisos,
    super.key,
  });

  /// Con qué se le dice a la campana que vuelva a preguntar. El arranque lo comparte con el
  /// cliente HTTP, que es quien sabe que algo se guardó. Sin él, el portón usa uno suyo.
  final RelecturaDeAvisos? relecturaDeAvisos;

  /// **Claro, oscuro o el del sistema.** Lo elige la persona en la barra superior, y el
  /// `MaterialApp` lo escucha: el portón sólo lo deja llegar a la barra.
  final ModoDeTemaWeb modoDeTema;

  /// El del logotipo de la empresa. **Llega construido, como los otros seis**: ninguna
  /// pantalla toca el cliente HTTP, y hay un guardia que lo vigila.
  final LogotipoRepositorioHttp repositorioDeLogotipos;

  final GestorDeSesion gestorDeSesion;
  final GestorDeCompany gestorDeCompany;

  /// Quién tiene trabajo sin guardar ahora mismo (D-56).
  ///
  /// ⚠️ **SE RECIBE Y NO SE CREA, y el cambio es de D-56.** Nacía aquí, y lo movió al
  /// arranque una dependencia circular: el `onExit` del router tiene que preguntarle, y el
  /// router es quien construye este portón. **Es uno por sesión** — dos guardias serían
  /// dos respuestas distintas a la misma pregunta, y la que mandara sería la del azar.
  final GuardiaDeSalida guardia;

  final AreasRepositorioHttp repositorioDeAreas;

  /// C1 — la cartera comercial. **El primer repositorio de un módulo CONTRATADO**: los
  /// seis anteriores son del núcleo, y éste sólo responde si la empresa tiene
  /// `clients_services` habilitado. No hace falta comprobarlo aquí: los permisos
  /// efectivos ya excluyen los de un módulo apagado, así que la pestaña no se ofrece.
  final ClientesRepositorioHttp repositorioDeClientes;

  /// W1 — los **contratos** del cliente: el papel, su cobertura y sus renovaciones. Mismo
  /// módulo que [repositorioDeClientes]; va aparte porque **renovar** pide además el
  /// permiso de precios.
  final ContratosRepositorioHttp repositorioDeContratos;

  /// C3 — las **líneas comerciales** de un servicio, sus condiciones y el sueldo de
  /// referencia. Es del mismo módulo que [repositorioDeClientes] y va aparte porque sus
  /// rutas piden **otro permiso**: `clients_services.pricing.manage`.
  final CondicionesRepositorioHttp repositorioDeCondiciones;

  /// Cobranza F1 — cómo se cobra cada servicio.
  final CobroRepositorioHttp repositorioDeCobro;

  /// Cobranza F2 — la agenda: las facturas y los recibos que hay que sacar.
  final DocumentosRepositorioHttp repositorioDeDocumentos;

  /// Cobranza F4 — quién debe, cuánto y desde cuándo.
  final CuentasPorCobrarRepositorioHttp repositorioDeCuentasPorCobrar;

  /// Cobranza F5 — qué dinero entró y qué cuentas cubrió.
  final PagosRepositorioHttp repositorioDePagos;

  /// Cobranza F6 — qué pagos faltan de complementar y cuáles ya están.
  final ComplementosRepositorioHttp repositorioDeComplementos;

  /// Finanzas 1 — cuánto dinero hay y dónde, lo que entra, lo que sale y en qué se va.
  final FinanzasRepositorioHttp repositorioDeFinanzas;

  /// Cobranza F7 — la cobranza del mes y la cartera a hoy.
  final ReportesRepositorioHttp repositorioDeReportes;

  /// Cobranza F7 — los días festivos, en Configuración.
  final FestivosRepositorioHttp repositorioDeFestivos;

  /// Cobranza F1 — las cuentas donde le depositan a la empresa. Es de Organización.
  final CuentasBancariasRepositorioHttp repositorioDeCuentas;

  /// E2 — la administración de empresas de la Organization, y la lectura de **la
  /// autoridad propia** sobre ella. Es otro plano que los expedientes: otra puerta
  /// —`companies.manage`, y Owner para descartar— y otras rutas.
  final EmpresasRepositorioHttp repositorioDeEmpresas;

  /// Los dos expedientes —empresa y sucursal—, que comparten repositorio porque
  /// comparten la forma del domicilio y las dos respuestas de error que nadie más
  /// tiene.
  final ExpedientesRepositorioHttp repositorioDeExpedientes;

  final PuestosRepositorioHttp repositorioDePuestos;

  /// C2 — los servicios y su catálogo de tipos. Separado del de clientes a propósito:
  /// son dos agregados con contratos distintos.
  final ServiciosRepositorioHttp repositorioDeServicios;

  final SucursalesRepositorioHttp repositorioDeSucursales;
  final UsuariosRepositorioHttp repositorioDeUsuarios;

  /// C2 — los empleados, **sólo para el selector del supervisor de un servicio**.
  ///
  /// ⚠️ **Personal NO está mudado**: esto es una lectura y nada más. Vive aquí porque el
  /// expediente de un servicio la necesita, y su permiso es `personal.read` —de otro
  /// módulo—, que es justo lo que `puedeElegirSupervisor` resuelve.
  final EmpleadosRepositorioHttp repositorioDeEmpleados;

  /// PERSONAL 6 — Empleados, el expediente y Bajas. Sólo lee.
  final PersonalRepositorioHttp repositorioDePersonal;

  /// ACTIVOS 9A. Nulo sólo en pruebas que no llegan a Activos.
  final ActivosRepositorioHttp? repositorioDeActivos;

  /// COMPRAS E INVENTARIO 10A. Nulo sólo en pruebas que no llegan ahí.
  final ComprasInventarioRepositorioHttp? repositorioDeCompras;

  /// EVENTUALES 12A. Nulo sólo en pruebas que no llegan ahí.
  final EventualesRepositorioHttp? repositorioDeEventos;

  /// CU-3 · SEVENTRA CUMPLE: proveedores e invitaciones del contratante, clientes del
  /// proveedor. Nulo en las pruebas que no lo montan: sus pestañas dicen «falta conectar».
  final CumpleRepositorioHttp? repositorioDeCumple;

  /// ENTRADA Y SEGURIDAD (28-dic-2026) · «Mi cuenta › Seguridad». Nulo en las pruebas que
  /// no lo montan: entonces el avatar no abre nada.
  final MiCuentaRepositorioHttp? repositorioDeMiCuenta;

  @override
  State<PortonWeb> createState() => _PortonWebState();
}

class _PortonWebState extends State<PortonWeb> {
  /// Si ya se pidió resolver la empresa para la sesión actual.
  ///
  /// NO ES UNA OPTIMIZACIÓN. `resolver()` es «single-flight» y una segunda llamada
  /// simultánea es inofensiva, pero una que llegue **después** de que la primera
  /// termine sí vuelve a pedir. Y como `CompanyNoResuelta` es un estado publicado,
  /// reaccionar a él llamando a `resolver()` otra vez construiría un bucle contra un
  /// servidor caído. Así que se pide una vez por sesión, y reintentar es del usuario.
  bool _empresaPedida = false;

  /// La última dirección visitada de cada apartado, **para que volver te deje donde
  /// estabas**.
  ///
  /// ## Por qué hace falta aunque ya haya router
  ///
  /// **Es la única función que el router NO regala.** La dirección guarda dónde estás
  /// AHORA; no guarda que hace cinco minutos estabas en Configuración › Auditoría. Sin
  /// este mapa, pulsar «Configuración» en el menú te llevaría siempre a su primera
  /// pestaña, y el escritorio no hace eso.
  ///
  /// Se guarda la **dirección completa** y no el id de la pestaña, porque así también
  /// se vuelve a lo que estuviera abierto dentro de ella.
  final Map<String, String> _ultimaDireccionPorApartado = {};

  /// CU-3 · El producto cuyo menú se ve, y dónde se quedó cada uno, para volver ahí al
  /// cambiar de Administra a Cumple y de regreso.
  apartados.ProductoDelMenu _productoActivo = apartados.ProductoDelMenu.administra;

  /// ENTRADA ÚNICA (28-dic-2026) · se acaba de entrar con la contraseña en ESTA pestaña:
  /// si la empresa tiene Administra y Cumple, se pregunta «¿A dónde entras?» una vez. Al
  /// recargar con la sesión guardada no se pregunta.
  bool _preguntarProducto = false;
  final Map<apartados.ProductoDelMenu, String> _ultimaDireccionPorProducto = {};

  /// Lo último que se vio en la agenda —mes y filtros—, para que **volver de un documento**
  /// deje donde se estaba. Con su empresa: los filtros de una no sirven en otra.
  ({String empresaId, VistaDeAgenda vista})? _ultimaAgenda;

  /// Lo mismo, para volver de una cuenta por cobrar.
  ({String empresaId, VistaDeCuentas vista})? _ultimasCuentas;

  /// Y para volver de un pago.
  ({String empresaId, VistaDePagos vista})? _ultimosPagos;

  /// Y para volver de un complemento.
  ({String empresaId, VistaDeComplementos vista})? _ultimosComplementos;

  /// Y para volver de un ingreso o de un egreso, cada uno a lo suyo.
  final Map<ClaseDeMovimiento, ({String empresaId, VistaDeMovimientos vista})>
  _ultimosMovimientos = {};

  /// PERSONAL 7A — el alta que se acaba de hacer: su expediente abre con el aviso verde.
  /// Sólo sirve a ese expediente; al abrir otro ya no aplica.
  AltaHecha? _altaReciente;

  /// **Cuándo tiene que volver a preguntar la campana de avisos.**
  ///
  /// Uno por sesión, y vive aquí porque los dos motivos se conocen desde aquí: **cambiar
  /// de pantalla** —que es la dirección, y la dirección la lee el portón— y **una acción
  /// que mueve lo que se avisa**, que llega por el callback de la pantalla que la hizo.
  late final RelecturaDeAvisos _relecturaDeAvisos =
      widget.relecturaDeAvisos ?? RelecturaDeAvisos();

  /// La última dirección con la que se mandó preguntar, para no repetir.
  ///
  /// Nula significa **que todavía no se ha pintado nada**, y entonces no se avisa: la
  /// campana ya lee al montarse, y avisar también dejaría dos lecturas idénticas en el
  /// arranque.
  String? _direccionDeLosAvisos;

  /// Los logotipos de las empresas, pedidos una vez cada uno.
  ///
  /// Vive aquí y no en cada pantalla porque lo usan **dos**: el selector al entrar y el
  /// menú de la barra. Con una caché por pantalla, abrir el menú volvería a descargar lo
  /// que el selector acababa de traer.
  late final LogotiposDeEmpresa _logotipos = LogotiposDeEmpresa(_leerLogotipo);

  /// La autoridad de Organization de esta persona, **pedida una vez por organización**.
  ///
  /// Vive aquí y no en la pantalla de Empresa por la misma razón que los permisos de
  /// Company: el portón es el único que lee autoridad, y si cada pantalla la pidiera, dos
  /// partes de la interfaz podrían discrepar sobre lo que dijo el servidor.
  ///
  /// **Nula significa dos cosas y las dos llevan al mismo sitio:** que no se ha pedido
  /// todavía, o que esta persona **no es miembro** de la Organization —el caso de la
  /// mayoría: un Maestro administra *su* empresa y no gobierna la organización—. En las
  /// dos, la pestaña de administración no existe.
  AutoridadDeOrganizacion? _autoridad;

  /// De qué organización es [_autoridad], para volver a pedirla si se cambia de empresa
  /// a otra de **otra** organización. Sin esto, alguien con acceso a dos clientes
  /// arrastraría la autoridad del primero.
  String? _autoridadDe;

  /// Cómo se suelta el aviso del navegador de antes de recargar o cerrar la pestaña.
  ///
  /// Se instala en [initState] y se suelta en [dispose], como un oyente cualquiera. En el
  /// escritorio no instala nada —y la suite corre ahí—, que es lo que explica
  /// `aviso_de_salida_io.dart`.
  late final SoltarAvisoDeSalida _soltarElAviso;

  /// Adapta el repositorio a lo que la caché espera.
  ///
  /// ⚠️ **UN FALLO SE LANZA, NO SE DEVUELVE COMO NULO.** Nulo significa «esta empresa no
  /// tiene logotipo» y la caché lo recuerda para no volver a preguntar; un bache de red
  /// significa «no se pudo preguntar» y **no se puede recordar**, o la empresa se
  /// quedaría con iniciales el resto de la sesión por un segundo malo. La caché atrapa la
  /// excepción, enseña las iniciales y deja la puerta abierta al siguiente intento.
  Future<Uint8List?> _leerLogotipo(String companyId) async {
    final resultado = await widget.repositorioDeLogotipos.leer(companyId);

    return resultado.when(
      ok: (bytes) => bytes,
      failure: (fallo) => throw _NoSePudoLeerElLogotipo(fallo),
    );
  }

  /// E3 · Si esta persona puede crear su **primera** empresa, y dónde.
  ///
  /// ## Por qué esto vive en el portón y no en el gestor
  ///
  /// `GestorDeCompany` responde una sola pregunta —«¿qué empresa está abierta?»— y la
  /// sigue respondiendo igual. Esto es del plano de **Organization**, y meterlo dentro
  /// de la puerta de Company habría hecho que la puerta llamara a rutas de
  /// organización y cambiado un contrato que ya tiene pruebas.
  ///
  /// ## Por qué hace falta una averiguación y no basta con lo que ya hay
  ///
  /// Con cero empresas, `GET /companies` responde `[]`, y esa respuesta **no lleva
  /// ningún `organizationId` dentro**. Sin él no hay a quién preguntarle por la
  /// autoridad, así que la rama de «no tienes ninguna empresa» necesita dos lecturas
  /// más: la lista de organizaciones y, por cada una, la membresía.
  ///
  /// Nulo = todavía no se ha preguntado. Se pide **una vez por sesión** y se olvida al
  /// cerrarla, igual que la empresa.
  _DondeCrear? _dondeCrear;

  /// Qué averiguación es la vigente.
  ///
  /// ⚠️ **ES UN CANDADO CONTRA UNA FUGA ENTRE CUENTAS, no una optimización.** Si alguien
  /// cierra sesión y entra otra persona mientras las lecturas están en vuelo, la
  /// respuesta de la primera llegaría después y le enseñaría a la segunda **las
  /// organizaciones de la primera**. Con el contador, una respuesta de otra generación se
  /// descarta sin tocar nada. Es el mismo mecanismo que `GestorDeCompany` usa para no
  /// publicar la empresa de una resolución que ya caducó.
  int _generacionDeDondeCrear = 0;

  /// Cómo se llama cada fila cuyo expediente alguien abrió, para el rastro.
  ///
  /// ## Por qué esto NO es la vía que D-39 quitó
  ///
  /// Lo que la pantalla publicaba antes era **dónde estabas** —«se abrió Tipos de
  /// sucursal»—, y eso es navegación: un aviso que alguien tenía que acordarse de
  /// mandar, y que mentía si se olvidaba. Pasó: el rastro se quedó diciendo «Editar»
  /// estando en la administración de empresas.
  ///
  /// Lo que se guarda aquí es **cómo se llama una fila que la pantalla ya tiene
  /// cargada**, que es un dato y no un estado. Si no llega, el rastro sigue siendo
  /// correcto —dice «Expediente»—, sólo menos específico. **No hay nada que pueda
  /// quedarse pegado**, porque quien decide si se enseña es la dirección.
  ///
  /// **Y el nombre NO va en la URL**, que es la decisión del dueño del 25 de octubre de
  /// 2026: sería estado disfrazado de dirección, y quedaría viejo en cuanto alguien
  /// renombrara la sucursal.
  final Map<String, String> _nombrePorId = {};

  /// El tercer segmento del rastro, **leído de la dirección**.
  ///
  /// `/organizacion/sucursales/tipos` → «Tipos de sucursal».
  /// `/organizacion/sucursales/<id>/expediente` → «Expediente», y «Expediente de
  /// Matriz» en cuanto la pantalla haya cargado esa sucursal.
  String? _rastroDeDentro(String? pestanaId, rutas.UbicacionWeb? ubicacion) {
    final dentro = ubicacion?.dentro;
    final pestana = pestanaId ?? '';

    // LO QUE LA PANTALLA NO ABRE, EL RASTRO NO LO NOMBRA. Hoy la única dirección que
    // puede llegar hasta aquí sin abrirse es la administración de empresas, que pide
    // autoridad de Organization — y la regla vive en `rutas_web.dart`, probada sola.
    if (!rutas.seAbreLoDeDentro(
      pestana,
      dentro,
      puedeAdministrarEmpresas: _autoridad?.puedeAdministrarEmpresas ?? false,
    )) {
      return null;
    }

    return rutas.rastroConNombre(
      rutas.nombreDeLoDeDentro(pestana, dentro),
      _nombrePorId[rutas.idDeLoDeDentro(pestana, dentro)],
    );
  }

  /// Apunta cómo se llama una fila, para que el rastro la nombre.
  void _conocerElNombre(String id, String nombre) {
    if (!mounted || _nombrePorId[id] == nombre) return;

    setState(() => _nombrePorId[id] = nombre);
  }

  /// P2 · Escucha cuándo la pestaña vuelve al frente, para ponerse al día.
  ///
  /// ## Por qué el foco y no un sondeo
  ///
  /// El caso real es exactamente éste: a alguien le retiran un permiso **mientras está
  /// en otra ventana**. Al volver, lo primero que hace es mirar la pantalla — y es el
  /// único instante en el que una lectura de más vale la pena. Un sondeo periódico
  /// pediría el contexto cada minuto para enterarse de algo que pasa una vez al mes.
  ///
  /// La otra mitad la pone `VigilanteDeContexto`: si la pantalla ya estaba al frente y
  /// el servidor rechaza por permiso, se pone al día en ese momento.
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();

    widget.gestorDeSesion.estadoObservable.addListener(_alCambiarLaSesion);
    widget.gestorDeCompany.estadoObservable.addListener(_repintar);

    // `onResume` y no `onShow`: en la web, volver a la pestaña pasa por los dos, y
    // `onResume` es el que marca que la aplicación vuelve a ser la que manda.
    _ciclo = AppLifecycleListener(onResume: _alVolverAlFrente);

    // D-56 · EL TERCER CAMINO: recargar y cerrar la pestaña. No pasan por el router ni
    // por aquí —los decide el navegador y después no corre ni una línea de Dart—, así que
    // lo único que se puede hacer es dejarle la pregunta puesta.
    //
    // SE INSTALA UNA VEZ Y PREGUNTA CADA VEZ: lo que se le entrega es la pregunta, no la
    // respuesta. Con el valor capturado aquí, el aviso quedaría decidido para siempre con
    // lo que fuera verdad en el arranque — que es «no hay nada que perder».
    _soltarElAviso = instalarAvisoDeSalida(
      () => hayQueFrenarLaSalida(widget.guardia),
    );

    // El arranque empieza preguntando si hay una sesión guardada. El resultado lo
    // publica el gestor, así que aquí no hace falta el `Future`.
    widget.gestorDeSesion.restaurar();
  }

  @override
  void dispose() {
    _soltarElAviso();
    if (widget.relecturaDeAvisos == null) _relecturaDeAvisos.dispose();
    _ciclo.dispose();
    widget.gestorDeSesion.estadoObservable.removeListener(_alCambiarLaSesion);
    widget.gestorDeCompany.estadoObservable.removeListener(_repintar);
    super.dispose();
  }

  /// La pestaña volvió al frente: lo que se pinta puede llevar minutos viejo.
  ///
  /// **Sólo con una empresa abierta.** En el login o en el selector no hay contexto que
  /// poner al día, y el gestor ya lo comprueba; pedirlo desde aquí además sería una
  /// petición por cada vez que alguien cambia de pestaña sin haber entrado.
  void _alVolverAlFrente() {
    if (widget.gestorDeCompany.estado is! CompanyActiva) return;

    widget.gestorDeCompany.avisarDeContextoDesactualizado(alVolverAlFrente: true);
  }

  void _repintar() {
    if (mounted) setState(() {});
  }

  void _alCambiarLaSesion() {
    final estado = widget.gestorDeSesion.estado;

    // CERRAR SESIÓN TIENE QUE OLVIDAR LA EMPRESA, y no por limpieza: si no, el
    // siguiente que entre en este navegador vería un instante la empresa del
    // anterior mientras se resuelve la suya.
    if (estado is NoAutenticado) {
      _empresaPedida = false;
      widget.gestorDeCompany.olvidarSeleccion();

      // Y LA AVERIGUACIÓN DE E3 TAMBIÉN SE OLVIDA: es sobre las organizaciones de esta
      // persona, no de la siguiente que entre en este navegador. Subir la generación
      // invalida además la que pueda estar EN VUELO, que es lo que de verdad podría
      // enseñarle a la siguiente cuenta las organizaciones de la anterior.
      _dondeCrear = null;
      _generacionDeDondeCrear++;

      // Y LOS LOGOTIPOS TAMBIÉN. La lista de empresas de la siguiente persona no tiene
      // por qué parecerse a la de ésta, y una caché con logotipos ajenos es una imagen
      // de otro cliente esperando a que alguien la pinte.
      _logotipos.olvidar();

      // Y LOS NOMBRES DEL RASTRO, por lo mismo: son filas de la empresa de esta
      // persona, y aunque los ids sean irrepetibles, guardar nombres de otra cuenta
      // entre sesiones no tiene ninguna razón para existir.
      _nombrePorId.clear();
    }

    _repintar();
  }

  /// Pide resolver la empresa si toca. Se llama desde el `build`, **pero no cambia
  /// estado durante el build**: `resolver()` es asíncrono y publica después.
  void _pedirEmpresaSiHaceFalta() {
    if (_empresaPedida) return;

    _empresaPedida = true;
    widget.gestorDeCompany.resolver();
  }

  Future<void> _cerrarSesion() => widget.gestorDeSesion.cerrarSesion();

  /// Qué hacer cuando la administración de empresas (E2) cambió alguna.
  ///
  /// ⚠️ **ANTES ESTO LLAMABA A `resolver()` Y ERA UN DEFECTO**, de los que sólo se ven
  /// usando el producto: desde E1-B, resolver con varias empresas **siempre** publica
  /// «hay que elegir», así que crear, desactivar, reactivar o descartar devolvía a
  /// **«Elige una empresa»** y sacaba a la persona de donde estaba trabajando.
  ///
  /// La distinción es la que pidió el dueño, y es la correcta:
  ///
  ///  · **si la afectada es la empresa ABIERTA**, hay que resolver de verdad: su
  ///    contexto —permisos, módulos, nombre— acaba de cambiar o de dejar de existir, y
  ///    seguir pintando el anterior sería pintar algo que ya no es;
  ///  · **si es otra**, basta releer la lista y repintar. La empresa activa no se ha
  ///    movido, así que nadie tiene que volver a elegir nada.
  ///
  /// Hoy la pantalla **no ofrece** tocar la empresa abierta —el menú dice «cambia de
  /// empresa primero»— así que la primera rama no se alcanza desde ahí. Existe porque
  /// esta decisión no debe depender de que una pantalla siga comportándose así.
  Future<void> _refrescarTrasAdministrar(String? afectada, String activa) async {
    if (afectada == activa) {
      await widget.gestorDeCompany.resolver();
      return;
    }

    await widget.gestorDeCompany.refrescarDisponibles();

    // EL `setState` ES NECESARIO Y NO SOBRA: `refrescarDisponibles` no publica ningún
    // estado a propósito —la empresa activa no cambió—, así que nada repintaría el menú
    // de la barra, que lee la lista en el `build` del marco.
    if (mounted) setState(() {});
  }

  /// Cambiar de empresa desde la barra inferior. **El único camino que hay.**
  ///
  /// Vive aquí y no en el marco porque son tres pasos que no son de pintar una cáscara:
  /// preguntar por lo que se perdería, pedirle el cambio al gestor, y decir qué pasó.
  Future<void> _cambiarEmpresa(CompanyDisponible empresa) async {
    // 1 · LO QUE SE PERDERÍA. La pantalla de encima es la que sabe; el guardia sólo
    // transmite. Sin nadie registrado no hay cambios, y eso es deliberado: lo explica
    // `GuardiaDeSalida`.
    if (widget.guardia.hayCambiosSinGuardar) {
      // ⚠️ **ESTA PREGUNTA SE QUEDA AQUÍ Y NO SE FUE AL `onExit`** (D-56): cambiar de
      // empresa **no cambia la dirección** —cambia el contexto—, así que el router no se
      // entera. Es el único de los cuatro caminos que no es ni una navegación ni una
      // salida del navegador.
      //
      // Y DICE QUÉ TIENE CAMBIOS, igual que la del router, pero ésta **sí sabe a dónde
      // va**: la empresa está en el menú que se acaba de pulsar.
      final confirmado = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Cambiar de empresa sin guardar?',
        message:
            'Tienes cambios sin guardar en '
            '${widget.guardia.queSePierde ?? 'este formulario'}. '
            'Si cambias a ${empresa.companyName}, se perderán.',
        confirmLabel: 'Cambiar sin guardar',
        cancelLabel: 'Seguir editando',
      );

      // CANCELAR NO HACE NADA, ni siquiera deja el menú abierto: el menú ya se cerró
      // al elegir, y volver a abrirlo sería devolver a alguien a un sitio del que
      // acaba de salir.
      if (confirmado != true || !mounted) return;
    }

    // 2 · EL CAMBIO. `cambiarA` es todo o nada: confirma el contexto antes de publicar,
    // y si falla la empresa anterior sigue activa. Recordar la nueva también es suyo.
    final resultado = await widget.gestorDeCompany.cambiarA(empresa.companyId);

    if (!mounted) return;

    // 3 · Y SE DICE. Cambiar de empresa cambia el menú, los permisos y los datos: un
    // cambio así de grande sin una palabra deja a cualquiera comprobando la barra para
    // saber si pasó algo.
    resultado.when(
      ok: (_) => RisegFeedback.showSuccess(
        context,
        'Ahora trabajas en ${empresa.companyName}',
      ),
      failure: (fallo) =>
          RisegFeedback.showError(context, MensajesHumanos.deEmpresa(fallo)),
    );
  }

  /// La empresa activa, dentro del marco de Administra.
  ///
  /// EL MARCO SE MONTA AQUÍ Y NO DENTRO DE CADA PANTALLA, y es la misma razón por la
  /// que el portón es el único que decide qué se ve: si cada sección dibujara su
  /// propia barra lateral, las nueve acabarían pareciéndose sólo por casualidad.
  ///
  /// **EL MENÚ ENSEÑA SÓLO LO QUE SE PUEDE ABRIR.**
  ///
  /// ⚠️ Hasta el 21 de octubre de 2026 enseñaba **los nueve apartados**, y los que no
  /// tenían pantalla salían con «Próximamente» y un aviso que decía «todavía se usa
  /// desde la aplicación de escritorio». Esa frase es interna: tiene sentido para
  /// RISEG, que es piloto y sí tiene escritorio, y ninguno para un cliente nuevo. El
  /// razonamiento de entonces —«enseñar sólo lo mudado dejaría a un cliente sin saber
  /// si el resto llegará»— se cambió por el del dueño: un menú de siete entradas que
  /// no llevan a ninguna parte tampoco dice nada bueno de lo que se compró.
  ///
  /// Y trae una consecuencia que antes no existía: **se puede quedar sin ningún
  /// apartado visible**. Pasa con quien no tiene ningún permiso, y se recibe con
  /// [_SinAccesos] en vez de una pantalla en blanco o un reventón.
  /// E3 · Averigua si quien no tiene ninguna empresa **puede crear la primera**.
  ///
  /// Dos lecturas: la lista de organizaciones con membresía activa y, por cada una, la
  /// membresía propia con sus permisos. Se queda con las organizaciones donde consta la
  /// autoridad —Owner, o `companies.manage`—.
  ///
  /// ⚠️ **UN FALLO NO SE CONVIERTE EN «no puedes».** Si cualquiera de las lecturas
  /// falla, el resultado es [_NoSePudoPreguntar] y la pantalla ofrece reintentar. Dos
  /// razones: *ausencia nunca es cero*, y con varias organizaciones un fallo parcial
  /// dejaría fuera un destino legítimo sin que nadie se enterara — y de esa lista sale
  /// dónde va a NACER una empresa.
  ///
  /// **No cambia estado durante el `build`**: publica después, igual que la resolución
  /// de la empresa y la autoridad.
  void _pedirDondeCrearSiHaceFalta() {
    if (_dondeCrear != null) return;

    _dondeCrear = const _Buscando();
    _averiguarDondeCrear(++_generacionDeDondeCrear);
  }

  Future<void> _averiguarDondeCrear(int generacion) async {
    /// Lo que publica un resultado **sólo si sigue siendo el vigente**.
    void publicar(_DondeCrear resultado) {
      if (!mounted || generacion != _generacionDeDondeCrear) return;
      setState(() => _dondeCrear = resultado);
    }

    final organizaciones = await widget.repositorioDeEmpresas
        .listarOrganizaciones();

    final lista = organizaciones.when(
      ok: (valor) => valor,
      failure: (_) => null,
    );

    if (lista == null) {
      publicar(const _NoSePudoPreguntar());
      return;
    }

    final conAutoridad = <OrganizacionPropia>[];

    for (final organizacion in lista) {
      // Si la generación cambió, se deja de preguntar: las respuestas que falten ya no
      // le sirven a nadie y las lecturas irían firmadas por otra sesión.
      if (!mounted || generacion != _generacionDeDondeCrear) return;

      final autoridad = await widget.repositorioDeEmpresas.leerAutoridad(
        organizacion.organizationId,
      );

      // Aquí un fallo SÍ para la averiguación entera, por lo dicho arriba: una lista de
      // destinos a la que le falte uno es peor que no tener lista.
      final fallo = autoridad.when(
        ok: (_) => false,
        failure: (_) => true,
      );

      if (fallo) {
        publicar(const _NoSePudoPreguntar());
        return;
      }

      final quienEs = autoridad.when(ok: (a) => a, failure: (_) => null);

      // `null` es un 404: no es miembro. No es un fallo y es el caso de la mayoría.
      if (quienEs != null && quienEs.puedeAdministrarEmpresas) {
        conAutoridad.add(organizacion);
      }
    }

    publicar(
      conAutoridad.isEmpty
          ? const _SinAutoridad()
          : _SePuedeCrear(conAutoridad),
    );
  }

  /// Volver a intentar la averiguación, después de un fallo de red.
  void _reintentarDondeCrear() {
    setState(() => _dondeCrear = const _Buscando());
    _averiguarDondeCrear(++_generacionDeDondeCrear);
  }

  /// El nombre de quien entró, para los saludos de la antesala.
  ///
  /// **Vacío cuando no lo hay**, y entonces no se saluda: `/auth/refresh` responde con
  /// `displayName` nulo, así que una sesión restaurada no lo trae, y un «Hola, »
  /// colgando sería peor que no saludar.
  String _nombreDeLaSesion() {
    final sesion = widget.gestorDeSesion.estado;
    return sesion is Autenticado ? sesion.sesion.displayName ?? '' : '';
  }

  /// La primera empresa ya existe: se vuelve a resolver y el gestor entra en ella.
  ///
  /// Con **una sola** empresa, `resolver()` carga su contexto y publica `CompanyActiva`
  /// sin preguntar nada, así que la persona pasa del formulario al escritorio de su
  /// empresa. Esta pantalla no navega: avisa y espera a que la desmonten.
  Future<void> _trasCrearLaPrimera() async {
    // Se olvida la averiguación: si alguna vez se volviera a esta rama, la pregunta hay
    // que hacerla otra vez y no reusar una respuesta de antes de que existiera la
    // empresa.
    _dondeCrear = null;
    _generacionDeDondeCrear++;

    await widget.gestorDeCompany.resolver();
  }

  /// Pide la autoridad de Organization si toca. **No cambia estado durante el `build`**:
  /// publica después, igual que la resolución de la empresa.
  void _pedirAutoridadSiHaceFalta(String organizationId) {
    if (_autoridadDe == organizationId) return;

    _autoridadDe = organizationId;

    widget.repositorioDeEmpresas.leerAutoridad(organizationId).then((resultado) {
      if (!mounted || _autoridadDe != organizationId) return;

      setState(() {
        // UN FALLO SE TRATA COMO «no hay autoridad», y es el lado seguro: la pestaña de
        // administración no aparece. Un bache de red no puede abrir una puerta.
        _autoridad = resultado.when(ok: (a) => a, failure: (_) => null);
      });
    });
  }

  /// **Al cambiar de pantalla, la campana vuelve a preguntar.**
  ///
  /// 🚫 **POR QUÉ, Y POR QUÉ NO ES UN SONDEO.** El dueño quitó la fecha de término de un
  /// servicio el 13 de noviembre de 2026 y **la campana siguió diciendo 1** hasta que la
  /// volvió a abrir. Abrirla ya relee —derivar al leer significa eso—, pero el número se
  /// lee **sin abrir nada**, y un número viejo es peor que ningún número: se cree.
  ///
  /// Cambiar de pantalla es el momento barato y honesto: pasa cuando la persona terminó
  /// con lo que estaba haciendo, y es **una lectura por navegación**, no una por segundo.
  /// Las acciones que mueven un término o un estatus avisan además por su cuenta, porque
  /// ocurren **sin salir** del expediente.
  ///
  /// ⚠️ **SE AVISA DESDE `build` A PROPÓSITO, y es seguro**: lo único que arranca es una
  /// petición. La campana recibe el valor nuevo cuando la respuesta llega —después del
  /// fotograma—, así que nada repinta mientras se está pintando.
  void _avisarSiCambioDePantalla(String direccion) {
    final anterior = _direccionDeLosAvisos;
    if (anterior == direccion) return;

    _direccionDeLosAvisos = direccion;

    // LA PRIMERA NO CUENTA: la campana lee al montarse, y avisar aquí además dejaría dos
    // lecturas idénticas en el arranque de cada sesión.
    if (anterior == null) return;

    _relecturaDeAvisos.vuelveAPreguntar();
  }

  /// **Los grupos de la campana que ESTA SESIÓN puede ver.**
  ///
  /// ⚠️ **EL PERMISO SE COMPRUEBA AQUÍ Y EN UN SOLO SITIO**: el portón es el único que
  /// lee `effectivePermissions`, y la campana pinta lo que le den. Dos sitios decidiendo
  /// quién ve qué es cómo uno de los dos se queda viejo.
  ///
  /// Los contratos van primero: es lo que tiene fecha de no retorno. Uno nuevo se añade aquí,
  /// con su permiso, sin tocar la campana.
  List<GrupoDeAvisos> _gruposDeAvisos(CompanyContext contexto) {
    // ⚠️ **EL PERMISO SE PREGUNTA POR LA MISMA PUERTA QUE LAS PANTALLAS**, y no nombrando
    // `PermisoCompany` aquí. Dos razones, y la segunda es un candado: una, el día que «ver
    // Clientes y servicios» deje de ser un permiso suelto, cambia en un sitio y la campana
    // lo hereda; dos, `autorizacion_arquitectura_test` prohíbe que una *feature* consuma los
    // símbolos de la autorización remota —el portón ya habla de `empresaId` por las
    // pantallas, y mezclar los dos mundos en un archivo es justo lo que ese guardia impide—.
    final permisos = contexto.effectivePermissions;

    return [
      if (apartados.puedeVerComercial(permisos)) ...[
        ..._avisosDeComercial(contexto),
        _documentosPorEmitir(contexto),
      ],
      if (apartados.puedeVerCuentasPorCobrar(permisos)) ...[
        _cuentasPorVencer(contexto),
        _complementosPendientes(contexto),
      ],
      if (apartados.puedeVerActivos(permisos) && widget.repositorioDeActivos != null) _activosPorAtender(contexto),
      if (apartados.puedeVerInventario(permisos) && widget.repositorioDeCompras != null) _inventarioPorAtender(contexto),
      if (apartados.puedeVerEventos(permisos) && widget.repositorioDeEventos != null) _eventosPorAtender(contexto),
      ..._avisosDeCumple(contexto),
    ];
  }

  /// CU-9 · la fuente de los avisos de Cumple para la campana: una lectura por vuelta.
  late final AvisosDeCumple? _fuenteDeAvisosDeCumple =
      widget.repositorioDeCumple == null ? null : AvisosDeCumple(widget.repositorioDeCumple!);

  /// CU-9 · **LOS GRUPOS DE CUMPLE EN LA CAMPANA**, con el mismo módulo y permiso que sus
  /// pantallas. El servidor vuelve a decidir; aquí sólo no se pregunta lo que no se puede ver.
  List<GrupoDeAvisos> _avisosDeCumple(CompanyContext contexto) {
    final fuente = _fuenteDeAvisosDeCumple;
    if (fuente == null) return const [];

    final permisos = contexto.effectivePermissions;
    return fuente.grupos(
      empresaId: contexto.companyId,
      comoCliente:
          contexto.enabledModules.contains('cumple_contratante') && apartados.puedeVerProveedoresDeCumple(permisos),
      pagosDeManana: apartados.puedeMarcarPagosDeCumple(permisos),
      comoProveedor: contexto.enabledModules.contains('cumple_proveedor') && apartados.puedeVerClientesDeCumple(permisos),
      abrir: (destino, grupo) => context.go(_destinoDeCumple(destino, grupo)),
      reintentar: _relecturaDeAvisos.vuelveAPreguntar,
      // CU-10 · el plan de Cumple por vencer, en gracia o en pausa: sólo el Maestro.
      planDelMaestro: contexto.isMaestro,
    );
  }

  /// A dónde lleva un aviso de Cumple; sin destino, a la pantalla de su grupo.
  String _destinoDeCumple(DestinoDeAviso? destino, String grupo) {
    final vigentes = rutas.direccionDe(apartados.apartadoProveedores.ruta, 'vigentes');
    final pagos = rutas.direccionDe(apartados.apartadoPagosDeCumple.ruta, 'pagos-cumple');
    final esteMes = rutas.direccionDe('/este-mes', 'este-mes');
    final misClientes = rutas.direccionDe(apartados.apartadoMisClientes.ruta, 'mis-clientes');
    final personal = rutas.direccionDe('/personal-cumple', 'personal-cumple');
    final plan = rutas.direccionDe('/configuracion', 'empresas');

    return switch (destino) {
      DestinoDeAviso(pantalla: 'ficha_proveedor', :final ligaId?) => '$vigentes/$ligaId',
      DestinoDeAviso(pantalla: 'pagos_cumple') => pagos,
      DestinoDeAviso(pantalla: 'este_mes' || 'contrato_proveedor' || 'guardado_cumple') => esteMes,
      DestinoDeAviso(pantalla: 'mis_clientes_repse') => misClientes,
      DestinoDeAviso(pantalla: 'personal_cumple') => personal,
      DestinoDeAviso(pantalla: 'proveedores') => vigentes,
      DestinoDeAviso(pantalla: 'plan-cumple') => plan,
      _ => switch (grupo) {
        'cli_pagos_detenidos' || 'cli_pagos_manana' => pagos,
        GruposDeLaCampana.planDelCliente => plan,
        'prov_repse' => misClientes,
        final g when g.startsWith('prov_') => esteMes,
        _ => vigentes,
      },
    };
  }

  /// Lo que debe un evento, en Finanzas, lleva a su ficha si se puede ver.
  ValueChanged<String>? _siVeEventos(CompanyContext contexto) =>
      apartados.puedeVerEventos(contexto.effectivePermissions) ? _abrirEvento : null;

  /// Lo que falta pagar de una nómina, en Finanzas, lleva a ella si se puede ver.
  ValueChanged<String>? _siVeNominas(CompanyContext contexto) =>
      apartados.puedeVerLaNomina(contexto.effectivePermissions)
      ? (id) => context.go('${rutas.direccionDe(apartados.apartadoPersonal.ruta, 'nomina')}/$id')
      : null;

  void _abrirEvento(String id) => context.go('${rutas.direccionDe(apartados.apartadoComercial.ruta, 'eventuales')}/$id');

  /// INICIO 13A — **DÓNDE BUSCA LA CAJA DE LA BARRA**: en cada módulo que esta sesión puede ver,
  /// con la misma lista que su pantalla. Nunca por CURP, RFC ni NSS.
  List<FuenteDeBusqueda> _dondeBuscar(CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final id = contexto.companyId;
    String en(apartados.ApartadoDeAdministra a, String pestana, String fila) => '${rutas.direccionDe(a.ruta, pestana)}/$fila';
    List<ResultadoDeBusqueda> o<T>(Result<T> r, List<ResultadoDeBusqueda> Function(T) leer) =>
        r.when(ok: leer, failure: (f) => throw f);
    String juntos(List<String?> partes) => partes.nonNulls.where((p) => p.isNotEmpty).join(' · ');

    return [
      if (apartados.puedeVerPersonal(permisos))
        (
          nombre: 'Personal',
          icono: Icons.badge_outlined,
          buscar: (texto) async => o(
            await widget.repositorioDePersonal.empleados(id, filtros: FiltrosDeEmpleados(texto: texto)),
            (p) => [
              for (final e in p.empleados)
                (
                  titulo: e.nombreCompleto,
                  detalle: juntos([e.puesto, e.servicio ?? e.sucursal, e.estaActivo ? null : 'dado de baja']),
                  alAbrir: () => context.go(en(apartados.apartadoPersonal, 'empleados', e.id)),
                ),
            ],
          ),
        ),
      if (apartados.puedeVerComercial(permisos)) ...[
        (
          nombre: 'Clientes',
          icono: Icons.storefront_outlined,
          buscar: (texto) async => o(
            await widget.repositorioDeClientes.listar(id, texto: texto, limite: 6),
            (p) => [
              for (final c in p.clientes)
                (
                  titulo: c.cliente.nombreComercial,
                  detalle: juntos([c.cliente.codigo, c.ubicacion]),
                  alAbrir: () => context.go(en(apartados.apartadoComercial, 'clientes', c.cliente.id)),
                ),
            ],
          ),
        ),
        (
          nombre: 'Servicios',
          icono: Icons.handshake_outlined,
          buscar: (texto) async => o(
            await widget.repositorioDeServicios.listar(id, texto: texto, limite: 6),
            (p) => [
              for (final s in p.servicios)
                (
                  titulo: s.nombre,
                  detalle: juntos([s.codigo, s.clienteNombreComercial, s.estatus == 'activo' ? null : s.estatus]),
                  alAbrir: () => context.go(en(apartados.apartadoComercial, 'servicios', s.id)),
                ),
            ],
          ),
        ),
      ],
      if (apartados.puedeVerEventos(permisos) && widget.repositorioDeEventos != null)
        (
          nombre: 'Eventos',
          icono: Icons.event_outlined,
          buscar: (texto) async => o(
            await widget.repositorioDeEventos!.eventos(id, mes: DateTime.now(), buscar: texto),
            (l) => [
              for (final e in l.eventos)
                (
                  titulo: e.nombre,
                  detalle: juntos([e.folio, e.lugar]),
                  alAbrir: () => _abrirEvento(e.id),
                ),
            ],
          ),
        ),
      if (apartados.puedeVerActivos(permisos) && widget.repositorioDeActivos != null)
        (
          nombre: 'Activos',
          icono: Icons.inventory_2_outlined,
          buscar: (texto) async => o(
            await widget.repositorioDeActivos!.lista(id, buscar: texto),
            (l) => [
              for (final a in l.activos)
                (
                  titulo: a.nombre,
                  detalle: juntos([a.folio, a.tipo, a.placas ?? a.serie]),
                  alAbrir: () => _abrirActivo(a.id),
                ),
            ],
          ),
        ),
      if (apartados.puedeVerInventario(permisos) && widget.repositorioDeCompras != null)
        (
          nombre: 'Artículos',
          icono: Icons.category_outlined,
          buscar: (texto) async => o(
            await widget.repositorioDeCompras!.articulos(id, buscar: texto),
            (l) => [
              for (final a in l.articulos)
                (
                  titulo: a.nombre,
                  detalle: juntos([a.categoria, '${a.nuevas + a.usadas} ${a.unidad}']),
                  alAbrir: () => context.go(en(apartados.apartadoComprasInventario, 'articulos', a.id)),
                ),
            ],
          ),
        ),
      if (apartados.puedeVerCompras(permisos) && widget.repositorioDeCompras != null)
        (
          nombre: 'Compras',
          icono: Icons.shopping_cart_outlined,
          buscar: (texto) async => o(
            await widget.repositorioDeCompras!.compras(id, buscar: texto),
            (l) => [
              for (final c in l.compras)
                (
                  titulo: '${c.folio} · ${c.proveedor}',
                  detalle: juntos([c.resumen]),
                  alAbrir: () => context.go(en(apartados.apartadoComprasInventario, 'compras', c.id)),
                ),
            ],
          ),
        ),
    ];
  }

  /// INICIO 13A — un atajo del Inicio llega con `?nuevo=1`: la pantalla abre su alta al entrar.
  bool get _pideAlta => GoRouterState.of(context).uri.queryParameters['nuevo'] == '1';

  void _ir(apartados.ApartadoDeAdministra apartado, String pestana, {bool nuevo = false}) =>
      context.go('${rutas.direccionDe(apartado.ruta, pestana)}${nuevo ? '?nuevo=1' : ''}');

  /// INICIO 13A — **AQUÍ SE DECIDE QUÉ VE CADA QUIEN EN EL INICIO**: una fuente sólo se le pasa
  /// si su sesión puede ver el módulo de donde sale, con el mismo permiso que esa pantalla.
  Widget _inicio(CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final id = contexto.companyId;
    final finanzas = apartados.puedeVerFinanzas(permisos);
    final personal = apartados.puedeVerPersonal(permisos);
    final nomina = apartados.puedeVerLaNomina(permisos);
    final eventos = apartados.puedeVerEventos(permisos) && widget.repositorioDeEventos != null;
    final auditoria = apartados.puedeVerLaAuditoria(permisos);
    final comercial = apartados.puedeVerComercial(permisos);
    final hoy = DiaDeNegocio.hoy();
    final sesion = widget.gestorDeSesion.estado;

    Future<Result<List<Evento>>> leerEventos() async {
      final repositorio = widget.repositorioDeEventos!;
      final domingo = hoy.masDias(7 - hoy.comoFechaLocal.weekday);
      final meses = {
        DateTime(hoy.anio, hoy.mes),
        DateTime(domingo.anio, domingo.mes),
      };
      final leidos = await Future.wait([for (final m in meses) repositorio.eventos(id, mes: m)]);
      final eventos = <Evento>[];
      for (final r in leidos) {
        switch (r) {
          case Ok(value: final l):
            eventos.addAll(l.eventos);
          case Err(failure: final f):
            return Result.failure(f);
        }
      }
      return Result.ok(eventos);
    }

    Future<Result<List<LoQuePaso>>> leerLoUltimo() async {
      final usuarios = widget.repositorioDeUsuarios;
      // LOS NOMBRES SON A PRUEBA DE FALLO: el directorio es del Maestro, y sin él se nombra a
      // la persona por su identidad abreviada, igual que en Auditoría.
      final (pagina, miembros, catalogo) = await (
        usuarios.auditoria(id),
        usuarios.listarMiembros(id),
        usuarios.listarCatalogo(id),
      ).wait;
      final legible = AuditoriaLegible(
        nombrePorIdentidad: miembros.when(
          ok: (l) => {for (final m in l) m.identidadId: m.nombreVisible},
          failure: (_) => const {},
        ),
        nombrePorPermiso: catalogo.when(ok: (l) => {for (final p in l) p.codigo: p.nombre}, failure: (_) => const {}),
      );
      return pagina.when(
        ok: (p) => Result.ok([
          for (final e in p.eventos.take(6))
            (titulo: legible.titulo(e), quien: legible.actor(e), cuando: e.cuando, tipo: e.tipoDeEntidad),
        ]),
        failure: Result.failure,
      );
    }

    final pagos = apartados.puedeRegistrarPagos(permisos);
    final alta = apartados.loQuePuedeCapturar(permisos).administra;
    final evento = eventos && apartados.loQuePuedeConLosEventos(permisos).registrar;
    final compra = apartados.puedeVerCompras(permisos) &&
        widget.repositorioDeCompras != null &&
        apartados.loQuePuedeConLasCompras(permisos).registrar;
    final generar = nomina && apartados.loQuePuedeConLaNomina(permisos).generar;

    return InicioWebScreen(
      key: ValueKey('inicio-$id'),
      empresa: contexto.companyName,
      usuario: sesion is Autenticado ? sesion.sesion.displayName ?? '' : '',
      fuentes: FuentesDelInicio(
        dinero: finanzas ? (mes) => widget.repositorioDeFinanzas.panorama(empresaId: id, mes: mes) : null,
        credito: finanzas
            ? () async => (await widget.repositorioDeFinanzas.deudas(empresaId: id)).when(
                ok: (d) => Result.ok(d.enPesos),
                failure: Result.failure,
              )
            : null,
        nomina: nomina ? () => widget.repositorioDePersonal.nomina.resumen(id) : null,
        plantilla: personal ? () => widget.repositorioDePersonal.resumen(id) : null,
        plazas: personal ? () => widget.repositorioDePersonal.plazas(id) : null,
        tiemposExtra: apartados.puedeVerTiemposExtra(permisos)
            ? () => widget.repositorioDePersonal.tiemposExtra.resumen(
                id,
                desde: DiaDeNegocio(hoy.anio, hoy.mes, 1),
                hasta: hoy,
              )
            : null,
        eventos: eventos ? leerEventos : null,
        ultimos: auditoria ? leerLoUltimo : null,
        avisos: _gruposDeAvisos(contexto),
      ),
      acciones: AccionesDelInicio(
        alAbrirFinanzas: finanzas ? () => _ir(apartados.apartadoFinanzas, 'resumen') : null,
        alAbrirCobranza: apartados.puedeVerCuentasPorCobrar(permisos)
            ? () => _ir(apartados.apartadoFinanzas, 'cuentas-por-cobrar')
            : null,
        alAbrirDeudas: finanzas ? () => _ir(apartados.apartadoFinanzas, 'deudas-y-credito') : null,
        alAbrirNomina: nomina ? (_) => _ir(apartados.apartadoPersonal, 'nomina') : null,
        alAbrirPersonal: personal ? () => _ir(apartados.apartadoPersonal, 'empleados') : null,
        alAbrirServicio: comercial
            ? (s) => context.go('${rutas.direccionDe(apartados.apartadoComercial.ruta, 'servicios')}/$s')
            : null,
        alAbrirServicios: comercial ? () => _ir(apartados.apartadoComercial, 'servicios') : null,
        alAbrirEventos: eventos ? () => _ir(apartados.apartadoComercial, 'eventuales') : null,
        alAbrirAuditoria: auditoria
            ? () => _ir(apartados.apartados.firstWhere((a) => a.ruta == '/configuracion'), 'auditoria')
            : null,
      ),
      atajos: [
        if (alta)
          (
            icono: Icons.person_add_alt_1_outlined,
            texto: 'Alta de personal',
            alPulsar: () => _ir(apartados.apartadoPersonal, 'empleados', nuevo: true),
          ),
        if (pagos)
          (
            icono: Icons.payments_outlined,
            texto: 'Registrar un cobro',
            alPulsar: () => _ir(apartados.apartadoFinanzas, 'pagos', nuevo: true),
          ),
        if (evento)
          (
            icono: Icons.event_outlined,
            texto: 'Nuevo evento',
            alPulsar: () => _ir(apartados.apartadoComercial, 'eventuales', nuevo: true),
          ),
        if (compra)
          (
            icono: Icons.shopping_cart_outlined,
            texto: 'Registrar una compra',
            alPulsar: () => _ir(apartados.apartadoComprasInventario, 'compras', nuevo: true),
          ),
        if (generar)
          (
            icono: Icons.receipt_long_outlined,
            texto: 'Generar nómina',
            alPulsar: () => _ir(apartados.apartadoPersonal, 'nomina', nuevo: true),
          ),
      ],
    );
  }

  /// EVENTUALES 12C — los que empiezan en tres días sin nadie, el personal por pagar aparte de los
  /// que ya terminaron y lo que falta cobrar.
  GrupoDeAvisos _eventosPorAtender(CompanyContext contexto) => GrupoDeAvisos(
    nombre: 'Eventos por atender',
    leer: () async {
      final leido = await widget.repositorioDeEventos!.porAtender(contexto.companyId);

      return leido.when(
        ok: (p) => [
          for (final r in p.renglones.take(maximoPorGrupo + 1))
            FilaDeAviso(
              titulo: '${r.clase.nombre} · ${r.folio}',
              detalle: switch (r.clase) {
                ClaseDeEventoPorAtender.sinPersonal => [
                  r.nombre,
                  switch (r.dias) { 0 => 'empieza hoy', 1 => 'empieza mañana', final d => 'empieza en $d días' },
                ].join(' · '),
                ClaseDeEventoPorAtender.personalPorPagar => [
                  r.nombre,
                  r.turnos == 1 ? '1 turno' : '${r.turnos} turnos',
                  importeEnPantalla(r.importeMenores),
                ].join(' · '),
                ClaseDeEventoPorAtender.faltaCobrar => [r.nombre, 'faltan ${importeEnPantalla(r.importeMenores)}'].join(' · '),
              },
              urgencia: r.clase == ClaseDeEventoPorAtender.sinPersonal && r.dias > 0
                  ? RisegStatusTone.warning
                  : RisegStatusTone.error,
              alAbrir: () => _abrirEvento(r.eventoId),
            ),
        ],
        failure: (_) => const <FilaDeAviso>[],
      );
    },
    verTodos: () => context.go(rutas.direccionDe(apartados.apartadoComercial.ruta, 'eventuales')),
  );

  void _abrirActivo(String id) => context.go('${rutas.direccionDe(apartados.apartadoActivos.ruta, 'activos')}/$id');

  /// ACTIVOS 9B — lo vencido y lo que vence pronto o ya toca servicio. Los resguardos y lo que
  /// no se ha devuelto se ven en la pestaña, no suenan aquí.
  GrupoDeAvisos _activosPorAtender(CompanyContext contexto) => GrupoDeAvisos(
    nombre: 'Activos por atender',
    leer: () async {
      final leido = await widget.repositorioDeActivos!.porAtender(contexto.companyId);

      return leido.when(
        ok: (p) => [
          for (final r in p.renglones
              .where((r) =>
                  r.clase == ClaseDePendiente.vencimiento ||
                  r.clase == ClaseDePendiente.servicio ||
                  r.clase == ClaseDePendiente.recarga)
              .take(maximoPorGrupo + 1))
            FilaDeAviso(
              titulo: '${r.titulo} · ${r.folio}',
              detalle: [r.nombre, r.cuanto].where((t) => t.isNotEmpty).join(' · '),
              urgencia: r.vencido ? RisegStatusTone.error : RisegStatusTone.warning,
              alAbrir: () => _abrirActivo(r.activoId),
            ),
        ],
        failure: (_) => const <FilaDeAviso>[],
      );
    },
    verTodos: () => context.go(rutas.direccionDe(apartados.apartadoActivos.ruta, 'por-atender')),
  );

  /// COMPRAS E INVENTARIO 10C — lo que hay que comprar o traer, lo que lleva más de una semana en
  /// lavandería o reparación y lo que no ha regresado alguien que ya se fue. Los resguardos sin
  /// firmar se ven en la pestaña, no suenan aquí.
  GrupoDeAvisos _inventarioPorAtender(CompanyContext contexto) => GrupoDeAvisos(
    nombre: 'Inventario por atender',
    leer: () async {
      final leido = await widget.repositorioDeCompras!.porAtender(contexto.companyId);

      return leido.when(
        ok: (p) => [
          for (final r in p.renglones.where(_suenaEnLaCampana).take(maximoPorGrupo + 1))
            FilaDeAviso(
              titulo: '${r.clase.nombre} · ${r.clase == ClaseDePendienteDeInventario.sinRegresar ? r.persona ?? '' : r.articuloConTalla}',
              detalle: switch (r.clase) {
                ClaseDePendienteDeInventario.minimo => '${r.bodega ?? ''} · faltan ${r.falta ?? 0}',
                ClaseDePendienteDeInventario.traer => 'en ${r.deBodega ?? 'otra bodega'} hay ${r.enLaOtra ?? 0}',
                ClaseDePendienteDeInventario.sinRegresar => r.resumen ?? '',
                _ => [r.lugar, 'hace ${r.dias ?? 0} días'].nonNulls.join(' · '),
              },
              urgencia: r.clase == ClaseDePendienteDeInventario.traer ? RisegStatusTone.warning : RisegStatusTone.error,
              alAbrir: () => switch ((r.clase, r.articuloId, r.entregaId)) {
                (ClaseDePendienteDeInventario.minimo || ClaseDePendienteDeInventario.traer, final a?, _) => _abrirArticulo(a),
                (_, _, final e?) => context.go(_enComprasInventario('entregas', e)),
                _ => context.go(rutas.direccionDe(apartados.apartadoComprasInventario.ruta, 'atender')),
              },
            ),
        ],
        failure: (_) => const <FilaDeAviso>[],
      );
    },
    verTodos: () => context.go(rutas.direccionDe(apartados.apartadoComprasInventario.ruta, 'atender')),
  );

  /// Lo que suena: lavandería y reparación, sólo después de una semana.
  static bool _suenaEnLaCampana(PendienteDeInventario r) => switch (r.clase) {
    ClaseDePendienteDeInventario.minimo || ClaseDePendienteDeInventario.traer || ClaseDePendienteDeInventario.sinRegresar => true,
    ClaseDePendienteDeInventario.lavanderia || ClaseDePendienteDeInventario.reparacion => (r.dias ?? 0) >= 7,
    ClaseDePendienteDeInventario.resguardo => false,
  };

  /// Los que ya toca sacar, de hoy o atrasados. Vienen por fecha, así que los primeros son
  /// los que más urgen.
  GrupoDeAvisos _documentosPorEmitir(CompanyContext contexto) {
    final hoy = DiaDeNegocio.hoy();
    final vista = VistaDeAgenda(
      mes: DiaDeNegocio(hoy.anio, hoy.mes, 1),
      deCualquierMes: true,
    );

    return GrupoDeAvisos(
      nombre: 'Documentos por emitir',
      leer: () async {
        final pagina = await widget.repositorioDeDocumentos.listar(
          empresaId: contexto.companyId,
          vista: vista,
        );

        return pagina.when(
          ok: (p) => [
            for (final d
                in p.documentos.where((d) => (d.faltan ?? 1) <= 0).take(maximoPorGrupo + 1))
              FilaDeAviso(
                titulo: d.cliente,
                detalle: [
                  switch (d.faltan!) {
                    0 => 'Toca emitirlo hoy',
                    -1 => 'Tocaba emitirlo ayer',
                    final n => 'Tocaba emitirlo hace ${-n} días',
                  },
                  d.folio,
                  if (d.totalMenores case final t?) importeEnPantalla(t, d.moneda),
                ].join(' · '),
                urgencia: RisegStatusTone.warning,
                alAbrir: () => context.go(_enFinanzas('agenda/${d.id}')),
              ),
          ],
          failure: (_) => const <FilaDeAviso>[],
        );
      },
      verTodos: () => context.go(_direccionDeLaAgenda(vista)),
    );
  }

  /// Las vencidas y las que vencen en una semana.
  GrupoDeAvisos _cuentasPorVencer(CompanyContext contexto) => GrupoDeAvisos(
    nombre: 'Cuentas por cobrar',
    textoDeVerTodos: 'Ver todas',
    leer: () async {
      final pagina = await widget.repositorioDeCuentasPorCobrar.listar(
        empresaId: contexto.companyId,
        vista: const VistaDeCuentas(),
      );

      return pagina.when(
        ok: (p) => [
          for (final c in p.cuentas.where((c) => (c.faltan ?? 8) <= 7).take(maximoPorGrupo + 1))
            FilaDeAviso(
              titulo: c.cliente,
              detalle: [
                switch (c.faltan!) {
                  0 => 'Vence hoy',
                  1 => 'Vence mañana',
                  -1 => 'Venció ayer',
                  < 0 && final n => 'Venció hace ${-n} días',
                  final n => 'Vence en $n días',
                },
                c.folio,
                'faltan ${importeEnPantalla(c.saldoMenores, c.moneda)}',
              ].join(' · '),
              urgencia: c.faltan! < 0 ? RisegStatusTone.error : RisegStatusTone.warning,
              alAbrir: () => context.go(_enFinanzas('cuentas-por-cobrar/${c.id}')),
            ),
        ],
        failure: (_) => const <FilaDeAviso>[],
      );
    },
    verTodos: () => context.go(
      _enFinanzas('cuentas-por-cobrar', const VistaDeCuentas().enDireccion),
    ),
  );

  GrupoDeAvisos _complementosPendientes(CompanyContext contexto) {
    final hoy = DiaDeNegocio.hoy();
    final vista = VistaDeComplementos(mes: DiaDeNegocio(hoy.anio, hoy.mes, 1));

    return GrupoDeAvisos(
      nombre: 'Complementos pendientes',
      leer: () async {
        final pagina = await widget.repositorioDeComplementos.pendientes(
          empresaId: contexto.companyId,
          vista: vista,
        );

        return pagina.when(
          ok: (p) => [
            for (final pago in p.filas.take(maximoPorGrupo + 1))
              FilaDeAviso(
                titulo: pago.cliente,
                detalle:
                    '${pago.folio} · se recibió el ${fechaDeNegocioCorta(pago.recibido)} · '
                    '${importeEnPantalla(pago.menores, pago.moneda)}',
                urgencia: RisegStatusTone.info,
                alAbrir: () => context.go(_enFinanzas('pagos/${pago.pagoId}')),
              ),
          ],
          failure: (_) => const <FilaDeAviso>[],
        );
      },
      verTodos: () => context.go(_enFinanzas('complementos', vista.enDireccion)),
    );
  }

  List<GrupoDeAvisos> _avisosDeComercial(CompanyContext contexto) {
    // 🚫 **LA RUTA SALE DEL APARTADO, NO DE UN LITERAL, y es la falla del 13 de
    // noviembre de 2026.** Aquí decía `direccionDe('comercial', 'servicios')` —sin la
    // barra— y componía `comercial/servicios/…`, que es una dirección **relativa**: no
    // casa con ninguna ruta, así que pulsar un aviso **no hacía nada**. En depuración
    // go_router lo grita con una aserción; **en la web compilada la aserción no existe**,
    // y por eso en pantalla el síntoma era el silencio.
    final servicios = rutas.direccionDe(
      apartados.apartadoComercial.ruta,
      'servicios',
    );

    final clientes = rutas.direccionDe(
      apartados.apartadoComercial.ruta,
      'clientes',
    );

    return [
      GrupoDeAvisos(
        nombre: 'Contratos por atender',
        leer: () async {
          final resultado = await widget.repositorioDeContratos.porAtender(
            empresaId: contexto.companyId,
          );

          return resultado.when(
            ok: (lista) => [
              for (final c in lista.take(maximoPorGrupo + 1))
                if (quePasaConElContrato(c, hoy: DiaDeNegocio.hoy())
                    case final aviso)
                  FilaDeAviso(
                    titulo: '${c.contrato.codigo} · ${c.cliente}',
                    detalle: aviso.texto,
                    urgencia: aviso.tono,
                    alAbrir: () => context.go(
                      '$clientes/${c.contrato.clienteId}?pestana=contratos',
                    ),
                  ),
            ],
            failure: (_) => const <FilaDeAviso>[],
          );
        },
        verTodos: () =>
            context.go('$clientes/${rutas.contratosPorAtender}'),
      ),
      GrupoDeAvisos(
        nombre: 'Servicios por terminar',
        // LA MISMA VENTANA Y EL MISMO FILTRO QUE EL CHIP, de la misma constante: si la
        // campana contara treinta días y el chip otros, una fila avisada no aparecería
        // al pulsar «Ver todos».
        leer: () async {
          final pagina = await widget.repositorioDeServicios.listar(
            contexto.companyId,
            porTerminarEnDias: diasParaEstarPorTerminar,
            // UNO MÁS DE LOS QUE CABEN, que es cómo se sabe que hay más sin contar.
            limite: maximoPorGrupo + 1,
          );

          return pagina.when(
            ok: (p) => [
              for (final s in p.servicios)
                FilaDeAviso(
                  titulo: s.nombre,
                  detalle: switch (s.termino) {
                    final t? => 'Termina el ${fechaDeNegocioCorta(t)}',
                    // SIN FECHA NO ESTARÍA EN ESTA LISTA —el servidor filtra por ella—,
                    // así que esto es una red, no un caso.
                    null => 'Con término próximo',
                  },
                  urgencia: RisegStatusTone.warning,
                  alAbrir: () => context.go('$servicios/${s.id}'),
                ),
            ],
            // ⚠️ **UN FALLO DEJA LA CAMPANA VACÍA Y NO ROMPE LA BARRA**: un aviso que no
            // se pudo leer no es un aviso, y una barra superior que revienta por eso se
            // lleva la aplicación entera.
            failure: (_) => const <FilaDeAviso>[],
          );
        },
        verTodos: () => context.go('$servicios?grupo=porTerminar'),
      ),
    ];
  }

  Widget _conMarco(CompanyContext contexto) {
    final sesion = widget.gestorDeSesion.estado;
    final identidad = sesion is Autenticado ? sesion.sesion : null;

    _pedirAutoridadSiHaceFalta(contexto.organizationId);

    // SÓLO SE OFRECE CAMBIAR DE EMPRESA SI HAY A DÓNDE. `disponibles` es la última
    // lista que devolvió el servidor; con una sola, el nombre es texto plano.
    final varias = widget.gestorDeCompany.disponibles.length > 1;

    // AQUÍ SE LEE EL CONTEXTO, Y SÓLO AQUÍ. `isMaestro` y `effectivePermissions` no
    // se consultan en ninguna pantalla: si cada una los leyera, dos partes de la
    // interfaz podrían discrepar sobre lo que dijo el servidor. El portón es a la web
    // lo que `sesion_controller` al escritorio.
    //
    // LA DECISIÓN DE QUÉ HACER CON CADA APARTADO VIVE EN EL REGISTRO, no aquí:
    // `queHacerCon` es pura y se prueba sola. Aquí sólo se le entrega lo que el
    // servidor confirmó.
    //
    // DOS CASOS: se abre, o no aparece. Y «no aparece» cubre las dos razones —sin
    // mudar, o mudado y sin nada para esta persona— porque ella no puede hacer nada
    // distinto en un caso y en el otro.
    final esMaestro = contexto.isMaestro;
    final permisos = contexto.effectivePermissions;

    // CU-3 · LOS PRODUCTOS DE LA EMPRESA: Administra, Cumple o los dos. Un apartado de un
    // producto que la empresa no tiene no aparece, aunque el permiso exista.
    final productos = apartados.productosDeLaEmpresa(contexto.enabledModules);

    final todos = [
      for (final a in apartados.apartados)
        if (apartados.queHacerCon(a, esMaestro: esMaestro, permisos: permisos, productos: productos) !=
            apartados.QueHacerConElApartado.noAparece)
          (
            apartado: a,
            pestanas: apartados.pestanasPara(
              a,
              esMaestro: esMaestro,
              permisos: permisos,
              // ETAPA 14 — Configuración › Empresas y plan sólo con autoridad de la
              // organización, que llega después del contexto.
              puedeAdministrarEmpresas: _autoridad?.puedeAdministrarEmpresas ?? false,
            ),
          ),
    ];

    // CU-3 · EL MENÚ ES DE UN PRODUCTO A LA VEZ. El de la dirección manda; Configuración
    // —que es de los dos— se queda con el último que se vio.
    final ubicacionPrevia = rutas.leerUbicacion(GoRouterState.of(context).uri.path);
    final deLaDireccion = todos
        .where((v) => v.apartado.ruta == ubicacionPrevia?.apartado)
        .firstOrNull;
    final productosConMenu = {
      for (final v in todos)
        if (v.apartado.producto != apartados.ProductoDelMenu.ambos) v.apartado.producto,
    };
    if (deLaDireccion != null && deLaDireccion.apartado.producto != apartados.ProductoDelMenu.ambos) {
      _productoActivo = deLaDireccion.apartado.producto;
    }
    if (!productosConMenu.contains(_productoActivo) && productosConMenu.isNotEmpty) {
      _productoActivo = productosConMenu.first;
    }
    // Lo del producto primero, y lo que es de los dos —Configuración— al final del menú.
    final visibles = [
      for (final v in todos)
        if (v.apartado.producto == _productoActivo) v,
      for (final v in todos)
        if (v.apartado.producto == apartados.ProductoDelMenu.ambos) v,
    ];
    final otroProducto = productosConMenu.length > 1
        ? productosConMenu.firstWhere((p) => p != _productoActivo)
        : null;

    // ENTRADA ÚNICA · recién entrado y con los dos productos: se pregunta a cuál.
    if (_preguntarProducto && productosConMenu.length > 1) {
      return EleccionDeProductoScreen(
        empresa: contexto.companyName,
        usuario: identidad?.displayName ?? '',
        alCerrarSesion: _cerrarSesion,
        alElegir: (elegido) {
          final producto = elegido == ProductoDeEntrada.cumple
              ? apartados.ProductoDelMenu.cumple
              : apartados.ProductoDelMenu.administra;
          setState(() {
            _preguntarProducto = false;
            _productoActivo = producto;
          });
          context.go(apartados.primerApartadoConPantalla(
                esMaestro: esMaestro,
                permisos: permisos,
                productos: {producto},
              )?.ruta ??
              '/');
        },
      );
    }
    // Con un solo producto no hay nada que preguntar, ni después.
    _preguntarProducto = false;

    // ENTRADA Y SEGURIDAD · «Mi cuenta». Nulo en las pruebas que no montan su repositorio.
    final VoidCallback? abrirMiCuenta = switch (widget.repositorioDeMiCuenta) {
      final repo? => () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MiCuentaWebScreen(
            repositorio: repo,
            nombre: identidad?.displayName ?? '',
            correo: identidad?.email ?? '',
          ),
        ),
      ),
      null => null,
    };

    // NINGÚN APARTADO VISIBLE: no hay marco que montar, porque un marco con un menú
    // vacío y un hueco en medio no explica nada. Se recibe con la bienvenida.
    //
    // ESTE CAMINO ES NUEVO y antes era inalcanzable: con los no mudados en el menú,
    // todo el mundo veía al menos Dashboard. Sin él, `visibles.first` reventaría.
    if (visibles.isEmpty) {
      return SinAccesosWebScreen(
        nombre: identidad?.displayName ?? '',
        empresa: contexto.companyName,
        alCerrarSesion: _cerrarSesion,
        // RONDA DEL 28-dic-2026: sin accesos tampoco hay marco ni avatar, y sin esto
        // no había cómo cambiar la contraseña ni cerrar los otros equipos.
        alAbrirMiCuenta: abrirMiCuenta,
      );
    }

    // SIN LA INSIGNIA DE «PRÓXIMAMENTE»: lo que llega al menú ya se puede abrir. El
    // campo sigue existiendo en `ShellDestination` porque **el escritorio sí lo usa**
    // —allí el aviso es correcto, quien lo lee tiene el escritorio delante—.
    final destinos = [
      for (final v in visibles)
        ShellDestination(
          path: v.apartado.ruta,
          label: v.apartado.nombre,
          icon: v.apartado.icono,
        ),
    ];

    // LA DIRECCIÓN MANDA, y de ella sale lo demás. El guardia del router ya la dejó en
    // una que esta sesión puede ver —apartado visible y pestaña visible—, así que aquí
    // no se vuelve a decidir: se lee.
    final direccion = GoRouterState.of(context).uri.path;
    final ubicacion = rutas.leerUbicacion(direccion);

    final activo = _apartadoActivo(visibles, ubicacion);
    final pestanaActiva = _pestanaElegida(activo.pestanas, ubicacion);

    // SE RECUERDA DÓNDE ESTABAS EN ESTE APARTADO, que es lo único que el router no
    // regala: la dirección sabe dónde estás ahora y no dónde estabas.
    _ultimaDireccionPorApartado[activo.apartado.ruta] = direccion;
    _ultimaDireccionPorProducto[_productoActivo] = direccion;

    _avisarSiCambioDePantalla(direccion);

    return MarcoAdministra(
      modoDeTema: widget.modoDeTema,
      avisos: _gruposDeAvisos(contexto),
      relecturaDeAvisos: _relecturaDeAvisos,
      buscador: _dondeBuscar(contexto),
      destinos: destinos,
      indiceActivo: visibles.indexOf(activo),
      // EL MENÚ NAVEGA, no cambia un campo. Y vuelve a la última dirección de ese
      // apartado: pulsar «Configuración» después de haber estado en su Auditoría te
      // devuelve a Auditoría, igual que en el escritorio.
      alElegirDestino: (i) => context.go(
        _ultimaDireccionPorApartado[visibles[i].apartado.ruta] ??
            visibles[i].apartado.ruta,
      ),
      empresa: contexto.companyName,
      // El nombre puede no venir: `/auth/refresh` responde con `displayName` nulo,
      // así que una sesión restaurada no lo trae y hay que tolerar su ausencia.
      usuario: identidad?.displayName ?? '',
      correo: identidad?.email ?? '',
      alCerrarSesion: _cerrarSesion,
      // ENTRADA Y SEGURIDAD · el avatar abre «Mi cuenta».
      alAbrirMiCuenta: abrirMiCuenta,
      // EL MENÚ DE LA BARRA, que sustituye al portazo. Hasta E1-B esto llamaba a
      // `olvidarSeleccion()`: borraba la preferencia y devolvía a la pantalla de
      // selección, desmontando la aplicación entera para un gesto pequeño.
      //
      // LA LISTA ES LA MISMA QUE ALIMENTÓ EL SELECTOR —la última que devolvió el
      // servidor—, así que el menú y la pantalla de entrada no pueden discrepar.
      empresas: widget.gestorDeCompany.disponibles,
      empresaActivaId: contexto.companyId,
      alElegirEmpresa: varias ? _cambiarEmpresa : null,
      // D-46: la suscripción limitada se dice en la franja, antes de intentar guardar. Lo
      // trae el contexto que confirmó el servidor, no una suposición de la pantalla.
      restringida: contexto.restricted,
      logotipos: _logotipos,
      // CU-3 · Cumple se pinta verde, y quien tiene los dos productos cambia de uno al otro.
      cumple: _productoActivo == apartados.ProductoDelMenu.cumple,
      productoActivo: productosConMenu.length > 1 ? _productoActivo.nombre : null,
      otroProducto: otroProducto?.nombre,
      // EL PRODUCTO SE ELIGE AQUÍ, NO LO ADIVINA LA DIRECCIÓN. Configuración es de los
      // dos: si la última dirección de Administra era Configuración, ir allí no decía a
      // qué producto se cambiaba y el menú se quedaba en Cumple (el dueño lo vio el
      // 23-dic: «se traba y no vuelve a cargar Administra»).
      alCambiarDeProducto: otroProducto == null
          ? null
          : () {
              setState(() => _productoActivo = otroProducto);
              context.go(_ultimaDireccionPorProducto[otroProducto] ??
                  apartados.primerApartadoConPantalla(
                        esMaestro: esMaestro,
                        permisos: permisos,
                        productos: {otroProducto},
                      )?.ruta ??
                  '/');
            },
      // EL RASTRO DICE LAS DOS COSAS: «Configuración › Usuarios». Con sólo el
      // apartado, dos pestañas distintas se leían igual.
      pestana: activo.apartado.pintaRotulos(activo.pestanas) ? pestanaActiva?.nombre : null,
      // EL TERCER SEGMENTO, cuando se abrió algo dentro de la pestaña: «Organización ›
      // Sucursales › Tipos de sucursal».
      //
      // ✅ **SALE DE LA DIRECCIÓN** (D-39). Antes lo publicaba la pantalla con un
      // callback, y el portón tenía que recordar a qué pestaña pertenecía para que no
      // mintiera al cambiar de sitio.
      dentroDeLaPestana: _rastroDeDentro(pestanaActiva?.id, ubicacion),
      cuerpo: _cuerpoDelApartado(
        activo.apartado,
        activo.pestanas,
        ubicacion,
        contexto,
      ),
    );
  }

  /// Qué apartado se está viendo: **el de la dirección**.
  ///
  /// ## Por qué esto ya no decide nada
  ///
  /// Antes elegía: miraba lo recordado, y si no, el primer apartado con pantalla. Eso
  /// ahora lo hace el **guardia del router**, que es el único sitio donde vive la
  /// regla —y donde se prueba sin montar una pantalla—. Aquí sólo se busca en la lista
  /// de visibles el que la dirección nombra.
  ///
  /// **El respaldo sigue existiendo y no sobra:** entre que la empresa cambia y que el
  /// guardia corrige la dirección puede haber un repintado con la dirección vieja —un
  /// apartado que en la empresa nueva no existe—, y un `firstWhere` sin salida
  /// reventaría justo ahí. Se abre el primero visible, que por definición tiene algo
  /// dentro.
  ({apartados.ApartadoDeAdministra apartado, List<apartados.PestanaDeApartado> pestanas})
  _apartadoActivo(
    List<({apartados.ApartadoDeAdministra apartado, List<apartados.PestanaDeApartado> pestanas})>
    visibles,
    rutas.UbicacionWeb? ubicacion,
  ) {
    if (ubicacion != null) {
      for (final v in visibles) {
        if (v.apartado.ruta == ubicacion.apartado) return v;
      }
    }

    // LA LISTA NO PUEDE ESTAR VACÍA AQUÍ: quien no tiene ningún apartado visible no
    // llega a este método — el `build` lo recibe antes con la bienvenida.
    return visibles.first;
  }

  /// Qué se pinta dentro del apartado activo: el aviso amable, una pantalla, o las
  /// pestañas con la pantalla de la elegida.
  Widget _cuerpoDelApartado(
    apartados.ApartadoDeAdministra apartado,
    List<apartados.PestanaDeApartado> pestanas,
    rutas.UbicacionWeb? ubicacion,
    CompanyContext contexto,
  ) {
    // NO DEBERÍA PASAR DESDE QUE EL MENÚ SÓLO ENSEÑA LO ABRIBLE: un apartado sin
    // pestañas visibles ya no llega al menú. Se conserva porque es la red de un
    // producto, no una decisión: si llegara, un aviso es mejor que un hueco.
    if (pestanas.isEmpty) {
      return _TodaviaNoEstaEnLaWeb(
        titulo: apartado.nombre,
        icono: apartado.icono,
        esPestana: false,
      );
    }

    final elegida = _pestanaElegida(pestanas, ubicacion);

    // UNA PESTAÑA SIN PANTALLA DICE LO MISMO QUE UN APARTADO SIN PANTALLA, pero con
    // SU nombre y SU ícono: «Puestos» con su insignia, no «Organización» con el
    // edificio. Sin el ícono propio, todas las pestañas de un apartado salían
    // idénticas y parecían la misma cosa sin terminar.
    final pantalla = elegida == null || !elegida.mudada
        ? _TodaviaNoEstaEnLaWeb(
            titulo: elegida?.nombre ?? apartado.nombre,
            icono: elegida?.icono ?? apartado.icono,
            esPestana: elegida != null,
          )
        : _pantallaDe(apartado, elegida, ubicacion, contexto);

    // UNA SOLA PESTAÑA NO SE PINTA, salvo que el apartado lo pida. Un rótulo que no lleva a
    // ninguna parte ocupa espacio y no dice nada; cuando aparezca la segunda, la barra
    // aparece sola.
    if (!apartado.pintaRotulos(pestanas)) return pantalla;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            0,
          ),
          // EL MISMO `RisegTabs` DEL ESCRITORIO —subrayado azul incluido—, no una
          // barra propia: si algo ya existe allá, la web lo reutiliza tal cual.
          child: RisegTabs(
            // LA QUE NO TIENE PANTALLA SE ATENÚA, igual de discreto que la segunda
            // línea gris del menú lateral: mismo alto, misma tipografía, sólo el
            // tono. Antes no se distinguía hasta abrirla.
            tabs: [
              for (final p in pestanas)
                RisegTabItem(label: p.nombre, atenuada: !p.mudada),
            ],
            // `indexOf(null)` daría -1 y rompería la barra; con pestañas no vacías
            // `elegida` nunca es nula, y el `?? 0` lo deja escrito en vez de confiado.
            selectedIndex: elegida == null ? 0 : pestanas.indexOf(elegida),
            // LA PESTAÑA NAVEGA. Y no hace falta limpiar nada de lo que se abrió
            // dentro: la dirección nueva no lo lleva, así que no hay estado viejo que
            // pueda quedarse diciendo «Tipos de sucursal» en otra pestaña.
            onChanged: (i) =>
                context.go(rutas.direccionDe(apartado.ruta, pestanas[i].id)),
          ),
        ),
        Expanded(child: pantalla),
      ],
    );
  }

  /// Qué pestaña está abierta: **la de la dirección**, por su `id`.
  ///
  /// **Por `id` y no por posición**, igual que antes: si una pestaña aparece o
  /// desaparece —porque cambió la empresa y con ella los permisos—, la posición
  /// señalaría otra cosa sin avisar.
  ///
  /// **El respaldo es el mismo caso que en [_apartadoActivo]**: un repintado con la
  /// dirección de la empresa anterior, entre el cambio y la corrección del guardia. Se
  /// abre **la primera DISPONIBLE**, no la primera de la lista: Organización empieza
  /// por Empresa, y si algún día no tuviera pantalla, abrir ahí recibiría a todo el
  /// mundo con un «Próximamente» teniendo Sucursales al lado.
  apartados.PestanaDeApartado? _pestanaElegida(
    List<apartados.PestanaDeApartado> pestanas,
    rutas.UbicacionWeb? ubicacion,
  ) {
    if (pestanas.isEmpty) return null;

    for (final p in pestanas) {
      if (p.id == ubicacion?.pestana) return p;
    }

    return apartados.primeraDisponible(pestanas) ?? pestanas.first;
  }

  /// La pantalla de una pestaña.
  ///
  /// EL `companyId` SALE DEL CONTEXTO QUE EL SERVIDOR CONFIRMÓ, nunca de la lista, de
  /// la preferencia guardada ni de la URL: es el único valor que ya pasó por
  /// `/context`.
  ///
  /// ⚠️ **DE LA URL SALE SÓLO DÓNDE ESTÁS, nunca qué puedes** (D-39). La dirección dice
  /// si está abierto el catálogo de tipos o el expediente de qué sucursal; los permisos
  /// siguen saliendo del contexto, y por eso el `id` de la URL se usa para **buscar** una
  /// fila en lo que el servidor ya devolvió, no para pedirla a ciegas.
  Widget _pantallaDe(
    apartados.ApartadoDeAdministra apartado,
    apartados.PestanaDeApartado pestana,
    rutas.UbicacionWeb? ubicacion,
    CompanyContext contexto,
  ) {
    // LA DIRECCIÓN DE ESTA PESTAÑA, para colgarle lo que se abra dentro.
    final deLaPestana = rutas.direccionDe(apartado.ruta, pestana.id);

    // LO QUE LA DIRECCIÓN DICE QUE ESTÁ ABIERTO DENTRO, y de qué fila.
    //
    // **Se comprueba que sea de ESTA pestaña**, y no sobra: entre que la empresa cambia
    // y que el guardia del router corrige la dirección hay un repintado con la dirección
    // vieja, y ahí la pestaña que se pinta puede no ser la que la dirección nombra.
    final dentro = ubicacion?.pestana == pestana.id ? ubicacion?.dentro : null;
    final abierto = dentro?.lastOrNull;
    final idDeDentro = rutas.idDeLoDeDentro(pestana.id, dentro);

    return switch (pestana.id) {
      // EL PERMISO SALE DE LOS EFECTIVOS QUE CONFIRMÓ EL SERVIDOR, que ya incluyen lo
      // que el Maestro recibe automáticamente. Sumarle un `|| esMaestro` aquí sería
      // reimplementar en la pantalla una regla que dejó de ser incondicional en el
      // servidor, y las dos discreparían el día que un permiso cambie de familia.
      // LA PESTAÑA EMPRESA ES AHORA LISTA → FICHA → EDITAR, y no un formulario siempre
      // abierto. El cambio es del 21 de octubre de 2026 y su razón está en
      // `EmpresasWebScreen`: con varias empresas no había dónde elegir, consultar y
      // editar se confundían, y los datos fiscales no se veían con la forma en que se
      // entregan.
      'empresa' => EmpresasWebScreen(
        repositorio: widget.repositorioDeExpedientes,
        logotipos: widget.repositorioDeLogotipos,
        gestorDeCompany: widget.gestorDeCompany,
        empresaActivaId: contexto.companyId,
        // DONDE SE REGISTRA EL TRABAJO SIN GUARDAR, para que la barra pueda preguntar
        // antes de cambiar de empresa.
        guardia: widget.guardia,
        // E2 — la pestaña de administración, que **sólo existe con autoridad de
        // Organization**. Nula es el caso de la mayoría: un Maestro que no gobierna la
        // organización ve la ficha y nada más.
        organizationId: contexto.organizationId,
        // ETAPA 14 — la administración se mudó a Configuración › Empresas y plan, así
        // que aquí ya no se ofrece: la ficha queda sola.
        autoridad: null,
        repositorioDeEmpresas: widget.repositorioDeEmpresas,
        cacheDeLogotipos: _logotipos,
        // CUANDO LA ADMINISTRACIÓN CAMBIA ALGO, el menú de la barra tiene que enterarse:
        // una empresa desactivada o descartada desaparece de él, y una nueva aparece.
        alCambiarLasEmpresas: (companyId) =>
            _refrescarTrasAdministrar(companyId, contexto.companyId),
        puedeEditar: apartados.puedeEditarLaConfiguracionDeLaEmpresa(
          contexto.effectivePermissions,
        ),
        // DÓNDE ESTÁS, DE LA DIRECCIÓN (D-39): el formulario y la administración son
        // ahora dos direcciones, así que «atrás» devuelve a la ficha.
        editando: abierto == 'editar',
        administrando: abierto == 'administracion',
        // Y LA PANTALLA PIDE, no navega: quien conoce la ruta del apartado es el portón.
        alIrADentro: (aDonde) =>
            context.go(aDonde == null ? deLaPestana : '$deLaPestana/$aDonde'),
        // ETAPA 15 — LOS CUADROS DE LA PORTADA: cuántas sucursales, puestos, áreas y
        // cuentas hay. Los mismos repositorios de las otras pestañas; el que no se
        // pueda leer con los permisos de esta persona simplemente no se pinta.
        repositorioDeSucursales: widget.repositorioDeSucursales,
        repositorioDePuestos: widget.repositorioDePuestos,
        repositorioDeAreas: widget.repositorioDeAreas,
        repositorioDeCuentas: widget.repositorioDeCuentas,
      ),
      'areas' => AreasWebScreen(
        repositorio: widget.repositorioDeAreas,
        empresaId: contexto.companyId,
        // D-56 · PARA EL PANEL DE ALTA Y EDICIÓN, que es el que tiene campos.
        guardia: widget.guardia,
        // SALE DEL CONTEXTO QUE EL SERVIDOR CONFIRMÓ, igual que el `companyId`: ni de
        // la lista de empresas, ni de una preferencia guardada, ni de la URL.
        esMaestro: contexto.isMaestro,
        // ⚠️ EL ROL NO ERA SUFICIENTE, Y ANTES SOLO SE PASABA EL ROL. Un usuario con
        // rol Usuario y CERO permisos veía «Nueva área» y el panel de edición
        // completo: el botón no estaba atado a nada y `esMaestro` sólo gobernaba el
        // borrado. Lo que no se puede hacer no se muestra.
        //
        // UN OBJETO Y NO TRES `bool`: cada acción pregunta por SU capacidad, y
        // añadir un módulo es una llamada a la fábrica. Los literales se quedan en
        // el shell, que es su dueño.
        capacidades: apartados.CapacidadesDeModulo.deLaOrganizacion(
          contexto.effectivePermissions,
        ),
      ),
      'sucursales' => SucursalesWebScreen(
        repositorio: widget.repositorioDeSucursales,
        // EL EXPEDIENTE DE UNA SUCURSAL SE ABRE DESDE AQUÍ DENTRO, no es una pestaña:
        // es de una sucursal concreta, y una pestaña tendría que preguntar cuál.
        repositorioDeExpedientes: widget.repositorioDeExpedientes,
        empresaId: contexto.companyId,
        esMaestro: contexto.isMaestro,
        // ⚠️ SE LLAMABA `puedeEditarExpedientes` Y GOBERNABA SÓLO EL EXPEDIENTE, así
        // que «Nueva sucursal», «Tipos de sucursal», «Cerrar temporalmente» y los
        // interruptores quedaban sin puerta.
        capacidades: apartados.CapacidadesDeModulo.deLaOrganizacion(
          contexto.effectivePermissions,
        ),
        // EL EXPEDIENTE VA APARTE, con el permiso del expediente: dentro de esta
        // pantalla se abre el de una sucursal, y es otra familia.
        puedeEditarExpedientes: apartados.puedeEditarLaConfiguracionDeLaEmpresa(
          contexto.effectivePermissions,
        ),
        // ✅ DÓNDE ESTÁS, DE LA DIRECCIÓN (D-39). Ni el catálogo de tipos ni el
        // expediente son pestañas —viven aquí dentro, detrás de un botón—, así que el
        // portón no se enteraba y la pantalla tenía que avisarle. Ahora son dos
        // direcciones: `…/sucursales/tipos` y `…/sucursales/<id>/expediente`.
        // D-56 · PARA QUE EL EXPEDIENTE DE UNA SUCURSAL REGISTRE LO QUE SE PERDERÍA.
        // Esta pantalla no lo usa: lo pasa.
        guardia: widget.guardia,
        viendoTipos: abierto == 'tipos',
        expedienteDe: abierto == 'expediente' ? idDeDentro : null,
        alVerTipos: (viendo) =>
            context.go(viendo ? '$deLaPestana/tipos' : deLaPestana),
        // **SÓLO EL ID EN LA URL.** El nombre no va ahí: sería estado disfrazado de
        // dirección, y quedaría viejo en cuanto alguien renombrara la sucursal.
        alVerExpediente: (sucursal) => context.go(
          sucursal == null
              ? deLaPestana
              : '$deLaPestana/${sucursal.id}/expediente',
        ),
        // Y EL NOMBRE PARA EL RASTRO, de los datos que la pantalla ya cargó.
        alConocerElNombre: _conocerElNombre,
      ),
      'puestos' => PuestosWebScreen(
        repositorio: widget.repositorioDePuestos,
        // D-56 · PARA EL PANEL DE ALTA Y EDICIÓN, que es el que tiene campos.
        guardia: widget.guardia,
        // LAS ÁREAS, PARA EL SELECTOR Y PARA LA LISTA: el servidor manda `areaId`, no
        // el nombre, y un UUID en una lista no le dice nada a nadie.
        repositorioDeAreas: widget.repositorioDeAreas,
        empresaId: contexto.companyId,
        esMaestro: contexto.isMaestro,
        // El rol no basta, igual que en Áreas y Sucursales.
        capacidades: apartados.CapacidadesDeModulo.deLaOrganizacion(
          contexto.effectivePermissions,
        ),
        // SIN UN ÁREA ACTIVA NO SE PUEDE CREAR UN PUESTO, y la pantalla pide el cambio
        // en lugar de hacerlo. Lo que cambió con el router es a qué se traduce: antes
        // movía un campo del portón, ahora NAVEGA — y por eso el botón de «ve a Áreas»
        // deja ahora una entrada en el historial del navegador, que es lo correcto:
        // «atrás» devuelve a Puestos, donde esa persona estaba.
        alIrAAreas: () => context.go(rutas.direccionDe(apartado.ruta, 'areas')),
      ),
      'cuentas' => CuentasBancariasWebScreen(
        repositorio: widget.repositorioDeCuentas,
        empresaId: contexto.companyId,
        guardia: widget.guardia,
        puedeEditar: apartados.puedeEditarLaConfiguracionDeLaEmpresa(
          contexto.effectivePermissions,
        ),
      ),
      // C1 — LA PRIMERA PANTALLA DE UN MÓDULO CONTRATADO. El permiso vuelve a salir de
      // los efectivos que confirmó el servidor, que ya excluyen los de un módulo que la
      // empresa no tiene: aquí no se pregunta por `enabledModules`, porque sería una
      // segunda respuesta a la misma pregunta.
      // ✅ DÓNDE ESTÁS, DE LA DIRECCIÓN (D-39): `…/clientes` es el listado y
      // `…/clientes/<id>` el expediente de ese cliente, con `/editar` para el
      // formulario. **Son dos pantallas y no un `bool` dentro de una**, igual que
      // Empresa: así «atrás» devuelve de la edición a la consulta y de la consulta al
      // listado, y el enlace de un cliente se puede pegar.
      'clientes' when abierto == rutas.contratosPorAtender =>
        ContratosPorAtenderWebScreen(
          repositorio: widget.repositorioDeContratos,
          empresaId: contexto.companyId,
          alAbrirCliente: (clienteId) =>
              context.go('$deLaPestana/$clienteId?pestana=contratos'),
        ),
      'clientes' => idDeDentro == null
          ? ClientesWebScreen(
              repositorio: widget.repositorioDeClientes,
              empresaId: contexto.companyId,
              // D-56 · PARA EL PANEL DE ALTA, que es el que tiene campos. Esta pantalla
              // no lo usa: lo pasa.
              guardia: widget.guardia,
              // LAS TRES ESCRITURAS DE CLIENTES SON `clients_services.manage`, y la
              // fábrica es la que lo sabe: ninguna feature conoce un literal del
              // catálogo.
              capacidades: apartados.CapacidadesDeModulo.deClientes(
                contexto.effectivePermissions,
              ),
              // **SÓLO EL ID EN LA URL.** El nombre no va ahí: sería estado disfrazado
              // de dirección, y quedaría viejo en cuanto alguien renombrara al cliente.
              alAbrirExpediente: (clienteId) =>
                  context.go('$deLaPestana/$clienteId'),
            )
          : ExpedienteClienteWebScreen(
              repositorio: widget.repositorioDeClientes,
              contratos: widget.repositorioDeContratos,
              abrirEn: GoRouterState.of(context).uri.queryParameters['pestana'],
              alMoverLosContratos: _relecturaDeAvisos.vuelveAPreguntar,
              empresaId: contexto.companyId,
              clienteId: idDeDentro,
              guardia: widget.guardia,
              capacidades: apartados.CapacidadesDeModulo.deClientes(
                contexto.effectivePermissions,
              ),
              // C4 — LOS TRES DE PORTALES, cada uno su bandera. Van aparte de
              // `CapacidadesDeModulo` por lo mismo que los precios: son códigos
              // PROTEGIDOS e independientes del `manage` general, así que el Maestro no
              // los hereda y plegarlos ahí ofrecería una sección que responde 403.
              puedeVerPortales: apartados.puedeVerPortales(
                contexto.effectivePermissions,
              ),
              puedeAdministrarPortales: apartados.puedeAdministrarPortales(
                contexto.effectivePermissions,
              ),
              puedeRevelarContrasenas: apartados.puedeRevelarContrasenasDePortales(
                contexto.effectivePermissions,
              ),
              editando: abierto == 'editar',
              alIrADentro: (aDonde) => context.go(
                aDonde == null
                    ? '$deLaPestana/$idDeDentro'
                    : '$deLaPestana/$idDeDentro/$aDonde',
              ),
              alVolver: () => context.go(deLaPestana),
              // Y EL NOMBRE PARA EL RASTRO, de los datos que la pantalla ya cargó.
              alConocerElNombre: _conocerElNombre,
              // D-112 · «Eliminar» sólo para el Maestro, del contexto que confirmó el
              // servidor. Al eliminar, `alVolver` lleva a la lista, que se recarga.
              esMaestro: contexto.isMaestro,
              // C2 — LOS SERVICIOS DE ESTE CLIENTE, dentro de su expediente.
              repositorioDeServicios: widget.repositorioDeServicios,
              // W1-C — PARA RENOVAR EL CONTRATO hay que leer el precio de cada línea de
              // cada servicio que cubre, y el permiso de precios es OTRO: renovar escribe
              // una condición nueva en cada línea, también cuando el importe no cambia.
              repositorioDeCondiciones: widget.repositorioDeCondiciones,
              // C7-1 — EL PASO 3 DEL CONTRATO NUEVO: cada línea de personal lleva su puesto.
              repositorioDePuestos: widget.repositorioDePuestos,
              repositorioDeAreas: widget.repositorioDeAreas,
              puedeTocarPrecios: apartados.puedeTocarPrecios(
                contexto.effectivePermissions,
              ),
              // COBRANZA F1 — un servicio nuevo dentro del contrato dice cómo se cobra.
              repositorioDeCobro: widget.repositorioDeCobro,
              puedeCapturarCobro: apartados.puedeCapturarCobro(
                contexto.effectivePermissions,
              ),
              cuantosDocumentosFaltan: () => _cuantosFaltan(clienteId: idDeDentro),
              alVerDocumentos: () => _verPendientes(clienteId: idDeDentro),
              // D-95 — lo que debe y lo que ha pagado, sólo a quien consulta Finanzas.
              susCuentas:
                  apartados.puedeVerCuentasPorCobrar(contexto.effectivePermissions)
                  ? (
                      cuantoDebe: () => _cuantoDebe(contexto.companyId, idDeDentro),
                      alVerCuentas: () => context.go(
                        _enFinanzas(
                          'cuentas-por-cobrar',
                          VistaDeCuentas(clienteId: idDeDentro).enDireccion,
                        ),
                      ),
                      alVerPagos: () => context.go(
                        _enFinanzas(
                          'pagos',
                          VistaDePagos(mes: null, clienteId: idDeDentro).enDireccion,
                        ),
                      ),
                    )
                  : null,
              // D-112 · `?desde=cliente` PARA QUE, SI ESE SERVICIO SE ELIMINA, se vuelva
              // aquí y no a la lista de Servicios. No cambia nada más del expediente.
              alAbrirServicio: (servicioId) => context.go(
                '${rutas.direccionDe(apartado.ruta, 'servicios')}/$servicioId'
                '?desde=cliente',
              ),
              // ⚠️ **EL FILTRO VIAJA EN LA DIRECCIÓN**, y no en un campo del portón: así
              // la pantalla de Servicios no tiene que recordar de dónde vino nadie, el
              // enlace se puede pegar, y volver a abrir Servicios por el menú **no
              // arrastra un filtro que ya nadie pidió**.
              alVerSusServicios: () => context.go(
                '${rutas.direccionDe(apartado.ruta, 'servicios')}'
                '?cliente=$idDeDentro',
              ),
            ),
      // C2 — SERVICIOS, con CUATRO direcciones dentro de la pestaña:
      //
      //   …/servicios            el listado
      //   …/servicios/nuevo      el alta, en página propia (quince campos)
      //   …/servicios/tipos      el catálogo de tipos
      //   …/servicios/<id>       el expediente, con `/editar` para el formulario
      //
      // ⚠️ `nuevo` y `tipos` NO se confunden con un id porque están en la tabla de
      // `nombreDeLoDeDentro`: la regla de `idDeLoDeDentro` es «un segmento que la tabla
      // sabe nombrar no es un id». Sin esa línea, `…/servicios/tipos` abriría el
      // expediente del servicio «tipos» y el listado volvería sin decir por qué.
      'servicios' => switch (abierto) {
        'nuevo' => AltaServicioWebScreen(
          repositorio: widget.repositorioDeServicios,
          clientes: widget.repositorioDeClientes,
          empresaId: contexto.companyId,
          cobro: widget.repositorioDeCobro,
          puedeCapturarCobro: apartados.puedeCapturarCobro(
            contexto.effectivePermissions,
          ),
          // D-56 · ES EL CASO QUE LA REGLA PROTEGE: quince campos.
          guardia: widget.guardia,
          alTerminar: (creado) =>
              context.go('$deLaPestana/${creado.id}'),
          alCancelar: () => context.go(deLaPestana),
          alIrAClientes: () =>
              context.go(rutas.direccionDe(apartado.ruta, 'clientes')),
          alIrATipos: () => context.go('$deLaPestana/tipos'),
        ),
        'tipos' => TiposDeServicioWebScreen(
          repositorio: widget.repositorioDeServicios,
          empresaId: contexto.companyId,
          capacidades: apartados.CapacidadesDeModulo.deClientes(
            contexto.effectivePermissions,
          ),
          // D-56 · PARA EL PANEL DE ALTA Y EDICIÓN, que es el que tiene campos.
          guardia: widget.guardia,
          onVolver: () => context.go(deLaPestana),
          alAbrirModalidades: () => context.go('$deLaPestana/modalidades'),
        ),
        // EL SEGUNDO CATÁLOGO DE SERVICIOS (0066). No existía pantalla, y por eso una
        // empresa nueva no podía capturar un turno: la ruta del servidor estaba desde C3.
        'modalidades' => ModalidadesDeTurnoWebScreen(
          repositorio: widget.repositorioDeCondiciones,
          empresaId: contexto.companyId,
          capacidades: apartados.CapacidadesDeModulo.deClientes(
            contexto.effectivePermissions,
          ),
          guardia: widget.guardia,
          onVolver: () => context.go('$deLaPestana/tipos'),
        ),
        _ => idDeDentro == null
            ? ServiciosWebScreen(
                repositorio: widget.repositorioDeServicios,
                clientes: widget.repositorioDeClientes,
                empresaId: contexto.companyId,
                capacidades: apartados.CapacidadesDeModulo.deClientes(
                  contexto.effectivePermissions,
                ),
                alAbrirExpediente: (servicioId) =>
                    context.go('$deLaPestana/$servicioId'),
                alDarDeAlta: () => context.go('$deLaPestana/nuevo'),
                alAbrirTipos: () => context.go('$deLaPestana/tipos'),
                // ⚠️ **EL FILTRO LLEGA POR LA DIRECCIÓN** —`?cliente=…`—, que es como
                // entra quien pulsa «Ver en Servicios» desde el expediente de un cliente.
                // Se lee aquí y no en la pantalla porque quien conoce la dirección es el
                // portón; la pantalla sólo recibe con qué arrancar.
                clienteInicial: GoRouterState.of(
                  context,
                ).uri.queryParameters['cliente'],
                // Y **`?grupo=porTerminar`**, que es como entra quien pulsa «Ver todos»
                // en la campana. Un valor que no se reconozca **no arranca nada** en vez
                // de reventar: una dirección pegada a mano no tira la pantalla.
                grupoInicial: switch (GoRouterState.of(
                  context,
                ).uri.queryParameters['grupo']) {
                  'porTerminar' => GrupoDeServicios.porTerminar,
                  'finalizados' => GrupoDeServicios.finalizados,
                  _ => null,
                },
              )
            : ExpedienteServicioWebScreen(
                repositorio: widget.repositorioDeServicios,
                clientes: widget.repositorioDeClientes,
                sucursales: widget.repositorioDeSucursales,
                empleados: widget.repositorioDeEmpleados,
                // PARA ENSEÑAR SU CONTRATO Y AVISAR SI OPERA SIN UNO VIGENTE: la ficha del
                // servicio no administra contratos, que se capturan desde el cliente.
                contratos: widget.repositorioDeContratos,
                empresaId: contexto.companyId,
                servicioId: idDeDentro,
                capacidades: apartados.CapacidadesDeModulo.deClientes(
                  contexto.effectivePermissions,
                ),
                // ⚠️ **AQUÍ SE RESUELVE, Y ES DE OTRO MÓDULO.** Ver el supervisor es
                // `clients_services.read` —la ruta es del servicio—, pero ELEGIRLO
                // obliga a listar empleados, y eso es `personal.read`. Quien tenga
                // Comercial y no Personal ve quién responde y no se le ofrece el
                // selector: enseñarlo sería enseñar una puerta que responde 403.
                //
                // Sale de los permisos efectivos que confirmó el servidor, igual que
                // todo lo demás, y el literal se queda en el shell.
                puedeElegirSupervisor: apartados.puedeElegirUnSupervisor(
                  contexto.effectivePermissions,
                ),
                condiciones: widget.repositorioDeCondiciones,
                puestos: widget.repositorioDePuestos,
                // ⚠️ LAS ÁREAS, para **crear un puesto sin salir del formulario** de la
                // condición: un puesto nuevo necesita su área, y si no hay ninguna también
                // se crea la primera ahí mismo. Antes había que salir y perder lo capturado.
                areas: widget.repositorioDeAreas,
                // ⚠️ **ESTOS DOS TAMBIÉN SE RESUELVEN AQUÍ, y ninguno es
                // `clients_services.manage`.** Tocar precios pide su propio permiso desde
                // C3 —`manage` dejó de cubrir las condiciones—, y ver el sueldo de
                // referencia pide uno de **Personal**, porque lo que protege es dinero de
                // una persona. Plegar cualquiera de los dos en `capacidades` ofrecería
                // botones que el servidor contesta con 403.
                puedeTocarPrecios: apartados.puedeTocarPrecios(
                  contexto.effectivePermissions,
                ),
                puedeVerSueldos: apartados.puedeVerSueldosDeReferencia(
                  contexto.effectivePermissions,
                ),
                cobro: widget.repositorioDeCobro,
                puedeCapturarCobro: apartados.puedeCapturarCobro(
                  contexto.effectivePermissions,
                ),
                puedeCorregirCobro: apartados.puedeCorregirCobro(
                  contexto.effectivePermissions,
                ),
                guardia: widget.guardia,
                editando: abierto == 'editar',
                alIrADentro: (aDonde) => context.go(
                  aDonde == null
                      ? '$deLaPestana/$idDeDentro'
                      : '$deLaPestana/$idDeDentro/$aDonde',
                ),
                alVolver: () => context.go(deLaPestana),
                alConocerElNombre: _conocerElNombre,
                // D-112 · «Eliminar» sólo para el Maestro. Después de eliminar se vuelve
                // a donde se vino: la ficha del cliente si se abrió desde ahí
                // (`?desde=cliente`), y si no, la lista de Servicios. Las dos se
                // recargan al montarse.
                esMaestro: contexto.isMaestro,
                alEliminarse: (clienteId) => context.go(
                  GoRouterState.of(context).uri.queryParameters['desde'] ==
                          'cliente'
                      ? '${rutas.direccionDe(apartado.ruta, 'clientes')}/$clienteId'
                      : deLaPestana,
                ),
                // TERMINAR, RENOVAR O PROGRAMAR EL TÉRMINO CAMBIAN LO QUE LA CAMPANA
                // CUENTA, y pasan sin salir de esta pantalla: nadie más se enteraría.
                alMoverElTermino: _relecturaDeAvisos.vuelveAPreguntar,
                cuantosDocumentosFaltan: () => _cuantosFaltan(servicioId: idDeDentro),
                alVerDocumentos: () => _verPendientes(servicioId: idDeDentro),
              ),
      },
      // COBRANZA F2 — la agenda, y `…/agenda/<id>` el documento. El mes y los filtros viajan
      // en la dirección: así el enlace de «los pendientes de este cliente» se puede pegar.
      'agenda' when idDeDentro == null => _agenda(deLaPestana, contexto),
      'agenda' => DocumentoWebScreen(
        repositorio: widget.repositorioDeDocumentos,
        empresaId: contexto.companyId,
        documentoId: idDeDentro!,
        puedeCorregir: apartados.puedeCorregirLaAgenda(
          contexto.effectivePermissions,
        ),
        esAdministrador: contexto.isMaestro,
        alAbrirCliente: (id) => context.go(
          '${rutas.direccionDe(apartados.apartadoComercial.ruta, 'clientes')}/$id'
          '?pestana=razones-sociales',
        ),
        alVerCuenta: apartados.puedeVerCuentasPorCobrar(contexto.effectivePermissions)
            ? (id) => context.go(
                '${rutas.direccionDe(apartados.apartadoFinanzas.ruta, 'cuentas-por-cobrar')}/$id',
              )
            : null,
        guardia: widget.guardia,
        alVolver: () => context.go(
          switch (_ultimaAgenda) {
            (:final empresaId, :final vista) when empresaId == contexto.companyId =>
              _direccionDeLaAgenda(vista),
            _ => deLaPestana,
          },
        ),
        alConocerElNombre: _conocerElNombre,
      ),
      // COBRANZA F4 — las cuentas por cobrar, y `…/cuentas-por-cobrar/<id>` una.
      'cuentas-por-cobrar' => _cuentasPorCobrar(deLaPestana, idDeDentro, contexto),
      // COBRANZA F5 — los pagos, y `…/pagos/<id>` uno.
      'pagos' => _pagos(deLaPestana, idDeDentro, contexto),
      // COBRANZA F6 — los complementos, y `…/complementos/<id>` uno.
      'complementos' => _complementos(deLaPestana, idDeDentro, contexto),
      // FINANZAS 1 — el dinero de la empresa. `…/ingresos/<id>` es uno, y
      // `…/bancos-y-efectivo/<id>` es una cuenta con sus movimientos del mes.
      'ingresos' => _movimientos(ClaseDeMovimiento.ingreso, idDeDentro, contexto),
      'egresos' => _movimientos(ClaseDeMovimiento.egreso, idDeDentro, contexto),
      'bancos-y-efectivo' => _bancosYEfectivo(deLaPestana, idDeDentro, contexto),
      'deudas-y-credito' => _deudas(deLaPestana, idDeDentro, contexto),
      // FINANZAS 3 — «¿cómo estoy hoy?» y «¿me va a alcanzar?». Sólo leen; lo que
      // dejan hacer (poner una promesa, pagar una deuda) usa los permisos de siempre.
      'resumen' => ResumenWebScreen(
        repositorio: widget.repositorioDeFinanzas,
        empresaId: contexto.companyId,
        alVerPlaneacion: () => context.go(_enFinanzas('planeacion')),
        alVerCuentas: () => context.go(_enFinanzas('bancos-y-efectivo')),
        alAbrirCuenta: (id) => context.go(_enFinanzas('bancos-y-efectivo/$id')),
        alVerCategorias: () => context.go(_enFinanzas('categorias')),
        alVerDeudas: () => context.go(_enFinanzas('deudas-y-credito')),
        alAbrirDeuda: (id) => context.go(_enFinanzas('deudas-y-credito/$id')),
        alAbrirCobro: (id) => context.go(_enFinanzas('cuentas-por-cobrar/$id')),
        alAbrirEvento: _siVeEventos(contexto),
        alAbrirNomina: _siVeNominas(contexto),
      ),
      'planeacion' => PlaneacionWebScreen(
        repositorio: widget.repositorioDeFinanzas,
        cuentasPorCobrar: widget.repositorioDeCuentasPorCobrar,
        empresaId: contexto.companyId,
        puedePrometer: apartados.puedeAnotarPromesas(contexto.effectivePermissions),
        puedePagarDeudas:
            apartados.loQuePuedeConLasDeudas(contexto.effectivePermissions).pagar,
        guardia: widget.guardia,
        alAbrirCobro: (id) => context.go(_enFinanzas('cuentas-por-cobrar/$id')),
        alAbrirDeuda: (id) => context.go(_enFinanzas('deudas-y-credito/$id')),
        alAbrirEvento: _siVeEventos(contexto),
        alAbrirNomina: _siVeNominas(contexto),
      ),
      'categorias' => CategoriasWebScreen(
        repositorio: widget.repositorioDeFinanzas,
        empresaId: contexto.companyId,
        permisos: apartados.loQuePuedeConLasCategorias(contexto.effectivePermissions),
        guardia: widget.guardia,
      ),
      'usuarios' => UsuariosWebScreen(
        repositorio: widget.repositorioDeUsuarios,
        empresaId: contexto.companyId,
        nombreDeLaEmpresa: contexto.companyName,
        identidadPropia: switch (widget.gestorDeSesion.estado) {
          Autenticado(:final sesion) => sesion.identityId,
          _ => null,
        },
        // QUIEN SE FUE DE LA EMPRESA YA NO PUEDE SEGUIR EN ELLA: se vuelve a preguntar
        // cuáles tiene, y de ahí sale el selector o la pantalla de «sin empresas».
        alPerderMiAcceso: widget.gestorDeCompany.resolver,
        // D-56 · PARA EL PANEL DE PERMISOS, que son doce casillas marcadas a mano, y
        // para los cuadros de invitar y reasignar.
        guardia: widget.guardia,
      ),
      'auditoria' => AuditoriaWebScreen(
        repositorio: widget.repositorioDeUsuarios,
        empresaId: contexto.companyId,
      ),
      // ETAPA 14 — las empresas de la organización y el uso del plan. La pestaña sólo
      // existe con autoridad, así que aquí ya está; si se perdió entre dos pintadas, se
      // dice en vez de pintar una pantalla que respondería 403.
      'empresas' => switch (_autoridad) {
        final autoridad? when autoridad.puedeAdministrarEmpresas =>
          EmpresasAdministracionScreen(
            // EL PRODUCTO VA EN LA LLAVE: al cambiar de Administra a Cumple la pantalla se
            // vuelve a montar y lee el plan del producto en el que se está.
            key: ValueKey('empresas-y-plan-${contexto.organizationId}-${_productoActivo.name}'),
            producto: _productoActivo == apartados.ProductoDelMenu.cumple ? 'cumple' : null,
            esMaestro: contexto.isMaestro,
            repositorio: widget.repositorioDeEmpresas,
            logotipos: _logotipos,
            organizationId: contexto.organizationId,
            autoridad: autoridad,
            empresaActivaId: contexto.companyId,
            alCambiarLaLista: (companyId) =>
                _refrescarTrasAdministrar(companyId, contexto.companyId),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
      // COBRANZA F7 — los días festivos, y los reportes de Finanzas.
      'festivos' => FestivosWebScreen(
        repositorio: widget.repositorioDeFestivos,
        empresaId: contexto.companyId,
        puedeCorregir: apartados.puedeCorregirCobro(contexto.effectivePermissions),
        guardia: widget.guardia,
      ),
      'finanzas' => _reportes(deLaPestana, contexto),
      // REPORTES 13B — el General, por periodo; el periodo vive en la dirección.
      'general' => _reporteGeneral(deLaPestana, contexto),
      // REPORTES 13C — Personal y nómina, Operación, y Patrimonio y bajas.
      'personal' => _reportePersonal(deLaPestana, contexto),
      'operacion' => _reporteOperacion(deLaPestana, contexto),
      'patrimonio' => _reportePatrimonio(deLaPestana, contexto),
      // PERSONAL 6 — `…/empleados/<id>` y `…/bajas/<id>` son el expediente de una persona.
      'empleados' || 'bajas' => _personal(pestana.id, deLaPestana, idDeDentro, contexto),
      // PERSONAL 7C — `…/tiempos-extra/<id>` es uno.
      'tiempos-extra' => _tiemposExtra(deLaPestana, idDeDentro, contexto),
      // NÓMINA 8D — `…/descuentos/<id>` es uno.
      'descuentos' => _descuentos(deLaPestana, idDeDentro, contexto),
      // ACTIVOS 9A — `…/activos/<id>` es uno.
      'activos' when widget.repositorioDeActivos != null => _activos(deLaPestana, idDeDentro, contexto),
      // ACTIVOS 9B — lo que vence o toca servicio; cada renglón abre su activo.
      'por-atender' when widget.repositorioDeActivos != null => PorAtenderWebScreen(
        repositorio: widget.repositorioDeActivos!,
        empresaId: contexto.companyId,
        permisos: apartados.loQuePuedeConLosActivos(contexto.effectivePermissions),
        guardia: widget.guardia,
        alAbrir: _abrirActivo,
      ),
      // COMPRAS E INVENTARIO 10A — `…/articulos/<id>` y `…/compras/<id>` son uno.
      'articulos' when widget.repositorioDeCompras != null => _articulos(deLaPestana, idDeDentro, contexto, conteo: abierto == 'conteo'),
      'compras' when widget.repositorioDeCompras != null => _compras(deLaPestana, idDeDentro, contexto),
      // EVENTUALES 12A — `…/eventuales/<id>` es uno.
      'eventuales' when widget.repositorioDeEventos != null => _eventos(deLaPestana, idDeDentro, contexto),
      // CU-3 · SEVENTRA CUMPLE.
      'resumen-cumple' when widget.repositorioDeCumple != null => InicioCumpleScreen(
        key: ValueKey('inicio-cumple-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
        empresaNombre: contexto.companyName,
        veProveedores: contexto.enabledModules.contains('cumple_contratante') &&
            apartados.puedeVerProveedoresDeCumple(contexto.effectivePermissions),
        veClientes: contexto.enabledModules.contains('cumple_proveedor') &&
            apartados.puedeVerClientesDeCumple(contexto.effectivePermissions),
        alAbrirVigentes: () => context.go(rutas.direccionDe(apartados.apartadoProveedores.ruta, 'vigentes')),
        alAbrirInvitaciones: () => context.go(rutas.direccionDe(apartados.apartadoProveedores.ruta, 'invitaciones')),
        alAbrirClientes: () => context.go(rutas.direccionDe(apartados.apartadoMisClientes.ruta, 'mis-clientes')),
        alAbrirPagos: () => context.go(rutas.direccionDe(apartados.apartadoPagosDeCumple.ruta, 'pagos-cumple')),
        organizationId: contexto.organizationId,
        esMaestro: contexto.isMaestro,
      ),
      // 5C · la lista de pagos del día.
      'pagos-cumple' when widget.repositorioDeCumple != null => PagosCumpleScreen(
        key: ValueKey('pagos-cumple-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
        puedeMarcar: apartados.puedeMarcarPagosDeCumple(contexto.effectivePermissions),
        puedeConFaltantes: apartados.puedePagarEnRojoEnCumple(contexto.effectivePermissions),
      ),
      'evidencia-cumple' when widget.repositorioDeCumple != null => EvidenciaCumpleScreen(
        key: ValueKey('evidencia-cumple-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
      ),
      'vigentes' || 'invitaciones' || 'terminados' when widget.repositorioDeCumple != null =>
        _proveedoresDeCumple(pestana.id, deLaPestana, abierto, idDeDentro, contexto),
      // CU-4 · los documentos del mes, del lado del proveedor.
      'este-mes' when widget.repositorioDeCumple != null => EsteMesScreen(
        key: ValueKey('este-mes-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
        guardia: widget.guardia,
      ),
      'personal-cumple' when widget.repositorioDeCumple != null => PersonalScreen(
        key: ValueKey('personal-cumple-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
        guardia: widget.guardia,
      ),
      // CU-12 · el paquete para otros portales.
      'paquete-portales' when widget.repositorioDeCumple != null => PaquetePortalesScreen(
        key: ValueKey('paquete-portales-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
        guardia: widget.guardia,
        alSubirLoQueFalta: () => context.go(rutas.direccionDe('/este-mes', 'este-mes')),
      ),
      // CU-9 · qué correos de Cumple le llegan a quien tiene la sesión.
      'cumple-ajustes' when widget.repositorioDeCumple != null => AjustesCumpleScreen(
        key: ValueKey('cumple-ajustes-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
        puedeCambiar: apartados.puedeEditarFechasDeCumple(contexto.effectivePermissions),
        guardia: widget.guardia,
      ),
      'correos-cumple' when widget.repositorioDeCumple != null => MisCorreosCumpleScreen(
        key: ValueKey('correos-cumple-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
      ),
      'mis-clientes' when widget.repositorioDeCumple != null => MisClientesScreen(
        key: ValueKey('mis-clientes-${contexto.companyId}'),
        repositorio: widget.repositorioDeCumple!,
        empresaId: contexto.companyId,
        puedeEntregar: apartados.puedeEntregarEnCumple(contexto.effectivePermissions),
      ),
      'entregas' when widget.repositorioDeCompras != null => _entregas(deLaPestana, idDeDentro, contexto),
      // COMPRAS E INVENTARIO 10C — cada renglón abre su artículo o su entrega.
      'atender' when widget.repositorioDeCompras != null => PorAtenderInventarioWebScreen(
        repositorio: widget.repositorioDeCompras!,
        empresaId: contexto.companyId,
        inventario: apartados.loQuePuedeConElInventario(contexto.effectivePermissions),
        compras: apartados.loQuePuedeConLasCompras(contexto.effectivePermissions),
        guardia: widget.guardia,
        alAbrirArticulo: _abrirArticulo,
        alAbrirEntrega: (id) => context.go(_enComprasInventario('entregas', id)),
      ),
      'reportes' when widget.repositorioDeCompras != null => ReportesInventarioWebScreen(
        repositorio: widget.repositorioDeCompras!,
        empresaId: contexto.companyId,
        vista: VistaDeReporteDeInventario.deDireccion(
          GoRouterState.of(context).uri.queryParameters,
          hoy: DiaDeNegocio.hoy(),
        ),
        alCambiarVista: (v) => context.go(Uri(path: deLaPestana, queryParameters: v.enDireccion).toString()),
      ),
      'tipos-de-activo' when widget.repositorioDeActivos != null => TiposDeActivoWebScreen(
        repositorio: widget.repositorioDeActivos!,
        empresaId: contexto.companyId,
        puedeModificar: apartados.loQuePuedeConLosActivos(contexto.effectivePermissions).modificar,
        guardia: widget.guardia,
      ),
      // NÓMINA 8A — sus dos partes, Nóminas y Cómo pagas.
      // INICIO 13A — la primera pantalla de todos.
      'inicio' => _inicio(contexto),
      'nomina' => NominaWebScreen(
        abrirAlEntrar: idDeDentro == null && _pideAlta,
        repositorio: widget.repositorioDePersonal.nomina,
        empresaId: contexto.companyId,
        permisos: apartados.loQuePuedeConLaNomina(contexto.effectivePermissions),
        guardia: widget.guardia,
        alVerExpediente: (id) => context.go(
          '${rutas.direccionDe(apartados.apartadoPersonal.ruta, 'empleados')}/$id',
        ),
        // NÓMINA 8B — `…/nomina/<id>` es una, como página propia.
        nominaId: idDeDentro,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
        alVolver: () => context.go(deLaPestana),
        alConocerElNombre: _conocerElNombre,
        // NÓMINA 8C — capturar los datos bancarios de quien no tiene, al pagar.
        personal: apartados.loQuePuedeCapturar(contexto.effectivePermissions).administraProtegidos
            ? widget.repositorioDePersonal
            : null,
      ),
      // UNA PESTAÑA MARCADA COMO MUDADA SIN PANTALLA ES UN ERROR DE PROGRAMACIÓN, no un
      // estado del sistema: alguien puso `mudada: true` y olvidó el `case`. Se dice
      // así, en vez de caer en el aviso amable y parecer una decisión.
      _ => _FaltaConectar(pestana: pestana),
    };
  }

  Widget _agenda(String deLaPestana, CompanyContext contexto) {
    final vista = VistaDeAgenda.deDireccion(
      GoRouterState.of(context).uri.queryParameters,
      hoy: DiaDeNegocio.hoy(),
    );

    _ultimaAgenda = (empresaId: contexto.companyId, vista: vista);

    return AgendaWebScreen(
      repositorio: widget.repositorioDeDocumentos,
      clientes: widget.repositorioDeClientes,
      empresaId: contexto.companyId,
      vista: vista,
      puedeCrear: apartados.puedeCrearEnLaAgenda(contexto.effectivePermissions),
      guardia: widget.guardia,
      alCambiarVista: (v) => context.go(_direccionDeLaAgenda(v)),
      alAbrirDocumento: (id) => context.go('$deLaPestana/$id'),
      alAbrirServicio: (id) => context.go(
        '${rutas.direccionDe(apartados.apartadoComercial.ruta, 'servicios')}/$id',
      ),
    );
  }

  Widget _cuentasPorCobrar(String deLaPestana, String? cuentaId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    // SUS ENLACES LLEVAN A COMERCIAL, que es otro permiso: sin él no se ofrecen.
    final veComercial = apartados.puedeVerComercial(permisos);

    String direccionDe(VistaDeCuentas v) =>
        Uri(path: deLaPestana, queryParameters: v.enDireccion).toString();

    if (cuentaId == null) {
      final vista = VistaDeCuentas.deDireccion(GoRouterState.of(context).uri.queryParameters);

      _ultimasCuentas = (empresaId: contexto.companyId, vista: vista);

      return CuentasPorCobrarWebScreen(
        repositorio: widget.repositorioDeCuentasPorCobrar,
        clientes: veComercial ? widget.repositorioDeClientes : null,
        empresaId: contexto.companyId,
        vista: vista,
        alCambiarVista: (v) => context.go(direccionDe(v)),
        alAbrirCuenta: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return CuentaPorCobrarWebScreen(
      repositorio: widget.repositorioDeCuentasPorCobrar,
      pagos: widget.repositorioDePagos,
      empresaId: contexto.companyId,
      cuentaId: cuentaId,
      puedeRegistrarPagos: apartados.puedeRegistrarPagos(permisos),
      alAbrirPago: (id) => context.go(_enFinanzas('pagos/$id')),
      puedePrometer: apartados.puedeAnotarPromesas(permisos),
      puedeCorregir: apartados.puedeCorregirCuentasPorCobrar(permisos),
      puedeCancelar: apartados.puedeCancelarCuentasPorCobrar(permisos),
      guardia: widget.guardia,
      alVolver: () => context.go(
        switch (_ultimasCuentas) {
          (:final empresaId, :final vista) when empresaId == contexto.companyId =>
            direccionDe(vista),
          _ => deLaPestana,
        },
      ),
      alConocerElNombre: _conocerElNombre,
      alAbrirDocumento: veComercial
          ? (id) => context.go(
              '${rutas.direccionDe(apartados.apartadoFinanzas.ruta, 'agenda')}/$id',
            )
          : null,
      alAbrirCliente: veComercial
          ? (id) => context.go(
              '${rutas.direccionDe(apartados.apartadoComercial.ruta, 'clientes')}/$id',
            )
          : null,
    );
  }

  Widget _pagos(String deLaPestana, String? pagoId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;

    if (pagoId == null) {
      final vista = VistaDePagos.deDireccion(
        GoRouterState.of(context).uri.queryParameters,
        hoy: DiaDeNegocio.hoy(),
      );

      _ultimosPagos = (empresaId: contexto.companyId, vista: vista);

      return PagosWebScreen(
        abrirAlEntrar: _pideAlta,
        repositorio: widget.repositorioDePagos,
        cuentas: widget.repositorioDeCuentasPorCobrar,
        clientes: apartados.puedeVerComercial(permisos) ? widget.repositorioDeClientes : null,
        empresaId: contexto.companyId,
        vista: vista,
        puedeRegistrar: apartados.puedeRegistrarPagos(permisos),
        guardia: widget.guardia,
        alCambiarVista: (v) => context.go(_enFinanzas('pagos', v.enDireccion)),
        alAbrirPago: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return PagoWebScreen(
      repositorio: widget.repositorioDePagos,
      complementos: widget.repositorioDeComplementos,
      alAbrirComplemento: (id) => context.go(_enFinanzas('complementos/$id')),
      empresaId: contexto.companyId,
      pagoId: pagoId,
      puedeRegistrar: apartados.puedeRegistrarPagos(permisos),
      puedeCorregir: apartados.puedeCorregirPagos(permisos),
      puedeQuitar: apartados.puedeQuitarPagosDeUnaCuenta(permisos),
      puedeCancelar: apartados.puedeCancelarPagos(permisos),
      guardia: widget.guardia,
      alVolver: () => context.go(
        switch (_ultimosPagos) {
          (:final empresaId, :final vista) when empresaId == contexto.companyId =>
            _enFinanzas('pagos', vista.enDireccion),
          _ => deLaPestana,
        },
      ),
      alConocerElNombre: _conocerElNombre,
      alAbrirCuenta: (id) => context.go(_enFinanzas('cuentas-por-cobrar/$id')),
    );
  }

  Widget _complementos(String deLaPestana, String? complementoId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;

    if (complementoId == null) {
      final vista = VistaDeComplementos.deDireccion(
        GoRouterState.of(context).uri.queryParameters,
        hoy: DiaDeNegocio.hoy(),
      );

      _ultimosComplementos = (empresaId: contexto.companyId, vista: vista);

      return ComplementosWebScreen(
        repositorio: widget.repositorioDeComplementos,
        cuentas: widget.repositorioDeCuentasPorCobrar,
        clientes: apartados.puedeVerComercial(permisos) ? widget.repositorioDeClientes : null,
        empresaId: contexto.companyId,
        vista: vista,
        puedeRegistrar: apartados.puedeRegistrarPagos(permisos),
        guardia: widget.guardia,
        alCambiarVista: (v) => context.go(_enFinanzas('complementos', v.enDireccion)),
        alAbrirComplemento: (id) => context.go('$deLaPestana/$id'),
        alAbrirPago: (id) => context.go(_enFinanzas('pagos/$id')),
      );
    }

    return ComplementoWebScreen(
      repositorio: widget.repositorioDeComplementos,
      empresaId: contexto.companyId,
      complementoId: complementoId,
      puedeRegistrar: apartados.puedeRegistrarPagos(permisos),
      puedeCorregir: apartados.puedeCorregirPagos(permisos),
      puedeCancelar: apartados.puedeCancelarPagos(permisos),
      guardia: widget.guardia,
      alVolver: () => context.go(
        switch (_ultimosComplementos) {
          (:final empresaId, :final vista) when empresaId == contexto.companyId =>
            _enFinanzas('complementos', vista.enDireccion),
          _ => deLaPestana,
        },
      ),
      alConocerElNombre: _conocerElNombre,
      alAbrirPago: (id) => context.go(_enFinanzas('pagos/$id')),
      alAbrirCuenta: (id) => context.go(_enFinanzas('cuentas-por-cobrar/$id')),
      alAbrirComplemento: (id) => context.go('$deLaPestana/$id'),
    );
  }

  Widget _movimientos(
    ClaseDeMovimiento clase,
    String? movimientoId,
    CompanyContext contexto,
  ) {
    final pueden = clase.esEgreso
        ? apartados.loQuePuedeConLosEgresos(contexto.effectivePermissions)
        : apartados.loQuePuedeConLosIngresos(contexto.effectivePermissions);

    void abrirPago(String id) => context.go(_enFinanzas('pagos/$id'));

    if (movimientoId == null) {
      final vista = VistaDeMovimientos.deDireccion(
        GoRouterState.of(context).uri.queryParameters,
        hoy: DiaDeNegocio.hoy(),
      );

      _ultimosMovimientos[clase] = (empresaId: contexto.companyId, vista: vista);

      return MovimientosWebScreen(
        // INGRESOS Y EGRESOS SON LA MISMA PANTALLA: sin su llave, pasar de una a otra
        // dejaría lo escrito en el buscador de la anterior.
        key: ValueKey(clase),
        repositorio: widget.repositorioDeFinanzas,
        empresaId: contexto.companyId,
        clase: clase,
        vista: vista,
        puedeRegistrar: pueden.registrar,
        guardia: widget.guardia,
        alCambiarVista: (v) => context.go(_enFinanzas(clase.pestana, v.enDireccion)),
        alAbrir: (id) => context.go(_enFinanzas('${clase.pestana}/$id')),
        alAbrirPago: abrirPago,
        alAbrirDeuda: (id) => context.go(_enFinanzas('deudas-y-credito/$id')),
      );
    }

    return MovimientoWebScreen(
      key: ValueKey((clase, movimientoId)),
      repositorio: widget.repositorioDeFinanzas,
      empresaId: contexto.companyId,
      clase: clase,
      movimientoId: movimientoId,
      permisos: pueden,
      guardia: widget.guardia,
      alVolver: () => context.go(
        switch (_ultimosMovimientos[clase]) {
          (:final empresaId, :final vista) when empresaId == contexto.companyId =>
            _enFinanzas(clase.pestana, vista.enDireccion),
          _ => _enFinanzas(clase.pestana),
        },
      ),
      alConocerElNombre: _conocerElNombre,
      alAbrirPago: abrirPago,
      alAbrirCuenta: (id) => context.go(_enFinanzas('bancos-y-efectivo/$id')),
      // FINANZAS 2 — quien ve un egreso ve Finanzas, y con eso, las deudas.
      alAbrirDeuda: (id) => context.go(_enFinanzas('deudas-y-credito/$id')),
      permisosDeDeudas: apartados.loQuePuedeConLasDeudas(contexto.effectivePermissions),
      // PERSONAL 7C — el egreso de un tiempo extra se corrige desde él: el enlace, sólo si
      // puede ver Personal.
      alAbrirTiempoExtra: apartados.puedeVerTiemposExtra(contexto.effectivePermissions)
          ? (id) => context.go(_enTiemposExtra(id))
          : null,
      // NÓMINA 8C — el egreso de un pago de nómina se corrige desde la nómina.
      alAbrirNomina: apartados.puedeVerLaNomina(contexto.effectivePermissions)
          ? (id) => context.go('${rutas.direccionDe(apartados.apartadoPersonal.ruta, 'nomina')}/$id')
          : null,
      // NÓMINA 8D — el egreso de un préstamo y el ingreso de un abono se corrigen desde el
      // descuento: el enlace, sólo si puede verlo.
      alAbrirDescuento: apartados.puedeVerDescuentos(contexto.effectivePermissions)
          ? (id) => context.go(_enDescuentos(id))
          : null,
      // ACTIVOS 9B — el gasto de un activo y su venta se corrigen desde el activo.
      alAbrirActivo: apartados.puedeVerActivos(contexto.effectivePermissions) ? _abrirActivo : null,
      // COMPRAS 10A — el egreso de una compra se corrige desde la compra.
      alAbrirCompra: apartados.puedeVerCompras(contexto.effectivePermissions) ? _abrirCompra : null,
      // EVENTUALES 12A — el cobro de un evento se cancela desde el evento.
      alAbrirEvento: apartados.puedeVerEventos(contexto.effectivePermissions)
          ? (id) => context.go('${rutas.direccionDe(apartados.apartadoComercial.ruta, 'eventuales')}/$id')
          : null,
    );
  }

  /// EVENTUALES 12A — los eventos del mes; con un id dentro, uno.
  /// CU-3 · Vigentes, Invitaciones y Terminados. `…/invitaciones/invitar` da de alta;
  /// `…/vigentes/<id>` y `…/terminados/<id>` son la ficha de un proveedor.
  Widget _proveedoresDeCumple(
    String pestanaId,
    String deLaPestana,
    String? abierto,
    String? ligaId,
    CompanyContext contexto,
  ) {
    final repositorio = widget.repositorioDeCumple!;
    final puedeGestionar = apartados.puedeGestionarProveedoresDeCumple(contexto.effectivePermissions);
    final deInvitaciones = rutas.direccionDe(apartados.apartadoProveedores.ruta, 'invitaciones');

    if (pestanaId == 'invitaciones' && abierto == 'invitar' && puedeGestionar) {
      return InvitarProveedorScreen(
        key: ValueKey('invitar-${contexto.companyId}'),
        repositorio: repositorio,
        empresaId: contexto.companyId,
        alTerminar: (correo, {required correoSalio}) {
          if (correoSalio) {
            RisegFeedback.showSuccess(context, 'Se mandó la invitación a $correo.');
          } else {
            RisegFeedback.showError(
              context,
              'La invitación quedó lista, pero el correo no salió. Usa «Reenviar» en un momento.',
            );
          }
          context.go(deInvitaciones);
        },
        alCancelar: () => context.go(deInvitaciones),
      );
    }

    if (pestanaId != 'invitaciones' && ligaId != null) {
      return FichaDeProveedorScreen(
        key: ValueKey('ficha-$ligaId'),
        repositorio: repositorio,
        empresaId: contexto.companyId,
        ligaId: ligaId,
        puedeGestionar: puedeGestionar,
        puedeMandarAFirmar: apartados.puedeMandarContratosAFirmar(contexto.effectivePermissions),
        puedeEditarFechas: apartados.puedeEditarFechasDeCumple(contexto.effectivePermissions),
        guardia: widget.guardia,
        alVolver: () => context.go(deLaPestana),
        alConocerElNombre: (nombre) => _conocerElNombre(ligaId, nombre),
      );
    }

    return ProveedoresCumpleScreen(
      key: ValueKey('proveedores-$pestanaId-${contexto.companyId}'),
      repositorio: repositorio,
      empresaId: contexto.companyId,
      vista: switch (pestanaId) {
        'invitaciones' => VistaDeProveedores.invitaciones,
        'terminados' => VistaDeProveedores.terminados,
        _ => VistaDeProveedores.vigentes,
      },
      puedeGestionar: puedeGestionar,
      alInvitar: () => context.go('$deInvitaciones/invitar'),
      alAbrir: (id) => context.go('$deLaPestana/$id'),
    );
  }

  Widget _eventos(String deLaPestana, String? eventoId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final repositorio = widget.repositorioDeEventos!;
    final pueden = apartados.loQuePuedeConLosEventos(permisos);

    if (eventoId == null) {
      return EventosWebScreen(
        abrirAlEntrar: _pideAlta,
        repositorio: repositorio,
        empresaId: contexto.companyId,
        permisos: pueden,
        guardia: widget.guardia,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return EventoWebScreen(
      key: ValueKey(eventoId),
      repositorio: repositorio,
      empresaId: contexto.companyId,
      eventoId: eventoId,
      permisos: pueden,
      guardia: widget.guardia,
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alAbrirMovimiento: apartados.puedeVerCuentasPorCobrar(permisos)
          ? (m, {required egreso}) => context.go(_enFinanzas('${egreso ? 'egresos' : 'ingresos'}/${m.id}'))
          : null,
    );
  }

  String _enDescuentos(String id) =>
      '${rutas.direccionDe(apartados.apartadoPersonal.ruta, 'descuentos')}/$id';

  /// NÓMINA 8D — Descuentos; con un id dentro, uno.
  Widget _descuentos(String deLaPestana, String? descuentoId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final repositorio = widget.repositorioDePersonal.descuentos;
    final pueden = apartados.loQuePuedeConLosDescuentos(permisos);

    if (descuentoId == null) {
      return DescuentosWebScreen(
        repositorio: repositorio,
        empresaId: contexto.companyId,
        permisos: pueden,
        guardia: widget.guardia,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return DescuentoWebScreen(
      key: ValueKey(descuentoId),
      repositorio: repositorio,
      empresaId: contexto.companyId,
      descuentoId: descuentoId,
      permisos: pueden,
      guardia: widget.guardia,
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alVerExpediente: apartados.puedeVerExpedientes(permisos)
          ? (id) => context.go('${rutas.direccionDe(apartados.apartadoPersonal.ruta, 'empleados')}/$id')
          : null,
      alAbrirEgreso: apartados.puedeVerCuentasPorCobrar(permisos)
          ? (id) => context.go(_enFinanzas('egresos/$id'))
          : null,
      alAbrirIngreso: apartados.puedeVerCuentasPorCobrar(permisos)
          ? (id) => context.go(_enFinanzas('ingresos/$id'))
          : null,
    );
  }

  String _enComprasInventario(String pestana, String id) =>
      '${rutas.direccionDe(apartados.apartadoComprasInventario.ruta, pestana)}/$id';

  void _abrirCompra(String id) => context.go(_enComprasInventario('compras', id));

  void _abrirArticulo(String id) => context.go(_enComprasInventario('articulos', id));

  /// COMPRAS E INVENTARIO 10A — los artículos; con un id dentro, uno.
  Widget _articulos(String deLaPestana, String? articuloId, CompanyContext contexto, {bool conteo = false}) {
    final permisos = contexto.effectivePermissions;
    final repositorio = widget.repositorioDeCompras!;
    final pueden = apartados.loQuePuedeConElInventario(permisos);
    final compras = apartados.loQuePuedeConLasCompras(permisos);
    final abrirCompra = apartados.puedeVerCompras(permisos) ? _abrirCompra : null;

    if (articuloId == null) {
      return ArticulosWebScreen(
        repositorio: repositorio,
        empresaId: contexto.companyId,
        permisos: pueden,
        permisosDeCompras: compras,
        guardia: widget.guardia,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
        alAbrirCompra: abrirCompra,
        alAbrirConteo: (id) => context.go('$deLaPestana/$id/conteo'),
      );
    }

    // 10C · `…/articulos/<id>/conteo`: el conteo físico de una bodega.
    if (conteo) {
      return ConteoWebScreen(
        key: ValueKey('conteo-$articuloId'),
        repositorio: repositorio,
        empresaId: contexto.companyId,
        conteoId: articuloId,
        permisos: pueden,
        guardia: widget.guardia,
        alVolver: () => context.go(deLaPestana),
      );
    }

    return ArticuloWebScreen(
      key: ValueKey(articuloId),
      repositorio: repositorio,
      empresaId: contexto.companyId,
      articuloId: articuloId,
      permisos: pueden,
      permisosDeCompras: compras,
      guardia: widget.guardia,
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alAbrirCompra: abrirCompra,
    );
  }

  /// COMPRAS E INVENTARIO 10A — las compras; con un id dentro, una.
  Widget _compras(String deLaPestana, String? compraId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final repositorio = widget.repositorioDeCompras!;
    final pueden = apartados.loQuePuedeConLasCompras(permisos);

    if (compraId == null) {
      return ComprasWebScreen(
        abrirAlEntrar: _pideAlta,
        repositorio: repositorio,
        empresaId: contexto.companyId,
        permisos: pueden,
        guardia: widget.guardia,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return CompraWebScreen(
      key: ValueKey(compraId),
      repositorio: repositorio,
      empresaId: contexto.companyId,
      compraId: compraId,
      permisos: pueden,
      guardia: widget.guardia,
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alAbrirArticulo: apartados.puedeVerInventario(permisos) ? _abrirArticulo : null,
      alAbrirActivo: apartados.puedeVerActivos(permisos) && widget.repositorioDeActivos != null ? _abrirActivo : null,
      alAbrirEgreso: apartados.puedeVerCuentasPorCobrar(permisos) ? (id) => context.go(_enFinanzas('egresos/$id')) : null,
    );
  }

  /// COMPRAS E INVENTARIO 10B — las entregas; con un id dentro, una.
  Widget _entregas(String deLaPestana, String? entregaId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final repositorio = widget.repositorioDeCompras!;
    final pueden = apartados.loQuePuedeConElInventario(permisos);

    if (entregaId == null) {
      return EntregasWebScreen(
        repositorio: repositorio,
        empresaId: contexto.companyId,
        permisos: pueden,
        guardia: widget.guardia,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return EntregaWebScreen(
      key: ValueKey(entregaId),
      repositorio: repositorio,
      empresaId: contexto.companyId,
      entregaId: entregaId,
      permisos: pueden,
      guardia: widget.guardia,
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alAbrirOtra: (id) => context.go('$deLaPestana/$id'),
      alAbrirArticulo: apartados.puedeVerInventario(permisos) ? _abrirArticulo : null,
      alAbrirActivo: apartados.puedeVerActivos(permisos) && widget.repositorioDeActivos != null ? _abrirActivo : null,
    );
  }

  /// ACTIVOS 9A — la lista; con un id dentro, uno.
  Widget _activos(String deLaPestana, String? activoId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final repositorio = widget.repositorioDeActivos!;
    final pueden = apartados.loQuePuedeConLosActivos(permisos);

    if (activoId == null) {
      return ActivosWebScreen(
        repositorio: repositorio,
        empresaId: contexto.companyId,
        permisos: pueden,
        guardia: widget.guardia,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return ActivoWebScreen(
      key: ValueKey(activoId),
      repositorio: repositorio,
      empresaId: contexto.companyId,
      activoId: activoId,
      permisos: pueden,
      guardia: widget.guardia,
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alVerExpediente: apartados.puedeVerExpedientes(permisos)
          ? (id) => context.go('${rutas.direccionDe(apartados.apartadoPersonal.ruta, 'empleados')}/$id')
          : null,
    );
  }

  String _enTiemposExtra(String id) =>
      '${rutas.direccionDe(apartados.apartadoPersonal.ruta, 'tiempos-extra')}/$id';

  /// PERSONAL 7C — Tiempos extra; con un id dentro, uno.
  Widget _tiemposExtra(String deLaPestana, String? tiempoExtraId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final repositorio = widget.repositorioDePersonal.tiemposExtra;
    final pueden = apartados.loQuePuedeConLosTiemposExtra(permisos);

    if (tiempoExtraId == null) {
      return TiemposExtraWebScreen(
        repositorio: repositorio,
        empresaId: contexto.companyId,
        permisos: pueden,
        guardia: widget.guardia,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return TiempoExtraWebScreen(
      key: ValueKey(tiempoExtraId),
      repositorio: repositorio,
      empresaId: contexto.companyId,
      tiempoExtraId: tiempoExtraId,
      permisos: pueden,
      guardia: widget.guardia,
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alAbrirEgreso: apartados.puedeVerCuentasPorCobrar(permisos)
          ? (id) => context.go(_enFinanzas('egresos/$id'))
          : null,
    );
  }

  /// PERSONAL 6 — Empleados y Bajas; con un id dentro, el expediente de esa persona.
  Widget _personal(
    String pestanaId,
    String deLaPestana,
    String? empleadoId,
    CompanyContext contexto,
  ) {
    final enBajas = pestanaId == 'bajas';
    final captura = apartados.loQuePuedeCapturar(contexto.effectivePermissions);

    if (empleadoId != null) {
      final alta = _altaReciente;

      return ExpedienteWebScreen(
        key: ValueKey('expediente-$empleadoId'),
        repositorio: widget.repositorioDePersonal,
        empresaId: contexto.companyId,
        empleadoId: empleadoId,
        permisos: apartados.loQueVeDelExpediente(contexto.effectivePermissions),
        volverA: enBajas ? 'Bajas' : 'Empleados',
        alVolver: () => context.go(deLaPestana),
        alConocerElNombre: _conocerElNombre,
        alAbrirTiempoExtra: (id) => context.go(_enTiemposExtra(id)),
        captura: captura,
        guardia: widget.guardia,
        cambiaSueldo: apartados.puedeCambiarSueldo(contexto.effectivePermissions),
        // NÓMINA 8D — al dar de baja, lo que debe: sólo si puede verlo.
        veDescuentos: apartados.puedeVerDescuentos(contexto.effectivePermissions),
        // ACTIVOS 9C — al dar de baja, lo que tiene a cargo: sólo si puede moverlo.
        bienesEnLaBaja: apartados.bienesEnLaBaja(contexto.effectivePermissions),
        // COMPRAS E INVENTARIO 10B — y su uniforme: sólo si puede recibirlo.
        uniformeEnLaBaja: apartados.uniformeEnLaBaja(contexto.effectivePermissions),
        recienDadoDeAlta: alta != null && alta.empleadoId == empleadoId ? alta : null,
      );
    }

    if (enBajas) {
      return BajasWebScreen(
        repositorio: widget.repositorioDePersonal,
        empresaId: contexto.companyId,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return EmpleadosWebScreen(
      abrirAlEntrar: _pideAlta,
      repositorio: widget.repositorioDePersonal,
      empresaId: contexto.companyId,
      alAbrir: (id) => context.go('$deLaPestana/$id'),
      alVerBajas: () =>
          context.go(rutas.direccionDe(apartados.apartadoPersonal.ruta, 'bajas')),
      captura: captura,
      guardia: widget.guardia,
      alDarDeAlta: (hecha) {
        _altaReciente = hecha;
        context.go('$deLaPestana/${hecha.empleadoId}');
      },
    );
  }

  /// FINANZAS 2 — las deudas, y `…/deudas-y-credito/<id>` una.
  Widget _deudas(String deLaPestana, String? deudaId, CompanyContext contexto) {
    final permisos = apartados.loQuePuedeConLasDeudas(contexto.effectivePermissions);

    if (deudaId == null) {
      return DeudasWebScreen(
        repositorio: widget.repositorioDeFinanzas,
        empresaId: contexto.companyId,
        permisos: permisos,
        guardia: widget.guardia,
        alAbrir: (id) => context.go('$deLaPestana/$id'),
      );
    }

    return DeudaWebScreen(
      key: ValueKey(deudaId),
      repositorio: widget.repositorioDeFinanzas,
      empresaId: contexto.companyId,
      deudaId: deudaId,
      permisos: permisos,
      guardia: widget.guardia,
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alAbrirMovimiento: (id) => context.go(_enFinanzas('egresos/$id')),
    );
  }

  Widget _bancosYEfectivo(String deLaPestana, String? cuentaId, CompanyContext contexto) {
    final permisos = contexto.effectivePermissions;
    final pueden = apartados.loQuePuedeConLasCuentas(permisos);

    if (cuentaId == null) {
      return BancosYEfectivoWebScreen(
        repositorio: widget.repositorioDeFinanzas,
        empresaId: contexto.companyId,
        permisos: pueden,
        guardia: widget.guardia,
        alAbrirCuenta: (id) => context.go('$deLaPestana/$id'),
        alVerCuentasBancarias: apartados.puedeVerCuentasBancarias(permisos)
            ? () => context.go(
                rutas.direccionDe(apartados.apartadoOrganizacion.ruta, 'cuentas'),
              )
            : null,
      );
    }

    final hoy = DiaDeNegocio.hoy();

    return CuentaFinancieraWebScreen(
      key: ValueKey(cuentaId),
      repositorio: widget.repositorioDeFinanzas,
      empresaId: contexto.companyId,
      cuentaId: cuentaId,
      // UNA CUENTA SE VE POR MES: «todos» no existe aquí, y cae en éste.
      mes:
          mesDeLaDireccion(
            GoRouterState.of(context).uri.queryParameters['mes'],
            hoy: hoy,
          ) ??
          DiaDeNegocio(hoy.anio, hoy.mes, 1),
      puedeTransferir: pueden.transferir,
      guardia: widget.guardia,
      alCambiarMes: (mes) => context.go(
        _enFinanzas('bancos-y-efectivo/$cuentaId', {'mes': mesEnLaDireccion(mes)}),
      ),
      alVolver: () => context.go(deLaPestana),
      alConocerElNombre: _conocerElNombre,
      alAbrirMovimiento: (linea) => context.go(
        _enFinanzas(
          '${switch (linea.origen) {
            OrigenDeLinea.pago => 'pagos',
            OrigenDeLinea.egreso => 'egresos',
            OrigenDeLinea.ingreso || OrigenDeLinea.transferencia => 'ingresos',
            // FINANZAS 2 — el dinero de un préstamo: se abre la deuda.
            OrigenDeLinea.deuda => 'deudas-y-credito',
          }}/${linea.origenId}',
        ),
      ),
    );
  }

  /// La dirección de un reporte de 13C con su periodo y su filtro.
  String _conConsulta(String deLaPestana, Map<String, String> consulta) =>
      Uri(path: deLaPestana, queryParameters: consulta.isEmpty ? null : consulta).toString();

  void _abrirPersona(String id) => context.go('${rutas.direccionDe(apartados.apartadoPersonal.ruta, 'empleados')}/$id');

  Widget _reportePersonal(String deLaPestana, CompanyContext contexto) => ReportePersonalWebScreen(
    repositorio: widget.repositorioDeReportes,
    empresaId: contexto.companyId,
    pedido: PedidoDeReporte.deDireccion(GoRouterState.of(context).uri.queryParameters, 'area'),
    alCambiar: (p) => context.go(_conConsulta(deLaPestana, p.enDireccion('area'))),
    // EL REPORTE YA PIDIÓ VER PERSONAL: el expediente se puede abrir.
    alAbrirPersona: _abrirPersona,
    alAbrirNomina: _siVeNominas(contexto),
  );

  Widget _reporteOperacion(String deLaPestana, CompanyContext contexto) => ReporteOperacionWebScreen(
    repositorio: widget.repositorioDeReportes,
    empresaId: contexto.companyId,
    periodo: PeriodoPedido.deDireccion(GoRouterState.of(context).uri.queryParameters),
    alCambiarPeriodo: (p) => context.go(_conConsulta(deLaPestana, p.enDireccion)),
    alAbrirEvento: _siVeEventos(contexto),
  );

  Widget _reportePatrimonio(String deLaPestana, CompanyContext contexto) => ReportePatrimonioWebScreen(
    repositorio: widget.repositorioDeReportes,
    empresaId: contexto.companyId,
    pedido: PedidoDeReporte.deDireccion(GoRouterState.of(context).uri.queryParameters, 'servicio'),
    alCambiar: (p) => context.go(_conConsulta(deLaPestana, p.enDireccion('servicio'))),
    alAbrirPersona: _abrirPersona,
  );

  Widget _reporteGeneral(String deLaPestana, CompanyContext contexto) {
    final comercial = apartados.puedeVerComercial(contexto.effectivePermissions);

    return ReporteGeneralWebScreen(
      repositorio: widget.repositorioDeReportes,
      empresaId: contexto.companyId,
      periodo: PeriodoPedido.deDireccion(GoRouterState.of(context).uri.queryParameters),
      alCambiarPeriodo: (p) => context.go(
        Uri(path: deLaPestana, queryParameters: p.enDireccion.isEmpty ? null : p.enDireccion).toString(),
      ),
      // LA CARTERA es la vista de al lado: el General ya pidió los mismos permisos.
      alVerCartera: () => context.go(
        Uri(
          path: rutas.direccionDe(apartados.apartadoReportes.ruta, 'finanzas'),
          queryParameters: {'ver': ReporteDeCobranza.cartera.codigo},
        ).toString(),
      ),
      // LAS PLAZAS se ven en los servicios, que son de Comercial.
      alVerPlazas: comercial ? () => _ir(apartados.apartadoComercial, 'servicios') : null,
    );
  }

  Widget _reportes(String deLaPestana, CompanyContext contexto) {
    final veComercial = apartados.puedeVerComercial(contexto.effectivePermissions);

    return ReportesWebScreen(
      repositorio: widget.repositorioDeReportes,
      cuentas: widget.repositorioDeCuentasPorCobrar,
      clientes: veComercial ? widget.repositorioDeClientes : null,
      empresaId: contexto.companyId,
      vista: VistaDeReporte.deDireccion(
        GoRouterState.of(context).uri.queryParameters,
        hoy: DiaDeNegocio.hoy(),
      ),
      alCambiarVista: (v) => context.go(
        Uri(path: deLaPestana, queryParameters: v.enDireccion).toString(),
      ),
      alAbrirCuenta: (id) => context.go(_enFinanzas('cuentas-por-cobrar/$id')),
      alVerCuentasDe: (clienteId) => context.go(
        _enFinanzas('cuentas-por-cobrar', VistaDeCuentas(clienteId: clienteId).enDireccion),
      ),
      alVerLaAgenda: veComercial
          ? (mes) => context.go(_direccionDeLaAgenda(VistaDeAgenda(mes: mes)))
          : null,
    );
  }

  String _enFinanzas(String donde, [Map<String, String>? filtros]) => Uri(
    path: rutas.direccionDe(apartados.apartadoFinanzas.ruta, donde),
    queryParameters: filtros,
  ).toString();

  /// «$33,930.00», y una por moneda si debe en varias. Nulo es que no se pudo leer.
  Future<String?> _cuantoDebe(String empresaId, String clienteId) async {
    final cartera = await widget.repositorioDeCuentasPorCobrar.cartera(
      empresaId: empresaId,
      clienteId: clienteId,
    );

    return cartera.when(
      ok: (monedas) {
        final debe = [
          for (final c in monedas)
            if (c.total.menores > 0) importeEnPantalla(c.total.menores, c.moneda),
        ];

        return debe.isEmpty ? 'Nada' : debe.join(' · ');
      },
      failure: (_) => null,
    );
  }

  String _direccionDeLaAgenda(VistaDeAgenda vista) => Uri(
    path: rutas.direccionDe(apartados.apartadoFinanzas.ruta, 'agenda'),
    queryParameters: vista.enDireccion,
  ).toString();

  /// Los que le faltan a un cliente o a un servicio, desde su expediente (D-94).
  void _verPendientes({String? clienteId, String? servicioId}) {
    final hoy = DiaDeNegocio.hoy();

    context.go(
      _direccionDeLaAgenda(
        VistaDeAgenda(
          mes: DiaDeNegocio(hoy.anio, hoy.mes, 1),
          deCualquierMes: true,
          clienteId: clienteId,
          servicioId: servicioId,
        ),
      ),
    );
  }

  /// Nulo es «no se pudo contar», y entonces el expediente calla.
  Future<int?> _cuantosFaltan({String? clienteId, String? servicioId}) async {
    final empresa = widget.gestorDeCompany.estado;
    if (empresa is! CompanyActiva) return null;

    final cuantos = await widget.repositorioDeDocumentos.pendientes(
      empresaId: empresa.contexto.companyId,
      clienteId: clienteId,
      servicioId: servicioId,
    );

    return cuantos.when(ok: (n) => n, failure: (_) => null);
  }

  Future<void> _reintentarEmpresa() async {
    setState(() {});
    await widget.gestorDeCompany.resolver();
  }

  @override
  Widget build(BuildContext context) => switch (widget.gestorDeSesion.estado) {
    // Todavía se está leyendo la credencial guardada. **No es «no hay sesión»**:
    // mostrar el login aquí haría parpadear la pantalla de entrada a quien tenía la
    // sesión abierta, y es exactamente lo que `AutenticacionSinResolver` evita.
    AutenticacionSinResolver() => const _Esperando(),

    NoAutenticado() => LoginWebScreen(
      gestor: widget.gestorDeSesion,
      alEntrar: () => _preguntarProducto = true,
    ),

    // Hay una credencial guardada y el servidor no contestó NI UNA VEZ. Pedir la
    // contraseña sería inútil —el login también fallaría— y además haría pensar que
    // la sesión expiró, cuando lo que no hay es servidor.
    SesionRemotaSinConfirmar(:final motivo) => _Mensaje(
      titulo: 'No se pudo comprobar tu sesión',
      cuerpo: MensajesHumanos.deSesion(motivo),
      accion: 'Volver a intentar',
      alPulsar: () => widget.gestorDeSesion.restaurar(),
      alCerrarSesion: _cerrarSesion,
    ),

    Autenticado() => _conSesion(),
  };

  Widget _conSesion() {
    final estado = widget.gestorDeCompany.estado;

    switch (estado) {
      case CompanySinResolver():
        _pedirEmpresaSiHaceFalta();
        return const _Esperando();

      case SinAccesoACompanies():
        // NO ES UN FALLO Y EL MENSAJE NO DEBE SONAR A UNO. El caso normal es el
        // primer día: la cuenta existe y todavía nadie le dio acceso a una empresa.
        // Un Owner que nombró Maestro a otra persona llega aquí siempre, porque ser
        // Owner no concede acceso a datos.
        //
        // E3 AÑADIÓ UNA SALIDA, Y SÓLO PARA QUIEN PUEDE USARLA. Una Organization
        // recién vendida no tiene ninguna empresa, y hasta E3 esto era un callejón
        // sin salida: la pantalla que sabe crearlas vive dentro del marco, detrás de
        // un contexto de empresa que todavía no existe. Quien tiene autoridad para
        // crear la primera la crea aquí; **para todos los demás, este mensaje sigue
        // siendo exactamente el de antes**.
        _pedirDondeCrearSiHaceFalta();

        return switch (_dondeCrear) {
          // Se está preguntando. No se enseña el mensaje todavía: para un Owner sería
          // decirle «nadie te ha dado acceso» y desdecirse medio segundo después.
          null || _Buscando() => const _Esperando(),

          _SePuedeCrear(:final organizaciones) => PrimeraEmpresaScreen(
            repositorio: widget.repositorioDeEmpresas,
            organizaciones: organizaciones,
            alCreada: _trasCrearLaPrimera,
            alCerrarSesion: _cerrarSesion,
            // EL NOMBRE PARA EL SALUDO, y puede venir vacío: una sesión restaurada por
            // `/auth/refresh` no trae `displayName`, y entonces no hay saludo.
            usuario: _nombreDeLaSesion(),
          ),

          _SinAutoridad() => _Mensaje(
            // SIRVE PARA DOS CASOS y tiene que ser verdad en los dos: a quien nadie ha
            // invitado todavía, y a quien le acaban de quitar el acceso.
            titulo: 'No tienes acceso a ninguna empresa',
            cuerpo:
                'Tu cuenta sigue lista. Para entrar, pide a quien administra tu empresa '
                'que te invite.',
            alCerrarSesion: _cerrarSesion,
          ),

          // UN BACHE DE RED NO DICE «no puedes». Mismo mensaje, más la salida que sí
          // arregla un fallo de red: volver a preguntar.
          _NoSePudoPreguntar() => _Mensaje(
            titulo: 'No tienes acceso a ninguna empresa',
            cuerpo:
                'Tu cuenta sigue lista. Para entrar, pide a quien administra tu empresa '
                'que te invite.\n\n'
                'Tampoco se pudo comprobar si tú puedes crear una: si acabas de '
                'contratar, vuelve a intentarlo.',
            accion: 'Volver a intentar',
            alPulsar: _reintentarDondeCrear,
            alCerrarSesion: _cerrarSesion,
          ),
        };

      case SeleccionDeCompanyRequerida(:final disponibles, :final recordada):

        return SelectorDeEmpresaScreen(
          gestor: widget.gestorDeCompany,
          disponibles: disponibles,
          logotipos: _logotipos,
          // LA RECORDADA SE MARCA, NO DECIDE. El gestor ya no entra solo con varias
          // empresas: aquí sólo sirve para la insignia «Última vez» y para que esa
          // tarjeta salga primera.
          recordada: recordada,
          // EL NOMBRE PARA EL SALUDO, y puede venir vacío: una sesión restaurada por
          // `/auth/refresh` no trae `displayName`, y entonces no hay saludo.
          usuario: _nombreDeLaSesion(),
          alCerrarSesion: _cerrarSesion,
        );

      case CompanyActiva(:final contexto):
        return _conMarco(contexto);

      case CompanyNoResuelta(:final motivo):
        return _Mensaje(
          titulo: 'No se pudo abrir tu empresa',
          cuerpo: MensajesHumanos.deEmpresa(motivo),
          accion: 'Volver a intentar',
          alPulsar: _reintentarEmpresa,
          alCerrarSesion: _cerrarSesion,
        );
    }
  }
}

/// La espera del arranque.
///
/// **Sin texto.** Dura lo que tarda leer el almacenamiento local y, si hay sesión,
/// una llamada al servidor. Un «Cargando…» que aparece y desaparece en 200 ms se
/// lee como un parpadeo; el logotipo quieto, no.
/// «No se pudo preguntar por el logotipo», que **no** es «no tiene logotipo».
///
/// Existe para que la caché de logotipos pueda distinguir las dos cosas: la ausencia se
/// recuerda, el fallo no. Nunca llega a ninguna pantalla —la caché lo atrapa y enseña
/// las iniciales—, así que lleva el fallo dentro sólo para que una traza futura pueda
/// decir qué pasó.
class _NoSePudoLeerElLogotipo implements Exception {
  const _NoSePudoLeerElLogotipo(this.fallo);

  final Failure fallo;

  @override
  String toString() => 'No se pudo leer el logotipo: $fallo';
}

/// E3 · Qué se le puede ofrecer a quien **no tiene ninguna empresa**.
///
/// Cuatro estados y no un par de banderas, porque las cuatro respuestas son
/// distintas y «no sé todavía» no se puede confundir con «no puedes»:
///
///  · [_Buscando] — se está preguntando. No se enseña nada que pueda desdecirse;
///  · [_SinAutoridad] — pertenece a cero organizaciones, o a ninguna donde pueda
///    crear. **Es el caso normal** y el mensaje de siempre es la respuesta correcta;
///  · [_SePuedeCrear] — hay dónde, y entonces aparece la pantalla de E3;
///  · [_NoSePudoPreguntar] — una lectura falló. El mensaje de siempre **más** un
///    reintento, nunca un «no tienes autoridad» que sería mentira.
sealed class _DondeCrear {
  const _DondeCrear();
}

final class _Buscando extends _DondeCrear {
  const _Buscando();
}

final class _SinAutoridad extends _DondeCrear {
  const _SinAutoridad();
}

final class _SePuedeCrear extends _DondeCrear {
  const _SePuedeCrear(this.organizaciones);

  /// Nunca vacía: con cero, el estado es [_SinAutoridad].
  final List<OrganizacionPropia> organizaciones;
}

final class _NoSePudoPreguntar extends _DondeCrear {
  const _NoSePudoPreguntar();
}

class _Esperando extends StatelessWidget {
  const _Esperando();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: MarcaSeventra.fondo,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LogotipoSeventra(),
          SizedBox(height: 26),
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: MarcaSeventra.verde,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Una pantalla de un solo mensaje, con una acción opcional y **siempre** la salida.
///
/// LA SALIDA NO ES OPCIONAL, y es la lección de las tres situaciones que la usan:
/// en las tres, quien lo lee puede haber entrado con la cuenta equivocada, y sin un
/// «salir» se queda encerrado mirando un aviso que no le toca a él resolver.
class _Mensaje extends StatelessWidget {
  const _Mensaje({
    required this.titulo,
    required this.cuerpo,
    required this.alCerrarSesion,
    this.accion,
    this.alPulsar,
  });

  final String titulo;
  final String cuerpo;
  final Future<void> Function() alCerrarSesion;
  final String? accion;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) => Scaffold(
    // El mismo azul que el inicio de sesión: se llega aquí justo después de él.
    body: FondoAzulSeventra(
      child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(
                child: LogotipoProducto(ancho: 220, sobreFondoOscuro: true),
              ),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: MarcaSeventra.borde),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        color: MarcaSeventra.tinta,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      cuerpo,
                      style: const TextStyle(
                        color: MarcaSeventra.suave,
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                    if (accion != null && alPulsar != null) ...[
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 44,
                        child: FilledButton(
                          onPressed: alPulsar,
                          style: FilledButton.styleFrom(
                            backgroundColor: context.colors.accent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(accion!),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: TextButton(
                  onPressed: alCerrarSesion,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('Cerrar sesión'),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    ),
  );
}

// ===========================================================================
// Los apartados que todavía no tienen pantalla
// ===========================================================================

/// El aviso de algo que está en el menú y aún no se mudó.
///
/// Sirve para **un apartado y para una pestaña**: «Personal — Próximamente» y
/// «Puestos — Próximamente» dicen lo mismo, y el título es el de lo que se abrió, no
/// el de su contenedor.
///
/// **NO ES UN ERROR Y NO SE DISCULPA DE MÁS.** Un «no disponible» a secas deja a
/// alguien pensando que compró algo que no funciona.
///
/// ⚠️ **SE LLAMABA `_Proximamente` Y NOMBRABA LA APLICACIÓN DE ESCRITORIO:** «Este
/// apartado todavía se usa desde la aplicación de escritorio. Lo estamos trayendo a
/// la web módulo por módulo». Ese texto es interno —tiene sentido para RISEG, que es
/// cliente piloto y sí tiene escritorio, y ninguno para un cliente nuevo— y el dueño
/// lo vio probando con una cuenta de usuario.
///
/// Los APARTADOS sin mudar ya no llegan aquí: desde el 21 de octubre de 2026 no
/// aparecen en el menú. Esto queda para las PESTAÑAS, que sí se van a mudar a medias
/// —un módulo llega pantalla por pantalla— y entonces este aviso **lo lee un
/// cliente**. Por eso ya no nombra ningún producto que él no tenga.
class _TodaviaNoEstaEnLaWeb extends StatelessWidget {
  const _TodaviaNoEstaEnLaWeb({
    required this.titulo,
    required this.icono,
    required this.esPestana,
  });

  final String titulo;
  final IconData icono;

  /// ¿Lo que se abrió es una **pestaña** o un **apartado**?
  ///
  /// Sólo cambia una palabra —«Esta sección» frente a «Este apartado»— y por eso es
  /// fácil no darle importancia. Pero decirle «apartado» a una pestaña de Organización
  /// es llamarle a la parte como al todo, y quien lee se pregunta si lo que falta es
  /// Puestos o es Organización entera.
  final bool esPestana;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surface,
      body: Center(
        child: ConstrainedBox(
          // ANCHO ACOTADO: un párrafo que cruza una pantalla de 27 pulgadas no se
          // lee, se barre.
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icono, size: 48, color: colors.textMuted),
                const SizedBox(height: AppSpacing.md),
                Text(
                  titulo,
                  style: AppTypography.heading2,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                const RisegStatusBadge(
                  label: 'Próximamente',
                  tone: RisegStatusTone.neutral,
                  icon: Icons.schedule_outlined,
                ),
                const SizedBox(height: AppSpacing.md),
                // SIN NOMBRAR NINGÚN OTRO PRODUCTO. Lo que una persona puede hacer
                // con esta información es saber que llegará y que no tiene que
                // pedirlo; decirle dónde está hoy sólo sirve si tiene el escritorio,
                // y un cliente nuevo no lo tiene.
                Text(
                  // SIN PRONOMBRE EN LA SEGUNDA FRASE: «la» concuerda con «sección» y
                  // choca con «apartado». Un texto que cambia de género a mitad es
                  // justo lo que la 0051 vino a corregir en la siembra.
                  '${esPestana ? 'Esta sección' : 'Este apartado'} todavía no está '
                  'disponible aquí. Se está habilitando por partes, y cuando llegue '
                  'aparecerá sin que tengas que hacer nada.',
                  style: AppTypography.body.copyWith(color: colors.textMuted),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Una pestaña declarada como mudada **sin pantalla asignada**.
///
/// Es un error de programación, no un estado del sistema, y por eso no usa el aviso
/// amable: parecería una decisión. Dice que es nuestro para que nadie lo busque en lo
/// que hizo.
class _FaltaConectar extends StatelessWidget {
  const _FaltaConectar({required this.pestana});

  final apartados.PestanaDeApartado pestana;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surface,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.bug_report_outlined, size: 48, color: colors.warning),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Falta conectar «${pestana.nombre}»',
                  style: AppTypography.heading2,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Esta pestaña está marcada como mudada pero no tiene pantalla '
                  'asignada. Es un error nuestro, no algo que hayas hecho.',
                  style: AppTypography.body.copyWith(color: colors.textMuted),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

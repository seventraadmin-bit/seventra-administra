import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

import 'app/shell/router_web.dart';
import 'app/theme/app_theme.dart';
import 'app/theme/modo_de_tema_web.dart';
import 'core/api/api_client.dart';
import 'core/api/api_client_autenticado.dart';
import 'core/auth/almacen_sesion_remota_web.dart';
import 'core/auth/auth_api.dart';
import 'core/auth/etiqueta_de_equipo.dart';
import 'core/navegador/navegador.dart';
import 'core/auth/gestor_de_sesion.dart';
import 'core/company/almacen_company_recordada.dart';
import 'core/company/company_api.dart';
import 'core/company/company_remota.dart';
import 'core/company/gestor_de_company.dart';
import 'core/company/vigilante_de_contexto.dart';
import 'core/config/api_config.dart';
import 'core/error/mensajes_humanos.dart';
import 'core/error/result.dart';
import 'core/logging/app_logger.dart';
import 'core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'features/comercial/web/datos/clientes_repositorio_http.dart';
import 'features/comercial/web/datos/cobro_repositorio_http.dart';
import 'features/comercial/web/datos/contratos_repositorio_http.dart';
import 'features/comercial/web/datos/condiciones_repositorio_http.dart';
import 'features/comercial/web/datos/servicios_repositorio_http.dart';
import 'features/finanzas/web/datos/complementos_repositorio_http.dart';
import 'features/finanzas/web/datos/cuentas_por_cobrar_repositorio_http.dart';
import 'features/avisos/web/presentation/campana_de_avisos.dart';
import 'features/finanzas/web/datos/pagos_repositorio_http.dart';
import 'features/finanzas/web/datos/documentos_repositorio_http.dart';
import 'features/finanzas/web/datos/festivos_repositorio_http.dart';
import 'features/finanzas/web/datos/finanzas_repositorio_http.dart';
import 'features/finanzas/web/datos/reportes_repositorio_http.dart';
import 'features/activos/web/datos/activos_repositorio_http.dart';
import 'features/compras_inventario/web/datos/compras_inventario_repositorio_http.dart';
import 'features/eventuales/web/datos/eventuales_repositorio_http.dart';
import 'features/cumple/web/datos/cumple_repositorio_http.dart';
import 'features/cumple/web/datos/firma_publica_repositorio.dart';
import 'features/cumple/web/presentation/firmar_screen.dart';
import 'features/personal/web/datos/empleados_repositorio_http.dart';
import 'features/personal/web/datos/personal_repositorio_http.dart';
import 'features/organizacion/web/datos/areas_repositorio_http.dart';
import 'features/organizacion/web/datos/cuentas_bancarias_repositorio_http.dart';
import 'features/organizacion/web/datos/empresas_repositorio_http.dart';
import 'features/organizacion/web/datos/expedientes_repositorio_http.dart';
import 'features/organizacion/web/datos/logotipo_repositorio_http.dart';
import 'features/organizacion/web/datos/puestos_repositorio_http.dart';
import 'features/organizacion/web/datos/sucursales_repositorio_http.dart';
import 'features/usuarios/web/datos/usuarios_repositorio_http.dart';
import 'features/usuarios/web/marca_seventra.dart';
import 'features/usuarios/web/porton_web.dart';
import 'features/usuarios/web/cuenta_publica/cuenta_publica_repositorio.dart';
import 'features/usuarios/web/cuenta_publica/cuenta_publica_screen.dart';
import 'features/usuarios/web/cuenta_publica/enlace_de_cuenta.dart';
import 'features/usuarios/web/mi_cuenta/mi_cuenta_repositorio_http.dart';

/// El arranque de **Administra en el navegador**.
///
/// Se compila con `-t lib/main_web.dart`, y es un punto de entrada SEPARADO de
/// `lib/main.dart` a propósito. La razón es medible: `app/bootstrap.dart` abre Drift,
/// que importa `dart:ffi`, y resuelve rutas de archivos con `dart:io`. Ninguno de los
/// dos existe en el navegador, así que compartir el arranque no es «más limpio»: es
/// imposible.
///
/// **Esta es la composición completa, y no hay Riverpod.** `core/api/api_providers.dart`
/// importa `core/di/providers.dart`, que es el archivo raíz que arrastra medio
/// proyecto —base local incluida—; usarlo aquí traería a la web todo lo que la
/// mudanza todavía no ha movido. Son once objetos en una función, se leen de arriba
/// abajo, y cuando el árbol web crezca lo suficiente para necesitar un contenedor, se
/// pone entonces.
///
/// LO QUE NO SE DESECHA, y conste que es una decisión: los dos gestores viven
/// mientras viva la pestaña, así que no hay `dispose`. En el escritorio el contenedor
/// de Riverpod los suelta porque allí hay pruebas que crean y destruyen contenedores;
/// aquí el único final posible es cerrar la página, y el navegador se lleva todo.
void main() {
  // ANTES DE CUALQUIER PLUGIN. `flutter_secure_storage` y `shared_preferences`
  // hablan por un canal de plataforma, y sin el enlace inicializado la primera
  // llamada falla con un error que no menciona esta línea.
  WidgetsFlutterBinding.ensureInitialized();

  final logger = AppLogger.console();

  _nuncaLaPantallaRoja(logger);

  // LA CONFIGURACIÓN SE RESUELVE ANTES DE `runApp`, y un fallo aquí NO arranca la
  // aplicación de verdad: muestra el motivo y se queda ahí.
  //
  // Es exactamente lo que `ApiConfig` pide en su documentación —«una URL mal
  // configurada tiene que impedir el arranque con un mensaje legible»— y lo que
  // evita el peor caso: una compilación sin `--dart-define` abre, parece funcionar y
  // falla en el login, donde el síntoma no se parece a su causa.
  final configuracion = ApiConfig.resolve();

  switch (configuracion) {
    case Err(:final failure):
      logger.error('La aplicación web no puede arrancar: ${failure.message}');

      runApp(
        _AdministraSinArrancar(
          child: _PantallaDeArranqueFallido(
            // El mensaje del `Failure` nombra el `--dart-define`, que es técnico
            // pero también es exactamente lo que hay que corregir. Así que se
            // muestran los dos: la frase para quien lo lee, y el detalle para quien
            // lo arregla.
            mensaje: MensajesHumanos.deArranque(failure),
            detalle: failure.message,
          ),
        ),
      );

      return;

    case Ok(value: final config):
      logger.info('Administra web contra ${config.baseUrl}');

      // UN SOLO `http.Client` PARA TODA LA APLICACIÓN. En web resuelve a
      // `BrowserClient`, que es quien convierte un fallo de red —o un origen que la
      // API no autoriza— en la `ClientException` que `ApiClient` sí traduce.
      final transporte = http.Client();

      final cliente = ApiClient(
        config: config,
        cliente: transporte,
        logger: logger,
      );

      // ENTRADA Y SEGURIDAD (D-19) · LAS PÁGINAS DE CUENTA DE LOS CORREOS —verificar el
      // correo, contraseña nueva y las tres invitaciones— tampoco tienen sesión. El enlace
      // sale de la barra de direcciones en cuanto se lee: así no se queda en el historial
      // ni en una captura de pantalla.
      if (enlaceDeCuenta(Uri.base) case final enlace?) {
        if (enlace.token.isNotEmpty) reemplazarDireccion(enlace.pagina.ruta);
        runApp(
          CuentaPublicaApp(
            tema: MarcaSeventra.tema(),
            pantalla: CuentaPublicaScreen(
              repositorio: CuentaPublicaRepositorio(cliente, enlace),
              hayEnlace: enlace.token.isNotEmpty,
              alIniciarSesion: () => irA('/'),
            ),
          ),
        );

        return;
      }

      // FIRMA DE CONTRATOS · «#/firmar?t=…» es la página de quien firma, y NO TIENE SESIÓN: no
      // pasa por el portón ni por el router. Va antes de todo lo demás para que quien firma no
      // vea nunca una pantalla de entrada. Usa el cliente desnudo; el enlace viaja en el cuerpo.
      if (enlaceDeFirma(Uri.base.fragment) case final enlace?) {
        runApp(
          FirmaPublicaApp(
            tema: MarcaSeventra.tema(),
            ruta: Uri.base.fragment,
            pantalla: FirmarScreen(
              repositorio: FirmaPublicaRepositorio(cliente, enlace),
              hayEnlace: enlace.isNotEmpty,
            ),
          ),
        );

        return;
      }

      // EL ORDEN DE ESTAS TRES LÍNEAS ES EL ÚNICO POSIBLE, y vale decir por qué:
      // `AuthApi` toma el cliente DESNUDO, porque el decorador autenticado le pide
      // el token al gestor y el gestor llama a `AuthApi`. Si `AuthApi` usara el
      // decorador, pedir un token necesitaría un token.
      // ENTRADA Y SEGURIDAD · LA AUTENTICACIÓN VA CON COOKIES (`withCredentials`), y sólo
      // ella: el equipo recordado es una cookie HttpOnly que el servidor pone en
      // `/api/v1/auth` y que JavaScript no puede leer. El resto de la aplicación sigue sin
      // mandar cookies.
      final clienteDeEntrada = ApiClient(
        config: config,
        cliente: BrowserClient()..withCredentials = true,
        logger: logger,
      );

      final gestorDeSesion = GestorDeSesion(
        api: AuthApi(
          clienteDeEntrada,
          cliente: 'web',
          etiquetaDeEquipo: etiquetaDeEquipo(agenteDeUsuario()),
        ),
        almacen: const AlmacenSesionRemotaWeb(),
        logger: logger,
      );

      final autenticado = ApiClientAutenticado(
        cliente: cliente,
        gestor: gestorDeSesion,
      );

      final gestorDeCompany = GestorDeCompany(
        // ⚠️ EL GESTOR USA EL CLIENTE DESNUDO DE SESIÓN, **no el vigilado**, y el corte
        // es deliberado: el vigilante reacciona a un 403 pidiendo el contexto, así que
        // si el propio `/context` pasara por él, un 403 ahí construiría un bucle. Hoy
        // `/context` no puede responder 403 —sólo exige acceso, porque pedir un permiso
        // para saber qué permisos tienes sería circular—, y aun así el bucle no debe
        // depender de que eso no cambie nunca.
        api: CompanyApi(autenticado),
        // LA EMPRESA RECORDADA VA POR IDENTIDAD: la de esta pestaña, no la del
        // último que entró en el navegador.
        almacen: AlmacenCompanyRecordadaPreferencias(
          identidad: () => gestorDeSesion.identityIdActual,
        ),
        logger: logger,
      );

      // P2 · LO DEMÁS PASA POR EL VIGILANTE. Lo que observa es un 403
      // `permission_missing` o `module_disabled`: los dos significan que la copia del
      // contexto que tiene el navegador discrepa de la base —el servidor autoriza
      // contra ella en cada petición— y que lo que se está pintando ya no vale.
      //
      // Se cablea aquí, en el arranque, porque es el único sitio que conoce a los dos:
      // el cliente y el gestor. Ninguna pantalla se enteró de que esto existe.
      //
      // Y CADA VEZ QUE ALGO SE GUARDA, la campana vuelve a preguntar.
      final avisos = RelecturaDeAvisos();
      final vigilado = VigilanteDeContexto(
        cliente: autenticado,
        alDetectar: gestorDeCompany.avisarDeContextoDesactualizado,
        alGuardar: avisos.vuelveAPreguntar,
      );

      // D-56 · EL GUARDIA DE SALIDA NACE AQUÍ, y antes nacía dentro del portón.
      //
      // Lo movió una dependencia circular: el `onExit` del router tiene que preguntarle
      // si hay trabajo sin guardar, y el router es quien construye el portón. Se rompe
      // donde ya vive la composición —el arranque— y se le pasa a los dos, igual que los
      // siete repositorios. **Es uno por sesión**: dos guardias serían dos respuestas
      // distintas a la misma pregunta.
      final guardia = GuardiaDeSalida();

      // EL PORTÓN SE CONSTRUYE UNA VEZ y el router lo pinta en cada dirección: es el
      // único que sabe construir las pantallas —tiene los repositorios, el contexto
      // que confirmó el servidor y la caché de logotipos—, así que repartirlo entre
      // veinte constructores de ruta pondría dos sitios decidiendo qué se ve.
      // 🚫 **EL TEMA ES DEL PRODUCTO, NO DE UN ANDAMIO.** Hasta el 12 de noviembre de
      // 2026 aquí sólo había `theme:`, así que **la web no podía pintar el oscuro**
      // aunque `AppTheme.dark()` existiera. Vive aquí —y no dentro del portón— porque lo
      // consume el `MaterialApp`, que está por encima de todo lo demás.
      final modoDeTema = ModoDeTemaWeb();

      final porton = PortonWeb(
        guardia: guardia,
        modoDeTema: modoDeTema,
        repositorioDeLogotipos: LogotipoRepositorioHttp(vigilado),
        gestorDeSesion: gestorDeSesion,
        gestorDeCompany: gestorDeCompany,
        repositorioDeAreas: AreasRepositorioHttp(vigilado),
        // C1 — LA CARTERA COMERCIAL. Va por el cliente VIGILADO como los demás: si el
        // servidor rechaza por permiso o porque el módulo se apagó, el vigilante pide el
        // contexto y la pestaña desaparece sola.
        repositorioDeClientes: ClientesRepositorioHttp(vigilado),
        repositorioDeContratos: ContratosRepositorioHttp(vigilado),
        // C3 — las líneas comerciales, sus condiciones y el sueldo de referencia. Va
        // aparte de los clientes porque sus escrituras piden OTRO permiso.
        repositorioDeCondiciones: CondicionesRepositorioHttp(vigilado),
        // Cobranza F1 — cómo se cobra cada servicio, y dónde depositan los clientes.
        repositorioDeCobro: CobroRepositorioHttp(vigilado),
        // Cobranza F2 — la agenda de facturas y recibos.
        repositorioDeDocumentos: DocumentosRepositorioHttp(vigilado),
        // Cobranza F4 — las cuentas por cobrar.
        repositorioDeCuentasPorCobrar: CuentasPorCobrarRepositorioHttp(vigilado),
        // Cobranza F5 — los pagos de los clientes.
        repositorioDePagos: PagosRepositorioHttp(vigilado),
        // Cobranza F6 — sus complementos.
        repositorioDeComplementos: ComplementosRepositorioHttp(vigilado),
        // Finanzas 1 — las cuentas, los ingresos, los egresos y las categorías.
        repositorioDeFinanzas: FinanzasRepositorioHttp(vigilado),
        // Cobranza F7 — los reportes y los días festivos.
        repositorioDeReportes: ReportesRepositorioHttp(vigilado),
        repositorioDeFestivos: FestivosRepositorioHttp(vigilado),
        relecturaDeAvisos: avisos,
        repositorioDeCuentas: CuentasBancariasRepositorioHttp(vigilado),
        // E2 — la administración de empresas de la Organization, que es otro plano
        // que los expedientes: otra puerta y otras rutas.
        repositorioDeEmpresas: EmpresasRepositorioHttp(vigilado),
        repositorioDeExpedientes: ExpedientesRepositorioHttp(vigilado),
        repositorioDePuestos: PuestosRepositorioHttp(vigilado),
        // C2 — los servicios y su catálogo de tipos.
        repositorioDeServicios: ServiciosRepositorioHttp(vigilado),
        repositorioDeSucursales: SucursalesRepositorioHttp(vigilado),
        repositorioDeUsuarios: UsuariosRepositorioHttp(vigilado),
        // C2 — los empleados, SÓLO para el selector del supervisor de un servicio.
        // Personal no está mudado: esto es una lectura y su permiso es de otro módulo.
        repositorioDeEmpleados: EmpleadosRepositorioHttp(vigilado),
        // PERSONAL 6 — Empleados, el expediente y Bajas. Sólo lee.
        repositorioDePersonal: PersonalRepositorioHttp(vigilado),
        // ACTIVOS 9A — lo que tiene la empresa, pieza por pieza.
        repositorioDeActivos: ActivosRepositorioHttp(vigilado),
        // COMPRAS E INVENTARIO 10A — artículos, existencias y compras.
        repositorioDeCompras: ComprasInventarioRepositorioHttp(vigilado),
        repositorioDeEventos: EventualesRepositorioHttp(vigilado),
        // CU-3 · SEVENTRA CUMPLE: proveedores, invitaciones y mis clientes.
        repositorioDeCumple: CumpleRepositorioHttp(vigilado),
        // ENTRADA Y SEGURIDAD · «Mi cuenta › Seguridad», rutas de la persona (`/me/...`).
        repositorioDeMiCuenta: MiCuentaRepositorioHttp(autenticado),
      );

      // LA AUTORIDAD SE LEE EN CADA REDIRECCIÓN, no se captura: el guardia del router
      // tiene que ver los permisos de la empresa que está abierta AHORA. Con un valor
      // capturado, cambiar de empresa dejaría al guardia decidiendo con los permisos
      // de la anterior —y ésa es justo la clase de error que no se nota hasta que
      // alguien ve una pestaña que no debería—.
      ({bool esMaestro, Set<String> permisos})? autoridad() {
        final estado = gestorDeCompany.estado;

        return estado is CompanyActiva
            ? (
                esMaestro: estado.contexto.isMaestro,
                permisos: estado.contexto.effectivePermissions,
              )
            : null;
      }

      runApp(
        _AdministraWeb(
          modoDeTema: modoDeTema,
          router: construirRouterWeb(
            porton: porton,
            gestores: losDosGestores(
              gestorDeSesion.estadoObservable,
              gestorDeCompany.estadoObservable,
            ),
            autoridad: autoridad,
            // CU-3 · los módulos de la empresa abierta: Administra, Cumple o los dos.
            modulos: () => switch (gestorDeCompany.estado) {
              final CompanyActiva a => a.contexto.enabledModules,
              _ => null,
            },
            // D-56 · CON QUIÉN CONSULTA EL `onExit` si hay trabajo sin guardar. El mismo
            // guardia que recibió el portón: una sola respuesta para la misma pregunta.
            guardia: guardia,
          ),
        ),
      );
  }
}

/// Sustituye la **pantalla roja de Flutter** por un aviso que una persona puede leer.
///
/// QUÉ ES LA PANTALLA ROJA Y POR QUÉ NO PUEDE SALIR AQUÍ. Cuando el `build` de un
/// widget lanza, Flutter pinta en su lugar un recuadro rojo con el mensaje de la
/// excepción y, en una build de release, un rectángulo gris sin explicación. Para
/// quien programa es información; para quien usa la aplicación es una avería
/// incomprensible —y además enseña por dentro nombres de clases y de campos—.
///
/// **No tapa el error: lo recoloca.** El fallo sigue yendo al registro completo, con
/// su traza, que es donde sirve. Lo que cambia es lo que ve la persona.
///
/// SON DOS CAMINOS DISTINTOS Y HACEN FALTA LOS DOS:
///
///  · [ErrorWidget.builder] cubre lo que falla **construyendo** la interfaz —el caso
///    de `context.colors` sin la extensión del tema—, y es lo único que puede
///    sustituir ese recuadro;
///  · [FlutterError.onError] cubre lo que falla **fuera** de un `build` y no tiene
///    widget que sustituir; ahí sólo cabe registrarlo.
void _nuncaLaPantallaRoja(AppLogger logger) {
  ErrorWidget.builder = (detalles) {
    // Al registro va todo lo que hay: el error, su origen y la traza. Es lo
    // que permite arreglarlo sin pedirle a nadie que describa un recuadro rojo.
    logger.error(
      'Fallo al construir la interfaz web: ${detalles.exceptionAsString()}',
      detalles.exception,
      detalles.stack,
    );

    return const _AlgoSalioMal();
  };

  FlutterError.onError = (detalles) {
    FlutterError.presentError(detalles);

    logger.error(
      'Error de Flutter fuera de un build: ${detalles.exceptionAsString()}',
      detalles.exception,
      detalles.stack,
    );
  };
}

/// Lo que se ve en lugar del recuadro rojo.
///
/// **No tiene botón de reintentar**, y es deliberado: lo que falló es la construcción
/// de esta parte de la pantalla, así que volver a construirla volvería a fallar. Lo
/// único que de verdad rehace el estado es recargar, y eso ya sabe hacerlo cualquiera
/// que use un navegador.
///
/// No dice qué clase lanzó ni qué campo faltaba: eso está en el registro.
class _AlgoSalioMal extends StatelessWidget {
  const _AlgoSalioMal();

  @override
  Widget build(BuildContext context) => Container(
    // COLORES LITERALES Y NO `context.colors`, a propósito: este widget existe
    // precisamente para cuando el tema o algo de su alrededor está mal, así que no
    // puede depender de nada que pueda faltar. Si él mismo lanzara, Flutter volvería
    // a la pantalla roja.
    color: const Color(0xFFF7F6F2),
    alignment: Alignment.center,
    padding: const EdgeInsets.all(24),
    child: const Text(
      'Algo salió mal. Vuelve a intentarlo.',
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      style: TextStyle(
        color: Color(0xFF0F1B2D),
        fontSize: 15,
        height: 1.4,
        // SIN `decoration: none` el texto suelto de un `ErrorWidget` sale SUBRAYADO
        // en amarillo: fuera de un `Material`, el estilo por omisión de Flutter es
        // el de depuración.
        decoration: TextDecoration.none,
      ),
    ),
  );
}

/// El envoltorio de la aplicación.
///
/// **CON `MaterialApp.router` desde C1**, igual que el escritorio. Hasta aquí no hubo
/// rutas a propósito —con una sola pantalla dentro, una dirección no decía nada que la
/// sesión no dijera ya—, y con cuatro pestañas en Organización el portón había acabado
/// guardando a mano lo que es, literalmente, una dirección. La regla no cambia: **lo
/// que se ve sigue dependiendo de la sesión y de la empresa**, y el router lo implementa
/// con su guardia en lugar de dejarlo a la buena voluntad de quien escribe la URL.
class _AdministraWeb extends StatelessWidget {
  const _AdministraWeb({required this.router, required this.modoDeTema});

  final RouterConfig<Object> router;

  /// Claro, oscuro o el del sistema. **Lo elige la persona en la barra superior.**
  final ModoDeTemaWeb modoDeTema;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: modoDeTema,
    builder: (context, modo, _) => _construir(modo),
  );

  Widget _construir(ThemeMode modo) => MaterialApp.router(
    routerConfig: router,
    // Lo que el navegador pone en la pestaña. **SEVENTRA y no RISEG ONE**: es la
    // misma decisión que la pantalla de entrada.
    onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
    debugShowCheckedModeBanner: false,
    // ⚠️ NO SE CONSTRUYE UN `ThemeData` A MANO AQUI. La razon esta en
    // `MarcaSeventra.tema()`, y resumida: el Design System exige la extension
    // `AppColorScheme`, y sin ella la primera linea del `build` de Areas lanza
    // «Unexpected null value». Medido.
    theme: MarcaSeventra.tema(),
    // 🚫 **ESTO FALTABA, y es lo que hacía imposible el tema oscuro en la web.**
    // `AppTheme.dark()` existía y lo usaba el escritorio; aquí no había `darkTheme`
    // ni `themeMode`, así que elegir «oscuro» no habría pintado nada.
    darkTheme: AppTheme.dark(),
    themeMode: modo,
    // LOS WIDGETS DEL ESCRITORIO QUE LA WEB REUTILIZA LEEN SUS TEXTOS DE AQUI.
    //
    // `AppSidebar`, `ModulePlaceholderScreen` y el login llaman a
    // `AppLocalizations.of(context)!`, que sin estos delegados devuelve nulo y
    // lanza. Son los MISMOS que registra `RisegOneApp` en el escritorio: la web
    // no tiene su propio juego de textos, usa el del producto.
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
  );
}

/// El envoltorio **sin router**, para lo único que se pinta cuando la aplicación no
/// puede arrancar.
///
/// **POR QUÉ NO COMPARTE EL DE ARRIBA.** Ese camino existe porque falta la dirección
/// del servidor —se fija al compilar—, así que no hay sesión, no hay empresa y no hay
/// nada que enrutar: montar un router para enseñar un aviso sería montar el guardia de
/// una casa sin puertas. Y hacerlo opcional en una sola clase dejaría dos campos donde
/// siempre uno tiene que ser nulo, que es la clase de contrato que un día se incumple.
class _AdministraSinArrancar extends StatelessWidget {
  const _AdministraSinArrancar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
    debugShowCheckedModeBanner: false,
    theme: MarcaSeventra.tema(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );
}

/// Lo que se ve cuando la aplicación no está configurada para hablar con ningún
/// servidor. **No tiene reintentar**: no hay nada que reintentar, el valor se fija al
/// compilar.
class _PantallaDeArranqueFallido extends StatelessWidget {
  const _PantallaDeArranqueFallido({
    required this.mensaje,
    required this.detalle,
  });

  final String mensaje;
  final String detalle;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: MarcaSeventra.fondo,
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: LogotipoSeventra(alto: 28)),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: MarcaSeventra.borde),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      mensaje,
                      style: const TextStyle(
                        color: MarcaSeventra.tinta,
                        fontSize: 15,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: MarcaSeventra.fondo,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        detalle,
                        style: const TextStyle(
                          color: MarcaSeventra.suave,
                          fontSize: 12.5,
                          height: 1.4,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInput;
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

import '../../../core/auth/gestor_de_sesion.dart';
import '../../../core/design_system/design_system_web.dart';
import '../../../core/error/mensajes_humanos.dart';
import '../../../core/branding/fondo_azul_seventra.dart';
import '../../../core/branding/marca_producto.dart';
import '../presentation/auth/widgets/auth_identity_panel.dart';

/// Ancho mínimo para la composición de dos zonas. **El mismo número que el login
/// del escritorio**, por el mismo motivo: por debajo, la zona decorativa se oculta
/// entera en vez de encogerse hasta no decir nada.
const double _anchoDosZonas = 900;

/// La entrada a Administra en el navegador.
///
/// **Azul de Seventra desde el 15-dic-2026** (E5, aprobado por el dueño): el mismo
/// degradado que los correos y las páginas que se abren desde ellos. Hasta entonces era
/// una copia del login del escritorio, que conserva su tinta; lo que siguen compartiendo
/// es el panel, los textos de los campos y los componentes.
///
/// ## La recuperación de contraseña vive AQUÍ, y no en una dirección propia
///
/// Son dos pasos sin nada que guardar: escribir el correo y leer que se mandó. La página
/// donde se pone la contraseña nueva es del servidor y ya existía.
///
/// LO QUE NO SE TRAE, y es deliberado:
///
///  · 🚫 **Crear cuenta.** Sólo se entra por invitación (dueño, 15-dic-2026), y la
///    pantalla lo dice en vez de dejar a alguien buscando un botón que no hay;
///  · 🚫 **«Recuperar desde un respaldo portable».** Lee un archivo del disco con
///    `dart:io`; en el navegador no existe ese camino, y además el respaldo
///    desaparece en la nube —respalda la base del servidor—;
///  · 🚫 **«Recuérdame en este equipo»**, por la misma razón que la cookie `HttpOnly`
///    sigue pendiente: alargar la sesión en un navegador sin ella sería ampliar la
///    ventana de un token que JavaScript puede leer.
class LoginWebScreen extends StatefulWidget {
  const LoginWebScreen({required this.gestor, super.key});

  /// Se **recibe** por constructor y no se construye aquí: el trabajo de esta
  /// pantalla es recoger dos campos y mostrar el resultado.
  final GestorDeSesion gestor;

  @override
  State<LoginWebScreen> createState() => _LoginWebScreenState();
}

class _LoginWebScreenState extends State<LoginWebScreen> {
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  final _focoContrasena = FocusNode();

  /// El mensaje de error, ya traducido a lenguaje de negocio. **Nunca un `Failure`**:
  /// si el estado guardara el fallo, el siguiente que pinte estaría a un `toString()`
  /// de filtrar un mensaje técnico a la pantalla.
  String? _error;
  String? _errorCorreo;
  String? _errorContrasena;

  bool _entrando = false;
  bool _verContrasena = false;

  @override
  void dispose() {
    // LIBERAR LOS CONTROLLERS NO ES OPCIONAL. En este proyecto ya costó una vez, y
    // `Future.delayed(300ms)` para «esperar la animación» está PROHIBIDO.
    _correo.dispose();
    _contrasena.dispose();
    _focoContrasena.dispose();
    super.dispose();
  }

  void _alternarContrasena() =>
      setState(() => _verContrasena = !_verContrasena);

  Future<void> _entrar() async {
    final l10n = AppLocalizations.of(context)!;
    final correo = _correo.text.trim();
    final contrasena = _contrasena.text;

    // LA VALIDACIÓN LOCAL NO ADIVINA SI EL CORREO EXISTE, sólo si hay algo escrito.
    // Mandar dos campos vacíos gastaría un viaje y consumiría cuota del limitador.
    final sinCorreo = correo.isEmpty;
    final sinContrasena = contrasena.isEmpty;

    if (sinCorreo || sinContrasena) {
      setState(() {
        _error = null;
        _errorCorreo = sinCorreo ? l10n.loginErrorUsuarioRequerido : null;
        _errorContrasena = sinContrasena
            ? l10n.loginErrorContrasenaRequerida
            : null;
      });
      return;
    }

    setState(() {
      _entrando = true;
      _error = null;
      _errorCorreo = null;
      _errorContrasena = null;
    });

    final resultado = await widget.gestor.iniciarSesion(
      email: correo,
      password: contrasena,
    );

    if (!mounted) return;

    resultado.when(
      // NO SE NAVEGA DESDE AQUÍ. El gestor publica `Autenticado` y el portón, que
      // observa ese estado, decide qué sigue.
      ok: (_) {
        // Lo que hace que el navegador ofrezca guardar la contraseña: en web el
        // motor mantiene un formulario oculto para el `AutofillGroup`, y esta
        // llamada es la que lo cierra. Va ANTES de limpiar el campo.
        TextInput.finishAutofillContext();
        _contrasena.clear();
        setState(() => _entrando = false);
      },
      failure: (fallo) => setState(() {
        _entrando = false;
        _error = MensajesHumanos.deLogin(fallo);
      }),
    );
  }

  // --- Recuperar la contraseña ---------------------------------------------

  static const _lema = 'Tu empresa, en un solo lugar';

  bool _recuperando = false;

  /// A qué correo se mandó. Nulo mientras no se haya pedido.
  String? _correoEnviadoA;

  String get _tituloDeRecuperacion => _correoEnviadoA == null
      ? 'Recupera tu contraseña'
      : 'Revisa tu correo';

  /// El correo ya escrito **se conserva** en los dos sentidos: es el mismo.
  void _irARecuperar() => setState(() {
    _recuperando = true;
    _correoEnviadoA = null;
    _limpiarErrores();
    _contrasena.clear();
  });

  void _volverAEntrar() => setState(() {
    _recuperando = false;
    _correoEnviadoA = null;
    _limpiarErrores();
  });

  void _limpiarErrores() {
    _error = null;
    _errorCorreo = null;
    _errorContrasena = null;
  }

  Future<void> _pedirEnlace() async {
    final correo = _correo.text.trim();

    if (correo.isEmpty) {
      setState(() {
        _limpiarErrores();
        _errorCorreo = AppLocalizations.of(context)!.loginErrorUsuarioRequerido;
      });
      return;
    }

    setState(() {
      _entrando = true;
      _limpiarErrores();
    });

    final resultado = await widget.gestor.solicitarRestablecimiento(
      email: correo,
    );

    if (!mounted) return;

    setState(() {
      _entrando = false;
      resultado.when(
        ok: (_) => _correoEnviadoA = correo,
        failure: (fallo) => _error = MensajesHumanos.deRecuperacion(fallo),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surface,
      body: LayoutBuilder(
        builder: (context, limites) {
          final dosZonas = limites.maxWidth >= _anchoDosZonas;

          final formulario = ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: _recuperando
                ? _Recuperacion(
                    estado: this,
                    l10n: l10n,
                    colors: colors,
                    conTitulo: dosZonas,
                  )
                : _Formulario(estado: this, l10n: l10n, colors: colors),
          );

          if (dosZonas) {
            return Row(
              children: [
                // LA MISMA PROPORCIÓN QUE EL ESCRITORIO: 4 de panel, 5 de
                // formulario. No es casual que el formulario sea el lado ancho.
                const Expanded(
                  flex: 4,
                  child: AuthIdentityPanel(
                    azul: true,
                    bienvenidaTitulo: _lema,
                    bienvenidaMensaje:
                        'Administración, control y operación, siempre al día.',
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.xxl),
                      child: formulario,
                    ),
                  ),
                ),
              ],
            );
          }

          // Angosto: el azul sube a una cabecera y el formulario queda abajo, igual que
          // las páginas que se abren desde el correo en un teléfono.
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FondoAzulSeventra(
                  anchoDeLaPalomita: 230,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const LogotipoProducto(
                            key: Key('login_logo'),
                            ancho: 190,
                            sobreFondoOscuro: true,
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          Text(
                            _recuperando ? _tituloDeRecuperacion : _lema,
                            style: AppTypography.heading1.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: formulario,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Formulario extends StatelessWidget {
  const _Formulario({
    required this.estado,
    required this.l10n,
    required this.colors,
  });

  final _LoginWebScreenState estado;
  final AppLocalizations l10n;
  final AppColorScheme colors;

  @override
  Widget build(BuildContext context) => AutofillGroup(
    // SU PROPIA LLAVE: la recuperación pone otro campo de correo en el mismo sitio, y sin
    // ella Flutter reaprovecharía el grupo de autocompletado del uno para el otro.
    key: const ValueKey('entrar'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.loginTitulo, style: AppTypography.heading2),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          'Qué gusto verte de nuevo.',
          style: AppTypography.body.copyWith(color: colors.textMuted),
        ),
        const SizedBox(height: AppSpacing.xl),

        RisegTextField(
          label: l10n.loginCampoUsuario,
          controller: estado._correo,
          enabled: !estado._entrando,
          errorText: estado._errorCorreo,
          prefixIcon: Icons.alternate_email,
          autofillHints: const [AutofillHints.username],
          // Enter en el correo baja a la contraseña, no envía: enviar con la
          // contraseña vacía produciría un error que nadie provocó.
          onSubmitted: (_) => estado._focoContrasena.requestFocus(),
        ),
        const SizedBox(height: AppSpacing.md),

        RisegTextField(
          label: l10n.loginCampoContrasena,
          controller: estado._contrasena,
          enabled: !estado._entrando,
          errorText: estado._errorContrasena,
          focusNode: estado._focoContrasena,
          obscureText: !estado._verContrasena,
          prefixIcon: Icons.lock_outline,
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) {
            if (!estado._entrando) estado._entrar();
          },
          suffixAction: IconButton(
            tooltip: estado._verContrasena
                ? l10n.loginOcultarContrasena
                : l10n.loginMostrarContrasena,
            icon: Icon(
              estado._verContrasena ? Icons.visibility_off : Icons.visibility,
              size: 20,
            ),
            onPressed: estado._alternarContrasena,
          ),
        ),

        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('login_olvide'),
            onPressed: estado._entrando ? null : estado._irARecuperar,
            child: Text(l10n.loginOlvideContrasena),
          ),
        ),

        if (estado._error != null) ...[
          const SizedBox(height: AppSpacing.xs),
          _Aviso(mensaje: estado._error!, colors: colors),
        ],

        const SizedBox(height: AppSpacing.md),
        // `RisegButton` no se estira solo: el ancho lo da quien lo coloca, igual
        // que en el formulario del escritorio.
        SizedBox(
          width: double.infinity,
          child: RisegButton(
            label: l10n.loginBotonEntrar,
            onPressed: estado._entrando ? null : estado._entrar,
            loading: estado._entrando,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Center(
          child: Text(
            '¿No tienes cuenta? Pide a quien administra tu empresa que te invite.',
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ),
      ],
    ),
  );
}

/// «Olvidé mi contraseña»: pedir el enlace, y después decir que se mandó.
///
/// 🚫 **La segunda parte NO dice si el correo tiene cuenta**, igual que el servidor: lo
/// contrario serviría para averiguar quién la tiene.
class _Recuperacion extends StatelessWidget {
  const _Recuperacion({
    required this.estado,
    required this.l10n,
    required this.colors,
    required this.conTitulo,
  });

  final _LoginWebScreenState estado;
  final AppLocalizations l10n;
  final AppColorScheme colors;

  /// En angosto el título ya va en la cabecera azul, y repetirlo sobra.
  final bool conTitulo;

  @override
  Widget build(BuildContext context) {
    final enviado = estado._correoEnviadoA;

    return Column(
      key: const ValueKey('recuperar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (conTitulo) ...[
          Text(estado._tituloDeRecuperacion, style: AppTypography.heading2),
          const SizedBox(height: AppSpacing.xxs),
        ],
        if (enviado == null) ...[
          Text(
            'Escribe tu correo y te mandamos un enlace.',
            style: AppTypography.body.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xl),
          RisegTextField(
            key: const Key('recuperar_correo'),
            label: l10n.loginCampoUsuario,
            controller: estado._correo,
            enabled: !estado._entrando,
            errorText: estado._errorCorreo,
            prefixIcon: Icons.alternate_email,
            keyboardType: TextInputType.emailAddress,
            autofocus: true,
            onSubmitted: (_) {
              if (!estado._entrando) estado._pedirEnlace();
            },
          ),
          if (estado._error != null) ...[
            const SizedBox(height: AppSpacing.md),
            _Aviso(mensaje: estado._error!, colors: colors),
          ],
          const SizedBox(height: AppSpacing.xl),
          RisegButton(
            key: const Key('recuperar_enviar'),
            label: 'Enviar enlace',
            onPressed: estado._entrando ? null : estado._pedirEnlace,
            loading: estado._entrando,
          ),
        ] else ...[
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Si '),
                TextSpan(
                  text: enviado,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const TextSpan(
                  text: ' tiene cuenta, recibirás un mensaje con instrucciones.',
                ),
              ],
            ),
            style: AppTypography.body,
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.infoBg,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: const Text(
              'El enlace dura 30 minutos. Si no lo ves, busca en el correo no deseado.',
              style: AppTypography.body,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        TextButton(
          key: const Key('recuperar_volver'),
          onPressed: estado._entrando ? null : estado._volverAEntrar,
          child: const Text('Volver a iniciar sesión'),
        ),
      ],
    );
  }
}

/// El aviso de que algo falló.
///
/// **Sin icono de alarma ni fondo rojo saturado.** «Correo o contraseña
/// incorrectos» es el error más común de cualquier login y no es una catástrofe;
/// pintarlo como tal convierte una errata en un sobresalto.
class _Aviso extends StatelessWidget {
  const _Aviso({required this.mensaje, required this.colors});

  final String mensaje;
  final AppColorScheme colors;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.sm,
    ),
    decoration: BoxDecoration(
      color: colors.errorBg,
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    child: Text(
      mensaje,
      style: AppTypography.body.copyWith(color: colors.error),
    ),
  );
}

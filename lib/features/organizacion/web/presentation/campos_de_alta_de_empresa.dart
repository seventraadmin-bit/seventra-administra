import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/validation/rfc_validator.dart';

/// Los campos con los que nace una empresa: nombre comercial, razón social si se quiere
/// y **RFC, obligatorio**.
///
/// ## Por qué el RFC se pide al nacer (corrida del 30-dic-2026)
///
/// Antes se llenaba después, en Organización › Empresa. Pero una organización que sólo
/// contrata Cumple **no ve Organización**, y Cumple necesita el RFC para revisar las
/// facturas contra el cliente y para ligar a cada proveedor con su empresa. Pedirlo aquí
/// lo resuelve para todos los clientes, contraten lo que contraten.
///
/// ## Por qué es un widget propio y no está copiado en las dos pantallas
///
/// Hay **dos** sitios donde se da de alta una empresa, y son dos momentos distintos
/// del mismo acto:
///
///  · **E2**, en un diálogo de Organización › Empresa › Administración, cuando ya hay
///    al menos una empresa abierta;
///  · **E3**, en la antesala de «crea tu primera empresa», cuando no hay ninguna y por
///    tanto no hay marco de aplicación donde abrir un diálogo.
///
/// Duplicar los campos garantizaría que el día que se añada uno —o que cambie el tope
/// de la razón social— sólo se añada en uno de los dos. Una validación, unas claves
/// (`alta_nombre` y `alta_razon_social`) y un texto.
///
/// ## Lo que este widget NO hace
///
/// **No decide el ancho ni el espaciado de alrededor.** Quien lo usa lo envuelve: el
/// diálogo de E2 lo mete en un `SizedBox(width: 420)` y la pantalla de E3 lo deja
/// llenar su tarjeta. Imponerlo aquí habría obligado a una de las dos a pelearse con él.
///
/// **No guarda el estado de negocio.** Avisa de cada tecla con [alEscribirNombre] y
/// [alEscribirRazonSocial], y quien llama decide dónde vive eso: un objeto mutable
/// compartido con `onConfirm` en el diálogo, el `State` de la pantalla en E3.
class CamposDeAltaDeEmpresa extends StatefulWidget {
  const CamposDeAltaDeEmpresa({
    required this.alEscribirNombre,
    required this.alEscribirRazonSocial,
    required this.alEscribirRfc,
    this.errorDelRfc,
    this.nombreHabilitado = true,
    this.autofocus = true,
    this.habilitado = true,
    this.alEnviar,
    super.key,
  });

  final ValueChanged<String> alEscribirNombre;
  final ValueChanged<String> alEscribirRazonSocial;

  /// Cada tecla del RFC, **ya en mayúsculas y sin espacios**.
  final ValueChanged<String> alEscribirRfc;

  /// Lo que se dice bajo el RFC. Lo decide quien llama —con [problemaDelRfc]— al
  /// intentar crear, no en cada tecla: un RFC a medio escribir no es un error.
  final String? errorDelRfc;

  /// En `false` cuando la empresa ya se creó y sólo falta reintentar su RFC: cambiar el
  /// nombre en ese momento no cambiaría nada, y aparentarlo sería mentir.
  final bool nombreHabilitado;

  /// Lo que está mal en un RFC, o nulo si se puede enviar. **La misma regla que el
  /// servidor** (`RfcValidator`): 12 o 13 caracteres de letras, dígitos, Ñ o &.
  static String? problemaDelRfc(String rfc) {
    final limpio = RfcValidator.normalizar(rfc);
    if (limpio.isEmpty) return 'Falta el RFC.';
    if (!RfcValidator.esFormatoValido(limpio)) {
      return 'El RFC de una empresa son 12 caracteres y el de una persona física 13, '
          'sólo letras y números.';
    }
    return null;
  }

  /// El foco al abrir. En el diálogo sí; en una pantalla con panel de bienvenida
  /// también, porque lo único que hay que hacer ahí es escribir.
  final bool autofocus;

  /// En `false` mientras la petición está en vuelo, para que no se escriba encima de
  /// lo que ya se envió.
  final bool habilitado;

  /// Enter en la razón social. Nulo en el diálogo, que ya tiene sus botones.
  final VoidCallback? alEnviar;

  @override
  State<CamposDeAltaDeEmpresa> createState() => _CamposDeAltaDeEmpresaState();
}

class _CamposDeAltaDeEmpresaState extends State<CamposDeAltaDeEmpresa> {
  final _nombre = TextEditingController();
  final _razonSocial = TextEditingController();
  final _rfc = TextEditingController();

  @override
  void dispose() {
    // LIBERAR LOS CONTROLLERS NO ES OPCIONAL. En este proyecto ya costó una vez, y
    // `Future.delayed(300ms)` para «esperar la animación» está PROHIBIDO.
    _nombre.dispose();
    _razonSocial.dispose();
    _rfc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RisegTextField(
        key: const Key('alta_nombre'),
        label: 'Nombre comercial',
        controller: _nombre,
        autofocus: widget.autofocus,
        enabled: widget.habilitado && widget.nombreHabilitado,
        onChanged: widget.alEscribirNombre,
      ),
      const SizedBox(height: AppSpacing.md),
      RisegTextField(
        key: const Key('alta_razon_social'),
        label: 'Razón social (opcional)',
        controller: _razonSocial,
        enabled: widget.habilitado && widget.nombreHabilitado,
        onChanged: widget.alEscribirRazonSocial,
      ),
      const SizedBox(height: AppSpacing.md),
      RisegTextField(
        key: const Key('alta_rfc'),
        label: 'RFC',
        controller: _rfc,
        enabled: widget.habilitado,
        helperText: 'El RFC de la empresa tal como aparece en sus facturas.',
        errorText: widget.errorDelRfc,
        // MAYÚSCULAS Y SIN ESPACIOS AL ESCRIBIR, que es como lo guarda el servidor: así
        // lo que se ve es lo que queda.
        inputFormatters: [
          FilteringTextInputFormatter.deny(RegExp(r'\s')),
          const _Mayusculas(),
          LengthLimitingTextInputFormatter(13),
        ],
        onChanged: widget.alEscribirRfc,
        onSubmitted: widget.alEnviar == null ? null : (_) => widget.alEnviar!(),
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        // SE DICE QUIÉN SERÁ EL MAESTRO, porque lo decide el servidor y no la
        // pantalla: elegir a otra persona exigiría resolver su identidad, y
        // Administra no tiene ninguna ruta que convierta un correo en identidad.
        'Tú serás su Maestro. Después puedes dar acceso a otras personas desde '
        'Configuración › Usuarios.',
        style: AppTypography.caption.copyWith(color: context.colors.textMuted),
      ),
    ],
  );
}

/// Pasa a mayúsculas lo que se escribe, sin mover el cursor.
class _Mayusculas extends TextInputFormatter {
  const _Mayusculas();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) =>
      nuevo.copyWith(text: nuevo.text.toUpperCase());
}

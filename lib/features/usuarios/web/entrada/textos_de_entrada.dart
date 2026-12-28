import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';

/// ENTRADA Y SEGURIDAD (28-dic-2026) · lo que se le dice a la persona en la entrada.
///
/// Puro, para probarlo sin pantalla. Las cifras salen de lo que mandó el servidor
/// (`lockedUntil`, `attemptsLeft`, `retryAfterSeconds`), nunca de una constante de aquí.

/// Hasta cuándo está bloqueada la cuenta, si el fallo es el bloqueo (423
/// `cuenta_bloqueada` con `lockedUntil`). Nulo en cualquier otro caso: sin la hora, el
/// mensaje de siempre basta.
DateTime? bloqueoDeCuenta(Failure fallo) {
  // El contrato pide 423 `cuenta_bloqueada`, pero deja al servidor conservar el código de
  // hoy añadiendo `lockedUntil`: lo que manda es la hora.
  if (fallo is! ApiHttpFailure) return null;
  final hasta = fallo.extra['lockedUntil'];
  return hasta is String ? DateTime.tryParse(hasta) : null;
}

/// `11:57`, en la hora de quien lo lee.
String horaLocal(DateTime instante) {
  final l = instante.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// Los segundos que pide esperar el servidor, si los mandó.
int? segundosDeEspera(Failure fallo) {
  if (fallo is! ApiHttpFailure) return null;
  final s = fallo.extra['retryAfterSeconds'];
  return s is num ? s.toInt() : null;
}

/// «1 minuto», «45 segundos».
String esperaLegible(int segundos) {
  if (segundos >= 60) {
    final m = (segundos / 60).ceil();
    return m == 1 ? '1 minuto' : '$m minutos';
  }
  return segundos == 1 ? '1 segundo' : '$segundos segundos';
}

/// El mensaje de un fallo al entrar con correo y contraseña.
String mensajeDeEntrada(Failure fallo) {
  // «Cambios» 5 del contrato: el login también puede topar los códigos por hora o no
  // poder mandar el correo. Ninguno de los dos es culpa de la conexión.
  if (fallo is ApiHttpFailure && fallo.codigo == 'codigo_tope_hora') {
    return 'Ya pedimos varios códigos para tu cuenta en la última hora. Espera un rato o revisa tu correo no deseado.';
  }
  if (fallo is ApiHttpFailure && fallo.codigo == 'correo_no_enviado') {
    return 'No pudimos mandarte el código por correo. Vuelve a intentarlo en unos minutos.';
  }
  // 429 · el límite por red. Se dice cuánto esperar si el servidor lo dijo.
  if (fallo is ApiHttpFailure && (fallo.codigo == 'demasiados_intentos' || fallo.statusCode == 429)) {
    final s = segundosDeEspera(fallo);
    return s == null
        ? 'Hubo muchos intentos seguidos desde esta conexión. Espera un momento y vuelve a intentarlo.'
        : 'Hubo muchos intentos seguidos desde esta conexión. Vuelve a intentarlo en ${esperaLegible(s)}.';
  }
  return MensajesHumanos.deLogin(fallo);
}

/// Lo que hay que hacer tras un fallo al confirmar el código.
enum SalidaDelCodigo {
  /// Se queda en la pantalla del código y se dice qué pasó.
  quedarse,

  /// El intento ya no sirve: se vuelve a la entrada y se dice por qué.
  volverAEntrar,
}

/// El mensaje y la salida de un fallo del código.
({String mensaje, SalidaDelCodigo salida}) fallaDelCodigo(Failure fallo) {
  if (fallo is ApiHttpFailure) {
    switch (fallo.codigo) {
      case 'codigo_incorrecto':
        final quedan = fallo.extra['attemptsLeft'];
        final n = quedan is num ? quedan.toInt() : null;
        return (
          mensaje: switch (n) {
            null => 'El código no coincide. Revísalo en el correo.',
            1 => 'El código no coincide. Te queda 1 intento.',
            _ => 'El código no coincide. Te quedan $n intentos.',
          },
          salida: SalidaDelCodigo.quedarse,
        );
      case 'codigo_vencido':
        return (
          mensaje: 'El código venció. Pide uno nuevo con «Reenviar».',
          salida: SalidaDelCodigo.quedarse,
        );
      case 'codigo_demasiados_intentos':
        return (
          mensaje: 'Hubo demasiados intentos con ese código. Vuelve a entrar y te mandamos uno nuevo.',
          salida: SalidaDelCodigo.volverAEntrar,
        );
      case 'codigo_reenvio_espera':
        final s = segundosDeEspera(fallo);
        return (
          mensaje: s == null
              ? 'Espera un momento antes de pedir otro código.'
              : 'Espera ${esperaLegible(s)} antes de pedir otro código.',
          salida: SalidaDelCodigo.quedarse,
        );
      case 'codigo_tope_hora':
        return (
          mensaje: 'Ya pediste varios códigos en la última hora. Espera un rato o revisa tu correo no deseado.',
          salida: SalidaDelCodigo.quedarse,
        );
    }
    // El reto ya no existe (404/410 sin código propio): hay que volver a entrar.
    if (fallo.statusCode == 404 || fallo.statusCode == 410) {
      return (
        mensaje: 'Ese intento ya no sirve. Vuelve a entrar y te mandamos un código nuevo.',
        salida: SalidaDelCodigo.volverAEntrar,
      );
    }
  }
  return (mensaje: MensajesHumanos.deLogin(fallo), salida: SalidaDelCodigo.quedarse);
}

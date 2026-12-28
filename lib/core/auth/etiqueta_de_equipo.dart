/// «Chrome en Windows»: el nombre con el que una persona reconoce su equipo en
/// «Mi cuenta › Seguridad» y en el correo del código (Entrada y seguridad, 28-dic-2026).
///
/// **SALE DEL `userAgent` Y SE QUEDA EN DOS PALABRAS**: navegador y sistema. Nada de
/// versiones ni modelos: no hacen falta para reconocerlo y sí sirven para perfilar.
/// Pura, para probarla sin navegador; quien la llama le pasa `navigator.userAgent`.
String etiquetaDeEquipo(String userAgent) {
  final ua = userAgent;

  final navegador = switch (ua) {
    _ when ua.contains('Edg/') => 'Edge',
    _ when ua.contains('OPR/') || ua.contains('Opera') => 'Opera',
    _ when ua.contains('Firefox/') || ua.contains('FxiOS') => 'Firefox',
    _ when ua.contains('CriOS') || ua.contains('Chrome/') => 'Chrome',
    _ when ua.contains('Safari/') => 'Safari',
    _ => 'Navegador',
  };

  final sistema = switch (ua) {
    _ when ua.contains('iPhone') => 'iPhone',
    _ when ua.contains('iPad') => 'iPad',
    _ when ua.contains('Android') => 'Android',
    _ when ua.contains('Windows') => 'Windows',
    _ when ua.contains('Mac OS X') || ua.contains('Macintosh') => 'Mac',
    _ when ua.contains('CrOS') => 'Chromebook',
    _ when ua.contains('Linux') => 'Linux',
    _ => null,
  };

  return sistema == null ? navegador : '$navegador en $sistema';
}

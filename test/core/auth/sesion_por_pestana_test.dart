// Sesión por pestaña en la web (1-ene-2027).
//
// EL FALLO QUE REPORTÓ EL DUEÑO: con Cumple abierto como facturación en una pestaña
// y Administra como el Maestro en otra, la pestaña de facturación acababa dentro de
// Administra con la sesión y los permisos del Maestro. Había UNA credencial por
// origen; al recargar, `restaurar` tomaba la del último que entró.
//
// Aquí cada «pestaña» es un `GestorDeSesion` con su propio cajón de pestaña
// (`sessionStorage`) y un cajón compartido (`localStorage`) común a todas. «Recargar»
// es construir otro gestor con el MISMO cajón de pestaña. El servidor simulado
// aplica las reglas reales: cada entrada crea una sesión, el refresco rota, y un
// token ya consumido es 401 y revoca la sesión.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/auth/almacen_sesion_por_pestana.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/candado_de_refresco.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/company/almacen_company_recordada.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un backend mínimo con sesiones reales: entrar, rotar, castigar la reutilización
/// y cerrar.
class _Servidor {
  _Servidor(this.reloj);

  final DateTime Function() reloj;

  static const identidades = {
    'facturacion@riseg.mx': 'i-facturacion',
    'marlon@riseg.mx': 'i-maestro',
  };

  var _numero = 0;

  /// token de refresco vigente → sesión
  final Map<String, String> _vigentes = {};
  final Set<String> _consumidos = {};
  final Set<String> _revocadas = {};

  /// sesión → identidad
  final Map<String, String> _identidadDe = {};

  /// Los tokens presentados al refrescar, en orden.
  final List<String> presentados = [];

  /// Los tokens de acceso con que se cerró sesión.
  final List<String> cierres = [];

  late final ApiClient cliente = ApiClient(
    config: ApiConfig.resolve(
      raw: 'http://localhost:5199',
    ).when(ok: (c) => c, failure: (f) => throw StateError(f.message)),
    cliente: MockClient(_responder),
    logger: AppLogger.console(),
  );

  String _cuerpo(String sessionId, {String? email}) {
    _numero++;
    final refresco = 'rt_$_numero';
    _vigentes[refresco] = sessionId;

    return jsonEncode({
      'accessToken': 'at_${_identidadDe[sessionId]}_$_numero',
      'accessExpiresAt': reloj().add(const Duration(minutes: 30)).toIso8601String(),
      'refreshToken': refresco,
      'refreshExpiresAt': reloj().add(const Duration(days: 14)).toIso8601String(),
      'identityId': _identidadDe[sessionId],
      'sessionId': sessionId,
      'displayName': null,
      'email': email,
    });
  }

  Future<http.Response> _responder(http.Request peticion) async {
    final ruta = peticion.url.path;

    if (ruta.endsWith(AuthApi.rutaLogin)) {
      final email =
          (jsonDecode(peticion.body) as Map<String, dynamic>)['email'] as String;
      final sesion = 's-$email-${_identidadDe.length + 1}';
      _identidadDe[sesion] = identidades[email]!;

      return http.Response(_cuerpo(sesion, email: email), 200);
    }

    if (ruta.endsWith(AuthApi.rutaRefresco)) {
      final token =
          (jsonDecode(peticion.body) as Map<String, dynamic>)['refreshToken']
              as String;
      presentados.add(token);

      final sesion = _vigentes.remove(token);

      if (sesion == null) {
        if (_consumidos.contains(token)) {
          // La regla del backend: reutilizar revoca la sesión entera.
          _revocadas.add(_sesionDelConsumido[token]!);
          return http.Response(
            '{"code":"refresh_reutilizado","message":"Reutilizado."}',
            401,
          );
        }

        return http.Response(
          '{"code":"refresh_invalido","message":"Inválido."}',
          401,
        );
      }

      _consumidos.add(token);
      _sesionDelConsumido[token] = sesion;

      if (_revocadas.contains(sesion)) {
        return http.Response(
          '{"code":"refresh_invalido","message":"Revocada."}',
          401,
        );
      }

      return http.Response(_cuerpo(sesion), 200);
    }

    if (ruta.endsWith(AuthApi.rutaCierre)) {
      cierres.add(peticion.headers['Authorization'] ?? '');
      return http.Response('', 204);
    }

    return http.Response('{}', 404);
  }

  final Map<String, String> _sesionDelConsumido = {};

  /// Revoca la sesión de [identityId] (p. ej., contraseña restablecida).
  void revocarSesionesDe(String identityId) {
    for (final MapEntry(:key, :value) in _identidadDe.entries) {
      if (value == identityId) _revocadas.add(key);
    }
    _vigentes.removeWhere((_, sesion) => _revocadas.contains(sesion));
  }

  bool revocada(String sessionId) => _revocadas.contains(sessionId);
}

/// Un candado que serializa de verdad, como `navigator.locks`.
CandadoDeRefresco _candadoQueSerializa() {
  var turno = Future<void>.value();

  return (trabajo) {
    final mio = turno.then((_) => trabajo());
    turno = mio.then((_) {}, onError: (_) {});
    return mio;
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final t0 = DateTime.utc(2026, 12, 30, 12);
  late DateTime reloj;
  late _Servidor servidor;

  /// El `localStorage` del origen: uno para todo el navegador.
  late CajonEnMemoria compartido;
  late CandadoDeRefresco candado;

  setUp(() {
    reloj = t0;
    servidor = _Servidor(() => reloj);
    compartido = CajonEnMemoria();
    candado = _candadoQueSerializa();
  });

  /// Una pestaña: su gestor y su `sessionStorage`.
  ({GestorDeSesion gestor, CajonEnMemoria sesionStorage}) pestana({
    CajonEnMemoria? sesionStorage,
  }) {
    final propio = sesionStorage ?? CajonEnMemoria();

    final gestor = GestorDeSesion(
      api: AuthApi(servidor.cliente),
      almacen: AlmacenSesionPorPestana(
        compartido: compartido,
        pestana: propio,
        ahora: () => reloj,
      ),
      logger: AppLogger.console(),
      ahora: () => reloj,
      candado: candado,
    );

    addTearDown(gestor.dispose);

    return (gestor: gestor, sesionStorage: propio);
  }

  /// F5: la misma pestaña (mismo `sessionStorage`), un gestor nuevo.
  ({GestorDeSesion gestor, CajonEnMemoria sesionStorage}) recargar(
    ({GestorDeSesion gestor, CajonEnMemoria sesionStorage}) p,
  ) {
    p.gestor.dispose();
    return pestana(sesionStorage: p.sesionStorage);
  }

  Future<void> entrarComo(GestorDeSesion g, String email) async {
    final r = await g.iniciarSesion(email: email, password: 'x');
    expect(r.isOk, isTrue, reason: 'No se pudo entrar como $email');
  }

  String? identidadDe(GestorDeSesion g) => switch (g.estado) {
    Autenticado(:final sesion) => sesion.identityId,
    _ => null,
  };

  test('A entra como X, B entra como Y, A RECARGA y sigue siendo X', () async {
    var a = pestana();
    final b = pestana();

    await entrarComo(a.gestor, 'facturacion@riseg.mx');
    await entrarComo(b.gestor, 'marlon@riseg.mx');

    a = recargar(a);
    await a.gestor.restaurar();

    expect(
      identidadDe(a.gestor),
      'i-facturacion',
      reason: 'La pestaña de facturación se volvió otra identidad al recargar.',
    );
    expect(a.gestor.identityIdActual, 'i-facturacion');

    // Y B tampoco cambió.
    expect(identidadDe(b.gestor), 'i-maestro');
  });

  test('A NO adopta la credencial de Y al refrescar', () async {
    final a = pestana();
    final b = pestana();

    await entrarComo(a.gestor, 'facturacion@riseg.mx');
    await entrarComo(b.gestor, 'marlon@riseg.mx');

    final token = (await a.gestor.tokenDeAccesoVigente()).when(
      ok: (t) => t,
      failure: (f) => fail(f.message),
    );
    final nuevo = await a.gestor.renovarTrasRechazo(token);

    expect(identidadDe(a.gestor), 'i-facturacion');
    expect(
      nuevo.when(ok: (t) => t, failure: (f) => fail(f.message)),
      startsWith('at_i-facturacion_'),
    );
  });

  test('si la credencial propia ya no sirve, pide entrar: NO toma la de otro', () async {
    var a = pestana();
    final b = pestana();

    await entrarComo(a.gestor, 'facturacion@riseg.mx');
    await entrarComo(b.gestor, 'marlon@riseg.mx');

    servidor.revocarSesionesDe('i-facturacion');

    a = recargar(a);
    await a.gestor.restaurar();
    expect(a.gestor.estado, isA<NoAutenticado>());

    // Reintentar (el botón del portón) tampoco la convierte en el Maestro.
    await a.gestor.restaurar();
    expect(a.gestor.estado, isA<NoAutenticado>());
    a = recargar(a);
    await a.gestor.restaurar();
    expect(a.gestor.estado, isA<NoAutenticado>());

    // Y el Maestro sigue con su sesión, en su pestaña y para pestañas nuevas.
    final nueva = pestana();
    await nueva.gestor.restaurar();
    expect(identidadDe(nueva.gestor), 'i-maestro');
  });

  test('una pestaña NUEVA toma la del último que entró', () async {
    final a = pestana();
    final b = pestana();

    await entrarComo(a.gestor, 'facturacion@riseg.mx');
    await entrarComo(b.gestor, 'marlon@riseg.mx');

    final nueva = pestana();
    await nueva.gestor.restaurar();

    expect(identidadDe(nueva.gestor), 'i-maestro');
  });

  test('cerrar sesión en A no toca la de Y', () async {
    final a = pestana();
    var b = pestana();

    await entrarComo(b.gestor, 'marlon@riseg.mx');
    await entrarComo(a.gestor, 'facturacion@riseg.mx');

    // A es la última que entró: su credencial es la compartida.
    await a.gestor.cerrarSesion();
    await a.gestor.avisoDeCierreEnVuelo;
    expect(a.gestor.estado, isA<NoAutenticado>());

    // B recarga y sigue siendo Y.
    b = recargar(b);
    await b.gestor.restaurar();
    expect(identidadDe(b.gestor), 'i-maestro');

    // La compartida era de X y se borró: una pestaña nueva no abre nada de X.
    final nueva = pestana();
    await nueva.gestor.restaurar();
    expect(identidadDe(nueva.gestor), isNot('i-facturacion'));
  });

  test('cerrar sesión en A borra la compartida si es de la misma identidad, y '
      'conserva la de Y si no', () async {
    final a = pestana();
    final b = pestana();

    await entrarComo(a.gestor, 'facturacion@riseg.mx');
    await entrarComo(b.gestor, 'marlon@riseg.mx');

    await a.gestor.cerrarSesion();

    final nueva = pestana();
    await nueva.gestor.restaurar();
    expect(
      identidadDe(nueva.gestor),
      'i-maestro',
      reason: 'Cerrar la sesión de X borró la sesión por omisión de Y.',
    );
  });

  test('ROTACIÓN entre dos pestañas de X sin reutilización, aunque Y sea la '
      'última que entró', () async {
    var a = pestana();
    await entrarComo(a.gestor, 'facturacion@riseg.mx');

    // Una segunda pestaña de X, que toma la sesión de X como pestaña nueva.
    var a2 = pestana();
    await a2.gestor.restaurar();
    expect(identidadDe(a2.gestor), 'i-facturacion');

    // Y entra después en otra pestaña: la compartida ya es de Y.
    final b = pestana();
    await entrarComo(b.gestor, 'marlon@riseg.mx');

    // Las dos de X rotan varias veces, alternando y también a la vez.
    for (var i = 0; i < 3; i++) {
      final ta = (await a.gestor.tokenDeAccesoVigente()).when(
        ok: (t) => t,
        failure: (f) => fail(f.message),
      );
      await a.gestor.renovarTrasRechazo(ta);

      final tb = (await a2.gestor.tokenDeAccesoVigente()).when(
        ok: (t) => t,
        failure: (f) => fail(f.message),
      );
      await a2.gestor.renovarTrasRechazo(tb);
    }

    a = recargar(a);
    a2 = recargar(a2);
    await (a.gestor.restaurar(), a2.gestor.restaurar()).wait;

    expect(
      servidor.presentados,
      servidor.presentados.toSet().toList(),
      reason: 'Hubo un token presentado dos veces: ${servidor.presentados}',
    );
    expect(identidadDe(a.gestor), 'i-facturacion');
    expect(identidadDe(a2.gestor), 'i-facturacion');
    expect(identidadDe(b.gestor), 'i-maestro');
  });

  group('La empresa recordada va por identidad', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('X y Y en el mismo navegador no comparten la empresa recordada', () async {
      final a = pestana();
      final b = pestana();

      await entrarComo(a.gestor, 'facturacion@riseg.mx');
      await entrarComo(b.gestor, 'marlon@riseg.mx');

      final deA = AlmacenCompanyRecordadaPreferencias(
        identidad: () => a.gestor.identityIdActual,
      );
      final deB = AlmacenCompanyRecordadaPreferencias(
        identidad: () => b.gestor.identityIdActual,
      );

      await deA.escribir('company-de-facturacion');
      await deB.escribir('company-del-maestro');

      expect(await deA.leer(), 'company-de-facturacion');
      expect(await deB.leer(), 'company-del-maestro');

      await deB.borrar();
      expect(await deA.leer(), 'company-de-facturacion');
      expect(await deB.leer(), isNull);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys(),
        {AlmacenCompanyRecordadaPreferencias.claveDe('i-facturacion')},
      );
    });

    test('sin identidad (escritorio) la clave es la de siempre', () async {
      const escritorio = AlmacenCompanyRecordadaPreferencias();
      await escritorio.escribir('c-1');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {AlmacenCompanyRecordadaPreferencias.nombreClave});
    });
  });

  group('El almacén por pestaña, solo', () {
    CredencialRemota credencial(String identidad, String sesion, String token) =>
        CredencialRemota(
          refreshToken: token,
          refreshExpiresAt: t0.add(const Duration(days: 7)),
          identityId: identidad,
          sessionId: sesion,
          email: '$identidad@riseg.mx',
        );

    test('entrar deja la sesión por omisión y el mapa de sesiones', () async {
      final almacen = AlmacenSesionPorPestana(
        compartido: compartido,
        pestana: CajonEnMemoria(),
        ahora: () => reloj,
      );

      await almacen.escribirAlEntrar(credencial('i-x', 's-1', 'rt_a'));

      expect(
        compartido.valores.keys,
        containsAll([
          AlmacenSesionPorPestana.clavePorOmision,
          AlmacenSesionPorPestana.claveDeSesiones,
        ]),
      );
    });

    test('las sesiones caducadas se depuran del mapa', () async {
      final pestanaX = CajonEnMemoria();
      final almacen = AlmacenSesionPorPestana(
        compartido: compartido,
        pestana: pestanaX,
        ahora: () => reloj,
      );

      await almacen.escribirAlEntrar(credencial('i-x', 's-1', 'rt_a'));
      reloj = t0.add(const Duration(days: 8));
      await almacen.escribirAlEntrar(
        CredencialRemota(
          refreshToken: 'rt_b',
          refreshExpiresAt: reloj.add(const Duration(days: 7)),
          identityId: 'i-x',
          sessionId: 's-2',
          email: 'x@riseg.mx',
        ),
      );

      final mapa =
          jsonDecode(compartido.valores[AlmacenSesionPorPestana.claveDeSesiones]!)
              as Map<String, dynamic>;
      expect(mapa.keys, ['s-2']);
    });
  });
}

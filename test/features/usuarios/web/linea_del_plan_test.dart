// LA LÍNEA DEL PLAN DE USUARIOS: la barra que se llena, y cuándo NO se pinta.
//
// ## Por qué existe, y es una queja del dueño del 30 de noviembre de 2026
//
// «1 de 5 accesos de tu plan» era una línea de texto apagado entre otras, así que
// **llegar al límite no se veía venir**: el día que no quedara ninguno, quien administra
// el equipo se enteraba al recibir un error del servidor. La barra lo hace medible de un
// vistazo y cambia de color **antes** de toparse.
//
// ## 🚫 Lo que estas pruebas vigilan, y que las del modelo NO pueden
//
// En qué número cambia el color y qué frase sale lo fijan las pruebas de
// `CapacidadDeAccesos` —son cuatro salidas de una regla, y una prueba de pantalla por
// salida no diría cuál se rompió—. **Aquí se mide el cableado**: que la pantalla la
// llame, con el tono que le toca, y —sobre todo— **que NO pinte una barra cuando no hay
// nada que pintar**. Es la lección de D-88: un componente impecable al que nadie llama
// deja las dos suites en verde y no sale nunca.
//
// ⚠️ **Y es la PRIMERA prueba de pantalla de Usuarios.** La pantalla existía desde la
// etapa 2A sin ninguna, así que el arnés de abajo es nuevo: cliente falso, sesión y
// `GuardiaDeSalida`, igual que el de la pestaña Comercial y por la misma razón.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riseg_one/core/api/api_client.dart';
import 'package:riseg_one/core/api/api_client_autenticado.dart';
import 'package:riseg_one/core/auth/almacen_sesion_remota.dart';
import 'package:riseg_one/core/auth/auth_api.dart';
import 'package:riseg_one/core/auth/gestor_de_sesion.dart';
import 'package:riseg_one/core/auth/sesion_remota.dart';
import 'package:riseg_one/core/config/api_config.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/core/trabajo_sin_guardar/guardia_de_salida.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';
import 'package:riseg_one/features/usuarios/web/datos/usuarios_repositorio_http.dart';
import 'package:riseg_one/features/usuarios/web/presentation/usuarios_web_screen.dart';

class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async =>
      guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

void main() {
  const empresa = '0193f0aa-0000-7000-8000-000000000001';

  final t0 = DateTime.utc(2026, 11, 30, 18);

  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  /// Un miembro, para que la lista no salga vacía: con cero filas la pantalla pinta su
  /// estado vacío y la línea del plan podría no llegar a montarse.
  final miembros = [
    {
      'accessId': '0193f0aa-0000-7000-8000-00000000000a',
      'identityId': '0193f0aa-0000-7000-8000-00000000000b',
      'email': 'ana@ejemplo.mx',
      'displayName': 'Ana Torres',
      'role': 'maestro',
      'grantedAt': '2026-01-10T18:00:00Z',
      'permissionCount': 12,
      'protectedPermissionCount': 3,
    },
  ];

  /// La capacidad tal como la manda `GET …/access-capacity`.
  ///
  /// `null` en [capacidad] **no es cero**: es la respuesta que no se pudo leer, y la
  /// pantalla la distingue —es el quinto caso del dueño—.
  Future<ApiClientAutenticado> cliente({
    Map<String, Object?>? capacidad,
    int estatusDeCapacidad = 200,
  }) async {
    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        if (p.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'accessToken': 'at_1',
              'accessExpiresAt': t0.add(const Duration(minutes: 30)).toIso8601String(),
              'refreshToken': 'rt_1',
              'refreshExpiresAt': t0.add(const Duration(days: 14)).toIso8601String(),
              'sessionId': '0193f0aa-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0aa-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Torres',
              'email': 'ana@ejemplo.mx',
            }),
            200,
          );
        }

        if (p.url.path.endsWith('/access-capacity')) {
          return http.Response(
            jsonEncode(capacidad ?? const <String, Object?>{}),
            estatusDeCapacidad,
          );
        }

        if (p.url.path.endsWith('/access')) {
          return http.Response(jsonEncode(miembros), 200);
        }

        if (p.url.path.endsWith('/permissions')) {
          return http.Response(jsonEncode(const []), 200);
        }

        return http.Response(jsonEncode(const {}), 200);
      }),
      logger: AppLogger.console(),
    );

    final gestor = GestorDeSesion(
      api: AuthApi(desnudo),
      almacen: _Almacen(),
      logger: AppLogger.console(),
      ahora: () => t0,
    );

    addTearDown(gestor.dispose);
    await gestor.iniciarSesion(email: 'ana@ejemplo.mx', password: 'x');

    return ApiClientAutenticado(cliente: desnudo, gestor: gestor);
  }

  Map<String, Object?> capacidadDe({required int total, required int usados}) => {
    'companyId': empresa,
    'included': total,
    'extra': 0,
    'total': total,
    'usage': usados,
    'remaining': total - usados,
  };

  Future<void> montar(WidgetTester tester, ApiClientAutenticado api) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: UsuariosWebScreen(
            repositorio: UsuariosRepositorioHttp(api),
            empresaId: empresa,
            nombreDeLaEmpresa: 'Empresa de prueba',
            identidadPropia: null,
            alPerderMiAcceso: () {},
            guardia: GuardiaDeSalida(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
  }

  /// El tono con el que se pintó la barra, leído del widget de verdad.
  RisegStatusTone tonoDeLaBarra(WidgetTester tester) => tester
      .widget<RisegProgressBar>(find.byKey(claveDeLaBarraDelPlan))
      .tone;

  group('la barra del plan se pinta y cambia de color', () {
    testWidgets('a la mitad: barra azul y el texto al lado', (tester) async {
      await montar(tester, await cliente(capacidad: capacidadDe(total: 5, usados: 2)));

      expect(find.byKey(claveDeLaBarraDelPlan), findsOneWidget);
      expect(tonoDeLaBarra(tester), RisegStatusTone.info);
      expect(
        find.text(
          '2 de 5 accesos de tu plan, en todas tus empresas. '
          'Cada invitación aparta uno.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('casi llena: 4 de 5 es ÁMBAR y dice que queda 1', (tester) async {
      await montar(tester, await cliente(capacidad: capacidadDe(total: 5, usados: 4)));

      expect(tonoDeLaBarra(tester), RisegStatusTone.warning);
      expect(
        find.text(
          '4 de 5 accesos de tu plan, en todas tus empresas · queda 1. '
          'Cada invitación aparta uno.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('llena: 5 de 5 es ROJO y dice que no queda ninguno', (tester) async {
      await montar(tester, await cliente(capacidad: capacidadDe(total: 5, usados: 5)));

      expect(tonoDeLaBarra(tester), RisegStatusTone.error);
      expect(
        find.text(
          '5 de 5 accesos de tu plan, en todas tus empresas · no queda ninguno. '
          'Cada invitación aparta uno.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('vacía: 0 de 5 SÍ pinta barra, en cero', (tester) async {
      // 🔑 Un 0 % es una afirmación verdadera —«no usas ninguno de tus cinco»— y es
      // distinta de no saberlo. Por eso aquí sí hay barra.
      await montar(tester, await cliente(capacidad: capacidadDe(total: 5, usados: 0)));

      expect(find.byKey(claveDeLaBarraDelPlan), findsOneWidget);
      expect(
        tester.widget<RisegProgressBar>(find.byKey(claveDeLaBarraDelPlan)).porcentaje,
        0,
      );
    });
  });

  group('🚫 cuándo NO se pinta ninguna barra', () {
    testWidgets('sin dato: se dice que no se pudo, y NO hay barra en cero', (
      tester,
    ) async {
      // ⚠️ **ES EL CASO QUE EL DUEÑO PIDIÓ EXPLÍCITAMENTE.** Una barra vacía diría «no
      // usas ningún acceso», que es una afirmación FALSA cuando la verdad es que no se
      // pudo leer. Se dice que no se pudo, y se ofrece reintentar.
      await montar(tester, await cliente(estatusDeCapacidad: 500));

      expect(find.byKey(claveDeLaBarraDelPlan), findsNothing);
      expect(find.textContaining('No se pudo leer el uso de tu plan'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('con el total en CERO tampoco, y el texto sí sale', (tester) async {
      // No hay nada que llenar, y `usados / 0` es `NaN`: una barra con `NaN` no se queda
      // vacía, se pinta ROTA.
      await montar(tester, await cliente(capacidad: capacidadDe(total: 0, usados: 0)));

      expect(find.byKey(claveDeLaBarraDelPlan), findsNothing);
      expect(
        find.text(
          '0 de 0 accesos de tu plan, en todas tus empresas · no queda ninguno. '
          'Cada invitación aparta uno.',
        ),
        findsOneWidget,
      );
    });
  });

  group('en celular', () {
    testWidgets('el nombre se lee entero y el alcance baja de renglón', (tester) async {
      // Antes, el alcance y la insignia se comían el ancho de la fila y el nombre
      // salía letra por letra, de arriba abajo.
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await montar(tester, await cliente(capacidad: capacidadDe(total: 5, usados: 2)));

      expect(tester.takeException(), isNull);
      final nombre = tester.getRect(find.text('Ana Torres'));
      expect(nombre.height, lessThan(30), reason: 'el nombre cabe en un renglón');
      final insignia = tester.getRect(find.text('Maestro'));
      expect(insignia.top, greaterThan(nombre.bottom), reason: 'la insignia va debajo');
    });
  });
}

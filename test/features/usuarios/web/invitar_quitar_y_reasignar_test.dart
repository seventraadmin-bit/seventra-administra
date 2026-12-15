// E5 · INVITAR, QUITAR Y REASIGNAR, en la pantalla y contra un servidor de mentira que
// anota lo que se le pide.
//
// Lo que aquí importa es **qué viaja**: un permiso protegido dentro de una invitación, una
// reasignación sin entregar el último sueldo o un «me voy» que nadie eligió son errores
// que en pantalla no se ven.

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
import 'package:riseg_one/features/usuarios/web/datos/usuarios_repositorio_http.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';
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

const _empresa = '0193f0aa-0000-7000-8000-000000000001';
const _ana = '0193f0aa-0000-7000-8000-0000000000a1';
const _laura = '0193f0aa-0000-7000-8000-0000000000b1';
const _pedro = '0193f0aa-0000-7000-8000-0000000000c1';

Map<String, Object?> _miembro(
  String identidad,
  String nombre, {
  required String rol,
  int permisos = 0,
  int protegidos = 0,
}) => {
  // El acceso y la persona son dos identificadores, y confundirlos es fácil: aquí son
  // distintos a propósito.
  'accessId': 'acceso-de-$nombre',
  'identityId': identidad,
  'email': '${nombre.toLowerCase()}@ejemplo.mx',
  'displayName': nombre,
  'role': rol,
  'grantedAt': '2026-11-02T18:00:00Z',
  'permissionCount': permisos,
  'protectedPermissionCount': protegidos,
};

Map<String, Object?> _permiso(
  String codigo,
  String nombre, {
  String? modulo,
  bool protegido = false,
}) => {
  'code': codigo,
  'name': nombre,
  'moduleCode': modulo,
  'maestroAutoGrant': !protegido,
};

Map<String, Object?> _invitacion(
  String id,
  String nombre, {
  bool vencida = false,
}) => {
  'id': id,
  'email': '${nombre.toLowerCase()}@ejemplo.mx',
  'displayName': nombre,
  'role': 'user',
  'permissions': ['clients_services.read'],
  'invitedByName': 'Ana',
  'createdAt': '2026-12-15T18:00:00Z',
  'lastSentAt': '2026-12-15T18:00:00Z',
  'expiresAt': vencida ? '2026-12-12T18:00:00Z' : '2026-12-22T18:00:00Z',
  'isExpired': vencida,
};

/// Contesta lo de siempre, salvo lo que cada prueba cambie en [propias], y **anota** todo
/// lo que no sea una lectura.
class _Servidor {
  _Servidor(this.propias);

  /// `'MÉTODO final/de/la/ruta'` → (estatus, cuerpo).
  final Map<String, (int, Object?)> propias;

  final escrituras = <(String ruta, Object? cuerpo)>[];

  Future<http.Response> atender(http.Request p) async {
    final ruta = p.url.path.split('/companies/$_empresa').last;

    if (p.method != 'GET' && !ruta.contains('/auth/')) {
      escrituras.add((
        '${p.method} $ruta',
        p.body.isEmpty ? null : jsonDecode(p.body),
      ));
    }

    if (propias['${p.method} $ruta'] case (final estatus, final cuerpo)) {
      return http.Response(
        cuerpo == null ? '' : jsonEncode(cuerpo),
        estatus,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }

    final Object cuerpo = switch (ruta) {
      final r when r.endsWith('/auth/login') => {
        'accessToken': 'at_1',
        'accessExpiresAt': '2030-01-01T00:00:00Z',
        'refreshToken': 'rt_1',
        'refreshExpiresAt': '2030-01-01T00:00:00Z',
        'sessionId': '0193f0aa-0000-7000-8000-00000000aaaa',
        'identityId': _ana,
        'displayName': 'Ana',
        'email': 'ana@ejemplo.mx',
      },
      '/access' => [
        _miembro(_ana, 'Ana', rol: 'maestro', permisos: 2, protegidos: 2),
        _miembro(_laura, 'Laura', rol: 'user', permisos: 3, protegidos: 1),
        _miembro(_pedro, 'Pedro', rol: 'user', permisos: 6),
      ],
      '/permissions' => [
        _permiso('organizacion.ver', 'Consultar la organización'),
        _permiso('company.audit.read', 'Consultar la auditoría de la empresa'),
        _permiso(
          'clients_services.read',
          'Consultar clientes y servicios',
          modulo: 'clients_services',
        ),
        _permiso(
          'clients_services.manage',
          'Administrar clientes y servicios',
          modulo: 'clients_services',
        ),
        _permiso(
          'clients_services.pricing.manage',
          'Cambiar precios y condiciones comerciales',
          modulo: 'clients_services',
        ),
        _permiso(
          'servicios_eventuales.cobrar',
          'Cobrar un servicio eventual',
          modulo: 'clients_services',
        ),
        _permiso(
          'personal.sueldo.ver',
          'Consultar el sueldo del personal',
          modulo: 'personal',
          protegido: true,
        ),
        _permiso(
          'personal.sueldo.cambiar',
          'Cambiar el sueldo del personal',
          modulo: 'personal',
          protegido: true,
        ),
      ],
      '/access-capacity' => {
        'companyId': _empresa,
        'included': 10,
        'extra': 0,
        'total': 10,
        'usage': 5,
        'remaining': 5,
      },
      '/invitations' => [
        _invitacion('inv-1', 'Diego'),
        _invitacion('inv-2', 'Sofia', vencida: true),
      ],
      '/invitations/check' => {'standing': 'none'},
      '/access/acceso-de-Ana/permissions' => [
        'personal.sueldo.ver',
        'personal.sueldo.cambiar',
      ],
      // Laura ya tiene uno de los dos protegidos.
      '/access/acceso-de-Laura/permissions' => [
        'personal.sueldo.ver',
        'clients_services.read',
      ],
      _ => const <Object?>[],
    };

    return http.Response(
      jsonEncode(cuerpo),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

void main() {
  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  late bool meSacaron;

  Future<_Servidor> montar(
    WidgetTester tester, {
    Map<String, (int, Object?)> propias = const {},
  }) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    meSacaron = false;

    final servidor = _Servidor(propias);
    final desnudo = ApiClient(
      config: config,
      cliente: MockClient(servidor.atender),
      logger: AppLogger.console(),
    );

    final gestor = GestorDeSesion(
      api: AuthApi(desnudo),
      almacen: _Almacen(),
      logger: AppLogger.console(),
      ahora: () => DateTime.utc(2026, 12, 15, 18),
    );

    addTearDown(gestor.dispose);
    await gestor.iniciarSesion(email: 'ana@ejemplo.mx', password: 'x');

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: UsuariosWebScreen(
            repositorio: UsuariosRepositorioHttp(
              ApiClientAutenticado(cliente: desnudo, gestor: gestor),
            ),
            empresaId: _empresa,
            nombreDeLaEmpresa: 'Empresa de prueba',
            identidadPropia: _ana,
            alPerderMiAcceso: () => meSacaron = true,
            guardia: GuardiaDeSalida(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    return servidor;
  }

  Future<void> tocar(WidgetTester tester, Finder que) async {
    await tester.ensureVisible(que);
    await tester.tap(que);
    await tester.pumpAndSettle();
  }

  bool marcada(WidgetTester tester, String etiqueta) =>
      tester.widget<RisegCheckbox>(_casilla(etiqueta)).value;

  group('la lista', () {
    testWidgets('dice quién falta por aceptar y quién ya venció', (tester) async {
      await montar(tester);

      // La vencida NO cuenta arriba: ya no aparta nada.
      expect(
        find.text(
          '3 personas con acceso a esta empresa · 1 invitación por aceptar',
        ),
        findsOneWidget,
      );
      expect(find.text('Por aceptar'), findsOneWidget);
      expect(find.text('Vencida'), findsOneWidget);
      expect(find.text('Vence el 22/dic/2026'), findsOneWidget);
      expect(
        find.text('Venció el 12/dic/2026 · ya no aparta un acceso'),
        findsOneWidget,
      );
      expect(find.text(' (tú)'), findsOneWidget);
    });

    testWidgets('si las invitaciones no se leen, las personas siguen ahí', (
      tester,
    ) async {
      await montar(
        tester,
        propias: {
          'GET /invitations': (500, {'code': 'x', 'message': 'Falló.'}),
        },
      );

      expect(
        find.textContaining('No se pudieron leer las invitaciones.'),
        findsOneWidget,
      );
      expect(find.text('Laura'), findsOneWidget);
    });

    testWidgets('reenviar y cancelar van por la invitación correcta', (
      tester,
    ) async {
      final servidor = await montar(
        tester,
        propias: {
          'POST /invitations/inv-1/resend': (
            200,
            {'invitation': _invitacion('inv-1', 'Diego'), 'emailSent': true},
          ),
          'DELETE /invitations/inv-1': (204, null),
        },
      );

      await tocar(tester, find.text('Reenviar'));
      expect(servidor.escrituras.single.$1, 'POST /invitations/inv-1/resend');

      // Cancelar una viva pregunta antes: el enlace que esa persona tiene deja de servir.
      await tocar(tester, find.text('Cancelar'));
      expect(servidor.escrituras, hasLength(1));

      await tocar(tester, find.text('Cancelar la invitación'));
      expect(servidor.escrituras.last.$1, 'DELETE /invitations/inv-1');
    });
  });

  group('invitar', () {
    Future<void> abrir(WidgetTester tester) =>
        tocar(tester, find.byKey(const Key('invitar-persona')));

    Future<void> escribir(WidgetTester tester, String campo, String texto) =>
        tester.enterText(
          find.descendant(
            of: find.byKey(Key(campo)),
            matching: find.byType(EditableText),
          ),
          texto,
        );

    testWidgets('al abrir no hay nada marcado, y nada protegido en la lista', (
      tester,
    ) async {
      await montar(tester);
      await abrir(tester);

      expect(find.text('0 permisos marcados'), findsOneWidget);

      await tocar(tester, find.byKey(const Key('invitar-ver-todos')));

      expect(_casilla('Consultar clientes y servicios'), findsOneWidget);
      expect(_casilla('Consultar el sueldo del personal'), findsNothing);
    });

    testWidgets('Comercial deja SIN marcar lo que mueve dinero, y eso viaja', (
      tester,
    ) async {
      final servidor = await montar(
        tester,
        propias: {
          'POST /invitations': (
            201,
            {'invitation': _invitacion('inv-3', 'Luis'), 'emailSent': true},
          ),
        },
      );
      await abrir(tester);

      await escribir(tester, 'invitar-correo', 'luis@ejemplo.mx');
      await escribir(tester, 'invitar-nombre', 'Luis');
      await tocar(tester, find.text('Comercial'));

      expect(marcada(tester, 'Cambiar precios y condiciones comerciales'), isFalse);

      await tocar(tester, find.byKey(const Key('invitar-enviar')));

      final (ruta, cuerpo) = servidor.escrituras.last;

      expect(ruta, 'POST /invitations');
      expect(cuerpo, {
        'displayName': 'Luis',
        'email': 'luis@ejemplo.mx',
        'role': 'user',
        'permissions': ['clients_services.manage', 'clients_services.read'],
      });
      expect(find.text('Enviar invitación'), findsNothing);
      expect(find.textContaining('Invitación enviada a Luis.'), findsOneWidget);
    });

    testWidgets('Solo consulta no regala la auditoría', (tester) async {
      await montar(tester);
      await abrir(tester);
      await tocar(tester, find.text('Solo consulta'));
      await tocar(tester, find.byKey(const Key('invitar-ver-todos')));

      expect(marcada(tester, 'Consultar la organización'), isTrue);
      expect(marcada(tester, 'Consultar clientes y servicios'), isTrue);
      expect(marcada(tester, 'Administrar clientes y servicios'), isFalse);
      expect(marcada(tester, 'Consultar la auditoría de la empresa'), isFalse);
    });

    testWidgets('a un Maestro no se le mandan permisos sueltos', (tester) async {
      final servidor = await montar(
        tester,
        propias: {
          'POST /invitations': (
            201,
            {'invitation': _invitacion('inv-3', 'Luis'), 'emailSent': true},
          ),
        },
      );
      await abrir(tester);

      await escribir(tester, 'invitar-correo', 'luis@ejemplo.mx');
      await escribir(tester, 'invitar-nombre', 'Luis');
      await tocar(tester, find.text('Comercial'));
      await tocar(tester, find.widgetWithText(RisegOpcion, 'Maestro'));

      expect(find.text('Sus permisos'), findsNothing);

      await tocar(tester, find.byKey(const Key('invitar-enviar')));

      final cuerpo = servidor.escrituras.last.$2! as Map<String, Object?>;

      expect(cuerpo['role'], 'maestro');
      expect(cuerpo['permissions'], isEmpty);
    });

    testWidgets('si el servidor dice que no, lo escrito sigue ahí', (
      tester,
    ) async {
      await montar(
        tester,
        propias: {
          'POST /invitations': (
            409,
            {
              'code': 'capacity_exceeded',
              'message': 'Ya usas los 10 accesos de tu plan.',
            },
          ),
        },
      );
      await abrir(tester);

      await escribir(tester, 'invitar-correo', 'luis@ejemplo.mx');
      await escribir(tester, 'invitar-nombre', 'Luis');
      await tocar(tester, find.byKey(const Key('invitar-enviar')));

      expect(
        find.textContaining('Ya usas los 10 accesos de tu plan.'),
        findsOneWidget,
      );
      expect(find.text('luis@ejemplo.mx'), findsOneWidget);
      expect(find.text('Enviar invitación'), findsOneWidget);
    });

    testWidgets('si el correo no salió, se dice y no se da por enviada', (
      tester,
    ) async {
      await montar(
        tester,
        propias: {
          'POST /invitations': (
            201,
            {'invitation': _invitacion('inv-3', 'Luis'), 'emailSent': false},
          ),
        },
      );
      await abrir(tester);

      await escribir(tester, 'invitar-correo', 'luis@ejemplo.mx');
      await escribir(tester, 'invitar-nombre', 'Luis');
      await tocar(tester, find.byKey(const Key('invitar-enviar')));

      expect(find.textContaining('el correo no salió'), findsOneWidget);
      expect(find.textContaining('Invitación enviada'), findsNothing);
    });

    testWidgets('avisa si esa persona ya tuvo acceso', (tester) async {
      await montar(
        tester,
        propias: {
          'POST /invitations/check': (
            200,
            {
              'standing': 'had_access',
              'displayName': 'Pedro Salas',
              'until': '2026-12-15T18:00:00Z',
            },
          ),
        },
      );
      await abrir(tester);

      await escribir(tester, 'invitar-correo', 'pedro@ejemplo.mx');
      await tocar(
        tester,
        find.descendant(
          of: find.byKey(const Key('invitar-nombre')),
          matching: find.byType(EditableText),
        ),
      );

      expect(
        find.textContaining(
          'Pedro Salas ya tuvo acceso a esta empresa, hasta el 15/dic/2026.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Sus permisos de antes no regresan'), findsOneWidget);
    });

    testWidgets('invitar de nuevo a una vencida llega con sus datos', (
      tester,
    ) async {
      await montar(tester);
      await tocar(tester, find.text('Invitar de nuevo'));

      expect(find.text('sofia@ejemplo.mx'), findsWidgets);
      expect(find.text('1 permiso marcado'), findsOneWidget);
    });
  });

  group('quitar el acceso', () {
    testWidgets('va por la PERSONA y no por su periodo de acceso', (tester) async {
      final servidor = await montar(
        tester,
        propias: {'DELETE /access/$_pedro': (204, null)},
      );

      await tocar(tester, find.text('Pedro'));
      expect(
        find.text('Con acceso desde el 2/nov/2026'),
        findsOneWidget,
      );

      await tocar(tester, find.byKey(const Key('quitar-acceso')));

      expect(find.text('¿Quitarle el acceso a Pedro?'), findsOneWidget);
      expect(find.textContaining('Sus 6 permisos no se guardan.'), findsOneWidget);
      expect(servidor.escrituras, isEmpty);

      await tocar(tester, find.byKey(const Key('quitar-acceso-confirmar')));

      expect(servidor.escrituras.single.$1, 'DELETE /access/$_pedro');
      // El panel se fue con la persona.
      expect(find.byKey(const Key('quitar-acceso')), findsNothing);
    });

    testWidgets('en la ficha propia no se ofrece', (tester) async {
      await montar(tester);
      await tocar(tester, find.text('Ana'));

      expect(find.text('Permisos protegidos'), findsOneWidget);
      expect(find.byKey(const Key('quitar-acceso')), findsNothing);
    });
  });

  group('reasignar la administración', () {
    Future<void> abrir(WidgetTester tester) =>
        tocar(tester, find.byKey(const Key('reasignar-administracion')));

    bool sePuede(WidgetTester tester) =>
        tester
            .widget<RisegButton>(find.byKey(const Key('reasignar-confirmar')))
            .onPressed !=
        null;

    testWidgets('para irse hay que entregar lo que nadie más tiene', (
      tester,
    ) async {
      final servidor = await montar(
        tester,
        propias: {'POST /administration/transfer': (204, null)},
      );
      await abrir(tester);

      await tocar(tester, find.widgetWithText(RisegOpcion, 'Laura'));
      await tocar(
        tester,
        find.widgetWithText(RisegOpcion, 'Quitar mi acceso a esta empresa'),
      );

      // «Ver» ya lo tiene Laura; el que falta es «Cambiar».
      expect(
        find.textContaining('Falta «Cambiar el sueldo del personal».'),
        findsOneWidget,
      );
      expect(find.text('Falta: 1 permiso por entregar.'), findsOneWidget);
      expect(sePuede(tester), isFalse);

      await tocar(tester, _casilla('Cambiar el sueldo del personal'));
      expect(sePuede(tester), isTrue);

      await tocar(tester, find.byKey(const Key('reasignar-confirmar')));

      final (ruta, cuerpo) = servidor.escrituras.single;

      expect(ruta, 'POST /administration/transfer');
      expect(cuerpo, {
        'identityId': _laura,
        'permissions': ['personal.sueldo.cambiar'],
        'leave': true,
      });
      expect(meSacaron, isTrue);
    });

    testWidgets('quedándose no hace falta entregar nada, y nadie sale', (
      tester,
    ) async {
      final servidor = await montar(
        tester,
        propias: {'POST /administration/transfer': (204, null)},
      );
      await abrir(tester);

      await tocar(tester, find.widgetWithText(RisegOpcion, 'Laura'));
      expect(sePuede(tester), isFalse, reason: 'falta decir qué pasa con uno');

      await tocar(
        tester,
        find.widgetWithText(RisegOpcion, 'Me quedo también como Maestro'),
      );
      await tocar(tester, find.byKey(const Key('reasignar-confirmar')));

      final cuerpo = servidor.escrituras.single.$2! as Map<String, Object?>;

      expect(cuerpo['leave'], isFalse);
      expect(cuerpo['permissions'], isEmpty);
      expect(meSacaron, isFalse);
    });

    testWidgets('cambiar de persona borra lo marcado para la anterior', (
      tester,
    ) async {
      await montar(tester);
      await abrir(tester);

      await tocar(tester, find.widgetWithText(RisegOpcion, 'Laura'));
      await tocar(tester, _casilla('Cambiar el sueldo del personal'));
      await tocar(tester, find.widgetWithText(RisegOpcion, 'Pedro'));

      expect(marcada(tester, 'Cambiar el sueldo del personal'), isFalse);
    });
  });
}

Finder _casilla(String etiqueta) => find.byWidgetPredicate(
  (w) => w is RisegCheckbox && w.label == etiqueta,
);

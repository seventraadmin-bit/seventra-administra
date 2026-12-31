// EL RFC AL NACER (corrida del 30-dic-2026) · el encadenado de `crearConRfc`.
//
// El alta del servidor no recibe RFC; el RFC vive en el expediente. Lo que se fija aquí
// es lo que sólo existe de este lado:
//
//  1. que tras el alta se LEE el expediente y se devuelve su `profileVersion`, porque el
//     `PUT` reemplaza y sin ella el servidor contesta 409;
//  2. que el RFC viaja normalizado;
//  3. que si el RFC falla, el resultado dice que la empresa SÍ existe, para que nadie
//     la cree dos veces.

import 'dart:convert';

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
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/organizacion/web/datos/empresas_repositorio_http.dart';

class _Almacen implements AlmacenSesionRemota {
  CredencialRemota? guardada;

  @override
  Future<CredencialRemota?> leer() async => guardada;

  @override
  Future<void> escribir(CredencialRemota credencial) async => guardada = credencial;

  @override
  Future<void> borrar() async => guardada = null;
}

class _Pedida {
  _Pedida(this.metodo, this.ruta, this.cuerpo);

  final String metodo;
  final String ruta;
  final String cuerpo;
}

void main() {
  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  final t0 = DateTime.utc(2026, 12, 30, 12);

  const org = '0193f0a0-0000-7000-8000-0000000000aa';
  const empresa = '0193f0a0-0000-7000-8000-00000000c0de';

  Map<String, Object?> expediente() => {
    'companyId': empresa,
    'name': 'Aceros del Norte',
    'legalName': 'ACEROS DEL NORTE SA DE CV',
    'taxId': null,
    'legalRep': null,
    'slogan': null,
    'fiscalRegimeCode': null,
    'address': null,
    'contact': null,
    'profileVersion': 1,
    'fiscalCardReady': false,
    'documentColor': null,
  };

  Future<(EmpresasRepositorioHttp, List<_Pedida>)> repositorio({
    int estadoDelPut = 200,
  }) async {
    final pedidas = <_Pedida>[];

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
              'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0a0-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Torres',
              'email': 'ana@ejemplo.mx',
            }),
            200,
          );
        }

        pedidas.add(_Pedida(p.method, p.url.path, p.body));

        if (p.method == 'POST' && p.url.path.endsWith('/organizations/$org/companies')) {
          return http.Response(
            jsonEncode({
              'id': empresa,
              'organizationId': org,
              'name': 'Aceros del Norte',
              'status': 'active',
              'createdAt': '2026-12-30T12:00:00Z',
            }),
            201,
          );
        }
        if (p.method == 'GET' && p.url.path.endsWith('/companies/$empresa/profile')) {
          return http.Response(jsonEncode(expediente()), 200);
        }
        if (p.method == 'PUT' && p.url.path.endsWith('/companies/$empresa/profile')) {
          return estadoDelPut == 200
              ? http.Response(jsonEncode({...expediente(), 'taxId': 'AND010101AB1'}), 200)
              : http.Response(
                  jsonEncode({'code': 'entrada_invalida', 'message': 'No se pudo.'}),
                  estadoDelPut,
                );
        }
        return http.Response('{}', 404);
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

    return (
      EmpresasRepositorioHttp(ApiClientAutenticado(cliente: desnudo, gestor: gestor)),
      pedidas,
    );
  }

  test('crea, lee el expediente y guarda el RFC con su versión', () async {
    final (repo, pedidas) = await repositorio();

    final alta = await repo.crearConRfc(
      organizationId: org,
      nombre: 'Aceros del Norte',
      rfc: ' and010101ab1 ',
      razonSocial: 'ACEROS DEL NORTE SA DE CV',
    );

    expect(alta.completa, isTrue);
    expect(alta.empresaId, empresa);
    expect(pedidas.map((p) => p.metodo), ['POST', 'GET', 'PUT']);

    final put = jsonDecode(pedidas.last.cuerpo) as Map<String, dynamic>;
    expect(put['taxId'], 'AND010101AB1');
    expect(put['profileVersion'], 1);
    // LO QUE YA TENÍA SE DEVUELVE TAL CUAL: el PUT reemplaza.
    expect(put['legalName'], 'ACEROS DEL NORTE SA DE CV');
    // Y EL ALTA NO MANDA RFC: el servidor no lo recibe ahí.
    expect(jsonDecode(pedidas.first.cuerpo), isNot(contains('taxId')));
  });

  test('si el RFC falla, dice que la empresa SÍ existe', () async {
    final (repo, _) = await repositorio(estadoDelPut: 400);

    final alta = await repo.crearConRfc(
      organizationId: org,
      nombre: 'Aceros del Norte',
      rfc: 'AND010101AB1',
    );

    expect(alta.completa, isFalse);
    expect(alta.falloAlCrear, isNull);
    expect(alta.empresaId, empresa);
    expect(alta.falloDelRfc, isNotNull);
  });
}

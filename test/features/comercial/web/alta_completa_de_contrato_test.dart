// EL CABLE DEL ALTA COMPLETA — C7-1
//
// 🚫 **POR QUÉ ESTE ARCHIVO EXISTE Y NO BASTAN LAS DOS SUITES.** La del backend prueba que
// `POST …/contracts/with-services` escribe todo o nada; la de la web prueba que el asistente
// recoge lo que la persona captura. **Las dos pueden estar verdes con el cable torcido**: un
// campo que la web manda con otro nombre, un `step` que el servidor manda y el parser de la
// web tira. Eso no lo ve ninguna de las dos — lo ve esto.
//
// 🔑 **Y YA CAZÓ UNO.** `ApiErrorParser` conserva del cuerpo de un error **una lista
// blanca** de claves, y `step` y `piece` no estaban: el servidor los mandaba y la web los
// **descartaba en silencio**, así que el asistente nunca habría podido abrir el paso que
// falló. Las dos suites seguían verdes.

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
import 'package:riseg_one/core/error/failure.dart';
import 'package:riseg_one/core/fechas/dia_de_negocio.dart';
import 'package:riseg_one/core/logging/app_logger.dart';
import 'package:riseg_one/features/comercial/web/datos/condiciones_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/datos/contratos_repositorio_http.dart';
import 'package:riseg_one/features/comercial/web/modelos/condicion_comercial.dart';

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
  final config = ApiConfig.resolve(
    raw: 'http://localhost:5199',
  ).when(ok: (c) => c, failure: (f) => throw StateError(f.message));

  final t0 = DateTime.utc(2026, 12, 11, 12);

  const empresa = '0193f0a0-0000-7000-8000-000000000001';
  const cliente = '0193f0a0-0000-7000-8000-0000000000c1';
  const servicioQueYaExiste = '0193f0aa-0000-7000-8000-000000000001';
  const tipoDeServicio = '0193f0aa-0000-7000-8000-00000000aaa1';
  const puesto = '0193f0aa-0000-7000-8000-00000000aaaa';
  const modalidad = '0193f0aa-0000-7000-8000-00000000bbbb';

  /// La petición que salió, para poder afirmar **qué** se mandó y no sólo que se mandó.
  late Map<String, Object?> enviado;
  late String rutaPedida;

  Future<ContratosRepositorioHttp> repositorio(
    http.Response Function(http.BaseRequest p) responder,
  ) async {
    final desnudo = ApiClient(
      config: config,
      cliente: MockClient((p) async {
        if (p.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'accessToken': 'at_1',
              'accessExpiresAt': t0
                  .add(const Duration(minutes: 30))
                  .toIso8601String(),
              'refreshToken': 'rt_1',
              'refreshExpiresAt': t0
                  .add(const Duration(days: 7))
                  .toIso8601String(),
              'sessionId': '0193f0a0-0000-7000-8000-00000000aaaa',
              'identityId': '0193f0aa-0000-7000-8000-00000000bbbb',
              'displayName': 'Ana Torres',
              'email': 'ana@seventra.mx',
            }),
            200,
          );
        }

        rutaPedida = p.url.path;

        if (p.body.isNotEmpty) {
          enviado = jsonDecode(p.body) as Map<String, Object?>;
        }

        return responder(p);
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
    await gestor.iniciarSesion(email: 'ana@seventra.mx', password: 'x');

    return ContratosRepositorioHttp(
      ApiClientAutenticado(cliente: desnudo, gestor: gestor),
    );
  }

  // =========================================================================
  // Las piezas que se mandan
  // =========================================================================

  CondicionEnviada unaCondicionDePersonal() => const CondicionEnviada(
    inicio: DiaDeNegocio(2027, 1, 1),
    termino: null,
    puestoId: puesto,
    modalidadId: modalidad,
    periodo: null,
    plazas: 4,
    moneda: 'MXN',
    iva: TratamientoDeIva.masIva,
    descripcion: null,
    horarios: [],
    precioUnitarioMenores: 1500000,
    horaDeCambioMinuto: 420,
  );

  Map<String, dynamic> unContratoDevuelto() => {
    'id': '0193f0a0-0000-7000-8000-0000000000f1',
    'clientId': cliente,
    'code': 'CTR-000015',
    'title': 'Vigilancia intramuros 2027',
    'status': 'draft',
    'temporalCondition': 'draft',
    'startsOn': '2027-01-01',
    'endsOn': '2027-12-31',
    'updatedAt': '2026-12-11T18:00:00Z',
  };

  Map<String, dynamic> unServicioDevuelto({
    required String id,
    required String codigo,
    required String nombre,
    required bool creado,
    int lineas = 1,
  }) => {
    'service': {
      'id': id,
      'clientId': cliente,
      'code': codigo,
      'name': nombre,
      'status': 'active',
      'startedOn': '2027-01-01',
      'updatedAt': '2026-12-11T18:00:00Z',
    },
    'created': creado,
    'link': {
      'id': '0193f0a0-0000-7000-8000-0000000000e1',
      'companyId': empresa,
      'contractId': '0193f0a0-0000-7000-8000-0000000000f1',
      'clientId': cliente,
      'serviceId': id,
      'status': 'vigente',
      'linkedAt': '2026-12-11T18:00:00Z',
    },
    'lines': [for (var i = 0; i < lineas; i++) {'line': {}, 'term': null}],
  };

  // =========================================================================
  // 1 · Lo que SALE
  // =========================================================================

  group('lo que se manda', () {
    test('🔑 el contrato, un servicio que existe y otro nuevo, con sus líneas', () async {
      final repo = await repositorio(
        (_) => http.Response(
          jsonEncode({
            'contract': unContratoDevuelto(),
            'services': [
              unServicioDevuelto(
                id: servicioQueYaExiste,
                codigo: 'SRV-000014',
                nombre: 'Deportivo Las Lomas',
                creado: false,
              ),
            ],
          }),
          201,
        ),
      );

      await repo.altaCompleta(
        empresaId: empresa,
        clienteId: cliente,
        titulo: 'Vigilancia intramuros 2027',
        firma: const DiaDeNegocio(2026, 12, 15),
        inicio: const DiaDeNegocio(2027, 1, 1),
        fin: const DiaDeNegocio(2027, 12, 31),
        diasDeAviso: 30,
        renovacionAutomatica: true,
        servicios: [
          ServicioDelAlta.existente(
            servicioQueYaExiste,
            lineas: [
              LineaDelAlta(
                nombre: 'Guardia de acceso',
                tipo: 'personal',
                condicion: unaCondicionDePersonal(),
              ),
            ],
          ),
          const ServicioDelAlta.nuevo(
            NuevoServicioDelAlta(
              nombre: 'Alberca y vestidores',
              tipoDeServicioId: tipoDeServicio,
              inicio: DiaDeNegocio(2027, 1, 1),
              domicilio: {
                'street': 'Av. de los Deportes',
                'exteriorNumber': '418',
                'neighborhood': 'Ciudad Satélite',
                'municipality': 'Naucalpan',
                'city': 'Naucalpan',
                'state': 'Estado de México',
                'postalCode': '53100',
              },
            ),
            lineas: [],
          ),
        ],
      );

      // ✅ LA RUTA, tal cual la declara el servidor.
      expect(rutaPedida, endsWith('/clients/$cliente/contracts/with-services'));

      // ✅ EL CONTRATO.
      final contrato = enviado['contract'] as Map<String, Object?>;
      expect(contrato['title'], 'Vigilancia intramuros 2027');
      expect(contrato['signedOn'], '2026-12-15');
      expect(contrato['startsOn'], '2027-01-01');
      expect(contrato['endsOn'], '2027-12-31');
      expect(contrato['noticeDays'], 30);

      // LA CASILLA SE PERDÍA EN SILENCIO al pasar a esta ruta (14-dic-2026).
      expect(contrato['autoRenew'], isTrue);

      // 🚫 **Y SIN `renewsContractId`, que es una decisión y no un olvido:** un contrato
      // nuevo no renueva a ninguno (dueño, 10-dic-2026), y el servidor lo RECHAZA en vez de
      // ignorarlo. Mandarlo en nulo sería mandarlo.
      expect(contrato.containsKey('renewsContractId'), isFalse);

      // ✅ LOS DOS SERVICIOS, cada uno con su forma.
      final servicios = enviado['services'] as List;
      expect(servicios, hasLength(2));

      final existente = servicios[0] as Map<String, Object?>;
      expect(existente['serviceId'], servicioQueYaExiste);
      expect(existente.containsKey('new'), isFalse);

      final nuevo = servicios[1] as Map<String, Object?>;
      expect(nuevo.containsKey('serviceId'), isFalse);
      expect((nuevo['new'] as Map)['name'], 'Alberca y vestidores');
      expect((nuevo['new'] as Map)['serviceTypeId'], tipoDeServicio);
      // EL DOMICILIO VIAJA COMPLETO: la 0059 lo exige y el servidor dice qué campo falta.
      expect(((nuevo['new'] as Map)['address'] as Map)['postalCode'], '53100');

      // 🔑 LA CONDICIÓN SALE DE `CondicionEnviada`, la MISMA del alta suelta de una línea:
      // el puesto, la modalidad y la hora de cambio van donde el servidor los espera.
      final linea = (existente['lines'] as List).single as Map<String, Object?>;
      expect(linea['name'], 'Guardia de acceso');
      expect(linea['kind'], 'personal');

      final term = linea['firstTerm'] as Map<String, Object?>;
      expect(term['positionId'], puesto);
      expect(term['shiftModalityId'], modalidad);
      expect(term['shiftChangeMinute'], 420);
      expect(term['headcount'], 4);
      expect(term['unitPriceMinor'], 1500000);
      expect(term['taxTreatment'], 'mas_iva');

      // ✅ Y UNA LÍNEA SIN CONDICIÓN NO MANDA `firstTerm` VACÍO: no lo manda.
      expect((nuevo['lines'] as List), isEmpty);
    });

    test('🚫 `activate` es FALSO si no se pide, y viaja siempre', () async {
      final repo = await repositorio(
        (_) => http.Response(
          jsonEncode({'contract': unContratoDevuelto(), 'services': const []}),
          201,
        ),
      );

      await repo.altaCompleta(
        empresaId: empresa,
        clienteId: cliente,
        titulo: 'Sin cobertura todavía',
        servicios: const [],
      );

      // ⚠️ **VIAJA AUNQUE SEA FALSO, y es deliberado:** el servidor también lo trata como
      // falso si falta, pero mandarlo hace que el cuerpo diga lo que el paso 4 decidió. Una
      // ausencia leída como decisión es la norma que esta casa no quiere.
      expect(enviado['activate'], isFalse);
      expect((enviado['services'] as List), isEmpty);
    });
  });

  // =========================================================================
  // 2 · Lo que VUELVE
  // =========================================================================

  group('lo que vuelve', () {
    test('el contrato, y `created` distingue el que nació del que se vinculó', () async {
      final repo = await repositorio(
        (_) => http.Response(
          jsonEncode({
            'contract': unContratoDevuelto(),
            'services': [
              unServicioDevuelto(
                id: servicioQueYaExiste,
                codigo: 'SRV-000014',
                nombre: 'Deportivo Las Lomas',
                creado: false,
                lineas: 2,
              ),
              unServicioDevuelto(
                id: '0193f0aa-0000-7000-8000-000000000002',
                codigo: 'SRV-000021',
                nombre: 'Alberca y vestidores',
                creado: true,
              ),
            ],
          }),
          201,
        ),
      );

      final escrito = await repo.altaCompleta(
        empresaId: empresa,
        clienteId: cliente,
        titulo: 'Vigilancia intramuros 2027',
        servicios: const [],
      );

      final alta = escrito.when(
        ok: (a) => a,
        failure: (f) => throw StateError('se esperaba el alta: ${f.message}'),
      );

      expect(alta.contrato.codigo, 'CTR-000015');
      expect(alta.servicios, hasLength(2));

      // ✅ LO QUE LA PANTALLA NECESITA PARA CONTARLO BIEN.
      expect(alta.cuantosCreados, 1);
      expect(alta.cuantasLineas, 3);
      expect(alta.servicios.first.creado, isFalse);
      expect(alta.servicios.last.codigo, 'SRV-000021');
    });
  });

  // =========================================================================
  // 3 · El fallo, que es la mitad que el cable se tragaba
  // =========================================================================

  group('🔑 el fallo conserva el PASO y la PIEZA', () {
    test('un 409 del paso 3 llega con `step` y `piece` legibles', () async {
      final repo = await repositorio(
        (_) => http.Response(
          jsonEncode({
            'code': 'servicio_terminado',
            'message': 'Ese servicio está terminado: no admite líneas comerciales nuevas.',
            'step': 'linea',
            'piece': 'Guardia de alberca',
          }),
          409,
        ),
      );

      final resultado = await repo.altaCompleta(
        empresaId: empresa,
        clienteId: cliente,
        titulo: 'Vigilancia intramuros 2027',
        servicios: const [],
      );

      final fallo = resultado.when(
        ok: (_) => throw StateError('se esperaba un rechazo'),
        failure: (f) => f,
      );

      expect(fallo, isA<ApiHttpFailure>());

      final rechazo = fallo as ApiHttpFailure;
      expect(rechazo.statusCode, 409);
      expect(rechazo.codigo, 'servicio_terminado');

      // 🚫 **ÉSTA ES LA PRUEBA QUE CAZÓ EL DEFECTO.** `ApiErrorParser` conserva una **lista
      // blanca** de claves del cuerpo, y `step` y `piece` no estaban: el asistente habría
      // recibido el código correcto y **ninguna forma de saber a qué paso volver**.
      expect(rechazo.extra['step'], 'linea');
      expect(rechazo.extra['piece'], 'Guardia de alberca');
    });

    test('⚠️ y un fallo SIN paso —de otra ruta— no inventa ninguno', () async {
      // La otra mitad: la lista blanca no fabrica claves. Un 402 de `restricted` sigue
      // llegando sin `step`, y quien lo lea tiene que tratar la ausencia.
      final repo = await repositorio(
        (_) => http.Response(
          jsonEncode({
            'code': 'subscription_restricted',
            'message': 'La suscripción está restringida.',
          }),
          402,
        ),
      );

      final resultado = await repo.altaCompleta(
        empresaId: empresa,
        clienteId: cliente,
        titulo: 'Vigilancia intramuros 2027',
        servicios: const [],
      );

      final fallo =
          resultado.when(ok: (_) => throw StateError('rechazo'), failure: (f) => f)
              as ApiHttpFailure;

      expect(fallo.codigo, 'subscription_restricted');
      expect(fallo.extra.containsKey('step'), isFalse);
      expect(fallo.extra.containsKey('piece'), isFalse);
    });
  });
}

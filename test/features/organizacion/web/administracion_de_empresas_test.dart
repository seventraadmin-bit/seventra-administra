// E2 — los dos defectos que salieron al probar la administración en pantalla.
//
// NINGUNO LO HABRÍA CAZADO UNA PRUEBA DE LAS QUE YA HABÍA, y las dos razones valen la
// pena:
//
//  1. **«la aplicación vuelve a Elige una empresa»** no ocurría dentro de esta pantalla:
//     ocurría en el PORTÓN, que es quien recibe el aviso. La pantalla hacía su trabajo;
//     lo que estaba mal era con qué dato avisaba — sin el id de la empresa afectada, el
//     portón tenía que elegir lo más caro, y lo más caro vuelve a preguntar;
//  2. **las comillas al confirmar** sólo se ven copiando el texto con el ratón. Una
//     prueba que escriba el nombre a mano acierta siempre.
//
// EL REPOSITORIO ES FALSO Y LA PANTALLA ES LA DE VERDAD: lo que se mide es qué hace la
// pantalla con las respuestas y qué avisa, no cómo viajan.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/company/autoridad_de_organizacion.dart';
import 'package:riseg_one/core/design_system/design_system_web.dart';
import 'package:riseg_one/core/company/logotipos_de_empresa.dart';
import 'package:riseg_one/core/error/failure.dart';
import 'package:riseg_one/core/error/result.dart';
import 'package:riseg_one/features/organizacion/web/datos/empresas_repositorio_http.dart';
import 'package:riseg_one/features/organizacion/web/modelos/empresa_administrada.dart';
import 'package:riseg_one/core/fechas/fecha_en_pantalla.dart';
import 'package:riseg_one/features/organizacion/web/modelos/organizacion_propia.dart';
import 'package:riseg_one/features/organizacion/web/modelos/uso_del_plan.dart';
import 'package:riseg_one/features/organizacion/web/modelos/plan_de_producto.dart';
import 'package:riseg_one/features/organizacion/web/presentation/empresas_administracion_screen.dart';
import 'package:riseg_one/features/usuarios/web/marca_seventra.dart';

/// El botón de confirmar del diálogo, que lo pinta el marco de `RisegDialog` y por eso
/// no tiene clave propia: se busca por su etiqueta **dentro de un `RisegButton`**, para
/// no confundirlo con el título del diálogo, que dice la misma palabra.
Finder _botonDe(String etiqueta) => find.ancestor(
  of: find.text(etiqueta),
  matching: find.byType(RisegButton),
);

const _org = '0193f0a0-0000-7000-8000-0000000000aa';
const _idA = '0193f0a0-0000-7000-8000-0000000000a1';
const _idB = '0193f0a0-0000-7000-8000-0000000000b2';

EmpresaAdministrada _empresa({
  required String id,
  required String nombre,
  String estado = 'activa',
  int accesos = 1,
  Map<String, Object?> mas = const {},
}) => EmpresaAdministrada.desdeJson({
  'companyId': id,
  'name': nombre,
  'status': estado,
  'accessCount': accesos,
  'createdAt': '2026-10-01T12:00:00Z',
  ...mas,
}).when(ok: (e) => e, failure: (f) => throw StateError(f.message));

/// ETAPA 14 · el uso del plan como lo manda `GET …/capacity`.
UsoDelPlan _uso({int empresas = 2, int totalDeEmpresas = 5, int? empleados = 138}) =>
    UsoDelPlan.desdeJson({
      'planCode': 'base',
      'planName': 'Base',
      'subscriptionStatus': 'active',
      'companies': {
        'included': totalDeEmpresas,
        'extra': 0,
        'total': totalDeEmpresas,
        'usage': empresas,
        'remaining': totalDeEmpresas - empresas,
      },
      'accesses': {'included': 10, 'extra': 0, 'total': 10, 'usage': 8, 'remaining': 2},
      'employees': {
        'included': 150,
        'extra': 0,
        'total': 150,
        'toleranceBasisPoints': 1000,
        'toleranceAllowance': 15,
        'toleranceThreshold': 165,
        'usage': empleados,
        'measurement': empleados == null ? 'NotAvailable' : 'Measured',
      },
      'storage': {
        'includedBytes': 10737418240,
        'fromCompanyAddonsBytes': 0,
        'fromStorageAddonsBytes': 0,
        'totalBytes': 10737418240,
      },
      'modules': ['Organización', 'Finanzas'],
    }).when(ok: (u) => u, failure: (f) => throw StateError(f.message));

/// El plan de Cumple como lo manda `GET …/products/cumple/plan`, sin uso medido.
PlanDeProducto _planDeCumple({int? usoDeProveedores}) => PlanDeProducto.desdeJson({
  'organizationId': _org,
  'productCode': 'cumple',
  'productName': 'Seventra Cumple',
  'planCode': 'cumple_esencial',
  'planName': 'Cumple Esencial',
  'status': 'active',
  'billingPeriod': 'monthly',
  'moduleCodes': ['cumple_contratante', 'cumple_proveedor'],
  'capacities': [
    {
      'meterKey': 'cumple.monitored_suppliers',
      'meterName': 'Proveedores vigilados',
      'meterUnit': 'proveedor',
      'contractedQuantity': 10,
      'usage': usoDeProveedores,
    },
    {
      'meterKey': 'cumple.users',
      'meterName': 'Usuarios de tu empresa',
      'meterUnit': 'usuario',
      'contractedQuantity': 3,
      'usage': null,
    },
    {
      'meterKey': 'cumple.storage_bytes',
      'meterName': 'Espacio',
      'meterUnit': 'byte',
      'contractedQuantity': 26843545600,
      'usage': null,
    },
  ],
}).when(ok: (p) => p, failure: (f) => throw StateError(f.message));

class _RepositorioFalso implements EmpresasRepositorioHttp {
  _RepositorioFalso(this._empresas, {this.fallo, UsoDelPlan? uso, this.planDeCumple}) : _uso = uso;

  final UsoDelPlan? _uso;

  /// El plan de Cumple; nulo contesta lo que dice el servidor sin Cumple contratado.
  final PlanDeProducto? planDeCumple;
  final List<String> productosPedidos = [];

  @override
  Future<Result<PlanDeProducto>> planDelProducto(String organizationId, String producto) async {
    productosPedidos.add(producto);
    return planDeCumple == null
        ? const Result.failure(
            ApiHttpFailure(statusCode: 404, codigo: 'producto_sin_plan', message: 'Sin plan.'),
          )
        : Result.ok(planDeCumple!);
  }

  @override
  Future<Result<UsoDelPlan>> usoDelPlan(String organizationId) async =>
      _uso == null
          ? const Result.failure(ApiRespuestaInesperadaFailure('sin plan'))
          : Result.ok(_uso);

  List<EmpresaAdministrada> _empresas;

  /// El fallo con el que contesta el servidor a desactivar y a descartar, si se pide
  /// uno. Existe para medir QUÉ DICE LA PANTALLA por cada código: son respuestas de
  /// negocio con arreglos distintos, y una frase común no sirve para ninguno.
  final ApiHttpFailure? fallo;

  final List<String> descartadas = [];
  final List<String> desactivadas = [];

  @override
  Future<Result<List<EmpresaAdministrada>>> listar(String organizationId) async =>
      Result.ok(_empresas);

  @override
  Future<Result<AutoridadDeOrganizacion?>> leerAutoridad(String organizationId) async =>
      throw UnimplementedError('la pantalla recibe la autoridad ya resuelta');

  @override
  Future<Result<List<OrganizacionPropia>>> listarOrganizaciones() async =>
      throw UnimplementedError('esta pantalla ya sabe en qué organización está');

  @override
  Future<Result<void>> crear({
    required String organizationId,
    required String nombre,
    String? maestroIdentityId,
    String? razonSocial,
  }) async => const Result.ok(null);

  final List<String> rfcsDeAlta = [];

  @override
  Future<AltaConRfc> crearConRfc({
    required String organizationId,
    required String nombre,
    required String rfc,
    String? razonSocial,
  }) async {
    rfcsDeAlta.add(rfc);
    return falloDelRfc == null
        ? const AltaConRfc.completa('0193f0a0-0000-7000-8000-00000000c0de')
        : AltaConRfc.sinRfc('0193f0a0-0000-7000-8000-00000000c0de', falloDelRfc!);
  }

  /// Si se da, la empresa se crea pero su RFC no se guarda.
  Failure? falloDelRfc;

  @override
  Future<Result<void>> guardarRfc({required String empresaId, required String rfc}) async =>
      const Result.ok(null);

  @override
  Future<Result<void>> desactivar({
    required String organizationId,
    required String companyId,
    required String motivo,
  }) async {
    if (fallo != null) return Result.failure(fallo!);

    desactivadas.add(companyId);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> reactivar({
    required String organizationId,
    required String companyId,
  }) async => fallo == null ? const Result.ok(null) : Result.failure(fallo!);

  @override
  Future<Result<void>> descartar({
    required String organizationId,
    required String companyId,
    required String motivo,
  }) async {
    if (fallo != null) return Result.failure(fallo!);

    descartadas.add(companyId);

    // La pantalla recarga después de cada acción, y una descartada ya no sale de la
    // lista de administración.
    _empresas = [
      for (final e in _empresas)
        if (e.companyId != companyId) e,
    ];

    return const Result.ok(null);
  }
}

void main() {
  /// Monta la pantalla con la autoridad de Owner, que es la única que ofrece descartar.
  Future<_RepositorioFalso> montar(
    WidgetTester tester, {
    required List<EmpresaAdministrada> empresas,
    required String activaId,
    List<String?>? avisos,
    ApiHttpFailure? fallo,
    UsoDelPlan? uso,
    String? producto,
    PlanDeProducto? planDeCumple,
  }) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repositorio = _RepositorioFalso(empresas, fallo: fallo, uso: uso, planDeCumple: planDeCumple);

    await tester.pumpWidget(
      MaterialApp(
        theme: MarcaSeventra.tema(),
        home: Scaffold(
          body: EmpresasAdministracionScreen(
            repositorio: repositorio,
            logotipos: LogotiposDeEmpresa((_) async => null),
            organizationId: _org,
            autoridad: const AutoridadDeOrganizacion(
              organizationId: _org,
              role: 'owner',
              permisos: {},
            ),
            empresaActivaId: activaId,
            alCambiarLaLista: avisos?.add,
            producto: producto,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    return repositorio;
  }

  group('La confirmación por nombre', () {
    test('acepta el nombre con las comillas que la pantalla PONÍA', () {
      // EL DEFECTO, en una línea: la etiqueta decía «Escribe «X» para confirmar», y
      // copiar eso con el ratón se lleva las angulares dentro. Eran comillas MÍAS, no
      // del nombre de la empresa.
      expect(
        EmpresasAdministracionScreen.confirmacionCoincide(
          '«RISEG Servicios»',
          'RISEG Servicios',
        ),
        isTrue,
      );
    });

    test('acepta las rectas, las tipográficas y los espacios de los extremos', () {
      for (final escrito in [
        '"RISEG Servicios"',
        '“RISEG Servicios”',
        '  RISEG Servicios  ',
        '«  RISEG Servicios  »',
      ]) {
        expect(
          EmpresasAdministracionScreen.confirmacionCoincide(escrito, 'RISEG Servicios'),
          isTrue,
          reason: 'debería aceptar «$escrito»',
        );
      }
    });

    test('NO acepta otro nombre, ni uno parecido', () {
      // LO QUE NO SE AFLOJA: la defensa es que la persona LEA el nombre y lo copie.
      for (final escrito in [
        'RISEG',
        'RISEG Servicio',
        'riseg servicios',
        'RISEG  Servicios',
        '',
      ]) {
        expect(
          EmpresasAdministracionScreen.confirmacionCoincide(escrito, 'RISEG Servicios'),
          isFalse,
          reason: 'NO debería aceptar «$escrito»',
        );
      }
    });

    test('las comillas de DENTRO del nombre se respetan', () {
      // Sólo se perdona el adorno de los extremos. Quien omita las de dentro no está
      // copiando el nombre.
      expect(
        EmpresasAdministracionScreen.confirmacionCoincide('RISEG "Norte"', 'RISEG "Norte"'),
        isTrue,
      );

      expect(
        EmpresasAdministracionScreen.confirmacionCoincide('RISEG Norte', 'RISEG "Norte"'),
        isFalse,
      );
    });
  });

  group('La pantalla', () {
    testWidgets('el texto de confirmar NO lleva comillas alrededor del nombre', (
      tester,
    ) async {
      // LA OTRA MITAD DEL ARREGLO: que no se pinten. Lo de aceptarlas es el cinturón;
      // esto es no ponerle la trampa delante.
      await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'SEGURIDAD PRIVADA RISEG'),
          _empresa(id: _idB, nombre: 'RISEG Servicios'),
        ],
        activaId: _idA,
      );

      await tester.tap(find.byKey(const Key('admin_menu_$_idB')));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Descartar'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('nombre_a_escribir')), findsOneWidget);

      // NI EN LA ETIQUETA NI EN LA INSTRUCCIÓN: se busca el nombre entrecomillado en
      // todo el diálogo, que es lo que alguien podría copiar.
      expect(find.textContaining('«RISEG Servicios»'), findsNothing);
    });

    testWidgets('al descartar, el aviso lleva EL ID de la empresa afectada', (
      tester,
    ) async {
      // ⚠️ ES EL DATO QUE ARREGLA EL PRIMER DEFECTO. Antes el aviso no llevaba nada, así
      // que el portón tenía que llamar a `resolver()` — y resolver con varias empresas
      // publica «hay que elegir», o sea que sacaba a la persona de donde estaba.
      final avisos = <String?>[];

      final repositorio = await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'SEGURIDAD PRIVADA RISEG'),
          _empresa(id: _idB, nombre: 'RISEG Servicios'),
        ],
        activaId: _idA,
        avisos: avisos,
      );

      await tester.tap(find.byKey(const Key('admin_menu_$_idB')));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Descartar'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('motivo')), 'la creé por error');
      await tester.enterText(
        find.byKey(const Key('nombre_a_escribir')),
        // CON LAS COMILLAS, a propósito: así esta prueba cubre los dos arreglos de una
        // vez — si el nombre se rechazara, no habría aviso que comprobar.
        '«RISEG Servicios»',
      );
      await tester.pumpAndSettle();

      await tester.tap(_botonDe('Descartar'));
      await tester.pumpAndSettle();

      expect(repositorio.descartadas, [_idB]);
      expect(avisos, [_idB], reason: 'el aviso tiene que decir CUÁL empresa cambió');
    });

    testWidgets('con el nombre MAL no descarta nada y NO avisa', (tester) async {
      // Y no se cierra en silencio: si no avisara pero hubiera descartado, o al revés,
      // esta prueba lo diría.
      final avisos = <String?>[];

      final repositorio = await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'SEGURIDAD PRIVADA RISEG'),
          _empresa(id: _idB, nombre: 'RISEG Servicios'),
        ],
        activaId: _idA,
        avisos: avisos,
      );

      await tester.tap(find.byKey(const Key('admin_menu_$_idB')));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Descartar'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('motivo')), 'motivo');
      await tester.enterText(find.byKey(const Key('nombre_a_escribir')), 'RISEG');
      await tester.pumpAndSettle();

      await tester.tap(_botonDe('Descartar'));
      await tester.pumpAndSettle();

      expect(repositorio.descartadas, isEmpty);
      expect(avisos, isEmpty);
    });

    testWidgets('los DOS 403 de autoridad dicen cosas distintas', (tester) async {
      // ⚠️ EL SERVIDOR LOS SEPARÓ EL 6-NOV-2026, Y ESTA PRUEBA ES LA RAZÓN DE QUE SIRVA.
      // Antes los dos llegaban como `autoridad_insuficiente` y esta pantalla decía «no
      // tienes autoridad para esta operación» en los dos casos: la frase que no sirve para
      // ninguno — a quien le falta el permiso no le dice a quién pedírselo, y a quien ya lo
      // tiene lo manda a buscar un permiso que tiene.
      //
      // Si alguien vuelve a colapsar las dos ramas de `_humano`, esto se pone rojo.
      await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'SEGURIDAD PRIVADA RISEG'),
          _empresa(id: _idB, nombre: 'RISEG Servicios'),
        ],
        activaId: _idA,
        fallo: const ApiHttpFailure(
          statusCode: 403,
          codigo: EmpresasRepositorioHttp.codigoSoloOwner,
          message: 'Esta acción sólo la puede realizar el Owner de la organización.',
        ),
      );

      await tester.tap(find.byKey(const Key('admin_menu_$_idB')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Desactivar'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('motivo')), 'ya no opera');
      await tester.pumpAndSettle();

      await tester.tap(_botonDe('Desactivar'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('sólo lo puede hacer el propietario'),
        findsOneWidget,
        reason: 'con owner_required no hay nada que pedir: se dice quién puede',
      );
    });

    testWidgets('al que le FALTA el permiso se le dice a quién pedirlo', (tester) async {
      await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'SEGURIDAD PRIVADA RISEG'),
          _empresa(id: _idB, nombre: 'RISEG Servicios'),
        ],
        activaId: _idA,
        fallo: const ApiHttpFailure(
          statusCode: 403,
          codigo: EmpresasRepositorioHttp.codigoSinPermisoDeOrganizacion,
          message: 'No tienes el permiso organizacional necesario.',
        ),
      );

      await tester.tap(find.byKey(const Key('admin_menu_$_idB')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Desactivar'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('motivo')), 'ya no opera');
      await tester.pumpAndSettle();

      await tester.tap(_botonDe('Desactivar'));
      await tester.pumpAndSettle();

      // ÉSTE SÍ TIENE ARREGLO, y la frase lo dice. Es la mitad que el código único
      // perdía.
      expect(find.textContaining('Pídeselo a quien la administra'), findsOneWidget);
    });

    testWidgets('la empresa ABIERTA no ofrece descartar ni desactivar', (tester) async {
      // Dejarse fuera a uno mismo de un clic no es una decisión, es un accidente. Y el
      // servidor no lo impide, así que la defensa es ésta.
      await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'SEGURIDAD PRIVADA RISEG'),
          _empresa(id: _idB, nombre: 'RISEG Servicios'),
        ],
        activaId: _idA,
      );

      await tester.tap(find.byKey(const Key('admin_menu_$_idA')));
      await tester.pumpAndSettle();

      // APARECEN, PERO DICEN POR QUÉ NO SE PUEDEN: un elemento ausente obliga a
      // buscarlo; uno deshabilitado sin explicación obliga a adivinar.
      expect(find.text('Desactivar — cambia de empresa primero'), findsOneWidget);
      expect(find.text('Descartar — cambia de empresa primero'), findsOneWidget);
    });

    testWidgets('achicar la ventana con el menú abierto no tumba la pantalla', (
      tester,
    ) async {
      // Al girar una tableta, la portada del plan crece y empuja las tarjetas fuera de
      // la vista. Con una lista perezosa, la tarjeta se desmontaba con su menú abierto
      // y la pantalla entera se caía.
      await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'SEGURIDAD PRIVADA RISEG'),
          _empresa(id: _idB, nombre: 'RISEG Servicios'),
        ],
        activaId: _idA,
        uso: _uso(),
      );
      await tester.tap(find.byKey(const Key('admin_menu_$_idB')));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(380, 300);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Desactivar'), findsOneWidget);
    });

    testWidgets('la fila dice cuándo se creó la empresa', (tester) async {
      // ES LA ÚNICA LISTA QUE OFRECE «DESCARTAR», y descartar existe para las empresas
      // creadas por error: la fecha de alta es la señal que permite reconocer a ésa,
      // sobre todo entre dos con nombres parecidos.
      //
      // El servidor ya mandaba `createdAt` y el modelo ya lo exigía —una fecha mal
      // formada rompía la lista entera— para un dato que no se enseñaba en ninguna
      // parte. O se muestra o se quita; el dueño pidió decidirlo y se muestra.
      await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'SEGURIDAD PRIVADA RISEG', accesos: 3)],
        activaId: _idB,
      );

      // LA FECHA ESPERADA SE COMPONE CON EL MISMO AYUDANTE y no se escribe a mano: el
      // texto exacto depende de la zona de quien corre la prueba, y fijarlo aquí
      // metería en esta suite la dependencia de zona que acabamos de quitar del
      // backend. El formato tiene sus propias pruebas en `fecha_en_pantalla_test`.
      final cuando = fechaCorta(DateTime.utc(2026, 10, 1, 12));

      expect(find.text('3 accesos'), findsOneWidget);
      expect(find.text('creada el $cuando'), findsOneWidget);
    });

    // =======================================================================
    // ETAPA 14 · el plan, las pestañas y lo que dice cada empresa
    // =======================================================================

    Finder dentroDe(String llave, String texto) =>
        find.descendant(of: find.byKey(Key(llave)), matching: find.textContaining(texto));

    testWidgets('arriba dice el plan y lo que se usa de cada tope', (tester) async {
      await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        uso: _uso(),
      );

      expect(dentroDe('admin_empresas_plan', 'Plan Base'), findsOneWidget);
      expect(dentroDe('plan_empresas', 'te quedan 3'), findsOneWidget);
      expect(dentroDe('plan_accesos', 'personas que pueden entrar'), findsOneWidget);
      expect(dentroDe('plan_empleados', 'te quedan 12'), findsOneWidget);
      expect(dentroDe('plan_espacio', '10 GB'), findsOneWidget);
      expect(tester.widget<RisegButton>(_botonDe('Nueva empresa')).onPressed, isNotNull);

      // QUÉ INCLUYE: el desglose, el margen de los empleados y los módulos.
      await tester.tap(find.byKey(const Key('admin_empresas_que_incluye')));
      await tester.pumpAndSettle();
      expect(dentroDe('admin_empresas_dialogo_plan', 'margen de 10 %'), findsOneWidget);
      expect(dentroDe('admin_empresas_dialogo_plan', 'Finanzas'), findsOneWidget);
      // A DÓNDE SE PIDE MÁS PLAN: con el correo, para copiarlo.
      expect(
        find.textContaining('contacto@seventra.mx', findRichText: true),
        findsWidgets,
      );
    });

    testWidgets('los empleados SIN medir no se pintan como cero', (tester) async {
      await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        uso: _uso(empleados: null),
      );

      expect(dentroDe('plan_empleados', 'todavía no se cuentan'), findsOneWidget);
    });

    testWidgets('sin lugar en el plan, Nueva empresa no deja y dice por qué', (tester) async {
      await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'Servicios del Valle'),
          _empresa(id: _idB, nombre: 'Limpieza Valle Norte'),
        ],
        activaId: _idA,
        uso: _uso(empresas: 2, totalDeEmpresas: 2),
      );

      expect(tester.widget<RisegButton>(_botonDe('Nueva empresa')).onPressed, isNull);
      expect(
        dentroDe('admin_empresas_sin_lugar', 'Tu plan permite 2 empresas y ya tienes 2'),
        findsOneWidget,
      );
      expect(dentroDe('plan_empresas', 'ya no queda lugar'), findsOneWidget);
    });

    // EL RFC AL NACER (corrida del 30-dic-2026): una organización que sólo contrata
    // Cumple no ve Organización, así que si no se pide aquí no hay dónde escribirlo.
    Future<void> abrirAlta(WidgetTester tester) async {
      await tester.tap(_botonDe('Nueva empresa'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('alta_nombre')), 'Aceros del Norte');
    }

    testWidgets('Nueva empresa sin RFC no se crea y el diálogo sigue abierto', (tester) async {
      final repositorio = await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        uso: _uso(),
      );
      await abrirAlta(tester);

      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();

      expect(find.text('Falta el RFC.'), findsOneWidget);
      expect(find.byKey(const Key('alta_nombre')), findsOneWidget);
      expect(repositorio.rfcsDeAlta, isEmpty);
    });

    testWidgets('Nueva empresa con RFC de forma mala no se crea', (tester) async {
      final repositorio = await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        uso: _uso(),
      );
      await abrirAlta(tester);
      await tester.enterText(find.byKey(const Key('alta_rfc')), 'ABC12');

      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();

      expect(find.textContaining('12 caracteres'), findsOneWidget);
      expect(repositorio.rfcsDeAlta, isEmpty);
    });

    testWidgets('Nueva empresa manda el RFC en mayúsculas y sin espacios', (tester) async {
      final repositorio = await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        uso: _uso(),
      );
      await abrirAlta(tester);
      await tester.enterText(find.byKey(const Key('alta_rfc')), 'and 010101 ab1');

      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();

      expect(repositorio.rfcsDeAlta, ['AND010101AB1']);
      expect(find.byKey(const Key('alta_nombre')), findsNothing);
    });

    testWidgets('si el RFC no se guardó, se dice que la empresa SÍ se creó', (tester) async {
      final repositorio = await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        uso: _uso(),
      );
      repositorio.falloDelRfc = const ApiSinConexionFailure('Sin conexión.');
      await abrirAlta(tester);
      await tester.enterText(find.byKey(const Key('alta_rfc')), 'AND010101AB1');

      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();

      expect(find.textContaining('se creó, pero su RFC no se guardó'), findsOneWidget);
      expect(find.textContaining('Organización › Empresa › Editar'), findsOneWidget);
    });

    testWidgets('EN CUMPLE se enseña el plan de Cumple, en verde, y no el de Administra', (
      tester,
    ) async {
      final repo = await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        uso: _uso(),
        producto: 'cumple',
        planDeCumple: _planDeCumple(),
      );

      expect(repo.productosPedidos, ['cumple']);
      expect(find.byKey(const Key('admin_empresas_plan')), findsNothing);
      expect(dentroDe('admin_empresas_plan_cumple', 'TU PLAN DE CUMPLE'), findsOneWidget);
      expect(dentroDe('admin_empresas_plan_cumple', 'Cumple Esencial · mensual'), findsOneWidget);
      // SIN USO MEDIDO SE DICE LO CONTRATADO, no un cero.
      expect(
        find.descendant(
          of: find.byKey(const Key('plan_cumple_cumple.monitored_suppliers')),
          matching: find.textContaining('10  contratados', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('plan_cumple_cumple.storage_bytes')),
          matching: find.textContaining('25 GB', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('las mismas en Administra y en'), findsOneWidget);
      // Las empresas siguen ahí, las mismas.
      expect(find.byKey(const Key('admin_empresa_$_idA')), findsOneWidget);
    });

    testWidgets('en Cumple, con el uso medido, dice cuántos de cuántos', (tester) async {
      await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        producto: 'cumple',
        planDeCumple: _planDeCumple(usoDeProveedores: 6),
      );

      final medidor = find.byKey(const Key('plan_cumple_cumple.monitored_suppliers'));
      expect(
        find.descendant(of: medidor, matching: find.textContaining('6  de 10', findRichText: true)),
        findsOneWidget,
      );
      expect(find.descendant(of: medidor, matching: find.text('te quedan 4')), findsOneWidget);
      expect(find.descendant(of: medidor, matching: find.byType(LinearProgressIndicator)), findsOneWidget);
    });

    testWidgets('en Cumple SIN Cumple contratado se dice, sin error', (tester) async {
      await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        producto: 'cumple',
      );

      expect(
        dentroDe('admin_empresas_plan_cumple', 'todavía no tiene un plan de Cumple'),
        findsOneWidget,
      );
    });

    testWidgets('en Administra NO se pide el plan de otro producto', (tester) async {
      final repo = await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
        uso: _uso(),
      );

      expect(repo.productosPedidos, isEmpty);
      expect(find.byKey(const Key('admin_empresas_plan_cumple')), findsNothing);
    });

    testWidgets('si el plan no se pudo leer, la lista se enseña igual', (tester) async {
      await montar(
        tester,
        empresas: [_empresa(id: _idA, nombre: 'Servicios del Valle')],
        activaId: _idA,
      );

      expect(dentroDe('admin_empresas_plan', 'No se pudo leer tu plan'), findsOneWidget);
      expect(find.byKey(const Key('admin_empresa_$_idA')), findsOneWidget);
    });

    testWidgets('las inactivas van en su pestaña, con quién, cuándo y por qué', (
      tester,
    ) async {
      await montar(
        tester,
        empresas: [
          _empresa(
            id: _idA,
            nombre: 'Servicios del Valle',
            mas: {'activeEmployees': 112},
          ),
          _empresa(
            id: _idB,
            nombre: 'Vigilancia del Sur',
            estado: 'inactiva',
            accesos: 2,
            mas: {
              'activeEmployees': 31,
              'deactivatedAt': '2026-12-03T18:00:00Z',
              'deactivatedByName': 'Laura Méndez',
              'deactivationReason': 'Se terminó el contrato',
            },
          ),
        ],
        activaId: _idA,
        uso: _uso(),
      );

      // EN ACTIVAS NO SALE LA INACTIVA, y la activa dice sus empleados.
      expect(find.byKey(const Key('admin_empresa_$_idB')), findsNothing);
      expect(find.text('112 empleados activos'), findsOneWidget);
      expect(find.text('Inactivas · 1'), findsOneWidget);

      await tester.tap(find.byKey(const Key('admin_empresas_ver_inactivas')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('admin_empresa_$_idA')), findsNothing);
      expect(find.byKey(const Key('admin_empresa_$_idB')), findsOneWidget);
      expect(find.text('2 accesos guardados'), findsOneWidget);
      expect(find.text('31 empleados'), findsOneWidget);
      expect(dentroDe('admin_historia_$_idB', 'Laura Méndez la desactivó'), findsOneWidget);
      expect(dentroDe('admin_historia_$_idB', 'Se terminó el contrato'), findsOneWidget);
      expect(find.byKey(const Key('admin_reactivar_$_idB')), findsOneWidget);
    });

    testWidgets('reactivar sin lugar dice TODOS los topes que faltan', (tester) async {
      await montar(
        tester,
        empresas: [
          _empresa(id: _idA, nombre: 'Servicios del Valle'),
          _empresa(id: _idB, nombre: 'Vigilancia del Sur', estado: 'inactiva'),
        ],
        activaId: _idA,
        uso: _uso(),
        fallo: const ApiHttpFailure(
          statusCode: 409,
          codigo: EmpresasRepositorioHttp.codigoSinCapacidad,
          message: 'Tu plan permite 3 empresas y quedarían 4.',
          extra: {
            'detail':
                'Sumaría 4 empresas y tu plan permite 3. Además sumaría 169 empleados '
                'activos y tu plan permite 150.',
          },
        ),
      );

      await tester.tap(find.byKey(const Key('admin_empresas_ver_inactivas')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('admin_reactivar_$_idB')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Además sumaría 169 empleados'), findsOneWidget);
    });
  });
}

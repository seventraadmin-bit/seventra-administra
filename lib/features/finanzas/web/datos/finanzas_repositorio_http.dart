import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/deudas.dart';
import '../modelos/emision.dart';
import '../modelos/finanzas.dart';
import '../modelos/pago.dart';
import '../modelos/planeacion.dart';
import 'leer_respuesta.dart';

/// Las cuentas, los ingresos, los egresos, las deudas y las categorías, contra la API.
/// **Devuelve `Result`, nunca lanza.**
///
/// No hay borrado: un movimiento se cancela, una categoría se archiva. Cada acto manda la
/// versión que se vio y contesta cómo quedó.
class FinanzasRepositorioHttp {
  const FinanzasRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, [String resto = '']) =>
      CompanyRuta.de(empresaId, '/finance$resto');

  Future<Result<T>> _ver<T>(
    String empresaId,
    String resto,
    String que,
    T Function(Map<String, dynamic>) leer, {
    Map<String, String?> query = const {},
  }) async =>
      leerUno(await _api.get(_ruta(empresaId, resto), query: sinNulos(query)), que, leer);

  Future<Result<T>> _mandar<T>(
    String empresaId,
    String resto,
    Map<String, Object?> cuerpo,
    String que,
    T Function(Map<String, dynamic>) leer,
  ) async => leerUno(await _api.post(_ruta(empresaId, resto), json: cuerpo), que, leer);

  // =========================================================================
  // Las cuentas
  // =========================================================================

  /// Todas: las activas, las inactivas y los bancos sin saldo inicial.
  Future<Result<List<CuentaConMes>>> cuentas({required String empresaId}) => _ver(
    empresaId,
    '/accounts',
    'las cuentas',
    (json) => [
      for (final c in json['accounts'] as List) CuentaConMes.deJson(c as Map<String, dynamic>),
    ],
  );

  Future<Result<DetalleDeCuenta>> cuenta({
    required String empresaId,
    required String cuentaId,
    required DiaDeNegocio mes,
  }) => _ver(
    empresaId,
    '/accounts/$cuentaId',
    'la cuenta',
    DetalleDeCuenta.deJson,
    query: {'month': mes.enTexto},
  );

  Future<Result<CuentaFinanciera>> _cuenta(
    String empresaId,
    String resto,
    Map<String, Object?> cuerpo,
  ) => _mandar(empresaId, '/accounts$resto', cuerpo, 'la cuenta', CuentaFinanciera.deJson);

  /// Le pone su saldo inicial a un banco de Organización. **No se puede cambiar después.**
  Future<Result<CuentaFinanciera>> abrirBanco({
    required String empresaId,
    required String bancoId,
    required int menores,
    required DiaDeNegocio desde,
  }) => _cuenta(empresaId, '/bank', {
    'bankAccountId': bancoId,
    'openingMinor': menores,
    'openingOn': desde.enTexto,
  });

  Future<Result<CuentaFinanciera>> agregarCaja({
    required String empresaId,
    required String nombre,
    required String moneda,
    required int menores,
    required DiaDeNegocio desde,
  }) => _cuenta(empresaId, '/cash', {
    'name': nombre,
    'currency': moneda,
    'openingMinor': menores,
    'openingOn': desde.enTexto,
  });

  Future<Result<CuentaFinanciera>> renombrarCaja({
    required String empresaId,
    required CuentaFinanciera caja,
    required String nombre,
  }) => _cuenta(empresaId, '/${caja.id}/correct', {
    'expectedVersion': caja.version,
    'name': nombre,
  });

  Future<Result<CuentaFinanciera>> activarCaja({
    required String empresaId,
    required CuentaFinanciera caja,
    required bool activa,
  }) => _cuenta(empresaId, '/${caja.id}/status', {
    'expectedVersion': caja.version,
    'status': activa ? 'activa' : 'inactiva',
  });

  // =========================================================================
  // Transferencias
  // =========================================================================

  Future<Result<Transferencia>> transferencia({
    required String empresaId,
    required String transferenciaId,
  }) => _ver(
    empresaId,
    '/transfers/$transferenciaId',
    'la transferencia',
    Transferencia.deJson,
  );

  Future<Result<List<SucesoDelDocumento>>> historialDeTransferencia({
    required String empresaId,
    required String transferenciaId,
  }) async => leerLista(
    await _api.get(_ruta(empresaId, '/transfers/$transferenciaId/history')),
    'lo que ha pasado con la transferencia',
    SucesoDelDocumento.deJson,
  );

  Future<Result<Transferencia>> _transferencia(
    String empresaId,
    String resto,
    Map<String, Object?> cuerpo,
  ) => _mandar(
    empresaId,
    '/transfers$resto',
    cuerpo,
    'la transferencia',
    Transferencia.deJson,
  );

  static Map<String, Object?> _datosDe(DatosDeTransferencia d) => {
    'amountMinor': d.importeMenores,
    'occurredOn': d.fecha.enTexto,
    'concept': d.concepto,
  };

  Future<Result<Transferencia>> transferir({
    required String empresaId,
    required String deCuenta,
    required String aCuenta,
    required DatosDeTransferencia datos,
  }) => _transferencia(empresaId, '', {
    'fromAccountId': deCuenta,
    'toAccountId': aCuenta,
    ..._datosDe(datos),
  });

  /// Las cuentas no cambian: para eso se cancela y se hace otra.
  Future<Result<Transferencia>> corregirTransferencia({
    required String empresaId,
    required Transferencia transferencia,
    required DatosDeTransferencia datos,
    required String motivo,
  }) => _transferencia(empresaId, '/${transferencia.id}/correct', {
    'expectedVersion': transferencia.version,
    'reason': motivo,
    ..._datosDe(datos),
  });

  Future<Result<Transferencia>> cancelarTransferencia({
    required String empresaId,
    required Transferencia transferencia,
    required String motivo,
  }) => _transferencia(empresaId, '/${transferencia.id}/cancel', {
    'expectedVersion': transferencia.version,
    'reason': motivo,
  });

  // =========================================================================
  // Resumen y Planeación
  // =========================================================================

  /// Uno por moneda; el de pesos va primero y siempre está. [mes] es el de «El mes»: nulo es
  /// éste.
  Future<Result<ResumenDeFinanzas>> panorama({
    required String empresaId,
    DiaDeNegocio? mes,
  }) => _ver(
    empresaId,
    '/overview',
    'el resumen',
    ResumenDeFinanzas.deJson,
    query: {'month': mes?.enTexto},
  );

  Future<Result<PlaneacionConMonedas>> planeacion({
    required String empresaId,
    required PlazoDePlaneacion plazo,
    required String moneda,
  }) => _ver(
    empresaId,
    '/projection',
    'la planeación',
    (json) => (
      monedas: [for (final m in json['currencies'] as List) m as String],
      planeacion: Planeacion.deJson(json['projection'] as Map<String, dynamic>),
    ),
    query: {'days': '${plazo.dias}', 'currency': moneda},
  );

  // =========================================================================
  // Ingresos y egresos
  // =========================================================================

  /// Uno por moneda; el de pesos va primero y siempre está.
  Future<Result<List<DineroDelMes>>> resumen({
    required String empresaId,
    required DiaDeNegocio mes,
  }) => _ver(
    empresaId,
    '/summary',
    'los totales',
    (json) => [
      for (final c in json['currencies'] as List)
        DineroDelMes.deJson(c as Map<String, dynamic>),
    ],
    query: {'month': mes.enTexto},
  );

  Future<Result<OpcionesDeMovimiento>> opciones({required String empresaId}) =>
      _ver(empresaId, '/options', 'las cuentas', OpcionesDeMovimiento.deJson);

  Future<Result<PaginaDeMovimientos>> movimientos({
    required String empresaId,
    required ClaseDeMovimiento clase,
    required VistaDeMovimientos vista,
    String? cursor,
  }) => _ver(
    empresaId,
    '/${clase.enLaApi}',
    'los ${clase.pestana}',
    PaginaDeMovimientos.deJson,
    query: {
      'state': vista.lista.codigo,
      'month': vista.mes?.enTexto,
      'accountId': vista.cuentaId,
      'categoryId': vista.categoriaId,
      'origin': vista.origen?.codigo,
      'q': vista.texto,
      'cursor': cursor,
    },
  );

  Future<Result<DetalleDeMovimiento>> movimiento({
    required String empresaId,
    required ClaseDeMovimiento clase,
    required String movimientoId,
  }) => _ver(
    empresaId,
    '/${clase.enLaApi}/$movimientoId',
    'el ${clase.nombre}',
    DetalleDeMovimiento.deJson,
  );

  Future<Result<List<SucesoDelDocumento>>> historialDeMovimiento({
    required String empresaId,
    required ClaseDeMovimiento clase,
    required String movimientoId,
  }) async => leerLista(
    await _api.get(_ruta(empresaId, '/${clase.enLaApi}/$movimientoId/history')),
    'lo que ha pasado con el ${clase.nombre}',
    SucesoDelDocumento.deJson,
  );

  Future<Result<DetalleDeMovimiento>> _movimiento(
    String empresaId,
    ClaseDeMovimiento clase,
    String resto,
    Map<String, Object?> cuerpo,
  ) => _mandar(
    empresaId,
    '/${clase.enLaApi}$resto',
    cuerpo,
    'el ${clase.nombre}',
    DetalleDeMovimiento.deJson,
  );

  static Map<String, Object?> _datos(ClaseDeMovimiento clase, DatosDeMovimiento d) => {
    if (d.tarjetaId case final t?) 'cardId': t else 'accountId': d.cuentaId,
    'amountMinor': d.importeMenores,
    'occurredOn': d.fecha.enTexto,
    if (d.forma case final f?) 'form': f.codigo,
    'concept': d.concepto,
    if (clase.esEgreso) 'payee': d.aQuien,
    'categoryId': d.categoriaId,
    'serviceId': d.servicioId,
    'branchId': d.sucursalId,
    'areaId': d.areaId,
    'notes': d.observaciones,
  };

  Future<Result<DetalleDeMovimiento>> registrar({
    required String empresaId,
    required ClaseDeMovimiento clase,
    required DatosDeMovimiento datos,
  }) => _movimiento(empresaId, clase, '', _datos(clase, datos));

  /// [datos] es **el movimiento completo** como debe quedar.
  Future<Result<DetalleDeMovimiento>> corregir({
    required String empresaId,
    required ClaseDeMovimiento clase,
    required Movimiento movimiento,
    required DatosDeMovimiento datos,
    required String motivo,
  }) => _movimiento(empresaId, clase, '/${movimiento.id}/correct', {
    'expectedVersion': movimiento.version,
    'reason': motivo,
    ..._datos(clase, datos),
  });

  Future<Result<DetalleDeMovimiento>> cancelar({
    required String empresaId,
    required ClaseDeMovimiento clase,
    required Movimiento movimiento,
    required String motivo,
  }) => _movimiento(empresaId, clase, '/${movimiento.id}/cancel', {
    'expectedVersion': movimiento.version,
    'reason': motivo,
  });

  /// Con [reemplaza], el anterior se conserva.
  Future<Result<DetalleDeMovimiento>> subirComprobante({
    required String empresaId,
    required ClaseDeMovimiento clase,
    required String movimientoId,
    required ArchivoElegido archivo,
    String? reemplaza,
  }) => _subir(
    empresaId,
    '/${clase.enLaApi}/$movimientoId/receipt',
    archivo,
    reemplaza,
    'el ${clase.nombre}',
  );

  Future<Result<DetalleDeMovimiento>> _subir(
    String empresaId,
    String comprobantes,
    ArchivoElegido archivo,
    String? reemplaza,
    String que,
  ) async => leerUno(
    await _api.postMultipart(
      _ruta(empresaId, reemplaza == null ? comprobantes : '$comprobantes/$reemplaza/replace'),
      campo: 'file',
      nombreDeArchivo: archivo.nombre,
      bytes: archivo.bytes,
    ),
    que,
    DetalleDeMovimiento.deJson,
  );

  Future<Result<ArchivoParaAbrir>> bajarComprobante({
    required String empresaId,
    required ClaseDeMovimiento clase,
    required String movimientoId,
    required ComprobanteDePago comprobante,
  }) async => leerArchivo(
    await _api.getBytes(
      _ruta(empresaId, '/${clase.enLaApi}/$movimientoId/receipt/${comprobante.id}/content'),
    ),
    nombre: comprobante.nombre,
    tipo: comprobante.tipo,
  );

  // =========================================================================
  // Deudas y crédito
  // =========================================================================

  /// Todas: las activas, las liquidadas y las canceladas.
  Future<Result<DeudasDeLaEmpresa>> deudas({required String empresaId}) =>
      _ver(empresaId, '/debts', 'las deudas', DeudasDeLaEmpresa.deJson);

  Future<Result<DetalleDeDeuda>> deuda({
    required String empresaId,
    required String deudaId,
  }) => _ver(empresaId, '/debts/$deudaId', 'la deuda', DetalleDeDeuda.deJson);

  Future<Result<List<SucesoDelDocumento>>> historialDeDeuda({
    required String empresaId,
    required String deudaId,
  }) async => leerLista(
    await _api.get(_ruta(empresaId, '/debts/$deudaId/history')),
    'lo que ha pasado con la deuda',
    SucesoDelDocumento.deJson,
  );

  Future<Result<Deuda>> _deuda(
    String empresaId,
    String resto,
    Map<String, Object?> cuerpo,
  ) => _mandar(empresaId, '/debts$resto', cuerpo, 'la deuda', Deuda.deJson);

  Future<Result<Deuda>> registrarDeuda({
    required String empresaId,
    required NuevaDeuda deuda,
  }) => _deuda(empresaId, '', deuda.enJson);

  /// Su tipo, su importe y con cuánto empezó no cambian. [datos] va completo.
  Future<Result<Deuda>> corregirDeuda({
    required String empresaId,
    required Deuda deuda,
    required DatosDeDeuda datos,
    required String motivo,
  }) => _deuda(empresaId, '/${deuda.id}/correct', {
    'expectedVersion': deuda.version,
    'reason': motivo,
    ...datos.enJson,
  });

  Future<Result<Deuda>> cancelarDeuda({
    required String empresaId,
    required Deuda deuda,
    required PorQueSeCancela porque,
    required String motivo,
  }) => _deuda(empresaId, '/${deuda.id}/cancel', {
    'expectedVersion': deuda.version,
    'reason': motivo,
    'kind': porque.codigo,
  });

  Future<Result<DetalleDeMovimiento>> _enLaDeuda(
    String empresaId,
    String deudaId,
    String que,
    Movimiento? corrige,
    String? motivo,
    Map<String, Object?> datos,
  ) => _mandar(
    empresaId,
    '/debts/$deudaId/$que${corrige == null ? '' : '/${corrige.id}/correct'}',
    {
      if (corrige != null) ...{'expectedVersion': corrige.version, 'reason': motivo},
      ...datos,
    },
    'el movimiento',
    DetalleDeMovimiento.deJson,
  );

  /// Crea también su egreso. Con [corrige], lo cambia, y el egreso cambia con él.
  Future<Result<DetalleDeMovimiento>> pagarDeuda({
    required String empresaId,
    required String deudaId,
    required DatosDePagoDeDeuda datos,
    Movimiento? corrige,
    String? motivo,
  }) => _enLaDeuda(empresaId, deudaId, 'payments', corrige, motivo, {
    'accountId': datos.cuentaId,
    'amountMinor': datos.importeMenores,
    'interestMinor': datos.interesesMenores,
    'occurredOn': datos.fecha.enTexto,
    'form': datos.forma.codigo,
    'reference': datos.referencia,
    'notes': datos.observaciones,
  });

  /// Los intereses o la comisión que el banco cargó a una tarjeta.
  Future<Result<DetalleDeMovimiento>> agregarIntereses({
    required String empresaId,
    required String deudaId,
    required DatosDeIntereses datos,
    Movimiento? corrige,
    String? motivo,
  }) => _enLaDeuda(empresaId, deudaId, 'interest', corrige, motivo, {
    'concept': datos.concepto,
    'amountMinor': datos.importeMenores,
    'occurredOn': datos.fecha.enTexto,
    'notes': datos.observaciones,
  });

  Future<Result<DetalleDeMovimiento>> cancelarEnLaDeuda({
    required String empresaId,
    required String deudaId,
    required Movimiento movimiento,
    required String motivo,
  }) => _mandar(
    empresaId,
    '/debts/$deudaId/movements/${movimiento.id}/cancel',
    {'expectedVersion': movimiento.version, 'reason': motivo},
    'el movimiento',
    DetalleDeMovimiento.deJson,
  );

  /// El de un pago de deuda. Se abre desde su egreso, con [bajarComprobante].
  Future<Result<DetalleDeMovimiento>> subirComprobanteDeDeuda({
    required String empresaId,
    required String deudaId,
    required String movimientoId,
    required ArchivoElegido archivo,
    String? reemplaza,
  }) => _subir(
    empresaId,
    '/debts/$deudaId/movements/$movimientoId/receipt',
    archivo,
    reemplaza,
    'el movimiento',
  );

  // =========================================================================
  // Categorías
  // =========================================================================

  Future<Result<CategoriasDelAnio>> categorias({
    required String empresaId,
    required bool archivadas,
    required int anio,
  }) => _ver(
    empresaId,
    '/categories',
    'las categorías',
    CategoriasDelAnio.deJson,
    query: {'state': archivadas ? 'archivadas' : 'vigentes', 'year': '$anio'},
  );

  Future<Result<CategoriaFinanciera>> _categoria(
    String empresaId,
    String resto,
    Map<String, Object?> cuerpo,
  ) => _mandar(
    empresaId,
    '/categories$resto',
    cuerpo,
    'la categoría',
    CategoriaFinanciera.deJson,
  );

  Future<Result<CategoriaFinanciera>> crearCategoria({
    required String empresaId,
    required String nombre,
    required UsoDeCategoria uso,
  }) => _categoria(empresaId, '', {'name': nombre, 'appliesTo': uso.codigo});

  /// Cuántas agregó: las que ya estaban se respetan.
  Future<Result<int>> agregarRecomendadas({required String empresaId}) => _mandar(
    empresaId,
    '/categories/recommended',
    const {},
    'las categorías',
    (json) => json['added'] as int,
  );

  Future<Result<CategoriaFinanciera>> corregirCategoria({
    required String empresaId,
    required CategoriaFinanciera categoria,
    required String nombre,
    required UsoDeCategoria uso,
  }) => _categoria(empresaId, '/${categoria.id}/correct', {
    'expectedVersion': categoria.version,
    'name': nombre,
    'appliesTo': uso.codigo,
  });

  Future<Result<CategoriaFinanciera>> archivarCategoria({
    required String empresaId,
    required CategoriaFinanciera categoria,
    required bool archivar,
  }) => _categoria(empresaId, '/${categoria.id}/${archivar ? 'archive' : 'restore'}', {
    'expectedVersion': categoria.version,
  });
}

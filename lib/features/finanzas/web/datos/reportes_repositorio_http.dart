import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/reporte_de_cobranza.dart';
import '../modelos/reportes_del_periodo.dart';
import 'leer_respuesta.dart';

/// Los reportes de Cobranza, contra la API. **Devuelve `Result`, nunca lanza.** No guardan nada.
class ReportesRepositorioHttp {
  const ReportesRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static const _tipoDeExcel = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static String _ruta(String empresaId, String resto) =>
      CompanyRuta.de(empresaId, '/reports/collections/$resto');

  Future<Result<CobranzaDelMes>> delMes({
    required String empresaId,
    required DiaDeNegocio mes,
    String? clienteId,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId, 'month'),
      query: sinNulos({'month': mes.enTexto, 'clientId': clienteId}),
    ),
    'la cobranza del mes',
    CobranzaDelMes.deJson,
  );

  Future<Result<CarteraAHoy>> cartera({required String empresaId, String? clienteId}) async =>
      leerUno(
        await _api.get(_ruta(empresaId, 'portfolio'), query: sinNulos({'clientId': clienteId})),
        'la cartera',
        CarteraAHoy.deJson,
      );

  /// El mismo reporte que se está viendo, en Excel.
  Future<Result<ArchivoParaAbrir>> excel({
    required String empresaId,
    required VistaDeReporte vista,
  }) async {
    final delMes = vista.reporte == ReporteDeCobranza.delMes;

    return leerArchivo(
      await _api.getBytes(
        _ruta(empresaId, '${delMes ? 'month' : 'portfolio'}/workbook'),
        query: sinNulos({
          'month': delMes ? vista.mes.enTexto : null,
          'clientId': vista.clienteId,
        }),
      ),
      nombre: delMes
          ? 'Cobranza ${vista.mes.enTexto.substring(0, 7)}.xlsx'
          : 'Cartera ${DiaDeNegocio.hoy().enTexto}.xlsx',
      tipo: _tipoDeExcel,
    );
  }

  // =========================================================================
  // REPORTES 13B — el General y el de Finanzas por periodo
  // =========================================================================

  static const _tipoDePdf = 'application/pdf';

  Future<Result<ReporteGeneral>> general({
    required String empresaId,
    required PeriodoPedido periodo,
  }) async => leerUno(
    await _api.get(CompanyRuta.de(empresaId, '/reports/general'), query: periodo.enConsulta),
    'el reporte general',
    ReporteGeneral.deJson,
  );

  Future<Result<ReporteDeFinanzas>> finanzas({
    required String empresaId,
    required PeriodoPedido periodo,
    String? clienteId,
  }) async => leerUno(
    await _api.get(
      CompanyRuta.de(empresaId, '/reports/finance'),
      query: {...periodo.enConsulta, ...sinNulos({'clientId': clienteId})},
    ),
    'el reporte de finanzas',
    ReporteDeFinanzas.deJson,
  );

  /// El General en PDF o en Excel.
  Future<Result<ArchivoParaAbrir>> archivoDelGeneral({
    required String empresaId,
    required PeriodoPedido periodo,
    required bool pdf,
    required String nombre,
  }) async => leerArchivo(
    await _api.getBytes(
      CompanyRuta.de(empresaId, '/reports/general/${pdf ? 'pdf' : 'workbook'}'),
      query: periodo.enConsulta,
    ),
    nombre: '$nombre.${pdf ? 'pdf' : 'xlsx'}',
    tipo: pdf ? _tipoDePdf : _tipoDeExcel,
  );

  /// La vista de Finanzas que se está viendo, en PDF o en Excel. La cobranza del mes y la
  /// cartera bajan su Excel de siempre, que trae cada pago.
  Future<Result<ArchivoParaAbrir>> archivoDeFinanzas({
    required String empresaId,
    required VistaDeReporte vista,
    required bool pdf,
  }) async {
    if (!pdf && (vista.reporte == ReporteDeCobranza.delMes || vista.reporte == ReporteDeCobranza.cartera)) {
      return excel(empresaId: empresaId, vista: vista);
    }

    final (ruta, query, nombre) = switch (vista.reporte) {
      ReporteDeCobranza.delMes => (
        '/reports/collections/month/pdf',
        sinNulos({'month': vista.mes.enTexto, 'clientId': vista.clienteId}),
        'Cobranza ${vista.mes.enTexto.substring(0, 7)}',
      ),
      ReporteDeCobranza.cartera => (
        '/reports/collections/portfolio/pdf',
        sinNulos({'clientId': vista.clienteId}),
        'Cartera ${DiaDeNegocio.hoy().enTexto}',
      ),
      final r => (
        '/reports/finance/${r.codigo}/${pdf ? 'pdf' : 'workbook'}',
        {...vista.periodo.enConsulta, ...sinNulos({'clientId': vista.clienteId})},
        '${r.nombre} ${DiaDeNegocio.hoy().enTexto}',
      ),
    };

    return leerArchivo(
      await _api.getBytes(CompanyRuta.de(empresaId, ruta), query: query),
      nombre: '$nombre.${pdf ? 'pdf' : 'xlsx'}',
      tipo: pdf ? _tipoDePdf : _tipoDeExcel,
    );
  }
}
import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../modelos/reporte_de_cobranza.dart';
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
}

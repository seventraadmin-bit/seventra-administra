import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../modelos/festivo.dart';
import 'leer_respuesta.dart';

/// Los días festivos de la empresa, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// No hay borrado: se quita, se conserva y se puede volver a poner.
class FestivosRepositorioHttp {
  const FestivosRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, [String resto = '']) =>
      CompanyRuta.de(empresaId, '/holidays$resto');

  /// Los vigentes, con su fecha en [anio]; el que ese año no toca no viene. Los quitados salen
  /// todos, del año que sean.
  Future<Result<List<Festivo>>> listar({
    required String empresaId,
    required int anio,
    required bool quitados,
  }) async => leerUno(
    await _api.get(
      _ruta(empresaId),
      query: {'state': quitados ? 'quitados' : 'vigentes', 'year': '$anio'},
    ),
    'los días festivos',
    (json) => [
      for (final f in json['items'] as List) Festivo.deJson(f as Map<String, dynamic>),
    ],
  );

  /// No guarda nada.
  Future<Result<PrevioDeFestivo>> previo({
    required String empresaId,
    required ReglaDeFestivo regla,
  }) async => leerUno(
    await _api.post(_ruta(empresaId, '/preview'), json: regla.enJson),
    'los días que siguen',
    PrevioDeFestivo.deJson,
  );

  Future<Result<Festivo>> agregar({
    required String empresaId,
    required String nombre,
    required ReglaDeFestivo regla,
  }) async => leerUno(
    await _api.post(_ruta(empresaId), json: {'name': nombre, ...regla.enJson}),
    'el día festivo',
    Festivo.deJson,
  );

  Future<Result<Festivo>> _acto(
    String empresaId,
    Festivo f,
    String acto, [
    Map<String, Object?> cuerpo = const {},
  ]) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/${f.id}/$acto'),
      json: {'expectedVersion': f.version, ...cuerpo},
    ),
    'el día festivo',
    Festivo.deJson,
  );

  Future<Result<Festivo>> corregir(
    String empresaId,
    Festivo f, {
    required String nombre,
    required ReglaDeFestivo regla,
    required String motivo,
  }) => _acto(empresaId, f, 'correct', {
    'reason': motivo,
    'holiday': {'name': nombre, ...regla.enJson},
  });

  Future<Result<Festivo>> quitar(String empresaId, Festivo f, {required String motivo}) =>
      _acto(empresaId, f, 'remove', {'reason': motivo});

  Future<Result<Festivo>> volverAPoner(String empresaId, Festivo f) =>
      _acto(empresaId, f, 'restore');
}

import '../../../../core/api/api_client_autenticado.dart';
import '../../../../core/company/company_ruta.dart';
import '../../../../core/error/result.dart';
import '../../../finanzas/web/datos/leer_respuesta.dart';
import '../modelos/cumple.dart';

/// **SEVENTRA CUMPLE · CU-3**, contra la API. **Devuelve `Result`, nunca lanza.**
///
/// Del lado del cliente: ver pide `PermisoCompany.cumpleProveedoresVer`; invitar, reenviar,
/// retirar, terminar y pedir el cambio de correo, `cumpleProveedoresGestionar`. Del lado del
/// proveedor: `cumpleClientesVer`. Lo de otra empresa responde «no existe».
class CumpleRepositorioHttp {
  const CumpleRepositorioHttp(this._api);

  final ApiClientAutenticado _api;

  static String _ruta(String empresaId, String resto) => CompanyRuta.de(empresaId, '/cumple$resto');

  static List<T> _items<T>(Map<String, dynamic> j, T Function(Map<String, dynamic>) leer) => [
    if (j['items'] case final List l)
      for (final x in l)
        if (x is Map<String, dynamic>) leer(x),
  ];

  /// [historial] falso: por aceptar y vencidas. Verdadero: aceptadas y retiradas.
  Future<Result<List<InvitacionDeProveedor>>> invitaciones(String empresaId, {bool historial = false}) async =>
      leerUno(
        await _api.get(
          _ruta(empresaId, '/supplier-invitations'),
          query: {'tab': historial ? 'historial' : 'vigentes'},
        ),
        'las invitaciones',
        (j) => _items(j, InvitacionDeProveedor.deJson),
      );

  Future<Result<InvitacionEnviada>> invitar(String empresaId, InvitacionPorMandar i) async => leerUno(
    await _api.post(_ruta(empresaId, '/supplier-invitations'), json: i.json),
    'la invitación',
    InvitacionEnviada.deJson,
  );

  /// Enlace nuevo y 7 días más; el anterior deja de servir.
  Future<Result<InvitacionEnviada>> reenviar(String empresaId, String invitacionId) async => leerUno(
    await _api.post(_ruta(empresaId, '/supplier-invitations/$invitacionId/resend')),
    'la invitación',
    InvitacionEnviada.deJson,
  );

  Future<Result<InvitacionDeProveedor>> retirar(String empresaId, String invitacionId) async => leerUno(
    await _api.post(_ruta(empresaId, '/supplier-invitations/$invitacionId/revoke')),
    'la invitación',
    InvitacionDeProveedor.deJson,
  );

  /// [terminadas] falso: los vigentes. Verdadero: los terminados, con su motivo.
  Future<Result<List<LigaDeCumple>>> proveedores(String empresaId, {bool terminadas = false}) async => leerUno(
    await _api.get(_ruta(empresaId, '/suppliers'), query: {'tab': terminadas ? 'terminadas' : 'vigentes'}),
    'los proveedores',
    (j) => _items(j, LigaDeCumple.deJson),
  );

  Future<Result<LigaDeCumple>> terminar(String empresaId, String ligaId, {required String motivo}) async => leerUno(
    await _api.post(_ruta(empresaId, '/suppliers/$ligaId/end'), json: {'reason': motivo.trim()}),
    'la liga',
    LigaDeCumple.deJson,
  );

  /// «El correo ya no sirve»: lo revisa SEVENTRA y lo cambia desde Console.
  Future<Result<void>> pedirCambioDeCorreo(
    String empresaId,
    String ligaId, {
    required String correoNuevo,
    required String motivo,
  }) async => leerUno(
    await _api.post(
      _ruta(empresaId, '/suppliers/$ligaId/email-change'),
      json: {'newEmail': correoNuevo.trim(), 'reason': motivo.trim()},
    ),
    'la solicitud',
    (_) {},
  );

  /// Del lado del proveedor: quién lo invitó.
  Future<Result<List<LigaDeCumple>>> clientes(String empresaId) async => leerUno(
    await _api.get(_ruta(empresaId, '/clients')),
    'tus clientes',
    (j) => _items(j, LigaDeCumple.deJson),
  );
}

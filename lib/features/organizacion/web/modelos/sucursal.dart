/// Una sucursal, tal como la devuelve `GET /companies/{id}/branches`.
///
/// **SUCURSAL ES UN DESTINO ADMINISTRATIVO, NO OPERATIVO**, y es la regla del dominio
/// que más se confunde: dónde está dada de alta una persona no es dónde trabaja. Lo
/// operativo es el Servicio, y Personal **nunca** usa Sucursal como sustituto.
///
/// Modelo plano y propio de la web, por la misma razón que [Area]: el dominio del
/// escritorio habla tipos generados por Drift y aquí no hay Drift.
class Sucursal {
  const Sucursal({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.activa,
    required this.tipoId,
    required this.estadoOperativo,
    this.domicilio,
    this.horario,
  });

  factory Sucursal.deJson(Map<String, dynamic> json) => Sucursal(
    id: json['id'] as String,
    codigo: json['code'] as String,
    nombre: json['name'] as String,
    // `activa` se DERIVA del estado, igual que en Área: dos campos para un solo
    // hecho acabarían discrepando.
    activa: json['status'] == 'activa',
    tipoId: json['branchTypeId'] as String?,
    estadoOperativo: json['operationalStatus'] as String,
    domicilio: _textoOpcional(json['addressLine']),
    horario: _textoOpcional(json['scheduleSummary']),
  );

  /// Un texto que puede no venir: nulo, ausente o en blanco es lo mismo, «no hay».
  static String? _textoOpcional(Object? valor) {
    if (valor is! String) return null;
    final limpio = valor.trim();
    return limpio.isEmpty ? null : limpio;
  }

  final String id;
  final String codigo;
  final String nombre;

  /// ¿Está dada de alta? **No es lo mismo que [estadoOperativo]**: una sucursal
  /// activa puede estar temporalmente cerrada, y una inactiva ya no se usa en
  /// absoluto. Son dos preguntas distintas y el servidor las manda por separado.
  final bool activa;

  /// Su tipo —oficina, bodega—, **o nulo**: las sucursales dadas de alta antes de
  /// que existieran los tipos no tienen ninguno.
  ///
  /// Nulo NO es «sin tipo porque alguien lo borró»: la columna es opcional por
  /// historia, y mostrarlo como «—» es más honesto que inventar un tipo.
  final String? tipoId;

  /// `operando`, `cerrada_temporalmente`… Lo manda el servidor y la pantalla lo
  /// traduce; **no se deriva de [activa]**.
  final String estadoOperativo;

  /// El domicilio en una línea —«Av. Hidalgo 210, Toluca, Estado de México»—, **o
  /// nulo**: la sucursal no tiene domicilio capturado, o quien mira no tiene permiso de
  /// ver el expediente. El servidor ya lo manda armado; la web no lo recompone.
  final String? domicilio;

  /// El horario resumido —«Lun a vie 9:00–18:00»—, **o nulo**, por lo mismo que
  /// [domicilio].
  final String? horario;

  /// La misma sucursal con algún campo cambiado, **para avisar a la lista** de lo que
  /// el expediente acaba de guardar.
  ///
  /// No es un atajo para construir sucursales: lo que se pasa viene de una respuesta
  /// del servidor. Sin esto, la lista seguiría enseñando el nombre viejo hasta que
  /// alguien recargara la pantalla.
  Sucursal copiaCon({
    String? nombre,
    String? tipoId,
    bool? activa,
    String? estadoOperativo,
  }) => Sucursal(
    id: id,
    codigo: codigo,
    nombre: nombre ?? this.nombre,
    activa: activa ?? this.activa,
    // ⚠️ `tipoId` ES ANULABLE DE VERDAD —una sucursal histórica no tiene tipo— así
    // que aquí `null` significa «no lo cambies» y no «bórralo». Quitarle el tipo a
    // una sucursal no es algo que esta pantalla pueda hacer.
    tipoId: tipoId ?? this.tipoId,
    estadoOperativo: estadoOperativo ?? this.estadoOperativo,
    // EL RESUMEN SE QUEDA COMO ESTABA: lo arma el servidor, y la lista lo vuelve a
    // pedir al recargar.
    domicilio: domicilio,
    horario: horario,
  );
}

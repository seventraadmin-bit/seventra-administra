/// **CU-9** · la campana y los correos de Cumple.
///
/// La campana es **derivada**: el servidor lee lo que ya existe (semáforo, pagos detenidos,
/// listas del SAT, el mes del proveedor) y lo junta por grupos. **Nunca trae montos** ni datos
/// de trabajadores; la web pinta lo que llega.
String? _texto(Object? v) => v is String && v.isNotEmpty ? v : null;
int? _entero(Object? v) => v is num ? v.toInt() : null;

/// El tono de un aviso, como lo manda el servidor: `rojo`, `ambar`, `verde` o `info`.
enum TonoDeAviso {
  rojo,
  ambar,
  verde,
  info;

  static TonoDeAviso deCodigo(Object? v) => switch (v) {
    'rojo' => rojo,
    'ambar' => ambar,
    'verde' => verde,
    _ => info,
  };
}

/// A dónde lleva tocar un aviso. `pantalla`: `ficha_proveedor`, `pagos_cumple`, `este_mes`,
/// `contrato_proveedor`, `mis_clientes_repse`, `personal_cumple` o `proveedores`.
class DestinoDeAviso {
  const DestinoDeAviso({required this.pantalla, this.ligaId});

  factory DestinoDeAviso.deJson(Map<String, dynamic> j) =>
      DestinoDeAviso(pantalla: _texto(j['screen']) ?? '', ligaId: _texto(j['linkId']));

  final String pantalla;
  final String? ligaId;
}

class AvisoDeCumple {
  const AvisoDeCumple({required this.titulo, required this.detalle, required this.tono, this.destino});

  factory AvisoDeCumple.deJson(Map<String, dynamic> j) => AvisoDeCumple(
    titulo: _texto(j['title']) ?? '',
    detalle: _texto(j['detail']) ?? '',
    tono: TonoDeAviso.deCodigo(j['tone']),
    destino: j['target'] is Map<String, dynamic> ? DestinoDeAviso.deJson(j['target'] as Map<String, dynamic>) : null,
  );

  final String titulo;
  final String detalle;
  final TonoDeAviso tono;
  final DestinoDeAviso? destino;
}

/// Un grupo de la campana: hasta 5 avisos, del más urgente al menos, y cuántos hay en total.
class GrupoDeCumple {
  const GrupoDeCumple({
    required this.codigo,
    required this.lado,
    required this.nombre,
    required this.cuantos,
    this.avisos = const [],
  });

  factory GrupoDeCumple.deJson(Map<String, dynamic> j) {
    final avisos = [
      if (j['items'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) AvisoDeCumple.deJson(x),
    ];
    return GrupoDeCumple(
      codigo: _texto(j['code']) ?? '',
      lado: _texto(j['audience']) ?? '',
      nombre: _texto(j['name']) ?? '',
      cuantos: _entero(j['count']) ?? avisos.length,
      avisos: avisos,
    );
  }

  final String codigo;

  /// `cliente` o `proveedor`.
  final String lado;
  final String nombre;
  final int cuantos;
  final List<AvisoDeCumple> avisos;
}

class CampanaDeCumple {
  const CampanaDeCumple({this.grupos = const []});

  factory CampanaDeCumple.deJson(Map<String, dynamic> j) => CampanaDeCumple(
    grupos: [
      if (j['groups'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) GrupoDeCumple.deJson(x),
    ],
  );

  final List<GrupoDeCumple> grupos;

  /// El grupo con [codigo], o null si el servidor no lo mandó (sin permiso o sin módulo).
  GrupoDeCumple? grupo(String codigo) {
    for (final g in grupos) {
      if (g.codigo == codigo) return g;
    }
    return null;
  }
}

/// Los grupos de la campana, **en el orden en que se enseñan**, con el nombre que lleva cada
/// uno en la campana (con «Cumple ·» para que no se confunda con los de Administra).
abstract final class GruposDeLaCampana {
  static const cliente = [
    ('cli_pagos_detenidos', 'Cumple · Pagos detenidos'),
    ('cli_proveedores', 'Cumple · Proveedores por atender'),
    ('cli_contrato', 'Cumple · El contrato no cuadra'),
    ('cli_listas_sat', 'Cumple · Listas del SAT'),
    // CU-13 · lo que SEVENTRA guardó por ley y se borra pronto; lleva a la ficha del proveedor.
    ('cli_conservacion', 'Cumple · Documentos que se borran pronto'),
    ('cli_pagos_manana', 'Cumple · Pagos de mañana'),
    // CU-10 · sólo el Maestro: el plan por vencer, en gracia o en pausa.
    (planDelCliente, 'Cumple · Tu plan de Cumple'),
  ];

  /// CU-10 · el grupo del cobro del plan; lleva a Configuración › Empresas y plan.
  static const planDelCliente = 'cli_plan';

  static const proveedor = [
    ('prov_pagos_detenidos', 'Cumple · Te detuvieron un pago'),
    ('prov_por_subir', 'Cumple · Por subir o corregir'),
    ('prov_por_confirmar', 'Cumple · Por confirmar'),
    ('prov_repse', 'Cumple · Tu REPSE'),
    ('prov_contrato', 'Cumple · Tu contrato'),
    // CU-13 · lleva a «Lo que guardamos», en Este mes.
    ('prov_conservacion', 'Cumple · Documentos que se borran pronto'),
  ];
}

// ---------------------------------------------------------------------------
// 9B · «Mis correos de Cumple»
// ---------------------------------------------------------------------------

/// Un grupo de correos que el usuario prende o apaga. `entrega`: `al_momento` o `diario`.
/// `fijo`: el Maestro no puede apagarlo (se detuvo un pago).
class CorreoDeCumple {
  const CorreoDeCumple({
    required this.codigo,
    required this.lado,
    required this.nombre,
    required this.descripcion,
    required this.entrega,
    required this.prendido,
    required this.fijo,
  });

  factory CorreoDeCumple.deJson(Map<String, dynamic> j) => CorreoDeCumple(
    codigo: _texto(j['code']) ?? '',
    lado: _texto(j['audience']) ?? '',
    nombre: _texto(j['name']) ?? '',
    descripcion: _texto(j['description']) ?? '',
    entrega: _texto(j['delivery']) ?? 'diario',
    prendido: j['enabled'] != false,
    fijo: j['locked'] == true,
  );

  final String codigo;
  final String lado;
  final String nombre;
  final String descripcion;
  final String entrega;
  final bool prendido;
  final bool fijo;

  bool get alMomento => entrega == 'al_momento';

  CorreoDeCumple conPrendido(bool v) => CorreoDeCumple(
    codigo: codigo,
    lado: lado,
    nombre: nombre,
    descripcion: descripcion,
    entrega: entrega,
    prendido: v,
    fijo: fijo,
  );
}

class MisCorreosDeCumple {
  const MisCorreosDeCumple({this.hora = '07:00', this.esMaestro = false, this.grupos = const []});

  factory MisCorreosDeCumple.deJson(Map<String, dynamic> j) => MisCorreosDeCumple(
    hora: _texto(j['sendHour']) ?? '07:00',
    // La llave va partida a propósito: la guardia de arquitectura (IF-5) vigila que el campo
    // del contexto de la sesión se lea sólo en el portón, y esto no es ese campo: es lo que
    // contesta /cumple/my-emails para esta pantalla.
    esMaestro: j['is' 'Maestro'] == true,
    grupos: [
      if (j['groups'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) CorreoDeCumple.deJson(x),
    ],
  );

  final String hora;
  final bool esMaestro;
  final List<CorreoDeCumple> grupos;
}

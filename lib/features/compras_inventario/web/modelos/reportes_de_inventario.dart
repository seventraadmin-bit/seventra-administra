import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/modelos/pago.dart' show mesDeLaDireccion, mesEnLaDireccion;

/// Los reportes que se descargan, en PDF con el logotipo de la empresa o en Excel. El código es el de la ruta.
enum ReporteDeInventario {
  resumen('resumen', 'Este resumen', 'lo que se ve en esta pantalla'),
  existencias('existencias', 'Existencias', 'lo que hay y cuánto vale, por artículo, talla y bodega'),
  consumo('consumo', 'Consumo por servicio', 'lo que se entregó a cada servicio y a su personal'),
  compras('compras', 'Compras', 'cada compra del mes, por proveedor'),
  entregas('entregas', 'Entregas a personas', 'quién se llevó qué, lo que vale y lo que se cobra'),
  movimientos('movimientos', 'Movimientos', 'todo lo que entró y salió en el mes'),
  porPersona('por-persona', 'Lo que tiene cada persona', 'a hoy, lo que se tiene que regresar'),
  fuera('fuera', 'Lavandería y reparación', 'lo que está fuera, de quién y desde cuándo'),
  ajustes('ajustes', 'Ajustes de los conteos', 'cada diferencia, con su motivo');

  const ReporteDeInventario(this.codigo, this.nombre, this.queTrae);

  final String codigo;
  final String nombre;
  final String queTrae;
}

typedef OpcionDeReporte = ({String id, String nombre});

/// Un renglón con su barra: una bodega, una categoría, un servicio o un proveedor.
class MontoDeReporte {
  const MontoDeReporte({required this.id, required this.nombre, required this.menores, this.cuantas});

  factory MontoDeReporte.deJson(Map<String, dynamic> j) => MontoDeReporte(
    id: j['id'] as String?,
    nombre: j['name'] as String,
    menores: (j['valueMinor'] as num).toInt(),
    cuantas: j['purchases'] as int?,
  );

  final String? id;
  final String nombre;
  final int menores;

  /// Sólo en los proveedores: cuántas compras.
  final int? cuantas;
}

class EntregaAPersona {
  const EntregaAPersona({
    required this.personaId,
    required this.nombre,
    required this.detalle,
    required this.queSeLlevo,
    required this.menores,
    required this.cobraMenores,
  });

  factory EntregaAPersona.deJson(Map<String, dynamic> j) => EntregaAPersona(
    personaId: j['employeeId'] as String,
    nombre: j['name'] as String,
    detalle: j['detail'] as String? ?? '',
    queSeLlevo: j['items'] as String? ?? '',
    menores: (j['valueMinor'] as num).toInt(),
    cobraMenores: (j['chargeMinor'] as num?)?.toInt() ?? 0,
  );

  final String personaId;
  final String nombre;

  /// El servicio donde trabaja, o el número de empleado.
  final String detalle;
  final String queSeLlevo;
  final int menores;
  final int cobraMenores;
}

/// Lo que se ve en Reportes de Compras e inventario: lo que hay a hoy y lo que pasó en el mes.
class ReportesDeInventario {
  const ReportesDeInventario({
    required this.mes,
    required this.alDia,
    required this.moneda,
    required this.bodegas,
    required this.categorias,
    required this.porBodega,
    required this.porCategoria,
    required this.porServicio,
    required this.compras,
    required this.porProveedor,
    required this.personas,
    required this.personasMas,
    required this.personasMasMenores,
  });

  factory ReportesDeInventario.deJson(Map<String, dynamic> j) {
    List<MontoDeReporte> montos(String k) => [
      for (final x in (j[k] as List? ?? const [])) MontoDeReporte.deJson(x as Map<String, dynamic>),
    ];
    List<OpcionDeReporte> opciones(String k) => [
      for (final x in (j[k] as List? ?? const []))
        if (x case {'id': final String id, 'name': final String nombre}) (id: id, nombre: nombre),
    ];

    return ReportesDeInventario(
      mes: DiaDeNegocio.deTexto(j['month'] as String?) ?? DiaDeNegocio.hoy(),
      alDia: DiaDeNegocio.deTexto(j['asOf'] as String?) ?? DiaDeNegocio.hoy(),
      moneda: j['currency'] as String? ?? 'MXN',
      bodegas: opciones('branches'),
      categorias: opciones('categories'),
      porBodega: montos('stockByBranch'),
      porCategoria: montos('stockByCategory'),
      porServicio: montos('byService'),
      compras: j['purchaseCount'] as int? ?? 0,
      porProveedor: montos('bySupplier'),
      personas: [
        for (final x in (j['people'] as List? ?? const [])) EntregaAPersona.deJson(x as Map<String, dynamic>),
      ],
      personasMas: j['morePeople'] as int? ?? 0,
      personasMasMenores: (j['morePeopleValueMinor'] as num?)?.toInt() ?? 0,
    );
  }

  /// El primer día del mes que se ve.
  final DiaDeNegocio mes;

  /// Lo que hay se cuenta a este día: hoy, o el último del mes si ya pasó.
  final DiaDeNegocio alDia;
  final String moneda;

  /// Para los filtros: todas, no sólo las que traen algo.
  final List<OpcionDeReporte> bodegas;
  final List<OpcionDeReporte> categorias;

  final List<MontoDeReporte> porBodega;
  final List<MontoDeReporte> porCategoria;
  final List<MontoDeReporte> porServicio;
  final int compras;
  final List<MontoDeReporte> porProveedor;

  /// Las que más se llevaron; el resto va junto en [personasMas].
  final List<EntregaAPersona> personas;
  final int personasMas;
  final int personasMasMenores;
}

/// Lo que se está viendo: vive en la dirección.
class VistaDeReporteDeInventario {
  const VistaDeReporteDeInventario({required this.mes, this.bodegaId, this.categoriaId});

  /// **Lo que no se entienda se ignora.** Un mes que no ha empezado no tiene reporte: se enseña el de hoy.
  factory VistaDeReporteDeInventario.deDireccion(Map<String, String> p, {required DiaDeNegocio hoy}) {
    final deHoy = DiaDeNegocio(hoy.anio, hoy.mes, 1);
    final pedido = mesDeLaDireccion(p['mes'], hoy: hoy) ?? deHoy;

    return VistaDeReporteDeInventario(
      mes: pedido.diasDesde(deHoy) > 0 ? deHoy : pedido,
      bodegaId: p['bodega'],
      categoriaId: p['categoria'],
    );
  }

  final DiaDeNegocio mes;
  final String? bodegaId;
  final String? categoriaId;

  VistaDeReporteDeInventario con({DiaDeNegocio? mes, String? Function()? bodegaId, String? Function()? categoriaId}) =>
      VistaDeReporteDeInventario(
        mes: mes ?? this.mes,
        bodegaId: bodegaId == null ? this.bodegaId : bodegaId(),
        categoriaId: categoriaId == null ? this.categoriaId : categoriaId(),
      );

  Map<String, String> get enDireccion => {
    'mes': mesEnLaDireccion(mes),
    if (bodegaId case final b?) 'bodega': b,
    if (categoriaId case final c?) 'categoria': c,
  };

  Map<String, String?> get consulta => {'month': mes.enTexto, 'branchId': bodegaId, 'categoryId': categoriaId};

  @override
  bool operator ==(Object other) =>
      other is VistaDeReporteDeInventario &&
      other.mes == mes &&
      other.bodegaId == bodegaId &&
      other.categoriaId == categoriaId;

  @override
  int get hashCode => Object.hash(mes, bodegaId, categoriaId);
}

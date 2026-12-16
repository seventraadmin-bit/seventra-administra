/// **Los filtros que comparten Pagos y Complementos**: de qué cliente y de qué mes.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../comercial/web/datos/clientes_repositorio_http.dart';
import '../datos/cuentas_por_cobrar_repositorio_http.dart';
import '../modelos/cuenta_por_cobrar.dart';
import 'piezas_de_documento.dart';

typedef ClientePorElegir = ({String id, String nombre});

/// **Todos, página por página**: a quien no salga no se le podría registrar un pago.
///
/// Sin [clientes] —no puede consultar Comercial— salen los que tienen una cuenta en [listas].
Future<Result<List<ClientePorElegir>>> leerClientesPorElegir({
  required String empresaId,
  required ClientesRepositorioHttp? clientes,
  required CuentasPorCobrarRepositorioHttp cuentas,
  Set<ListaDeCuentas> listas = const {ListaDeCuentas.porCobrar},
}) async {
  final todos = <String, String>{};

  Future<Result<String?>> pagina(ListaDeCuentas lista, String? cursor) async {
    if (clientes != null) {
      final leida = await clientes.listar(empresaId, limite: 200, cursor: cursor);

      return leida.when(
        ok: (p) {
          todos.addAll({for (final c in p.clientes) c.cliente.id: c.cliente.nombreComercial});
          return Result.ok(p.cursorSiguiente);
        },
        failure: Result.failure,
      );
    }

    final leida = await cuentas.listar(
      empresaId: empresaId,
      vista: VistaDeCuentas(lista: lista),
      cursor: cursor,
    );

    return leida.when(
      ok: (p) {
        todos.addAll({for (final c in p.cuentas) c.clienteId: c.cliente});
        return Result.ok(p.siguiente);
      },
      failure: Result.failure,
    );
  }

  for (final lista in clientes == null ? listas : {listas.first}) {
    String? cursor;

    do {
      switch (await pagina(lista, cursor)) {
        case Ok(value: final siguiente):
          cursor = siguiente;
        case Err(:final failure):
          return Result.failure(failure);
      }
    } while (cursor != null);
  }

  return Result.ok(
    [for (final MapEntry(:key, :value) in todos.entries) (id: key, nombre: value)]
      ..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase())),
  );
}

class FiltroDeCliente extends StatelessWidget {
  const FiltroDeCliente({
    required this.clientes,
    required this.elegido,
    required this.nombreDelElegido,
    required this.alElegir,
    super.key,
  });

  final List<ClientePorElegir> clientes;
  final String? elegido;

  /// El que se sepa, por si no está en [clientes].
  final String? nombreDelElegido;

  final ValueChanged<String?> alElegir;

  @override
  Widget build(BuildContext context) => RisegSelect<String?>(
    label: 'Cliente',
    value: elegido,
    items: [
      const RisegSelectItem(value: null, label: 'Todos los clientes'),
      for (final c in clientes) RisegSelectItem(value: c.id, label: c.nombre),
      if (elegido != null && !clientes.any((c) => c.id == elegido))
        RisegSelectItem(value: elegido, label: nombreDelElegido ?? 'El cliente elegido'),
    ],
    onChanged: alElegir,
  );
}

/// El último año y, si es otro, el que se está viendo.
class FiltroDeMes extends StatelessWidget {
  const FiltroDeMes({
    required this.etiqueta,
    required this.mes,
    required this.alElegir,
    this.conTodos = true,
    super.key,
  });

  final String etiqueta;

  /// Si se puede elegir «Todos los meses».
  final bool conTodos;

  final DiaDeNegocio? mes;
  final ValueChanged<DiaDeNegocio?> alElegir;

  List<DiaDeNegocio> get _meses {
    final hoy = DiaDeNegocio.hoy();
    final ultimos = [
      for (var i = 0; i < 12; i++)
        if (DateTime.utc(hoy.anio, hoy.mes - i) case final d) DiaDeNegocio(d.year, d.month, 1),
    ];

    return [
      ...ultimos,
      if (mes case final m? when !ultimos.contains(m)) m,
    ]..sort((a, b) => b.enTexto.compareTo(a.enTexto));
  }

  @override
  Widget build(BuildContext context) => RisegSelect<DiaDeNegocio?>(
    label: etiqueta,
    value: mes,
    items: [
      if (conTodos) const RisegSelectItem(value: null, label: 'Todos los meses'),
      for (final m in _meses)
        RisegSelectItem(value: m, label: '${conMayuscula(mesCompleto(m))} ${m.anio}'),
    ],
    onChanged: alElegir,
  );
}

import 'package:flutter/foundation.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/result.dart';
import '../../../avisos/web/presentation/campana_de_avisos.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/campana.dart';

/// **CU-9A · LOS GRUPOS DE CUMPLE EN LA CAMPANA.**
///
/// ⚠️ **EL PERMISO NO SE DECIDE AQUÍ**: lo decide el portón con las mismas preguntas que las
/// pantallas, y aquí llegan sólo las respuestas ([grupos] `comoCliente`, `pagosDeManana`,
/// `comoProveedor`). El servidor vuelve a decidir en cada lectura.
///
/// **UNA SOLA LECTURA POR VUELTA DE LA CAMPANA**: la campana pide todos sus grupos a la vez; el
/// primero de Cumple arranca la lectura de `/cumple/bell` y los demás esperan la misma. Al
/// terminar se suelta, para que la siguiente vuelta vuelva a preguntar (no hay caché: el aviso
/// es la condición, no el mensaje).
///
/// **Sin montos**: el servidor nunca los manda a la campana, y aquí sólo se pinta lo que llega.
class AvisosDeCumple {
  AvisosDeCumple(this._repositorio);

  final CumpleRepositorioHttp _repositorio;
  (String, Future<Result<CampanaDeCumple>>)? _enCamino;

  Future<Result<CampanaDeCumple>> _leer(String empresaId) {
    final enCamino = _enCamino;
    if (enCamino != null && enCamino.$1 == empresaId) return enCamino.$2;

    late final Future<Result<CampanaDeCumple>> lectura;
    lectura = _repositorio.campana(empresaId).whenComplete(() {
      if (identical(_enCamino?.$2, lectura)) _enCamino = null;
    });
    _enCamino = (empresaId, lectura);
    return lectura;
  }

  /// Los grupos que esta sesión ve, en el orden de [GruposDeLaCampana]. [abrir] recibe el destino
  /// del aviso (o null para «ver todos») y el código de su grupo; [reintentar] vuelve a preguntar.
  List<GrupoDeAvisos> grupos({
    required String empresaId,
    required bool comoCliente,
    required bool pagosDeManana,
    required bool comoProveedor,
    required void Function(DestinoDeAviso? destino, String grupo) abrir,
    required VoidCallback reintentar,
    bool planDelMaestro = false,
  }) {
    final codigos = [
      if (comoCliente)
        ...GruposDeLaCampana.cliente.where(
          (g) =>
              (g.$1 != 'cli_pagos_manana' || pagosDeManana) &&
              (g.$1 != GruposDeLaCampana.planDelCliente || planDelMaestro),
        ),
      if (comoProveedor) ...GruposDeLaCampana.proveedor,
    ];

    return [
      for (final (i, (codigo, nombre)) in codigos.indexed)
        GrupoDeAvisos(
          nombre: nombre,
          leer: () async => (await _leer(empresaId)).when(
            ok: (c) => _filas(c.grupo(codigo), codigo, abrir),
            // ⚠️ **UN ERROR NO ES UN CERO** (regla 33/34): el primer grupo de Cumple lo dice con una
            // fila roja, y los demás no repiten el mismo aviso.
            failure: (_) => i == 0
                ? [
                    FilaDeAviso(
                      titulo: 'No se pudieron revisar los avisos de Cumple',
                      detalle: 'Vuelve a abrir la campana en un momento.',
                      urgencia: RisegStatusTone.error,
                      alAbrir: reintentar,
                    ),
                  ]
                : const <FilaDeAviso>[],
          ),
          verTodos: () => abrir(null, codigo),
        ),
    ];
  }

  static List<FilaDeAviso> _filas(
    GrupoDeCumple? g,
    String codigo,
    void Function(DestinoDeAviso? destino, String grupo) abrir,
  ) {
    if (g == null) return const [];
    final filas = [
      for (final a in g.avisos.take(maximoPorGrupo))
        FilaDeAviso(titulo: a.titulo, detalle: a.detalle, urgencia: urgenciaDe(a.tono), alAbrir: () => abrir(a.destino, codigo)),
    ];
    // La campana sabe que hay más por una fila de más, que no se pinta.
    if (g.cuantos > maximoPorGrupo && filas.length == maximoPorGrupo) filas.add(filas.last);
    return filas;
  }

  static RisegStatusTone urgenciaDe(TonoDeAviso tono) => switch (tono) {
    TonoDeAviso.rojo => RisegStatusTone.error,
    TonoDeAviso.ambar => RisegStatusTone.warning,
    TonoDeAviso.verde => RisegStatusTone.success,
    TonoDeAviso.info => RisegStatusTone.neutral,
  };
}

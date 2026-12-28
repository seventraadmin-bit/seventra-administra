/// **CU-13 · guardar 5 años.** Hasta cuándo se guarda cada documento de Cumple.
///
/// El servidor calcula la fecha con la política vigente (el plazo no vive en la web: si la
/// ley cambia, cambia un dato del servidor). La web sólo la pinta.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';

String? _texto(Object? v) => v is String && v.isNotEmpty ? v : null;
int? _entero(Object? v) => v is num ? v.toInt() : null;

/// Lee `2032-04-30` como **día**, sin hora ni zona: «30/abr/2032» se lee igual en
/// cualquier reloj.
DiaDeNegocio? diaDeConservacion(Object? valor) => DiaDeNegocio.deTexto(_texto(valor));

/// La mayor de dos fechas: si un archivo sirve a varios meses, gana la más lejana.
DiaDeNegocio? mayorDe(DiaDeNegocio? a, DiaDeNegocio? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a.enTexto.compareTo(b.enTexto) >= 0 ? a : b;
}

/// Hasta cuándo se guarda un documento, como se pinta.
///
/// * con fecha: «30/abr/2032»;
/// * documento de la empresa (acta, REPSE, contrato) aún vigente: el plazo no corre;
/// * sin archivo aceptado: «—» (no hay nada que guardar todavía).
class SeGuardaHasta {
  const SeGuardaHasta._(this.dia, this.vigente);

  const SeGuardaHasta.fecha(DiaDeNegocio dia) : this._(dia, false);
  const SeGuardaHasta.mientrasVigente() : this._(null, true);
  const SeGuardaHasta.nada() : this._(null, false);

  /// [keepUntil] es la fecha del servidor; [deLaEmpresa] dice si el documento no es de
  /// un mes; [conArchivo], si ya hay algo aceptado que guardar.
  factory SeGuardaHasta.de({
    required DiaDeNegocio? keepUntil,
    required bool deLaEmpresa,
    required bool conArchivo,
  }) {
    if (keepUntil != null) return SeGuardaHasta.fecha(keepUntil);
    if (conArchivo && deLaEmpresa) return const SeGuardaHasta.mientrasVigente();
    return const SeGuardaHasta.nada();
  }

  final DiaDeNegocio? dia;
  final bool vigente;

  String get texto => switch (this) {
    SeGuardaHasta(:final dia?) => fechaDeNegocioCorta(dia),
    SeGuardaHasta(vigente: true) => 'Mientras esté vigente',
    _ => '—',
  };
}

/// Un grupo de documentos que se borrará pronto (`GET /cumple/retention/expiring`): de un
/// proveedor (lado cliente) o de un cliente (lado proveedor), de un año.
class PorBorrar {
  const PorBorrar({
    required this.nombre,
    required this.documentos,
    required this.seBorra,
    this.ligaId,
    this.anio,
  });

  factory PorBorrar.deJson(Map<String, dynamic> j) => PorBorrar(
    ligaId: _texto(j['linkId']),
    nombre: _texto(j['counterpartName']) ?? _texto(j['supplierName']) ?? _texto(j['clientName']) ?? '',
    anio: _entero(j['year']),
    documentos: _entero(j['documents']) ?? _entero(j['files']) ?? 0,
    seBorra: diaDeConservacion(j['purgeOn'] ?? j['keepUntil']),
  );

  final String? ligaId;
  final String nombre;
  final int? anio;
  final int documentos;
  final DiaDeNegocio? seBorra;

  String get enPalabras {
    final cuantos = documentos == 1 ? '1 documento' : '$documentos documentos';
    final deAnio = anio == null ? '' : ' de $anio';
    final cuando = seBorra == null ? '' : ' · se borran el ${fechaDeNegocioCorta(seBorra!)}';
    return '$cuantos$deAnio$cuando';
  }
}

/// Lo que se borrará en los próximos días (la política dice cuántos: hoy 60).
class PorBorrarPronto {
  const PorBorrarPronto({required this.grupos, this.diasDeAviso});

  factory PorBorrarPronto.deJson(Map<String, dynamic> j) => PorBorrarPronto(
    diasDeAviso: _entero(j['noticeDays']),
    grupos: [
      if (j['items'] case final List l)
        for (final x in l)
          if (x is Map<String, dynamic>) PorBorrar.deJson(x),
    ],
  );

  final int? diasDeAviso;
  final List<PorBorrar> grupos;

  int get documentos => grupos.fold(0, (s, g) => s + g.documentos);
}

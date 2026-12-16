/// **Los días festivos** (Cobranza F7): cuentan días hábiles y avisan. 🚫 No mueven ninguna
/// fecha.
library;

import '../../../../core/fechas/dia_de_negocio.dart';

/// De qué manera cae cada año.
enum ClaseDeFestivo {
  diaFijo('dia_fijo', 'Cada año, el mismo día', 'Como el 25 de diciembre'),
  diaDeLaSemana(
    'n_esimo_dia_semana',
    'Cada año, cierto día de la semana',
    'Como el tercer lunes de marzo',
  ),
  unaSolaVez('fecha_unica', 'Una sola vez', 'Sólo en un año');

  const ClaseDeFestivo(this.codigo, this.nombre, this.ejemplo);

  final String codigo;
  final String nombre;
  final String ejemplo;

  static ClaseDeFestivo deCodigo(String codigo) =>
      values.firstWhere((v) => v.codigo == codigo);
}

/// Cuándo es. Cada clase llena **sólo lo suyo**.
class ReglaDeFestivo {
  const ReglaDeFestivo({
    required this.clase,
    required this.mes,
    this.anio,
    this.dia,
    this.cual,
    this.diaDeLaSemana,
  });

  final ClaseDeFestivo clase;
  final int mes;

  /// Sólo en el de una sola vez.
  final int? anio;
  final int? dia;

  /// De 1 a 4, y 5 es «último».
  final int? cual;

  /// De 1 (lunes) a 7 (domingo).
  final int? diaDeLaSemana;

  Map<String, Object?> get enJson => {
    'kind': clase.codigo,
    'year': anio,
    'month': mes,
    'day': dia,
    'weekOrdinal': cual,
    'weekday': diaDeLaSemana,
  };

  @override
  bool operator ==(Object other) =>
      other is ReglaDeFestivo &&
      other.clase == clase &&
      other.mes == mes &&
      other.anio == anio &&
      other.dia == dia &&
      other.cual == cual &&
      other.diaDeLaSemana == diaDeLaSemana;

  @override
  int get hashCode => Object.hash(clase, mes, anio, dia, cual, diaDeLaSemana);
}

/// Lo que se quitó se conserva, con quién y por qué.
typedef FestivoQuitado = ({DateTime cuando, String? quien, String motivo});

class Festivo {
  const Festivo({
    required this.id,
    required this.version,
    required this.nombre,
    required this.cuandoEs,
    required this.fecha,
    required this.regla,
    required this.oficial,
    required this.loAgrego,
    required this.loCorrigio,
    required this.quitado,
  });

  factory Festivo.deJson(Map<String, dynamic> json) => Festivo(
    id: json['id'] as String,
    version: json['version'] as int,
    nombre: json['name'] as String,
    cuandoEs: json['when'] as String,
    fecha: DiaDeNegocio.deTexto(json['date'] as String?),
    regla: ReglaDeFestivo(
      clase: ClaseDeFestivo.deCodigo(json['kind'] as String),
      mes: json['month'] as int,
      anio: json['year'] as int?,
      dia: json['day'] as int?,
      cual: json['weekOrdinal'] as int?,
      diaDeLaSemana: json['weekday'] as int?,
    ),
    oficial: json['official'] as bool,
    loAgrego: json['addedBy'] as String?,
    loCorrigio: json['correctedBy'] as String?,
    quitado: switch (json['removal']) {
      final Map<String, dynamic> q => (
        cuando: DateTime.parse(q['removedAt'] as String),
        quien: q['removedBy'] as String?,
        motivo: q['reason'] as String,
      ),
      _ => null,
    },
  );

  final String id;

  /// Con la que se hace cada acto: si alguien más lo movió, se rechaza.
  final int version;

  final String nombre;

  /// «12 de marzo», «Tercer lunes de marzo».
  final String cuandoEs;

  /// En el año que se pidió.
  final DiaDeNegocio? fecha;

  final ReglaDeFestivo regla;

  /// De la lista inicial, y no de alguien de la empresa.
  final bool oficial;

  /// Nulos en los oficiales y si ya no se sabe.
  final String? loAgrego;
  final String? loCorrigio;

  final FestivoQuitado? quitado;

  String get deDondeSalio => switch ((loCorrigio, oficial, loAgrego)) {
    (final quien?, _, _) => 'Lo corrigió $quien',
    (_, true, _) => 'Oficial',
    (_, _, final quien?) => 'Lo agregó $quien',
    _ => 'Lo agregó la empresa',
  };
}

/// Cómo se dice una regla y qué días serían los que siguen.
class PrevioDeFestivo {
  const PrevioDeFestivo({required this.cuandoEs, required this.siguientes});

  factory PrevioDeFestivo.deJson(Map<String, dynamic> json) => PrevioDeFestivo(
    cuandoEs: json['when'] as String,
    siguientes: [
      for (final d in json['next'] as List) DiaDeNegocio.deTexto(d as String)!,
    ],
  );

  final String cuandoEs;
  final List<DiaDeNegocio> siguientes;
}

// C7-3 · LO QUE SE CAPTURA EN UN AUMENTO DE PRECIOS, sin widgets.
//
// Reglas aprobadas por el dueño el 15-dic-2026: una sola fecha, que nace vacía; el porcentaje
// es opcional y sólo rellena; una línea sin precio nuevo se queda igual; la que ya tiene un
// precio programado no se toca aquí; y cada precio nuevo termina cuando terminaba el anterior.

import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/condicion_comercial.dart';
import '../modelos/precio_del_cliente.dart';

/// Un importe al mes, sin y con IVA.
typedef ImporteAlMes = ({int sinIva, int conIva});

/// **La misma cuenta que el servidor** (`CommercialSql.ImporteMensual`): 16 %, redondeado por
/// línea al centavo. Aquí hace falta porque el resumen enseña un total que todavía no existe.
ImporteAlMes importeConIva(int menores, TratamientoDeIva? iva) => (
  sinIva: iva == TratamientoDeIva.ivaIncluido ? (menores * 100 + 58) ~/ 116 : menores,
  conIva: iva == TratamientoDeIva.masIva ? (menores * 116 + 50) ~/ 100 : menores,
);

class CapturaDelAumento {
  /// Desde cuándo cobran los precios nuevos. Nace vacía.
  DiaDeNegocio? desde;

  List<PrecioDelCliente> lineas = const [];

  /// Lo escrito en cada línea, por su id. Sin entrada, o vacío, la línea se queda igual.
  final textos = <String, String>{};

  /// Sube cuando el porcentaje rellena, para que los campos tomen el texto nuevo.
  int generacion = 0;

  bool get hayAlgo => desde != null || textos.values.any((t) => t.trim().isNotEmpty);

  /// ¿Admite un precio nuevo desde aquí?
  bool seEdita(PrecioDelCliente l) => l.hoy != null && l.programado == null && l.estaActiva;

  /// Deja de cobrar antes de que empiecen los precios nuevos.
  bool terminaAntes(PrecioDelCliente l) {
    final fin = l.hoy?.fin;
    final dia = desde;

    return fin != null && dia != null && dia.diasDesde(fin) > 0;
  }

  String _texto(PrecioDelCliente l) => (textos[l.lineaId] ?? '').trim();

  /// Se escribió algo que no es un precio.
  bool noSeEntiende(PrecioDelCliente l) =>
      seEdita(l) && _texto(l).isNotEmpty && menoresDeTexto(_texto(l)) == null;

  /// El precio nuevo, o nulo si la línea se queda igual. **Escribir el mismo precio de hoy es
  /// dejarla igual.**
  int? nuevo(PrecioDelCliente l) {
    if (!seEdita(l)) return null;

    final menores = menoresDeTexto(_texto(l));

    return menores == l.hoy!.menores ? null : menores;
  }

  List<PrecioDelCliente> get cambian => [
    for (final l in lineas)
      if (nuevo(l) != null) l,
  ];

  List<PrecioDelCliente> get programadas => [
    for (final l in lineas)
      if (l.estaActiva && l.programado != null) l,
  ];

  /// Las que dejan de cobrar antes de [desde]: ni cambian ni siguen.
  List<PrecioDelCliente> get terminan => [
    for (final l in lineas)
      if (l.estaActiva && l.programado == null && terminaAntes(l)) l,
  ];

  /// Las dadas de baja que todavía cobran: **van aparte**, como «Por cerrar» en la ficha.
  List<PrecioDelCliente> get porCerrar => [
    for (final l in lineas)
      if (!l.estaActiva) l,
  ];

  List<PrecioDelCliente> get quedanIgual => [
    for (final l in lineas)
      if (l.estaActiva && l.programado == null && nuevo(l) == null && !terminaAntes(l)) l,
  ];

  /// Qué impide seguir al resumen, en palabras.
  List<String> get falta => [
    for (final l in lineas)
      if (noSeEntiende(l)) 'El precio nuevo de «${_nombre(l)}» no se entiende: revísalo.',
    if (desde == null && cambian.isNotEmpty) 'Falta desde qué día cobran los precios nuevos.',
    if (desde case final dia?)
      for (final l in cambian)
        if (dia.diasDesde(l.hoy!.inicio) < 1)
          'El precio nuevo de «${_nombre(l)}» tiene que empezar después del actual, que cobra '
              'desde el ${fechaDeNegocioCorta(l.hoy!.inicio)}.'
        else if (terminaAntes(l))
          '«${_nombre(l)}» deja de cobrar el ${fechaDeNegocioCorta(l.hoy!.fin!)}, antes de los '
              'precios nuevos: deja su precio vacío o elige una fecha anterior.',
  ];

  bool get sePuedeSeguir => desde != null && cambian.isNotEmpty && falta.isEmpty;

  static String _nombre(PrecioDelCliente l) => '${l.nombreDelServicio} · ${l.linea}';

  /// **El porcentaje sólo rellena**: cada precio se puede cambiar después.
  void aplicarPorcentaje(double porcentaje) {
    for (final l in lineas) {
      if (!seEdita(l) || terminaAntes(l)) continue;

      textos[l.lineaId] = textoDeMenores((l.hoy!.menores * (1 + porcentaje / 100)).round());
    }

    generacion++;
  }

  /// «+5 %», «+3.57 %», «−2 %». Vacío cuando hoy cobra cero: no hay de qué sacar porcentaje.
  String enPorciento(PrecioDelCliente l) {
    final hoy = l.hoy?.menores ?? 0;
    final despues = nuevo(l);

    if (hoy == 0 || despues == null) return '';

    final cambio = (despues - hoy) * 100 / hoy;
    final cifra = cambio
        .abs()
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.?0+$'), '');

    return '${cambio < 0 ? '−' : '+'}$cifra %';
  }

  /// Lo que cobrará la línea al mes el día de los precios nuevos.
  int alMesDespues(PrecioDelCliente l) {
    final precio = _elDeEseDia(l);

    return precio == null ? 0 : precio.alMesCon(nuevo(l) ?? precio.menores);
  }

  /// La condición que rige el día de los precios nuevos, o hoy mientras no haya fecha.
  PrecioDeLinea? _elDeEseDia(PrecioDelCliente l) {
    final dia = desde;

    if (dia == null) return l.hoy;

    for (final p in [l.programado, l.hoy]) {
      if (p == null) continue;

      final empezo = dia.diasDesde(p.inicio) >= 0;
      final sigue = p.fin == null || dia.diasDesde(p.fin!) <= 0;

      if (empezo && sigue) return p;
    }

    return null;
  }

  /// Las monedas que cobra este cliente. Hoy siempre una, en MXN; nunca se suman entre sí.
  List<String> get monedas => {
    for (final l in lineas) (l.hoy ?? l.programado)!.moneda,
  }.toList();

  /// Las cuatro cuentas del resumen, por moneda. **Siempre cuadran:** lo programado es lo que
  /// cambia sin este aumento, incluida una línea que deja de cobrar antes.
  ///
  /// ⚠️ **Sólo las activas**, para que «Hoy» sea el mismo «Importe contratado» de la ficha: lo
  /// que una línea dada de baja todavía cobra se dice aparte, en [porCerrar].
  ({ImporteAlMes hoy, ImporteAlMes programado, ImporteAlMes aumento, ImporteAlMes despues})
  totales(String moneda) {
    var hoy = (sinIva: 0, conIva: 0);
    var aumento = (sinIva: 0, conIva: 0);
    var despues = (sinIva: 0, conIva: 0);

    ImporteAlMes suma(ImporteAlMes a, ImporteAlMes b, [int signo = 1]) =>
        (sinIva: a.sinIva + signo * b.sinIva, conIva: a.conIva + signo * b.conIva);

    for (final l in lineas) {
      if (!l.estaActiva || (l.hoy ?? l.programado)!.moneda != moneda) continue;

      final antes = importeConIva(l.hoy?.alMes ?? 0, l.hoy?.iva);
      final luego = importeConIva(alMesDespues(l), _elDeEseDia(l)?.iva);

      hoy = suma(hoy, antes);
      despues = suma(despues, luego);
      if (nuevo(l) != null) aumento = suma(suma(aumento, luego), antes, -1);
    }

    return (
      hoy: hoy,
      programado: suma(suma(despues, hoy, -1), aumento, -1),
      aumento: aumento,
      despues: despues,
    );
  }

  List<PrecioAumentado> aEnviar() => [
    for (final l in cambian)
      PrecioAumentado(
        servicioId: l.servicioId,
        lineaId: l.lineaId,
        menores: nuevo(l)!,
        modo: l.hoy!.modo,
        version: l.hoy!.version,
      ),
  ];
}

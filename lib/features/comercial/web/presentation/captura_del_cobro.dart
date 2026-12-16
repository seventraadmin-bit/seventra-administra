/// Lo que se va capturando de **cómo se cobra un servicio**, y qué le falta.
///
/// 🚫 **Nada se propone:** ni el día, ni la regla, ni el descuento. Lo único que no se
/// pregunta es lo que no tiene dos respuestas —un recibo no lleva método de pago, y el
/// complemento existe sólo con PPD—.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../datos/cobro_repositorio_http.dart';
import '../modelos/cobro.dart';

/// Cómo se arma la fecha de un paso **en la frase**. «Unos días después» son dos reglas del
/// servidor —hábiles y naturales— porque en la frase es una palabra de al lado.
enum FormaDeFecha {
  diaFijo('Un día fijo del mes'),
  nesimoDia('Un día de la semana del mes'),
  diasDespues('Unos días después'),
  siguienteDia('El siguiente día de la semana');

  const FormaDeFecha(this.nombre);

  final String nombre;

  bool get cuentaDesdeOtro => this == diasDespues || this == siguienteDia;
}

class EtapaEnCaptura {
  EtapaEnCaptura({this.sistema, this.nombre = ''});

  /// [pasoDeEmision], [pasoDePago], o nulo en un paso que puso la persona.
  final String? sistema;

  String nombre;

  FormaDeFecha? forma;
  MesDeLaRegla? mes;
  int? diaDelMes;
  int? ordinal;
  int? diaDeLaSemana;
  int? dias;
  bool? habiles;

  /// Desde qué paso se cuenta. **Es el paso y no su lugar**: al moverlos, la frase sigue
  /// diciendo lo mismo.
  EtapaEnCaptura? desde;
  bool desdeElCierre = false;

  bool get esFija => sistema != null;

  String get etiqueta => switch (sistema) {
    pasoDeEmision => 'Se emite',
    pasoDePago => 'Se espera el pago',
    _ => nombre.trim().isEmpty ? 'Paso sin nombre' : nombre.trim(),
  };

  String? loQueFalta() => !esFija && nombre.trim().isEmpty
      ? 'Ponle nombre a este paso.'
      : _faltaEnLaFecha();

  /// Si su fecha ya se puede calcular: él está completo **y también el paso desde el que
  /// cuenta**. [vistos] corta dos pasos que se señalen uno al otro.
  bool tieneFecha([Set<EtapaEnCaptura>? vistos]) {
    final camino = {...?vistos};

    if (!camino.add(this) || _faltaEnLaFecha() != null) return false;

    return !forma!.cuentaDesdeOtro || (desde?.tieneFecha(camino) ?? true);
  }

  String? _faltaEnLaFecha() {
    final rango = switch (forma) {
      null => 'Falta decir cuándo: «$etiqueta» no tiene fecha.',
      FormaDeFecha.diaFijo when diaDelMes == null => 'Falta el día del mes.',
      FormaDeFecha.diaFijo when diaDelMes! < 1 || diaDelMes! > 31 =>
        'El día del mes va del 1 al 31.',
      FormaDeFecha.nesimoDia when ordinal == null || diaDeLaSemana == null =>
        'Falta cuál día de la semana.',
      FormaDeFecha.diasDespues when dias == null || habiles == null =>
        'Faltan los días, y si son hábiles o naturales.',
      FormaDeFecha.diasDespues when habiles! && dias! < 1 =>
        'En días hábiles, el mínimo es 1.',
      FormaDeFecha.siguienteDia when diaDeLaSemana == null =>
        'Falta cuál día de la semana.',
      _ => null,
    };

    if (rango != null) return rango;
    if (forma!.cuentaDesdeOtro) {
      return desde == null && !desdeElCierre ? 'Falta después de qué.' : null;
    }

    return mes == null ? 'Falta de qué mes.' : null;
  }

  /// 🚫 Sólo viaja lo que su regla usa: el servidor rechaza lo que sobra, en vez de tirarlo
  /// sin avisar.
  Map<String, Object?> aJson(List<EtapaEnCaptura> todas) => {
    'systemKind': sistema,
    'name': esFija ? null : nombre.trim(),
    'ruleKind': switch (forma!) {
      FormaDeFecha.diaFijo => ReglaDeFecha.diaFijo,
      FormaDeFecha.nesimoDia => ReglaDeFecha.nesimoDia,
      FormaDeFecha.diasDespues =>
        habiles! ? ReglaDeFecha.diasHabiles : ReglaDeFecha.diasNaturales,
      FormaDeFecha.siguienteDia => ReglaDeFecha.siguienteDia,
    }.codigo,
    'monthRelative': forma!.cuentaDesdeOtro ? null : mes!.codigo,
    'dayOfMonth': forma == FormaDeFecha.diaFijo ? diaDelMes : null,
    'weekOrdinal': forma == FormaDeFecha.nesimoDia ? ordinal : null,
    'weekday': forma == FormaDeFecha.nesimoDia || forma == FormaDeFecha.siguienteDia
        ? diaDeLaSemana
        : null,
    'offsetDays': forma == FormaDeFecha.diasDespues ? dias : null,
    'reference': forma!.cuentaDesdeOtro && desde != null ? todas.indexOf(desde!) : null,
    'referencesPeriodClose': forma!.cuentaDesdeOtro && desdeElCierre,
  };
}

class CapturaDeCobro {
  CapturaDeCobro({this.desde})
    : etapas = [
        EtapaEnCaptura(sistema: pasoDeEmision),
        EtapaEnCaptura(sistema: pasoDePago),
      ];

  /// Con lo que ya tiene [v], para corregirla, para cambiarla desde otra fecha o para
  /// copiarla a otro servicio. [desde] no se arrastra: quien llama dice cuál.
  factory CapturaDeCobro.deVigencia(VigenciaDeCobro v, {required DiaDeNegocio? desde}) {
    final captura = CapturaDeCobro(desde: desde)
      ..documento = v.documento
      ..diaDeInicio = v.diaDeInicio
      ..agrupacion = v.agrupacion
      ..metodo = v.metodo
      ..razonSocialId = v.razonSocial?.id
      ..usoDeCfdi = v.factura?.uso?.codigo
      ..portalId = v.portal?.id
      ..cuentaId = v.cuenta?.id
      ..observaciones = v.observaciones
      ..correos = [...v.correos]
      ..descuentos = {for (final d in v.descuentos) d.tipo};

    for (final d in v.descuentos) {
      captura
        ..toleranciaMinutos = d.toleranciaMinutos ?? captura.toleranciaMinutos
        ..porDiaMenores = d.porDiaMenores ?? captura.porDiaMenores
        ..porHoraMenores = d.porHoraMenores ?? captura.porHoraMenores;
    }

    final etapas = [
      for (final e in v.etapas)
        EtapaEnCaptura(sistema: e.sistema, nombre: e.nombre ?? '')
          ..forma = switch (e.regla) {
            ReglaDeFecha.diaFijo => FormaDeFecha.diaFijo,
            ReglaDeFecha.nesimoDia => FormaDeFecha.nesimoDia,
            ReglaDeFecha.diasHabiles ||
            ReglaDeFecha.diasNaturales => FormaDeFecha.diasDespues,
            ReglaDeFecha.siguienteDia => FormaDeFecha.siguienteDia,
          }
          ..mes = e.mes
          ..diaDelMes = e.diaDelMes
          ..ordinal = e.ordinal
          ..diaDeLaSemana = e.diaDeLaSemana
          ..dias = e.dias
          ..habiles = switch (e.regla) {
            ReglaDeFecha.diasHabiles => true,
            ReglaDeFecha.diasNaturales => false,
            _ => null,
          }
          ..desdeElCierre = e.desdeElCierre,
    ];

    for (final (i, e) in v.etapas.indexed) {
      if (e.referencia case final de?) etapas[i].desde = etapas[de];
    }

    captura.etapas
      ..clear()
      ..addAll(etapas);

    return captura;
  }

  DocumentoDeCobro? documento;
  String? razonSocialId;
  String? usoDeCfdi;
  MetodoDePago? metodo;
  AgrupacionDeCobro? agrupacion;

  int? diaDeInicio;
  final List<EtapaEnCaptura> etapas;

  String? cuentaId;
  List<String> correos = [];

  /// **Nulo es «todavía no se dice»**; vacío es «nada, no se pactó descuento».
  Set<TipoDeDescuento>? descuentos;
  int? toleranciaMinutos;
  int? porDiaMenores;
  int? porHoraMenores;

  DiaDeNegocio? desde;
  String? portalId;
  String? observaciones;

  // =========================================================================
  // Lo que cambia junto
  // =========================================================================

  void elegirDocumento(DocumentoDeCobro elegido) {
    if (documento == elegido) return;

    documento = elegido;
    // UN RECIBO NO USA CLAVES DEL SAT; y al volver a factura se preguntan otra vez.
    metodo = elegido == DocumentoDeCobro.recibo ? MetodoDePago.noAplica : null;
    usoDeCfdi = null;
  }

  /// «Por día» y «Por hora» pueden pactarse juntos; «Nada» y «Un monto fijo» van solos.
  void pulsarDescuento(TipoDeDescuento? tipo) {
    final actuales = descuentos ?? const <TipoDeDescuento>{};

    if (tipo == null) {
      descuentos = {};
    } else if (tipo == TipoDeDescuento.montoFijo) {
      descuentos = {tipo};
    } else if (actuales.contains(tipo)) {
      final quedan = {...actuales}..remove(tipo);
      descuentos = quedan.isEmpty ? null : quedan;
    } else {
      descuentos = {...actuales, tipo}..remove(TipoDeDescuento.montoFijo);
    }
  }

  bool get pideTolerancia =>
      (descuentos?.contains(TipoDeDescuento.porHora) ?? false) ||
      ((descuentos?.contains(TipoDeDescuento.montoFijo) ?? false) &&
          porHoraMenores != null);

  void agregarPaso() {
    final pago = etapas.indexWhere((e) => e.sistema == pasoDePago);

    etapas.insert(pago, EtapaEnCaptura());
  }

  void quitarPaso(EtapaEnCaptura paso) {
    etapas.remove(paso);

    for (final e in etapas) {
      if (identical(e.desde, paso)) e.desde = null;
    }
  }

  void moverPaso(EtapaEnCaptura paso, int cuanto) {
    final lugar = etapas.indexOf(paso);
    final destino = lugar + cuanto;

    if (destino < 0 || destino >= etapas.length) return;

    etapas
      ..removeAt(lugar)
      ..insert(destino, paso);
  }

  bool tieneCorreo(String correo) =>
      correos.any((c) => c.toLowerCase() == correo.trim().toLowerCase());

  void ponerCorreo(String correo, {required bool puesto}) {
    final limpio = correo.trim();

    correos.removeWhere((c) => c.toLowerCase() == limpio.toLowerCase());
    if (puesto) correos.add(limpio);
  }

  static bool esCorreo(String texto) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(texto.trim());

  // =========================================================================
  // Qué falta
  // =========================================================================

  /// Por campo, **con el mismo nombre que usa el servidor** en sus rechazos: así un error
  /// suyo y uno de aquí se pintan en el mismo lugar. Un paso es `stage-N`.
  Map<String, String> loQueFalta() => {
    if (documento == null) 'documentType': 'Elige si se emite factura o recibo.',
    if (documento == DocumentoDeCobro.factura && razonSocialId == null)
      'fiscalEntityId': 'Elige la razón social.',
    if (documento == DocumentoDeCobro.factura && usoDeCfdi == null)
      'cfdiUse': 'Elige el uso de CFDI.',
    if (documento != null && metodo == null) 'paymentMethod': 'Elige el método de pago.',
    if (agrupacion == null) 'grouping': 'Elige con qué se junta.',
    if (diaDeInicio == null)
      'periodStartDay': 'Falta el día en que empieza el periodo.'
    else if (diaDeInicio! < 1 || diaDeInicio! > 31)
      'periodStartDay': 'El día en que empieza el periodo va del 1 al 31.',
    for (final (i, e) in etapas.indexed)
      if (e.loQueFalta() case final falta?) claveDelPaso(i): falta,
    if (_faltaEnElDescuento() case final falta?) 'discounts': falta,
    if (desde == null) 'startsOn': 'Falta la fecha desde la que se cobra así.',
  };

  static String claveDelPaso(int lugar) => 'stage-$lugar';

  String? _faltaEnElDescuento() {
    final elegidos = descuentos;

    if (elegidos == null) {
      return 'Elige qué se descuenta. Si no se pactó nada, elige «Nada».';
    }
    if (elegidos.contains(TipoDeDescuento.montoFijo) &&
        porDiaMenores == null &&
        porHoraMenores == null) {
      return 'Falta el monto que se descuenta, por día o por hora.';
    }
    if (!pideTolerancia) return null;

    return switch (toleranciaMinutos) {
      null => 'Falta la tolerancia en minutos. Si no hay, pon cero.',
      < 0 || > 1440 => 'La tolerancia va de 0 a 1,440 minutos.',
      _ => null,
    };
  }

  // =========================================================================
  // Mandar
  // =========================================================================

  /// Los pasos para pedir **el ejemplo del formulario** aunque todavía falten unos. El que no
  /// tiene fecha viaja como «el mismo día» y quien lo pinta no lo enseña —lo dice
  /// [EtapaEnCaptura.tieneFecha]—: así se ve un renglón antes de llenar el otro.
  List<Map<String, Object?>> etapasDeEjemplo() {
    final emision = etapas.indexWhere((e) => e.sistema == pasoDeEmision);

    return [
      for (final (i, e) in etapas.indexed)
        {
          if (e.tieneFecha())
            ...e.aJson(etapas)
          else ...{
            'systemKind': e.sistema,
            'ruleKind': ReglaDeFecha.diasNaturales.codigo,
            'monthRelative': null,
            'dayOfMonth': null,
            'weekOrdinal': null,
            'weekday': null,
            'offsetDays': 0,
            'reference': e.sistema == pasoDePago ? emision : null,
            'referencesPeriodClose': e.sistema != pasoDePago,
          },
          'name': e.esFija ? null : 'Paso ${i + 1}',
        },
    ];
  }

  CobroEnviado aEnviar() {
    final fijo = descuentos!.contains(TipoDeDescuento.montoFijo);
    final texto = observaciones?.trim() ?? '';

    return CobroEnviado(
      desde: desde!,
      documento: documento!,
      diaDeInicio: diaDeInicio!,
      agrupacion: agrupacion!,
      metodo: metodo!,
      razonSocialId: razonSocialId,
      usoDeCfdi: usoDeCfdi,
      portalId: portalId,
      cuentaId: cuentaId,
      observaciones: texto.isEmpty ? null : texto,
      correos: [...correos],
      etapas: [for (final e in etapas) e.aJson(etapas)],
      descuentos: [
        for (final tipo in TipoDeDescuento.values)
          if (descuentos!.contains(tipo))
            DescuentoDeCobro(
              tipo: tipo,
              toleranciaMinutos:
                  tipo == TipoDeDescuento.porHora || (fijo && porHoraMenores != null)
                  ? toleranciaMinutos
                  : null,
              porDiaMenores: fijo ? porDiaMenores : null,
              porHoraMenores: fijo ? porHoraMenores : null,
            ),
      ],
    );
  }

  /// Una copia que se puede mover sin tocar ésta, para «Igual que…».
  CapturaDeCobro copia({required DiaDeNegocio? desde}) {
    final otra = CapturaDeCobro(desde: desde)
      ..documento = documento
      ..razonSocialId = razonSocialId
      ..usoDeCfdi = usoDeCfdi
      ..metodo = metodo
      ..agrupacion = agrupacion
      ..diaDeInicio = diaDeInicio
      ..cuentaId = cuentaId
      ..correos = [...correos]
      ..descuentos = descuentos == null ? null : {...descuentos!}
      ..toleranciaMinutos = toleranciaMinutos
      ..porDiaMenores = porDiaMenores
      ..porHoraMenores = porHoraMenores
      ..portalId = portalId
      ..observaciones = observaciones;

    final copias = [
      for (final e in etapas)
        EtapaEnCaptura(sistema: e.sistema, nombre: e.nombre)
          ..forma = e.forma
          ..mes = e.mes
          ..diaDelMes = e.diaDelMes
          ..ordinal = e.ordinal
          ..diaDeLaSemana = e.diaDeLaSemana
          ..dias = e.dias
          ..habiles = e.habiles
          ..desdeElCierre = e.desdeElCierre,
    ];

    for (final (i, e) in etapas.indexed) {
      if (e.desde case final de?) copias[i].desde = copias[etapas.indexOf(de)];
    }

    otra.etapas
      ..clear()
      ..addAll(copias);

    return otra;
  }

  /// Cómo está todo, para saber si hay algo sin guardar.
  String get huella => [
    documento,
    razonSocialId,
    usoDeCfdi,
    metodo,
    agrupacion,
    diaDeInicio,
    cuentaId,
    correos.join(','),
    descuentos?.map((d) => d.codigo).join(','),
    toleranciaMinutos,
    porDiaMenores,
    porHoraMenores,
    desde,
    portalId,
    observaciones?.trim() ?? '',
    for (final e in etapas)
      [
        e.sistema,
        e.nombre.trim(),
        e.forma,
        e.mes,
        e.diaDelMes,
        e.ordinal,
        e.diaDeLaSemana,
        e.dias,
        e.habiles,
        e.desde == null ? null : etapas.indexOf(e.desde!),
        e.desdeElCierre,
      ].join('/'),
  ].join('|');
}

/// Un cobro ya completo y revisado, **con las palabras que devolvió el servidor**. Es lo
/// que guarda un servicio que todavía no existe.
class CobroListo {
  const CobroListo({required this.captura, required this.resumen});

  final CapturaDeCobro captura;
  final String resumen;

  /// El mismo cobro para otro servicio, desde su propio primer día. Las observaciones no se
  /// copian: hablan del otro.
  CobroListo para(DiaDeNegocio desde) => CobroListo(
    captura: captura.copia(desde: desde)..observaciones = null,
    resumen: resumen,
  );
}

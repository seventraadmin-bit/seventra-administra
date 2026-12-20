part of 'dialogos_de_activo.dart';

// ===========================================================================
// 9B · Registrar un gasto, el kilometraje, los vencimientos y cada cuánto toca servicio
// ===========================================================================
//
// La imagen p9a-7 es la referencia del gasto: a la izquierda, sobre el azul, cómo va el activo
// (último kilometraje, lo gastado en el año, el último servicio y cuándo quedaría el siguiente);
// a la derecha, lo que se captura. **Cada gasto es un egreso en Finanzas**.

Future<DetalleDeActivo?> mostrarGastoDeActivo(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
  GastoDeActivo? corrige,
  SelectorDeArchivo? elegir,
  ClaseDeGasto? clase,
}) => mostrarCuadro(context, _Gasto(donde: donde, activo: activo, corrige: corrige, elegir: elegir, clase: clase));

Future<DetalleDeActivo?> mostrarLecturaDeActivo(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
}) => mostrarCuadro(context, _Lectura(donde: donde, activo: activo));

Future<DetalleDeActivo?> mostrarVencimientoDeActivo(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
  VencimientoDeActivo? renueva,
  String? nombre,
}) => mostrarCuadro(context, _Vencimiento(donde: donde, activo: activo, renueva: renueva, nombre: nombre));

Future<DetalleDeActivo?> mostrarPlanDeServicio(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
}) => mostrarCuadro(context, _Plan(donde: donde, activo: activo));

/// Cancelar un gasto, una lectura o un vencimiento: siempre con su motivo, y nada se borra.
Future<DetalleDeActivo?> mostrarCancelacionDeActivo(
  BuildContext context, {
  required DondeActivo donde,
  required DetalleDeActivo activo,
  required String llave,
  required String titulo,
  required String queEs,
  required String detalle,
  required List<(String, String)> loQuePasa,
  required Future<Result<DetalleDeActivo>> Function(String motivo) hacer,
}) => mostrarCuadro(
  context,
  _Cancelar(
    donde: donde,
    activo: activo,
    llave: llave,
    titulo: titulo,
    queEs: queEs,
    detalle: detalle,
    loQuePasa: loQuePasa,
    hacer: hacer,
  ),
);

/// El mismo día, [n] meses después (el 31 queda en el último del mes).
DiaDeNegocio masMeses(DiaDeNegocio d, int n) {
  final total = d.mes - 1 + n;
  final anio = d.anio + total ~/ 12;
  final mes = total % 12 + 1;
  final ultimo = DateTime.utc(anio, mes + 1, 0).day;

  return DiaDeNegocio(anio, mes, d.dia > ultimo ? ultimo : d.dia);
}

int? _enteroDe(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), ''));

final _soloNumeros = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)];

// ===========================================================================
// El gasto
// ===========================================================================

/// Cómo se pagó un gasto. Con tarjeta se carga a la tarjeta; lo demás sale de una cuenta.
enum _FormaDelGasto {
  transferencia('transferencia', 'Transferencia'),
  efectivo('efectivo', 'Efectivo'),
  tarjeta('tarjeta', 'Tarjeta');

  const _FormaDelGasto(this.codigo, this.nombre);

  final String codigo;
  final String nombre;

  static _FormaDelGasto de(GastoDeActivo g) => g.conTarjeta
      ? tarjeta
      : values.firstWhere((f) => f.codigo == g.forma, orElse: () => transferencia);
}

class _Gasto extends StatefulWidget {
  const _Gasto({required this.donde, required this.activo, this.corrige, this.elegir, this.clase});

  final DondeActivo donde;
  final DetalleDeActivo activo;
  final GastoDeActivo? corrige;
  final SelectorDeArchivo? elegir;

  /// Ya elegida: «Registrar servicio» desde «Por atender».
  final ClaseDeGasto? clase;

  @override
  State<_Gasto> createState() => _GastoState();
}

class _GastoState extends State<_Gasto>
    with DeclaraSuTrabajoSinGuardar<_Gasto>, CuadroQueGuarda<_Gasto>, _CuadroDeActivo<_Gasto> {
  DetalleDeActivo get _a => widget.activo;
  GastoDeActivo? get _antes => widget.corrige;
  bool get _corrige => _antes != null;

  final _hoy = DiaDeNegocio.hoy();
  late ClaseDeGasto? _clase = _antes?.clase ?? widget.clase ?? _a.linea?.plan.gasto;

  /// 9C: a una línea se le propone su paquete o su renta.
  late final _importe = TextEditingController(
    text: switch ((_antes, _a.linea)) {
      (final g?, _) => (g.importeMenores / 100).toStringAsFixed(2),
      (null, final l?) => switch (l.esPrepago ? l.paqueteMenores : l.rentaMenores) {
        final m? => (m / 100).toStringAsFixed(2),
        null => '',
      },
      _ => '',
    },
  );
  late DiaDeNegocio? _dia = _antes?.dia ?? _hoy;
  final _lectura = TextEditingController();
  late final _proveedor = TextEditingController(text: _antes?.proveedor ?? '');
  late final _nota = TextEditingController(text: _antes?.nota ?? '');
  final _motivo = TextEditingController();
  late _FormaDelGasto _forma = switch (_antes) {
    final g? => _FormaDelGasto.de(g),
    null => _FormaDelGasto.transferencia,
  };
  late String? _deDondeId = _antes?.tarjetaId ?? _antes?.cuentaId;
  DeDondeSePaga? _opciones;
  Failure? _falloDeOpciones;
  ArchivoElegido? _factura;

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'gasto';

  @override
  Set<String> get camposConLugar => const {
    'kind',
    'amountMinor',
    'occurredOn',
    'accountId',
    'cardId',
    'form',
    'supplier',
    'payee',
    'note',
    'notes',
    'reading',
    'reason',
  };

  @override
  String get queSePierde => _corrige ? 'la corrección del gasto ${_antes!.folio}' : 'el gasto de ${_a.folio}';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo &&
      (_corrige
          ? _motivo.text.trim().isNotEmpty || _clase != _antes!.clase || _menores != _antes!.importeMenores
          : _clase != widget.clase || [_importe, _lectura, _proveedor, _nota].any((c) => c.text.trim().isNotEmpty));

  @override
  void initState() {
    super.initState();
    _leerOpciones();
  }

  Future<void> _leerOpciones() async {
    setState(() => _falloDeOpciones = null);

    final leidas = await donde.repositorio.deDondeSePaga(donde.empresaId);

    if (!mounted) return;

    setState(() => leidas.when(ok: (o) => _opciones = o, failure: (f) => _falloDeOpciones = f));
  }

  @override
  void dispose() {
    for (final c in [_importe, _lectura, _proveedor, _nota, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _menores => menoresDeTexto(_importe.text) ?? 0;

  ClaseDeLectura? get _claseDeLectura => _corrige ? null : _a.claseDeLectura;

  Lectura? get _ultima => switch (_a.claseDeLectura) {
    final c? => _a.servicio.ultimaDe(c),
    null => null,
  };

  bool get _conTarjeta => _forma == _FormaDelGasto.tarjeta;

  /// Lo que ya salía de esa cuenta o tarjeta con este gasto: al corregir no se cuenta dos veces.
  int _yaSalia(String id) => switch (_antes) {
    final g? when g.vigente && (g.tarjetaId ?? g.cuentaId) == id => g.importeMenores,
    _ => 0,
  };

  List<RisegSelectItem<String>> get _dondePuedeSalir {
    final o = _opciones;
    final items = [
      if (_conTarjeta)
        for (final t in o?.tarjetas ?? const <TarjetaParaPagar>[])
          RisegSelectItem(
            value: t.id,
            label: '${t.etiqueta} · le quedan ${importeEnPantalla(t.disponibleMenores + _yaSalia(t.id), t.moneda)}',
          )
      else
        for (final c in o?.cuentas ?? const <CuentaFinanciera>[])
          RisegSelectItem(
            value: c.id!,
            label: '${c.nombre} · le quedan ${importeEnPantalla(c.saldoMenores + _yaSalia(c.id!), c.moneda)}',
          ),
    ];

    return [
      ...items,
      if (_antes case final g? when (g.tarjetaId ?? g.cuentaId) == _deDondeId && !items.any((i) => i.value == _deDondeId))
        RisegSelectItem(value: _deDondeId!, label: g.cuenta ?? 'La que tenía'),
    ];
  }

  String? get _nombreDeDonde => _conTarjeta
      ? _opciones?.tarjetas.where((t) => t.id == _deDondeId).firstOrNull?.etiqueta
      : _opciones?.cuentas.where((c) => c.id == _deDondeId).firstOrNull?.nombre;

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};

    if (_clase == null) f['kind'] = 'Elige qué fue.';
    if (_importe.text.trim().isEmpty || _menores <= 0) f['amountMinor'] = 'Escribe cuánto fue.';
    switch (_dia) {
      case null:
        f['occurredOn'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['occurredOn'] = 'Esa fecha todavía no llega.';
    }

    final llaveDeDonde = _conTarjeta ? 'cardId' : 'accountId';
    if (_deDondeId == null) {
      f[llaveDeDonde] = switch ((_conTarjeta, _opciones)) {
        (true, final o?) when o.tarjetas.isEmpty => 'No hay tarjetas que puedas elegir: da de alta una en Finanzas.',
        (false, final o?) when o.cuentas.isEmpty => 'No hay cuentas que puedas elegir: da de alta una en Finanzas.',
        (true, _) => 'Elige a qué tarjeta se carga.',
        _ => 'Elige de qué cuenta sale.',
      };
    } else if (_menores > 0) {
      // Como en Finanzas: si no alcanza, dice cuánto falta y no se registra.
      final (nombre, hay, moneda) = _conTarjeta
          ? switch (_opciones?.tarjetas.where((t) => t.id == _deDondeId).firstOrNull) {
              final t? => (t.nombre, t.disponibleMenores + _yaSalia(t.id), t.moneda),
              null => (null, 0, 'MXN'),
            }
          : switch (_opciones?.cuentas.where((c) => c.id == _deDondeId).firstOrNull) {
              final c? => (c.nombre, c.saldoMenores + _yaSalia(c.id!), c.moneda),
              null => (null, 0, 'MXN'),
            };
      if (nombre != null && _menores > hay) {
        f['amountMinor'] =
            '$nombre ${_conTarjeta ? 'tiene disponible' : 'tiene'} ${importeEnPantalla(hay, moneda)} y necesitas '
            '${importeEnPantalla(_menores, moneda)}: faltan ${importeEnPantalla(_menores - hay, moneda)}.';
      }
    }

    if (_claseDeLectura != null && _lectura.text.trim().isNotEmpty) {
      final valor = _enteroDe(_lectura);
      final ultima = _ultima;
      if (valor == null) {
        f['reading'] = 'Escribe sólo el número.';
      } else if (ultima != null && _dia != null && _dia!.diasDesde(ultima.dia) >= 0 && valor < ultima.valor) {
        f['reading'] = 'No puede ser menos que el último: ${ultima.enTexto} del ${diaDeActivo(ultima.dia)}.';
      }
    }

    if (_corrige && _motivo.text.trim().isEmpty) f['reason'] = 'Escribe por qué.';

    return f;
  }

  @override
  bool get listo => faltas.isEmpty;

  GastoPorGuardar get _porGuardar => GastoPorGuardar(
    clase: _clase!,
    importeMenores: _menores,
    dia: _dia!,
    forma: _forma.codigo,
    cuentaId: _conTarjeta ? null : _deDondeId,
    tarjetaId: _conTarjeta ? _deDondeId : null,
    proveedor: _proveedor.text,
    nota: _nota.text,
    lectura: _claseDeLectura == null ? null : _enteroDe(_lectura),
  );

  @override
  Future<void> mandar() async {
    final r = switch (_antes) {
      final g? => await donde.repositorio.corregirGasto(
        donde.empresaId,
        _a.id,
        g.id,
        _porGuardar,
        version: _a.version,
        motivo: _motivo.text,
      ),
      null => await donde.repositorio.registrarGasto(donde.empresaId, _a.id, _porGuardar, version: _a.version),
    };

    if (!mounted) return;

    await r.when(
      ok: (hecho) async {
        // LA FACTURA SE SUBE DESPUÉS: es el comprobante del egreso, y el egreso ya existe.
        final factura = _factura;
        final nuevo = hecho.gastos.where((g) => !_a.gastos.any((x) => x.id == g.id)).firstOrNull;
        if (factura != null && nuevo != null) {
          final subida = await donde.repositorio.subirFactura(donde.empresaId, _a.id, nuevo.id, factura);
          if (!mounted) return;

          return subida.when(
            ok: cerrarCon,
            failure: (f) {
              RisegFeedback.showError(
                context,
                'El gasto quedó, pero la factura no se pudo subir: súbela desde el gasto. ${MensajesHumanos.deMutacion(f)}',
              );
              cerrarCon(hecho);
            },
          );
        }

        cerrarCon(hecho);
      },
      failure: (f) async => rechazar(f),
    );
  }

  Future<void> _elegirFactura() async {
    final elegir = widget.elegir;
    if (elegir == null) return;

    final archivo = await elegir(const ['pdf', 'png', 'jpg', 'jpeg']);
    if (archivo != null && mounted) setState(() => _factura = archivo);
  }

  /// «Próximo servicio quedaría…»: con lo que se captura si es un servicio; si no, el que ya tiene.
  VidrioDelAzul? get _proximo {
    final plan = _a.servicio.plan;
    if (!plan.lleva) return null;

    if (_clase == ClaseDeGasto.servicio && !_corrige) {
      final base = _enteroDe(_lectura) ?? _ultima?.valor;
      final partes = [
        if ((plan.cadaKm ?? plan.cadaHoras, base) case (final cada?, final b?))
          '${numeroConComas(b + cada)} ${plan.cadaKm != null ? 'km' : 'h'}',
        if ((plan.cadaMeses, _dia) case (final m?, final d?)) 'el ${diaDeActivo(masMeses(d, m))}',
      ];
      if (partes.isNotEmpty) {
        return VidrioDelAzul(
          titulo: 'Próximo servicio quedaría',
          valor: partes.first,
          nota: [...partes.skip(1), 'lo que llegue primero'].join(' · '),
        );
      }
    }

    return switch (_a.servicio.proximo) {
      final p? => VidrioDelAzul(
        titulo: p.vencido ? 'El servicio ya se pasó' : 'Próximo servicio',
        valor: p.enTexto(diaDeActivo),
        nota: p.loQueFalta,
      ),
      null => VidrioDelAzul(titulo: 'Servicio', valor: plan.enTexto, nota: 'todavía sin ninguno registrado'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = _a.servicio;
    final ultima = _ultima;
    final proximo = _proximo;
    final nombre = _nombreDeDonde;

    return cuadroDeDosLados(
      titulo: _corrige ? 'Corregir el gasto ${_antes!.folio}' : '¿Qué se gastó?',
      boton: _corrige ? 'Guardar la corrección' : 'Registrar gasto',
      alAzul: [
        ...encabezadoDelAzul(
          Icons.receipt_long_outlined,
          _corrige ? 'Corregir gasto' : 'Registrar gasto',
          _a.nombre,
          [_a.folio, _a.tipo.nombre, if (_a.placas case final p?) p].join(' · '),
        ),
        if (ultima != null)
          RenglonDelAzul(
            ultima.clase == ClaseDeLectura.km ? 'Último kilometraje' : 'Últimas horas',
            ultima.enTexto,
            debajo: diaDeActivo(ultima.dia),
          ),
        RenglonDelAzul('Gastado en ${s.anio == 0 ? _hoy.anio : s.anio}', importeEnPantalla(s.gastadoMenores)),
        if (s.proximo?.ultimoDia case final d?) RenglonDelAzul('Último servicio', diaDeActivo(d)),
        const SizedBox(height: AppSpacing.md),
        if (proximo != null) proximo,
      ],
      cuerpo: [
        etiqueta('Qué fue'),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final c in {..._a.clasesDeGasto, if (_antes case final g?) g.clase})
              Pastilla(
                key: Key('gasto-clase-${c.codigo}'),
                texto: c.nombre,
                elegida: c == _clase,
                azul: true,
                alPulsar: () => cambia(['kind'], () => _clase = c),
              ),
          ],
        ),
        error(falta('kind')),
        EnFila([
          CampoDeImporte(
            key: const Key('gasto-importe'),
            etiqueta: 'Cuánto *',
            campo: _importe,
            falta: falta('amountMinor'),
            alCambiar: () => cambia(['amountMinor']),
          ),
          CampoDeFecha(
            key: const Key('gasto-dia'),
            etiqueta: 'Fecha',
            dia: _dia,
            falta: falta('occurredOn'),
            alElegir: (d) => cambia(['occurredOn', 'reading'], () => _dia = d),
          ),
        ]),
        EnFila([
          if (_claseDeLectura case final c?)
            RisegTextField(
              key: const Key('gasto-lectura'),
              label: c == ClaseDeLectura.km ? 'Kilometraje al momento' : 'Horas al momento',
              controller: _lectura,
              keyboardType: TextInputType.number,
              inputFormatters: _soloNumeros,
              hint: ultima == null ? null : 'el último: ${ultima.enTexto}',
              errorText: falta('reading'),
              onChanged: (_) => cambia(['reading']),
            ),
          RisegTextField(
            key: const Key('gasto-proveedor'),
            label: 'Taller o proveedor',
            controller: _proveedor,
            errorText: falta('supplier') ?? delServidor['payee'],
            inputFormatters: _hasta(160),
            onChanged: (_) => cambia(['supplier', 'payee']),
          ),
        ]),
        etiqueta('Cómo se pagó'),
        Align(
          alignment: Alignment.centerLeft,
          child: Segmentos(
            children: [
              for (final f in _FormaDelGasto.values)
                Segmento(
                  key: Key('gasto-forma-${f.codigo}'),
                  texto: f.nombre,
                  marcado: f == _forma,
                  alPulsar: () => cambia(['form', 'accountId', 'cardId'], () {
                    if ((f == _FormaDelGasto.tarjeta) != _conTarjeta) _deDondeId = null;
                    _forma = f;
                  }),
                ),
            ],
          ),
        ),
        error(falta('form')),
        RisegSelect<String>(
          key: const Key('gasto-de-donde'),
          label: _conTarjeta ? 'Se carga a la tarjeta *' : 'Sale de la cuenta *',
          value: _deDondeId,
          hint: _opciones == null ? 'Leyendo…' : (_conTarjeta ? 'Elige la tarjeta' : 'Elige la cuenta'),
          errorText: falta(_conTarjeta ? 'cardId' : 'accountId'),
          enabled: _opciones != null,
          items: _dondePuedeSalir,
          onChanged: (v) => cambia(['accountId', 'cardId', 'amountMinor'], () => _deDondeId = v),
        ),
        avisoDeLectura(_falloDeOpciones, _leerOpciones),
        RisegTextField(
          key: const Key('gasto-nota'),
          label: 'Qué se le hizo (opcional)',
          controller: _nota,
          maxLines: 2,
          errorText: falta('note') ?? delServidor['notes'],
          inputFormatters: _hasta(500),
          onChanged: (_) => cambia(['note', 'notes']),
        ),
        if (!_corrige && widget.elegir != null)
          Row(
            spacing: AppSpacing.sm,
            children: [
              Icon(Icons.attach_file, size: 18, color: context.colors.textMuted),
              Expanded(
                child: Text(
                  _factura?.nombre ?? 'Factura (opcional): PDF o imagen',
                  style: AppTypography.body.copyWith(color: _factura == null ? context.colors.textMuted : null),
                ),
              ),
              TextButton(
                key: const Key('gasto-factura'),
                onPressed: guardando ? null : _elegirFactura,
                child: Text(_factura == null ? 'Elegir' : 'Cambiar'),
              ),
            ],
          ),
        if (_corrige) campoDelMotivo('Por qué se corrige', _motivo),
        AvisoVerde(
          titulo: 'Es un egreso en Finanzas',
          detalle: _corrige
              ? 'Se corrige el mismo ${_antes!.folio}. Si cambias de cuenta, el dinero regresa a la anterior.'
              : 'Sale como EGR-… ${nombre == null ? 'de la cuenta que elijas' : 'de $nombre'}. Si se cancela aquí, '
                    'se cancela allá y el dinero regresa a la ${_conTarjeta ? 'tarjeta' : 'cuenta'}.',
        ),
      ],
    );
  }
}

// ===========================================================================
// El kilometraje (o las horas)
// ===========================================================================

class _Lectura extends StatefulWidget {
  const _Lectura({required this.donde, required this.activo});

  final DondeActivo donde;
  final DetalleDeActivo activo;

  @override
  State<_Lectura> createState() => _LecturaState();
}

class _LecturaState extends State<_Lectura>
    with DeclaraSuTrabajoSinGuardar<_Lectura>, CuadroQueGuarda<_Lectura>, _CuadroDeActivo<_Lectura> {
  DetalleDeActivo get _a => widget.activo;
  ClaseDeLectura get _clase => _a.claseDeLectura ?? ClaseDeLectura.km;
  Lectura? get _ultima => _a.servicio.ultimaDe(_clase);

  final _hoy = DiaDeNegocio.hoy();
  final _valor = TextEditingController();
  final _nota = TextEditingController();
  late DiaDeNegocio? _dia = _hoy;

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'lectura';

  @override
  Set<String> get camposConLugar => const {'value', 'on', 'note', 'kind'};

  @override
  String get queSePierde => 'el ${_clase.nombre.toLowerCase()} de ${_a.folio}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && [_valor, _nota].any((c) => c.text.trim().isNotEmpty);

  @override
  void dispose() {
    _valor.dispose();
    _nota.dispose();
    super.dispose();
  }

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};
    final valor = _enteroDe(_valor);
    final ultima = _ultima;

    if (valor == null) {
      f['value'] = _clase == ClaseDeLectura.km ? 'Escribe los kilómetros.' : 'Escribe las horas.';
    } else if (ultima != null && _dia != null && _dia!.diasDesde(ultima.dia) >= 0 && valor < ultima.valor) {
      f['value'] = 'No puede ser menos que el último: ${ultima.enTexto} del ${diaDeActivo(ultima.dia)}.';
    }
    switch (_dia) {
      case null:
        f['on'] = 'Elige la fecha.';
      case final d when d.diasDesde(_hoy) > 0:
        f['on'] = 'Esa fecha todavía no llega.';
    }

    return f;
  }

  @override
  bool get listo => faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final r = await donde.repositorio.capturarLectura(
      donde.empresaId,
      _a.id,
      clase: _clase,
      valor: _enteroDe(_valor)!,
      dia: _dia!,
      nota: _nota.text,
      version: _a.version,
    );

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final ultima = _ultima;
    final km = _clase == ClaseDeLectura.km;
    final valor = _enteroDe(_valor);

    return cuadroDeDosLados(
      titulo: km ? '¿Cuántos kilómetros marca?' : '¿Cuántas horas marca?',
      boton: 'Guardar',
      alAzul: [
        ...encabezadoDelAzul(km ? Icons.speed : Icons.timer_outlined, _clase.nombre, _a.nombre, '${_a.folio} · ${_a.tipo.nombre}'),
        if (ultima != null)
          RenglonDelAzul('El último', ultima.enTexto, debajo: '${diaDeActivo(ultima.dia)} · ${ultima.quien}')
        else
          const RenglonDelAzul('El último', '—', debajo: 'todavía no se captura ninguno'),
        if (_a.servicio.proximo case final p?)
          RenglonDelAzul('Próximo servicio', p.corto(diaDeActivo), debajo: p.loQueFalta),
        const SizedBox(height: AppSpacing.md),
        if ((valor, ultima) case (final v?, final u?) when v >= u.valor)
          VidrioDelAzul(titulo: 'Recorrió desde el último', valor: '${numeroConComas(v - u.valor)} ${_clase.unidad}', nota: 'sólo se agrega · nunca se cambia')
        else
          const VidrioDelAzul(titulo: 'Sólo se agrega', valor: 'Nunca baja', nota: 'si se capturó mal, se cancela con su motivo'),
      ],
      cuerpo: [
        EnFila([
          RisegTextField(
            key: const Key('lectura-valor'),
            label: km ? 'Kilometraje *' : 'Horas de uso *',
            controller: _valor,
            keyboardType: TextInputType.number,
            inputFormatters: _soloNumeros,
            hint: ultima == null ? null : 'el último: ${ultima.enTexto}',
            errorText: falta('value'),
            onChanged: (_) => cambia(['value']),
          ),
          CampoDeFecha(
            key: const Key('lectura-dia'),
            etiqueta: 'Fecha',
            dia: _dia,
            falta: falta('on'),
            alElegir: (d) => cambia(['on', 'value'], () => _dia = d),
          ),
        ]),
        RisegTextField(
          key: const Key('lectura-nota'),
          label: 'Nota (opcional)',
          controller: _nota,
          maxLines: 2,
          errorText: falta('note'),
          inputFormatters: _hasta(500),
          onChanged: (_) => cambia(['note']),
        ),
        ayuda(
          'Para cargar gasolina o un servicio usa «Registrar gasto»: ahí se captura también el kilometraje.',
          icono: Icons.info_outline,
        ),
      ],
    );
  }
}

// ===========================================================================
// Un vencimiento: agregar o renovar
// ===========================================================================

class _Vencimiento extends StatefulWidget {
  const _Vencimiento({required this.donde, required this.activo, this.renueva, this.nombre});

  final DondeActivo donde;
  final DetalleDeActivo activo;
  final VencimientoDeActivo? renueva;

  /// Uno de los sugeridos, ya elegido.
  final String? nombre;

  @override
  State<_Vencimiento> createState() => _VencimientoState();
}

class _VencimientoState extends State<_Vencimiento>
    with DeclaraSuTrabajoSinGuardar<_Vencimiento>, CuadroQueGuarda<_Vencimiento>, _CuadroDeActivo<_Vencimiento> {
  DetalleDeActivo get _a => widget.activo;
  VencimientoDeActivo? get _renueva => widget.renueva;

  final _hoy = DiaDeNegocio.hoy();
  late final _nombre = TextEditingController(text: _renueva?.nombre ?? widget.nombre ?? '');
  final _nota = TextEditingController();
  DiaDeNegocio? _vence;

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'vencimiento';

  @override
  Set<String> get camposConLugar => const {'name', 'dueOn', 'note'};

  @override
  String get queSePierde => _renueva == null ? 'el vencimiento de ${_a.folio}' : 'la renovación de ${_renueva!.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_vence != null || _nota.text.trim().isNotEmpty);

  @override
  void dispose() {
    _nombre.dispose();
    _nota.dispose();
    super.dispose();
  }

  /// Los sugeridos de su tipo que todavía no tiene vigentes.
  List<String> get _sugeridos {
    final tiene = {for (final v in _a.vencimientosVigentes) v.nombre.trim().toLowerCase()};

    return [for (final s in _a.tipo.sugeridos) if (!tiene.contains(s.trim().toLowerCase())) s];
  }

  @override
  Map<String, String> get faltas {
    final f = <String, String>{};
    final nombre = _nombre.text.trim().toLowerCase();

    if (_renueva == null) {
      if (nombre.isEmpty) {
        f['name'] = 'Escribe qué vence.';
      } else if (_a.vencimientosVigentes.any((v) => v.nombre.trim().toLowerCase() == nombre)) {
        f['name'] = 'Ya tiene «${_nombre.text.trim()}» vigente: renuévalo.';
      }
    }
    switch ((_vence, _renueva)) {
      case (null, _):
        f['dueOn'] = 'Elige cuándo vence.';
      case (final v?, final r?) when v.diasDesde(r.vence) <= 0:
        f['dueOn'] = 'Va después del ${diaDeActivo(r.vence)}, que es cuando vencía.';
      default:
    }

    return f;
  }

  @override
  bool get listo => faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final r = switch (_renueva) {
      final v? => await donde.repositorio.renovarVencimiento(
        donde.empresaId,
        _a.id,
        v.id,
        vence: _vence!,
        nota: _nota.text,
        version: _a.version,
      ),
      null => await donde.repositorio.agregarVencimiento(
        donde.empresaId,
        _a.id,
        nombre: _nombre.text,
        vence: _vence!,
        nota: _nota.text,
        version: _a.version,
      ),
    };

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) {
    final r = _renueva;
    final sugeridos = _sugeridos;
    final dias = _vence?.diasDesde(_hoy);

    return cuadroDeDosLados(
      titulo: r == null ? '¿Qué vence?' : 'Renovar ${r.nombre}',
      boton: r == null ? 'Agregar' : 'Renovar',
      alAzul: [
        ...encabezadoDelAzul(
          Icons.event_outlined,
          r == null ? 'Agregar vencimiento' : 'Renovar',
          _a.nombre,
          '${_a.folio} · ${_a.tipo.nombre}',
        ),
        if (r != null) RenglonDelAzul('Vencía', diaDeActivo(r.vence)),
        RenglonDelAzul('Avisa', '${_a.tipo.diasDeAviso} días antes'),
        const SizedBox(height: AppSpacing.md),
        if (_vence case final v?)
          VidrioDelAzul(
            titulo: 'Vence',
            valor: diaDeActivo(v),
            nota: switch (dias!) {
              < 0 => 'ya pasó: se verá como vencido',
              0 => 'hoy',
              final d => 'en $d ${d == 1 ? 'día' : 'días'}',
            },
          )
        else
          const VidrioDelAzul(titulo: 'Uno vigente de cada uno', valor: 'Se renueva', nota: 'el anterior queda en el historial'),
      ],
      cuerpo: [
        if (r == null) ...[
          if (sugeridos.isNotEmpty) ...[
            etiqueta('Lo que suele vencerle'),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final s in sugeridos)
                  Pastilla(
                    key: Key('vencimiento-sugerido-$s'),
                    texto: s,
                    elegida: _nombre.text.trim().toLowerCase() == s.toLowerCase(),
                    azul: true,
                    alPulsar: () => cambia(['name'], () => _nombre.text = s),
                  ),
              ],
            ),
          ],
          RisegTextField(
            key: const Key('vencimiento-nombre'),
            label: 'Qué vence *',
            hint: 'Seguro, verificación, garantía, licencia…',
            controller: _nombre,
            errorText: falta('name'),
            inputFormatters: _hasta(60),
            onChanged: (_) => cambia(['name']),
          ),
        ],
        CampoDeFecha(
          key: const Key('vencimiento-dia'),
          etiqueta: r == null ? 'Vence el *' : 'Ahora vence el *',
          dia: _vence,
          puedeSerFuturo: true,
          falta: falta('dueOn'),
          alElegir: (d) => cambia(['dueOn'], () => _vence = d),
        ),
        RisegTextField(
          key: const Key('vencimiento-nota'),
          label: r == null ? 'Nota (opcional)' : 'Nota (opcional): póliza, folio…',
          controller: _nota,
          maxLines: 2,
          errorText: falta('note'),
          inputFormatters: _hasta(500),
          onChanged: (_) => cambia(['note']),
        ),
        ayuda('El documento (la póliza, la verificación…) se sube después, desde su renglón.', icono: Icons.info_outline),
      ],
    );
  }
}

// ===========================================================================
// Cada cuánto le toca servicio
// ===========================================================================

class _Plan extends StatefulWidget {
  const _Plan({required this.donde, required this.activo});

  final DondeActivo donde;
  final DetalleDeActivo activo;

  @override
  State<_Plan> createState() => _PlanState();
}

class _PlanState extends State<_Plan>
    with DeclaraSuTrabajoSinGuardar<_Plan>, CuadroQueGuarda<_Plan>, _CuadroDeActivo<_Plan> {
  DetalleDeActivo get _a => widget.activo;
  PlanDeServicio get _antes => _a.servicio.plan;

  late final _km = TextEditingController(text: _antes.cadaKm?.toString() ?? '');
  late final _horas = TextEditingController(text: _antes.cadaHoras?.toString() ?? '');
  late final _meses = TextEditingController(text: _antes.cadaMeses?.toString() ?? '');

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'plan';

  @override
  Set<String> get camposConLugar => const {'serviceEveryKm', 'serviceEveryHours', 'serviceEveryMonths'};

  @override
  String get queSePierde => 'el servicio de ${_a.folio}';

  PlanDeServicio get _plan => PlanDeServicio(
    cadaKm: _a.tipo.llevaKm ? _enteroDe(_km) : null,
    cadaHoras: _a.tipo.llevaHoras ? _enteroDe(_horas) : null,
    cadaMeses: _enteroDe(_meses),
  );

  bool get _igual =>
      _plan.cadaKm == _antes.cadaKm && _plan.cadaHoras == _antes.cadaHoras && _plan.cadaMeses == _antes.cadaMeses;

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && !_igual;

  @override
  void dispose() {
    for (final c in [_km, _horas, _meses]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Map<String, String> get faltas => {
    if (_igual) 'serviceEveryMonths': 'No cambiaste nada.',
    if ((_plan.cadaKm ?? 1) <= 0) 'serviceEveryKm': 'Escribe más de 0.',
    if ((_plan.cadaHoras ?? 1) <= 0) 'serviceEveryHours': 'Escribe más de 0.',
    if ((_plan.cadaMeses ?? 1) <= 0) 'serviceEveryMonths': 'Escribe más de 0.',
    if ((_plan.cadaMeses ?? 0) > 120) 'serviceEveryMonths': 'Hasta 120 meses.',
  };

  @override
  bool get listo => faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final r = await donde.repositorio.guardarPlan(donde.empresaId, _a.id, _plan, version: _a.version);

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  Widget _campo(String llave, String etiqueta, TextEditingController c) => RisegTextField(
    key: Key('plan-$llave'),
    label: etiqueta,
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: _soloNumeros,
    errorText: falta(llave),
    onChanged: (_) => cambia(['serviceEveryKm', 'serviceEveryHours', 'serviceEveryMonths']),
  );

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    titulo: '¿Cada cuánto le toca servicio?',
    boton: 'Guardar',
    alAzul: [
      ...encabezadoDelAzul(Icons.build_circle_outlined, 'Servicio', _a.nombre, '${_a.folio} · ${_a.tipo.nombre}'),
      RenglonDelAzul('Hoy', '', debajo: _antes.enTexto),
      RenglonDelAzul('Su tipo dice', '', debajo: _a.tipo.plan.enTexto),
      const SizedBox(height: AppSpacing.md),
      VidrioDelAzul(titulo: 'Quedaría', valor: _plan.lleva ? _plan.enTexto : 'Sin servicio', nota: 'lo que llegue primero'),
    ],
    cuerpo: [
      EnFila([
        if (_a.tipo.llevaKm) _campo('serviceEveryKm', 'Cada cuántos km', _km),
        if (_a.tipo.llevaHoras) _campo('serviceEveryHours', 'Cada cuántas horas', _horas),
        _campo('serviceEveryMonths', 'O cada cuántos meses', _meses),
      ]),
      ayuda(
        'Todo vacío: no lleva servicio. Se cuenta desde el último servicio registrado; si no hay, desde la compra '
        'y la primera lectura.',
        icono: Icons.info_outline,
      ),
    ],
  );
}

// ===========================================================================
// Cancelar con su motivo
// ===========================================================================

class _Cancelar extends StatefulWidget {
  const _Cancelar({
    required this.donde,
    required this.activo,
    required this.llave,
    required this.titulo,
    required this.queEs,
    required this.detalle,
    required this.loQuePasa,
    required this.hacer,
  });

  final DondeActivo donde;
  final DetalleDeActivo activo;
  final String llave;
  final String titulo;
  final String queEs;
  final String detalle;
  final List<(String, String)> loQuePasa;
  final Future<Result<DetalleDeActivo>> Function(String motivo) hacer;

  @override
  State<_Cancelar> createState() => _CancelarState();
}

class _CancelarState extends State<_Cancelar>
    with DeclaraSuTrabajoSinGuardar<_Cancelar>, CuadroQueGuarda<_Cancelar>, _CuadroDeActivo<_Cancelar> {
  final _motivo = TextEditingController();

  @override
  DondeActivo get donde => widget.donde;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => widget.llave;

  @override
  Set<String> get camposConLugar => const {};

  @override
  String get queSePierde => 'la cancelación';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.trim().isNotEmpty;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Map<String, String> get faltas => {if (_motivo.text.trim().isEmpty) 'reason': 'Escribe por qué.'};

  @override
  bool get listo => faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final r = await widget.hacer(_motivo.text);

    if (!mounted) return;

    r.when(ok: cerrarCon, failure: rechazar);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    titulo: widget.titulo,
    boton: 'Cancelar con este motivo',
    destruye: true,
    alAzul: [
      ...encabezadoDelAzul(Icons.block, 'Cancelar', widget.queEs, widget.detalle),
      const SizedBox(height: AppSpacing.md),
      const VidrioDelAzul(titulo: 'Nada se borra', valor: 'Queda cancelado', nota: 'con su motivo, quién y cuándo'),
    ],
    cuerpo: [
      campoDelMotivo('Por qué se cancela', _motivo),
      CajaDeRenglones(titulo: 'Lo que pasa', renglones: widget.loQuePasa),
    ],
  );
}

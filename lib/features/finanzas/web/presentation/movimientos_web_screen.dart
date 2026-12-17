import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/finanzas.dart';
import 'dialogos_de_movimiento.dart';
import 'filtros_de_finanzas.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// **INGRESOS y EGRESOS** (Finanzas 1): cuánto entró o salió en el mes, de dónde vino o en qué
/// se fue. Los cancelados, en su pestaña.
///
/// Lo que se está viendo llega en [vista] y sale por [alCambiarVista]: vive en la dirección.
class MovimientosWebScreen extends StatefulWidget {
  const MovimientosWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.clase,
    required this.vista,
    required this.puedeRegistrar,
    required this.guardia,
    required this.alCambiarVista,
    required this.alAbrir,
    required this.alAbrirPago,
    this.alAbrirDeuda,
    this.elegir = elegirArchivo,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final String empresaId;
  final ClaseDeMovimiento clase;
  final VistaDeMovimientos vista;
  final bool puedeRegistrar;
  final GuardiaDeSalida guardia;
  final ValueChanged<VistaDeMovimientos> alCambiarVista;
  final ValueChanged<String> alAbrir;
  final ValueChanged<String> alAbrirPago;

  /// FINANZAS 2 — el folio de una deuda en la columna Origen la abre.
  final ValueChanged<String>? alAbrirDeuda;

  final SelectorDeArchivo elegir;

  @override
  State<MovimientosWebScreen> createState() => _MovimientosWebScreenState();
}

class _MovimientosWebScreenState extends State<MovimientosWebScreen> {
  late final _buscar = TextEditingController(text: widget.vista.texto);
  Timer? _espera;

  List<Movimiento> _movimientos = const [];
  String? _siguiente;
  Failure? _fallo;
  Failure? _falloDeMas;
  bool _cargando = true;
  bool _cargandoMas = false;

  /// Nulos mientras no se lean, o si no se pudieron leer.
  List<DineroDelMes>? _resumen;
  OpcionesDeMovimiento? _opciones;

  /// Cada lectura lleva su número: la que llega tarde, de lo que ya no se ve, se tira.
  int _lectura = 0;

  VistaDeMovimientos get _vista => widget.vista;
  ClaseDeMovimiento get _clase => widget.clase;
  bool get _egreso => _clase.esEgreso;

  /// El de la portada. Viendo todos los meses, el de hoy.
  DiaDeNegocio get _mesDeLaPortada {
    final hoy = DiaDeNegocio.hoy();

    return _vista.mes ?? DiaDeNegocio(hoy.anio, hoy.mes, 1);
  }

  @override
  void initState() {
    super.initState();
    _cargar();
    _cargarOpciones();
  }

  @override
  void didUpdateWidget(MovimientosWebScreen antes) {
    super.didUpdateWidget(antes);

    final otra = antes.empresaId != widget.empresaId || antes.clase != widget.clase;

    if (antes.vista == widget.vista && !otra) return;

    // SI ALGUIEN ESTÁ ESCRIBIENDO, MANDA LO QUE ESCRIBE: lo de la dirección va atrasado.
    final texto = _vista.texto ?? '';
    if (!(_espera?.isActive ?? false) && texto != _buscar.text.trim()) _buscar.text = texto;

    _cargar();
    if (otra) _cargarOpciones();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargarOpciones() async {
    final leidas = await widget.repositorio.opciones(empresaId: widget.empresaId);

    if (!mounted) return;

    // SIN ELLAS sólo se pierden dos filtros; al registrar se vuelven a pedir.
    leidas.when(ok: (o) => setState(() => _opciones = o), failure: (_) {});
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _cargandoMas = false;
      _fallo = null;
      _falloDeMas = null;
    });

    final (pagina, resumen) = await (
      widget.repositorio.movimientos(
        empresaId: widget.empresaId,
        clase: _clase,
        vista: _vista,
      ),
      widget.repositorio.resumen(empresaId: widget.empresaId, mes: _mesDeLaPortada),
    ).wait;

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      pagina.when(
        ok: (p) {
          _movimientos = p.movimientos;
          _siguiente = p.siguiente;
        },
        failure: (f) {
          _movimientos = const [];
          _siguiente = null;
          _fallo = f;
        },
      );
      _resumen = resumen.when(ok: (r) => r, failure: (_) => null);
    });
  }

  Future<void> _cargarMas() async {
    final lectura = _lectura;

    setState(() {
      _cargandoMas = true;
      _falloDeMas = null;
    });

    final pagina = await widget.repositorio.movimientos(
      empresaId: widget.empresaId,
      clase: _clase,
      vista: _vista,
      cursor: _siguiente,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargandoMas = false;
      pagina.when(
        ok: (p) {
          _movimientos = [..._movimientos, ...p.movimientos];
          _siguiente = p.siguiente;
        },
        failure: (f) => _falloDeMas = f,
      );
    });
  }

  void _alEscribir(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), () {
      final texto = _buscar.text.trim();

      widget.alCambiarVista(_vista.con(texto: () => texto.isEmpty ? null : texto));
    });
  }

  Future<void> _registrar() async {
    final guardado = await mostrarRegistrarMovimiento(
      context,
      donde: (
        repositorio: widget.repositorio,
        empresaId: widget.empresaId,
        guardia: widget.guardia,
      ),
      clase: _clase,
      elegir: widget.elegir,
    );

    if (guardado == null || !mounted) return;

    final m = guardado.detalle.movimiento;

    if (guardado.aviso case final a?) {
      RisegFeedback.showError(context, a);
    } else {
      RisegFeedback.showSuccess(context, '${m.folio} quedó registrado.');
    }

    // SE ABRE: pudo ser de un mes que no es el que se está viendo.
    widget.alAbrir(m.id);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          _portada(),
          _filtros(),
          _lista(),
          if (_egreso && _movimientos.any((m) => m.deUnaDeuda))
            Text(
              'Un pago de deuda se corrige o cancela desde esa deuda.',
              style: AppTypography.caption.copyWith(color: context.colors.textMuted),
            ),
          if (!_egreso && _movimientos.any((m) => m.deUnPago))
            Text(
              'Los que vienen de un pago se corrigen o cancelan desde ese pago.',
              style: AppTypography.caption.copyWith(color: context.colors.textMuted),
            ),
        ],
      ),
    ),
  );

  Widget _portada() {
    final resumen = _resumen;
    final pesos = resumen?.first;
    final mes = mesCompleto(_mesDeLaPortada);
    final partes = [
      for (final p in (_egreso ? pesos?.enQue : pesos?.deDonde) ?? const <ParteDelDinero>[])
        (
          nombre: p.nombre ?? (_egreso ? 'Sin categoría' : 'Registrado a mano'),
          menores: p.menores,
        ),
    ];
    final otras = [
      for (final d in resumen?.skip(1) ?? const <DineroDelMes>[])
        if (d.totalDe(_clase) > 0) importeEnPantalla(d.totalDe(_clase), d.moneda),
    ];

    final total = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RotuloClaro('${_egreso ? 'Salió' : 'Entró'} en $mes'),
        DineroEnGrande(pesos?.totalDe(_clase)),
        if (otras.isNotEmpty) TextoClaro('Y además ${otras.join(' y ')}'),
        if (pesos != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          _egreso ? _contraLoQueEntro(pesos) : TextoClaro(_deQuien(pesos)),
        ],
        // FINANZAS 2 — LO DE LA TARJETA NO SALE DE TUS CUENTAS hasta que la pagas: va aparte.
        if (_egreso && (pesos?.conTarjetaMenores ?? 0) > 0) ...[
          const SizedBox(height: AppSpacing.md),
          Vidrio(
            'Además, cargado a tu tarjeta',
            valor: importeEnPantalla(pesos!.conTarjetaMenores),
            nota: 'Todavía no sale de tus cuentas',
            grande: true,
          ),
        ],
        if (widget.puedeRegistrar) ...[
          const SizedBox(height: AppSpacing.lg),
          BotonDePortada(
            key: Key('${_clase.pestana}-registrar'),
            texto: 'Registrar ${_clase.nombre}',
            icono: Icons.add,
            alPulsar: _registrar,
          ),
        ],
      ],
    );
    final barras = partes.isEmpty
        ? null
        : BarrasDeDinero(
            titulo: _egreso ? 'En qué se fue' : 'De dónde vino',
            partes: partes,
            moneda: 'MXN',
          );

    return PortadaAzul(
      key: Key('${_clase.pestana}-portada'),
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth < 820
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.lg,
                children: [total, if (barras != null) barras],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xxxl,
                children: [
                  Expanded(flex: 4, child: total),
                  Expanded(flex: 5, child: barras ?? const SizedBox.shrink()),
                ],
              ),
      ),
    );
  }

  static String _deQuien(DineroDelMes d) {
    final aMano = d.entroMenores - d.deClientesMenores;

    return [
      if (d.deClientesMenores > 0) '${importeEnPantalla(d.deClientesMenores)} de clientes',
      if (aMano > 0) '${importeEnPantalla(aMano)} a mano',
      if (d.entroMenores == 0) 'Todavía no entra nada',
    ].join(' y ');
  }

  static Widget _contraLoQueEntro(DineroDelMes d) {
    final diferencia = d.entroMenores - d.salioMenores;
    final cuanto = importeEnPantalla(diferencia.abs());

    return switch (diferencia) {
      > 0 => PildoraClara('Entró $cuanto más de lo que salió', icono: Icons.trending_up),
      < 0 => PildoraClara(
        'Salió $cuanto más de lo que entró',
        icono: Icons.trending_down,
        buena: false,
      ),
      _ => const PildoraClara(
        'Entró lo mismo que salió',
        icono: Icons.trending_flat,
        buena: false,
      ),
    };
  }

  Widget _filtros() {
    final cuentas = [
      for (final c in _opciones?.cuentas ?? const <CuentaFinanciera>[])
        // EL BANCO, AUNQUE NO TENGA SALDO INICIAL: ya pudo recibir pagos.
        if (c.bancoId ?? c.id case final id?) (id: id, nombre: c.etiqueta),
      // FINANZAS 2 — en un egreso, también se filtra por tarjeta.
      if (_egreso)
        for (final t in _opciones?.tarjetas ?? const <TarjetaParaPagar>[])
          (id: t.id, nombre: t.etiqueta),
    ];
    final conTarjetas = _egreso && (_opciones?.tarjetas.isNotEmpty ?? false);

    RisegSelect<T?> filtro<T extends Object>(
      String llave,
      String etiqueta,
      String todas,
      T? elegido,
      List<(T, String)> entre,
      String elElegido,
      ValueChanged<T?> alElegir,
    ) => RisegSelect<T?>(
      key: Key('${_clase.pestana}-filtro-$llave'),
      label: etiqueta,
      value: elegido,
      items: [
        RisegSelectItem(value: null, label: todas),
        for (final (valor, nombre) in entre) RisegSelectItem(value: valor, label: nombre),
        // EL DE LA DIRECCIÓN, aunque ya no esté en la lista.
        if (elegido != null && !entre.any((e) => e.$1 == elegido))
          RisegSelectItem(value: elegido, label: elElegido),
      ],
      onChanged: alElegir,
    );

    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Segmentos(
          children: [
            for (final l in ListaDeMovimientos.values)
              Segmento(
                key: Key('${_clase.pestana}-${l.codigo}'),
                texto: l.nombre,
                marcado: l == _vista.lista,
                alPulsar: () => widget.alCambiarVista(_vista.con(lista: l)),
              ),
          ],
        ),
        SizedBox(
          width: 190,
          child: FiltroDeMes(
            key: Key('${_clase.pestana}-filtro-mes'),
            etiqueta: 'Mes',
            mes: _vista.mes,
            alElegir: (m) => widget.alCambiarVista(_vista.con(mes: () => m)),
          ),
        ),
        SizedBox(
          width: conTarjetas ? 260 : 220,
          child: filtro<String>(
            'cuenta',
            conTarjetas ? 'Cuenta o tarjeta' : 'Cuenta',
            conTarjetas ? 'Todas las cuentas y tarjetas' : 'Todas las cuentas',
            _vista.cuentaId,
            [for (final c in cuentas) (c.id, c.nombre)],
            'La cuenta elegida',
            (v) => widget.alCambiarVista(_vista.con(cuentaId: () => v)),
          ),
        ),
        // UN EGRESO SIEMPRE ES A MANO: ahí se filtra por categoría.
        SizedBox(
          width: 210,
          child: _egreso
              ? filtro<String>(
                  'categoria',
                  'Categoría',
                  'Todas las categorías',
                  _vista.categoriaId,
                  [for (final c in _opciones?.categoriasDe(_clase) ?? const []) (c.id, c.nombre)],
                  'La categoría elegida',
                  (v) => widget.alCambiarVista(_vista.con(categoriaId: () => v)),
                )
              : filtro<OrigenDeMovimiento>(
                  'origen',
                  'Origen',
                  'Todos los orígenes',
                  _vista.origen,
                  [for (final o in OrigenDeMovimiento.values) (o, o.nombre)],
                  '',
                  (v) => widget.alCambiarVista(_vista.con(origen: () => v)),
                ),
        ),
        SizedBox(
          width: 260,
          child: RisegSearchField(
            key: Key('${_clase.pestana}-buscar'),
            hint: 'Buscar',
            controller: _buscar,
            onChanged: _alEscribir,
          ),
        ),
      ],
    );
  }

  Widget _lista() {
    final colors = context.colors;

    return RisegTarjeta(
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_fallo case final f?)
            RisegEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudieron cargar los ${_clase.pestana}',
              message: MensajesHumanos.deEmpresa(f),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          else
            RisegTableBase<Movimiento>(
              loading: _cargando,
              rows: _movimientos,
              hoverColor: colors.accentSoftBg,
              rowVerticalPadding: AppSpacing.sm,
              conLineas: true,
              onRowTap: (m)=> widget.alAbrir(m.id),
              emptyState: _vacio(),
              columns: _columnas(colors),
            ),
          if (_falloDeMas case final f?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'No se pudieron traer más. ${MensajesHumanos.deEmpresa(f)}',
                style: AppTypography.caption.copyWith(color: colors.error),
              ),
            ),
          if (_siguiente != null && !_cargando)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Center(
                child: RisegButton(
                  key: Key('${_clase.pestana}-cargar-mas'),
                  label: 'Cargar más',
                  variant: RisegButtonVariant.secondary,
                  loading: _cargandoMas,
                  onPressed: _cargarMas,
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<RisegColumn<Movimiento>> _columnas(AppColorScheme colors) => [
    RisegColumn(
      label: '',
      width: 46,
      cellBuilder: (m) => IconoDeMovimiento(m, egreso: _egreso),
    ),
    RisegColumn(
      label: 'CONCEPTO',
      cellBuilder: (m) => DosRenglones(
        m.concepto,
        '${m.folio} · ${switch (m.deuda) {
          DeudaDelMovimiento(papel: PapelEnLaDeuda.pago, :final interesesMenores)
              when interesesMenores > 0 =>
            '${importeEnPantalla(interesesMenores, m.moneda)} de intereses',
          DeudaDelMovimiento(papel: PapelEnLaDeuda.interes, :final nombre) => nombre,
          _ => m.aQuien ?? m.forma.nombre,
        }}',
        estilo: AppTypography.bodyStrong,
      ),
    ),
    RisegColumn(
      label: 'FECHA',
      width: 110,
      cellBuilder: (m) => Text(fechaDeNegocioCorta(m.fecha), style: AppTypography.body),
    ),
    RisegColumn(
      label: 'CATEGORÍA',
      width: 160,
      cellBuilder: (m) => EtiquetaDeCategoria(m.nombreDeCategoria),
    ),
    RisegColumn(
      label: _egreso ? 'SE PAGÓ CON' : 'ENTRÓ A',
      width: 150,
      cellBuilder: (m) => Text(
        m.conTarjeta ? m.deuda!.corta : m.cuenta?.nombre ?? 'Sin cuenta',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.body.copyWith(
          color: m.conTarjeta
              ? colors.success
              : m.cuenta == null
              ? colors.textMuted
              : null,
        ),
      ),
    ),
    RisegColumn(
      label: 'ORIGEN',
      width: 120,
      cellBuilder: (m) => switch ((m.pagoId, m.deuda)) {
        (final pago?, _) => _enlace(Key('ingreso-pago-${m.id}'), m.folioDelPago!, () {
          widget.alAbrirPago(pago);
        }),
        // UN GASTO CON TARJETA ES A MANO; un pago o unos intereses nacieron en la deuda.
        (_, final d?) when m.deUnaDeuda => switch (widget.alAbrirDeuda) {
          final abrir? => _enlace(Key('egreso-deuda-${m.id}'), d.folio, () => abrir(d.id)),
          null => Text(d.folio, style: AppTypography.body),
        },
        _ => const Text('A mano', style: AppTypography.body),
      },
    ),
    RisegColumn(
      label: 'IMPORTE',
      width: 150,
      alignment: TextAlign.right,
      // CON TARJETA, SIN SIGNO Y APAGADO: todavía no sale de ninguna cuenta.
      cellBuilder: (m) => m.conTarjeta && !m.cancelado
          ? Text(
              importeEnPantalla(m.importeMenores, m.moneda),
              textAlign: TextAlign.right,
              style: AppTypography.bodyStrong.copyWith(
                color: colors.textMuted,
                fontFeatures: AppTypography.dataFeatures,
              ),
            )
          : ImporteConSigno(
              _egreso ? -m.importeMenores : m.importeMenores,
              m.moneda,
              apagado: m.cancelado,
            ),
    ),
  ];

  static Widget _enlace(Key llave, String texto, VoidCallback alPulsar) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      key: llave,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: alPulsar,
      child: Text(texto),
    ),
  );

  Widget _vacio() {
    if (_vista.conFiltros || _vista.mes != null) {
      return RisegEmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: switch (_vista.mes) {
          final m? when !_vista.conFiltros => 'Nada en ${mesCompleto(m)} de ${m.anio}',
          _ => 'Nada con esos filtros',
        },
        message: 'Puedes verlos de todos los meses.',
        primaryAction: RisegButton(
          key: Key('${_clase.pestana}-quitar-filtros'),
          label: 'Quitar los filtros',
          variant: RisegButtonVariant.secondary,
          onPressed: () =>
              widget.alCambiarVista(VistaDeMovimientos(mes: null, lista: _vista.lista)),
        ),
      );
    }

    final (titulo, mensaje) = switch ((_vista.lista, _egreso)) {
      (ListaDeMovimientos.cancelados, _) => (
        'No hay ${_clase.pestana} cancelados',
        'Los que se cancelen quedan aquí, con su motivo.',
      ),
      (_, true) => (
        'Todavía no hay egresos',
        'Registra aquí en qué se va tu dinero: la renta, la gasolina, la papelería.',
      ),
      (_, false) => (
        'Todavía no hay ingresos',
        'Los pagos de tus clientes llegan solos. Aquí registras lo demás que entre.',
      ),
    };

    return RisegEmptyState(
      icon: _egreso ? Icons.north_east : Icons.south_west,
      title: titulo,
      message: mensaje,
    );
  }
}

/// Verde lo que entra, naranja lo que sale, gris lo cancelado.
class IconoDeMovimiento extends StatelessWidget {
  const IconoDeMovimiento(this.movimiento, {required this.egreso, super.key});

  final Movimiento movimiento;
  final bool egreso;

  @override
  Widget build(BuildContext context) {
    final m = movimiento;

    return IconoDeDinero(
      switch (m.deuda?.papel) {
        PapelEnLaDeuda.pago => m.deuda!.esTarjeta ? Icons.credit_card : Icons.account_balance,
        PapelEnLaDeuda.interes => Icons.percent,
        _ => null,
      } ??
      (egreso
          ? m.categoria == null
                ? Icons.north_east
                : iconoDeCategoria(m.categoria?.nombre)
          : m.deUnPago
          ? Icons.south_west
          : Icons.payments_outlined),
      tono: m.cancelado || m.deuda?.papel == PapelEnLaDeuda.interes
          ? TonoDeDinero.gris
          : m.deuda?.papel == PapelEnLaDeuda.pago
          ? (m.deuda!.esTarjeta ? TonoDeDinero.verde : TonoDeDinero.azul)
          : egreso
          ? TonoDeDinero.naranja
          : TonoDeDinero.verde,
      redondo: true,
    );
  }
}

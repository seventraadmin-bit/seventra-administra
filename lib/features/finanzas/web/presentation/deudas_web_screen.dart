import 'package:flutter/material.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/deudas.dart';
import 'dialogos_de_deuda.dart';
import 'dialogos_de_pago_de_deuda.dart';
import 'piezas_de_deudas.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// Los seis permisos de las deudas, **cada uno aparte**: ninguno trae a otro. Los intereses y
/// las comisiones usan los de pago.
typedef PermisosDeDeudas = ({
  bool registrar,
  bool corregir,
  bool cancelar,
  bool pagar,
  bool corregirPago,
  bool cancelarPago,
});

/// **DEUDAS Y CRÉDITO** (Finanzas 2): cuánto se debe, a quién y cuándo toca pagar. Las
/// liquidadas y las canceladas, cada una en su pestaña.
class DeudasWebScreen extends StatefulWidget {
  const DeudasWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrir,
    this.elegir = elegirArchivo,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeDeudas permisos;
  final GuardiaDeSalida guardia;
  final ValueChanged<String> alAbrir;
  final SelectorDeArchivo elegir;

  @override
  State<DeudasWebScreen> createState() => _DeudasState();
}

class _DeudasState extends State<DeudasWebScreen> {
  DeudasDeLaEmpresa? _leidas;
  Failure? _fallo;
  EstadoDeDeuda _pestana = EstadoDeDeuda.activa;
  TipoDeDeuda? _tipo;

  DondeFinanzas get _donde => (
    repositorio: widget.repositorio,
    empresaId: widget.empresaId,
    guardia: widget.guardia,
  );

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(DeudasWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _leidas = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final empresaId = widget.empresaId;

    setState(() => _fallo = null);

    final leidas = await widget.repositorio.deudas(empresaId: empresaId);

    if (!mounted || empresaId != widget.empresaId) return;

    setState(() => leidas.when(ok: (d) => _leidas = d, failure: (f) => _fallo = f));
  }

  Future<void> _registrar(TipoDeDeuda tipo) async {
    final nueva = await mostrarRegistrarDeuda(context, donde: _donde, tipo: tipo);

    if (nueva == null || !mounted) return;

    RisegFeedback.showSuccess(context, '${nueva.nombre} quedó registrada como ${nueva.folio}.');
    widget.alAbrir(nueva.id);
  }

  Future<void> _pagar(Deuda deuda) async {
    final pagado = await mostrarPagarDeuda(
      context,
      donde: _donde,
      deuda: deuda,
      elegir: widget.elegir,
    );

    if (!mounted) return;
    if (pagado != null) decirQueSePago(context, pagado);

    await _cargar();
  }

  Future<void> _corregir(Deuda deuda) async {
    final quedo = await mostrarCorregirDeuda(context, donde: _donde, deuda: deuda);

    if (!mounted) return;
    if (quedo != null) RisegFeedback.showSuccess(context, 'Los datos quedaron corregidos.');

    await _cargar();
  }

  Future<void> _cancelar(Deuda deuda) async {
    final quedo = await mostrarCancelarDeuda(context, donde: _donde, deuda: deuda);

    if (!mounted) return;
    if (quedo != null) {
      RisegFeedback.showSuccess(context, '${quedo.nombre} pasó a Canceladas.');
    }

    await _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_leidas, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer tus deudas',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final d?, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [_portada(d), _barra(), _tarjetas(d)],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _portada(DeudasDeLaEmpresa d) {
    final pesos = d.enPesos;
    final otras = [
      for (final t in d.enOtras)
        if (t.debeMenores > 0) importeEnPantalla(t.debeMenores, t.moneda),
    ];
    final conCredito = [
      for (final t in [pesos, ...d.enOtras])
        if (t.tarjetas > 0) t,
    ];
    final activas = pesos.activas + d.enOtras.fold(0, (suma, t) => suma + t.activas);

    final debe = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RotuloClaro('Debes hoy'),
        DineroEnGrande(pesos.debeMenores),
        if (otras.isNotEmpty) TextoClaro('Y además ${otras.join(' y ')}'),
        TextoClaro(switch (activas) {
          0 => 'No tienes deudas activas',
          1 => 'en 1 deuda activa',
          _ => 'en $activas deudas activas',
        }),
        for (final t in conCredito) ...[
          const SizedBox(height: AppSpacing.md),
          Vidrio(
            'Crédito disponible en ${t.tarjetas == 1 ? 'tu tarjeta' : 'tus ${t.tarjetas} tarjetas'}',
            valor: importeEnPantalla(t.disponibleMenores, t.moneda),
            nota: 'No es dinero tuyo: no se suma a tus cuentas',
          ),
        ],
        if (widget.permisos.registrar) ...[
          const SizedBox(height: AppSpacing.lg),
          MenuDePortada(
            key: const Key('deudas-registrar'),
            texto: 'Registrar deuda',
            icono: Icons.add,
            acciones: [
              for (final t in TipoDeDeuda.values)
                RisegMenuAction(
                  key: Key('deudas-registrar-${t.codigo}'),
                  label: t.completo,
                  icon: iconoDeDeuda(t).$1,
                  onTap: () => _registrar(t),
                ),
            ],
          ),
        ],
      ],
    );
    final viene = [
      for (final t in [pesos, ...d.enOtras])
        if (t.porPagar.isNotEmpty) t,
    ];
    final porPagar = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (viene.isEmpty) ...[
          const RotuloClaro('Por pagar en los próximos 30 días'),
          const SizedBox(height: AppSpacing.xs),
          const TextoClaro('Nada por ahora.'),
        ],
        for (final (i, t) in viene.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: RotuloClaro(
                  'Por pagar en los próximos 30 días${t.moneda == 'MXN' ? '' : ' · ${t.moneda}'}',
                ),
              ),
              Text(
                importeEnPantalla(t.porPagarMenores, t.moneda),
                style: AppTypography.heading2.copyWith(
                  color: Colors.white,
                  fontFeatures: AppTypography.dataFeatures,
                ),
              ),
            ],
          ),
          for (final p in t.porPagar)
            RenglonPorPagar(p, moneda: t.moneda, alPulsar: () => widget.alAbrir(p.deudaId)),
        ],
      ],
    );

    return PortadaAzul(
      key: const Key('deudas-portada'),
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth < 820
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.lg,
                children: [debe, porPagar],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xxxl,
                children: [Expanded(child: debe), Expanded(child: porPagar)],
              ),
      ),
    );
  }

  Widget _barra() => Wrap(
    spacing: AppSpacing.md,
    runSpacing: AppSpacing.sm,
    crossAxisAlignment: WrapCrossAlignment.end,
    children: [
      Segmentos(
        children: [
          for (final e in EstadoDeDeuda.values)
            Segmento(
              key: Key('deudas-${e.codigo}'),
              texto: e.pestana,
              marcado: e == _pestana,
              alPulsar: () => setState(() => _pestana = e),
            ),
        ],
      ),
      SizedBox(
        width: 220,
        child: RisegSelect<TipoDeDeuda?>(
          key: const Key('deudas-tipo'),
          label: 'Tipo',
          value: _tipo,
          items: [
            const RisegSelectItem(value: null, label: 'Todos los tipos'),
            for (final t in TipoDeDeuda.values) RisegSelectItem(value: t, label: t.completo),
          ],
          onChanged: (t) => setState(() => _tipo = t),
        ),
      ),
    ],
  );

  Widget _tarjetas(DeudasDeLaEmpresa d) {
    final visibles = [
      for (final x in d.deudas)
        if (x.deuda.estado == _pestana && (_tipo == null || x.deuda.tipo == _tipo)) x,
    ];

    if (visibles.isNotEmpty) return EnParejas([for (final x in visibles) _tarjeta(x)]);

    final (titulo, mensaje) = switch (_pestana) {
      _ when _tipo != null => ('Nada de ese tipo aquí', 'Puedes ver todos los tipos.'),
      EstadoDeDeuda.activa => (
        'No tienes deudas activas',
        'Registra tus tarjetas de crédito, tus préstamos y lo que le debas a alguien: aquí ves '
            'cuánto falta y cuándo toca pagar.',
      ),
      EstadoDeDeuda.liquidada => (
        'Todavía no liquidas ninguna',
        'Las que termines de pagar quedan aquí, con todos sus pagos.',
      ),
      EstadoDeDeuda.cancelada => (
        'No hay deudas canceladas',
        'Las que se cancelen quedan aquí, con su motivo.',
      ),
    };

    return TarjetaDeDinero(
      child: RisegEmptyState(
        icon: Icons.credit_card_outlined,
        title: titulo,
        message: mensaje,
      ),
    );
  }

  Widget _tarjeta(DeudaConCalendario x) {
    final (:deuda, :calendario) = x;
    final (icono, tono) = iconoDeDeuda(deuda.tipo);
    final muda = AppTypography.caption.copyWith(color: context.colors.textMuted);

    return TarjetaDeDinero(
      key: Key('deuda-${deuda.id}'),
      alPulsar: () => widget.alAbrir(deuda.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              IconoDeDinero(icono, tono: tono),
              Expanded(
                child: DosRenglones(deuda.nombre, deuda.detalle, estilo: AppTypography.heading3),
              ),
              RisegActionsMenu(
                menuKey: Key('deuda-mas-${deuda.id}'),
                texto: 'Más',
                tooltip: 'Qué puedes hacer con ${deuda.nombre}',
                actions: [
                  RisegMenuAction(
                    label: 'Ver sus movimientos',
                    icon: Icons.list_alt_outlined,
                    onTap: () => widget.alAbrir(deuda.id),
                  ),
                  ...accionesDeLaDeuda(
                    deuda,
                    widget.permisos,
                    alCorregir: () => _corregir(deuda),
                    alCancelar: () => _cancelar(deuda),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deuda.estado == EstadoDeDeuda.cancelada && !deuda.canceladaPorError
                          ? 'Quedó sin pagar'
                          : 'Debes',
                      style: muda,
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        importeEnPantalla(deuda.saldoMenores, deuda.moneda),
                        style: AppTypography.heading1.copyWith(
                          fontFeatures: AppTypography.dataFeatures,
                          decoration: deuda.canceladaPorError
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.permisos.pagar && deuda.activa && deuda.saldoMenores > 0)
                RisegButton(
                  key: Key('deuda-pagar-${deuda.id}'),
                  label: 'Registrar pago',
                  variant: RisegButtonVariant.secondary,
                  onPressed: () => _pagar(deuda),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          BarraDeAvance(deuda),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                deuda.esTarjeta
                    ? 'Usas el ${deuda.avanceEnTexto} de tu límite'
                    : 'Llevas pagado el ${deuda.avanceEnTexto}',
                style: muda,
              ),
              Text(
                deuda.esTarjeta
                    ? 'Límite ${importeEnPantalla(deuda.tarjeta!.limiteMenores, deuda.moneda)}'
                    : 'de ${importeEnPantalla(deuda.originalMenores, deuda.moneda)}',
                style: muda,
              ),
            ],
          ),
          const Divider(height: AppSpacing.xl),
          _cuando(deuda, calendario),
        ],
      ),
    );
  }

  Widget _cuando(Deuda deuda, CalendarioDeDeuda c) {
    if (deuda.cancelacion case final x?) {
      return Text(
        '${deuda.canceladaPorError ? 'Se registró por error' : 'Ya no se va a pagar'} · '
        '${fechaCorta(x.cuando)}: ${x.motivo}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.body.copyWith(color: context.colors.textMuted),
      );
    }

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.md,
      children: [
        if (c.corte case final corte?) DatoEnLinea('Corte', fechaDeNegocioCorta(corte)),
        if (c.limite case final limite?) ...[
          DatoEnLinea(
            c.atrasada
                ? 'Se tenía que pagar el'
                : deuda.esTarjeta
                ? 'Pagar a más tardar el'
                : 'Próximo pago',
            fechaDeNegocioCorta(limite),
            alerta: c.atrasada,
          ),
          if (!deuda.esTarjeta)
            Text(
              importeEnPantalla(c.sigueMenores, deuda.moneda),
              style: AppTypography.bodyStrong,
            ),
        ] else
          Text(
            deuda.estado == EstadoDeDeuda.liquidada ? 'Liquidada' : 'Sin fecha de pago',
            style: AppTypography.body.copyWith(color: context.colors.textMuted),
          ),
      ],
    );
  }
}

/// Lo que va en «Más», en la lista y por dentro.
List<RisegMenuAction> accionesDeLaDeuda(
  Deuda deuda,
  PermisosDeDeudas permisos, {
  required VoidCallback alCorregir,
  required VoidCallback alCancelar,
}) => [
  if (deuda.cancelacion == null) ...[
    if (permisos.corregir)
      RisegMenuAction(
        key: Key('deuda-corregir-${deuda.id}'),
        label: 'Corregir datos',
        icon: Icons.edit_outlined,
        onTap: alCorregir,
      ),
    if (permisos.cancelar)
      RisegMenuAction(
        key: Key('deuda-cancelar-${deuda.id}'),
        label: 'Cancelar',
        icon: Icons.block,
        destructive: true,
        onTap: alCancelar,
      ),
  ],
];

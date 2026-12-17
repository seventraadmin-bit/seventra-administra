import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/finanzas.dart';
import 'dialogos_de_cuenta_financiera.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// Los cuatro permisos de las cuentas, **cada uno aparte**: ninguno trae a otro.
typedef PermisosDeCuentas = ({
  /// Poner saldos iniciales y agregar cajas.
  bool agregar,
  bool corregir,
  bool cambiarEstatus,
  bool transferir,
});

/// **BANCOS Y EFECTIVO** (Finanzas 1): cuánto dinero hay y en dónde está.
///
/// Los bancos son los de Organización: aquí sólo se les pone con cuánto empiezan. Las cajas sí
/// se agregan aquí.
class BancosYEfectivoWebScreen extends StatefulWidget {
  const BancosYEfectivoWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrirCuenta,
    required this.alVerCuentasBancarias,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeCuentas permisos;
  final GuardiaDeSalida guardia;
  final ValueChanged<String> alAbrirCuenta;

  /// Nulo si no puede consultar Organización.
  final VoidCallback? alVerCuentasBancarias;

  @override
  State<BancosYEfectivoWebScreen> createState() => _BancosYEfectivoState();
}

class _BancosYEfectivoState extends State<BancosYEfectivoWebScreen> {
  List<CuentaConMes>? _cuentas;
  Failure? _fallo;
  bool _activas = true;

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
  void didUpdateWidget(BancosYEfectivoWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _cuentas = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final empresaId = widget.empresaId;

    setState(() => _fallo = null);

    final leidas = await widget.repositorio.cuentas(empresaId: empresaId);

    if (!mounted || empresaId != widget.empresaId) return;

    setState(() => leidas.when(ok: (c) => _cuentas = c, failure: (f) => _fallo = f));
  }

  /// Tras cualquier cuadro se vuelve a leer: con el saldo de una cambia el total.
  Future<void> _tras<T>(Future<T?> cuadro, String Function(T) hecho) async {
    final quedo = await cuadro;

    if (!mounted) return;
    if (quedo != null) RisegFeedback.showSuccess(context, hecho(quedo));

    await _cargar();
  }

  void _transferir([String? desde]) => _tras(
    mostrarTransferir(context, donde: _donde, desde: desde),
    (t) => '${t.folio}: ${importeEnPantalla(t.importeMenores, t.moneda)} pasaron a ${t.a.nombre}.',
  );

  void _agregarCaja() => _tras(
    mostrarAgregarCaja(context, donde: _donde),
    (c) => '${c.nombre} quedó agregada.',
  );

  void _ponerSaldo(CuentaFinanciera banco) => _tras(
    mostrarPonerSaldoInicial(context, donde: _donde, banco: banco),
    (c) => '${c.nombre} ya suma a tu dinero.',
  );

  Future<void> _activar(CuentaFinanciera caja, {required bool activa}) async {
    if (!activa) {
      final si = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Desactivar ${caja.nombre}?',
        message:
            'Deja de sumar a tu dinero y ya no recibe movimientos. Lo que pasó en ella se '
            'conserva, y la puedes volver a activar.',
        confirmLabel: 'Desactivar',
        cancelLabel: 'Volver',
      );

      if (si != true || !mounted) return;
    }

    final hecho = await widget.repositorio.activarCaja(
      empresaId: widget.empresaId,
      caja: caja,
      activa: activa,
    );

    if (!mounted) return;

    hecho.when(
      ok: (c) => RisegFeedback.showSuccess(
        context,
        activa ? '${c.nombre} está activa otra vez.' : '${c.nombre} pasó a Inactivas.',
      ),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
    await _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_cuentas, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer tus cuentas',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final todas?, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            _portada(todas),
            _barra(),
            _tarjetas([
              for (final c in todas)
                // UN BANCO DADO DE BAJA QUE NUNCA EMPEZÓ no tiene nada que enseñar.
                if (c.cuenta.activa == _activas && (_activas || !c.cuenta.faltaElSaldoInicial))
                  c,
            ]),
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _portada(List<CuentaConMes> todas) {
    final dinero = DineroDeHoy.de(todas);
    final pesos = dinero.first;
    final mes = mesCompleto(DiaDeNegocio.hoy());
    final quePuedenDar = todas.where((c) => c.cuenta.activa && !c.cuenta.faltaElSaldoInicial);
    final cambio = importeEnPantalla(pesos.cambioMenores.abs());

    return PortadaAzul(
      key: const Key('dinero-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.md,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xxs,
                  children: [
                    const RotuloClaro('Tu dinero hoy'),
                    DineroEnGrande(pesos.menores),
                    switch (pesos.cambioMenores) {
                      > 0 => PildoraClara(
                        '$cambio más que al empezar $mes',
                        icono: Icons.trending_up,
                      ),
                      < 0 => PildoraClara(
                        '$cambio menos que al empezar $mes',
                        icono: Icons.trending_down,
                        buena: false,
                      ),
                      _ => PildoraClara(
                        'Igual que al empezar $mes',
                        icono: Icons.trending_flat,
                        buena: false,
                      ),
                    },
                  ],
                ),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (widget.permisos.agregar)
                      BotonDePortada(
                        key: const Key('dinero-agregar-caja'),
                        texto: 'Agregar efectivo',
                        icono: Icons.add,
                        contorno: true,
                        alPulsar: _agregarCaja,
                      ),
                    // CON UNA SOLA CUENTA no hay a dónde pasar el dinero.
                    if (widget.permisos.transferir && quePuedenDar.length > 1)
                      BotonDePortada(
                        key: const Key('dinero-transferir'),
                        texto: 'Transferir',
                        icono: Icons.swap_horiz,
                        alPulsar: _transferir,
                      ),
                  ],
                ),
              ],
            ),
          ),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (titulo, menores, moneda) in [
                ('En bancos', pesos.enBancos, 'MXN'),
                ('En efectivo', pesos.enCajas, 'MXN'),
                // NO SE SUMA A LOS PESOS: se dice aparte.
                for (final d in dinero.skip(1)) ('En ${d.moneda}', d.menores, d.moneda),
              ])
                SizedBox(
                  width: 300,
                  child: Vidrio(titulo, valor: importeEnPantalla(menores, moneda)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _barra() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpacing.md,
    runSpacing: AppSpacing.xs,
    children: [
      Segmentos(
        children: [
          for (final (llave, nombre, si) in [
            ('activas', 'Activas', true),
            ('inactivas', 'Inactivas', false),
          ])
            Segmento(
              key: Key('dinero-$llave'),
              texto: nombre,
              marcado: _activas == si,
              alPulsar: () => setState(() => _activas = si),
            ),
        ],
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              'Tus bancos vienen de Organización.',
              style: AppTypography.caption.copyWith(color: context.colors.textMuted),
            ),
          ),
          if (widget.alVerCuentasBancarias case final ver?)
            TextButton(
              key: const Key('dinero-ver-bancos'),
              onPressed: ver,
              child: const Text('Ver cuentas bancarias'),
            ),
        ],
      ),
    ],
  );

  Widget _tarjetas(List<CuentaConMes> cuentas) {
    if (cuentas.isNotEmpty) {
      return EnParejas([
        for (final c in cuentas)
          c.cuenta.faltaElSaldoInicial ? _porEmpezar(c.cuenta) : _tarjeta(c),
      ]);
    }

    return TarjetaDeDinero(
      child: _activas
          ? const RisegEmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Todavía no hay cuentas',
              message:
                  'Tus bancos se dan de alta en Organización, en Cuentas bancarias. El efectivo '
                  'se agrega aquí arriba.',
            )
          : const RisegEmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No hay cuentas inactivas',
              message: 'Las que se desactiven quedan aquí, con todo lo que pasó en ellas.',
            ),
    );
  }

  Widget _tarjeta(CuentaConMes c) {
    final cuenta = c.cuenta;
    final hoy = DiaDeNegocio.hoy();
    final colors = context.colors;
    final (icono, tono, color) = cuenta.esCaja
        ? (Icons.payments_outlined, TonoDeDinero.verde, colors.success)
        : (Icons.account_balance_outlined, TonoDeDinero.azul, colors.accent);

    return TarjetaDeDinero(
      key: Key('cuenta-${cuenta.id}'),
      alPulsar: () => widget.alAbrirCuenta(cuenta.id!),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Row(
            spacing: AppSpacing.sm,
            children: [
              IconoDeDinero(icono, tono: tono),
              Expanded(
                child: DosRenglones(cuenta.nombre, cuenta.detalle, estilo: AppTypography.heading3),
              ),
              RisegActionsMenu(
                menuKey: Key('cuenta-mas-${cuenta.id}'),
                texto: 'Más',
                tooltip: 'Qué puedes hacer con ${cuenta.nombre}',
                actions: _acciones(cuenta),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: AppSpacing.md,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        importeEnPantalla(cuenta.saldoMenores, cuenta.moneda),
                        style: AppTypography.heading1.copyWith(
                          color: cuenta.saldoMenores < 0 ? colors.error : null,
                          fontFeatures: AppTypography.dataFeatures,
                        ),
                      ),
                    ),
                    Text(
                      'Empezó con ${importeEnPantalla(cuenta.empezoConMenores, cuenta.moneda)} '
                      'el ${fechaDeNegocioCorta(cuenta.empezo!)}',
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 4,
                child: EscalonesDeSaldo(
                  puntos: c.mes.puntos,
                  desde: DiaDeNegocio(hoy.anio, hoy.mes, 1),
                  hasta: hoy,
                  moneda: cuenta.moneda,
                  color: color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<RisegMenuAction> _acciones(CuentaFinanciera c) => [
    RisegMenuAction(
      label: 'Ver sus movimientos',
      icon: Icons.list_alt_outlined,
      onTap: () => widget.alAbrirCuenta(c.id!),
    ),
    if (widget.permisos.transferir && c.activa)
      RisegMenuAction(
        key: Key('cuenta-transferir-${c.id}'),
        label: 'Transferir desde aquí',
        icon: Icons.swap_horiz,
        onTap: () => _transferir(c.id),
      ),
    if (c.esCaja && widget.permisos.corregir)
      RisegMenuAction(
        key: Key('cuenta-renombrar-${c.id}'),
        label: 'Cambiar el nombre',
        icon: Icons.edit_outlined,
        onTap: () => _tras(
          mostrarRenombrarCaja(context, donde: _donde, caja: c),
          (n) => 'Ahora se llama ${n.nombre}.',
        ),
      ),
    if (c.esCaja && widget.permisos.cambiarEstatus)
      RisegMenuAction(
        key: Key('cuenta-estatus-${c.id}'),
        label: c.activa ? 'Desactivar' : 'Volver a activar',
        icon: c.activa ? Icons.pause_circle_outline : Icons.play_circle_outline,
        onTap: () => _activar(c, activa: !c.activa),
      ),
  ];

  /// Un banco de Organización que todavía no suma.
  Widget _porEmpezar(CuentaFinanciera banco) => TarjetaPunteada(
    key: Key('banco-${banco.bancoId}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Row(
          spacing: AppSpacing.sm,
          children: [
            const IconoDeDinero(Icons.account_balance_outlined, tono: TonoDeDinero.azul),
            Expanded(
              child: DosRenglones(banco.nombre, banco.detalle, estilo: AppTypography.heading3),
            ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            Text(
              widget.permisos.agregar
                  ? 'Dinos con cuánto empieza y la sumamos.'
                  : 'Falta su saldo inicial: todavía no suma.',
              style: AppTypography.body,
            ),
            if (widget.permisos.agregar)
              RisegButton(
                key: Key('banco-saldo-${banco.bancoId}'),
                label: 'Poner saldo inicial',
                onPressed: () => _ponerSaldo(banco),
              ),
          ],
        ),
      ],
    ),
  );
}

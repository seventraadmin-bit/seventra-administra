/// **COMPRAS** (10A, p10-4): lo que se compra, a quién y con qué cuenta, mes por mes.
///
/// Arriba, el resumen del mes; los filtros; las pestañas «Compras» y «Canceladas» (🚫 nunca
/// juntas) y la tabla. Registrar pide `PermisoCompany.comprasCrear`.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../activos/web/presentation/piezas_de_activo.dart' show Pastilla;
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/inventario.dart';
import 'dialogo_de_compra.dart';
import 'piezas_de_inventario.dart';

const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', //
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// «diciembre 2026».
String mesEnPalabras(DiaDeNegocio d) => '${_meses[d.mes - 1]} ${d.anio}';

class ComprasWebScreen extends StatefulWidget {
  const ComprasWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    required this.alAbrir,
    this.abrirAlEntrar = false,
    super.key,
  });

  final ComprasInventarioRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeCompras permisos;
  final GuardiaDeSalida? guardia;
  final ValueChanged<String> alAbrir;

  /// INICIO 13A — entrar con el formulario de alta ya abierto: lo pide un atajo del Inicio.
  final bool abrirAlEntrar;

  @override
  State<ComprasWebScreen> createState() => _ComprasState();
}

class _ComprasState extends State<ComprasWebScreen> {
  bool _canceladas = false;
  late DiaDeNegocio _mes = _primeroDe(DiaDeNegocio.hoy());
  final _buscar = TextEditingController();
  Timer? _espera;

  ListaDeCompras? _lista;
  Failure? _fallo;
  bool _cargando = true;
  int _lectura = 0;

  static DiaDeNegocio _primeroDe(DiaDeNegocio d) => DiaDeNegocio.deTexto('${d.enTexto.substring(0, 7)}-01')!;

  @override
  void initState() {
    super.initState();
    _cargar();
    if (widget.abrirAlEntrar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.permisos.registrar && widget.guardia != null) _registrar();
      });
    }
  }

  @override
  void didUpdateWidget(ComprasWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _lista = null;
      _cargar();
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final leida = await widget.repositorio.compras(
      widget.empresaId,
      canceladas: _canceladas,
      mes: _mes,
      buscar: _buscar.text,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() {
      _cargando = false;
      leida.when(ok: (l) => _lista = l, failure: (f) => _fallo = f);
    });
  }

  void _elegir(VoidCallback cambio) {
    setState(cambio);
    _cargar();
  }

  void _moverMes(int n) {
    final total = _mes.mes - 1 + n;
    final anio = _mes.anio + (total < 0 ? (total - 11) ~/ 12 : total ~/ 12);
    final mes = total % 12 + 1;

    _elegir(() => _mes = DiaDeNegocio.deTexto('$anio-${mes.toString().padLeft(2, '0')}-01')!);
  }

  bool get _esEsteMes => _mes.enTexto.substring(0, 7) == DiaDeNegocio.hoy().enTexto.substring(0, 7);

  void _alBuscar(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), _cargar);
  }

  Future<void> _registrar() async {
    final guardia = widget.guardia;
    if (guardia == null) return;

    final hecha = await mostrarRegistrarCompra(
      context,
      donde: (repositorio: widget.repositorio, empresaId: widget.empresaId, guardia: guardia),
    );

    if (hecha == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Quedó la compra ${hecha.folio}: ya está en Finanzas.');
    widget.alAbrir(hecha.id);
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: switch ((_lista, _fallo)) {
      (_, final f?) => RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer las compras',
        message: MensajesHumanos.deEmpresa(f),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      ),
      (final l?, _) => Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                _portada(l.resumen),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: [
                    Wrap(
                      spacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Pastilla(
                          key: const Key('compras-vigentes'),
                          texto: 'Compras (${l.vigentes})',
                          elegida: !_canceladas,
                          alPulsar: () => _elegir(() => _canceladas = false),
                        ),
                        Pastilla(
                          key: const Key('compras-canceladas'),
                          texto: 'Canceladas (${l.canceladas})',
                          elegida: _canceladas,
                          alPulsar: () => _elegir(() => _canceladas = true),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton(
                          key: const Key('compras-mes-anterior'),
                          tooltip: 'Mes anterior',
                          onPressed: () => _moverMes(-1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Text(conMayuscula(mesEnPalabras(_mes)), key: const Key('compras-mes'), style: AppTypography.heading3),
                        IconButton(
                          key: const Key('compras-mes-siguiente'),
                          tooltip: 'Mes siguiente',
                          onPressed: _esEsteMes ? null : () => _moverMes(1),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 320,
                      child: RisegTextField(
                        key: const Key('compras-buscar'),
                        label: 'Buscar',
                        hint: 'Folio, proveedor, factura o lo que se compró',
                        controller: _buscar,
                        prefixIcon: Icons.search,
                        onChanged: _alBuscar,
                      ),
                    ),
                  ],
                ),
                _tabla(l.compras),
                Text(
                  'El proveedor se escribe libre y después se sugiere. La factura (PDF y XML) se sube al registrar o '
                  'cuando llegue. Una compra se corrige o se cancela con su motivo: regresan la existencia y el dinero. '
                  'Si lo comprado ya salió del inventario, primero se resuelve eso.',
                  style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                ),
              ],
            ),
          ),
          if (_cargando) const LinearProgressIndicator(),
        ],
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _portada(ResumenDeCompras r) {
    final vidrios = [
      Vidrio(
        'Compras de ${_meses[_mes.mes - 1]}',
        key: const Key('compras-total'),
        valor: importeEnPantalla(r.totalMenores),
        nota: '${r.cuantas == 1 ? '1 compra' : '${r.cuantas} compras'} · '
            '${r.proveedores == 1 ? '1 proveedor' : '${r.proveedores} proveedores'}',
        grande: true,
      ),
      Vidrio(
        'A inventario',
        key: const Key('compras-inventario'),
        valor: importeEnPantalla(r.inventarioMenores),
        nota: 'entró a las bodegas',
        grande: true,
      ),
      Vidrio(
        'Activos y gasto directo',
        key: const Key('compras-otro'),
        valor: importeEnPantalla(r.otroMenores),
        nota: '${r.activos == 1 ? '1 activo' : '${r.activos} activos'} · ${r.gastos == 1 ? '1 gasto' : '${r.gastos} gastos'}',
        grande: true,
      ),
      Vidrio(
        'Sin factura subida',
        key: const Key('compras-sin-factura'),
        valor: '${r.sinFactura}',
        nota: r.sinFactura == 0 ? 'todas con factura' : 'la puedes subir cuando llegue',
        grande: true,
      ),
    ];

    return PortadaAzul(
      key: const Key('compras-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const RotuloClaro('Compras'),
                  Text('Lo que compras, a quién y con qué cuenta', style: AppTypography.heading1.copyWith(color: Colors.white)),
                  const TextoClaro('Cada compra es un egreso en Finanzas; lo que es de inventario entra solo a su bodega'),
                ],
              ),
              if (widget.permisos.registrar && widget.guardia != null)
                BotonDePortada(
                  key: const Key('compras-registrar'),
                  texto: 'Registrar compra',
                  icono: Icons.add,
                  alPulsar: _registrar,
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, caja) => caja.maxWidth < 760
                ? Column(spacing: AppSpacing.sm, children: vidrios)
                : Row(spacing: AppSpacing.sm, children: [for (final v in vidrios) Expanded(child: v)]),
          ),
        ],
      ),
    );
  }

  Widget _tabla(List<CompraEnLista> filas) {
    final colors = context.colors;

    return RisegTarjeta(
      hijo: RisegTableBase<CompraEnLista>(
        key: const Key('compras-tabla'),
        loading: false,
        rows: filas,
        hoverColor: colors.accentSoftBg,
        rowVerticalPadding: AppSpacing.sm,
        conLineas: true,
        onRowTap: (c) => widget.alAbrir(c.id),
        emptyState: switch ((_canceladas, _buscar.text.trim().isNotEmpty)) {
          (_, true) => const RisegEmptyState(icon: Icons.search_off, title: 'Nada con eso', message: 'Prueba con otra palabra u otro mes.'),
          (false, _) => RisegEmptyState(
            icon: Icons.shopping_cart_outlined,
            title: 'Ninguna compra en ${mesEnPalabras(_mes)}',
            message: 'Registra lo que compras: lo de inventario entra solo a su bodega y el egreso queda en Finanzas.',
          ),
          (true, _) => RisegEmptyState(
            icon: Icons.inbox_outlined,
            title: 'Ninguna cancelada en ${mesEnPalabras(_mes)}',
            message: 'Lo que se cancela queda aquí con su motivo.',
          ),
        },
        columns: [
          RisegColumn(label: 'FOLIO', width: 120, cellBuilder: (c) => Text(c.folio, style: AppTypography.bodyStrong)),
          RisegColumn(label: 'FECHA', width: 100, cellBuilder: (c) => Text(diaDeInventario(c.dia))),
          RisegColumn(
            label: 'PROVEEDOR',
            width: 220,
            cellBuilder: (c) => ArribaYAbajo(c.proveedor, c.folioDeFactura == null ? '' : 'factura ${c.folioDeFactura}'),
          ),
          RisegColumn(
            label: 'LO QUE SE COMPRÓ',
            cellBuilder: (c) => Text(
              [c.resumen, if (c.activos.isNotEmpty) '→ ${c.activos.join(', ')}'].join(' '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          RisegColumn(
            label: 'SE PAGÓ CON',
            width: 200,
            cellBuilder: (c) => ArribaYAbajo(c.pagadoCon ?? '—', c.conTarjeta ? 'cargo a la tarjeta' : (c.egreso ?? '')),
          ),
          RisegColumn(
            label: 'TOTAL',
            width: 130,
            alignment: TextAlign.right,
            cellBuilder: (c) => Text(
              importeEnPantalla(c.totalMenores, c.moneda),
              style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
            ),
          ),
          RisegColumn(
            label: 'FACTURA',
            width: 120,
            cellBuilder: (c) => switch (c.factura) {
              final f? => Etiqueta(f, tono: TonoDeEtiqueta.verde),
              null => const Etiqueta('Falta', tono: TonoDeEtiqueta.ambar),
            },
          ),
        ],
      ),
    );
  }
}

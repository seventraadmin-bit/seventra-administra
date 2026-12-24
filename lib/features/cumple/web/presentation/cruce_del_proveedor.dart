import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/documentos.dart' show MesDeCumple;
import '../modelos/personal.dart';
import 'piezas_de_cumple.dart';

/// **EL CRUCE DEL MES** (Cumple 5B, imagen 11), del lado del cliente, dentro de la ficha del
/// proveedor: la gente que el proveedor asignó al servicio y, por persona, si está su recibo de
/// nómina, si aparece en el pago del IMSS y si cuadra. Sin CURP ni seguro social.
class CruceDelProveedor extends StatefulWidget {
  const CruceDelProveedor({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    required this.servicio,
    this.hoy,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;
  final String servicio;

  /// Sólo para las pruebas.
  final DateTime? hoy;

  @override
  State<CruceDelProveedor> createState() => _CruceDelProveedorState();
}

class _CruceDelProveedorState extends State<CruceDelProveedor> {
  late DateTime _mes = MesDeCumple.anterior(widget.hoy);
  CruceDelServicio? _cruce;
  Failure? _fallo;
  bool _cargando = true;

  String get _periodo => MesDeCumple.clave(_mes);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.cruceDelProveedor(widget.empresaId, widget.ligaId, _periodo);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: (c) => _cruce = c, failure: (f) => _fallo = f);
    });
  }

  void _moverMes(int cuantos) {
    setState(() => _mes = DateTime(_mes.year, _mes.month + cuantos));
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final mes = MesDeCumple.enPalabras(_periodo);
    final cruce = _cruce;
    final personas = cruce?.personas ?? const <PersonaParaElCliente>[];
    final sinRecibo = personas.where((p) => p.mes?.recibo == 'falta').toList();
    final sinImss = sinRecibo.where((p) => p.mes?.imss == 'no_aparece').length;

    return TemaDeCumple(
      child: RisegTarjeta(
      key: const Key('cumple-cruce-del-proveedor'),
      titulo: 'Cruce de $mes · ${widget.servicio}',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Cumple compara la lista del servicio con los recibos de nómina, el pago del IMSS y el banco.',
                  style: AppTypography.body.copyWith(color: context.colors.textMuted),
                ),
              ),
              IconButton(tooltip: 'Mes anterior', onPressed: () => _moverMes(-1), icon: const Icon(Icons.chevron_left)),
              Text(mes, style: AppTypography.bodyStrong),
              IconButton(tooltip: 'Mes siguiente', onPressed: () => _moverMes(1), icon: const Icon(Icons.chevron_right)),
              if (cruce != null && cruce.noCuadran > 0)
                RisegStatusBadge(
                  label: cruce.noCuadran == 1 ? '1 no cuadra' : '${cruce.noCuadran} no cuadran',
                  tone: RisegStatusTone.error,
                ),
            ],
          ),
          if (_fallo case final f?)
            RisegEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudo cargar el cruce',
              message: MensajesHumanos.deEmpresa(f),
              primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
            )
          else ...[
            if (sinRecibo.isNotEmpty)
              _Aviso(
                rojo: true,
                titulo: sinRecibo.length == 1
                    ? '1 persona de la lista no tiene recibo de nómina de $mes'
                    : '${sinRecibo.length} personas de la lista no tienen recibo de nómina de $mes',
                detalle: sinImss == 0
                    ? 'Pídele al proveedor que lo suba; si no cuadra, lo revisa una persona.'
                    : '${sinImss == 1 ? 'Y una de ellas tampoco aparece' : 'Y $sinImss de ellas tampoco aparecen'} '
                        'en el pago del IMSS. Si trabajó en tu sitio sin estar dada de alta, el riesgo es tuyo.',
              ),
            if (cruce != null && cruce.fueraDeLaLista > 0)
              _Aviso(
                rojo: false,
                titulo: cruce.fueraDeLaLista == 1
                    ? '1 recibo de una persona que no está asignada a este servicio'
                    : '${cruce.fueraDeLaLista} recibos de personas que no están asignadas a este servicio',
                detalle: 'No es error: pueden trabajar en otro servicio del mismo proveedor.',
              ),
            RisegTableBase<PersonaParaElCliente>(
              key: const Key('cumple-cruce-tabla'),
              loading: _cargando,
              rows: personas,
              emptyState: const RisegEmptyState(
                icon: Icons.badge_outlined,
                title: 'El proveedor no ha registrado a su gente',
                message: 'Cuando el proveedor dé de alta a la gente de tu servicio, aquí verás el cruce de cada mes.',
              ),
              columns: [
                RisegColumn(label: 'TRABAJADOR', cellBuilder: (p) => NombreYDetalle(p.nombre, p.puesto)),
                RisegColumn(label: 'EN LA LISTA', width: 120, cellBuilder: (_) => _si('Sí', RisegStatusTone.success)),
                RisegColumn(
                  label: 'RECIBO DE NÓMINA',
                  width: 150,
                  cellBuilder: (p) => switch (p.mes?.recibo) {
                    'si' => _si('Sí', RisegStatusTone.success),
                    'falta' => _si('Falta', RisegStatusTone.error),
                    _ => _si('Esperando', RisegStatusTone.neutral),
                  },
                ),
                RisegColumn(
                  label: 'EN EL PAGO DEL IMSS',
                  width: 170,
                  cellBuilder: (p) => switch (p.mes?.imss) {
                    'si' => _si('Sí', RisegStatusTone.success),
                    'no_aparece' => _si('No aparece', RisegStatusTone.error),
                    _ => _si('Esperando', RisegStatusTone.neutral),
                  },
                ),
                RisegColumn(
                  label: '',
                  width: 200,
                  cellBuilder: (p) => switch (p.mes) {
                    final c? when c.veredicto == VeredictoDelMes.cuadra => _si('Cuadra', RisegStatusTone.success),
                    final c? when c.veredicto == VeredictoDelMes.noCuadra =>
                      // El salario no se enseña: sólo que no cuadra y por qué.
                      _si(c.enPalabras == 'Falta recibo' || c.enPalabras == 'No aparece en el IMSS'
                          ? 'No cuadra'
                          : 'No cuadra · ${c.enPalabras.toLowerCase()}', RisegStatusTone.error),
                    _ => _si('Esperando', RisegStatusTone.neutral),
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    ),
    );
  }

  static Widget _si(String texto, RisegStatusTone tono) =>
      Align(alignment: Alignment.centerLeft, child: RisegStatusBadge(label: texto, tone: tono));
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.rojo, required this.titulo, required this.detalle});

  final bool rojo;
  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: rojo ? const Color(0xFFFDECEC) : const Color(0xFFFFF6E5),
      border: Border.all(color: rojo ? const Color(0xFFC0392B) : const Color(0xFFF1D9A6), width: rojo ? 2 : 1),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        Icon(rojo ? Icons.person_off_outlined : Icons.info_outline,
            color: rojo ? const Color(0xFFC0392B) : const Color(0xFFB7791F)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTypography.bodyStrong),
              Text(detalle, style: AppTypography.body),
            ],
          ),
        ),
      ],
    ),
  );
}

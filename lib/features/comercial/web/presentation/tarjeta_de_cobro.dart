import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/clientes_repositorio_http.dart';
import '../datos/cobro_repositorio_http.dart';
import '../modelos/cobro.dart';
import 'caja_de_aviso.dart';
import 'captura_del_cobro.dart';
import 'datos_para_facturar.dart';
import 'dialogo_de_cobro.dart';
import 'historial_de_cobro.dart';
import 'tabla_de_periodos.dart';

/// **«Cómo se cobra», en la ficha del servicio** (Cobranza F1, imagen 1).
///
/// Se carga sola: un fallo suyo no puede dejar sin ficha al servicio.
class TarjetaDeCobro extends StatefulWidget {
  const TarjetaDeCobro({
    required this.repositorio,
    required this.clientes,
    required this.empresaId,
    required this.clienteId,
    required this.servicioId,
    required this.subtitulo,
    required this.guardia,
    required this.hoy,
    required this.puedeCapturar,
    required this.puedeCorregir,
    this.alLeer,
    super.key,
  });

  final CobroRepositorioHttp repositorio;
  final ClientesRepositorioHttp clientes;
  final String empresaId;
  final String clienteId;
  final String servicioId;

  /// «SRV-000014 · Acceso principal · Residencial Los Encinos».
  final String subtitulo;

  final GuardiaDeSalida guardia;
  final DiaDeNegocio hoy;

  /// Ponerlo por primera vez y cambiarlo son **dos permisos distintos** en el servidor.
  final bool puedeCapturar;
  final bool puedeCorregir;

  /// Lo que se acaba de leer, para que la razón social que la ficha enseña en otra pestaña
  /// no se quede con la de antes.
  final ValueChanged<ConfiguracionDeCobro>? alLeer;

  @override
  State<TarjetaDeCobro> createState() => _TarjetaDeCobroState();
}

class _TarjetaDeCobroState extends State<TarjetaDeCobro> {
  ConfiguracionDeCobro? _todo;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(TarjetaDeCobro anterior) {
    super.didUpdateWidget(anterior);

    if (anterior.servicioId != widget.servicioId) {
      _todo = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final id = widget.servicioId;

    setState(() => _fallo = null);

    final leido = await widget.repositorio.ver(
      empresaId: widget.empresaId,
      servicioId: id,
    );

    if (!mounted || widget.servicioId != id) return;

    leido.when(
      ok: _recibir,
      failure: (f) => setState(() => _fallo = f),
    );
  }

  void _recibir(ConfiguracionDeCobro todo) {
    setState(() => _todo = todo);
    widget.alLeer?.call(todo);
  }

  Future<void> _abrir(ActoDeCobro acto) async {
    final todo = _todo!;
    final actual = todo.actual;

    final listo = await mostrarDialogoDeCobro(
      context,
      cobro: widget.repositorio,
      clientes: widget.clientes,
      empresaId: widget.empresaId,
      clienteId: widget.clienteId,
      subtitulo: widget.subtitulo,
      guardia: widget.guardia,
      hoy: widget.hoy,
      acto: acto,
      empiezaElServicio: todo.inicioDelServicio,
      partiendoDe: actual,
      // LA FECHA SE TRAE AL CORREGIR Y NO AL CAMBIAR: el cambio empieza otro día, y ése
      // sólo lo sabe quien lo captura.
      inicial: actual == null
          ? CapturaDeCobro()
          : CapturaDeCobro.deVigencia(
              actual,
              desde: acto == ActoDeCobro.corregir ? actual.inicio : null,
            ),
      alGuardar: (cobro, motivo) => switch (acto) {
        ActoDeCobro.crear => widget.repositorio.crear(
          empresaId: widget.empresaId,
          servicioId: widget.servicioId,
          cobro: cobro,
        ),
        ActoDeCobro.programar => widget.repositorio.programar(
          empresaId: widget.empresaId,
          servicioId: widget.servicioId,
          cobro: cobro,
        ),
        ActoDeCobro.corregir => widget.repositorio.corregir(
          empresaId: widget.empresaId,
          servicioId: widget.servicioId,
          vigencia: actual!,
          cobro: cobro,
          motivo: motivo,
        ),
      },
    );

    if (listo == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Guardado: ${enMinuscula(listo.resumen)}.');
    await _cargar();
  }

  Future<void> _verHistorial() async {
    final cambio = await mostrarHistorialDeCobro(
      context,
      repositorio: widget.repositorio,
      empresaId: widget.empresaId,
      servicioId: widget.servicioId,
      subtitulo: widget.subtitulo,
      configuracion: _todo!,
      puedeCorregir: widget.puedeCorregir,
      guardia: widget.guardia,
    );

    if (cambio != null && mounted) _recibir(cambio);
  }

  @override
  Widget build(BuildContext context) {
    final todo = _todo;
    final actual = todo?.actual;

    return Container(
      key: const Key('tarjeta_de_cobro'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: AppRadius.lgRadius,
        border: Border.all(
          color: actual == null
              ? context.colors.borderSubtle
              : context.colors.accent.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _encabezado(actual),
          const SizedBox(height: AppSpacing.md),
          if (_fallo case final fallo?) ...[
            Text(MensajesHumanos.deMutacion(fallo), style: AppTypography.body),
            const SizedBox(height: AppSpacing.sm),
            RisegButton(
              label: 'Intentar de nuevo',
              variant: RisegButtonVariant.secondary,
              size: RisegButtonSize.compact,
              onPressed: _cargar,
            ),
          ] else if (todo == null)
            const LinearProgressIndicator()
          else if (actual == null)
            _faltaDecirlo()
          else
            ..._contenido(todo, actual),
        ],
      ),
    );
  }

  Widget _encabezado(VigenciaDeCobro? actual) {
    final colors = context.colors;

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Cómo se cobra', style: AppTypography.heading3),
                  if (actual != null)
                    RisegStatusBadge(
                      label: actual.estado.nombre,
                      tone: tonoDelCobro(actual.estado),
                    ),
                ],
              ),
              if (actual != null)
                Text(
                  fechasDelCobro(actual),
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
            ],
          ),
          if (actual != null)
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                RisegButton(
                  label: 'Historial',
                  variant: RisegButtonVariant.secondary,
                  size: RisegButtonSize.compact,
                  onPressed: _verHistorial,
                ),
                if (widget.puedeCorregir && _todo!.sePuedeCorregir)
                  RisegButton(
                    label: 'Corregir',
                    variant: RisegButtonVariant.secondary,
                    size: RisegButtonSize.compact,
                    onPressed: () => _abrir(ActoDeCobro.corregir),
                  ),
                if (widget.puedeCorregir)
                  RisegButton(
                    label: 'Cambiar desde una fecha',
                    size: RisegButtonSize.compact,
                    onPressed: () => _abrir(ActoDeCobro.programar),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _faltaDecirlo() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CajaDeAviso(
        mensaje: widget.puedeCapturar
            ? 'Falta decir cómo se cobra este servicio: qué documento se entrega, qué días y '
                  'a qué cuenta.'
            : 'Falta decir cómo se cobra este servicio. Lo captura quien tenga permiso para '
                  'configurar el cobro.',
      ),
      if (widget.puedeCapturar) ...[
        const SizedBox(height: AppSpacing.sm),
        RisegButton(
          key: const Key('cobro-configurar'),
          label: 'Configurar',
          onPressed: () => _abrir(ActoDeCobro.crear),
        ),
      ],
    ],
  );

  List<Widget> _contenido(ConfiguracionDeCobro todo, VigenciaDeCobro v) {
    final colors = context.colors;

    return [
      _PasosEnFila(
        pasos: [
          ('Periodo', periodoCorto(v.diaDeInicio), 'Cada mes'),
          for (final e in v.etapas) (e.etiqueta, e.titular, e.detalle),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      if (v.documento == DocumentoDeCobro.factura) ...[
        DatosParaFacturar(razonSocial: v.razonSocial, factura: v.factura, metodo: v.metodo),
        const SizedBox(height: AppSpacing.md),
      ],
      RisegFieldGrid(
        children: [
          _Dato('Documento', v.documento.nombre, v.agrupacion.enLaFicha),
          // UNA FACTURA YA LA TRAE ARRIBA, con lo demás que pide el portal.
          if (v.documento == DocumentoDeCobro.recibo)
            _Dato(
              'Razón social',
              switch (v.razonSocial) {
                final r? => '${r.nombre}${r.archivada ? ' (archivada)' : ''}',
                null => 'Sin indicar',
              },
              null,
            ),
          _Dato(
            'Se deposita en',
            v.cuenta?.alias ?? 'Sin indicar',
            switch (v.cuenta) {
              final c? => '${c.banco} · termina en ${c.ultimosCuatro}',
              null => 'No se ha dicho a qué cuenta',
            },
          ),
          _Dato('Si falta personal', _descuento(v).$1, _descuento(v).$2),
          if (v.portal case final p?) _Dato('Portal del cliente', p.nombre, null),
          if (v.correos.isNotEmpty) _Dato('Se envía a', v.correos.join(', '), null),
        ],
      ),
      if (v.observaciones case final o?) ...[
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Observaciones: $o',
          style: AppTypography.caption.copyWith(color: colors.textMuted),
        ),
      ],
      if (v.requiereComplemento) ...[
        const SizedBox(height: AppSpacing.sm),
        const CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje: 'Cada pago necesita su complemento de pago.',
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          children: [
            if (todo.proximoPago case FechaDeCobro(:final fecha?, :final aviso))
              Wrap(
                spacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text.rich(
                    key: const Key('cobro-proximo-pago'),
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Próximo pago esperado: '),
                        TextSpan(
                          text: fechaDeNegocioCorta(fecha),
                          style: AppTypography.bodyStrong,
                        ),
                      ],
                    ),
                    style: AppTypography.body,
                  ),
                  if (aviso != null)
                    RisegStatusBadge(label: aviso, tone: RisegStatusTone.warning),
                ],
              )
            else
              Text(
                'Ya no se espera ningún pago.',
                style: AppTypography.body.copyWith(color: colors.textMuted),
              ),
            TextButton(
              onPressed: () => mostrarPeriodosDeCobro(
                context,
                repositorio: widget.repositorio,
                empresaId: widget.empresaId,
                servicioId: widget.servicioId,
                vigenciaId: v.id,
                subtitulo: widget.subtitulo,
              ),
              child: const Text('Ver los próximos 12 periodos'),
            ),
          ],
        ),
      ),
    ];
  }

  static (String, String?) _descuento(VigenciaDeCobro v) {
    if (v.descuentos.isEmpty) return ('No se descuenta', 'No se pactó descuento');

    final tipos = {for (final d in v.descuentos) d.tipo};
    final tolerancia = v.descuentos
        .map((d) => d.toleranciaMinutos)
        .whereType<int>()
        .firstOrNull;
    final notaDeTolerancia = switch (tolerancia) {
      null => null,
      0 => 'Sin tolerancia',
      final n => 'Tolerancia de $n minutos por falta',
    };

    if (tipos.contains(TipoDeDescuento.montoFijo)) {
      final d = v.descuentos.first;

      return (
        [
          if (d.porDiaMenores case final n?) '${dineroEnPantalla(n, 'MXN')} por día',
          if (d.porHoraMenores case final n?) '${dineroEnPantalla(n, 'MXN')} por hora',
        ].join(' · '),
        notaDeTolerancia,
      );
    }

    return (
      tipos.length == 2
          ? 'Se descuenta por día y por hora'
          : tipos.contains(TipoDeDescuento.porHora)
          ? 'Se descuenta por hora'
          : 'Se descuenta por día completo',
      notaDeTolerancia,
    );
  }
}

/// Los recuadros azules con su flecha. Cuando no caben en una fila, bajan.
class _PasosEnFila extends StatelessWidget {
  const _PasosEnFila({required this.pasos});

  final List<(String, String, String)> pasos;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    Widget recuadro((String, String, String) paso) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.accentSoftBg,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            paso.$1.toUpperCase(),
            style: AppTypography.label.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(paso.$2, style: AppTypography.bodyStrong),
          Text(paso.$3, style: AppTypography.caption.copyWith(color: colors.textMuted)),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, caja) {
        const flecha = 32.0;
        final enFila = caja.maxWidth / pasos.length - flecha >= 165;

        if (enFila) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, p) in pasos.indexed) ...[
                  if (i > 0)
                    SizedBox(
                      width: flecha,
                      child: Icon(Icons.arrow_forward, size: 16, color: colors.accent),
                    ),
                  Expanded(child: recuadro(p)),
                ],
              ],
            ),
          );
        }

        return Column(
          children: [
            for (final (i, p) in pasos.indexed) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                  child: Icon(Icons.arrow_downward, size: 16, color: colors.accent),
                ),
              recuadro(p),
            ],
          ],
        );
      },
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato(this.etiqueta, this.valor, this.nota);

  final String etiqueta;
  final String valor;
  final String? nota;

  @override
  Widget build(BuildContext context) {
    final gris = context.colors.textMuted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta.toUpperCase(), style: AppTypography.label.copyWith(color: gris)),
        Text(valor, style: AppTypography.bodyStrong),
        if (nota case final n?) Text(n, style: AppTypography.caption.copyWith(color: gris)),
      ],
    );
  }
}

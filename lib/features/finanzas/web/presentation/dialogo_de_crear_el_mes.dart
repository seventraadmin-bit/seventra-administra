import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../comercial/web/modelos/cobro.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'dialogo_de_documento_a_mano.dart' show ClienteParaElegir;
import 'piezas_de_documento.dart';

/// Con qué se salió de «Crear los documentos del mes».
sealed class SalidaDeCrearElMes {
  const SalidaDeCrearElMes();
}

class SeCrearon extends SalidaDeCrearElMes {
  const SeCrearon(this.cuantos);

  final int cuantos;
}

class DecirComoSeCobra extends SalidaDeCrearElMes {
  const DecirComoSeCobra(this.servicioId);

  final String servicioId;
}

class HacerloAMano extends SalidaDeCrearElMes {
  const HacerloAMano(this.cliente);

  final ClienteParaElegir cliente;
}

/// Enseña qué se crearía en [mes] y qué queda fuera, **antes de crear nada**.
Future<SalidaDeCrearElMes?> mostrarCrearElMes(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required DiaDeNegocio mes,
}) => showDialog<SalidaDeCrearElMes>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _CrearElMes(repositorio: repositorio, empresaId: empresaId, mes: mes),
);

class _CrearElMes extends StatefulWidget {
  const _CrearElMes({required this.repositorio, required this.empresaId, required this.mes});

  final DocumentosRepositorioHttp repositorio;
  final String empresaId;
  final DiaDeNegocio mes;

  @override
  State<_CrearElMes> createState() => _CrearElMesState();
}

class _CrearElMesState extends State<_CrearElMes> {
  PreparacionDelMes? _preparacion;
  Failure? _fallo;
  String? _rechazo;
  bool _creando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);

    final leido = await widget.repositorio.queSeVaACrear(
      empresaId: widget.empresaId,
      mes: widget.mes,
    );

    if (!mounted) return;

    setState(
      () => leido.when(ok: (p) => _preparacion = p, failure: (f) => _fallo = f),
    );
  }

  Future<void> _crear() async {
    setState(() {
      _creando = true;
      _rechazo = null;
    });

    final hecho = await widget.repositorio.crearLosDelMes(
      empresaId: widget.empresaId,
      mes: widget.mes,
    );

    if (!mounted) return;

    hecho.when(
      ok: (p) => Navigator.of(context).pop(SeCrearon(p.documentos.length)),
      failure: (f) => setState(() {
        _creando = false;
        _rechazo = MensajesHumanos.deMutacion(f);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mes = mesCompleto(widget.mes);
    final cuantos = _preparacion?.documentos.length ?? 0;

    return CuadroDeDocumento(
      ancho: 960,
      titulo: 'Crear los documentos de $mes ${widget.mes.anio}',
      subtitulo: 'Son los documentos que se emiten en $mes. Nada se crea hasta que confirmes.',
      aviso: _rechazo,
      cuerpo: switch ((_preparacion, _fallo)) {
        (_, final f?) => RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo calcular',
          message: MensajesHumanos.deMutacion(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
        (final p?, _) => _contenido(p),
        _ => const Padding(
          padding: EdgeInsets.all(AppSpacing.xxl),
          child: Center(child: CircularProgressIndicator()),
        ),
      },
      botones: [
        RisegButton(
          label: cuantos == 0 ? 'Cerrar' : 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: _creando ? null : () => Navigator.of(context).pop(),
        ),
        if (cuantos > 0)
          RisegButton(
            key: const Key('crear-el-mes'),
            label: cuantos == 1 ? 'Crear 1' : 'Crear los $cuantos',
            loading: _creando,
            onPressed: _crear,
          ),
      ],
    );
  }

  Widget _contenido(PreparacionDelMes p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.md,
    children: [
      if (p.documentos.isEmpty)
        CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje: p.yaEstaban == 0
              ? 'Ningún servicio emite algo en ${mesCompleto(widget.mes)}.'
              : 'No falta ninguno por crear.',
        )
      else
        RisegTarjeta(
          titulo: 'Se van a crear ${p.documentos.length}',
          hijo: _tabla(p.documentos),
        ),
      if (p.fuera.isNotEmpty)
        RisegTarjeta(
          titulo: 'Quedan fuera ${p.fuera.length}',
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, s) in p.fuera.indexed) ...[
                if (i > 0) const Divider(height: AppSpacing.lg),
                _fuera(s),
              ],
            ],
          ),
        ),
      if (p.yaEstaban > 0)
        CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje: p.yaEstaban == 1
              ? 'El que ya estaba creado no se toca ni se repite.'
              : 'Los ${p.yaEstaban} que ya estaban creados no se tocan ni se repiten.',
        ),
    ],
  );

  Widget _tabla(List<DocumentoPorCrear> documentos) => RisegTableBase<DocumentoPorCrear>(
    rows: documentos,
    rowVerticalPadding: AppSpacing.sm,
    columns: [
      RisegColumn(
        label: 'CLIENTE Y SERVICIO',
        cellBuilder: (d) => DosRenglones(
          d.cliente,
          d.servicios.map((s) => s.nombre).join(' · '),
          estilo: AppTypography.bodyStrong,
        ),
      ),
      RisegColumn(
        label: 'PERIODO',
        width: 230,
        cellBuilder: (d) {
          final periodo = periodoDelDocumento(
            inicio: d.inicio,
            fin: d.fin,
            servicios: d.servicios,
            juntosEn: d.documento == DocumentoDeCobro.recibo ? 'un recibo' : 'una factura',
          );

          return DosRenglones(periodo.dias, periodo.nota);
        },
      ),
      RisegColumn(
        label: 'SE EMITE',
        width: 130,
        cellBuilder: (d) => Text(fechaDeNegocioCorta(d.seEmite)),
      ),
      RisegColumn(
        label: 'TOTAL CON IVA',
        width: 150,
        alignment: TextAlign.right,
        cellBuilder: (d) => Text(
          importeEnPantalla(d.cuenta.totalMenores, d.cuenta.moneda),
          textAlign: TextAlign.right,
          style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
        ),
      ),
    ],
  );

  Widget _fuera(ServicioFuera s) {
    final salida = switch (s.motivo) {
      MotivoDeQuedarFuera.sinCobro => (
        'Decir cómo se cobra',
        DecirComoSeCobra(s.servicioId),
      ),
      MotivoDeQuedarFuera.seDecideCadaMes ||
      MotivoDeQuedarFuera.clienteTerminado => (
        'Hacerlo a mano',
        HacerloAMano((id: s.clienteId, nombre: s.cliente)),
      ),
    };

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: s.cliente, style: AppTypography.bodyStrong),
                    TextSpan(text: ' · ${s.servicio}'),
                  ],
                ),
                style: AppTypography.body,
              ),
              Text(
                s.motivo.frase,
                style: AppTypography.caption.copyWith(color: context.colors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        RisegButton(
          key: Key('fuera-${s.servicioId}'),
          label: salida.$1,
          variant: RisegButtonVariant.secondary,
          size: RisegButtonSize.compact,
          onPressed: _creando ? null : () => Navigator.of(context).pop(salida.$2),
        ),
      ],
    );
  }
}

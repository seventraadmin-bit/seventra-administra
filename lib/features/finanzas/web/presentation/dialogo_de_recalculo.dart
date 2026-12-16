import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

/// Un dato que cambia al volver a calcular. Nulo es que no estaba, o que ya no está.
typedef CambioAlRecalcular = ({String que, String? antes, String? despues});

/// **Qué cambia de verdad entre [antes] y [despues]**, sin lo que se queda igual.
List<CambioAlRecalcular> queCambiaAlRecalcular(
  DocumentoPorEmitir antes,
  DocumentoPorEmitir despues,
) {
  Map<String, String?> datos(DocumentoPorEmitir d) => {
    'Documento': d.documento.nombre,
    'Método de pago': d.metodo.nombre,
    'Razón social': d.razonSocial?.nombre,
    'RFC': d.factura?.rfc,
    'Código postal': d.factura?.codigoPostal,
    'Régimen fiscal': d.factura?.regimen?.etiqueta,
    'Uso de CFDI': d.factura?.uso?.etiqueta,
    'Se deposita en': d.cuentaBancaria?.etiqueta,
    'Portal': d.portal?.nombre,
    'Se envía a': d.correos.isEmpty ? null : ([...d.correos]..sort()).join(', '),
    for (final f in d.fechas)
      f.etiqueta: f.fecha == null ? null : fechaDeNegocioCorta(f.fecha!),
    // POR LÍNEA Y DESDE CUÁNDO: un cambio de precio a medio mes trae dos renglones de la misma.
    for (final l in d.lineas)
      '${l.nombre}, desde el ${fechaDeNegocioCorta(l.inicio)}':
          '${l.tipo.cantidadEnPantalla(l.elementos)} · '
          '${importeEnPantalla(l.precioMenores, l.moneda)} · ${l.dias} '
          '${l.dias == 1 ? 'día' : 'días'} · ${l.iva.nombre}',
    'Importe': importeEnPantalla(d.cuenta.lineasMenores, d.cuenta.moneda),
    'Faltas': importeEnPantalla(-d.cuenta.faltasMenores, d.cuenta.moneda),
  };

  final (a, b) = (datos(antes), datos(despues));

  return [
    for (final que in {...a.keys, ...b.keys})
      if (a[que] != b[que]) (que: que, antes: a[que], despues: b[que]),
  ];
}

/// **«Volver a calcular»**: enseña antes y después, y no cambia nada hasta confirmar.
/// Devuelve el documento como quedó, o nulo.
Future<DocumentoPorEmitir?> mostrarRecalculo(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required DocumentoPorEmitir documento,
}) => showDialog<DocumentoPorEmitir>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      _Recalculo(repositorio: repositorio, empresaId: empresaId, documento: documento),
);

class _Recalculo extends StatefulWidget {
  const _Recalculo({
    required this.repositorio,
    required this.empresaId,
    required this.documento,
  });

  final DocumentosRepositorioHttp repositorio;
  final String empresaId;
  final DocumentoPorEmitir documento;

  @override
  State<_Recalculo> createState() => _RecalculoState();
}

class _RecalculoState extends State<_Recalculo> {
  ({DocumentoPorEmitir antes, DocumentoPorEmitir despues})? _quedaria;
  Failure? _fallo;
  String? _rechazo;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);

    final leido = await widget.repositorio.comoQuedariaAlRecalcular(
      empresaId: widget.empresaId,
      documentoId: widget.documento.id,
    );

    if (!mounted) return;

    setState(() => leido.when(ok: (r) => _quedaria = r, failure: (f) => _fallo = f));
  }

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _rechazo = null;
    });

    // CON LA VERSIÓN QUE SE ENSEÑÓ: si alguien lo movió entre medias, lo que se vio ya no
    // es lo que saldría.
    final hecho = await widget.repositorio.recalcular(widget.empresaId, _quedaria!.antes);

    if (!mounted) return;

    hecho.when(
      ok: (d) => Navigator.of(context).pop(d),
      failure: (f) => setState(() {
        _guardando = false;
        _rechazo = MensajesHumanos.deMutacion(f);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final quedaria = _quedaria;
    final cambios = quedaria == null
        ? const <CambioAlRecalcular>[]
        : queCambiaAlRecalcular(quedaria.antes, quedaria.despues);

    return CuadroDeDocumento(
      titulo: 'Volver a calcular',
      subtitulo: '${widget.documento.folio} · ${widget.documento.nombresDeServicios}',
      aviso: _rechazo,
      cuerpo: switch ((quedaria, _fallo)) {
        (_, final f?) => RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se puede volver a calcular',
          message: MensajesHumanos.deMutacion(f),
        ),
        (final q?, _) when cambios.isNotEmpty => _cambios(q, cambios),
        (_?, _) => const CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje: 'No cambia nada: el documento ya está al día.',
        ),
        _ => const Padding(
          padding: EdgeInsets.all(AppSpacing.xxl),
          child: Center(child: CircularProgressIndicator()),
        ),
      },
      botones: [
        RisegButton(
          label: cambios.isEmpty ? 'Cerrar' : 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: _guardando ? null : () => Navigator.of(context).pop(),
        ),
        if (cambios.isNotEmpty)
          RisegButton(
            key: const Key('recalcular'),
            label: 'Dejarlo como quedaría',
            loading: _guardando,
            onPressed: _guardar,
          ),
      ],
    );
  }

  Widget _cambios(
    ({DocumentoPorEmitir antes, DocumentoPorEmitir despues}) q,
    List<CambioAlRecalcular> cambios,
  ) {
    final colors = context.colors;
    final (antes, despues) = (q.antes.cuenta, q.despues.cuenta);
    final cabeza = AppTypography.label.copyWith(color: colors.textMuted);

    TableRow renglon(String que, String? a, String? b, {bool fuerte = false}) {
      final estilo = fuerte ? AppTypography.bodyStrong : AppTypography.body;

      return TableRow(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.borderSubtle)),
        ),
        children: [
          for (final (i, texto) in [que, a ?? '—', b ?? '—'].indexed)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.xs,
                horizontal: AppSpacing.xxs,
              ),
              child: Text(
                texto,
                style: i == 1 ? estilo.copyWith(color: colors.textMuted) : estilo,
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        RisegTarjeta(
          titulo: 'Esto es lo que cambia',
          hijo: Table(
            columnWidths: const {
              0: FlexColumnWidth(1.2),
              1: FlexColumnWidth(),
              2: FlexColumnWidth(),
            },
            children: [
              TableRow(
                children: [
                  for (final t in const ['', 'COMO ESTÁ', 'COMO QUEDARÍA'])
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.xxs),
                      child: Text(t, style: cabeza),
                    ),
                ],
              ),
              for (final c in cambios) renglon(c.que, c.antes, c.despues),
              renglon(
                'Total con IVA',
                importeEnPantalla(antes.totalMenores, antes.moneda),
                importeEnPantalla(despues.totalMenores, despues.moneda),
                fuerte: true,
              ),
            ],
          ),
        ),
        const CajaDeAviso(
          tono: TonoDeAviso.info,
          mensaje: 'Se quedan tus faltas, tu ajuste y las fechas que cambiaste a mano.',
        ),
      ],
    );
  }
}

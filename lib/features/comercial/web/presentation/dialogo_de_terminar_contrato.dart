// W1-F · TERMINAR UN CONTRATO PIDE LA FECHA, no supone hoy.
//
// 🚫 **DE DÓNDE SALE — H11, ronda del dueño del 10-dic-2026.** Terminar mandaba **siempre
// hoy**, así que un contrato que terminó la semana pasada se registraba con la fecha de la
// captura —y lo que queda escrito es cuándo dejó de regir, no cuándo alguien lo escribió—.
// Su decisión: **pedir la fecha, con hoy ya puesto y editable.**

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../modelos/contrato.dart';
import 'caja_de_aviso.dart';

/// Lo que se decidió al terminar: **la fecha y el motivo**.
typedef TerminoDelContrato = ({DiaDeNegocio fecha, String motivo});

/// **Los servicios que el contrato cubre hoy**, para poder decir qué les pasa.
///
/// ⚠️ **Nulo es «no se pudieron leer»**, y entonces la frase sale **sin número** en vez de
/// inventar un cero: decir «no cubre ningún servicio» porque una lectura falló haría terminar
/// un contrato creyendo que no deja a nadie sin papel.
Future<TerminoDelContrato?> mostrarTerminarContrato(
  BuildContext context, {
  required Contrato contrato,
  required DiaDeNegocio hoy,
  required int? cuantosServicios,
}) => showDialog<TerminoDelContrato>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoDeTerminarContrato(
    contrato: contrato,
    hoy: hoy,
    cuantosServicios: cuantosServicios,
  ),
);

class _DialogoDeTerminarContrato extends StatefulWidget {
  const _DialogoDeTerminarContrato({
    required this.contrato,
    required this.hoy,
    required this.cuantosServicios,
  });

  final Contrato contrato;
  final DiaDeNegocio hoy;
  final int? cuantosServicios;

  @override
  State<_DialogoDeTerminarContrato> createState() =>
      _DialogoDeTerminarContratoState();
}

class _DialogoDeTerminarContratoState
    extends State<_DialogoDeTerminarContrato> {
  final _motivo = TextEditingController();

  /// 🔑 **NACE CON HOY PUESTO**, que es la mitad de la decisión del dueño: el caso común es
  /// terminar hoy, y obligar a elegir una fecha que ya se sabe es una pulsación de más.
  late DiaDeNegocio _fecha = widget.hoy;

  String? _errorDeFecha;
  String? _errorDeMotivo;

  @override
  void dispose() {
    // 🚫 **EL CONTROLADOR SE LIBERA SIEMPRE**, y en un diálogo es donde más se olvida.
    _motivo.dispose();
    super.dispose();
  }

  /// El primer día que la fecha puede tomar: **el inicio del contrato**.
  ///
  /// Un contrato no puede dejar de regir antes de empezar, y es la misma regla que impone el
  /// servidor.
  DiaDeNegocio? get _inicio => widget.contrato.inicio;

  /// **Cuántos días queda vigente**, contando los dos extremos.
  ///
  /// Nulo sin fecha de inicio: entonces no hay periodo que contar y la frase se calla.
  int? get _diasVigentes {
    final inicio = _inicio;

    if (inicio == null) return null;

    final dias = _fecha.diasDesde(inicio) + 1;

    return dias < 0 ? null : dias;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final contrato = widget.contrato;

    return AlertDialog(
      title: Text('Terminar ${contrato.codigo}'),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${contrato.titulo}'
                '${contrato.finPactado == null ? '' : ' · pactado hasta el ${fechaDeNegocioCorta(contrato.finPactado!)}'}',
                style: AppTypography.caption,
              ),
              const SizedBox(height: AppSpacing.md),

              RisegDateField(
                key: const Key('terminar-contrato-fecha'),
                label: 'Fecha de término',
                value: _fecha.comoFechaLocal,
                errorText: _errorDeFecha,
                // 🚫 **SIN TOPE POR ARRIBA, y es una corrección del dueño del 10-dic-2026.**
                // Yo había puesto «hasta hoy» razonando que terminar registra un hecho; su
                // caso real lo desmonta: **«el cliente avisa hoy y se va a fin de mes, sin
                // hacer convenio»**. Hasta esa fecha el contrato **sigue vigente**, y sus
                // servicios empiezan a avisar en ámbar al día siguiente.
                //
                // ⚠️ **El tope por abajo SÍ se queda**: el inicio. Un contrato no deja de
                // regir antes de empezar — eso es **cancelar**, que es otra acción.
                firstDate: _inicio?.comoFechaLocal,
                helperText:
                    'Viene con hoy puesto. Puede ser anterior —si terminó antes— o futura, '
                    'si el cliente avisó y se va más adelante.',
                helperMaxLines: 2,
                onChanged: (v) => setState(() {
                  _fecha = DiaDeNegocio.deFechaLocal(v);
                  _errorDeFecha = null;
                }),
              ),
              const SizedBox(height: AppSpacing.md),

              RisegTextField(
                key: const Key('terminar-contrato-motivo'),
                label: 'Por qué se termina',
                controller: _motivo,
                maxLines: 3,
                errorText: _errorDeMotivo,
                helperText: 'Queda en la bitácora del contrato.',
                onChanged: (_) => setState(() => _errorDeMotivo = null),
              ),
              const SizedBox(height: AppSpacing.md),

              // LO QUE VA A QUEDAR ESCRITO, con la fecha elegida: el periodo que rigió.
              if (_diasVigentes case final dias?)
                CajaDeAviso(
                  mensaje:
                      'Queda vigente ${dias == 1 ? '1 día' : '$dias días'}: del '
                      '${fechaDeNegocioCorta(_inicio!)} al '
                      '${fechaDeNegocioCorta(_fecha)}.',
                ),

              // 🚫 **QUÉ LES PASA A SUS SERVICIOS, que es lo que nadie espera:** dejan de
              // **cobrar** ese día (dueño, 14-dic-2026; antes seguían cobrando), pero
              // **operar** no se detiene aquí: eso es terminar el servicio.
              //
              // Con la lectura fallida sale sin número: es dinero, y callarlo no es opción.
              if (widget.cuantosServicios != 0) ...[
                const SizedBox(height: AppSpacing.xs),
                CajaDeAviso(
                  mensaje:
                      '${switch (widget.cuantosServicios) {
                        1 => 'Su servicio deja',
                        final int n => 'Sus $n servicios dejan',
                        null => 'Los servicios que cubre dejan',
                      }} de cobrar: el último día que se cobra es el '
                      '${fechaDeNegocioCorta(_fecha)}, y los precios programados para '
                      'después se quitan. Lo que ya cubre otro contrato posterior no cambia.',
                ),
                const SizedBox(height: AppSpacing.xs),
                CajaDeAviso(
                  mensaje:
                      'Terminar el contrato no detiene la operación. Desde el '
                      '${fechaDeNegocioCorta(_fecha.masDias(1))} '
                      '${widget.cuantosServicios == 1 ? 'el servicio avisará' : 'los servicios avisarán'} '
                      'que no tiene${widget.cuantosServicios == 1 ? '' : 'n'} contrato '
                      'vigente; si ya no se va a prestar, termina también el servicio.',
                ),
              ],

              const SizedBox(height: AppSpacing.sm),
              Text(
                // 🔑 **LO PACTADO NO CAMBIA AL TERMINAR** (H12): el plazo de aviso se sigue
                // contando contra la fecha del papel, no contra el día en que se terminó.
                contrato.fechaDeAviso == null
                    ? 'Lo pactado no cambia: terminar no mueve el plazo de aviso.'
                    : 'Lo pactado no cambia: el plazo de aviso sigue contado contra el '
                          '${fechaDeNegocioCorta(contrato.finPactado ?? contrato.fechaDeAviso!)}.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),

              // 🚫 **AQUÍ NO HAY CASO «TODAVÍA NO EMPIEZA», y lo corrigió el dueño el
              // 10-dic-2026 leyendo mi diálogo:** con un contrato Próximo, el primer día que
              // admitía el selector —su inicio— quedaba **después** del último —hoy— y el
              // valor inicial era anterior al primero, así que **el selector de fechas lo
              // rechaza**. Su decisión: a un contrato que no ha empezado **no se le ofrece
              // terminar**, sólo «Cancelar antes de que empiece». Por eso este diálogo no
              // puede recibirlo, y quien lo abre es la fila, que ya decide cuál de las dos
              // acciones ofrece.
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('terminar-contrato-confirmar'),
          style: FilledButton.styleFrom(backgroundColor: colors.error),
          onPressed: _confirmar,
          child: const Text('Terminar el contrato'),
        ),
      ],
    );
  }

  void _confirmar() {
    final motivo = _motivo.text.trim();
    final inicio = _inicio;

    setState(() {
      _errorDeMotivo = motivo.isEmpty ? 'Di por qué se termina.' : null;

      // LA MISMA REGLA QUE EL SERVIDOR, dicha antes de gastar el viaje.
      _errorDeFecha = inicio != null && _fecha.diasDesde(inicio) < 0
          ? 'No puede terminar antes de empezar: el contrato empieza el '
                '${fechaDeNegocioCorta(inicio)}.'
          : null;
    });

    if (_errorDeMotivo != null || _errorDeFecha != null) return;

    Navigator.of(context).pop((fecha: _fecha, motivo: motivo));
  }
}

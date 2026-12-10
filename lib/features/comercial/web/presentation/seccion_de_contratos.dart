import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/estatus/tono_de_estatus.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/contratos_repositorio_http.dart';
import '../modelos/contrato.dart';
import 'insignia_de_contrato.dart';

/// **Los contratos del cliente**: el papel que respalda lo que se le opera y se le cobra.
///
/// ## Qué resuelve, y el escritorio no
///
/// 🔑 En RISEG ONE **no existe nada parecido**: ni vigencia del papel, ni renovación que
/// cite a la anterior, ni convenio modificatorio. El servicio llevaba un **texto libre**
/// llamado «referencia contractual», que no podía decir la verdad porque un servicio puede
/// estar cubierto por **varios** contratos consecutivos.
///
/// ## Lo que esta sección enseña
///
/// La cadena del papel con **lo que hay que hacer con ella**: el folio, la vigencia
/// **efectiva** —no la pactada—, y la insignia que dice si vence, cuándo, o con qué contrato
/// sigue. 🚫 **Un contrato ya renovado no dice «Vence en N días»**: eso mandaría a alguien a
/// renovar algo que ya está renovado.
///
/// ⚠️ **El contrato se crea desde el cliente** (decisión del dueño del 2-dic-2026), así que
/// su sitio es éste y no una pestaña propia de Comercial: un contrato siempre es de alguien.
///
/// <b>Importa `design_system_web.dart`, NUNCA el barrel completo</b>, que exporta un
/// componente con `dart:io` y rompería la build web.
class SeccionDeContratos extends StatefulWidget {
  const SeccionDeContratos({
    required this.repositorio,
    required this.empresaId,
    required this.clienteId,
    required this.hoy,
    super.key,
  });

  final ContratosRepositorioHttp repositorio;
  final String empresaId;
  final String clienteId;

  /// El día de negocio. **Se recibe y no se lee del reloj aquí**, por lo mismo que en
  /// `insigniaDeContrato`: una prueba de pantalla diría cosas distintas según el día en que
  /// se corra.
  final DiaDeNegocio hoy;

  @override
  State<SeccionDeContratos> createState() => _SeccionDeContratosState();
}

class _SeccionDeContratosState extends State<SeccionDeContratos> {
  List<Contrato>? _contratos;
  Failure? _fallo;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(SeccionDeContratos anterior) {
    super.didUpdateWidget(anterior);

    if (anterior.clienteId != widget.clienteId) _cargar();
  }

  Future<void> _cargar() async {
    final id = widget.clienteId;

    setState(() {
      _cargando = true;
      _fallo = null;
    });

    final resultado = await widget.repositorio.contratos(
      empresaId: widget.empresaId,
      clienteId: id,
    );

    // ⚠️ SI EL CLIENTE CAMBIÓ MIENTRAS SE CARGABA, esta respuesta es de otro: pintarla
    // enseñaría los contratos del cliente anterior bajo el nombre del nuevo.
    if (!mounted || widget.clienteId != id) return;

    resultado.when(
      ok: (lista) => setState(() {
        _contratos = lista;
        _cargando = false;
      }),
      failure: (f) => setState(() {
        _fallo = f;
        _cargando = false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) => RisegFormSection(
    title: 'Contratos',
    description:
        'El papel que respalda los servicios de este cliente, con su vigencia y sus '
        'renovaciones.',
    children: [
      if (_cargando)
        const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_fallo case final f?)
        _Aviso(
          icono: Icons.cloud_off_outlined,
          mensaje: 'No se pudieron cargar los contratos: ${f.message}',
          accion: RisegButton(
            label: 'Intentar de nuevo',
            variant: RisegButtonVariant.secondary,
            size: RisegButtonSize.compact,
            onPressed: _cargar,
          ),
        )
      else if ((_contratos ?? const []).isEmpty)
        // 🚫 UN CLIENTE SIN CONTRATO NO ES UN ERROR NI UNA FALTA: cliente y servicio pueden
        // existir sin papel, y entonces no se avisa nada (decisión del dueño). El texto lo
        // dice para que nadie salga a buscar el contrato que no existe.
        const _Aviso(
          icono: Icons.description_outlined,
          mensaje:
              'Este cliente no tiene contratos capturados. Un cliente puede operar sin '
              'contrato: mientras no haya ninguno, no se avisa de vencimientos.',
        )
      else
        for (final c in _contratos!) _Fila(contrato: c, hoy: widget.hoy),
    ],
  );
}

/// Una fila de contrato: quién es, hasta cuándo, y qué hay que hacer.
class _Fila extends StatelessWidget {
  const _Fila({required this.contrato, required this.hoy});

  final Contrato contrato;
  final DiaDeNegocio hoy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final temporal = insigniaDeContrato(
      // 🚫 SIN INSIGNIA ANTES QUE CON UNA INVENTADA: un código que esta build no conozca
      // deja la fila sin etiqueta temporal, y el estatus de al lado sigue diciendo la
      // verdad. Una rama genérica pintaría «Vigente» sobre algo que no lo está.
      condicion: contrato.condicionTemporal ?? CondicionTemporalDeContrato.borrador,
      finEfectivo: contrato.finEfectivo,
      folioDelSucesor: contrato.folioDelSucesor,
      hoy: hoy,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(contrato.codigo, style: AppTypography.bodyStrong),
              Text(contrato.titulo, style: AppTypography.body),
              // 🚫 EL TONO NO SE DECIDE AQUÍ. Sale de `tonoDelEstatus`, que es el único
              // sitio: un `switch` propio volvió a pintar «Terminado» en gris cuando en
              // toda la aplicación es ROJO —terminar es una decisión con consecuencias—, y
              // lo cazó su candado.
              if (contrato.estatus case final e?)
                RisegStatusBadge(
                  label: e.nombre,
                  tone: tonoDelEstatus(contrato.estatusCrudo).tono,
                  icon: tonoDelEstatus(contrato.estatusCrudo).icono,
                ),
              if (temporal != null) temporal.pintar(),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            _vigencia(),
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
          // LA FECHA LÍMITE PARA AVISAR, que es la cláusula del papel y no una invención de
          // la pantalla: sale de `notice_days` y la calcula el servidor.
          if (contrato.fechaDeAviso case final aviso?)
            Text(
              'Hay que avisar antes del ${fechaDeNegocioCorta(aviso)}.',
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
        ],
      ),
    );
  }

  /// La vigencia **efectiva**: la que ya lleva dentro los convenios y la terminación.
  ///
  /// 🚫 **Un contrato sin fin no se enseña con un hueco en blanco:** un hueco se lee «no
  /// sé» donde hay que leer «para siempre».
  String _vigencia() {
    final inicio = contrato.inicio;

    if (inicio == null) return 'Sin fechas capturadas.';

    final fin = contrato.finEfectivo;

    return fin == null
        ? 'Desde el ${fechaDeNegocioCorta(inicio)}, sin término.'
        : 'Del ${fechaDeNegocioCorta(inicio)} al ${fechaDeNegocioCorta(fin)}.';
  }
}

/// El mismo aviso con icono que usan las otras secciones del expediente.
class _Aviso extends StatelessWidget {
  const _Aviso({required this.icono, required this.mensaje, this.accion});

  final IconData icono;
  final String mensaje;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: AppSizes.iconSm, color: colors.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              mensaje,
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ),
          if (accion != null) ...[
            const SizedBox(width: AppSpacing.sm),
            accion!,
          ],
        ],
      ),
    );
  }
}

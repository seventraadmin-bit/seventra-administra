/// **Las piezas de Personal**: la foto o las iniciales, la portada (azul, o gris si ya
/// no trabaja aquí), las etiquetas y las tarjetas del expediente.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/branding/fondo_azul_seventra.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/plantilla.dart';

// ===========================================================================
// Cuánto tiempo
// ===========================================================================

int _diasDelMes(int anio, int mes) => DateTime.utc(anio, mes + 1, 0).day;

/// «2 años 7 meses», «1 mes 19 días», «15 días»: lo que va de [desde] a [hasta], sin
/// contar [hasta]. Con calendario y no dividiendo días entre 30, para que el aniversario
/// caiga en su día.
String tiempoEntre(DiaDeNegocio desde, DiaDeNegocio hasta) {
  var anios = hasta.anio - desde.anio;
  var meses = hasta.mes - desde.mes;
  var dias = hasta.dia - desde.dia;

  if (dias < 0) {
    meses--;
    final (anio, mes) = hasta.mes == 1 ? (hasta.anio - 1, 12) : (hasta.anio, hasta.mes - 1);
    dias += _diasDelMes(anio, mes);
  }
  if (meses < 0) {
    anios--;
    meses += 12;
  }

  String de(int n, String uno, String varios) => '$n ${n == 1 ? uno : varios}';

  if (anios < 0) return '0 días';
  if (anios > 0) return [de(anios, 'año', 'años'), if (meses > 0) de(meses, 'mes', 'meses')].join(' ');
  if (meses > 0) return [de(meses, 'mes', 'meses'), if (dias > 0) de(dias, 'día', 'días')].join(' ');

  return de(dias, 'día', 'días');
}

/// La antigüedad del periodo vigente: el día de hoy cuenta.
String antiguedad(DiaDeNegocio ingreso, DiaDeNegocio hoy) => tiempoEntre(ingreso, hoy.masDias(1));

/// Lo que duró un periodo cerrado: el primero y el último día cuentan.
String duracion(DiaDeNegocio ingreso, DiaDeNegocio salida) =>
    tiempoEntre(ingreso, salida.masDias(1));

/// El próximo aniversario de [ingreso], contado desde [hoy]. Un 29 de febrero cae el 28
/// en los años que no son bisiestos.
DiaDeNegocio proximoAniversario(DiaDeNegocio ingreso, DiaDeNegocio hoy) {
  DiaDeNegocio en(int anio) =>
      DiaDeNegocio(anio, ingreso.mes, ingreso.dia.clamp(1, _diasDelMes(anio, ingreso.mes)));

  final esteAnio = en(hoy.anio);

  return esteAnio.diasDesde(hoy) > 0 ? esteAnio : en(hoy.anio + 1);
}

/// Los años cumplidos.
int edad(DiaDeNegocio nacimiento, DiaDeNegocio hoy) {
  final anios = hoy.anio - nacimiento.anio;
  final yaCumplio =
      hoy.mes > nacimiento.mes || (hoy.mes == nacimiento.mes && hoy.dia >= nacimiento.dia);

  return yaCumplio ? anios : anios - 1;
}

// ===========================================================================
// La foto
// ===========================================================================

/// La foto del empleado, redonda; mientras no hay foto o no se puede leer, sus iniciales.
///
/// Los bytes se guardan **por archivo**: reemplazar la foto cambia el id y se vuelve a
/// pedir, y volver a pintar la lista no la pide otra vez.
class FotoDeEmpleado extends StatefulWidget {
  const FotoDeEmpleado({
    required this.repositorio,
    required this.empresaId,
    required this.empleadoId,
    required this.nombre,
    required this.fotoId,
    this.lado = 44,
    this.borde,
    super.key,
  });

  final PersonalRepositorioHttp repositorio;
  final String empresaId;
  final String empleadoId;
  final String nombre;
  final String? fotoId;
  final double lado;

  /// Un aro alrededor: sobre la portada se ve mejor.
  final Color? borde;

  /// Sin tope no crece: una empresa tiene cientos de empleados, no millones.
  static final _leidas = <String, Uint8List?>{};

  @override
  State<FotoDeEmpleado> createState() => _FotoState();
}

class _FotoState extends State<FotoDeEmpleado> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  @override
  void didUpdateWidget(FotoDeEmpleado antes) {
    super.didUpdateWidget(antes);
    if (antes.fotoId != widget.fotoId) _leer();
  }

  Future<void> _leer() async {
    final fotoId = widget.fotoId;

    if (fotoId == null) {
      setState(() => _bytes = null);
      return;
    }
    if (FotoDeEmpleado._leidas.containsKey(fotoId)) {
      setState(() => _bytes = FotoDeEmpleado._leidas[fotoId]);
      return;
    }

    final leida = await widget.repositorio.foto(widget.empresaId, widget.empleadoId);
    final bytes = leida.when(ok: (a) => a.bytes, failure: (_) => null);

    FotoDeEmpleado._leidas[fotoId] = bytes;
    if (mounted && widget.fotoId == fotoId) setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final iniciales = InicialesRedondas(
      id: widget.empleadoId,
      nombre: widget.nombre,
      lado: widget.lado,
    );

    final dentro = switch (_bytes) {
      final b? => Image.memory(
        b,
        key: ValueKey(widget.fotoId),
        width: widget.lado,
        height: widget.lado,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => iniciales,
      ),
      null => iniciales,
    };

    return Container(
      width: widget.lado,
      height: widget.lado,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: widget.borde == null ? null : Border.all(color: widget.borde!, width: 3),
      ),
      child: ClipOval(child: dentro),
    );
  }
}

/// Las iniciales en un círculo de color. El color sale del id: siempre el mismo.
class InicialesRedondas extends StatelessWidget {
  const InicialesRedondas({
    required this.id,
    required this.nombre,
    required this.lado,
    super.key,
  });

  final String id;
  final String nombre;
  final double lado;

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final paleta = oscuro ? AppColors.categoricaDark : AppColors.categoricaLight;

    return Container(
      width: lado,
      height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: RisegIniciales.colorDe(id, paleta), shape: BoxShape.circle),
      child: Text(
        RisegIniciales.inicialesDe(nombre),
        style: AppTypography.bodyStrong.copyWith(
          color: oscuro ? AppColors.tinta : Colors.white,
          fontSize: lado * 0.36,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

// ===========================================================================
// La portada de una persona
// ===========================================================================

/// La portada del expediente: azul mientras trabaja aquí, **gris** cuando ya se fue.
class PortadaDePersona extends StatelessWidget {
  const PortadaDePersona({required this.child, required this.deBaja, super.key});

  final Widget child;
  final bool deBaja;

  static const _gris = ColorFilter.matrix([
    0.30, 0.55, 0.15, 0, 0, //
    0.30, 0.55, 0.15, 0, 0, //
    0.30, 0.55, 0.15, 0, 8, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    const radio = BorderRadius.all(Radius.circular(20));

    const fondo = FondoAzulSeventra(anchoDeLaPalomita: 330, child: SizedBox.expand());

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radio,
        boxShadow: [
          BoxShadow(
            color: AppColors.tinta.withValues(alpha: 0.22),
            blurRadius: 34,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radio,
        child: Stack(
          children: [
            Positioned.fill(
              child: deBaja ? const ColorFiltered(colorFilter: _gris, child: fondo) : fondo,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xxl,
                vertical: AppSpacing.xl,
              ),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Etiquetas
// ===========================================================================

enum TonoDeEtiqueta { azul, ambar, gris, verde, rojo }

/// «Guardia», «Sin asignar», «Renuncia».
class Etiqueta extends StatelessWidget {
  const Etiqueta(this.texto, {this.tono = TonoDeEtiqueta.azul, super.key});

  final String texto;
  final TonoDeEtiqueta tono;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (tinta, fondo) = switch (tono) {
      TonoDeEtiqueta.azul => (colors.accentText, colors.accentSoftBg),
      TonoDeEtiqueta.ambar => (colors.warning, colors.warningBg),
      TonoDeEtiqueta.gris => (colors.neutralText, colors.neutralBg),
      TonoDeEtiqueta.verde => (colors.success, colors.successBg),
      TonoDeEtiqueta.rojo => (colors.error, colors.errorBg),
    };

    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: fondo, borderRadius: AppRadius.fullRadius),
        child: Text(
          texto,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.body.copyWith(color: tinta, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// El motivo de una baja: **ámbar si avisa al recontratar** (abandono, inasistencias),
/// gris si no. Lo decide el catálogo de motivos, no la pantalla.
class EtiquetaDeMotivo extends StatelessWidget {
  const EtiquetaDeMotivo(this.motivo, {required this.avisa, super.key});

  final String motivo;
  final bool avisa;

  @override
  Widget build(BuildContext context) =>
      Etiqueta(motivo, tono: avisa ? TonoDeEtiqueta.ambar : TonoDeEtiqueta.gris);
}

// ===========================================================================
// Las tarjetas del expediente
// ===========================================================================

/// Una tarjeta blanca con su icono en un círculo azul suave.
class TarjetaConIcono extends StatelessWidget {
  const TarjetaConIcono({
    required this.icono,
    required this.titulo,
    required this.child,
    this.subtitulo,
    this.derecha,
    super.key,
  });

  final IconData icono;
  final String titulo;
  final String? subtitulo;
  final Widget? derecha;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: AppSpacing.md,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: colors.accentSoftBg, shape: BoxShape.circle),
                child: Icon(icono, size: 21, color: colors.accentText),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: AppTypography.heading3),
                    if (subtitulo case final s?)
                      Text(s, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                  ],
                ),
              ),
              if (derecha case final d?) d,
            ],
          ),
          Divider(height: AppSpacing.xl, color: colors.borderSubtle),
          child,
        ],
      ),
    );
  }
}

/// Un dato con su nombre encima: «CURP / RILC940914HNLSGR08».
typedef Dato = ({String nombre, String valor});

/// Los datos en dos columnas, cada uno con su raya debajo.
class DatosEnDosColumnas extends StatelessWidget {
  const DatosEnDosColumnas(this.datos, {super.key});

  final List<Dato> datos;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    Widget celda(Dato? d) => d == null
        ? const SizedBox.shrink()
        : Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.borderSubtle)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.nombre, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                SelectableText(d.valor, style: AppTypography.body),
              ],
            ),
          );

    return LayoutBuilder(
      builder: (context, caja) {
        final columnas = caja.maxWidth < 420 ? 1 : 2;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < datos.length; i += columnas)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xl,
                children: [
                  for (var j = 0; j < columnas; j++)
                    Expanded(child: celda(i + j < datos.length ? datos[i + j] : null)),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// Lo que a quien mira no le toca ver: un recuadro punteado con candado.
class DatosProtegidos extends StatelessWidget {
  const DatosProtegidos({required this.titulo, required this.detalle, super.key});

  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(color: colors.borderInteractive),
      ),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Icon(Icons.lock_outline, color: colors.textMuted),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: AppTypography.bodyStrong),
                Text(detalle, style: AppTypography.body.copyWith(color: colors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// «🔒 El sueldo sólo lo ve quien tiene el permiso de sueldos.»
class NotaConCandado extends StatelessWidget {
  const NotaConCandado(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppSpacing.xs,
    children: [
      Icon(Icons.lock_outline, size: 16, color: context.colors.textMuted),
      Expanded(
        child: Text(
          texto,
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ),
    ],
  );
}

/// El nombre en negritas y «No. 17» debajo.
class NombreYNumero extends StatelessWidget {
  const NombreYNumero(this.nombre, this.numero, {super.key});

  final String nombre;
  final int numero;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      // Dos renglones: el nombre completo se lee entero (ronda del 17-dic-2026: salía cortado).
      Text(nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.bodyStrong),
      Text(
        'No. $numero',
        style: AppTypography.caption.copyWith(color: context.colors.textMuted),
      ),
    ],
  );
}

/// Arriba lo principal, abajo en gris lo que lo acompaña.
class ArribaYAbajo extends StatelessWidget {
  const ArribaYAbajo(this.arriba, this.abajo, {super.key});

  final String arriba;
  final String? abajo;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(arriba, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body),
      if (abajo case final a? when a.isNotEmpty)
        Text(
          a,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
    ],
  );
}

/// Lo que dice dónde trabaja alguien en la lista: el servicio y su municipio, la
/// sucursal, o «Sin asignar» en ámbar.
Widget dondeTrabajaEnLista(EmpleadoDeLaLista e) => switch (e.dondeTrabaja) {
  final donde? => ArribaYAbajo(
    donde,
    e.servicio != null ? e.dondeQueda : 'Administrativo',
  ),
  null => const Etiqueta('Sin asignar', tono: TonoDeEtiqueta.ambar),
};

// ===========================================================================
// Al mes o por día
// ===========================================================================

/// «$12,000.00» o «$500.00 por día»: el sueldo de un tramo, sin el bono.
String sueldoDelTramo(TramoDeSueldo t) => t.porDia
    ? '${importeEnPantalla(t.diarioMenores, t.moneda)} por día'
    : importeEnPantalla(t.mensualMenores, t.moneda);

/// **Al mes o por día** (dueño, 18-dic-2026): casi siempre se acuerda al mes; a quien trabaja
/// fines de semana se le puede pagar por día. Va arriba del campo del sueldo.
class ComoSeLePaga extends StatelessWidget {
  const ComoSeLePaga({required this.prefijo, required this.porDia, required this.alCambiar, super.key});

  final String prefijo;
  final bool porDia;
  final ValueChanged<bool> alCambiar;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Segmentos(
      children: [
        Segmento(
          key: Key('$prefijo-al-mes'),
          texto: 'Sueldo al mes',
          marcado: !porDia,
          alPulsar: () => alCambiar(false),
        ),
        Segmento(
          key: Key('$prefijo-por-dia'),
          texto: 'Pago por día',
          marcado: porDia,
          alPulsar: () => alCambiar(true),
        ),
      ],
    ),
  );
}

/// La etiqueta del campo y lo que dice si falta.
String etiquetaDelSueldo(bool porDia) => porDia ? 'Pago por día' : 'Sueldo al mes';
String faltaElSueldo(bool porDia) => porDia ? 'Escribe cuánto gana por día.' : 'Escribe cuánto gana al mes.';

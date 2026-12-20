/// Lo común de las pantallas de **Activos** (9A): los permisos, el icono de cada familia y la
/// etiqueta de dónde está.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../personal/web/presentation/dialogos_de_nomina.dart' show diaDePagoCorto;
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/activos_repositorio_http.dart';
import '../modelos/activo.dart';

/// `sáb 8/ene`, y con el año si no es éste: `sáb 8/ene/2028`. Lo que vence o se renueva
/// suele caer en otro año, y sin él no se sabe cuál.
String diaDeActivo(DiaDeNegocio d) =>
    d.anio == DiaDeNegocio.hoy().anio ? diaDePagoCorto(d) : '${diaDePagoCorto(d)}/${d.anio}';

/// Ver ya se dio por hecho al abrir la pestaña.
typedef PermisosDeActivos = ({bool crear, bool modificar, bool operar, bool archivar, bool cancelar});

const PermisosDeActivos sinPermisosDeActivos = (
  crear: false,
  modificar: false,
  operar: false,
  archivar: false,
  cancelar: false,
);

/// Lo que los cuadros de un activo necesitan.
typedef DondeActivo = ({ActivosRepositorioHttp repositorio, String empresaId, GuardiaDeSalida guardia});

IconData iconoDeFamilia(FamiliaDeActivo f) => switch (f) {
  FamiliaDeActivo.vehiculo => Icons.directions_car_outlined,
  FamiliaDeActivo.maquinaria => Icons.precision_manufacturing_outlined,
  FamiliaDeActivo.herramienta => Icons.handyman_outlined,
  FamiliaDeActivo.computo => Icons.laptop_outlined,
  FamiliaDeActivo.celular => Icons.smartphone_outlined,
  FamiliaDeActivo.linea => Icons.sim_card_outlined,
  FamiliaDeActivo.mobiliario => Icons.chair_outlined,
  FamiliaDeActivo.proteccion => Icons.health_and_safety_outlined,
  FamiliaDeActivo.radio => Icons.settings_input_antenna,
  FamiliaDeActivo.arma => Icons.shield_outlined,
  FamiliaDeActivo.uniforme => Icons.checkroom_outlined,
  FamiliaDeActivo.medico => Icons.medical_services_outlined,
  FamiliaDeActivo.camara => Icons.videocam_outlined,
  FamiliaDeActivo.otro => Icons.inventory_2_outlined,
};

IconData iconoDeDonde(DondeEsta d) => switch (d) {
  DondeEsta.persona => Icons.person_outline,
  DondeEsta.servicio => Icons.work_outline,
  DondeEsta.sucursal => Icons.warehouse_outlined,
  DondeEsta.fuera => Icons.build_outlined,
};

/// El icono de la familia en un cuadro azul suave.
class IconoDeActivo extends StatelessWidget {
  const IconoDeActivo(this.familia, {this.lado = 38, super.key});

  final FamiliaDeActivo familia;
  final double lado;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(color: colors.accentSoftBg, borderRadius: AppRadius.mdRadius),
      child: Icon(iconoDeFamilia(familia), size: lado * 0.55, color: colors.accentText),
    );
  }
}

/// «Con alguien», «En bodega», «Fuera», «Resguardo sin firmar» o «Dado de baja».
class EtiquetaDeActivo extends StatelessWidget {
  const EtiquetaDeActivo({required this.donde, required this.baja, super.key});

  final Tenencia? donde;
  final BajaDeActivo? baja;

  @override
  Widget build(BuildContext context) => switch ((donde, baja)) {
    (_, final b?) => Etiqueta(b.motivo.nombre, tono: TonoDeEtiqueta.gris),
    (Tenencia(resguardo: ResguardoCorto(firmado: false)), _) =>
      const Etiqueta('Resguardo sin firmar', tono: TonoDeEtiqueta.ambar),
    (Tenencia(donde: DondeEsta.persona || DondeEsta.servicio), _) => const Etiqueta('Con alguien'),
    (Tenencia(donde: DondeEsta.sucursal), _) => const Etiqueta('En bodega', tono: TonoDeEtiqueta.gris),
    (Tenencia(donde: DondeEsta.fuera), _) => const Etiqueta('Fuera', tono: TonoDeEtiqueta.ambar),
    _ => const Etiqueta('—', tono: TonoDeEtiqueta.gris),
  };
}

/// «1 activo», «5 activos».
String cuantosDe(int n, String uno, String varios) => n == 1 ? '1 $uno' : '$n $varios';

/// Una pastilla redonda que se elige: las de estado en tinta, las de tipo en azul.
class Pastilla extends StatelessWidget {
  const Pastilla({
    required this.texto,
    required this.elegida,
    required this.alPulsar,
    this.azul = false,
    super.key,
  });

  final String texto;
  final bool elegida;
  final VoidCallback alPulsar;
  final bool azul;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fondo = azul ? colors.accent : AppColors.tinta;

    return Semantics(
      button: true,
      selected: elegida,
      child: Material(
        color: elegida ? fondo : colors.surface,
        shape: StadiumBorder(side: BorderSide(color: elegida ? fondo : colors.borderSubtle)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: elegida ? null : alPulsar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
            child: Text(
              texto,
              style: AppTypography.bodyStrong.copyWith(color: elegida ? Colors.white : colors.textPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

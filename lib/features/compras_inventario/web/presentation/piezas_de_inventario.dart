/// Lo común de las pantallas de **Compras e inventario** (10A): los permisos, el icono de cada
/// categoría y la etiqueta de cómo está un artículo contra su mínimo.
library;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart' show BotonDePortada;
import '../../../personal/web/presentation/dialogos_de_nomina.dart' show diaDePagoCorto;
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/compras_inventario_repositorio_http.dart';
import '../modelos/inventario.dart';

/// Ver ya se dio por hecho al abrir la pestaña.
typedef PermisosDeInventario = ({bool crear, bool corregir, bool archivar, bool ajustar});

const PermisosDeInventario sinPermisosDeInventario = (crear: false, corregir: false, archivar: false, ajustar: false);

typedef PermisosDeCompras = ({bool registrar, bool corregir, bool cancelar});

const PermisosDeCompras sinPermisosDeCompras = (registrar: false, corregir: false, cancelar: false);

/// Lo que los cuadros necesitan.
typedef DondeInventario = ({ComprasInventarioRepositorioHttp repositorio, String empresaId, GuardiaDeSalida guardia});

/// `sáb 8/ene`, y con el año si no es éste.
String diaDeInventario(DiaDeNegocio d) =>
    d.anio == DiaDeNegocio.hoy().anio ? diaDePagoCorto(d) : '${diaDePagoCorto(d)}/${d.anio}';

/// Cada empresa nombra sus categorías: el icono y el color salen de lo que dice el nombre.
({IconData icono, Color color}) aspectoDeCategoria(String nombre) {
  final n = nombre.toLowerCase();
  bool tiene(List<String> palabras) => palabras.any(n.contains);

  return switch (n) {
    _ when tiene(['uniform', 'ropa', 'calzado', 'playera', 'vestu']) => (icono: Icons.checkroom_outlined, color: const Color(0xFF2459A0)),
    _ when tiene(['limpi', 'aseo', 'higien', 'químic', 'quimic']) => (icono: Icons.cleaning_services_outlined, color: const Color(0xFF0F6E7A)),
    _ when tiene(['protec', 'segur', 'epp']) => (icono: Icons.health_and_safety_outlined, color: const Color(0xFF1E7F45)),
    _ when tiene(['refacc', 'herram', 'ferret', 'manten', 'tornill']) => (icono: Icons.handyman_outlined, color: const Color(0xFF8A4B08)),
    _ when tiene(['papel', 'oficina', 'tóner', 'toner']) => (icono: Icons.description_outlined, color: const Color(0xFF6B4FA0)),
    _ when tiene(['comida', 'cafet', 'alimen', 'bebid']) => (icono: Icons.local_cafe_outlined, color: const Color(0xFFA0442E)),
    _ when tiene(['médic', 'medic', 'botiq', 'salud']) => (icono: Icons.medical_services_outlined, color: const Color(0xFFB3261E)),
    _ => (icono: Icons.inventory_2_outlined, color: const Color(0xFF6B6156)),
  };
}

/// El icono de la categoría en un cuadro de su color, suave.
class IconoDeCategoria extends StatelessWidget {
  const IconoDeCategoria(this.categoria, {this.lado = 38, this.sobreAzul = false, super.key});

  final String categoria;
  final double lado;

  /// En la portada azul: blanco sobre vidrio.
  final bool sobreAzul;

  @override
  Widget build(BuildContext context) {
    final a = aspectoDeCategoria(categoria);

    return Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(
        color: sobreAzul ? Colors.white.withValues(alpha: 0.14) : a.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(lado * 0.27),
      ),
      child: Icon(a.icono, size: lado * 0.56, color: sobreAzul ? Colors.white : a.color),
    );
  }
}

/// «Bien», «Bajo el mínimo», «Talla 27 bajo el mínimo», «Sin mínimo» o «Archivado».
class EtiquetaDeArticulo extends StatelessWidget {
  const EtiquetaDeArticulo({required this.estado, this.tallasBajo = const [], this.archivado = false, super.key});

  final EstadoDeArticulo estado;

  /// «27 · Bodega Matriz».
  final List<String> tallasBajo;
  final bool archivado;

  @override
  Widget build(BuildContext context) {
    if (archivado) return const Etiqueta('Archivado', tono: TonoDeEtiqueta.gris);

    return switch (estado) {
      EstadoDeArticulo.bien => const Etiqueta('Bien', tono: TonoDeEtiqueta.verde),
      EstadoDeArticulo.bajoElMinimo => const Etiqueta('Bajo el mínimo', tono: TonoDeEtiqueta.rojo),
      EstadoDeArticulo.tallaBajoElMinimo => Etiqueta(
        switch (tallasBajo.map((t) => t.split(' · ').first).toSet().toList()) {
          [final una] => 'Talla $una bajo el mínimo',
          final varias when varias.length > 1 => '${varias.length} tallas bajo el mínimo',
          _ => 'Una talla bajo el mínimo',
        },
        tono: TonoDeEtiqueta.ambar,
      ),
      EstadoDeArticulo.sinMinimo => const Etiqueta('Sin mínimo', tono: TonoDeEtiqueta.gris),
    };
  }
}

/// Una opción del menú «⋯ Más» de la portada.
typedef OpcionDeMas = ({String llave, String texto, IconData icono, VoidCallback alPulsar});

/// «⋯ Más» en la portada azul, con sus opciones; nada si no hay ninguna.
class MasDePortada extends StatelessWidget {
  const MasDePortada({required this.opciones, super.key});

  final List<OpcionDeMas> opciones;

  @override
  Widget build(BuildContext context) => opciones.isEmpty
      ? const SizedBox.shrink()
      : PopupMenuButton<int>(
          tooltip: 'Más',
          onSelected: (i) => opciones[i].alPulsar(),
          itemBuilder: (context) => [
            for (final (i, o) in opciones.indexed)
              PopupMenuItem(
                key: Key(o.llave),
                value: i,
                child: Row(spacing: AppSpacing.sm, children: [Icon(o.icono, size: 18), Flexible(child: Text(o.texto))]),
              ),
          ],
          child: IgnorePointer(child: BotonDePortada(texto: '⋯ Más', contorno: true, alPulsar: () {})),
        );
}

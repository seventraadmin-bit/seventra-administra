/// Las plantillas con las que se empieza una invitación (E5).
///
/// **Son un punto de partida y nada más:** marcan casillas, y quien invita las cambia. No
/// se guardan, no viajan al servidor y no quedan ligadas a la persona.
///
/// ## Por qué vive aquí y no en Usuarios
///
/// Porque para armar una plantilla hay que conocer códigos del catálogo, y ninguna
/// feature puede: es la regla que `apartados_web.dart` cumple para el resto.
///
/// ## Los protegidos nunca entran
///
/// Se reciben los permisos **ya filtrados** por quien llama —ordinarios y de módulos que
/// ya están en la web—, así que una plantilla sólo puede quitar de ahí, nunca añadir.
library;

import '../../core/company/permiso_company.dart';

enum PlantillaDePermisos {
  comercial('Comercial'),
  soloConsulta('Solo consulta'),
  ninguna('Ninguna');

  const PlantillaDePermisos(this.nombre);

  final String nombre;

  /// Los que deja marcados, de entre [elegibles].
  Set<String> marcadosDe(Map<String, String?> elegibles) => switch (this) {
    // PRECIOS Y EVENTUALES SE QUEDAN SIN MARCAR. Los dos mueven dinero —uno cambia lo
    // que se cobra y el otro cobra y paga—, y eso lo marca una persona a conciencia.
    PlantillaDePermisos.comercial => {
      for (final MapEntry(key: codigo, value: modulo) in elegibles.entries)
        if (modulo == ModuloCompany.clientsServices &&
            codigo != PermisoCompany.clientsServicesPricingManage &&
            !codigo.startsWith('servicios_eventuales.'))
          codigo,
    },

    // LA AUDITORÍA NO ENTRA aunque sólo se consulte: enseña quién hizo qué, y eso no es
    // lo que pide quien marca «Solo consulta».
    PlantillaDePermisos.soloConsulta => {
      for (final codigo in elegibles.keys)
        if ((codigo.endsWith('.read') || codigo.endsWith('.ver')) &&
            codigo != PermisoCompany.companyAuditRead)
          codigo,
    },

    PlantillaDePermisos.ninguna => const {},
  };

  /// Los que se enseñan sin abrir la lista completa.
  ///
  /// «Cambiar precios» sale en Comercial **aunque no esté marcado**: es la pregunta que
  /// se hace quien la elige.
  List<String> resumenDe(Map<String, String?> elegibles) => switch (this) {
    PlantillaDePermisos.comercial => [
      for (final codigo in const [
        PermisoCompany.clientsServicesRead,
        PermisoCompany.clientsServicesManage,
        PermisoCompany.clientsServicesPricingManage,
      ])
        if (elegibles.containsKey(codigo)) codigo,
    ],
    PlantillaDePermisos.soloConsulta => marcadosDe(elegibles).toList(),
    PlantillaDePermisos.ninguna => const [],
  };
}

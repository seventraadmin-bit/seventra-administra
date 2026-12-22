/// Lo común de las pantallas de **Eventuales** (12A): los permisos, cómo se dicen la fecha y la hora y la etiqueta
/// de cómo va un evento.
library;

import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../personal/web/presentation/piezas_de_personal.dart';
import '../datos/eventuales_repositorio_http.dart';
import '../modelos/eventos.dart';

/// Ver ya se dio por hecho al abrir la pestaña. Corregir también agrega y quita personal y costos; pagar es pagar al
/// personal y los costos; revertir, deshacer esos pagos (12B).
typedef PermisosDeEventos = ({
  bool registrar,
  bool corregir,
  bool cancelar,
  bool cobrar,
  bool facturar,
  bool pagar,
  bool revertirPago,
});

const PermisosDeEventos sinPermisosDeEventos = (
  registrar: false,
  corregir: false,
  cancelar: false,
  cobrar: false,
  facturar: false,
  pagar: false,
  revertirPago: false,
);

/// Lo que los cuadros necesitan.
typedef DondeEventos = ({EventualesRepositorioHttp repositorio, String empresaId, GuardiaDeSalida guardia});

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// `sáb 26/dic`, y con el año si no es éste.
String diaDeEvento(DateTime t) {
  final base = '${_dias[t.weekday - 1]} ${t.day}/${_meses[t.month - 1]}';

  return t.year == DiaDeNegocio.hoy().anio ? base : '$base/${t.year}';
}

/// `17:00`.
String horaDeEvento(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// `sáb 26/dic 17:00 a dom 27/dic 07:00`; si es el mismo día, `sáb 26/dic 17:00 a 23:00`.
String cuandoDeEvento(DateTime inicia, DateTime termina) {
  final mismoDia = inicia.year == termina.year && inicia.month == termina.month && inicia.day == termina.day;

  return '${diaDeEvento(inicia)} ${horaDeEvento(inicia)} a '
      '${mismoDia ? '' : '${diaDeEvento(termina)} '}${horaDeEvento(termina)}';
}

/// `14 horas`, `1 día y 2 horas`.
String duracionDeEvento(DateTime inicia, DateTime termina) {
  final minutos = termina.difference(inicia).inMinutes;
  final (dias, horas, resto) = (minutos ~/ 1440, minutos % 1440 ~/ 60, minutos % 60);
  String de(int n, String una, String varias) => n == 1 ? '1 $una' : '$n $varias';

  final partes = [
    if (dias > 0) de(dias, 'día', 'días'),
    if (horas > 0) de(horas, 'hora', 'horas'),
    if (resto > 0) '$resto min',
  ];

  return switch (partes.length) {
    0 => '0 horas',
    1 => partes.single,
    _ => '${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}',
  };
}

/// La etiqueta del estado: «Próximo», «En curso», «Terminado · cobrado», «Terminado · falta cobrar».
({String texto, TonoDeEtiqueta tono}) estadoDeEvento(Evento e) => switch (e.estado) {
  EstadoDeEvento.cancelado => (texto: 'Cancelado', tono: TonoDeEtiqueta.gris),
  EstadoDeEvento.proximo => (texto: 'Próximo', tono: TonoDeEtiqueta.azul),
  EstadoDeEvento.enCurso => (texto: 'En curso', tono: TonoDeEtiqueta.ambar),
  EstadoDeEvento.terminado when e.faltaMenores > 0 => (texto: 'Terminado · falta cobrar', tono: TonoDeEtiqueta.ambar),
  EstadoDeEvento.terminado => (texto: 'Terminado · cobrado', tono: TonoDeEtiqueta.verde),
};

/// `de fuera · con factura`, `cliente`.
String quienEsDeEvento(Evento e) => [
  if (e.quien.deFuera) 'de fuera' else 'cliente',
  if (e.llevaFactura) e.conFactura ? 'facturado' : 'con factura',
].join(' · ');

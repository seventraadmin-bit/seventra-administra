import '../../../comercial/web/modelos/cobro.dart';
import '../../../comercial/web/modelos/condicion_comercial.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

/// `3 horas`, `1 hora`, `1 h 30 min`, `45 min`.
String tiempoEnPantalla(int minutos) {
  final (horas, resto) = (minutos ~/ 60, minutos % 60);

  return switch ((horas, resto)) {
    (0, _) => '$resto min',
    (1, 0) => '1 hora',
    (_, 0) => '$horas horas',
    _ => '$horas h $resto min',
  };
}

/// Los minutos en horas: `1.5`, `0.25`, `2`.
String _enHoras(int minutos) {
  final texto = (minutos / 60).toStringAsFixed(2);

  return texto.replaceFirst(RegExp(r'\.?0+$'), '');
}

String _horas(int minutos) => '${_enHoras(minutos)} ${minutos == 60 ? 'hora' : 'horas'}';

/// Si nadie cubrió ese día. **Se cobra por día**: la cuenta es la del día, no la de las personas.
bool _diaSinCubrir(FaltaDelDocumento f) => f.minutos == null && f.personas == f.elementos;

/// `No se cubrió el día`, `1 de 2 personas, el día completo` o `1 persona, 3 horas`.
String queFalto(FaltaDelDocumento f) => switch (f.minutos) {
  _ when _diaSinCubrir(f) => 'No se cubrió el día',
  null => '${f.personas} de ${f.elementos} personas, el día completo',
  final m => '${f.personas} ${f.personas == 1 ? 'persona' : 'personas'}, ${tiempoEnPantalla(m)}',
};

/// De dónde sale el descuento, **con los números del servidor**: aquí sólo se escriben.
///
/// Son una o dos frases: la tolerancia, si la hubo, y la división. El monto fijo no trae su
/// tarifa en la respuesta, y se dice que es la pactada en lugar de despejarla.
List<String> cuentaDeLaFalta(FaltaDelDocumento f) {
  final minutos = f.minutos;
  final cobrados = f.minutosCobrados ?? 0;
  final tolerancia = f.toleranciaMinutos ?? 0;
  final personas = f.personas == 1 ? '' : ' × ${f.personas} personas';
  final total = f.modo == ModoDeCotizacion.totalMensual;
  final precio =
      '${importeEnPantalla(f.precioMenores, f.moneda)}'
      '${total ? ' ÷ ${f.elementos}' : ''}';

  return [
    if (minutos != null && tolerancia > 0)
      cobrados == 0
          ? '${tiempoEnPantalla(minutos)}: entra en los ${tiempoEnPantalla(tolerancia)} de '
                'tolerancia'
          : '${tiempoEnPantalla(minutos)} − ${tiempoEnPantalla(tolerancia)} de tolerancia '
                '= ${_horas(cobrados)}',
    if (minutos == null || cobrados > 0)
      switch (f.regla) {
        TipoDeDescuento.porDia when _diaSinCubrir(f) =>
          '${importeEnPantalla(f.precioMenores * (total ? 1 : f.elementos), f.moneda)} '
              'del mes ÷ 30 días',
        TipoDeDescuento.porDia => '$precio ÷ 30$personas',
        TipoDeDescuento.porHora => '$precio ÷ 720 horas × ${_enHoras(cobrados)}$personas',
        TipoDeDescuento.montoFijo =>
          minutos == null
              ? 'El monto por día que pactaste$personas'
              : 'El monto por hora que pactaste × ${_enHoras(cobrados)}$personas',
      },
  ];
}

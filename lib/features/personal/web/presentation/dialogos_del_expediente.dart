/// **Capturar en el expediente** (Personal 7A): corregir sus datos, su domicilio, una
/// evaluación, un documento y su banco. Cada uno devuelve `true` si quedó, y el expediente
/// vuelve a leer lo que cambió.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/captura.dart';
import '../modelos/plantilla.dart';
import 'piezas_de_captura.dart';
import 'piezas_de_personal.dart';

/// De quién es el expediente y con qué se guarda.
typedef DondeCaptura = ({
  PersonalRepositorioHttp repositorio,
  String empresaId,
  GuardiaDeSalida guardia,
  String empleadoId,
  String personaId,
  String nombre,

  /// «No. 49 · Guardia».
  String rotulo,
});

Future<bool?> mostrarCorregirDatos(
  BuildContext context, {
  required DondeCaptura donde,
  required DatosDeLaPersona persona,
  required bool protegidos,
}) => mostrarCuadro(context, _Corregir(donde: donde, persona: persona, protegidos: protegidos));

Future<bool?> mostrarDomicilio(
  BuildContext context, {
  required DondeCaptura donde,
  required Domicilio? actual,
}) => mostrarCuadro(context, _Domicilio(donde: donde, actual: actual));

Future<bool?> mostrarEvaluacion(
  BuildContext context, {
  required DondeCaptura donde,
  required TipoDeEvaluacion tipo,
  SelectorDeArchivo elegir = elegirArchivo,
}) => mostrarCuadro(context, _Evaluacion(donde: donde, tipo: tipo, elegir: elegir));

Future<bool?> mostrarAdjuntarDocumento(
  BuildContext context, {
  required DondeCaptura donde,
  required List<TipoDeDocumento> tipos,
  required List<DocumentoDelEmpleado> vigentes,
  SelectorDeArchivo elegir = elegirArchivo,
}) => mostrarCuadro(
  context,
  _Documento(donde: donde, tipos: tipos, vigentes: vigentes, elegir: elegir),
);

Future<bool?> mostrarBanco(BuildContext context, {required DondeCaptura donde}) =>
    mostrarCuadro(context, _Banco(donde: donde));

/// El encabezado del lado azul: su foto o sus iniciales, qué se hace y de quién.
List<Widget> _quien(DondeCaptura d, String que, {IconData? icono}) => [
  if (icono case final i?)
    IconoClaro(i)
  else
    InicialesRedondas(id: d.empleadoId, nombre: d.nombre, lado: 64),
  const SizedBox(height: AppSpacing.lg),
  RotuloClaro(que),
  Text(d.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
  TextoClaro(d.rotulo),
  const SizedBox(height: AppSpacing.lg),
];

Widget _campo(
  String llave,
  String etiqueta,
  TextEditingController c,
  VoidCallback alCambiar, {
  String? falta,
  String? pista,
  TextInputType? teclado,
  List<TextInputFormatter>? formato,
  int maxLines = 1,
}) => RisegTextField(
  key: Key(llave),
  label: etiqueta,
  controller: c,
  errorText: falta,
  hint: pista,
  keyboardType: teclado,
  inputFormatters: formato,
  maxLines: maxLines,
  helperMaxLines: 3,
  onChanged: (_) => alCambiar(),
);

// ===========================================================================
// Corregir datos
// ===========================================================================

class _Corregir extends StatefulWidget {
  const _Corregir({required this.donde, required this.persona, required this.protegidos});

  final DondeCaptura donde;
  final DatosDeLaPersona persona;
  final bool protegidos;

  @override
  State<_Corregir> createState() => _CorregirState();
}

class _CorregirState extends State<_Corregir>
    with DeclaraSuTrabajoSinGuardar<_Corregir>, CuadroQueGuarda {
  DatosDeLaPersona get _p => widget.persona;
  bool get _ve => widget.protegidos;

  late final _nombres = TextEditingController(text: _p.nombres);
  late final _paterno = TextEditingController(text: _p.apellidoPaterno);
  late final _materno = TextEditingController(text: _p.apellidoMaterno);
  late final _nacionalidad = TextEditingController(text: _p.nacionalidad);

  // SIN EL PERMISO, VACÍOS: escribir los cambia; dejarlos vacíos los deja como estaban.
  late final _curp = TextEditingController(text: _ve ? _p.curp : null);
  late final _rfc = TextEditingController(text: _ve ? _p.rfc : null);
  late final _nss = TextEditingController(text: _ve ? _p.nss : null);
  late final _telefono = TextEditingController(text: _ve ? _p.telefono : null);
  late final _correo = TextEditingController(text: _ve ? _p.correo : null);

  late final _emergencia = TextEditingController(text: _p.emergenciaNombre);
  late final _emergenciaTel = TextEditingController(text: _p.emergenciaTelefono);
  late final _parentesco = TextEditingController(text: _p.emergenciaParentesco);
  final _motivo = TextEditingController();
  late String _sexo = _p.sexo;
  late String _estadoCivil = _p.estadoCivil;
  late DiaDeNegocio _nacimiento = _p.nacimiento;

  late final String _alAbrir = _escrito;

  List<TextEditingController> get _campos => [
    _nombres,
    _paterno,
    _materno,
    _nacionalidad,
    _curp,
    _rfc,
    _nss,
    _telefono,
    _correo,
    _emergencia,
    _emergenciaTel,
    _parentesco,
    _motivo,
  ];

  String get _escrito =>
      [for (final c in _campos) c.text, _sexo, _estadoCivil, _nacimiento.enTexto].join('|');

  @override
  void initState() {
    super.initState();
    _alAbrir;
  }

  @override
  void dispose() {
    for (final c in _campos) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'corregir';

  @override
  String get queSePierde => 'la corrección de ${widget.donde.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  Map<String, String> get _faltas {
    final f = <String, String>{};

    if (_nombres.text.trim().isEmpty) f['nombres'] = 'Escribe su nombre.';
    if (_paterno.text.trim().isEmpty) f['paterno'] = 'Escribe su apellido paterno.';

    // Con el permiso se ven y no se pueden vaciar: el servidor los exige para contratar.
    for (final (llave, c, valido, que, sinVaciar) in [
      ('curp', _curp, curpValida, 'La CURP tiene 18 letras y números.', 'Escribe su CURP.'),
      ('rfc', _rfc, rfcValido, 'El RFC tiene 12 o 13 letras y números.', 'Escribe su RFC.'),
      ('nss', _nss, nssValido, 'El NSS tiene 11 números.', 'Escribe su NSS.'),
    ]) {
      if (c.text.trim().isNotEmpty && !valido(c.text)) {
        f[llave] = que;
      } else if (_ve && c.text.trim().isEmpty) {
        f[llave] = sinVaciar;
      }
    }

    if (edadEn(_nacimiento, DiaDeNegocio.hoy()) < edadMinima) {
      f['nacimiento'] = 'Tiene que tener al menos $edadMinima años.';
    }

    return f;
  }

  @override
  bool get listo => _faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final r = await d.repositorio.corregirPersona(
      d.empresaId,
      d.personaId,
      PersonaPorGuardar(
        nombres: _nombres.text,
        apellidoPaterno: _paterno.text,
        apellidoMaterno: _materno.text,
        sexo: _sexo,
        nacimiento: _nacimiento,
        estadoCivil: _estadoCivil,
        nacionalidad: _nacionalidad.text,
        curp: _curp.text,
        rfc: _rfc.text,
        nss: _nss.text,
        telefono: _telefono.text,
        correo: _correo.text,
        emergenciaNombre: _emergencia.text,
        emergenciaTelefono: _emergenciaTel.text,
        emergenciaParentesco: _parentesco.text,
        // LAS NOTAS NO SE TOCAN AQUÍ, pero corregir reemplaza a la persona entera: van las
        // que ya tenía, más el motivo si se escribió uno.
        notas: [
          if (_p.notas case final n? when n.trim().isNotEmpty) n.trim(),
          if (_motivo.text.trim().isNotEmpty)
            '${fechaDeNegocioCorta(DiaDeNegocio.hoy())}: ${_motivo.text.trim()}',
        ].join('\n'),
      ),
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = conFaltas ? _faltas : const <String, String>{};
    void cambio() => setState(() {});
    final pista = _ve ? null : 'Escribe sólo si lo quieres cambiar';

    return cuadroDeDosLados(
      titulo: 'Corregir datos',
      boton: 'Guardar cambios',
      alAzul: [
        ..._quien(widget.donde, 'Corregir datos de'),
        if (!_ve)
          const Vidrio(
            'No ves sus datos protegidos',
            valor: 'CURP, RFC, NSS, teléfono y correo',
            nota:
                'Aparecen vacíos. Si escribes algo, lo cambias; si los dejas vacíos, se '
                'quedan como estaban.',
          ),
      ],
      cuerpo: [
        const TituloDeSeccion('Sus datos'),
        EnFila([
          _campo('corregir-nombres', 'Nombre(s)', _nombres, cambio, falta: f['nombres']),
          _campo('corregir-paterno', 'Apellido paterno', _paterno, cambio, falta: f['paterno']),
        ]),
        EnFila([
          _campo('corregir-materno', 'Apellido materno', _materno, cambio),
          RisegSelect<String>(
            label: 'Sexo',
            value: sexos.containsKey(_sexo) ? _sexo : null,
            items: [
              for (final MapEntry(:key, :value) in sexos.entries)
                RisegSelectItem(value: key, label: value),
            ],
            onChanged: (v) => setState(() => _sexo = v ?? _sexo),
          ),
        ]),
        EnFila([
          RisegDateField(
            label: 'Fecha de nacimiento',
            value: _nacimiento.comoFechaLocal,
            errorText: f['nacimiento'],
            lastDate: DiaDeNegocio.hoy().comoFechaLocal,
            onChanged: (v) => setState(() => _nacimiento = DiaDeNegocio.deFechaLocal(v)),
          ),
          RisegSelect<String>(
            label: 'Estado civil',
            value: estadosCiviles.containsKey(_estadoCivil) ? _estadoCivil : null,
            items: [
              for (final MapEntry(:key, :value) in estadosCiviles.entries)
                RisegSelectItem(value: key, label: value),
            ],
            onChanged: (v) => setState(() => _estadoCivil = v ?? _estadoCivil),
          ),
        ]),
        EnFila([
          _campo(
            'corregir-curp',
            'CURP',
            _curp,
            cambio,
            falta: f['curp'],
            pista: pista,
            formato: [LengthLimitingTextInputFormatter(18)],
          ),
          _campo('corregir-rfc', 'RFC', _rfc, cambio, falta: f['rfc'], pista: pista),
        ]),
        EnFila([
          _campo('corregir-nss', 'NSS', _nss, cambio, falta: f['nss'], pista: pista),
          _campo('corregir-telefono', 'Teléfono', _telefono, cambio, pista: pista),
        ]),
        EnFila([
          _campo('corregir-correo', 'Correo', _correo, cambio, pista: pista),
          _campo('corregir-nacionalidad', 'Nacionalidad', _nacionalidad, cambio),
        ]),
        const TituloDeSeccion('En caso de emergencia'),
        EnFila([
          _campo('corregir-emergencia', '¿A quién llamamos?', _emergencia, cambio),
          _campo('corregir-emergencia-tel', 'Su teléfono', _emergenciaTel, cambio),
        ]),
        _campo('corregir-parentesco', 'Parentesco', _parentesco, cambio),
        _campo('corregir-motivo', '¿Por qué lo corriges? (si quieres)', _motivo, cambio),
        Text(
          'El número de empleado, el servicio y el sueldo no se cambian aquí: tienen su '
          'propio botón en el expediente.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    );
  }
}

// ===========================================================================
// Domicilio
// ===========================================================================

class _Domicilio extends StatefulWidget {
  const _Domicilio({required this.donde, required this.actual});

  final DondeCaptura donde;
  final Domicilio? actual;

  @override
  State<_Domicilio> createState() => _DomicilioState();
}

class _DomicilioState extends State<_Domicilio>
    with DeclaraSuTrabajoSinGuardar<_Domicilio>, CuadroQueGuarda {
  Domicilio? get _a => widget.actual;

  late final _calle = TextEditingController(text: _a?.calle);
  late final _exterior = TextEditingController(text: _a?.exterior);
  late final _interior = TextEditingController(text: _a?.interior);
  late final _colonia = TextEditingController(text: _a?.colonia);
  late final _municipio = TextEditingController(text: _a?.municipio);
  late final _ciudad = TextEditingController(text: _a?.ciudad);
  late final _estado = TextEditingController(text: _a?.estado);
  late final _cp = TextEditingController(text: _a?.codigoPostal);
  late final _referencias = TextEditingController(text: _a?.referencias);

  List<TextEditingController> get _campos => [
    _calle,
    _exterior,
    _interior,
    _colonia,
    _municipio,
    _ciudad,
    _estado,
    _cp,
    _referencias,
  ];

  late final String _alAbrir = _escrito;
  String get _escrito => [for (final c in _campos) c.text].join('|');

  @override
  void initState() {
    super.initState();
    _alAbrir;
  }

  @override
  void dispose() {
    for (final c in _campos) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'domicilio';

  @override
  String get queSePierde => 'el domicilio de ${widget.donde.nombre}';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _escrito != _alAbrir;

  Map<String, String> get _faltas => {
    for (final (llave, c, texto) in [
      ('calle', _calle, 'Escribe la calle.'),
      ('exterior', _exterior, 'Escribe el número.'),
      ('colonia', _colonia, 'Escribe la colonia.'),
      ('municipio', _municipio, 'Escribe el municipio o alcaldía.'),
      ('estado', _estado, 'Escribe el estado.'),
    ])
      if (c.text.trim().isEmpty) llave: texto,
    if (_cp.text.trim().isEmpty)
      'cp': 'Escribe el código postal.'
    else if (!codigoPostalValido(_cp.text))
      'cp': 'El código postal tiene 5 números.',
  };

  @override
  bool get listo => _faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final r = await d.repositorio.guardarDomicilio(
      d.empresaId,
      d.personaId,
      DomicilioPorGuardar(
        calle: _calle.text,
        exterior: _exterior.text,
        interior: _interior.text,
        colonia: _colonia.text,
        municipio: _municipio.text,
        ciudad: _ciudad.text,
        estado: _estado.text,
        codigoPostal: _cp.text,
        referencias: _referencias.text,
      ),
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = conFaltas ? _faltas : const <String, String>{};
    void cambio() => setState(() {});

    return cuadroDeDosLados(
      titulo: _a == null ? 'Capturar domicilio' : 'Corregir domicilio',
      boton: 'Guardar domicilio',
      alAzul: [
        ..._quien(widget.donde, 'Domicilio de', icono: Icons.home_outlined),
        const TextoClaro('Es uno solo. Si se muda, se corrige aquí mismo.'),
      ],
      cuerpo: [
        _campo('domicilio-calle', 'Calle', _calle, cambio, falta: f['calle']),
        EnFila([
          _campo('domicilio-exterior', 'Número exterior', _exterior, cambio, falta: f['exterior']),
          _campo('domicilio-interior', 'Número interior (si tiene)', _interior, cambio),
        ]),
        EnFila([
          _campo('domicilio-colonia', 'Colonia', _colonia, cambio, falta: f['colonia']),
          _campo(
            'domicilio-cp',
            'Código postal',
            _cp,
            cambio,
            falta: f['cp'],
            teclado: TextInputType.number,
            formato: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
          ),
        ]),
        EnFila([
          _campo(
            'domicilio-municipio',
            'Municipio o alcaldía',
            _municipio,
            cambio,
            falta: f['municipio'],
          ),
          _campo('domicilio-estado', 'Estado', _estado, cambio, falta: f['estado']),
        ]),
        _campo('domicilio-ciudad', 'Ciudad o localidad (si es otra)', _ciudad, cambio),
        _campo(
          'domicilio-referencias',
          'Referencias (si quieres)',
          _referencias,
          cambio,
          pista: 'Entre qué calles, de qué color es la casa…',
        ),
      ],
    );
  }
}

// ===========================================================================
// Evaluaciones: antidoping, perfil psicológico y estudio socioeconómico
// ===========================================================================

class _Evaluacion extends StatefulWidget {
  const _Evaluacion({required this.donde, required this.tipo, required this.elegir});

  final DondeCaptura donde;
  final TipoDeEvaluacion tipo;
  final SelectorDeArchivo elegir;

  @override
  State<_Evaluacion> createState() => _EvaluacionState();
}

class _EvaluacionState extends State<_Evaluacion>
    with DeclaraSuTrabajoSinGuardar<_Evaluacion>, CuadroQueGuarda {
  bool get _antidoping => widget.tipo == TipoDeEvaluacion.antidoping;

  DiaDeNegocio? _dia;
  final _resumen = TextEditingController();
  final _notas = TextEditingController();
  final Map<String, String> _resultados = {for (final s in sustancias.keys) s: 'negative'};
  ArchivoElegido? _pdf;

  /// Si la evaluación quedó y lo que falló fue el PDF, el reintento sólo sube el PDF.
  String? _yaQuedoLaEvaluacion;

  @override
  void dispose() {
    _resumen.dispose();
    _notas.dispose();
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'evaluacion';

  @override
  String get queSePierde => '${widget.tipo.nombre.toLowerCase()} que estabas capturando';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo &&
      (_dia != null ||
          _resumen.text.trim().isNotEmpty ||
          _notas.text.trim().isNotEmpty ||
          _pdf != null ||
          _resultados.values.any((r) => r != 'negative'));

  @override
  bool get listo => _dia != null;

  EvaluacionPorGuardar get _evaluacion => EvaluacionPorGuardar(
    tipo: widget.tipo,
    dia: _dia!,
    resumen: _resumen.text,
    notas: _notas.text,
    resultados: _antidoping ? Map.of(_resultados) : const {},
  );

  @override
  Future<void> mandar() async {
    final d = widget.donde;

    if (_yaQuedoLaEvaluacion == null) {
      final r = await d.repositorio.registrarEvaluacion(d.empresaId, d.empleadoId, _evaluacion);

      if (!mounted) return;

      switch (r) {
        case Ok(:final value):
          _yaQuedoLaEvaluacion = value.id;
        case Err(:final failure):
          return seRechazo(failure);
      }
    }

    if (_pdf case final p?) {
      final r = await d.repositorio.subirInforme(
        d.empresaId,
        d.empleadoId,
        _yaQuedoLaEvaluacion!,
        nombre: p.nombre,
        bytes: p.bytes,
      );

      if (!mounted) return;

      if (r case Err(:final failure)) return seRechazo(failure);
    }

    cerrarCon(true);
  }

  Future<void> _elegirPdf() async {
    final f = await widget.elegir(const ['pdf']);

    if (f != null && mounted) setState(() => _pdf = f);
  }

  @override
  Widget build(BuildContext context) {
    final positiva = _antidoping && _resultados.values.contains('positive');
    final todasNoAplican = _antidoping && _resultados.values.every((r) => r == 'not_applicable');

    return cuadroDeDosLados(
      titulo: 'Capturar ${widget.tipo.nombre.toLowerCase()}',
      boton: 'Guardar ${widget.tipo.nombre.toLowerCase()}',
      alAzul: [
        ..._quien(
          widget.donde,
          '${widget.tipo.nombre} de',
          icono: _antidoping ? Icons.science_outlined : Icons.verified_outlined,
        ),
        if (_antidoping)
          Vidrio(
            'Resultado',
            key: const Key('evaluacion-resultado'),
            valor: positiva
                ? 'Positivo en ${_resultados.values.where((r) => r == 'positive').length}'
                : todasNoAplican
                ? 'No aplica'
                : 'Negativo en las ${_resultados.values.where((r) => r == 'negative').length}',
            nota: positiva
                ? 'Revisa el PDF del laboratorio antes de continuar.'
                : 'Si alguna sale positiva, aquí lo verás en rojo.',
            bueno: !positiva,
            grande: true,
          ),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro(
          'Si ya tenía uno, éste lo reemplaza. El PDF anterior se queda en sus documentos.',
        ),
      ],
      cuerpo: [
        CampoDeFecha(
          key: const Key('evaluacion-fecha'),
          etiqueta: 'Fecha del estudio',
          dia: _dia,
          falta: conFaltas && _dia == null ? 'Elige la fecha del estudio.' : null,
          alElegir: (d) => setState(() => _dia = d),
        ),
        if (_antidoping) ...[
          const TituloDeSeccion('Resultado por sustancia'),
          for (final MapEntry(key: codigo, value: nombre) in sustancias.entries)
            RenglonDeSustancia(
              key: Key('sustancia-$codigo'),
              codigo: codigo,
              nombre: nombre,
              resultado: _resultados[codigo]!,
              alCambiar: (r) => setState(() => _resultados[codigo] = r),
            ),
        ] else
          _campo(
            'evaluacion-resumen',
            'Resumen',
            _resumen,
            () => setState(() {}),
            pista: 'Apto, buena tolerancia a la presión…',
          ),
        _campo(
          'evaluacion-notas',
          'Observaciones (si quieres)',
          _notas,
          () => setState(() {}),
          maxLines: 3,
        ),
        ArchivoPorGuardar(
          etiqueta: 'El PDF ${_antidoping ? 'del laboratorio' : 'del estudio'} (si lo tienes)',
          boton: 'Adjuntar PDF',
          llave: const Key('evaluacion-pdf'),
          llaveDeQuitar: const Key('evaluacion-quitar-pdf'),
          nombre: _pdf?.nombre,
          alElegir: guardando ? null : _elegirPdf,
          alQuitar: guardando ? null : () => setState(() => _pdf = null),
        ),
      ],
    );
  }
}

/// «AMP · Anfetaminas  [Negativo | Positivo | No aplica]».
class RenglonDeSustancia extends StatelessWidget {
  const RenglonDeSustancia({
    required this.codigo,
    required this.nombre,
    required this.resultado,
    required this.alCambiar,
    super.key,
  });

  final String codigo;
  final String nombre;
  final String resultado;
  final ValueChanged<String> alCambiar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: resultado == 'positive' ? colors.errorBg : colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(
          color: resultado == 'positive' ? colors.error : colors.borderSubtle,
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xs,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.md,
            children: [
              SizedBox(width: 44, child: Text(codigo, style: AppTypography.bodyStrong)),
              Text(nombre, style: AppTypography.body.copyWith(color: colors.textMuted)),
            ],
          ),
          Segmentos(
            children: [
              for (final MapEntry(:key, :value) in resultadosDeSustancia.entries)
                Segmento(
                  key: Key('sustancia-$codigo-$key'),
                  texto: value,
                  marcado: resultado == key,
                  alPulsar: () => alCambiar(key),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Adjuntar un documento
// ===========================================================================

class _Documento extends StatefulWidget {
  const _Documento({
    required this.donde,
    required this.tipos,
    required this.vigentes,
    required this.elegir,
  });

  final DondeCaptura donde;
  final List<TipoDeDocumento> tipos;
  final List<DocumentoDelEmpleado> vigentes;
  final SelectorDeArchivo elegir;

  @override
  State<_Documento> createState() => _DocumentoState();
}

class _DocumentoState extends State<_Documento>
    with DeclaraSuTrabajoSinGuardar<_Documento>, CuadroQueGuarda {
  String? _tipo;
  ArchivoElegido? _archivo;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'documento';

  @override
  String get queSePierde => 'el documento que estabas adjuntando';

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _archivo != null;

  @override
  bool get listo => _tipo != null && _archivo != null;

  TipoDeDocumento? get _elegido => widget.tipos.where((t) => t.codigo == _tipo).firstOrNull;

  /// El vigente de ese tipo cuando sólo puede haber uno: el nuevo lo reemplaza.
  DocumentoDelEmpleado? get _reemplaza => _elegido == null || _elegido!.variasCopias
      ? null
      : widget.vigentes.where((d) => d.tipo == _tipo && d.vigente).firstOrNull;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final a = _archivo!;
    final r = await d.repositorio.subirDocumento(
      d.empresaId,
      d.empleadoId,
      tipo: _tipo!,
      nombre: a.nombre,
      bytes: a.bytes,
      reemplaza: _reemplaza?.id,
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  Future<void> _elegirArchivo() async {
    final f = await widget.elegir(const ['pdf', 'jpg', 'jpeg', 'png']);

    if (f != null && mounted) setState(() => _archivo = f);
  }

  @override
  Widget build(BuildContext context) => cuadroDeDosLados(
    titulo: 'Adjuntar documento',
    boton: _reemplaza == null ? 'Guardar documento' : 'Guardar y reemplazar',
    alAzul: [
      ..._quien(widget.donde, 'Documento de', icono: Icons.folder_outlined),
      const TextoClaro(
        'Primero eliges qué es y luego el archivo: PDF, JPG o PNG, hasta 15 MB.',
      ),
    ],
    cuerpo: [
      RisegSelect<String>(
        key: const Key('documento-tipo'),
        label: '¿Qué documento es?',
        value: _tipo,
        errorText: conFaltas && _tipo == null ? 'Elige qué documento es.' : null,
        items: [for (final t in widget.tipos) RisegSelectItem(value: t.codigo, label: t.nombre)],
        onChanged: (v) => setState(() => _tipo = v),
      ),
      if (_reemplaza case final r?)
        NotaConCandado(
          'Ya tiene ${_elegido!.nombre} vigente. El nuevo lo reemplaza y el anterior se '
          'guarda en su historial; nada se borra.',
          key: Key('documento-reemplaza-${r.id}'),
        ),
      ArchivoPorGuardar(
        etiqueta: 'El archivo',
        boton: 'Elegir archivo',
        llave: const Key('documento-elegir'),
        llaveDeQuitar: const Key('documento-quitar'),
        nombre: _archivo?.nombre,
        alElegir: guardando ? null : _elegirArchivo,
        alQuitar: guardando ? null : () => setState(() => _archivo = null),
      ),
      if (conFaltas && _archivo == null)
        Text(
          'Elige el archivo.',
          style: AppTypography.caption.copyWith(color: context.colors.error),
        ),
    ],
  );
}

// ===========================================================================
// Banco
// ===========================================================================

class _Banco extends StatefulWidget {
  const _Banco({required this.donde});

  final DondeCaptura donde;

  @override
  State<_Banco> createState() => _BancoState();
}

class _BancoState extends State<_Banco> with DeclaraSuTrabajoSinGuardar<_Banco>, CuadroQueGuarda {
  List<BancoParaElegir>? _bancos;
  String? _banco;
  final _otro = TextEditingController();
  final _clabe = TextEditingController();
  final _cuenta = TextEditingController();

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final r = await widget.donde.repositorio.bancos(widget.donde.empresaId);

    if (!mounted) return;

    setState(() => _bancos = r.when(ok: (b) => b, failure: (_) => const []));
  }

  @override
  void dispose() {
    _otro.dispose();
    _clabe.dispose();
    _cuenta.dispose();
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'banco';

  @override
  String get queSePierde => 'los datos del banco';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo && (_banco != null || _clabe.text.isNotEmpty || _cuenta.text.isNotEmpty);

  Map<String, String> get _faltas {
    final f = <String, String>{};
    final (clabe, cuenta) = (_clabe.text.trim(), _cuenta.text.replaceAll(' ', ''));

    if (_banco == null) f['banco'] = 'Elige el banco.';
    if (_banco == bancoOtro && _otro.text.trim().isEmpty) f['otro'] = 'Escribe el nombre del banco.';
    if (clabe.isEmpty && cuenta.isEmpty) f['clabe'] = 'Escribe la CLABE o el número de tarjeta.';
    if (clabe.isNotEmpty && !clabeValida(clabe)) f['clabe'] = 'La CLABE tiene 18 números.';
    if (cuenta.isNotEmpty && !RegExp(r'^[0-9A-Za-z]{4,32}$').hasMatch(cuenta)) {
      f['cuenta'] = 'Escribe de 4 a 32 números.';
    }

    return f;
  }

  @override
  bool get listo => _faltas.isEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final r = await d.repositorio.guardarBanco(
      d.empresaId,
      d.empleadoId,
      BancoPorGuardar(banco: _banco!, otroNombre: _otro.text, cuenta: _cuenta.text, clabe: _clabe.text),
    );

    if (!mounted) return;

    r.when(ok: (_) => cerrarCon(true), failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final f = conFaltas ? _faltas : const <String, String>{};
    void cambio() => setState(() {});

    return cuadroDeDosLados(
      titulo: 'Dónde le depositas',
      boton: 'Guardar banco',
      alAzul: [
        ..._quien(widget.donde, 'Banco de', icono: Icons.account_balance_outlined),
        const TextoClaro(
          'Basta con la CLABE o con el número de tarjeta: no hacen falta los dos. Después '
          'sólo se ven los últimos cuatro números.',
        ),
      ],
      cuerpo: [
        if (_bancos == null)
          const Center(child: CircularProgressIndicator())
        else
          RisegSelect<String>(
            key: const Key('banco-banco'),
            label: 'Banco',
            value: _banco,
            errorText: f['banco'],
            items: [for (final b in _bancos!) RisegSelectItem(value: b.codigo, label: b.nombre)],
            onChanged: (v) => setState(() => _banco = v),
          ),
        if (_banco == bancoOtro) _campo('banco-otro', 'Nombre del banco', _otro, cambio, falta: f['otro']),
        _campo(
          'banco-clabe',
          'CLABE',
          _clabe,
          cambio,
          falta: f['clabe'],
          teclado: TextInputType.number,
          formato: [LengthLimitingTextInputFormatter(22)],
        ),
        _campo(
          'banco-cuenta',
          'O número de tarjeta o cuenta',
          _cuenta,
          cambio,
          falta: f['cuenta'],
          teclado: TextInputType.number,
          formato: [LengthLimitingTextInputFormatter(40)],
        ),
      ],
    );
  }
}

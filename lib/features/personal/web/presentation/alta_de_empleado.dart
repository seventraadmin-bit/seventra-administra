/// **Dar de alta a un empleado** (Personal 7A), en tres pasos: quién es, dónde va a trabajar,
/// y su foto y sus papeles.
///
/// ## Nada se manda hasta el final
///
/// El servidor lo hace en dos llamadas —crear a la persona y contratarla— y después se suben
/// los archivos, que necesitan el empleado ya creado. Por eso **todo se revisa antes de
/// mandar la primera**: una persona creada que no se pudo contratar se queda con su CURP, y
/// el siguiente intento chocaría con ella sin que nadie la vea en Empleados ni en Bajas.
///
/// Si la persona ya quedó y lo que falla es contratarla, el reintento **sólo contrata**.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/dinero/dinero_en_pantalla.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/captura.dart';
import '../modelos/plantilla.dart';
import 'piezas_de_captura.dart';
import 'piezas_de_personal.dart';

/// Lo que quedó. [sinGuardar] nombra lo que no se pudo subir: el empleado ya existe.
typedef AltaHecha = ({
  String empleadoId,
  int numero,
  String nombre,
  List<String> sinGuardar,
  List<Parecido> parecidos,
});

Future<AltaHecha?> mostrarAltaDeEmpleado(
  BuildContext context, {
  required PersonalRepositorioHttp repositorio,
  required String empresaId,
  required GuardiaDeSalida guardia,
  required PermisosDeCaptura permisos,
  SelectorDeArchivo elegir = elegirArchivo,
}) => mostrarCuadro(
  context,
  _Alta(
    repositorio: repositorio,
    empresaId: empresaId,
    guardia: guardia,
    permisos: permisos,
    elegir: elegir,
  ),
);

/// Cabe en los tres renglones que el campo deja al error (ronda de 7A, 17-dic-2026: la
/// versión larga se cortaba en «exp…»).
const _duplicado =
    'Esta CURP o este NSS ya son de alguien. Búscalo en Empleados o Bajas: si es él, '
    'se reingresa desde su expediente.';

class _Alta extends StatefulWidget {
  const _Alta({
    required this.repositorio,
    required this.empresaId,
    required this.guardia,
    required this.permisos,
    required this.elegir,
  });

  final PersonalRepositorioHttp repositorio;
  final String empresaId;
  final GuardiaDeSalida guardia;
  final PermisosDeCaptura permisos;
  final SelectorDeArchivo elegir;

  @override
  State<_Alta> createState() => _AltaState();
}

class _AltaState extends State<_Alta> with DeclaraSuTrabajoSinGuardar<_Alta> {
  int _paso = 1;
  bool _conFaltas = false;
  bool _guardando = false;
  bool _yaQuedo = false;
  String? _rechazo;

  // --- Paso 1 -------------------------------------------------------------
  final _nombres = TextEditingController();
  final _paterno = TextEditingController();
  final _materno = TextEditingController();
  final _curp = TextEditingController();
  final _rfc = TextEditingController();
  final _nss = TextEditingController();
  final _nacionalidad = TextEditingController(text: 'Mexicana');
  final _telefono = TextEditingController();
  final _correo = TextEditingController();
  final _emergencia = TextEditingController();
  final _emergenciaTel = TextEditingController();
  final _parentesco = TextEditingController();
  String _sexo = 'masculino';
  String _estadoCivil = 'soltero';
  DiaDeNegocio? _nacimiento;

  /// El servidor dijo que esa CURP o ese NSS ya son de alguien.
  bool _repetido = false;

  // --- Paso 2 -------------------------------------------------------------
  DondeTrabaja _donde = DondeTrabaja.servicio;
  Result<List<ServicioParaElegir>>? _servicios;
  String? _servicioId;
  Result<List<PosicionDelServicio>>? _posiciones;
  String? _lineaId;
  Map<String, String> _puestos = const {};
  Map<String, String> _modalidades = const {};
  Result<List<OpcionParaElegir>>? _sucursales;
  String? _sucursalId;
  String? _puestoId;
  DiaDeNegocio _ingreso = DiaDeNegocio.hoy();
  final _sueldo = TextEditingController();
  final _bono = TextEditingController();

  /// Con él, [_sueldo] es lo de un día.
  bool _porDia = false;

  // --- Paso 3 -------------------------------------------------------------
  ArchivoElegido? _foto;
  final List<DocumentoPorSubir> _documentos = [];
  List<TipoDeDocumento>? _tipos;
  String? _tipoElegido;
  List<BancoParaElegir>? _bancos;
  String? _banco;
  final _otroBanco = TextEditingController();
  final _clabe = TextEditingController();
  final _cuenta = TextEditingController();
  bool _conPerfil = false;
  String? _nivel;
  final _anios = TextEditingController();
  final _meses = TextEditingController();
  final _ultimoPuesto = TextEditingController();

  // --- Lo que ya quedó, para que un reintento no lo repita -----------------
  String? _personaId;
  List<Parecido> _parecidos = const [];

  PersonalRepositorioHttp get _r => widget.repositorio;
  String get _e => widget.empresaId;
  final _hoy = DiaDeNegocio.hoy();

  List<TextEditingController> get _campos => [
    _nombres,
    _paterno,
    _materno,
    _curp,
    _rfc,
    _nss,
    _telefono,
    _correo,
    _emergencia,
    _emergenciaTel,
    _parentesco,
    _sueldo,
    _bono,
    _otroBanco,
    _clabe,
    _cuenta,
    _anios,
    _meses,
    _ultimoPuesto,
  ];

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'el alta que estabas capturando';

  @override
  bool get hayCambiosSinGuardar =>
      !_yaQuedo &&
      (_campos.any((c) => c.text.trim().isNotEmpty) ||
          _nacimiento != null ||
          _foto != null ||
          _documentos.isNotEmpty);

  @override
  void dispose() {
    for (final c in [..._campos, _nacionalidad]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _nombreCompleto => [
    _nombres.text.trim(),
    _paterno.text.trim(),
    _materno.text.trim(),
  ].where((p) => p.isNotEmpty).join(' ');

  // =========================================================================
  // Lo que se lee al llegar a cada paso
  // =========================================================================

  void _alPaso(int paso) {
    setState(() {
      _paso = paso;
      _conFaltas = false;
      _rechazo = null;
    });

    if (paso == 2 && _servicios == null) _leerDestinos();
    if (paso == 3 && _tipos == null) _leerPapeles();
  }

  Future<void> _leerDestinos() async {
    final servicios = await _r.serviciosActivos(_e);
    final sucursales = await _r.sucursales(_e);
    final puestos = await _r.puestosActivos(_e);
    final turnos = await _r.turnos(_e);

    if (!mounted) return;

    setState(() {
      _servicios = servicios;
      _sucursales = sucursales;
      _puestos = puestos.when(ok: (p) => {for (final x in p) x.id: x.nombre}, failure: (_) => {});
      _modalidades = turnos.when(ok: (t) => {for (final x in t) x.id: x.nombre}, failure: (_) => {});
      // SIN PERMISO DE COMERCIAL NO HAY SERVICIOS: se abre en sucursal.
      if (servicios.isFailure && _donde == DondeTrabaja.servicio) _donde = DondeTrabaja.sucursal;
    });
  }

  Future<void> _elegirServicio(String? id) async {
    setState(() {
      _servicioId = id;
      _posiciones = null;
      _lineaId = null;
    });

    if (id == null) return;

    final leidas = await _r.posiciones(_e, id, conSueldo: widget.permisos.sueldo);

    if (!mounted || _servicioId != id) return;

    setState(() => _posiciones = leidas);
  }

  void _elegirPosicion(PosicionDelServicio p) => setState(() {
    _lineaId = p.lineaId;

    // YA VIENEN CON LA REFERENCIA. Si a él le toca distinto, se cambia: queda como suya.
    if (p.sueldo case final s?) {
      _porDia = false;
      _sueldo.text = textoDeMenores(s.sueldoMenores);
      _bono.text = textoDeMenores(s.bonoMenores ?? 0);
    }
  });

  Future<void> _leerPapeles() async {
    final tipos = await _r.tiposDeDocumento(_e);
    final bancos = widget.permisos.administraProtegidos ? await _r.bancos(_e) : null;

    if (!mounted) return;

    setState(() {
      _tipos = tipos.when(
        ok: (t) => [...t]..sort((a, b) => a.orden.compareTo(b.orden)),
        failure: (_) => const [],
      );
      _bancos = bancos?.when(ok: (b) => b, failure: (_) => null);
    });
  }

  // =========================================================================
  // Lo que falta en cada paso
  // =========================================================================

  Map<String, String> get _faltasDel1 {
    final f = <String, String>{};

    if (_conFaltas) {
      if (_nombres.text.trim().isEmpty) f['nombres'] = 'Escribe su nombre.';
      if (_paterno.text.trim().isEmpty) f['paterno'] = 'Escribe su apellido paterno.';
      if (_nacimiento == null) f['nacimiento'] = 'Elige su fecha de nacimiento.';
      if (_curp.text.trim().isEmpty) f['curp'] = 'Escribe su CURP.';
      if (_rfc.text.trim().isEmpty) f['rfc'] = 'Escribe su RFC.';
      if (_nss.text.trim().isEmpty) f['nss'] = 'Escribe su NSS.';
    }

    // LO QUE ESTÁ MAL SE DICE AL MOMENTO, sin esperar a «Siguiente».
    if (_curp.text.trim().isNotEmpty && !curpValida(_curp.text)) {
      f['curp'] = 'La CURP tiene 18 letras y números.';
    }
    if (_rfc.text.trim().isNotEmpty && !rfcValido(_rfc.text)) {
      f['rfc'] = 'El RFC tiene 12 o 13 letras y números.';
    }
    if (_nss.text.trim().isNotEmpty && !nssValido(_nss.text)) f['nss'] = 'El NSS tiene 11 números.';
    if (_nacimiento case final n? when edadEn(n, _hoy) < edadMinima) {
      f['nacimiento'] = 'Tiene que tener al menos $edadMinima años.';
    }
    if (_repetido) {
      f['curp'] = _duplicado;
      f['nss'] = 'Revisa también el NSS.';
    }

    return f;
  }

  PosicionDelServicio? get _posicion => _posiciones
      ?.when(ok: (p) => p, failure: (_) => const <PosicionDelServicio>[])
      .where((p) => p.lineaId == _lineaId)
      .firstOrNull;

  Map<String, String> get _faltasDel2 {
    final f = <String, String>{};
    final sueldo = menoresDeTexto(_sueldo.text);
    final bono = menoresDeTexto(_bono.text);

    if (_conFaltas) {
      switch (_donde) {
        case DondeTrabaja.servicio:
          if (_servicioId == null) {
            f['servicio'] = 'Elige el servicio.';
          } else if (_posicion == null) {
            f['posicion'] = 'Elige en qué posición.';
          } else if (_posicion!.puestoId == null) {
            f['posicion'] = 'Esta posición no tiene puesto: corrígela en Comercial o elige otra.';
          }
        case DondeTrabaja.sucursal:
          if (_sucursalId == null) f['sucursal'] = 'Elige la sucursal.';
          if (_puestoId == null) f['puesto'] = 'Elige su puesto.';
        case DondeTrabaja.todaviaNo:
          break;
      }

      if (_donde != DondeTrabaja.todaviaNo && (sueldo ?? 0) <= 0) {
        f['sueldo'] = faltaElSueldo(_porDia);
      }
    }

    if (_bono.text.trim().isNotEmpty && bono == null) f['bono'] = 'Escribe una cantidad.';

    return f;
  }

  Map<String, String> get _faltasDel3 {
    final f = <String, String>{};
    final clabe = _clabe.text.trim();
    final cuenta = _cuenta.text.trim();

    if (_banco != null) {
      if (clabe.isEmpty && cuenta.isEmpty && _conFaltas) {
        f['clabe'] = 'Escribe la CLABE o el número de tarjeta.';
      }
      if (_banco == bancoOtro && _otroBanco.text.trim().isEmpty && _conFaltas) {
        f['otro-banco'] = 'Escribe el nombre del banco.';
      }
    } else if ((clabe.isNotEmpty || cuenta.isNotEmpty) && _conFaltas) {
      f['banco'] = 'Elige el banco.';
    }

    if (clabe.isNotEmpty && !clabeValida(clabe)) f['clabe'] = 'La CLABE tiene 18 números.';
    if (cuenta.isNotEmpty && !RegExp(r'^[0-9A-Za-z]{4,32}$').hasMatch(cuenta.replaceAll(' ', ''))) {
      f['cuenta'] = 'Escribe de 4 a 32 números.';
    }

    if (_conPerfil) {
      final anios = int.tryParse(_anios.text.trim());
      final meses = int.tryParse(_meses.text.trim());

      if (_anios.text.trim().isNotEmpty && (anios == null || anios > 70)) {
        f['anios'] = 'Escribe de 0 a 70.';
      }
      if (_meses.text.trim().isNotEmpty && (meses == null || meses > 11)) {
        f['meses'] = 'Escribe de 0 a 11.';
      }
    }

    return f;
  }

  void _siguiente() {
    setState(() => _conFaltas = true);

    final faltas = _paso == 1 ? _faltasDel1 : _faltasDel2;

    if (faltas.isNotEmpty) return;

    _alPaso(_paso + 1);
  }

  // =========================================================================
  // Guardar
  // =========================================================================

  PersonaPorGuardar get _persona => PersonaPorGuardar(
    nombres: _nombres.text,
    apellidoPaterno: _paterno.text,
    apellidoMaterno: _materno.text,
    sexo: _sexo,
    nacimiento: _nacimiento!,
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
    notas: null,
  );

  ContratacionPorGuardar get _contratacion {
    final p = _posicion;

    return switch (_donde) {
      DondeTrabaja.servicio => ContratacionPorGuardar(
        ingreso: _ingreso,
        puestoId: p?.puestoId,
        servicioId: _servicioId,
        lineaId: p?.lineaId,
        modalidadId: p?.modalidadId,
        turno: p?.turno,
        sueldoMenores: menoresDeTexto(_sueldo.text),
        bonoMenores: menoresDeTexto(_bono.text),
        moneda: p?.sueldo?.moneda ?? 'MXN',
        porDia: _porDia,
      ),
      DondeTrabaja.sucursal => ContratacionPorGuardar(
        ingreso: _ingreso,
        puestoId: _puestoId,
        sucursalId: _sucursalId,
        sueldoMenores: menoresDeTexto(_sueldo.text),
        bonoMenores: menoresDeTexto(_bono.text),
        porDia: _porDia,
      ),
      DondeTrabaja.todaviaNo => ContratacionPorGuardar(ingreso: _ingreso),
    };
  }

  Future<void> _darDeAlta() async {
    setState(() {
      _conFaltas = true;
      _rechazo = null;
    });

    if (_faltasDel3.isNotEmpty) return;

    setState(() => _guardando = true);

    // 1 · La persona, si no quedó en un intento anterior.
    if (_personaId == null) {
      final creada = await _r.crearPersona(_e, _persona);

      if (!mounted) return;

      switch (creada) {
        case Ok(:final value):
          _personaId = value.id;
          _parecidos = value.parecidos;
        case Err(:final failure):
          if (failure is ApiHttpFailure && failure.codigo == 'identificador_duplicado') {
            setState(() {
              _guardando = false;
              _repetido = true;
              _paso = 1;
            });
          } else {
            _seRechazo(failure);
          }
          return;
      }
    }

    // 2 · Contratarla.
    final contratada = await _r.contratar(_e, _personaId!, _contratacion);

    if (!mounted) return;

    final Contratado empleado;
    switch (contratada) {
      case Ok(:final value):
        empleado = value;
      case Err(:final failure):
        return _seRechazo(failure);
    }

    // 3 · Lo demás. Si algo falla, el empleado YA EXISTE: se dice qué faltó, no se deshace.
    final sinGuardar = <String>[];
    final id = empleado.empleadoId;

    if (_foto case final f?) {
      final r = await _r.subirFoto(_e, id, nombre: f.nombre, bytes: f.bytes);
      if (r.isFailure) sinGuardar.add('la foto');
    }

    for (final d in _documentos) {
      final r = await _r.subirDocumento(_e, id, tipo: d.tipo, nombre: d.nombre, bytes: d.bytes);
      if (r.isFailure) sinGuardar.add(d.nombre);
    }

    if (_banco case final b?) {
      final r = await _r.guardarBanco(
        _e,
        id,
        BancoPorGuardar(banco: b, otroNombre: _otroBanco.text, cuenta: _cuenta.text, clabe: _clabe.text),
      );
      if (r.isFailure) sinGuardar.add('los datos del banco');
    }

    if (_conPerfil &&
        ([_anios, _meses, _ultimoPuesto].any((c) => c.text.trim().isNotEmpty) ||
            _nivel != null)) {
      final r = await _r.guardarPerfil(
        _e,
        id,
        PerfilPorGuardar(
          anios: int.tryParse(_anios.text.trim()) ?? 0,
          meses: int.tryParse(_meses.text.trim()),
          ultimoPuesto: _ultimoPuesto.text,
          resumen: '',
          nivel: _nivel,
          notasDeEstudios: '',
        ),
      );
      if (r.isFailure) sinGuardar.add('la escolaridad y la experiencia');
    }

    if (!mounted) return;

    _yaQuedo = true;
    Navigator.of(context).pop<AltaHecha>((
      empleadoId: id,
      numero: empleado.numero,
      nombre: _nombreCompleto,
      sinGuardar: sinGuardar,
      parecidos: _parecidos,
    ));
  }

  void _seRechazo(Failure f) => setState(() {
    _guardando = false;
    _rechazo = MensajesHumanos.deMutacion(f);
  });

  Future<void> _salir() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => CuadroDeDosLados(
    key: const Key('alta'),
    alAzul: _azul(),
    titulo: switch (_paso) {
      1 => 'Dar de alta a un empleado',
      2 => '¿Dónde va a trabajar?',
      _ => 'Foto y papeles',
    },
    aviso: _rechazo,
    cuerpo: switch (_paso) {
      1 => _paso1(),
      2 => _paso2(),
      _ => _paso3(),
    },
    botones: [
      if (_paso > 1)
        RisegButton(
          key: const Key('alta-atras'),
          label: 'Atrás',
          icon: Icons.chevron_left,
          variant: RisegButtonVariant.ghost,
          onPressed: _guardando ? null : () => _alPaso(_paso - 1),
        ),
      RisegButton(
        label: 'Cancelar',
        variant: RisegButtonVariant.ghost,
        onPressed: _guardando ? null : _salir,
      ),
      if (_paso < 3)
        RisegButton(key: const Key('alta-siguiente'), label: 'Siguiente', onPressed: _siguiente)
      else
        RisegButton(
          key: const Key('alta-guardar'),
          label: 'Dar de alta',
          loading: _guardando,
          onPressed: _darDeAlta,
        ),
    ],
  );

  List<Widget> _azul() {
    final nombre = _nombreCompleto;
    final p = _posicion;
    final sueldo = menoresDeTexto(_sueldo.text) ?? 0;
    final bono = menoresDeTexto(_bono.text) ?? 0;

    return [
      Row(
        spacing: AppSpacing.md,
        children: [
          FotoElegida(bytes: _foto?.bytes, nombre: nombre.isEmpty ? '?' : nombre, lado: 64),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const RotuloClaro('Nuevo empleado'),
                Text(
                  nombre.isEmpty ? 'Sin nombre todavía' : nombre,
                  key: const Key('alta-nombre'),
                  style: AppTypography.heading2.copyWith(color: Colors.white),
                ),
                const TextoClaro('El número se le asigna al guardar'),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.lg),
      PasosDeCaptura(
        pasos: const ['¿Quién es?', '¿Dónde va a trabajar?', 'Foto y papeles'],
        actual: _paso,
      ),
      const SizedBox(height: AppSpacing.lg),
      ...switch (_paso) {
        1 => [
          if (_nacimiento case final n?)
            Vidrio(
              'Tiene',
              valor: '${edadEn(n, _hoy)} años',
              nota: 'nació el ${fechaDeNegocioCorta(n)}',
              grande: true,
            ),
          const SizedBox(height: AppSpacing.md),
          const TextoClaro(
            'Sólo revisamos que la CURP, el RFC y el NSS tengan el largo correcto. No '
            'consultamos al SAT ni al IMSS.',
          ),
        ],
        2 when _donde != DondeTrabaja.todaviaNo && _porDia => [
          const RotuloClaro('Se le paga por día'),
          DineroEnGrande(sueldo, tamano: 36),
          TextoClaro(
            'por cada día que trabaje${bono > 0 ? ' · más ${importeEnPantalla(bono)} de bono al mes' : ''}',
          ),
          const SizedBox(height: AppSpacing.md),
          const TextoClaro('En la nómina se capturan los días que trabajó en cada periodo.'),
        ],
        2 when _donde != DondeTrabaja.todaviaNo => [
          const RotuloClaro('Va a ganar al mes'),
          DineroEnGrande(sueldo + bono, tamano: 36),
          TextoClaro(
            '${importeEnPantalla(sueldo)} de sueldo + ${importeEnPantalla(bono)} de bono',
          ),
          const SizedBox(height: AppSpacing.md),
          Vidrio(
            'Su día vale',
            valor: importeEnPantalla(sueldo ~/ 30),
            nota: 'el sueldo del mes entre 30',
            grande: true,
          ),
        ],
        2 => [const TextoClaro('Queda como «Sin asignar». Su lugar se le da después.')],
        _ => [
          Vidrio(
            'Así queda',
            valor: switch (_donde) {
              DondeTrabaja.servicio => [
                if (p?.puestoId case final id?) _puestos[id],
                _nombreDelServicio,
              ].whereType<String>().join(' · '),
              DondeTrabaja.sucursal => [
                _puestos[_puestoId],
                _nombreDeLaSucursal,
              ].whereType<String>().join(' · '),
              DondeTrabaja.todaviaNo => 'Sin asignar',
            },
            nota: 'desde el ${fechaDeNegocioCorta(_ingreso)}'
                '${_donde == DondeTrabaja.todaviaNo ? '' : ' · ${importeEnPantalla(sueldo)}${_porDia ? ' por día' : ''} + '
                    '${importeEnPantalla(bono)} de bono'}',
          ),
          const SizedBox(height: AppSpacing.md),
          const TextoClaro(
            'Todo lo de esta página es opcional. Lo que falte lo completas después en su '
            'expediente.',
          ),
        ],
      },
    ];
  }

  String? get _nombreDelServicio => _servicios
      ?.when(ok: (s) => s, failure: (_) => const <ServicioParaElegir>[])
      .where((s) => s.id == _servicioId)
      .firstOrNull
      ?.nombre;

  String? get _nombreDeLaSucursal => _sucursales
      ?.when(ok: (s) => s, failure: (_) => const <OpcionParaElegir>[])
      .where((s) => s.id == _sucursalId)
      .firstOrNull
      ?.nombre;

  Widget _texto(
    String llave,
    String etiqueta,
    TextEditingController c, {
    String? falta,
    String? ayuda,
    TextInputType? teclado,
    List<TextInputFormatter>? formato,
    VoidCallback? alCambiar,
  }) => RisegTextField(
    key: Key('alta-$llave'),
    label: etiqueta,
    controller: c,
    errorText: falta,
    helperText: ayuda,
    helperMaxLines: 3,
    keyboardType: teclado,
    inputFormatters: formato,
    onChanged: (_) => setState(() => alCambiar?.call()),
  );

  /// «✓ 18 caracteres» bajo un identificador bien escrito.
  String? _bien(TextEditingController c, bool Function(String) valido, String que) =>
      c.text.trim().isNotEmpty && valido(c.text) ? '✓ $que' : null;

  List<Widget> _paso1() {
    final f = _faltasDel1;

    return [
      const TituloDeSeccion('Sus datos'),
      EnFila([
        _texto('nombres', 'Nombre(s)', _nombres, falta: f['nombres']),
        _texto('paterno', 'Apellido paterno', _paterno, falta: f['paterno']),
      ]),
      EnFila([
        _texto('materno', 'Apellido materno (si tiene)', _materno),
        RisegSelect<String>(
          key: const Key('alta-sexo'),
          label: 'Sexo',
          value: _sexo,
          items: [
            for (final MapEntry(:key, :value) in sexos.entries)
              RisegSelectItem(value: key, label: value),
          ],
          onChanged: (v) => setState(() => _sexo = v ?? _sexo),
        ),
      ]),
      EnFila([
        RisegDateField(
          key: const Key('alta-nacimiento'),
          label: 'Fecha de nacimiento',
          value: _nacimiento?.comoFechaLocal,
          errorText: f['nacimiento'],
          lastDate: _hoy.comoFechaLocal,
          onChanged: (v) => setState(() => _nacimiento = DiaDeNegocio.deFechaLocal(v)),
        ),
        RisegSelect<String>(
          key: const Key('alta-estado-civil'),
          label: 'Estado civil',
          value: _estadoCivil,
          items: [
            for (final MapEntry(:key, :value) in estadosCiviles.entries)
              RisegSelectItem(value: key, label: value),
          ],
          onChanged: (v) => setState(() => _estadoCivil = v ?? _estadoCivil),
        ),
      ]),
      EnFila([
        _texto(
          'curp',
          'CURP',
          _curp,
          falta: f['curp'],
          ayuda: _bien(_curp, curpValida, '18 caracteres'),
          formato: [LengthLimitingTextInputFormatter(18), _Mayusculas()],
          alCambiar: () => _repetido = false,
        ),
        _texto(
          'nss',
          'NSS',
          _nss,
          falta: f['nss'],
          ayuda: _bien(_nss, nssValido, '11 dígitos'),
          teclado: TextInputType.number,
          formato: [LengthLimitingTextInputFormatter(14)],
          alCambiar: () => _repetido = false,
        ),
      ]),
      EnFila([
        _texto(
          'rfc',
          'RFC',
          _rfc,
          falta: f['rfc'],
          ayuda: _bien(_rfc, rfcValido, '${identificador(_rfc.text).length} caracteres'),
          formato: [LengthLimitingTextInputFormatter(13), _Mayusculas()],
        ),
        _texto('nacionalidad', 'Nacionalidad', _nacionalidad),
      ]),
      const TituloDeSeccion('Para contactarlo (si quieres)'),
      EnFila([
        _texto('telefono', 'Teléfono', _telefono, teclado: TextInputType.phone),
        _texto('correo', 'Correo', _correo, teclado: TextInputType.emailAddress),
      ]),
      EnFila([
        _texto('emergencia', 'En caso de emergencia, ¿a quién llamamos?', _emergencia),
        _texto('emergencia-tel', 'Su teléfono', _emergenciaTel, teclado: TextInputType.phone),
      ]),
      _texto('parentesco', 'Parentesco', _parentesco),
    ];
  }

  List<Widget> _paso2() {
    final f = _faltasDel2;
    final sinServicios = _servicios?.isFailure ?? false;

    return [
      Align(
        alignment: Alignment.centerLeft,
        child: Segmentos(
          children: [
            for (final (d, texto) in [
              (DondeTrabaja.servicio, 'En un servicio'),
              (DondeTrabaja.sucursal, 'En una sucursal'),
              (DondeTrabaja.todaviaNo, 'Todavía no sé'),
            ])
              Segmento(
                key: Key('alta-donde-${d.name}'),
                texto: texto,
                marcado: _donde == d,
                alPulsar: d == DondeTrabaja.servicio && sinServicios
                    ? null
                    : () => setState(() {
                        _donde = d;
                        _conFaltas = false;
                      }),
              ),
          ],
        ),
      ),
      if (sinServicios)
        const NotaConCandado('Para elegir un servicio hace falta el permiso de Comercial.'),
      ...switch (_donde) {
        DondeTrabaja.servicio => _enServicio(f),
        DondeTrabaja.sucursal => _enSucursal(f),
        DondeTrabaja.todaviaNo => [
          CampoDeFecha(
            key: const Key('alta-ingreso'),
            etiqueta: 'Entra a trabajar el',
            dia: _ingreso,
            puedeSerFuturo: true,
            alElegir: (d) => setState(() => _ingreso = d),
          ),
          Text(
            'Queda dado de alta como «Sin asignar». Su servicio o su sucursal se le dan '
            'después, desde su expediente.',
            style: AppTypography.body.copyWith(color: context.colors.textMuted),
          ),
        ],
      },
    ];
  }

  List<Widget> _sueldoYBono(Map<String, String> f, {required bool conReferencia}) => [
    ComoSeLePaga(prefijo: 'alta-sueldo', porDia: _porDia, alCambiar: (v) => setState(() => _porDia = v)),
    EnFila([
      CampoDeImporte(
        key: const Key('alta-sueldo'),
        etiqueta: etiquetaDelSueldo(_porDia),
        campo: _sueldo,
        falta: f['sueldo'],
        alCambiar: () => setState(() {}),
      ),
      CampoDeImporte(
        key: const Key('alta-bono'),
        etiqueta: 'Bono al mes',
        campo: _bono,
        falta: f['bono'],
        alCambiar: () => setState(() {}),
      ),
    ]),
    if (conReferencia)
      const NotaConCandado(
        'Ya vienen con el sueldo de referencia de esa posición. Si a él le toca distinto, '
        'cámbialos aquí: queda como excepción suya.',
      ),
  ];

  List<Widget> _enServicio(Map<String, String> f) {
    final servicios = _servicios;

    if (servicios == null) return const [Center(child: CircularProgressIndicator())];

    final lista = servicios.when(ok: (s) => s, failure: (_) => const <ServicioParaElegir>[]);
    final p = _posicion;

    return [
      RisegSearchSelect<String>(
        key: const Key('alta-servicio'),
        label: 'Servicio',
        hint: 'Escribe el nombre del servicio o del cliente',
        textoSinResultados: 'Ningún servicio activo se llama así.',
        value: _servicioId,
        opciones: [
          for (final s in lista)
            RisegSearchOption(value: s.id, etiqueta: s.nombre, detalle: s.cliente),
        ],
        onChanged: _elegirServicio,
      ),
      if (f['servicio'] case final x?) _Falta(x),
      if (_servicioId != null) ...[
        TituloDeSeccion(switch (_posiciones) {
          Ok(:final value) =>
            '¿En qué posición? · el servicio tiene '
                '${cuantos(value.length, 'contratada', 'contratadas')}',
          _ => '¿En qué posición?',
        }),
        switch (_posiciones) {
          null => const Center(child: CircularProgressIndicator()),
          Err(:final failure) => _Falta(
            'No se pudieron leer sus posiciones. ${MensajesHumanos.deEmpresa(failure)}',
          ),
          Ok(:final value) when value.isEmpty => const _Falta(
            'Este servicio no tiene posiciones contratadas vigentes. Elige otro, o dalo de '
            'alta sin servicio.',
          ),
          Ok(:final value) => Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final x in value)
                TarjetaDePosicion(
                  key: Key('alta-posicion-${x.lineaId}'),
                  posicion: x,
                  puesto: _puestos[x.puestoId],
                  turno: _modalidades[x.modalidadId],
                  elegida: x.lineaId == _lineaId,
                  alElegir: () => _elegirPosicion(x),
                ),
            ],
          ),
        },
        if (f['posicion'] case final x?) _Falta(x),
        if (p != null && p.llena)
          AvisoDeDinero(
            key: const Key('alta-llena'),
            tono: TonoDelAviso.ambar,
            titulo: 'Esta posición ya está llena: ${p.asignados} de ${p.plazas}',
            detalle: 'Puedes seguir si es una cobertura o una suplencia. Sólo te avisamos.',
          ),
      ],
      EnFila([
        CampoDeFecha(
          key: const Key('alta-ingreso'),
          etiqueta: 'Entra a trabajar el',
          dia: _ingreso,
          puedeSerFuturo: true,
          alElegir: (d) => setState(() => _ingreso = d),
        ),
        DatoFijo(
          key: const Key('alta-turno'),
          etiqueta: 'Turno',
          valor: p == null
              ? 'El de la posición'
              : [
                  _modalidades[p.modalidadId] ?? p.nombre,
                  if (p.turno case final t?) conMayuscula(t),
                ].join(' · '),
        ),
      ]),
      ..._sueldoYBono(f, conReferencia: p?.sueldo != null),
    ];
  }

  List<Widget> _enSucursal(Map<String, String> f) {
    final sucursales = _sucursales;

    if (sucursales == null) return const [Center(child: CircularProgressIndicator())];

    return [
      if (sucursales case Err())
        const NotaConCandado('Para elegir una sucursal hace falta el permiso de Organización.')
      else
        EnFila([
          RisegSelect<String>(
            key: const Key('alta-sucursal'),
            label: 'Sucursal',
            value: _sucursalId,
            errorText: f['sucursal'],
            items: [
              for (final s in sucursales.when(ok: (s) => s, failure: (_) => const <OpcionParaElegir>[]))
                RisegSelectItem(value: s.id, label: s.nombre),
            ],
            onChanged: (v) => setState(() => _sucursalId = v),
          ),
          RisegSelect<String>(
            key: const Key('alta-puesto'),
            label: 'Puesto',
            value: _puestoId,
            errorText: f['puesto'],
            items: [
              for (final MapEntry(:key, :value) in _puestos.entries)
                RisegSelectItem(value: key, label: value),
            ],
            onChanged: (v) => setState(() => _puestoId = v),
          ),
        ]),
      CampoDeFecha(
        key: const Key('alta-ingreso'),
        etiqueta: 'Entra a trabajar el',
        dia: _ingreso,
        puedeSerFuturo: true,
        alElegir: (d) => setState(() => _ingreso = d),
      ),
      ..._sueldoYBono(f, conReferencia: false),
    ];
  }

  Future<void> _elegirFoto() async {
    final f = await widget.elegir(const ['jpg', 'jpeg', 'png']);

    if (f != null && mounted) setState(() => _foto = f);
  }

  Future<void> _agregarDocumento() async {
    final tipo = _tipoElegido;

    if (tipo == null) return;

    final f = await widget.elegir(const ['pdf']);

    if (f == null || !mounted) return;

    setState(() {
      // UNA INE SÓLO HAY UNA: elegir otra cambia la anterior.
      final unica = !(_tipos?.where((t) => t.codigo == tipo).firstOrNull?.variasCopias ?? true);
      if (unica) _documentos.removeWhere((d) => d.tipo == tipo);
      _documentos.add((tipo: tipo, nombre: f.nombre, bytes: f.bytes));
      _tipoElegido = null;
    });
  }

  List<Widget> _paso3() {
    final f = _faltasDel3;
    final tipos = _tipos;
    final nombreDe = {for (final t in tipos ?? const <TipoDeDocumento>[]) t.codigo: t.nombre};

    return [
      Row(
        spacing: AppSpacing.lg,
        children: [
          InkWell(
            key: const Key('alta-foto'),
            onTap: _guardando ? null : _elegirFoto,
            customBorder: const CircleBorder(),
            child: _foto == null
                ? const HuecoDeFoto(lado: 92)
                : FotoElegida(bytes: _foto!.bytes, nombre: _nombreCompleto, lado: 92),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Su foto', style: AppTypography.bodyStrong),
                Text(
                  'Una foto de frente, como la de su gafete. JPG o PNG, hasta 5 MB.',
                  style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                ),
                Row(
                  children: [
                    TextButton(
                      key: const Key('alta-elegir-foto'),
                      onPressed: _guardando ? null : _elegirFoto,
                      child: Text(_foto == null ? 'Elegir foto' : 'Cambiar foto'),
                    ),
                    if (_foto != null)
                      TextButton(
                        key: const Key('alta-quitar-foto'),
                        onPressed: _guardando ? null : () => setState(() => _foto = null),
                        child: const Text('Quitar'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const TituloDeSeccion('Documentos'),
      for (final (i, d) in _documentos.indexed)
        RenglonDeArchivoElegido(
          key: Key('alta-documento-$i'),
          nombre: d.nombre,
          tipo: nombreDe[d.tipo] ?? d.tipo,
          alQuitar: _guardando ? null : () => setState(() => _documentos.removeAt(i)),
        ),
      if (tipos == null)
        const Center(child: CircularProgressIndicator())
      else
        EnFila([
          RisegSelect<String>(
            key: const Key('alta-tipo-documento'),
            label: 'Agregar un documento: primero elige qué es',
            value: _tipoElegido,
            items: [for (final t in tipos) RisegSelectItem(value: t.codigo, label: t.nombre)],
            onChanged: (v) => setState(() => _tipoElegido = v),
          ),
          AlturaDelCampo(
            RisegButton(
              key: const Key('alta-elegir-documento'),
              label: 'Elegir el PDF',
              icon: Icons.upload_file_outlined,
              variant: RisegButtonVariant.secondary,
              onPressed: _tipoElegido == null || _guardando ? null : _agregarDocumento,
            ),
          ),
        ]),
      if (widget.permisos.administraProtegidos) ...[
        const TituloDeSeccion('Dónde le depositas · sólo con permiso de datos protegidos'),
        EnFila([
          RisegSelect<String>(
            key: const Key('alta-banco'),
            label: 'Banco',
            value: _banco,
            errorText: f['banco'],
            items: [
              for (final b in _bancos ?? const <BancoParaElegir>[])
                RisegSelectItem(value: b.codigo, label: b.nombre),
            ],
            onChanged: (v) => setState(() => _banco = v),
          ),
          if (_banco == bancoOtro)
            _texto('otro-banco', 'Nombre del banco', _otroBanco, falta: f['otro-banco'])
          else
            const SizedBox.shrink(),
        ]),
        EnFila([
          _texto(
            'clabe',
            'CLABE',
            _clabe,
            falta: f['clabe'],
            teclado: TextInputType.number,
            formato: [LengthLimitingTextInputFormatter(22)],
          ),
          _texto(
            'cuenta',
            'O número de tarjeta o cuenta',
            _cuenta,
            falta: f['cuenta'],
            teclado: TextInputType.number,
            formato: [LengthLimitingTextInputFormatter(40)],
          ),
        ]),
        Text(
          'Basta con la CLABE o con el número de tarjeta: no hacen falta los dos.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
      Plegable(
        key: const Key('alta-perfil'),
        icono: Icons.school_outlined,
        titulo: 'Escolaridad y experiencia, si quieres',
        detalle: 'Estudios, años en seguridad privada y su último puesto',
        abierto: _conPerfil,
        alPulsar: () => setState(() => _conPerfil = !_conPerfil),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            RisegSelect<String>(
              key: const Key('alta-nivel'),
              label: 'Estudios',
              value: _nivel,
              items: [
                for (final MapEntry(:key, :value) in nivelesDeEstudio.entries)
                  RisegSelectItem(value: key, label: value),
              ],
              onChanged: (v) => setState(() => _nivel = v),
            ),
            EnFila([
              _texto(
                'anios',
                'Años en seguridad privada',
                _anios,
                falta: f['anios'],
                teclado: TextInputType.number,
                formato: [FilteringTextInputFormatter.digitsOnly],
              ),
              _texto(
                'meses',
                'Y meses',
                _meses,
                falta: f['meses'],
                teclado: TextInputType.number,
                formato: [FilteringTextInputFormatter.digitsOnly],
              ),
            ]),
            _texto('ultimo-puesto', 'Su último puesto', _ultimoPuesto),
          ],
        ),
      ),
    ];
  }
}

class _Falta extends StatelessWidget {
  const _Falta(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) =>
      Text(texto, style: AppTypography.caption.copyWith(color: context.colors.error));
}

/// Lo que se escribe se ve en mayúsculas, como lo guarda el servidor.
class _Mayusculas extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue antes, TextEditingValue ahora) =>
      ahora.copyWith(text: ahora.text.toUpperCase());
}

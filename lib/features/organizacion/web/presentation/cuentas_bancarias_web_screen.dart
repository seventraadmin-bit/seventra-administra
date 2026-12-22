import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/cuentas_bancarias_repositorio_http.dart';
import '../modelos/cuenta_bancaria.dart';
import 'piezas_de_organizacion.dart';

/// **Organización › Cuentas bancarias** (Cobranza F1, imagen 5): dónde depositan los
/// clientes. En cada servicio se elige a cuál.
class CuentasBancariasWebScreen extends StatefulWidget {
  const CuentasBancariasWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.puedeEditar,
    required this.guardia,
    super.key,
  });

  final CuentasBancariasRepositorioHttp repositorio;
  final String empresaId;
  final bool puedeEditar;
  final GuardiaDeSalida guardia;

  @override
  State<CuentasBancariasWebScreen> createState() => _CuentasBancariasWebScreenState();
}

class _CuentasBancariasWebScreenState extends State<CuentasBancariasWebScreen> {
  List<CuentaBancaria>? _cuentas;
  Failure? _fallo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(CuentasBancariasWebScreen anterior) {
    super.didUpdateWidget(anterior);

    if (anterior.empresaId != widget.empresaId) {
      _cuentas = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final empresa = widget.empresaId;

    setState(() => _fallo = null);

    final leidas = await widget.repositorio.listar(empresa);

    if (!mounted || widget.empresaId != empresa) return;

    leidas.when(
      ok: (c) => setState(() => _cuentas = c),
      failure: (f) => setState(() => _fallo = f),
    );
  }

  Future<void> _abrir(CuentaBancaria? cuenta) async {
    final cambio = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogoDeCuenta(
        repositorio: widget.repositorio,
        empresaId: widget.empresaId,
        cuenta: cuenta,
        puedeEditar: widget.puedeEditar,
        guardia: widget.guardia,
      ),
    );

    if (cambio == true && mounted) await _cargar();
  }

  /// Las cuentas cuya CLABE se está pidiendo. **Una petición a la vez por cuenta**: dos
  /// toques seguidos no piden dos veces el número completo.
  final Set<String> _copiando = {};

  /// Copia la CLABE completa de [cuenta] al portapapeles.
  ///
  /// **LA LISTA NO TRAE LA CLABE** —sólo los últimos cuatro—, así que se pide la cuenta
  /// con su ruta de una sola, que es la única que enseña el número completo. Esa ruta
  /// exige el mismo permiso que la lista (`company.settings.read`), así que quien ve la
  /// lista puede copiarla y el botón sale siempre. Si aun así el servidor dice 403 —le
  /// quitaron el permiso con la pantalla abierta— o la CLABE llega enmascarada, se dice
  /// con claridad y no se copia nada.
  Future<void> _copiarClabe(CuentaBancaria cuenta) async {
    if (!_copiando.add(cuenta.id)) return;

    final leida = await widget.repositorio.ver(
      empresaId: widget.empresaId,
      cuentaId: cuenta.id,
    );

    _copiando.remove(cuenta.id);
    if (!mounted) return;

    await leida.when(
      ok: (completa) async {
        final clabe = completa.clabe?.trim() ?? '';

        if (clabe.isEmpty) {
          RisegFeedback.showError(context, 'Esta cuenta no tiene CLABE capturada.');
          return;
        }

        // UNA CLABE SON 18 DÍGITOS. Con asteriscos, puntos o menos cifras es una
        // enmascarada: copiarla sería pegar en otro lado un número que no sirve.
        if (!RegExp(r'^\d{18}$').hasMatch(clabe)) {
          RisegFeedback.showError(context, _sinPermisoDeClabe);
          return;
        }

        await Clipboard.setData(ClipboardData(text: clabe));
        if (mounted) RisegFeedback.showSuccess(context, 'CLABE copiada');
      },
      failure: (f) async {
        RisegFeedback.showError(
          context,
          f is ApiHttpFailure && f.statusCode == 403
              ? _sinPermisoDeClabe
              : MensajesHumanos.deMutacion(f),
        );
      },
    );
  }

  static const _sinPermisoDeClabe =
      'No tienes permiso para ver la CLABE completa de esta cuenta.';

  /// ¿Se está mirando la pestaña de las inactivas? Lo activo y lo archivado van
  /// separados, como en el resto de Organización.
  bool _verInactivas = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.canvas,
    body: SafeArea(
      // COLUMNA Y NO LISTA PEREZOSA: son unas cuantas cuentas, y así ninguna tarjeta
      // se desmonta al salir de la vista.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Portada(
              activas: _cuentas?.where((c) => c.activa).length,
              alAgregar: widget.puedeEditar ? () => _abrir(null) : null,
            ),
            const SizedBox(height: AppSpacing.lg),
            _cuerpo(),
          ],
        ),
      ),
    ),
  );

  Widget _cuerpo() {
    if (_fallo case final fallo?) {
      return RisegEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron leer las cuentas',
        message: MensajesHumanos.deMutacion(fallo),
        primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
      );
    }

    final cuentas = _cuentas;

    if (cuentas == null) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (cuentas.isEmpty) {
      return const RisegEmptyState(
        icon: Icons.account_balance_outlined,
        title: 'Todavía no hay cuentas',
        message:
            'Agrega la cuenta donde te depositan. Después la eliges al decir cómo se cobra '
            'cada servicio.',
      );
    }

    final activas = cuentas.where((c) => c.activa).toList();
    final inactivas = cuentas.where((c) => !c.activa).toList();
    final visibles = _verInactivas ? inactivas : activas;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: PestanasDeEstado(
            activas: activas.length,
            inactivas: inactivas.length,
            enInactivas: _verInactivas,
            alElegir: (v) => setState(() => _verInactivas = v),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (visibles.isEmpty && (_verInactivas || !widget.puedeEditar))
          RisegEmptyState(
            icon: Icons.account_balance_outlined,
            title: _verInactivas
                ? 'No hay cuentas inactivas'
                : 'Todas las cuentas están inactivas',
            message: _verInactivas
                ? 'Cuando desactives una cuenta, aparecerá aquí.'
                : 'Están en la pestaña «Inactivas».',
          )
        else
          CuadriculaDeTarjetas(
            hijos: [
              for (final (i, c) in cuentas.indexed)
                if (c.activa != _verInactivas)
                  // EL COLOR DEL PLÁSTICO POR SU LUGAR EN LA LISTA COMPLETA, no en la
                  // pestaña: así una cuenta no cambia de color al desactivar otra.
                  _Plastico(
                    cuenta: c,
                    indice: i,
                    alTocar: () => _abrir(c),
                    alCopiarClabe: () => _copiarClabe(c),
                  ),

              // LA TARJETA PUNTEADA SÓLO DONDE SE PUEDE AGREGAR: en las activas y con
              // permiso. Entre las inactivas no se da de alta nada.
              if (widget.puedeEditar && !_verInactivas)
                TarjetaPunteada(
                  key: const Key('cuentas-agregar-otra'),
                  alPulsar: () => _abrir(null),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add, size: 30, color: context.colors.accent),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Agregar otra cuenta',
                        style: AppTypography.bodyStrong.copyWith(
                          color: context.colors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Las monedas con su nombre, para el plástico de cada cuenta.
const _nombresDeMoneda = {'MXN': 'Pesos (MXN)', 'USD': 'Dólares (USD)'};

/// La portada azul: cuántas cuentas activas hay y «Nueva cuenta».
class _Portada extends StatelessWidget {
  const _Portada({required this.activas, required this.alAgregar});

  /// Nulo mientras no se leen: entonces no se dice un número.
  final int? activas;

  /// Nulo sin permiso: el botón no se pinta.
  final VoidCallback? alAgregar;

  @override
  Widget build(BuildContext context) {
    final n = activas;

    final texto = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RotuloClaro('Cuentas bancarias'),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          switch (n) {
            null => 'Tus cuentas',
            0 => 'Sin cuentas activas',
            1 => '1 cuenta activa',
            _ => '$n cuentas activas',
          },
          style: AppTypography.heading1.copyWith(color: Colors.white, fontSize: 30),
        ),
        const TextoClaro(
          'Donde te depositan tus clientes. En cada servicio eliges a cuál.',
        ),
      ],
    );

    final boton = alAgregar == null
        ? null
        : BotonDePortada(
            key: const Key('cuentas-nueva'),
            texto: 'Nueva cuenta',
            icono: Icons.add,
            alPulsar: alAgregar,
          );

    return PortadaAzul(
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth >= 640
            ? Row(
                children: [
                  Expanded(child: texto),
                  if (boton != null) boton,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.md,
                children: [texto, if (boton != null) boton],
              ),
      ),
    );
  }
}

/// Una cuenta como el plástico de su banco: alias, banco, los últimos cuatro, la moneda
/// y cuántos servicios la usan.
///
/// **Sin la CLABE a la vista**: la lista sólo trae los últimos cuatro. «Copiar CLABE»
/// la pide al servidor en el momento y la deja en el portapapeles sin enseñarla.
class _Plastico extends StatelessWidget {
  const _Plastico({
    required this.cuenta,
    required this.indice,
    required this.alTocar,
    required this.alCopiarClabe,
  });

  final CuentaBancaria cuenta;
  final int indice;
  final VoidCallback alTocar;
  final VoidCallback alCopiarClabe;

  static const _radio = BorderRadius.all(Radius.circular(18));

  /// Los plásticos, por turno. **Una inactiva va siempre en gris**: de lejos tiene que
  /// verse que ya no se usa.
  static const _tonos = [
    [Color(0xFF1F4F93), Color(0xFF122F5C), AppColors.tinta],
    [Color(0xFFA8231F), Color(0xFF7E1A1A), Color(0xFF561111)],
    AppColors.tarjetaDeVerde,
    [Color(0xFF4A4A55), Color(0xFF2E2E38), Color(0xFF1C1C22)],
  ];

  static const _gris = [Color(0xFF8A8F98), Color(0xFF636872), Color(0xFF4B4F57)];

  @override
  Widget build(BuildContext context) {
    final claro = AppTypography.body.copyWith(color: Colors.white.withValues(alpha: 0.85));
    final servicios = switch (cuenta.servicios) {
      0 => 'ningún servicio la usa',
      1 => '1 servicio la usa',
      final n => '$n servicios la usan',
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _radio,
        boxShadow: [
          BoxShadow(
            color: AppColors.tinta.withValues(alpha: 0.18),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: _radio,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: cuenta.activa ? _tonos[indice % _tonos.length] : _gris,
            ),
          ),
          child: InkWell(
            key: Key('cuenta-abrir-${cuenta.id}'),
            onTap: alTocar,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconoEnRecuadro(
                        Icons.account_balance_outlined,
                        fondo: Colors.white.withValues(alpha: 0.16),
                        tinta: Colors.white,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cuenta.alias,
                              style: AppTypography.heading3.copyWith(color: Colors.white),
                            ),
                            Text(cuenta.banco, style: claro),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: AppRadius.fullRadius,
                        ),
                        child: Text(
                          cuenta.activa ? 'Activa' : 'Inactiva',
                          style: AppTypography.caption.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  // LOS ÚLTIMOS CUATRO EN SU PROPIO TEXTO: el número completo sólo se ve
                  // al abrir la cuenta, y los puntos dicen que hay más sin decir cuánto.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '••••  ••••',
                        style: AppTypography.heading3.copyWith(
                          color: Colors.white.withValues(alpha: 0.75),
                          letterSpacing: 3,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(
                        cuenta.ultimosCuatro,
                        style: AppTypography.heading1.copyWith(
                          color: Colors.white,
                          fontSize: 26,
                          letterSpacing: 4,
                          fontFeatures: AppTypography.dataFeatures,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.xxs,
                    children: [
                      Text(_nombresDeMoneda[cuenta.moneda] ?? cuenta.moneda, style: claro),
                      Text(servicios, style: claro),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  // UN BOTÓN DENTRO DE LA TARJETA QUE SE TOCA: el toque del botón es
                  // suyo y no abre la cuenta.
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: Key('cuenta-copiar-clabe-${cuenta.id}'),
                      onPressed: alCopiarClabe,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      // EL BLANCO VA EN EL ÍCONO Y EN EL TEXTO MISMOS: el tema de la app
                      // pinta el texto de los botones con su azul, y sobre el plástico
                      // oscuro no se leía (ronda de la etapa 15).
                      icon: const Icon(
                        Icons.copy_outlined,
                        size: 16,
                        color: Colors.white,
                      ),
                      label: const Text(
                        'Copiar CLABE',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ClavesDeCuenta {
  const ClavesDeCuenta();

  Key get alias => const Key('cuenta-alias');
  Key get banco => const Key('cuenta-banco');
  Key get otroBanco => const Key('cuenta-otro-banco');
  Key get clabe => const Key('cuenta-clabe');
  Key get numero => const Key('cuenta-numero');
  Key get moneda => const Key('cuenta-moneda');
  Key get estatus => const Key('cuenta-estatus');
  Key get guardar => const Key('cuenta-guardar');
}

const ClavesDeCuenta clavesDeCuenta = ClavesDeCuenta();

class _DialogoDeCuenta extends StatefulWidget {
  const _DialogoDeCuenta({
    required this.repositorio,
    required this.empresaId,
    required this.cuenta,
    required this.puedeEditar,
    required this.guardia,
  });

  final CuentasBancariasRepositorioHttp repositorio;
  final String empresaId;

  /// Nula al dar de alta.
  final CuentaBancaria? cuenta;
  final bool puedeEditar;
  final GuardiaDeSalida guardia;

  @override
  State<_DialogoDeCuenta> createState() => _DialogoDeCuentaState();
}

class _DialogoDeCuentaState extends State<_DialogoDeCuenta>
    with DeclaraSuTrabajoSinGuardar<_DialogoDeCuenta> {
  final _alias = TextEditingController();
  final _otroBanco = TextEditingController();
  final _clabe = TextEditingController();
  final _numero = TextEditingController();

  String? _banco;
  String? _moneda;

  List<Banco>? _bancos;
  Failure? _fallo;
  bool _guardando = false;
  Map<String, String> _errores = const {};
  String? _rechazo;

  /// Se toma al abrir y otra vez al llegar la cuenta. 🚫 Perezosa se calcularía cuando ya
  /// hay cambios, y nunca se preguntaría antes de tirarlos.
  late String _inicial;

  static const _monedas = {'MXN': 'Pesos (MXN)', 'USD': 'Dólares (USD)'};

  bool get _habilitado => widget.puedeEditar && !_guardando;

  String get _huella => [
    for (final c in [_alias, _otroBanco, _clabe, _numero]) c.text.trim(),
    _banco,
    _moneda,
  ].join('|');

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  bool get hayCambiosSinGuardar => _huella != _inicial;

  @override
  String get queSePierde => widget.cuenta == null
      ? 'la cuenta bancaria nueva'
      : 'los cambios de la cuenta «${widget.cuenta!.alias}»';

  @override
  void initState() {
    super.initState();
    _inicial = _huella;
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [_alias, _otroBanco, _clabe, _numero]) {
      c.dispose();
    }

    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);

    final bancos = await widget.repositorio.bancos(widget.empresaId);
    final cuenta = widget.cuenta;
    final completa = cuenta == null
        ? null
        : await widget.repositorio.ver(empresaId: widget.empresaId, cuentaId: cuenta.id);

    if (!mounted) return;

    setState(() {
      completa?.when(
        ok: (c) {
          _alias.text = c.alias;
          _otroBanco.text = c.otroBanco ?? '';
          _clabe.text = c.clabe ?? '';
          _numero.text = c.numero ?? '';
          _banco = c.bancoCodigo;
          _moneda = c.moneda;
          _inicial = _huella;
        },
        failure: (f) => _fallo = f,
      );
      bancos.when(ok: (b) => _bancos = b, failure: (f) => _fallo = f);
    });
  }

  Future<void> _guardar() async {
    final clabe = _clabe.text.replaceAll(RegExp(r'[\s-]'), '');
    final numero = _numero.text.trim();
    final otro = _banco == Banco.otro ? _otroBanco.text.trim() : '';

    final errores = {
      if (_alias.text.trim().isEmpty) 'alias': 'Ponle un nombre a la cuenta.',
      if (_banco == null) 'bankCode': 'Elige el banco.',
      if (_banco == Banco.otro && otro.isEmpty)
        'bankOtherName': 'Escribe el nombre del banco.',
      if (clabe.isEmpty && numero.isEmpty)
        'clabe': 'Captura la CLABE o el número de cuenta: hace falta al menos uno.'
      else if (clabe.isNotEmpty && clabe.length != 18)
        'clabe': 'La CLABE lleva 18 dígitos y escribiste ${clabe.length}.',
      if (numero.isNotEmpty && numero.length < 4)
        'accountNumber': 'El número de cuenta lleva al menos 4 caracteres.',
      if (_moneda == null) 'currency': 'Elige la moneda de la cuenta.',
    };

    setState(() {
      _errores = errores;
      _rechazo = null;
    });

    if (errores.isNotEmpty) return;

    setState(() => _guardando = true);

    final resultado = await widget.repositorio.guardar(
      empresaId: widget.empresaId,
      cuentaId: widget.cuenta?.id,
      alias: _alias.text.trim(),
      bancoCodigo: _banco!,
      otroBanco: otro.isEmpty ? null : otro,
      clabe: clabe.isEmpty ? null : clabe,
      numero: numero.isEmpty ? null : numero,
      moneda: _moneda!,
    );

    if (!mounted) return;

    resultado.when(ok: (_) => Navigator.of(context).pop(true), failure: _rechazar);
  }

  Future<void> _cambiarEstatus(CuentaBancaria cuenta) async {
    setState(() {
      _guardando = true;
      _rechazo = null;
    });

    final resultado = await widget.repositorio.cambiarEstatus(
      empresaId: widget.empresaId,
      cuentaId: cuenta.id,
      activa: !cuenta.activa,
    );

    if (!mounted) return;

    resultado.when(ok: (_) => Navigator.of(context).pop(true), failure: _rechazar);
  }

  void _rechazar(Failure fallo) {
    final mensaje = MensajesHumanos.deMutacion(fallo);
    final campo = fallo is ApiHttpFailure ? fallo.extra['field'] : null;

    setState(() {
      _guardando = false;
      _errores = campo is String ? {campo: mensaje} : const {};
      _rechazo = mensaje;
    });
  }

  void _cambio(String campo) => setState(() {
    _errores = {..._errores}..remove(campo);
    _rechazo = null;
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cuenta = widget.cuenta;
    final bancos = _bancos;

    return AlertDialog(
      title: Text(cuenta?.alias ?? 'Nueva cuenta bancaria'),
      content: SizedBox(
        width: 600,
        child: _fallo != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(MensajesHumanos.deMutacion(_fallo!), style: AppTypography.body),
                  const SizedBox(height: AppSpacing.sm),
                  RisegButton(
                    label: 'Intentar de nuevo',
                    variant: RisegButtonVariant.secondary,
                    onPressed: _cargar,
                  ),
                ],
              )
            : bancos == null
            ? const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RisegCuadricula(
                      celdas: [
                        RisegCelda.media(
                          RisegTextField(
                            key: clavesDeCuenta.alias,
                            label: 'Nombre para reconocerla',
                            controller: _alias,
                            enabled: _habilitado,
                            errorText: _errores['alias'],
                            inputFormatters: [LengthLimitingTextInputFormatter(80)],
                            onChanged: (_) => _cambio('alias'),
                          ),
                        ),
                        RisegCelda.media(
                          RisegSelect<String>(
                            key: clavesDeCuenta.banco,
                            label: 'Banco',
                            value: _banco,
                            hint: 'Elige',
                            enabled: _habilitado,
                            errorText: _errores['bankCode'],
                            items: [
                              for (final b in bancos)
                                RisegSelectItem(value: b.codigo, label: b.nombre),
                              // UN BANCO QUE SALIÓ DEL CATÁLOGO SIGUE SIENDO EL DE ESTA CUENTA.
                              if (_banco != null && !bancos.any((b) => b.codigo == _banco))
                                RisegSelectItem(
                                  value: _banco!,
                                  label: cuenta?.banco ?? _banco!,
                                ),
                            ],
                            onChanged: (v) {
                              _banco = v;
                              _cambio('bankCode');
                            },
                          ),
                        ),
                        if (_banco == Banco.otro)
                          RisegCelda.ancha(
                            RisegTextField(
                              key: clavesDeCuenta.otroBanco,
                              label: '¿Qué banco?',
                              controller: _otroBanco,
                              enabled: _habilitado,
                              errorText: _errores['bankOtherName'],
                              inputFormatters: [LengthLimitingTextInputFormatter(120)],
                              onChanged: (_) => _cambio('bankOtherName'),
                            ),
                          ),
                        RisegCelda.media(
                          RisegTextField(
                            key: clavesDeCuenta.clabe,
                            label: 'CLABE (18 dígitos)',
                            controller: _clabe,
                            enabled: _habilitado,
                            keyboardType: TextInputType.number,
                            errorText: _errores['clabe'],
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[0-9 -]')),
                              LengthLimitingTextInputFormatter(24),
                            ],
                            onChanged: (_) => _cambio('clabe'),
                          ),
                        ),
                        RisegCelda.media(
                          RisegTextField(
                            key: clavesDeCuenta.numero,
                            label: 'Número de cuenta (opcional)',
                            controller: _numero,
                            enabled: _habilitado,
                            errorText: _errores['accountNumber'],
                            inputFormatters: [LengthLimitingTextInputFormatter(32)],
                            onChanged: (_) => _cambio('accountNumber'),
                          ),
                        ),
                        RisegCelda.media(
                          RisegSelect<String>(
                            key: clavesDeCuenta.moneda,
                            label: 'Moneda',
                            value: _moneda,
                            hint: 'Elige',
                            enabled: _habilitado,
                            errorText: _errores['currency'],
                            items: [
                              for (final m in {
                                ..._monedas.keys,
                                if (_moneda != null) _moneda!,
                              })
                                RisegSelectItem(value: m, label: _monedas[m] ?? m),
                            ],
                            onChanged: (v) {
                              _moneda = v;
                              _cambio('currency');
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'El número completo sólo se ve aquí. En los demás lugares salen los '
                      'últimos cuatro.',
                      style: AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                    if (cuenta != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      _usoDeLaCuenta(cuenta),
                    ],
                    if (_rechazo case final r?) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(r, style: AppTypography.caption.copyWith(color: colors.error)),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.of(context).pop(),
          child: Text(widget.puedeEditar ? 'Cancelar' : 'Cerrar'),
        ),
        if (widget.puedeEditar && bancos != null && _fallo == null)
          FilledButton(
            key: clavesDeCuenta.guardar,
            onPressed: _guardando ? null : _guardar,
            child: const Text('Guardar'),
          ),
      ],
    );
  }

  /// 🚫 **Una cuenta en uso no se desactiva**, y se dice por qué en vez de ofrecer un botón
  /// que contesta que no.
  Widget _usoDeLaCuenta(CuentaBancaria cuenta) {
    final colors = context.colors;

    if (cuenta.activa && cuenta.servicios > 0) {
      final quienes = cuenta.servicios == 1
          ? 'La usa 1 servicio: para desactivarla, primero cámbiale la cuenta.'
          : 'La usan ${cuenta.servicios} servicios: para desactivarla, primero cámbiales la '
                'cuenta.';

      return Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: colors.infoBg,
          borderRadius: AppRadius.mdRadius,
          border: Border.all(color: colors.info),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: colors.info),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(quienes, style: AppTypography.caption)),
          ],
        ),
      );
    }

    if (!widget.puedeEditar) return const SizedBox.shrink();

    return Row(
      children: [
        Expanded(
          child: Text(
            cuenta.activa
                ? 'Ningún servicio la usa: se puede desactivar.'
                : 'Está inactiva: no se puede elegir en un servicio.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ),
        RisegButton(
          key: clavesDeCuenta.estatus,
          label: cuenta.activa ? 'Desactivar' : 'Activar',
          variant: RisegButtonVariant.secondary,
          size: RisegButtonSize.compact,
          onPressed: _guardando ? null : () => _cambiarEstatus(cuenta),
        ),
      ],
    );
  }
}

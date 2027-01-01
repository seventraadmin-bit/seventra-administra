import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

import '../../../../core/branding/fondo_azul_seventra.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../cumple/web/presentation/piezas_de_cumple.dart' show ColoresDeCumple, TemaDeCumple;
import '../../presentation/auth/widgets/auth_identity_panel.dart';
import 'cuenta_publica_repositorio.dart';
import 'enlace_de_cuenta.dart';

/// El largo mínimo que se anuncia antes de escribir. **No es la regla**: la impone el
/// servidor (`AuthOptions.MinPasswordLength`, 12 por omisión) y aquí sólo se evita un viaje
/// a quien se quedó corto.
const int minimoDeContrasena = 12;

enum _Vista { cargando, inicio, listo, caduco, revisa, sinRed, rechazo }

/// ENTRADA Y SEGURIDAD (28-dic-2026, D-19) · verificar el correo, elegir contraseña nueva y
/// aceptar las tres invitaciones, dentro de la web.
///
/// Las mismas reglas que la página del servidor que reemplaza:
///  · **no se canjea sola**: hay que pulsar el botón (los antivirus de correo siguen los
///    enlaces sin que nadie haga clic);
///  · **vencido y ya usado se dicen igual**: el servidor no los distingue, y es a propósito;
///  · la invitación **consulta antes de pedir**, y no pide contraseña a quien ya tiene cuenta.
class CuentaPublicaScreen extends StatefulWidget {
  const CuentaPublicaScreen({
    required this.repositorio,
    required this.hayEnlace,
    required this.alIniciarSesion,
    super.key,
  });

  final CuentaPublicaRepositorio repositorio;
  final bool hayEnlace;

  /// Lleva a la entrada (`app.seventra.mx`).
  final VoidCallback alIniciarSesion;

  @override
  State<CuentaPublicaScreen> createState() => _CuentaPublicaScreenState();
}

class _CuentaPublicaScreenState extends State<CuentaPublicaScreen> {
  final _nombre = TextEditingController();
  final _clave = TextEditingController();
  final _otra = TextEditingController();
  final _correo = TextEditingController();

  late _Vista _vista;
  Map<String, Object?> _invitacion = const {};
  bool _pideClave = true;
  bool _rfcExtra = false;
  bool _enviando = false;
  String? _pista;
  String? _motivo;

  PaginaDeCuenta get _pagina => widget.repositorio.pagina;

  @override
  void initState() {
    super.initState();
    if (!widget.hayEnlace) {
      _vista = _Vista.caduco;
    } else if (_pagina.esInvitacion) {
      _vista = _Vista.cargando;
      _consultar();
    } else {
      _vista = _Vista.inicio;
      _pideClave = _pagina == PaginaDeCuenta.restablecer;
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _clave.dispose();
    _otra.dispose();
    _correo.dispose();
    super.dispose();
  }

  Future<void> _consultar() async {
    setState(() => _vista = _Vista.cargando);
    final r = await widget.repositorio.consultarInvitacion();
    if (!mounted) return;
    r.when(
      ok: (d) => setState(() {
        _invitacion = d;
        _pideClave = d['requiresPassword'] != false;
        _nombre.text = (d['displayName'] as String?) ?? '';
        _vista = _Vista.inicio;
      }),
      failure: (f) => setState(
        () => _vista = f is ApiHttpFailure && f.statusCode == 404 ? _Vista.caduco : _Vista.sinRed,
      ),
    );
  }

  /// Largo y que coincidan. Se lee el valor crudo: una contraseña con espacios lo es.
  bool _claveValida() {
    if (!_pideClave) return true;
    final p1 = _clave.text;
    if (p1.isEmpty) {
      setState(() => _pista = 'Escribe tu contraseña.');
      return false;
    }
    if (p1.length < minimoDeContrasena) {
      setState(() => _pista = 'Necesita $minimoDeContrasena caracteres y llevas ${p1.length}.');
      return false;
    }
    if (p1 != _otra.text) {
      setState(() => _pista = 'Las dos no son iguales. Revísalas.');
      return false;
    }
    return true;
  }

  Future<void> _enviar() async {
    setState(() => _pista = null);
    if (_pagina.esInvitacion && _pideClave && _nombre.text.isEmpty) {
      setState(() => _pista = 'Escribe tu nombre.');
      return;
    }
    if (_pagina != PaginaDeCuenta.verificarCorreo && !_claveValida()) return;

    setState(() => _enviando = true);
    final repo = widget.repositorio;
    final r = switch (_pagina) {
      PaginaDeCuenta.verificarCorreo => await repo.verificarCorreo(),
      PaginaDeCuenta.restablecer => await repo.restablecer(_clave.text),
      _ => await repo.aceptar(
        nombre: _pideClave ? _nombre.text : null,
        contrasena: _pideClave ? _clave.text : null,
        rfcExtraDaysExcluded: _pagina == PaginaDeCuenta.aceptarProveedor ? _rfcExtra : null,
      ),
    };
    if (!mounted) return;

    r.when(
      ok: (_) => setState(() {
        _enviando = false;
        _vista = _Vista.listo;
      }),
      failure: (f) => setState(() {
        _enviando = false;
        if (f is! ApiHttpFailure) {
          _vista = _Vista.sinRed;
          return;
        }
        // Lo ESCRITO no sirvió (la invitación a una empresa o del proveedor, o una
        // contraseña que no cumple la regla): se queda en el formulario y se dice qué
        // corregir, sin gastar el enlace.
        final esDeLoEscrito = f.statusCode == 400 &&
            _pideClave &&
            (f.codigo == null || !f.codigo!.endsWith('_invalido')) &&
            _pagina != PaginaDeCuenta.verificarCorreo;
        if (esDeLoEscrito) {
          _pista = f.message;
          return;
        }
        if (f.statusCode == 404 || f.statusCode == 410 || f.statusCode == 400) {
          _vista = _Vista.caduco;
          return;
        }
        _motivo = f.statusCode >= 500 ? null : f.message;
        _vista = _motivo == null ? _Vista.sinRed : _Vista.rechazo;
      }),
    );
  }

  Future<void> _pedirOtro() async {
    if (_correo.text.isEmpty) return;
    setState(() => _enviando = true);
    final r = await widget.repositorio.pedirOtro(_correo.text);
    if (!mounted) return;
    setState(() {
      _enviando = false;
      _vista = r.when(ok: (_) => _Vista.revisa, failure: (_) => _Vista.sinRed);
    });
  }

  ({String titulo, String entradilla, String boton, String exito}) get _textos => switch (_pagina) {
    PaginaDeCuenta.verificarCorreo => (
      titulo: 'Verifica tu correo',
      entradilla: 'Confirma que esta dirección es tuya y tu cuenta queda activa.',
      boton: 'Verificar mi correo',
      exito: 'Tu correo quedó verificado',
    ),
    PaginaDeCuenta.restablecer => (
      titulo: 'Elige una contraseña nueva',
      entradilla: 'Será la que uses para entrar a SEVENTRA. Al guardarla se cierran tus sesiones abiertas.',
      boton: 'Guardar mi contraseña',
      exito: 'Tu contraseña quedó guardada',
    ),
    PaginaDeCuenta.aceptarInvitacion => (
      titulo: _pideClave ? 'Te invitaron a SEVENTRA' : 'Ya tienes cuenta',
      entradilla: 'Vas a quedar como propietario de ${_invitacion['organizationName'] ?? 'tu organización'}.',
      boton: 'Aceptar la invitación',
      exito: 'Tu organización quedó creada',
    ),
    PaginaDeCuenta.aceptarAcceso => (
      titulo: _pideClave ? 'Crea tu cuenta' : 'Ya tienes cuenta',
      entradilla: '${_invitacion['invitedByName'] ?? 'Alguien'} te invitó a '
          '${_invitacion['companyName'] ?? 'su empresa'}. Entrarás con ${_invitacion['email'] ?? 'tu correo'}.',
      boton: _pideClave ? 'Crear mi cuenta' : 'Aceptar la invitación',
      exito: 'Ya tienes tu lugar',
    ),
    PaginaDeCuenta.aceptarProveedor => (
      titulo: _pideClave ? 'Crea tu cuenta' : 'Ya tienes cuenta',
      entradilla: '${_invitacion['clientCompanyName'] ?? 'Tu cliente'} te invitó a entregar tus documentos '
          'en SEVENTRA Cumple. Tu cuenta será el correo ${_invitacion['email'] ?? ''}.',
      boton: _pideClave ? 'Crear mi cuenta' : 'Aceptar la invitación',
      exito: 'Tu empresa quedó ligada',
    ),
  };

  /// La invitación de un proveedor es siempre de **SEVENTRA Cumple**: verde de punta a punta.
  bool get _deCumple => _pagina == PaginaDeCuenta.aceptarProveedor;

  @override
  Widget build(BuildContext context) {
    final pantalla = _pantalla(context);
    return _deCumple ? TemaDeCumple(child: pantalla) : pantalla;
  }

  Widget _pantalla(BuildContext context) => Builder(builder: _construir);

  Widget _construir(BuildContext context) {
    final colors = context.colors;
    final contenido = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: switch (_vista) {
        _Vista.cargando => const Center(child: CircularProgressIndicator()),
        _Vista.inicio => _formulario(colors),
        _Vista.listo => _final(
          colors,
          titulo: _textos.exito,
          cuerpo: switch (_pagina) {
            PaginaDeCuenta.restablecer => 'Ya puedes entrar con tu contraseña nueva.',
            PaginaDeCuenta.aceptarProveedor =>
              'Ya puedes entrar a SEVENTRA Cumple con tu correo y tu contraseña y subir tus documentos.',
            _ => 'Ya puedes entrar con tu correo y tu contraseña.',
          },
          conEntrar: true,
        ),
        _Vista.caduco => _caduco(colors),
        _Vista.revisa => _final(
          colors,
          titulo: 'Revisa tu correo',
          cuerpo: 'Si ese correo tiene cuenta, te llegará un enlace nuevo en unos minutos. '
              'Si no lo ves, busca en el correo no deseado.',
          conEntrar: false,
        ),
        _Vista.sinRed => _final(
          colors,
          titulo: 'No pudimos conectar',
          cuerpo: 'Revisa tu conexión y vuelve a intentarlo. El enlace sigue sirviendo.',
          conEntrar: false,
          reintentar: true,
        ),
        _Vista.rechazo => _final(
          colors,
          titulo: 'No se pudo completar',
          cuerpo: _motivo ?? 'Vuelve a abrir el enlace del correo.',
          conEntrar: false,
        ),
      },
    );

    return Scaffold(
      key: Key('cuenta_${_pagina.name}'),
      backgroundColor: colors.surface,
      body: LayoutBuilder(
        builder: (context, l) {
          if (l.maxWidth >= 900) {
            return Row(
              children: [
                Expanded(
                  flex: 4,
                  child: AuthIdentityPanel(
                    azul: true,
                    soloSeventra: true,
                    cumple: _deCumple,
                    bienvenidaTitulo: switch (_pagina) {
                      PaginaDeCuenta.restablecer => 'Recupera tu contraseña',
                      PaginaDeCuenta.aceptarProveedor => 'Tus documentos, una sola vez',
                      _ => 'Tu empresa, en un solo lugar',
                    },
                    bienvenidaMensaje: switch (_pagina) {
                      PaginaDeCuenta.restablecer => 'Elige una nueva y sigue donde te quedaste.',
                      PaginaDeCuenta.aceptarProveedor =>
                        'Súbelos en SEVENTRA Cumple y tus clientes ven lo que les toca, sin correos ni portales.',
                      _ => 'Administración, cumplimiento y operación, siempre al día.',
                    },
                    pie: 'app.seventra.mx · conexión segura',
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: Center(
                    child: SingleChildScrollView(padding: const EdgeInsets.all(AppSpacing.xxl), child: contenido),
                  ),
                ),
              ],
            );
          }
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_deCumple) ...[
                    const _MarcaDeCumpleAngosta(),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  contenido,
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _formulario(AppColorScheme colors) {
    final t = _textos;
    final proveedor = _pagina == PaginaDeCuenta.aceptarProveedor;
    final estados = (_invitacion['states'] as List? ?? const [])
        .map((e) => e is Map ? '${e['name'] ?? ''}' : '$e')
        .where((e) => e.isNotEmpty)
        .toList();

    return Column(
      key: const Key('cuenta_formulario'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.titulo, style: AppTypography.heading2),
        const SizedBox(height: AppSpacing.xs),
        Text(t.entradilla, style: AppTypography.body.copyWith(color: colors.textMuted)),
        if (proveedor) ...[
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: ColoresDeCumple.verdeSuave,
              border: Border.all(color: ColoresDeCumple.verde.withValues(alpha: 0.35)),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${_invitacion['legalName'] ?? ''}', style: AppTypography.body.copyWith(fontWeight: FontWeight.w700)),
                Text('RFC ${_invitacion['rfc'] ?? ''} · ${_invitacion['serviceDescription'] ?? ''}', style: AppTypography.body),
                if (estados.isNotEmpty) Text('Estados: ${estados.join(', ')}', style: AppTypography.caption),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'No te cuesta nada: tu cliente paga el servicio. Si algún dato está mal, pídele a '
                  '${_invitacion['clientCompanyName'] ?? 'tu cliente'} que te mande otra invitación.',
                  style: AppTypography.caption.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          CheckboxListTile(
            key: const Key('cuenta_rfc_extra'),
            contentPadding: EdgeInsets.zero,
            value: _rfcExtra,
            onChanged: (v) => setState(() => _rfcExtra = v ?? false),
            title: const Text('Mi empresa dictamina o es gran contribuyente'),
            subtitle: Text(
              'Sólo márcala si un contador registrado dictamina tus estados financieros o el SAT te tiene '
              'como gran contribuyente. Si no sabes, déjala sin marcar.',
              key: const Key('cuenta_rfc_extra_ayuda'),
              style: AppTypography.caption.copyWith(color: colors.textMuted),
            ),
          ),
        ],
        if (!_pideClave && _pagina.esInvitacion) ...[
          const SizedBox(height: AppSpacing.md),
          const Text(
            'Ya tienes cuenta con este correo: sólo confirma y entras con tu contraseña de siempre.',
            key: Key('cuenta_ya_tiene'),
            style: AppTypography.body,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (_pagina.esInvitacion && _pideClave) ...[
          TextField(
            key: const Key('cuenta_nombre'),
            controller: _nombre,
            maxLength: 120,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(labelText: 'Tu nombre', counterText: ''),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (_pideClave) ...[
          TextField(
            key: const Key('cuenta_clave'),
            controller: _clave,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: _pagina.esInvitacion ? 'Elige tu contraseña' : 'Contraseña nueva',
              helperText: 'Mínimo $minimoDeContrasena caracteres.',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('cuenta_otra'),
            controller: _otra,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Escríbela otra vez'),
          ),
        ],
        if (_pista != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(_pista!, key: const Key('cuenta_pista'), style: AppTypography.body.copyWith(color: colors.error)),
        ],
        const SizedBox(height: AppSpacing.lg),
        RisegButton(
          key: const Key('cuenta_enviar'),
          label: t.boton,
          onPressed: _enviando ? null : _enviar,
          loading: _enviando,
        ),
        if (_pagina == PaginaDeCuenta.aceptarAcceso || proveedor) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Tu correo queda confirmado con este enlace. No hay un segundo paso.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ],
    );
  }

  Widget _caduco(AppColorScheme colors) {
    final puedePedirOtro = !_pagina.esInvitacion;
    final duracion = switch (_pagina) {
      PaginaDeCuenta.verificarCorreo => 'Los enlaces para verificar el correo duran 24 horas y sólo se pueden usar una vez.',
      PaginaDeCuenta.restablecer =>
        'Para cuidar tu cuenta, los enlaces para cambiar la contraseña duran 30 minutos y sólo se pueden usar una vez.',
      _ => 'Las invitaciones duran 7 días y sólo se pueden usar una vez.',
    };

    return Column(
      key: const Key('cuenta_caduco'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.hayEnlace ? 'Este enlace ya no sirve' : 'Falta el enlace', style: AppTypography.heading2),
        const SizedBox(height: AppSpacing.sm),
        Text(
          widget.hayEnlace
              ? 'Puede que haya vencido o que ya se haya usado. $duracion'
              : 'Abre el enlace completo desde el correo que te mandamos.',
          style: AppTypography.body.copyWith(color: colors.textMuted),
        ),
        const SizedBox(height: AppSpacing.md),
        if (puedePedirOtro) ...[
          const Text('Escribe tu correo y te mandamos uno nuevo.', style: AppTypography.body),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('cuenta_correo'),
            controller: _correo,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Tu correo', hintText: 'tu@correo.com'),
          ),
          const SizedBox(height: AppSpacing.md),
          RisegButton(
            key: const Key('cuenta_pedir_otro'),
            label: 'Enviar un enlace nuevo',
            onPressed: _enviando ? null : _pedirOtro,
            loading: _enviando,
          ),
        ] else
          const Text('Pídele a quien te invitó que te mande una nueva.', style: AppTypography.body),
      ],
    );
  }

  Widget _final(
    AppColorScheme colors, {
    required String titulo,
    required String cuerpo,
    required bool conEntrar,
    bool reintentar = false,
  }) => Column(
    key: Key('cuenta_final_${conEntrar ? 'listo' : 'aviso'}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(titulo, style: AppTypography.heading2),
      const SizedBox(height: AppSpacing.sm),
      Text(cuerpo, style: AppTypography.body.copyWith(color: colors.textMuted)),
      const SizedBox(height: AppSpacing.lg),
      if (conEntrar)
        RisegButton(
          key: const Key('cuenta_iniciar_sesion'),
          label: 'Iniciar sesión',
          onPressed: widget.alIniciarSesion,
        ),
      if (reintentar)
        OutlinedButton(
          key: const Key('cuenta_reintentar'),
          onPressed: _pagina.esInvitacion && _invitacion.isEmpty
              ? _consultar
              : () => setState(() => _vista = _Vista.inicio),
          child: const Text('Volver a intentar'),
        ),
    ],
  );
}

/// En pantalla angosta no hay panel: la marca va arriba del formulario.
class _MarcaDeCumpleAngosta extends StatelessWidget {
  const _MarcaDeCumpleAngosta();

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.lg),
    child: const SizedBox(
      width: 420,
      child: FondoAzulSeventra(
        verde: true,
        anchoDeLaPalomita: 180,
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: LogotipoSeventraCumple(key: Key('cuenta_marca_cumple'), alto: 36),
        ),
      ),
    ),
  );
}

/// La aplicación de las páginas de cuenta: sin menú, sin sesión y sin router.
class CuentaPublicaApp extends StatelessWidget {
  const CuentaPublicaApp({required this.pantalla, required this.tema, super.key});

  final Widget pantalla;
  final ThemeData tema;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'SEVENTRA',
    debugShowCheckedModeBanner: false,
    theme: tema,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('es'),
    home: pantalla,
  );
}

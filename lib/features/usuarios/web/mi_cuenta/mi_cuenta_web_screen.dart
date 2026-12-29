import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import 'mi_cuenta_repositorio_http.dart';

/// ENTRADA Y SEGURIDAD (imagen 5 aprobada, 28-dic-2026) · «Mi cuenta».
///
/// Dos pestañas: «Mis datos» (quién eres) y «Seguridad»: dónde está abierta tu sesión,
/// cerrar una o las demás, los equipos recordados, cambiar la contraseña y el código al
/// entrar desde un equipo nuevo.
///
/// Se abre desde el avatar de la barra de arriba, encima del producto en el que estés:
/// es de la persona, no de una empresa ni de un producto.
class MiCuentaWebScreen extends StatefulWidget {
  const MiCuentaWebScreen({
    required this.repositorio,
    required this.nombre,
    required this.correo,
    this.ahora,
    super.key,
  });

  final MiCuentaRepositorioHttp repositorio;
  final String nombre;
  final String correo;

  /// Para las pruebas: el reloj con el que se dice «Hace 2 horas».
  final DateTime Function()? ahora;

  @override
  State<MiCuentaWebScreen> createState() => _MiCuentaWebScreenState();
}

class _MiCuentaWebScreenState extends State<MiCuentaWebScreen> {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return DefaultTabController(
      length: 2,
      initialIndex: 1,
      child: Scaffold(
        key: const Key('mi_cuenta'),
        backgroundColor: colors.canvas,
        appBar: AppBar(
          title: const Text('Mi cuenta'),
          backgroundColor: colors.surface,
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(key: Key('mi_cuenta_tab_datos'), text: 'Mis datos'),
              Tab(key: Key('mi_cuenta_tab_seguridad'), text: 'Seguridad'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _MisDatos(nombre: widget.nombre, correo: widget.correo),
            SeguridadDeMiCuenta(
              repositorio: widget.repositorio,
              ahora: widget.ahora ?? DateTime.now,
            ),
          ],
        ),
      ),
    );
  }
}

class _MisDatos extends StatelessWidget {
  const _MisDatos({required this.nombre, required this.correo});

  final String nombre;
  final String correo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        _Tarjeta(
          titulo: 'Tus datos',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nombre', style: AppTypography.caption.copyWith(color: colors.textMuted)),
              Text(nombre.isEmpty ? '—' : nombre, style: AppTypography.body),
              const SizedBox(height: AppSpacing.md),
              Text('Correo', style: AppTypography.caption.copyWith(color: colors.textMuted)),
              Text(correo.isEmpty ? '—' : correo, style: AppTypography.body),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Para cambiar tu correo, pídeselo a un Maestro de tu empresa.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// La pestaña «Seguridad». Pública para probarla sola.
class SeguridadDeMiCuenta extends StatefulWidget {
  const SeguridadDeMiCuenta({required this.repositorio, required this.ahora, super.key});

  final MiCuentaRepositorioHttp repositorio;
  final DateTime Function() ahora;

  @override
  State<SeguridadDeMiCuenta> createState() => _SeguridadDeMiCuentaState();
}

class _SeguridadDeMiCuentaState extends State<SeguridadDeMiCuenta> {
  bool _cargando = true;
  String? _error;
  String? _aviso;
  SeguridadDeLaCuenta? _seguridad;
  List<SesionAbierta> _sesiones = const [];
  List<EquipoRecordado> _equipos = const [];
  bool _ocupado = false;

  MiCuentaRepositorioHttp get _repo => widget.repositorio;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final r = await Future.wait([_repo.seguridad(), _repo.sesiones(), _repo.equipos()]);
    if (!mounted) return;

    final fallo = r.whereType<Err<Object?>>().firstOrNull;
    setState(() {
      _cargando = false;
      if (fallo != null) {
        _error = MensajesHumanos.deSesion(fallo.failure);
        return;
      }
      _seguridad = (r[0] as Ok<SeguridadDeLaCuenta>).value;
      _sesiones = (r[1] as Ok<List<SesionAbierta>>).value;
      _equipos = (r[2] as Ok<List<EquipoRecordado>>).value;
    });
  }

  /// Hace algo que cambia la seguridad y, si salió, vuelve a leer todo.
  Future<void> _hacer(Future<Result<Object?>> Function() accion, String listo) async {
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    final r = await accion();
    if (!mounted) return;
    setState(() => _ocupado = false);
    r.when(
      ok: (_) {
        _aviso = listo;
        _cargar();
      },
      failure: (f) => setState(() => _aviso = MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _cerrarLasDemas() async {
    final si = await _confirmar(
      titulo: '¿Cerrar sesión en tus otros equipos?',
      cuerpo: 'Tendrán que volver a entrar con la contraseña. Este equipo sigue abierto.',
      accion: 'Cerrar en mis otros equipos',
    );
    if (si) await _hacer(_repo.cerrarLasDemas, 'Listo: cerramos tu sesión en los demás equipos.');
  }

  Future<void> _olvidarTodos() async {
    final si = await _confirmar(
      titulo: '¿Olvidar tus equipos recordados?',
      cuerpo: 'La próxima vez que entres desde cualquiera de ellos te pediremos el código del correo.',
      accion: 'Olvidarlos',
    );
    if (si) await _hacer(_repo.olvidarTodos, 'Listo: ya no recordamos ningún equipo.');
  }

  Future<bool> _confirmar({required String titulo, required String cuerpo, required String accion}) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(titulo),
          content: Text(cuerpo),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              key: const Key('confirmar_si'),
              onPressed: () => Navigator.pop(c, true),
              child: Text(accion),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _cambiarContrasena() async {
    final cerradas = await showDialog<int>(
      context: context,
      builder: (_) => DialogoDeContrasena(repositorio: _repo),
    );
    if (!mounted || cerradas == null) return;
    setState(() => _aviso = 'Tu contraseña quedó cambiada. Cerramos tu sesión en los demás equipos.');
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: AppTypography.body),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(onPressed: _cargar, child: const Text('Volver a intentar')),
          ],
        ),
      );
    }

    final seguridad = _seguridad!;
    final hayOtras = _sesiones.any((s) => !s.esEsta);
    final ahora = widget.ahora();

    final sesiones = _Tarjeta(
      key: const Key('seguridad_sesiones'),
      titulo: 'Dónde está abierta tu sesión',
      accion: hayOtras
          ? OutlinedButton(
              key: const Key('seguridad_cerrar_otras'),
              style: OutlinedButton.styleFrom(foregroundColor: colors.error),
              onPressed: _ocupado ? null : _cerrarLasDemas,
              child: const Text('Cerrar sesión en todos mis otros equipos'),
            )
          : null,
      child: Table(
        columnWidths: const {0: FlexColumnWidth(3), 1: FlexColumnWidth(1.4), 2: FlexColumnWidth(1.4), 3: IntrinsicColumnWidth()},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
            children: [
              for (final t in ['Equipo', 'Desde', 'Última vez', ''])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Text(t, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                ),
            ],
          ),
          for (final s in _sesiones)
            TableRow(
              key: ValueKey('sesion-${s.id}'),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    children: [
                      Text(
                        s.cliente == 'console' ? '${s.equipo} · Console' : s.equipo,
                        style: AppTypography.body.copyWith(fontWeight: s.esEsta ? FontWeight.w700 : null),
                      ),
                      if (s.esEsta) const _Chip(texto: 'Este equipo'),
                    ],
                  ),
                ),
                Text(s.desde == null ? '—' : fechaYHoraCortas(s.desde!), style: AppTypography.body),
                Text(
                  s.esEsta ? 'Ahora' : (s.ultimaVez == null ? '—' : haceCuanto(s.ultimaVez!, ahora)),
                  style: AppTypography.body,
                ),
                s.esEsta
                    ? const SizedBox.shrink()
                    : OutlinedButton(
                        key: Key('cerrar-${s.id}'),
                        style: OutlinedButton.styleFrom(foregroundColor: colors.error),
                        onPressed: _ocupado
                            ? null
                            : () => _hacer(() => _repo.cerrarSesion(s.id), 'Cerramos la sesión en ${s.equipo}.'),
                        child: const Text('Cerrar'),
                      ),
              ],
            ),
        ],
      ),
    );

    final contrasena = _Tarjeta(
      key: const Key('seguridad_contrasena'),
      titulo: 'Contraseña',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Al cambiarla se cierran tus otros equipos.', style: AppTypography.body.copyWith(color: colors.textMuted)),
          const SizedBox(height: AppSpacing.md),
          RisegButton(
            key: const Key('seguridad_cambiar_contrasena'),
            label: 'Cambiar contraseña',
            onPressed: _ocupado ? null : _cambiarContrasena,
          ),
        ],
      ),
    );

    final motivo = switch (seguridad.motivo) {
      'console' => 'Siempre activo porque eres del equipo de SEVENTRA.',
      _ => 'Siempre activo porque tu cuenta es de Maestro.',
    };

    final codigo = _Tarjeta(
      key: const Key('seguridad_codigo'),
      titulo: 'Código al entrar desde un equipo nuevo',
      accion: Switch(
        key: const Key('seguridad_codigo_interruptor'),
        value: seguridad.pideCodigo,
        // OBLIGATORIO = ENCENDIDO Y QUIETO, con color (ronda del 28-dic-2026): el
        // interruptor desactivado de Material se pinta gris y parecía apagado. Los
        // colores no dependen del estado deshabilitado, como en Console.
        thumbColor: seguridad.obligatorio ? const WidgetStatePropertyAll(Colors.white) : null,
        trackColor: seguridad.obligatorio ? const WidgetStatePropertyAll(_verdeObligatorio) : null,
        trackOutlineColor: seguridad.obligatorio ? const WidgetStatePropertyAll(_verdeObligatorio) : null,
        // Obligatorio por el rol: no se puede apagar, y la pantalla dice por qué.
        onChanged: seguridad.obligatorio || _ocupado
            ? null
            : (v) => _hacer(
                () => _repo.cambiarCodigo(siempre: v),
                v ? 'Te pediremos el código al entrar desde un equipo nuevo.' : 'Ya no te pediremos el código.',
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${seguridad.obligatorio ? motivo : (seguridad.pideCodigo ? 'Activo: te mandamos un código al correo.' : 'Apagado: sólo te pedimos la contraseña.')} '
            'Equipos recordados: ${_equipos.length}.',
            style: AppTypography.body.copyWith(color: colors.textMuted),
          ),
          for (final e in _equipos)
            Padding(
              key: ValueKey('equipo-${e.id}'),
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${e.equipo}${e.esEste ? ' (este equipo)' : ''}'
                      '${e.vence == null ? '' : ' · hasta el ${fechaYHoraCortas(e.vence!).split(',').first}'}',
                      style: AppTypography.body,
                    ),
                  ),
                  TextButton(
                    key: Key('olvidar-${e.id}'),
                    onPressed: _ocupado
                        ? null
                        : () => _hacer(() => _repo.olvidarEquipo(e.id), 'Olvidamos ${e.equipo}.'),
                    child: const Text('Olvidar'),
                  ),
                ],
              ),
            ),
          if (_equipos.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              key: const Key('seguridad_olvidar_todos'),
              onPressed: _ocupado ? null : _olvidarTodos,
              child: const Text('Olvidar mis equipos recordados'),
            ),
          ],
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        if (_aviso != null) ...[
          Container(
            key: const Key('seguridad_aviso'),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(color: colors.infoBg, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Text(_aviso!, style: AppTypography.body),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        sesiones,
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, l) => l.maxWidth >= 760
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: contrasena),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: codigo),
                    ],
                  ),
                )
              : Column(children: [contrasena, const SizedBox(height: AppSpacing.md), codigo]),
        ),
      ],
    );
  }
}

/// Cambiar la contraseña estando dentro. Devuelve cuántas sesiones cerró, o nulo.
class DialogoDeContrasena extends StatefulWidget {
  const DialogoDeContrasena({required this.repositorio, super.key});

  final MiCuentaRepositorioHttp repositorio;

  @override
  State<DialogoDeContrasena> createState() => _DialogoDeContrasenaState();
}

class _DialogoDeContrasenaState extends State<DialogoDeContrasena> {
  final _actual = TextEditingController();
  final _nueva = TextEditingController();
  final _otra = TextEditingController();
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _actual.dispose();
    _nueva.dispose();
    _otra.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    // Se leen tal cual: una contraseña con espacios es una contraseña.
    if (_actual.text.isEmpty || _nueva.text.isEmpty) {
      setState(() => _error = 'Escribe tu contraseña actual y la nueva.');
      return;
    }
    if (_nueva.text != _otra.text) {
      setState(() => _error = 'Las dos contraseñas nuevas no son iguales.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final r = await widget.repositorio.cambiarContrasena(actual: _actual.text, nueva: _nueva.text);
    if (!mounted) return;
    r.when(
      ok: (n) => Navigator.pop(context, n),
      failure: (f) => setState(() {
        _guardando = false;
        _error = mensajeDeContrasena(f);
      }),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Cambiar contraseña'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('contrasena_actual'),
            controller: _actual,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Contraseña actual'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('contrasena_nueva'),
            controller: _nueva,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'Contraseña nueva'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('contrasena_otra'),
            controller: _otra,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Escríbela otra vez'),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text('Al guardarla se cierran tus otros equipos y se olvidan los equipos recordados.'),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(_error!, key: const Key('contrasena_error'), style: TextStyle(color: context.colors.error)),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _guardando ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(
        key: const Key('contrasena_guardar'),
        onPressed: _guardando ? null : _guardar,
        child: const Text('Guardar'),
      ),
    ],
  );
}

/// El mensaje de un fallo al cambiar la contraseña. Las reglas de contraseña las dice el
/// servidor en castellano, y ésas sí se enseñan: dicen qué corregir.
String mensajeDeContrasena(Failure f) {
  if (f is ApiHttpFailure) {
    if (f.codigo == 'contrasena_actual_incorrecta') return 'Tu contraseña actual no es correcta.';
    if (f.statusCode == 400 && f.message.isNotEmpty) return f.message;
  }
  return MensajesHumanos.deMutacion(f);
}

/// El verde de Seventra (el de Cumple y el de las palomitas), para lo que está activo
/// y no se puede apagar.
const _verdeObligatorio = Color(0xFF1E7F45);

const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// `28 dic, 11:42`, en la hora de quien lo lee.
String fechaYHoraCortas(DateTime instante) {
  final l = instante.toLocal();
  return '${l.day} ${_meses[l.month - 1]}, ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// «Hace 2 horas», «Hace 3 días», «Hace un momento».
String haceCuanto(DateTime instante, DateTime ahora) {
  final d = ahora.difference(instante);
  if (d.inMinutes < 2) return 'Hace un momento';
  if (d.inMinutes < 60) return 'Hace ${d.inMinutes} minutos';
  if (d.inHours < 24) return d.inHours == 1 ? 'Hace 1 hora' : 'Hace ${d.inHours} horas';
  return d.inDays == 1 ? 'Hace 1 día' : 'Hace ${d.inDays} días';
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.titulo, required this.child, this.accion, super.key});

  final String titulo;
  final Widget child;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(titulo, style: AppTypography.heading3)),
              if (accion != null) accion!,
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(color: context.colors.successBg, borderRadius: BorderRadius.circular(999)),
    child: Text(
      texto,
      style: AppTypography.caption.copyWith(color: context.colors.success, fontWeight: FontWeight.w700),
    ),
  );
}

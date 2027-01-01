import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/cumple.dart';
import 'piezas_de_cumple.dart';

/// **INVITAR PROVEEDOR** (CU-3, imagen 1 aprobada, con estados en vez de sucursales).
///
/// A la izquierda, quién es la empresa proveedora y en qué estados presta el servicio; a la
/// derecha, el correo con el que entrará. Lo que valida aquí es para no hacer un viaje en
/// balde; la regla la pone el servidor (RFC, límite del plan, una invitación por RFC).
class InvitarProveedorScreen extends StatefulWidget {
  const InvitarProveedorScreen({
    required this.repositorio,
    required this.empresaId,
    required this.alTerminar,
    required this.alCancelar,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;

  /// Salió la invitación: [correo] es a dónde.
  final void Function(String correo, {required bool correoSalio}) alTerminar;

  final VoidCallback alCancelar;

  @override
  State<InvitarProveedorScreen> createState() => _InvitarProveedorScreenState();
}

class _InvitarProveedorScreenState extends State<InvitarProveedorScreen> {
  final _razon = TextEditingController();
  final _rfc = TextEditingController();
  final _servicio = TextEditingController();
  final _correo = TextEditingController();

  final Set<String> _estados = {};
  bool _todosLosEstados = false;
  bool _enviando = false;
  String? _error;

  @override
  void dispose() {
    _razon.dispose();
    _rfc.dispose();
    _servicio.dispose();
    _correo.dispose();
    super.dispose();
  }

  String? _queFalta() {
    if (_razon.text.trim().isEmpty) return 'Escribe la razón social del proveedor.';
    final rfc = _rfc.text.replaceAll(RegExp(r'[\s-]'), '');
    if (rfc.length < 12 || rfc.length > 13) return 'El RFC lleva 12 caracteres si es empresa, 13 si es persona física.';
    if (_servicio.text.trim().isEmpty) return 'Escribe qué servicio te presta.';
    if (!_correo.text.contains('@')) return 'Escribe el correo de la empresa proveedora.';
    return null;
  }

  Future<void> _enviar() async {
    final falta = _queFalta();
    if (falta != null) {
      setState(() => _error = falta);
      return;
    }

    setState(() {
      _enviando = true;
      _error = null;
    });

    final r = await widget.repositorio.invitar(
      widget.empresaId,
      InvitacionPorMandar(
        razonSocial: _razon.text,
        rfc: _rfc.text,
        servicio: _servicio.text,
        correo: _correo.text,
        estados: [for (final (c, _) in estadosDeMexico) if (_estados.contains(c)) c],
      ),
    );

    if (!mounted) return;
    setState(() => _enviando = false);

    r.when(
      ok: (e) => widget.alTerminar(e.invitacion.correo, correoSalio: e.correoSalio),
      failure: (Failure f) => setState(() => _error = MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          const FranjaDeCumple(
            titulo: 'Invitar proveedor',
            detalle: 'Con estos datos le llega la invitación y ve el servicio que te presta.',
          ),
          LayoutBuilder(
            builder: (context, c) {
              final dos = c.maxWidth >= 900;
              final izquierda = _suEmpresa();
              final derecha = _suCorreo();

              return dos
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: izquierda),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: derecha),
                      ],
                    )
                  : Column(spacing: AppSpacing.md, children: [izquierda, derecha]);
            },
          ),
          if (_error case final e?)
            Container(
              key: const Key('cumple-invitar-error'),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: AppRadius.mdRadius,
                border: Border.all(color: const Color(0xFF9A2B2B)),
              ),
              child: Text(e, style: AppTypography.body.copyWith(color: const Color(0xFF9A2B2B))),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Text('La invitación vence en 7 días.', style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
              RisegButton(
                label: 'Cancelar',
                variant: RisegButtonVariant.secondary,
                onPressed: _enviando ? null : widget.alCancelar,
              ),
              RisegButton(
                key: const Key('cumple-enviar-invitacion'),
                label: 'Enviar invitación',
                icon: Icons.mail_outline,
                loading: _enviando,
                onPressed: _enviando ? null : _enviar,
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _suEmpresa() => RisegTarjeta(
    titulo: '1. Su empresa',
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        RisegTextField(key: const Key('cumple-razon'), label: 'Nombre o razón social', controller: _razon),
        RisegTextField(key: const Key('cumple-rfc'), label: 'RFC', controller: _rfc, hint: '12 o 13 caracteres'),
        RisegTextField(
          key: const Key('cumple-servicio'),
          label: 'Servicio que te presta',
          controller: _servicio,
          hint: 'Vigilancia, limpieza, mantenimiento…',
        ),
        Text('¿En qué estados te presta el servicio?', style: AppTypography.label.copyWith(color: context.colors.textPrimary)),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final (codigo, nombre) in _todosLosEstados ? estadosDeMexico : estadosDeMexico.take(2))
              // Elegido: letra blanca sobre verde, que se lea (antes, blanco sobre verde muy pálido).
              FilterChip(
                key: Key('cumple-estado-$codigo'),
                label: Text(
                  nombre,
                  style: _estados.contains(codigo)
                      ? const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)
                      : TextStyle(color: context.colors.textPrimary),
                ),
                selected: _estados.contains(codigo),
                selectedColor: ColoresDeCumple.verde,
                checkmarkColor: Colors.white,
                onSelected: (si) => setState(() => si ? _estados.add(codigo) : _estados.remove(codigo)),
              ),
            if (!_todosLosEstados)
              ActionChip(
                key: const Key('cumple-otros-estados'),
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('Otro estado'),
                onPressed: () => setState(() => _todosLosEstados = true),
              ),
          ],
        ),
        Text(
          'Decide qué impuesto sobre nómina se le pide. Si no sabes todavía, déjalo y lo marcas después.',
          style: AppTypography.caption.copyWith(color: context.colors.textMuted),
        ),
      ],
    ),
  );

  Widget _suCorreo() => RisegTarjeta(
    titulo: '2. El correo con el que entrará',
    hijo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        RisegTextField(
          key: const Key('cumple-correo'),
          label: 'Correo de la empresa proveedora',
          controller: _correo,
          keyboardType: TextInputType.emailAddress,
        ),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8E6),
            borderRadius: AppRadius.lgRadius,
            border: Border.all(color: const Color(0xFFD9A93A), width: 1.5),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.alternate_email, color: Color(0xFF8A5A12)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Usa un correo de la empresa, no el de una persona',
                      style: AppTypography.bodyStrong.copyWith(color: ColoresDeCumple.tinta),
                    ),
                    Text(
                      'Por ejemplo, facturacion@ o documentos@. Así no pierde el acceso si alguien se va.',
                      style: AppTypography.body.copyWith(color: ColoresDeCumple.tinta),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _renglon(Icons.key_outlined, 'Un solo acceso por proveedor.', ' Él no invita a nadie más.'),
        _renglon(
          Icons.lock_outline,
          '¿Ya usa Cumple con otro cliente?',
          ' Entra con su misma cuenta y tú no ves lo que entrega a los demás.',
        ),
      ],
    ),
  );

  Widget _renglon(IconData icono, String fuerte, String resto) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icono, size: 20, color: ColoresDeCumple.verde),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: fuerte, style: AppTypography.bodyStrong),
              TextSpan(text: resto, style: AppTypography.body.copyWith(color: context.colors.textMuted)),
            ],
          ),
        ),
      ),
    ],
  );
}

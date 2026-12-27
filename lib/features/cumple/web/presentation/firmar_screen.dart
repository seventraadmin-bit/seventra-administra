
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/archivos/elegir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../datos/firma_publica_repositorio.dart';
import '../modelos/firma.dart';
import 'lienzo_de_firma.dart';
import 'piezas_de_cumple.dart';

/// **LA PÁGINA DE QUIEN FIRMA** (imagen 2 aprobada), en `#/firmar?t=…`, **sin cuenta**: el logo y
/// el nombre de la empresa que pide, «Paso X de Y» (o «Firman N personas» si firman a la vez), leer el contrato, el código al correo, la firma
/// (dibujada, escrita o una imagen), la casilla de aceptación y «Firmar» / «No voy a firmar».
///
/// No hay menú, ni sesión, ni nada de la empresa: sólo este contrato. Lo que decide si se puede
/// firmar —el turno, el código, el vencimiento— lo decide el servidor; aquí se enseña.
class FirmarScreen extends StatefulWidget {
  const FirmarScreen({
    required this.repositorio,
    this.hayEnlace = true,
    this.elegirUno = elegirArchivo,
    this.abrir = abrirArchivo,
    this.aPng,
    super.key,
  });

  final FirmaPublicaRepositorio repositorio;

  /// Falso si la dirección no trae enlace (`#/firmar` a secas).
  final bool hayEnlace;

  /// Sólo para las pruebas.
  final SelectorDeArchivo elegirUno;
  final void Function(ArchivoParaAbrir) abrir;

  /// Sólo para las pruebas: cómo se vuelve PNG la firma (pintar no corre en una prueba sin
  /// `runAsync`).
  final Future<Uint8List?> Function(MetodoDeFirma metodo)? aPng;

  @override
  State<FirmarScreen> createState() => _FirmarScreenState();
}

class _FirmarScreenState extends State<FirmarScreen> {
  ConsultaDeFirma? _consulta;
  Failure? _fallo;
  Uint8List? _logo;
  bool _cargando = true;

  final _codigo = TextEditingController();
  final _lienzo = ControlDeLienzo();
  final _escrita = TextEditingController();
  MetodoDeFirma _metodo = MetodoDeFirma.dibujada;
  Uint8List? _imagen;
  bool _acepto = false;
  bool _codigoPedido = false;
  bool _ocupada = false;
  String? _error;
  String? _listo;

  @override
  void initState() {
    super.initState();
    _codigo.addListener(_cambio);
    _escrita.addListener(_cambio);
    _lienzo.addListener(_cambio);
    if (widget.hayEnlace) {
      _cargar();
    } else {
      _cargando = false;
    }
  }

  void _cambio() => setState(() {});

  @override
  void dispose() {
    _codigo.dispose();
    _escrita.dispose();
    _lienzo.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.consultar();
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(
        ok: (c) {
          _consulta = c;
          if (_escrita.text.isEmpty) _escrita.text = c.firmante;
        },
        failure: (f) => _fallo = f,
      );
    });
    if (_consulta?.tieneLogo ?? false) {
      final logo = await widget.repositorio.logo();
      if (mounted) setState(() => _logo = logo);
    }
  }

  Future<void> _leer() async {
    final c = _consulta!;
    setState(() => _ocupada = true);
    final r = await widget.repositorio.documento(c.titulo);
    if (!mounted) return;
    setState(() => _ocupada = false);
    r.when(ok: widget.abrir, failure: (f) => setState(() => _error = MensajesHumanos.deMutacion(f)));
  }

  Future<void> _pedirCodigo() async {
    setState(() {
      _ocupada = true;
      _error = null;
    });
    final r = await widget.repositorio.pedirCodigo();
    if (!mounted) return;
    setState(() {
      _ocupada = false;
      r.when(
        ok: (_) {
          _codigoPedido = true;
          _listo = 'Te mandamos un código de 6 dígitos${_consulta?.correoOculto != null ? ' a ${_consulta!.correoOculto}' : ''}. Vale 10 minutos.';
        },
        failure: (f) => _error = MensajesHumanos.deMutacion(f),
      );
    });
  }

  Future<void> _subirImagen() async {
    final a = await widget.elegirUno(const ['png', 'jpg', 'jpeg']);
    if (a == null || !mounted) return;
    final png = widget.aPng != null ? a.bytes : await imagenDeFirmaAPng(a.bytes);
    if (!mounted) return;
    setState(() {
      _imagen = png;
      _error = png == null ? 'No pudimos leer esa imagen. Prueba con un PNG o un JPG.' : null;
    });
  }

  bool get _hayFirma => switch (_metodo) {
    MetodoDeFirma.dibujada => !_lienzo.vacio,
    MetodoDeFirma.escrita => _escrita.text.trim().isNotEmpty,
    MetodoDeFirma.imagen => _imagen != null,
  };

  bool get _codigoCompleto => RegExp(r'^\d{6}$').hasMatch(_codigo.text.trim());

  bool get _sePuedeFirmar => _codigoCompleto && _hayFirma && _acepto && !_ocupada;

  Future<Uint8List?> _png() async {
    if (widget.aPng case final f?) return f(_metodo);
    return switch (_metodo) {
      MetodoDeFirma.dibujada => _lienzo.aPng(),
      MetodoDeFirma.escrita => firmaEscritaPng(_escrita.text),
      MetodoDeFirma.imagen => Future.value(_imagen),
    };
  }

  Future<void> _firmar() async {
    setState(() {
      _ocupada = true;
      _error = null;
    });
    final png = await _png();
    if (png == null) {
      setState(() {
        _ocupada = false;
        _error = 'No pudimos preparar tu firma. Inténtalo otra vez.';
      });
      return;
    }
    final r = await widget.repositorio.firmar(codigo: _codigo.text, metodo: _metodo, png: png);
    if (!mounted) return;
    setState(() => _ocupada = false);
    await r.when(
      ok: (_) async {
        _listo = null;
        await _cargar();
      },
      failure: (f) async => setState(() => _error = MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _noFirmar() async {
    if (!_codigoCompleto) {
      setState(() => _error = 'Para decir que no firmas también hace falta el código que te mandamos al correo.');
      return;
    }
    final motivo = await mostrarDialogoMotivo(
      context,
      titulo: 'No voy a firmar',
      etiquetaMotivo: '¿Por qué no firmas?',
      confirmarLabel: 'No firmo',
      cancelarLabel: 'Regresar',
      errorMotivoRequerido: 'Escribe por qué no firmas; se lo decimos a quien te lo mandó.',
      advertencia: 'El contrato se detiene y le avisamos a quien te lo mandó.',
      destructivo: true,
    );
    if (motivo == null || !mounted) return;
    setState(() {
      _ocupada = true;
      _error = null;
    });
    final r = await widget.repositorio.noFirmar(codigo: _codigo.text, motivo: motivo);
    if (!mounted) return;
    setState(() => _ocupada = false);
    await r.when(
      ok: (_) async => _cargar(),
      failure: (f) async => setState(() => _error = MensajesHumanos.deMutacion(f)),
    );
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: Scaffold(
      backgroundColor: const Color(0xFFF1F4F2),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [
                  _contenido(context),
                  const _Pie(),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _contenido(BuildContext context) {
    if (!widget.hayEnlace) {
      return const _Tarjeta(
        hijo: _Estado(
          icono: Icons.link_off,
          titulo: 'Falta el enlace',
          texto: 'Abre esta página desde el botón del correo que te llegó para firmar.',
        ),
      );
    }
    if (_cargando && _consulta == null) {
      return const _Tarjeta(
        hijo: Padding(padding: EdgeInsets.all(AppSpacing.xl), child: Center(child: CircularProgressIndicator())),
      );
    }
    if (_fallo case final f?) {
      final noSirve = f is ApiHttpFailure && (f.statusCode == 404 || f.statusCode == 410);
      return _Tarjeta(
        hijo: _Estado(
          icono: noSirve ? Icons.link_off : Icons.cloud_off_outlined,
          titulo: noSirve ? 'Este enlace ya no sirve' : 'No se pudo abrir el contrato',
          texto: noSirve
              ? 'Puede que te hayan mandado uno nuevo o que el envío se haya cancelado. Busca el correo más reciente o pídele uno nuevo a quien te lo mandó.'
              : MensajesHumanos.deMutacion(f),
          accion: noSirve ? null : RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
      );
    }
    final c = _consulta!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        _Encabezado(consulta: c, logo: _logo),
        _Tarjeta(
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              _Contrato(consulta: c, alLeer: _ocupada ? null : _leer),
              ..._segun(context, c),
              if (_error case final e?)
                _Mensaje(e, key: const Key('firmar-error'), color: const Color(0xFFB42318), fondo: const Color(0xFFFDE6E6)),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _segun(BuildContext context, ConsultaDeFirma c) => switch (c.queVe) {
    QueVeElFirmante.firmar => _formulario(context, c),
    QueVeElFirmante.noEsTuTurno => const [
      _Estado(
        clave: 'firmar-no-es-tu-turno',
        icono: Icons.hourglass_top,
        titulo: 'Todavía no es tu turno',
        texto: 'Este contrato se firma uno tras otro. Cuando firme quien va antes que tú, te llega un correo.',
      ),
    ],
    QueVeElFirmante.yaFirmaste => const [
      _Estado(
        clave: 'firmar-ya-firmaste',
        icono: Icons.verified_outlined,
        titulo: 'Ya firmaste',
        texto: 'Gracias. Cuando firmen todos te mandamos el contrato firmado a tu correo.',
      ),
    ],
    QueVeElFirmante.noFirmaste => const [
      _Estado(
        clave: 'firmar-no-firmaste',
        icono: Icons.do_not_disturb_on_outlined,
        titulo: 'Dijiste que no firmas',
        texto: 'Ya le avisamos a quien te lo mandó.',
      ),
    ],
    QueVeElFirmante.detenido => const [
      _Estado(
        clave: 'firmar-detenido',
        icono: Icons.pause_circle_outline,
        titulo: 'El contrato se detuvo',
        texto: 'Alguien dijo que no firma. Si hace falta, quien lo mandó te enviará uno nuevo.',
      ),
    ],
    QueVeElFirmante.cancelado => const [
      _Estado(
        clave: 'firmar-cancelado',
        icono: Icons.block,
        titulo: 'Se canceló este envío',
        texto: 'Quien te lo mandó lo canceló. Ya no hace falta que firmes.',
      ),
    ],
    QueVeElFirmante.vencido => const [
      _Estado(
        clave: 'firmar-vencido',
        icono: Icons.event_busy_outlined,
        titulo: 'El enlace venció',
        texto: 'Pasaron los 15 días para firmar. Pídele a quien te lo mandó que lo envíe otra vez.',
      ),
    ],
    QueVeElFirmante.contratoFirmado => [
      _Estado(
        clave: 'firmar-contrato-firmado',
        icono: Icons.task_alt,
        titulo: 'Contrato firmado',
        texto: 'Firmaron todos. Lleva al final la hoja de firmas con la huella del contrato original.',
        accion: RisegButton(
          key: const Key('firmar-descargar'),
          label: 'Descargar el contrato firmado',
          icon: Icons.download_outlined,
          onPressed: _ocupada ? null : _leer,
        ),
      ),
    ],
  };

  List<Widget> _formulario(BuildContext context, ConsultaDeFirma c) {
    final mudo = AppTypography.caption.copyWith(color: context.colors.textMuted);
    return [
      if (_listo case final l?) _Mensaje(l, color: ColoresDeCumple.verde, fondo: const Color(0xFFE3F3E8)),
      const Text('1 · El código que te mandamos', style: AppTypography.label),
      Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 200,
            child: RisegTextField(
              key: const Key('firmar-codigo'),
              label: 'Código de 6 dígitos',
              controller: _codigo,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            ),
          ),
          RisegButton(
            key: const Key('firmar-pedir-codigo'),
            label: _codigoPedido ? 'Mandar otro código' : 'Mandarme el código',
            icon: Icons.mark_email_read_outlined,
            variant: RisegButtonVariant.secondary,
            onPressed: _ocupada ? null : _pedirCodigo,
          ),
        ],
      ),
      Text(
        'Te llega${c.correoOculto != null ? ' a ${c.correoOculto}' : ' a tu correo'}. Así sabemos que eres tú.',
        style: mudo,
      ),
      const Text('2 · Tu firma', style: AppTypography.label),
      Text('Firmas como ${c.firmante}', key: const Key('firmar-nombre'), style: AppTypography.bodyStrong),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          for (final m in MetodoDeFirma.values)
            ChoiceChip(
              key: Key('firmar-metodo-${m.codigo}'),
              label: Text(m.nombre),
              selected: _metodo == m,
              onSelected: _ocupada ? null : (_) => setState(() => _metodo = m),
            ),
        ],
      ),
      switch (_metodo) {
        MetodoDeFirma.dibujada => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.xs,
          children: [
            LienzoDeFirma(control: _lienzo),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const Key('firmar-borrar'),
                onPressed: _lienzo.vacio || _ocupada ? null : _lienzo.limpiar,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Borrar y volver a firmar'),
              ),
            ),
          ],
        ),
        MetodoDeFirma.escrita => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            RisegTextField(key: const Key('firmar-escrita'), label: 'Escribe tu nombre', controller: _escrita),
            Container(
              height: 110,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: AppRadius.mdRadius,
                border: Border.all(color: const Color(0xFFB8C2D3), width: 2),
              ),
              child: Text(_escrita.text, style: estiloDeFirmaEscrita(36), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        MetodoDeFirma.imagen => Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RisegButton(
              key: const Key('firmar-subir-imagen'),
              label: _imagen == null ? 'Elegir la imagen de tu firma' : 'Elegir otra',
              icon: Icons.image_outlined,
              variant: RisegButtonVariant.secondary,
              onPressed: _ocupada ? null : _subirImagen,
            ),
            if (_imagen case final i?)
              Container(
                height: 90,
                padding: const EdgeInsets.all(AppSpacing.xs),
                decoration: BoxDecoration(color: Colors.white, borderRadius: AppRadius.mdRadius, border: Border.all(color: const Color(0xFFB8C2D3))),
                child: Image.memory(i, fit: BoxFit.contain),
              )
            else
              Text('PNG o JPG, con fondo claro.', style: mudo),
          ],
        ),
      },
      CheckboxListTile(
        key: const Key('firmar-acepto'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _acepto,
        onChanged: _ocupada ? null : (v) => setState(() => _acepto = v ?? false),
        title: const Text(
          'Leí el contrato y lo firmo electrónicamente. Sé que esta firma vale lo mismo que la de papel.',
          style: AppTypography.body,
        ),
      ),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          RisegButton(
            key: const Key('firmar-no-firmo'),
            label: 'No voy a firmar',
            variant: RisegButtonVariant.ghost,
            onPressed: _ocupada ? null : _noFirmar,
          ),
          RisegButton(
            key: const Key('firmar-firmar'),
            label: 'Firmar',
            icon: Icons.draw_outlined,
            loading: _ocupada,
            onPressed: _sePuedeFirmar ? _firmar : null,
          ),
        ],
      ),
    ];
  }
}

/// La franja verde de arriba: logo y nombre de la empresa que pide, y el paso.
class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.consulta, required this.logo});

  final ConsultaDeFirma consulta;
  final Uint8List? logo;

  String get _iniciales {
    final palabras = consulta.empresa.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2);
    return palabras.map((p) => p[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('firmar-encabezado'),
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: const BoxDecoration(
      borderRadius: AppRadius.lgRadius,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [ColoresDeCumple.verdeClaro, ColoresDeCumple.verde, ColoresDeCumple.tinta],
        stops: [0, 0.5, 1],
      ),
    ),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          padding: logo != null ? const EdgeInsets.all(4) : null,
          decoration: const BoxDecoration(color: Colors.white, borderRadius: AppRadius.mdRadius),
          child: logo != null
              ? Image.memory(logo!, fit: BoxFit.contain)
              : Text(_iniciales, style: AppTypography.heading3.copyWith(color: ColoresDeCumple.verde)),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(consulta.empresa, style: AppTypography.heading2.copyWith(color: Colors.white)),
              Text(
                consulta.queVe == QueVeElFirmante.contratoFirmado ? 'Contrato firmado' : 'te pide firmar un contrato',
                style: AppTypography.body.copyWith(color: const Color(0xFFD5EEDF)),
              ),
            ],
          ),
        ),
        if (consulta.paso != null && consulta.pasos != null && consulta.queVe != QueVeElFirmante.contratoFirmado)
          Container(
            key: const Key('firmar-paso'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(color: Colors.white24, borderRadius: AppRadius.fullRadius),
            child: Text(
              consulta.modo == OrdenDeFirma.paralelo
                  ? 'Firman ${consulta.pasos} ${consulta.pasos == 1 ? 'persona' : 'personas'}'
                  : 'Paso ${consulta.paso} de ${consulta.pasos}',
              style: AppTypography.bodyStrong.copyWith(color: Colors.white),
            ),
          ),
      ],
    ),
  );
}

class _Contrato extends StatelessWidget {
  const _Contrato({required this.consulta, required this.alLeer});

  final ConsultaDeFirma consulta;
  final VoidCallback? alLeer;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(color: const Color(0xFFF6F8F7), borderRadius: AppRadius.mdRadius, border: Border.all(color: context.colors.borderSubtle)),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.sm,
          children: [
            const Icon(Icons.picture_as_pdf_outlined, color: Color(0xFFB42318)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(consulta.titulo, style: AppTypography.bodyStrong),
                if (consulta.paginas != null)
                  Text('${consulta.paginas} páginas', style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
              ],
            ),
          ],
        ),
        if (consulta.queVe != QueVeElFirmante.contratoFirmado)
          TextButton.icon(
            key: const Key('firmar-leer'),
            onPressed: alLeer,
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Leer el contrato completo'),
          ),
      ],
    ),
  );
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.hijo});

  final Widget hijo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.xl),
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: AppRadius.lgRadius,
      boxShadow: [BoxShadow(color: Color(0x1F0F1D33), blurRadius: 20, offset: Offset(0, 6))],
    ),
    child: hijo,
  );
}

class _Estado extends StatelessWidget {
  const _Estado({required this.icono, required this.titulo, required this.texto, this.accion, this.clave});

  final IconData icono;
  final String titulo;
  final String texto;
  final Widget? accion;
  final String? clave;

  @override
  Widget build(BuildContext context) => Padding(
    key: clave == null ? null : Key(clave!),
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Column(
      spacing: AppSpacing.sm,
      children: [
        Icon(icono, size: 44, color: ColoresDeCumple.verde),
        Text(titulo, style: AppTypography.heading3, textAlign: TextAlign.center),
        Text(texto, style: AppTypography.body.copyWith(color: context.colors.textMuted), textAlign: TextAlign.center),
        if (accion case final a?) Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: a),
      ],
    ),
  );
}

class _Mensaje extends StatelessWidget {
  const _Mensaje(this.texto, {required this.color, required this.fondo, super.key});

  final String texto;
  final Color color;
  final Color fondo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(color: fondo, borderRadius: AppRadius.mdRadius),
    child: Text(texto, style: AppTypography.body.copyWith(color: color)),
  );
}

/// SEVENTRA sólo abajo, como en todos los PDF y correos.
class _Pie extends StatelessWidget {
  const _Pie();

  @override
  Widget build(BuildContext context) => Text(
    'Firma electrónica con SEVENTRA Cumple · seventra.mx',
    textAlign: TextAlign.center,
    style: AppTypography.caption.copyWith(color: const Color(0xFF6B7785)),
  );
}

/// La aplicación de la página de firmar: sin menú, sin sesión y sin router.
class FirmaPublicaApp extends StatelessWidget {
  const FirmaPublicaApp({required this.pantalla, required this.tema, this.ruta = '/firmar', super.key});

  final Widget pantalla;
  final ThemeData tema;

  /// La dirección con la que se abrió ('/firmar?t=…'). Se conserva: sin ella el navegador
  /// cambiaría la dirección a '#/' y al recargar se perdería el enlace.
  final String ruta;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Firmar un contrato · SEVENTRA Cumple',
    debugShowCheckedModeBanner: false,
    theme: tema,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('es'),
    initialRoute: ruta,
    onGenerateRoute: (ajustes) => MaterialPageRoute<void>(settings: ajustes, builder: (_) => pantalla),
    onGenerateInitialRoutes: (r) => [MaterialPageRoute<void>(settings: RouteSettings(name: r), builder: (_) => pantalla)],
  );
}

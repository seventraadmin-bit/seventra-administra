import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/contrato.dart';
import 'piezas_de_cumple.dart';

/// El amarillo de los avisos de Cumple (el mismo de «Mis clientes» y «Tu REPSE»).
const _ambar = Color(0xFF8A6100);
const _ambarFondo = Color(0xFFFFF5E0);
const _ambarBorde = Color(0xFFF1D9A6);

/// Una fecha `yyyy-MM-dd` del contrato como se lee: «1/ene/2027». Es un día, sin hora ni zona.
String fechaDelContrato(String? valor) => switch (DiaDeNegocio.deTexto(valor)) {
  final d? => fechaDeNegocioCorta(d),
  null => valor ?? '—',
};

/// **EL AVISO DEL CONTRATO** (CU-8A) en el documento «Contrato firmado» de un servicio: si
/// Cumple ya leyó el contrato y falta confirmarlo, «Revisa lo que leímos de tu contrato»; si
/// ya está, un botón para verlo. Si todavía no hay nada que enseñar, no pinta nada.
class AvisoDelContrato extends StatefulWidget {
  const AvisoDelContrato({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    this.alVerElContrato,
    this.alCambiar,
    this.guardia,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;

  /// El de la sesión: lo corregido y sin confirmar no se pierde sin preguntar.
  final GuardiaDeSalida? guardia;

  /// Para un contrato sin imagen (un PDF con texto): abrir el documento.
  final VoidCallback? alVerElContrato;

  /// Al confirmar: el mes puede cambiar.
  final VoidCallback? alCambiar;

  @override
  State<AvisoDelContrato> createState() => _AvisoDelContratoState();
}

class _AvisoDelContratoState extends State<AvisoDelContrato> {
  ContratoDelServicio? _contrato;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final r = await widget.repositorio.contrato(widget.empresaId, widget.ligaId);
    if (!mounted) return;
    // Si no se puede saber, no se pinta: el documento se sigue viendo como siempre.
    setState(() => _contrato = r.when(ok: (c) => c, failure: (_) => null));
  }

  Future<void> _abrir() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ruta) => Scaffold(
          appBar: AppBar(title: const Text('Contrato firmado')),
          body: RevisaTuContrato(
            repositorio: widget.repositorio,
            empresaId: widget.empresaId,
            ligaId: widget.ligaId,
            guardia: widget.guardia,
            // El documento se abre en «Este mes»: primero se cierra esta pantalla.
            alVerElContrato: switch (widget.alVerElContrato) {
              final ver? => () {
                Navigator.of(ruta).pop();
                ver();
              },
              null => null,
            },
          ),
        ),
      ),
    );
    if (!mounted) return;
    await _cargar();
    widget.alCambiar?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = _contrato;
    if (c == null || c.estado == 'sin_contrato') return const SizedBox.shrink();
    // CU-8B: un contrato ya confirmado con cruces que no salieron bien también se pinta en ámbar.
    final conAvisos = !c.porConfirmar && c.estado != 'leyendo' && c.avisos.isNotEmpty;
    final porConfirmar = c.porConfirmar || conAvisos;
    final texto = switch (c.estado) {
      _ when conAvisos => c.avisos.length == 1
          ? 'Tu contrato tiene un aviso: ${c.avisos.first.texto}'
          : 'Tu contrato tiene ${c.avisos.length} avisos. Ábrelo para ver qué corregir.',
      'por_confirmar' when c.notaDeRevision != null => 'SEVENTRA te pide corregir los datos de tu contrato.',
      'por_confirmar' when c.lectura?.noSePudoLeer ?? false =>
        'No pudimos leer tu contrato. Escribe sus datos para que tu cliente los vea.',
      'por_confirmar' => 'Revisa lo que leímos de tu contrato y confírmalo.',
      'leyendo' => 'Estamos leyendo tu contrato.',
      'en_revision' => 'SEVENTRA está revisando los datos que corregiste.',
      _ => 'Datos del contrato confirmados.',
    };
    return Container(
      key: const Key('cumple-contrato-aviso'),
      margin: const EdgeInsets.only(top: AppSpacing.xs),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: porConfirmar ? _ambarFondo : ColoresDeCumple.verdeSuave,
        border: Border.all(color: porConfirmar ? _ambarBorde : ColoresDeCumple.verdeClaro.withValues(alpha: .4)),
        borderRadius: AppRadius.mdRadius,
      ),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(
            porConfirmar ? Icons.fact_check_outlined : Icons.description_outlined,
            color: porConfirmar ? _ambar : ColoresDeCumple.verde,
          ),
          Expanded(child: Text(texto, style: AppTypography.body.copyWith(fontWeight: FontWeight.w600))),
          if (c.estado != 'leyendo')
            RisegButton(
              key: const Key('cumple-contrato-abrir'),
              label: c.porConfirmar ? 'Revisar lo que leímos' : (conAvisos ? 'Ver qué corregir' : 'Ver los datos'),
              size: RisegButtonSize.compact,
              variant: porConfirmar ? RisegButtonVariant.primary : RisegButtonVariant.secondary,
              onPressed: _abrir,
            ),
        ],
      ),
    );
  }
}

/// **REVISA LO QUE LEÍMOS DE TU CONTRATO** (CU-8A, pantalla A aprobada): la hoja del contrato
/// con lo que Cumple encontró marcado (verde = seguro, ámbar = no estamos seguros) y, al lado,
/// cada dato con su «Corregir». El proveedor confirma; si cambia el folio, las fechas o el
/// número de trabajadores, SEVENTRA lo revisa. Nunca se rechaza por un escaneo dudoso.
class RevisaTuContrato extends StatefulWidget {
  const RevisaTuContrato({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    this.alVerElContrato,
    this.guardia,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;
  final VoidCallback? alVerElContrato;

  /// El de la sesión (D-56). Sin él (pruebas), uno propio que nadie consulta.
  final GuardiaDeSalida? guardia;

  @override
  State<RevisaTuContrato> createState() => _RevisaTuContratoState();
}

class _RevisaTuContratoState extends State<RevisaTuContrato> with DeclaraSuTrabajoSinGuardar {
  final _sinGuardia = GuardiaDeSalida();

  @override
  GuardiaDeSalida get guardia => widget.guardia ?? _sinGuardia;

  @override
  bool get hayCambiosSinGuardar => _corregido.isNotEmpty;

  @override
  String get queSePierde => 'los datos que corregiste de tu contrato';

  ContratoDelServicio? _contrato;
  Failure? _fallo;
  bool _guardando = false;
  String? _mensaje;

  /// Lo que el proveedor corrigió en esta pantalla, por código.
  final Map<String, String?> _corregido = {};
  bool? _firmado;

  int _hoja = 1;
  final Map<int, Uint8List?> _imagenes = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);
    final r = await widget.repositorio.contrato(widget.empresaId, widget.ligaId);
    if (!mounted) return;
    setState(() {
      r.when(
        ok: (c) {
          _contrato = c;
          _corregido.clear();
          final firmas = c.dato(CampoDelContrato.firmado)?.mostrado;
          _firmado = firmas == null ? null : firmas == 'true';
          final conImagen = c.hojas.where((h) => h.tieneImagen).toList();
          if (conImagen.isNotEmpty && !conImagen.any((h) => h.numero == _hoja)) _hoja = conImagen.first.numero;
        },
        failure: (f) => _fallo = f,
      );
    });
    await _cargarHoja(_hoja);
  }

  Future<void> _cargarHoja(int n) async {
    final c = _contrato;
    if (c == null || _imagenes.containsKey(n) || !c.hojas.any((h) => h.numero == n && h.tieneImagen)) return;
    final r = await widget.repositorio.hojaDelContrato(widget.empresaId, widget.ligaId, n);
    if (!mounted) return;
    setState(() => _imagenes[n] = r.when(ok: (a) => a.bytes, failure: (_) => null));
  }

  String? _valor(String codigo) =>
      _corregido.containsKey(codigo) ? _corregido[codigo] : _contrato?.dato(codigo)?.mostrado;

  Future<void> _corregir(String codigo) async {
    final actual = _valor(codigo);
    if (CampoDelContrato.esFecha(codigo)) {
      final inicial = DateTime.tryParse(actual ?? '') ?? DateTime.now();
      final elegida = await showDatePicker(
        context: context,
        initialDate: inicial,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        helpText: CampoDelContrato.nombre(codigo),
      );
      if (elegida == null || !mounted) return;
      final texto =
          '${elegida.year.toString().padLeft(4, '0')}-${elegida.month.toString().padLeft(2, '0')}-${elegida.day.toString().padLeft(2, '0')}';
      setState(() => _corregido[codigo] = texto);
      return;
    }

    final control = TextEditingController(text: actual ?? '');
    final numero = codigo == CampoDelContrato.trabajadores;
    final nuevo = await RisegDialog.showForm<String>(
      context: context,
      title: CampoDelContrato.nombre(codigo),
      confirmLabel: 'Guardar',
      cancelLabel: 'Cancelar',
      contentBuilder: (_) => RisegTextField(
        key: const Key('cumple-contrato-campo'),
        label: 'Como dice tu contrato',
        controller: control,
        autofocus: true,
        maxLines: codigo == CampoDelContrato.objeto ? 4 : 1,
        keyboardType: numero ? TextInputType.number : null,
        inputFormatters: numero ? [FilteringTextInputFormatter.digitsOnly] : null,
      ),
      onConfirm: () async {
        final t = control.text.trim();
        return codigo == CampoDelContrato.objeto || codigo == CampoDelContrato.folio ? t : t.toUpperCase();
      },
    );
    control.dispose();
    if (nuevo == null || !mounted) return;
    setState(() => _corregido[codigo] = nuevo.isEmpty ? null : nuevo);
  }

  Future<void> _confirmar() async {
    final firmado = _firmado;
    if (firmado == null) {
      setState(() => _mensaje = 'Dinos si el contrato está firmado por las dos partes.');
      return;
    }
    setState(() {
      _guardando = true;
      _mensaje = null;
    });
    final r = await widget.repositorio.confirmarContrato(
      widget.empresaId,
      widget.ligaId,
      ConfirmacionDelContrato(
        firmado: firmado,
        folio: _valor(CampoDelContrato.folio),
        clienteRfc: _valor(CampoDelContrato.clienteRfc),
        proveedorRfc: _valor(CampoDelContrato.proveedorRfc),
        trabajadores: int.tryParse(_valor(CampoDelContrato.trabajadores) ?? ''),
        desde: _valor(CampoDelContrato.desde),
        hasta: _valor(CampoDelContrato.hasta),
        objeto: _valor(CampoDelContrato.objeto),
      ),
    );
    if (!mounted) return;
    setState(() {
      _guardando = false;
      r.when(
        ok: (c) {
          _contrato = c;
          _corregido.clear();
          _mensaje = c.estado == 'en_revision'
              ? 'Gracias. SEVENTRA lo revisará en un día hábil. Mientras, cuenta lo que escribiste.'
              : 'Listo: los datos de tu contrato quedaron confirmados.';
        },
        failure: (f) => _mensaje = MensajesHumanos.deMutacion(f),
      );
    });
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(child: Builder(builder: _pantalla));

  Widget _pantalla(BuildContext context) {
    final c = _contrato;
    if (_fallo case final f?) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(MensajesHumanos.deEmpresa(f), style: AppTypography.body.copyWith(color: context.colors.error)),
      );
    }
    if (c == null) return const Center(child: CircularProgressIndicator());

    final datos = _Datos(
      contrato: c,
      valor: _valor,
      corregido: _corregido.keys.toSet(),
      firmado: _firmado,
      alCorregir: c.estado == 'leyendo' ? null : _corregir,
      alFirmado: (v) => setState(() {
        _firmado = v;
        _mensaje = null;
      }),
    );
    final hoja = c.tieneImagen
        ? _Hoja(
            contrato: c,
            hoja: _hoja,
            imagen: _imagenes[_hoja],
            cargada: _imagenes.containsKey(_hoja),
            alCambiarDeHoja: (n) {
              setState(() => _hoja = n);
              _cargarHoja(n);
            },
          )
        : _SinImagen(alVer: widget.alVerElContrato);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          Text(
            [c.cliente, c.servicio, 'Contrato firmado'].where((x) => x.isNotEmpty).join(' › '),
            style: AppTypography.body.copyWith(color: context.colors.textMuted),
          ),
          const Text('Revisa lo que leímos de tu contrato', style: AppTypography.heading2),
          // CU-8B · los cruces que no salieron bien, con qué hacer. Ámbar: no detienen el pago.
          if (c.avisos.isNotEmpty) _AvisosDelCruce(avisos: c.avisos),
          _Encabezado(contrato: c),
          LayoutBuilder(
            builder: (context, medidas) => medidas.maxWidth < 900
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.md, children: [hoja, datos])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.lg,
                    children: [Expanded(flex: 10, child: hoja), Expanded(flex: 11, child: datos)],
                  ),
          ),
          if (_mensaje case final m?)
            Text(m, key: const Key('cumple-contrato-mensaje'), style: AppTypography.body.copyWith(fontWeight: FontWeight.w600)),
          if (c.estado != 'leyendo')
            Align(
              alignment: Alignment.centerRight,
              child: RisegButton(
                key: const Key('cumple-contrato-confirmar'),
                label: 'Confirmar los datos',
                loading: _guardando,
                // Las firmas se contestan antes: sin el Sí / No no se puede confirmar.
                onPressed: _guardando || _firmado == null ? null : _confirmar,
              ),
            ),
          Text(
            'Cada dato tiene su «Corregir». Si cambias o escribes el folio, las fechas o el número de '
            'trabajadores, SEVENTRA lo revisa. Cumple no guarda el texto de tu contrato ni lee sus montos.',
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// El aviso de arriba: cómo se leyó y qué falta.
class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.contrato});

  final ContratoDelServicio contrato;

  @override
  Widget build(BuildContext context) {
    final c = contrato;
    final l = c.lectura;
    final hojas = l == null || l.hojas == 0 ? '' : ' (${l.hojas} ${l.hojas == 1 ? 'hoja' : 'hojas'})';
    final (texto, ambar) = switch (c.estado) {
      'leyendo' => ('Estamos leyendo tu contrato. Vuelve en unos minutos.', false),
      'en_revision' => (
        'SEVENTRA está revisando los datos que corregiste'
            '${c.revisionAMasTardar == null ? '' : ', a más tardar el ${fechaCorta(c.revisionAMasTardar!)}'}. '
            'Mientras, cuenta lo que escribiste.',
        false,
      ),
      'confirmado' => (
        '${c.confirmadoPor == 'revisor' ? 'SEVENTRA revisó' : 'Confirmaste'} estos datos'
            '${c.confirmadoEl == null ? '' : ' el ${fechaCorta(c.confirmadoEl!)}'}.',
        false,
      ),
      _ when l?.noSePudoLeer ?? false => (
        'No pudimos leer tu contrato$hojas. Escribe sus datos con «Corregir» y confírmalos.',
        true,
      ),
      _ => (
        'Leímos tu contrato${l?.lector == 'texto' ? '' : ' escaneado'}$hojas. Confirma estos datos; si alguno está mal, '
            'corrígelo. Lo marcado en amarillo no lo encontramos o no estamos seguros.',
        false,
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        if (c.notaDeRevision case final nota?)
          _Caja(ambar: true, texto: 'SEVENTRA te pide corregir: $nota', llave: const Key('cumple-contrato-nota')),
        _Caja(ambar: ambar, texto: texto, llave: const Key('cumple-contrato-estado')),
      ],
    );
  }
}

/// Los avisos de los cruces (CU-8B): cada uno con lo que hay que hacer.
class _AvisosDelCruce extends StatelessWidget {
  const _AvisosDelCruce({required this.avisos});

  final List<AvisoDelCruce> avisos;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('cumple-contrato-avisos'),
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(
      color: _ambarFondo,
      border: Border.all(color: _ambarBorde),
      borderRadius: AppRadius.mdRadius,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Text(
          avisos.any((a) => a.esVencido)
              ? 'Tu cliente ve estos avisos. Si el contrato sigue vencido al acabar la tolerancia, se detiene el pago.'
              : 'Tu cliente ve estos avisos. No detienen el pago, pero conviene corregirlos.',
          style: AppTypography.bodyStrong.copyWith(color: _ambar),
        ),
        for (final a in avisos)
          Row(
            key: Key('cumple-contrato-aviso-${a.codigo}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.error_outline, size: 18, color: _ambar),
              ),
              Expanded(child: Text(a.texto, style: AppTypography.body)),
            ],
          ),
      ],
    ),
  );
}

class _Caja extends StatelessWidget {
  const _Caja({required this.ambar, required this.texto, this.llave});

  final bool ambar;
  final String texto;
  final Key? llave;

  @override
  Widget build(BuildContext context) => Container(
    key: llave,
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(
      color: ambar ? _ambarFondo : ColoresDeCumple.verdeSuave,
      border: Border.all(color: ambar ? _ambarBorde : ColoresDeCumple.verdeClaro.withValues(alpha: .4)),
      borderRadius: AppRadius.mdRadius,
    ),
    child: Text(texto, style: AppTypography.body),
  );
}

/// La hoja del contrato con lo encontrado marcado encima.
class _Hoja extends StatelessWidget {
  const _Hoja({
    required this.contrato,
    required this.hoja,
    required this.imagen,
    required this.cargada,
    required this.alCambiarDeHoja,
  });

  final ContratoDelServicio contrato;
  final int hoja;
  final Uint8List? imagen;
  final bool cargada;
  final ValueChanged<int> alCambiarDeHoja;

  @override
  Widget build(BuildContext context) {
    final conImagen = [for (final h in contrato.hojas) if (h.tieneImagen) h.numero];
    final cajas = [
      for (final d in contrato.datos)
        if (d.hoja == hoja && d.caja != null) (caja: d.caja!, seguro: d.seguro),
    ];
    final i = conImagen.indexOf(hoja);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Container(
          key: const Key('cumple-contrato-hoja'),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFDDD8CC)),
            borderRadius: AppRadius.smRadius,
            color: const Color(0xFFFBFAF6),
          ),
          clipBehavior: Clip.antiAlias,
          child: switch (imagen) {
            final bytes? => Stack(
              children: [
                Image.memory(
                  bytes,
                  width: double.infinity,
                  fit: BoxFit.fitWidth,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const _HojaSinImagen(texto: 'No se pudo enseñar esta hoja.'),
                ),
                Positioned.fill(
                  child: CustomPaint(key: const Key('cumple-contrato-cajas'), painter: _Cajas(cajas)),
                ),
              ],
            ),
            null when !cargada => const SizedBox(height: 320, child: Center(child: CircularProgressIndicator())),
            null => const _HojaSinImagen(texto: 'No se pudo enseñar esta hoja.'),
          },
        ),
        if (conImagen.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                key: const Key('cumple-contrato-hoja-anterior'),
                tooltip: 'Hoja anterior',
                onPressed: i > 0 ? () => alCambiarDeHoja(conImagen[i - 1]) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('Hoja $hoja de ${contrato.lectura?.hojas ?? conImagen.length}', style: AppTypography.body),
              IconButton(
                key: const Key('cumple-contrato-hoja-siguiente'),
                tooltip: 'Hoja siguiente',
                onPressed: i >= 0 && i < conImagen.length - 1 ? () => alCambiarDeHoja(conImagen[i + 1]) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}

class _HojaSinImagen extends StatelessWidget {
  const _HojaSinImagen({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 200,
    child: Center(child: Text(texto, style: AppTypography.body.copyWith(color: context.colors.textMuted))),
  );
}

/// Las marcas sobre la hoja: verde llena lo seguro, ámbar discontinuo lo dudoso.
class _Cajas extends CustomPainter {
  _Cajas(this.cajas);

  final List<({List<double> caja, bool seguro})> cajas;

  @override
  void paint(Canvas canvas, Size size) {
    for (final c in cajas) {
      final r = Rect.fromLTWH(
        c.caja[0] * size.width,
        c.caja[1] * size.height,
        c.caja[2] * size.width,
        c.caja[3] * size.height,
      ).inflate(2);
      final color = c.seguro ? ColoresDeCumple.verde : _ambar;
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(3)),
        Paint()..color = color.withValues(alpha: .16),
      );
      final borde = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      if (c.seguro) {
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), borde);
      } else {
        _discontinuo(canvas, r, borde);
      }
    }
  }

  static void _discontinuo(Canvas canvas, Rect r, Paint p) {
    const trazo = 6.0;
    const hueco = 4.0;
    void linea(Offset a, Offset b) {
      final largo = (b - a).distance;
      final dir = (b - a) / largo;
      for (var t = 0.0; t < largo; t += trazo + hueco) {
        canvas.drawLine(a + dir * t, a + dir * (t + trazo).clamp(0, largo), p);
      }
    }

    linea(r.topLeft, r.topRight);
    linea(r.topRight, r.bottomRight);
    linea(r.bottomRight, r.bottomLeft);
    linea(r.bottomLeft, r.topLeft);
  }

  @override
  bool shouldRepaint(_Cajas antes) => antes.cajas != cajas;
}

/// Un contrato que llegó como PDF con texto: no hay hoja que enseñar aquí.
class _SinImagen extends StatelessWidget {
  const _SinImagen({required this.alVer});

  final VoidCallback? alVer;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('cumple-contrato-sin-imagen'),
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      border: Border.all(color: context.colors.borderSubtle),
      borderRadius: AppRadius.mdRadius,
    ),
    child: Column(
      spacing: AppSpacing.sm,
      children: [
        Icon(Icons.picture_as_pdf_outlined, size: 40, color: context.colors.textMuted),
        const Text('Tu contrato es un PDF con texto: lo leímos directo.', style: AppTypography.body, textAlign: TextAlign.center),
        if (alVer != null)
          RisegButton(
            key: const Key('cumple-contrato-ver'),
            label: 'Ver el contrato',
            variant: RisegButtonVariant.secondary,
            onPressed: alVer,
          ),
      ],
    ),
  );
}

/// Los datos, uno por renglón, y la pregunta de las firmas.
class _Datos extends StatelessWidget {
  const _Datos({
    required this.contrato,
    required this.valor,
    required this.corregido,
    required this.firmado,
    required this.alCorregir,
    required this.alFirmado,
  });

  final ContratoDelServicio contrato;
  final String? Function(String codigo) valor;
  final Set<String> corregido;
  final bool? firmado;
  final void Function(String codigo)? alCorregir;
  final ValueChanged<bool> alFirmado;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.xs,
    children: [
      for (final codigo in CampoDelContrato.enRenglon)
        _RenglonDelDato(
          codigo: codigo,
          dato: contrato.dato(codigo),
          valor: valor(codigo),
          corregido: corregido.contains(codigo),
          alCorregir: alCorregir == null ? null : () => alCorregir!(codigo),
        ),
      _Firmas(firmado: firmado, dato: contrato.dato(CampoDelContrato.firmado), alCambiar: alFirmado),
    ],
  );
}

class _RenglonDelDato extends StatelessWidget {
  const _RenglonDelDato({
    required this.codigo,
    required this.dato,
    required this.valor,
    required this.corregido,
    required this.alCorregir,
  });

  final String codigo;
  final DatoDelContrato? dato;
  final String? valor;
  final bool corregido;
  final VoidCallback? alCorregir;

  @override
  Widget build(BuildContext context) {
    final d = dato;
    final cambiado = corregido || (d?.valor != null && d?.leido != null && d!.valor != d.leido);
    final (chip, tono) = switch (valor) {
      _ when cambiado => ('Corregido', RisegStatusTone.info),
      null => ('No lo encontramos', RisegStatusTone.warning),
      _ when !(d?.seguro ?? false) => ('No estoy seguro', RisegStatusTone.warning),
      _ => ('Leído', RisegStatusTone.success),
    };
    final dudoso = tono == RisegStatusTone.warning;
    final mostrado = valor == null
        ? '—'
        : CampoDelContrato.esFecha(codigo)
        ? fechaDelContrato(valor)
        : valor!;
    return Container(
      key: Key('cumple-contrato-dato-$codigo'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: dudoso ? _ambarFondo : const Color(0xFFFAFBFA),
        border: Border.all(color: dudoso ? _ambarBorde : const Color(0xFFD5D9DF)),
        borderRadius: AppRadius.smRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(
            CampoDelContrato.nombre(codigo).toUpperCase(),
            style: AppTypography.caption.copyWith(color: context.colors.textMuted, fontWeight: FontWeight.w600),
          ),
          Row(
            spacing: AppSpacing.xs,
            children: [
              Expanded(child: Text(mostrado, style: AppTypography.body)),
              RisegStatusBadge(label: chip, tone: tono),
              if (alCorregir != null)
                TextButton(
                  key: Key('cumple-contrato-corregir-$codigo'),
                  onPressed: alCorregir,
                  child: const Text('Corregir'),
                ),
            ],
          ),
          if (d?.pista case final p?) Text(p, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
          if (d?.hoja case final h? when valor != null && !cambiado)
            Text('En la hoja $h', style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
        ],
      ),
    );
  }
}

class _Firmas extends StatelessWidget {
  const _Firmas({required this.firmado, required this.dato, required this.alCambiar});

  final bool? firmado;
  final DatoDelContrato? dato;
  final ValueChanged<bool> alCambiar;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('cumple-contrato-firmas'),
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(
      color: firmado == null ? _ambarFondo : const Color(0xFFFAFBFA),
      border: Border.all(color: firmado == null ? _ambarBorde : const Color(0xFFD5D9DF)),
      borderRadius: AppRadius.smRadius,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Text('¿Está firmado por las dos partes?', style: AppTypography.body.copyWith(fontWeight: FontWeight.w600)),
        Wrap(
          spacing: AppSpacing.xs,
          children: [
            ChoiceChip(
              key: const Key('cumple-contrato-firmado-si'),
              label: const Text('Sí'),
              selected: firmado == true,
              // Verde sólido de Cumple con letra blanca: el tema general lo pintaba azul pálido.
              selectedColor: ColoresDeCumple.verde,
              checkmarkColor: Colors.white,
              labelStyle: TextStyle(
                color: firmado == true ? Colors.white : ColoresDeCumple.tinta,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => alCambiar(true),
            ),
            ChoiceChip(
              key: const Key('cumple-contrato-firmado-no'),
              label: const Text('No'),
              selected: firmado == false,
              selectedColor: _ambarFondo,
              labelStyle: const TextStyle(color: ColoresDeCumple.tinta, fontWeight: FontWeight.w600),
              onSelected: (_) => alCambiar(false),
            ),
          ],
        ),
        if (firmado == null)
          Text(
            'Contesta esto para poder confirmar.',
            style: AppTypography.caption.copyWith(color: _ambar),
          ),
        if (firmado == false)
          Text(
            'Sube el contrato firmado por las dos partes cuando lo tengas.',
            style: AppTypography.caption.copyWith(color: _ambar),
          ),
      ],
    ),
  );
}

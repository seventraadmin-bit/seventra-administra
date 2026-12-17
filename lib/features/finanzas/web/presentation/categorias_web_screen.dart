import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/finanzas_repositorio_http.dart';
import '../modelos/finanzas.dart';
import 'cuadro_que_guarda.dart';
import 'piezas_de_documento.dart';
import 'piezas_de_finanzas.dart';

/// Los tres actos de las categorías, **cada uno con su permiso**.
typedef PermisosDeCategorias = ({bool crear, bool corregir, bool archivar});

/// **CATEGORÍAS** (Finanzas 1): en qué se va el dinero y de dónde viene, en un año.
class CategoriasWebScreen extends StatefulWidget {
  const CategoriasWebScreen({
    required this.repositorio,
    required this.empresaId,
    required this.permisos,
    required this.guardia,
    super.key,
  });

  final FinanzasRepositorioHttp repositorio;
  final String empresaId;
  final PermisosDeCategorias permisos;
  final GuardiaDeSalida guardia;

  @override
  State<CategoriasWebScreen> createState() => _CategoriasWebScreenState();
}

class _CategoriasWebScreenState extends State<CategoriasWebScreen> {
  CategoriasDelAnio? _leidas;
  Failure? _fallo;
  bool _archivadas = false;
  bool _agregando = false;
  int _anio = DiaDeNegocio.hoy().anio;
  int _lectura = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(CategoriasWebScreen antes) {
    super.didUpdateWidget(antes);

    if (antes.empresaId != widget.empresaId) {
      _leidas = null;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final lectura = ++_lectura;

    setState(() => _fallo = null);

    final leidas = await widget.repositorio.categorias(
      empresaId: widget.empresaId,
      archivadas: _archivadas,
      anio: _anio,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() => leidas.when(ok: (c) => _leidas = c, failure: (f) => _fallo = f));
  }

  void _ver({bool? archivadas, int? anio}) {
    _archivadas = archivadas ?? _archivadas;
    _anio = anio ?? _anio;
    _cargar();
  }

  Future<void> _capturar([CategoriaFinanciera? categoria]) async {
    final quedo = await mostrarCuadro<CategoriaFinanciera>(
      context,
      _Categoria(
        donde: (
          repositorio: widget.repositorio,
          empresaId: widget.empresaId,
          guardia: widget.guardia,
        ),
        corrige: categoria,
      ),
    );

    if (!mounted) return;
    if (quedo != null) RisegFeedback.showSuccess(context, '${quedo.nombre} quedó guardada.');

    await _cargar();
  }

  Future<void> _agregarRecomendadas() async {
    setState(() => _agregando = true);

    final hecho = await widget.repositorio.agregarRecomendadas(empresaId: widget.empresaId);

    if (!mounted) return;

    setState(() => _agregando = false);
    hecho.when(
      ok: (cuantas) => RisegFeedback.showSuccess(context, switch (cuantas) {
        0 => 'Ya las tenías todas.',
        1 => 'Se agregó 1 categoría.',
        _ => 'Se agregaron $cuantas categorías.',
      }),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
    await _cargar();
  }

  Future<void> _archivar(CategoriaFinanciera c) async {
    if (!c.archivada) {
      final si = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Archivar ${c.nombre}?',
        message:
            'Ya no se ofrece al registrar. Lo que ya la tiene la conserva, y la puedes '
            'volver a usar.',
        confirmLabel: 'Archivar',
        cancelLabel: 'Volver',
      );

      if (si != true || !mounted) return;
    }

    final hecho = await widget.repositorio.archivarCategoria(
      empresaId: widget.empresaId,
      categoria: c,
      archivar: !c.archivada,
    );

    if (!mounted) return;

    hecho.when(
      ok: (_) => RisegFeedback.showSuccess(
        context,
        c.archivada ? '${c.nombre} se puede usar otra vez.' : '${c.nombre} pasó a Archivadas.',
      ),
      failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
    await _cargar();
  }

  // =========================================================================
  // Pantalla
  // =========================================================================

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.surfaceSunken,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          _portada(),
          _barra(),
          switch ((_leidas, _fallo)) {
            (_, final f?) => TarjetaDeDinero(
              child: RisegEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'No se pudieron leer las categorías',
                message: MensajesHumanos.deEmpresa(f),
                primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
              ),
            ),
            (final c?, _) => EnParejas(igualDeAltas: false, [
              for (final clase in [ClaseDeMovimiento.egreso, ClaseDeMovimiento.ingreso])
                _lado(c, clase),
            ]),
            _ => const Padding(
              padding: EdgeInsets.all(AppSpacing.xxl),
              child: Center(child: CircularProgressIndicator()),
            ),
          },
        ],
      ),
    ),
  );

  Widget _portada() => PortadaAzul(
    key: const Key('categorias-portada'),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.lg,
      runSpacing: AppSpacing.md,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'En qué se va tu dinero y de dónde viene',
              style: AppTypography.heading1.copyWith(color: Colors.white),
            ),
            const TextoClaro(
              'Son opcionales al registrar. Entre más las uses, más claro lo ves.',
            ),
          ],
        ),
        if (widget.permisos.crear)
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              BotonDePortada(
                key: const Key('categorias-recomendadas'),
                texto: 'Agregar las recomendadas',
                contorno: true,
                alPulsar: _agregando ? null : _agregarRecomendadas,
              ),
              BotonDePortada(
                key: const Key('categorias-nueva'),
                texto: 'Nueva categoría',
                icono: Icons.add,
                alPulsar: _capturar,
              ),
            ],
          ),
      ],
    ),
  );

  Widget _barra() {
    final esteAnio = DiaDeNegocio.hoy().anio;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        Segmentos(
          children: [
            for (final (llave, nombre, si) in [
              ('vigentes', 'Vigentes', false),
              ('archivadas', 'Archivadas', true),
            ])
              Segmento(
                key: Key('categorias-$llave'),
                texto: nombre,
                marcado: _archivadas == si,
                alPulsar: () => _ver(archivadas: si),
              ),
          ],
        ),
        SizedBox(
          width: 160,
          child: RisegSelect<int>(
            key: const Key('categorias-anio'),
            label: 'Año',
            value: _anio,
            items: [
              for (var a = esteAnio; a > esteAnio - 5; a--)
                RisegSelectItem(value: a, label: '$a'),
            ],
            onChanged: (a) => _ver(anio: a),
          ),
        ),
      ],
    );
  }

  Widget _lado(CategoriasDelAnio todas, ClaseDeMovimiento clase) {
    final colors = context.colors;
    final renglones = [
      // LO DE LOS CLIENTES no es una categoría de nadie: no se edita ni se archiva.
      if (!clase.esEgreso && !_archivadas)
        (nombre: 'Cobranza', importes: todas.cobranza, categoria: null),
      for (final c in todas.categorias)
        if (c.uso.sirveEn(clase)) (nombre: c.nombre, importes: c.importes, categoria: c),
      if (!_archivadas && todas.sinCategoria.enPesos(clase) > 0)
        (nombre: 'Sin categoría', importes: todas.sinCategoria, categoria: null),
      // FINANZAS 2 — LO QUE COBRAN LAS DEUDAS sí es un gasto; lo que baja la deuda, no.
      if (clase.esEgreso && !_archivadas && todas.intereses.enPesos(clase) > 0)
        (nombre: 'Intereses y comisiones', importes: todas.intereses, categoria: null),
    ]..sort((a, b) => b.importes.enPesos(clase).compareTo(a.importes.enPesos(clase)));
    final total = renglones.fold(0, (suma, r) => suma + r.importes.enPesos(clase));
    final color = clase.esEgreso ? colors.warning : colors.success;

    return TarjetaDeDinero(
      key: Key('categorias-de-${clase.pestana}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(conMayuscula(clase.pestana), style: AppTypography.heading3)),
              Text(
                '${importeEnPantalla(total)} en $_anio',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (renglones.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                _archivadas
                    ? 'No hay categorías archivadas.'
                    : 'Todavía no hay. Agrega las recomendadas para empezar.',
                style: AppTypography.body.copyWith(color: colors.textMuted),
              ),
            ),
          for (final r in renglones) ...[
            const Divider(height: 1),
            _renglon(r.nombre, r.importes, r.categoria, clase, total, color),
          ],
        ],
      ),
    );
  }

  Widget _renglon(
    String nombre,
    List<ImporteDeCategoria> importes,
    CategoriaFinanciera? categoria,
    ClaseDeMovimiento clase,
    int total,
    Color color,
  ) {
    final menores = importes.enPesos(clase);
    final otras = importes.enOtras(clase);
    final acciones = categoria == null ? const <RisegMenuAction>[] : _acciones(categoria);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          IconoDeDinero(
            iconoDeCategoria(nombre),
            tono: menores == 0 && otras.isEmpty
                ? TonoDeDinero.gris
                : clase.esEgreso
                ? TonoDeDinero.naranja
                : TonoDeDinero.verde,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 7,
              children: [
                Row(
                  spacing: AppSpacing.xs,
                  children: [
                    Expanded(
                      child: Row(
                        spacing: AppSpacing.xs,
                        children: [
                          Flexible(
                            child: Text(
                              nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyStrong,
                            ),
                          ),
                          if (categoria?.uso == UsoDeCategoria.ambos)
                            Flexible(
                              flex: 2,
                              child: EtiquetaDeCategoria(
                                clase.esEgreso ? 'También en ingresos' : 'También en egresos',
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      [
                        if (menores > 0 || otras.isEmpty)
                          importeEnPantalla(menores == 0 ? null : menores),
                        for (final (moneda, m) in otras) importeEnPantalla(m, moneda),
                      ].join(' y '),
                      style: AppTypography.bodyStrong.copyWith(
                        fontFeatures: AppTypography.dataFeatures,
                      ),
                    ),
                  ],
                ),
                ClipRRect(
                  borderRadius: AppRadius.smRadius,
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : menores / total,
                    minHeight: 8,
                    color: color,
                    backgroundColor: context.colors.surfaceSunken,
                    semanticsLabel: nombre,
                  ),
                ),
              ],
            ),
          ),
          if (acciones.isNotEmpty)
            RisegActionsMenu(
              // UNA DE LOS DOS LADOS sale dos veces.
              menuKey: Key('categoria-mas-${clase.nombre}-${categoria!.id}'),
              texto: 'Más',
              tooltip: 'Qué puedes hacer con $nombre',
              actions: acciones,
            )
          else if (widget.permisos.corregir || widget.permisos.archivar)
            // EL LUGAR DEL BOTÓN: sin él, esta barra mediría más que las otras.
            const SizedBox(width: 63),
        ],
      ),
    );
  }

  List<RisegMenuAction> _acciones(CategoriaFinanciera c) => [
    if (widget.permisos.corregir && !c.archivada)
      RisegMenuAction(
        key: Key('categoria-corregir-${c.id}'),
        label: 'Cambiar el nombre o para qué sirve',
        icon: Icons.edit_outlined,
        onTap: () => _capturar(c),
      ),
    if (widget.permisos.archivar)
      RisegMenuAction(
        key: Key('categoria-archivar-${c.id}'),
        label: c.archivada ? 'Volver a usarla' : 'Archivar',
        icon: c.archivada ? Icons.unarchive_outlined : Icons.archive_outlined,
        onTap: () => _archivar(c),
      ),
  ];
}

class _Categoria extends StatefulWidget {
  const _Categoria({required this.donde, this.corrige});

  final DondeFinanzas donde;

  /// Nula al crear una.
  final CategoriaFinanciera? corrige;

  @override
  State<_Categoria> createState() => _CategoriaState();
}

class _CategoriaState extends State<_Categoria>
    with DeclaraSuTrabajoSinGuardar<_Categoria>, CuadroQueGuarda {
  late final _nombre = TextEditingController(text: widget.corrige?.nombre);
  late UsoDeCategoria? _uso = widget.corrige?.uso;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  String get llave => 'categoria';

  @override
  String get queSePierde => 'la categoría';

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo &&
      (_nombre.text.trim() != (widget.corrige?.nombre ?? '') || _uso != widget.corrige?.uso);

  @override
  bool get listo => _nombre.text.trim().isNotEmpty && _uso != null;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Future<void> mandar() async {
    final (repositorio, empresaId) = (widget.donde.repositorio, widget.donde.empresaId);
    final nombre = _nombre.text.trim();
    final hecho = switch (widget.corrige) {
      final c? => await repositorio.corregirCategoria(
        empresaId: empresaId,
        categoria: c,
        nombre: nombre,
        uso: _uso!,
      ),
      null => await repositorio.crearCategoria(
        empresaId: empresaId,
        nombre: nombre,
        uso: _uso!,
      ),
    };

    if (mounted) hecho.when(ok: cerrarCon, failure: seRechazo);
  }

  @override
  Widget build(BuildContext context) {
    final nombre = _nombre.text.trim();

    return cuadroDeDosLados(
      alAzul: [
        IconoClaro(iconoDeCategoria(nombre)),
        const SizedBox(height: AppSpacing.md),
        Text(
          nombre.isEmpty ? 'Categoría nueva' : nombre,
          style: AppTypography.heading2.copyWith(color: Colors.white),
        ),
        if (_uso case final u?) TextoClaro(u.nombre),
      ],
      titulo: widget.corrige == null ? 'Nueva categoría' : 'Cambiar la categoría',
      boton: widget.corrige == null ? 'Agregar la categoría' : 'Guardar el cambio',
      sePuede: widget.corrige == null || hayCambiosSinGuardar,
      cuerpo: [
        RisegTextField(
          key: const Key('categoria-nombre'),
          label: '¿Cómo se llama?',
          controller: _nombre,
          errorText: conFaltas && nombre.isEmpty ? 'Escribe cómo se llama.' : null,
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
          onChanged: (_) => setState(() {}),
        ),
        RisegSelect<UsoDeCategoria>(
          key: const Key('categoria-uso'),
          label: '¿Para qué sirve?',
          value: _uso,
          errorText: conFaltas && _uso == null ? 'Elige para qué sirve.' : null,
          items: [
            for (final u in UsoDeCategoria.values) RisegSelectItem(value: u, label: u.nombre),
          ],
          onChanged: (v) => setState(() => _uso = v),
        ),
        if (widget.corrige != null)
          const Text(
            'Lo que ya la tiene la conserva, con el nombre nuevo.',
            style: AppTypography.body,
          ),
      ],
    );
  }
}

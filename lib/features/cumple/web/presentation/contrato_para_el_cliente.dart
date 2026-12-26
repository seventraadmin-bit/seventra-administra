import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/abrir_archivo.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../datos/cumple_repositorio_http.dart';
import '../modelos/contrato.dart';
import '../modelos/documentos.dart' show MesDeCumple;
import 'piezas_de_cumple.dart';

/// Los colores de los chips del cruce, puestos a mano: dentro de una tarjeta de Cumple nada
/// sale con el azul de Administra.
const _verdeFondo = Color(0xFFE3F3E8);
const _ambar = Color(0xFF8A6100);
const _ambarFondo = Color(0xFFFFF5E0);
const _rojo = Color(0xFFB42318);
const _rojoFondo = Color(0xFFFDE6E6);
const _gris = Color(0xFF4B5563);
const _grisFondo = Color(0xFFEEF0F3);

/// **El chip de un cruce** (pantalla B): verde «Coincide» / «Vigente», ámbar el aviso y el
/// «por vencer», rojo «Vencido», gris «Tú decides». Con icono y palabra, nunca sólo el color.
class ChipDelCruce extends StatelessWidget {
  const ChipDelCruce({required this.resultado, required this.texto, super.key});

  final ResultadoDelCruce resultado;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final (fondo, tinta, icono) = switch (resultado) {
      ResultadoDelCruce.coincide => (_verdeFondo, ColoresDeCumple.verde, Icons.check),
      ResultadoDelCruce.aviso || ResultadoDelCruce.porVencer => (_ambarFondo, _ambar, Icons.error_outline),
      ResultadoDelCruce.vencido => (_rojoFondo, _rojo, Icons.close),
      ResultadoDelCruce.tuDecides || ResultadoDelCruce.sinDato => (_grisFondo, _gris, Icons.person_outline),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 16, color: tinta),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texto,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(color: tinta, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// **EL CONTRATO** (CU-8B, pantalla B aprobada), del lado del cliente, dentro de la ficha del
/// proveedor: qué dice el contrato, contra qué lo cruzó Cumple y cómo salió. Abajo, cómo se leyó,
/// quién lo confirmó, «Ver el contrato» y la tolerancia de personal. Nunca enseña montos.
class ElContratoDelProveedor extends StatefulWidget {
  const ElContratoDelProveedor({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    this.puedeCambiarTolerancia = false,
    this.abrir = abrirArchivo,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;

  /// La tolerancia vale para todos los proveedores; la cambia quien gestiona Cumple.
  final bool puedeCambiarTolerancia;

  /// Sólo para las pruebas.
  final void Function(ArchivoParaAbrir) abrir;

  @override
  State<ElContratoDelProveedor> createState() => _ElContratoDelProveedorState();
}

class _ElContratoDelProveedorState extends State<ElContratoDelProveedor> {
  ContratoParaElCliente? _contrato;
  Failure? _fallo;
  bool _ocupada = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _fallo = null);
    final r = await widget.repositorio.contratoDelProveedor(widget.empresaId, widget.ligaId);
    if (!mounted) return;
    setState(() => r.when(ok: (c) => _contrato = c, failure: (f) => _fallo = f));
  }

  Future<void> _ver(ContratoParaElCliente c) async {
    setState(() => _ocupada = true);
    final r = await widget.repositorio.archivoDelContrato(widget.empresaId, widget.ligaId, c);
    if (!mounted) return;
    setState(() => _ocupada = false);
    r.when(ok: widget.abrir, failure: (f) => RisegFeedback.showError(context, MensajesHumanos.deEmpresa(f)));
  }

  Future<void> _guardarTolerancia(int? porciento) async {
    setState(() => _ocupada = true);
    final r = await widget.repositorio.cambiarTolerancia(widget.empresaId, porciento);
    if (!mounted) return;
    setState(() => _ocupada = false);
    await r.when(
      ok: (_) async {
        RisegFeedback.showSuccess(
          context,
          porciento == null
              ? 'Listo. Vuelves a la tolerancia de SEVENTRA.'
              : 'Listo. La tolerancia de personal queda en $porciento % para todos tus proveedores.',
        );
        await _cargar();
      },
      failure: (f) async => RisegFeedback.showError(context, MensajesHumanos.deMutacion(f)),
    );
  }

  Future<void> _cambiarTolerancia(ContratoParaElCliente c) async {
    // El diálogo se abre fuera de la tarjeta: el verde se pone otra vez (RisegDialog sale azul).
    final porciento = await showDialog<int>(
      context: context,
      builder: (_) => TemaDeCumple(child: _DialogoDeTolerancia(actual: c.tolerancia)),
    );
    if (porciento == null || !mounted) return;
    await _guardarTolerancia(porciento);
  }

  @override
  Widget build(BuildContext context) => TemaDeCumple(
    child: RisegTarjeta(
      key: const Key('cumple-el-contrato'),
      titulo: 'El contrato',
      hijo: switch ((_fallo, _contrato)) {
        (final Failure f, _) => RisegEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo cargar el contrato',
          message: MensajesHumanos.deEmpresa(f),
          primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
        ),
        (_, null) => const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
        (_, final ContratoParaElCliente c) => Builder(builder: (context) => _cuerpo(context, c)),
      },
    ),
  );

  Widget _cuerpo(BuildContext context, ContratoParaElCliente c) {
    final colors = context.colors;
    final mudo = AppTypography.caption.copyWith(color: colors.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        if (c.sinContrato)
          Text(
            'El proveedor todavía no sube el contrato firmado de este servicio.',
            key: const Key('cumple-el-contrato-sin'),
            style: AppTypography.body.copyWith(color: colors.textMuted),
          )
        else if (c.porConfirmar || c.renglones.isEmpty)
          Text(
            c.mensaje ?? 'El proveedor está confirmando lo que leímos.',
            key: const Key('cumple-el-contrato-por-confirmar'),
            style: AppTypography.body.copyWith(color: colors.textMuted),
          )
        else ...[
          _Encabezado(estilo: mudo),
          for (final r in c.renglones) _Renglon(r),
          _Pie(contrato: c, estilo: mudo, alVer: _ocupada || !c.sePuedeVer ? null : () => _ver(c)),
        ],
        _Tolerancia(
          contrato: c,
          puedeCambiar: widget.puedeCambiarTolerancia && !_ocupada,
          alCambiar: () => _cambiarTolerancia(c),
          alVolver: () => _guardarTolerancia(null),
        ),
      ],
    );
  }
}

class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.estilo});

  final TextStyle estilo;

  @override
  Widget build(BuildContext context) {
    final e = estilo.copyWith(letterSpacing: 0.6, fontWeight: FontWeight.w700);
    return Row(
      spacing: AppSpacing.md,
      children: [
        Expanded(flex: 4, child: Text('QUÉ DICE EL CONTRATO', style: e)),
        Expanded(flex: 5, child: Text('CONTRA QUÉ SE CRUZÓ', style: e)),
        Expanded(flex: 3, child: Text('RESULTADO', style: e)),
      ],
    );
  }
}

class _Renglon extends StatelessWidget {
  const _Renglon(this.r);

  final RenglonDelCruce r;

  @override
  Widget build(BuildContext context) => Container(
    key: Key('cumple-el-contrato-${r.codigo}'),
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    decoration: BoxDecoration(border: Border(top: BorderSide(color: context.colors.borderSubtle))),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.md,
      children: [
        Expanded(flex: 4, child: Text(r.dice, style: AppTypography.bodyStrong)),
        Expanded(flex: 5, child: Text(r.contra, style: AppTypography.body)),
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              ChipDelCruce(resultado: r.resultado, texto: r.etiqueta),
              if (r.pista case final p?)
                Text(p, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// «Leído de un escaneo el 4 ene 2027 · confirmado por el proveedor · Ver el contrato».
class _Pie extends StatelessWidget {
  const _Pie({required this.contrato, required this.estilo, required this.alVer});

  final ContratoParaElCliente contrato;
  final TextStyle estilo;
  final VoidCallback? alVer;

  @override
  Widget build(BuildContext context) {
    final c = contrato;
    final leido = [
      c.lector == 'texto' ? 'Leído del PDF' : 'Leído de un escaneo',
      if (c.leidoEl case final f?) 'el ${fechaCorta(f)}',
    ].join(' ');
    final quien = switch ((c.estado, c.confirmadoPor)) {
      ('en_revision', _) => 'SEVENTRA revisa una corrección del proveedor',
      (_, 'revisor') => 'revisado por SEVENTRA',
      (_, 'escrito') => 'datos escritos por el proveedor',
      _ => 'confirmado por el proveedor',
    };
    return Wrap(
      key: const Key('cumple-el-contrato-pie'),
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.xs,
      children: [
        Text('$leido · $quien', style: estilo),
        if (c.sePuedeVer) ...[
          Text('·', style: estilo),
          TextButton(
            key: const Key('cumple-el-contrato-ver'),
            onPressed: alVer,
            style: TextButton.styleFrom(
              foregroundColor: ColoresDeCumple.verde,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 28),
            ),
            child: const Text('Ver el contrato'),
          ),
        ],
      ],
    );
  }
}

/// «Tolerancia de personal contra el contrato: 20 % (la de SEVENTRA)», con «Cambiar».
class _Tolerancia extends StatelessWidget {
  const _Tolerancia({
    required this.contrato,
    required this.puedeCambiar,
    required this.alCambiar,
    required this.alVolver,
  });

  final ContratoParaElCliente contrato;
  final bool puedeCambiar;
  final VoidCallback alCambiar;
  final VoidCallback alVolver;

  @override
  Widget build(BuildContext context) {
    final c = contrato;
    final boton = TextButton.styleFrom(
      foregroundColor: ColoresDeCumple.verde,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: const Size(0, 28),
    );
    return Container(
      key: const Key('cumple-tolerancia'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      decoration: const BoxDecoration(color: ColoresDeCumple.verdeSuave, borderRadius: AppRadius.mdRadius),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.xs,
        children: [
          const Icon(Icons.groups_2_outlined, size: 18, color: ColoresDeCumple.verde),
          Text(
            'Tolerancia de personal contra el contrato: ${c.tolerancia} % '
            '(${c.toleranciaEsDelCliente ? 'la tuya, para todos tus proveedores' : 'la de SEVENTRA'})',
            key: const Key('cumple-tolerancia-texto'),
            style: AppTypography.body,
          ),
          if (puedeCambiar) ...[
            TextButton(
              key: const Key('cumple-tolerancia-cambiar'),
              onPressed: alCambiar,
              style: boton,
              child: const Text('Cambiar'),
            ),
            if (c.toleranciaEsDelCliente)
              TextButton(
                key: const Key('cumple-tolerancia-seventra'),
                onPressed: alVolver,
                style: boton,
                child: const Text('Volver a la de SEVENTRA'),
              ),
          ],
        ],
      ),
    );
  }
}

/// Un solo número; sin controlador: lo escrito se pierde sólo si se cancela.
class _DialogoDeTolerancia extends StatefulWidget {
  const _DialogoDeTolerancia({required this.actual});

  final int actual;

  @override
  State<_DialogoDeTolerancia> createState() => _DialogoDeToleranciaState();
}

class _DialogoDeToleranciaState extends State<_DialogoDeTolerancia> {
  late String _texto = '${widget.actual}';
  String? _error;

  void _listo() {
    final n = int.tryParse(_texto.trim());
    if (n == null || n < 0 || n > 500) {
      setState(() => _error = 'Escribe un número, del cero al quinientos.');
      return;
    }
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tolerancia de personal'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          const Text(
            'Cuánto más personal que el del contrato aceptas antes del aviso. Con 20 %, un contrato de 10 '
            'trabajadores avisa desde 13. Vale para todos tus proveedores y no detiene el pago.',
            style: AppTypography.body,
          ),
          RisegTextField(
            key: const Key('cumple-tolerancia-campo'),
            label: 'Por ciento (ahora ${widget.actual} %)',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            errorText: _error,
            onChanged: (v) => _texto = v,
            onSubmitted: (_) => _listo(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        style: TextButton.styleFrom(foregroundColor: ColoresDeCumple.verde),
        child: const Text('Cancelar'),
      ),
      RisegButton(key: const Key('cumple-tolerancia-guardar'), label: 'Usar esta tolerancia', onPressed: _listo),
    ],
  );
}

/// **LA LISTA DE TRABAJADORES DEL MES** (CU-8B), del lado del cliente: la arma Cumple con el
/// personal que el proveedor asignó al servicio y el proveedor la confirma. Sólo nombre y puesto.
class ListaDeTrabajadoresDelProveedor extends StatefulWidget {
  const ListaDeTrabajadoresDelProveedor({
    required this.repositorio,
    required this.empresaId,
    required this.ligaId,
    this.hoy,
    super.key,
  });

  final CumpleRepositorioHttp repositorio;
  final String empresaId;
  final String ligaId;

  /// Sólo para las pruebas.
  final DateTime? hoy;

  @override
  State<ListaDeTrabajadoresDelProveedor> createState() => _ListaDeTrabajadoresDelProveedorState();
}

class _ListaDeTrabajadoresDelProveedorState extends State<ListaDeTrabajadoresDelProveedor> {
  late DateTime _mes = MesDeCumple.anterior(widget.hoy);
  ListaDeTrabajadores? _lista;
  Failure? _fallo;
  bool _cargando = true;

  String get _periodo => MesDeCumple.clave(_mes);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _fallo = null;
    });
    final r = await widget.repositorio.listaDelProveedor(widget.empresaId, widget.ligaId, _periodo);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      r.when(ok: (l) => _lista = l, failure: (f) => _fallo = f);
    });
  }

  void _moverMes(int cuantos) {
    setState(() => _mes = DateTime(_mes.year, _mes.month + cuantos));
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final mes = MesDeCumple.enPalabras(_periodo);
    return TemaDeCumple(
      child: RisegTarjeta(
        key: const Key('cumple-lista-de-trabajadores'),
        titulo: 'Lista de trabajadores de $mes',
        alDerecha: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
          IconButton(
            tooltip: 'Mes anterior',
            color: ColoresDeCumple.verde,
            onPressed: _cargando ? null : () => _moverMes(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Mes siguiente',
            color: ColoresDeCumple.verde,
            onPressed: _cargando ? null : () => _moverMes(1),
            icon: const Icon(Icons.chevron_right),
          ),
          ],
        ),
        hijo: switch ((_fallo, _lista, _cargando)) {
          (final Failure f, _, _) => RisegEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'No se pudo cargar la lista',
            message: MensajesHumanos.deEmpresa(f),
            primaryAction: RisegButton(label: 'Intentar de nuevo', onPressed: _cargar),
          ),
          (_, null, _) || (_, _, true) => const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(child: CircularProgressIndicator()),
          ),
          (_, final ListaDeTrabajadores l, _) => Builder(builder: (context) => _cuerpo(context, l)),
        },
      ),
    );
  }

  Widget _cuerpo(BuildContext context, ListaDeTrabajadores l) {
    final colors = context.colors;
    final (texto, resultado) = switch (l) {
      ListaDeTrabajadores(confirmada: true) => (
        'Confirmada por el proveedor${l.confirmadaEl == null ? '' : ' el ${fechaCorta(l.confirmadaEl!)}'}',
        ResultadoDelCruce.coincide,
      ),
      ListaDeTrabajadores(sinPersonal: true) => (
        'El proveedor no ha registrado personal en este servicio',
        ResultadoDelCruce.sinDato,
      ),
      _ => ('El proveedor no la ha confirmado', ResultadoDelCruce.aviso),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Text(
          'Cumple la arma con el personal que el proveedor asignó al servicio; el proveedor la confirma '
          'cada mes. Sólo nombre y puesto.',
          style: AppTypography.body.copyWith(color: colors.textMuted),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: ChipDelCruce(key: const Key('cumple-lista-estado'), resultado: resultado, texto: texto),
        ),
        for (final t in l.trabajadores)
          Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: colors.borderSubtle))),
            child: Row(
              spacing: AppSpacing.md,
              children: [
                Expanded(flex: 3, child: Text(t.nombre, style: AppTypography.bodyStrong)),
                Expanded(
                  flex: 2,
                  child: Text(t.puesto ?? '—', style: AppTypography.body.copyWith(color: colors.textMuted)),
                ),
              ],
            ),
          ),
        if (l.cuantos > 0)
          Text(
            '${l.cuantos} ${l.cuantos == 1 ? 'persona' : 'personas'}',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
      ],
    );
  }
}

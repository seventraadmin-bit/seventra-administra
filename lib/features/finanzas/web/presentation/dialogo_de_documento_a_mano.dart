import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../../../comercial/web/modelos/cliente.dart';
import '../../../comercial/web/modelos/cobro.dart';
import '../datos/documentos_repositorio_http.dart';
import '../modelos/documento_por_emitir.dart';
import 'piezas_de_documento.dart';

typedef ClienteParaElegir = ({String id, String nombre});

/// **«Hacer un documento a mano»** (f2-6). Devuelve los creados, o nulo si se canceló.
///
/// El periodo nace con el [mes] que se está viendo. Las fechas de emisión y de pago **no se
/// proponen**: aquí no hay una regla de la que salgan.
Future<List<DocumentoEnLista>?> mostrarDocumentoAMano(
  BuildContext context, {
  required DocumentosRepositorioHttp repositorio,
  required String empresaId,
  required List<Cliente> clientes,
  required DiaDeNegocio mes,
  required GuardiaDeSalida guardia,
  ClienteParaElegir? elegido,
}) => showDialog<List<DocumentoEnLista>>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DocumentoAMano(
    repositorio: repositorio,
    empresaId: empresaId,
    clientes: [
      for (final c in clientes) (id: c.id, nombre: c.nombreComercial),
      // UNO TERMINADO NO ESTÁ EN LA LISTA y aun así puede faltarle un documento.
      if (elegido != null && !clientes.any((c) => c.id == elegido.id)) elegido,
    ],
    clienteId: elegido?.id,
    mes: mes,
    guardia: guardia,
  ),
);

class _DocumentoAMano extends StatefulWidget {
  const _DocumentoAMano({
    required this.repositorio,
    required this.empresaId,
    required this.clientes,
    required this.clienteId,
    required this.mes,
    required this.guardia,
  });

  final DocumentosRepositorioHttp repositorio;
  final String empresaId;
  final List<ClienteParaElegir> clientes;
  final String? clienteId;
  final DiaDeNegocio mes;
  final GuardiaDeSalida guardia;

  @override
  State<_DocumentoAMano> createState() => _DocumentoAManoState();
}

class _DocumentoAManoState extends State<_DocumentoAMano>
    with DeclaraSuTrabajoSinGuardar<_DocumentoAMano> {
  late String? _cliente = widget.clienteId;
  late DiaDeNegocio _inicio = widget.mes;
  late DiaDeNegocio _fin = DiaDeNegocio.deFechaLocal(
    DateTime(widget.mes.anio, widget.mes.mes + 1, 0),
  );
  bool? _juntos;
  DiaDeNegocio? _seEmite;
  DiaDeNegocio? _sePaga;

  List<ServicioParaElegir>? _servicios;
  final _elegidos = <String>[];
  Failure? _fallo;

  /// Lo que saldría con lo elegido. Nulo mientras se calcula o si no se pudo.
  List<DocumentoPorCrear>? _saldria;

  int _lectura = 0;
  int _cuenta = 0;
  bool _creando = false;
  bool _mostrarFaltas = false;
  String? _rechazo;

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'el documento que estabas haciendo a mano';

  @override
  bool get hayCambiosSinGuardar =>
      _elegidos.isNotEmpty || _seEmite != null || _sePaga != null;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  bool get _alReves => _fin.diasDesde(_inicio) < 0;

  Future<void> _cargar() async {
    final lectura = ++_lectura;
    final cliente = _cliente;

    setState(() {
      _servicios = null;
      _fallo = null;
      _rechazo = null;
      _elegidos.clear();
      _saldria = null;
    });

    if (cliente == null || _alReves) return;

    final leidos = await widget.repositorio.serviciosParaElegir(
      empresaId: widget.empresaId,
      clienteId: cliente,
      inicio: _inicio,
      fin: _fin,
    );

    if (!mounted || lectura != _lectura) return;

    setState(() => leidos.when(ok: (s) => _servicios = s, failure: (f) => _fallo = f));
  }

  /// El total **lo da el servidor**: al juntar servicios, el IVA se redondea una vez.
  Future<void> _calcular() async {
    final cuenta = ++_cuenta;

    setState(() => _saldria = null);

    if (_elegidos.isEmpty) return;

    final leido = await widget.repositorio.cuantoSaldria(
      empresaId: widget.empresaId,
      clienteId: _cliente!,
      inicio: _inicio,
      fin: _fin,
      servicios: _elegidos,
      juntos: _elegidos.length > 1 ? _juntos : null,
    );

    if (!mounted || cuenta != _cuenta) return;

    setState(() => leido.when(
      ok: (d) => _saldria = d,
      failure: (f) => _rechazo = MensajesHumanos.deMutacion(f),
    ));
  }

  void _elegir(ServicioParaElegir s, bool puesto) {
    setState(() {
      _rechazo = null;
      puesto ? _elegidos.add(s.id) : _elegidos.remove(s.id);
    });
    _calcular();
  }

  Map<String, String> get _faltas => {
    if (_alReves) 'fin': 'El último día va después del primero.',
    if (_mostrarFaltas) ...{
      if (_cliente == null) 'cliente': 'Elige el cliente.',
      if (_elegidos.isEmpty) 'servicios': 'Elige al menos un servicio.',
      if (_elegidos.length > 1 && _juntos == null)
        'juntos': 'Elige si salen juntos o uno por servicio.',
      if (_seEmite == null) 'seEmite': 'Falta la fecha en que se emite.',
      if (_sePaga == null) 'sePaga': 'Falta la fecha en que se espera el pago.',
    },
  };

  Future<void> _crear() async {
    setState(() {
      _mostrarFaltas = true;
      _rechazo = null;
    });

    if (_faltas.isNotEmpty) return;

    setState(() => _creando = true);

    final creado = await widget.repositorio.crearAMano(
      empresaId: widget.empresaId,
      documento: DocumentoAMano(
        clienteId: _cliente!,
        inicio: _inicio,
        fin: _fin,
        servicios: _elegidos,
        juntos: _elegidos.length > 1 ? _juntos : null,
        seEmite: _seEmite!,
        sePaga: _sePaga!,
      ),
    );

    if (!mounted) return;

    creado.when(
      ok: (d) => Navigator.of(context).pop(d),
      failure: (f) => setState(() {
        _creando = false;
        _rechazo = MensajesHumanos.deMutacion(f);
      }),
    );
  }

  Future<void> _cancelar() async {
    final salir = await seSaleDelCuadro(context, hayCambios: hayCambiosSinGuardar);

    if (salir && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final faltas = _faltas;

    return CuadroDeDocumento(
      ancho: 960,
      titulo: 'Hacer un documento a mano',
      subtitulo: 'Para lo que no sale solo: un servicio que decides cada mes, o un periodo '
          'especial.',
      aviso: _rechazo,
      alPie: _total(),
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          EnFila([
            RisegSelect<String?>(
              key: const Key('a-mano-cliente'),
              label: 'Cliente',
              value: _cliente,
              hint: 'Elige',
              errorText: faltas['cliente'],
              items: [
                for (final c in widget.clientes)
                  RisegSelectItem(value: c.id, label: c.nombre),
              ],
              onChanged: (v) {
                _cliente = v;
                _cargar();
              },
            ),
            _fecha('Del', _inicio, null, (d) {
              _inicio = d;
              _cargar();
            }),
            _fecha('Al', _fin, faltas['fin'], (d) {
              _fin = d;
              _cargar();
            }),
          ]),
          _losServicios(faltas['servicios']),
          EnFila([
            if (_elegidos.length > 1)
              RisegSelect<bool?>(
                key: const Key('a-mano-juntos'),
                label: '¿Cómo salen?',
                value: _juntos,
                hint: 'Elige',
                errorText: faltas['juntos'],
                items: [
                  RisegSelectItem(
                    value: true,
                    label: _documentoElegido == DocumentoDeCobro.recibo
                        ? 'Juntos en un recibo'
                        : 'Juntos en una factura',
                  ),
                  const RisegSelectItem(value: false, label: 'Uno por servicio'),
                ],
                onChanged: (v) {
                  setState(() => _juntos = v);
                  _calcular();
                },
              ),
            _fecha(
              'Se emite',
              _seEmite,
              faltas['seEmite'],
              (d) => setState(() => _seEmite = d),
            ),
            _fecha(
              'Se espera el pago',
              _sePaga,
              faltas['sePaga'],
              (d) => setState(() => _sePaga = d),
            ),
          ]),
        ],
      ),
      botones: [
        RisegButton(
          label: 'Cancelar',
          variant: RisegButtonVariant.ghost,
          onPressed: _creando ? null : _cancelar,
        ),
        RisegButton(
          key: const Key('a-mano-crear'),
          label: _elegidos.length > 1 && _juntos == false
              ? 'Crear ${_elegidos.length} documentos'
              : 'Crear documento',
          loading: _creando,
          onPressed: _crear,
        ),
      ],
    );
  }

  DocumentoDeCobro? get _documentoElegido => _servicios
      ?.where((s) => _elegidos.contains(s.id))
      .firstOrNull
      ?.documento;

  Widget _fecha(
    String etiqueta,
    DiaDeNegocio? valor,
    String? error,
    ValueChanged<DiaDeNegocio> alCambiar,
  ) => RisegDateField(
    key: Key('a-mano-$etiqueta'),
    label: etiqueta,
    value: valor?.comoFechaLocal,
    errorText: error,
    onChanged: (v) => alCambiar(DiaDeNegocio.deFechaLocal(v)),
  );

  Widget _total() {
    final colors = context.colors;
    final documentos = _saldria;
    final totales = [for (final d in documentos ?? const <DocumentoPorCrear>[]) d.cuenta];
    final monedas = {for (final t in totales) t.moneda};
    // CON MONEDAS DISTINTAS O SIN TOTAL EN ALGUNO, sumarlos diría un número falso.
    final sumable = monedas.length == 1 && totales.every((t) => t.totalMenores != null);

    return Text.rich(
      key: const Key('a-mano-total'),
      TextSpan(
        children: [
          const TextSpan(text: 'Total esperado con IVA: '),
          TextSpan(
            text: sumable
                ? importeEnPantalla(
                    totales.fold<int>(0, (suma, t) => suma + t.totalMenores!),
                    monedas.single,
                  )
                : '—',
            style: AppTypography.bodyStrong.copyWith(color: colors.textPrimary),
          ),
        ],
      ),
      style: AppTypography.body.copyWith(color: colors.textMuted),
    );
  }

  Widget _losServicios(String? error) {
    final colors = context.colors;
    final servicios = _servicios;
    final nota = AppTypography.body.copyWith(color: colors.textMuted);

    return RisegTarjeta(
      titulo: '¿Qué servicios lleva?',
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_fallo case final f?) ...[
            Text(
              MensajesHumanos.deMutacion(f),
              style: AppTypography.body.copyWith(color: colors.error),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: _cargar, child: const Text('Intentar de nuevo')),
            ),
          ] else if (_cliente == null)
            Text('Elige primero el cliente.', style: nota)
          else if (servicios == null)
            Text(_alReves ? 'Revisa las fechas.' : 'Leyendo…', style: nota)
          else if (servicios.isEmpty)
            Text('Este cliente no tiene servicios en esos días.', style: nota)
          else
            for (final (i, s) in servicios.indexed) ...[
              if (i > 0) const Divider(height: AppSpacing.md),
              _servicio(s, servicios),
            ],
          if (error != null)
            Text(error, style: AppTypography.caption.copyWith(color: colors.error)),
        ],
      ),
    );
  }

  Widget _servicio(ServicioParaElegir s, List<ServicioParaElegir> todos) {
    final colors = context.colors;
    final elegido = _elegidos.contains(s.id);
    final primero = todos.where((o) => _elegidos.contains(o.id)).firstOrNull;

    // «UNO POR SERVICIO» NO JUNTA NADA: ahí cada quien puede ser distinto.
    final choca = elegido || primero == null || _juntos == false
        ? null
        : s.porQueNoVaCon(primero);
    final motivo = s.porQueNo ?? choca;
    final apagado = motivo != null;
    final tinta = apagado ? colors.textDisabled : colors.textPrimary;

    return InkWell(
      key: Key('a-mano-servicio-${s.id}'),
      onTap: apagado || _creando ? null : () => _elegir(s, !elegido),
      child: Row(
        children: [
          Checkbox(
            value: elegido,
            activeColor: colors.accent,
            onChanged: apagado || _creando ? null : (v) => _elegir(s, v ?? false),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: s.nombre, style: AppTypography.bodyStrong),
                      if (s.documento case final d?) TextSpan(text: ' · ${d.corto.toLowerCase()}'),
                      if (s.razonSocial case final r?) TextSpan(text: ' · ${r.nombre}'),
                    ],
                  ),
                  style: AppTypography.body.copyWith(color: tinta),
                ),
                if (motivo != null)
                  Text(
                    motivo,
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                  ),
              ],
            ),
          ),
          if (s.cuenta case final c?)
            Text(
              importeEnPantalla(c.totalMenores, c.moneda),
              style: AppTypography.bodyStrong.copyWith(
                color: tinta,
                fontFeatures: AppTypography.dataFeatures,
              ),
            ),
        ],
      ),
    );
  }
}

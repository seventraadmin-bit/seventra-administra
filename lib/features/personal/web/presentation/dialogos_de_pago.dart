/// **NÓMINA 8C** — pagar una nómina cerrada:
///
///  · **Pagar uno por uno** (p8d-2): cada persona con su banco y su cuenta COMPLETA para copiar,
///    y «Ya le pagué», que registra ese pago al momento. Lo pagado baja con su hora y «Deshacer».
///    Decisión del dueño (18-dic-2026): «cuando yo vaya pagando quiero ir marcando a quien ya se
///    le pagó y seguir con el próximo para evitar pagarle a gente que ya no está».
///  · **Varios de una vez** y **pagar una parte** (p8d-3).
///  · **Un pago** (p8d-4): a quién cubrió, su comprobante, corregirlo y cancelarlo.
///
/// Pagar pide `nomina.registrar_pago`; corregir, `nomina.corregir_pago`; cancelar,
/// `nomina.cancelar_pago`. Cada pago sale de UNA cuenta y es UN egreso en Finanzas.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/archivos/abrir_archivo.dart';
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
import '../../../comercial/web/presentation/caja_de_aviso.dart';
import '../../../finanzas/web/modelos/finanzas.dart';
import '../../../finanzas/web/modelos/pago.dart';
import '../../../finanzas/web/presentation/cuadro_que_guarda.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../datos/nomina_repositorio_http.dart';
import '../datos/personal_repositorio_http.dart';
import '../modelos/nomina.dart';
import '../modelos/pagos_de_nomina.dart';
import 'dialogos_de_nomina.dart';
import 'dialogos_del_expediente.dart';
import 'piezas_de_personal.dart';

/// Con qué se paga y, para capturar los datos bancarios desde aquí, el repositorio de Personal
/// (nulo sin `personal.sensitive.manage`).
typedef DondePagar = ({
  NominaRepositorioHttp repositorio,
  String empresaId,
  GuardiaDeSalida guardia,
  PersonalRepositorioHttp? personal,
  SelectorDeArchivo elegir,
  AbridorDeArchivo abrir,
});

typedef PermisosDePago = ({bool registrar, bool corregir, bool cancelar});

String _dinero(int menores, String moneda) => importeEnPantalla(menores, moneda);

/// Para pegar en el banco: sin signo ni comas, «2790.00».
String _paraPegar(int menores) => '${menores ~/ 100}.${(menores % 100).toString().padLeft(2, '0')}';

String _hora(DateTime d) => '${d.hour}:${d.minute.toString().padLeft(2, '0')}';

/// Una tarjeta (16 números) va de cuatro en cuatro; una cuenta, junta.
bool _esTarjeta(String numero) => numero.length == 16;

String _agrupado(String numero) => _esTarjeta(numero)
    ? [for (var i = 0; i < numero.length; i += 4) numero.substring(i, i + 4)].join(' ')
    : numero;

Future<void> _copiar(BuildContext context, String texto, String que) async {
  await Clipboard.setData(ClipboardData(text: texto));
  if (context.mounted) RisegFeedback.showSuccess(context, 'Se copió $que.');
}

/// Las cuentas de donde puede salir: con cuánto les queda.
List<RisegSelectItem<String>> _cuentas(List<CuentaFinanciera> cuentas, int Function(CuentaFinanciera) quedan) => [
  for (final c in cuentas)
    if (c.id case final id?)
      RisegSelectItem(
        value: id,
        label: '${c.etiqueta}${c.esCaja ? '' : ' •••• ${c.ultimosCuatro}'} · le quedan ${_dinero(quedan(c), c.moneda)}',
      ),
];

Widget _formas(String llave, FormaDePagoDeNomina elegida, ValueChanged<FormaDePagoDeNomina> alElegir) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  spacing: AppSpacing.xs,
  children: [
    const Text('Cómo se paga', style: AppTypography.caption),
    Segmentos(
      children: [
        for (final f in FormaDePagoDeNomina.values)
          Segmento(
            key: Key('$llave-forma-${f.codigo}'),
            texto: f.nombre,
            marcado: f == elegida,
            alPulsar: () => alElegir(f),
          ),
      ],
    ),
  ],
);

// ===========================================================================
// Pagar uno por uno (p8d-2)
// ===========================================================================

/// Devuelve `true` si se registró o se deshizo algún pago.
Future<bool?> mostrarPagarUnoPorUno(
  BuildContext context, {
  required DondePagar donde,
  required DetalleDeNomina nomina,
  required PagosDeNomina pagos,
  required PermisosDePago permisos,
}) => mostrarCuadro(context, _UnoPorUno(donde: donde, nomina: nomina, pagos: pagos, permisos: permisos));

class _UnoPorUno extends StatefulWidget {
  const _UnoPorUno({required this.donde, required this.nomina, required this.pagos, required this.permisos});

  final DondePagar donde;
  final DetalleDeNomina nomina;
  final PagosDeNomina pagos;
  final PermisosDePago permisos;

  @override
  State<_UnoPorUno> createState() => _UnoPorUnoState();
}

class _UnoPorUnoState extends State<_UnoPorUno> {
  late DetalleDeNomina _n = widget.nomina;
  late PagosDeNomina _pagos = widget.pagos;
  ParaPagar? _para;
  Failure? _fallo;

  DiaDeNegocio? _fecha;
  FormaDePagoDeNomina _forma = FormaDePagoDeNomina.transferencia;
  String? _cuentaId;
  final _referencia = TextEditingController();

  /// Lo que salió de cada cuenta mientras esta ventana estuvo abierta.
  final _salio = <String, int>{};

  /// A quién se le está registrando el pago ahora mismo.
  String? _pagando;
  String? _rechazo;
  bool _cambio = false;

  DondePagar get _d => widget.donde;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  @override
  void dispose() {
    _referencia.dispose();
    super.dispose();
  }

  Future<void> _leer() async {
    final r = await _d.repositorio.paraPagar(_d.empresaId, _n.id);
    if (!mounted) return;

    switch (r) {
      case Ok(:final value):
        setState(() {
          // Al volver a leer (tras capturar datos bancarios) se toman las personas nuevas, pero se
          // conservan los saldos con que abrió la ventana: lo que ya salió se lleva aparte, en _salio.
          final antes = _para;
          _para = antes == null ? value : ParaPagar(hoy: value.hoy, personas: value.personas, cuentas: antes.cuentas);
          _fecha ??= value.hoy;
          _cuentaId ??= (value.cuentas.where((c) => !c.esCaja && c.id != null).firstOrNull ??
                  value.cuentas.where((c) => c.id != null).firstOrNull)
              ?.id;
        });
      case Err(:final failure):
        setState(() => _fallo = failure);
    }
  }

  /// La nómina y sus pagos como quedaron: la versión cambia con cada pago.
  Future<void> _refrescar() async {
    final (n, p) = (
      await _d.repositorio.detalle(_d.empresaId, _n.id),
      await _d.repositorio.pagos(_d.empresaId, _n.id),
    );
    if (!mounted) return;

    setState(() {
      if (n case Ok(:final value)) _n = value;
      if (p case Ok(:final value)) _pagos = value;
    });
  }

  CuentaFinanciera? get _cuenta => _para?.cuentas.where((c) => c.id == _cuentaId).firstOrNull;

  int _quedan(CuentaFinanciera c) => c.saldoMenores - (_salio[c.id] ?? 0);

  Future<void> _yaLePague(RenglonDeNomina r, PersonaParaPagar? p) async {
    final cuenta = _cuenta;
    final fecha = _fecha;

    if (cuenta == null || fecha == null) {
      return setState(() => _rechazo = 'Elige de qué cuenta sale el dinero y la fecha del pago.');
    }

    if (p?.bajaEl case final baja?) {
      final sigue = await RisegDialog.showConfirmation(
        context: context,
        title: '${r.nombre} ya no está',
        message: 'Se dio de baja el ${diaDePagoCorto(baja)}. Lo que trabajó se le debe: '
            '¿confirmas que ya le pagaste ${_dinero(r.porPagarMenores, _n.moneda)}?',
        confirmLabel: 'Sí, ya le pagué',
        cancelLabel: 'Volver',
      );
      if (sigue != true || !mounted) return;
    }

    setState(() {
      _pagando = r.empleadoId;
      _rechazo = null;
    });

    final hecho = await _d.repositorio.pagar(
      _d.empresaId,
      _n.id,
      version: _n.version,
      pagadoEl: fecha,
      forma: _forma,
      cuentaId: cuenta.id!,
      personas: {r.empleadoId: null},
      referencia: _referencia.text,
    );
    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        _salio[cuenta.id!] = (_salio[cuenta.id!] ?? 0) + value.importeMenores;
        _cambio = true;
      case Err(:final failure):
        _rechazo = MensajesHumanos.deMutacion(failure);
    }

    await _refrescar();
    if (mounted) setState(() => _pagando = null);
  }

  Future<void> _deshacer(PagoDeNomina pago) async {
    final varios = pago.personas.length > 1;
    final si = await RisegDialog.showConfirmation(
      context: context,
      title: 'Deshacer ${pago.folio}',
      message: varios
          ? 'Ese pago cubrió a ${pago.personas.length} personas (${pago.aQuien}): se deshace para todas. '
                'El dinero vuelve a ${pago.cuenta} y su egreso ${pago.egreso} queda cancelado.'
          : 'El dinero vuelve a ${pago.cuenta} y su egreso ${pago.egreso} queda cancelado. Nada se borra.',
      confirmLabel: 'Deshacer el pago',
      cancelLabel: 'Volver',
      destructive: true,
    );
    if (si != true || !mounted) return;

    final hecho = await _d.repositorio.cancelarPago(
      _d.empresaId,
      _n.id,
      pago,
      motivo: 'Se deshizo al pagar uno por uno: se marcó por error.',
    );
    if (!mounted) return;

    switch (hecho) {
      case Ok():
        if (pago.cuentaId case final id?) _salio[id] = (_salio[id] ?? 0) - pago.importeMenores;
        _cambio = true;
        _rechazo = null;
      case Err(:final failure):
        _rechazo = MensajesHumanos.deMutacion(failure);
    }

    await _refrescar();
  }

  Future<void> _capturarSusDatos(RenglonDeNomina r) async {
    final personal = _d.personal;
    if (personal == null) return;

    final guardo = await mostrarBanco(
      context,
      donde: (
        repositorio: personal,
        empresaId: _d.empresaId,
        guardia: _d.guardia,
        empleadoId: r.empleadoId,
        personaId: '',
        nombre: r.nombre,
        rotulo: 'No. ${r.numero}',
      ),
    );
    if (guardo != true || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se guardaron los datos bancarios de ${r.nombre} en su expediente.');
    await Future.wait([_leer(), _refrescar()]);
  }

  Future<void> _unaParte(RenglonDeNomina r) async {
    final para = _para;
    if (para == null) return;

    final hecho = await mostrarPagarUnaParte(
      context,
      donde: _d,
      nomina: _n,
      renglon: r,
      cuentas: para.cuentas,
      quedan: _quedan,
      fecha: _fecha ?? para.hoy,
      forma: _forma,
      cuentaId: _cuentaId,
      sinBanco: !(para.personas[r.empleadoId]?.tieneBanco ?? false),
    );
    if (hecho == null || !mounted) return;

    if (hecho.cuentaId case final id?) _salio[id] = (_salio[id] ?? 0) + hecho.importeMenores;
    _cambio = true;
    await _refrescar();
  }

  Future<void> _varios() async {
    final para = _para;
    if (para == null) return;

    final hecho = await mostrarPagarVarios(
      context,
      donde: _d,
      nomina: _n,
      para: para,
      quedan: _quedan,
      fecha: _fecha ?? para.hoy,
      forma: _forma,
      cuentaId: _cuentaId,
    );
    if (hecho == null || !mounted) return;

    if (hecho.cuentaId case final id?) _salio[id] = (_salio[id] ?? 0) + hecho.importeMenores;
    _cambio = true;
    await _refrescar();
  }

  @override
  Widget build(BuildContext context) {
    final n = _n;
    final cuenta = _cuenta;
    final pendientes = [for (final r in n.renglones) if (!r.pagado) r];
    final pagados = [for (final r in n.renglones) if (r.pagado) r];
    final avance = n.totalMenores <= 0 ? 0.0 : (n.pagadoMenores / n.totalMenores).clamp(0.0, 1.0);

    return CuadroDeDosLados(
      altoMinimo: 620,
      aviso: _rechazo,
      alAzul: [
        const IconoClaro(Icons.payments_outlined),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('PAGAR UNO POR UNO'),
        Text('${n.folio} · ${n.calendario}', style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro(periodoDeNominaEnPalabras(n.frecuencia, n.inicio, n.fin)),
        const SizedBox(height: AppSpacing.lg),
        Vidrio(
          'Ya pagados',
          key: const Key('uno-por-uno-avance'),
          valor: '${n.personasPagadas} de ${n.renglones.length}',
          nota: '${_dinero(n.pagadoMenores, n.moneda)} de ${_dinero(n.totalMenores, n.moneda)}',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: AppRadius.fullRadius,
          child: LinearProgressIndicator(
            value: avance,
            minHeight: 8,
            color: const Color(0xFF3CC56E),
            backgroundColor: Colors.white.withValues(alpha: 0.2),
          ),
        ),
        if (cuenta != null) ...[
          const SizedBox(height: AppSpacing.md),
          _Claro('${cuenta.nombre} · había', _dinero(cuenta.saldoMenores, cuenta.moneda)),
          _Claro('Ya salió', '– ${_dinero(_salio[cuenta.id] ?? 0, cuenta.moneda)}'),
          _Claro('Le queda', _dinero(_quedan(cuenta), cuenta.moneda), key: const Key('uno-por-uno-le-queda')),
        ],
        const SizedBox(height: AppSpacing.lg),
        const TextoClaro(
          'Cada «Ya le pagué» registra ese pago al momento: su egreso en Finanzas, con esta cuenta y esta '
          'fecha. Si cierras la ventana, lo pagado ya quedó y al volver sigues con el siguiente.',
        ),
        const SizedBox(height: AppSpacing.sm),
        const TextoClaro(
          'El nombre y la cuenta salen juntos del expediente de cada persona: no se copian a mano.',
        ),
      ],
      titulo: '¿A quién le pagas?',
      cuerpo: [
        if (_fallo case final f?)
          CajaDeAviso(key: const Key('uno-por-uno-fallo'), mensaje: MensajesHumanos.deEmpresa(f))
        else if (_para == null)
          const LinearProgressIndicator()
        else ...[
          EnFila([
            CampoDeFecha(
              key: const Key('uno-por-uno-fecha'),
              etiqueta: 'Fecha del pago',
              dia: _fecha,
              alElegir: (d) => setState(() => _fecha = d),
            ),
            RisegTextField(
              key: const Key('uno-por-uno-referencia'),
              label: 'Referencia (opcional)',
              controller: _referencia,
              inputFormatters: [LengthLimitingTextInputFormatter(120)],
            ),
          ]),
          _formas('uno-por-uno', _forma, (f) => setState(() => _forma = f)),
          RisegSelect<String>(
            key: const Key('uno-por-uno-cuenta'),
            label: 'Sale de la cuenta *',
            value: _cuentaId,
            items: _cuentas(_para!.cuentas, _quedan),
            onChanged: (v) => setState(() => _cuentaId = v),
          ),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: AppRadius.mdRadius,
              border: Border.all(color: context.colors.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sm,
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('Personas · lo que falta primero', style: AppTypography.bodyStrong)),
                    if (pendientes.length > 1)
                      TextButton(
                        key: const Key('uno-por-uno-varios'),
                        onPressed: _pagando == null ? _varios : null,
                        child: const Text('Varios de una vez'),
                      ),
                  ],
                ),
                if (pendientes.isEmpty)
                  const CajaDeAviso(
                    key: Key('uno-por-uno-todos'),
                    tono: TonoDeAviso.info,
                    mensaje: 'A todos se les pagó lo que les toca: la nómina quedó pagada.',
                  ),
                for (final r in pendientes) _pendiente(r, _para!.personas[r.empleadoId]),
                for (final r in pagados) _pagado(r),
              ],
            ),
          ),
        ],
      ],
      botones: [
        RisegButton(
          key: const Key('uno-por-uno-terminar'),
          label: 'Terminar por ahora',
          onPressed: _pagando == null ? () => Navigator.of(context).pop(_cambio) : null,
        ),
      ],
    );
  }

  Widget _pendiente(RenglonDeNomina r, PersonaParaPagar? p) {
    final colors = context.colors;
    final tieneBanco = p?.tieneBanco ?? false;
    final sePuede = _pagando == null && _cuenta != null && (tieneBanco || _forma != FormaDePagoDeNomina.transferencia);
    final cambiada = switch (p?.cuentaCambiadaEl) {
      final c? when DateTime.now().difference(c).inDays < 7 => c,
      _ => null,
    };
    final importe = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _dinero(r.porPagarMenores, _n.moneda),
          style: AppTypography.heading3.copyWith(fontFeatures: AppTypography.dataFeatures),
        ),
        _BotonDeCopiar(
          llave: 'uno-por-uno-${r.numero}-copiar-importe',
          alPulsar: () => _copiar(context, _paraPegar(r.porPagarMenores), 'el importe'),
        ),
      ],
    );
    final boton = RisegButton(
      key: Key('uno-por-uno-${r.numero}-pagado'),
      label: 'Ya le pagué',
      icon: Icons.check,
      loading: _pagando == r.empleadoId,
      onPressed: sePuede ? () => _yaLePague(r, p) : null,
    );
    final parte = widget.permisos.registrar
        ? TextButton(
            key: Key('uno-por-uno-${r.numero}-parte'),
            onPressed: _pagando == null ? () => _unaParte(r) : null,
            child: const Text('Pagar una parte'),
          )
        : null;
    final deBaja = switch (p?.bajaEl) {
      final baja? => _Franja(
        llave: 'uno-por-uno-${r.numero}-baja',
        icono: Icons.person_off_outlined,
        texto: 'Ya no está: baja el ${diaDePagoCorto(baja)}. Lo que trabajó se le debe; al darle '
            '«Ya le pagué» te pide confirmarlo.',
        fondo: colors.errorBg,
        tinta: colors.error,
      ),
      _ => null,
    };

    if (!tieneBanco) {
      return Container(
        key: Key('uno-por-uno-${r.numero}'),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: colors.warningBg,
          borderRadius: AppRadius.mdRadius,
          border: Border.all(color: colors.warning.withValues(alpha: 0.6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            _Quien(r: r, debajo: 'Sin datos bancarios: por transferencia no se puede', tono: colors.warning),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              children: [
                importe,
                if (_d.personal != null)
                  TextButton.icon(
                    key: Key('uno-por-uno-${r.numero}-capturar'),
                    onPressed: () => _capturarSusDatos(r),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Capturar sus datos'),
                  ),
                if (_forma != FormaDePagoDeNomina.transferencia) ...[if (parte case final b?) b, boton],
              ],
            ),
          ],
        ),
            if (deBaja case final f?) f,
          ],
        ),
      );
    }

    final numero = p!.cuenta;

    return Container(
      key: Key('uno-por-uno-${r.numero}'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadius.mdRadius,
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Row(
            children: [
              Expanded(child: _Quien(r: r, debajo: r.pagadoMenores > 0 ? 'Ya se le pagó una parte' : null)),
              importe,
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  _Dato(
                    'Banco',
                    numero != null && _esTarjeta(numero) ? '${p.banco} · tarjeta' : p.banco!,
                  ),
                  if (numero != null)
                    _Dato(
                      _esTarjeta(numero) ? 'Tarjeta' : 'Cuenta',
                      _agrupado(numero),
                      llave: 'uno-por-uno-${r.numero}-cuenta',
                      alCopiar: () => _copiar(context, numero, 'la cuenta de ${r.nombre}'),
                    ),
                  if (p.clabe case final clabe?)
                    _Dato(
                      'CLABE',
                      clabe,
                      llave: 'uno-por-uno-${r.numero}-clabe',
                      alCopiar: () => _copiar(context, clabe, 'la CLABE de ${r.nombre}'),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.sm,
                children: [
                  if (parte case final b?) b,
                  boton,
                ],
              ),
            ],
          ),
          if (cambiada != null)
            _Franja(
              llave: 'uno-por-uno-${r.numero}-cambiada',
              icono: Icons.warning_amber_rounded,
              texto: 'Su cuenta se cambió el ${fechaYHora(cambiada)}. Confírmala con la persona antes de transferir.',
              fondo: colors.warningBg,
              tinta: colors.warning,
            ),
          if (deBaja case final f?) f,
        ],
      ),
    );
  }

  Widget _pagado(RenglonDeNomina r) {
    final colors = context.colors;
    final pago = _pagos.ultimoDe(r.empleadoId);
    final hoy = _para?.hoy;
    final cuando = switch (pago) {
      null => 'Pagado',
      final p when p.pagadoEl == hoy && p.creadoEl != null => 'Pagado hoy a las ${_hora(p.creadoEl!)}',
      final p => 'Pagado el ${diaDePagoCorto(p.pagadoEl)}',
    };

    return Container(
      key: Key('uno-por-uno-${r.numero}-listo'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(color: colors.successBg, borderRadius: AppRadius.mdRadius),
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          Icon(Icons.check_circle, color: colors.success),
          InicialesRedondas(id: r.empleadoId, nombre: r.nombre, lado: 32),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.nombre,
                  style: AppTypography.body.copyWith(
                    decoration: TextDecoration.lineThrough,
                    color: colors.textMuted,
                  ),
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      [cuando, if (pago != null) pago.folio].join(' · '),
                      style: AppTypography.caption.copyWith(color: colors.success),
                    ),
                    if (pago != null && widget.permisos.cancelar)
                      TextButton(
                        key: Key('uno-por-uno-${r.numero}-deshacer'),
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: _pagando == null ? () => _deshacer(pago) : null,
                        child: const Text('Deshacer'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Text(
            _dinero(r.totalMenores, _n.moneda),
            style: AppTypography.bodyStrong.copyWith(
              color: colors.textMuted,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Varios de una vez
// ===========================================================================

Future<PagoDeNomina?> mostrarPagarVarios(
  BuildContext context, {
  required DondePagar donde,
  required DetalleDeNomina nomina,
  required ParaPagar para,
  required int Function(CuentaFinanciera) quedan,
  required DiaDeNegocio fecha,
  required FormaDePagoDeNomina forma,
  required String? cuentaId,
}) => mostrarCuadro(
  context,
  _Varios(
    donde: donde,
    nomina: nomina,
    para: para,
    quedan: quedan,
    fecha: fecha,
    forma: forma,
    cuentaId: cuentaId,
  ),
);

class _Varios extends StatefulWidget {
  const _Varios({
    required this.donde,
    required this.nomina,
    required this.para,
    required this.quedan,
    required this.fecha,
    required this.forma,
    required this.cuentaId,
  });

  final DondePagar donde;
  final DetalleDeNomina nomina;
  final ParaPagar para;
  final int Function(CuentaFinanciera) quedan;
  final DiaDeNegocio fecha;
  final FormaDePagoDeNomina forma;
  final String? cuentaId;

  @override
  State<_Varios> createState() => _VariosState();
}

class _VariosState extends State<_Varios> with DeclaraSuTrabajoSinGuardar<_Varios>, CuadroQueGuarda<_Varios> {
  late DiaDeNegocio _fecha = widget.fecha;
  late FormaDePagoDeNomina _forma = widget.forma;
  late String? _cuentaId = widget.cuentaId;
  final _referencia = TextEditingController();
  final _notas = TextEditingController();
  final Set<String> _marcados = {};

  DetalleDeNomina get _n => widget.nomina;

  @override
  void dispose() {
    _referencia.dispose();
    _notas.dispose();
    super.dispose();
  }

  bool _sinBanco(RenglonDeNomina r) => !(widget.para.personas[r.empleadoId]?.tieneBanco ?? false);

  bool _sePuedeMarcar(RenglonDeNomina r) => !_sinBanco(r) || _forma != FormaDePagoDeNomina.transferencia;

  List<RenglonDeNomina> get _elegidos => [
    for (final r in _n.renglones)
      if (_marcados.contains(r.empleadoId) && _sePuedeMarcar(r)) r,
  ];

  int get _total => _elegidos.fold(0, (s, r) => s + r.porPagarMenores);

  CuentaFinanciera? get _cuenta => widget.para.cuentas.where((c) => c.id == _cuentaId).firstOrNull;

  String? get _noAlcanza => switch (_cuenta) {
    final c? when widget.quedan(c) < _total =>
      '${c.nombre} tiene ${_dinero(widget.quedan(c), c.moneda)} y necesitas ${_dinero(_total, c.moneda)}: '
          'faltan ${_dinero(_total - widget.quedan(c), c.moneda)}. Elige otra cuenta o quita a alguien.',
    _ => null,
  };

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _marcados.isNotEmpty;

  @override
  String get queSePierde => 'el pago a varias personas';

  @override
  String get llave => 'varios';

  @override
  bool get listo => _elegidos.isNotEmpty && _cuenta != null && _noAlcanza == null;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final hecho = await d.repositorio.pagar(
      d.empresaId,
      _n.id,
      version: _n.version,
      pagadoEl: _fecha,
      forma: _forma,
      cuentaId: _cuentaId!,
      personas: {for (final r in _elegidos) r.empleadoId: null},
      referencia: _referencia.text,
      notas: _notas.text,
    );
    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final pendientes = [for (final r in _n.renglones) if (!r.pagado) r];

    return cuadroDeDosLados(
      alAzul: [
        const IconoClaro(Icons.groups_outlined),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('VARIOS DE UNA VEZ'),
        Text('${_n.folio} · ${_n.calendario}', style: AppTypography.heading2.copyWith(color: Colors.white)),
        const SizedBox(height: AppSpacing.lg),
        Vidrio(
          'Este pago',
          key: const Key('varios-total'),
          valor: _dinero(_total, _n.moneda),
          nota: _elegidos.length == 1 ? 'a 1 persona' : 'a ${_elegidos.length} personas',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.lg),
        const TextoClaro(
          'Un solo pago de una cuenta y un solo egreso en Finanzas. A cada quien se le paga todo lo que le '
          'falta; para pagar una parte, hazlo uno por uno.',
        ),
      ],
      titulo: '¿A quiénes les pagas?',
      boton: 'Registrar pago de ${_dinero(_total, _n.moneda)}',
      sePuede: !guardando && _elegidos.isNotEmpty,
      cuerpo: [
        CampoDeFecha(
          key: const Key('varios-fecha'),
          etiqueta: 'Fecha del pago',
          dia: _fecha,
          alElegir: (d) => setState(() => _fecha = d),
        ),
        _formas('varios', _forma, (f) => setState(() => _forma = f)),
        RisegSelect<String>(
          key: const Key('varios-cuenta'),
          label: 'Sale de la cuenta *',
          value: _cuentaId,
          errorText: _noAlcanza ?? (conFaltas && _cuenta == null ? 'Elige de qué cuenta sale el dinero.' : null),
          items: _cuentas(widget.para.cuentas, widget.quedan),
          onChanged: (v) => setState(() => _cuentaId = v),
        ),
        EnFila([
          RisegTextField(
            key: const Key('varios-referencia'),
            label: 'Referencia (opcional)',
            controller: _referencia,
            inputFormatters: [LengthLimitingTextInputFormatter(120)],
          ),
          RisegTextField(
            key: const Key('varios-notas'),
            label: 'Nota (opcional)',
            controller: _notas,
            inputFormatters: [LengthLimitingTextInputFormatter(1000)],
          ),
        ]),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: AppRadius.mdRadius,
            border: Border.all(color: colors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Personas', style: AppTypography.bodyStrong)),
                  TextButton(
                    key: const Key('varios-todos'),
                    onPressed: () => setState(() {
                      _marcados
                        ..clear()
                        ..addAll([for (final r in pendientes) if (_sePuedeMarcar(r)) r.empleadoId]);
                    }),
                    child: const Text('Marcar a todos'),
                  ),
                ],
              ),
              for (final r in pendientes)
                Row(
                  spacing: AppSpacing.md,
                  children: [
                    Expanded(
                      child: RisegCheckbox(
                        key: Key('varios-${r.numero}'),
                        label: '${r.nombre} · No. ${r.numero}',
                        value: _marcados.contains(r.empleadoId) && _sePuedeMarcar(r),
                        enabled: _sePuedeMarcar(r),
                        nota: _sePuedeMarcar(r)
                            ? r.cuentaEnPantalla
                            : 'Sin datos bancarios: sólo en efectivo',
                        onChanged: (v) => setState(() {
                          if (v) {
                            _marcados.add(r.empleadoId);
                          } else {
                            _marcados.remove(r.empleadoId);
                          }
                        }),
                      ),
                    ),
                    Text(
                      _dinero(r.porPagarMenores, _n.moneda),
                      style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                    ),
                  ],
                ),
              if (conFaltas && _elegidos.isEmpty)
                Text('Elige al menos a una persona.', style: AppTypography.caption.copyWith(color: colors.error)),
            ],
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Pagar una parte (p8d-3)
// ===========================================================================

Future<PagoDeNomina?> mostrarPagarUnaParte(
  BuildContext context, {
  required DondePagar donde,
  required DetalleDeNomina nomina,
  required RenglonDeNomina renglon,
  required List<CuentaFinanciera> cuentas,
  required int Function(CuentaFinanciera) quedan,
  required DiaDeNegocio fecha,
  required FormaDePagoDeNomina forma,
  required String? cuentaId,
  required bool sinBanco,
}) => mostrarCuadro(
  context,
  _UnaParte(
    donde: donde,
    nomina: nomina,
    renglon: renglon,
    cuentas: cuentas,
    quedan: quedan,
    fecha: fecha,
    forma: sinBanco ? FormaDePagoDeNomina.efectivo : forma,
    cuentaId: cuentaId,
    sinBanco: sinBanco,
  ),
);

class _UnaParte extends StatefulWidget {
  const _UnaParte({
    required this.donde,
    required this.nomina,
    required this.renglon,
    required this.cuentas,
    required this.quedan,
    required this.fecha,
    required this.forma,
    required this.cuentaId,
    required this.sinBanco,
  });

  final DondePagar donde;
  final DetalleDeNomina nomina;
  final RenglonDeNomina renglon;
  final List<CuentaFinanciera> cuentas;
  final int Function(CuentaFinanciera) quedan;
  final DiaDeNegocio fecha;
  final FormaDePagoDeNomina forma;
  final String? cuentaId;
  final bool sinBanco;

  @override
  State<_UnaParte> createState() => _UnaParteState();
}

class _UnaParteState extends State<_UnaParte> with DeclaraSuTrabajoSinGuardar<_UnaParte>, CuadroQueGuarda<_UnaParte> {
  late DiaDeNegocio _fecha = widget.fecha;
  late FormaDePagoDeNomina _forma = widget.forma;
  late String? _cuentaId = widget.cuentaId;
  final _importe = TextEditingController();
  final _notas = TextEditingController();
  final _referencia = TextEditingController();

  RenglonDeNomina get _r => widget.renglon;
  String get _moneda => widget.nomina.moneda;

  @override
  void dispose() {
    _importe.dispose();
    _notas.dispose();
    _referencia.dispose();
    super.dispose();
  }

  int? get _hoy => menoresDeTexto(_importe.text);

  CuentaFinanciera? get _cuenta => widget.cuentas.where((c) => c.id == _cuentaId).firstOrNull;

  String? get _faltaDelImporte => switch (_hoy) {
    null when conFaltas || _importe.text.trim().isNotEmpty => 'Escribe cuánto le pagas hoy.',
    final h? when h <= 0 => 'Tiene que ser más que cero.',
    final h? when h > _r.porPagarMenores =>
      'Le faltan ${_dinero(_r.porPagarMenores, _moneda)}: no se le puede pagar más.',
    _ => null,
  };

  String? get _noAlcanza => switch ((_cuenta, _hoy)) {
    (final c?, final h?) when widget.quedan(c) < h =>
      '${c.nombre} tiene ${_dinero(widget.quedan(c), c.moneda)} y necesitas ${_dinero(h, c.moneda)}: '
          'faltan ${_dinero(h - widget.quedan(c), c.moneda)}. Elige otra cuenta o paga menos.',
    _ => null,
  };

  String? get _sinBancoNoSePuede => widget.sinBanco && _forma == FormaDePagoDeNomina.transferencia
      ? '${_r.nombre} no tiene datos bancarios: por transferencia no se puede.'
      : null;

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && (_importe.text.trim().isNotEmpty || _notas.text.trim().isNotEmpty);

  @override
  String get queSePierde => 'el pago de una parte a ${_r.nombre}';

  @override
  String get llave => 'una-parte';

  @override
  bool get listo =>
      _hoy != null && _faltaDelImporte == null && _cuenta != null && _noAlcanza == null && _sinBancoNoSePuede == null;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final hecho = await d.repositorio.pagar(
      d.empresaId,
      widget.nomina.id,
      version: widget.nomina.version,
      pagadoEl: _fecha,
      forma: _forma,
      cuentaId: _cuentaId!,
      personas: {_r.empleadoId: _hoy},
      referencia: _referencia.text,
      notas: _notas.text,
    );
    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hoy = _hoy ?? 0;
    final quedara = (_r.porPagarMenores - hoy).clamp(0, _r.porPagarMenores);

    return cuadroDeDosLados(
      alAzul: [
        Row(
          spacing: AppSpacing.md,
          children: [
            InicialesRedondas(id: _r.empleadoId, nombre: _r.nombre, lado: 56),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_r.nombre, style: AppTypography.heading2.copyWith(color: Colors.white)),
                  TextoClaro('No. ${_r.numero}'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('PAGAR UNA PARTE'),
        _Claro('Le toca', _dinero(_r.totalMenores, _moneda)),
        _Claro('Ya se le pagó', _dinero(_r.pagadoMenores, _moneda)),
        _Claro('Hoy', _dinero(hoy, _moneda)),
        const SizedBox(height: AppSpacing.md),
        Vidrio(
          'Le quedará pendiente',
          key: const Key('una-parte-pendiente'),
          valor: _dinero(quedara, _moneda),
          nota: 'Se le paga en otro pago, cuando decidas',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.md),
        const TextoClaro(
          'Nunca se le paga más de lo que le falta. Si después se corrige su renglón, no puede bajar de lo que '
          'ya se le pagó.',
        ),
      ],
      titulo: 'Pagar una parte',
      boton: 'Registrar pago de ${_dinero(hoy, _moneda)}',
      sePuede: !guardando,
      cuerpo: [
        EnFila([
          CampoDeImporte(
            key: const Key('una-parte-importe'),
            etiqueta: 'Importe de hoy *',
            campo: _importe,
            falta: _faltaDelImporte,
            alCambiar: () => setState(() {}),
          ),
          RisegTextField(
            key: const Key('una-parte-notas'),
            label: 'Nota (opcional)',
            controller: _notas,
            inputFormatters: [LengthLimitingTextInputFormatter(1000)],
            onChanged: (_) => setState(() {}),
          ),
        ]),
        CampoDeFecha(
          key: const Key('una-parte-fecha'),
          etiqueta: 'Fecha del pago',
          dia: _fecha,
          alElegir: (d) => setState(() => _fecha = d),
        ),
        _formas('una-parte', _forma, (f) => setState(() => _forma = f)),
        if (_sinBancoNoSePuede case final s?)
          Text(s, style: AppTypography.caption.copyWith(color: context.colors.error)),
        RisegSelect<String>(
          key: const Key('una-parte-cuenta'),
          label: 'Sale de la cuenta *',
          value: _cuentaId,
          errorText: _noAlcanza ?? (conFaltas && _cuenta == null ? 'Elige de qué cuenta sale el dinero.' : null),
          items: _cuentas(widget.cuentas, widget.quedan),
          onChanged: (v) => setState(() => _cuentaId = v),
        ),
        RisegTextField(
          key: const Key('una-parte-referencia'),
          label: 'Referencia (opcional)',
          controller: _referencia,
          inputFormatters: [LengthLimitingTextInputFormatter(120)],
        ),
        const TarjetaConIcono(
          icono: Icons.account_balance_outlined,
          titulo: 'Varias cuentas',
          subtitulo: 'Como en Finanzas',
          child: Text(
            'Cada pago sale de una cuenta y es un egreso. Si una cuenta no alcanza para todos, pagas a unos '
            'desde una cuenta y a los demás desde otra: son dos pagos, cada uno con su egreso.',
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// Un pago (p8d-4)
// ===========================================================================

/// Devuelve `true` si el pago cambió: se corrigió, se canceló o se le subió comprobante.
Future<bool?> mostrarPagoDeNomina(
  BuildContext context, {
  required DondePagar donde,
  required DetalleDeNomina nomina,
  required PagoDeNomina pago,
  required PermisosDePago permisos,
}) => mostrarCuadro(context, _UnPago(donde: donde, nomina: nomina, pago: pago, permisos: permisos));

class _UnPago extends StatefulWidget {
  const _UnPago({required this.donde, required this.nomina, required this.pago, required this.permisos});

  final DondePagar donde;
  final DetalleDeNomina nomina;
  final PagoDeNomina pago;
  final PermisosDePago permisos;

  @override
  State<_UnPago> createState() => _UnPagoState();
}

class _UnPagoState extends State<_UnPago> {
  late PagoDeNomina _pago = widget.pago;
  List<ComprobanteDePago>? _comprobantes;
  bool _cambio = false;
  bool _subiendo = false;
  String? _rechazo;

  DondePagar get _d => widget.donde;
  DetalleDeNomina get _n => widget.nomina;

  @override
  void initState() {
    super.initState();
    _leerComprobantes();
  }

  Future<void> _leerComprobantes() async {
    final r = await _d.repositorio.comprobantes(_d.empresaId, _n.id, _pago.id);
    if (!mounted) return;
    setState(() => _comprobantes = r.when(ok: (c) => c, failure: (_) => const []));
  }

  ComprobanteDePago? get _vigente => _comprobantes?.where((c) => c.vigente).firstOrNull;

  Future<void> _subir() async {
    final archivo = await _d.elegir(const ['pdf', 'jpg', 'jpeg', 'png']);
    if (archivo == null || !mounted) return;

    setState(() {
      _subiendo = true;
      _rechazo = null;
    });

    final r = await _d.repositorio.subirComprobante(
      _d.empresaId,
      _n.id,
      _pago.id,
      archivo,
      reemplaza: _vigente?.id,
    );
    if (!mounted) return;

    setState(() {
      _subiendo = false;
      switch (r) {
        case Ok(:final value):
          _comprobantes = value;
          _cambio = true;
        case Err(:final failure):
          _rechazo = MensajesHumanos.deMutacion(failure);
      }
    });
  }

  Future<void> _ver(ComprobanteDePago c) async {
    final r = await _d.repositorio.bajarComprobante(_d.empresaId, _n.id, _pago.id, c);
    if (!mounted) return;

    r.when(ok: _d.abrir, failure: (f) => setState(() => _rechazo = MensajesHumanos.deEmpresa(f)));
  }

  Future<void> _recibos() async {
    final r = await _d.repositorio.bajarRecibos(_d.empresaId, _n, pagoId: _pago.id);
    if (!mounted) return;

    r.when(ok: _d.abrir, failure: (f) => setState(() => _rechazo = MensajesHumanos.deEmpresa(f)));
  }

  Future<void> _corregir() async {
    final hecho = await mostrarCorregirPago(context, donde: _d, nomina: _n, pago: _pago);
    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se corrigió el pago ${hecho.folio}; su egreso cambió igual.');
    setState(() {
      _pago = hecho;
      _cambio = true;
    });
  }

  Future<void> _cancelar() async {
    final hecho = await mostrarCancelarPago(context, donde: _d, nomina: _n, pago: _pago);
    if (hecho == null || !mounted) return;

    RisegFeedback.showSuccess(context, 'Se canceló el pago ${hecho.folio}: el dinero volvió a ${hecho.cuenta}.');
    setState(() {
      _pago = hecho;
      _cambio = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final p = _pago;
    final vivo = !p.cancelado;
    final comprobantes = _comprobantes;

    return CuadroDeDosLados(
      altoMinimo: 560,
      aviso: _rechazo,
      alAzul: [
        const IconoClaro(Icons.receipt_long_outlined),
        const SizedBox(height: AppSpacing.lg),
        const RotuloClaro('PAGO DE NÓMINA'),
        Text(p.folio, style: AppTypography.heading2.copyWith(color: Colors.white)),
        TextoClaro('${_n.folio} · ${_n.calendario} · ${periodoDeNominaEnPalabras(_n.frecuencia, _n.inicio, _n.fin)}'),
        const SizedBox(height: AppSpacing.lg),
        Vidrio(
          'Importe',
          key: const Key('pago-importe'),
          valor: _dinero(p.importeMenores, p.moneda),
          nota: p.personas.length == 1 ? 'a 1 persona' : 'a ${p.personas.length} personas',
          grande: true,
        ),
        const SizedBox(height: AppSpacing.sm),
        _Claro('Fecha', diaDePagoCorto(p.pagadoEl)),
        _Claro('Cómo', p.forma.nombre),
        _Claro('Sale de', p.cuenta),
        if (p.referencia case final r?) _Claro('Referencia', r),
        _Claro('Egreso en Finanzas', p.egreso),
        const SizedBox(height: AppSpacing.md),
        TextoClaro(
          [
            'Registrado',
            if (p.creadoPor case final q?) 'por $q',
            if (p.creadoEl case final c?) '· ${fechaYHora(c)}',
          ].join(' '),
        ),
      ],
      titulo: 'Lo que cubre',
      cuerpo: [
        if (p.cancelado)
          CajaDeAviso(
            key: const Key('pago-cancelado'),
            mensaje: [
              'Se canceló',
              if (p.canceladoEl case final c?) ' el ${fechaCorta(c)}',
              if (p.canceladoPor case final q?) ' · $q',
              ': ${p.motivoDeCancelacion}',
            ].join(),
          ),
        _Bloque(
          llave: 'pago-personas',
          titulo: 'Personas',
          hijos: [
            for (final x in p.personas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(x.nombre, style: AppTypography.body),
                          Text(
                            [x.aCuenta ?? 'En efectivo', 'No. ${x.numero}'].join(' · '),
                            style: AppTypography.caption.copyWith(color: colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _dinero(x.importeMenores, p.moneda),
                      style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                    ),
                  ],
                ),
              ),
          ],
        ),
        _Bloque(
          llave: 'pago-comprobantes',
          titulo: 'Comprobante',
          hijos: [
            if (comprobantes == null)
              const LinearProgressIndicator()
            else if (comprobantes.isEmpty)
              Text('Todavía no tiene.', style: AppTypography.caption.copyWith(color: colors.textMuted)),
            for (final c in comprobantes ?? const <ComprobanteDePago>[])
              Row(
                children: [
                  Icon(Icons.attach_file, size: 18, color: colors.textMuted),
                  Expanded(
                    child: Text(
                      c.vigente ? c.nombre : '${c.nombre} · reemplazado',
                      style: c.vigente ? AppTypography.body : AppTypography.caption.copyWith(color: colors.textMuted),
                    ),
                  ),
                  TextButton(
                    key: Key('pago-comprobante-${c.id}'),
                    onPressed: () => _ver(c),
                    child: const Text('Ver'),
                  ),
                ],
              ),
            if (vivo &&
                comprobantes != null &&
                (_vigente == null ? widget.permisos.registrar : widget.permisos.corregir)) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: RisegButton(
                  key: const Key('pago-subir'),
                  label: _vigente == null ? 'Subir comprobante' : 'Reemplazar comprobante',
                  icon: Icons.upload_file_outlined,
                  variant: RisegButtonVariant.secondary,
                  loading: _subiendo,
                  onPressed: _subir,
                ),
              ),
              Text(
                'PDF o imagen. Al reemplazarlo, el anterior se conserva y se sigue pudiendo ver.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ],
        ),
        if (vivo && widget.permisos.corregir)
          _Bloque(
            llave: 'pago-corregir-bloque',
            titulo: 'Corregir',
            accion: TextButton.icon(
              key: const Key('pago-corregir'),
              onPressed: _corregir,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Corregir'),
            ),
            hijos: [
              Text(
                'La fecha, cómo se pagó, la cuenta, la referencia y la nota se corrigen con motivo, y el egreso '
                'cambia igual. El importe y las personas no: un pago equivocado se cancela y se registra otra vez.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
      ],
      botones: [
        if (vivo && widget.permisos.cancelar)
          RisegButton(
            key: const Key('pago-cancelar'),
            label: 'Cancelar pago',
            icon: Icons.cancel_outlined,
            variant: RisegButtonVariant.danger,
            onPressed: _cancelar,
          ),
        if (vivo)
          RisegButton(
            key: const Key('pago-recibos'),
            label: p.personas.length == 1 ? 'Su recibo' : 'Recibos de las ${p.personas.length}',
            icon: Icons.receipt_outlined,
            variant: RisegButtonVariant.ghost,
            onPressed: _recibos,
          ),
        RisegButton(
          key: const Key('pago-cerrar'),
          label: 'Cerrar',
          onPressed: () => Navigator.of(context).pop(_cambio),
        ),
      ],
    );
  }
}

// ===========================================================================
// Corregir y cancelar un pago
// ===========================================================================

Future<PagoDeNomina?> mostrarCorregirPago(
  BuildContext context, {
  required DondePagar donde,
  required DetalleDeNomina nomina,
  required PagoDeNomina pago,
}) => mostrarCuadro(context, _Corregir(donde: donde, nomina: nomina, pago: pago));

class _Corregir extends StatefulWidget {
  const _Corregir({required this.donde, required this.nomina, required this.pago});

  final DondePagar donde;
  final DetalleDeNomina nomina;
  final PagoDeNomina pago;

  @override
  State<_Corregir> createState() => _CorregirState();
}

class _CorregirState extends State<_Corregir> with DeclaraSuTrabajoSinGuardar<_Corregir>, CuadroQueGuarda<_Corregir> {
  PagoDeNomina get _p => widget.pago;

  late DiaDeNegocio _fecha = _p.pagadoEl;
  late FormaDePagoDeNomina _forma = _p.forma;
  late String? _cuentaId = _p.cuentaId;
  late final _referencia = TextEditingController(text: _p.referencia ?? '');
  late final _notas = TextEditingController(text: _p.notas ?? '');
  final _motivo = TextEditingController();

  /// De dónde puede salir. Sin permiso de registrar pagos sólo se ve la que tenía.
  List<CuentaFinanciera>? _cuentasPosibles;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final d = widget.donde;
    final r = await d.repositorio.paraPagar(d.empresaId, widget.nomina.id);
    if (!mounted) return;
    setState(() => _cuentasPosibles = r.when(ok: (p) => p.cuentas, failure: (_) => const []));
  }

  @override
  void dispose() {
    _referencia.dispose();
    _notas.dispose();
    _motivo.dispose();
    super.dispose();
  }

  List<RisegSelectItem<String>> get _items {
    final items = _cuentas(_cuentasPosibles ?? const [], (c) => c.saldoMenores);

    return [
      ...items,
      if (_p.cuentaId case final id? when !items.any((i) => i.value == id)) RisegSelectItem(value: id, label: _p.cuenta),
    ];
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar =>
      !yaQuedo &&
      (_motivo.text.trim().isNotEmpty ||
          _fecha != _p.pagadoEl ||
          _forma != _p.forma ||
          _cuentaId != _p.cuentaId ||
          _referencia.text.trim() != (_p.referencia ?? '') ||
          _notas.text.trim() != (_p.notas ?? ''));

  @override
  String get queSePierde => 'la corrección del pago ${_p.folio}';

  @override
  String get llave => 'corregir-pago';

  @override
  bool get listo => _motivo.text.trim().isNotEmpty && _cuentaId != null;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final hecho = await d.repositorio.corregirPago(
      d.empresaId,
      widget.nomina.id,
      _p,
      pagadoEl: _fecha,
      forma: _forma,
      cuentaId: _cuentaId!,
      motivo: _motivo.text,
      referencia: _referencia.text,
      notas: _notas.text,
    );
    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  @override
  Widget build(BuildContext context) => cuadro(
    titulo: 'Corregir el pago ${_p.folio}',
    subtitulo: 'El importe (${_dinero(_p.importeMenores, _p.moneda)}) y las personas no cambian: para eso se cancela '
        'y se registra otro. Su egreso ${_p.egreso} cambia igual.',
    boton: 'Corregir pago',
    cuerpo: [
      CampoDeFecha(
        key: const Key('corregir-pago-fecha'),
        etiqueta: 'Fecha del pago',
        dia: _fecha,
        alElegir: (d) => setState(() => _fecha = d),
      ),
      _formas('corregir-pago', _forma, (f) => setState(() => _forma = f)),
      RisegSelect<String>(
        key: const Key('corregir-pago-cuenta'),
        label: 'Sale de la cuenta *',
        value: _cuentaId,
        hint: _cuentasPosibles == null ? 'Leyendo…' : null,
        items: _items,
        onChanged: (v) => setState(() => _cuentaId = v),
      ),
      EnFila([
        RisegTextField(
          key: const Key('corregir-pago-referencia'),
          label: 'Referencia (opcional)',
          controller: _referencia,
          inputFormatters: [LengthLimitingTextInputFormatter(120)],
          onChanged: (_) => setState(() {}),
        ),
        RisegTextField(
          key: const Key('corregir-pago-notas'),
          label: 'Nota (opcional)',
          controller: _notas,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
          onChanged: (_) => setState(() {}),
        ),
      ]),
      campoDelMotivo('¿Por qué lo corriges?', _motivo),
    ],
  );
}

Future<PagoDeNomina?> mostrarCancelarPago(
  BuildContext context, {
  required DondePagar donde,
  required DetalleDeNomina nomina,
  required PagoDeNomina pago,
}) => mostrarCuadro(context, _CancelarPago(donde: donde, nomina: nomina, pago: pago));

class _CancelarPago extends StatefulWidget {
  const _CancelarPago({required this.donde, required this.nomina, required this.pago});

  final DondePagar donde;
  final DetalleDeNomina nomina;
  final PagoDeNomina pago;

  @override
  State<_CancelarPago> createState() => _CancelarPagoState();
}

class _CancelarPagoState extends State<_CancelarPago>
    with DeclaraSuTrabajoSinGuardar<_CancelarPago>, CuadroQueGuarda<_CancelarPago> {
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  GuardiaDeSalida get guardia => widget.donde.guardia;

  @override
  bool get hayCambiosSinGuardar => !yaQuedo && _motivo.text.trim().isNotEmpty;

  @override
  String get queSePierde => 'el motivo de la cancelación';

  @override
  String get llave => 'cancelar-pago';

  @override
  bool get listo => _motivo.text.trim().isNotEmpty;

  @override
  Future<void> mandar() async {
    final d = widget.donde;
    final hecho = await d.repositorio.cancelarPago(d.empresaId, widget.nomina.id, widget.pago, motivo: _motivo.text);
    if (!mounted) return;

    switch (hecho) {
      case Ok(:final value):
        cerrarCon(value);
      case Err(:final failure):
        seRechazo(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pago;

    return cuadro(
      titulo: 'Cancelar el pago ${p.folio}',
      subtitulo: 'No se borra: queda en «Pagos cancelados» con su motivo.',
      boton: 'Cancelar pago',
      salir: 'Volver',
      destruye: true,
      cuerpo: [
        Text(
          'Los ${_dinero(p.importeMenores, p.moneda)} vuelven a ${p.cuenta} y su egreso ${p.egreso} queda cancelado. '
          'A ${p.aQuien} se le vuelve a deber lo que cubría, y si la nómina estaba pagada, vuelve a cerrada.',
          style: AppTypography.body,
        ),
        campoDelMotivo('¿Por qué lo cancelas?', _motivo),
      ],
    );
  }
}

// ===========================================================================
// Piezas
// ===========================================================================

class _Quien extends StatelessWidget {
  const _Quien({required this.r, this.debajo, this.tono});

  final RenglonDeNomina r;
  final String? debajo;
  final Color? tono;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: AppSpacing.sm,
    children: [
      InicialesRedondas(id: r.empleadoId, nombre: r.nombre, lado: 38),
      Flexible(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: r.nombre, style: AppTypography.bodyStrong),
                  TextSpan(
                    text: '  No. ${r.numero}',
                    style: AppTypography.caption.copyWith(color: context.colors.textMuted),
                  ),
                ],
              ),
            ),
            if (debajo case final d?)
              Text(d, style: AppTypography.caption.copyWith(color: tono ?? context.colors.textMuted)),
          ],
        ),
      ),
    ],
  );
}

/// Un dato de la cuenta, con números del mismo ancho para leerlos sin confundirse, y su botón de copiar.
class _Dato extends StatelessWidget {
  const _Dato(this.titulo, this.valor, {this.llave, this.alCopiar});

  final String titulo;
  final String valor;
  final String? llave;
  final VoidCallback? alCopiar;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(titulo, style: AppTypography.caption.copyWith(color: context.colors.textMuted)),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            valor,
            key: llave == null ? null : Key(llave!),
            style: alCopiar == null
                ? AppTypography.bodyStrong
                : AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures, letterSpacing: 0.6),
          ),
          if (alCopiar case final copiar?) _BotonDeCopiar(llave: '$llave-copiar', alPulsar: copiar),
        ],
      ),
    ],
  );
}

class _BotonDeCopiar extends StatelessWidget {
  const _BotonDeCopiar({required this.llave, required this.alPulsar});

  final String llave;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) => IconButton(
    key: Key(llave),
    tooltip: 'Copiar',
    visualDensity: VisualDensity.compact,
    icon: Icon(Icons.copy_outlined, size: 18, color: context.colors.accent),
    onPressed: alPulsar,
  );
}

class _Franja extends StatelessWidget {
  const _Franja({
    required this.llave,
    required this.icono,
    required this.texto,
    required this.fondo,
    required this.tinta,
  });

  final String llave;
  final IconData icono;
  final String texto;
  final Color fondo;
  final Color tinta;

  @override
  Widget build(BuildContext context) => Container(
    key: Key(llave),
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
    decoration: BoxDecoration(color: fondo, borderRadius: AppRadius.mdRadius),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        Icon(icono, size: 18, color: tinta),
        Expanded(child: Text(texto, style: AppTypography.caption.copyWith(color: tinta))),
      ],
    ),
  );
}

/// Un renglón del lado azul.
class _Claro extends StatelessWidget {
  const _Claro(this.titulo, this.valor, {super.key});

  final String titulo;
  final String valor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.18)))),
    child: Row(
      spacing: AppSpacing.sm,
      children: [
        Expanded(child: Text(titulo, style: AppTypography.body.copyWith(color: Colors.white))),
        Flexible(
          child: Text(valor, textAlign: TextAlign.right, style: AppTypography.bodyStrong.copyWith(color: Colors.white)),
        ),
      ],
    ),
  );
}

/// Un bloque blanco con su título.
class _Bloque extends StatelessWidget {
  const _Bloque({required this.llave, required this.titulo, required this.hijos, this.accion});

  final String llave;
  final String titulo;
  final List<Widget> hijos;
  final Widget? accion;

  @override
  Widget build(BuildContext context) => Container(
    key: Key(llave),
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: AppRadius.mdRadius,
      border: Border.all(color: context.colors.borderSubtle),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Row(children: [Expanded(child: Text(titulo, style: AppTypography.bodyStrong)), if (accion case final a?) a]),
        ...hijos,
      ],
    ),
  );
}

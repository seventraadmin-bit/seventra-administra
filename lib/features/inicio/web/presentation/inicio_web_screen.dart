/// INICIO 13A — la primera pantalla de Administra: cómo está la empresa hoy.
///
/// ## Cada quien ve lo suyo
///
/// La pantalla **no decide permisos**: el portón le pasa sólo las fuentes que esa sesión puede
/// leer, y una fuente nula es una tarjeta que no aparece. Así quien no ve Finanzas no ve el
/// dinero, y su Inicio empieza por lo que sí ve.
///
/// ## Cada parte se lee sola
///
/// Una fuente que falla deja su tarjeta con un aviso y las demás siguen: que no se lea la
/// nómina no es razón para esconder el dinero.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/mensajes_humanos.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../avisos/web/presentation/campana_de_avisos.dart';
import '../../../eventuales/web/modelos/eventos.dart';
import '../../../finanzas/web/modelos/deudas.dart';
import '../../../finanzas/web/modelos/planeacion.dart';
import '../../../finanzas/web/presentation/piezas_de_documento.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../../finanzas/web/presentation/piezas_de_planeacion.dart';
import '../../../personal/web/modelos/nomina.dart';
import '../../../personal/web/modelos/plantilla.dart';
import '../../../personal/web/modelos/tiempo_extra.dart';

/// Algo que pasó en la empresa, ya en palabras.
typedef LoQuePaso = ({String titulo, String quien, DateTime cuando, String tipo});

/// De dónde sale cada parte. **Nula = esa sesión no la puede ver**, y la parte no aparece.
class FuentesDelInicio {
  const FuentesDelInicio({
    this.dinero,
    this.credito,
    this.nomina,
    this.plantilla,
    this.plazas,
    this.tiemposExtra,
    this.eventos,
    this.ultimos,
    this.avisos = const [],
  });

  /// El resumen del dinero; [mes] nulo es éste.
  final Future<Result<ResumenDeFinanzas>> Function(DiaDeNegocio? mes)? dinero;
  final Future<Result<TotalDeDeudas>> Function()? credito;
  final Future<Result<ResumenDeNomina>> Function()? nomina;
  final Future<Result<ResumenDePlantilla>> Function()? plantilla;
  final Future<Result<PlazasDeLaEmpresa>> Function()? plazas;

  /// Los tiempos extra de este mes.
  final Future<Result<ResumenDeTiemposExtra>> Function()? tiemposExtra;

  /// Los eventos vigentes de este mes.
  final Future<Result<List<Evento>>> Function()? eventos;
  final Future<Result<List<LoQuePaso>>> Function()? ultimos;

  /// Lo mismo que la campana, que ya viene filtrado por permiso.
  final List<GrupoDeAvisos> avisos;
}

/// A dónde lleva cada número. Nulo = no lleva a ninguna parte.
class AccionesDelInicio {
  const AccionesDelInicio({
    this.alAbrirFinanzas,
    this.alAbrirCobranza,
    this.alAbrirDeudas,
    this.alAbrirNomina,
    this.alAbrirPersonal,
    this.alAbrirServicio,
    this.alAbrirServicios,
    this.alAbrirEventos,
    this.alAbrirAuditoria,
  });

  final VoidCallback? alAbrirFinanzas;
  final VoidCallback? alAbrirCobranza;
  final VoidCallback? alAbrirDeudas;

  /// Con el id de la nómina si ya existe.
  final ValueChanged<String?>? alAbrirNomina;
  final VoidCallback? alAbrirPersonal;
  final ValueChanged<String>? alAbrirServicio;
  final VoidCallback? alAbrirServicios;
  final VoidCallback? alAbrirEventos;
  final VoidCallback? alAbrirAuditoria;
}

/// «Alta de personal», «Registrar un cobro»… sólo los que esa sesión puede hacer.
typedef AtajoDelInicio = ({IconData icono, String texto, VoidCallback alPulsar});

/// El periodo del cuarto número de la portada.
enum PeriodoDelInicio { hoy, semana, mes, otro }

class InicioWebScreen extends StatefulWidget {
  const InicioWebScreen({
    required this.fuentes,
    required this.empresa,
    this.usuario = '',
    this.acciones = const AccionesDelInicio(),
    this.atajos = const [],
    this.hoy,
    this.ahora,
    super.key,
  });

  final FuentesDelInicio fuentes;
  final AccionesDelInicio acciones;
  final List<AtajoDelInicio> atajos;
  final String empresa;
  final String usuario;

  /// Para las pruebas. Nulo es hoy.
  final DiaDeNegocio? hoy;
  final DateTime Function()? ahora;

  @override
  State<InicioWebScreen> createState() => _InicioState();
}

/// Lo que se está leyendo, lo que llegó o por qué no llegó.
sealed class _Parte<T> {
  const _Parte();
}

class _Leyendo<T> extends _Parte<T> {
  const _Leyendo();
}

class _Llego<T> extends _Parte<T> {
  const _Llego(this.valor);
  final T valor;
}

class _Fallo<T> extends _Parte<T> {
  const _Fallo(this.fallo);
  final Failure fallo;
}

class _InicioState extends State<InicioWebScreen> {
  _Parte<ResumenDeFinanzas>? _dinero;
  _Parte<TotalDeDeudas>? _credito;
  _Parte<ResumenDeNomina>? _nomina;
  _Parte<ResumenDePlantilla>? _plantilla;
  _Parte<PlazasDeLaEmpresa>? _plazas;
  _Parte<ResumenDeTiemposExtra>? _tiemposExtra;
  _Parte<List<Evento>>? _eventos;
  _Parte<List<LoQuePaso>>? _ultimos;

  /// Lo que pide atención, ya junto y ordenado. Nulo mientras se lee.
  List<({FilaDeAviso fila, String grupo, VoidCallback verTodos})>? _atencion;
  bool _todaLaAtencion = false;
  bool _todasLasPlazas = false;

  PeriodoDelInicio _periodo = PeriodoDelInicio.mes;

  /// El mes elegido con «Elegir». Nulo es éste.
  DiaDeNegocio? _mesElegido;

  DiaDeNegocio get _hoy => widget.hoy ?? DiaDeNegocio.hoy();

  @override
  void initState() {
    super.initState();
    _leerTodo();
  }

  void _leerTodo() {
    final f = widget.fuentes;
    _leer(f.dinero == null ? null : () => f.dinero!(_mesElegido), (p) => _dinero = p);
    _leer(f.credito, (p) => _credito = p);
    _leer(f.nomina, (p) => _nomina = p);
    _leer(f.plantilla, (p) => _plantilla = p);
    _leer(f.plazas, (p) => _plazas = p);
    _leer(f.tiemposExtra, (p) => _tiemposExtra = p);
    _leer(f.eventos, (p) => _eventos = p);
    _leer(f.ultimos, (p) => _ultimos = p);
    unawaited(_leerAtencion());
  }

  void _leer<T>(Future<Result<T>> Function()? fuente, void Function(_Parte<T>) guardar) {
    if (fuente == null) return;
    guardar(_Leyendo<T>());
    unawaited(
      fuente().then((r) {
        if (!mounted) return;
        setState(() => guardar(r.when(ok: _Llego<T>.new, failure: _Fallo<T>.new)));
      }),
    );
  }

  Future<void> _leerAtencion() async {
    final grupos = widget.fuentes.avisos;
    final leidos = await Future.wait([
      for (final g in grupos)
        g.leer().then((filas) => filas, onError: (Object _) => const <FilaDeAviso>[]),
    ]);
    if (!mounted) return;

    int peso(RisegStatusTone t) => switch (t) {
      RisegStatusTone.error => 0,
      RisegStatusTone.warning => 1,
      RisegStatusTone.info => 2,
      RisegStatusTone.success => 3,
      RisegStatusTone.neutral => 4,
    };

    final todas = [
      for (var i = 0; i < grupos.length; i++)
        for (final f in leidos[i].take(maximoPorGrupo))
          (fila: f, grupo: grupos[i].nombre, verTodos: grupos[i].verTodos),
    ];
    // ESTABLE: dentro de la misma urgencia se respeta el orden de la campana.
    final ordenadas = [
      for (final (i, x) in todas.indexed) (i: i, x: x),
    ]..sort((a, b) {
        final c = peso(a.x.fila.urgencia).compareTo(peso(b.x.fila.urgencia));
        return c != 0 ? c : a.i.compareTo(b.i);
      });

    setState(() => _atencion = [for (final o in ordenadas) o.x]);
  }

  void _elegirPeriodo(PeriodoDelInicio p) {
    if (p == PeriodoDelInicio.otro) {
      unawaited(_elegirMes());
      return;
    }
    final volverAEste = _mesElegido != null;
    setState(() {
      _periodo = p;
      _mesElegido = null;
    });
    if (volverAEste) _leer(() => widget.fuentes.dinero!(null), (x) => _dinero = x);
  }

  Future<void> _elegirMes() async {
    final hoy = _hoy;
    final meses = [
      for (var i = 0; i < 12; i++) DiaDeNegocio(hoy.anio, hoy.mes - i, 1),
    ].map((d) => DiaDeNegocio.deFechaLocal(d.comoFechaLocal)).toList();

    final elegido = await showDialog<DiaDeNegocio>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('¿Qué mes quieres ver?'),
        children: [
          for (final m in meses)
            SimpleDialogOption(
              key: Key('inicio-mes-${m.enTexto}'),
              onPressed: () => Navigator.of(context).pop(m),
              child: Text('${_mayuscula(mesCompleto(m))} ${m.anio}'),
            ),
        ],
      ),
    );
    if (elegido == null || !mounted) return;

    final esEste = elegido.anio == hoy.anio && elegido.mes == hoy.mes;
    setState(() {
      _periodo = esEste ? PeriodoDelInicio.mes : PeriodoDelInicio.otro;
      _mesElegido = esEste ? null : elegido;
    });
    _leer(() => widget.fuentes.dinero!(_mesElegido), (x) => _dinero = x);
  }

  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const Key('inicio'),
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        _portada(),
        if (_tarjetas() case final t when t.isNotEmpty) _enFilas(t, minimo: 230),
        _enDosColumnas(_requiereAtencion(), _columnaDeAtajos(), izquierda: 7, derecha: 5),
        if (widget.fuentes.dinero != null) _enDosColumnas(_grafica(), _cobranza(), izquierda: 3, derecha: 2),
        if (widget.fuentes.plazas != null || widget.fuentes.ultimos != null)
          _enDosColumnas(
            widget.fuentes.plazas != null ? _plazasPorServicio() : null,
            widget.fuentes.ultimos != null ? _loUltimo() : null,
            izquierda: 4,
            derecha: 3,
          ),
      ],
    ),
  );

  // -------------------------------------------------------------------------
  // La portada
  // -------------------------------------------------------------------------

  Widget _portada() {
    final hoy = _hoy;
    final hora = (widget.ahora ?? DateTime.now)().hour;
    final saludo = switch (hora) {
      < 12 => 'Buenos días',
      < 19 => 'Buenas tardes',
      _ => 'Buenas noches',
    };
    final nombre = widget.usuario.trim().split(' ').first;

    final encabezado = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RotuloClaro('INICIO · ${diaConSemana(hoy).toUpperCase()}'),
        Text(
          nombre.isEmpty ? saludo : '$saludo, $nombre',
          key: const Key('inicio-saludo'),
          style: AppTypography.heading1.copyWith(color: Colors.white, fontSize: 30),
        ),
        TextoClaro('Así está ${widget.empresa} hoy. Cada número te lleva a su pantalla.'),
      ],
    );

    final figuras = _figurasDeLaPortada();

    return PortadaAzul(
      key: const Key('inicio-portada'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.start,
            runSpacing: AppSpacing.md,
            spacing: AppSpacing.md,
            children: [
              encabezado,
              if (widget.fuentes.dinero != null) _SelectorDePeriodo(elegido: _periodo, alElegir: _elegirPeriodo),
            ],
          ),
          if (figuras.isNotEmpty) _enFilas(figuras, minimo: 220, separacion: AppSpacing.sm),
        ],
      ),
    );
  }

  List<Widget> _figurasDeLaPortada() {
    final figuras = <Widget>[];

    switch (_dinero) {
      case _Llego(valor: final r):
        final pesos = r.enPesos;
        final p = pesos.proximos30;
        String dinero(int m) => importeEnPantalla(m, pesos.moneda);
        final atrasado = p.teDebenAtrasadoMenores;
        figuras
          ..add(
            _Pulsable(
              alPulsar: widget.acciones.alAbrirFinanzas,
              child: Vidrio(
                'Tienes hoy',
                key: const Key('inicio-tienes'),
                valor: dinero(pesos.tienesMenores),
                nota: switch (p.cuentas) {
                  0 => 'sin cuentas con saldo',
                  1 => 'en 1 cuenta',
                  _ => 'en ${p.cuentas} cuentas',
                },
                grande: true,
              ),
            ),
          )
          ..add(
            _Pulsable(
              alPulsar: widget.acciones.alAbrirCobranza,
              child: Vidrio(
                'Te deben',
                key: const Key('inicio-te-deben'),
                valor: dinero(pesos.teDebenMenores),
                nota: switch ((pesos.teDebenMenores, atrasado)) {
                  (0, _) => 'Nadie te debe',
                  (_, 0) => 'nada atrasado · ${cuantos(pesos.cuentasPorCobrar, 'cobro', 'cobros')}',
                  _ => '${dinero(atrasado)} ya atrasado · ${cuantos(pesos.cuentasPorCobrar, 'cobro', 'cobros')}',
                },
                grande: true,
              ),
            ),
          );
      case _Fallo():
        figuras.add(const Vidrio('El dinero', valor: '—', nota: 'No se pudo leer. Vuelve a entrar.'));
      case _Leyendo() || null:
        if (widget.fuentes.dinero != null) figuras.add(const Vidrio('El dinero', valor: '…', nota: 'leyendo'));
    }

    if (widget.fuentes.nomina != null) figuras.add(_figuraDeLaNomina());

    if (_dinero case _Llego(valor: final r)) figuras.add(_figuraDelPeriodo(r));

    return figuras;
  }

  Widget _figuraDeLaNomina() {
    final abrir = widget.acciones.alAbrirNomina;
    return switch (_nomina) {
      _Llego(valor: final n) => () {
        final pendientes = [
          for (final p in n.proximas)
            if (p.estado != 'pagada') p,
        ]..sort((a, b) => a.pago.comoFechaLocal.compareTo(b.pago.comoFechaLocal));
        if (pendientes.isEmpty) {
          return _Pulsable(
            alPulsar: abrir == null ? null : () => abrir(null),
            child: const Vidrio('Próxima nómina', key: Key('inicio-nomina'), valor: 'Al corriente', nota: 'nada por pagar', grande: true),
          );
        }
        final p = pendientes.first;
        final cuando = 'se paga el ${_diaCorto(p.pago)}';
        return _Pulsable(
          alPulsar: abrir == null ? null : () => abrir(null),
          child: Vidrio(
            'Próxima nómina',
            key: const Key('inicio-nomina'),
            valor: p.totalMenores == null ? 'Sin generar' : importeEnPantalla(p.totalMenores, n.moneda),
            nota: '${p.calendario} · $cuando',
            grande: true,
          ),
        );
      }(),
      _Fallo() => const Vidrio('Próxima nómina', valor: '—', nota: 'No se pudo leer'),
      _ => const Vidrio('Próxima nómina', valor: '…', nota: 'leyendo'),
    };
  }

  Widget _figuraDelPeriodo(ResumenDeFinanzas r) {
    final mes = r.enPesos.mes;
    final moneda = r.enPesos.moneda;
    final hoy = _hoy;

    final (titulo, entro, salio) = switch (_periodo) {
      PeriodoDelInicio.hoy => () {
        final d = mes.dias.where((x) => x.dia == hoy);
        return ('Hoy te quedó', _suma(d, true), _suma(d, false));
      }(),
      PeriodoDelInicio.semana => () {
        final lunes = hoy.masDias(1 - hoy.comoFechaLocal.weekday);
        final d = mes.dias.where((x) => x.dia.diasDesde(lunes) >= 0 && x.dia.diasDesde(hoy) <= 0);
        return ('Esta semana te quedó', _suma(d, true), _suma(d, false));
      }(),
      PeriodoDelInicio.mes => ('Este mes te quedó', mes.entroMenores, mes.gastasteMenores),
      PeriodoDelInicio.otro => ('En ${mesCompleto(mes.mes)} te quedó', mes.entroMenores, mes.gastasteMenores),
    };

    return _Pulsable(
      alPulsar: widget.acciones.alAbrirFinanzas,
      child: Vidrio(
        titulo,
        key: const Key('inicio-te-quedo'),
        valor: importeEnPantalla(entro - salio, moneda),
        nota: 'entró ${importeEnPantalla(entro, moneda)} · salió ${importeEnPantalla(salio, moneda)}',
        grande: true,
      ),
    );
  }

  static int _suma(Iterable<DiaDelMes> dias, bool entra) =>
      dias.fold(0, (s, d) => s + (entra ? d.entraMenores : d.gastaMenores));

  // -------------------------------------------------------------------------
  // Las cuatro tarjetas
  // -------------------------------------------------------------------------

  List<Widget> _tarjetas() {
    final colors = context.colors;
    return [
      if (widget.fuentes.plazas != null) ...[
        _Cifra(
          key: const Key('inicio-servicios'),
          icono: Icons.handshake_outlined,
          tono: colors.accent,
          titulo: 'Servicios activos',
          alPulsar: widget.acciones.alAbrirServicios,
          parte: _plazas,
          valor: (p) => '${p.serviciosActivos}',
          nota: (p) => switch (p.terminanEsteMes) {
            0 => 'ninguno termina este mes',
            1 => '1 termina este mes',
            final n => '$n terminan este mes',
          },
        ),
        _Cifra(
          key: const Key('inicio-plazas'),
          icono: Icons.groups_outlined,
          tono: colors.warning,
          titulo: 'Plazas cubiertas',
          alPulsar: widget.acciones.alAbrirPersonal,
          parte: _plazas,
          valor: (p) => '${p.tiene} de ${p.pide}',
          nota: (p) => p.faltan == 0 ? 'todas cubiertas' : 'faltan ${p.faltan}',
          insignia: (p) => p.faltan == 0 ? null : cuantos(p.faltan, 'vacía', 'vacías'),
        ),
      ],
      if (widget.fuentes.eventos != null)
        _Cifra(
          key: const Key('inicio-eventos'),
          icono: Icons.event_outlined,
          tono: const Color(0xFF6B4FA0),
          titulo: 'Eventos esta semana',
          alPulsar: widget.acciones.alAbrirEventos,
          parte: _eventos,
          valor: (e) => '${_deLaSemana(e).length}',
          nota: (e) {
            final falta = _deLaSemana(e).fold(0, (s, x) => s + x.faltaMenores);
            return falta == 0 ? 'nada por cobrar' : '${importeEnPantalla(falta)} por cobrar';
          },
        ),
      if (widget.fuentes.credito != null)
        _Cifra(
          key: const Key('inicio-credito'),
          icono: Icons.credit_card_outlined,
          tono: const Color(0xFF0F6E7A),
          titulo: 'Crédito disponible',
          alPulsar: widget.acciones.alAbrirDeudas,
          parte: _credito,
          valor: (c) => importeEnPantalla(c.disponibleMenores, c.moneda),
          nota: (c) => switch (c.tarjetas) {
            0 => 'sin tarjetas',
            1 => 'en 1 tarjeta',
            final n => 'en $n tarjetas',
          },
        ),
    ];
  }

  /// Los que caen entre el lunes y el domingo de esta semana.
  List<Evento> _deLaSemana(List<Evento> eventos) {
    final hoy = _hoy;
    final lunes = hoy.masDias(1 - hoy.comoFechaLocal.weekday);
    final domingo = lunes.masDias(6);
    return [
      for (final e in eventos)
        if (!e.cancelado &&
            DiaDeNegocio.deFechaLocal(e.inicia.toLocal()).diasDesde(domingo) <= 0 &&
            DiaDeNegocio.deFechaLocal(e.termina.toLocal()).diasDesde(lunes) >= 0)
          e,
    ];
  }

  // -------------------------------------------------------------------------
  // Requiere atención y los atajos
  // -------------------------------------------------------------------------

  Widget _requiereAtencion() {
    final colors = context.colors;
    final atencion = _atencion;
    final cuantas = atencion?.length ?? 0;
    final mostradas = atencion == null ? const [] : (_todaLaAtencion ? atencion : atencion.take(7).toList());

    return TarjetaConTitulo(
      key: const Key('inicio-atencion'),
      titulo: 'Requiere atención',
      subtitulo: 'Lo más urgente primero. Es lo mismo que la campana.',
      derecha: cuantas == 0
          ? null
          : _Insignia('$cuantas', fondo: colors.errorBg, tinta: colors.error),
      child: switch (atencion) {
        null => const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
        [] => Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Icon(Icons.check_circle_outline, color: colors.success),
              const Expanded(child: Text('Nada pendiente. Todo está al día.')),
            ],
          ),
        ),
        _ => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, a) in mostradas.indexed) ...[
              if (i > 0) Divider(height: 1, color: colors.borderSubtle),
              _FilaDeAtencion(fila: a.fila, grupo: a.grupo),
            ],
            if (cuantas > 7)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('inicio-atencion-todas'),
                  onPressed: () => setState(() => _todaLaAtencion = !_todaLaAtencion),
                  child: Text(_todaLaAtencion ? 'Ver menos' : 'Ver los $cuantas'),
                ),
              ),
          ],
        ),
      },
    );
  }

  Widget _columnaDeAtajos() {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        if (widget.atajos.isNotEmpty)
          TarjetaConTitulo(
            key: const Key('inicio-atajos'),
            titulo: 'Hacer algo ahora',
            subtitulo: 'Lo que más se hace en el día',
            child: Column(
              spacing: AppSpacing.sm,
              children: [
                for (final a in widget.atajos)
                  OutlinedButton(
                    onPressed: a.alPulsar,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.md),
                      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                      side: BorderSide(color: colors.borderSubtle),
                    ),
                    child: Row(
                      spacing: AppSpacing.sm,
                      children: [
                        Icon(a.icono, color: colors.accent),
                        Expanded(child: Text(a.texto, style: AppTypography.bodyStrong.copyWith(color: colors.textPrimary))),
                        Icon(Icons.chevron_right, color: colors.textMuted),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: colors.infoBg,
            borderRadius: const BorderRadius.all(Radius.circular(18)),
            border: Border.all(color: colors.borderSubtle),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.sm,
            children: [
              Icon(Icons.info_outline, color: colors.info),
              const Expanded(
                child: Text(
                  'Cada quien ve sólo lo que su permiso le deja ver: quien no ve Finanzas no ve el '
                  'dinero, y su Inicio empieza en lo suyo.',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Lo que entra y lo que sale, y la cobranza
  // -------------------------------------------------------------------------

  Widget _grafica() {
    final dinero = _dinero;
    final r = dinero is _Llego<ResumenDeFinanzas> ? dinero.valor : null;
    final mes = r?.enPesos.mes;
    final moneda = r?.enPesos.moneda ?? 'MXN';
    final esEste = _mesElegido == null;

    return TarjetaConTitulo(
      key: const Key('inicio-grafica'),
      titulo: 'Lo que entra y lo que sale',
      subtitulo: esEste || mes == null ? 'Día por día, este mes' : 'Día por día, ${mesCompleto(mes.mes)} ${mes.mes.anio}',
      enlace: 'Ver Finanzas',
      alPulsarEnlace: widget.acciones.alAbrirFinanzas,
      child: switch (dinero) {
        _Fallo(fallo: final f) => _NoSeLeyo(f),
        _Llego() when mes != null => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            _BarrasPorDia(mes: mes, moneda: moneda),
            _enFilas(
              [
                _Dato('Entró', importeEnPantalla(mes.entroMenores, moneda)),
                _Dato('Salió', importeEnPantalla(mes.gastasteMenores, moneda)),
                _Dato('Te quedó', importeEnPantalla(mes.tequedoMenores, moneda)),
                _Dato('Margen', switch (mes.porcentajeQueQuedo) {
                  null => '—',
                  final p => '$p %',
                }),
              ],
              minimo: 130,
              separacion: AppSpacing.sm,
            ),
          ],
        ),
        _ => const _Cargando(),
      },
    );
  }

  Widget _cobranza() {
    final colors = context.colors;
    final dinero = _dinero;

    return TarjetaConTitulo(
      key: const Key('inicio-cobranza'),
      titulo: 'Cobranza',
      subtitulo: 'Lo que te deben, a hoy',
      enlace: widget.acciones.alAbrirCobranza == null ? null : 'Cuentas por cobrar',
      alPulsarEnlace: widget.acciones.alAbrirCobranza,
      child: switch (dinero) {
        _Fallo(fallo: final f) => _NoSeLeyo(f),
        _Llego(valor: final r) => () {
          final pesos = r.enPesos;
          final p = pesos.proximos30;
          final hoy = p.hoy;
          final domingo = hoy.masDias(7 - hoy.comoFechaLocal.weekday);
          final entra = [
            for (final x in p.renglones)
              if (x.origen.entra) x,
          ];
          final atrasado = p.teDebenAtrasadoMenores;
          final semana = entra.where((x) => x.dia.diasDesde(domingo) <= 0).fold(0, (s, x) => s + x.menores);
          final despues = math.max(0, pesos.teDebenMenores - atrasado - semana);
          final promesas = [for (final x in entra) if (x.porPromesa) x];
          final mayor = math.max(1, [atrasado, semana, despues].reduce(math.max));
          String dinero(int m) => importeEnPantalla(m, pesos.moneda);

          Widget barra(String nombre, int menores, Color color) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              spacing: AppSpacing.md,
              children: [
                Expanded(flex: 5, child: Text(nombre)),
                Expanded(
                  flex: 3,
                  child: ClipRRect(
                    borderRadius: AppRadius.fullRadius,
                    child: Stack(
                      children: [
                        Container(height: 10, color: colors.surfaceSunken),
                        FractionallySizedBox(
                          widthFactor: menores == 0 ? 0 : math.max(menores / mayor, 0.04),
                          child: Container(height: 10, color: color),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: Text(
                    dinero(menores),
                    textAlign: TextAlign.right,
                    style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures),
                  ),
                ),
              ],
            ),
          );

          Widget renglon(String titulo, String nota, String valor) => Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titulo, style: AppTypography.bodyStrong),
                      Text(nota, style: AppTypography.caption.copyWith(color: colors.textMuted)),
                    ],
                  ),
                ),
                Text(valor, style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures)),
              ],
            ),
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              barra('Atrasado', atrasado, colors.error),
              barra('Vence esta semana', semana, colors.warning),
              barra('Vence después', despues, colors.accent),
              Divider(height: AppSpacing.xl, color: colors.borderSubtle),
              renglon(
                _mesElegido == null ? 'Cobrado este mes' : 'Cobrado en ${mesCompleto(pesos.mes.mes)}',
                'lo que entró de tus clientes',
                dinero(pesos.mes.cobranzaMenores),
              ),
              if (promesas.isNotEmpty) ...[
                Divider(height: 1, color: colors.borderSubtle),
                renglon(
                  'Prometieron pagar',
                  '${cuantos(promesas.length, 'cobro', 'cobros')}, '
                      '${promesas.map((x) => 'el ${x.dia.dia}').toSet().join(' y ')}',
                  dinero(promesas.fold(0, (s, x) => s + x.menores)),
                ),
              ],
            ],
          );
        }(),
        _ => const _Cargando(),
      },
    );
  }

  // -------------------------------------------------------------------------
  // Plazas por servicio y lo último que pasó
  // -------------------------------------------------------------------------

  Widget _plazasPorServicio() {
    final colors = context.colors;
    final plazas = _plazas;

    final abajo = <Widget>[
      if (widget.fuentes.plantilla != null)
        switch (_plantilla) {
          _Llego(valor: final p) => _Dato('Personal activo', '${p.activos} · ${p.asignados} en servicios'),
          _ => const _Dato('Personal activo', '…'),
        },
      if (widget.fuentes.plantilla != null)
        switch (_plantilla) {
          _Llego(valor: final p) => _Dato('Altas y bajas', '+${p.entraronEsteMes} · −${p.bajasEsteMes} este mes'),
          _ => const _Dato('Altas y bajas', '…'),
        },
      if (widget.fuentes.tiemposExtra != null)
        switch (_tiemposExtra) {
          _Llego(valor: final t) => _Dato(
            'Tiempos extra este mes',
            '${importeEnPantalla(t.totalMenores, t.moneda)} · ${cuantos(t.coberturas, 'turno', 'turnos')}',
          ),
          _ => const _Dato('Tiempos extra este mes', '…'),
        },
    ];

    return TarjetaConTitulo(
      key: const Key('inicio-plazas-por-servicio'),
      titulo: 'Plazas por servicio',
      subtitulo: 'Las que pide cada servicio y cuántas tienes',
      derecha: switch (plazas) {
        _Llego(valor: final p) when p.servicios.length > 5 => TextButton(
          key: const Key('inicio-plazas-todas'),
          onPressed: () => setState(() => _todasLasPlazas = !_todasLasPlazas),
          child: Text(_todasLasPlazas ? 'Ver menos' : 'Ver los ${p.servicios.length}'),
        ),
        _ => null,
      },
      child: switch (plazas) {
        _Fallo(fallo: final f) => _NoSeLeyo(f),
        _Llego(valor: final p) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            if (p.servicios.isEmpty)
              const Text('Todavía no hay servicios activos.')
            else
              Table(
                columnWidths: const {
                  0: FlexColumnWidth(),
                  1: FixedColumnWidth(64),
                  2: FixedColumnWidth(64),
                  3: FixedColumnWidth(120),
                },
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  TableRow(
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
                    children: [
                      for (final (t, derecha) in [('SERVICIO', false), ('PIDE', true), ('TIENE', true), ('CÓMO VA', false)])
                        Padding(
                          padding: EdgeInsets.fromLTRB(derecha ? 0 : AppSpacing.sm, AppSpacing.xs, derecha ? AppSpacing.sm : 0, AppSpacing.xs),
                          child: Text(
                            t,
                            textAlign: derecha ? TextAlign.right : TextAlign.left,
                            style: AppTypography.label.copyWith(color: colors.textMuted),
                          ),
                        ),
                    ],
                  ),
                  for (final s in _todasLasPlazas ? p.servicios : p.servicios.take(5))
                    TableRow(
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
                      children: [
                        InkWell(
                          onTap: widget.acciones.alAbrirServicio == null ? null : () => widget.acciones.alAbrirServicio!(s.servicioId),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
                            child: Text(
                              s.cliente == null ? s.servicio : '${s.servicio} · ${s.cliente}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: Text('${s.pide}', textAlign: TextAlign.right, style: const TextStyle(fontFeatures: AppTypography.dataFeatures)),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: Text('${s.tiene}', textAlign: TextAlign.right, style: AppTypography.bodyStrong.copyWith(fontFeatures: AppTypography.dataFeatures)),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: switch (s.faltan) {
                            0 => _Insignia('completo', fondo: colors.successBg, tinta: colors.success),
                            1 => _Insignia('falta 1', fondo: colors.warningBg, tinta: colors.warning),
                            final n => _Insignia('faltan $n', fondo: colors.errorBg, tinta: colors.error),
                          },
                        ),
                      ],
                    ),
                ],
              ),
            if (abajo.isNotEmpty) _enFilas(abajo, minimo: 170, separacion: AppSpacing.sm),
          ],
        ),
        _ => const _Cargando(),
      },
    );
  }

  Widget _loUltimo() {
    final colors = context.colors;
    final ahora = (widget.ahora ?? DateTime.now)();

    return TarjetaConTitulo(
      key: const Key('inicio-lo-ultimo'),
      titulo: 'Lo último que pasó',
      subtitulo: 'De todos los módulos',
      enlace: widget.acciones.alAbrirAuditoria == null ? null : 'Ver todo',
      alPulsarEnlace: widget.acciones.alAbrirAuditoria,
      child: switch (_ultimos) {
        _Fallo(fallo: final f) => _NoSeLeyo(f),
        _Llego(valor: final lista) when lista.isEmpty => const Text('Todavía no ha pasado nada.'),
        _Llego(valor: final lista) => Column(
          children: [
            for (final (i, x) in lista.take(6).indexed) ...[
              if (i > 0) Divider(height: 1, color: colors.borderSubtle),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  spacing: AppSpacing.sm,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.accentSoftBg,
                        borderRadius: const BorderRadius.all(Radius.circular(12)),
                      ),
                      child: Icon(_iconoDe(x.tipo), color: colors.accent, size: 20),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(x.titulo, maxLines: 2, overflow: TextOverflow.ellipsis),
                          Text(
                            '${x.quien} · ${haceCuanto(x.cuando, ahora)}',
                            style: AppTypography.caption.copyWith(color: colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        _ => const _Cargando(),
      },
    );
  }

  static IconData _iconoDe(String tipo) {
    final t = tipo.toLowerCase();
    bool tiene(List<String> partes) => partes.any(t.contains);
    return switch (t) {
      _ when tiene(['payment', 'pago', 'income', 'collection', 'receivable', 'inflow']) =>
        Icons.payments_outlined,
      _ when tiene(['event']) => Icons.event_outlined,
      _ when tiene(['payroll', 'nomina']) => Icons.receipt_long_outlined,
      _ when tiene(['purchase', 'compra', 'inventory', 'item']) => Icons.shopping_cart_outlined,
      _ when tiene(['employee', 'personnel', 'empleado', 'staff']) => Icons.person_add_alt_outlined,
      _ when tiene(['asset', 'vehicle']) => Icons.inventory_2_outlined,
      _ when tiene(['service', 'contract', 'client']) => Icons.handshake_outlined,
      _ when tiene(['expense', 'outflow', 'debt', 'account', 'transfer']) => Icons.account_balance_outlined,
      _ => Icons.history,
    };
  }

  // -------------------------------------------------------------------------
  // Acomodo
  // -------------------------------------------------------------------------

  /// Tantas por fila como quepan, todas del mismo ancho.
  static Widget _enFilas(List<Widget> hijos, {required double minimo, double separacion = AppSpacing.lg}) => LayoutBuilder(
    builder: (context, caja) {
      final porFila = math.max(1, math.min(hijos.length, ((caja.maxWidth + separacion) / (minimo + separacion)).floor()));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: separacion,
        children: [
          for (var i = 0; i < hijos.length; i += porFila)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: separacion,
                children: [
                  for (var j = i; j < i + porFila; j++)
                    Expanded(child: j < hijos.length ? hijos[j] : const SizedBox.shrink()),
                ],
              ),
            ),
        ],
      );
    },
  );

  static Widget _enDosColumnas(Widget? a, Widget? b, {required int izquierda, required int derecha}) {
    if (a == null && b == null) return const SizedBox.shrink();
    if (a == null) return b!;
    if (b == null) return a;
    return LayoutBuilder(
      builder: (context, caja) => caja.maxWidth < 980
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.lg, children: [a, b])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.lg,
              children: [
                Expanded(flex: izquierda, child: a),
                Expanded(flex: derecha, child: b),
              ],
            ),
    );
  }
}

/// «hace 20 min», «hace 1 h», «ayer», «lun 21».
String haceCuanto(DateTime cuando, DateTime ahora) {
  final local = cuando.toLocal();
  final d = ahora.difference(local);
  if (d.inMinutes < 1) return 'ahora';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  final elDia = DateTime(local.year, local.month, local.day);
  final dias = hoy.difference(elDia).inDays;
  if (dias == 0) return 'hace ${d.inHours} h';
  if (dias == 1) return 'ayer';
  final dia = DiaDeNegocio.deFechaLocal(local);
  return dias < 7
      ? '${nombreDelDiaDeLaSemana(local.weekday).substring(0, 3).toLowerCase()} ${dia.dia}'
      : diaYMesCortos(dia).replaceAll('/', ' ');
}

String _diaCorto(DiaDeNegocio d) =>
    '${nombreDelDiaDeLaSemana(d.comoFechaLocal.weekday).substring(0, 3).toLowerCase()} ${d.dia} ${diaYMesCortos(d).split('/').last}';

String _mayuscula(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

// ===========================================================================
// Piezas
// ===========================================================================

class _Pulsable extends StatelessWidget {
  const _Pulsable({required this.child, this.alPulsar});

  final Widget child;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) => alPulsar == null
      ? child
      : MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(onTap: alPulsar, child: child),
        );
}

class _SelectorDePeriodo extends StatelessWidget {
  const _SelectorDePeriodo({required this.elegido, required this.alElegir});

  final PeriodoDelInicio elegido;
  final ValueChanged<PeriodoDelInicio> alElegir;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      color: Colors.white.withValues(alpha: 0.06),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (p, texto) in [
          (PeriodoDelInicio.hoy, 'Hoy'),
          (PeriodoDelInicio.semana, 'Semana'),
          (PeriodoDelInicio.mes, 'Mes'),
          (PeriodoDelInicio.otro, 'Elegir'),
        ])
          Semantics(
            selected: p == elegido,
            button: true,
            child: InkWell(
              key: Key('inicio-periodo-${p.name}'),
              borderRadius: const BorderRadius.all(Radius.circular(9)),
              onTap: () => alElegir(p),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                decoration: BoxDecoration(
                  color: p == elegido ? Colors.white : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(9)),
                ),
                child: Text(
                  texto,
                  style: AppTypography.bodyStrong.copyWith(
                    color: p == elegido ? AppColors.tinta : Colors.white,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Una de las cuatro tarjetas blancas: ícono, título, número grande y una nota.
class _Cifra<T> extends StatelessWidget {
  const _Cifra({
    required this.icono,
    required this.tono,
    required this.titulo,
    required this.parte,
    required this.valor,
    required this.nota,
    this.insignia,
    this.alPulsar,
    super.key,
  });

  final IconData icono;
  final Color tono;
  final String titulo;
  final _Parte<T>? parte;
  final String Function(T) valor;
  final String Function(T) nota;
  final String? Function(T)? insignia;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (v, n, i) = switch (parte) {
      _Llego(valor: final x) => (valor(x), nota(x), insignia?.call(x)),
      _Fallo() => ('—', 'No se pudo leer', null),
      _ => ('…', 'leyendo', null),
    };

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: colors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alPulsar,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.sm,
            children: [
              Row(
                spacing: AppSpacing.sm,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: tono.withValues(alpha: 0.12),
                      borderRadius: const BorderRadius.all(Radius.circular(12)),
                    ),
                    child: Icon(icono, color: tono, size: 20),
                  ),
                  Expanded(child: Text(titulo, style: AppTypography.body.copyWith(color: colors.textMuted))),
                  if (i != null) _Insignia(i, fondo: colors.warningBg, tinta: colors.warning),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  v,
                  style: AppTypography.heading1.copyWith(fontSize: 28, fontFeatures: AppTypography.dataFeatures),
                ),
              ),
              Text(n, style: AppTypography.caption.copyWith(color: colors.textMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Insignia extends StatelessWidget {
  const _Insignia(this.texto, {required this.fondo, required this.tinta});

  final String texto;
  final Color fondo;
  final Color tinta;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 3),
    decoration: BoxDecoration(color: fondo, borderRadius: AppRadius.fullRadius),
    child: Text(texto, style: AppTypography.caption.copyWith(color: tinta, fontWeight: FontWeight.w600)),
  );
}

class _FilaDeAtencion extends StatelessWidget {
  const _FilaDeAtencion({required this.fila, required this.grupo});

  final FilaDeAviso fila;
  final String grupo;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tono = switch (fila.urgencia) {
      RisegStatusTone.error => colors.error,
      RisegStatusTone.warning => colors.warning,
      RisegStatusTone.success => colors.success,
      RisegStatusTone.info => colors.info,
      RisegStatusTone.neutral => colors.textMuted,
    };

    return InkWell(
      onTap: fila.alAbrir,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          spacing: AppSpacing.md,
          children: [
            Container(width: 4, height: 40, decoration: BoxDecoration(color: tono, borderRadius: AppRadius.fullRadius)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fila.titulo, style: AppTypography.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    fila.detalle,
                    style: AppTypography.caption.copyWith(color: colors.textMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Text(grupo, style: AppTypography.bodyStrong.copyWith(color: colors.accent)),
            Icon(Icons.chevron_right, color: colors.accent, size: 18),
          ],
        ),
      ),
    );
  }
}

/// Un dato chico sobre gris: «Entró · $356,000.00».
class _Dato extends StatelessWidget {
  const _Dato(this.titulo, this.valor);

  final String titulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: AppTypography.caption.copyWith(color: colors.textMuted)),
          Text(valor, style: AppTypography.heading3.copyWith(fontFeatures: AppTypography.dataFeatures)),
        ],
      ),
    );
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(AppSpacing.lg),
    child: Center(child: CircularProgressIndicator()),
  );
}

class _NoSeLeyo extends StatelessWidget {
  const _NoSeLeyo(this.fallo);

  final Failure fallo;

  @override
  Widget build(BuildContext context) => Text(
    MensajesHumanos.deEmpresa(fallo),
    style: AppTypography.body.copyWith(color: context.colors.error),
  );
}

/// Las barras de cada día: verde lo que entró, naranja lo que salió. Al pasar encima, el día.
class _BarrasPorDia extends StatelessWidget {
  const _BarrasPorDia({required this.mes, required this.moneda});

  final ElMes mes;
  final String moneda;

  static const _entra = Color(0xFF1E7F45);
  static const _sale = Color(0xFFC8643B);
  static const _alto = 200.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final primero = DiaDeNegocio(mes.mes.anio, mes.mes.mes, 1);
    final cuantos = DateUtils.getDaysInMonth(mes.mes.anio, mes.mes.mes);
    final porDia = {for (final d in mes.dias) d.dia: d};
    final mayor = math.max(1, mes.dias.fold(0, (m, d) => math.max(m, math.max(d.entraMenores, d.gastaMenores))));

    Widget leyenda(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        Text(t),
      ],
    );

    Widget barra(int menores, Color color) => Expanded(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FractionallySizedBox(
          widthFactor: 0.8,
          child: Container(
            height: menores == 0 ? 0 : math.max(3, _alto * menores / mayor),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            ),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: AppSpacing.md,
          children: [leyenda(_entra, 'Entra'), leyenda(_sale, 'Sale')],
        ),
        if (mes.dias.isEmpty)
          SizedBox(
            height: _alto,
            child: Center(
              child: Text('Este mes todavía no entra ni sale nada.', style: TextStyle(color: colors.textMuted)),
            ),
          )
        else
          Container(
            key: const Key('inicio-barras'),
            height: _alto,
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.borderSubtle))),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < cuantos; i++)
                  Expanded(
                    child: () {
                      final dia = primero.masDias(i);
                      final d = porDia[dia];
                      return Tooltip(
                        message: d == null
                            ? '${diaYMesCortos(dia).replaceAll('/', ' ')} · nada'
                            : '${diaYMesCortos(dia).replaceAll('/', ' ')}\n'
                                  'Entró ${importeEnPantalla(d.entraMenores, moneda)}\n'
                                  'Salió ${importeEnPantalla(d.gastaMenores, moneda)}',
                        child: Container(
                          color: Colors.transparent,
                          height: _alto,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [barra(d?.entraMenores ?? 0, _entra), barra(d?.gastaMenores ?? 0, _sale)],
                          ),
                        ),
                      );
                    }(),
                  ),
              ],
            ),
          ),
        Row(
          children: [
            for (var i = 0; i < cuantos; i++)
              Expanded(
                // LA ÚLTIMA ETIQUETA NO SE PINTA si no cabe: «31 dic» se salía de la tarjeta.
                child: i % 3 == 0 && i < cuantos - 2
                    ? Text(
                        diaYMesCortos(primero.masDias(i)).replaceAll('/', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.visible,
                        softWrap: false,
                        style: AppTypography.caption.copyWith(color: colors.textMuted, fontSize: 11),
                      )
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ],
    );
  }
}

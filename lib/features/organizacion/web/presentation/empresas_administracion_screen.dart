import 'package:flutter/material.dart';

import '../../../../core/branding/fondo_azul_seventra.dart';
import '../../../../core/company/autoridad_de_organizacion.dart';
import '../../../../core/company/logotipos_de_empresa.dart';
import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/fechas/fecha_en_pantalla.dart';
import '../../../cumple/web/presentation/franja_del_plan.dart';
import '../../../usuarios/web/tarjeta_de_empresa.dart';
import '../datos/empresas_repositorio_http.dart';
import '../modelos/empresa_administrada.dart';
import '../modelos/uso_del_plan.dart';
import '../modelos/plan_de_producto.dart';
import 'campos_de_alta_de_empresa.dart';

/// A dónde se pide más plan. Es el contacto comercial de SEVENTRA.
const correoDeSeventra = 'contacto@seventra.mx';

/// E2 · **Administración de empresas** de la Organization.
///
/// ## Para quién es, y por qué no es una pestaña del menú
///
/// Esta pantalla pide la autoridad de **Organization** —Owner, o Admin con
/// `companies.manage`—, que es otro plano que los permisos de Company con los que se
/// gobiernan las demás pestañas. El registro de apartados sólo entiende permisos de
/// Company, así que enseñarla desde ahí habría exigido enseñarle un segundo sistema de
/// autoridad. Vive **dentro** de Organización › Empresa, junto a la ficha.
///
/// **Un Maestro que no sea miembro de la Organization no la ve.** Administra *su*
/// empresa; no da de alta empresas nuevas.
///
/// ## Los cuatro verbos, y uno no es un borrado
///
/// Crear · Desactivar · Reactivar · **Descartar**. El borrado físico **no existe**: una
/// empresa descartada se queda en la base con su estado y desaparece de todas las
/// listas, porque su propia traza de auditoría la retiene — y conservarla es el punto.
///
/// 🚫 **Descartar no se revierte desde aquí**, y el diálogo lo dice antes de pedir el
/// nombre escrito. Recuperarla será cosa de SEVENTRA.
class EmpresasAdministracionScreen extends StatefulWidget {
  const EmpresasAdministracionScreen({
    required this.repositorio,
    required this.logotipos,
    required this.organizationId,
    required this.autoridad,
    required this.empresaActivaId,
    this.alCambiarLaLista,
    this.producto,
    this.esMaestro = false,
    super.key,
  });

  /// En qué producto se está viendo Configuración: nulo o `administra` enseña el plan de
  /// Administra; `cumple`, el de Cumple, en verde. Las empresas son las mismas en los dos.
  final String? producto;

  /// CU-10 · el aviso de «por vencer» del plan de Cumple sólo lo ve el Maestro.
  final bool esMaestro;

  bool get _esDeOtroProducto => producto != null && producto != 'administra';

  final EmpresasRepositorioHttp repositorio;
  final LogotiposDeEmpresa logotipos;
  final String organizationId;

  /// Qué puede hacer esta persona. **Se recibe ya resuelta**: quien monta esta pantalla
  /// ya decidió que debe existir, y preguntarlo otra vez aquí daría dos respuestas.
  final AutoridadDeOrganizacion autoridad;

  /// La empresa en la que se está trabajando, para marcarla y para **no ofrecer
  /// desactivarla**: dejarse fuera a uno mismo de un clic no es una decisión, es un
  /// accidente.
  final String empresaActivaId;

  /// ¿Lo que se escribió para confirmar es el nombre de la empresa?
  ///
  /// ⚠️ **IGNORA LAS COMILLAS DE LOS EXTREMOS, y es un arreglo de algo que pasó.** La
  /// primera versión pintaba «Escribe «X» para confirmar» en la etiqueta del campo, y
  /// copiar ese texto con el ratón se lleva las angulares dentro: el nombre se rechazaba
  /// por unas comillas que eran **de la pantalla y no del nombre**.
  ///
  /// La vista ya no las pinta —el nombre va en negritas y sin comillas— y aun así se
  /// perdonan aquí: quien las escriba de memoria está acertando, no equivocándose.
  ///
  /// **Lo que NO se afloja** es el resto: la defensa es que la persona LEA el nombre y lo
  /// copie, así que un parecido no vale. Y **sólo los extremos**: una empresa que se
  /// llame `RISEG "Norte"` conserva las suyas, porque están dentro.
  ///
  /// Es pública y estática **para poder probarla sin montar la pantalla**: las comillas
  /// sólo se ven copiando con el ratón, y una prueba que escriba el nombre a mano
  /// acierta siempre.
  static bool confirmacionCoincide(String escrito, String nombre) =>
      _sinComillas(escrito).isNotEmpty &&
      _sinComillas(escrito) == _sinComillas(nombre);

  /// El texto sin las comillas de los extremos ni los espacios de alrededor.
  static String _sinComillas(String texto) {
    var limpio = texto.trim();

    // Las angulares —que eran las que ponía la pantalla—, las rectas y las tipográficas.
    const comillas = '«»"“”';

    while (limpio.isNotEmpty && comillas.contains(limpio[0])) {
      limpio = limpio.substring(1);
    }

    while (limpio.isNotEmpty && comillas.contains(limpio[limpio.length - 1])) {
      limpio = limpio.substring(0, limpio.length - 1);
    }

    return limpio.trim();
  }

  /// Para que el marco refresque su menú de empresas cuando esta pantalla cambia alguna.
  /// **No se recarga desde aquí**: la lista del marco tiene un dueño.
  ///
  /// **Recibe la empresa afectada, o nulo al crear**, y hace falta: si la afectada es la
  /// que está abierta, lo que toca es volver a resolver —el contexto entero cambió—;
  /// si es otra, basta releer la lista. Sin ese dato, el marco tendría que elegir
  /// siempre lo más caro, y lo más caro **devuelve a «Elige una empresa»**.
  final ValueChanged<String?>? alCambiarLaLista;

  @override
  State<EmpresasAdministracionScreen> createState() =>
      _EmpresasAdministracionScreenState();
}

class _EmpresasAdministracionScreenState
    extends State<EmpresasAdministracionScreen> {
  List<EmpresaAdministrada> _empresas = const [];
  Failure? _fallo;
  bool _cargando = true;

  /// Cuál está en medio de una operación. Es el id y no un `bool` porque hay que señalar
  /// **esa** fila mientras las demás se apagan.
  String? _ocupada;

  /// ¿Está abierta la pestaña de las inactivas? Lo cancelado va en su propia pestaña.
  bool _conInactivas = false;

  /// ETAPA 14 · lo que el plan permite y lo que se usa. Si no se pudo leer, la lista se
  /// enseña igual y el recuadro azul lo dice.
  UsoDelPlan? _uso;
  Failure? _falloDelUso;

  /// El plan del otro producto (Cumple), cuando se está en él.
  PlanDeProducto? _planDelProducto;
  Failure? _falloDelPlanDelProducto;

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

    // EN CUMPLE SE LEEN LOS DOS: el de Cumple para la portada y el de Administra para
    // avisar antes de crear una empresa que no cabe (las empresas son de toda la
    // organización). Si la organización solo tiene Cumple, el de Administra falla y no
    // pasa nada: el servidor sigue decidiendo al crear.
    final (leida, uso, delProducto) = await (
      widget.repositorio.listar(widget.organizationId),
      widget.repositorio.usoDelPlan(widget.organizationId),
      widget._esDeOtroProducto
          ? widget.repositorio.planDelProducto(widget.organizationId, widget.producto!)
          : Future<Result<PlanDeProducto>?>.value(),
    ).wait;

    if (!mounted) return;

    setState(() {
      _cargando = false;

      delProducto?.when(
        ok: (p) {
          _planDelProducto = p;
          _falloDelPlanDelProducto = null;
        },
        failure: (f) {
          _planDelProducto = null;
          _falloDelPlanDelProducto = f;
        },
      );

      uso.when(
        ok: (u) {
          _uso = u;
          _falloDelUso = null;
        },
        failure: (f) {
          _uso = null;
          _falloDelUso = f;
        },
      );

      leida.when(
        ok: (lista) => _empresas = lista,
        failure: (f) => _fallo = f,
      );
    });
  }

  List<EmpresaAdministrada> get _visibles => [
    for (final e in _empresas)
      if (_conInactivas != e.estaActiva) e,
  ];

  int get _activas => _empresas.where((e) => e.estaActiva).length;

  /// Ejecuta una operación y refresca. **Un solo sitio** para el patrón, porque los
  /// cuatro verbos comparten exactamente el mismo: apagar la fila, pedir, decir qué
  /// pasó, recargar y avisar al marco.
  Future<void> _operar({
    required String? companyId,
    required Future<Result<void>> Function() operacion,
    required String exito,
  }) async {
    setState(() => _ocupada = companyId ?? '—');

    final resultado = await operacion();

    if (!mounted) return;

    setState(() => _ocupada = null);

    await resultado.when(
      ok: (_) async {
        RisegFeedback.showSuccess(context, exito);

        await _cargar();

        // EL MENÚ DE LA BARRA TAMBIÉN CAMBIA: una empresa desactivada o descartada
        // desaparece de él, y una nueva aparece. Sin este aviso, la barra seguiría
        // ofreciendo entrar a una empresa que ya no admite a nadie.
        //
        // SE LE DICE CUÁL: con el id, el marco relee la lista y se queda donde está.
        // Sin él tendría que volver a resolver, y resolver con varias empresas devuelve
        // a «Elige una empresa» — que es exactamente el defecto que esto arregla.
        widget.alCambiarLaLista?.call(companyId);
      },
      failure: (f) async => RisegFeedback.showError(context, _humano(f)),
    );
  }

  /// El fallo, en palabras. **Los códigos se distinguen aquí y no en el mensaje del
  /// servidor**: cada uno tiene un arreglo distinto, y el de capacidad llega con cifras
  /// que conviene no reescribir.
  String _humano(Failure fallo) {
    if (fallo is! ApiHttpFailure) return fallo.message;

    return switch (fallo.codigo) {
      EmpresasRepositorioHttp.codigoUltimaActiva =>
        'Es la única empresa activa: activa o crea otra antes.',

      EmpresasRepositorioHttp.codigoSinCambio =>
        'Esa empresa ya estaba así. Vuelve a cargar la lista.',

      EmpresasRepositorioHttp.codigoConDatos =>
        'Esa empresa ya tiene datos registrados, así que no se puede descartar. '
            'Desactívala si ya no opera.',

      EmpresasRepositorioHttp.codigoDescartada =>
        'Esa empresa está descartada y desde aquí no se puede recuperar.',

      // LOS DOS 403 DE AUTORIDAD, Y NO SE DICEN IGUAL. El servidor los separó el
      // 6-nov-2026 justamente para que aquí se pudieran distinguir: uno tiene arreglo y el
      // otro no, así que una frase común le habría servido a nadie.
      EmpresasRepositorioHttp.codigoSoloOwner =>
        'Esto sólo lo puede hacer el propietario de la organización.',

      EmpresasRepositorioHttp.codigoSinPermisoDeOrganizacion =>
        'No tienes permiso para administrar las empresas de esta organización. '
            'Pídeselo a quien la administra.',

      // LA DE CAPACIDAD SE PASA TAL CUAL: el servidor manda las cifras —«tu plan permite
      // 5 empresas y quedarían 6»— y reescribirla las perdería. Al reactivar trae además
      // `detail`, con TODOS los topes que faltan (etapa 14), y ése se prefiere.
      EmpresasRepositorioHttp.codigoSinCapacidad => switch (fallo.extra['detail']) {
        final String d when d.trim().isNotEmpty => d.trim(),
        _ => fallo.message,
      },

      _ => fallo.message,
    };
  }

  // =========================================================================
  // Los cuatro verbos
  // =========================================================================

  Future<void> _crear() async {
    final uso = _uso;
    final datos = await _pedirAlta(
      context,
      // LO QUE PASA EN EL PLAN, antes de crearla: «Sería la 3 de las 3 de tu plan».
      nota: uso == null
          ? null
          : 'Sería la ${uso.empresas.usado + 1} de las ${uso.empresas.total} '
                'empresas de tu plan. Tú serás su primer Maestro; el domicilio fiscal, el '
                'logo y los bancos se llenan después en Organización › Empresa.',
    );
    if (datos == null || !mounted) return;

    final nombre = datos.nombre.trim();

    // SIN NOMBRE NO SE MANDA NADA. El servidor lo rechazaría con un 422, y gastar un
    // viaje para que conteste lo que la pantalla ya sabe es ruido.
    if (nombre.isEmpty) {
      RisegFeedback.showError(context, 'Hace falta el nombre comercial.');
      return;
    }

    // EL RFC YA VIENE REVISADO por el diálogo, que no cierra con uno malo.
    Failure? rfcSinGuardar;

    await _operar(
      companyId: null,
      operacion: () async {
        final alta = await widget.repositorio.crearConRfc(
          organizationId: widget.organizationId,
          nombre: nombre,
          rfc: datos.rfc,
          razonSocial: datos.razonSocial,
        );
        final falloAlCrear = alta.falloAlCrear;
        if (falloAlCrear != null) return Result.failure(falloAlCrear);
        rfcSinGuardar = alta.falloDelRfc;
        return const Result.ok(null);
      },
      exito: 'Empresa «$nombre» creada. Ya puedes entrar en ella.',
    );

    // CREADA PERO SIN RFC: se dice, y se dice dónde escribirlo. Callarlo dejaría a
    // Cumple sin poder revisar sus facturas sin que nadie lo sepa.
    final f = rfcSinGuardar;
    if (f != null && mounted) {
      RisegFeedback.showError(
        context,
        'La empresa «$nombre» se creó, pero su RFC no se guardó: ${_humano(f)} '
        'Escríbelo en Organización › Empresa › Editar.',
      );
    }
  }

  Future<void> _desactivar(EmpresaAdministrada empresa) async {
    final escrito = await _pedirMotivo(
      context,
      titulo: 'Desactivar ${empresa.nombre}',
      cuerpo:
          'Deja de operar y desaparece de «Elige una empresa» y del menú de la barra. '
          '${_quienQuedaFuera(empresa)}\n\n'
          'Se puede reactivar después, y conserva su equipo y sus datos.',
      accion: 'Desactivar',
    );

    if (escrito == null || !mounted) return;

    final motivo = escrito.motivo.trim();

    if (motivo.isEmpty) {
      RisegFeedback.showError(
        context,
        'Hace falta el motivo: no se desactivó nada.',
      );
      return;
    }

    await _operar(
      companyId: empresa.companyId,
      operacion: () => widget.repositorio.desactivar(
        organizationId: widget.organizationId,
        companyId: empresa.companyId,
        motivo: motivo,
      ),
      exito: '${empresa.nombre} quedó desactivada.',
    );
  }

  Future<void> _reactivar(EmpresaAdministrada empresa) => _operar(
    companyId: empresa.companyId,
    operacion: () => widget.repositorio.reactivar(
      organizationId: widget.organizationId,
      companyId: empresa.companyId,
    ),
    exito: '${empresa.nombre} vuelve a operar.',
  );

  Future<void> _descartar(EmpresaAdministrada empresa) async {
    final escrito = await _pedirMotivo(
      context,
      titulo: 'Descartar ${empresa.nombre}',
      cuerpo:
          'Para las empresas creadas por error. Desaparece de TODAS las listas, '
          'incluida ésta, y libera su lugar en el plan.\n\n'
          '⚠️ Desde Administra esto NO se puede deshacer: recuperarla tendría que '
          'hacerlo SEVENTRA.\n\n'
          'Sólo funciona si la empresa no tiene ningún dato registrado.',
      accion: 'Descartar',
      // LA CONFIRMACIÓN ESCRIBIENDO EL NOMBRE, y sólo aquí: es la defensa contra el
      // clic equivocado en lo único que no se deshace desde Administra.
      nombreAEscribir: empresa.nombre,
    );

    if (escrito == null || !mounted) return;

    final motivo = escrito.motivo.trim();

    if (motivo.isEmpty) {
      RisegFeedback.showError(context, 'Hace falta el motivo: no se descartó nada.');
      return;
    }

    // EL NOMBRE SE COMPARA EXACTO, pero **sin las comillas que son de la pantalla y no
    // del nombre**: alguien copió el texto con las angulares dentro y se rechazó. La
    // vista ya no las pinta, y aun así se ignoran aquí — porque el que las escriba de
    // memoria está acertando, no equivocándose.
    //
    // Lo que NO se afloja es el resto: se busca que la persona LO LEA y lo copie. Y si
    // no coincide **no se descarta nada y se dice**, en vez de cerrarse en silencio: un
    // diálogo que se cierra sin hacer nada parece que hizo algo.
    if (!EmpresasAdministracionScreen.confirmacionCoincide(
      escrito.confirmacion,
      empresa.nombre,
    )) {
      RisegFeedback.showError(
        context,
        'El nombre no coincide: no se descartó nada.',
      );
      return;
    }

    await _operar(
      companyId: empresa.companyId,
      operacion: () => widget.repositorio.descartar(
        organizationId: widget.organizationId,
        companyId: empresa.companyId,
        motivo: motivo,
      ),
      exito: '${empresa.nombre} quedó descartada.',
    );
  }

  String _quienQuedaFuera(EmpresaAdministrada empresa) => switch (empresa.accesos) {
    0 => 'Nadie tiene acceso a ella ahora mismo.',
    1 => 'Una persona con acceso dejará de poder entrar.',
    final n => '$n personas con acceso dejarán de poder entrar.',
  };

  // =========================================================================
  // Pintar
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    final fallo = _fallo;

    if (fallo != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_humano(fallo), textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.md),
              RisegButton(label: 'Volver a intentar', onPressed: _cargar),
            ],
          ),
        ),
      );
    }

    final colors = context.colors;
    final inactivas = _empresas.length - _activas;
    final uso = _uso;

    // SIN LUGAR EN EL PLAN, el botón no deja y se dice por qué: descubrirlo con un 409
    // después de llenar el formulario es peor que leerlo antes.
    final sinLugar = uso != null && uso.empresas.lleno;

    // COLUMNA Y NO ListView: la lista perezosa desmonta las tarjetas que salen de la
    // vista, y si una tenía su menú «⋮» abierto —al girar una tableta, al achicar la
    // ventana— el menú se queda sin botón y la pantalla entera se cae. Son pocas
    // empresas: no hay nada que ahorrar construyéndolas a medias.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget._esDeOtroProducto &&
              FranjaDelPlanDeCumple.textoPara(_planDelProducto?.comercial, esMaestro: widget.esMaestro) != null) ...[
            FranjaDelPlanDeCumple(estado: _planDelProducto?.comercial, esMaestro: widget.esMaestro),
            const SizedBox(height: AppSpacing.lg),
          ],
          if (widget._esDeOtroProducto)
            _PortadaDeCumple(plan: _planDelProducto, fallo: _falloDelPlanDelProducto)
          else
            _PortadaDelPlan(
              uso: uso,
              falloDelUso: _falloDelUso,
              alVerQueIncluye: uso == null ? null : () => _verQueIncluye(uso),
            ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: AppSpacing.sm,
            children: [
              _Pestanas(
                activas: _activas,
                inactivas: inactivas,
                enInactivas: _conInactivas,
                alElegir: (v) => setState(() => _conInactivas = v),
              ),
              RisegButton(
                key: const Key('admin_empresas_nueva'),
                label: 'Nueva empresa',
                icon: Icons.add,
                onPressed: _ocupada == null && !sinLugar ? _crear : null,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (sinLugar) ...[
            _Aviso(
              key: const Key('admin_empresas_sin_lugar'),
              titulo:
                  'Tu plan permite ${uso.empresas.total} '
                  '${uso.empresas.total == 1 ? 'empresa' : 'empresas'} '
                  'y ya tienes ${uso.empresas.usado}',
              texto: 'Para tener otra, desactiva una o pide a SEVENTRA más empresas para tu plan '
                  'en $correoDeSeventra.',
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (_visibles.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Text(
                _conInactivas ? 'No hay empresas inactivas.' : 'No hay empresas activas.',
                textAlign: TextAlign.center,
                style: AppTypography.body.copyWith(color: colors.textMuted),
              ),
            ),
          for (final empresa in _visibles) ...[
            _Fila(
              key: Key('admin_empresa_${empresa.companyId}'),
              empresa: empresa,
              logotipos: widget.logotipos,
              esLaActiva: empresa.companyId == widget.empresaActivaId,
              puedeDescartar: widget.autoridad.puedeEliminarEmpresas,
              ocupada: _ocupada == empresa.companyId,
              apagada: _ocupada != null && _ocupada != empresa.companyId,
              alDesactivar: () => _desactivar(empresa),
              alReactivar: () => _reactivar(empresa),
              alDescartar: () => _descartar(empresa),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            _conInactivas
                ? 'Una empresa inactiva no se puede abrir y no cuenta en tu plan. Guarda su '
                      'equipo y sus datos: al reactivarla, todo vuelve como estaba.'
                : widget._esDeOtroProducto
                ? 'Las empresas son de toda tu organización: las mismas en Administra y en '
                      'Cumple.'
                : 'Las empresas comparten tu plan: los accesos y los empleados se cuentan '
                      'entre todas.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }

  Future<void> _verQueIncluye(UsoDelPlan uso) => showDialog<void>(
    context: context,
    builder: (_) => _QueIncluye(uso: uso),
  );
}

// ===========================================================================
// El plan, en azul
// ===========================================================================

String _periodoEnPalabras(String? periodo) => switch (periodo) {
  'monthly' || 'mensual' => 'mensual',
  'annual' || 'anual' => 'anual',
  null => '',
  final otro => otro,
};

String _espacio(int bytes) {
  const gb = 1024 * 1024 * 1024;
  if (bytes >= gb) {
    final n = bytes / gb;
    return '${n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(1)} GB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
}

String _cifra(int n) {
  final t = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    if (i > 0 && (t.length - i) % 3 == 0) b.write(',');
    b.write(t[i]);
  }
  return b.toString();
}

class _PortadaDelPlan extends StatelessWidget {
  const _PortadaDelPlan({
    required this.uso,
    required this.falloDelUso,
    required this.alVerQueIncluye,
  });

  final UsoDelPlan? uso;
  final Failure? falloDelUso;
  final VoidCallback? alVerQueIncluye;

  @override
  Widget build(BuildContext context) {
    final u = uso;
    final periodo = _periodoEnPalabras(u?.periodo);

    return DecoratedBox(
      key: const Key('admin_empresas_plan'),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: AppColors.tinta.withValues(alpha: 0.22),
            blurRadius: 34,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        child: FondoAzulSeventra(
          anchoDeLaPalomita: 330,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TU PLAN',
                            style: AppTypography.label.copyWith(
                              color: AppColors.sobreAzulRotulo,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            u == null
                                ? 'Tu plan'
                                : 'Plan ${u.nombreDelPlan}${periodo.isEmpty ? '' : ' · $periodo'}',
                            style: AppTypography.heading1.copyWith(color: Colors.white),
                          ),
                          if (u?.termina case final t?)
                            Text(
                              'Vigente hasta el ${fechaCorta(t)}',
                              style: AppTypography.body.copyWith(
                                color: AppColors.sobreAzulTexto,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (alVerQueIncluye != null)
                      OutlinedButton.icon(
                        key: const Key('admin_empresas_que_incluye'),
                        onPressed: alVerQueIncluye,
                        icon: const Icon(Icons.info_outline, size: 18),
                        label: const Text('Qué incluye'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.5)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (u == null)
                  Text(
                    falloDelUso == null
                        ? 'No se pudo leer tu plan.'
                        : 'No se pudo leer tu plan: ${falloDelUso!.message}',
                    style: AppTypography.body.copyWith(color: AppColors.sobreAzulTexto),
                  )
                else
                  LayoutBuilder(
                    builder: (context, c) {
                      final columnas = c.maxWidth > 900 ? 4 : 2;
                      final ancho = (c.maxWidth - (columnas - 1) * AppSpacing.sm) / columnas;
                      return Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final m in _medidores(u))
                            SizedBox(width: ancho, child: m),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _medidores(UsoDelPlan u) {
    final e = u.empleados;
    final usados = e.usado;
    return [
      _Medidor(
        key: const Key('plan_empresas'),
        titulo: 'Empresas',
        usado: _cifra(u.empresas.usado),
        de: _cifra(u.empresas.total),
        parte: u.empresas.total == 0 ? 1 : u.empresas.usado / u.empresas.total,
        nota: u.empresas.lleno
            ? 'ya no queda lugar'
            : u.empresas.quedan == 1
            ? 'te queda 1'
            : 'te quedan ${u.empresas.quedan}',
        alerta: u.empresas.lleno,
      ),
      _Medidor(
        key: const Key('plan_accesos'),
        titulo: 'Accesos',
        usado: _cifra(u.accesos.usado),
        de: _cifra(u.accesos.total),
        parte: u.accesos.total == 0 ? 1 : u.accesos.usado / u.accesos.total,
        nota: 'personas que pueden entrar',
        alerta: u.accesos.lleno,
      ),
      _Medidor(
        key: const Key('plan_empleados'),
        titulo: 'Empleados activos',
        usado: usados == null ? '—' : _cifra(usados),
        de: _cifra(e.total),
        parte: usados == null || e.total == 0 ? 0 : usados / e.total,
        nota: usados == null
            ? 'todavía no se cuentan'
            : usados > e.total
            ? 'te pasaste por ${_cifra(usados - e.total)}'
            : e.total - usados == 1
            ? 'te queda 1'
            : 'te quedan ${_cifra(e.total - usados)}',
        alerta: usados != null && usados >= e.total * 0.9,
      ),
      _Medidor(
        key: const Key('plan_espacio'),
        titulo: 'Espacio',
        usado: _espacio(u.espacioBytes),
        nota: 'contratados, para archivos y fotos',
      ),
    ];
  }
}

/// EL PLAN DE CUMPLE, EN VERDE (aprobado el 23-dic-2026): «TU PLAN DE CUMPLE · Cumple
/// Esencial · mensual» y un recuadro por capacidad. Mientras Cumple no mida el uso, cada
/// recuadro dice lo contratado; cuando lo mida, «6 de 10» con su barra.
class _PortadaDeCumple extends StatelessWidget {
  const _PortadaDeCumple({required this.plan, required this.fallo});

  final PlanDeProducto? plan;
  final Failure? fallo;

  static const _verdeClaro = Color(0xFF2FA060);
  static const _verde = Color(0xFF1E7F45);
  static const _verdeHondo = Color(0xFF0E4428);

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final periodo = _periodoEnPalabras(p?.periodo);

    return Container(
      key: const Key('admin_empresas_plan_cumple'),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_verdeClaro, _verde, _verdeHondo],
          stops: [0, 0.45, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: _verde.withValues(alpha: 0.28),
            blurRadius: 34,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TU PLAN DE CUMPLE',
            style: AppTypography.label.copyWith(color: const Color(0xFFCFF3DD), letterSpacing: 1.1),
          ),
          const SizedBox(height: 4),
          Text(
            p == null ? 'Tu plan de Cumple' : '${p.planNombre}${periodo.isEmpty ? '' : ' · $periodo'}',
            key: const Key('plan_cumple_nombre'),
            style: AppTypography.heading1.copyWith(color: Colors.white),
          ),
          const SizedBox(height: AppSpacing.md),
          if (p == null)
            Text(
              _sinPlan(fallo),
              key: const Key('plan_cumple_sin_plan'),
              style: AppTypography.body.copyWith(color: const Color(0xFFE3F6EA)),
            )
          else
            LayoutBuilder(
              builder: (context, c) {
                final columnas = c.maxWidth > 900 ? 3 : (c.maxWidth > 520 ? 2 : 1);
                final ancho = (c.maxWidth - (columnas - 1) * AppSpacing.sm) / columnas;
                return Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final cap in p.capacidades)
                      SizedBox(
                        width: ancho,
                        child: _MedidorDeCumple(key: Key('plan_cumple_${cap.clave}'), capacidad: cap),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  /// Por qué no hay plan, en palabras: sin Cumple contratado es un dato, no un error.
  static String _sinPlan(Failure? fallo) {
    if (fallo is ApiHttpFailure && fallo.codigo == 'producto_sin_plan') {
      return 'Tu organización todavía no tiene un plan de Cumple. Escríbenos a '
          '$correoDeSeventra para contratarlo.';
    }
    return fallo == null
        ? 'No se pudo leer tu plan de Cumple.'
        : 'No se pudo leer tu plan de Cumple: ${fallo.message}';
  }
}

/// Un recuadro de vidrio sobre el verde: «Proveedores vigilados · 10 contratados».
class _MedidorDeCumple extends StatelessWidget {
  const _MedidorDeCumple({required this.capacidad, super.key});

  final CapacidadDelPlan capacidad;

  @override
  Widget build(BuildContext context) {
    final c = capacidad;
    final uso = c.uso;
    final contratado = c.esEspacio ? _espacio(c.contratado) : _cifra(c.contratado);
    final parte = uso == null || c.contratado == 0 ? null : uso / c.contratado;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.nombre, style: AppTypography.body.copyWith(color: const Color(0xFFE3F6EA))),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: uso == null || c.esEspacio
                    ? [
                        TextSpan(text: contratado),
                        if (!c.esEspacio)
                          const TextSpan(
                            text: '  contratados',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                          ),
                      ]
                    : [
                        TextSpan(text: _cifra(uso)),
                        TextSpan(
                          text: '  de $contratado',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                        ),
                      ],
              ),
              style: AppTypography.heading1.copyWith(
                color: Colors.white,
                fontSize: 28,
                fontFeatures: AppTypography.dataFeatures,
              ),
            ),
          ),
          if (parte != null && !c.esEspacio) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(5)),
              child: LinearProgressIndicator(
                value: parte.clamp(0, 1).toDouble(),
                minHeight: 7,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                valueColor: const AlwaysStoppedAnimation(Colors.white),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            c.esEspacio
                ? 'para expedientes y evidencias'
                : uso == null
                ? 'lo que incluye tu plan'
                : uso >= c.contratado
                ? 'ya no queda lugar'
                : 'te quedan ${_cifra(c.contratado - uso)}',
            style: AppTypography.caption.copyWith(color: const Color(0xFFE3F6EA)),
          ),
        ],
      ),
    );
  }
}

/// Un recuadro de vidrio sobre el azul: «Empresas · 2 de 3 · te queda 1».
class _Medidor extends StatelessWidget {
  const _Medidor({
    required this.titulo,
    required this.usado,
    required this.nota,
    this.de,
    this.parte,
    this.alerta = false,
    super.key,
  });

  final String titulo;
  final String usado;
  final String? de;

  /// De 0 a 1; nula, sin barra (el espacio, que no se mide).
  final double? parte;
  final String nota;
  final bool alerta;

  static const _ambar = Color(0xFFF6C66B);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.11),
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: AppTypography.body.copyWith(color: AppColors.sobreAzulTexto)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: usado),
                if (de != null)
                  TextSpan(
                    text: '  de $de',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                  ),
              ],
            ),
            style: AppTypography.heading1.copyWith(
              color: Colors.white,
              fontSize: 28,
              fontFeatures: AppTypography.dataFeatures,
            ),
          ),
        ),
        if (parte != null) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(5)),
            child: LinearProgressIndicator(
              value: parte!.clamp(0, 1).toDouble(),
              minHeight: 7,
              backgroundColor: Colors.white.withValues(alpha: 0.19),
              valueColor: AlwaysStoppedAnimation(alerta ? _ambar : Colors.white),
            ),
          ),
          const SizedBox(height: 6),
        ],
        Text(nota, style: AppTypography.caption.copyWith(color: AppColors.sobreAzulTexto)),
      ],
    ),
  );
}

// ===========================================================================
// Activas e inactivas, cada una en su pestaña
// ===========================================================================

class _Pestanas extends StatelessWidget {
  const _Pestanas({
    required this.activas,
    required this.inactivas,
    required this.enInactivas,
    required this.alElegir,
  });

  final int activas;
  final int inactivas;
  final bool enInactivas;
  final ValueChanged<bool> alElegir;

  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(
    key: const Key('admin_empresas_pestanas'),
    showSelectedIcon: false,
    segments: [
      ButtonSegment(
        value: false,
        label: Text('Activas · $activas', key: const Key('admin_empresas_activas')),
      ),
      ButtonSegment(
        value: true,
        label: Text('Inactivas · $inactivas', key: const Key('admin_empresas_ver_inactivas')),
      ),
    ],
    selected: {enInactivas},
    onSelectionChanged: (s) => alElegir(s.first),
  );
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.titulo, required this.texto, super.key});

  final String titulo;
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: AppColors.warningBgLight,
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      border: Border.all(color: const Color(0xFFF0CF98)),
    ),
    child: Row(
      children: [
        const Icon(Icons.info_outline, color: AppColors.warningTextLight),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: AppTypography.bodyStrong.copyWith(color: AppColors.warningTextLight),
              ),
              Text(texto, style: AppTypography.body.copyWith(color: AppColors.neutral700)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Una empresa en la lista de administración.
class _Fila extends StatelessWidget {
  const _Fila({
    required this.empresa,
    required this.logotipos,
    required this.esLaActiva,
    required this.puedeDescartar,
    required this.ocupada,
    required this.apagada,
    required this.alDesactivar,
    required this.alReactivar,
    required this.alDescartar,
    super.key,
  });

  final EmpresaAdministrada empresa;
  final LogotiposDeEmpresa logotipos;
  final bool esLaActiva;
  final bool puedeDescartar;
  final bool ocupada;
  final bool apagada;
  final VoidCallback alDesactivar;
  final VoidCallback alReactivar;
  final VoidCallback alDescartar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final muted = AppTypography.body.copyWith(color: colors.textMuted);
    final empleados = empresa.empleadosActivos;
    final cuando = empresa.desactivadaEl;

    Widget dato(IconData icono, String texto) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icono, size: 17, color: colors.textMuted),
        const SizedBox(width: 5),
        // FLEXIBLE: en un celular «desactivada el … por …» no cabe en una línea, y
        // sin esto se sale de la tarjeta en vez de bajar de renglón.
        Flexible(child: Text(texto, style: muted)),
      ],
    );

    return Opacity(
      opacity: apagada ? 0.5 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.all(Radius.circular(18)),
          border: Border.all(
            color: esLaActiva ? colors.accent : colors.borderSubtle,
            width: esLaActiva ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                RecuadroDeLogotipo(
                  companyId: empresa.companyId,
                  nombre: empresa.nombre,
                  logotipos: logotipos,
                  lado: 52,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(empresa.nombre, style: AppTypography.heading3),
                          if (empresa.estaActiva)
                            const RisegStatusBadge(
                              label: 'Activa',
                              tone: RisegStatusTone.success,
                            )
                          else
                            const RisegStatusBadge(
                              label: 'Inactiva',
                              tone: RisegStatusTone.neutral,
                              icon: Icons.pause_circle_outline,
                            ),
                          if (esLaActiva)
                            const RisegStatusBadge(
                              label: 'Estás en ésta',
                              tone: RisegStatusTone.info,
                            ),
                        ],
                      ),
                      // LA RAZÓN SOCIAL SE OMITE CUANDO NO HAY: ausencia nunca es cero.
                      if (empresa.razonSocial != null) Text(empresa.razonSocial!, style: muted),
                      const SizedBox(height: 4),
                      // LA FECHA DE ALTA SE QUEDA: «Descartar» existe para las empresas
                      // creadas por error, y saber cuándo nació cada una es lo que permite
                      // reconocer a esa.
                      Wrap(
                        spacing: AppSpacing.md,
                        runSpacing: 2,
                        children: [
                          dato(
                            Icons.key_outlined,
                            empresa.estaActiva
                                ? (empresa.accesos == 1 ? '1 acceso' : '${empresa.accesos} accesos')
                                : (empresa.accesos == 1
                                      ? '1 acceso guardado'
                                      : '${empresa.accesos} accesos guardados'),
                          ),
                          if (empleados != null)
                            dato(
                              Icons.people_outline,
                              empresa.estaActiva
                                  ? (empleados == 1
                                        ? '1 empleado activo'
                                        : '${_cifra(empleados)} empleados activos')
                                  : (empleados == 1 ? '1 empleado' : '${_cifra(empleados)} empleados'),
                            ),
                          dato(Icons.calendar_today_outlined, 'creada el ${fechaCorta(empresa.creada)}'),
                          if (!empresa.estaActiva && cuando != null)
                            dato(Icons.block, 'desactivada el ${fechaCorta(cuando)}'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (ocupada)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                else ...[
                  if (!empresa.estaActiva)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs),
                      child: RisegButton(
                        key: Key('admin_reactivar_${empresa.companyId}'),
                        label: 'Reactivar',
                        icon: Icons.restore,
                        variant: RisegButtonVariant.secondary,
                        onPressed: apagada ? null : alReactivar,
                      ),
                    ),
                  _Menu(
                    empresa: empresa,
                    esLaActiva: esLaActiva,
                    puedeDescartar: puedeDescartar,
                    habilitado: !apagada,
                    alDesactivar: alDesactivar,
                    alReactivar: alReactivar,
                    alDescartar: alDescartar,
                  ),
                ],
              ],
            ),
            // QUIÉN LA DESACTIVÓ, CUÁNDO Y POR QUÉ: es lo primero que se pregunta quien
            // encuentra una empresa apagada.
            if (!empresa.estaActiva && empresa.motivoDeDesactivacion != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                key: Key('admin_historia_${empresa.companyId}'),
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.surfaceSunken,
                  borderRadius: const BorderRadius.all(Radius.circular(12)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.history, color: colors.textMuted),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              if (empresa.desactivadaPor != null)
                                '${empresa.desactivadaPor} la desactivó'
                              else
                                'Se desactivó',
                              if (cuando != null) 'el ${fechaCorta(cuando)}',
                            ].join(' '),
                            style: AppTypography.bodyStrong,
                          ),
                          Text('Motivo: «${empresa.motivoDeDesactivacion}»', style: muted),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// «Qué incluye tu plan»: lo del plan, lo adicional, el total y lo que se usa.
class _QueIncluye extends StatelessWidget {
  const _QueIncluye({required this.uso});

  final UsoDelPlan uso;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final e = uso.empleados;
    final margen = e.margenEnPuntosBase / 100;
    final margenTexto = margen == margen.roundToDouble()
        ? margen.toStringAsFixed(0)
        : margen.toStringAsFixed(1);

    TableRow fila(List<String> c, {bool cabeza = false}) => TableRow(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.borderSubtle)),
      ),
      children: [
        for (var i = 0; i < c.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            child: Text(
              c[i],
              textAlign: i == 0 ? TextAlign.left : TextAlign.right,
              style: cabeza
                  ? AppTypography.label.copyWith(color: colors.textMuted)
                  : i == 0
                  ? AppTypography.bodyStrong
                  : AppTypography.body,
            ),
          ),
      ],
    );

    String n(int v) => v == 0 ? '—' : _cifra(v);

    return AlertDialog(
      key: const Key('admin_empresas_dialogo_plan'),
      title: Text('Plan ${uso.nombreDelPlan}'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (uso.desde case final d?)
                Text('Desde el ${fechaCorta(d)}', style: AppTypography.body.copyWith(color: colors.textMuted)),
              const SizedBox(height: AppSpacing.sm),
              Table(
                columnWidths: const {0: FlexColumnWidth(2)},
                children: [
                  fila(['QUÉ', 'EL PLAN', 'ADICIONAL', 'TOTAL', 'USAS'], cabeza: true),
                  fila([
                    'Empresas',
                    _cifra(uso.empresas.incluido),
                    n(uso.empresas.adicional),
                    _cifra(uso.empresas.total),
                    _cifra(uso.empresas.usado),
                  ]),
                  fila([
                    'Accesos',
                    _cifra(uso.accesos.incluido),
                    n(uso.accesos.adicional),
                    _cifra(uso.accesos.total),
                    _cifra(uso.accesos.usado),
                  ]),
                  fila([
                    'Empleados activos',
                    _cifra(e.incluido),
                    n(e.adicional),
                    _cifra(e.total),
                    e.usado == null ? '—' : _cifra(e.usado!),
                  ]),
                  fila(['Espacio', '', '', _espacio(uso.espacioBytes), '—']),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Los empleados se cuentan entre todas tus empresas. Si pasas de '
                '${_cifra(e.total)}, nada se bloquea: tienes un margen de $margenTexto % y '
                'SEVENTRA te avisa para ajustar tu plan. Las empresas y los accesos sí '
                'tienen tope.',
                style: AppTypography.body.copyWith(color: colors.textMuted),
              ),
              if (uso.modulos.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text('MÓDULOS', style: AppTypography.label.copyWith(color: colors.textMuted)),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final m in uso.modulos)
                      RisegStatusBadge(label: m, tone: RisegStatusTone.info),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              // SELECCIONABLE: el correo se copia, no se transcribe.
              const SelectableText(
                '¿Necesitas más empresas, accesos, empleados o espacio? Pídelo a SEVENTRA '
                'en $correoDeSeventra. Aquí no se piden datos de tarjeta.',
                key: Key('admin_empresas_pidelo'),
                style: AppTypography.body,
              ),
            ],
          ),
        ),
      ),
      actions: [
        RisegButton(label: 'Listo', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

/// El menú de la fila: **sólo lo que aplica**, y cuando algo no aplica se dice por qué.
///
/// Un elemento deshabilitado sin explicación obliga a adivinar; uno ausente obliga a
/// buscarlo. Con el motivo escrito, ni una cosa ni la otra.
class _Menu extends StatelessWidget {
  const _Menu({
    required this.empresa,
    required this.esLaActiva,
    required this.puedeDescartar,
    required this.habilitado,
    required this.alDesactivar,
    required this.alReactivar,
    required this.alDescartar,
  });

  final EmpresaAdministrada empresa;
  final bool esLaActiva;
  final bool puedeDescartar;
  final bool habilitado;
  final VoidCallback alDesactivar;
  final VoidCallback alReactivar;
  final VoidCallback alDescartar;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    key: Key('admin_menu_${empresa.companyId}'),
    enabled: habilitado,
    tooltip: 'Más acciones',
    icon: const Icon(Icons.more_vert),
    onSelected: (accion) => accion(),
    itemBuilder: (_) => [
      if (empresa.estaActiva)
        PopupMenuItem<VoidCallback>(
          value: alDesactivar,
          // LA EMPRESA EN LA QUE SE ESTÁ TRABAJANDO NO SE OFRECE DESACTIVAR: dejarse
          // fuera a uno mismo de un clic no es una decisión, es un accidente. Y el
          // servidor tampoco lo impide, así que la defensa es ésta.
          enabled: !esLaActiva,
          child: Text(
            esLaActiva
                ? 'Desactivar — cambia de empresa primero'
                : 'Desactivar',
          ),
        )
      else
        PopupMenuItem<VoidCallback>(
          value: alReactivar,
          child: const Text('Reactivar'),
        ),

      // DESCARTAR SÓLO PARA EL OWNER. Si no puede, no aparece: un elemento que siempre
      // responde «no tienes autoridad» es ruido.
      if (puedeDescartar)
        PopupMenuItem<VoidCallback>(
          value: alDescartar,
          enabled: !esLaActiva,
          child: Text(
            esLaActiva
                ? 'Descartar — cambia de empresa primero'
                : 'Descartar…',
          ),
        ),
    ],
  );
}

/// Lo que se escribe en un diálogo, **mutable y compartido** con `onConfirm`.
///
/// Es la forma que ya usa `dialogo_de_choque.dart`: `RisegDialog.showForm` construye el
/// marco —título, botones, foco atrapado y el cierre completo de la ruta— y el contenido
/// escribe aquí. Montar un `AlertDialog` propio habría dejado esta pantalla fuera de
/// todo eso, que es justo lo que `RisegDialog` existe para no repetir.
class _LoEscrito {
  String nombre = '';
  String razonSocial = '';
  String rfc = '';
  String? errorDelRfc;
  String motivo = '';
  String confirmacion = '';
}

/// El alta: nombre comercial y, si se quiere, razón social.
Future<_LoEscrito?> _pedirAlta(BuildContext context, {String? nota}) {
  final escrito = _LoEscrito();

  return RisegDialog.showForm<_LoEscrito>(
    context: context,
    title: 'Nueva empresa',
    confirmLabel: 'Crear',
    cancelLabel: 'Cancelar',
    contentBuilder: (_) => _FormularioDeAlta(escrito: escrito, nota: nota),
    // NULO DEJA EL DIÁLOGO ABIERTO con el error bajo el RFC: cerrarlo obligaría a
    // escribir todo otra vez por una letra.
    onConfirm: () async {
      escrito.errorDelRfc = CamposDeAltaDeEmpresa.problemaDelRfc(escrito.rfc);
      return escrito.errorDelRfc == null ? escrito : null;
    },
  );
}

/// El contenido del diálogo de alta.
///
/// Los campos son los de [CamposDeAltaDeEmpresa], **compartidos con la pantalla de la
/// primera empresa (E3)**: lo único que este envoltorio añade es el ancho del diálogo,
/// que es una decisión del diálogo y no de los campos.
class _FormularioDeAlta extends StatelessWidget {
  const _FormularioDeAlta({required this.escrito, this.nota});

  final _LoEscrito escrito;
  final String? nota;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 420,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CamposDeAltaDeEmpresa(
          alEscribirNombre: (v) => escrito.nombre = v,
          alEscribirRazonSocial: (v) => escrito.razonSocial = v,
          alEscribirRfc: (v) => escrito.rfc = v,
          errorDelRfc: escrito.errorDelRfc,
        ),
        if (nota != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            nota!,
            key: const Key('admin_empresas_nota_del_alta'),
            style: AppTypography.caption.copyWith(color: context.colors.textMuted),
          ),
        ],
      ],
    ),
  );
}

/// El motivo, y para descartar también el nombre escrito.
Future<_LoEscrito?> _pedirMotivo(
  BuildContext context, {
  required String titulo,
  required String cuerpo,
  required String accion,
  String? nombreAEscribir,
}) {
  final escrito = _LoEscrito();

  return RisegDialog.showForm<_LoEscrito>(
    context: context,
    title: titulo,
    confirmLabel: accion,
    cancelLabel: 'Cancelar',
    // DESTRUCTIVO SÓLO CUANDO PIDE EL NOMBRE, o sea al descartar: desactivar se
    // deshace, y pintarlo en rojo igualaría dos cosas que no son iguales.
    destructive: nombreAEscribir != null,
    contentBuilder: (_) => _FormularioDeMotivo(
      escrito: escrito,
      cuerpo: cuerpo,
      nombreAEscribir: nombreAEscribir,
    ),
    onConfirm: () async => escrito,
  );
}

class _FormularioDeMotivo extends StatefulWidget {
  const _FormularioDeMotivo({
    required this.escrito,
    required this.cuerpo,
    this.nombreAEscribir,
  });

  final _LoEscrito escrito;
  final String cuerpo;
  final String? nombreAEscribir;

  @override
  State<_FormularioDeMotivo> createState() => _FormularioDeMotivoState();
}

class _FormularioDeMotivoState extends State<_FormularioDeMotivo> {
  final _motivo = TextEditingController();
  final _confirmacion = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    _confirmacion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.cuerpo, style: AppTypography.body),
          const SizedBox(height: AppSpacing.md),
          RisegTextField(
            key: const Key('motivo'),
            label: 'Motivo',
            controller: _motivo,
            autofocus: true,
            onChanged: (v) => widget.escrito.motivo = v,
          ),
          Text(
            'Queda en la auditoría, con tu nombre y la fecha.',
            style: AppTypography.caption.copyWith(color: colors.textMuted),
          ),
          if (widget.nombreAEscribir != null) ...[
            const SizedBox(height: AppSpacing.md),

            // ⚠️ EL NOMBRE VA EN NEGRITAS Y SIN COMILLAS, y no es estética. La primera
            // versión ponía «Escribe «X» para confirmar» en la etiqueta del campo, y
            // alguien copió el texto **con las comillas angulares dentro** — que es lo
            // natural si lo que se ve es el nombre entrecomillado— y se rechazó.
            //
            // Las comillas eran mías, no del nombre de la empresa. Así que se quitan de
            // la vista y el nombre se destaca por el peso de la letra.
            Text.rich(
              TextSpan(
                style: AppTypography.body.copyWith(color: colors.textPrimary),
                children: [
                  const TextSpan(text: 'Escribe el nombre de la empresa, '),
                  TextSpan(
                    text: widget.nombreAEscribir,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: ', para confirmar:'),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            RisegTextField(
              key: const Key('nombre_a_escribir'),
              label: 'Nombre de la empresa',
              controller: _confirmacion,
              onChanged: (v) => widget.escrito.confirmacion = v,
            ),
          ],
        ],
      ),
    );
  }
}

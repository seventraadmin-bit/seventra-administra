import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system_web.dart';
import '../../../../core/direcciones/campos_de_domicilio.dart';
import '../../../../core/direcciones/seccion_de_domicilio.dart';
import '../../../../core/fechas/dia_de_negocio.dart';
import '../../../../core/trabajo_sin_guardar/declara_su_trabajo_sin_guardar.dart';
import '../../../../core/trabajo_sin_guardar/guardia_de_salida.dart';
import '../datos/contratos_repositorio_http.dart';
import '../datos/servicios_repositorio_http.dart';
import '../modelos/servicio.dart';

/// Captura un **servicio nuevo dentro del asistente del contrato** (C7-1, paso 2) y lo
/// devuelve **sin guardarlo**.
///
/// ## 🔑 NO ESCRIBE NADA, y es a propósito
///
/// El servicio nace **en la misma petición que el contrato** —el alta completa de C7-0 ya
/// acepta servicios nuevos—, así que si algo falla no queda un servicio suelto sin contrato.
/// Lo que este diálogo hace es pedir lo mismo que el alta de un servicio: nombre, tipo,
/// fecha de inicio y **el domicilio operativo, que es obligatorio**. Las reglas del servidor
/// llegan, si las hay, con el paso y el nombre del servicio.
///
/// El cliente no se pregunta: es el del contrato.
Future<NuevoServicioDelAlta?> mostrarServicioNuevo(
  BuildContext context, {
  required ServiciosRepositorioHttp servicios,
  required String empresaId,
  required DiaDeNegocio inicioPropuesto,
  required GuardiaDeSalida guardia,
}) => showDialog<NuevoServicioDelAlta>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogoDeServicioNuevo(
    servicios: servicios,
    empresaId: empresaId,
    inicioPropuesto: inicioPropuesto,
    guardia: guardia,
  ),
);

/// Las llaves de este formulario, para las pruebas.
class ClavesDeServicioNuevo {
  const ClavesDeServicioNuevo();

  Key get nombre => const Key('servicio-nuevo-nombre');
  Key get tipo => const Key('servicio-nuevo-tipo');
  Key get agregar => const Key('servicio-nuevo-agregar');
}

const ClavesDeServicioNuevo clavesDeServicioNuevo = ClavesDeServicioNuevo();

class _DialogoDeServicioNuevo extends StatefulWidget {
  const _DialogoDeServicioNuevo({
    required this.servicios,
    required this.empresaId,
    required this.inicioPropuesto,
    required this.guardia,
  });

  final ServiciosRepositorioHttp servicios;
  final String empresaId;
  final DiaDeNegocio inicioPropuesto;
  final GuardiaDeSalida guardia;

  @override
  State<_DialogoDeServicioNuevo> createState() => _DialogoDeServicioNuevoState();
}

class _DialogoDeServicioNuevoState extends State<_DialogoDeServicioNuevo>
    with DeclaraSuTrabajoSinGuardar<_DialogoDeServicioNuevo> {
  final _nombre = TextEditingController();
  final _observaciones = TextEditingController();
  final _domicilio = CamposDeDomicilio();

  late DiaDeNegocio? _inicio = widget.inicioPropuesto;
  String? _tipoId;

  /// Nulo es «todavía no llegaron»; vacío, «no hay ninguno activo».
  List<TipoDeServicio>? _tipos;

  Map<String, String> _faltantes = const {};

  @override
  GuardiaDeSalida get guardia => widget.guardia;

  @override
  String get queSePierde => 'el servicio nuevo';

  @override
  bool get hayCambiosSinGuardar =>
      _nombre.text.trim().isNotEmpty ||
      _observaciones.text.trim().isNotEmpty ||
      _domicilio.hayAlgo ||
      _tipoId != null;

  @override
  void initState() {
    super.initState();
    _cargarTipos();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _observaciones.dispose();
    _domicilio.dispose();
    super.dispose();
  }

  Future<void> _cargarTipos() async {
    // TODOS Y NO LOS USADOS: un tipo recién creado tiene que poder elegirse para el primer
    // servicio que lo use. Igual que el alta de un servicio.
    final tipos = await widget.servicios.tipos(widget.empresaId, usados: null);

    if (!mounted) return;

    setState(() {
      _tipos = tipos.when(
        ok: (t) => [
          for (final x in t)
            if (x.estaActivo) x,
        ],
        failure: (_) => const [],
      );
      if (_tipos!.length == 1) _tipoId = _tipos!.first.id;
    });
  }

  void _agregar() {
    final tipoId = _tipoId;
    final inicio = _inicio;

    // LO QUE FALTA, COMPLETO Y EN SU CAMPO: las mismas palabras que el alta de un servicio.
    final faltantes = <String, String>{
      if (_nombre.text.trim().isEmpty) 'name': 'Falta el nombre del servicio.',
      if (tipoId == null) 'serviceTypeId': 'Falta el tipo de servicio.',
      if (inicio == null) 'startedOn': 'Falta la fecha de inicio del servicio.',
      ..._domicilio.faltantesSiendoObligatorio,
    };

    if (faltantes.isNotEmpty) {
      setState(() => _faltantes = faltantes);

      return;
    }

    final observaciones = _observaciones.text.trim();

    Navigator.of(context).pop(
      NuevoServicioDelAlta(
        nombre: _nombre.text.trim(),
        tipoDeServicioId: tipoId!,
        inicio: inicio!,
        domicilio: _domicilio.direccion!.aJson(),
        observaciones: observaciones.isEmpty ? null : observaciones,
      ),
    );
  }

  Future<void> _cancelar() async {
    if (hayCambiosSinGuardar) {
      final salir = await RisegDialog.showConfirmation(
        context: context,
        title: '¿Descartar el servicio nuevo?',
        message: 'Se pierde lo que escribiste de este servicio. El contrato sigue igual.',
        confirmLabel: 'Descartar',
        cancelLabel: 'Seguir capturando',
        destructive: true,
      );

      if (salir != true || !mounted) return;
    }

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tipos = _tipos;

    return AlertDialog(
      title: const Text('Servicio nuevo para este contrato'),
      content: SizedBox(
        width: 720,
        child: tipos == null
            ? const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              )
            : tipos.isEmpty
            ? Text(
                'Primero hace falta un tipo de servicio activo, como «Vigilancia fija» o '
                '«Rondín». Créalo en Comercial › Tipos de servicio y vuelve: lo capturado '
                'en el contrato sigue aquí.',
                style: AppTypography.body.copyWith(color: context.colors.textMuted),
              )
            : SingleChildScrollView(child: _formulario(tipos)),
      ),
      actions: [
        TextButton(onPressed: _cancelar, child: const Text('Cancelar')),
        if (tipos != null && tipos.isNotEmpty)
          FilledButton(
            key: clavesDeServicioNuevo.agregar,
            onPressed: _agregar,
            child: const Text('Agregar al contrato'),
          ),
      ],
    );
  }

  Widget _formulario(List<TipoDeServicio> tipos) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Se da de alta al guardar el contrato, en la misma operación: si algo falla, no '
        'queda ni el contrato ni el servicio.',
        style: AppTypography.caption.copyWith(color: context.colors.textMuted),
      ),
      const SizedBox(height: AppSpacing.md),
      RisegCuadricula(
        celdas: [
          RisegCelda.media(
            RisegTextField(
              key: clavesDeServicioNuevo.nombre,
              label: 'Nombre del servicio',
              controller: _nombre,
              autofocus: true,
              errorText: _faltantes['name'],
              helperText: 'Como lo reconoce la operación.',
              onChanged: (_) => setState(() {}),
            ),
          ),
          RisegCelda.media(
            RisegSelect<String?>(
              key: clavesDeServicioNuevo.tipo,
              label: 'Tipo de servicio',
              value: _tipoId,
              errorText: _faltantes['serviceTypeId'],
              items: [
                for (final t in tipos) RisegSelectItem(value: t.id, label: t.nombre),
              ],
              onChanged: (v) => setState(() => _tipoId = v),
            ),
          ),
          RisegCelda.media(
            RisegDateField(
              label: 'Fecha de inicio del servicio',
              value: _inicio?.comoFechaLocal,
              errorText: _faltantes['startedOn'],
              helperText: 'Se propone el primer día del contrato.',
              onChanged: (v) => setState(() => _inicio = DiaDeNegocio.deFechaLocal(v)),
              alLimpiar: () => setState(() => _inicio = null),
            ),
          ),
          RisegCelda.media(
            RisegTextField(
              label: 'Observaciones',
              controller: _observaciones,
              helperText: 'Opcional.',
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      const Text('Domicilio operativo', style: AppTypography.bodyStrong),
      const SizedBox(height: AppSpacing.xs),
      SeccionDeDomicilio(
        titulo: '',
        campos: _domicilio,
        habilitado: true,
        erroresPorCampo: _faltantes,
        descripcion: '',
      ),
    ],
  );
}

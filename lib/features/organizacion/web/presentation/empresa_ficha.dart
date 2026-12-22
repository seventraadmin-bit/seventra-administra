import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../../../core/design_system/design_system_web.dart';
import '../../../finanzas/web/presentation/piezas_de_finanzas.dart';
import '../../domain/usecases/lineas_de_domicilio_fiscal.dart';
import '../modelos/color_de_documentos.dart';
import '../modelos/expediente.dart';
import 'piezas_de_organizacion.dart';

/// La ficha de la empresa, **con la forma en que sus datos se entregan**.
///
/// ## Por qué tiene la forma de la tarjeta fiscal
///
/// Porque es para lo que se usa. Lo que alguien hace a diario con esta pantalla no es
/// editar el RFC: es **leerlo para dárselo a quien va a facturar**. El escritorio ya lo
/// había entendido y tenía una «tarjeta fiscal» con su formato propio; aquí la ficha
/// **es** ese formato, en pantalla, con el logotipo arriba.
///
/// Y el formato no se reinventa: las cinco líneas del domicilio salen de
/// [lineasDeDomicilioFiscal], que el escritorio declara «única fuente de este formato
/// para no tener 3 formatos ligeramente distintos entre pantalla, PDF y portapapeles».
/// Ahora son cuatro salidas y el argumento sólo se hace más fuerte.
///
/// ## La portada azul (etapa 15)
///
/// El dueño dijo que Organización «descuadraba» con el resto del sistema, y tenía
/// razón: era la única pantalla de entrada sin la portada azul que abren Finanzas y
/// Empresas y plan. Ahora abre igual —logo, nombre, razón social y RFC, y cuánto hay
/// de cada cosa— y los datos van debajo en tarjetas blancas, cada uno con su ⧉.
///
/// ## De sólo lectura, y sin notas de permiso
///
/// Quien no puede editar **ve la ficha completa**: es la identidad de su empresa, no un
/// dato reservado. Lo que no ve es «Editar», y el color de sus documentos lo ve sin
/// poder cambiarlo.
///
/// **Y aquí no van notas de «te falta tal permiso»**, al contrario que en el
/// formulario: nadie está intentando editar, así que una nota de permiso sería la
/// respuesta a una pregunta que no se hizo.
class EmpresaFicha extends StatelessWidget {
  const EmpresaFicha({
    required this.expediente,
    required this.regimenes,
    required this.logotipo,
    required this.logotipoFallo,
    required this.puedeEditar,
    required this.onEditar,
    required this.onReintentarLogotipo,
    this.onVolverALaLista,
    this.cifras = const [],
    this.alElegirColorDeDocumentos,
    super.key,
  });

  final ExpedienteDeEmpresa expediente;

  /// El catálogo del SAT, **para decir el régimen con su descripción**.
  ///
  /// ⚠️ **EL EXPEDIENTE SÓLO TRAE EL CÓDIGO**, y un «601» a secas no le dice nada a
  /// nadie: quien recibe la tarjeta fiscal necesita «601 · General de Ley Personas
  /// Morales», que es como lo pide el SAT y como lo enseña el escritorio. Se vio en
  /// pantalla el 21 de octubre de 2026.
  ///
  /// Vacío mientras el catálogo no haya llegado, y entonces se enseña el código solo:
  /// es lo único que se sabe, y esconder el dato por no tener su descripción sería
  /// peor.
  final List<RegimenFiscal> regimenes;

  /// Los bytes del logotipo, o **nulo si la empresa no tiene**.
  final Uint8List? logotipo;

  /// Si el logotipo **no se pudo traer**.
  ///
  /// ⚠️ **NO ES LO MISMO QUE NO TENER LOGOTIPO**, y confundirlos haría pensar que se
  /// perdió. Sin logotipo, la presentación es tipográfica y no se dice nada; con un
  /// fallo, se dice y se ofrece reintentar.
  final bool logotipoFallo;

  final bool puedeEditar;
  final VoidCallback onEditar;
  final VoidCallback onReintentarLogotipo;

  /// Nulo cuando hay una sola empresa: un «‹ Empresas» que lleva a una lista de uno
  /// sería un paso que no decide nada.
  final VoidCallback? onVolverALaLista;

  /// Cuántas sucursales, puestos, áreas y cuentas hay, para los cuadros de la portada.
  ///
  /// **Sólo las que se pudieron leer.** Quien no tiene permiso de ver las cuentas, o una
  /// lista que no cargó, no se pinta con un cero inventado: su cuadro no aparece.
  /// *Ausencia nunca es cero.*
  final List<CifraDeLaEmpresa> cifras;

  /// Guarda el color de los PDF. **Nulo, o sin [puedeEditar], se ve y no se cambia.**
  final Future<void> Function(ColorDeDocumentos)? alElegirColorDeDocumentos;

  @override
  Widget build(BuildContext context) {
    final contacto = expediente.contacto;
    final tieneRepresentante =
        expediente.representanteLegal != null || expediente.eslogan != null;

    final datosFiscales = _DatosFiscales(
      expediente: expediente,
      regimenes: regimenes,
    );

    final aLaDerecha = [
      if (contacto != null && !contacto.estaVacio) _Contacto(contacto: contacto),
      if (tieneRepresentante) _RepresentanteYEslogan(expediente: expediente),
    ];

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        // COLUMNA Y NO LISTA PEREZOSA: son media docena de tarjetas, y así ninguna se
        // desmonta al salir de la vista.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (onVolverALaLista case final volver?) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: _Regreso(onTocar: volver),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

              _Portada(
                expediente: expediente,
                logotipo: logotipo,
                logotipoFallo: logotipoFallo,
                puedeEditar: puedeEditar,
                onEditar: onEditar,
                onReintentarLogotipo: onReintentarLogotipo,
                cifras: cifras,
                onCopiarDatosFiscales: () => _copiar(
                  context,
                  bloqueFiscal(expediente, regimenes),
                  'Datos fiscales copiados.',
                ),
              ),

              // QUÉ FALTA PARA LA TARJETA FISCAL, nombrado. Lo decide el SERVIDOR con
              // `fiscalCardReady`; aquí sólo se nombra lo que está vacío, porque la
              // lista de indispensables es una regla del dominio y dos listas
              // discreparían.
              if (!expediente.tarjetaFiscalLista) ...[
                const SizedBox(height: AppSpacing.lg),
                _LoQueFalta(expediente: expediente),
              ],
              const SizedBox(height: AppSpacing.lg),

              // LOS DATOS FISCALES A LA IZQUIERDA Y LO DEMÁS A LA DERECHA en una
              // pantalla ancha; uno debajo de otro en un celular.
              LayoutBuilder(
                builder: (context, caja) {
                  if (aLaDerecha.isEmpty) return datosFiscales;

                  if (caja.maxWidth < 900) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.lg,
                      children: [datosFiscales, ...aLaDerecha],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.lg,
                    children: [
                      Expanded(flex: 11, child: datosFiscales),
                      Expanded(
                        flex: 9,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: AppSpacing.lg,
                          children: aLaDerecha,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              _TusDocumentos(
                elegido: ColorDeDocumentos.deCodigo(expediente.colorDeDocumentos),
                alElegir: puedeEditar ? alElegirColorDeDocumentos : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _copiar(BuildContext context, String texto, String aviso) {
    Clipboard.setData(ClipboardData(text: texto));
    RisegFeedback.showSuccess(context, aviso);
  }
}

/// Un cuadro de la portada: «Sucursales · 4 · 3 abiertas · 1 cerrada por ahora».
class CifraDeLaEmpresa {
  const CifraDeLaEmpresa({required this.titulo, required this.valor, this.nota});

  final String titulo;
  final String valor;
  final String? nota;
}

/// `601 · General de Ley Personas Morales`, o el código solo si el catálogo no llegó o
/// si el régimen ya no está en él.
///
/// **Un régimen retirado por el SAT sigue nombrándose**: la empresa que lo tenía lo
/// conserva —es la regla del catálogo— así que lo que no se puede hacer es dejar de
/// decirlo porque ya no se pueda elegir.
String? _regimenDe(ExpedienteDeEmpresa expediente, List<RegimenFiscal> regimenes) {
  final codigo = expediente.regimenFiscal;
  if (codigo == null) return null;

  for (final r in regimenes) {
    if (r.codigo == codigo) return r.etiqueta;
  }

  return codigo;
}

/// Las líneas del domicilio fiscal, **del formato único** del escritorio.
List<String> _lineasDelDomicilio(ExpedienteDeEmpresa expediente) {
  final direccion = expediente.direccion;

  return direccion == null
      ? const <String>[]
      : lineasDeDomicilioFiscal(
          calle: direccion.calle,
          numeroExterior: direccion.numeroExterior,
          colonia: direccion.colonia,
          municipio: direccion.municipio,
          estado: direccion.estado,
          codigoPostal: direccion.codigoPostal,
          numeroInterior: direccion.numeroInterior,
          ciudad: direccion.ciudad,
          pais: direccion.pais,
        );
}

/// El bloque entero que copia «Copiar datos fiscales», **con el mismo orden y el mismo
/// formato que la pantalla**.
///
/// Se mudó de la tarjeta de datos fiscales a la portada con su botón, y por eso es una
/// función: el botón ya no vive junto a los datos que copia, y el texto tiene que salir
/// del mismo sitio que lo que se está mirando.
String bloqueFiscal(ExpedienteDeEmpresa expediente, List<RegimenFiscal> regimenes) => [
  if (expediente.razonSocial case final v?) v,
  if (expediente.rfc case final v?) 'RFC: $v',
  // EL MISMO TEXTO QUE LA PANTALLA, con código y descripción: el bloque que se pega
  // en un correo tiene que decir lo mismo que lo que se estaba mirando.
  if (_regimenDe(expediente, regimenes) case final v?) 'Régimen fiscal: $v',
  ..._lineasDelDomicilio(expediente),
].join('\n');

class _Regreso extends StatelessWidget {
  const _Regreso({required this.onTocar});

  final VoidCallback onTocar;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTocar,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.arrow_back, size: 16, color: context.colors.accent),
          const SizedBox(width: AppSpacing.xxs),
          Text(
            'Empresas',
            style: AppTypography.caption.copyWith(color: context.colors.accent),
          ),
        ],
      ),
    ),
  );
}

// ===========================================================================
// La portada azul
// ===========================================================================

/// El logotipo, el nombre, la razón social y el RFC sobre el azul, con «Copiar datos
/// fiscales» y «Editar», y debajo los cuadros de vidrio con lo que hay.
class _Portada extends StatelessWidget {
  const _Portada({
    required this.expediente,
    required this.logotipo,
    required this.logotipoFallo,
    required this.puedeEditar,
    required this.onEditar,
    required this.onReintentarLogotipo,
    required this.cifras,
    required this.onCopiarDatosFiscales,
  });

  final ExpedienteDeEmpresa expediente;
  final Uint8List? logotipo;
  final bool logotipoFallo;
  final bool puedeEditar;
  final VoidCallback onEditar;
  final VoidCallback onReintentarLogotipo;
  final List<CifraDeLaEmpresa> cifras;
  final VoidCallback onCopiarDatosFiscales;

  @override
  Widget build(BuildContext context) {
    // «RAZÓN SOCIAL · RFC X» EN UN RENGLÓN, y sólo lo que haya: un «RFC —» sobre el
    // azul parecería un dato y es un hueco. Lo que falta lo dice el aviso de abajo.
    final debajoDelNombre = [
      if (expediente.razonSocial case final r?) r,
      if (expediente.rfc case final rfc?) 'RFC $rfc',
    ].join(' · ');

    // ⚠️ EN CELULAR EL LOGO VA ARRIBA Y EL NOMBRE DEBAJO, más chico: a lo ancho de un
    // teléfono, logo y nombre de 30 en un renglón partían el nombre a media palabra
    // («SEGURID / AD»), visto en la ronda de la etapa 15.
    Widget identidad({required bool angosta}) {
      final logo = _Logotipo(
        bytes: logotipo,
        fallo: logotipoFallo,
        iniciales: _inicialesDe(expediente.nombre),
      );
      final nombre = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            expediente.nombre,
            style: AppTypography.heading1.copyWith(
              color: Colors.white,
              fontSize: angosta ? 22 : 30,
            ),
          ),
          if (debajoDelNombre.isNotEmpty) TextoClaro(debajoDelNombre),
        ],
      );

      return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const RotuloClaro('Tu empresa'),
        const SizedBox(height: AppSpacing.sm),
        if (angosta) ...[
          logo,
          const SizedBox(height: AppSpacing.sm),
          nombre,
        ] else
          Row(
            children: [
              logo,
              const SizedBox(width: AppSpacing.md),
              Expanded(child: nombre),
            ],
          ),

        // UN FALLO SE DICE Y SE PUEDE REINTENTAR. **No tener logotipo no se dice**: es
        // un estado legítimo y las iniciales ya lo expresan.
        if (logotipoFallo) ...[
          const SizedBox(height: AppSpacing.xs),
          InkWell(
            onTap: onReintentarLogotipo,
            child: Text(
              'No se pudo cargar el logotipo. Reintentar',
              style: AppTypography.caption.copyWith(
                color: AppColors.sobreAzulTexto,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.sobreAzulTexto,
              ),
            ),
          ),
        ],
      ],
    );
    }

    final botones = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        BotonDePortada(
          texto: 'Copiar datos fiscales',
          icono: Icons.copy_all_outlined,
          contorno: true,
          alPulsar: onCopiarDatosFiscales,
        ),
        if (puedeEditar)
          BotonDePortada(
            texto: 'Editar',
            icono: Icons.edit_outlined,
            alPulsar: onEditar,
          ),
      ],
    );

    return PortadaAzul(
      child: LayoutBuilder(
        builder: (context, caja) {
          final ancha = caja.maxWidth >= 760;
          final columnas = caja.maxWidth >= 900
              ? 4
              : caja.maxWidth >= 340
              ? 2
              : 1;
          final anchoDeCuadro =
              (caja.maxWidth - (columnas - 1) * AppSpacing.sm) / columnas;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ⚠️ EN UN CELULAR LOS BOTONES VAN DEBAJO, no al lado: con un nombre
              // comercial largo, una fila con los botones al final se sale de la
              // pantalla. Ya pasó en el encabezado de una sucursal, con 95 px de
              // desbordamiento.
              if (ancha)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: identidad(angosta: false)),
                    const SizedBox(width: AppSpacing.md),
                    botones,
                  ],
                )
              else ...[
                identidad(angosta: caja.maxWidth < 480),
                const SizedBox(height: AppSpacing.md),
                botones,
              ],
              if (cifras.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final c in cifras)
                      SizedBox(
                        width: anchoDeCuadro,
                        child: Vidrio(c.titulo, valor: c.valor, nota: c.nota, grande: true),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Las iniciales para la presentación tipográfica: `RISEG` → `R`, `Seguridad
  /// Privada RISEG` → `SP`.
  static String _inicialesDe(String nombre) {
    final palabras = nombre
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();

    if (palabras.isEmpty) return '—';

    return palabras.length == 1
        ? palabras.first.characters.first.toUpperCase()
        : palabras
              .take(2)
              .map((p) => p.characters.first.toUpperCase())
              .join();
  }
}

/// El logotipo en su recuadro blanco, o las iniciales en su sitio.
///
/// **SOBRE BLANCO SIEMPRE**, también sobre el azul: un PNG con transparencia se diseñó
/// para un documento blanco y sobre otro fondo puede desaparecer.
class _Logotipo extends StatelessWidget {
  const _Logotipo({
    required this.bytes,
    required this.fallo,
    required this.iniciales,
  });

  final Uint8List? bytes;
  final bool fallo;
  final String iniciales;

  static const double _lado = 84;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tipografico = Center(
      child: Text(
        iniciales,
        style: AppTypography.heading1.copyWith(color: colors.accent),
      ),
    );

    return Container(
      width: _lado,
      height: _lado,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.tinta.withValues(alpha: 0.25),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: switch (bytes) {
        final imagen? when !fallo => Image.memory(
          imagen,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => tipografico,
        ),
        _ => tipografico,
      },
    );
  }
}

/// Qué falta para poder entregar la tarjeta fiscal.
class _LoQueFalta extends StatelessWidget {
  const _LoQueFalta({required this.expediente});

  final ExpedienteDeEmpresa expediente;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final falta = [
      if (expediente.razonSocial == null) 'la razón social',
      if (expediente.rfc == null) 'el RFC',
      if (expediente.direccion == null) 'el domicilio fiscal',
    ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.warningBg,
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        border: Border.all(color: colors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: colors.warning),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            // «FALTAN DATOS» OBLIGA A ADIVINAR CUÁL. Se nombran, que es lo que la
            // pantalla del escritorio ya hacía.
            child: Text(
              falta.isEmpty
                  ? 'Para entregar la tarjeta fiscal falta completar el expediente.'
                  : 'Para entregar la tarjeta fiscal '
                        '${falta.length == 1 ? "falta" : "faltan"} '
                        '${_enumerar(falta)}.',
            ),
          ),
        ],
      ),
    );
  }

  static String _enumerar(List<String> partes) => partes.length == 1
      ? partes.single
      : '${partes.take(partes.length - 1).join(", ")} y ${partes.last}';
}

// ===========================================================================
// Las tarjetas blancas
// ===========================================================================

/// Una tarjeta de datos: su icono, su título, y un renglón por dato con su ⧉.
class _TarjetaDeDatos extends StatelessWidget {
  const _TarjetaDeDatos({
    required this.icono,
    required this.titulo,
    required this.datos,
    this.subtitulo,
    this.insignia,
  });

  final IconData icono;
  final String titulo;
  final String? subtitulo;
  final Widget? insignia;
  final List<Widget> datos;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return TarjetaDeOrganizacion(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconoEnRecuadro(icono),
              const SizedBox(width: AppSpacing.md),
              // UN `Wrap` Y NO UN `Row`: la insignia va a la derecha cuando cabe y
              // baja bajo el título en un teléfono. En una fila fija se salía de la
              // tarjeta a 420 de ancho.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(titulo, style: AppTypography.heading3),
                        if (subtitulo case final s?)
                          Text(
                            s,
                            style: AppTypography.caption.copyWith(color: colors.textMuted),
                          ),
                      ],
                    ),
                    if (insignia case final i?) i,
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final d in datos) ...[
            Divider(height: 1, color: colors.borderSubtle),
            d,
          ],
        ],
      ),
    );
  }
}

/// El bloque que se entrega, con el ⧉ por dato. «Copiar datos fiscales» —el bloque
/// entero— vive en la portada.
class _DatosFiscales extends StatelessWidget {
  const _DatosFiscales({required this.expediente, required this.regimenes});

  final ExpedienteDeEmpresa expediente;
  final List<RegimenFiscal> regimenes;

  @override
  Widget build(BuildContext context) {
    final lineas = _lineasDelDomicilio(expediente);

    return _TarjetaDeDatos(
      icono: Icons.receipt_long_outlined,
      titulo: 'Datos fiscales',
      subtitulo: 'Lo que necesita quien va a facturarte.',
      // «TARJETA FISCAL LISTA» LO DICE EL SERVIDOR con `fiscalCardReady`; lo que falta
      // ya lo nombra el aviso de arriba, así que aquí sólo se celebra lo que está.
      insignia: expediente.tarjetaFiscalLista
          ? const RisegStatusBadge(
              label: 'Tarjeta fiscal lista',
              tone: RisegStatusTone.success,
              icon: Icons.verified_outlined,
            )
          : null,
      datos: [
        _Dato(etiqueta: 'Razón social', valor: expediente.razonSocial),
        _Dato(etiqueta: 'RFC', valor: expediente.rfc),
        // EL CÓDIGO **Y** LA DESCRIPCIÓN, y el ⧉ copia los dos: quien recibe esto va
        // a pegarlo en una factura, y ahí hace falta el código; pero quien lo lee
        // necesita saber cuál es.
        _Dato(etiqueta: 'Régimen fiscal', valor: _regimenDe(expediente, regimenes)),
        _Dato(
          etiqueta: 'Domicilio fiscal',
          valor: lineas.isEmpty ? null : lineas.join('\n'),
        ),
      ],
    );
  }
}

/// Un dato con su ⧉.
///
/// **El ⧉ por dato era un requisito ya anotado** —«Ícono por dato en la tarjeta de la
/// empresa → con el expediente de Empresa»—: el escritorio sólo tenía el bloque
/// completo, y pegar un RFC obligaba a pegar los cinco renglones y borrar cuatro.
class _Dato extends StatelessWidget {
  const _Dato({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String? valor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texto = valor;

    final rotulo = Text(
      etiqueta,
      style: AppTypography.body.copyWith(color: colors.textMuted),
    );

    final contenido = Text(
      // VACÍO SE DICE, no se deja en blanco: un hueco se lee como un fallo de carga y
      // no como un dato que nadie capturó.
      texto ?? 'Sin capturar',
      style: AppTypography.body.copyWith(
        color: texto == null ? colors.textDisabled : colors.textPrimary,
      ),
    );

    // SIN VALOR NO HAY BOTÓN: copiar «Sin capturar» no le sirve a nadie.
    final copiar = texto == null
        ? const SizedBox(width: 40)
        : IconButton(
            tooltip: 'Copiar $etiqueta',
            icon: const Icon(Icons.copy_outlined, size: 18),
            color: colors.textMuted,
            onPressed: () =>
                EmpresaFicha._copiar(context, texto, '$etiqueta copiado.'),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      // EN UN CELULAR EL RÓTULO VA ENCIMA: al lado se comería la mitad del renglón, y
      // un domicilio de cinco líneas quedaría en una columna de tres palabras.
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth < 420
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [rotulo, contenido],
                      ),
                    ),
                  ),
                  copiar,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    child: SizedBox(width: 170, child: rotulo),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                      child: contenido,
                    ),
                  ),
                  copiar,
                ],
              ),
      ),
    );
  }
}

class _Contacto extends StatelessWidget {
  const _Contacto({required this.contacto});

  final Contacto contacto;

  @override
  Widget build(BuildContext context) => _TarjetaDeDatos(
    icono: Icons.call_outlined,
    titulo: 'Contacto',
    datos: [
      _Dato(etiqueta: 'Teléfono', valor: contacto.telefono),
      _Dato(etiqueta: 'Correo', valor: contacto.correo),
      _Dato(etiqueta: 'Sitio web', valor: contacto.sitio),
    ],
  );
}

class _RepresentanteYEslogan extends StatelessWidget {
  const _RepresentanteYEslogan({required this.expediente});

  final ExpedienteDeEmpresa expediente;

  @override
  Widget build(BuildContext context) => _TarjetaDeDatos(
    icono: Icons.gavel_outlined,
    titulo: 'Representante y eslogan',
    datos: [
      _Dato(etiqueta: 'Representante legal', valor: expediente.representanteLegal),
      _Dato(etiqueta: 'Eslogan', valor: expediente.eslogan),
    ],
  );
}

// ===========================================================================
// Tus documentos
// ===========================================================================

/// El color con que salen los PDF de la empresa.
///
/// **Se guarda al tocarlo**, como el logotipo, y no espera a «Editar»: es una sola
/// decisión de un toque, y abrir dieciséis campos para cambiar un color sería esconderlo.
///
/// Sin permiso se ve cuál es y no se puede tocar: saber de qué color salen los
/// documentos de su empresa no es un dato reservado.
class _TusDocumentos extends StatefulWidget {
  const _TusDocumentos({required this.elegido, required this.alElegir});

  final ColorDeDocumentos elegido;

  /// Nulo es «sólo mirar».
  final Future<void> Function(ColorDeDocumentos)? alElegir;

  @override
  State<_TusDocumentos> createState() => _TusDocumentosState();
}

class _TusDocumentosState extends State<_TusDocumentos> {
  /// El que se está guardando. **Uno a la vez**: dos toques seguidos mandarían dos
  /// `PUT` con la misma versión y el segundo chocaría contra el primero.
  ColorDeDocumentos? _guardando;

  Future<void> _elegir(ColorDeDocumentos color) async {
    final guardar = widget.alElegir;
    if (guardar == null || _guardando != null || color == widget.elegido) return;

    setState(() => _guardando = color);

    try {
      await guardar(color);
    } finally {
      if (mounted) setState(() => _guardando = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final texto = Row(
      children: [
        const IconoEnRecuadro(Icons.picture_as_pdf_outlined),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tus documentos', style: AppTypography.heading3),
              Text(
                'Así salen tus recibos, resguardos y reportes en PDF: con tu logo, tu '
                'nombre y el color que elijas.',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );

    final muestras = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final c in ColorDeDocumentos.values)
          _Muestra(
            color: c,
            elegido: c == widget.elegido,
            guardando: c == _guardando,
            alTocar: widget.alElegir == null || _guardando != null
                ? null
                : () => _elegir(c),
          ),
      ],
    );

    return TarjetaDeOrganizacion(
      key: const Key('empresa_tus_documentos'),
      child: LayoutBuilder(
        builder: (context, caja) => caja.maxWidth >= 860
            ? Row(
                children: [
                  Expanded(child: texto),
                  const SizedBox(width: AppSpacing.lg),
                  muestras,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.md,
                children: [texto, muestras],
              ),
      ),
    );
  }
}

/// Un círculo de color con su nombre debajo; el elegido, con su anillo.
class _Muestra extends StatelessWidget {
  const _Muestra({
    required this.color,
    required this.elegido,
    required this.guardando,
    required this.alTocar,
  });

  final ColorDeDocumentos color;
  final bool elegido;
  final bool guardando;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tono = Color(color.argb);

    return Semantics(
      button: alTocar != null,
      selected: elegido,
      label: 'Documentos en ${color.nombre}',
      child: InkWell(
        key: Key('documentos_color_${color.codigo}'),
        onTap: alTocar,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // EL ELEGIDO SE MARCA CON UN ANILLO Y CON UNA PALOMITA, no sólo con
                  // el anillo: quien no distingue bien los tonos sigue viendo cuál es.
                  border: Border.all(
                    color: elegido ? tono : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: tono, shape: BoxShape.circle),
                  child: Center(
                    child: guardando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : elegido
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                color.nombre,
                style: AppTypography.caption.copyWith(
                  color: elegido ? colors.textPrimary : colors.textMuted,
                  fontWeight: elegido ? FontWeight.w600 : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

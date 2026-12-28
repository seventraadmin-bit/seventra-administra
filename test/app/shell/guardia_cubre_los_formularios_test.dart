// LA REGLA PERMANENTE DE D-56, con su candado.
//
// > **Toda pantalla con «Guardar» se registra en el `GuardiaDeSalida`.**
//
// Decidida por el dueño el 26 de octubre de 2026, y la razón de que sea un candado y no un
// párrafo es la que ya se ha visto tres veces en este proyecto: un acuerdo que depende de
// que alguien lo recuerde se olvida en el formulario número siete. **Clientes, Servicios y
// lo que venga nacen con esto puesto**, porque la suite se pone roja si no.
//
// ## Lo que de verdad protege
//
// Un formulario que no se registra **no está protegido por ninguno de los cuatro
// caminos**: ni el `onExit` de la ruta, ni el cambio de empresa, ni `beforeunload`. Y no
// se nota al programarlo: se nota el día que alguien pierde media hora de captura.
//
// ## ⚠️ ESTE CANDADO YA SIRVIÓ ANTES DE EXISTIR
//
// Al censar a mano los formularios con «Guardar» me salté el **panel de permisos de
// Usuarios**, porque pone la etiqueta de su botón con un `?:` —`guardando ? 'Guardando…' :
// 'Guardar'`— y el `grep` de `label: 'Guardar` no lo veía. Doce casillas marcadas a mano
// son exactamente el trabajo que D-56 vino a no tirar. Por eso la detección de abajo
// **no busca la forma del botón**, busca la palabra.
//
// ## Cómo está escrito, y por qué NO lleva lista de archivos
//
// ⚠️ **UNA PRUEBA NUNCA SE FIJA A UNA LISTA EXACTA NI A UN TOTAL** — es la regla que este
// proyecto ha roto once veces. Aquí no hay censo de formularios: hay una **propiedad**
// —«el que guarda, participa»— aplicada archivo por archivo, y una **cota superior** para
// que crecer sea una decisión y no un descuido. Añadir un formulario correcto no rompe
// nada; añadir uno que no participa, sí.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String normalizar(String ruta) => ruta.replaceAll(r'\', '/');

  /// Los archivos de la web, que son los únicos a los que la regla aplica: el escritorio
  /// tiene sus propios diálogos de confirmación desde antes de la mudanza.
  List<File> fuentesDeLaWeb() => Directory('lib/features')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) {
        final ruta = normalizar(f.path);

        return ruta.endsWith('.dart') &&
            !ruta.endsWith('.g.dart') &&
            ruta.contains('/web/');
      })
      .toList();

  /// ¿Este archivo tiene un formulario que guarda?
  ///
  /// **Dos señales, y hacen falta las dos:**
  ///
  ///  · **la palabra «Guardar»** en un texto, que es cómo se llama el botón en todo el
  ///    producto — y se busca la palabra y no `label: 'Guardar`, porque la etiqueta puede
  ///    venir de un `?:`, que es justo lo que se me escapó censando a mano;
  ///  · **un `TextEditingController` o un conjunto de casillas**, que es lo que convierte
  ///    una pantalla en algo que puede tener trabajo escrito.
  ///
  /// La segunda señal es la que deja fuera `dialogo_de_choque.dart`, que ofrece «Guardar
  /// con estas decisiones» y **no es un formulario**: las decisiones se toman en el propio
  /// diálogo, así que cerrarlo no pierde nada que estuviera a medias.
  ///
  /// ENTRADA Y SEGURIDAD (28-dic-2026) · **dos fuera, con nombre y razón**, porque lo que
  /// tienen escrito es una CONTRASEÑA y no se guarda para luego:
  ///
  ///  · `cuenta_publica_screen.dart` es otra aplicación (la de los enlaces de los
  ///    correos, sin sesión, sin router ni guardia) y lo escrito es la contraseña nueva;
  ///  · `mi_cuenta_web_screen.dart` guarda sólo en el diálogo «Cambiar contraseña», que
  ///    es modal: no hay «atrás» ni cambio de empresa con él abierto, y preguntar «¿salir
  ///    sin guardar tu contraseña?» al recargar sería ofrecer conservarla.
  const sinGuardiaPorSerContrasena = {
    'lib/features/usuarios/web/cuenta_publica/cuenta_publica_screen.dart',
    'lib/features/usuarios/web/mi_cuenta/mi_cuenta_web_screen.dart',
  };

  bool guardaAlgo(String codigo) =>
      codigo.contains("'Guardar") &&
      (codigo.contains('TextEditingController') ||
          codigo.contains('Set<String> _marcados'));

  /// ¿Participa del guardia?
  ///
  /// **Dos formas válidas, y la segunda no es un atajo:**
  ///
  ///  · **el mixin** `DeclaraSuTrabajoSinGuardar`, que es lo normal;
  ///  · **publicar la pregunta hacia arriba** con `alVigilarCambios`, que es lo que hace
  ///    el formulario del expediente de la empresa: él no tiene el guardia —lo tiene la
  ///    pestaña que lo monta— y le entrega la pregunta a quien sí.
  bool participaDelGuardia(String codigo) =>
      codigo.contains('DeclaraSuTrabajoSinGuardar') ||
      codigo.contains('alVigilarCambios');

  group('toda pantalla con «Guardar» se registra en el guardia', () {
    test('ninguna se queda fuera', () {
      final infractores = <String>[];
      final cubiertos = <String>[];

      for (final archivo in fuentesDeLaWeb()) {
        final codigo = archivo.readAsStringSync();
        if (!guardaAlgo(codigo)) continue;

        final ruta = normalizar(archivo.path);
        if (sinGuardiaPorSerContrasena.contains(ruta)) continue;

        if (participaDelGuardia(codigo)) {
          cubiertos.add(ruta);
        } else {
          infractores.add(ruta);
        }
      }

      expect(
        infractores,
        isEmpty,
        reason:
            'Estos formularios de la web guardan y NO participan del '
            '`GuardiaDeSalida`, así que lo escrito en ellos se pierde sin preguntar al '
            'pulsar «atrás», al recargar, al cerrar la pestaña y al cambiar de '
            'empresa.\n\n'
            'Se arregla con el mixin `DeclaraSuTrabajoSinGuardar` —`guardia`, '
            '`hayCambiosSinGuardar` y `queSePierde`— o, si el formulario no tiene el '
            'guardia, publicando la pregunta hacia arriba como `alVigilarCambios`.\n\n'
            '${infractores.join('\n')}',
      );

      // LA RED DE LA RED: si la detección dejara de encontrar nada —porque alguien
      // renombre el botón, o cambie la forma de los formularios— esta prueba pasaría
      // vacía y dejaría de proteger sin que nadie se enterara. Es el mismo error que
      // «esperaba cero y encontró cero porque no miró».
      expect(
        cubiertos,
        isNotEmpty,
        reason:
            'La detección no encontró NI UN formulario que guarde, y la web tiene '
            'varios: el candado dejó de mirar. Revisa `guardaAlgo`.',
      );
    });

    test('y la cuenta de formularios no crece sin que se note', () {
      final queGuardan = [
        for (final archivo in fuentesDeLaWeb())
          if (guardaAlgo(archivo.readAsStringSync()) &&
              !sinGuardiaPorSerContrasena.contains(normalizar(archivo.path)))
            normalizar(archivo.path),
      ]..sort();

      // SE ACOTA POR ARRIBA Y NO SE FIJA LA LISTA, que es la regla de este proyecto: así
      // añadir el formulario de Clientes no rompe nada, y duplicar los formularios de la
      // web obliga a pasar por aquí y explicarlo.
      //
      // ## 14 → 18, el 13 de noviembre de 2026 (C3 · precios)
      //
      // C3 trajo **cuatro**, y los cuatro tienen campos y un «Guardar», así que los cuatro
      // se registran. Tres son de la pestaña Comercial de un servicio:
      //
      //  · **el formulario de una condición** —fechas, puesto, turno, plazas, precio, IVA,
      //    descripción y el horario semanal bloque a bloque—, que es el más grande de la
      //    web hasta hoy;
      //  · **el sueldo de referencia**, con su cifra, su bono, su fecha y su motivo;
      //  · **el nombre de una línea**, de un solo campo. ⚠️ Éste se registró *porque la
      //    regla es permanente*, no porque perder un nombre cueste mucho: cada excepción
      //    parece pequeña por separado, y el formulario número siete es el que cuesta
      //    media hora de captura.
      //
      // Y el cuarto es **Renovar / extender**, que desde C3 pregunta el precio de cada
      // línea en tres pasos: perder eso a mitad del segundo paso es perder la negociación
      // entera.
      //
      // 🚫 **No se subió «con holgura para lo que venga».** Son exactamente los cuatro que
      // C3 añadió: un tope con margen deja de avisar, que es lo contrario de para qué
      // existe.
      //
      // ## 18 → 20, el 18 de noviembre de 2026 (0066 · el formulario único)
      //
      // Dos más, y los dos salen de la prueba en pantalla del dueño:
      //
      //  · **el puesto rápido** —área y nombre—, que existe porque sin puestos operativos
      //    el formulario de la condición sólo decía dónde se daban de alta, y seguir ese
      //    consejo significaba **salir y perder todo lo capturado**;
      //  · **el panel de una modalidad de turno** —código, nombre, explicación, si pide
      //    periodo y cómo se captura su horario—, que es el catálogo que no tenía pantalla:
      //    su empresa del ensayo no tenía ni una modalidad y no había forma de dárselas.
      //
      // ⚠️ **El formulario de la condición NO se duplicó para el alta**, y por eso el tope
      // sube dos y no tres: dar de alta una línea abre **el mismo** diálogo con dos campos
      // más. Dos pantallas con los mismos quince campos serían dos sitios donde añadir el
      // siguiente.
      // ## 20 → 21, el 26 de noviembre de 2026 (C4 · portales con contraseña)
      //
      // **Uno solo, y trae DOS formularios en el mismo archivo** —`seccion_de_portales.dart`—,
      // que es por lo que el tope sube uno y no dos: el detector cuenta archivos, y los dos
      // paneles son de la misma sección.
      //
      //  · **el panel del portal** —nombre, tipo, dirección, usuario y observaciones—;
      //  · **el panel de la contraseña**, de un solo campo. ⚠️ Éste se registra *porque la
      //    regla es permanente*, y aquí además cuesta más que en otros: lo que se pierde al
      //    salir sin guardar es una contraseña que la persona acaba de teclear de una hoja
      //    o de un correo, y volver a conseguirla no es volver a escribirla.
      //
      // 🚫 **Y NO van en archivos separados para que el tope no suba**: están juntos porque
      // son la misma sección, y partirlos para engañar a este número sería exactamente lo
      // contrario de para qué existe.
      // ## 21 → 22, el 9 de diciembre de 2026 (W1 · contratos)
      //
      // **Uno: el panel del contrato** —título, firma, inicio, término, plazo de aviso,
      // renovación automática, observaciones y qué servicios cubre—. Lo que se pierde al
      // salir sin guardar es la captura de un papel que se tiene delante.
      // ## 22 → 23, el 9 de diciembre de 2026 (W1-C · convenios)
      //
      // **Uno: el diálogo del convenio modificatorio** —tipo, título, firma, desde cuándo
      // surte efecto, nuevo último día y resumen—. Lo que se pierde al salir sin guardar es
      // la captura de un papel firmado que se tiene delante, y 🚫 **un convenio no se
      // modifica ni se borra**: si se guarda mal, la corrección es registrar **otro**.
      //
      // ⚠️ **Y el diálogo de renovar el contrato NO cuenta, aunque sí participa del
      // guardia:** su botón dice «Renovar» y no «Guardar», así que la detección no lo ve.
      // Se registró igual —son N servicios con sus líneas decididas—, que es la prueba de
      // que el candado es una cota y no un censo.
      //
      // ## 23 → 24, el 14 de diciembre de 2026 (C7-1 · el asistente del contrato)
      //
      // **Uno: el contrato nuevo en cuatro pasos** —papel, servicios, líneas con su precio y
      // resumen—. El panel del contrato se queda: por él siguen la corrección, la renovación
      // y el alta de quien no puede tocar precios.
      //
      // ## 24 → 25, el 15 de diciembre de 2026 (C7-3 · el aumento de precios)
      //
      // **Uno: los precios nuevos de un cliente** —la fecha y un precio por línea de todos
      // sus servicios—. Lo que se pierde al salir sin guardar es la negociación entera.
      //
      // ## 25 → 26, el 15 de diciembre de 2026 (C7-4 · el término del servicio)
      //
      // **Uno: el cuadro de terminar o programar el término** —hoy o un día, y el motivo—.
      // Reemplaza a dos caminos que vivían en el estatus y en un cuadro de fecha suelto.
      //
      // ## 26 → 29, el 15 de diciembre de 2026 (F1 · cómo se cobra cada servicio)
      //
      //  · **el cuadro del cobro** —documento, días, cuenta, correos y descuentos—, que es
      //    **uno solo** para la ficha, el alta y el contrato;
      //  · **su historial**, por las observaciones y por el día en que se deja de cobrar;
      //  · **la cuenta bancaria de la empresa**: se teclea una CLABE de 18 dígitos.
      //
      // ## 29 → 31, el 15 de diciembre de 2026 (F2 · la agenda)
      //
      //  · **la falta**, que se captura varias seguidas;
      //  · **el ajuste** de un documento, con su importe y su motivo.
      //
      // ## 31 → 32, el 16 de diciembre de 2026 (F3 · la emisión)
      //
      // **Uno: los datos de la emisión**, el mismo cuadro para registrarlos y corregirlos. El
      // envío y el ajuste de lo emitido también participan del guardia, aunque su botón no diga
      // «Guardar».
      //
      // ## 32 → 33, el 16 de diciembre de 2026 (F4 · cuentas por cobrar)
      //
      // **Uno que son tres**: la promesa, la corrección y la cancelación de una cuenta
      // comparten base —el motivo, lo que falta y salir sin guardar— y viven en un archivo.
      //
      // ## 33 → 34, el 16 de diciembre de 2026 (F5 · pagos)
      //
      // **Otro que son varios**: registrar, corregir, aplicar lo que sobró y cancelar un pago
      // comparten base y viven en un archivo.
      //
      // ## 34 → 35, el 16 de diciembre de 2026 (F6 · complementos de pago)
      //
      // **Otro que son varios**: registrar, corregir y cancelar un complemento viven en un
      // archivo. Lo común con los cuadros de un pago salió a `cuadro_que_guarda.dart`.
      //
      // ## 35 → 36, el 16 de diciembre de 2026 (F7 · días festivos)
      //
      // **Otro que son varios**: agregar, corregir y quitar un día festivo.
      //
      // ## 36 → 39, el 16 de diciembre de 2026 (Finanzas 1 · el dinero)
      //
      // **Tres archivos que son seis**: los cuadros de una cuenta —saldo inicial, nombre y
      // transferencia—, los de un ingreso o un egreso —registrar y corregir— y el de una
      // categoría. Los tres usan la base común de `cuadro_que_guarda.dart`.
      //
      // ## 39 → 41, el 16 de diciembre de 2026 (Finanzas 2 · deudas y crédito)
      //
      // **Dos archivos que son cinco**: registrar, corregir y cancelar una deuda, y pagarla,
      // agregarle intereses a una tarjeta y cancelar uno de esos. Usan la misma base común.
      //
      // ## 41 → 42, el 17 de diciembre de 2026 (Personal 7A · capturar el expediente)
      //
      // **Un archivo que son cinco**: corregir los datos, el domicilio, una evaluación, un
      // documento y el banco, sobre la misma base común. El alta usa «Dar de alta», no
      // «Guardar», y aun así declara lo que se pierde.
      //
      // ## 42 → 43, el 17 de diciembre de 2026 (Personal 7B · mover)
      //
      // **Un archivo que son seis**: cambiar de servicio, retirar del servicio, cambiar el
      // sueldo, dar de baja, reingresar y la ficha técnica, sobre la misma base común.
      //
      // ## 43 → 44, el 18 de diciembre de 2026 (Personal 7C · tiempos extra)
      //
      // **Un archivo que son tres**: registrar, corregir y cancelar un tiempo extra, sobre la
      // misma base común que Finanzas.
      //
      // ## 44 → 45, el 18 de diciembre de 2026 (Nómina 8A)
      //
      // **Un archivo que son cinco**: el calendario en tres pasos, cancelarlo, cambiar a varias
      // personas de calendario y generar una nómina, sobre la misma base común.
      //
      // ## 45 → 46, el 18 de diciembre de 2026 (Nómina 8B)
      //
      // **Un archivo que son cuatro**: el renglón de una persona, actualizar desde Personal,
      // cerrar y cancelar una nómina, sobre la misma base común.
      //
      // ## 46 → 47, el 18 de diciembre de 2026 (Nómina 8D)
      //
      // **Un archivo que son siete**: registrar, corregir, reprogramar y cancelar el saldo de un
      // préstamo o descuento, y abonar, corregir y cancelar un abono, sobre la misma base común.
      // Lo que se decide de un descuento en el renglón de la nómina y al dar de baja vive en los
      // cuadros que ya estaban: no suma.
      //
      // ## 47 → 49, el 19 de diciembre de 2026 (Activos 9A)
      //
      // **Dos archivos que son seis**: los cuadros de un activo (dar de alta, corregir, entregar,
      // dar de baja y reactivar, sobre la misma base común) y el tipo que se edita al lado de la
      // lista de tipos, que no es un cuadro: vive en la pantalla y también se registra.
      //
      // ## 49 → 50, el 19 de diciembre de 2026 (Activos 9B)
      //
      // **Un archivo que son seis**: registrar y corregir un gasto, capturar el kilometraje,
      // agregar y renovar un vencimiento, cada cuánto toca servicio y cancelar con su motivo. Es
      // una parte de los cuadros de un activo y usa su misma base común; va aparte para que cada
      // archivo se pueda leer.
      //
      // ## 50 → 52, el 20 de diciembre de 2026 (Compras e inventario 10A)
      //
      // **Dos archivos que son diez**: los cuadros de inventario (nuevo artículo, corregirlo,
      // mínimos, entrada, traspaso, ajuste contra lo contado, archivar, categorías y valor de
      // lo usado, sobre una base común) y el de la compra (registrar y corregir).
      //
      // ## 52 → 53, el 20 de diciembre de 2026 (Compras e inventario 10B)
      //
      // **Un archivo que son cuatro**: entregar, recibir lo que regresa, el «Regresó» de
      // lavandería o reparación y un paquete. El uniforme en la baja vive en el cuadro de la
      // baja que ya estaba: no suma.
      //
      // ## 53 → 54, el 21 de diciembre de 2026 (Compras e inventario 10C)
      //
      // **El conteo físico de una bodega**: se escribe lo contado y el motivo de cada diferencia,
      // y se guarda el avance para seguir después. Cerrarlo es otro botón de la misma pantalla.
      //
      // ## 54 → 55, el 21 de diciembre de 2026 (Eventuales 12A)
      //
      // **El evento, en dos pasos**: qué, quién lo pide, cuándo y dónde, y lo que se cobra con su
      // anticipo. Corregirlo es el mismo cuadro.
      //
      // ## 55 → 56, el 22 de diciembre de 2026 (Eventuales 12B)
      //
      // **El personal y los otros costos de un evento**: quién va con sus turnos, pagarles aparte,
      // y agregar o pagar un costo. Son cuatro cuadros en un mismo archivo, con lo común compartido.
      // ## 56 → 57, el 24 de diciembre de 2026 (Cumple 5B)
      //
      // **El personal del servicio**: agregar y editar a una persona (un mismo formulario).
      // ## 57 → 58, el 25 de diciembre de 2026 (Cumple 8A)
      //
      // **Revisa lo que leímos de tu contrato**: el proveedor corrige lo que Cumple leyó del
      // contrato (folio, RFC, trabajadores, fechas, objeto) antes de confirmarlo.
      // ## 58 → 59, el 27 de diciembre de 2026 (Cumple · firma de contratos)
      //
      // **Enviar el contrato a firmar**: el PDF, el orden y hasta diez firmantes con nombre, correo
      // y por quién firman. El mismo formulario cambia un borrador.
      // ## 59 → 60, el 27 de diciembre de 2026 (Cumple CU-12 · paquete para otros portales)
      //
      // **Nombres y carpetas**: cómo se llama cada archivo del paquete y, con nombre, guardarlo
      // como la forma de ese portal.
      expect(
        queGuardan.length,
        lessThanOrEqualTo(60),
        reason:
            'La web tiene ${queGuardan.length} formularios que guardan. Si de verdad '
            'hacen falta tantos, sube el tope en un commit que lo explique: el número '
            'está para que crecer sea una decisión.\n${queGuardan.join('\n')}',
      );
    });
  });

  group('las hojas modales se cierran cuando cambia la dirección', () {
    test('la que abre una hoja, o la hoja misma, lo declara', () {
      // ⚠️ UNA HOJA MODAL NO VIVE EN EL HISTORIAL del router: la empuja el `Navigator`,
      // no go_router. Así que al confirmar «Salir sin guardar» se quedaría **encima de la
      // pantalla nueva**, con los campos puestos y un guardar que escribiría en el sitio
      // de antes.
      //
      // El archivo que abre la hoja es el mismo que la define —son clases privadas—, así
      // que basta comprobar que ahí esté el mixin.
      final infractores = <String>[];

      for (final archivo in fuentesDeLaWeb()) {
        final codigo = archivo.readAsStringSync();

        if (!codigo.contains('showModalBottomSheet')) continue;
        if (codigo.contains('SeCierraAlCambiarLaDireccion')) continue;

        infractores.add(normalizar(archivo.path));
      }

      expect(
        infractores,
        isEmpty,
        reason:
            'Estos archivos abren una hoja modal y no usan '
            '`SeCierraAlCambiarLaDireccion`, así que la hoja se quedaría encima de la '
            'pantalla nueva al cambiar de dirección.\n\n${infractores.join('\n')}',
      );
    });
  });
}

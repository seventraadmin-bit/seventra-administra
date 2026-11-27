// EL COLOR DE UN ESTATUS SE DECIDE EN UN SOLO SITIO.
//
// ===========================================================================
// POR QUÉ EXISTE
// ===========================================================================
//
// El dueño, probando C4 en el ensayo el **26 de noviembre de 2026**, vio «Terminado»
// **rojo en la Auditoría y gris en la insignia de la ficha del cliente**. Al medirlo no
// eran dos sitios: eran **OCHO** `switch` sobre el mismo estatus —la Auditoría, las dos
// insignias de los listados, la insignia de la ficha del cliente, las dos de servicio y
// las franjas de las dos tablas—, y uno de ellos pintaba el ícono con un `switch` aparte.
//
// ⚠️ **NO FUE UN DESCUIDO, FUE LA FORMA.** Cada pantalla nació con su `switch` porque el
// `switch` es lo cómodo de escribir, y ocho copias de una decisión **no se mantienen
// iguales**: se descubren distintas el día que alguien las ve juntas. Por eso esto es un
// candado y no un repaso — el repaso se pasa una vez y la pantalla siguiente vuelve a
// nacer con su propio `switch`.
//
// 🔑 **GANÓ EL ROJO, decisión del dueño del 26-nov-2026**, aunque estaba en uno de los
// ocho sitios y el gris en cinco: el gris **ya significa otras dos cosas** —archivado o
// retirado, que es mantenimiento, y un código que esta versión no conoce—, así que
// terminar una relación comercial se veía igual que «no sé qué es esto».
//
// ===========================================================================
// 🚫 LO QUE ESTE CANDADO NO CUBRE, Y POR QUÉ
// ===========================================================================
//
// **El escritorio.** `lib/features/organizacion/presentation/` tiene dos pantallas
// —`clientes/cliente_expediente_screen.dart` y `servicios/servicio_expediente_screen.dart`—
// que pintan `EstatusCliente.terminado` y `EstatusServicio.terminado` en gris. Son de
// **RISEG ONE escritorio**, que ya no se usa ni se compila y es la referencia congelada del
// dominio: tocarlo es cambiar la referencia, no la aplicación que se está construyendo. Se
// nombran aquí para que el alcance no se discuta después, no para dejarlo pendiente.
//
// **Los activos/archivados booleanos** —entidades fiscales, portales, tipos de servicio,
// modalidades de turno— no entran: no tienen «Terminado». Y ya coinciden con el único
// sitio, porque archivado **sigue gris**.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riseg_one/core/design_system/components/riseg_status_badge.dart';
import 'package:riseg_one/core/design_system/tokens/app_color_scheme.dart';
import 'package:riseg_one/core/estatus/tono_de_estatus.dart';
import 'package:riseg_one/features/comercial/web/modelos/cliente.dart';
import 'package:riseg_one/features/comercial/web/modelos/servicio.dart';

void main() {
  group('El tono de cada código', () {
    test('🔑 TERMINADO ES ROJO, y lo dice el código del servidor', () {
      final t = tonoDelEstatus('terminated');

      expect(t.tono, RisegStatusTone.error);
      expect(t.icono, Icons.cancel_outlined);
    });

    test('ARCHIVADO SIGUE GRIS: retirar de circulación no es terminar', () {
      // La frontera que justifica el rojo: si los dos fueran grises, «se acabó la
      // relación» y «este registro ya no se usa» se verían igual.
      for (final codigo in ['archived', 'retired', 'sustituido', 'desvinculado']) {
        expect(
          tonoDelEstatus(codigo).tono,
          RisegStatusTone.neutral,
          reason: '$codigo tiene que seguir gris',
        );
      }
    });

    test('SUSPENDIDO SIGUE ÁMBAR, porque la pausa se deshace', () {
      // Y no rojo: un suspendido **puede volver a cobrar**, que es justamente por lo que
      // el aviso de D-88 lo cuenta.
      expect(tonoDelEstatus('suspended').tono, RisegStatusTone.warning);
    });

    test('ACTIVO ES VERDE en sus tres escrituras', () {
      // `activa` es el femenino de las licencias y los accesos; `vigente`, la condición
      // comercial. Los tres dicen lo mismo en pantalla y por eso van juntos.
      for (final codigo in ['active', 'activa', 'vigente']) {
        expect(tonoDelEstatus(codigo).tono, RisegStatusTone.success, reason: codigo);
      }
    });

    test('🚫 UN CÓDIGO DESCONOCIDO NO SE PINTA DE VERDE, y nulo tampoco', () {
      // Inventarle un color diría algo que no se sabe. Sale neutro **con
      // interrogación**, que es lo que lo distingue de un archivado.
      for (final codigo in [null, '', 'lo_que_sea', 'ACTIVE']) {
        final t = tonoDelEstatus(codigo);

        expect(t.tono, RisegStatusTone.neutral, reason: '$codigo');
        expect(t.icono, Icons.help_outline, reason: '$codigo');
      }
    });
  });

  group('Las enumeraciones tipadas caen en el mismo sitio', () {
    // ⚠️ SE RECORREN LAS ENUMERACIONES COMPLETAS, no una lista escrita a mano: el día que
    // Comercial añada un estatus, esto obliga a decidir su tono **aquí** en vez de
    // dejarlo caer en el gris de «desconocido» sin que nadie lo note.
    final esperado = <String, RisegStatusTone>{
      'active': RisegStatusTone.success,
      'suspended': RisegStatusTone.warning,
      'terminated': RisegStatusTone.error,
    };

    test('los tres estatus de CLIENTE', () {
      for (final e in EstatusDeCliente.values) {
        expect(
          tonoDelEstatus(e.codigo).tono,
          esperado[e.codigo],
          reason: 'el cliente ${e.nombre} (${e.codigo})',
        );
      }
    });

    test('los tres estatus de SERVICIO', () {
      for (final e in EstatusDeServicio.values) {
        expect(
          tonoDelEstatus(e.codigo).tono,
          esperado[e.codigo],
          reason: 'el servicio ${e.nombre} (${e.codigo})',
        );
      }
    });
  });

  group('La franja de la fila sale del MISMO tono', () {
    // Eran dos `switch` distintos sobre el mismo estatus, así que la fila podía decir un
    // color y su chip otro. La franja no sustituye a la insignia: la acompaña.
    final colores = AppColorScheme.light();

    test('terminado pinta la franja de ROJO', () {
      expect(colorDeLaFranjaDelEstatus('terminated', colores), colores.error);
    });

    test('activo verde, suspendido ámbar', () {
      expect(colorDeLaFranjaDelEstatus('active', colores), colores.success);
      expect(colorDeLaFranjaDelEstatus('suspended', colores), colores.warning);
    });

    test('⚠️ y lo gris es el borde, no el gris de leer', () {
      // `neutralText` dejaría el listado rayado: la franja es un trazo al borde de la
      // fila, no un texto.
      expect(
        colorDeLaFranjaDelEstatus('archived', colores),
        colores.borderSubtle,
      );
      expect(
        colorDeLaFranjaDelEstatus(null, colores),
        colores.borderSubtle,
      );
    });
  });

  group('🚫 NINGUNA PANTALLA DE LA WEB VUELVE A DECIDIR EL TONO DE TERMINADO', () {
    const elUnicoSitio = 'lib/core/estatus/tono_de_estatus.dart';

    String normalizar(String ruta) => ruta.replaceAll(r'\', '/');

    /// La línea **sin lo que sea comentario**.
    ///
    /// Se corta en la primera `//` que tenga **un número par de comillas detrás**, que es
    /// la que está fuera de un texto: cortar a la primera `//` partiría un `'http://…'`.
    /// Sin esto, los comentarios de este mismo arreglo —que explican que «Terminado»
    /// salía gris— se leerían como código y el candado se denunciaría a sí mismo.
    String sinComentario(String linea) {
      var comillas = 0;

      for (var i = 0; i < linea.length - 1; i++) {
        final c = linea[i];
        if (c == "'" || c == '"') comillas++;
        if (c == '/' && linea[i + 1] == '/' && comillas.isEven) {
          return linea.substring(0, i);
        }
      }

      return linea;
    }

    /// Un terminado, **en los dos idiomas que de verdad aparecen**.
    ///
    /// 🚫 **`terminad` NO VALE: «terminated» NO LA CONTIENE** —es «terminat»—, y con ella
    /// sola el barrido daba verde sin mirar el código del servidor, que es justo el que la
    /// Auditoría usa. Lo descubrí porque la prueba de falsificación —la que exige que el
    /// detector vea el único sitio— salió roja: sin ella, este candado habría quedado en
    /// verde para siempre sin detectar nada.
    final unTerminado = RegExp('termina[dt]', caseSensitive: false);

    /// ¿Esta fuente decide el tono de un terminado?
    ///
    /// Un literal `RisegStatusTone.` **en la misma línea que un terminado o en la
    /// siguiente**: es la forma que tienen los ocho sitios que había, con el `switch`
    /// partido en dos líneas por el formateador.
    bool decideElTonoDeTerminado(File f) {
      final lineas = f.readAsLinesSync().map(sinComentario).toList();

      for (var i = 0; i < lineas.length; i++) {
        if (!unTerminado.hasMatch(lineas[i])) continue;

        final ventana = i + 1 < lineas.length ? lineas[i] + lineas[i + 1] : lineas[i];
        if (ventana.contains('RisegStatusTone.')) return true;
      }

      return false;
    }

    /// Las fuentes de la **web** y de `core`. El escritorio queda fuera a propósito: ver
    /// la cabecera de este archivo, que nombra sus dos pantallas.
    List<File> fuentes() => Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) {
          final ruta = normalizar(f.path);

          return ruta.endsWith('.dart') &&
              !ruta.endsWith('.g.dart') &&
              (ruta.contains('/web/') || ruta.contains('lib/core/'));
        })
        .toList();

    test('el barrido LEE fuentes de verdad, y encuentra el único sitio', () {
      // ⚠️ **PRIMERO SE FALSIFICA EL DETECTOR.** Un barrido que no lee nada, o que no
      // sabe reconocer lo que busca, da verde por casualidad: *ausencia nunca es cero*.
      // Así que se afirma que hay fuentes y que **el único sitio sí se detecta**, que es
      // la prueba de que el día que una pantalla vuelva a decidirlo, se verá.
      final todas = fuentes();

      expect(
        todas.length,
        greaterThanOrEqualTo(80),
        reason: 'el barrido no está leyendo la web',
      );

      final elSitio = todas.firstWhere(
        (f) => normalizar(f.path).endsWith(elUnicoSitio),
        orElse: () => throw StateError('no se encontró $elUnicoSitio'),
      );

      expect(
        decideElTonoDeTerminado(elSitio),
        isTrue,
        reason: 'si el detector no ve el único sitio, no vería ninguno',
      );
    });

    test('y NINGUNA OTRA fuente decide ese tono', () {
      final culpables = [
        for (final f in fuentes())
          if (!normalizar(f.path).endsWith(elUnicoSitio) &&
              decideElTonoDeTerminado(f))
            normalizar(f.path),
      ];

      expect(
        culpables,
        isEmpty,
        reason:
            'estas fuentes vuelven a decidir de qué color es un terminado; el tono '
            'sale de `tonoDelEstatus`, en $elUnicoSitio',
      );
    });
  });
}

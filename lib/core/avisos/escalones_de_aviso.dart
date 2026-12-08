/// **CUÁNTOS DÍAS ANTES SE AVISA DE UN CONTRATO POR VENCER.**
///
/// Sesenta, treinta y quince, decididos por el dueño el 2 de diciembre de 2026, y **un
/// solo sitio en la web**: la campana y la insignia del contrato cuentan **el mismo**
/// número o acaban diciendo dos cosas del mismo contrato.
///
/// ## 🔑 SU DEFINICIÓN NORMATIVA NO ESTÁ AQUÍ: ESTÁ EN EL BACKEND
///
/// En `src/Seventra.Data/Contracts/AvisoDeVencimiento.cs`. Esto es **la copia de la
/// pantalla**, y lo que las mantiene iguales es una **prueba entre repositorios** que lee
/// este archivo y compara las dos listas —igual que `FormatoDeFechaEnMensajesTests` ya
/// compara los meses de `fecha_en_pantalla.dart`—. Dos listas sin esa prueba son dos
/// listas que divergen el día que alguien cambia una.
///
/// ## LOS DOS EXTREMOS SE LEEN DE LA LISTA
///
/// | | |
/// |---|---|
/// | [primerEscalonDeAvisoEnDias] | **60**. El umbral de la insignia «Vence en N días» **es** el primer aviso de la campana, no otro número parecido |
/// | [escalonMasCortoDeAvisoEnDias] | **15**. Es el que reutiliza la fecha límite de aviso, así que no se estrena vocabulario |
///
/// 🚫 **Y EL 0 NO ESTÁ EN LA LISTA.** La campana también avisa el día que vence, pero eso
/// no es un umbral: es que **no faltan días**. Con el 0 dentro,
/// [escalonMasCortoDeAvisoEnDias] valdría 0 y la fecha límite de aviso saldría el mismo
/// día del límite en vez de quince días antes — **sin que nada fallara**.
///
/// ⚠️ **Los días se cuentan contra el día de negocio**, nunca contra el reloj del
/// navegador: `DiaDeNegocio`.
library;

/// Los escalones del aviso, **de mayor a menor**.
///
/// El orden es parte del dato: la campana agrupa por el escalón que acaba de cruzarse, y
/// leerla al revés cambiaría qué aviso sale primero.
const List<int> escalonesDeAvisoEnDias = [60, 30, 15];

/// El primer aviso: **desde cuántos días antes se dice algo**.
///
/// Se **lee** de la lista y no se escribe aparte, que es lo que convertiría a los 60 en
/// una gemela de la lista.
int get primerEscalonDeAvisoEnDias => escalonesDeAvisoEnDias.first;

/// El último aviso: **el más cercano al vencimiento**.
int get escalonMasCortoDeAvisoEnDias => escalonesDeAvisoEnDias.last;

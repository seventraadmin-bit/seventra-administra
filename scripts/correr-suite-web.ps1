# ===========================================================================
# CORRER LA SUITE DE LA WEB DEJANDO EVIDENCIA
# ===========================================================================
# Hermano de `seventra-backend\scripts\correr-suite.ps1`, y existe por lo mismo:
# una falla se diagnostica con lo que la suite dijo.
#
# ## POR QUE NACIO (11 de diciembre de 2026)
#
# Dos corridas completas de la web se perdieron el mismo dia, y ninguna por el
# codigo:
#
#   1. Una termino con DIEZ `TimeoutException` de 12 minutos en la fase de carga
#      y el reloj saltado ~19 h: la maquina se SUSPENDIO a mitad. El guion del
#      backend bloquea la suspension; `flutter test` a pelo no.
#   2. La siguiente salio con UNA roja entre 7340 pruebas... y la salida se habia
#      filtrado en la tuberia con `Select-Object -Last 3`, asi que el nombre de
#      la prueba que fallo NO EXISTIA EN NINGUNA PARTE. Diez minutos para
#      descubrir que no se podia descubrir nada.
#
# De ahi las dos cosas que este guion hace y que a mano se olvidan: bloquear la
# suspension y **escribir la salida completa a un archivo** antes de resumir.
#
# ## LA TRAMPA DEL BLOQUEO DE SUSPENSION
#
# `SetThreadExecutionState(0x80000001)` **falla** en PowerShell 5.1: ese literal
# se parsea como `Int32`, sale -2147483647 y no cabe en el `UInt32` del P/Invoke.
# El error es ruidoso pero NO detiene la corrida, asi que la suite sigue sin
# guardia y el informe parece normal. La forma que si funciona es
# `[uint32]2147483649`, y este guion comprueba que el guardia quedo puesto.

[CmdletBinding()]
param(
  # Filtros opcionales, tal cual los entiende `flutter test`.
  [string]$Ruta = 'test',
  [string]$Nombre
)

# ⚠️ **`Continue` Y NO `Stop`, a proposito.** Con `Stop`, una sola linea de stderr del
# ejecutable de Flutter aborta el guion y se pierde la corrida entera; lo que de verdad
# importa aqui —que la evidencia quede escrita y que el guardia se libere— lo sostienen el
# `Tee-Object` y el `finally`, no el preferir detenerse.
$ErrorActionPreference = 'Continue'

$raiz = Split-Path -Parent $PSScriptRoot
Set-Location $raiz

$carpeta = Join-Path $raiz 'artifacts\pruebas'
if (-not (Test-Path $carpeta)) { New-Item -ItemType Directory -Force -Path $carpeta | Out-Null }

$sello = Get-Date -Format 'yyyyMMdd-HHmmss'
$salida = Join-Path $carpeta "web-$sello.txt"

Write-Output "Ejecutando. Evidencia COMPLETA en:"
Write-Output "  $salida"

# --- El guardia de suspension ---------------------------------------------
$firma = @'
using System;
using System.Runtime.InteropServices;
public static class EnergiaDeLaSuite {
  [DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)]
  public static extern uint SetThreadExecutionState(uint esFlags);
}
'@

try { Add-Type -TypeDefinition $firma -ErrorAction Stop } catch { }

# ES_CONTINUOUS | ES_SYSTEM_REQUIRED. Devuelve el estado anterior, o 0 si fallo.
$anterior = [EnergiaDeLaSuite]::SetThreadExecutionState([uint32]2147483649)

if ($anterior -eq 0) {
  Write-Warning 'EL GUARDIA DE SUSPENSION NO QUEDO PUESTO: si la maquina se suspende, esta corrida no significara nada.'
} else {
  Write-Output 'Suspension BLOQUEADA mientras corre la suite (la pantalla sigue apagandose).'
}

$inicio = Get-Date

try {
  # 🔑 **LOS DOS FLUJOS SE UNEN DENTRO DE `cmd`, NO EN PowerShell, y las dos mitades de esta
  # decision costaron una corrida cada una.**
  #
  # 1. Con `& flutter ... 2>&1` en PowerShell 5.1, cada linea de stderr de un ejecutable
  #    nativo se envuelve en un `NativeCommandError`; con `ErrorActionPreference = 'Stop'`
  #    eso **lanza** y el guion muere dejando la evidencia VACIA. Paso el 11-dic-2026.
  # 2. Quitar el `2>&1` arreglo eso **y abrio otro agujero**: el stderr dejo de llegar al
  #    archivo —se veia solo en pantalla—, asi que **una roja que dejara su mensaje por
  #    stderr se perderia igual**. Lo cazo el dueño el 14-dic-2026.
  #
  # Con `cmd /c "... 2>&1"` la union la hace **el sistema operativo**: PowerShell recibe un
  # solo flujo de texto, sin envolver nada, y el archivo se queda con TODO.
  #
  # ⚠️ **El canario de que esto funciona** es el aviso de deprecacion de `package:flutter_gen`
  # que `flutter.bat` manda por stderr: si aparece en la evidencia, el stderr esta llegando.
  $comando = "flutter test `"$Ruta`" --reporter expanded"
  if ($Nombre) { $comando += " --plain-name `"$Nombre`"" }
  $comando += ' 2>&1'

  & cmd /c $comando | Tee-Object -FilePath $salida | Out-Null
  $codigo = $LASTEXITCODE
} finally {
  [void][EnergiaDeLaSuite]::SetThreadExecutionState([uint32]2147483648)
  Write-Output 'Suspension LIBERADA.'
}

$duracion = ((Get-Date) - $inicio).ToString('hh\:mm\:ss')

# --- El resumen que se lee -------------------------------------------------
$texto = Get-Content $salida

$resumen = $texto | Select-String -Pattern '^\s*\d+:\d+ \+\d+( -\d+)?: (All tests passed|Some tests failed)' |
  Select-Object -Last 1

Write-Output ''
Write-Output "duracion: $duracion"
if ($resumen) { Write-Output $resumen.Line.Trim() }

$fallidas = $texto | Select-String -Pattern '\[E\]$' | ForEach-Object { $_.Line.Trim() } | Select-Object -Unique

if ($fallidas) {
  Write-Output ''
  Write-Output "PRUEBAS FALLIDAS ($($fallidas.Count)):"
  $fallidas | ForEach-Object { Write-Output "  $_" }
  Write-Output ''
  Write-Output 'Los mensajes completos, en la evidencia:'
  Write-Output "  $salida"
  Write-Output ''
  Write-Output '⚠️  Si TODAS fallaron con TimeoutException en la fase de carga y el reloj'
  Write-Output '   salto, la maquina se suspendio: la corrida se ANULA, no se interpreta.'
}

exit $codigo

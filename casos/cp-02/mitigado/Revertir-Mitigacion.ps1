<#
.SYNOPSIS
  Devuelve CP-02 al estado inicial vulnerable reaplicando el estado de los casos
  con Desplegar-Casos.ps1: vuelve a sembrar la credencial en el historial, re-crea
  el token de larga duracion (y reescribe cp-02/resultados/token-cp02.txt con el
  nuevo valor) y deja la variable sin enmascarar. Es idempotente para el resto de
  casos (que ya estan en su estado inicial).
.DESCRIPTION
  La reversion de CP-02 no es un simple interruptor: el token revocado no se puede
  "des-revocar" (su valor cambia) y la semilla del historial hay que volver a
  crearla. Desplegar-Casos.ps1 ya hace exactamente eso de forma reproducible, asi
  que esta reversion lo reutiliza.
#>
$ErrorActionPreference = 'Stop'
$pwshPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
$desplegar = Join-Path $PSScriptRoot '../../Desplegar-Casos.ps1'
Write-Host "== CP-02 revertir: reaplicando el estado inicial vulnerable (Desplegar-Casos.ps1)" -ForegroundColor Cyan
& $pwshPath -NoProfile -File $desplegar
if ($LASTEXITCODE -ne 0) { throw "Desplegar-Casos.ps1 termino con codigo $LASTEXITCODE." }
Write-Host 'CP-02 vuelto al estado inicial vulnerable.' -ForegroundColor Green

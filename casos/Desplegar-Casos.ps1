<#
.SYNOPSIS
  Aplica el estado inicial vulnerable de los cinco casos sobre el estado base.
.DESCRIPTION
  Requiere que el estado base ya este desplegado (gitlab/base/Desplegar-Base.ps1).
  No borra nada: crea o actualiza variables, ficheros, el historial de CP-02,
  el token de CP-02 y la proteccion de rama de CP-03. Es re-ejecutable.
  Al terminar comprueba que todo el estado vulnerable esta presente.
#>
. (Join-Path $PSScriptRoot 'Casos-Comun.ps1')

Push-Location $DirDocker
try {
    Paso 'Abriendo la API de GitLab (tarda cerca de un minuto)'
    Abrir-Api (Leer-Env)
    Aplicar-Casos
    Paso 'Comprobando el estado vulnerable'
    $dif = @(Comparar-Casos)
}
finally { Cerrar-Api; Pop-Location }

if ($dif.Count -eq 0) { Write-Host 'Estado inicial vulnerable aplicado.' -ForegroundColor Green; exit 0 }
Write-Host "$($dif.Count) diferencias:" -ForegroundColor Yellow
$dif | ForEach-Object { Write-Host "  - $_" }
exit 1

<#
.SYNOPSIS
  Comprueba que el estado inicial vulnerable de los cinco casos esta presente.
  No cambia la configuracion.
#>
. (Join-Path $PSScriptRoot 'Casos-Comun.ps1')

Push-Location $DirDocker
try {
    Paso 'Abriendo la API de GitLab (tarda cerca de un minuto)'
    Abrir-Api (Leer-Env)
    Paso 'Comparando con casos.json'
    $dif = @(Comparar-Casos)
}
finally { Cerrar-Api; Pop-Location }

if ($dif.Count -eq 0) { Write-Host 'El estado vulnerable de los cinco casos esta presente.' -ForegroundColor Green; exit 0 }
Write-Host "$($dif.Count) diferencias con casos.json:" -ForegroundColor Yellow
$dif | ForEach-Object { Write-Host "  - $_" }
exit 1

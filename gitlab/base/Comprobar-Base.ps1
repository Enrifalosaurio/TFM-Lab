<#
.SYNOPSIS
  Compara el GitLab del laboratorio con el estado base (base.json).
.DESCRIPTION
  No cambia la configuracion. Crea un token temporal de root para leer la API
  y lo revoca al terminar. Sale con codigo 1 si hay diferencias.
#>
. (Join-Path $PSScriptRoot 'Comun.ps1')

$valores = Leer-Env
Push-Location $DirDocker
try {
    Paso 'Abriendo la API de GitLab (tarda cerca de un minuto)'
    Abrir-Api $valores
    Paso 'Comparando con base.json'
    $diferencias = @(Comparar-Base)
}
finally {
    Cerrar-Api
    Pop-Location
}

if ($diferencias.Count -eq 0) {
    Write-Host 'GitLab coincide con el estado base.' -ForegroundColor Green
    exit 0
}
Write-Host "$($diferencias.Count) diferencias con el estado base:" -ForegroundColor Yellow
$diferencias | ForEach-Object { Write-Host "  - $_" }
exit 1

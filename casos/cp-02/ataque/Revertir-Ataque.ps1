<#
.SYNOPSIS
  CP-02 no deja cambios estructurales (solo lee el historial y el token, y lanza
  un pipeline normal en main). Esta reversion borra los pipelines que lanzo el
  ataque por la API, para dejar el proyecto limpio. Usa root solo para limpiar.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')
Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $id = Id-Proyecto 'tfm/equipo-a/app-objetivo'
    $n = 0
    foreach ($p in Api-Lista "/projects/$id/pipelines?ref=main&source=api") { try { Api DELETE "/projects/$id/pipelines/$($p.id)" | Out-Null; $n++ } catch { } }
    Write-Host "Pipelines de API en main eliminados: $n. Estado inicial de CP-02 restaurado." -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

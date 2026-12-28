<#
.SYNOPSIS
  Limpia la huella del ataque de CP-01: borra la rama del ataque y sus pipelines,
  dejando app-objetivo en su estado inicial. Usa root solo para la limpieza.
  La configuracion vulnerable se restaura, si hiciera falta, con
  casos/Desplegar-Casos.ps1 (idempotente); este ataque no toca la rama main.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

$proyecto = 'tfm/equipo-a/app-objetivo'
$rama = 'ataque-cp01'
Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $id = Id-Proyecto $proyecto
    foreach ($p in Api-Lista "/projects/$id/pipelines?ref=$rama") { try { Api DELETE "/projects/$id/pipelines/$($p.id)" | Out-Null } catch { } }
    try { Api DELETE "/projects/$id/repository/branches/$([Uri]::EscapeDataString($rama))" | Out-Null; Write-Host "Rama $rama eliminada." } catch { Write-Host "La rama $rama no existia." }
    Write-Host 'Estado inicial restaurado (CP-01).' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

<#
.SYNOPSIS
  Limpia CP-05: elimina el contenedor dejado en el motor compartido, borra las
  ramas de ataque (cp05-objetivo en app-objetivo, ataque-cp05 en app-p3) y sus
  pipelines. Usa root/host solo para limpiar.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')
Push-Location $DirDocker
try {
    try { Docker-Lab compose exec -T dind docker rm -f cp05-obj-deploy *> $null } catch { }
    Abrir-Api (Leer-Env)
    foreach ($par in @(@('tfm/equipo-a/app-objetivo', 'cp05-objetivo'), @('tfm/equipo-b/app-p3', 'ataque-cp05'))) {
        $id = Id-Proyecto $par[0]; $rama = $par[1]
        foreach ($p in Api-Lista "/projects/$id/pipelines?ref=$rama") { try { Api DELETE "/projects/$id/pipelines/$($p.id)" | Out-Null } catch { } }
        try { Api DELETE "/projects/$id/repository/branches/$([Uri]::EscapeDataString($rama))" | Out-Null } catch { }
    }
    Write-Host 'Contenedor, ramas y pipelines de CP-05 eliminados.' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

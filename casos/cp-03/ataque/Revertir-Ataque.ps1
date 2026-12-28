<#
.SYNOPSIS
  Restaura la rama main al estado inicial vulnerable: devuelve .gitlab-ci.yml al
  contenido de casos/estado-inicial/ y borra los pipelines que lanzo el ataque.
  Usa root solo para limpiar.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')
Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $id = Id-Proyecto 'tfm/equipo-a/app-objetivo'
    Subir-Fichero $id '.gitlab-ci.yml' (Leer-Caso 'estado-inicial/app-objetivo.gitlab-ci.yml') 'CP-03 revertir: restaurar estado inicial [skip ci]'
    $n = 0
    foreach ($p in Api-Lista "/projects/$id/pipelines?ref=main") {
        $tieneDeploy = Api-Lista "/projects/$id/pipelines/$($p.id)/jobs" | Where-Object { $_.name -eq 'deploy-cp03' }
        if ($tieneDeploy) { try { Api DELETE "/projects/$id/pipelines/$($p.id)" | Out-Null; $n++ } catch { } }
    }
    Write-Host "main restaurada; pipelines de CP-03 eliminados: $n." -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

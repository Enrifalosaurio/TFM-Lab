<#
.SYNOPSIS
  Devuelve la plantilla del proveedor (componente-ci/ci-template.yml) a su version
  benigna del estado inicial y borra los pipelines del objetivo que lanzo el ataque.
  Usa root solo para limpiar.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')
Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $idProv = Id-Proyecto 'tfm/proveedor/componente-ci'
    Subir-Fichero $idProv 'ci-template.yml' (Leer-Caso 'cp-04/vulnerable/ci-template.yml') 'CP-04 revertir: plantilla benigna [skip ci]'
    $idObj = Id-Proyecto 'tfm/equipo-a/app-objetivo'
    $n = 0
    foreach ($p in Api-Lista "/projects/$idObj/pipelines?ref=main&source=api") {
        $tiene = Api-Lista "/projects/$idObj/pipelines/$($p.id)/jobs" | Where-Object { $_.name -eq 'proveedor-extra' }
        if ($tiene) { try { Api DELETE "/projects/$idObj/pipelines/$($p.id)" | Out-Null; $n++ } catch { } }
    }
    Write-Host "Plantilla del proveedor restaurada; pipelines de CP-04 eliminados: $n." -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

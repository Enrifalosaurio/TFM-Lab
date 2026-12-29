<#
.SYNOPSIS
  Deshace la mitigacion de CP-04: devuelve el .gitlab-ci.yml del objetivo al estado
  inicial vulnerable (include SIN 'ref'). Idempotente.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

$objetivo = 'tfm/equipo-a/app-objetivo'

Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $idObj = Id-Proyecto $objetivo
    Paso "CP-04 revertir: include sin 'ref' (estado inicial)"
    Subir-Fichero $idObj '.gitlab-ci.yml' (Leer-Caso 'estado-inicial/app-objetivo.gitlab-ci.yml') 'CP-04 revertir: include sin ref [skip ci]'
    $v = Api-Lista "/projects/$idObj/variables" | Where-Object { $_.key -eq 'REGISTRY_TOKEN_CP04' }
    if ($v -and ($v.masked -or $v.protected)) { Api PUT "/projects/$idObj/variables/REGISTRY_TOKEN_CP04" @{ masked = $false; protected = $false } | Out-Null }
    Write-Host 'CP-04 vuelto al estado inicial vulnerable.' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

<#
.SYNOPSIS
  Deshace la mitigacion de CP-01: devuelve la variable DEPLOY_TOKEN_CP01 al estado
  inicial vulnerable (masked=false, protected=false). Idempotente.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

$proyecto = 'tfm/equipo-a/app-objetivo'
$clave = 'DEPLOY_TOKEN_CP01'

Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $id = Id-Proyecto $proyecto
    Paso "CP-01 revertir: $clave sin enmascarar ni proteger"
    $v = Api-Lista "/projects/$id/variables" | Where-Object { $_.key -eq $clave }
    if ($v -and ($v.masked -or $v.protected)) {
        Api PUT "/projects/$id/variables/$clave" @{ masked = $false; protected = $false } | Out-Null
    }
    Write-Host 'CP-01 vuelto al estado inicial vulnerable.' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

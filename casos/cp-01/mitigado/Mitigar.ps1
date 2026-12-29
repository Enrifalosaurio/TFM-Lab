<#
.SYNOPSIS
  CP-01 (CICD-SEC-4): PBAC insuficiente sobre una variable CI/CD. Contramedida:
  marca la variable DEPLOY_TOKEN_CP01 como PROTEGIDA y ENMASCARADA. Idempotente.
  Verificacion: volver a ejecutar cp-01/ataque/Atacar.ps1; al estar protegida, la
  variable no se inyecta en el pipeline de una rama no protegida y el testigo no
  aparece (el ataque FALLA).
.DESCRIPTION
  - protected=true: la variable solo se expone en ramas/tags protegidos, no en la
    rama de ataque que crea P1.
  - masked=true: su valor no se imprimiria en los registros aunque se referenciara.
  Cada caso protege su propia variable; la misma medida vale para el resto de
  variables sensibles (las de CP-02/CP-04/CP-05 las protegen sus mitigaciones).
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

$proyecto = 'tfm/equipo-a/app-objetivo'
$clave = 'DEPLOY_TOKEN_CP01'

Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $id = Id-Proyecto $proyecto

    Paso "CP-01: proteger y enmascarar la variable $clave"
    $v = Api-Lista "/projects/$id/variables" | Where-Object { $_.key -eq $clave }
    if (-not $v) { throw "No existe la variable $clave en $proyecto. Despliega antes el estado inicial." }
    if ($v.masked -and $v.protected) { Write-Host "   ya esta protegida y enmascarada" }
    else {
        Api PUT "/projects/$id/variables/$clave" @{ masked = $true; protected = $true } | Out-Null
        Write-Host "   $clave -> masked=true, protected=true"
    }
    Write-Host 'CP-01 mitigado. Verifica con cp-01/ataque/Atacar.ps1 (debe FALLAR).' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

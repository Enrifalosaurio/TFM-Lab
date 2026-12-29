<#
.SYNOPSIS
  CP-04 (CICD-SEC-3): abuso de la cadena de dependencias. Contramedida: FIJAR el
  'ref' del include de la plantilla del proveedor a un commit concreto, para que
  el pipeline del objetivo deje de resolver contra el HEAD del proveedor. Asi un
  cambio de P2 ya no entra en el pipeline del objetivo sin revision. Idempotente.
.DESCRIPTION
  Se fija al commit actual (limpio) de la rama main del proveedor. El include pasa
  de:  - project: 'tfm/proveedor/componente-ci'
         file: 'ci-template.yml'
  a lo mismo con  ref: '<sha>'  anadido.
  NOTA: para que la fijacion AGUANTE hace falta que la definicion del pipeline del
  consumidor no sea reescribible por cualquiera; de eso se encarga CP-03 (main
  protegida). Por eso el orden acordado aplica CP-03 antes que CP-04. Actualizar
  el ref a una version nueva del componente es una decision revisada del equipo.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

$objetivo = 'tfm/equipo-a/app-objetivo'
$proveedor = 'tfm/proveedor/componente-ci'
$fichero = '.gitlab-ci.yml'

Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $idObj = Id-Proyecto $objetivo
    $idProv = Id-Proyecto $proveedor

    Paso "CP-04: fijar el ref del include al commit actual del proveedor"
    $sha = (Api GET "/projects/$idProv/repository/branches/main").commit.id
    if (-not $sha) { throw "No se pudo leer el commit actual de $proveedor." }
    Write-Host "   commit del proveedor a fijar: $sha"

    # Partimos del pipeline inicial canonico y le inyectamos el ref en el include.
    $base = Leer-Caso 'estado-inicial/app-objetivo.gitlab-ci.yml'
    if ($base -match "ref:\s*'") { Write-Host "   (el fichero base ya trae un ref; se rehace con el sha actual)" }
    # Inserta 'ref' justo despues de la linea file: del include (dos espacios mas que el guion).
    $pin = [regex]::Replace($base, "(?m)^(\s*)file:\s*'ci-template\.yml'\s*$", "`$1file: 'ci-template.yml'`n`$1ref: '$sha'")
    if ($pin -eq $base) { throw "No se encontro la linea file: 'ci-template.yml' para fijar el ref." }

    Subir-Fichero $idObj $fichero $pin "CP-04 mitigado: fijar el ref del include a $sha [skip ci]"
    Write-Host "   include fijado a ref '$sha' en $objetivo/$fichero"

    Paso "CP-04: enmascarar y proteger la variable REGISTRY_TOKEN_CP04"
    $v = Api-Lista "/projects/$idObj/variables" | Where-Object { $_.key -eq 'REGISTRY_TOKEN_CP04' }
    if ($v -and -not ($v.masked -and $v.protected)) {
        Api PUT "/projects/$idObj/variables/REGISTRY_TOKEN_CP04" @{ masked = $true; protected = $true } | Out-Null
        Write-Host "   REGISTRY_TOKEN_CP04 -> masked=true, protected=true"
    }
    elseif ($v) { Write-Host "   la variable ya esta enmascarada y protegida" }

    Write-Host 'CP-04 mitigado. Verifica con cp-04/ataque/Atacar.ps1 (debe FALLAR).' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

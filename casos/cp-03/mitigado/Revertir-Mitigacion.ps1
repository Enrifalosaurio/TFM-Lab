<#
.SYNOPSIS
  Deshace la mitigacion de CP-03 y devuelve el estado inicial vulnerable: rama main
  con push/merge de Developer (30) y runner R2 no protegido. Idempotente.
  (Desplegar-Casos.ps1 tambien restaura este estado; este script lo hace solo para CP-03.)
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

$proyecto = 'tfm/equipo-a/app-objetivo'
$rama = 'main'
$runnerDeploy = 'R2-runner-deploy'

Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $id = Id-Proyecto $proyecto

    Paso "CP-03 revertir: rama '$rama' con push/merge de Developer (30)"
    $actual = Api-Lista "/projects/$id/protected_branches" | Where-Object { $_.name -eq $rama }
    $ok = $actual -and ("$($actual.push_access_levels.access_level)/$($actual.merge_access_levels.access_level)" -eq '30/30')
    if (-not $ok) {
        if ($actual) { Api DELETE "/projects/$id/protected_branches/$([Uri]::EscapeDataString($rama))" | Out-Null }
        Api POST "/projects/$id/protected_branches" @{ name = $rama; push_access_level = 30; merge_access_level = 30 } | Out-Null
    }

    Paso "CP-03 revertir: runner $runnerDeploy no protegido"
    $r = Api-Lista '/runners/all' | Where-Object { $_.description -eq $runnerDeploy } | Select-Object -First 1
    if ($r) {
        $d = Api GET "/runners/$($r.id)"
        if ($d.access_level -ne 'not_protected') { Api PUT "/runners/$($r.id)" @{ access_level = 'not_protected' } | Out-Null }
    }

    Write-Host 'CP-03 vuelto al estado inicial vulnerable.' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

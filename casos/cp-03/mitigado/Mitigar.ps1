<#
.SYNOPSIS
  CP-03 (CICD-SEC-1): control de flujo insuficiente. Contramedida sobre el estado
  inicial: cierra la rama main a rol Developer (push/merge solo Maintainer) y
  marca el runner de despliegue R2 como PROTEGIDO (solo ramas/tags protegidos).
  Idempotente. Lo aplica un mantenedor (API con sesion de administrador), no un
  perfil de ataque. Verificacion: volver a ejecutar cp-03/ataque/Atacar.ps1, que
  ahora debe FALLAR (el push directo de P1 a main se rechaza).
.DESCRIPTION
  GitLab CE no permite EXIGIR la aprobacion de una segunda persona en un Merge
  Request (es funcion de Premium/Ultimate); en CE el control de flujo se refuerza
  protegiendo la rama y el runner. La aprobacion obligatoria se cita en la memoria
  como control de referencia.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

$proyecto = 'tfm/equipo-a/app-objetivo'
$rama = 'main'
$runnerDeploy = 'R2-runner-deploy'

Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $id = Id-Proyecto $proyecto

    Paso "CP-03: proteger la rama '$rama' (push/merge solo Maintainer)"
    $actual = Api-Lista "/projects/$id/protected_branches" | Where-Object { $_.name -eq $rama }
    $ok = $actual -and ("$($actual.push_access_levels.access_level)/$($actual.merge_access_levels.access_level)" -eq '40/40')
    if ($ok) { Write-Host "   ya protegida (push/merge=Maintainer)" }
    else {
        if ($actual) { Api DELETE "/projects/$id/protected_branches/$([Uri]::EscapeDataString($rama))" | Out-Null }
        Api POST "/projects/$id/protected_branches" @{ name = $rama; push_access_level = 40; merge_access_level = 40 } | Out-Null
        Write-Host "   main protegida: push=Maintainer, merge=Maintainer"
    }

    Paso "CP-03: proteger el runner de despliegue ($runnerDeploy)"
    $r = Api-Lista '/runners/all' | Where-Object { $_.description -eq $runnerDeploy } | Select-Object -First 1
    if (-not $r) { Write-Warning "No se encuentra el runner '$runnerDeploy'." }
    else {
        $d = Api GET "/runners/$($r.id)"
        if ($d.access_level -eq 'ref_protected') { Write-Host "   runner ya protegido (ref_protected)" }
        else { Api PUT "/runners/$($r.id)" @{ access_level = 'ref_protected' } | Out-Null; Write-Host "   runner '$runnerDeploy' marcado como protegido (ref_protected)" }
    }

    Write-Host 'CP-03 mitigado. Verifica con cp-03/ataque/Atacar.ps1 (debe FALLAR).' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

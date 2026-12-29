<#
.SYNOPSIS
  Deshace la mitigacion de CP-05: devuelve R3 a privilegiado y retira la regla que
  cierra la API del motor Docker a los jobs. Vuelve al estado inicial vulnerable.
  Idempotente.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $idObj = Id-Proyecto 'tfm/equipo-a/app-objetivo'
    $v = Api-Lista "/projects/$idObj/variables" | Where-Object { $_.key -eq 'PROD_DEPLOY_KEY_CP05' }
    if ($v -and ($v.masked -or $v.protected)) { Api PUT "/projects/$idObj/variables/PROD_DEPLOY_KEY_CP05" @{ masked = $false; protected = $false } | Out-Null }

    Paso 'CP-05 revertir: R3 de nuevo privilegiado'
    Docker-Lab compose exec -T runner-shared sh -c "grep -q 'privileged = true' /etc/gitlab-runner/config.toml && echo ya || sed -i 's/privileged = false/privileged = true/' /etc/gitlab-runner/config.toml"
    Docker-Lab compose restart runner-shared | Out-Null

    Paso 'CP-05 revertir: reabrir la API del motor (quitar la regla)'
    Docker-Lab compose exec -T dind sh -c "for ch in DOCKER-USER INPUT; do while iptables -C `$ch -i docker0 -p tcp --dport 2375 -j DROP 2>/dev/null; do iptables -D `$ch -i docker0 -p tcp --dport 2375 -j DROP; done; done"

    Write-Host 'CP-05 vuelto al estado inicial vulnerable.' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

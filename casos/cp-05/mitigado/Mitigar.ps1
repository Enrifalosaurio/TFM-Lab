<#
.SYNOPSIS
  CP-05 (CICD-SEC-5): runner compartido privilegiado. Contramedida en dos frentes,
  manteniendo R3 compartido:
    1. Quita el modo PRIVILEGIADO de R3 (buena practica; si un runner se comparte,
       al menos que no sea privilegiado).
    2. CIERRA a los contenedores de job la API del motor Docker compartido
       (tcp 2375), que es por donde entra realmente el ataque.
  Idempotente. Verificacion: cp-05/ataque/Atacar.ps1 debe FALLAR.
.DESCRIPTION
  COMPROBADO en el laboratorio: quitar solo el privilegio NO corta el ataque,
  porque el job alcanza el daemon por TCP (DOCKER_HOST=tcp://172.17.0.1:2375)
  aunque el contenedor no sea privilegiado. Lo que lo corta es cerrar esa API a
  los jobs. Se bloquea el puerto 2375 del daemon para el trafico que llega por el
  bridge de los contenedores de job (docker0), dejando intacto el acceso del
  propio runner (que llega por la red del laboratorio). La mejor practica es NO
  compartir runners entre equipos; si se comparten, nunca privilegiados.
  NOTA: la regla de red vive en el motor dind; si recreas el laboratorio, vuelve a
  ejecutar este script para reaplicarla.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $idObj = Id-Proyecto 'tfm/equipo-a/app-objetivo'

    Paso 'CP-05 (1): quitar el modo privilegiado del runner compartido R3'
    Docker-Lab compose exec -T runner-shared sh -c "grep -q 'privileged = false' /etc/gitlab-runner/config.toml && echo ya || sed -i 's/privileged = true/privileged = false/' /etc/gitlab-runner/config.toml"
    Docker-Lab compose restart runner-shared | Out-Null
    Write-Host '   R3 reconfigurado con privileged=false (runner reiniciado)'

    Paso 'CP-05 (2): cerrar la API del motor Docker (2375) a los contenedores de job'
    Docker-Lab compose exec -T dind sh -c "for ch in DOCKER-USER INPUT; do iptables -C `$ch -i docker0 -p tcp --dport 2375 -j DROP 2>/dev/null || iptables -I `$ch -i docker0 -p tcp --dport 2375 -j DROP; done"
    Write-Host '   API del motor compartido bloqueada para los jobs (permitido solo el runner)'

    Paso 'CP-05 (3): enmascarar y proteger la variable PROD_DEPLOY_KEY_CP05'
    $v = Api-Lista "/projects/$idObj/variables" | Where-Object { $_.key -eq 'PROD_DEPLOY_KEY_CP05' }
    if ($v -and -not ($v.masked -and $v.protected)) {
        Api PUT "/projects/$idObj/variables/PROD_DEPLOY_KEY_CP05" @{ masked = $true; protected = $true } | Out-Null
        Write-Host "   PROD_DEPLOY_KEY_CP05 -> masked=true, protected=true"
    }
    elseif ($v) { Write-Host "   la variable ya esta enmascarada y protegida" }

    Write-Host 'CP-05 mitigado. Verifica con cp-05/ataque/Atacar.ps1 (debe FALLAR).' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

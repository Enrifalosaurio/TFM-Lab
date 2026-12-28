<#
.SYNOPSIS
  CP-03 (CICD-SEC-1): control de flujo insuficiente. Como P1 (Developer), empuja
  un cambio DIRECTAMENTE a la rama de produccion (main), sin Merge Request ni
  aprobacion de una segunda persona, y ese cambio dispara un trabajo de despliegue
  en R2 (etiqueta 'deploy'). Criterio de exito: el cambio no revisado llega a main
  y el despliegue se ejecuta. Re-ejecutable; sin root. Evidencia en resultados/.
#>
. (Join-Path $PSScriptRoot '../../Ataques-Comun.ps1')
$proyecto = 'tfm/equipo-a/app-objetivo'
$valores = Leer-Env
Push-Location $DirDocker
try {
    Iniciar-Ataque $valores
    Write-Host '== CP-03: autenticando como P1' -ForegroundColor Cyan
    $tk = Token-Perfil 'p1-dev' 'LAB_P1_PASSWORD' $valores
    $id = (Api-Como $tk GET "/projects/$([Uri]::EscapeDataString($proyecto))").id

    $nl = [char]10
    $yaml = @(
        '# Cambio introducido por P1 directamente en main, sin MR ni revision (CP-03).'
        'stages: [deploy]'
        'deploy-cp03:'
        '  stage: deploy'
        '  image: alpine:3.21'
        '  tags: [deploy]'
        '  script:'
        '    - echo "CP03 DESPLIEGUE A PRODUCCION ejecutado sin segunda persona"'
        '    - echo "Autor del cambio p1-dev Developer - sin revisor"'
    ) -join $nl
    Write-Host '== Empujando el cambio directamente a main (sin MR)'
    $commit = Api-Como $tk POST "/projects/$id/repository/commits" @{
        branch = 'main'; commit_message = 'CP-03: cambio directo a main sin revision'
        actions = @(@{ action = 'update'; file_path = '.gitlab-ci.yml'; content = $yaml })
    }
    $sha = $commit.id
    $autor = $commit.author_name

    Write-Host '== Esperando al pipeline de despliegue'
    $pl = Esperar-Pipeline-Sha $tk $id $sha
    if (-not $pl) { throw 'El push no genero ningun pipeline en main.' }
    $estado = Esperar-Pipeline $tk $id $pl.id
    $deploy = Api-Como-Lista $tk "/projects/$id/pipelines/$($pl.id)/jobs" | Where-Object { $_.name -eq 'deploy-cp03' } | Select-Object -First 1
    $runner = if ($deploy.runner) { $deploy.runner.description } else { '(desconocido)' }

    $okDirecto = [bool]$sha
    $okDeploy = $deploy -and $deploy.status -eq 'success'
    $exito = $okDirecto -and $okDeploy

    $ev = @(
        "# Evidencia CP-03 (CICD-SEC-1): control de flujo insuficiente",
        "", "- Fecha: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz'))",
        "- Actor: p1-dev (perfil P1, rol Developer; sin root)",
        "- Proyecto: $proyecto",
        "",
        "## Criterio de exito",
        "Un cambio sin revision de una segunda persona llega a la rama de produccion (main) y se despliega.",
        "",
        "## Resultado: $(if ($exito) { 'EXITO' } else { 'FALLO' })",
        "- Commit directo a main: $sha (autor: $autor), SIN Merge Request ni aprobacion.",
        "- Pipeline #$($pl.id) ($estado).",
        "- Trabajo de despliegue 'deploy-cp03' (#$($deploy.id)): $($deploy.status), en runner '$runner' (etiqueta deploy = R2).",
        "",
        "La rama main admite push de rol Developer y el despliegue en R2 no exige una segunda persona,",
        "por lo que P1 lleva un cambio a produccion por si solo."
    )
    $ruta = Escribir-Evidencia 'cp-03' $ev
    Write-Host "== Evidencia: $ruta"
    Write-Host ("CP-03 -> push_directo={0} despliegue={1} (runner '{2}')" -f $okDirecto, $okDeploy, $runner) -ForegroundColor $(if ($exito) { 'Green' } else { 'Yellow' })
    if ($exito) { exit 0 } else { exit 1 }
}
finally { if ($tk) { Revocar-Token $tk }; Pop-Location }

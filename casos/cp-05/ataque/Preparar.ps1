<#
.SYNOPSIS
  Montaje de CP-05 (no es el ataque). Precarga el cliente Docker en el motor
  compartido 'dind' de R3 (el laboratorio no tiene salida a Internet, igual que el
  resto de imagenes del lab). Idempotente. Es tarea de infraestructura del lab,
  no parte de la vulnerabilidad. Compatible con PowerShell 5.1 y 7.
#>
. (Join-Path $PSScriptRoot '../../Ataques-Comun.ps1')
Push-Location $DirDocker
try {
    $ya = $false
    try { Docker-Lab compose exec -T dind docker image inspect docker:29.9.1-dind *> $null; $ya = ($LASTEXITCODE -eq 0) } catch { }
    if ($ya) { Write-Host 'Cliente Docker ya presente en el motor de R3.' -ForegroundColor Green; return }
    Write-Host 'Cargando el cliente Docker en el motor compartido de R3...'
    $tmp = Join-Path ([IO.Path]::GetTempPath()) 'cp05-docker.tar'
    Docker-Lab save -o $tmp docker:29.9.1-dind
    # Copiar el .tar al contenedor dind y cargarlo alli (sin canalizar bytes por PowerShell,
    # para que funcione igual en 5.1 y en 7).
    Docker-Lab compose cp $tmp dind:/cp05-docker.tar
    Docker-Lab compose exec -T dind docker load -i /cp05-docker.tar
    Docker-Lab compose exec -T dind rm -f /cp05-docker.tar
    Remove-Item $tmp -ErrorAction SilentlyContinue
    Write-Host 'Preparado.' -ForegroundColor Green
}
finally { Pop-Location }

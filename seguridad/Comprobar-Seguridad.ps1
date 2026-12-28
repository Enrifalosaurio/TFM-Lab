<#
.SYNOPSIS
  Lanza el pipeline de comprobaciones de tfm/seguridad y muestra el informe.
  No vuelve a desplegar nada; usa lo que ya creo Desplegar-Seguridad.ps1.
  Compatible con PowerShell 5.1 y 7.
#>
. (Join-Path $PSScriptRoot '../gitlab/base/Comun.ps1')
$Cfg = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'seguridad.json')) | ConvertFrom-Json
Push-Location $DirDocker
try {
    Abrir-Api (Leer-Env)
    $proy = Buscar-Proyecto $Cfg.control
    if (-not $proy) { throw "No existe '$($Cfg.control)'. Ejecuta antes Desplegar-Seguridad.ps1." }
    Paso 'Lanzando el pipeline de comprobaciones'
    $pl = Api POST "/projects/$($proy.id)/pipeline" @{ ref = 'main' }
    $limite = (Get-Date).AddMinutes(8)
    do {
        Start-Sleep -Seconds 4
        $estado = (Api GET "/projects/$($proy.id)/pipelines/$($pl.id)").status
    } while (@('success', 'failed', 'canceled', 'skipped') -notcontains $estado -and (Get-Date) -lt $limite)
    Write-Host "   pipeline #$($pl.id): $estado"
    $job = Api-Lista "/projects/$($proy.id)/pipelines/$($pl.id)/jobs" | Where-Object { $_.name -eq 'informe' } | Select-Object -First 1
    if ($job) {
        try {
            $txt = Api GET "/projects/$($proy.id)/jobs/$($job.id)/artifacts/informe.md"
            Write-Host "`n----- informe.md -----`n$txt"
        }
        catch { Write-Warning 'No se pudo descargar informe.md; revisa el pipeline en la interfaz.' }
    }
}
finally { Cerrar-Api; Pop-Location }

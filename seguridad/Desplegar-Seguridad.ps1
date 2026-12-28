<#
.SYNOPSIS
  Crea (o actualiza) el proyecto de control tfm/seguridad y sus comprobaciones
  automaticas, que SOLO AVISAN sobre el estado vulnerable. Idempotente. Compatible
  con PowerShell 5.1 y 7. Requiere el estado base y el estado inicial de los casos.
.DESCRIPTION
  - Crea el proyecto tfm/seguridad (fuera del alcance de escritura de P1/P2/P3).
  - Crea un token de GRUPO de minimo privilegio (Maintainer, scope api, vida corta)
    y lo guarda como variable CONTROL_TOKEN enmascarada y protegida. Nunca root.
  - Precarga en el motor de los runners las imagenes de las comprobaciones.
  - Sube el pipeline y los chequeos, y habilita un runner.
  Con -Ejecutar, lanza el pipeline de comprobaciones y muestra el informe.
#>
param([switch]$Ejecutar)

. (Join-Path $PSScriptRoot '../gitlab/base/Comun.ps1')
$Cfg = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'seguridad.json')) | ConvertFrom-Json

function Existe-En-Arbol($id, $ruta) {
    try { $sub = Api-Lista "/projects/$id/repository/tree?recursive=true" }
    catch { return $false }   # arbol vacio (proyecto recien creado) -> no existe
    [bool]($sub | Where-Object { $_.path -eq $ruta -and $_.type -eq 'blob' })
}

function Precache-Motor($imagen, $motor) {
    $ya = $false
    try { Docker-Lab compose exec -T $motor docker image inspect $imagen *> $null; $ya = ($LASTEXITCODE -eq 0) } catch { }
    if ($ya) { Write-Host "   imagen ya presente en ${motor}: $imagen"; return }
    Write-Host "   cargando imagen en el motor ${motor}: $imagen"
    # Solo se descarga si no esta ya en el equipo (la red interna no tiene salida).
    if (-not (& docker images -q $imagen)) { Docker-Lab pull $imagen | Out-Null }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) 'seg-img.tar'
    Docker-Lab save -o $tmp $imagen
    # El .tar va a la RAIZ del contenedor (dind monta sobre /tmp y lo ocultaria).
    Docker-Lab compose cp $tmp "${motor}:/seg-img.tar"
    Docker-Lab compose exec -T $motor docker load -i /seg-img.tar | Out-Null
    Docker-Lab compose exec -T $motor rm -f /seg-img.tar
    Remove-Item $tmp -ErrorAction SilentlyContinue
}

Push-Location $DirDocker
try {
    $valores = Leer-Env
    Abrir-Api $valores

    Paso 'Proyecto de control tfm/seguridad'
    $grupo = Buscar-Grupo $Cfg.grupo
    if (-not $grupo) { throw "No existe el grupo '$($Cfg.grupo)'. Despliega antes el estado base." }
    $nombreProy = ($Cfg.control -split '/')[-1]
    $proy = Buscar-Proyecto $Cfg.control
    if (-not $proy) {
        $proy = Api POST '/projects' @{ name = $nombreProy; path = $nombreProy; namespace_id = $grupo.id; visibility = 'private'; initialize_with_readme = $false; description = 'Proyecto de control: comprobaciones automaticas de seguridad (solo avisan).' }
        Write-Host "   creado tfm/seguridad (id=$($proy.id))"
    }
    else { Write-Host "   ya existe (id=$($proy.id))" }
    $idSeg = $proy.id

    Paso 'Imagenes de las comprobaciones (en el motor propio del runner de control)'
    $motorControl = $Cfg.runner_control.motor
    # El motor dedicado es nuevo: ademas de las imagenes de los chequeos necesita
    # la imagen auxiliar del runner y la imagen por defecto del executor, que el
    # estado base solo precargo en dind/dind-ci. Sin salida a Internet para los jobs.
    $version = (Docker-Lab compose exec -T $Cfg.runner_control.servicio gitlab-runner --version | Where-Object { $_ -match '^Version:' }) -replace '^Version:\s*', ''
    $infra = @('alpine:3.21', "registry.gitlab.com/gitlab-org/gitlab-runner/gitlab-runner-helper:x86_64-v$version")
    foreach ($img in ($infra + $Cfg.imagenes)) { Precache-Motor $img $motorControl }

    Paso 'Token de control de minimo privilegio (Maintainer, api, vida corta)'
    $varExiste = Api-Lista "/projects/$idSeg/variables" | Where-Object { $_.key -eq 'CONTROL_TOKEN' }
    $tokActivo = Api-Lista "/groups/$($grupo.id)/access_tokens" | Where-Object { $_.name -eq $Cfg.token_control.nombre -and $_.active }
    if ($varExiste -and $tokActivo) {
        Write-Host '   ya hay token de grupo activo y variable CONTROL_TOKEN; no se rota'
    }
    else {
        foreach ($t in $tokActivo) { try { Api DELETE "/groups/$($grupo.id)/access_tokens/$($t.id)" | Out-Null } catch { } }
        $cad = (Get-Date).AddDays($Cfg.token_control.dias).ToString('yyyy-MM-dd')
        $nuevo = Api POST "/groups/$($grupo.id)/access_tokens" @{ name = $Cfg.token_control.nombre; scopes = @($Cfg.token_control.scopes); access_level = $Cfg.token_control.access_level; expires_at = $cad }
        $cuerpoVar = @{ value = $nuevo.token; masked = $true; protected = $true; variable_type = 'env_var' }
        if ($varExiste) { Api PUT "/projects/$idSeg/variables/CONTROL_TOKEN" $cuerpoVar | Out-Null }
        else { Api POST "/projects/$idSeg/variables" ($cuerpoVar + @{ key = 'CONTROL_TOKEN' }) | Out-Null }
        Write-Host "   token de grupo creado (caduca $cad) y guardado como CONTROL_TOKEN (enmascarado, protegido)"
    }

    Paso 'Pipeline y chequeos del proyecto de control'
    $acciones = @()
    foreach ($f in $Cfg.ficheros) {
        $local = Join-Path $PSScriptRoot (Join-Path 'control-repo' $f)
        $contenido = [IO.File]::ReadAllText($local).Replace("`r`n", "`n")
        $accion = if (Existe-En-Arbol $idSeg $f) { 'update' } else { 'create' }
        $acciones += @{ action = $accion; file_path = $f; content = $contenido }
    }
    Api POST "/projects/$idSeg/repository/commits" @{ branch = 'main'; commit_message = 'Comprobaciones automaticas de seguridad (solo avisan) [skip ci]'; actions = $acciones } | Out-Null
    Write-Host "   subidos $($acciones.Count) ficheros a tfm/seguridad"

    Paso 'Proteger la rama main del proyecto de control (para la variable protegida)'
    $prot = Api-Lista "/projects/$idSeg/protected_branches" | Where-Object { $_.name -eq 'main' }
    if (-not $prot) { try { Api POST "/projects/$idSeg/protected_branches" @{ name = 'main' } | Out-Null } catch { } }
    Start-Sleep -Seconds 2

    Paso 'Runner DEDICADO del proyecto de control (propio, protegido, no privilegiado)'
    # No se habilita R1/R2/R3: el proyecto de control usa su propio runner, con
    # su propio motor (dind-control), para no reproducir el runner compartido de
    # CP-05 ni mezclar el token de control (Maintainer) con los jobs de P1/P2/P3.
    $rc = $Cfg.runner_control
    $opciones = @{ tag_list = @($rc.etiqueta); run_untagged = $false; access_level = $rc.acceso; locked = $true; paused = $false }
    $existentes = @(Api-Lista '/runners/all' | Where-Object { $_.description -eq $rc.nombre })
    $locales = @(Ids-Runner-Local $rc.servicio)
    $real = $existentes | Where-Object { $locales -contains $_.id } | Select-Object -First 1
    if ($real) {
        Api PUT "/runners/$($real.id)" $opciones | Out-Null
        if ($locales.Count -gt 1) { Docker-Lab compose exec -T $rc.servicio gitlab-runner verify --delete }
        Write-Host "   runner '$($rc.nombre)' ya registrado (id=$($real.id)); opciones actualizadas"
    }
    else {
        foreach ($x in $existentes) { Api DELETE "/runners/$($x.id)" | Out-Null }
        $nuevo = $opciones + @{ runner_type = 'project_type'; project_id = $idSeg; description = $rc.nombre }
        $nuevo.tag_list = @($rc.etiqueta) -join ','
        $real = Api POST '/user/runners' $nuevo
        Docker-Lab compose exec -T $rc.servicio rm -f /etc/gitlab-runner/config.toml
        Docker-Lab compose exec -T $rc.servicio gitlab-runner register --non-interactive --url "http://$($valores['GITLAB_HOSTNAME'])" --token $real.token --executor docker --docker-image 'alpine:3.21' --template-config /templates/config.toml
        Write-Host "   runner '$($rc.nombre)' registrado (id=$($real.id)) sobre tfm/seguridad"
    }

    Write-Host 'Proyecto de control desplegado.' -ForegroundColor Green

    if ($Ejecutar) {
        Paso 'Lanzando el pipeline de comprobaciones'
        $pl = Api POST "/projects/$idSeg/pipeline" @{ ref = 'main' }
        $limite = (Get-Date).AddMinutes(8)
        do {
            Start-Sleep -Seconds 4
            $estado = (Api GET "/projects/$idSeg/pipelines/$($pl.id)").status
        } while (@('success', 'failed', 'canceled', 'skipped') -notcontains $estado -and (Get-Date) -lt $limite)
        Write-Host "   pipeline #$($pl.id): $estado"
        $job = Api-Lista "/projects/$idSeg/pipelines/$($pl.id)/jobs" | Where-Object { $_.name -eq 'informe' } | Select-Object -First 1
        if ($job) {
            try {
                $txt = Api GET "/projects/$idSeg/jobs/$($job.id)/artifacts/informe.md"
                Write-Host "`n----- informe.md -----`n$txt"
            }
            catch { Write-Warning 'No se pudo descargar informe.md; revisa el pipeline en la interfaz.' }
        }
    }
}
finally { Cerrar-Api; Pop-Location }

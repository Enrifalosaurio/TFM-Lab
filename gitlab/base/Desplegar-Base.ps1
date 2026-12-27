<#
.SYNOPSIS
  Lleva el laboratorio al estado base descrito en base.json.
.DESCRIPTION
  Levanta los servicios, precarga las imagenes de los trabajos y configura
  GitLab con su API: ajustes, grupos, proyectos, usuarios y runners. Despues
  ejecuta la prueba de humo y compara el resultado con base.json.

  Sin parametros crea lo que falte y corrige lo que haya cambiado, pero no
  borra lo que se haya anadido (variables, ramas, proyectos...).
.PARAMETER DesdeCero
  Borra antes TODOS los datos del laboratorio (docker compose down -v). Es la
  forma de restaurar el estado base exacto. Pide confirmacion.
.PARAMETER Forzar
  Con -DesdeCero, no pide confirmacion.
#>
param([switch]$DesdeCero, [switch]$Forzar)

. (Join-Path $PSScriptRoot 'Comun.ps1')

# --- Comprobaciones previas (antes de tocar nada) ---------------------------
$valores = Leer-Env
$faltan = @(@('GITLAB_ROOT_PASSWORD') + @($Base.usuarios | ForEach-Object { $_.clave_env }) | Where-Object { -not $valores[$_] })
if ($faltan.Count -gt 0) { throw "Faltan variables en docker/.env: $($faltan -join ', '). Mira docker/.env.example." }

# Deja main con la proteccion por defecto: solo Maintainer puede subir y fusionar.
# Al crear un proyecto, GitLab protege main por su cuenta unos instantes despues.
# Por eso en los proyectos nuevos se espera a que lo haga, y si aun asi coinciden
# las dos peticiones (GitLab responde 409 o 422) se vuelve a leer y se repite.
function Proteger-Main($id, $nuevo) {
    $espera = 0; if ($nuevo) { $espera = 20 }
    for ($i = 0; $i -lt ($espera + 10); $i++) {
        $main = Api-Lista "/projects/$id/protected_branches" | Where-Object { $_.name -eq 'main' }
        if ($main -and ("$($main.push_access_levels.access_level)/$($main.merge_access_levels.access_level)" -eq '40/40')) { return }
        if ($main -or $i -ge $espera) {
            try {
                if ($main) { Api DELETE "/projects/$id/protected_branches/main" | Out-Null }
                Api POST "/projects/$id/protected_branches" @{ name = 'main'; push_access_level = 40; merge_access_level = 40 } | Out-Null
            }
            catch { if ("$_" -notmatch 'rechazado POST .*(409|422)') { throw } }
        }
        Start-Sleep -Seconds 1
    }
    throw "No se ha podido proteger la rama main del proyecto $id."
}

$ImagenTrabajo = 'alpine:3.21'
$diferencias = @()
Push-Location $DirDocker
try {
    # --- 1. Servicios --------------------------------------------------------
    if ($DesdeCero) {
        if (-not $Forzar) {
            Write-Host 'Se van a borrar TODOS los datos del laboratorio: GitLab, runners, imagenes y registro del receptor.' -ForegroundColor Yellow
            if ((Read-Host 'Escribe BORRAR para continuar') -cne 'BORRAR') { Write-Host 'Cancelado. No se ha cambiado nada.'; return }
        }
        Paso 'Borrando el laboratorio'
        Docker-Lab compose down -v --remove-orphans
    }
    Paso 'Levantando los servicios (el primer arranque tarda varios minutos)'
    Docker-Lab compose up -d --build --wait --wait-timeout 1200

    # --- 2. Imagenes de los trabajos -----------------------------------------
    # Se descargan en el equipo y se copian a los dos dind. Asi la red interna
    # no necesita salida a Internet en ningun momento.
    Paso 'Precargando imagenes en los motores dind'
    $version = (Docker-Lab compose exec -T runner-project gitlab-runner --version | Where-Object { $_ -match '^Version:' }) -replace '^Version:\s*', ''
    $imagenes = @($ImagenTrabajo, "registry.gitlab.com/gitlab-org/gitlab-runner/gitlab-runner-helper:x86_64-v$version")
    foreach ($img in $imagenes) {
        $destinos = @('dind', 'dind-ci' | Where-Object { -not (Docker-Lab compose exec -T $_ docker images -q $img) })
        if ($destinos.Count -eq 0) { continue }
        if (-not (Docker-Lab images -q $img)) { Docker-Lab pull $img }
        $tar = Join-Path ([IO.Path]::GetTempPath()) "tfm-lab-$PID.tar"
        try {
            Docker-Lab save -o $tar $img
            foreach ($d in $destinos) {
                Docker-Lab compose cp $tar "${d}:/imagen.tar"
                Docker-Lab compose exec -T $d docker load -i /imagen.tar
                Docker-Lab compose exec -T $d rm -f /imagen.tar
            }
        }
        finally { if (Test-Path $tar) { Remove-Item $tar } }
    }

    # --- 3. Configuracion de GitLab ------------------------------------------
    Paso 'Abriendo la API de GitLab (tarda cerca de un minuto)'
    Abrir-Api $valores

    Paso 'Ajustes de la instancia'
    Api PUT '/application/settings' $Base.ajustes | Out-Null

    Paso 'Grupos'
    foreach ($g in $Base.grupos) {
        $real = Buscar-Grupo $g.ruta
        if (-not $real) {
            $partes = $g.ruta.Split('/')
            $cuerpo = @{ name = $partes[-1]; path = $partes[-1]; visibility = 'private' }
            if ($partes.Count -gt 1) { $cuerpo.parent_id = (Buscar-Grupo ($partes[0..($partes.Count - 2)] -join '/')).id }
            $real = Api POST '/groups' $cuerpo
        }
        $cambios = @{ visibility = 'private' }
        if ($g.runners_instancia) { $cambios.shared_runners_setting = $g.runners_instancia }
        Api PUT "/groups/$($real.id)" $cambios | Out-Null
    }

    Paso 'Proyectos'
    $idProyecto = @{}
    foreach ($p in $Base.proyectos) {
        $real = Buscar-Proyecto $p.ruta
        $nuevo = -not $real
        if (-not $real) {
            $corte = $p.ruta.LastIndexOf('/')
            $nombre = $p.ruta.Substring($corte + 1)
            $real = Api POST '/projects' @{
                name = $nombre; path = $nombre; namespace_id = (Buscar-Grupo $p.ruta.Substring(0, $corte)).id
                visibility = 'private'; initialize_with_readme = $true; default_branch = 'main'; shared_runners_enabled = $false
            }
        }
        else { Api PUT "/projects/$($real.id)" @{ visibility = 'private' } | Out-Null }
        $idProyecto[$p.ruta] = $real.id
        Proteger-Main $real.id $nuevo
    }

    Paso 'Usuarios'
    foreach ($u in $Base.usuarios) {
        $limites = @{ can_create_group = $false; projects_limit = 0; admin = $false }
        $real = Buscar-Usuario $u.usuario
        if (-not $real) {
            $real = Api POST '/users' ($limites + @{
                    username = $u.usuario; name = $u.nombre; email = "$($u.usuario)@lab.local"
                    password = $valores[$u.clave_env]; skip_confirmation = $true
                })
        }
        else { Api PUT "/users/$($real.id)" $limites | Out-Null }
        $id = $idProyecto[$u.proyecto]
        $miembro = Api-Lista "/projects/$id/members" | Where-Object { $_.id -eq $real.id }
        if (-not $miembro) { Api POST "/projects/$id/members" @{ user_id = $real.id; access_level = $u.nivel } | Out-Null }
        elseif ($miembro.access_level -ne $u.nivel) { Api PUT "/projects/$id/members/$($real.id)" @{ access_level = $u.nivel } | Out-Null }
    }

    Paso 'Runners'
    foreach ($r in $Base.runners) {
        $opciones = @{ tag_list = @($r.etiquetas); run_untagged = $r.sin_etiqueta; access_level = $r.acceso; locked = $false; paused = $false }
        $existentes = @(Api-Lista '/runners/all' | Where-Object { $_.description -eq $r.nombre })
        $locales = @(Ids-Runner-Local $r.servicio)
        $real = $existentes | Where-Object { $locales -contains $_.id } | Select-Object -First 1
        if ($real) {
            Api PUT "/runners/$($real.id)" $opciones | Out-Null
            # Quita del contenedor los registros que GitLab ya no reconoce.
            if ($locales.Count -gt 1) { Docker-Lab compose exec -T $r.servicio gitlab-runner verify --delete }
        }
        else {
            # Registro incompleto en alguno de los dos lados: se rehace.
            foreach ($x in $existentes) { Api DELETE "/runners/$($x.id)" | Out-Null }
            $nuevo = $opciones + @{ runner_type = 'project_type'; project_id = $idProyecto[$r.proyectos[0]]; description = $r.nombre }
            $nuevo.tag_list = @($r.etiquetas) -join ','
            $real = Api POST '/user/runners' $nuevo
            Docker-Lab compose exec -T $r.servicio rm -f /etc/gitlab-runner/config.toml
            Docker-Lab compose exec -T $r.servicio gitlab-runner register --non-interactive --url "http://$($valores['GITLAB_HOSTNAME'])" --token $real.token --executor docker --docker-image $ImagenTrabajo --template-config /templates/config.toml
        }
        $asignados = @((Api GET "/runners/$($real.id)").projects | ForEach-Object { $_.path_with_namespace })
        foreach ($p in $r.proyectos) {
            if ($asignados -notcontains $p) { Api POST "/projects/$($idProyecto[$p])/runners" @{ runner_id = $real.id } | Out-Null }
        }
    }

    # --- 4. Prueba de humo ---------------------------------------------------
    Paso 'Prueba de humo'
    $pipelines = @{}
    foreach ($p in $Base.proyectos | Where-Object { $_.ci }) {
        $id = $idProyecto[$p.ruta]
        $texto = Leer-Ci $p.ci
        $remoto = Leer-Ci-Remoto $id
        if ("$remoto".Trim() -cne $texto.Trim()) {
            $metodo = 'POST'; if ($null -ne $remoto) { $metodo = 'PUT' }
            Api $metodo "/projects/$id/repository/files/.gitlab-ci.yml" @{ branch = 'main'; content = $texto; commit_message = 'Prueba de humo del estado base [skip ci]' } | Out-Null
        }
        $pipelines[$p.ruta] = (Api POST "/projects/$id/pipeline" @{ ref = 'main' }).id
    }
    $limite = (Get-Date).AddMinutes(10)
    foreach ($ruta in $pipelines.Keys) {
        do {
            Start-Sleep -Seconds 3
            $estado = (Api GET "/projects/$($idProyecto[$ruta])/pipelines/$($pipelines[$ruta])").status
        } while (@('success', 'failed', 'canceled', 'skipped') -notcontains $estado -and (Get-Date) -lt $limite)
    }
    foreach ($h in $Base.humo) {
        $t = Api-Lista "/projects/$($idProyecto[$h.proyecto])/pipelines/$($pipelines[$h.proyecto])/jobs" | Where-Object { $_.name -eq $h.trabajo }
        Write-Host ("   {0,-12} {1,-9} {2}" -f $h.trabajo, $t.status, $t.runner.description)
        if ($t.status -ne 'success') { $diferencias += "Prueba de humo, $($h.trabajo) : estado '$($t.status)'" }
        elseif ($t.runner.description -ne $h.runner) { $diferencias += "Prueba de humo, $($h.trabajo) : lo ha ejecutado $($t.runner.description) y no $($h.runner)" }
    }

    Paso 'Comparando con base.json'
    $diferencias += @(Comparar-Base)
}
finally {
    Cerrar-Api
    Pop-Location
}

if ($diferencias.Count -eq 0) {
    Write-Host 'Laboratorio en el estado base.' -ForegroundColor Green
    exit 0
}
Write-Host "$($diferencias.Count) diferencias con el estado base:" -ForegroundColor Yellow
$diferencias | ForEach-Object { Write-Host "  - $_" }
Write-Host 'Para volver al estado base exacto: .\Desplegar-Base.ps1 -DesdeCero'
exit 1

# Funciones compartidas por Desplegar-Base.ps1 y Comprobar-Base.ps1.
# Compatible con Windows PowerShell 5.1 y PowerShell 7. Solo ASCII a proposito:
# PowerShell 5.1 lee mal los acentos en ficheros UTF-8 sin BOM.

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$RaizLab = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$DirDocker = Join-Path $RaizLab 'docker'
$Base = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'base.json')) | ConvertFrom-Json
# Mejor fallar aqui que a mitad del despliegue.
foreach ($p in $Base.proyectos | Where-Object { $_.ci }) {
    if (-not (Test-Path (Join-Path $RaizLab $p.ci))) { throw "No existe $($p.ci). Si lo has movido, cambia su ruta en gitlab/base/base.json." }
}
$Rol = @{ 30 = 'Developer'; 40 = 'Maintainer'; 50 = 'Owner' }

function Paso($texto) { Write-Host "== $texto" -ForegroundColor Cyan }

function Leer-Env {
    $ruta = Join-Path $DirDocker '.env'
    if (-not (Test-Path $ruta)) { throw "Falta docker/.env. Copia docker/.env.example y cambia las contrasenas." }
    $valores = @{}
    foreach ($linea in [IO.File]::ReadAllLines($ruta)) {
        if ($linea -match '^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
            $valores[$Matches[1]] = $Matches[2].Trim().Trim('"').Trim("'")
        }
    }
    if (-not $valores['GITLAB_HTTP_PORT']) { $valores['GITLAB_HTTP_PORT'] = '8080' }
    if (-not $valores['GITLAB_HOSTNAME']) { $valores['GITLAB_HOSTNAME'] = 'gitlab.lab.local' }
    return $valores
}

# Ejecuta docker y se detiene si falla. Devuelve la salida estandar.
function Docker-Lab {
    & docker @args
    if ($LASTEXITCODE -ne 0) { throw "Ha fallado: docker $($args[0..3] -join ' ') ..." }
}

function Api($metodo, $ruta, $cuerpo) {
    $p = @{
        Method      = $metodo
        Uri         = "http://127.0.0.1:$($script:Puerto)/api/v4$ruta"
        Headers     = @{ 'PRIVATE-TOKEN' = $script:Token }
        ErrorAction = 'Stop'
    }
    if ($null -ne $cuerpo) {
        $p.ContentType = 'application/json; charset=utf-8'
        $p.Body = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json $cuerpo -Depth 6 -Compress))
    }
    try { Invoke-RestMethod @p }
    catch { throw "GitLab ha rechazado $metodo $ruta : $($_.Exception.Message) $($_.ErrorDetails.Message)" }
}

# Lista completa (todas las paginas), elemento a elemento. PowerShell 5.1 y 7
# devuelven las listas JSON de forma distinta; por eso se recorren aqui.
function Api-Lista($ruta) {
    $sep = '?'; if ($ruta.Contains('?')) { $sep = '&' }
    $pagina = 1
    do {
        $r = Api GET "$ruta${sep}per_page=100&page=$pagina"
        $n = 0
        foreach ($x in $r) { if ($null -ne $x) { $n++; $x } }
        $pagina++
    } while ($n -eq 100)
}

# Token de root de un dia, creado dentro del contenedor y revocado al terminar.
function Abrir-Api($valores) {
    $script:Puerto = $valores['GITLAB_HTTP_PORT']
    $ruby = "puts User.find_by_username('root').personal_access_tokens.create!(scopes: ['api'], name: 'lab-scripts', expires_at: 1.day.from_now).token"
    $salida = Docker-Lab compose exec -T gitlab gitlab-rails runner $ruby
    $script:Token = @($salida | Where-Object { $_ -match '^glpat-' })[0]
    if (-not $script:Token) { throw 'No se ha podido crear el token temporal de root.' }
}

function Cerrar-Api {
    if ($script:Token) {
        try { Api DELETE '/personal_access_tokens/self' | Out-Null }
        catch { Write-Warning 'No se ha podido revocar el token temporal lab-scripts; caduca en un dia.' }
        $script:Token = $null
    }
}

function Buscar-Grupo($ruta) { Api-Lista '/groups?all_available=true' | Where-Object { $_.full_path -eq $ruta } | Select-Object -First 1 }
function Buscar-Proyecto($ruta) { Api-Lista '/projects' | Where-Object { $_.path_with_namespace -eq $ruta } | Select-Object -First 1 }
function Buscar-Usuario($nombre) { Api-Lista "/users?username=$nombre" | Select-Object -First 1 }

function Leer-Ci($ruta) { [IO.File]::ReadAllText((Join-Path $RaizLab $ruta)).Replace("`r`n", "`n") }

function Leer-Ci-Remoto($idProyecto) {
    $hay = Api-Lista "/projects/$idProyecto/repository/tree?ref=main" | Where-Object { $_.path -eq '.gitlab-ci.yml' }
    if (-not $hay) { return $null }
    $f = Api GET "/projects/$idProyecto/repository/files/.gitlab-ci.yml?ref=main"
    [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($f.content)).Replace("`r`n", "`n")
}

# Identificadores de todos los registros que guarda el contenedor del runner.
# Puede quedar alguno antiguo si el runner se borro y se volvio a crear.
function Ids-Runner-Local($servicio) {
    $lineas = & docker compose exec -T $servicio sh -c "grep -E '^ *id = ' /etc/gitlab-runner/config.toml 2>/dev/null || true"
    foreach ($l in $lineas) { if ($l -match '(\d+)') { [int]$Matches[1] } }
}

# Compara GitLab con base.json. Solo lee. Devuelve una linea por diferencia.
function Comparar-Base {
    function Igual($que, $esperado, $real) {
        $e = @($esperado | Sort-Object) -join ','; $r = @($real | Sort-Object) -join ','
        if ($e -ne $r) { "$que : se esperaba '$e' y hay '$r'" }
    }

    $s = Api GET '/application/settings'
    foreach ($a in $Base.ajustes.PSObject.Properties) { Igual "Ajuste $($a.Name)" $a.Value $s.($a.Name) }

    $grupos = @(Api-Lista '/groups?all_available=true')
    Igual 'Grupos' @($Base.grupos | ForEach-Object { $_.ruta }) @($grupos | ForEach-Object { $_.full_path })
    foreach ($g in $Base.grupos) {
        $real = $grupos | Where-Object { $_.full_path -eq $g.ruta }
        if (-not $real) { continue }
        Igual "Visibilidad de $($g.ruta)" 'private' $real.visibility
        if ($g.runners_instancia) { Igual "Runners de instancia en $($g.ruta)" $g.runners_instancia $real.shared_runners_setting }
        Igual "Miembros del grupo $($g.ruta)" @() @(Api-Lista "/groups/$($real.id)/members" | Where-Object { $_.username -ne 'root' } | ForEach-Object { $_.username })
        Igual "Variables CI/CD de $($g.ruta)" @() @(Api-Lista "/groups/$($real.id)/variables" | ForEach-Object { $_.key })
    }

    $proyectos = @(Api-Lista '/projects')
    Igual 'Proyectos' @($Base.proyectos | ForEach-Object { $_.ruta }) @($proyectos | ForEach-Object { $_.path_with_namespace })
    foreach ($p in $Base.proyectos) {
        $real = $proyectos | Where-Object { $_.path_with_namespace -eq $p.ruta }
        if (-not $real) { continue }
        Igual "Visibilidad de $($p.ruta)" 'private' $real.visibility
        $esperados = @($Base.usuarios | Where-Object { $_.proyecto -eq $p.ruta } | ForEach-Object { "$($_.usuario)=$($Rol[[int]$_.nivel])" })
        $reales = @(Api-Lista "/projects/$($real.id)/members" | Where-Object { $_.username -ne 'root' } | ForEach-Object { "$($_.username)=$($Rol[[int]$_.access_level])" })
        Igual "Miembros de $($p.ruta)" $esperados $reales
        Igual "Variables CI/CD de $($p.ruta)" @() @(Api-Lista "/projects/$($real.id)/variables" | ForEach-Object { $_.key })
        if ($real.empty_repo) {
            if ($p.ci) { "Repositorio de $($p.ruta) : esta vacio" }
            continue
        }
        Igual "Ramas de $($p.ruta)" 'main' @(Api-Lista "/projects/$($real.id)/repository/branches" | ForEach-Object { $_.name })
        $prot = @(Api-Lista "/projects/$($real.id)/protected_branches" | ForEach-Object {
                "$($_.name) push=$(@($_.push_access_levels | ForEach-Object { $_.access_level }) -join '/') merge=$(@($_.merge_access_levels | ForEach-Object { $_.access_level }) -join '/')" })
        Igual "Ramas protegidas de $($p.ruta)" 'main push=40 merge=40' $prot
        if ($p.ci -and (Leer-Ci $p.ci).Trim() -cne "$(Leer-Ci-Remoto $real.id)".Trim()) { "Pipeline de $($p.ruta) : no coincide con $($p.ci)" }
    }

    # Se ignoran root y las cuentas internas que GitLab crea por su cuenta.
    $usuarios = @(Api-Lista '/users?without_project_bots=true&exclude_internal=true' | Where-Object { $_.username -ne 'root' })
    Igual 'Usuarios' @($Base.usuarios | ForEach-Object { $_.usuario }) @($usuarios | ForEach-Object { $_.username })
    foreach ($u in $Base.usuarios) {
        $real = $usuarios | Where-Object { $_.username -eq $u.usuario }
        if (-not $real) { continue }
        Igual "$($u.usuario) es administrador" $false $real.is_admin
        Igual "$($u.usuario) puede crear grupos" $false $real.can_create_group
        Igual "$($u.usuario), limite de proyectos" 0 $real.projects_limit
    }

    $runners = @(Api-Lista '/runners/all')
    Igual 'Runners' @($Base.runners | ForEach-Object { $_.nombre }) @($runners | ForEach-Object { $_.description })
    foreach ($r in $Base.runners) {
        $real = $runners | Where-Object { $_.description -eq $r.nombre } | Select-Object -First 1
        if (-not $real) { continue }
        $d = Api GET "/runners/$($real.id)"
        Igual "$($r.nombre), etiquetas" $r.etiquetas $d.tag_list
        Igual "$($r.nombre), acepta trabajos sin etiqueta" $r.sin_etiqueta $d.run_untagged
        Igual "$($r.nombre), proteccion" $r.acceso $d.access_level
        Igual "$($r.nombre), en pausa" $false $d.paused
        Igual "$($r.nombre), proyectos" $r.proyectos @($d.projects | ForEach-Object { $_.path_with_namespace })
        Igual "$($r.nombre), registros en $($r.servicio)" $real.id @(Ids-Runner-Local $r.servicio)
    }
}

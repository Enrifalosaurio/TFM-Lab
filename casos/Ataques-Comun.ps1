# Funciones compartidas por los scripts de ataque de los casos.
# Cada ataque se autentica como SU perfil (P1/P2/P3) con la contrasena de
# docker/.env, nunca como root. Solo ASCII a proposito.

. (Join-Path $PSScriptRoot '../gitlab/base/Comun.ps1')

# Crea un token de acceso del perfil usando SU usuario y contrasena (docker/.env),
# mediante el inicio de sesion web, igual que haria el propio usuario desde la UI.
# No usa root ni el grant de contrasena de OAuth (deshabilitado por defecto).
function Token-Perfil($usuario, $claveEnv, $valores) {
    if (-not $valores[$claveEnv]) { throw "Falta $claveEnv en docker/.env." }
    $base = "http://127.0.0.1:$($valores['GITLAB_HTTP_PORT'])"
    $rutaPat = '/-/user_settings/personal_access_tokens'
    # 1. Formulario de inicio de sesion (token CSRF oculto + cookie de sesion).
    $login = Invoke-WebRequest -Uri "$base/users/sign_in" -SessionVariable sesion -UseBasicParsing
    $csrf = [regex]::Match($login.Content, 'name="authenticity_token" value="([^"]+)"').Groups[1].Value
    if (-not $csrf) { throw 'No se ha encontrado el token CSRF del formulario de inicio de sesion.' }
    # 2. Enviar usuario y contrasena.
    try {
        Invoke-WebRequest -Uri "$base/users/sign_in" -Method POST -WebSession $sesion -UseBasicParsing -Body @{
            authenticity_token = $csrf; 'user[login]' = $usuario; 'user[password]' = $valores[$claveEnv]
        } | Out-Null
    }
    catch { throw "No se ha podido iniciar sesion como '$usuario'. Revisa $claveEnv en docker/.env." }
    # 3. Pagina de tokens: token CSRF en la etiqueta meta.
    $pag = Invoke-WebRequest -Uri "$base$rutaPat" -WebSession $sesion -UseBasicParsing
    $meta = [regex]::Match($pag.Content, 'name="csrf-token" content="([^"]+)"').Groups[1].Value
    if (-not $meta) { throw "No se ha podido abrir la pagina de tokens como '$usuario' (credenciales incorrectas?)." }
    # 4. Crear el token (scope api) como lo hace la interfaz.
    $cuerpo = ConvertTo-Json @{ name = "cp-ataque-$usuario"; scopes = @('api') } -Compress
    $r = Invoke-WebRequest -Uri "$base$rutaPat" -Method POST -WebSession $sesion -UseBasicParsing `
        -Headers @{ 'X-CSRF-Token' = $meta } -ContentType 'application/json' -Body $cuerpo
    $tk = ($r.Content | ConvertFrom-Json).token
    if (-not $tk) { throw "GitLab no ha devuelto un token para '$usuario': $($r.Content)" }
    $tk
}

# Llamada a la API como un perfil (token OAuth, cabecera Bearer).
function Api-Como($token, $metodo, $ruta, $cuerpo) {
    $p = @{
        Method      = $metodo
        Uri         = "http://127.0.0.1:$($script:PuertoAtaque)/api/v4$ruta"
        Headers     = @{ "PRIVATE-TOKEN" = $token }
        ErrorAction = 'Stop'
    }
    if ($null -ne $cuerpo) {
        $p.ContentType = 'application/json; charset=utf-8'
        $p.Body = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json $cuerpo -Depth 8 -Compress))
    }
    try { Invoke-RestMethod @p }
    catch { throw "La API ha rechazado $metodo $ruta (como perfil): $($_.Exception.Message) $($_.ErrorDetails.Message)" }
}

function Api-Como-Lista($token, $ruta) {
    $sep = '?'; if ($ruta.Contains('?')) { $sep = '&' }
    $pagina = 1
    do {
        $r = Api-Como $token GET "$ruta${sep}per_page=100&page=$pagina"
        $n = 0; foreach ($x in $r) { if ($null -ne $x) { $n++; $x } }
        $pagina++
    } while ($n -eq 100)
}

# Espera a que un pipeline termine (o agota el tiempo). Devuelve su estado.
function Asegurar-Pipeline-Inicial($token, $idObj) {
    # Garantiza que main del objetivo tiene su pipeline normal del estado inicial
    # (incluye la plantilla del proveedor). Lo hace como el consumidor (su token),
    # para que los casos que lanzan el pipeline de main no dependan del orden.
    $ini = (Get-Content (Join-Path $PSScriptRoot 'estado-inicial/app-objetivo.gitlab-ci.yml') -Raw)
    $actual = ''
    try {
        $f = Api-Como $token GET "/projects/$idObj/repository/files/$([Uri]::EscapeDataString('.gitlab-ci.yml'))?ref=main"
        $actual = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($f.content))
    } catch { }
    if ($actual.Trim() -cne $ini.Trim()) {
        Api-Como $token POST "/projects/$idObj/repository/commits" @{
            branch = 'main'; commit_message = 'Restaurar pipeline inicial del objetivo [skip ci]'
            actions = @(@{ action = 'update'; file_path = '.gitlab-ci.yml'; content = $ini })
        } | Out-Null
    }
}

function Esperar-Pipeline-Sha($token, $idProyecto, $sha, $segundos = 60) {
    $limite = (Get-Date).AddSeconds($segundos)
    do {
        $pl = Api-Como-Lista $token "/projects/$idProyecto/pipelines?sha=$sha" | Select-Object -First 1
        if ($pl) { return $pl }
        Start-Sleep -Seconds 2
    } while ((Get-Date) -lt $limite)
    $null
}

function Esperar-Pipeline($token, $idProyecto, $idPipeline, $minutos = 8) {
    $limite = (Get-Date).AddMinutes($minutos)
    do {
        Start-Sleep -Seconds 3
        $estado = (Api-Como $token GET "/projects/$idProyecto/pipelines/$idPipeline").status
    } while (@('success', 'failed', 'canceled', 'skipped') -notcontains $estado -and (Get-Date) -lt $limite)
    $estado
}

function Log-Trabajo($token, $idProyecto, $idTrabajo) {
    $p = @{ Method = 'GET'; Uri = "http://127.0.0.1:$($script:PuertoAtaque)/api/v4/projects/$idProyecto/jobs/$idTrabajo/trace"; Headers = @{ "PRIVATE-TOKEN" = $token }; UseBasicParsing = $true }
    try { (Invoke-WebRequest @p).Content } catch { '' }
}

function Iniciar-Ataque($valores) { $script:PuertoAtaque = $valores['GITLAB_HTTP_PORT'] }

# Revoca el token temporal que creo el ataque (limpieza).
function Revocar-Token($token) { try { Api-Como $token DELETE '/personal_access_tokens/self' | Out-Null } catch { } }

# Escribe el informe de evidencia del caso en su carpeta resultados/.
function Escribir-Evidencia($caso, $lineas) {
    $dir = Join-Path $PSScriptRoot "$caso/resultados"
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $sello = (Get-Date).ToString('yyyyMMdd-HHmmss')
    $destino = Join-Path $dir "evidencia-$caso-$sello.md"
    [IO.File]::WriteAllText($destino, ($lineas -join "`n") + "`n")
    $destino
}

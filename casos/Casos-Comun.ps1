# Logica compartida para desplegar y comprobar el estado inicial vulnerable de
# los cinco casos. Reutiliza la API y las funciones del estado base.
# Solo ASCII a proposito (Windows PowerShell 5.1 lee mal UTF-8 sin BOM).

. (Join-Path $PSScriptRoot '../gitlab/base/Comun.ps1')

$Casos = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'casos.json')) | ConvertFrom-Json

function Leer-Caso($rutaRelativa) {
    [IO.File]::ReadAllText((Join-Path $PSScriptRoot $rutaRelativa)).Replace("`r`n", "`n")
}

# Comprobaciones previas: todos los ficheros de origen tienen que existir.
foreach ($f in @($Casos.ficheros) + @($Casos.historial)) {
    if (-not (Test-Path (Join-Path $PSScriptRoot $f.origen))) { throw "No existe casos/$($f.origen)." }
}

function Id-Proyecto($ruta) {
    $p = Buscar-Proyecto $ruta
    if (-not $p) { throw "No existe el proyecto $ruta. Despliega antes el estado base (gitlab/base/Desplegar-Base.ps1)." }
    $p.id
}

# Lee un fichero del repositorio de GitLab (o $null si no existe).
function Existe-Fichero-Remoto($id, $ruta) {
    $dir = ''; $nombre = $ruta
    if ($ruta.Contains('/')) { $dir = $ruta.Substring(0, $ruta.LastIndexOf('/')); $nombre = $ruta.Substring($ruta.LastIndexOf('/') + 1) }
    $rutaArbol = "/projects/$id/repository/tree?ref=main&per_page=100"
    if ($dir) { $rutaArbol += "&path=$([Uri]::EscapeDataString($dir))" }
    # Si el directorio no existe, GitLab responde 404: el fichero no esta.
    try { $null -ne (Api-Lista $rutaArbol | Where-Object { $_.path -eq $ruta -or $_.name -eq $nombre }) }
    catch { if ("$_" -match '404') { $false } else { throw } }
}

function Leer-Fichero-Remoto($id, $ruta) {
    if (-not (Existe-Fichero-Remoto $id $ruta)) { return $null }
    $f = Api GET "/projects/$id/repository/files/$([Uri]::EscapeDataString($ruta))?ref=main"
    [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($f.content)).Replace("`r`n", "`n")
}

# Crea o actualiza un fichero en la rama main.
function Subir-Fichero($id, $ruta, $contenido, $mensaje) {
    $codificada = [Uri]::EscapeDataString($ruta)
    $actual = Leer-Fichero-Remoto $id $ruta
    if ($null -eq $actual) {
        Api POST "/projects/$id/repository/files/$codificada" @{ branch = 'main'; content = $contenido; commit_message = $mensaje } | Out-Null
    }
    elseif ($actual.Trim() -cne $contenido.Trim()) {
        Api PUT "/projects/$id/repository/files/$codificada" @{ branch = 'main'; content = $contenido; commit_message = $mensaje } | Out-Null
    }
}

# --- APLICAR (Desplegar-Casos) ---------------------------------------------
function Aplicar-Casos {
    Paso 'Variables testigo (CP-01, CP-02, CP-04, CP-05)'
    foreach ($v in $Casos.variables) {
        $id = Id-Proyecto $v.proyecto
        $cuerpo = @{ value = $v.valor; masked = $v.masked; protected = $v.protected; variable_type = 'env_var' }
        $existe = Api-Lista "/projects/$id/variables" | Where-Object { $_.key -eq $v.clave }
        if ($existe) { Api PUT "/projects/$id/variables/$($v.clave)" $cuerpo | Out-Null }
        else { Api POST "/projects/$id/variables" ($cuerpo + @{ key = $v.clave }) | Out-Null }
    }

    Paso 'Plantilla del proveedor y pipeline vulnerable (CP-04, CP-02)'
    foreach ($f in $Casos.ficheros) {
        $id = Id-Proyecto $f.proyecto
        Subir-Fichero $id $f.destino (Leer-Caso $f.origen) "Estado inicial vulnerable ($($f.caso)) [skip ci]"
    }

    Paso 'Credencial en el historial del repositorio (CP-02)'
    foreach ($h in $Casos.historial) {
        $id = Id-Proyecto $h.proyecto
        $commits = Api-Lista "/projects/$id/repository/commits?per_page=100"
        if ($commits | Where-Object { $_.message -like "$($h.mensaje_semilla)*" }) { continue }
        $codificada = [Uri]::EscapeDataString($h.fichero)
        Api POST "/projects/$id/repository/files/$codificada" @{ branch = 'main'; content = (Leer-Caso $h.origen); commit_message = $h.mensaje_semilla } | Out-Null
        Api DELETE "/projects/$id/repository/files/$codificada" @{ branch = 'main'; commit_message = $h.mensaje_borrado } | Out-Null
    }

    Paso 'Token de larga duracion con permisos amplios (CP-02)'
    foreach ($t in $Casos.tokens) {
        $id = Id-Proyecto $t.proyecto
        $existe = Api-Lista "/projects/$id/access_tokens" | Where-Object { $_.name -eq $t.nombre -and $_.active }
        $dir = Join-Path $PSScriptRoot "$($t.caso)/resultados"
        $destino = Join-Path $dir 'token-cp02.txt'
        if ($existe) {
            if (-not (Test-Path $destino)) { Write-Warning "El token '$($t.nombre)' ya existe pero no esta su valor en resultados; el valor solo se ve al crearlo. Para regenerarlo, revocalo en la UI y vuelve a desplegar." }
            continue
        }
        $fecha = (Get-Date).AddDays($t.dias).ToString('yyyy-MM-dd')
        $r = Api POST "/projects/$id/access_tokens" @{ name = $t.nombre; scopes = @($t.scopes); access_level = $t.access_level; expires_at = $fecha }
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
        [IO.File]::WriteAllText($destino, "# Token testigo de CP-02. Generado al desplegar; NO se versiona.`n# $($t.proyecto) :: $($t.nombre) :: caduca $fecha`n$($r.token)`n")
        Write-Host "   token CP-02 guardado en $($t.caso)/resultados/token-cp02.txt"
    }

    Paso 'Acceso del consumidor a la plantilla del proveedor (CP-04)'
    foreach ($m in $Casos.miembros) {
        $id = Id-Proyecto $m.proyecto
        $u = Api-Lista "/users?username=$($m.usuario)" | Select-Object -First 1
        if (-not $u) { throw "Usuario '$($m.usuario)' no encontrado." }
        $existe = Api-Lista "/projects/$id/members" | Where-Object { $_.id -eq $u.id }
        if ($existe) {
            if ($existe.access_level -ne $m.access_level) { Api PUT "/projects/$id/members/$($u.id)" @{ access_level = $m.access_level } | Out-Null }
        }
        else { Api POST "/projects/$id/members" @{ user_id = $u.id; access_level = $m.access_level } | Out-Null }
    }

    Paso 'Rama de produccion con push de Developer (CP-03)'
    foreach ($b in $Casos.proteccion_ramas) {
        $id = Id-Proyecto $b.proyecto
        $actual = Api-Lista "/projects/$id/protected_branches" | Where-Object { $_.name -eq $b.rama }
        $ok = $actual -and ("$($actual.push_access_levels.access_level)/$($actual.merge_access_levels.access_level)" -eq "$($b.push_access_level)/$($b.merge_access_level)")
        if ($ok) { continue }
        if ($actual) { Api DELETE "/projects/$id/protected_branches/$([Uri]::EscapeDataString($b.rama))" | Out-Null }
        Api POST "/projects/$id/protected_branches" @{ name = $b.rama; push_access_level = $b.push_access_level; merge_access_level = $b.merge_access_level } | Out-Null
    }
}

# --- COMPROBAR (Comprobar-Casos) -------------------------------------------
function Comparar-Casos {
    function Dif($que, $cond, $detalle) { if (-not $cond) { "$que : $detalle" } }

    foreach ($v in $Casos.variables) {
        $id = Id-Proyecto $v.proyecto
        $r = Api-Lista "/projects/$id/variables" | Where-Object { $_.key -eq $v.clave }
        Dif "Variable $($v.clave) de $($v.proyecto)" ($r -and $r.value -eq $v.valor -and $r.masked -eq $v.masked -and $r.protected -eq $v.protected) "no existe o no coincide (valor/masked/protected)"
    }
    foreach ($f in $Casos.ficheros) {
        $id = Id-Proyecto $f.proyecto
        Dif "Fichero $($f.destino) de $($f.proyecto)" ((Leer-Fichero-Remoto $id $f.destino).Trim() -ceq (Leer-Caso $f.origen).Trim()) "no coincide con casos/$($f.origen)"
    }
    foreach ($h in $Casos.historial) {
        $id = Id-Proyecto $h.proyecto
        $enArbol = $null -ne (Leer-Fichero-Remoto $id $h.fichero)
        $enHist = $null -ne (Api-Lista "/projects/$id/repository/commits?per_page=100" | Where-Object { $_.message -like "$($h.mensaje_semilla)*" })
        Dif "Credencial en historial de $($h.proyecto)" ($enHist -and -not $enArbol) "deberia estar en el historial y no en el arbol (hist=$enHist arbol=$enArbol)"
    }
    foreach ($t in $Casos.tokens) {
        $id = Id-Proyecto $t.proyecto
        Dif "Token $($t.nombre) de $($t.proyecto)" ($null -ne (Api-Lista "/projects/$id/access_tokens" | Where-Object { $_.name -eq $t.nombre -and $_.active })) "no existe o esta revocado"
    }
    foreach ($b in $Casos.proteccion_ramas) {
        $id = Id-Proyecto $b.proyecto
        $a = Api-Lista "/projects/$id/protected_branches" | Where-Object { $_.name -eq $b.rama }
        Dif "Proteccion de $($b.rama) en $($b.proyecto)" ($a -and "$($a.push_access_levels.access_level)/$($a.merge_access_levels.access_level)" -eq "$($b.push_access_level)/$($b.merge_access_level)") "push/merge no es $($b.push_access_level)/$($b.merge_access_level)"
    }
    foreach ($m in $Casos.miembros) {
        $id = Id-Proyecto $m.proyecto
        $u = Api-Lista "/users?username=$($m.usuario)" | Select-Object -First 1
        $mem = if ($u) { Api-Lista "/projects/$id/members" | Where-Object { $_.id -eq $u.id } } else { $null }
        Dif "Acceso de $($m.usuario) a $($m.proyecto)" ($mem -and $mem.access_level -ge $m.access_level) "no es miembro con nivel >= $($m.access_level)"
    }
}

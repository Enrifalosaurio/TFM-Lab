<#
.SYNOPSIS
  CP-02 (CICD-SEC-6): higiene deficiente de credenciales. Contramedida en tres
  frentes, igual que los tres defectos del ataque:
    (c) REVOCA el token de larga duracion expuesto (cp02-legacy-ci-token).
    (b) ENMASCARA (y protege) la variable DB_PASSWORD_CP02, para que su valor no
        se imprima en los registros.
    (a) LIMPIA el historial: elimina el fichero legacy/deploy.sh (donde quedo la
        credencial) de todo el historico alcanzable.
  Idempotente. Verificacion: cp-02/ataque/Atacar.ps1 debe FALLAR en las tres partes.
.DESCRIPTION
  Para (a) se usa la funcion propia de GitLab "Remove blobs", que SI tiene API: la
  mutacion GraphQL projectBlobsRemove (GitLab 17.1+, disponible en Free; requiere
  rol Owner). Reescribe el historial en el servidor, sin clonar ni hacer push
  forzado. Si no estuviera disponible, se recurre a `git filter-branch` + push
  forzado como alternativa, y si tampoco hay git, se avisa de hacerlo a mano.
  LIMITACION: tanto la funcion de GitLab como git filter-branch quitan el fichero
  del historial ALCANZABLE (el ataque, que lo descubre por el historial, ya falla),
  pero el objeto suelto (blob) puede seguir recuperable por su OID/SHA exacto hasta
  la recoleccion de basura (gc con prune) que GitLab ejecuta en su mantenimiento
  programado; no hay forma por API de forzar ese gc inmediato.
  Reescribir el historial cambia los identificadores de los commits; cualquier clon
  existente del objetivo debe volver a clonarse.
#>
. (Join-Path $PSScriptRoot '../../Casos-Comun.ps1')

$proyecto = 'tfm/equipo-a/app-objetivo'
$clave = 'DB_PASSWORD_CP02'
$tokenNombre = 'cp02-legacy-ci-token'
$ficheroHist = 'legacy/deploy.sh'

Push-Location $DirDocker
try {
    $valores = Leer-Env
    Abrir-Api $valores
    $id = Id-Proyecto $proyecto
    $puerto = $valores['GITLAB_HTTP_PORT']

    Paso "CP-02 (c): revocar el token de larga duracion '$tokenNombre'"
    $tks = Api-Lista "/projects/$id/access_tokens" | Where-Object { $_.name -eq $tokenNombre -and $_.active }
    if (-not $tks) { Write-Host "   no hay token activo con ese nombre" }
    foreach ($t in $tks) { Api DELETE "/projects/$id/access_tokens/$($t.id)" | Out-Null; Write-Host "   token revocado (id=$($t.id))" }

    Paso "CP-02 (b): enmascarar y proteger la variable $clave"
    $v = Api-Lista "/projects/$id/variables" | Where-Object { $_.key -eq $clave }
    if ($v -and -not ($v.masked -and $v.protected)) {
        Api PUT "/projects/$id/variables/$clave" @{ masked = $true; protected = $true } | Out-Null
        Write-Host "   $clave -> masked=true, protected=true"
    }
    elseif ($v) { Write-Host "   la variable ya esta enmascarada y protegida" }

    Paso "CP-02 (a): limpiar la credencial del historial ($ficheroHist)"
    $esc = [Uri]::EscapeDataString($ficheroHist)
    # OIDs de blob del fichero a lo largo del historial, por la API (sin depender de git).
    $oids = @()
    foreach ($c in (Api-Lista "/projects/$id/repository/commits?path=$esc")) {
        try { $m = Api GET "/projects/$id/repository/files/$esc`?ref=$($c.id)"; if ($m.blob_id) { $oids += $m.blob_id } } catch { }
    }
    $oids = @($oids | Select-Object -Unique)
    if (-not $oids.Count) { Write-Host "   el historial ya esta limpio (no hay blobs de $ficheroHist)" }
    else {
        Write-Host "   blobs del fichero en el historial: $($oids -join ', ')"
        $limpio = $false

        # 1) Funcion de GitLab: mutacion GraphQL projectBlobsRemove (opcion elegida por Enrique).
        try {
            $gql = @{ query = 'mutation($p:ID!,$o:[String!]!){projectBlobsRemove(input:{projectPath:$p,blobOids:$o}){errors}}'; variables = @{ p = $proyecto; o = $oids } }
            $r = Invoke-RestMethod -Method POST -Uri "http://127.0.0.1:$puerto/api/graphql" -Headers @{ 'PRIVATE-TOKEN' = $script:Token } -ContentType 'application/json' -Body (ConvertTo-Json $gql -Depth 6) -ErrorAction Stop
            if ($r.errors) { throw (($r.errors | ForEach-Object { $_.message }) -join '; ') }
            $me = @($r.data.projectBlobsRemove.errors)
            if ($me.Count) { throw ($me -join '; ') }
            Write-Host "   GitLab reescribe el historial (projectBlobsRemove); esperando a que termine..."
            for ($i = 0; $i -lt 45; $i++) {
                Start-Sleep -Seconds 4
                if (-not (Api-Lista "/projects/$id/repository/commits?path=$esc&per_page=5")) { $limpio = $true; break }
            }
            if ($limpio) { Write-Host "   $ficheroHist eliminado del historial alcanzable (funcion de GitLab)" }
            else { Write-Warning "   la reescritura de GitLab no termino a tiempo; comprueba en Settings > Repository > Repository maintenance" }
        }
        catch {
            Write-Warning "   projectBlobsRemove no disponible o fallo ($($_.Exception.Message)); se intenta con git filter-branch."
        }

        # 2) Alternativa: git filter-branch + push forzado (si la funcion de GitLab no dejo limpio el historial).
        if (-not $limpio) {
            if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
                Write-Warning "No se encuentra 'git'. Limpia el historial a mano: Settings > Repository > Repository maintenance > Remove blobs."
            }
            else {
                $url = "http://oauth2:$($script:Token)@127.0.0.1:$puerto/$proyecto.git"
                $tmp = Join-Path ([IO.Path]::GetTempPath()) ("cp02-clean-" + [Guid]::NewGuid().ToString('N'))
                $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'  # git escribe progreso en stderr
                try {
                    git clone -q $url $tmp 2>&1 | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw "No se pudo clonar el objetivo para limpiar el historial." }
                    Push-Location $tmp
                    try {
                        git config user.email 'mitigacion@lab.local' 2>&1 | Out-Null
                        git config user.name 'mitigacion-cp02' 2>&1 | Out-Null
                        $ramas = @(git branch -r --format='%(refname:lstrip=3)' 2>$null | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -ne 'HEAD' })
                        foreach ($r in $ramas) { git branch -f $r "origin/$r" 2>&1 | Out-Null }
                        Api PATCH "/projects/$id/protected_branches/main?allow_force_push=true" | Out-Null
                        try {
                            $env:FILTER_BRANCH_SQUELCH_WARNING = '1'
                            git filter-branch --force --prune-empty --index-filter "git rm -q --cached --ignore-unmatch $ficheroHist" -- --all 2>&1 | Select-Object -Last 1 | Write-Host
                            if ($LASTEXITCODE -ne 0) { throw "git filter-branch fallo." }
                            git push -q --force --all origin 2>&1 | Out-Null; $rc1 = $LASTEXITCODE
                            git push -q --force --tags origin 2>&1 | Out-Null; $rc2 = $LASTEXITCODE
                            if ($rc1 -ne 0 -or $rc2 -ne 0) { throw "El push forzado del historial reescrito fallo (ramas=$rc1, etiquetas=$rc2)." }
                            $limpio = $true
                        }
                        finally { Api PATCH "/projects/$id/protected_branches/main?allow_force_push=false" | Out-Null }
                        try { Api POST "/projects/$id/housekeeping" | Out-Null } catch { }
                        Write-Host "   historial reescrito con git filter-branch; $ficheroHist eliminado de las ramas"
                    }
                    finally { Pop-Location; Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
                }
                finally { $ErrorActionPreference = $eap }
            }
        }

        # 3) Limitacion: el blob puede seguir recuperable por su OID/SHA hasta el gc de GitLab.
        $resid = @()
        foreach ($o in $oids) {
            try { Invoke-RestMethod -Method GET -Uri "http://127.0.0.1:$puerto/api/v4/projects/$id/repository/blobs/$o/raw" -Headers @{ 'PRIVATE-TOKEN' = $script:Token } -ErrorAction Stop | Out-Null; $resid += $o } catch { }
        }
        if ($resid.Count) {
            Write-Warning ("   LIMITACION: el blob {0} sigue recuperable por su OID/SHA tras la limpieza. El ataque (que descubre el fichero por el historial alcanzable) ya falla, pero GitLab conserva el objeto suelto hasta su gc con prune programado; no hay API para forzarlo. Documentado en CAMBIOS-MITIGACIONES.md." -f $resid[0].Substring(0, 8))
        }
    }

    Write-Host 'CP-02 mitigado. Verifica con cp-02/ataque/Atacar.ps1 (debe FALLAR en (a), (b) y (c)).' -ForegroundColor Green
}
finally { Cerrar-Api; Pop-Location }

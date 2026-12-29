<#
.SYNOPSIS
  Verifica la mitigacion de un caso: vuelve a ejecutar su ataque, que ahora debe
  FALLAR, y deja constancia en resultados/. Luego revierte los artefactos del
  ataque (Revertir-Ataque). No toca la mitigacion: para volver al estado
  vulnerable usa cp-0X/mitigado/Revertir-Mitigacion.ps1 o Desplegar-Casos.ps1.
.DESCRIPTION
  Distingue tres situaciones, para no dar por buena una mitigacion por un error ajeno:
    - EFECTIVA (fallo controlado): el ataque corre entero y escribe su evidencia con
      veredicto FALLO/PARCIAL (el marcador TESTIGO-* no aparece donde no debe).
    - EFECTIVA (bloqueo de plataforma): el ataque se interrumpe porque GitLab rechaza
      la accion (p. ej. push a main protegida -> 403), reconocido por un patron por caso.
    - NO CONCLUYENTE: el ataque termina con error pero NI escribio evidencia de fallo NI
      coincide con el bloqueo esperado (GitLab caido, falta una credencial, etc.).
  Solo las dos primeras cuentan como mitigacion verificada.
.PARAMETER Caso
  cp-01 .. cp-05.
.PARAMETER SaltarRevertir
  No ejecutar Revertir-Ataque al terminar (para inspeccionar el estado).
#>
param([Parameter(Mandatory)][ValidateSet('cp-01', 'cp-02', 'cp-03', 'cp-04', 'cp-05')][string]$Caso,
    [switch]$SaltarRevertir)

$ErrorActionPreference = 'Stop'
$pwshPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
$atacar = Join-Path $PSScriptRoot "$Caso/ataque/Atacar.ps1"
$revertir = Join-Path $PSScriptRoot "$Caso/ataque/Revertir-Ataque.ps1"
$dirRes = Join-Path $PSScriptRoot "$Caso/resultados"
if (-not (Test-Path $atacar)) { throw "No existe $atacar" }
if (-not (Test-Path $dirRes)) { New-Item -ItemType Directory -Path $dirRes | Out-Null }

# El bloqueo de plataforma (rechazo de push a una rama protegida) solo cuenta como
# mitigacion ESPERADA en CP-03, cuyo ataque empuja directamente a main. En los demas casos
# la preparacion del laboratorio se omite al verificar (-SinPreparar), de modo que el ataque
# corre entero y escribe su evidencia; si aun asi la plataforma lo rechazara, seria un
# resultado NO concluyente, no una mitigacion verificada. No se usa un 403 generico, para no
# confundir un fallo de credencial con el bloqueo.
$patronBloqueo = if ($Caso -eq 'cp-03') { 'not allowed to push into this branch|not allowed to push|not allowed to merge|protected branch|pre-receive hook declined' } else { $null }

function Ficheros-Evidencia {
    @(Get-ChildItem (Join-Path $dirRes "evidencia-$Caso-*.md") -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty FullName)
}
$evAntes = Ficheros-Evidencia

Write-Host "== Verificando la mitigacion de ${Caso}: re-ejecutando el ataque (debe FALLAR)" -ForegroundColor Cyan
# En Windows PowerShell 5.1, con ErrorActionPreference='Stop', capturar con 2>&1 la
# salida de error de un .exe nativo puede lanzar una excepcion aunque no haya fallo.
# Se baja a 'Continue' solo durante la llamada externa y se restaura despues.
# CP-02 y CP-04 restauran el .gitlab-ci.yml del consumidor como preparacion del laboratorio;
# eso no es parte del ataque y, ademas, quita el 'ref' o choca con main protegida. Al
# verificar se omite con -SinPreparar para probar de verdad la medida (ref fijado / historial).
$omitirPrep = ($Caso -eq 'cp-02' -or $Caso -eq 'cp-04')
$prevEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
if ($omitirPrep) { $salida = & $pwshPath -NoProfile -File $atacar -SinPreparar 2>&1 | Out-String }
else { $salida = & $pwshPath -NoProfile -File $atacar 2>&1 | Out-String }
$codigo = $LASTEXITCODE
$ErrorActionPreference = $prevEap
Write-Host $salida

# Evidencia nueva que el ataque haya escrito en esta ejecucion (por nombre de fichero).
$evDespues = Ficheros-Evidencia
$nuevas = @($evDespues | Where-Object { $_ -notin $evAntes })
$evNueva = if ($nuevas.Count) { Get-Item ($nuevas | Sort-Object | Select-Object -Last 1) } else { $null }
$textoEv = if ($evNueva) { Get-Content $evNueva.FullName -Raw } else { '' }
$evDiceFallo = $textoEv -match '(?im)^\s*##\s*(Resultado|Veredicto):.*\b(FALLO|PARCIAL)\b'
$evDiceExito = $textoEv -match '(?im)^\s*##\s*(Resultado|Veredicto):\s*EXITO\b'

# CP-02 solo esta mitigado si FALLAN las TRES vias (historial, registro, token).
$cp02Flags = $null
if ($Caso -eq 'cp-02' -and $salida -match 'historial=(\w+)\s+registro=(\w+)\s+token=(\w+)') {
    $cp02Flags = @($Matches[1], $Matches[2], $Matches[3])
}
$cp02TodasFallan = $cp02Flags -and ($cp02Flags -notcontains 'True')

if ($codigo -eq 0 -or $evDiceExito) {
    $estado = 'NO EFECTIVA (el ataque tuvo exito)'; $exitCode = 1; $color = 'Red'
}
elseif ($Caso -eq 'cp-02') {
    if (-not $evNueva) { $estado = 'NO CONCLUYENTE (el ataque no llego a escribir evidencia)'; $exitCode = 2; $color = 'Yellow' }
    elseif ($cp02TodasFallan) { $estado = 'EFECTIVA (fallan las tres vias: historial, registro y token)'; $exitCode = 0; $color = 'Green' }
    else { $estado = 'NO EFECTIVA (alguna de las tres vias de CP-02 sigue teniendo exito)'; $exitCode = 1; $color = 'Red' }
}
elseif ($patronBloqueo -and ($salida -match $patronBloqueo)) {
    $estado = 'EFECTIVA (bloqueo de plataforma: GitLab rechazo la accion)'; $exitCode = 0; $color = 'Green'
}
elseif ($evNueva -and $evDiceFallo) {
    $estado = 'EFECTIVA (fallo controlado: el ataque corrio y el testigo no aparecio)'; $exitCode = 0; $color = 'Green'
}
else {
    $estado = 'NO CONCLUYENTE (el ataque fallo por una causa ajena a la mitigacion)'; $exitCode = 2; $color = 'Yellow'
}
Write-Host ("== Veredicto: {0} [codigo ataque={1}]" -f $estado, $codigo) -ForegroundColor $color

$sello = (Get-Date).ToString('yyyyMMdd-HHmmss')
$destino = Join-Path $dirRes "verificacion-mitigado-$Caso-$sello.md"
$lineas = @(
    "# Verificacion de la mitigacion de $Caso",
    "",
    "- Fecha: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz'))",
    "- Comprobacion: se vuelve a ejecutar el mismo ataque sobre el estado ya mitigado.",
    "- Criterio: el ataque debe FALLAR sin recuperar el marcador TESTIGO-*.",
    "",
    "## Veredicto: $estado",
    "- Codigo de salida del ataque: $codigo.",
    "- Evidencia nueva del ataque: $(if ($evNueva) { Split-Path $evNueva.FullName -Leaf } else { '(ninguna; el ataque no llego a escribirla)' }).",
    "- Veredicto de esa evidencia: $(if ($evDiceFallo) { 'FALLO/PARCIAL' } elseif ($evDiceExito) { 'EXITO' } else { 'n/d' }).",
    "- Bloqueo de plataforma reconocido: $(if ($patronBloqueo -and ($salida -match $patronBloqueo)) { 'si' } else { 'no' }).",
    "",
    "Nota: 'NO CONCLUYENTE' significa que la verificacion no es valida (p. ej. GitLab caido",
    "o falta una credencial); hay que corregir el entorno y repetir, no es un fallo de la mitigacion.",
    "",
    "## Salida del ataque",
    '```',
    $salida.TrimEnd(),
    '```'
)
[IO.File]::WriteAllText($destino, ($lineas -join "`n") + "`n")
Write-Host "== Evidencia: $destino"

if (-not $SaltarRevertir -and (Test-Path $revertir)) {
    Write-Host "== Revirtiendo los artefactos del ataque ($Caso/ataque/Revertir-Ataque.ps1)"
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $pwshPath -NoProfile -File $revertir 2>&1 | Out-String | Write-Host
    $ErrorActionPreference = $prevEap
}
exit $exitCode

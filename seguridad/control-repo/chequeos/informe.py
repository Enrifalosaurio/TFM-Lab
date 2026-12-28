# -*- coding: utf-8 -*-
"""Agrega las alertas de todos los chequeos y calcula las metricas.

- Normaliza la salida de Gitleaks (historial de CP-02) sin incluir el secreto.
- Clasifica cada alerta contra el inventario: las "sin clasificar" cuentan como
  falso positivo.
- Si alguna comprobacion no se completo (config o historial), NO calcula la
  cobertura y lo dice: "comprobacion no completada".
- Tiempo: media de varias ejecuciones de las comprobaciones comparada con la
  media de los pipelines de `main` del objetivo.
- El titulo indica el estado evaluado (variable ESTADO).
Solo AVISA: termina con codigo 0 (no bloquea el pipeline)."""
import json, os, sys, urllib.request, urllib.parse, urllib.error
from inventario import clasificar

API = os.environ.get("API", "http://gitlab.lab.local/api/v4")
TOKEN = os.environ.get("CONTROL_TOKEN", "")
ESTADO = os.environ.get("ESTADO", "vulnerable")
CASOS = ["CP-01", "CP-02", "CP-03", "CP-04", "CP-05"]
N_EJEC = 5  # cuantas ejecuciones promediar para el tiempo


def api(ruta):
    try:
        r = urllib.request.Request(API + ruta, headers={"PRIVATE-TOKEN": TOKEN})
        with urllib.request.urlopen(r, timeout=30) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except Exception:
        return None


def cargar(ruta, por_defecto):
    try:
        with open(ruta, encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return por_defecto


# --- Alertas de configuracion (objeto con estado de completitud) ---
cfg = cargar("alertas-config.json", {"completada": False, "error": "sin artefacto", "alertas": []})
if isinstance(cfg, list):  # compatibilidad con el formato antiguo
    cfg = {"completada": True, "error": None, "alertas": cfg}
alertas = list(cfg.get("alertas", []))
config_ok = bool(cfg.get("completada"))

# --- Historial (Gitleaks): estado de completitud + hallazgos ---
est_hist = cargar("estado-historial.json", {"completada": False, "error": "sin artefacto"})
historial_ok = bool(est_hist.get("completada"))
gl = cargar("alertas-historial.json", [])
if historial_ok and isinstance(gl, list) and gl:
    ficheros = sorted({(f.get("File") or f.get("file") or "?") for f in gl})
    reglas = sorted({(f.get("RuleID") or f.get("ruleID") or "?") for f in gl})
    cl = clasificar("secreto_historial", "*")
    alertas.append({
        "tipo": "secreto_historial", "identificador": ",".join(reglas),
        "caso": cl["caso"], "sec": cl["sec"], "severidad": cl["severidad_inv"] or "alta",
        "titulo": "Credencial encontrada en el historial del repositorio (Gitleaks)",
        "indicador": "%d hallazgo(s); fichero(s)=%s; regla(s)=%s" % (len(gl), ",".join(ficheros), ",".join(reglas)),
        "cuenta_cobertura": cl["cuenta_cobertura"], "clasificacion": cl["clasificacion"],
    })

completada = config_ok and historial_ok

# --- Metricas ---
total = len(alertas)
falsos = [a for a in alertas if a.get("clasificacion") == "sin clasificar"]
fp = (len(falsos) / total) if total else 0.0

# Cobertura: solo si TODO se completo; si no, no se calcula.
casos_cubiertos = sorted({a["caso"] for a in alertas if a.get("cuenta_cobertura")})
cobertura = len(casos_cubiertos) if completada else None

# Tiempo: media de las ultimas N ejecuciones de las comprobaciones (pipelines de
# este proyecto de control) frente a la media de los pipelines de `main` del objetivo.
def duracion_pipeline(idp, pl_id):
    full = api("/projects/%s/pipelines/%s" % (idp, pl_id)) or {}
    return full.get("duration")


dur_ejec = []
pid_pr = os.environ.get("CI_PROJECT_ID")
pid_pl = os.environ.get("CI_PIPELINE_ID")
if pid_pr:
    previos = api("/projects/%s/pipelines?ref=main&status=success&per_page=%d" % (pid_pr, N_EJEC)) or []
    for p in previos:
        d = duracion_pipeline(pid_pr, p["id"])
        if d:
            dur_ejec.append(d)
    # Esta ejecucion aun no esta "success"; sumamos la duracion de sus trabajos.
    if pid_pl:
        jobs = api("/projects/%s/pipelines/%s/jobs" % (pid_pr, pid_pl)) or []
        esta = sum(j.get("duration") or 0 for j in jobs if j.get("name") != "informe")
        if esta:
            dur_ejec.append(esta)
dur_ejec = dur_ejec[:N_EJEC]
media_ejec = (sum(dur_ejec) / len(dur_ejec)) if dur_ejec else None

# Baseline: media de los pipelines de `main` del objetivo (pipelines normales).
dur_obj = []
oobj = api("/projects/%s" % urllib.parse.quote(os.environ.get("OBJETIVO", "tfm/equipo-a/app-objetivo"), safe=""))
if oobj:
    pls = api("/projects/%s/pipelines?ref=main&per_page=20" % oobj["id"]) or []
    for p in pls:
        if p.get("status") != "success":
            continue
        d = duracion_pipeline(oobj["id"], p["id"])
        if d:
            dur_obj.append(d)
media_obj = (sum(dur_obj) / len(dur_obj)) if dur_obj else None
pct = ("%.0f%%" % (100.0 * media_ejec / media_obj)) if (media_ejec and media_obj) else "n/d"

# --- Informe ---
L = []
L.append("# Informe de comprobaciones automaticas (estado: %s)" % ESTADO)
L.append("")
L.append("Proyecto de control: `%s`. Las comprobaciones solo AVISAN; el pipeline no falla por una alerta." % os.environ.get("CI_PROJECT_PATH", "tfm/seguridad"))
L.append("")

# Estado de las comprobaciones (completitud)
L.append("## Estado de las comprobaciones")
L.append("")
L.append("- Configuracion (API): %s%s" % (
    "completada" if config_ok else "**NO completada**",
    "" if config_ok else " (%s)" % (cfg.get("error") or "motivo desconocido")))
L.append("- Historial (Gitleaks): %s%s" % (
    "completada" if historial_ok else "**NO completada**",
    "" if historial_ok else " (%s)" % (est_hist.get("error") or "motivo desconocido")))
if not completada:
    L.append("")
    L.append("> Alguna comprobacion no se completo, asi que **no se calcula la cobertura**. "
             "Revisa el token de control (CONTROL_TOKEN) y el acceso a la API/objetivo. "
             "El pipeline no se bloquea por ello.")
L.append("")

L.append("## Alertas")
L.append("")
if alertas:
    L.append("| Caso | CICD-SEC | Severidad | Titulo | Indicador | Clasificacion |")
    L.append("|---|---|---|---|---|---|")
    for a in sorted(alertas, key=lambda x: (x["caso"], x["titulo"])):
        L.append("| %s | %s | %s | %s | %s | %s |" % (
            a["caso"], a["sec"], a["severidad"], a["titulo"],
            a["indicador"].replace("|", "/"), a.get("clasificacion", "conocida")))
else:
    L.append("Sin alertas." if completada else "No hay alertas disponibles (comprobacion no completada).")
L.append("")

L.append("## Metricas")
L.append("")
if completada:
    L.append("- **Cobertura:** %d/5 vectores detectados (%s). CP-05 no suma: el modo privilegiado del runner no se expone por la API (se corrige desde el informe)." % (
        cobertura, ", ".join(casos_cubiertos) or "ninguno"))
else:
    L.append("- **Cobertura:** no disponible (alguna comprobacion no se completo).")
L.append("- **Falsos positivos:** %d/%d (%.0f%%) sobre el estado evaluado; una alerta es falso positivo si no coincide con el inventario de debilidades conocidas (queda 'sin clasificar')." % (
    len(falsos), total, 100.0 * fp))
if media_ejec:
    L.append("- **Tiempo de las comprobaciones:** media de %.0f s sobre %d ejecucion(es); %s de la media de los pipelines de `main` del objetivo (%s). Corren en un proyecto aparte, asi que no alargan el pipeline del objetivo." % (
        media_ejec, len(dur_ejec), pct,
        ("%.0f s" % media_obj) if media_obj else "n/d"))
else:
    L.append("- **Tiempo de las comprobaciones:** n/d (sin ejecuciones medibles todavia).")
L.append("")

L.append("## Cobertura por caso")
L.append("")
L.append("| Caso | Vector | Comprobacion | Estado |")
L.append("|---|---|---|---|")
filas = [
    ("CP-01", "CICD-SEC-4", "Variable sensible sin enmascarar/proteger + runner no protegido (API)"),
    ("CP-02", "CICD-SEC-6", "Variable sin enmascarar y token amplio (API) + credencial en historial (Gitleaks)"),
    ("CP-03", "CICD-SEC-1", "Rama de produccion escribible por Developer + runner de deploy no protegido (API)"),
    ("CP-04", "CICD-SEC-3", "include de terceros sin 'ref' (chequeo propio; poutine no lo cubre)"),
    ("CP-05", "CICD-SEC-5", "Runner compartido (API, informativo). Privilegio no visible por API"),
]
for c, sec, desc in filas:
    if not completada:
        estado = "n/d (no completada)"
    elif c in casos_cubiertos:
        estado = "Detectado"
    elif c == "CP-05":
        estado = "Informativo / no cubierto"
    else:
        estado = "No detectado"
    L.append("| %s | %s | %s | %s |" % (c, sec, desc, estado))

with open("informe.md", "w", encoding="utf-8") as f:
    f.write("\n".join(L) + "\n")
print("\n".join(L))
sys.exit(0)

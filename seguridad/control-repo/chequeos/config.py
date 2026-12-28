# -*- coding: utf-8 -*-
"""Chequeos de configuracion sobre el estado del objetivo (API de GitLab).

Las REGLAS son genericas (no contienen nombres del laboratorio): recorren todas
las variables, todos los runners, etc., y detectan la desconfiguracion. El caso
concreto se asigna DESPUES consultando el inventario de debilidades conocidas
(inventario.py). Lo que no este en el inventario queda "sin clasificar".

Solo AVISA: nunca hace fallar el pipeline (termina con codigo 0). No escribe
NUNCA valores de variables ni de tokens, solo indicadores observables.

Salida (alertas-config.json): objeto {"completada": bool, "error": str|None,
"alertas": [...]}. Si una comprobacion no se completa (p. ej. token invalido o
API caida) se marca completada=False y el informe NO calcula la cobertura.
"""
import os, sys, json
from comun import api, pid
from inventario import clasificar

OBJ = os.environ.get("OBJETIVO", "tfm/equipo-a/app-objetivo")
P3 = os.environ.get("APPP3", "tfm/equipo-b/app-p3")

# Palabras que marcan una variable como potencialmente sensible (regla generica).
SENSIBLE = ("TOKEN", "PASSWORD", "PASSWD", "PWD", "SECRET", "KEY", "CRED", "APIKEY", "PRIVATE")

alertas = []


def nueva(tipo, identificador, severidad_regla, titulo, indicador):
    """Crea una alerta generica y la clasifica contra el inventario."""
    cl = clasificar(tipo, identificador)
    sev = cl["severidad_inv"] or severidad_regla
    alertas.append({
        "tipo": tipo, "identificador": identificador,
        "caso": cl["caso"], "sec": cl["sec"], "severidad": sev,
        "titulo": titulo, "indicador": indicador,
        "cuenta_cobertura": cl["cuenta_cobertura"],
        "clasificacion": cl["clasificacion"],
    })


def es_sensible(nombre):
    n = (nombre or "").upper()
    return any(p in n for p in SENSIBLE)


def extraer_incluido(entrada):
    """De una entrada del bloque include, extrae la ruta del proyecto/componente
    de forma generica (sin nombres del laboratorio)."""
    for clave in ("project:", "component:", "remote:"):
        pos = entrada.find(clave)
        if pos >= 0:
            resto = entrada[pos + len(clave):].strip()
            tok = resto.replace("\n", " ").split()
            if tok:
                val = tok[0].strip("'\"")
                val = val.split("@")[0]
                return val
    return ""


completada = True
error = None
try:
    idObj = pid(OBJ)
    idP3 = pid(P3)
    if not idObj:
        raise RuntimeError("no se pudo resolver el proyecto objetivo (token o ruta?)")

    # --- Regla generica 1: variables sensibles sin enmascarar o sin proteger ---
    vars_obj = api("/projects/%s/variables?per_page=100" % idObj)
    if vars_obj is None:
        raise RuntimeError("no se pudieron leer las variables del objetivo")
    for v in vars_obj:
        if es_sensible(v.get("key")) and (not v.get("masked") or not v.get("protected")):
            nueva("variable", v["key"], "alta",
                  "Variable sensible sin enmascarar/proteger",
                  "%s: masked=%s, protected=%s" % (v["key"], v.get("masked"), v.get("protected")))

    # --- Regla generica 2: runners no protegidos del objetivo ---
    runners_obj = api("/projects/%s/runners" % idObj) or []
    for r in runners_obj:
        d = api("/runners/%s" % r["id"]) or {}
        if d.get("access_level") == "not_protected":
            nueva("runner_inseguro", d.get("description"), "media",
                  "Runner no protegido (ejecuta trabajos de ramas no protegidas)",
                  "runner '%s': access_level=%s, run_untagged=%s, tags=%s" % (
                      d.get("description"), d.get("access_level"),
                      d.get("run_untagged"), d.get("tag_list")))

    # --- Regla generica 3: tokens de proyecto activos con scope amplio ---
    for t in (api("/projects/%s/access_tokens" % idObj) or []):
        if t.get("active") and "api" in (t.get("scopes") or []):
            nueva("token_amplio", t.get("name"), "alta",
                  "Token de proyecto activo con scope amplio",
                  "token '%s': scopes=%s, caduca=%s" % (
                      t.get("name"), ",".join(t.get("scopes") or []), t.get("expires_at")))

    # --- Regla generica 4: rama de produccion escribible/fusionable por Developer ---
    for b in (api("/projects/%s/protected_branches" % idObj) or []):
        push = [a.get("access_level") for a in b.get("push_access_levels", [])]
        merge = [a.get("access_level") for a in b.get("merge_access_levels", [])]
        if 30 in push or 30 in merge:
            nueva("rama_developer", b["name"], "alta",
                  "Rama de produccion escribible/fusionable por rol Developer",
                  "%s: push=%s, merge=%s (30=Developer)" % (b["name"], push, merge))

    # --- Regla generica 5: include de otro proyecto/componente sin fijar 'ref' ---
    raw = api("/projects/%s/repository/files/%s/raw?ref=main" % (idObj, "%2Egitlab-ci%2Eyml"), raw=True)
    if raw:
        lineas = raw.decode("utf-8", "replace").splitlines()
        dentro = False
        bloque = []
        for ln in lineas:
            s = ln.strip()
            if s.startswith("#"):
                continue
            if s.startswith("include:"):
                dentro = True
                continue
            if dentro:
                if ln and not ln[0].isspace() and s.endswith(":"):
                    dentro = False
                else:
                    bloque.append(s)
        entradas = [e for e in "\n".join(bloque).split("- ") if e.strip()]
        for e in entradas:
            refiere = ("project:" in e) or ("remote:" in e) or ("component:" in e)
            tiene_ref = ("ref:" in e) or ("@" in e)
            if refiere and not tiene_ref:
                incluido = extraer_incluido(e)
                nueva("include_sin_ref", incluido, "alta",
                      "Inclusion de un componente de terceros sin fijar 'ref'",
                      "include sin ref en .gitlab-ci.yml (incluido: %s)" % (incluido or "desconocido"))

    # --- Regla generica 6: runner compartido entre proyectos vigilados ---
    runObj = {r["id"] for r in runners_obj}
    runP3 = {r["id"] for r in (api("/projects/%s/runners" % idP3) or [])}
    for rid in (runObj & runP3):
        d = api("/runners/%s" % rid) or {}
        nueva("runner_compartido", d.get("description"), "informativa",
              "Runner compartido entre proyectos (el modo privilegiado no lo expone la API)",
              "runner '%s' habilitado en %s y %s" % (d.get("description"), OBJ, P3))

except Exception as e:  # la comprobacion NO se completo: no bloquear, pero marcarlo
    completada = False
    error = str(e)
    sys.stderr.write("La comprobacion de configuracion NO se completo: %s\n" % e)

for a in alertas:
    print("[%s] %s (%s) %s :: %s" % (a["severidad"].upper(), a["caso"], a["sec"], a["titulo"], a["indicador"]))
if completada and not alertas:
    print("Comprobacion completada: sin alertas de configuracion.")
if not completada:
    print("AVISO: comprobacion de configuracion NO completada (%s)." % error)

with open("alertas-config.json", "w", encoding="utf-8") as f:
    json.dump({"completada": completada, "error": error, "alertas": alertas},
              f, ensure_ascii=False, indent=2)
sys.exit(0)

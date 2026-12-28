"""Utilidades comunes de los chequeos de seguridad (solo biblioteca estandar).
No imprime NUNCA valores de variables ni de tokens: solo indicadores."""
import json, os, urllib.request, urllib.parse, urllib.error

API = os.environ.get("API", "http://gitlab.lab.local/api/v4")
TOKEN = os.environ.get("CONTROL_TOKEN", "")

def _req(ruta, raw=False):
    url = ruta if ruta.startswith("http") else API + ruta
    r = urllib.request.Request(url, headers={"PRIVATE-TOKEN": TOKEN})
    with urllib.request.urlopen(r, timeout=30) as resp:
        datos = resp.read()
    return datos if raw else json.loads(datos.decode("utf-8"))

def api(ruta, raw=False):
    try:
        return _req(ruta, raw=raw)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise

def pid(path):
    p = api("/projects/" + urllib.parse.quote(path, safe=""))
    return p["id"] if p else None

def alerta(lista, caso, sec, severidad, titulo, indicador, cubierto=True):
    """Anade una alerta. 'indicador' es la prueba observable, nunca un secreto."""
    lista.append({"caso": caso, "sec": sec, "severidad": severidad,
                  "titulo": titulo, "indicador": indicador, "cubierto": cubierto})

def guardar(lista, ruta):
    with open(ruta, "w", encoding="utf-8") as f:
        json.dump(lista, f, ensure_ascii=False, indent=2)

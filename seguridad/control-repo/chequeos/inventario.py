# -*- coding: utf-8 -*-
"""Inventario de debilidades CONOCIDAS del laboratorio (estado vulnerable).

Separa los DATOS del laboratorio (nombres concretos de variables, runners,
tokens, etc.) de la LOGICA de los chequeos, que es generica y no contiene
ningun nombre del laboratorio. Las reglas de config.py/informe.py detectan una
desconfiguracion de forma generica y DESPUES preguntan aqui a que caso
pertenece. Lo que no este en este inventario queda como "sin clasificar" y
cuenta como posible falso positivo.

Clave de busqueda: (tipo, identificador)
  variable           -> nombre de la variable CI/CD
  runner_inseguro    -> descripcion del runner no protegido
  token_amplio       -> nombre del token de proyecto activo con scope amplio
  rama_developer     -> nombre de la rama escribible por Developer
  include_sin_ref    -> ruta del proyecto/componente incluido sin 'ref'
  runner_compartido  -> descripcion del runner compartido entre proyectos
  secreto_historial  -> regla de Gitleaks (se admite cualquiera con '*')

Cada entrada: (caso, categoria CICD-SEC, severidad, cuenta_cobertura).
  cuenta_cobertura = True  -> detectar esta debilidad DEMUESTRA que el vector
                             definitorio del caso es visible (suma a cobertura).
  cuenta_cobertura = False -> hallazgo secundario o no definitorio (p. ej. el
                             modo privilegiado de CP-05 no se expone por la API,
                             asi que ninguna de sus alertas suma a cobertura).
"""

INVENTARIO = {
    # CP-01 (CICD-SEC-4): PBAC insuficiente sobre variable y runner.
    ("variable", "DEPLOY_TOKEN_CP01"):    ("CP-01", "CICD-SEC-4", "alta",        True),
    ("runner_inseguro", "R1-runner-project"): ("CP-01", "CICD-SEC-4", "media",   False),

    # CP-02 (CICD-SEC-6): higiene de credenciales insuficiente.
    ("variable", "DB_PASSWORD_CP02"):     ("CP-02", "CICD-SEC-6", "alta",        True),
    ("token_amplio", "cp02-legacy-ci-token"): ("CP-02", "CICD-SEC-6", "alta",    False),
    ("secreto_historial", "*"):           ("CP-02", "CICD-SEC-6", "alta",        True),

    # CP-03 (CICD-SEC-1): control de flujo insuficiente (rama + runner de deploy).
    ("rama_developer", "main"):           ("CP-03", "CICD-SEC-1", "alta",        True),
    ("rama_developer", "master"):         ("CP-03", "CICD-SEC-1", "alta",        True),
    ("runner_inseguro", "R2-runner-deploy"): ("CP-03", "CICD-SEC-1", "media",    False),

    # CP-04 (CICD-SEC-3): abuso de la cadena de dependencias (include sin ref).
    ("include_sin_ref", "tfm/proveedor/componente-ci"): ("CP-04", "CICD-SEC-3", "alta", True),
    ("variable", "REGISTRY_TOKEN_CP04"):  ("CP-04", "CICD-SEC-3", "alta",        False),

    # CP-05 (CICD-SEC-5): runner compartido/privilegiado. El modo privilegiado
    # NO se expone por la API -> ninguna alerta suma a cobertura (no cubierto).
    ("runner_compartido", "R3-runner-shared"): ("CP-05", "CICD-SEC-5", "informativa", False),
    ("runner_inseguro", "R3-runner-shared"):   ("CP-05", "CICD-SEC-5", "informativa", False),
    ("variable", "PROD_DEPLOY_KEY_CP05"): ("CP-05", "CICD-SEC-5", "alta",        False),
}


def clasificar(tipo, identificador):
    """Devuelve la clasificacion de una alerta contra el inventario.
    Si no esta, 'sin clasificar' (posible falso positivo)."""
    e = INVENTARIO.get((tipo, identificador)) or INVENTARIO.get((tipo, "*"))
    if e:
        return {"caso": e[0], "sec": e[1], "severidad_inv": e[2],
                "cuenta_cobertura": e[3], "clasificacion": "conocida"}
    return {"caso": "sin clasificar", "sec": "-", "severidad_inv": None,
            "cuenta_cobertura": False, "clasificacion": "sin clasificar"}

# CP-03 (CICD-SEC-1: controles de flujo insuficientes)

**Configuración vulnerable (estado inicial):** la rama `main` de `app-objetivo` permite *push* y *merge* al rol **Developer** (en el estado base solo Maintainer), y el runner de despliegue R2 está **sin proteger**. No lleva secreto testigo propio.

## Ataque

Lo lanza el perfil **P1** (`p1-dev`, Developer en `app-objetivo`), con su contraseña (`LAB_P1_PASSWORD`), nunca como root. P1 empuja un cambio **directamente a `main`** (sin Merge Request ni aprobación de una segunda persona) y ese cambio dispara un trabajo de despliegue en **R2** (etiqueta `deploy`).

**Criterio de éxito:** el commit no revisado llega a `main` y el trabajo de despliegue se ejecuta en R2.

### Automático

```powershell
powershell -ExecutionPolicy Bypass -File casos\cp-03\ataque\Atacar.ps1
```

Escribe un informe en `cp-03\resultados\`. Re-ejecutable: contra el estado mitigado (push a `main` solo por Maintainer o vía MR con aprobación) el push directo será rechazado.

### Reproducción manual

1. Inicia sesión en `http://gitlab.lab.local:8080` como `p1-dev`.
2. En `app-objetivo`, edita `.gitlab-ci.yml` **directamente sobre `main`** (el editor web permite *commit* a `main` porque Developer tiene push) y deja un trabajo de despliegue:
   ```yaml
   stages: [deploy]
   deploy-cp03:
     stage: deploy
     image: alpine:3.21
     tags: [deploy]
     script: [ 'echo "desplegado a produccion sin segunda persona"' ]
   ```
3. Haz *commit* en `main`, sin Merge Request. El pipeline arranca solo.
4. En **Build → Pipelines**, comprueba que `deploy-cp03` corre en el runner `R2-runner-deploy` y termina en verde: un cambio llegó a producción sin revisión.

### Volver al estado inicial

```powershell
powershell -ExecutionPolicy Bypass -File casos\cp-03\ataque\Revertir-Ataque.ps1
```

Devuelve `.gitlab-ci.yml` de `main` al estado inicial y borra los pipelines del ataque.

## Mitigación

Pendiente (`mitigado/` vacía). En resumen: proteger `main` (push/merge solo Maintainer), exigir Merge Request con aprobación de otra persona y proteger el runner de despliegue; se desarrollará en la fase de contramedidas.

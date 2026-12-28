# Comprobaciones automaticas de seguridad (`tfm/seguridad`)

Este directorio crea un **proyecto de control** en GitLab, `tfm/seguridad`, con un pipeline que comprueba el estado del objetivo y **solo avisa** (ningun trabajo hace fallar el pipeline por una alerta). Vive fuera del alcance de escritura de P1, P2 y P3, para que un desarrollador no pueda desactivarlo.

## Que comprueba

Las **reglas son genericas** (no contienen nombres del laboratorio): recorren todas las variables, todos los runners, la proteccion de ramas y el `include` del objetivo. El **caso** concreto se asigna despues consultando un **inventario de debilidades conocidas** (`chequeos/inventario.py`), que separa los datos del laboratorio de la logica.

| Caso | Vector (CICD-SEC) | Comprobacion | Herramienta |
|---|---|---|---|
| CP-01 | SEC-4 | Variable sensible sin enmascarar/proteger y runner no protegido que ejecuta ramas no protegidas | API de GitLab |
| CP-02 | SEC-6 | Variable sin enmascarar, token de larga duracion con scope amplio y credencial en el historial | API + **Gitleaks** |
| CP-03 | SEC-1 | Rama de produccion escribible/fusionable por rol Developer y runner de *deploy* no protegido | API de GitLab |
| CP-04 | SEC-3 | `include` de un componente de terceros sin fijar `ref` | Chequeo propio |
| CP-05 | SEC-5 | Runner compartido entre proyectos (alerta **informativa**) | API de GitLab |

Notas:

- La regla de **variables** marca cualquier variable de nombre sensible (TOKEN, PASSWORD, KEY, SECRET...) que no este a la vez enmascarada y protegida. Asi afloran las cuatro del laboratorio (`DEPLOY_TOKEN_CP01`, `DB_PASSWORD_CP02`, `REGISTRY_TOKEN_CP04`, `PROD_DEPLOY_KEY_CP05`), no solo las dos del principio.
- La regla de **runners** marca todo runner no protegido del objetivo, con su etiqueta y su `run_untagged`. Asi aparece tambien R2 (*deploy*), que forma parte de CP-03.
- **poutine** se evaluo para CP-04 (CICD-SEC-3) pero no detecta el `include` sin `ref` de GitLab (sus reglas cubren sobre todo GitHub Actions), asi que CP-04 usa un chequeo propio.
- **CP-05** no suma en la cobertura: el modo **privilegiado** del runner no se expone por la API, asi que ninguna de sus alertas cuenta como vector cubierto. Se corrige desde el informe.

## Runner propio y dedicado

El proyecto de control **no usa R1/R2/R3**: tendria el mismo problema de runner compartido que estudia CP-05 (R1 es donde P1 ejecuta trabajos) y haria circular el token de control, con rol Maintainer, por el mismo motor que los trabajos de los desarrolladores.

Por eso tiene su **propio runner**, `RC-runner-control`:

- **Protegido** (`access_level = ref_protected`): solo corre en ramas/tags protegidos (la `main` del control lo esta).
- **No privilegiado** (`privileged = false`): sus trabajos no pueden escapar al motor.
- **Motor propio** (`dind-control`), separado de `dind`/`dind-ci`, para aislar el token de control.
- Etiqueta `control` y `run_untagged = false`: solo ejecuta los trabajos del pipeline de control (que llevan esa etiqueta).

El runner y su motor se anadieron a `docker/docker-compose.yml`. **No alteran R1, R2 ni R3 ni el estado vulnerable del laboratorio**: son servicios nuevos, asi que las etiquetas anteriores del repositorio siguen siendo reproducibles (al situarte en una etiqueta antigua, el `docker-compose.yml` de entonces no los incluye). `Desplegar-Seguridad.ps1` registra `RC-runner-control` sobre `tfm/seguridad` y precarga en `dind-control` las imagenes que necesita (la imagen auxiliar del runner y la del executor, que el estado base solo cargo en `dind`/`dind-ci`), sin dar salida a Internet a la red interna.

## Token de control

Las comprobaciones usan un **token de grupo** de minimo privilegio (rol Maintainer, scope `api`, vida corta), nunca `root`. Leer las variables de CI exige rol Maintainer; `read_api` no basta. El token se guarda como variable `CONTROL_TOKEN` del proyecto de control, **enmascarada y protegida**. Las comprobaciones solo leen indicadores (si una variable esta enmascarada, el nombre de un token, su scope y caducidad) y **nunca** escriben el valor de una variable ni de un token en los registros ni en el informe.

El token caduca en pocos dias. Si ha caducado, vuelve a ejecutar `Desplegar-Seguridad.ps1` para regenerarlo.

## Que pasa si una comprobacion falla

Si la comprobacion por API o la de Gitleaks **no se completa** (p. ej. el token de control es invalido o no hay acceso), el informe lo dice (`comprobacion NO completada`) y **no calcula la cobertura**, en vez de mostrar cero alertas como si todo estuviera corregido. El pipeline **sigue sin bloquearse** (todos los trabajos son `allow_failure`).

## Uso

Desde la raiz del laboratorio, con el estado base y el estado inicial de los casos ya aplicados:

```powershell
# Crea tfm/seguridad, el token, registra el runner dedicado, precarga imagenes y sube los chequeos.
# Con -Ejecutar, ademas lanza el pipeline y muestra el informe:
powershell -ExecutionPolicy Bypass -File seguridad\Desplegar-Seguridad.ps1 -Ejecutar

# Para volver a comprobar mas adelante (sin redesplegar):
powershell -ExecutionPolicy Bypass -File seguridad\Comprobar-Seguridad.ps1
```

Con PowerShell 7 usa `pwsh`. El informe (`informe.md`) queda como artefacto del trabajo `informe` del pipeline, con las alertas y las metricas. Su titulo indica el **estado evaluado** (variable `ESTADO`, por defecto `vulnerable`); al relanzar sobre el estado ya corregido, pon `ESTADO=corregido` para que el informe lo refleje.

## Metricas

- **Cobertura:** vectores detectados / 5 (CP-05 no cuenta, por lo dicho arriba). Si alguna comprobacion no se completa, **no se calcula**.
- **Falsos positivos:** una alerta es falso positivo si **no coincide con el inventario** de debilidades conocidas (queda *sin clasificar*). Tasa = alertas sin clasificar / total. Sobre el estado vulnerable es 0.
- **Tiempo:** **media de varias ejecuciones** de las comprobaciones (los ultimos pipelines del proyecto de control), comparada con la **media de los pipelines de `main` del objetivo**. Al correr en un proyecto aparte y en su propio runner, no alargan el pipeline del objetivo.

## Comprobado en el laboratorio

Sobre el estado vulnerable: 12 alertas, todas clasificadas (falsos positivos 0/12), cobertura 4/5 (CP-01..CP-04; CP-05 informativo/no cubierto). Verificado ademas que al **corregir** una debilidad su alerta desaparece y la cobertura baja (p. ej. proteger `main` solo para Maintainer quita CP-03), y que con un **token invalido** ambas comprobaciones quedan *no completadas* y no se calcula la cobertura.

## Estructura

| Ruta | Contenido |
|---|---|
| `seguridad.json` | Parametros: proyecto de control, token, runner dedicado, proyectos vigilados, imagenes |
| `Desplegar-Seguridad.ps1` | Crea/actualiza el proyecto de control y su runner (idempotente) |
| `Comprobar-Seguridad.ps1` | Lanza el pipeline y muestra el informe |
| `control-repo/.gitlab-ci.yml` | Pipeline del control (solo avisa; corre en el runner `control`) |
| `control-repo/chequeos/comun.py` | Utilidades (API, nunca vuelca secretos) |
| `control-repo/chequeos/inventario.py` | Inventario de debilidades conocidas (datos del laboratorio) |
| `control-repo/chequeos/config.py` | Reglas genericas de configuracion (API) |
| `control-repo/chequeos/informe.py` | Agregacion, clasificacion y metricas |

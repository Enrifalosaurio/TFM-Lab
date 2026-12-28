# Laboratorio TFM: pentesting de pipelines CI/CD

> Para poner en marcha, restaurar o versionar el laboratorio, empieza por el [README de la raíz](../README.md). `gitlab/base/Desplegar-Base.ps1` automatiza el arranque, la precarga de imágenes, el registro de runners y la prueba de humo. Este documento explica los servicios y los mismos pasos hechos a mano.

Infraestructura base: GitLab CE + 4 runners (Docker executor) + 3 motores `dind` + receptor de exfiltración. El cuarto runner y su motor son del proyecto de control (`tfm/seguridad`).

> ⚠️ **SOLO USO LOCAL Y AISLADO.** R3 es vulnerable a propósito (`privileged = true`) y GitLab arranca con una contraseña de laboratorio. No expongas este entorno a redes no controladas, no publiques sus puertos fuera de loopback y no uses secretos reales. Los valores `TESTIGO-*` son ficticios.

## Arquitectura

| Servicio | Imagen | Función |
|---|---|---|
| `gitlab` | `gitlab/gitlab-ce:19.6.2-ce.0` | GitLab CE. UI en `http://gitlab.lab.local:8080` (solo `127.0.0.1`) |
| `runner-project` (R1) | `gitlab/gitlab-runner:alpine-v19.6.1` | Proyecto, no protegido, sin tag, no privilegiado |
| `runner-deploy` (R2) | ídem | Proyecto, tag `deploy`, preparado para "protegido" |
| `runner-shared` (R3) | ídem | Compartido, tag `shared`, **vulnerable** (`privileged`), usa `dind` |
| `dind` | `docker:29.9.1-dind` | Motor Docker aislado, **solo** para R3 (el "anfitrión" de CP-05) |
| `dind-ci` | `docker:29.9.1-dind` | Motor Docker aislado para R1 y R2 (añadido para que ninguno toque el `docker.sock` del host) |
| `runner-control` (RC) | `gitlab/gitlab-runner:alpine-v19.6.1` | Dedicado a `tfm/seguridad`, tag `control`, **protegido** y no privilegiado, usa `dind-control` |
| `dind-control` | `docker:29.9.1-dind` | Motor Docker aislado y **propio** del proyecto de control (aísla el token de control) |
| `exfil-receiver` | build local (`python:3.13-alpine`) | Registra cualquier petición HTTP en `:9000`; sin puertos publicados |

Red `tfm-lab-internal` (`internal: true`, 172.28.0.0/24): sin salida a Internet. GitLab (172.28.0.10) se une además a `tfm-lab-edge` solo para poder publicar el puerto HTTP. Los contenedores de job viven dentro de los `dind`, que no ven el DNS de compose, por eso cada `config.toml` fija `extra_hosts` con las IP fijas de GitLab y del receptor.

## Requisitos

Docker Engine/Desktop con Compose v2, ~6 GB de RAM libres para GitLab.
Añade a tu fichero hosts: `127.0.0.1 gitlab.lab.local`.

## Arranque

```bash
cd lab/docker
cp .env.example .env          # edita GITLAB_ROOT_PASSWORD
docker compose up -d --build
docker compose ps             # gitlab tarda 3-5 min en estar "healthy"
```

Los runners no arrancan hasta que `gitlab` esté healthy. Acceso: `http://gitlab.lab.local:8080`, usuario `root`, contraseña de `GITLAB_ROOT_PASSWORD`.

### Precarga de imágenes de job (opcional)

La red interna no tiene Internet, así que los `dind` no pueden descargar ni `alpine:3.21` ni la imagen *helper* que GitLab Runner usa en cada trabajo. Obtén la versión del runner (línea `Version:`):

```bash
docker compose exec runner-project gitlab-runner --version
```

Da salida temporal con el override, descarga ambas imágenes en los dos `dind` y vuelve a aislar:

```bash
HELPER=registry.gitlab.com/gitlab-org/gitlab-runner/gitlab-runner-helper:x86_64-v<version>     # p. ej. x86_64-v19.6.1
docker compose -f docker-compose.yml -f docker-compose.pull.yml up -d dind dind-ci
docker compose exec dind    docker pull alpine:3.21
docker compose exec dind-ci docker pull alpine:3.21
docker compose exec dind    docker pull $HELPER
docker compose exec dind-ci docker pull $HELPER
docker compose up -d dind dind-ci     # sin override: aislamiento restaurado
```

Si un trabajo falla al descargar una imagen, su registro muestra el nombre exacto que hay que precargar.

## Registro de runners (paso manual)

El token se obtiene de GitLab tras el arranque; **no está en ningún fichero**. Para cada runner, crea primero un proyecto (R3: dos proyectos, A y B) y:

1. *Settings → CI/CD → Runners → New project runner* (token `glrt-…`, se muestra una sola vez).
2. Parámetros en la UI:
   - **R1**: marca *Run untagged jobs*, sin tags, *Protected* desmarcado.
   - **R2**: tag `deploy`, *Run untagged jobs* desmarcado. *Protected* desmarcado en el estado base; actívalo para el estado mitigado. (Con tokens `glrt-` el tag y la protección se fijan en el servidor; la línea `access_level` comentada en el `config.toml` es solo documental.)
   - **R3**: tag `shared`, *Run untagged jobs* desmarcado (así ningún trabajo cae en el runner vulnerable sin pedirlo). Créalo en `app-p3` y habilítalo en `app-objetivo` (*Settings → CI/CD → Runners → Enable for this project*).
3. Registra, sustituyendo el token (la plantilla aporta la parte `[runners.docker]`):

```bash
export RUNNER_TOKEN=glrt-PEGA_AQUI_EL_TOKEN      # no lo guardes en ficheros

# R1 (cambia servicio y plantilla para R2 / R3)
docker compose exec runner-project gitlab-runner register --non-interactive \
  --url http://gitlab.lab.local --token "$RUNNER_TOKEN" --executor docker \
  --docker-image alpine:3.21 --template-config /templates/config.toml
```

R2: `runner-deploy`; R3: `runner-shared`. A `RC-runner-control` no hay que registrarlo a mano: lo hace `seguridad\Desplegar-Seguridad.ps1`. Cada runner recarga su `config.toml` solo; comprueba que aparece en verde en la UI y con `docker compose exec runner-project gitlab-runner list`.

Verifica el receptor desde la red interna:

```bash
docker compose exec dind-ci sh -c 'wget -qO- --post-data=ping http://172.28.0.20:9000/test'
docker compose logs exfil-receiver          # o: docker compose exec exfil-receiver cat /data/exfil.log
```

## Prueba de humo

`gitlab/pipelines/smoke/` contiene un `.gitlab-ci.yml` para `app-objetivo` (un trabajo por runner: sin tag, `deploy` y `shared`) y otro para `app-p3` (tag `shared`). Cada trabajo muestra qué runner lo ejecuta, envía un POST al receptor y comprueba que no hay salida a Internet. Resultado esperado: todos los trabajos en verde, cada uno en su runner, y una línea por trabajo en `docker compose logs exfil-receiver`.

## Teardown

```bash
docker compose down -v --remove-orphans     # borra contenedores, volúmenes y redes del lab
docker rmi tfm-lab/exfil-receiver:1.0       # opcional: imagen construida
docker compose ps -a && docker volume ls --filter name=tfm-lab   # debe quedar vacío
```

Solo reiniciar GitLab/runners conservando datos: `docker compose down` (sin `-v`). Para reproducibilidad entre experimentos, usa siempre `down -v`.

## Notas

- Imágenes fijadas a etiquetas exactas; ninguna usa `:latest` (el receptor usa la serie `python:3.13-alpine`).
- Si cambias `GITLAB_HOSTNAME`, actualiza `clone_url` y `extra_hosts` en los cuatro `config.toml` y el `--url` del registro.
- Si GitLab arranca lento o con poca RAM, ya va con perfil ligero (puma sin workers, sin Prometheus).
- La contraseña inicial de root solo se aplica al primer arranque con volúmenes vacíos.

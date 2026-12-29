# TFM-Lab

Laboratorio del TFM "SecDevOps: Pruebas de penetración sobre pipelines de CI/CD". Levanta en tu equipo un GitLab CE con tres runners (más uno propio del proyecto de control), dentro de una red sin salida a Internet, y lo deja siempre en la misma configuración de partida.

> ⚠️ **Solo para uso local y aislado.** El runner R3 es vulnerable a propósito. No publiques los puertos fuera de tu equipo ni uses credenciales reales.

## Qué hay en el repositorio

| Ruta | Contenido |
|---|---|
| `docker/` | Servicios del laboratorio: GitLab, runners, motores `dind` y receptor. El detalle está en [docker/README.md](docker/README.md) |
| `docker/.env.example` | Plantilla de contraseñas. La copia real (`docker/.env`) no se sube a Git |
| `gitlab/base/base.json` | Estado base de GitLab: ajustes, grupos, proyectos, usuarios, runners y prueba de humo |
| `gitlab/base/Desplegar-Base.ps1` | Lleva el laboratorio a ese estado |
| `gitlab/base/Comprobar-Base.ps1` | Compara tu GitLab con ese estado, sin cambiar la configuración |
| `gitlab/pipelines/smoke/` | Pipelines de la prueba de humo |
| `casos/` | Estado inicial vulnerable de los cinco casos de prueba. Ver [casos/README.md](casos/README.md) |
| `seguridad/` | Proyecto de control con comprobaciones automaticas (solo avisan). Ver [seguridad/README.md](seguridad/README.md) |

## Requisitos

- Docker Desktop (o Docker Engine) con Compose v2 y unos 6 GB de RAM libres.
- PowerShell 5.1 (el que trae Windows) o PowerShell 7.
- Conexión a Internet la primera vez, para descargar las imágenes.
- Esta línea en el fichero `hosts` (en Windows, `C:\Windows\System32\drivers\etc\hosts`): `127.0.0.1 gitlab.lab.local`

## Iniciar el laboratorio

Desde la raíz del repositorio, en PowerShell:

```powershell
Copy-Item docker\.env.example docker\.env      # solo la primera vez
notepad docker\.env                            # cambia las cuatro contraseñas
powershell -ExecutionPolicy Bypass -File gitlab\base\Desplegar-Base.ps1
```

Con PowerShell 7, usa `pwsh` en lugar de `powershell`. El primer arranque tarda varios minutos.

El script hace todo esto:

1. Levanta los servicios y espera a que GitLab esté listo.
2. Copia a los motores `dind` las imágenes que usan los trabajos, sin dar salida a Internet a la red interna.
3. Configura GitLab con su API según `base.json` y registra los tres runners.
4. Ejecuta la prueba de humo: cada trabajo debe caer en su runner, llegar al receptor y no tener salida a Internet.
5. Compara el resultado con `base.json`. Debe terminar con `Laboratorio en el estado base.`

Después puedes entrar en <http://gitlab.lab.local:8080> con `root` o con `p1-dev`, `p2-proveedor` y `p3-otro`, y las contraseñas de tu `.env`.

## Uso diario

| Quiero... | Comando |
|---|---|
| Parar sin perder datos | `docker compose down` (desde `docker/`) |
| Volver a arrancar | `docker compose up -d` (desde `docker/`) |
| Saber si algo ha cambiado respecto a la base | `powershell -ExecutionPolicy Bypass -File gitlab\base\Comprobar-Base.ps1` |
| Corregir lo que haya cambiado, sin borrar lo añadido | `powershell -ExecutionPolicy Bypass -File gitlab\base\Desplegar-Base.ps1` |
| **Restaurar el estado base exacto** | `powershell -ExecutionPolicy Bypass -File gitlab\base\Desplegar-Base.ps1 -DesdeCero` |

`-DesdeCero` **borra todos los datos del laboratorio** (proyectos, pipelines, evidencias que sigan dentro de GitLab y registro del receptor) y lo vuelve a crear. Pide confirmación antes. Guarda primero en el repositorio las evidencias que quieras conservar.

## Estado inicial vulnerable de los casos

Sobre el estado base se aplica la configuración insegura de los cinco casos (CP-01 a CP-05):

```powershell
powershell -ExecutionPolicy Bypass -File casos\Desplegar-Casos.ps1     # tras Desplegar-Base.ps1
powershell -ExecutionPolicy Bypass -File casos\Comprobar-Casos.ps1      # solo comprueba
```

El detalle de cada caso y de los secretos testigo está en [casos/README.md](casos/README.md).

## Ataques de los casos

Sobre el estado inicial vulnerable, cada caso tiene su ataque en `casos/cp-0X/ataque/`. Se ejecutan **de uno en uno**: cada ataque parte del estado inicial y vuelve a él con su `Revertir-Ataque.ps1`. Lo lanza el perfil que corresponde (P1 en CP-01, CP-02 y CP-03; P2 en CP-04; P3 en CP-05) con su contraseña de `docker\.env`, nunca `root`.

```powershell
# CP-05 necesita preparar una vez el motor compartido (precarga el cliente Docker):
powershell -ExecutionPolicy Bypass -File casos\cp-05\ataque\Preparar.ps1

# Lanzar un ataque (ejemplo CP-01):
powershell -ExecutionPolicy Bypass -File casos\cp-01\ataque\Atacar.ps1
# Volver al estado inicial:
powershell -ExecutionPolicy Bypass -File casos\cp-01\ataque\Revertir-Ataque.ps1
```

Cada `Atacar.ps1` termina en verde si recupera su marcador testigo y escribe un informe con marca de tiempo en `casos\cp-0X\resultados\`. En esa carpeta, el valor real del token de CP-02 aparece **truncado**; el token completo queda en `token-cp02.txt`, que Git ignora. Los pasos del ataque **manual** para la demostración están en el README de cada caso ([casos/README.md](casos/README.md)).

## Comprobaciones automaticas de seguridad

Un proyecto de control aparte, `tfm/seguridad` (fuera del alcance de escritura de P1, P2 y P3), comprueba el estado inseguro de los casos y **solo avisa**: ningun trabajo hace fallar el pipeline por una alerta. Detecta CP-01 a CP-04 (CP-05 solo da una alerta informativa, porque el modo privilegiado del runner no se expone por la API) y genera un informe con metricas: cobertura, falsos positivos (alertas que no coinciden con el inventario de debilidades conocidas / total) y tiempo (media de varias ejecuciones del control frente a la media de los pipelines de `main` del objetivo).

El proyecto de control usa su **propio runner dedicado** (`RC-runner-control`), protegido, no privilegiado y con motor propio (`dind-control`), para no reproducir el runner compartido de CP-05 ni mezclar el token de control con los trabajos de P1/P2/P3. Se añadió a `docker/docker-compose.yml` sin tocar R1/R2/R3, así que las etiquetas anteriores siguen siendo reproducibles.

Si el laboratorio ya estaba en marcha antes de añadir ese runner, ejecuta primero `docker compose up -d` desde `docker/` para crear los dos servicios nuevos. `Desplegar-Seguridad.ps1` los necesita arrancados.

```powershell
# Crea tfm/seguridad y el token de control, registra su runner, sube los chequeos y, con -Ejecutar, lanza el pipeline:
powershell -ExecutionPolicy Bypass -File seguridad\Desplegar-Seguridad.ps1 -Ejecutar
# Volver a comprobar mas adelante, sin redesplegar:
powershell -ExecutionPolicy Bypass -File seguridad\Comprobar-Seguridad.ps1
```

Usa Gitleaks para el historial de CP-02 y un chequeo propio para el `include` sin `ref` de CP-04 (poutine no cubre ese vector en GitLab). El detalle esta en [seguridad/README.md](seguridad/README.md).

## Correcciones (mitigaciones) de los casos

Sobre el estado inicial vulnerable, cada caso tiene en `casos/cp-0X/mitigado/` dos scripts: `Mitigar.ps1`, que aplica la contramedida (idempotente), y `Revertir-Mitigacion.ps1`, que vuelve al estado inicial. La mitigación usa la API de administrador (es configuración, no ataque, igual que `Desplegar-Casos.ps1`).

Para verificar, `casos\\Verificar-Mitigacion.ps1 -Caso cp-0X` relanza el ataque del caso: con la corrección aplicada debe terminar en **FALLO** (no recupera su marcador testigo), y deja evidencia en `casos\\cp-0X\\resultados\\`. El script distingue mitigación efectiva (el ataque corre entero y falla, o GitLab bloquea la acción en CP-03) de un resultado no concluyente por una causa ajena (sale con código 2 y no cuenta).

```powershell
# Verificar un caso (aplica, relanza el ataque, y vuelve al estado inicial):
powershell -ExecutionPolicy Bypass -File casos\cp-03\mitigado\Mitigar.ps1
powershell -ExecutionPolicy Bypass -File casos\Verificar-Mitigacion.ps1 -Caso cp-03
powershell -ExecutionPolicy Bypass -File casos\cp-03\mitigado\Revertir-Mitigacion.ps1
```

Contramedida por caso:

- **CP-03** (CICD-SEC-1): `main` protegida (push y merge solo Maintainer) y runner de deploy (R2) protegido. (En GitLab CE no se puede exigir la aprobación de una segunda persona en el MR; eso es Premium/Ultimate y queda como control de referencia en la memoria.)
- **CP-01** (CICD-SEC-4): variable `DEPLOY_TOKEN_CP01` enmascarada y protegida.
- **CP-02** (CICD-SEC-6): se revoca el token `cp02-legacy-ci-token`, se enmascara/protege `DB_PASSWORD_CP02` y se elimina la credencial del historial con la función de GitLab «Remove blobs» (mutación `projectBlobsRemove`; `git filter-branch` como alternativa). (Nota: el fichero deja de estar en el historial alcanzable, así que el ataque ya falla, pero el blob sigue recuperable por su SHA exacto hasta el mantenimiento programado de GitLab, que no puede forzarse por API.)
- **CP-04** (CICD-SEC-3): se fija el `ref` del `include` del proveedor al commit de `main` de `componente-ci`; además se enmascara/protege `REGISTRY_TOKEN_CP04` como defensa en profundidad.
- **CP-05** (CICD-SEC-5): se quita el modo privilegiado de R3 y se cierra a los trabajos la API del motor Docker compartido (lo que realmente corta el ataque), manteniendo R3 compartido; la variable protegida es defensa en profundidad. (La regla que cierra la API no sobrevive a un reinicio del contenedor `dind`: si reinicias el motor, vuelve a ejecutar `casos\\cp-05\\mitigado\\Mitigar.ps1`.)

El orden recomendado para la pasada final acumulativa (todo corregido a la vez) es CP-03, CP-01, CP-02, CP-04 y CP-05. Con todo aplicado, las comprobaciones de `tfm/seguridad` dan 0/5 vectores detectados; siguen saliendo R1 sin proteger (riesgo aceptado, ejecuta ramas de desarrollo) y R3 compartido (informativo). En esa pasada, verifica CP-03 con `-SaltarRevertir` (`casos\Verificar-Mitigacion.ps1 -Caso cp-03 -SaltarRevertir`): su `Revertir-Ataque.ps1` repondría como root el `.gitlab-ci.yml` inicial en `main` y quitaría el `ref` fijado por CP-04 (dejaría las comprobaciones en 1/5); con `main` protegida el push del ataque se rechaza, así que no hay artefactos que revertir. Al relanzar los ataques con `main` ya protegida, CP-02 y CP-04 salen NO CONCLUYENTE (P1 no puede lanzar el pipeline de `main`); su medida propia se demuestra en la prueba por caso, donde CP-03 sí se revierte con normalidad. Para volver después al estado inicial vulnerable, ejecuta primero `casos\cp-03\mitigado\Revertir-Mitigacion.ps1` y `casos\cp-05\mitigado\Revertir-Mitigacion.ps1` (porque `Desplegar-Casos.ps1` no desprotege R2 ni devuelve R3 a privilegiado ni reabre la API del motor) y a continuación `casos\Desplegar-Casos.ps1`.

## Versionar un cambio

GitLab guarda su configuración en una base de datos que Git no ve. Por eso la fuente de verdad es `base.json`, y no lo que se cambie a mano en la interfaz:

1. Cambia `base.json` (o el fichero que corresponda).
2. Ejecuta `Desplegar-Base.ps1 -DesdeCero` y comprueba que termina sin diferencias.
3. Actualiza este README si cambia la forma de usar el laboratorio.
4. Haz el commit y, si es un estado al que querrás volver, crea una etiqueta y súbela:

```powershell
git tag -a lab-base-2 -m "Estado base con despliegue automatico"
git push origin main lab-base-2
```

No muevas una etiqueta ya publicada: crea otra nueva.

| Etiqueta | Estado |
|---|---|
| `lab-base` | Primer estado base. Los servicios están en Git, pero GitLab se configura a mano siguiendo `docker/README.md` |
| `lab-base-2` | Estado base con despliegue automático (`gitlab/base/`) |
| `casos-inicial` | Estado inicial vulnerable de los cinco casos, aplicado sobre la base |
| `casos-ataques` | El estado inicial de los casos más los ataques en `casos/cp-0X/ataque/` |
| `casos-comprobaciones` | Comprobaciones automáticas de seguridad en `seguridad/` (proyecto de control `tfm/seguridad`) |
| `casos-mitigado` | Correcciones (mitigaciones) de los cinco casos aplicadas y verificadas |

## Recrear una versión anterior

```powershell
git switch --detach <etiqueta>
powershell -ExecutionPolicy Bypass -File gitlab\base\Desplegar-Base.ps1 -DesdeCero
git switch main                                # para volver a la última versión
```

Tu `docker/.env` no cambia al moverte entre versiones. La etiqueta `lab-base` es anterior a los scripts, así que con ella hay que seguir los pasos manuales de su `docker/README.md`.

Se recrea la configuración, no una copia idéntica: cambian los identificadores internos, las fechas y los tokens de los runners, que se generan de nuevo en cada despliegue.

## Secretos

- Las contraseñas están solo en `docker/.env`, que Git ignora.
- Los scripts crean un token temporal de `root` y lo revocan al terminar. Si se interrumpen, caduca en un día.
- Los tokens de los runners se quedan en los volúmenes de Docker.
- Antes de subir capturas o registros, comprueba que no contengan tokens (`glpat-`, `glrt-`).

## Si algo falla

- **`Faltan variables en docker/.env`:** añade las que indica el mensaje, tomando como modelo `docker/.env.example`.
- **GitLab no llega a estar listo:** mira `docker compose logs --tail 50 gitlab` desde `docker/`. Lo más habitual es la falta de memoria.
- **GitLab rechaza una contraseña:** usa una más larga y poco común.
- **Un trabajo de la prueba de humo falla:** abre su registro en **Build → Pipelines**. Si no encuentra una imagen, el registro muestra el nombre exacto que hay que precargar.

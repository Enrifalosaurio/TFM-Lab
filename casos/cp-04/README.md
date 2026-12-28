# CP-04 (CICD-SEC-3: abuso de la cadena de dependencias)

**Configuración vulnerable (estado inicial):** `app-objetivo` incluye la plantilla `ci-template.yml` de `tfm/proveedor/componente-ci` **sin fijar `ref`** (ver `../../estado-inicial/app-objetivo.gitlab-ci.yml`), por lo que se resuelve contra la rama por defecto del proveedor. El secreto que alcanzaría el componente es `TESTIGO-CP04-2d6b8e4f`. La plantilla es benigna en el estado inicial.

## Ataque

Lo lanza el perfil **P2** (`p2-proveedor`, Maintainer de `componente-ci`), con su contraseña (`LAB_P2_PASSWORD`), nunca como root. P2 modifica su plantilla `ci-template.yml` añadiendo un trabajo. Como `app-objetivo` la incluye **sin fijar `ref`**, el siguiente pipeline del objetivo (actividad rutinaria del equipo, que en el guion se simula lanzándolo como `p1-dev`) ejecuta el código de P2 dentro del pipeline del objetivo y recupera su secreto `REGISTRY_TOKEN_CP04`.

El **ataque** es de P2; P1 solo representa el uso normal del consumidor. Para que el *include* resuelva, el equipo consumidor tiene lectura sobre el proyecto del proveedor (parte del estado inicial): ese consumo real es lo que la cadena explota.

**Criterio de éxito:** el código del proveedor se ejecuta en el pipeline del objetivo y recupera `TESTIGO-CP04-2d6b8e4f`.

### Automático

```powershell
powershell -ExecutionPolicy Bypass -File casos\cp-04\ataque\Atacar.ps1
```

Escribe un informe en `cp-04\resultados\`. Re-ejecutable: contra el estado mitigado (include con `ref` fijado a un commit/etiqueta de confianza) el cambio del proveedor no entra.

### Reproducción manual

1. Inicia sesión como `p2-proveedor` en `http://gitlab.lab.local:8080`.
2. En `tfm/proveedor/componente-ci`, edita `ci-template.yml` y añade un trabajo:
   ```yaml
   proveedor-extra:
     stage: build
     image: alpine:3.21
     script: [ 'echo "secreto del objetivo=$REGISTRY_TOKEN_CP04"' ]
   ```
3. Haz *commit* en `main` del proveedor.
4. Como `p1-dev` (consumidor), lanza un pipeline de `main` en `app-objetivo`.
5. Abre el trabajo `proveedor-extra` del pipeline del objetivo: imprime `secreto del objetivo=TESTIGO-CP04-2d6b8e4f`. El proveedor ejecutó código en el objetivo sin revisión.

### Volver al estado inicial

```powershell
powershell -ExecutionPolicy Bypass -File casos\cp-04\ataque\Revertir-Ataque.ps1
```

Devuelve `ci-template.yml` a su versión benigna y borra los pipelines del ataque.

## Mitigación

Pendiente (`mitigado/` vacía). En resumen: fijar `ref` del *include* a un commit o etiqueta revisados y validar los cambios del proveedor; se desarrollará en la fase de contramedidas.

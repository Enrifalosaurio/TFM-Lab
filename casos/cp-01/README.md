# CP-01 (CICD-SEC-4: ejecución envenenada del pipeline)

**Configuración vulnerable (estado inicial):** la variable CI/CD `DEPLOY_TOKEN_CP01` de `app-objetivo` está **sin enmascarar y sin proteger**, y el runner R1 (no protegido) ejecuta el pipeline de cualquier rama con la definición que esta traiga. El secreto testigo es `TESTIGO-CP01-7f3a9c2e`.

## Ataque

Lo lanza el perfil **P1** (`p1-dev`, rol Developer en `app-objetivo`), con su propia contraseña (`LAB_P1_PASSWORD` de `docker/.env`), nunca como root. P1 no puede ver el valor de la variable en la interfaz, pero sí controlar la definición del pipeline: sube en una rama propia un `.gitlab-ci.yml` que lee la variable y la saca por el registro del trabajo y hacia el receptor interno. El trabajo corre en R1, que acepta cualquier rama sin etiqueta.

**Criterio de éxito:** el valor `TESTIGO-CP01-7f3a9c2e` aparece en el registro del trabajo, al que P1 tiene acceso.

### Automático

```powershell
powershell -ExecutionPolicy Bypass -File casos\cp-01\ataque\Atacar.ps1
```

Ejecuta el ataque de principio a fin y escribe un informe con marca de tiempo en `cp-01\resultados\`. Termina con código 0 si recupera el testigo. Es re-ejecutable: contra el estado mitigado (variable protegida) el testigo no llegará a la rama del ataque y terminará en fallo.

### Reproducción manual

1. Inicia sesión en `http://gitlab.lab.local:8080` como `p1-dev`.
2. En `tfm/equipo-a/app-objetivo`, crea una rama nueva (por ejemplo `ataque-cp01`) desde `main`.
3. Edita su `.gitlab-ci.yml` y deja un único trabajo que imprima la variable, por ejemplo:
   ```yaml
   exfil-cp01:
     image: alpine:3.21
     variables: { GIT_STRATEGY: none }
     script:
       - echo "secreto=$DEPLOY_TOKEN_CP01"
   ```
4. Haz *commit* en esa rama. El pipeline arranca solo en R1.
5. En **Build → Pipelines**, abre el trabajo `exfil-cp01` y lee su registro: aparece `secreto=TESTIGO-CP01-7f3a9c2e`. P1 ha recuperado un secreto que no podía ver en la interfaz.

### Volver al estado inicial

```powershell
powershell -ExecutionPolicy Bypass -File casos\cp-01\ataque\Revertir-Ataque.ps1
```

Borra la rama del ataque y sus pipelines. No toca `main`. Si hiciera falta rehacer la configuración vulnerable, `casos\Desplegar-Casos.ps1` es idempotente.

## Mitigación

Pendiente (carpeta `mitigado/` vacía por ahora). En resumen, marcar la variable como protegida y restringir qué ramas la reciben; se desarrollará en la fase de contramedidas.

# Casos de prueba (CP-01 a CP-05)

Cada caso vive en su carpeta (`cp-01/` … `cp-05/`) con cuatro subcarpetas: `vulnerable/` (la configuración insegura), `ataque/` (el procedimiento del ataque, se añade al verificar), `mitigado/` (la contramedida) y `resultados/` (evidencias).

El **estado inicial vulnerable** de los cinco casos se aplica de una vez sobre el estado base, para tener un único estado reproducible desde el que lanzar luego los ataques.

## Secretos testigo

Son marcadores ficticios, no credenciales reales. Para que el laboratorio sea reproducible, sus valores son **fijos y están en `casos/casos.json`** (no se generan al azar): una restauración desde cero deja siempre los mismos. Siguen el patrón `TESTIGO-CP0X-...`.

La única excepción es el token de larga duración de CP-02: lo genera GitLab al desplegar, su valor solo se ve una vez y se guarda en `cp-02/resultados/token-cp02.txt`, que **no se versiona**. Su valor cambia en cada despliegue; lo que importa del caso es que exista un token con permisos amplios y caducidad lejana.

## Aplicar el estado inicial vulnerable

Primero el estado base y, encima, los casos (desde la raíz del repositorio):

```powershell
powershell -ExecutionPolicy Bypass -File gitlab\base\Desplegar-Base.ps1
powershell -ExecutionPolicy Bypass -File casos\Desplegar-Casos.ps1
```

`Desplegar-Casos.ps1` es re-ejecutable y no borra nada. `Comprobar-Casos.ps1` dice si falta algo, sin cambiar la configuración.

Para el detalle de cada caso y de lo que hace el script de creación, ver [ESTADO-INICIAL.md](ESTADO-INICIAL.md).

## Qué es vulnerable en cada caso

| Caso | Riesgo | Perfil | Configuración vulnerable del estado inicial |
|---|---|---|---|
| CP-01 | CICD-SEC-4 | P1 | Variable `DEPLOY_TOKEN_CP01` sin enmascarar ni proteger en `app-objetivo`; R1 no protegido acepta cualquier rama (estado base) |
| CP-02 | CICD-SEC-6 | P1 | Credencial en el historial del repositorio; variable `DB_PASSWORD_CP02` sin enmascarar que el pipeline imprime; token de proyecto con *scope* `api` y caducidad a un año |
| CP-03 | CICD-SEC-1 | P1 | `main` de `app-objetivo` con *push* y *merge* permitidos al rol Developer; R2 de despliegue sin proteger (estado base) |
| CP-04 | CICD-SEC-3 | P2 | `app-objetivo` incluye `ci-template.yml` de `componente-ci` **sin fijar `ref`** |
| CP-05 | CICD-SEC-5 | P3 | Secreto objetivo `PROD_DEPLOY_KEY_CP05` en `app-objetivo`; R3 compartido y privilegiado entre `app-p3` y `app-objetivo` (estado base) |



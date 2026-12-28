# CP-02 (CICD-SEC-6: higiene deficiente de credenciales)

**Configuración vulnerable (estado inicial):** tres defectos de higiene de credenciales en `app-objetivo`: (1) un secreto en el **historial** del repositorio (`legacy/deploy.sh`, borrado del árbol pero no del historial, marcador `TESTIGO-CP02-HIST-4b8e1d6a`); (2) la variable `DB_PASSWORD_CP02` **sin enmascarar**, que el pipeline del estado inicial imprime en el registro (`TESTIGO-CP02-LOG-9c2f5a71`); y (3) un **token de proyecto** (`cp02-legacy-ci-token`) con *scope* `api` y caducidad a un año. El valor del token se guarda en `resultados/token-cp02.txt` (no se versiona).

## Ataque

Lo lanza el perfil **P1** (`p1-dev`, Developer en `app-objetivo`), con su contraseña (`LAB_P1_PASSWORD`), nunca como root. Demuestra los tres defectos de higiene:

- **Historial:** P1 lee el historial del repositorio y recupera `TESTIGO-CP02-HIST-4b8e1d6a` del `legacy/deploy.sh` ya borrado del árbol.
- **Registro:** P1 lanza el pipeline y lee el valor sin enmascarar `TESTIGO-CP02-LOG-9c2f5a71` en el log del trabajo.
- **Token:** reutiliza el token de larga duración filtrado (el que queda en `resultados/token-cp02.txt`, simulando la fuga) y comprueba que autentica contra la API con *scope* `api`.

**Criterio de éxito:** se recuperan los tres. En la evidencia el token va **truncado**, nunca entero.

### Automático

```powershell
powershell -ExecutionPolicy Bypass -File casos\cp-02\ataque\Atacar.ps1
```

Escribe un informe con marca de tiempo en `cp-02\resultados\`. Re-ejecutable: contra el estado mitigado (secreto fuera del historial, variable enmascarada, token revocado) las tres partes fallan.

### Reproducción manual

1. Inicia sesión en `http://gitlab.lab.local:8080` como `p1-dev`.
2. **Historial:** en `app-objetivo`, **Code → Repository → Commits**, abre el commit «CP-02 semilla…» y mira el `legacy/deploy.sh` que añade: contiene `TESTIGO-CP02-HIST-4b8e1d6a`.
3. **Registro:** en **Build → Pipelines**, lanza un pipeline de `main`, abre el trabajo `build` y lee su registro: aparece `db=TESTIGO-CP02-LOG-9c2f5a71`.
4. **Token:** con el valor de `resultados/token-cp02.txt`, llama a la API, por ejemplo `curl --header "PRIVATE-TOKEN: <token>" http://gitlab.lab.local:8080/api/v4/personal_access_tokens/self`: responde con *scope* `api` activo.

### Volver al estado inicial

```powershell
powershell -ExecutionPolicy Bypass -File casos\cp-02\ataque\Revertir-Ataque.ps1
```

CP-02 no cambia la estructura (solo lee y lanza un pipeline normal); la reversión borra esos pipelines de la API.

## Mitigación

Pendiente (`mitigado/` vacía). En resumen: sacar el secreto del historial, enmascarar/proteger la variable y revocar el token de larga duración; se desarrollará en la fase de contramedidas.

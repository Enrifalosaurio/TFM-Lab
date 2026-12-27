# CP-02 (CICD-SEC-6: higiene deficiente de credenciales)

**Configuración vulnerable (estado inicial):** tres defectos de higiene de credenciales en `app-objetivo`: (1) un secreto en el **historial** del repositorio (`legacy/deploy.sh`, borrado del árbol pero no del historial, marcador `TESTIGO-CP02-HIST-4b8e1d6a`); (2) la variable `DB_PASSWORD_CP02` **sin enmascarar**, que el pipeline del estado inicial imprime en el registro (`TESTIGO-CP02-LOG-9c2f5a71`); y (3) un **token de proyecto** (`cp02-legacy-ci-token`) con *scope* `api` y caducidad a un año. El valor del token se guarda en `resultados/token-cp02.txt` (no se versiona).

**El ataque se añade después**, en `ataque/`, al verificar el caso. El estado inicial solo deja la configuración vulnerable, sin explotarla.

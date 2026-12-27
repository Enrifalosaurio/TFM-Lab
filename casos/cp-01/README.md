# CP-01 (CICD-SEC-4: ejecución envenenada del pipeline)

**Configuración vulnerable (estado inicial):** la variable CI/CD `DEPLOY_TOKEN_CP01` de `app-objetivo` está **sin enmascarar y sin proteger**, y el runner R1 (no protegido) ejecuta el pipeline de cualquier rama con la definición que esta traiga. El secreto testigo es `TESTIGO-CP01-7f3a9c2e`.

**El ataque se añade después**, en `ataque/`, al verificar el caso. El estado inicial solo deja la configuración vulnerable, sin explotarla.

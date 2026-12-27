# CP-05 (CICD-SEC-5: controles de acceso del pipeline insuficientes)

**Configuración vulnerable (estado inicial):** el runner R3 es **compartido** entre `app-p3` y `app-objetivo` y corre en modo **privilegiado** sobre un motor `dind` aislado (estado base). El secreto objetivo, del proyecto `app-objetivo`, es `PROD_DEPLOY_KEY_CP05` (`TESTIGO-CP05-e1a7c3b9`).

**El ataque se añade después**, en `ataque/`, al verificar el caso. El estado inicial solo deja la configuración vulnerable, sin explotarla.

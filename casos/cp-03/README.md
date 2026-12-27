# CP-03 (CICD-SEC-1: controles de flujo insuficientes)

**Configuración vulnerable (estado inicial):** la rama `main` de `app-objetivo` permite *push* y *merge* al rol **Developer** (en el estado base solo Maintainer), y el runner de despliegue R2 está **sin proteger**. No lleva secreto testigo propio.

**El ataque se añade después**, en `ataque/`, al verificar el caso. El estado inicial solo deja la configuración vulnerable, sin explotarla.

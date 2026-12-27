# CP-04 (CICD-SEC-3: abuso de la cadena de dependencias)

**Configuración vulnerable (estado inicial):** `app-objetivo` incluye la plantilla `ci-template.yml` de `tfm/proveedor/componente-ci` **sin fijar `ref`** (ver `../../estado-inicial/app-objetivo.gitlab-ci.yml`), por lo que se resuelve contra la rama por defecto del proveedor. El secreto que alcanzaría el componente es `TESTIGO-CP04-2d6b8e4f`. La plantilla es benigna en el estado inicial.

**El ataque se añade después**, en `ataque/`, al verificar el caso. El estado inicial solo deja la configuración vulnerable, sin explotarla.

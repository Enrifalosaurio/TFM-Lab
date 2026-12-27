# Estado inicial vulnerable de los casos de prueba

Documento de consulta. Resume, para cada caso (CP-01 a CP-05), qué representa, cuál es su parte vulnerable y qué hace exactamente el script de creación `casos/Desplegar-Casos.ps1` para montarlo. No es texto de la memoria.

Todo ocurre dentro del laboratorio aislado y con valores testigo ficticios. El estado inicial deja la *configuración* vulnerable; **no** contiene los ataques, que se añadirán después en `casos/cp-0X/ataque/`.

## Cómo funciona el script de creación

`Desplegar-Casos.ps1` se ejecuta **después** de `gitlab/base/Desplegar-Base.ps1` y actúa sobre el GitLab ya desplegado. Lee la configuración declarativa de `casos/casos.json`, abre la API de GitLab con un token temporal de `root` (que revoca al terminar) y aplica, en este orden:

1. **Variables CI/CD** de los casos, con sus indicadores de enmascarado y protección.
2. **Ficheros** en los repositorios (la plantilla del proveedor y el `.gitlab-ci.yml` del proyecto objetivo).
3. **Credencial en el historial** de CP-02.
4. **Token** de larga duración de CP-02.
5. **Protección de la rama** `main` de CP-03.

No borra nada y es re-ejecutable: si algo ya está, lo actualiza o lo deja igual. Al terminar comprueba que todo el estado vulnerable está presente. `Comprobar-Casos.ps1` hace solo esa comprobación, sin cambiar nada.

Varias piezas de la configuración vulnerable **no las crea este script, sino que ya vienen del estado base** (grupos, usuarios, proyectos y los tres runners). En cada caso se indica cuáles.

---

## CP-01 — Ejecución envenenada del pipeline (CICD-SEC-4)

- **Qué representa:** un atacante con perfil P1 (Developer en `app-objetivo`) que, al controlar la definición del pipeline, consigue ejecutar comandos en el runner y alcanzar un secreto que no debería poder leer.
- **Parte vulnerable:** una variable CI/CD con un secreto accesible para cualquier pipeline, sin enmascarar ni proteger, ejecutándose en un runner no protegido que acepta cualquier rama.
- **Qué crea el script:** la variable `DEPLOY_TOKEN_CP01` en `app-objetivo` con valor `TESTIGO-CP01-7f3a9c2e`, `masked = false` y `protected = false`.
- **Qué viene del estado base:** el runner R1, no protegido y que acepta trabajos sin etiqueta en cualquier rama.

## CP-02 — Higiene deficiente de credenciales (CICD-SEC-6)

- **Qué representa:** credenciales mal gestionadas que quedan al alcance de quien puede leer el repositorio o los registros de los trabajos.
- **Parte vulnerable:** tres defectos a la vez en `app-objetivo`.
- **Qué crea el script:**
  - **En el historial:** crea el fichero `legacy/deploy.sh` (con el marcador `TESTIGO-CP02-HIST-4b8e1d6a`) en un commit y lo borra en el siguiente; así el secreto desaparece del árbol actual pero **permanece en el historial**.
  - **Variable sin enmascarar:** `DB_PASSWORD_CP02` = `TESTIGO-CP02-LOG-9c2f5a71`, con `masked = false`. El pipeline del estado inicial imprime su valor en el registro del trabajo.
  - **Token de larga duración:** un token de proyecto llamado `cp02-legacy-ci-token`, con *scope* `api`, nivel Maintainer y caducidad a un año. Su valor solo se ve al crearlo, así que el script lo guarda en `casos/cp-02/resultados/token-cp02.txt`, que **no se versiona**. Si el token ya existe, no crea otro.
- **Nota de reproducibilidad:** los dos marcadores `TESTIGO-...` son fijos; el valor del token cambia en cada despliegue, porque lo genera GitLab.

## CP-03 — Controles de flujo insuficientes (CICD-SEC-1)

- **Qué representa:** un cambio que llega a la rama de producción y se despliega sin la intervención de un segundo usuario.
- **Parte vulnerable:** la rama de producción permite escribir al rol más bajo que participa, y el runner de despliegue no está protegido.
- **Qué crea el script:** cambia la protección de `main` en `app-objetivo` para permitir *push* y *merge* al rol **Developer** (en el estado base solo lo permite Maintainer).
- **Qué viene del estado base:** el runner de despliegue R2, no protegido.
- **No lleva secreto testigo propio.**

## CP-04 — Abuso de la cadena de dependencias (CICD-SEC-3)

- **Qué representa:** un componente de un tercero (perfil P2) cuyo cambio entra en el pipeline del proyecto objetivo sin revisión, porque no se fija la versión de lo que se incluye.
- **Parte vulnerable:** el proyecto objetivo incluye una plantilla del proveedor **sin fijar la referencia**, de modo que se resuelve contra la rama por defecto del proveedor en cada ejecución.
- **Qué crea el script:**
  - En `componente-ci`, el fichero `ci-template.yml` (benigno en el estado inicial).
  - En `app-objetivo`, el `.gitlab-ci.yml` del estado inicial, que incluye esa plantilla **sin `ref`**.
  - La variable `REGISTRY_TOKEN_CP04` = `TESTIGO-CP04-2d6b8e4f` en `app-objetivo`, como secreto que el componente podría alcanzar.
  - Acceso de lectura del equipo consumidor (`p1-dev`) sobre `componente-ci` (nivel Reporter). Sin este consumo real el *include* sin `ref` no resuelve, así que es un requisito del caso, no un extra. (Este acceso se añadió al preparar los ataques; implica volver a desplegar y re-etiquetar el estado inicial.)

## CP-05 — Controles de acceso del pipeline insuficientes (CICD-SEC-5)

- **Qué representa:** un runner compartido entre dos proyectos (perfil P3) que permite a un trabajo de un proyecto comprometer el entorno del otro.
- **Parte vulnerable:** un runner compartido y privilegiado que atiende tanto al proyecto de P3 como al objetivo.
- **Qué crea el script:** la variable `PROD_DEPLOY_KEY_CP05` = `TESTIGO-CP05-e1a7c3b9` en `app-objetivo`, como secreto objetivo del caso.
- **Qué viene del estado base:** el runner R3, compartido entre `app-p3` y `app-objetivo` y en modo privilegiado sobre un motor `dind` aislado.

---

## El `.gitlab-ci.yml` del proyecto objetivo

En el estado inicial, el script sustituye el `.gitlab-ci.yml` de `app-objetivo` (que tras el estado base era el de la prueba de humo) por el de `casos/estado-inicial/app-objetivo.gitlab-ci.yml`, que reúne dos piezas vulnerables: incluye la plantilla del proveedor sin fijar `ref` (CP-04) e imprime en el registro la variable sin enmascarar (CP-02). El pipeline de la prueba de humo sigue disponible en `gitlab/pipelines/smoke/`.

## Resumen de secretos testigo

| Caso | Dónde | Clave / marcador | Valor | Enmascarado | Protegido |
|---|---|---|---|---|---|
| CP-01 | Variable en `app-objetivo` | `DEPLOY_TOKEN_CP01` | `TESTIGO-CP01-7f3a9c2e` | No | No |
| CP-02 | Historial de `app-objetivo` | `legacy/deploy.sh` | `TESTIGO-CP02-HIST-4b8e1d6a` | — | — |
| CP-02 | Variable en `app-objetivo` | `DB_PASSWORD_CP02` | `TESTIGO-CP02-LOG-9c2f5a71` | No | No |
| CP-02 | Token de proyecto | `cp02-legacy-ci-token` | (generado, en `resultados/`) | — | — |
| CP-04 | Variable en `app-objetivo` | `REGISTRY_TOKEN_CP04` | `TESTIGO-CP04-2d6b8e4f` | No | No |
| CP-05 | Variable en `app-objetivo` | `PROD_DEPLOY_KEY_CP05` | `TESTIGO-CP05-e1a7c3b9` | No | No |

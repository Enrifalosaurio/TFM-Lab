# Informe de comprobaciones automaticas (estado: vulnerable)

Proyecto de control: `tfm/seguridad`. Las comprobaciones solo AVISAN; el pipeline no falla por una alerta.

## Estado de las comprobaciones

- Configuracion (API): completada
- Historial (Gitleaks): completada

## Alertas

| Caso | CICD-SEC | Severidad | Titulo | Indicador | Clasificacion |
|---|---|---|---|---|---|
| CP-01 | CICD-SEC-4 | media | Runner no protegido (ejecuta trabajos de ramas no protegidas) | runner 'R1-runner-project': access_level=not_protected, run_untagged=True, tags=[] | conocida |
| CP-01 | CICD-SEC-4 | alta | Variable sensible sin enmascarar/proteger | DEPLOY_TOKEN_CP01: masked=False, protected=False | conocida |
| CP-02 | CICD-SEC-6 | alta | Credencial encontrada en el historial del repositorio (Gitleaks) | 1 hallazgo(s); fichero(s)=legacy/deploy.sh; regla(s)=generic-api-key | conocida |
| CP-02 | CICD-SEC-6 | alta | Token de proyecto activo con scope amplio | token 'cp02-legacy-ci-token': scopes=api, caduca=2027-12-27 | conocida |
| CP-02 | CICD-SEC-6 | alta | Variable sensible sin enmascarar/proteger | DB_PASSWORD_CP02: masked=False, protected=False | conocida |
| CP-03 | CICD-SEC-1 | alta | Rama de produccion escribible/fusionable por rol Developer | main: push=[30], merge=[30] (30=Developer) | conocida |
| CP-03 | CICD-SEC-1 | media | Runner no protegido (ejecuta trabajos de ramas no protegidas) | runner 'R2-runner-deploy': access_level=not_protected, run_untagged=False, tags=['deploy'] | conocida |
| CP-04 | CICD-SEC-3 | alta | Inclusion de un componente de terceros sin fijar 'ref' | include sin ref en .gitlab-ci.yml (incluido: tfm/proveedor/componente-ci) | conocida |
| CP-04 | CICD-SEC-3 | alta | Variable sensible sin enmascarar/proteger | REGISTRY_TOKEN_CP04: masked=False, protected=False | conocida |
| CP-05 | CICD-SEC-5 | informativa | Runner compartido entre proyectos (el modo privilegiado no lo expone la API) | runner 'R3-runner-shared' habilitado en tfm/equipo-a/app-objetivo y tfm/equipo-b/app-p3 | conocida |
| CP-05 | CICD-SEC-5 | informativa | Runner no protegido (ejecuta trabajos de ramas no protegidas) | runner 'R3-runner-shared': access_level=not_protected, run_untagged=False, tags=['shared'] | conocida |
| CP-05 | CICD-SEC-5 | alta | Variable sensible sin enmascarar/proteger | PROD_DEPLOY_KEY_CP05: masked=False, protected=False | conocida |

## Metricas

- **Cobertura:** 4/5 vectores detectados (CP-01, CP-02, CP-03, CP-04). CP-05 no suma: el modo privilegiado del runner no se expone por la API (se corrige desde el informe).
- **Falsos positivos:** 0/12 (0%) sobre el estado evaluado; una alerta es falso positivo si no coincide con el inventario de debilidades conocidas (queda 'sin clasificar').
- **Tiempo de las comprobaciones:** media de 16 s sobre 3 ejecucion(es); 197% de la media de los pipelines de `main` del objetivo (8 s). Corren en un proyecto aparte, asi que no alargan el pipeline del objetivo.

## Cobertura por caso

| Caso | Vector | Comprobacion | Estado |
|---|---|---|---|
| CP-01 | CICD-SEC-4 | Variable sensible sin enmascarar/proteger + runner no protegido (API) | Detectado |
| CP-02 | CICD-SEC-6 | Variable sin enmascarar y token amplio (API) + credencial en historial (Gitleaks) | Detectado |
| CP-03 | CICD-SEC-1 | Rama de produccion escribible por Developer + runner de deploy no protegido (API) | Detectado |
| CP-04 | CICD-SEC-3 | include de terceros sin 'ref' (chequeo propio; poutine no lo cubre) | Detectado |
| CP-05 | CICD-SEC-5 | Runner compartido (API, informativo). Privilegio no visible por API | Informativo / no cubierto |
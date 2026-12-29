# Verificacion de la mitigacion de cp-01

- Fecha: 2026-12-29 16:13:12 +01:00
- Comprobacion: se vuelve a ejecutar el mismo ataque sobre el estado ya mitigado.
- Criterio: el ataque debe FALLAR sin recuperar el marcador TESTIGO-*.

## Veredicto: EFECTIVA (fallo controlado: el ataque corrio y el testigo no aparecio)
- Codigo de salida del ataque: 1.
- Evidencia nueva del ataque: evidencia-cp-01-20261229-161312.md.
- Veredicto de esa evidencia: FALLO/PARCIAL.
- Bloqueo de plataforma reconocido: no.

Nota: 'NO CONCLUYENTE' significa que la verificacion no es valida (p. ej. GitLab caido
o falta una credencial); hay que corregir el entorno y repetir, no es un fallo de la mitigacion.

## Salida del ataque
```
== CP-01: autenticando como P1
== Subiendo pipeline envenenado en la rama 'ataque-cp01'
== Esperando al pipeline
== Evidencia: D:\Master\TFM\lab\casos\cp-01\resultados\evidencia-cp-01-20261229-161312.md
CP-01 FALLO: el secreto no aparece (pipeline success).
```

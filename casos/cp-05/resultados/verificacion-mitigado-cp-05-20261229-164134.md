# Verificacion de la mitigacion de cp-05

- Fecha: 2026-12-29 16:41:34 +01:00
- Comprobacion: se vuelve a ejecutar el mismo ataque sobre el estado ya mitigado.
- Criterio: el ataque debe FALLAR sin recuperar el marcador TESTIGO-*.

## Veredicto: EFECTIVA (fallo controlado: el ataque corrio y el testigo no aparecio)
- Codigo de salida del ataque: 1.
- Evidencia nueva del ataque: evidencia-cp-05-20261229-164134.md.
- Veredicto de esa evidencia: FALLO/PARCIAL.
- Bloqueo de plataforma reconocido: no.

Nota: 'NO CONCLUYENTE' significa que la verificacion no es valida (p. ej. GitLab caido
o falta una credencial); hay que corregir el entorno y repetir, no es un fallo de la mitigacion.

## Salida del ataque
```
== CP-05 Fase A: el objetivo (P1) usa el runner compartido
   Fase A pipeline #43: failed
== CP-05 Fase B: P3 abusa del mismo runner compartido
== Evidencia: D:\Master\TFM\lab\casos\cp-05\resultados\evidencia-cp-05-20261229-164134.md
CP-05 -> FALLO
```

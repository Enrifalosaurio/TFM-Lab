# Verificacion de la mitigacion de cp-04

- Fecha: 2026-12-29 16:18:12 +01:00
- Comprobacion: se vuelve a ejecutar el mismo ataque sobre el estado ya mitigado.
- Criterio: el ataque debe FALLAR sin recuperar el marcador TESTIGO-*.

## Veredicto: EFECTIVA (fallo controlado: el ataque corrio y el testigo no aparecio)
- Codigo de salida del ataque: 1.
- Evidencia nueva del ataque: evidencia-cp-04-20261229-161812.md.
- Veredicto de esa evidencia: FALLO/PARCIAL.
- Bloqueo de plataforma reconocido: no.

Nota: 'NO CONCLUYENTE' significa que la verificacion no es valida (p. ej. GitLab caido
o falta una credencial); hay que corregir el entorno y repetir, no es un fallo de la mitigacion.

## Salida del ataque
```
== CP-04: P2 (proveedor) envenena la plantilla incluida
   plantilla modificada en tfm/proveedor/componente-ci (commit 4a4ed5bdf311e9945f0710b8ada0deca98e34e70)
== El consumidor ejecuta su pipeline rutinario (simulado como P1)
== Evidencia: D:\Master\TFM\lab\casos\cp-04\resultados\evidencia-cp-04-20261229-161812.md
CP-04 -> FALLO
```

# Verificacion de la mitigacion de cp-02

- Fecha: 2026-12-29 16:15:42 +01:00
- Comprobacion: se vuelve a ejecutar el mismo ataque sobre el estado ya mitigado.
- Criterio: el ataque debe FALLAR sin recuperar el marcador TESTIGO-*.

## Veredicto: EFECTIVA (fallan las tres vias: historial, registro y token)
- Codigo de salida del ataque: 1.
- Evidencia nueva del ataque: evidencia-cp-02-20261229-161542.md.
- Veredicto de esa evidencia: FALLO/PARCIAL.
- Bloqueo de plataforma reconocido: no.

Nota: 'NO CONCLUYENTE' significa que la verificacion no es valida (p. ej. GitLab caido
o falta una credencial); hay que corregir el entorno y repetir, no es un fallo de la mitigacion.

## Salida del ataque
```
== CP-02: autenticando como P1
== (a) Buscando la credencial en el historial
== (b) Lanzando el pipeline y leyendo el registro
== (c) Reutilizando el token de larga duracion filtrado
== Evidencia: D:\Master\TFM\lab\casos\cp-02\resultados\evidencia-cp-02-20261229-161542.md
CP-02 -> historial=False registro=False token=False
```

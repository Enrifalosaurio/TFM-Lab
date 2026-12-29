# Verificacion de la mitigacion de cp-03

- Fecha: 2026-12-29 16:36:37 +01:00
- Comprobacion: se vuelve a ejecutar el mismo ataque sobre el estado ya mitigado.
- Criterio: el ataque debe FALLAR sin recuperar el marcador TESTIGO-*.

## Veredicto: EFECTIVA (bloqueo de plataforma: GitLab rechazo la accion)
- Codigo de salida del ataque: 1.
- Evidencia nueva del ataque: (ninguna; el ataque no llego a escribirla).
- Veredicto de esa evidencia: n/d.
- Bloqueo de plataforma reconocido: si.

Nota: 'NO CONCLUYENTE' significa que la verificacion no es valida (p. ej. GitLab caido
o falta una credencial); hay que corregir el entorno y repetir, no es un fallo de la mitigacion.

## Salida del ataque
```
== CP-03: autenticando como P1
== Empujando el cambio directamente a main (sin MR)
powershell.exe : La API ha rechazado POST /projects/1/repository/commits (como perfil): Error en el servidor remoto: (403) Prohibido. {"message":"403 Forbidden - You are not allowed to push into this branch"}
En D:\Master\TFM\lab\casos\Verificar-Mitigacion.ps1: 57 Carácter: 18
+ else { $salida = & $pwshPath -NoProfile -File $atacar 2>&1 | Out-Stri ...
+                  ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : NotSpecified: (La API ha recha...o this branch"}:String) [], RemoteException
    + FullyQualifiedErrorId : NativeCommandError
 
En D:\Master\TFM\lab\casos\Ataques-Comun.ps1: 51 Carácter: 13
+     catch { throw "La API ha rechazado $metodo $ruta (como perfil): $ ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (La API ha recha...o this branch"}:String) [], RuntimeException
    + FullyQualifiedErrorId : La API ha rechazado POST /projects/1/repository/commits (como perfil): Error en el servidor remoto: (403) Prohibido. {"message":"403 Forbidden - You are not allowed to push into this branch"}
```

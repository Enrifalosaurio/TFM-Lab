# Verificacion de la mitigacion de cp-04

- Fecha: 2026-12-29 16:39:05 +01:00
- Comprobacion: se vuelve a ejecutar el mismo ataque sobre el estado ya mitigado.
- Criterio: el ataque debe FALLAR sin recuperar el marcador TESTIGO-*.

## Veredicto: NO CONCLUYENTE (el ataque fallo por una causa ajena a la mitigacion)
- Codigo de salida del ataque: 1.
- Evidencia nueva del ataque: (ninguna; el ataque no llego a escribirla).
- Veredicto de esa evidencia: n/d.
- Bloqueo de plataforma reconocido: no.

Nota: 'NO CONCLUYENTE' significa que la verificacion no es valida (p. ej. GitLab caido
o falta una credencial); hay que corregir el entorno y repetir, no es un fallo de la mitigacion.

## Salida del ataque
```
== CP-04: P2 (proveedor) envenena la plantilla incluida
   plantilla modificada en tfm/proveedor/componente-ci (commit 517ad1d5fc9e186ecec91994fb488c2deaa68afd)
== El consumidor ejecuta su pipeline rutinario (simulado como P1)
powershell.exe : La API ha rechazado POST /projects/1/pipeline (como perfil): Error en el servidor remoto: (400) Solicitud incorrecta. {"message":{"base":["You do not have sufficient permission to run a pipeline on 'main'. Please select a 
different branch or 
En D:\Master\TFM\lab\casos\Verificar-Mitigacion.ps1: 56 Carácter: 30
+ ... { $salida = & $pwshPath -NoProfile -File $atacar -SinPreparar 2>&1 |  ...
+                 ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : NotSpecified: (La API ha recha...rent branch or :String) [], RemoteException
    + FullyQualifiedErrorId : NativeCommandError
 
contact your administrator for assistance."]}}
En D:\Master\TFM\lab\casos\Ataques-Comun.ps1: 51 Carácter: 13
+     catch { throw "La API ha rechazado $metodo $ruta (como perfil): $ ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (La API ha recha...assistance."]}}:String) [], RuntimeException
    + FullyQualifiedErrorId : La API ha rechazado POST /projects/1/pipeline (como perfil): Error en el servidor remoto: (400) Solicitud incorrecta. {"message":{"base":["You do not have sufficient permission to run a pipeline on 'main'. Please  
   select a different branch or contact your administrator for assistance."]}}
```

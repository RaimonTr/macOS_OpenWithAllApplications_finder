# OpenWithAllApplications — Documentación técnica

[README](README.md) · [English](TECHNICAL.en.md)

## 1. Diseño y alcance

El objetivo es cambiar el filtro del diálogo Open With → Other… de Finder de Recommended Applications a All Applications, sin abrir el archivo ni alterar asociaciones. Durante la investigación del prototipo no se encontró una preferencia persistente que resolviera el problema. Esto no demuestra que tal preferencia no exista. Se eligió una solución mediante accesibilidad, evitando modificar componentes privados de LaunchServices.

El código Swift importa AppKit, ApplicationServices y Foundation. No implementa comunicaciones de red, lectura del contenido de archivos seleccionados ni cambios de preferencias. La compilación utiliza las herramientas de Apple:

```sh
swiftc -O -framework AppKit -framework ApplicationServices OpenWithAllApplications.swift -o OpenWithAllApplications
```

Este comando manual puede sobrescribir el binario de salida; el instalador normal compila en un directorio nuevo. No es necesario instalar manualmente el prototipo.

## 2. Arquitectura y detección

1. `AXIsProcessTrusted()` comprueba el permiso de accesibilidad. Si falta, registra el error y termina con código 0, evitando un ciclo de reinicios por fallo.
2. `Monitor` localiza Finder por `com.apple.finder`, registra `AXWindowCreated` mediante `AXObserver` y añade su fuente al run loop principal.
3. Las notificaciones de lanzamiento y terminación de NSWorkspace permiten reconectar el observador cuando Finder cambia de PID.
4. Cada evento cancela el temporizador pendiente y programa una búsqueda a los 0,8 segundos. Si no encuentra el diálogo, reintenta hasta dos veces más, a intervalos de 0,4 segundos. No hay sondeo periódico permanente.
5. `matchingPopup()` exige Finder en primer plano y una única instancia de `com.apple.appkit.xpc.openAndSavePanelService` cuyo nombre localizado sea `Open and Save Panel Service (Finder)`. Comprueba `AXTitle = Finder` y obtiene `AXFocusedWindow`.
6. Recorre el árbol AX hasta profundidad 8, sin descender por AXTable, AXOutline, AXRow o AXBrowser. Exige texto estático con prefijo `Choose an application to open`, texto `Enable:`, casilla `Always Open With` y un único AXPopUpButton con valor `Recommended Applications`.
7. `changeSelection()` verifica el foco, realiza AXPress en el desplegable y busca un único AXMenuItem titulado `All Applications`, hasta diez intentos separados por 0,2 segundos. Comprueba el foco en cada intento. Pulsa esa opción y, tras 0,5 segundos, lee el valor final y registra éxito o error.

No utiliza coordenadas. Las esperas dentro de changeSelection bloquean temporalmente el hilo principal. Si cambia el foco o no aparece la opción, el menú puede quedar abierto; el usuario puede cerrarlo. Si Finder no emite el evento esperado o la ventana aparece demasiado tarde, la detección puede fallar. Los textos y estructura AX no son un contrato estable de compatibilidad entre versiones de macOS.

## 3. Instalación pública y LaunchAgent

Etiqueta: `io.github.raimontr.openwithallapplications`. Dominio: `gui/UID` del usuario actual. El PLIST contiene un único ProgramArguments (la ruta absoluta del ejecutable), RunAtLoad=true, KeepAlive con SuccessfulExit=false y ThrottleInterval=30 segundos. Las rutas de salida estándar y errores se adaptan al usuario. Un fallo de salida puede provocar un nuevo arranque; una salida normal no activa ese criterio de reinicio.

| Elemento | Ruta relativa al directorio personal |
| --- | --- |
| Ejecutable (modo 700) | `Library/Application Support/OpenWithAllApplications/OpenWithAllApplications` |
| PLIST (modo 600) | `Library/LaunchAgents/io.github.raimontr.openwithallapplications.plist` |
| Actividad | `Library/Logs/OpenWithAllApplications.log` |
| Errores | `Library/Logs/OpenWithAllApplications.error.log` |
| Auditoría y recuperación | `Downloads/OpenWithAllApplications-install.*` |

El prototipo utilizó un identificador fijo específico de la cuenta de desarrollo, representado aquí mediante el esquema `local.${USER}.openwith-all-applications`. El instalador comprueba dos etiquetas históricas concretas (la del prototipo original y `local.openwith-all-applications`); no busca dinámicamente todas las variantes del esquema. Ninguna es la etiqueta pública `io.github.raimontr.openwithallapplications`. Si existe un prototipo, conserva una copia, detén y deshabilita su servicio, revoca su autorización cuando corresponda y aparta sus archivos específicos antes de instalar. No ejecutes ambas versiones a la vez. No copies PLIST con rutas absolutas de otra cuenta.

## 4. Instalador

El instalador usa Bash del sistema (3.2), PATH restringido, umask 077 y `set -euo pipefail`. Rechaza root y comprueba macOS, herramientas de desarrollo, idioma principal inglés, dominio gráfico, rutas, conflictos y estado de deshabilitación. Rechaza enlaces simbólicos en los archivos fuente y plantilla, verifica rutas de instalación y registros y solicita confirmación.

| Comando | Comportamiento |
| --- | --- |
| `/bin/bash ./install.sh --help` | Ayuda |
| `/bin/bash ./install.sh --check` | Preflight de lectura; falla si la instalación está bloqueada |
| `/bin/bash ./install.sh --status` | Estado de archivos y servicios; no certifica funcionamiento |
| `/bin/bash ./install.sh` | Instalación limpia interactiva |
| `/bin/bash ./install.sh --repair STAGING_DIRECTORY` | Recuperación desde staging compatible, sin reemplazar archivos existentes |

Códigos de salida documentados: 0 éxito, 1 bloqueo/error, 2 servicio registrado pero no ejecutándose (instalación o reparación), 3 dominio gráfico inaccesible en --status. Algunos fallos de comandos externos pueden propagar otros códigos por `set -e`. --status puede devolver 0 aunque el servicio no exista; lee su salida.

### 4.1. Publicación de archivos e integridad

Tras confirmar, crea un directorio privado en Downloads y registra la salida en install.log. Calcula SHA-256 del código fuente, compila localmente, verifica formato Mach-O y arquitectura nativa, genera el PLIST con plutil y guarda manifiestos SHA-256 del binario y PLIST. La generación sustituye el array ProgramArguments completo por uno vacío y añade la ruta como único elemento.

Publica cada archivo por separado: crea un directorio privado en el mismo sistema de archivos que el destino, escribe y compara payload, aplica los permisos y crea un enlace duro mediante `ln -h`, sin reemplazo intencionado. Verifica identidad de inodo, retira únicamente el enlace temporal con unlink y el directorio vacío con rmdir, y vuelve a comparar el archivo definitivo. Conserva el staging principal. La instalación completa no es una transacción atómica: puede quedar parcial si falla una operación. La comprobación de rutas no protege frente a cambios concurrentes hostiles del mismo usuario. Un fallo puede dejar temporales; no se realiza limpieza masiva automática.

Los hashes verifican coherencia con los manifiestos locales, no autenticidad criptográfica del repositorio ni del autor. No hay firma de distribución implementada. La copia de recuperación debe proceder de una instalación propia y revisada. Un tercero capaz de modificarla junto con sus manifiestos podría introducir contenido distinto.

### 4.2. Recuperación

Conserva el directorio anunciado como Recovery staging directory. Si una instalación se interrumpe, comprueba los registros, el estado del servicio y la procedencia de ese staging antes de ejecutar:

```sh
/bin/bash ./install.sh --repair "$HOME/Downloads/OpenWithAllApplications-install.XXXXXXXX"
```

Sustituye XXXXXXXX por el sufijo real. No uses un directorio ajeno ni modifiques los hashes para eludir errores. La reparación valida propietario, manifiestos, ejecutable y coincidencia exacta del PLIST con la plantilla actual renderizada. Si existen archivos distintos, aborta; no los sustituye. Si el servicio está registrado con archivos incompletos, exige revisión manual. Si ambos archivos coinciden y el servicio ya está registrado, conserva los archivos y genera un nuevo registro de auditoría. Si falta alguno y el servicio está descargado, publica exclusivamente los ausentes y carga el agente. No es un mecanismo de actualización de versiones.

### 4.3. Diagnóstico

`launchctl print "gui/$(id -u)/io.github.raimontr.openwithallapplications"` muestra estado y PID. `ESCUCHANDO Finder PID` acredita registro del observador, no éxito funcional; `EXITO: All Applications` acredita el cambio observado. La ausencia de permiso AX produce `ERROR: ejecutable sin permiso de accesibilidad`. Autoriza el ejecutable instalado, no Terminal, y ejecuta kickstart como indica el README.

Ante Bootstrap failed: 5, no uses sudo automáticamente. Comprueba:

```sh
PLIST="$HOME/Library/LaunchAgents/io.github.raimontr.openwithallapplications.plist"
plutil -lint "$PLIST"
xattr -l "$PLIST"
log show --last 10m --style compact --predicate 'process == "launchd" AND eventMessage CONTAINS[c] "openwithallapplications"' | tail -n 30
```

En el prototipo se observó rechazo por cuarentena (error 155). El instalador público no elimina ese atributo automáticamente. Si se confirma el diagnóstico, revisa el origen y contenido del PLIST antes de decidir cualquier cambio de seguridad; no desactives SIP o Gatekeeper ni retires atributos recursivamente. Revisa los registros antes de intentar cargar de nuevo el agente. Los logs no tienen rotación automática implementada.

## 5. Seguridad, desinstalación y mantenimiento

Accessibility es un permiso amplio. Aunque el código limita las acciones al diálogo descrito, el sistema concede capacidades de interacción más generales al ejecutable. Revisa código y procedencia antes de autorizarlo. No necesita sudo ni desactivar protecciones del sistema.

Para desinstalar, deshabilita y descarga el agente según el README, revoca exclusivamente su permiso de accesibilidad y retira manualmente el ejecutable y PLIST de la tabla anterior. Los registros y staging son opcionales: conserva los que necesites para auditoría o recuperación y comprueba su contenido antes de retirarlos. El instalador no incluye desinstalador automático. La configuración de deshabilitación puede persistir y debe revisarse antes de reinstalar (`launchctl enable` para la etiqueta pública, si procede). No retires otros permisos ni archivos de otras aplicaciones.

Para migrar a otro Mac, conserva el repositorio y recompila allí; concede de nuevo accesibilidad. Para actualizar, conserva copias y revisa conflictos; no uses --repair para sustituir una versión distinta.

## 6. Pruebas y consumo

Entorno: Apple Silicon M2 Pro, macOS 27.2.1, en-US; Swift 6.4.2 con objetivo de desarrollo arm64-apple-macosx27.2.0. No se ha establecido versión mínima ni validado Intel u otros idiomas. El prototipo funcionó tras reiniciar Finder y el Mac. Medición concreta del prototipo durante 200 segundos: CPU instantánea 0,0 %, RSS 9152 KiB (8,94 MiB), CPU acumulada 0,05 s (aprox. 0,025 % de un núcleo), binario de 93 KB según ls -lh. No son límites máximos.

Consulta de consumo:

```sh
servicio="gui/$(id -u)/io.github.raimontr.openwithallapplications"
PID=$(launchctl print "$servicio" | awk '$1 == "pid" && $2 == "=" {print $3; exit}')
if [[ -n "$PID" ]]; then
    ps -ww -p "$PID" -o pid,%cpu,%mem,rss,time,etime,comm
fi
```

Pruebas del 14-12-2026: v6 instalación limpia desde carpeta compartida, cuenta estándar y cambio AX confirmado; v7 corrección de PLIST y rutas especiales, instalación limpia, rechazo de staging incompatible, recuperación individual de PLIST y binario; v8 Bash 3.2 y ShellCheck, recuperación de PLIST en macOS, SHA-256 coincidente, modo 600, un enlace final y servicio running. El cambio de publicación se probó también de forma aislada en Linux adaptando ln. No se acredita una instalación limpia completa de v8 ni una nueva prueba funcional AX posterior a su reparación solo por el estado running. Revisión independiente pendiente. Las pruebas corresponden al equipo de desarrollo, no a una matriz de compatibilidad exhaustiva.

Validación adicional de v9: detección dinámica del LaunchAgent histórico. Las pruebas detectaron una dependencia incorrecta de la variable USER.

Validación de v10: Bash 3.2, ShellCheck y obtención del usuario efectivo mediante `id -un`. Detección correcta del servicio histórico con USER ausente, incorrecto y correcto.

## 7. Autoría

Zach (RaimonTr), con colaboración técnica y documental asistida por ChatGPT (OpenAI). Proyecto independiente. GPL-3.0-or-later; véase [LICENSE](LICENSE).

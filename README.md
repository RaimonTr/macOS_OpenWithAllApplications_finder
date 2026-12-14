# OpenWithAllApplications

**Selecciona automáticamente All Applications en Open With → Other… de Finder.**

Español · [English](README.en.md) · [Documentación técnica](TECHNICAL.md)

## Qué hace

Cuando Finder muestra el diálogo para elegir una aplicación, el filtro Enable: suele estar en Recommended Applications. Este programa lo cambia a All Applications. Tú sigues eligiendo la aplicación: no pulsa Open, no marca Always Open With ni cambia asociaciones de archivos. Mostrar todas las aplicaciones no garantiza su compatibilidad con el archivo.

## Requisitos

macOS con sesión gráfica e interfaz en inglés, herramientas de línea de comandos de Apple con Swift y permiso de accesibilidad para el ejecutable. Probado en Apple Silicon (M2 Pro), macOS 27.2.1, en-US; entorno de desarrollo Swift 6.4.2 con objetivo arm64-apple-macosx27.2.0. Intel, otras versiones e idiomas no están validados; los textos de detección actuales requieren inglés. No se ha establecido una versión mínima de macOS.

No necesita Homebrew, Python, Xcode completo, ChatGPT ni sudo para instalar el programa. Instalar previamente las herramientas de Apple puede requerir autorización adicional.

## Instalación

1. Descarga el repositorio mediante Code → Download ZIP y descomprímelo, o clónalo con Git. Abre Terminal, escribe `cd ` y arrastra la carpeta del proyecto a Terminal; pulsa Intro.
2. Comprueba Swift:

   ```sh
   swiftc --version
   ```

   Si no está disponible, ejecuta `xcode-select --install` y sigue las instrucciones de macOS.
3. Desde la carpeta del proyecto, ejecuta:

   ```sh
   /bin/bash ./install.sh --check
   /bin/bash ./install.sh
   ```

   No uses sudo. Revisa las comprobaciones y confirma con `y` únicamente si estás conforme. Se compila localmente y no se sobrescriben instalaciones anteriores. Si se detecta una, consulta la documentación técnica antes de continuar.
4. En System Settings → Privacy & Security → Accessibility (Device Control and Data Access en el macOS probado), autoriza exclusivamente el ejecutable instalado. Si necesitas añadirlo mediante `+`, usa Cmd+Shift+G y esta ruta:

   ```text
   ~/Library/Application Support/OpenWithAllApplications/OpenWithAllApplications
   ```

5. Inicia el servicio:

   ```sh
   launchctl kickstart "gui/$(id -u)/io.github.raimontr.openwithallapplications"
   ```

## Comprobar el funcionamiento

Abre Finder, haz clic derecho en un archivo y selecciona Open With → Other… . Espera unos segundos sin tocar el desplegable. Enable: debe cambiar a All Applications. Cancela o elige la aplicación manualmente. El servicio se inicia al entrar en tu sesión y no necesita Terminal abierta.

## Estado y solución de problemas

Desde la carpeta del proyecto:

```sh
/bin/bash ./install.sh --status
tail -n 20 "$HOME/Library/Logs/OpenWithAllApplications.log"
tail -n 20 "$HOME/Library/Logs/OpenWithAllApplications.error.log"
```

`ESCUCHANDO Finder PID` indica que se ha registrado el observador; `EXITO: All Applications` confirma el cambio. Si falta accesibilidad, autoriza el binario y vuelve a ejecutar kickstart. Si Finder no cambia el filtro, comprueba el idioma, el foco y el diálogo exacto. Para conflictos, cuarentena o recuperación de instalaciones incompletas, consulta [TECHNICAL.md](TECHNICAL.md).

## Desactivar, reactivar y desinstalar

Para desactivar el inicio automático y detener el servicio:

```sh
launchctl disable "gui/$(id -u)/io.github.raimontr.openwithallapplications" &&
launchctl bootout "gui/$(id -u)/io.github.raimontr.openwithallapplications"
```

Si ya estaba descargado, bootout puede indicar que no lo encuentra. Para reactivar un servicio descargado:

```sh
launchctl enable "gui/$(id -u)/io.github.raimontr.openwithallapplications" &&
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/io.github.raimontr.openwithallapplications.plist"
```

Si ya está cargado, usa kickstart. Para desinstalar, desactiva y detén el servicio, revoca su permiso de accesibilidad y retira manualmente los archivos específicos indicados en la documentación técnica. No es necesario modificar preferencias de Finder.

## Seguridad y privacidad

Utiliza API de accesibilidad de Apple, sin modificar Finder, LaunchServices, SIP ni Gatekeeper. El código no implementa conexiones de red, telemetría ni lectura del contenido de los archivos que abres. El permiso de accesibilidad es amplio: revisa el código antes de concederlo. No hay binario precompilado necesario. Una actualización de macOS puede romper la detección; no se garantiza compatibilidad futura.

## Autoría y licencia

Zach (RaimonTr), con colaboración técnica y documental asistida por ChatGPT (OpenAI). Proyecto independiente, sin afiliación ni respaldo oficial de Apple u OpenAI. GPL-3.0-or-later: [LICENSE](LICENSE).

Las incidencias y contribuciones son bienvenidas. Indica versión de macOS, arquitectura, idioma y mensajes relevantes, sin datos personales. [Documentación técnica](TECHNICAL.md).

# Changelog / Historial de cambios

## [1.0.0] - Unreleased / Pendiente de publicación

### Added / Añadido

- Automatic selection of All Applications in Finder Open With dialogs.
- Selección automática de All Applications en los diálogos Open With de Finder.
- Event-driven Swift implementation using macOS Accessibility APIs.
- Implementación Swift basada en eventos mediante las API de accesibilidad de macOS.
- User-level LaunchAgent with automatic startup.
- LaunchAgent de usuario con inicio automático.
- Installer with preflight, status and recovery modes.
- Instalador con modos de comprobación previa, estado y recuperación.
- SHA-256 integrity verification and atomic file publication.
- Verificación de integridad SHA-256 y publicación atómica de archivos.
- Protection against accidental overwrites and duplicate installations.
- Protección contra sobrescrituras accidentales e instalaciones duplicadas.
- Bilingual user and technical documentation.
- Documentación de usuario y técnica bilingüe.
- GPL-3.0-or-later license.

### Known limitations / Limitaciones conocidas

- Tested on Apple Silicon with macOS 27.2.1 and English interface.
- Probado en Apple Silicon con macOS 27.2.1 e interfaz en inglés.
- Intel Macs and other macOS versions have not been tested.
- No se han probado equipos Intel ni otras versiones de macOS.
- Automatic log rotation is not implemented.
- No se ha implementado la rotación automática de registros.

### Development / Desarrollo

The initial public release incorporates installer revision v10.
Installer revisions v1-v10 were internal development iterations.

La primera versión pública incorpora la revisión v10 del instalador.
Las revisiones v1-v10 fueron iteraciones internas de desarrollo.

## Revision v11

- Added ad hoc signing with hardened runtime.
- Signature and runtime verification during installation and repair.
- Known limitation: intermittent failure to select All Applications.
- Functional persistence not fully validated.

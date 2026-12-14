# OpenWithAllApplications

**Automatically selects All Applications in Finder’s Open With → Other… dialog.**

[Español](README.md) · English · [Technical documentation](TECHNICAL.en.md)

## What it does

Finder’s application chooser usually defaults to Recommended Applications. This program switches Enable: to All Applications. You still choose the application: it does not press Open, select Always Open With, or change file associations. Showing all applications does not guarantee that they can open the file.

## Requirements

macOS with a graphical login session and English interface, Apple command line developer tools with Swift, and Accessibility permission for the installed executable. Tested on Apple Silicon (M2 Pro), macOS 27.2.1, en-US; development environment Swift 6.4.2 targeting arm64-apple-macosx27.2.0. Intel, other macOS versions and languages are untested; current detection requires English. No minimum macOS version has been established.

No Homebrew, Python, full Xcode, ChatGPT account or sudo is required to install the program. Installing Apple developer tools beforehand may require additional authorization.

## Installation

1. Download the repository using Code → Download ZIP and extract it, or clone it with Git. Open Terminal, type `cd `, drag the project folder into Terminal and press Return.
2. Check Swift:

   ```sh
   swiftc --version
   ```

   If unavailable, run `xcode-select --install` and follow macOS instructions.
3. From the project directory, run:

   ```sh
   /bin/bash ./install.sh --check
   /bin/bash ./install.sh
   ```

   Do not use sudo. Review the checks and confirm with `y` only if you agree. Compilation is local; existing installations are not overwritten. If a conflict is detected, consult the technical documentation first.
4. In System Settings → Privacy & Security → Accessibility (Device Control and Data Access on the tested macOS), authorize only the installed executable. If you need to add it using `+`, use Cmd+Shift+G and this path:

   ```text
   ~/Library/Application Support/OpenWithAllApplications/OpenWithAllApplications
   ```

5. Start the service:

   ```sh
   launchctl kickstart "gui/$(id -u)/io.github.raimontr.openwithallapplications"
   ```

## Verify operation

Open Finder, right-click a file and select Open With → Other… . Wait a few seconds without touching the popup. Enable: should switch to All Applications. Cancel or choose the application yourself. The service starts at login and does not require Terminal to remain open.

## Status and troubleshooting

From the project directory:

```sh
/bin/bash ./install.sh --status
tail -n 20 "$HOME/Library/Logs/OpenWithAllApplications.log"
tail -n 20 "$HOME/Library/Logs/OpenWithAllApplications.error.log"
```

`ESCUCHANDO Finder PID` indicates observer registration; `EXITO: All Applications` confirms the switch. If Accessibility permission is missing, authorize the executable and run kickstart again. If the filter does not change, check the language, focus and exact dialog. For conflicts, quarantine or recovery, see [TECHNICAL.en.md](TECHNICAL.en.md).

## Disable, enable and uninstall

Disable automatic startup and stop the service:

```sh
launchctl disable "gui/$(id -u)/io.github.raimontr.openwithallapplications" &&
launchctl bootout "gui/$(id -u)/io.github.raimontr.openwithallapplications"
```

If already unloaded, bootout may report that the service was not found. To re-enable an unloaded service:

```sh
launchctl enable "gui/$(id -u)/io.github.raimontr.openwithallapplications" &&
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/io.github.raimontr.openwithallapplications.plist"
```

If already loaded, use kickstart. To uninstall, disable and stop the service, revoke its Accessibility permission and manually remove the project-specific files listed in the technical documentation. No Finder preferences need to be changed.

## Security and privacy

Uses Apple Accessibility APIs without modifying Finder, LaunchServices, SIP or Gatekeeper. The code implements no network connections, telemetry or reading of file contents. Accessibility is a broad permission: review the code before granting it. No precompiled binary is required. macOS updates may break detection; future compatibility is not guaranteed.

## Credits and license

Zach (RaimonTr), with AI-assisted technical and documentation collaboration by ChatGPT (OpenAI). Independent project, not affiliated with or officially endorsed by Apple or OpenAI. GPL-3.0-or-later: [LICENSE](LICENSE).

Issues and contributions are welcome. Include macOS version, architecture, language and relevant log messages, without personal information. [Technical documentation](TECHNICAL.en.md).

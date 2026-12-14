# OpenWithAllApplications — Technical documentation

[README](README.en.md) · [Español](TECHNICAL.md)

## 1. Design and scope

The goal is to switch Finder’s Open With → Other… dialog from Recommended Applications to All Applications without opening the file or changing associations. Prototype investigation did not identify a persistent preference that solved the problem. This does not prove that no such preference exists. An Accessibility-based solution was chosen to avoid modifying private LaunchServices components.

The Swift code imports AppKit, ApplicationServices and Foundation. It implements no networking, reading of selected file contents or preference changes. Compilation uses Apple developer tools:

```sh
swiftc -O -framework AppKit -framework ApplicationServices OpenWithAllApplications.swift -o OpenWithAllApplications
```

This manual command can overwrite its output; the normal installer compiles into a fresh directory. Manual prototype installation is not required.

## 2. Architecture and detection

1. `AXIsProcessTrusted()` checks Accessibility permission. If missing, the program logs an error and exits with code 0, avoiding a failure restart loop.
2. `Monitor` finds Finder via `com.apple.finder`, registers `AXWindowCreated` through `AXObserver` and adds its source to the main run loop.
3. NSWorkspace launch and termination notifications reconnect the observer when Finder’s PID changes.
4. Each event cancels the pending timer and schedules detection after 0.8 seconds. If no match is found, up to two further attempts follow at 0.4-second intervals. There is no permanent periodic polling.
5. `matchingPopup()` requires Finder in the foreground and exactly one `com.apple.appkit.xpc.openAndSavePanelService` instance named `Open and Save Panel Service (Finder)`. It checks `AXTitle = Finder` and obtains `AXFocusedWindow`.
6. It walks the AX tree to depth 8, without descending into AXTable, AXOutline, AXRow or AXBrowser. It requires static text starting with `Choose an application to open`, text `Enable:`, checkbox `Always Open With` and exactly one AXPopUpButton valued `Recommended Applications`.
7. `changeSelection()` checks focus, performs AXPress on the popup and searches for exactly one AXMenuItem named `All Applications`, up to ten attempts separated by 0.2 seconds. It checks focus on every attempt, presses the item, waits 0.5 seconds, reads the final value and logs success or failure.

No screen coordinates are used. Sleeps in changeSelection temporarily block the main thread. If focus changes or the item cannot be found, the menu may remain open; the user can close it. Detection may fail if Finder does not emit the expected event or the dialog appears too late. AX structure and texts are not a stable compatibility contract across macOS versions.

## 3. Public installation and LaunchAgent

Label: `io.github.raimontr.openwithallapplications`. Domain: current user’s `gui/UID`. The PLIST has one ProgramArguments entry (absolute executable path), RunAtLoad=true, KeepAlive with SuccessfulExit=false and ThrottleInterval=30 seconds. Standard output and error paths are user-specific. An unsuccessful exit may trigger a restart; a normal exit does not trigger that restart condition.

| Item | Path relative to home |
| --- | --- |
| Executable (mode 700) | `Library/Application Support/OpenWithAllApplications/OpenWithAllApplications` |
| PLIST (mode 600) | `Library/LaunchAgents/io.github.raimontr.openwithallapplications.plist` |
| Activity | `Library/Logs/OpenWithAllApplications.log` |
| Errors | `Library/Logs/OpenWithAllApplications.error.log` |
| Audit and recovery | `Downloads/OpenWithAllApplications-install.*` |

The prototype used a fixed label specific to the development account, represented here by the pattern `local.${USER}.openwith-all-applications`. The installer checks two specific historical labels (the original prototype label and `local.openwith-all-applications`); it does not dynamically search for every variant of the pattern. Neither is the public label `io.github.raimontr.openwithallapplications`. If a prototype exists, retain a copy, stop and disable its service, revoke its authorization where appropriate and set aside its specific files before installing. Do not run both versions together. Do not copy PLIST files with another account’s absolute paths.

## 4. Installer

The installer uses system Bash (3.2), a restricted PATH, umask 077 and `set -euo pipefail`. It rejects root and checks macOS, developer tools, English primary language, graphical domain, paths, conflicts and disabled state. It rejects symlink source and template files, checks installation and log paths, and requests confirmation.

| Command | Behavior |
| --- | --- |
| `/bin/bash ./install.sh --help` | Help |
| `/bin/bash ./install.sh --check` | Read-only preflight; fails if installation is blocked |
| `/bin/bash ./install.sh --status` | File and service status; does not certify functionality |
| `/bin/bash ./install.sh` | Interactive clean installation |
| `/bin/bash ./install.sh --repair STAGING_DIRECTORY` | Recovery from compatible staging without replacing existing files |

Documented exit codes: 0 success, 1 blocked/error, 2 registered but not running (installation or repair), 3 inaccessible graphical domain in --status. Some external command failures may propagate other codes through `set -e`. --status may return 0 even if the service does not exist; read its output.

### 4.1. File publication and integrity

After confirmation, the installer creates a private directory in Downloads and logs output to install.log. It hashes the source using SHA-256, compiles locally, checks Mach-O format and native architecture, renders the PLIST using plutil, and stores binary and PLIST SHA-256 manifests. PLIST generation replaces the complete ProgramArguments array with an empty array, then inserts the path as its only entry.

Each file is published separately: a private directory is created on the target filesystem, payload is written and compared, permissions are applied, and a hard link is created using `ln -h` without intended replacement. The installer verifies inode identity, removes only the temporary link using unlink and its empty directory using rmdir, then compares the final file again. Main recovery staging is retained. The complete installation is not an atomic transaction: failures may leave a partial installation. Path checks do not protect against hostile concurrent changes by the same user. Failures may leave temporary files; no bulk automatic cleanup is performed.

Hashes verify consistency with local manifests, not cryptographic authenticity of the repository or author. Distribution signing is not implemented. Recovery staging must come from your own reviewed installation. Someone able to modify staging together with its manifests could introduce different content.

### 4.2. Recovery

Keep the directory reported as Recovery staging directory. If installation is interrupted, review logs, service state and staging provenance before running:

```sh
/bin/bash ./install.sh --repair "$HOME/Downloads/OpenWithAllApplications-install.XXXXXXXX"
```

Replace XXXXXXXX with the actual suffix. Do not use another person’s staging or modify hashes to bypass errors. Repair checks ownership, manifests, executable and exact equality of the staged PLIST with the currently rendered template. If existing files differ, it aborts rather than replaces them. A registered service with incomplete files requires manual review. If both files match and the service is already registered, installed files remain unchanged and a new audit log is created. If a file is missing and the service is unloaded, only missing files are published and the agent is loaded. This is not a version upgrade mechanism.

### 4.3. Troubleshooting

`launchctl print "gui/$(id -u)/io.github.raimontr.openwithallapplications"` shows state and PID. `ESCUCHANDO Finder PID` means the observer was registered, not that the feature succeeded; `EXITO: All Applications` confirms the observed switch. Missing AX permission produces `ERROR: ejecutable sin permiso de accesibilidad`. Authorize the installed executable, not Terminal, then kickstart as described in the README.

For Bootstrap failed: 5, do not automatically use sudo. Check:

```sh
PLIST="$HOME/Library/LaunchAgents/io.github.raimontr.openwithallapplications.plist"
plutil -lint "$PLIST"
xattr -l "$PLIST"
log show --last 10m --style compact --predicate 'process == "launchd" AND eventMessage CONTAINS[c] "openwithallapplications"' | tail -n 30
```

The prototype encountered a quarantine rejection (error 155). The public installer does not remove that attribute automatically. If this diagnosis is confirmed, review the PLIST origin and contents before deciding on any security change; do not disable SIP or Gatekeeper or recursively remove attributes. Review logs before reloading the agent. Automatic log rotation is not implemented.

## 5. Security, uninstall and maintenance

Accessibility is a broad permission. Although the code restricts its actions to the described dialog, the system grants the executable more general UI interaction capabilities. Review code and provenance before authorizing it. No sudo or disabling of system protections is required.

To uninstall, disable and unload the agent as described in the README, revoke only its Accessibility permission and manually remove the executable and PLIST listed above. Logs and staging are optional: retain anything needed for audit or recovery and check its contents before removing it. No automatic uninstaller is provided. Disabled state can persist and should be reviewed before reinstalling (`launchctl enable` for the public label where appropriate). Do not remove unrelated application files or permissions.

To migrate to another Mac, keep the repository, rebuild there and grant Accessibility again. To upgrade, retain backups and review conflicts; do not use --repair to replace a different version.

## 6. Tests and resource usage

Environment: Apple Silicon M2 Pro, macOS 27.2.1, en-US; Swift 6.4.2 with development target arm64-apple-macosx27.2.0. No minimum version has been established and Intel or other languages have not been validated. The prototype worked after Finder and Mac restarts. One prototype measurement over 200 seconds: instantaneous CPU 0.0%, RSS 9152 KiB (8.94 MiB), accumulated CPU 0.05 s (approximately 0.025% of one core), binary 93 KB according to ls -lh. These are not maximum limits.

Resource inspection:

```sh
service="gui/$(id -u)/io.github.raimontr.openwithallapplications"
PID=$(launchctl print "$service" | awk '$1 == "pid" && $2 == "=" {print $3; exit}')
if [[ -n "$PID" ]]; then
    ps -ww -p "$PID" -o pid,%cpu,%mem,rss,time,etime,comm
fi
```

Tests on 2026-12-14: v6 clean installation from shared folder, standard account and confirmed AX switch; v7 PLIST correction and special-character paths, clean installation, incompatible staging rejection, individual PLIST and binary recovery; v8 Bash 3.2 and ShellCheck, PLIST recovery on macOS, matching SHA-256, mode 600, one final hard link and running service. The publication change was also tested in isolation on Linux with ln adapted. A full clean v8 installation and a fresh functional AX test after its repair are not established by running state alone. Independent review remains pending. These tests cover the development machine, not a comprehensive compatibility matrix.

Additional v9 validation: dynamic legacy LaunchAgent detection. Tests identified an incorrect dependency on the USER environment variable.

v10 validation: Bash 3.2, ShellCheck and effective username resolution using `id -un`. Legacy service correctly detected with USER unset, incorrect and correct.

## 7. Credits

Zach (RaimonTr), with AI-assisted technical and documentation collaboration by ChatGPT (OpenAI). Independent project. GPL-3.0-or-later; see [LICENSE](LICENSE).
